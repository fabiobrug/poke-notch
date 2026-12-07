//
//  BoxView.swift
//  PokeNotch
//
//  The PC Box, laid out like the games: on the left the selected Pokémon (name,
//  level, No., sprite, types) with a command menu (Make Partner, Give Candy,
//  Transfer); on the right the box itself — the "◀ BOX 1 ▶" plate over a
//  wallpaper and 30 slots (6×5) of the games' small icons, in National Dex order.
//

import SwiftUI

struct BoxView: View {
    @EnvironmentObject var game: GameStore

    static let columns = 6
    static let rows = 5
    static var perBox: Int { columns * rows }

    @State private var boxIndex = 0
    @State private var selectedID: UUID?
    @State private var query = ""
    @State private var confirmTransfer = false
    /// The Pokémon whose Summary is open (replaces the box meanwhile).
    @State private var summaryFor: UUID?

    var body: some View {
        let all = game.ownedInDexOrder()
        let filtered = TeamRosterFilter.apply(all, query: query)
        let boxCount = max(1, Int((Double(filtered.count) / Double(Self.perBox)).rounded(.up)))
        let box = min(boxIndex, boxCount - 1)
        let slice = Array(filtered.dropFirst(box * Self.perBox).prefix(Self.perBox))
        let selected = slice.first { $0.uuid == selectedID } ?? all.first { $0.uuid == selectedID } ?? slice.first

        Group {
            if let id = summaryFor, let index = filtered.firstIndex(where: { $0.uuid == id }) {
                // ▲ ▼ step through the Box in its order (search included).
                PokemonSummaryView(mon: filtered[index], onBack: { summaryFor = nil }) { step in
                    let next = filtered[(index + step + filtered.count) % filtered.count]
                    summaryFor = next.uuid
                    selectedID = next.uuid
                    boxIndex = (filtered.firstIndex { $0.uuid == next.uuid } ?? 0) / Self.perBox
                }
                .id(id)
            } else {
                HStack(alignment: .top, spacing: 6) {
                    BoxPreviewPanel(mon: selected) { summaryFor = $0.uuid }
                        .frame(width: 184)
                    boxWindow(slice, selected: selected, box: box, boxCount: boxCount)
                }
            }
        }
        .padding(.horizontal, 14)
        .frame(maxHeight: .infinity, alignment: .top)
        .onChange(of: query) { _, _ in boxIndex = 0 }
        .confirmationDialog(transferTitle, isPresented: $confirmTransfer) {
            Button("Transfer", role: .destructive) { game.transferAllDuplicates() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your best copy of each species, team members, favorites and shinies are kept.")
        }
    }

    private var transferTitle: String {
        let dupes = game.transferableDuplicates()
        return "Transfer \(dupes.count) duplicates for \(dupes.reduce(0) { $0 + CandyRules.transferValue(level: $1.level) }) candy?"
    }

    // MARK: Box window

    private func boxWindow(_ slice: [OwnedPokemon], selected: OwnedPokemon?, box: Int, boxCount: Int) -> some View {
        let wallpaper = BoxWallpaper.Theme.forBox(box)
        let dupes = game.transferableDuplicates().count
        // Read once per render, not once per slot (each asks the store).
        let teamFull = game.isTeamFull
        let hasLegendary = game.teamHasLegendary
        return VStack(spacing: 0) {
            // ◀ BOX 1 ▶ like every page plate in the app; search and dupes on the right.
            HStack(spacing: 6) {
                PokePagePlate(title: "BOX \(box + 1)", detail: "/\(boxCount)", accent: wallpaper.banner, width: 116,
                              onPrevious: { boxIndex = (box - 1 + boxCount) % boxCount },
                              onNext: { boxIndex = (box + 1) % boxCount })
                Spacer(minLength: 4)
                SearchField(text: $query, prompt: "Name or #")
                    .frame(width: 96)
                if dupes > 0 {
                    Button("Dupes \(dupes)") { confirmTransfer = true }
                        .buttonStyle(PokeMiniButtonStyle())
                        .help("Transfer duplicates for candy (keeps your best copy of each species)")
                }
            }
            .padding(.horizontal, 6)
            .frame(height: 30)
            .background(PokeUI.ink.opacity(0.45))

            // Rows share whatever height the window has, so the last row is never cut.
            GeometryReader { geo in
                let spacing: CGFloat = 2
                // Top 4, bottom 7: the window's frame takes ~5pt inside its edge.
                let rowHeight = floor((geo.size.height - 11 - spacing * CGFloat(Self.rows - 1)) / CGFloat(Self.rows))
                let columns = Array(repeating: GridItem(.flexible(), spacing: spacing), count: Self.columns)
                LazyVGrid(columns: columns, spacing: spacing) {
                    ForEach(0..<Self.perBox, id: \.self) { index in
                        if index < slice.count {
                            let mon = slice[index]
                            BoxSlot(mon: mon, selected: mon.uuid == selected?.uuid, height: rowHeight)
                                .accessibilityElement()
                                .accessibilityLabel("\(mon.displayName), level \(mon.level)\(mon.isShiny ? ", shiny" : "")\(mon.inTeam ? ", in team" : "")")
                                .accessibilityAddTraits(mon.uuid == selected?.uuid ? [.isButton, .isSelected] : .isButton)
                                // One tap only: a double-tap gesture made every click wait.
                                .onTapGesture { selectedID = mon.uuid }
                                .contextMenu {
                                    slotMenu(mon, partnerBlock: game.teamAddBlockReason(
                                        mon, teamFull: teamFull, hasLegendary: hasLegendary))
                                }
                        } else {
                            Color.clear.frame(height: rowHeight)
                        }
                    }
                }
                .padding(.horizontal, 6).padding(.top, 4)
            }
            .overlay {
                if slice.isEmpty {
                    Text(query.isEmpty ? "This Box is empty." : "No Pokémon match “\(query)”.")
                        .font(.poke(10)).foregroundStyle(PokeUI.text).pokeTextShadow()
                }
            }
        }
        .frame(maxHeight: .infinity)
        .background(BoxWallpaper(theme: wallpaper))
        .pokeWindow(fill: .clear, radius: 7)
    }

    @ViewBuilder
    private func slotMenu(_ mon: OwnedPokemon, partnerBlock: String?) -> some View {
        Button("Summary") { selectedID = mon.uuid; summaryFor = mon.uuid }
        // The partner joins the team, so the team's rules apply (six, one legendary).
        Button("Make Partner", systemImage: "heart.fill") { game.setActive(mon) }
            .disabled(partnerBlock != nil)
        if let partnerBlock { Text(partnerBlock) }
        Button("Give Candy (+1 Lv, \(game.feedCost(mon)) candy)", systemImage: "birthday.cake.fill") { game.feedCandy(mon) }
            .disabled(!game.canFeed(mon))
        Button(mon.favorite ? "Unmark" : "Mark as Favorite", systemImage: "star") { game.toggleFavorite(mon) }
        Divider()
        Button("Transfer (+\(CandyRules.transferValue(level: mon.level)) candy)",
               systemImage: "arrow.left.arrow.right", role: .destructive) { game.transfer(mon) }
            .disabled(!game.canTransfer(mon))
    }
}

/// A Box slot: the Pokémon's small menu icon (the games' Box look), with markers
/// for party / favorite / shiny.
private struct BoxSlot: View {
    let mon: OwnedPokemon
    let selected: Bool
    let height: CGFloat

