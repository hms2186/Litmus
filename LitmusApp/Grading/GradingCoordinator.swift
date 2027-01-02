//
//  GradingCoordinator.swift
//  Architecture v4.0, Phase 3 orchestration: turns one answer (or one follow-up) into a Decision.
//
//  Order: code checks -> topic batch + group A (parallel) -> group B -> second try for omitted IDs
//  -> keyword-stuffing guard -> pass 2 quote check -> RuleEngine. A batch that throws, times out or
//  returns nothing usable is graded by the keyword fallback instead. Every model call is bounded by
//  the per-batch limit and by the total budget for the answer.
//

import Foundation
import NaturalLanguage
import os

nonisolated struct GradingSettings: Sendable, Equatable {
    /// A follow-up grades every idea not yet passed, not only the ideas it was asked about
    var followUpRegradesAllOpen = true
    // Measured about 5 s end to end on an M-series Mac; an iPad is slower, and a budget spent early leaves checks
    // "uncertain", which sends a correct explanation to the review screen. So the limits are generous.
    var perBatchSeconds = 15.0
    var totalSeconds = 30.0
    /// Pass 2 on the deciding checks of a would-be Mastered answer (M0 decision D5). Misconception
    /// yeses are always checked (D4).
    var quoteCheckMastery = true
    /// M0 decision D6: re-measure on the iPad set.
    var minimumQuoteWords = 4
    /// Sentences before and after a mastery quote that are read with it when confirming it. Misconception
    /// quotes are always read on their own.
    var confirmContextSentences = 1
    /// Ask a blocking model "no" again, alone and in lenient wording, when that is all that stands between the
    /// answer and mastery (Milestone 6). The flipped yes must still survive a genuine quote and its confirmation.
    var recheckNoResults = true
    /// Ask again about a core check whose textbook phrases are all in the answer, reading just the sentences that hold them.
    var textbookSecondLook = true
    /// Ask again about a two-part core check the model left "uncertain", reading one sentence for each part together.
    var partsSecondLook = true
    /// A point the model said yes to and then turned down on its own quote is read three more ways; it counts only if all agree.
    var threeWaySecondReading = true
    /// In a long answer, the last points between it and a pass are asked about on the nearest 24 words alone. 3 of 14 points said but
    /// missed in running speech were found; none of 170 points that incomplete and wrong answers left open.
    var nearestStretch = true
    /// PARAKH rubric: textbook evidence in the student's own words may overrule a model "no" (see RubricMatrix).
    var rubricEvidence = true
    /// Experimental, off: lets a statement close in meaning to a criterion (NLEmbedding) support a model "no". On the labelled answers its distances did not separate right from wrong statements (see docs/MODEL_REPORT.md).
    var semanticSupport = false
    /// Lets one statement that contains every anchor group of a compiled `acceptedPhrasings` rule support a model "no" on
    /// that opted-in check (capped at Likely mastered). On: measured in docs/MODEL_REPORT.md section 8d; only concepts whose
    /// compiled checks carry `acceptedPhrasings` (two so far) are affected.
    var phrasingSupport = true
    /// Rules marked `generated` (derived from the chapter's own text by Tools/derive_phrasings.py, not hand written) take part in
    /// `phrasingSupport`. Off: only the hand-written rules lift a check. Measured in docs/MODEL_REPORT.md section 8z.
    var generatedPhrasing = true
    /// A model "no" on a key point whose criterion clearly overlaps the answer is asked again about only the best-matching sentence(s). A
    /// yes counts only with a genuine quote that is confirmed in context. Off by default: measured on 2026-11-20 it re-asked 22 of 100 dev
    /// answers and flipped one row (see docs/MODEL_REPORT.md 8j).
    var focusedRecheck = false
    /// A key-point yes whose genuine quote (a statement with a verb) holds every textbook phrase of the
    /// check (no negation within three words before a phrase), stays a yes when the model, reading that quote on its own, then declines it. It is kept as an unproven yes, which
    /// the Rule Engine caps at Likely mastered, exactly like a yes whose proof timed out. Misconceptions are not touched.
    /// Measured 2026-12-18 (docs/MODEL_REPORT.md section 8zl): held-out benchmark gained 3 correct passes, lost 0, no new wrong pass.
    var keepYesOnTextbookPhrasesInQuote = true
    /// An answer that is the whole study text, word for word, counts as saying every core point.
    var copiedCardCounts = true
    /// Name a wrong idea that no listed misconception covers: for an answer that did not pass, each sentence is checked
    /// against the study text and one the model calls false three ways is shown on the review screen. Display only: no
    /// check, result or score changes. Measured in docs/MODEL_REPORT.md section 8zo.
    var nameUnlistedWrongIdeas = true
    var disputeSeconds = 10.0
    /// Experiment (off): screening answered as 0, 1 or 2 per criterion (see `ModelGrader.scored`). Measured in docs/MODEL_REPORT.md 8k.
    var scoredScreening = false
    var scoredPartialCounts = true
    /// With scored screening: a "partly stated" yes does not count when its quote is also the evidence for another key point.
    var scoredSharedQuoteGuard = true
    /// A turned-down quote that fits its own point best is asked about once more under a telling name (`confirm`).
    var askAgainByName = true
    var focusedMinimumOverlap = 0.35
    var maxFocusedRechecks = 4
    /// Every model yes on a key point or cause link must be backed by a verbatim quote of the student's words that is confirmed in
    /// context, not only the ones that decide mastery; otherwise it stays uncertain and is not shown as "right". Rollback: false.
    var proveDisplayedGreen = true
    /// A rejected quote (changed, merged or a bare list of terms) is asked for once more by naming the piece of the answer. Rollback: false.
    var segmentQuoteRetry = true
    /// Experiment (off): a misconception flag whose quote is word for word the quote that proves a key point it is bound to
    /// is held as uncertain instead of accusing the student (the same sentence cannot state both the right and the wrong idea).
    var holdMisconceptionOnSharedQuote = false
    /// Also confirm a misconception when the side question, asked again with the statements swapped, picks the wrong idea
    /// (asked only when the first answer chose neither statement). On since 3 Dec 2026, see docs/MODEL_REPORT.md.
    var confirmMisconceptionBothOrders = true
    static let maxRechecks = 3
    static let maxRereads = 5
    var clarificationRounds = 1
    /// Set when the drift check fails after an OS update: the best outcome is Likely mastered.
    var provisionalOnly = false
}

nonisolated struct GradingLog: Sendable, Equatable {
    var modelCalls = 0
    /// "a[0]: timeout", "topic[0]: guardrail", "b[1]: skipped, time budget spent"
    var failedBatches: [String] = []
    /// Checks graded by the keyword fallback.
    var fallbackChecks: [String] = []
    var retried: [String] = []
    var stillOmitted: [String] = []
    var proofRequested: [String] = []
    /// "chk_x: invented"
    var proofRejected: [String] = []
    /// The quote check could not run for these (time budget spent, a guardrail refusal or an error).
    var proofNotChecked: [String] = []
    /// Misconceptions whose quote was genuine but, read on its own, did not state the wrong idea.
    var misconceptionNotConfirmed: [String] = []
    /// Mastery checks whose quote was genuine but, read on its own, did not state the check (found by the
    /// Milestone 6 dry run: a real sentence about per capita income was accepted as proof of a World Bank check).
    var quoteNotConfirmed: [String] = []
    var keptOnTextbookPhrases: [String] = []
    /// Sentences shown as going against the textbook, each with the textbook's sentence.
    var disputed: [String] = []
    var heldAsDenied: [String] = []
    /// Those points read three more ways, and the ones every reading accepted.
    var reread: [String] = []
    var rereadAccepted: [String] = []
    /// Core points accepted on the nearest stretch of a long answer (`readNearestStretch`)
    var stretchAccepted: [String] = []
    /// Points where a word rule fitted and the model was asked before it could tick them.
    var ruleAsked: [String] = []
    /// Blocking model "no" results asked again, and the ones that became yes after surviving the quote checks.
    var rechecked: [String] = []
    /// Core checks asked again on the sentences holding their textbook phrases, and the ones that became yes.
    var textbookAsked: [String] = []
    var textbookFlipped: [String] = []
    /// Two-part core checks asked again on one sentence for each part (those that became yes are in `textbookFlipped`).
    var partsAsked: [String] = []
    /// Core checks refused outright although the answer named two of their examples: left open for a follow-up instead.
    var examplesOpened: [String] = []
    /// Items of a "name any two" point ticked in code once the model had accepted another item of the list.
    var itemsConfirmed: [String] = []
    var recheckFlipped: [String] = []
    /// Where each re-check of a model \"no\" stopped (\"ask: no\", \"prove: ...\", \"confirm: no\") or that it flipped.
    var recheckStages: [String] = []
    /// Flagged misconceptions ruled out because the student's own words explicitly reject or correct them.
    var misconceptionRuledOut: [String] = []
    /// Flagged misconceptions whose quote was the card's wording; the student's own matching sentence was confirmed instead.
    var misconceptionRestated: [String] = []
    var heldAsUnfinished: [String] = []
    /// Checks a model "no" or "uncertain" on which the student's own words showed the textbook evidence (RubricMatrix).
    var rubricSupported: [String] = []
    /// Checks lifted from a model "no" because a statement of the answer was close in meaning to the criterion (NLEmbedding).
    var semanticSupported: [String] = []
    /// Checks lifted from a model "no" because one statement matched an accepted phrasing of the check.
    var phrasingSupported: [String] = []
    var focusedRechecked: [String] = []
    var focusedFlipped: [String] = []
    var quoteRetried: [String] = []
    var quoteRecovered: [String] = []
    var misconceptionHeldOnSharedQuote: [String] = []
    /// Key points whose "quote" was the criterion; the student's own nearest words were confirmed instead.
    var masteryRestated: [String] = []
    /// Key points whose quote the confirming question refused although the answer says them almost in the check's own words.
    var keptInItsWords: [String] = []
    /// Why a failing answer was not given a recheck (empty when one was run or nothing was failing).
    var recheckSkipped: String = ""
    /// Key-point checks the model said yes to on an answer that was only a list of terms; the guard turned them into no.
    var termListOverruled: [String] = []
    /// Model yeses turned to uncertain because the answer has none of the check's figures or own words.
    var unbacked: [String] = []
    var keywordStuffing = false
    /// The answer was the whole flashcard, word for word, and was credited without the model.
    var wholeCard = false
    /// Partial yeses dropped because their quote also backs another key point (`scoredSharedQuoteGuard`).
    var partialSharedQuote: [String] = []
    var seconds = 0.0
}

nonisolated struct GradingOutcome: Sendable {
    /// Answer 1, then one entry per follow-up.
    let answers: [String]
    let results: ResultSet
    let context: AttemptContext
    let decision: Decision
    let events: [RuleEngine.MergeEvent]
    let log: GradingLog
}

nonisolated enum GradingResult: Sendable {
    case graded(GradingOutcome)
    /// The guardrails refused the student's words: not graded and not stored (v4.0 change 9).
    case blocked
}

