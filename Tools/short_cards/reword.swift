// Turns every card line that copies the textbook into short fact points, offline: the on-device model writes them and
// NaturalLanguage checks names, numbers and meaning. A line that never passes is not shown; its graded terms are listed
// instead. Resumable.
// Usage: Tools/short_cards/reword.sh [out.json] [count]   (default: LitmusApp/short_cards.json, all topics)
import Foundation
import FoundationModels
import NaturalLanguage

public struct FlashcardItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: String, title: String, content: String, highlightedTerms: [String], promptQuestion: String
    public init(id: String, title: String, content: String, highlightedTerms: [String] = [], promptQuestion: String = "") {
        self.id = id; self.title = title; self.content = content; self.highlightedTerms = highlightedTerms; self.promptQuestion = promptQuestion
    }
}

/// The longest run of the book's words a point may keep
let longestAllowed = 6
let small: Set<String> = ["a", "an", "the", "of", "in", "on", "at", "to", "and", "or", "is", "are", "was", "were", "be", "by", "for",
    "with", "as", "it", "its", "this", "that", "these", "their", "from", "which", "also", "such", "has", "have", "had", "been", "being"]
/// Words that turn a statement round or say whose view it is
let turns: Set<String> = ["not", "no", "never", "cannot", "unless", "only", "without", "except", "believed", "thought", "claimed", "myth"]
let embedding = NLEmbedding.sentenceEmbedding(for: .english)!

func stem(_ w: String) -> String { String(w.prefix(5)) }
func words(_ s: String) -> [String] { CardCheck.tokens(s) }
func contentWords(_ s: String) -> [String] { words(s).filter { !small.contains($0) } }

func longestRun(_ a: [String], _ b: [String]) -> Int {
    var best = 0, previous = [Int](repeating: 0, count: b.count + 1)
    for x in a {
        var current = [Int](repeating: 0, count: b.count + 1)
        for (j, y) in b.enumerated() where x == y { current[j + 1] = previous[j] + 1; best = max(best, current[j + 1]) }
        previous = current
    }
    return best
}

/// True when the line is the book's own wording
func copies(_ line: String, _ passage: String) -> Bool {
    let w = words(line)
    let run = longestRun(w, words(passage))
    return run > longestAllowed || (w.count > 3 && run == w.count)
}

func names(_ text: String) -> [String] {
    let tagger = NLTagger(tagSchemes: [.nameType])
    tagger.string = text
    var out: [String] = []
    tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType,
                         options: [.omitPunctuation, .omitWhitespace, .joinNames]) { tag, range in
        if tag == .personalName || tag == .placeName || tag == .organizationName { out.append(String(text[range])) }
        return true
    }
    return out
}

/// Why the points may not stand for the sentence, or nil when they may
func fault(_ old: String, _ points: [String], passage: String) -> String? {
    let new = points.joined(separator: "; ")
    let o = words(old), n = words(new), oldStems = Set(o.map(stem)), newStems = Set(n.map(stem))
    if points.contains(where: { longestRun(words($0), words(passage)) > longestAllowed }) { return "copied" }
    if n.count > o.count + 4 { return "too long" }
    if o.contains(where: { $0.contains(where: \.isNumber) && !n.contains($0) })
        || n.contains(where: { $0.contains(where: \.isNumber) && !o.contains($0) }) { return "number" }
    if turns.intersection(o) != turns.intersection(n) { return "negation" }
    if names(old).contains(where: { !words($0).allSatisfy { newStems.contains(stem($0)) } }) { return "lost name" }
    if names(new).contains(where: { !words($0).allSatisfy { oldStems.contains(stem($0)) } }) { return "new name" }
    let kept = contentWords(old)
    if Double(kept.filter { newStems.contains(stem($0)) }.count) < 0.6 * Double(kept.count) { return "left out" }
    for point in points {
        let said = contentWords(point)
        if Double(said.filter { oldStems.contains(stem($0)) }.count) < 0.7 * Double(said.count) { return "added" }
    }
    if embedding.distance(between: old, and: new, distanceType: .cosine) > 0.9 { return "meaning" }
    return nil
}

let writeRules = """
You turn one textbook sentence into short revision points, like a student's own notes.
Write facts as brief phrases, not as the book's sentence. Change the order and the joining words.
Keep every number, name and science term. Add nothing that the sentence does not say.
Write one to three points, one per line, with no bullet marks.
"""
let judgeRules = """
You check revision points against the textbook sentence they were written from.
Answer YES when a point says something the sentence does not say, or gets a cause, a subject or a limit the wrong way round.
Otherwise answer NO. Answer with one word.
"""

func ask(_ rules: String, _ prompt: String, _ options: GenerationOptions) async -> String? {
    let session = LanguageModelSession(model: SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations),
                                       instructions: rules)
    return try? await session.respond(to: prompt, options: options).content
}

