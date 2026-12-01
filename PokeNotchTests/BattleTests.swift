//
//  BattleTests.swift
//  PokeNotchTests
//
//  Type chart, stat scaling, the stepwise battle engine, raid phases and gym rules.
//

import Foundation
import Testing
@testable import PokeNotch

struct TypeChartTests {
    @Test func classicMatchups() {
        #expect(TypeChart.effectiveness(attack: "fire", defender: ["grass"]) == 2)
        #expect(TypeChart.effectiveness(attack: "water", defender: ["fire", "rock"]) == 4)
        #expect(TypeChart.effectiveness(attack: "electric", defender: ["ground"]) == 0)
        #expect(TypeChart.effectiveness(attack: "fighting", defender: ["normal", "ghost"]) == 0)
        #expect(TypeChart.effectiveness(attack: "dragon", defender: ["fairy"]) == 0)
        #expect(TypeChart.effectiveness(attack: "ice", defender: ["dragon", "flying"]) == 4)
    }

    @Test func bestMovePicksStrongestOwnType() {
        let move = TypeChart.bestMove(attackerTypes: ["normal", "flying"], defender: ["grass"])
        #expect(move.type == "flying")
        #expect(move.multiplier == 2)
        #expect(TypeChart.bestMove(attackerTypes: [], defender: ["rock"]).type == "normal")
    }

    @Test func everyTypeHasARow() {
        for type in TypeChart.allTypes {
            #expect(TypeChart.effectiveness(attack: type, defender: ["normal"]) >= 0)
        }
    }
}

struct BattleEngineTests {
    private func mon(_ id: String, _ types: [String], level: Int, base: BaseStats = .fallback) -> Combatant {
        Combatant(id: id, name: id, types: types, level: level,
                  stats: BattleStats.compute(base: base, level: level), spritePath: nil)
    }

    @Test func statsGrowWithLevelAndPrestige() {
        let low = BattleStats.compute(base: .fallback, level: 10)
        let high = BattleStats.compute(base: .fallback, level: 50)
        let starred = BattleStats.compute(base: .fallback, level: 50, prestige: 3)
        #expect(high.maxHP > low.maxHP)
        #expect(high.attack > low.attack)
        #expect(starred.attack > high.attack)
    }

    @Test func sameSeedSameBattle() {
        let player = [mon("a", ["fire"], level: 30), mon("b", ["water"], level: 30)]
        let opponent = [mon("x", ["grass"], level: 30), mon("y", ["rock"], level: 30)]
        var e1 = BattleEngine(player: player, opponent: opponent, seed: 42)
        var e2 = BattleEngine(player: player, opponent: opponent, seed: 42)
        #expect(e1.runToEnd() == e2.runToEnd())
        #expect(e1.winner == e2.winner)
    }

    @Test func muchStrongerTeamWins() {
        let player = (0..<3).map { mon("p\($0)", ["fire"], level: 80) }
        let opponent = (0..<3).map { mon("o\($0)", ["grass"], level: 10) }
        var engine = BattleEngine(player: player, opponent: opponent, seed: 7)
        let events = engine.runToEnd()
        #expect(engine.winner == .player)
        #expect(events.last == .victory(.player))
        #expect(events.filter { if case .faint(.opponent, _) = $0 { true } else { false } }.count == 3)
    }

    @Test func criticalHitDoublesDamageAndGhostsAreImmune() {
        let a = mon("a", ["normal"], level: 40), d = mon("d", ["normal"], level: 40)
        let bodySlam = MoveCatalog.move("body-slam")!
        let normal = BattleEngine.damage(attacker: a, defender: d, move: bodySlam, critical: false)
        let critical = BattleEngine.damage(attacker: a, defender: d, move: bodySlam, critical: true)
        #expect(abs(critical - normal * 2) <= 2)
        let ghost = mon("g", ["ghost"], level: 40)
        #expect(BattleEngine.damage(attacker: a, defender: ghost, move: bodySlam, critical: false) == 0)
    }

