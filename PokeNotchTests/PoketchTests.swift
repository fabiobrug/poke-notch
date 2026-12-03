//
//  PoketchTests.swift
//  PokeNotchTests
//
//  The Pokétch (widget dock): catalog, grid packing, timers, converters, meters,
//  Claude usage windows, clipboard history, weather/GitHub parsing and the
//  tolerant save decoding. No network, no real save.
//

import AppKit
import Combine
import Foundation
import Testing
@testable import PokeNotch

private var utc: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    c.firstWeekday = 1
    return c
}

private func date(_ text: String) -> Date {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime]
    return f.date(from: text)!
}

struct PoketchCatalogTests {
    @Test func everyDockWidgetHasAPoketchApp() {
        let dock = ["App collections", "Shortcut", "Bookmarks", "Files", "Shelf", "AirDrop", "Clock", "Stopwatch",
                    "Timer", "Pomodoro", "Countdown", "Time progress", "Calendar", "Reminders", "Note", "Music",
                    "Battery", "Activity", "Fans", "Network", "Color picker", "Clipboard", "Emoji", "Screenshots",
                    "Drink water", "Converter", "Keyboard lock", "Pet", "Claude usage", "GitHub", "Weather"]
        #expect(dock.count == 31)
        #expect(PoketchApp.allCases.count == 31)
        #expect(Set(PoketchApp.allCases.map(\.dockName)) == Set(dock))
        #expect(Set(PoketchApp.allCases.map(\.title)).count == 31)
    }

    @Test func defaultOrderListsEveryAppOnce() {
        #expect(PoketchApp.defaultOrder.count == PoketchApp.allCases.count)
        #expect(Set(PoketchApp.defaultOrder) == Set(PoketchApp.allCases))
    }

    @Test func noEmojiInAppText() {
        for app in PoketchApp.allCases {
            for text in [app.title, app.flavor] {
                #expect(!text.unicodeScalars.contains { $0.properties.isEmojiPresentation }, "\(app) has emoji")
            }
        }
    }
}

struct PoketchLayoutTests {
    @Test func rowsPackWideAndSquareTiles() {
        // watch(2) walker(2) macHP(2) = 6 units; stopwatch(1) back-fills to 7.
        let rows = PoketchLayout.rows([.watch, .walker, .macHP, .weather, .stopwatch], unitsPerRow: 7)
        #expect(rows.first == [.watch, .walker, .macHP, .stopwatch])
        #expect(rows.count == 2)
        #expect(rows.allSatisfy { $0.reduce(0) { $0 + $1.units } <= 7 })
    }

    @Test func defaultDockClosesEveryRow() {
        let rows = PoketchLayout.rows(PoketchApp.defaultOrder, unitsPerRow: 7)
        #expect(rows.count == 8)
        #expect(rows.dropLast().allSatisfy { $0.reduce(0) { $0 + $1.units } == 7 })
    }

    @Test func everyAppLandsOnSomePage() {
        let pages = PoketchLayout.pages(PoketchApp.defaultOrder, unitsPerRow: 7, rowsPerPage: 3)
        let placed = pages.flatMap { $0.flatMap { $0 } }
        #expect(placed.count == 31)
        #expect(Set(placed) == Set(PoketchApp.allCases))
        #expect(pages.allSatisfy { $0.count <= 3 })
    }
}

struct PoketchTimerTests {
    let t0 = date("2026-11-24T10:00:00Z")

    @Test func stopwatchBanksTimeAndLaps() {
        var sw = StopwatchState()
        sw.start(now: t0)
        sw.lap(now: t0.addingTimeInterval(10))
        sw.lap(now: t0.addingTimeInterval(25))
        sw.pause(now: t0.addingTimeInterval(30))
        #expect(sw.elapsed(now: t0.addingTimeInterval(100)) == 30)
        #expect(sw.lapDurations == [10, 15])
        sw.start(now: t0.addingTimeInterval(200))
        #expect(sw.elapsed(now: t0.addingTimeInterval(205)) == 35)
        sw.reset()
        #expect(sw.elapsed(now: t0) == 0 && sw.laps.isEmpty && !sw.isRunning)
    }

    @Test func kitchenTimerPausesAndFinishes() {
        var timer = KitchenTimerState()
        timer.set(minutes: 1)
        timer.start(now: t0)
        #expect(timer.remaining(now: t0.addingTimeInterval(20)) == 40)
        timer.pause(now: t0.addingTimeInterval(20))
        #expect(timer.isPaused && timer.remaining(now: t0.addingTimeInterval(500)) == 40)
        timer.start(now: t0.addingTimeInterval(100))
        #expect(!timer.isFinished(now: t0.addingTimeInterval(139)))
        #expect(timer.isFinished(now: t0.addingTimeInterval(140)))
        #expect(timer.fractionLeft(now: t0.addingTimeInterval(120)) == 1.0 / 3.0)
    }

    @Test func pomodoroCyclesIntoLongBreak() {
        var p = PomodoroState()
        var now = t0
        for block in 1...4 {
            #expect(p.phase == .focus)
            p.start(now: now)
            now = now.addingTimeInterval(p.length(of: .focus))
            p.complete(now: now, calendar: utc)
            #expect(p.phase == (block == 4 ? .longBreak : .shortBreak))
            #expect(p.isRunning, "breaks start on their own")
            now = now.addingTimeInterval(p.length(of: p.phase))
            let finished = p.complete(now: now, calendar: utc)
            #expect(finished != .focus)
            #expect(p.phase == .focus && !p.isRunning, "focus waits for you")
        }
        #expect(p.cyclesToday(now: now, calendar: utc) == 4)
        #expect(p.doneInSet == 0)
    }

    @Test func pomodoroSkipDoesNotCount() {
        var p = PomodoroState()
        p.start(now: t0)
        p.skip(now: t0.addingTimeInterval(60))
        #expect(p.phase == .shortBreak)
        #expect(p.cyclesToday(now: t0, calendar: utc) == 0)
    }

    @Test func countdownDays() {
        let now = date("2026-11-24T23:00:00Z")
        #expect(CountdownRules.daysUntil(date("2026-11-25T01:00:00Z"), now: now, calendar: utc) == 1)
        #expect(CountdownRules.daysUntil(date("2026-11-24T01:00:00Z"), now: now, calendar: utc) == 0)
        #expect(CountdownRules.daysUntil(date("2026-11-20T01:00:00Z"), now: now, calendar: utc) == -4)
        #expect(CountdownRules.label(days: 0) == "Today!")
        #expect(CountdownRules.label(days: -1) == "1 day ago")
        let events = [CountdownEvent(title: "Past", date: date("2026-01-01T00:00:00Z")),
                      CountdownEvent(title: "Far", date: date("2027-06-01T00:00:00Z")),
                      CountdownEvent(title: "Soon", date: date("2026-12-01T00:00:00Z"))]
        #expect(CountdownRules.next(events, now: now, calendar: utc)?.title == "Soon")
        #expect(CountdownRules.next([events[0]], now: now, calendar: utc)?.title == "Past")
    }

    @Test func timeProgressAtNoon() {
        let p = TimeProgress.at(date("2026-07-02T12:00:00Z"), calendar: utc)
        #expect(abs(p.day - 0.5) < 0.0001)
        #expect(p.year > 0.49 && p.year < 0.51)
        #expect(p.month > 0 && p.month < 0.1)
    }
}

