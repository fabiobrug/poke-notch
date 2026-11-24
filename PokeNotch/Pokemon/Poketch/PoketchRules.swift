//
//  PoketchRules.swift
//  PokeNotch
//
//  Pure logic behind the Pokétch apps (no UI, no system calls), so every rule is
//  unit-tested: timers keep start/end dates instead of ticking (they survive the
//  notch closing and the app restarting), counters are computed from deltas.
//

import Foundation

// MARK: - Stopwatch

nonisolated struct StopwatchState: Codable, Sendable, Equatable {
    /// When the current run started (nil = paused / reset).
    var startedAt: Date?
    /// Time banked by earlier runs.
    var accumulated: TimeInterval = 0
    /// Total elapsed time at each lap press (newest last).
    var laps: [TimeInterval] = []

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        startedAt = c.value(.startedAt, or: nil)
        accumulated = c.value(.accumulated, or: 0)
        laps = c.value(.laps, or: [])
    }

    var isRunning: Bool { startedAt != nil }

    func elapsed(now: Date) -> TimeInterval {
        accumulated + (startedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }

    mutating func start(now: Date) {
        guard startedAt == nil else { return }
        startedAt = now
    }

    mutating func pause(now: Date) {
        guard startedAt != nil else { return }
        accumulated = elapsed(now: now)
        startedAt = nil
    }

    mutating func lap(now: Date) {
        guard isRunning else { return }
        laps.append(elapsed(now: now))
        if laps.count > 99 { laps.removeFirst(laps.count - 99) }
    }

    mutating func reset() { self = StopwatchState() }

    /// Each lap's own duration (newest last).
    var lapDurations: [TimeInterval] {
        laps.enumerated().map { i, total in total - (i == 0 ? 0 : laps[i - 1]) }
    }
}

// MARK: - Kitchen timer

nonisolated struct KitchenTimerState: Codable, Sendable, Equatable {
    /// The length the timer was set to.
    var duration: TimeInterval = 5 * 60
    /// When it rings (running).
    var endsAt: Date?
    /// Time left while paused.
    var pausedRemaining: TimeInterval?

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        duration = c.value(.duration, or: 5 * 60)
        endsAt = c.value(.endsAt, or: nil)
        pausedRemaining = c.value(.pausedRemaining, or: nil)
    }

    var isRunning: Bool { endsAt != nil }
    var isPaused: Bool { endsAt == nil && pausedRemaining != nil }

    func remaining(now: Date) -> TimeInterval {
        if let endsAt { return max(0, endsAt.timeIntervalSince(now)) }
        return pausedRemaining ?? duration
    }

    /// 1 → full ring, 0 → done.
    func fractionLeft(now: Date) -> Double {
        guard duration > 0 else { return 0 }
        return min(1, max(0, remaining(now: now) / duration))
    }

    func isFinished(now: Date) -> Bool {
        if let endsAt { return now >= endsAt }
        return false
    }

    mutating func set(minutes: Double) {
        duration = max(1, minutes * 60)
        endsAt = nil
        pausedRemaining = nil
    }

    mutating func start(now: Date) {
        guard endsAt == nil else { return }
        endsAt = now.addingTimeInterval(pausedRemaining ?? duration)
        pausedRemaining = nil
    }

    mutating func pause(now: Date) {
        guard endsAt != nil else { return }
        pausedRemaining = remaining(now: now)
        endsAt = nil
    }

    mutating func reset() {
        endsAt = nil
        pausedRemaining = nil
    }
}

// MARK: - Pomodoro

nonisolated enum PomodoroPhase: String, Codable, Sendable {
    case focus, shortBreak, longBreak

    var label: String {
        switch self {
        case .focus: "FOCUS"
        case .shortBreak: "SHORT BREAK"
        case .longBreak: "LONG BREAK"
        }
    }
}

nonisolated struct PomodoroState: Codable, Sendable, Equatable {
    var phase: PomodoroPhase = .focus
    var endsAt: Date?
    var pausedRemaining: TimeInterval?
    var focusMinutes = 25
    var shortMinutes = 5
    var longMinutes = 15
    /// Focus blocks per set (a long break follows the last one).
    var setLength = 4
    /// Focus blocks done in the current set.
    var doneInSet = 0
    /// Focus blocks finished per day (DayKey).
    var cycles: [String: Int] = [:]

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        phase = c.value(.phase, or: .focus)
        endsAt = c.value(.endsAt, or: nil)
        pausedRemaining = c.value(.pausedRemaining, or: nil)
        focusMinutes = c.value(.focusMinutes, or: 25)
        shortMinutes = c.value(.shortMinutes, or: 5)
        longMinutes = c.value(.longMinutes, or: 15)
        setLength = c.value(.setLength, or: 4)
        doneInSet = c.value(.doneInSet, or: 0)
        cycles = c.value(.cycles, or: [:])
    }

    var isRunning: Bool { endsAt != nil }

    func length(of phase: PomodoroPhase) -> TimeInterval {
        switch phase {
        case .focus: TimeInterval(max(1, focusMinutes) * 60)
        case .shortBreak: TimeInterval(max(1, shortMinutes) * 60)
        case .longBreak: TimeInterval(max(1, longMinutes) * 60)
        }
    }

    func remaining(now: Date) -> TimeInterval {
        if let endsAt { return max(0, endsAt.timeIntervalSince(now)) }
        return pausedRemaining ?? length(of: phase)
    }

    func fractionLeft(now: Date) -> Double {
        min(1, max(0, remaining(now: now) / length(of: phase)))
    }

    func cyclesToday(now: Date, calendar: Calendar = .current) -> Int {
        cycles[DayKey.string(for: now, calendar: calendar)] ?? 0
    }

    mutating func start(now: Date) {
        guard endsAt == nil else { return }
        endsAt = now.addingTimeInterval(pausedRemaining ?? length(of: phase))
        pausedRemaining = nil
    }

    mutating func pause(now: Date) {
        guard endsAt != nil else { return }
        pausedRemaining = remaining(now: now)
        endsAt = nil
    }

    /// Back to a fresh focus block (today's cycle count stays).
    mutating func reset() {
        phase = .focus
        endsAt = nil
        pausedRemaining = nil
        doneInSet = 0
    }

    /// Skips to the next phase without counting the current one.
    mutating func skip(now: Date) {
        let wasRunning = isRunning
        phase = nextPhase(afterFinishing: phase, doneInSet: doneInSet)
        endsAt = nil
        pausedRemaining = nil
        if wasRunning && phase != .focus { start(now: now) }
    }

    /// The phase ended: count a finished focus block, then breaks start on their
    /// own while the next focus block waits for you.
    /// Returns the phase that just finished.
    @discardableResult
    mutating func complete(now: Date, calendar: Calendar = .current) -> PomodoroPhase {
        let finished = phase
        if finished == .focus {
            doneInSet += 1
            let key = DayKey.string(for: now, calendar: calendar)
            cycles[key, default: 0] += 1
            // Keep the log small: two weeks is plenty for the tile.
            if cycles.count > 14 {
                for old in cycles.keys.sorted().dropLast(14) { cycles[old] = nil }
            }
        }
        phase = nextPhase(afterFinishing: finished, doneInSet: doneInSet)
        if finished == .longBreak { doneInSet = 0 }
        endsAt = nil
        pausedRemaining = nil
        if phase != .focus { start(now: now) }
        return finished
    }

    func nextPhase(afterFinishing finished: PomodoroPhase, doneInSet: Int) -> PomodoroPhase {
        switch finished {
        case .focus: doneInSet > 0 && doneInSet % max(1, setLength) == 0 ? .longBreak : .shortBreak
        case .shortBreak, .longBreak: .focus
        }
    }
}

