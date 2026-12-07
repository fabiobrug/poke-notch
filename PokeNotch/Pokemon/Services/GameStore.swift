//
//  GameStore.swift
//  PokeNotch
//
//  App-level game facade the notch UI observes. Owns the SwiftData context, the
//  Pokémon repository, and the XP service. All player-state mutations funnel here.
//

import Combine
import Foundation
import SwiftData
import SwiftUI
import os

@MainActor
final class GameStore: ObservableObject {
    let context: ModelContext
    let repository: PokemonRepository
    let xp: XPService
    let evolution: EvolutionService
    let encounters: EncounterService

    /// True until the player has chosen a starter (no owned Pokémon yet).
    @Published private(set) var needsStarter: Bool = true
    /// UUID of the active companion, so views can react to companion swaps.
    @Published private(set) var activePokemonID: UUID?
    /// True while an async resolve (starter/encounter) is in flight.
    @Published var isBusy: Bool = false
    /// Set when one of your Pokémon qualifies to evolve; drives the evolve prompt.
    /// PokeNotch never evolves automatically — the user must confirm.
    @Published var pendingEvolution: EvolutionCandidate?
    /// Who `pendingEvolution` is for (nil = the partner).
    @Published private(set) var evolvingPokemonID: UUID?
    /// The wild encounter currently being offered, if any.
    @Published var currentEncounter: PendingEncounter?
    /// Increments on every XP award so the companion can react (bounce) live.
    @Published private(set) var xpPulse: Int = 0
    /// Live running character count for today (updated per keystroke; persistence
    /// stays batched). Reconciled with the persisted count on each flush.
    @Published private(set) var liveTodayCharacters: Int = 0
    /// Increments per keystroke — the companion taps like a Bongo Cat.
    @Published private(set) var keyTick: Int = 0

    /// Fighting combo detection + Poison passive trickle state.
    private var comboTracker = TypingComboTracker()
    private var trickleTimer: Timer?
    private(set) var lastKeystrokeAt: Date?
    private var trickleDay: Date?
    private var trickleAwardedToday = 0
    static let trickleDailyCap = 30
    static let trickleActiveWindow: TimeInterval = 300

    /// Productivity perks state (candy, dex, focus, quests) + in-memory trackers.
    let extras: GameExtrasStore
    /// Where one-time maintenance flags live (injectable so tests never touch the
    /// real app defaults).
    let defaults: UserDefaults
    var breakTracker = BreakTracker()
    /// Until when the "Rested" buff (earned by taking a break) is active.
    @Published var restedUntil: Date?
    /// Whether music is playing right now (the team dances → groove bonus).
    @Published var isMusicPlaying = false
    /// The latest raid hit (drives the raid arena animations) and a tick per hit.
    @Published var raidHit: RaidHit?
    @Published var raidHitTick = 0
    /// The gym battle on screen, if any.
    @Published var battle: BattleSession?

    // MARK: Companion life (GameStore+Companion.swift)
    /// Mood inputs: last keystroke, typing rate, celebrations.
    var companionClock = CompanionClock()
    /// Bumps when the partner should hop (commit, pet, waking up).
    @Published var hopTick = 0
    /// The partner's latest emotion bubble (pet, level up, a win…), HGSS-style.
    @Published var partnerReaction: PartnerReaction?
    var reactionSerial = 0
    /// Whether the "you've worked a long time" sweat drop was already shown.
    var tiredNoticed = false
    /// True while a calendar meeting is in progress (the partner keeps quiet).
    @Published var inMeeting = false
    /// Every evolution it qualifies for right now (branching species).
    @Published var evolutionChoices: [EvolutionCandidate] = []
    /// What else it could become if you wait ("Scizor at Lv 36"), for the
    /// evolution screen: evolving now gives that up.
    @Published private(set) var evolutionWait: String?
    /// Evolutions put off with "Later", by Pokémon. The League's partner panel offers
    /// the partner's again (`resumeEvolution`) instead of making you wait for the next
    /// level-up.
    @Published private(set) var deferredEvolutions: [UUID: EvolutionCandidate] = [:]
    /// Everyone ready to evolve; the first one is on the evolution screen.
    private var evolutionQueue: [ReadyEvolution] = []
    /// Who gained a level since the app opened, so the Box is looked at too.
    private var leveledUp: Set<UUID> = []
    private var evolutionCheck = 0
    private var evolutionCheckScheduled = false
    private var isEvolving = false
    let cries = CryService()
    let cryPlayer = CryPlayer()
    /// Bumps when the partner Mega Evolves (rainbow burst on the Partner screen).
    @Published var megaFlashTick = 0
    /// A short-lived headline for the Partner screen (stone found, egg found…).
    @Published var news: GameNews?
    /// An egg that's ready to hatch (takes over the notch when it's opened).
    @Published var pendingHatch: Egg?
    /// A trainer who spotted you and wants to battle (takes over the notch when opened).
    @Published var challenge: TrainerChallenge?
    var trainerCancellables = Set<AnyCancellable>()
    /// A newer PokeNotch ("1.4.0"), and what a click on its line does (see UpdaterController).
    @Published var updateReady: String?
    var onUpdate: () -> Void = {}
    /// Typing EXP is on, but macOS isn't letting PokeNotch count keys (see KeyboardController).
    @Published var keyboardBlocked = false
    var onKeyboardBlocked: () -> Void = {}
    /// League Network news shown in the closed notch (one at a time, queued).
    @Published var leagueToast: LeagueToast?
    var leagueToastQueue: [LeagueToast] = []
    var leagueTickInFlight = false
    var worldsTickInFlight = false
    /// Pokémon whose real height is being fetched (so views asking at once don't repeat it).
    var heightsInFlight: Set<Int> = []
    /// Calendar events for today (set by the app; empty in tests).
    var meetingProvider: () -> [MeetingWindow] = { [] }

