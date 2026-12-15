//
//  RubricMatrix.swift
//  Feynman Tutor Engine - PARAKH proficiency levels, decided by evidence in the student's own words.
//
//  PARAKH Rashtriya Sarvekshan 2024 (Analysis Framework, section 6.2) reports three proficiency levels:
//    Basic       - partial knowledge and skills
//    Proficient  - solid understanding and ability to apply core concepts
//    Advanced    - high competence, including application and synthesis
//  The framework gives the levels and their descriptors, not a scoring recipe for spoken answers, so the mapping
//  below is this app's own, stated here so it can be reviewed:
//    Basic       <- .partial, .notYet (some key ideas stated, the core not yet)
//    Proficient  <- .likelyMastered   (every core key point is evidenced and the 70% bar is met, but at least one
//                                      idea is supported by the student's own words only, not confirmed by the model)
//    Advanced    <- .mastered         (every core key point is confirmed by the model with a verified quote)
//
//  The on-device model can say "no" to an idea the student did state (a false no). The Rule Engine's pass bar is
//  strict, so one false no on a core idea sent correct explanations to the review screen. This file lets the
//  textbook evidence the compiled curriculum already lists for each idea overrule such a "no", and only when the
//  student really said it: the phrase is in the answer, not negated, and the answer is not a list of keywords.
//  An evidence-supported idea is stored with source .lexical, so the Rule Engine can never turn it into Mastered:
//  the best result it can give is Likely mastered (Proficient). Nothing here calls the model.
//

import Foundation
import NaturalLanguage

nonisolated enum ParakhLevel: String, Sendable, Equatable {
    case basic, proficient, advanced
}

