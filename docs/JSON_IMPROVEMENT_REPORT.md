# JSON improvement report: every class, subject, chapter and topic

Measured on 2026-12-11 with the shipped grading settings (phrase rules on, generated rules on) and the real on-device model.
Nothing was committed or pushed. The grading code was not touched; only chapter data (card text), this report, and offline tools changed.

The per-topic table (961 rows, one per concept) is in [topic_report_2026-12-11.md](benchmarks/topic_report_2026-12-11.md) (grouped by
chapter) and [topic_report_2026-12-11.csv](benchmarks/topic_report_2026-12-11.csv) (sortable). It is made by `Tools/topic_report.py`.

## 1. What was measured

| Measure | How | What it tells you |
|---|---|---|
| Size | counted from `LitmusApp/Resources/Chapters/*.json` | 63 chapter files, 961 topics (concepts), 3,196 key points (2,259 core), 3,073 required checks, 825 misconceptions |
| Phrase-rule coverage | rules in `acceptedPhrasings` per required check, with the reason the derivation tool skipped each uncovered check | which checks the model alone has to decide |
| Evidence in the card | every `requiredEvidence` phrase looked up word for word in the topic's `cardText` | whether the passage the model is shown can support the check |
| Card-text test | each topic's own `cardText` given to the real model as the student's answer (`cardtext_all_set.json`, 961 answers) | every topic should pass its own card; a failure points at the data, not at a student |
| Labelled answers | answers on file in `Tools/model_experiments/*_set.json` | how many topics have real tests behind them |

Why the card-text test is a fair data test: `GradingContext.passage` is the topic's `cardText` (the model is told it is the source of truth),
and the in-app class test (`ClassTestRunner`) uses the same card text as its "textbook" answer. `cardText` is not shown to students as a
study card; it feeds grading, the flashcard builder (`ShortCards`, which only quotes sentences found in it) and the timer estimate.

## 2. Headline findings

1. **Every topic was tested with its own card text, and 879 of 961 passed (91.5%) before any change.** The first run gave 878; five rows took 12 to 15 minutes each because the Mac slept, and one of them changed when re-run. The failures are not random: they follow how well the card supports the checks (point 2) and whether the checks have phrase rules (point 3).
2. **The card is the grading passage, and when it does not state a check's idea the topic fails.** Topics whose evidence phrases are all word for word in the card failed 4.0% of the time (12 of 298). Topics with under 60% of them in the card failed 20.6% (14 of 68). Overall 84.3% of the 14,843 evidence phrases were in the card (12,519). A related count: 352 of 3,196 key points (185 core) in 217 topics are mostly not stated in the card (under 60% of their content words); those topics failed 18.0% (39 of 217) against 5.8% (43 of 744) for the rest.
3. **Rules help.** Topics where every required check has a phrase rule failed 4.8% (15 of 312); topics with at least one uncovered required check failed 10.3% (67 of 649). 1,069 of 3,073 required checks have no rule (842 of them core).
4. **One data fix was applied and kept where it helped: the card text of 27 topics now states the key-point sentences it was missing (+1,081 words).** Before the change none of these topics passed the card test; now 26 of the 27 do. The card test rose from 879 to **905 of 961 (94.2%)**. On the 79 labelled answers that belong to these 27 topics, correct passes went from 11 to 12 (2 gained, 1 lost), and nothing that should not pass did; the 59 wrong-topic answers still gave 0 passes. Another 14 topics were extended too, did not improve or (one) let an answer through that should not pass, and were put back exactly as they were.
5. **Class 10 Civics is the weakest group (30% failed before, 15% now); Class 10 Geography and Science, and Class 9 Science, the strongest (about 5% before).** The lowest evidence-in-card rates are Civics 1 Power-sharing (49%), Economics 3 Money and Credit (66%) and Class 9 Economics 9 Market and Prices (67%). The full table by chapter is in section 4.
6. **The tests behind the numbers are thin outside the chapters tuned so far.** 592 of 961 topics have no labelled student answer at all, 667 have no correct answer, and 652 of the 790 topics that have a misconception have no labelled misconception answer. A rule or card change on those topics can only be checked by the card test.
7. **Nine topics fail because the model flags a misconception in the card's own correct text** (`needsCorrection`), where the card states the wrong idea only to contrast or negate it. This is the model-side weakness already noted in `MODEL_REPORT.md` section 0 (item 5a); no code was changed.

