# Improving grading after the MVP: what really helps

Written 2 Dec 2026. The MVP keeps the current grading (four fixes, see MODEL_REPORT.md). This page is about the final
product. Findings come from tests on the real on-device model (documented in MODEL_REPORT.md) and from Apple's own
developer pages and forums (links at the end).

## Correction to my earlier advice

I first called "train an adapter for the on-device model" the most promising route. **That is no longer true.** Apple's
adapter toolkit stops at version 26.0.0 and is not compatible with iOS, iPadOS, macOS 27 and later; an Apple engineer on the
developer forums says custom adapters are not supported from OS 27, and developer guides say the adapter call fails on
OS 27. This Mac and the simulators already run OS 27. An adapter would only work for students still on iOS 26, and it is
being retired. Do not build on it.

## Two things the research found that matter more

1. **The model changes with the OS.** Apple says the on-device model is rebuilt for OS 27 ("better at logic and tool
   calling") and tells developers to test their prompts again after the update. The app supports iOS 18 and up, but the
   on-device model needs iOS 26 or later, so students will run one of at least two different models. All numbers in
   MODEL_REPORT.md were measured on the OS 27 model (macOS 27.2.1). **Nothing has been measured on the iOS 26 model.** Before
   the final release, run the same test sets on a real iPhone or iPad that is still on iOS 26 (or a Mac on macOS 26) and
   compare. A simulator does not work for this: the iOS simulator has no model of its own and calls the model of the
   Mac it runs on. Tested on 2 Dec: the iOS 26.5 simulator on this macOS 27 Mac failed every model call (see MODEL_REPORT.md).
   The test harness (`build.sh`, `compare.py`) already does the comparison.
2. **Apple now lets an app choose the model.** In OS 27 the Foundation Models framework accepts any model that follows
   its language-model protocol, including Apple's server model in Private Cloud Compute, which has a larger context and a
   reasoning setting. That is a way to get a stronger grader, but the answer leaves the device (Apple says it is private),
   and you ruled out cloud models earlier. It needs your decision, not mine.

## What already protects students on a different OS model

The app already has a drift check (`LitmusApp/Grading/DriftCheck.swift`). On each new OS build it grades 30 labelled answers
with the device's own model and compares the agreement with the baseline shipped with the app (0.917, measured on
macOS 27.2.1 on 17 Nov). Until that check passes on the build, grading is "provisional only": a student cannot be given
Mastered, only the lower outcomes. So an iOS 26 device (or any new OS build) whose model agrees less than 95% of the
baseline is held back instead of silently grading worse. Two consequences to know about:

- On a fresh install the check has not run yet, so the first answers are provisional-only until it finishes.
- If the iOS 26 model disagrees too much, those students would never see Mastered. The agreement is printed in debug
  builds ("[Drift] build ... agreement"); a real iOS 26 device shows it in one run. The check only grades the first stage,
  which none of tonight's four fixes touch, so the baseline stays valid for the MVP.

## Options ranked for the final product

| Option | Helps with | Verdict |
|---|---|---|
| Rerun every test set on the iOS 26 model and on each new OS release | Reliability across students' devices | **Do first.** Cheap, uses the existing harness |
| Few-shot examples in the confirmation prompt | Short correct answers that lose a tick | Tested on OS 27: +25 correct but 6 wrong passes, almost the same as no examples. Retest on a newer model |
| Apple server model (Private Cloud Compute, reasoning) as an optional stronger grader | Short answers, fewer slips | Needs your approval (answers leave the device) |
| Bring your own small model with Core AI / Core ML | Same weakness as adapters | Large project; needs training data far beyond 1,100 answers to avoid new wrong passes |
| Apple speech recognition improvements | Spoken answers typed out wrongly | Only if misheard words are costing passes; not seen in the data |
| Structured replies (@Generable) | Unreadable replies | No accuracy gain (those replies have no effect); ruled out earlier |
| Rewriting long key points into single details | Tick losses | About 2 more correct in 100 checks; not worth the content risk |
| Relaxing the dates-and-counts rule | Tick losses | +7 correct but 2 wrong passes; not recommended |

## What would make the biggest difference to students

The remaining tick losses are model inconsistency and strictness on multi-detail points, not missing technology. The most
reliable way to lower them is more labelled answers (the teacher data), because every change in this project was judged on
about 1,100 labelled answers and the gains were small enough to be noise on fewer. Collect real student answers with
teacher marks during the MVP trial and add them to the test sets before changing grading again.

## Sources

- Apple, Foundation Models adapter training: https://developer.apple.com/apple-intelligence/foundation-models-adapter
- Apple developer forums, adapter toolkit for OS 27: https://developer.apple.com/forums/thread/831314
- Apple developer forums, deployment and entitlements: https://developer.apple.com/forums/thread/832033
- WWDC26 session on Foundation Models (new on-device model, server model, any-model protocol): https://developer.apple.com/videos/play/wwdc2026/241/
- Foundation Models documentation updates: https://developer.apple.com/documentation/updates/foundationmodels.md
