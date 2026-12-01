//
//  FaithfulBattleTests.swift
//  PokeNotchTests
//
//  The battle engine plays by the DS games' rules (Gen 4/5): the damage formula,
//  ×2 critical hits, accuracy, priority, Speed ties, recharge, two-turn moves,
//  status conditions, and Mega Evolution before any move.
//

import Foundation
import Testing
@testable import PokeNotch

struct FaithfulBattleTests {
    private let flat = BattleStats(maxHP: 150, attack: 100, defense: 100, spAttack: 100, spDefense: 100, speed: 100)
    /// Lots of HP so nobody faints while a rule plays out.
    private let tank = BattleStats(maxHP: 999, attack: 100, defense: 100, spAttack: 100, spDefense: 100, speed: 100)

    private func mon(_ id: String, _ types: [String], stats: BattleStats? = nil, moves: [String],
                     speed: Int? = nil) -> Combatant {
        var s = stats ?? flat
        if let speed { s.speed = speed }
        return Combatant(id: id, name: id, types: types, level: 50, stats: s, spritePath: nil,
                         moves: moves.map { MoveCatalog.move($0)! })
    }

    private func isPlayerHit(_ event: BattleEvent) -> Bool {
        if case .attack(.player, _, _, _, _, _, _, _) = event { true } else { false }
    }

    @Test func damageFollowsTheGen5Formula() {
        // Lv50, 80 power, A = D = 100: floor(floor(22 × 80 × 100 / 100) / 50) + 2 = 37.
        let water = mon("a", ["water"], moves: ["strength"])
        let target = mon("d", ["water"], moves: ["strength"])
        let strength = MoveCatalog.move("strength")!
        #expect(BattleEngine.damage(attacker: water, defender: target, move: strength, critical: false, roll: 100) == 37)
        #expect(BattleEngine.damage(attacker: water, defender: target, move: strength, critical: false, roll: 85) == 31)
        // Critical hits are ×2 in the DS games.
        #expect(BattleEngine.damage(attacker: water, defender: target, move: strength, critical: true, roll: 100) == 74)
        // Same-type attack bonus ×1.5.
        let normal = mon("n", ["normal"], moves: ["strength"])
        #expect(BattleEngine.damage(attacker: normal, defender: target, move: strength, critical: false, roll: 100) == 55)
    }

