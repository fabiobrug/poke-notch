//
//  LeagueGymForm.swift
//  PokeNotch
//
//  Founding, moving and editing your gym: its name, type, badge (shape, name,
//  color) and your room; then you as its Leader (your title and battle lines).
//  Plus the flat backdrops of every room: 12 gyms, 3 Elite Four rooms (in your
//  type's colors) and 3 Champion rooms.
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
    @State private var loaded = false

    /// `aboutYou` opens on the second page (your title and lines).
    init(mode: Mode, aboutYou: Bool = false, onCancel: @escaping () -> Void, onDone: (() -> Void)? = nil) {
        self.mode = mode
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
                      ace: previewAce, gymLevel: 1)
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
                stepper { typeIndex = (typeIndex + $0 + types.count) % types.count } content: {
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
                Text(roomName.uppercased()).font(.poke(9.5)).foregroundStyle(PokeUI.text).frame(width: 80)
            }
            Text(rank == .gymLeader ? "\(roomCount) gyms" : "\(rank.title) room")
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
                .font(.poke(9.5)).foregroundStyle(PokeUI.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack {
                Button("Back") { confirming = false }.buttonStyle(.gameSecondary(PokeGameColors.run, compact: true))
                Spacer()
                Button("Move") { submit() }.buttonStyle(.game(PokeGameColors.fight, compact: true))
            }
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

    private var previewAce: OwnedPokemon? {
        switch mode {
        case .edit: game.leagueAce(region)
        case .found, .move:
            // Your current ace if it fits the new type, else your strongest of that type.
            game.leagueCareer.flatMap { game.leagueAce($0) }.flatMap { $0.types.contains(type) ? $0 : nil }
                ?? game.allOwned().filter { $0.types.contains(type) }.max { $0.level < $1.level }
        }
    }

    private var hint: String {
        let owned = game.allOwned().filter { $0.types.contains(type) }.count
        let replaced = LeagueHierarchy.replacedLeader(region: region, type: type)?.name ?? ""
        return "\(owned) owned · takes \(replaced)'s gym"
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
        case .gymLeader: (GymLook(rawValue: draft.look) ?? .arena).name
        case .eliteFour: (EliteRoomLook(rawValue: draft.eliteLook) ?? .chamber).name
        case .champion: (ChampionRoomLook(rawValue: draft.championLook) ?? .throne).name
        }
    }

    private func stepRoom(_ delta: Int) {
        let n = roomCount
        switch rank {
        case .gymLeader: draft.look = (draft.look + delta + n) % n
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
            return
        }
        // A first gym: suggest the type you own the most of.
        let counts = Dictionary(grouping: game.allOwned().flatMap(\.types), by: { $0 }).mapValues(\.count)
        if let best = counts.max(by: { $0.value < $1.value })?.key, let i = types.firstIndex(of: best) { typeIndex = i }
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
        case .move(let r): game.moveLeagueCareer(to: r, draft: gym)
        case .edit(let r): game.updateGym(region: r, draft: gym)
        }
        (onDone ?? onCancel)()
    }
}

// MARK: - Rooms

/// The backdrop of your room at `rank` (decorative only).
struct LeagueRoomBackdrop: View {
    let rank: LeagueRank
    let room: Int
    let color: Color

    var body: some View {
        switch rank {
        case .gymLeader: GymLookBackdrop(look: GymLook(rawValue: room) ?? .arena, color: color)
        case .eliteFour: EliteRoomBackdrop(look: EliteRoomLook(rawValue: room) ?? .chamber, color: color)
        case .champion: ChampionRoomBackdrop(look: ChampionRoomLook(rawValue: room) ?? .throne)
        }
    }
}

/// A back wall and a floor line, shared by every room.
private struct RoomBase: View {
    let color: Color
    var floor: Color = PokeUI.panelAlt

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            ZStack(alignment: .topLeading) {
                PokeUI.panel
                color.opacity(0.10)
                Rectangle().fill(floor).frame(height: h * 0.32).offset(y: h * 0.68)
                Rectangle().fill(PokeUI.keyline.opacity(0.7)).frame(height: 1).offset(y: h * 0.68)
            }
        }
    }
}

private func triangle(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint) -> Path {
    Path { p in p.move(to: a); p.addLine(to: b); p.addLine(to: c); p.closeSubpath() }
}

