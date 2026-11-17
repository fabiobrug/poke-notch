//
//  NewSystemsTests.swift
//  PokeNotchTests
//
//  Encounter flavour, Day Care & eggs, Pokédex, Battle Tower, Mega Evolution and
//  GitHub activity rewards. No network: integration tests inject cached data.
//

import Foundation
import SwiftData
import Testing
@testable import PokeNotch

struct EncounterFlavorTests {
    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    @Test func seasonalEventsFollowTheCalendar() {
        #expect(SeasonalEvents.active(on: date(2026, 12, 10)).contains { $0.name == "Winter Festival" })
        #expect(SeasonalEvents.active(on: date(2026, 10, 31)).contains { $0.name == "Halloween" })
        #expect(SeasonalEvents.active(on: date(2027, 2, 14)).contains { $0.name == "Lovely Week" })
        // 2026-11-18 is a Wednesday: nothing on.
        #expect(SeasonalEvents.active(on: date(2026, 11, 18)).isEmpty)
        // Saturday 2026-11-21: Community Day.
        let community = SeasonalEvents.active(on: date(2026, 11, 21)).first
        #expect(community?.name == "Community Day")
        #expect(community?.shinyBoost == 8)
        // The featured species is the same all weekend.
        #expect(SeasonalEvents.communityDaySpecies(on: date(2026, 11, 21)) == SeasonalEvents.communityDaySpecies(on: date(2026, 11, 22)))
    }

    @Test func languageHabitats() {
        #expect(LanguageHabitat.types(for: "Rust") == ["steel"])
        #expect(LanguageHabitat.types(for: "Swift").contains("flying"))
        #expect(LanguageHabitat.types(for: "Brainfuck").isEmpty)
        #expect(LanguageHabitat.types(for: nil).isEmpty)
    }

    @Test func flavorPicksInPriorityOrder() {
        var ctx = EncounterContext(timeOfDay: .night)
        #expect(EncounterBias.flavor(ctx, roll: 0.1, pickRoll: 0.2) == .type("ghost", note: "It came out in the dark"))
        #expect(EncounterBias.flavor(ctx, roll: 0.9, pickRoll: 0.2) == .none)
        ctx.habitatTypes = ["steel"]
        ctx.habitatLabel = "Rust"
        #expect(EncounterBias.flavor(ctx, roll: 0.1, pickRoll: 0.2) == .type("steel", note: "Found near your Rust code"))
        #expect(EncounterBias.flavor(EncounterContext.neutral, roll: 0, pickRoll: 0) == .none)
    }

    @Test func typePicksStayInsideThePool() {
        let pool = PokemonPool(maxGeneration: 1)
        #expect(EncounterBias.pickSpecies(from: [150, 92, 999], pool: pool, roll: 0) == 92) // Mewtwo legendary, 999 out of gen
        #expect(EncounterBias.pickSpecies(from: [999], pool: pool, roll: 0) == nil)
    }
}

struct BreedingTests {
    private func info(_ id: Int, _ groups: [String], base: Int? = nil, cycles: Int = 20, legendary: Bool = false) -> SpeciesBreedInfo {
        SpeciesBreedInfo(speciesID: id, eggGroups: groups, isLegendary: legendary, baseSpeciesID: base ?? id, eggCycles: cycles)
    }

    @Test func pairingsFollowTheGames() {
        let charizard = info(6, ["monster", "dragon"], base: 4)
        let charmander = info(4, ["monster", "dragon"])
        let gyarados = info(130, ["water2", "dragon"], base: 129, cycles: 5)
        let pikachu = info(25, ["ground", "fairy"], base: 172, cycles: 10)
        let ditto = info(132, ["ditto"])
        let mewtwo = info(150, ["no-eggs"], legendary: true)

        let same = BreedingRules.pairing(charizard, charmander)
        #expect(same.compatible && same.eggSpeciesID == 4 && same.charactersPerEgg == BreedingRules.sameSpeciesCharacters)
        let group = BreedingRules.pairing(gyarados, charizard)
        #expect(group.compatible && group.eggSpeciesID == 129)
        let withDitto = BreedingRules.pairing(ditto, pikachu)
        #expect(withDitto.compatible && withDitto.eggSpeciesID == 172 && withDitto.eggCycles == 10)
        #expect(!BreedingRules.pairing(pikachu, charizard).compatible)
        #expect(!BreedingRules.pairing(mewtwo, ditto).compatible)
        #expect(!BreedingRules.pairing(ditto, ditto).compatible)
    }

