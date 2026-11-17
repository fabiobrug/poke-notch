//
//  GameStore+Nursery.swift
//  PokeNotch
//
//  Day Care + eggs orchestration (rules in BreedingRules.swift). Typing walks the
//  eggs: every character is a step.
//

import Combine
import Foundation
import os

extension GameStore {

    // MARK: - Day Care

    var nursery: NurseryState { extras.state.nursery }

    func dayCareMembers() -> [OwnedPokemon] {
        let ids = nursery.dayCare
        let owned = allOwned()
        return ids.compactMap { id in owned.first { $0.uuid == id } }
    }

    func isInDayCare(_ mon: OwnedPokemon) -> Bool { nursery.dayCare.contains(mon.uuid) }

    /// Why this Pokémon can't be left at the Day Care (nil if it can).
    func dayCareBlockReason(_ mon: OwnedPokemon) -> String? {
        if isInDayCare(mon) { return nil }
        if mon.isActive { return "Your partner stays with you" }
        if nursery.dayCare.count >= 2 { return "The Day Care holds two Pokémon" }
        return nil
    }

    /// Leaves a Pokémon at the Day Care (it leaves the team while it's there).
    func depositInDayCare(_ mon: OwnedPokemon) async {
        guard dayCareBlockReason(mon) == nil, !isInDayCare(mon) else { return }
        if mon.inTeam { setInTeam(mon, false) }
        extras.update {
            $0.nursery.dayCare.append(mon.uuid)
            if $0.nursery.charMark == nil { $0.nursery.charMark = xp.playerProgress().lifetimeCharacters }
        }
        objectWillChange.send()
        await refreshPairing()
    }

    /// A Pokémon picked as partner / added to the team leaves the Day Care first.
    func releaseFromDayCareIfNeeded(_ mon: OwnedPokemon) {
        guard isInDayCare(mon) else { return }
        extras.update {
            $0.nursery.dayCare.removeAll { $0 == mon.uuid }
            $0.nursery.eggProgress = 0
            $0.nursery.pairing = nil
        }
    }

    func withdrawFromDayCare(_ mon: OwnedPokemon) async {
        guard isInDayCare(mon) else { return }
        extras.update {
            $0.nursery.dayCare.removeAll { $0 == mon.uuid }
            $0.nursery.eggProgress = 0
        }
        objectWillChange.send()
        await refreshPairing()
    }

    /// Re-checks the pair's compatibility from PokéAPI egg groups.
    func refreshPairing() async {
        let members = dayCareMembers()
        guard members.count == 2 else {
            extras.update { $0.nursery.pairing = nil }
            objectWillChange.send()
            return
        }
        guard let a = await repository.breedInfo(speciesID: members[0].speciesID),
              let b = await repository.breedInfo(speciesID: members[1].speciesID) else { return }
        let result = BreedingRules.pairing(a, b)
        extras.update {
            $0.nursery.pairing = DayCarePairing(pair: members.map(\.uuid), compatible: result.compatible,
                                                eggSpeciesID: result.eggSpeciesID,
                                                charactersPerEgg: result.charactersPerEgg,
                                                message: result.message, eggCycles: result.eggCycles)
        }
        objectWillChange.send()
    }

    /// Whether the cached pairing still describes the current pair.
    var currentPairing: DayCarePairing? {
        guard let pairing = nursery.pairing, pairing.pair == nursery.dayCare else { return nil }
        return pairing
    }

    // MARK: - Typing walks the eggs

    /// Called on every keyboard flush with the characters typed.
    func nurseryTick(characters: Int) {
        guard characters > 0 else { return }
        let state = nursery
        guard !state.eggs.isEmpty || !state.dayCare.isEmpty else { return }

        var foundEgg: Egg?
        var newlyReady: [Egg] = []
        extras.update { s in
            newlyReady = BreedingRules.advance(&s.nursery.eggs, characters: characters)
            if let pairing = s.nursery.pairing, pairing.pair == s.nursery.dayCare, pairing.compatible,
               let species = pairing.eggSpeciesID, s.nursery.eggs.count < BreedingRules.maxEggs {
                s.nursery.eggProgress += characters
                if s.nursery.eggProgress >= pairing.charactersPerEgg {
                    s.nursery.eggProgress = 0
                    let egg = Egg(speciesID: species, stepsNeeded: BreedingRules.stepsToHatch(eggCycles: pairing.eggCycles),
                                  isShiny: rollEggShiny(), origin: "daycare")
                    s.nursery.eggs.append(egg)
                    foundEgg = egg
                }
            }
        }
        // Day Care residents train a little while you work.
        let xpEach = characters / BreedingRules.dayCareCharactersPerXP
        if xpEach > 0 {
            for mon in dayCareMembers() { xp.grant(xp: xpEach, to: mon) }
        }
        if foundEgg != nil {
            announce("The Day Care couple found an Egg! Keep typing to hatch it.", icon: "oval.portrait.fill")
        }
        if !newlyReady.isEmpty { checkHatch() }
        objectWillChange.send()
    }

    private func rollEggShiny() -> Bool {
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

    // MARK: - Mystery Eggs

    @discardableResult
    func giveMysteryEgg(reason: String) -> Bool {
        guard nursery.eggs.count < BreedingRules.maxEggs else { return false }
        let pool = PokemonPool(maxGeneration: xp.gameSettings().maxGeneration)
        let species = pool.allowed.randomElement() ?? 1
        let egg = Egg(speciesID: species, stepsNeeded: BreedingRules.stepsToHatch(eggCycles: BreedingRules.mysteryEggCycles),
                      isShiny: rollEggShiny(), origin: "mystery")
        extras.update { $0.nursery.eggs.append(egg) }
        // A Mystery Egg hatches into the BASE of whatever it rolled.
        Task { [weak self] in
            guard let self else { return }
            let root = await self.repository.chainRoot(speciesID: species)
            guard root != species else { return }
            self.extras.update { s in
                if let i = s.nursery.eggs.firstIndex(where: { $0.id == egg.id }) { s.nursery.eggs[i].speciesID = root }
            }
        }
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
