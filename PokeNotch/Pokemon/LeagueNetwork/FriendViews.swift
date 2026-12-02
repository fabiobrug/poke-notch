//
//  FriendViews.swift
//  PokeNotch
//
//  The Friends page (League, Challengers): your code to send, a button to paste a
//  friend's, and everyone you can battle.
//

import SwiftUI

struct FriendsScreen: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    let onBack: () -> Void
    @State private var message = ""
    /// Asked to remove this friend: the next click does it.
    @State private var removing: String?

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            panel.frame(width: 184)
            if game.friends.isEmpty { howItWorks } else { list }
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: Codes

    private var panel: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Button("Back", action: onBack).buttonStyle(PokeMiniButtonStyle())
                Spacer(minLength: 0)
                Text("Friends").font(.poke(11)).foregroundStyle(PokeUI.text).pokeTextShadow()
            }
            Spacer(minLength: 0)
            Text(message.isEmpty ? hint : message)
                .font(.poke(9)).foregroundStyle(message.isEmpty ? PokeUI.dim : PokeUI.gold)
                .lineLimit(5).minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button { Task { message = await game.copyFriendCode() } } label: {
                Text("Copy my code").frame(maxWidth: .infinity)
            }
            .buttonStyle(.game(PokeGameColors.run, compact: true))
            .help("Copies a message with your gym and your team in it")
            Button { message = game.pasteFriendCode() } label: {
                Text("Paste a code").frame(maxWidth: .infinity)
            }
            .buttonStyle(.game(PokeGameColors.pokemon, compact: true))
            .help("Copy your friend's message first, then click here")
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .pokeWindow()
    }

    private var hint: String {
        game.friends.isEmpty
            ? "Send your code to a friend by any chat. When they send you theirs, copy it and paste it here."
            : "When a friend changes their team, paste the new code they send. Only the team changes: your score stays."
    }

    private var howItWorks: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Battle your friends' teams").font(.poke(12)).foregroundStyle(PokeUI.text).pokeTextShadow()
            step(1, "Copy your code and send it to a friend who has PokeNotch.")
            step(2, "Your friend pastes it, and your team walks into their gym ready to battle.")
            step(3, "Paste the code they send back, and you can battle their team here.")
            Spacer(minLength: 0)
            Text("Your team travels inside the code itself: no accounts and no servers. These battles are friendly and never cost you PDL.")
                .font(.poke(8.5)).foregroundStyle(PokeUI.dim)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .pokeWindow()
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("\(n)").font(.poke(11).monospacedDigit()).foregroundStyle(PokeUI.gold).pokeTextShadow()
            Text(text).font(.poke(9.5)).foregroundStyle(PokeUI.text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Who you can battle

    private var list: some View {
        VStack(spacing: 4) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 4) {
                    ForEach(game.friends) { friend in
                        FriendCard(region: region, friend: friend, removing: removing == friend.id) {
                            if removing == friend.id {
                                game.removeFriend(friend.id)
                                removing = nil
                            } else {
                                removing = friend.id
                            }
                        }
                    }
                }
            }
            evenLevels
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onHover { if !$0 { removing = nil } }
    }

    private var evenLevels: some View {
        let on = game.network.friends.evenLevels
        return Button { game.setEvenLevels(!on) } label: {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(on ? PokeUI.gold : .clear)
                    .overlay(RoundedRectangle(cornerRadius: 1).strokeBorder(on ? PokeUI.gold : PokeUI.dim, lineWidth: 1))
                    .frame(width: 8, height: 8)
                Text(on ? "Even match: everyone battles at level \(FriendRules.evenLevel)" : "Make it an even match at level \(FriendRules.evenLevel)")
                    .font(.poke(9)).foregroundStyle(on ? PokeUI.gold : PokeUI.dim)
                Spacer(minLength: 0)
            }
            .frame(height: 16)
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("The same level for both teams, like link battles in the games")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct FriendCard: View {
    @EnvironmentObject var game: GameStore
    let region: GymRegion
    let friend: LeagueFriend
    let removing: Bool
    let onRemove: () -> Void

    var body: some View {
        let pass = friend.pass
        let block = game.leagueBattleBlockReason(region)
        HStack(spacing: 6) {
            TrainerSprite(id: pass.look, size: 40).help(pass.gym)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    LeagueBadgeIcon(art: pass.badgeArt, tint: pass.badgeTint, size: 12)
                    Text(pass.name).font(.poke(10)).foregroundStyle(PokeUI.text).pokeTextShadow().lineLimit(1)
                    Text("\(GymRegion(rawValue: pass.region)?.name ?? "") \(pass.rank.title)").font(.poke(8)).foregroundStyle(PokeUI.dim)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                Text(scoreLine)
                    .font(.poke(8).monospacedDigit()).foregroundStyle(scoreColor).lineLimit(1).minimumScaleFactor(0.8)
                HStack(spacing: 0) {
                    Text("Lv\(pass.level)").font(.poke(8).monospacedDigit()).foregroundStyle(PokeUI.text)
                        .fixedSize().padding(.trailing, 4)
                    ForEach(Array(pass.team.enumerated()), id: \.offset) { _, mon in
                        PokemonIcon(pokemonID: mon.id, spritePath: nil, scale: 0.55)
                            .frame(width: 22, height: 15)
                    }
                }
            }
            Spacer(minLength: 2)
            VStack(spacing: 3) {
                Button("Battle") { Task { await game.startFriendBattle(friend.id) } }
                    .buttonStyle(.game(PokeGameColors.fight, compact: true))
                    .disabled(block != nil || game.isBusy)
                    .help(block ?? "Battle \(pass.name)'s team")
                Button(removing ? "Sure?" : "Remove", action: onRemove)
                    .buttonStyle(.plain)
                    .font(.poke(7.5)).foregroundStyle(removing ? PokeUI.red : PokeUI.dim)
                    .help("Take \(pass.name) off this list")
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 46)
        .pokeWindow(radius: 6)
    }

    private var scoreLine: String {
        let team = friend.pass.madeAt.map { "Team from \($0.formatted(.dateTime.day().month(.abbreviated)))" } ?? friend.pass.gym
        return friend.wins + friend.losses == 0 ? team : "\(team) · \(friend.score)"
    }

    private var scoreColor: Color {
        friend.wins == friend.losses ? PokeUI.dim : (friend.wins > friend.losses ? PokeUI.green : PokeUI.red)
    }
}
