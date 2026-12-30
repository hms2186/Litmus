//
//  FeedbackViewModel.swift
//  Feynman Tutor Engine - Layer 5 (Presentation)
//
//  Topics from compiled v4.1 chapters are graded by the architecture v4.0 engine: Phase 2 sorting,
//  the attempt state machine, GradingCoordinator, then SwiftData progress. All 961 listed concepts
//  are compiled, so this is the only grading path.
//

import Foundation
import Combine
import SwiftData
import FoundationModels

@MainActor
final class FeedbackViewModel: ObservableObject {

    @Published private(set) var isEvaluating = false

    // MARK: Engine path

    /// True while the current topic is graded by the engine.
    @Published private(set) var engineTopicActive = false
    @Published private(set) var machine = AttemptMachine()
    @Published private(set) var decision: Decision?
    @Published private(set) var lastLog: GradingLog?
    /// A background re-grade found a problem with a saved answer for the current concept.
    @Published private(set) var reviewCard: ReviewCardInfo?
    /// A saved answer could not be re-graded: ask a quick live review question.
    @Published private(set) var revisitPending = false

    /// Set by the view, so finished attempts can be saved.
    var modelContext: ModelContext?
    let transport: any ModelTransport

    private var activeEntry: CompiledCurriculumStore.Entry?
    private var lastGrading: GradingOutcome?
    private var attemptId = UUID()
    private var evaluationTask: Task<Void, Never>?

    init(transport: (any ModelTransport)? = nil) {
        self.transport = transport ?? makeDefaultModelTransport()
    }

    /// The student's own answers of the current attempt (Answer 1, then any follow-ups), for quoting their words on the review.
    var attemptAnswers: [String] { lastGrading?.answers ?? [] }
    /// Where the learner stands on every idea of the topic, over all the answers of this attempt.
    var lessonPoints: LessonPoints? {
        guard let concept = activeConcept, let graded = lastGrading else { return nil }
        return LessonPoints.make(concept, results: graded.results, outcomes: graded.decision.keyPointOutcomes)
    }
    /// The compiled concept the attempt is graded against.
    var activeConcept: CompiledConcept? { activeEntry?.concept }
    /// The chapter's checks on how an answer is written, which are not ideas of the topic.
    var activeArticulationCriteria: [String] { activeEntry?.chapter.articulationChecks.map(\.criterion) ?? [] }

    func isEngineTopic(_ topic: NCERTTopic) -> Bool {
        CompiledCurriculumStore.shared.entry(forLabel: topic.title) != nil
    }

    /// Loads what the current concept needs before the student answers: a review card or revisit
    /// flag from earlier work, and the recogniser's vocabulary hints.
    /// Loads the on-device model before the first answer. On the iPad the first grading call of a session was timing out
    /// ("a[0]: timeout, topic[0]: timeout" in the log, 19.9 s) while the model loaded; the student is still choosing or
    /// speaking at this point, so the load costs nothing.
    private static var warmed = false
    private func warmModel() {
        guard !Self.warmed, transport.isReady else { return }
        Self.warmed = true
        let model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
        LanguageModelSession(model: model, instructions: GradingPrompts.roleLine).prewarm()
    }