    @Test func keystrokesHatchEggs() {
        #expect(BreedingRules.stepsToHatch(eggCycles: 20) == 2_560)
        var eggs = [Egg(speciesID: 4, stepsNeeded: 100), Egg(speciesID: 7, stepsNeeded: 1_000)]
        let ready = BreedingRules.advance(&eggs, characters: 150)
        #expect(ready.map(\.speciesID) == [4])
        #expect(eggs[0].isReady && eggs[1].steps == 150)
        #expect(BreedingRules.advance(&eggs, characters: 10).isEmpty) // already-ready eggs aren't reported twice
        #expect(BreedingRules.streakGivesEgg(streak: 14))
        #expect(!BreedingRules.streakGivesEgg(streak: 13))
    }
}

struct PokedexTests {
    @Test func regionsAndMilestones() {
        #expect(PokedexRegion.region(of: 25) == .kanto)
        #expect(PokedexRegion.region(of: 1025) == .paldea)
        let required = PokedexRules.required(.kanto)
        #expect(!required.contains(150) && required.count == 146)
        let caught = Set(required.prefix(37))
        let progress = PokedexRules.progress(.kanto, seen: [150], caught: caught)
        #expect(progress.seen == 38)
        let rewards = PokedexRules.newRewards(progress, paid: [])
        #expect(rewards.map(\.percent) == [25])
        #expect(PokedexRules.newRewards(progress, paid: ["kanto-25"]).isEmpty)
    }
}

struct TowerTests {
    @Test func opponentsAreStableAndTheTycoonMegaEvolves() {
        let a = TowerRules.opponent(streak: 3, seed: 42)
        #expect(a == TowerRules.opponent(streak: 3, seed: 42))
        #expect(a.roster.count == 3 && Set(a.roster).count == 3 && !a.isTycoon)
        let tycoon = TowerRules.opponent(streak: 6, seed: 42)
        #expect(tycoon.isTycoon && tycoon.megaIndex == 2)
        #expect(TowerRules.megaAces.contains(tycoon.roster[2]))
    }

    @Test func streakRewards() {
        #expect(TowerRules.reward(afterWinStreak: 7) == .megaStone)
        #expect(TowerRules.reward(afterWinStreak: 21) == .mysteryEgg)
        #expect(TowerRules.reward(afterWinStreak: 49) == .shinyEncounter)
        #expect(TowerRules.reward(afterWinStreak: 5) == nil)
        #expect(TowerRules.candy(afterWinStreak: 14) == 3)
        #expect(!TowerRules.isUnlocked(champions: []))
    }
}

struct MegaRulesTests {
    static let stones = ["charizardite-x", "charizardite-y", "blastoisinite", "latiasite", "latiosite", "garchompite",
                         "garchompite-z", "absolite", "absolite-z", "meowsticite", "heracronite", "dragoninite", "dragalgite"]

    @Test func stonesMatchTheirForms() {
        #expect(MegaRules.stone(forForm: "charizard-mega-y", speciesSlug: "charizard", stoneSlugs: Self.stones).slug == "charizardite-y")
        #expect(MegaRules.stone(forForm: "blastoise-mega", speciesSlug: "blastoise", stoneSlugs: Self.stones).name == "Blastoisinite")
        #expect(MegaRules.stone(forForm: "latios-mega", speciesSlug: "latios", stoneSlugs: Self.stones).slug == "latiosite")
        #expect(MegaRules.stone(forForm: "garchomp-mega", speciesSlug: "garchomp", stoneSlugs: Self.stones).slug == "garchompite")
        #expect(MegaRules.stone(forForm: "garchomp-mega-z", speciesSlug: "garchomp", stoneSlugs: Self.stones).slug == "garchompite-z")
        #expect(MegaRules.stone(forForm: "meowstic-male-mega", speciesSlug: "meowstic", stoneSlugs: Self.stones).slug == "meowsticite")
        #expect(MegaRules.stone(forForm: "dragonite-mega", speciesSlug: "dragonite", stoneSlugs: Self.stones).slug == "dragoninite")
        #expect(MegaRules.stone(forForm: "kyogre-primal", speciesSlug: "kyogre", stoneSlugs: Self.stones).name == "Blue Orb")
        #expect(MegaRules.stone(forForm: "pikachu-mega", speciesSlug: "pikachu", stoneSlugs: Self.stones).slug == nil)
    }

