//
//  RaidView.swift
//  PokeNotch
//
//  Raid tab: pick a boss by difficulty, then wear it down with real work — every
//  keyboard flush and commit lands as a hit from your team. Shield at 50% (only
//  commits break it), enrage at 25%, and a Premier Ball catch when it falls.
//

import SwiftUI

struct RaidView: View {
    @EnvironmentObject var game: GameStore

    var body: some View {
        if let raid = game.raid {
            RaidArena(raid: raid)
        } else {
            RaidPicker()
        }
    }
}

// MARK: - Picker

/// No raid yet: the boss for each difficulty stands in the stage window (pick 1–5
/// stars beside it); the rules sit in the text box with "Start Raid" on its right.
private struct RaidPicker: View {
    @EnvironmentObject var game: GameStore
    @State private var stars = 2
    @State private var previews: [Int: ResolvedPokemon] = [:]

    var body: some View {
        let preview = previews[stars]
        let bossTypes = preview?.types ?? []
        let advantage = RaidRules.teamAdvantage(teamTypes: game.homeTeam().map(\.types), bossTypes: bossTypes)
        let color = TypePalette.color(bossTypes.first ?? "normal")

        VStack(spacing: 6) {
            stage(preview: preview, types: bossTypes, color: color, advantage: advantage)
            PokeCommandRow {
                PokeTextBox(text: "Every key you type is a hit, and a commit hits for \(Int(RaidRules.damagePerCommit)).") {
                    Text("Shield at 50% HP (only commits break it) · enrages at 25% · 72h to win")
                }
            } commands: {
                Button("Start Raid") { Task { await game.startRaid(stars: stars) } }
                    .buttonStyle(.game(PokeGameColors.fight, compact: true))
                    .disabled(game.isBusy || game.homeTeam().isEmpty)
                    .help(game.homeTeam().isEmpty ? "Add a Pokémon to your party first" : "Start a \(stars)-star raid")
            }
        }
        .padding(.horizontal, 14)
        .frame(maxHeight: .infinity, alignment: .top)
        .task(id: stars) {
            if previews[stars] == nil, let p = await game.raidPreview(stars: stars) {
                withAnimation(.easeOut(duration: 0.25)) { previews[stars] = p }
            }
        }
    }

    private func stage(preview: ResolvedPokemon?, types: [String], color: Color, advantage: Double) -> some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottom) {
                BattlePlatform(color: color, width: 104).offset(y: 6)
                SpriteImage(path: preview?.spriteLocalPath, size: 84, grounded: true)
                    .pokemonIdle(amplitude: 2, period: 2.4)
                    .id(stars)
                    .transition(.scale.combined(with: .opacity))
            }
            .frame(width: 130, height: 96, alignment: .bottom)

            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Text("RAID").font(.poke(9.5)).foregroundStyle(PokeUI.gold).pokeTextShadow()
                    Text(preview?.name.capitalized ?? "Scouting…").font(.poke(14)).foregroundStyle(PokeUI.text)
                        .pokeTextShadow().lineLimit(1).minimumScaleFactor(0.7)
                    ForEach(types, id: \.self) { TypeChip(type: $0, compact: true) }
                }
                HStack(spacing: 4) {
                    ForEach(1...5, id: \.self) { s in
                        Button {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { stars = s }
                        } label: {
                            VStack(spacing: 2) {
                                StarRow(stars: s, size: 5)
                                Text("\(RaidRules.maxHP(stars: s) / 1000)k HP").font(.poke(8)).foregroundStyle(PokeUI.text)
                            }
                            .frame(maxWidth: .infinity).frame(height: 28)
                            .background(RoundedRectangle(cornerRadius: 4).fill(s == stars ? PokeUI.cell : PokeUI.panel.opacity(0.85)))
                            .overlay(RoundedRectangle(cornerRadius: 4)
                                .strokeBorder(s == stars ? PokeUI.frame : PokeUI.keyline, lineWidth: s == stars ? 1.5 : 1))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("\(s)-star raid: \(RaidRules.maxHP(stars: s).formatted()) HP")
                    }
                }
                HStack(spacing: 5) {
                    CandyIcon(size: 8)
                    Text("\(RaidRules.rewardCandy(stars: stars)) Candy · Team +\(RaidRules.rewardTeamXP(stars: stars)) Exp. · then catch it")
                        .foregroundStyle(PokeUI.text)
                    Spacer(minLength: 4)
                    Text(String(format: "Your team ×%.2f", advantage))
                        .foregroundStyle(advantage >= 1.25 ? PokeUI.green : (advantage <= 0.8 ? PokeUI.red : PokeUI.dim))
                        .help("Your party's type matchup against this boss")
                }
                .font(.poke(9))
                .lineLimit(1).minimumScaleFactor(0.8)
                .pokeTextShadow()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 6).padding(.trailing, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ArenaBackground(left: color, right: color).allowsHitTesting(false))
        .pokeStage()
    }
}

