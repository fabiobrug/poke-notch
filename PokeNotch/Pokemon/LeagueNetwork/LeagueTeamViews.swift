//
//  LeagueTeamViews.swift
//  PokeNotch
//
//  Your League defense team (up to six, any type; your gym's type gets a bonus),
//  every candidate in a grid, and the move picker: choose the four moves each
//  Pokémon battles with, from the ones it has learned. Picked moves are used in
//  every battle, not just the League's.
//

import SwiftUI

struct TeamScreen: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    @State private var editingMoves: UUID?
    /// Every candidate in a scrolling grid (the bench row only fits a few).
    @State private var showingAll = false

    var body: some View {
        if let id = editingMoves, let mon = game.leagueTeam(region).first(where: { $0.uuid == id }) {
            MovePicker(mon: mon) { editingMoves = nil }.id(mon.uuid)
        } else if showingAll {
            TeamPicker(region: region) { showingAll = false }
        } else {
            team
        }
    }

    private var team: some View {
        // One fetch of your Pokémon per render; everything below reads from it.
        let roster = game.leagueRoster(region)
        let team = roster.team
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                SectionLabel(text: "Defense team")
                if let type = roster.bonusType { BonusTag(type: type) }
                Spacer()
                Text(team.isEmpty ? "" : "Click: moves · hover: first / remove").font(.poke(8)).foregroundStyle(PokeUI.dim)
                Text("\(team.count)/\(LeagueBalance.teamSize)").font(.poke(9.5).monospacedDigit()).foregroundStyle(PokeUI.dim)
            }
            HStack(spacing: 4) {
                ForEach(0..<LeagueBalance.teamSize, id: \.self) { i in
                    if i < team.count {
                        TeamSlot(mon: team[i], first: i == 0, bonusType: roster.getsBonus(team[i]) ? roster.bonusType : nil,
                                 picked: !game.chosenMoves(for: team[i]).isEmpty) {
                            editingMoves = team[i].uuid
                        } onFirst: {
                            game.setLeagueAce(team[i], region: region)
                        } onRemove: {
                            game.removeFromLeagueTeam(team[i], region: region)
                        }
                    } else {
                        Button { showingAll = true } label: {
                            Text("+").font(.poke(16)).foregroundStyle(PokeUI.dim)
                                .frame(maxWidth: .infinity).frame(height: 62)
                                .background(RoundedRectangle(cornerRadius: 5).fill(PokeUI.panel))
                                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(PokeUI.keyline.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [3])))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("See every Pokémon you can add")
                    }
                }
            }
            HStack(spacing: 4) {
                Text(roster.candidates.isEmpty ? "No more Pokémon to add." : "ADD (\(roster.candidates.count))")
                    .font(.poke(8.5)).foregroundStyle(PokeUI.dim).lineLimit(1)
                if let type = roster.bonusType {
                    Text("· \(type.capitalized) ones get the bonus").font(.poke(8)).foregroundStyle(PokeUI.dim).lineLimit(1)
                }
                Spacer(minLength: 2)
                Button("See all") { showingAll = true }
                    .buttonStyle(PokeMiniButtonStyle())
                    .help("Every Pokémon you can pick, in a grid with search")
            }
            .frame(height: 16)
            ScrollView(.horizontal, showsIndicators: false) {
                // Lazy: sprites load as you scroll.
                LazyHStack(spacing: 3) {
                    ForEach(roster.candidates, id: \.uuid) { mon in
                        let block = roster.addBlockReason(mon)
                        Button { game.addToLeagueTeam(mon, region: region) } label: {
                            VStack(spacing: 0) {
                                SpriteImage(path: mon.spriteLocalPath, size: 34, trimmed: true)
                                LevelText(level: mon.level, size: 8.5)
                            }
                            .frame(width: 44, height: 48)
                            .background(RoundedRectangle(cornerRadius: 4).fill(PokeUI.panel))
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(PokeUI.keyline, lineWidth: 1))
                            .overlay(alignment: .topTrailing) {
                                if roster.getsBonus(mon), let type = roster.bonusType { TypeIcon(type: type, size: 9).padding(2) }
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(block != nil)
                        .help(block ?? "Add \(mon.displayName)")
                    }
                }
            }
            .frame(height: 50)
        }
    }

    private struct TeamSlot: View {
        let mon: OwnedPokemon
        /// Opens every battle (just a quiet mark).
        let first: Bool
        /// Your gym's type when this Pokémon shares it.
        let bonusType: String?
        /// You picked its moves (vs automatic).
        let picked: Bool
        let onMoves: () -> Void
        let onFirst: () -> Void
        let onRemove: () -> Void
        @State private var hovering = false

        var body: some View {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 1) {
                    SpriteImage(path: mon.spriteLocalPath, size: 38, trimmed: true)
                    Text(mon.displayName).font(.poke(8)).foregroundStyle(PokeUI.text).lineLimit(1).minimumScaleFactor(0.7)
                    LevelText(level: mon.level, size: 8)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 62)
                .background(RoundedRectangle(cornerRadius: 5).fill(hovering ? PokeUI.panelAlt : PokeUI.panel))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(PokeUI.keyline, lineWidth: 1))
                HStack(spacing: 2) {
                    if first {
                        Text("1ST").font(.poke(7)).foregroundStyle(PokeUI.dim).help("Goes out first")
                    }
                    if let bonusType {
                        TypeIcon(type: bonusType, size: 10).help("\(bonusType.capitalized) bonus: stronger in your gym")
                    }
                    if picked {
                        Text("MOVES").font(.poke(7)).foregroundStyle(PokeUI.blue).help("You picked its moves")
                    }
                }
                .padding(3)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                if hovering {
                    Button(action: onRemove) {
                        Text("×").font(.poke(10)).foregroundStyle(.white).frame(width: 14, height: 14)
                            .background(Circle().fill(PokeUI.red))
                    }
                    .buttonStyle(.plain).padding(2)
                    .help("Remove from the team")
                    if !first {
                        Button(action: onFirst) {
                            Text("1ST").font(.poke(7)).foregroundStyle(PokeUI.ink)
                                .padding(.horizontal, 3).padding(.vertical, 1)
                                .background(RoundedRectangle(cornerRadius: 2).fill(PokeUI.frame))
                        }
                        .buttonStyle(.plain)
                        .padding(3)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .help("Send it out first")
                    }
                }
            }
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            // One tap only: a double-tap gesture made every click wait to see if a
            // second one was coming.
            .onTapGesture(perform: onMoves)
            .contextMenu {
                Button("Moves…", action: onMoves)
                Button("Goes first", action: onFirst)
                Button("Remove", action: onRemove)
            }
            .help("\(mon.displayName): click to pick its moves")
        }
    }
}

