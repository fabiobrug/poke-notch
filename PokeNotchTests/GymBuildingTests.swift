//
//  GymBuildingTests.swift
//  PokeNotchTests
//
//  Building up the gym: prices and what opens when, prize money, what each part
//  does, the garden, starting over in a new region and what you keep.
//

import Foundation
import Testing
@testable import PokeNotch

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private nonisolated func built(_ levels: [GymPart: Int], funds: Int = 0, statue: Bool = false) -> GymBuild {
    var b = GymBuild()
    b.levels = Dictionary(uniqueKeysWithValues: levels.map { ($0.key.rawValue, $0.value) })
    b.funds = funds
    b.statue = statue
    return b
}

private nonisolated func everything(_ level: Int, funds: Int = 0, statue: Bool = false) -> GymBuild {
    built(Dictionary(uniqueKeysWithValues: GymPart.allCases.map { ($0, level) }), funds: funds, statue: statue)
}

struct GymBuildingRulesTests {
    @Test func levelsAndStarsGrowWithWhatYouBuild() {
        #expect(GymBuild().gymLevel == 1 && GymBuild().stars == 0)
        #expect(built([.stands: 2, .crew: 1]).gymLevel == 4)
        #expect(everything(1).gymLevel == 7 && everything(1).stars == 1)
        #expect(everything(3).gymLevel == 19 && everything(3).stars == 4)
        let full = everything(3, statue: true)
        #expect(full.gymLevel == GymBuilding.maxGymLevel && full.stars == 5)
        #expect(GymBuilding.nextStarLevel(GymBuild()) == 5)
        #expect(GymBuilding.nextStarLevel(everything(3)) == nil)
        #expect((0...5).map(GymBuilding.grade).count == Set((0...5).map(GymBuilding.grade)).count)
    }

    @Test func everyStepCanBeReached() {
        // Spending on the cheapest thing that's open always gets to the end.
        var b = GymBuild()
        var steps = 0
        while steps < 50 {
            b.funds = 1_000_000
            let open = GymPart.allCases.filter { if case .ready = GymBuilding.next($0, b) { true } else { false } }
            guard let part = open.first else { break }
            b.levels[part.rawValue] = b.level(part) + 1
            steps += 1
        }
        #expect(steps == 18)
        #expect(GymBuilding.nextStatue(b) == .ready(GymBuilding.statuePrice))
        b.statue = true
        #expect(GymBuilding.nextStatue(b) == .done && !GymBuilding.canBuild(b))
    }

    @Test func stepsNeedMoneyAndLevel() {
        #expect(GymBuilding.next(.stands, built([:], funds: 599)) == .needsMoney(600))
        #expect(GymBuilding.next(.stands, built([:], funds: 600)) == .ready(600))
        #expect(GymBuilding.next(.stands, built([.stands: 1], funds: 99_999)) == .needsLevel(5))
        #expect(GymBuilding.next(.stands, everything(1, funds: 99_999)) == .ready(2_400))
        #expect(GymBuilding.next(.stands, built([.stands: 2, .crew: 2, .floor: 2], funds: 99_999)) == .needsLevel(11))
        #expect(GymBuilding.next(.stands, everything(3)) == .done)
        #expect(GymBuilding.nextStatue(everything(2, funds: 99_999)) == .needsLevel(17))
        #expect(!GymBuilding.canBuild(GymBuild()) && GymBuilding.canBuild(built([:], funds: 600)))
        for part in GymPart.allCases {
            let prices = (1...3).map { GymBuilding.price(part, level: $0) }
            #expect(prices == prices.sorted() && Set(prices).count == 3)
        }
    }

