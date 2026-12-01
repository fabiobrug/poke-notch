//
//  LeagueTeamViews.swift
//  PokeNotch
//
//  Your League defense team (up to six, the ace leads) and the move picker: choose
//  the four moves each Pokémon battles with, from the ones it has learned. Picked
//  moves are used in every battle, not just the League's.
//

import SwiftUI

struct TeamScreen: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    @State private var editingMoves: UUID?
    /// The bench shows Pokémon of your type, or any type for your ace.
    @State private var pickingAce = false
    /// Every candidate in a scrolling grid (the bench row only fits a few).
    @State private var showingAll = false

    var body: some View {
        if let id = editingMoves, let mon = game.leagueTeam(region).first(where: { $0.uuid == id }) {
            MovePicker(mon: mon) { editingMoves = nil }.id(mon.uuid)
        } else if showingAll {
            TeamPicker(region: region, aceMode: $pickingAce) { showingAll = false }
        } else {
            team
        }
    }

    private var team: some View {
        // One fetch of your Pokémon per render; everything below reads from it.
        let roster = game.leagueRoster(region)
        let team = roster.team
        let specialty = roster.specialty
        let aceMode = pickingAce && specialty != nil
        let candidates = aceMode ? roster.aceCandidates : roster.candidates
        let offTypeAce = roster.aceIsOffType
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                SectionLabel(text: "Defense team")
                if let type = specialty {
                    TypeChip(type: type, height: 11)
                    Text("ONLY · ACE: ANY TYPE").font(.poke(8.5)).foregroundStyle(PokeUI.dim)
                } else {
                    Text("CHAMPION · ANY TYPE").font(.poke(8.5)).foregroundStyle(PokeUI.gold)
                }
                Spacer()
                Text(team.isEmpty ? "" : "Click: moves · double-click: ace").font(.poke(8)).foregroundStyle(PokeUI.dim)
                Text("\(team.count)/\(LeagueBalance.teamSize)").font(.poke(9.5).monospacedDigit()).foregroundStyle(PokeUI.dim)
            }
            HStack(spacing: 4) {
                ForEach(0..<LeagueBalance.teamSize, id: \.self) { i in
                    if i < team.count {
                        TeamSlot(mon: team[i], isAce: i == 0, offType: i == 0 && offTypeAce,
                                 picked: !game.chosenMoves(for: team[i]).isEmpty) {
                            editingMoves = team[i].uuid
                        } onAce: {
                            game.setLeagueAce(team[i], region: region)
                        } onRemove: {
                            game.removeFromLeagueTeam(team[i], region: region)
                        }
                    } else {
                        Button { pickingAce = false; showingAll = true } label: {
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
                if let type = specialty {
                    benchTab("ADD \(type.uppercased()) (\(roster.candidates.count))", selected: !aceMode) { pickingAce = false }
                    benchTab("ACE OF ANY TYPE (\(roster.aceCandidates.count))", selected: aceMode) { pickingAce = true }
                    Spacer(minLength: 2)
                    Text(aceMode ? (offTypeAce ? "Picking another one replaces your current ace" : "Only one Pokémon: your ace")
                                 : (offTypeAce ? "Making a \(type.capitalized) Pokémon your ace sends the other back" : ""))
                        .font(.poke(8)).foregroundStyle(PokeUI.dim).lineLimit(1).minimumScaleFactor(0.8)
                } else {
                    Text(candidates.isEmpty ? "No more Pokémon to add." : "ADD (\(candidates.count))")
                        .font(.poke(8.5)).foregroundStyle(PokeUI.dim).lineLimit(1)
                    Spacer(minLength: 2)
                }
                Button("See all") { showingAll = true }
                    .buttonStyle(PokeMiniButtonStyle())
                    .help("Every Pokémon you can pick, in a grid with search")
            }
            .frame(height: 16)
            ScrollView(.horizontal, showsIndicators: false) {
                // Lazy: sprites load as you scroll (the ace list can hold hundreds).
                LazyHStack(spacing: 3) {
                    ForEach(candidates, id: \.uuid) { mon in
                        let block = aceMode ? roster.aceBlockReason(mon) : roster.addBlockReason(mon)
                        Button {
                            if aceMode { game.setLeagueAce(mon, region: region) } else { game.addToLeagueTeam(mon, region: region) }
                        } label: {
                            VStack(spacing: 0) {
                                SpriteImage(path: mon.spriteLocalPath, size: 34, trimmed: true)
                                LevelText(level: mon.level, size: 8.5)
                            }
                            .frame(width: 44, height: 48)
                            .background(RoundedRectangle(cornerRadius: 4).fill(PokeUI.panel))
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(aceMode ? PokeUI.gold.opacity(0.6) : PokeUI.keyline, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(block != nil)
                        .help(block ?? (aceMode ? "Make \(mon.displayName) your ace" : "Add \(mon.displayName)"))
                    }
                    if candidates.isEmpty, specialty != nil {
                        Text(aceMode ? "No Pokémon of another type." : "No more \(specialty!.capitalized) Pokémon to add.")
                            .font(.poke(8.5)).foregroundStyle(PokeUI.dim)
                    }
                }
            }
            .frame(height: 50)
        }
    }

    fileprivate func benchTab(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                PokeArrow(size: 5).opacity(selected ? 1 : 0)
                Text(title).font(.poke(8.5)).foregroundStyle(selected ? PokeUI.text : PokeUI.dim)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private struct TeamSlot: View {
        let mon: OwnedPokemon
        let isAce: Bool
        /// The ace is off your specialty (shown with its own type).
        let offType: Bool
        /// You picked its moves (vs automatic).
        let picked: Bool
        let onMoves: () -> Void
        let onAce: () -> Void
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
                .background(RoundedRectangle(cornerRadius: 5).fill(isAce ? PokeUI.cell : (hovering ? PokeUI.panelAlt : PokeUI.panel)))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(isAce ? PokeUI.gold : PokeUI.keyline, lineWidth: isAce ? 1.5 : 1))
                HStack(spacing: 2) {
                    if isAce {
                        Text("ACE").font(.poke(7.5)).foregroundStyle(PokeUI.ink)
                            .padding(.horizontal, 3).background(RoundedRectangle(cornerRadius: 2).fill(PokeUI.gold))
                    }
                    if offType, let type = mon.types.first {
                        TypeIcon(type: type, size: 10).help("Your ace may be any type")
                    }
                    if picked {
                        Text("MOVES").font(.poke(7.5)).foregroundStyle(.white)
                            .padding(.horizontal, 3).background(RoundedRectangle(cornerRadius: 2).fill(PokeUI.blue.opacity(0.85)))
                            .help("You picked its moves")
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
                }
            }
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .onTapGesture(count: 2, perform: onAce)
            .onTapGesture(count: 1, perform: onMoves)
            .contextMenu {
                Button("Moves…", action: onMoves)
                Button("Make Ace", action: onAce)
                Button("Remove", action: onRemove)
            }
            .help("\(mon.displayName): click to pick its moves\(isAce ? "" : ", double-click to make it your ace")")
        }
    }
}

// MARK: - Every candidate

/// All the Pokémon you can add (or make your ace) in a scrolling grid with search.
struct TeamPicker: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    @Binding var aceMode: Bool
    let onBack: () -> Void
    @State private var query = ""

    var body: some View {
        // One fetch per render, like the Team screen.
        let roster = game.leagueRoster(region)
        let ace = aceMode && roster.specialty != nil
        let all = ace ? roster.aceCandidates : roster.candidates
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let list = q.isEmpty ? all : all.filter { mon in
            mon.displayName.lowercased().contains(q) || mon.types.contains { $0.hasPrefix(q) }
        }
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Button("Back", action: onBack).buttonStyle(PokeMiniButtonStyle())
                if let type = roster.specialty {
                    tab("\(type.uppercased()) (\(roster.candidates.count))", selected: !ace) { aceMode = false }
                    tab("ACE · ANY TYPE (\(roster.aceCandidates.count))", selected: ace) { aceMode = true }
                } else {
                    Text("ANY TYPE (\(roster.candidates.count))").font(.poke(8.5)).foregroundStyle(PokeUI.text)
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
                        let block = ace ? roster.aceBlockReason(mon) : roster.addBlockReason(mon)
                        Button { pick(mon, ace: ace, teamCount: roster.team.count) } label: {
                            VStack(spacing: 0) {
                                SpriteImage(path: mon.spriteLocalPath, size: 32, trimmed: true)
                                Text(mon.displayName).font(.poke(7.5)).foregroundStyle(PokeUI.text)
                                    .lineLimit(1).minimumScaleFactor(0.6)
                                LevelText(level: mon.level, size: 8)
                            }
                            .padding(.horizontal, 2)
                            .frame(maxWidth: .infinity).frame(height: 58)
                            .background(RoundedRectangle(cornerRadius: 4).fill(PokeUI.panel))
                            .overlay(RoundedRectangle(cornerRadius: 4)
                                .strokeBorder(ace ? PokeUI.gold.opacity(0.6) : PokeUI.keyline, lineWidth: 1))
                            .opacity(block == nil ? 1 : 0.45)
                        }
                        .buttonStyle(.plain)
                        .disabled(block != nil)
                        .help(block ?? (ace ? "Make \(mon.displayName) your ace" : "Add \(mon.displayName)"))
                    }
                }
                .padding(.trailing, 6)
                if list.isEmpty {
                    Text(q.isEmpty ? (ace ? "No Pokémon of another type." : "No more Pokémon to add.")
                                   : "No Pokémon matches “\(query)”.")
                        .font(.poke(9)).foregroundStyle(PokeUI.dim).padding(6)
                }
            }
        }
    }

    /// Adds it (staying here to add more), or makes it your ace and goes back.
    private func pick(_ mon: OwnedPokemon, ace: Bool, teamCount: Int) {
        if ace {
            game.setLeagueAce(mon, region: region)
            onBack()
        } else {
            game.addToLeagueTeam(mon, region: region)
            if teamCount + 1 >= LeagueBalance.teamSize { onBack() }
        }
    }

    private func tab(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                PokeArrow(size: 5).opacity(selected ? 1 : 0)
                Text(title).font(.poke(8.5)).foregroundStyle(selected ? PokeUI.text : PokeUI.dim)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
