//
//  GameStore+Mega.swift
//  PokeNotch
//
//  Orchestration for Mega Evolution (rules in MegaRules.swift): the Mega Ring,
//  stones, the Mega Gauge, Mega Surges on the partner, Mega Raids, and Mega
//  Evolution inside battles.
//

import Combine
import Foundation
import os

extension GameStore {

    // MARK: - Setup / tick

    func setUpMega() {
        checkMegaRing()
        expireMegaIfNeeded()
        if let partner = activePokemon() {
            Task { _ = await loadMegaForms(for: partner) }
        }
    }

    func megaTick(now: Date = Date()) {
        expireMegaIfNeeded(now: now)
    }

    // MARK: - Ring

    var hasMegaRing: Bool { extras.state.mega.hasRing }

    /// Grants the Mega Ring the moment the 8th badge is earned.
    func checkMegaRing() {
        guard !hasMegaRing, MegaRules.ringUnlocked(badgeCount: extras.state.badges.count) else { return }
        extras.update { $0.mega.hasRing = true }
        announce("You received the Mega Ring! Its Key Stone reacts to the bond between you and your Pokémon.",
                 icon: "circle.hexagongrid.fill")
        Log.pokemon.info("mega ring unlocked")
    }

    // MARK: - Forms (PokéAPI)

    /// Cached Mega forms of a species (nil = not looked up yet).
    func cachedMegaForms(speciesID: Int) -> [MegaForm]? { extras.state.mega.forms[speciesID] }

    /// Its Mega forms. Regional forms have none (a Galarian Slowbro can't become
    /// Mega Slowbro), even though Megas are looked up by species.
    func megaForms(of mon: OwnedPokemon) -> [MegaForm] {
        guard !RegionalForms.isAlternateForm(pokemonID: mon.pokemonID) else { return [] }
        return cachedMegaForms(speciesID: mon.speciesID) ?? []
    }

    /// Looks up (once) which Mega forms a species has.
    @discardableResult
    func loadMegaForms(speciesID: Int, name: String) async -> [MegaForm] {
        if let cached = cachedMegaForms(speciesID: speciesID) { return cached }
        guard let forms = await repository.megaForms(speciesID: speciesID, displayName: name) else { return [] }
        extras.update { $0.mega.forms[speciesID] = forms }
        objectWillChange.send()
        return forms
    }

    @discardableResult
    func loadMegaForms(for mon: OwnedPokemon) async -> [MegaForm] {
        guard !RegionalForms.isAlternateForm(pokemonID: mon.pokemonID) else { return [] }
        return await loadMegaForms(speciesID: mon.speciesID, name: mon.name)
    }

    // MARK: - Stones

    func hasStone(_ form: MegaForm) -> Bool { extras.state.mega.stones.contains(form.formName) }

    /// The forms this Pokémon holds a stone for.
    func stonesHeld(by mon: OwnedPokemon) -> [MegaForm] { megaForms(of: mon).filter(hasStone) }

    /// The Mega form it would become (its chosen stone, else the first it owns,
    /// else the first form — for showing which stone it still needs).
    func megaForm(for mon: OwnedPokemon) -> MegaForm? {
        let held = stonesHeld(by: mon)
        if let chosen = extras.state.mega.held[mon.uuid], let form = held.first(where: { $0.formName == chosen }) {
            return form
        }
        return held.first ?? megaForms(of: mon).first
    }

    /// Switches between X and Y (or other) stones.
    func cycleHeldStone(_ mon: OwnedPokemon) {
        let held = stonesHeld(by: mon)
        guard held.count > 1 else { return }
        let current = megaForm(for: mon)
        let index = held.firstIndex { $0.formName == current?.formName } ?? -1
        let next = held[(index + 1) % held.count]
        extras.update { $0.mega.held[mon.uuid] = next.formName }
        objectWillChange.send()
    }

    func grantMegaStone(_ form: MegaForm, reason: String) {
        guard !hasStone(form) else { return }
        extras.update { $0.mega.stones.insert(form.formName) }
        announce("\(reason) You got the \(form.stoneName)!", icon: "suit.diamond.fill")
        objectWillChange.send()
        Log.pokemon.info("mega stone: \(form.stoneName, privacy: .public)")
    }

