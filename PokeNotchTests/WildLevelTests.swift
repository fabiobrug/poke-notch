//
//  WildLevelTests.swift
//  PokeNotchTests
//
//  Wild levels: the species table, each species' lowest level, the level ranges,
//  fitting a line to a level, legendaries waiting for badges, raid levels and
//  locks, and the level a caught Pokémon joins at. In-memory stores and an offline
//  PokéAPI stub only: nothing touches the real save or the network.
//

import Foundation
import SwiftData
import Testing
@testable import PokeNotch

struct SpeciesFactsTests {
    @Test func everySpeciesIsInTheTable() {
        #expect(SpeciesFacts.all.count == 1025)
        #expect(Set(SpeciesFacts.all.keys) == Set(1...1025))
    }

    @Test func parentsExistAndLinesEnd() {
        for fact in SpeciesFacts.all.values where fact.parent > 0 {
            #expect(SpeciesFacts.fact(fact.parent) != nil, "#\(fact.id)")
            var id = fact.id, steps = 0
            while let parent = SpeciesFacts.fact(id)?.parent, parent > 0, steps < 5 { id = parent; steps += 1 }
            #expect(steps < 5, "#\(fact.id) loops")
        }
    }

    @Test func readsTheFacts() {
        let salamence = SpeciesFacts.fact(373)
        #expect(salamence?.parent == 372)
        #expect(salamence?.option?.minLevel == 50)
        #expect(salamence?.baseStatTotal == 600)
        #expect(SpeciesFacts.fact(25)?.babyParent == true)          // Pichu
        #expect(SpeciesFacts.fact(863)?.parentForm == "meowth-galar") // Perrserker
        #expect(SpeciesFacts.fact(371)?.option == nil)               // Bagon: a first form
    }

    /// The table and the evolution screen read the same PokéAPI path the same way.
    @Test func agreesWithTheEvolutionRules() throws {
        let resolver = EvolutionRuleResolver()
        for json in [PokeAPIFixtures.bulbasaurChain, PokeAPIFixtures.eeveeChain] {
            let graph = EvolutionGraph(chain: try JSONDecoder().decode(EvolutionChainDTO.self, from: Data(json.utf8)))
            for node in graph.nodes {
                for option in node.options {
                    let id = try #require(option.toSpeciesID)
                    #expect(WildLevels.evolutionLevel(id) == resolver.resolve(option).requiredLevel, "#\(id)")
                }
            }
        }
    }
}

struct WildLevelRuleTests {
    @Test(arguments: [
        (371, 1), (372, 30), (373, 50),       // Bagon, Shelgon, Salamence
        (149, 55), (248, 55),                  // Dragonite, Tyranitar
        (445, 50), (376, 50),                  // Garchomp, Metagross: strength floor
        (94, 36), (26, 30),                    // Gengar (trade), Raichu (stone)
        (25, 1), (448, 25), (196, 25), (197, 25), // Pikachu, Lucario, Espeon, Umbreon
        (130, 30), (131, 28), (143, 30),       // Gyarados, Lapras, Snorlax
        (1006, 46), (793, 40), (289, 73),      // Iron Valiant, Nihilego, Slaking
        (150, 1), (791, 53), (863, 28),        // Mewtwo, Solgaleo, Perrserker
    ])
    func lowestLevels(species: Int, level: Int) {
        #expect(WildLevels.minimumLevel(species) == level)
    }

    @Test func nothingIsOutOfReach() {
        for id in PokemonPool(maxGeneration: 9).allowed {
            #expect(WildLevels.minimumLevel(id) <= WildLevels.band(.common, teamLevel: 100).upperBound, "#\(id)")
        }
    }

    @Test func rangesFollowTheTeam() {
        #expect(WildLevels.band(.common, teamLevel: 1) == 2...5)
        #expect(WildLevels.band(.common, teamLevel: 10) == 7...10)
        #expect(WildLevels.band(.common, teamLevel: 30) == 21...30)
        #expect(WildLevels.band(.common, teamLevel: 62) == 43...62)
        #expect(WildLevels.band(.common, teamLevel: 100) == 70...95)
        #expect(WildLevels.band(.reward, teamLevel: 1) == 5...8)
        #expect(WildLevels.band(.reward, teamLevel: 30) == 30...33)
        #expect(WildLevels.band(.reward, teamLevel: 99) == 95...95)
        #expect(WildLevels.band(.legendary, teamLevel: 30) == 50...60)
        #expect(WildLevels.band(.legendary, teamLevel: 62) == 57...67)
        #expect(WildLevels.band(.legendary, teamLevel: 100) == 95...95)
    }

    @Test func levelRollStaysInTheRange() {
        let band = 21...30
        #expect(WildLevels.level(in: band, roll: 0) == 21)
        #expect(WildLevels.level(in: band, roll: 0.999_999) == 30)
        #expect(WildLevels.level(in: band, roll: 1) == 30)
    }

