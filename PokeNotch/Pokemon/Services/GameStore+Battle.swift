//
//  GameStore+Battle.swift
//  PokeNotch
//
//  Orchestration for Raids and Gyms (which replace Expeditions): battle energy
//  earned by working, base-stat loading, raid damage from typing/commits, the
//  raid-boss catch, and gym battles with badge rewards. Rules: BattleCore.swift,
//  RaidAndGymRules.swift.
//

import Combine
import Foundation
import SwiftData
import os

extension GameStore {
    /// Extra catch chance for a defeated raid boss.
    static let raidCatchBonus = 0.15
    /// milestoneXP tag for a raid-boss encounter.
    static let raidEncounterTag = -2

    // MARK: - Setup

    func setUpBattles() {
        retireExpeditions()
        if extras.state.energyCharMark == nil || extras.state.energyCommitMark == nil {
            let progress = xp.playerProgress()
            extras.update {
                $0.energyCharMark = progress.lifetimeCharacters
                $0.energyCommitMark = progress.lifetimeCommits
            }
        }
        migrateLegacyBadges()
        refillBattleEnergy()
        checkRaidTimeout()
    }

    /// The first gym catalog keyed badges by type; convert them to official gym ids.
    private func migrateLegacyBadges() {
        let state = extras.state
        let migrated = GymCatalog.migrateLegacyBadges(state.badges)
        let legacyWins = state.gymWins.filter { TypeChart.allTypes.contains($0.key) }
        guard migrated != state.badges || !legacyWins.isEmpty else { return }
        extras.update {
            $0.badges = migrated
            for (type, wins) in legacyWins {
                $0.gymWins[type] = nil
                if let gym = GymCatalog.all.first(where: { $0.type == type && migrated.contains($0.id) }) {
                    $0.gymWins[gym.id, default: 0] += wins
                }
            }
        }
    }

    /// Expeditions were replaced by Raids/Gyms: resolve anything still in flight so
    /// no Pokémon stays stuck "away".
    private func retireExpeditions() {
        guard activeExpedition() != nil else { return }
        if expeditionReadyToClaim {
            Task { await claimExpedition() }
        } else {
            cancelExpedition()
        }
        for mon in allOwned() where mon.expeditionID != nil { mon.expeditionID = nil }
        save()
    }

    // MARK: - Energy

    var battleEnergy: Int { extras.state.battleEnergy }

    func refillBattleEnergy() {
        let s = extras.state
        guard let charMark = s.energyCharMark, let commitMark = s.energyCommitMark else { return }
        let progress = xp.playerProgress()
        let result = BattleEnergy.refill(energy: s.battleEnergy, charMark: charMark, commitMark: commitMark,
                                         lifetimeChars: progress.lifetimeCharacters,
                                         lifetimeCommits: progress.lifetimeCommits)
        guard result.energy != s.battleEnergy || result.charMark != charMark || result.commitMark != commitMark else { return }
        extras.update {
            $0.battleEnergy = result.energy
            $0.energyCharMark = result.charMark
            $0.energyCommitMark = result.commitMark
        }
        objectWillChange.send()
    }

    /// Characters still needed for the next energy point (nil when full).
    func charactersToNextEnergy() -> Int? {
        guard battleEnergy < BattleEnergy.cap, let mark = extras.state.energyCharMark else { return nil }
        return max(0, mark + BattleEnergy.charactersPerEnergy - xp.playerProgress().lifetimeCharacters)
    }

    // MARK: - Stats

    func baseStats(pokemonID: Int) async -> BaseStats {
        if let cached = extras.state.baseStats[pokemonID] { return cached }
        guard let fetched = await repository.baseStats(pokemonID: pokemonID) else { return .fallback }
        extras.update { $0.baseStats[pokemonID] = fetched }
        return fetched
    }

    /// Level-up learnset (cached; fetched once from PokéAPI). Empty offline.
    func learnset(pokemonID: Int) async -> [LearnEntry] {
        if let cached = extras.state.learnsetCache[pokemonID] { return cached }
        guard let fetched = await repository.learnset(pokemonID: pokemonID) else { return [] }
        extras.update { $0.learnsetCache[pokemonID] = fetched }
        return fetched
    }

    /// Gym Leaders' moves it can learn in the games (cached; looked up once). Empty offline.
    func teachableLeaderMoves(pokemonID: Int) async -> [String] {
        if let cached = extras.state.leaderMoveCache[pokemonID] { return cached }
        guard let fetched = await repository.teachableLeaderMoves(pokemonID: pokemonID) else { return [] }
        extras.update { $0.leaderMoveCache[pokemonID] = fetched }
        return fetched
    }

