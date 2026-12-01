//
//  TrainerCard.swift
//  PokeNotch
//
//  The weekly Trainer Card: your partner, team, badges and the last 7 days of
//  work in the games' card style — saved as a PNG you can share.
//

import AppKit
import SwiftUI
import UniformTypeIdentifiers

nonisolated struct TrainerCardData: Sendable, Equatable {
    struct Member: Sendable, Equatable {
        let name: String
        let level: Int
        let spritePath: String?
        let shiny: Bool
    }

    var trainerName: String
    /// Your trainer sprite on disk (nil until downloaded).
    var trainerSpritePath: String? = nil
    var idNumber: String
    var startedAt: Date
    var weekStart: Date
    var weekEnd: Date
    var partner: Member?
    var partnerTypes: [String]
    /// The whole party, partner first (up to 6).
    var party: [Member]
    var characters: Int
    var commits: Int
    var xp: Int
    var week: DayLog
    var dexCaught: Int
    var dexSeen: Int
    var badges: Int
    /// The badge case shown on the card: one region's 8 gyms and which are earned.
    var caseRegion: String
    var caseGyms: [String]
    var caseEarned: [Bool]
    var champions: Int
    var towerBest: Int
    var streak: Int
    var hatched: Int
    var hasMegaRing: Bool
    var hasDiploma: Bool

    /// Stars, like the games' card: each one changes the card's colour.
    var stars: Int {
        [champions > 0, hasDiploma, towerBest >= 21, badges >= GymCatalog.all.count].filter { $0 }.count
    }

    /// Five-digit trainer ID derived from the save's creation date (stable, local).
    static func idNumber(from created: Date) -> String {
        String(format: "%05d", Int(created.timeIntervalSince1970) % 100_000)
    }
}

extension GameStore {
    func trainerCardData(now: Date = Date()) -> TrainerCardData {
        let calendar = Calendar.current
        let end = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -6, to: end) ?? end
        let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
        let activity = days.compactMap { todayActivitySnapshot(now: $0) }
        let week = days.map { extras.state.dayLogs[DayKey.string(for: $0)] ?? DayLog() }.reduce(DayLog(), +)
        let progress = xp.playerProgress()
        let settings = xp.gameSettings()
        func member(_ mon: OwnedPokemon) -> TrainerCardData.Member {
            .init(name: mon.displayName, level: mon.level, spritePath: mon.spriteLocalPath, shiny: mon.isShiny)
        }
        let earned = extras.state.badges
        // Badge case: the region you're furthest into (latest region on ties).
        let regions = GymRegion.allCases
        let caseRegion = regions.max { a, b in
            let ca = GymCatalog.all.filter { $0.region == a && earned.contains($0.id) }.count
            let cb = GymCatalog.all.filter { $0.region == b && earned.contains($0.id) }.count
            return ca == cb ? (regions.firstIndex(of: a)! < regions.firstIndex(of: b)!) : ca < cb
        } ?? .kanto
        let caseGyms = GymCatalog.all.filter { $0.region == caseRegion }
        let partner = activePokemon()
        let party = ([partner].compactMap { $0 } + teamMembers().filter { !$0.isActive }).prefix(6)
        return TrainerCardData(
            trainerName: settings.githubUsername.isEmpty ? "Trainer" : settings.githubUsername,
            trainerSpritePath: TrainerArt.cachedPath(trainerSpriteID),
            idNumber: TrainerCardData.idNumber(from: progress.createdAt),
            startedAt: progress.createdAt, weekStart: start, weekEnd: end,
            partner: partner.map(member), partnerTypes: partner?.types ?? [],
            party: party.map(member),
            characters: activity.reduce(0) { $0 + $1.characterCount },
            commits: activity.reduce(0) { $0 + $1.commitCount },
            xp: activity.reduce(0) { $0 + $1.xpEarned },
            week: week,
            dexCaught: extras.state.caughtSpecies.count,
            dexSeen: extras.state.seenSpecies.union(extras.state.caughtSpecies).count,
            badges: GymCatalog.all.filter { earned.contains($0.id) }.count,
            caseRegion: caseRegion.name,
            caseGyms: caseGyms.map(\.id),
            caseEarned: caseGyms.map { earned.contains($0.id) },
            champions: extras.state.champions.count,
            towerBest: extras.state.tower.best,
            streak: productivityStreak(),
            hatched: extras.state.nursery.hatchedTotal,
            hasMegaRing: hasMegaRing,
            hasDiploma: PokedexRegion.allCases.contains(where: hasDiploma))
    }

    /// Renders the card and asks where to save it. Returns a status line.
    func exportTrainerCard() -> String {
        let data = trainerCardData()
        let renderer = ImageRenderer(content: TrainerCardView(data: data).environment(\.colorScheme, .dark))
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
            return "Couldn't draw the Trainer Card."
        }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Trainer Card \(DayKey.string(for: Date())).png"
        panel.allowedContentTypes = [.png]
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return "Trainer Card not saved." }
        do {
            try png.write(to: url, options: .atomic)
            NSWorkspace.shared.activateFileViewerSelecting([url])
            return "Saved \(url.lastPathComponent)."
        } catch {
            return "Couldn't save: \(error.localizedDescription)"
        }
    }
}

