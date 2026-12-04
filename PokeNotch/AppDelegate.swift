//
//  AppDelegate.swift
//  PokeNotch
//
//  Developed by Rudra Shah — Author & Creator of NotchLand.
//  Copyright © 2026 Rudra Shah. All rights reserved.
//
//  Bootstraps the singletons (NotchSettings, AppState, WindowManager) and
//  exposes settings/appState to the SwiftUI Settings scene.
//

import AppKit
import Combine
import SwiftData
import os

final class AppDelegate: NSObject, NSApplicationDelegate {
    let settings = NotchSettings()
    /// Local SwiftData store for all player state. Falls back to in-memory if the
    /// on-disk store can't be opened, so the app always launches.
    let modelContainer: ModelContainer = {
        do {
            return try Persistence.makeContainer()
        } catch {
            Log.app.error("Persistent store failed, using in-memory: \(error.localizedDescription, privacy: .public)")
            // Force-unwrap is safe: an in-memory container has no disk dependency.
            return try! Persistence.makeContainer(inMemory: true)
        }
    }()
    lazy var gameStore = GameStore(context: ModelContext(modelContainer))
    lazy var keyboardController = KeyboardController(game: gameStore)
    lazy var volume = VolumeService()
    lazy var github = GitHubService(game: gameStore)
    lazy var appState = AppState(settings: settings)
    lazy var hud = HUDController(settings: settings)
    lazy var nowPlaying = NowPlayingService()
    lazy var batteryAlerts = BatteryAlertController()
    lazy var focusMode = FocusModeController()
    lazy var screenLock = ScreenLockController(settings: settings)
    lazy var calendar = CalendarService()
    lazy var eventCountdown = EventCountdownController(calendar: calendar, settings: settings)
    lazy var airDrop = AirDropController(settings: settings)
    lazy var liveActivities = LiveActivityController(settings: settings)
    lazy var audioActivity = AudioDeviceActivitySource(activities: liveActivities)
    lazy var notchTimer = NotchTimerController(activities: liveActivities)
    lazy var downloadsActivity = DownloadsActivitySource(activities: liveActivities)
    lazy var updater = UpdaterController(settings: settings)
    /// The PokéDock: PokeNotch's own Dock at the bottom of the screen.
    lazy var pokeDock = PokeDockController(hub: .shared, game: gameStore, calendar: calendar, nowPlaying: nowPlaying)
    private var didStartServices = false
    private var dailyBackup: AnyCancellable?
    #if DEBUG
    private var debugSpawnObserver: NSObjectProtocol?
    private var debugFormObserver: NSObjectProtocol?
    #endif
    private lazy var windowManager = WindowManager(
        settings: settings,
        appState: appState,
        gameStore: gameStore,
        keyboardController: keyboardController,
        volume: volume,
        github: github,
        hud: hud,
        nowPlaying: nowPlaying,
        batteryAlerts: batteryAlerts,
        focusMode: focusMode,
        screenLock: screenLock,
        calendar: calendar,
        eventCountdown: eventCountdown,
        airDrop: airDrop,
        liveActivities: liveActivities,
        notchTimer: notchTimer,
        updater: updater
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !AppRuntime.isXcodePreview else { return }
        // Unit tests run inside this app as their host. Don't start the real game
        // (notch, GitHub sync, timers): it would play and save into the user's
        // actual Application Support data while tests run.
        guard !AppRuntime.isRunningTests else { return }
        NSApp.setActivationPolicy(.accessory)
        // A new version saves a copy of the game before anything else runs.
        gameStore.backUpOnUpdate(version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")
        // And one copy a day: now, and when the day changes or the Mac wakes up.
        gameStore.backUpDaily()
        dailyBackup = NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { _ = self?.gameStore.backUpDaily() } }
        // The Pokétch state and the PokéDock come up first so the menu bar icon's
        // menu already lists the dock.
        PoketchHub.shared.attach(extras: gameStore.extras, game: gameStore)
        pokeDock.start()
        windowManager.start()
        updater.$available.assign(to: &gameStore.$updateReady)
        gameStore.onUpdate = { [weak self] in self?.updater.checkForUpdates() }
        hud.start()
        batteryAlerts.start()
        focusMode.start()
        screenLock.start()
        calendar.start()
        eventCountdown.start()
        // Live Activities (audio-device connect, timer, downloads) is
        // temporarily unwired from the UI — leave its sources stopped so
        // they don't run in the background for a feature that can't be seen.
        keyboardController.startIfEnabled()
        github.start()
        let calendarService = calendar
        gameStore.meetingProvider = { [weak calendarService] in
            guard let calendarService else { return [] }
            return calendarService.events(on: Date()).map { event in
                let calendarTitle = event.calendarTitle.lowercased()
                return MeetingWindow(start: event.startDate, end: event.endDate, isAllDay: event.isAllDay,
                                     isHoliday: CalendarService.holidayKeywords.contains { calendarTitle.contains($0) })
            }
        }
        #if DEBUG
        // Debug builds only: posting "PokeNotch.debug.spawnEncounter" (a local
        // distributed notification, no port) spawns a wild Pokémon right away, to
        // check the capture flow without waiting for a milestone.
        debugSpawnObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("PokeNotch.debug.spawnEncounter"), object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let game = self?.gameStore else { return }
                Task { await game.debugSpawnEncounter() }
            }
        }
        // "PokeNotch.debug.setForm" with userInfo ["pokemon": uuid, "form": slug]
        // switches a Pokémon's hidden look (GameStore.debugSetForm).
        debugFormObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("PokeNotch.debug.setForm"), object: nil, queue: .main
        ) { [weak self] note in
            let id = (note.userInfo?["pokemon"] as? String).flatMap(UUID.init(uuidString:))
            let form = note.userInfo?["form"] as? String
            MainActor.assumeIsolated {
                guard let game = self?.gameStore, let id, let form else { return }
                Task { await game.debugSetForm(pokemon: id, form: form) }
            }
        }
        #endif
        didStartServices = true
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard didStartServices else { return }
        keyboardController.recheck()
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard didStartServices else { return }
        hud.stop()
        batteryAlerts.stop()
        focusMode.stop()
        screenLock.stop()
        calendar.stop()
        eventCountdown.stop()
        notchTimer.cancel()
        keyboardController.stop()
        github.stop()
        // Puts the macOS Dock back exactly as it was before PokeNotch changed it.
        pokeDock.stop()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// Developed by Rudra Shah — Author & Creator of NotchLand.
// ─────────────────────────────────────────────────────────────────────────────
