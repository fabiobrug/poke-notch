//
//  CompanionMood.swift
//  PokeNotch
//
//  What the partner is doing right now, derived from how you work: it runs while
//  you type fast, hops when you push a commit, dozes off when you step away, sleeps
//  through the night (Ghost/Dark types stay up), and keeps quiet in meetings.
//  Pure value logic — unit tested.
//

import Foundation

/// Time of day as the games use it. PokéAPI evolution rules say "day"/"night"/"dusk".
nonisolated enum TimeOfDay: String, Codable, Sendable, CaseIterable {
    case morning, day, dusk, night

    static func at(_ date: Date, calendar: Calendar = .current) -> TimeOfDay {
        switch calendar.component(.hour, from: date) {
        case 5..<10: .morning
        case 10..<17: .day
        case 17..<19: .dusk
        default: .night
        }
    }

    /// Whether this time satisfies a PokéAPI `time_of_day` ("" / nil = any time).
    func matches(apiValue: String?) -> Bool {
        guard let value = apiValue?.lowercased(), !value.isEmpty else { return true }
        switch value {
        case "day": return self == .morning || self == .day
        case "night": return self == .night
        case "dusk": return self == .dusk
        default: return true
        }
    }

    var isNight: Bool { self == .night }

    var label: String {
        switch self {
        case .morning: "Morning"
        case .day: "Day"
        case .dusk: "Dusk"
        case .night: "Night"
        }
    }

    var symbol: String {
        switch self {
        case .morning: "sunrise.fill"
        case .day: "sun.max.fill"
        case .dusk: "sunset.fill"
        case .night: "moon.stars.fill"
        }
    }
}

nonisolated enum CompanionActivity: String, Sendable, Equatable {
    /// Calm idle bob.
    case idle
    /// You're typing — it taps along.
    case typing
    /// You're typing FAST — it runs.
    case running
    /// A commit just landed — it hops for joy.
    case celebrating
    /// Just woke up because you came back.
    case waking
    /// You stepped away — it dozed off (daytime nap).
    case napping
    /// Night and you're away — fast asleep.
    case sleeping
    /// You're in a calendar meeting — it waits quietly.
    case busy
    /// Music is playing — it sways to the beat.
    case dancing

    var isResting: Bool { self == .napping || self == .sleeping }
}

/// Inputs the mood engine needs, updated on every keystroke / commit.
nonisolated struct CompanionClock: Sendable, Equatable {
    private(set) var lastInputAt: Date?
    /// When the clock started (app launch): idle time counts from here until the first keystroke.
    let startedAt: Date
    private var samples: [Sample] = []
    var celebratingUntil: Date?
    var wokeAt: Date?

    private struct Sample: Sendable, Equatable {
        let time: TimeInterval
        let count: Int
    }

    /// Typing-rate window (seconds).
    static let rateWindow: TimeInterval = 4

    init(startedAt: Date = Date()) {
        self.startedAt = startedAt
    }

    /// Records typed characters. Returns true when this input woke a resting partner.
    @discardableResult
    mutating func recordInput(_ count: Int, at now: Date, wasResting: Bool) -> Bool {
        guard count > 0 else { return false }
        lastInputAt = now
        let t = now.timeIntervalSinceReferenceDate
        samples.append(Sample(time: t, count: count))
        samples.removeAll { t - $0.time > Self.rateWindow }
        if wasResting {
            wokeAt = now
            return true
        }
        return false
    }

    /// Characters per second over the last few seconds.
    func rate(at now: Date) -> Double {
        let t = now.timeIntervalSinceReferenceDate
        let recent = samples.filter { t - $0.time <= Self.rateWindow }
        return Double(recent.reduce(0) { $0 + $1.count }) / Self.rateWindow
    }

    mutating func celebrate(at now: Date, duration: TimeInterval = 2.5) {
        celebratingUntil = now.addingTimeInterval(duration)
    }
}

nonisolated enum CompanionMoodEngine {
    /// Away this long → the partner dozes off (nocturnal types nap sooner by day).
    static let napAfter: TimeInterval = 4 * 60
    static let nocturnalDayNapAfter: TimeInterval = 2 * 60
    /// Typing this fast (chars/second) → running.
    static let runRate = 3.5
    /// Typed within this long → "typing".
    static let typingWindow: TimeInterval = 3
    static let wakeDuration: TimeInterval = 2.5

    /// Ghost and Dark types are night owls.
    static func isNocturnal(types: [String]) -> Bool {
        types.contains { $0 == "ghost" || $0 == "dark" }
    }

    static func activity(clock: CompanionClock, now: Date, timeOfDay: TimeOfDay,
                         nocturnal: Bool, inMeeting: Bool, musicPlaying: Bool = false) -> CompanionActivity {
        if let until = clock.celebratingUntil, now < until { return .celebrating }
        if let woke = clock.wokeAt, now.timeIntervalSince(woke) < wakeDuration { return .waking }
        if inMeeting { return .busy }

        let idle = now.timeIntervalSince(clock.lastInputAt ?? clock.startedAt)
        if idle < typingWindow {
            if clock.rate(at: now) >= runRate { return .running }
            return musicPlaying ? .dancing : .typing
        }
        let napThreshold = (nocturnal && !timeOfDay.isNight) ? nocturnalDayNapAfter : napAfter
        guard idle >= napThreshold else { return musicPlaying ? .dancing : .idle }
        if timeOfDay.isNight { return nocturnal ? .idle : .sleeping }
        return .napping
    }
}

// MARK: - Bond (friendship / affection)

nonisolated enum BondRules {
    static let maxAffection = 255
    /// Affection a freshly caught Pokémon starts with (PokéAPI base happiness is
    /// usually 50); hatched Pokémon start much closer to you, as in the games.
    static let caughtAffection = 50
    static let hatchedAffection = 120
    /// Friendship evolutions (Eevee → Espeon/Umbreon, Riolu → Lucario…) need this
    /// much, like the modern games' 160 happiness.
    static let evolutionThreshold = 160
    /// Mega Evolution needs a strong bond on top of the Mega Ring and the stone.
    static let megaThreshold = 200

    static let petGain = 2
    static let petsCountedPerDay = 5
    static let levelUpGain = 2
    static let levelUpGainCapPerAward = 6
    static let candyGain = 3
    static let battleWinGain = 1
    static let hatchPartnerGain = 1
    /// +1 per this many ACTIVE minutes as partner, capped per day.
    static let minutesPerTimeGain = 10
    static let timeGainCapPerDay = 12

    /// Pokémon from saves made before friendship existed: long-time companions
    /// start a little closer to you.
    static func legacyAffection(level: Int) -> Int {
        min(140, caughtAffection + max(0, level))
    }

    static func clamp(_ value: Int) -> Int { min(maxAffection, max(0, value)) }

    /// 0…5 hearts.
    static func hearts(_ affection: Int) -> Int { min(5, max(0, clamp(affection) / 51)) }

    static func label(_ affection: Int) -> String {
        switch clamp(affection) {
        case 0..<50: "It's still getting used to you."
        case 50..<100: "It's warming up to you."
        case 100..<150: "It's friendly toward you."
        case 150..<200: "It's quite fond of you."
        case 200..<255: "It really trusts you."
        default: "It absolutely adores you!"
        }
    }
}