/// The card, drawn like the games' Trainer Card: a coloured card (its colour rises
/// with your stars), a ruled ID sheet, your partner in a window, the badge case and
/// your party in Poké Ball slots.
/// The card's colour, like the games: it rises with your stars.
/// Blue → green → bronze → silver → gold, muted.
struct TrainerCardPalette {
    let card: Color
    let dark: Color
    let ink: Color
    let name: String
    /// The ruled ID sheet.
    static let sheet = Color(hex: 0xF7F5EE)
    static let sheetText = Color(hex: 0x1E2126)

    init(stars: Int) {
        switch stars {
        case 0: (card, dark, ink, name) = (Color(hex: 0x5B7FB0), Color(hex: 0x34507A), Color(hex: 0x23385A), "BLUE")
        case 1: (card, dark, ink, name) = (Color(hex: 0x5E9A72), Color(hex: 0x37664A), Color(hex: 0x244833), "GREEN")
        case 2: (card, dark, ink, name) = (Color(hex: 0xA97A55), Color(hex: 0x6E4A30), Color(hex: 0x4A3020), "BRONZE")
        case 3: (card, dark, ink, name) = (Color(hex: 0x9AA3AE), Color(hex: 0x5D6672), Color(hex: 0x3A414B), "SILVER")
        default: (card, dark, ink, name) = (Color(hex: 0xC6A94E), Color(hex: 0x86702C), Color(hex: 0x56461A), "GOLD")
        }
    }
}

/// The card's four stars, drawn (no SF Symbols): earned ones gold.
struct TrainerCardStars: View {
    let stars: Int
    var size: CGFloat = 11
    var shadow: Color

    var body: some View {
        HStack(spacing: size * 0.25) {
            ForEach(0..<4, id: \.self) { i in
                CardStar()
                    .fill(i < stars ? Color(hex: 0xFFE27A) : Color.white.opacity(0.35))
                    .overlay(CardStar().stroke(shadow.opacity(0.8), lineWidth: 0.75))
                    .frame(width: size, height: size)
                    .shadow(color: shadow, radius: 0, x: 1, y: 1)
            }
        }
        .help("\(stars) of 4 stars: become a Champion, earn a Pokédex diploma, reach a 21-win Tower streak, earn every badge")
    }
}

