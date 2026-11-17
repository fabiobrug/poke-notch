//
//  CompanionViews.swift
//  PokeNotch
//
//  The collapsed companion (sprite living beside the notch) and the expanded card
//  (sprite + level + XP bar + today's activity). Uses the system's material/typography
//  so it reads as a native notch feature, not a web app.
//

import SwiftUI

// MARK: - Collapsed

/// The discreet, always-on state: just the active Pokémon with a light idle bob.
/// A pulsing glow behind it signals a waiting encounter/evolution without forcing
/// the notch open.
struct CollapsedCompanionView: View {
    /// Sprite to show — the active companion, or the wild Pokémon when one is waiting.
    let spritePath: String?
    var spriteSize: CGFloat = 24
    var animationsEnabled: Bool = true
    /// Bumped by the coordinator on XP gain to trigger a quick bounce.
    var bounceTick: Int = 0
    /// Non-nil when something is waiting (encounter/evolution): shows a pulsing halo.
    var pendingGlow: Color? = nil

    var body: some View {
        SpriteImage(path: spritePath, size: spriteSize, trimmed: true)
            // Bottom-anchored idle + tap so the sprite never dips below the notch.
            .pokemonIdle(amplitude: 1, enabled: animationsEnabled)
            .pokemonBounce(on: bounceTick, scale: 1.1, anchor: .bottom)
            .shadow(color: .black.opacity(0.3), radius: 1.5, y: 0.5)
            // Glow behind the sprite (a pending encounter/evolution) — a background so
            // it never changes the sprite's position.
            .background {
                if let pendingGlow {
                    LoopingPhase(period: 1.8, active: animationsEnabled) { p in
                        Circle()
                            .fill(RadialGradient(colors: [pendingGlow.opacity(0.25 + 0.55 * p), .clear],
                                                 center: .center, startRadius: 1, endRadius: spriteSize * 0.8))
                            .frame(width: spriteSize * 1.6, height: spriteSize * 1.6)
                            .blur(radius: 3)
                    }
                    .allowsHitTesting(false)
                }
            }
            // Sits fully inside the visible strip right of the camera housing: the
            // trimmed sprite fits the notch height, so nothing gets cut off.
            .padding(.trailing, FloatingNotchView.companionTrailingInset)
            .padding(.bottom, 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .allowsHitTesting(false)
    }
}

// MARK: - Feature companion

/// A small companion that peeks beside a notch feature chip (HUD, battery, focus…)
/// so the Pokémon feels present across the app, not just in music.
struct FeatureCompanionView: View {
    let spritePath: String?
    var size: CGFloat = 26
    var animationsEnabled: Bool = true

    var body: some View {
        SpriteImage(path: spritePath, size: size, trimmed: true)
            .pokemonIdle(amplitude: 1, enabled: animationsEnabled)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, 3)
    }
}

// MARK: - Music companion

/// The companion shown beside the Now Playing artwork. It bobs more energetically
/// while music is playing (a light "dance", no BPM detection).
struct MusicCompanionView: View {
    let pokemon: OwnedPokemon?
    var isPlaying: Bool = false
    var spriteSize: CGFloat = 54
    var bounceTick: Int = 0
    var animationsEnabled: Bool = true

    @State private var noteFloat = false

    var body: some View {
        ZStack {
            if isPlaying && animationsEnabled {
                Image(systemName: "music.note")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                    .offset(x: 20, y: noteFloat ? -26 : -18).opacity(noteFloat ? 0.2 : 0.8)
                Image(systemName: "music.note")
                    .font(.system(size: 8)).foregroundStyle(.secondary)
                    .offset(x: -18, y: noteFloat ? -20 : -12).opacity(noteFloat ? 0.7 : 0.2)
            }
            SpriteImage(path: pokemon?.spriteLocalPath, size: spriteSize)
                .pokemonIdle(
                    amplitude: isPlaying ? 3.5 : 1.5,
                    period: isPlaying ? 0.85 : 2.2,
                    enabled: animationsEnabled
                )
                .pokemonBounce(on: bounceTick, anchor: .bottom)
                .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
        .onAppear {
            guard isPlaying, animationsEnabled else { return }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { noteFloat = true }
        }
        .onChange(of: isPlaying) { _, playing in
            if playing && animationsEnabled {
                withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { noteFloat = true }
            } else {
                noteFloat = false
            }
        }
    }
}

/// The team's dance floor under Now Playing: every member at home dances along,
/// each on its own rhythm, hopping on your keystrokes. Dancing members grant a
/// keyboard-XP "groove" bonus while music plays.
struct TeamDanceFloorView: View {
    let dancers: [OwnedPokemon]
    var isPlaying: Bool = false
    var grooveBonus: Double = 0
    var beat: Int = 0
    var animationsEnabled: Bool = true

