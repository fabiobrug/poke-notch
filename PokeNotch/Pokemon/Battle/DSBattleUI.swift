//
//  DSBattleUI.swift
//  PokeNotch
//
//  The pieces that make a battle look like the DS games (Gen 4/5) instead of an
//  app panel: a real battle background (Pokémon Showdown's pixel-art scenes, the
//  same art as the League rooms), your Pokémon seen from BEHIND (PokéAPI back
//  sprites), ground bases under both fighters, the games' light HP boxes (dark
//  text, the "HP" tag, a green → yellow → red bar, EXP in blue) and the white
//  battle text box. Used by the trainer battle screen and the Raid arena.
//

import AppKit
import SwiftUI

// MARK: - Colors

enum DSBattleColors {
    /// HP box: light plate, slate outline.
    static let boxTop = Color(hex: 0xF8F8F0)
    static let boxBottom = Color(hex: 0xDCDCD0)
    static let outline = Color(hex: 0x384050)
    /// Dark text with the soft grey shadow the DS draws under it.
    static let text = Color(hex: 0x404048)
    static let textShadow = Color(hex: 0xC8C8C0)
    static let hpTag = Color(hex: 0xF8B030)
    static let track = Color(hex: 0x384048)
    static let hpGreen = Color(hex: 0x58D868)
    static let hpYellow = Color(hex: 0xF8D030)
    static let hpRed = Color(hex: 0xF05838)
    static let exp = Color(hex: 0x40A8F8)
    /// The white text box's inner rule.
    static let rule = Color(hex: 0x98A8C0)

    static func hp(_ fraction: Double) -> Color {
        fraction > 0.5 ? hpGreen : (fraction > 0.2 ? hpYellow : hpRed)
    }
}

/// The white battle text box: white fill, slate outer frame, a thin blue-grey rule inside.
struct DSMessageFrame: View {
    var body: some View {
        let outer = RoundedRectangle(cornerRadius: 7, style: .continuous)
        ZStack {
            outer.fill(LinearGradient(colors: [Color.white, Color(hex: 0xF0F0EC)], startPoint: .top, endPoint: .bottom))
            outer.inset(by: 3.5).strokeBorder(DSBattleColors.rule, lineWidth: 1.5)
            outer.strokeBorder(DSBattleColors.outline, lineWidth: 2.5)
        }
    }
}

// MARK: - Back sprites

/// Your Pokémon from behind, like the DS games: PokéAPI's back sprites
/// (sprites/pokemon/back/{id}.png, shiny under back/shiny/), downloaded once into
/// Sprites/back/. Newer Pokémon have none: a ".missing" marker remembers the 404
/// and the battle falls back to the front sprite, mirrored.
nonisolated enum BackSpriteArt {
    static let remoteBase = "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/back/"

    static var directory: URL { AppPaths.sprites.appendingPathComponent("back", isDirectory: true) }

    /// The Pokémon id and shininess behind a front sprite path (".../normal/25.png",
    /// ".../shiny/10034.png"); nil for anything else.
    static func key(forFrontPath path: String?) -> (id: Int, shiny: Bool)? {
        guard let path else { return nil }
        let url = URL(fileURLWithPath: path)
        guard url.pathExtension == "png", let id = Int(url.deletingPathExtension().lastPathComponent), id > 0 else { return nil }
        let folder = url.deletingLastPathComponent().lastPathComponent
        guard folder == "normal" || folder == "shiny" else { return nil }
        return (id, folder == "shiny")
    }

    static func path(_ id: Int, shiny: Bool) -> String {
        directory.appendingPathComponent(shiny ? "shiny-\(id).png" : "\(id).png").path
    }

    private static func missingMarker(_ id: Int, shiny: Bool) -> String { path(id, shiny: shiny) + ".missing" }

    static func cachedPath(_ id: Int, shiny: Bool) -> String? {
        let p = path(id, shiny: shiny)
        return FileManager.default.fileExists(atPath: p) ? p : nil
    }

    /// The back sprite on disk, downloading it the first time (nil = there is none).
    static func ensure(_ id: Int, shiny: Bool) async -> String? {
        if let cached = cachedPath(id, shiny: shiny) { return cached }
        if FileManager.default.fileExists(atPath: missingMarker(id, shiny: shiny)) { return nil }
        guard let url = URL(string: remoteBase + (shiny ? "shiny/" : "") + "\(id).png"),
              let (data, response) = try? await URLSession.shared.data(from: url) else { return nil }
        AppPaths.ensureDirectory(directory)
        let status = (response as? HTTPURLResponse)?.statusCode
        guard status == 200, NSImage(data: data) != nil else {
            if status == 404 { FileManager.default.createFile(atPath: missingMarker(id, shiny: shiny), contents: Data()) }
            return nil
        }
        try? data.write(to: URL(fileURLWithPath: path(id, shiny: shiny)), options: .atomic)
        return cachedPath(id, shiny: shiny)
    }
}

/// A fighter's sprite: from behind when `back` (yours), else from the front. Drawn
/// to scale when `visibleHeight` is known (RealSize), else at `size`.
struct BattleSprite: View {
    let frontPath: String?
    var back = false
    let size: CGFloat
    var visibleHeight: CGFloat?
    var maxWidth: CGFloat?