// MARK: - Arena (battle-style)

/// The active raid as a battle: the boss holds the top-right, one of your team
/// steps up bottom-left and strikes on every hit (then tags out for the next), with
/// game-style HP cards and a narration bar.
private struct RaidArena: View {
    @EnvironmentObject var game: GameStore
    let raid: RaidState

    static let bossSize: CGFloat = 74

    @State private var attackerIndex = 0
    @State private var lunge = false
    @State private var bossLunge = false
    @State private var bossHit = false
    @State private var shake: CGFloat = 0
    @State private var burstTick = 0
    @State private var floatID = 0
    @State private var floatText = ""
    @State private var floatColor: Color = .white
    @State private var message = ""
    @State private var lastHitAt = Date()
    @State private var movesets: [UUID: [BattleMove]] = [:]
    @State private var hitColor: Color = .white

    private var bossColor: Color { TypePalette.color(raid.bossTypes.first ?? "normal") }

    var body: some View {
        let team = game.homeTeam().sorted { $0.isActive && !$1.isActive }
        let attacker = team.isEmpty ? nil : team[attackerIndex % team.count]
        VStack(spacing: 6) {
            arena(team: team, attacker: attacker)
            messageBar
        }
        .padding(.horizontal, 14)
        .onChange(of: game.raidHitTick) { _, _ in
            Task { await react(team: team) }
        }
        .onAppear { message = idleMessage }
        .task(id: raid.bossSpeciesID) { await tauntLoop() }
        .task(id: team.map(\.uuid)) {
            for mon in team where movesets[mon.uuid] == nil {
                movesets[mon.uuid] = await game.battleMoves(for: mon)
            }
        }
    }

    // MARK: Arena

