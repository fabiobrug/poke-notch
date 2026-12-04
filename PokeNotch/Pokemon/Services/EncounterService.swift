//
//  EncounterService.swift
//  PokeNotch
//
//  Turns productivity milestones into wild encounters. Each newly-crossed milestone
//  spawns one Pokémon at a level that follows your team (see WildLevels: the level
//  first, then a species that can be met there, sometimes in a regional form — see
//  RegionalForms — with a shiny roll) and persists it as a PendingEncounter so it
//  survives restarts and is never lost or duplicated.
//

import Foundation
import SwiftData
import os

@MainActor
final class EncounterService {
    private let repository: PokemonRepository

    /// Receives the flavour line of each spawned encounter ("Found near your Rust code").
    var noteSink: ((UUID, String) -> Void)?
    /// Receives the level of each spawned encounter.
    var levelSink: ((UUID, Int) -> Void)?

    init(repository: PokemonRepository) {
        self.repository = repository
    }

    /// One encounter for every N commits and every M characters, independently.
    /// Typing was far stingier than commits at 5000; 1700 is ~3x as frequent.
    static let commitInterval = 5
    static let characterInterval = 1700
    /// Every this much total XP, a legendary Pokémon appears (a rare "benchmark").
    static let legendaryBenchmarkXP = 10_000

    /// Generates encounters for every per-source milestone newly crossed. Idempotent
    /// across restarts (dedupe via the persisted per-source counts).
    func processMilestones(progress: PlayerProgress, settings: GameSettings, wild: WildProgress = .start,
                           teamBonus: TeamBonus = .none, context: ModelContext,
                           flavor: EncounterContext = .neutral, commitFlavor: EncounterContext? = nil) async {
        let pool = PokemonPool(maxGeneration: settings.maxGeneration)
        // Ghost/Dark shiny luck lowers the 1-in-N denominator (better odds).
        let baseOdds = settings.shinyEnabled ? settings.shinyOdds : 0
        let shinyOdds = baseOdds > 0
            ? max(1, Int((Double(baseOdds) * (1 - min(0.9, teamBonus.shinyLuckBonus))).rounded()))
            : 0

        // Each milestone encounter has an `encounterRateBonus` chance to spawn a
        // bonus extra encounter (team "encounter rate" buff).
        func spawnMilestone(_ milestone: Int, flavor ctx: EncounterContext) async {
            await spawn(milestoneXP: milestone, kind: .common, wild: wild, pool: pool, shinyOdds: shinyOdds,
                        context: context, flavor: ctx)
            if teamBonus.encounterRateBonus > 0,
               Double.random(in: 0..<1) < min(0.9, teamBonus.encounterRateBonus) {
                await spawn(milestoneXP: milestone, kind: .common, wild: wild, pool: pool, shinyOdds: shinyOdds,
                            context: context, flavor: ctx)
            }
        }

        // Claim every newly-crossed milestone synchronously BEFORE any `await`: the
        // spawns suspend on network resolves, and a concurrent call (e.g. a burst of
        // commit awards) would otherwise read the stale markers and spawn the same
        // milestones again — the cause of the duplicate-encounter flood.
        let commitMilestones = EncounterMilestone(interval: Self.commitInterval)
            .newMilestones(last: progress.lastEncounterCommitCount, total: progress.lifetimeCommits)
        let characterMilestones = EncounterMilestone(interval: Self.characterInterval)
            .newMilestones(last: progress.lastEncounterCharacterCount, total: progress.lifetimeCharacters)
        // Legendary benchmarks wait for the legendaries to wake (eight badges): they
        // stay unclaimed until then, and the ones that waited come as one.
        let legendaryMilestones = wild.legendariesUnlocked
            ? EncounterMilestone(interval: Self.legendaryBenchmarkXP)
                .newMilestones(last: progress.lastLegendaryBenchmarkXP, total: progress.totalXP)
            : []
        if let last = commitMilestones.last { progress.lastEncounterCommitCount = last }
        if let last = characterMilestones.last { progress.lastEncounterCharacterCount = last }
        if let last = legendaryMilestones.last { progress.lastLegendaryBenchmarkXP = last }
        let claimed = commitMilestones.count + characterMilestones.count + min(1, legendaryMilestones.count)
        guard claimed > 0 else { return }
        progress.encountersUnlocked += claimed
        try? context.save()

        for milestone in commitMilestones {
            await spawnMilestone(milestone, flavor: commitFlavor ?? flavor)
        }
        for milestone in characterMilestones {
            await spawnMilestone(milestone, flavor: flavor)
        }
        // Legendary benchmarks: a rare legendary at big total-XP milestones (one at a time).
        if let milestone = legendaryMilestones.last {
            await spawn(milestoneXP: milestone, kind: .legendary, wild: wild, pool: pool, shinyOdds: shinyOdds,
                        context: context)
        }

        try? context.save()
    }

