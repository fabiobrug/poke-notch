//
//  BoxView.swift
//  PokeNotch
//
//  The PC Box, like the games: boxes of 30 (6×5) on a wallpaper, Pokémon as small
//  icons in National Dex order, "BOX n" with ‹ › to flip boxes, and a side panel
//  for the selected Pokémon (make it your partner, feed candy, favorite, transfer).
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

    var body: some View {
        let all = game.ownedInDexOrder()
        let filtered = TeamRosterFilter.apply(all, query: query)
        let boxCount = max(1, Int((Double(filtered.count) / Double(Self.perBox)).rounded(.up)))
        let box = min(boxIndex, boxCount - 1)
        let slice = Array(filtered.dropFirst(box * Self.perBox).prefix(Self.perBox))
        let selected = slice.first { $0.uuid == selectedID } ?? all.first { $0.uuid == selectedID } ?? slice.first

        VStack(spacing: 6) {
            header(dex: game.dexCount, box: box, boxCount: boxCount)
            HStack(alignment: .top, spacing: 8) {
                boxGrid(slice, selected: selected)
                DetailPanel(mon: selected)
                    .frame(width: 176)
            }
        }
        .padding(.horizontal, 14)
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

    // MARK: Header

    private func header(dex: Int, box: Int, boxCount: Int) -> some View {
        let dupes = game.transferableDuplicates().count
        return HStack(spacing: 6) {
            Button { boxIndex = (box - 1 + boxCount) % boxCount } label: {
                Image(systemName: "chevron.left").font(.system(size: 10, weight: .black))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Previous box")
            Text("BOX \(box + 1)")
                .font(.system(size: 12, weight: .black).italic())
                .foregroundStyle(Color(hex: 0x111111))
                .frame(width: 96, height: 20)
                .background(SlantedShape(slant: 0.45).fill(Color(hex: 0xF4F4F5)))
                .overlay(alignment: .bottom) { SlantedShape(slant: 0.45).fill(PokeGameColors.pokemon).frame(height: 3) }
                .overlay(alignment: .trailing) {
                    Text("\(box + 1)/\(boxCount)").font(.system(size: 7, weight: .bold).monospacedDigit())
                        .foregroundStyle(Color.black.opacity(0.45)).padding(.trailing, 10)
                }
            Button { boxIndex = (box + 1) % boxCount } label: {
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .black))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Next box")

            SearchField(text: $query, prompt: "Name or #")
                .frame(maxWidth: 120)
            Spacer()
            GameChip(text: "Dex \(dex) · +\(Int((game.dexBonus() * 100).rounded()))%", icon: "book.closed.fill")
                .help(PokedexBonus.nextMilestone(uniqueSpecies: dex).map { "Next +1% XP at \($0) species" } ?? "Pokédex bonus maxed")
            GameChip(text: "\(game.candy)", icon: "birthday.cake.fill", color: PokeColors.lilac, filled: true)
            if dupes > 0 {
                Button { confirmTransfer = true } label: {
                    Label("\(dupes) dupes", systemImage: "arrow.left.arrow.right")
                }
                .buttonStyle(.gameSecondary(compact: true))
                .help("Transfer duplicates for candy (keeps your best copy of each species)")
            }
        }
        .foregroundStyle(.white.opacity(0.85))
    }

    // MARK: Box grid

    private func boxGrid(_ slice: [OwnedPokemon], selected: OwnedPokemon?) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: Self.columns)
        return LazyVGrid(columns: columns, spacing: 2) {
            ForEach(0..<Self.perBox, id: \.self) { index in
                if index < slice.count {
                    let mon = slice[index]
                    BoxSlot(mon: mon, selected: mon.uuid == selected?.uuid)
                        .accessibilityElement()
                        .accessibilityLabel("\(mon.displayName), level \(mon.level)\(mon.isShiny ? ", shiny" : "")\(mon.inTeam ? ", in team" : "")")
                        .accessibilityAddTraits(mon.uuid == selected?.uuid ? [.isButton, .isSelected] : .isButton)
                        .onTapGesture { selectedID = mon.uuid }
                        .onTapGesture(count: 2) { game.setActive(mon) }
                        .contextMenu {
                            Button("Make Partner", systemImage: "heart.fill") { game.setActive(mon) }
                            Button("Feed Candy (+1 Lv, \(game.feedCost(mon)) candy)", systemImage: "birthday.cake.fill") { game.feedCandy(mon) }
                                .disabled(!game.canFeed(mon))
                            Button(mon.favorite ? "Unfavorite" : "Favorite", systemImage: "star") { game.toggleFavorite(mon) }
                            Divider()
                            Button("Transfer (+\(CandyRules.transferValue(level: mon.level)) candy)",
                                   systemImage: "arrow.left.arrow.right", role: .destructive) { game.transfer(mon) }
                                .disabled(!game.canTransfer(mon))
                        }
                } else {
                    Color.clear.frame(height: 30)
                }
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity)
        .background(BoxWallpaper())
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
        .overlay {
            if slice.isEmpty {
                Text(query.isEmpty ? "This box is empty" : "No Pokémon match “\(query)”")
                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            }
        }
    }
}

