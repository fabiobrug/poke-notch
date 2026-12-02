//
//  LeagueGymForm.swift
//  PokeNotch
//
//  Founding, moving and editing your gym: its name, type, badge (shape, name,
//  color) and your room; then you as its Leader (your title and battle lines).
//  Plus every room's backdrop: 14 places for your gym, 3 Elite Four rooms (washed
//  in your type's color) and 4 Champion rooms — art from GymBackdropArt.
//

import SwiftUI

struct GymForm: View {
    enum Mode: Equatable {
        /// Your first gym.
        case found(GymRegion)
        /// Leaving your region for this one (you start over as a Gym Leader).
        case move(GymRegion)
        case edit(GymRegion)

        var region: GymRegion {
            switch self {
            case .found(let r), .move(let r), .edit(let r): r
            }
        }
    }

    private enum Page: Hashable { case gym, you }

    @EnvironmentObject var game: GameStore
    let mode: Mode
    let onCancel: () -> Void
    var onDone: (() -> Void)?

    @State private var draft = PlayerGym(name: "", type: "normal", badgeName: "", badgeArt: 1, look: 0,
                                         foundedAt: Date(), replacedLeaderID: "")
    @State private var typeIndex = 0
    @State private var badgeIndex = 0
    @State private var page: Page = .gym
    @State private var confirming = false
    /// The part of your old gym you take with you.
    @State private var packed: GymPart?
    @State private var loaded = false
    /// You picked the scenery yourself (else it follows the type you pick).
    @State private var lookTouched = false
    /// Your Pokémon and current ace, read once (not on every keystroke).
    @State private var owned: [OwnedPokemon] = []
    @State private var currentTeam: [OwnedPokemon] = []

    /// `aboutYou` opens on the second page (your title and lines).
    init(mode: Mode, aboutYou: Bool = false, confirming: Bool = false, onCancel: @escaping () -> Void,
         onDone: (() -> Void)? = nil) {
        self.mode = mode
        _confirming = State(initialValue: confirming)
        self.onCancel = onCancel
        self.onDone = onDone
        _page = State(initialValue: aboutYou ? .you : .gym)
    }

