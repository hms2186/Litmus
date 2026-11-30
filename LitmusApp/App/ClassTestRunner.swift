//
//  ClassTestRunner.swift
//  Development builds only. Grades every topic of one class on the device itself, with the app's own grading code and
//  model, and shows what it is doing. Nothing is saved to the learner's progress: only the grader is called.
//
//  Start it with the launch arguments:  -classTest "Class 10"
//  Results are added, one line to an answer, to Documents/class_test_<class>.jsonl. Starting again continues where the
//  last run stopped, so a run that was interrupted (or crashed) loses nothing.
//

#if DEBUG
import SwiftUI
import Combine

nonisolated struct ClassTestLine: Codable, Sendable {
    var conceptId: String
    var subject: String
    var chapter: String
    var chapterNumber: Int
    var topic: String
    /// "textbook" should pass; "keywords" and "wrongTopic" must not
    var kind: String
    var started = false
    var passed = false
    var blocked = false
    var outcome = ""
    var seconds = 0.0
    var modelCalls = 0
    /// Core checks that did not come back yes, as "state: criterion"
    var notCredited: [String] = []
    var shownRight = 0
}

@MainActor
final class ClassTest: ObservableObject {
    @Published var done = 0
    @Published var total = 0
    @Published var current = ""
    @Published var recent: [String] = []
    @Published var textbook = (passed: 0, run: 0)
    @Published var falsePasses = 0
    @Published var finished = false

    static var requestedClass: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-classTest"), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    /// The topic's key phrases with no explanation: strung together, or padded into sentences, turn about.
    private static func keywords(_ concept: CompiledConcept, padded: Bool) -> String {
        var seen = Set<String>()
        let all = concept.keyPoints.flatMap(\.requiredEvidence).filter { seen.insert($0.lowercased()).inserted }
        let step = max(1, all.count / 8)
        let picked = Array((stride(from: 0, to: all.count, by: step).map { all[$0] } + all).prefix(8))
        guard padded, picked.count >= 4 else { return picked.joined(separator: " ") }
        let half = picked.count / 2
        return "This topic is about \(picked[0]) and \(picked[1]). There is \(picked[2..<half].joined(separator: " and ")). "
            + "It has \(picked[half]), and we see \(picked[(half + 1)...].joined(separator: " and ")) in it."
    }

    func run(grade: String) async {
        UIApplication.shared.isIdleTimerDisabled = true
        let entries = CompiledCurriculumStore.shared.entriesById.values
            .filter { $0.chapter.gradeLevel == grade }
            .sorted { ($0.chapter.subject, $0.chapter.book ?? "", $0.chapter.chapterNumber ?? 0, $0.concept.conceptId)
                    < ($1.chapter.subject, $1.chapter.book ?? "", $1.chapter.chapterNumber ?? 0, $1.concept.conceptId) }
        total = entries.count * 3
        let file = URL.documentsDirectory.appending(path: "class_test_\(grade.replacingOccurrences(of: " ", with: "_")).jsonl")
        let earlier = ((try? String(contentsOf: file, encoding: .utf8)) ?? "").split(separator: "\n")
            .compactMap { try? JSONDecoder().decode(ClassTestLine.self, from: Data($0.utf8)) }
        var finishedKeys = Set<String>()
        for line in earlier where !line.started {
            finishedKeys.insert(line.conceptId + line.kind)
            count(line)
        }
        if !FileManager.default.fileExists(atPath: file.path()) { FileManager.default.createFile(atPath: file.path(), contents: nil) }
        guard let handle = try? FileHandle(forWritingTo: file) else { current = "Could not write the results file"; return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        func write(_ line: ClassTestLine) {
            guard let data = try? JSONEncoder().encode(line) else { return }
            try? handle.write(contentsOf: data + Data("\n".utf8))
        }

        let coordinator = GradingCoordinator(transport: LitmusApp.transport, settings: GradingSettings())
        guard LitmusApp.transport.isReady else { current = "The on-device model is not available on this device"; return }

        for (index, entry) in entries.enumerated() {
            let concept = entry.concept
            // Another chapter's topic, half the class away
            let other = entries[(index + entries.count / 2) % entries.count].concept
            let answers = [("textbook", concept.cardText),
                           ("keywords", Self.keywords(concept, padded: index % 2 == 1)),
                           ("wrongTopic", other.cardText)]
            for (kind, answer) in answers where !finishedKeys.contains(concept.conceptId + kind) {
                var line = ClassTestLine(conceptId: concept.conceptId, subject: entry.chapter.subject, chapter: entry.chapter.chapterName,
                                         chapterNumber: entry.chapter.chapterNumber ?? 0, topic: concept.label, kind: kind)
                current = "\(entry.chapter.subject) · Chapter \(entry.chapter.chapterNumber ?? 0)\n\(concept.label)\nChecking: \(kind)"
                // Written before grading: a line with no result after it names the answer the app stopped on
                line.started = true
                write(line)
                let began = Date()
                let result = await coordinator.grade(answer: answer, concept: concept, chapter: entry.chapter, spoken: false)
                line.started = false
                line.seconds = (Date().timeIntervalSince(began) * 10).rounded() / 10
                switch result {
                case .blocked:
                    line.blocked = true
                    line.outcome = "blocked"
                case .graded(let graded):
                    let outcome = graded.decision.outcome
                    line.outcome = outcome.storageName
                    line.passed = outcome == .mastered || outcome == .likelyMastered
                    line.modelCalls = graded.log.modelCalls
                    line.shownRight = graded.decision.report.right.count
                    line.notCredited = concept.keyPoints.filter { $0.role == .core }.flatMap(\.checks).filter(\.isRequired)
                        .compactMap { check in
                            let state = graded.results[check.id]?.state ?? .uncertain
                            return state == .yes ? nil : "\(state.rawValue): \(check.criterion)"
                        }
                }
                write(line)
                count(line)
            }
        }
        current = "Finished"
        finished = true
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func count(_ line: ClassTestLine) {
        done += 1
        if line.kind == "textbook" {
            textbook = (textbook.passed + (line.passed ? 1 : 0), textbook.run + 1)
        } else if line.passed {
            falsePasses += 1
        }
        let good = line.kind == "textbook" ? line.passed : !line.passed
        recent = Array((["\(good ? "✓" : "✗")  \(line.kind): \(line.topic)"] + recent).prefix(8))
    }
}

struct ClassTestView: View {
    let grade: String
    @StateObject private var test = ClassTest()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("\(grade) topic test").font(.largeTitle.bold())
            ProgressView(value: Double(test.done), total: Double(max(test.total, 1)))
            Text("\(test.done) of \(test.total) answers graded").font(.title3.monospacedDigit())
            Text(test.current).font(.title2)
            Text("Textbook answers passed: \(test.textbook.passed) of \(test.textbook.run)").font(.title3)
            Text("Keyword or wrong-topic answers that passed (should be 0): \(test.falsePasses)")
                .font(.title3).foregroundStyle(test.falsePasses == 0 ? .green : .red)
            Divider()
            ForEach(Array(test.recent.enumerated()), id: \.offset) { Text($0.element).font(.callout).lineLimit(1) }
            Spacer()
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.black)
        .foregroundStyle(.white)
        .task { await test.run(grade: grade) }
    }
}
#endif
