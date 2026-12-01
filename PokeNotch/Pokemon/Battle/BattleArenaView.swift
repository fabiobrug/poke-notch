//
//  BattleArenaView.swift
//  PokeNotch
//
//  The trainer battle stage, like the DS games: opponent top-right, your Pokémon
//  bottom-left (facing it), HP boxes with status tags, the hit Pokémon blinking,
//  type-colored impact bursts. The battle plays itself; the "Pokémon" command opens
//  your party to switch (and it opens by itself after a faint so you pick who's
//  next). Takes over the Pokémon home card while it runs.
//

import SwiftUI

struct BattleArenaView: View {
    @EnvironmentObject var game: GameStore
    @ObservedObject var session: BattleSession
    /// Post-battle dialog page.
    @State private var page: Int
    /// The "Pokémon" command's party menu is open.
    @State private var showParty = false

    init(session: BattleSession, initialPage: Int = 0) {
        self.session = session
        _page = State(initialValue: initialPage)
    }

    var body: some View {
        VStack(spacing: 6) {
            arena
            controlBar
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 10)
        // The pick after a faint ended (chosen or timed out): close the menu with it.
        .onChange(of: session.choosingReplacement) { _, choosing in
            if !choosing { showParty = false }
        }
    }

    // MARK: Arena

    private var arena: some View {
        arenaScene
            .task(id: (session.team(.player) + session.team(.opponent)).map(\.spritePath).compactMap { $0 }.joined()) {
                await game.ensureHeights(spritePaths: (session.team(.player) + session.team(.opponent)).map(\.spritePath))
            }
    }

