//
//  GameStore+Nursery.swift
//  PokeNotch
//
//  Eggs (rules in BreedingRules.swift). Eggs come from trainers you beat, 7-day
//  streaks and the Battle Tower; typing walks them — every character is a step.
//

import Combine
import Foundation
import os

extension GameStore {

    var nursery: NurseryState { extras.state.nursery }

    // MARK: - Typing walks the eggs

    /// Called on every keyboard flush with the characters typed.
    func nurseryTick(characters: Int) {
        guard characters > 0, !nursery.eggs.isEmpty else { return }
        var newlyReady: [Egg] = []
        extras.update { s in
            newlyReady = BreedingRules.advance(&s.nursery.eggs, characters: characters)
        }
        if !newlyReady.isEmpty { checkHatch() }
        objectWillChange.send()
    }

    func rollEggShiny() -> Bool {
        let settings = xp.gameSettings()
        guard settings.shinyEnabled, settings.shinyOdds > 0 else { return false }
        let odds = max(1, settings.shinyOdds / BreedingRules.eggShinyBoost)
        return Int.random(in: 1...odds) == 1
    }

    // MARK: - Hatching

    var hatchReady: Bool { pendingHatch != nil || nursery.eggs.contains(where: \.isReady) }

    /// Queues the next ready egg for the hatch screen.
    func checkHatch() {
        guard pendingHatch == nil, let ready = nursery.eggs.first(where: \.isReady) else { return }
        pendingHatch = ready
    }

    /// Hatches an egg into a level-1 Pokémon (the takeover screen calls this).
    func hatch(_ egg: Egg) async -> OwnedPokemon? {
        guard nursery.eggs.contains(where: { $0.id == egg.id }) else { return nil }
        guard let resolved = try? await repository.resolve(idOrName: String(egg.speciesID), shiny: egg.isShiny) else {
            return nil
        }
        let mon = insertOwned(from: resolved, active: false)
        extras.update {
            $0.nursery.eggs.removeAll { $0.id == egg.id }
            $0.nursery.hatchedTotal += 1
            $0.caughtSpecies.insert(mon.speciesID)
            $0.seenSpecies.insert(mon.speciesID)
            $0.bond.affection[mon.uuid] = BondRules.hatchedAffection
            $0.log { $0.hatches += 1 }
        }
        if let partner = activePokemon() { addAffection(BondRules.hatchPartnerGain, to: partner) }
        playCry(pokemonID: mon.pokemonID, volume: 0.4)
        checkDexRewards()
        refresh()
        objectWillChange.send()
        react(.heart, duration: PartnerReaction.longDuration)
        Log.pokemon.info("egg hatched: \(mon.name, privacy: .public) shiny=\(mon.isShiny)")
        return mon
    }

    /// The hatch screen was closed: show the next ready egg, if any.
    func finishHatch() {
        pendingHatch = nil
        checkHatch()
    }

    /// Couldn't hatch (offline): put it away until the next egg is ready or relaunch.
    func dismissHatch() {
        pendingHatch = nil
    }

    // MARK: - Getting eggs

    var canCarryAnotherEgg: Bool { nursery.eggs.count < BreedingRules.maxEggs }

    /// Adds an Egg that hatches into the BASE of `species`' line (a Raichu egg
    /// hatches a Pichu). Returns false when the party already carries the max.
    @discardableResult
    func giveEgg(species: Int, origin: String) -> Bool {
        guard canCarryAnotherEgg else { return false }
        let egg = Egg(speciesID: species, stepsNeeded: BreedingRules.stepsToHatch(eggCycles: BreedingRules.mysteryEggCycles),
                      isShiny: rollEggShiny(), origin: origin)
        extras.update { $0.nursery.eggs.append(egg) }
        Task { [weak self] in
            guard let self else { return }
            let root = await self.repository.chainRoot(speciesID: species)
            guard root != species else { return }
            self.extras.update { s in
                if let i = s.nursery.eggs.firstIndex(where: { $0.id == egg.id }) { s.nursery.eggs[i].speciesID = root }
            }
        }
        objectWillChange.send()
        return true
    }

    @discardableResult
    func giveMysteryEgg(reason: String) -> Bool {
        let pool = PokemonPool(maxGeneration: xp.gameSettings().maxGeneration)
        guard giveEgg(species: pool.allowed.randomElement() ?? 1, origin: "mystery") else { return false }
        announce("\(reason) You received a Mystery Egg!", icon: "gift.fill")
        return true
    }

    /// Every 7th day of a streak delivers a Mystery Egg (once that day).
    func streakEggCheck(now: Date = Date()) {
        let today = DayKey.string(for: now)
        guard nursery.mysteryEggDay != today,
              todayActivitySnapshot(now: now)?.characterCount ?? 0 > 0,
              BreedingRules.streakGivesEgg(streak: productivityStreak()) else { return }
        extras.update { $0.nursery.mysteryEggDay = today }
        giveMysteryEgg(reason: "\(productivityStreak())-day streak!")
    }

    // MARK: - Status

    func eggStatusLine() -> CompanionStatus? {
        if hatchReady { return CompanionStatus(icon: "oval.portrait.fill", title: "Oh? Your Egg is hatching! Open the notch to see.") }
        guard let egg = nursery.eggs.max(by: { $0.progress < $1.progress }), egg.progress >= 0.67 else { return nil }
        let left = max(0, egg.stepsNeeded - egg.steps)
        return CompanionStatus(icon: "oval.portrait.fill",
                               title: "Your Egg moves around inside sometimes. \(left.formatted()) more keystrokes and it should hatch!")
    }
}
