//
//  PokedexView.swift
//  PokeNotch
//
//  The Pokédex tab: regional dexes with seen/caught progress, real Pokédex
//  entries from PokéAPI (genus, flavour text, size), Diplomas, and the Trainer Card.
//

import SwiftUI

struct PokedexView: View {
    @EnvironmentObject var game: GameStore

    @State private var region: PokedexRegion = .kanto
    @State private var selected: Int?
    @State private var cardMessage: String?

    private static let columns = 9

    var body: some View {
        let progress = game.dexProgress(region)
        VStack(spacing: 6) {
            header(progress)
            HStack(alignment: .top, spacing: 8) {
                grid
                DexDetailPanel(speciesID: selected ?? region.range.lowerBound)
                    .frame(width: 176)
            }
        }
        .padding(.horizontal, 14)
        .onChange(of: region) { _, newRegion in selected = newRegion.range.lowerBound }
    }

    private func header(_ progress: PokedexProgress) -> some View {
        let regions = PokedexRegion.allCases
        let index = regions.firstIndex(of: region) ?? 0
        return HStack(spacing: 6) {
            Button { region = regions[(index - 1 + regions.count) % regions.count] } label: {
                Image(systemName: "chevron.left").font(.system(size: 10, weight: .black))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Previous region")
            Text(region.name.uppercased())
                .font(.system(size: 12, weight: .black).italic())
                .foregroundStyle(Color(hex: 0x111111))
                .frame(width: 96, height: 20)
                .background(SlantedShape(slant: 0.45).fill(Color(hex: 0xF4F4F5)))
                .overlay(alignment: .bottom) { SlantedShape(slant: 0.45).fill(PokeGameColors.fight).frame(height: 3) }
            Button { region = regions[(index + 1) % regions.count] } label: {
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .black))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Next region")

            GameChip(text: "Seen \(progress.seen)", icon: "eye.fill")
            GameChip(text: "Caught \(progress.caught)/\(progress.total)", icon: "circle.circle.fill",
                     color: PokeGameColors.fight, filled: progress.isComplete)
            if game.hasDiploma(region) {
                Image(systemName: "rosette")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: [Color(hex: 0xFDE68A), Color(hex: 0xD97706)], startPoint: .top, endPoint: .bottom))
                    .help("\(region.professor)'s Diploma — \(region.name) Pokédex complete")
            } else {
                Text("\(Int((progress.fraction * 100).rounded(.down)))%")
                    .font(.system(size: 9, weight: .bold).monospacedDigit()).foregroundStyle(.secondary)
                    .help("Legendaries aren't needed for the Diploma. Rewards at 25/50/75/100%.")
            }
            Spacer()
            Button {
                cardMessage = game.exportTrainerCard()
            } label: {
                Label("Trainer Card", systemImage: "person.text.rectangle.fill")
            }
            .buttonStyle(.gameSecondary(compact: true))
            .help(cardMessage ?? "Save this week's Trainer Card as an image")
        }
        .foregroundStyle(.white.opacity(0.85))
    }

    private var grid: some View {
        let ids = Array(region.range)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: Self.columns)
        return ScrollView {
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(ids, id: \.self) { id in
                    DexCell(speciesID: id, selected: id == (selected ?? region.range.lowerBound))
                        .onTapGesture { selected = id }
                }
            }
            .padding(6)
        }
        .frame(maxWidth: .infinity)
        .background(LinearGradient(colors: [Color(hex: 0x7F1D1D).opacity(0.35), Color(hex: 0x0C0A0A)], startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
    }
}

private struct DexCell: View {
    @EnvironmentObject var game: GameStore
    let speciesID: Int
    let selected: Bool
    @State private var spritePath: String?

    var body: some View {
        let caught = game.isCaught(speciesID)
        let seen = game.isSeen(speciesID)
        ZStack {
            if selected {
                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.white.opacity(0.14))
                RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color.white.opacity(0.85), lineWidth: 1.2)
            }
            if seen, let path = spritePath ?? game.cachedSpeciesSprite(speciesID) {
                SpriteImage(path: path, size: 24, trimmed: true, silhouette: !caught)
            } else {
                Text(seen ? "…" : "?")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundStyle(.white.opacity(0.18))
            }
        }
        .frame(height: 28)
        .overlay(alignment: .bottomTrailing) {
            if caught { PokeballView(size: 6).padding(1) }
        }
        .contentShape(Rectangle())
        .task(id: speciesID) {
            guard seen, game.cachedSpeciesSprite(speciesID) == nil else { return }
            spritePath = await game.loadSpeciesSprite(speciesID)
        }
        .accessibilityElement()
        .accessibilityLabel(caught ? "Number \(speciesID), caught" : (seen ? "Number \(speciesID), seen" : "Number \(speciesID), unknown"))
    }
}

private struct DexDetailPanel: View {
    @EnvironmentObject var game: GameStore
    let speciesID: Int
    @State private var entry: DexEntry?

    var body: some View {
        let seen = game.isSeen(speciesID)
        let caught = game.isCaught(speciesID)
        ScrollView(.vertical, showsIndicators: false) {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(String(format: "No.%04d", speciesID))
                    .font(.system(size: 8, weight: .bold).monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                if caught { PokeballView(size: 9) }
            }
            if seen, let entry {
                Group {
                    if caught {
                        PokemonStage(path: entry.spritePath, types: entry.types, size: 46)
                    } else {
                        SpriteImage(path: entry.spritePath, size: 46, silhouette: true)
                    }
                }
                .frame(maxWidth: .infinity)
                Text(entry.name).font(.system(size: 12, weight: .black).italic()).lineLimit(1)
                if let genus = entry.genus {
                    Text(genus).font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                }
                if caught {
                    HStack(spacing: 3) {
                        ForEach(entry.types, id: \.self) { TypeChip(type: $0, compact: true) }
                        Spacer(minLength: 2)
                        if let h = entry.heightMeters, let w = entry.weightKilograms {
                            Text(String(format: "%.1f m · %.1f kg", h, w))
                                .font(.system(size: 8, weight: .semibold).monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                    if let text = entry.flavorText {
                        Text(text).font(.system(size: 8.5)).foregroundStyle(.white.opacity(0.75))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text("Seen in the wild. Catch one to complete its entry.")
                        .font(.system(size: 9)).foregroundStyle(.secondary)
                }
            } else if seen {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 60)
            } else {
                Text("???").font(.system(size: 14, weight: .black)).foregroundStyle(.white.opacity(0.3))
                    .frame(maxWidth: .infinity, minHeight: 60)
                Text("Not seen yet. Keep working — new Pokémon appear as you stay productive.")
                    .font(.system(size: 9)).foregroundStyle(.secondary)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .gamePanel(tint: TypePalette.color(entry?.types.first ?? "normal"), glow: UnitPoint(x: 0.5, y: 0.3), radius: 10, strength: 0.6)
        .task(id: speciesID) {
            entry = nil
            guard game.isSeen(speciesID) else { return }
            entry = await game.dexEntry(speciesID: speciesID)
        }
    }
}
