#!/usr/bin/env python3
"""Per-topic health report for the chapter JSON: every class, subject, chapter and topic (concept).

  python3 -I Tools/topic_report.py [CARD_RESULT.jsonl] [--out docs/benchmarks/topic_report]

No model is used by this script. It reads the chapter sources (LitmusApp/Resources/Chapters), the phrase-rule derivation's skip
reasons (Tools/derive_phrasings.py) and the labelled answer sets (Tools/model_experiments/*_set.json). CARD_RESULT.jsonl is the output
of the card-text run (STRESS_SET=Tools/model_experiments/cardtext_all_set.json, `Tools/model_experiments/run.sh stress`): one answer per
topic, the topic's own cardText, expected to pass. When given, the report adds what the real model made of each topic.

Writes OUT.csv (one row per topic), OUT.md (the same, grouped by chapter) and prints the roll-ups by class/subject and chapter.
"""
import collections, contextlib, csv, glob, importlib.util, io, json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.chdir(ROOT)
spec = importlib.util.spec_from_file_location("dp", "Tools/derive_phrasings.py")
dp = importlib.util.module_from_spec(spec); spec.loader.exec_module(dp)


def norm_words(t):
    return re.sub(r"[^a-z0-9 ]+", " ", t.lower().replace("’", "'").replace("'", "")).split()


def contains(hay, needle):
    h = " " + " ".join(norm_words(hay)) + " "
    n = " ".join(norm_words(needle))
    return bool(n) and (" " + n + " ") in h


def load_labelled():
    lab = collections.defaultdict(lambda: {"correct": 0, "omission": 0, "misc": 0, "other": 0})
    seen = set()
    for f in sorted(glob.glob("Tools/model_experiments/*_set.json")):
        if "cardtext" in f:
            continue
        try:
            d = json.load(open(f))
        except Exception:
            continue
        for a in (d if isinstance(d, list) else d.get("answers", [])):
            if not isinstance(a, dict) or not a.get("id") or a["id"] in seen or "expectPass" not in a:
                continue
            seen.add(a["id"]); k = lab[a["conceptId"]]; cat = a.get("category", "")
            if a["expectPass"]: k["correct"] += 1
            elif cat.startswith("U") or "unsaid" in a: k["omission"] += 1
            elif cat == "M": k["misc"] += 1
            else: k["other"] += 1
    return lab


def load_card(path):
    out = {}
    if not path:
        return out
    for line in open(path):
        r = json.loads(line)
        if r.get("run") == "own" and str(r.get("id", "")).startswith("card:"):
            out[r["id"][5:]] = r
    return out


