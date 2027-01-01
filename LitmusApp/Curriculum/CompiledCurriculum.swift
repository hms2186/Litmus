//
//  CompiledCurriculum.swift
//  The chapter format written by Tools/compile_curriculum.py (Curriculum/compiled/*.compiled.json).
//  Architecture v4.0: the grading engine reads only compiled chapters, so roles, misconception
//  bindings, concept hashes and model batches are settled at build time, not at runtime.
//

import Foundation

nonisolated struct CompiledChapter: Codable, Sendable, Equatable {
    let compilerVersion: String
    let schemaVersion: Int
    let schemaRevision: Int
    let sourceFile: String
    let sourceSha256: String
    let reviewStatus: String
    let framework: String
    let gradeLevel: String
    let subject: String
    let book: String?
    let chapterNumber: Int?
    let chapterName: String
    let articulationChecks: [CompiledArticulationCheck]
    let chapterVocabulary: [String]
    let concepts: [CompiledConcept]
}

nonisolated struct CompiledArticulationCheck: Codable, Sendable, Equatable {
    let id: String
    let criterion: String
    let isRequired: Bool
    let gradedBy: String
}

nonisolated struct CompiledConcept: Codable, Sendable, Equatable {
    let conceptId: String
    let topicId: String
    let topicTitle: String
    let label: String
    let headingType: String?
    let sourcePages: [Int]
    /// SHA-256 of everything that affects grading; a saved Likely mastered answer is re-graded only
    /// while this still matches.
    let conceptHash: String
    let cardText: String
    let hint: String
    let probe: String
    let relevanceCheck: CompiledCriterion
    let keyPoints: [CompiledKeyPoint]
    let causeLinks: [CompiledCauseLink]
    let misconceptions: [CompiledMisconception]
    let weights: CompiledWeights
    let batches: CompiledBatches
}

nonisolated extension CompiledConcept {
    /// The concept cut down to the key point that holds this check, so a second look at one point does not grade the rest.
    /// The whole concept when no key point holds it.
    func only(_ checkId: String) -> CompiledConcept {
        guard let keyPoint = keyPoints.first(where: { $0.checks.contains { $0.id == checkId } }) else { return self }
        let kept = Set(keyPoint.checks.map(\.id) + [relevanceCheck.id])
        func cut(_ batches: [[String]]) -> [[String]] { batches.map { $0.filter(kept.contains) }.filter { !$0.isEmpty } }
        return CompiledConcept(conceptId: conceptId, topicId: topicId, topicTitle: topicTitle, label: label, headingType: headingType,
                               sourcePages: sourcePages, conceptHash: conceptHash, cardText: cardText, hint: hint, probe: probe,
                               relevanceCheck: relevanceCheck, keyPoints: [keyPoint], causeLinks: [], misconceptions: [],
                               weights: weights,
                               batches: CompiledBatches(topic: cut(batches.topic), a: cut(batches.a), b: cut(batches.b)))
    }
}

nonisolated struct CompiledCriterion: Codable, Sendable, Equatable {
    let id: String
    let criterion: String
}

nonisolated enum KeyPointRole: String, Codable, Sendable {
    /// Scored, and must pass for mastery.
    case core
    /// Scored, but never blocks mastery on its own.
    case supporting
    /// Feedback only.
    case extra
}

nonisolated enum PassRule: Codable, Sendable, Equatable {
    case allRequired
    case anyOf
    case minCount(Int)

    private enum CodingKeys: String, CodingKey { case kind, n }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(String.self, forKey: .kind) {
        case "allRequired": self = .allRequired
        case "anyOf": self = .anyOf
        case "minCount": self = .minCount(try container.decode(Int.self, forKey: .n))
        case let other:
            throw DecodingError.dataCorruptedError(forKey: .kind, in: container, debugDescription: "Unknown passRule kind \(other)")
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .allRequired: try container.encode("allRequired", forKey: .kind)
        case .anyOf: try container.encode("anyOf", forKey: .kind)
        case .minCount(let n):
            try container.encode("minCount", forKey: .kind)
            try container.encode(n, forKey: .n)
        }
    }
}

nonisolated enum LexicalPolicy: String, Codable, Sendable {
    /// The keyword fallback may return yes when it finds positive evidence.
    case evidence
    /// The keyword fallback always returns uncertain.
    case never
}

nonisolated struct CompiledKeyPoint: Codable, Sendable, Equatable {
    let id: String
    let role: KeyPointRole
    let weight: Int
    let scored: Bool
    let passRule: PassRule
    let followUp: String?
    let requiredEvidence: [String]
    let checks: [CompiledCheck]
    let misconceptionIds: [String]
}