    var body: some View {
        ZStack {
            if selected {
                RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.14))
                RoundedRectangle(cornerRadius: 4).strokeBorder(PokeUI.frame, lineWidth: 2)
            }
            PokemonIcon(pokemonID: mon.pokemonID, spritePath: mon.spriteLocalPath,
                        scale: min(1, max(0.6, (height - 2) / PokemonIconArt.pixelSize.height)))
                .offset(y: selected ? -1 : 0)
        }
        .frame(height: height)
        .overlay(alignment: .topLeading) {
            if mon.inTeam { PokeballView(size: 6).padding(2).help("In your party") }
        }
        .overlay(alignment: .topTrailing) {
            if mon.favorite { Image(systemName: "star.fill").font(.system(size: 6)).foregroundStyle(PokeUI.gold).padding(2) }
        }
        .overlay(alignment: .bottomTrailing) {
            if mon.isShiny { ShinyStar().fill(PokeUI.gold).frame(width: 6, height: 6).padding(2) }
        }
        .overlay(alignment: .leading) {
            if selected { PokeArrow(size: 7).offset(x: -4) }
        }
        .contentShape(Rectangle())
        .help(mon.displayName)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: selected)
    }
}

/// Box wallpapers: each box gets its own flat, dark theme with a Poké Ball
/// pattern — like the games' Forest / City / Desert… wallpapers.
struct BoxWallpaper: View {
    struct Theme {
        let base: Color
        let banner: Color

