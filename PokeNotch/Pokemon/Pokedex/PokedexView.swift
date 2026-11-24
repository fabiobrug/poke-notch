//
//  PokedexView.swift
//  PokeNotch
//
//  The Pokédex tab, built like the device from the games: a red casing with the
//  big blue lens, the entry screen on the left (sprite, category, height/weight,
//  description) and the numbered list on the right ("001 Bulbasaur", a Poké Ball
//  for the ones you own, "-----" for the ones you haven't seen).
//

import SwiftUI

struct PokedexView: View {
    @EnvironmentObject var game: GameStore

    @State private var region: PokedexRegion = .kanto
    @State private var selected: Int?
    @State private var cardMessage: String?

    /// Casing colors: the device's red, kept dark so the notch stays low-key.
    static let casing = Color(hex: 0x8F241A)
    static let casingDark = Color(hex: 0x5C140E)

    var body: some View {
        let progress = game.dexProgress(region)
        let current = selected ?? firstSeen(in: region)
        VStack(spacing: 5) {
            header(progress)
            HStack(alignment: .top, spacing: 6) {
                DexEntryScreen(speciesID: current)
                    .frame(width: 204)
                DexList(region: region, selected: current) { selected = $0 }
            }
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 10).fill(Self.casing))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Self.casingDark, lineWidth: 2))
        .padding(.horizontal, 14)
        .frame(maxHeight: .infinity, alignment: .top)
        .onChange(of: region) { _, newRegion in selected = firstSeen(in: newRegion) }
    }

    /// Opens on the first entry you've actually seen (not an empty "-----").
    private func firstSeen(in region: PokedexRegion) -> Int {
        region.range.first { game.isSeen($0) } ?? region.range.lowerBound
    }

    private func header(_ progress: PokedexProgress) -> some View {
        let regions = PokedexRegion.allCases
        let index = regions.firstIndex(of: region) ?? 0
        return HStack(spacing: 6) {
            DexLights()
            PokePagePlate(title: region.name.uppercased(), accent: PokeUI.blue, width: 104,
                          onPrevious: { region = regions[(index - 1 + regions.count) % regions.count] },
                          onNext: { region = regions[(index + 1) % regions.count] })
            counter("SEEN", progress.seen)
            counter("OWN", progress.caught, total: progress.total)
            if game.hasDiploma(region) {
                Text("DIPLOMA").font(.poke(9)).foregroundStyle(PokeUI.gold).pokeTextShadow()
                    .help("\(region.professor)'s Diploma — \(region.name) Pokédex complete")
            } else {
                Text("\(Int((progress.fraction * 100).rounded(.down)))%")
                    .font(.poke(10)).foregroundStyle(PokeUI.text.opacity(0.8)).pokeTextShadow()
                    .help("Legendaries aren't needed for the Diploma. Rewards at 25/50/75/100%.")
            }
            Spacer(minLength: 2)
            Button("Trainer Card") { cardMessage = game.exportTrainerCard() }
                .buttonStyle(PokeMiniButtonStyle())
                .help(cardMessage ?? "Save this week's Trainer Card as an image")
        }
        .frame(height: 22)
    }

    private func counter(_ label: String, _ value: Int, total: Int? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(label).font(.poke(8.5)).foregroundStyle(PokeUI.text.opacity(0.75))
            Text(total.map { "\(value)/\($0)" } ?? "\(value)").font(.poke(11)).foregroundStyle(PokeUI.text)
        }
        .pokeTextShadow()
    }
}

