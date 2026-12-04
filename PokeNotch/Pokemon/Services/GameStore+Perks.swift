//
//  GameStore+Perks.swift
//  PokeNotch
//
//  Orchestration for the productivity perks: daily
//  quests, candy (transfer duplicates / feed a level), Pokédex bonus, healthy-break
//  "Rested" buff and the music groove. Rules live in ProductivityPerks.swift.
//

import Combine
import Foundation
import SwiftData
import os

extension GameStore {

    // MARK: - Setup / tick

    func setUpPerks() {
        // Seed the Pokédex from everything already owned (older saves).
        let owned = Set(allOwned().map(\.speciesID))
        if !owned.isSubset(of: extras.state.caughtSpecies) {
            extras.update { $0.caughtSpecies.formUnion(owned) }
        }
        // Everything caught was obviously seen too.
        if !extras.state.caughtSpecies.isSubset(of: extras.state.seenSpecies) {
            extras.update { $0.seenSpecies.formUnion($0.caughtSpecies) }
        }
        xp.perkMultiplier = { [weak self] in self?.perkXPMultiplier() ?? 1 }
        xp.keyboardPerkMultiplier = { [weak self] in
            guard let self else { return 1 }
            return 1 + self.grooveBonus() + GymCatalog.badgeBonus(.keyboard, badges: self.extras.state.badges)
                + self.boostBonus(.xSpeed)
        }
        xp.commitPerkMultiplier = { [weak self] in
            guard let self else { return 1 }
            return 1 + GymCatalog.badgeBonus(.commit, badges: self.extras.state.badges)
                + self.boostBonus(.xAttack)
        }
        xp.extraActiveDays = { [weak self] in self?.meetingStreakDays() ?? [] }
        setUpBattles()
        setUpMega()
        setUpTrainers()
        setUpBag()
        checkDexRewards()
        checkHatch()
        perksTick()
        autoClaimQuests()
    }

    /// Runs every minute (piggybacks the trickle timer).
    func perksTick(now: Date = Date()) {
        refillBattleEnergy()
        checkRaidTimeout()
        autoClaimQuests()
        bondTick(now: now)
        meetingTick(now: now)
        megaTick(now: now)
        streakEggCheck(now: now)
        challengeTick(now: now)
        leagueNetworkTick(now: now)
        bagTick(now: now)
        // Worked 50 minutes straight: the partner breaks a sweat (once per block).
        let tired = needsBreak(now: now)
        if tired, !tiredNoticed { react(.sweat, duration: PartnerReaction.longDuration, now: now) }
        tiredNoticed = tired
    }

    /// Combined account-wide XP multiplier from perks (Pokédex + rested).
    func perkXPMultiplier(now: Date = Date()) -> Double {
        1 + dexBonus() + (isRested(now: now) ? BreakTracker.restedBonus : 0) + megaXPBonus(now: now)
            + boostBonus(.luckyEgg, now: now)
    }

    // MARK: - Pokédex

    func registerInDex(_ speciesID: Int) {
        guard !extras.state.caughtSpecies.contains(speciesID) else { return }
        extras.update {
            $0.caughtSpecies.insert(speciesID)
            $0.seenSpecies.insert(speciesID)
        }
        checkDexRewards()
        objectWillChange.send()
    }

    var dexCount: Int { extras.state.caughtSpecies.count }
    func dexBonus() -> Double { PokedexBonus.bonus(uniqueSpecies: dexCount) }
    func isNewSpecies(_ speciesID: Int) -> Bool { !extras.state.caughtSpecies.contains(speciesID) }

    // MARK: - Candy

    var candy: Int { extras.state.candy }

    /// Whether a Pokémon may be transferred (never the companion, team, expedition,
    /// favorites, shinies or a fusion).
    func canTransfer(_ mon: OwnedPokemon) -> Bool { !isProtected(mon) }

    private func isProtected(_ mon: OwnedPokemon) -> Bool {
        mon.isActive || mon.inTeam || mon.expeditionID != nil || mon.favorite || mon.isShiny
            || isFused(mon)
    }

    /// Releases a Pokémon for candy. Its species stays registered in the Pokédex.
    @discardableResult
    func transfer(_ mon: OwnedPokemon) -> Int {
        guard canTransfer(mon) else { return 0 }
        let gained = CandyRules.transferValue(level: mon.level)
        context.delete(mon)
        save()
        extras.update { state in
            state.candy += gained
            state.transfersToday += 1
        }
        autoClaimQuests()
        refresh()
        objectWillChange.send()
        return gained
    }

    /// Extra copies of each species that can be transferred safely.
    func transferableDuplicates() -> [OwnedPokemon] {
        Dictionary(grouping: allOwned(), by: \.speciesID).values.flatMap { copies in
            CandyRules.duplicatesToTransfer(copies, isProtected: isProtected, level: \.level)
        }
    }

