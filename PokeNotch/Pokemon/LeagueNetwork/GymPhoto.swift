//
//  GymPhoto.swift
//  PokeNotch
//
//  A picture of your gym to send to friends: you and your whole team in your room,
//  to scale, with what you built behind you and the game's text box under it. Drawn
//  on your Mac at four times the size; nothing is uploaded anywhere.
//

import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// What's on the picture.
struct GymPhotoData {
    struct Member: Equatable {
        let spritePath: String?
        let meters: Double
    }

    var gym: PlayerGym
    var rank: LeagueRank
    var region: GymRegion
    var build: GymBuild
    var reputation: Int
    var trainerName: String
    var trainerSprite: String
    var wins: Int
    var losses: Int
    /// Your partner first.
    var team: [Member]
    /// The World Championship trophy shows in your gym.
    var trophy = false

    /// Under the gym's name: "Kizz, the Ice Queen", or how big the gym is.
    var subtitle: String { gym.title.isEmpty ? GymBuilding.grade(build.stars) : "\(trainerName), \(gym.title)" }

    /// The text box under the picture.
    var caption: String {
        let seat = switch rank {
        case .gymLeader: "\(trainerName) leads this gym in \(region.name)"
        case .eliteFour: "\(trainerName) is one of \(region.name)'s Elite Four"
        case .champion: "\(trainerName) is the Champion of \(region.name)"
        }
        let record = wins + losses == 0 ? "" : " with \(wins) win\(wins == 1 ? "" : "s") and \(losses) loss\(losses == 1 ? "" : "es")"
        return "\(seat)\(record). Do you think you can win here?"
    }
}

nonisolated enum GymPhotoLayout {
    /// The picture, in points (saved at `scale` pixels each).
    static let size = CGSize(width: 320, height: 214)
    static let scale: CGFloat = 4
    /// Room for everyone, side to side.
    static let stage: CGFloat = 306
    /// Neighbors may overlap by this much.
    static let overlap: CGFloat = 0.82

    /// Left to right, as places in the lineup (0 is you, 1 is your partner): you two in
    /// the middle, the others on both sides.
    static func order(_ count: Int) -> [Int] {
        var out = Array(0..<min(2, count))
        for i in 2..<max(2, count) {
            if i.isMultiple(of: 2) { out.insert(i, at: 0) } else { out.append(i) }
        }
        return out
    }

    /// How tall everyone is drawn: to scale, as big as fits side by side.
    static func heights(meters: [Double], aspects: [CGFloat]) -> [CGFloat] {
        var heights: [CGFloat] = []
        for budget in stride(from: CGFloat(104), through: 40, by: -4) {
            heights = RealSize.heights(meters, budget: budget, minimum: 14)
            if zip(heights, aspects).reduce(0, { $0 + $1.0 * $1.1 }) * overlap <= stage { break }
        }
        return heights
    }

    /// Where each one stands (the middle of its feet), in `order`.
    static func positions(widths: [CGFloat]) -> [CGFloat] {
        let total = widths.reduce(0, +)
        guard total > 0 else { return widths.map { _ in size.width / 2 } }
        // Never spread wider than needed, and never past the edges.
        let k = min(1.12, stage / total)
        var x = (size.width - total * k) / 2
        return widths.map { width in
            defer { x += width * k }
            return x + width * k / 2
        }
    }
}

// MARK: - The picture

/// Drawn off-screen in one pass: every sprite must already be in memory (see `GameStore.gymPhoto`).
struct GymPhotoView: View {
    let data: GymPhotoData

    private static let floor: CGFloat = 52

    var body: some View {
        let size = GymPhotoLayout.size
        ZStack(alignment: .bottom) {
            LeagueRoomBackdrop(rank: data.rank, room: data.gym.room(for: data.rank), color: TypeArt.color(data.gym.type))
            GymBackProps(build: data.build, type: data.gym.type, region: data.region, reputation: data.reputation,
                         trophy: data.trophy, personHeight: 60, size: CGSize(width: size.width, height: 118), tick: 0)
                .padding(.bottom, Self.floor)
            lineup
                .padding(.bottom, Self.floor + 4)
            VStack(spacing: 0) {
                header
                Spacer(minLength: 0)
                caption
            }
        }
        .frame(width: size.width, height: size.height)
        .background(PokeUI.ink)
        .clipped()
        .overlay(Rectangle().strokeBorder(PokeUI.frame, lineWidth: 2))
        .overlay(Rectangle().strokeBorder(PokeUI.ink, lineWidth: 1).padding(2))
    }

