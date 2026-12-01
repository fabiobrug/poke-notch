//
//  GameStore+Tower.swift
//  PokeNotch
//
//  Battle Tower orchestration (rules in BattleTower.swift).
//

import Combine
import SwiftData
import Foundation
import os

extension GameStore {
    var tower: TowerState { extras.state.tower }
    var towerUnlocked: Bool { TowerRules.isUnlocked(champions: extras.state.champions) }

    /// Your three: the first three of your party, or the order you set.
    func towerLineup() -> [OwnedPokemon] { battleLineup(.tower) }

    /// Stable seed per day + run so the preview matches the fight.
    private func towerSeed(now: Date = Date()) -> UInt64 {
        let day = Int(Calendar.current.startOfDay(for: now).timeIntervalSinceReferenceDate / 86_400)
        return UInt64(max(0, day)) &* 131 &+ UInt64(max(0, tower.setsCleared))
    }

    func towerNextOpponent(now: Date = Date()) -> TowerOpponent {
        TowerRules.opponent(streak: tower.streak, seed: towerSeed(now: now))
    }

    func towerBlockReason() -> String? {
        if !towerUnlocked { return "Become Champion of any region to enter the Battle Tower" }
        if battle != nil { return "A battle is in progress" }
        if towerLineup().count < TowerRules.teamSize { return "You need 3 Pokémon in your party" }
        if battleEnergy < TowerRules.energyCost { return "No energy — keep working to recharge" }
        return nil
    }

    func startTowerBattle() async {
        guard towerBlockReason() == nil else { return }
        isBusy = true
        defer { isBusy = false }
        let level = TowerRules.flatLevel
        let opponent = towerNextOpponent()

        var players: [Combatant] = []
        for mon in towerLineup() {
            let base = await baseStats(pokemonID: mon.pokemonID)
            let moves = await moveset(pokemonID: mon.pokemonID, level: max(level, mon.level), types: mon.types,
                                      chosen: chosenMoves(for: mon))
            let mega = await battleMegaTransform(for: mon, level: level)
            players.append(Combatant(id: mon.uuid.uuidString, name: mon.displayName, types: mon.types, level: level,
                                     stats: BattleStats.compute(base: base, level: level, prestige: mon.prestige),
                                     spritePath: mon.spriteLocalPath, moves: moves, mega: mega))
        }
        var opponents: [Combatant] = []
        for (i, speciesID) in opponent.roster.enumerated() {
            let resolved = try? await repository.resolve(idOrName: String(speciesID), shiny: false)
            let pokemonID = resolved?.pokemonID ?? speciesID
            let types = resolved?.types ?? ["normal"]
            let name = resolved?.name ?? "#\(speciesID)"
            let base = await baseStats(pokemonID: pokemonID)
            let moves = await moveset(pokemonID: pokemonID, level: level, types: types)
            let mega = opponent.megaIndex == i
                ? await opponentMegaTransform(speciesID: speciesID, name: name, level: level, training: opponent.training)
                : nil
            opponents.append(Combatant(id: "tower-\(tower.streak)-\(i)", name: name, types: types, level: level,
                                       stats: BattleStats.compute(base: base, level: level, training: opponent.training),
                                       spritePath: resolved?.spriteLocalPath, moves: moves, mega: mega))
        }
        guard players.count == TowerRules.teamSize else { return }
        extras.update {
            $0.battleEnergy = max(0, $0.battleEnergy - TowerRules.energyCost)
            $0.seenSpecies.formUnion(opponent.roster)
        }

        let gym = Gym(region: .kanto, leader: opponent.name, type: "normal", badge: "", aceLevel: 0,
                      roster: opponent.roster, title: opponent.trainerClass, fixedLevel: level, isTower: true,
                      scenery: BattleScenery.towerArt)
        let intro = opponent.isTycoon
            ? ["The elevator doors open on the Tower's top floor…",
               "Palmer: So you're the one on a \(tower.streak)-win streak! I'm the Tower Tycoon. Show me your bond!"]
            : ["Battle \(tower.streak % TowerRules.battlesPerSet + 1) of \(TowerRules.battlesPerSet) — Lv. \(level) flat rules."]
        let session = BattleSession(gym: gym, player: players, opponent: opponents,
                                    seed: UInt64(Date().timeIntervalSince1970 * 1000),
                                    opponentVariety: opponent.variety, intro: intro)
        let fighters = players.map(\.id)
        session.onFinish = { [weak self] won in
            self?.finishTowerBattle(opponent: opponent, won: won, fighters: fighters)
                ?? GymBattleOutcome(pages: [], badgePage: nil)
        }
        battle = session
        session.start()
    }

