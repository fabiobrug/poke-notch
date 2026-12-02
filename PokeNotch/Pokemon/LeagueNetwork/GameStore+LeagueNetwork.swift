//
//  GameStore+LeagueNetwork.swift
//  PokeNotch
//
//  The Pokémon League Network: after beating a region's League you found a gym
//  there and climb Gym Leader → Elite Four → Champion. One career at a time: you
//  can move to another region whose League you beat, starting over as its Gym
//  Leader. Challengers arrive over time (your gym defends itself against most;
//  the big ones you fight by hand), PDL moves you up or puts your seat on the
//  line, and light news keeps every region feeling alive. All of it is computed
//  on demand from timestamps — the minute tick only compares dates.
//  Rules: LeagueNetworkRules.swift.
//

import Combine
import Foundation
import os

/// A compact League notification for the closed notch.
struct LeagueToast: Identifiable, Equatable {
    enum Tone: Equatable { case good, bad, alert, info }
    let id = UUID()
    let region: GymRegion
    let text: String
    let sprite: String?
    let tone: Tone
}

extension GameStore {

    // MARK: - State

    var network: LeagueNetworkState { extras.state.leagueNetwork }

    /// A region joins the Network once you've beaten its League.
    func networkUnlocked(_ region: GymRegion) -> Bool { isChampion(region) }
    var unlockedNetworkRegions: [GymRegion] { GymRegion.allCases.filter(networkUnlocked) }

    func regionLeague(_ region: GymRegion) -> RegionLeagueState { network.region(region) }

    func updateRegion(_ region: GymRegion, _ body: (inout RegionLeagueState) -> Void) {
        extras.update { s in
            var r = s.leagueNetwork.regions[region.rawValue] ?? RegionLeagueState()
            body(&r)
            s.leagueNetwork.regions[region.rawValue] = r
        }
        objectWillChange.send()
    }

    /// The region your League career runs in (nil until you found your gym).
    var leagueCareer: GymRegion? {
        if let id = network.activeRegion, let region = GymRegion(rawValue: id), regionLeague(region).isFounded {
            return region
        }
        // Saves from before "one career at a time": the most advanced founded region.
        return GymRegion.allCases.filter { regionLeague($0).isFounded }
            .max { a, b in
                let (ra, rb) = (regionLeague(a), regionLeague(b))
                return ra.rank != rb.rank ? ra.rank < rb.rank : ra.pdl < rb.pdl
            }
    }

    /// The region that receives challengers: your career (your party defends it).
    var activeLeagueRegions: [GymRegion] {
        guard let career = leagueCareer, !teamMembers().isEmpty else { return [] }
        return [career]
    }

    /// Older saves could hold a gym in several regions: keep the most advanced one.
    private func normalizeLeagueCareer(now: Date) {
        guard let career = leagueCareer else { return }
        if network.activeRegion != career.rawValue {
            extras.update { $0.leagueNetwork.activeRegion = career.rawValue }
        }
        for region in GymRegion.allCases where region != career && regionLeague(region).isFounded {
            let name = regionLeague(region).gym?.name ?? "your gym"
            updateRegion(region) { $0 = $0.retired() }
            addLegacy(region, "Closed \(name) to focus on \(career.name).", now: now)
        }
    }

    // MARK: - Your gym