    private var header: some View {
        HStack(spacing: 6) {
            LeagueBadgeIcon(art: data.gym.badgeArt, tint: data.gym.badgeTint, size: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text(data.gym.name).font(.poke(15)).foregroundStyle(PokeUI.text).pokeTextShadow()
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text(data.subtitle).font(.poke(10)).foregroundStyle(PokeUI.gold).pokeTextShadow()
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 3) {
                TypeChip(type: data.gym.type, height: 13)
                GymStars(count: data.build.stars, size: 9)
            }
        }
        .padding(.horizontal, 12).padding(.top, 10)
    }

    private var lineup: some View {
        let people: [(path: String?, meters: Double)] =
            [(TrainerArt.cachedPath(data.trainerSprite), RealSize.trainerMeters)] + data.team.map { ($0.spritePath, $0.meters) }
        let aspects = people.map { p -> CGFloat in
            guard let image = p.path.flatMap(SpriteImage.cachedTrimmed) else { return 1 }
            return image.size.width / max(1, image.size.height)
        }
        let heights = GymPhotoLayout.heights(meters: people.map(\.meters), aspects: aspects)
        let order = GymPhotoLayout.order(people.count)
        let xs = GymPhotoLayout.positions(widths: order.map { max(22, heights[$0] * aspects[$0]) })
        return ZStack(alignment: .bottomLeading) {
            ForEach(Array(order.enumerated()), id: \.element) { place, i in
                // You and your partner stand in front, the rest half a step back.
                let back: CGFloat = i < 2 ? 0 : 9
                let width = heights[i] * aspects[i]
                HeightSprite(path: people[i].path, height: heights[i], flipped: i != 0 && xs[place] < xs[order.firstIndex(of: 0) ?? 0])
                    .background(alignment: .bottom) {
                        Ellipse().fill(.black.opacity(0.36)).frame(width: min(74, max(16, width * 0.7)), height: 7).offset(y: 3)
                    }
                    .frame(width: width, height: heights[i], alignment: .bottom)
                    .offset(x: xs[place] - width / 2, y: -back)
                    .zIndex(i < 2 ? Double(10 - i) : Double(-i))
            }
        }
        .frame(width: GymPhotoLayout.size.width, alignment: .bottomLeading)
    }

    private var caption: some View {
        HStack(alignment: .bottom, spacing: 6) {
            Text(data.caption).font(.poke(11)).foregroundStyle(PokeUI.text).pokeTextShadow()
                .lineSpacing(2).lineLimit(2).minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Text("PokeNotch").font(.poke(8)).foregroundStyle(PokeUI.dim)
        }
        .padding(.horizontal, 10).padding(.top, 7).padding(.bottom, 5)
        .frame(height: 42)
        .pokeWindow(radius: 6)
        .padding(.horizontal, 7).padding(.bottom, 7)
    }
}

extension GameStore {
    /// What the picture shows now (nil before your career starts).
    func gymPhotoData() -> GymPhotoData? {
        guard let region = leagueCareer, let gym = regionLeague(region).gym else { return nil }
        let r = regionLeague(region)
        let partner = activePokemon()
        let team = ([partner].compactMap { $0 } + teamMembers().filter { $0.uuid != partner?.uuid }).prefix(LeagueBalance.teamSize)
        return GymPhotoData(gym: gym, rank: r.rank, region: region, build: r.build, reputation: r.reputation,
                            trainerName: trainerName, trainerSprite: trainerSpriteID,
                            wins: career.wins, losses: career.losses,
                            team: team.map { .init(spritePath: $0.spriteLocalPath, meters: heightMeters(pokemonID: $0.pokemonID) ?? 1) },
                            trophy: showsTrophy)
    }