    @Test func prizeMoneyFollowsTheCrowd() {
        func prize(_ kind: LeagueChallengeKind = .regular, won: Bool = true, rank: LeagueRank = .gymLeader, rep: Int = 20,
                   build: GymBuild = GymBuild(), stars: Int = 0) -> Int {
            GymBuilding.prize(kind: kind, won: won, rank: rank, reputation: rep, build: build, heritage: stars)
        }
        #expect(prize(rep: 100) == 450)
        #expect(prize() == 280)
        #expect(prize(won: false) < prize() && prize(won: false) > 0)
        #expect(prize(.rival) > prize() && prize(.promotion) > prize(.rival))
        #expect(prize(rep: 80) > prize(rep: 20) && prize(rank: .champion) > prize(rank: .eliteFour))
        #expect(prize(rep: 100, build: built([.stands: 3])) == 810)
        // The statue keeps the house full even when your reputation isn't.
        #expect(prize(rep: 0, build: everything(0, statue: true)) == prize(rep: 100))
        // Five stars brought along: +20%.
        #expect(prize(rep: 100, stars: 5) == 540)
        #expect(prize(rep: 900) == prize(rep: 100) && prize(rep: -5) == prize(rep: 0))
    }

    @Test func gymTrainersOnlyTurnLosingFights() {
        let stats = BattleStats(maxHP: 100, attack: 80, defense: 80, spAttack: 80, spDefense: 80, speed: 80)
        let you = [StrengthMon(name: "A", level: 50, types: ["normal"], stats: stats)]
        let foe = [StrengthMon(name: "B", level: 50, types: ["normal"], stats: stats)]
        let alone = AutoBattle.winChance(player: you, foe: foe)
        #expect(abs(alone - 0.5) < 0.001)
        let helped = AutoBattle.resolve(player: you, foe: foe, roll: 0.6, help: 0.3)
        #expect(helped.won && helped.reason == .crew && abs(helped.chance - 0.65) < 0.001)
        #expect(!AutoBattle.resolve(player: you, foe: foe, roll: 0.6).won)
        #expect(AutoBattle.resolve(player: you, foe: foe, roll: 0.1, help: 0.3).reason != .crew)
        // They can't fight without a team.
        #expect(!AutoBattle.resolve(player: [], foe: foe, roll: 0.01, help: 0.3).won)
        let foeCard = LeagueFoe(name: "Rick", title: "Hiker", sprite: "hiker-gen4", archetype: .balanced, team: [], training: 0,
                                stars: 1, line: "")
        #expect(AutoBattle.summary(helped, foe: foeCard, ace: nil, gymName: "G", delta: 15).contains("gym trainers"))
    }

    @Test func theFloorMakesYourTypeStronger() {
        let stats = BattleStats(maxHP: 100, attack: 100, defense: 100, spAttack: 100, spDefense: 100, speed: 100)
        #expect((0...3).map { LeagueTypeBonus.stats(stats, types: ["steel"], gymType: "steel", floor: $0).attack } == [110, 112, 114, 116])
        #expect(LeagueTypeBonus.stats(stats, types: ["fire"], gymType: "steel", floor: 3) == stats)
        let iron = [MoveCatalog.move("iron-head")!]
        #expect(LeagueTypeBonus.moves(iron, gymType: "steel", floor: 3)[0].power == 104)   // 80 × 1.3
        // The words match the numbers.
        #expect(GymPart.floor.effect(3) == "Your type: stats +16%, moves +30%")
        #expect(GymPart.stands.effect(2) == "Prize money +45%")
        #expect(GymPart.garden.effect(1) == "1 candy every day")
    }

    @Test func theHealingRoomSoftensLosses() {
        #expect(GymBuilding.pdl(-20, build: GymBuild()) == -20)
        #expect(GymBuilding.pdl(-20, build: built([.healing: 1])) == -17)
        #expect(GymBuilding.pdl(-40, build: built([.healing: 3])) == -20)
        #expect(GymBuilding.pdl(15, build: built([.healing: 3])) == 15)
    }