    private func arena(team: [OwnedPokemon], attacker: OwnedPokemon?) -> some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let attackerColor = attacker?.typeColor ?? PokeColors.primary
            ZStack {
                background(attackerColor: attackerColor)
                    .frame(width: w, height: h)
                    .clipped()
                    // Decorative only: the tall rotated light beams overflow the arena
                    // and `.clipped()` doesn't clip hit-testing — without this they sat
                    // invisibly over the tab bar and swallowed every click.
                    .allowsHitTesting(false)

                // Boss (center-right), standing on its platform clear of your card:
                // the raid arena is short, so it sits left of the card, not above it.
                let bossX = w * 0.56, bossFeet = h * 0.64
                BattlePlatform(color: bossColor, width: 116)
                    .position(x: bossX, y: bossFeet - 3)
                boss
                    .position(x: bossX, y: bossFeet - Self.bossSize / 2)
                HitBurst(tick: burstTick, color: game.raidHit?.blocked == true ? .cyan : hitColor,
                         size: 96)
                    .position(x: bossX, y: bossFeet - Self.bossSize / 2)
                if floatID > 0 {
                    FloatingLabel(id: floatID, text: floatText, color: floatColor, fontSize: 16)
                        .position(x: bossX + 52, y: h * 0.16)
                }
                bossCard
                    .frame(width: 200)
                    .position(x: 110, y: 36)

                // Your attacker (bottom-left), facing the boss.
                BattlePlatform(color: attackerColor, width: 100)
                    .position(x: w * 0.22, y: h * 0.95)
                if let attacker {
                    SpriteImage(path: attacker.spriteLocalPath, size: 62, grounded: true)
                        .scaleEffect(x: -1, y: 1)
                        .pokemonIdle(amplitude: 1.5, period: 1.3)
                        .offset(x: lunge ? 34 : (bossLunge ? -4 : 0), y: lunge ? -18 : 0)
                        .id(attacker.uuid)
                        .transition(.scale(scale: 0.3, anchor: .bottom).combined(with: .opacity))
                        .position(x: w * 0.22, y: h * 0.74)
                }
                squadCard(team: team, attacker: attacker)
                    .frame(width: 190)
                    .position(x: w - 104, y: h - 27)

                if raid.status != .active { resultOverlay }
            }
            .frame(width: w, height: h)
            .pokeStage()
        }
    }

    private func background(attackerColor: Color) -> some View {
        ZStack {
            ArenaBackground(left: attackerColor, right: bossColor)
            if raid.enraged {
                // Enraged: the field pulses red (flat, no glow).
                LoopingPhase(period: 1.6) { p in Color.red.opacity(0.04 + 0.08 * p) }
            }
        }
    }

    private var boss: some View {
        ZStack {
            SpriteImage(path: raid.bossSpritePath, size: Self.bossSize, grounded: true)
                .opacity(raid.status == .won ? 0.3 : 1)
                .saturation(raid.status == .won ? 0.2 : 1)
                .pokemonIdle(amplitude: raid.enraged ? 2.5 : 1.5, period: raid.enraged ? 0.9 : 2.2)
                .brightness(bossHit ? 0.55 : 0)
                .colorMultiply(raid.enraged ? Color(red: 1, green: 0.78, blue: 0.78) : .white)
                .offset(x: shake + (bossLunge ? -26 : 0), y: bossLunge ? 12 : 0)
                .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
            if raid.isShielded {
                LoopingPhase(period: 6, curve: .linear) { p in
                    Circle()
                        .strokeBorder(AngularGradient(colors: [.cyan.opacity(0.8), .white.opacity(0.6), .cyan.opacity(0.2), .cyan.opacity(0.8)],
                                                      center: .center),
                                      style: StrokeStyle(lineWidth: 2, dash: [9, 5]))
                        .frame(width: 96, height: 96)
                        .rotationEffect(.degrees(p * 360))
                }
                Circle().fill(Color.cyan.opacity(0.05)).frame(width: 92, height: 92)
            }
        }
    }

    // MARK: Cards

    private var bossCard: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                StarRow(stars: raid.stars, size: 6)
                Text(raid.bossName).font(.poke(11)).lineLimit(1)
                ForEach(raid.bossTypes, id: \.self) { TypeChip(type: $0, compact: true) }
                Spacer(minLength: 2)
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    Text(raid.remaining(now: context.date).shortCountdown)
                        .font(.poke(8).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 4) {
                Text("HP").font(.poke(7)).foregroundStyle(Color(hex: 0xCA8A04))
                ZStack(alignment: .leading) {
                    HPBar(fraction: raid.hpFraction, height: 6)
                        .animation(.easeOut(duration: 0.6), value: raid.hp)
                    GeometryReader { geo in
                        ForEach([RaidRules.shieldThreshold, RaidRules.enrageThreshold], id: \.self) { mark in
                            Rectangle().fill(Color.white.opacity(0.35))
                                .frame(width: 1, height: 6)
                                .offset(x: geo.size.width * mark)
                        }
                    }
                    .frame(height: 6)
                }
            }
            HStack {
                Text("\(raid.hp.formatted())/\(raid.maxHP.formatted())")
                    .font(.poke(8).monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                if raid.isShielded {
                    Label("\(raid.shieldCommitsLeft) commit\(raid.shieldCommitsLeft == 1 ? "" : "s") to break", systemImage: "shield.lefthalf.filled")
                        .font(.poke(8)).foregroundStyle(.cyan.opacity(0.85))
                } else if raid.enraged {
                    Text("ENRAGED").font(.poke(8)).foregroundStyle(.red.opacity(0.8))
                }
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 7)
        .pokeWindow(fill: PokeUI.panel, radius: 7)
    }

    private func squadCard(team: [OwnedPokemon], attacker: OwnedPokemon?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(attacker?.displayName ?? "No team").font(.poke(11)).lineLimit(1)
                ForEach(attacker?.types ?? [], id: \.self) { TypeChip(type: $0, compact: true) }
                Spacer(minLength: 2)
                Text("Lv\(attacker?.level ?? 1)").font(.poke(9)).foregroundStyle(.secondary)
            }
            HStack(spacing: 2) {
                ForEach(Array(team.prefix(6).enumerated()), id: \.element.uuid) { index, mon in
                    SpriteImage(path: mon.spriteLocalPath, size: 16, trimmed: true)
                        .opacity(index == attackerIndex % max(1, team.count) ? 1 : 0.4)
                }
                Spacer()
                Text(String(format: "×%.2f dmg", game.raidMultiplier()))
                    .font(.poke(8).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 7)
        .pokeWindow(fill: PokeUI.panel, radius: 7)
    }

    /// The battle text box, with the command for a finished raid on its right.
    private var messageBar: some View {
        PokeCommandRow(height: 44) {
            switch raid.status {
            case .won:
                PokeDialogBox(text: "The wild \(raid.bossName) fainted! You got \(RaidRules.rewardCandy(stars: raid.stars)) Candy and your team gained \(RaidRules.rewardTeamXP(stars: raid.stars)) Exp. Points!")
            case .lost:
                PokeDialogBox(text: "The wild \(raid.bossName) fled! Your team dealt \(raid.totalDamage.formatted()) damage.")
            case .active:
                PokeDialogBox(text: message)
            }
        } commands: {
            if raid.status == .won {
                Button("Catch it (\(raid.captureBalls))") { Task { await game.claimRaid() } }
                    .buttonStyle(.game(PokeGameColors.fight, compact: true))
                    .disabled(game.isBusy)
            } else if raid.status == .lost {
                Button("OK") { game.dismissRaid() }
                    .buttonStyle(.gameSecondary(compact: true))
            }
        }
    }

    /// Won: the boss is down and dimmed (catch from the dialog). Lost: it's gone.
    private var resultOverlay: some View {
        ZStack {
            Color.black.opacity(raid.status == .won ? 0.3 : 0.55)
        }
        .allowsHitTesting(false)
    }

    // MARK: Choreography

    private var idleMessage: String {
        let current = game.raid ?? raid
        if current.isShielded { return "\(current.bossName) is behind a shield — push a commit to break it!" }
        if current.enraged { return "\(current.bossName) is enraged! Keep typing, commits hit hardest." }
        return "\(current.bossName) is waiting! Every key you type is a hit, and a commit hits for \(Int(RaidRules.damagePerCommit))."
    }

    private func pause(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }

    /// One hit = the current attacker strikes, the boss reacts, then the next team
    /// member tags in.
    private func react(team: [OwnedPokemon]) async {
        guard let hit = game.raidHit else { return }
        lastHitAt = Date()
        let attacker = team.isEmpty ? nil : team[attackerIndex % team.count]
        let name = attacker?.displayName ?? "Your team"
        let move = raidMove(for: attacker)
        let effectiveness = TypeChart.effectiveness(attack: move.type, defender: raid.bossTypes)
        hitColor = TypePalette.color(move.type)

        if hit.shieldBroken {
            message = "\(name) used \(move.displayName) — the shield shattered!"
        } else if hit.blocked {
            message = "\(name) used \(move.displayName), but the shield blocked it! Push a commit."
        } else {
            message = "\(name) used \(move.displayName)!"
        }

        withAnimation(.easeOut(duration: 0.14)) { lunge = true }
        await pause(160)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { lunge = false }

        burstTick &+= 1
        floatID &+= 1
        if hit.blocked {
            floatText = "Blocked"
            floatColor = .cyan
        } else {
            floatText = "-\(hit.damage.formatted())"
            floatColor = effectiveness > 1 ? .orange : .white
            withAnimation(.easeOut(duration: 0.06)) { bossHit = true; shake = 7 }
            await pause(80)
            withAnimation(.spring(response: 0.18, dampingFraction: 0.3)) { shake = 0 }
            await pause(180)
            withAnimation(.easeOut(duration: 0.2)) { bossHit = false }
        }

        await pause(350)
        if hit.shieldRaised {
            message = "\(raid.bossName) raised a shield! Only commits can break it."
        } else if hit.enragedNow {
            message = "\(raid.bossName) is enraged! Keyboard hits are halved."
        } else if !hit.blocked, effectiveness > 1 {
            message = "It's super effective!"
        } else if !hit.blocked, effectiveness < 1 {
            message = "It's not very effective…"
        }

        await pause(500)
        guard team.count > 1 else { return }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) {
            attackerIndex = (attackerIndex + 1) % team.count
        }
    }

    /// The attacker's move vs the boss: its best one, alternating with the runner-up
    /// so the fight doesn't repeat the same attack every time.
    private func raidMove(for mon: OwnedPokemon?) -> BattleMove {
        let moves = mon.flatMap { movesets[$0.uuid] } ?? MoveCatalog.fallback(types: mon?.types ?? [], level: mon?.level ?? 1)
        let ranked = MoveCatalog.ranked(moves, attackerTypes: mon?.types ?? [], attack: 1, spAttack: 1,
                                        defenderTypes: raid.bossTypes, defense: 1, spDefense: 1)
        guard let best = ranked.first else { return BattleMove(id: "struggle", type: "normal", power: 50, physical: true) }
        if ranked.count > 1, game.raidHitTick % 3 == 2,
           TypeChart.effectiveness(attack: ranked[1].type, defender: raid.bossTypes) > 0 {
            return ranked[1]
        }
        return best
    }

    /// When you go quiet, the boss taunts (and lunges) to nudge you back to work.
    private func tauntLoop() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(10))
            guard game.raid?.status == .active, Date().timeIntervalSince(lastHitAt) > 10 else { continue }
            withAnimation(.easeOut(duration: 0.18)) { bossLunge = true }
            await pause(220)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { bossLunge = false }
            message = idleMessage
        }
    }
}
