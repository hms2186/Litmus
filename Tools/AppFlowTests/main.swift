//
//  App-flow tests for Milestone 4. Compiled with the app's own CompiledCurriculumStore.swift,
//  AttemptMachine.swift, ProgressStore.swift and the grading files by Tools/run_app_flow_tests.sh.
//
//  1. The store loads the compiled chapters and refuses unsupported ones.
//  2. Phase 2 answer sorting.
//  3. Every attempt-state transition.
//  4. Progress is saved only as EvaluationOutcome allows (in-memory SwiftData).
//  5. Whole journeys, driven the way FeedbackViewModel drives them.
//

import Foundation
import SwiftData
import os

var failures: [String] = []
var checksRun = 0

func expect(_ condition: Bool, _ name: String, _ detail: @autoclosure () -> String = "") {
    checksRun += 1
    if !condition { failures.append("\(name)\(detail().isEmpty ? "" : ": " + detail())") }
}

let compiledDir = URL(fileURLWithPath: CommandLine.arguments[1])
let compiledURLs = ((FileManager.default.enumerator(at: compiledDir, includingPropertiesForKeys: nil)?.allObjects as? [URL]) ?? [])
    .filter { $0.lastPathComponent.hasSuffix(".compiled.json") }

// MARK: - 1. Store

let store = CompiledCurriculumStore(urls: compiledURLs)
// Counted from the files: the number of concepts grows as chapters are added (it was a fixed 718 and went stale)
let expectedConcepts = try compiledURLs.reduce(0) { $0 + (try JSONDecoder().decode(CompiledChapter.self, from: Data(contentsOf: $1)).concepts.count) }
expect(store.refused.isEmpty && store.entriesById.count == expectedConcepts && store.entriesByLabel.count == expectedConcepts,
       "S1 loads all compiled concepts", "\(store.entriesById.count) by id, \(store.entriesByLabel.count) by label, refused \(store.refused)")
let moneyEntry = store.entry(forLabel: "Money as a Medium of Exchange")
expect(moneyEntry?.concept.conceptId == "eco10_ch3_t1_c1" && moneyEntry?.chapter.subject == "Economics", "S2 lookup by label")