    @State private var backPath: String?

    var body: some View {
        let key = BackSpriteArt.key(forFrontPath: frontPath)
        let backSprite = back ? (backPath ?? key.flatMap { BackSpriteArt.cachedPath($0.id, shiny: $0.shiny) }) : nil
        let path = backSprite ?? frontPath
        // No back sprite: the front one, mirrored to face the opponent.
        let mirrored = back && backSprite == nil
        Group {
            if let visibleHeight {
                HeightSprite(path: path, height: visibleHeight, maxWidth: maxWidth ?? size * 1.8, flipped: mirrored)
                    .frame(width: maxWidth ?? size * 1.8, height: size, alignment: .bottom)
            } else {
                SpriteImage(path: path, size: size, grounded: true)
                    .scaleEffect(x: mirrored ? -1 : 1, y: 1)
            }
        }
        .task(id: back ? frontPath : nil) {
            guard back, let key, BackSpriteArt.cachedPath(key.id, shiny: key.shiny) == nil else { return }
            backPath = await BackSpriteArt.ensure(key.id, shiny: key.shiny)
        }
    }
}

// MARK: - Scenery

/// Which battle background a fight gets: the League's rooms for the Elite Four and
/// the Champion, else the place that fits the opponent's type (fire → volcano…).
enum BattleScenery {
    static func art(forType type: String?) -> String {
        GymLook.suggested(for: type ?? "normal").art
    }

    @MainActor
    static func art(for session: BattleSession) -> String {
        if session.isChampion { return ChampionRoomLook.skyPillar.art }
        if session.isLeague { return EliteRoomLook.arena.art }
        let type = session.gym.type.isEmpty ? session.active(.opponent)?.types.first : session.gym.type
        return art(forType: type)
    }
}

/// A battle background: the pixel-art scene filling the arena, cropped around its
/// horizon (the arena is much wider than the art), with the flat arena under it
/// until the art is on disk.
struct BattleBackdrop: View {
    let art: String
    var fallbackLeft: Color = PokeUI.blue
    var fallbackRight: Color = PokeUI.red
    @State private var loaded: String?

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .top) {
                ArenaBackground(left: fallbackLeft, right: fallbackRight)
                if let path = loaded ?? GymBackdropArt.cachedPath(art), let image = GymBackdropImages.image(at: path) {
                    let scale = max(w / max(1, image.size.width), h / max(1, image.size.height))
                    let ih = image.size.height * scale
                    // Keep the horizon (~40% down the art) in view, never past the edges.
                    let y = min(0, max(h - ih, h * 0.45 - ih * 0.42))
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.none)
                        .frame(width: image.size.width * scale, height: ih)
                        .offset(y: y)
                        .frame(width: w, height: h, alignment: .top)
                }
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .allowsHitTesting(false)
        .task(id: art) {
            guard GymBackdropArt.cachedPath(art) == nil else { return }
            loaded = await GymBackdropArt.ensure(art)
        }
    }
}

/// The patch of ground a fighter stands on: a soft, flat oval like the games' bases.
struct GroundBase: View {
    let width: CGFloat

    var body: some View {
        ZStack {
            Ellipse().fill(Color.black.opacity(0.22))
            Ellipse().fill(Color.black.opacity(0.14)).padding(.horizontal, width * 0.14).padding(.vertical, width * 0.035)
            Ellipse().strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        }
        .frame(width: width, height: width * 0.2)
        .allowsHitTesting(false)
    }
}

// MARK: - HP boxes

/// The DS HP box: a light plate with a slate outline whose far end comes to a
/// point (right for the opponent's top-left box, left for yours bottom-right),
/// the name and level in dark text, the "HP" tag and bar, then whatever the
/// footer adds (HP numbers, EXP, the team's balls).
struct DSHPBox<Header: View, Footer: View>: View {
    enum Side { case opponent, player }
    let side: Side
    let name: String
    let level: Int?
    let hp: Double
    /// HP threshold marks on the bar (a raid's shield and enrage points).
    var marks: [Double] = []
    @ViewBuilder var header: () -> Header
    @ViewBuilder var footer: () -> Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                header()
                Text(name).font(.poke(11)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 2)
                if let level {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text("Lv").font(.poke(8))
                        Text("\(level)").font(.poke(11).monospacedDigit())
                    }
                }
            }
            .foregroundStyle(DSBattleColors.text)
            .shadow(color: DSBattleColors.textShadow, radius: 0, x: 1, y: 1)
            DSHPBar(fraction: hp, marks: marks)
                .frame(height: 8)
            footer()
        }
        .padding(.vertical, 5)
        .padding(.leading, side == .opponent ? 9 : 15)
        .padding(.trailing, side == .opponent ? 15 : 9)
        .background(DSBoxShape(pointsRight: side == .opponent)
            .fill(LinearGradient(colors: [DSBattleColors.boxTop, DSBattleColors.boxBottom], startPoint: .top, endPoint: .bottom)))
        .overlay(DSBoxShape(pointsRight: side == .opponent).stroke(DSBattleColors.outline, lineWidth: 2))
        .overlay(DSBoxShape(pointsRight: side == .opponent).inset(by: 2.5)
            .stroke(Color.white.opacity(0.7), lineWidth: 1))
    }
}