/// A five-pointed star, like the card's.
struct CardStar: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY + rect.height * 0.04)
        let outer = min(rect.width, rect.height) / 2
        let inner = outer * 0.45
        var p = Path()
        for i in 0..<10 {
            let r = i.isMultiple(of: 2) ? outer : inner
            let a = Double(i) * .pi / 5 - .pi / 2
            let pt = CGPoint(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

struct TrainerCardView: View {
    let data: TrainerCardData

    private typealias Palette = TrainerCardPalette
    private var palette: Palette { Palette(stars: data.stars) }

    var body: some View {
        let p = palette
        VStack(spacing: 10) {
            header(p)
            HStack(alignment: .top, spacing: 12) {
                idSheet(p)
                portrait(p)
            }
            badgeCase(p)
            partyRow(p)
        }
        .padding(14)
        .frame(width: 640, height: 420)
        .background {
            TrainerCardBackground(palette: p)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(p.dark, lineWidth: 5))
        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Color.white.opacity(0.55), lineWidth: 2).padding(6))
    }

    // MARK: Parts

    private func header(_ p: Palette) -> some View {
        HStack {
            Text("TRAINER CARD")
                .font(.poke(22))
                .foregroundStyle(.white)
                .shadow(color: p.dark, radius: 0, x: 2, y: 2)
            Spacer()
            TrainerCardStars(stars: data.stars, size: 17, shadow: p.dark)
        }
        .padding(.horizontal, 14).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(p.dark.opacity(0.85)))
    }

    private func idSheet(_ p: Palette) -> some View {
        let rows: [(String, String)] = [
            ("IDNo.", data.idNumber),
            ("NAME", data.trainerName.uppercased()),
            ("POKÉDEX", "\(data.dexCaught)"),
            ("BADGES", "\(data.badges)"),
            ("STREAK", "\(data.streak) DAY\(data.streak == 1 ? "" : "S")"),
            ("THIS WEEK", "\(data.characters.formatted()) KEYS"),
            ("", "\(data.commits) COMMITS · \(data.week.prsMerged) PRs"),
            ("STARTED", data.startedAt.formatted(.dateTime.day().month(.abbreviated).year()).uppercased()),
        ]
        return VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                HStack {
                    Text(row.0)
                        .font(.poke(12))
                        .foregroundStyle(p.ink.opacity(0.75))
                    Spacer(minLength: 8)
                    Text(row.1)
                        .font(.poke(14).monospacedDigit())
                        .foregroundStyle(Color(hex: 0x1E2126))
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                .frame(height: 25)
                .overlay(alignment: .bottom) {
                    if index < rows.count - 1, !(rows[index + 1].0.isEmpty) {
                        Rectangle().fill(p.card.opacity(0.45)).frame(height: 1.5)
                    }
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: 0xF7F5EE)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(p.dark.opacity(0.6), lineWidth: 2))
    }

    private func portrait(_ p: Palette) -> some View {
        VStack(spacing: 4) {
            ZStack(alignment: .bottom) {
                TrainerPhotoBackdrop(palette: p)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                Ellipse().fill(Color.black.opacity(0.18)).frame(width: 110, height: 18).padding(.bottom, 14)
                if let trainer = data.trainerSpritePath {
                    // You and your partner, side by side.
                    HStack(alignment: .bottom, spacing: -14) {
                        CardSprite(path: trainer, size: 120)
                        CardSprite(path: data.partner?.spritePath, size: 86).scaleEffect(x: -1, y: 1)
                    }
                    .padding(.bottom, 10)
                } else {
                    CardSprite(path: data.partner?.spritePath, size: 128).padding(.bottom, 10)
                }
                if data.partner?.shiny == true {
                    ShinyStar().fill(Color(hex: 0xFFE27A)).frame(width: 14, height: 14)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(8)
                }
            }
            .frame(width: 190, height: 160)
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.85), lineWidth: 2.5))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(p.dark.opacity(0.7), lineWidth: 1))
            if let partner = data.partner {
                HStack(spacing: 6) {
                    Text(partner.name.uppercased()).font(.poke(13))
                    Text("Lv\(partner.level)").font(.poke(12).monospacedDigit())
                }
                .foregroundStyle(Color(hex: 0x1E2126))
                .padding(.horizontal, 10).padding(.vertical, 3)
                .background(Capsule().fill(Color(hex: 0xF7F5EE)))
                .overlay(Capsule().strokeBorder(p.dark.opacity(0.6), lineWidth: 1.5))
            }
        }
    }

    private func badgeCase(_ p: Palette) -> some View {
        HStack(spacing: 8) {
            Text("\(data.caseRegion.uppercased())\nBADGES")
                .font(.poke(9))
                .foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.leading)
                .frame(width: 58, alignment: .leading)
            ForEach(Array(data.caseGyms.enumerated()), id: \.offset) { index, id in
                ZStack {
                    Circle().fill(Color.black.opacity(0.25))
                    Circle().strokeBorder(Color.white.opacity(0.2), lineWidth: 1)
                    if let gym = GymCatalog.all.first(where: { $0.id == id }), data.caseEarned[index] {
                        if let art = gym.badgeArtID, let path = BadgeArt.cachedPath(art) {
                            CardSprite(path: path, size: 26)
                        } else {
                            BadgeMedallion(type: gym.type, earned: true, size: 26)
                        }
                    }
                }
                .frame(width: 34, height: 34)
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(p.dark.opacity(0.85)))
    }

    private func partyRow(_ p: Palette) -> some View {
        HStack(spacing: 8) {
            ForEach(0..<6, id: \.self) { i in
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: 0xF7F5EE))
                    RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(p.dark.opacity(0.5), lineWidth: 1.5)
                    if i < data.party.count {
                        CardSprite(path: data.party[i].spritePath, size: 40)
                    } else {
                        PokeballView(size: 14).opacity(0.25)
                    }
                }
                .frame(height: 46)
            }
        }
    }
}

/// A sprite read straight from disk while the card is drawn. The card is rendered
/// off-screen in one pass (no `.task`), and the app's shared sprite cache can evict
/// entries at any time when the PC Box has filled it — so it must not depend on it.
private struct CardSprite: View {
    let path: String?
    let size: CGFloat

    var body: some View {
        Group {
            if let path, let image = NSImage(contentsOfFile: path) {
                Image(nsImage: image).interpolation(.none).resizable().scaledToFit()
            } else {
                PokeballView(size: size * 0.35).opacity(0.25)
            }
        }
        .frame(width: size, height: size)
    }
}