// MARK: - Countdown & time progress

nonisolated struct CountdownEvent: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var title: String
    var date: Date

    init(title: String, date: Date) {
        self.title = title
        self.date = date
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, or: UUID())
        title = c.value(.title, or: "Big day")
        date = c.value(.date, or: Date())
    }
}

nonisolated enum CountdownRules {
    /// Whole calendar days from today to the event's day (negative = past).
    static func daysUntil(_ date: Date, now: Date, calendar: Calendar = .current) -> Int {
        let from = calendar.startOfDay(for: now)
        let to = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: from, to: to).day ?? 0
    }

    static func label(days: Int) -> String {
        switch days {
        case 0: "Today!"
        case 1: "Tomorrow"
        case let d where d < 0: "\(-d) day\(d == -1 ? "" : "s") ago"
        default: "\(days) days"
        }
    }

    /// The next upcoming event (today counts), else the most recent past one.
    static func next(_ events: [CountdownEvent], now: Date, calendar: Calendar = .current) -> CountdownEvent? {
        let upcoming = events.filter { daysUntil($0.date, now: now, calendar: calendar) >= 0 }
        if let soonest = upcoming.min(by: { $0.date < $1.date }) { return soonest }
        return events.max(by: { $0.date < $1.date })
    }
}

nonisolated struct TimeProgress: Equatable, Sendable {
    var day: Double
    var week: Double
    var month: Double
    var year: Double

    static func at(_ now: Date, calendar: Calendar = .current) -> TimeProgress {
        func fraction(_ unit: Calendar.Component) -> Double {
            guard let interval = calendar.dateInterval(of: unit, for: now), interval.duration > 0 else { return 0 }
            return min(1, max(0, now.timeIntervalSince(interval.start) / interval.duration))
        }
        return TimeProgress(day: fraction(.day), week: fraction(.weekOfYear),
                            month: fraction(.month), year: fraction(.year))
    }
}

// MARK: - Fresh Water

nonisolated enum WaterRules {
    static let defaultGoal = 8

    static func today(_ log: [String: Int], now: Date, calendar: Calendar = .current) -> Int {
        log[DayKey.string(for: now, calendar: calendar)] ?? 0
    }

    /// Glasses over the last 7 days, today included.
    static func week(_ log: [String: Int], now: Date, calendar: Calendar = .current) -> [Int] {
        (0..<7).reversed().map { back in
            let day = calendar.date(byAdding: .day, value: -back, to: now) ?? now
            return log[DayKey.string(for: day, calendar: calendar)] ?? 0
        }
    }

    /// Drops days older than `keepDays` so the log stays small.
    static func pruned(_ log: [String: Int], now: Date, keepDays: Int = 35, calendar: Calendar = .current) -> [String: Int] {
        guard let cutoff = calendar.date(byAdding: .day, value: -keepDays, to: now) else { return log }
        let cutoffKey = DayKey.string(for: cutoff, calendar: calendar)
        return log.filter { $0.key >= cutoffKey }
    }
}

// MARK: - Converter

nonisolated enum ConverterKind: String, Codable, Sendable, CaseIterable {
    case length, weight, temperature, data

    var title: String {
        switch self {
        case .length: "LENGTH"
        case .weight: "WEIGHT"
        case .temperature: "TEMP"
        case .data: "DATA"
        }
    }

    var units: [ConverterUnit] { ConverterUnit.allCases.filter { $0.kind == self } }
}

nonisolated enum ConverterUnit: String, Codable, Sendable, CaseIterable {
    case millimeter, centimeter, meter, kilometer, inch, foot, yard, mile
    case gram, kilogram, ounce, pound
    case celsius, fahrenheit, kelvin
    case byte, kilobyte, megabyte, gigabyte, terabyte

    var kind: ConverterKind {
        switch self {
        case .millimeter, .centimeter, .meter, .kilometer, .inch, .foot, .yard, .mile: .length
        case .gram, .kilogram, .ounce, .pound: .weight
        case .celsius, .fahrenheit, .kelvin: .temperature
        case .byte, .kilobyte, .megabyte, .gigabyte, .terabyte: .data
        }
    }

    var symbol: String {
        switch self {
        case .millimeter: "mm"
        case .centimeter: "cm"
        case .meter: "m"
        case .kilometer: "km"
        case .inch: "in"
        case .foot: "ft"
        case .yard: "yd"
        case .mile: "mi"
        case .gram: "g"
        case .kilogram: "kg"
        case .ounce: "oz"
        case .pound: "lb"
        case .celsius: "°C"
        case .fahrenheit: "°F"
        case .kelvin: "K"
        case .byte: "B"
        case .kilobyte: "KB"
        case .megabyte: "MB"
        case .gigabyte: "GB"
        case .terabyte: "TB"
        }
    }

    /// Linear units: how many base units (m, kg, B) one of these is.
    fileprivate var factor: Double? {
        switch self {
        case .millimeter: 0.001
        case .centimeter: 0.01
        case .meter: 1
        case .kilometer: 1000
        case .inch: 0.0254
        case .foot: 0.3048
        case .yard: 0.9144
        case .mile: 1609.344
        case .gram: 0.001
        case .kilogram: 1
        case .ounce: 0.028349523125
        case .pound: 0.45359237
        // Decimal units, like Finder.
        case .byte: 1
        case .kilobyte: 1e3
        case .megabyte: 1e6
        case .gigabyte: 1e9
        case .terabyte: 1e12
        case .celsius, .fahrenheit, .kelvin: nil
        }
    }
}

nonisolated enum UnitConversion {
    /// Converts within one kind; nil when the units don't match.
    static func convert(_ value: Double, from: ConverterUnit, to: ConverterUnit) -> Double? {
        guard from.kind == to.kind else { return nil }
        if let a = from.factor, let b = to.factor { return value * a / b }
        let celsius: Double
        switch from {
        case .celsius: celsius = value
        case .fahrenheit: celsius = (value - 32) * 5 / 9
        case .kelvin: celsius = value - 273.15
        default: return nil
        }
        switch to {
        case .celsius: return celsius
        case .fahrenheit: return celsius * 9 / 5 + 32
        case .kelvin: return celsius + 273.15
        default: return nil
        }
    }

    /// Up to 4 significant decimals, no trailing zeros ("1.5", "0.0254", "12").
    static func format(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        if abs(value) >= 1e9 || (abs(value) < 1e-4 && value != 0) {
            return String(format: "%.3g", value)
        }
        let decimals = abs(value) >= 100 ? 2 : 4
        var text = String(format: "%.\(decimals)f", value)
        if text.contains(".") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        return text == "-0" ? "0" : text
    }
}

// MARK: - System meters

