//
//  GymDecorViews.swift
//  PokeNotch
//
//  The Decor page: which of the things you own show in your room, with a small
//  picture of it. Hiding something only changes how the room looks.
//

import SwiftUI

/// Your room as it will look, small.
struct GymDecorPreview: View {
    @EnvironmentObject var game: GameStore
    let gym: PlayerGym
    let rank: LeagueRank
    let region: GymRegion
    let build: GymBuild
    let reputation: Int
    var width: CGFloat = 130

    /// The real scene's size, shrunk to fit.
    private static let scene = CGSize(width: 250, height: 131)
    private static let person: CGFloat = 58
    private static let floor: CGFloat = 23

    var body: some View {
        let scale = width / Self.scene.width
        ZStack(alignment: .bottom) {
            LeagueRoomBackdrop(rank: rank, room: gym.room(for: rank), color: TypeArt.color(gym.type))
            GymBackProps(build: build, type: gym.type, region: region, reputation: reputation,
                         trophy: game.showsTrophy, personHeight: Self.person, size: CGSize(width: Self.scene.width, height: 80), tick: 0)
                .padding(.bottom, Self.floor)
            HStack(alignment: .bottom, spacing: 4) {
                TrainerSprite(id: game.trainerSpriteID, flipped: true, figureHeight: Self.person)
                if let partner = game.activePokemon() {
                    HeightSprite(path: partner.spriteLocalPath, height: 34, maxWidth: 60)
                }
            }
            .padding(.bottom, Self.floor + 5)
        }
        .frame(width: Self.scene.width, height: Self.scene.height)
        .scaleEffect(scale)
        .frame(width: width, height: Self.scene.height * scale)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(PokeUI.frame.opacity(0.5), lineWidth: 1))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Everything you can own, one row per part: lit things show in your room.
struct GymDecorPage: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    let build: GymBuild

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Click anything you own to show or hide it. Hidden things keep working.")
                .font(.poke(8.5)).foregroundStyle(PokeUI.dim).lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 2)
            ForEach(GymPart.allCases) { part in
                HStack(spacing: 3) {
                    Text(part.name).font(.poke(9)).foregroundStyle(PokeUI.text).pokeTextShadow()
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: 78, alignment: .leading)
                    ForEach(1...GymPart.maxLevel, id: \.self) { level in
                        DecorChip(name: part.piece(level), owned: level <= build.level(part),
                                  shown: build.shown(part).contains(level)) {
                            game.toggleGymPiece(part, level)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }
            HStack(spacing: 3) {
                Text("Awards").font(.poke(9)).foregroundStyle(PokeUI.text).pokeTextShadow()
                    .frame(width: 78, alignment: .leading)
                DecorChip(name: GymStatue.name(region), owned: build.statue, shown: build.showsStatue) {
                    game.toggleStatueShown()
                }
                DecorChip(name: "World trophy", owned: game.career.worldTitles > 0, shown: game.showsTrophy) {
                    game.toggleTrophyShown()
                }
            }
            .frame(maxHeight: .infinity)
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .pokeWindow()
    }
}

/// One thing: lit when it shows, dark when you hid it, faint when you don't own it.
private struct DecorChip: View {
    let name: String
    let owned: Bool
    let shown: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(shown ? PokeUI.gold : .clear)
                    .overlay(RoundedRectangle(cornerRadius: 1).strokeBorder(shown ? PokeUI.gold : PokeUI.dim, lineWidth: 1))
                    .frame(width: 6, height: 6)
                    .opacity(owned ? 1 : 0)
                Text(name).font(.poke(8.5)).foregroundStyle(shown ? PokeUI.text : PokeUI.dim)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 5)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 3).fill(shown ? PokeUI.cell : PokeUI.ink.opacity(0.5)))
            .overlay(RoundedRectangle(cornerRadius: 3)
                .strokeBorder(hovering && owned ? PokeUI.frame : PokeUI.frame.opacity(shown ? 0.35 : 0.12), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!owned)
        .onHover { hovering = $0 }
        .help(owned ? (shown ? "Shows in your gym. Click to hide it." : "Hidden. Click to show it.") : "You don't have this yet")
        .accessibilityAddTraits(shown ? .isSelected : [])
    }
}
