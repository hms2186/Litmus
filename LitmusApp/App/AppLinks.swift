//
//  AppLinks.swift
//  The web and mail addresses the app points to, in one place.
//

import Foundation

enum AppLinks {
    /// The website's Privacy section. If the site moves, change SITE_URL in the website project too
    static let privacyPolicy = URL(string: "https://litmus.litmusapp-support.workers.dev/#privacy")!

    /// The same address as on the website's Support and Privacy sections
    static let supportEmail = "litmusapp.support@gmail.com"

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