/// The twelve gyms.
struct GymLookBackdrop: View {
    let look: GymLook
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .topLeading) {
                RoomBase(color: color)
                switch look {
                case .arena:
                    Ellipse().strokeBorder(color.opacity(0.35), lineWidth: 1.5)
                        .frame(width: w * 0.7, height: h * 0.14).offset(x: w * 0.15, y: h * 0.76)
                case .cavern:
                    Path { p in
                        p.move(to: .zero)
                        var x: CGFloat = 0
                        var down = true
                        while x < w { x += 14; p.addLine(to: CGPoint(x: x, y: down ? 16 : 6)); down.toggle() }
                        p.addLine(to: CGPoint(x: w, y: 0))
                        p.closeSubpath()
                    }
                    .fill(PokeUI.ink.opacity(0.45))
                case .shrine:
                    Rectangle().fill(color.opacity(0.35)).frame(width: w * 0.8, height: 5).offset(x: w * 0.1, y: h * 0.18)
                    Rectangle().fill(color.opacity(0.25)).frame(width: 6, height: h * 0.5).offset(x: w * 0.2, y: h * 0.18)
                    Rectangle().fill(color.opacity(0.25)).frame(width: 6, height: h * 0.5).offset(x: w * 0.78, y: h * 0.18)
                case .tower:
                    ForEach(0..<5, id: \.self) { i in
                        Rectangle().fill(color.opacity(0.16)).frame(width: 8, height: h * 0.4)
                            .offset(x: w * 0.12 + CGFloat(i) * w * 0.18, y: h * 0.14)
                    }
                case .garden:
                    ForEach(0..<7, id: \.self) { i in
                        Circle().fill(PokeUI.green.opacity(0.18)).frame(width: 30, height: 30)
                            .offset(x: CGFloat(i) * w / 6 - 15, y: h * 0.56)
                    }
                case .harbor:
                    ForEach(0..<3, id: \.self) { i in
                        Rectangle().fill(PokeUI.blue.opacity(0.18)).frame(height: 2)
                            .offset(y: h * 0.78 + CGFloat(i) * 7)
                    }
                case .frozen:
                    Rectangle().fill(Color(hex: 0xBFE6FF).opacity(0.14)).frame(height: h * 0.32).offset(y: h * 0.68)
                    ForEach(0..<4, id: \.self) { i in
                        Rectangle().fill(Color.white.opacity(0.12)).frame(width: 22, height: 2)
                            .rotationEffect(.degrees(-20))
                            .offset(x: w * 0.1 + CGFloat(i) * w * 0.23, y: h * 0.8 + CGFloat(i % 2) * 8)
                    }
                    ForEach(0..<9, id: \.self) { i in
                        let x = CGFloat(i) * w / 8
                        triangle(CGPoint(x: x - 5, y: 0), CGPoint(x: x + 5, y: 0), CGPoint(x: x, y: i.isMultiple(of: 2) ? 16 : 10))
                            .fill(Color(hex: 0xD8F1FF).opacity(0.35))
                    }
                case .shadow:
                    PokeUI.ink.opacity(0.5)
                    Ellipse().fill(Color(hex: 0xB89CFF).opacity(0.10))
                        .frame(width: w * 0.62, height: h * 0.2).offset(x: w * 0.19, y: h * 0.73)
                    ForEach(0..<3, id: \.self) { i in
                        Circle().fill(Color(hex: 0xB89CFF).opacity(0.35)).frame(width: 4, height: 4)
                            .offset(x: w * (0.18 + CGFloat(i) * 0.3), y: h * (0.2 + CGFloat(i % 2) * 0.12))
                    }
                case .pool:
                    Rectangle().fill(PokeUI.blue.opacity(0.22)).frame(height: h * 0.32).offset(y: h * 0.68)
                    Rectangle().fill(PokeUI.panelAlt).frame(width: w * 0.36, height: h * 0.1).offset(x: w * 0.32, y: h * 0.74)
                    ForEach(0..<4, id: \.self) { i in
                        Capsule().fill(Color.white.opacity(0.14)).frame(width: 18, height: 2)
                            .offset(x: i < 2 ? w * 0.06 + CGFloat(i) * 22 : w * 0.72 + CGFloat(i - 2) * 22,
                                    y: h * 0.86 + CGFloat(i % 2) * 6)
                    }
                case .gears:
                    ForEach(0..<3, id: \.self) { i in
                        let size: CGFloat = [44, 30, 36][i]
                        ZStack {
                            Circle().strokeBorder(color.opacity(0.28), style: StrokeStyle(lineWidth: 6, dash: [4, 3]))
                            Circle().strokeBorder(color.opacity(0.22), lineWidth: 2).padding(size * 0.3)
                        }
                        .frame(width: size, height: size)
                        .offset(x: [w * 0.08, w * 0.32, w * 0.7][i], y: [h * 0.14, h * 0.36, h * 0.12][i])
                    }
                case .volcano:
                    LinearGradient(colors: [.clear, Color(hex: 0xFF6A2B).opacity(0.22)], startPoint: .top, endPoint: .bottom)
                        .frame(height: h * 0.68)
                    Rectangle().fill(Color(hex: 0xFF7A2B).opacity(0.3)).frame(height: 4).offset(y: h * 0.9)
                    triangle(CGPoint(x: 0, y: h * 0.68), CGPoint(x: w * 0.16, y: h * 0.4), CGPoint(x: w * 0.3, y: h * 0.68))
                        .fill(PokeUI.ink.opacity(0.4))
                    triangle(CGPoint(x: w * 0.72, y: h * 0.68), CGPoint(x: w * 0.88, y: h * 0.46), CGPoint(x: w, y: h * 0.68))
                        .fill(PokeUI.ink.opacity(0.4))
                case .library:
                    ForEach(0..<2, id: \.self) { shelf in
                        Rectangle().fill(PokeUI.keyline.opacity(0.6)).frame(height: 2)
                            .offset(y: h * (0.32 + CGFloat(shelf) * 0.2))
                        ForEach(0..<18, id: \.self) { i in
                            let tall = [0.13, 0.16, 0.11, 0.15, 0.12][(i + shelf * 2) % 5]
                            Rectangle().fill((i % 3 == 0 ? color : PokeUI.cell).opacity(0.35))
                                .frame(width: w * 0.04, height: h * tall)
                                .offset(x: w * 0.06 + CGFloat(i) * w * 0.049, y: h * (0.32 + CGFloat(shelf) * 0.2) - h * tall)
                        }
                    }
                }
            }
            .frame(width: w, height: h)
        }
        .allowsHitTesting(false)
    }
}