    /// Spawns a single reward encounter (level milestones, the daily quests). Higher
    /// tiers roll a better legendary chance (once legendaries are awake) and
    /// improved shiny odds.
    func spawnReward(tier: ExpeditionTier, settings: GameSettings, wild: WildProgress = .start,
                     context: ModelContext) async {
        let pool = PokemonPool(maxGeneration: settings.maxGeneration)
        let baseOdds = settings.shinyEnabled ? settings.shinyOdds : 0
        let boostedOdds = baseOdds > 0 ? max(1, baseOdds / tier.shinyBoost) : 0
        let legendary = wild.legendariesUnlocked && Double.random(in: 0..<1) < tier.legendaryChance
        await spawn(milestoneXP: -1, kind: legendary ? .legendary : .reward, wild: wild, pool: pool,
                    shinyOdds: boostedOdds, context: context)
        try? context.save()
    }

    /// A guaranteed shiny at reward level (the Battle Tower's 49-win prize).
    func spawnShinyReward(settings: GameSettings, wild: WildProgress, context: ModelContext) async {
        await spawn(milestoneXP: -1, kind: .reward, wild: wild, pool: PokemonPool(maxGeneration: settings.maxGeneration),
                    shinyOdds: 1, context: context, surpriseLegendary: false)
        try? context.save()
    }

    /// An ordinary wild encounter right now (debug).
    func spawnNow(settings: GameSettings, wild: WildProgress, context: ModelContext) async {
        let odds = settings.shinyEnabled ? settings.shinyOdds : 0
        await spawn(milestoneXP: -1, kind: .common, wild: wild, pool: PokemonPool(maxGeneration: settings.maxGeneration),
                    shinyOdds: odds, context: context)
        try? context.save()
    }