    /// Draws the picture, fetching what it needs first (heights, sprites, the room).
    func gymPhoto() async -> NSBitmapImageRep? {
        await ensureHeights(teamMembers().map(\.pokemonID))
        guard let data = gymPhotoData() else { return nil }
        var trainers = [data.trainerSprite]
        if !data.build.shown(.crew).isEmpty { trainers += GymArt.crew(type: data.gym.type) }
        for id in trainers { _ = await TrainerArt.ensure(id) }
        _ = await GymBackdropArt.ensure(LeagueRoomBackdrop.art(rank: data.rank, room: data.gym.room(for: data.rank)))
        _ = await BadgeArt.ensure(data.gym.badgeArt)
        if data.build.showsStatue { _ = await statueSprite(GymStatue.species(data.region)) }
        if !TypeArt.isCached(data.gym.type) { _ = await TypeArt.ensure(data.gym.type) }
        // The picture is drawn in one pass, so everything has to be in memory by now.
        let paths = trainers.compactMap(TrainerArt.cachedPath) + data.team.compactMap(\.spritePath)
        for path in paths { SpriteImage.preloadTrimmed(path) }
        if let path = BadgeArt.cachedPath(data.gym.badgeArt) { SpriteImage.preload(path) }

        let renderer = ImageRenderer(content: GymPhotoView(data: data).environmentObject(self).environment(\.colorScheme, .dark))
        renderer.scale = GymPhotoLayout.scale
        return renderer.cgImage.map { NSBitmapImageRep(cgImage: $0) }
    }
}

// MARK: - The screen

/// Your gym's picture, ready to copy or save.
struct GymPhotoScreen: View {
    @EnvironmentObject var game: GameStore
    let onBack: () -> Void
    @State private var photo: NSBitmapImageRep?
    @State private var message = ""
    @State private var failed = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            preview
                .frame(width: 250, height: 167)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Button("Back", action: onBack).buttonStyle(PokeMiniButtonStyle())
                    Spacer(minLength: 0)
                }
                Text("Gym photo").font(.poke(13)).foregroundStyle(PokeUI.text).pokeTextShadow()
                Text("Everyone poses together: you, your whole team and what you've built. Copy it and paste it anywhere, or save it.")
                    .font(.poke(9)).foregroundStyle(PokeUI.dim)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(message).font(.poke(9)).foregroundStyle(PokeUI.gold).lineLimit(2)
                HStack(spacing: 8) {
                    Button("Copy", action: copy).buttonStyle(.game(PokeGameColors.fight, compact: true))
                        .help("Copy the picture, then paste it in any chat")
                    Button("Save…", action: save).buttonStyle(.game(PokeGameColors.pokemon, compact: true))
                        .help("Save the picture as a file")
                }
                .disabled(photo == nil)
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .pokeWindow()
        }
        .frame(height: 168)
        .task {
            photo = await game.gymPhoto()
            failed = photo == nil
        }
    }

    @ViewBuilder
    private var preview: some View {
        if let photo, let image = photo.cgImage {
            Image(decorative: image, scale: GymPhotoLayout.scale)
                .resizable().interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .onDrag { NSItemProvider(object: Self.image(photo)) }
                .help("You can also drag the picture out")
        } else {
            Text(failed ? "The picture couldn't be drawn." : "Say cheese!")
                .font(.poke(11)).foregroundStyle(PokeUI.dim)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .pokeWindow()
        }
    }

    private static func image(_ rep: NSBitmapImageRep) -> NSImage {
        let image = NSImage(size: GymPhotoLayout.size)
        image.addRepresentation(rep)
        return image
    }

    private func copy() {
        guard let photo, let png = photo.representation(using: .png, properties: [:]) else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setData(png, forType: .png)
        message = "Copied. Paste it in any chat."
    }

    private func save() {
        guard let photo, let png = photo.representation(using: .png, properties: [:]) else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "My Gym \(DayKey.string(for: Date())).png"
        panel.allowedContentTypes = [.png]
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try png.write(to: url, options: .atomic)
            NSWorkspace.shared.activateFileViewerSelecting([url])
            message = "Saved as \(url.lastPathComponent)."
        } catch {
            message = "Couldn't save: \(error.localizedDescription)"
        }
    }
}
