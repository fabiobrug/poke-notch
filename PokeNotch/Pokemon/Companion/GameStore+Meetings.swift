//
//  GameStore+Meetings.swift
//  PokeNotch
//
//  Calendar meetings: while one is in progress the partner waits quietly (no
//  bouncing halo, a calm pose), and a day with 2+ hours of meetings still counts
//  toward your productivity streak — meetings are work too.
//

import Combine
import Foundation

/// A calendar event, reduced to what the meeting rules need.
nonisolated struct MeetingWindow: Sendable, Equatable {
    let start: Date
    let end: Date
    let isAllDay: Bool
    /// Holidays / birthdays calendars aren't meetings.
    let isHoliday: Bool
}

nonisolated enum MeetingRules {
    /// Minutes of meetings that make a day count for the streak.
    static let streakMinutes = 120

    static func counts(_ event: MeetingWindow) -> Bool {
        !event.isAllDay && !event.isHoliday && event.end > event.start
            && event.end.timeIntervalSince(event.start) <= 8 * 3600
    }

    static func isInMeeting(_ events: [MeetingWindow], now: Date) -> Bool {
        events.contains { counts($0) && $0.start <= now && now < $0.end }
    }
}

extension GameStore {
    /// Once a minute: update the meeting state and log meeting minutes.
    func meetingTick(now: Date = Date()) {
        let meeting = MeetingRules.isInMeeting(meetingProvider(), now: now)
        if meeting != inMeeting { inMeeting = meeting }
        guard meeting else { return }
        let today = DayKey.string(for: now)
        extras.update {
            $0.log(now: now) { $0.meetingMinutes += 1 }
            if ($0.dayLogs[today]?.meetingMinutes ?? 0) >= MeetingRules.streakMinutes {
                $0.meetingDays.insert(today)
            }
        }
    }

    /// Meeting-heavy days, as start-of-day dates (fed into the streak).
    func meetingStreakDays() -> Set<Date> {
        let fmt = DateFormatter()
        fmt.calendar = Calendar.current
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        return Set(extras.state.meetingDays.compactMap { fmt.date(from: $0).map { Calendar.current.startOfDay(for: $0) } })
    }
}