    @Test func burnHalvesPhysicalDamage() {
        var burned = mon("a", ["water"], moves: ["strength"])
        burned.status = .burn
        let target = mon("d", ["water"], moves: ["strength"])
        // floor(35 / 2) + 2.
        #expect(BattleEngine.damage(attacker: burned, defender: target, move: MoveCatalog.move("strength")!,
                                    critical: false, roll: 100) == 19)
    }

    @Test func statStagesAndParalysis() {
        #expect(BattleEngine.stageMultiplier(1) == 1.5)
        #expect(BattleEngine.stageMultiplier(-1) == 2.0 / 3)
        #expect(BattleEngine.stageMultiplier(6) == 4)
        #expect(BattleEngine.stageMultiplier(-6) == 0.25)
        var slow = mon("a", ["normal"], moves: ["strength"])
        slow.status = .paralysis
        #expect(slow.effectiveSpeed == 25)
    }

    @Test func priorityMovesGoFirst() {
        var engine = BattleEngine(player: [mon("p", ["normal"], moves: ["quick-attack"], speed: 10)],
                                  opponent: [mon("o", ["normal"], moves: ["strength"], speed: 200)], seed: 1)
        guard case let .useMove(side, _, move) = engine.step().first else { Issue.record("no move"); return }
        #expect(side == .player)
        #expect(move.id == "quick-attack")
    }

    @Test func speedTiesAreACoinFlip() {
        var firsts: Set<BattleSide> = []
        for seed in UInt64(0)..<30 {
            var engine = BattleEngine(player: [mon("p", ["normal"], moves: ["strength"])],
                                      opponent: [mon("o", ["normal"], moves: ["strength"])], seed: seed)
            if case let .useMove(side, _, _) = engine.step().first { firsts.insert(side) }
        }
        #expect(firsts == [.player, .opponent])
    }

    @Test func inaccurateMovesMissAndSureHitsNeverDo() {
        func misses(_ move: String) -> Int {
            (UInt64(0)..<60).reduce(0) { count, seed in
                var engine = BattleEngine(player: [mon("p", ["fighting"], moves: [move], speed: 150)],
                                          opponent: [mon("o", ["water"], moves: ["strength"])], seed: seed)
                return count + engine.step().filter { if case .miss = $0 { true } else { false } }.count
            }
        }
        #expect(misses("dynamic-punch") > 10) // 50% accurate
        #expect(misses("aura-sphere") == 0)   // never misses
    }

    @Test func hyperBeamNeedsARecharge() {
        for seed in UInt64(0)..<20 {
            var engine = BattleEngine(player: [mon("p", ["normal"], stats: tank, moves: ["hyper-beam"], speed: 150)],
                                      opponent: [mon("o", ["normal"], stats: tank, moves: ["strength"], speed: 50)],
                                      seed: seed)
            let firstTurn = engine.step() + engine.step()
            guard firstTurn.contains(where: isPlayerHit) else { continue } // it missed (90%)
            #expect(engine.step().first == .cantMove(side: .player, index: 0, reason: .recharge))
            return
        }
        Issue.record("Hyper Beam never landed")
    }

    @Test func twoTurnMovesChargeFirst() {
        let solarBeam = MoveCatalog.move("solar-beam")!
        var engine = BattleEngine(player: [mon("p", ["grass"], stats: tank, moves: ["solar-beam"], speed: 150)],
                                  opponent: [mon("o", ["water"], stats: tank, moves: ["strength"], speed: 50)], seed: 1)
        #expect(engine.step() == [.useMove(side: .player, index: 0, move: solarBeam),
                                  .charging(side: .player, index: 0, move: solarBeam)])
        _ = engine.step() // the foe's move, end of turn
        #expect(engine.step().contains(where: isPlayerHit))
    }

    @Test func flyingUpHighDodgesTheFoe() {
        var engine = BattleEngine(player: [mon("p", ["flying"], stats: tank, moves: ["fly"], speed: 150)],
                                  opponent: [mon("o", ["normal"], stats: tank, moves: ["strength"], speed: 50)], seed: 2)
        _ = engine.step() // Fly: up high
        #expect(engine.step().contains(.avoided(side: .player, index: 0)))
    }

    @Test func fireTypesCantBeBurned() {
        func burns(_ targetTypes: [String]) -> Bool {
            var engine = BattleEngine(player: [mon("p", ["fire"], stats: tank, moves: ["inferno"], speed: 150)],
                                      opponent: [mon("o", targetTypes, stats: tank, moves: ["strength"], speed: 50)],
                                      seed: 3)
            for _ in 0..<30 {
                let events = engine.step()
                if events.contains(where: { if case .status(.opponent, _, .burn) = $0 { true } else { false } }) {
                    return true
                }
            }
            return false
        }
        #expect(burns(["normal"]))
        #expect(!burns(["fire"]))
    }

    @Test func outrageEndsInConfusion() {
        var engine = BattleEngine(player: [mon("p", ["dragon"], stats: tank, moves: ["outrage"], speed: 150)],
                                  opponent: [mon("o", ["normal"], stats: tank, moves: ["strength"], speed: 50)], seed: 4)
        var events: [BattleEvent] = []
        for _ in 0..<8 { events += engine.step() } // four turns
        #expect(events.contains(.confused(side: .player, index: 0, fatigue: true)))
    }

    @Test func megaEvolutionComesBeforeAnyMove() {
        let stats = BattleStats.compute(base: .fallback, level: 50)
        let megaStats = BattleStats.compute(base: BaseStats(hp: 70, attack: 145, defense: 88, spAttack: 140,
                                                            spDefense: 70, speed: 112), level: 50)
        let mega = MegaTransform(name: "Mega Lucario", types: ["fighting", "steel"], stats: megaStats, spritePath: nil)
        let lucario = Combatant(id: "a", name: "Lucario", types: ["fighting", "steel"], level: 50, stats: stats,
                                spritePath: nil, moves: [MoveCatalog.move("aura-sphere")!], mega: mega)
        // The foe is much faster, yet Mega Evolution still happens first.
        var engine = BattleEngine(player: [lucario],
                                  opponent: [mon("o", ["normal"], stats: tank, moves: ["strength"], speed: 400)], seed: 5)
        #expect(engine.step() == [.megaEvolve(side: .player, index: 0, from: "Lucario", into: "Mega Lucario")])
        guard case let .useMove(side, _, _) = engine.step().first else { Issue.record("no move"); return }
        #expect(side == .opponent)
    }
}
