//
//  EmotionBubbleTests.swift
//  PokeNotchTests
//
//  The HGSS-style emotion bubbles: the pixel art stays inside the balloon, pets
//  answer by friendship, the pop-in curve, and the store's reactions.
//

import Foundation
import Testing
@testable import PokeNotch

struct EmoteArtTests {
    @Test func everyMapIsSixteenBySixteenWithKnownColors() {
        #expect(EmoteArt.balloon.count == EmoteArt.side)
        for kind in EmoteKind.allCases {
            for frame in 0..<EmoteArt.frameCount(kind) {
                let glyph = EmoteArt.glyph(kind, frame: frame)
                #expect(glyph.count == EmoteArt.side, "\(kind) frame \(frame)")
                for line in glyph + EmoteArt.balloon {
                    #expect(line.count == EmoteArt.side, "\(kind): \(line)")
                    for c in line where c != "." {
                        #expect(EmoteArt.color(c) != nil, "\(kind): unknown color \(c)")
                    }
                }
            }
        }
    }

    @Test func glyphsStayInsideTheBalloon() {
        for kind in EmoteKind.allCases {
            for frame in 0..<EmoteArt.frameCount(kind) {
                let glyph = EmoteArt.glyph(kind, frame: frame)
                for y in 0..<EmoteArt.side {
                    let g = Array(glyph[y]), b = Array(EmoteArt.balloon[y])
                    for x in 0..<EmoteArt.side where g[x] != "." {
                        #expect(b[x] == "w" || b[x] == "s", "\(kind) f\(frame) paints outside at (\(x),\(y))")
                    }
                }
            }
        }
    }

    @Test func everyGlyphDrawsSomething() {
        for kind in EmoteKind.allCases {
            let inked = EmoteArt.glyph(kind).joined().filter { $0 != "." }.count
            #expect(inked >= 4, "\(kind)")
        }
    }

    @Test func framesFollowThePhase() {
        #expect(EmoteArt.frame(.ellipsis, phase: 0) == 0)
        #expect(EmoteArt.frame(.ellipsis, phase: 0.5) == 1)
        #expect(EmoteArt.frame(.ellipsis, phase: 0.99) == 2)
        #expect(EmoteArt.frame(.ellipsis, phase: 1.2) == 0)
        #expect(EmoteArt.frame(.exclaim, phase: 0.7) == 0)
        #expect(EmoteArt.cgImage(.happy, frame: 0)?.width == 16)
    }

    @Test func rgbaIsOpaqueOnlyWhereDrawn() {
        let bytes = EmoteArt.rgba(.happy, frame: 0)
        #expect(bytes.count == 16 * 16 * 4)
        #expect(bytes[3] == 0)                     // top-left corner is clear
        #expect(bytes[(1 * 16 + 5) * 4 + 3] == 255) // inside the balloon
    }
}

struct ReactionRulesTests {
    @Test func closeFriendsAnswerWithHeartsAndStrangersNever() {
        for roll in stride(from: 0.0, to: 1.0, by: 0.05) {
            let best = ReactionRules.petEmote(affection: 255, roll: roll)
            #expect(best == .heart || best == .joy)
            let shy = ReactionRules.petEmote(affection: 10, roll: roll)
            #expect(shy != .heart && shy != .joy)
        }
        #expect(ReactionRules.petEmote(affection: 120, roll: 0.1) == .happy)
    }

    @Test func popsInSettlesAndFades() {
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        let r = PartnerReaction(kind: .happy, at: start, duration: 2)
        #expect(r.appearance(at: start.addingTimeInterval(-0.1)) == nil)
        let first = r.appearance(at: start)!
        #expect(first.scale < 0.5)
        let peak = r.appearance(at: start.addingTimeInterval(EmotePop.growTime))!
        #expect(peak.scale > 1.05)
        let held = r.appearance(at: start.addingTimeInterval(1))!
        #expect(held.scale == 1 && held.opacity == 1)
        let fading = r.appearance(at: start.addingTimeInterval(1.9))!
        #expect(fading.opacity < 1)
        #expect(r.appearance(at: start.addingTimeInterval(2)) == nil)
    }

    @Test func spottedOnlyRightAfterItAppears() {
        let t = Date(timeIntervalSinceReferenceDate: 5000)
        #expect(ReactionRules.spotted(since: t, now: t.addingTimeInterval(1)))
        #expect(!ReactionRules.spotted(since: t, now: t.addingTimeInterval(ReactionRules.spottedDuration + 1)))
        #expect(!ReactionRules.spotted(since: nil, now: t))
    }

    @Test func moodsShowTheirOwnBubbles() {
        #expect(EmoteKind.for(.celebrating) == .happy)
        #expect(EmoteKind.for(.sleeping) == .sleep)
        #expect(EmoteKind.for(.dancing) == .music)
        #expect(EmoteKind.for(.typing) == nil)
    }
}

@MainActor
struct PartnerReactionStoreTests {
    @Test func pettingPopsAFriendshipBubble() throws {
        let (store, ctx) = try makeStore()
        let mon = addMon(ctx, active: true)
        store.setActive(mon)
        store.setAffection(255, for: mon.uuid)
        store.pet(roll: 0.1)
        #expect(store.partnerReaction?.kind == .heart)
        let first = store.partnerReaction?.serial ?? 0
        store.pet(roll: 0.9)
        #expect(store.partnerReaction?.kind == .joy)
        #expect((store.partnerReaction?.serial ?? 0) > first)
    }

    @Test func aNewPartnerGreetsYou() throws {
        let (store, ctx) = try makeStore()
        let a = addMon(ctx, speciesID: 1, active: true)
        let b = addMon(ctx, speciesID: 4)
        store.setActive(a)
        store.partnerReaction = nil
        store.setActive(a)
        #expect(store.partnerReaction == nil)   // already the partner: no greeting
        store.setActive(b)
        #expect(store.partnerReaction?.kind == .heart)
    }

    @Test func feedingThePartnerEarnsAHeart() throws {
        let (store, ctx) = try makeStore()
        let mon = addMon(ctx, level: 5, active: true)
        store.setActive(mon)
        store.extras.update { $0.candy = 50 }
        store.partnerReaction = nil
        store.feedCandy(mon)
        #expect(store.partnerReaction?.kind == .heart)
    }
}
