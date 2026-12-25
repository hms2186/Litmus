# Project map: what is in this repository and what is required

Written 11 Dec 2026 from the files on disk and from which file refers to which. Read it with [DEVELOPER_GUIDE.md](DEVELOPER_GUIDE.md), which explains the app's code in detail.

## The short version

| Group | Folders | Needed to build and run the app? |
|---|---|---|
| 1. The app | `LitmusApp/`, `LitmusWidgets/`, `Shared/`, `Litmus.xcodeproj/`, `Litmus.entitlements`, `LitmusWidgets.entitlements` | **Yes. Everything the app is made of.** |
| 2. Curriculum tools | `Tools/compile_curriculum.py`, `Curriculum/`, `Tools/chapters/dsl.py`, a few small tools | Only to change the lessons. The app does not read them. |
| 3. Tests and benchmarks | `Tools/run_*.sh`, `Tools/*Tests/`, `Tools/model_experiments/`, `Tools/release/`, `Curriculum/release/` | No. They check the grading. Most need a Mac with Apple Intelligence. |
| 4. Documents | `docs/` | No. |
| 5. Leftovers | see the last section | No. |

Open `Litmus.xcodeproj` in Xcode and press Run: only group 1 is used. Groups 2 to 4 are for people who change lessons or grading.

## Group 1: the app

Xcode builds a folder into the app **as a whole** (the folders `LitmusApp/`, `LitmusWidgets/` and `Shared/` are synchronized groups; only `Info.plist` is left out). So a file placed anywhere inside `LitmusApp/` ships in the app. Keep tools, notes and test data **out** of `LitmusApp/`.

| Path | What it is | Required |
|---|---|---|
| `LitmusApp/App, Home, Timer, Explain, Flashcards, Settings, Tutorial, DesignSystem` | The screens (Swift). One folder per tab; see the table in the developer guide | Yes |
| `LitmusApp/Grading/` | Rule engine, graders, coordinator, guardrails. Includes `DriftCheck.swift` and `AppMaintenance.swift` | Yes. The drift check is a safety feature: after an iOS update that changes the on-device model, grading stays provisional until 30 labelled answers (`Resources/Evaluation/drift_set.json`) agree with the saved baseline. It is not a test, so do not remove it. |
| `LitmusApp/Curriculum/` | Loads the chapters, stores progress, and the iCloud progress backup (`CloudBackup.swift`, `ProgressSnapshot.swift`; checked by `Tools/CloudBackupCheck`) | Yes. The iCloud backup is kept on purpose |
| `LitmusApp/Compiled/` | 149 compiled chapters (`*.compiled.json`; Class 6 to 8 in `Class 6/` to `Class 8/`), the grading data. Written by the compiler, never edited by hand | Yes |
| `LitmusApp/Resources/Chapters/` | 149 authored chapters (`ncert_*.json`; Class 6 to 8 in `Class 6/` to `Class 8/`). The app reads them for topics and cards, and the compiler builds `Compiled/` from them. **This is where lessons are edited.** | Yes |
| `LitmusApp/Resources/Evaluation/drift_set.json` | The 30 answers of the drift check | Yes |
| `LitmusApp/Assets.xcassets`, `Logo_Litmus.icon` | Images, colours and the app icon (the bulk of the app) | Yes |
| `LitmusApp/short_cards.json` | The flashcard sentences, written in the app's own words. `Tools/short_cards` only fills missing topics | Yes |
| `LitmusApp/LightsOut.mp3`, `f1_radio_notification.mp3` | Timer sounds | Yes |
| `LitmusApp/redox_electrolysis.png` | Named in `short_cards.json` and `ncert_science_10_ch1.json`. No Swift file loads it by name | Check before touching |
| `LitmusApp/Info.plist`, `PrivacyInfo.xcprivacy` | App settings and privacy declaration | Yes |
| `LitmusWidgets/`, `Shared/` | Home-screen widgets and the timer Live Activity; code shared with the app | Yes |
| `Litmus.xcodeproj/`, `*.entitlements` | The Xcode project and its permissions | Yes |
| `Litmus.release.entitlements`, `LitmusWidgets.release.entitlements` | Release signing settings (Family Controls, iCloud key-value store, app group) from an earlier session. **Not used by the Xcode project yet**: Debug and Release both still sign with the two plain `.entitlements` files, which now carry the app group too (not Family Controls) | No. Not used by the project; a copy from an earlier session, kept so it is not lost |

## Group 2: tools for changing the curriculum

The flow: the chapters in `LitmusApp/Resources/Chapters/` are checked against the textbook text, then `Tools/compile_curriculum.py` writes `LitmusApp/Compiled/`.

| Path | What it is |
|---|---|
| `Tools/compile_curriculum.py` | The compiler: checks every chapter and every quote, writes `Compiled/` and `Curriculum/review_report.html` |
| `Curriculum/pdf_text/` | The extracted NCERT text, used to check quotes. Needed for each book that has chapters |
| `Curriculum/pdf_sources.json` | Which text file and page offset each chapter uses |
| `Curriculum/followups/` | The follow-up questions, one `.tsv` file per chapter |
| `Curriculum/official/` and `Tools/official_framework/` | The official framework and concept tags, and the scripts that build them |
| `Tools/chapters/dsl.py` | Builds a new chapter from a short description and checks its quotes |
| `Tools/lint_chapter.py`, `extract_pdf_text.swift`, `derive_phrasings.py`, `topic_report.py` | Check a new chapter, extract a book's text, derive phrase rules, report on every topic. See [ADDING_CLASSES_6_TO_8.md](ADDING_CLASSES_6_TO_8.md) |
| `Tools/short_cards/` | Builds `LitmusApp/short_cards.json` with the on-device model (needs Apple Intelligence on the Mac) |
| `Curriculum/review_report.html` | Written by the compiler on every run. Not kept in the repository; every compile writes it again |

