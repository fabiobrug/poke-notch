//
//  WorldRanking.swift
//  PokeNotch
//
//  Where you stand against every League member of every region.
//

import Foundation

nonisolated enum WorldRanking {
    struct Row: Sendable, Equatable, Identifiable {
        let id: String
        let name: String
        let sprite: String
        let region: GymRegion
        let rank: LeagueRank
        let score: Int
        let isPlayer: Bool
        /// "Johto Gym Leader", or a rival's own record.
        let title: String
        var isRival = false
        var position = 0
    }

    /// Champions over Elite Four over Gym Leaders; inside a tier, rating. Fame helps
    /// you climb inside your tier, never past it.
    static func score(rank: LeagueRank, rating: Int, bonus: Int) -> Int {
        rank.order * 2_000 + min(1_999, max(0, rating + bonus))
    }

    /// Every League member of every region, and you. A one-off computation for the
    /// Record screen (about a hundred rows), never kept up to date in the background.
    static func rows(_ network: LeagueNetworkState, career: GymRegion?, playerName: String, playerSprite: String) -> [Row] {
        var rows: [Row] = []
        for region in GymRegion.allCases {
            let state = network.region(region)
            for npc in LeagueHierarchy.seats(region: region, state: state) {
                rows.append(Row(id: npc.id, name: npc.name, sprite: npc.sprite, region: region, rank: npc.rank,
                                score: score(rank: npc.rank, rating: LeagueHierarchy.rating(npc, in: state), bonus: region.levelOffset),
                                isPlayer: false, title: "\(region.name) \(npc.rank.title)"))
            }
            if region == career, state.isFounded {
                rows.append(Row(id: "you", name: playerName, sprite: playerSprite, region: region, rank: state.rank,
                                score: score(rank: state.rank, rating: state.pdl, bonus: min(500, network.career.fame / 2)),
                                isPlayer: true, title: "\(region.name) \(state.rank.title)"))
            }
        }
        // Your rivals have no seat: their own record places them among Gym Leaders.
        for rival in network.rivals where rival.meetings > 0 {
            rows.append(Row(id: rival.id, name: rival.name, sprite: rival.look, region: career ?? .kanto, rank: .gymLeader,
                            score: score(rank: .gymLeader, rating: RivalRules.rating(rival), bonus: 0), isPlayer: false,
                            title: "Rival \(rival.careerWins)–\(rival.careerLosses)", isRival: true))
        }
        rows.sort { $0.score != $1.score ? $0.score > $1.score : (!$0.isPlayer && $1.isPlayer) || ($0.isPlayer == $1.isPlayer && $0.id < $1.id) }
        for i in rows.indices { rows[i].position = i + 1 }
        return rows
    }

    /// What the screen shows: the top three, then the seats around you.
    static func shown(_ rows: [Row], above: Int = 2, below: Int = 6) -> [Row] {
        guard let me = rows.first(where: { $0.isPlayer })?.position else { return Array(rows.prefix(12)) }
        return rows.filter { $0.position <= 3 || ($0.position >= me - above && $0.position <= me + below) }
    }
}