    private var region: GymRegion { mode.region }
    private var types: [String] { TypeChart.allTypes }
    private var isEdit: Bool { if case .edit = mode { true } else { false } }
    private var type: String { isEdit ? draft.type : types[typeIndex] }
    /// The rank whose room you're choosing: a new gym starts as Gym Leader.
    private var rank: LeagueRank { isEdit ? game.regionLeague(region).rank : .gymLeader }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            GymWindow(gym: preview, rank: rank, trainerName: game.trainerName, trainerSprite: game.trainerSpriteID,
                      team: previewTeam, gymLevel: isEdit ? game.regionLeague(region).gymLevel : 1)
                .frame(width: 200)
            Group {
                if confirming { confirmation } else { form }
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .pokeWindow()
        }
        .onAppear(perform: load)
    }

    // MARK: Form

    private var form: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(heading).font(.poke(10)).foregroundStyle(PokeUI.gold).pokeTextShadow()
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 2)
                PokeTabBar(items: [.init(id: Page.gym, title: "Gym"), .init(id: Page.you, title: "You")],
                           selection: $page, size: 9)
            }
            .frame(height: 20)
            if page == .gym { gymPage } else { youPage }
            Spacer(minLength: 0)
            HStack {
                Button("Cancel", action: onCancel).buttonStyle(.gameSecondary(PokeGameColors.run, compact: true))
                Spacer()
                Button(primaryTitle) { primary() }
                    .buttonStyle(.game(PokeGameColors.fight, compact: true))
            }
        }
    }

    private var heading: String {
        switch mode {
        case .found: "FOUND YOUR \(region.name.uppercased()) GYM"
        case .move: "YOUR NEW \(region.name.uppercased()) GYM"
        case .edit: rank == .gymLeader ? "EDIT YOUR GYM" : "EDIT YOUR ROOM"
        }
    }

    private var primaryTitle: String {
        switch mode {
        case .found: "Found Gym"
        case .move: "Move here"
        case .edit: "Save"
        }
    }

    @ViewBuilder
    private var gymPage: some View {
        row("Name") {
            field(GymPresets.gymName(trainer: game.trainerName, type: type), text: $draft.name)
        }
        row("Type") {
            if isEdit {
                TypeChip(type: type, height: 13)
                Text("fixed").font(.poke(8)).foregroundStyle(PokeUI.dim)
            } else {
                stepper { delta in
                    typeIndex = (typeIndex + delta + types.count) % types.count
                    if !lookTouched { draft.look = GymLook.suggested(for: types[typeIndex]).rawValue }
                } content: {
                    TypeChip(type: type, height: 13)
                }
                Text(hint).font(.poke(8)).foregroundStyle(PokeUI.dim).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        row("Badge") {
            stepper { badgeIndex = (badgeIndex + $0 + GymPresets.badgeArts.count) % GymPresets.badgeArts.count } content: {
                LeagueBadgeIcon(art: GymPresets.badgeArts[badgeIndex], tint: draft.badgeTint, size: 16)
            }
            field(GymPresets.badgeName(for: type), text: $draft.badgeName)
        }
        row("Color") {
            stepper { draft.badgeTint = (draft.badgeTint + $0 + BadgeTint.allCases.count) % BadgeTint.allCases.count } content: {
                Text((BadgeTint(rawValue: draft.badgeTint) ?? .original).name.uppercased()).font(.poke(9.5))
                    .foregroundStyle((BadgeTint(rawValue: draft.badgeTint)?.hex).map { Color(hex: UInt($0)) } ?? PokeUI.text)
                    .frame(width: 70)
            }
        }
        row(rank == .gymLeader ? "Gym" : "Room") {
            stepper(stepRoom) {
                Text(roomName.uppercased()).font(.poke(9.5)).foregroundStyle(PokeUI.text)
                    .lineLimit(1).minimumScaleFactor(0.7).frame(width: 96)
            }
            Text(rank == .gymLeader ? "\(roomCount) places" : "\(rank.title) room")
                .font(.poke(8)).foregroundStyle(PokeUI.dim).lineLimit(1)
        }
    }

    @ViewBuilder
    private var youPage: some View {
        row("Title") {
            Text("\(game.trainerName),").font(.poke(10)).foregroundStyle(PokeUI.dim)
            field("the Ice Queen", text: limited(\.title, GymPresets.maxTitle), color: PokeUI.gold)
        }
        row("Intro") {
            field(GymPresets.introLine(type: type), text: limited(\.introLine, GymPresets.maxLine), size: 9.5)
        }
        row("Win") {
            field(GymPresets.winLine(type: type), text: limited(\.winLine, GymPresets.maxLine), size: 9.5)
        }
        row("Loss") {
            field(GymPresets.loseLine(type: type), text: limited(\.loseLine, GymPresets.maxLine), size: 9.5)
        }
        Text("You say these in the battles you fight by hand. Leave one empty to use the line shown.")
            .font(.poke(8)).foregroundStyle(PokeUI.dim)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 2)
    }

    // MARK: Moving: confirm

    private var confirmation: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("MOVE TO \(region.name.uppercased())?").font(.poke(11)).foregroundStyle(PokeUI.gold).pokeTextShadow()
            Text(game.leagueMoveWarning(to: region) ?? "")
                .font(.poke(9)).foregroundStyle(PokeUI.text)
                .fixedSize(horizontal: false, vertical: true)
            if let from = game.leagueCareer { keeps(from) }
            Spacer(minLength: 0)
            HStack {
                Button("Back") { confirming = false }.buttonStyle(.gameSecondary(PokeGameColors.run, compact: true))
                Spacer()
                Button("Move") { submit() }.buttonStyle(.game(PokeGameColors.fight, compact: true))
            }
        }
    }

    /// What you get for the gym you're leaving: its stars, and one part to pack.
    @ViewBuilder
    private func keeps(_ from: GymRegion) -> some View {
        let build = game.regionLeague(from).build
        let gain = game.heritageAfterLeaving(from) - game.heritageStars
        let after = game.heritageStars + gain
        HStack(spacing: 5) {
            Text("YOU KEEP").font(.poke(8.5)).foregroundStyle(PokeUI.gold)
            GymStars(count: build.stars, size: 8)
            Text(after == 0 ? "no stars yet" : "prize money +\(Int((GymBuilding.heritagePrize(after) - 1) * 100 + 0.5))% for good, \(GymBuilding.money(GymBuilding.startFunds(after))) to start")
                .font(.poke(8)).foregroundStyle(PokeUI.text).lineLimit(1).minimumScaleFactor(0.65)
        }
        let parts = build.builtParts
        if !parts.isEmpty {
            HStack(spacing: 5) {
                Text("YOU PACK").font(.poke(8.5)).foregroundStyle(PokeUI.gold)
                stepper { step in
                    let i = parts.firstIndex(of: packed ?? parts[0]) ?? 0
                    packed = parts[(i + step + parts.count) % parts.count]
                } content: {
                    HStack(spacing: 4) {
                        PixelArtView(art: GymArt.icon(packed ?? parts[0], level: 1), tint: TypeArt.hex(type), scale: 0.8)
                        Text((packed ?? parts[0]).name).font(.poke(9)).foregroundStyle(PokeUI.text).lineLimit(1)
                    }
                    .frame(width: 118)
                }
                Text("(level 1)").font(.poke(8)).foregroundStyle(PokeUI.dim)
            }
            .frame(height: 20)
        }
    }

    // MARK: Pieces

    private var preview: PlayerGym {
        var gym = draft
        gym.type = type
        gym.badgeArt = GymPresets.badgeArts[badgeIndex]
        if gym.name.trimmingCharacters(in: .whitespaces).isEmpty {
            gym.name = GymPresets.gymName(trainer: game.trainerName, type: type)
        }
        return gym
    }

    /// Your team as it stands, else your three strongest of the type you're picking.
    private var previewTeam: [OwnedPokemon] {
        if !currentTeam.isEmpty { return currentTeam }
        return Array(owned.filter { $0.types.contains(type) }.sorted { $0.level > $1.level }.prefix(3))
    }

    private var hint: String {
        let count = owned.filter { $0.types.contains(type) }.count
        let replaced = LeagueHierarchy.replacedLeader(region: region, type: type)?.name ?? ""
        return "\(count) owned · takes \(replaced)'s gym"
    }

    private var roomCount: Int {
        switch rank {
        case .gymLeader: GymLook.allCases.count
        case .eliteFour: EliteRoomLook.allCases.count
        case .champion: ChampionRoomLook.allCases.count
        }
    }

    private var roomName: String {
        switch rank {
        case .gymLeader: (GymLook(rawValue: draft.look) ?? .city).name
        case .eliteFour: (EliteRoomLook(rawValue: draft.eliteLook) ?? .arena).name
        case .champion: (ChampionRoomLook(rawValue: draft.championLook) ?? .skyPillar).name
        }
    }

    private func stepRoom(_ delta: Int) {
        let n = roomCount
        switch rank {
        case .gymLeader:
            draft.look = (draft.look + delta + n) % n
            lookTouched = true
        case .eliteFour: draft.eliteLook = (draft.eliteLook + delta + n) % n
        case .champion: draft.championLook = (draft.championLook + delta + n) % n
        }
    }

    /// A text binding that stops at `limit` characters.
    private func limited(_ key: WritableKeyPath<PlayerGym, String>, _ limit: Int) -> Binding<String> {
        Binding(get: { draft[keyPath: key] }, set: { draft[keyPath: key] = String($0.prefix(limit)) })
    }

    /// A plain text field whose example text is dimmed (so you can tell it from what you typed).
    private func field(_ placeholder: String, text: Binding<String>, size: CGFloat = 10,
                       color: Color = PokeUI.text) -> some View {
        ZStack(alignment: .leading) {
            if text.wrappedValue.isEmpty {
                Text(placeholder).font(.poke(size)).foregroundStyle(PokeUI.dim.opacity(0.75))
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .allowsHitTesting(false)
            }
            TextField("", text: text)
                .textFieldStyle(.plain).font(.poke(size)).foregroundStyle(color)
        }
    }

    private func row<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 6) {
            Text(label.uppercased()).font(.poke(9)).foregroundStyle(PokeUI.dim).frame(width: 40, alignment: .leading)
            content()
        }
        .frame(height: 19)
    }

    private func stepper<C: View>(_ move: @escaping (Int) -> Void, @ViewBuilder content: () -> C) -> some View {
        HStack(spacing: 3) {
            Button { move(-1) } label: { PokeArrow(color: PokeUI.frame, size: 7).scaleEffect(x: -1) }
                .buttonStyle(.plain).frame(width: 14, height: 18).contentShape(Rectangle())
            content()
            Button { move(1) } label: { PokeArrow(color: PokeUI.frame, size: 7) }
                .buttonStyle(.plain).frame(width: 14, height: 18).contentShape(Rectangle())
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        owned = game.allOwned()
        currentTeam = game.teamMembers()   // your party defends the gym
        // Editing, or moving: start from your gym as it is.
        let current: PlayerGym? = switch mode {
        case .edit(let r): game.regionLeague(r).gym
        case .move: game.leagueCareer.flatMap { game.regionLeague($0).gym }
        case .found: nil
        }
        if let current {
            draft = current
            badgeIndex = GymPresets.badgeArts.firstIndex(of: current.badgeArt) ?? 0
            if let i = types.firstIndex(of: current.type) { typeIndex = i }
            lookTouched = true
            return
        }
        // A first gym: suggest the type you own the most of.
        let counts = Dictionary(grouping: owned.flatMap(\.types), by: { $0 }).mapValues(\.count)
        if let best = counts.max(by: { $0.value < $1.value })?.key, let i = types.firstIndex(of: best) { typeIndex = i }
        draft.look = GymLook.suggested(for: types[typeIndex]).rawValue
    }

    private func primary() {
        if case .move = mode { confirming = true } else { submit() }
    }

    private func submit() {
        var gym = preview
        // A blank name / badge name follows the type you picked.
        if draft.name.trimmingCharacters(in: .whitespaces).isEmpty { gym.name = "" }
        gym.badgeName = draft.badgeName
        switch mode {
        case .found(let r): game.foundGym(region: r, draft: gym)
        case .move(let r):
            let parts = game.gymBuild?.builtParts ?? []
            game.moveLeagueCareer(to: r, draft: gym, packed: packed ?? parts.first)
        case .edit(let r): game.updateGym(region: r, draft: gym)
        }
        (onDone ?? onCancel)()
    }
}

