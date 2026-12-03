//
//  GameStore+Companion.swift
//  PokeNotch
//
//  The partner's life: its mood (driven by your typing, commits, the clock and
//  meetings), friendship (affection grows with time together, petting, levels,
//  candy and battles) and its cry.
//

import Combine
import Foundation
import os

extension GameStore {

    // MARK: - Mood

    /// What the partner is doing right now.
    func companionActivity(now: Date = Date()) -> CompanionActivity {
        let mon = activePokemon()
        return CompanionMoodEngine.activity(clock: companionClock, now: now, timeOfDay: TimeOfDay.at(now),
                                            nocturnal: CompanionMoodEngine.isNocturnal(types: mon?.types ?? []),
                                            inMeeting: inMeeting, musicPlaying: isMusicPlaying)
    }

    /// Typing reached the partner (called per keystroke batch from the tap).
    func noteCompanionInput(_ count: Int, now: Date = Date()) {
        let wasResting = companionActivity(now: now).isResting
        if companionClock.recordInput(count, at: now, wasResting: wasResting) {
            hopTick &+= 1
        }
    }

    /// A commit landed: the partner hops for joy.
    func celebrateCommit(now: Date = Date()) {
        companionClock.celebrate(at: now)
        hopTick &+= 1
    }

    /// Seconds since the user last typed (nil = not since launch).
    func secondsSinceInput(now: Date = Date()) -> TimeInterval? {
        companionClock.lastInputAt.map { now.timeIntervalSince($0) }
    }

    // MARK: - Friendship

    func affection(of mon: OwnedPokemon) -> Int {
        extras.state.bond.affection[mon.uuid] ?? BondRules.legacyAffection(level: mon.level)
    }

    func affection(uuid: UUID, level: Int) -> Int {
        extras.state.bond.affection[uuid] ?? BondRules.legacyAffection(level: level)
    }

    /// Adds friendship (clamped). Returns the new value.
    @discardableResult
    func addAffection(_ amount: Int, to mon: OwnedPokemon) -> Int {
        let before = affection(of: mon)
        let value = BondRules.clamp(before + amount)
        extras.update { $0.bond.affection[mon.uuid] = value }
        if before < BondRules.maxAffection, value >= BondRules.maxAffection { bondStoneCheck(mon) }
        objectWillChange.send()
        return value
    }

    func setAffection(_ value: Int, for uuid: UUID) {
        extras.update { $0.bond.affection[uuid] = BondRules.clamp(value) }
    }

    /// The player pets the partner. The first few pets each day deepen the bond;
    /// it always reacts — with its cry and a bubble that depends on how close you are.
    /// Returns true when the pet counted toward friendship.
    @discardableResult
    func pet(now: Date = Date(), roll: Double = .random(in: 0..<1)) -> Bool {
        guard let mon = activePokemon() else { return false }
        let resting = companionActivity(now: now).isResting
        hopTick &+= 1
        let today = DayKey.string(for: now)
        var counted = false
        extras.update { state in
            if state.bond.petDay != today {
                state.bond.petDay = today
                state.bond.petsToday = 0
            }
            if state.bond.petsToday < BondRules.petsCountedPerDay {
                state.bond.petsToday += 1
                counted = true
            }
        }
        if counted { addAffection(BondRules.petGain, to: mon) }
        playCry(pokemonID: activeMegaForm(now: now)?.pokemonID ?? mon.pokemonID, volume: 0.3, clicked: true)
        react(resting ? .sleep : ReactionRules.petEmote(affection: affection(of: mon), roll: roll), now: now)
        return counted
    }

    // MARK: - Emotion bubbles

    /// Pops an emotion bubble over the partner (wherever it's on screen).
    func react(_ kind: EmoteKind, duration: TimeInterval = PartnerReaction.defaultDuration, now: Date = Date()) {
        reactionSerial &+= 1
        partnerReaction = PartnerReaction(kind: kind, at: now, duration: duration, serial: reactionSerial)
    }

