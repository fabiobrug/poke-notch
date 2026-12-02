//
//  UpdaterController.swift
//  PokeNotch
//
//  Developed by Rudra Shah — Author & Creator of NotchLand.
//  Copyright © 2026 Rudra Shah. All rights reserved.
//
//  Thin wrapper around Sparkle's standard updater. It only runs in release builds
//  (scripts/make-dmg.sh puts the feed and the public key in their Info.plist): once a
//  day it reads one public file on GitHub Releases. A newer version is announced in
//  the notch's text box and the menu bar, never with a window that pops up on its own,
//  and nothing is installed until the user clicks.
//

import Combine
import Foundation
import Sparkle

@MainActor
final class UpdaterController: ObservableObject {
    private let controller: SPUStandardUpdaterController?
    private let settings: NotchSettings
    private let reminder = UpdateReminder()
    /// The newer version waiting for a click ("1.4.0").
    @Published private(set) var available: String?

    /// True only when PokeNotch's OWN feed + public key are in Info.plist. The
    /// fork inherited NotchLand's feed; with it, Sparkle could offer NotchLand as an
    /// "update". Until a PokeNotch appcast exists the updater never starts.
    nonisolated static func isConfigured(info: [String: Any]? = Bundle.main.infoDictionary) -> Bool {
        guard let feed = info?["SUFeedURL"] as? String, !feed.isEmpty,
              let key = info?["SUPublicEDKey"] as? String, !key.isEmpty else { return false }
        let lower = feed.lowercased()
        return !lower.contains("notchland") && !lower.contains("sciencelabwork")
    }

    var isConfigured: Bool { controller != nil }

    init(settings: NotchSettings) {
        self.settings = settings
        guard !AppRuntime.isXcodePreview, Self.isConfigured() else {
            controller = nil
            return
        }
        controller = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: nil,
            userDriverDelegate: reminder
        )
        reminder.onChange = { [weak self] in self?.available = $0 }
        controller?.updater.automaticallyChecksForUpdates = settings.autoUpdateCheckEnabled
    }

    var canCheckForUpdates: Bool { controller?.updater.canCheckForUpdates ?? false }

    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }

    func setAutomaticChecks(_ enabled: Bool) {
        controller?.updater.automaticallyChecksForUpdates = enabled
        settings.autoUpdateCheckEnabled = enabled
    }
}

/// Keeps Sparkle's window closed until the user asks for it: an update found by the
/// daily check only shows as a line in the notch and the menu bar.
@MainActor
private final class UpdateReminder: NSObject, SPUStandardUserDriverDelegate {
    var onChange: (String?) -> Void = { _ in }

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        false
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !handleShowingUpdate { onChange(update.displayVersionString) }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) { onChange(nil) }

    func standardUserDriverWillFinishUpdateSession() { onChange(nil) }
}

// ─────────────────────────────────────────────────────────────────────────────
// Developed by Rudra Shah — Author & Creator of NotchLand.
// ─────────────────────────────────────────────────────────────────────────────