/// The Elite Four rooms, in your type's colors.
struct EliteRoomBackdrop: View {
    let look: EliteRoomLook
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .topLeading) {
                RoomBase(color: color, floor: PokeUI.panelAlt)
                color.opacity(0.06)
                switch look {
                case .chamber:
                    ForEach([0.1, 0.82], id: \.self) { x in
                        Rectangle().fill(color.opacity(0.22)).frame(width: w * 0.08, height: h * 0.6).offset(x: w * x, y: h * 0.08)
                        Rectangle().fill(color.opacity(0.4)).frame(width: w * 0.12, height: 5).offset(x: w * (x - 0.02), y: h * 0.08)
                    }
                    triangle(CGPoint(x: w * 0.4, y: h * 0.68), CGPoint(x: w * 0.6, y: h * 0.68), CGPoint(x: w * 0.7, y: h))
                        .fill(color.opacity(0.3))
                    triangle(CGPoint(x: w * 0.4, y: h * 0.68), CGPoint(x: w * 0.3, y: h), CGPoint(x: w * 0.7, y: h))
                        .fill(color.opacity(0.3))
                case .sanctum:
                    RadialGradient(colors: [color.opacity(0.25), .clear], center: .init(x: 0.5, y: 0.45),
                                   startRadius: 2, endRadius: w * 0.45)
                    Ellipse().strokeBorder(color.opacity(0.5), lineWidth: 1.5)
                        .frame(width: w * 0.74, height: h * 0.2).offset(x: w * 0.13, y: h * 0.72)
                    Ellipse().strokeBorder(color.opacity(0.3), lineWidth: 1)
                        .frame(width: w * 0.5, height: h * 0.12).offset(x: w * 0.25, y: h * 0.76)
                    ForEach([0.08, 0.2, 0.76, 0.88], id: \.self) { x in
                        Rectangle().fill(PokeUI.frame.opacity(0.35)).frame(width: 3, height: 10).offset(x: w * x, y: h * 0.58)
                        Circle().fill(PokeUI.gold.opacity(0.7)).frame(width: 3, height: 3).offset(x: w * x, y: h * 0.58 - 4)
                    }
                case .gallery:
                    ForEach(0..<4, id: \.self) { i in
                        let x = w * (0.1 + CGFloat(i) * 0.22)
                        Path { p in
                            p.move(to: CGPoint(x: x, y: 0))
                            p.addLine(to: CGPoint(x: x + w * 0.12, y: 0))
                            p.addLine(to: CGPoint(x: x + w * 0.12, y: h * 0.42))
                            p.addLine(to: CGPoint(x: x + w * 0.06, y: h * 0.36))
                            p.addLine(to: CGPoint(x: x, y: h * 0.42))
                            p.closeSubpath()
                        }
                        .fill(color.opacity(i.isMultiple(of: 2) ? 0.32 : 0.2))
                    }
                }
            }
            .frame(width: w, height: h)
        }
        .allowsHitTesting(false)
    }
}