/// The "HP" tag and the bar: green, then yellow under half, red under a fifth.
struct DSHPBar: View {
    let fraction: Double
    var marks: [Double] = []

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            HStack(spacing: 0) {
                Text("HP")
                    .font(.system(size: h * 0.95, weight: .black, design: .rounded))
                    .foregroundStyle(DSBattleColors.hpTag)
                    .padding(.horizontal, 3)
                    .frame(height: h)
                GeometryReader { bar in
                    let inner = bar.size.width
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Color(hex: 0x506058))
                        Rectangle()
                            .fill(LinearGradient(colors: [DSBattleColors.hp(fraction).opacity(0.75), DSBattleColors.hp(fraction)],
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(width: max(0, inner * min(1, max(0, fraction))))
                            .animation(.easeOut(duration: 0.6), value: fraction)
                        ForEach(marks, id: \.self) { mark in
                            Rectangle().fill(Color.white.opacity(0.7)).frame(width: 1).offset(x: inner * mark)
                        }
                    }
                }
                .padding(1.5)
            }
            .background(RoundedRectangle(cornerRadius: 2).fill(DSBattleColors.track))
        }
    }
}

/// The thin blue EXP bar under your HP box.
struct DSExpBar: View {
    let fraction: Double

    var body: some View {
        HStack(spacing: 3) {
            Text("EXP").font(.system(size: 5.5, weight: .black, design: .rounded)).foregroundStyle(DSBattleColors.exp)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color(hex: 0x506058))
                    Rectangle().fill(DSBattleColors.exp).frame(width: geo.size.width * min(1, max(0, fraction)))
                }
                .padding(1)
                .background(RoundedRectangle(cornerRadius: 1.5).fill(DSBattleColors.track))
            }
            .frame(height: 4.5)
        }
    }
}

/// The plate's outline: rounded on the near side, a short point on the far side.
struct DSBoxShape: InsettableShape {
    var pointsRight: Bool
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        let tip = min(9, r.height * 0.3)
        let radius: CGFloat = 5
        var p = Path()
        if pointsRight {
            p.move(to: CGPoint(x: r.minX + radius, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - tip, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
            p.addLine(to: CGPoint(x: r.maxX - tip, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX + radius, y: r.maxY))
            p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - radius), control: CGPoint(x: r.minX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.minY + radius))
            p.addQuadCurve(to: CGPoint(x: r.minX + radius, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        } else {
            p.move(to: CGPoint(x: r.maxX - radius, y: r.minY))
            p.addLine(to: CGPoint(x: r.minX + tip, y: r.minY))
            p.addLine(to: CGPoint(x: r.minX, y: r.midY))
            p.addLine(to: CGPoint(x: r.minX + tip, y: r.maxY))
            p.addLine(to: CGPoint(x: r.maxX - radius, y: r.maxY))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.maxY - radius), control: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY + radius))
            p.addQuadCurve(to: CGPoint(x: r.maxX - radius, y: r.minY), control: CGPoint(x: r.maxX, y: r.minY))
        }
        p.closeSubpath()
        return p
    }

    func inset(by amount: CGFloat) -> DSBoxShape {
        var copy = self
        copy.inset += amount
        return copy
    }
}

/// A raid's difficulty on the light HP box: gold stars, the rest as dark outlines.
struct DSStars: View {
    let stars: Int
    var size: CGFloat = 7

    var body: some View {
        HStack(spacing: 1) {
            ForEach(1...5, id: \.self) { i in
                CardStar()
                    .fill(i <= stars ? Color(hex: 0xF8C030) : Color.clear)
                    .overlay(CardStar().stroke(i <= stars ? Color(hex: 0x906010) : DSBattleColors.text.opacity(0.35), lineWidth: 0.8))
                    .frame(width: size, height: size)
            }
        }
        .help("\(stars)-star raid")
    }
}

/// A row of small Poké Balls: one per team member, dim once it has fainted.
struct DSTeamBalls: View {
    let alive: [Bool]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(alive.enumerated()), id: \.offset) { _, up in
                PokeballView(size: 7).opacity(up ? 1 : 0.3).saturation(up ? 1 : 0)
            }
        }
    }
}

extension GameStore {
    /// Your battlers' progress toward their next level, by battler id (= the
    /// Pokémon's UUID string) — for the EXP bar under your HP box.
    func expFractions(ids: [String]) -> [String: Double] {
        let wanted = Set(ids)
        let levels = LevelService()
        var out: [String: Double] = [:]
        for mon in teamMembers() where wanted.contains(mon.uuid.uuidString) {
            let need = max(1, levels.xpToNext(level: mon.level))
            out[mon.uuid.uuidString] = mon.level >= levels.maxLevel ? 1 : Double(mon.currentXP) / Double(need)
        }
        return out
    }
}
