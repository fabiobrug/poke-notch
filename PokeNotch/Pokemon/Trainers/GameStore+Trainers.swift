//
//  GameStore+Trainers.swift
//  PokeNotch
//
//  You as a trainer (your look, your card) and the random trainer battles: while
//  you work, a trainer of your level spots you and waits in the notch. Battle them
//  for Exp. and a prize — an Exp.-boosting item, an Egg or a big Exp. payout.
//  Rules in TrainerRules.swift.
//

import Combine
import Foundation
import os

/// A trainer waiting for you (or battling you right now). In memory only: if the
/// app quits, they wander off.
struct TrainerChallenge: Identifiable, Equatable {
    enum Phase: Equatable { case waiting, fighting }

    let id = UUID()
    let challenger: TrainerChallenger
    let spritePath: String?
    let offeredAt: Date
    var phase: Phase = .waiting

    var expiresAt: Date { offeredAt.addingTimeInterval(TrainerChallengeRules.waitLimit) }
}

extension GameStore {

    // MARK: - You

    var trainer: TrainerState { extras.state.trainer }

    /// Your name on the card (your GitHub username, like the Trainer Card export).
    var trainerName: String {
        let name = xp.gameSettings().githubUsername
        return name.isEmpty ? "Trainer" : name
    }

    /// Your look; Red until you choose one.
    var trainerSpriteID: String { trainer.spriteID.isEmpty ? "red" : trainer.spriteID }
    var hasChosenTrainer: Bool { !trainer.spriteID.isEmpty }

    /// The looks you can pick (some are yours alone, by GitHub username).
    var trainerLooks: [PlayerCharacter] {
        TrainerArt.characters(forUser: xp.gameSettings().githubUsername)
    }

    func chooseTrainer(_ id: String) {
        guard TrainerArt.isValidID(id) else { return }
        extras.update { $0.trainer.spriteID = id }
        objectWillChange.send()
        Task { _ = await TrainerArt.ensure(id) }
    }

    // MARK: - Items (temporary multipliers)

    func activeBoosts(now: Date = Date()) -> [TimedBoost] {
        TrainerBoosts.active(trainer.boosts, now: now).sorted { $0.until < $1.until }
    }

    func boostBonus(_ kind: TrainerBoostKind, now: Date = Date()) -> Double {
        TrainerBoosts.bonus(kind, in: trainer.boosts, now: now)
    }

    func grantBoost(_ kind: TrainerBoostKind, now: Date = Date()) {
        extras.update { $0.trainer.boosts = TrainerBoosts.granting(kind, to: $0.trainer.boosts, now: now) }
        objectWillChange.send()
    }

    // MARK: - Setup

    /// Called once at launch (from the perks setup).
    func setUpTrainers() {
        // When a challenge battle's screen closes, the trainer leaves.
        $battle
            .sink { [weak self] session in
                guard let self, session == nil, self.challenge?.phase == .fighting else { return }
                self.challenge = nil
            }
            .store(in: &trainerCancellables)
        // Drop items that ran out (keeps the save small).
        let now = Date()
        if trainer.boosts.contains(where: { $0.until <= now }) {
            extras.update { $0.trainer.boosts = TrainerBoosts.active($0.trainer.boosts, now: now) }
        }
        Task { _ = await TrainerArt.ensure(trainerSpriteID) }
    }

    // MARK: - Random challenges

    /// Once a minute (perks tick): a trainer who waited too long leaves; otherwise
    /// roll for a new one while you're working.
    func challengeTick(now: Date = Date(), roll: Double = Double.random(in: 0..<1)) {
        if let waiting = challenge, waiting.phase == .waiting, now >= waiting.expiresAt {
            challenge = nil
            announce("\(waiting.challenger.title) got tired of waiting and left.", icon: "figure.walk", for: 300, now: now)
        }
        let today = DayKey.string(for: now)
        let offersToday = trainer.offerDay == today ? trainer.offersToday : 0
        guard challenge == nil, battle == nil, !isBusy, activePokemon() != nil,
              TrainerChallengeRules.shouldOffer(now: now, lastKeystrokeAt: lastKeystrokeAt,
                                                lastOfferAt: trainer.lastOfferAt,
                                                offersToday: offersToday, roll: roll) else { return }
        Task { await offerChallenge(now: now) }
    }