    @Test func theGardenGrowsOnceADay() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        var b = built([.garden: 2])
        #expect(GymBuilding.gardenReady(GymBuild(), now: now, calendar: utc) == 0)
        #expect(GymBuilding.gardenReady(b, now: now, calendar: utc) == 2)
        b.pickedAt = now
        #expect(GymBuilding.gardenReady(b, now: now.addingTimeInterval(60), calendar: utc) == 0)
        #expect(GymBuilding.gardenReady(b, now: now.addingTimeInterval(86_400), calendar: utc) == 2)
        // A clock set back gives nothing.
        #expect(GymBuilding.gardenReady(b, now: now.addingTimeInterval(-3 * 86_400), calendar: utc) == 0)
    }

    @Test func everyRegionHasItsOwnStatue() {
        let species = GymRegion.allCases.map(GymStatue.species)
        #expect(Set(species).count == GymRegion.allCases.count)
        #expect(GymRegion.allCases.allSatisfy { GymStatue.name($0).hasPrefix("Golden ") })
    }

    @Test func moneyReadsLikeTheGames() {
        #expect(GymBuilding.money(3_200) == "₽3,200" && GymBuilding.money(0) == "₽0")
    }

    @Test func oldSavesLoadWithAnEmptyGym() throws {
        let old = Data(#"{"pdl": 635, "wins": 8, "reputation": 38}"#.utf8)
        let r = try JSONDecoder().decode(RegionLeagueState.self, from: old)
        #expect(r.wins == 8 && r.build == GymBuild() && !r.build.settled)
        let network = try JSONDecoder().decode(LeagueNetworkState.self, from: Data("{}".utf8))
        #expect(network.pastGyms.isEmpty && network.heritageStars == 0 && network.statues.isEmpty)
        // Damaged values never crash or go out of range.
        let odd = try JSONDecoder().decode(GymBuild.self, from: Data(#"{"funds": -50, "levels": {"stands": 99, "floor": -4, "pool": 2}}"#.utf8))
        #expect(odd.funds == 0 && odd.level(.stands) == 3 && odd.level(.floor) == 0 && odd.gymLevel == 4)
        // And what's saved comes back the same.
        let b = everything(2, funds: 1_234, statue: true)
        #expect(try JSONDecoder().decode(GymBuild.self, from: JSONEncoder().encode(b)) == b)
    }
}

@MainActor
struct GymBuildingStoreTests {
    private func makeGym(_ funds: Int = 0) throws -> (GameStore, OwnedPokemon) {
        let (store, ctx) = try makeStore()
        let gengar = addMon(ctx, level: 60, speciesID: 94, types: ["ghost", "poison"], active: true)
        store.extras.update { s in
            s.champions = ["kanto", "johto"]
            for id in [94] + LeaguePool.all.map(\.id) { s.baseStats[id] = .fallback }
        }
        store.foundGym(region: .kanto, name: "Haunt", type: "ghost", badgeName: "", badgeArt: 1, look: 0, now: now)
        _ = store.setInTeam(gengar, true)
        store.updateRegion(.kanto) { $0.build.funds = funds }
        return (store, gengar)
    }

    private func foe(_ name: String = "Rick", level: Int = 50) -> LeagueFoe {
        LeagueFoe(name: name, title: "Ace Trainer", sprite: "acetrainer-gen4dp", archetype: .balanced,
                  team: [FoeMon(species: 128, level: level)], training: 0, stars: 2, line: "")
    }

    private func draft(_ type: String = "poison") -> PlayerGym {
        PlayerGym(name: "Next", type: type, badgeName: "", badgeArt: 2, look: 0, foundedAt: now, replacedLeaderID: "")
    }

    @Test func buildingSpendsYourPrizeMoney() throws {
        let (store, _) = try makeGym(1_000)
        #expect(store.gymBuild?.settled == true)
        #expect(store.buildGym(.stands, now: now))
        #expect(store.gymBuild?.funds == 400 && store.gymBuild?.level(.stands) == 1 && store.gymBuild?.gymLevel == 2)
        #expect(store.regionLeague(.kanto).news.first?.text.contains("Wooden benches") == true)
        #expect(!store.buildGym(.crew, now: now))           // not enough left
        #expect(!store.buildGym(.stands, now: now))         // needs gym level 5
        #expect(!store.buildStatue(now: now))
        #expect(store.gymBuild?.funds == 400)
    }

    @Test func aBetterGymIsPartOfYourStory() throws {
        let (store, _) = try makeGym(100_000)
        for part in [GymPart.floor, .stands, .training, .crew] { #expect(store.buildGym(part, now: now)) }
        #expect(store.gymBuild?.stars == 1)
        #expect(store.network.legacy.contains { $0.text == "Haunt became a Town Gym." })
        #expect(store.leagueToast?.text == "Town Gym!")
        store.updateRegion(.kanto) { s in
            for part in GymPart.allCases { s.build.levels[part.rawValue] = 3 }
        }
        #expect(store.buildStatue(now: now))
        #expect(store.gymBuild?.gymLevel == 20 && store.network.statues == ["kanto"])
        #expect(store.network.legacy.contains { $0.text.contains("Golden Mewtwo") })
        #expect(!store.buildStatue(now: now))
    }

    @Test func fightsPayAndTheHallTrains() async throws {
        let (store, gengar) = try makeGym()
        // Your gym wins on its own: prize money, no training hall yet.
        let xp = gengar.totalXP
        await store.autoDefend(region: .kanto, foe: foe(), roll: 0, now: now)
        #expect(store.gymBuild?.funds == 280 && store.gymBuild?.earned == 280)
        #expect(store.regionLeague(.kanto).news.first?.text.hasSuffix("+₽280.") == true)
        #expect(gengar.totalXP == xp)
        // With it, the team learns from the win.
        store.updateRegion(.kanto) { $0.build.levels = ["training": 2] }
        await store.autoDefend(region: .kanto, foe: foe(), roll: 0, now: now)
        #expect(gengar.totalXP == xp + 100)
        // A loss still sells tickets, and teaches nothing.
        let funds = store.gymBuild?.funds ?? 0
        await store.autoDefend(region: .kanto, foe: foe(), roll: 0.9999, now: now)
        #expect((store.gymBuild?.funds ?? 0) > funds && gengar.totalXP == xp + 100)
    }

    @Test func handFoughtBattlesPayMore() throws {
        let (store, _) = try makeGym()
        let c = LeagueChallenge(kind: .tough, foe: foe(), createdAt: now, expiresAt: nil)
        store.updateRegion(.kanto) { $0.pending = [c] }
        let prize = store.gymPrize(.kanto, kind: .tough, won: true)
        let pages = store.finishLeagueNetworkBattle(region: .kanto, challengeID: c.id, won: true, fighters: [], now: now).pages
        #expect(pages.contains("You got \(GymBuilding.money(prize)) for winning!"))
        #expect(store.gymBuild?.funds == prize && prize == 560)
        // Paid once.
        _ = store.finishLeagueNetworkBattle(region: .kanto, challengeID: c.id, won: true, fighters: [], now: now)
        #expect(store.gymBuild?.funds == prize)
    }

    @Test func theHealingRoomCountsInResults() throws {
        let (store, _) = try makeGym()
        store.updateRegion(.kanto) { $0.build.levels = ["healing": 3] }
        #expect(store.applyLeagueResult(.kanto, foe: foe(), kind: .tough, won: false, manual: true, summary: "", now: now) == -20)
        #expect(store.applyLeagueResult(.kanto, foe: foe(), kind: .regular, won: true, manual: false, summary: "", now: now) == 15)
    }

    @Test func theGardenIsPickedOnceADay() throws {
        let (store, _) = try makeGym(800)
        let candy = store.candy
        #expect(store.buildGym(.garden, now: now))
        #expect(store.pickGarden(now: now) == 0)                              // planted today
        #expect(store.pickGarden(now: now.addingTimeInterval(86_400)) == 1)
        #expect(store.pickGarden(now: now.addingTimeInterval(86_460)) == 0)
        #expect(store.candy == candy + 1)
    }

    @Test func olderGymsArePaidForTheirFights() throws {
        let (store, _) = try makeGym()
        store.updateRegion(.kanto) { s in
            s.build = GymBuild()
            s.wins = 8
            s.losses = 1
        }
        store.settleGymBackPay(now: now)
        #expect(store.gymBuild?.funds == 2_500)
        store.settleGymBackPay(now: now)
        #expect(store.gymBuild?.funds == 2_500)
    }

    @Test func movingStartsOverAndKeepsTheStars() throws {
        let (store, _) = try makeGym(5_000)
        for part in [GymPart.floor, .stands, .training, .crew] { store.buildGym(part, now: now) }
        store.updateRegion(.kanto) { $0.wins = 12 }
        #expect(store.heritageStars == 0 && store.heritageAfterLeaving(.kanto) == 1)

        store.moveLeagueCareer(to: .johto, draft: draft(), packed: .crew, now: now.addingTimeInterval(10 * 86_400))
        // A new, empty gym: only the part you packed and what your star is worth.
        let build = try #require(store.gymBuild)
        #expect(build.funds == 400 && build.levels == ["crew": 1] && build.gymLevel == 2 && build.earned == 0)
        #expect(store.regionLeague(.johto).wins == 0)
        // The old one is remembered.
        let past = try #require(store.network.pastGyms.first)
        #expect(past.name == "Haunt" && past.region == "kanto" && past.level == 5 && past.stars == 1)
        #expect(past.wins == 12 && past.days == 10)
        #expect(store.heritageStars == 1 && store.network.region(.kanto).build == GymBuild())
        // Better prizes from now on (+4% per star).
        store.updateRegion(.johto) { $0.reputation = 100 }
        #expect(store.gymPrize(.johto, kind: .regular, won: true) == 470)
    }

    @Test func aRegionsStarsCountOnce() throws {
        let (store, _) = try makeGym(100_000)
        for part in GymPart.allCases { store.buildGym(part, now: now) }
        store.moveLeagueCareer(to: .johto, draft: draft(), now: now)
        // Straight back: nothing new to keep, and the best is never lost.
        store.moveLeagueCareer(to: .kanto, draft: draft("ghost"), now: now.addingTimeInterval(60))
        #expect(store.heritageStars == 1 && store.network.heritage["kanto"] == 1)
        #expect(store.heritageAfterLeaving(.kanto) == 1)
        store.moveLeagueCareer(to: .johto, draft: draft(), now: now.addingTimeInterval(120))
        #expect(store.heritageStars == 1 && store.network.pastGyms.count == 3)
        #expect(store.gymBuild?.funds == 400)
    }

    @Test func youCanOnlyPackWhatYouBuilt() throws {
        let (store, _) = try makeGym()
        store.moveLeagueCareer(to: .johto, draft: draft(), packed: .crew, now: now)
        #expect(store.gymBuild?.levels == [:])
    }
}

struct GymArtTests {
    @Test func everyTypeHasThreeTrainersWhoArentRivals() {
        let rivals = Set(RivalCast.all.flatMap { [$0.sprite, $0.grownSprite] })
        for type in TypeChart.allTypes {
            let crew = GymArt.crew(type: type)
            #expect(crew.count == 3 && Set(crew).count == 3, "\(type)")
            #expect(rivals.isDisjoint(with: crew), "\(type)")
        }
    }

    @Test func everyPartHasAPictureAtEveryLevel() {
        for part in GymPart.allCases {
            for level in 1...GymPart.maxLevel {
                let art = GymArt.icon(part, level: level)
                #expect(Set(art.rows.map(\.count)).count == 1, "\(art.id) has rows of different lengths")
                #expect(art.cgImage(tint: 0x9FA19F, gray: false) != nil)
            }
        }
    }

    @Test func everyoneGetsTheirOwnPartOfTheRoom() {
        let lanes = Wander.lanes([60, 44, 30, 90, 50])
        #expect(lanes == lanes.sorted() && lanes.allSatisfy { (0...1).contains($0) })
        // The wide one has more room around it than the small one.
        #expect(lanes[4] - lanes[3] > lanes[2] - lanes[1])
        #expect(Wander.lanes([]).isEmpty && Wander.lanes([40]) == [0.5])
        // Short strolls stay near home.
        for tick in stride(from: Int64(0), to: 400, by: 1) {
            #expect(abs(Wander.spot(seed: 138, tick: tick, home: 0.5, reach: 0.4) - 0.5) < 0.1)
        }
    }

    @Test func nobodyStandsInFrontOfYouAndYourPartner() {
        for tick in stride(from: Int64(0), to: 400, by: 1) {
            let you = Wander.depth(seed: 1, tick: tick, inFront: true)
            let team = Wander.depth(seed: 138, tick: tick, inFront: false)
            #expect((0...0.45).contains(you) && (0.55...1).contains(team))
        }
    }
}

struct GymDecorTests {
    @Test func everythingYouOwnShowsAtFirst() {
        let b = everything(3, statue: true)
        #expect(b.shown(.training) == [1, 2, 3] && b.shown(.crew) == [1, 2, 3] && b.shown(.floor) == [1, 2, 3])
        // These replace each other: only the best one shows.
        #expect(b.shown(.stands) == [3] && b.shown(.healing) == [3] && b.shown(.garden) == [3])
        #expect(b.showsStatue)
        #expect(GymPart.allCases.allSatisfy { GymBuild().shown($0).isEmpty } && !GymBuild().showsStatue)
        #expect(built([.training: 2]).shown(.training) == [1, 2])
    }

    @Test func oneThingHidesAndComesBack() {
        var b = everything(3, statue: true)
        b.toggle(.training, 1)
        #expect(b.shown(.training) == [2, 3] && b.shown(.crew) == [1, 2, 3])
        b.toggle(.training, 1)
        #expect(b.shown(.training) == [1, 2, 3])
        b.toggleStatue()
        #expect(!b.showsStatue)
        b.toggleStatue()
        #expect(b.showsStatue && b == everything(3, statue: true))
    }

    @Test func youPickWhichStandsYouSee() {
        var b = built([.stands: 3])
        b.toggle(.stands, 1)
        #expect(b.shown(.stands) == [1])
        b.toggle(.stands, 2)
        #expect(b.shown(.stands) == [2])
        // Picking the one you see hides them all.
        b.toggle(.stands, 2)
        #expect(b.shown(.stands).isEmpty)
        b.toggle(.stands, 3)
        #expect(b.shown(.stands) == [3])
    }

    @Test func somethingNewAlwaysShows() {
        var b = built([.stands: 1, .training: 1])
        b.toggle(.stands, 1)
        b.toggle(.training, 1)
        b.levels[GymPart.stands.rawValue] = 2
        b.levels[GymPart.training.rawValue] = 2
        #expect(b.shown(.stands) == [2] && b.shown(.training) == [2])
    }

    @Test func youCantToggleWhatYouDontOwn() {
        var b = built([.training: 1])
        b.toggle(.training, 2)
        b.toggle(.training, 0)
        b.toggle(.garden, 1)
        b.toggleStatue()
        #expect(b.hidden.isEmpty)
    }

    @Test func hiddenThingsKeepWorking() {
        var b = everything(3, statue: true)
        let before = GymBuilding.prize(kind: .regular, won: true, rank: .gymLeader, reputation: 0, build: b, heritage: 0)
        for part in GymPart.allCases { for level in b.shown(part).sorted() { b.toggle(part, level) } }
        b.toggleStatue()
        #expect(GymPart.allCases.allSatisfy { b.shown($0).isEmpty } && !b.showsStatue)
        #expect(b.stars == 5 && b.gymLevel == GymBuilding.maxGymLevel && GymBuilding.gardenReady(b, now: now) == 3)
        #expect(GymBuilding.prize(kind: .regular, won: true, rank: .gymLeader, reputation: 0, build: b, heritage: 0) == before)
        #expect(GymBuilding.pdl(-40, build: b) == -20)
    }

    @Test func whatYouHidIsSavedAndOldSavesHideNothing() throws {
        var b = everything(2)
        b.toggle(.crew, 2)
        let back = try JSONDecoder().decode(GymBuild.self, from: JSONEncoder().encode(b))
        #expect(back == b && back.shown(.crew) == [1])
        let old = try JSONDecoder().decode(GymBuild.self, from: Data(#"{"funds": 10, "levels": {"crew": 2}}"#.utf8))
        #expect(old.hidden.isEmpty && old.shown(.crew) == [1, 2])
    }

    @Test func everyPieceHasItsName() {
        for part in GymPart.allCases {
            #expect(Set((1...3).map(part.piece)).count == 3)
        }
    }
}
