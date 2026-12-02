//
//  PoketchServices.swift
//  PokeNotch
//
//  The outside world for the Pokétch: weather (Open-Meteo, city chosen by you),
//  Claude usage (Claude Code's local logs, read on this Mac only), GitHub pull
//  requests (your existing token), Shortcuts, Reminders, folders and the
//  pasteboard. Each one is used only while its app is open.
//

import AppKit
import EventKit
import Foundation

// MARK: - Weather

nonisolated enum PoketchWeatherService {
    static func place(named city: String) async -> WeatherPlace? {
        var comps = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")
        comps?.queryItems = [URLQueryItem(name: "name", value: city), URLQueryItem(name: "count", value: "1"),
                             URLQueryItem(name: "language", value: "en"), URLQueryItem(name: "format", value: "json")]
        guard let url = comps?.url, let data = try? await fetch(url) else { return nil }
        return WeatherPlace.parse(geocoding: data)
    }

    static func report(for place: WeatherPlace, now: Date = Date()) async -> WeatherReport? {
        var comps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        comps?.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", place.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", place.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,weather_code,is_day,wind_speed_10m"),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "4"),
        ]
        guard let url = comps?.url, let data = try? await fetch(url) else { return nil }
        return WeatherReport.parse(openMeteo: data, city: place.name, now: now)
    }

    private static func fetch(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("PokeNotch", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}

// MARK: - Claude usage

nonisolated final class ClaudeUsageReader: @unchecked Sendable {
    static let shared = ClaudeUsageReader()

    /// What was already read of each log. Logs only grow at the end and reach hundreds
    /// of MB, so a log that grew is read from where the last reading stopped.
    private var cache: [String: Log] = [:]
    private let lock = NSLock()
    private let roots: [URL]
    /// Bytes read from disk so far (for tests).
    private(set) var bytesRead: UInt64 = 0

    init(roots: [URL] = ClaudeUsageReader.logRoots) {
        self.roots = roots
    }

    private struct Log {
        var modified: Date
        var size: Int
        /// Where the next reading starts: right after the last whole line.
        var offset: UInt64 = 0
        /// The bytes right before `offset`: if they changed, the log was rewritten.
        var mark = Data()
        /// From the whole lines, and from a last line that has no line break yet.
        var entries: [ClaudeUsageEntry] = []
        var lastLine: ClaudeUsageEntry?

        var all: [ClaudeUsageEntry] { lastLine.map { entries + [$0] } ?? entries }
    }

    /// Where Claude Code keeps its session logs.
    static var logRoots: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [home.appendingPathComponent(".claude/projects"),
                home.appendingPathComponent(".config/claude/projects")]
    }

    /// Reads the logs touched in the last `days` days (the open window, earlier
    /// windows for "full PP", and four weeks for the week chart). nil = no logs.
    func summary(now: Date = Date(), days: Int = 29, budget: Int? = nil, weeklyReset: ClaudeWeeklyReset? = nil,
                 weeklyBudget: Int? = nil) -> ClaudeUsageSummary? {
        lock.lock()
        defer { lock.unlock() }
        let cutoff = now.addingTimeInterval(-Double(days) * 86_400)
        guard let entries = entries(since: cutoff) else { return nil }
        var summary = ClaudeUsageRules.summarize(entries.filter { $0.date >= cutoff }, now: now, budget: budget,
                                                 weeklyReset: weeklyReset, weeklyBudget: weeklyBudget)
        summary.plan = Self.plan()
        return summary
    }

    /// Every entry of the logs touched since `cutoff` (nil = no logs folder).
    func entries(since cutoff: Date) -> [ClaudeUsageEntry]? {
        let fm = FileManager.default
        var entries: [ClaudeUsageEntry] = []
        var foundRoot = false
        var touched = Set<String>()
        for root in roots where fm.fileExists(atPath: root.path) {
            foundRoot = true
            let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
            guard let walker = fm.enumerator(at: root, includingPropertiesForKeys: keys,
                                             options: [.skipsHiddenFiles]) else { continue }
            for case let url as URL in walker where url.pathExtension == "jsonl" {
                let values = try? url.resourceValues(forKeys: Set(keys))
                guard let modified = values?.contentModificationDate, modified >= cutoff else { continue }
                let size = values?.fileSize ?? 0
                touched.insert(url.path)
                let known = cache[url.path]
                if let known, known.modified == modified, known.size == size {
                    entries += known.all
                    continue
                }
                guard let log = read(url, modified: modified, size: size, known: known) else { continue }
                cache[url.path] = log
                entries += log.all
            }
        }
        cache = cache.filter { touched.contains($0.key) }
        return foundRoot ? entries : nil
    }

    private static let chunkSize = 1 << 20
    private static let markSize: UInt64 = 64
    private static let usageKey = Array("\"usage\"".utf8)

    /// Reads what's new in a log, a piece at a time (never the whole file in memory).
    /// Starts over when the log isn't the one we knew with more lines at the end.
    private func read(_ url: URL, modified: Date, size: Int, known: Log?) -> Log? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        do {
            var log = Log(modified: modified, size: size)
            if let known, size > known.size, try Self.mark(handle, before: known.offset) == known.mark {
                log.offset = known.offset
                log.entries = known.entries
            }
            try handle.seek(toOffset: log.offset)
            // The line whose end isn't in the pieces read so far.
            var open = Data()
            var atEnd = false
            while !atEnd {
                try autoreleasepool {
                    guard let chunk = try handle.read(upToCount: Self.chunkSize), !chunk.isEmpty else {
                        atEnd = true
                        return
                    }
                    bytesRead += UInt64(chunk.count)
                    chunk.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
                        guard let base = bytes.baseAddress else { return }
                        var start = 0
                        while start < bytes.count, let lineBreak = memchr(base + start, 0x0A, bytes.count - start) {
                            let end = base.distance(to: UnsafeRawPointer(lineBreak))
                            var length = end - start
                            var entry: ClaudeUsageEntry?
                            if open.isEmpty {
                                entry = Self.entry(UnsafeRawBufferPointer(rebasing: bytes[start..<end]))
                            } else {
                                open.append(contentsOf: bytes[start..<end])
                                length = open.count
                                entry = open.withUnsafeBytes(Self.entry)
                                open = Data()
                            }
                            if let entry { log.entries.append(entry) }
                            log.offset += UInt64(length) + 1
                            start = end + 1
                        }
                        if start < bytes.count { open.append(contentsOf: bytes[start...]) }
                    }
                }
            }
            log.lastLine = open.withUnsafeBytes(Self.entry)
            log.mark = try Self.mark(handle, before: log.offset)
            return log
        } catch {
            return nil
        }
    }

    /// The last bytes before `offset`.
    private static func mark(_ handle: FileHandle, before offset: UInt64) throws -> Data {
        let length = min(markSize, offset)
        guard length > 0 else { return Data() }
        try handle.seek(toOffset: offset - length)
        return try handle.read(upToCount: Int(length)) ?? Data()
    }

    private static func entry(_ line: UnsafeRawBufferPointer) -> ClaudeUsageEntry? {
        guard let base = line.baseAddress,
              memmem(base, line.count, usageKey, usageKey.count) != nil,
              let text = String(bytes: line, encoding: .utf8) else { return nil }
        return ClaudeUsageRules.entry(fromLine: text[...])
    }

    /// The plan from Claude Code's account info in ~/.claude.json: only the
    /// rate-limit tier and billing type are read (no tokens, no personal fields).
    static func plan() -> ClaudePlan {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude.json")
        guard let data = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let account = obj["oauthAccount"] as? [String: Any] else { return .unknown }
        let tier = (account["userRateLimitTier"] as? String) ?? (account["organizationRateLimitTier"] as? String)
        return ClaudePlan.from(tier: tier, billing: account["billingType"] as? String)
    }
}

