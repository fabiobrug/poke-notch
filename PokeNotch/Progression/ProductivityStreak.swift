//
//  ProductivityStreak.swift
//  PokeNotch
//
//  Consecutive-day productivity streak and its (capped) XP multiplier. Pure logic.
//

import Foundation

nonisolated enum ProductivityStreak {
    /// Extra XP per streak day, and the cap.
    static let perDayBonus = 0.02
    static let maxBonus = 0.20

    /// Length of the current streak of consecutive active days. Counts today if
    /// active, otherwise a streak ending yesterday still counts (you don't lose it
    /// until a full day passes with no activity).
    static func streak(activeDays: Set<Date>, today: Date, calendar: Calendar = .current) -> Int {
        let normalized = Set(activeDays.map { calendar.startOfDay(for: $0) })
        let t = calendar.startOfDay(for: today)

        var day: Date
        if normalized.contains(t) {
            day = t
        } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: t),
                  normalized.contains(yesterday) {
            day = yesterday
        } else {
            return 0
        }

        var count = 0
        while normalized.contains(day) {
            count += 1
            guard let prev = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = prev
        }
        return count
    }

    /// XP multiplier for a streak length. The bonus starts on the SECOND consecutive
    /// day (a single day is not yet a streak) and is capped so it can't run away.
    static func multiplier(streak: Int) -> Double {
        1.0 + min(maxBonus, perDayBonus * Double(max(0, streak - 1)))
    }
}
