//
//  TopicChooserSheet.swift
//  Choosing a topic without leaving the screen: the learner's chapter covers by subject, then that chapter's topics, as
//  on Home. The Timer uses it, so that tab does not depend on Home.
//

import SwiftUI

struct TopicChooserSheet: View {
    /// The learner's class, "Class 10"
    let grade: String
    /// The topic already chosen: the sheet opens on its chapter's topics
    var current: NCERTTopic? = nil
    var onChoose: (NCERTTopic) -> Void
    var onClose: () -> Void

    @ObservedObject private var catalog = CurriculumCatalog.shared
    @StateObject private var voiceSearch = LiveSpeechRecorder()
    @State private var subject: Subject = .science
    @State private var search = ""
    /// The chapter whose topics are open
    @State private var openChapter: OpenChapter?

    private struct OpenChapter: Identifiable, Hashable { let id: String }

    private var covers: [String: String] {
        let decks = FlashcardLibrary.chapters(subject: "Science", grade: grade)
            + FlashcardLibrary.chapters(subject: "Social Science", grade: grade)
        return Dictionary(decks.compactMap { deck in deck.coverImage.map { (deck.title, $0) } }, uniquingKeysWith: { first, _ in first })
    }

    private enum Subject: String, CaseIterable, Identifiable {
        case science = "Science"
        case socialScience = "Social Science"
        var id: String { rawValue }
    }

    private struct ChapterGroup: Identifiable {
        let title: String
        let chapters: [ChapterData]
        var id: String { title }
    }

    private struct Match: Identifiable {
        let chapter: String
        let topic: NCERTTopic
        var id: String { chapter + topic.title }
    }

    /// Social Science in textbook order, each chapter once, as on Home
    private var socialChapters: [ChapterData] {
        var seen = Set<String>()
        return catalog.socialBranches
            .flatMap { catalog.chapters(forGrade: grade, subject: "Social Science", branch: $0) }
            .filter { seen.insert($0.chapterName).inserted }
            .sorted { a, b in
                let x = DeckChapter.bookOrder(a.chapterName), y = DeckChapter.bookOrder(b.chapterName)
                return x == y ? catalog.textbookIndex(a) < catalog.textbookIndex(b) : x < y
            }
    }

    /// Science is one book. Social Science is split as Home splits it: two parts in Class 9, four books in Class 10, and
    /// one list below that. A chapter's number is its place in its group, as on Home's tiles
    private var groups: [ChapterGroup] {
        guard subject == .socialScience else {
            return [ChapterGroup(title: "", chapters: catalog.chapters(forGrade: grade, subject: "Science"))]
        }
        let all = socialChapters
        let split: [ChapterGroup]
        switch grade {
        case "Class 9":
            split = SocialPart.allCases.map { part in
                ChapterGroup(title: part.rawValue, chapters: all.filter { FlashcardLibrary.isInPart($0.chapterName, part: part) })
            }
        case "Class 10":
            split = SocialBranch.allCases.map { branch in
                ChapterGroup(title: branch.rawValue, chapters: all.filter { branch.contains(subject: $0.subject) })
            }
        default:
            split = [ChapterGroup(title: "", chapters: all)]
        }
        return split.filter { !$0.chapters.isEmpty }
    }

