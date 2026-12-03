//
//  PoketchHub.swift
//  PokeNotch
//
//  The Pokétch's brain: holds its saved state (extras.json), samples the Mac
//  while the Pokétch is open, rings timers (with your partner's cry) and runs the
//  apps' actions. One shared instance, attached to the game at launch; before
//  that (tests, previews) it works in memory only.
//

import AppKit
import Combine
import Foundation
import UniformTypeIdentifiers

@MainActor
final class PoketchHub: ObservableObject {
    static let shared = PoketchHub()

    @Published private(set) var state = PoketchState()
    @Published private(set) var system = SystemSnapshot()
    @Published private(set) var claude: ClaudeUsageSummary?
    @Published private(set) var claudeMissing = false
    @Published private(set) var github: GitHubBoard?
    @Published private(set) var githubConnected = false
    @Published private(set) var githubLoading = false
    @Published private(set) var quests: [QuestItem] = []
    @Published private(set) var questsAccess = false
    @Published private(set) var shortcuts: [String] = []
    @Published private(set) var dowsingFiles: [PoketchFile] = []
    @Published private(set) var dowsingNew = 0
    @Published private(set) var snaps: [PoketchFile] = []
    @Published private(set) var clips: [ClipItem] = []
    @Published private(set) var lockEndsAt: Date?
    @Published private(set) var weatherBusy = false
    @Published private(set) var weatherError: String?
    /// The last thing that happened, in the games' voice ("Sceptile used Fly!").
    @Published var message: String?
    /// Bumps when a timer or Pomodoro phase rings.
    @Published private(set) var alarmTick = 0

    private var extras: GameExtrasStore?
    private weak var game: GameStore?
    private let sampler = SystemSampler()
    private var sampleTimer: Timer?
    private var clipTimer: Timer?
    private var alarmTimer: Timer?
    private var lastChangeCount = 0
    private var viewers = 0
    private var lastFetch: [String: Date] = [:]
    private let reminders = RemindersBridge()
    private let inputLock = InputLock()
    /// Previews/snapshots only: keep the sample readings (no sampling, no fetching).
    var frozen = false

    init(state: PoketchState = PoketchState()) {
        self.state = state
        clips = state.clipPins
    }

    /// Hooks the hub to the save and the partner (called once at launch).
    func attach(extras: GameExtrasStore, game: GameStore) {
        self.extras = extras
        self.game = game
        state = extras.state.poketch
        clips = ClipHistory.ordered(state.clipPins)
        inputLock.onChange = { [weak self] in self?.lockEndsAt = self?.inputLock.endsAt }
        scheduleAlarm()
        updateClipboardWatch()
    }

    /// Changes the saved state and writes extras.json. Starts from what the save
    /// holds, so a save import or reset is never overwritten by a stale copy.
    func mutate(_ body: (inout PoketchState) -> Void) {
        var next = extras?.state.poketch ?? state
        body(&next)
        state = next
        extras?.update { $0.poketch = next }
        scheduleAlarm()
    }

    var partnerName: String { game?.activePokemon()?.displayName ?? "Your Pokémon" }

    // MARK: - On screen

