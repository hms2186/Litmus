//
//  ShortCards.swift
//  The few-bullet text of each deck card. short_cards.json is made offline by Tools/short_cards/run.sh with the same
//  on-device model the Explain screen uses. Each bullet is checked again here, with the same `CardCheck`, before it is
//  shown. A concept with fewer than two bullets left shows whole sentences of its passage instead: the first ones, and
//  any later one that holds something the learner needs to say to pass.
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
        var bullets = (all[conceptId]?.bullets ?? []).filter {
            CardCheck.holds($0.trimmingCharacters(in: CharacterSet(charactersIn: "•- \t")), in: sentences)
        }
        let terms = all[conceptId]?.terms ?? []
        if bullets.count < 2 {
            bullets = passageSentences(sentences, mustHold: mustHold)
        }
        let lines = bullets.map { line -> String in
            var text = line.trimmingCharacters(in: CharacterSet(charactersIn: "•- \t"))
            if let last = text.last, !".!?…".contains(last) { text += "." }
            return text
        }
        return (lines.isEmpty ? passage : lines.joined(separator: " "), terms)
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
