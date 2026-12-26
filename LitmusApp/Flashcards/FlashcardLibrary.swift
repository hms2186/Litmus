//
//  FlashcardLibrary.swift
//  Flashcards for the Revise, Study Deck and Flashcards screens.
//
//  A card comes from the topic's own curriculum text: schema 4 concepts use their NCERT card text
//  and misconception fixes; the other Class 10 science topics use their curated cards, which carry the
//  NCERT textbook diagrams stored in the asset catalog.
//

import Foundation

struct FlashcardCard: Identifiable, Hashable {
    let id: String
    let title: String
    let body: String
    /// An NCERT textbook diagram from the asset catalog, when the card has one.
    let imageName: String?
    /// The textbook figure number and caption of the diagram (for example "Fig 1.2: Zinc and Dilute Acid"), taken from
    /// the diagram table, never made up.
    var figureCaption: String? = nil
    /// "Key pitfall to avoid", shown from the bulb on the Revise screen.
    let pitfall: String?
    /// Key terms of the topic, shown in bold gold in the text.
    var keywords: [String] = []
}

/// The Class 9 Social Science textbook comes in two parts.
enum SocialPart: String, CaseIterable, Identifiable {
    case one = "Part 1", two = "Part 2"
    var id: String { rawValue }

    /// The classes whose Social Science book comes in two parts
    static func isUsed(in grade: String) -> Bool { ["Class 7", "Class 8", "Class 9"].contains(grade) }

    /// The NCERT name of the book, shown for Class 9
    func bookTitle(grade: String) -> String? { grade == "Class 9" ? "Understanding Society: India and Beyond" : nil }
}

/// The four books of the Class 10 Social Science course.
enum SocialBranch: String, CaseIterable, Identifiable {
    case history = "History", geography = "Geography", civics = "Civics", economics = "Economics"
    var id: String { rawValue }

    /// The NCERT name of the Class 10 book
    func bookTitle(grade: String) -> String? {
        guard grade == "Class 10" else { return nil }
        switch self {
        case .history: return "India and the Contemporary World–II"
        case .geography: return "Contemporary India–II"
        case .civics: return "Democratic Politics–II"
        case .economics: return "Understanding Economic Development"
        }
    }

    /// Whether a curriculum subject ("Civics" is filed as "Political Science" in some files) belongs to this book.
    func contains(subject: String) -> Bool {
        let s = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        switch self {
        case .civics: return s == "Civics" || s == "Political Science"
        default: return s == rawValue
        }
    }
}

struct DeckChapter: Identifiable, Hashable {
    let id: String
    let title: String
    let subject: String
    let cards: [FlashcardCard]

    /// The chapter's cover picture when it has one of its own, else the first diagram in the chapter.
    var coverImage: String? { Self.covers[title] ?? cards.first(where: { $0.imageName != nil })?.imageName }

    /// The chapter's own cover picture, by the chapter's name. The Revise widget asks for it this way, without a deck.
    static func cover(ofChapter title: String) -> String? { covers[title] }

