//
//  ShortCards.swift
//  The few-bullet text of each deck card, from short_cards.json. Cards marked "rewritten" are written in Litmus's own
//  words, not the textbook's, and are shown as they are: they need a teacher's read, not a word-match check.
//  Any other card was made offline by Tools/short_cards/run.sh with the on-device model. Its bullets are checked again
//  here with `CardCheck`, and a concept with fewer than two bullets left shows whole sentences of its passage instead.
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
    /// and the terms to highlight. `mustHold` are the textbook phrases behind the topic's core points.
    static func text(conceptId: String, label: String, passage: String, mustHold: [String] = []) -> (body: String, terms: [String]) {
        let passage = withoutFigureReferences(passage)
        let sentences = NLTokenizerShim.sentences(passage)
        let card = all[conceptId]
        var bullets = card?.bullets ?? []
        if card?.source != "rewritten" {
            bullets = bullets.filter { CardCheck.holds($0.trimmingCharacters(in: CharacterSet(charactersIn: "•- \t")), in: sentences) }
            if bullets.count < 2 {
                bullets = passageSentences(sentences, mustHold: mustHold)
            }
        }
        let terms = card?.terms ?? []
        let lines = bullets.map { line -> String in
            var text = line.trimmingCharacters(in: CharacterSet(charactersIn: "•- \t"))
            if let last = text.last, !".!?…".contains(last) { text += "." }
            return text
        }
        return (lines.isEmpty ? passage : lines.joined(separator: " "), terms)
    }

    /// The review's "what you missed" cards: the deck card's lines, those nearest the missed ideas first, three to a card
    static func reviewCards(conceptId: String, topic: String, passage: String, focus: [String]) -> [FlashcardItem] {
        let body = text(conceptId: conceptId, label: topic, passage: passage).body
        let wanted = Set(focus.flatMap(CardCheck.tokens).filter { $0.count >= 4 })
        let lines = NLTokenizerShim.sentences(body).enumerated()
            .map { (index: $0.offset, line: $0.element, shared: Set(CardCheck.tokens($0.element)).intersection(wanted).count) }
            .sorted { ($0.shared, -$0.index) > ($1.shared, -$1.index) }
            .map(\.line)
        return stride(from: 0, to: lines.count, by: 3).enumerated().map { number, start in
            FlashcardItem(
                id: "review_\(conceptId)_\(number + 1)",
                title: number == 0 ? topic.split(separator: " ").prefix(4).joined(separator: " ") : "Key points \(number + 1)",
                content: lines[start..<min(start + 3, lines.count)].map { "• " + $0 }.joined(separator: "\n"),
                promptQuestion: "Explain \(topic) in your own words."
            )
        }
    }

    /// The textbook's pointers to its own figures ("(Fig. 3.14)", "as shown in Fig. 6.14 a"), taken out: the figure is not
    /// on the card, and the full stop after "Fig" cut the sentence in two.
    static func withoutFigureReferences(_ text: String) -> String {
        let figure = #"Fig(?:s?\.|ures?)\s*\d+(?:\.\d+)*\s?[a-z]?\b"#
        let rules = [
            // "(Fig. 3.14)", "(see Fig. 1.25)", "(Fig. 2.7b and 2.7c)"
            (#"\s*\((?:[Ss]ee\s+)?"# + figure + #"(?:\s*(?:,|and|&|–|-)\s*(?:"# + figure + #"|\d+(?:\.\d+)*[a-z]?|[a-z]))*\)"#, ""),
            // "elements are shown in Fig. 3.18: a gateway" becomes "elements are: a gateway"
            (#"\b(are|is) shown in "# + figure + #"(?=:)"#, "$1"),
            // ", as indicated by the curve in Fig. 6.18"
            (#",\s*as (?:shown|indicated|seen|illustrated|depicted)\b[^.;:]*?\bin "# + figure + #"(?=\s*[.,;])"#, ""),
        ]
        return rules.reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1, options: .regularExpression) }
    }

    /// The textbook's own sentences, whole, in the textbook's order: the first few that a card holds comfortably, then
    /// each later one that is needed for a phrase not yet on the card (a phrase may run over two sentences).
    private static func passageSentences(_ sentences: [String], mustHold: [String]) -> [String] {
        var chosen = IndexSet()
        var length = 0
        for (index, sentence) in sentences.enumerated().prefix(3) {
            guard chosen.isEmpty || length + sentence.count < 330 else { break }
            chosen.insert(index)
            length += sentence.count + 1
        }
        func plain(_ text: String) -> String {
            text.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
        }
        let plainSentences = sentences.map(plain)
        for phrase in mustHold.map(plain) where !phrase.isEmpty {
            if chosen.contains(where: { plainSentences[$0].contains(phrase) }) { continue }
            if let index = plainSentences.firstIndex(where: { $0.contains(phrase) }) {
                chosen.insert(index)
            } else if let index = plainSentences.indices.dropLast().first(where: { (plainSentences[$0] + " " + plainSentences[$0 + 1]).contains(phrase) }) {
                chosen.insert(integersIn: index...(index + 1))
            }
        }
        return chosen.map { sentences[$0] }
    }
}
