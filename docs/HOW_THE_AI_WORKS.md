# How Litmus's AI works, and what each file does

This page describes the app as built on 11 December 2026, including what the AI is allowed to do and what it is not.
Numbers come from `docs/MODEL_REPORT.md`, which has the runs behind them. Section 0 of that report holds the standing
benchmark every grading change is measured against.

## The idea in one paragraph

A student explains a topic in their own words (spoken, handwritten or typed). Litmus does **not** ask the on-device
language model "is this answer good?". It breaks the topic into a short list of small yes/no checks that come from the
NCERT chapter text, asks the model about them, asks it to **copy the exact words** from the student's answer as proof,
and then lets plain, deterministic code decide the result. The model is a reader. The decision is made by rules you can
read and test. Where the model says "no" to something the student plainly said, a second, code-only layer (phrase rules
written from the chapter) can overrule it, but only up to "Likely mastered".

## Why it is built this way

- A language model can sound sure and be wrong. Apple's own guidance for generative AI says small input changes can
  change the output, and that hallucination risk should be limited by scoping what the model is asked (Human Interface
  Guidelines, Generative AI).
- So the model is only asked narrow questions, never to invent facts, and every "yes" has to be backed by words the
  student actually said.
- Everything runs on the device with Apple's Foundation Models framework. Nothing the student says leaves the iPad.
- If the model is unavailable (no Apple Intelligence on the device, or it is off or still downloading), a non-AI fallback (keyword and
  phrase matching) still works, and it never gives the top result.

## What the curriculum looks like

149 chapter files (Class 6: 26, Class 7: 32, Class 8: 28, Class 9: 28, Class 10: 35; Science and Social Science in each)
are compiled into **1,569 concepts**. A concept has key points (4,712 in all; 3,609 are *core*, the rest
*supporting* or unscored), and each key point has checks. There are 4,856 *required* checks, 1,433 common misconceptions, and "cause
link" checks (`lnk_`) that need a real cause and effect. The checks are written from the textbook text and every
evidence quote in the data is verified against the extracted book by the compiler.

A key point normally needs all its required checks (`allRequired`). One that lists three or more things ("the five
oceans") has one check for each thing and passes when any two are named (`minCount:2`). Lists where every item is
essential (what a fire needs to burn) or where the order matters stay whole.

A check has an id (`chk_...`), a criterion in plain words ("States that ..."), and optionally `acceptedPhrasings`, the
phrase rules described below. Check kinds: key point (`chk_`), cause link (`lnk_`), misconception (`mchk_`), relevance
(`chk_relevance`) and comparison/quote checks used for follow-ups.

## The journey of one answer

1. **Speech or typing.** Spoken answers use Apple's `SpeechAnalyzer` / `SpeechTranscriber` (iOS 26; `SFSpeechRecognizer`
   before), with the chapter's terms, names and key nouns passed as hints. The older recogniser uses them; in a test on 16
   computer-voiced clips, `SpeechTranscriber` wrote exactly the same text with and without them.
   Handwriting is read with Vision. Typed text is used exactly as typed.
2. **Clean-up (speech only).** `SpeechNormalizer` takes out what the student did not mean to say ("um", "uh", repeated
   and half-said words, a short false start before "I mean" or "sorry"), joins a sentence that a thinking pause cut in
   two, and puts back chapter words the recogniser heard wrongly ("sarpunch" to "sarpanch"). It adds no idea and takes
   out no "not". `TranscriptCleaner` then snaps close misspellings to the chapter's vocabulary. A real English word is
   left alone, except a long one that differs only by an "h". Typed answers skip both.
3. **Sorting.** `AnswerSorter` decides if this is gradable at all: empty, too short, "I don't know", off topic. Those get
   a friendly prompt, not a grade.
4. **Checks.** `GradingCoordinator` runs the concept's checks against the on-device model in small batches (15 s per
   batch, 30 s in total, so a slow model cannot freeze the screen). Key-point and cause-link checks are given the
   chapter, the topic and the NCERT passage as the source of truth; misconception and relevance checks are given only a
   role line, because the passage made the model less willing to report what a student said.
