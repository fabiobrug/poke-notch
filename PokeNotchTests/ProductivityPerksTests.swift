//
//  ProductivityPerksTests.swift
//  PokeNotchTests
//
//  Daily quests, Pokédex bonus, candy, breaks and groove — pure
//  rules plus the GameStore wiring (in-memory store, temp extras file).
//

import Foundation
import SwiftData
import Testing
@testable import PokeNotch

struct ProductivityPerkRuleTests {
    private let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test func questBoardIsStablePerDayAndHasThreeKinds() {
        let a = DailyQuestBoard.quests(for: t0)
        let b = DailyQuestBoard.quests(for: t0.addingTimeInterval(3600))
        #expect(a == b)
        #expect(a.count == 3)
        #expect(a[0].kind == .typeCharacters)
        #expect(Set(a.map(\.id)).count == 3)
    }

    @Test func questBoardsVaryAcrossDays() {
        let boards = (0..<14).map { DailyQuestBoard.quests(for: t0.addingTimeInterval(Double($0) * 86_400)).map(\.id) }
        #expect(Set(boards.map { $0.joined(separator: ",") }).count > 1)
    }

    @Test func pokedexBonusSteps() {
        #expect(PokedexBonus.bonus(uniqueSpecies: 9) == 0)
        #expect(PokedexBonus.bonus(uniqueSpecies: 10) == 0.01)
        #expect(PokedexBonus.bonus(uniqueSpecies: 1_000) == PokedexBonus.cap)
        #expect(PokedexBonus.nextMilestone(uniqueSpecies: 37) == 40)
        #expect(PokedexBonus.nextMilestone(uniqueSpecies: 500) == nil)
    }

    @Test func candyValues() {
        #expect(CandyRules.transferValue(level: 1) == 1)
        #expect(CandyRules.transferValue(level: 25) == 3)
        #expect(CandyRules.feedCost(level: 9) == 1)
        #expect(CandyRules.feedCost(level: 10) == 2)
    }

    @Test func duplicatesKeepBestOrProtected() {
        struct Copy { let level: Int; let protected: Bool }
        let noneProtected = [Copy(level: 3, protected: false), Copy(level: 9, protected: false), Copy(level: 5, protected: false)]
        let out = CandyRules.duplicatesToTransfer(noneProtected, isProtected: \.protected, level: \.level)
        #expect(out.map(\.level).sorted() == [3, 5])

        let oneProtected = [Copy(level: 3, protected: true), Copy(level: 9, protected: false)]
        #expect(CandyRules.duplicatesToTransfer(oneProtected, isProtected: \.protected, level: \.level).map(\.level) == [9])

        #expect(CandyRules.duplicatesToTransfer([Copy(level: 1, protected: false)], isProtected: \.protected, level: \.level).isEmpty)
    }

    @Test func breakAfterLongBlockEarnsRested() {
        var tracker = BreakTracker()
        var now = t0
        var earned = tracker.record(at: now)
        #expect(!earned)
        // Type every minute for 55 minutes.
        for _ in 0..<55 { now += 60; earned = earned || tracker.record(at: now) }
        #expect(!earned)
        #expect(tracker.needsBreak(now: now))
        // 6-minute break, then back to work.
        now += 6 * 60
        let rested = tracker.record(at: now)
        #expect(rested)
        #expect(!tracker.needsBreak(now: now))
    }

    @Test func shortBlockBreakEarnsNothing() {
        var tracker = BreakTracker()
        var now = t0
        _ = tracker.record(at: now)
        for _ in 0..<10 { now += 60; _ = tracker.record(at: now) }
        now += 10 * 60
        let rested = tracker.record(at: now)
        #expect(!rested)
    }

    @Test func grooveScalesWithDancers() {
        #expect(GrooveBonus.bonus(dancers: 3, isPlaying: false) == 0)
        #expect(abs(GrooveBonus.bonus(dancers: 3, isPlaying: true) - 0.15) < 1e-9)
        #expect(GrooveBonus.bonus(dancers: 6, isPlaying: true) == GrooveBonus.cap)
        #expect(GrooveBonus.bonus(dancers: 7, isPlaying: true) == GrooveBonus.cap)
    }

    @Test func extrasCountersRollOverDaily() {
        var state = GameExtrasState()
        state.rollDay(now: t0)
        state.catchesToday = 2
        state.claimedQuestIDs = ["x"]
        state.candy = 5
        state.rollDay(now: t0.addingTimeInterval(3600))
        #expect(state.catchesToday == 2)
        state.rollDay(now: t0.addingTimeInterval(86_400 * 2))
        #expect(state.catchesToday == 0)
        #expect(state.claimedQuestIDs.isEmpty)
        #expect(state.candy == 5)
    }
}

