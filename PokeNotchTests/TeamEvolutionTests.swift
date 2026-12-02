//
//  TeamEvolutionTests.swift
//  PokeNotchTests
//
//  Anyone on the team can evolve, not just the partner. They're offered one at a
//  time, and "Later" counts for that Pokémon until its next level.
//

import Foundation
import SwiftData
import Testing
@testable import PokeNotch

@MainActor
struct TeamEvolutionTests {
    // MARK: A stubbed PokéAPI: the Treecko and Scyther lines

    private static func link(_ name: String, _ id: Int, _ details: String = "", to: String = "") -> String {
        #"{"is_baby":false,"species":{"name":"\#(name)","url":"/pokemon-species/\#(id)/"},"evolution_details":[\#(details)],"evolves_to":[\#(to)]}"#
    }

    private static func level(_ level: Int) -> String { #"{"min_level":\#(level),"trigger":{"name":"level-up","url":""}}"# }

    private static func species(_ name: String, _ id: Int, chain: Int) -> String {
        """
        {"id":\(id),"name":"\(name)","is_legendary":false,"is_mythical":false,"is_baby":false,"capture_rate":45,
         "base_happiness":50,"hatch_counter":20,"egg_groups":[],"genera":[],"flavor_text_entries":[],
         "generation":{"name":"generation-iii","url":""},"evolution_chain":{"url":"/evolution-chain/\(chain)/"},
         "evolves_from_species":null,"names":[{"name":"\(name.capitalized)","language":{"name":"en","url":""}}],"varieties":[]}
        """
    }

    private static func pokemon(_ name: String, _ id: Int) -> String {
        """
        {"id":\(id),"name":"\(name)","base_experience":60,"height":6,"weight":99,"sprites":{"front_default":null,"front_shiny":null},
         "types":[{"slot":1,"type":{"name":"grass","url":""}}],"species":{"name":"\(name)","url":"/pokemon-species/\(id)/"}}
        """
    }

    private static func repository() -> PokemonRepository {
        let sceptile = link("sceptile", 254, level(36))
        let treecko = link("treecko", 252, to: link("grovyle", 253, level(16), to: sceptile))
        let scizor = link("scizor", 212, #"{"trigger":{"name":"trade","url":""}}"#)
        let kleavor = link("kleavor", 900, #"{"trigger":{"name":"use-item","url":""},"item":{"name":"black-augurite","url":""}}"#)
        let stub = StubTransport([
            "pokemon-species/252": species("treecko", 252, chain: 1),
            "pokemon-species/253": species("grovyle", 253, chain: 1),
            "pokemon-species/254": species("sceptile", 254, chain: 1),
            "pokemon-species/123": species("scyther", 123, chain: 2),
            "pokemon-species/900": species("kleavor", 900, chain: 2),
            "pokemon/253": pokemon("grovyle", 253),
            "pokemon/254": pokemon("sceptile", 254),
            "pokemon/900": pokemon("kleavor", 900),
            "evolution-chain/1": #"{"id":1,"chain":\#(treecko)}"#,
            "evolution-chain/2": #"{"id":2,"chain":\#(link("scyther", 123, to: scizor + "," + kleavor))}"#,
        ])
        let cache = PokeAPICache(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("pokenotch-evolve-\(UUID().uuidString)", isDirectory: true))
        return PokemonRepository(api: PokeAPIClient(transport: stub, cache: cache), sprites: SpriteCache(transport: stub))
    }

    private func game(extras: GameExtrasStore? = nil) throws -> (GameStore, ModelContext) {
        let context = ModelContext(try Persistence.makeContainer(inMemory: true))
        context.insert(GameSettings())
        context.insert(PlayerProgress())
        try context.save()
        return (GameStore(context: context, repository: Self.repository(), extras: extras ?? makeTestExtras(),
                          defaults: makeTestDefaults()), context)
    }

    @discardableResult
    private func add(_ context: ModelContext, _ species: Int, level: Int, team: Bool = true) -> OwnedPokemon {
        let mon = addMon(context, level: level, speciesID: species)
        mon.inTeam = team
        try? context.save()
        return mon
    }

    /// Enough Exp. for exactly one level.
    private func levelUp(_ store: GameStore, _ mon: OwnedPokemon) {
        store.xp.grant(xp: LevelService().xpToNext(level: mon.level) - mon.currentXP, to: mon)
    }

    // MARK: Who's offered

    @Test func aTeamMemberEvolvesWithoutBeingThePartner() async throws {
        let (store, ctx) = try game()
        let partner = add(ctx, 123, level: 10)
        let treecko = add(ctx, 252, level: 15)
        store.setActive(partner)
        await store.checkEvolution()
        #expect(store.pendingEvolution == nil)

        levelUp(store, treecko)
        await store.checkEvolution()

        #expect(treecko.level == 16)
        #expect(store.pendingEvolution?.toSpeciesName == "grovyle")
        #expect(store.evolvingPokemon() === treecko)

        await store.confirmEvolution()
        #expect(treecko.speciesID == 253)
        #expect(treecko.name == "Grovyle")
        #expect(partner.speciesID == 123)
        #expect(store.pendingEvolution == nil)
    }

    @Test func sharedExpCounts() throws {
        let (store, ctx) = try game()
        let partner = add(ctx, 123, level: 10)
        let treecko = add(ctx, 252, level: 15)
        store.setActive(partner)
        var leveled: [UUID] = []
        store.xp.onLevelUp = { leveled.append($0.uuid) }

        for _ in 0..<400 where treecko.level < 16 { store.xp.award(50, source: .bonus) }

        #expect(treecko.level >= 16)
        #expect(leveled.contains(treecko.uuid))
        #expect(leveled.contains(partner.uuid))
    }

    @Test func theBoxIsLeftAloneUntilItGainsALevel() async throws {
        let (store, ctx) = try game()
        store.setActive(add(ctx, 123, level: 10))
        let boxed = add(ctx, 252, level: 20, team: false)

        await store.checkEvolution()
        #expect(store.pendingEvolution == nil)

        levelUp(store, boxed)
        await store.checkEvolution()
        #expect(store.evolvingPokemon() === boxed)
        #expect(store.pendingEvolution?.toSpeciesName == "grovyle")
    }

    @Test func everyoneReadyGetsATurnThePartnerFirst() async throws {
        let (store, ctx) = try game()
        let treecko = add(ctx, 252, level: 16)
        let scyther = add(ctx, 123, level: 30)
        store.setActive(scyther)

        await store.checkEvolution()
        #expect(store.evolvingPokemon() === scyther)
        #expect(store.evolutionWait == "Scizor at Lv 36")

        store.dismissEvolution()
        #expect(store.evolvingPokemon() === treecko)
        #expect(store.pendingEvolution?.toSpeciesName == "grovyle")
        #expect(store.evolutionWait == nil)

        store.dismissEvolution()
        #expect(store.pendingEvolution == nil)
        #expect(store.deferredEvolution(for: scyther)?.toSpeciesName == "kleavor")
        #expect(store.deferredEvolution(for: treecko)?.toSpeciesName == "grovyle")
    }

    // MARK: Later

    @Test func laterLastsUntilThatPokemonGainsALevel() async throws {
        let (store, ctx) = try game()
        let scyther = add(ctx, 123, level: 30)
        let treecko = add(ctx, 252, level: 10)
        store.setActive(scyther)
        await store.checkEvolution()
        store.dismissEvolution()

        // Someone else's level, or any battle: not asked again.
        levelUp(store, treecko)
        await store.checkEvolution()
        #expect(store.pendingEvolution == nil)
        #expect(store.deferredEvolution(for: scyther) != nil)

        levelUp(store, scyther)
        await store.checkEvolution()
        #expect(store.pendingEvolution?.toSpeciesName == "kleavor")
        #expect(store.deferredEvolution(for: scyther) == nil)
    }

    @Test func laterSurvivesReopeningTheAppExceptForThePartner() async throws {
        let extras = makeTestExtras()
        let (store, ctx) = try game(extras: extras)
        let scyther = add(ctx, 123, level: 30)
        let treecko = add(ctx, 252, level: 16)
        store.setActive(scyther)
        await store.checkEvolution()
        store.dismissEvolution()
        store.dismissEvolution()

        let reopened = GameStore(context: ctx, repository: Self.repository(), extras: extras, defaults: makeTestDefaults())
        await reopened.offerPartnerEvolution()
        #expect(reopened.evolvingPokemon() === scyther)
        reopened.dismissEvolution()
        #expect(reopened.pendingEvolution == nil)

        // Making it your partner asks again, like before.
        reopened.setActive(treecko)
        await reopened.offerPartnerEvolution()
        #expect(reopened.evolvingPokemon() === treecko)
    }

    @Test func theLeaguesEvolveBringsThePartnerBack() async throws {
        let (store, ctx) = try game()
        let scyther = add(ctx, 123, level: 30)
        let treecko = add(ctx, 252, level: 16)
        store.setActive(scyther)
        await store.checkEvolution()
        store.dismissEvolution()
        #expect(store.evolvingPokemon() === treecko)

        await store.resumeEvolution()
        #expect(store.evolvingPokemon() === scyther)
        #expect(store.pendingEvolution?.toSpeciesName == "kleavor")
        store.dismissEvolution()
        #expect(store.evolvingPokemon() === treecko)
    }

    // MARK: On the screen

    @Test func anotherLevelNeverSwapsWhatYouAreLookingAt() async throws {
        let (store, ctx) = try game()
        let scyther = add(ctx, 123, level: 36)
        let treecko = add(ctx, 252, level: 15)
        store.setActive(treecko)
        store.setActive(scyther)
        await store.checkEvolution()
        let kleavor = try #require(store.evolutionChoices.first { $0.toSpeciesName == "kleavor" })
        store.chooseEvolution(kleavor)

        // The branch you picked stays picked.
        await store.checkEvolution()
        #expect(store.pendingEvolution == kleavor)

        // And a new partner doesn't push it off the screen.
        levelUp(store, treecko)
        store.setActive(treecko)
        await store.offerPartnerEvolution()
        #expect(store.evolvingPokemon() === scyther)
        #expect(store.pendingEvolution == kleavor)
    }

    @Test func theNextStageWaitsForAnotherLevel() async throws {
        let (store, ctx) = try game()
        let treecko = add(ctx, 252, level: 40)
        store.setActive(treecko)
        await store.checkEvolution()
        await store.confirmEvolution()
        #expect(treecko.speciesID == 253)
        #expect(store.pendingEvolution == nil)

        levelUp(store, treecko)
        await store.checkEvolution()
        #expect(store.pendingEvolution?.toSpeciesName == "sceptile")
    }

    @Test func atTheLastLevelTheNextStageComesRightAway() async throws {
        let (store, ctx) = try game()
        let treecko = add(ctx, 252, level: LevelService().maxLevel)
        store.setActive(treecko)
        await store.checkEvolution()
        await store.confirmEvolution()
        #expect(treecko.speciesID == 253)
        #expect(store.pendingEvolution?.toSpeciesName == "sceptile")
    }

    @Test func offlineTheScreenStays() async throws {
        let (store, ctx) = try game()
        let scyther = add(ctx, 123, level: 36)
        store.setActive(scyther)
        await store.checkEvolution()
        // Scizor isn't in the stub: looking it up fails.
        #expect(store.pendingEvolution?.toSpeciesName == "scizor")
        await store.confirmEvolution()
        #expect(scyther.speciesID == 123)
        #expect(store.pendingEvolution?.toSpeciesName == "scizor")
        #expect(!store.isBusy)
    }

    @Test func aReleasedPokemonLeavesTheQueue() async throws {
        let (store, ctx) = try game()
        store.setActive(add(ctx, 123, level: 30))
        let boxed = add(ctx, 252, level: 15, team: false)
        levelUp(store, boxed)
        await store.checkEvolution()

        store.transfer(boxed)
        store.dismissEvolution()
        #expect(store.pendingEvolution == nil)
    }

    @Test func aNewGameForgetsEveryone() async throws {
        let (store, ctx) = try game()
        store.setActive(add(ctx, 123, level: 30))
        add(ctx, 252, level: 16)
        await store.checkEvolution()
        store.dismissEvolution()
        store.forgetEvolutions()
        #expect(store.pendingEvolution == nil)
        #expect(store.deferredEvolutions.isEmpty)
    }

    @Test func itWaitsForTheBattleToEnd() async throws {
        let (store, ctx) = try game()
        store.setActive(add(ctx, 252, level: 16))
        await store.checkEvolution()
        #expect(store.notchCard(eventDetail: false, music: false) == .evolution)

        func mon(_ id: String) -> Combatant {
            Combatant(id: id, name: id, types: ["grass"], level: 16, stats: BattleStats.compute(base: .fallback, level: 16),
                      spritePath: nil, moves: [MoveCatalog.move("strength")!])
        }
        let gym = try #require(GymCatalog.all.first)
        store.battle = BattleSession(gym: gym, player: [mon("a")], opponent: [mon("b")], seed: 1)
        #expect(store.notchCard(eventDetail: false, music: false) == .home)
        store.closeBattle()
        #expect(store.notchCard(eventDetail: false, music: false) == .evolution)
    }
}