// MARK: - Rooms

/// The backdrop of your room at `rank`: the gym's place, the Elite Four room in your
/// type's color, or the Champion's room with a gold glow.
struct LeagueRoomBackdrop: View {
    let rank: LeagueRank
    let room: Int
    let color: Color

    var body: some View {
        let art = Self.art(rank: rank, room: room)
        switch rank {
        case .gymLeader: ArtBackdrop(art: art, base: color)
        case .eliteFour: ArtBackdrop(art: art, base: color, tint: color)
        case .champion: ArtBackdrop(art: art, base: PokeUI.gold, tint: PokeUI.gold)
        }
    }

    /// The room's background (Showdown art path).
    nonisolated static func art(rank: LeagueRank, room: Int) -> String {
        switch rank {
        case .gymLeader: (GymLook(rawValue: room) ?? .city).art
        case .eliteFour: (EliteRoomLook(rawValue: room) ?? .arena).art
        case .champion: (ChampionRoomLook(rawValue: room) ?? .skyPillar).art
        }
    }
}

/// A plain wall and floor, shown until the art is on disk (and offline).
private struct RoomBase: View {
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            ZStack(alignment: .topLeading) {
                PokeUI.panel
                color.opacity(0.10)
                Rectangle().fill(PokeUI.panelAlt).frame(height: h * 0.32).offset(y: h * 0.68)
                Rectangle().fill(PokeUI.keyline.opacity(0.7)).frame(height: 1).offset(y: h * 0.68)
            }
        }
    }
}

/// A room's background art (downloaded the first time), optionally washed in a
/// color, darkened at the top and bottom so the name and chips stay readable.
struct ArtBackdrop: View {
    let art: String
    var base: Color = PokeUI.blue
    var tint: Color?
    @State private var loaded: String?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                RoomBase(color: base)
                if let path = loaded ?? GymBackdropArt.cachedPath(art), let image = GymBackdropImages.image(at: path) {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.medium)
                        .aspectRatio(contentMode: .fill)
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
                        .clipped()
                    if let tint {
                        tint.opacity(0.2).blendMode(.color)
                        RadialGradient(colors: [tint.opacity(0.22), .clear], center: UnitPoint(x: 0.5, y: 0.55),
                                       startRadius: 4, endRadius: geo.size.width * 0.6)
                    }
                }
                LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.3))
                LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: UnitPoint(x: 0.5, y: 0.72), endPoint: .bottom)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .allowsHitTesting(false)
        .task(id: art) {
            guard GymBackdropArt.cachedPath(art) == nil else { return }
            loaded = await GymBackdropArt.ensure(art)
        }
    }
}
