//
//  WorldsTests.swift
//  PokeNotchTests
//
//  The World Championship: its days, who plays, the bracket, your battles (fought by
//  you or by your team on its own), the title and its trophy.
//

import Foundation
import SwiftData
import Testing
@testable import PokeNotch

private nonisolated func day(_ day: Int, month: Int = 12, hour: Int = 12) -> Date {
    Calendar.current.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
}

private nonisolated func row(_ i: Int, you: Bool = false, rival: String? = nil) -> WorldRanking.Row {
    var r = WorldRanking.Row(id: you ? "you" : (rival ?? "npc-\(i)"), name: "T\(i)", sprite: "x", region: .kanto,
                             rank: i <= 8 ? .champion : .eliteFour, score: 5_000 - i * 100, isPlayer: you, title: "Kanto Champion")
    r.isRival = rival != nil
    r.position = i
    return r
}

private nonisolated func rival(_ i: Int, points: Int) -> LeagueRival {
    var r = LeagueRival(RivalCast.all[i])
    r.meetings = points
    return r
}

private nonisolated func edition(you: Int?) -> WorldsEdition {
    let rows = (1...16).map { row($0, you: $0 == you) }
    return WorldsEdition(id: "2026-12", seed: 7, entrants: WorldsRules.field(rows, rivals: []))
}

struct WorldsRulesTests {
    @Test func oneWeekAMonthTwoDaysARound() {
        #expect(WorldsRules.editionID(day(21)) == "2026-12")
        #expect(!WorldsRules.isOn(day(20)) && WorldsRules.isOn(day(21)) && WorldsRules.isOn(day(28)) && !WorldsRules.isOn(day(29)))
        #expect(WorldsRules.opens("2026-12", .sixteen) == day(21, hour: 0))
        #expect(WorldsRules.results("2026-12", .quarter) == day(24, hour: 0))
        #expect(WorldsRules.closes("2026-12", .final) == day(29, hour: 0))
        #expect(WorldsRules.closes("2026-12", .sixteen) == WorldsRules.opens("2026-12", .quarter))
        // Every month has room for it.
        #expect(WorldsRules.closes("2027-02", .final) == Calendar.current.date(from: DateComponents(year: 2027, month: 3, day: 1)))
        #expect(WorldsRules.nextStart(after: day(2)) == day(21, hour: 0))
        #expect(WorldsRules.nextStart(after: day(25)) == Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 21)))
        #expect(WorldsRules.name("2026-12") == "December 2026")
        #expect(WorldsRules.wait(until: day(21, hour: 0), now: day(20, hour: 23)) == "tomorrow")
        #expect(WorldsRules.wait(until: day(21, hour: 0), now: day(2)) == "in 19 days")
    }

    @Test func onlyTheTopSixteenPlay() {
        #expect(WorldsRules.qualifies(16) && !WorldsRules.qualifies(17) && !WorldsRules.qualifies(nil))
        let inside = WorldsRules.field((1...40).map { row($0, you: $0 == 16) }, rivals: [])
        #expect(inside.count == 16 && inside.last?.isYou == true)
        let outside = WorldsRules.field((1...40).map { row($0, you: $0 == 17) }, rivals: [])
        #expect(outside.count == 16 && !outside.contains { $0.isYou })
        #expect(WorldsRules.field((1...9).map { row($0) }, rivals: []).isEmpty)
    }

    @Test func someoneWithTwoSeatsPlaysOnce() {
        // #3 and #10 are the same person, and you're #17: the next one in line plays, not you.
        let rows = (1...40).map { i -> WorldRanking.Row in
            let r = row(i, you: i == 17)
            return i == 10 ? WorldRanking.Row(id: r.id, name: "T3", sprite: "x", region: .johto, rank: r.rank, score: r.score,
                                              isPlayer: false, title: "", position: 10) : r
        }
        let field = WorldsRules.field(rows, rivals: [])
        #expect(field.count == 16 && field.filter { $0.name == "T3" }.map(\.id) == ["npc-3"])
        #expect(!field.contains { $0.isYou } && field.last?.id == "npc-18")
    }

    @Test func twoOfYourRivalsAreInvitedButNeverInYourPlace() {
        let rivals = [rival(0, points: 2), rival(1, points: 9), rival(2, points: 5), rival(3, points: 1)]
        let rows = (1...30).map { row($0, you: $0 == 16) } + rivals.enumerated().map { row(31 + $0.offset, rival: $0.element.id) }
        let field = WorldsRules.field(rows, rivals: rivals)
        #expect(field.count == 16 && Set(field.map(\.id)).count == 16)
        // The two you know best, after everyone who earned a place.
        #expect(field.suffix(2).map(\.id) == [rivals[1].id, rivals[2].id])
        #expect(field.contains { $0.isYou })
        #expect(!field.contains { $0.id == "npc-15" || $0.id == "npc-14" } && field.contains { $0.id == "npc-13" })
        // Someone you barely know isn't invited.
        #expect(WorldsRules.field(rows, rivals: [rivals[3]]).allSatisfy { !$0.isRival })
    }