/// A Box slot: the Pokémon's small icon, with markers for party / favorite / shiny.
private struct BoxSlot: View {
    let mon: OwnedPokemon
    let selected: Bool

    var body: some View {
        ZStack {
            if selected {
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white.opacity(0.14))
                RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.white.opacity(0.9), lineWidth: 1.5)
            }
            SpriteImage(path: mon.spriteLocalPath, size: 28, trimmed: true)
                .shadow(color: .black.opacity(0.5), radius: 1, y: 1)
                .scaleEffect(selected ? 1.12 : 1)
        }
        .frame(height: 30)
        .overlay(alignment: .topLeading) {
            if mon.inTeam { Image(systemName: "person.3.fill").font(.system(size: 5.5)).foregroundStyle(PokeGameColors.run).padding(2) }
        }
        .overlay(alignment: .topTrailing) {
            if mon.favorite { Image(systemName: "star.fill").font(.system(size: 6)).foregroundStyle(Color(hex: 0xFACC15)).padding(2) }
        }
        .overlay(alignment: .bottomTrailing) {
            if mon.isShiny { Image(systemName: "sparkles").font(.system(size: 6)).foregroundStyle(.yellow).padding(1) }
        }
        .overlay(alignment: .leading) {
            if selected { PokeCursor(size: 7).offset(x: -4) }
        }
        .contentShape(Rectangle())
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: selected)
    }
}

/// The Box wallpaper: a dark tile with a faint Poké Ball pattern.
private struct BoxWallpaper: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x14532D).opacity(0.55), Color(hex: 0x0B0F0C)], startPoint: .top, endPoint: .bottom)
            Canvas { context, size in
                let step: CGFloat = 26
                var y: CGFloat = 0
                var row = 0
                while y < size.height + step {
                    var x: CGFloat = row.isMultiple(of: 2) ? 0 : step / 2
                    while x < size.width + step {
                        let rect = CGRect(x: x - 6, y: y - 6, width: 12, height: 12)
                        context.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.05)), lineWidth: 1)
                        context.stroke(Path { p in p.move(to: CGPoint(x: rect.minX, y: rect.midY)); p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) },
                                       with: .color(.white.opacity(0.05)), lineWidth: 1)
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

/// The selected Pokémon's panel (like the Box's summary side panel).
private struct DetailPanel: View {
    @EnvironmentObject var game: GameStore
    let mon: OwnedPokemon?