struct PoketchHelperTests {
    @Test func waterLogsPerDay() {
        let now = date("2026-11-24T12:00:00Z")
        let log = ["2026-11-24": 3, "2026-11-23": 8, "2026-11-18": 2, "2026-11-17": 5, "2026-09-01": 1]
        #expect(WaterRules.today(log, now: now, calendar: utc) == 3)
        #expect(WaterRules.week(log, now: now, calendar: utc) == [2, 0, 0, 0, 0, 8, 3])
        #expect(WaterRules.pruned(log, now: now, calendar: utc)["2026-09-01"] == nil)
        #expect(WaterRules.pruned(log, now: now, calendar: utc)["2026-11-17"] == 5)
    }

    @Test func converterUnits() {
        #expect(UnitConversion.convert(2.54, from: .centimeter, to: .inch).map { abs($0 - 1) < 1e-9 } == true)
        #expect(UnitConversion.convert(100, from: .celsius, to: .fahrenheit) == 212)
        #expect(UnitConversion.convert(32, from: .fahrenheit, to: .kelvin).map { abs($0 - 273.15) < 1e-9 } == true)
        #expect(UnitConversion.convert(1, from: .kilogram, to: .pound).map { abs($0 - 2.20462) < 1e-4 } == true)
        #expect(UnitConversion.convert(1.5, from: .gigabyte, to: .megabyte) == 1500)
        #expect(UnitConversion.convert(1, from: .meter, to: .kilogram) == nil)
        #expect(UnitConversion.format(1.5000) == "1.5")
        #expect(UnitConversion.format(212) == "212")
        #expect(UnitConversion.format(0.0254) == "0.0254")
        #expect(ConverterKind.allCases.allSatisfy { $0.units.count >= 3 })
    }

    @Test func meters() {
        #expect(CPUMath.usage(previous: [100, 100, 800, 0], current: [150, 150, 900, 0]) == 0.5)
        #expect(CPUMath.usage(previous: [1, 1, 1, 1], current: [1, 1, 1, 1]) == 0)
        #expect(NetMath.rate(previous: 1000, current: 3000, seconds: 2) == 1000)
        // A 32-bit counter that wrapped.
        #expect(NetMath.rate(previous: (1 << 32) - 100, current: 100, seconds: 1) == 200)
        #expect(NetMath.speed(1_260_000) == "1.3 MB/s")
        #expect(NetMath.size(999) == "999 B")
        #expect(NetMath.size(45_000) == "45 KB")
        #expect(NetMath.memory(17_179_869_184) == "16 GB")
        #expect(NetMath.memory(5_905_580_032) == "5.5 GB")
        #expect(WalkerPace.from(cpu: 0.05) == .sitting)
        #expect(WalkerPace.from(cpu: 0.3) == .walking)
        #expect(WalkerPace.from(cpu: 0.9) == .running)
        #expect(HeatStatus.from(thermalState: 0) == .fine)
        #expect(HeatStatus.from(thermalState: 3).tag == "BRN")
        #expect(MacHPRules.timeLabel(minutes: 125) == "2h 05m")
        #expect(MacHPRules.timeLabel(minutes: 45) == "45m")
        #expect(MacHPRules.timeLabel(minutes: -1) == nil)
    }

    @Test func emotesStayEmojiFreeInUIAndCopyEmoji() {
        let ranked = Emote.ranked(uses: ["coffee": 5, "fire": 2])
        #expect(ranked.prefix(2) == [.coffee, .fire])
        #expect(ranked[2] == .heart)
        #expect(Emote.thumbsUp.emoji(skinTone: 3) == "\u{1F44D}\u{1F3FD}")
        #expect(Emote.heart.emoji(skinTone: 3) == Emote.heart.emoji)
        #expect(Emote.allCases.allSatisfy { !$0.name.unicodeScalars.contains { $0.properties.isEmojiPresentation } })
    }

    @Test func filesAndScreenshots() {
        #expect(FileRules.isScreenshot("Captura de Tela 2026-11-24 às 10.02.11.png"))
        #expect(FileRules.isScreenshot("Screenshot 2026-11-24 at 10.02.11.png"))
        #expect(!FileRules.isScreenshot("Screenshot notes.txt"))
        #expect(!FileRules.isScreenshot("holiday.png"))
        #expect(!FileRules.isListable(".DS_Store"))
        #expect(!FileRules.isListable("movie.mp4.download"))
        let t = date("2026-11-24T10:00:00Z")
        let files = [PoketchFile(url: URL(fileURLWithPath: "/a"), modified: t, size: 1),
                     PoketchFile(url: URL(fileURLWithPath: "/b"), modified: t.addingTimeInterval(60), size: 1)]
        #expect(FileRules.newCount(files, seenAt: t.addingTimeInterval(30)) == 1)
        #expect(FileRules.newCount(files, seenAt: nil) == 2)
        #expect(FileRules.recent(files, limit: 1).first?.url.path == "/b")
    }

    @Test func clipHistoryDedupesAndKeepsPins() {
        let t = date("2026-11-24T10:00:00Z")
        var items: [ClipItem] = []
        items = ClipHistory.inserting(ClipItem(kind: .text, text: "a", copiedAt: t), into: items)
        items = ClipHistory.inserting(ClipItem(kind: .text, text: "b", copiedAt: t), into: items)
        items[1].pinned = true // "a"
        items = ClipHistory.inserting(ClipItem(kind: .text, text: "a", copiedAt: t.addingTimeInterval(5)), into: items)
        #expect(items.map(\.text) == ["a", "b"])
        #expect(items[0].pinned)
        for i in 0..<10 {
            items = ClipHistory.inserting(ClipItem(kind: .text, text: "x\(i)", copiedAt: t), into: items, limit: 3)
        }
        #expect(items.filter { !$0.pinned }.count == 3)
        #expect(items.contains { $0.text == "a" && $0.pinned })
        #expect(ClipHistory.ordered(items).first?.text == "a")
        #expect(ClipItem(kind: .file, text: "/x/report.pdf\n/y/a.png", copiedAt: t).preview == "report.pdf, a.png")
    }

    @Test func colorsAndBookmarks() {
        #expect(ColorHex.string(r: 1, g: 0.5, b: 0) == "#FF8000")
        #expect(ColorHex.components("#3D9BE9").map { abs($0.b - 233.0 / 255) < 1e-9 } == true)
        #expect(ColorHex.components("nope") == nil)
        #expect(ColorHex.remembering("#aaaaaa", in: ["#AAAAAA", "#BBBBBB"]) == ["#aaaaaa", "#BBBBBB"])
        #expect(FlyDestination.normalizedURL("github.com")?.absoluteString == "https://github.com")
        #expect(FlyDestination.normalizedURL("not a url") == nil)
        #expect(FlyDestination.normalizedURL("ftp://x.com") == nil)
        #expect(FlyDestination.defaultTitle(for: URL(string: "https://www.youtube.com/feed")!) == "Youtube")
        #expect(AppPocket.appName("/Applications/Visual Studio Code.app") == "Visual Studio Code")
    }

    @Test func clockAndCities() {
        let t = date("2026-11-24T15:04:05Z")
        let utcZone = TimeZone(identifier: "UTC")!
        #expect(ClockFormat.time(t, zone: utcZone) == "15:04")
        #expect(ClockFormat.time(t, zone: utcZone, seconds: true, twentyFour: false) == "3:04:05")
        #expect(ClockFormat.duration(75.4, tenths: true) == "01:15.4")
        #expect(ClockFormat.duration(3725) == "1:02:05")
        let a = ClockFormat.handAngles(t, zone: utcZone)
        let expectedMinute: Double = (4.0 + 5.0 / 60.0) * 6.0
        #expect(a.minute == expectedMinute)
        #expect(a.second == 30)
        let tokyo = WorldCity.catalog[0]
        #expect(tokyo.name == "Tokyo")
        #expect(tokyo.offsetLabel(from: TimeZone(identifier: "America/Sao_Paulo")!, at: t) == "+12h")
        #expect(WorldCity.catalog.allSatisfy { TimeZone(identifier: $0.timeZone) != nil })
    }