    /// The bug that started it: a team at level 1 never meets a Salamence.
    @Test func noSalamenceAtTheStart() {
        let pool = PokemonPool(maxGeneration: 9)
        for level in WildLevels.band(.common, teamLevel: 1) {
            for step in 0..<2_000 {
                let id = pool.pick(level: level, roll: Double(step) / 2_000)
                #expect(id != 373 && id != 372)
                #expect(WildLevels.fits(id, level: level), "#\(id) at \(level)")
                // Even when it evolves every time it can.
                let evolved = WildLevels.evolveUp(id, level: level, allowed: { _ in true }, rolls: { 0 })
                #expect(WildLevels.fits(evolved, level: level))
            }
        }
    }

    @Test func everyDrawFitsItsLevel() {
        let pool = PokemonPool(maxGeneration: 9)
        for level in stride(from: 2, through: 95, by: 7) {
            for step in 0..<200 {
                #expect(WildLevels.fits(pool.pick(level: level, roll: Double(step) / 200), level: level))
            }
        }
    }

    @Test func rareLinesAreAQuarterAsLikely() {
        // Bagon weighs 0.25, Pidgey 1: Bagon holds the first fifth of the rolls.
        #expect(WildLevels.pick(from: [371, 16], level: 10, roll: 0.19) == 371)
        #expect(WildLevels.pick(from: [371, 16], level: 10, roll: 0.21) == 16)
        #expect(WildLevels.pick(from: [373], level: 10, roll: 0.5) == nil)
    }

    @Test func linesStepDownToFit() {
        #expect(WildLevels.fitDown(373, level: 12)?.id == 371)      // Salamence → Bagon
        #expect(WildLevels.fitDown(373, level: 35)?.id == 372)      // → Shelgon
        #expect(WildLevels.fitDown(373, level: 50)?.id == 373)
        #expect(WildLevels.fitDown(130, level: 10)?.id == 129)      // Gyarados → Magikarp
        #expect(WildLevels.fitDown(131, level: 10) == nil)          // Lapras has nothing below it
        let perrserker = WildLevels.fitDown(863, level: 10)
        #expect(perrserker?.id == 52)                               // a Meowth…
        #expect(perrserker?.region == .galar)                       // …from Galar
        #expect(WildLevels.fitDown(862, level: 10)?.region == .galar) // Obstagoon → Galarian Zigzagoon
        #expect(WildLevels.fitDown(25, level: 2)?.id == 25)         // Pikachu stays
        #expect(WildLevels.fitDown(26, level: 10, lastSpeciesID: 151)?.id == 25) // Pichu isn't in Gen I
    }

    @Test func firstFormsMayShowUpEvolved() {
        let all: (Int) -> Bool = { _ in true }
        #expect(WildLevels.evolveUp(10, level: 40, allowed: all, rolls: { 0 }) == 12)   // Caterpie → Butterfree
        #expect(WildLevels.evolveUp(10, level: 40, allowed: all, rolls: { 0.9 }) == 10) // stays Caterpie
        #expect(WildLevels.evolveUp(371, level: 40, allowed: all, rolls: { 0 }) == 372) // Bagon → Shelgon, not Salamence
        #expect(WildLevels.evolveUp(371, level: 10, allowed: all, rolls: { 0 }) == 371) // too early
        #expect(WildLevels.evolveUp(52, level: 60, allowed: all, rolls: { 0 }) == 53)   // Meowth → Persian, never Perrserker
        // A themed draw stays on theme (Nincada → Ninjask isn't Ground).
        #expect(WildLevels.evolveUp(290, level: 50, allowed: { $0 == 290 }, rolls: { 0 }) == 290)
    }

    @Test func legendariesWaitForEightBadges() {
        #expect(!WildProgress(teamLevel: 50, badges: 7, isChampion: false).legendariesUnlocked)
        #expect(WildProgress(teamLevel: 20, badges: 8, isChampion: false).legendariesUnlocked)
        #expect(PokemonPool.legendaryIDs.contains(893)) // Zarude
    }

    @Test func legendaryDrawFitsItsLevel() {
        let pool = PokemonPool(maxGeneration: 9)
        for step in 0..<100 {
            let id = pool.pickLegendary(level: 50, indexRoll: Double(step) / 100)
            #expect(id.map { PokemonPool.legendaryIDs.contains($0) && WildLevels.fits($0, level: 50) } == true)
        }
    }

    @Test func championPrizeComesAtTheChampionsLevel() {
        #expect(WildLevels.championPrizeLevel(.kanto) == 61)
        #expect(GymRegion.allCases.allSatisfy { WildLevels.championPrizeLevel($0) <= WildLevels.maxLevel })
    }
}