nonisolated enum CPUMath {
    /// Busy share between two cumulative tick samples (user, system, idle, nice).
    static func usage(previous: [UInt64], current: [UInt64]) -> Double {
        guard previous.count == 4, current.count == 4 else { return 0 }
        let delta = zip(current, previous).map { $0 >= $1 ? $0 - $1 : 0 }
        let total = delta.reduce(0, +)
        guard total > 0 else { return 0 }
        let idle = delta[2]
        return min(1, max(0, Double(total - idle) / Double(total)))
    }
}

nonisolated enum NetMath {
    /// Bytes/second between two readings of a 32-bit interface counter (wraps at 4 GB).
    static func rate(previous: UInt64, current: UInt64, seconds: TimeInterval, wrap: UInt64 = 1 << 32) -> Double {
        guard seconds > 0 else { return 0 }
        let delta: UInt64
        if current >= previous {
            delta = current - previous
        } else if previous < wrap {
            delta = wrap - previous + current
        } else {
            delta = 0
        }
        return Double(delta) / seconds
    }

    /// "1.2 MB/s", "340 KB/s", "0 B/s".
    static func speed(_ bytesPerSecond: Double) -> String {
        size(bytesPerSecond) + "/s"
    }

    /// RAM sizes use binary units, like Activity Monitor ("16 GB" for 16 GiB).
    static func memory(_ bytes: Double) -> String {
        let gib = max(0, bytes) / 1_073_741_824
        return gib >= 10 ? "\(Int(gib.rounded())) GB" : String(format: "%.1f GB", gib)
    }

    static func size(_ bytes: Double) -> String {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = max(0, bytes)
        var unit = 0
        while value >= 1000, unit < units.count - 1 {
            value /= 1000
            unit += 1
        }
        if unit == 0 { return "\(Int(value)) B" }
        return value < 10 ? String(format: "%.1f %@", value, units[unit]) : "\(Int(value.rounded())) \(units[unit])"
    }
}

/// The partner on the Pokéwalker follows the Mac's load.
nonisolated enum WalkerPace: String, Sendable {
    case sitting, walking, running

    static func from(cpu: Double) -> WalkerPace {
        switch cpu {
        case ..<0.2: .sitting
        case ..<0.55: .walking
        default: .running
        }
    }

    var line: String {
        switch self {
        case .sitting: "is sitting quietly. The Mac is calm."
        case .walking: "is walking along. The Mac is working."
        case .running: "is running! The Mac is really busy."
        }
    }
}

/// How hot the Mac runs, as a battle status condition.
nonisolated enum HeatStatus: String, Sendable {
    case fine, warm, hot, burned

    /// `ProcessInfo.ThermalState.rawValue` (0 nominal … 3 critical).
    static func from(thermalState raw: Int) -> HeatStatus {
        switch raw {
        case ..<1: .fine
        case 1: .warm
        case 2: .hot
        default: .burned
        }
    }

    var tag: String {
        switch self {
        case .fine: "OK"
        case .warm: "WARM"
        case .hot: "HOT"
        case .burned: "BRN"
        }
    }

    var line: String {
        switch self {
        case .fine: "Running cool."
        case .warm: "Getting warm."
        case .hot: "Running hot! The Mac is slowing down to cool off."
        case .burned: "It's burned! The Mac is throttling hard."
        }
    }
}

nonisolated enum MacHPRules {
    /// "2h 05m", "45m"; nil when unknown (still calculating / plugged in).
    static func timeLabel(minutes: Int?) -> String? {
        guard let minutes, minutes > 0, minutes < 60 * 48 else { return nil }
        let h = minutes / 60, m = minutes % 60
        return h > 0 ? String(format: "%dh %02dm", h, m) : "\(m)m"
    }

    /// The games' HP words for a charge level.
    static func line(percent: Int, charging: Bool) -> String {
        if charging { return percent >= 100 ? "Fully healed!" : "Healing at the Pokémon Center…" }
        switch percent {
        case ..<10: return "HP is critical! Plug in soon."
        case ..<21: return "HP is low."
        case ..<51: return "Holding on."
        default: return "Plenty of HP."
        }
    }
}

// MARK: - Claude usage (local logs)

/// One assistant turn's token use, read from Claude Code's local logs.
nonisolated struct ClaudeUsageEntry: Sendable, Equatable {
    var date: Date
    var tokens: Int
    /// "message id:request id" for de-duplication across log files.
    var key: String
    /// Model family as a move name ("OPUS", "SONNET"…).
    var model = "CLAUDE"
    /// The project (folder) Claude Code was working in.
    var project = ""
}

/// A slice of usage (a model or a project) and its tokens.
nonisolated struct ClaudeShare: Sendable, Equatable {
    var name: String
    var tokens: Int
}

/// Your Claude plan, read from Claude Code's own account info (the rate-limit
/// tier only). Decides whether the 5-hour session line is shown.
nonisolated enum ClaudePlan: String, Codable, Sendable {
    case pro, max5x, max20x, team, enterprise, api, unknown

    /// From Claude Code's `organizationRateLimitTier` / `userRateLimitTier`
    /// (e.g. "default_claude_max_20x") and `billingType`.
    static func from(tier: String?, billing: String? = nil) -> ClaudePlan {
        let t = (tier ?? "").lowercased()
        if t.contains("max_20x") || t.contains("ultra") { return .max20x }
        if t.contains("max_5x") || t.contains("claude_max") { return .max5x }
        if t.contains("pro") { return .pro }
        if t.contains("team") { return .team }
        if t.contains("enterprise") { return .enterprise }
        if (billing ?? "").lowercased().contains("api") || t.contains("api") { return .api }
        return .unknown
    }

    var title: String {
        switch self {
        case .pro: "PRO"
        case .max5x: "MAX"
        case .max20x: "ULTRA"
        case .team: "TEAM"
        case .enterprise: "ENTERPRISE"
        case .api: "API"
        case .unknown: "CLAUDE"
        }
    }

    /// Plans with a 5-hour session limit (Ultra / Max 20x only has weekly limits).
    var hasSessionLimit: Bool { self != .max20x }
}

/// Whether to show the 5-hour session line: by plan, or always / never.
nonisolated enum ClaudeSessionLine: String, Codable, Sendable, CaseIterable {
    case auto, show, hide

    var title: String { rawValue.uppercased() }

    func shows(for plan: ClaudePlan) -> Bool {
        switch self {
        case .auto: plan.hasSessionLimit
        case .show: true
        case .hide: false
        }
    }
}

/// When Claude's weekly limit resets (your account's day and hour, from
/// Settings → Usage). `weekday` 1 = Sunday … 7 = Saturday.
nonisolated struct ClaudeWeeklyReset: Codable, Sendable, Equatable {
    var weekday: Int
    var hour: Int
}

