//
//  RivalViews.swift
//  PokeNotch
//
//  Your rivals in the Record screen: everyone you've met, how close you are, and
//  a page about each one. (A visiting rival stands in the gym scene and talks in
//  its text box: see GymScreen and GymScene.)
//

import SwiftUI

nonisolated enum RivalColors {
    static let tag = Color(hex: 0xA58BFF)
    static let fill = Color(hex: 0x7C5CD6)
}

/// How close you two are: one star per step.
private struct BondStars: View {
    let bond: RivalBond
    var size: CGFloat = 9

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1..<RivalBond.allCases.count, id: \.self) { i in
                ShinyStar().fill(i <= bond.rawValue ? RivalColors.tag : PokeUI.keyline).frame(width: size, height: size)
            }
        }
        .help(bond.next.map { "\(bond.title). Next: \($0.title)." } ?? bond.title)
    }
}

struct RivalsPage: View {
    @EnvironmentObject var game: GameStore
    @State private var open: String?

    init(open: String? = nil) { _open = State(initialValue: open) }

    var body: some View {
        if let id = open, let rival = game.rival(id), let c = RivalCast.character(id) {
            RivalDetail(rival: rival, character: c) { open = nil }
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 2) {
                    ForEach(game.network.rivals.filter { RivalCast.character($0.id) != nil }) { rival in
                        RivalRow(rival: rival) { open = rival.id }
                    }
                    ForEach(RivalCast.all.filter { c in !game.network.rivals.contains { $0.id == c.id } }) { c in
                        unknown(c)
                    }
                }
                .padding(5)
            }
        }
    }

    private func unknown(_ c: RivalCharacter) -> some View {
        HStack(spacing: 6) {
            Text("?").font(.poke(13)).foregroundStyle(PokeUI.keyline).frame(width: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text("???").font(.poke(9.5)).foregroundStyle(PokeUI.dim)
                Text(c.unlock.hint).font(.poke(8)).foregroundStyle(PokeUI.dim).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 4).fill(PokeUI.panelAlt.opacity(0.5)))
    }
}

private struct RivalRow: View {
    let rival: LeagueRival
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                TrainerSprite(id: rival.look, size: 26)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(rival.name).font(.poke(9.5)).foregroundStyle(PokeUI.text)
                        BondStars(bond: rival.bond, size: 8)
                    }
                    Text(rival.epithet ?? "").font(.poke(8)).foregroundStyle(PokeUI.dim).lineLimit(1)
                }
                Spacer(minLength: 2)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(RivalText.score(rival)).font(.poke(8.5).monospacedDigit())
                        .foregroundStyle(rival.playerWins > rival.rivalWins ? PokeUI.green
                                         : (rival.playerWins < rival.rivalWins ? PokeUI.red : PokeUI.text))
                    Text(rival.bond.title).font(.poke(8)).foregroundStyle(RivalColors.tag)
                }
                PokeArrow(color: hovering ? PokeUI.frame : PokeUI.dim, size: 6)
            }
            .padding(.horizontal, 4)
            .frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 4).fill(hovering ? PokeUI.cell : PokeUI.panelAlt))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

nonisolated enum RivalText {
    /// "You lead 2–1"
    static func score(_ r: LeagueRival) -> String {
        guard r.meetings > 0 else { return "No battles yet" }
        if r.playerWins == r.rivalWins { return "Tied \(r.playerWins)–\(r.rivalWins)" }
        return r.playerWins > r.rivalWins ? "You lead \(r.playerWins)–\(r.rivalWins)" : "\(r.name) leads \(r.rivalWins)–\(r.playerWins)"
    }
}

/// Everything about one of them.
private struct RivalDetail: View {
    let rival: LeagueRival
    let character: RivalCharacter
    let onBack: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            VStack(spacing: 2) {
                TrainerSprite(id: rival.look, size: 84)
                BondStars(bond: rival.bond, size: 11)
                Text(rival.bond.title).font(.poke(8.5)).foregroundStyle(RivalColors.tag)
                Spacer(minLength: 0)
                Button("Back", action: onBack).buttonStyle(PokeMiniButtonStyle())
            }
            .frame(width: 92)
            VStack(alignment: .leading, spacing: 4) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(rival.name).font(.poke(13)).foregroundStyle(PokeUI.text).pokeTextShadow()
                    Text(character.epithet).font(.poke(8.5)).foregroundStyle(RivalColors.tag).lineLimit(1)
                }
                Text(character.about).font(.poke(9)).foregroundStyle(PokeUI.text.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
                fact("Between you", RivalText.score(rival))
                fact("Their record", "\(rival.careerWins)–\(rival.careerLosses)")
                fact("Story", "\(rival.scenes) of \(character.visits.count) talks")
                if rival.scenes >= character.visits.count { fact("Left you", character.keepsake, color: PokeUI.gold) }
                Spacer(minLength: 0)
                HStack(spacing: 1) {
                    ForEach(character.team, id: \.self) { species in
                        if rival.seenTeam.contains(species) {
                            PokemonIcon(pokemonID: species, spritePath: nil, scale: 0.8)
                        } else {
                            Text("?").font(.poke(11)).foregroundStyle(PokeUI.keyline).frame(width: 32, height: 24)
                        }
                    }
                }
                .help("Their team (the ones you've seen)")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(7)
    }

    private func fact(_ label: String, _ value: String, color: Color = PokeUI.text) -> some View {
        HStack(spacing: 4) {
            Text(label).font(.poke(8.5)).foregroundStyle(PokeUI.dim)
            Text(value).font(.poke(8.5).monospacedDigit()).foregroundStyle(color).lineLimit(1)
        }
    }
}

/// A rival's visit, page by page: their words, then what they left you.
struct RivalTalk: Equatable {
    let rival: LeagueRival
    var pages: [String]
    var index = 0
    /// Their words are over (what they left is already in `pages`).
    var finished = false

    var text: String { pages.indices.contains(index) ? pages[index] : "" }
}

/// The games' conversation: whoever's talking over a text box two lines tall.
struct RivalTalkBox: View {
    let talk: RivalTalk
    let onAdvance: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: -3) {
            TrainerSprite(id: talk.rival.look, size: 96)
                .padding(.leading, 18)
            PokeDialogBox(text: talk.text, hasMore: true, onAdvance: onAdvance)
                .frame(height: 52)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .background(
            LinearGradient(colors: [PokeUI.ink.opacity(0.25), PokeUI.ink.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
                .onTapGesture(perform: onAdvance)
        )
    }
}