        static let all: [Theme] = [
            Theme(base: Color(hex: 0x1C3526), banner: Color(hex: 0x2F6B45)), // forest
            Theme(base: Color(hex: 0x172B40), banner: Color(hex: 0x2B5C8C)), // seafloor
            Theme(base: Color(hex: 0x382D1B), banner: Color(hex: 0x7A5C2C)), // desert
            Theme(base: Color(hex: 0x3A1D1D), banner: Color(hex: 0x8A3328)), // volcano
            Theme(base: Color(hex: 0x252A33), banner: Color(hex: 0x56606F)), // city
            Theme(base: Color(hex: 0x2A2138), banner: Color(hex: 0x5E4580)), // cave
        ]

        static func forBox(_ index: Int) -> Theme { all[index % all.count] }
    }

    var theme: Theme = Theme.all[0]

    var body: some View {
        ZStack {
            theme.base
            Canvas { context, size in
                let step: CGFloat = 24
                var y: CGFloat = 0
                var row = 0
                while y < size.height + step {
                    var x: CGFloat = row.isMultiple(of: 2) ? 0 : step / 2
                    while x < size.width + step {
                        let rect = CGRect(x: x - 6, y: y - 6, width: 12, height: 12)
                        context.stroke(PokeballOutline().path(in: rect), with: .color(.white.opacity(0.07)), lineWidth: 1)
                        x += step
                    }
                    y += step
                    row += 1
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// The selected Pokémon, like the games' Box preview: name and level, the
/// sprite on its stage, types, then a command menu with the ▶ cursor.
private struct BoxPreviewPanel: View {
    @EnvironmentObject var game: GameStore
    let mon: OwnedPokemon?
    let onSummary: (OwnedPokemon) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let mon {
                HStack(spacing: 4) {
                    Text(mon.displayName).font(.poke(13)).foregroundStyle(PokeUI.text).pokeTextShadow()
                        .lineLimit(1).minimumScaleFactor(0.7)
                    if mon.isShiny { ShinyStar().fill(PokeUI.gold).frame(width: 8, height: 8) }
                    let regions = game.championRegions(of: mon)
                    if !regions.isEmpty { ChampionRibbon(regions: regions, size: 11) }
                    Spacer(minLength: 2)
                    LevelText(level: mon.level, size: 11.5)
                }
                PokemonStage(path: mon.spriteLocalPath, types: mon.types, size: 50)
                    .frame(maxWidth: .infinity)
                    // No. (and "in party") and the favorite star ride on the stage's top
                    // corners, so the commands keep their room.
                    .overlay(alignment: .topLeading) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(String(format: "No.%03d", mon.speciesID)).font(.poke(9)).foregroundStyle(PokeUI.dim)
                            if mon.inTeam && !mon.isActive {
                                Text("IN PARTY").font(.poke(8)).foregroundStyle(PokeUI.gold)
                            }
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        Button { game.toggleFavorite(mon) } label: {
                            Image(systemName: mon.favorite ? "star.fill" : "star")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(mon.favorite ? PokeUI.gold : PokeUI.dim)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(mon.favorite ? "Unmark favorite" : "Mark as favorite")
                        .help(mon.favorite ? "Unmark" : "Mark as favorite (protects it from transfer)")
                    }
                HStack(spacing: 3) {
                    ForEach(mon.types, id: \.self) { TypeChip(type: $0) }
                    Spacer(minLength: 0)
                    if mon.prestige > 0 {
                        HStack(spacing: 1) {
                            Image(systemName: "star.fill").font(.system(size: 7, weight: .bold))
                            Text("\(mon.prestige)").font(.poke(9))
                        }
                        .foregroundStyle(PokeUI.gold)
                    }
                }
                Rectangle().fill(PokeUI.frame.opacity(0.15)).frame(height: 1).padding(.vertical, 1)
                commands(mon)
            } else {
                Spacer()
                Text("Your Box is empty.\nWild Pokémon appear as you stay productive.")
                    .font(.poke(10)).foregroundStyle(PokeUI.dim).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                Spacer()
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 7)
        .frame(maxHeight: .infinity, alignment: .top)
        .pokeWindow()
    }

    @ViewBuilder
    private func commands(_ mon: OwnedPokemon) -> some View {
        VStack(spacing: 0) {
            Button("Summary") { onSummary(mon) }
                .buttonStyle(PokeMenuItemStyle())
                .help("See its info, stats and moves")
            if mon.isActive {
                HStack(spacing: 5) {
                    Image(systemName: "heart.fill").font(.system(size: 8)).foregroundStyle(PokeUI.gold)
                    Text("Your partner").font(.poke(11)).foregroundStyle(PokeUI.gold).pokeTextShadow()
                    Spacer()
                }
                .padding(.leading, 6).frame(height: 18)
            } else {
                // The partner joins the team, so the team's rules apply (six, one legendary).
                let blocked = game.partnerBlockReason(mon)
                Button("Make Partner") { game.setActive(mon) }
                    .buttonStyle(PokeMenuItemStyle())
                    .disabled(blocked != nil)
                    .help(blocked ?? "Make it the Pokémon that lives in your notch")
            }
            if mon.level < LevelService().maxLevel {
                Button { game.feedCandy(mon) } label: {
                    HStack(spacing: 4) {
                        Text("Give Candy")
                        Spacer(minLength: 2)
                        Text("×\(game.feedCost(mon))").font(.poke(9))
                        CandyIcon(size: 8)
                    }
                }
                .buttonStyle(PokeMenuItemStyle())
                .disabled(!game.canFeed(mon))
                .help("+1 level for \(game.feedCost(mon)) candy (you have \(game.candy))")
            } else {
                Button("Prestige") { game.prestige(mon) }
                    .buttonStyle(PokeMenuItemStyle(color: PokeUI.gold))
                    .help("Start over at Lv. 1 for a prestige star (+1% XP each)")
            }
            if game.canTransfer(mon) {
                Button { game.transfer(mon) } label: {
                    HStack(spacing: 4) {
                        Text("Transfer")
                        Spacer(minLength: 2)
                        Text("+\(CandyRules.transferValue(level: mon.level))").font(.poke(9))
                        CandyIcon(size: 8)
                    }
                }
                .buttonStyle(PokeMenuItemStyle(color: Color(hex: 0xF19A8C)))
                .help("Send it to the professor for \(CandyRules.transferValue(level: mon.level)) candy")
            }
        }
    }
}

struct FeedCandyButton: View {
    let cost: Int
    let enabled: Bool
    var compact: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                CandyIcon(size: compact ? 9 : 11)
                Text(compact ? "+1 · \(cost)" : "Feed candy · +1 Lv (\(cost))")
            }
            .lineLimit(1)
            .fixedSize()
        }
        .buttonStyle(GameButtonStyle(tint: PokeColors.primary, prominent: false, compact: true))
        .disabled(!enabled)
        .help(enabled ? "Spend \(cost) candy to give +1 level"
                      : "Needs \(cost) candy — earn it from daily tasks, gym and raid wins, and Box transfers")
    }
}

/// Icon + text tightly packed (e.g. a prestige star with its count).
struct CompactIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 1) {
            configuration.icon.imageScale(.small)
            configuration.title
        }
    }
}