/// The weekly PP: usage since the last weekly reset (or the last 7 days).
nonisolated struct ClaudeWeek: Sendable, Equatable {
    var used = 0
    var start: Date = .distantPast
    /// The next reset (nil = a rolling 7 days: no fixed reset known).
    var resetsAt: Date?
    /// The biggest of the earlier weeks — "full PP" unless you set a budget.
    var best = 0
    var budget: Int?
    var perHour: Double = 0
    /// When the weekly PP runs out at this pace (only if before the reset).
    var runsOutAt: Date?
    var byModel: [ClaudeShare] = []
    var byProject: [ClaudeShare] = []
    var messages = 0

    var fullPP: Int { budget ?? best }

    var ppLeft: Double {
        guard fullPP > 0 else { return used > 0 ? 0 : 1 }
        return min(1, max(0, 1 - Double(used) / Double(fullPP)))
    }
}

nonisolated struct ClaudeUsageSummary: Sendable, Equatable {
    /// Tokens used in the current 5-hour window (0 when none is open).
    var used: Int
    /// When the current window ends (nil = no active window).
    var resetsAt: Date?
    /// The biggest earlier window — what "full PP" means unless you set a budget.
    var bestWindow: Int
    var windowCount: Int
    /// Your own "full PP" in tokens (nil = automatic: the biggest window).
    var budget: Int?
    /// The current window by model and by project, biggest first.
    var byModel: [ClaudeShare] = []
    var byProject: [ClaudeShare] = []
    /// Replies in the current window.
    var messages = 0
    var today = 0
    /// The last 7 days, oldest first (today last).
    var daily: [Int] = []
    /// The biggest earlier 7-day block (nil when there's no history yet).
    var bestWeek: Int?
    /// Tokens per minute in the current window.
    var perMinute: Double = 0
    /// When PP runs out at this pace (only if before the window resets).
    var runsOutAt: Date?
    /// The weekly PP (the limit that matters most now).
    var weekly = ClaudeWeek()
    /// The plan Claude Code reports (decides the 5-hour line).
    var plan = ClaudePlan.unknown

    var fullPP: Int { budget ?? bestWindow }
    var week: Int { daily.reduce(0, +) }

    /// PP left: 1 = full, 0 = spent.
    var ppLeft: Double {
        guard fullPP > 0 else { return used > 0 ? 0 : 1 }
        return min(1, max(0, 1 - Double(used) / Double(fullPP)))
    }

    init(used: Int, resetsAt: Date?, bestWindow: Int, windowCount: Int, budget: Int? = nil) {
        self.used = used
        self.resetsAt = resetsAt
        self.bestWindow = bestWindow
        self.windowCount = windowCount
        self.budget = budget
    }
}

nonisolated enum ClaudeUsageRules {
    static let windowLength: TimeInterval = 5 * 3600
    static let weekdayNames = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
    /// "Full PP" choices (tokens per 5 hours); nil = automatic.
    static let budgets: [Int?] = [nil, 1_000_000, 2_000_000, 5_000_000, 10_000_000, 20_000_000, 50_000_000, 100_000_000]
    /// Weekly "full PP" choices (tokens per week); nil = automatic (your biggest week).
    static let weeklyBudgets: [Int?] = [nil, 10_000_000, 25_000_000, 50_000_000, 100_000_000, 250_000_000,
                                        500_000_000, 1_000_000_000, 2_000_000_000, 5_000_000_000]

    /// The current week: since the last reset (with the next one), or the last 7 days.
    static func weekBounds(now: Date, reset: ClaudeWeeklyReset?, calendar: Calendar = .current) -> (start: Date, end: Date?) {
        let week: TimeInterval = 7 * 86_400
        guard let reset, (1...7).contains(reset.weekday), (0...23).contains(reset.hour) else {
            return (now.addingTimeInterval(-week), nil)
        }
        var match = DateComponents()
        match.weekday = reset.weekday
        match.hour = reset.hour
        match.minute = 0
        match.second = 0
        guard let next = calendar.nextDate(after: now, matching: match, matchingPolicy: .nextTime, direction: .forward) else {
            return (now.addingTimeInterval(-week), nil)
        }
        return (next.addingTimeInterval(-week), next)
    }

    /// The weekly PP from deduplicated, date-sorted entries.
    static func weekly(_ sorted: [ClaudeUsageEntry], now: Date, reset: ClaudeWeeklyReset?, budget: Int?,
                       calendar: Calendar = .current) -> ClaudeWeek {
        let bounds = weekBounds(now: now, reset: reset, calendar: calendar)
        let week: TimeInterval = 7 * 86_400
        var result = ClaudeWeek(start: bounds.start, resetsAt: bounds.end, budget: budget)
        let current = sorted.filter { $0.date >= bounds.start && $0.date <= now }
        result.used = current.reduce(0) { $0 + $1.tokens }
        result.messages = current.count
        result.byModel = shares(current.map { ($0.model, $0.tokens) })
        result.byProject = shares(current.map { ($0.project.isEmpty ? "OTHER" : $0.project, $0.tokens) })
        result.best = (1...3).map { k -> Int in
            let from = bounds.start.addingTimeInterval(-week * Double(k))
            let to = from.addingTimeInterval(week)
            return sorted.lazy.filter { $0.date >= from && $0.date < to }.reduce(0) { $0 + $1.tokens }
        }.max() ?? 0
        if result.best == 0 { result.best = result.used }
        let hours = max(1, now.timeIntervalSince(bounds.start) / 3600)
        result.perHour = Double(result.used) / hours
        if let end = bounds.end, result.perHour > 0 {
            if result.fullPP > 0, result.used >= result.fullPP {
                result.runsOutAt = now
            } else if result.fullPP > result.used {
                let out = now.addingTimeInterval(Double(result.fullPP - result.used) / result.perHour * 3600)
                if out < end { result.runsOutAt = out }
            }
        }
        return result
    }

    /// Parses one JSONL log line ("type":"assistant" with message.usage).
    static func entry(fromLine line: Substring) -> ClaudeUsageEntry? {
        guard line.contains("\"usage\""),
              let data = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let message = obj["message"] as? [String: Any],
              let usage = message["usage"] as? [String: Any],
              let stamp = obj["timestamp"] as? String,
              let date = parseDate(stamp)
        else { return nil }
        func n(_ key: String) -> Int { (usage[key] as? NSNumber)?.intValue ?? 0 }
        let tokens = n("input_tokens") + n("output_tokens")
            + n("cache_creation_input_tokens") + n("cache_read_input_tokens")
        guard tokens > 0 else { return nil }
        let model = message["model"] as? String ?? ""
        guard model != "<synthetic>" else { return nil }
        let id = (message["id"] as? String) ?? ""
        let request = (obj["requestId"] as? String) ?? ""
        let key = id.isEmpty && request.isEmpty ? "\(stamp):\(tokens)" : "\(id):\(request)"
        return ClaudeUsageEntry(date: date, tokens: tokens, key: key, model: moveName(model: model),
                                project: projectName(cwd: obj["cwd"] as? String ?? ""))
    }

    static func parseDate(_ text: String) -> Date? {
        let fraction = ISO8601DateFormatter()
        fraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = fraction.date(from: text) { return d }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: text)
    }

    /// "claude-opus-5-5" → "OPUS" (the model as a move).
    static func moveName(model: String) -> String {
        let lower = model.lowercased()
        for family in ["opus", "sonnet", "haiku", "fable"] where lower.contains(family) { return family.uppercased() }
        return model.isEmpty ? "CLAUDE" : String(model.uppercased().prefix(10))
    }

    /// The move's type, for its chip.
    static func moveType(_ move: String) -> String {
        switch move {
        case "OPUS": "psychic"
        case "SONNET": "fairy"
        case "HAIKU": "flying"
        case "FABLE": "dragon"
        default: "normal"
        }
    }

    /// The project from Claude Code's working folder (worktrees count as their repo).
    static func projectName(cwd: String) -> String {
        guard !cwd.isEmpty else { return "" }
        var path = cwd
        if let range = path.range(of: "/.claude/worktrees/") { path = String(path[..<range.lowerBound]) }
        return (path as NSString).lastPathComponent
    }

    /// Groups entries into 5-hour windows (a window opens at the hour of its first
    /// message and lasts 5 hours, like Claude's usage limits), then reports the
    /// open one with its moves, projects, pace, and the last days.
    static func summarize(_ entries: [ClaudeUsageEntry], now: Date, calendar: Calendar = .current,
                          budget: Int? = nil, weeklyReset: ClaudeWeeklyReset? = nil,
                          weeklyBudget: Int? = nil) -> ClaudeUsageSummary {
        var seen = Set<String>()
        let sorted = entries.sorted { $0.date < $1.date }.filter { seen.insert($0.key).inserted }
        var windows: [(start: Date, tokens: Int, from: Int)] = []
        for (index, entry) in sorted.enumerated() {
            if let last = windows.last, entry.date < last.start.addingTimeInterval(windowLength) {
                windows[windows.count - 1].tokens += entry.tokens
            } else {
                let hour = calendar.dateInterval(of: .hour, for: entry.date)?.start ?? entry.date
                windows.append((hour, entry.tokens, index))
            }
        }
        var summary = ClaudeUsageSummary(used: 0, resetsAt: nil, bestWindow: 0, windowCount: windows.count, budget: budget)
        var earlier = windows
        if let last = windows.last, now < last.start.addingTimeInterval(windowLength) {
            let current = sorted[last.from...]
            summary.used = last.tokens
            summary.resetsAt = last.start.addingTimeInterval(windowLength)
            summary.messages = current.count
            summary.byModel = shares(current.map { ($0.model, $0.tokens) })
            summary.byProject = shares(current.map { ($0.project.isEmpty ? "OTHER" : $0.project, $0.tokens) })
            if let first = current.first {
                let minutes = max(1, now.timeIntervalSince(first.date) / 60)
                summary.perMinute = Double(last.tokens) / minutes
            }
            earlier.removeLast()
        }
        summary.bestWindow = max(earlier.map(\.tokens).max() ?? 0, summary.used)

        // Days and weeks.
        let today = calendar.startOfDay(for: now)
        func dayIndex(_ date: Date) -> Int? {
            calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: today).day
        }
        var days = Array(repeating: 0, count: 28)
        for entry in sorted {
            guard let back = dayIndex(entry.date), back >= 0, back < 28 else { continue }
            days[back] += entry.tokens
        }
        summary.today = days[0]
        summary.daily = Array(days[0..<7].reversed())
        let olderWeeks = stride(from: 7, to: 28, by: 7).map { days[$0..<($0 + 7)].reduce(0, +) }.filter { $0 > 0 }
        summary.bestWeek = olderWeeks.max()

        // Pace: when the PP runs out if you keep going like this.
        if let reset = summary.resetsAt, summary.perMinute > 0, summary.fullPP > summary.used {
            let out = now.addingTimeInterval(Double(summary.fullPP - summary.used) / summary.perMinute * 60)
            if out < reset { summary.runsOutAt = out }
        } else if summary.resetsAt != nil, summary.fullPP > 0, summary.used >= summary.fullPP {
            summary.runsOutAt = now
        }
        summary.weekly = weekly(sorted, now: now, reset: weeklyReset, budget: weeklyBudget, calendar: calendar)
        return summary
    }

    private static func shares(_ items: [(String, Int)]) -> [ClaudeShare] {
        var totals: [String: Int] = [:]
        for (name, tokens) in items { totals[name, default: 0] += tokens }
        return totals.map { ClaudeShare(name: $0.key, tokens: $0.value) }
            .sorted { $0.tokens != $1.tokens ? $0.tokens > $1.tokens : $0.name < $1.name }
    }

    /// How the partner feels about the PP left.
    static func mood(ppLeft: Double) -> String {
        switch ppLeft {
        case 0.5...: "FULL OF ENERGY"
        case 0.2...: "GETTING TIRED"
        case 0.0001...: "LOW ON PP"
        default: "STRUGGLE!"
        }
    }

    /// "1.2M", "830K", "950".
    static func compact(_ tokens: Int) -> String {
        let v = Double(tokens)
        if v >= 1e9 { return String(format: "%.1fB", v / 1e9) }
        if v >= 1e6 { return String(format: "%.1fM", v / 1e6) }
        if v >= 1e3 { return "\(Int((v / 1e3).rounded()))K" }
        return "\(tokens)"
    }
}

