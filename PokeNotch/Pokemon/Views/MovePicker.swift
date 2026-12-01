//
//  MovePicker.swift
//  PokeNotch
//
//  The move picker, opened from the Party: choose the four moves a Pokémon
//  battles with, from the ones it has learned. Picked moves are used in every
//  battle (League, gyms, raids, the Tower).
//

import SwiftUI

// MARK: - Moves

/// The four moves a Pokémon battles with, picked from what it has learned.
struct MovePicker: View {
    @EnvironmentObject var game: GameStore
    let mon: OwnedPokemon
    let onBack: () -> Void

    @State private var learnable: [BattleMove] = []
    @State private var selection: [String] = []
    @State private var loading = true

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Button("Back", action: onBack).buttonStyle(PokeMiniButtonStyle())
                SpriteImage(path: mon.spriteLocalPath, size: 22, trimmed: true)
                Text("\(mon.displayName.uppercased())'S MOVES").font(.poke(10)).foregroundStyle(PokeUI.text).pokeTextShadow()
                LevelText(level: mon.level, size: 9)
                Spacer()
                Text(game.chosenMoves(for: mon).isEmpty ? "PICKED AUTOMATICALLY" : "PICKED BY YOU")
                    .font(.poke(8)).foregroundStyle(game.chosenMoves(for: mon).isEmpty ? PokeUI.dim : PokeUI.gold)
                Button("Auto") {
                    game.setChosenMoves([], for: mon)
                    Task { await reload() }
                }
                .buttonStyle(PokeMiniButtonStyle())
                .disabled(game.chosenMoves(for: mon).isEmpty)
                .help("Let the game pick its strongest moves again")
            }
            .frame(height: 22)
            HStack(alignment: .top, spacing: 6) {
                battleMoves
                    .frame(width: 168)
                learned
            }
        }
        .onAppear { Task { await reload() } }
    }

    /// The four slots, in order.
    private var battleMoves: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("IN BATTLE").font(.poke(8.5)).foregroundStyle(PokeUI.gold).pokeTextShadow()
            ForEach(0..<4, id: \.self) { i in
                if i < selection.count, let move = learnable.first(where: { $0.id == selection[i] }) {
                    Button { toggle(move) } label: { MoveRow(move: move, mark: nil, selected: true) }
                        .buttonStyle(.plain)
                        .help("Click to take \(move.displayName) out")
                } else {
                    Text(selection.count < 4 && !learnable.isEmpty ? "Open: picked automatically" : "—")
                        .font(.poke(8.5)).foregroundStyle(PokeUI.dim)
                        .frame(maxWidth: .infinity, minHeight: 20, alignment: .leading)
                        .padding(.horizontal, 6)
                        .background(RoundedRectangle(cornerRadius: 4).strokeBorder(PokeUI.keyline.opacity(0.6),
                                                                                    style: StrokeStyle(lineWidth: 1, dash: [3])))
                }
            }
        }
        .padding(6)
        .frame(maxHeight: .infinity, alignment: .top)
        .pokeWindow()
    }

    private var learned: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("LEARNED BY LV \(mon.level) (\(learnable.count))").font(.poke(8.5)).foregroundStyle(PokeUI.dim)
            if loading {
                Text("Loading moves…").font(.poke(9)).foregroundStyle(PokeUI.dim)
            } else if learnable.isEmpty {
                Text("No move list for this Pokémon yet (it loads from PokéAPI when you're online). Until then it uses moves of its type.")
                    .font(.poke(9)).foregroundStyle(PokeUI.dim).fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 3), GridItem(.flexible(), spacing: 3)], spacing: 3) {
                        ForEach(learnable, id: \.id) { move in
                            let index = selection.firstIndex(of: move.id)
                            Button { toggle(move) } label: {
                                MoveRow(move: move, mark: index.map { $0 + 1 }, selected: index != nil)
                            }
                            .buttonStyle(.plain)
                            .disabled(index == nil && selection.count >= 4)
                            .help(index != nil ? "Take \(move.displayName) out"
                                  : (selection.count >= 4 ? "Take a move out first" : "Use \(move.displayName)"))
                        }
                    }
                }
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .pokeWindow()
    }

    private func toggle(_ move: BattleMove) {
        if let i = selection.firstIndex(of: move.id) {
            selection.remove(at: i)
        } else if selection.count < 4 {
            selection.append(move.id)
        } else {
            return
        }
        game.setChosenMoves(selection, for: mon)
    }

    /// Starts from what it battles with now (your picks or the automatic ones).
    private func reload() async {
        learnable = await game.learnableMoves(for: mon)
        let current = await game.battleMoves(for: mon).map(\.id)
        let known = Set(learnable.map(\.id))
        let chosen = game.chosenMoves(for: mon).filter(known.contains)
        selection = chosen.isEmpty ? current.filter(known.contains) : chosen
        loading = false
    }
}

/// One move: type, name, power and category.
private struct MoveRow: View {
    let move: BattleMove
    /// Its slot number when picked.
    let mark: Int?
    let selected: Bool
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 4) {
            TypeIcon(type: move.type, size: 12)
            Text(move.displayName).font(.poke(9)).foregroundStyle(PokeUI.text).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 2)
            Text(move.physical ? "PHY" : "SPE").font(.poke(7.5)).foregroundStyle(PokeUI.dim)
            Text("\(move.power)").font(.poke(8.5).monospacedDigit()).foregroundStyle(PokeUI.dim)
                .frame(width: 22, alignment: .trailing)
            if let mark {
                Text("\(mark)").font(.poke(8)).foregroundStyle(PokeUI.ink)
                    .frame(width: 12, height: 12)
                    .background(Circle().fill(PokeUI.gold))
            }
        }
        .padding(.horizontal, 5)
        .frame(height: 20)
        .background(RoundedRectangle(cornerRadius: 4).fill(selected ? PokeUI.cell : (hovering ? PokeUI.panelAlt : PokeUI.panel)))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(selected ? PokeUI.gold.opacity(0.7) : PokeUI.keyline.opacity(0.7), lineWidth: 1))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
}
