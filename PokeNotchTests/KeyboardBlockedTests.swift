//
//  KeyboardBlockedTests.swift
//  PokeNotchTests
//
//  When macOS stops PokeNotch from counting keys, it says so and comes back by itself.
//

import Foundation
import SwiftData
import Testing
@testable import PokeNotch

@MainActor
private final class FakeKeys: KeystrokeSource {
    var allowed: Bool
    var starts = 0
    private(set) var isRunning = false
    init(allowed: Bool) { self.allowed = allowed }
    func start() -> Bool {
        starts += 1
        isRunning = allowed
        return allowed
    }
    func stop() { isRunning = false }
}

@MainActor
struct KeyboardBlockedTests {
    private final class Asked { var times = 0 }

    private func controller(_ keys: FakeKeys, enabled: Bool = true) throws -> (KeyboardController, GameStore, Asked) {
        let (game, _) = try makeStore()
        game.xp.gameSettings().keyboardTrackingEnabled = enabled
        let asked = Asked()
        let keyboard = KeyboardController(game: game, source: keys, isGranted: { keys.allowed },
                                          askPermission: { asked.times += 1 })
        return (keyboard, game, asked)
    }

    private let dates = (0..<24).map { Date(timeIntervalSince1970: 1_800_000_000 + Double($0) * StatusRotation.seconds) }

    @Test func aLaunchWithoutPermissionSaysSoAndAsksOnce() throws {
        let keys = FakeKeys(allowed: false)
        let (keyboard, game, asked) = try controller(keys)
        keyboard.startIfEnabled()
        #expect(game.keyboardBlocked)
        #expect(!keyboard.isActive)
        keyboard.retry()
        keyboard.retry()
        // Waiting doesn't ask again, or try without permission.
        #expect(asked.times == 1)
        #expect(keys.starts == 1)
        keyboard.stop()
    }

    @Test func itComesBackWhenAllowed() throws {
        let keys = FakeKeys(allowed: false)
        let (keyboard, game, _) = try controller(keys)
        keyboard.startIfEnabled()
        keys.allowed = true
        keyboard.retry()
        #expect(keyboard.isActive)
        #expect(!game.keyboardBlocked)
        keyboard.stop()
    }

    @Test func nothingIsSaidWhenItWorksOrIsOff() throws {
        let (working, game, asked) = try controller(FakeKeys(allowed: true))
        working.startIfEnabled()
        #expect(!game.keyboardBlocked)
        #expect(asked.times == 0)
        let (off, offGame, offAsked) = try controller(FakeKeys(allowed: false), enabled: false)
        off.startIfEnabled()
        #expect(!offGame.keyboardBlocked)
        #expect(offAsked.times == 0)
        working.stop()
    }

    @Test func turningItOffClearsTheWarning() throws {
        let (keyboard, game, _) = try controller(FakeKeys(allowed: false))
        keyboard.startIfEnabled()
        #expect(game.keyboardBlocked)
        keyboard.setEnabled(false)
        #expect(!game.keyboardBlocked)
    }

    @Test func theNotchLineTakesTurnsAndOpensSettings() throws {
        let (game, _) = try makeStore()
        var opened = 0
        game.onKeyboardBlocked = { opened += 1 }
        game.keyboardBlocked = true
        let lines = dates.map { game.homeStatus(now: $0) }.filter { $0.onClick != nil }
        #expect(lines.count == 12 && lines.allSatisfy { $0.title.contains("Input Monitoring") })
        lines.first?.onClick?()
        #expect(opened == 1)
        // With an update waiting, each gets half of the time.
        game.updateReady = "9.0.0"
        let both = dates.map { game.homeStatus(now: $0).title }
        #expect(both.filter { $0.contains("Input Monitoring") }.count == 12)
        #expect(both.filter { $0.contains("9.0.0 is out") }.count == 12)
    }
}