// MARK: - GitHub

nonisolated enum PoketchGitHub {
    /// Pull requests waiting for your review, yours with check status, and this
    /// year's contributions. Uses the token you connected in Settings.
    static func board(token: String, username: String, now: Date = Date()) async -> GitHubBoard? {
        guard !token.isEmpty, !username.isEmpty else { return nil }
        async let waitingData = get("/search/issues", query: "is:pr is:open archived:false review-requested:\(username)", token: token)
        async let mineData = get("/search/issues", query: "is:pr is:open archived:false author:\(username)", token: token)
        let waiting = (try? await waitingData).map(GitHubBoard.rows(fromSearch:)) ?? []
        var mine = (try? await mineData).map(GitHubBoard.rows(fromSearch:)) ?? []
        for i in mine.indices.prefix(5) {
            mine[i].checks = await checks(for: mine[i], token: token)
        }
        let year = Calendar.current.component(.year, from: now)
        let contributions = await contributions(token: token, year: year)
        return GitHubBoard(waiting: Array(waiting.prefix(8)), mine: Array(mine.prefix(8)),
                           contributions: contributions, fetchedAt: now)
    }

    private static func checks(for pr: PullRequestRow, token: String) async -> CheckState {
        guard !pr.repo.isEmpty,
              let prData = try? await get("/repos/\(pr.repo)/pulls/\(pr.number)", token: token),
              let obj = try? JSONSerialization.jsonObject(with: prData) as? [String: Any],
              let sha = (obj["head"] as? [String: Any])?["sha"] as? String else { return .none }
        async let runsData = get("/repos/\(pr.repo)/commits/\(sha)/check-runs", token: token, extra: "per_page=50")
        async let statusData = get("/repos/\(pr.repo)/commits/\(sha)/status", token: token)
        var conclusions: [String?] = []
        if let data = try? await runsData,
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let runs = obj["check_runs"] as? [[String: Any]] {
            conclusions = runs.map { $0["conclusion"] as? String }
        }
        var state: String?
        if let data = try? await statusData,
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           ((obj["total_count"] as? NSNumber)?.intValue ?? 0) > 0 {
            state = obj["state"] as? String
        }
        return CheckState.rollup(checkConclusions: conclusions, statusState: state)
    }

    private static func contributions(token: String, year: Int) async -> Int? {
        guard let url = URL(string: "https://api.github.com/graphql") else { return nil }
        let query = "query { viewer { contributionsCollection(from: \"\(year)-01-01T00:00:00Z\") { contributionCalendar { totalContributions } } } }"
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("PokeNotch", forHTTPHeaderField: "User-Agent")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["query": query])
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return GitHubBoard.contributions(fromGraphQL: data)
    }

    private static func get(_ path: String, query: String? = nil, token: String, extra: String? = nil) async throws -> Data {
        var comps = URLComponents(string: "https://api.github.com" + path)
        var items: [URLQueryItem] = []
        if let query { items += [URLQueryItem(name: "q", value: query), URLQueryItem(name: "per_page", value: "20")] }
        if let extra, let eq = extra.firstIndex(of: "=") {
            items.append(URLQueryItem(name: String(extra[..<eq]), value: String(extra[extra.index(after: eq)...])))
        }
        if !items.isEmpty { comps?.queryItems = items }
        guard let url = comps?.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("PokeNotch", forHTTPHeaderField: "User-Agent")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}