    @Test func smcDecoding() {
        // 1234.5 as a little-endian Float ("flt " on Apple silicon).
        let bits = Float(1234.5).bitPattern
        let bytes = [UInt8(bits & 0xFF), UInt8(bits >> 8 & 0xFF), UInt8(bits >> 16 & 0xFF), UInt8(bits >> 24)]
        #expect(SMCDecode.value(type: "flt ", bytes: bytes) == 1234.5)
        // fpe2 (Intel): 2000 RPM << 2, big-endian.
        #expect(SMCDecode.value(type: "fpe2", bytes: [0x1F, 0x40]) == 2000)
        #expect(SMCDecode.value(type: "ui8 ", bytes: [2]) == 2)
        #expect(SMCDecode.string(fourCC: SMCDecode.fourCC("F0Ac")) == "F0Ac")
    }
}

struct ClaudeUsageTests {
    private func line(_ stamp: String, input: Int, output: Int, id: String = UUID().uuidString) -> Substring {
        Substring("""
        {"type":"assistant","timestamp":"\(stamp)","requestId":"req_\(id)","message":{"id":"msg_\(id)","usage":{"input_tokens":\(input),"output_tokens":\(output),"cache_creation_input_tokens":0,"cache_read_input_tokens":10}}}
        """)
    }

    @Test func parsesLogLines() {
        let entry = ClaudeUsageRules.entry(fromLine: line("2026-11-24T10:15:00.123Z", input: 100, output: 50, id: "a"))
        #expect(entry?.tokens == 160)
        #expect(entry?.key == "msg_a:req_a")
        #expect(ClaudeUsageRules.entry(fromLine: "{\"type\":\"user\"}") == nil)
        #expect(ClaudeUsageRules.entry(fromLine: "not json") == nil)
    }

    @Test func groupsFiveHourWindows() throws {
        let raw = [
            line("2026-11-23T08:10:00Z", input: 1000, output: 0, id: "1"),
            line("2026-11-23T11:59:00Z", input: 2000, output: 0, id: "2"),
            // New window: starts after 08:00 + 5h.
            line("2026-11-24T09:30:00Z", input: 500, output: 0, id: "3"),
            line("2026-11-24T10:00:00Z", input: 500, output: 0, id: "4"),
            line("2026-11-24T10:00:00Z", input: 500, output: 0, id: "4"), // duplicate across files
        ]
        let entries = raw.compactMap { ClaudeUsageRules.entry(fromLine: $0) }
        let now = date("2026-11-24T11:00:00Z")
        let s = ClaudeUsageRules.summarize(entries, now: now, calendar: utc)
        #expect(s.windowCount == 2)
        #expect(s.used == 1020)
        #expect(s.resetsAt == date("2026-11-24T14:00:00Z"))
        #expect(s.bestWindow == 3020)
        let expectedPP: Double = 1.0 - 1020.0 / 3020.0
        #expect(abs(s.ppLeft - expectedPP) < 1e-9)
        let later = ClaudeUsageRules.summarize(entries, now: date("2026-11-24T20:00:00Z"), calendar: utc)
        #expect(later.used == 0 && later.resetsAt == nil && later.ppLeft == 1)
        #expect(ClaudeUsageRules.compact(1_260_000) == "1.3M")
        #expect(ClaudeUsageRules.compact(830_400) == "830K")
    }
}

struct ClaudeMovesTests {
    private func entry(_ stamp: String, _ tokens: Int, model: String, project: String, key: String) -> ClaudeUsageEntry {
        ClaudeUsageEntry(date: ISO8601DateFormatter().date(from: stamp)!, tokens: tokens, key: key,
                         model: ClaudeUsageRules.moveName(model: model), project: project)
    }

    @Test func modelsBecomeMovesAndFoldersProjects() {
        #expect(ClaudeUsageRules.moveName(model: "claude-opus-5-5") == "OPUS")
        #expect(ClaudeUsageRules.moveName(model: "claude-sonnet-5-5") == "SONNET")
        #expect(ClaudeUsageRules.moveName(model: "claude-haiku-5-5") == "HAIKU")
        #expect(ClaudeUsageRules.moveName(model: "") == "CLAUDE")
        #expect(ClaudeUsageRules.moveType("OPUS") == "psychic")
        #expect(ClaudeUsageRules.projectName(cwd: "/Users/me/Projects/poke-notch/.claude/worktrees/upbeat-morse") == "poke-notch")
        #expect(ClaudeUsageRules.projectName(cwd: "/Users/me/Projects/medh") == "medh")
        let line: Substring = #"{"timestamp":"2026-11-24T10:00:00Z","cwd":"/x/app","requestId":"r","message":{"id":"m","model":"claude-opus-5-5","usage":{"input_tokens":5,"output_tokens":5}}}"#
        let parsed = ClaudeUsageRules.entry(fromLine: line)
        #expect(parsed?.model == "OPUS" && parsed?.project == "app" && parsed?.tokens == 10)
        let synthetic: Substring = #"{"timestamp":"2026-11-24T10:00:00Z","message":{"model":"<synthetic>","usage":{"input_tokens":5}}}"#
        #expect(ClaudeUsageRules.entry(fromLine: synthetic) == nil)
    }

    @Test func windowMovesProjectsDaysAndPace() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let entries = [
            // Two weeks ago: an old big week.
            entry("2026-11-10T10:00:00Z", 9_000, model: "claude-opus", project: "old", key: "1"),
            // Yesterday.
            entry("2026-11-23T09:00:00Z", 500, model: "claude-sonnet", project: "app", key: "2"),
            // Today's open window (starts 10:00).
            entry("2026-11-24T10:10:00Z", 600, model: "claude-opus", project: "app", key: "3"),
            entry("2026-11-24T10:40:00Z", 300, model: "claude-haiku", project: "web", key: "4"),
            entry("2026-11-24T11:10:00Z", 100, model: "claude-opus", project: "app", key: "5"),
        ]
        let now = ISO8601DateFormatter().date(from: "2026-11-24T11:10:00Z")!
        let s = ClaudeUsageRules.summarize(entries, now: now, calendar: cal, budget: 2_000)
        #expect(s.used == 1_000 && s.messages == 3)
        #expect(s.byModel.map(\.name) == ["OPUS", "HAIKU"])
        #expect(s.byModel.first?.tokens == 700)
        #expect(s.byProject.first?.name == "app")
        #expect(s.today == 1_000)
        #expect(s.daily.count == 7 && s.daily.last == 1_000 && s.daily[5] == 500)
        #expect(s.bestWeek == 9_000)
        #expect(s.fullPP == 2_000 && s.ppLeft == 0.5)
        // 1000 tokens in 60 minutes → 1000 more takes 60 minutes: 12:10, before the 15:00 reset.
        #expect(abs(s.perMinute - 1000.0 / 60.0) < 0.001)
        #expect(s.runsOutAt == ISO8601DateFormatter().date(from: "2026-11-24T12:10:00Z"))
        let auto = ClaudeUsageRules.summarize(entries, now: now, calendar: cal)
        #expect(auto.fullPP == 9_000, "automatic full PP = your biggest window")
        #expect(auto.runsOutAt == nil, "8000 more at this pace takes past the reset")
        #expect(ClaudeUsageRules.mood(ppLeft: 0.9) == "FULL OF ENERGY")
        #expect(ClaudeUsageRules.mood(ppLeft: 0) == "STRUGGLE!")
        #expect(ClaudeUsageRules.budgets.first! == nil)
    }
}