    @Test func stabAndPowerMatter() {
        let a = mon("a", ["fire"], level: 40), d = mon("d", ["normal"], level: 40)
        let ember = MoveCatalog.move("ember")!, flamethrower = MoveCatalog.move("flamethrower")!
        let weak = BattleEngine.damage(attacker: a, defender: d, move: ember, critical: false)
        let strong = BattleEngine.damage(attacker: a, defender: d, move: flamethrower, critical: false)
        #expect(strong > weak * 2)
    }

    @Test func attacksUseRealMoves() {
        var engine = BattleEngine(player: [mon("p", ["water"], level: 30)], opponent: [mon("o", ["fire"], level: 30)], seed: 5)
        let events = engine.runToEnd()
        let names = events.compactMap { e -> String? in
            if case let .attack(.player, _, _, move, _, _, _, _) = e { return move.id } else { return nil }
        }
        #expect(!names.isEmpty)
        #expect(names.allSatisfy { MoveCatalog.move($0) != nil })
    }

    @Test func immuneStalemateStillEnds() {
        // Normal vs Ghost: neither can hurt the other.
        var engine = BattleEngine(player: [mon("n", ["normal"], level: 20)],
                                  opponent: [mon("g", ["ghost"], level: 20)], seed: 1)
        _ = engine.runToEnd()
        #expect(engine.isOver)
    }

    @Test func fasterSideActsFirst() {
        let fast = BaseStats(hp: 70, attack: 70, defense: 70, spAttack: 70, spDefense: 70, speed: 150)
        var engine = BattleEngine(player: [mon("slow", ["normal"], level: 30)],
                                  opponent: [mon("fast", ["normal"], level: 30, base: fast)], seed: 3)
        let first = engine.step()
        guard case let .useMove(side, _, _) = first.first else { Issue.record("no move"); return }
        #expect(side == .opponent)
    }
}

struct MoveCatalogTests {
    private let learnset = [LearnEntry(move: "tackle", level: 1), LearnEntry(move: "ember", level: 7),
                            LearnEntry(move: "fire-fang", level: 17), LearnEntry(move: "slash-unknown", level: 20),
                            LearnEntry(move: "flamethrower", level: 30), LearnEntry(move: "flare-blitz", level: 46)]

    @Test func movesetIsStrongestLearnedWithCoverage() {
        let at35 = MoveCatalog.moveset(learnset: learnset, level: 35, types: ["fire"]).map(\.id)
        #expect(at35 == ["flamethrower", "fire-fang", "tackle"])  // max 2 fire; unknown slugs ignored
        let at50 = MoveCatalog.moveset(learnset: learnset, level: 50, types: ["fire"]).map(\.id)
        #expect(at50 == ["flare-blitz", "flamethrower", "tackle"])
        let at5 = MoveCatalog.moveset(learnset: learnset, level: 5, types: ["fire"]).map(\.id)
        #expect(at5 == ["tackle"])
    }

    @Test func fallbackWhenNoLearnset() {
        let moves = MoveCatalog.moveset(learnset: [], level: 10, types: ["water"])
        #expect(!moves.isEmpty)
        #expect(moves.contains { $0.type == "water" })
        #expect(moves.allSatisfy { $0.power <= 60 })
    }

    @Test func rankingPrefersSuperEffective() {
        let moves = [MoveCatalog.move("thunderbolt")!, MoveCatalog.move("surf")!]
        let ranked = MoveCatalog.ranked(moves, attackerTypes: ["electric"], attack: 1, spAttack: 1,
                                        defenderTypes: ["ground"], defense: 1, spDefense: 1)
        #expect(ranked.first?.id == "surf")
        #expect(MoveCatalog.move("thunder-punch")?.displayName == "Thunder Punch")
    }

