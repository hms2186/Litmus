#!/usr/bin/env python3
"""Derive `acceptedPhrasings` rules for key-point checks from the chapters' OWN text (no new content), then gate them.

  python3 -I Tools/derive_phrasings.py candidates OUT.json     # writes candidates (rule + positive and negative texts)
  Tools/model_experiments/run.sh gate  (GATE_IN=OUT.json GATE_OUT=GATE.json)   # tests each rule with the app's matcher
  python3 -I Tools/derive_phrasings.py apply OUT.json GATE.json                # writes the rules that passed into the sources

How a rule is derived: the check's criterion gives the words of the idea; only words that also occur in the key point's
textbook sentence count; the 3 or 4 rarest of them across the whole curriculum become anchor groups (a word stem plus "*",
or the exact word for short words and numbers). The rule fires when all of them are in one finite-verb sentence.
Gate (a candidate is kept only if all hold): it fires on the key point's own sentence; it does not fire on the
misconceptions' wrong sentences of its concept, on the other key points' sentences of its concept, nor on a sample of
sentences of other concepts of the chapter and of other chapters. Existing hand-written rules are never touched.
Rules are marked "generated": true (switch: GradingSettings.generatedPhrasing) and need no second phrase per group.
"""
import glob, json, math, os, re, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "LitmusApp", "Resources", "Chapters")
STOP = set("""a an the of in on to and or is are was were be been being by for with as it its their this these those from at can may such example
examples something which who when where why how than also any all each one both about between into more most only not no never that there then
they them have has had does do did so if but nor per out over under up down off very much many other another own same states mentions explains
describes defines gives notes identifies names lists shows says state mention explain describe define give note identify name list show say
cent use used uses using called known named means mean made make makes making help helps helped part parts way ways kind kinds type types
""".split())
GENERIC_DF = 0.035
K_MAX, K_MIN = 4, 3
SKIP_LOG = {}   # check id -> why no rule was derived (filled by candidates(), for inspection)

def words(text):
    return re.findall(r"[a-z]+|[0-9]+", text.lower().replace("’", "").replace("'", ""))

def norm(w):
    """Singular form: cities -> city, wishes -> wish, buses -> bus, states -> state."""
    if len(w) > 4 and w.endswith("ies"): return w[:-3] + "y"
    if len(w) > 4 and re.search(r"(sh|ch|ss|x|z)es$", w): return w[:-2]
    return w[:-1] if len(w) > 3 and w.endswith("s") and not w.endswith("ss") else w

def phrase(w):
    return w if (w.isdigit() or len(w) <= 5) else w[:6] + "*"

def phrase_alts(w):
    """Phrases for one anchor word. The app's tokenizer drops a final "s" ("parties" -> "partie", "wishes" -> "wishe"), so a
    singular written as "party" or "wish" would miss its own plural; the alternatives cover exactly that and nothing looser.
    Words longer than 5 letters keep the 6-letter prefix. No app code is involved."""
    if w.isdigit(): return [w]
    if len(w) > 5: return [w[:6] + "*"]
    alts = [w]
    if w.endswith("y"): alts.append(w[:-1] + "ie")
    elif re.search(r"(sh|ch|x|z|s)$", w): alts.append(w + "e")
    return alts

def expand_rule(rule):
    """The same rule with each exact short word also written in its tokenizer plural form."""
    groups = []
    for g in rule["all"]:
        out = []
        for p in g:
            if p.endswith("*") or " " in p or not p.isalpha(): alts = [p]
            else: alts = phrase_alts(p)
            out += [a for a in alts if a not in out]
        groups.append(out)
    return {**rule, "all": groups}

def load():
    out = []
    for f in sorted(glob.glob(os.path.join(SRC, "**", "*.json"), recursive=True)):  # class folders too
        d = json.load(open(f))
        out.append((os.path.relpath(f, SRC), d, open(f).read()))
    return out

def concepts_of(d):
    for t in d["topics"]:
        for c in t["concepts"]:
            yield c

EXAMPLE = r"\be\.g\.|\bfor example\b|\bfor instance\b|\bsuch as\b|\blike\b"
MORE_CLAIM = r";|,\s*and\b|\bwhile\b|\bwhereas\b|\bbut\b|\bwhich\b"


def claim_text(criterion):
    """The idea of a check without its examples, or None when an example is followed by more claim that cannot be told apart.
    An example inside a bracket is dropped and the text after the bracket is kept; the other words of a bracket belong to the claim;
    an example outside a bracket ends the claim, and if a further part follows it (";", ", and", while, whereas, but, which) no rule is derived."""
    def drop_example(m):
        inner = m.group(1)
        return " (" + re.split(EXAMPLE, inner)[0] + ") " if re.search(EXAMPLE, inner) else m.group(0)
    text = re.sub(r"\(([^()]*)\)", drop_example, criterion)
    m = re.search(EXAMPLE, text)
    if m:
        if re.search(MORE_CLAIM, text[m.end():]): return None
        text = text[:m.start()]
    return text.replace("(", " ").replace(")", " ")


