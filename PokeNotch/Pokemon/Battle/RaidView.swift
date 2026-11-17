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

private struct RaidPicker: View {
    @EnvironmentObject var game: GameStore
    @State private var stars = 2
    @State private var previews: [Int: ResolvedPokemon] = [:]

    var body: some View {
        let preview = previews[stars]
        let bossTypes = preview?.types ?? []
        let advantage = RaidRules.teamAdvantage(teamTypes: game.homeTeam().map(\.types), bossTypes: bossTypes)
        let color = TypePalette.color(bossTypes.first ?? "normal")

        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [color.opacity(0.18), .clear], center: .center, startRadius: 4, endRadius: 70))
                    .frame(width: 130, height: 130)
                SpriteImage(path: preview?.spriteLocalPath, size: 104)
                    .pokemonIdle(amplitude: 2, period: 2.4)
                    .shadow(color: color.opacity(0.25), radius: 6)
                    .id(stars)
                    .transition(.scale.combined(with: .opacity))
            }
            .frame(width: 130)

            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Text("RAID").font(.system(size: 10, weight: .black)).foregroundStyle(color)
                    Text(preview?.name ?? "Scouting…").font(.system(size: 15, weight: .bold)).lineLimit(1)
                    ForEach(bossTypes, id: \.self) { TypeChip(type: $0) }
                }

                HStack(spacing: 4) {
                    ForEach(1...5, id: \.self) { s in
                        Button {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { stars = s }
                        } label: {
                            VStack(spacing: 1) {
                                StarRow(stars: s, size: 5)
                                Text("\(RaidRules.maxHP(stars: s) / 1000)k HP").font(.system(size: 8, weight: .semibold))
                            }
                            .padding(.horizontal, 5).padding(.vertical, 4)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(s == stars ? color.opacity(0.14) : Color.white.opacity(0.04)))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(s == stars ? color.opacity(0.55) : .clear, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text("Every character you type is a hit; each commit hits for \(Int(RaidRules.damagePerCommit)). At 50% HP a shield only commits can break. At 25% it enrages. You have 72h.")
                    .font(.system(size: 9)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    advantageChip(advantage)
                    rewardChip("\(RaidRules.rewardCandy(stars: stars)) candy", "birthday.cake.fill")
                    rewardChip("Team +\(RaidRules.rewardTeamXP(stars: stars)) XP", "arrow.up.circle.fill")
                    rewardChip("Catch it", "circle.circle.fill")
                }

                Button {
                    Task { await game.startRaid(stars: stars) }
                } label: {
                    Label("Start Raid", systemImage: "flag.checkered")
                        .font(.system(size: 11, weight: .bold))
                        .frame(maxWidth: 180)
                }
                .buttonStyle(.game(color))
                .disabled(game.isBusy || game.homeTeam().isEmpty)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(LinearGradient(colors: [color.opacity(0.07), Color.black.opacity(0.4)], startPoint: .topLeading, endPoint: .bottomTrailing)))
        .padding(.horizontal, 14)
        .task(id: stars) {
            if previews[stars] == nil, let p = await game.raidPreview(stars: stars) {
                withAnimation(.easeOut(duration: 0.25)) { previews[stars] = p }
            }
        }
    }

    private func advantageChip(_ value: Double) -> some View {
        let color: Color = value >= 1.25 ? .green : (value <= 0.8 ? .red : .secondary)
        return rewardChip(String(format: "Team ×%.2f", value), "chart.line.uptrend.xyaxis", color: color)
    }

    private func rewardChip(_ text: String, _ icon: String, color: Color = .secondary) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 7))
            Text(text).font(.system(size: 8, weight: .semibold))
        }
        .padding(.horizontal, 5).padding(.vertical, 2)
        .background(Capsule().fill(Color.secondary.opacity(0.12)))
        .foregroundStyle(color)
    }
}

// MARK: - Arena (battle-style)

/// The active raid as a battle: the boss holds the top-right, one of your team
/// steps up bottom-left and strikes on every hit (then tags out for the next), with
/// game-style HP cards and a narration bar.
private struct RaidArena: View {
    @EnvironmentObject var game: GameStore
    let raid: RaidState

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
                movesets[mon.uuid] = await game.moveset(pokemonID: mon.pokemonID, level: mon.level, types: mon.types)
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

                // Boss (top-right).
                BattlePlatform(color: bossColor, width: 120)
                    .position(x: w * 0.74, y: h * 0.6)
                boss
                    .position(x: w * 0.74, y: h * 0.33)
                HitBurst(tick: burstTick, color: game.raidHit?.blocked == true ? .cyan : hitColor,
                         size: 96)
                    .position(x: w * 0.74, y: h * 0.33)
                if floatID > 0 {
                    FloatingLabel(id: floatID, text: floatText, color: floatColor, fontSize: 16)
                        .position(x: w * 0.74 + 52, y: h * 0.16)
                }
                bossCard
                    .frame(width: 200)
                    .position(x: 110, y: 36)