    /// Trims what you typed and fills the blanks with defaults.
    private func sanitizedGym(_ draft: PlayerGym) -> PlayerGym {
        func clean(_ text: String, _ limit: Int) -> String {
            String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(limit))
        }
        var gym = draft
        gym.name = clean(draft.name, 28)
        if gym.name.isEmpty { gym.name = GymPresets.gymName(trainer: trainerName, type: draft.type) }
        gym.badgeName = clean(draft.badgeName, 24)
        if gym.badgeName.isEmpty { gym.badgeName = GymPresets.badgeName(for: draft.type) }
        gym.title = clean(draft.title, GymPresets.maxTitle)
        gym.introLine = clean(draft.introLine, GymPresets.maxLine)
        gym.winLine = clean(draft.winLine, GymPresets.maxLine)
        gym.loseLine = clean(draft.loseLine, GymPresets.maxLine)
        gym.badgeTint = BadgeTint(rawValue: draft.badgeTint) == nil ? 0 : draft.badgeTint
        gym.look = GymLook(rawValue: draft.look) == nil ? 0 : draft.look
        gym.eliteLook = EliteRoomLook(rawValue: draft.eliteLook) == nil ? 0 : draft.eliteLook
        gym.championLook = ChampionRoomLook(rawValue: draft.championLook) == nil ? 0 : draft.championLook
        return gym
    }

    func foundGym(region: GymRegion, name: String, type: String, badgeName: String, badgeArt: Int, look: Int,
                  now: Date = Date()) {
        foundGym(region: region, draft: PlayerGym(name: name, type: type, badgeName: badgeName, badgeArt: badgeArt,
                                                  look: look, foundedAt: now, replacedLeaderID: ""), now: now)
    }

    /// Starts your League career in `region` (only when you have none yet). Nothing is
    /// built yet, except what the gyms you left are worth and the part you packed.
    func foundGym(region: GymRegion, draft: PlayerGym, packed: GymPart? = nil, now: Date = Date()) {
        guard leagueCareer == nil, networkUnlocked(region), !regionLeague(region).isFounded,
              TypeChart.allTypes.contains(draft.type) else { return }
        let replaced = LeagueHierarchy.replacedLeader(region: region, type: draft.type)
        var gym = sanitizedGym(draft)
        gym.foundedAt = now
        gym.replacedLeaderID = replaced?.id ?? ""
        let build = GymBuilding.opening(heritage: heritageStars, packed: packed, now: now)
        updateRegion(region) { r in
            r.gym = gym
            r.rank = .gymLeader
            r.rankSince = now
            r.pdl = LeagueBalance.startPDL
            r.bestPDL = max(r.bestPDL, LeagueBalance.startPDL)
            r.build = build
        }
        extras.update { s in
            s.leagueNetwork.activeRegion = region.rawValue
            s.leagueNetwork.gymsFounded += 1
            if s.leagueNetwork.lastArrivalAt == nil {
                // First challenger shortly after you open.
                s.leagueNetwork.lastArrivalAt = now.addingTimeInterval(LeagueBalance.firstArrivalDelay - LeagueBalance.arrivalInterval)
            }
        }
        let handover = replaced.map {
            $0.type == gym.type ? "\($0.name) handed you the \($0.type.capitalized) gym." : "\($0.name) stepped aside and handed you their gym."
        } ?? ""
        addNews(region, "\(handover) Welcome to the \(region.name) League, Gym Leader \(trainerName)!", personal: true, now: now)
        addLegacy(region, "Founded \(gym.name) in \(region.name).", now: now)
        Log.pokemon.info("league network: founded gym in \(region.rawValue, privacy: .public)")
    }

    /// Saves your edits (the type is fixed while you hold the gym).
    func updateGym(region: GymRegion, draft: PlayerGym) {
        let clean = sanitizedGym(draft)
        updateRegion(region) { r in
            guard var gym = r.gym else { return }
            gym.name = clean.name
            gym.badgeName = clean.badgeName
            gym.badgeArt = clean.badgeArt
            gym.badgeTint = clean.badgeTint
            gym.look = clean.look
            gym.eliteLook = clean.eliteLook
            gym.championLook = clean.championLook
            gym.title = clean.title
            gym.introLine = clean.introLine
            gym.winLine = clean.winLine
            gym.loseLine = clean.loseLine
            r.gym = gym
        }
    }

    /// What leaving your current region costs, for the confirmation (nil = can't move there).
    func leagueMoveWarning(to region: GymRegion) -> String? {
        guard let from = leagueCareer, from != region, networkUnlocked(region) else { return nil }
        let r = regionLeague(from)
        let seat: String
        switch r.rank {
        case .gymLeader:
            let leader = r.gym.flatMap { LeagueHierarchy.npc($0.replacedLeaderID, in: from) }
            seat = leader.map { "\($0.name) takes back the \(from.name) gym." } ?? "Your \(from.name) gym closes."
        case .eliteFour, .champion:
            let holder = r.displacedNPC.flatMap { LeagueHierarchy.npc($0, in: from) }
            let what = r.rank == .champion ? "the \(from.name) title" : "your \(from.name) Elite Four seat"
            seat = "You give up \(what)" + (holder.map { " and \($0.name) returns." } ?? ".")
        }
        return "\(seat) You start over in \(region.name): Gym Leader, \(LeagueBalance.startPDL) PDL and an empty gym. Your team, record, rivals and lines come with you."
    }

    /// Leaves your current region and founds your gym in `region` (Gym Leader, 500 PDL),
    /// taking one part of the old gym with you.
    func moveLeagueCareer(to region: GymRegion, draft: PlayerGym, packed: GymPart? = nil, now: Date = Date()) {
        guard let from = leagueCareer, from != region, networkUnlocked(region),
              TypeChart.allTypes.contains(draft.type) else { return }
        let old = regionLeague(from)
        let reign = old.rankSince.map { Int(now.timeIntervalSince($0) / 86_400) } ?? 0

        let leaving: String
        switch old.rank {
        case .gymLeader:
            let leader = old.gym.flatMap { LeagueHierarchy.npc($0.replacedLeaderID, in: from) }
            leaving = "Left \(from.name). " + (leader.map { "\($0.name) took back the gym." } ?? "\(old.gym?.name ?? "The gym") closed.")
        case .eliteFour:
            let holder = old.displacedNPC.flatMap { LeagueHierarchy.npc($0, in: from) }
            leaving = "Left the \(from.name) Elite Four." + (holder.map { " \($0.name) returned to the seat." } ?? "")
        case .champion:
            let holder = old.displacedNPC.flatMap { LeagueHierarchy.npc($0, in: from) }
            leaving = "Gave up the \(from.name) title after \(reign) day\(reign == 1 ? "" : "s")."
                + (holder.map { " \($0.name) is Champion again." } ?? "")
            extras.update { s in
                s.leagueNetwork.lostTitles.insert(from.rawValue)
                s.leagueNetwork.longestReignDays = max(s.leagueNetwork.longestReignDays, reign)
            }
        }
        // Only something you've really built can be packed.
        let packed = packed.flatMap { old.build.level($0) > 0 ? $0 : nil }
        bankGym(from, now: now)
        updateRegion(from) { $0 = $0.retired() }
        addNews(from, leaving, personal: false, now: now)
        addLegacy(from, leaving, now: now)
        extras.update { $0.leagueNetwork.activeRegion = nil }
        foundGym(region: region, draft: draft, packed: packed, now: now)
    }

    // MARK: - Defense team

    /// Your gym's type. Any type may join the team, but Pokémon of this type and moves
    /// of this type are stronger in your League battles (LeagueTypeBonus).
    func leagueBonusType(_ region: GymRegion) -> String? { regionLeague(region).gym?.type }

    /// Your party defends your gym — there's no separate League team. Party order is
    /// battle order: the first one goes out first.
    func leagueTeamLevel() -> Int {
        let team = teamMembers()
        guard !team.isEmpty else { return activePokemon()?.level ?? 10 }
        return Int((Double(team.reduce(0) { $0 + $1.level }) / Double(team.count)).rounded())
    }

    // MARK: - The world, on demand

    /// Cheap: compares timestamps. Called by the minute tick and when the League opens.
    func leagueNetworkTick(now: Date = Date()) {
        guard !unlockedNetworkRegions.isEmpty else { return }
        importFightHistoryIfNeeded()
        normalizeLeagueCareer(now: now)
        settleGymBackPay(now: now)
        expireLeagueChallenges(now: now)
        checkReignMilestones(now: now)

        // World news for every unlocked region (founded or not).
        if network.lastNewsAt == nil {
            extras.update { $0.leagueNetwork.lastNewsAt = now.addingTimeInterval(-LeagueBalance.newsInterval) }
        }
        let newsDue = LeagueSchedule.due(last: network.lastNewsAt, now: now, interval: LeagueBalance.newsInterval,
                                         cap: LeagueBalance.maxCatchUpNews)
        if newsDue > 0 {
            extras.update { $0.leagueNetwork.lastNewsAt = now }
            for _ in 0..<newsDue { makeWorldNews(now: now) }
        }

        rivalVisitTick(now: now)
        worldsTick(now: now)

        // Challengers for active gyms.
        let active = activeLeagueRegions
        guard !active.isEmpty else {
            if network.lastArrivalAt != nil { extras.update { $0.leagueNetwork.lastArrivalAt = now } }
            return
        }
        if network.lastArrivalAt == nil { extras.update { $0.leagueNetwork.lastArrivalAt = now } }
        let due = LeagueSchedule.due(last: network.lastArrivalAt, now: now, interval: LeagueBalance.arrivalInterval,
                                     cap: LeagueBalance.maxCatchUpArrivals)
        guard due > 0, !leagueTickInFlight else { return }
        // Claim the slots before any await so a second tick can't spawn them again.
        extras.update { $0.leagueNetwork.lastArrivalAt = now }
        leagueTickInFlight = true
        Task { [weak self] in
            guard let self else { return }
            for _ in 0..<due { await self.leagueArrival(now: now) }
            self.leagueTickInFlight = false
        }
    }

    /// One challenger arrives somewhere (seeded for tests).
    func leagueArrival(now: Date = Date(), seed: UInt64 = UInt64.random(in: 1...UInt64.max),
                       roll: Double = Double.random(in: 0..<1)) async {
        var rng = SeededGenerator(seed: seed)
        let active = activeLeagueRegions
        guard !active.isEmpty else { return }
        // Regions with fewer challengers waiting are more likely.
        let weights = active.map { r in max(1, LeagueBalance.maxManualPending + 1 - manualPendingCount(r)) }
        var pickRoll = Int(rng.next() % UInt64(weights.reduce(0, +)))
        var region = active[0]
        for (i, w) in weights.enumerated() { pickRoll -= w; if pickRoll < 0 { region = active[i]; break } }

        let r = regionLeague(region)
        guard let gym = r.gym else { return }
        let manualRoom = manualPendingCount(region) < LeagueBalance.maxManualPending
        var kind: LeagueChallengeKind = .regular
        if manualRoom, r.rank == .champion,
           r.lastTitleChallengeAt.map({ now.timeIntervalSince($0) >= LeagueBalance.titleDefenseInterval }) ?? true {
            kind = .title
        } else if manualRoom, roll < LeagueBalance.manualShare {
            kind = Double(rng.next() % 1000) / 1000 < LeagueBalance.rivalShare ? .rival : .tough
        }
        var rival: LeagueRival?
        if kind == .rival {
            rival = nextRival(rng: &rng)
            if rival == nil { kind = .tough }
        }

        let lastSpecies = PokemonPool(maxGeneration: xp.gameSettings().maxGeneration).lastSpeciesID
        var foe = LeagueChallengers.make(kind: kind, rank: r.rank, gymType: gym.type, teamLevel: leagueTeamLevel(),
                                         rival: rival, lastSpeciesID: lastSpecies, seed: rng.next(), now: now)
        if let rival, let line = RivalVoice.intro(rival, rivalContext(region, now: now)).pages.first { foe.line = line }
        if kind == .regular {
            await autoDefend(region: region, foe: foe, roll: Double(rng.next() % 10_000) / 10_000, now: now)
            return
        }
        let challenge = LeagueChallenge(kind: kind, foe: foe, createdAt: now,
                                        expiresAt: now.addingTimeInterval(LeagueBalance.manualWait))
        updateRegion(region) { s in
            s.pending.append(challenge)
            if kind == .title { s.lastTitleChallengeAt = now }
        }
        if let rival { extras.update { s in
            if let i = s.leagueNetwork.rivals.firstIndex(where: { $0.id == rival.id }) { s.leagueNetwork.rivals[i].returning = false }
        } }
        let text: String = switch kind {
        case .rival: rival.map { $0.meetings == 0 ? "Rival \($0.name) appeared!" : "\($0.name) is back!" } ?? "A rival appeared!"
        case .title: "Title challenger!"
        default: "A strong challenger!"
        }
        addNews(region, "\(foe.fullName) arrived at \(gym.name). \(rival == nil ? foe.line : "“\(foe.line)”")", personal: true, now: now)
        postLeagueToast(LeagueToast(region: region, text: text, sprite: foe.sprite, tone: kind == .title ? .alert : .info))
    }

    private func manualPendingCount(_ region: GymRegion) -> Int {
        regionLeague(region).pending.filter { $0.kind != .promotion && $0.kind != .permanence }.count
    }

    // MARK: - Automatic defenses

    /// Your team's strength, with your gym's type bonus.
    func strength(of team: [OwnedPokemon], gymType: String?, floor: Int) async -> [StrengthMon] {
        var out: [StrengthMon] = []
        for mon in team {
            let base = await baseStats(pokemonID: mon.pokemonID)
            let plain = StrengthMon(name: mon.displayName, level: mon.level, types: mon.types,
                                    stats: BattleStats.compute(base: base, level: mon.level, prestige: mon.prestige))
            out.append(LeagueTypeBonus.strength(plain, gymType: gymType, floor: floor))
        }
        return out
    }

    func strength(of foe: LeagueFoe) async -> [StrengthMon] {
        var out: [StrengthMon] = []
        for m in foe.team {
            let base = await baseStats(pokemonID: m.species)
            let types: [String]
            if let known = LeaguePool.types(of: m.species) {
                types = known
            } else {
                types = (try? await repository.resolve(idOrName: String(m.species), shiny: false))?.types ?? ["normal"]
            }
            out.append(StrengthMon(name: "#\(m.species)", level: m.level, types: types,
                                   stats: BattleStats.compute(base: base, level: m.level, training: foe.training)))
        }
        return out
    }

    /// Your gym handles a regular challenger: a quick estimate, then the result.
    func autoDefend(region: GymRegion, foe: LeagueFoe, roll: Double, now: Date = Date()) async {
        let team = teamMembers()
        guard let gym = regionLeague(region).gym else { return }
        let build = regionLeague(region).build
        let outcome = AutoBattle.resolve(player: await strength(of: team, gymType: gym.type, floor: build.level(.floor)),
                                         foe: await strength(of: foe), roll: roll,
                                         help: GymBuilding.crewHelp[build.level(.crew)])
        let delta = GymBuilding.pdl(LeagueBalance.pdlDelta(kind: .regular, won: outcome.won), build: build)
        let prize = gymPrize(region, kind: .regular, won: outcome.won)
        let summary = AutoBattle.summary(outcome, foe: foe, ace: nil, gymName: gym.name, delta: delta)
            + " +\(GymBuilding.money(prize))."
        let applied = applyLeagueResult(region, foe: foe, kind: .regular, won: outcome.won, manual: false, summary: summary,
                                        detail: FightDetail(chance: Int((outcome.chance * 100).rounded()), reason: outcome.reason.short),
                                        now: now)
        earnPrize(region, prize)
        if outcome.won { trainTeam(region, against: foe.level) }
        addNews(region, summary, personal: true, now: now)
        postLeagueToast(LeagueToast(region: region,
                                    text: outcome.won ? "Gym defended! +\(applied)" : "Gym lost \(applied) PDL",
                                    sprite: foe.sprite, tone: outcome.won ? .good : .bad))
    }

    // MARK: - Results, PDL and rank

    /// Books a result and returns the PDL change actually applied.
    @discardableResult
    func applyLeagueResult(_ region: GymRegion, foe: LeagueFoe, kind: LeagueChallengeKind, won: Bool, manual: Bool,
                           summary: String, detail: FightDetail? = nil, now: Date = Date()) -> Int {
        importFightHistoryIfNeeded()
        let rank = regionLeague(region).rank
        var applied = 0
        updateRegion(region) { s in
            let before = s.pdl
            let delta = GymBuilding.pdl(LeagueBalance.pdlDelta(kind: kind, won: won), build: s.build)
            s.pdl = min(LeagueBalance.promotionPDL, max(0, s.pdl + delta))
            applied = s.pdl - before
            s.bestPDL = max(s.bestPDL, s.pdl)
            if won {
                s.wins += 1
                s.streak += 1
                s.bestStreak = max(s.bestStreak, s.streak)
                s.reputation = min(100, s.reputation + (kind.isHard ? LeagueBalance.reputationHardWin : LeagueBalance.reputationWin))
                if s.rank == .champion && kind == .title { s.titleDefenses += 1 }
            } else {
                s.losses += 1
                s.streak = 0
                s.reputation = max(0, s.reputation - LeagueBalance.reputationLoss)
                if s.rank == .gymLeader { s.badgesGiven += 1 }
            }
            s.recent.insert(LeagueResult(date: now, foeName: foe.fullName, foeSprite: foe.sprite, kind: kind, won: won,
                                         pdlDelta: applied, manual: manual, summary: summary), at: 0)
            if s.recent.count > LeagueBalance.maxRecent { s.recent.removeLast(s.recent.count - LeagueBalance.maxRecent) }
        }
        recordFight(region, foe: foe, kind: kind, won: won, manual: manual, pdl: applied, rank: rank, detail: detail, now: now)
        let r = regionLeague(region)
        extras.update { s in
            s.leagueNetwork.bestPDL = max(s.leagueNetwork.bestPDL, r.bestPDL)
            s.leagueNetwork.bestStreak = max(s.leagueNetwork.bestStreak, r.bestStreak)
        }
        if r.streak > 0, r.streak % 10 == 0 {
            addLegacy(region, "\(r.streak) defenses in a row at \(r.gym?.name ?? "your gym").", now: now)
        }
        checkLeagueThresholds(region, now: now)
        return applied
    }

    /// 1000 PDL → promotion battle; 0 PDL → your seat is on the line.
    func checkLeagueThresholds(_ region: GymRegion, now: Date = Date()) {
        let r = regionLeague(region)
        guard r.isFounded else { return }
        if r.rank != .champion, r.pdl >= LeagueBalance.promotionPDL, !r.pending.contains(where: { $0.kind == .promotion }),
           let target = LeagueHierarchy.promotionTarget(region: region, state: r) {
            let foe = LeagueChallengers.seatHolder(target, teamLevel: leagueTeamLevel())
            updateRegion(region) { $0.pending.insert(LeagueChallenge(kind: .promotion, foe: foe, createdAt: now, expiresAt: nil), at: 0) }
            let seat = target.rank == .champion ? "the title" : "a seat in the Elite Four"
            addNews(region, "1000 PDL! Beat \(target.name) to win \(seat).", personal: true, now: now)
            postLeagueToast(LeagueToast(region: region, text: "Promotion battle!", sprite: target.sprite, tone: .alert))
        }
        if r.pdl <= 0, !r.pending.contains(where: { $0.kind == .permanence }), let gym = r.gym {
            let foe = LeagueChallengers.make(kind: .permanence, rank: r.rank, gymType: gym.type,
                                             teamLevel: leagueTeamLevel(), rival: nil,
                                             lastSpeciesID: PokemonPool(maxGeneration: xp.gameSettings().maxGeneration).lastSpeciesID,
                                             seed: UInt64.random(in: 1...UInt64.max), now: now)
            updateRegion(region) { $0.pending.insert(LeagueChallenge(kind: .permanence, foe: foe, createdAt: now, expiresAt: nil), at: 0) }
            let what = r.rank == .champion ? "Your title is under threat!" : "Your seat is on the line!"
            addNews(region, "\(what) Beat \(foe.fullName) to keep it.", personal: true, now: now)
            postLeagueToast(LeagueToast(region: region, text: r.rank == .champion ? "Title under threat!" : "Seat on the line!",
                                        sprite: foe.sprite, tone: .alert))
        } else if r.pdl > 0, r.pending.contains(where: { $0.kind == .permanence }) {
            updateRegion(region) { $0.pending.removeAll { $0.kind == .permanence } }
            addNews(region, "You climbed out of the danger zone. Your seat is safe for now.", personal: true, now: now)
        }
    }

    private func promote(_ region: GymRegion, over npc: LeagueNPC, now: Date) -> [String] {
        let before = regionLeague(region)
        guard let to = before.rank.next, let gym = before.gym else { return [] }
        let oldLeader = LeagueHierarchy.npc(gym.replacedLeaderID, in: region)
        let reclaimed = to == .champion && network.lostTitles.contains(region.rawValue)
        updateRegion(region) { s in
            s.rank = to
            s.rankSince = now
            s.pdl = LeagueBalance.afterPromotionPDL
            s.displacedNPC = npc.id
            s.pending.removeAll { $0.kind == .promotion || $0.kind == .permanence }
        }
        var pages: [String] = []
        extras.update { s in
            s.leagueNetwork.promotions += 1
            if to == .champion {
                s.leagueNetwork.titlesWon += 1
                if s.leagueNetwork.lostTitles.remove(region.rawValue) != nil { s.leagueNetwork.titlesReclaimed += 1 }
            }
        }
        if to == .eliteFour {
            pages.append("\(trainerName) joined the \(region.name) Elite Four!")
            if let oldLeader { pages.append("\(oldLeader.name) returned to run your old gym.") }
            addLegacy(region, "Joined the \(region.name) Elite Four, taking \(npc.name)'s seat.", now: now)
            if let oldLeader { addLegacy(region, "\(gym.name) passed to \(oldLeader.name).", now: now) }
        } else {
            pages.append("\(trainerName) is the new \(region.name) Champion!")
            addLegacy(region, reclaimed
                      ? "Won back the \(region.name) title from \(npc.name)."
                      : "Became \(region.name) Champion, defeating \(npc.name).", now: now)
        }
        addNews(region, pages.joined(separator: " "), personal: true, now: now)
        postLeagueToast(LeagueToast(region: region, text: to == .champion ? "New Champion!" : "Promoted to Elite Four!",
                                    sprite: trainerSpriteID, tone: .good))
        return pages
    }

    private func demote(_ region: GymRegion, by foe: LeagueFoe, now: Date) -> [String] {
        let before = regionLeague(region)
        guard let gym = before.gym else { return [] }
        guard let to = before.rank.previous else {
            // Gym Leaders can't fall further: the gym survives, its standing doesn't.
            updateRegion(region) { s in
                s.pdl = LeagueBalance.afterPermanenceWinPDL
                s.reputation = max(0, s.reputation - 10)
                s.pending.removeAll { $0.kind == .permanence }
            }
            addNews(region, "\(foe.fullName) beat \(gym.name) in a must-win battle. The gym's reputation took a hit.", personal: true, now: now)
            return ["\(gym.name) keeps its doors open, but its reputation took a hit."]
        }
        let reign = before.rankSince.map { Int(now.timeIntervalSince($0) / 86_400) } ?? 0
        updateRegion(region) { s in
            s.rank = to
            s.rankSince = now
            s.pdl = LeagueBalance.afterDemotionPDL
            s.pending.removeAll { $0.kind == .permanence || $0.kind == .promotion }
            if to == .eliteFour {
                // Back to the Elite Four: you take the weakest seat again.
                s.displacedNPC = nil
                let weakest = LeagueHierarchy.npcs(region).filter { $0.rank == .eliteFour }
                    .min { LeagueHierarchy.rating($0, in: s) < LeagueHierarchy.rating($1, in: s) }
                s.displacedNPC = weakest?.id
            } else {
                s.displacedNPC = nil
            }
        }
        var pages: [String] = []
        if before.rank == .champion {
            extras.update { s in
                s.leagueNetwork.lostTitles.insert(region.rawValue)
                s.leagueNetwork.longestReignDays = max(s.leagueNetwork.longestReignDays, reign)
            }
            pages.append("\(foe.name) took the \(region.name) title. You return to the Elite Four.")
            addLegacy(region, "Lost the \(region.name) title to \(foe.name) after \(reign) day\(reign == 1 ? "" : "s").", now: now)
        } else {
            pages.append("You lost your Elite Four seat. \(gym.name) welcomes you back.")
            addLegacy(region, "Stepped down from the \(region.name) Elite Four.", now: now)
        }
        addNews(region, pages.joined(separator: " "), personal: true, now: now)
        postLeagueToast(LeagueToast(region: region, text: before.rank == .champion ? "Title lost" : "Seat lost",
                                    sprite: foe.sprite, tone: .bad))
        return pages
    }

    private func checkReignMilestones(now: Date) {
        for region in unlockedNetworkRegions {
            let r = regionLeague(region)
            guard r.rank == .champion, let since = r.rankSince else { continue }
            let days = Int(now.timeIntervalSince(since) / 86_400)
            for mark in [7, 30, 100] where days >= mark && !r.milestones.contains("reign-\(mark)-\(Int(since.timeIntervalSince1970))") {
                updateRegion(region) { $0.milestones.insert("reign-\(mark)-\(Int(since.timeIntervalSince1970))") }
                extras.update { $0.leagueNetwork.longestReignDays = max($0.leagueNetwork.longestReignDays, days) }
                addLegacy(region, "\(mark) days as \(region.name) Champion.", now: now)
                addNews(region, "You've been the \(region.name) Champion for \(mark) days!", personal: true, now: now)
                postLeagueToast(LeagueToast(region: region, text: "\(mark) days as Champion!", sprite: nil, tone: .good))
            }
        }
    }

    private func expireLeagueChallenges(now: Date) {
        for region in unlockedNetworkRegions {
            let gone = regionLeague(region).pending.filter { ($0.expiresAt ?? .distantFuture) <= now }
            guard !gone.isEmpty else { continue }
            updateRegion(region) { s in s.pending.removeAll { ($0.expiresAt ?? .distantFuture) <= now } }
            for c in gone { addNews(region, "\(c.foe.fullName) couldn't wait any longer and left.", personal: false, now: now) }
        }
    }

    private func makeWorldNews(now: Date) {
        let regions = unlockedNetworkRegions
        guard let region = regions.randomElement() else { return }
        let news = WorldNews.make(region: region, state: regionLeague(region), rivals: network.rivals,
                                  seed: UInt64.random(in: 1...UInt64.max))
        if let change = news.ratingChange {
            updateRegion(region) { s in
                s.npcRating[change.id] = max(-200, min(200, (s.npcRating[change.id] ?? 0) + change.delta))
            }
        }
        if let id = news.rivalReturning {
            extras.update { s in
                if let i = s.leagueNetwork.rivals.firstIndex(where: { $0.id == id }) { s.leagueNetwork.rivals[i].returning = true }
            }
        }
        if let result = news.rivalResult {
            extras.update { s in
                guard let i = s.leagueNetwork.rivals.firstIndex(where: { $0.id == result.id }) else { return }
                if result.won { s.leagueNetwork.rivals[i].careerWins += 1 } else { s.leagueNetwork.rivals[i].careerLosses += 1 }
            }
        }
        addNews(region, news.text, personal: false, now: now)
    }

    // MARK: - Hand-fought battles

    func leagueBattleBlockReason(_ region: GymRegion) -> String? {
        if battle != nil { return "A battle is in progress" }
        if teamMembers().isEmpty { return "Your party is empty" }
        return nil
    }

    func startLeagueNetworkBattle(region: GymRegion, challengeID: UUID) async {
        guard leagueBattleBlockReason(region) == nil,
              let challenge = regionLeague(region).pending.first(where: { $0.id == challengeID }),
              let gym = regionLeague(region).gym else { return }
        isBusy = true
        defer { isBusy = false }
        let foe = challenge.foe

        // Your gym's type bonus: its Pokémon are stronger, its moves hit harder.
        let floor = regionLeague(region).build.level(.floor)
        var players: [Combatant] = []
        for mon in teamMembers() {
            players.append(LeagueTypeBonus.boosted(await combatant(for: mon), gymType: gym.type, floor: floor))
        }
        let bonusLine = "\(gym.type.capitalized) mastery: your \(gym.type.capitalized) Pokémon and moves are stronger here!"
        var opponents: [Combatant] = []
        for (i, m) in foe.team.enumerated() {
            let resolved = try? await repository.resolve(idOrName: String(m.species), shiny: false)
            let pokemonID = resolved?.pokemonID ?? m.species
            let types = resolved?.types ?? LeaguePool.types(of: m.species) ?? ["normal"]
            let base = await baseStats(pokemonID: pokemonID)
            let moves = await moveset(pokemonID: pokemonID, level: m.level, types: types)
            opponents.append(Combatant(id: "net-\(challenge.id)-\(i)", name: resolved?.name ?? "#\(m.species)", types: types,
                                       level: m.level, stats: BattleStats.compute(base: base, level: m.level, training: foe.training),
                                       spritePath: resolved?.spriteLocalPath, moves: moves))
        }
        guard battle == nil, !players.isEmpty, !opponents.isEmpty,
              regionLeague(region).pending.contains(where: { $0.id == challengeID }) else { return }
        extras.update { $0.seenSpecies.formUnion(foe.team.map(\.species)) }

        let isSeat = foe.npcID != nil
        let arena = Gym(region: region, leader: foe.name, type: gym.type, badge: "", aceLevel: 0,
                        roster: foe.team.map(\.species), title: foe.title, fixedLevel: foe.level, isTower: !isSeat)
        // You say your line too: after the seat holder (you're the challenger) or after
        // the challenger's entrance (they came to you).
        let you = "\(leagueSpeaker(gym)): \(gym.intro)"
        let intro: [String] = switch challenge.kind {
        case .promotion: ["This is it — a promotion battle in the \(region.name) League!", "\(foe.name): \(foe.line)", you, bonusLine]
        case .permanence: ["Your place in the \(region.name) League is on the line!", "\(foe.name): \(foe.line)", you, bonusLine]
        case .title: ["A challenger has come for the \(region.name) title!", "\(foe.name): \(foe.line)", you, bonusLine]
        case .rival: rivalIntro(foe, region: region) + [you, bonusLine]
        default: ["\(foe.fullName) came to challenge \(gym.name)!", you, bonusLine]
        }
        let session = BattleSession(gym: arena, player: players, opponent: opponents,
                                    seed: UInt64(Date().timeIntervalSince1970 * 1000),
                                    opponentVariety: isSeat ? 0.05 : max(0.05, 0.3 - 0.05 * Double(foe.stars)),
                                    intro: intro)
        let fighters = players.map(\.id)
        session.onFinish = { [weak self, weak session] won in
            self?.finishLeagueNetworkBattle(region: region, challengeID: challengeID, won: won, fighters: fighters,
                                            detail: session.map(FightDetail.init(session:)))
                ?? GymBattleOutcome(pages: [], badgePage: nil)
        }
        battle = session
        session.start()
    }

    /// Pays out a hand-fought battle and returns the closing dialog pages.
    func finishLeagueNetworkBattle(region: GymRegion, challengeID: UUID, won: Bool, fighters: [String],
                                   detail: FightDetail? = nil, now: Date = Date()) -> GymBattleOutcome {
        guard let challenge = regionLeague(region).pending.first(where: { $0.id == challengeID }) else {
            return GymBattleOutcome(pages: [], badgePage: nil)
        }
        let foe = challenge.foe
        let rank = regionLeague(region).rank
        let prize = gymPrize(region, kind: challenge.kind, won: won)
        importFightHistoryIfNeeded()
        updateRegion(region) { $0.pending.removeAll { $0.id == challengeID } }

        let ids = Set(fighters)
        let xpEach = foe.level * (won ? 6 : 2)
        for mon in allOwned() where ids.contains(mon.uuid.uuidString) {
            xp.grant(xp: xpEach, to: mon)
            if won { addAffection(BondRules.battleWinGain, to: mon) }
        }
        let rival = foe.rivalID.map { recordRivalFight($0, region: region, foe: foe, won: won, detail: detail, now: now) }

        var pages: [String] = [won ? "You defeated \(foe.fullName)!" : "You're out of usable Pokémon!"]
        pages += rival?.closing ?? []
        if let gym = regionLeague(region).gym { pages.append("\(leagueSpeaker(gym)): \(won ? gym.onWin : gym.onLose)") }
        pages.append("Your team gained \(xpEach) Exp. Points each\(won ? "!" : ".")")
        earnPrize(region, prize)
        pages.append("You got \(GymBuilding.money(prize)) \(won ? "for winning!" : "from the tickets sold.")")
        switch challenge.kind {
        case .promotion:
            if won, let npcID = foe.npcID, let npc = LeagueHierarchy.npc(npcID, in: region) {
                recordFight(region, foe: foe, kind: .promotion, won: true, manual: true, pdl: 0, rank: rank, detail: detail, now: now)
                pages += promote(region, over: npc, now: now)
            } else {
                let delta = applyLeagueResult(region, foe: foe, kind: .promotion, won: false, manual: true,
                                              summary: "Lost the promotion battle to \(foe.name).", detail: detail, now: now)
                pages.append("\(foe.name) keeps the seat. \(delta) PDL — climb back to 1000 to try again.")
            }
        case .permanence:
            recordFight(region, foe: foe, kind: .permanence, won: won, manual: true,
                        pdl: won ? LeagueBalance.afterPermanenceWinPDL : 0, rank: rank, detail: detail, now: now)
            if won {
                updateRegion(region) { s in
                    s.pdl = LeagueBalance.afterPermanenceWinPDL
                    s.wins += 1
                    s.streak += 1
                    s.recent.insert(LeagueResult(date: now, foeName: foe.fullName, foeSprite: foe.sprite, kind: .permanence,
                                                 won: true, pdlDelta: LeagueBalance.afterPermanenceWinPDL, manual: true,
                                                 summary: "Kept your seat against \(foe.fullName)."), at: 0)
                    if s.recent.count > LeagueBalance.maxRecent { s.recent.removeLast() }
                }
                pages.append("You kept your place in the League! PDL is back to \(LeagueBalance.afterPermanenceWinPDL).")
                addNews(region, "You beat \(foe.fullName) and kept your seat.", personal: true, now: now)
            } else {
                pages += demote(region, by: foe, now: now)
            }
        default:
            let summary = won ? "Beat \(foe.fullName) in a hand-fought battle." : "Lost to \(foe.fullName)."
            let delta = applyLeagueResult(region, foe: foe, kind: challenge.kind, won: won, manual: true, summary: summary,
                                          detail: detail, now: now)
            pages.append("\(delta >= 0 ? "+" : "")\(delta) PDL in \(region.name).")
            addNews(region, "\(summary) \(delta >= 0 ? "+" : "")\(delta) PDL.", personal: true, now: now)
        }
        pages += rival?.after ?? []
        objectWillChange.send()
        Task { await checkEvolution() }
        return GymBattleOutcome(pages: pages, badgePage: nil)
    }

    /// What a rival says as they walk in (live: your career may have moved on since they arrived).
    private func rivalIntro(_ foe: LeagueFoe, region: GymRegion) -> [String] {
        guard let rival = rival(foe.rivalID) else { return [foe.line] }
        return RivalVoice.intro(rival, rivalContext(region)).pages.map { "\(rival.name): \($0)" }
    }

    /// "Kizz, the Ice Queen" — how you're named when you speak in battle.
    func leagueSpeaker(_ gym: PlayerGym) -> String {
        gym.title.isEmpty ? trainerName : "\(trainerName), \(gym.title)"
    }

    // MARK: - News, legacy, notifications

    func addNews(_ region: GymRegion, _ text: String, personal: Bool, now: Date = Date()) {
        updateRegion(region) { s in
            s.news.insert(LeagueNewsItem(date: now, text: text, personal: personal), at: 0)
            if s.news.count > LeagueBalance.maxNews { s.news.removeLast(s.news.count - LeagueBalance.maxNews) }
        }
    }

    func addLegacy(_ region: GymRegion, _ text: String, now: Date = Date()) {
        extras.update { s in
            s.leagueNetwork.legacy.insert(LegacyEntry(date: now, region: region.rawValue, text: text), at: 0)
            if s.leagueNetwork.legacy.count > LeagueBalance.maxLegacy { s.leagueNetwork.legacy.removeLast() }
        }
    }

    func postLeagueToast(_ toast: LeagueToast) {
        if leagueToast == nil { showLeagueToast(toast) } else if leagueToastQueue.count < 4 { leagueToastQueue.append(toast) }
    }

    /// A tap on the notification clears it (and anything queued).
    func dismissLeagueToast() {
        leagueToast = nil
        leagueToastQueue.removeAll()
    }

    private func showLeagueToast(_ toast: LeagueToast) {
        leagueToast = toast
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(5.5))
            guard let self, self.leagueToast?.id == toast.id else { return }
            self.leagueToast = nil
            if !self.leagueToastQueue.isEmpty {
                try? await Task.sleep(for: .milliseconds(600))
                self.showLeagueToast(self.leagueToastQueue.removeFirst())
            }
        }
    }

    /// The Partner screen's footer, when the League needs you.
    func leagueStatusLine(now: Date = Date()) -> CompanionStatus? {
        for region in unlockedNetworkRegions {
            let r = regionLeague(region)
            if r.pending.contains(where: { $0.kind == .promotion }) {
                return CompanionStatus(icon: "trophy.fill", title: "\(region.name): a promotion battle is waiting for you in the League!")
            }
            if r.pending.contains(where: { $0.kind == .permanence }) {
                return CompanionStatus(icon: "exclamationmark.triangle.fill",
                                       title: "\(region.name): your \(r.rank == .champion ? "title" : "seat") is on the line! Open the League.")
            }
        }
        if let match = worldsMatch(now: now), let foe = match.foe {
            return CompanionStatus(icon: "trophy.fill",
                                   title: "World Championship: your \(match.round.match) against \(foe.name) is on! Open the League.")
        }
        let waiting = unlockedNetworkRegions.reduce(0) { $0 + regionLeague($1).pending.count }
        guard waiting > 0 else { return nil }
        return CompanionStatus(icon: "figure.walk",
                               title: "\(waiting) challenger\(waiting == 1 ? " is" : "s are") waiting for you. Open the League!")
    }
}
