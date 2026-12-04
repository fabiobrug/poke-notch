//
//  GameStore+League.swift
//  PokeNotch
//
//  Pokémon League runs: unlocked with a region's eight badges, a run costs energy
//  to start and then goes member by member — Elite Four, then the Champion — with
//  your team's HP carried over between battles (no healing). Beat the Champion to
//  enter the Hall of Fame. Rules/data: LeagueCatalog.swift.
//

import Combine
import Foundation
import SwiftData
import os

extension GameStore {

    var leagueRun: LeagueRun? { extras.state.leagueRun }
    var hallOfFame: [HallOfFameEntry] { extras.state.hallOfFame }

    func isChampion(_ region: GymRegion) -> Bool { extras.state.champions.contains(region.rawValue) }
    func leagueUnlocked(_ region: GymRegion) -> Bool { LeagueRules.isUnlocked(region, badges: badges) }

    /// The run for this region, if it's the one in progress.
    func leagueRun(for region: GymRegion) -> LeagueRun? {
        guard let run = extras.state.leagueRun, run.region == region.rawValue else { return nil }
        return run
    }

    /// The League's party: everyone at home on the team (up to six), in team order
    /// or the battle order you set for this League.
    func leagueParty(_ region: GymRegion) -> [OwnedPokemon] { battleLineup(.league(region.rawValue)) }

    /// HP fraction a party member carries in the current run (1 = full).
    func carriedHP(_ mon: OwnedPokemon, region: GymRegion) -> Double {
        leagueRun(for: region)?.carriedHP[mon.uuid.uuidString] ?? 1
    }

    func leagueBlockReason(_ region: GymRegion) -> String? {
        if battle != nil { return "A battle is in progress" }
        if !leagueUnlocked(region) {
            let have = GymCatalog.gyms(in: region).filter { badges.contains($0.id) }.count
            return "Earn all 8 \(region.name) badges (\(have)/8)"
        }
        if leagueParty(region).isEmpty { return "Add Pokémon to your team" }
        if leagueRun(for: region) == nil, battleEnergy < LeagueRules.entryCost {
            return "Needs \(LeagueRules.entryCost) energy to enter"
        }
        return nil
    }

    /// Enters (or continues) the region's League and starts the next battle.
    func startLeagueBattle(_ region: GymRegion) async {
        guard leagueBlockReason(region) == nil, let league = LeagueCatalog.league(for: region) else { return }
        isBusy = true
        defer { isBusy = false }

        if leagueRun(for: region) == nil {
            extras.update {
                $0.battleEnergy = max(0, $0.battleEnergy - LeagueRules.entryCost)
                $0.leagueRun = LeagueRun(region: region.rawValue, stage: 0)
            }
        }
        guard let run = leagueRun(for: region) else { return }

        var party: [Combatant] = []
        for mon in leagueParty(region) { party.append(await combatant(for: mon)) }
        let players = LeagueRules.applyCarriedHP(party, carried: run.carriedHP)
        guard !players.isEmpty else {
            extras.update { $0.leagueRun = nil }
            objectWillChange.send()
            return
        }

        let opponentGym = league.opponent(at: run.stage)
        let isChampion = run.stage == league.finalStage
        var opponents: [Combatant] = []
        for (i, speciesID) in opponentGym.roster.enumerated() {
            let resolved = try? await repository.resolve(idOrName: String(speciesID), shiny: false)
            let pokemonID = resolved?.pokemonID ?? speciesID
            let types = resolved?.types ?? [opponentGym.type]
            let base = await baseStats(pokemonID: pokemonID)
            let moves = await moveset(pokemonID: pokemonID, level: opponentGym.level, types: types)
            let training = LeagueRules.training(isChampion: isChampion)
            // Diantha's Gardevoir Mega Evolves, as in Pokémon X & Y.
            let mega = (region == .kalos && isChampion && speciesID == 282)
                ? await opponentMegaTransform(speciesID: 282, name: resolved?.name ?? "Gardevoir",
                                              level: opponentGym.level, training: training)
                : nil
            opponents.append(Combatant(id: "\(league.id)-\(run.stage)-\(i)", name: resolved?.name ?? "#\(speciesID)",
                                       types: types, level: opponentGym.level,
                                       stats: BattleStats.compute(base: base, level: opponentGym.level, training: training),
                                       spritePath: resolved?.spriteLocalPath, moves: moves, mega: mega))
        }

        let session = BattleSession(gym: opponentGym, player: players, opponent: opponents,
                                    seed: UInt64(Date().timeIntervalSince1970 * 1000),
                                    opponentVariety: LeagueRules.variety(isChampion: isChampion),
                                    intro: LeagueRules.entranceLines(member: league.members[run.stage],
                                                                     title: opponentGym.title, region: region))
        let fighters = players.map(\.id)
        session.onFinish = { [weak self, weak session] won in
            guard let self else { return GymBattleOutcome(pages: [], badgePage: nil) }
            let finalHP = Dictionary((session?.team(.player) ?? []).map { ($0.id, $0.hpFraction) },
                                     uniquingKeysWith: { first, _ in first })
            return self.finishLeagueBattle(league, stage: run.stage, won: won, fighters: fighters, finalHP: finalHP)
        }
        battle = session
        session.start()
    }

    /// Gives up the run in progress.
    func retreatLeague() {
        extras.update { $0.leagueRun = nil }
        objectWillChange.send()
    }