    /// The bubble a team member answers with when you pick it in the party.
    func greetingEmote(for mon: OwnedPokemon, roll: Double = .random(in: 0..<1)) -> EmoteKind {
        ReactionRules.petEmote(affection: affection(of: mon), roll: roll)
    }

    var petsLeftToday: Int {
        let state = extras.state.bond
        guard state.petDay == DayKey.string(for: Date()) else { return BondRules.petsCountedPerDay }
        return max(0, BondRules.petsCountedPerDay - state.petsToday)
    }

    /// Every minute: an ACTIVE minute together (you typed in the last 5 minutes)
    /// counts toward +1 friendship every 10 minutes, capped per day.
    func bondTick(now: Date = Date()) {
        guard let mon = activePokemon(),
              let idle = secondsSinceInput(now: now), idle < 5 * 60 else { return }
        let today = DayKey.string(for: now)
        var gain = false
        extras.update { state in
            if state.bond.timeGainDay != today {
                state.bond.timeGainDay = today
                state.bond.timeGainToday = 0
            }
            state.bond.partnerMinutes += 1
            if state.bond.partnerMinutes >= BondRules.minutesPerTimeGain {
                state.bond.partnerMinutes = 0
                if state.bond.timeGainToday < BondRules.timeGainCapPerDay {
                    state.bond.timeGainToday += 1
                    gain = true
                }
            }
        }
        if gain { addAffection(1, to: mon) }
    }

    /// Level-ups bring you closer (partner only).
    func bondForLevelUp(levels: Int) {
        guard levels > 0, let mon = activePokemon() else { return }
        addAffection(min(BondRules.levelUpGainCapPerAward, BondRules.levelUpGain * levels), to: mon)
    }

    // MARK: - Cries

    /// Plays a Pokémon's cry (respects the Sound setting; silent in tests).
    /// `clicked`: you clicked that Pokémon, so it answers every time.
    func playCry(pokemonID: Int, volume: Float = 0.35, clicked: Bool = false) {
        cryPlayer.onRequest?(pokemonID)
        guard !AppRuntime.isRunningTests, xp.gameSettings().soundEnabled else { return }
        let service = cries
        Task { [weak self] in
            guard let url = await service.localCry(pokemonID: pokemonID) else { return }
            self?.cryPlayer.play(url, volume: volume, clicked: clicked)
        }
    }

    func playPartnerCry(volume: Float = 0.35) {
        guard let mon = activePokemon() else { return }
        playCry(pokemonID: mon.pokemonID, volume: volume)
    }

    // MARK: - Status line

    /// The partner's mood in the games' voice (nil when nothing special).
    func moodLine(now: Date = Date()) -> CompanionStatus? {
        guard let mon = activePokemon() else { return nil }
        let name = mon.displayName
        switch companionActivity(now: now) {
        case .sleeping:
            return CompanionStatus(icon: "moon.zzz.fill", title: "\(name) is fast asleep… Type something to wake it up.")
        case .napping:
            return CompanionStatus(icon: "zzz", title: "\(name) dozed off while you were away.")
        case .running:
            return CompanionStatus(icon: "hare.fill", title: "\(name) is running alongside your typing!")
        case .busy:
            return CompanionStatus(icon: "person.2.wave.2.fill", title: "\(name) is waiting quietly until your meeting ends.")
        case .waking:
            return CompanionStatus(icon: "exclamationmark", title: "\(name) woke up! It's happy you're back.")
        case .celebrating:
            return CompanionStatus(icon: "arrow.triangle.branch", title: "\(name) jumped for joy at your commit!")
        case .dancing:
            return CompanionStatus(icon: "music.note", title: "\(name) is dancing to your music!")
        case .idle, .typing:
            if TimeOfDay.at(now).isNight, !CompanionMoodEngine.isNocturnal(types: mon.types),
               let idle = secondsSinceInput(now: now), idle < 60 {
                return CompanionStatus(icon: "moon.stars.fill", title: "It's getting late… \(name) is trying hard to stay awake with you.")
            }
            return nil
        }
    }
}
