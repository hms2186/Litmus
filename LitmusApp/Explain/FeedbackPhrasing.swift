//
//  FeedbackPhrasing.swift
//  Turns the engine's check descriptions ("States that ...", "Defines X as ...") into sentences that
//  speak to the student: what they could still say, and what they already got right.
//

import Foundation

/// Pure string helpers, so callable from any thread
nonisolated enum FeedbackPhrasing {

    private static let past: [String: String] = [
        "states": "stated", "explains": "explained", "defines": "defined", "describes": "described",
        "names": "named", "lists": "listed", "identifies": "identified", "gives": "gave",
        "connects": "connected", "says": "said", "mentions": "mentioned", "compares": "compared",
        "distinguishes": "distinguished", "recognises": "recognised", "relates": "related",
        "notes": "noted", "uses": "used", "shows": "showed", "links": "linked", "contrasts": "contrasted"
    ]

    private static func split(_ criterion: String) -> (verb: String, rest: String)? {
        let trimmed = criterion.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard let space = trimmed.firstIndex(of: " ") else { return nil }
        let verb = String(trimmed[..<space])
        guard verb.lowercased().hasSuffix("s"), verb.first?.isUppercase == true else { return nil }
        return (verb, String(trimmed[trimmed.index(after: space)...]))
    }

    private static func baseForm(of verb: String) -> String {
        let v = verb.lowercased()
        if v.hasSuffix("ies") { return String(v.dropLast(3)) + "y" }
        for ending in ["shes", "ches", "sses", "xes"] where v.hasSuffix(ending) { return String(v.dropLast(2)) }
        return String(v.dropLast())
    }

    /// "States that force is a push" -> "Try to state that force is a push."
    static func missing(_ criterion: String) -> String {
        let criterion = OwnWords.shown(criterion)
        guard let (verb, rest) = split(criterion) else { return sentence(criterion) }
        return "Try to \(baseForm(of: verb)) \(rest)."
    }

    /// "States that force is a push" -> "You stated that force is a push."
    static func right(_ criterion: String) -> String {
        let criterion = OwnWords.shown(criterion)
        guard let (verb, rest) = split(criterion), let done = past[verb.lowercased()] else { return sentence(criterion) }
        return "You \(done) \(rest)."
    }

    /// The idea as a plain statement for a status row: "States that force is a push." -> "Force is a push." Whole, never cut.
    static func idea(_ criterion: String) -> String {
        let criterion = OwnWords.shown(criterion)
        // "Connects A to B" and "Compares A to B" are not sentences without their verb, so the verb stays.
        // "Defines A as B" and "Distinguishes A from B" are reworded, as "A as B" alone is broken English
        let parts = split(criterion)
        var text = parts?.rest ?? criterion
        switch parts?.verb.lowercased() {
        case "connects", "compares", "contrasts": text = criterion
        case "defines": text = meaning(text)
        case "distinguishes": text = difference(text)
        default: break
        }
        var cleaned = text.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        if cleaned.hasPrefix("that ") { cleaned = String(cleaned.dropFirst(5)) }
        guard let first = cleaned.first else { return criterion }
        return first.uppercased() + cleaned.dropFirst()
    }

    /// "a combination reaction as two substances..." -> "Meaning of a combination reaction: two substances..."
    private static func meaning(_ rest: String) -> String {
        guard let (term, definition) = divide(rest, at: " as ") else { return "Meaning of " + rest }
        return "Meaning of \(term): \(definition)"
    }

    /// "roasting from calcination" -> "The difference between roasting and calcination"
    private static func difference(_ rest: String) -> String {
        guard let (first, second) = divide(rest, at: " from ") else { return "How these differ: " + rest }
        return "The difference between \(first) and \(second)"
    }

    /// Splits at the first `word` that is outside brackets and is not part of "such as"
    private static func divide(_ text: String, at word: String) -> (String, String)? {
        var from = text.startIndex
        while let found = text.range(of: word, range: from..<text.endIndex) {
            let before = text[..<found.lowerBound]
            let open = before.filter { $0 == "(" }.count - before.filter { $0 == ")" }.count
            if open == 0 && !before.hasSuffix(" such") && !before.hasSuffix(" known") {
                return (String(before), String(text[found.upperBound...]))
            }
            from = found.upperBound
        }
        return nil
    }

    /// The note for the review line: the idea without its leading verb. Kept whole, because the screen that shows it
    /// wraps it, and a line ending in "…" has nothing behind it to open.
    static func shortNote(_ criterion: String) -> String {
        let criterion = OwnWords.shown(criterion)
        let text = split(criterion)?.rest ?? criterion
        let cleaned = text.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        let note = cleaned.hasPrefix("that ") ? String(cleaned.dropFirst(5)) : cleaned
        return note
    }

    private static func sentence(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return trimmed }
        let capitalised = first.uppercased() + trimmed.dropFirst()
        return capitalised.hasSuffix(".") || capitalised.hasSuffix("?") || capitalised.hasSuffix("!") ? capitalised : capitalised + "."
    }
}