    private var arenaScene: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let opponent = session.active(.opponent)
            let player = session.active(.player)
            // Both fighters to scale (real heights), the far one a bit smaller for depth.
            let scaled: [CGFloat]? = {
                guard let p = game.heightMeters(spritePath: player?.spritePath),
                      let o = game.heightMeters(spritePath: opponent?.spritePath) else { return nil }
                return RealSize.heights([p, o * 0.85], budget: 82)
            }()
            ZStack {
                background(player: player, opponent: opponent)
                    .frame(width: w, height: h)
                    .clipped()
                    // Decorative only: the tall rotated light beams overflow the arena
                    // and `.clipped()` doesn't clip hit-testing — without this they sat
                    // invisibly over the tab bar and swallowed every click.
                    .allowsHitTesting(false)

                if session.isChampion {
                    ChampionAura().position(x: w * 0.74, y: h * 0.4)
                }
                if session.isLeague {
                    LeaguePlate(title: session.gym.title, champion: session.isChampion)
                        .position(x: w - 60, y: 14)
                }

                // Opponent (top-right).
                BattlePlatform(color: session.isLeague ? Color(hex: 0xF59E0B) : typeColor(opponent), width: 110)
                    .position(x: w * 0.74, y: h * 0.55)
                fighter(opponent, side: .opponent, size: 72, visibleHeight: scaled?[1])
                    .position(x: w * 0.74, y: h * 0.36)
                HitBurst(tick: session.burstTicks[.opponent] ?? 0,
                         color: session.hitColor, special: session.burstCritical)
                    .position(x: w * 0.74, y: h * 0.36)
                hpCard(opponent, side: .opponent)
                    .frame(width: 170)
                    .position(x: 95, y: 30)

                // Player (bottom-left), mirrored to face the opponent.
                BattlePlatform(color: typeColor(player), width: 130)
                    .position(x: w * 0.25, y: h * 0.93)
                fighter(player, side: .player, size: 86, visibleHeight: scaled?[0])
                    .position(x: w * 0.25, y: h * 0.7)
                HitBurst(tick: session.burstTicks[.player] ?? 0,
                         color: session.hitColor, special: session.burstCritical)
                    .position(x: w * 0.25, y: h * 0.7)
                hpCard(player, side: .player)
                    .frame(width: 180)
                    .position(x: w - 100, y: h - 30)
                if let next = session.pendingSwitch, session.team(.player).indices.contains(next) {
                    switchingTag(session.team(.player)[next].name)
                        .position(x: w - 100, y: h - 66)
                        .transition(.opacity)
                }

                if session.phase == .fighting, showParty || session.choosingReplacement {
                    BattlePartyMenu(session: session) { index in
                        session.requestSwitch(to: index)
                        showParty = false
                    }
                    .transition(.opacity)
                }

                if case let .finished(won) = session.phase {
                    resultOverlay(won: won)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
            }
            .frame(width: w, height: h)
            // The same white window frame as every screen; gold for the League.
            .pokeStage()
            .overlay {
                if session.isLeague {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(LinearGradient(colors: [Color(hex: 0xFDE68A), Color(hex: 0xB45309)],
                                                     startPoint: .top, endPoint: .bottom),
                                      lineWidth: 2)
                        .allowsHitTesting(false)
                }
            }
            .animation(.easeOut(duration: 0.18), value: showParty || session.choosingReplacement)
            .animation(.easeOut(duration: 0.18), value: session.pendingSwitch)
        }
    }

    /// "SWITCHING TO X" over your HP card while a switch waits for your turn.
    private func switchingTag(_ name: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 7, weight: .black))
            Text("NEXT TURN: GO, \(name.uppercased())!").font(.poke(7.5)).tracking(0.4)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10).padding(.vertical, 3)
        .background(SlantedShape(slant: 0.5).fill(PokeGameColors.pokemon))
        .allowsHitTesting(false)
    }

    private func typeColor(_ c: Combatant?) -> Color { TypePalette.color(c?.types.first ?? "normal") }

    private func background(player: Combatant?, opponent: Combatant?) -> some View {
        ArenaBackground(left: typeColor(player), right: typeColor(opponent))
    }

    @ViewBuilder
    /// `visibleHeight`: the creature drawn to scale (see RealSize); nil = its sprite at `size`.
    private func fighter(_ c: Combatant?, side: BattleSide, size: CGFloat, visibleHeight: CGFloat? = nil) -> some View {
        let isHit = session.hitSide == side
        let lunging = session.lunge == side
        let fainting = session.fainting == side
        let recalling = session.recalling == side
        // Blinking after a hit, or out of sight (Fly, Dig…).
        let hidden = session.blinkHidden == side || session.offField.contains(side)
        let dir: CGFloat = side == .player ? 1 : -1
        if let c {
            Group {
                if let visibleHeight {
                    HeightSprite(path: c.spritePath, height: visibleHeight, maxWidth: size * 1.8)
                        .frame(width: size * 1.8, height: size, alignment: .bottom)
                } else {
                    SpriteImage(path: c.spritePath, size: size, grounded: true)
                }
            }
                .scaleEffect(x: side == .player ? -1 : 1, y: 1)
                .pokemonIdle(amplitude: 1.5, period: side == .player ? 1.4 : 1.7)
                .brightness(recalling ? 0.8 : 0)
                // Called back: shrinks into the Poké Ball's red beam.
                .scaleEffect(recalling ? 0.12 : 1, anchor: .bottom)
                .offset(x: (lunging ? 26 * dir : 0) + (isHit ? -5 * dir : 0),
                        y: (lunging ? -14 * dir : 0) + (fainting ? 36 : 0))
                .opacity(fainting || recalling || hidden ? 0 : 1)
                .overlay { MegaBurst(tick: session.megaTicks[side] ?? 0, size: size).allowsHitTesting(false) }
                .id(c.id)
                .transition(.scale(scale: 0.2, anchor: .bottom).combined(with: .opacity))
        }
    }

    private func hpCard(_ c: Combatant?, side: BattleSide) -> some View {
        let fraction = c.map { session.displayHP[$0.id] ?? 1 } ?? 0
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(c?.name ?? "—").font(.poke(11)).lineLimit(1)
                ForEach(c?.types ?? [], id: \.self) { TypeChip(type: $0, compact: true) }
                if let c, let status = session.displayStatus[c.id] { StatusTag(status: status) }
                Spacer(minLength: 2)
                Text("Lv\(c?.level ?? 1)").font(.poke(9)).foregroundStyle(.secondary)
            }
            HStack(spacing: 4) {
                Text("HP").font(.poke(8)).foregroundStyle(PokeUI.gold)
                HPBar(fraction: fraction)
            }
            HStack(spacing: 3) {
                ForEach(session.team(side)) { member in
                    PokeballView(size: 8).opacity((session.displayHP[member.id] ?? 1) <= 0 ? 0.25 : 1)
                }
                Spacer()
                if side == .player, let c {
                    Text("\(Int((fraction * Double(c.stats.maxHP)).rounded()))/\(c.stats.maxHP)")
                        .font(.poke(8).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 7)
        .pokeWindow(fill: PokeUI.panel, radius: 7)
    }

    /// After the battle: the arena dims; on the badge page the badge rises in.
    private func resultOverlay(won: Bool) -> some View {
        let badgePage = session.outcome.badgePage
        let showParade = won && session.outcome.trophy && badgePage.map { page > $0 } == true
        let showBadge = won && !showParade && badgePage.map { page >= $0 } == true
        return ZStack {
            Color.black.opacity(won ? 0.35 : 0.55)
            if showParade {
                HallOfFameParade(team: session.team(.player), region: session.gym.region.name)
                    .transition(.opacity)
            }
            if showBadge {
                BadgeCeremony(color: session.outcome.trophy ? Color(hex: 0xF59E0B) : TypePalette.color(session.gym.type), size: 52) {
                    if session.outcome.trophy {
                        TrophyEmblem(size: 52)
                    } else {
                        BadgeIcon(gym: session.gym, size: 52)
                    }
                }
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.75), value: showBadge)
        .animation(.easeInOut(duration: 0.6), value: showParade)
        .allowsHitTesting(false)
    }

    // MARK: Controls

    /// The battle's text box with its commands on the right, like every Battle
    /// screen: Pokémon / Skip / Run while fighting; Cancel (or the pick countdown)
    /// while the party is open; Next / Close through the results.
    private var controlBar: some View {
        let partyOpen = session.phase == .fighting && (showParty || session.choosingReplacement)
        return PokeCommandRow(height: 44) {
            if case .finished = session.phase {
                let pages = session.outcome.pages.isEmpty ? [session.message] : session.outcome.pages
                let current = min(page, pages.count - 1)
                PokeDialogBox(text: pages[current], hasMore: current < pages.count - 1) { advance(pages.count) }
            } else if partyOpen {
                PokeDialogBox(text: session.choosingReplacement
                              ? "Which Pokémon will you send out? (Or the next in your order goes.)"
                              : session.switchBlockedReason ?? "Choose a Pokémon. It switches in on your next turn.")
            } else {
                PokeDialogBox(text: session.message)
            }
        } commands: {
            if case .finished = session.phase {
                let count = session.outcome.pages.isEmpty ? 1 : session.outcome.pages.count
                Button(min(page, count - 1) < count - 1 ? "Next" : "Close") { advance(count) }
                    .buttonStyle(.game(PokeGameColors.pokemon, compact: true))
            } else if partyOpen {
                if session.choosingReplacement, let deadline = session.replacementDeadline {
                    ReplacementCountdown(deadline: deadline, window: BattleSession.replacementWindow)
                        .padding(.horizontal, 4)
                } else {
                    Button("Cancel") { showParty = false }
                        .buttonStyle(.gameSecondary(compact: true))
                        .help("Back to the battle")
                }
            } else if session.phase == .fighting {
                Button("Pokémon") { showParty.toggle() }
                    .buttonStyle(.game(PokeGameColors.pokemon, compact: true))
                    .disabled(!session.hasSwitchTarget && session.pendingSwitch == nil)
                    .help(session.switchBlockedReason
                          ?? (session.hasSwitchTarget ? "Switch Pokémon (uses your turn)" : "No other Pokémon can battle"))
                Button("Skip") { session.skip() }
                    .buttonStyle(.gameSecondary(compact: true))
                    .help("Fast-forward to the end of the battle")
                Button("Run") { session.forfeit() }
                    .buttonStyle(.game(PokeGameColors.run, compact: true))
                    .help("Give up this battle")
            }
        }
    }

    /// Next result page, or close the battle after the last one.
    private func advance(_ count: Int) {
        if page < count - 1 { page += 1 } else { game.closeBattle() }
    }
}