// MARK: - Clipboard (Copycat)

nonisolated enum ClipKind: String, Codable, Sendable {
    case text, image, file
}

nonisolated struct ClipItem: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var kind: ClipKind
    /// Text, or the file path(s) joined by newlines, or "" for images.
    var text: String
    /// PNG bytes for images (kept in memory only; never written to extras).
    var image: Data?
    var copiedAt: Date
    var pinned = false

    init(kind: ClipKind, text: String, image: Data? = nil, copiedAt: Date, pinned: Bool = false) {
        self.kind = kind
        self.text = text
        self.image = image
        self.copiedAt = copiedAt
        self.pinned = pinned
    }

    enum CodingKeys: String, CodingKey { case id, kind, text, copiedAt, pinned }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, or: UUID())
        kind = c.value(.kind, or: .text)
        text = c.value(.text, or: "")
        copiedAt = c.value(.copiedAt, or: Date())
        pinned = c.value(.pinned, or: false)
    }

    /// Same content (ignores when it was copied and pins).
    func sameContent(as other: ClipItem) -> Bool {
        kind == other.kind && text == other.text && image == other.image
    }

    var preview: String {
        switch kind {
        case .text: text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        case .image: "Image"
        case .file:
            text.split(separator: "\n").map { ($0 as NSString).lastPathComponent }.joined(separator: ", ")
        }
    }
}

nonisolated enum ClipHistory {
    static let limit = 40

    /// Adds a fresh copy to the top: a repeat moves up (keeping its pin) instead of
    /// duplicating; unpinned items beyond `limit` fall off the end.
    static func inserting(_ item: ClipItem, into items: [ClipItem], limit: Int = ClipHistory.limit) -> [ClipItem] {
        var list = items
        var new = item
        if let i = list.firstIndex(where: { $0.sameContent(as: item) }) {
            new.pinned = list[i].pinned
            new.id = list[i].id
            list.remove(at: i)
        }
        list.insert(new, at: 0)
        var unpinned = 0
        return list.filter { entry in
            if entry.pinned { return true }
            unpinned += 1
            return unpinned <= limit
        }
    }

    /// Pinned first (in their order), then the rest by recency.
    static func ordered(_ items: [ClipItem]) -> [ClipItem] {
        items.filter(\.pinned) + items.filter { !$0.pinned }
    }
}

