//
//  DebriefComposer.swift
//  Feynman Tutor Engine - Layer 5 (Presentation)
//
//  The three lines of the review screen (what was missing, vague and right), made from the Rule Engine's report, the
//  compiled concept (its stored criteria, hint and misconception fixes) and the student's own words. Nothing here is
//  invented: every idea named comes from the compiled file, every quote is a sentence the student actually said, and an
//  empty list is never covered by a generic line that could be true of any topic.
//

import Foundation
import NaturalLanguage

nonisolated struct DebriefRows: Equatable, Sendable {
    var missing: String
    var vague: String
    var right: String
}

/// Every idea of the topic, sorted by where this learner stands on it. The summary and the review are both read from
/// this, so they cannot disagree. It comes from the result of each check, not from the report: the report leaves out
/// an idea the grader was unsure of (a point vanished from the summary) and lists optional ideas beside needed ones.
nonisolated struct LessonPoints: Equatable, Sendable {
    /// Ideas still needed from a group where any `count` of them will do
    struct Choice: Equatable, Sendable {
        var count: Int
        var points: [String]
    }
    var covered: [String] = []
    /// Needed to pass and not ticked yet
    var needed: [String] = []
    var choices: [Choice] = []
    /// In the lesson and not ticked, but not needed to pass. Not ticked can also mean the grader could not confirm it,
    /// so this is never worded as something the learner failed to say
    var more: [String] = []

    var hasGaps: Bool { !needed.isEmpty || !choices.isEmpty }

    static func make(_ concept: CompiledConcept, results: ResultSet, outcomes: [String: KeyPointOutcome]) -> LessonPoints {
        var points = LessonPoints()
        func ideas(_ checks: [CompiledCheck]) -> [String] { checks.map { FeedbackPhrasing.idea($0.criterion) } }
        for keyPoint in concept.keyPoints {
            let ticked = keyPoint.checks.filter { results[$0.id]?.state == .yes }
            let open = keyPoint.checks.filter { results[$0.id]?.state != .yes }
            points.covered += ideas(ticked)
            // Only a core group that has not passed holds anything the learner still has to say
            guard keyPoint.role == .core, outcomes[keyPoint.id] != .pass else {
                points.more += ideas(open)
                continue
            }
            switch keyPoint.passRule {
            case .allRequired:
                points.needed += ideas(open.filter(\.isRequired))
                points.more += ideas(open.filter { !$0.isRequired })
            case .anyOf:
                if !open.isEmpty { points.choices.append(Choice(count: 1, points: ideas(open))) }
            case .minCount(let wanted):
                let count = min(max(1, wanted - ticked.count), open.count)
                if count > 0 { points.choices.append(Choice(count: count, points: ideas(open))) }
            }
        }
        return points
    }
}

