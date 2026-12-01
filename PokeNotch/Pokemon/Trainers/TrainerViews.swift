//
//  TrainerViews.swift
//  PokeNotch
//
//  The Trainer tab (your Trainer Card in the notch + picking your look) and the
//  "Youngster Joey wants to battle!" screen of a random trainer battle.
//

import SwiftUI

// MARK: - Trainer tab

/// Home tab: your card — your trainer and partner, your record, running items.
struct TrainerTabView: View {
    @EnvironmentObject var game: GameStore
    @State private var picking = false
    @State private var cardMessage: String?

    static let windowHeight: CGFloat = 144
    static let itemsHeight: CGFloat = 42

    var body: some View {
        Group {
            if picking {
                TrainerPicker(characters: game.trainerLooks, selected: game.trainerSpriteID) { id in
                    game.chooseTrainer(id)
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { picking = false }
                } onBack: {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { picking = false }
                }
            } else {
                card
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { if !game.hasChosenTrainer { picking = true } }
    }

    private var card: some View {
        VStack(spacing: 6) {
            HStack(alignment: .top, spacing: 6) {
                portrait.frame(width: 200, height: Self.windowHeight)
                record.frame(maxWidth: .infinity).frame(height: Self.windowHeight)
            }
            TimelineView(.periodic(from: .now, by: 30)) { timeline in
                itemsBar(now: timeline.date)
            }
            .frame(height: Self.itemsHeight)
        }
    }

    // MARK: Portrait: you and your partner

    private var portrait: some View {
        let partner = game.activePokemon()
        return ZStack {
            TrainerBackdrop(color: PokeUI.blue)
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    Text(game.trainerName)
                        .font(.poke(13.5)).foregroundStyle(PokeUI.text).pokeTextShadow()
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Spacer(minLength: 2)
                    Button("Change") { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { picking = true } }
                        .buttonStyle(PokeMiniButtonStyle())
                        .help("Choose how you look")
                }
                .padding(.horizontal, 9).padding(.top, 7)
                Spacer(minLength: 0)
                // You and your partner to scale (real heights; see RealSize).
                Group {
                if let partner, let meters = game.heightMeters(pokemonID: partner.pokemonID) {
                    let h = RealSize.heights([RealSize.trainerMeters, meters], budget: 92)
                    HStack(alignment: .bottom, spacing: 6) {
                        TrainerSprite(id: game.trainerSpriteID, figureHeight: h[0])
                        HeightSprite(path: partner.spriteLocalPath, height: h[1], maxWidth: 120, flipped: true)
                            .pokemonIdle(amplitude: 1, period: 1.8)
                            .help("\(partner.displayName): \(meters.formatted(.number.precision(.fractionLength(1)))) m")
                    }
                    .padding(.bottom, 4)
                } else {
                    // Until its height is known (first time, offline): the usual sizes.
                    HStack(alignment: .bottom, spacing: -10) {
                        TrainerSprite(id: game.trainerSpriteID, size: 96)
                            .zIndex(1)
                        if let partner {
                            SpriteImage(path: partner.spriteLocalPath, size: 38, grounded: true)
                                .scaleEffect(x: -1, y: 1)
                                .pokemonIdle(amplitude: 1, period: 1.8)
                                .padding(.bottom, 5)
                        }
                    }
                }
                }
                .padding(.bottom, 6)
            }
        }
        .pokeWindow()
        .task(id: partner?.pokemonID) {
            if let id = partner?.pokemonID { await game.ensureHeights([id]) }
        }
    }

    // MARK: Record

    private var record: some View {
        let progress = game.xp.playerProgress()
        let rows: [(String, String)] = [
            ("IDNo.", TrainerCardData.idNumber(from: progress.createdAt)),
            ("Pokédex", "\(game.extras.state.caughtSpecies.count)"),
            ("Badges", "\(game.badges.count)"),
            ("Trainers", "\(game.trainer.defeated) beaten"),
            ("Eggs", "\(game.nursery.hatchedTotal) hatched"),
            ("Streak", "\(game.productivityStreak()) day\(game.productivityStreak() == 1 ? "" : "s")"),
            ("Started", progress.createdAt.formatted(.dateTime.day().month(.abbreviated).year())),
        ]
        return VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                HStack(spacing: 5) {
                    Text(row.0.uppercased())
                        .font(.poke(9.5)).foregroundStyle(PokeUI.text).pokeTextShadow()
                        .frame(width: 78, height: 18, alignment: .leading)
                        .padding(.leading, 9)
                        .background(PokeUI.cell.opacity(index.isMultiple(of: 2) ? 1 : 0.82))
                    Text(row.1)
                        .font(.poke(10.5).monospacedDigit()).foregroundStyle(PokeUI.text).pokeTextShadow()
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                }
                .frame(height: 18)
                .background(index.isMultiple(of: 2) ? PokeUI.panelAlt : PokeUI.panel)
                .padding(.horizontal, 5)
            }
        }
        .padding(.vertical, 6)
        .frame(maxHeight: .infinity, alignment: .top)
        .pokeWindow()
    }

    // MARK: Items

    private func itemsBar(now: Date) -> some View {
        let boosts = game.activeBoosts(now: now)
        return HStack(spacing: 8) {
            Text("ITEMS").font(.poke(9.5)).foregroundStyle(PokeUI.gold).pokeTextShadow()
            if boosts.isEmpty {
                Text("Beat the trainers who challenge you for X Speed, X Attack, Lucky Eggs and Eggs.")
                    .font(.poke(9.5)).foregroundStyle(PokeUI.dim)
                    .lineLimit(2).minimumScaleFactor(0.8)
            } else {
                ForEach(boosts, id: \.kind) { boost in
                    BoostTag(boost: boost, now: now)
                }
            }
            Spacer(minLength: 4)
            Button("Save card") { cardMessage = game.exportTrainerCard() }
                .buttonStyle(PokeMiniButtonStyle())
                .help(cardMessage ?? "Save your Trainer Card as an image")
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .pokeWindow(fill: Color(hex: 0x1A2438))
    }
}

