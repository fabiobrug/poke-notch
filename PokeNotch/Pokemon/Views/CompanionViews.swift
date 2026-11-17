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
    /// What the partner is doing (runs, naps, sleeps, hops…).
    var activity: CompanionActivity = .idle
    /// Bumped for a one-shot hop (commit, waking up).
    var hopTick: Int = 0
    /// Bumped on each pet (heart balloon).
    var petTick: Int = 0

    var body: some View {
        PartnerSprite(path: spritePath, size: spriteSize, activity: activity, bounceTick: bounceTick,
                      hopTick: hopTick, petTick: petTick, animationsEnabled: animationsEnabled,
                      balloonSize: 11, paceDistance: 5)
            .background {
                if let pendingGlow {
                    LoopingPhase(period: 1.8, active: animationsEnabled && activity != .busy) { p in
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
            .accessibilityElement()
            .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        switch activity {
        case .sleeping: "Your partner is asleep"
        case .napping: "Your partner is napping"
        case .running: "Your partner is running"
        case .busy: "Your partner is waiting quietly"
        case .dancing: "Your partner is dancing"
        default: "Your partner"
        }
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

    var body: some View {
        ZStack {
            if isPlaying && animationsEnabled {
                LoopingPhase(period: 2.2) { p in
                    ZStack {
                        Image(systemName: "music.note")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                            .offset(x: 20, y: -18 - 8 * p).opacity(0.8 - 0.6 * p)
                        Image(systemName: "music.note")
                            .font(.system(size: 8)).foregroundStyle(.secondary)
                            .offset(x: -18, y: -12 - 8 * p).opacity(0.2 + 0.5 * p)
                    }
                }
                .allowsHitTesting(false)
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
    /// Friendship 0…255 (nil hides the hearts).
    var affection: Int? = nil
    var activity: CompanionActivity = .idle
    var timeOfDay: TimeOfDay = .day
    var petTick: Int = 0
    var hopTick: Int = 0
    var onPet: () -> Void = {}
    /// Extra content under the portrait (Mega Evolution controls).
    var accessory: AnyView? = nil
    /// The partner's Mega form during a Mega Surge.
    var megaForm: MegaForm? = nil
    var megaFlashTick: Int = 0

    private var shownName: String { megaForm?.displayName ?? pokemon?.displayName ?? "—" }
    private var shownTypes: [String] { megaForm?.types ?? pokemon?.types ?? [] }
    private var shownSprite: String? {
        guard let megaForm else { return pokemon?.spriteLocalPath }
        return (pokemon?.isShiny == true ? megaForm.shinySpritePath : nil) ?? megaForm.spritePath ?? pokemon?.spriteLocalPath
    }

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
            PartnerNamePlate(name: shownName, typeColor: TypePalette.color(shownTypes.first ?? "normal"),
                             shiny: pokemon?.isShiny == true, championRegions: championRegions)
            PokemonStage(path: shownSprite, types: shownTypes, size: 80,
                         idle: animationsEnabled && !activity.isResting)
                .overlay { MegaBurst(tick: megaFlashTick, size: 80).allowsHitTesting(false) }
                .saturation(activity.isResting ? 0.7 : 1)
                .pokemonBounce(on: bounceTick, anchor: .bottom)
                .pokemonHop(on: hopTick, height: 9)
                .overlay(alignment: .top) { HeartBurst(tick: petTick).allowsHitTesting(false) }
                .overlay(alignment: .topTrailing) {
                    if let emote = EmoteKind.for(activity) {
                        LoopingPhase(period: 1.6, curve: .linear, active: animationsEnabled) { phase in
                            EmoteBalloon(kind: emote, size: 20, phase: phase)
                        }
                        .offset(x: -10, y: 4)
                        .transition(.scale(scale: 0.2, anchor: .bottomLeading).combined(with: .opacity))
                        .allowsHitTesting(false)
                    }
                }
                .animation(.spring(response: 0.3, dampingFraction: 0.6), value: activity)
                .contentShape(Rectangle())
                .onTapGesture(perform: onPet)
                .help("Pet \(pokemon?.displayName ?? "your partner")")
                .accessibilityLabel("\(pokemon?.displayName ?? "Partner"), level \(pokemon?.level ?? 1). Pet it")
                .accessibilityAddTraits(.isButton)
            if let affection {
                FriendshipHearts(affection: affection, timeOfDay: timeOfDay)
            }
            if let accessory { accessory }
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
                HStack(spacing: 3) { ForEach(shownTypes, id: \.self) { TypeChip(type: $0) } }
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
/// The Champion Ribbon: a small flat rosette with two tails, drawn like the games'
/// ribbon icons (solid colours, dark outline — no gradients).
struct ChampionRibbon: View {
    let regions: [String]
    var size: CGFloat = 12

    var body: some View {
        RibbonMark()
            .frame(width: size * 0.8, height: size)
            .help("Champion Ribbon — Hall of Fame: \(Array(Set(regions)).sorted().map(\.capitalized).joined(separator: ", "))")
            .accessibilityLabel("Champion Ribbon")
    }
}

struct RibbonMark: View {
    private let outline = Color(hex: 0x2A1F0E)
    private let gold = Color(hex: 0xE7B93E)
    private let goldLight = Color(hex: 0xF6DA7A)
    private let red = Color(hex: 0xC2412D)
    private let redDark = Color(hex: 0x8E2A1C)

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let d = min(w, h * 0.62)
            ZStack(alignment: .top) {
                // Tails
                RibbonTail().fill(redDark).frame(width: d * 0.42, height: h * 0.5)
                    .rotationEffect(.degrees(18), anchor: .top).offset(x: d * 0.14, y: d * 0.55)
                RibbonTail().fill(red).frame(width: d * 0.42, height: h * 0.5)
                    .rotationEffect(.degrees(-18), anchor: .top).offset(x: -d * 0.14, y: d * 0.55)
                // Rosette
                Circle().fill(gold).overlay(Circle().strokeBorder(outline, lineWidth: max(0.8, d * 0.1)))
                    .frame(width: d, height: d)
                Circle().fill(goldLight).frame(width: d * 0.42, height: d * 0.42).offset(y: d * 0.29)
            }
            .frame(width: w, height: h, alignment: .top)
        }
    }
}

/// A ribbon tail with the classic V notch at the bottom.
private struct RibbonTail: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - rect.width * 0.45))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// The partner's name, on the same slanted white plate as the PC Box's "BOX 1"
/// and the region plates (game Summary screen style): Poké Ball, name in heavy
/// italic, a type-coloured underline, shiny star and Champion Ribbon.
struct PartnerNamePlate: View {
    let name: String
    let typeColor: Color
    var shiny = false
    var championRegions: [String] = []

    var body: some View {
        HStack(spacing: 4) {
            Text(name)
                .font(.system(size: 13, weight: .black).italic())
                .foregroundStyle(Color(hex: 0x111111))
                .lineLimit(1).minimumScaleFactor(0.6)
            if shiny {
                ShinyStar().fill(Color(hex: 0xE0A21B)).frame(width: 9, height: 9)
                    .accessibilityLabel("Shiny")
            }
            if !championRegions.isEmpty {
                ChampionRibbon(regions: championRegions, size: 13)
            }
        }
        .padding(.leading, 18).padding(.trailing, 12)
        .frame(height: 21)
        .background(SlantedShape(slant: 0.45).fill(Color(hex: 0xF4F4F5)))
        .overlay(alignment: .bottom) { SlantedShape(slant: 0.45).fill(typeColor).frame(height: 3) }
        .overlay(alignment: .leading) { PokeballView(size: 13).offset(x: -3) }
        .frame(maxWidth: 124)
    }
}

/// The games' four-point shiny star.
struct ShinyStar: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        let inner = r * 0.32
        var p = Path()
        for i in 0..<8 {
            let angle = Double(i) * .pi / 4 - .pi / 2
            let radius = i.isMultiple(of: 2) ? r : inner
            let point = CGPoint(x: c.x + CGFloat(cos(angle)) * radius, y: c.y + CGFloat(sin(angle)) * radius)
            if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        p.closeSubpath()
        return p
    }
}


/// Five small hearts: the partner's friendship (affection / 51), plus the time of day.
struct FriendshipHearts: View {
    let affection: Int
    var timeOfDay: TimeOfDay = .day

    var body: some View {
        let hearts = BondRules.hearts(affection)
        HStack(spacing: 2) {
            ForEach(0..<5, id: \.self) { i in
                Image(systemName: i < hearts ? "heart.fill" : "heart")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(i < hearts ? Color(hex: 0xF0A3C4).opacity(0.9) : Color.white.opacity(0.25))
            }
            Image(systemName: timeOfDay.symbol)
                .font(.system(size: 7, weight: .bold))
                .foregroundStyle(.white.opacity(0.45))
                .padding(.leading, 3)
        }
        .help("Friendship \(affection)/\(BondRules.maxAffection) — \(BondRules.label(affection)) · \(timeOfDay.label)")
        .accessibilityElement()
        .accessibilityLabel("Friendship \(hearts) of 5 hearts. \(BondRules.label(affection))")
    }
}

/// Little hearts floating up when you pet your partner.
struct HeartBurst: View {
    let tick: Int
    @State private var progress: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                Image(systemName: "heart.fill")
                    .font(.system(size: i == 1 ? 11 : 8, weight: .bold))
                    .foregroundStyle(Color(hex: 0xF0A3C4))
                    .offset(x: CGFloat(i - 1) * 14, y: -progress * (22 + CGFloat(i % 2) * 8))
                    .opacity(Double(1 - progress))
            }
        }
        .onChange(of: tick) { _, _ in
            progress = 0
            withAnimation(.easeOut(duration: reduceMotion ? 0.3 : 0.9)) { progress = 1 }
        }
    }
}
