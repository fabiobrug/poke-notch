//
//  BattleSwitchTests.swift
//  PokeNotchTests
//
//  Switching mid-battle (engine rules) and the pre-battle order (lineups).
//

import Foundation
import Testing
@testable import PokeNotch

struct BattleSwitchTests {
    private func mon(_ id: String, _ types: [String] = ["normal"], level: Int = 30, speed: Int = 70) -> Combatant {
        let base = BaseStats(hp: 70, attack: 70, defense: 70, spAttack: 70, spDefense: 70, speed: speed)
        // A plain move (always hits, no side effects) keeps these turn-order tests exact.
        return Combatant(id: id, name: id, types: types, level: level,
                         stats: BattleStats.compute(base: base, level: level), spritePath: nil,
                         moves: [MoveCatalog.move("strength")!])
    }

    private func attackTarget(_ events: [BattleEvent]) -> (side: BattleSide, target: Int)? {
        for event in events {
            if case let .attack(side, _, target, _, _, _, _, _) = event { return (side, target) }
        }
        return nil
    }

    @Test func cannotSwitchToActiveFaintedOrMissing() {
        let engine = BattleEngine(player: [mon("a"), mon("b")], opponent: [mon("x")], seed: 1)
        #expect(engine.canSwitch(to: 0) == false)
        #expect(engine.canSwitch(to: 1))
        #expect(engine.canSwitch(to: 2) == false)
        #expect(engine.canSwitch(to: -1) == false)
    }

    @Test func switchGoesFirstAndUsesThePlayersTurn() {
        // The opponent is faster, yet the switch happens before its attack, and it
        // then hits the Pokémon that came in.
        var engine = BattleEngine(player: [mon("a", speed: 40), mon("b", speed: 40)],
                                  opponent: [mon("x", speed: 150)], seed: 2)
        let events = engine.step(playerSwitch: 1)
        #expect(events == [.recall(side: .player, index: 0), .switchIn(side: .player, index: 1)])
        #expect(engine.activeIndex(.player) == 1)

        let next = engine.step()
        #expect(attackTarget(next)?.side == .opponent)
        #expect(attackTarget(next)?.target == 1)
        // The player didn't also attack that round: a new round starts next.
        #expect(engine.team(.opponent)[0].hp == engine.team(.opponent)[0].stats.maxHP)
    }

    @Test func switchWaitsWhenThePlayerAlreadyActedThisRound() {
        var engine = BattleEngine(player: [mon("a", level: 50, speed: 150), mon("b", level: 50)],
                                  opponent: [mon("x", level: 50, speed: 40)], seed: 3)
        let first = engine.step() // the faster player attacks
        #expect(attackTarget(first)?.side == .player)

        // Asking now: the opponent still gets its attack on the current Pokémon first.
        let second = engine.step(playerSwitch: 1)
        #expect(attackTarget(second)?.side == .opponent)
        #expect(attackTarget(second)?.target == 0)
        #expect(engine.activeIndex(.player) == 0)

        // Next round: the switch goes before anything else.
        let third = engine.step(playerSwitch: 1)
        #expect(third.first == .recall(side: .player, index: 0))
        #expect(engine.activeIndex(.player) == 1)
    }

    @Test func faintLetsThePlayerPickWhoIsNext() {
        var engine = BattleEngine(player: [mon("weak", level: 3), mon("b", level: 40), mon("c", level: 40)],
                                  opponent: [mon("x", level: 80, speed: 150)], seed: 4)
        var guardSteps = 0
        while !engine.awaitingPlayerReplacement, !engine.isOver, guardSteps < 20 {
            _ = engine.step()
            guardSteps += 1
        }
        #expect(engine.awaitingPlayerReplacement)
        #expect(engine.canSwitch(to: 0) == false) // fainted
        #expect(engine.canSwitch(to: 2))

        #expect(engine.sendReplacement(2) == [.switchIn(side: .player, index: 2)])
        #expect(engine.activeIndex(.player) == 2)
        #expect(engine.awaitingPlayerReplacement == false)
        #expect(engine.sendReplacement(1).isEmpty) // only once
    }

    @Test func noPickFallsBackToNextInOrder() {
        var engine = BattleEngine(player: [mon("weak", level: 3), mon("b", level: 40), mon("c", level: 40)],
                                  opponent: [mon("x", level: 80, speed: 150)], seed: 4)
        while !engine.awaitingPlayerReplacement, !engine.isOver { _ = engine.step() }
        #expect(engine.step() == [.switchIn(side: .player, index: 1)])
    }

    @Test func lastPokemonComesOutWithoutAsking() {
        var engine = BattleEngine(player: [mon("weak", level: 3), mon("b", level: 40)],
                                  opponent: [mon("x", level: 80, speed: 150)], seed: 5)
        var sawAutoSwitch = false
        while !engine.isOver {
            let events = engine.step()
            #expect(engine.awaitingPlayerReplacement == false)
            if events.contains(.switchIn(side: .player, index: 1)) { sawAutoSwitch = true }
        }
        #expect(sawAutoSwitch)
    }

