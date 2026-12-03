//
//  PokemonSummaryView.swift
//  PokeNotch
//
//  The DS games' Summary screen for any of your Pokémon (opened from the Party
//  or the PC Box): its portrait window on the left (▲ ▼ step to the next one)
//  and three pages on the right, flipped with ◀ ▶ — POKÉMON INFO, POKÉMON
//  SKILLS and BATTLE MOVES. "Change" on the moves page opens the move picker.
//

import SwiftUI

struct PokemonSummaryView: View {
    @EnvironmentObject var game: GameStore
    let mon: OwnedPokemon
    let onBack: () -> Void
    /// Step to the previous (-1) / next (+1) Pokémon of the list it came from.
    var onStep: ((Int) -> Void)?

    enum Page: Int, CaseIterable {
        case info, skills, moves

        var title: String {
            switch self {
            case .info: "POKÉMON INFO"
            case .skills: "POKÉMON SKILLS"
            case .moves: "BATTLE MOVES"
            }
        }
    }

    @State private var page: Page
    @State private var editingMoves = false
    @State private var base: BaseStats?
    @State private var moves: [BattleMove] = []

    private let levels = LevelService()

    init(mon: OwnedPokemon, page: Page = .info, onBack: @escaping () -> Void, onStep: ((Int) -> Void)? = nil) {
        self.mon = mon
        self.onBack = onBack
        self.onStep = onStep
        _page = State(initialValue: page)
    }

    var body: some View {
        Group {
            if editingMoves {
                MovePicker(mon: mon) {
                    editingMoves = false
                    Task { moves = await game.battleMoves(for: mon) }
                }
            } else {
                VStack(spacing: 5) {
                    header
                    HStack(alignment: .top, spacing: 6) {
                        portrait.frame(width: 196)
                        pageWindow
                    }
                    .frame(maxHeight: .infinity)
                }
            }
        }
        .task(id: mon.uuid) {
            base = game.extras.state.baseStats[mon.pokemonID]
            moves = await game.battleMoves(for: mon)
            if base == nil { base = await game.baseStats(pokemonID: mon.pokemonID) }
        }
    }

    // MARK: Header: Back · ◀ PAGE ▶ · page dots

