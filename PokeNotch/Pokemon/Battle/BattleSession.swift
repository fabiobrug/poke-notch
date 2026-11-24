//
//  BattleSession.swift
//  PokeNotch
//
//  Drives one gym battle on screen: steps the pure BattleEngine and turns each
//  event into animation state (lunge, hit flash, HP drain, floating damage, faint,
//  send-out). Typing charges a special attack the player can unleash.
//

import Combine
import SwiftUI

/// What happens after a gym battle, as in-game dialog pages.
struct GymBattleOutcome: Equatable {
    var pages: [String]
    /// The page where the badge is handed over (shows the badge ceremony).
    var badgePage: Int?
    /// Show the League trophy instead of the badge (Champion).
    var trophy = false
}

@MainActor
final class BattleSession: ObservableObject, Identifiable {
    enum Phase: Equatable { case intro, fighting, finished(won: Bool) }

    struct FloatText: Equatable, Identifiable {
        let id: Int
        let side: BattleSide
        let text: String
        let color: Color
    }

    let id = UUID()
    let gym: Gym
    private(set) var engine: BattleEngine

    @Published private(set) var phase: Phase = .intro
    @Published private(set) var shownIndex: [BattleSide: Int] = [.player: 0, .opponent: 0]
    /// Displayed HP fraction per combatant id (animated separately from the engine).
    @Published private(set) var displayHP: [String: Double] = [:]
    @Published private(set) var lunge: BattleSide?
    @Published private(set) var hitSide: BattleSide?
    @Published private(set) var hitColor: Color = .white
    @Published private(set) var burstTicks: [BattleSide: Int] = [.player: 0, .opponent: 0]
    @Published private(set) var burstSpecial = false
    /// Bumps on the side that Mega Evolves (drives the rainbow burst).
    @Published private(set) var megaTicks: [BattleSide: Int] = [.player: 0, .opponent: 0]
    @Published private(set) var floatText: FloatText?
    @Published private(set) var fainting: BattleSide?
    @Published private(set) var message = ""
    @Published private(set) var charge: Double = 0
    @Published private(set) var specialArmed = false
    /// Post-battle dialog pages (game-style), and which page hands over the badge.
    @Published private(set) var outcome = GymBattleOutcome(pages: [], badgePage: nil)
    /// Party slot the player asked to switch to (happens on their next turn).
    @Published private(set) var pendingSwitch: Int?
    /// The player's Pokémon fainted: the party menu is open to pick the next one.
    @Published private(set) var choosingReplacement = false
    /// When the pick falls back to the next Pokémon in order.
    @Published private(set) var replacementDeadline: Date?
    /// The side whose Pokémon is being called back into its ball.
    @Published private(set) var recalling: BattleSide?

    /// Applies rewards when the battle ends; returns the dialog to show.
    var onFinish: ((Bool) -> GymBattleOutcome)?

    static let keystrokesPerSpecial = 35.0
    /// Seconds to pick the next Pokémon after a faint before the next in order goes.
    static let replacementWindow: TimeInterval = 8

    private var runTask: Task<Void, Never>?
    private var replacementChoice: Int?
    private var skipRequested = false
    private var floatCounter = 0
    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// Extra intro lines before "X would like to battle!" (League entrances).
    private let intro: [String]

    /// League battle (Elite Four / Champion)? Drives the special arena look.
    var isLeague: Bool { gym.title != "Gym Leader" && !gym.isTower }
    var isChampion: Bool { gym.title == "Champion" }

    init(gym: Gym, player: [Combatant], opponent: [Combatant], seed: UInt64,
         opponentVariety: Double = BattleEngine.secondChoiceChance, intro: [String] = []) {
        self.gym = gym
        self.intro = intro
        self.engine = BattleEngine(player: player, opponent: opponent, seed: seed, opponentVariety: opponentVariety)
        for c in player + opponent { displayHP[c.id] = 1 }
    }

    func active(_ side: BattleSide) -> Combatant? {
        let team = engine.team(side)
        let index = shownIndex[side] ?? 0
        return team.indices.contains(index) ? team[index] : nil
    }

    func team(_ side: BattleSide) -> [Combatant] { engine.team(side) }

    // MARK: Player input

