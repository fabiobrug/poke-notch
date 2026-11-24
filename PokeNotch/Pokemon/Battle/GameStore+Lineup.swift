//
//  GameStore+Lineup.swift
//  PokeNotch
//
//  Pre-battle order. Each challenge (a gym, a region's League, the Tower) starts
//  from a sensible default — the best matchup for a gym, your party order for the
//  League and Tower — and the player can swap who leads and who sits on the bench.
//  Their order is remembered per challenge in extras.json (`battleLineups`).
//

import Combine
import Foundation

/// Which battle a lineup is for (also its save key).
nonisolated enum BattleLineupContext: Hashable, Sendable {
    case gym(String)
    case league(String)
    case tower

    var key: String {
        switch self {
        case let .gym(id): "gym:\(id)"
        case let .league(region): "league:\(region)"
        case .tower: "tower"
        }
    }
}

/// Pure ordering rules (unit tested).
nonisolated enum BattleLineup {
    /// The saved order applied to today's party: saved members still in the party
    /// come first, in the saved order; anyone new follows in the default order.
    static func order<ID: Hashable>(default defaults: [ID], saved: [ID]?) -> [ID] {
        guard let saved, !saved.isEmpty else { return defaults }
        let present = Set(defaults)
        var placed = Set<ID>()
        let head = saved.filter { present.contains($0) && placed.insert($0).inserted }
        return head + defaults.filter { !placed.contains($0) }
    }

    /// Swaps two members' places (the games' party "Switch").
    static func swapping<ID: Equatable>(_ order: [ID], _ a: ID, _ b: ID) -> [ID] {
        guard let i = order.firstIndex(of: a), let j = order.firstIndex(of: b), i != j else { return order }
        var result = order
        result.swapAt(i, j)
        return result
    }
}

extension GameStore {
    /// How many fight: three for gyms and the Tower, the whole party in the League.
    func lineupSize(_ context: BattleLineupContext) -> Int {
        switch context {
        case .gym: GymCatalog.lineupSize
        case .league: TeamBonusCalculator.maxTeamSize
        case .tower: TowerRules.teamSize
        }
    }

    /// The whole party at home in send-out order (battlers first, then the bench).
    func battleParty(_ context: BattleLineupContext) -> [OwnedPokemon] {
        let home = defaultBattleOrder(context)
        let byID = Dictionary(home.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
        return BattleLineup.order(default: home.map(\.uuid), saved: extras.state.battleLineups[context.key])
            .compactMap { byID[$0] }
    }

    /// Who actually battles, in order (#1 leads).
    func battleLineup(_ context: BattleLineupContext) -> [OwnedPokemon] {
        Array(battleParty(context).prefix(lineupSize(context)))
    }

    func hasCustomLineup(_ context: BattleLineupContext) -> Bool {
        extras.state.battleLineups[context.key]?.isEmpty == false
    }

    func swapInLineup(_ context: BattleLineupContext, _ a: UUID, _ b: UUID) {
        let order = BattleLineup.swapping(battleParty(context).map(\.uuid), a, b)
        extras.update { $0.battleLineups[context.key] = order }
        objectWillChange.send()
    }

    /// Back to the default order.
    func resetLineup(_ context: BattleLineupContext) {
        extras.update { $0.battleLineups[context.key] = nil }
        objectWillChange.send()
    }

    /// Gyms: everyone ranked by matchup against the gym's type. League/Tower: party order.
    private func defaultBattleOrder(_ context: BattleLineupContext) -> [OwnedPokemon] {
        let home = homeTeam()
        guard case let .gym(id) = context, let gym = GymCatalog.gym(id: id) else { return home }
        return GymCatalog.lineup(from: home, vsType: gym.type, types: \.types, level: \.level, size: home.count)
    }
}
