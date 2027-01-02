# Prompt: explain the Litmus codebase to an LLM

Last updated 11 December 2026. Paste everything below the line into the other LLM, then attach the source files (or the
repo) you want it to look at. For the human-readable versions of the same facts, see `HOW_THE_AI_WORKS.md`,
`DEVELOPER_GUIDE.md` and `MODEL_REPORT.md`.

---

## ROLE

You are a senior Apple-platform engineer doing a code walkthrough for a new teammate. Explain the **Litmus** app: what
it is, how it is structured, how data flows, how grading works and how well it has been shown to work, and where it is
weak.

## GROUND RULES (read first)

1. Use ONLY the facts in this prompt and the files I attach. If something is not in either, say "not stated / unknown".
   Do not guess file names, APIs, entitlements or behaviours.
2. Do not sugarcoat. Where this prompt lists a weakness or an unverified item, keep it in your explanation. Do not call
   anything "production ready", "robust" or "complete" unless the evidence below says so.
3. Separate **measured** (a run produced a number) from **claimed** (a doc or a comment says so) from **unverified**.
4. Quote file paths exactly. When you cite behaviour, name the file.
5. If the attached code contradicts this prompt, trust the code and tell me about the mismatch.
6. Swift paths without a prefix (for example `Grading/RuleEngine.swift`, `Explain/ExplainView.swift`) are inside `LitmusApp/`. The top-level `Curriculum/` folder is different: textbook text, follow-up question files and the review report.

## 1. WHAT THE APP IS

- A native **SwiftUI** app for **iPad and iPhone** (`TARGETED_DEVICE_FAMILY = 1,2`), pure SwiftUI, no third-party
  packages, Swift 5 language mode with **MainActor default isolation** (so non-UI types are marked `nonisolated`).
  About 26,000 lines of Swift across `LitmusApp/`, `LitmusWidgets/` and `Shared/`.
- A study companion for **NCERT Class 6 to 10** (Science, and Social Science: Civics, Economics, Geography, History).
  Idea: the Feynman method. The student runs a focus timer, then *explains* the topic by voice, handwriting (Apple
  Pencil) or typing. An **on-device** model, wrapped in deterministic code, grades the explanation against a compiled
  curriculum and gives feedback. Nothing leaves the device.
- Deployment target **iOS/iPadOS 26.0**. The grading model (Apple Foundation Models) also needs Apple Intelligence; on
  devices or a simulator without the model, a keyword/phrase fallback grades and
  the best possible result is "Likely mastered". Liquid Glass comes through helper modifiers in `Shared/Compat.swift`
  (`litmusGlass`, `litmusGlassButton`, `litmusProminentGlassButton`, `litmusSoftScrollEdge`, ...) that use the real
  API on 26+ and a material/bordered fallback before.
- Bundle ids `dev.Mohith.Litmus` and `dev.Mohith.Litmus.LitmusWidgets`. App Group used in code:
  `group.dev.Mohith.Litmus` (`Shared/LitmusWidgetData.swift`).
- **Entitlements, as checked in:** `Litmus.entitlements` holds the iCloud key-value identifier and the App Group;
  `LitmusWidgets.entitlements` holds the App Group. Family Controls (Screen Time blocking) is used in code but is **not**
  listed, so it has to be added as a capability before app blocking can work, and distribution also needs Apple's
  approval. Signed device and TestFlight builds are unverified.
- Not a git-pushed or released app yet: heading to TestFlight.

## 2. USER-FACING FLOW

Tabs are defined by `AppNavigationTab` (`DesignSystem/AppTheme.swift`) and hosted by `App/MainTabView.swift`: Home,
Timer, Explain, Flashcards (Search and Settings are also cases). A first-run tour (`Tutorial/CoachTour.swift`) and TipKit
tips (`DesignSystem/LitmusTips.swift`) guide new learners.

1. **Home** (`Home/HomeView.swift`, `Home/TopicPickerSheet.swift`): subject, chapter tiles, topic sheet; streaks,
   a study-activity heatmap and the Revise banner.
2. **Timer** (`Timer/TimerSetupView.swift`, `Timer/FocusTimerView.swift`): a lap of a race circuit in three sectors, a coin
   at each third, Live Activity (`LitmusWidgets/LitmusFocusLiveActivity.swift`), optional app blocking
   (`Settings/ScreenTimeManager.swift`). The clock uses an end date, not ticks. `TimerAdvisor` suggests a length.
