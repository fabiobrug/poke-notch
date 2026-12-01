//
//  NotchVisitor.swift
//  PokeNotch
//
//  Who stands in the closed notch: mostly your partner, but now and then another
//  member of your party drops by for a while. Decided from the clock alone (a
//  10-minute slot and a stable hash) — nothing is saved, nothing runs in the
//  background, and every view asking in the same slot gets the same Pokémon.
//

import Foundation

nonisolated enum NotchVisitor {
    /// How long one Pokémon stays before the next pick.
    static let slotLength: TimeInterval = 10 * 60
    /// Share of slots that belong to your partner; the rest go to the party.
    static let partnerShare = 0.6

    /// The Pokémon for the slot `now` falls in: `partner`, or one of `others`.
    static func pick(now: Date, partner: UUID, others: [UUID]) -> UUID {
        guard !others.isEmpty else { return partner }
        let slot = Int64((now.timeIntervalSince1970 / slotLength).rounded(.down))
        guard unit(slot, salt: 1) >= partnerShare else { return partner }
        let index = min(others.count - 1, Int(unit(slot, salt: 2) * Double(others.count)))
        return others[index]
    }

    /// A stable number in [0, 1) for a slot (SplitMix64, not Swift's per-launch
    /// hashValue): consecutive slots and salts come out unrelated.
    static func unit(_ slot: Int64, salt: UInt8) -> Double {
        var z = UInt64(bitPattern: slot) &+ UInt64(salt) &* 0x9E3779B97F4A7C15
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        z ^= z >> 31
        return Double(z >> 11) / Double(UInt64(1) << 53)
    }
}

extension GameStore {
    /// Who the closed notch shows right now: your partner most of the time, another
    /// party member (at home, not away) now and then.
    func notchVisitor(now: Date = Date()) -> OwnedPokemon? {
        guard let partner = activePokemon() else { return nil }
        // Cheap check first: most slots are the partner's, so skip fetching the party.
        let slot = Int64((now.timeIntervalSince1970 / NotchVisitor.slotLength).rounded(.down))
        guard NotchVisitor.unit(slot, salt: 1) >= NotchVisitor.partnerShare else { return partner }
        let others = homeTeam().filter { $0.uuid != partner.uuid }
        let id = NotchVisitor.pick(now: now, partner: partner.uuid, others: others.map(\.uuid))
        return others.first { $0.uuid == id } ?? partner
    }
}