    private var header: some View {
        HStack(spacing: 8) {
            Button("Back", action: onBack).buttonStyle(PokeMiniButtonStyle())
            PokePagePlate(title: page.title, width: 210,
                          onPrevious: { flip(-1) }, onNext: { flip(1) })
            HStack(spacing: 4) {
                ForEach(Page.allCases, id: \.self) { p in
                    Circle().fill(p == page ? PokeUI.red : PokeUI.keyline)
                        .overlay(Circle().strokeBorder(PokeUI.ink.opacity(0.6), lineWidth: 0.75))
                        .frame(width: 7, height: 7)
                        .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { page = p } }
                }
            }
            Spacer(minLength: 4)
            Text(whereItIs).font(.poke(9)).foregroundStyle(PokeUI.gold).pokeTextShadow()
        }
        .frame(height: 22)
    }

    private func flip(_ by: Int) {
        let all = Page.allCases
        withAnimation(.easeOut(duration: 0.15)) {
            page = all[(page.rawValue + by + all.count) % all.count]
        }
    }

    private var whereItIs: String {
        if mon.isActive { return "YOUR PARTNER" }
        if mon.expeditionID != nil { return "ON AN EXPEDITION" }
        return mon.inTeam ? "IN YOUR PARTY" : "IN THE PC BOX"
    }

    // MARK: Portrait

    private var portrait: some View {
        let types = mon.types
        let regions = game.championRegions(of: mon)
        return ZStack {
            PortraitBackdrop(color: TypePalette.color(types.first ?? "normal"))
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    PokeballView(size: 11)
                    Text(mon.displayName).font(.poke(13)).foregroundStyle(PokeUI.text).pokeTextShadow()
                        .lineLimit(1).minimumScaleFactor(0.6)
                    if mon.isShiny { ShinyStar().fill(PokeUI.gold).frame(width: 9, height: 9).accessibilityLabel("Shiny") }
                    if !regions.isEmpty { ChampionRibbon(regions: regions, size: 12) }
                    Spacer(minLength: 2)
                    LevelText(level: mon.level, size: 12)
                }
                .padding(.horizontal, 9).padding(.top, 8)
                Spacer(minLength: 0)
                PokemonStage(path: mon.spriteLocalPath, types: types, size: 70)
                    .contentShape(Rectangle())
                    .onTapGesture { game.playCry(pokemonID: mon.pokemonID, volume: 0.3, clicked: true) }
                    .help("Hear \(mon.displayName)'s cry")
                    .accessibilityLabel("\(mon.displayName). Hear its cry")
                    .accessibilityAddTraits(.isButton)
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    FriendshipHearts(affection: game.affection(of: mon))
                    Spacer(minLength: 2)
                    if let onStep {
                        stepButton(up: true) { onStep(-1) }
                        stepButton(up: false) { onStep(1) }
                    }
                }
                .frame(height: 20)
                .padding(.horizontal, 9).padding(.bottom, 6)
            }
        }
        .pokeWindow()
    }

    private func stepButton(up: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            PokeArrow(color: PokeUI.frame, size: 8)
                .rotationEffect(.degrees(up ? -90 : 90))
                .frame(width: 18, height: 18)
                .background(RoundedRectangle(cornerRadius: 4).fill(PokeUI.panelAlt))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(PokeUI.keyline, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(up ? "Previous Pokémon" : "Next Pokémon")
        .accessibilityLabel(up ? "Previous Pokémon" : "Next Pokémon")
    }

    // MARK: Pages

    private var pageWindow: some View {
        VStack(spacing: 0) {
            switch page {
            case .info: infoPage
            case .skills: skillsPage
            case .moves: movesPage
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .pokeWindow()
    }

    private var infoPage: some View {
        let progress = game.xp.playerProgress()
        return Group {
            InfoRow(label: "No.", index: 0) {
                Text(String(format: "%03d", mon.speciesID)).font(.poke(12))
                Spacer(minLength: 4)
                if mon.prestige > 0 {
                    HStack(spacing: 2) {
                        Image(systemName: "star.fill").font(.system(size: 8, weight: .bold))
                        Text("\(mon.prestige)").font(.poke(11))
                    }
                    .foregroundStyle(PokeUI.gold)
                    .help("Prestige \(mon.prestige)")
                }
            }
            InfoRow(label: "Type", index: 1) {
                HStack(spacing: 3) { ForEach(mon.types, id: \.self) { TypeChip(type: $0) } }
                Spacer(minLength: 0)
            }
            InfoRow(label: "OT", index: 2) {
                Text(game.trainerName).font(.poke(12)).foregroundStyle(Color(hex: 0x8CC4FF))
                Spacer(minLength: 0)
            }
            InfoRow(label: "ID No.", index: 3) {
                Text(TrainerCardData.idNumber(from: progress.createdAt)).font(.poke(12).monospacedDigit())
                Spacer(minLength: 0)
            }
            InfoRow(label: "Caught", index: 4) {
                Text(mon.acquiredAt.formatted(.dateTime.day().month(.abbreviated).year())).font(.poke(11.5))
                Spacer(minLength: 0)
            }
            InfoRow(label: "Friendship", index: 5) {
                Text(Self.friendshipLine(BondRules.hearts(game.affection(of: mon)))).font(.poke(11))
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            if let form = formLine {
                InfoRow(label: "Form", index: 6) {
                    Text(form).font(.poke(11)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    /// The form a Key Item gave it, and who's inside.
    private var formLine: String? {
        if let inside = game.fusedPartner(of: mon) { return "\(inside.displayName) (Lv \(inside.level)) is inside." }
        guard let form = game.currentForm(of: mon), let item = KeyItems.item(form.item) else { return nil }
        if form.sharesID { return item.id.hasSuffix("-drive") ? item.name : "\(form.label) type" }
        return form.name
    }

    /// The games' friendship checker, by hearts.
    static func friendshipLine(_ hearts: Int) -> String {
        switch hearts {
        case 5: "It adores you!"
        case 4: "It likes you a lot."
        case 3: "It's quite friendly."
        case 2: "It's getting friendly."
        case 1: "It's getting used to you."
        default: "It doesn't know you yet."
        }
    }

    private var skillsPage: some View {
        let stats = base.map { BattleStats.compute(base: $0, level: mon.level, prestige: mon.prestige) }
        let rows: [(String, Int?)] = [
            ("HP", stats?.maxHP), ("Attack", stats?.attack), ("Defense", stats?.defense),
            ("Sp. Atk", stats?.spAttack), ("Sp. Def", stats?.spDefense), ("Speed", stats?.speed),
        ]
        let top = rows.compactMap(\.1).max() ?? 1
        let needed = max(1, levels.xpToNext(level: mon.level))
        let isMax = mon.level >= levels.maxLevel
        return Group {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                InfoRow(label: row.0, index: index) {
                    Text(row.1.map(String.init) ?? "—").font(.poke(12).monospacedDigit())
                        .frame(width: 34, alignment: .trailing)
                    GameBar(fraction: Double(row.1 ?? 0) / Double(max(1, top)),
                            colors: [index == 0 ? PokeUI.green : PokeUI.blue], height: 4)
                }
            }
            HStack(spacing: 6) {
                ExpStrip(fraction: isMax ? 1 : Double(mon.currentXP) / Double(needed), height: 5)
                Text(isMax ? "MAX" : "\((needed - mon.currentXP).formatted()) to Lv\(mon.level + 1)")
                    .font(.poke(8.5).monospacedDigit()).foregroundStyle(PokeUI.dim)
            }
            .padding(.horizontal, 9).padding(.top, 6)
        }
    }

    private var movesPage: some View {
        let picked = !game.chosenMoves(for: mon).isEmpty
        return Group {
            ForEach(0..<4, id: \.self) { i in
                InfoRow(label: "Move \(i + 1)", index: i) {
                    if i < moves.count {
                        let move = moves[i]
                        TypeIcon(type: move.type, size: 12)
                        Text(move.displayName).font(.poke(11)).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength: 2)
                        Text(move.physical ? "PHY" : "SPE").font(.poke(8)).foregroundStyle(PokeUI.dim)
                        Text("\(move.power)").font(.poke(10).monospacedDigit()).frame(width: 24, alignment: .trailing)
                    } else {
                        Text("—").font(.poke(11)).foregroundStyle(PokeUI.dim)
                        Spacer(minLength: 0)
                    }
                }
            }
            HStack(spacing: 6) {
                Text(picked ? "PICKED BY YOU" : "PICKED AUTOMATICALLY")
                    .font(.poke(8.5)).foregroundStyle(picked ? PokeUI.gold : PokeUI.dim)
                Spacer(minLength: 2)
                Button("Change") { editingMoves = true }
                    .buttonStyle(PokeMiniButtonStyle())
                    .help("Pick the four moves \(mon.displayName) battles with")
            }
            .padding(.horizontal, 9).padding(.top, 7)
        }
    }
}
