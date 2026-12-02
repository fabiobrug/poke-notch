//
//  WorldRankingTests.swift
//  PokeNotchTests
//
//  You against every League member of every region.
//

import Foundation
import Testing
@testable import PokeNotch

private let now = Date(timeIntervalSince1970: 1_800_000_000)

struct WorldRankingTests {
    private func career(rank: LeagueRank, pdl: Int, fame: Int = 0) -> (LeagueNetworkState, [WorldRanking.Row]) {
        var network = LeagueNetworkState()
        var r = RegionLeagueState()
        r.gym = PlayerGym(name: "G", type: "steel", badgeName: "B", badgeArt: 1, look: 0, foundedAt: now,
                          replacedLeaderID: LeagueHierarchy.replacedLeader(region: .johto, type: "steel")?.id ?? "")
        r.rank = rank
        r.pdl = pdl
        if rank > .gymLeader { r.displacedNPC = LeagueHierarchy.npcs(.johto).first { $0.rank == rank }?.id }
        network.regions["johto"] = r
        network.career.fame = fame
        return (network, WorldRanking.rows(network, career: .johto, playerName: "Kizz", playerSprite: "red"))
    }

    private func me(_ rows: [WorldRanking.Row]) -> WorldRanking.Row? { rows.first { $0.isPlayer } }

    @Test func ranksYouAgainstEveryRegion() throws {
        let (_, rows) = career(rank: .gymLeader, pdl: 620)
        #expect(rows.filter(\.isPlayer).count == 1 && rows.count > 90)
        #expect(rows.map(\.position) == Array(1...rows.count))
        #expect(rows.prefix(8).allSatisfy { $0.rank == .champion })
        #expect(Set(rows.map(\.id)).count == rows.count)
        #expect(Set(rows.map(\.region)) == Set(GymRegion.allCases))
        // The leader whose gym you took isn't there anymore.
        #expect(!rows.contains { $0.name == "Jasmine" })
    }

    @Test func fameHelpsInsideYourTierOnly() throws {
        let plain = try #require(me(career(rank: .gymLeader, pdl: 620).1))
        let famous = try #require(me(career(rank: .gymLeader, pdl: 620, fame: 5_000).1))
        #expect(famous.position < plain.position && famous.position > 8)
        let elite = try #require(me(career(rank: .eliteFour, pdl: 0).1))
        #expect(elite.position < famous.position)
        #expect(career(rank: .champion, pdl: 1_000, fame: 1_000).1.first?.isPlayer == true)
    }

    @Test func showsTheTopAndYourNeighbours() throws {
        let (_, rows) = career(rank: .gymLeader, pdl: 620)
        let shown = WorldRanking.shown(rows)
        #expect(shown.count <= 16 && shown.contains(where: \.isPlayer) && shown.first?.position == 1)
        let clock = ContinuousClock()
        let time = clock.measure { _ = career(rank: .gymLeader, pdl: 620) }
        print("WEIGHT world ranking \(time)")
        #expect(time < .milliseconds(200))
    }
}