    /// Transfers every safe duplicate at once. Returns (count, candy gained).
    @discardableResult
    func transferAllDuplicates() -> (count: Int, candy: Int) {
        let dupes = transferableDuplicates()
        guard !dupes.isEmpty else { return (0, 0) }
        let gained = dupes.reduce(0) { $0 + CandyRules.transferValue(level: $1.level) }
        for mon in dupes { context.delete(mon) }
        save()
        extras.update { state in
            state.candy += gained
            state.transfersToday += dupes.count
        }
        autoClaimQuests()
        refresh()
        objectWillChange.send()
        Log.pokemon.info("transferred \(dupes.count) duplicates for \(gained) candy")
        return (dupes.count, gained)
    }

    func feedCost(_ mon: OwnedPokemon) -> Int { CandyRules.feedCost(level: mon.level) }

    func canFeed(_ mon: OwnedPokemon) -> Bool {
        mon.level < LevelService().maxLevel && candy >= feedCost(mon)
    }

    /// Spends candy to give a Pokémon exactly one level (great for leveling bench
    /// members up to expedition requirements).
    func feedCandy(_ mon: OwnedPokemon) {
        guard canFeed(mon) else { return }
        let cost = feedCost(mon)
        let levels = LevelService()
        let needed = max(0, levels.xpToNext(level: mon.level) - mon.currentXP)
        extras.update { state in
            state.candy -= cost
            state.fedToday += 1
        }
        xp.grant(xp: needed, to: mon)
        addAffection(BondRules.candyGain, to: mon)
        autoClaimQuests()
        objectWillChange.send()
        if mon.isActive {
            react(.heart)
            Task {
                await checkEvolution()
                await checkLevelMilestone()
            }
        }
    }

    // MARK: - Daily quests

    func todayQuests(now: Date = Date()) -> [DailyQuest] { DailyQuestBoard.quests(for: now) }

    func questSnapshot() -> QuestProgressSnapshot {
        extras.rollDayIfNeeded()
        let state = extras.state
        return QuestProgressSnapshot(
            characters: liveTodayCharacters,
            commits: todayActivitySnapshot()?.commitCount ?? 0,
            catches: state.catchesToday,
            fed: state.fedToday,
            transfers: state.transfersToday
        )
    }

    /// Pays out every quest the moment it's complete (no manual claim), and the
    /// all-clear bonus encounter once all three are done.
    func autoClaimQuests() {
        let snapshot = questSnapshot()
        for quest in todayQuests() where !isQuestClaimed(quest) && snapshot.value(for: quest.kind) >= quest.target {
            claimQuest(quest)
        }
        if canClaimAllClear {
            Task { await claimAllClear() }
        }
    }

    /// Quests whose goal is met today (claimed or not).
    func completedQuestCount() -> Int {
        let snapshot = questSnapshot()
        return todayQuests().filter { snapshot.value(for: $0.kind) >= $0.target }.count
    }

    func isQuestClaimed(_ quest: DailyQuest) -> Bool { extras.state.claimedQuestIDs.contains(quest.id) }
    var allClearClaimed: Bool { extras.state.allClearClaimed }

    func claimQuest(_ quest: DailyQuest) {
        guard !isQuestClaimed(quest), questSnapshot().value(for: quest.kind) >= quest.target else { return }
        extras.update { state in
            state.claimedQuestIDs.append(quest.id)
            state.candy += quest.candyReward
        }
        awardBonus(quest.xpReward, metadata: "quest:\(quest.id)")
    }

    /// All three quests claimed → one bonus reward encounter per day.
    var canClaimAllClear: Bool {
        !allClearClaimed && todayQuests().allSatisfy(isQuestClaimed)
    }

    func claimAllClear() async {
        guard canClaimAllClear else { return }
        extras.update { $0.allClearClaimed = true }
        objectWillChange.send()
        prepareEncounterSinks()
        await encounters.spawnReward(tier: DailyQuestBoard.allClearTier, settings: xp.gameSettings(),
                                     wild: wildProgress(), context: context)
        refreshEncounter()
        objectWillChange.send()
    }

    // MARK: - Breaks

    func recordActivityForBreaks(now: Date = Date()) {
        if breakTracker.record(at: now) {
            restedUntil = now.addingTimeInterval(BreakTracker.restedDuration)
            Log.pokemon.info("rested buff earned")
        }
    }

    func isRested(now: Date = Date()) -> Bool { (restedUntil ?? .distantPast) > now }
    func needsBreak(now: Date = Date()) -> Bool { breakTracker.needsBreak(now: now) }
    func minutesWorkedInBlock(now: Date = Date()) -> Int { breakTracker.minutesInBlock(now: now) }

    // MARK: - Music groove

    func setMusicPlaying(_ playing: Bool) {
        guard playing != isMusicPlaying else { return }
        isMusicPlaying = playing
    }

    /// Team members that join the dance (everyone home, not on an expedition).
    func dancers() -> [OwnedPokemon] {
        teamMembers().filter { $0.expeditionID == nil }
    }

    func grooveBonus() -> Double {
        GrooveBonus.bonus(dancers: dancers().count, isPlaying: isMusicPlaying)
    }
}