    @Test func pickedMovesComeFirstAndOpenSlotsFillThemselves() {
        #expect(MoveCatalog.learnable(learnset: learnset, level: 35).map(\.id) == ["flamethrower", "fire-fang", "ember", "tackle"])
        let picked = MoveCatalog.moveset(learnset: learnset, level: 50, types: ["fire"], chosen: ["ember", "tackle"]).map(\.id)
        #expect(picked == ["ember", "tackle", "flare-blitz", "flamethrower"])
        // A move it hasn't learned is skipped; nothing valid left = automatic.
        #expect(MoveCatalog.moveset(learnset: learnset, level: 10, types: ["fire"], chosen: ["flare-blitz"]).map(\.id)
                == MoveCatalog.moveset(learnset: learnset, level: 10, types: ["fire"]).map(\.id))
        let five = ["tackle", "ember", "fire-fang", "flamethrower", "flare-blitz"]
        #expect(MoveCatalog.moveset(learnset: learnset, level: 50, types: ["fire"], chosen: five).map(\.id) == Array(five.prefix(4)))
    }
}

@MainActor
struct MovePickTests {
    @Test func pickedMovesAreSavedAndUsedInBattle() async throws {
        let (store, ctx) = try makeStore()
        let mon = addMon(ctx, level: 50, speciesID: 4, types: ["fire"])
        store.extras.update {
            $0.learnsetCache[4] = [LearnEntry(move: "tackle", level: 1), LearnEntry(move: "ember", level: 7),
                                   LearnEntry(move: "flamethrower", level: 30), LearnEntry(move: "flare-blitz", level: 46)]
            $0.baseStats[4] = .fallback
        }
        #expect(store.chosenMoves(for: mon).isEmpty)
        store.setChosenMoves(["ember", "ember", "tackle"], for: mon)
        #expect(store.chosenMoves(for: mon) == ["ember", "tackle"])
        #expect(Array(await store.combatant(for: mon).moves.map(\.id).prefix(2)) == ["ember", "tackle"])
        #expect(await store.learnableMoves(for: mon).count == 4)
        store.setChosenMoves([], for: mon)
        #expect(store.extras.state.moveChoices.isEmpty)
        #expect(await store.battleMoves(for: mon).first?.id == "flare-blitz")
    }
}

struct RaidRuleTests {
    private let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func raid(stars: Int = 1) -> RaidState {
        RaidState(bossSpeciesID: 6, bossName: "Charizard", bossTypes: ["fire", "flying"], bossSpritePath: nil,
                  stars: stars, maxHP: RaidRules.maxHP(stars: stars), hp: RaidRules.maxHP(stars: stars),
                  startedAt: t0, endsAt: t0.addingTimeInterval(RaidRules.duration))
    }

    @Test func shieldStopsAtHalfAndOnlyCommitsBreakIt() {
        var r = raid(stars: 1) // 6000 HP
        let hit = RaidRules.apply(chars: 5_000, commits: 0, multiplier: 1, to: &r, now: t0)
        #expect(hit.shieldRaised)
        #expect(r.hp == 3_000)
        #expect(r.isShielded)

        let blocked = RaidRules.apply(chars: 2_000, commits: 0, multiplier: 1, to: &r, now: t0)
        #expect(blocked.blocked)
        #expect(r.hp == 3_000)

        let broken = RaidRules.apply(chars: 100, commits: 1, multiplier: 1, to: &r, now: t0)
        #expect(broken.shieldBroken)
        #expect(!r.isShielded)
        #expect(r.hp == 2_900)
    }

    @Test func enrageHalvesKeyboardAndBossCanFall() {
        var r = raid(stars: 1)
        r.shieldTriggered = true
        r.hp = 1_600 // just above 25%
        let e = RaidRules.apply(chars: 200, commits: 0, multiplier: 1, to: &r, now: t0)
        #expect(e.enragedNow)
        let before = r.hp
        _ = RaidRules.apply(chars: 100, commits: 0, multiplier: 1, to: &r, now: t0)
        #expect(before - r.hp == 50)
        let finish = RaidRules.apply(chars: 0, commits: 20, multiplier: 1, to: &r, now: t0.addingTimeInterval(3600))
        #expect(finish.defeated)
        #expect(r.status == .won)
        #expect(r.captureBalls >= 5) // finished very early
    }