func note(_ line: String, passage: String) async -> (String?, String) {
    var why = "model refused"
    for attempt in 0..<3 {
        let options = attempt == 0 ? GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 160)
            : GenerationOptions(temperature: 0.5, maximumResponseTokens: 160)
        guard let reply = await ask(writeRules, "Sentence: \(line)\nPoints:", options) else { continue }
        var points: [String] = []
        for raw in reply.split(whereSeparator: \.isNewline) {
            let point = String(raw).replacingOccurrences(of: "Points:", with: "")
                .trimmingCharacters(in: CharacterSet(charactersIn: "•-–*.\"“” \t"))
            // A point that only says again what an earlier one said is left out
            let new = Set(contentWords(point).map(stem))
            if !new.isEmpty && !new.isSubset(of: Set(points.flatMap(contentWords).map(stem))) { points.append(point) }
        }
        if points.isEmpty { continue }
        if let reason = fault(line, points, passage: passage) { why = reason; continue }
        let verdict = await ask(judgeRules, "Sentence: \(line)\nPoints: \(points.joined(separator: "; "))",
                                GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 5))
        if verdict?.uppercased().hasPrefix("NO") == true { return (points.joined(separator: "; "), "") }
        why = "judged wrong"
    }
    return (nil, why)
}

let root = URL(fileURLWithPath: CommandLine.arguments[1])
let cardsURL = root.appending(path: "LitmusApp/short_cards.json")
let argument = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : ""
let outURL = argument.isEmpty ? cardsURL : URL(fileURLWithPath: argument)
let limit = CommandLine.arguments.count > 3 ? Int(CommandLine.arguments[3]) ?? Int.max : Int.max
let urls = ((FileManager.default.enumerator(at: root.appending(path: "LitmusApp/Compiled"), includingPropertiesForKeys: nil)?.allObjects as? [URL]) ?? [])
    .filter { $0.lastPathComponent.hasSuffix(".compiled.json") }
let store = CompiledCurriculumStore(urls: urls)
var cards = (try? JSONDecoder().decode([String: ShortCard].self, from: Data(contentsOf: cardsURL))) ?? [:]
var done: [String: ShortCard] = outURL == cardsURL ? cards.filter { $0.value.source == "reworded" }
    : (try? JSONDecoder().decode([String: ShortCard].self, from: Data(contentsOf: outURL))) ?? [:]
let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
// Written over the old file topic by topic, so a run that stops loses nothing
func save() {
    let out = outURL == cardsURL ? cards.merging(done) { $1 } : done
    try! encoder.encode(out).write(to: outURL, options: .atomic)
}

var why: [String: Int] = [:], finished = 0, rewritten = 0, dropped = 0
for id in store.entriesById.keys.sorted() where done[id] == nil {
    if finished >= limit { break }
    let concept = store.entriesById[id]!.concept
    let passage = ShortCards.withoutFigureReferences(concept.cardText)
    let needed = concept.keyPoints.filter { $0.role == .core }.flatMap(\.requiredEvidence)
    // What the deck shows today
    let sentences = NLTokenizerShim.sentences(passage)
    var lines = (cards[id]?.bullets ?? []).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "•- \t")) }
        .filter { CardCheck.holds($0, in: sentences) }
    if lines.count < 2 { lines = ShortCards.passageSentences(sentences, mustHold: needed) }
    var bullets: [String] = []
    for line in lines {
        if !copies(line, passage) { bullets.append(line); continue }
        let (points, reason) = await note(line, passage: passage)
        if let points { bullets.append(points); rewritten += 1 } else { why[reason, default: 0] += 1; dropped += 1 }
    }
    // The terms the answer is graded on are always on the card
    var shown = " " + words(bullets.joined(separator: " ")).joined(separator: " ")
    var missing: [String] = []
    for term in needed where words(term).count <= longestAllowed && !missing.contains(term) {
        let t = " " + words(term).joined(separator: " ")
        if words(passage).joined(separator: " ").contains(t.dropFirst()) && !shown.contains(t) { missing.append(term); shown += t }
    }
    if bullets.count < 2 && missing.isEmpty {
        missing = Array((concept.keyPoints.flatMap(\.requiredEvidence) + names(passage)).filter { words($0).count <= longestAllowed }.prefix(6))
        if missing.isEmpty { missing = [concept.label] }
    }
    if !missing.isEmpty { bullets.append("Key terms: " + missing.joined(separator: ", ")) }
    done[id] = ShortCard(bullets: bullets.map { "• " + $0 }, terms: cards[id]?.terms ?? [], source: "reworded")
    finished += 1
    if finished % 10 == 0 { save(); print("done \(done.count)/\(store.entriesById.count): \(rewritten) rewritten, \(dropped) dropped \(why)"); fflush(stdout) }
}
save()
print("finished: \(done.count) cards, \(rewritten) rewritten, \(dropped) dropped \(why)")
