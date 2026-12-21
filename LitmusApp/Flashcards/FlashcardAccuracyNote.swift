//
//  FlashcardAccuracyNote.swift
//  The line under a flashcard saying it may contain errors, with the way to report one.
//

import SwiftUI

struct FlashcardAccuracyNote: View {
    var chapter: String? = nil
    let card: String

    var body: some View {
        VStack(spacing: 0) {
            Text("Drafted automatically for revision \u{2014} may contain errors, check your textbook")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Link(destination: AppLinks.errorReport(chapter: chapter, card: card)) {
                Text("Report an error")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .underline()
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
        }
        .padding(.horizontal, 20)
    }
}