/// "WATER BONUS +10% · MOVES ×1.2" — your gym's type perk.
private struct BonusTag: View {
    let type: String

    var body: some View {
        HStack(spacing: 4) {
            TypeChip(type: type, height: 11)
            Text("BONUS +\(Int(LeagueBalance.typeStatBonus * 100))% · MOVES ×\(LeagueBalance.typeMovePower.formatted())")
                .font(.poke(8.5)).foregroundStyle(PokeUI.dim)
        }
        .help("Any type can join. In League battles your \(type.capitalized) Pokémon get +\(Int(LeagueBalance.typeStatBonus * 100))% stats and \(type.capitalized) moves hit ×\(LeagueBalance.typeMovePower.formatted()) harder.")
    }
}

// MARK: - Every candidate

/// All the Pokémon you can add in a scrolling grid with search.
struct TeamPicker: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    let onBack: () -> Void
    @State private var query = ""

    var body: some View {
        // One fetch per render, like the Team screen.
        let roster = game.leagueRoster(region)
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let list = q.isEmpty ? roster.candidates : roster.candidates.filter { mon in
            mon.displayName.lowercased().contains(q) || mon.types.contains { $0.hasPrefix(q) }
        }
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Button("Back", action: onBack).buttonStyle(PokeMiniButtonStyle())
                Text("ADD TO YOUR TEAM (\(roster.candidates.count))").font(.poke(9)).foregroundStyle(PokeUI.text)
                if let type = roster.bonusType {
                    TypeIcon(type: type, size: 10)
                    Text("= bonus").font(.poke(8)).foregroundStyle(PokeUI.dim)
                }
                Spacer(minLength: 4)
                ZStack(alignment: .leading) {
                    if query.isEmpty {
                        Text("Search name or type").font(.poke(9)).foregroundStyle(PokeUI.dim.opacity(0.75))
                            .allowsHitTesting(false)
                    }
                    TextField("", text: $query).textFieldStyle(.plain).font(.poke(9.5)).foregroundStyle(PokeUI.text)
                }
                .padding(.horizontal, 6)
                .frame(width: 132, height: 18)
                .background(RoundedRectangle(cornerRadius: 4).fill(PokeUI.panel))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(PokeUI.keyline, lineWidth: 1))
                Text("TEAM \(roster.team.count)/\(LeagueBalance.teamSize)")
                    .font(.poke(9).monospacedDigit()).foregroundStyle(PokeUI.dim)
            }
            .frame(height: 22)
            ScrollView(.vertical, showsIndicators: true) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 54), spacing: 3)], spacing: 3) {
                    ForEach(list, id: \.uuid) { mon in
                        let block = roster.addBlockReason(mon)
                        Button { pick(mon, teamCount: roster.team.count) } label: {
                            VStack(spacing: 0) {
                                SpriteImage(path: mon.spriteLocalPath, size: 32, trimmed: true)
                                Text(mon.displayName).font(.poke(7.5)).foregroundStyle(PokeUI.text)
                                    .lineLimit(1).minimumScaleFactor(0.6)
                                LevelText(level: mon.level, size: 8)
                            }
                            .padding(.horizontal, 2)
                            .frame(maxWidth: .infinity).frame(height: 58)
                            .background(RoundedRectangle(cornerRadius: 4).fill(PokeUI.panel))
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(PokeUI.keyline, lineWidth: 1))
                            .overlay(alignment: .topTrailing) {
                                if roster.getsBonus(mon), let type = roster.bonusType { TypeIcon(type: type, size: 9).padding(3) }
                            }
                            .opacity(block == nil ? 1 : 0.45)
                        }
                        .buttonStyle(.plain)
                        .disabled(block != nil)
                        .help(block ?? "Add \(mon.displayName)")
                    }
                }
                .padding(.trailing, 6)
                if list.isEmpty {
                    Text(q.isEmpty ? "No more Pokémon to add." : "No Pokémon matches “\(query)”.")
                        .font(.poke(9)).foregroundStyle(PokeUI.dim).padding(6)
                }
            }
        }
    }

    /// Adds it (staying here to add more); back to the team once it's full.
    private func pick(_ mon: OwnedPokemon, teamCount: Int) {
        game.addToLeagueTeam(mon, region: region)
        if teamCount + 1 >= LeagueBalance.teamSize { onBack() }
    }
}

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