// MARK: - Shortcuts (field moves)

nonisolated enum ShortcutsRunner {
    static let tool = "/usr/bin/shortcuts"

    static func list() async -> [String] {
        guard let output = await run([tool, "list"]) else { return [] }
        return output.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// Runs a shortcut; true when it finished without error.
    @discardableResult
    static func run(shortcut name: String) async -> Bool {
        await run([tool, "run", name]) != nil
    }

    private static func run(_ args: [String]) async -> String? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: args[0])
                process.arguments = Array(args.dropFirst())
                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = FileHandle.nullDevice
                do {
                    try process.run()
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    continuation.resume(returning: process.terminationStatus == 0 ? String(data: data, encoding: .utf8) ?? "" : nil)
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}

// MARK: - Reminders (quests)

nonisolated struct QuestItem: Sendable, Equatable, Identifiable {
    var id: String
    var title: String
    var due: Date?
    var list: String
}

@MainActor
final class RemindersBridge {
    private let store = EKEventStore()

    var status: EKAuthorizationStatus { EKEventStore.authorizationStatus(for: .reminder) }
    var hasAccess: Bool { status == .fullAccess }

    func requestAccess() async -> Bool {
        (try? await store.requestFullAccessToReminders()) ?? false
    }

    /// Incomplete reminders, due first (undated last).
    func openQuests(limit: Int = 12) async -> [QuestItem] {
        guard hasAccess else { return [] }
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        let store = store
        let items: [QuestItem] = await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { reminders in
                let mapped = (reminders ?? []).map { r in
                    QuestItem(id: r.calendarItemIdentifier, title: r.title ?? "Untitled",
                              due: r.dueDateComponents?.date, list: r.calendar?.title ?? "")
                }
                continuation.resume(returning: mapped)
            }
        }
        return Array(items.sorted { a, b in
            switch (a.due, b.due) {
            case let (x?, y?): return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.title < b.title
            }
        }.prefix(limit))
    }

    func complete(_ id: String) -> Bool {
        guard let reminder = store.calendarItem(withIdentifier: id) as? EKReminder else { return false }
        reminder.isCompleted = true
        return (try? store.save(reminder, commit: true)) != nil
    }

    func add(title: String) -> Bool {
        guard let calendar = store.defaultCalendarForNewReminders() else { return false }
        let reminder = EKReminder(eventStore: store)
        reminder.title = title
        reminder.calendar = calendar
        return (try? store.save(reminder, commit: true)) != nil
    }
}

// MARK: - Folders (Dowsing, Snap)

nonisolated enum FolderScanner {
    static var downloads: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
    }

    /// Where macOS saves screenshots (the user's choice, else the Desktop).
    static var screenshotsFolder: URL {
        if let custom = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location"), !custom.isEmpty {
            let path = (custom as NSString).expandingTildeInPath
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue {
                return URL(fileURLWithPath: path)
            }
        }
        return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
    }

    static func files(in folder: URL, filter: (String) -> Bool = FileRules.isListable) -> [PoketchFile] {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey, .addedToDirectoryDateKey]
        guard let urls = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys,
                                                                       options: [.skipsHiddenFiles]) else { return [] }
        return urls.compactMap { url in
            guard filter(url.lastPathComponent) else { return nil }
            let v = try? url.resourceValues(forKeys: Set(keys))
            let date = v?.addedToDirectoryDate ?? v?.contentModificationDate ?? .distantPast
            return PoketchFile(url: url, modified: date, size: Int64(v?.fileSize ?? 0))
        }
    }
}

