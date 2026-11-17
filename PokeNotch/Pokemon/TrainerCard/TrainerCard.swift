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
    var idNumber: String
    var startedAt: Date
    var weekStart: Date
    var weekEnd: Date
    var partner: Member?
    var partnerTypes: [String]
    var team: [Member]
    var characters: Int
    var commits: Int
    var xp: Int
    var week: DayLog
    var dexCaught: Int
    var dexSeen: Int
    var badges: Int
    var badgeGymIDs: [String]
    var champions: Int
    var towerBest: Int
    var streak: Int
    var hatched: Int
    var hasMegaRing: Bool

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
        let earned = GymCatalog.all.filter { extras.state.badges.contains($0.id) }
        return TrainerCardData(
            trainerName: settings.githubUsername.isEmpty ? "Trainer" : settings.githubUsername,
            idNumber: TrainerCardData.idNumber(from: progress.createdAt),
            startedAt: progress.createdAt, weekStart: start, weekEnd: end,
            partner: activePokemon().map(member), partnerTypes: activePokemon()?.types ?? [],
            team: teamMembers().filter { !$0.isActive }.prefix(5).map(member),
            characters: activity.reduce(0) { $0 + $1.characterCount },
            commits: activity.reduce(0) { $0 + $1.commitCount },
            xp: activity.reduce(0) { $0 + $1.xpEarned },
            week: week,
            dexCaught: extras.state.caughtSpecies.count,
            dexSeen: extras.state.seenSpecies.union(extras.state.caughtSpecies).count,
            badges: earned.count,
            badgeGymIDs: Array(earned.suffix(8).map(\.id)),
            champions: extras.state.champions.count,
            towerBest: extras.state.tower.best,
            streak: productivityStreak(),
            hatched: extras.state.nursery.hatchedTotal,
            hasMegaRing: hasMegaRing)
    }

    /// Renders the card and asks where to save it. Returns a status line.
    func exportTrainerCard() -> String {
        let data = trainerCardData()
        for path in ([data.partner?.spritePath] + data.team.map(\.spritePath)).compactMap({ $0 }) {
            SpriteImage.preload(path)
        }
        for id in data.badgeGymIDs {
            if let art = GymCatalog.all.first(where: { $0.id == id })?.badgeArtID, let path = BadgeArt.cachedPath(art) {
                SpriteImage.preload(path)
            }
        }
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

struct TrainerCardView: View {
    let data: TrainerCardData

    private let gold = LinearGradient(colors: [Color(hex: 0xFDE68A), Color(hex: 0xB45309)], startPoint: .top, endPoint: .bottom)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("TRAINER CARD").font(.system(size: 18, weight: .black).italic()).foregroundStyle(gold)
                Spacer()
                Text("IDNo. \(data.idNumber)").font(.system(size: 11, weight: .bold).monospacedDigit()).foregroundStyle(.white.opacity(0.7))
            }
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(data.trainerName).font(.system(size: 22, weight: .heavy, design: .rounded)).lineLimit(1)
                    Text("Adventure started \(data.startedAt.formatted(date: .abbreviated, time: .omitted))")
                        .font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
                    Text("Week of \(data.weekStart.formatted(date: .abbreviated, time: .omitted)) – \(data.weekEnd.formatted(date: .abbreviated, time: .omitted))")
                        .font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
                    Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 4) {
                        GridRow { stat("Keystrokes", data.characters.formatted()); stat("Commits", "\(data.commits)") }
                        GridRow { stat("PRs merged", "\(data.week.prsMerged)"); stat("Reviews", "\(data.week.reviews)") }
                        GridRow { stat("Caught", "\(data.week.catches)"); stat("Hatched", "\(data.week.hatches)") }
                        GridRow { stat("Battles won", "\(data.week.battlesWon)"); stat("Exp. Points", data.xp.formatted()) }
                    }
                    .padding(.top, 6)
                }
                Spacer(minLength: 0)
                if let partner = data.partner {
                    VStack(spacing: 2) {
                        PokemonStage(path: partner.spritePath, types: data.partnerTypes, size: 96, idle: false)
                        Text("\(partner.name)  Lv \(partner.level)").font(.system(size: 11, weight: .heavy))
                    }
                }
            }
            HStack(spacing: 6) {
                ForEach(Array(data.team.enumerated()), id: \.offset) { _, member in
                    VStack(spacing: 0) {
                        SpriteImage(path: member.spritePath, size: 40)
                        Text("Lv \(member.level)").font(.system(size: 8, weight: .bold).monospacedDigit()).foregroundStyle(.white.opacity(0.6))
                    }
                }
                Spacer()
                ForEach(data.badgeGymIDs, id: \.self) { id in
                    if let gym = GymCatalog.all.first(where: { $0.id == id }) {
                        BadgeIcon(gym: gym, earned: true, size: 20)
                    }
                }
            }
            Divider().overlay(Color.white.opacity(0.15))
            HStack(spacing: 14) {
                footer("Pokédex", "\(data.dexCaught) caught · \(data.dexSeen) seen")
                footer("Badges", "\(data.badges)")
                if data.champions > 0 { footer("Champion", "\(data.champions) region\(data.champions == 1 ? "" : "s")") }
                if data.towerBest > 0 { footer("Tower best", "\(data.towerBest)") }
                footer("Streak", "\(data.streak) day\(data.streak == 1 ? "" : "s")")
                if data.hasMegaRing { footer("Mega Ring", "Yes") }
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(width: 640, height: 360, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x1C1917), Color(hex: 0x0C0A09)], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(gold, lineWidth: 3))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1).padding(6))
    }

    private func stat(_ label: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Text(label.uppercased()).font(.system(size: 8, weight: .black)).foregroundStyle(.white.opacity(0.55))
                .frame(width: 72, alignment: .leading)
            Text(value).font(.system(size: 12, weight: .heavy, design: .rounded).monospacedDigit())
        }
    }

    private func footer(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label.uppercased()).font(.system(size: 7, weight: .black)).foregroundStyle(.white.opacity(0.5))
            Text(value).font(.system(size: 10, weight: .bold))
        }
    }
}