/// The Champion's rooms.
struct ChampionRoomBackdrop: View {
    let look: ChampionRoomLook

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let gold = PokeUI.gold
            ZStack(alignment: .topLeading) {
                RoomBase(color: gold, floor: Color(hex: 0x2A2238))
                switch look {
                case .throne:
                    triangle(CGPoint(x: w * 0.42, y: h * 0.68), CGPoint(x: w * 0.58, y: h * 0.68), CGPoint(x: w * 0.7, y: h))
                        .fill(PokeUI.red.opacity(0.35))
                    triangle(CGPoint(x: w * 0.42, y: h * 0.68), CGPoint(x: w * 0.3, y: h), CGPoint(x: w * 0.7, y: h))
                        .fill(PokeUI.red.opacity(0.35))
                    ForEach(0..<3, id: \.self) { i in
                        Rectangle().fill(gold.opacity(0.18 + Double(i) * 0.06))
                            .frame(width: w * (0.5 - CGFloat(i) * 0.12), height: 5)
                            .offset(x: w * (0.25 + CGFloat(i) * 0.06), y: h * (0.64 - CGFloat(i) * 0.05))
                    }
                    RoundedRectangle(cornerRadius: 6).fill(gold.opacity(0.22))
                        .frame(width: w * 0.16, height: h * 0.3).offset(x: w * 0.42, y: h * 0.22)
                case .skyhall:
                    UnevenRoundedRectangle(topLeadingRadius: w * 0.2, topTrailingRadius: w * 0.2)
                        .fill(LinearGradient(colors: [Color(hex: 0x16204A), Color(hex: 0x3A3F7A)], startPoint: .top, endPoint: .bottom))
                        .frame(width: w * 0.4, height: h * 0.48).offset(x: w * 0.3, y: h * 0.2)
                    ForEach(0..<9, id: \.self) { i in
                        Circle().fill(Color.white.opacity(0.7)).frame(width: 2, height: 2)
                            .offset(x: w * (0.33 + CGFloat((i * 37) % 33) / 100), y: h * (0.26 + CGFloat((i * 53) % 36) / 100))
                    }
                    UnevenRoundedRectangle(topLeadingRadius: w * 0.2, topTrailingRadius: w * 0.2)
                        .strokeBorder(gold.opacity(0.5), lineWidth: 1.5)
                        .frame(width: w * 0.4, height: h * 0.48).offset(x: w * 0.3, y: h * 0.2)
                case .hallOfFame:
                    ForEach(0..<2, id: \.self) { row in
                        ForEach(0..<5, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 2).strokeBorder(gold.opacity(0.45), lineWidth: 1.5)
                                .background(RoundedRectangle(cornerRadius: 2).fill(gold.opacity(0.08)))
                                .frame(width: w * 0.13, height: h * 0.15)
                                .offset(x: w * (0.06 + CGFloat(i) * 0.18), y: h * (0.22 + CGFloat(row) * 0.22))
                        }
                    }
                }
            }
            .frame(width: w, height: h)
        }
        .allowsHitTesting(false)
    }
}
