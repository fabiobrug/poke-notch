//
//  PokemonHomeView.swift
//  PokeNotch
//
//  The default expanded-notch home: a Pokémon-style menu bar over the selected
//  screen. It opens on your partner — or on the League Network once you've beaten
//  a region's League (it then leads the menu too).
//

import SwiftUI

struct PokemonHomeView: View {
    @EnvironmentObject var game: GameStore

    enum Tab: Hashable { case companion, team, battle, league, box, bag, dex, trainer }
    /// The screen you picked; nil = the main one (the League once it's unlocked,
    /// else your partner).
    @State private var picked: Tab?
    /// Which Battle page opens first (Raid unless asked).
    private let battleMode: BattleTabView.Mode

    init(initialTab: Tab? = nil, battleMode: BattleTabView.Mode = .raid) {
        _picked = State(initialValue: initialTab)
        self.battleMode = battleMode
    }

    /// Once a region's League is beaten, the League Network is the main screen.
    private var leagueIsMain: Bool { !game.unlockedNetworkRegions.isEmpty }
    /// With a gym of your own, the League's home has your partner too: no Partner tab.
    private var partnerInLeague: Bool { leagueIsMain && game.leagueCareer != nil }
    private var tab: Tab { picked ?? (leagueIsMain ? .league : .companion) }

    var body: some View {
        if let session = game.battle {
            BattleArenaView(session: session)
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
        } else {
            home
        }
    }

    private var home: some View {
        VStack(spacing: 7) {
            PokeMenuBar(tab: Binding(get: { tab }, set: { picked = $0 }), leagueFirst: leagueIsMain,
                        showsPartner: !partnerInLeague, bagHasNews: !game.bag.unseen.isEmpty)
                .padding(.top, 2)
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
                            status: game.homeStatus(now: timeline.date),
                            candy: game.candy,
                            feedCost: partner.map(game.feedCost) ?? 1,
                            canFeed: partner.map(game.canFeed) ?? false,
                            onFeed: { if let mon = game.activePokemon() { game.feedCandy(mon) } },
                            championRegions: partner.map(game.championRegions(of:)) ?? [],
                            affection: partner.map(game.affection(of:)),
                            activity: game.companionActivity(now: timeline.date),
                            timeOfDay: TimeOfDay.at(timeline.date),
                            reaction: game.partnerReaction,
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
                    BattleTabView(initialMode: battleMode)
                case .league:
                    LeagueNetworkView()
                case .box:
                    BoxView()
                case .bag:
                    BagView()
                case .dex:
                    PokedexView()
                case .trainer:
                    TrainerTabView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            // Every tab stops above the notch's rounded bottom edge, so nothing
            // (lists, grids, panels) ever looks sliced off by it.
            .padding(.bottom, 14)
            .clipped()
        }
        // Pin the whole thing to the top so the tabs never shift between Companion/Box.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

extension GameStore {
    /// The companion card's footer: the most useful thing to know right now.
    /// What the text box says on the home screen, in the games' voice.
    func homeStatus(now: Date) -> CompanionStatus {
        let name = activePokemon()?.displayName ?? "Your Pokémon"
        // Both take turns with everything else, and with each other.
        let announcing = StatusRotation.isAnnouncing(at: now)
        if keyboardBlocked, announcing {
            return CompanionStatus(icon: "exclamationmark.triangle.fill",
                                   title: "Your typing isn't earning Exp. Points! Click here, then turn PokeNotch off and on in Input Monitoring.",
                                   onClick: onKeyboardBlocked)
        }
        if let version = updateReady, announcing != keyboardBlocked {
            return CompanionStatus(icon: "arrow.down.circle.fill",
                                   title: "PokeNotch \(version) is out! Click here to update. Your save is kept.", onClick: onUpdate)
        }
        if let raid = raid {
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
        if let mega = megaStatusLine(now: now) { return mega }
        if let hatch = eggStatusLine() { return hatch }
        if let league = leagueStatusLine() { return league }
        if let mood = moodLine(now: now) { return mood }
        if needsBreak() {
            return CompanionStatus(icon: "cup.and.saucer.fill",
                                   title: "\(name) looks tired after \(minutesWorkedInBlock()) minutes… Take a 5-minute break and come back Rested!")
        }
        // Today's events and your day take turns, so neither hides the other.
        let events = eventStatusLines(now: now)
        let turn = StatusRotation.turn(at: now, of: events.count + 1)
        return turn < events.count ? events[turn] : dayStatus(name: name)
    }

    /// Rested, or today's next task.
    private func dayStatus(name: String) -> CompanionStatus {
        if isRested() {
            return CompanionStatus(icon: "leaf.fill",
                                   title: "\(name) is well rested! It gains \(Int(BreakTracker.restedBonus * 100))% more Exp. Points for a while.")
        }
        // Today's tasks pay out automatically; surface the next unfinished one here.
        let quests = todayQuests()
        let snapshot = questSnapshot()
        let done = completedQuestCount()
        if let next = quests.first(where: { snapshot.value(for: $0.kind) < $0.target }) {
            let value = min(snapshot.value(for: next.kind), next.target)
            return CompanionStatus(icon: next.icon,
                                   title: "\(name) looks at you eagerly! Task \(done + 1)/\(quests.count): \(next.title) (\(value.formatted())/\(next.target.formatted())) for \(next.candyReward) Candy.")
        }
        return CompanionStatus(icon: "heart",
                               title: "All of today's tasks are done! \(name) looks really happy.")
    }
}

/// Whose turn it is in a text box that shows several lines one after another.
nonisolated enum StatusRotation {
    static let seconds = 15.0

    static func turn(at date: Date, of count: Int) -> Int {
        guard count > 1 else { return 0 }
        return Int((date.timeIntervalSince1970 / seconds).rounded(.down)) % count
    }

    /// Every other minute and a half. The turns above are 2 or 3 long, so each of them
    /// comes up both inside and outside it: whatever uses this never hides one of them.
    static func isAnnouncing(at date: Date) -> Bool {
        Int((date.timeIntervalSince1970 / (seconds * 6)).rounded(.down)) % 2 == 0
    }
}

/// The home menu: words in the game font spread evenly across the whole width
/// (lined up with the windows below), the ▶ cursor and a red bar under the
/// screen you're on. Sub-screens use the slotted `PokeSegmentBar` instead, so the
/// two levels never look alike.
private struct PokeMenuBar: View {
    @Binding var tab: PokemonHomeView.Tab
    /// The League leads the menu once it's your main screen.
    var leagueFirst = false
    /// Hidden once your partner lives in the League's home.
    var showsPartner = true
    /// Something in the Bag you haven't looked at: a red dot.
    var bagHasNews = false
    @Namespace private var indicator

    private var items: [PokeTabBar<PokemonHomeView.Tab>.Item] {
        let league = PokeTabBar<PokemonHomeView.Tab>.Item(id: .league, title: "League", short: "League")
        let rest: [PokeTabBar<PokemonHomeView.Tab>.Item] = [
            .init(id: .companion, title: "Partner", short: "Partner"),
            .init(id: .team, title: "Party", short: "Party"),
            .init(id: .battle, title: "Battle", short: "Battle"),
            .init(id: .box, title: "PC Box", short: "Box"),
            .init(id: .bag, title: "Bag", short: "Bag"),
            .init(id: .dex, title: "Pokédex", short: "Dex"),
            .init(id: .trainer, title: "Trainer", short: "Card"),
        ]
        let others = showsPartner ? rest : rest.filter { $0.id != .companion }
        return leagueFirst ? [league] + others : Array(others.prefix(3)) + [league] + Array(others.dropFirst(3))
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(short: false)
            row(short: true)
        }
    }

    private func row(short: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.id) { item in
                MainMenuTab(title: short ? (item.short ?? item.title) : item.title,
                            selected: tab == item.id, dot: item.id == .bag && bagHasNews, indicator: indicator) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { tab = item.id }
                }
                .help(item.title)
                .accessibilityLabel(item.title)
            }
        }
        .background(alignment: .bottom) { Rectangle().fill(PokeUI.keyline.opacity(0.7)).frame(height: 1) }
    }
}