struct WildEventTests {
    @Test func featuredSpeciesStepDownTheirLine() {
        let swarm = GameEvent(id: "s", name: "Sand Swarm", detail: "", icon: "", boostedTypes: [],
                              featuredSpecies: [443, 443, 443, 444], biasChance: 0.5, shinyBoost: 3)
        #expect(swarm.fitted(level: 10)?.featuredSpecies == [443, 443, 443, 443])
        #expect(swarm.fitted(level: 30)?.featuredSpecies == [443, 443, 443, 444])
        let lapras = GameEvent(id: "o", name: "Outbreak", detail: "", icon: "", boostedTypes: [],
                               featuredSpecies: [131], biasChance: 0.12, shinyBoost: 3)
        #expect(lapras.fitted(level: 10) == nil)
        #expect(lapras.fitted(level: 28)?.featuredSpecies == [131])
    }

    @Test func theOutbreakIsOneYouCanMeet() {
        var day = DateComponents(calendar: .current, year: 2026, month: 12, day: 1).date!
        for _ in 0..<SeasonalEvents.outbreakSpecies.count {
            let outbreak = SeasonalEvents.outbreak(on: day, level: 2)
            #expect(outbreak.featuredSpecies.allSatisfy { WildLevels.fits($0, level: 2) })
            day = Calendar.current.date(byAdding: .day, value: 1, to: day)!
        }
    }

    @Test func typedDrawsRespectTheLevel() {
        let pool = PokemonPool(maxGeneration: 9)
        #expect(EncounterBias.pickSpecies(from: [373, 372, 371], pool: pool, level: 5, roll: 0.9) == 371)
        #expect(EncounterBias.pickSpecies(from: [373], pool: pool, level: 5, roll: 0.5) == nil)
    }
}

struct RaidLevelTests {
    @Test func eachStarHasItsLevel() {
        #expect((1...5).map(RaidLevels.bossLevel) == [12, 20, 35, 50, 65])
    }

    @Test func strongerRaidsOpenWithTheJourney() {
        let start = WildProgress.start
        #expect(RaidLevels.lockReason(stars: 1, progress: start) == nil)
        #expect(RaidLevels.lockReason(stars: 2, progress: start) == "Needs 1 badge")
        #expect(RaidLevels.lockReason(stars: 3, progress: start) == "Needs 3 badges")
        #expect(RaidLevels.lockReason(stars: 4, progress: start) == "Needs 8 badges")
        #expect(RaidLevels.lockReason(stars: 5, progress: start) == "Needs a Champion title")
        let mid = WildProgress(teamLevel: 30, badges: 4, isChampion: false)
        #expect(RaidLevels.lockReason(stars: 3, progress: mid) == nil)
        #expect(RaidLevels.lockReason(stars: 4, progress: mid) != nil)
        let champion = WildProgress(teamLevel: 62, badges: 16, isChampion: true)
        #expect((1...5).allSatisfy { RaidLevels.lockReason(stars: $0, progress: champion) == nil })
        // A Champion who moved region starts again at zero badges: raids stay open.
        let moved = WildProgress(teamLevel: 62, badges: 0, isChampion: true)
        #expect((1...5).allSatisfy { RaidLevels.lockReason(stars: $0, progress: moved) == nil })
    }

    @Test func bossesFitTheirStars() {
        let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)
        for day in 0..<120 {
            let date = t0.addingTimeInterval(Double(day) * 86_400)
            for stars in 1...5 {
                let boss = RaidBossPicker.boss(stars: stars, day: date)
                #expect(WildLevels.fits(boss, level: RaidLevels.bossLevel(stars: stars)), "\(stars)★ #\(boss)")
                #expect(PokemonPool.legendaryIDs.contains(boss) == (stars >= 4), "\(stars)★ #\(boss)")
            }
        }
    }

    /// A raid saved before levels (no "bossLevel" in the file) still opens, at its stars' level.
    @Test func oldRaidsGetTheirStarsLevel() throws {
        let old = RaidState(bossSpeciesID: 6, bossName: "Charizard", bossTypes: ["fire"], stars: 3,
                            maxHP: 22_000, hp: 100, startedAt: Date(), endsAt: Date())
        let data = try JSONEncoder().encode(old)
        #expect(!String(decoding: data, as: UTF8.self).contains("bossLevel"))
        let raid = try JSONDecoder().decode(RaidState.self, from: data)
        #expect(raid.bossLevel == nil)
        #expect(raid.catchLevel == 35)
    }
}

// MARK: - In the game

