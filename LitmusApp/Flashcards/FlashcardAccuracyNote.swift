//
//  FlashcardAccuracyNote.swift
//  The line under a flashcard saying it may contain errors, with the way to report one.
//

import SwiftUI

struct FlashcardAccuracyNote: View {
    var chapter: String? = nil
    let card: String
    @Environment(\.openURL) private var openURL
    @State private var noMailApp = false

    private var report: URL { AppLinks.errorReport(chapter: chapter, card: card) }

    var body: some View {
        VStack(spacing: 0) {
            Text("Drafted automatically for revision \u{2014} may contain errors, check your textbook")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                // With no mail app set up the draft cannot open, so the report is offered for copying instead
                openURL(report) { accepted in noMailApp = !accepted }
            } label: {
                Text("Report an error")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .underline()
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isLink)
            .alert("Email could not be opened", isPresented: $noMailApp) {
                Button("Copy report") { UIPasteboard.general.string = reportText }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Copy the report and send it to \(AppLinks.supportEmail).")
            }
        }
        .padding(.horizontal, 20)
    }

    /// The same address, subject and text the mail draft would have held
    private var reportText: String {
        let items = URLComponents(url: report, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return "To: \(AppLinks.supportEmail)\n" + items.compactMap { item in
            item.value.map { item.name == "subject" ? "Subject: \($0)\n" : $0 }
        }.joined(separator: "\n")
    }
}