    init(context: ModelContext, repository: PokemonRepository = PokemonRepository(),
         extras: GameExtrasStore = GameExtrasStore(), defaults: UserDefaults = .standard) {
        self.context = context
        self.extras = extras
        self.defaults = defaults
        self.repository = repository
        self.xp = XPService(context: context)
        self.evolution = EvolutionService(repository: repository)
        self.encounters = EncounterService(repository: repository)
        xp.onLevelUp = { [weak self] in self?.pokemonLeveledUp($0) }
        refresh()
        pruneDuplicateEncountersOnce()
        refreshEncounter()
        liveTodayCharacters = todayActivitySnapshot()?.characterCount ?? 0
        // Encounters draw from every generation. (No pool-restriction UI yet; when
        // one is added, this force can be removed.)
        let settings = xp.gameSettings()
        if settings.maxGeneration < 9 {
            settings.maxGeneration = 9
            try? context.save()
        }
        startTrickleTimer()
        setUpPerks()
    }

    // MARK: - XP entry points (award + evolution check)

    /// Live per-keystroke UI update (Bongo Cat): bumps the running count + a tick
    /// the companion animates on. Does NOT persist — persistence is batched below.
    func registerLiveKeystrokes(_ count: Int) {
        guard count > 0 else { return }
        liveTodayCharacters += count
        keyTick &+= count
        lastKeystrokeAt = Date()
        noteCompanionInput(count)
        recordActivityForBreaks()
        comboTracker.record(count, at: Date().timeIntervalSinceReferenceDate)
    }

    /// Awards keyboard-character XP (batched) and checks for a resulting evolution,
    /// then reconciles the live count with the freshly-persisted value.
    func awardKeyboardCharacters(_ count: Int) {
        let outcome = xp.recordKeyboardCharacters(count)
        // Fighting combo: a burst of typing grants a bonus slice of the batch's XP.
        if currentTeamBonus().comboEnabled,
           comboTracker.isComboActive(now: Date().timeIntervalSinceReferenceDate),
           outcome.xpApplied > 0 {
            let comboBonus = max(1, Int(Double(outcome.xpApplied) * TypingComboTracker.comboReward))
            xp.award(comboBonus, source: .bonus, metadata: "combo")
        }
        handleAward(outcome)
        applyRaidDamage(chars: count, commits: 0)
        nurseryTick(characters: count)
        fillMegaGauge(characters: count)
        liveTodayCharacters = todayActivitySnapshot()?.characterCount ?? liveTodayCharacters
    }

    /// Current consecutive-day productivity streak (for display).
    func productivityStreak() -> Int { xp.streakDays() }

    // MARK: - Passive trickle (Poison)