    @Test func timeoutLoses() {
        var r = raid()
        _ = RaidRules.apply(chars: 10, commits: 0, multiplier: 1, to: &r, now: t0.addingTimeInterval(RaidRules.duration + 1))
        #expect(r.status == .lost)
    }

    @Test func advantageAndBossPicks() {
        #expect(RaidRules.teamAdvantage(teamTypes: [["water"], ["rock"]], bossTypes: ["fire", "flying"]) == 2)
        #expect(RaidRules.teamAdvantage(teamTypes: [], bossTypes: ["fire"]) == 1)
        let legend = RaidBossPicker.boss(stars: 5, day: t0)
        #expect(PokemonPool.legendaryIDs.contains(legend))
        #expect(RaidBossPicker.boss(stars: 2, day: t0) == RaidBossPicker.boss(stars: 2, day: t0.addingTimeInterval(600)))
        #expect(!PokemonPool.legendaryIDs.contains(RaidBossPicker.boss(stars: 1, day: t0)))
    }
}

struct GymRuleTests {
    @Test func catalogHasEveryRegionsEightGyms() {
        #expect(GymCatalog.all.count == 64)
        #expect(Set(GymCatalog.all.map(\.id)).count == 64)
        for region in GymRegion.allCases {
            #expect(GymCatalog.gyms(in: region).count == 8)
        }
        #expect(GymCatalog.gym(id: "kanto-brock")?.badgeName == "Boulder Badge")
        #expect(GymCatalog.gym(id: "hoenn-tate-and-liza")?.badge == "Mind")
        #expect(GymCatalog.gym(id: "kanto-lt-surge")?.type == "electric")
        #expect(GymCatalog.all.allSatisfy { !$0.roster.isEmpty && TypeChart.allTypes.contains($0.type) })
    }

    @Test func badgesAddCappedPerkBonuses() {
        #expect(GymCatalog.badgeBonus(.keyboard, badges: []) == 0)
        // Lt. Surge (electric) + Sabrina (psychic) = keyboard; Blaine (fire) = commit.
        let some: Set<String> = ["kanto-lt-surge", "kanto-sabrina", "kanto-blaine"]
        #expect(abs(GymCatalog.badgeBonus(.keyboard, badges: some) - 0.02) < 1e-9)
        #expect(abs(GymCatalog.badgeBonus(.commit, badges: some) - 0.01) < 1e-9)
        let all = Set(GymCatalog.all.map(\.id))
        #expect(GymCatalog.badgeBonus(.raid, badges: all) <= BadgePerk.raid.cap)
    }

    @Test func legacyTypeBadgesMigrateToOfficialGyms() {
        let migrated = GymCatalog.migrateLegacyBadges(["rock", "water", "johto-falkner"])
        #expect(migrated == ["kanto-brock", "kanto-misty", "johto-falkner"])
        #expect(GymCatalog.migrateLegacyBadges(["kanto-brock"]) == ["kanto-brock"])
    }

    @Test func lineupPrefersMatchupAndLevel() {
        struct M { let name: String; let types: [String]; let level: Int }
        let mons = [M(name: "grass", types: ["grass"], level: 30), M(name: "water", types: ["water"], level: 30),
                    M(name: "rock", types: ["rock"], level: 30), M(name: "weak", types: ["bug"], level: 5)]
        let picked = GymCatalog.lineup(from: mons, vsType: "fire", types: \.types, level: \.level).map(\.name)
        #expect(picked.count == 3)
        #expect(!picked.contains("weak"))
        #expect(picked.first == "water" || picked.first == "rock")
    }

    @Test func energyRefillsFromWorkAndCaps() {
        let r = BattleEnergy.refill(energy: 1, charMark: 0, commitMark: 0, lifetimeChars: 4_500, lifetimeCommits: 1)
        #expect(r.energy == 4)
        #expect(r.charMark == 4_000)
        #expect(r.commitMark == 1)
        let capped = BattleEnergy.refill(energy: 4, charMark: 0, commitMark: 0, lifetimeChars: 20_000, lifetimeCommits: 5)
        #expect(capped.energy == BattleEnergy.cap)
    }
}