    private var query: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// A search looks through the topics and chapter names of both subjects
    private var matches: [Match] {
        (catalog.chapters(forGrade: grade, subject: "Science") + socialChapters).flatMap { chapter in
            catalog.topics(forChapter: chapter)
                .filter { $0.title.localizedCaseInsensitiveContains(query) || chapter.chapterName.localizedCaseInsensitiveContains(query) }
                .map { Match(chapter: chapter.chapterName, topic: $0) }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if query.isEmpty { shelf } else { results }
            }
            .modifier(TopBar {
                VStack(spacing: 4) {
                    Picker("Subject", selection: $subject) {
                        ForEach(Subject.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20)
                    SheetSearchField(prompt: "Search topics", search: $search, voiceSearch: voiceSearch)
                }
            })
            .navigationTitle("Choose a Topic")
            .navigationBarTitleDisplayMode(.inline)
            .containerBackground(for: .navigation) { AppBackground(showsLaunchBackdrop: false) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { onClose() } label: { Image(systemName: "xmark") }
                        .tint(.white)
                        .accessibilityLabel("Close")
                }
            }
            // The system's own push. A zoom out of the cover blanked this sheet for most of a second on iPad
            .navigationDestination(item: $openChapter) { chapter in
                topicList(chapter.id)
            }
        }
        .tint(.white)
        .preferredColorScheme(.dark)
        // Changing a topic starts inside its chapter; the back chevron leads to the covers
        .onAppear {
            guard let current else { return }
            if socialChapters.contains(where: { $0.chapterName == current.chapter }) { subject = .socialScience }
            var atOnce = Transaction()
            atOnce.disablesAnimations = true
            withTransaction(atOnce) { openChapter = OpenChapter(id: current.chapter) }
        }
        .onDisappear { voiceSearch.stopRecording() }
    }

    /// Every chapter's cover in a grid, so all of them are in reach without swiping sideways
    private var shelf: some View {
        // Measured around the scroll view, not inside it: the columns are fixed, so a width read from the content could
        // grow but never shrink, and one wide first pass left the grid wider than its sheet
        GeometryReader { proxy in
            grid(width: max(0, proxy.size.width - 40))
        }
    }

    private func grid(width: CGFloat) -> some View {
        let gap: CGFloat = 14
        let narrow = width < 500
        let columns = narrow ? 2 : max(3, Int((width + gap) / (190 + gap)))
        let side = max(0, ((width - gap * CGFloat(columns - 1)) / CGFloat(columns)).rounded(.down))
        let covers = covers
        return ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 12) {
                        if !group.title.isEmpty {
                            Text(group.title)
                                .font(.headline)
                                .foregroundStyle(.white.opacity(0.7))
                                .accessibilityAddTraits(.isHeader)
                        }
                        if side > 0 {
                            LazyVGrid(columns: Array(repeating: GridItem(.fixed(side), spacing: gap), count: columns), alignment: .leading, spacing: gap) {
                                ForEach(Array(group.chapters.enumerated()), id: \.element.chapterName) { index, chapter in
                                    tile(chapter, number: index + 1, cover: covers[chapter.chapterName], side: side, compact: narrow)
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }

    private func tile(_ chapter: ChapterData, number: Int, cover: String?, side: CGFloat, compact: Bool) -> some View {
        let shape = ChapterCoverArt.shape(side: side)
        let count = catalog.topics(forChapter: chapter).count
        return Button {
            voiceSearch.stopRecording()
            openChapter = OpenChapter(id: chapter.chapterName)
        } label: {
            // 250 is the tile Home's labels are designed for, so they keep the same proportion to the cover here
            ChapterCoverArt(chapterName: chapter.chapterName, number: number, topicCount: count,
                            cover: cover, side: side, unit: side / 250, compact: compact)
                .contentShape(shape)
        }
        .buttonStyle(.cardPressSpring)
        .accessibilityLabel("\(chapter.chapterName), \(count) topics")
        .accessibilityIdentifier("chooser-chapter")
    }

    private func topicList(_ name: String) -> some View {
        let chapter = groups.flatMap(\.chapters).first { $0.chapterName == name }
        let topics = chapter.map { catalog.topics(forChapter: $0) } ?? []
        return TopicPickerSheet(
            chapterName: name,
            items: topics.map { TopicPickerSheet.Item(id: $0.title, title: $0.title) },
            style: .tapToContinue,
            isPushed: true,
            onChoose: { id in
                if let topic = topics.first(where: { $0.title == id }) { onChoose(topic) }
            },
            onClose: { openChapter = nil }
        )
    }

    private var results: some View {
        let found = matches
        return List {
            ForEach(found) { match in topicRow(match.topic, caption: match.chapter) }
            if found.isEmpty {
                Text("No topics match \u{201C}\(query)\u{201D}")
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    /// One tap chooses the topic and goes on, as in the chapter's sheet
    private func topicRow(_ topic: NCERTTopic, caption: String) -> some View {
        Button {
            onChoose(topic)
        } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(topic.title)
                        .scaledFont(size: 19)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                        .padding(.vertical, 4)
                    Text(caption)
                        .scaledFont(size: 14)
                        .foregroundStyle(.white.opacity(0.55))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.45))
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The subject picker and search field stay at the top, over whatever scrolls
private struct TopBar<Bar: View>: ViewModifier {
    @ViewBuilder var bar: () -> Bar

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            // Bright covers pass under this bar, so it takes the firm edge, not the soft fade (HIG, Scroll views)
            content.safeAreaBar(edge: .top, spacing: 0) { bar() }
                .scrollEdgeEffectStyle(.hard, for: .top)
        } else {
            content.safeAreaInset(edge: .top, spacing: 0) { bar().background(.ultraThinMaterial) }
        }
    }
}