    /// A random stone for a Pokémon you own that can Mega Evolve but has none yet.
    func grantRandomUsefulStone(reason: String) async -> Bool {
        var candidates: [MegaForm] = []
        for mon in allOwned() where !PokemonPool.legendaryIDs.contains(mon.speciesID) {
            let forms = megaForms(of: mon)
            candidates += forms.filter { !hasStone($0) && $0.stoneSlug != nil }
        }
        guard let pick = candidates.randomElement() else { return false }
        grantMegaStone(pick, reason: reason)
        return true
    }

    /// A partner at max friendship finds its own stone — the bond made it shine.
    func bondStoneCheck(_ mon: OwnedPokemon) {
        guard hasMegaRing, affection(of: mon) >= BondRules.maxAffection,
              stonesHeld(by: mon).isEmpty, let form = megaForms(of: mon).first(where: { $0.stoneSlug != nil }) else { return }
        grantMegaStone(form, reason: "\(mon.displayName) found something shining while you worked together…")
    }

    // MARK: - Gauge

    var megaGauge: Double { extras.state.mega.gauge }

    /// Focused work charges the Mega Gauge (not during a surge).
    func fillMegaGauge(characters: Int = 0, commits: Int = 0, pullRequests: Int = 0, now: Date = Date()) {
        guard hasMegaRing, activeMega(now: now) == nil else { return }
        let before = megaGauge
        let after = MegaRules.fill(gauge: before, characters: characters, commits: commits, pullRequests: pullRequests)
        guard after != before else { return }
        extras.update { $0.mega.gauge = after }
        if before < 1, after >= 1, let partner = activePokemon(), megaBlock(for: partner) == nil {
            announce("\(partner.displayName) is reacting to your Mega Ring! Open the Partner screen to Mega Evolve.",
                     icon: "circle.hexagongrid.fill")
        }
    }

    // MARK: - Surge

    func activeMega(now: Date = Date()) -> ActiveMega? {
        guard let active = extras.state.mega.active, active.endsAt > now else { return nil }
        return active
    }

    /// The partner's Mega form while its surge is active.
    func activeMegaForm(now: Date = Date()) -> MegaForm? {
        guard let active = activeMega(now: now), let partner = activePokemon(),
              active.pokemonUUID == partner.uuid else { return nil }
        return megaForms(of: partner).first { $0.formName == active.formName }
    }

    func megaLevel(of mon: OwnedPokemon) -> Int { MegaRules.megaLevel(surges: extras.state.mega.surges[mon.uuid] ?? 0) }

    func megaBlock(for mon: OwnedPokemon, now: Date = Date()) -> MegaRules.Block? {
        let form = megaForm(for: mon)
        return MegaRules.block(hasRing: hasMegaRing, form: form, hasStone: form.map(hasStone) ?? false,
                               affection: affection(of: mon), gauge: megaGauge, active: activeMega(now: now) != nil)
    }

    /// The partner can Mega Evolve right now.
    var megaReady: Bool {
        guard let partner = activePokemon() else { return false }
        return megaBlock(for: partner) == nil
    }

    /// MEGA EVOLVE: starts a Mega Surge on the partner.
    @discardableResult
    func activateMega(now: Date = Date()) -> Bool {
        guard let partner = activePokemon(), megaBlock(for: partner, now: now) == nil,
              let form = megaForm(for: partner) else { return false }
        let level = megaLevel(of: partner)
        extras.update {
            $0.mega.gauge = 0
            $0.mega.active = ActiveMega(pokemonUUID: partner.uuid, formName: form.formName, startedAt: now,
                                        endsAt: now.addingTimeInterval(MegaRules.surgeDuration(level: level)))
            $0.log(now: now) { $0.megaEvolutions += 1 }
        }
        megaFlashTick &+= 1
        hopTick &+= 1
        playCry(pokemonID: form.pokemonID, volume: 0.45)
        objectWillChange.send()
        Log.pokemon.info("mega surge: \(form.displayName, privacy: .public)")
        return true
    }

