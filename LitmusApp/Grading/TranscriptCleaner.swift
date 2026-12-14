//
//  TranscriptCleaner.swift
//  Speech recognisers hear the topic's own words wrongly ("Photo-industrialization" for "proto-industrialisation",
//  "pheasants" for "peasants"), and the model then cannot tell whether the student defined the term, so a correct spoken
//  answer lands on the review screen while the same words typed pass. This puts such near-misses back to the term the
//  chapter itself uses, before grading. It only ever changes a word to a word of this chapter's compiled vocabulary, and
//  only when the two are one or two letters apart; everything else the student said is left as it was. A word the
//  dictionary knows is left alone unless it is long and differs by one "h" ("pheasants", but never "planet"). Another
//  form of the word ("Indian", "India"), a letter that changes the meaning ("sulphite", "sulphate") and anything with a
//  number in it are never touched.
//

import Foundation
import NaturalLanguage

nonisolated enum TranscriptCleaner {

    /// The words of the concept's label, its evidence phrases and the chapter vocabulary (lowercased, 5+ letters).
    static func terms(concept: CompiledConcept, vocabulary: [String]) -> Set<String> {
        var phrases = vocabulary + concept.keyPoints.flatMap(\.requiredEvidence) + [concept.label]
        phrases += concept.misconceptions.map(\.wrong)
        var result = Set<String>()
        for phrase in phrases {
            for raw in phrase.lowercased().split(whereSeparator: { $0.isWhitespace }) {
                let word = raw.trimmingCharacters(in: .punctuationCharacters.subtracting(CharacterSet(charactersIn: "-")))
                if word.count >= 5 { result.insert(word) }
            }
        }
        return result
    }

    private static let ordinals = ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth",
                                   "eleventh", "twelfth", "thirteenth", "fourteenth", "fifteenth", "sixteenth", "seventeenth",
                                   "eighteenth", "nineteenth", "twentieth"]

    /// "17th" -> "seventeenth": recognisers write ordinals as digits, the textbook (and its checks) spell them out.
    static func spellOutOrdinals(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"\b(\d{1,2})(?:st|nd|rd|th)\b"#) else { return text }
        var result = text
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let whole = Range(match.range, in: text), let digits = Range(match.range(at: 1), in: text),
                  let n = Int(text[digits]), (1...20).contains(n) else { continue }
            result.replaceSubrange(whole, with: ordinals[n - 1])
        }
        return result
    }

    static func clean(_ text: String, concept: CompiledConcept, vocabulary: [String]) -> String {
        let text = spellOutOrdinals(text)
        let known = terms(concept: concept, vocabulary: vocabulary)
        guard !known.isEmpty else { return text }
        let byFirstLetter = Dictionary(grouping: known, by: { $0.first! })
        let english = NLEmbedding.wordEmbedding(for: .english)
        var out: [String] = []
        for piece in text.split(separator: " ", omittingEmptySubsequences: false) {
            out.append(snap(String(piece), known: known, byFirstLetter: byFirstLetter, english: english))
        }
        return out.joined(separator: " ")
    }

    /// Endings that name different things on the same stem: salts, carbon compounds, sugars and their enzymes.
    private static let meaningEndings: [[String]] = [["ate", "ite", "ide", "ine"], ["ane", "ene", "yne"], ["ol", "al", "one"], ["ose", "ase"]]

    /// The word with the spellings that sound alike in Indian English written one way.
    static func sounds(_ word: String) -> String {
        var key = word.lowercased().filter(\.isLetter)
        for (from, to) in [("chh", "ch"), ("sch", "sk"), ("ph", "f"), ("bh", "b"), ("dh", "d"), ("th", "t"), ("kh", "k"), ("gh", "g"),
                           ("jh", "j"), ("sh", "s"), ("ck", "k"), ("q", "k"), ("w", "v"), ("z", "j"), ("ee", "i"), ("oo", "u"), ("aa", "a")] {
            key = key.replacingOccurrences(of: from, with: to)
        }
        return key.reduce(into: "") { if $0.last != $1 { $0.append($1) } }
    }

    /// Whether `heard` is the term with another ending ("Indian" for "India", "satyagrahi" for "satyagraha"): already
    /// the right word, said as the student meant it. Spellings that sound alike are not another form.
    static func isAnotherForm(_ heard: String, of term: String) -> Bool {
        func stem(_ word: String) -> String {
            var w = spelling(word)
            for possessive in ["'s", "\u{2019}s", "'", "\u{2019}"] where w.hasSuffix(possessive) { w.removeLast(possessive.count); break }
            return w.hasSuffix("s") ? String(w.dropLast()) : w
        }
        let a = stem(heard), b = stem(term)
        if a == b { return true }
        if b == a + "a" || b == a + "h" || sounds(a) == sounds(b) { return false }  // "satyagrah", "Jallianwalla"
        let same = zip(a, b).prefix { $0 == $1 }.count
        return same >= 4 && same >= max(a.count, b.count) - 3
    }

    /// Whether two spellings a letter or two apart are two different things, so one must never be read as the other.
    static func differsInMeaning(_ a: String, _ b: String) -> Bool {
        let (short, long) = a.count <= b.count ? (a, b) : (b, a)
        if ["a", "an", "un", "in", "im", "il", "ir", "non", "dis", "de", "anti", "mis"].contains(where: { $0 + short == long }) { return true }
        let x = a.hasSuffix("s") ? String(a.dropLast()) : a, y = b.hasSuffix("s") ? String(b.dropLast()) : b
        return meaningEndings.contains { family in
            family.contains { first in
                guard x.hasSuffix(first), x.count > first.count + 2 else { return false }
                return family.contains { $0 != first && x.dropLast(first.count) + $0 == y }
            }
        }
    }

    private static func snap(_ piece: String, known: Set<String>, byFirstLetter: [Character: [String]], english: NLEmbedding?) -> String {
        // Keep the punctuation around the word
        let letters = CharacterSet.letters.union(CharacterSet(charactersIn: "-"))
        guard let start = piece.firstIndex(where: { $0.unicodeScalars.allSatisfy(letters.contains) }),
              let end = piece.lastIndex(where: { $0.unicodeScalars.allSatisfy(letters.contains) }), start <= end else { return piece }
        let prefix = String(piece[..<start]), core = String(piece[start...end]), suffix = String(piece[piece.index(after: end)...])
        let lower = core.lowercased()
        guard lower.count >= 6, !known.contains(lower), let first = lower.first, let candidates = byFirstLetter[first] else { return piece }
        // A real word is taken for a mishearing only when it is long; without the dictionary every word counts as real
        let real = english?.contains(lower) ?? true
        if real, lower.count < 8 { return piece }
        // A number is part of a name ("Chandrayaan-3", "chlorine-37")
        if piece.contains(where: \.isNumber) { return piece }
        let allowed = lower.count >= 12 ? 2 : 1
        var best: (term: String, distance: Int)?
        for term in candidates where abs(term.count - lower.count) <= 2 && !differsInMeaning(lower, term)
            && !isAnotherForm(lower, of: term) {
            // Between two real words only a dropped or added "h" is a mishearing: "pheasants", but not "extensive"
            if real, abs(term.count - lower.count) != 1 || term.filter({ $0 != "h" }) != lower.filter({ $0 != "h" }) { continue }
            let d = distance(spelling(lower), spelling(term))
            if d <= allowed, d < (best?.distance ?? Int.max) { best = (term, d) }
        }
        guard let match = best else { return piece }
        let replaced = core.first?.isUppercase == true ? match.term.prefix(1).uppercased() + match.term.dropFirst() : match.term
        return prefix + replaced + suffix
    }

    /// "industrialization" and "industrialisation" are the same word here.
    private static func spelling(_ word: String) -> String {
        word.replacingOccurrences(of: "ization", with: "isation").replacingOccurrences(of: "ize", with: "ise")
    }

    private static func distance(_ a: String, _ b: String) -> Int {
        let x = Array(a), y = Array(b)
        if x.isEmpty { return y.count }
        if y.isEmpty { return x.count }
        var previous = Array(0...y.count)
        for i in 1...x.count {
            var current = [i] + Array(repeating: 0, count: y.count)
            for j in 1...y.count {
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1))
            }
            previous = current
        }
        return previous[y.count]
    }
}