/// Status condition tag on the HP box (BRN, PAR, PSN, FRZ), like the games.
private struct StatusTag: View {
    let status: MajorStatus

    var body: some View {
        Text(status.tag)
            .font(.poke(7.5))
            .foregroundStyle(.white)
            .pokeTextShadow()
            .padding(.horizontal, 4)
            .frame(height: 13)
            .background(RoundedRectangle(cornerRadius: 3).fill(TypePalette.color(status.colorType)))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(PokeUI.ink.opacity(0.75), lineWidth: 1))
            .fixedSize()
    }
}

// MARK: - League flourishes

/// "ELITE FOUR" / "CHAMPION" plate in the arena's corner.
private struct LeaguePlate: View {
    let title: String
    let champion: Bool

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: champion ? "crown.fill" : "star.fill").font(.system(size: 8, weight: .black))
            Text(title.uppercased()).font(.poke(8)).tracking(0.8)
        }
        .foregroundStyle(Color(hex: 0x1C1405))
        .padding(.horizontal, 12).padding(.vertical, 3)
        .background(SlantedShape(slant: 0.5).fill(LinearGradient(colors: [Color(hex: 0xFDE68A), Color(hex: 0xF59E0B)],
                                                                  startPoint: .top, endPoint: .bottom)))
        .allowsHitTesting(false)
    }
}