def candidates(upgrade=False):
    chapters = load()
    df = {}; n_kp = 0
    for _, d, _ in chapters:
        for c in concepts_of(d):
            for kp in c["keyPoints"]:
                n_kp += 1
                for s in {norm(w)[:6] for w in words(kp["text"])}:
                    df[s] = df.get(s, 0) + 1
    all_kp = [(fn, c["conceptId"], kp["text"]) for fn, d, _ in chapters for c in concepts_of(d) for kp in c["keyPoints"]]
    cross = [t for i, (_, _, t) in enumerate(all_kp) if i % max(1, len(all_kp) // 30) == 0][:30]
    out, skipped = [], {}
    for fn, d, _ in chapters:
        cons = list(concepts_of(d))
        same_chapter = [(c["conceptId"], kp["text"]) for c in cons for kp in c["keyPoints"]]
        for ci, c in enumerate(cons):
            wrongs = [m["wrong"] for m in c.get("misconceptions", [])]
            siblings = [(kp["id"], kp["text"]) for kp in c["keyPoints"]]
            other = [t for i, (cid, t) in enumerate(same_chapter) if cid != c["conceptId"]]
            other = other[:: max(1, len(other) // 30)][:30] if other else []
            for kp in c["keyPoints"]:
                tok = [norm(w) for w in words(kp["text"] + " " + " ".join(kp["assessment"].get("requiredEvidence", [])))]
                for chk in kp["assessment"]["checks"]:
                    old_rules = chk.get("acceptedPhrasings") or []
                    if upgrade and chk.get("isRequired") and old_rules and all(r.get("generated") for r in old_rules):
                        ex = [expand_rule(r) for r in old_rules]
                        if ex != old_rules:
                            negs = wrongs + [t for i, t in siblings if i != kp["id"] and t != kp["text"]] + other + cross
                            out.append({"file": fn, "id": chk["id"], "rule": {k: v for k, v in ex[0].items() if k != "note"}, "positives": [kp["text"]], "replace": True,
                                        "negatives": [n for n in negs if n and n != kp["text"]],
                                        "hasMisconceptions": bool(kp["assessment"].get("misconceptionIds"))})
                        continue
                    if not chk.get("isRequired") or old_rules:
                        skipped["not required or has rules"] = skipped.get("not required or has rules", 0) + 1; continue
                    # a check that describes an older belief is the misconception's own claim: a student who states it as true is wrong
                    if kp["assessment"].get("misconceptionIds") and re.search(r"\b(older|earlier|old|former|traditional)\s+(belief|notion|view|idea)\b", chk["criterion"], re.I):
                        skipped["describes the belief a misconception holds"] = skipped.get("describes the belief a misconception holds", 0) + 1; continue
                    # the claim only: an example ("e.g. ...", "for example", "such as", a bracket) illustrates the idea, it is not the idea
                    claim = claim_text(chk["criterion"])
                    if claim is None:
                        skipped["an example is followed by more claim"] = skipped.get("an example is followed by more claim", 0) + 1; SKIP_LOG[chk["id"]] = "example followed by more claim"; continue
                    def eligible(text):
                        out = []
                        for w in words(text):
                            w = norm(w)
                            if w in STOP or (len(w) < 4 and not w.isdigit()): continue
                            if not any(t.startswith(w[:6]) for t in tok): continue
                            if df.get(w[:6], 0) / n_kp > GENERIC_DF: continue
                            if w[:6] not in [x[0] for x in out]: out.append((w[:6], w))
                        return out
                    # a check with several parts ("A, and B"; "A; B"; "A: B") is passed only when every part is said, so the
                    # rule must carry at least one word of every part, all in one sentence of the textbook
                    parts = [p for p in re.split(r"\s*(?:;|:|,\s*and\b|\band\b|\bwhile\b|\bwhereas\b|\bbut\b|\bwhich\b)\s*", claim) if eligible(p)]
                    if len(parts) > K_MAX:
                        skipped["more than 4 parts"] = skipped.get("more than 4 parts", 0) + 1; SKIP_LOG[chk["id"]] = "more than 4 parts: %d" % len(parts); continue
                    terms = eligible(claim)
                    best, best_terms = None, []
                    for sent in re.split(r"(?<=[.!?;])\s+", kp["text"]):
                        have = {norm(w)[:6] for w in words(sent)}
                        hit = [t for t in terms if t[0] in have]
                        if all(any(t[0] in have for t in eligible(p)) for p in parts) and len(hit) > len(best_terms): best, best_terms = sent, hit
                    if len(best_terms) < K_MIN:
                        skipped["fewer than 3 usable words covering every part in one sentence"] = skipped.get("fewer than 3 usable words covering every part in one sentence", 0) + 1; SKIP_LOG[chk["id"]] = "parts=%r terms=%r best=%r" % ([[t[1] for t in eligible(p)] for p in parts], [t[1] for t in terms], best_terms and [t[1] for t in best_terms]); continue
                    have = {norm(w)[:6] for w in words(best)}
                    chosen = []
                    for p in parts:   # the rarest word of each part first
                        pt = sorted([t for t in eligible(p) if t[0] in have], key=lambda x: df.get(x[0], 1))
                        if pt and pt[0] not in chosen: chosen.append(pt[0])
                    for t in sorted(best_terms, key=lambda x: df.get(x[0], 1)):
                        if len(chosen) >= K_MAX: break
                        if t not in chosen: chosen.append(t)
                    rule = {"all": [phrase_alts(w) for _, w in chosen], "lemma": True, "generated": True}
                    negs = wrongs + [t for i, t in siblings if i != kp["id"] and t != kp["text"]] + other + cross
                    out.append({"file": fn, "id": chk["id"], "rule": rule, "positives": [best], "replace": bool(old_rules),
                                "negatives": [n for n in negs if n and n != kp["text"]],
                                "hasMisconceptions": bool(kp["assessment"].get("misconceptionIds"))})
    print("candidates", len(out), "skipped", skipped, file=sys.stderr)
    return out

def indent_block(text, indent):
    return "\n".join((indent + l if i else l) for i, l in enumerate(text.split("\n")))

def apply(cand_path, gate_path):
    cands = {(c["file"], c["id"]): c for c in json.load(open(cand_path))}
    gate = {g["id"]: g for g in json.load(open(gate_path))}
    keys = list(cands)
    # ids are only unique within a file: the gate output is in candidate order
    results = json.load(open(gate_path))
    assert len(results) == len(keys)
    accepted = {}
    for k, g in zip(keys, results):
        assert g["id"] == k[1]
        if g["positiveFires"] == g["positives"] and not g["falseFires"]:
            accepted.setdefault(k[0], []).append(cands[k])
    total = 0
    for fn, items in accepted.items():
        path = os.path.join(SRC, fn)
        text = open(path).read()
        for c in items:
            rule = dict(c["rule"])
            if c["hasMisconceptions"]:
                rule["note"] = ("Generated by Tools/derive_phrasings.py from this chapter's own text, not hand reviewed. Gate: it fires on the key point's "
                                "sentence and on none of this concept's misconception sentences, its other key points, or sampled sentences of other concepts.")
            if c.get("replace"):
                i = text.find('"id": "%s"' % c["id"])
                a = text.find('"acceptedPhrasings": [', i) if i >= 0 else -1
                if a < 0: continue
                st = text.index("[", a); depth = 0
                for k in range(st, len(text)):
                    if text[k] == "[": depth += 1
                    elif text[k] == "]":
                        depth -= 1
                        if depth == 0: en = k + 1; break
                ind = re.search(r'\n( *)$', text[:a]).group(1)
                text = text[:st] + indent_block(json.dumps([rule], indent=2, ensure_ascii=False), ind) + text[en:]
                total += 1
                continue
            pat = re.compile(r'(\n( +)"id": "%s",\n(?:.*\n)*?\2"lexical": "(?:never|evidence)")(\n|,\n\2"followUp": "[^"]*"\n)' % re.escape(c["id"]))
            m = pat.search(text)
            if not m: continue
            tail = m.group(3)
            after = text[m.end(): m.end() + 80].lstrip()
            if tail == "\n" and after.startswith(","): continue
            block = indent_block(json.dumps([rule], indent=2, ensure_ascii=False), m.group(2))
            if tail.startswith(",\n"):
                ins = m.group(1) + tail.rstrip("\n") + ",\n" + m.group(2) + '"acceptedPhrasings": ' + block + "\n"
            else:
                ins = m.group(1) + ",\n" + m.group(2) + '"acceptedPhrasings": ' + block + "\n"
            text = text[:m.start()] + ins + text[m.end():]
            total += 1
        json.loads(text)
        open(path, "w").write(text)
    print("rules written", total, "in", len(accepted), "chapters; candidates", len(cands), "passed gate",
          sum(len(v) for v in accepted.values()))

def strip_generated():
    """Remove every rule marked generated from the chapter sources (hand-written rules stay)."""
    removed = 0
    for fn in sorted(os.path.relpath(f, SRC) for f in glob.glob(os.path.join(SRC, "**", "*.json"), recursive=True)):
        path = os.path.join(SRC, fn); text = open(path).read(); out = []; pos = 0
        for m in re.finditer(r'(,)?\n( *)"acceptedPhrasings": \[', text):
            st = m.end() - 1; depth = 0
            for k in range(st, len(text)):
                if text[k] == "[": depth += 1
                elif text[k] == "]":
                    depth -= 1
                    if depth == 0: en = k + 1; break
            block = text[st:en]
            if '"generated": true' in block and block.count('"all"') == 1:
                out.append(text[pos:m.start()]); pos = en; removed += 1
        out.append(text[pos:]); new = "".join(out)
        json.loads(new)
        if new != text: open(path, "w").write(new)
    print("generated rules removed:", removed)

if __name__ == "__main__":
    if sys.argv[1] == "candidates":
        json.dump(candidates(upgrade=len(sys.argv) > 3 and sys.argv[3] == "upgrade"), open(sys.argv[2], "w"))
    elif sys.argv[1] == "strip":
        strip_generated()
    elif sys.argv[1] == "apply":
        apply(sys.argv[2], sys.argv[3])