    func prepare(topic: NCERTTopic) {
        warmModel()
        reviewCard = nil
        revisitPending = false
        guard let entry = CompiledCurriculumStore.shared.entry(forLabel: topic.title), let modelContext else { return }
        let conceptId = entry.concept.conceptId
        // Not shown as a pop-up: the review screen offers it only if the new answer is not right
        if let record = ProvisionalMaintenance.reviewCard(for: conceptId, in: modelContext) {
            reviewCard = ReviewCardInfo(conceptLabel: entry.concept.label, answeredOn: record.createdAt,
                                        transcripts: record.transcripts, notes: record.reviewNotes,
                                        outcome: record.regradeOutcome ?? "")
        }
        let progress = try? modelContext.fetch(FetchDescriptor<ConceptProgress>(predicate: #Predicate { $0.conceptId == conceptId })).first
        revisitPending = progress?.pendingRevisit == true
    }

    /// The new answer has been checked, so the earlier one has had its say: the stored transcript is deleted, and the
    /// card stays in memory for the review screen that is open.
    func retireStoredReviewCard(topic: NCERTTopic) {
        guard let entry = CompiledCurriculumStore.shared.entry(forLabel: topic.title), let modelContext,
              let record = ProvisionalMaintenance.reviewCard(for: entry.concept.conceptId, in: modelContext) else { return }
        ProvisionalMaintenance.dismissReviewCard(record, in: modelContext)
    }

    /// The review card has been read: its stored transcript is deleted.
    func dismissReviewCard(topic: NCERTTopic) {
        guard let entry = CompiledCurriculumStore.shared.entry(forLabel: topic.title), let modelContext,
              let record = ProvisionalMaintenance.reviewCard(for: entry.concept.conceptId, in: modelContext) else {
            reviewCard = nil
            return
        }
        ProvisionalMaintenance.dismissReviewCard(record, in: modelContext)
        reviewCard = nil
    }

    /// Chapter terms, and the names and key nouns of this concept, to prime speech recognition.
    func speechHints(for topic: NCERTTopic) -> [String] {
        guard let entry = CompiledCurriculumStore.shared.entry(forLabel: topic.title) else { return [] }
        // The concept's accepted examples reach the topic as its application anchors
        return SpeechNormalizer.hints(vocabulary: entry.chapter.chapterVocabulary,
                                      evidence: entry.concept.keyPoints.flatMap(\.requiredEvidence),
                                      examples: topic.parakh.anchors)
    }

    /// `confidence`: mean speech confidence of the final results, nil for typed answers.
    func evaluate(_ text: String, topic: NCERTTopic, confidence: Double? = nil) {
        if let entry = CompiledCurriculumStore.shared.entry(forLabel: topic.title) {
            evaluateWithEngine(text, entry: entry, confidence: confidence)
            return
        }
        // Every topic the app lists has a compiled entry; one without it is not graded
        engineTopicActive = false
        evaluationTask?.cancel()
        isEvaluating = false
    }

    func reset() {
        evaluationTask?.cancel()
        evaluationTask = nil
        isEvaluating = false
        GradingActivity.isGrading = false
        machine.handle(.reset)
        decision = nil
        lastGrading = nil
        lastLog = nil
        activeEntry = nil
        engineTopicActive = false
    }

    private func evaluateWithEngine(_ text: String, entry: CompiledCurriculumStore.Entry, confidence: Double?) {
        if activeEntry?.concept.conceptId != entry.concept.conceptId {
            reset()
            activeEntry = entry
        }
        engineTopicActive = true
        // A spoken answer carries hesitations and words the recogniser misheard; typed text is left exactly as typed
        let heard = text
        let vocabulary = entry.chapter.chapterVocabulary
        let text = confidence == nil ? text
            : TranscriptCleaner.clean(SpeechNormalizer.normalize(text, concept: entry.concept, vocabulary: vocabulary),
                                      concept: entry.concept, vocabulary: vocabulary)
        #if DEBUG
        print("🗣️ [Answer] \(confidence == nil ? "typed" : "spoken, confidence \(String(format: "%.2f", confidence ?? 0))") | \(heard.split(whereSeparator: { $0.isWhitespace }).count) words")
        print("🗣️ [Answer] model ready: \(transport.isReady)")
        print("🗣️ [Answer] model availability: \(SystemLanguageModel.default.availability)")
        print("🗣️ [Answer] heard:   \(heard)")
        if text != heard { print("🗣️ [Answer] cleaned: \(text)") }
        #endif
        let sorting = AnswerSorter.sort(text, confidence: confidence, concept: entry.concept, vocabulary: entry.chapter.chapterVocabulary)
        machine.handle(.submit(sorting))
        guard case .grading(let followUp) = machine.state else { return }

        let previous = followUp ? lastGrading : nil
        if previous == nil {
            attemptId = UUID()
            lastGrading = nil
        }
        decision = nil
        isEvaluating = true
        GradingActivity.isGrading = true
        // Until the drift check has passed on this OS build, the best outcome is Likely mastered.
        let coordinator = GradingCoordinator(transport: transport,
                                             settings: GradingSettings(provisionalOnly: DriftMonitor.shared.provisionalOnly()))
        evaluationTask = Task {
            let graded: GradingResult
            if let previous {
                graded = await coordinator.gradeFollowUp(answer: text, previous: previous, concept: entry.concept, chapter: entry.chapter, spoken: confidence != nil)
            } else {
                graded = await coordinator.grade(answer: text, concept: entry.concept, chapter: entry.chapter, spoken: confidence != nil)
            }
            guard !Task.isCancelled else { return }
            isEvaluating = false
            GradingActivity.isGrading = false
            switch graded {
            case .blocked:
                lastGrading = nil
                machine.handle(.graded(nil))
            case .graded(let outcome):
                lastGrading = outcome
                decision = outcome.decision
                lastLog = outcome.log
                machine.handle(.graded(outcome.decision.outcome))
                #if DEBUG
                print("🧪 [Engine] \(entry.concept.conceptId) round \(outcome.answers.count): \(outcome.decision.outcome) | model ready \(transport.isReady) | "
                      + "\(outcome.log.modelCalls) calls, \(String(format: "%.1f", outcome.log.seconds)) s, failed \(outcome.log.failedBatches) | "
                      + outcome.decision.trace.joined(separator: " | "))
                #endif
                if let modelContext {
                    ProgressRecorder.record(outcome, concept: entry.concept, schemaRevision: entry.chapter.schemaRevision,
                                            attemptId: attemptId, in: modelContext)
                }
            }
        }
    }

    /// The Radio Box line before the first answer when there is earlier work to revisit.
    func reviewPrompt(for topic: NCERTTopic) -> String? {
        guard let entry = CompiledCurriculumStore.shared.entry(forLabel: topic.title) else { return nil }
        // An earlier answer is not on screen yet (the review screen offers it if this one is not right), so the line
        // does not say it is
        if reviewCard != nil || revisitPending {
            return "Let's quickly revisit \(entry.concept.label). \(entry.concept.probe)"
        }
        return nil
    }

    // MARK: What Aarushi says

    var isSuccess: Bool {
        if case .finished(let outcome) = machine.state {
            return outcome == .mastered || outcome == .likelyMastered
        }
        return false
    }

    /// Why this device cannot check answers in the student's own words, in Aarushi's voice (nil: it can). Without the on-device
    /// model only the textbook's own wording passes, so the student is told instead of just being marked short.
    var modelUnavailableNote: String? {
        guard !transport.isReady else { return nil }
        #if canImport(FoundationModels)
        guard case .unavailable(let reason) = SystemLanguageModel.default.availability else { return nil }
        switch reason {
        case .appleIntelligenceNotEnabled: return "Turn on Apple Intelligence in Settings so I can check your own words."
        case .modelNotReady: return "Apple Intelligence is still downloading, so I can't check your own words yet."
        default: return "This device doesn't support Apple Intelligence, so I can't check your own words."
        }
        #else
        return nil
        #endif
    }

    /// The Radio Box line for the engine path. Before an answer and after one that did not pass, a device that cannot
    /// check free wording says so.
    var radioPrompt: String {
        switch machine.state {
        case .ready, .finished, .awaitingFollowUp:
            // After the line itself, so the question to answer is never the part that has to be scrolled to
            if !isSuccess, let note = modelUnavailableNote { return enginePrompt + " " + note }
        default: break
        }
        return enginePrompt
    }

    private var enginePrompt: String {
        let concept = activeEntry?.concept
        switch machine.state {
        case .ready:
            if reviewCard != nil || revisitPending {
                return "Let's quickly revisit \(concept?.label ?? "this concept"). \(concept?.probe ?? "")"
            }
            return concept?.probe ?? ""
        case .reprompt(let reason, _):
            let line: String
            switch reason {
            case .empty: line = "I didn't catch that. Please speak up."
            case .unintelligible: line = "Could you repeat that clearly?"
            case .dontKnow: line = "That's okay. Here's a hint: \(OwnWords.shown(concept?.hint ?? ""))"
            case .tooShort: line = "Can you say a bit more?"
            }
            return machine.offerKeyboard ? line + " You can also type your answer." : line
        case .grading:
            return "Checking your explanation…"
        case .awaitingFollowUp:
            return OwnWords.shown(decision?.report.followUp ?? concept?.hint ?? "")
        case .correcting:
            return "Let's fix one idea. Try explaining it again."
        case .offTopic:
            return "I couldn't match that to this topic. Try its key words. \(concept?.probe ?? "")"
        case .blocked:
            return "Let's get back to \(concept?.label ?? "the topic"). \(concept?.probe ?? "")"
        case .finished(let outcome):
            switch outcome {
            case .mastered: return "Brilliant! You've got it."
            case .likelyMastered: return "That looks right. I'll double-check it when the AI tutor is ready."
            case .partial(let almostThere): return almostThere ? "Almost there!" : "Good start. Here's what's missing."
            case .notYet: return "Let's try that again."
            case .notGradable: return "I can't check this topic right now."
            default: return ""
            }
        }
    }
}

/// What a review card shows: the student's own earlier words beside what to fix.
struct ReviewCardInfo: Equatable {
    let conceptLabel: String
    let answeredOn: Date
    let transcripts: [String]
    let notes: [String]
    let outcome: String
}