struct PoketchOnlineParsingTests {
    @Test func weatherCodesBecomeBattleWeather() {
        #expect(PokeWeather.from(code: 0) == .harshSun)
        #expect(PokeWeather.from(code: 0, isDay: false) == .clear)
        #expect(PokeWeather.from(code: 63) == .rain)
        #expect(PokeWeather.from(code: 75) == .snow)
        #expect(PokeWeather.from(code: 96) == .thunder)
        #expect(PokeWeather.from(code: 2, windKmh: 60) == .sandstorm)
        #expect(PokeWeather.rain.favoredType == "water")
    }

    @Test func parsesOpenMeteo() throws {
        let json = """
        {"current":{"temperature_2m":27.4,"apparent_temperature":30.1,"weather_code":61,"is_day":1,"wind_speed_10m":12.0},
         "daily":{"time":["2026-11-24","2026-11-25"],"weather_code":[61,1],"temperature_2m_max":[29.0,31.5],"temperature_2m_min":[19.2,20.0]}}
        """
        let report = try #require(WeatherReport.parse(openMeteo: Data(json.utf8), city: "São Paulo, BR", now: Date()))
        #expect(report.temperature == 27.4)
        #expect(report.feelsLike == 30.1)
        #expect(report.weather == .rain)
        #expect(report.days.count == 2)
        #expect(report.days[1].high == 31.5)
        let geo = """
        {"results":[{"name":"São Paulo","latitude":-23.5475,"longitude":-46.63611,"country_code":"BR"}]}
        """
        let place = try #require(WeatherPlace.parse(geocoding: Data(geo.utf8)))
        #expect(place.name == "São Paulo, BR")
        #expect(WeatherPlace.parse(geocoding: Data("{}".utf8)) == nil)
    }

    @Test func checkRollup() {
        #expect(CheckState.rollup(checkConclusions: ["success", "skipped"], statusState: nil) == .passing)
        #expect(CheckState.rollup(checkConclusions: ["success", nil], statusState: nil) == .pending)
        #expect(CheckState.rollup(checkConclusions: ["success", "failure"], statusState: nil) == .failing)
        #expect(CheckState.rollup(checkConclusions: [], statusState: "failure") == .failing)
        #expect(CheckState.rollup(checkConclusions: [], statusState: "pending") == .pending)
        #expect(CheckState.rollup(checkConclusions: [], statusState: nil) == .none)
        #expect(CheckState.failing.tag == "PSN")
    }

    @Test func parsesGitHub() {
        let search = """
        {"total_count":1,"items":[{"id":42,"number":7,"title":"Add Pokétch","html_url":"https://github.com/o/r/pull/7",
          "repository_url":"https://api.github.com/repos/o/r","user":{"login":"ash"}}]}
        """
        let rows = GitHubBoard.rows(fromSearch: Data(search.utf8))
        #expect(rows.count == 1)
        #expect(rows[0].repo == "o/r")
        #expect(rows[0].author == "ash")
        #expect(rows[0].url?.absoluteString == "https://github.com/o/r/pull/7")
        let gql = """
        {"data":{"viewer":{"contributionsCollection":{"contributionCalendar":{"totalContributions":1234}}}}}
        """
        #expect(GitHubBoard.contributions(fromGraphQL: Data(gql.utf8)) == 1234)
        #expect(GitHubBoard.contributions(fromGraphQL: Data("{}".utf8)) == nil)
    }
}

struct PoketchSaveTests {
    @Test func decodesTolerantly() throws {
        let empty = try JSONDecoder().decode(PoketchState.self, from: Data("{}".utf8))
        #expect(empty == PoketchState())
        // A broken field falls back alone; the rest survives.
        let partial = """
        {"memo":"Buy Potions","waterGoal":"lots","dock":{"widgets":["claude"],"iconSize":"big"},"timer":{"duration":120}}
        """
        let state = try JSONDecoder().decode(PoketchState.self, from: Data(partial.utf8))
        #expect(state.memo == "Buy Potions")
        #expect(state.waterGoal == WaterRules.defaultGoal)
        #expect(state.dock.widgetApps == [.claude])
        #expect(state.dock.iconSize == 48)
        #expect(state.timer.duration == 120)
    }

    @Test func roundTripsThroughExtras() throws {
        var extras = GameExtrasState()
        extras.poketch.memo = "Hi"
        extras.poketch.water = ["2026-11-24": 4]
        extras.poketch.clipPins = [ClipItem(kind: .text, text: "pin", image: Data([1, 2]), copiedAt: Date(), pinned: true)]
        let data = try JSONEncoder().encode(extras)
        let back = try JSONDecoder().decode(GameExtrasState.self, from: data)
        #expect(back.poketch.memo == "Hi")
        #expect(back.poketch.water["2026-11-24"] == 4)
        #expect(back.poketch.clipPins.first?.text == "pin")
        #expect(back.poketch.clipPins.first?.image == nil, "images never go into the save")
        // Older saves have no "poketch" key at all.
        let old = try JSONDecoder().decode(GameExtrasState.self, from: Data("{\"candy\":3}".utf8))
        #expect(old.candy == 3)
        #expect(old.poketch == PoketchState())
    }
}

@MainActor
struct PoketchHubTests {
    @Test func timerRingsAndResets() {
        let hub = PoketchHub()
        let t0 = Date()
        hub.mutate {
            $0.timer.set(minutes: 1)
            $0.timer.start(now: t0)
        }
        hub.ring(now: t0.addingTimeInterval(30))
        #expect(hub.alarmTick == 0)
        hub.ring(now: t0.addingTimeInterval(61))
        #expect(hub.alarmTick == 1)
        #expect(!hub.state.timer.isRunning)
        #expect(hub.message?.contains("Time's up") == true)
    }

    @Test func pomodoroRingStartsBreak() {
        let hub = PoketchHub()
        let t0 = Date()
        hub.mutate { $0.pomodoro.start(now: t0) }
        // It may ring past midnight, on the next day.
        let end = t0.addingTimeInterval(25 * 60 + 1)
        hub.ring(now: end)
        #expect(hub.state.pomodoro.phase == .shortBreak)
        #expect(hub.state.pomodoro.isRunning)
        #expect(hub.state.pomodoro.cyclesToday(now: end) == 1)
    }

    @Test func waterStorageAndHiddenApps() {
        let hub = PoketchHub()
        hub.drink(1)
        hub.drink(1)
        hub.drink(-1)
        #expect(WaterRules.today(hub.state.water, now: Date()) == 1)
        hub.addToStorage([URL(fileURLWithPath: "/tmp/a.txt"), URL(fileURLWithPath: "/tmp/a.txt")])
        #expect(hub.state.storage == ["/tmp/a.txt"])
        hub.removeFromStorage("/tmp/a.txt")
        #expect(hub.state.storage.isEmpty)
        #expect(!hub.isInDock(.fans))
        hub.toggleDockWidget(.fans)
        #expect(hub.dockWidgets.last == .fans)
        hub.moveDockWidget(.fans, before: .walker)
        #expect(hub.dockWidgets.first == .fans)
        hub.toggleDockWidget(.fans)
        #expect(!hub.isInDock(.fans))
    }