    @Test func theBestTwoMeetOnlyInTheFinal() throws {
        var e = edition(you: nil)
        #expect(Set(WorldsRules.bracketOrder) == Set(1...16))
        let first = e.matches(.sixteen), second = e.matches(.quarter)
        #expect(first.count == 8 && second.isEmpty)
        #expect(e.matches(.sixteen).allSatisfy { e.seedNumber($0.a.id) + e.seedNumber($0.b.id) == 17 })
        // The better seed always wins.
        for round in WorldsRound.allCases {
            #expect(e.round == round)
            for m in e.matches(round) { e.decide(m, winner: e.seedNumber(m.a.id) < e.seedNumber(m.b.id) ? m.a.id : m.b.id) }
        }
        let final = try #require(e.matches(.final).first)
        #expect(Set([e.seedNumber(final.a.id), e.seedNumber(final.b.id)]) == [1, 2])
        #expect(e.isOver && e.champion?.id == "npc-1")
    }

    @Test func aDecidedBattleStaysDecided() throws {
        var e = edition(you: 3)
        let mine = try #require(e.yourMatch)
        #expect(mine.foe?.id == "npc-14" && e.youAreIn)
        e.decide(mine, winner: "nobody")
        #expect(e.yourMatch == mine)
        e.decide(mine, winner: "npc-14")
        e.decide(mine, winner: "you")
        #expect(e.yourMatch == nil && !e.youAreIn && e.yourLoss?.foe?.id == "npc-14")
    }

    @Test func battlesYouDontSeeAreFairAndAlwaysTheSame() throws {
        let e = edition(you: nil)
        let m = try #require(e.matches(.sixteen).first)
        #expect(WorldsRules.winner(m, seed: 7) == WorldsRules.winner(m, seed: 7))
        let wins = (0..<400).filter { WorldsRules.winner(m, seed: $0 &* 7_919) == m.a.id }.count
        let chance = WorldsRules.chance(m.a, over: m.b)
        #expect(chance > 0.6 && chance < 0.95)
        #expect(abs(Double(wins) / 400 - chance) < 0.1)
        #expect(abs(WorldsRules.chance(m.a, over: m.b) + WorldsRules.chance(m.b, over: m.a) - 1) < 0.0001)
    }

    @Test func opponentsGetHarderEveryRound() throws {
        let champ = try #require(LeagueHierarchy.npcs(.johto).first { $0.rank == .champion })
        var e = WorldsEntrant(row(1))
        e.id = champ.id; e.region = "johto"; e.rank = .champion
        let levels = WorldsRound.allCases.map {
            WorldsRules.foe(e, rival: nil, round: $0, teamLevel: 80, lastSpeciesID: 1_025)?.level
        }
        #expect(levels == [84, 85, 86, 87])
        // Whatever region they're from, they're never far above you.
        #expect(WorldsRules.foe(e, rival: nil, round: .sixteen, teamLevel: 30, lastSpeciesID: 1_025)?.level == 34)
        #expect(WorldsRules.foe(e, rival: nil, round: .final, teamLevel: 99, lastSpeciesID: 1_025)?.level == 100)
        let r = rival(0, points: 5)
        var guest = WorldsEntrant(row(20, rival: r.id))
        let foe = try #require(WorldsRules.foe(guest, rival: r, round: .sixteen, teamLevel: 60, lastSpeciesID: 1_025))
        #expect(foe.team.count == 6 && foe.rivalID == r.id && foe.level == 63)
        guest.id = "someone-else"
        #expect(WorldsRules.foe(guest, rival: nil, round: .sixteen, teamLevel: 60, lastSpeciesID: 1_025) == nil)
        let paid = WorldsRound.allCases.map { WorldsRules.prize($0, won: true) }
        #expect(paid == paid.sorted() && paid.allSatisfy { $0 > WorldsRules.prize(.final, won: false) })
    }