    @Test func namesLevelsAndGauge() {
        #expect(MegaRules.displayName(form: "charizard-mega-x", speciesSlug: "charizard", speciesName: "Charizard") == "Mega Charizard X")
        #expect(MegaRules.displayName(form: "groudon-primal", speciesSlug: "groudon", speciesName: "Groudon") == "Primal Groudon")
        #expect(MegaRules.megaLevel(surges: 0) == 1 && MegaRules.megaLevel(surges: 7) == 2 && MegaRules.megaLevel(surges: 30) == 3)
        #expect(MegaRules.surgeDuration(level: 3) > MegaRules.surgeDuration(level: 1))
        #expect(MegaRules.fill(gauge: 0, characters: 3_000) == 0.5)
        #expect(MegaRules.fill(gauge: 0.9, commits: 1) == 1)
        #expect(MegaRules.ringUnlocked(badgeCount: 8) && !MegaRules.ringUnlocked(badgeCount: 7))
    }

    @Test func blockReasonsInOrder() {
        let form = MegaForm(formName: "lucario-mega", pokemonID: 10059, displayName: "Mega Lucario", types: ["fighting", "steel"],
                            stats: .fallback, spritePath: nil, shinySpritePath: nil, stoneName: "Lucarionite", stoneSlug: "lucarionite")
        #expect(MegaRules.block(hasRing: false, form: form, hasStone: true, affection: 255, gauge: 1, active: false) == .noRing)
        #expect(MegaRules.block(hasRing: true, form: form, hasStone: false, affection: 255, gauge: 1, active: false) == .noStone("Lucarionite"))
        #expect(MegaRules.block(hasRing: true, form: form, hasStone: true, affection: 120, gauge: 1, active: false) == .weakBond(120))
        #expect(MegaRules.block(hasRing: true, form: form, hasStone: true, affection: 220, gauge: 0.5, active: false) == .gaugeNotFull(0.5))
        #expect(MegaRules.block(hasRing: true, form: form, hasStone: true, affection: 220, gauge: 1, active: false) == nil)
    }

    @Test func engineMegaEvolvesOncePerSide() {
        let stats = BattleStats.compute(base: .fallback, level: 50)
        let megaStats = BattleStats.compute(base: BaseStats(hp: 70, attack: 145, defense: 88, spAttack: 140, spDefense: 70, speed: 112), level: 50)
        let mega = MegaTransform(name: "Mega Lucario", types: ["fighting", "steel"], stats: megaStats, spritePath: "mega.png")
        let player = [Combatant(id: "a", name: "Lucario", types: ["fighting", "steel"], level: 50, stats: stats, spritePath: nil, mega: mega),
                      Combatant(id: "b", name: "Other", types: ["normal"], level: 50, stats: stats, spritePath: nil, mega: mega)]
        let opponent = [Combatant(id: "c", name: "Snorlax", types: ["normal"], level: 50, stats: stats, spritePath: nil)]
        var engine = BattleEngine(player: player, opponent: opponent, seed: 7)
        let events = engine.runToEnd()
        let megas = events.filter { if case .megaEvolve = $0 { return true } else { return false } }
        #expect(megas.count == 1)
        #expect(engine.team(.player)[0].name == "Mega Lucario")
        #expect(engine.team(.player)[0].stats == megaStats)
    }
}

@MainActor
struct NewSystemsStoreTests {
    private func lucarioForm() -> MegaForm {
        MegaForm(formName: "lucario-mega", pokemonID: 10059, displayName: "Mega Lucario", types: ["fighting", "steel"],
                 stats: .fallback, spritePath: "/tmp/mega.png", shinySpritePath: nil, stoneName: "Lucarionite", stoneSlug: "lucarionite")
    }

