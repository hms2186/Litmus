#!/usr/bin/env python3
"""Leave-one-fact-out answers: every key-point check of a random topic is stated except one.

A "yes" on the left-out check is a wrong tick. The answers use the checks' own wording, so they say nothing about how
well paraphrases are understood; that is measured with the hand-written sets. Seeded; "dev" may be tuned on, "test" not.
"""
import glob, json, random, re, pathlib
ROOT = pathlib.Path(__file__).resolve().parents[2]
rng = random.Random(20261208)

def statement(criterion):
    verb, rest = criterion.rstrip(".").split(" ", 1)
    rest = re.sub(r"^that ", "", rest)
    if verb == "Defines" and " as " in rest:
        term, meaning = rest.split(" as ", 1)
        rest = f"{term} means {meaning}"
    if verb == "Distinguishes":
        rest = "we can tell apart " + rest
    if verb in ("Names", "Gives", "Lists", "Mentions", "Identifies", "Suggests"):
        rest = "there is " + rest
    return rest[0].upper() + rest[1:] + "."

chapters = {}
for f in sorted(glob.glob(str(ROOT / "LitmusApp/Compiled/*.compiled.json"))):
    good = []
    for c in json.loads(pathlib.Path(f).read_text())["concepts"]:
        checks = [ch for k in c["keyPoints"] for ch in (k["checks"] if isinstance(k["checks"], list) else [k["checks"]])]
        reqcore = [ch for k in c["keyPoints"] if k["role"] == "core" for ch in (k["checks"] if isinstance(k["checks"], list) else [k["checks"]]) if ch.get("isRequired")]
        if len(checks) >= 3 and reqcore:
            good.append((c["conceptId"], checks, reqcore))
    if good:
        chapters[f] = good
picked = rng.sample(sorted(chapters), 30)
halves = {"reqcore2": []}
for n, f in enumerate(picked):
    concept, checks, reqcore = rng.choice(chapters[f])
    left_out = rng.choice(reqcore)
    said = [ch for ch in checks if ch["id"] != left_out["id"]]
    name = "reqcore2"
    halves[name].append({"id": f"U{n:02d}", "conceptId": concept, "category": "U", "expectPass": False, "spoken": False,
                         "text": " ".join(statement(ch["criterion"]) for ch in said),
                         "unsaid": [left_out["id"]], "said": [ch["id"] for ch in said]})
for name, answers in halves.items():
    out = ROOT / f"Tools/model_experiments/unsaid_{name}_set.json"
    out.write_text(json.dumps({"note": "Leave-one-fact-out; the left-out check is a required check of a core key point", "answers": answers}, indent=1, ensure_ascii=False))
    print(name, len(answers))