nonisolated struct GradingCoordinator: Sendable {
    let transport: any ModelTransport
    var settings: GradingSettings
    /// The chapter file of the concept being graded, set by `grade`, `gradeFollowUp` and `regrade` for the grader prompts.
    private var context: GradingContext? = nil

    private static let signposter = OSSignposter(subsystem: "Litmus", category: "Grading")

    init(transport: any ModelTransport, settings: GradingSettings = GradingSettings()) {
        self.transport = transport
        self.settings = settings
    }

    // MARK: - First answer

    func grade(answer: String, concept: CompiledConcept, chapter: CompiledChapter, spoken: Bool = false) async -> GradingResult {
        var scoped = self
        scoped.context = GradingContext(concept: concept, chapter: chapter)
        scoped.context?.spoken = spoken
        return await scoped.gradeScoped(answer: answer, concept: concept, chapter: chapter)
    }

    private func gradeScoped(answer: String, concept: CompiledConcept, chapter: CompiledChapter) async -> GradingResult {
        let start = ContinuousClock.now
        let deadline = start.advanced(by: .seconds(settings.totalSeconds))
        let catalog = Self.catalog(concept)
        var log = GradingLog()
        var results = CodeGrader.articulation(chapter.articulationChecks, transcript: answer, vocabulary: chapter.chapterVocabulary)
        let overlap = CodeGrader.keywordOverlap(answer, concept: concept, vocabulary: chapter.chapterVocabulary)

        // The whole flashcard said back word for word is every idea the card teaches: no model is needed, or asked
        let card = OwnWords.flashcardBullets(concept.conceptId)
        if Self.saysWholeCard(answer, bullets: card) {
            creditCard(&results, concept: concept, bullets: card)
            let context = AttemptContext(clarificationRoundsLeft: settings.clarificationRounds, keywordOverlap: overlap,
                                         provisionalOnly: settings.provisionalOnly)
            let decision = RuleEngine.decide(concept, results: results, context: context, articulationChecks: chapter.articulationChecks)
            log.wholeCard = true
            log.seconds = Self.seconds(since: start)
            return .graded(GradingOutcome(answers: [answer], results: results, context: context, decision: decision, events: [], log: log))
        }

        let groupA = jobs(concept.batches.topic, style: .topic, label: "topic", catalog: catalog)
            + jobs(concept.batches.a, style: .screening, label: "a", catalog: catalog)
        let groupB = jobs(concept.batches.b, style: .screening, label: "b", catalog: catalog)

        if transport.isReady {
            let interval = Self.signposter.beginInterval("pass1")
            let first = await run(groupA, answers: [answer], deadline: deadline)
            let second = await run(groupB, answers: [answer], deadline: deadline)
            Self.signposter.endInterval("pass1", interval)
            let attempted = first.attempted + second.attempted
            if attempted > 0 && first.guardrails + second.guardrails == attempted {
                return .blocked
            }
            for batch in [first, second] { absorb(batch, into: &results, log: &log) }
            await secondTry(&results, catalog: catalog, answers: [answer], deadline: deadline, log: &log)
        } else {
            let all = (groupA + groupB).flatMap(\.checks)
            results.merge(LexicalGrader.grade(all, transcript: answer)) { _, new in new }
            log.fallbackChecks += all.map(\.id)
            log.failedBatches.append("all: model unavailable")
        }

        guardAgainstKeywordStuffing(&results, concept: concept, transcript: answer, log: &log)
        let context = AttemptContext(clarificationRoundsLeft: settings.clarificationRounds, keywordOverlap: overlap,
                                     provisionalOnly: settings.provisionalOnly)
        await recheckBlockingNos(&results, concept: concept, chapter: chapter, catalog: catalog, context: context,
                                 transcript: answer, deadline: deadline, log: &log)
        await recheckFocused(&results, concept: concept, catalog: catalog, transcript: answer, deadline: deadline, log: &log)
        await proveDecisiveYeses(&results, concept: concept, chapter: chapter, catalog: catalog, context: context,
                                 transcript: answer, deadline: deadline, log: &log, proveShown: true)
        dropReusedQuotes(&results, concept: concept, log: &log)
        await lookAtTextbookSentences(&results, concept: concept, catalog: catalog, transcript: answer, deadline: deadline, log: &log)

        if settings.scoredSharedQuoteGuard {
            log.partialSharedQuote = Self.dropPartialsOnSharedQuote(&results, concept: concept)
        }

        if settings.rubricEvidence {
            log.rubricSupported = RubricMatrix.supportWithEvidence(&results, concept: concept, catalog: catalog, transcript: answer,
                                                                   keywordStuffing: log.keywordStuffing)
        }
        if settings.semanticSupport {
            log.semanticSupported = RubricMatrix.supportWithMeaning(&results, concept: concept, catalog: catalog, transcript: answer,
                                                                    keywordStuffing: log.keywordStuffing)
        }
        if settings.phrasingSupport {
            let agreed = await ruleMatchesTheModelAgrees(results, concept: concept, catalog: catalog, transcript: answer, deadline: deadline, log: &log)
            log.phrasingSupported = RubricMatrix.supportWithPhrasing(&results, concept: concept, catalog: catalog, transcript: answer,
                                                                     keywordStuffing: log.keywordStuffing,
                                                                     includeGenerated: settings.generatedPhrasing, modelAgrees: agreed)
        }
        dropUnbackedYeses(&results, concept: concept, transcript: answer, log: &log)
        log.itemsConfirmed = RubricMatrix.confirmNamedItems(&results, concept: concept, transcript: answer)
        await rereadTurnedDownQuotes(&results, concept: concept, chapter: chapter, catalog: catalog, context: context,
                                     transcript: answer, deadline: deadline, log: &log)
        await readNearestStretch(&results, concept: concept, chapter: chapter, catalog: catalog, context: context,
                                 transcript: answer, deadline: deadline, log: &log)
        openNamedExamples(&results, concept: concept, context: context, transcript: answer, log: &log)
        holdUnfinishedAnswer(&results, concept: concept, transcript: answer, log: &log)
        var decision = RuleEngine.decide(concept, results: results, context: context, articulationChecks: chapter.articulationChecks)
        if decision.outcome == .mastered || decision.outcome == .likelyMastered,
           await holdDeniedFact(&results, concept: concept, transcript: answer, deadline: deadline, log: &log) {
            decision = RuleEngine.decide(concept, results: results, context: context, articulationChecks: chapter.articulationChecks)
        }
        decision.report.disputed = await disputedSentences(in: answer, decision: decision, concept: concept, chapter: chapter,
                                                           results: results, deadline: deadline, log: &log)
        log.seconds = Self.seconds(since: start)
        return .graded(GradingOutcome(answers: [answer], results: results, context: context, decision: decision, events: [], log: log))
    }

    /// An answer about to pass may still deny one of its facts ("Protecting the oceans is not everyone's shared
    /// responsibility"): the model reads past the "not". Each denying sentence is checked against the textbook, and the
    /// core idea it is about is then left open, so the learner is asked for it.
    private func holdDeniedFact(_ results: inout ResultSet, concept: CompiledConcept, transcript: String,
                                deadline: ContinuousClock.Instant, log: inout GradingLog) async -> Bool {
        // A card sentence said with a "not" put in or taken out is the opposite of what was taught: no model is asked
        if let flipped = Self.flippedSentence(of: transcript, bullets: OwnWords.flashcardBullets(concept.conceptId)),
           Self.leaveOpen(flipped, in: &results, concept: concept, log: &log) {
            return true
        }
        guard transport.isReady else { return false }
        let denying = CodeGrader.sentencesToCheck(transcript, cardText: concept.cardText)
            .filter { !CodeGrader.deniedWords($0).isEmpty && !Self.isFromBook($0, passage: OwnWords.flashcard(concept.conceptId)) }
        let grader = ModelGrader(transport: transport, context: self.context)
        let book = CodeGrader.textbookSentences(concept.cardText)
        for sentence in denying.prefix(3) {
            let remaining = Self.seconds(until: deadline)
            guard remaining > 0 else { break }
            log.modelCalls += 1
            guard (try? await Self.withTimeout(remaining, {
                try await grader.denies(sentence, book: book, passage: concept.cardText)
            })) == true else { continue }
            if Self.leaveOpen(sentence, in: &results, concept: concept, log: &log) { return true }
        }
        return false
    }

    /// Leaves open the passed core idea the sentence is about, so the learner is asked for it.
    private static func leaveOpen(_ sentence: String, in results: inout ResultSet, concept: CompiledConcept, log: inout GradingLog) -> Bool {
        let said = CodeGrader.contentStems(sentence)
        let checks = concept.keyPoints.filter { $0.role == .core }.flatMap(\.checks)
            .filter { $0.isRequired && results[$0.id]?.state == .yes }   // an optional one left open changes nothing
        guard let nearest = checks.max(by: {
            said.intersection(CodeGrader.contentStems($0.criterion)).count < said.intersection(CodeGrader.contentStems($1.criterion)).count
        }) else { return false }
        results[nearest.id]?.state = .uncertain
        log.heldAsDenied.append(nearest.id)
        return true
    }

    /// The first sentence of the answer that is a card sentence with only its "not"s changed.
    static func flippedSentence(of answer: String, bullets: [String]) -> String? {
        let tokenizer = NLTokenizer(unit: .sentence)
        func sentences(_ text: String) -> [String] {
            tokenizer.string = text
            return tokenizer.tokens(for: text.startIndex..<text.endIndex).map { String(text[$0]) }
        }
        func split(_ sentence: String) -> (rest: String, nots: Int) {
            let words = ModelGrader.normalise(sentence.lowercased().replacingOccurrences(of: "cannot", with: "can not")
                .replacingOccurrences(of: "n’t", with: " not").replacingOccurrences(of: "n't", with: " not")).split(separator: " ")
            let kept = words.filter { $0 != "not" && $0 != "never" }
            return (kept.joined(separator: " "), words.count - kept.count)
        }
        var card: [String: Set<Int>] = [:]
        for sentence in bullets.flatMap(sentences) {
            let parts = split(sentence)
            card[parts.rest, default: []].insert(parts.nots)
        }
        return sentences(answer).first { sentence in
            let parts = split(sentence)
            return !parts.rest.isEmpty && card[parts.rest].map { !$0.contains(parts.nots) } == true
        }
    }

    /// An answer that stops mid-sentence ("... and form salt and") has not said what was coming, and the model fills it
    /// in from what it knows. A core idea credited from that last sentence is left open, so the learner is asked for it.
    private func holdUnfinishedAnswer(_ results: inout ResultSet, concept: CompiledConcept, transcript: String, log: inout GradingLog) {
        guard let unfinished = Self.unfinishedSentence(in: transcript) else { return }
        let tail = LexicalGrader.tokenize(unfinished).joined(separator: " ")
        for check in concept.keyPoints.filter({ $0.role == .core }).flatMap(\.checks) {
            guard let result = results[check.id], result.state == .yes, result.source != .code else { continue }
            // Credit quoted from an earlier, finished sentence stays
            let quote = LexicalGrader.tokenize(result.quote ?? "").joined(separator: " ")
            let earlier = LexicalGrader.tokenize(String(transcript.dropLast(unfinished.count))).joined(separator: " ")
            if !quote.isEmpty && earlier.contains(quote) && !tail.contains(quote) { continue }
            results[check.id] = CheckResult(state: .uncertain, source: result.source, quote: result.quote)
            log.heldAsUnfinished.append(check.id)
        }
    }

    /// The last sentence, when it ends on a word no English sentence ends on.
    static func unfinishedSentence(in transcript: String) -> String? {
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".!?,;:…-–—")))
        guard let last = text.split(whereSeparator: \.isWhitespace).last.map(String.init),
              ["and", "or", "but", "because", "the", "an"].contains(last.lowercased()) || last == "a" else { return nil }
        let start = text.lastIndex(where: { ".!?".contains($0) }).map { text.index(after: $0) } ?? text.startIndex
        return String(transcript[start...])
    }

    // MARK: - Follow-up

    /// Grades the answer to a clarification question, or a retry after Needs correction, and merges it
    /// into the earlier results. Resolve checks are graded on Answer 2 alone; corrections and
    /// contradictions compare the answers. A retry after Needs correction aims at the keyPoints linked
    /// to the stated misconceptions and does not use up a clarification round.
    func gradeFollowUp(answer: String, previous: GradingOutcome, concept: CompiledConcept, chapter: CompiledChapter, spoken: Bool = false) async -> GradingResult {
        var scoped = self
        scoped.context = GradingContext(concept: concept, chapter: chapter)
        scoped.context?.spoken = spoken
        return await scoped.gradeFollowUpScoped(answer: answer, previous: previous, concept: concept, chapter: chapter)
    }

    private func gradeFollowUpScoped(answer: String, previous: GradingOutcome, concept: CompiledConcept, chapter: CompiledChapter) async -> GradingResult {
        let target: String
        var startingContext = previous.context
        switch previous.decision.outcome {
        case .needsClarification(let targetCheckId):
            target = targetCheckId
        case .needsCorrection:
            target = ""
            startingContext.clarificationRoundsLeft += 1  // merge takes one off; a correction retry is not a clarification
        default:
            return .graded(previous)
        }
        let correctingKeyPoints = Set(RuleEngine.statedMisconceptions(concept, results: previous.results).flatMap(\.keyPointIds))
        let start = ContinuousClock.now
        let deadline = start.advanced(by: .seconds(settings.totalSeconds))
        let catalog = Self.catalog(concept)
        let answers = previous.answers + [answer]
        let prior = previous.results
        var log = GradingLog()

        // A reply to a question leans on it: "its moist skin" says nothing until it is known what was asked. The model first
        // says whether the reply answers at all: "that one" or "it is in our textbook" leaves everything as it was (an answer
        // that already came close used to be passed on such a reply). The graders read the question with a reply that does.
        var question: String?
        var ownReading: CheckResult?  // the asked point, if the reply meets it graded like a first answer
        if case .needsClarification = previous.decision.outcome, transport.isReady, let asked = previous.decision.report.followUp,
           answer.split(whereSeparator: \.isWhitespace).count <= Self.shortReplyWords {
            var verdict = await isAnswer(answer, question: asked, deadline: deadline)
            // A full reply that meets the asked point by itself is an answer, whatever the first look said
            if verdict == false, Self.newWords(answer, question: asked).count >= Self.fullReplyWords {
                ownReading = await reading(of: answer, meeting: target, concept: concept, chapter: chapter, deadline: deadline, log: &log)
                if ownReading != nil { verdict = true }
            }
            switch verdict {
            case false?:
                let unchanged = RuleEngine.merge(prior, context: startingContext,
                                                 followUp: RuleEngine.FollowUpGrading(resolved: [:], fixes: [:], contradictions: [:]), concept: concept)
                let decision = RuleEngine.decide(concept, results: unchanged.results, context: unchanged.context,
                                                 articulationChecks: chapter.articulationChecks)
                log.modelCalls += 1
                log.seconds = Self.seconds(since: start)
                return .graded(GradingOutcome(answers: answers, results: unchanged.results, context: unchanged.context, decision: decision,
                                              events: previous.events + unchanged.events, log: log))
            case true?:
                if Self.addsToQuestion(answer, question: asked) { question = asked }
            case nil:
                break  // no verdict: the reply is graded alone, as it is
            }
        }
        let read = question.map { "The question was: \($0) My answer: \(answer)" } ?? answer
        let combined = (previous.answers + [read]).joined(separator: "\n")

        let targeted = target == concept.relevanceCheck.id
            ? concept.keyPoints
            : concept.keyPoints.filter { keyPoint in
                keyPoint.checks.contains { $0.id == target } || correctingKeyPoints.contains(keyPoint.id)
                    || previous.decision.keyPointOutcomes[keyPoint.id] == .clarify
            }
        let targetedChecks = targeted.flatMap(\.checks)
        // The new answer may also cover an idea the question did not ask about, including one the first answer missed
        // outright, so every idea that has not passed is graded again
        let reopened = concept.keyPoints.filter { keyPoint in
            targeted.contains { $0.id == keyPoint.id }
                || (settings.followUpRegradesAllOpen && previous.decision.keyPointOutcomes[keyPoint.id] != .pass)
        }
        let reopenedIds = Set(reopened.flatMap(\.checks).map(\.id))
        let isOpen: (String) -> Bool = { prior[$0]?.state != .yes }

        var resolveIds = reopened.flatMap(\.checks).map(\.id).filter(isOpen)
        resolveIds += concept.causeLinks.filter { isOpen($0.id) && !reopenedIds.isDisjoint(with: $0.linksChecks) }.map(\.id)
        resolveIds += concept.misconceptions.map(\.checkId)
        if target == concept.relevanceCheck.id { resolveIds.append(concept.relevanceCheck.id) }
        let resolveChecks = resolveIds.compactMap { catalog[$0] }
        let topicStyle = resolveChecks.filter { $0.kind == .relevance || $0.kind == .misconception }
        let screeningStyle = resolveChecks.filter { $0.kind == .keyPoint || $0.kind == .causeLink }

        var comparisonChecks = concept.misconceptions
            .filter { prior[$0.checkId]?.state == .yes && prior[$0.checkId]?.corrected != true }
            .map { GradableCheck(id: $0.fixCheckId, criterion: $0.fixCheckCriterion, kind: .misconceptionFix, lexical: .never, evidence: []) }
        comparisonChecks += targetedChecks.filter { prior[$0.id]?.state == .yes }.map {
            GradableCheck(id: "ctr_" + $0.id, criterion: "Answer 2 contradicts this earlier point: \($0.criterion)",
                          kind: .contradiction, lexical: .never, evidence: [])
        }

        var resolved: ResultSet = [:]
        var fixes: [String: CheckState] = [:]
        var contradictions: [String: CheckState] = [:]
        if transport.isReady {
            // A wrong idea and relevance are judged on the student's words alone
            let topicRun = await run(chunked(topicStyle, style: .topic, label: "topic"), answers: [answer], deadline: deadline)
            let resolveRun = await run(chunked(screeningStyle, style: .screening, label: "resolve"), answers: [read], deadline: deadline)
            let compareRun = await run(chunked(comparisonChecks, style: .comparison, label: "compare"), answers: answers,
                                       deadline: deadline, fallback: false)
            let attempted = topicRun.attempted + resolveRun.attempted + compareRun.attempted
            if attempted > 0 && topicRun.guardrails + resolveRun.guardrails + compareRun.guardrails == attempted {
                return .blocked
            }
            absorb(topicRun, into: &resolved, log: &log)
            absorb(resolveRun, into: &resolved, log: &log)
            await secondTry(&resolved, catalog: catalog, answers: [read], deadline: deadline, log: &log)
            log.modelCalls += compareRun.calls
            log.failedBatches += compareRun.failures
            for (id, result) in compareRun.results where result.source == .model {
                if id.hasPrefix("ctr_") { contradictions[id] = result.state } else { fixes[id] = result.state }
            }
            await confirmCorrections(&fixes, concept: concept, answer: read, deadline: deadline, log: &log)
        } else {
            resolved = LexicalGrader.grade(resolveChecks, transcript: answer)
            log.fallbackChecks += resolveChecks.map(\.id)
            log.failedBatches.append("all: model unavailable")
        }

        let grading = RuleEngine.FollowUpGrading(resolved: resolved, fixes: fixes, contradictions: contradictions)
        var (results, context, events) = RuleEngine.merge(prior, context: startingContext, followUp: grading, concept: concept)
        results.merge(CodeGrader.articulation(chapter.articulationChecks, transcript: combined, vocabulary: chapter.chapterVocabulary)) { _, new in new }
        context.keywordOverlap = max(context.keywordOverlap, CodeGrader.keywordOverlap(combined, concept: concept, vocabulary: chapter.chapterVocabulary))
        guardAgainstKeywordStuffing(&results, concept: concept, transcript: answer, log: &log)
        await recheckBlockingNos(&results, concept: concept, chapter: chapter, catalog: catalog, context: context,
                                 transcript: combined, deadline: deadline, log: &log)
        await proveDecisiveYeses(&results, concept: concept, chapter: chapter, catalog: catalog, context: context,
                                 transcript: combined, deadline: deadline, log: &log, proveShown: true)
        dropReusedQuotes(&results, concept: concept, log: &log)
        await lookAtTextbookSentences(&results, concept: concept, catalog: catalog, transcript: combined, deadline: deadline, log: &log)

        dropUnbackedYeses(&results, concept: concept, transcript: combined, log: &log)
        await rereadTurnedDownQuotes(&results, concept: concept, chapter: chapter, catalog: catalog, context: context,
                                     transcript: combined, deadline: deadline, log: &log)
        if let question {
            dropQuestionQuotes(&results, question: question, said: answers, log: &log)
            // With the question in front, the model can turn down a reply it accepts on its own
            if results[target] != nil, results[target]?.state != .yes {
                if ownReading == nil {
                    ownReading = await reading(of: answer, meeting: target, concept: concept, chapter: chapter, deadline: deadline, log: &log)
                }
                if let ownReading { results[target] = ownReading }
            }
        }
        var decision = RuleEngine.decide(concept, results: results, context: context, articulationChecks: chapter.articulationChecks)
        if decision.outcome == .mastered || decision.outcome == .likelyMastered,
           await holdDeniedFact(&results, concept: concept, transcript: answer, deadline: deadline, log: &log) {
            decision = RuleEngine.decide(concept, results: results, context: context, articulationChecks: chapter.articulationChecks)
        }
        decision.report.disputed = await disputedSentences(in: answer, decision: decision, concept: concept, chapter: chapter,
                                                           results: results, deadline: deadline, log: &log)
        log.seconds = Self.seconds(since: start)
        return .graded(GradingOutcome(answers: answers, results: results, context: context, decision: decision,
                                      events: previous.events + events, log: log))
    }

    /// The comparison reads both answers, and has counted the first answer's right facts, or the wrong idea typed again, as
    /// the correction. A wrong idea is corrected only when the new answer states the right one by itself.
    private func confirmCorrections(_ fixes: inout [String: CheckState], concept: CompiledConcept, answer: String,
                                    deadline: ContinuousClock.Instant, log: inout GradingLog) async {
        let claimed = concept.misconceptions.filter { fixes[$0.fixCheckId] == .yes }
        guard !claimed.isEmpty else { return }
        let alone = claimed.map { GradableCheck(id: $0.fixCheckId, criterion: $0.fix, kind: .keyPoint, lexical: .never, evidence: []) }
        let confirmation = await run(chunked(alone, style: .screening, label: "fix"), answers: [answer], deadline: deadline, fallback: false)
        log.modelCalls += confirmation.calls
        log.failedBatches += confirmation.failures
        for misconception in claimed where confirmation.results[misconception.fixCheckId]?.state != .yes {
            fixes[misconception.fixCheckId] = confirmation.results[misconception.fixCheckId]?.state ?? .uncertain
        }
    }

    /// The result for one check when the reply, graded like a first answer, meets it; nil otherwise.
    private func reading(of answer: String, meeting target: String, concept: CompiledConcept, chapter: CompiledChapter,
                         deadline: ContinuousClock.Instant, log: inout GradingLog) async -> CheckResult? {
        var rest = self
        rest.settings.totalSeconds = .init(max(1, Self.seconds(until: deadline)))  // within the reply's own time limit
        rest.settings.nameUnlistedWrongIdeas = false  // the reply's own report does that
        guard case .graded(let alone) = await rest.grade(answer: answer, concept: concept.only(target), chapter: chapter,
                                                         spoken: context?.spoken ?? false),
              let result = alone.results[target] else { return nil }
        log.modelCalls += alone.log.modelCalls
        log.failedBatches += alone.log.failedBatches
        return result.state == .yes ? result : nil
    }

    /// A reply with this many words the question did not have says something.
    static let fullReplyWords = 5

    /// Longer replies restate the topic themselves and are graded alone. Given the question, they did a little worse.
    static let shortReplyWords = 25

    static let replyInstructions = """
    A teacher asked a question and a student replied. Decide whether the reply gives an actual answer: it names or states something that answers the question, right or wrong.
    Replies such as "I don't know", "yes", "that one", or words that could be said about any question are not an answer.
    Reply YES or NO only.
    """

    /// Whether the reply answers the question at all; nil when the model gives no verdict in time.
    private func isAnswer(_ reply: String, question: String, deadline: ContinuousClock.Instant) async -> Bool? {
        let transport = transport
        guard let said = try? await Self.withTimeout(max(1, Self.seconds(until: deadline)), {
            try await transport.respond(instructions: Self.replyInstructions, prompt: "QUESTION: \(question)\nREPLY: \(reply)", maximumTokens: 4)
        }) else { return nil }
        switch said.uppercased().split(whereSeparator: { !$0.isLetter }).first {
        case "YES": return true
        case "NO": return false
        default: return nil
        }
    }

    /// Words that answer nothing on their own.
    private static let emptyReplies: Set<String> = ["yes", "don", "know", "sure", "idea", "dont", "remem", "think", "maybe", "forgo", "one",
                                                    "thing", "same", "sorry", "answe", "reaso", "got", "sir", "mam"]

    /// The reply brings a word the question did not have: "I don't know", "yes" and the question said back do not.
    static func addsToQuestion(_ reply: String, question: String) -> Bool { !newWords(reply, question: question).isEmpty }

    static func newWords(_ reply: String, question: String) -> Set<String> {
        CodeGrader.contentStems(reply).subtracting(CodeGrader.contentStems(question)).subtracting(emptyReplies)
    }

    /// The question's own words prove nothing: a yes resting on a quote found only in the question is taken back.
    private func dropQuestionQuotes(_ results: inout ResultSet, question: String, said: [String], log: inout GradingLog) {
        let asked = " " + ModelGrader.normalise(question) + " "
        let own = " " + ModelGrader.normalise(said.joined(separator: " ")) + " "
        for (id, result) in results where result.state == .yes {
            guard let quote = result.quote else { continue }
            let words = " " + ModelGrader.normalise(quote) + " "
            if words.count > 2, asked.contains(words), !own.contains(words) {
                results[id]?.state = .uncertain
                log.proofRejected.append("\(id): fromQuestion")
            }
        }
    }

    // MARK: - Background re-grade (provisional records)

    /// Re-grades a saved Likely mastered attempt once the model can confirm it (v3.2). Only checks that
    /// are uncertain or came from the keyword fallback go back to the model, on all the saved answers
    /// together; a check the model already graded keeps its result. A model result replaces a keyword
    /// result, because the fallback only ever stood in for the model. If the model fails, the earlier
    /// result stays. No clarification is asked: the student is not there.
    func regrade(transcripts: [String], previous: ResultSet, concept: CompiledConcept, chapter: CompiledChapter) async -> GradingResult {
        var scoped = self
        scoped.context = GradingContext(concept: concept, chapter: chapter)
        return await scoped.regradeScoped(transcripts: transcripts, previous: previous, concept: concept, chapter: chapter)
    }

    private func regradeScoped(transcripts: [String], previous: ResultSet, concept: CompiledConcept, chapter: CompiledChapter) async -> GradingResult {
        let start = ContinuousClock.now
        let deadline = start.advanced(by: .seconds(settings.totalSeconds))
        let catalog = Self.catalog(concept)
        let combined = transcripts.joined(separator: "\n")
        var log = GradingLog()
        var results = previous

        let open = catalog.keys.sorted().compactMap { id -> GradableCheck? in
            guard let check = catalog[id] else { return nil }
            let result = previous[id]
            return result == nil || result?.source == .lexical || result?.source == .omitted || result?.state == .uncertain ? check : nil
        }
        if transport.isReady && !open.isEmpty {
            let jobs = chunked(open.filter { $0.kind == .relevance || $0.kind == .misconception }, style: .topic, label: "regrade-topic")
                + chunked(open.filter { $0.kind == .keyPoint || $0.kind == .causeLink }, style: .screening, label: "regrade")
            let regraded = await run(jobs, answers: [combined], deadline: deadline, fallback: false)
            if regraded.attempted > 0 && regraded.guardrails == regraded.attempted {
                return .blocked
            }
            log.modelCalls += regraded.calls
            log.failedBatches += regraded.failures
            for (id, result) in regraded.results where result.source == .model {
                var updated = result
                updated.round = previous[id]?.round ?? 0
                updated.history = (previous[id]?.history ?? []) + [CheckHistoryEntry(round: updated.round, state: result.state,
                                                                                     source: result.source, event: .newEvidence)]
                results[id] = updated
            }
            for (id, result) in regraded.results where result.source == .omitted && previous[id]?.source == .lexical {
                results[id] = result  // the model now ran but left it out: the second try below asks again
            }
            await secondTry(&results, catalog: catalog, answers: [combined], deadline: deadline, log: &log)
        }

        results.merge(CodeGrader.articulation(chapter.articulationChecks, transcript: combined, vocabulary: chapter.chapterVocabulary)) { _, new in new }
        guardAgainstKeywordStuffing(&results, concept: concept, transcript: combined, log: &log)
        let context = AttemptContext(clarificationRoundsLeft: 0,
                                     keywordOverlap: CodeGrader.keywordOverlap(combined, concept: concept, vocabulary: chapter.chapterVocabulary),
                                     provisionalOnly: settings.provisionalOnly)
        await recheckBlockingNos(&results, concept: concept, chapter: chapter, catalog: catalog, context: context,
                                 transcript: combined, deadline: deadline, log: &log)
        await proveDecisiveYeses(&results, concept: concept, chapter: chapter, catalog: catalog, context: context,
                                 transcript: combined, deadline: deadline, log: &log)
        dropReusedQuotes(&results, concept: concept, log: &log)
        await lookAtTextbookSentences(&results, concept: concept, catalog: catalog, transcript: combined, deadline: deadline, log: &log)
        dropUnbackedYeses(&results, concept: concept, transcript: combined, log: &log)
        await rereadTurnedDownQuotes(&results, concept: concept, chapter: chapter, catalog: catalog, context: context,
                                     transcript: combined, deadline: deadline, log: &log)
        let decision = RuleEngine.decide(concept, results: results, context: context, articulationChecks: chapter.articulationChecks)
        log.seconds = Self.seconds(since: start)
        return .graded(GradingOutcome(answers: transcripts, results: results, context: context, decision: decision, events: [], log: log))
    }

    // MARK: - Batches

    private struct Job: Sendable {
        let label: String
        let checks: [GradableCheck]
        let style: BatchStyle
        var strictFormat = false
    }

    private struct BatchRun: Sendable {
        var results: ResultSet = [:]
        var calls = 0
        var attempted = 0
        var guardrails = 0
        var failures: [String] = []
        var fallbackChecks: [String] = []
    }

    private func jobs(_ batches: [[String]], style: BatchStyle, label: String, catalog: [String: GradableCheck]) -> [Job] {
        batches.enumerated().map { index, ids in
            Job(label: "\(label)[\(index)]", checks: ids.compactMap { catalog[$0] }, style: style)
        }.filter { !$0.checks.isEmpty }
    }

    private func chunked(_ checks: [GradableCheck], style: BatchStyle, label: String, strictFormat: Bool = false) -> [Job] {
        stride(from: 0, to: checks.count, by: 6).enumerated().map { index, offset in
            Job(label: "\(label)[\(index)]", checks: Array(checks[offset..<min(offset + 6, checks.count)]), style: style,
                strictFormat: strictFormat)
        }
    }

    /// Runs batches in parallel. A batch that fails, times out or is skipped because the budget is
    /// spent is graded by the keyword fallback (when `fallback`), on the newest answer.
    private func run(_ jobs: [Job], answers: [String], deadline: ContinuousClock.Instant, fallback: Bool = true) async -> BatchRun {
        var batchRun = BatchRun()
        let grader = ModelGrader(transport: transport, context: self.context, scored: settings.scoredScreening, partialCounts: settings.scoredPartialCounts)
        let perBatch = settings.perBatchSeconds
        await withTaskGroup(of: (Job, Result<ResultSet, TransportError>?, Int).self) { group in
            for job in jobs {
                group.addTask {
                    let remaining = Self.seconds(until: deadline)
                    guard remaining > 0 else { return (job, nil, 0) }
                    do {
                        let results = try await Self.withTimeout(min(perBatch, remaining)) {
                            try await grader.grade(job.checks, style: job.style, answers: answers, strictFormat: job.strictFormat)
                        }
                        return (job, .success(results), 0)
                    } catch {
                        let failure = error as? TransportError ?? .other(String(describing: error))
                        // A refusal or an unusable reply often depends on the combination of checks in the batch
                        // (a refusal on one worded check, a reply in the wrong shape): try each check on its own
                        // before giving up on the batch.
                        if job.checks.count > 1, failure == .guardrail || failure == .unusableReply {
                            let singles = await Self.gradeSingly(job, answers: answers, grader: grader, deadline: deadline, perBatch: perBatch)
                            if !singles.results.isEmpty { return (job, .success(singles.results), singles.calls) }
                        }
                        return (job, .failure(failure), 0)
                    }
                }
            }
            for await (job, outcome, extraCalls) in group {
                batchRun.calls += extraCalls
                switch outcome {
                case .success(let results)?:
                    batchRun.attempted += 1
                    batchRun.calls += 1
                    batchRun.results.merge(results) { _, new in new }
                    if extraCalls > 0 { batchRun.failures.append("\(job.label): graded check by check after a failed batch") }
                    let missing = job.checks.filter { results[$0.id] == nil }
                    if fallback, !missing.isEmpty {
                        batchRun.results.merge(LexicalGrader.grade(missing, transcript: answers.last ?? "")) { _, new in new }
                        batchRun.fallbackChecks += missing.map(\.id)
                    }
                    continue
                case .failure(let error)?:
                    batchRun.attempted += 1
                    batchRun.calls += 1
                    if error == .guardrail { batchRun.guardrails += 1 }
                    batchRun.failures.append("\(job.label): \(error)")
                case nil:
                    batchRun.failures.append("\(job.label): skipped, time budget spent")
                }
                if fallback {
                    batchRun.results.merge(LexicalGrader.grade(job.checks, transcript: answers.last ?? "")) { _, new in new }
                    batchRun.fallbackChecks += job.checks.map(\.id)
                }
            }
        }
        return batchRun
    }

    /// Each check of a failed batch on its own, in parallel. Checks whose call fails again are left out.
    private static func gradeSingly(_ job: Job, answers: [String], grader: ModelGrader, deadline: ContinuousClock.Instant,
                                    perBatch: Double) async -> (results: ResultSet, calls: Int) {
        var results: ResultSet = [:]
        await withTaskGroup(of: ResultSet?.self) { group in
            for check in job.checks {
                group.addTask {
                    let remaining = Self.seconds(until: deadline)
                    guard remaining > 0 else { return nil }
                    return try? await Self.withTimeout(min(perBatch, remaining)) {
                        try await grader.grade([check], style: job.style, answers: answers, strictFormat: true)
                    }
                }
            }
            for await single in group { if let single { results.merge(single) { _, new in new } } }
        }
        return (results, job.checks.count)
    }

    private func absorb(_ batchRun: BatchRun, into results: inout ResultSet, log: inout GradingLog) {
        results.merge(batchRun.results) { _, new in new }
        log.modelCalls += batchRun.calls
        log.failedBatches += batchRun.failures
        log.fallbackChecks += batchRun.fallbackChecks
    }

    /// v3.2: IDs the model left out are sent once more, with the same answer. Anything still missing
    /// stays uncertain with source `.omitted`.
    private func secondTry(_ results: inout ResultSet, catalog: [String: GradableCheck], answers: [String],
                           deadline: ContinuousClock.Instant, log: inout GradingLog) async {
        let omitted = results.filter { $0.value.source == .omitted }.map(\.key).sorted().compactMap { catalog[$0] }
        guard !omitted.isEmpty else { return }
        let interval = Self.signposter.beginInterval("retry")
        let retryJobs = chunked(omitted.filter { $0.kind == .relevance || $0.kind == .misconception }, style: .topic, label: "retry-topic", strictFormat: true)
            + chunked(omitted.filter { $0.kind == .keyPoint || $0.kind == .causeLink }, style: .screening, label: "retry", strictFormat: true)
        let retry = await run(retryJobs, answers: answers, deadline: deadline, fallback: false)
        Self.signposter.endInterval("retry", interval)
        log.modelCalls += retry.calls
        log.failedBatches += retry.failures
        log.retried += omitted.map(\.id)
        for (id, result) in retry.results where result.source == .model {
            results[id] = result
        }
        log.stillOmitted += omitted.map(\.id).filter { results[$0]?.source == .omitted }
    }

    /// A wrong idea the catalogue does not list: the student's sentences the textbook goes against, for the review screen.
    /// Only for an answer about this topic that did not pass and stated no listed misconception. It never changes a check
    /// or the result.
    private func disputedSentences(in transcript: String, decision: Decision, concept: CompiledConcept, chapter: CompiledChapter,
                                   results: ResultSet, deadline: ContinuousClock.Instant, log: inout GradingLog) async -> [DisputedSentence] {
        guard settings.nameUnlistedWrongIdeas, transport.isReady,
              RuleEngine.statedMisconceptions(concept, results: results).isEmpty,
              results[concept.relevanceCheck.id]?.state == .yes
                || CodeGrader.isAbout(transcript, cardText: concept.cardText, chapterTexts: chapter.concepts.map(\.cardText)) else { return [] }
        switch decision.outcome {
        // Not before a follow-up: of 68 answers this named something in, the one waiting for a follow-up was a right answer
        case .partial, .notYet: break
        default: return []
        }
        let sentences = CodeGrader.sentencesToCheck(transcript, cardText: concept.cardText)
        let book = CodeGrader.textbookSentences(concept.cardText)
        let passage = concept.cardText
        let grader = ModelGrader(transport: transport, context: self.context)
        let end = min(deadline, ContinuousClock.now.advanced(by: .seconds(settings.disputeSeconds)))
        var found: [Int: DisputedSentence] = [:]
        await withTaskGroup(of: (Int, DisputedSentence?).self) { group in
            for (index, sentence) in sentences.enumerated() {
                group.addTask {
                    let remaining = Self.seconds(until: end)
                    guard remaining > 0, let textbook = try? await Self.withTimeout(remaining, {
                        try await grader.textbookAgainst(sentence, book: book, passage: passage)
                    }) else { return (index, nil) }
                    return (index, DisputedSentence(said: sentence, book: textbook))
                }
            }
            for await (index, disputed) in group { found[index] = disputed }
        }
        log.modelCalls += sentences.count
        // Two at most: a review that doubts every line teaches nothing
        let disputed = found.sorted { $0.key < $1.key }.prefix(2).map(\.value)
        log.disputed = disputed.map { "\($0.said) | \($0.book)" }
        return disputed
    }

    private func guardAgainstKeywordStuffing(_ results: inout ResultSet, concept: CompiledConcept, transcript: String, log: inout GradingLog) {
        let stitched = CodeGrader.isStitchedPhrases(transcript, concept: concept)
        guard stitched || (CodeGrader.isKeywordStuffing(transcript)
                           && !CodeGrader.isWholeCard(transcript, cardText: concept.cardText)) else { return }
        log.keywordStuffing = true
        // A list of terms connects nothing (complete_sentences is already no from CodeGrader).
        for link in concept.causeLinks {
            results[link.id] = CheckResult(state: .no, source: .code)
        }
        // A list with no statement in it can meet no criterion. A model "yes" on such an answer is the model filling the
        // gap (it did, on a list of six chapter terms), so it is overruled here, before any proof or rule sees it.
        if stitched || CodeGrader.isTermList(transcript) {
            for keyPoint in concept.keyPoints {
                for check in keyPoint.checks where results[check.id]?.state == .yes {
                    results[check.id] = CheckResult(state: .no, source: .code)
                    log.termListOverruled.append(check.id)
                }
            }
        }
    }

    /// Uncertain, not "no": a required idea then leads to a question the student can answer
    private func dropUnbackedYeses(_ results: inout ResultSet, concept: CompiledConcept, transcript: String, log: inout GradingLog) {
        log.unbacked = CodeGrader.unbackedChecks(results, concept: concept, transcript: transcript)
        for id in log.unbacked { results[id]?.state = .uncertain }
    }

    // MARK: - Second look at the textbook sentences

    /// A core check can fail although the answer holds its textbook phrases word for word: the one sentence quoted gave
    /// only half of a two-part point, or its neighbours distracted the model. The model is then asked once more with just
    /// the sentences that hold the phrases. A half answer lacks a phrase, so it is never asked about.
    ///
    /// The same happens without the textbook phrases when the model left a check of two or more parts "uncertain" and
    /// the answer speaks to the parts in different sentences: one quoted sentence cannot show both, so the model reads
    /// one sentence for each part together. An answer that leaves a part out has no sentence for it.
    private func lookAtTextbookSentences(_ results: inout ResultSet, concept: CompiledConcept, catalog: [String: GradableCheck],
                                         transcript: String, deadline: ContinuousClock.Instant, log: inout GradingLog) async {
        guard transport.isReady, !log.keywordStuffing else { return }
        var byParts: [String] = []
        var copied: [String: String] = [:]
        let copiedCard = settings.copiedCardCounts && CodeGrader.isWholeCard(transcript, cardText: concept.cardText)
        let pairs = concept.keyPoints.filter { $0.role == .core }.flatMap(\.checks).compactMap { check -> (GradableCheck, String)? in
            guard let current = results[check.id], current.state != .yes, let gradable = catalog[check.id] else { return nil }
            // The whole study text, copied, needs no second opinion
            if copiedCard {
                copied[check.id] = transcript
                return nil
            }
            if settings.textbookSecondLook, let sentences = CodeGrader.sentences(holding: gradable.evidence, in: transcript) {
                return (gradable, sentences)
            }
            if settings.partsSecondLook, current.state == .uncertain, current.source == .model,
               let sentences = RubricMatrix.sentences(speakingToEachPartOf: gradable.criterion, topic: concept.label, in: transcript) {
                byParts.append(check.id)
                return (gradable, sentences)
            }
            return nil
        }
        guard !pairs.isEmpty || !copied.isEmpty else { return }
        log.textbookAsked += pairs.map(\.0.id).filter { !byParts.contains($0) }
        log.partsAsked += byParts
        let grader = ModelGrader(transport: transport, context: self.context, scored: settings.scoredScreening, partialCounts: settings.scoredPartialCounts)
        var flipped = copied
        await withTaskGroup(of: (String, String)?.self) { group in
            for (check, sentences) in pairs {
                group.addTask {
                    let remaining = Self.seconds(until: deadline)
                    guard remaining > 0, let result = try? await Self.withTimeout(remaining, {
                        try await grader.grade([check], style: .screening, answers: [sentences])
                    }), result[check.id]?.state == .yes else { return nil }
                    return (check.id, sentences)
                }
            }
            for await found in group { if let found { flipped[found.0] = found.1 } }
        }
        log.modelCalls += pairs.count
        for (id, sentences) in flipped.sorted(by: { $0.key < $1.key }) {
            results[id]?.state = .yes
            results[id]?.source = .model
            results[id]?.quote = sentences
            results[id]?.quoteCheck = .proven
            log.textbookFlipped.append(id)
        }
    }

    // MARK: - A rule match on a point where word order matters

    /// A word rule reads words, not their order. On a point that says which side is which, the model is asked whether the
    /// answer states the whole point, and only then may the rule tick it.
    private func ruleMatchesTheModelAgrees(_ results: ResultSet, concept: CompiledConcept, catalog: [String: GradableCheck],
                                           transcript: String, deadline: ContinuousClock.Instant, log: inout GradingLog) async -> Set<String> {
        let waiting = RubricMatrix.ruleMatchesNeedingTheModel(results, concept: concept, catalog: catalog, transcript: transcript,
                                                              keywordStuffing: log.keywordStuffing, includeGenerated: settings.generatedPhrasing)
        guard !waiting.isEmpty, transport.isReady else { return [] }
        let grader = ModelGrader(transport: transport, context: self.context, scored: settings.scoredScreening, partialCounts: settings.scoredPartialCounts)
        var agreed: Set<String> = []
        for id in waiting.prefix(GradingSettings.maxRereads) {
            let left = Self.seconds(until: deadline)
            guard left > 0, let check = catalog[id] else { continue }
            log.ruleAsked.append(id)
            log.modelCalls += 1
            if let yes = try? await Self.withTimeout(left, { try await grader.saysWholePoint(check.criterion, transcript: transcript) }), yes {
                agreed.insert(id)
            }
        }
        return agreed
    }

    // MARK: - Three more readings of a turned-down quote

    /// Most correct answers that failed, failed here: the model said yes, quoted the right words, then said no when it read
    /// the quote by itself. Dropping that step would also pass half answers, so such a point is read three more ways and
    /// counts only if all agree: the quoted sentence alone, this point alone against the whole answer, and "the whole point,
    /// part of it, or not at all?". Asked only when these points are all that stands between the answer and a pass.
    private func rereadTurnedDownQuotes(_ results: inout ResultSet, concept: CompiledConcept, chapter: CompiledChapter,
                                        catalog: [String: GradableCheck], context: AttemptContext, transcript: String,
                                        deadline: ContinuousClock.Instant, log: inout GradingLog) async {
        guard settings.threeWaySecondReading, transport.isReady, !log.keywordStuffing, !CodeGrader.isTermList(transcript) else { return }
        let turnedDown = Set(log.quoteNotConfirmed)
        let candidates = concept.keyPoints.filter { $0.role == .core }.flatMap(\.checks).compactMap { check -> (GradableCheck, String)? in
            guard turnedDown.contains(check.id), let current = results[check.id], current.state == .uncertain, current.source == .model,
                  let quote = current.quote, let gradable = catalog[check.id] else { return nil }
            return (gradable, quote)
        }
        guard (1...GradingSettings.maxRereads).contains(candidates.count) else { return }
        var assumed = results
        for (check, _) in candidates { assumed[check.id]?.state = .yes }
        let outcome = RuleEngine.decide(concept, results: assumed, context: context, articulationChecks: chapter.articulationChecks).outcome
        guard outcome == .mastered || outcome == .likelyMastered else { return }

        log.reread += candidates.map(\.0.id)
        let grader = ModelGrader(transport: transport, context: self.context, scored: settings.scoredScreening, partialCounts: settings.scoredPartialCounts)
        var accepted: Set<String> = []
        var calls = 0
        await withTaskGroup(of: (String, Bool, Int).self) { group in
            for (check, quote) in candidates {
                group.addTask {
                    func left() -> Double { Self.seconds(until: deadline) }
                    let sentence = ModelGrader.sentence(of: quote, in: transcript)
                    guard left() > 0, let alone = try? await Self.withTimeout(left(), {
                        try await grader.grade([check], style: .screening, answers: [sentence])
                    }), alone[check.id]?.state == .yes else { return (check.id, false, 1) }
                    guard left() > 0, let whole = try? await Self.withTimeout(left(), {
                        try await grader.grade([check], style: .screening, answers: [transcript], strictFormat: true)
                    }), whole[check.id]?.state == .yes else { return (check.id, false, 2) }
                    guard left() > 0, let all = try? await Self.withTimeout(left(), {
                        try await grader.saysWholePoint(check.criterion, transcript: transcript)
                    }) else { return (check.id, false, 3) }
                    return (check.id, all, 3)
                }
            }
            for await (id, yes, used) in group {
                calls += used
                if yes { accepted.insert(id) }
            }
        }
        log.modelCalls += calls
        for id in accepted {
            results[id]?.state = .yes
            results[id]?.quoteCheck = .proven
        }
        // A figure the answer never gave still keeps a point open, as everywhere else
        for id in CodeGrader.unbackedChecks(results, concept: concept, transcript: transcript) where accepted.contains(id) {
            results[id]?.state = .uncertain
            accepted.remove(id)
        }
        log.rereadAccepted += accepted.sorted()
    }

    // MARK: - The nearest stretch of a long answer

    /// Words in a stretch. At 34 a wrong answer's point was accepted.
    static let stretchWords = 24

    /// Speech runs on without full stops, and the model misses an idea that sits in the middle of it. When core points it said no to, or
    /// was unsure of, are all that stands between the answer and a pass, each is asked about once more on the 24 words nearest to it.
    /// A yes is left unproven, so the result is at most Likely mastered.
    private func readNearestStretch(_ results: inout ResultSet, concept: CompiledConcept, chapter: CompiledChapter,
                                    catalog: [String: GradableCheck], context: AttemptContext, transcript: String,
                                    deadline: ContinuousClock.Instant, log: inout GradingLog) async {
        guard settings.nearestStretch, transport.isReady, !log.keywordStuffing, !CodeGrader.isTermList(transcript) else { return }
        func passes(_ set: ResultSet) -> Bool {
            let outcome = RuleEngine.decide(concept, results: set, context: context, articulationChecks: chapter.articulationChecks).outcome
            return outcome == .mastered || outcome == .likelyMastered
        }
        guard !passes(results) else { return }
        let open = concept.keyPoints.filter { $0.role == .core }.flatMap(\.checks).filter { check in
            check.isRequired && results[check.id]?.source == .model && (results[check.id]?.state == .no || results[check.id]?.state == .uncertain)
        }
        guard (1...GradingSettings.maxRereads).contains(open.count) else { return }
        var assumed = results
        for check in open { assumed[check.id]?.state = .yes; assumed[check.id]?.quoteCheck = .timedOut }
        guard passes(assumed) else { return }

        let grader = ModelGrader(transport: transport, context: self.context, scored: settings.scoredScreening, partialCounts: settings.scoredPartialCounts)
        var accepted: [String: String] = [:]
        for check in open {
            guard let gradable = catalog[check.id],
                  let stretch = ModelGrader.nearestStretch(in: transcript, to: check.criterion, words: Self.stretchWords) else { return }
            func ask(strict: Bool) async -> CheckState? {
                let left = Self.seconds(until: deadline)
                guard left > 0 else { return nil }
                log.modelCalls += 1
                return (try? await Self.withTimeout(left) {
                    try await grader.grade([gradable], style: .screening, answers: [stretch], strictFormat: strict)
                })?[check.id]?.state
            }
            var state = await ask(strict: false)
            if state == nil { state = await ask(strict: true) }
            guard state == .yes else { return }  // one point still open decides it: nothing else would change the result
            accepted[check.id] = stretch
        }
        for (id, stretch) in accepted {
            results[id]?.state = .yes
            results[id]?.quote = stretch
            results[id]?.quoteCheck = .timedOut
        }
        // A figure the answer never gave still keeps a point open, as everywhere else
        for id in CodeGrader.unbackedChecks(results, concept: concept, transcript: transcript) where accepted[id] != nil {
            results[id]?.state = .uncertain
            accepted[id] = nil
        }
        log.stretchAccepted += accepted.keys.sorted()
    }

    // MARK: - Examples the answer named

    /// A point that gives examples ("benefits such as job security, fixed hours or pensions") and that the model refused
    /// outright, although the answer named at least two of them, is asked about in a follow-up instead of being failed.
    /// Nothing passes by this: the check is only left open.
    private func openNamedExamples(_ results: inout ResultSet, concept: CompiledConcept, context: AttemptContext,
                                   transcript: String, log: inout GradingLog) {
        guard context.clarificationRoundsLeft > 0, !log.keywordStuffing else { return }
        for keyPoint in concept.keyPoints where keyPoint.role == .core && keyPoint.passRule == .allRequired {
            for check in keyPoint.checks
            where check.isRequired && results[check.id]?.state == .no && results[check.id]?.source == .model
                && RubricMatrix.examplesNamed(in: check.criterion, topic: concept.label, by: transcript) >= 2 {
                results[check.id]?.state = .uncertain
                log.examplesOpened.append(check.id)
            }
        }
    }

    // MARK: - Recheck of blocking "no" results

    /// A model "no" can be a false no (the Milestone 6 dry run refused "villagers form a committee and guard it along with
    /// the forest department" as an explanation of village institutions). When model "no" results are the only thing
    /// between the answer and mastery, each is asked again alone in lenient wording. A "yes" now counts only if it survives
    /// what every mastery yes survives: a genuine quote that, read with its neighbouring sentences, states the check.
    /// Measured on the Milestone 0 labels this recovers 6 of 19 false no's and wrongly flips 5 of 306 real no's
    /// (a bare recheck flips about 1 real no in 10, which is why the quote checks are not optional).
    private func recheckBlockingNos(_ results: inout ResultSet, concept: CompiledConcept, chapter: CompiledChapter,
                                    catalog: [String: GradableCheck], context: AttemptContext, transcript: String,
                                    deadline: ContinuousClock.Instant, log: inout GradingLog) async {
        guard settings.recheckNoResults, transport.isReady, !log.keywordStuffing else { log.recheckSkipped = "settings, model or keyword guard"; return }
        var candidates: [GradableCheck] = []
        for keyPoint in concept.keyPoints where keyPoint.role == .core {
            guard RuleEngine.keyPointOutcome(keyPoint, concept: concept, results: results) == .fail else { continue }
            let blockers = keyPoint.checks.filter { check in
                results[check.id]?.state == .no && results[check.id]?.source == .model
                    && (check.isRequired || keyPoint.passRule != .allRequired)
            }
            // A failing core keyPoint with no model "no" to blame (a stated misconception, say) cannot be rescued.
            guard !blockers.isEmpty else {
                log.recheckSkipped = "core key point \(keyPoint.id) fails with no model \"no\" to blame: " + keyPoint.checks.map { "\($0.id)=\(results[$0.id]?.state.rawValue ?? "unset")/\(results[$0.id]?.source.rawValue ?? "-")" }.joined(separator: ", ")
                return
            }
            candidates += blockers.compactMap { catalog[$0.id] }
        }
        guard (1...GradingSettings.maxRechecks).contains(candidates.count) else { log.recheckSkipped = "\(candidates.count) candidates (allowed 1...\(GradingSettings.maxRechecks))"; return }
        var assumed = results
        for check in candidates { assumed[check.id]?.state = .yes }
        // A flagged wrong idea is not held against the learner until its quote is proven, which happens next (as there, it is
        // set aside here). Counting it now cost correct answers their second try over flags that were then not upheld
        for misconception in concept.misconceptions
        where assumed[misconception.checkId]?.state == .yes && assumed[misconception.checkId]?.source == .model
            && assumed[misconception.checkId]?.quoteCheck != .proven {
            assumed[misconception.checkId]?.state = .no
        }
        let outcome = RuleEngine.decide(concept, results: assumed, context: context, articulationChecks: chapter.articulationChecks).outcome
        guard outcome == .mastered || outcome == .likelyMastered else { log.recheckSkipped = "even with \(candidates.map(\.id)) as yes the outcome is \(outcome)"; return }

        log.rechecked += candidates.map(\.id)
        let grader = ModelGrader(transport: transport, context: self.context, scored: settings.scoredScreening, partialCounts: settings.scoredPartialCounts)
        let perBatch = settings.perBatchSeconds
        let minimumWords = settings.minimumQuoteWords
        let contextSentences = settings.confirmContextSentences
        var flipped: [String: String] = [:]
        var stages: [String] = []
        await withTaskGroup(of: (String, String?, String).self) { group in
            for check in candidates {
                group.addTask {
                    func left() -> Double { Self.seconds(until: deadline) }
                    // Where a re-check stopped is kept in the log (`recheckStages`), to show which step turns a stated point down.
                    guard left() > 0 else { return (check.id, nil, "no time") }
                    guard let again = try? await Self.withTimeout(min(perBatch, left()), {
                              try await grader.grade([check], style: .screening, answers: [transcript], strictFormat: true, lenient: true)
                          }) else { return (check.id, nil, "ask failed") }
                    guard again[check.id]?.state == .yes else { return (check.id, nil, "ask: \(again[check.id]?.state.rawValue ?? "unset")") }
                    guard left() > 0,
                          let verdicts = try? await Self.withTimeout(left(), {
                              try await grader.prove([check], transcript: transcript, minimumWords: minimumWords)
                          }) else { return (check.id, nil, "prove failed") }
                    guard case .genuine(let quote)? = verdicts[check.id], left() > 0 else { return (check.id, nil, "prove: \(String(describing: verdicts[check.id]))") }
                    let excerpt = ModelGrader.excerpt(around: quote, in: transcript, contextSentences: contextSentences)
                    guard let confirmed = try? await Self.withTimeout(left(), {
                        try await grader.grade([check], style: .screening, answers: [excerpt])
                    }) else { return (check.id, nil, "confirm failed") }
                    guard confirmed[check.id]?.state == .yes else { return (check.id, nil, "confirm: \(confirmed[check.id]?.state.rawValue ?? "unset")") }
                    return (check.id, quote, "flipped")
                }
            }
            for await result in group {
                stages.append("\(result.0): \(result.2)")
                if let quote = result.1 { flipped[result.0] = quote }
            }
        }
        log.recheckStages += stages
        log.modelCalls += candidates.count * 3
        for (id, quote) in flipped {
            var result = CheckResult(state: .yes, source: .model, quoteCheck: .proven, quote: quote)
            result.round = results[id]?.round ?? 0
            result.history = (results[id]?.history ?? []) + [CheckHistoryEntry(round: result.round, state: .yes, source: .model, event: .recheck)]
            results[id] = result
            log.recheckFlipped.append(id)
        }
    }

    /// Turns a re-checked yes back to no when its quote is another key point's proof (the same words, or one inside the other)
    /// and has no word that belongs to this point alone. A lenient re-check has given "high melting points" a sentence about
    /// conductivity and "strengthened federalism" a sentence about state parties, each already proving a different point.
    /// Runs after the proof pass, because only then do the other points carry their quotes.
    private func dropReusedQuotes(_ results: inout ResultSet, concept: CompiledConcept, log: inout GradingLog) {
        let checks = concept.keyPoints.flatMap { keyPoint in keyPoint.checks.map { (keyPoint: keyPoint.id, check: $0) } }
        for id in log.recheckFlipped {
            guard results[id]?.state == .yes, let quote = results[id]?.quote,
                  let mine = checks.first(where: { $0.check.id == id }) else { continue }
            let words = " " + ModelGrader.normalise(quote) + " "
            let reused = checks.contains { other in
                guard other.keyPoint != mine.keyPoint, results[other.check.id]?.state == .yes,
                      let theirs = results[other.check.id]?.quote else { return false }
                let proof = " " + ModelGrader.normalise(theirs) + " "
                guard proof.contains(words) || words.contains(proof) else { return false }
                return !ModelGrader.saysSomethingOnly(of: mine.check.criterion, not: other.check.criterion, in: quote)
            }
            if reused {
                results[id]?.state = .no
                log.recheckStages.append("\(id): quote already proves another point and adds nothing about this one")
            }
        }
    }

    // MARK: - Focused recheck of "no" results

    /// A model "no" often comes from reading a long answer for many checks at once ("6 infant deaths per 1000 compared to 28 in Haryana" was
    /// refused as the infant-mortality comparison). For a key-point check with a model "no" whose criterion shares at least
    /// `focusedMinimumOverlap` of its content words with the answer, the model is asked again alone in lenient wording about only the
    /// best-matching sentence(s). A yes counts only with the same proof every yes needs: a genuine quote (taken from the whole answer) that,
    /// read with its neighbouring sentences, states the check. Nothing here turns a yes into a no.
    private func recheckFocused(_ results: inout ResultSet, concept: CompiledConcept, catalog: [String: GradableCheck], transcript: String,
                                deadline: ContinuousClock.Instant, log: inout GradingLog) async {
        guard settings.focusedRecheck, settings.recheckNoResults, transport.isReady, !log.keywordStuffing, !CodeGrader.isTermList(transcript) else { return }
        let minimumOverlap = settings.focusedMinimumOverlap
        let candidates = concept.keyPoints.flatMap(\.checks)
            .compactMap { check -> (GradableCheck, Double)? in
                guard results[check.id]?.state == .no, results[check.id]?.source == .model, !log.rechecked.contains(check.id),
                      let gradable = catalog[check.id], gradable.kind == .keyPoint else { return nil }
                let overlap = ModelGrader.contentOverlap(of: check.criterion, in: transcript)
                return overlap >= minimumOverlap ? (gradable, overlap) : nil
            }
            .sorted { $0.1 > $1.1 }
            .prefix(settings.maxFocusedRechecks)
            .map(\.0)
        guard !candidates.isEmpty, Self.seconds(until: deadline) >= 0.3 * settings.totalSeconds else { return }
        log.focusedRechecked += candidates.map(\.id)
        let grader = ModelGrader(transport: transport, context: self.context, scored: settings.scoredScreening, partialCounts: settings.scoredPartialCounts)
        let perBatch = settings.perBatchSeconds
        let minimumWords = settings.minimumQuoteWords
        let contextSentences = settings.confirmContextSentences
        var flipped: [String: String] = [:]
        await withTaskGroup(of: (String, String)?.self) { group in
            for check in candidates {
                group.addTask {
                    func left() -> Double { Self.seconds(until: deadline) }
                    let focus = ModelGrader.focus(of: transcript, for: check.criterion)
                    guard left() > 0,
                          let again = try? await Self.withTimeout(min(perBatch, left()), {
                              try await grader.grade([check], style: .screening, answers: [focus], strictFormat: true, lenient: true)
                          }), again[check.id]?.state == .yes, left() > 0,
                          let verdicts = try? await Self.withTimeout(left(), {
                              try await grader.prove([check], transcript: transcript, minimumWords: minimumWords)
                          }), left() > 0 else { return nil }
                    // A rejected quote gets the same second try as everywhere else: the model names the piece of the answer
                    var verdict = verdicts[check.id]
                    if case .genuine? = verdict {} else if let picked = try? await Self.withTimeout(left(), {
                        try await grader.pickSegments([check], transcript: transcript, minimumWords: minimumWords)
                    }) { verdict = picked[check.id] }
                    guard case .genuine(let quote)? = verdict, CodeGrader.hasFiniteVerb(quote), left() > 0 else { return nil }
                    let excerpt = ModelGrader.excerpt(around: quote, in: transcript, contextSentences: contextSentences)
                    guard let confirmed = try? await Self.withTimeout(left(), {
                        try await grader.grade([check], style: .screening, answers: [excerpt])
                    }), confirmed[check.id]?.state == .yes else { return nil }
                    return (check.id, quote)
                }
            }
            for await result in group { if let result { flipped[result.0] = result.1 } }
        }
        log.modelCalls += candidates.count * 3
        for (id, quote) in flipped {
            var result = CheckResult(state: .yes, source: .model, quoteCheck: .proven, quote: quote)
            result.round = results[id]?.round ?? 0
            result.history = (results[id]?.history ?? []) + [CheckHistoryEntry(round: result.round, state: .yes, source: .model, event: .recheck)]
            results[id] = result
            log.focusedFlipped.append(id)
        }
    }

    // MARK: - Pass 2

    /// v4.0 change 1: every misconception yes, and the deciding checks of a would-be Mastered answer,
    /// must be backed by the student's own words. Not backed: uncertain (never no). Not checked in
    /// time: a misconception becomes uncertain (no one is accused without proof); a mastery check is
    /// marked timed out, which caps the outcome at Likely mastered.
    ///
    /// A genuine quote only proves the words exist. A misconception quote is therefore read on its own
    /// once more: only if that quote alone states the wrong idea is the student held to it (M3 live test:
    /// a real sentence about something else had been accepted as proof). A flag that cannot be backed
    /// is ruled out only when the student's own words explicitly reject or correct the wrong idea.
    private func proveDecisiveYeses(_ results: inout ResultSet, concept: CompiledConcept, chapter: CompiledChapter,
                                    catalog: [String: GradableCheck], context: AttemptContext, transcript: String,
                                    deadline: ContinuousClock.Instant, log: inout GradingLog, proveShown: Bool = false) async {
        guard transport.isReady else { return }
        let misconceptionIds = concept.misconceptions.map(\.checkId).filter {
            results[$0]?.state == .yes && results[$0]?.source == .model && results[$0]?.quoteCheck != .proven
        }
        var masteryIds: [String] = []
        if settings.quoteCheckMastery {
            // As if the pending flags will be ruled out, so the mastery evidence is checked in parallel
            // with them; if a flag is confirmed instead, the outcome is Needs correction anyway.
            var assumed = results
            for id in misconceptionIds { assumed[id]?.state = .no }
            let provisional = RuleEngine.decide(concept, results: assumed, context: context, articulationChecks: chapter.articulationChecks)
            if provisional.outcome == .mastered {
                for keyPoint in concept.keyPoints where keyPoint.role == .core {
                    masteryIds += RuleEngine.decidingChecks(keyPoint, results: assumed).filter {
                        results[$0]?.source == .model && results[$0]?.quoteCheck != .proven
                    }
                }
            }
        }
        if settings.proveDisplayedGreen, proveShown {
            let shown = concept.keyPoints.flatMap(\.checks).map(\.id) + concept.causeLinks.map(\.id)
            masteryIds += shown.filter {
                results[$0]?.state == .yes && results[$0]?.source == .model && results[$0]?.quoteCheck != .proven && !masteryIds.contains($0)
            }
        }
        let ids = misconceptionIds + masteryIds.filter { !misconceptionIds.contains($0) }
        guard !ids.isEmpty else { return }
        log.proofRequested += ids

        let interval = Self.signposter.beginInterval("pass2")
        // Misconception quotes go in their own batches: guardrail refusals seen in testing were triggered
        // by misconception content and would otherwise take the mastery quotes down with them.
        var verdicts = await quotes(for: [("proof-misconception", misconceptionIds.compactMap { catalog[$0] }),
                                          ("proof", masteryIds.filter { !misconceptionIds.contains($0) }.compactMap { catalog[$0] })],
                                    transcript: transcript, deadline: deadline, log: &log)
        let misconceptionSet = Set(misconceptionIds)
        // A student who says a wrong idea almost in the card's own words is often "quoted" with the card's wording, which is not in the
        // answer. Their own matching sentence takes its place and is confirmed like any other quote.
        for misconception in concept.misconceptions where misconceptionSet.contains(misconception.checkId) {
            let said: String?
            switch verdicts[misconception.checkId] {
            case .copiedCriterion?: said = Self.restatement(of: misconception.wrong, in: transcript) ?? Self.statement(of: misconception.wrong, in: transcript)
            // The quote was garbled, but the answer may still say the wrong idea outright
            case .invented?: said = Self.statement(of: misconception.wrong, in: transcript)
            default: said = nil
            }
            guard let said else { continue }
            verdicts[misconception.checkId] = .genuine(said)
            log.misconceptionRestated.append(misconception.checkId)
        }
        // A genuine quote only proves the words exist. Each quote is read on its own: a misconception is held
        // against the student, and a mastery check counts, only if that quote alone states it.
        let contextSentences = settings.confirmContextSentences
        let points = concept.keyPoints.flatMap(\.checks)
        func fitsBest(_ quote: String, _ point: CompiledCheck) -> Bool {
            ModelGrader.fitsBest(quote, criterion: point.criterion, others: points.filter { $0.id != point.id }.map(\.criterion))
        }
        let askByName = Set(points.filter { point in
            guard settings.askAgainByName, case .genuine(let quote)? = verdicts[point.id] else { return false }
            return fitsBest(quote, point)
        }.map(\.id))
        // The same slip on a key point: the model said yes, then "quoted" the criterion. The student's own nearest words take its
        // place if they fit no other point better, and must pass the strict confirmation (never the second question by name).
        for point in points where masteryIds.contains(point.id) {
            switch verdicts[point.id] {
            case .copiedCriterion?, .invented?: break  // or a few words of its own ("cotyledon one")
            default: continue
            }
            let said = ModelGrader.focus(of: transcript, for: point.criterion)
            guard ModelGrader.quoteIsGenuine(said, in: transcript, minimumWords: settings.minimumQuoteWords), fitsBest(said, point) else { continue }
            verdicts[point.id] = .genuine(said)
            log.masteryRestated.append(point.id)
        }
        let confirmed = await confirm(ids.compactMap { id -> (GradableCheck, String, BatchStyle)? in
            guard case .genuine(let quote)? = verdicts[id], let check = catalog[id] else { return nil }
            if misconceptionSet.contains(id) {
                // "India is …" cannot be what a learner said if they never mentioned India, and words with nothing in common with
                // the wrong idea cannot state it ("no leave, no appointment letter" is not "there are no rules")
                let wrong = concept.misconceptions.first { $0.checkId == id }?.wrong ?? ""
                // The book's own sentence, read back, is not a wrong idea ("An iron bar can rest along any direction")
                guard !Self.isFromBook(ModelGrader.sentence(of: quote, in: transcript), passage: self.context?.passage ?? ""),
                      !CodeGrader.isBooksRun(quote, cardText: concept.cardText),
                      !Self.isFromBook(ModelGrader.sentence(of: quote, in: transcript), passage: OwnWords.flashcard(concept.conceptId))
                else { return nil }
                let fix = concept.misconceptions.first { $0.checkId == id }?.fix ?? ""
                guard !CodeGrader.isBooksOtherHalf(quote, wrong: wrong, fix: fix, cardText: concept.cardText) else { return nil }
                return Self.mentionsNames(of: wrong, in: transcript) && CodeGrader.couldStateWrongIdea(quote, wrong: wrong, fix: fix) ? (check, quote, .topic) : nil
            }
            // The words quoted must make a statement: "reactants, products, coefficients" does not state any idea
            guard CodeGrader.hasFiniteVerb(ModelGrader.sentence(of: quote, in: transcript)) else { return nil }
            return (check, ModelGrader.excerpt(around: quote, in: transcript, contextSentences: contextSentences), .screening)
        }, sides: Dictionary(concept.misconceptions.map { ($0.checkId, (wrong: $0.wrong, fix: $0.fix)) }, uniquingKeysWith: { first, _ in first }),
           quoted: verdicts.compactMapValues { if case .genuine(let quote) = $0 { quote } else { nil } },
           askByName: askByName, deadline: deadline, log: &log)

        for id in ids {
            switch verdicts[id] {
            case .genuine(let quote)? where !misconceptionSet.contains(id)
                && !CodeGrader.hasFiniteVerb(ModelGrader.sentence(of: quote, in: transcript)):
                log.proofRejected.append("\(id): noStatement")
                results[id]?.state = .uncertain
                results[id]?.quote = quote
            case .genuine(let quote)? where misconceptionSet.contains(id) && settings.holdMisconceptionOnSharedQuote
                && Self.sharesQuoteWithProvenKeyPoint(id, quote: quote, concept: concept, verdicts: verdicts):
                log.misconceptionHeldOnSharedQuote.append(id)
                results[id]?.state = .uncertain
                results[id]?.quote = quote
            case .genuine(let quote)? where misconceptionSet.contains(id) && !confirmed.contains(id):
                log.misconceptionNotConfirmed.append(id)
                results[id]?.state = .uncertain
                results[id]?.quote = quote
            case .genuine(let quote)? where !confirmed.contains(id) && settings.keepYesOnTextbookPhrasesInQuote
                && Self.quoteHoldsTextbookPhrases(quote, check: catalog[id], transcript: transcript):
                log.keptOnTextbookPhrases.append(id)
                results[id]?.quoteCheck = .timedOut
                results[id]?.quote = quote
            case .genuine(let quote)? where !confirmed.contains(id) && catalog[id]?.kind == .keyPoint
                && CodeGrader.saysInItsWords(catalog[id]?.criterion ?? "", in: ModelGrader.widened(quote, in: transcript, reach: 10) ?? transcript):
                // Said almost word for word, and only the confirming question refused it: kept, capped at Likely mastered
                log.keptInItsWords.append(id)
                results[id]?.quoteCheck = .timedOut
                results[id]?.quote = quote
            case .genuine(let quote)? where !confirmed.contains(id):
                log.quoteNotConfirmed.append(id)
                results[id]?.state = .uncertain
                results[id]?.quote = quote
            case .genuine(let quote)?:
                results[id]?.quoteCheck = .proven
                results[id]?.quote = quote
            case nil:
                log.proofNotChecked.append(id)
                if misconceptionSet.contains(id) {
                    results[id]?.state = .uncertain
                } else if let check = catalog[id],
                          LexicalGrader.evidence(check.evidence, in: LexicalGrader.tokenize(transcript)) == .found {
                    // Not proven by a quote, but the student's own words contain the textbook phrase: kept as an
                    // unproven yes, which the Rule Engine caps at Likely mastered
                    results[id]?.quoteCheck = .timedOut
                } else {
                    // Not proven and nothing in the answer backs it: a model "yes" with no support is not accepted
                    // (a yes for the guilds on an answer that never mentions guilds passed this way before)
                    results[id]?.state = .uncertain
                }
            case let verdict?:
                log.proofRejected.append("\(id): \(verdict)")
                results[id]?.state = .uncertain
            }
        }

        // A flagged misconception the model could not back up is ruled out only when the student's
        // own words explicitly reject or correct it: a genuine quote that, read on its own, states the
        // correct idea. Finding some quote in the answer is not enough; anything less stays uncertain.
        // This step can only upgrade Likely mastered to Mastered, so it is skipped when less than a quarter of the
        // time budget is left (in the Milestone 6 dry run it ran to the deadline for answers that were already accepted).
        let unresolved = concept.misconceptions.filter { misconceptionSet.contains($0.checkId) && results[$0.checkId]?.state == .uncertain }
        if !unresolved.isEmpty, Self.seconds(until: deadline) >= 0.25 * settings.totalSeconds {
            let rejections = Dictionary(uniqueKeysWithValues: unresolved.map { misconception in
                (misconception.checkId, GradableCheck(
                    id: "mrej_" + misconception.id,
                    criterion: "Rejects or corrects the wrong idea \"\(misconception.wrong)\" by stating the correct idea: \(misconception.fix)",
                    kind: .misconceptionFix, lexical: .never, evidence: []))
            })
            let rejectionVerdicts = await quotes(for: [("rejection", rejections.keys.sorted().compactMap { rejections[$0] })],
                                                 transcript: transcript, deadline: deadline, log: &log)
            let quotesByCheck = rejections.compactMapValues { check -> String? in
                if case .genuine(let quote)? = rejectionVerdicts[check.id] { return quote }
                return nil
            }
            let verified = await confirm(quotesByCheck.compactMap { checkId, quote in rejections[checkId].map { ($0, quote, BatchStyle.screening) } },
                                         deadline: deadline, log: &log)
            for misconception in unresolved {
                guard let check = rejections[misconception.checkId], verified.contains(check.id),
                      let quote = quotesByCheck[misconception.checkId] else { continue }
                results[misconception.checkId]?.state = .no
                results[misconception.checkId]?.quoteCheck = .proven
                results[misconception.checkId]?.quote = quote
                log.misconceptionRuledOut.append(misconception.checkId)
            }
        }
        Self.signposter.endInterval("pass2", interval)
    }

    /// The answer's sentence that says `wrong` nearly word for word: most of each one's words are in the other, and both are
    /// negated or neither is ("cannot separate" is not "can separate"). Nil when no sentence does.
    static func restatement(of wrong: String, in transcript: String) -> String? {
        func negations(_ text: String) -> Int { LexicalGrader.tokenize(text).filter(LexicalGrader.negations.contains).count }
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = transcript
        return tokenizer.tokens(for: transcript.startIndex..<transcript.endIndex)
            .map { String(transcript[$0]).trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { ModelGrader.quoteIsClose($0, in: wrong) && ModelGrader.quoteIsClose(wrong, in: $0) && negations($0) == negations(wrong) }
    }

    /// The answer's sentence that holds every word of `wrong` in the same order, whatever else it adds ("Chemical signals between cells
    /// are faster than electrical impulses because …"). The order matters: "electrical impulses are faster than chemical signals" has the
    /// same words and is right. Both must be negated or neither. Nil when no sentence does.
    static func statement(of wrong: String, in transcript: String) -> String? {
        let links: Set<String> = ["a", "an", "the", "is", "are", "was", "were", "be", "been", "it", "its", "that", "of", "to", "in", "on", "and", "so"]
        func words(_ text: String) -> [String] {
            ModelGrader.normalise(text).split(separator: " ").map(String.init).filter { !links.contains($0) }.map { String($0.prefix(5)) }
        }
        func negations(_ text: String) -> Int { LexicalGrader.tokenize(text).filter(LexicalGrader.negations.contains).count }
        let wanted = words(wrong)
        guard wanted.count >= 3 else { return nil }
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = transcript
        return tokenizer.tokens(for: transcript.startIndex..<transcript.endIndex)
            .map { String(transcript[$0]).trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { sentence in
                var next = wanted[...]
                for word in words(sentence) where word == next.first { next.removeFirst() }
                return next.isEmpty && negations(sentence) == negations(wrong)
            }
    }

    /// The student's quoted statement holds every textbook phrase of a key-point check (word for word, not negated). A phrase in a list of
    /// terms proves nothing, so the sentence must have a verb.
    static func quoteHoldsTextbookPhrases(_ quote: String, check: GradableCheck?, transcript: String) -> Bool {
        guard let check, check.kind == .keyPoint, !check.evidence.isEmpty else { return false }
        let sentence = ModelGrader.sentence(of: quote, in: transcript)
        guard CodeGrader.hasFiniteVerb(sentence) else { return false }
        return LexicalGrader.evidence(check.evidence, in: LexicalGrader.tokenize(sentence)) == .found
    }

    /// One sentence that is only "partly" two different ideas shows neither of them ("Congress was founded in 1885 and the BJP in
    /// 1980" passed two key points this way). A partial yes whose quote equals, contains or sits inside the quote of a yes on another
    /// key point becomes uncertain. All overlaps are found before anything changes, so two partials sharing a quote both drop.
    static func dropPartialsOnSharedQuote(_ results: inout ResultSet, concept: CompiledConcept) -> [String] {
        let quoted: [(keyPoint: String, id: String, quote: String)] = concept.keyPoints.flatMap { keyPoint in
            keyPoint.checks.compactMap { check in
                guard let result = results[check.id], result.state == .yes, let quote = result.quote else { return nil }
                return (keyPoint.id, check.id, " " + ModelGrader.normalise(quote) + " ")
            }
        }
        let dropped = quoted.filter { mine in
            results[mine.id]?.partial == true && quoted.contains { other in
                other.keyPoint != mine.keyPoint && (other.quote.contains(mine.quote) || mine.quote.contains(other.quote))
            }
        }.map(\.id)
        for id in dropped { results[id]?.state = .uncertain }
        return dropped
    }

    /// True when the answer is the whole card: every sentence of it, word for word, with nothing but joining words
    /// besides. A changed, added or left out word anywhere means the answer is graded as usual.
    static func saysWholeCard(_ answer: String, bullets: [String]) -> Bool {
        let tokenizer = NLTokenizer(unit: .sentence)
        let sentences = bullets.flatMap { bullet -> [String] in
            tokenizer.string = bullet
            return tokenizer.tokens(for: bullet.startIndex..<bullet.endIndex).map { ModelGrader.normalise(String(bullet[$0])) }
        }.filter { !$0.isEmpty }
        guard !sentences.isEmpty else { return false }
        var rest = " " + ModelGrader.normalise(answer) + " "
        // Longest first, so a sentence that is part of another does not break it up
        for sentence in sentences.sorted(by: { $0.count > $1.count }) {
            if let found = rest.range(of: " \(sentence) ") {
                rest.replaceSubrange(found, with: " ")
            } else if !sentences.contains(where: { $0 != sentence && " \($0) ".contains(" \(sentence) ") }) {
                return false
            }
        }
        let joining: Set<String> = ["and", "also", "so", "then", "um", "uh"]
        return rest.split(separator: " ").allSatisfy { joining.contains(String($0)) }
    }

    /// Every key point and cause link said, each quoting the card sentence nearest to it; no wrong idea stated.
    private func creditCard(_ results: inout ResultSet, concept: CompiledConcept, bullets: [String]) {
        let lines = bullets.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "•- \t")) }
        func nearest(_ criterion: String) -> String? {
            let wanted = CodeGrader.contentStems(criterion)
            return lines.max { wanted.intersection(CodeGrader.contentStems($0)).count < wanted.intersection(CodeGrader.contentStems($1)).count }
        }
        for check in concept.keyPoints.flatMap(\.checks) {
            results[check.id] = CheckResult(state: .yes, source: .code, quote: nearest(check.criterion))
        }
        for link in concept.causeLinks { results[link.id] = CheckResult(state: .yes, source: .code, quote: nil) }
        for wrong in concept.misconceptions { results[wrong.checkId] = CheckResult(state: .no, source: .code, quote: nil) }
        results[concept.relevanceCheck.id] = CheckResult(state: .yes, source: .code, quote: nil)
    }

    /// True when every sentence of `words` is, word for word, a whole sentence of the card.
    static func isFromBook(_ words: String, passage: String) -> Bool {
        func sentences(_ text: String) -> [String] {
            let tokenizer = NLTokenizer(unit: .sentence)
            tokenizer.string = text
            return tokenizer.tokens(for: text.startIndex..<text.endIndex).map { ModelGrader.normalise(String(text[$0])) }
                .filter { !$0.isEmpty }
        }
        let said = sentences(words), book = Set(sentences(passage))
        return !said.isEmpty && said.allSatisfy(book.contains)
    }

    /// True when a key point this misconception is bound to has a check whose genuine proof quote is the same words.
    /// True when the statement names no person, place or organisation, or the learner's words mention at least one of
    /// those it names. The two-sided check has accepted a sentence about "coming together federations" as the claim
    /// that India is one (docs/MODEL_REPORT.md 8s).
    static func mentionsNames(of statement: String, in transcript: String) -> Bool {
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = statement
        var names: [String] = []
        tagger.enumerateTags(in: statement.startIndex..<statement.endIndex, unit: .word, scheme: .nameType,
                             options: [.omitPunctuation, .omitWhitespace, .joinNames]) { tag, range in
            if let tag, [NLTag.personalName, .placeName, .organizationName].contains(tag) { names.append(String(statement[range])) }
            return true
        }
        return names.isEmpty || names.contains { transcript.localizedCaseInsensitiveContains($0) }
    }

    private static func sharesQuoteWithProvenKeyPoint(_ id: String, quote: String, concept: CompiledConcept,
                                                     verdicts: [String: QuoteVerdict]) -> Bool {
        guard let misconception = concept.misconceptions.first(where: { $0.checkId == id }) else { return false }
        let mine = ModelGrader.normalise(quote)
        for keyPoint in concept.keyPoints where misconception.keyPointIds.contains(keyPoint.id) {
            for check in keyPoint.checks {
                if case .genuine(let other)? = verdicts[check.id], ModelGrader.normalise(other) == mine { return true }
            }
        }
        return false
    }

    /// Asks for the student's exact words behind each check, in batches of up to six per group, all in
    /// parallel within the budget. A batch that fails or runs out of time is left out and logged.
    private func quotes(for groups: [(label: String, checks: [GradableCheck])], transcript: String,
                        deadline: ContinuousClock.Instant, log: inout GradingLog) async -> [String: QuoteVerdict] {
        let grader = ModelGrader(transport: transport, context: self.context, scored: settings.scoredScreening, partialCounts: settings.scoredPartialCounts)
        let minimumWords = settings.minimumQuoteWords
        let jobs = groups.flatMap { chunked($0.checks, style: .screening, label: $0.label) }
        var verdicts: [String: QuoteVerdict] = [:]
        await withTaskGroup(of: (verdicts: [String: QuoteVerdict], failure: String?).self) { group in
            for job in jobs {
                group.addTask {
                    let remaining = Self.seconds(until: deadline)
                    guard remaining > 0 else { return ([:], "\(job.label): skipped, time budget spent") }
                    do {
                        return (try await Self.withTimeout(remaining) {
                            try await grader.prove(job.checks, transcript: transcript, minimumWords: minimumWords)
                        }, nil)
                    } catch {
                        return ([:], "\(job.label): \(error)")
                    }
                }
            }
            for await batch in group {
                verdicts.merge(batch.verdicts) { _, new in new }
                if let failure = batch.failure { log.failedBatches.append(failure) }
            }
        }
        log.modelCalls += jobs.count

        // The model sometimes answers NONE (or leaves a line out) for one check of a batch although the answer
        // plainly states it (Milestone 6 dry run: "power is split between the top level and the lower levels").
        // Ask for those quotes once more, one check per call; the quote still has to be genuine and confirmed.
        let again = groups.flatMap(\.checks).filter { verdicts[$0.id] == QuoteVerdict.none || verdicts[$0.id] == .unparsed }
        if !again.isEmpty {
            var recovered: [String: QuoteVerdict] = [:]
            await withTaskGroup(of: [String: QuoteVerdict].self) { group in
                for check in again {
                    group.addTask {
                        let remaining = Self.seconds(until: deadline)
                        guard remaining > 0 else { return [:] }
                        return (try? await Self.withTimeout(remaining) {
                            try await grader.prove([check], transcript: transcript, minimumWords: minimumWords)
                        }) ?? [:]
                    }
                }
                for await single in group { recovered.merge(single) { _, new in new } }
            }
            log.modelCalls += again.count
            for (id, verdict) in recovered {
                // A reply that could be read at last replaces one that could not, so a quote with a word changed goes on to the next step
                if case .genuine = verdict { verdicts[id] = verdict } else if verdicts[id] == .unparsed { verdicts[id] = verdict }
            }
        }

        // A quote the model changed, merged or cut down (rejected as invented or copied from the criterion), or a bare list of terms, is
        // asked for once more by naming the numbered piece of the answer. The quote is then the student's own text, so it stays genuine
        // by construction; it still needs a finite verb here and the in-context confirmation afterwards. Misconception quotes are left
        // out: this only helps a student, it never makes an accusation easier.
        if settings.segmentQuoteRetry, Self.seconds(until: deadline) >= 0.2 * settings.totalSeconds {
            let eligible = groups.filter { $0.label != "proof-misconception" && $0.label != "rejection" }.flatMap(\.checks)
            let retry = eligible.filter { check in
                switch verdicts[check.id] {
                case .invented?, .copiedCriterion?: return true
                case .genuine(let quote)?: return !CodeGrader.hasFiniteVerb(quote)
                default: return false
                }
            }
            if !retry.isEmpty {
                log.quoteRetried += retry.map(\.id)
                let retryJobs = chunked(retry, style: .screening, label: "quote-pieces")
                var picked: [String: QuoteVerdict] = [:]
                await withTaskGroup(of: [String: QuoteVerdict].self) { group in
                    for job in retryJobs {
                        group.addTask {
                            let remaining = Self.seconds(until: deadline)
                            guard remaining > 0 else { return [:] }
                            return (try? await Self.withTimeout(remaining) {
                                try await grader.pickSegments(job.checks, transcript: transcript, minimumWords: minimumWords)
                            }) ?? [:]
                        }
                    }
                    for await batch in group { picked.merge(batch) { _, new in new } }
                }
                log.modelCalls += retryJobs.count
                for (id, verdict) in picked {
                    if case .genuine(let quote) = verdict, CodeGrader.hasFiniteVerb(quote) {
                        verdicts[id] = verdict
                        log.quoteRecovered.append(id)
                    }
                }
            }
        }
        return verdicts
    }

    /// A sentence with more words than this is speech that never stopped, not one statement.
    static let longSentenceWords = 35

    /// Reads each text on its own (a misconception's bare quote, or a mastery quote with its neighbouring
    /// sentences) and keeps the checks that text alone states. A check listed in `sides` is a misconception: it is kept
    /// only if the model, choosing between the wrong idea and the correct one, picks the wrong one.
    /// A check in `askByName` that is turned down is asked once more under a name that says what it is about ("chk_hooke_cork"
    /// instead of "chk_g8s2_t1c1_1_1"). Asked so, the model accepts right quotes it had refused, but also sentences about a
    /// neighbouring point, so the caller lists only quotes that fit no other point of the card better.
    private func confirm(_ pairs: [(GradableCheck, String, BatchStyle)], sides: [String: (wrong: String, fix: String)] = [:],
                         quoted: [String: String] = [:], askByName: Set<String> = [], deadline: ContinuousClock.Instant, log: inout GradingLog) async -> Set<String> {
        guard !pairs.isEmpty else { return [] }
        let grader = ModelGrader(transport: transport, context: self.context, scored: settings.scoredScreening, partialCounts: settings.scoredPartialCounts)
        var confirmed: Set<String> = []
        let bothOrders = settings.confirmMisconceptionBothOrders
        await withTaskGroup(of: String?.self) { group in
            for (check, quote, style) in pairs {
                let side = sides[check.id]
                group.addTask {
                    let remaining = Self.seconds(until: deadline)
                    if let side {
                        guard remaining > 0, let wrongSide = try? await Self.withTimeout(remaining, {
                            try await grader.takesWrongSide(quote, wrong: side.wrong, fix: side.fix, bothOrders: bothOrders)
                        }), wrongSide else { return nil }
                        // Choosing between two statements leans to the one with the answer's words in it: "the lens
                        // provides finer focusing" was taken for "the lens does most of the refraction". A quote that can
                        // be true together with the correct idea, asked in both orders, is not the wrong idea. A question
                        // that fails leaves the flag standing.
                        if (try? await Self.withTimeout(max(1, Self.seconds(until: deadline)), {
                            try await grader.fitsWith(quote, correct: side.fix)
                        })) == true { return nil }
                        return check.id
                    }
                    guard remaining > 0, let result = try? await Self.withTimeout(remaining, {
                        try await grader.grade([check], style: style, answers: [quote])
                    }) else { return nil }
                    if result[check.id]?.state == .yes { return check.id }
                    // Given several sentences at once the model says no to what one of them states outright ("There are
                    // three cropping seasons, called kharif, rabi and zaid" for "names rabi"). The sentence nearest the
                    // criterion is asked alone; the same yes is needed.
                    // An answer typed without full stops is one long sentence, so the words the model copied are asked alone instead,
                    // then with a few words on each side.
                    let bySentence = CodeGrader.nearestSentence(in: quote, to: check.criterion)
                    // The same when the nearest sentence is a run of speech as long as a whole answer.
                    let isOneRun = (bySentence?.split(separator: " ").count ?? .max) > Self.longSentenceWords
                    let copied = isOneRun ? quoted[check.id].flatMap {
                        CodeGrader.hasFiniteVerb($0) && ModelGrader.normalise($0) != ModelGrader.normalise(quote) ? $0 : nil
                    } : nil
                    let nearest = bySentence ?? copied
                    let around = copied.flatMap { ModelGrader.widened($0, in: quote) }
                    func states(_ asked: GradableCheck, _ text: String) async -> Bool {
                        let left = Self.seconds(until: deadline)
                        guard left > 0 else { return false }
                        return (try? await Self.withTimeout(left) {
                            try await grader.grade([asked], style: style, answers: [text])
                        })?[asked.id]?.state == .yes
                    }
                    if let nearest, await states(check, nearest) { return check.id }
                    if bySentence != nil, let copied, await states(check, copied) { return check.id }
                    if let around, await states(check, around) { return check.id }
                    guard askByName.contains(check.id) else { return nil }
                    let named = GradableCheck(id: ShortIDs.name(for: check.id, criterion: check.criterion), criterion: check.criterion,
                                              kind: check.kind, lexical: check.lexical, evidence: check.evidence)
                    if await states(named, quote) { return check.id }
                    if let nearest, await states(named, nearest) { return check.id }
                    return nil
                }
            }
            for await id in group { if let id { confirmed.insert(id) } }
        }
        log.modelCalls += pairs.count
        return confirmed
    }

    // MARK: - Helpers

    /// Every check the model can grade for this concept, keyed by ID.
    static func catalog(_ concept: CompiledConcept) -> [String: GradableCheck] {
        var catalog: [String: GradableCheck] = [:]
        let relevance = concept.relevanceCheck
        catalog[relevance.id] = GradableCheck(id: relevance.id, criterion: relevance.criterion, kind: .relevance, lexical: .never, evidence: [])
        for keyPoint in concept.keyPoints {
            for check in keyPoint.checks {
                // The evidence phrases the check itself names; otherwise all of its keyPoint's.
                let criterionTokens = LexicalGrader.tokenize(check.criterion)
                let named = keyPoint.requiredEvidence.filter { phrase in
                    let words = LexicalGrader.tokenize(phrase)
                    return !words.isEmpty && words.count <= criterionTokens.count
                        && (0...(criterionTokens.count - words.count)).contains { Array(criterionTokens[$0..<$0 + words.count]) == words }
                }
                catalog[check.id] = GradableCheck(id: check.id, criterion: check.criterion, kind: .keyPoint, lexical: check.lexical,
                                                  evidence: named.isEmpty ? keyPoint.requiredEvidence : named,
                                                  phrasings: check.acceptedPhrasings ?? [])
            }
        }
        for link in concept.causeLinks {
            catalog[link.id] = GradableCheck(id: link.id, criterion: link.criterion, kind: .causeLink, lexical: .never, evidence: [])
        }
        for misconception in concept.misconceptions {
            catalog[misconception.checkId] = GradableCheck(id: misconception.checkId, criterion: misconception.checkCriterion,
                                                           kind: .misconception, lexical: .never, evidence: [])
        }
        return catalog
    }

    static func seconds(since start: ContinuousClock.Instant) -> Double {
        let duration = ContinuousClock.now - start
        return Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
    }

    static func seconds(until deadline: ContinuousClock.Instant) -> Double {
        -seconds(since: deadline)
    }

    /// Returns at the time limit even if the operation ignores cancellation; its late result is dropped.
    static func withTimeout<T: Sendable>(_ seconds: Double, _ operation: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<T, Error>) in
            let once = ResumeOnce(continuation)
            let work = Task { try await operation() }
            let timer = Task {
                try? await Task.sleep(for: .seconds(seconds))
                guard !Task.isCancelled else { return }
                work.cancel()
                once.resume(.failure(TransportError.timeout))
            }
            Task {
                do {
                    let value = try await work.value
                    timer.cancel()
                    once.resume(.success(value))
                } catch {
                    timer.cancel()
                    once.resume(.failure(error))
                }
            }
        }
    }
}

/// Resumes a continuation exactly once, whichever of the work or the timer finishes first.
nonisolated private final class ResumeOnce<T: Sendable>: Sendable {
    private let resumed = OSAllocatedUnfairLock(initialState: false)
    private let continuation: CheckedContinuation<T, Error>

    init(_ continuation: CheckedContinuation<T, Error>) {
        self.continuation = continuation
    }

    func resume(_ result: Result<T, Error>) {
        let first = resumed.withLock { done -> Bool in
            if done { return false }
            done = true
            return true
        }
        if first { continuation.resume(with: result) }
    }
}