nonisolated enum DebriefComposer {

    static func rows(report: EvaluationReport, outcome: EvaluationOutcome?, concept: CompiledConcept?, answers: [String],
                     points: LessonPoints? = nil) -> DebriefRows {
        let report = withoutTermAdviceOnTopic(withoutRepeats(report, concept: concept), concept: concept, answers: answers)
        let passing: Bool
        switch outcome {
        case .mastered?, .likelyMastered?: passing = true
        default: passing = false
        }
        let gaps = neededGaps(report.missing + report.conflicts, concept: concept)
        var missing = missingLine(report, gaps: gaps, passing: passing, concept: concept, answers: answers)
        // What the learner could have said, written out in the lesson's own words, so a gap is never only "one idea"
        if !passing, let points, points.hasGaps {
            // A plain "not passed" ends the attempt: the next answer is graded on its own, so it has to say all of it
            let startsOver: Bool
            switch outcome {
            case .partial?, .notYet?: startsOver = true
            default: startsOver = false
            }
            let could = couldSay(points, startsOver: startsOver)
            missing = report.corrections.isEmpty ? could : missing + "\n\nAlso needed to pass:" + could.drop { $0 != "\n" }
        }
        // A wrong idea that no listed misconception covers: the student's sentence beside the textbook's, ahead of what
        // is still needed
        if !passing, report.corrections.isEmpty, !report.disputed.isEmpty {
            let lines = report.disputed.map { "You said “\(whole($0.said))”. The textbook says: “\(whole($0.book))”." }
            missing = (lines.count == 1 ? lines[0] : list("", lines)) + "\n\n" + missing
        }
        return DebriefRows(
            missing: missing,
            vague: vagueLine(report, firstGap: gaps.first, passing: passing, concept: concept),
            right: rightLine(report, concept: concept, answers: answers)
        )
    }

    /// A cause link joins two ideas that are already listed one by one, so in a list it reads as the same point again.
    /// It is never listed as right, and it is advised only when no idea of its own is still open.
    private static func withoutRepeats(_ report: EvaluationReport, concept: CompiledConcept?) -> EvaluationReport {
        let links = Set(concept?.causeLinks.map(\.criterion) ?? [])
        var trimmed = report
        trimmed.right = report.right.filter { !links.contains($0) }
        if !(report.missing + report.corrections + report.conflicts).isEmpty {
            trimmed.vague = report.vague.filter { !links.contains($0) }
        }
        return trimmed
    }

    /// The check on chapter words only counts words from the chapter's own word list. An answer about the topic that uses
    /// other words (a wrong idea about pitch, say) is not told to "use an important word": the advice stays only when no
    /// sentence of the answer shares two content words with the topic's key ideas.
    private static func withoutTermAdviceOnTopic(_ report: EvaluationReport, concept: CompiledConcept?, answers: [String]) -> EvaluationReport {
        guard let concept, report.vague.contains(where: { $0.hasPrefix("The answer correctly uses at least one term") }) else { return report }
        let topic = concept.keyPoints.flatMap { $0.checks.map(\.criterion) + $0.requiredEvidence }
        guard quote(matching: topic, in: answers) != nil else { return report }
        var trimmed = report
        trimmed.vague = report.vague.filter { !$0.hasPrefix("The answer correctly uses at least one term") }
        return trimmed
    }

    /// While a required idea is open, ideas that are not required (the required ones alone decide a pass) are left
    /// out: listed as "missing", they read as if the learner needed them to pass.
    private static func neededGaps(_ gaps: [String], concept: CompiledConcept?) -> [String] {
        guard let concept else { return gaps }
        let core = concept.keyPoints.filter { $0.role == .core }
        let required = Set(core.flatMap(\.checks).map(\.criterion))
        let needed = gaps.filter(required.contains)
        return needed.isEmpty ? gaps : needed
    }

    // The learners are in classes 6 to 10, so every point is written out, one to a line: nothing is hidden behind
    // "and 3 more", and no sentence is cut off with "…". The review card scrolls when the list is long.

    /// One point is written after the label; several are listed under a short lead-in.
    private static func list(_ lead: String, _ points: [String]) -> String {
        lead + points.map { "\n• " + $0 }.joined()
    }

    private static func couldSay(_ points: LessonPoints, startsOver: Bool) -> String {
        let ask = startsOver ? "To pass, explain it all again and add" : "To pass, say"
        if points.needed.isEmpty, points.choices.count == 1, let choice = points.choices.first {
            return list("\(ask) at least \(choice.count) of these clearly:", choice.points.map(stop))
        }
        let choices = points.choices.map { "At least \($0.count) of these: " + $0.points.map(whole).joined(separator: "; ") + "." }
        return list(startsOver ? "\(ask):" : "\(ask) these clearly:", points.needed.map(stop) + choices)
    }

    // MARK: Right

    private static func rightLine(_ report: EvaluationReport, concept: CompiledConcept?, answers: [String]) -> String {
        guard !report.right.isEmpty else {
            // Nothing was clearly stated: say so, and show where the student began so the line is about this answer
            let none = "You haven’t explained a key idea clearly yet."
            if let gist = answers.last.flatMap(firstSentence) {
                return "\(none) You began with “\(whole(gist))”."
            }
            return none
        }
        // Every idea is shown the same way. A quote under only some of them looked like a fault
        return list("", report.right.map { stop(FeedbackPhrasing.idea($0)) })
    }

    // MARK: Missing

    private static func missingLine(_ report: EvaluationReport, gaps: [String], passing: Bool, concept: CompiledConcept?, answers: [String]) -> String {
        if !report.corrections.isEmpty {
            // The student stated a wrong idea: show their own sentence, then the stored correction
            let fixes = report.corrections.map { fix -> String in
                let wrong = concept?.misconceptions.first { $0.fix == fix }?.wrong
                let shown = OwnWords.shownFix(fix, of: concept)
                if let wrong, let said = quote(matching: [wrong], in: answers) {
                    return "You said “\(said)”. Remember: \(shown)"
                }
                return "Remember: \(shown)"
            }
            return fixes.count == 1 ? fixes[0] : list("", fixes)
        }
        if gaps.count == 1 { return FeedbackPhrasing.missing(gaps[0]) }
        if !gaps.isEmpty { return list("Try to explain these ideas:", gaps.map { stop(FeedbackPhrasing.idea($0)) }) }
        if passing { return "Nothing missing: you covered every key idea for this topic." }
        return "One idea still needs a clearer answer. Start with the question under “What to improve”."
    }

    // MARK: Vague

    private static func vagueLine(_ report: EvaluationReport, firstGap: String?, passing: Bool, concept: CompiledConcept?) -> String {
        if let question = report.followUp { return "Think about this: \(OwnWords.shown(question))" }
        if report.vague.count == 1 { return improvement(report.vague[0]) }
        if !report.vague.isEmpty { return list("", report.vague.map(improvement)) }
        if passing { return "Nothing vague: your explanation was clear." }
        // Not finished and nothing vague to point at: ask about the first idea listed as missing. The topic's own hint
        // can be about a different idea, so it is only used when no idea is listed
        if let question = gapQuestion(firstGap, concept: concept) { return "Think about this: \(OwnWords.shown(question))" }
        if let hint = concept?.hint, !hint.isEmpty { return "Think about this: \(OwnWords.shown(hint))" }
        return "Say it in your own words, step by step."
    }

    private static func gapQuestion(_ gap: String?, concept: CompiledConcept?) -> String? {
        guard let gap, let question = concept?.keyPoints.flatMap(\.checks).first(where: { $0.criterion == gap })?.followUp,
              !question.isEmpty else { return nil }
        return question
    }

    /// The question the review shows under "What to improve", if it shows one, so a paid hint does not repeat it
    static func shownQuestion(report: EvaluationReport, outcome: EvaluationOutcome?, concept: CompiledConcept?) -> String? {
        if let question = report.followUp { return question }
        let report = withoutRepeats(report, concept: concept)
        guard report.vague.isEmpty, outcome != .mastered, outcome != .likelyMastered else { return nil }
        return gapQuestion(neededGaps(report.missing + report.conflicts, concept: concept).first, concept: concept)
    }

    private static func stop(_ text: String) -> String {
        text.hasSuffix(".") || text.hasSuffix("?") || text.hasSuffix("!") ? text : text + "."
    }

    private static func whole(_ text: String) -> String {
        text.trimmingCharacters(in: CharacterSet(charactersIn: " .\n"))
    }

    /// A link not made reads "Show the link: connect ...", anything else "Try to ..." as in the missing line.
    private static func improvement(_ criterion: String) -> String {
        // The two checks on how an answer is written are worded as descriptions; here they are advice. A short but correct
        // sentence fails the first one too, so the advice does not call what was written a list of words
        if criterion.hasPrefix("The answer is written in complete sentences") { return "Say a little more, in full sentences." }
        if criterion.hasPrefix("The answer correctly uses at least one term") { return "Use at least one important word from this chapter." }
        let text = FeedbackPhrasing.missing(criterion)
        guard text.hasPrefix("Try to connect ") else { return text }
        return "Show the link: connect " + text.dropFirst("Try to connect ".count)
    }

    // MARK: The student's own words

    /// The sentence of the student's answers that shares the most content words with `texts` (at least two), so a
    /// quote is only shown when it really is about that idea. Later answers win a tie. Nil when nothing matches.
    static func quote(matching texts: [String], in answers: [String]) -> String? {
        let wanted = Set(texts.flatMap(significant))
        guard !wanted.isEmpty else { return nil }
        var best: (score: Int, sentence: String)?
        for answer in answers {
            for sentence in sentences(of: answer) {
                let shared = Set(significant(sentence)).intersection(wanted).count
                if shared >= 2, shared >= (best?.score ?? 0) { best = (shared, sentence) }
            }
        }
        return best.map { whole($0.sentence) }
    }

    private static func significant(_ text: String) -> [String] {
        LexicalGrader.tokenize(text).filter { $0.count >= 4 }
    }

    private static func sentences(of text: String) -> [String] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        return tokenizer.tokens(for: text.startIndex..<text.endIndex)
            .map { String(text[$0]).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private static func firstSentence(_ text: String) -> String? { sentences(of: text).first }
}
