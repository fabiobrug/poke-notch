//
//  UpdaterController.swift
//  PokeNotch
//
//  Developed by Rudra Shah — Author & Creator of NotchLand.
//  Copyright © 2026 Rudra Shah. All rights reserved.
//
//  Thin wrapper around Sparkle's standard updater so settings UI and the
//  menu bar item can trigger checks. Update installation requires a
//  Developer ID-signed build; until then "Check for Updates" still works
//  (it will report a feed error until the appcast is published).
//

import Combine
import Foundation
import Sparkle

@MainActor
final class UpdaterController: ObservableObject {
    private let controller: SPUStandardUpdaterController?
    private let settings: NotchSettings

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
            userDriverDelegate: nil
        )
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

// ─────────────────────────────────────────────────────────────────────────────
// Developed by Rudra Shah — Author & Creator of NotchLand.
// ─────────────────────────────────────────────────────────────────────────────