    /// Which cover (in Assets, `cover_…`) belongs to which chapter, Classes 6 to 10.
    private static let covers: [String: String] = [
        "Exploration: Entering the World of Secondary Science": "cover_ch1",
        "Cell: The Building Block of Life": "cover_ch2",
        "Tissues in Action": "cover_ch3",
        "Describing Motion Around Us": "cover_ch4",
        "Exploring Mixtures and their Separation": "cover_ch5",
        "How Forces Affect Motion": "cover_ch6",
        "Work, Energy, and Simple Machines": "cover_ch7",
        "Journey Inside the Atom": "cover_ch8",
        "Atomic Foundations of Matter": "cover_ch9",
        "Sound Waves: Characteristics and Applications": "cover_ch10",
        "Reproduction: How Life Continues": "cover_ch11",
        "Patterns in Life: Diversity and Classification": "cover_ch12",
        "Earth as a System: Energy, Matter, and Life": "cover_ch13",
        "Chemical Reactions and Equations": "cover_c10_ch1",
        "Acids, Bases and Salts": "cover_c10_ch2",
        "Metals and Non-metals": "cover_c10_ch3",
        "Carbon and its Compounds": "cover_c10_ch4",
        "Life Processes": "cover_c10_ch5",
        "Control and Coordination": "cover_c10_ch6",
        "How do Organisms Reproduce?": "cover_c10_ch7",
        "Heredity": "cover_c10_ch8",
        "Light – Reflection and Refraction": "cover_c10_ch9",
        "The Human Eye and the Colourful World": "cover_c10_ch10",
        "Electricity": "cover_c10_ch11",
        "Magnetic Effects of Electric Current": "cover_c10_ch12",
        "Our Environment": "cover_c10_ch13",
        // Class 9 Social Science
        "Understanding Social Science": "cover_ss9_ch1",
        "Shaping of the Earth’s Surface": "cover_ss9_ch2",
        "Atmosphere and Climate": "cover_ss9_ch3",
        "Early Humans and Beginning of Civilisation": "cover_ss9_ch4",
        "State and Society up to 1000 CE": "cover_ss9_ch5",
        "Democracy": "cover_ss9_ch6",
        "Elections": "cover_ss9_ch7",
        "Building Blocks in Economics: The Problem of Choice": "cover_ss9_ch8",
        "Market and Prices": "cover_ss9_ch9",
        // Class 9 Social Science, Part 2
        "Oceans and Life": "cover_ss2_ch1",
        "Life on Earth": "cover_ss2_ch2",
        "Resistance and Resilience (1000–1700 CE)": "cover_ss2_ch3",
        "Governance and Public Policy": "cover_ss2_ch4",
        "Managing Your Personal Finances": "cover_ss2_ch5",
        "From Ideas to Startups": "cover_ss2_ch6",
        // Class 6 Science
        "The Wonderful World of Science": "cover_c6_sci_ch1",
        "Diversity in the Living World": "cover_c6_sci_ch2",
        "Mindful Eating: A Path to a Healthy Body": "cover_c6_sci_ch3",
        "Exploring Magnets": "cover_c6_sci_ch4",
        "Measurement of Length and Motion": "cover_c6_sci_ch5",
        "Materials Around Us": "cover_c6_sci_ch6",
        "Temperature and its Measurement": "cover_c6_sci_ch7",
        "A Journey through States of Water": "cover_c6_sci_ch8",
        "Methods of Separation in Everyday Life": "cover_c6_sci_ch9",
        "Living Creatures: Exploring their Characteristics": "cover_c6_sci_ch10",
        "Nature’s Treasures": "cover_c6_sci_ch11",
        "Beyond Earth": "cover_c6_sci_ch12",
        // Class 6 Social Science
        "Locating Places on the Earth": "cover_c6_ss_ch1",
        "Oceans and Continents": "cover_c6_ss_ch2",
        "Landforms and Life": "cover_c6_ss_ch3",
        "Timeline and Sources of History": "cover_c6_ss_ch4",
        "India, That Is Bharat": "cover_c6_ss_ch5",
        "The Beginnings of Indian Civilisation": "cover_c6_ss_ch6",
        "India’s Cultural Roots": "cover_c6_ss_ch7",
        "Unity in Diversity, or ‘Many in the One’": "cover_c6_ss_ch8",
        "Grassroots Democracy – Part 1: Governance": "cover_c6_ss_ch10",
        "Grassroots Democracy – Part 2: Local Government in Rural Areas": "cover_c6_ss_ch11",
        "Grassroots Democracy – Part 3: Local Government in Urban Areas": "cover_c6_ss_ch12",
        "Family and Community": "cover_c6_ss_ch9",
        "The Value of Work": "cover_c6_ss_ch13",
        "Economic Activities Around Us": "cover_c6_ss_ch14",
        // Class 7 Science
        "The Ever-Evolving World of Science": "cover_c7_sci_ch1",
        "Exploring Substances: Acidic, Basic, and Neutral": "cover_c7_sci_ch2",
        "Electricity: Circuits and their Components": "cover_c7_sci_ch3",
        "The World of Metals and Non-metals": "cover_c7_sci_ch4",
        "Changes Around Us: Physical and Chemical": "cover_c7_sci_ch5",
        "Adolescence: A Stage of Growth and Change": "cover_c7_sci_ch6",
        "Heat Transfer in Nature": "cover_c7_sci_ch7",
        "Measurement of Time and Motion": "cover_c7_sci_ch8",
        "Life Processes in Animals": "cover_c7_sci_ch9",
        "Life Processes in Plants": "cover_c7_sci_ch10",
        "Light: Shadows and Reflections": "cover_c7_sci_ch11",
        "Earth, Moon, and the Sun": "cover_c7_sci_ch12",
        // Class 8 Science
        "Exploring the Investigative World of Science": "cover_c8_sci_ch1",
        "The Invisible Living World: Beyond Our Naked Eye": "cover_c8_sci_ch2",
        "Health: The Ultimate Treasure": "cover_c8_sci_ch3",
        "Electricity: Magnetic and Heating Effects": "cover_c8_sci_ch4",
        "Exploring Forces": "cover_c8_sci_ch5",
        "Pressure, Winds, Storms, and Cyclones": "cover_c8_sci_ch6",
        "Particulate Nature of Matter": "cover_c8_sci_ch7",
        "Nature of Matter: Elements, Compounds, and Mixtures": "cover_c8_sci_ch8",
        "The Amazing World of Solutes, Solvents, and Solutions": "cover_c8_sci_ch9",
        "Light: Mirrors and Lenses": "cover_c8_sci_ch10",
        "Keeping Time with the Skies": "cover_c8_sci_ch11",
        "How Nature Works in Harmony": "cover_c8_sci_ch12",
        "Our Home: Earth, a Unique Life Sustaining Planet": "cover_c8_sci_ch13",
        // Class 7 Social Science
        "Geographical Diversity of India": "cover_c7_ss_ch1",
        "Understanding the Weather": "cover_c7_ss_ch2",
        "Climates of India": "cover_c7_ss_ch3",
        "New Beginnings: Cities and States": "cover_c7_ss_ch4",
        "The Rise of Empires": "cover_c7_ss_ch5",
        "The Age of Reorganisation": "cover_c7_ss_ch6",
        "The Gupta Era: An Age of Tireless Creativity": "cover_c7_ss_ch7",
        "How the Land Becomes Sacred": "cover_c7_ss_ch8",
        "From the Rulers to the Ruled: Types of Government": "cover_c7_ss_ch9",
        "The Constitution of India — An Introduction": "cover_c7_ss_ch10",
        "From Barter to Money": "cover_c7_ss_ch11",
        "Understanding Markets": "cover_c7_ss_ch12",
        "The Story of Indian Farming": "cover_c7_ss_ch13",
        "India and Her Neighbours": "cover_c7_ss_ch14",
        "Empires and Kingdoms: 6th to 10th Centuries": "cover_c7_ss_ch15",
        "Turning Tides: 11th and 12th Centuries": "cover_c7_ss_ch16",
        "India, a Home to Many": "cover_c7_ss_ch17",
        "The State, the Government, and You": "cover_c7_ss_ch18",
        "Infrastructure: Engine of India’s Development": "cover_c7_ss_ch19",
        "Banks and the Magic of Finance": "cover_c7_ss_ch20",
        // Class 8 Social Science
        "Natural Resources and Their Use": "cover_c8_ss_ch1",
        "Reshaping India’s Political Map": "cover_c8_ss_ch2",
        "The Rise of the Marathas": "cover_c8_ss_ch3",
        "The Colonial Era in India": "cover_c8_ss_ch4",
        "Universal Franchise and India’s Electoral System": "cover_c8_ss_ch5",
        "The Parliamentary System: Legislature and Executive": "cover_c8_ss_ch6",
        "Factors of Production": "cover_c8_ss_ch7",
        "World Geography: Some Glimpses": "cover_c8_ss_ch8",
        "India’s Long Road to Independence": "cover_c8_ss_ch9",
        "A Journey through Indian Architecture": "cover_c8_ss_ch10",
        "The Role of the Judiciary in Our Society": "cover_c8_ss_ch11",
        "Citizenship: Rights and Duties": "cover_c8_ss_ch12",
        "Dynamics of Population": "cover_c8_ss_ch13",
        "India’s Urban Landscape": "cover_c8_ss_ch14",
        "Cultural Currents: 13th to 17th Centuries": "cover_c8_ss_ch15",
        // Class 10 Social Science
        "Resources and Development": "cover_ss10_geo_ch1",
        "Forest and Wildlife Resources": "cover_ss10_geo_ch2",
        "Water Resources": "cover_ss10_geo_ch3",
        "Agriculture": "cover_ss10_geo_ch4",
        "Minerals and Energy Resources": "cover_ss10_geo_ch5",
        "Manufacturing Industries": "cover_ss10_geo_ch6",
        "Lifelines of National Economy": "cover_ss10_geo_ch7",
        "The Rise of Nationalism in Europe": "cover_ss10_his_ch1",
        "Nationalism in India": "cover_ss10_his_ch2",
        "The Making of a Global World": "cover_ss10_his_ch3",
        "The Age of Industrialisation": "cover_ss10_his_ch4",
        "Print Culture and the Modern World": "cover_ss10_his_ch5",
        "Development": "cover_ss10_eco_ch1",
        "Sectors of the Indian Economy": "cover_ss10_eco_ch2",
        "Money and Credit": "cover_ss10_eco_ch3",
        "Globalisation and the Indian Economy": "cover_ss10_eco_ch4",
        "Consumer Rights": "cover_ss10_eco_ch5",
        "Power-sharing": "cover_ss10_civ_ch1",
        "Federalism": "cover_ss10_civ_ch2",
        "Gender, Religion and Caste": "cover_ss10_civ_ch3",
        "Political Parties": "cover_ss10_civ_ch4",
        "Outcomes of Democracy": "cover_ss10_civ_ch5"
    ]