// MARK: - Emotes (emoji)

/// The emotes: drawn as game emotion balloons in the UI; a click copies the
/// matching emoji (written as escapes — no emoji characters in the UI).
nonisolated enum Emote: String, CaseIterable, Codable, Sendable {
    case heart, joy, laugh, note, exclaim, question, sweat, anger, sleepy, sparkle,
         fire, thumbsUp, clap, wave, party, eyes, check, cross, star, coffee

    var emoji: String {
        switch self {
        case .heart: "\u{2764}\u{FE0F}"
        case .joy: "\u{1F60A}"
        case .laugh: "\u{1F602}"
        case .note: "\u{1F3B5}"
        case .exclaim: "\u{2757}"
        case .question: "\u{2753}"
        case .sweat: "\u{1F605}"
        case .anger: "\u{1F4A2}"
        case .sleepy: "\u{1F4A4}"
        case .sparkle: "\u{2728}"
        case .fire: "\u{1F525}"
        case .thumbsUp: "\u{1F44D}"
        case .clap: "\u{1F44F}"
        case .wave: "\u{1F44B}"
        case .party: "\u{1F389}"
        case .eyes: "\u{1F440}"
        case .check: "\u{2705}"
        case .cross: "\u{274C}"
        case .star: "\u{2B50}"
        case .coffee: "\u{2615}"
        }
    }

    /// Hands take a skin tone.
    var takesSkinTone: Bool { self == .thumbsUp || self == .clap || self == .wave }

    var name: String {
        switch self {
        case .thumbsUp: "THUMBS UP"
        default: rawValue.uppercased()
        }
    }

    /// The emoji with a skin tone (0 = default yellow, 1…5 = light → dark).
    func emoji(skinTone: Int) -> String {
        guard takesSkinTone, (1...5).contains(skinTone),
              let modifier = Unicode.Scalar(0x1F3FA + UInt32(skinTone)) else { return emoji }
        return emoji + String(Character(modifier))
    }

    /// Most used first; never-used emotes keep the catalog order.
    static func ranked(uses: [String: Int]) -> [Emote] {
        allCases.enumerated().sorted { a, b in
            let ua = uses[a.element.rawValue] ?? 0, ub = uses[b.element.rawValue] ?? 0
            return ua != ub ? ua > ub : a.offset < b.offset
        }.map(\.element)
    }
}

// MARK: - Files & screenshots

nonisolated struct PoketchFile: Sendable, Equatable, Identifiable {
    var url: URL
    var modified: Date
    var size: Int64
    var id: String { url.path }
    var name: String { url.lastPathComponent }
}

nonisolated enum FileRules {
    /// Screenshot names across macOS languages ("Screenshot 2026-…", "Captura de Tela …").
    static let screenshotPrefixes = ["screenshot", "screen shot", "captura de tela", "captura de pantalla",
                                     "captura de ecrã", "bildschirmfoto", "capture d’écran", "capture d'écran",
                                     "istantanea", "schermafbeelding", "スクリーンショット"]

    static func isScreenshot(_ name: String) -> Bool {
        let lower = name.lowercased()
        let ext = (lower as NSString).pathExtension
        guard ["png", "jpg", "jpeg", "heic", "tiff", "mov"].contains(ext) else { return false }
        return screenshotPrefixes.contains { lower.hasPrefix($0) }
    }

    /// Hidden files, partial downloads and package internals don't count as items.
    static func isListable(_ name: String) -> Bool {
        !name.hasPrefix(".") && !name.hasSuffix(".download") && !name.hasSuffix(".crdownload")
            && !name.hasSuffix(".part")
    }

    /// Files that arrived since you last looked.
    static func newCount(_ files: [PoketchFile], seenAt: Date?) -> Int {
        guard let seenAt else { return files.count }
        return files.filter { $0.modified > seenAt }.count
    }

    /// Newest first, capped.
    static func recent(_ files: [PoketchFile], limit: Int) -> [PoketchFile] {
        Array(files.sorted { $0.modified > $1.modified }.prefix(limit))
    }
}

// MARK: - Weather

nonisolated enum PokeWeather: String, Codable, Sendable {
    case harshSun, clear, cloudy, fog, rain, thunder, snow, sandstorm

    /// Open-Meteo WMO weather codes → battle weather. Strong wind = sandstorm.
    static func from(code: Int, isDay: Bool = true, windKmh: Double = 0) -> PokeWeather {
        if windKmh >= 45, code < 50 { return .sandstorm }
        switch code {
        case 0, 1: return isDay ? .harshSun : .clear
        case 2, 3: return .cloudy
        case 45, 48: return .fog
        case 51...67, 80...82: return .rain
        case 71...77, 85, 86: return .snow
        case 95...99: return .thunder
        default: return .cloudy
        }
    }

    var title: String {
        switch self {
        case .harshSun: "Harsh sunlight"
        case .clear: "Clear night"
        case .cloudy: "Cloudy"
        case .fog: "Fog"
        case .rain: "Rain"
        case .thunder: "Thunderstorm"
        case .snow: "Snow"
        case .sandstorm: "Strong winds"
        }
    }

    /// What the weather does in battle, like the games' messages.
    var battleLine: String {
        switch self {
        case .harshSun: "The sunlight is harsh! Fire moves are powered up."
        case .clear: "The night is calm and clear."
        case .cloudy: "Clouds cover the sky."
        case .fog: "The fog is deep…"
        case .rain: "It's raining! Water moves are powered up."
        case .thunder: "A thunderstorm rages! Electric types feel charged."
        case .snow: "It's snowing! Ice types get tougher."
        case .sandstorm: "Strong winds blow! Flying types ride the gusts."
        }
    }

    /// The type this weather favors (for a partner matchup line).
    var favoredType: String? {
        switch self {
        case .harshSun: "fire"
        case .rain: "water"
        case .thunder: "electric"
        case .snow: "ice"
        case .sandstorm: "flying"
        case .fog: "ghost"
        default: nil
        }
    }

    var symbol: String {
        switch self {
        case .harshSun: "sun.max.fill"
        case .clear: "moon.stars.fill"
        case .cloudy: "cloud.fill"
        case .fog: "cloud.fog.fill"
        case .rain: "cloud.rain.fill"
        case .thunder: "cloud.bolt.rain.fill"
        case .snow: "cloud.snow.fill"
        case .sandstorm: "wind"
        }
    }
}

nonisolated struct WeatherDay: Codable, Sendable, Equatable {
    var date: Date
    var code: Int
    var high: Double
    var low: Double
}

