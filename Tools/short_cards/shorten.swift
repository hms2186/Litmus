// Shortens only the long lines of LitmusApp/short_cards.json. A shorter line replaces the original only when nothing that
// matters is lost; every other line is left byte for byte as it was. Resumable is not needed: it is one pass.
import Foundation
import FoundationModels

public struct FlashcardItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: String, title: String, content: String, highlightedTerms: [String], promptQuestion: String
    public init(id: String, title: String, content: String, highlightedTerms: [String] = [], promptQuestion: String = "") {
        self.id = id; self.title = title; self.content = content; self.highlightedTerms = highlightedTerms; self.promptQuestion = promptQuestion
    }
}
struct ShortCard: Codable { var bullets: [String]; var terms: [String]; var source: String }

let longerThan = 25
let limitWords: Set<String> = ["not", "no", "never", "cannot", "unless", "if", "only", "without", "except", "unaffected", "maximum",
    "minimum", "believed", "thought", "held", "claimed", "argued", "assumed", "myth", "wrongly", "most", "some", "all", "may", "often",
    "usually", "nearly", "about", "at least", "more", "less", "because", "so", "but", "whereas"]
let small: Set<String> = ["a", "an", "the", "of", "in", "on", "at", "to", "and", "or", "is", "are", "was", "were", "be", "by", "for",
    "with", "as", "it", "its", "this", "that", "these", "their", "from", "which", "also", "such", "has", "have", "had", "been", "being"]

func stem(_ w: String) -> String { String(w.prefix(5)) }
func content(_ s: String) -> [String] { CardCheck.tokens(s).filter { !small.contains($0) } }

/// Why a shorter line may not replace the original, or nil when it may
func damage(_ old: String, _ new: String, sentences: [String]) -> String? {
    let oldWords = old.split(separator: " ").count, newWords = new.split(separator: " ").count
    if newWords > Int(Double(oldWords) * 0.85) { return "not shorter" }
    if !CardCheck.holds(new, in: sentences) { return "textbook check" }
    let n = CardCheck.tokens(new), nStems = Set(n.map(stem))
    for w in CardCheck.tokens(old) where w.contains(where: \.isNumber) && !n.contains(w) { return "lost number" }
    if !limitWords.intersection(CardCheck.tokens(old)).isSubset(of: Set(n)) { return "lost limiting word" }
    // Names: every capitalised word after the first
    for w in old.split(separator: " ").dropFirst() where w.first?.isUppercase == true {
        if !CardCheck.tokens(String(w)).allSatisfy({ nStems.contains(stem($0)) }) { return "lost name" }
    }
    // Every item of every list keeps at least half of its words, and the line as a whole nearly all of them
    let pieces = old.replacingOccurrences(of: " and ", with: ",").replacingOccurrences(of: " or ", with: ",")
        .components(separatedBy: CharacterSet(charactersIn: ",;:"))
    for piece in pieces {
        let words = content(piece)
        if !words.isEmpty && Double(words.filter { nStems.contains(stem($0)) }.count) < 0.5 * Double(words.count) { return "lost list item" }
    }
    let all = content(old)
    if Double(all.filter { nStems.contains(stem($0)) }.count) < 0.8 * Double(all.count) { return "lost content" }
    return nil
}

let root = URL(fileURLWithPath: CommandLine.arguments[1])
let fileURL = root.appending(path: "LitmusApp/short_cards.json")
var cards = try JSONDecoder().decode([String: ShortCard].self, from: Data(contentsOf: fileURL))
let urls = ((FileManager.default.enumerator(at: root.appending(path: "LitmusApp/Compiled"), includingPropertiesForKeys: nil)?.allObjects as? [URL]) ?? [])
    .filter { $0.lastPathComponent.hasSuffix(".compiled.json") }
let store = CompiledCurriculumStore(urls: urls)

let instructions = """
You make a textbook revision note shorter by removing only unneeded words.
Keep every fact, every item of every list, every number and name, and words such as not, only, if, some, most, maximum, because and but.
Add nothing new. Use the note's own words. Reply with the shorter note only, on one line.
"""
var tried = 0, replaced = 0, why: [String: Int] = [:]
for id in cards.keys.sorted() {
    // Rewritten cards are Litmus's own words; shortening them against the book would pull the book's wording back
    guard cards[id]?.source != "rewritten", let entry = store.entriesById[id] else { continue }
    let sentences = NLTokenizerShim.sentences(entry.concept.cardText)
    for (index, bullet) in cards[id]!.bullets.enumerated() {
        let old = bullet.trimmingCharacters(in: CharacterSet(charactersIn: "•- \t"))
        guard old.split(separator: " ").count > longerThan else { continue }
        tried += 1
        let session = LanguageModelSession(model: SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations),
                                           instructions: instructions)
        guard let reply = try? await session.respond(to: "Note: \(old)\nShorter note:",
                  options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 140)).content else { why["model refused", default: 0] += 1; continue }
        let new = (reply.split(whereSeparator: \.isNewline).first.map(String.init) ?? "")
            .replacingOccurrences(of: "Shorter note:", with: "").trimmingCharacters(in: CharacterSet(charactersIn: "•-–\"“” \t"))
        if let reason = damage(old, new, sentences: sentences) { why[reason, default: 0] += 1 } else {
            cards[id]!.bullets[index] = "• " + new
            replaced += 1
            print("OLD \(old)\nNEW \(new)\n")
        }
        if tried % 25 == 0 { print("progress \(tried)"); fflush(stdout) }
    }
}
let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
try encoder.encode(cards).write(to: fileURL)
print("finished: tried \(tried), shortened \(replaced), kept as they were \(why)")
