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
    /// A special raid picked instead of one of the stars'.
    @State private var special: SpecialRaid?
    /// By stars; special raids by -species.
    @State private var previews: [Int: ResolvedPokemon] = [:]

    var body: some View {
        let raids = game.specialRaids()
        let special = raids.first { $0 == self.special }
        let key = special.map { -$0.speciesID } ?? stars
        let preview = previews[key]
        let lock = game.raidLockReason(stars: special == nil ? stars : SpecialRaid.stars)
        let bossTypes = preview?.types ?? []
        let advantage = RaidRules.teamAdvantage(teamTypes: game.homeTeam().map(\.types), bossTypes: bossTypes)
        let color = TypePalette.color(bossTypes.first ?? "normal")

        VStack(spacing: 6) {
            stage(preview: preview, types: bossTypes, color: color, advantage: advantage, raids: raids, special: special)
            PokeCommandRow {
                PokeTextBox(text: lock.map { "\($0) to open this raid. Raids get stronger as your journey goes on." }
                                ?? special?.line
                                ?? "Every key you type is a hit, and a commit hits for \(Int(RaidRules.damagePerCommit)).", light: true) {
                    Text("Shield at 50% HP (only commits break it) · enrages at 25% · 72h to win")
                }
            } commands: {
                Button("Start Raid") {
                    Task { await game.startRaid(stars: special == nil ? stars : SpecialRaid.stars, boss: special?.speciesID) }
                }
                    .buttonStyle(.game(PokeGameColors.fight, compact: true))
                    .disabled(game.isBusy || game.homeTeam().isEmpty || lock != nil)
                    .help(lock ?? (game.homeTeam().isEmpty ? "Add a Pokémon to your party first" : special.map { "Start \($0.name)'s raid" } ?? "Start a \(stars)-star raid"))
            }
        }
        .padding(.horizontal, 14)
        .frame(maxHeight: .infinity, alignment: .top)
        .task(id: key) {
            if previews[key] == nil, let p = await game.raidPreview(stars: stars, boss: special?.speciesID) {
                withAnimation(.easeOut(duration: 0.25)) { previews[key] = p }
            }
        }
    }

    private func stage(preview: ResolvedPokemon?, types: [String], color: Color, advantage: Double,
                       raids: [SpecialRaid], special: SpecialRaid?) -> some View {
        let shownStars = special == nil ? stars : SpecialRaid.stars
        return HStack(spacing: 12) {
            ZStack(alignment: .bottom) {
                BattlePlatform(color: color, width: 104).offset(y: 6)
                SpriteImage(path: preview?.spriteLocalPath, size: 84, grounded: true)
                    .pokemonIdle(amplitude: 2, period: 2.4)
                    .id(special?.speciesID ?? stars)
                    .transition(.scale.combined(with: .opacity))
            }
            .frame(width: 130, height: 96, alignment: .bottom)

            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Text("RAID").font(.poke(9.5)).foregroundStyle(PokeUI.gold).pokeTextShadow()
                    Text(preview?.name.capitalized ?? "Scouting…").font(.poke(14)).foregroundStyle(PokeUI.text)
                        .pokeTextShadow().lineLimit(1).minimumScaleFactor(0.7)
                    LevelText(level: RaidLevels.bossLevel(stars: shownStars), size: 11)
                        .help("The boss's level, and the level you catch it at")
                    ForEach(types, id: \.self) { TypeChip(type: $0, compact: true) }
                }
                HStack(spacing: 4) {
                    ForEach(1...5, id: \.self) { s in
                        let locked = game.raidLockReason(stars: s)
                        raidButton(selected: special == nil && s == stars, locked: locked != nil) {
                            stars = s
                            self.special = nil
                        } label: {
                            StarRow(stars: s, size: 5)
                            Text("\(RaidRules.maxHP(stars: s) / 1000)k HP").font(.poke(8)).foregroundStyle(PokeUI.text)
                        }
                        .help("\(s)-star raid: Lv \(RaidLevels.bossLevel(stars: s)), \(RaidRules.maxHP(stars: s).formatted()) HP"
                              + (locked.map { " · \($0)" } ?? ""))
                    }
                    ForEach(raids) { raid in
                        raidButton(selected: raid == special, locked: game.raidLockReason(stars: SpecialRaid.stars) != nil) {
                            self.special = raid
                        } label: {
                            StarRow(stars: SpecialRaid.stars, size: 5)
                            Text(raid.name).font(.poke(8)).foregroundStyle(PokeUI.gold)
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .help("A special raid: \(raid.name)")
                    }
                }
                HStack(spacing: 5) {
                    CandyIcon(size: 8)
                    Text("\(RaidRules.rewardCandy(stars: shownStars)) Candy · Team +\(RaidRules.rewardTeamXP(stars: shownStars)) Exp. · then catch it")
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

    /// `locked`: still closed (dimmed, with a padlock); it can still be picked, to see who's there.
    private func raidButton(selected: Bool, locked: Bool = false, pick: @escaping () -> Void,
                            @ViewBuilder label: () -> some View) -> some View {
        Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { pick() }
        } label: {
            VStack(spacing: 2) { label() }
                .opacity(locked ? 0.45 : 1)
                .frame(maxWidth: .infinity).frame(height: 28)
                .overlay(alignment: .topTrailing) {
                    if locked {
                        Image(systemName: "lock.fill").font(.system(size: 6.5)).foregroundStyle(PokeUI.dim)
                            .padding(2.5)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 4).fill(selected ? PokeUI.cell : PokeUI.panel.opacity(0.85)))
                .overlay(RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(selected ? PokeUI.frame : PokeUI.keyline, lineWidth: selected ? 1.5 : 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
                let bossX = w * 0.53, bossFeet = h * 0.64
                GroundBase(width: 124)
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
                    .frame(width: 206)
                    .position(x: 111, y: 31)

                // Your attacker (bottom-left), seen from behind like the DS.
                GroundBase(width: 130)
                    .position(x: w * 0.22, y: h * 0.97)
                if let attacker {
                    BattleSprite(frontPath: attacker.spriteLocalPath, back: true, size: 84)
                        .pokemonIdle(amplitude: 1.5, period: 1.3)
                        .offset(x: lunge ? 34 : (bossLunge ? -4 : 0), y: lunge ? -18 : 0)
                        .id(attacker.uuid)
                        .transition(.scale(scale: 0.3, anchor: .bottom).combined(with: .opacity))
                        // A little of its back is cut off by the frame, like the DS.
                        .position(x: w * 0.22, y: h - 41)
                }
                squadCard(team: team, attacker: attacker)
                    .frame(width: 192)
                    .position(x: w - 104, y: h - 30)

                if raid.status != .active { resultOverlay }
            }
            .frame(width: w, height: h)
            .pokeStage()
        }
    }

    private func background(attackerColor: Color) -> some View {
        ZStack {
            BattleBackdrop(art: BattleScenery.art(forType: raid.bossTypes.first),
                           fallbackLeft: attackerColor, fallbackRight: bossColor)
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

    /// The boss's DS HP box: its stars and name, the bar with the shield (50%) and
    /// enrage (25%) marks, then its HP and either the shield, the rage or the time left.
    private var bossCard: some View {
        DSHPBox(side: .opponent, name: raid.bossName, level: raid.catchLevel, hp: raid.hpFraction,
                marks: [RaidRules.shieldThreshold, RaidRules.enrageThreshold]) {
            DSStars(stars: raid.stars)
        } footer: {
            HStack(spacing: 4) {
                Text("\(raid.hp.formatted())/ \(raid.maxHP.formatted())")
                    .font(.poke(9).monospacedDigit())
                    .foregroundStyle(DSBattleColors.text)
                Spacer(minLength: 2)
                if raid.isShielded {
                    Text("SHIELD · \(raid.shieldCommitsLeft) commit\(raid.shieldCommitsLeft == 1 ? "" : "s")")
                        .font(.poke(8.5)).foregroundStyle(Color(hex: 0x2878C8))
                } else if raid.enraged {
                    Text("ENRAGED").font(.poke(8.5)).foregroundStyle(DSBattleColors.hpRed)
                } else {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        Text(raid.remaining(now: context.date).shortCountdown)
                            .font(.poke(8.5).monospacedDigit())
                            .foregroundStyle(DSBattleColors.text.opacity(0.75))
                    }
                }
            }
            .shadow(color: DSBattleColors.textShadow, radius: 0, x: 1, y: 1)
        }
    }

    /// Your attacker's DS HP box: name and level, the bar, your whole team (the one
    /// striking now lit up) and the damage multiplier.
    private func squadCard(team: [OwnedPokemon], attacker: OwnedPokemon?) -> some View {
        DSHPBox(side: .player, name: attacker?.displayName ?? "No team", level: attacker?.level, hp: 1) {
            EmptyView()
        } footer: {
            HStack(spacing: 0) {
                ForEach(Array(team.prefix(6).enumerated()), id: \.element.uuid) { index, mon in
                    PokemonIcon(pokemonID: mon.pokemonID, spritePath: mon.spriteLocalPath, scale: 0.45)
                        .opacity(index == attackerIndex % max(1, team.count) ? 1 : 0.45)
                }
                Spacer(minLength: 2)
                Text(String(format: "×%.2f", game.raidMultiplier()))
                    .font(.poke(9.5).monospacedDigit())
                    .foregroundStyle(DSBattleColors.text)
                    .shadow(color: DSBattleColors.textShadow, radius: 0, x: 1, y: 1)
                    .fixedSize()
                    .help("Your team's damage multiplier")
            }
            .frame(height: 14)
        }
    }

    /// The battle text box, with the command for a finished raid on its right.
    private var messageBar: some View {
        PokeCommandRow(height: 44) {
            switch raid.status {
            case .won:
                PokeDialogBox(text: "The wild \(raid.bossName) fainted! You got \(RaidRules.rewardCandy(stars: raid.stars)) Candy and your team gained \(RaidRules.rewardTeamXP(stars: raid.stars)) Exp. Points!", light: true)
            case .lost:
                PokeDialogBox(text: "The wild \(raid.bossName) fled! Your team dealt \(raid.totalDamage.formatted()) damage.", light: true)
            case .active:
                PokeDialogBox(text: message, light: true)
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
