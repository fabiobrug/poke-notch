//
//  GymPhotoTests.swift
//  PokeNotchTests
//
//  The gym picture: who stands where, and that everyone fits.
//

import Foundation
import Testing
@testable import PokeNotch

struct GymPhotoTests {
    @Test func youAndYourPartnerStandInTheMiddle() {
        #expect(GymPhotoLayout.order(1) == [0])
        #expect(GymPhotoLayout.order(2) == [0, 1])
        #expect(GymPhotoLayout.order(7) == [6, 4, 2, 0, 1, 3, 5])
        for n in 0...7 { #expect(Set(GymPhotoLayout.order(n)) == Set(0..<n)) }
    }

    @Test func everyoneFitsToScale() {
        // You and six huge, wide Pokémon (Wailord, Eternatus…), then tiny ones.
        for meters in [[1.8, 14.5, 20, 9.2, 8.8, 7, 6.2], [1.8, 0.1, 0.3, 0.2, 0.4, 0.3, 0.1], [1.8, 1.6, 2.1, 1.4, 1.9, 2, 1.2]] {
            for aspect in [CGFloat(0.6), 1, 1.8] {
                let aspects = [CGFloat(0.5)] + Array(repeating: aspect, count: 6)
                let heights = GymPhotoLayout.heights(meters: meters, aspects: aspects)
                #expect(heights.count == 7 && heights.allSatisfy { $0 >= 14 && $0 <= 104 })
                let widths = GymPhotoLayout.order(7).map { max(22, heights[$0] * aspects[$0]) }
                let xs = GymPhotoLayout.positions(widths: widths)
                #expect(xs == xs.sorted())
                #expect((xs.first ?? 0) > 0 && (xs.last ?? 0) < GymPhotoLayout.size.width)
            }
        }
        // The bigger one is always drawn bigger.
        let heights = GymPhotoLayout.heights(meters: [1.8, 0.4, 5], aspects: [0.5, 1, 1])
        #expect(heights[1] < heights[0] && heights[0] < heights[2])
    }

    @Test func captionsAreFullSentences() {
        let gym = PlayerGym(name: "G", type: "steel", badgeName: "B", badgeArt: 1, look: 0, foundedAt: Date(), replacedLeaderID: "")
        func caption(_ rank: LeagueRank, _ wins: Int, _ losses: Int) -> String {
            GymPhotoData(gym: gym, rank: rank, region: .johto, build: GymBuild(), reputation: 0, trainerName: "Ana",
                         trainerSprite: "red", wins: wins, losses: losses, team: []).caption
        }
        #expect(caption(.gymLeader, 0, 0) == "Ana leads this gym in Johto. Do you think you can win here?")
        #expect(caption(.eliteFour, 1, 1) == "Ana is one of Johto's Elite Four with 1 win and 1 loss. Do you think you can win here?")
        #expect(caption(.champion, 40, 6).contains("Champion of Johto with 40 wins and 6 losses"))
    }
}