    /// The Pokémon's real moveset at `level`: its four strongest learned moves, or
    /// the ones you picked (`chosen`). A Gym Leader's move works when it's picked and
    /// the Pokémon can learn it; `badges` says whose moves you've earned (nil = don't
    /// check, for a friend's team).
    func moveset(pokemonID: Int, level: Int, types: [String], chosen: [String] = [],
                 badges: Set<String>? = nil, form: ItemForm? = nil) async -> [BattleMove] {
        let learnset = await learnset(pokemonID: pokemonID)
        let learned = Set(MoveCatalog.learnable(learnset: learnset, level: level).map(\.id))
        // Only looked up when a leader's move was picked: most Pokémon never need it.
        var lessons = chosen.filter { LeaderMoves.all.contains($0) && !learned.contains($0) }
        if let badges { lessons = lessons.filter { LeaderMoves.isEarned($0, badges: badges) } }
        if !lessons.isEmpty {
            let can = await teachableLeaderMoves(pokemonID: pokemonID)
            lessons = lessons.filter(can.contains)
        }
        return MoveCatalog.moveset(learnset: learnset, level: level, types: types, chosen: chosen,
                                   taught: lessons.compactMap(MoveCatalog.move),
                                   adapt: { FormMoves.adapt($0, pokemonID: pokemonID, types: types, form: form) })
    }

    // MARK: - Picking moves

    /// Moves you picked for `mon` (empty = the game picks).
    func chosenMoves(for mon: OwnedPokemon) -> [String] { extras.state.moveChoices[mon.uuid.uuidString] ?? [] }

    /// Saves your picks (up to four, in order). An empty list goes back to automatic.
    func setChosenMoves(_ ids: [String], for mon: OwnedPokemon) {
        var unique: [String] = []
        for id in ids where !unique.contains(id) && unique.count < 4 { unique.append(id) }
        extras.update { $0.moveChoices[mon.uuid.uuidString] = unique.isEmpty ? nil : unique }
        objectWillChange.send()
    }

    /// Everything `mon` can use right now (learned by its level), strongest first.
    func learnableMoves(for mon: OwnedPokemon) async -> [BattleMove] {
        let form = currentForm(of: mon), pokemonID = mon.pokemonID, types = mon.types
        return MoveCatalog.learnable(learnset: await learnset(pokemonID: pokemonID), level: mon.level)
            .map { FormMoves.adapt($0, pokemonID: pokemonID, types: types, form: form) }
    }

    /// Gym Leaders' moves you can teach `mon`: your badges', if it can learn them.
    func leaderLessons(for mon: OwnedPokemon) async -> [BattleMove] {
        guard !LeaderMoves.earned(badges: badges).isEmpty else { return [] }
        let learned = await learnableMoves(for: mon)
        // Not loaded yet (offline): nothing can be picked until it is.
        guard extras.state.learnsetCache[mon.pokemonID] != nil else { return [] }
        return LeaderMoves.lessons(badges: badges, teachable: await teachableLeaderMoves(pokemonID: mon.pokemonID),
                                   learned: learned)
    }

    /// The four moves `mon` battles with (`level`: battles at a set level).
    func battleMoves(for mon: OwnedPokemon, level: Int? = nil) async -> [BattleMove] {
        await moveset(pokemonID: mon.pokemonID, level: level ?? mon.level, types: mon.types,
                      chosen: chosenMoves(for: mon), badges: badges, form: currentForm(of: mon))
    }

    func combatant(for mon: OwnedPokemon) async -> Combatant {
        let base = await baseStats(pokemonID: mon.pokemonID)
        let moves = await battleMoves(for: mon)
        let mega = await battleMegaTransform(for: mon, level: mon.level)
        return Combatant(id: mon.uuid.uuidString, name: mon.displayName, types: mon.types, level: mon.level,
                         stats: BattleStats.compute(base: base, level: mon.level, prestige: mon.prestige),
                         spritePath: mon.spriteLocalPath, moves: moves, mega: mega)
    }

    /// Team members at home (not away) — the squad that fights and raids.
    func homeTeam() -> [OwnedPokemon] { teamMembers().filter { $0.expeditionID == nil } }

    // MARK: - Raids

    var raid: RaidState? { extras.state.raid }

