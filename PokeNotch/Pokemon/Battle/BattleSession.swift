//
//  BattleSession.swift
//  PokeNotch
//
//  Drives one trainer battle on screen: steps the pure BattleEngine and narrates
//  each event like the DS games ("The foe's Onix used Rock Throw!", "A critical
//  hit!", "It's super effective!"), with the hit Pokémon blinking, HP bars draining,
//  status tags, faints and send-outs. The battle plays itself; the player can switch
//  Pokémon ("Pokémon"), fast-forward ("Skip") or run.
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

    let id = UUID()
    let gym: Gym
    private(set) var engine: BattleEngine

    @Published private(set) var phase: Phase = .intro
    @Published private(set) var shownIndex: [BattleSide: Int] = [.player: 0, .opponent: 0]
    /// Displayed HP fraction per combatant id (animated separately from the engine).
    @Published private(set) var displayHP: [String: Double] = [:]
    /// Status tag per combatant id (follows the narration, not the engine).
    @Published private(set) var displayStatus: [String: MajorStatus] = [:]
    @Published private(set) var lunge: BattleSide?
    @Published private(set) var hitSide: BattleSide?
    /// The side whose Pokémon is blinking after a hit (hidden on the "off" frames).
    @Published private(set) var blinkHidden: BattleSide?
    @Published private(set) var hitColor: Color = .white
    @Published private(set) var burstTicks: [BattleSide: Int] = [.player: 0, .opponent: 0]
    /// The last hit was a critical hit (bigger burst).
    @Published private(set) var burstCritical = false
    /// Bumps on the side that Mega Evolves (drives the rainbow burst).
    @Published private(set) var megaTicks: [BattleSide: Int] = [.player: 0, .opponent: 0]
    @Published private(set) var fainting: BattleSide?
    /// Sides whose Pokémon is out of sight (flying up high, underground…).
    @Published private(set) var offField: Set<BattleSide> = []
    @Published private(set) var message = ""
    /// Post-battle dialog pages (game-style), and which page hands over the badge.
    @Published private(set) var outcome = GymBattleOutcome(pages: [], badgePage: nil)
    /// Party slot the player asked to switch to (happens at the start of the next turn).
    @Published private(set) var pendingSwitch: Int?
    /// The player picks who comes out next (after a faint or U-turn).
    @Published private(set) var choosingReplacement = false
    /// When the pick falls back to the next Pokémon in order.
    @Published private(set) var replacementDeadline: Date?
    /// The side whose Pokémon is being called back into its ball.
    @Published private(set) var recalling: BattleSide?

    /// Applies rewards when the battle ends; returns the dialog to show.
    var onFinish: ((Bool) -> GymBattleOutcome)?

    /// Seconds to pick the next Pokémon after a faint before the next in order goes.
    static let replacementWindow: TimeInterval = 8

    /// Knockouts by each of your Pokémon (by team index), for the fight record.
    private(set) var knockouts: [Int: Int] = [:]
    private var lastAttacker: Int?

    private var runTask: Task<Void, Never>?
    private var replacementChoice: Int?
    private var skipRequested = false
    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// Extra intro lines before "You are challenged by…" (League entrances).
    private let intro: [String]

    /// League battle (Elite Four / Champion)? Drives the special arena look.
    var isLeague: Bool { gym.title != "Gym Leader" && !gym.isTower }
    var isChampion: Bool { gym.title == "Champion" }

    /// "Gym Leader Roark", "Elite Four Aaron", "Ace Trainer Rex"…
    private var trainer: String { gym.title.isEmpty ? gym.leader : "\(gym.title) \(gym.leader)" }

    init(gym: Gym, player: [Combatant], opponent: [Combatant], seed: UInt64,
         opponentVariety: Double = BattleEngine.secondChoiceChance, intro: [String] = []) {
        self.gym = gym
        self.intro = intro
        self.engine = BattleEngine(player: player, opponent: opponent, seed: seed, opponentVariety: opponentVariety)
        for c in player + opponent {
            displayHP[c.id] = c.hpFraction
            if let status = c.status { displayStatus[c.id] = status }
        }
    }

    func active(_ side: BattleSide) -> Combatant? {
        let team = engine.team(side)
        let index = shownIndex[side] ?? 0
        return team.indices.contains(index) ? team[index] : nil
    }

    func team(_ side: BattleSide) -> [Combatant] { engine.team(side) }

    // MARK: Player input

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

    /// Why switching is off right now (bound, trapped, or mid-Outrage/recharge).
    var switchBlockedReason: String? {
        guard phase == .fighting, !choosingReplacement, engine.playerSwitchBlock != nil else { return nil }
        return "\(engine.active(.player).name) can't be switched out!"
    }

    /// "Pokémon" menu pick: after a faint it's sent out right away; otherwise it's
    /// queued and swaps in at the start of the next turn (tap it again to cancel).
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
            // Long enough to type it out and read it.
            await pause(max(1900, 1000 + line.count * 34))
        }
        message = "You are challenged by \(trainer)!"
        await pause(1500)
        if let o = active(.opponent) { message = "\(trainer) sent out \(o.name)!" }
        await pause(1000)
        if let p = active(.player) { message = "Go! \(p.name)!" }
        await pause(900)
        phase = .fighting

        while !engine.isOver, !Task.isCancelled {
            if skipRequested {
                tally(engine.runToEnd())
                syncAfterSkip()
                break
            }
            if engine.awaitingPlayerReplacement {
                let pick = await chooseReplacement()
                guard !Task.isCancelled else { return }
                let events = pick.map { engine.sendReplacement($0) } ?? engine.step()
                tally(events)
                for event in events { await animate(event) }
                continue
            }
            let events = engine.step(playerSwitch: pendingSwitch)
            tally(events)
            if events.contains(where: { if case .recall(.player, _) = $0 { true } else { false } }) {
                pendingSwitch = nil
            }
            for event in events { await animate(event) }
            // Drop a queued switch that can no longer happen (it's out already, or trapped).
            if let queued = pendingSwitch, !engine.awaitingPlayerReplacement, !engine.canSwitch(to: queued) {
                pendingSwitch = nil
            }
        }
        guard !Task.isCancelled else { return }
        finish(won: engine.winner == .player)
    }

    /// After a faint (or U-turn): a queued switch goes in right away; otherwise the
    /// party menu opens and waits for a pick (the next in order goes after a while).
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

    /// A foe's faint counts for whoever of yours hit it last.
    private func tally(_ events: [BattleEvent]) {
        for event in events {
            switch event {
            case let .attack(side: .player, attacker: index, target: _, move: _, damage: _, effectiveness: _, critical: _, hp: _):
                lastAttacker = index
            case .faint(side: .opponent, index: _):
                if let lastAttacker { knockouts[lastAttacker, default: 0] += 1 }
            default: break
            }
        }
    }

    private func syncAfterSkip() {
        for side in [BattleSide.player, .opponent] {
            for c in engine.team(side) {
                displayHP[c.id] = c.hpFraction
                displayStatus[c.id] = c.status
            }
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
        blinkHidden = nil
        recalling = nil
        offField = []
    }

    private func finish(won: Bool) {
        guard phase != .finished(won: won) else { return }
        pendingSwitch = nil
        choosingReplacement = false
        replacementDeadline = nil
        outcome = onFinish?(won) ?? GymBattleOutcome(pages: [], badgePage: nil)
        onFinish = nil
        message = won ? "You defeated \(trainer)!" : "You're out of usable Pokémon!"
        withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { phase = .finished(won: won) }
    }

    // MARK: Narration

    /// "Sceptile" / "The foe's Onix" (lowercase "the" mid-sentence).
    private func who(_ side: BattleSide, _ index: Int, start: Bool = true) -> String {
        let team = engine.team(side)
        let name = team.indices.contains(index) ? team[index].name : "?"
        guard side == .opponent else { return name }
        return (start ? "The foe's " : "the foe's ") + name
    }

    private func setHP(_ side: BattleSide, _ index: Int, _ fraction: Double) {
        let team = engine.team(side)
        guard team.indices.contains(index) else { return }
        withAnimation(.linear(duration: 0.5)) { displayHP[team[index].id] = fraction }
    }

    private func setStatus(_ side: BattleSide, _ index: Int, _ status: MajorStatus?) {
        let team = engine.team(side)
        guard team.indices.contains(index) else { return }
        displayStatus[team[index].id] = status
    }

    /// The hit Pokémon blinks a few times, like the games.
    private func blink(_ side: BattleSide) async {
        for _ in 0..<3 {
            blinkHidden = side
            await pause(70)
            blinkHidden = nil
            await pause(70)
        }
    }

    private func say(_ text: String, _ ms: Int = 1000) async {
        message = text
        await pause(ms)
    }

    private func animate(_ event: BattleEvent) async {
        switch event {
        case let .useMove(side, index, move):
            if offField.contains(side) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { _ = offField.remove(side) }
            }
            await say("\(who(side, index)) used \(move.displayName)!", 650)

        case let .attack(side, _, target, move, _, _, critical, hp):
            withAnimation(.easeOut(duration: 0.14)) { lunge = side }
            await pause(170)
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { lunge = nil }
            let targetSide = side.other
            hitColor = TypePalette.color(move.type)
            burstCritical = critical
            burstTicks[targetSide, default: 0] &+= 1
            hitSide = targetSide
            await blink(targetSide)
            hitSide = nil
            setHP(targetSide, target, hp)
            await pause(550)
            if critical { await say("A critical hit!", 850) }

        case let .multiHit(count):
            await say("Hit \(count) time(s)!", 900)

        case let .effective(multiplier):
            await say(multiplier > 1 ? "It's super effective!" : "It's not very effective…", 950)

        case let .noEffect(side, index):
            await say("It doesn't affect \(who(side, index, start: false))…", 1100)

        case let .miss(side, index):
            await say("\(who(side, index))'s attack missed!", 1100)

        case let .avoided(side, index):
            await say("\(who(side, index)) avoided the attack!", 1100)

        case .failed:
            await say("But it failed!", 1100)

        case let .cantMove(side, index, reason):
            if offField.contains(side) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { _ = offField.remove(side) }
            }
            let name = who(side, index)
            let text = switch reason {
            case .paralysis: "\(name) is paralyzed! It can't move!"
            case .frozen: "\(name) is frozen solid!"
            case .flinch: "\(name) flinched and couldn't move!"
            case .recharge: "\(name) must recharge!"
            }
            await say(text, 1150)

        case let .thawed(side, index):
            setStatus(side, index, nil)
            await say("\(who(side, index)) thawed out!")

        case let .status(side, index, status):
            setStatus(side, index, status)
            hitColor = TypePalette.color(status.colorType)
            burstCritical = false
            burstTicks[side, default: 0] &+= 1
            let name = who(side, index)
            let text = switch status {
            case .burn: "\(name) was burned!"
            case .paralysis: "\(name) is paralyzed! It may be unable to move!"
            case .poison: "\(name) was poisoned!"
            case .badPoison: "\(name) was badly poisoned!"
            case .freeze: "\(name) was frozen solid!"
            }
            await say(text, 1250)

        case let .statusDamage(side, index, status, hp):
            message = status == .burn ? "\(who(side, index)) is hurt by its burn!" : "\(who(side, index)) is hurt by poison!"
            hitColor = TypePalette.color(status.colorType)
            burstCritical = false
            burstTicks[side, default: 0] &+= 1
            setHP(side, index, hp)
            await pause(1100)

        case let .stat(side, index, stat, stages):
            let change = switch stages {
            case 3...: "rose drastically!"
            case 2: "sharply rose!"
            case 1: "rose!"
            case -1: "fell!"
            case -2: "harshly fell!"
            default: "severely fell!"
            }
            await say("\(who(side, index))'s \(stat.displayName) \(change)")

        case let .statsReset(side, index):
            await say("\(who(side, index))'s stat changes were removed!")

        case let .recoil(side, index, hp):
            message = "\(who(side, index)) is damaged by the recoil!"
            setHP(side, index, hp)
            await pause(1050)

        case let .drain(side, index, target, hp):
            message = "\(who(side.other, target)) had its energy drained!"
            setHP(side, index, hp)
            await pause(1050)

        case let .selfDamage(side, index, hp):
            setHP(side, index, hp)
            await pause(600)

        case let .crash(side, index, hp):
            message = "\(who(side, index)) kept going and crashed!"
            await blink(side)
            setHP(side, index, hp)
            await pause(1000)

        case let .confused(side, index, fatigue):
            await say(fatigue ? "\(who(side, index)) became confused due to fatigue!" : "\(who(side, index)) became confused!")

        case let .isConfused(side, index):
            await say("\(who(side, index)) is confused!", 900)

        case let .confusionHit(side, index, hp):
            message = "It hurt itself in its confusion!"
            await blink(side)
            setHP(side, index, hp)
            await pause(1000)

        case let .confusionEnded(side, index):
            await say("\(who(side, index)) snapped out of its confusion!")

        case let .charging(side, index, move):
            let name = who(side, index)
            let text = switch move.id {
            case "solar-beam", "solar-blade": "\(name) absorbed light!"
            case "sky-attack": "\(name) became cloaked in a harsh light!"
            case "fly": "\(name) flew up high!"
            case "dig": "\(name) burrowed its way under the ground!"
            case "bounce": "\(name) sprang up!"
            case "phantom-force", "shadow-force": "\(name) vanished instantly!"
            case "meteor-beam": "\(name) is overflowing with space power!"
            case "freeze-shock": "\(name) became cloaked in a freezing light!"
            case "ice-burn": "\(name) became cloaked in freezing air!"
            default: "\(name) is charging up!"
            }
            if case .charge(true, _) = move.rules.special {
                withAnimation(.easeIn(duration: 0.3)) { _ = offField.insert(side) }
            }
            await say(text, 1150)

        case let .bound(side, index, move):
            await say(move.id == "fire-spin" ? "\(who(side, index)) was trapped in the vortex!"
                                             : "\(who(side, index)) was trapped by \(move.displayName)!")

        case let .boundDamage(side, index, move, hp):
            message = "\(who(side, index)) is hurt by \(move.displayName)!"
            setHP(side, index, hp)
            await pause(1050)

        case let .boundEnded(side, index, move):
            await say("\(who(side, index)) was freed from \(move.displayName)!")

        case let .trapped(side, index):
            await say("\(who(side, index)) can no longer escape!")

        case let .faint(side, index):
            message = "\(who(side, index)) fainted!"
            offField.remove(side)
            withAnimation(.easeIn(duration: 0.45)) { fainting = side }
            await pause(1100)

        case let .recall(side, index):
            let name = engine.team(side)[index].name
            message = side == .player ? "\(name), come back!" : "\(trainer) withdrew \(name)!"
            offField.remove(side)
            withAnimation(.easeIn(duration: 0.35)) { recalling = side }
            await pause(700)

        case let .switchIn(side, index):
            withAnimation(.spring(response: 0.45, dampingFraction: 0.65)) {
                fainting = nil
                recalling = nil
                shownIndex[side] = index
            }
            let name = engine.team(side)[index].name
            await say(side == .player ? "Go! \(name)!" : "\(trainer) sent out \(name)!", 900)

        case let .dragged(side, index):
            withAnimation(.spring(response: 0.45, dampingFraction: 0.65)) {
                fainting = nil
                recalling = nil
                shownIndex[side] = index
            }
            await say("\(who(side, index)) was dragged out!")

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