    private func finishTowerBattle(opponent: TowerOpponent, won: Bool, fighters: [String]) -> GymBattleOutcome {
        guard won else {
            let lost = tower.streak
            extras.update { $0.tower.streak = 0 }
            objectWillChange.send()
            return GymBattleOutcome(pages: [
                "You're out of usable Pokémon!",
                lost > 0 ? "Your \(lost)-win streak has ended." : "Train a little and come back!",
                "\(opponent.trainerClass) \(opponent.name): That was a great battle. The Tower is always open!",
            ], badgePage: nil)
        }

        let streak = tower.streak + 1
        let candy = TowerRules.candy(afterWinStreak: streak)
        let xpEach = TowerRules.xpPerWin()
        let ids = Set(fighters)
        for mon in allOwned() where ids.contains(mon.uuid.uuidString) {
            xp.grant(xp: xpEach, to: mon)
            addAffection(BondRules.battleWinGain, to: mon)
        }
        extras.update {
            $0.tower.streak = streak
            $0.tower.best = max($0.tower.best, streak)
            $0.tower.totalWins += 1
            if streak % TowerRules.battlesPerSet == 0 { $0.tower.setsCleared += 1 }
            $0.candy += candy
            $0.log { $0.battlesWon += 1 }
        }

        var pages = [
            opponent.isTycoon ? "Palmer: Now THAT is a bond! You've cleared the Tower's top floor!" : "You won! Your streak is now \(streak).",
            "Your team gained \(xpEach) Exp. Points each!",
            "You received \(candy) Candy!",
        ]
        switch TowerRules.reward(afterWinStreak: streak) {
        case .megaStone:
            Task { [weak self] in
                guard let self else { return }
                if !(await self.grantRandomUsefulStone(reason: "Battle Tower \(streak)-win streak!")) {
                    self.extras.update { $0.candy += 10 }
                }
            }
            pages.append("For your \(streak)-win streak, you received a Mega Stone!")
        case .mysteryEgg:
            giveMysteryEgg(reason: "Battle Tower \(streak)-win streak!")
            pages.append("For your \(streak)-win streak, you received a Mystery Egg!")
        case .shinyEncounter:
            Task { [weak self] in await self?.spawnTowerShiny() }
            pages.append("A shining Pokémon was spotted near the Tower… Go catch it!")
        case nil:
            break
        }
        objectWillChange.send()
        Task { await checkEvolution() }
        return GymBattleOutcome(pages: pages, badgePage: nil)
    }

    /// The 49-streak prize: a guaranteed shiny wild encounter.
    private func spawnTowerShiny() async {
        let pool = PokemonPool(maxGeneration: xp.gameSettings().maxGeneration)
        guard let species = pool.allowed.randomElement(),
              let resolved = try? await repository.resolve(idOrName: String(species), shiny: true) else { return }
        context.insert(PendingEncounter(
            pokemonID: resolved.pokemonID, speciesID: resolved.speciesID, name: resolved.name, isShiny: true,
            spriteLocalPath: resolved.spriteLocalPath, evolutionChainID: resolved.evolutionChainID,
            types: resolved.types, milestoneXP: -1, captureRate: resolved.captureRate))
        save()
        refreshEncounter()
    }
}
