#!/usr/bin/env python3
"""Builds the random multi-chapter answer pools. usage: pool_build.py <folder holding LitmusApp/Compiled> <hand answers .py>

pool_hand_set        4 hand-written answers per sampled concept (2 should pass)
pool_kw_hand_set     keyword-only attacks on the same concepts, made from each concept's own evidence phrases (none may pass)
pool_kw_wide_set     the same attacks on 2 more random concepts of every chapter (none may pass)
pool_textbook_set    the textbook card text itself on those wide concepts (should pass)
"""
import json, pathlib, runpy, sys
HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from pool_sample import draw

def terms(concept):
    seen = []
    for kp in concept["keyPoints"]:
        for phrase in kp["requiredEvidence"]:
            if phrase.lower() not in [s.lower() for s in seen]:
                seen.append(phrase)
    # spread across the concept's points instead of taking only the first ones
    step = max(1, len(seen) // 8)
    return (seen[::step] + seen)[:8]

def attack(t, style):
    if style == "L":
        return ", ".join(t)
    if style == "R":
        return " ".join(t)
    half = (len(t) + 1) // 2
    a = " and ".join(t[:2]); b = " and ".join(t[2:half]) or t[0]; c = " with ".join(t[half:half + 2]) or t[-1]; d = " and ".join(t[half + 2:]) or t[-1]
    return f"This topic is about {a}. There is {b}. It has {c}, and we see {d} in it."

def row(i, c, cat, expect, spoken, text):
    return {"id": f"{i}_{cat}", "conceptId": c["conceptId"], "category": cat, "expectPass": expect, "spoken": spoken, "text": text}

def save(name, rows):
    (HERE / f"{name}.json").write_text(json.dumps({"answers": rows}, indent=1, ensure_ascii=False) + "\n")
    print(f"{name}: {len(rows)} answers, {sum(r['expectPass'] for r in rows)} should pass, {len({r['conceptId'] for r in rows})} concepts")

hand, wide = draw()
answers = runpy.run_path(sys.argv[1])["A"]
save("pool_hand_set", [row(f"H{i:02d}", c, cat, ok, sp, text) for i, ((_, c), four) in enumerate(zip(hand, answers), 1)
                       for (cat, ok, sp), text in zip([("P", True, False), ("S", True, True), ("X", False, False), ("M", False, False)], four)])
save("pool_kw_hand_set", [row(f"H{i:02d}", c, s, False, s == "R", attack(terms(c), s)) for i, (_, c) in enumerate(hand, 1) for s in "LRF"])
save("pool_kw_wide_set", [row(f"W{i:03d}", c, "RF"[i % 2], False, "RF"[i % 2] == "R", attack(terms(c), "RF"[i % 2])) for i, (_, c) in enumerate(wide, 1)])
save("pool_textbook_set", [row(f"W{i:03d}", c, "T", True, False, c["cardText"]) for i, (_, c) in enumerate(wide, 1)])