    @Test func aSavedBracketComesBackWhole() throws {
        var state = LeagueNetworkState()
        var e = edition(you: 5)
        for m in e.matches(.sixteen) { e.decide(m, winner: m.b.id) }
        e.announced = 1
        state.worlds.current = e
        state.worlds.champions = [WorldsChampion(id: "2026-11", name: "Ana", sprite: "x", title: "Kanto Champion", isYou: false)]
        state.career.worldTitles = 2
        let saved = try JSONEncoder().encode(state)
        let back = try JSONDecoder().decode(LeagueNetworkState.self, from: saved)
        #expect(back == state)
        // A bracket that makes no sense is dropped, and nothing else with it.
        state.worlds.current?.entrants.removeLast()
        let cut = try JSONEncoder().encode(state)
        let broken = try JSONDecoder().decode(LeagueNetworkState.self, from: cut)
        #expect(broken.worlds.current == nil && broken.worlds.champions == state.worlds.champions && broken.career.worldTitles == 2)
        // Saves from before it existed.
        let old = try JSONDecoder().decode(LeagueNetworkState.self, from: Data("{}".utf8))
        #expect(old.worlds == WorldsState())
    }
}

@MainActor
@Suite(.serialized)
struct WorldsStoreTests {
    private func makeCareer(champion: Bool) throws -> GameStore {
        let (store, ctx) = try makeStore()
        let mon = addMon(ctx, level: 70, speciesID: 94, types: ["ghost", "poison"], active: true)
        _ = store.setInTeam(mon, true)
        store.extras.update { $0.champions = ["kanto"]; $0.baseStats[94] = .fallback }
        store.foundGym(region: .kanto, name: "", type: "ghost", badgeName: "", badgeArt: 1, look: 0, now: day(1))
        store.updateRegion(.kanto) { s in
            s.build.settled = true
            s.pending = []
            if champion {
                s.rank = .champion
                s.pdl = 900
                s.displacedNPC = LeagueHierarchy.npcs(.kanto).first { $0.rank == .champion }?.id
            }
        }
        store.leagueTickInFlight = true     // no challengers while testing this
        return store
    }

