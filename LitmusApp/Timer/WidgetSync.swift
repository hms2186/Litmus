//
//  WidgetSync.swift
//  Keeps what is outside the app up to date: the Home Screen and Lock Screen widgets (the flashcards of what was finished
//  lately, the week's streak, today's daily goal) and the reminders that depend on the same progress.
//
//  The widgets show exactly what the app shows: the Revise widget takes its topics from the same finished sessions as the
//  Revise tile on Home, and the goal ring from the same day log as the weekly streak. Called when the app opens or goes to
//  the background, and, through `progressChanged()`, every time study progress is saved.
//

import Foundation
import SwiftUI
import UIKit
import WidgetKit

@MainActor
enum WidgetSync {
    private static var pending = false

    /// Study progress was saved (a session ended, an explanation finished, the goal changed, a week turned over). The several
    /// saves one event makes are folded into one update, made a moment later so every one of them is in.
    nonisolated static func progressChanged() {
        Task { @MainActor in
            guard !pending else { return }
            pending = true
            try? await Task.sleep(for: .milliseconds(250))
            pending = false
            refresh(fallback: nil)
            await NotificationManager.shared.syncProgressReminders()
        }
    }

    /// - Parameter fallback: unused now that the widget follows the app's Revise tile, which stays empty until a session is
    ///   finished; kept so the callers did not have to change.
    static func refresh(fallback: NCERTTopic?) {
        let progress = StudyProgressManager.shared
        var topics: [LitmusRevisionTopic] = []
        var seen = Set<String>()

        // The same finished sessions as the Revise tile on Home, one per chapter
        for record in progress.finishedSessions(limit: 12) {
            guard seen.insert("\(record.subject)|\(record.chapter)").inserted,
                  let topic = CurriculumCatalog.shared.topic(withTitle: record.topic) else { continue }
            let cards = FlashcardLibrary.cards(for: topic)
            // The same picture as the Revise tile on Home: the chapter's cover, else the first diagram on its cards
            let picture = DeckChapter.cover(ofChapter: topic.chapter) ?? cards.first(where: { $0.imageName != nil })?.imageName
            let cover = picture.flatMap(saveCover)
            topics.append(LitmusRevisionTopic(id: topic.title, topic: topic.title, chapter: topic.chapter, subject: topic.subject, cover: cover, cardCount: cards.count))
            if topics.count == 6 { break }
        }

        let today = progress.goalProgress(on: Date())
        let streak = progress.streakDays
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()

        LitmusWidgetStore.save(LitmusWidgetSnapshot(
            topics: topics,
            weeklyStreaks: progress.weeklyStreaks,
            streakDays: streak,
            streakEnds: streak > 0 ? LitmusShared.dayKey(today.met ? Date() : yesterday) : nil,
            coins: progress.coins,
            goalMinutes: today.goal,
            studiedMinutes: today.minutes,
            goalDay: LitmusShared.dayKey(Date()),
            updated: Date()
        ))
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Writes a small copy of a cover image where the widget can read it. Returns its file name.
    private static func saveCover(_ imageName: String) -> String? {
        guard let folder = LitmusWidgetStore.coversFolder else { return nil }
        let fileName = imageName + ".jpg"
        let url = folder.appendingPathComponent(fileName)
        if FileManager.default.fileExists(atPath: url.path) { return fileName }
        guard let image = UIImage(named: imageName) else { return nil }
        let width: CGFloat = 520
        let size = CGSize(width: width, height: width * image.size.height / max(1, image.size.width))
        let small = UIGraphicsImageRenderer(size: size).image { _ in
            UIColor(ConceptDiagrams.backdrop(for: imageName)).setFill()
            UIRectFill(CGRect(origin: .zero, size: size))
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let data = small.jpegData(compressionQuality: 0.85) else { return nil }
        try? data.write(to: url)
        return fileName
    }
}