def build(card_path):
    with contextlib.redirect_stderr(io.StringIO()):
        cands = dp.candidates(upgrade=False)
    cand_ids = {(c["file"], c["id"]) for c in cands}
    skip = dict(dp.SKIP_LOG)
    lab = load_labelled(); card = load_card(card_path)
    recs = []
    for f in sorted(glob.glob("LitmusApp/Resources/Chapters/**/*.json", recursive=True), key=os.path.basename):
        fn = os.path.basename(f); d = json.load(open(f))
        for t in d["topics"]:
            for c in t["concepts"]:
                kps = c["keyPoints"]; text = c.get("cardText", "")
                req = []; chk_info = {}
                for k in kps:
                    ev_missing = [e for e in k["assessment"].get("requiredEvidence", []) if not contains(text, e)]
                    for ch in k["assessment"]["checks"]:
                        if not ch.get("isRequired"):
                            continue
                        rs = ch.get("acceptedPhrasings") or []
                        kind = "hand" if any(not r.get("generated") for r in rs) else "derived" if rs else "none"
                        why = ""
                        if kind == "none":
                            w = "gate" if (fn, ch["id"]) in cand_ids else skip.get(ch["id"], "other")
                            why = "few anchors" if w.startswith("parts=") else w.split(":")[0]
                            if why == "gate": why = "rule failed the gate"
                        req.append((ch["id"], kind, why, k.get("role") == "core"))
                        chk_info[ch["id"]] = {"core": k.get("role") == "core", "evMissing": len(ev_missing), "kind": kind}
                ev = [e for k in kps for e in k["assessment"].get("requiredEvidence", [])]
                ev_in = sum(1 for e in ev if contains(text, e))
                r = dict(file=fn, grade=d.get("gradeLevel"), subject=d.get("subject"), book=d.get("book"), chapterNumber=d.get("chapterNumber"),
                         chapterName=d.get("chapterName"), topic=t.get("title") or t.get("label") or "", conceptId=c["conceptId"], concept=c.get("label", ""),
                         keyPoints=len(kps), core=sum(1 for k in kps if k.get("role") == "core"), required=len(req),
                         hand=sum(1 for x in req if x[1] == "hand"), derived=sum(1 for x in req if x[1] == "derived"), none=sum(1 for x in req if x[1] == "none"),
                         noneCore=sum(1 for x in req if x[1] == "none" and x[3]),
                         noneReasons=dict(collections.Counter(x[2] for x in req if x[1] == "none")),
                         misconceptions=len(c.get("misconceptions", [])), evidence=len(ev), evidenceInCard=ev_in, cardWords=len(text.split()),
                         labelled=dict(lab.get(c["conceptId"], {"correct": 0, "omission": 0, "misc": 0, "other": 0})))
                cr = card.get(c["conceptId"])
                if cr is None:
                    r["cardTest"] = "not run"; r["cardOutcome"] = ""; r["cardNotYes"] = []; r["cardCause"] = ""
                else:
                    r["cardTest"] = "pass" if cr["passed"] else "FAIL"
                    r["cardOutcome"] = re.sub(r"\(.*", "", cr["outcome"])
                    ny = [(x["id"], x["state"]) for x in cr["checks"] if x["id"] in chk_info and x["state"] != "yes" and x["source"] != "code"]
                    r["cardNotYes"] = ny
                    n_core = sum(1 for i, _ in ny if chk_info[i]["core"])
                    n_ev = sum(1 for i, _ in ny if chk_info[i]["evMissing"] > 0)
                    r["cardCause"] = "" if cr["passed"] else ("card lacks evidence of the key point" if n_ev and n_ev == len(ny) else
                                                                "model unsure although the card has the evidence" if not n_ev else "both")
                    r["cardNotYesCore"] = n_core
                acts = []
                if r["cardTest"] == "FAIL":
                    acts.append({"card lacks evidence of the key point": "make the card state the evidence, or relax the criterion",
                                 "model unsure although the card has the evidence": "rewrite the criterion shorter or add a hand rule",
                                 "both": "check the card against the checks, then the criterion"}[r["cardCause"]])
                if r["none"]:
                    acts.append("%d required check(s) without a rule (%s)" % (r["none"], ", ".join("%s %d" % (k, v) for k, v in sorted(r["noneReasons"].items()))))
                if r["evidence"] and r["evidenceInCard"] < r["evidence"]:
                    acts.append("%d evidence phrase(s) not in the card text" % (r["evidence"] - r["evidenceInCard"]))
                if sum(r["labelled"].values()) == 0:
                    acts.append("no labelled test answers")
                r["actions"] = acts
                recs.append(r)
    return recs


def rollup(recs, key):
    g = collections.OrderedDict()
    for r in recs:
        a = g.setdefault(key(r), collections.Counter())
        a["topics"] += 1; a["keyPoints"] += r["keyPoints"]; a["core"] += r["core"]; a["required"] += r["required"]
        a["hand"] += r["hand"]; a["derived"] += r["derived"]; a["none"] += r["none"]; a["noneCore"] += r["noneCore"]
        a["misconceptions"] += r["misconceptions"]; a["evidence"] += r["evidence"]; a["evidenceInCard"] += r["evidenceInCard"]
        a["withAnswers"] += 1 if sum(r["labelled"].values()) else 0
        a["cardRun"] += r["cardTest"] != "not run"; a["cardPass"] += r["cardTest"] == "pass"
    return g


