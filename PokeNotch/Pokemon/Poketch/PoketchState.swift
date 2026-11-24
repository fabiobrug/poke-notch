//
//  PoketchState.swift
//  PokeNotch
//
//  Everything the Pokétch remembers, stored in extras.json (`GameExtrasState.poketch`)
//  — never in SwiftData. Decodes tolerantly: a missing or broken key falls back
//  to its default instead of resetting the save.
//

import Foundation

nonisolated struct PoketchState: Codable, Sendable, Equatable {
    /// The PokéDock (bar at the bottom of the screen) and its preferences.
    var dock = DockPrefs()

    // Time
    var stopwatch = StopwatchState()
    var timer = KitchenTimerState()
    var pomodoro = PomodoroState()
    var countdowns: [CountdownEvent] = []
    var analogWatch = false
    var watchCity = WorldCity.catalog[0]

    // Notes & lists
    var memo = ""
    var fly: [FlyDestination] = []
    var pockets: [AppPocket] = []
    /// Shortcuts (by name) taught as field moves.
    var fieldMoves: [String] = []

    // Files
    var dowsingFolder: String?
    var dowsingEnabled = false
    var dowsingSeenAt: Date?
    var snapEnabled = false
    /// Item Storage: paths of files dropped on the notch.
    var storage: [String] = []

    // Helpers
    var copycatEnabled = false
    var clipPins: [ClipItem] = []
    var colors: [String] = []
    var emoteUses: [String: Int] = [:]
    var skinTone = 0
    var water: [String: Int] = [:]
    var waterGoal = WaterRules.defaultGoal
    var converterKind = ConverterKind.length
    var converterFrom = ConverterUnit.centimeter
    var converterTo = ConverterUnit.inch
    var converterValue = "1"
    /// Seconds the Hypnosis lock lasts before waking on its own.
    var lockSeconds = 30

    // Partner & online
    /// Party member walking on the Pokéwalker (nil = the partner).
    var walkerID: UUID?
    var weatherCity = ""
    var weatherPlace: WeatherPlace?
    var weatherReport: WeatherReport?
    /// Claude PP: your own "full PP" in tokens per 5 hours (nil = automatic).
    var claudeBudget: Int?
    /// Weekly PP: your own "full PP" per week (nil = your biggest week).
    var claudeWeeklyBudget: Int?
    /// When your weekly limit resets (nil = a rolling 7 days).
    var claudeWeeklyReset: ClaudeWeeklyReset?
    /// The 5-hour session line: by plan (auto), always, or never.
    var claudeSession = ClaudeSessionLine.auto

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dock = c.value(.dock, or: DockPrefs())
        stopwatch = c.value(.stopwatch, or: StopwatchState())
        timer = c.value(.timer, or: KitchenTimerState())
        pomodoro = c.value(.pomodoro, or: PomodoroState())
        countdowns = c.value(.countdowns, or: [])
        analogWatch = c.value(.analogWatch, or: false)
        watchCity = c.value(.watchCity, or: WorldCity.catalog[0])
        memo = c.value(.memo, or: "")
        fly = c.value(.fly, or: [])
        pockets = c.value(.pockets, or: [])
        fieldMoves = c.value(.fieldMoves, or: [])
        dowsingFolder = c.value(.dowsingFolder, or: nil)
        dowsingEnabled = c.value(.dowsingEnabled, or: false)
        dowsingSeenAt = c.value(.dowsingSeenAt, or: nil)
        snapEnabled = c.value(.snapEnabled, or: false)
        storage = c.value(.storage, or: [])
        copycatEnabled = c.value(.copycatEnabled, or: false)
        clipPins = c.value(.clipPins, or: [])
        colors = c.value(.colors, or: [])
        emoteUses = c.value(.emoteUses, or: [:])
        skinTone = c.value(.skinTone, or: 0)
        water = c.value(.water, or: [:])
        waterGoal = c.value(.waterGoal, or: WaterRules.defaultGoal)
        converterKind = c.value(.converterKind, or: .length)
        converterFrom = c.value(.converterFrom, or: .centimeter)
        converterTo = c.value(.converterTo, or: .inch)
        converterValue = c.value(.converterValue, or: "1")
        lockSeconds = c.value(.lockSeconds, or: 30)
        walkerID = c.value(.walkerID, or: nil)
        weatherCity = c.value(.weatherCity, or: "")
        weatherPlace = c.value(.weatherPlace, or: nil)
        weatherReport = c.value(.weatherReport, or: nil)
        claudeBudget = c.value(.claudeBudget, or: nil)
        claudeWeeklyBudget = c.value(.claudeWeeklyBudget, or: nil)
        claudeWeeklyReset = c.value(.claudeWeeklyReset, or: nil)
        claudeSession = c.value(.claudeSession, or: .auto)
    }
}
