//
//  XPServiceTests.swift
//  PokeNotchTests
//

import Foundation
import SwiftData
import Testing
@testable import PokeNotch

@MainActor
private func makeService(activeLevel: Int = 1, activeXP: Int = 0) throws -> (XPService, ModelContext, OwnedPokemon) {
    let container = try Persistence.makeContainer(inMemory: true)
    let context = ModelContext(container)
    context.insert(GameSettings())
    let mon = OwnedPokemon(pokemonID: 1, speciesID: 1, name: "Bulbasaur",
                           level: activeLevel, currentXP: activeXP, isActive: true)
    context.insert(mon)
    try context.save()
    // Explicit curve so level-crossing expectations are independent of the app default.
    return (XPService(context: context, levels: LevelService(base: 100, step: 50)), context, mon)
}

@MainActor
struct XPServiceTests {
    @Test func keyboardCharactersConvertToXPWithRemainder() throws {
        let (service, _, mon) = try makeService()
        let outcome = service.recordKeyboardCharacters(250) // 70 chars/XP -> 3 XP, rem 40

        #expect(service.characterBuffer == 40)
        #expect(mon.currentXP == 3)
        #expect(service.playerProgress().totalXP == 3)
        #expect(service.playerProgress().lifetimeCharacters == 250)
        #expect(service.todayActivity().characterCount == 250)
        #expect(outcome.xpApplied == 3)
    }

    @Test func remainderCarriesAcrossCalls() throws {
        let (service, _, mon) = try makeService()
        _ = service.recordKeyboardCharacters(50)  // buffer 50, 0 XP
        #expect(mon.currentXP == 0)
        #expect(service.characterBuffer == 50)

        _ = service.recordKeyboardCharacters(60)  // 110 total -> 1 XP (70), rem 40
        #expect(mon.currentXP == 1)
        #expect(service.characterBuffer == 40)
        #expect(service.playerProgress().lifetimeCharacters == 110)
    }

    @Test func commitGrantsConfiguredXP() throws {
        let (service, _, mon) = try makeService()
        let outcome = service.awardCommit(metadata: "abc123")

        #expect(mon.currentXP == 50)           // default xpPerCommit
        #expect(service.playerProgress().lifetimeCommits == 1)
        #expect(service.todayActivity().commitCount == 1)
        #expect(outcome.xpApplied == 50)
    }

    @Test func xpNeverGoesNegative() throws {
        let (service, _, mon) = try makeService(activeLevel: 3, activeXP: 20)
        let outcome = service.award(-100, source: .bonus)

        #expect(mon.level == 3)
        #expect(mon.currentXP == 20)
        #expect(service.playerProgress().totalXP == 0)
        #expect(outcome.xpApplied == 0)
    }

    @Test func largeGrantCascadesLevels() throws {
        let (service, _, mon) = try makeService()
        let outcome = service.award(260, source: .bonus) // crosses L1(100)+L2(150), 10 into L3

        #expect(mon.level == 3)
        #expect(mon.currentXP == 10)
        #expect(outcome.levelsGained == 2)
        #expect(outcome.didLevelUp)
    }
}
