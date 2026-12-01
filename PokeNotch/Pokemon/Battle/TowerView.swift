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
    @State private var editingOrder = false

    var body: some View {
        if game.towerUnlocked {
            tower
        } else {
            locked
        }
    }

    private var locked: some View {
        VStack(spacing: 8) {
            Text("BATTLE TOWER").font(.poke(14)).foregroundStyle(PokeUI.text).pokeTextShadow()
            Text("Only Champions may enter. Conquer any region's Pokémon League to unlock flat-rules battles, win streaks, Mega Stones and a guaranteed shiny at 49 wins.")
                .font(.poke(10)).foregroundStyle(PokeUI.dim).multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .pokeWindow()
        .padding(.horizontal, 14)
    }

    /// Same shape as every Battle screen: the stage window (your three vs. the next
    /// challenger), then the text box (next reward, energy) with Order and Battle.
    private var tower: some View {
        let opponent = game.towerNextOpponent()
        let lineup = game.towerLineup()
        let block = game.towerBlockReason()
        return VStack(spacing: 6) {
            if editingOrder {
                BattleLineupEditor(context: .tower, autoLabel: "your party order") { setEditing(false) }
                    .frame(maxHeight: .infinity)
                    .transition(.opacity)
            } else {
                stage(opponent: opponent, lineup: lineup)
            }

            PokeCommandRow {
                PokeTextBox(text: nextRewardLine) {
                    EnergyBolts(energy: game.battleEnergy)
                    Text("\(TowerRules.energyCost) per battle" + (game.energyRefillLine.map { " · \($0)" } ?? ""))
                }
            } commands: {
                OrderButton(editing: editingOrder, custom: game.hasCustomLineup(.tower)) { setEditing(!editingOrder) }
                    .disabled(lineup.isEmpty)
                Button(opponent.isTycoon ? "Face the Tycoon" : "Battle") {
                    editingOrder = false
                    Task { await game.startTowerBattle() }
                }
                .buttonStyle(.game(PokeGameColors.fight, compact: true))
                .disabled(block != nil || game.isBusy)
                .help(block ?? "Costs \(TowerRules.energyCost) energy (you have \(game.battleEnergy))")
            }
        }
        .padding(.horizontal, 14)
        .frame(maxHeight: .infinity, alignment: .top)
        .task(id: opponent.roster) {
            for id in opponent.roster where game.isSeen(id) && game.cachedSpeciesSprite(id) == nil {
                if let path = await game.loadSpeciesSprite(id) { opponentSprites[id] = path }
            }
        }
    }

    private func stage(opponent: TowerOpponent, lineup: [OwnedPokemon]) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                SectionLabel(text: "Battle Tower")
                GameChip(text: "Streak \(game.tower.streak)", color: PokeUI.gold, filled: game.tower.streak > 0)
                GameChip(text: "Best \(game.tower.best)")
                Spacer()
                Text("Lv. \(TowerRules.flatLevel) flat · 3 vs 3")
                    .font(.poke(9)).foregroundStyle(PokeUI.text).pokeTextShadow()
            }
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 12) {
                Button { setEditing(true) } label: {
                    side(title: "YOU", sprites: lineup.map { ($0.uuid.uuidString, $0.spriteLocalPath, $0.typeColor) }, flipped: true)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(lineup.isEmpty)
                .help("Change who leads and the battle order")
                Text("VS").font(.poke(22)).foregroundStyle(PokeUI.gold).pokeTextShadow()
                    .padding(.bottom, 18)
                side(title: "\(opponent.trainerClass.uppercased()) \(opponent.name.uppercased())"
                        + (opponent.isTycoon ? " · MEGA" : ""),
                     sprites: opponent.roster.map { ("\($0)", game.isSeen($0) ? (opponentSprites[$0] ?? game.cachedSpeciesSprite($0)) : nil,
                                                     Color.white.opacity(0.3)) },
                     flipped: false, silhouette: true)
                    .help(opponent.isTycoon ? "The Tycoon brings a Mega Evolution" : "")
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ArenaBackground(left: lineup.first?.typeColor ?? PokeUI.blue, right: Color(hex: 0x64748B))
            .allowsHitTesting(false))
        .pokeStage()
    }

    private func setEditing(_ editing: Bool) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { editingOrder = editing }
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
                            SpriteImage(path: path, size: 44, silhouette: silhouette, grounded: true)
                                .scaleEffect(x: flipped ? -1 : 1, y: 1)
                        } else {
                            Text("?").font(.poke(18)).foregroundStyle(.white.opacity(0.25))
                                .frame(width: 44, height: 44)
                        }
                    }
                }
            }
            Text(title).font(.poke(8)).foregroundStyle(PokeUI.text).pokeTextShadow().lineLimit(1)
        }
    }
}