@MainActor
struct GameStorePerkTests {
    @Test func transferGivesCandyButKeepsDexAndProtectsTeam() throws {
        let (store, ctx) = try makeStore()
        let active = addMon(ctx, level: 5, speciesID: 1)
        store.setActive(active)
        let spare = addMon(ctx, level: 12, speciesID: 4)
        store.registerInDex(4)

        #expect(!store.canTransfer(active))
        #expect(store.transfer(active) == 0)
        #expect(store.transfer(spare) == 2)
        // Some days one of the daily tasks is "transfer a Pokémon": it pays out too.
        let claimed = Set(store.extras.state.claimedQuestIDs)
        let taskCandy = store.todayQuests().filter { claimed.contains($0.id) }.reduce(0) { $0 + $1.candyReward }
        #expect(store.candy == 2 + taskCandy)
        #expect(!store.isNewSpecies(4))
        #expect(store.allOwned().count == 1)
    }

    @Test func transferAllDuplicatesKeepsOnePerSpecies() throws {
        let (store, ctx) = try makeStore()
        store.setActive(addMon(ctx, level: 5, speciesID: 1))
        addMon(ctx, level: 2, speciesID: 1)
        addMon(ctx, level: 3, speciesID: 7)
        addMon(ctx, level: 8, speciesID: 7)
        let shiny = addMon(ctx, level: 1, speciesID: 7)
        shiny.isShiny = true

        let result = store.transferAllDuplicates()
        #expect(result.count == 3) // the lv2 #1 and both non-shiny #7 (shiny is kept)
        #expect(Set(store.allOwned().map(\.speciesID)) == [1, 7])
        #expect(store.allOwned().contains { $0.isShiny })
    }

    @Test func feedingCandyGivesExactlyOneLevel() throws {
        let (store, ctx) = try makeStore()
        store.setActive(addMon(ctx, level: 5, speciesID: 1))
        let spare = addMon(ctx, level: 3, speciesID: 9)
        spare.currentXP = 10
        #expect(!store.canFeed(spare))
        store.extras.update { $0.candy = 3 }
        store.feedCandy(spare)
        #expect(spare.level == 4)
        #expect(spare.currentXP == 0)
        // 3 - 1 spent, plus any quest feeding just auto-completed (e.g. "Feed a candy").
        let questCandy = store.todayQuests().filter(store.isQuestClaimed).reduce(0) { $0 + $1.candyReward }
        #expect(store.candy == 2 + questCandy)
    }

    @Test func questClaimRequiresProgressAndPaysOnce() throws {
        let (store, ctx) = try makeStore()
        store.setActive(addMon(ctx, level: 5, speciesID: 1))
        let quest = DailyQuest(id: "catch-1", kind: .catchPokemon, target: 1, candyReward: 2, xpReward: 30)
        store.claimQuest(quest)
        #expect(!store.isQuestClaimed(quest))
        store.extras.update { $0.catchesToday = 1 }
        store.claimQuest(quest)
        store.claimQuest(quest)
        #expect(store.isQuestClaimed(quest))
        #expect(store.candy == 2)
    }

    @Test func completedQuestsPayOutAutomatically() throws {
        let (store, ctx) = try makeStore()
        store.setActive(addMon(ctx, level: 5, speciesID: 1))
        // Satisfy every possible "care" quest, then trigger via a transfer.
        store.extras.update { $0.catchesToday = 5; $0.fedToday = 5 }
        addMon(ctx, level: 2, speciesID: 9)
        let spare = addMon(ctx, level: 2, speciesID: 10)
        store.transfer(spare)
        let care = store.todayQuests()[2]
        #expect(store.isQuestClaimed(care))
        #expect(store.completedQuestCount() >= 1)
        #expect(store.candy >= 1 + care.candyReward)
    }

    @Test func dexSeedsFromOwnedAndBoostsXP() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let ctx = ModelContext(container)
        ctx.insert(GameSettings())
        ctx.insert(PlayerProgress())
        for id in 1...10 { addMon(ctx, level: 1, speciesID: id) }
        let store = GameStore(context: ctx, extras: makeTestExtras(), defaults: makeTestDefaults())
        #expect(store.dexCount == 10)
        #expect(store.dexBonus() == 0.01)
        #expect(abs(store.perkXPMultiplier() - 1.01) < 1e-9)
    }
}

@MainActor
struct TeamOrderTests {
    @Test func reorderPersistsAndNewMembersGoLast() throws {
        let (store, ctx) = try makeStore()
        let a = addMon(ctx, level: 5, speciesID: 1)
        store.setActive(a)
        let b = addMon(ctx, level: 5, speciesID: 2)
        let c = addMon(ctx, level: 5, speciesID: 3)
        store.setInTeam(b, true)
        store.setInTeam(c, true)
        #expect(store.teamMembers().map(\.speciesID) == [1, 2, 3])

        store.moveTeamMember(c.uuid, to: a.uuid)
        #expect(store.teamMembers().map(\.speciesID) == [3, 1, 2])
        store.moveTeamMember(c.uuid, to: b.uuid)
        #expect(store.teamMembers().map(\.speciesID) == [1, 2, 3])
        store.moveTeamMember(a.uuid, to: c.uuid)
        #expect(store.teamMembers().map(\.speciesID) == [2, 3, 1])

        let d = addMon(ctx, level: 5, speciesID: 4)
        store.setInTeam(d, true)
        #expect(store.teamMembers().map(\.speciesID) == [2, 3, 1, 4])
    }
}