    /// Ends a finished surge: it counts toward the Pokémon's Mega Level.
    func expireMegaIfNeeded(now: Date = Date()) {
        guard let active = extras.state.mega.active, active.endsAt <= now else { return }
        let surges = (extras.state.mega.surges[active.pokemonUUID] ?? 0) + 1
        extras.update {
            $0.mega.active = nil
            $0.mega.surges[active.pokemonUUID] = surges
        }
        if let mon = allOwned().first(where: { $0.uuid == active.pokemonUUID }) {
            if MegaRules.megaLevel(surges: surges) > MegaRules.megaLevel(surges: surges - 1) {
                announce("\(mon.displayName)'s Mega Level rose to \(MegaRules.levelName(MegaRules.megaLevel(surges: surges)))! Its surges last longer now.",
                         icon: "chevron.up.2")
            } else {
                announce("\(mon.displayName) returned to normal. Keep working to recharge the Mega Gauge.",
                         icon: "circle.hexagongrid")
            }
        }
        objectWillChange.send()
    }

    /// Extra account XP during a surge (+25 / 30 / 35% by Mega Level).
    func megaXPBonus(now: Date = Date()) -> Double {
        guard let active = activeMega(now: now) else { return 0 }
        return MegaRules.xpBonus(level: MegaRules.megaLevel(surges: extras.state.mega.surges[active.pokemonUUID] ?? 0))
    }

    func megaRaidBoost(now: Date = Date()) -> Double { activeMega(now: now) == nil ? 1 : MegaRules.raidDamageBoost }

    /// The sprite shown in the collapsed notch (the Mega form during a surge).
    /// The sprite the closed notch shows: your partner (in its Mega form while it
    /// lasts), or a party member visiting for a while (see NotchVisitor).
    func collapsedPartnerSpritePath(now: Date = Date()) -> String? {
        guard let partner = activePokemon() else { return nil }
        if let visitor = notchVisitor(now: now), visitor.uuid != partner.uuid {
            return visitor.spriteLocalPath
        }
        if let form = activeMegaForm(now: now) {
            return (partner.isShiny ? form.shinySpritePath : nil) ?? form.spritePath ?? partner.spriteLocalPath
        }
        return partner.spriteLocalPath
    }

    func megaSpritePath(_ form: MegaForm, shiny: Bool) -> String? {
        (shiny ? form.shinySpritePath : nil) ?? form.spritePath
    }

    // MARK: - Battles

    /// Its Mega form for a battle (ring + held stone + strong bond), at `level`.
    func battleMegaTransform(for mon: OwnedPokemon, level: Int, training: Double = 0) async -> MegaTransform? {
        let forms = await loadMegaForms(for: mon)
        guard !forms.isEmpty, let form = megaForm(for: mon),
              MegaRules.canMegaInBattle(hasRing: hasMegaRing, hasStone: hasStone(form), affection: affection(of: mon))
        else { return nil }
        return MegaTransform(name: form.displayName, types: form.types,
                             stats: BattleStats.compute(base: form.stats, level: level, prestige: mon.prestige, training: training),
                             spritePath: megaSpritePath(form, shiny: mon.isShiny))
    }

    /// An opponent's Mega form (Diantha's Gardevoir, the Tower Tycoon…).
    func opponentMegaTransform(speciesID: Int, name: String, level: Int, training: Double) async -> MegaTransform? {
        guard let form = await loadMegaForms(speciesID: speciesID, name: name).first else { return nil }
        return MegaTransform(name: form.displayName, types: form.types,
                             stats: BattleStats.compute(base: form.stats, level: level, training: training),
                             spritePath: form.spritePath)
    }

    // MARK: - Mega Raids

    /// Chance a raid started with the Mega Ring is a Mega Raid (if the boss has one).
    static let megaRaidChance = 0.35

    func megaRaidForm(bossSpeciesID: Int, name: String) async -> MegaForm? {
        guard hasMegaRing, Double.random(in: 0..<1) < Self.megaRaidChance else { return nil }
        return await loadMegaForms(speciesID: bossSpeciesID, name: name).randomElement()
    }

    // MARK: - Status

    func megaStatusLine(now: Date = Date()) -> CompanionStatus? {
        if let news = newsLine(now: now) { return news }
        guard let form = activeMegaForm(now: now), let active = activeMega(now: now) else { return nil }
        let minutes = max(1, Int((active.endsAt.timeIntervalSince(now) / 60).rounded(.up)))
        let bonus = Int((megaXPBonus(now: now) * 100).rounded())
        return CompanionStatus(icon: "circle.hexagongrid.fill",
                               title: "\(form.displayName) is surging with power! +\(bonus)% Exp. Points and stronger raid hits for \(minutes) more min.")
    }
}
