//
//  TowerView.swift
//  PokeNotch
//
//  Battle tab → Tower: your three vs. the next challenger, streak, and rewards.
//

import SwiftUI

struct TowerView: View {
    @EnvironmentObject var game: GameStore
    @State private var opponentSprites: [Int: String] = [:]

    var body: some View {
        if game.towerUnlocked {
            tower
        } else {
            locked
        }
    }

    private var locked: some View {
        VStack(spacing: 8) {
            Image(systemName: "building.columns.fill")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(.white.opacity(0.35))
            Text("BATTLE TOWER").font(.system(size: 13, weight: .black).italic())
            Text("Only Champions may enter. Conquer any region's Pokémon League to unlock flat-rules battles, win streaks, Mega Stones and a guaranteed shiny at 49 wins.")
                .font(.system(size: 10)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .gamePanel(tint: Color(hex: 0x64748B), glow: UnitPoint(x: 0.5, y: 0.3))
        .padding(.horizontal, 14)
    }

    private var tower: some View {
        let opponent = game.towerNextOpponent()
        let lineup = game.towerLineup()
        let block = game.towerBlockReason()
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                Text("BATTLE TOWER")
                    .font(.system(size: 11, weight: .black).italic())
                    .foregroundStyle(Color(hex: 0x111111))
                    .padding(.horizontal, 14).frame(height: 20)
                    .background(SlantedShape(slant: 0.45).fill(Color(hex: 0xF4F4F5)))
                    .overlay(alignment: .bottom) { SlantedShape(slant: 0.45).fill(Color(hex: 0x64748B)).frame(height: 3) }
                GameChip(text: "Streak \(game.tower.streak)", icon: "flame.fill", color: PokeGameColors.fight, filled: game.tower.streak > 0)
                GameChip(text: "Best \(game.tower.best)", icon: "trophy.fill")
                Spacer()
                Text("Lv. \(TowerRules.flatLevel) flat · 3 vs 3")
                    .font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
            }

            HStack(alignment: .bottom, spacing: 10) {
                side(title: "YOU", sprites: lineup.map { ($0.uuid.uuidString, $0.spriteLocalPath, $0.typeColor) }, flipped: true)
                Text("VS").font(.system(size: 20, weight: .black).italic()).foregroundStyle(.white.opacity(0.8))
                    .padding(.bottom, 14)
                VStack(spacing: 2) {
                    side(title: "\(opponent.trainerClass.uppercased()) \(opponent.name.uppercased())",
                         sprites: opponent.roster.map { ("\($0)", game.isSeen($0) ? (opponentSprites[$0] ?? game.cachedSpeciesSprite($0)) : nil,
                                                         Color.white.opacity(0.3)) },
                         flipped: false, silhouette: true)
                    if opponent.isTycoon {
                        Label("Brings a Mega Evolution", systemImage: "circle.hexagongrid.fill")
                            .font(.system(size: 8, weight: .bold)).foregroundStyle(PokeColors.megaGlow)
                    }
                }
            }
            .frame(maxWidth: .infinity)

            HStack(spacing: 8) {
                Text(nextRewardLine)
                    .font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary).lineLimit(2)
                Spacer()
                Button {
                    Task { await game.startTowerBattle() }
                } label: {
                    Label(opponent.isTycoon ? "Face the Tycoon" : "Battle", systemImage: "bolt.fill")
                }
                .buttonStyle(.game(PokeGameColors.fight, compact: true))
                .disabled(block != nil || game.isBusy)
                .help(block ?? "Costs \(TowerRules.energyCost) energy (you have \(game.battleEnergy))")
            }
        }
        .padding(10)
        .gamePanel(tint: Color(hex: 0x64748B), glow: UnitPoint(x: 0.5, y: 0.2), strength: 0.7)
        .padding(.horizontal, 14)
        .task(id: opponent.roster) {
            for id in opponent.roster where game.isSeen(id) && game.cachedSpeciesSprite(id) == nil {
                if let path = await game.loadSpeciesSprite(id) { opponentSprites[id] = path }
            }
        }
    }

    private var nextRewardLine: String {
        let next = game.tower.streak + 1
        let upcoming = (next...(next + 48)).first { TowerRules.reward(afterWinStreak: $0) != nil } ?? next
        let prize: String = switch TowerRules.reward(afterWinStreak: upcoming) {
        case .megaStone: "a Mega Stone"
        case .mysteryEgg: "a Mystery Egg"
        case .shinyEncounter: "a guaranteed shiny"
        case nil: "Candy"
        }
        return "Win \(upcoming - game.tower.streak) more in a row for \(prize). Each win: \(TowerRules.candy(afterWinStreak: next)) Candy."
    }

    private func side(title: String, sprites: [(String, String?, Color)], flipped: Bool, silhouette: Bool = false) -> some View {
        VStack(spacing: 2) {
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(sprites, id: \.0) { item in
                    ZStack(alignment: .bottom) {
                        BattlePlatform(color: item.2, width: 50).offset(y: 3)
                        if let path = item.1 {
                            SpriteImage(path: path, size: 44, silhouette: silhouette)
                                .scaleEffect(x: flipped ? -1 : 1, y: 1)
                        } else {
                            Text("?").font(.system(size: 18, weight: .black)).foregroundStyle(.white.opacity(0.25))
                                .frame(width: 44, height: 44)
                        }
                    }
                }
            }
            Text(title).font(.system(size: 8, weight: .black)).foregroundStyle(.secondary).lineLimit(1)
        }
    }
}
