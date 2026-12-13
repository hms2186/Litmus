#!/usr/bin/env python3
"""Summarises one stress-run result file against the held-out benchmark (Tools/model_experiments/heldout_set.json).

Usage:  python3 -I Tools/benchmark_summary.py RESULT.jsonl [BASELINE.jsonl]

RESULT.jsonl comes from  Tools/run_benchmark.sh OUT.jsonl  (the real on-device model, shipped configuration).
With a second file the per-answer differences are listed (gained, lost passes).

Metrics (see docs/MODEL_REPORT.md, section "Standing benchmark"):
  correct answers that pass           higher is better (also split: spoken-style answers)
  misconception answers that pass     must stay 0
  core-omission answers that pass     lower is better (a fact of a core key point is missing)
  supporting-omission answers pass    information only: the app lets these pass by design
  wrong-topic passes                  must stay 0
"""
import glob, json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def walk(o):
    if isinstance(o, dict):
        if "keyPoints" in o and "conceptId" in o:
            yield o
        for v in o.values():
            yield from walk(v)
    elif isinstance(o, list):
        for x in o:
            yield from walk(x)


def check_roles():
    roles = {}
    for f in glob.glob(os.path.join(ROOT, "LitmusApp", "Resources", "Chapters", "**", "*.json"), recursive=True):
        for c in walk(json.load(open(f))):
            for kp in c["keyPoints"]:
                for ch in kp["assessment"]["checks"]:
                    roles[ch["id"]] = kp.get("role")
    return roles


def load(path):
    return [json.loads(l) for l in open(path) if l.strip()]


def metrics(rows, answers, roles):
    own = {r["id"]: r for r in rows if r.get("run") == "own"}
    m = {"correct": [0, 0], "spoken": [0, 0], "misconception": [0, 0], "core_omission": [0, 0], "support_omission": [0, 0]}
    for a in answers:
        r = own.get(a["id"])
        if r is None:
            continue
        passed = r["passed"]
        if a["expectPass"]:
            m["correct"][1] += 1
            m["correct"][0] += passed
            if a.get("spoken"):
                m["spoken"][1] += 1
                m["spoken"][0] += passed
        elif a["category"] == "M":
            m["misconception"][1] += 1
            m["misconception"][0] += passed
        elif a["category"] == "U":
            core = any(roles.get(u) == "core" for u in a.get("unsaid", []))
            k = "core_omission" if core else "support_omission"
            m[k][1] += 1
            m[k][0] += passed
    wrong = [r for r in rows if r.get("run") == "wrongTopic"]
    m["wrong_topic_passes"] = sum(r["outcome"].startswith(("mastered", "likelyMastered")) for r in wrong)
    m["wrong_topic_rows"] = len(wrong)
    m["wrong_topic_green"] = sum(int(r["green"]) for r in wrong)
    m["seconds"] = round(sum(r["seconds"] for r in own.values()) / max(1, len(own)), 1)
    return m


def show(name, m):
    f = lambda k: f"{m[k][0]} / {m[k][1]}"
    print(f"{name}")
    print(f"  correct answers that pass            {f('correct')}   (spoken style {f('spoken')})")
    print(f"  misconception answers that pass      {f('misconception')}   (must be 0)")
    print(f"  core-omission answers that pass      {f('core_omission')}   (lower is better)")
    print(f"  supporting-omission answers that pass {f('support_omission')}   (allowed by design)")
    print(f"  wrong-topic passes                   {m['wrong_topic_passes']} of {m['wrong_topic_rows']} answers, green rows {m['wrong_topic_green']}   (must be 0 passes)")
    print(f"  mean seconds per answer              {m['seconds']}")


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    answers = json.load(open(os.path.join(ROOT, "Tools", "model_experiments", "heldout_set.json")))["answers"]
    roles = check_roles()
    cur = load(sys.argv[1])
    show(os.path.basename(sys.argv[1]), metrics(cur, answers, roles))
    if len(sys.argv) > 2:
        base = load(sys.argv[2])
        show(os.path.basename(sys.argv[2]) + " (baseline)", metrics(base, answers, roles))
        b = {r["id"]: r for r in base if r.get("run") == "own"}
        c = {r["id"]: r for r in cur if r.get("run") == "own"}
        gained = [i for i in c if c[i]["passed"] and not b[i]["passed"]]
        lost = [i for i in c if b[i]["passed"] and not c[i]["passed"]]
        print(f"gained {len(gained)}: {gained}\nlost {len(lost)}: {lost}")


if __name__ == "__main__":
    main()
