//
//  StarterSelectionView.swift
//  PokeNotch
//
//  First-launch starter picker shown in the expanded notch. Offers every
//  generation's trio plus Pikachu & Eevee, grouped and scrollable. Sprites load
//  lazily per card via an injected loader, so it works offline (names always show).
//

import SwiftUI

struct StarterSelectionView: View {
    var sections: [StarterSection] = StarterCatalog.sections
    var isBusy: Bool = false
    /// Resolves a sprite path for a starter id (async, cached by SpriteCache).
    let loadSprite: (Int) async -> String?
    let onChoose: (StarterOption) -> Void

    @State private var selected: Int?

    private let columns = [GridItem(.adaptive(minimum: 62), spacing: 8)]

    var body: some View {
        VStack(spacing: 8) {
            VStack(spacing: 2) {
                SectionLabel(text: "Professor's lab", icon: "flask.fill")
                Text("Choose your partner").font(.system(size: 17, weight: .heavy))
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(sections) { section in
                        if !section.options.isEmpty {
                            SectionLabel(text: section.title, color: .secondary)
                                .padding(.leading, 2)
                            LazyVGrid(columns: columns, spacing: 8) {
                                ForEach(section.options) { option in
                                    StarterCard(
                                        option: option,
                                        isSelected: selected == option.id,
                                        loadSprite: loadSprite
                                    ) { selected = option.id }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 4)
            }
            .frame(maxHeight: .infinity)

            Button {
                if let selected, let option = StarterCatalog.option(id: selected) {
                    onChoose(option)
                }
            } label: {
                Text(isBusy ? "Waking it up…" : "Choose")
                    .frame(maxWidth: 200)
            }
            .buttonStyle(.game())
            .disabled(selected == nil || isBusy)
        }
        .padding(14)
    }
}

/// A single starter tile that loads its own sprite lazily (only when scrolled in).
private struct StarterCard: View {
    let option: StarterOption
    let isSelected: Bool
    let loadSprite: (Int) async -> String?
    let onTap: () -> Void

    @State private var spritePath: String?

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 3) {
                ZStack(alignment: .bottom) {
                    BattlePlatform(color: isSelected ? PokeColors.orchid : Color.white.opacity(0.4), width: 46)
                        .offset(y: 3)
                    SpriteImage(path: spritePath, size: 44)
                        .scaleEffect(isSelected ? 1.1 : 1, anchor: .bottom)
                        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isSelected)
                }
                Text(option.name)
                    .font(.system(size: 10, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .padding(.horizontal, 4)
            .gameTile(tint: PokeColors.primary, selected: isSelected)
        }
        .buttonStyle(.plain)
        .task(id: option.id) {
            if spritePath == nil { spritePath = await loadSprite(option.id) }
        }
    }
}