    func raidPreviewBossID(stars: Int, now: Date = Date()) -> Int {
        RaidBossPicker.boss(stars: stars, day: now, maxGeneration: xp.gameSettings().maxGeneration)
    }

    /// Resolves a preview boss (sprite + types) for the picker. Nil offline.
    func raidPreview(stars: Int, boss: Int? = nil) async -> ResolvedPokemon? {
        try? await repository.resolve(idOrName: String(boss ?? raidPreviewBossID(stars: stars)), shiny: false)
    }

    /// Damage multiplier: team type advantage × average level × raid badges.
    func raidMultiplier() -> Double {
        guard let raid else { return 1 }
        let team = homeTeam()
        let advantage = RaidRules.teamAdvantage(teamTypes: team.map(\.types), bossTypes: raid.bossTypes)
        let avgLevel = team.isEmpty ? 0 : team.reduce(0) { $0 + $1.level } / team.count
        return advantage * RaidRules.levelFactor(averageLevel: avgLevel)
            * (1 + GymCatalog.badgeBonus(.raid, badges: extras.state.badges))
            * megaRaidBoost()
    }

    func raidTypeAdvantage() -> Double {
        guard let raid else { return 1 }
        return RaidRules.teamAdvantage(teamTypes: homeTeam().map(\.types), bossTypes: raid.bossTypes)
    }

    /// Why a raid of `stars` is still closed ("Needs 3 badges"), or nil when it's open.
    /// Special raids are 5★ and need the same Champion title.
    func raidLockReason(stars: Int) -> String? {
        RaidLevels.lockReason(stars: stars, progress: wildProgress())
    }

    /// `boss`: a special raid's (nil = today's boss for these stars).
    func startRaid(stars: Int, boss: Int? = nil) async {
        guard raid == nil || raid?.status != .active, raidLockReason(stars: stars) == nil else { return }
        isBusy = true
        defer { isBusy = false }
        let speciesID = boss ?? raidPreviewBossID(stars: stars)
        let resolved = try? await repository.resolve(idOrName: String(speciesID), shiny: false)
        let now = Date()
        // Ice synergy freezes the boss clock a little (longer raid window).
        let duration = RaidRules.duration * (1 + min(0.9, currentTeamBonus().expeditionSpeedup))
        let bossName = resolved?.name ?? "#\(speciesID)"
        // With the Mega Ring, some bosses appear in their Mega form (and drop the stone).
        let mega = await megaRaidForm(bossSpeciesID: resolved?.speciesID ?? speciesID, name: bossName)
        let hp = Int(Double(RaidRules.maxHP(stars: stars)) * (mega == nil ? 1 : 1.5))
        extras.update {
            var state = RaidState(bossSpeciesID: resolved?.speciesID ?? speciesID,
                                  bossName: mega?.displayName ?? bossName,
                                  bossTypes: mega?.types ?? resolved?.types ?? ["normal"],
                                  bossSpritePath: mega?.spritePath ?? resolved?.spriteLocalPath,
                                  stars: stars, maxHP: hp, hp: hp,
                                  startedAt: now, endsAt: now.addingTimeInterval(duration))
            state.megaForm = mega?.formName
            state.bossLevel = RaidLevels.bossLevel(stars: stars)
            $0.raid = state
            $0.seenSpecies.insert(resolved?.speciesID ?? speciesID)
        }
        if let mega { announce("It's a Mega Raid! Defeat \(mega.displayName) to earn the \(mega.stoneName).", icon: "circle.hexagongrid.fill") }
        raidHit = nil
        objectWillChange.send()
        Log.pokemon.info("raid started: \(speciesID) \(stars)★")
    }

    /// Typing and commits wear the boss down (called on every keyboard flush / commit).
    func applyRaidDamage(chars: Int, commits: Int, now: Date = Date()) {
        guard var state = extras.state.raid, state.status == .active else { return }
        let hit = RaidRules.apply(chars: chars, commits: commits, multiplier: raidMultiplier(), to: &state, now: now)
        extras.update { $0.raid = state }
        if hit.damage > 0 || hit.blocked || hit.shieldBroken || hit.shieldRaised || hit.defeated {
            raidHit = hit
            raidHitTick &+= 1
        }
        if hit.defeated {
            Log.pokemon.info("raid boss defeated")
            react(.joy, duration: PartnerReaction.longDuration, now: now)
        }
        objectWillChange.send()
    }

