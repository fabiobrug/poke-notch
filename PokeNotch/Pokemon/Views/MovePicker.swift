//
//  MovePicker.swift
//  PokeNotch
//
//  The move picker, opened from the Party: choose the four moves a Pokémon
//  battles with, from the ones it has learned and the ones Gym Leaders gave you
//  (LeaderMoves.swift). Picked moves are used in every battle (League, gyms, raids,
//  the Tower).
//

import SwiftUI

// MARK: - Moves

/// The four moves a Pokémon battles with, picked from what it has learned.
struct MovePicker: View {
    @EnvironmentObject var game: GameStore
    let mon: OwnedPokemon
    let onBack: () -> Void

    @State private var learnable: [BattleMove] = []
    /// Gym Leaders' moves your badges let you teach it.
    @State private var lessons: [BattleMove] = []
    @State private var showLessons = false
    /// "Geodude learned Rock Tomb!", for a moment.
    @State private var learnedLine: String?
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
                if let learnedLine {
                    Text(learnedLine).font(.poke(9)).foregroundStyle(PokeUI.gold).pokeTextShadow()
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .task(id: learnedLine) {
                            try? await Task.sleep(for: .seconds(3))
                            if !Task.isCancelled { self.learnedLine = nil }
                        }
                } else {
                    Text(game.chosenMoves(for: mon).isEmpty ? "PICKED AUTOMATICALLY" : "PICKED BY YOU")
                        .font(.poke(8)).foregroundStyle(game.chosenMoves(for: mon).isEmpty ? PokeUI.dim : PokeUI.gold)
                }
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
                if i < selection.count, let move = (learnable + lessons).first(where: { $0.id == selection[i] }) {
                    Button { toggle(move) } label: { MoveRow(move: move, mark: nil, selected: true, leader: leader(of: move)) }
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
            HStack(spacing: 8) {
                listTitle("LEARNED BY LV \(mon.level) (\(learnable.count))", on: !showLessons) { showLessons = false }
                if !game.badges.isEmpty {
                    listTitle("FROM GYM LEADERS (\(lessons.count))", on: showLessons) { showLessons = true }
                        .help("Moves your badges brought. Teach them whenever you want, to any Pokémon that can learn them.")
                }
            }
            if loading {
                Text("Loading moves…").font(.poke(9)).foregroundStyle(PokeUI.dim)
            } else if showLessons && lessons.isEmpty && loaded {
                Text("\(mon.displayName) can't learn any new move from the Gym Leaders you've beaten.")
                    .font(.poke(9)).foregroundStyle(PokeUI.dim).fixedSize(horizontal: false, vertical: true)
            } else if !showLessons && learnable.isEmpty && loaded {
                Text("\(mon.displayName) hasn't learned an attack yet. Until then it uses moves of its type.")
                    .font(.poke(9)).foregroundStyle(PokeUI.dim).fixedSize(horizontal: false, vertical: true)
            } else if !loaded {
                Text("No move list for this Pokémon yet (it loads from PokéAPI when you're online). Until then it uses moves of its type.")
                    .font(.poke(9)).foregroundStyle(PokeUI.dim).fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 3), GridItem(.flexible(), spacing: 3)], spacing: 3) {
                        ForEach(showLessons ? lessons : learnable, id: \.id) { move in
                            let index = selection.firstIndex(of: move.id)
                            Button { toggle(move) } label: {
                                MoveRow(move: move, mark: index.map { $0 + 1 }, selected: index != nil,
                                        leader: showLessons ? leader(of: move) : nil)
                            }
                            .buttonStyle(.plain)
                            .disabled(index == nil && selection.count >= 4)
                            .help(help(for: move, picked: index != nil))
                        }
                    }
                }
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .pokeWindow()
    }

    /// The title of one of the two lists; click it to see that list.
    private func listTitle(_ text: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.poke(8.5)).foregroundStyle(on ? PokeUI.gold : PokeUI.dim)
                .lineLimit(1).minimumScaleFactor(0.8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Its move list is here (it comes from PokéAPI the first time).
    private var loaded: Bool { game.extras.state.learnsetCache[mon.pokemonID] != nil }

    /// Who gave you this move (nil for the ones it learned by itself).
    private func leader(of move: BattleMove) -> Gym? {
        lessons.contains(move) ? LeaderMoves.gym(for: move.id) : nil
    }

    private func help(for move: BattleMove, picked: Bool) -> String {
        if picked { return "Take \(move.displayName) out" }
        if selection.count >= 4 { return "Take a move out first" }
        return leader(of: move).map { "Teach \(move.displayName), from \($0.leader), to \(mon.displayName)" } ?? "Use \(move.displayName)"
    }

    private func toggle(_ move: BattleMove) {
        if let i = selection.firstIndex(of: move.id) {
            selection.remove(at: i)
            learnedLine = nil
        } else if selection.count < 4 {
            selection.append(move.id)
            if lessons.contains(move) { learnedLine = "\(mon.displayName) learned \(move.displayName)!" }
        } else {
            return
        }
        game.setChosenMoves(selection, for: mon)
    }

    /// Starts from what it battles with now (your picks or the automatic ones).
    private func reload() async {
        learnable = await game.learnableMoves(for: mon)
        lessons = await game.leaderLessons(for: mon)
        let current = await game.battleMoves(for: mon).map(\.id)
        let known = Set((learnable + lessons).map(\.id))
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
    /// The Gym Leader who gave you this move: shows their badge.
    var leader: Gym?
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 4) {
            TypeIcon(type: move.type, size: 12)
            Text(move.displayName).font(.poke(9)).foregroundStyle(PokeUI.text).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 2)
            if let leader { BadgeIcon(gym: leader, earned: true, size: 12) }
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