    @Test func megaSurgeLifecycle() throws {
        let (store, ctx) = try makeStore()
        let lucario = addMon(ctx, level: 40, speciesID: 448, types: ["fighting", "steel"])
        store.setActive(lucario)
        store.extras.update {
            $0.mega.forms[448] = [self.lucarioForm()]
            $0.mega.hasRing = true
        }
        #expect(store.megaBlock(for: lucario) == .noStone("Lucarionite"))
        store.grantMegaStone(lucarioForm(), reason: "Test.")
        store.setAffection(230, for: lucario.uuid)
        #expect(store.megaBlock(for: lucario) == .gaugeNotFull(0))
        store.fillMegaGauge(characters: 6_000)
        #expect(store.megaReady)

        let start = Date()
        #expect(store.activateMega(now: start))
        #expect(store.megaGauge == 0)
        #expect(store.activeMegaForm(now: start)?.displayName == "Mega Lucario")
        #expect(store.collapsedPartnerSpritePath(now: start) == "/tmp/mega.png")
        #expect(store.megaXPBonus(now: start) == 0.25)
        #expect(store.perkXPMultiplier(now: start) >= 1.25)
        // The gauge doesn't fill during a surge.
        store.fillMegaGauge(characters: 6_000, now: start)
        #expect(store.megaGauge == 0)

        let end = start.addingTimeInterval(MegaRules.surgeDuration(level: 1) + 1)
        store.expireMegaIfNeeded(now: end)
        #expect(store.activeMega(now: end) == nil)
        #expect(store.extras.state.mega.surges[lucario.uuid] == 1)
    }

    @Test func eightBadgesGiveTheMegaRing() throws {
        let (store, _) = try makeStore()
        store.extras.update { $0.badges = Set(GymCatalog.all.prefix(7).map(\.id)) }
        store.checkMegaRing()
        #expect(!store.hasMegaRing)
        store.extras.update { $0.badges.insert(GymCatalog.all[7].id) }
        store.checkMegaRing()
        #expect(store.hasMegaRing)
    }

    @Test func dayCareFindsEggsAndTypingHatchesThem() throws {
        let (store, ctx) = try makeStore()
        let a = addMon(ctx, speciesID: 4)
        let b = addMon(ctx, speciesID: 5)
        store.extras.update {
            $0.nursery.dayCare = [a.uuid, b.uuid]
            $0.nursery.pairing = DayCarePairing(pair: [a.uuid, b.uuid], compatible: true, eggSpeciesID: 4,
                                                charactersPerEgg: 1_000, message: "", eggCycles: 1)
        }
        store.nurseryTick(characters: 999)
        #expect(store.nursery.eggs.isEmpty)
        store.nurseryTick(characters: 1)
        #expect(store.nursery.eggs.count == 1)
        #expect(store.nursery.eggs[0].stepsNeeded == BreedingRules.stepsToHatch(eggCycles: 1))
        store.nurseryTick(characters: BreedingRules.stepsToHatch(eggCycles: 1))
        #expect(store.hatchReady)
        #expect(store.pendingHatch?.speciesID == 4)
    }

    @Test func partnerCantGoToTheDayCare() throws {
        let (store, ctx) = try makeStore()
        let partner = addMon(ctx)
        store.setActive(partner)
        #expect(store.dayCareBlockReason(partner) != nil)
    }

    @Test func choosingADayCareResidentTakesItBack() throws {
        let (store, ctx) = try makeStore()
        let partner = addMon(ctx, speciesID: 1)
        store.setActive(partner)
        let a = addMon(ctx, speciesID: 4)
        let b = addMon(ctx, speciesID: 7)
        store.extras.update { $0.nursery.dayCare = [a.uuid, b.uuid] }
        store.setActive(a)
        #expect(!store.isInDayCare(a))
        #expect(store.setInTeam(b, true))
        #expect(!store.isInDayCare(b))
    }

    @Test func gitHubActivityIsRewardedOnce() throws {
        let (store, _) = try makeStore()
        let candy = store.candy
        #expect(store.awardGitHubActivity(.pullRequestMerged, itemID: 99))
        #expect(!store.awardGitHubActivity(.pullRequestMerged, itemID: 99))
        #expect(store.awardGitHubActivity(.review, itemID: 99)) // different kind, same id
        #expect(store.candy == candy + 2)
        #expect(store.extras.state.gitHub.prsMerged == 1)
        #expect(store.xp.playerProgress().totalXP > 0)
    }

    @Test func dexRewardsPayOnce() throws {
        let (store, _) = try makeStore()
        let candy = store.candy
        store.extras.update { $0.caughtSpecies = Set(PokedexRules.required(.kanto).prefix(37)) }
        store.checkDexRewards()
        #expect(store.candy == candy + 5)
        store.checkDexRewards()
        #expect(store.candy == candy + 5)
    }
}
