#!/usr/bin/env python3
"""Draws the random concept samples (fixed seed), so the choice of concepts is not made by hand.

hand: one random concept from each of 40 random chapters. wide: 2 more random concepts from every chapter.
Left out: concepts in earlier answer sets, and the two chapters used for single-chapter pilots.
"""
import glob, json, random, re, pathlib
ROOT = pathlib.Path(__file__).resolve().parents[2]
SEED = 20261130
used = set()
for f in glob.glob(str(ROOT / "Tools/model_experiments/*_set.json")) + glob.glob(str(ROOT / "Tools/DriftBaseline/*.json")) + glob.glob(str(ROOT / "LitmusApp/**/drift_set.json"), recursive=True):
    if "/pool_" not in f:
        used |= set(re.findall(r'"conceptId"\s*:\s*"([^"]+)"', pathlib.Path(f).read_text()))
chapters = {}
for f in sorted(glob.glob(str(ROOT / "LitmusApp/Compiled/*.compiled.json"))):
    name = pathlib.Path(f).name
    if name in ("ncert_science_10_ch1.compiled.json", "ncert_ss_9_ch6.compiled.json"):
        continue
    free = [c for c in json.loads(pathlib.Path(f).read_text())["concepts"] if c["conceptId"] not in used]
    if free:
        chapters[name] = free

def draw():
    rng = random.Random(SEED)
    picked = rng.sample(sorted(chapters), 40)
    hand = [(n, rng.choice(chapters[n])) for n in picked]
    taken = {c["conceptId"] for _, c in hand}
    wide = []
    for n in sorted(chapters):
        rest = [c for c in chapters[n] if c["conceptId"] not in taken]
        wide += [(n, c) for c in rng.sample(rest, min(2, len(rest)))]
    return hand, wide