    /// The six chapters of the Class 9 Social Science book, Part 2, in textbook order.
    static let socialPart2: [String] = [
        "Oceans and Life", "Life on Earth", "Resistance and Resilience (1000–1700 CE)",
        "Governance and Public Policy", "Managing Your Personal Finances", "From Ideas to Startups"
    ]

    /// Where a Social Science chapter sits in the textbook: Part 1 chapters by the number on their cover, then Part 2 in its own order.
    static func bookOrder(_ chapterTitle: String) -> Int {
        if let index = socialPart2.firstIndex(of: chapterTitle) { return 200 + index }
        guard let cover = covers[chapterTitle], cover.hasPrefix("cover_ss9_ch"), let number = Int(cover.dropFirst("cover_ss9_ch".count)) else { return 100 }
        return number
    }

    /// Whether the chapter is in the chosen part of the Social Science book (Classes 7 to 9).
    static func isInPart(_ chapterTitle: String, part: SocialPart) -> Bool {
        isInPartTwo(chapterTitle) == (part == .two)
    }

    /// Classes 7 and 8 number Part 2 straight on from Part 1 (on their covers); Class 9 lists its Part 2 by name.
    private static func isInPartTwo(_ chapterTitle: String) -> Bool {
        if socialPart2.contains(chapterTitle) { return true }
        let lastOfPartOne = ["cover_c7_ss_ch": 12, "cover_c8_ss_ch": 7]
        guard let cover = covers[chapterTitle] else { return false }
        return lastOfPartOne.contains { prefix, last in
            cover.hasPrefix(prefix) && (Int(cover.dropFirst(prefix.count)) ?? 0) > last
        }
    }