    private func startTrickleTimer() {
        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.trickleTick() }
        }
        trickleTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    /// Once a minute, while a Poison synergy is active AND the user has typed recently,
    /// grant 1 XP — capped per day so it can't be farmed by idling.
    private func trickleTick() {
        perksTick()
        guard currentTeamBonus().trickleEnabled else { return }
        let now = Date()
        if let day = trickleDay, !Calendar.current.isDate(day, inSameDayAs: now) {
            trickleAwardedToday = 0
        }
        trickleDay = now
        guard trickleAwardedToday < Self.trickleDailyCap else { return }
        guard let last = lastKeystrokeAt, now.timeIntervalSince(last) < Self.trickleActiveWindow else { return }
        trickleAwardedToday += 1
        awardBonus(1, metadata: "poison-trickle")
    }

    /// Awards commit XP and checks for a resulting evolution.
    func awardCommitXP(metadata: String? = nil) {
        handleAward(xp.awardCommit(metadata: metadata))
        applyRaidDamage(chars: 0, commits: 1)
        fillMegaGauge(commits: 1)
        celebrateCommit()
    }

    /// Awards a generic bonus and checks for a resulting evolution.
    func awardBonus(_ amount: Int, metadata: String? = nil) {
        handleAward(xp.award(amount, source: .bonus, metadata: metadata))
    }

    private func handleAward(_ outcome: XPAwardOutcome) {
        if outcome.xpApplied > 0 { xpPulse &+= 1 }
        if outcome.didLevelUp {
            bondForLevelUp(levels: outcome.levelsGained)
            playPartnerCry(volume: 0.3)
            react(.joy)
        }
        autoClaimQuests()
        updateExpeditionProgress()
        objectWillChange.send()
        Task {
            await processEncounters()
            if outcome.didLevelUp {
                await checkEvolution()
                await checkLevelMilestone()
            }
        }
    }

    /// Level milestones (10/25/50/75/100) each grant one guaranteed reward encounter,
    /// with rarer rewards at higher milestones. Deduped via PlayerProgress.
    func checkLevelMilestone() async {
        guard let active = activePokemon() else { return }
        let progress = xp.playerProgress()
        guard let milestone = LevelMilestone.reward(level: active.level, lastAwarded: progress.lastLevelMilestone) else { return }
        progress.lastLevelMilestone = milestone.level
        prepareEncounterSinks()
        await encounters.spawnReward(tier: milestone.tier, settings: xp.gameSettings(), wild: wildProgress(), context: context)
        save()
        refreshEncounter()
        Log.pokemon.info("level milestone Lv.\(milestone.level, privacy: .public) → \(milestone.tier.label, privacy: .public) reward")
    }

    // MARK: - Encounters

    func pendingEncounters() -> [PendingEncounter] {
        let descriptor = FetchDescriptor<PendingEncounter>(sortBy: [SortDescriptor(\.createdAt)])
        return (try? context.fetch(descriptor)) ?? []
    }

    func refreshEncounter() {
        currentEncounter = pendingEncounters().first
        if let encounter = currentEncounter {
            markSeen(encounter.speciesID)
            ensureEncounterLevel(encounter)
        }
    }

    // MARK: - Wild levels

    /// What the wild level rules look at: your party's average level (as trainers
    /// and the League use it), your badges and whether you're a Champion anywhere.
    func wildProgress() -> WildProgress {
        let team = xp.teamMembers()
        let level = team.isEmpty
            ? (activePokemon()?.level ?? 1)
            : Int((Double(team.reduce(0) { $0 + $1.level }) / Double(team.count)).rounded())
        return WildProgress(teamLevel: level, badges: extras.state.badges.count,
                            isChampion: !extras.state.champions.isEmpty)
    }

    /// The level `encounter` is met at (nil until it has one: see ensureEncounterLevel).
    func encounterLevel(_ encounter: PendingEncounter) -> Int? {
        extras.state.encounterLevels[encounter.uuid.uuidString]
    }

    /// Gives a level to an encounter that has none: one queued before wild levels
    /// existed. It keeps its species, at its usual level or the lowest it can be met
    /// at, whichever is higher.
    func ensureEncounterLevel(_ encounter: PendingEncounter) {
        guard encounterLevel(encounter) == nil else { return }
        let kind: WildEncounterKind = PokemonPool.legendaryIDs.contains(encounter.speciesID) ? .legendary : .common
        let rolled = WildLevels.level(in: WildLevels.band(kind, progress: wildProgress()), roll: Double.random(in: 0..<1))
        let level = min(WildLevels.maxLevel, max(rolled, WildLevels.minimumLevel(encounter.speciesID)))
        extras.update { $0.encounterLevels[encounter.uuid.uuidString] = level }
    }

    /// Records an encounter's level (raid bosses, prizes).
    func setEncounterLevel(_ encounter: PendingEncounter, _ level: Int) {
        extras.update { $0.encounterLevels[encounter.uuid.uuidString] = min(100, max(1, level)) }
    }

    /// Forgets an encounter's level and note once it's caught or gone.
    func forgetEncounter(_ encounter: PendingEncounter) {
        let key = encounter.uuid.uuidString
        guard extras.state.encounterLevels[key] != nil || extras.state.encounterNotes[key] != nil else { return }
        extras.update {
            $0.encounterLevels[key] = nil
            $0.encounterNotes[key] = nil
        }
    }

    /// Where the encounter service sends each new encounter's note and level.
    func prepareEncounterSinks() {
        encounters.noteSink = { [weak self] id, note in
            self?.extras.update { $0.encounterNotes[id.uuidString] = note }
        }
        encounters.levelSink = { [weak self] id, level in
            self?.extras.update { $0.encounterLevels[id.uuidString] = level }
        }
    }

    /// Night, events, Mega types and (for commit encounters) your repo's language.
    func encounterContext(forCommits: Bool, now: Date = Date()) -> EncounterContext {
        var ctx = EncounterContext(timeOfDay: TimeOfDay.at(now), events: activeEvents(now: now))
        if let form = activeMegaForm(now: now) { ctx.megaTypes = form.types }
        if forCommits, let language = habitatLanguage() {
            ctx.habitatTypes = LanguageHabitat.types(for: language)
            ctx.habitatLabel = language
        }
        return ctx
    }

    func encounterNote(for encounter: PendingEncounter) -> String? {
        extras.state.encounterNotes[encounter.uuid.uuidString]
    }

    /// The events on right now, with only Pokémon from the generations you play.
    /// The day's outbreak is one you can already meet.
    func activeEvents(now: Date = Date()) -> [GameEvent] {
        let last = PokemonPool(maxGeneration: xp.gameSettings().maxGeneration).lastSpeciesID
        let level = WildLevels.band(.common, progress: wildProgress()).lowerBound
        return SeasonalEvents.active(on: now, outbreakLevel: level).compactMap { $0.limited(toLastSpecies: last) }
    }

    /// The Partner screen's line for each event that's on.
    func eventStatusLines(now: Date = Date()) -> [CompanionStatus] {
        activeEvents(now: now).map { CompanionStatus(icon: $0.icon, title: $0.detail) }
    }

    /// Registers a species as SEEN in the Pokédex.
    func markSeen(_ speciesID: Int) {
        guard speciesID > 0, !extras.state.seenSpecies.contains(speciesID) else { return }
        extras.update { $0.seenSpecies.insert(speciesID) }
    }

    /// Generates encounters for any productivity milestones just crossed.
    func processEncounters() async {
        prepareEncounterSinks()
        await encounters.processMilestones(progress: xp.playerProgress(),
                                           settings: xp.gameSettings(),
                                           wild: wildProgress(),
                                           teamBonus: xp.teamBonus(),
                                           context: context,
                                           flavor: encounterContext(forCommits: false),
                                           commitFlavor: encounterContext(forCommits: true))
        refreshEncounter()
    }

    /// Adds the current encounter to the Box at its level (resolving its sprite if the
    /// encounter was created offline), then removes the pending encounter.
    func addCurrentEncounterToBox() async {
        guard let encounter = currentEncounter else { return }
        isBusy = true
        defer { isBusy = false }

        var spritePath = encounter.spriteLocalPath
        var name = encounter.name
        var types = encounter.types
        var evolutionChainID = encounter.evolutionChainID
        // By pokemon id, so a regional form stays regional (offline placeholders
        // store the species id there).
        if spritePath == nil, let resolved = try? await repository.resolve(idOrName: String(encounter.pokemonID), shiny: encounter.isShiny) {
            spritePath = resolved.spriteLocalPath
            name = resolved.name
            types = resolved.types
            evolutionChainID = resolved.evolutionChainID
        }

        ensureEncounterLevel(encounter)
        let level = encounterLevel(encounter) ?? 1
        let mon = OwnedPokemon(
            pokemonID: encounter.pokemonID,
            speciesID: encounter.speciesID,
            name: name,
            level: level,
            totalXP: LevelService().cumulativeXP(toReach: level),
            isActive: false,
            isShiny: encounter.isShiny,
            spriteLocalPath: spritePath,
            evolutionChainID: evolutionChainID,
            types: types
        )
        context.insert(mon)
        if isRaidCatch(encounter) { extras.update { $0.raidCatchSpeciesID = nil } }
        forgetEncounter(encounter)
        context.delete(encounter)
        save()
        extras.update { state in
            state.caughtSpecies.insert(mon.speciesID)
            state.seenSpecies.insert(mon.speciesID)
            state.catchesToday += 1
            state.bond.affection[mon.uuid] = BondRules.caughtAffection
            state.log { $0.catches += 1 }
        }
        playCry(pokemonID: mon.pokemonID, volume: 0.35)
        autoClaimQuests()
        currentEncounter = nil
        refresh()
        refreshEncounter()
        findKeyItems()
        react(.joy, duration: PartnerReaction.longDuration)
    }

    /// Hides the current encounter for now; it stays pending and re-appears later.
    func dismissEncounter() {
        currentEncounter = nil
    }

    /// The player ran from the encounter: skip it for good (no capture attempt).
    func runFromEncounter() {
        // The Champion's legendary never runs away for good — it waits.
        if isChampionPrize(currentEncounter) { dismissEncounter(); return }
        encounterFled()
    }

    /// Runs from every queued wild encounter at once (reward encounters from
    /// expeditions/focus/quests are kept — those were earned).
    func runFromAllEncounters() {
        for encounter in pendingEncounters() where encounter.milestoneXP > 0 {
            forgetEncounter(encounter)
            context.delete(encounter)
        }
        if let current = currentEncounter, current.milestoneXP > 0 { currentEncounter = nil }
        save()
        refreshEncounter()
    }

    /// Number of encounters waiting (including the one on screen).
    var pendingEncounterCount: Int {
        (try? context.fetchCount(FetchDescriptor<PendingEncounter>())) ?? 0
    }

    /// One-time cleanup for stores hit by the old milestone race, which queued the
    /// same milestone many times (e.g. 29 encounters for commit #65). Keeps the oldest
    /// encounter per milestone; rewards (milestoneXP < 0) are left untouched.
    private func pruneDuplicateEncountersOnce() {
        let key = "poke.encounters.dedupedV2"
        guard !defaults.bool(forKey: key) else { return }
        var seen = Set<Int>()
        var removed = 0
        for encounter in pendingEncounters() where encounter.milestoneXP > 0 {
            if !seen.insert(encounter.milestoneXP).inserted {
                context.delete(encounter)
                removed += 1
            }
        }
        if removed > 0 { save() }
        defaults.set(true, forKey: key)
        Log.pokemon.info("pruned \(removed) duplicate encounters")
    }

    /// The Pokémon fled (ran out of capture attempts): remove it for good.
    func encounterFled() {
        if let encounter = currentEncounter {
            if isRaidCatch(encounter) { extras.update { $0.raidCatchSpeciesID = nil } }
            forgetEncounter(encounter)
            context.delete(encounter)
            save()
        }
        currentEncounter = nil
        refreshEncounter()
    }

    /// Catch chance for the current encounter, as a whole percent (incl. Steel bonus).
    func captureChancePercent() -> Int {
        Int((captureProbability() * 100).rounded())
    }

    /// Catch probability [0,1] for the current encounter, including the team's Steel
    /// capture bonus. The capture-flow view rolls against this so it controls the
    /// animation timing, then calls `addCurrentEncounterToBox()` only after a
    /// successful catch animation finishes.
    func captureProbability() -> Double {
        let base = CaptureService.probability(captureRate: currentEncounter?.captureRate ?? CaptureService.defaultCaptureRate)
        // A seasoned companion helps: +0.5% per level, capped at +20%.
        let levelBonus = min(0.20, 0.005 * Double(activePokemon()?.level ?? 0))
        if isChampionPrize(currentEncounter) { return 1 } // Master Ball
        let raidBonus = isRaidCatch(currentEncounter) ? GameStore.raidCatchBonus : 0
        return min(1.0, base + currentTeamBonus().captureBonus + levelBonus + raidBonus)
    }

    /// Total capture attempts for the current encounter (base + Fairy team buff).
    func captureAttempts() -> Int {
        if isChampionPrize(currentEncounter) { return 1 }
        if isRaidCatch(currentEncounter) { return max(1, extras.state.raidCatchBalls) }
        return CaptureFlowView.baseAttempts + currentTeamBonus().captureAttemptsBonus
    }

    /// The ball thrown at the current encounter: the Champion's legendary gets the
    /// Master Ball, a beaten raid boss Premier Balls, everything else Poké Balls.
    func captureBallStyle() -> PokeballStyle {
        if isChampionPrize(currentEncounter) { return .master }
        if isRaidCatch(currentEncounter) { return .premier }
        return .poke
    }

    func encounterWobbles(caught: Bool) -> Int {
        CaptureService.wobbles(captureRate: currentEncounter?.captureRate ?? CaptureService.defaultCaptureRate, caught: caught)
    }

    /// Debug: spawn a wild encounter immediately (for testing the capture flow).
    func debugSpawnEncounter() async {
        isBusy = true
        defer { isBusy = false }
        prepareEncounterSinks()
        await encounters.spawnNow(settings: xp.gameSettings(), wild: wildProgress(), context: context)
        save()
        refreshEncounter()
    }

    #if DEBUG
    /// Debug: switches an owned Pokémon between its usual look and a hidden one
    /// (HiddenForms: Amped ⇄ Low Key Toxtricity). Same species; level, EXP and
    /// everything else stay. `form` is the variety's slug or the species id.
    @discardableResult
    func debugSetForm(pokemon id: UUID, form: String) async -> Bool {
        guard let mon = everyOwned().first(where: { $0.uuid == id }),
              HiddenForms.isForm(form, of: mon.speciesID) || form == String(mon.speciesID),
              let resolved = try? await repository.resolve(idOrName: form, shiny: mon.isShiny),
              resolved.speciesID == mon.speciesID, let sprite = resolved.spriteLocalPath,
              !mon.isDeleted, mon.modelContext != nil else { return false }
        mon.pokemonID = resolved.pokemonID
        mon.name = resolved.name
        mon.spriteLocalPath = sprite
        mon.typesRaw = resolved.types.joined(separator: ",")
        save()
        refresh()
        objectWillChange.send()
        Log.pokemon.info("debug: \(mon.name, privacy: .public) is now \(form, privacy: .public)")
        return true
    }
    #endif

    // MARK: - Evolution

    /// Looks for everyone who can evolve: the partner and the team, plus anyone in the
    /// Box who gained a level. They're offered one at a time.
    func checkEvolution() async {
        guard !isEvolving else { return } // it checks again when it's done
        evolutionCheck &+= 1
        let check = evolutionCheck
        let subjects = evolutionSubjects()
        var ready: [ReadyEvolution] = []
        for (subject, affection) in subjects where !putOff(subject.id, level: subject.level) {
            let outlook = await evolution.outlook(for: subject, affection: affection)
            // A newer check is on it, with the newest levels.
            guard check == evolutionCheck, !isEvolving else { return }
            deferredEvolutions[subject.id] = nil
            if !outlook.ready.isEmpty {
                ready.append(ReadyEvolution(id: subject.id, level: subject.level, outlook: outlook))
            }
        }
        // Someone may have been put off while we looked.
        evolutionQueue = ready.filter { !putOff($0.id, level: $0.level) }
        showNextEvolution()
    }

    /// Someone gained a level: check soon, once for everyone who gained one together.
    func pokemonLeveledUp(_ mon: OwnedPokemon) {
        leveledUp.insert(mon.uuid)
        guard !AppRuntime.isRunningTests, !evolutionCheckScheduled else { return }
        evolutionCheckScheduled = true
        Task { [weak self] in
            self?.evolutionCheckScheduled = false
            await self?.checkEvolution()
        }
    }

    /// Who to look at, in order: the one on the screen, the partner, the team, the Box.
    private func evolutionSubjects() -> [(EvolutionSubject, affection: Int)] {
        let owned = allOwned()
        let shown = pendingEvolution == nil ? [] : owned.filter { $0.uuid == evolvingPokemonID }
        let box = owned.filter { leveledUp.contains($0.uuid) }
        var seen: Set<UUID> = []
        return (shown + owned.filter(\.isActive) + teamMembers() + box)
            .filter { seen.insert($0.uuid).inserted }
            .map { (EvolutionSubject($0), affection(of: $0)) }
    }

    /// Whether you said "Later" to it at this level (it's offered again at the next one).
    private func putOff(_ id: UUID, level: Int) -> Bool {
        extras.state.evolutionLater[id.uuidString] == level
    }

    /// Puts the first one waiting on the screen, keeping the branch you had picked.
    private func showNextEvolution() {
        let owned = Set(allOwned().map(\.uuid))
        evolutionQueue.removeAll { !owned.contains($0.id) }
        guard let next = evolutionQueue.first else { return clearEvolutionScreen() }
        let picked = next.id == evolvingPokemonID ? next.outlook.ready.first { $0 == pendingEvolution } : nil
        evolvingPokemonID = next.id
        evolutionChoices = next.outlook.ready
        evolutionWait = next.outlook.wait
        pendingEvolution = picked ?? next.outlook.ready.first
    }

    private func clearEvolutionScreen() {
        pendingEvolution = nil
        evolvingPokemonID = nil
        evolutionChoices = []
        evolutionWait = nil
    }

    /// Forgets everyone waiting (a new game, or another save).
    func forgetEvolutions() {
        evolutionCheck &+= 1
        evolutionQueue = []
        leveledUp = []
        deferredEvolutions = [:]
        clearEvolutionScreen()
    }

    /// The Pokémon on the evolution screen.
    func evolvingPokemon() -> OwnedPokemon? {
        guard let id = evolvingPokemonID else { return activePokemon() }
        return allOwned().first { $0.uuid == id }
    }

    /// The evolution `mon` was ready for when you said "Later" (nil for anyone else).
    func deferredEvolution(for mon: OwnedPokemon) -> EvolutionCandidate? { deferredEvolutions[mon.uuid] }

    /// A new partner (or the app just opened): "Later" doesn't count for it anymore.
    func offerPartnerEvolution() async {
        if let partner = activePokemonID { extras.update { $0.evolutionLater[partner.uuidString] = nil } }
        await checkEvolution()
    }

    /// "Evolve" from the League: re-checks the partner (a night-only evolution may
    /// have passed) and, if it still qualifies, brings the evolution screen back.
    func resumeEvolution() async {
        if let partner = activePokemonID, evolvingPokemonID != partner {
            clearEvolutionScreen()
        }
        await offerPartnerEvolution()
    }

    /// Picks which branch to evolve into (Eevee & co.).
    func chooseEvolution(_ candidate: EvolutionCandidate) {
        guard evolutionChoices.contains(candidate) else { return }
        pendingEvolution = candidate
    }

    /// Confirms the pending evolution (user tapped "Evolve").
    func confirmEvolution() async {
        guard !isEvolving, let candidate = pendingEvolution, let mon = evolvingPokemon() else { return }
        isEvolving = true
        isBusy = true
        let evolved = await evolution.evolve(mon, to: candidate, in: context)
        isBusy = false
        isEvolving = false
        // No internet to look the new form up: the screen stays, so you can try again.
        guard evolved else { return await checkEvolution() }
        registerInDex(mon.speciesID)
        markSeen(mon.speciesID)
        // Like in the games, its next evolution waits for another level.
        let next = mon.level < LevelService().maxLevel ? mon.level : nil
        extras.update { $0.evolutionLater[mon.uuid.uuidString] = next }
        deferredEvolutions[mon.uuid] = nil
        evolutionQueue.removeAll { $0.id == mon.uuid }
        showNextEvolution()
        playCry(pokemonID: mon.pokemonID, volume: 0.4)
        refresh()
        react(.joy, duration: PartnerReaction.longDuration)
        await checkEvolution()
    }

    /// Dismisses the pending evolution (user tapped "Later"). It comes back when that
    /// Pokémon gains a level or becomes your partner, or right away from the League's
    /// "Evolve". The next one waiting takes the screen.
    func dismissEvolution() {
        if let candidate = pendingEvolution, let mon = evolvingPokemon() {
            deferredEvolutions[mon.uuid] = candidate
            extras.update { $0.evolutionLater[mon.uuid.uuidString] = mon.level }
            evolutionQueue.removeAll { $0.id == mon.uuid }
        }
        showNextEvolution()
    }

    // MARK: - Queries

    /// Everyone you have. A Pokémon fused inside another is away (see `everyOwned`).
    func allOwned() -> [OwnedPokemon] {
        let everyone = everyOwned()
        let bag = extras.state.bag
        guard !bag.fusions.isEmpty else { return everyone }
        let hosts = Dictionary(everyone.map { ($0.uuid.uuidString, $0.pokemonID) }, uniquingKeysWith: { a, _ in a })
        let stored = bag.stored(hosts: hosts)
        return everyone.filter { !stored.contains($0.uuid.uuidString) || $0.isActive || $0.inTeam }
    }

    /// Everyone in the save, the ones inside a fusion included (backups, new game).
    func everyOwned() -> [OwnedPokemon] {
        let descriptor = FetchDescriptor<OwnedPokemon>(sortBy: [SortDescriptor(\.acquiredAt)])
        return (try? context.fetch(descriptor)) ?? []
    }

    /// Owned Pokémon in National Dex order (ties: shiny first, then highest level,
    /// then oldest catch) — the Box's display order.
    func ownedInDexOrder() -> [OwnedPokemon] {
        allOwned().sorted { a, b in
            if a.speciesID != b.speciesID { return a.speciesID < b.speciesID }
            if a.isShiny != b.isShiny { return a.isShiny }
            if a.level != b.level { return a.level > b.level }
            return a.acquiredAt < b.acquiredAt
        }
    }

    func activePokemon() -> OwnedPokemon? {
        let descriptor = FetchDescriptor<OwnedPokemon>(predicate: #Predicate { $0.isActive })
        return (try? context.fetch(descriptor))?.first
    }

    /// Read-only fetch of today's activity (does NOT create a row) — safe to call
    /// from a SwiftUI body.
    func todayActivitySnapshot(now: Date = Date()) -> DailyActivity? {
        let day = Calendar.current.startOfDay(for: now)
        let descriptor = FetchDescriptor<DailyActivity>(predicate: #Predicate { $0.date == day })
        return (try? context.fetch(descriptor))?.first
    }

    func refresh() {
        let owned = allOwned()
        needsStarter = owned.isEmpty
        activePokemonID = owned.first(where: { $0.isActive })?.uuid
    }

    // MARK: - Starter

    /// Resolves (and caches) a starter's sprite for the picker. Nil offline.
    func starterSpritePath(id: Int) async -> String? {
        (try? await repository.resolve(idOrName: String(id), shiny: false))?.spriteLocalPath
    }

    func chooseStarter(_ option: StarterOption) async {
        guard !isBusy, needsStarter else { return }
        isBusy = true
        defer { isBusy = false }

        do {
            let resolved = try await repository.resolve(idOrName: String(option.id), shiny: false)
            let mon = insertOwned(from: resolved, active: true)
            registerInDex(mon.speciesID)
            activate(mon)
            Log.pokemon.info("starter chosen: \(option.name, privacy: .public)")
        } catch {
            // Offline / API failure: still create the companion so the user isn't stuck.
            Log.pokemon.error("starter resolve failed, using placeholder: \(error.localizedDescription, privacy: .public)")
            let mon = OwnedPokemon(pokemonID: option.id, speciesID: option.speciesID,
                                   name: option.name, isActive: true)
            context.insert(mon)
            activate(mon)
        }
        refresh()
    }

    // MARK: - Companion selection

    /// Why a Pokémon can't become your partner right now (nil if it can). The partner
    /// is always on the team, so one coming from the Box has to fit the team's rules.
    func partnerBlockReason(_ mon: OwnedPokemon) -> String? { teamAddBlockReason(mon) }

    /// Makes a Pokémon your partner. One that isn't on the team joins it, so it's
    /// refused (false) when the team is full or already has its one legendary.
    @discardableResult
    func setActive(_ mon: OwnedPokemon) -> Bool {
        guard partnerBlockReason(mon) == nil else { return false }
        let changed = !mon.isActive
        activate(mon)
        refresh()
        // The new partner greets you.
        if changed { react(.heart) }
        return true
    }

    func toggleFavorite(_ mon: OwnedPokemon) {
        mon.favorite.toggle()
        save()
        objectWillChange.send()
    }

    // MARK: - Team

    /// Team in the player's chosen order (members not yet placed go last, oldest first).
    func teamMembers() -> [OwnedPokemon] {
        let order = extras.state.teamOrder
        let rank = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        return xp.teamMembers().sorted { a, b in
            switch (rank[a.uuid], rank[b.uuid]) {
            case let (x?, y?): return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.acquiredAt < b.acquiredAt
            }
        }
    }

    /// Moves a team member to another member's position (drag & drop reorder).
    func moveTeamMember(_ id: UUID, to targetID: UUID) {
        guard id != targetID else { return }
        var ids = teamMembers().map(\.uuid)
        guard let from = ids.firstIndex(of: id), let to = ids.firstIndex(of: targetID) else { return }
        ids.remove(at: from)
        ids.insert(id, at: to)
        extras.update { $0.teamOrder = ids }
        objectWillChange.send()
    }

    var teamCount: Int { xp.teamMembers().count }
    var isTeamFull: Bool { teamCount >= TeamBonusCalculator.maxTeamSize }
    func currentTeamBonus() -> TeamBonus { xp.teamBonus() }

    /// Combined level of the whole team — a visible "power" score.
    func teamPower() -> Int { teamMembers().reduce(0) { $0 + $1.level } }

    /// Whether a Pokémon is legendary/mythical (only one may be on the team at a time).
    func isLegendary(_ mon: OwnedPokemon) -> Bool {
        PokemonPool.legendaryIDs.contains(mon.speciesID)
    }

    var teamLegendaryCount: Int { xp.teamMembers().filter { isLegendary($0) }.count }
    var teamHasLegendary: Bool { teamLegendaryCount >= TeamBonusCalculator.maxLegendaries }

    /// Active type synergies (2+ members of a type) for the current team.
    func teamSynergies() -> [TeamSynergy] {
        let snapshots = teamMembers().map {
            TeamMemberSnapshot(level: $0.level, types: $0.types, isLegendary: isLegendary($0))
        }
        return TeamBonusCalculator.synergies(team: snapshots)
    }

    /// Why a Pokémon can't currently be added to the team (nil if it can). Drives UI hints.
    func teamAddBlockReason(_ mon: OwnedPokemon) -> String? {
        if mon.inTeam { return nil }
        return teamAddBlockReason(mon, teamFull: isTeamFull, hasLegendary: teamHasLegendary)
    }

    /// The same check over a team that was already read: a grid asks about the team
    /// once per render, not once per cell.
    func teamAddBlockReason(_ mon: OwnedPokemon, teamFull: Bool, hasLegendary: Bool) -> String? {
        if mon.inTeam { return nil }
        if teamFull { return "Team full: take one out first" }
        if isLegendary(mon), hasLegendary { return "Only one legendary allowed" }
        return nil
    }

    // MARK: - Prestige (max level)

    /// Whether this Pokémon can prestige (has hit the level cap).
    func canPrestige(_ mon: OwnedPokemon) -> Bool { mon.level >= LevelService().maxLevel }

    /// Prestiges a max-level Pokémon: resets it to Lv.1 and adds a permanent star.
    /// Each star across all owned Pokémon adds a small account-wide XP bonus.
    @discardableResult
    func prestige(_ mon: OwnedPokemon) -> Bool {
        guard canPrestige(mon) else { return false }
        mon.prestige += 1
        mon.level = 1
        mon.currentXP = 0
        save()
        objectWillChange.send()
        Log.pokemon.info("prestige: \(mon.name, privacy: .public) → prestige \(mon.prestige)")
        return true
    }

    /// Total prestige stars across all owned Pokémon.
    func totalPrestigeStars() -> Int { everyOwned().reduce(0) { $0 + $1.prestige } }

    /// Adds/removes a Pokémon from the team. The active companion is always in the
    /// team and can't be removed; nor can a Pokémon that's away on an expedition.
    /// At most one legendary may be on the team.
    @discardableResult
    func setInTeam(_ mon: OwnedPokemon, _ inTeam: Bool) -> Bool {
        if inTeam {
            guard !mon.inTeam, !isTeamFull else { return false }
            // Enforce the single-legendary rule.
            if isLegendary(mon), teamHasLegendary { return false }
            mon.inTeam = true
        } else {
            guard !mon.isActive, mon.expeditionID == nil else { return false }
            mon.inTeam = false
        }
        save()
        objectWillChange.send()
        return true
    }

    // MARK: - Expeditions

    /// The single in-flight expedition, if any (PokeNotch runs one at a time).
    func activeExpedition() -> Expedition? {
        (try? context.fetch(FetchDescriptor<Expedition>()))?.first
    }

    /// The Pokémon currently away on the active expedition, in team order.
    func expeditionMembers() -> [OwnedPokemon] {
        guard let ids = activeExpedition()?.memberIDs, !ids.isEmpty else { return [] }
        let set = Set(ids)
        return allOwned().filter { set.contains($0.uuid) }
    }

    /// Live status of the active expedition (progress vs. goal, time left, outcome).
    func expeditionStatus(now: Date = Date()) -> ExpeditionStatus? {
        guard let exp = activeExpedition() else { return nil }
        let progress = xp.playerProgress()
        let current = exp.goalKind == .commits ? progress.lifetimeCommits : progress.lifetimeCharacters
        let start = exp.goalKind == .commits ? exp.startCommits : exp.startCharacters
        return ExpeditionEvaluator.status(
            goalAmount: exp.goalAmount, startCount: start, currentCount: current,
            completedAt: exp.completedAt, startedAt: exp.startedAt, timeLimit: exp.timeLimit, now: now
        )
    }

    var hasActiveExpedition: Bool { activeExpedition() != nil }

    /// Whether `type` can be sent right now: no expedition running, enough available
    /// (not-away) team members, and a high enough average team level for its tier.
    func canStartExpedition(_ type: ExpeditionType) -> Bool {
        expeditionBlockReason(type) == nil
    }

    /// Average level across the current team (0 if empty).
    func teamAverageLevel() -> Int {
        let members = teamMembers()
        guard !members.isEmpty else { return 0 }
        return members.reduce(0) { $0 + $1.level } / members.count
    }

    /// Why `type` can't be started right now (nil if it can) — drives UI hints.
    func expeditionBlockReason(_ type: ExpeditionType) -> String? {
        if hasActiveExpedition { return "Expedition already in progress" }
        let available = teamMembers().filter { $0.expeditionID == nil }
        if available.count < type.requiredMembers { return "Need \(type.requiredMembers) team members" }
        if teamAverageLevel() < type.tier.minAvgLevel { return "Need avg Lv. \(type.tier.minAvgLevel)+" }
        return nil
    }

    /// Sends the first `requiredMembers` available team members on `type`.
    @discardableResult
    func startExpedition(_ type: ExpeditionType) -> Bool {
        guard canStartExpedition(type) else { return false }
        let members = Array(teamMembers().filter { $0.expeditionID == nil }.prefix(type.requiredMembers))
        guard members.count == type.requiredMembers else { return false }

        let progress = xp.playerProgress()
        // Ice synergy shortens the expedition timer.
        let speedup = min(0.9, currentTeamBonus().expeditionSpeedup)
        let timeLimit = type.timeLimit * (1 - speedup)
        let expedition = Expedition(
            typeID: type.id, name: type.name, tier: type.tier.rawValue,
            goalKind: type.goalKind.rawValue, goalAmount: type.goalAmount, timeLimit: timeLimit,
            startCommits: progress.lifetimeCommits, startCharacters: progress.lifetimeCharacters,
            memberIDs: members.map(\.uuid)
        )
        context.insert(expedition)
        for member in members { member.expeditionID = expedition.id }
        save()
        objectWillChange.send()
        Log.pokemon.info("expedition started: \(type.name, privacy: .public) [\(type.tier.label, privacy: .public)]")
        return true
    }

    /// Marks the active expedition complete the moment its goal is met within time.
    private func updateExpeditionProgress() {
        guard let exp = activeExpedition(), exp.completedAt == nil,
              let status = expeditionStatus(), status.isComplete else { return }
        exp.completedAt = Date()
        save()
    }

    /// True when the active expedition succeeded and its reward can be claimed.
    var expeditionReadyToClaim: Bool { expeditionStatus()?.isComplete == true }

    /// Claims a finished expedition: on success grants each member reward XP and spawns
    /// a tier-appropriate encounter; on failure the members simply return empty-handed.
    /// Either way the members are freed and the expedition is cleared.
    func claimExpedition() async {
        guard let exp = activeExpedition(), let status = expeditionStatus() else { return }
        // Only claimable once resolved (succeeded, or failed after expiring).
        guard status.isComplete || status.isFailed else { return }
        isBusy = true
        defer { isBusy = false }

        let members = expeditionMembers()
        if status.isComplete {
            let reward = exp.tier.rewardXP
            for member in members { xp.grant(xp: reward, to: member) }
            prepareEncounterSinks()
            await encounters.spawnReward(tier: exp.tier, settings: xp.gameSettings(), wild: wildProgress(), context: context)
            Log.pokemon.info("expedition success: \(exp.name, privacy: .public) reward tier \(exp.tier.label, privacy: .public)")
        } else {
            Log.pokemon.info("expedition failed: \(exp.name, privacy: .public)")
        }

        for member in members { member.expeditionID = nil }
        context.delete(exp)
        save()
        refresh()
        refreshEncounter()
        objectWillChange.send()
    }

    /// Recalls the active expedition early (no reward). Members return home.
    func cancelExpedition() {
        guard let exp = activeExpedition() else { return }
        for member in expeditionMembers() { member.expeditionID = nil }
        context.delete(exp)
        save()
        refresh()
        objectWillChange.send()
        Log.pokemon.info("expedition recalled: \(exp.name, privacy: .public)")
    }

    // MARK: - Insertion

    @discardableResult
    func insertOwned(from r: ResolvedPokemon, active: Bool, level: Int = 1) -> OwnedPokemon {
        let mon = OwnedPokemon(
            pokemonID: r.pokemonID,
            speciesID: r.speciesID,
            name: r.name,
            level: level,
            isActive: active,
            isShiny: r.isShiny,
            spriteLocalPath: r.spriteLocalPath,
            evolutionChainID: r.evolutionChainID,
            currentEvolutionStage: 0,
            types: r.types
        )
        context.insert(mon)
        save()
        return mon
    }

    /// Re-reads the live counters from the store (after a save import).
    func resyncLiveCounters() {
        liveTodayCharacters = todayActivitySnapshot()?.characterCount ?? 0
        keyTick = 0
    }

    // MARK: - Internals

    /// Starts a new game: wipes the Pokémon and all progress, so you choose a starter
    /// again. The game you had is backed up first; without that copy nothing is wiped
    /// and this returns false. Keeps what isn't game progress: GameSettings, the
    /// Pokétch and PokéDock, and which commits already paid (so they don't pay again).
    /// The caller flips `hasCompletedOnboarding` to replay onboarding.
    @discardableResult
    func resetAccount(now: Date = Date()) -> Bool {
        if !allOwned().isEmpty {
            guard writeAutomaticBackup(reason: "before-new-game", now: now) != nil else { return false }
        }
        for mon in everyOwned() { context.delete(mon) }
        for encounter in pendingEncounters() { context.delete(encounter) }
        for progress in (try? context.fetch(FetchDescriptor<PlayerProgress>())) ?? [] { context.delete(progress) }
        for day in (try? context.fetch(FetchDescriptor<DailyActivity>())) ?? [] { context.delete(day) }
        for expedition in (try? context.fetch(FetchDescriptor<Expedition>())) ?? [] { context.delete(expedition) }
        save()

        extras.replace(with: extras.state.newGame())
        fightLog.remove()
        battle = nil
        raidHit = nil
        breakTracker = BreakTracker()
        restedUntil = nil
        liveTodayCharacters = 0
        keyTick = 0
        currentEncounter = nil
        forgetEvolutions()
        refresh()
        refreshEncounter()
        objectWillChange.send()
        Log.pokemon.info("account reset")
        return true
    }

    private func activate(_ mon: OwnedPokemon) {
        for other in allOwned() where other.isActive && other.uuid != mon.uuid {
            other.isActive = false
        }
        mon.isActive = true
        mon.inTeam = true // the active companion is always part of the team
        xp.playerProgress().currentActivePokemonID = mon.uuid
        save()
    }

    func save() {
        do {
            try context.save()
        } catch {
            Log.pokemon.error("save failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