    /// Your three for a trainer battle: the partner leads, then the party in order.
    func challengeLineup() -> [OwnedPokemon] {
        let team = teamMembers()
        let partner = activePokemon()
        let ordered = (partner.map { [$0] } ?? []) + team.filter { $0.uuid != partner?.uuid }
        return Array(ordered.prefix(3))
    }

    /// A trainer spots you. `seed` makes it reproducible (tests).
    func offerChallenge(now: Date = Date(), seed: UInt64 = UInt64.random(in: 1...UInt64.max)) async {
        guard challenge == nil, battle == nil else { return }
        let lineup = challengeLineup()
        guard !lineup.isEmpty else { return }
        let level = Int((Double(lineup.reduce(0) { $0 + $1.level }) / Double(lineup.count)).rounded())
        let pool = PokemonPool(maxGeneration: xp.gameSettings().maxGeneration)
        let challenger = TrainerChallengeRules.challenger(playerLevel: level, lastSpeciesID: pool.lastSpeciesID, seed: seed)

        let today = DayKey.string(for: now)
        extras.update {
            if $0.trainer.offerDay != today {
                $0.trainer.offerDay = today
                $0.trainer.offersToday = 0
            }
            $0.trainer.offersToday += 1
            $0.trainer.lastOfferAt = now
        }
        let sprite = await TrainerArt.ensure(challenger.trainerClass.sprite)
        guard challenge == nil, battle == nil else { return }
        challenge = TrainerChallenge(challenger: challenger, spritePath: sprite, offeredAt: now)
        Log.pokemon.info("trainer challenge: \(challenger.title, privacy: .public) Lv\(challenger.level)")
    }

    /// "Not now": the trainer walks off.
    func declineChallenge() {
        guard challenge?.phase == .waiting else { return }
        challenge = nil
    }

    func startChallengeBattle() async {
        guard var current = challenge, current.phase == .waiting, battle == nil else { return }
        let lineup = challengeLineup()
        guard !lineup.isEmpty else { return }
        isBusy = true
        defer { isBusy = false }
        let challenger = current.challenger

        var players: [Combatant] = []
        for mon in lineup {
            let base = await baseStats(pokemonID: mon.pokemonID)
            let moves = await battleMoves(for: mon)
            let mega = await battleMegaTransform(for: mon, level: mon.level)
            players.append(Combatant(id: mon.uuid.uuidString, name: mon.displayName, types: mon.types, level: mon.level,
                                     stats: BattleStats.compute(base: base, level: mon.level, prestige: mon.prestige),
                                     spritePath: mon.spriteLocalPath, moves: moves, mega: mega))
        }
        let training = challenger.trainerClass.strong ? 0.05 : 0
        var opponents: [Combatant] = []
        for (i, foe) in challenger.team.enumerated() {
            let resolved = try? await repository.resolve(idOrName: String(foe.speciesID), shiny: false)
            let pokemonID = resolved?.pokemonID ?? foe.speciesID
            let types = resolved?.types ?? ["normal"]
            let base = await baseStats(pokemonID: pokemonID)
            let moves = await moveset(pokemonID: pokemonID, level: foe.level, types: types)
            opponents.append(Combatant(id: "trainer-\(current.id)-\(i)", name: resolved?.name ?? "#\(foe.speciesID)",
                                       types: types, level: foe.level,
                                       stats: BattleStats.compute(base: base, level: foe.level, training: training),
                                       spritePath: resolved?.spriteLocalPath, moves: moves))
        }
        // The trainer may have left (or another battle started) while we loaded.
        guard challenge?.id == current.id, battle == nil, !players.isEmpty, !opponents.isEmpty else { return }
        extras.update { $0.seenSpecies.formUnion(challenger.team.map(\.speciesID)) }

        let gym = Gym(region: .kanto, leader: challenger.name, type: "normal", badge: "", aceLevel: 0,
                      roster: challenger.team.map(\.speciesID), title: challenger.trainerClass.title,
                      fixedLevel: challenger.level, isTower: true, scenery: BattleScenery.routeArt)
        let session = BattleSession(gym: gym, player: players, opponent: opponents,
                                    seed: UInt64(Date().timeIntervalSince1970 * 1000),
                                    opponentVariety: challenger.trainerClass.strong ? 0.15 : 0.35)
        let fighters = players.map(\.id)
        session.onFinish = { [weak self] won in
            self?.finishChallengeBattle(challenger, won: won, fighters: fighters)
                ?? GymBattleOutcome(pages: [], badgePage: nil)
        }
        current.phase = .fighting
        challenge = current
        battle = session
        session.start()
    }