3. **Explain** (`Explain/ExplainView.swift`, `Explain/FeedbackViewModel.swift`): speak (`LiveSpeechRecorder`: `SpeechAnalyzer`
   with `SpeechTranscriber` on 26+, `SFSpeechRecognizer` before), sketch (`PencilTextExtractor`: Vision
   `VNRecognizeTextRequest`) or type. The answer goes to the grading engine; the review screen shows right, missing and
   vague ideas composed from stored data (`DebriefComposer`), not free model text (a wrong sentence no stored mistake covers is quoted back beside the textbook's sentence). One clarification round is allowed.
4. **Flashcards** (`Flashcards/`): decks per chapter with NCERT diagrams. Bullets come from `short_cards.json`, written in
   the app's own words ahead of time (AI-drafted, not teacher-reviewed), not generated on the device. The same file holds own-words corrections for the lightbulb tip and review screen, and `own_points.json` holds own-words
   versions of the key points, questions and hints that copied the textbook.
5. **Profiles** (`Settings/ProfileStore.swift`): two learners can share a device; each profile after the first has its own
   SwiftData container (`LitmusApp.container(for:)`) and its own progress namespace in `StudyProgressManager`.

## 3. DATA LAYER

- **UserDefaults** (`LitmusApp/Curriculum/StudyProgressManager.swift`): coins, weekly streaks, study minutes, sessions, active dates.
- **SwiftData** (`LitmusApp/Curriculum/ProgressStore.swift`): `ConceptProgress`, `AttemptRecord`, `ProvisionalRecord`.
  `ProgressRecorder.evaluatorVersion = "m4.1"`. Progress is written only from `EvaluationOutcome` properties, so a
  provisional result cannot be stored as confirmed mastery. Transcripts are kept only on the device and cleaned after 30 days
  (`Grading/AppMaintenance.swift`).
- **iCloud** (`LitmusApp/Curriculum/CloudBackup.swift`): a small progress summary (no transcripts) in the iCloud key-value store.
- **Compiled curriculum**: `LitmusApp/Compiled/*.compiled.json`, loaded by `CompiledCurriculumStore` into
  `CompiledChapter` / `CompiledConcept` (`LitmusApp/Curriculum/CompiledCurriculum.swift`). Current content: **149 chapters, 1,569
  concepts, 4,712 key points (3,609 core, the rest supporting or unscored), 4,856 required checks, 1,433 misconceptions**, and
  **3,757 required checks carrying `acceptedPhrasings` rules** (4,621 derived rules and 103 hand written; a reworded check has two derived ones, from the textbook's words and from its own). A key point that lists three or more interchangeable things has one check per thing and passes on any two (`minCount:2`). Authored sources are `LitmusApp/Resources/Chapters/*.json`; `Tools/compile_curriculum.py`
  compiles and checks them, including that every evidence quote exists in the extracted textbook text.
- **Widgets**: `Timer/WidgetSync.swift` writes a snapshot to the App Group defaults for `LitmusHomeWidgets`.

## 4. THE GRADING ENGINE (the heart of the app)

Pipeline: `AnswerSorter` → `AttemptMachine` → `GradingCoordinator` → `RuleEngine` → `ProgressStore`. A spoken answer is
first tidied by `SpeechNormalizer` (fillers, the tag "no" as in "it is heavy no so it falls", stutters, self-corrections, misheard chapter words, sentences cut by a pause)
and `TranscriptCleaner` (misspelt chapter words); typed answers are not touched.

- **Design principle:** the model never decides the result. It answers narrow true/false questions per check; code
  verifies and decides. All settings, with the measurement that justified each, are in `GradingSettings`
  (`Grading/GradingCoordinator.swift`).
- **Files** in `LitmusApp/Grading/`: `AttemptMachine` (sorter and state machine), `GradingCoordinator` (the pipeline),
  `Graders` (`ModelGrader`, `LexicalGrader`, `CodeGrader`, prompts, `FoundationModelsTransport`), `RubricMatrix` (PARAKH mapping
  and the code lifts), `RuleEngine` (pure decision), `SpeechNormalizer` and
  `TranscriptCleaner` (speech only), `DriftCheck`, `AppMaintenance`, `FeynmanContracts`.
- **Model use:** `SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)`, greedy sampling,
  capped output tokens, plain-JSON replies parsed by hand (guided generation was tested and rejected). 15 s per batch,
  30 s in total, then keyword fallback.
- **Layers, in order:** sorter (empty/unclear/"don't know"/off topic) → model screening of the concept's checks in batches
  (key-point and cause-link checks get the NCERT passage; misconception/relevance checks do not) → keyword-stuffing guard
  (a list of terms with no finite verb cannot pass; checked with NLTagger, or with a simpler word-list test when the tagger has no word classes; a verb the tagger reads as a noun is still found in a sentence that ends with a full stop; two or more full sentences joined by small words are never treated as a list) → re-check of a blocking "no" in lenient
  wording → quote proof (every counted "yes" needs a verbatim quote of 4+ words, a full statement, confirmed by the model in
  context; a refused key-point quote is asked once more with the check named in words if it fits no other point of the card better, `askAgainByName`; a quote copied from the check, or made up, is replaced by the student's nearest words (`masteryRestated`), and a garbled quote of a wrong idea by the student's sentence that holds all its words in order (`statement`), both still confirmed; a quote whose spelling the model tidied is traced back to the student's words (`typedWords`); in an answer without full stops, or in a sentence of more than 35 words, the quote is read alone, then with eight words on each side (`widened`); a refused key-point quote said almost in the check's own words is kept, capped at Likely mastered (`saysInItsWords`); misconception confirmation is two-sided, and a sentence copied whole from the card, or six or more words of one card sentence said nearly word for word (`isBooksRun`), is never a misconception; a quote with under a third of the wrong idea's key words, or a negated quote of a negated correction, is dropped before the model is asked: `couldStateWrongIdea`) → (a key-point "yes" with a genuine quote that the model then declines on its own stays an unproven "yes", capped at Likely mastered, when the quoted statement holds every textbook phrase, not negated: `keepYesOnTextbookPhrasesInQuote`) → **textbook second look** (a core check still unmet although every textbook phrase is in the answer is asked again on just those sentences; so is a two-part core check the model left "not sure" whose parts are in different sentences, on one sentence for each part) → (an answer that is the whole study card word for word, nothing added or left out, meets every core check here and is not flagged as keyword stuffing: `copiedCardCounts`) → **evidence lift** (`supportWithEvidence`: the student's own sentence
  contains the textbook evidence phrase, not negated) → (a re-check yes that only borrows another point's proof sentence is undone, `dropReusedQuotes`, right after the proofs) → **phrase-rule lift** (`supportWithPhrasing`) → in a "name any two" point with one item already accepted by the model, items listed with it, or left uncertain but named in a statement, are ticked (`confirmNamedItems`) → a refused check that gives examples, two of which the answer names, is left open for a follow-up (`openNamedExamples`); before that, core points the model quoted but turned down on their own, when they alone block a pass, are read three more ways (quoted sentence alone, that point alone against the whole answer, "whole, part or not at all") and count only if all agree (`rereadTurnedDownQuotes`); then, in an answer of more than 24 words, core points that alone block a pass are asked about once more on the nearest 24 words, capped at Likely mastered (`readNearestStretch`) → an answer that stops mid-sentence (ends on "and", "because", "the" and the like) loses a core idea taken from that sentence, so it gets a follow-up (`holdUnfinishedAnswer`) → `RuleEngine.decide` → (an answer about to pass: a sentence that says "not" of something the nearest textbook sentence does not is put to the model and the required core idea it is about is left open, `holdDeniedFact`; sentences copied from the flashcard are exempt, there and in misconception flags; a flagged wrong idea that can be true together with the correction is dropped, `fitsWith`). After the decision, for an answer about this topic (the relevance check says yes, or `isAbout`: this card holds at least a fifth of its words and no other card of the chapter holds more than one more) that did not pass, has no follow-up waiting and matched no stored misconception, each answer sentence is asked five short questions against the study text; one the model calls false throughout is shown on the review screen beside the textbook's sentence, if the two share a word (`disputedSentences`, `nameUnlistedWrongIdeas`, display only).
- **Phrase rules (`acceptedPhrasings`)**: groups of phrases that must all appear in one sentence of the answer (finite verb,
  negation within 3 words blocks, tokens lower-cased with trailing "s" dropped on words over 3 letters, `*` = prefix,
  optional `lemma`). A rule can lift only a required key-point check whose model result was not "yes", never when the
  student stated that key point's misconception, never for a keyword list, and never above "Likely mastered" (lifted checks
  are stored as *lexical*). In an answer of 90 words or fewer a derived rule also needs a telling word of every part of
  the criterion (`hearsEveryPart`), so a half answer is not ticked by it. On a criterion whose meaning depends on
  word order (comparisons, from/to, "while", shares and ranks; `dependsOnWordOrder`, 348 checks) a rule match ticks only if the
  model also answers "whole point" to a three-way question. Hand-written rules cover Civics Class 10 chapters 1 and 2; every other chapter has rules derived by
  `Tools/derive_phrasings.py` from the chapter's own text and kept only if they pass a gate (fires on the key point's sentence;
  silent on misconception sentences, sibling key points and 60 sampled sentences of other concepts). Settings:
  `phrasingSupport` (all) and `generatedPhrasing` (derived only), both on.
- **Decision (`RuleEngine.decide`)**: pure, no I/O, no clock, no model. Pass (mastered or likelyMastered) needs every core
  key point to pass, no stated misconception, and the weighted bar (70%). Supporting key points left out are listed, not
  held against the student, so an omission of a supporting fact can pass by design. One clarification round is allowed.
  A follow-up reply of 25 words or fewer (`shortReplyWords`) is first judged by the model as an answer or not (`isAnswer`);
  a non-answer re-grades nothing, and an answer that adds words to the question is graded with the question in front of it,
  where a yes quoting only the question becomes uncertain (`dropQuestionQuotes`). If the asked point still fails, the reply
  alone goes through first-answer grading, for that point only, and a yes for it counts (`reading`). Longer replies are graded alone.
  A correction of a stated wrong idea counts only if the new answer alone also states the right idea (`confirmCorrections`).
  Outcomes: notGradable, offTopic, needsCorrection, mastered, likelyMastered, needsClarification, partial, notYet.
  PARAKH mapping (the app's own, `RubricMatrix.swift`): Advanced = mastered, Proficient = likelyMastered, Basic = partial/not yet.
  PARAKH defines levels, not a scoring recipe for spoken answers.
- **Drift check** (`DriftCheck.swift`, `Resources/Evaluation/drift_set.json`, 30 labelled answers): after an OS update the
  model is re-tested against a stored baseline; until it passes, the best result is "Likely mastered".

## 5. MEASURED RESULTS (be exact about their limits)

All answers used so far were **written or labelled by the developer, not by students**, and all model runs used the
on-device model on one Mac (OS 27 family). The iOS 26 model has not been measured.

- **Standing held-out benchmark** (`Tools/model_experiments/heldout_set.json`: 185 answers on 44 concepts that no rule was
  built from; 64 correct incl. 20 spoken-style, 87 omit one fact, 34 state a misconception; run with `Tools/run_benchmark.sh`,
  baseline files in `docs/benchmarks/`). Previous data (last commit, 2 rules) vs current data (2,004 rules):
  correct answers passing 58/64 → **60/64**; spoken-style 17/20 → 19/20; misconception answers passing 0/34 → 0/34;
  core-omission answers passing 4/72 → 4/72; supporting-omission passing 13/15 both (by design); wrong-topic answers
  passing 0 of 64 both; gained 2, lost 0; about 8 s per answer. The gain is small because the earlier system already
  passed most good answers.
- **Rows touched by derived rules** (291 answers, 149 must-pass, 142 must-not): passes 142 → 151, lost 0; false passes
  19 → 20, the extra one being a label artifact (that answer does state the fact); wrong-topic passes 0.
- **Hand-written rules** (Civics ch.1 and ch.2): ch.1 student-voice answers passing 11 → 16 of 16; ch.2 12 → 22 of 67.
  Those answers were written after the rules, so treat that gain as an upper bound.
- **Card-text test** (each of the 961 topics' own `cardText` given as the answer, real model; `cardText` is also the passage the
  key-point checks are judged against; run with `Tools/model_experiments/cardtext_all_set.json`, results in
  `docs/benchmarks/card_text_run_2026-12-11.jsonl`):
  879 of 961 passed at first, **905 of 961** after the card text of 27 topics was extended with missing key-point sentences
  (26 of those 27 now pass; labelled answers of those topics: correct 11 → 12 of 27, others 0 of 52 pass, wrong-topic 0 of 59).
  Failure rate was 4.0% where all evidence phrases are in the card and 20.6% where under 60% are. 14 other extended cards were
  put back because they did not improve or let an omission pass. Full analysis: `docs/JSON_IMPROVEMENT_REPORT.md`.
  Re-run on 2026-12-14 after code changes (`docs/benchmarks/card_text_run_2026-12-14.jsonl`): **940 of 961** pass, none lost.
- **No-model checks** on all 2,004 rules: 0 problems; 104 "unsaid" answers: 0 rules fire on the omitted checks.
- **Older self-labelled set** (30 answers): 23–24 of 30 outcomes agree with the labels, 0 false passes; keyword-only answers
  passing 0 of 24; drift baseline 0.9000 (1 January 2027).
- The complete log, including ideas that were tried and rejected (quote-reuse guard, NLEmbedding meaning match, scored
  screening, focused re-check), is `docs/MODEL_REPORT.md`; its section 0 states the benchmark rules.

## 6. TESTS AND TOOLS (command-line harnesses, not XCTest)

- `Tools/run_engine_tests.sh`, `run_grader_tests.sh [--live]`, `run_maintenance_tests.sh`, `run_app_flow_tests.sh`: compile
  the app's own grading sources with `swiftc` and run scripted checks (engine invariants, graders, maintenance, an attempt
  from answer to saved progress). They prove those scripted checks pass, nothing about UI or unseen answers.
- `Tools/run_regression_gate.sh`, `Tools/run_release_eval.sh`, `Tools/release/release_gate.py`: model-based gates.
- `Tools/model_experiments/run.sh <mode>`: `stress` (end to end on an answer set), `phrasecheck` and `gate` (no model),
  older prompt-comparison modes. `Tools/run_benchmark.sh` and `Tools/benchmark_summary.py`: the standing benchmark.
- `Tools/derive_phrasings.py`, `Tools/validate_chapter_v3.py`, `Tools/compile_curriculum.py`, `Tools/chapters/dsl.py`, and (no model) `Tools/topic_report.py`
  (per-topic report) and `Tools/lint_chapter.py` (checks a new chapter file, used with the templates in `docs/templates/`).
- Policy: model runs are repeatable for the same input, so only affected rows are re-run; never two model runs at once;
  changes are accepted only if the benchmark shows no regression; nothing is committed or pushed by tooling.

## 7. HONEST WEAKNESSES TO INCLUDE

- Accuracy evidence is developer-written answers only; no real-student data and no teacher review of the 149 chapters or of
  the derived rules.
- iOS 26's model has not been measured; numbers are from a Mac with the OS 27 model, and wording of borderline answers moves
  between runs and between Mac, iPad and simulator.
- About 6% of answers that omit a core fact still pass (4 of 72 in the benchmark): the model credits a neighbouring sentence
  for the missing check.
- The model can read a correctly negated sentence as the misconception it denies ("a machine cannot reduce the work"), and
  misconception checks (`mchk_`) are model-only, with no code negation guard.
- Long multi-part criteria often come back "not sure" from the model. About 1,697 required checks have no phrase rule (few
  distinctive words, more than 4 parts, examples that are the content, or the gate rejected the candidate).
- Rules can move a keyword-style answer up one non-passing state; none passed.
- `cardText` is the model's source of truth: 331 key points (168 core) in 208 topics are mostly absent from their card, and 9 topics fail their own card because the model reads a contrasting or negated misconception sentence as asserted.
- The Family Controls entitlement is not in the checked-in files (see section 1).
- Several large view files mix layout, state and logic; `StudyProgressManager` keeps progress in UserDefaults with a manual
  profile namespace.
- Speech recognition, Screen Time and Live Activity behaviour depends on permissions that are not proven here.

## 8. WHAT I WANT FROM YOU

Produce, in order:
1. A one-paragraph plain-English summary of the app.
2. A layered architecture map (UI → view models → engine → storage → widgets) with file names.
3. The end-to-end data flow for one Explain attempt, step by step, naming files and which layer is model and which is code.
4. A table of key files: path, responsibility, what it depends on.
5. A "measured vs claimed vs unverified" table.
6. The weakness list above, ranked by risk to a TestFlight launch, plus anything *additional* you find in the attached code.
   Mark each addition as your own inference.
7. A list of questions you could not answer from the material given.

Do not pad, do not praise, and do not invent.

**The flashcard said back.** An answer made of every sentence of the topic's flashcard, word for word, is credited in code without the model (`saysWholeCard`). A card sentence with a "not" added or removed cannot pass (`flippedSentence`). Both are checked in `GradingCoordinator`; anything else is graded as described above.