                // Your attacker (bottom-left), facing the boss.
                BattlePlatform(color: attackerColor, width: 100)
                    .position(x: w * 0.22, y: h * 0.95)
                if let attacker {
                    SpriteImage(path: attacker.spriteLocalPath, size: 62)
                        .scaleEffect(x: -1, y: 1)
                        .pokemonIdle(amplitude: 1.5, period: 1.3)
                        .offset(x: lunge ? 34 : (bossLunge ? -4 : 0), y: lunge ? -18 : 0)
                        .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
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
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private func background(attackerColor: Color) -> some View {
        ZStack {
            LinearGradient(colors: [attackerColor.opacity(0.1), Color.black.opacity(0.9), bossColor.opacity(0.14)],
                           startPoint: .bottomLeading, endPoint: .topTrailing)
            if raid.enraged {
                LoopingPhase(period: 1.6) { p in
                    RadialGradient(colors: [Color.red.opacity(0.07 + 0.15 * p), .clear],
                                   center: UnitPoint(x: 0.75, y: 0.45), startRadius: 10, endRadius: 200)
                }
            }
            ForEach(0..<3, id: \.self) { i in
                Capsule()
                    .fill(Color.white.opacity(0.02))
                    .frame(width: 30, height: 400)
                    .rotationEffect(.degrees(35))
                    .offset(x: CGFloat(i) * 120 - 120)
            }
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
        }
    }

    private var boss: some View {
        ZStack {
            SpriteImage(path: raid.bossSpritePath, size: 84)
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
                Text(raid.bossName).font(.system(size: 11, weight: .bold)).lineLimit(1)
                ForEach(raid.bossTypes, id: \.self) { TypeChip(type: $0, compact: true) }
                Spacer(minLength: 2)
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    Text(raid.remaining(now: context.date).shortCountdown)
                        .font(.system(size: 8, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 4) {
                Text("HP").font(.system(size: 7, weight: .heavy)).foregroundStyle(Color(hex: 0xCA8A04))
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
                    .font(.system(size: 8, weight: .semibold).monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                if raid.isShielded {
                    Label("\(raid.shieldCommitsLeft) commit\(raid.shieldCommitsLeft == 1 ? "" : "s") to break", systemImage: "shield.lefthalf.filled")
                        .font(.system(size: 8, weight: .bold)).foregroundStyle(.cyan.opacity(0.85))
                } else if raid.enraged {
                    Text("ENRAGED").font(.system(size: 8, weight: .black)).foregroundStyle(.red.opacity(0.8))
                }
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.ultraThinMaterial))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5))
    }

    private func squadCard(team: [OwnedPokemon], attacker: OwnedPokemon?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(attacker?.displayName ?? "No team").font(.system(size: 11, weight: .bold)).lineLimit(1)
                ForEach(attacker?.types ?? [], id: \.self) { TypeChip(type: $0, compact: true) }
                Spacer(minLength: 2)
                Text("Lv\(attacker?.level ?? 1)").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
            }
            HStack(spacing: 2) {
                ForEach(Array(team.prefix(6).enumerated()), id: \.element.uuid) { index, mon in
                    SpriteImage(path: mon.spriteLocalPath, size: 16, trimmed: true)
                        .opacity(index == attackerIndex % max(1, team.count) ? 1 : 0.4)
                }
                Spacer()
                Text(String(format: "×%.2f dmg", game.raidMultiplier()))
                    .font(.system(size: 8, weight: .bold).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.ultraThinMaterial))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5))
    }

    private var messageBar: some View {
        HStack(spacing: 8) {
            if raid.status == .won {
                PokeDialogBox(text: "The wild \(raid.bossName) fainted! You got \(RaidRules.rewardCandy(stars: raid.stars)) Candy and your team gained \(RaidRules.rewardTeamXP(stars: raid.stars)) Exp. Points!")
                Button {
                    Task { await game.claimRaid() }
                } label: {
                    Label("Catch it (\(raid.captureBalls))", systemImage: "circle.circle.fill")
                }
                .buttonStyle(.game(Color(hex: 0xBE123C)))
                .disabled(game.isBusy)
            } else if raid.status == .lost {
                PokeDialogBox(text: "The wild \(raid.bossName) fled! Your team dealt \(raid.totalDamage.formatted()) damage.")
                Button("OK") { game.dismissRaid() }.buttonStyle(.gameSecondary())
            } else {
                PokeDialogBox(text: message)
                VStack(alignment: .trailing, spacing: 3) {
                    GameChip(text: "Type = hit", icon: "keyboard")
                    GameChip(text: "Commit = \(Int(RaidRules.damagePerCommit))", icon: "arrow.triangle.branch")
                }
            }
        }
        .frame(height: 50)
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
        return "\(current.bossName) is waiting. Type or commit to attack!"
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
