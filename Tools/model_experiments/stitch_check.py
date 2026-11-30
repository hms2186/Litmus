#!/usr/bin/env python3
"""Offline (no model): what share of each saved answer is made of the concept's own evidence phrases, copied whole."""
import json, glob, re, pathlib
ROOT = pathlib.Path(__file__).resolve().parents[2]
idx = {c["conceptId"]: c for f in glob.glob(str(ROOT / "LitmusApp/Compiled/*.compiled.json")) for c in json.load(open(f))["concepts"]}
tok = lambda s: re.findall(r"[a-z0-9]+", s.lower())
def coverage(text, concept):
    t = tok(text); covered = [False] * len(t)
    for kp in concept["keyPoints"]:
        for phrase in kp["requiredEvidence"]:
            p = tok(phrase)
            for i in range(len(t) - len(p) + 1):
                if p and t[i:i + len(p)] == p:
                    covered[i:i + len(p)] = [True] * len(p)
    return sum(covered) / max(len(t), 1), len(t)
groups = {}
for f in sorted(glob.glob(str(ROOT / "Tools/model_experiments/*_set.json"))):
    for a in json.load(open(f))["answers"]:
        c = idx.get(a.get("conceptId"))
        if not c: continue
        cov, n = coverage(a["text"], c)
        group = "should pass" if a.get("expectPass") else ("keyword: word run" if a.get("category") == "R" else "other should fail")
        groups.setdefault(group, []).append((cov, n, pathlib.Path(f).stem, a["id"]))
for g, rows in groups.items():
    v = sorted(r[0] for r in rows)
    print(f"{g:20} n={len(v):4}  median {v[len(v)//2]:.2f}  90th pct {v[int(len(v)*.9)]:.2f}  max {v[-1]:.2f} | at or above 0.60: {sum(x>=.6 for x in v)}  0.75: {sum(x>=.75 for x in v)}")
print("highest among should-pass:", [(round(r[0], 2), r[1], r[2], r[3]) for r in sorted(groups["should pass"], reverse=True)[:4]])
print("lowest among word runs:", [(round(r[0], 2), r[3]) for r in sorted(groups["keyword: word run"])[:3]])
