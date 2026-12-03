//
//  KeyboardController.swift
//  PokeNotch
//
//  Owns keyboard tracking end-to-end: the permission manager, the event-tap tracker,
//  and the enable/disable + persistence. Injected into the environment so the
//  Settings UI drives it directly (no fragile NSApp.delegate lookups).
//

import Combine
import Foundation
import SwiftData
import os

/// What counts the keys (the event tap; a stand-in in tests).
@MainActor
protocol KeystrokeSource: AnyObject {
    var isRunning: Bool { get }
    @discardableResult func start() -> Bool
    func stop()
}

extension KeyboardActivityTracker: KeystrokeSource {}

@MainActor
final class KeyboardController: ObservableObject {
    let permissions = PermissionManager()
    private let tracker: KeystrokeSource
    private let game: GameStore
    private let isGranted: @MainActor () -> Bool
    private let askPermission: @MainActor () -> Void
    private var retryTimer: Timer?
    static let retryInterval: TimeInterval = 5

    /// True when the event tap is live and counting.
    @Published private(set) var isActive = false

    init(game: GameStore) {
        self.game = game
        let tracker = KeyboardActivityTracker(
            onCharacters: { [weak game] characters in game?.awardKeyboardCharacters(characters) }
        )
        tracker.onLive = { [weak game] characters in game?.registerLiveKeystrokes(characters) }
        self.tracker = tracker
        let permissions = permissions
        isGranted = {
            permissions.refresh()
            return permissions.keyboardGranted
        }
        askPermission = { permissions.requestInputMonitoring() }
        game.onKeyboardBlocked = { [weak self] in self?.permissions.openInputMonitoringSettings() }
    }

    /// For tests: no event tap and no macOS prompts.
    init(game: GameStore, source: KeystrokeSource, isGranted: @escaping @MainActor () -> Bool,
         askPermission: @escaping @MainActor () -> Void) {
        self.game = game
        tracker = source
        self.isGranted = isGranted
        self.askPermission = askPermission
    }

    var isEnabled: Bool { game.xp.gameSettings().keyboardTrackingEnabled }

    /// Called on launch — starts the tap if the user previously enabled it.
    func startIfEnabled() {
        Log.keyboard.notice("startIfEnabled: enabled=\(self.isEnabled)")
        guard isEnabled else { return }
        // It was on before: macOS may have forgotten this app after an update.
        if !attemptStart() { askPermission() }
    }

    /// Toggling from Settings: persist the flag, then attempt the tap (which also
    /// registers the app in the Privacy list and prompts the first time).
    func setEnabled(_ enabled: Bool) {
        let settings = game.xp.gameSettings()
        settings.keyboardTrackingEnabled = enabled
        do {
            try game.context.save()
            Log.keyboard.notice("setEnabled(\(enabled)) saved; flag=\(settings.keyboardTrackingEnabled)")
        } catch {
            Log.keyboard.error("setEnabled save FAILED: \(error.localizedDescription, privacy: .public)")
        }

        if enabled {
            let ok = attemptStart()
            if !ok {
                // A CGEvent session tap is authorized by Accessibility (like the
                // fork's media-key tap); Input Monitoring covers listen-only taps.
                permissions.requestAccessibility(prompt: true)
                permissions.requestInputMonitoring()
            }
        } else {
            stop()
        }
    }

    /// Re-attempt when the app regains focus after the user grants the permission.
    func recheck() {
        guard isEnabled else { return }
        if !tracker.isRunning { attemptStart() } else { updateActive() }
    }

    func stop() {
        retryTimer?.invalidate()
        retryTimer = nil
        tracker.stop()
        isActive = false
        if game.keyboardBlocked { game.keyboardBlocked = false }
    }

    /// While it's blocked: starts by itself as soon as macOS allows it. Looking at the
    /// permission never asks the user anything.
    func retry() {
        guard isEnabled, !tracker.isRunning else { return updateActive() }
        if isGranted() { attemptStart() }
    }

    @discardableResult
    private func attemptStart() -> Bool {
        let ok = tracker.start()
        Log.keyboard.notice("attemptStart: tap started=\(ok)")
        permissions.refresh()
        updateActive()
        return ok
    }

    private func updateActive() {
        isActive = tracker.isRunning
        let blocked = isEnabled && !tracker.isRunning
        if game.keyboardBlocked != blocked { game.keyboardBlocked = blocked }
        if !blocked {
            retryTimer?.invalidate()
            retryTimer = nil
        } else if retryTimer == nil {
            let timer = Timer(timeInterval: Self.retryInterval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.retry() }
            }
            retryTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
    }
}