    /// The Pokétch tab appeared: start the 2-second system sampling.
    func appear() {
        guard !frozen else { return }
        viewers += 1
        guard sampleTimer == nil else { return }
        sampleNow()
        sampleTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sampleNow() }
        }
    }

    func disappear() {
        viewers = max(0, viewers - 1)
        guard viewers == 0 else { return }
        sampleTimer?.invalidate()
        sampleTimer = nil
    }

    func sampleNow() {
        system = sampler.sample()
    }

    /// Refreshes what the visible apps need (each source has its own pace).
    func refresh(_ apps: [PoketchApp], force: Bool = false) {
        guard !frozen else { return }
        for app in Set(apps) {
            switch app {
            case .weather: refreshWeather(force: force)
            case .claude: refreshClaude(force: force)
            case .github: refreshGitHub(force: force)
            case .quests: refreshQuests(force: force)
            case .fieldMoves: refreshShortcuts(force: force)
            case .dowsing: refreshDowsing(force: force)
            case .snap: refreshSnaps(force: force)
            default: break
            }
        }
    }

    private func due(_ key: String, every seconds: TimeInterval, force: Bool) -> Bool {
        let now = Date()
        if !force, let last = lastFetch[key], now.timeIntervalSince(last) < seconds { return false }
        lastFetch[key] = now
        return true
    }

    // MARK: - Alarms (timer, Pomodoro)

    private func scheduleAlarm() {
        alarmTimer?.invalidate()
        alarmTimer = nil
        let deadlines = [state.timer.endsAt, state.pomodoro.endsAt].compactMap { $0 }
        guard let next = deadlines.min() else { return }
        let delay = max(0.05, next.timeIntervalSinceNow)
        alarmTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.ring() }
        }
    }

    /// Handles whatever finished (also catches up after the Mac slept).
    func ring(now: Date = Date()) {
        var lines: [String] = []
        var changed = false
        var next = extras?.state.poketch ?? state
        if next.timer.isFinished(now: now) {
            next.timer.reset()
            lines.append("Time's up! \(partnerName) is calling you.")
            changed = true
        }
        if let end = next.pomodoro.endsAt, now >= end {
            let finished = next.pomodoro.complete(now: now)
            lines.append(finished == .focus
                         ? "Focus block done! \(partnerName) takes a breather."
                         : "Break's over! Ready for the next focus block?")
            changed = true
        }
        if changed {
            mutate { $0 = next }
            message = lines.joined(separator: " ")
            alarmTick += 1
            game?.playPartnerCry(volume: 0.5)
            if !AppRuntime.isRunningTests { NSSound(named: "Glass")?.play() }
        } else {
            scheduleAlarm()
        }
    }

    // MARK: - Weather

    func setWeatherCity(_ city: String) {
        let trimmed = city.trimmingCharacters(in: .whitespacesAndNewlines)
        mutate {
            $0.weatherCity = trimmed
            $0.weatherPlace = nil
            $0.weatherReport = nil
        }
        refreshWeather(force: true)
    }

    func refreshWeather(force: Bool = false) {
        let city = state.weatherCity
        guard !city.isEmpty, !weatherBusy else { return }
        if !force, let report = state.weatherReport, Date().timeIntervalSince(report.fetchedAt) < 1800 { return }
        guard due("weather", every: 60, force: force) else { return }
        weatherBusy = true
        weatherError = nil
        let known = state.weatherPlace
        Task { [weak self] in
            var place = known
            if place == nil { place = await PoketchWeatherService.place(named: city) }
            let report: WeatherReport? = if let place { await PoketchWeatherService.report(for: place) } else { nil }
            guard let self else { return }
            self.weatherBusy = false
            guard let place else {
                self.weatherError = "Couldn't find \(city) on the map."
                return
            }
            guard let report else {
                self.weatherError = "No signal… the forecast didn't load."
                return
            }
            self.mutate {
                $0.weatherPlace = place
                $0.weatherReport = report
            }
        }
    }

    // MARK: - Claude

    func refreshClaude(force: Bool = false) {
        guard due("claude", every: 120, force: force) else { return }
        let budget = state.claudeBudget
        let weeklyBudget = state.claudeWeeklyBudget
        let reset = state.claudeWeeklyReset
        Task { [weak self] in
            let summary = await Task.detached(priority: .utility) {
                ClaudeUsageReader.shared.summary(budget: budget, weeklyReset: reset, weeklyBudget: weeklyBudget)
            }.value
            self?.claude = summary
            self?.claudeMissing = summary == nil
        }
    }

    func setClaudeBudget(_ tokens: Int?) {
        mutate { $0.claudeBudget = tokens }
        refreshClaude(force: true)
    }

    /// Changes a Claude PP setting (weekly reset, weekly budget, session line) and re-reads.
    func updateClaude(_ body: (inout PoketchState) -> Void) {
        mutate(body)
        refreshClaude(force: true)
    }

    // MARK: - GitHub

    func refreshGitHub(force: Bool = false) {
        let user = game?.xp.gameSettings().githubUsername ?? ""
        Task { [weak self] in
            guard case .found(let token) = await GitHubTokenVault.shared.load(), !user.isEmpty else {
                self?.githubConnected = false
                return
            }
            guard let self else { return }
            self.githubConnected = true
            guard self.due("github", every: 300, force: force) else { return }
            self.githubLoading = true
            let board = await PoketchGitHub.board(token: token, username: user)
            self.githubLoading = false
            if let board { self.github = board }
        }
    }

    // MARK: - Quests (Reminders)

    func refreshQuests(force: Bool = false) {
        questsAccess = reminders.hasAccess
        guard questsAccess, due("quests", every: 30, force: force) else { return }
        Task { [weak self] in
            guard let self else { return }
            self.quests = await self.reminders.openQuests()
        }
    }

    func requestQuestAccess() {
        NSApp.activate(ignoringOtherApps: true)
        Task { [weak self] in
            guard let self else { return }
            _ = await self.reminders.requestAccess()
            self.refreshQuests(force: true)
        }
    }

    func completeQuest(_ quest: QuestItem) {
        guard reminders.complete(quest.id) else { return }
        quests.removeAll { $0.id == quest.id }
        message = "Quest complete: \(quest.title)!"
        game?.playPartnerCry(volume: 0.3)
    }

    func addQuest(_ title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, reminders.add(title: trimmed) else { return }
        refreshQuests(force: true)
    }

    // MARK: - Field moves (Shortcuts)

    func refreshShortcuts(force: Bool = false) {
        guard due("shortcuts", every: 120, force: force) else { return }
        Task { [weak self] in
            let names = await ShortcutsRunner.list()
            self?.shortcuts = names
        }
    }

    func toggleFieldMove(_ name: String) {
        mutate { s in
            if let i = s.fieldMoves.firstIndex(of: name) { s.fieldMoves.remove(at: i) } else { s.fieldMoves.append(name) }
        }
    }

    func useFieldMove(_ name: String) {
        message = "\(partnerName) used \(name)!"
        Task { [weak self] in
            let ok = await ShortcutsRunner.run(shortcut: name)
            guard let self else { return }
            self.message = ok ? "\(self.partnerName) used \(name)! It worked." : "\(name) failed… check the shortcut in Shortcuts."
        }
    }

    // MARK: - Dowsing (files) & Snap (screenshots)

    var dowsingFolderURL: URL {
        state.dowsingFolder.map { URL(fileURLWithPath: $0) } ?? FolderScanner.downloads
    }

    func enableDowsing() {
        mutate { $0.dowsingEnabled = true }
        refreshDowsing(force: true)
    }

    func refreshDowsing(force: Bool = false) {
        guard state.dowsingEnabled, due("dowsing", every: 15, force: force) else { return }
        let folder = dowsingFolderURL
        let seen = state.dowsingSeenAt
        Task { [weak self] in
            let files = await Task.detached(priority: .utility) { FolderScanner.files(in: folder) }.value
            self?.dowsingFiles = FileRules.recent(files, limit: 12)
            self?.dowsingNew = FileRules.newCount(files, seenAt: seen)
        }
    }

    func markDowsingSeen() {
        guard state.dowsingEnabled else { return }
        mutate { $0.dowsingSeenAt = Date() }
        dowsingNew = 0
    }

    func chooseDowsingFolder() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = dowsingFolderURL
        panel.prompt = "Dowse here"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        mutate {
            $0.dowsingFolder = url.path
            $0.dowsingEnabled = true
            $0.dowsingSeenAt = Date()
        }
        refreshDowsing(force: true)
    }

    func enableSnap() {
        mutate { $0.snapEnabled = true }
        refreshSnaps(force: true)
    }

    func refreshSnaps(force: Bool = false) {
        guard state.snapEnabled, due("snap", every: 10, force: force) else { return }
        let folder = FolderScanner.screenshotsFolder
        Task { [weak self] in
            let files = await Task.detached(priority: .utility) {
                FolderScanner.files(in: folder, filter: FileRules.isScreenshot)
            }.value
            self?.snaps = FileRules.recent(files, limit: 9)
        }
    }

    // MARK: - Item Storage (shelf) & Link Trade (AirDrop)

    func addToStorage(_ urls: [URL]) {
        let paths = urls.filter { $0.isFileURL }.map(\.path)
        guard !paths.isEmpty else { return }
        mutate { s in
            for path in paths where !s.storage.contains(path) { s.storage.append(path) }
            if s.storage.count > 30 { s.storage.removeFirst(s.storage.count - 30) }
        }
        message = paths.count == 1
            ? "\((paths[0] as NSString).lastPathComponent) was put in Item Storage."
            : "\(paths.count) items were put in Item Storage."
    }

    func removeFromStorage(_ path: String) {
        mutate { $0.storage.removeAll { $0 == path } }
    }

    /// Drops entries whose files were moved or deleted.
    func pruneStorage() {
        let alive = state.storage.filter { FileManager.default.fileExists(atPath: $0) }
        if alive != state.storage { mutate { $0.storage = alive } }
    }

    func pickFiles(prompt: String) -> [URL] {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.prompt = prompt
        return panel.runModal() == .OK ? panel.urls : []
    }

    func trade(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: urls) else {
            message = "AirDrop isn't available right now."
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        service.perform(withItems: urls)
        message = "\(partnerName) is trading \(urls.count == 1 ? urls[0].lastPathComponent : "\(urls.count) files")…"
    }

    // MARK: - Copycat (clipboard)

    func setCopycat(_ on: Bool) {
        mutate { $0.copycatEnabled = on }
        updateClipboardWatch()
    }

    private func updateClipboardWatch() {
        clipTimer?.invalidate()
        clipTimer = nil
        guard state.copycatEnabled, !AppRuntime.isRunningTests else { return }
        lastChangeCount = NSPasteboard.general.changeCount
        clipTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pollPasteboard() }
        }
    }

    private func pollPasteboard() {
        let count = NSPasteboard.general.changeCount
        guard count != lastChangeCount else { return }
        lastChangeCount = count
        guard let item = PasteboardReader.current(now: Date()) else { return }
        clips = ClipHistory.inserting(item, into: clips)
    }

    func copyBack(_ item: ClipItem) {
        PasteboardReader.write(item)
        lastChangeCount = NSPasteboard.general.changeCount
        var fresh = item
        fresh.copiedAt = Date()
        clips = ClipHistory.inserting(fresh, into: clips)
        message = "Copycat copied it again!"
    }

    func togglePin(_ item: ClipItem) {
        guard let i = clips.firstIndex(where: { $0.id == item.id }) else { return }
        clips[i].pinned.toggle()
        clips = ClipHistory.ordered(clips)
        savePins()
    }

    func removeClip(_ item: ClipItem) {
        clips.removeAll { $0.id == item.id }
        savePins()
    }

    func clearClips() {
        clips = clips.filter(\.pinned)
    }

    private func savePins() {
        // Images live in memory only (never in the save file).
        let pins = clips.filter { $0.pinned && $0.kind != .image }
        mutate { $0.clipPins = pins }
    }

    // MARK: - Sketch (color picker)

    func sampleColor() {
        NSColorSampler().show { [weak self] color in
            guard let color, let rgb = color.usingColorSpace(.sRGB) else { return }
            let hex = ColorHex.string(r: rgb.redComponent, g: rgb.greenComponent, b: rgb.blueComponent)
            MainActor.assumeIsolated {
                guard let self else { return }
                PasteboardReader.copy(hex)
                self.mutate { $0.colors = ColorHex.remembering(hex, in: $0.colors) }
                self.message = "Sketched \(hex)! The code was copied."
            }
        }
    }

    func copyColor(_ hex: String) {
        PasteboardReader.copy(hex)
        mutate { $0.colors = ColorHex.remembering(hex, in: $0.colors) }
        message = "Copied \(hex)."
    }

    // MARK: - Emotes

    func copyEmote(_ emote: Emote) {
        PasteboardReader.copy(emote.emoji(skinTone: state.skinTone))
        mutate { $0.emoteUses[emote.rawValue, default: 0] += 1 }
        message = "Copied the \(emote.name.lowercased()) emote. Paste it anywhere!"
    }

    func openCharacterViewer() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontCharacterPalette(nil)
    }

    // MARK: - Fresh Water

    func drink(_ delta: Int = 1, now: Date = Date()) {
        let key = DayKey.string(for: now)
        var reachedGoal = false
        mutate { s in
            let before = s.water[key] ?? 0
            let after = max(0, min(40, before + delta))
            s.water[key] = after
            s.water = WaterRules.pruned(s.water, now: now)
            reachedGoal = before < s.waterGoal && after >= s.waterGoal
        }
        if delta > 0 {
            message = reachedGoal
                ? "Goal reached! \(partnerName) is fully refreshed."
                : "\(partnerName) drank some Fresh Water. HP restored!"
            if reachedGoal { game?.playPartnerCry(volume: 0.35) }
        }
    }

    // MARK: - Hypnosis (keyboard lock)

    var hasAccessibility: Bool { InputLock.hasAccessibility }

    func hypnotize() {
        if !InputLock.hasAccessibility {
            NSApp.activate(ignoringOtherApps: true)
            InputLock.askForAccessibility()
            message = "Allow PokeNotch under Accessibility, then try again."
            return
        }
        if inputLock.lock(seconds: state.lockSeconds) {
            message = "\(partnerName) used Hypnosis! The keyboard and mouse fell asleep."
        } else {
            message = "Hypnosis failed…"
        }
    }

    func wakeInput() {
        inputLock.unlock()
        message = "The keyboard and mouse woke up!"
    }

    // MARK: - App Bag & Fly

    func launch(appAt path: String) {
        let url = URL(fileURLWithPath: path)
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
    }

    func pickApps() -> [String] {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Put in Bag"
        return panel.runModal() == .OK ? panel.urls.map(\.path) : []
    }

    func fly(to destination: FlyDestination) {
        guard let url = FlyDestination.normalizedURL(destination.url) else { return }
        NSWorkspace.shared.open(url)
        message = "\(partnerName) used Fly! Off to \(destination.title)."
    }
}

