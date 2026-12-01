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
                PokeTextBox(text: nextRewardLine, light: true) {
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

    /// The Tower's floor: your three from behind, the next challenger standing
    /// ready (Palmer himself for the Tycoon) and their plate; your streak in the corner.
    private func stage(opponent: TowerOpponent, lineup: [OwnedPokemon]) -> some View {
        DSVersusScene(art: BattleScenery.towerArt,
                      lineup: lineup.map { DSLineupMember(id: $0.uuid.uuidString, spritePath: $0.spriteLocalPath) },
                      trainerSprite: TowerRules.sprite(for: opponent),
                      onLineup: { setEditing(true) }) {
            DSOpponentPlate(title: opponent.trainerClass, name: opponent.name, level: "Lv\(TowerRules.flatLevel)", type: nil,
                            roster: opponent.roster.map { id in
                                (id: id, spritePath: opponentSprites[id] ?? game.cachedSpeciesSprite(id), seen: game.isSeen(id))
                            }) {
                if opponent.isTycoon {
                    Text("MEGA").font(.poke(8)).foregroundStyle(.white)
                        .padding(.horizontal, 4).frame(height: 13)
                        .background(RoundedRectangle(cornerRadius: 3).fill(Color(hex: 0xB0389A)))
                        .help("The Tycoon brings a Mega Evolution")
                }
            }
        } corner: {
            HStack(spacing: 6) {
                Text("BATTLE TOWER").font(.poke(9))
                Text("STREAK \(game.tower.streak)").font(.poke(9).monospacedDigit())
                    .foregroundStyle(game.tower.streak > 0 ? Color(hex: 0xC07010) : DSBattleColors.text)
                Text("BEST \(game.tower.best)").font(.poke(9).monospacedDigit()).foregroundStyle(DSBattleColors.text.opacity(0.7))
                Text("· 3 VS 3").font(.poke(8.5)).foregroundStyle(DSBattleColors.text.opacity(0.7))
            }
            .dsText()
            .padding(.horizontal, 8).frame(height: 20)
            .dsPlate()
        }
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
}
