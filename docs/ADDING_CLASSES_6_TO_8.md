# Adding Class 6, 7 and 8: what carries over and what must change

Written 11 December 2026 as a plan, before the content existed. The Class 6 to 8 content is now in the project (86 chapters, 608 topics). The status below is from 12 December 2026; the tables after it are the original plan.

## Status on 12 December 2026

| Item | State |
|---|---|
| Chapters, loader, grade pickers | Done: chapter files are in `Resources/Chapters/Class 6` to `Class 8` (compiled into the same folders), and onboarding and Settings offer 6th to 10th |
| Textbook quote check | Done: every evidence quote of all 149 chapters was found in the textbook text listed in `Curriculum/pdf_sources.json` |
| Phrase rules (step 4) | Done: 1,209 derived rules passed the gate and were added |
| Engine, grader, app-flow and maintenance tests (step 7) | Passed |
| Study cards | No hand-made short cards yet: a card shows the textbook's own sentences, including every one needed to pass |
| Grading prompt role line | Not changed: it still says "Class 9 and 10"; each topic's own instructions name its class |
| Chapter covers and diagrams | Missing for Class 6 to 8: chapters show a plain book picture |
| Held-out set per class (step 6) | Not written. Answers made for testing and answers from study sites were tried on 2026-12-12 (`MODEL_REPORT.md` 8zd); nothing yet measures real Class 6 to 8 student speech |

## What carries over without any change (checked)

| Part | Why it is class independent |
|---|---|
| Chapter source format and `Tools/compile_curriculum.py` | The class is only the `gradeLevel` string inside the chapter file (for example `"Class 8"`). Files are found by `glob`, not by a class list. |
| `Tools/chapters/dsl.py` and the quote check | Checks every quote against the extracted textbook text of that chapter. |
| `Tools/derive_phrasings.py` (phrase rules) | Reads every chapter file. Checks that already have rules are skipped, so the Class 9 and 10 rules are not touched when new chapters are added. |
| `Tools/topic_report.py`, the card-text test | Group by `gradeLevel`, subject and chapter, whatever they are. |
| `CompiledCurriculumStore`, the grading engine, `RuleEngine`, the drift check | Take a compiled concept; no class appears in their logic. |
| `CurriculumCatalog.grades` | Built from the loaded chapters ("Class 8" appears by itself once a chapter with that `gradeLevel` is loaded). |
| Home | A profile whose class has no chapters falls back to Class 10 instead of showing an empty screen. |

## What must be changed (checked, with file)

1. **`CurriculumLoader.chapterFiles`** (`LitmusApp/Curriculum/CurriculumLoader.swift`): a hard-coded list of chapter file names. Add the new chapters (and make sure their `.compiled.json` files are in the app bundle).
2. **Grade pickers**: onboarding offers only `"Grade 9"` and `"Grade 10"` (`OnboardingView.availableGrades`). Add Grade 6, 7 and 8 when the content is in, otherwise a learner cannot choose them. The profile default is `"Grade 10"` (`ProfileStore`, `SettingsView`, `MainTabView`), which is fine.
3. **Grading prompt role line** (`GradingPrompts.roleLine`, `Grading/Graders.swift`): it says "Class 9 and 10 students". Changing it is a grading change: run `Tools/run_benchmark.sh` before and after and accept it only under the benchmark rules in `docs/MODEL_REPORT.md` section 0.
4. **Book pickers on Home**: Class 9 social science shows a Part 1 / Part 2 picker and Class 10 a four-book picker (`HomeView.showsPartPicker`, `showsBranchPicker`, `FlashcardLibrary`). For another class neither shows and all its chapters are listed in one row. Decide whether Class 6 to 8 need a picker (that depends on how those books are divided).
5. **Chapter covers and diagrams**: the covers (`cover_…`) and `ConceptDiagrams` are listed by chapter title for Class 9 and 10. A chapter without an entry has no cover image; check how Revise looks for it, and add covers if wanted.
6. **Very short answers**: `AnswerSorter.shortAnswerWords = 5` and `GradingSettings.minimumQuoteWords = 4`. Younger students answer more briefly; both limits should be looked at with real Class 6 to 8 answers before they are kept.

## How to bring a class in, in this order

1. Put the textbook text in `Curriculum/pdf_text` and write the chapter file, from the template or with `Tools/chapters/dsl.py`, one key point per idea, evidence phrases taken from the book. Start from the sample in `docs/templates/` (`class_6_8_chapter_template.json`, explained in `CLASS_6_8_CHAPTER_FORMAT.md`) and run `python3 -I Tools/lint_chapter.py` on each chapter before compiling.
2. **Write each `cardText` so it states every evidence phrase of its key points.** The model is given `cardText` as "the source of truth" (`GradingContext.passage`), and in Class 9 and 10 about 16% of the evidence phrases are not in it. Run `python3 -I Tools/topic_report.py` and keep "evidence in card" at 100% for the new chapters.
3. `python3 -I Tools/compile_curriculum.py`.
4. Derive rules for the new chapters only: `python3 -I Tools/derive_phrasings.py candidates OUT.json`, then the gate (`GATE_IN=OUT.json GATE_OUT=GATE.json Tools/model_experiments/run.sh gate`), then `apply`. The rule words are chosen by how rare they are across all chapters, so Class 6 to 8 text changes which words count as rare; this affects new candidates only.
5. Card-text test for the new topics: write a set like `Tools/model_experiments/cardtext_all_set.json` for them (one answer per topic, its own card text) and run `Tools/model_experiments/run.sh stress` with `STRESS_SET=...`. Every topic must pass before it is shipped.
6. Write a **separate** held-out set for each new class (correct, spoken-style, one fact missing, misconception answers; ideally from real students or a teacher) and record its own baseline in `docs/MODEL_REPORT.md`. Do not mix it into the Class 9 and 10 baseline.
7. Run `Tools/run_engine_tests.sh`, the grader, app-flow and maintenance tests, and a build.

## Risks that are specific to younger classes (not measured)

- Shorter, simpler textbook sentences give shorter criteria, so rules may need fewer words and be more likely to fire on a nearby sentence. The gate tests this, but the answer sets for these classes do not exist yet.
- Younger learners speak in shorter, less exact sentences. The Class 9 and 10 spoken-style results (19 of 20) do not show how the model behaves on Class 6 speech.
- The on-device model was measured only on Class 9 and 10 text.