#if DEBUG
extension PoketchHub {
    /// Previews only: pretend the Mac is this busy.
    func loadPreviewCPU(_ cpu: Double) {
        system.cpu = cpu
    }

    /// Fills the live (non-saved) readings with sample data for previews and
    /// snapshot reviews. Never called by the app.
    func loadPreviewData(now: Date = Date(), claude realClaude: ClaudeUsageSummary? = nil) {
        var snap = sampler.sample()
        snap.cpu = 0.34
        snap.cpuHistory = (0..<30).map { 0.15 + 0.5 * abs(sin(Double($0) / 4)) }
        snap.downPerSecond = 2_400_000
        snap.upPerSecond = 180_000
        system = snap
        clips = [
            ClipItem(kind: .text, text: "git commit -m \"feat: Pokétch\"", copiedAt: now.addingTimeInterval(-40), pinned: true),
            ClipItem(kind: .text, text: "https://pokeapi.co/api/v2/pokemon/254", copiedAt: now.addingTimeInterval(-300)),
            ClipItem(kind: .file, text: "/Users/ash/Desktop/route-119.png", copiedAt: now.addingTimeInterval(-900)),
        ]
        quests = [
            QuestItem(id: "1", title: "Review the raid PR", due: now.addingTimeInterval(3600), list: "Work"),
            QuestItem(id: "2", title: "Buy Potions", due: now.addingTimeInterval(-3600), list: "Home"),
            QuestItem(id: "3", title: "Call Professor Birch", due: nil, list: "Home"),
        ]
        questsAccess = true
        github = GitHubBoard(
            waiting: [PullRequestRow(id: 1, number: 88, title: "Fix gym badge order", repo: "kanto/league", url: nil, author: "misty"),
                      PullRequestRow(id: 2, number: 12, title: "Add Hoenn weather", repo: "hoenn/route", url: nil, author: "brendan")],
            mine: [PullRequestRow(id: 3, number: 7, title: "Pokétch widgets", repo: "me/poke-notch", url: nil, author: "me", checks: .passing),
                   PullRequestRow(id: 4, number: 9, title: "Poké Ball animation", repo: "me/poke-notch", url: nil, author: "me", checks: .failing),
                   PullRequestRow(id: 5, number: 10, title: "Regional forms", repo: "me/poke-notch", url: nil, author: "me", checks: .pending)],
            contributions: 1284, fetchedAt: now)
        githubConnected = true
        claude = realClaude ?? ClaudeUsageSummary(used: 1_820_000, resetsAt: now.addingTimeInterval(2 * 3600 + 900), bestWindow: 4_100_000, windowCount: 9)
        shortcuts = ["Morning Routine", "Focus Mode", "Open Workspace", "Resize Windows", "Log Water"]
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        dowsingFiles = [
            PoketchFile(url: URL(fileURLWithPath: home + "/Downloads/badge-case.zip"), modified: now.addingTimeInterval(-120), size: 1_200_000),
            PoketchFile(url: URL(fileURLWithPath: home + "/Downloads/invoice-november.pdf"), modified: now.addingTimeInterval(-7200), size: 80_000),
            PoketchFile(url: URL(fileURLWithPath: home + "/Downloads/team-photo.jpg"), modified: now.addingTimeInterval(-90_000), size: 3_000_000),
        ]
        dowsingNew = 1
    }
}
#endif
