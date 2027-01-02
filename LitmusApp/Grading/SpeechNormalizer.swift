//
//  SpeechNormalizer.swift
//  Tidies a spoken transcript before it is sorted and graded. Speech is not typed text: it carries hesitation sounds, repeated
//  and half-said words, full stops where the student stopped to think, self-corrections, and subject words heard wrongly.
//  Each step only takes out what the student did not mean to say, or puts back a word of this chapter. No step adds an idea and
//  no step takes out a negation. Typed answers never come here.
//

import Foundation
import NaturalLanguage

nonisolated enum SpeechNormalizer {

    /// The transcript, tidied. The same string comes back when there was nothing to tidy.
    static func normalize(_ text: String, concept: CompiledConcept, vocabulary: [String]) -> String {
        let original = words(in: text)
        guard !original.isEmpty else { return text }
        let terms = Terms(concept: concept, vocabulary: vocabulary)
        var tidied = removeTags(removeFillers(original))
        // A list of terms is judged as a list, so its pieces are never joined up into something like a sentence.
        let isList = [text, render(tidied)].contains { CodeGrader.isKeywordStuffing($0) || CodeGrader.isTermList($0) }
        tidied = collapseRepeats(tidied)
        tidied = collapseStutters(tidied, terms: terms)
        tidied = applySelfCorrections(applyRestarts(tidied), terms: terms)
        tidied = repairTerms(tidied, terms: terms)
        if !isList { tidied = rejoinFragments(tidied) }
        return render(tidied) == render(original) ? text : render(tidied)
    }

    // MARK: - Recognition hints

    /// Words to prime the recogniser with: the chapter's terms, then proper names from the concept's examples and evidence,
    /// then the other nouns of the evidence. Short phrases, no repeats, at most 100 (the recogniser's limit).
    static func hints(vocabulary: [String], evidence: [String], examples: [String]) -> [String] {
        var seen = Set<String>()
        return (vocabulary + (examples + evidence).flatMap(names) + evidence.flatMap(nouns))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
            .prefix(100)
            .map { $0 }
    }

    /// Runs of capitalised words: "Jallianwala Bagh", "ATP". The first word of a phrase counts only when it is no ordinary word.
    static func names(in phrase: String) -> [String] {
        let english = NLEmbedding.wordEmbedding(for: .english)
        var found: [String] = [], run: [String] = []
        for (index, word) in words(in: phrase).enumerated() {
            let ordinary = english?.contains(word.lower) ?? false
            let isName = word.isCapitalised && word.core.count > 1 && word.core.allSatisfy { $0.isLetter || $0 == "-" }
                && word.lower != "fig" && !(index == 0 && ordinary)
            if isName { run.append(word.core) }
            if !isName || !word.mark.isEmpty || run.count == 3 {
                if !run.isEmpty { found.append(run.joined(separator: " ")) }
                run = []
            }
        }
        if !run.isEmpty { found.append(run.joined(separator: " ")) }
        return found
    }

    private static func nouns(in phrase: String) -> [String] {
        let tagger = NLTagger(tagSchemes: [.lexicalClass])
        tagger.string = phrase
        var found: [String] = []
        tagger.enumerateTags(in: phrase.startIndex..<phrase.endIndex, unit: .word, scheme: .lexicalClass,
                             options: [.omitPunctuation, .omitWhitespace]) { tag, range in
            if tag == .noun, phrase[range].count >= 4 { found.append(String(phrase[range])) }
            return true
        }
        return found
    }

    // MARK: - Words

    struct Word: Equatable {
        var lead = ""
        var core: String
        var trail = ""
        /// A hesitation sound was said just before, or just after, this word.
        var pausedBefore = false
        var pausedAfter = false

        var lower: String { core.lowercased() }
        /// The trail without the spaces that come with punctuation standing alone.
        var mark: String { trail.filter { !$0.isWhitespace } }
        /// "etc.," does not end a sentence, and neither does the dot of "etc." or of an initial.
        var endsSentence: Bool {
            guard let last = mark.last(where: { !"\"'”’)]}".contains($0) }), ".?!…".contains(last) else { return false }
            return !(last == "." && (["etc", "e.g", "i.e", "vs", "dr", "mr", "mrs", "fig", "st"].contains(lower)
                                     || (core.count == 1 && isCapitalised)))
        }
        var isCapitalised: Bool { core.first?.isUppercase == true }
    }

    static func words(in text: String) -> [Word] {
        var result: [Word] = []
        let marks = CharacterSet(charactersIn: ".,;:?!…-—–")
        for piece in text.split(whereSeparator: \.isWhitespace) {
            guard let first = piece.firstIndex(where: { $0.isLetter || $0.isNumber }),
                  let last = piece.lastIndex(where: { $0.isLetter || $0.isNumber }) else {
                // Punctuation standing alone belongs to the word before it; a sign such as "=" stays a word of its own
                if piece.unicodeScalars.allSatisfy(marks.contains), !result.isEmpty { result[result.count - 1].trail += " " + piece }
                else { result.append(Word(core: String(piece))) }
                continue
            }
            result.append(Word(lead: String(piece[..<first]), core: String(piece[first...last]), trail: String(piece[piece.index(after: last)...])))
        }
        return result
    }

    static func render(_ words: [Word]) -> String {
        words.map { $0.lead + $0.core + $0.trail }.joined(separator: " ")
    }

    private static func capitalised(_ text: String) -> String {
        text.prefix(1).uppercased() + text.dropFirst()
    }

    /// Trail marks that can stand between a false start and the word the student went on to say.
    private static let breakOffMarks: Set<String> = ["", ",", "-", "—", "...", "…"]

    // MARK: - Hesitation sounds

    static func isFiller(_ word: Word) -> Bool {
        // "ER" in capitals is the endoplasmic reticulum
        if word.core.count > 1, word.core == word.core.uppercased() { return false }
        let lower = word.lower
        return lower == "er" || lower.wholeMatch(of: #/u+h+|u+m+|a+h+|h+m+|e+rm+/#) != nil
    }

    static func removeFillers(_ words: [Word]) -> [Word] {
        var result: [Word] = []
        var paused = false
        var capitaliseNext = false
        for var word in words {
            if isFiller(word) {
                paused = true
                if word.isCapitalised, result.last?.endsSentence ?? true { capitaliseNext = true }
                if var previous = result.popLast() {
                    previous.pausedAfter = true
                    if word.endsSentence, !previous.endsSentence {
                        previous.trail = previous.trail.replacingOccurrences(of: ",", with: "") + word.trail
                    } else if previous.trail == ",", word.trail == "," {
                        previous.trail = ""
                    }
                    result.append(previous)
                }
                continue
            }
            if paused { word.pausedBefore = true; paused = false }
            if capitaliseNext { word.core = capitalised(word.core); capitaliseNext = false }
            result.append(word)
        }
        return result
    }

    // MARK: - "No" as a tag

    /// Words that start a new clause after a tag.
    private static let clauseStarts: Set<String> = ["so", "they", "he", "she", "we", "you", "i", "it", "then", "because"]
    /// Words after which "no" is an answer, a quantity or part of a pair, never a tag.
    private static let beforeRealNo: Set<String> = [
        "say", "says", "said", "saying", "tell", "tells", "told", "answer", "answers", "answered", "reply", "replied", "vote", "votes", "voted",
        "yes", "is", "was", "are", "were", "be", "been", "am", "has", "have", "had", "get", "gets", "got", "there", "means", "meaning", "mean",
        "and", "or", "but", "if", "with", "of", "to", "for", "in", "by", "a", "an", "the", "just", "simply", "always", "him", "her", "them",
        "us", "me", "no", "not", "wait", "oh", "sorry", "absolutely", "totally",
    ]

    /// "The grains are mixed with husk no so they drop it" becomes "... with husk so they drop it". In Indian English a "no" said
    /// after a finished clause asks for agreement; read as a denial, it made a right answer look like it denied the textbook.
    /// Out only between a clause with its own verb and the start of the next one, with no pause before it.
    static func removeTags(_ words: [Word]) -> [Word] {
        var result: [Word] = []
        for (index, word) in words.enumerated() {
            if word.lower == "no", ["", ",", "?"].contains(word.mark), index + 1 < words.count, clauseStarts.contains(words[index + 1].lower),
               let before = result.last, before.mark.isEmpty, !beforeRealNo.contains(before.lower), !before.lower.hasSuffix("n't") {
                let start = (result.lastIndex { $0.endsSentence } ?? -1) + 1
                if CodeGrader.hasFiniteVerb(render(Array(result[start...]))) {
                    result[result.count - 1].trail += word.trail
                    continue
                }
            }
            result.append(word)
        }
        return result
    }

    // MARK: - Repeated and half-said words

    /// Words a student restarts on. Across a comma only these count as a repeat: "in the sea, sea water" is meant.
    private static let smallWords: Set<String> = ["a", "an", "the", "is", "are", "was", "were", "of", "to", "in", "on", "and", "or", "by",
                                                  "for", "with", "because"]

    /// "the the", "is, is": the second one stays.
    static func collapseRepeats(_ words: [Word]) -> [Word] {
        var result: [Word] = []
        for var word in words {
            if let last = result.last, last.lower == word.lower, breakOffMarks.contains(last.mark), word.lead.isEmpty,
               word.core.contains(where: \.isLetter), !word.core.contains(where: \.isNumber),
               word.core.count > 1 || smallWords.contains(word.lower),           // "12 m × m" is not a stutter
               last.mark != "," || smallWords.contains(word.lower) || last.pausedAfter || word.pausedBefore {
                result.removeLast()
                word.pausedBefore = word.pausedBefore || last.pausedBefore
                if last.isCapitalised { word.core = capitalised(word.core) }
            }
            result.append(word)
        }
        return result
    }

    /// Words that are never read as the start of the next one, whatever the dictionary says.
    private static let neverStutters: Set<String> = [
        "in", "on", "at", "to", "an", "as", "of", "is", "it", "be", "he", "we", "me", "my", "so", "do", "go", "no", "or", "am",
        "us", "up", "if", "by", "the", "and", "for", "are", "was", "has", "had", "can", "may", "all", "not", "but", "his", "her",
        "its", "our", "who", "how", "why", "you", "they", "them", "then", "than", "this", "that", "with", "from", "will",
        "were", "been", "some", "more", "most", "such", "each", "much", "many", "also", "only", "very", "when", "what", "there",
    ]

    /// "hosp hospital", "sarp- sarpanch". The fragment must not be a word in its own right.
    static func collapseStutters(_ words: [Word], terms: Terms) -> [Word] {
        var result: [Word] = []
        var carriedPause = false
        var capitaliseNext = false
        for (index, current) in words.enumerated() {
            var word = current
            if index + 1 < words.count {
                let fragment = word.lower, next = words[index + 1].lower
                let startsSentence = result.last?.endsSentence ?? true
                if (2...5).contains(fragment.count), fragment.allSatisfy(\.isLetter), next.count > fragment.count,
                   next.hasPrefix(fragment), breakOffMarks.contains(word.mark), words[index + 1].lead.isEmpty,
                   !neverStutters.contains(fragment), !terms.words.contains(fragment), !terms.isEnglish(fragment),
                   word.core != word.core.uppercased(),           // an abbreviation, as in "NA NADH"
                   startsSentence || !word.isCapitalised {        // a name, as in "Raj Rajendra"
                    carriedPause = carriedPause || word.pausedBefore
                    capitaliseNext = capitaliseNext || word.isCapitalised
                    continue
                }
            }
            if carriedPause { word.pausedBefore = true; carriedPause = false }
            if capitaliseNext { word.core = capitalised(word.core); capitaliseNext = false }
            result.append(word)
        }
        return result
    }

    // MARK: - Self-corrections

    private static let determiners: Set<String> = ["the", "a", "an"]
    private static let openers: Set<String> = ["the", "a", "an", "its", "their", "his", "her", "by", "of", "in", "from", "to"]
    /// A correction never takes these out: without them the sentence says something else.
    private static let keptWords: Set<String> = [
        "not", "no", "never", "cannot", "cant", "dont", "doesnt", "isnt", "arent", "wont", "didnt", "wasnt", "werent", "without",
        "neither", "nor", "none", "is", "are", "was", "were", "am", "be", "been", "has", "have", "had", "does", "do", "did",
        "can", "could", "will", "would", "may", "might", "must", "shall", "should",
    ]

    private static func keeps(_ word: Word) -> Bool {
        keptWords.contains(word.lower) || word.lower.hasSuffix("n't") || word.lower.hasSuffix("n’t")
    }

    /// "moves from low to high pressure, sorry, from high to low pressure" becomes "moves from high to low pressure": the
    /// words after an explicit correction start a phrase again, so what was said from the first time they began it goes.
    /// Two words in a row must be the same, so "conductors let current pass, I mean conductors like copper" stays.
    static func applyRestarts(_ words: [Word]) -> [Word] {
        var result = words
        var index = 1
        while index < result.count {
            guard let cue = restartCue(at: index, in: result), let start = restartStart(cue: cue, in: result) else {
                index += 1
                continue
            }
            let startsSentence = start == 0 || result[start - 1].endsSentence
            let pausedBefore = result[start].pausedBefore
            result.removeSubrange(start..<cue.upperBound)
            if startsSentence { result[start].core = capitalised(result[start].core) }
            result[start].pausedBefore = result[start].pausedBefore || pausedBefore
            index = max(1, start)
        }
        return result
    }

    /// "sorry", "I mean", "no sorry", "no wait", "wait no", with any "no" before them. A bare "no" is not one.
    private static func restartCue(at index: Int, in words: [Word]) -> Range<Int>? {
        func lower(_ i: Int) -> String { words.indices.contains(i) ? words[i].lower : "" }
        var end = index
        while ["no", "wait", "sorry"].contains(lower(end)) { end += 1 }
        var strong = (index..<end).contains { ["sorry", "wait"].contains(lower($0)) }
        if lower(end) == "i", lower(end + 1) == "mean" { end += 2; strong = true }
        return strong && end < words.count ? index..<end : nil
    }

    /// Where the phrase being said again first began: in this sentence or the one before, at most 16 words back.
    private static func restartStart(cue: Range<Int>, in words: [Word]) -> Int? {
        var earliest = cue.lowerBound - 1, boundaries = 0
        while earliest > 0, cue.lowerBound - earliest < 16 {
            if words[earliest - 1].endsSentence { boundaries += 1 }
            if boundaries == 2 { break }
            earliest -= 1
        }
        // The same two words, at the start of the new phrase or one or two words into it ("hot water rises" for "cold water rises")
        var found: [Int] = []
        for offset in 0...2 where cue.upperBound + offset + 1 < words.count {
            let first = words[cue.upperBound + offset].lower, second = words[cue.upperBound + offset + 1].lower
            var j = cue.lowerBound - 2
            while j - offset >= earliest {
                if words[j].lower == first, words[j + 1].lower == second {
                    let start = j - offset
                    // It is the same thing said again: about as long, and mostly the same words. "The Sarpanch is the head,
                    // I mean the Sarpanch leads" adds to what was said and takes nothing back.
                    let taken = words[start..<cue.lowerBound].map(\.lower)
                    let again = Set(words[cue.upperBound...].prefix(taken.count).map(\.lower))
                    let same = taken.filter(again.contains).count
                    if words.count - cue.upperBound >= taken.count - 1, same * 5 >= taken.count * 3 { found.append(start) }
                }
                j -= 1
            }
        }
        // The furthest back that fits: "from low to high, sorry, from high to low" starts again at "from", not at "to high"
        return found.min()
    }

    /// "elected by the MLA, I mean the gram sabha" becomes "elected by the gram sabha". Only when a chapter term follows the
    /// marker, and only the one to three words just before it go.
    static func applySelfCorrections(_ words: [Word], terms: Terms) -> [Word] {
        var result = words
        var index = 1
        while index < result.count {
            guard let length = markerLength(at: index, in: result, terms: terms),
                  let start = correctionStart(marker: index, length: length, in: result, terms: terms) else {
                index += 1
                continue
            }
            let startsSentence = start == 0 || result[start - 1].endsSentence
            let pausedBefore = result[start].pausedBefore
            result.removeSubrange(start..<(index + length))
            if startsSentence { result[start].core = capitalised(result[start].core) }
            result[start].pausedBefore = result[start].pausedBefore || pausedBefore
            index = max(1, start)
        }
        return result
    }

    private static func markerLength(at index: Int, in words: [Word], terms: Terms) -> Int? {
        let word = words[index]
        let length: Int
        switch word.lower {
        case "i" where index + 1 < words.count && words[index + 1].lower == "mean" && word.mark.isEmpty: length = 2
        case "sorry": length = 1
        case "no" where word.mark == ",":
            let before = words[index - 1].mark
            guard before == "," || words[index - 1].endsSentence, !before.contains("?") else { return nil }
            // After a full stop "No," usually answers a question; it corrects only when the bare term follows
            if words[index - 1].endsSentence {
                guard let term = terms.length(at: index + 1, in: words), words[index + term].endsSentence || words[index + term].mark == ","
                        || index + term == words.count - 1 else { return nil }
            }
            length = 1
        default: return nil
        }
        // "By democracy I mean…", "what I mean is…" define a word; they correct nothing
        var opening = index - 1
        while opening > 0, !words[opening - 1].endsSentence { opening -= 1 }
        if words[opening].lower == "by" && word.lower == "i" { return nil }
        if words[opening..<index].contains(where: { $0.lower == "what" }) { return nil }
        return index + length < words.count ? length : nil
    }

    /// The first word to take out, or nil when nothing should go.
    private static func correctionStart(marker: Int, length: Int, in words: [Word], terms: Terms) -> Int? {
        let next = marker + length
        var termLength = terms.length(at: next, in: words)
        if termLength == nil, openers.contains(words[next].lower) { termLength = terms.length(at: next + 1, in: words) }
        guard let termLength else { return nil }
        // "very kind, I mean the teacher helps us" goes on to a sentence of its own: it explains, and takes nothing back
        if length == 2 {
            var after = next + (openers.contains(words[next].lower) ? 1 : 0) + termLength
            var clause: [Word] = [words[after - 1]]
            while after < words.count, clause.last?.mark.isEmpty == true { clause.append(words[after]); after += 1 }
            if clause.count > 1, CodeGrader.hasFiniteVerb(render(Array(words[next..<after]))) { return nil }
        }

        // "by the MLA, I mean the gram sabha": the replacement opens with the word the mistake opened with
        let opener = words[next].lower
        var start = stride(from: marker - 1, through: max(0, marker - 3), by: -1).first { position in
            openers.contains(opener) && (words[position].lower == opener
                || (determiners.contains(opener) && determiners.contains(words[position].lower)))
        } ?? max(0, marker - min(max(termLength, 1), 3))
        // Never a negation or a verb, and never back over the end of an earlier sentence
        for position in start..<marker where keeps(words[position]) || (words[position].endsSentence && position < marker - 1) {
            start = position + 1
        }
        return start < marker ? start : nil
    }

    // MARK: - Misheard chapter words

    /// The chapter's own words, as the targets a misheard word may be put back to.
    struct Terms {
        /// Every word of the chapter's terms and the concept's evidence, lowercased. None of these is ever changed.
        let words: Set<String>
        /// Words of five letters or more that a misheard word may become.
        let singles: [String]
        /// Terms of two or three words.
        let phrases: [[String]]
        private let embedding: NLEmbedding?

        init(concept: CompiledConcept, vocabulary: [String]) {
            var all = Set<String>(), singles = Set<String>(), phrases = Set<[String]>()
            for phrase in vocabulary + concept.keyPoints.flatMap(\.requiredEvidence) {
                let parts = phrase.lowercased().split { !($0.isLetter || $0 == "-") }
                    .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "-")) }.filter { !$0.isEmpty }
                all.formUnion(parts)
                for part in parts where part.count >= 5 { singles.insert(part) }
                if (2...3).contains(parts.count) { phrases.insert(parts) }
            }
            all.formUnion(concept.label.lowercased().split { !($0.isLetter || $0 == "-") }.map(String.init))
            words = all
            self.singles = singles.sorted()
            self.phrases = phrases.sorted { $0.joined(separator: " ") < $1.joined(separator: " ") }
            embedding = NLEmbedding.wordEmbedding(for: .english)
        }

        /// True when in doubt: without the dictionary nothing is repaired.
        func isEnglish(_ word: String) -> Bool { embedding?.contains(word) ?? true }

        func knows(_ word: String) -> Bool {
            if words.contains(word) || words.contains(word + "s") { return true }
            return (word.hasSuffix("s") && words.contains(String(word.dropLast())))
                || (word.hasSuffix("es") && words.contains(String(word.dropLast(2))))
        }

        /// How many words from `index` make up a chapter term, the longest first.
        func length(at index: Int, in heard: [Word]) -> Int? {
            guard index < heard.count else { return nil }
            for phrase in phrases.sorted(by: { $0.count > $1.count }) where index + phrase.count <= heard.count {
                if phrase.indices.allSatisfy({ heard[index + $0].lower == phrase[$0] }) { return phrase.count }
            }
            let word = heard[index].lower
            return word.count >= 3 && knows(word) && !SpeechNormalizer.keeps(heard[index]) ? 1 : nil
        }
    }

    static func repairTerms(_ words: [Word], terms: Terms) -> [Word] {
        var result: [Word] = []
        var index = 0
        while index < words.count {
            if let (replacement, used) = phraseRepair(at: index, in: words, terms: terms) {
                result += replacement
                index += used
                continue
            }
            if let (joined, used) = splitWordRepair(at: index, in: words, terms: terms) {
                result.append(joined)
                index += used
                continue
            }
            result.append(wordRepair(words[index], terms: terms))
            index += 1
        }
        return result
    }

    private static func with(_ word: Word, core: String) -> Word {
        var changed = word
        changed.core = word.isCapitalised ? capitalised(core) : core
        return changed
    }

    private static func isRepairable(_ word: Word) -> Bool {
        !word.core.isEmpty && word.core.allSatisfy { $0.isLetter || $0 == "-" } && !keeps(word) && word.lower != "non"
            && !(word.core.allSatisfy { "IVXL".contains($0) })  // "Chandragupta II" is not "Chandragupta I"
    }

    private static func wordRepair(_ word: Word, terms: Terms) -> Word {
        let heard = word.lower
        guard heard.count >= 5, isRepairable(word), !terms.knows(heard), !terms.isEnglish(heard),
              !(heard.hasSuffix("s") && terms.isEnglish(String(heard.dropLast()))) else { return word }
        let matches = terms.singles.filter { abs($0.count - heard.count) <= 2 && sameWord(heard, $0) }
        guard let shortest = matches.min(by: { $0.count < $1.count }),
              matches.allSatisfy({ $0.hasPrefix(shortest) }) else { return word }  // two different terms: leave it
        return with(word, core: shortest)
    }

    /// "major it arian" → "majoritarian", "photo synthesis" → "photosynthesis".
    private static func splitWordRepair(at index: Int, in words: [Word], terms: Terms) -> (Word, Int)? {
        for size in stride(from: 4, through: 2, by: -1) where index + size <= words.count {
            let pieces = Array(words[index..<(index + size)])
            guard pieces.dropLast().allSatisfy({ $0.trail.isEmpty }), pieces.allSatisfy(isRepairable),
                  pieces.allSatisfy({ $0.core.count >= 2 && !$0.core.contains("-") }) else { continue }  // "height h" is two things
            let joined = pieces.map(\.lower).joined()
            guard joined.count >= 6 else { continue }
            let hasNonWord = pieces.contains { !terms.isEnglish($0.lower) && !terms.knows($0.lower) }
            var match = terms.singles.first { term in
                // Two real words become one only when the one word is long: "photo synthesis", but not "cross over"
                (term == joined && (term.count >= 12 || hasNonWord)) || (hasNonWord && term.count >= 6 && TranscriptCleaner.sounds(term) == TranscriptCleaner.sounds(joined))
            }
            // A shorter form of a term, when it is a word itself: "majoritarian" where the chapter says "majoritarianism"
            if match == nil, hasNonWord, joined.count >= 9, terms.isEnglish(joined),
               terms.singles.contains(where: { $0.hasPrefix(joined) && $0.count - joined.count <= 3 }) {
                match = joined
            }
            guard let match else { continue }
            var word = with(pieces[0], core: match)
            word.trail = pieces[size - 1].trail
            word.pausedAfter = pieces[size - 1].pausedAfter
            return (word, size)
        }
        return nil
    }

    /// "gram saba" → "gram sabha", "gramsabha" → "gram sabha".
    private static func phraseRepair(at index: Int, in words: [Word], terms: Terms) -> ([Word], Int)? {
        let first = words[index]
        if isRepairable(first), first.core.count >= 7, !first.core.contains("-"), !terms.isEnglish(first.lower), !terms.knows(first.lower),
           let phrase = terms.phrases.first(where: { TranscriptCleaner.sounds($0.joined()) == TranscriptCleaner.sounds(first.lower) }) {
            var split = phrase.enumerated().map { Word(core: $0.offset == 0 && first.isCapitalised ? capitalised($0.element) : $0.element) }
            split[0].lead = first.lead
            split[0].pausedBefore = first.pausedBefore
            split[split.count - 1].trail = first.trail
            split[split.count - 1].pausedAfter = first.pausedAfter
            return (split, 1)
        }
        for phrase in terms.phrases where index + phrase.count <= words.count {
            let pieces = Array(words[index..<(index + phrase.count)])
            guard pieces.dropLast().allSatisfy({ $0.trail.isEmpty }), pieces.allSatisfy(isRepairable) else { continue }
            var exact = 0, changed = 0
            let fits = zip(pieces, phrase).allSatisfy { piece, target in
                let heard = piece.lower
                if heard == target || heard == target + "s" { exact += 1; return true }
                // Too little in a word of three letters to tell a mishearing from another word
                if heard.count < 4 || target.count < 4 { return false }
                let close = TranscriptCleaner.sounds(heard) == TranscriptCleaner.sounds(target) || (!terms.isEnglish(heard) && !terms.knows(heard) && sameWord(heard, target))
                if close, !TranscriptCleaner.differsInMeaning(heard, target) { changed += 1; return true }
                return false
            }
            if fits, exact >= 1, changed >= 1 {
                return (zip(pieces, phrase).map { $0.lower == $1 + "s" ? $0 : with($0, core: $1) }, phrase.count)
            }
        }
        return nil
    }

    /// Whether two spellings are the same word as an Indian-English speaker might be written down.
    static func sameWord(_ heard: String, _ term: String) -> Bool {
        if heard == term { return true }
        if TranscriptCleaner.differsInMeaning(heard, term) || TranscriptCleaner.isAnotherForm(heard, of: term) { return false }
        let a = TranscriptCleaner.sounds(heard), b = TranscriptCleaner.sounds(term)
        if a == b { return true }
        guard a.first == b.first else { return false }
        let edits = distance(heard, term)
        // Only the vowels differ ("sarpunch"), or a long word is one letter out
        if consonants(a) == consonants(b) { return edits <= (term.count >= 10 ? 2 : 1) }
        return term.count >= 9 && edits <= 1
    }

    private static func consonants(_ key: String) -> String { key.filter { !"aeiouy".contains($0) } }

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

    // MARK: - Sentences broken by a pause

    /// No sentence ends on one of these.
    private static let alwaysDangling: Set<String> = ["a", "an", "the", "and", "or", "because", "its", "their", "than", "into"]
    /// A sentence can end on one of these ("what it is made of."), so they count only where the student also hesitated.
    private static let danglingAfterPause: Set<String> = ["is", "are", "was", "were", "that", "which", "to", "for", "as", "when", "if",
                                                          "so", "but", "in", "on", "at", "his", "her", "called", "of", "by", "from",
                                                          "with"]
    /// A sentence without its subject: it carries on the one before.
    private static let verbStarts: Set<String> = ["is", "are", "was", "were", "has", "have", "had", "can", "will", "does"]
    /// A short phrase that carries on the sentence before.
    private static let tailStarts: Set<String> = ["by", "of", "to", "from", "with", "because", "which", "than"]
    private static let tailStartsAfterPause: Set<String> = tailStarts.union(["for", "as", "into", "through", "in", "on", "at", "and",
                                                                             "or", "that", "so", "who", "where", "when"])

    /// Joins the two halves of a sentence that a pause split. A list of separate terms has none of these shapes.
    static func rejoinFragments(_ words: [Word]) -> [Word] {
        var sentences: [[Word]] = []
        var current: [Word] = []
        for word in words {
            current.append(word)
            if word.endsSentence { sentences.append(current); current = [] }
        }
        if !current.isEmpty { sentences.append(current) }
        guard let head = sentences.first else { return words }
        var joined = [head]

        for var sentence in sentences.dropFirst() {
            var previous = joined.removeLast()
            if shouldJoin(previous, sentence) {
                previous[previous.count - 1].trail = previous[previous.count - 1].mark.filter { !".…".contains($0) }
                let opening = sentence[0].lower
                if verbStarts.contains(opening) || tailStartsAfterPause.contains(opening) || determiners.contains(opening)
                    || opening.hasSuffix("ed") || opening.hasSuffix("ing") {
                    sentence[0].core = opening
                }
                joined.append(previous + sentence)
            } else {
                joined.append(previous)
                joined.append(sentence)
            }
        }
        return joined.flatMap { $0 }
    }

    private static func shouldJoin(_ first: [Word], _ second: [Word]) -> Bool {
        guard let end = first.last, let start = second.first, !end.mark.contains(where: { "?!".contains($0) }) else { return false }
        let ellipsis = end.mark.contains("...") || end.mark.contains("…")
        let hesitated = end.pausedAfter || start.pausedBefore || ellipsis
        if alwaysDangling.contains(end.lower) || (hesitated && danglingAfterPause.contains(end.lower)) { return true }
        // "the sarpanch is... elected": the recogniser itself did not start a new sentence
        if hesitated, start.core.first?.isLowercase == true { return true }
        let question = second.last?.mark.contains("?") ?? false
        if verbStarts.contains(start.lower), !hasVerb(first), !question { return true }
        if hesitated { return tailStartsAfterPause.contains(start.lower) && !hasVerb(second) }
        return tailStarts.contains(start.lower) && second.count <= 8 && !second.contains { $0.mark.contains(",") } && !hasVerb(second)
    }

    private static func hasVerb(_ words: [Word]) -> Bool { CodeGrader.hasFiniteVerb(render(words)) }
}