/// One word of the home menu: an equal share of the row, ▶ + red bar when selected.
private struct MainMenuTab: View {
    let title: String
    let selected: Bool
    var dot = false
    let indicator: Namespace.ID
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                PokeArrow(size: 7)
                    .opacity(selected ? 1 : (hovering ? 0.55 : 0))
                Text(title).font(.poke(12)).fixedSize()
                    .foregroundStyle(selected ? PokeUI.text : (hovering ? PokeUI.text.opacity(0.85) : PokeUI.dim))
                    .pokeTextShadow()
                    .overlay(alignment: .topTrailing) {
                        if dot { Circle().fill(PokeUI.red).frame(width: 5, height: 5).offset(x: 6, y: 1) }
                    }
            }
            // The cursor hangs in the margin so the word itself sits centered.
            .padding(.trailing, 9)
            .padding(.horizontal, 1.5)
            .frame(height: 23)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .bottom) {
                if selected {
                    Capsule().fill(PokeUI.red)
                        .overlay(Capsule().strokeBorder(PokeUI.ink.opacity(0.5), lineWidth: 0.75))
                        .frame(height: 3)
                        .padding(.horizontal, 6)
                        .matchedGeometryEffect(id: "indicator", in: indicator)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A row of game-menu tabs. Falls back to short labels when space is tight
/// (labels never truncate).
struct PokeTabBar<ID: Hashable>: View {
    struct Item {
        let id: ID
        let title: String
        var short: String? = nil
    }

    let items: [Item]
    @Binding var selection: ID
    var size: CGFloat = 12

    var body: some View {
        ViewThatFits(in: .horizontal) {
            bar(short: false)
            bar(short: true)
        }
    }

    private func bar(short: Bool) -> some View {
        HStack(spacing: 4) {
            ForEach(items, id: \.id) { item in
                PokeTab(title: short ? (item.short ?? item.title) : item.title,
                        selected: selection == item.id, size: size) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { selection = item.id }
                }
                .help(item.title)
                .accessibilityLabel(item.title)
            }
        }
        .fixedSize()
    }
}

private struct PokeTab: View {
    let title: String
    let selected: Bool
    var size: CGFloat = 12
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                PokeArrow(size: 7)
                    .opacity(selected ? 1 : (hovering ? 0.55 : 0))
                Text(title).font(.poke(size))
                    .foregroundStyle(selected ? PokeUI.text : (hovering ? PokeUI.text.opacity(0.85) : PokeUI.dim))
                    .pokeTextShadow()
            }
            .padding(.leading, 7).padding(.trailing, 11)
            .frame(height: 22)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 5).fill(PokeUI.panelAlt)
                    RoundedRectangle(cornerRadius: 5).strokeBorder(PokeUI.frame, lineWidth: 1.5)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
