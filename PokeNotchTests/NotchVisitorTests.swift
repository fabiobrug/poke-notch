//
//  NotchVisitorTests.swift
//  PokeNotchTests
//
//  The closed notch shows your partner most of the time and a party member now and then.
//

import Foundation
import Testing
@testable import PokeNotch

struct NotchVisitorTests {
    private let partner = UUID()
    private let party = [UUID(), UUID(), UUID()]

    @Test func aloneThePartnerAlwaysShows() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        for i in 0..<200 {
            #expect(NotchVisitor.pick(now: now.addingTimeInterval(Double(i) * 600), partner: partner, others: []) == partner)
        }
    }

    @Test func oneSlotOnePokemon() {
        let start = Date(timeIntervalSince1970: 1_800_000_000 - 1_800_000_000.truncatingRemainder(dividingBy: 600))
        let first = NotchVisitor.pick(now: start, partner: partner, others: party)
        #expect(NotchVisitor.pick(now: start.addingTimeInterval(599), partner: partner, others: party) == first)
    }

    @Test func thePartnerShowsMostButEveryoneVisits() {
        var counts: [UUID: Int] = [:]
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let slots = 6000
        for i in 0..<slots {
            counts[NotchVisitor.pick(now: start.addingTimeInterval(Double(i) * NotchVisitor.slotLength),
                                     partner: partner, others: party), default: 0] += 1
        }
        let share = Double(counts[partner] ?? 0) / Double(slots)
        #expect(share > 0.55 && share < 0.65)
        #expect(party.allSatisfy { (counts[$0] ?? 0) > slots / 10 })
    }
}