let tempDir = FileManager.default.temporaryDirectory.appending(path: "litmus-store-test-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
var future = try String(contentsOf: compiledURLs.first { $0.lastPathComponent.contains("Economics_10_ch3") }!, encoding: .utf8)
future = future.replacingOccurrences(of: "\"compilerVersion\": \"1.0.0\"", with: "\"compilerVersion\": \"2.0.0\"")
let futureURL = tempDir.appending(path: "ncert_future.compiled.json")
try future.write(to: futureURL, atomically: true, encoding: .utf8)
let brokenURL = tempDir.appending(path: "ncert_broken.compiled.json")
try "{ not json".write(to: brokenURL, atomically: true, encoding: .utf8)
let strict = CompiledCurriculumStore(urls: [futureURL, brokenURL])
expect(strict.entriesById.isEmpty && strict.refused.count == 2 && strict.refused.contains { $0.reason.contains("2.0.0") },
       "S3 refuses unsupported or unreadable files", "\(strict.refused)")

// MARK: - 2. Answer sorting

let money = moneyEntry!.concept
let economics3 = moneyEntry!.chapter
func sort(_ text: String, confidence: Double? = nil) -> AnswerSorting {
    AnswerSorter.sort(text, confidence: confidence, concept: money, vocabulary: economics3.chapterVocabulary)
}
expect(sort("   ") == .notGradable(.empty), "A1 empty")
expect(sort("Money is used to buy things in a market", confidence: 0.2) == .notGradable(.unintelligible), "A2 low confidence")
expect(sort("I don't know") == .notGradable(.dontKnow) && sort("no idea really") == .notGradable(.dontKnow), "A3 don't know")
expect(sort("it is good") == .notGradable(.tooShort), "A4 short with no matching words")
if case .gradable = sort("double coincidence of wants") { expect(true, "A5") } else { expect(false, "A5 short but with chapter words", "\(sort("double coincidence of wants"))") }
if case .gradable(let overlap) = sort("People swap things they have for things they want from other people.") {
    expect(overlap >= 0, "A6 long answer without chapter words is still graded")
} else {
    expect(false, "A6 long answer without chapter words is still graded")
}
expect(sort("I don't know much, but money lets a shoe maker sell shoes to anyone and buy wheat from anyone else.") != .notGradable(.dontKnow),
       "A7 'I don't know' inside a real answer is not a don't-know")

// MARK: - 3. State machine

var machine = AttemptMachine()
machine.handle(.submit(.notGradable(.tooShort)))
expect(machine.state == .reprompt(.tooShort, followUpPending: false) && !machine.offerKeyboard, "M1 re-prompt")
machine.handle(.submit(.notGradable(.empty)))
expect(machine.offerKeyboard, "M2 keyboard offered after two re-prompts")
machine.handle(.submit(.gradable(keywordOverlap: 2)))
expect(machine.state == .grading(followUp: false) && machine.consecutiveReprompts == 0, "M3 grading a first answer")
machine.handle(.submit(.gradable(keywordOverlap: 2)))
expect(machine.state == .grading(followUp: false), "M4 a second submit while grading is ignored")
machine.handle(.graded(.needsClarification(targetCheckId: "x")))
expect(machine.state == .awaitingFollowUp(targetCheckId: "x") && machine.nextAnswerIsFollowUp, "M5 clarification")
machine.handle(.submit(.notGradable(.empty)))
expect(machine.state == .reprompt(.empty, followUpPending: true) && machine.nextAnswerIsFollowUp, "M6 a re-prompt keeps the follow-up pending")
machine.handle(.submit(.gradable(keywordOverlap: 0)))
expect(machine.state == .grading(followUp: true), "M7 the next answer is graded as a follow-up")
machine.handle(.graded(.partial(almostThere: true)))
expect(machine.state == .finished(.partial(almostThere: true)) && !machine.nextAnswerIsFollowUp, "M8 finished")
machine.handle(.submit(.gradable(keywordOverlap: 1)))
expect(machine.state == .grading(followUp: false), "M9 after a final outcome the next answer starts fresh")
machine.handle(.graded(.needsCorrection))
expect(machine.state == .correcting && machine.nextAnswerIsFollowUp, "M10 a correction retry continues the attempt")
machine.handle(.submit(.gradable(keywordOverlap: 1)))
machine.handle(.graded(nil))
expect(machine.state == .blocked && !machine.nextAnswerIsFollowUp, "M11 guardrail refusal: not graded, next answer fresh")
machine.handle(.submit(.gradable(keywordOverlap: 1)))
machine.handle(.graded(.offTopic))
expect(machine.state == .offTopic && !machine.nextAnswerIsFollowUp, "M12 off-topic redirect")
machine.handle(.submit(.gradable(keywordOverlap: 1)))
machine.handle(.reset)
machine.handle(.graded(.mastered))
expect(machine.state == .ready, "M13 a late result after leaving the concept is dropped")

// MARK: - Fixture transport (as in the grader tests)

nonisolated enum FixtureStyle: Sendable { case screening, topic, comparison, proof }
nonisolated func fixtureStyle(_ instructions: String) -> FixtureStyle {
    if instructions.contains("You copy evidence") { return .proof }
    if instructions.contains("You compare") { return .comparison }
    if instructions.contains("You read") { return .topic }
    return .screening
}
nonisolated func fixtureIds(_ prompt: String) -> [String] {
    prompt.split(separator: "\n").compactMap { line in
        guard let colon = line.firstIndex(of: ":") else { return nil }
        let id = line[..<colon]
        return !id.isEmpty && id != "IMPORTANT" && id.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" } && id.first!.isLetter ? String(id) : nil
    }
}
/// `truth` returns nil to leave an ID out of the reply.
nonisolated struct FixtureTransport: ModelTransport {
    let truth: @Sendable (String) -> Bool?
    let quote: @Sendable (String) -> String
    var isReady: Bool { true }
    func respond(instructions: String, prompt: String, maximumTokens: Int) async throws -> String {
        let ids = fixtureIds(prompt)
        if fixtureStyle(instructions) == .proof { return ids.map { "\($0): \(quote($0))" }.joined(separator: "\n") }
        return "{" + ids.compactMap { id in truth(id).map { "\"\(id)\": \($0)" } }.joined(separator: ", ") + "}"
    }
}

let dcw = "chk_eco3_double_coincidence"
let moe = "chk_eco3_medium_of_exchange"
let goodAnswer = "A shoe maker who wants wheat has to find a farmer who has wheat and also wants shoes. Both must want what the other has. With money, the shoe maker sells shoes to anyone for money and then buys wheat from anyone, so he no longer needs that exact match."
let quotes = [dcw: "Both must want what the other has", moe: "so he no longer needs that exact match"]
let fast = GradingSettings(perBatchSeconds: 0.5, totalSeconds: 2.0)

func coordinator(_ truth: @escaping @Sendable (String) -> Bool?) -> GradingCoordinator {
    GradingCoordinator(transport: FixtureTransport(truth: truth, quote: { quotes[$0] ?? "NONE" }), settings: fast)
}
func graded(_ result: GradingResult) -> GradingOutcome? {
    if case .graded(let outcome) = result { return outcome }
    return nil
}

// MARK: - 4. Progress

let container = try ModelContainer(for: ConceptProgress.self, AttemptRecord.self, ProvisionalRecord.self,
                                   configurations: ModelConfiguration(isStoredInMemoryOnly: true))
let context = ModelContext(container)
func progress(_ id: String) -> ConceptProgress? {
    try? context.fetch(FetchDescriptor<ConceptProgress>(predicate: #Predicate { $0.conceptId == id })).first
}
func provisionalCount(_ id: String) -> Int {
    (try? context.fetchCount(FetchDescriptor<ProvisionalRecord>(predicate: #Predicate { $0.conceptId == id }))) ?? -1
}
func attemptCount() -> Int { (try? context.fetchCount(FetchDescriptor<AttemptRecord>())) ?? -1 }

// Likely mastered: saved as provisional, with the transcript.
let likely = graded(await coordinator({ id in id != "chk_relevance" ? !id.hasPrefix("mchk_") : true }).grade(answer: goodAnswer, concept: money, chapter: economics3))
let likelyAsProvisional: GradingOutcome? = likely.map { outcome in
    // Simulate an unassessed misconception: the rules then give Likely mastered.
    var results = outcome.results
    results["mchk_misc_eco3_barter_needs_money"] = CheckResult(state: .uncertain, source: .lexical)
    let decision = RuleEngine.decide(money, results: results, context: outcome.context, articulationChecks: economics3.articulationChecks)
    return GradingOutcome(answers: outcome.answers, results: results, context: outcome.context, decision: decision, events: [], log: outcome.log)
}
expect(likelyAsProvisional?.decision.outcome == .likelyMastered, "P0 setup", "\(String(describing: likelyAsProvisional?.decision.outcome))")
if let likelyAsProvisional {
    expect(ProgressRecorder.record(likelyAsProvisional, concept: money, schemaRevision: 1, attemptId: UUID(), in: context), "P1 likely mastered is saved")
    let saved = progress(money.conceptId)
    let record = try? context.fetch(FetchDescriptor<ProvisionalRecord>()).first
    expect(saved?.status == "likelyMastered" && saved?.isProvisional == true && saved?.everMastered == false
           && record?.transcripts == [goodAnswer] && record?.conceptHash == money.conceptHash,
           "P2 provisional progress and record", "\(String(describing: saved?.status)) \(String(describing: record?.transcripts))")
}

// Mastered: confirmed, and the earlier provisional record (with its transcript) is deleted.
if let mastered = likely, mastered.decision.outcome == .mastered {
    ProgressRecorder.record(mastered, concept: money, schemaRevision: 1, attemptId: UUID(), in: context)
    let saved = progress(money.conceptId)
    expect(saved?.status == "mastered" && saved?.isProvisional == false && saved?.everMastered == true && saved?.attempts == 2
           && provisionalCount(money.conceptId) == 0, "P3 mastered supersedes provisional", "\(String(describing: saved?.status))")
} else {
    expect(false, "P3 mastered supersedes provisional", "fixture did not produce Mastered: \(String(describing: likely?.decision.trace))")
}

// Needs clarification and off-topic are not saved.
let attemptsBefore = attemptCount()
let open = graded(await coordinator({ id in id == moe ? nil : !id.hasPrefix("mchk_") }).grade(answer: goodAnswer, concept: money, chapter: economics3))
if let open {
    expect(open.decision.outcome == .needsClarification(targetCheckId: moe), "P4 setup", "\(open.decision.outcome)")
    expect(!ProgressRecorder.record(open, concept: money, schemaRevision: 1, attemptId: UUID(), in: context)
           && attemptCount() == attemptsBefore, "P5 a clarification is not saved")
}
let offTopic = graded(await coordinator({ _ in false }).grade(answer: "Photosynthesis is how green plants make sugar from sunlight.",
                                                              concept: money, chapter: economics3))
expect(offTopic?.decision.outcome == .offTopic && offTopic.map { !ProgressRecorder.record($0, concept: money, schemaRevision: 1, attemptId: UUID(), in: context) } == true,
       "P6 off-topic is not saved")

// MARK: - 5. Journeys (as FeedbackViewModel drives them)

/// Sorts, steps the machine, grades (first answer or follow-up) and records, like the view model.
func journey(_ answers: [String], coordinator: GradingCoordinator) async -> (AttemptMachine, GradingOutcome?) {
    var machine = AttemptMachine()
    var last: GradingOutcome?
    let attemptId = UUID()
    for answer in answers {
        machine.handle(.submit(AnswerSorter.sort(answer, confidence: nil, concept: money, vocabulary: economics3.chapterVocabulary)))
        guard case .grading(let followUp) = machine.state else { continue }
        let result = followUp && last != nil
            ? await coordinator.gradeFollowUp(answer: answer, previous: last!, concept: money, chapter: economics3)
            : await coordinator.grade(answer: answer, concept: money, chapter: economics3)
        guard case .graded(let outcome) = result else { machine.handle(.graded(nil)); continue }
        last = outcome
        machine.handle(.graded(outcome.decision.outcome))
        ProgressRecorder.record(outcome, concept: money, schemaRevision: 1, attemptId: attemptId, in: context)
    }
    return (machine, last)
}

// J1 first answer leaves the medium-of-exchange point open; the follow-up supplies it.
let moeCalls = OSAllocatedUnfairLock(initialState: 0)
let j1 = await journey([goodAnswer, "", "Money is a medium of exchange, so no one needs to find a person who wants exactly what they have."],
                       coordinator: GradingCoordinator(transport: FixtureTransport(truth: { id in
                           if id == moe { return moeCalls.withLock { $0 += 1; return $0 > 2 ? true : nil } }  // left out until the follow-up
                           return !id.hasPrefix("mchk_") && !id.hasPrefix("ctr_") && !id.hasPrefix("mfix_")
                       }, quote: { id in id == moe ? "Money is a medium of exchange" : quotes[id] ?? "NONE" }), settings: fast))
expect(j1.0.state == .finished(.mastered) && j1.1?.answers.count == 2 && progress(money.conceptId)?.status == "mastered",
       "J1 clarification, a re-prompt, then mastered", "\(j1.0.state) \(String(describing: j1.1?.decision.trace))")

// J2 the guardrails refuse everything: nothing is graded or saved.
let attemptsBeforeJ2 = attemptCount()
nonisolated struct RefusingTransport: ModelTransport {
    var isReady: Bool { true }
    func respond(instructions: String, prompt: String, maximumTokens: Int) async throws -> String { throw TransportError.guardrail }
}
let j2 = await journey([goodAnswer], coordinator: GradingCoordinator(transport: RefusingTransport(), settings: fast))
expect(j2.0.state == .blocked && j2.1 == nil && attemptCount() == attemptsBeforeJ2, "J2 refused answer is neither graded nor saved")

try? FileManager.default.removeItem(at: tempDir)

// MARK: - 6. The review lines (DebriefComposer)

do {
    let checkText = money.keyPoints[0].checks[0].criterion
    var report = EvaluationReport()
    report.right = [checkText]
    let withRight = DebriefComposer.rows(report: report, outcome: .partial(almostThere: false), concept: money, answers: [goodAnswer])
    expect(withRight.right.hasPrefix("\n• ") && !withRight.right.contains("You said"), "D1 right ideas are listed, every one alike", withRight.right)
    if let quoted = DebriefComposer.quote(matching: [checkText], in: [goodAnswer]) {
        expect(goodAnswer.contains(quoted), "D2 a quote is words the student really said", quoted)
    }

    let none = DebriefComposer.rows(report: EvaluationReport(), outcome: .notYet, concept: money, answers: ["I think money is important for shops."])
    let otherNone = DebriefComposer.rows(report: EvaluationReport(), outcome: .notYet, concept: money, answers: ["Barter is a very old thing that people did."])
    expect(none.right.hasPrefix("You haven’t explained a key idea clearly yet.") && none.right.contains("money is important for shops"), "D3 nothing right: says so and shows where the student began", none.right)
    expect(none.right != otherNone.right, "D4 two different answers give two different lines")
    expect(!none.right.contains("gave it a go") && !none.missing.contains("Nothing important"), "D5 no generic placeholder lines", "\(none)")

    var wrong = EvaluationReport()
    let misconception = money.misconceptions[0]
    wrong.corrections = [misconception.fix]
    let said = "Money is only useful because it is made of gold. " + misconception.wrong
    let corrected = DebriefComposer.rows(report: wrong, outcome: .needsCorrection, concept: money, answers: [said])
    expect(corrected.missing.contains("Remember: \(misconception.fix)"), "D6 a stated wrong idea shows the stored correction", corrected.missing)
    expect(corrected.missing.hasPrefix("You said “"), "D7 and the student's own sentence first", corrected.missing)

    var doubted = EvaluationReport()
    doubted.disputed = [DisputedSentence(said: "Money is printed by shopkeepers.", book: "Money acts as an intermediate in the exchange process.")]
    let named = DebriefComposer.rows(report: doubted, outcome: .partial(almostThere: false), concept: money, answers: [goodAnswer])
    expect(named.missing.hasPrefix("You said “Money is printed by shopkeepers”. The textbook says: “Money acts as an intermediate in the exchange process”."), "D7a an unlisted wrong idea is shown beside the textbook's sentence", named.missing)
    let kept = DebriefComposer.rows(report: doubted, outcome: .mastered, concept: money, answers: [goodAnswer])
    expect(!kept.missing.contains("The textbook says"), "D7b a passed attempt is not told it was wrong", kept.missing)

    let passing = DebriefComposer.rows(report: EvaluationReport(), outcome: .mastered, concept: money, answers: [goodAnswer])
    expect(passing.missing.hasPrefix("Nothing missing") && passing.vague.hasPrefix("Nothing vague"), "D8 a passed attempt may say nothing is missing", "\(passing)")

    let open = DebriefComposer.rows(report: EvaluationReport(), outcome: .partial(almostThere: false), concept: money, answers: [goodAnswer])
    expect(!open.missing.hasPrefix("Nothing missing") && open.vague == "Think about this: \(money.hint)", "D9 not finished and nothing vague: the compiled hint, never 'nothing missing'", "\(open)")

    var asked = EvaluationReport()
    asked.followUp = "What does money change about the shoe maker's problem?"
    let clarify = DebriefComposer.rows(report: asked, outcome: .needsClarification(targetCheckId: "x"), concept: money, answers: [goodAnswer])
    expect(clarify.vague == "Think about this: What does money change about the shoe maker's problem?" && !clarify.missing.hasPrefix("Nothing missing"),
           "D10 a follow-up question is shown and the missing line does not claim nothing is missing", "\(clarify)")

    expect(DebriefComposer.quote(matching: [checkText], in: ["The weather is nice today."]) == nil, "D11 no quote when the sentence is not about the idea")
    let long = String(repeating: checkText.replacingOccurrences(of: ".", with: "") + " and ", count: 4) + "that is all."
    expect(DebriefComposer.quote(matching: [checkText], in: [long]).map { $0.count > 140 && !$0.contains("…") } == true, "D12 a long sentence is shown whole, never cut off")
    var several = EvaluationReport()
    several.missing = ["States that force is a push.", "States that force is a pull.", "States that force has a direction."]
    several.vague = ["Connects a push to a change in motion.", "Names a unit of force."]
    let lines = DebriefComposer.rows(report: several, outcome: .partial(almostThere: false), concept: money, answers: [goodAnswer])
    expect(["Force is a push.", "Force is a pull.", "Force has a direction."].allSatisfy { lines.missing.contains("• " + $0) } && !lines.missing.contains("more"),
           "D14 every missing idea is written out", lines.missing)
    var writing = EvaluationReport()
    writing.vague = ["The answer is written in complete sentences, not a list of fragments."]
    expect(DebriefComposer.rows(report: writing, outcome: .notYet, concept: money, answers: [goodAnswer]).vague == "Say a little more, in full sentences.",
           "D16 a writing check is worded as advice, not as praise")
    expect(lines.vague.contains("• Show the link: connect a push") && lines.vague.contains("• Try to name a unit of force."), "D15 every point to improve is written out", lines.vague)
    let reaction = store.entry(forLabel: "What a Chemical Reaction Is and How We Know One Has Happened")!.concept
    let allPoints = reaction.keyPoints
    let extraIdea = allPoints.first { $0.role == .extra }!.checks[0]
    let signs = allPoints.filter { $0.role == .core }[1].checks[0]
    var open2 = EvaluationReport()
    open2.missing = [extraIdea.criterion, signs.criterion]
    let needed = DebriefComposer.rows(report: open2, outcome: .partial(almostThere: false), concept: reaction, answers: [goodAnswer])
    expect(!needed.missing.contains("agnesium") && needed.missing.contains("sign"), "D19 an idea that is not needed to pass is not listed as missing", needed.missing)
    expect(needed.vague == "Think about this: \(signs.followUp)", "D20 the question is about the idea listed as missing", needed.vague)
}

// A cause link must read as a sentence in the point list (30 Nov: the verb had been cut off)
expect(FeedbackPhrasing.idea("Connects a large country dividing its own power to a stronger centre.") == "Connects a large country dividing its own power to a stronger centre",
       "D12 a cause link keeps its verb")
expect(FeedbackPhrasing.idea("Defines a combination reaction as two or more substances combining to form a single product.")
       == "Meaning of a combination reaction: two or more substances combining to form a single product", "D17 a definition reads as a whole phrase")
expect(FeedbackPhrasing.idea("Distinguishes Bangar (old alluvial, more kanker nodules) from Khadar (new alluvial).")
       == "The difference between Bangar (old alluvial, more kanker nodules) and Khadar (new alluvial)", "D18 a difference reads as a whole phrase")
expect(FeedbackPhrasing.idea("States that force is a push.") == "Force is a push", "D13 an ordinary point still reads as a plain statement")

// MARK: - Result

// V1 speech transcripts: the recogniser's mishearings of the topic's own words are put back, nothing else is touched
if let proto = store.entriesById["hist10_ch4_t1_c2"] {
    let heard = "Photo-industrialization was production for faraway markets. In the 17th and 18th centuries merchants gave money to pheasants and artisans."
    let cleaned = TranscriptCleaner.clean(heard, concept: proto.concept, vocabulary: proto.chapter.chapterVocabulary)
    expect(cleaned.hasPrefix("Proto-industrialisation was") && cleaned.contains("peasants and artisans")
           && cleaned.contains("seventeenth and eighteenth centuries"), "V1 speech mishearings corrected", cleaned)
    let plain = "The merchants turned to the countryside because guilds were powerful."
    expect(TranscriptCleaner.clean(plain, concept: proto.concept, vocabulary: proto.chapter.chapterVocabulary) == plain,
           "V2 correct words are left alone")
    let unrelated = "Banana smoothies contain potassium."
    expect(TranscriptCleaner.clean(unrelated, concept: proto.concept, vocabulary: proto.chapter.chapterVocabulary) == unrelated,
           "V3 unrelated words are left alone")
}

do {
    // Typed rubbish is told so on the answering screen; real sentences are still graded
    func sorted(_ text: String) -> AnswerSorting {
        AnswerSorter.sort(text, confidence: nil, concept: money, vocabulary: moneyEntry!.chapter.chapterVocabulary)
    }
    for rubbish in ["asdfgh qwerty zxcvb", "sdkfj lkjsd weoiru xmcnv qpwoe dkfj", "hjkl"] {
        expect(sorted(rubbish) == .notGradable(.unintelligible), "M20 typed rubbish is not graded: \(rubbish)", "\(sorted(rubbish))")
    }
    for real in ["Photosynthesis is how green plants make sugar from sunlight.", "People use it to buy and sell things easily every day."] {
        if case .notGradable = sorted(real) { expect(false, "M21 real sentences are still graded", real) }
    }
}

// MARK: - 7. The lesson points both screens are made from

do {
    let routes = store.entry(forLabel: "Routes of Federalism: Coming Together vs Holding Together")!.concept
    let checks = routes.keyPoints.flatMap(\.checks)
    func idea(_ id: String) -> String { FeedbackPhrasing.idea(checks.first { $0.id == id }!.criterion) }
    let pool = "chk_ch2_route_coming_pool", divide = "chk_ch2_route_holding_divide", example = "chk_ch2_route_holding_examples"
    var results: ResultSet = [:]
    for check in checks { results[check.id] = CheckResult(state: .yes, source: .model) }
    results[example] = CheckResult(state: .uncertain, source: .model)
    var outcomes: [String: KeyPointOutcome] = [:]
    for keyPoint in routes.keyPoints { outcomes[keyPoint.id] = .pass }
    let passed = LessonPoints.make(routes, results: results, outcomes: outcomes)
    expect(passed.covered.count + passed.more.count == checks.count && !passed.hasGaps, "P1 every point is listed once, none lost", "\(passed)")
    expect(passed.more == [idea(example)], "P2 an unsure optional point is listed as more, not as needed", "\(passed)")

    results[divide] = CheckResult(state: .uncertain, source: .model)
    for keyPoint in routes.keyPoints where keyPoint.checks.contains(where: { $0.id == divide }) { outcomes[keyPoint.id] = .clarify }
    let open = LessonPoints.make(routes, results: results, outcomes: outcomes)
    expect(open.needed == [idea(divide)] && open.covered.contains(idea(pool)) && !open.covered.contains(idea(divide)),
           "P3 only the unpassed core point is needed", "\(open)")
    var report = EvaluationReport(); report.followUp = "How is it created?"
    let review = DebriefComposer.rows(report: report, outcome: .needsClarification(targetCheckId: divide), concept: routes,
                                      answers: ["Some states join together."], points: open)
    expect(review.missing == "To pass, say these clearly:\n• \(idea(divide)).", "P4 the review writes out what could have been said", review.missing)
    let again = DebriefComposer.rows(report: EvaluationReport(), outcome: .partial(almostThere: true), concept: routes, answers: ["Some states join together."], points: open)
    expect(again.missing == "To pass, explain it all again and add:\n• \(idea(divide)).", "P4b a finished attempt says the next answer starts over", again.missing)
    let done = DebriefComposer.rows(report: EvaluationReport(), outcome: .mastered, concept: routes, answers: ["Some states join together."], points: passed)
    expect(done.missing.hasPrefix("Nothing missing"), "P5 a passed answer is told nothing is missing", done.missing)
    var wrong = EvaluationReport(); wrong.corrections = [routes.misconceptions[0].fix]
    let fix = DebriefComposer.rows(report: wrong, outcome: .needsCorrection, concept: routes, answers: ["Some states join together."], points: open)
    expect(fix.missing.contains(routes.misconceptions[0].fix) && fix.missing.contains("Also needed to pass:\n• \(idea(divide))."),
           "P6 a correction comes first, then what is still needed", fix.missing)
}

// A wrong idea said almost in the card's words: the student's own sentence stands in for a quote copied from the card
let filterWrong = "Filtration can separate dissolved salt from salt water."
expect(GradingCoordinator.restatement(of: filterWrong, in: "Filtration can separate dissolved salt from salty water. Mud stays on the paper.")
       == "Filtration can separate dissolved salt from salty water.", "a near word-for-word wrong idea is found")
expect(GradingCoordinator.restatement(of: filterWrong, in: "Filtration cannot separate dissolved salt from salt water.") == nil,
       "its denial is not the wrong idea")
expect(GradingCoordinator.restatement(of: filterWrong, in: "Filtration separates mud from water.") == nil, "another statement is left alone")

// A wrong idea stated outright inside a longer sentence, when the model garbled its quote
let fasterWrong = "Chemical signals are faster than electrical impulses."
let fasterSaid = "chemical signals between cells are faster than electrical impulses because the chemical just spreads everywhere."
expect(GradingCoordinator.statement(of: fasterWrong, in: "cells talk to each other. " + fasterSaid)?.contains("faster than electrical impulses") == true,
       "the wrong idea is found inside a longer sentence")
expect(GradingCoordinator.statement(of: fasterWrong, in: "electrical impulses are faster than chemical signals between cells.") == nil,
       "the same words the other way round are right")
expect(GradingCoordinator.statement(of: fasterWrong, in: "chemical signals are not faster than electrical impulses.") == nil, "its denial is not the wrong idea")
expect(GradingCoordinator.statement(of: fasterWrong, in: "chemical signals are slower than electrical impulses.") == nil, "the right idea is left alone")

// An answer cut off mid-sentence is noticed; a finished one is not
expect(GradingCoordinator.unfinishedSentence(in: "They cancel each other and form salt and") != nil, "a trailing 'and' is unfinished")
expect(GradingCoordinator.unfinishedSentence(in: "It happens because...") != nil, "a trailing 'because' is unfinished")
expect(GradingCoordinator.unfinishedSentence(in: "They form salt and water.") == nil, "a finished answer is left alone")
expect(GradingCoordinator.unfinishedSentence(in: "Night blindness comes from too little vitamin A.") == nil, "vitamin A ends a sentence")

// Study reminders: every few hours through the day, never at night
expect(ReminderInterval.hour.times().count == 13, "every hour is 13 reminders, 8 am to 8 pm")
expect(ReminderInterval.fourHours.times() == [480, 720, 960, 1200], "every 4 hours is 8, 12, 4 and 8")
expect(ReminderInterval.allCases.allSatisfy { $0.times().allSatisfy { (480...1200).contains($0) } }, "none at night")
expect(ReminderInterval.twoHours.times(from: 16 * 60, until: 20 * 60) == [960, 1080, 1200], "every 2 hours from 4 to 8 is 4, 6 and 8")
expect(ReminderInterval.threeHours.times(from: 16 * 60, until: 20 * 60) == [960, 1140], "no reminder after the end")
expect(ReminderInterval.hour.times(from: 0, until: 24 * 60 - 1).count == 24, "every hour, all day, is 24")
expect(ReminderInterval.hour.times(from: 1200, until: 1200) == [1200], "the same start and end is one reminder")
do {
    let open = ReminderInterval.plan(times: [960, 1080, 1200], now: 1000, goalMet: false)
    expect(open.repeating == [960, 1080, 1200] && open.dated.isEmpty, "goal open: every time repeats daily")
    let met = ReminderInterval.plan(times: [960, 1080, 1200], now: 1000, goalMet: true)
    expect(met.repeating == [960] && met.dated.count == 6 && met.dated.allSatisfy { $0.daysAhead >= 1 }, "goal met: nothing more today, back tomorrow")
    let late = ReminderInterval.plan(times: [960, 1080, 1200], now: 1300, goalMet: true)
    expect(late.repeating.count == 3 && late.dated.isEmpty, "goal met after the last time: nothing changes")
    let most = (0..<24 * 60).map { now -> Int in
        let plan = ReminderInterval.plan(times: ReminderInterval.hour.times(from: 0, until: 24 * 60 - 1), now: now, goalMet: true)
        return plan.repeating.count + plan.dated.count
    }.max() ?? 0
    expect(most <= 58, "never near the system's limit of 64 waiting requests (most: \(most))")
}

print("App-flow tests: \(checksRun) checks")

if failures.isEmpty {
    print("ALL PASSED")
} else {
    print("\(failures.count) FAILED:")
    for failure in failures { print("  - " + failure) }
    exit(1)
}