    @Test func battlesWithSwitchingStillEnd() {
        var engine = BattleEngine(player: [mon("a"), mon("b"), mon("c")],
                                  opponent: [mon("x"), mon("y"), mon("z")], seed: 6)
        var steps = 0
        // Keeps bouncing between Pokémon; the action cap still ends it.
        while !engine.isOver, steps < 500 {
            let target = (engine.activeIndex(.player) + 1) % 3
            _ = engine.step(playerSwitch: engine.canSwitch(to: target) ? target : nil)
            steps += 1
        }
        #expect(engine.isOver)
    }
}

struct BattleLineupRuleTests {
    @Test func savedOrderFirstThenNewcomersInDefaultOrder() {
        #expect(BattleLineup.order(default: [1, 2, 3, 4], saved: nil) == [1, 2, 3, 4])
        #expect(BattleLineup.order(default: [1, 2, 3, 4], saved: []) == [1, 2, 3, 4])
        #expect(BattleLineup.order(default: [1, 2, 3, 4], saved: [3, 1]) == [3, 1, 2, 4])
        // Members who left the party are dropped; duplicates ignored.
        #expect(BattleLineup.order(default: [1, 2, 4], saved: [3, 4, 4, 1, 2]) == [4, 1, 2])
    }

    @Test func swappingTradesPlaces() {
        #expect(BattleLineup.swapping([1, 2, 3, 4], 1, 4) == [4, 2, 3, 1])
        #expect(BattleLineup.swapping([1, 2, 3], 2, 2) == [1, 2, 3])
        #expect(BattleLineup.swapping([1, 2, 3], 2, 9) == [1, 2, 3])
    }

    @Test func lineupsSurviveASaveRoundTrip() throws {
        var state = GameExtrasState()
        let id = UUID()
        state.battleLineups["tower"] = [id]
        let decoded = try JSONDecoder().decode(GameExtrasState.self, from: JSONEncoder().encode(state))
        #expect(decoded.battleLineups["tower"] == [id])
        // Older saves without the key still load.
        let legacy = try JSONDecoder().decode(GameExtrasState.self, from: Data(#"{"candy": 3}"#.utf8))
        #expect(legacy.battleLineups.isEmpty)
        #expect(legacy.candy == 3)
    }
}

@MainActor
struct BattleLineupStoreTests {
    @Test func gymDefaultsToBestMatchupAndRemembersYourOrder() throws {
        let (store, ctx) = try makeStore()
        let grass = addMon(ctx, level: 10, speciesID: 1, types: ["grass"])
        store.setActive(grass)
        let fire = addMon(ctx, level: 10, speciesID: 4, types: ["fire"])
        let water = addMon(ctx, level: 10, speciesID: 7, types: ["water"])
        let normal = addMon(ctx, level: 10, speciesID: 16, types: ["normal"])
        for mon in [fire, water, normal] { store.setInTeam(mon, true) }
        let brock = GymCatalog.gym(id: "kanto-brock")!
        let context = BattleLineupContext.gym(brock.id)

        // Rock gym: grass and water first, fire last (weak to rock).
        let auto = store.gymLineup(for: brock).map(\.speciesID)
        #expect(auto.count == 3)
        #expect(Set(auto.prefix(2)) == [1, 7])
        #expect(!auto.contains(4))
        #expect(store.battleParty(context).last?.speciesID == 4)

        // Bring the benched fire type in as the lead.
        store.swapInLineup(context, fire.uuid, store.gymLineup(for: brock)[0].uuid)
        #expect(store.gymLineup(for: brock).first?.speciesID == 4)
        #expect(store.hasCustomLineup(context))
        // Other gyms keep their own default.
        #expect(store.hasCustomLineup(.gym("kanto-misty")) == false)

        store.resetLineup(context)
        #expect(store.gymLineup(for: brock).map(\.speciesID) == auto)
    }

    @Test func towerAndLeagueFollowPartyOrderUntilChanged() throws {
        let (store, ctx) = try makeStore()
        let a = addMon(ctx, level: 10, speciesID: 1)
        store.setActive(a)
        let b = addMon(ctx, level: 10, speciesID: 2)
        let c = addMon(ctx, level: 10, speciesID: 3)
        let d = addMon(ctx, level: 10, speciesID: 4)
        for mon in [b, c, d] { store.setInTeam(mon, true) }

        #expect(store.towerLineup().map(\.speciesID) == [1, 2, 3])
        store.swapInLineup(.tower, a.uuid, d.uuid)
        #expect(store.towerLineup().map(\.speciesID) == [4, 2, 3])
        #expect(store.battleParty(.tower).map(\.speciesID) == [4, 2, 3, 1])
        // The team itself (Party tab) is untouched.
        #expect(store.teamMembers().map(\.speciesID) == [1, 2, 3, 4])

        #expect(store.leagueParty(.kanto).map(\.speciesID) == [1, 2, 3, 4])
        store.swapInLineup(.league(GymRegion.kanto.rawValue), c.uuid, a.uuid)
        #expect(store.leagueParty(.kanto).map(\.speciesID) == [3, 2, 1, 4])
        #expect(store.leagueParty(.johto).map(\.speciesID) == [1, 2, 3, 4])
    }
}
