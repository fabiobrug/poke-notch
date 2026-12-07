//
//  GameStoreTests.swift
//  PokeNotchTests
//
//  Integration tests over the real SwiftData store (in-memory) for team rules,
//  slots, prestige, expeditions, and capture — no network (never calls resolve).
//

import Foundation
import SwiftData
import Testing
@testable import PokeNotch

@MainActor
func makeStore() throws -> (GameStore, ModelContext) {
    let container = try Persistence.makeContainer(inMemory: true)
    let context = ModelContext(container)
    context.insert(GameSettings())
    context.insert(PlayerProgress())
    try context.save()
    return (GameStore(context: context, extras: makeTestExtras(), defaults: makeTestDefaults()), context)
}

/// An extras store in a throwaway temp file (never the real Application Support).
@MainActor
func makeTestExtras() -> GameExtrasStore {
    GameExtrasStore(url: FileManager.default.temporaryDirectory
        .appendingPathComponent("pokenotch-tests-\(UUID().uuidString).json"))
}

func makeTestDefaults() -> UserDefaults {
    let name = "pokenotch-tests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

@MainActor
@discardableResult
func addMon(_ context: ModelContext, level: Int = 5, speciesID: Int = 1,
                    types: [String] = ["grass"], active: Bool = false) -> OwnedPokemon {
    let mon = OwnedPokemon(pokemonID: speciesID, speciesID: speciesID, name: "P\(speciesID)",
                           level: level, isActive: active, types: types)
    context.insert(mon)
    try? context.save()
    return mon
}

@MainActor
struct GameStoreTeamTests {
    @Test func activeIsInTeamAndCannotBeRemoved() throws {
        let (store, ctx) = try makeStore()
        let active = addMon(ctx)
        store.setActive(active)
        #expect(active.isActive)
        #expect(active.inTeam)
        #expect(store.setInTeam(active, false) == false)
        #expect(active.inTeam)
    }

    @Test func sixFromTheStartWhateverTheirLevel() throws {
        let (store, ctx) = try makeStore()
        store.setActive(addMon(ctx, level: 1))
        var added = 0
        for i in 0..<7 {
            let mon = addMon(ctx, level: 1, speciesID: 10 + i)
            #expect(store.teamAddBlockReason(mon) == (added < 5 ? nil : "Team full: take one out first"))
            if store.setInTeam(mon, true) { added += 1 }
        }
        #expect(store.teamCount == 6)   // active + 5
        #expect(added == 5)
        #expect(store.isTeamFull)
    }

    @Test func onlyOneLegendaryAllowed() throws {
        let (store, ctx) = try makeStore()
        store.setActive(addMon(ctx, level: 40))
        let leg1 = addMon(ctx, speciesID: 150)  // Mewtwo
        let leg2 = addMon(ctx, speciesID: 151)  // Mew
        #expect(store.isLegendary(leg1) && store.isLegendary(leg2))
        #expect(store.setInTeam(leg1, true))
        #expect(store.teamHasLegendary)
        #expect(store.setInTeam(leg2, true) == false)
        #expect(store.teamAddBlockReason(leg2)?.contains("legendary") == true)
    }

    /// A partner picked from the Box joins the team, so the team has to have room.
    @Test func partnerFromTheBoxNeedsRoomOnTheTeam() throws {
        let (store, ctx) = try makeStore()
        let first = addMon(ctx, level: 1)
        store.setActive(first)
        for i in 0..<5 { #expect(store.setInTeam(addMon(ctx, speciesID: 10 + i), true)) }
        let boxed = addMon(ctx, speciesID: 30)

        #expect(store.partnerBlockReason(boxed) == "Team full: take one out first")
        #expect(store.setActive(boxed) == false)
        #expect(first.isActive && !boxed.isActive && !boxed.inTeam)
        #expect(store.teamCount == 6)

        // Anyone already on the team can still take over as partner.
        let member = try #require(store.teamMembers().first { !$0.isActive })
        #expect(store.partnerBlockReason(member) == nil)
        #expect(store.setActive(member))
        #expect(member.isActive && !first.isActive && store.teamCount == 6)

        // With a free place, the one in the Box can be your partner.
        #expect(store.setInTeam(first, false))
        #expect(store.setActive(boxed))
        #expect(boxed.isActive && boxed.inTeam && store.teamCount == 6)
    }

    @Test func partnerFromTheBoxCannotBeASecondLegendary() throws {
        let (store, ctx) = try makeStore()
        store.setActive(addMon(ctx, level: 40))
        let onTeam = addMon(ctx, speciesID: 150)  // Mewtwo
        let boxed = addMon(ctx, speciesID: 151)   // Mew
        #expect(store.setInTeam(onTeam, true))

        #expect(store.partnerBlockReason(boxed) == "Only one legendary allowed")
        #expect(store.setActive(boxed) == false)
        #expect(!boxed.isActive && !boxed.inTeam && store.teamLegendaryCount == 1)

        // The legendary that's on the team can be your partner.
        #expect(store.setActive(onTeam))
        #expect(onTeam.isActive && store.teamLegendaryCount == 1)

        // Once it leaves the team, the other one can.
        let plain = try #require(store.teamMembers().first { !store.isLegendary($0) })
        #expect(store.setActive(plain))
        #expect(store.setInTeam(onTeam, false))
        #expect(store.setActive(boxed))
        #expect(boxed.isActive && store.teamLegendaryCount == 1)
    }
}

@MainActor
struct GameStorePrestigeTests {
    @Test func prestigeOnlyAtMaxLevel() throws {
        let (store, ctx) = try makeStore()
        let mon = addMon(ctx, level: 50)
        #expect(store.canPrestige(mon) == false)
        #expect(store.prestige(mon) == false)

        mon.level = LevelService().maxLevel
        #expect(store.canPrestige(mon))
        #expect(store.prestige(mon))
        #expect(mon.level == 1)
        #expect(mon.prestige == 1)
        #expect(store.totalPrestigeStars() == 1)
        // Back at Lv.1, can't prestige again.
        #expect(store.prestige(mon) == false)
    }
}

@MainActor
struct GameStoreExpeditionTests {
    @Test func startTracksMembersAndCompletesOnGoal() throws {
        let (store, ctx) = try makeStore()
        let active = addMon(ctx, level: 20)
        store.setActive(active)

        let scout = ExpeditionCatalog.type(id: "scout")! // common, 1 commit, 1 member
        #expect(store.canStartExpedition(scout))
        #expect(store.startExpedition(scout))
        #expect(store.hasActiveExpedition)
        #expect(active.expeditionID != nil)
        #expect(store.expeditionStatus()?.isComplete == false)

        // Meet the commit goal -> complete.
        store.xp.playerProgress().lifetimeCommits += 1
        try ctx.save()
        #expect(store.expeditionStatus()?.isComplete == true)

        // Recall frees the member and clears the expedition.
        store.cancelExpedition()
        #expect(store.hasActiveExpedition == false)
        #expect(active.expeditionID == nil)
    }

    @Test func higherTierGatedByMembersAndLevel() throws {
        let (store, ctx) = try makeStore()
        store.setActive(addMon(ctx, level: 3))
        let rare = ExpeditionCatalog.all.first { $0.tier == .rare }!
        #expect(store.canStartExpedition(rare) == false)
        #expect(store.expeditionBlockReason(rare) != nil)
        #expect(store.startExpedition(rare) == false)
    }
}

@MainActor
struct GameStoreCaptureAndMilestoneTests {
    @Test func captureProbabilityRisesWithCompanionLevel() throws {
        let (store, ctx) = try makeStore()
        ctx.insert(PendingEncounter(pokemonID: 1, speciesID: 1, name: "x", milestoneXP: -1, captureRate: 100))
        try ctx.save()
        store.refreshEncounter()

        let active = addMon(ctx, level: 1)
        store.setActive(active)
        let low = store.captureProbability()
        active.level = 40
        let high = store.captureProbability()
        #expect(high > low)
    }

    @Test func alreadyAwardedMilestoneDoesNotSpawn() async throws {
        let (store, ctx) = try makeStore()
        let active = addMon(ctx, level: 10)
        store.setActive(active)
        store.xp.playerProgress().lastLevelMilestone = 10 // already given
        try ctx.save()

        await store.checkLevelMilestone() // level 10, last 10 -> no-op (no network)
        #expect(store.xp.playerProgress().lastLevelMilestone == 10)
        #expect(store.pendingEncounters().isEmpty)
    }
}

/// "Later" on the evolution screen: the League's partner panel offers it again.
@MainActor
struct DeferredEvolutionTests {
    private let raichu = EvolutionCandidate(toSpeciesID: 26, toSpeciesName: "raichu", requiredLevel: 30,
                                            originalTrigger: "item", wasConverted: true)

    @Test func laterKeepsTheEvolutionForThatPartner() throws {
        let (store, ctx) = try makeStore()
        let pikachu = addMon(ctx, level: 30, speciesID: 25, types: ["electric"])
        store.setActive(pikachu)
        store.pendingEvolution = raichu

        store.dismissEvolution()

        #expect(store.pendingEvolution == nil)
        #expect(store.deferredEvolution(for: pikachu) == raichu)
    }

    @Test func itIsOnlyOfferedToThePokemonItWasFor() throws {
        let (store, ctx) = try makeStore()
        let pikachu = addMon(ctx, level: 30, speciesID: 25, types: ["electric"])
        let other = addMon(ctx, level: 30, speciesID: 133, types: ["normal"])
        store.setActive(pikachu)
        store.pendingEvolution = raichu
        store.dismissEvolution()

        store.setActive(other)

        #expect(store.deferredEvolution(for: other) == nil)
        #expect(store.deferredEvolution(for: pikachu) == raichu)
    }

    @Test func laterWithNothingPendingKeepsNothing() throws {
        let (store, ctx) = try makeStore()
        let pikachu = addMon(ctx, level: 30, speciesID: 25, types: ["electric"])
        store.setActive(pikachu)

        store.dismissEvolution()

        #expect(store.deferredEvolutions.isEmpty)
    }
}
