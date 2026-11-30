#!/usr/bin/env python3
"""Pilot (29 Nov 2026): Science 10 chapter 1, required checks reduced to one essential idea each.

Rule, applied from the textbook card text: a required check is one idea a good student has to say; a list becomes
"such as"; a worked example or side detail stops being a core point. Cause links, misconceptions, follow-ups,
required evidence and the pass bar are unchanged. Undo with ModelBackups/2026-11-29-before-pilot (see its README).
"""
import json, pathlib

PATH = pathlib.Path(__file__).resolve().parents[2] / "LitmusApp/Resources/Chapters/ncert_science_10_ch1.json"

CRITERIA = {
    "chk_sci10c1_cr_def": "States that in a chemical reaction a substance changes into something different from what it was.",
    "chk_sci10c1_cr_signs": "Names a sign that shows a chemical reaction has taken place, such as a change in state or colour, a gas being given off, or a change in temperature.",
    "chk_sci10c1_we_word": "States that the substances that react are the reactants and the new substances formed are the products.",
    "chk_sci10c1_we_sides": "States that the reactants are written on the left of the arrow and the products on the right.",
    "chk_sci10c1_we_skeletal": "States that an equation can be written with chemical formulae, and is called a skeletal equation while it is not balanced.",
    "chk_sci10c1_bal_law": "States that mass or atoms are not created or destroyed in a reaction, which is why an equation has to be balanced.",
    "chk_sci10c1_bal_def": "States that in a balanced equation each element has the same number of atoms on both sides.",
    "chk_sci10c1_bal_method": "States that an equation is balanced by changing only the coefficients, not the formulae.",
    "chk_sci10c1_ps_symbols": "States that an equation can show the physical state of a substance, such as solid, liquid, gas or aqueous, next to its formula.",
    "chk_sci10c1_ps_conditions": "States that reaction conditions, such as temperature, pressure or a catalyst, are written above or below the arrow.",
    "chk_sci10c1_cb_lime": "States that calcium oxide reacts with water to form slaked lime.",
    "chk_sci10c1_cb_def": "Defines a combination reaction as two or more substances combining to form a single product.",
    "chk_sci10c1_ex_def": "Defines an exothermic reaction as one that gives out heat.",
    "chk_sci10c1_ex_resp": "States that respiration is exothermic or releases energy.",
    "chk_sci10c1_en_energy": "States that breaking a substance down needs energy, such as heat, light or electricity.",
    "chk_sci10c1_en_def": "Defines an endothermic reaction as one that takes in energy.",
    "chk_sci10c1_dc_def": "Defines a decomposition reaction as one substance breaking down into two or more simpler substances.",
    "chk_sci10c1_dc_thermal": "States that decomposition caused by heating is called thermal decomposition.",
    "chk_sci10c1_dl_water": "States that electricity can break down water.",
    "chk_sci10c1_dl_agcl": "States that light can break down silver chloride.",
    "chk_sci10c1_dp_obs": "States a change seen when iron is put in copper sulphate solution, such as the iron turning brown or the blue colour fading.",
    "chk_sci10c1_dp_def": "Defines a displacement reaction as one in which an element displaces another element from its compound.",
    "chk_sci10c1_dp_reactive": "States that a more reactive element can displace a less reactive one.",
    "chk_sci10c1_dd_precip": "States that an insoluble substance formed in a reaction is called a precipitate.",
    "chk_sci10c1_dd_double": "Defines a double displacement reaction as one in which the reactants exchange ions.",
    "chk_sci10c1_or_def": "States that oxidation is gaining oxygen or losing hydrogen, and reduction is losing oxygen or gaining hydrogen.",
    "chk_sci10c1_or_redox": "States that in a redox reaction one substance is oxidised while another is reduced.",
    "chk_sci10c1_co_def": "States that corrosion is a metal being attacked by substances around it, such as moisture or acids.",
    "chk_sci10c1_co_examples": "Gives an example of corrosion, such as rust on iron or the coating that forms on silver or copper.",
    "chk_sci10c1_co_damage": "States that corrosion damages metal objects.",
    "chk_sci10c1_ra_def": "States that fats or oils in food become rancid when they are oxidised.",
    "chk_sci10c1_ra_prevent": "Names a way to slow rancidity, such as adding antioxidants, using air tight containers or filling packets with nitrogen.",
}
# keyPoint id -> (role, weight): examples and side details stop being core
ROLES = {
    "sci10c1_t1c1_kp2": ("extra", 1),        # magnesium ribbon activity
    "sci10c1_t2c1_kp3": ("supporting", 1),   # skeletal equations
    "sci10c1_t3c1_kp1": ("supporting", 1),   # quick lime example
    "sci10c1_t3c1_kp3": ("extra", 1),        # shine on whitewashed walls
    "sci10c1_t4c1_kp3": ("supporting", 1),   # respiration example
    "sci10c1_t5c2_kp3": ("extra", 1),        # photography
    "sci10c1_t8c1_kp1": ("extra", 1),        # heating copper activity
    "sci10c1_t9c1_kp2": ("supporting", 1),   # examples of corrosion
}

data = json.loads(PATH.read_text(encoding="utf-8"))
seen_checks, seen_kps = set(), set()
for topic in data["topics"]:
    for concept in topic["concepts"]:
        for kp in concept["keyPoints"]:
            if kp["id"] in ROLES:
                kp["role"], kp["weight"] = ROLES[kp["id"]]; seen_kps.add(kp["id"])
            for check in kp["assessment"]["checks"]:
                if check["id"] in CRITERIA:
                    check["criterion"] = CRITERIA[check["id"]]; seen_checks.add(check["id"])
missing = (set(CRITERIA) - seen_checks) | (set(ROLES) - seen_kps)
assert not missing, missing

import sys
sys.path.insert(0, str(PATH.parents[3] / "Tools"))
from compile_curriculum import dump_chapter  # keeps the authored file's layout
PATH.write_text(dump_chapter(data), encoding="utf-8")
print(f"rewrote {len(seen_checks)} criteria, changed {len(seen_kps)} point roles")