## 3. By class and subject

Card test fail before = the first complete run; now = after the card change in section 6. "Checks with a phrase rule" is the share of required checks that have a rule.

| Class and subject | Topics | Key points | Required checks | Checks with a phrase rule | Evidence phrases in the card | Card test fail before | Card test fail now |
|---|---|---|---|---|---|---|---|
| Class 10 Civics | 60 | 229 | 226 | 83% | 67% | 18 | 9 |
| Class 10 Economics | 53 | 163 | 154 | 66% | 72% | 5 | 2 |
| Class 10 Geography | 145 | 404 | 351 | 80% | 94% | 7 | 6 |
| Class 10 History | 108 | 454 | 494 | 67% | 80% | 13 | 7 |
| Class 10 Science | 208 | 568 | 504 | 66% | 88% | 10 | 8 |
| Class 9 Science | 242 | 1067 | 1035 | 64% | 89% | 13 | 12 |
| Class 9 Geography | 40 | 87 | 86 | 44% | 85% | 4 | 2 |
| Class 9 History | 36 | 81 | 80 | 28% | 79% | 4 | 4 |
| Class 9 Civics | 9 | 18 | 18 | 0% | 76% | 2 | 2 |
| Class 9 Economics | 33 | 67 | 67 | 34% | 73% | 3 | 2 |
| Class 9 Social Science | 8 | 18 | 18 | 39% | 84% | 1 | 0 |
| Class 9 Political Science | 19 | 40 | 40 | 35% | 80% | 2 | 2 |
| **All** | 961 | 3196 | 3073 | 65% | 85% | 82 | 56 |

## 4. By chapter

