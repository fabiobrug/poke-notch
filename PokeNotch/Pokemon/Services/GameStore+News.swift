//
//  GameStore+News.swift
//  PokeNotch
//
//  Short-lived headlines on the Partner screen ("You got the Charizardite X!",
//  "The Day Care couple found an Egg!"), in the games' voice.
//

import Combine
import Foundation

nonisolated struct GameNews: Sendable, Equatable {
    let text: String
    let icon: String
    let until: Date
}

extension GameStore {
    /// Shows a headline on the Partner screen for a while (default 10 minutes).
    func announce(_ text: String, icon: String = "sparkles", for duration: TimeInterval = 600, now: Date = Date()) {
        news = GameNews(text: text, icon: icon, until: now.addingTimeInterval(duration))
        objectWillChange.send()
    }

    func newsLine(now: Date = Date()) -> CompanionStatus? {
        guard let news, news.until > now else { return nil }
        return CompanionStatus(icon: news.icon, title: news.text)
    }
}