    func checkRaidTimeout(now: Date = Date()) {
        guard var state = extras.state.raid, state.status == .active, now >= state.endsAt else { return }
        state.status = .lost
        extras.update { $0.raid = state }
        objectWillChange.send()
    }

    /// Won: pays the squad, then the boss appears to be caught with Premier Balls.
    func claimRaid() async {
        guard let state = raid, state.status == .won else { return }
        isBusy = true
        defer { isBusy = false }
        for member in homeTeam() { xp.grant(xp: RaidRules.rewardTeamXP(stars: state.stars), to: member) }
        let resolved = try? await repository.resolve(idOrName: String(state.bossSpeciesID), shiny: false)
        let boss = PendingEncounter(
            pokemonID: resolved?.pokemonID ?? state.bossSpeciesID,
            speciesID: resolved?.speciesID ?? state.bossSpeciesID,
            name: resolved?.name ?? state.bossName,
            isShiny: false,
            spriteLocalPath: resolved?.spriteLocalPath ?? state.bossSpritePath,
            evolutionChainID: resolved?.evolutionChainID,
            types: resolved?.types ?? state.bossTypes,
            milestoneXP: Self.raidEncounterTag,
            captureRate: resolved?.captureRate ?? CaptureService.defaultCaptureRate
        )
        context.insert(boss)
        setEncounterLevel(boss, state.catchLevel)
        save()
        if let formName = state.megaForm,
           let form = cachedMegaForms(speciesID: state.bossSpeciesID)?.first(where: { $0.formName == formName }) {
            grantMegaStone(form, reason: "The Mega Raid boss dropped something!")
        }
        extras.update {
            $0.candy += RaidRules.rewardCandy(stars: state.stars)
            $0.raidsWon += 1
            $0.bag.raidsWon.insert(state.bossSpeciesID)
            $0.log { $0.battlesWon += 1 }
            $0.raid = nil
            $0.raidCatchSpeciesID = resolved?.speciesID ?? state.bossSpeciesID
            $0.raidCatchBalls = state.captureBalls
        }
        raidHit = nil
        // Put the boss at the front of the queue.
        currentEncounter = pendingEncounters().first { $0.milestoneXP == Self.raidEncounterTag } ?? pendingEncounters().first
        objectWillChange.send()
    }

    /// Clears a lost raid (or abandons an active one).
    func dismissRaid() {
        extras.update { $0.raid = nil }
        raidHit = nil
        objectWillChange.send()
    }

    func isRaidCatch(_ encounter: PendingEncounter?) -> Bool {
        guard let encounter, encounter.milestoneXP == Self.raidEncounterTag else { return false }
        return extras.state.raidCatchSpeciesID == encounter.speciesID
    }

    // MARK: - Gyms

    var badges: Set<String> { extras.state.badges }
    func gymWins(_ gym: Gym) -> Int { extras.state.gymWins[gym.id] ?? 0 }

    /// Your three for this gym: best matchup by default, or the order you set.
    func gymLineup(for gym: Gym) -> [OwnedPokemon] { battleLineup(.gym(gym.id)) }

    func gymBlockReason(_ gym: Gym) -> String? {
        if battle != nil { return "A battle is in progress" }
        if homeTeam().isEmpty { return "Add Pokémon to your team" }
        if battleEnergy <= 0 { return "No energy — keep working to recharge" }
        return nil
    }

    func startGymBattle(_ gym: Gym) async {
        guard gymBlockReason(gym) == nil else { return }
        isBusy = true
        defer { isBusy = false }
        var players: [Combatant] = []
        for mon in gymLineup(for: gym) { players.append(await combatant(for: mon)) }
        var opponents: [Combatant] = []
        for (i, speciesID) in gym.roster.enumerated() {
            let resolved = try? await repository.resolve(idOrName: String(speciesID), shiny: false)
            let pokemonID = resolved?.pokemonID ?? speciesID
            let types = resolved?.types ?? [gym.type]
            let base = await baseStats(pokemonID: pokemonID)
            let moves = await moveset(pokemonID: pokemonID, level: gym.level, types: types)
            opponents.append(Combatant(id: "gym-\(gym.id)-\(i)", name: resolved?.name ?? "#\(speciesID)",
                                       types: types, level: gym.level,
                                       stats: BattleStats.compute(base: base, level: gym.level),
                                       spritePath: resolved?.spriteLocalPath, moves: moves))
        }
        guard !players.isEmpty else { return }
        extras.update { $0.battleEnergy = max(0, $0.battleEnergy - 1) }
        let session = BattleSession(gym: gym, player: players, opponent: opponents,
                                    seed: UInt64(Date().timeIntervalSince1970 * 1000))
        session.onFinish = { [weak self] won in
            self?.finishGymBattle(gym, won: won, fighters: players.map(\.id)) ?? GymBattleOutcome(pages: [], badgePage: nil)
        }
        battle = session
        session.start()
    }