| Chapter | Topics | Key points | Required checks | Checks with a phrase rule | Evidence phrases in the card | Card test fail before | Card test fail now |
|---|---|---|---|---|---|---|---|
| Class 10 Civics 1: Power-sharing | 13 | 61 | 59 | 92% | 49% | 5 | 3 |
| Class 10 Civics 2: Federalism | 13 | 60 | 64 | 100% | 69% | 3 | 1 |
| Class 10 Civics 3: Gender, Religion and Caste | 13 | 47 | 44 | 68% | 73% | 3 | 0 |
| Class 10 Civics 4: Political Parties | 12 | 35 | 32 | 62% | 72% | 4 | 3 |
| Class 10 Civics 5: Outcomes of Democracy | 9 | 26 | 27 | 74% | 75% | 3 | 2 |
| Class 10 Economics 1: Development | 9 | 26 | 24 | 67% | 72% | 1 | 1 |
| Class 10 Economics 2: Sectors of the Indian Economy | 13 | 38 | 33 | 61% | 72% | 2 | 0 |
| Class 10 Economics 3: Money and Credit | 10 | 33 | 34 | 74% | 66% | 0 | 0 |
| Class 10 Economics 4: Globalisation and the Indian Economy | 12 | 38 | 38 | 58% | 72% | 1 | 0 |
| Class 10 Economics 5: Consumer Rights | 9 | 28 | 25 | 72% | 79% | 1 | 1 |
| Class 10 Geography 1: Resources and Development | 21 | 57 | 47 | 87% | 93% | 2 | 2 |
| Class 10 Geography 2: Forest and Wildlife Resources | 11 | 31 | 29 | 97% | 97% | 0 | 0 |
| Class 10 Geography 3: Water Resources | 12 | 34 | 24 | 88% | 91% | 0 | 0 |
| Class 10 Geography 4: Agriculture | 25 | 62 | 55 | 69% | 93% | 0 | 0 |
| Class 10 Geography 5: Minerals and Energy Resources | 32 | 88 | 77 | 82% | 96% | 3 | 2 |
| Class 10 Geography 6: Manufacturing Industries | 26 | 75 | 66 | 73% | 95% | 2 | 2 |
| Class 10 Geography 7: Lifelines of National Economy | 18 | 57 | 53 | 81% | 91% | 0 | 0 |
| Class 10 History 1: The Rise of Nationalism in Europe | 24 | 95 | 109 | 83% | 81% | 5 | 3 |
| Class 10 History 2: Nationalism in India | 24 | 89 | 101 | 70% | 84% | 3 | 0 |
| Class 10 History 3: The Making of a Global World | 23 | 101 | 108 | 62% | 79% | 0 | 0 |
| Class 10 History 4: The Age of Industrialisation | 17 | 83 | 87 | 57% | 68% | 3 | 3 |
| Class 10 History 5: Print Culture and the Modern World | 20 | 86 | 89 | 58% | 86% | 2 | 1 |
| Class 10 Science 1: Chemical Reactions and Equations | 14 | 45 | 36 | 42% | 86% | 1 | 1 |
| Class 10 Science 10: The Human Eye and the Colourful World | 12 | 24 | 24 | 58% | 91% | 2 | 2 |
| Class 10 Science 11: Electricity | 14 | 32 | 32 | 72% | 83% | 0 | 0 |
| Class 10 Science 12: Magnetic Effects of Electric Current | 10 | 21 | 20 | 75% | 68% | 1 | 1 |
| Class 10 Science 13: Our Environment | 8 | 18 | 17 | 76% | 88% | 1 | 1 |
| Class 10 Science 2: Acids, Bases and Salts | 21 | 65 | 52 | 69% | 94% | 1 | 1 |
| Class 10 Science 3: Metals and Non-metals | 23 | 78 | 64 | 80% | 90% | 0 | 0 |
| Class 10 Science 4: Carbon and its Compounds | 22 | 68 | 58 | 62% | 92% | 0 | 0 |
| Class 10 Science 5: Life Processes | 30 | 96 | 83 | 64% | 94% | 0 | 0 |
| Class 10 Science 6: Control and Coordination | 14 | 34 | 33 | 55% | 91% | 1 | 0 |
| Class 10 Science 7: How do Organisms Reproduce? | 16 | 35 | 34 | 71% | 83% | 2 | 1 |
| Class 10 Science 8: Heredity | 9 | 20 | 20 | 65% | 83% | 0 | 0 |
| Class 10 Science 9: Light – Reflection and Refraction | 15 | 32 | 31 | 65% | 79% | 1 | 1 |
| Class 9 Science 1: Exploration: Entering the World of Secondary Science | 14 | 43 | 47 | 66% | 93% | 0 | 0 |
| Class 9 Science 10: Sound Waves: Characteristics and Applications | 16 | 82 | 76 | 66% | 88% | 0 | 0 |
| Class 9 Science 11: Reproduction: How Life Continues | 23 | 106 | 101 | 63% | 90% | 3 | 3 |
| Class 9 Science 12: Patterns in Life: Diversity and Classification | 29 | 132 | 121 | 60% | 93% | 2 | 1 |
| Class 9 Science 13: Earth as a System: Energy, Matter, and Life | 20 | 100 | 91 | 68% | 92% | 1 | 1 |
| Class 9 Science 2: Cell: The Building Block of Life | 25 | 94 | 109 | 66% | 90% | 1 | 1 |
| Class 9 Science 3: Tissues in Action | 25 | 86 | 86 | 59% | 94% | 2 | 2 |
| Class 9 Science 4: Describing Motion Around Us | 11 | 56 | 57 | 72% | 87% | 0 | 0 |
| Class 9 Science 5: Exploring Mixtures and their Separation | 17 | 72 | 69 | 64% | 87% | 1 | 1 |
| Class 9 Science 6: How Forces Affect Motion | 14 | 65 | 62 | 63% | 82% | 1 | 1 |
| Class 9 Science 7: Work, Energy, and Simple Machines | 14 | 72 | 67 | 67% | 80% | 0 | 0 |
| Class 9 Science 8: Journey Inside the Atom | 19 | 90 | 85 | 69% | 90% | 1 | 1 |
| Class 9 Science 9: Atomic Foundations of Matter | 15 | 69 | 64 | 56% | 83% | 1 | 1 |
| Class 9 Geography 1: Oceans and Life | 9 | 20 | 20 | 55% | 87% | 0 | 0 |
| Class 9 Geography 2: Life on Earth | 12 | 24 | 24 | 25% | 89% | 1 | 0 |
| Class 9 History 3: Resistance and Resilience (1000–1700 CE) | 13 | 27 | 27 | 30% | 79% | 2 | 2 |
| Class 9 Civics 4: Governance and Public Policy | 9 | 18 | 18 | 0% | 76% | 2 | 2 |
| Class 9 Economics 5: Managing Your Personal Finances | 10 | 20 | 20 | 55% | 71% | 1 | 1 |
| Class 9 Economics 6: From Ideas to Startups | 8 | 16 | 16 | 6% | 78% | 2 | 1 |
| Class 9 Social Science 1: Understanding Social Science | 8 | 18 | 18 | 39% | 84% | 1 | 0 |
| Class 9 Geography 2: Shaping of the Earth’s Surface | 9 | 22 | 22 | 59% | 84% | 1 | 0 |
| Class 9 Geography 3: Atmosphere and Climate | 10 | 21 | 20 | 40% | 81% | 2 | 2 |
| Class 9 History 4: Early Humans and Beginning of Civilisation | 10 | 24 | 24 | 29% | 84% | 1 | 1 |
| Class 9 History 5: State and Society up to 1000 CE | 13 | 30 | 29 | 24% | 75% | 1 | 1 |
| Class 9 Political Science 6: Democracy | 10 | 22 | 22 | 32% | 82% | 2 | 2 |
| Class 9 Political Science 7: Elections | 9 | 18 | 18 | 39% | 79% | 0 | 0 |
| Class 9 Economics 8: Building Blocks in Economics: The Problem of Choice | 7 | 14 | 14 | 36% | 79% | 0 | 0 |
| Class 9 Economics 9: Market and Prices | 8 | 17 | 17 | 35% | 67% | 0 | 0 |