5. **Keyword guard (code).** A list of terms with no statements ("reactants, products, coefficients...") has no
   finite verb (`NLTagger`) and cannot pass, however the model answered. A running app can find itself without the
   tagger's word classes (seen in the iPad simulator); the code then uses a simpler, stricter sentence test
   (`CodeGrader.readsAsStatement`) so that a correct answer can still pass. The tagger also reads some verbs as
   nouns ("humidity **refers** to water vapour"); in a sentence that ends with a full stop the code finds those from
   the subject and verb around them. Two or more full sentences joined by small words are never treated as a list,
   however many names they hold (`CodeGrader.isPassage`), so a passage about maps or dynasties is not mistaken for one.
6. **Re-check (model).** A "no" that is all that stands between the answer and mastery is asked again, alone, in a lenient
   wording.
7. **Proof (model + code).**
   A second look at a refused point cannot succeed by borrowing the sentence that already proved a different point.
   An answer about to pass is checked once more for a "not" the textbook does not have: a sentence that denies
   something the nearest textbook sentence says is put to the model, and the core idea it is about is left open for a
   follow-up (`holdDeniedFact`). A sentence copied exactly from the topic's flashcard is never treated this way, and is
   never counted as a wrong idea either. A flagged wrong idea is also dropped when the quote and the correction can both
   be true (`ModelGrader.fitsWith`).
   An answer that stops mid-sentence (it ends on "and", "or", "but", "because", "the", "a" or "an") does not get a core
   idea from that sentence; the learner is asked a follow-up instead (`holdUnfinishedAnswer`).
  
   When a student says a wrong idea almost word for word as the card writes it, the model sometimes "quotes" the card's
   wording, which is not in the answer. Code then takes the student's own matching sentence (most of the words shared both
   ways, negated or not alike) and confirms it like any other quote (`GradingCoordinator.restatement`).
   Every "yes" that counts must come with a quote of the student's own words: at least 4
   words, a full statement with a verb, found verbatim in the answer, and then confirmed by the model reading the quote
   in its context. A misconception flag is first checked by code, which drops a quote that holds under a third of the wrong
   idea's key words, or that is a negated statement of a negated correction ("can't be reduced" for "cannot be reduced")
   (`CodeGrader.couldStateWrongIdea`); the model then confirms it two-sided (does the quote take the wrong side, the right side or
   neither). A sentence copied whole from the card is never counted as a wrong idea, nor are six or more words of one card
   sentence said nearly word for word (`CodeGrader.isBooksRun`; leaving out a "not" or a limit such as "some" turns
   this off). A "yes" that fails any step is
   thrown out.
   A core check that is still not met, although the answer holds every textbook phrase for it word for word, is asked
   once more with only the sentences holding those phrases (`lookAtTextbookSentences`). A half answer lacks a phrase,
   so it gets no second look. The same step takes a core check of two or more parts that the model left "not sure",
   when the answer says the parts in different sentences: the model reads one sentence for each part together
   (`RubricMatrix.sentences(speakingToEachPartOf:topic:in:)`). The words of the topic's own name do not count as saying
   a part, and an answer that leaves a part out has no sentence for it.
   A key point the model said "yes" to with a genuine quote, and then declined when it read that quote alone, still counts if
   the quoted statement holds every textbook phrase for the check (no negation just before a phrase). It is kept as an
   unproven "yes", so the answer can reach "Likely mastered" but never "Mastered" (`keepYesOnTextbookPhrasesInQuote`).
   An answer that is the topic's whole study text, word for word, with nothing left out or added, counts as saying every
   core point, and is not treated as keyword stuffing for listing a lot (`CodeGrader.isWholeCard`,
   `copiedCardCounts`). One changed or missing sentence turns this off. It does nothing for answers in a student's own
   words.
   The off-topic test counts the chapter's words in the answer; a word of seven letters or more also counts in another
   form with the same first seven letters ("pilgrims" for "pilgrimage").
   A point that gives examples ("benefits such as job security, fixed hours or pensions") and that the model refused,
   although the answer names at least two of them, is left open so the app asks a follow-up. It never passes anything.
