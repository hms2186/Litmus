# Litmus developer guide

How Litmus is built, how to change it, and why it is built that way. Read the [README](../README.md) first for what the app does and how to run it.

## Contents

- [Code map](#code-map)
- [Requirements and targets](#requirements-and-targets)
- [How the app starts](#how-the-app-starts)
- [Navigation](#navigation)
- [The focus timer](#the-focus-timer)
- [Explaining and grading](#explaining-and-grading)
- [The curriculum](#the-curriculum)
- [Data and settings](#data-and-settings)
- [Accessibility](#accessibility)
- [Layout that follows the window](#layout-that-follows-the-window)
- [Design decisions](#design-decisions)
- [Media and assets](#media-and-assets)
- [Tests](#tests)
- [Troubleshooting](#troubleshooting)
- [Conventions](#conventions)

## Code map

`Litmus/` is grouped by what a file is for. The project uses synchronized folders, so a new file placed in one of these folders joins the target on its own; no project edit is needed.

| Folder | What lives there | Start reading at |
|---|---|---|
| `App/` | Launch, the tab bar and navigation, the splash screen | `LitmusApp.swift`, then `MainTabView.swift` (the tab bar) |
| `Home/` | Greeting, Weekly Streaks, subject and chapter tiles | `HomeView.swift` |
| `Timer/` | Timer setup, the running timer on its circuit (`FocusTimerView`), start lights, Live Activity, notifications, widget sync | `TimerSetupView.swift`, `FocusTimerView.swift` |
| `Explain/` | Speak, Sketch and Type, the race engineer's voice, hints, the review card | `ExplainView.swift` |
| `Flashcards/` | Decks, the library and covers, revise mode, card narration, concept diagrams | `FlashcardLibrary.swift`, `FlashcardsView.swift` |
| `Settings/` | Settings, accessibility, app blocking, profiles, onboarding | `SettingsView.swift` |
| `Grading/` | The rule engine, graders, the coordinator, guardrails and the drift check | `RuleEngine.swift`, `GradingCoordinator.swift` |
| `Curriculum/` | Compiled curriculum, the catalog, progress and streak storage | `CurriculumLoader.swift`, `StudyProgressManager.swift` |
| `DesignSystem/` | Fonts, haptics, accessibility environment, layout helpers and shared models | `Accessibility.swift`, `WindowLayout.swift` |

Resources (`Assets.xcassets`, the `ncert_*.json` chapter sources, `Compiled/`, videos and sounds) stay at the top of `Litmus/` because the app loads them from the bundle by name. `Info.plist` also stays there: the project excludes it from the target by its path.

Rules for adding code:

- A screen goes in the folder of its tab. Code used by two or more tabs goes in `DesignSystem/` (UI) or `Curriculum/` (data).
- The files the test scripts in `Tools/` compile (`RuleEngine`, `Graders`, `GradingCoordinator`, `AttemptMachine`, `CompiledCurriculum`, `CompiledCurriculumStore`, `ProgressStore`, `DriftCheck`) must not import SwiftUI. If you move one, update the paths in `Tools/run_*.sh` and `FROZEN_FOLDER` in `Tools/release/release_gate.py`.
- Code shared with the widget extension goes in `Shared/`.
- Colours and button styles come from `AppTheme` and the helpers in `Shared/Compat.swift`; do not set them per screen.

## Requirements and targets

| | |
|---|---|
| Xcode | 26.6 or later |
| Deployment target | iPadOS 18 to iPadOS 27 (the app also builds for iPhone) |
| Language | Swift 5 language mode, SwiftUI throughout |
| Default isolation | `MainActor` (`SWIFT_DEFAULT_ACTOR_ISOLATION`) |
| Frameworks | SwiftUI, SwiftData, FoundationModels, Speech, AVFoundation, AVKit, PencilKit, Vision, NaturalLanguage, ActivityKit, WidgetKit, UserNotifications, BackgroundTasks |

The project has two targets.

| Target | Product | Bundle identifier |
|---|---|---|
| `Litmus` | The app | `dev.Mohith.Litmus` |
| `LitmusWidgets` | A widget extension, embedded in the app | `dev.Mohith.Litmus.LitmusWidgets` |

Folders are Xcode *synchronized groups*: add a file to `Litmus/`, `LitmusWidgets/` or `Shared/` on disk and it joins its target, with no project edit. `Shared/` belongs to both targets. `Info.plist` in each folder is excluded from compiling and used as the target's Info file.

## How the app starts

`LitmusApp` creates the SwiftData container and registers the background task, then shows `LaunchContainer`.

`LaunchContainer` shows the launch animation first (`LitmusSplashView`). The dashboard (`MainTabView`) is **not built until the animation has fully appeared**. Building it takes the main thread for a moment on a device, and the animation's timers would otherwise run out during the stall and skip the animation. The animation waits for the dashboard to report it is ready, then zooms and fades into it.

The container also wraps everything in `AccessibilityHost` (see [Accessibility](#accessibility)) and sets one scroll edge style for every scroll view. Launch with `-skipSplash` to go straight to the dashboard.

## Navigation

`MainTabView` owns the app's state and a `TabView` with the `.sidebarAdaptable` style, so the tab bar can open into a sidebar. The tabs are in `AppNavigationTab`:

| Tab | Screen | Notes |
|---|---|---|
| Home | `HomeView` | Greeting, the session card, weekly streaks, the Revise banner and study analysis |
| Timer | `TimerSetupView` | Pick a circuit, a length and a tyre, then **Begin** |
| Explain | `ExplainView` | The race engineer. Speak, Sketch or Type, then the debrief |
| Flashcards | `FlashcardsView` | Chapters as tiles; a tile opens its deck with a zoom transition |

Settings opens from the gear in the top right of Home and Timer, as a screen pushed on that tab's `NavigationStack`, so it has the system back button. The Revise page presents Settings in a stack of its own.

Full-screen moments are layered over the tabs by the router: the **start lights** (`StartLightsView`), the **cockpit** (`FocusTimerView`), the **Congratulations** card and the onboarding.

Back buttons: pushed screens use the system's chevron-only back button (`minimalBackButton()` in `Shared/Compat.swift`; SwiftUI has no modifier for it, so it sets `backButtonDisplayMode` through UIKit). Screens that cover the navigation bar, such as the cockpit and the Explain flow, draw one white chevron button. Only the tab bar is red. Button text and back chevrons are white (`glassButton()` sets the tint to white); the blue accent (`AppTheme.accent`) is kept for prominent button fills, sliders and selection marks.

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

`FocusTimerAttributes` is in `Shared/` because both the app (to start the activity) and the widget (to draw it) need it.

## Explaining and grading

The Explain tab has three ways to answer, in `ExplainInputMode`:

| Mode | Input | Code |
|---|---|---|
| Speak | On-device speech recognition | `LiveSpeechRecorder` |
| Sketch (`.write`) | Apple Pencil, read with Vision text recognition | `PencilDrawingCanvasView` (in `ExplainView.swift`), `PencilTextExtractor` |
| Type | The keyboard | `ExplainView` |

The engineer asks the question differently for each mode (`modeLine(_:)`), and the line is read aloud by `EngineerVoice`, which wraps `VoiceEngineService` (`AVSpeechSynthesizer`).

### The grading engine

For topics in the compiled curriculum, `FeedbackViewModel` runs the engine below. Other topics use the older `ConceptEvaluator` path.

```
answer ──▶ AnswerSorter ──▶ AttemptMachine ──▶ GradingCoordinator ──▶ RuleEngine ──▶ ProgressStore
           (is it gradable?)  (fixed states)    (graders, bounded)     (fixed rules)   (SwiftData)
```

1. **`AnswerSorter`** (in `AttemptMachine.swift`) decides whether an answer can be graded at all: empty, unintelligible, "I don't know" and off-topic answers never reach grading.
2. **`AttemptMachine`** is a pure state machine: `ready`, `grading`, `awaitingFollowUp`, `correcting`, `finished` and the re-prompt states. The view model feeds events in and reads the state out.
3. **`GradingCoordinator`** turns an answer into checked results. It runs the code checks, then the model graders in parallel batches, retries omitted IDs once, guards against keyword stuffing, and falls back to keyword matching if a batch fails or times out. Every model call is bounded in time.
4. **`Graders`**: `CodeGrader` (checks that need no model), `ModelGrader` (the on-device model through a `ModelTransport`; its replies are checked, unknown IDs are dropped and anything that is not clearly true counts as "left out") and `LexicalGrader` (keyword fallback, never says no).
   The grader prompts are built from the compiled chapter (`GradingContext`): the key-point and cause-link checks are told the class, subject, chapter, topic and the NCERT textbook passage as the source of truth; the misconception, relevance, comparison and quote checks get only the role line (the passage made the model less willing to flag a wrong idea). The model runs with permissive guardrails, which apply to string generation only; its reply is just true/false or copied words. Measured results and how to repeat them are in `Curriculum/official/EXPERIMENT_instructions.md` and `Tools/model_experiments/`.
5. **`RuleEngine`** is pure: no I/O, no clock, no model. The same checked results always give the same `EvaluationOutcome`. This is what keeps the verdict explainable and testable.
6. **`ProgressStore`** writes progress to SwiftData, only from the outcome's own properties, so a provisional result can never be saved as confirmed mastery.

### Provisional results and the drift check

The on-device model changes with OS updates. `DriftCheck` re-grades 30 labelled answers (`drift_set.json`) after the OS build changes and compares the agreement with a stored baseline. Until the check passes on the current build, the best outcome is **Likely mastered**, never **Mastered**.

`AppMaintenance` runs the background work: a 30-day clean-up of stored transcripts, re-grading saved Likely-mastered answers, and the drift check. It runs when the app becomes active and as a background processing task while the iPad charges.

Transcripts are stored only on the device.

## The curriculum

Chapters are authored as JSON in `Litmus/ncert_*.json` and compiled to `Litmus/Compiled/*.compiled.json`, which the app loads from its bundle (`CompiledCurriculumStore`). A file written by an unsupported compiler version is refused as a whole, so no chapter is half-understood.

| Content | Chapters |
|---|---|
| Class 10 Science | 13 |
| Class 9 Science | 13 |
| Class 10 Civics, Economics, History | 5 each |
| Class 10 Geography | 7 |
| Class 9 Social Science | 15 |

To add or change a chapter:

```bash
python3 -I Tools/chapters/sci10_1.py        # build a chapter from its compact description
python3 -I Tools/compile_curriculum.py migrate
python3 -I Tools/compile_curriculum.py      # checks everything; writes nothing if it finds an error
```

`Tools/chapters/dsl.py` builds a chapter from a short description and checks every quote against the extracted textbook text. A chapter cannot contain a quote that is not in the book. The compile step uses the same check. [`Curriculum/README.md`](../Curriculum/README.md) describes the folders, the follow-up question files and the release checks.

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

## Layout that follows the window

The sidebar changes the width of the content while it animates. Reading that width into state on every frame would rebuild the screen for every frame of the animation. `onSettledWidth` (`Litmus/DesignSystem/WindowLayout.swift`) reports the width once, when it first appears and again after it has stopped changing for 140 milliseconds.

Home measures the width with a spacer that the content cannot widen. The content sits in an overlay of the spacer; measuring the content itself would make a wide layout widen its own container, and the layout would never shrink back.

Sizes on Home come from `d(_:)`, which scales the Figma design's points by the screen width (1312 points wide in landscape, 820 in portrait). Below 1100 points wide, Home switches to a one-column portrait layout.

## Supporting iPadOS 18 to 27

The deployment target is iPadOS 18. Liquid Glass, the glass button styles, the scroll edge effect, `SpeechAnalyzer` and Foundation Models arrive in iPadOS 26, so none of them may be called directly.

- **Glass and controls.** Use the helpers in `Shared/Compat.swift`: `glassBackground(in:)` (with `interactive:`, `clear:` and `tint:`), `glassButton()`, `glassProminentButton()` and `softScrollEdge(for:)`. On iPadOS 26 and later they draw the real thing; before that, a system material or bordered style.
- **Grading model.** `makeDefaultModelTransport()` returns the on-device model on iPadOS 26 and later and `UnavailableTransport` before that, so grading uses the keyword fallback and the best outcome is **Likely mastered**.
- **Speech.** `LiveSpeechRecorder` uses `SpeechAnalyzer` on iPadOS 26 and later and the `SFSpeechRecognizer` path before that. The iPadOS 26 types are held type-erased because a stored property cannot be available only from a later system.
- Any new use of an API newer than iPadOS 18 needs `#available(iOS 26.0, *)` and a fallback. Test on an iPadOS 18 simulator as well as the newest.

## App blocking (Screen Time)

`ScreenTimeManager` shields the apps chosen in Settings while a lap runs (`FamilyControls`, `ManagedSettings`). `Litmus.entitlements` carries `com.apple.developer.family-controls`. It works in development with the Family Controls (Development) capability; **TestFlight and the App Store need Apple's approval of the Family Controls (Distribution) request for `dev.Mohith.Litmus`.**

A shield lives in the system, not in the app. `startBlocking(for:)` records when it must end, and `reconcileShield(coldLaunch:)` lifts a shield the app left behind: at every launch, and when the app becomes active after the lap's time has passed.

## Design decisions

- **Liquid Glass is for tiles and controls.** Tiles use `.glassEffect(.regular)`. Controls that respond to touch add `.interactive()`. Glass is not stacked on glass: items inside a glass card use a plain fill.
- **One scroll edge style.** `.scrollEdgeEffectStyle(.soft, for: .all)` is set once at the app root.
- **Official controls.** Pickers are `Picker`, with `.segmented` for the subject and `.inline` inside a `Menu` for the chapter and topic lists. Settings uses `NavigationStack`, `NavigationLink` and `navigationTitle`.
- **SF Symbols for every interface icon.** Artwork (the characters and the textbook diagrams) is the only image content.
- **Motion that explains.** Transitions show where something came from: the Flashcards tile zooms into its deck, the coin flies to the badge it adds to.
- **Always reachable.** Touch targets are at least 44 points. Text follows the Text Size step. Custom controls carry accessibility labels.

## Media and assets

- **Asset catalog** (`Litmus/Assets.xcassets`): app colours, the characters, and the NCERT diagrams used by flashcards (`chem_*` and `bio_*`). A diagram is linked to its concept in `ConceptDiagrams.swift`.
- **The engineer** is not a video. `EngineerAvatarView` animates the stills in the asset catalog live (a slow head sway, breathing, blinking).
- **App icon.** `Logo_Litmus.icon`, made in Icon Composer.

## Tests

| Script | What it checks |
|---|---|
| `Tools/run_engine_tests.sh` | The rule engine's invariants, for every outcome of every concept |
| `Tools/run_grader_tests.sh` | The graders against the compiled chapters |
| `Tools/run_maintenance_tests.sh` | Clean-up, re-grading and the drift check |
| `Tools/run_app_flow_tests.sh` | An attempt from answer to saved progress |
| `Tools/run_drift_baseline.sh` | Re-measures the drift baseline with the real on-device model |
| `Tools/release/release_gate.py` | The release gate: a held-out, human-labelled answer set decides whether grading can ship |

The scripts compile the engine's source files directly with `swiftc`, so keep the engine files free of UI imports. After changing the engine or the curriculum, run the engine tests.

## Troubleshooting

**The build fails with a signing error.** Choose your own team for both targets, and change the bundle identifiers if they are not yours.

**The timer's Live Activity does not appear.** Check that **Widget Timer** is on in Settings, and that Live Activities are allowed for Litmus in iPadOS Settings. The widget extension must be built and embedded: build the **Litmus** scheme, not only the app target.

**Grading is always "keyword" matching.** The on-device model is not available, for example on a simulator or a device without Apple Intelligence. The keyword grader is the fallback, and results can only be **Likely mastered** at best.

**A notification prompt covers the screen on first launch.** That is the system's permission prompt for notifications.

## Conventions

- Names: a screen is named for what it shows and ends in `View` (`HomeView`, `TimerSetupView`, `ExplainView`); a file is named for the main type it holds. There is no app-wide prefix. Modifiers that add the app's own behaviour have plain verbs: `scaledFont`, `haptic`, `glassButton`, `glassBackground`.
- Comments describe why, in plain sentences. Each file starts with a header that says what it is for.
- New screens use the accessibility helpers, glass tiles and the back-button rules in [Navigation](#navigation).
- Keep the engine pure: `RuleEngine` and `AttemptMachine` have no I/O, no clock and no model, so they can be tested exhaustively.
