//
//  LeagueNetworkTests.swift
//  PokeNotchTests
//
//  The Pokémon League Network: hierarchy and ranking, PDL and rank changes,
//  challenger templates, the auto-defense estimate, pacing, world news, save
//  compatibility, and the whole climb through GameStore (no network: base stats
//  are pre-seeded and challenger types come from the offline pool).
//

import Foundation
import Testing
@testable import PokeNotch

struct LeagueNetworkRulesTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func pdlAndGymLevelFollowTheBalanceTable() {
        #expect(LeagueBalance.pdlDelta(kind: .regular, won: true) == 15)
        #expect(LeagueBalance.pdlDelta(kind: .tough, won: true) == 30)
        #expect(LeagueBalance.pdlDelta(kind: .regular, won: false) == -20)
        #expect(LeagueBalance.pdlDelta(kind: .rival, won: false) == -40)
        #expect(LeagueBalance.gymLevel(wins: 0) == 1)
        #expect(LeagueBalance.gymLevel(wins: 5) == 2)
        #expect(LeagueBalance.gymLevel(wins: 159) == 9)
        #expect(LeagueBalance.gymLevel(wins: 5_000) == 10)
    }

    @Test func everyRegionHasEightLeadersFourEliteAndAChampion() {
        for region in GymRegion.allCases {
            let npcs = LeagueHierarchy.npcs(region)
            #expect(npcs.filter { $0.rank == .gymLeader }.count == 8)
            #expect(npcs.filter { $0.rank == .eliteFour }.count == 4)
            #expect(npcs.filter { $0.rank == .champion }.count == 1)
            #expect(Set(npcs.map(\.id)).count == npcs.count)
            #expect(npcs.allSatisfy { TrainerArt.isValidID($0.sprite) && !$0.roster.isEmpty })
        }
        #expect(LeagueHierarchy.npcs(.galar).contains { $0.name == "Mustard" && $0.rank == .eliteFour })
        #expect(LeagueHierarchy.spriteID("Lt. Surge") == "ltsurge")
        #expect(LeagueHierarchy.spriteID("Crasher Wake") == "crasherwake")
        #expect(LeagueHierarchy.spriteID("Tate & Liza") == "tateandliza-gen3")
    }

    @Test func foundingAGymTakesTheSameTypeLeadersSeat() {
        #expect(LeagueHierarchy.replacedLeader(region: .johto, type: "ghost")?.name == "Morty")
        #expect(LeagueHierarchy.replacedLeader(region: .kanto, type: "rock")?.name == "Brock")
        // No Ghost gym in Kanto: the first gym's leader hands over.
        #expect(LeagueHierarchy.replacedLeader(region: .kanto, type: "ghost")?.name == "Brock")
    }

    private func founded(_ region: GymRegion, type: String, rank: LeagueRank = .gymLeader, pdl: Int = 500) -> RegionLeagueState {
        var s = RegionLeagueState()
        s.gym = PlayerGym(name: "Test Gym", type: type, badgeName: "B", badgeArt: 1, look: 0, foundedAt: now,
                          replacedLeaderID: LeagueHierarchy.replacedLeader(region: region, type: type)?.id ?? "")
        s.rank = rank
        s.pdl = pdl
        return s
    }

    @Test func rankingPutsYouInYourTier() {
        let empty = LeagueHierarchy.ranking(region: .kanto, state: RegionLeagueState(), playerName: "Me", playerSprite: "red")
        #expect(empty.count == 13 && empty[0].rank == .champion && !empty.contains(where: \.isPlayer))

        var s = founded(.kanto, type: "ghost")
        var rows = LeagueHierarchy.ranking(region: .kanto, state: s, playerName: "Me", playerSprite: "red")
        #expect(rows.count == 13)
        #expect(!rows.contains { $0.name == "Brock" })
        let me = rows.firstIndex(where: \.isPlayer)!
        #expect(me >= 5 && rows[me].rank == .gymLeader)

        // Promoted over the weakest Elite Four member.
        let target = LeagueHierarchy.promotionTarget(region: .kanto, state: s)!
        #expect(target.rank == .eliteFour && target.name == "Lorelei")
        s.rank = .eliteFour
        s.displacedNPC = target.id
        rows = LeagueHierarchy.ranking(region: .kanto, state: s, playerName: "Me", playerSprite: "red")
        #expect(rows.contains { $0.name == "Brock" })          // back at his gym
        #expect(!rows.contains { $0.name == "Lorelei" })
        #expect(rows.filter { $0.rank == .eliteFour }.count == 4)
        #expect(LeagueHierarchy.promotionTarget(region: .kanto, state: s)?.rank == .champion)

        s.rank = .champion
        s.displacedNPC = LeagueHierarchy.npcs(.kanto).first { $0.rank == .champion }!.id
        rows = LeagueHierarchy.ranking(region: .kanto, state: s, playerName: "Me", playerSprite: "red")
        #expect(rows[0].isPlayer)
        #expect(rows.contains { $0.name == "Lorelei" })
        #expect(LeagueHierarchy.position(region: .kanto, state: s) == 1)
        #expect(LeagueHierarchy.promotionTarget(region: .kanto, state: s) == nil)
    }

    @Test func newsDriftMovesTheRanking() {
        var s = founded(.kanto, type: "ghost")
        let misty = LeagueHierarchy.npcs(.kanto).first { $0.name == "Misty" }!
        let before = LeagueHierarchy.rating(misty, in: s)
        s.npcRating[misty.id] = 40
        #expect(LeagueHierarchy.rating(misty, in: s) == before + 40)
    }

    @Test func poolKnowsTypesOffline() {
        let all = Set(TypeChart.allTypes)
        #expect(LeaguePool.all.allSatisfy { !$0.types.isEmpty && Set($0.types).isSubset(of: all) })
        #expect(LeaguePool.types(of: 94) == ["ghost", "poison"])
        let counters = LeaguePool.counters(of: "ghost")
        #expect(counters.contains("dark") && counters.contains("ghost") && !counters.contains("normal"))
        // Every type has someone in the pool.
        for type in TypeChart.allTypes { #expect(LeaguePool.all.contains { $0.types.contains(type) }) }
    }

    @Test func challengersScaleWithRankAndKind() {
        for seed in UInt64(1)...150 {
            let regular = LeagueChallengers.make(kind: .regular, rank: .gymLeader, gymType: "ghost", teamLevel: 50,
                                                 rival: nil, lastSpeciesID: 493, seed: seed, now: now)
            #expect(regular.team.count == 3)
            #expect(regular.team.allSatisfy { (48...50).contains($0.level) && $0.species <= 493 })
            #expect(Set(regular.team.map(\.species)).count == regular.team.count)
            #expect((1...5).contains(regular.stars))

            let champ = LeagueChallengers.make(kind: .title, rank: .champion, gymType: "ghost", teamLevel: 60,
                                               rival: nil, lastSpeciesID: 1025, seed: seed, now: now)
            #expect(champ.team.count == 6)
            let bonus = LeagueBalance.rankLevelBonus(.champion) + LeagueBalance.hardLevelBonus
            #expect(champ.team.allSatisfy { (58 + bonus...60 + bonus).contains($0.level) })
            #expect(champ.training > regular.training)
            #expect(champ.title == "Challenger")
        }
    }

    @Test func counterTeamsLeanOnSuperEffectiveTypes() {
        var counterMons = 0, total = 0
        let counters = Set(LeaguePool.counters(of: "ghost"))
        for seed in UInt64(1)...300 {
            var rng = SeededGenerator(seed: seed)
            let ids = LeagueChallengers.pickTeam(archetype: .counter, gymType: "ghost", favoredType: nil, count: 3,
                                                 lastSpeciesID: 1025, rng: &rng)
            total += ids.count
            counterMons += ids.filter { !counters.isDisjoint(with: LeaguePool.types(of: $0) ?? []) }.count
        }
        #expect(Double(counterMons) / Double(total) > 0.6)
    }

    @Test func rivalsComeBackStronger() {
        var rival = LeagueChallengers.rival(index: 0)
        let first = LeagueChallengers.make(kind: .rival, rank: .gymLeader, gymType: "ghost", teamLevel: 40,
                                           rival: rival, lastSpeciesID: 1025, seed: 7, now: now)
        rival.meetings = 3
        rival.lastMet = now.addingTimeInterval(-10 * 86_400)
        let later = LeagueChallengers.make(kind: .rival, rank: .gymLeader, gymType: "ghost", teamLevel: 40,
                                           rival: rival, lastSpeciesID: 1025, seed: 7, now: now)
        #expect(first.rivalID == rival.id && first.title == "Rival")
        #expect(later.team.count > first.team.count)
        #expect(later.level > first.level)
        #expect(later.training > first.training)
        #expect(later.line.contains("weeks of training"))
        #expect(first.stars <= 3)
    }

    @Test func starsReadLikeDifficulty() {
        #expect(LeagueChallengers.stars(levelEdge: 0, training: 0, kind: .regular) == 1)
        #expect(LeagueChallengers.stars(levelEdge: 2, training: 0.08, kind: .rival) == 2)
        #expect(LeagueChallengers.stars(levelEdge: 5, training: 0.14, kind: .tough) == 4)
        #expect(LeagueChallengers.stars(levelEdge: 8, training: 0.20, kind: .title) == 5)
    }

    @Test func seatHoldersUseTheirRealTeam() {
        let lance = LeagueHierarchy.npcs(.kanto).first { $0.name == "Lance" }!
        let foe = LeagueChallengers.seatHolder(lance, teamLevel: 30)
        #expect(foe.team.map(\.species) == lance.roster)
        #expect(foe.team.allSatisfy { $0.level >= lance.baseLevel })
        #expect(foe.npcID == lance.id && foe.title == "Elite Four")
        let strong = LeagueChallengers.seatHolder(lance, teamLevel: 99)
        #expect(strong.team.allSatisfy { $0.level == 100 })
    }

    private func mon(_ level: Int, _ types: [String], power: Int = 100) -> StrengthMon {
        let base = BaseStats(hp: power, attack: power, defense: power, spAttack: power, spDefense: power, speed: power)
        return StrengthMon(name: "x", level: level, types: types, stats: BattleStats.compute(base: base, level: level))
    }

    @Test func autoBattleWeighsLevelsTypesAndNumbers() {
        let even = AutoBattle.winChance(player: [mon(50, ["normal"])], foe: [mon(50, ["normal"])])
        #expect(abs(even - 0.5) < 0.01)
        #expect(AutoBattle.winChance(player: [mon(70, ["normal"])], foe: [mon(40, ["normal"])]) > 0.9)
        let edge = AutoBattle.winChance(player: [mon(50, ["water"])], foe: [mon(50, ["fire"])])
        #expect(edge > 0.6)
        #expect(AutoBattle.winChance(player: [mon(50, ["fire"])], foe: [mon(50, ["water"])]) < 0.4)
        #expect(AutoBattle.winChance(player: [mon(50, ["normal"]), mon(50, ["normal"])], foe: [mon(50, ["normal"])]) > 0.8)
        #expect(AutoBattle.winChance(player: [], foe: [mon(5, ["normal"])]) == 0)
        let out = AutoBattle.resolve(player: [mon(50, ["water"])], foe: [mon(50, ["fire"])], roll: 0)
        #expect(out.won && out.reason == .typeEdge)
    }

    @Test func autoSummariesAreHonest() {
        let foe = LeagueFoe(name: "Rick", title: "Bug Catcher", sprite: "bugcatcher-gen4dp", archetype: .speed,
                            team: [FoeMon(species: 123, level: 30)], training: 0, stars: 1, line: "")
        let won = AutoBattle.summary(.init(won: true, chance: 0.8, reason: .typeEdge), foe: foe, ace: "Gengar",
                                     gymName: "Kizz's Ghost Gym", delta: 15)
        #expect(won == "Bug Catcher Rick challenged Kizz's Ghost Gym. Your Gengar led the defense — your type matchups decided it. Defended! +15 PDL.")
        let lost = AutoBattle.summary(.init(won: false, chance: 0.2, reason: .levelGap), foe: foe, ace: nil,
                                      gymName: "G", delta: -20)
        #expect(lost.contains("earned your badge") && lost.contains("-20 PDL"))
    }

    @Test func absenceNeverFloods() {
        #expect(LeagueSchedule.due(last: nil, now: now, interval: 3600, cap: 3) == 0)
        #expect(LeagueSchedule.due(last: now.addingTimeInterval(-3599), now: now, interval: 3600, cap: 3) == 0)
        #expect(LeagueSchedule.due(last: now.addingTimeInterval(-7200), now: now, interval: 3600, cap: 3) == 2)
        #expect(LeagueSchedule.due(last: now.addingTimeInterval(-30 * 86_400), now: now, interval: 3600, cap: 3) == 3)
        #expect(LeagueSchedule.due(last: now.addingTimeInterval(100), now: now, interval: 3600, cap: 3) == 0)
    }

    @Test func worldNewsOnlyClaimsWhatItChanges() {
        let s = founded(.johto, type: "ghost")
        var met = LeagueChallengers.rival(index: 0)
        met.meetings = 2
        let seats = Set(LeagueHierarchy.seats(region: .johto, state: s).map(\.id))
        for seed in UInt64(1)...300 {
            let news = WorldNews.make(region: .johto, state: s, rivals: [met], seed: seed)
            #expect(!news.text.isEmpty)
            if let change = news.ratingChange { #expect(seats.contains(change.id)) }
            if let id = news.rivalReturning { #expect(id == met.id) }
            #expect(news == WorldNews.make(region: .johto, state: s, rivals: [met], seed: seed))
        }
    }

    @Test func oldSavesLoad() throws {
        let extras = try JSONDecoder().decode(GameExtrasState.self, from: Data(#"{"candy": 3}"#.utf8))
        #expect(extras.leagueNetwork == LeagueNetworkState())
        let partial = try JSONDecoder().decode(RegionLeagueState.self, from: Data(#"{"pdl": 720}"#.utf8))
        #expect(partial.pdl == 720 && partial.rank == .gymLeader && !partial.isFounded)
        var s = founded(.hoenn, type: "water", rank: .champion, pdl: 640)
        s.pending = [LeagueChallenge(kind: .title, foe: LeagueChallengers.make(kind: .title, rank: .champion, gymType: "water",
                                                                                teamLevel: 50, rival: nil, lastSpeciesID: 1025,
                                                                                seed: 3, now: now),
                                     createdAt: now, expiresAt: nil)]
        let round = try JSONDecoder().decode(RegionLeagueState.self, from: JSONEncoder().encode(s))
        #expect(round == s)
    }

    @Test func everyGymLookHasArtAndEveryTypeASuggestion() {
        let arts = GymLook.allCases.map(\.art) + EliteRoomLook.allCases.map(\.art) + ChampionRoomLook.allCases.map(\.art)
        #expect(arts.allSatisfy(GymBackdropArt.isValidArt))
        #expect(Set(arts.map(GymBackdropArt.fileName)).count == arts.count)
        #expect(GymBackdropArt.fileName("fx/bg-beach.png") == "bg-beach.png")
        #expect(!GymBackdropArt.isValidArt("fx/../secret.png") && !GymBackdropArt.isValidArt("https://evil/bg-x.png"))
        #expect(GymLook.suggested(for: "fire") == .volcano && GymLook.suggested(for: "ice") == .iceCave)
        #expect(GymLook.suggested(for: "water") == .beach && GymLook.suggested(for: "normal") == .city)
    }

    @Test func olderGymsLoadWithDefaultRoomsAndLines() throws {
        let json = #"{"name":"Old","type":"fire","badgeName":"B","badgeArt":3,"look":2,"foundedAt":0,"replacedLeaderID":"x"}"#
        let gym = try JSONDecoder().decode(PlayerGym.self, from: Data(json.utf8))
        #expect(gym.look == 2 && gym.eliteLook == 0 && gym.championLook == 0 && gym.badgeTint == 0 && gym.title.isEmpty)
        #expect(gym.room(for: .gymLeader) == 2 && gym.intro == GymPresets.introLine(type: "fire"))
        let old = try JSONDecoder().decode(LeagueNetworkState.self, from: Data(#"{"gymsFounded":2}"#.utf8))
        #expect(old.activeRegion == nil && old.gymsFounded == 2)
    }
}

@MainActor
struct LeagueNetworkStoreTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// A store that has beaten Kanto and Johto, with base stats cached (no network).
    private func makeLeagueStore() throws -> (GameStore, OwnedPokemon, OwnedPokemon, OwnedPokemon) {
        let (store, ctx) = try makeStore()
        let gengar = addMon(ctx, level: 60, speciesID: 94, types: ["ghost", "poison"], active: true)
        let mismagius = addMon(ctx, level: 58, speciesID: 429, types: ["ghost"])
        let venusaur = addMon(ctx, level: 55, speciesID: 3, types: ["grass", "poison"])
        store.extras.update { s in
            s.champions = ["kanto", "johto"]
            for id in [94, 429, 3] + LeaguePool.all.map(\.id) { s.baseStats[id] = .fallback }
        }
        return (store, gengar, mismagius, venusaur)
    }

    @Test func foundingAGymStartsYourClimb() throws {
        let (store, _, _, _) = try makeLeagueStore()
        #expect(store.unlockedNetworkRegions == [.kanto, .johto])
        store.foundGym(region: .hoenn, name: "Nope", type: "ghost", badgeName: "", badgeArt: 1, look: 0, now: now)
        #expect(!store.regionLeague(.hoenn).isFounded)          // Hoenn's League isn't beaten

        store.foundGym(region: .kanto, name: "", type: "ghost", badgeName: "", badgeArt: 3, look: 1, now: now)
        let r = store.regionLeague(.kanto)
        #expect(r.isFounded && r.rank == .gymLeader && r.pdl == LeagueBalance.startPDL)
        #expect(r.gym?.name == "Trainer's Ghost Gym" && r.gym?.badgeName == "Phantom Badge")
        #expect(r.gym?.replacedLeaderID.hasSuffix("brock") == true)
        #expect(store.network.gymsFounded == 1 && store.network.legacy.count == 1)
        #expect(r.news.first?.personal == true)
        #expect(store.network.lastArrivalAt != nil)
    }

    @Test func oneCareerWithAMonotypeTeam() throws {
        let (store, gengar, mismagius, venusaur) = try makeLeagueStore()
        store.foundGym(region: .kanto, name: "", type: "ghost", badgeName: "", badgeArt: 1, look: 0, now: now)
        #expect(store.leagueCareer == .kanto && store.network.activeRegion == "kanto")
        // A second gym elsewhere is refused: you move instead.
        store.foundGym(region: .johto, name: "", type: "poison", badgeName: "", badgeArt: 1, look: 0, now: now)
        #expect(!store.regionLeague(.johto).isFounded)

        #expect(store.leagueTeamBlockReason(venusaur, region: .kanto) != nil)       // not Ghost
        store.addToLeagueTeam(gengar, region: .kanto)
        store.addToLeagueTeam(mismagius, region: .kanto)
        #expect(store.leagueTeam(.kanto).map(\.uuid) == [gengar.uuid, mismagius.uuid])
        #expect(store.leagueCandidates(.kanto).isEmpty)
        store.setLeagueAce(mismagius, region: .kanto)
        #expect(store.leagueAce(.kanto)?.uuid == mismagius.uuid)
        store.removeFromLeagueTeam(mismagius, region: .kanto)
        #expect(store.leagueAce(.kanto)?.uuid == gengar.uuid)
        #expect(store.activeLeagueRegions == [.kanto])
    }

    @Test func yourAceMayBeAnyTypeButOnlyOne() throws {
        let (store, gengar, mismagius, venusaur) = try makeLeagueStore()
        store.foundGym(region: .kanto, name: "", type: "ghost", badgeName: "", badgeArt: 1, look: 0, now: now)
        store.addToLeagueTeam(mismagius, region: .kanto)
        #expect(store.leagueTeamBlockReason(venusaur, region: .kanto)?.hasPrefix("Only your ace") == true)
        #expect(store.leagueAceCandidates(.kanto).map(\.uuid) == [venusaur.uuid])     // Gengar is Ghost

        // Venusaur (Grass) joins as the ace and leads.
        store.setLeagueAce(venusaur, region: .kanto)
        #expect(store.leagueTeam(.kanto).map(\.uuid) == [venusaur.uuid, mismagius.uuid])
        #expect(store.leagueAceIsOffType(.kanto))
        store.addToLeagueTeam(gengar, region: .kanto)
        #expect(store.leagueTeam(.kanto).count == 3)

        // A Ghost ace takes over: the Grass one was only allowed as the ace, so it leaves.
        store.setLeagueAce(gengar, region: .kanto)
        #expect(store.leagueTeam(.kanto).map(\.uuid) == [gengar.uuid, mismagius.uuid])
        #expect(!store.regionLeague(.kanto).team.contains(venusaur.uuid) && !store.leagueAceIsOffType(.kanto))

        // Removing an off-type ace hands the lead to a Ghost.
        store.setLeagueAce(venusaur, region: .kanto)
        store.removeFromLeagueTeam(venusaur, region: .kanto)
        #expect(store.leagueAce(.kanto)?.types.contains("ghost") == true)

        // As Champion anything goes; back in the Elite Four the off-type ace stays, other off-types leave.
        store.setLeagueAce(venusaur, region: .kanto)
        store.updateRegion(.kanto) { $0.rank = .champion; $0.pdl = 0 }
        store.checkLeagueThresholds(.kanto, now: now)
        let c = store.regionLeague(.kanto).pending.first { $0.kind == .permanence }!
        _ = store.finishLeagueNetworkBattle(region: .kanto, challengeID: c.id, won: false, fighters: [], now: now)
        #expect(store.regionLeague(.kanto).rank == .eliteFour)
        #expect(store.leagueAce(.kanto)?.uuid == venusaur.uuid && store.leagueTeam(.kanto).count == 3)
    }

    @Test func movingStartsOverAndHandsTheSeatBack() throws {
        let (store, gengar, mismagius, _) = try makeLeagueStore()
        var draft = PlayerGym(name: "Haunt", type: "ghost", badgeName: "Wisp Badge", badgeArt: 4, look: 3,
                              foundedAt: now, replacedLeaderID: "")
        draft.title = "the Night Owl"
        draft.introLine = "Boo."
        store.foundGym(region: .kanto, draft: draft, now: now)
        store.addToLeagueTeam(mismagius, region: .kanto)
        store.addToLeagueTeam(gengar, region: .kanto)
        store.setLeagueAce(gengar, region: .kanto)
        store.updateRegion(.kanto) { s in
            s.rank = .champion
            s.rankSince = self.now.addingTimeInterval(-3 * 86_400)
            s.displacedNPC = LeagueHierarchy.npcs(.kanto).first { $0.rank == .champion }?.id
            s.pdl = 700
        }
        #expect(store.leagueMoveWarning(to: .johto)?.contains("Blue returns") == true)
        #expect(store.leagueMoveWarning(to: .kanto) == nil)
        #expect(store.leagueMoveWarning(to: .hoenn) == nil)              // League not beaten

        // Move to Johto as a Poison gym: only Gengar fits, and it stays the ace.
        var poison = store.regionLeague(.kanto).gym!
        poison.type = "poison"
        store.moveLeagueCareer(to: .johto, draft: poison, now: now)
        #expect(store.leagueCareer == .johto)
        let johto = store.regionLeague(.johto)
        #expect(johto.rank == .gymLeader && johto.pdl == LeagueBalance.startPDL)
        #expect(johto.gym?.name == "Haunt" && johto.gym?.title == "the Night Owl" && johto.gym?.introLine == "Boo.")
        #expect(johto.team == [gengar.uuid] && johto.gym?.aceID == gengar.uuid)
        // Kanto: the seat went back, the world (news) stays.
        let kanto = store.regionLeague(.kanto)
        #expect(!kanto.isFounded && kanto.team.isEmpty && kanto.displacedNPC == nil && !kanto.news.isEmpty)
        #expect(store.network.lostTitles.contains("kanto") && store.network.longestReignDays == 3)
        #expect(store.network.legacy.contains { $0.text.hasPrefix("Gave up the Kanto title after 3 days") })
        #expect(store.network.gymsFounded == 2)
    }

    @Test func oldSavesWithSeveralGymsKeepTheMostAdvanced() throws {
        let (store, _, _, _) = try makeLeagueStore()
        // As an older version could leave it: two founded regions, no active one.
        store.extras.update { s in
            var kanto = RegionLeagueState()
            kanto.gym = PlayerGym(name: "K", type: "ghost", badgeName: "B", badgeArt: 1, look: 0, foundedAt: self.now, replacedLeaderID: "")
            kanto.pdl = 300
            var johto = kanto
            johto.rank = .eliteFour
            johto.pdl = 100
            s.leagueNetwork.regions = ["kanto": kanto, "johto": johto]
        }
        #expect(store.leagueCareer == .johto)
        store.leagueNetworkTick(now: now)
        #expect(store.network.activeRegion == "johto")
        #expect(!store.regionLeague(.kanto).isFounded && store.regionLeague(.johto).isFounded)
        #expect(store.network.legacy.contains { $0.text.contains("to focus on Johto") })
    }

    @Test func yourTitleAndLinesAreCleanedAndSpoken() throws {
        let (store, gengar, _, _) = try makeLeagueStore()
        store.foundGym(region: .kanto, name: "", type: "ghost", badgeName: "", badgeArt: 1, look: 0, now: now)
        store.addToLeagueTeam(gengar, region: .kanto)
        var gym = store.regionLeague(.kanto).gym!
        gym.title = "  the Phantom of the Lavender Tower Opera  "
        gym.winLine = "Spooked you!"
        gym.badgeTint = 99
        gym.look = GymLook.deepSea.rawValue
        gym.type = "fire"                                               // can't change while you hold it
        store.updateGym(region: .kanto, draft: gym)
        let saved = store.regionLeague(.kanto).gym!
        #expect(saved.title.count == GymPresets.maxTitle && saved.title.hasPrefix("the Phantom"))
        #expect(saved.badgeTint == 0 && saved.look == GymLook.deepSea.rawValue && saved.type == "ghost")
        #expect(saved.onWin == "Spooked you!" && saved.onLose == GymPresets.loseLine(type: "ghost"))

        store.updateRegion(.kanto) { $0.pdl = 0 }
        store.checkLeagueThresholds(.kanto, now: now)
        let c = store.regionLeague(.kanto).pending.first!
        let pages = store.finishLeagueNetworkBattle(region: .kanto, challengeID: c.id, won: true,
                                                    fighters: [], now: now).pages
        #expect(pages.contains("Trainer, \(saved.title): Spooked you!"))
    }

    private func foe(_ name: String = "Rick") -> LeagueFoe {
        LeagueFoe(name: name, title: "Ace Trainer", sprite: "acetrainer-gen4dp", archetype: .balanced,
                  team: [FoeMon(species: 128, level: 50)], training: 0, stars: 2, line: "")
    }

    @Test func pdlThresholdsOpenPromotionAndPermanence() throws {
        let (store, gengar, _, _) = try makeLeagueStore()
        store.foundGym(region: .kanto, name: "", type: "ghost", badgeName: "", badgeArt: 1, look: 0, now: now)
        store.addToLeagueTeam(gengar, region: .kanto)

        #expect(store.applyLeagueResult(.kanto, foe: foe(), kind: .regular, won: true, manual: false, summary: "", now: now) == 15)
        #expect(store.applyLeagueResult(.kanto, foe: foe(), kind: .tough, won: false, manual: true, summary: "", now: now) == -40)
        var r = store.regionLeague(.kanto)
        #expect(r.pdl == 475 && r.wins == 1 && r.losses == 1 && r.badgesGiven == 1 && r.recent.count == 2)

        store.updateRegion(.kanto) { $0.pdl = 990 }
        store.applyLeagueResult(.kanto, foe: foe(), kind: .tough, won: true, manual: true, summary: "", now: now)
        r = store.regionLeague(.kanto)
        #expect(r.pdl == 1000)
        #expect(r.pending.first?.kind == .promotion && r.pending.first?.foe.name == "Lorelei")

        store.updateRegion(.kanto) { $0.pdl = 10; $0.pending = [] }
        store.applyLeagueResult(.kanto, foe: foe(), kind: .regular, won: false, manual: false, summary: "", now: now)
        #expect(store.regionLeague(.kanto).pdl == 0)
        #expect(store.regionLeague(.kanto).pending.contains { $0.kind == .permanence })
        store.applyLeagueResult(.kanto, foe: foe(), kind: .regular, won: true, manual: false, summary: "", now: now)
        #expect(!store.regionLeague(.kanto).pending.contains { $0.kind == .permanence })   // out of danger
    }

    @Test func theWholeClimbAndBack() throws {
        let (store, gengar, _, venusaur) = try makeLeagueStore()
        store.foundGym(region: .kanto, name: "", type: "ghost", badgeName: "", badgeArt: 1, look: 0, now: now)
        store.addToLeagueTeam(gengar, region: .kanto)
        func fightTop(_ won: Bool) -> GymBattleOutcome {
            let c = store.regionLeague(.kanto).pending.first!
            return store.finishLeagueNetworkBattle(region: .kanto, challengeID: c.id, won: won,
                                                   fighters: [gengar.uuid.uuidString], now: now)
        }

        // Gym Leader → Elite Four.
        store.updateRegion(.kanto) { $0.pdl = 1000 }
        store.checkLeagueThresholds(.kanto, now: now)
        let lost = fightTop(false)
        #expect(store.regionLeague(.kanto).rank == .gymLeader && store.regionLeague(.kanto).pdl == 960)
        #expect(lost.pages.contains { $0.contains("keeps the seat") })
        store.updateRegion(.kanto) { $0.pdl = 1000 }
        store.checkLeagueThresholds(.kanto, now: now)
        _ = fightTop(true)
        var r = store.regionLeague(.kanto)
        #expect(r.rank == .eliteFour && r.pdl == LeagueBalance.afterPromotionPDL && r.displacedNPC?.hasSuffix("lorelei") == true)
        #expect(store.network.promotions == 1)

        // Elite Four → Champion: the team may now use any type.
        store.updateRegion(.kanto) { $0.pdl = 1000 }
        store.checkLeagueThresholds(.kanto, now: now)
        #expect(store.regionLeague(.kanto).pending.first?.foe.name == "Blue")
        _ = fightTop(true)
        r = store.regionLeague(.kanto)
        #expect(r.rank == .champion && store.network.titlesWon == 1)
        #expect(store.leagueSpecialty(.kanto) == nil)
        store.addToLeagueTeam(venusaur, region: .kanto)
        #expect(store.leagueTeam(.kanto).count == 2)

        // Losing the must-win title battle: back to the Elite Four, off-type members leave.
        store.updateRegion(.kanto) { $0.pdl = 0 }
        store.checkLeagueThresholds(.kanto, now: now)
        #expect(store.regionLeague(.kanto).pending.first?.kind == .permanence)
        _ = fightTop(false)
        r = store.regionLeague(.kanto)
        #expect(r.rank == .eliteFour && r.pdl == LeagueBalance.afterDemotionPDL)
        #expect(store.network.lostTitles.contains("kanto"))
        #expect(store.leagueTeam(.kanto).map(\.uuid) == [gengar.uuid])

        // Winning it back counts as reclaimed.
        store.updateRegion(.kanto) { $0.pdl = 1000 }
        store.checkLeagueThresholds(.kanto, now: now)
        _ = fightTop(true)
        #expect(store.regionLeague(.kanto).rank == .champion)
        #expect(store.network.titlesWon == 2 && store.network.titlesReclaimed == 1)
        #expect(store.network.legacy.contains { $0.text.hasPrefix("Won back the Kanto title") })
    }

    @Test func keepingYourSeatResetsPDL() throws {
        let (store, gengar, _, _) = try makeLeagueStore()
        store.foundGym(region: .kanto, name: "", type: "ghost", badgeName: "", badgeArt: 1, look: 0, now: now)
        store.addToLeagueTeam(gengar, region: .kanto)
        store.updateRegion(.kanto) { $0.pdl = 0 }
        store.checkLeagueThresholds(.kanto, now: now)
        let c = store.regionLeague(.kanto).pending.first!
        _ = store.finishLeagueNetworkBattle(region: .kanto, challengeID: c.id, won: true, fighters: [], now: now)
        #expect(store.regionLeague(.kanto).pdl == LeagueBalance.afterPermanenceWinPDL)
        #expect(store.regionLeague(.kanto).rank == .gymLeader)
    }

    @Test func challengersArriveAndLeaveOnTheirOwn() async throws {
        let (store, gengar, _, _) = try makeLeagueStore()
        store.foundGym(region: .kanto, name: "", type: "ghost", badgeName: "", badgeArt: 1, look: 0, now: now)
        store.addToLeagueTeam(gengar, region: .kanto)

        // A regular challenger is handled by the gym.
        await store.leagueArrival(now: now, seed: 11, roll: 0.99)
        var r = store.regionLeague(.kanto)
        #expect(r.recent.count == 1 && !r.recent[0].manual)
        #expect(r.pdl == 515 || r.pdl == 480)
        #expect(store.leagueToast != nil)

        // A strong one waits for you, then gives up after two days (no penalty).
        await store.leagueArrival(now: now, seed: 12, roll: 0)
        r = store.regionLeague(.kanto)
        #expect(r.pending.count == 1 && r.pending[0].kind.isManual)
        let pdl = r.pdl
        store.leagueNetworkTick(now: now.addingTimeInterval(LeagueBalance.manualWait + 60))
        r = store.regionLeague(.kanto)
        #expect(!r.pending.contains { $0.kind == .tough || $0.kind == .rival })
        #expect(r.pdl == pdl)
    }

    @Test func aLongAbsenceIsCapped() throws {
        let (store, gengar, _, _) = try makeLeagueStore()
        store.foundGym(region: .kanto, name: "", type: "ghost", badgeName: "", badgeArt: 1, look: 0, now: now)
        store.addToLeagueTeam(gengar, region: .kanto)
        store.extras.update { $0.leagueNetwork.lastArrivalAt = self.now.addingTimeInterval(-30 * 86_400) }
        let later = now
        store.leagueNetworkTick(now: later)
        #expect(store.network.lastArrivalAt == later)     // slots claimed before any await
        #expect(store.leagueTickInFlight)
    }
}
