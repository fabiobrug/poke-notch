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

@MainActor
final class KeyboardController: ObservableObject {
    let permissions = PermissionManager()
    private let tracker: KeyboardActivityTracker
    private let game: GameStore

    /// True when the event tap is live and counting.
    @Published private(set) var isActive = false

    init(game: GameStore) {
        self.game = game
        self.tracker = KeyboardActivityTracker(
            onCharacters: { [weak game] characters in game?.awardKeyboardCharacters(characters) }
        )
        tracker.onLive = { [weak game] characters in game?.registerLiveKeystrokes(characters) }
    }

    var isEnabled: Bool { game.xp.gameSettings().keyboardTrackingEnabled }

    /// Called on launch — starts the tap if the user previously enabled it.
    func startIfEnabled() {
        Log.keyboard.notice("startIfEnabled: enabled=\(self.isEnabled)")
        guard isEnabled else { return }
        attemptStart()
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
            tracker.stop()
            isActive = false
        }
    }

    /// Re-attempt when the app regains focus after the user grants the permission.
    func recheck() {
        guard isEnabled else { return }
        if !tracker.isRunning { attemptStart() } else { updateActive() }
    }

    func stop() {
        tracker.stop()
        isActive = false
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
    }
}