// MARK: - Pasteboard (Copycat)

@MainActor
enum PasteboardReader {
    /// Password managers mark secrets; those are never recorded.
    private static let skipped: Set<String> = ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType",
                                               "org.nspasteboard.AutoGeneratedType", "com.agilebits.onepassword"]

    static func current(now: Date) -> ClipItem? {
        let pb = NSPasteboard.general
        let types = Set((pb.types ?? []).map(\.rawValue))
        guard types.isDisjoint(with: skipped) else { return nil }
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            return ClipItem(kind: .file, text: urls.map(\.path).joined(separator: "\n"), copiedAt: now)
        }
        if let text = pb.string(forType: .string), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return ClipItem(kind: .text, text: String(text.prefix(20_000)), copiedAt: now)
        }
        if let image = NSImage(pasteboard: pb), let png = image.pngThumbnail(maxSide: 360) {
            return ClipItem(kind: .image, text: "", image: png, copiedAt: now)
        }
        return nil
    }

    static func write(_ item: ClipItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        switch item.kind {
        case .text: pb.setString(item.text, forType: .string)
        case .file: pb.writeObjects(item.text.split(separator: "\n").map { URL(fileURLWithPath: String($0)) as NSURL })
        case .image: if let data = item.image, let image = NSImage(data: data) { pb.writeObjects([image]) }
        }
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

extension NSImage {
    /// A small PNG copy (clipboard previews).
    nonisolated func pngThumbnail(maxSide: CGFloat) -> Data? {
        let scale = min(1, maxSide / max(size.width, size.height, 1))
        let target = NSSize(width: max(1, size.width * scale), height: max(1, size.height * scale))
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(target.width), pixelsHigh: Int(target.height),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw(in: NSRect(origin: .zero, size: target), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}

// MARK: - Hypnosis (keyboard & mouse lock)

/// Swallows keyboard, mouse and trackpad input for a short while so you can wipe
/// them. Safe by design: it always wakes on its own after `seconds`, pressing Esc
/// three times wakes it early, and macOS disabling the tap wakes it too.
@MainActor
final class InputLock {
    private(set) var isLocked = false
    private(set) var endsAt: Date?
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var timer: Timer?
    private var escPresses: [Date] = []
    var onChange: (() -> Void)?

    static var hasAccessibility: Bool { AXIsProcessTrusted() }

    static func askForAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    func lock(seconds: Int) -> Bool {
        guard !isLocked, !AppRuntime.isRunningTests, Self.hasAccessibility else { return false }
        let types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged, .leftMouseDown, .leftMouseUp, .rightMouseDown,
                                    .rightMouseUp, .otherMouseDown, .otherMouseUp, .scrollWheel, .leftMouseDragged,
                                    .rightMouseDragged, .otherMouseDragged, .mouseMoved]
        var mask: CGEventMask = 0
        for type in types { mask |= CGEventMask(1) << CGEventMask(type.rawValue) }
        // NX_SYSDEFINED (media/brightness keys).
        mask |= CGEventMask(1) << 14
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: mask, callback: { proxy, type, event, refcon in inputLockCallback(proxy: proxy, type: type, event: event, refcon: refcon) }, userInfo: refcon) else {
            return false
        }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        isLocked = true
        let clamped = min(120, max(10, seconds))
        endsAt = Date().addingTimeInterval(TimeInterval(clamped))
        escPresses = []
        timer = Timer.scheduledTimer(withTimeInterval: TimeInterval(clamped), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.unlock() }
        }
        onChange?()
        return true
    }

    func unlock() {
        guard isLocked else { return }
        timer?.invalidate()
        timer = nil
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
        isLocked = false
        endsAt = nil
        onChange?()
    }

    /// Called from the tap: true = swallow the event.
    fileprivate func handle(type: CGEventType, event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            unlock()
            return false
        }
        if type == .keyDown, event.getIntegerValueField(.keyboardEventKeycode) == 53 {
            let now = Date()
            escPresses = escPresses.filter { now.timeIntervalSince($0) < 2 } + [now]
            if escPresses.count >= 3 {
                unlock()
                return true
            }
        }
        return true
    }
}

nonisolated private func inputLockCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent,
                               refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let lock = Unmanaged<InputLock>.fromOpaque(refcon).takeUnretainedValue()
    let swallow = MainActor.assumeIsolated { lock.handle(type: type, event: event) }
    return swallow ? nil : Unmanaged.passUnretained(event)
}