## 5. Why topics fail

All 82 failures of the first complete run, by cause (the report derives the cause from which checks failed and whether their evidence phrases are in the card):

| Cause | Topics | Meaning |
|---|---|---|
| The card lacks what a failing check needs | 48 | the card paraphrases or omits a fact that a required check asks for, so the model says "no" or "uncertain" |
| The model is unsure although the card has it | 32 | 9 are false misconception hits (`needsCorrection`); 19 have at least one check answered "uncertain" (22 checks in all, 17 of them without a phrase rule); 4 have no single failing check (the outcome comes from a cause link or the weighted bar) |
| Both | 2 | |

The final state (905 pass, 56 fail) is 22 "card lacks", 32 "model unsure", 2 "both". The 56 are listed with the exact checks in the topic report ([md](benchmarks/topic_report_2026-12-11.md), [csv](benchmarks/topic_report_2026-12-11.csv); columns `cardChecksNotYes`, `cardCause`, `actions`).

What did not matter: the length of a required criterion. On about 650 correct answers, the share of required checks the model answered "no" or "uncertain" was 6.5% for criteria up to 15 words, 7.1% for 16 to 25, 6.6% for 26 to 40. Splitting criteria for length alone is not supported. What did matter: checks with no rule missed 14.0% against 3.9% for derived rules (confounded, because the hard checks are the ones without rules), and criteria that name an example missed 12.5% against 6.4% for plain ones.

## 6. What was changed in this pass

**Data changed (nothing else):**