    /// Pays out the battle and returns the closing dialog pages.
    func finishChallengeBattle(_ challenger: TrainerChallenger, won: Bool, fighters: [String],
                               now: Date = Date()) -> GymBattleOutcome {
        let ids = Set(fighters)
        let fought = allOwned().filter { ids.contains($0.uuid.uuidString) }
        guard won else {
            let xpEach = challenger.level * TrainerChallengeRules.lossXPPerLevel
            for mon in fought { xp.grant(xp: xpEach, to: mon) }
            extras.update { $0.trainer.lost += 1 }
            objectWillChange.send()
            return GymBattleOutcome(pages: [
                "You're out of usable Pokémon!",
                "\(challenger.name): \(challenger.trainerClass.victory)",
                "Your team gained \(xpEach) Exp. Points each.",
            ], badgePage: nil)
        }

        let xpEach = challenger.level * TrainerChallengeRules.winXPPerLevel
        for mon in fought {
            xp.grant(xp: xpEach, to: mon)
            addAffection(BondRules.battleWinGain, to: mon)
        }
        extras.update {
            $0.trainer.defeated += 1
            $0.log { $0.battlesWon += 1 }
        }
        var pages = [
            "\(challenger.name): \(challenger.trainerClass.defeat)",
            "Your team gained \(xpEach) Exp. Points each!",
        ]
        pages += awardPrize(challenger, now: now)
        pages += keyItemGift(from: challenger)
        objectWillChange.send()
        Task { await checkEvolution() }
        return GymBattleOutcome(pages: pages, badgePage: nil)
    }

    private func awardPrize(_ challenger: TrainerChallenger, now: Date) -> [String] {
        let who = challenger.title
        func item(_ kind: TrainerBoostKind) -> [String] {
            grantBoost(kind, now: now)
            let minutes = Int(kind.duration / 60)
            return ["\(who) gave you a \(kind.itemName)!",
                    "\(kind.effect) for \(minutes) minutes!"]
        }
        switch challenger.prize {
        case .exp:
            let bonus = challenger.level * TrainerChallengeRules.prizeXPPerLevel
            for mon in teamMembers() { xp.grant(xp: bonus, to: mon) }
            return ["\(who) gave you a bag of Exp. Candy!",
                    "Your whole party gained \(bonus) Exp. Points!"]
        case let .boost(kind):
            return item(kind)
        case .egg:
            let species = challenger.team.first?.speciesID ?? 1
            if giveEgg(species: species, origin: "trainer") {
                return ["\(who) gave you an Egg!",
                        "Keep typing — every key you press helps it hatch."]
            }
            return ["Your party can't carry any more Eggs…"] + item(.xSpeed)
        }
    }
}
