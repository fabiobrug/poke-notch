//
//  BattleTabView.swift
//  PokeNotch
//
//  The Battle tab (replaces Expeditions): Raid and Gyms side by side.
//

import SwiftUI

struct BattleTabView: View {
    enum Mode: Hashable { case raid, gyms, tower }
    @State private var mode: Mode

    init(initialMode: Mode = .raid) {
        _mode = State(initialValue: initialMode)
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 14) {
                ForEach([(Mode.raid, "Raid", "flame.circle.fill"), (Mode.gyms, "Gyms", "rosette"),
                         (Mode.tower, "Tower", "building.columns.fill")], id: \.0) { item in
                    let selected = mode == item.0
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { mode = item.0 }
                    } label: {
                        Label(item.1, systemImage: item.2)
                    }
                    .buttonStyle(GameButtonStyle(tint: selected ? PokeGameColors.fight : Color.white.opacity(0.25),
                                                 prominent: selected, compact: true))
                    .overlay(alignment: .leading) {
                        if selected { PokeCursor(size: 9).offset(x: -10).allowsHitTesting(false) }
                    }
                }
            }

            switch mode {
            case .raid: RaidView()
            case .gyms: GymsView()
            case .tower: TowerView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