    @Test func persistsIntoExtras() throws {
        let extras = makeTestExtras()
        let (game, _) = try makeStore()
        let hub = PoketchHub()
        hub.attach(extras: extras, game: game)
        hub.mutate { $0.memo = "Saved" }
        #expect(extras.state.poketch.memo == "Saved")
    }
}


struct PokeDockTests {
    @Test func prefsDefaultsAndTolerance() throws {
        let d = try JSONDecoder().decode(DockPrefs.self, from: Data("{}".utf8))
        #expect(d == DockPrefs())
        #expect(d.enabled && !d.onboarded && d.pinned == nil && d.macDock == .unchanged)
        #expect(d.widgetApps == DockPrefs.defaultWidgets)
        #expect(d.widgetApps.first == .walker, "the partner leads the widgets")
        var custom = DockPrefs()
        custom.widgets = ["memo", "bogus", "memo", "github"]
        #expect(custom.widgetApps == [.memo, .github])
        let back = try JSONDecoder().decode(DockPrefs.self, from: JSONEncoder().encode(custom))
        #expect(back == custom)
    }

    @Test func iconShrinksToFitLikeTheDock() {
        #expect(DockLayout.fittedIcon(preferred: 48, units: 10, gaps: 9, spacing: 6, available: 1400) == 48)
        let small = DockLayout.fittedIcon(preferred: 64, units: 30, gaps: 29, spacing: 6, available: 1200)
        #expect(abs(small - (1200 - 29 * 6) / 30) < 0.001)
        #expect(DockLayout.fittedIcon(preferred: 64, units: 300, gaps: 299, spacing: 6, available: 900) == 24)
    }

    @Test func magnificationPeaksUnderThePointer() {
        let icon = 48.0
        #expect(DockLayout.magnification(distance: 0, icon: icon) == 1.55)
        let near = DockLayout.magnification(distance: 30, icon: icon)
        let far = DockLayout.magnification(distance: 80, icon: icon)
        #expect(near < 1.55 && near > far && far > 1)
        #expect(DockLayout.magnification(distance: -30, icon: icon) == near)
        #expect(DockLayout.magnification(distance: 200, icon: icon) == 1)
    }

    private func plan(_ hover: DockHover) -> DockBarPlan {
        DockBarPlan(slots: [.init(id: "a", width: 40, kind: .icon), .init(id: "b", width: 40, kind: .icon),
                            .init(id: "s", width: 10, kind: .separator), .init(id: "w", width: 100, kind: .tile),
                            .init(id: "c", width: 40, kind: .icon)],
                    icon: 40, hover: hover, spacing: 6, padding: 9, size: CGSize(width: 1000, height: 200), barHeight: 60)
    }

    @Test func barFollowsThePointer() {
        let magnify = plan(.magnify)
        let rest = magnify.pose(hoverX: nil)
        #expect(rest.width == 254 + 18)
        #expect(rest.centers == magnify.centers)
        #expect(rest.hovered == nil && rest.scales.allSatisfy { $0 == 1 })
        // Centered in the window.
        #expect(abs((rest.centers[0] - 20) + (rest.centers[4] + 20) - 1000) < 0.001)

        // On an icon: it grows, pushes the others aside and the bar stays centered.
        let onB = magnify.pose(hoverX: magnify.centers[1])
        #expect(onB.hovered == 1 && onB.scales[1] == 1.55)
        #expect(onB.scales[3] == 1)
        #expect(onB.width > rest.width)
        #expect(onB.centers[0] < rest.centers[0] && onB.centers[4] > rest.centers[4])
        for (i, next) in zip(0..<4, 1..<5) {
            let gap = (onB.centers[next] - magnify.slots[next].width * onB.scales[next] / 2)
                - (onB.centers[i] + magnify.slots[i].width * onB.scales[i] / 2)
            #expect(abs(gap - 6) < 0.001)
        }
        // A tile is pointed at but never grows; a separator isn't even pointed at.
        #expect(magnify.pose(hoverX: magnify.centers[3]).hovered == 3)
        #expect(magnify.pose(hoverX: magnify.centers[2]).hovered == nil)
        #expect(magnify.pose(hoverX: 10).hovered == nil)

        // The other hover styles never move anything.
        let scale = plan(.scale).pose(hoverX: magnify.centers[1])
        #expect(scale.scales == [1, DockLayout.hoverScale, 1, 1, 1] && scale.centers == rest.centers && scale.width == rest.width)
        let none = plan(.none).pose(hoverX: magnify.centers[1])
        #expect(none.hovered == 1 && none.scales == rest.scales && none.centers == rest.centers)
    }

    @Test @MainActor func movingPartsFollowThePointerAndGoBack() {
        let bar = PokeDockBarState(displayID: 1)
        let plan = plan(.magnify)
        bar.setPlan(plan)
        let a = bar.motion.slot("a"), b = bar.motion.slot("b"), w = bar.motion.slot("w")
        #expect(bar.barFrame == CGRect(x: (1000 - plan.restWidth) / 2, y: 140, width: plan.restWidth, height: 60))

        bar.hoverX = plan.centers[1]
        #expect(abs(b.scale.value - 1.55) < 0.01 && b.look.isZoomed)
        #expect(a.shift.value < 0 && w.shift.value > 0)
        #expect(!b.look.isHovered, "only tiles light up")
        #expect(bar.motion.tag.name.id == "b" && bar.motion.tag.top.value == 62)
        #expect(bar.barFrame.width > plan.restWidth)
        #expect(bar.anchor("w")! > plan.centers[3])

        bar.hoverX = plan.centers[3]
        #expect(w.look.isHovered && bar.motion.tag.name.id == "w")

        bar.hoverX = nil
        for slot in [a, b, w] {
            #expect(slot.scale.value == 1 && slot.shift.value == 0 && !slot.look.isZoomed && !slot.look.isHovered)
        }
        #expect(bar.motion.extraWidth.value == 0 && bar.motion.tag.name.id == nil)
        #expect(bar.anchor("w") == plan.centers[3] && bar.anchor("gone") == nil)
    }

    @Test @MainActor func movesTooSmallToSeeAreSkipped() {
        #expect(DockMotion.rounded(0.1) == 0 && DockMotion.rounded(0.2) == 0.25 && DockMotion.rounded(-3.4) == -3.5)
        let bar = PokeDockBarState(displayID: 1)
        let plan = plan(.magnify)
        bar.setPlan(plan)
        bar.hoverX = plan.centers[1]
        let c = bar.motion.slot("c")
        var moves = 0
        let watch = c.shift.objectWillChange.sink { moves += 1 }
        bar.hoverX = plan.centers[1] + 0.5
        #expect(moves == 0)
        bar.hoverX = nil
        #expect(moves == 1)
        watch.cancel()
    }

    @Test func openMarkIsSmall() {
        #expect(DockLayout.ballSize(icon: 24) == 4)
        #expect(DockLayout.ballSize(icon: 48) == 4)
        #expect(DockLayout.ballSize(icon: 128) == 5)
    }