8. **Evidence lift (code, `RubricMatrix.supportWithEvidence`).** If the model said "no" but the student's own sentence
   contains the textbook evidence phrase, not negated, the check is lifted to "yes" and marked *lexical*.
9. **Phrase-rule lift (code, `RubricMatrix.supportWithPhrasing`).** The same for the compiled `acceptedPhrasings` rules
   of a check (see next section).
   **List items (code, `RubricMatrix.confirmNamedItems`).** In a "name any two" point where the model has accepted one
   item, an item said in the same breath ("the Pacific and Atlantic oceans") is ticked too, and so is an item the model
   left "not sure" that a statement of the answer names. With no accepted item, or for a bare list of words, nothing is
   ticked.
   **A copied or garbled quote (code, then model).** Sometimes the model "quotes" the check's wording, or words that are not in the
   answer. For a key point, the student's nearest words take its place if they fit no other point better. For a
   wrong idea, the student's own sentence does, if it says the wrong idea nearly word for word or holds all its words in the same order.
   Either way the replacement must pass the confirming question like any other quote.

   **Slips and missing full stops (code).** When the model tidies a misspelled sentence while copying it, the student's own words are
   found again (`ModelGrader.typedWords`). When an answer has no full stops, or the sentence is over 35 words, the copied words are read alone, then with a few words on
   each side. A key point said almost word for word, which the model quoted and then refused, is kept as Likely mastered
   (`CodeGrader.saysInItsWords`): a word may be missing, but not replaced, and numbers and "not"s must match.

   **The nearest stretch of a long answer (model).** Speech runs on, and the model can miss an idea in the middle of it. If core points
   are all that is left between an answer of more than 24 words and a pass, each is asked about once more on the 24 words nearest to
   it. A yes counts as Likely mastered at most (`readNearestStretch`).

   **A second question by name (model).** When the model refuses a quote it was asked to confirm, it is asked once more with the
   check named in words, but only if the quote fits this point at least as well as every other point of the card
   (`ModelGrader.fitsBest`). The first question alone turned down many right quotes; the second alone let in sentences about
   a neighbouring point.
   **Three more readings (model).** Sometimes the model says yes, quotes the right words, then says no when it reads the
   quote by itself. If such points are all that stands between the answer and a pass, each is read three more ways: the
   quoted sentence alone, that point alone against the whole answer, and "the whole point, part of it, or not at all?".
   It counts only if all three agree. The middle choice is what catches a half answer.
10. **Decision.** `RuleEngine` turns the check results into an outcome. No model involved. A pass needs every core key
    point to pass and no stated misconception; supporting points left out are listed, not held against the student.
    One clarification round is allowed when something is unclear.
    **The reply to a follow-up (model).** A reply of up to 25 words is first checked for being an answer at all. "I don't
    know", "that one" or "it is in our textbook" changes nothing. A real answer that adds to the question is read together
    with it ("The question was: … My answer: …"), so "its moist skin" is understood. A point resting on a quote found only
    in the question is left uncertain. If the asked point still fails, the reply is also graded by itself like a first
    answer, for that point only, and a pass there counts. Longer replies are graded alone.
    **Correcting a wrong idea (model).** It counts only if the new answer, read by itself, states the right idea.
11. **Feedback.** The review screen shows what was missing, vague and right, using the student's own quoted words.
    **A wrong idea no stored mistake covers (model, `ModelGrader.textbookAgainst`).** When an answer does not pass, no follow-up is waiting, no stored
    misconception fits it, and it is about this topic (the model says so, or no other topic of the chapter matches its words clearly better), each of its sentences (up to eight, leaving out the textbook's own) is asked about in
    turn: which textbook sentence shows it false, can the two both be true, does the textbook one support it, is it
    false against the whole passage, and is it really wrong or only the same thing said more simply. The textbook sentence must also share a word with the student's. Only when all the answers point the same way does the review say "You said …. The
    textbook says …" (two sentences at most). It changes no check, result or score (`nameUnlistedWrongIdeas`, at most
    10 seconds inside the 30).
