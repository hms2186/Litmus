//
//  OnDeviceFlashcardGenerator.swift
//
//  Short revision cards for a topic, for a quick glance. Apple's on-device model (FoundationModels) shortens the
//  textbook passage ONE SENTENCE AT A TIME, so every bullet has one known source sentence. `CardCheck` then compares
//  the bullet with that sentence alone and drops it if it does not hold. A short sentence whose summary is dropped is
//  shown as it is; a long one is left off. When nothing is left, the card shows the passage's first sentences.
//
//  Asked to summarise a whole passage at once, the model joined facts from different sentences, cited figures that
//  were not there, and once gave an old belief the textbook rejects as a fact.
//
//  The check lowers the risk of a wrong line; it cannot prove that a summary means what the textbook means. Cards that
//  must be certain need a teacher to read them.
//

import Foundation
import FoundationModels

@MainActor
public final class OnDeviceFlashcardGenerator {
    public static let shared = OnDeviceFlashcardGenerator()

    private init() {}

    static let instructions = """
    You shorten one textbook sentence into one revision note for a student in classes 6 to 10.
    Rules:
    - At most 14 words. Use the sentence's own words.
    - Add nothing: no new fact, example, reason or opinion.
    - Keep every number and name you mention exactly as written.
    - Keep words such as not, only, if, unless, some, may, believed or thought. They change the meaning.
    - Reply with the note only, on one line, without arrows or bullet marks.
    """

    /// A sentence this short needs no summary, and may stand as it is when its summary does not hold
    nonisolated static let shortEnough = 110
    nonisolated static let bulletsPerCard = 3
    nonisolated static let sentencesRead = 8

    /// Cards for a topic from its textbook passage. `contextText` should be the chapter's compiled NCERT text for the
    /// topic. `focus` (the ideas the student missed) only chooses which sentences are read when there are too many.
    public func generateFlashcards(
        topic: String,
        contextText: String = "",
        subject: String = "SCIENCE",
        focus: [String] = []
    ) async -> [FlashcardItem] {
        let cleanTopic = topic.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveTopic = cleanTopic.isEmpty ? "this topic" : cleanTopic
        let passage = contextText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !passage.isEmpty else { return [] }

        var bullets: [String] = []
        var summarised = false
        if #available(iOS 26.0, macOS 26.0, *), SystemLanguageModel.default.isAvailable {
            for sentence in Self.chosenSentences(passage, focus: focus) {
                if let note = await shorten(sentence), CardCheck.holds(note, in: [sentence]), note.count < sentence.count {
                    bullets.append(note)
                    summarised = true
                } else if sentence.count <= Self.shortEnough {
                    bullets.append(sentence)
                }
            }
        }
        guard summarised else { return Self.fallbackCards(topic: effectiveTopic, passage: passage) }
        return stride(from: 0, to: bullets.count, by: Self.bulletsPerCard).enumerated().map { number, start in
            FlashcardItem(
                id: "gen_\(effectiveTopic)_\(number + 1)",
                title: number == 0 ? String(effectiveTopic.split(separator: " ").prefix(4).joined(separator: " ")) : "Key points \(number + 1)",
                content: bullets[start..<min(start + Self.bulletsPerCard, bullets.count)].map { "• " + $0 }.joined(separator: "\n"),
                highlightedTerms: [],
                promptQuestion: "Explain \(effectiveTopic) in your own words."
            )
        }
    }

    /// The sentences to shorten, in the passage's order
    nonisolated static func chosenSentences(_ passage: String, focus: [String]) -> [String] {
        let sentences = NLTokenizerShim.sentences(passage)
        let wanted = Set(focus.flatMap(CardCheck.tokens).filter { $0.count >= 4 })
        guard sentences.count > sentencesRead, !wanted.isEmpty else { return Array(sentences.prefix(sentencesRead)) }
        func shared(_ index: Int) -> Int { Set(CardCheck.tokens(sentences[index])).intersection(wanted).count }
        return sentences.indices.sorted { (shared($0), -$0) > (shared($1), -$1) }.prefix(sentencesRead).sorted().map { sentences[$0] }
    }

    /// One sentence as one note, or nil when the model refuses or fails
    @available(iOS 26.0, macOS 26.0, *)
    private func shorten(_ sentence: String) async -> String? {
        let session = LanguageModelSession(model: SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations),
                                           instructions: Self.instructions)
        // Room for a note as long as its sentence: a fixed limit cut long notes off in mid-sentence, even inside a number
        guard let reply = try? await session.respond(to: "Sentence: \(sentence)\nNote:",
                                                     options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: max(60, sentence.count / 2))).content
        else { return nil }
        let line = reply.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let note = line.replacingOccurrences(of: "Note:", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "•-–\"“” \t"))
        return note.isEmpty ? nil : note
    }

    // MARK: Fallback

    /// The passage's own sentences, whole and unchanged, two to a card. A long sentence is not split: cutting at
    /// ", which" or ", so" left half sentences with the link between the two ideas gone.
    nonisolated static func fallbackCards(topic: String, passage: String) -> [FlashcardItem] {
        let sentences = NLTokenizerShim.sentences(passage)
        return stride(from: 0, to: min(sentences.count, 8), by: 2).enumerated().map { number, start in
            FlashcardItem(
                id: "fallback_\(topic)_\(number + 1)",
                title: number == 0 ? String(topic.split(separator: " ").prefix(4).joined(separator: " ")) : "Key points \(number + 1)",
                content: sentences[start..<min(start + 2, sentences.count)].map { "• " + $0 }.joined(separator: "\n"),
                highlightedTerms: [],
                promptQuestion: "Explain \(topic) in your own words."
            )
        }
    }
}