    /// Staggered tempos so the squad doesn't bob in lockstep.
    private static let periods: [Double] = [0.42, 0.55, 0.48, 0.62, 0.5]

    var body: some View {
        HStack(spacing: 6) {
            if dancers.isEmpty {
                Text("Add team members and they'll dance here")
                    .font(.system(size: 10)).foregroundStyle(.tertiary)
            } else {
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(Array(dancers.prefix(5).enumerated()), id: \.element.uuid) { index, mon in
                        ZStack(alignment: .bottom) {
                            BattlePlatform(color: mon.typeColor, width: 34)
                                .opacity(isPlaying ? 1 : 0.5)
                                .offset(y: 2)
                            SpriteImage(path: mon.spriteLocalPath, size: 32)
                                .scaleEffect(x: index.isMultiple(of: 2) ? 1 : -1, y: 1) // face each other
                                .pokemonIdle(amplitude: isPlaying ? 3 : 1,
                                             period: isPlaying ? Self.periods[index % Self.periods.count] : 2.2,
                                             enabled: animationsEnabled)
                                .pokemonBounce(on: beat &+ index, scale: 1.12, anchor: .bottom)
                                .rotationEffect(.degrees(isPlaying ? (index.isMultiple(of: 2) ? -4 : 4) : 0))
                                .animation(.easeInOut(duration: 0.5), value: isPlaying)
                                .shadow(color: mon.typeColor.opacity(isPlaying ? 0.2 : 0), radius: 3)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
            if isPlaying && grooveBonus > 0 {
                GameChip(text: "GROOVE +\(Int((grooveBonus * 100).rounded()))% KEYS", icon: "music.note",
                         color: PokeColors.lilac, filled: true)
                .help("Each dancing team member adds +3% keyboard XP while music plays (max +15%)")
            }
        }
        .padding(.horizontal, 6)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
}

/// A compact volume control (speaker toggle + slider) for the Now Playing area,
/// backed by the shared VolumeService.
struct VolumeSliderView: View {
    @ObservedObject var volume: VolumeService

    var body: some View {
        HStack(spacing: 6) {
            Button { volume.toggleMute() } label: {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(width: 16)
            }
            .buttonStyle(.plain)

            Slider(
                value: Binding(
                    get: { Double(volume.volume) },
                    set: { volume.setVolume(Float($0)) }
                ),
                in: 0...1
            )
            .controlSize(.mini)
            .disabled(!volume.isAvailable)
        }
        .frame(maxWidth: .infinity)
    }

    private var icon: String {
        if volume.isMuted || volume.volume <= 0.001 { return "speaker.slash.fill" }
        return volume.volume < 0.5 ? "speaker.wave.1.fill" : "speaker.wave.2.fill"
    }
}

// MARK: - Expanded

/// A one-line status for the companion card footer.
struct CompanionStatus {
    var icon: String = "heart"
    var title: String = "Keep coding!"
    var detail: String = ""
}

/// The home "Summary" screen, like the games': the partner on its platform with a
/// Poké Ball name plate, a Dex/Type/Level/EXP info table, and today's status in the
/// in-game text box.
struct PokemonExpandedView: View {
    let pokemon: OwnedPokemon?
    var commitsToday: Int = 0
    var charactersToday: Int = 0
    var bounceTick: Int = 0
    var status: CompanionStatus = CompanionStatus()
    /// Candy feeding (nil hides the button).
    var candy: Int? = nil
    var feedCost: Int = 1
    var canFeed: Bool = false
    var onFeed: () -> Void = {}
    /// Regions where this Pokémon entered the Hall of Fame (Champion Ribbon).
    var championRegions: [String] = []
    var levels: LevelService = LevelService()
    var animationsEnabled: Bool = true

    private var tint: Color { pokemon?.typeColor ?? PokeColors.primary }

    var body: some View {
        VStack(spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
                portrait
                infoTable
            }
            .padding(10)
            .gamePanel(tint: tint, glow: UnitPoint(x: 0.14, y: 0.6), strength: 0.8)

            PokeDialogBox(text: status.detail.isEmpty ? status.title : "\(status.title) \(status.detail)")
                .frame(height: 44)
        }
        .padding(.horizontal, 14)
        .padding(.top, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// Name plate + partner on its platform.
    private var portrait: some View {
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                PokeballView(size: 11)
                Text(pokemon?.displayName ?? "—")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.7)
                if let pokemon, pokemon.isShiny {
                    Image(systemName: "sparkles").font(.system(size: 9)).foregroundStyle(.yellow)
                }
                if !championRegions.isEmpty {
                    ChampionRibbon(regions: championRegions)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(Color.black.opacity(0.4)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.5), lineWidth: 1))
            PokemonStage(path: pokemon?.spriteLocalPath, types: pokemon?.types ?? [], size: 80,
                         idle: animationsEnabled)
                .pokemonBounce(on: bounceTick, anchor: .bottom)
        }
        .frame(width: 128)
    }

    private var infoTable: some View {
        let level = pokemon?.level ?? 1
        let current = pokemon?.currentXP ?? 0
        let needed = max(1, levels.xpToNext(level: level))
        let isMax = level >= levels.maxLevel
        return VStack(alignment: .leading, spacing: 3) {
            SummaryRow(label: "No.") {
                Text(pokemon.map { String(format: "%03d", $0.speciesID) } ?? "—")
                    .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
            }
            SummaryRow(label: "Type") {
                HStack(spacing: 3) { ForEach(pokemon?.types ?? [], id: \.self) { TypeChip(type: $0) } }
            }
            SummaryRow(label: "Level") {
                HStack(spacing: 6) {
                    Text("\(level)").font(.system(size: 11, weight: .heavy, design: .rounded).monospacedDigit())
                    if let pokemon, pokemon.prestige > 0 {
                        Label("\(pokemon.prestige)", systemImage: "star.fill").labelStyle(CompactIconLabelStyle())
                            .font(.system(size: 9, weight: .bold)).foregroundStyle(.yellow)
                    }
                    Spacer(minLength: 4)
                    if candy != nil, !isMax {
                        FeedCandyButton(cost: feedCost, enabled: canFeed, action: onFeed)
                    }
                }
            }
            SummaryRow(label: "Exp.") {
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(isMax ? "MAX" : "\(current) / \(needed)")
                            .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                        Spacer()
                        if !isMax {
                            Text("To next Lv. \(needed - current)")
                                .font(.system(size: 8, weight: .semibold)).foregroundStyle(.secondary)
                        }
                    }
                    GameBar(fraction: isMax ? 1 : Double(current) / Double(needed), colors: PokeGameColors.exp, height: 4)
                }
            }
            SummaryRow(label: "Today") {
                HStack(spacing: 8) {
                    Label("\(commitsToday)", systemImage: "arrow.triangle.branch")
                    Label("\(charactersToday.formatted())", systemImage: "keyboard")
                        .contentTransition(.numericText())
                    if let candy {
                        Label("\(candy)", systemImage: "birthday.cake.fill").foregroundStyle(PokeColors.lilac)
                    }
                }
                .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One row of the summary table: a label cell + value, like the games' info panes.
private struct SummaryRow<Value: View>: View {
    let label: String
    @ViewBuilder var value: Value

    var body: some View {
        HStack(spacing: 8) {
            Text(label.uppercased())
                .font(.system(size: 8, weight: .black, design: .rounded))
                .tracking(0.5)
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 44, alignment: .leading)
                .padding(.vertical, 3).padding(.leading, 6)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(PokeGameColors.run.opacity(0.35)))
            value
            Spacer(minLength: 0)
        }
        .padding(.trailing, 6)
        .frame(minHeight: 22)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white.opacity(0.04)))
    }
}

/// A game-style activity stat tile (commits / chars typed).
struct StatCard: View {
    let icon: String
    let value: Int
    let label: String
    var animatesValue: Bool = false
    var tint: Color = PokeColors.primary

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 22, height: 22)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white.opacity(0.06)))
            VStack(alignment: .leading, spacing: 0) {
                Text("\(value)")
                    .font(.system(size: 15, weight: .heavy).monospacedDigit())
                    .contentTransition(animatesValue ? .numericText() : .identity)
                Text(label.uppercased()).font(.system(size: 7, weight: .bold)).tracking(0.4).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .gameTile(tint: tint)
    }
}

/// The Champion Ribbon, earned by Pokémon on a Hall of Fame team.
struct ChampionRibbon: View {
    let regions: [String]
    var size: CGFloat = 11

    var body: some View {
        Image(systemName: "rosette")
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(LinearGradient(colors: [Color(hex: 0xFDE68A), Color(hex: 0xD97706)], startPoint: .top, endPoint: .bottom))
            .help("Champion Ribbon — Hall of Fame: \(Array(Set(regions)).sorted().joined(separator: ", "))")
    }
}