nonisolated struct WeatherReport: Codable, Sendable, Equatable {
    var city: String
    var temperature: Double
    var feelsLike: Double
    var code: Int
    var isDay: Bool
    var windKmh: Double
    var days: [WeatherDay]
    var fetchedAt: Date

    var weather: PokeWeather { PokeWeather.from(code: code, isDay: isDay, windKmh: windKmh) }

    init(city: String, temperature: Double, feelsLike: Double, code: Int, isDay: Bool,
         windKmh: Double, days: [WeatherDay], fetchedAt: Date) {
        self.city = city
        self.temperature = temperature
        self.feelsLike = feelsLike
        self.code = code
        self.isDay = isDay
        self.windKmh = windKmh
        self.days = days
        self.fetchedAt = fetchedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        city = c.value(.city, or: "")
        temperature = c.value(.temperature, or: 0)
        feelsLike = c.value(.feelsLike, or: 0)
        code = c.value(.code, or: 0)
        isDay = c.value(.isDay, or: true)
        windKmh = c.value(.windKmh, or: 0)
        days = c.value(.days, or: [])
        fetchedAt = c.value(.fetchedAt, or: .distantPast)
    }

    /// Decodes Open-Meteo's forecast JSON (current + daily).
    static func parse(openMeteo data: Data, city: String, now: Date) -> WeatherReport? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let current = obj["current"] as? [String: Any] else { return nil }
        func d(_ any: Any?) -> Double? { (any as? NSNumber)?.doubleValue }
        guard let temp = d(current["temperature_2m"]) else { return nil }
        var days: [WeatherDay] = []
        if let daily = obj["daily"] as? [String: Any],
           let times = daily["time"] as? [String],
           let codes = daily["weather_code"] as? [NSNumber],
           let highs = daily["temperature_2m_max"] as? [NSNumber],
           let lows = daily["temperature_2m_min"] as? [NSNumber] {
            let parser = DateFormatter()
            parser.calendar = Calendar(identifier: .gregorian)
            parser.locale = Locale(identifier: "en_US_POSIX")
            parser.dateFormat = "yyyy-MM-dd"
            for i in 0..<min(times.count, codes.count, highs.count, lows.count) {
                guard let date = parser.date(from: times[i]) else { continue }
                days.append(WeatherDay(date: date, code: codes[i].intValue,
                                       high: highs[i].doubleValue, low: lows[i].doubleValue))
            }
        }
        return WeatherReport(city: city, temperature: temp,
                             feelsLike: d(current["apparent_temperature"]) ?? temp,
                             code: (current["weather_code"] as? NSNumber)?.intValue ?? 0,
                             isDay: ((current["is_day"] as? NSNumber)?.intValue ?? 1) == 1,
                             windKmh: d(current["wind_speed_10m"]) ?? 0,
                             days: days, fetchedAt: now)
    }
}

/// A place found by Open-Meteo's geocoder.
nonisolated struct WeatherPlace: Codable, Sendable, Equatable {
    var name: String
    var latitude: Double
    var longitude: Double

    static func parse(geocoding data: Data) -> WeatherPlace? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let first = (obj["results"] as? [[String: Any]])?.first,
              let name = first["name"] as? String,
              let lat = (first["latitude"] as? NSNumber)?.doubleValue,
              let lon = (first["longitude"] as? NSNumber)?.doubleValue else { return nil }
        let country = (first["country_code"] as? String).map { ", \($0)" } ?? ""
        return WeatherPlace(name: name + country, latitude: lat, longitude: lon)
    }
}

// MARK: - GitHub

nonisolated enum CheckState: String, Sendable, Equatable {
    case passing, failing, pending, none

    /// The games' status tag for a PR's checks.
    var tag: String {
        switch self {
        case .passing: "OK"
        case .failing: "PSN"
        case .pending: "SLP"
        case .none: "—"
        }
    }

    /// Rolls up check-run conclusions (nil = still running) and the legacy
    /// commit status ("success", "failure", "pending", "error").
    static func rollup(checkConclusions: [String?], statusState: String?) -> CheckState {
        let failing: Set<String> = ["failure", "timed_out", "cancelled", "action_required", "startup_failure", "error"]
        var anyPending = false
        var anyRun = false
        for conclusion in checkConclusions {
            anyRun = true
            guard let conclusion else { anyPending = true; continue }
            if failing.contains(conclusion) { return .failing }
        }
        switch statusState {
        case "failure", "error": return .failing
        case "pending": if !anyRun { return .pending }
        case "success": anyRun = true
        default: break
        }
        if anyPending { return .pending }
        return anyRun ? .passing : .none
    }
}

nonisolated struct PullRequestRow: Sendable, Equatable, Identifiable {
    var id: Int
    var number: Int
    var title: String
    var repo: String
    var url: URL?
    var author: String
    var checks: CheckState = .none
}

nonisolated struct GitHubBoard: Sendable, Equatable {
    var waiting: [PullRequestRow] = []
    var mine: [PullRequestRow] = []
    var contributions: Int?
    var fetchedAt: Date = .distantPast

    /// Parses /search/issues JSON into PR rows.
    static func rows(fromSearch data: Data) -> [PullRequestRow] {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = obj["items"] as? [[String: Any]] else { return [] }
        return items.compactMap { item in
            guard let id = (item["id"] as? NSNumber)?.intValue,
                  let number = (item["number"] as? NSNumber)?.intValue,
                  let title = item["title"] as? String else { return nil }
            let repoURL = item["repository_url"] as? String ?? ""
            let repo = repoURL.range(of: "/repos/").map { String(repoURL[$0.upperBound...]) } ?? ""
            let user = (item["user"] as? [String: Any])?["login"] as? String ?? ""
            return PullRequestRow(id: id, number: number, title: title, repo: repo,
                                  url: (item["html_url"] as? String).flatMap(URL.init(string:)),
                                  author: user)
        }
    }

    /// Reads `data.viewer.contributionsCollection.contributionCalendar.totalContributions`.
    static func contributions(fromGraphQL data: Data) -> Int? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let d = obj["data"] as? [String: Any],
              let viewer = d["viewer"] as? [String: Any],
              let collection = viewer["contributionsCollection"] as? [String: Any],
              let calendar = collection["contributionCalendar"] as? [String: Any] else { return nil }
        return (calendar["totalContributions"] as? NSNumber)?.intValue
    }
}

// MARK: - Watch

nonisolated struct WorldCity: Codable, Sendable, Equatable, Hashable {
    var name: String
    var timeZone: String

    /// A short list of far-off places (Tokyo first: the home of Pokémon).
    static let catalog: [WorldCity] = [
        WorldCity(name: "Tokyo", timeZone: "Asia/Tokyo"),
        WorldCity(name: "London", timeZone: "Europe/London"),
        WorldCity(name: "Lisbon", timeZone: "Europe/Lisbon"),
        WorldCity(name: "Paris", timeZone: "Europe/Paris"),
        WorldCity(name: "New York", timeZone: "America/New_York"),
        WorldCity(name: "San Francisco", timeZone: "America/Los_Angeles"),
        WorldCity(name: "São Paulo", timeZone: "America/Sao_Paulo"),
        WorldCity(name: "Mexico City", timeZone: "America/Mexico_City"),
        WorldCity(name: "Dubai", timeZone: "Asia/Dubai"),
        WorldCity(name: "Singapore", timeZone: "Asia/Singapore"),
        WorldCity(name: "Sydney", timeZone: "Australia/Sydney"),
        WorldCity(name: "Honolulu", timeZone: "Pacific/Honolulu"),
    ]

    /// "+12h", "-3h", "+5h30" relative to `reference`.
    func offsetLabel(from reference: TimeZone, at date: Date) -> String {
        guard let zone = TimeZone(identifier: timeZone) else { return "" }
        let diff = zone.secondsFromGMT(for: date) - reference.secondsFromGMT(for: date)
        if diff == 0 { return "same time" }
        let sign = diff > 0 ? "+" : "-"
        let h = abs(diff) / 3600, m = (abs(diff) % 3600) / 60
        return m == 0 ? "\(sign)\(h)h" : "\(sign)\(h)h\(String(format: "%02d", m))"
    }
}

