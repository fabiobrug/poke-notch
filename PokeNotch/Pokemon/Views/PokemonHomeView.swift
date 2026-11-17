//
//  PokemonHomeView.swift
//  PokeNotch
//
//  The default expanded-notch home: a Pokémon-style menu bar (Partner, Party,
//  Battle, PC Box) over the selected screen.
//

import SwiftUI

struct PokemonHomeView: View {
    @EnvironmentObject var game: GameStore

    enum Tab: Hashable { case companion, team, battle, box, dex }
    @State private var tab: Tab

    init(initialTab: Tab = .companion) {
        _tab = State(initialValue: initialTab)
    }

    var body: some View {
        if let session = game.battle {
            BattleArenaView(session: session)
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
        } else {
            home
        }
    }

    private var home: some View {
        VStack(spacing: 8) {
            PokeMenuBar(tab: $tab)
                .padding(.top, 8)
                .padding(.horizontal, 14)

            Group {
                switch tab {
                case .companion:
                    // Ticks once a second so moods (napping, running…) update live.
                    TimelineView(.periodic(from: .now, by: 1)) { timeline in
                        let partner = game.activePokemon()
                        PokemonExpandedView(
                            pokemon: partner,
                            commitsToday: game.todayActivitySnapshot()?.commitCount ?? 0,
                            charactersToday: game.liveTodayCharacters,
                            bounceTick: game.keyTick,
                            status: companionStatus(now: timeline.date),
                            candy: game.candy,
                            feedCost: partner.map(game.feedCost) ?? 1,
                            canFeed: partner.map(game.canFeed) ?? false,
                            onFeed: { if let mon = game.activePokemon() { game.feedCandy(mon) } },
                            championRegions: partner.map(game.championRegions(of:)) ?? [],
                            affection: partner.map(game.affection(of:)),
                            activity: game.companionActivity(now: timeline.date),
                            timeOfDay: TimeOfDay.at(timeline.date),
                            petTick: game.petTick,
                            hopTick: game.hopTick,
                            onPet: { game.pet() },
                            accessory: AnyView(PartnerExtrasView()),
                            megaForm: game.activeMegaForm(now: timeline.date),
                            megaFlashTick: game.megaFlashTick
                        )
                    }
                case .team:
                    TeamView()
                case .battle:
                    BattleTabView()
                case .box:
                    BoxView()
                case .dex:
                    PokedexView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        // Pin the whole thing to the top so the tabs never shift between Companion/Box.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// The companion card's footer: the most useful thing to know right now.
    /// What the text box says on the home screen, in the games' voice.
    private func companionStatus(now: Date) -> CompanionStatus {
        let name = game.activePokemon()?.displayName ?? "Your Pokémon"
        if let raid = game.raid {
            switch raid.status {
            case .won:
                return CompanionStatus(icon: "flag.checkered",
                                       title: "The wild \(raid.bossName) is exhausted! Go to Battle and catch it!")
            case .active:
                let hp = Int((raid.hpFraction * 100).rounded())
                return CompanionStatus(icon: "flame.circle.fill",
                                       title: raid.isShielded
                                           ? "\(raid.bossName) (\(hp)% HP) raised a shield! Push \(raid.shieldCommitsLeft) commit\(raid.shieldCommitsLeft == 1 ? "" : "s") to break it."
                                           : "\(name) is itching to fight! The raid boss \(raid.bossName) has \(hp)% HP left.")
            case .lost: break
            }
        }
        if let mega = game.megaStatusLine(now: now) { return mega }
        if let hatch = game.eggStatusLine() { return hatch }
        if let mood = game.moodLine(now: now) { return mood }
        if let event = game.eventStatusLine(now: now) { return event }
        if game.needsBreak() {
            return CompanionStatus(icon: "cup.and.saucer.fill",
                                   title: "\(name) looks tired after \(game.minutesWorkedInBlock()) minutes… Take a 5-minute break and come back Rested!")
        }
        if game.isRested() {
            return CompanionStatus(icon: "leaf.fill",
                                   title: "\(name) is well rested! It gains \(Int(BreakTracker.restedBonus * 100))% more Exp. Points for a while.")
        }
        // Today's tasks pay out automatically; surface the next unfinished one here.
        let quests = game.todayQuests()
        let snapshot = game.questSnapshot()
        let done = game.completedQuestCount()
        if let next = quests.first(where: { snapshot.value(for: $0.kind) < $0.target }) {
            let value = min(snapshot.value(for: next.kind), next.target)
            return CompanionStatus(icon: next.icon,
                                   title: "\(name) looks at you eagerly! Task \(done + 1)/\(quests.count): \(next.title) (\(value.formatted())/\(next.target.formatted())) for \(next.candyReward) Candy.")
        }
        return CompanionStatus(icon: "heart",
                               title: "All of today's tasks are done! \(name) looks really happy.")
    }
}

/// The home menu in Sword/Shield style: dark pills; the selected one is the white
/// pill with a red slanted tab and the › cursor.
private struct PokeMenuBar: View {
    @Binding var tab: PokemonHomeView.Tab

    /// (tab, full label, short label, icon)
    private let items: [(PokemonHomeView.Tab, String, String, String)] = [
        (.companion, "Partner", "Partner", "heart.fill"),
        (.team, "Party", "Party", "person.3.fill"),
        (.battle, "Battle", "Battle", "bolt.fill"),
        (.box, "PC Box", "Box", "shippingbox.fill"),
        (.dex, "Pokédex", "Dex", "book.closed.fill"),
    ]

    private enum Density { case full, short, iconsWhenIdle }

    var body: some View {
        // Five tabs don't always fit the notch: fall back to shorter labels, then to
        // icons for the tabs you're not on. Labels never get truncated.
        ViewThatFits(in: .horizontal) {
            bar(.full, spacing: 12)
            bar(.short, spacing: 10)
            bar(.iconsWhenIdle, spacing: 10)
        }
    }

    private func bar(_ density: Density, spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            ForEach(items, id: \.0) { item in
                let selected = tab == item.0
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { tab = item.0 }
                } label: {
                    switch density {
                    case .full: Label(item.1, systemImage: item.3)
                    case .short: Label(item.2, systemImage: item.3)
                    case .iconsWhenIdle:
                        if selected { Label(item.2, systemImage: item.3) } else { Image(systemName: item.3) }
                    }
                }
                .buttonStyle(GameButtonStyle(tint: selected ? PokeGameColors.fight : Color.white.opacity(0.25),
                                             prominent: selected, compact: true))
                .fixedSize()
                .help(item.1)
                .accessibilityLabel(item.1)
                .overlay(alignment: .leading) {
                    if selected { PokeCursor(size: 9).offset(x: -10).allowsHitTesting(false) }
                }
            }
        }
        .padding(.leading, 10)
    }
}
