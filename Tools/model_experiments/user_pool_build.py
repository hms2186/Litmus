#!/usr/bin/env python3
"""Turns the pool supplied on 30 Nov (user_pool_original.tsv: id, expected label, style, answer) into a runnable set.

Concepts were chosen before any answer was graded. Topics that span two app concepts are graded against one of them.
"""
import json, pathlib, collections
HERE = pathlib.Path(__file__).resolve().parent
CONCEPT = {"fed_routes": "civ10_ch2_t1_c3", "fed_vert": "civ10_ch1_t3_c2", "geo_soil": "geo10_ch1_t6_c2",
           "geo_erosion": "geo10_ch1_t7_c1",   # topic also covers conservation (t7_c2)
           "eco_money": "eco10_ch3_t2_c1",     # Currency as Money
           "eco_credit": "eco10_ch3_t6_c1",    # topic also covers the debt trap (t4_c1)
           "sci_atom": "sci9_ch8_t5_c2",       # Valency; topic also covers atomic number (t4_c2)
           "sci_motion": "sci9_ch4_t2_c3"}     # Average Acceleration; topic also covers uniform motion (t2_c1)
# sci_matter (evaporation) has no concept in the app's chapters
rows, skipped = [], []
for line in (HERE / "user_pool_original.tsv").read_text().splitlines():
    i, expected, style, text = line.split("\t")
    prefix = i.rsplit("_", 1)[0]
    if prefix not in CONCEPT:
        skipped.append(i); continue
    spoken = style.startswith("spoken")
    category = ("S" if spoken else "P") if expected == "pass" else {"partial": "partial", "misconception": "misc", "keyword_list": "keyword", "off_topic": "offtopic"}[expected]
    rows.append({"id": i, "conceptId": CONCEPT[prefix], "category": category, "expectPass": expected == "pass", "spoken": spoken, "text": text})
(HERE / "user_pool_set.json").write_text(json.dumps({"answers": rows}, indent=1) + "\n")
print(f"runnable {len(rows)} | no matching concept: {skipped}")
print(collections.Counter(r["category"] for r in rows))