    func addCharge(keystrokes: Int) {
        guard phase == .fighting, !specialArmed, keystrokes > 0 else { return }
        withAnimation(.easeOut(duration: 0.2)) {
            charge = min(1, charge + Double(keystrokes) / Self.keystrokesPerSpecial)
        }
    }

    func armSpecial() {
        guard phase == .fighting, charge >= 1, !specialArmed else { return }
        specialArmed = true
        charge = 0
        message = "Focus Blast is ready!"
    }

    /// Party slot on screen for the player (lags the engine while events animate).
    var shownPlayerIndex: Int { shownIndex[.player] ?? 0 }

    /// Can the player pick this party member now (switch, or the pick after a faint)?
    func canSwitch(to index: Int) -> Bool {
        guard phase == .fighting else { return false }
        if choosingReplacement { return engine.canSwitch(to: index) }
        return index != shownPlayerIndex && engine.canSwitch(to: index)
    }

    /// Any healthy party member left to switch to?
    var hasSwitchTarget: Bool { engine.team(.player).indices.contains { canSwitch(to: $0) } }

    /// "Pokémon" menu pick: after a faint it's sent out right away; otherwise it's
    /// queued and swaps in on the player's next turn (tap it again to cancel).
    func requestSwitch(to index: Int) {
        guard phase == .fighting else { return }
        if choosingReplacement {
            guard engine.canSwitch(to: index) else { return }
            replacementChoice = index
            choosingReplacement = false
            return
        }
        if pendingSwitch == index {
            pendingSwitch = nil
            return
        }
        guard canSwitch(to: index) else { return }
        pendingSwitch = index
        message = "\(engine.team(.player)[index].name) will go in on your next turn."
    }

    func cancelSwitch() { pendingSwitch = nil }

    func skip() { skipRequested = true }

    func forfeit() {
        guard phase != .finished(won: true), phase != .finished(won: false) else { return }
        runTask?.cancel()
        choosingReplacement = false
        finish(won: false)
        message = "You ran from the battle."
    }

    func cancel() { runTask?.cancel() }

    // MARK: Loop

    func start() {
        runTask = Task { await loop() }
    }

    private func pause(_ ms: Int) async {
        guard !skipRequested else { return }
        try? await Task.sleep(for: .milliseconds(reduceMotion ? ms / 2 : ms))
    }

    private func loop() async {
        for line in intro {
            message = line
            await pause(1900)
        }
        message = "\(gym.title) \(gym.leader) would like to battle!"
        await pause(1300)
        if let o = active(.opponent) { message = "\(gym.leader) sent out \(o.name)!" }
        await pause(900)
        if let p = active(.player) { message = "Go, \(p.name)!" }
        await pause(800)
        phase = .fighting

        while !engine.isOver, !Task.isCancelled {
            if skipRequested {
                _ = engine.runToEnd()
                syncAfterSkip()
                break
            }
            if engine.awaitingPlayerReplacement {
                let pick = await chooseReplacement()
                guard !Task.isCancelled else { return }
                let events = pick.map { engine.sendReplacement($0) } ?? engine.step()
                for event in events { await animate(event) }
                continue
            }
            let events = engine.step(playerSpecial: specialArmed, playerSwitch: pendingSwitch)
            if events.contains(where: { if case .recall(.player, _) = $0 { true } else { false } }) {
                pendingSwitch = nil
            }
            for event in events { await animate(event) }
            // Drop a queued switch that can no longer happen (e.g. it's already out).
            if let queued = pendingSwitch, !engine.canSwitch(to: queued) {
                pendingSwitch = nil
            }
        }
        guard !Task.isCancelled else { return }
        finish(won: engine.winner == .player)
    }

    /// After a faint: a queued switch goes in right away; otherwise the party menu
    /// opens and waits for a pick (falls back to the next in order after a while).
    private func chooseReplacement() async -> Int? {
        if let queued = pendingSwitch, engine.canSwitch(to: queued) {
            pendingSwitch = nil
            return queued
        }
        pendingSwitch = nil
        guard !skipRequested else { return nil }
        replacementChoice = nil
        message = "Choose the Pokémon to send out next!"
        let deadline = Date().addingTimeInterval(Self.replacementWindow)
        replacementDeadline = deadline
        choosingReplacement = true
        while choosingReplacement, !skipRequested, !Task.isCancelled, Date() < deadline {
            try? await Task.sleep(for: .milliseconds(100))
        }
        choosingReplacement = false
        replacementDeadline = nil
        return replacementChoice
    }