/// A running item: its name, what it does and the time left.
struct BoostTag: View {
    let boost: TimedBoost
    let now: Date

    var body: some View {
        let minutes = max(1, Int((boost.until.timeIntervalSince(now) / 60).rounded(.up)))
        VStack(alignment: .leading, spacing: 1) {
            Text(boost.kind.itemName.uppercased())
                .font(.poke(9.5)).foregroundStyle(PokeUI.text).pokeTextShadow()
            Text("\(boost.kind.effect) · \(minutes)m")
                .font(.poke(8.5).monospacedDigit()).foregroundStyle(PokeUI.gold)
        }
        .padding(.horizontal, 6).padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: 4).fill(PokeUI.cell.opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(PokeUI.keyline, lineWidth: 1))
        .help("\(boost.kind.itemName): \(boost.kind.effect) for \(minutes) more minute\(minutes == 1 ? "" : "s")")
    }
}

/// Wall + floor behind you and your partner.
private struct TrainerBackdrop: View {
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            VStack(spacing: 0) {
                color.opacity(0.10)
                    .overlay(PokeUI.panel.opacity(0.75))
                    .frame(height: h * 0.68)
                Rectangle().fill(PokeUI.keyline.opacity(0.7)).frame(height: 1)
                PokeUI.panelAlt
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Picking your look

struct TrainerPicker: View {
    let characters: [PlayerCharacter]
    let selected: String
    let onPick: (String) -> Void
    let onBack: () -> Void

    /// Always three rows, so the grid fits the tab however many looks there are.
    private var columns: [GridItem] {
        let count = max(7, (characters.count + 2) / 3)
        return Array(repeating: GridItem(.flexible(), spacing: 4), count: count)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                SectionLabel(text: "Choose your look")
                Spacer()
                Button("Back", action: onBack).buttonStyle(PokeMiniButtonStyle())
            }
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(characters) { character in
                    PickerCell(character: character, selected: character.id == selected) {
                        onPick(character.id)
                    }
                }
            }
        }
    }

    private struct PickerCell: View {
        let character: PlayerCharacter
        let selected: Bool
        let action: () -> Void
        @State private var hovering = false

        /// Your own looks get a gold edge.
        private var idleStroke: Color { character.exclusive ? PokeUI.gold.opacity(0.7) : PokeUI.keyline }

        var body: some View {
            Button(action: action) {
                ZStack(alignment: .bottom) {
                    TrainerSprite(id: character.id, size: 52)
                        .padding(.bottom, 1)
                    if hovering || selected {
                        Text(character.name.uppercased())
                            .font(.poke(7.5)).foregroundStyle(PokeUI.text).pokeTextShadow()
                            .padding(.horizontal, 3)
                            .background(PokeUI.ink.opacity(0.55))
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(RoundedRectangle(cornerRadius: 5).fill(selected ? PokeUI.cell : PokeUI.panel))
                .overlay(RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(selected ? PokeUI.red : (hovering ? PokeUI.frame.opacity(0.7) : idleStroke),
                                  lineWidth: selected ? 2 : 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .help(character.exclusive ? "\(character.name) (only yours)" : character.name)
            .accessibilityLabel("\(character.name)\(selected ? ", chosen" : "")")
        }
    }
}

// MARK: - "X wants to battle!"

/// Takes over the opened notch while a trainer is waiting; becomes the battle
/// itself once you accept.
struct TrainerChallengeView: View {
    @EnvironmentObject var game: GameStore
    /// Closes the notch (after "Not now").
    var onClose: () -> Void = {}

    var body: some View {
        if let session = game.battle, game.challenge?.phase == .fighting {
            BattleArenaView(session: session)
        } else if let challenge = game.challenge, challenge.phase == .waiting {
            ChallengeIntro(challenge: challenge, onClose: onClose)
                .id(challenge.id)
        }
    }
}

private struct ChallengeIntro: View {
    @EnvironmentObject var game: GameStore
    let challenge: TrainerChallenge
    let onClose: () -> Void

    @State private var page = 0
    @State private var spotted = false
    @State private var walkedIn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var challenger: TrainerChallenger { challenge.challenger }
    private var pages: [String] {
        ["\(challenger.title) wants to battle!", "\(challenger.name): \(challenger.trainerClass.greeting)"]
    }

    var body: some View {
        VStack(spacing: 6) {
            arena
            HStack(spacing: 8) {
                PokeDialogBox(text: pages[min(page, pages.count - 1)], hasMore: page < pages.count - 1) {
                    if page < pages.count - 1 { page += 1 }
                }
                VStack(spacing: 4) {
                    Button("Battle") { Task { await game.startChallengeBattle() } }
                        .buttonStyle(.game(PokeGameColors.fight, compact: true))
                        .disabled(game.isBusy)
                    Button("Not now") { game.declineChallenge(); onClose() }
                        .buttonStyle(.gameSecondary(PokeGameColors.run, compact: true))
                }
                .frame(width: 92)
            }
            .frame(height: 50)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            if reduceMotion { walkedIn = true; spotted = true; return }
            withAnimation(.easeOut(duration: 0.45)) { walkedIn = true }
            try? await Task.sleep(for: .milliseconds(500))
            withAnimation(.spring(response: 0.25, dampingFraction: 0.5)) { spotted = true }
            try? await Task.sleep(for: .milliseconds(1800))
            if page == 0 { page = 1 }
        }
    }

    private var arena: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let partner = game.activePokemon()
            let partnerColor = partner?.typeColor ?? PokeUI.blue
            ZStack {
                ArenaBackground(left: partnerColor, right: PokeUI.red)
                    .frame(width: w, height: h)

                // The trainer who spotted you, with the "!" over their head.
                BattlePlatform(color: PokeUI.red, width: 120)
                    .position(x: w * 0.72, y: h * 0.80)
                // To scale with your partner when its height is known (see RealSize).
                let scaled = partner.flatMap { game.heightMeters(pokemonID: $0.pokemonID) }
                    .map { RealSize.heights([RealSize.trainerMeters, $0], budget: 92) }
                Group {
                    if let scaled {
                        TrainerSprite(id: challenger.trainerClass.sprite, flipped: false, figureHeight: scaled[0])
                            .frame(width: 120, height: 92, alignment: .bottom)
                            .position(x: w * 0.72, y: h * 0.80 + 4 - 46)
                    } else {
                        TrainerSprite(id: challenger.trainerClass.sprite, size: 104, flipped: false)
                            .position(x: w * 0.72, y: h * 0.80 - 48)
                    }
                }
                    .offset(x: walkedIn ? 0 : 160)
                    .opacity(walkedIn ? 1 : 0)
                EmoteBalloon(kind: .exclaim, size: 32)
                    .scaleEffect(spotted ? 1 : 0.1, anchor: UnitPoint(x: 0.25, y: 1))
                    .opacity(spotted ? 1 : 0)
                    .position(x: w * 0.72 + 34, y: h * 0.80 - 100)

                // You (your partner), facing them.
                BattlePlatform(color: partnerColor, width: 96)
                    .position(x: w * 0.22, y: h * 0.92)
                if let partner, let scaled {
                    HeightSprite(path: partner.spriteLocalPath, height: scaled[1], maxWidth: 130, flipped: true)
                        .pokemonIdle(amplitude: 1.2, period: 1.4)
                        .frame(width: 130, height: 92, alignment: .bottom)
                        .position(x: w * 0.22, y: h * 0.92 - 1 - 46)
                } else if let partner {
                    SpriteImage(path: partner.spriteLocalPath, size: 58, grounded: true)
                        .scaleEffect(x: -1, y: 1)
                        .pokemonIdle(amplitude: 1.2, period: 1.4)
                        .position(x: w * 0.22, y: h * 0.92 - 30)
                }

                trainerPlate
                    .position(x: w * 0.27, y: 26)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(PokeUI.frame.opacity(0.85), lineWidth: 1.5))
        }
    }

    /// Name, party (as Poké Balls) and level — like the games' trainer intro.
    private var trainerPlate: some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            let left = max(1, Int((challenge.expiresAt.timeIntervalSince(timeline.date) / 60).rounded(.up)))
            VStack(alignment: .leading, spacing: 3) {
                Text(challenger.title.uppercased())
                    .font(.poke(11)).foregroundStyle(PokeUI.text).pokeTextShadow()
                    .lineLimit(1).minimumScaleFactor(0.7)
                HStack(spacing: 3) {
                    ForEach(0..<challenger.team.count, id: \.self) { _ in PokeballView(size: 10) }
                    Text("Lv\(challenger.level)").font(.poke(9.5).monospacedDigit())
                        .foregroundStyle(PokeUI.text).pokeTextShadow()
                        .padding(.leading, 4)
                    Spacer(minLength: 4)
                    Text("Leaves in \(left)m").font(.poke(8.5).monospacedDigit()).foregroundStyle(PokeUI.dim)
                }
            }
            .padding(.horizontal, 9).padding(.vertical, 5)
            .frame(width: 200, alignment: .leading)
            .pokeWindow(fill: PokeUI.panel.opacity(0.92))
        }
    }
}