/// The big blue lens and the three little lights on top of the device.
private struct DexLights: View {
    var body: some View {
        HStack(alignment: .top, spacing: 3) {
            Circle()
                .fill(Color(hex: 0x3D9BE9))
                .overlay(Circle().fill(Color.white.opacity(0.55)).frame(width: 5, height: 5).offset(x: -3, y: -3))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 2))
                .overlay(Circle().strokeBorder(PokeUI.ink.opacity(0.6), lineWidth: 0.75))
                .frame(width: 19, height: 19)
            ForEach([Color(hex: 0xE5432D), Color(hex: 0xF0C04A), Color(hex: 0x4CC764)], id: \.self) { color in
                Circle().fill(color)
                    .overlay(Circle().strokeBorder(PokeUI.ink.opacity(0.6), lineWidth: 0.75))
                    .frame(width: 6, height: 6)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - List

/// The numbered list, like the games: number, small icon, name (or "-----"),
/// and a Poké Ball for the ones you own. The selected row has the ▶ cursor.
private struct DexList: View {
    @EnvironmentObject var game: GameStore
    let region: PokedexRegion
    let selected: Int
    let onSelect: (Int) -> Void

    var body: some View {
        // Owned names come straight from the save (no network per row).
        let names = Dictionary(game.ownedInDexOrder().map { ($0.speciesID, $0.name) }, uniquingKeysWith: { a, _ in a })
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(Array(region.range), id: \.self) { id in
                        DexRow(speciesID: id, knownName: names[id], selected: id == selected,
                               striped: (id - region.range.lowerBound).isMultiple(of: 2))
                            .id(id)
                            .onTapGesture { onSelect(id) }
                    }
                }
                .padding(4)
            }
            .onChange(of: region) { _, newRegion in proxy.scrollTo(newRegion.range.lowerBound, anchor: .top) }
            .onAppear { proxy.scrollTo(max(region.range.lowerBound, selected - 2), anchor: .top) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .pokeWindow(fill: Color(hex: 0x141B28), radius: 6)
    }
}

private struct DexRow: View {
    @EnvironmentObject var game: GameStore
    let speciesID: Int
    let knownName: String?
    let selected: Bool
    let striped: Bool
    @State private var spritePath: String?
    @State private var loadedName: String?

    var body: some View {
        let caught = game.isCaught(speciesID)
        let seen = game.isSeen(speciesID)
        HStack(spacing: 6) {
            PokeArrow(size: 7).opacity(selected ? 1 : 0)
            Text(String(format: "%03d", speciesID))
                .font(.poke(10.5)).foregroundStyle(PokeUI.text.opacity(seen ? 0.9 : 0.45))
                .frame(width: 30, alignment: .leading)
            Group {
                if seen, let path = spritePath ?? game.cachedSpeciesSprite(speciesID) {
                    SpriteImage(path: path, size: 16, trimmed: true, silhouette: !caught)
                } else {
                    Color.clear
                }
            }
            .frame(width: 20, height: 16)
            Text(seen ? (knownName ?? loadedName ?? "…") : "-----")
                .font(.poke(11))
                .foregroundStyle(seen ? PokeUI.text : PokeUI.dim.opacity(0.7))
                .lineLimit(1)
            Spacer(minLength: 2)
            if caught {
                PokeballView(size: 9).help("Owned")
            } else if seen {
                Circle().strokeBorder(PokeUI.dim, lineWidth: 1).frame(width: 7, height: 7).help("Seen")
            }
        }
        .pokeTextShadow(seen)
        .padding(.horizontal, 5)
        .frame(height: 18)
        .background(RoundedRectangle(cornerRadius: 3).fill(selected ? PokeUI.cell : (striped ? PokeUI.panelAlt.opacity(0.6) : .clear)))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(selected ? PokeUI.frame : .clear, lineWidth: 1.5))
        .contentShape(Rectangle())
        .task(id: speciesID) {
            guard seen else { return }
            if game.cachedSpeciesSprite(speciesID) == nil { spritePath = await game.loadSpeciesSprite(speciesID) }
            if knownName == nil { loadedName = await game.dexEntry(speciesID: speciesID)?.name }
        }
        .accessibilityElement()
        .accessibilityLabel(caught ? "Number \(speciesID), owned" : (seen ? "Number \(speciesID), seen" : "Number \(speciesID), unknown"))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: - Entry screen

/// The entry screen: number and name, the Pokémon (silhouette if only seen), its
/// category, types, height/weight and the description.
private struct DexEntryScreen: View {
    @EnvironmentObject var game: GameStore
    let speciesID: Int
    @State private var entry: DexEntry?