    private func syncAfterSkip() {
        for side in [BattleSide.player, .opponent] {
            for c in engine.team(side) { displayHP[c.id] = c.hpFraction }
            shownIndex[side] = engine.activeIndex(side)
        }
        // The loser's last Pokémon stays down, as if the faint had played out.
        if let winner = engine.winner {
            fainting = winner.other
        } else {
            fainting = nil
        }
        lunge = nil
        hitSide = nil
        recalling = nil
    }

    private func finish(won: Bool) {
        guard phase != .finished(won: won) else { return }
        specialArmed = false
        pendingSwitch = nil
        choosingReplacement = false
        replacementDeadline = nil
        charge = 0
        outcome = onFinish?(won) ?? GymBattleOutcome(pages: [], badgePage: nil)
        onFinish = nil
        message = won ? "You defeated \(gym.title) \(gym.leader)!" : "You're out of usable Pokémon!"
        withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { phase = .finished(won: won) }
    }

    private func animate(_ event: BattleEvent) async {
        switch event {
        case let .attack(side, attacker, target, move, damage, effectiveness, critical, special):
            if special { specialArmed = false }
            let name = engine.team(side)[attacker].name
            message = special ? "\(name) used \(move.displayName) — FOCUS BLAST!" : "\(name) used \(move.displayName)!"
            withAnimation(.easeOut(duration: 0.14)) { lunge = side }
            await pause(170)
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { lunge = nil }

            let targetSide = side.other
            let targetCombatant = engine.team(targetSide)[target]
            hitColor = TypePalette.color(move.type)
            burstSpecial = special
            burstTicks[targetSide, default: 0] &+= 1
            hitSide = targetSide
            floatCounter += 1
            let label = effectiveness == 0 ? "No effect" : "-\(damage)"
            floatText = FloatText(id: floatCounter, side: targetSide, text: label,
                                  color: special ? PokeColors.lilac : (effectiveness > 1 ? .orange : .white))
            withAnimation(.easeOut(duration: 0.5)) { displayHP[targetCombatant.id] = targetCombatant.hpFraction }
            await pause(260)
            hitSide = nil

            var notes: [String] = []
            if critical { notes.append("A critical hit!") }
            if effectiveness >= 2 { notes.append("It's super effective!") }
            else if effectiveness == 0 { notes.append("It doesn't affect \(targetCombatant.name)…") }
            else if effectiveness < 1 { notes.append("It's not very effective…") }
            if !notes.isEmpty {
                await pause(250)
                message = notes.joined(separator: " ")
            }
            await pause(650)

        case let .faint(side, index):
            message = "\(engine.team(side)[index].name) fainted!"
            withAnimation(.easeIn(duration: 0.45)) { fainting = side }
            await pause(750)

        case let .recall(side, index):
            let name = engine.team(side)[index].name
            message = side == .player ? "\(name), come back!" : "\(gym.leader) withdrew \(name)!"
            withAnimation(.easeIn(duration: 0.35)) { recalling = side }
            await pause(650)

        case let .switchIn(side, index):
            withAnimation(.spring(response: 0.45, dampingFraction: 0.65)) {
                fainting = nil
                recalling = nil
                shownIndex[side] = index
            }
            let name = engine.team(side)[index].name
            message = side == .player ? "Go, \(name)!" : "\(gym.leader) sent out \(name)!"
            await pause(800)

        case let .megaEvolve(side, _, from, into):
            message = side == .player
                ? "\(from) is reacting to your Mega Ring!"
                : "\(gym.leader)'s \(from) is reacting to the Key Stone!"
            await pause(1100)
            withAnimation(.easeOut(duration: 0.6)) { megaTicks[side, default: 0] &+= 1 }
            await pause(500)
            message = "\(from) has Mega Evolved into \(into)!"
            await pause(1200)

        case .victory:
            break
        }
    }
}