nonisolated struct CompiledCheck: Codable, Sendable, Equatable {
    let id: String
    let criterion: String
    let isRequired: Bool
    let lexical: LexicalPolicy
    /// Already resolved by the compiler: the check's own follow-up, else its keyPoint's, else the
    /// concept hint. Never contains the answer.
    let followUp: String
    /// Optional ways of saying the check's idea (see `PhrasingRule`). Absent in files compiled before this existed.
    var acceptedPhrasings: [PhrasingRule]? = nil
}

/// One accepted wording of a check's idea: every anchor group must have one of its phrases in the SAME sentence of the answer.
/// `note` is the reviewer's reason the anchors cannot also describe the wrong idea; the compiler requires it.
nonisolated struct PhrasingRule: Codable, Sendable, Equatable {
    let all: [[String]]
    var note: String? = nil
    /// Phrases that cancel the rule when they appear in the same sentence (for example the opposite route's name), so a sentence
    /// that attributes the anchor words to the wrong idea cannot lift the check.
    var exclude: [String]? = nil
    /// True: words are matched by their base form (NaturalLanguage lemmas), so "gave" and "given" both match "give". A phrase
    /// may also end in "*" to match any word that starts with it ("dominan*" matches "dominance" and "dominate"); this works for
    /// every rule, lemma or not.
    var lemma: Bool? = nil
    /// True for rules derived by `Tools/derive_phrasings.py` from the chapter's own text and checked by tests, not written or
    /// reviewed by a person. They can be switched off as a group (`GradingSettings.generatedPhrasing`).
    var generated: Bool? = nil
}

nonisolated struct CompiledCauseLink: Codable, Sendable, Equatable {
    let id: String
    let linksChecks: [String]
    let criterion: String
    let isRequired: Bool
}

nonisolated struct CompiledMisconception: Codable, Sendable, Equatable {
    let id: String
    let wrong: String
    let fix: String
    /// mchk_<id>: the answer states the wrong idea.
    let checkId: String
    let checkCriterion: String
    /// mfix_<id>: a follow-up answer explicitly states the correct idea.
    let fixCheckId: String
    let fixCheckCriterion: String
    let keyPointIds: [String]
    /// Linked to a core keyPoint: must be ruled out by the model before Mastered.
    let isRequired: Bool
}

nonisolated struct CompiledWeights: Codable, Sendable, Equatable {
    let core: Int
    let scored: Int
}

nonisolated struct CompiledBatches: Codable, Sendable, Equatable {
    /// Relevance and misconception checks, graded with their own instructions (M0 decision D3).
    let topic: [[String]]
    /// Checks of core keyPoints, graded first.
    let a: [[String]]
    /// Supporting and extra keyPoint checks, then cause links.
    let b: [[String]]
}

/// Litmus's own wording of each topic's first correction (the "fix" entries of short_cards.json), shown in place of the
/// textbook sentence. The wording is for display: grading still reads the curriculum's sentence.
nonisolated enum OwnWords {
    private struct Entry: Decodable {
        var fix: String?
        var bullets: [String]?
    }

    private static let entries: [String: Entry] = {
        guard let url = Bundle.main.url(forResource: "short_cards", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let entries = try? JSONDecoder().decode([String: Entry].self, from: data) else { return [:] }
        return entries
    }()

    private static let fixes = entries.compactMapValues(\.fix)

    static func flashcardBullets(_ conceptId: String) -> [String] { entries[conceptId]?.bullets ?? [] }

    /// The flashcard a learner studies this topic from, as running text. Grading takes a sentence of it, said back word
    /// for word, as right: it is never a wrong idea or a denial.
    static func flashcard(_ conceptId: String) -> String {
        (entries[conceptId]?.bullets ?? []).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "•- \t")) }.joined(separator: " ")
    }

    /// Litmus's own wording for a key point whose stored criterion repeats a long run of the textbook. The criterion
    /// itself, which grading reads, is unchanged
    private static let points: [String: String] = {
        guard let url = Bundle.main.url(forResource: "own_points", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let map = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return map
    }()

    static func shown(_ criterion: String) -> String { points[criterion] ?? criterion }

    static func shownFix(_ fix: String, of concept: CompiledConcept?) -> String {
        guard let concept, concept.misconceptions.first?.fix == fix else { return fix }
        return fixes[concept.conceptId] ?? fix
    }
}