nonisolated enum RubricMatrix {

    /// The proficiency level an outcome stands for, or nil when the answer was not graded on its merits.
    static func level(of outcome: EvaluationOutcome) -> ParakhLevel? {
        switch outcome {
        case .mastered: .advanced
        case .likelyMastered: .proficient
        case .partial, .notYet, .needsClarification, .needsCorrection: .basic
        case .notGradable, .offTopic: nil
        }
    }

    private static func sentences(of text: String) -> [String] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        return tokenizer.tokens(for: text.startIndex..<text.endIndex).map { String(text[$0]) }
    }

    /// Turns a model "no" or "uncertain" on an evidence check into a yes when the student's own words contain the
    /// textbook evidence for it. Returns the IDs it changed.
    ///
    /// Only checks the curriculum compiler marked as checkable by evidence (`lexical == .evidence`) are eligible;
    /// relevance, cause links and misconception checks never are. A stated misconception on the same key point
    /// blocks it, and nothing changes when the answer reads as a list of keywords.
    @discardableResult
    static func supportWithEvidence(
        _ results: inout ResultSet,
        concept: CompiledConcept,
        catalog: [String: GradableCheck],
        transcript: String,
        keywordStuffing: Bool,
        round: Int = 0
    ) -> [String] {
        guard !keywordStuffing else { return [] }
        // Evidence counts only inside a statement: a sentence that has a verb. A phrase in a list of terms proves nothing.
        let statements = sentences(of: transcript).filter(CodeGrader.hasFiniteVerb)
        guard !statements.isEmpty else { return [] }
        let tokens = statements.flatMap(LexicalGrader.tokenize)
        var changed: [String] = []
        for keyPoint in concept.keyPoints {
            let statedMisconception = concept.misconceptions.contains { misconception in
                misconception.keyPointIds.contains(keyPoint.id)
                    && results[misconception.checkId]?.state == .yes
                    && results[misconception.checkId]?.corrected != true
            }
            if statedMisconception { continue }
            for check in keyPoint.checks {
                guard let current = results[check.id], current.state != .yes,
                      current.source == .model || current.source == .omitted,
                      let gradable = catalog[check.id], gradable.kind == .keyPoint, gradable.lexical == .evidence,
                      LexicalGrader.evidence(gradable.evidence, in: tokens) == .found
                else { continue }
                var supported = CheckResult(state: .yes, source: .lexical, round: round)
                supported.history = current.history + [
                    CheckHistoryEntry(round: round, state: .yes, source: .lexical, event: .newEvidence)
                ]
                results[check.id] = supported
                changed.append(check.id)
            }
        }
        return changed
    }

    // MARK: - Named list items

    /// Asked about one item of a list at a time, the model often hands the question back in place of the student's words, or
    /// takes only one of two items said in one breath. Once it has accepted an item of a "name any two" point:
    /// - an item listed with that one ("the Pacific and Atlantic oceans") is ticked, and
    /// - an item it left uncertain is ticked when a statement of the answer names it, not negated.
    /// Without an item the model accepted nothing is ticked, and a list of terms stays a list of terms.
    @discardableResult
    static func confirmNamedItems(_ results: inout ResultSet, concept: CompiledConcept, transcript: String) -> [String] {
        guard !CodeGrader.isTermList(transcript) else { return [] }
        let statements = sentences(of: transcript).filter(CodeGrader.hasFiniteVerb)
        var changed: [String] = []
        for keyPoint in concept.keyPoints {
            guard case .minCount = keyPoint.passRule, keyPoint.checks.count > 1 else { continue }
            let accepted = Set(keyPoint.checks.indices.filter {
                results[keyPoint.checks[$0].id]?.state == .yes && results[keyPoint.checks[$0].id]?.source == .model
            })
            guard !accepted.isEmpty else { continue }
            if concept.misconceptions.contains(where: { $0.keyPointIds.contains(keyPoint.id) && results[$0.checkId]?.state == .yes
                && results[$0.checkId]?.corrected != true }) { continue }
            let criteria = keyPoint.checks.map { LexicalGrader.tokenize($0.criterion) }
            // The words every item shares are the frame of the question ("Names … as a glacial landform")
            let frame = criteria.dropFirst().reduce(Set(criteria[0])) { $0.intersection($1) }
            let items = criteria.map { words in words.filter { !frame.contains($0) } }
            var named: Set<Int> = []
            for sentence in statements {
                named.formUnion(itemsListed(with: accepted, items: items, in: sentence))
                let tokens = LexicalGrader.tokenize(sentence)
                for (index, item) in items.enumerated() where results[keyPoint.checks[index].id]?.state == .uncertain
                    && results[keyPoint.checks[index].id]?.source == .model && (1...4).contains(item.count) {
                    if LexicalGrader.evidence([item.joined(separator: " ")], in: tokens, minimum: 1) == .found { named.insert(index) }
                }
            }
            for index in named.sorted() {
                let id = keyPoint.checks[index].id
                guard results[id]?.state != .yes else { continue }
                results[id]?.state = .yes
                results[id]?.source = .lexical
                changed.append(id)
            }
        }
        return changed
    }

    private static let listJoiners: Set<String> = [",", "and", "or", "the", "a", "an", "also", "as", "well"]

    /// The items said in one list with an accepted one: only commas, "and", "or" and articles between them. A sentence
    /// with any "not" or "no" in it is left alone.
    private static func itemsListed(with accepted: Set<Int>, items: [[String]], in sentence: String) -> Set<Int> {
        var tokens: [String] = []
        for part in sentence.split(separator: ",") {
            if !tokens.isEmpty { tokens.append(",") }
            tokens += LexicalGrader.tokenize(String(part))
        }
        guard !tokens.contains(where: LexicalGrader.negations.contains) else { return [] }
        var mentions: [(start: Int, end: Int, item: Int)] = []
        for (index, item) in items.enumerated() where (1...4).contains(item.count) && tokens.count >= item.count {
            for start in 0...(tokens.count - item.count) where Array(tokens[start..<start + item.count]) == item {
                mentions.append((start, start + item.count, index))
            }
        }
        var listed: Set<Int> = []
        var group: Set<Int> = []
        var end = 0
        for mention in mentions.sorted(by: { $0.start < $1.start }) {
            let between = mention.start >= end ? tokens[end..<mention.start] : []
            let linked = between.contains { $0 == "," || $0 == "and" || $0 == "or" } && between.allSatisfy(listJoiners.contains)
            if !linked {
                if !group.isDisjoint(with: accepted) { listed.formUnion(group) }
                group = []
            }
            group.insert(mention.item)
            end = mention.end
        }
        if !group.isDisjoint(with: accepted) { listed.formUnion(group) }
        return listed
    }

    // MARK: - Phrasing support

    /// Longest answer, in words, in which a generated phrasing rule must also hear every part of the point. A rule holds three
    /// or four words of a criterion and they can all sit in one half of a two-part point, so a short answer could be ticked for
    /// a half it never said. A longer answer usually says each part in words the rule does not list, and is left alone.
    /// The limit is measured on recorded answers (docs/MODEL_REPORT.md section 8zg).
    static let shortAnswerWords = 90

    /// Whether the answer uses at least one telling word of every part of a criterion that has two or more parts.
    /// `tokens` are the answer's words and their base forms.
    static func hearsEveryPart(of criterion: String, in tokens: Set<String>) -> Bool {
        let parts = ideaParts(of: criterion)
        guard parts.count > 1 else { return true }
        return tellingWords(of: parts).allSatisfy { telling in telling.isEmpty || telling.contains { isHeard($0, in: tokens) } }
    }

    /// A long word is heard in any word that starts with its first six letters; a short one only as itself.
    private static func isHeard(_ word: String, in tokens: Set<String>) -> Bool {
        if word.count > 5 { return tokens.contains { $0.hasPrefix(word.prefix(6)) } }
        // The tokenizer drops a final "s", so "parties" arrives as "partie" and "boxes" as "boxe".
        return tokens.contains(word) || tokens.contains(word + "e") || (word.hasSuffix("y") && tokens.contains(word.dropLast() + "ie"))
    }

    /// The words that tell each part of a criterion from the others: not too general, and in no other part.
    private static func tellingWords(of parts: [[String]]) -> [[String]] {
        func stem(_ word: String) -> String { String(word.prefix(5)) }
        return parts.indices.map { index in
            let elsewhere = parts.indices.filter { $0 != index }.flatMap { parts[$0] }
            return parts[index].filter { word in
                !emptyWords.contains(word) && !elsewhere.contains { $0.hasPrefix(stem(word)) || word.hasPrefix(stem($0)) }
            }
        }
    }

    /// For a criterion of two or more parts that an answer says in different sentences: the sentence of `transcript` that
    /// speaks most to each part, in the answer's order. Nil when a part has no sentence, when one sentence serves every part
    /// (the quote check has already read it), when a chosen sentence states nothing, or when no sentence would be left out.
    /// A word of the topic's own name (`topic`) does not show that a part was said: every answer on the topic has it.
    static func sentences(speakingToEachPartOf criterion: String, topic: String, in transcript: String) -> String? {
        let parts = ideaParts(of: criterion)
        guard parts.count > 1 else { return nil }
        let statements = sentences(of: transcript).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard statements.count > 1 else { return nil }
        let tokens = statements.map { sentence in
            let words = LexicalGrader.tokenize(sentence)
            return Set(words + lemmaTokens(words))
        }
        let topicWords = Set(LexicalGrader.tokenize(topic))
        var chosen: Set<Int> = []
        for (index, telling) in tellingWords(of: parts).enumerated() {
            let own = telling.filter { !isHeard($0, in: topicWords) }
            let words = own.isEmpty ? parts[index] : own
            let scores = tokens.map { sentence in words.filter { isHeard($0, in: sentence) }.count }
            guard let best = scores.max(), best > 0,
                  // Two sentences that serve a part equally: the one no other part has taken
                  let pick = scores.indices.first(where: { scores[$0] == best && !chosen.contains($0) }) ?? scores.firstIndex(of: best)
            else { return nil }
            chosen.insert(pick)
        }
        let picked = chosen.sorted().map { statements[$0] }
        guard picked.count > 1, picked.count < statements.count, picked.allSatisfy(CodeGrader.hasFiniteVerb) else { return nil }
        return picked.joined(separator: " ")
    }

    // MARK: - Examples an answer named

    /// The things a criterion gives as examples ("such as a, b or c"), each as its content words. Empty when it gives none.
    /// A piece of more than five content words is the rest of the sentence, not an example, and ends the list.
    static func exampleItems(in criterion: String) -> [[String]] {
        guard let marker = criterion.firstMatch(of: #/\b(?:such as|for example|for instance|e\.g\.|including)/#) else { return [] }
        let tail = criterion[marker.range.upperBound...].prefix { $0 != ")" && $0 != ";" }
        var items: [[String]] = []
        for piece in tail.split(separator: #/,\s+(?:or\s+|and\s+)?|\s+\b(?:or|and)\b\s+/#) {
            let words = LexicalGrader.tokenize(String(piece)).filter { $0.count > 2 && !functionWords.contains($0) && !emptyWords.contains($0) }
            guard words.count <= 5 else { break }
            if !words.isEmpty { items.append(words) }
        }
        return items
    }

    /// How many of a criterion's examples `transcript` names. A word of the topic's name, of the claim before the examples,
    /// or shared by two examples does not show which example was meant, nor does a short word of a longer example ("job" of
    /// "job security").
    static func examplesNamed(in criterion: String, topic: String, by transcript: String) -> Int {
        let items = exampleItems(in: criterion)
        guard items.count > 1 else { return 0 }
        let words = LexicalGrader.tokenize(transcript)
        let tokens = Set(words + lemmaTokens(words))
        let claim = criterion.firstMatch(of: #/\b(?:such as|for example|for instance|e\.g\.|including)/#).map { String(criterion[..<$0.range.lowerBound]) } ?? ""
        let general = Set(LexicalGrader.tokenize(topic + " " + claim))
        return items.indices.filter { index in
            let elsewhere = Set(items.indices.filter { $0 != index }.flatMap { items[$0] })
            let long = items[index].filter { $0.count > 3 }
            return (long.isEmpty ? items[index] : long).contains { !elsewhere.contains($0) && !isHeard($0, in: general) && isHeard($0, in: tokens) }
        }.count
    }

    /// The content words of each part of a criterion: its clauses, without the leading verb ("States that"), brackets and
    /// examples. A lone word ("treaties and new rules") is not a part of its own.
    static func ideaParts(of criterion: String) -> [[String]] {
        var claim = criterion.replacing(#/^\s*(?:Says|States|Names|Explains|Describes|Gives|Mentions|Notes|Identifies|Defines|Lists|Shows|Distinguishes|Compares)(?:\s+(?:both\s+)?that)?\s+/#, with: "")
        claim = claim.replacing(#/\([^)]*\)/#, with: "")
        if let example = claim.firstMatch(of: #/\b(?:such as|for example|for instance|e\.g\.)/#) { claim = String(claim[..<example.range.lowerBound]) }
        let joint = #/\s*[;:]\s*|,?\s+\b(?:and|while|whereas|but|which|because|yet|although|though)\b\s+|,\s+so\b\s+|\s+so that\s+|,\s+(?=then\b|not\b)/#
        var parts: [[String]] = []
        for piece in claim.split(separator: joint) {
            let words = LexicalGrader.tokenize(String(piece)).filter { ($0.count > 3 || $0.allSatisfy(\.isNumber)) && !functionWords.contains($0) }
            if let last = parts.last, words.count < 2 || last.count < 2 {
                parts[parts.count - 1] = last + words
            } else {
                parts.append(words)
            }
        }
        return parts
    }

    /// Words that carry no part of a claim.
    private static let functionWords: Set<String> = [
        "were", "been", "being", "with", "their", "this", "these", "those", "from", "such", "example", "something", "which", "when", "where", "than", "also",
        "each", "both", "about", "between", "into", "more", "most", "only", "never", "that", "there", "then", "they", "them", "have",
        "does", "over", "under", "down", "very", "much", "many", "other", "another", "same", "state", "mention", "explain", "describe",
        "define", "give", "note", "identify", "name", "list", "show", "called", "known", "named", "mean", "made", "make",
    ]

    /// Words too general to show that a part was said.
    private static let emptyWords: Set<String> = [
        "become", "cause", "bring", "allow", "help", "form", "used", "take", "give", "lead", "provide", "include", "result", "keep",
        "work", "need", "three", "four", "first", "second", "such", "still", "even", "different", "thing", "way",
    ]

    /// Lifts a model "no" or "uncertain" on an opted-in check (compiled `acceptedPhrasings`) to a lexical yes when ONE statement
    /// of the answer (a sentence with a finite verb) contains every anchor group of one accepted phrasing. Same guards as
    /// `supportWithEvidence`: nothing on a keyword list, a stated and uncorrected misconception on the key point blocks it, and
    /// the result is `.lexical`, so the outcome can reach Likely mastered but never Mastered. Returns the IDs it changed.
    @discardableResult
    static func supportWithPhrasing(
        _ results: inout ResultSet,
        concept: CompiledConcept,
        catalog: [String: GradableCheck],
        transcript: String,
        keywordStuffing: Bool,
        round: Int = 0,
        includeGenerated: Bool = true,
        modelAgrees: Set<String> = []
    ) -> [String] {
        // The coordinator passes its own keyword-stuffing verdict; checking again (and refusing a term list, which can meet no criterion) keeps this safe when called alone.
        guard !keywordStuffing, !CodeGrader.isKeywordStuffing(transcript), !CodeGrader.isTermList(transcript) else { return [] }
        let statements = sentences(of: transcript).filter(CodeGrader.hasFiniteVerb).map(LexicalGrader.tokenize)
        guard !statements.isEmpty else { return [] }
        // Base forms are only worked out when some rule asks for them
        let lemmaStatements = catalog.values.contains(where: { $0.phrasings.contains { $0.lemma == true } }) ? statements.map(lemmaTokens) : statements
        // A short answer is also held to every part of the point before a generated rule may tick it
        let isShort = transcript.split(whereSeparator: \.isWhitespace).count <= shortAnswerWords
        let answerTokens = LexicalGrader.tokenize(transcript)
        let heard = isShort ? Set(answerTokens + lemmaTokens(answerTokens)) : []
        var changed: [String] = []
        for keyPoint in concept.keyPoints {
            let statedMisconception = concept.misconceptions.contains { misconception in
                misconception.keyPointIds.contains(keyPoint.id)
                    && results[misconception.checkId]?.state == .yes
                    && results[misconception.checkId]?.corrected != true
            }
            if statedMisconception { continue }
            for check in keyPoint.checks {
                guard let current = results[check.id], current.state != .yes,
                      current.source == .model || current.source == .omitted,
                      let gradable = catalog[check.id], gradable.kind == .keyPoint, !gradable.phrasings.isEmpty,
                      // A rule reads words, not their order: on a point that says which side is which the model must agree
                      !dependsOnWordOrder(gradable.criterion) || modelAgrees.contains(check.id) else { continue }
                let everyPartHeard = !isShort || hearsEveryPart(of: gradable.criterion, in: heard)
                guard statements.indices.contains(where: { index in
                          gradable.phrasings.contains { rule in
                              (rule.generated == true ? includeGenerated && everyPartHeard : true)
                                  && matches(rule, surface: statements[index], lemmas: lemmaStatements[index])
                          }
                      })
                else { continue }
                var supported = CheckResult(state: .yes, source: .lexical, round: round)
                supported.history = current.history + [
                    CheckHistoryEntry(round: round, state: .yes, source: .lexical, event: .newEvidence)
                ]
                results[check.id] = supported
                changed.append(check.id)
            }
        }
        return changed
    }

    /// The points where a rule fits the answer but may tick only if the model agrees (`dependsOnWordOrder`).
    static func ruleMatchesNeedingTheModel(_ results: ResultSet, concept: CompiledConcept, catalog: [String: GradableCheck], transcript: String,
                                           keywordStuffing: Bool, includeGenerated: Bool = true) -> [String] {
        var trial = results
        return supportWithPhrasing(&trial, concept: concept, catalog: catalog, transcript: transcript, keywordStuffing: keywordStuffing,
                                   includeGenerated: includeGenerated, modelAgrees: Set(catalog.keys))
            .filter { catalog[$0].map { dependsOnWordOrder($0.criterion) } == true }
    }

    /// True when the same words said the other way round would be a different claim: a comparison, "from … to", one thing
    /// set against another, a share or a rank, two directions of change, or a proportion.
    static func dependsOnWordOrder(_ criterion: String) -> Bool {
        criterion.contains(#/\bthan\b|\bcompared (?:to|with)\b|\bfrom\b.+\b(?:to|into)\b|\b(?:changes?|turns?|converts?|converted|changed|transforms?) (?:in)?to\b/#.ignoresCase())
            || criterion.contains(#/\b(?:while|whereas)\b|,\s*but\b|\bmostly\b|\bfollowed by\b|\bnext\b|\bfirst\b.+\bthen\b|\bmajority\b.+\bminority\b/#.ignoresCase())
            || criterion.contains(#/\b(?:increases?|rises?|falls?|decreases?)\b.+\b(?:increases?|rises?|falls?|decreases?)\b|\bdirectly proportional|\binversely/#.ignoresCase())
    }

    /// Every anchor group needs a phrase in this one sentence, and that occurrence must not have a negation word in the
    /// words just before it (the window `LexicalGrader.evidence` uses).
    static func matches(_ rule: PhrasingRule, in tokens: [String]) -> Bool {
        matches(rule, surface: tokens, lemmas: tokens)
    }

    /// `surface` are the sentence's tokens (`LexicalGrader.tokenize`); `lemmas` are the same tokens in base form (`lemmaTokens`).
    /// A rule with `lemma == true` compares base forms. A phrase ending in "*" matches any word that starts with it.
    static func matches(_ rule: PhrasingRule, surface: [String], lemmas: [String]) -> Bool {
        let useLemma = rule.lemma == true && lemmas.count == surface.count
        let tokens = useLemma ? lemmas : surface
        /// Start positions of `phrase` in the sentence, honouring "*" on the last word.
        func starts(of phrase: String) -> [Int] {
            let star = phrase.trimmingCharacters(in: .whitespaces).hasSuffix("*")
            let words = useLemma && !star ? lemmaTokens(LexicalGrader.tokenize(phrase)) : LexicalGrader.tokenize(phrase)
            guard !words.isEmpty, words.count <= tokens.count else { return [] }
            return (0...(tokens.count - words.count)).filter { start in
                words.indices.allSatisfy { offset in
                    let word = words[offset], index = start + offset
                    let candidates = useLemma ? [lemmas[index], surface[index]] : [surface[index]]
                    return star && offset == words.count - 1 ? candidates.contains { $0.hasPrefix(word) } : candidates.contains(word)
                }
            }
        }
        // A sentence that names an excluded phrase (an opposite idea) never lifts the check
        for phrase in rule.exclude ?? [] where !starts(of: phrase).isEmpty { return false }
        return !rule.all.isEmpty && rule.all.allSatisfy { group in
            group.contains { phrase in
                starts(of: phrase).contains { start in
                    !surface[max(0, start - LexicalGrader.negationWindow)..<start].contains(where: LexicalGrader.negations.contains)
                }
            }
        }
    }

    /// Base forms of already-tokenised words (NaturalLanguage lemmatiser), one per input word. Negation words and numbers stay as
    /// written; a word the tagger has no lemma for stays as written. If the tagger splits the words differently, the input is
    /// returned unchanged so positions never shift.
    static func lemmaTokens(_ tokens: [String]) -> [String] {
        guard !tokens.isEmpty else { return tokens }
        let text = tokens.joined(separator: " ")
        let tagger = NLTagger(tagSchemes: [.lemma])
        tagger.string = text
        var lemmas: [String] = []
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lemma,
                             options: [.omitPunctuation, .omitWhitespace]) { tag, range in
            let word = String(text[range])
            let lemma = tag?.rawValue.lowercased() ?? word
            lemmas.append(LexicalGrader.negations.contains(word) || word.contains(where: \.isNumber) ? word : (lemma.isEmpty ? word : lemma))
            return true
        }
        return lemmas.count == tokens.count ? lemmas : tokens
    }

    // MARK: - Meaning support (NLEmbedding)

    /// How close, in Apple's English sentence-embedding space, a statement must be to a check's criterion to count as saying
    /// it. Cosine distance: 0 is the same meaning. Chosen on the labelled answers (see Tools/model_experiments, mode "semdist").
    static var semanticDistanceLimit: Double = 0.55

    /// The closest cosine distance between the criterion and any statement of the answer (nil without an embedding).
    static func semanticDistance(criterion: String, statements: [String]) -> Double? {
        // NLEmbedding is not safe for concurrent use, so each call makes its own instance
        guard !statements.isEmpty, let embedding = NLEmbedding.sentenceEmbedding(for: .english) else { return nil }
        var best: Double?
        for statement in statements {
            let distance = embedding.distance(between: criterion, and: statement, distanceType: .cosine)
            if distance.isFinite, best == nil || distance < best! { best = distance }
        }
        return best
    }

    /// Like `supportWithEvidence`, for a student who explained an idea in everyday words: a model "no" or "uncertain" becomes a
    /// yes when one of the student's statements (a sentence with a verb, and no negation) means nearly the same as the
    /// criterion according to `NLEmbedding.sentenceEmbedding`. Same limits as the evidence support: only evidence-checkable
    /// key points, nothing when a misconception on that key point was stated, nothing for a list of keywords, and the result has
    /// source `.lexical`, so it can reach Likely mastered at best and never Mastered.
    @discardableResult
    static func supportWithMeaning(
        _ results: inout ResultSet,
        concept: CompiledConcept,
        catalog: [String: GradableCheck],
        transcript: String,
        keywordStuffing: Bool,
        round: Int = 0
    ) -> [String] {
        guard !keywordStuffing else { return [] }
        let statements = sentences(of: transcript).filter(CodeGrader.hasFiniteVerb).filter { sentence in
            !LexicalGrader.tokenize(sentence).contains(where: LexicalGrader.negations.contains)
        }
        guard !statements.isEmpty else { return [] }
        var changed: [String] = []
        for keyPoint in concept.keyPoints {
            let statedMisconception = concept.misconceptions.contains { misconception in
                misconception.keyPointIds.contains(keyPoint.id)
                    && results[misconception.checkId]?.state == .yes
                    && results[misconception.checkId]?.corrected != true
            }
            if statedMisconception { continue }
            for check in keyPoint.checks {
                guard let current = results[check.id], current.state != .yes,
                      current.source == .model || current.source == .omitted,
                      let gradable = catalog[check.id], gradable.kind == .keyPoint, gradable.lexical == .evidence,
                      let distance = semanticDistance(criterion: gradable.criterion, statements: statements),
                      distance <= semanticDistanceLimit
                else { continue }
                var supported = CheckResult(state: .yes, source: .lexical, round: round)
                supported.history = current.history + [
                    CheckHistoryEntry(round: round, state: .yes, source: .lexical, event: .newEvidence)
                ]
                results[check.id] = supported
                changed.append(check.id)
            }
        }
        return changed
    }
}