    /// `surpriseLegendary`: an ordinary draw may be the 3% legendary (once they're awake).
    private func spawn(milestoneXP: Int, kind requested: WildEncounterKind, wild: WildProgress, pool: PokemonPool,
                       shinyOdds: Int, context: ModelContext, flavor ctx: EncounterContext = .neutral,
                       surpriseLegendary: Bool = true) async {
        var kind = requested
        if kind != .legendary, surpriseLegendary, wild.legendariesUnlocked, !pool.legendary.isEmpty,
           Double.random(in: 0..<1) < pool.legendaryChance {
            kind = .legendary
        }
        let level = WildLevels.level(in: WildLevels.band(kind, progress: wild), roll: Double.random(in: 0..<1))
        var speciesID = pool.pick(level: level, roll: Double.random(in: 0..<1))
        var odds = shinyOdds
        var note: String?
        // Which regional forms this draw may turn into (see RegionalFilter).
        var formFilter: RegionalFilter = .any
        // What an ordinary draw may evolve into (nil = keep it as drawn).
        var evolvesWithin: ((Int) -> Bool)? = { [pool] in $0 <= pool.lastSpeciesID }
        if kind == .legendary, let legendary = pool.pickLegendary(level: level, indexRoll: Double.random(in: 0..<1)) {
            speciesID = legendary
            evolvesWithin = nil
        } else {
            let fitted = ctx.fitted(level: level, lastSpeciesID: pool.lastSpeciesID)
            switch EncounterBias.flavor(fitted, roll: Double.random(in: 0..<1), pickRoll: Double.random(in: 0..<1)) {
            case let .species(id, label, boost) where id <= pool.lastSpeciesID:
                speciesID = id
                note = label
                if odds > 0 { odds = max(1, odds / max(1, boost)) }
                // Featured species are hand-picked for their event: keep them as listed.
                formFilter = .keepDefault
                evolvesWithin = nil
            case let .type(type, label):
                if let list = await repository.typeSpecies(type),
                   let id = EncounterBias.pickSpecies(from: list, pool: pool, level: level, roll: Double.random(in: 0..<1)) {
                    speciesID = id
                    note = label
                    formFilter = .type(type)
                    // Evolving keeps it on theme.
                    let ofType = Set(list)
                    evolvesWithin = { [pool] in $0 <= pool.lastSpeciesID && ofType.contains($0) }
                }
            default:
                break
            }
        }
        // A first form far past its evolution level may show up evolved.
        if let evolvesWithin {
            speciesID = WildLevels.evolveUp(speciesID, level: level, allowed: evolvesWithin,
                                            rolls: { Double.random(in: 0..<1) })
        }
        let isShiny = odds > 0 && Int.random(in: 1...odds) == 1
        // A regional form, else a look the games give by nature (Low Key Toxtricity).
        var form = await regionalForm(speciesID: speciesID, filter: formFilter)
        if form == nil, formFilter != .keepDefault {
            form = HiddenForms.wildForm(speciesID: speciesID, roll: Double.random(in: 0..<1))
        }

        if let resolved = try? await repository.resolve(idOrName: form ?? String(speciesID), shiny: isShiny) {
            let encounter = PendingEncounter(
                pokemonID: resolved.pokemonID,
                speciesID: resolved.speciesID,
                name: resolved.name,
                isShiny: resolved.isShiny,
                spriteLocalPath: resolved.spriteLocalPath,
                evolutionChainID: resolved.evolutionChainID,
                types: resolved.types,
                milestoneXP: milestoneXP,
                captureRate: resolved.captureRate
            )
            context.insert(encounter)
            if let note { noteSink?(encounter.uuid, note) }
            levelSink?(encounter.uuid, level)
            Log.pokemon.info("wild encounter: \(resolved.name, privacy: .public) Lv\(level) shiny=\(isShiny) @\(milestoneXP)XP")
        } else {
            // Offline: keep the milestone as a lightweight pending encounter so it
            // isn't lost; sprite/name resolve when it's added to the Box.
            let placeholder = PendingEncounter(
                pokemonID: speciesID,
                speciesID: speciesID,
                name: "#\(speciesID)",
                isShiny: isShiny,
                milestoneXP: milestoneXP
            )
            context.insert(placeholder)
            levelSink?(placeholder.uuid, level)
            Log.pokemon.info("wild encounter (offline placeholder) #\(speciesID) Lv\(level) @\(milestoneXP)XP")
        }
    }

    // MARK: - Regional forms

    nonisolated enum RegionalFilter: Equatable, Sendable {
        /// Any of the species' regional forms may appear.
        case any
        /// Keep the default form (featured event species).
        case keepDefault
        /// Only forms still of this type, so a themed draw stays on theme: a
        /// night-time "ghost" Yamask may be Galarian (Ground/Ghost); a "dark"
        /// Sneasel never turns Hisuian (Fighting/Poison).
        case type(String)
    }

    /// Rolls whether a drawn species appears in one of its regional forms
    /// (`RegionalForms.spawnChance`). Returns the form's slug, or nil for the
    /// default form (also when offline or the species has none).
    func regionalForm(speciesID: Int, filter: RegionalFilter = .any) async -> String? {
        guard filter != .keepDefault,
              var varieties = await repository.regionalVarieties(speciesID: speciesID),
              !varieties.isEmpty else { return nil }
        if case let .type(type) = filter {
            guard let names = await repository.typePokemonNames(type) else { return nil }
            varieties = varieties.filter(names.contains)
        }
        return RegionalForms.spawnForm(varieties: varieties, roll: Double.random(in: 0..<1),
                                       pickRoll: Double.random(in: 0..<1))
    }
}