/// Slow golden rays behind the Champion.
private struct ChampionAura: View {
    var body: some View {
        LoopingPhase(period: 14, curve: .linear) { p in
            ZStack {
                ForEach(0..<10, id: \.self) { i in
                    Capsule()
                        .fill(LinearGradient(colors: [Color(hex: 0xFDE68A).opacity(0.22), .clear],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: 90, height: 8)
                        .offset(x: 45)
                        .rotationEffect(.degrees(Double(i) * 36 + p * 360))
                }
                Circle().fill(RadialGradient(colors: [Color(hex: 0xF59E0B).opacity(0.25), .clear],
                                             center: .center, startRadius: 2, endRadius: 70))
                    .frame(width: 140, height: 140)
            }
        }
        .allowsHitTesting(false)
    }
}

/// The Hall of Fame: your champion team steps into the spotlight one by one.
private struct HallOfFameParade: View {
    let team: [Combatant]
    let region: String

    @State private var shown = 0

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x1C1405), Color.black], startPoint: .top, endPoint: .bottom)
                .opacity(0.92)
            LoopingPhase(period: 2.2) { p in
                ZStack {
                    ForEach(0..<14, id: \.self) { i in
                        Image(systemName: "sparkle")
                            .font(.system(size: CGFloat(5 + (i * 7) % 8)))
                            .foregroundStyle(Color(hex: 0xFDE68A).opacity(0.25 + 0.6 * ((Double(i) / 14 + p).truncatingRemainder(dividingBy: 1))))
                            .offset(x: CGFloat((i * 97) % 480) - 240, y: CGFloat((i * 53) % 150) - 75)
                    }
                }
            }
            VStack(spacing: 6) {
                VStack(spacing: 0) {
                    Text("HALL OF FAME")
                        .font(.poke(20))
                        .foregroundStyle(LinearGradient(colors: [Color(hex: 0xFDE68A), Color(hex: 0xD97706)],
                                                        startPoint: .top, endPoint: .bottom))
                        .shadow(color: Color(hex: 0xF59E0B).opacity(0.6), radius: 6)
                    Text("\(region.uppercased()) CHAMPION · \(Date().formatted(date: .abbreviated, time: .omitted))")
                        .font(.poke(8)).tracking(1).foregroundStyle(.white.opacity(0.7))
                }
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(Array(team.enumerated()), id: \.element.id) { index, mon in
                        VStack(spacing: 2) {
                            ZStack(alignment: .bottom) {
                                // Spotlight.
                                Path { p in
                                    p.move(to: CGPoint(x: 18, y: 0))
                                    p.addLine(to: CGPoint(x: 36, y: 56))
                                    p.addLine(to: CGPoint(x: 0, y: 56))
                                    p.closeSubpath()
                                }
                                .fill(LinearGradient(colors: [Color.white.opacity(0.0), Color(hex: 0xFDE68A).opacity(0.25)],
                                                     startPoint: .top, endPoint: .bottom))
                                .frame(width: 36, height: 56)
                                BattlePlatform(color: Color(hex: 0xF59E0B), width: 40).offset(y: 3)
                                SpriteImage(path: mon.spritePath, size: 40, trimmed: true, grounded: true)
                            }
                            Text(mon.name).font(.poke(8)).foregroundStyle(.white).lineLimit(1)
                            Text("Lv \(mon.level)").font(.poke(7)).foregroundStyle(Color(hex: 0xFDE68A))
                        }
                        .frame(width: 52)
                        .opacity(index < shown ? 1 : 0)
                        .offset(y: index < shown ? 0 : 12)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .task {
            for i in 1...max(1, team.count) {
                try? await Task.sleep(for: .milliseconds(450))
                withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { shown = i }
            }
        }
    }
}