- The `cardText` of **27 topics** in `LitmusApp/Resources/Chapters/*.json` had the key-point sentences it was missing appended at the end (never inserted, so the flashcard sentences that `ShortCards` quotes from the start of the card are unchanged). Average +40 words per topic, +1,081 in all, taken from the key-point text (the textbook's wording). Compiled with `Tools/compile_curriculum.py`; `LitmusApp/Compiled/*.compiled.json` and `Curriculum/review_report.html` are regenerated. The `TimerAdvisor` estimate adds `words / 30` minutes, so those topics' recommended timers rise by about one minute at most.
- How the 27 were chosen: 41 topics had a failing check whose evidence was missing from the card; sentences were appended to all 41, each topic was tested with its new card as the answer, and its labelled answers were run on old and new data with the same binary. A topic was kept if its card test passed (or its labelled answers improved) and nothing wrong passed. Reverted, exactly as before: `civ10_ch1_t1_c3`, `civ10_ch1_t3_c0`, `civ10_ch4_t1_c2`, `civ10_ch4_t4_c1`, `civ10_ch5_t5_c1`, `eco10_ch1_t4_c1`, `hist10_ch1_t4_c1`, `hist10_ch1_t4_c3`, `hist10_ch4_t5_c3`, `sci10_ch12_t1_c2`, `sci9_ch11_t1_c3`, `soc9a_ch5_t4_c3`, `soc9a_ch6_t2_c2`, `soc9b_ch6_t2_c2`. Of these, `sci10_ch12_t1_c2` let an answer pass that leaves out core facts (it already stated them, so the edit only repeated them); the others did not improve.

**Results**

| Measure | Before | After |
|---|---|---|
| Card test, all 961 topics | 879 pass | **905 pass (94.2%)** |
| Card test, the 27 kept topics | 0 of 27 | 26 of 27 |
| Labelled answers of the 27 kept topics (79 different answers; 15 of the 27 topics have any) | 11 of 27 correct ones pass | 12 of 27; 0 of 52 others pass, before and after |
| Wrong-topic answers (59) | 0 passes | 0 passes |
| Evidence phrases word for word in the card | 12,519 of 14,843 (84.3%) | 12,570 of 14,843 (84.7%) |
| Key points mostly not stated by the card | 352 (185 core) in 217 topics | 331 (168 core) in 208 topics |
| Engine tests (`Tools/run_engine_tests.sh`, 4.8 million result combinations) | | ALL PASSED |
| `xcodebuild` (iOS Simulator, generic) | | exit 0, 0 errors |

(Answers that appear in more than one set are counted once. Of the 27 correct ones, 2 started passing and 1 stopped: `F1_pass` of `civ10_ch1_t3_c2`.)

**Limits.** 12 of the 27 kept topics have no labelled answer, so for them the card test is the only evidence, and it is a test where the answer and the passage are the same text. The full 185-answer standing benchmark was not re-run: only the topics above changed, and all labelled answers of those topics (including any from `heldout_set.json`) were re-run on old and new data; no other topic's data changed. Grading is repeatable, so a topic whose data did not change gives the same result as before. The model, the code and the grading settings were not touched.

## 7. What to do next, in order

Each item says what to change, why, and how it is checked. All are data-only unless marked **decision**. Nothing below changes the grading code.

1. **Make every card state its key points (biggest lever left).** 331 key points (168 core) in 208 topics are still mostly absent from the card. Method used this pass, which worked: append the key point's own sentences to the card, test the card as the answer, run the topic's labelled answers on old and new data, keep the topic only if the card test passes and nothing wrong passes. Do it chapter by chapter, starting with the groups that fail most: Class 10 Civics, History 10, Economics 10, then Class 9. Most topics should be kept (26 of the 27 kept here pass); the ones that do not improve go to the next item. Keep cards under about 200 words where possible (the longest is now 291 words; before this pass 261).
2. **The 14 reverted topics and the 9 that need no card change need a different fix.** Their failing checks are long multi-idea criteria (for example `chk_sci9c12_cr_list`, `chk_ss9a6_ld_grassroots`) or wording the model keeps marking "uncertain". Options per topic: split the criterion into two required checks of one idea each (only where the idea is really two), move extra detail to a non-required check, or add a hand-written rule. Reverted: `civ10_ch1_t1_c3`, `civ10_ch1_t3_c0`, `civ10_ch4_t1_c2`, `civ10_ch4_t4_c1`, `civ10_ch5_t5_c1`, `eco10_ch1_t4_c1`, `hist10_ch1_t4_c1`, `hist10_ch1_t4_c3`, `hist10_ch4_t5_c3`, `sci10_ch12_t1_c2`, `sci9_ch11_t1_c3`, `soc9a_ch5_t4_c3`, `soc9a_ch6_t2_c2`, `soc9b_ch6_t2_c2`.
3. **Hand-write rules for the single-idea checks that have none.** 17 failing checks in the card test have no rule; the single-idea ones are `chk_sci9c2_vac_store` (vacuole stores water, minerals, sugars, waste), `chk_sci9c3_phl_sieve`, `chk_sci9c3_con_platelet`, `chk_sci9c3_con_wbc`, `chk_sci9c5_em_agents`, `chk_geo1_balanced_planning`, `chk_sci10c2_sd_relief`. Each rule must pass `phrasecheck` (0 problems) and leave the 104 "unsaid" answers at 0 rules firing.
4. **Move examples and figures out of required criteria.** Across all required checks: 263 name an example, 441 contain a figure, 359 contain names, 140 are multi-part, 2,117 are plain. Examples missed twice as often as plain criteria. Keep the idea in the required check and put the example in `acceptedExamples` or a non-required check.
5. **Rule coverage by group** (table in section 3, column "Checks with a phrase rule"): Class 9 History 28%, Class 9 Economics 34%, Class 9 Political Science 35%, Class 9 Social Science 39%, Class 9 Geography 44%, Class 9 Civics 0%. Class 9 Civics 4 (Governance and Public Policy) is the only chapter with no rule at all. The derivation tool needs 3 distinctive words in one sentence, so these need reviewed hand rules; do them after the cards are fixed (item 1), because a rule needs the card and the checks to agree. A two-anchor derivation was tried and rejected (generic word pairs).
6. **Add labelled answers where there are none.** Per topic: 2 correct answers (one spoken), 1 that omits a core fact, 1 with the misconception. Start with chapters being changed. Without them, "no regression" cannot be shown for 592 topics.
7. **Decisions that change grading code (not made):** (a) a negation guard for model-only misconception checks, which is what the 9 `needsCorrection` topics need: `civ10_ch1_t2_c0`, `civ10_ch4_t2_c3`, `eco10_ch5_t1_c1`, `hist10_ch4_t3_c1`, `sci10_ch10_t7_c2`, `sci10_ch13_t4_c1`, `sci10_ch7_t4_c2`, `sci9_ch11_t2_c1`, `sci9_ch8_t2_c4`; (b) core-omission passes (4 of 72 in the standing benchmark), where the model credits an unrelated quote: the new false pass `U44` showed the same, with the quote "iron filings align along magnetic field lines" accepted for a check about field strength and crossing; (c) a grading-only passage field, separate from `cardText`, so the passage can hold the full textbook text without being the card. Each needs the standing benchmark before and after.
8. **Not measurable here:** real students, the iOS 26 model on a device, iPad hardware.

## 8. Class 6, 7 and 8

Everything above works for Class 6 to 8 with no change: `Tools/topic_report.py`, `Tools/lint_chapter.py`, the card test and the benchmark read whatever chapters are in `LitmusApp/Resources/Chapters/`. The lesson of this report is the reason for the lint rule: write the card so it states every evidence phrase and every key point, because the card is what the model checks answers against. In the Class 9 and 10 data 16% of evidence phrases and 352 key points were missing from cards, and those topics failed 3 to 5 times as often.

- Start from `docs/templates/class_6_8_chapter_template.json` and `docs/templates/CLASS_6_8_CHAPTER_FORMAT.md`; lint with `python3 -I Tools/lint_chapter.py FILE.json`; keep drafts out of `LitmusApp/Resources/Chapters/` until they are ready.
- The steps to add a class (the six code and data changes, the order, the risks) are in [ADDING_CLASSES_6_TO_8.md](ADDING_CLASSES_6_TO_8.md). The one grading-related item there is the role line ("Class 9 and 10 students"), which is a prompt change and needs the standing benchmark first.
- After a chapter is added: add its topics to `cardtext_all_set.json` (answer text = the card) and run the card test on them, then `Tools/topic_report.py`, and write a separate held-out set per class.

## 9. Files

| File | What it is |
|---|---|
| `docs/benchmarks/topic_report_2026-12-11.md` / `.csv` | one row per topic (961): rules, evidence in card, card-test result and cause, labelled answers, what to do |
| `Tools/topic_report.py` | builds that report; `python3 -I Tools/topic_report.py CARD_RESULT.jsonl --out docs/benchmarks/topic_report_DATE` (no model used) |
| `Tools/model_experiments/cardtext_all_set.json` | the 961 card-text answers for the card test; the `text` of each answer is the topic's current card, so refresh it after any card change |
| `docs/benchmarks/card_text_run_2026-12-11.jsonl` | the card-test result per topic (one row each): the baseline to compare the next run with |
| `Tools/lint_chapter.py`, `docs/templates/*`, `docs/ADDING_CLASSES_6_TO_8.md` | for new chapters |
| `LitmusApp/Resources/Chapters/*.json` (27 topics), `LitmusApp/Compiled/*.compiled.json` | the card-text change |

To repeat the card test (refresh the set's `text` from the chapter data first): `PHRASING=1 GENERATED=1 STRESS_SET=Tools/model_experiments/cardtext_all_set.json STRESS_OUT=OUT.jsonl Tools/model_experiments/run.sh stress` (about 3 hours for 961 topics; the Mac must not sleep, which stretched five rows to 12 to 15 minutes in this run).