// MARK: - Checking a summary line

/// Whether one short line may be shown as a summary of the textbook.
nonisolated enum CardCheck {
    /// Words that turn a statement round or limit it. Losing one changes what the textbook said
    private static let limits: Set<String> = ["not", "no", "never", "cannot", "unless", "if", "only", "without", "except", "unaffected", "maximum", "minimum",
                                              // Whose view it is: without these an old belief reads as a fact
                                              "believed", "thought", "held", "claimed", "argued", "assumed", "myth", "wrongly"]
    private static let fillers: Set<String> = ["a", "an", "the", "of", "in", "on", "at", "to", "and", "or", "is", "are", "was", "were",
                                               "be", "by", "for", "with", "as", "it", "its", "this", "that", "these", "their", "from"]

    /// A decimal stays one word ("4.44" is "4_44"): split at the point, "4.4" would pass as part of it.
    static func tokens(_ text: String) -> [String] {
        text.lowercased().replacingOccurrences(of: ",", with: "").replacingOccurrences(of: "n't", with: " not")
            .replacingOccurrences(of: #"(?<=\d)\.(?=\d)"#, with: "_", options: .regularExpression)
            .components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_")).inverted).filter { !$0.isEmpty }
    }

    /// Plurals and endings count as the same word: "reacts", "reaction", "reacting"
    private static func stem(_ word: String) -> String { String(word.prefix(5)) }

    /// True when one sentence of the passage backs the whole line: nearly all of its words, every number, and the same
    /// limiting words. Facts pieced together from several sentences do not pass. No figure is ever cited, and an arrow
    /// is only for a reaction written with "+": elsewhere it claims a cause the textbook may not state.
    static func holds(_ line: String, in sentences: [String]) -> Bool {
        if line.range(of: #"(?i)\bfig(ure)?\b"#, options: .regularExpression) != nil { return false }
        if line.contains("→") && !line.contains("+") { return false }
        let words = tokens(line)
        let content = words.filter { !fillers.contains($0) }
        guard !content.isEmpty else { return false }
        let numbers = content.filter { $0.contains(where: \.isNumber) }
        let said = limits.intersection(words)
        return sentences.contains { sentence in
            let source = tokens(sentence)
            let stems = Set(source.map(stem))
            guard numbers.allSatisfy(source.contains), limits.intersection(source) == said else { return false }
            let found = content.filter { stems.contains(stem($0)) }.count
            return Double(found) >= 0.85 * Double(content.count)
        }
    }
}

import NaturalLanguage

/// Sentence splitting, kept apart so the rest of the file does not depend on NaturalLanguage.
nonisolated enum NLTokenizerShim {
    static func sentences(_ text: String) -> [String] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        var pieces: [String] = []
        for range in tokenizer.tokens(for: text.startIndex..<text.endIndex) {
            let piece = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard let first = piece.first else { continue }
            // "etc." ends no sentence when what follows is its closing bracket or goes on in small letters
            if !pieces.isEmpty, ")],;:".contains(first) {
                pieces[pieces.count - 1] += piece
            } else if let last = pieces.last, first.isLowercase || endsInsideName(last) {
                pieces[pieces.count - 1] += " " + piece
            } else {
                pieces.append(piece)
            }
        }
        return pieces.filter { $0.count > 15 }
    }

    /// The tokenizer stops after "Dr." and after initials such as "B.R.", in the middle of a name.
    private static func endsInsideName(_ piece: String) -> Bool {
        guard let word = piece.split(whereSeparator: { $0.isWhitespace || $0 == "(" }).last else { return false }
        if ["Dr.", "Mr.", "Mrs.", "Prof.", "St."].contains(String(word)) { return true }
        let initials = word.split(separator: ".", omittingEmptySubsequences: false).dropLast()
        return word.hasSuffix(".") && initials.count >= 2 && initials.allSatisfy { $0.count == 1 && $0.first?.isUppercase == true }
    }
}