    /// Applies rewards; returns lines for the results screen.
    private func finishGymBattle(_ gym: Gym, won: Bool, fighters: [String]) -> GymBattleOutcome {
        let firstWin = won && !badges.contains(gym.id)
        let xpEach = won ? (firstWin ? gym.winXP : gym.rematchXP) : gym.lossXP
        let candy = won ? (firstWin ? gym.firstWinCandy : gym.rematchCandy) : 0
        let plates = BagProgress(extras.state).plateTypes
        let ids = Set(fighters)
        for mon in allOwned() where ids.contains(mon.uuid.uuidString) {
            xp.grant(xp: xpEach, to: mon)
            if won { addAffection(BondRules.battleWinGain, to: mon) }
        }
        extras.update {
            $0.candy += candy
            if won {
                $0.badges.insert(gym.id)
                $0.gymWins[gym.id, default: 0] += 1
                $0.log { $0.battlesWon += 1 }
            }
            $0.seenSpecies.formUnion(gym.roster)
        }
        objectWillChange.send()
        Task { await checkEvolution() }
        if won { checkMegaRing() }
        var outcome = Self.outcomeDialog(gym: gym, won: won, firstWin: firstWin, xpEach: xpEach, candy: candy)
        // The region's eighth badge: the Professor has an Egg for you (Gyms tab).
        if firstWin, starterEggWaiting(gym.region) {
            outcome.pages.append("That's all eight \(gym.region.name) badges! \(StarterEggs.professor(gym.region)) has an Egg for you.")
            outcome.pages.append("Pick it up in Gyms: it's next to the \(gym.region.name) badges.")
        }
        if won { outcome.pages += keyItemPages(platesBefore: plates) }
        // Korrina, guardian of Mega Evolution (Shalour City), entrusts you with Lucarionite.
        if firstWin, gym.id == "kalos-korrina" {
            outcome.pages.append("Korrina: You and your Pokémon share a real bond. Take this — Lucarionite!")
            Task { [weak self] in
                guard let self else { return }
                if let form = await self.loadMegaForms(speciesID: 448, name: "Lucario").first(where: { $0.formName == "lucario-mega" }) {
                    self.grantMegaStone(form, reason: "Korrina gave you a Mega Stone!")
                }
            }
        }
        return outcome
    }

    /// Post-battle dialog in the games' voice.
    static func outcomeDialog(gym: Gym, won: Bool, firstWin: Bool, xpEach: Int, candy: Int) -> GymBattleOutcome {
        let leader = gym.leader
        guard won else {
            return GymBattleOutcome(pages: [
                "You're out of usable Pokémon!",
                "\(leader): Train your team a little more, then come back for a rematch!",
                "Your team gained \(xpEach) Exp. Points each.",
            ], badgePage: nil)
        }
        if firstWin {
            let lesson = LeaderMoves.move(of: gym).map { move in [
                "\(leader): Take this too. I'll show you the move \(move.displayName)!",
                "Teach \(move.displayName) any time in Party, under Moves, to any Pokémon that can learn it.",
            ] } ?? []
            return GymBattleOutcome(pages: [
                "\(leader): Wow… your team really is strong. You've earned this!",
                "\(leader) gave you the \(gym.badgeName)!",
                "The \(gym.badgeName) boosts your \(gym.perk.label) by \(Int(gym.perk.amount * 100))%!",
            ] + lesson + [
                "Your team gained \(xpEach) Exp. Points each!",
                "You received \(candy) Candy!",
            ], badgePage: 1)
        }
        return GymBattleOutcome(pages: [
            "\(leader): What a rematch! Come back anytime.",
            "Your team gained \(xpEach) Exp. Points each!",
            "You received \(candy) Candy!",
        ], badgePage: nil)
    }

    func closeBattle() {
        // Back from the battle: the partner shows how it went.
        if case .finished(let won) = battle?.phase {
            react(won ? .joy : .sad, duration: PartnerReaction.longDuration)
        }
        battle?.cancel()
        battle = nil
    }
}