## Group 3: tests and benchmarks

None of this is part of the app. The scripts compile the app's grading files with `swiftc`, so the grading files must not import SwiftUI.

| Path | What it is |
|---|---|
| `Tools/run_engine_tests.sh`, `Tools/EngineTests/` | Rule engine for every outcome of every concept (no model, about 19 minutes) |
| `Tools/run_grader_tests.sh`, `Tools/GraderTests/` | The graders against scripted model replies; `--live` uses the real model |
| `Tools/run_maintenance_tests.sh`, `Tools/MaintenanceTests/` | Clean-up, re-grading and the drift check |
| `Tools/run_app_flow_tests.sh`, `Tools/AppFlowTests/` | An attempt from answer to saved progress |
| `Tools/CloudBackupCheck/` | A stand-alone check of the progress snapshot rules (the command is in its first lines). No script runs it |
| `Tools/run_drift_baseline.sh`, `Tools/DriftBaseline/` | Re-measures the drift baseline with the real model |
| `Tools/run_regression_gate.sh`, `Tools/run_benchmark.sh`, `Tools/benchmark_summary.py` | The grading regression gate and the standing held-out benchmark (real model) |
| `Tools/run_release_eval.sh`, `Tools/ReleaseRun/`, `Tools/release/`, `Curriculum/release/` | The release gate: a human-labelled answer set decides whether grading can ship |
| `Tools/release/fixtures/` | Answers used while building the engine (`m0_answers.json`); the release gate keeps them out of its own set |
| `Tools/teacher_set/` | Builds a worksheet for teachers to label answers |
| `Tools/model_experiments/` | The experiment tool (`Experiment.swift`, `run.sh`) and the standing answer sets: `heldout_set.json` (the benchmark), `cardtext_all_set.json` (card test), `adversarial_set.json`, `dev_set.json`, `holdout_set.json` and `stress_set.json` |
| `Tools/validate_chapter_v3.py` | Checks a hand-written phrase-rule file (used with `docs/civ10_ch1_base_additional_v3.json`) |

## Group 4: documents

| File | What it is |
|---|---|
| `DEVELOPER_GUIDE.md` | How the app is built; start here |
| `HOW_THE_AI_WORKS.md`, `LLM_EXPLAINER_PROMPT.md` | How grading works, in plain words and as a prompt to give another AI |
| `MODEL_REPORT.md` | Every grading experiment and its result (long) |
| `JSON_IMPROVEMENT_REPORT.md`, `benchmarks/` | The all-topics report and the two result files to compare the next run with (held-out benchmark, card test) |
| `ADDING_CLASSES_6_TO_8.md`, `templates/` | How to add Class 6 to 8, with a template, sample text and format guide |
| `DEMO_ANSWERS.md` | Answers for showing the app |
| `civ10_ch2_phrasing_rules.json`, `civ10_ch1_base_additional_v3.json` | Rule data that chapter files and `validate_chapter_v3.py` point to |

## Group 5: leftovers

### Removed on 12 Dec 2026

Moved to `~/Documents/Litmus_removed_2026-12-12/` (same paths inside it). Delete that folder once the TestFlight build is checked.

| Was | Why |
|---|---|
| 134 `sci9_*` image sets in `Assets.xcassets` (about 170 MB) | Class 9 science pictures added on 11 Dec that no screen ever referred to. Move them back when they are linked to cards |
| 49 old files in `Tools/model_experiments/` | One-off answer sets and their builders. `MODEL_REPORT.md` still names some of them |
| `Tools/chapters/*.py` except `dsl.py` | Generators last changed on 30 Nov. The chapter files have been edited by hand since, so running one would undo those edits |
| `REJECTION_REVIEW.md`, `CONTENT_REVIEW_geo10_ch1_split.md`, `benchmarks/topic_report_*`, the older held-out run | One-off reviews and outputs |
| `Curriculum/drafts/`, `Curriculum/release/results/`, `Curriculum/review_report.html` | A superseded draft and generated output |

`m0_answers.json` moved from `LitmusApp/Resources/Evaluation/` to `Tools/release/fixtures/`, so it no longer ships in the app.

### Removed on 11 Dec 2026

Nothing in the app, the tools or the other documents referred to these, so they were moved out of the repository (a copy is in `~/Documents/Litmus_removed_2026-12-11/`; delete that folder when you are sure).

| Was | What it was |
|---|---|
| `docs/CIV10_CH1_BASE_ADDITIONAL_TRIAL.md`, `civ10_ch1_base_additional_trial.json`, `civ10_ch1_base_additional_v2.json` | Earlier rounds of one chapter trial; `civ10_ch1_base_additional_v3.json` (kept) replaced them |
| `docs/FINAL_PRODUCT_MODEL_OPTIONS.md` | A 2 Dec note on grading options after the MVP |
| `Curriculum/power-sharing.v4.json` | An early copy of Class 10 Civics chapter 1; the real chapter is in `LitmusApp/Resources/Chapters/` |
| `.claude/worktrees/serene-engelbart-4462d6` (140 MB) and its branch | An old second checkout of this repository. Most of its uncommitted work is already in this checkout. The two `*.release.entitlements` files were copied back to the repository root. Its newer `CloudBackup.swift` (the availability probe) was applied. Its Xcode signing change (Release signs with the release entitlements) was not: the developer guide says the project keeps only the iCloud key until Family Controls is approved. Both are in the backup (`old_worktree_serene-engelbart/`) |

Still in the repository and **not** part of the app: `.mcp.json` (local Xcode bridge setting, in `.gitignore`).

None of that was in the app, so it did not change the app's size.
