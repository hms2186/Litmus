# Litmus developer guide

How Litmus is built, how to change it, and why it is built that way. Read the [README](../README.md) first for what the app does and how to run it. For how grading works, read [HOW_THE_AI_WORKS.md](HOW_THE_AI_WORKS.md); for every grading measurement, [MODEL_REPORT.md](MODEL_REPORT.md) (its section 0 is the standing benchmark). Last updated 11 December 2026.

## Contents

- [Code map](#code-map)
- [Requirements and targets](#requirements-and-targets)
- [How the app starts](#how-the-app-starts)
- [Navigation](#navigation)
- [The focus timer](#the-focus-timer)
- [Explaining and grading](#explaining-and-grading)
- [The curriculum](#the-curriculum)
- [Improving grading: the workflow](#improving-grading-the-workflow)
- [Other parts worth knowing](#other-parts-worth-knowing)
- [Data and settings](#data-and-settings)
- [Accessibility](#accessibility)
- [Layout that follows the window](#layout-that-follows-the-window)
- [Design decisions](#design-decisions)
- [Media and assets](#media-and-assets)
- [Tests](#tests)
- [Troubleshooting](#troubleshooting)
- [Conventions](#conventions)

## Code map

`LitmusApp/` is grouped by what a file is for. The project uses synchronized folders, so a new file placed in one of these folders joins the target on its own; no project edit is needed.

| Folder | What lives there | Start reading at |
|---|---|---|
| `App/` | Launch, the tab bar and navigation, the splash screen | `LitmusApp.swift`, then `MainTabView.swift` (the tab bar) |
| `Home/` | Greeting, Weekly Streaks, subject and chapter tiles | `HomeView.swift` |
| `Timer/` | Timer setup, the running timer on its circuit (`FocusTimerView`), start lights, Live Activity, notifications, widget sync | `TimerSetupView.swift`, `FocusTimerView.swift` |
| `Explain/` | Speak, Sketch and Type, the race engineer's voice, hints, the review card | `ExplainView.swift` |
| `Flashcards/` | Decks, the library and covers, revise mode, card narration, concept diagrams | `FlashcardLibrary.swift`, `FlashcardsView.swift` |
| `Settings/` | Settings, accessibility, app blocking, learner profiles (two children can share an iPad), study calendar, onboarding | `SettingsView.swift` |
| `Tutorial/` | The first-run tour (`CoachTour`): a demo the learner takes part in, shown once after setup and again from Settings | `CoachTour.swift` |
| `Grading/` | The rule engine, graders, the coordinator, guardrails and the drift check | `RuleEngine.swift`, `GradingCoordinator.swift` |
| `Curriculum/` | Compiled curriculum, the catalog, progress and streak storage, the iCloud progress backup | `CurriculumLoader.swift`, `StudyProgressManager.swift` |
| `DesignSystem/` | Fonts, haptics, accessibility environment, layout helpers and shared models | `Accessibility.swift`, `WindowLayout.swift` |

Resources stay in `LitmusApp/` because the app loads them from the bundle by name: `Assets.xcassets`, `Compiled/` (the compiled chapters the app reads), videos, sounds, `short_cards.json` and `own_points.json`. The authored chapter sources are in `LitmusApp/Resources/Chapters/` and the drift-check answers in `LitmusApp/Resources/Evaluation/`. `Info.plist` also stays there: the project excludes it from the target by its path.

For every other folder (tools, tests, documents, leftovers) and which of them the app needs, see [PROJECT_MAP.md](PROJECT_MAP.md).

Rules for adding code:

- A screen goes in the folder of its tab. Code used by two or more tabs goes in `DesignSystem/` (UI) or `Curriculum/` (data).
- The files the test scripts in `Tools/` compile (`RuleEngine`, `Graders`, `GradingCoordinator`, `AttemptMachine`, `CompiledCurriculum`, `CompiledCurriculumStore`, `ProgressStore`, `DriftCheck`) must not import SwiftUI. If you move one, update the paths in `Tools/run_*.sh` and `FROZEN_FOLDER` in `Tools/release/release_gate.py`.
- Code shared with the widget extension goes in `Shared/`.
- Colours and button styles come from `AppTheme` and the helpers in `Shared/Compat.swift`; do not set them per screen.

## Requirements and targets

| | |
|---|---|
| Xcode | 26.6 or later |
| Deployment target | iPadOS and iOS 26 or later (iPad and iPhone), tested up to 27; the on-device model also needs a device with Apple Intelligence |
| Language | Swift 5 language mode, SwiftUI throughout |
| Default isolation | `MainActor` (`SWIFT_DEFAULT_ACTOR_ISOLATION`) |
| Frameworks | SwiftUI, SwiftData, FoundationModels, Speech, AVFoundation, AVKit, PencilKit, Vision, NaturalLanguage, ActivityKit, WidgetKit, UserNotifications, BackgroundTasks |

The project has two targets.

| Target | Product | Bundle identifier |
|---|---|---|
| `Litmus` | The app | `dev.Mohith.Litmus` |
| `LitmusWidgets` | A widget extension, embedded in the app | `dev.Mohith.Litmus.LitmusWidgets` |

Folders are Xcode *synchronized groups*: add a file to `LitmusApp/`, `LitmusWidgets/` or `Shared/` on disk and it joins its target, with no project edit. `Shared/` belongs to both targets. `Info.plist` in each folder is excluded from compiling and used as the target's Info file.

## How the app starts

`LitmusApp` creates the SwiftData container and registers the background task, then shows `LaunchContainer`.

`LaunchContainer` shows the launch animation first (`LitmusSplashView`). The dashboard (`MainTabView`) is **not built until the animation has fully appeared**. Building it takes the main thread for a moment on a device, and the animation's timers would otherwise run out during the stall and skip the animation. The animation waits for the dashboard to report it is ready, then zooms and fades into it.

The container also wraps everything in `AccessibilityHost` (see [Accessibility](#accessibility)) and sets one scroll edge style for every scroll view. Launch with `-skipSplash` to go straight to the dashboard. On an iPad even then it is built after the window's first frame, never in it: built in that frame it stopped redrawing, and the Timer kept saying "No topic chosen" after a topic was picked.

## Navigation

`MainTabView` owns the app's state and a `TabView` with the `.sidebarAdaptable` style, so the tab bar can open into a sidebar. The tabs are in `AppNavigationTab`:

| Tab | Screen | Notes |
|---|---|---|
| Home | `HomeView` | Greeting, the session card, weekly streaks, the Revise banner and study analysis |
| Timer | `TimerSetupView` | Pick a circuit, a length and a tyre, then **Begin** |
| Explain | `ExplainView` | The race engineer. Speak, Sketch or Type, then the debrief |
| Flashcards | `FlashcardsView` | Chapters as tiles; a tile opens its deck with a zoom transition |

Settings opens from the gear in the top right of Home and Timer, as a screen pushed on that tab's `NavigationStack`, so it has the system back button. The Revise page presents Settings in a stack of its own.

Full-screen moments are layered over the tabs by the router: the **start lights** (`StartLightsView`), the **cockpit** (`FocusTimerView`), the **Congratulations** card and the onboarding (`WelcomeView`, also used by Add Profile; on an iPhone the onboarding is the system's sheet instead of a layer, with each question at the top, its choices filling the room below and Continue held at the bottom).

Back buttons: pushed screens use the system's own back button, untouched (`minimalBackButton()` in `Shared/Compat.swift` is now a no-op kept so call sites stay readable; no UIKit is used). Screens that cover the navigation bar, such as the cockpit and the Explain flow, draw one white chevron button. Only the tab bar is red. Button text and back chevrons are white (`litmusGlassButton()` sets the tint to white); the blue accent (`AppTheme.accent`) is kept for prominent button fills, sliders and selection marks.

## The focus timer

1. **Begin** on the Timer tab runs `beginLap()`, which resets the lap and shows the start lights.
2. When the fifth light is on, `startLap()` opens the cockpit, starts the clock and starts the Live Activity.
3. The clock (`LapClock`) is held by the router but not observed by it, so only the cockpit redraws each second.
4. The time left is computed from an **end date**, not by counting ticks. If the app goes to the background and returns, the clock is correct at once.

### The circuit

The track in the cockpit is the circuit from the design, stored as 92 points along its centre line, scaled to a unit box (`waypoints` in `FocusTimerView`). A spline through them is sampled into 600 points and parameterised by arc length. The lap has three sectors, drawn red, blue and yellow, which end at 33.9% and 72.9% of the track's length.

The timer is split into three equal parts. A piecewise mapping (`trackProgress`) makes the car reach the end of sector 1 and sector 2 exactly at one third and two thirds of the time, and the finish line at 100%.

### Coins

There are three checkpoints and one coin for each: one third, two thirds, and the end of the timer. `MainTabView.awardCheckpointCoinsIfDue()` awards them, once each per lap (`StudyProgressManager.awardLapCoin`). The cockpit pops a coin from below the screen, shows "+1" in the middle and flies it to the badge; the badge counts up when the coin lands.

When the timer reaches zero, the lap closes about two seconds later so the last coin can land.

A day's streak tick (the green check in Weekly Streaks) needs both a finished focus session and an explanation that day (`recordSession` and `recordExplanation` in `StudyProgressManager`). Today's circle is filled yellow; the tick is separate from it.

### Live Activity

With **Widget Timer** on in Settings, `startLap()` starts a Live Activity (`LiveActivityManager`). The widget (`LitmusWidgets/LitmusFocusLiveActivity.swift`) draws:

- the countdown, with `Text(timerInterval:)`;
- three sector bars, each a `ProgressView(timerInterval:)` for its third of the timer;
- the tyre compound, the topic and a paused state.

Because time itself drives the countdown and the bars, they keep moving while the app is in the background, with no updates sent. The app only updates the activity when the timer is paused or resumed.

A local notification for the end of the timer is scheduled when the lap starts, so it arrives even if the app is closed. It is cancelled if the student finishes early.

Study reminders (`NotificationManager`, `ReminderSchedule`) come every 1, 2, 3 or 4 hours through the day (8 am to 8 pm), or once a day at a time the student picks. The default is every 4 hours; someone who had already picked a daily time keeps it. Each time of day is one repeating `UNCalendarNotificationTrigger`; a repeating time-interval trigger would also fire at night. Once the daily goal is met, the rest of that day's reminders are skipped. That is at most 39 waiting requests (the system keeps 64). After a goal is met, the skipped times are set one by one for the next 1 to 3 days and go back to repeating when the app is next used.

`FocusTimerAttributes` is in `Shared/` because both the app (to start the activity) and the widget (to draw it) need it.

## Explaining and grading

The Explain tab has three ways to answer, in `ExplainInputMode`:

| Mode | Input | Code |
|---|---|---|
| Speak | On-device speech recognition | `LiveSpeechRecorder` |
| Sketch (`.write`) | Apple Pencil or finger, read with Vision text recognition | `PaperSketch` (in `SketchBoard.swift`), `PencilTextExtractor` |
| Type | The keyboard | `ExplainView` |

The engineer asks the question differently for each mode (`modeLine(_:)`), and the line is read aloud by `EngineerVoice`, which wraps `VoiceEngineService` (`AVSpeechSynthesizer`).

### The grading engine

For topics in the compiled curriculum, `FeedbackViewModel` runs the engine below. Other topics use the older `ConceptEvaluator` path.

```
answer ──▶ AnswerSorter ──▶ AttemptMachine ──▶ GradingCoordinator ──▶ RuleEngine ──▶ ProgressStore
           (is it gradable?)  (fixed states)    (model + code layers)   (fixed rules)   (SwiftData)
```

A reply to a follow-up of `shortReplyWords` (25) words or fewer takes one more step, in `gradeFollowUpScoped`: the model says whether it answers at all (`isAnswer`, `replyInstructions`). A non-answer leaves the results as they were. An answer that adds words of its own to the question (`addsToQuestion`) is graded as "The question was: … My answer: …", while topic and wrong-idea checks still read the reply alone, and a yes whose quote is only in the question becomes uncertain (`dropQuestionQuotes`). If the asked check still is not yes, `reading(of:meeting:)` grades the reply alone with `grade()`, on a copy of the concept cut to the asked point (`CompiledConcept.only`) and inside the same time limit, and takes a yes for that check only; a full reply (`fullReplyWords`, 5 new words) that `isAnswer` turned down is let through the same way. Longer replies are graded alone. A correction the comparison finds is kept only if the correct idea is also found in the new answer by itself (`confirmCorrections`). Measure with the `studentreply` mode of `Tools/model_experiments` (docs/MODEL_REPORT.md, 30 December 2026).

Typed answers are graded as typed. A spoken answer is tidied first, in `FeedbackViewModel.evaluate`: `SpeechNormalizer.normalize` (hesitation sounds, repeated and half-said words, self-corrections, chapter words heard wrongly, a sentence cut by a pause), then `TranscriptCleaner.clean` (close misspellings of chapter words). Neither step adds an idea. A self-correction takes out what the student took back: a swapped chapter word, or, after "sorry", "I mean" or "no wait", a phrase that is then said again (`applyRestarts`). Only there can a negation go, as part of the retracted phrase.

1. **`AnswerSorter`** (in `AttemptMachine.swift`) decides whether an answer can be graded at all: empty, unintelligible, "I don't know" and off-topic answers never reach grading.
2. **`AttemptMachine`** is a pure state machine: `ready`, `grading`, `awaitingFollowUp`, `correcting`, `finished` and the re-prompt states. The view model feeds events in and reads the state out.
3. **`GradingCoordinator`** turns an answer into checked results. Every layer has a switch in `GradingSettings`, with the measurement that decided it documented next to the switch. In order: the code checks; the model graders in parallel batches (15 s a batch, 30 s in all; omitted IDs are retried once; a failed or timed-out batch falls back to keyword matching); the keyword-stuffing guard; the re-check of a blocking "no" (a re-check "yes" resting on another key point's proof sentence, with no word of its own point, is turned back to "no" once proofs are in, `dropReusedQuotes`); the proof of every counted "yes" (a verbatim quote of at least four words, confirmed in context; a wrong-idea quote that turns out to be the card's wording is replaced by the student's own matching sentence before that confirmation, `restatement`; a wrong-idea quote that is not in the answer at all is replaced by the sentence that holds every word of the wrong idea in order, `statement`; a key-point quote copied from the check is replaced by the student's nearest words if they fit no other point better, `masteryRestated`; so is one that is not in the answer at all ("cotyledon one"); a quote whose spelling the model tidied, or to which it added back one noun the student had named just before, is traced back to the student's words, `ModelGrader.typedWords`; an answer without full stops, or a sentence of more than 35 words, has its quote read alone and then with eight words on each side, `widened`; a refused quote of a key point said almost in the check's own words is kept, capped at Likely mastered, `CodeGrader.saysInItsWords`; a key-point yes whose confirmed-in-context read fails is still kept, unproven and capped at Likely mastered, when the quote is a statement holding every textbook phrase of the check, `keepYesOnTextbookPhrasesInQuote`, docs/MODEL_REPORT.md 8zl); the evidence lift and the phrase-rule lift (below); `dropUnbackedYeses`; `confirmNamedItems` (list items, below); `rereadTurnedDownQuotes` (a point the model quoted and then turned down, when such points alone block a pass, is accepted only if three more readings all agree; `threeWaySecondReading`); `readNearestStretch` (in an answer of more than 24 words, core points that alone block a pass are asked about once more on the nearest 24 words, `ModelGrader.nearestStretch`; capped at Likely mastered; `nearestStretch`); `openNamedExamples` (a refused check that gives examples, two of which the answer names, is left open for a follow-up); and `holdUnfinishedAnswer` (an answer that stops mid-sentence does not get a core idea from that sentence). One exception sits in the textbook second look: an answer that is the concept's whole `cardText`, word for word and with nothing added (`CodeGrader.isWholeCard`, `copiedCardCounts`), meets every core check without asking the model and is not flagged as keyword stuffing. `keywordOverlap` (the off-topic test) also matches a long chapter word in another form (same first seven letters). After the decision, a catalogued wrong idea is not held against words that are the textbook's own (`CodeGrader.isBooksRun`), nor against a quote that has under a third of its key words or is a negated quote of a negated correction (`CodeGrader.couldStateWrongIdea`); an answer about this topic (the relevance check, or `CodeGrader.isAbout`) that did not pass, has no follow-up waiting and matched no stored misconception has its sentences checked against the card (`disputedSentences`, `ModelGrader.textbookAgainst`, five questions, the last of them "wrong, or the same in simpler words?", `disputeKindInstructions`; switch `nameUnlistedWrongIdeas`); the result is `EvaluationReport.disputed`, read only by `DebriefComposer`. Changes of 27 December 2026: before an answer passes, each sentence that says "not" of something the nearest textbook sentence does not is checked, and the required core idea it is about is left open (`holdDeniedFact`, `ModelGrader.denies`, `CodeGrader.deniedWords`; one "not" stacked on a textbook "not" needs no model); a flagged wrong idea that can be true together with the correction, asked in both orders, is dropped (`ModelGrader.fitsWith`); a mastery quote refused as a whole is asked again on the one sentence nearest the criterion (`nearestSentence`), and a key-point quote still refused is asked once more with the check named in words, if it fits no other point of the card better (`askAgainByName`, `ModelGrader.fitsBest`); a wrong-idea quote that is the textbook's point about the other half of a comparison is dropped (`CodeGrader.isBooksOtherHalf`); a sentence copied exactly from the topic's flashcard (`OwnWords.flashcard`) is never a wrong idea or a denial; and an explanation in full sentences is not counted as keyword stuffing (`readsAsExplanation`).
4. **`Graders`**: `CodeGrader` (checks that need no model: finite verb, keyword stuffing, term lists; `readsAsStatement` stands in for the finite-verb test when `NLTagger` returns no word classes, and `LitmusApp.init` asks for that language data at launch; in a sentence that ends with a full stop it also finds a verb the tagger read as a noun; `isPassage` keeps two or more full sentences from counting as keyword stuffing however many nouns they hold; `sentences(holding:in:)` picks the sentences for the textbook second look in `GradingCoordinator`; `RubricMatrix.sentences(speakingToEachPartOf:topic:in:)` picks them for a two-part check the model left uncertain, when the parts are said in different sentences), `ModelGrader` (the on-device model through a `ModelTransport`; its replies are checked, unknown IDs are dropped and anything that is not clearly true counts as "left out"; `FoundationModelsTransport` lists several checks under short names, `ShortIDs`, and puts the IDs back in the reply) and `LexicalGrader` (phrase matching and the fallback, never says no).
   The grader prompts are built from the compiled chapter (`GradingContext`): the key-point and cause-link checks are told the class, subject, chapter, topic and the NCERT textbook passage as the source of truth; the misconception, relevance, comparison and quote checks get only the role line (the passage made the model less willing to report what a student said).
5. **`RubricMatrix`** holds the PARAKH level mapping and the code layers that may overrule a model "no" (never to "Mastered"):
   - `supportWithEvidence`: the student's own sentence contains the textbook evidence phrase, not negated.
   - `supportWithPhrasing`: one sentence of the answer satisfies a compiled `acceptedPhrasings` rule of that check (see [Phrase rules](#phrase-rules)).
   - `supportWithMeaning` (NLEmbedding): off, it did not separate right from wrong statements.
6. **`RuleEngine`** is pure: no I/O, no clock, no model. The same checked results always give the same `EvaluationOutcome`. A pass needs every core key point and no stated misconception; supporting key points left out are listed, not held against the student. This is what keeps the verdict explainable and testable.
7. **`ProgressStore`** writes progress to SwiftData, only from the outcome's own properties, so a provisional result can never be saved as confirmed mastery.

**List items the model misses.** Asked about one item of a list at a time, the model sometimes quotes the question instead of the student, or takes only one of two items said together. `RubricMatrix.confirmNamedItems` works only on `minCount` key points and only after the model has accepted one item of that list: it ticks an item listed with the accepted one (only commas, "and", "or" and articles between them, no "not" in the sentence), and an item left uncertain that a statement of the answer names. It does nothing for a bare list of terms.

### Phrase rules

A check can carry `acceptedPhrasings`: groups of phrases that must all appear in one sentence of the answer (a sentence with a verb, no negation within three words before a phrase). Fields of a rule (`PhrasingRule` in `CompiledCurriculum.swift`): `all` (the anchor groups), `exclude`, `note`, `lemma` (match base forms, so "caused" matches "cause"), `generated` (derived by script, not hand written). A phrase ending in `*` matches any word that starts with it.

- **Hand-written rules** exist for Civics Class 10 chapters 1 and 2 (and two older checks). Each has test sentences in a v3 file (`docs/civ10_ch1_base_additional_v3.json`, `docs/civ10_ch2_phrasing_rules.json`): `sayings` that must fire, `negatives` that must not, and misconception `wrongSayings` that must not lift any check. `Tools/validate_chapter_v3.py` checks the file, `Tools/model_experiments/run.sh phrasecheck` checks the compiled rules with the app's own matcher.
- **Derived rules** (`"generated": true`) cover most other required checks: `python3 -I Tools/derive_phrasings.py candidates OUT.json`, then `GATE_IN=OUT.json GATE_OUT=gate.json Tools/model_experiments/run.sh gate`, then `apply OUT.json gate.json`; `strip` removes every derived rule. A candidate is kept only if it fires on its own key point's sentence and on none of the concept's misconception sentences, its other key points or 60 sampled sentences of other concepts. The derivation uses only the chapter's own text.
- The compiler (`Tools/compile_curriculum.py`) refuses a hand rule with fewer than 3 groups or fewer than 2 phrases in a group, and requires a reviewer `note` when the key point has a misconception. Single-phrase groups are allowed only for derived rules.
- In an answer of `RubricMatrix.shortAnswerWords` (90) words or fewer, a derived rule ticks a check only if `RubricMatrix.hearsEveryPart` also finds a telling word of every part of the criterion (parts are split at ";", ":", "and", "while", "but", "yet", "because" and similar; a lone word is not a part). This stops a rule whose words all sit in one half of a two-part point from ticking a half answer.
- On a check whose criterion depends on word order (`RubricMatrix.dependsOnWordOrder`: "than", "from … to", "while"/"but", "mostly"/"next", two directions of change, proportions; 348 checks) a matching rule, derived or hand written, ticks only if the model also says the answer states the whole point (`ruleMatchesTheModelAgrees`, logged in `ruleAsked`). "Lines go from north to south" holds the same words as the true statement. A new comparison word belongs in that function.
- Switches: `GradingSettings.phrasingSupport` (all rules) and `GradingSettings.generatedPhrasing` (derived ones only).
- A rule can lift only a required key-point check whose model result is "no", "not sure" or "left out", never when the student stated a misconception on that key point, never for a keyword-stuffed answer or a list of terms, and never above "Likely mastered".

### Provisional results and the drift check

The on-device model changes with OS updates. `DriftCheck` re-grades 30 labelled answers (`drift_set.json`) after the OS build changes and compares the agreement with a stored baseline. Until the check passes on the current build, the best outcome is **Likely mastered**, never **Mastered**.

`AppMaintenance` runs the background work: a 30-day clean-up of stored transcripts, re-grading saved Likely-mastered answers, and the drift check. It runs when the app becomes active and as a background processing task while the iPad charges.

Transcripts are stored only on the device.

## The curriculum

Chapters are authored as JSON in `LitmusApp/Resources/Chapters/ncert_*.json` and compiled to `LitmusApp/Compiled/*.compiled.json`, which the app loads from its bundle (`CompiledCurriculumStore`). A file written by an unsupported compiler version is refused as a whole, so no chapter is half-understood. The current content is 149 chapters, 1,569 concepts, 4,712 key points (3,609 core), 4,864 required checks, 1,433 misconceptions and 3,152 checks that carry phrase rules. Class 6 to 8 chapters are in the `Class 6/` to `Class 8/` folders; every tool that reads chapters looks into them.

| Content | Chapters |
|---|---|
| Class 10 Science | 13 |
| Class 9 Science | 13 |
| Class 10 Civics, Economics, History | 5 each |
| Class 10 Geography | 7 |
| Class 9 Social Science (`ncert_ss_9`, `ncert_ss2_9`) | 9 + 6 |
| Class 8 Science, Social Science | 13, 15 |
| Class 7 Science, Social Science | 12, 20 |
| Class 6 Science, Social Science | 12, 14 |

**Lists and pass rules.** A check is one idea. Write it in about 15 to 25 words: the idea and its reason, with dates, names and second examples as "such as" examples or left out, because the model asks for everything the sentence states. When you shorten or change a check, read the key point's `followUp` too: a right reply to it must meet the check. When a topic asks for three or more things that are interchangeable (oceans, millets, uses of washing soda), write one check per item with `isRequired: false` and give the key point `passRule: "minCount:2"`; keep the list whole only when every item is essential or the order is the point. Two processes or state changes are two required checks. A check that must not count toward the two belongs in another key point (role `extra`, `minCount:0` for one that is only listed). A core required check that gives examples ("such as a, b or c") is left open for a follow-up, not failed, when the model refuses it and the answer names two of them (`openNamedExamples`). See [LIST_CHECK_AUDIT.md](LIST_CHECK_AUDIT.md).

**The card text is the grading passage.** `cardText` of a concept is shown to the model as the source of truth for its key-point and cause-link checks (`GradingContext.passage`), and the in-app class test (`ClassTestRunner`) uses it as the "textbook" answer. It is not shown to students as a study card. A check can only be met if the card states its idea, so write or extend the card until it states every key point and every `requiredEvidence` phrase (`Tools/lint_chapter.py` checks this for new chapters). When a card is extended, add to the end, never in the middle: older tools quote from the start of the card. The study card itself comes from `short_cards.json`: entries marked `"source": "rewritten"` are written in Litmus's own words (not the textbook's) and are shown as they are. Only a topic without such an entry and with fewer than two checked bullets falls back to textbook sentences. A rewritten card must state every core idea; keep the textbook's technical terms and do not copy whole sentences. After any card change, run the card test on the topic (its own card as the answer, expected to pass; see [JSON_IMPROVEMENT_REPORT.md](JSON_IMPROVEMENT_REPORT.md)) and its labelled answers.

Class 6 to 8 status and what is still missing: [ADDING_CLASSES_6_TO_8.md](ADDING_CLASSES_6_TO_8.md), with a template and format guide in `docs/templates/`.

To add or change a chapter:

```bash
# edit the chapter file in LitmusApp/Resources/Chapters/, then:
python3 -I Tools/compile_curriculum.py migrate
python3 -I Tools/compile_curriculum.py      # checks everything; writes nothing if it finds an error
```

A follow-up is written once per key point (`Curriculum/followups`). When a key point has checks that question would not lead a student to, give that check its own `followUp` in the chapter JSON.

Lessons are edited in the chapter JSON itself. `Tools/chapters/dsl.py` can build a new chapter from a short description and checks every quote against the extracted textbook text. A chapter cannot contain a quote that is not in the book. The compile step uses the same check. [`Curriculum/README.md`](../Curriculum/README.md) describes the folders, the follow-up question files and the review report (`Curriculum/review_report.html`, rewritten by every compile). After a content change, run the engine tests, the `phrasecheck` mode and the benchmark (next section).

## Improving grading: the workflow

Grading can only be judged on answers, and real students' answers are not available, so the project keeps a **standing held-out benchmark**: `Tools/model_experiments/heldout_set.json` (185 developer-written answers on 44 concepts that no rule was built from). Its baseline, the rules for using it and the label conventions are in section 0 of [MODEL_REPORT.md](MODEL_REPORT.md).

1. Make the change (a rule, a criterion, a setting). Keep the grading architecture as it is unless there is a measured reason.
2. No-model checks first: `python3 -I Tools/compile_curriculum.py`, `Tools/run_engine_tests.sh`, `Tools/model_experiments/run.sh phrasecheck` (set `PREFIX=""` for every concept; `V3=...` for a v3 file; `STRESS_SET=...` with `FIRE_OUT=...` to see which rules fire on which answers).
3. Test the rows the change touches with the real model, once with the change off and once on (`GENERATED=0|1`, `PHRASING=0|1`, `STRESS_SET`, `STRESS_OUT`), one model run at a time. A model run takes about 8 seconds an answer (290 answers: about 40 minutes).
4. Run the benchmark: `Tools/run_benchmark.sh /tmp/bench.jsonl docs/benchmarks/heldout_2027-01-02_plain_checks.jsonl`. Accept the change only if correct passes do not drop, misconception and wrong-topic passes stay 0 and core-omission passes do not rise.
5. If failures were looked at to find the cause, write a fresh held-out set before the next round and record its baseline in the report. Do not write rules from benchmark answers.
6. Record the numbers and the limits in `docs/MODEL_REPORT.md`.

Card-text test: `STRESS_SET=Tools/model_experiments/cardtext_all_set.json` runs every topic's own card as the answer (about 3 hours for 961 topics; keep the Mac awake, a sleep stretches a row to 12 to 15 minutes and can change its result, so re-run rows slower than 5 minutes). When this set is run on old and new data to judge a card change, use the same experiment binary and compare row by row.

Notes that avoid mistakes: an answer that leaves out a fact of a supporting key point may pass by design; a model result is repeatable for the same input, so only affected rows need re-running; a labelled "must not pass" answer that really states the fact is a label problem, not a grading error.

When a check is shortened, "such as", "for example" and "or" may only stand before side facts. With the idea itself behind them the model gives the point for a list of examples. Before keeping a shorter wording, grade one short answer that uses its words and leaves out its idea; `Tools/model_experiments/loosened_check_probes.json` holds 90 of these. The result to read is that check's own state, not only whether the answer passed.

Word a check the way a student would say it: one idea, everyday words, about 16 words, and clear on its own. Then grade an answer that says only the neighbouring points (`Tools/model_experiments/unsaid_point_set.json` holds 1,300 of these, one per check). If the check is met although its idea was not said, the wording is too loose.

## Other parts worth knowing

- **Profiles.** `ProfileStore` lets two learners share an iPad. The active profile is copied into the `learner_*` settings; each profile after the first has its own SwiftData store (`LitmusApp.container(for:)`).
- **First-run tour.** `CoachTour` highlights the part of the screen a step is about while the learner tries it (`CoachTarget`, `CoachEvent`); nothing studied during the tour is saved. Each step starts the pages afresh (`demoReset`), and a deck or typing page opened while trying a step closes itself first (`CoachDemo.closePushedScreens()`). Do not put that reset on the `NavigationStack`: a new stack under a visible tab bar does not get the bar's space, and the page slides up under it. TipKit tips are in `LitmusTips`.
- **iCloud backup.** `CloudBackup` keeps a small progress summary (no transcripts) in the learner's iCloud key-value store, so progress survives deleting the app. It degrades silently without an iCloud account, and also in a build without the iCloud key-value entitlement (a free developer team cannot sign it): `CloudBackup.probe()` writes a test value and treats a refused sync as unavailable.
- **Review screen wording.** `own_points.json` maps a stored criterion to an own-words version, for every key-point and cause-link criterion, follow-up question and hint that shared a run of 8 or more words with a compiled passage (2,521 entries). Where a topic passed on the original sentences but failed on the own-words ones, even after fuller wording, its required criteria keep the textbook sentence (56 topics, 132 lines; 27 December 2026). `OwnWords.shown` applies it in `FeedbackPhrasing` and where a question or hint is shown, for display only; grading reads the criterion unchanged. A changed criterion no longer matches its entry, so update the file with it.
- **Flashcards.** Card text is authored, not generated on the device: `short_cards.json` holds own-words bullets (`"source": "rewritten"`, drafted with an AI assistant, not yet read by a teacher), shown as they are by `ShortCards`. Each entry may also hold `fix`, an own-words version of the topic's first correction; `OwnWords.shownFix` (CompiledCurriculum.swift) shows it on the lightbulb tip and the review screen, while grading still reads the compiled sentence. The review's "what you missed" cards are the same lines, those nearest the missed ideas first (`ShortCards.reviewCards`). `Tools/short_cards/run.sh` only fills topics that have no entry, with the on-device model, and those are checked by `CardCheck`.
- **Timer length.** `TimerAdvisor` recommends a length from the number of core ideas and the length of the topic text.
- **Class test (development builds only).** `ClassTestRunner`, started with the launch argument `-classTest "Class 10"`, grades every topic of a class on the device with the app's own grading code and writes `Documents/class_test_<class>.jsonl`; nothing is saved to progress.
- **Push groundwork.** `PushRegistration` stores the APNs token for a later server; nothing is sent today.

## Data and settings

| Store | What it holds |
|---|---|
| SwiftData | `ConceptProgress`, `AttemptRecord`, `ProvisionalRecord`: progress and saved answers |
| `UserDefaults` | Coins, weekly streaks, study minutes, session history (`StudyProgressManager`) |
| `@AppStorage` | Profile (`learner_*`), Settings toggles (`settings_*`) and Accessibility options (`a11y_*`) |

The profile keys are `learner_name`, `learner_grade`, `learner_curriculum`, `learner_nationality`, `learner_driver_number`, `learner_about` and `learner_daily_goal_minutes`. The Accessibility keys are in `A11yKey`.

## Accessibility

Settings has an **Accessibility** page with Text Size (seven steps), Bold Text, Reduce Motion and Haptic Feedback. They sit beside the system's own settings and apply to the whole app.

`AccessibilityHost` reads the options and publishes them to the environment (`appTextScale`, `appBoldText`, `appReduceMotion`, `appHaptics`). It also sets `dynamicTypeSize`, so system text styles follow the Text Size step, and `legibilityWeight`, so Bold Text bolds system fonts.

Most text in the app is drawn at design sizes. Use these helpers so new text follows the options:

```swift
Text("Explain it").scaledFont(size: 22, weight: .semibold)        // instead of .font(.system(size:weight:))
view.haptic(.selection, trigger: value)                    // instead of .sensoryFeedback
@Environment(\.appReduceMotion) private var reduceMotion        // instead of the system key
```

Reduce Motion is on when either the system's switch or the app's is on. Never use motion as the only way to show something; pair it with haptics or text.

Two more helpers live in `LitmusApp/DesignSystem/Accessibility.swift`. Open covers, decks and sheets with `zoomsOpen(from:in:)` rather than `navigationTransition(.zoom)`: it drops the zoom when Reduce Motion is on. Put `coversScreenForVoiceOver()` on any layer drawn over the whole screen, or VoiceOver goes on reading the page behind it.

## Layout that follows the window

The sidebar changes the width of the content while it animates. Reading that width into state on every frame would rebuild the screen for every frame of the animation. `onSettledWidth` (`LitmusApp/DesignSystem/WindowLayout.swift`) reports the width once, when it first appears and again after it has stopped changing for 140 milliseconds.

Home measures the width with a spacer that the content cannot widen. The content sits in an overlay of the spacer; measuring the content itself would make a wide layout widen its own container, and the layout would never shrink back.

Sizes on Home come from `d(_:)`, which scales the Figma design's points by the screen width (1312 points wide in landscape, 820 in portrait). Below 1100 points wide, Home switches to a one-column portrait layout.

An iPhone on its side is only about 400 points high. What is stacked when the phone is upright goes side by side there: `isSideways` in `ExplainView` and `HintsView` (compact height, not an iPhone Duo), `isSideways` in `FocusTimerView` (the control card stands beside the track), and `isShort` for the flashcard deck. Test every Explain page sideways after changing one: start, listening, typing with the keyboard up, review, hints and summary. The Debug launch argument `-debugSummary` opens the summary without grading an answer.

On the full-screen flashcard the accuracy note and **Report an error** come after the last line, at the end of the scroll (`noteFor` in `NarratedText`), so the card's text has the whole height.

### The iPad's status bar

An iPad shows no status bar; an iPhone keeps its own. Apple's guidelines advise against hiding it for good; this was a deliberate choice for a cleaner screen. The system lays the tab bar and every page out from the top edge, and the profile picture and Settings float in the top corner, 24 points in (`MainTabView`).

- **Hiding:** `hidesStatusBarOnPad()` on the app's root and on every full-screen cover. A cover decides this for itself; the root does not reach it.
- **At launch:** two iPad-only keys in `Info.plist`: `UIStatusBarHidden~ipad` (hidden) and `UIViewControllerBasedStatusBarAppearance~ipad` (off). With the second one on, each screen asks for the bar to be hidden, and that request counts only after the first frame: the bar came back for 0.1 to 0.4 seconds about a second after every launch. Off, iPadOS hides it for the whole app before any screen exists. Three filmed launches showed no bar. The iPhone keeps both keys as they were.
- **Navigation bar:** the Timer tab hides its empty navigation bar on an iPad. Left visible, it first took a row under the tab bar and then gave it back, so the card slid up as the tab opened. Hide it on the Timer only: on a page that hides the tab bar for a while (a deck does), the space for the tab bar comes back through the navigation bar.
- **Corner buttons:** the row is 44 points high on every tab, so Settings stays in one place when the tab changes.
- **Tried, not kept:** keeping the bar's strip free with `additionalSafeAreaInsets`, and moving the corner buttons into the system toolbar.

## Supporting iPadOS 26 and later

The deployment target is iPadOS 26 (raised from 18 on 30 December 2026, because Apple's Foundation Models, which grades, needs 26). The code written only for 18 to 25 was removed: material fallbacks in `Shared/Compat.swift`, the PencilKit sketch canvas, and the version checks. `LiveSpeechRecorder` still has the `SFSpeechRecognizer` path, for devices and locales `SpeechTranscriber` does not support. Only APIs newer than 26 need `#available`.

- **Grading model.** iOS 26 does not mean the model is there: it also needs a device with Apple Intelligence, switched on and downloaded. Without it grading uses the keyword fallback, and Aarushi says why.
- **Glass and controls.** The helpers in `Shared/Compat.swift` also follow Reduce Transparency and Increase Contrast, so keep using them.

## App blocking (Screen Time)

`ScreenTimeManager` shields the apps chosen in Settings while a lap runs (`FamilyControls`, `ManagedSettings`). **Check the entitlements before a device or TestFlight build.** The full list of steps is in [TESTFLIGHT_CHECKLIST.md](TESTFLIGHT_CHECKLIST.md). The checked-in `Litmus.entitlements` holds only the App Group `group.dev.Mohith.Litmus`. The iCloud key-value entry (`com.apple.developer.ubiquity-kvstore-identifier`, used by `CloudBackup`; the app does not use CloudKit) is switched off for now because a personal team cannot sign it. **Before a TestFlight build with the paid developer account:** set the Team on both targets (Litmus and LitmusWidgets), then add the iCloud capability to the Litmus target with Key-value storage ticked (CloudKit unticked); Xcode writes the key back into `Litmus.entitlements` for Debug and Release, so nothing else is needed; `LitmusWidgets.entitlements` holds the same App Group. `Shared/LitmusWidgetData.swift` uses it to share the streak, daily goal and Revise topics with the Home Screen widgets, and both privacy manifests declare the reason for it (`1C8F.1`). Neither file lists `com.apple.developer.family-controls`: add that capability in Xcode (Signing & Capabilities) when you need app blocking. Family Controls works in development with the Family Controls (Development) capability; **TestFlight and the App Store need Apple's approval of the Family Controls (Distribution) request for `dev.Mohith.Litmus`.** An older copy of the release entitlements (Family Controls plus the App Group) is in `Litmus.release.entitlements` and `LitmusWidgets.release.entitlements` in the repository root; the Xcode project does not use them.

The system blocks at most 50 apps, 50 websites and 50 categories at once; `startBlocking` keeps within that and the App Blocking screen says so. The `LitmusShieldMonitor` extension is what lifts a shield when a lap ends while Litmus is closed, and it needs its own Family Controls approval.

A shield lives in the system, not in the app. `startBlocking(for:)` records when it must end, and `reconcileShield(coldLaunch:)` lifts a shield the app left behind: at every launch, and when the app becomes active after the lap's time has passed.

## Design decisions

- **Liquid Glass is for tiles and controls.** Tiles use `.glassEffect(.regular)`. Controls that respond to touch add `.interactive()`. Glass is not stacked on glass: items inside a glass card use a plain fill.
- **One scroll edge style.** `.scrollEdgeEffectStyle(.soft, for: .all)` is set once at the app root.
- **Official controls.** Pickers are `Picker`, with `.segmented` for the subject and `.inline` inside a `Menu` for the chapter and topic lists. Settings uses `NavigationStack`, `NavigationLink` and `navigationTitle`.
- **SF Symbols for every interface icon.** Artwork (the characters and the textbook diagrams) is the only image content.
- **Motion that explains.** Transitions show where something came from: the Flashcards tile zooms into its deck, the coin flies to the badge it adds to.
- **Always reachable.** Touch targets are at least 44 points. Text follows the Text Size step. Custom controls carry accessibility labels.

## Media and assets

- **Asset catalog** (`LitmusApp/Assets.xcassets`): app colours, the characters, and the NCERT diagrams used by flashcards (`chem_*` and `bio_*`). A diagram is linked to its concept in `ConceptDiagrams.swift`.
- **Picture format.** A picture without see-through parts goes in as a JPEG, longest side 1600 pixels (profile pictures 420), quality 92 in `sips` (`sips -s format jpeg -s formatOptions 92 -Z 1600 in.png --out out.jpg`; `-Z` also enlarges, so leave it out for a smaller picture). Only pictures with see-through parts stay PNG.
- **The engineer** is not a video. `EngineerAvatarView` animates the stills in the asset catalog live (a slow head sway, breathing, blinking).
- **App icon.** `Logo_Litmus.icon`, made in Icon Composer.

## Tests

| Script | What it checks |
|---|---|
| `Tools/run_engine_tests.sh` | The rule engine's invariants, for every outcome of every concept (four parts side by side, about two minutes) |
| `Tools/run_grader_tests.sh [--live]` | The graders against the compiled chapters (`--live` also uses the real model) |
| `Tools/run_maintenance_tests.sh` | Clean-up, re-grading and the drift check |
| `Tools/run_app_flow_tests.sh` | An attempt from answer to saved progress |
| `Tools/run_drift_baseline.sh` | Re-measures the drift baseline with the real on-device model |
| `Tools/run_regression_gate.sh` | Regression gate for the grading pipeline on the real model (about 15 minutes): the suites pass, no keyword list passes, no "must not pass" answer passes |
| `Tools/run_benchmark.sh` | The standing held-out benchmark (185 answers plus 64 wrong-topic checks, about 35 minutes on the real model; `Tools/benchmark_summary.py` compares two result files) |
| `Tools/model_experiments/run.sh <mode>` | Builds the experiment tool; modes `stress` (end to end on an answer set), `phrasecheck` and `gate` (no model, test phrase rules) and older comparison modes |
| `Tools/topic_report.py [CARD_RESULT.jsonl] [--out PATH]` | No model: one row per topic (961) with rule coverage, evidence in the card, labelled answers, the card-test result and what to do; writes PATH.csv and PATH.md. Last run 14 Dec: card test 940 of 961 pass (`docs/benchmarks/card_text_run_2026-12-14.jsonl`) |
| `Tools/lint_chapter.py FILE.json [--strict]` | No model: checks a new chapter file (evidence phrases in the card, long or multi-part criteria, lists that should be one check per item, missing follow-ups) before it goes into `LitmusApp/Resources/Chapters/` |
| `Tools/extract_pdf_text.swift FILE.pdf` | macOS only (PDFKit): writes the textbook text in the format of `Curriculum/pdf_text/*.txt` to standard output, so the compiler can check a new book's quotes |
| `Tools/validate_chapter_v3.py FILE` | A hand-written rule file: sayings, negatives, wrong sayings, links |
| `Tools/run_release_eval.sh`, `Tools/release/release_gate.py` | The release gate: a held-out, human-labelled answer set decides whether grading can ship |

The scripts compile the engine's source files directly with `swiftc`, so keep the engine files free of UI imports. After changing the engine, the curriculum or any rule, run the engine tests. The model scripts need a Mac with Apple Intelligence and must never run two at once.

## Troubleshooting

**The build fails with a signing error.** Choose your own team for both targets, and change the bundle identifiers if they are not yours.

**The timer's Live Activity does not appear.** Check that **Widget Timer** is on in Settings, and that Live Activities are allowed for Litmus in iPadOS Settings. The widget extension must be built and embedded: build the **Litmus** scheme, not only the app target.

**Grading is always "keyword" matching.** The on-device model is not available, for example on a simulator or a device without Apple Intelligence. The keyword grader is the fallback, and results can only be **Likely mastered** at best.

**A correct answer fails in the app but passes in the harness.** Check the word tagger inside the running app: tag any sentence with `NLTagger(tagSchemes: [.lexicalClass])`. If every word is `OtherWord`, the process has no word classes; `CodeGrader.hasFiniteVerb` then falls back to `readsAsStatement` (see `docs/MODEL_REPORT.md` 8zd).

**A phrase rule does not fire.** Check it with `Tools/model_experiments/run.sh phrasecheck`: the sentence needs a finite verb, every anchor group needs a phrase in that one sentence, a negation word within three words before a phrase blocks it, and the check must be a required key-point check whose model result was not "yes".

**The compiler rejects a rule.** A hand rule needs at least 3 groups with at least 2 phrases each (`generated: true` rules may use single-phrase groups), only the keys `all`, `exclude`, `note`, `lemma` and `generated`, and a reviewer `note` on a key point that has a misconception.

**A notification prompt covers the screen on first launch.** That is the system's permission prompt for notifications.

**Measuring speed.** Use a Release build and Instruments (`xctrace record --template 'Time Profiler' --device <id> --attach Litmus`). Move through the app with taps only: reading the screen with an accessibility tool blocks the app for about half a second each time and looks like a hang. `ActivityHeatmap` is `Equatable` so that Home does not draw a whole year of squares again on every change.

## Conventions

- Names: a screen is named for what it shows and ends in `View` (`HomeView`, `TimerSetupView`, `ExplainView`); a file is named for the main type it holds. There is no app-wide prefix. Modifiers that add the app's own behaviour have plain verbs: `scaledFont`, `haptic`, `litmusGlassButton`, `litmusGlass`.
- Comments describe why, in plain sentences. Each file starts with a header that says what it is for.
- New screens use the accessibility helpers, glass tiles and the back-button rules in [Navigation](#navigation).
- Keep the engine pure: `RuleEngine` and `AttemptMachine` have no I/O, no clock and no model, so they can be tested exhaustively.

**The flashcard said back.** An answer made of every sentence of the topic's flashcard, word for word, is credited in code without the model (`saysWholeCard`). A card sentence with a "not" added or removed cannot pass (`flippedSentence`). Both are checked in `GradingCoordinator`; anything else is graded as described above.