    var body: some View {
        // Scrolls instead of overflowing if a long name/ribbons ever make it taller.
        ScrollView(.vertical, showsIndicators: false) {
            content
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .gamePanel(tint: mon?.typeColor ?? PokeColors.primary, glow: UnitPoint(x: 0.5, y: 0.35), radius: 10, strength: 0.8)
    }

    private var content: some View {
        VStack(spacing: 4) {
            if let mon {
                // Number and favorite sit on the stage's corners so the panel stays short.
                PokemonStage(path: mon.spriteLocalPath, types: mon.types, size: 50)
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .topLeading) {
                        Text(String(format: "No.%03d", mon.speciesID))
                            .font(.system(size: 8, weight: .bold).monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .overlay(alignment: .topTrailing) {
                        Button { game.toggleFavorite(mon) } label: {
                            Image(systemName: mon.favorite ? "star.fill" : "star")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(mon.favorite ? Color(hex: 0xFACC15) : .secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(mon.favorite ? "Unfavorite" : "Favorite")
                        .help(mon.favorite ? "Unfavorite" : "Favorite (protects from transfer)")
                    }
                HStack(spacing: 4) {
                    Text(mon.displayName).font(.system(size: 12, weight: .black).italic()).lineLimit(1).minimumScaleFactor(0.7)
                    if mon.isShiny { Image(systemName: "sparkles").font(.system(size: 8)).foregroundStyle(.yellow) }
                    let regions = game.championRegions(of: mon)
                    if !regions.isEmpty { ChampionRibbon(regions: regions, size: 10) }
                    Spacer(minLength: 0)
                    Text("Lv \(mon.level)").font(.system(size: 9, weight: .heavy).monospacedDigit())
                }
                HStack(spacing: 3) {
                    ForEach(mon.types, id: \.self) { TypeChip(type: $0) }
                    Spacer(minLength: 0)
                    if mon.prestige > 0 {
                        Label("\(mon.prestige)", systemImage: "star.fill").labelStyle(CompactIconLabelStyle())
                            .font(.system(size: 8, weight: .bold)).foregroundStyle(.yellow)
                    }
                }
                // Two compact rows of actions: the panel must never grow taller than the
                // notch (an overflowing child pushes the whole tab up and clips the bottom).
                HStack(spacing: 4) {
                    if mon.isActive {
                        GameChip(text: "Partner", icon: "heart.fill", color: PokeColors.lilac, filled: true)
                    } else if game.isInDayCare(mon) {
                        Button { Task { await game.withdrawFromDayCare(mon) } } label: {
                            Label("Take back", systemImage: "house.fill")
                        }
                        .buttonStyle(.game(PokeColors.lavender, compact: true))
                        .help("\(mon.displayName) is at the Day Care. Take it back.")
                    } else {
                        Button("Partner") { game.setActive(mon) }
                            .buttonStyle(.game(PokeGameColors.pokemon, compact: true))
                            .help("Make it your partner")
                    }
                    if mon.level < LevelService().maxLevel {
                        FeedCandyButton(cost: game.feedCost(mon), enabled: game.canFeed(mon)) { game.feedCandy(mon) }
                    } else {
                        Button("Prestige") { game.prestige(mon) }
                            .buttonStyle(.game(Color(hex: 0xCA8A04), compact: true))
                    }
                }
                HStack(spacing: 4) {
                    if !game.isInDayCare(mon), game.dayCareBlockReason(mon) == nil {
                        Button { Task { await game.depositInDayCare(mon) } } label: {
                            Image(systemName: "house.fill")
                        }
                        .buttonStyle(.gameSecondary(compact: true))
                        .help("Leave at the Day Care — two compatible Pokémon may find an Egg while you type")
                        .accessibilityLabel("Leave \(mon.displayName) at the Day Care")
                    }
                    if game.canTransfer(mon), !game.isInDayCare(mon) {
                        Button { game.transfer(mon) } label: {
                            Text("Transfer · +\(CandyRules.transferValue(level: mon.level))")
                                .lineLimit(1)
                        }
                        .buttonStyle(.gameSecondary(PokeGameColors.fight, compact: true))
                        .help("Release it to the professor for \(CandyRules.transferValue(level: mon.level)) candy")
                    }
                }
            } else {
                Text("Your Box is empty.\nWild Pokémon appear as you stay productive.")
                    .font(.system(size: 10)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .padding(.top, 40)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .top)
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
                Image(systemName: "birthday.cake.fill").font(.system(size: compact ? 7 : 9))
                Text(compact ? "+1 · \(cost)" : "Feed candy · +1 Lv (\(cost))")
            }
            .font(.system(size: 9, weight: .heavy, design: .rounded))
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
