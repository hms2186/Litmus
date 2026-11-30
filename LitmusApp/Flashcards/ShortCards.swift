//
//  ShortCards.swift
//  The few-bullet text of each deck card. short_cards.json is made offline by Tools/short_cards/run.sh with the same
//  on-device model the Explain screen uses. Each bullet is checked again here, with the same `CardCheck`, before it is
//  shown. A concept with fewer than two bullets left shows the first whole sentences of its passage instead.
//

import Foundation

nonisolated struct ShortCard: Codable, Sendable {
    var bullets: [String]
    var terms: [String]
    var source: String
}

nonisolated enum ShortCards {
    static let all: [String: ShortCard] = {
        guard let url = Bundle.main.url(forResource: "short_cards", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let cards = try? JSONDecoder().decode([String: ShortCard].self, from: data) else { return [:] }
        return cards
    }()

    /// The card text, one bullet per sentence ending in a full stop (the deck reads and highlights it sentence by sentence),
    /// and the terms to highlight.
    static func text(conceptId: String, label: String, passage: String) -> (body: String, terms: [String]) {
        let sentences = NLTokenizerShim.sentences(passage)
        var bullets = (all[conceptId]?.bullets ?? []).filter {
            CardCheck.holds($0.trimmingCharacters(in: CharacterSet(charactersIn: "•- \t")), in: sentences)
        }
        let terms = all[conceptId]?.terms ?? []
        if bullets.count < 2 {
            // The textbook's own sentences, whole; only as many as a card holds comfortably
            bullets = []
            for sentence in sentences.prefix(3) {
                guard bullets.isEmpty || bullets.joined(separator: " ").count + sentence.count < 330 else { break }
                bullets.append(sentence)
            }
        }
        let lines = bullets.map { line -> String in
            var text = line.trimmingCharacters(in: CharacterSet(charactersIn: "•- \t"))
            if let last = text.last, !".!?…".contains(last) { text += "." }
            return text
        }
        return (lines.isEmpty ? passage : lines.joined(separator: " "), terms)
    }
}