nonisolated enum ClockFormat {
    /// "14:05" / "2:05" in a zone.
    static func time(_ date: Date, zone: TimeZone = .current, seconds: Bool = false, twentyFour: Bool = true) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let c = cal.dateComponents([.hour, .minute, .second], from: date)
        var h = c.hour ?? 0
        if !twentyFour { h = h % 12 == 0 ? 12 : h % 12 }
        let base = twentyFour ? String(format: "%02d:%02d", h, c.minute ?? 0) : String(format: "%d:%02d", h, c.minute ?? 0)
        return seconds ? base + String(format: ":%02d", c.second ?? 0) : base
    }

    /// "12:34.5" / "1:02:03" for stopwatch and timers.
    static func duration(_ t: TimeInterval, tenths: Bool = false) -> String {
        let total = max(0, t)
        let whole = Int(total)
        let h = whole / 3600, m = (whole % 3600) / 60, s = whole % 60
        let base = h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
        guard tenths, h == 0 else { return base }
        return base + ".\(Int((total - Double(whole)) * 10))"
    }

    /// Hour/minute/second hand angles in degrees (12 o'clock = 0) for the analog face.
    static func handAngles(_ date: Date, zone: TimeZone = .current) -> (hour: Double, minute: Double, second: Double) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let c = cal.dateComponents([.hour, .minute, .second], from: date)
        let s = Double(c.second ?? 0), m = Double(c.minute ?? 0) + s / 60, h = Double((c.hour ?? 0) % 12) + m / 60
        return (h * 30, m * 6, s * 6)
    }
}

// MARK: - Bookmarks (Fly) & apps

nonisolated struct FlyDestination: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var title: String
    var url: String

    init(title: String, url: String) {
        self.title = title
        self.url = url
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, or: UUID())
        title = c.value(.title, or: "")
        url = c.value(.url, or: "")
    }

    /// Accepts "github.com", "https://…"; nil for junk.
    static func normalizedURL(_ raw: String) -> URL? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(" ") else { return nil }
        let withScheme = text.contains("://") ? text : "https://" + text
        guard let url = URL(string: withScheme), let host = url.host, host.contains(".") || host == "localhost",
              ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        return url
    }

    /// A short town name from the host ("github.com" → "Github").
    static func defaultTitle(for url: URL) -> String {
        var host = url.host ?? url.absoluteString
        if host.hasPrefix("www.") { host.removeFirst(4) }
        let first = host.split(separator: ".").first.map(String.init) ?? host
        return first.prefix(1).uppercased() + first.dropFirst()
    }
}

nonisolated struct AppPocket: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    /// .app bundle paths.
    var apps: [String] = []

    init(name: String, apps: [String] = []) {
        self.name = name
        self.apps = apps
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, or: UUID())
        name = c.value(.name, or: "Pocket")
        apps = c.value(.apps, or: [])
    }

    static func appName(_ path: String) -> String {
        ((path as NSString).lastPathComponent as NSString).deletingPathExtension
    }
}

// MARK: - Color sketch

nonisolated enum ColorHex {
    /// "#1A2B3C" from 0…1 components.
    static func string(r: Double, g: Double, b: Double) -> String {
        func byte(_ v: Double) -> Int { Int((min(1, max(0, v)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
    }

    /// Components from "#RRGGBB" / "RRGGBB".
    static func components(_ hex: String) -> (r: Double, g: Double, b: Double)? {
        var text = hex.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let v = UInt32(text, radix: 16) else { return nil }
        return (Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255)
    }

    /// Newest first, unique, capped.
    static func remembering(_ hex: String, in recent: [String], limit: Int = 12) -> [String] {
        Array(([hex] + recent.filter { $0.caseInsensitiveCompare(hex) != .orderedSame }).prefix(limit))
    }
}

// MARK: - SMC (fans)

nonisolated enum SMCDecode {
    /// Decodes an SMC value by its 4-char data type ("flt ", "fpe2", "ui8 "…).
    static func value(type: String, bytes: [UInt8]) -> Double? {
        switch type {
        case "flt ":
            guard bytes.count >= 4 else { return nil }
            let bits = UInt32(bytes[0]) | UInt32(bytes[1]) << 8 | UInt32(bytes[2]) << 16 | UInt32(bytes[3]) << 24
            let v = Double(Float(bitPattern: bits))
            return v.isFinite ? v : nil
        case "fpe2":
            guard bytes.count >= 2 else { return nil }
            return Double((UInt16(bytes[0]) << 8 | UInt16(bytes[1])) >> 2)
        case "ui8 ":
            return bytes.first.map(Double.init)
        case "ui16":
            guard bytes.count >= 2 else { return nil }
            return Double(UInt16(bytes[0]) << 8 | UInt16(bytes[1]))
        default:
            return nil
        }
    }

    static func fourCC(_ text: String) -> UInt32 {
        text.utf8.prefix(4).reduce(0) { $0 << 8 | UInt32($1) }
    }

    static func string(fourCC: UInt32) -> String {
        let bytes = [UInt8(fourCC >> 24 & 0xFF), UInt8(fourCC >> 16 & 0xFF), UInt8(fourCC >> 8 & 0xFF), UInt8(fourCC & 0xFF)]
        return String(bytes: bytes, encoding: .ascii) ?? ""
    }
}

// MARK: - PokéGear Radio

nonisolated enum RadioRules {
    /// A stable FM frequency per song (87.5–107.9), like tuning the PokéGear.
    static func frequency(for title: String) -> Double {
        // A fixed hash (Swift's hashValue changes every launch).
        let sum = title.unicodeScalars.reduce(UInt64(5381)) { ($0 &* 33) &+ UInt64($1.value) }
        return 87.5 + Double(sum % 205) / 10
    }

    static func frequencyLabel(_ mhz: Double) -> String {
        String(format: "FM %.1f", mhz)
    }

    /// Where the needle sits on the 87.5–108 dial (0…1).
    static func dialPosition(_ mhz: Double) -> Double {
        min(1, max(0, (mhz - 87.5) / 20.5))
    }

    /// The Pokémon Music channel's show, by weekday (march or lullaby), like in Gold & Silver.
    static func channel(on date: Date, calendar: Calendar = .current) -> String {
        let weekday = calendar.component(.weekday, from: date) // 1 = Sunday
        return [2, 4, 6].contains(weekday) ? "POKéMON MARCH" : "POKéMON LULLABY"
    }

    /// The radio's text box, in the games' voice.
    static func onAirLine(partner: String, title: String?, artist: String?, playing: Bool) -> String {
        guard let title, !title.isEmpty else {
            return "Only static on the radio… Press PLAY to tune back in."
        }
        let who = (artist?.isEmpty == false) ? artist! : "A mystery artist"
        return playing
            ? "\(who) is on the air with \(title)! \(partner) is dancing."
            : "\(title) is paused. \(partner) is waiting for the beat."
    }
}