@MainActor
struct WildLevelGameTests {
    /// An offline PokéAPI (nothing answers), so encounters are offline placeholders.
    private static func offlineRepository() -> PokemonRepository {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pokenotch-wild-\(UUID().uuidString)", isDirectory: true)
        return PokemonRepository(api: PokeAPIClient(transport: StubTransport([:]),
                                                    cache: PokeAPICache(directory: folder.appendingPathComponent("api", isDirectory: true))),
                                 sprites: SpriteCache(transport: StubTransport([:]), root: folder.appendingPathComponent("sprites", isDirectory: true)))
    }

    private func game() throws -> (GameStore, ModelContext) {
        let ctx = ModelContext(try Persistence.makeContainer(inMemory: true))
        ctx.insert(GameSettings())
        ctx.insert(PlayerProgress())
        try ctx.save()
        return (GameStore(context: ctx, repository: Self.offlineRepository(), extras: makeTestExtras(),
                          defaults: makeTestDefaults()), ctx)
    }

    @Test func aCatchJoinsAtItsLevel() async throws {
        let (store, ctx) = try game()
        let partner = addMon(ctx, level: 3, speciesID: 4)
        store.setActive(partner)
        await store.debugSpawnEncounter()
        let encounter = try #require(store.currentEncounter)
        let level = try #require(store.encounterLevel(encounter))
        #expect(WildLevels.band(.common, teamLevel: 3).contains(level))
        #expect(WildLevels.fits(encounter.speciesID, level: level))
        let species = encounter.speciesID
        await store.addCurrentEncounterToBox()
        let caught = try #require(store.allOwned().first { $0.speciesID == species && $0.uuid != partner.uuid })
        #expect(caught.level == level)
        #expect(caught.totalXP == LevelService().cumulativeXP(toReach: level))
        #expect(store.extras.state.encounterLevels.isEmpty)
    }

    @Test func aQueuedEncounterKeepsItsSpeciesAndGetsALevel() throws {
        let (store, ctx) = try game()
        store.setActive(addMon(ctx, level: 3, speciesID: 4))
        ctx.insert(PendingEncounter(pokemonID: 373, speciesID: 373, name: "Salamence", milestoneXP: 5))
        try ctx.save()
        store.refreshEncounter()
        let encounter = try #require(store.currentEncounter)
        #expect(encounter.speciesID == 373)
        #expect(store.encounterLevel(encounter) == 50)
    }

    @Test func legendaryBenchmarksWaitForEightBadges() async throws {
        let (store, ctx) = try game()
        store.setActive(addMon(ctx, level: 40, speciesID: 4))
        let progress = store.xp.playerProgress()
        progress.totalXP = 25_000
        try ctx.save()
        await store.processEncounters()
        #expect(store.pendingEncounters().isEmpty)
        #expect(progress.lastLegendaryBenchmarkXP == 0)

        store.extras.update { $0.badges = Set(GymCatalog.gyms(in: .kanto).map(\.id)) }
        await store.processEncounters()
        let legends = store.pendingEncounters()
        #expect(legends.count == 1) // the two that waited come as one
        #expect(progress.lastLegendaryBenchmarkXP == 20_000)
        let legend = try #require(legends.first)
        #expect(PokemonPool.legendaryIDs.contains(legend.speciesID))
        #expect(store.encounterLevel(legend).map { WildLevels.band(.legendary, teamLevel: 40).contains($0) } == true)
    }

    @Test func raidsAreLockedUntilTheBadgesCome() async throws {
        let (store, ctx) = try game()
        store.setActive(addMon(ctx, level: 10, speciesID: 4))
        #expect(store.raidLockReason(stars: 3) == "Needs 3 badges")
        await store.startRaid(stars: 3)
        #expect(store.raid == nil)
        await store.startRaid(stars: 1)
        #expect(store.raid?.bossLevel == 12)
    }

    @Test func aBeatenRaidBossIsCaughtAtItsLevel() async throws {
        let (store, ctx) = try game()
        store.setActive(addMon(ctx, level: 30, speciesID: 4))
        let now = Date()
        var raid = RaidState(bossSpeciesID: 6, bossName: "Charizard", bossTypes: ["fire", "flying"], stars: 3,
                             maxHP: 22_000, hp: 0, startedAt: now, endsAt: now.addingTimeInterval(3600))
        raid.status = .won
        raid.bossLevel = 35
        store.extras.update { $0.raid = raid }
        await store.claimRaid()
        let boss = try #require(store.pendingEncounters().first { $0.milestoneXP == GameStore.raidEncounterTag })
        #expect(store.encounterLevel(boss) == 35)
    }

    @Test func encounterLevelsSurviveTheSaveFile() throws {
        var state = GameExtrasState()
        state.encounterLevels = ["A": 12]
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(GameExtrasState.self, from: data).encounterLevels == ["A": 12])
        #expect(try JSONDecoder().decode(GameExtrasState.self, from: Data("{}".utf8)).encounterLevels.isEmpty)
    }
}