    /// The cover is a finished picture with the chapter's name on it.
    var coverHasTitle: Bool { Self.covers[title] != nil }
    static func coverHasTitle(_ chapterTitle: String) -> Bool { covers[chapterTitle] != nil }
}

@MainActor
enum FlashcardLibrary {

    static func isInPart(_ chapterTitle: String, part: SocialPart) -> Bool {
        DeckChapter.isInPart(chapterTitle, part: part)
    }

    /// The social science subject a chapter belongs to (for Class 10, the book it is in).
    static func branch(of chapterTitle: String, grade: String = "Class 10") -> SocialBranch? {
        guard let chapter = CurriculumCatalog.shared.allChapters.first(where: { $0.chapterName == chapterTitle && $0.normalizedGrade == grade }) else { return nil }
        return SocialBranch.allCases.first { $0.contains(subject: chapter.subject) }
    }

    static func cards(for topic: NCERTTopic) -> [FlashcardCard] {
        let terms = keywords(for: topic)
        if let concept = CompiledCurriculumStore.shared.entry(forLabel: topic.title)?.concept {
            // Every topic has a key pitfall: the curriculum's own misconception, else the question the topic is checked on
            // The wrong idea is always labelled as wrong: run together with its correction, it read as a fact
            let pitfall = ShortCards.withoutFigureReferences(concept.misconceptions.first.map { "Not true: \($0.wrong)\n\nCorrect: \(OwnWords.shownFix($0.fix, of: concept))" }
                ?? "Don't just repeat the card: explain it in your own words with an example. \(concept.probe)")
            // The textbook diagrams of the concept: the first on its own card, each other on a card of its own
            let diagrams = ConceptDiagrams.diagrams(for: concept.conceptId)
            let needed = concept.keyPoints.filter { $0.role == .core }.flatMap(\.requiredEvidence)
            let short = ShortCards.text(conceptId: concept.conceptId, label: concept.label, passage: concept.cardText, mustHold: needed)
            let deckTerms = short.terms + terms
            var cards = [FlashcardCard(id: concept.conceptId, title: concept.label, body: short.body, imageName: diagrams.first?.image, figureCaption: diagrams.first?.title, pitfall: pitfall, keywords: deckTerms)]
            for (index, diagram) in diagrams.dropFirst().enumerated() {
                cards.append(FlashcardCard(id: "\(concept.conceptId)#fig\(index + 2)", title: diagram.title, body: diagram.note, imageName: diagram.image, figureCaption: diagram.title, pitfall: pitfall, keywords: terms))
            }
            return cards
        }
        return []
    }