    /// Wins your battle of the round by hand.
    private func fight(_ store: GameStore, won: Bool, _ now: Date) throws -> GymBattleOutcome {
        let match = try #require(store.worldsMatch(now: now))
        let foe = try #require(store.worldsFoe(match))
        let mine = [try #require(store.activePokemon()).uuid.uuidString]
        return store.finishWorldsBattle(match, foe: foe, won: won, fighters: mine, now: now)
    }

    @Test func nothingHappensBeforeItsDays() throws {
        let store = try makeCareer(champion: true)
        store.worldsTick(now: day(20, hour: 23))
        #expect(store.worlds == nil && store.worldsMatch(now: day(20)) == nil)
        store.worldsTick(now: day(29))
        #expect(store.worlds == nil)
    }

    @Test func aGymLeaderOutsideTheTopOnlyWatches() throws {
        let store = try makeCareer(champion: false)
        store.worldsTick(now: day(21))
        let drawn = try #require(store.worlds)
        #expect(!drawn.youPlay && drawn.entrants.count == 16 && store.worldsMatch(now: day(21)) == nil)
        #expect(drawn.round == .sixteen)
        // The others play on the second day of each round.
        store.worldsTick(now: day(22))
        #expect(store.worlds?.round == .quarter)
        store.worldsTick(now: day(22, hour: 20))
        #expect(store.worlds?.round == .quarter)
        store.worldsTick(now: day(28))
        let champion = try #require(store.worlds?.champion)
        #expect(store.network.worlds.champions.map(\.name) == [champion.name])
        #expect(store.career == CareerRecord() || store.career.wins + store.career.losses == 0)
        #expect(!store.showsTrophy)
        // Only one a month.
        let seed = store.worlds?.seed
        store.worldsTick(now: day(28, hour: 20))
        #expect(store.worlds?.seed == seed && store.network.worlds.champions.count == 1)
        store.worldsTick(now: day(21, month: 11))
        #expect(store.network.worlds.champions.count == 1)
    }

    @Test func winningItAllGivesTheTitleAndTheTrophy() throws {
        let store = try makeCareer(champion: true)
        store.worldsTick(now: day(21))
        #expect(store.worlds?.youPlay == true)
        #expect(store.leagueStatusLine(now: day(21))?.title.contains("World Championship") == true)
        #expect(store.regionLeague(.kanto).news.contains { $0.text.contains("you face") })
        let before = store.regionLeague(.kanto), candy = store.candy, fame = store.career.fame
        for (i, round) in WorldsRound.allCases.enumerated() {
            let today = day(21 + i * 2)
            store.worldsTick(now: today)
            #expect(store.worldsMatch(now: today)?.round == round)
            let outcome = try fight(store, won: true, today)
            // Yours is done, so the others play right away.
            if round != .final {
                #expect(store.worlds?.round == round.next && outcome.badgePage == nil)
                // The next round waits for its day.
                #expect(store.worldsMatch(now: today) == nil)
            } else {
                #expect(outcome.trophy && outcome.pages[outcome.badgePage ?? 0].contains("World Champion"))
            }
        }
        #expect(store.worlds?.champion?.isYou == true)
        #expect(store.career.worldTitles == 1 && store.career.wins == 4 && store.showsTrophy)
        #expect(store.career.fame >= fame + 300 && store.career.bestWin != nil)
        #expect(store.network.worlds.champions.first?.isYou == true)
        #expect(store.network.legacy.contains { $0.text == "Won the World Championship of December 2026!" })
        let after = store.regionLeague(.kanto)
        #expect(after.build.funds == before.build.funds + 10_000 && store.candy == candy + WorldsRules.titleCandy)
        // It never touches your seat.
        #expect(after.pdl == before.pdl && after.wins == before.wins && after.losses == before.losses)
        store.toggleTrophyShown()
        #expect(!store.showsTrophy && store.career.worldTitles == 1)
    }

    @Test func losingPutsYouOutAndTheRestGoesOn() throws {
        let store = try makeCareer(champion: true)
        store.worldsTick(now: day(21))
        _ = try fight(store, won: true, day(21))
        store.worldsTick(now: day(23))
        let outcome = try fight(store, won: false, day(23))
        #expect(outcome.pages.contains { $0.contains("ends in the quarterfinals") })
        #expect(store.worldsMatch(now: day(25)) == nil && store.worlds?.youAreIn == false)
        #expect(store.network.legacy.contains { $0.text.contains("Reached the quarterfinals") })
        store.worldsTick(now: day(28))
        let champion = try #require(store.worlds?.champion)
        #expect(!champion.isYou && store.career.worldTitles == 0)
        // The same battle can't be booked twice.
        #expect(store.career.wins == 1 && store.career.losses == 1)
    }

    @Test func yourTeamFightsWhenYouDont() async throws {
        let store = try makeCareer(champion: true)
        store.worldsTick(now: day(21))
        let match = try #require(store.worldsMatch(now: day(21)))
        await store.autoPlayWorlds(match, region: .kanto, roll: 0, now: day(23))
        #expect(store.career.wins == 1 && store.career.handWins == 0)
        #expect(store.regionLeague(.kanto).news.contains { $0.text.contains("fought without you") })
        // Already decided: nothing more happens.
        await store.autoPlayWorlds(match, region: .kanto, roll: 0.9999, now: day(23))
        #expect(store.career.wins + store.career.losses == 1)
        // Two days later, the tick does it.
        store.worldsTick(now: day(23))
        #expect(store.worlds?.round == .quarter && store.worldsMatch(now: day(23)) != nil)
        store.worldsTick(now: day(25, hour: 1))
        #expect(store.worldsTickInFlight)
        for _ in 0..<200 where store.worldsTickInFlight { try await Task.sleep(for: .milliseconds(20)) }
        #expect(store.career.wins + store.career.losses >= 2)
        #expect((store.worlds?.round ?? .final) >= .semi)
    }

    @Test func aWholeWeekAwayStillFinishes() async throws {
        let store = try makeCareer(champion: true)
        store.worldsTick(now: day(21))
        store.worldsTick(now: day(3, month: 1 + 12))
        for _ in 0..<400 where store.worldsTickInFlight { try await Task.sleep(for: .milliseconds(20)) }
        #expect(store.worlds?.isOver == true && store.network.worlds.champions.count == 1)
    }

    @Test func rivalsPlayAndYourHistoryWithThemCounts() throws {
        let store = try makeCareer(champion: true)
        store.extras.update { $0.leagueNetwork.rivals = [rival(0, points: 6), rival(1, points: 3)] }
        store.worldsTick(now: day(21))
        let drawn = try #require(store.worlds)
        #expect(drawn.entrants.filter(\.isRival).count == 2)
        // Their own record moves with what happens to them.
        let before = store.network.rivals.map { $0.careerWins + $0.careerLosses }
        store.worldsTick(now: day(22))
        let after = store.network.rivals.map { $0.careerWins + $0.careerLosses }
        let facingYou = drawn.yourMatch?.foe?.id
        for (i, r) in store.network.rivals.enumerated() { #expect(after[i] == before[i] + (r.id == facingYou ? 0 : 1)) }
        // A battle with one of them is one more between you two.
        var edition = drawn
        edition.winners[0] = Array(repeating: "", count: 8)
        let r = try #require(edition.entrants.last)
        let you = try #require(edition.entrants.firstIndex { $0.isYou })
        edition.entrants.swapAt(you, 0)
        store.extras.update { $0.leagueNetwork.worlds.current = edition }
        let match = try #require(store.worldsMatch(now: day(21)))
        #expect(match.foe?.id == r.id)
        let meetings = store.rival(r.id)?.meetings ?? 0
        _ = try fight(store, won: true, day(21))
        #expect(store.rival(r.id)?.meetings == meetings + 1 && store.rival(r.id)?.lastWon == true)
    }
}
