//
//  AppLinks.swift
//  The web and mail addresses the app points to, in one place.
//

import Foundation

enum AppLinks {
    // TODO: replace with live GitHub Pages URL before submission
    static let privacyPolicy = URL(string: "https://example.com/litmus/privacy")!

    // TODO: replace with final support email address before submission
    static let supportEmail = "support@example.com"

    static let supportMailto = URL(string: "mailto:\(supportEmail)")!

    /// A mail draft about one flashcard, with the card (and the chapter, where known) already filled in
    static func errorReport(chapter: String?, card: String) -> URL {
        var mail = URLComponents()
        mail.scheme = "mailto"
        mail.path = supportEmail
        mail.queryItems = [
            URLQueryItem(name: "subject", value: "Litmus flashcard error: \(card)"),
            URLQueryItem(name: "body", value: (chapter.map { "Chapter: \($0)\n" } ?? "") + "Card: \(card)\n\nWhat looks wrong:\n")
        ]
        return mail.url ?? supportMailto
    }
}