    /// Terms the curriculum lists don't cover: the card title's own words and the long technical words in the text.
    private static func derivedTerms(title: String, body: String) -> [String] {
        let skip: Set<String> = ["through", "because", "between", "during", "together", "multicellular", "environment", "temporary", "extensions", "impossible"]
        func words(_ text: String) -> [String] {
            text.components(separatedBy: CharacterSet.letters.inverted).filter { $0.count >= 5 }
        }
        let fromTitle = words(title)
        let fromBody = words(body).filter { $0.count >= 9 && !skip.contains($0.lowercased()) }
        var seen = Set<String>()
        return (fromTitle + fromBody).filter { seen.insert($0.lowercased()).inserted }.prefix(12).map { $0 }
    }

    /// The topic's key terms: the evidence phrases the engine looks for, or the curriculum's own term lists.
    static func keywords(for topic: NCERTTopic) -> [String] {
        var raw: [String]
        if let entry = CompiledCurriculumStore.shared.entry(forLabel: topic.title) {
            raw = entry.concept.keyPoints.flatMap(\.requiredEvidence) + entry.chapter.chapterVocabulary
        } else {
            raw = (topic.ib.groups + topic.parakh.groups).flatMap(\.terms)
        }
        var seen = Set<String>()
        return raw
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 3 && seen.insert($0.lowercased()).inserted }
            .sorted { $0.count > $1.count }           // longest first, so a phrase wins over its words
            .prefix(40).map { $0 }
    }

    /// Chapters for the Study Deck. `subject` is "Science" or "Social Science".
    private static var chapterCache: [String: [DeckChapter]] = [:]

    /// Built once per subject and grade: it reads the whole curriculum, so it is kept after the first time.
    static func chapters(subject: String, grade: String) -> [DeckChapter] {
        guard CurriculumCatalog.shared.isLoaded else { return [] }
        let key = subject + "|" + grade
        if let cached = chapterCache[key] { return cached }
        let built = buildChapters(subject: subject, grade: grade)
        chapterCache[key] = built
        return built
    }

    private static func buildChapters(subject: String, grade: String) -> [DeckChapter] {
        let catalog = CurriculumCatalog.shared
        var seen = Set<String>()
        let source: [ChapterData]
        if subject == "Science" {
            source = catalog.chapters(forGrade: grade, subject: "Science")
        } else {
            source = catalog.socialBranches.flatMap { catalog.chapters(forGrade: grade, subject: "Social Science", branch: $0) }
        }
        return source
            .filter { seen.insert($0.chapterName).inserted }
            .enumerated()
            .sorted { (a, b) in
                let x = DeckChapter.bookOrder(a.element.chapterName), y = DeckChapter.bookOrder(b.element.chapterName)
                return x == y ? catalog.textbookIndex(a.element) < catalog.textbookIndex(b.element) : x < y
            }
            .map(\.element)
            .map { chapter in
                let cards = catalog.topics(forChapter: chapter).flatMap { cards(for: $0) }
                return DeckChapter(id: "\(grade)-\(chapter.chapterName)", title: chapter.chapterName, subject: subject, cards: cards)
            }
            .filter { !$0.cards.isEmpty }
    }
}