12. **Saving.** `ProgressRecorder` stores the result per profile, on the device only.

## Phrase rules: how the code can overrule a model "no"

The small on-device model sometimes says "no" or "not sure" to an idea the student did state, especially in loose,
spoken wording. A *phrase rule* lets one sentence of the student's answer support such a check. A rule is a list of
**anchor groups**; every group needs one of its phrases in the same sentence.

```json
"acceptedPhrasings": [{ "all": [["farm*", "agricultur*"], ["credit", "loan*"], ["high interest", "interest rate"]],
                        "exclude": ["samiti*"], "lemma": true, "note": "reviewer note" }]
```

How a rule is matched (`RubricMatrix.matches`):

- The answer is split into sentences, and only a sentence with a finite verb counts.
- Words are lower-cased, apostrophes dropped, and a trailing "s" dropped from words longer than 3 letters, so "parties"
  matches "partie" and phrases are tokenised the same way. A phrase ending `*` matches any word that starts with it.
- With `"lemma": true` the base form of each word (NaturalLanguage lemmatiser) is also matched: "causes", "caused"
  and "causing" all match "cause".
- A phrase does not count if a negation word ("not", "never", "cannot", ...) is in the three words before it.
  `exclude` phrases switch the rule off for that sentence.
- A list of terms or a keyword-stuffed answer never lifts anything.
- In a short answer (90 words or fewer) a derived rule also needs every part of the point to be heard. A rule holds only
  three or four words, and they can all sit in one half of a two-part point ("physical infrastructure is the backbone of
  our nation" holds every word of the rule for "... is very important and makes life easier"). The criterion is split
  into its parts, and the answer must use at least one telling word of each (a word no other part has)
  (`RubricMatrix.hearsEveryPart`). A longer answer is left alone: it usually says each part in words the rule does not
  list. Hand-written rules are not affected.

What a rule may do: lift a model "no", "not sure" or "left out" on a **required key-point check** to "yes", marked
*lexical*. It cannot create "Mastered" (the best result is "Likely mastered"), it is skipped when the student stated a
misconception on that key point, and it never fires for a different concept.

A rule reads words, not their order. On a point where the order is the claim (a comparison, "from … to", one side set
against another with "while" or "but", a share or a rank, two directions of change, a proportion:
`RubricMatrix.dependsOnWordOrder`, 348 of the checks with rules) a matching rule ticks nothing by itself: the model is
asked "whole point, part of it, or not at all?", and only "whole point" lets the rule tick.

Two kinds of rules exist:

| Kind | Where | How made | Count |
| --- | --- | --- | --- |
| Hand written | Civics Class 10 ch.1 and ch.2, plus 2 earlier checks | Written from the textbook, each with 3+ student-voice test sentences that must fire and wrong sentences that must not; `Tools/validate_chapter_v3.py` and the `phrasecheck` mode test them | 103 rules on 102 checks |
| Derived (`"generated": true`) | Every other chapter | `Tools/derive_phrasings.py`: takes the claim of the criterion (examples after "e.g.", "such as" and brackets with examples are dropped), splits it into its parts, and takes the rarest textbook word of every part, all from one textbook sentence. A rule is kept only if it passes a gate: it fires on the key point's own sentence and on none of the concept's misconception sentences, its other key points, or 60 sampled sentences of other concepts. For the checks of Classes 9 and 10, written in plain words, the anchors are the check's own words (the `plain` mode), and the gate also uses the developer-written answers known to leave the idea out | 4,621 on 3,655 checks: a check whose wording changed keeps the rule made from the textbook's words and gets one from its own |

Together 3,757 of the 4,856 required checks carry a rule. `GradingSettings.phrasingSupport` switches all rules off and
`GradingSettings.generatedPhrasing` switches only the derived ones off. The compiler refuses a hand rule with fewer than
3 groups or fewer than 2 phrases per group, and requires a reviewer note on a key point that has a misconception.

## What the result can be

| Result | Meaning |
| --- | --- |
| Mastered | Every core idea confirmed by the model with a verified quote (PARAKH "Advanced") |
| Likely mastered | Core ideas evidenced, but at least one only by the student's own words or by a phrase rule (PARAKH "Proficient") |
| Partial / Not yet | Some ideas stated, the core not yet (PARAKH "Basic") |
| Needs clarification / correction | Unclear, or a wrong idea was stated |
| Not gradable / Off topic | Not graded on its merits |

The mapping to the three PARAKH proficiency levels is this app's own, written down in `RubricMatrix.swift` so it can be
reviewed. PARAKH defines the levels, not a scoring recipe for spoken answers.

## What each file does

### Content (the source of truth)
- `LitmusApp/Resources/Chapters/*.json` – the authored chapters: topics, key points with roles, textbook evidence phrases,
  checks, phrase rules, cause links, common misconceptions. **The model's own knowledge is not used.**
- `LitmusApp/Compiled/*.compiled.json` – what the app loads (`CompiledCurriculumStore`). A file from an unsupported
  compiler version is refused whole.
- `LitmusApp/Resources/Evaluation/` – `drift_set.json` (30 labelled answers for the drift check).
- `Tools/compile_curriculum.py`, `Tools/chapters/dsl.py` – compile and validate the chapters and verify every quote against
  the textbook text. `Tools/derive_phrasings.py` – derives the generated phrase rules (`candidates`, `apply`, `strip`).
  `Tools/validate_chapter_v3.py` – checks a hand-written rule file (sayings, negatives, wrong sayings).

### Grading (`LitmusApp/Grading`)
- `AttemptMachine.swift` – `AnswerSorter` and the small state machine: ready, grading, follow-up, finished.
- `GradingCoordinator.swift` – the whole pipeline: batching, time limits, quote proofs, guards, and `GradingSettings` (the
  switches for every layer; the ones that were measured and turned off are documented there with the report section).
- `Graders.swift` – `ModelGrader` (the on-device model and its system instructions), `LexicalGrader` (phrase matching,
  negation window) and `CodeGrader` (finite verb, keyword stuffing, term lists).
- `RubricMatrix.swift` – PARAKH mapping, the evidence lift, the phrase-rule lift and the experimental meaning match
  (`NLEmbedding`, off because its distances did not separate right from wrong statements).
- `RuleEngine.swift` – the final, deterministic decision.
- `SpeechNormalizer.swift` – tidies a spoken transcript (fillers, stutters, self-corrections, pauses, misheard terms, and the Indian English tag "no" as in
  "it is heavy no so it falls", which the grader used to read as a denial)
  and builds the recogniser's hint words.
- `TranscriptCleaner.swift` – snaps misheard speech to chapter vocabulary.
- `DriftCheck.swift` – re-tests the model on a fixed set after an OS update; until it passes, the best result is "Likely
  mastered".
- `AppMaintenance.swift` – 30-day transcript clean-up, background re-grade of saved answers, the drift check.
- `FeynmanContracts.swift` – the shared data types.

### Screens and speech (`LitmusApp/Explain`)
- `FeedbackViewModel.swift` – connects the screen to the engine; warms the model up (`prewarm`) so the first answer is not slow.
- `ExplainView.swift` – the Explain stage, the review screen, the session summary and the "Your Answer" sheet.
- `LiveSpeechRecorder.swift`, `VoiceEngineService.swift` – microphone, Apple speech recognition and the engineer's voice.
- `DebriefComposer.swift`, `FeedbackPhrasing.swift` – turn results into readable feedback.
- `HintsView.swift`, `ReviewCardView.swift` – hints and revisit cards.

### Testing and measuring
- `Tools/run_engine_tests.sh` and the other `Tools/run_*_tests.sh` – run the engine without the app.
- `Tools/model_experiments/` – run the real on-device model over labelled answers. Modes: `stress` (end to end),
  `phrasecheck` (no model: do the rules fire on the sentences they should and stay silent on the ones they must not),
  `gate` (no model: test candidate rules).
- `Tools/run_benchmark.sh` and `Tools/benchmark_summary.py` – the standing held-out benchmark (below).
- `Tools/topic_report.py` – one row per topic (no model): rule coverage, evidence in the card, card-test result, what to do.
  `Tools/lint_chapter.py` checks a new chapter file before it is added (used for the Class 6 to 8 templates in `docs/templates/`).

## What was measured (honestly)

**Standing benchmark** (`Tools/model_experiments/heldout_set.json`: 185 answers on 44 concepts that no earlier set or
rule used; developer-written, 64 correct, 87 missing one fact, 34 with a misconception):

| Measure | Last commit's data | Now |
| --- | --- | --- |
| Correct answers that pass | 58 / 64 | **60 / 64** (spoken style 17 → 19 of 20) |
| Misconception answers that pass (must be 0) | 0 / 34 | 0 / 34 |
| Answers missing a core fact that pass | 4 / 72 | 4 / 72 |
| Wrong-topic passes (must be 0) | 0 | 0 |

**Card-text test** (each topic's own card text given as the answer; it should pass, and it is also the passage the model
checks against): 879 of 961 topics passed at first; after the card text of 27 topics was extended with the key-point
sentences it was missing, **905 of 961 (94.2%)**, with no new wrong pass in the labelled answers of those topics (11 → 12 of
27 correct ones pass, 0 of 52 others, 0 of 59 wrong-topic answers). Topics whose evidence phrases are all in the card
failed 4.0%; with under 60% in the card, 20.6%. The per-topic table and what to do next are in
`docs/JSON_IMPROVEMENT_REPORT.md`. After the grading changes of 13 and 14 December the same test passes **940 of 961
(97.8%)**, and no card that passed before fails.

Other runs: the hand-written Civics rules lifted passes from 12 to 22 of 67 answers (ch.2) and from 11 to 16 of 16
student-voice answers (ch.1), and the derived rules gained 9 passes and lost none on the 291 answers they touch. A
keyword-only list scored 0 of 24 passes after the guards. The model's wording of borderline answers can change from run
to run and differs between the simulator, an iPad and a Mac.

**Not measured:** accuracy on real students (all test answers were written by the developer), and the iOS 26 version of
the model (all numbers are from the OS 27 model on a Mac).

## Known weaknesses

- About 6 % of answers that leave out a fact of a core key point still pass (4 of 72): the model credits a nearby sentence for
  the missing check. The rules neither cause nor fix this.
- The model sometimes reads a correct negative statement as the misconception it denies ("a machine cannot reduce the
  total work" flagged as "a machine reduces the work").
- Long, multi-part criteria often get "not sure" from the model; 1,697 required checks have no phrase rule yet
  (mostly criteria with few distinctive words, or ideas spread over several sentences).
- Rules can move a keyword-style answer up one non-passing step; none has passed.
- The card text is the model's source of truth, so a check whose idea the card does not state can fail even for a perfect answer: 331 key points (168 core) in 208 topics are still mostly absent from their card.
- 9 topics fail their own card text because the model reads a sentence that contrasts or negates a misconception as the student asserting it.
- Naming a wrong idea no stored mistake covers rests on the model's reading of one textbook sentence. In testing it called one
  true statement false in 197 correct or incomplete answers (a summary of two textbook sentences).

## What it will not do

- It will not pass a list of keywords.
- It will not use outside knowledge, the topic's name, or "what the student probably meant".
- It will not give the top result when the model is unavailable or has not passed the drift check, and a phrase rule
  can never give more than "Likely mastered".
- It never sends audio or answers off the device.

**The flashcard said back.** An answer made of every sentence of the topic's flashcard, word for word, is credited in code without the model (`saysWholeCard`). A card sentence with a "not" added or removed cannot pass (`flippedSentence`). Both are checked in `GradingCoordinator`; anything else is graded as described above.