    private func finishLeagueBattle(_ league: League, stage: Int, won: Bool, fighters: [String],
                                    finalHP: [String: Double]) -> GymBattleOutcome {
        let member = league.members[stage]
        let level = league.level(at: stage)
        let isFinal = stage == league.finalStage
        let xpEach = won && isFinal ? LeagueRules.championXP(level: level) : LeagueRules.memberXP(level: level) / (won ? 1 : 2)
        let ids = Set(fighters)
        for mon in allOwned() where ids.contains(mon.uuid.uuidString) { xp.grant(xp: xpEach, to: mon) }
        Task { await checkEvolution() }

        guard won else {
            extras.update { $0.leagueRun = nil }
            objectWillChange.send()
            return GymBattleOutcome(pages: [
                "You're out of usable Pokémon!",
                "\(member.name): You fought well, but the League isn't won that easily.",
                "Your League challenge is over. Your team gained \(xpEach) Exp. Points each.",
            ], badgePage: nil)
        }

        if !isFinal {
            let next = league.opponent(at: stage + 1)
            extras.update {
                $0.leagueRun?.stage = stage + 1
                $0.leagueRun?.carriedHP.merge(finalHP) { _, new in new }
            }
            objectWillChange.send()
            return GymBattleOutcome(pages: [
                "\(member.name): Impressive… Go on ahead. The next challenge awaits.",
                "Your team gained \(xpEach) Exp. Points each!",
                "Next up: \(next.title) \(next.leader). Your Pokémon won't be healed!",
            ], badgePage: nil)
        }

        // Champion defeated: Hall of Fame.
        let firstTitle = !isChampion(league.region)
        let partyMons = leagueParty(league.region)
        let party = partyMons.map { "\($0.displayName) Lv \($0.level)" }
        let candy = firstTitle ? LeagueRules.championCandy : LeagueRules.defenseCandy
        extras.update {
            $0.leagueRun = nil
            $0.champions.insert(league.region.rawValue)
            $0.candy += candy
            $0.hallOfFame.append(HallOfFameEntry(region: league.region.rawValue, date: Date(), team: party,
                                                 memberIDs: partyMons.map(\.uuid.uuidString)))
        }
        let prize = LeagueRules.prizeLegendary(league.region)
        if firstTitle {
            let region = league.region
            Task { await spawnChampionPrize(speciesID: prize, level: WildLevels.championPrizeLevel(region)) }
        }
        objectWillChange.send()
        Log.pokemon.info("league champion: \(league.region.rawValue, privacy: .public) first=\(firstTitle)")
        var pages = [
            "\(member.name): …You did it. You're stronger than I ever was.",
            firstTitle ? "Congratulations! You are the new \(league.region.name) Champion!"
                       : "You defended your title! You're still the \(league.region.name) Champion!",
            "Your team was entered into the Hall of Fame!",
            "Every Pokémon on your team received the Champion Ribbon!",
            "Your team gained \(xpEach) Exp. Points each, and you received \(candy) Candy!",
        ]
        if firstTitle {
            pages.append("Something is stirring… A legendary Pokémon has appeared before the new Champion!")
            pages.append("You received a Master Ball!")
        }
        pages += keyItemPages()
        return GymBattleOutcome(pages: pages, badgePage: 1, trophy: true)
    }

    /// milestoneXP tag for the Champion's legendary (caught with a Master Ball).
    static let championPrizeTag = -3

    /// The region's legendary appears at the Champion's level, to be caught with a Master Ball.
    private func spawnChampionPrize(speciesID: Int, level: Int) async {
        let resolved = try? await repository.resolve(idOrName: String(speciesID), shiny: false)
        addPrizeEncounter(speciesID: speciesID, resolved: resolved, level: level)
    }

    /// A legendary that waits for you, caught with a Master Ball. `level`: nil = a
    /// wild legendary's (WildLevels.band(.legendary)).
    func addPrizeEncounter(speciesID: Int, resolved: ResolvedPokemon?, level: Int? = nil) {
        let prize = PendingEncounter(
            pokemonID: resolved?.pokemonID ?? speciesID,
            speciesID: resolved?.speciesID ?? speciesID,
            name: resolved?.name ?? "#\(speciesID)",
            isShiny: false,
            spriteLocalPath: resolved?.spriteLocalPath,
            evolutionChainID: resolved?.evolutionChainID,
            types: resolved?.types ?? [],
            milestoneXP: Self.championPrizeTag,
            captureRate: resolved?.captureRate ?? CaptureService.defaultCaptureRate
        )
        context.insert(prize)
        setEncounterLevel(prize, level ?? WildLevels.level(in: WildLevels.band(.legendary, progress: wildProgress()),
                                                           roll: Double.random(in: 0..<1)))
        save()
        currentEncounter = pendingEncounters().first { $0.milestoneXP == Self.championPrizeTag } ?? pendingEncounters().first
        objectWillChange.send()
    }

    func isChampionPrize(_ encounter: PendingEncounter?) -> Bool {
        encounter?.milestoneXP == Self.championPrizeTag
    }

    /// The Champion Ribbon: Pokémon that were on a Hall of Fame team.
    func hasChampionRibbon(_ mon: OwnedPokemon) -> Bool {
        let id = mon.uuid.uuidString
        return extras.state.hallOfFame.contains { $0.memberIDs?.contains(id) == true }
    }

    /// Regions where this Pokémon entered the Hall of Fame.
    func championRegions(of mon: OwnedPokemon) -> [String] {
        let id = mon.uuid.uuidString
        return extras.state.hallOfFame.filter { $0.memberIDs?.contains(id) == true }
            .map { GymRegion(rawValue: $0.region)?.name ?? $0.region }
    }
}