def pct(a, b):
    return "%.0f%%" % (100 * a / b) if b else "-"


def write(recs, out):
    cols = ["grade", "subject", "book", "chapterNumber", "chapterName", "topic", "conceptId", "concept", "keyPoints", "core", "required", "hand", "derived", "none",
            "noneCore", "misconceptions", "evidence", "evidenceInCard", "cardWords", "cardTest", "cardOutcome"]
    with open(out + ".csv", "w", newline="") as fh:
        w = csv.writer(fh)
        w.writerow(cols + ["noReasons", "cardChecksNotYes", "cardCause", "labelledCorrect", "labelledOmission", "labelledMisconception", "labelledOther", "actions"])
        for r in recs:
            w.writerow([r[c] for c in cols] + ["; ".join("%s %d" % kv for kv in sorted(r["noneReasons"].items())),
                       "; ".join("%s=%s" % x for x in r["cardNotYes"]), r["cardCause"], r["labelled"]["correct"], r["labelled"]["omission"],
                       r["labelled"]["misc"], r["labelled"]["other"], " | ".join(r["actions"])])
    lines = ["# Topic report: every class, subject, chapter and topic", "",
             "Generated by `Tools/topic_report.py`. One row per topic (a topic here is one concept in the chapter JSON, 961 in all). Columns: key points (core), required checks,",
             "phrase rules by kind (hand-written / derived / none), evidence phrases that are word for word in the card text, the card-text test (the topic's own card text given as the",
             "answer to the real model: it should pass), test answers on file (correct / missing one fact / misconception), and what to do. The full table with every column is in the CSV.", ""]
    for key, rows in collections.OrderedDict((k, [r for r in recs if (r["grade"], r["subject"], r["chapterNumber"], r["file"]) == k]) for k in
                                             sorted({(r["grade"], r["subject"], r["chapterNumber"], r["file"]) for r in recs}, key=lambda k: (k[0], str(k[1]), str(k[3]), k[2] or 0))).items():
        r0 = rows[0]
        lines += ["## %s · %s · chapter %s: %s" % (r0["grade"], r0["subject"], r0["chapterNumber"], r0["chapterName"]), "",
                  "| Topic | Concept | KP (core) | Req | Rules h/d/none | Evidence in card | Card test | Answers c/o/m | What to do |", "|---|---|---|---|---|---|---|---|---|"]
        for r in rows:
            lines.append("| %s | %s `%s` | %d (%d) | %d | %d/%d/%d | %d/%d | %s | %d/%d/%d | %s |" % (
                r["topic"].replace("|", "/"), r["concept"].replace("|", "/"), r["conceptId"], r["keyPoints"], r["core"], r["required"], r["hand"], r["derived"], r["none"],
                r["evidenceInCard"], r["evidence"], r["cardTest"], r["labelled"]["correct"], r["labelled"]["omission"], r["labelled"]["misc"],
                "; ".join(r["actions"]).replace("|", "/") or "none"))
        lines.append("")
    open(out + ".md", "w").write("\n".join(lines))


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    out = "docs/benchmarks/topic_report"
    if "--out" in sys.argv: out = sys.argv[sys.argv.index("--out") + 1]; args = [a for a in args if a != out]
    recs = build(args[0] if args else None)
    write(recs, out)
    print("topics", len(recs), "->", out + ".csv /.md")
    for title, key in (("class and subject", lambda r: (r["grade"], r["subject"])), ("chapter", lambda r: (r["grade"], r["subject"], r["chapterNumber"], r["chapterName"]))):
        print("\nBy", title)
        for k, a in rollup(recs, key).items():
            print("%-60s topics %3d KP %4d req %4d rules %s none %4d (core %3d) evid-in-card %s card %s/%s w/answers %s" % (
                " ".join(str(x) for x in k), a["topics"], a["keyPoints"], a["required"], pct(a["hand"] + a["derived"], a["required"]), a["none"], a["noneCore"],
                pct(a["evidenceInCard"], a["evidence"]), a["cardPass"], a["cardRun"], pct(a["withAnswers"], a["topics"])))
