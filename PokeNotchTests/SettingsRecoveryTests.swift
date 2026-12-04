//
//  SettingsRecoveryTests.swift
//  PokeNotchTests
//
//  Settings ▸ "Something Not Working?": a reset that only touches the notch's
//  settings, and a restart that waits for PokeNotch to quit before opening it.
//

import Foundation
import Testing
@testable import PokeNotch

// One at a time: they swap where every NotchSettings keeps its values.
@Suite(.serialized)
struct SettingsRecoveryTests {
    /// Runs `body` with the settings kept in a throwaway suite, never the
    /// player's real ones (tests run inside the app).
    private func withScratchSettings(_ body: (UserDefaults) throws -> Void) throws {
        let name = "PokeNotchTests.settings.\(UUID().uuidString)"
        let scratch = try #require(UserDefaults(suiteName: name))
        let real = NotchSettings.store
        NotchSettings.store = scratch
        defer {
            NotchSettings.store = real
            scratch.removePersistentDomain(forName: name)
        }
        try body(scratch)
    }

    @Test func resetPutsTheNotchBackAsItCame() throws {
        try withScratchSettings { _ in
            let settings = NotchSettings()
            settings.showNotch = false
            settings.hoverToExpand = false
            settings.expandedWidth = 800
            settings.collapsedWidth = 300
            settings.theme = .light
            settings.airDropEnabled = false
            settings.showHUDOnNotch = true

            settings.resetPreferencesToDefaults()

            #expect(settings.showNotch == NotchSettings.Defaults.showNotch)
            #expect(settings.hoverToExpand == NotchSettings.Defaults.hoverToExpand)
            #expect(settings.expandedWidth == NotchSettings.Defaults.expandedWidth)
            #expect(settings.collapsedWidth == NotchSettings.Defaults.collapsedWidth)
            #expect(settings.theme == NotchSettings.Defaults.theme)
            #expect(settings.airDropEnabled == NotchSettings.Defaults.airDropEnabled)
            #expect(settings.showHUDOnNotch == NotchSettings.Defaults.showHUDOnNotch)
        }
    }

    @Test func resetKeepsLoginAndTheWelcomeScreensDone() throws {
        try withScratchSettings { _ in
            let settings = NotchSettings()
            settings.launchAtLogin = true
            settings.hasCompletedOnboarding = true

            settings.resetPreferencesToDefaults()

            // Launch at Login is a macOS login item; the welcome screens would
            // ask for every permission again.
            #expect(settings.launchAtLogin)
            #expect(settings.hasCompletedOnboarding)
        }
    }

    @Test func resetIsSavedForTheNextLaunch() throws {
        try withScratchSettings { scratch in
            let settings = NotchSettings()
            settings.showNotch = false
            settings.resetPreferencesToDefaults()

            #expect(scratch.bool(forKey: "notch.showNotch"))
            #expect(NotchSettings().showNotch)
        }
    }

    @Test func restartWaitsForThisPokeNotchToQuit() {
        let args = AppRestart.arguments(pid: 4321, app: "/Applications/PokeNotch.app")
        #expect(args.count == 3)
        #expect(args[0] == "-c")
        #expect(args[1].contains("kill -0 4321"))
        // Opens only once this process is gone, and gives up rather than open
        // a second PokeNotch if quitting was cancelled.
        #expect(args[1].contains("|| /usr/bin/open \"$0\""))
        #expect(args[1].contains("-lt \(AppRestart.maxWaitSteps)"))
    }

    @Test func restartTakesTheAppPathAsAnArgument() {
        // A path with spaces and quotes never goes inside the script.
        let path = "/Users/Bruna Q/Apps/Poke \"Notch\".app"
        let args = AppRestart.arguments(pid: 1, app: path)
        #expect(!args[1].contains(path))
        #expect(args[2] == path)
    }

    @Test func theRestartScriptIsValidShell() throws {
        let args = AppRestart.arguments(pid: 1, app: "/tmp/x.app")
        let check = Process()
        check.executableURL = URL(fileURLWithPath: "/bin/sh")
        check.arguments = ["-n", "-c", args[1]]
        try check.run()
        check.waitUntilExit()
        #expect(check.terminationStatus == 0)
    }
}