    @Test func centersAndReordering() {
        #expect(DockLayout.centers(widths: [10, 20, 10], spacing: 5, leading: 100) == [105, 125, 145])
        #expect(DockLayout.moving("c", before: "a", in: ["a", "b", "c"]) == ["c", "a", "b"])
        #expect(DockLayout.moving("a", before: nil, in: ["a", "b"]) == ["b", "a"])
        #expect(DockLayout.moving("new", before: "b", in: ["a", "b"]) == ["a", "new", "b"])
        #expect(DockLayout.nudging("b", by: -1, in: ["a", "b", "c"]) == ["b", "a", "c"])
        #expect(DockLayout.nudging("c", by: 1, in: ["a", "b", "c"]) == ["a", "b", "c"])
        #expect(DockLayout.normalized("/Applications/Safari.app/") == "/Applications/Safari.app")
    }

    @Test func importsTheMacDocksPinnedApps() {
        func tile(_ url: String) -> [String: Any] {
            ["tile-data": ["file-data": ["_CFURLString": url, "_CFURLStringType": 15]]]
        }
        let items: [[String: Any]] = [
            tile("file:///System/Applications/Mail.app/"),
            tile("file:///Applications/Visual%20Studio%20Code.app/"),
            tile("file:///System/Library/CoreServices/Finder.app/"),
            tile("file:///Applications/Visual%20Studio%20Code.app/"),
            tile("https://example.com"),
            ["tile-data": ["label": "spacer"]],
        ]
        #expect(MacDockImport.paths(fromPersistentApps: items)
                == ["/System/Applications/Mail.app", "/Applications/Visual Studio Code.app"])
    }

    @Test func macDockPlanRestoresExactly() {
        let untouched = MacDockSnapshot(autohide: false, delay: nil)
        #expect(MacDockPlan.writes(for: .hidden, original: untouched) == [.bool("autohide", true), .float("autohide-delay", 1000)])
        #expect(MacDockPlan.restore(untouched) == [.bool("autohide", false), .delete("autohide-delay")])
        let tuned = MacDockSnapshot(autohide: true, delay: 0.2)
        #expect(MacDockPlan.restore(tuned) == [.bool("autohide", true), .float("autohide-delay", 0.2)])
        #expect(MacDockPlan.writes(for: .unchanged, original: tuned) == MacDockPlan.restore(tuned))
    }

    @Test func oldAutoHideChoiceMeansHideTheMacDock() throws {
        let old = try JSONDecoder().decode(DockPrefs.self, from: Data(#"{"macDock":"autoHide","onboarded":true}"#.utf8))
        #expect(old.macDock == .hidden)
        #expect(!old.autoHideFollowed, "the dock's own auto-hide still gets matched to the macOS Dock once")
        let kept = try JSONDecoder().decode(DockPrefs.self, from: Data(#"{"macDock":"unchanged"}"#.utf8))
        #expect(kept.macDock == .unchanged)
    }

    @Test func themesAreDistinctAndTunable() throws {
        #expect(DockTheme.allCases.count >= 12)
        let looks = DockTheme.allCases.map(\.look)
        for (i, a) in looks.enumerated() {
            for b in looks[(i + 1)...] { #expect(a != b) }
        }
        #expect(DockTheme.liquidGlass.look.surface == .liquidGlass)
        #expect(DockTheme.floating.look.surface == .none)
        #expect(DockTheme.poketch.look.border == .game)
        #expect(DockTheme.partner.look.tint == .partner)
        #expect(DockLook(strength: 3).strength == 1)
        #expect(DockLook(corner: 999).cornerRadius(height: 64) == 32, "ROUND = capsule")
        #expect(DockLook.cornerTitle(999) == "ROUND")
        let broken = try JSONDecoder().decode(DockLook.self, from: Data(#"{"surface":"lava","strength":-2,"shine":true}"#.utf8))
        #expect(broken.surface == .liquidGlass && broken.strength == 0 && broken.shine)
        var prefs = DockPrefs()
        prefs.theme = .ultraBall
        prefs.look = DockTheme.ultraBall.look
        prefs.look.glow = .strong
        let back = try JSONDecoder().decode(DockPrefs.self, from: JSONEncoder().encode(prefs))
        #expect(back.theme == .ultraBall && back.look.glow == .strong && back.look.accent == .gold)
    }

    @Test func widgetWidthsMatchTheCatalog() {
        #expect(DockLayout.units(for: .stopwatch) == 1)
        #expect(DockLayout.units(for: .watch) > 2)
        #expect(DockLayout.units(for: .watch, width: .narrow) == 1.5)
        #expect(DockLayout.units(for: .watch, width: .square) == 1)
        #expect(DockLayout.units(for: .stopwatch, width: .narrow) == 1, "square tiles stay square")
        #expect(DockLayout.units(for: .radio) > DockLayout.units(for: .watch), "the music tile gets the most room")
        #expect(DockLayout.units(for: .radio, width: .square) == 1)
        #expect(DockPrefs.defaultWidgets.contains(.radio))
        #expect(DockEntry.separator("x").baseWidth(icon: 48) == 10)
        #expect(DockEntry.widget(.watch).baseWidth(icon: 40) == 84)
        #expect(DockEntry.widget(.watch).baseWidth(icon: 40, widgets: .narrow) == 60)
    }

    @Test func everyScreenHasTheDockByDefault() throws {
        #expect(DockPrefs().screens == .all)
        let old = try JSONDecoder().decode(DockPrefs.self, from: Data(#"{"onboarded":true,"iconSize":48}"#.utf8))
        #expect(old.screens == .all, "a dock saved before the option shows on every screen too")
        let broken = try JSONDecoder().decode(DockPrefs.self, from: Data(#"{"screens":"moon"}"#.utf8))
        #expect(broken.screens == .all)
        var custom = DockPrefs()
        custom.screens = .others
        #expect(try JSONDecoder().decode(DockPrefs.self, from: JSONEncoder().encode(custom)).screens == .others)
    }

    @Test func theScreenChoicePicksTheBars() {
        #expect(DockScreens.all.displays(connected: [1, 2, 3], mouse: 2) == [1, 2, 3])
        #expect(DockScreens.main.displays(connected: [1, 2, 3], mouse: 2) == [1])
        #expect(DockScreens.others.displays(connected: [1, 2, 3], mouse: nil) == [2, 3])
        #expect(DockScreens.mouse.displays(connected: [1, 2, 3], mouse: 2) == [2])
        #expect(DockScreens.mouse.displays(connected: [1, 2], mouse: nil) == [1])
        #expect(DockScreens.mouse.displays(connected: [1, 2], mouse: 9) == [1], "that screen was unplugged")
        for choice in DockScreens.allCases {
            #expect(choice.displays(connected: [7], mouse: 3) == [7], "one screen always has the dock")
        }
    }

    @Test func followMouseWaitsAtTheBottom() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        // A laptop with a monitor to its right and one above it.
        let screens: [(id: UInt32, frame: CGRect)] = [
            (1, CGRect(x: 0, y: 0, width: 1470, height: 956)),
            (2, CGRect(x: 1470, y: -100, width: 1920, height: 1080)),
            (3, CGRect(x: 0, y: 956, width: 1470, height: 900)),
        ]
        var follow = DockMouseFollow()
        func move(_ x: CGFloat, _ y: CGFloat, _ t: TimeInterval, current: UInt32 = 1) -> UInt32? {
            follow.move(mouse: CGPoint(x: x, y: y), screens: screens, current: current, now: start.addingTimeInterval(t))
        }
        #expect(move(2000, 400, 0) == nil, "the middle of a screen doesn't count")
        #expect(move(2000, -99, 1) == nil, "just arrived")
        #expect(move(2000, -99, 1.1) == nil)
        #expect(move(2010, -100, 1.3) == 2, "rested at the bottom")
        #expect(move(2010, -100, 5, current: 2) == nil, "already there")
        // Going down from the screen above passes its bottom without stopping.
        #expect(move(700, 957, 6) == nil)
        #expect(move(700, 800, 6.1) == nil)
        #expect(move(700, 957, 9) == nil, "leaving starts the wait over")
        #expect(move(700, 957, 9.3) == 3)
    }

    /// Docker Desktop's own 16 and 32 pixel drawings are broken (colored noise).
    @MainActor
    @Test func tinyIconDrawingsAreNeverUsed() throws {
        func drawing(_ side: Int) throws -> NSBitmapImageRep {
            try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                          samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                          colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        }
        let icon = NSImage(size: NSSize(width: 32, height: 32))
        for side in [16, 32, 64, 256] { icon.addRepresentation(try drawing(side)) }
        #expect(DockActions.withoutTinyDrawings(icon).representations.map(\.pixelsWide) == [64, 256])
        #expect(icon.representations.count == 4, "the system's own icon is left alone")
        let onlyTiny = NSImage(size: NSSize(width: 16, height: 16))
        onlyTiny.addRepresentation(try drawing(16))
        #expect(DockActions.withoutTinyDrawings(onlyTiny).representations.count == 1, "a tiny icon is better than none")
        let finder = DockActions.icon(DockLayout.finderPath)
        #expect(!finder.representations.isEmpty && finder.representations.allSatisfy { $0.pixelsWide >= 48 })
    }

    @Test func onlyPartnerLooksNeedThePartner() {
        #expect(!DockTheme.liquidGlass.look.usesPartner)
        #expect(DockTheme.partner.look.usesPartner)
        #expect(DockLook(accent: .partner).usesPartner)
    }

    @Test func resizingStaysInRange() throws {
        #expect(DockLayout.resized(from: 48, dragUp: 20) == 68)
        #expect(DockLayout.resized(from: 48, dragUp: -100) == DockLayout.minIcon)
        #expect(DockLayout.resized(from: 120, dragUp: 50) == DockLayout.maxIcon)
        #expect(DockLayout.stepped(48, by: 1) == 56)
        #expect(DockLayout.stepped(28, by: -1) == DockLayout.minIcon)
        #expect(DockLayout.clampIcon(.nan) == 48)
        let wild = try JSONDecoder().decode(DockPrefs.self, from: Data(#"{"iconSize":500,"widgetWidth":"narrow"}"#.utf8))
        #expect(wild.iconSize == DockLayout.maxIcon)
        #expect(wild.widgetWidth == .narrow)
    }
}

@MainActor
struct PokeDockHubTests {
    @Test func pinningAndUnpinning() {
        let hub = PoketchHub()
        hub.pin("/Applications/Safari.app/")
        hub.pin("/Applications/Mail.app")
        hub.pin(DockLayout.finderPath)
        #expect(hub.pinnedApps == ["/Applications/Safari.app", "/Applications/Mail.app"], "Finder is always first, never pinned twice")
        hub.pin("/Applications/Mail.app", before: "/Applications/Safari.app")
        #expect(hub.pinnedApps.first == "/Applications/Mail.app")
        hub.nudgePinned("/Applications/Mail.app", by: 1)
        #expect(hub.pinnedApps.last == "/Applications/Mail.app")
        hub.unpin("/Applications/Safari.app")
        #expect(hub.pinnedApps == ["/Applications/Mail.app"])
    }
}

struct RadioRulesTests {
    @Test func frequencyIsStableAndOnTheDial() {
        let a = RadioRules.frequency(for: "Route 119")
        #expect(a == RadioRules.frequency(for: "Route 119"))
        #expect(a >= 87.5 && a <= 108)
        #expect(RadioRules.frequencyLabel(97.25).hasPrefix("FM 97."))
        #expect(RadioRules.dialPosition(87.5) == 0)
        #expect(RadioRules.dialPosition(108) == 1)
        let titles = ["a", "b", "Lo-fi", "Pallet Town", "Route 1", "Cerulean"]
        #expect(Set(titles.map(RadioRules.frequency(for:))).count > 3, "songs land on different stations")
    }

    @Test func channelAndOnAirLine() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let monday = ISO8601DateFormatter().date(from: "2026-11-23T12:00:00Z")!
        let tuesday = ISO8601DateFormatter().date(from: "2026-11-24T12:00:00Z")!
        #expect(RadioRules.channel(on: monday, calendar: cal) == "POKéMON MARCH")
        #expect(RadioRules.channel(on: tuesday, calendar: cal) == "POKéMON LULLABY")
        #expect(RadioRules.onAirLine(partner: "Sceptile", title: "Song", artist: "Band", playing: true)
                == "Band is on the air with Song! Sceptile is dancing.")
        #expect(RadioRules.onAirLine(partner: "Sceptile", title: nil, artist: nil, playing: false).contains("static"))
        #expect(RadioRules.onAirLine(partner: "Sceptile", title: "Song", artist: "", playing: false).contains("paused"))
    }
}

struct ClaudeWeeklyTests {
    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }
    private func at(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }
    private func e(_ s: String, _ t: Int, _ k: String, model: String = "OPUS") -> ClaudeUsageEntry {
        ClaudeUsageEntry(date: at(s), tokens: t, key: k, model: model, project: "app")
    }

    @Test func weekBoundsFollowYourResetOrRoll() {
        // Tuesday 2026-11-24 12:00 UTC; reset Thursdays 10:00 → week began Thu 11-19 10:00.
        let now = at("2026-11-24T12:00:00Z")
        let b = ClaudeUsageRules.weekBounds(now: now, reset: ClaudeWeeklyReset(weekday: 5, hour: 10), calendar: utc)
        #expect(b.start == at("2026-11-19T10:00:00Z"))
        #expect(b.end == at("2026-11-26T10:00:00Z"))
        let rolling = ClaudeUsageRules.weekBounds(now: now, reset: nil, calendar: utc)
        #expect(rolling.start == at("2026-11-17T12:00:00Z") && rolling.end == nil)
        let bad = ClaudeUsageRules.weekBounds(now: now, reset: ClaudeWeeklyReset(weekday: 9, hour: 10), calendar: utc)
        #expect(bad.end == nil)
    }

    @Test func weeklyPPBestWeekAndPace() {
        let entries = [
            e("2026-11-05T10:00:00Z", 4_000, "a"),                  // two weeks back
            e("2026-11-13T10:00:00Z", 6_000, "b"),                  // last week (best)
            e("2026-11-20T10:00:00Z", 1_000, "c"),                  // this week
            e("2026-11-24T09:00:00Z", 2_000, "d", model: "HAIKU"),  // this week
        ]
        let now = at("2026-11-24T12:00:00Z")
        let reset = ClaudeWeeklyReset(weekday: 5, hour: 10)
        let s = ClaudeUsageRules.summarize(entries, now: now, calendar: utc, weeklyReset: reset)
        let w = s.weekly
        #expect(w.used == 3_000 && w.messages == 2)
        #expect(w.best == 6_000 && w.fullPP == 6_000 && w.ppLeft == 0.5)
        #expect(w.byModel.first?.name == "HAIKU")
        // 3000 over 122 hours → 3000 more takes another 122 h: past the Thursday reset.
        #expect(w.runsOutAt == nil)
        let tight = ClaudeUsageRules.summarize(entries, now: now, calendar: utc, weeklyReset: reset, weeklyBudget: 3_500)
        #expect(tight.weekly.fullPP == 3_500)
        #expect(tight.weekly.runsOutAt != nil && tight.weekly.runsOutAt! < at("2026-11-26T10:00:00Z"))
        let spent = ClaudeUsageRules.summarize(entries, now: now, calendar: utc, weeklyReset: reset, weeklyBudget: 2_000)
        #expect(spent.weekly.ppLeft == 0 && spent.weekly.runsOutAt == now)
    }

    @Test func weeklySettingsDecodeTolerantly() throws {
        let s = try JSONDecoder().decode(PoketchState.self, from: Data(#"{"claudeWeeklyReset":{"weekday":5,"hour":10},"claudeSession":"hide"}"#.utf8))
        #expect(s.claudeWeeklyReset == ClaudeWeeklyReset(weekday: 5, hour: 10))
        #expect(s.claudeSession == .hide)
        #expect(s.claudeWeeklyBudget == nil)
        #expect(ClaudeUsageRules.weekdayNames.count == 7)
    }
}

struct ClaudePlanTests {
    @Test func planFromTierDecidesTheSessionLine() {
        #expect(ClaudePlan.from(tier: "default_claude_max_20x") == .max20x)
        #expect(ClaudePlan.from(tier: "default_claude_max_5x") == .max5x)
        #expect(ClaudePlan.from(tier: "default_claude_pro") == .pro)
        #expect(ClaudePlan.from(tier: nil, billing: "stripe_subscription") == .unknown)
        #expect(!ClaudePlan.max20x.hasSessionLimit)
        #expect(ClaudePlan.pro.hasSessionLimit && ClaudePlan.unknown.hasSessionLimit)
        #expect(!ClaudeSessionLine.auto.shows(for: .max20x))
        #expect(ClaudeSessionLine.auto.shows(for: .max5x))
        #expect(ClaudeSessionLine.show.shows(for: .max20x))
        #expect(!ClaudeSessionLine.hide.shows(for: .pro))
    }
}

struct RouteWalkTests {
    @Test func pingPongAndWatts() {
        #expect(RouteWalk.position(phase: 0).x == 0 && RouteWalk.position(phase: 0).headingRight)
        #expect(RouteWalk.position(phase: 0.25).x == 0.5)
        #expect(RouteWalk.position(phase: 0.75).x == 0.5 && !RouteWalk.position(phase: 0.75).headingRight)
        #expect(RouteWalk.position(phase: -0.25).x == 0.5, "followers with a negative phase still walk the route")
        #expect(RouteWalk.watts(steps: 5_222) == 261)
        #expect(RouteWalk.watts(steps: -3) == 0)
    }
}

@MainActor
struct NowPlayingGapTests {
    /// Skipping a song: the player briefly reports nothing playing. The track
    /// must stay (no collapse to the home menu and back) until the next arrives.
    @Test func trackSurvivesTheGapBetweenSongs() {
        let service = NowPlayingService()
        service.applyInfo(["title": "SPIN", "artist": "Kroi", "duration": 200.0, "elapsed": 10.0, "rate": 1.0])
        #expect(service.track?.title == "SPIN")
        service.applyInfo([:])
        #expect(service.track?.title == "SPIN", "kept through the gap")
        service.applyInfo(["title": "Next", "artist": "Kroi", "duration": 180.0, "elapsed": 0.0, "rate": 1.0])
        #expect(service.track?.title == "Next")
        #expect(NowPlayingService.stoppedGrace > 0.5 && NowPlayingService.stoppedGrace < 5)
    }
}

/// Reading Claude's logs: only what's new, and always the same answer as reading it all.
struct ClaudeUsageReaderTests {
    private let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("pokenotch-claude-\(UUID().uuidString)", isDirectory: true)
    private let longAgo = Date(timeIntervalSince1970: 0)

    private func line(_ n: Int, padding: Int = 0) -> String {
        #"{"timestamp":"2026-11-24T10:00:00Z","cwd":"/x/app","pad":"\#(String(repeating: "é", count: padding))","requestId":"r\#(n)","message":{"id":"m\#(n)","model":"claude-opus-5-5","usage":{"input_tokens":\#(n),"output_tokens":1}}}"#
    }

    private func write(_ text: String, to name: String = "a.jsonl", at seconds: Double) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        if let handle = try? FileHandle(forWritingTo: url) {
            try handle.truncate(atOffset: 0)
            try handle.write(contentsOf: Data(text.utf8))
            try handle.close()
        } else {
            try Data(text.utf8).write(to: url)
        }
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: seconds)], ofItemAtPath: url.path)
    }

    private func keys(_ reader: ClaudeUsageReader) -> [String]? {
        reader.entries(since: longAgo)?.map(\.key)
    }

    @Test func readsOnlyWhatIsNew() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let reader = ClaudeUsageReader(roots: [folder])
        var text = (1...50).map { line($0) }.joined(separator: "\n") + "\n"
        try write(text, at: 1000)
        #expect(keys(reader)?.count == 50)
        let first = reader.bytesRead
        #expect(first == UInt64(text.utf8.count))

        // Nothing changed: nothing is read.
        #expect(keys(reader)?.count == 50 && reader.bytesRead == first)

        let added = line(51) + "\n"
        text += added
        try write(text, at: 1001)
        #expect(keys(reader)?.last == "m51:r51" && keys(reader)?.count == 51)
        #expect(reader.bytesRead - first == UInt64(added.utf8.count))
    }

    @Test func aLineWrittenInTwoPartsCountsOnce() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let reader = ClaudeUsageReader(roots: [folder])
        let second = line(2)
        try write(line(1) + "\n" + second.prefix(40), at: 1000)
        #expect(keys(reader) == ["m1:r1"])
        // Whole, but with no line break yet: counts already, and not twice later.
        try write(line(1) + "\n" + second, at: 1001)
        #expect(keys(reader) == ["m1:r1", "m2:r2"])
        try write(line(1) + "\n" + second + "\n" + line(3) + "\n", at: 1002)
        #expect(keys(reader) == ["m1:r1", "m2:r2", "m3:r3"])
    }

    @Test func aRewrittenLogIsReadAgain() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let reader = ClaudeUsageReader(roots: [folder])
        try write((1...5).map { line($0) }.joined(separator: "\n") + "\n", at: 1000)
        #expect(keys(reader)?.count == 5)
        // Shorter.
        try write(line(7) + "\n", at: 1001)
        #expect(keys(reader) == ["m7:r7"])
        // Longer, but not the same start.
        try write((11...20).map { line($0) }.joined(separator: "\n") + "\n", at: 1002)
        #expect(keys(reader)?.count == 10 && keys(reader)?.first == "m11:r11")
        // Same size, other lines.
        try write((21...30).map { line($0) }.joined(separator: "\n") + "\n", at: 1003)
        #expect(keys(reader)?.count == 10 && keys(reader)?.first == "m21:r21")
    }

    @Test func longLinesAndBadLinesDontStopIt() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let reader = ClaudeUsageReader(roots: [folder])
        // A line of several pieces, an empty one, one that isn't JSON, and Windows line breaks.
        let text = line(1) + "\n\n" + line(2, padding: 1_500_000) + "\nnot json \"usage\"\n" + line(3) + "\r\n" + line(4)
        try write(text, at: 1000)
        #expect(keys(reader) == ["m1:r1", "m2:r2", "m3:r3", "m4:r4"])
        // A deleted log stops counting; no folder at all = nil.
        try FileManager.default.removeItem(at: folder.appendingPathComponent("a.jsonl"))
        #expect(keys(reader) == [])
        try FileManager.default.removeItem(at: folder)
        #expect(keys(reader) == nil)
    }
}
