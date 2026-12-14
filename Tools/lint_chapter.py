#!/usr/bin/env python3
"""Author-side lint for one chapter JSON, run BEFORE Tools/compile_curriculum.py. No model, writes nothing.

  python3 -I Tools/lint_chapter.py FILE.json [--strict]

The compiler checks that the file is well formed and that every quote is in the book. This lint checks what the compiler does not,
the things that made correct answers fail in the Class 9 and 10 data (see docs/JSON_IMPROVEMENT_REPORT.md):

  ERROR  an evidence phrase of a key point is not word for word in the concept's cardText. The grader gives the model the cardText as
         "the source of truth", so a check that needs something the card does not say cannot be met.
  ERROR  a key point's text is not in the cardText at all (nothing of it is taught on the card).
  WARN   a criterion has more than 30 words or more than 2 parts (";" , "and" lists): split it into one idea per check.
  WARN   a criterion holds a figure or an "e.g./such as" example: a student who understands the idea but not the number or the example
         fails the check. Keep figures and examples out of required criteria unless they ARE the idea.
  WARN   the cardText is longer than 200 words (the model's context is limited) or a core key point has no follow-up question.
  WARN   a concept has no misconception, or a key point has more than 4 required checks.
  WARN   a required check asks for a list of 3 or more things that must all be named, or ends in "and others" / "etc.": make one
         check per item under "minCount:2" (keep it whole only when every item is essential, e.g. what a fire needs to burn).

Exit status 1 when there is an ERROR (or any finding with --strict).
"""
import json
import re
import sys


def words(text):
    return re.sub(r"[^a-z0-9 ]+", " ", text.lower().replace("’", "'").replace("'", "")).split()


def contains(hay, needle):
    n = " ".join(words(needle))
    return bool(n) and (" " + n + " ") in (" " + " ".join(words(hay)) + " ")


LIST_VERB = re.compile(r"^(Names|Lists|Identifies|Mentions|Gives)\b")
SERIES = re.compile(r"[^,;:.]+,\s+[^,;:.]+(?:,\s+[^,;:.]+)*,?\s+and\s+[^,;:.]+")
OPEN_ENDED = re.compile(r"\b(?:and others|and so on)\b|\betc\b")


def asks_for_list(criterion):
    """True when the criterion asks for three or more things to be named together. An "or" list is not one: any item will do."""
    if OPEN_ENDED.search(criterion):
        return True
    plain = re.sub(r"\([^)]*\)", "", criterion)
    if LIST_VERB.match(plain):
        return bool(SERIES.search(plain))
    head, colon, tail = plain.partition(":")
    return bool(colon) and bool(SERIES.match(tail.strip()))


def lint(chapter):
    errors, warns = [], []
    for topic in chapter["topics"]:
        for c in topic["concepts"]:
            cid, card = c["conceptId"], c.get("cardText", "")
            if len(card.split()) > 200:
                warns.append((cid, "cardText has %d words (more than 200)" % len(card.split())))
            if not c.get("misconceptions"):
                warns.append((cid, "no misconception: add the commonest wrong idea students hold about this concept"))
            for kp in c["keyPoints"]:
                kid = kp["id"]
                missing = [e for e in kp["assessment"].get("requiredEvidence", []) if not contains(card, e)]
                for e in missing:
                    errors.append((kid, "evidence phrase not in the cardText: %r" % e))
                body = [w for w in words(kp["text"]) if len(w) > 3]
                if body and sum(1 for w in set(body) if (" " + w + " ") in (" " + " ".join(words(card)) + " ")) / len(set(body)) < 0.6:
                    errors.append((kid, "less than 60% of the key point's words appear in the cardText"))
                if kp.get("role") == "core" and not kp.get("followUp"):
                    warns.append((kid, "core key point without a followUp question"))
                checks = kp["assessment"]["checks"]
                if sum(1 for ch in checks if ch.get("isRequired")) > 4:
                    warns.append((kid, "more than 4 required checks: split the key point"))
                for ch in checks:
                    crit = ch["criterion"]
                    if len(crit.split()) > 30:
                        warns.append((ch["id"], "criterion has %d words (more than 30): one idea per check" % len(crit.split())))
                    parts = [p for p in re.split(r";|, and |\bwhile\b|\bwhereas\b", crit) if p.strip()]
                    if len(parts) > 2:
                        warns.append((ch["id"], "criterion has %d parts: split it" % len(parts)))
                    if ch.get("isRequired") and asks_for_list(crit):
                        warns.append((ch["id"], "criterion asks for a list: one check per item under minCount:2"))
                    if re.search(r"\d", crit):
                        warns.append((ch["id"], "criterion holds a figure: required only if the number IS the idea"))
                    if re.search(r"\be\.g\.|\bsuch as\b|\bfor example\b|\bfor instance\b", crit):
                        warns.append((ch["id"], "criterion holds an example: say what the example shows, not the example"))
    return errors, warns


if __name__ == "__main__":
    path = next(a for a in sys.argv[1:] if not a.startswith("--"))
    errors, warns = lint(json.load(open(path, encoding="utf-8")))
    for w, m in errors: print("ERROR", w, "|", m)
    for w, m in warns: print("WARN ", w, "|", m)
    print("%d error(s), %d warning(s)" % (len(errors), len(warns)))
    sys.exit(1 if errors or (warns and "--strict" in sys.argv) else 0)
