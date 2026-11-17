//
//  LeagueTests.swift
//  PokeNotchTests
//
//  Pokémon League data/rules and the real badge artwork mapping.
//

import AppKit
import Foundation
import Testing
@testable import PokeNotch

struct LeagueRuleTests {
    @Test func everyGymRegionHasALeagueEndingWithItsChampion() {
        #expect(LeagueCatalog.all.count == GymRegion.allCases.count)
        for league in LeagueCatalog.all {
            #expect(league.members.count >= 4)
            #expect(league.title(at: league.finalStage) == "Champion")
            for member in league.members {
                #expect(Set(member.roster).count == member.roster.count) // unique ids (ForEach identity)
                #expect(TypeChart.allTypes.contains(member.type))
            }
            #expect(league.champion.roster.count >= 4)
        }
        #expect(LeagueCatalog.league(for: .kanto)?.champion.name == "Blue")
        #expect(LeagueCatalog.league(for: .sinnoh)?.champion.name == "Cynthia")
    }

    @Test func levelsClimbAboveTheGymsAndCapAt100() {
        for league in LeagueCatalog.all {
            let toughestGym = GymCatalog.gyms(in: league.region).map(\.level).max()!
            let levels = (0...league.finalStage).map(league.level(at:))
            #expect(levels.first! > toughestGym || levels.first! == 100)
            #expect(levels == levels.sorted())
            #expect(levels.allSatisfy { $0 <= 100 })
        }
    }

    @Test func championIsTougherThanTheEliteFour() {
        #expect(LeagueRules.training(isChampion: true) > LeagueRules.training(isChampion: false))
        #expect(LeagueRules.variety(isChampion: true) == 0)
        let base = BaseStats.fallback
        #expect(BattleStats.compute(base: base, level: 60, training: 0.2).attack
                > BattleStats.compute(base: base, level: 60).attack)
    }

    @Test func unlockNeedsAllEightBadges() {
        let kanto = Set(GymCatalog.gyms(in: .kanto).map(\.id))
        #expect(LeagueRules.isUnlocked(.kanto, badges: kanto))
        #expect(!LeagueRules.isUnlocked(.kanto, badges: kanto.subtracting(["kanto-giovanni"])))
        #expect(!LeagueRules.isUnlocked(.johto, badges: kanto))
    }

    @Test func carriedHPPersistsAndFaintedStayDown() {
        let stats = BattleStats.compute(base: .fallback, level: 50)
        let team = ["a", "b", "c"].map { Combatant(id: $0, name: $0, types: ["normal"], level: 50, stats: stats, spritePath: nil) }
        let carried = LeagueRules.applyCarriedHP(team, carried: ["a": 0.5, "b": 0])
        #expect(carried.map(\.id) == ["a", "c"])
        #expect(carried[0].hp == Int((0.5 * Double(stats.maxHP)).rounded()))
        #expect(carried[1].hp == stats.maxHP)
    }

    @Test func prizeLegendariesAreLegendary() {
        for region in GymRegion.allCases {
            #expect(PokemonPool.legendaryIDs.contains(LeagueRules.prizeLegendary(region)))
        }
    }

    @Test func championPicksItsBestMoveEveryTime() {
        let stats = BattleStats.compute(base: .fallback, level: 50)
        let moves = [MoveCatalog.move("surf")!, MoveCatalog.move("tackle")!]
        let champ = Combatant(id: "c", name: "c", types: ["water"], level: 50, stats: stats, spritePath: nil, moves: moves)
        let me = Combatant(id: "p", name: "p", types: ["fire"], level: 50, stats: stats, spritePath: nil)
        var engine = BattleEngine(player: [me], opponent: [champ], seed: 9, opponentVariety: 0)
        let used = engine.runToEnd().compactMap { e -> String? in
            if case let .attack(.opponent, _, _, move, _, _, _, _) = e { return move.id } else { return nil }
        }
        #expect(!used.isEmpty)
        #expect(used.allSatisfy { $0 == "surf" })
    }
}

struct BadgeArtTests {
    @Test func everyGymHasDistinctOfficialArt() {
        let arts = GymCatalog.all.compactMap(\.badgeArtID)
        #expect(arts.count == GymCatalog.all.count)
        #expect(Set(arts).count == arts.count)
        #expect(GymCatalog.gym(id: "kanto-brock")?.badgeArtID == 1)
        #expect(GymCatalog.gym(id: "sinnoh-fantina")?.badgeArtID == 29)
        #expect(GymCatalog.gym(id: "paldea-grusha")?.badgeArtID == 77)
    }

    @Test func pixelateMakesASharp24pxSprite() throws {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 100, pixelsHigh: 100, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.clear.setFill(); NSRect(x: 0, y: 0, width: 100, height: 100).fill()
        NSColor.red.setFill(); NSBezierPath(ovalIn: NSRect(x: 10, y: 10, width: 80, height: 80)).fill()
        NSGraphicsContext.restoreGraphicsState()
        let png = try #require(BadgeArt.pixelate(rep.representation(using: .png, properties: [:])!, size: 24))
        let out = try #require(NSBitmapImageRep(data: png))
        #expect(out.pixelsWide == 24 && out.pixelsHigh == 24)
        // Hard alpha: every pixel is fully transparent or fully opaque.
        for x in 0..<24 { for y in 0..<24 {
            let a = out.colorAt(x: x, y: y)?.alphaComponent ?? 0
            #expect(a == 0 || a == 1)
        } }
    }
}