    var body: some View {
        let seen = game.isSeen(speciesID)
        let caught = game.isCaught(speciesID)
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Text(String(format: "No.%03d", speciesID)).font(.poke(10)).foregroundStyle(PokeUI.dim)
                Text(seen ? (entry?.name ?? "…") : "-----").font(.poke(13)).foregroundStyle(PokeUI.text)
                    .lineLimit(1)
                    .fixedSize()
                Spacer(minLength: 0)
                if caught { PokeballView(size: 10) }
            }
            .pokeTextShadow()

            ZStack {
                DexScreenGrid()
                if seen, let entry {
                    if caught {
                        PokemonStage(path: entry.spritePath, types: entry.types, size: 48)
                    } else {
                        SpriteImage(path: entry.spritePath, size: 48, silhouette: true, grounded: true)
                    }
                } else if seen {
                    ProgressView().controlSize(.small)
                } else {
                    Text("?").font(.poke(26)).foregroundStyle(PokeUI.dim.opacity(0.5))
                }
            }
            .frame(height: 56)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 4).fill(PokeUI.ink.opacity(0.4)))
            .clipShape(RoundedRectangle(cornerRadius: 4))

            if seen, let entry {
                HStack(spacing: 4) {
                    Text(entry.genus ?? " ").font(.poke(9.5)).foregroundStyle(PokeUI.text.opacity(0.85)).lineLimit(1)
                    Spacer(minLength: 2)
                    ForEach(entry.types, id: \.self) { TypeChip(type: $0, compact: true) }
                }
                if caught {
                    if let h = entry.heightMeters, let w = entry.weightKilograms {
                        HStack(spacing: 8) {
                            measure("HT", String(format: "%.1f m", h))
                            measure("WT", String(format: "%.1f kg", w))
                        }
                    }
                    if let text = entry.flavorText {
                        Text(text).font(.poke(9)).foregroundStyle(PokeUI.text.opacity(0.8))
                            .lineLimit(3).minimumScaleFactor(0.85)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text("Seen in the wild. Catch one to complete its entry.")
                        .font(.poke(9)).foregroundStyle(PokeUI.dim)
                }
            } else if !seen {
                Text("Not seen yet. Keep working — new Pokémon appear as you stay productive.")
                    .font(.poke(9)).foregroundStyle(PokeUI.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8).padding(.vertical, 7)
        .frame(maxHeight: .infinity, alignment: .top)
        .pokeWindow(fill: Color(hex: 0x141B28), radius: 6)
        .task(id: speciesID) {
            entry = nil
            guard game.isSeen(speciesID) else { return }
            entry = await game.dexEntry(speciesID: speciesID)
        }
    }

    private func measure(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(label).font(.poke(8)).foregroundStyle(PokeUI.ink)
                .padding(.horizontal, 3).background(RoundedRectangle(cornerRadius: 2).fill(PokeUI.dim))
            Text(value).font(.poke(10)).foregroundStyle(PokeUI.text).pokeTextShadow()
        }
    }
}

/// The faint grid on the Pokédex screen behind the Pokémon.
private struct DexScreenGrid: View {
    var body: some View {
        Canvas { context, size in
            var x: CGFloat = 0
            while x < size.width {
                context.fill(Path(CGRect(x: x, y: 0, width: 1, height: size.height)), with: .color(.white.opacity(0.04)))
                x += 8
            }
            var y: CGFloat = 0
            while y < size.height {
                context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.white.opacity(0.04)))
                y += 8
            }
        }
        .allowsHitTesting(false)
    }
}
