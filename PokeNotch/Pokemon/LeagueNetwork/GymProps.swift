//
//  GymProps.swift
//  PokeNotch
//
//  Everything you've built, standing in your gym's scene. You and your Pokémon are
//  what the scene is about, so all of it keeps to one line at the back of the room:
//  small, a little faded, and never in front of anyone. What you hid on the Decor
//  page isn't drawn. Drawn once; only the crowd moves, a few times a minute.
//

import SwiftUI

/// Where the back of the room is.
enum GymBack {
    /// The floor line everything stands on, from the bottom of the scene.
    static let line: CGFloat = 33
    /// Points per pixel of equipment (a crisp 2 screen pixels each).
    static let scale: CGFloat = 1
    /// People back there are this tall next to you.
    static let people: CGFloat = 0.5
    /// The garden's corner.
    static let gardenX: CGFloat = 23
}

/// Behind everyone who walks around.
struct GymBackProps: View {
    let build: GymBuild
    let type: String
    let region: GymRegion
    let reputation: Int
    /// You've won the World Championship (and didn't hide its trophy).
    var trophy = false
    /// How tall a person is in this scene.
    let personHeight: CGFloat
    let size: CGSize
    /// The scene's clock step (gym trainers look around on it).
    let tick: Int64

    var body: some View {
        let floor = build.shown(.floor)
        ZStack(alignment: .topLeading) {
            if !floor.isDisjoint(with: [1, 2]) {
                GymCourt(lines: floor.contains(1), fill: floor.contains(2), color: TypeArt.color(type))
                    .frame(width: size.width, height: size.height)
            }
            if floor.contains(3) { GymLights().frame(width: size.width, height: size.height) }
            // Farther away: less color, less light.
            back.saturation(0.72).brightness(-0.07).opacity(0.94)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private var back: some View {
        let tint = TypeArt.hex(type)
        let training = build.shown(.training), crew = build.shown(.crew), garden = build.shown(.garden).max() ?? 0
        return ZStack(alignment: .topLeading) {
            if let stands = build.shown(.stands).max() {
                GymStands(level: stands, reputation: build.statue ? 100 : reputation, seed: region.rawValue.count,
                          color: TypeArt.color(type))
                    .frame(width: size.width, height: size.height - GymBack.line - 2)
                    // The farthest away of all: never a wall of colors.
                    .saturation(0.6).opacity(0.62)
            }
            if garden > 0 { standing(GymArt.icon(.garden, level: garden), x: GymBack.gardenX, tint: tint) }
            if training.contains(1) { standing(GymArt.bag, x: 52, tint: tint) }
            if training.contains(3) { standing(GymArt.machine, x: 70, tint: tint) }
            if training.contains(2) { standing(GymArt.weights, x: 92, tint: tint) }
            if build.showsStatue {
                VStack(spacing: -1.5) {
                    GoldenStatue(species: GymStatue.species(region), height: 28, maxWidth: 38)
                    PixelArtView(art: GymArt.pedestal, tint: tint, scale: 0.75)
                }
                .frame(width: 60, height: 60, alignment: .bottom)
                .position(x: size.width * 0.47, y: size.height - GymBack.line + 2 - 30)
                .help("The \(GymStatue.name(region))")
            }
            if trophy {
                standing(GymArt.trophy, x: size.width * 0.56, tint: tint)
                    .help("The World Championship trophy")
            }
            let trainers = GymArt.crew(type: type)
            ForEach(crew.sorted(), id: \.self) { level in
                let i = level - 1, height = personHeight * GymBack.people
                let right = Wander.unit(71 + i * 13, tick / 2, salt: 3) < 0.5
                TrainerSprite(id: trainers[i], flipped: right, figureHeight: height)
                    .help("Your gym trainer")
                    .frame(width: 40, height: height, alignment: .bottom)
                    .position(x: size.width * [0.63, 0.71, 0.79][i], y: size.height - GymBack.line + 2 - height / 2)
            }
            switch build.shown(.healing).max() {
            case 1: standing(GymArt.firstAid, x: size.width - 24, tint: tint)
            case 2: standing(GymArt.healer, x: size.width - 24, tint: tint)
            case 3: standing(GymArt.clinic, x: size.width - 24, tint: tint)
            default: EmptyView()
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// A piece of equipment, standing at the back of the room.
    private func standing(_ art: PixelArt, x: CGFloat, tint: UInt32) -> some View {
        PixelArtView(art: art, tint: tint, scale: GymBack.scale)
            .position(x: x, y: size.height - GymBack.line - CGFloat(art.height) * GymBack.scale / 2)
    }
}

/// The garden's ready candy, waiting in its corner (above everyone, so you can
/// always pick it, even with the plants hidden).
struct GymCandy: View {
    let size: CGSize
    let ready: Int
    let onPick: () -> Void

    var body: some View {
        if ready > 0 {
            Button(action: onPick) {
                LoopingPhase(period: 1.4) { p in
                    CandyIcon(size: 12).offset(y: -2 * p)
                }
                .padding(4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Pick \(ready) candy from your garden")
            .position(x: GymBack.gardenX, y: size.height - GymBack.line - 21)
        }
    }
}

// MARK: - Pieces

/// Rows of seats and who came to watch: fuller with a better reputation.
private struct GymStands: View {
    let level: Int
    let reputation: Int
    let seed: Int
    let color: Color

    private static let shirts: [Color] = [0xE5432D, 0x3D9BE9, 0xF0C04A, 0x4CC764, 0xB77CF0, 0xF27BA8, 0xE88A35, 0xE4E9F0]
        .map { Color(hex: UInt($0)) }
    private static let skins: [Color] = [0xF3CBA4, 0xD9A377, 0x9C6B46].map { Color(hex: UInt($0)) }
    private static let hairs: [Color] = [0x2A2320, 0x6B4526, 0xC9A04E, 0x10141E].map { Color(hex: UInt($0)) }

    var body: some View {
        // A cheer here and there, a couple of times a second at most.
        TimelineView(.periodic(from: .now, by: 0.8)) { timeline in
            let beat = Int64(timeline.date.timeIntervalSince1970 / 0.8)
            Canvas(rendersAsynchronously: false) { context, size in
                draw(&context, size, beat: beat)
            }
        }
        .accessibilityHidden(true)
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize, beat: Int64) {
        let rowHeight: CGFloat = 6.5, seatWidth: CGFloat = 5.5
        let rows = level
        let fill = 0.25 + 0.75 * Double(reputation) / 100
        // One row of benches covers the sides; the bigger stands run wall to wall.
        let sections: [ClosedRange<CGFloat>] = level == 1
            ? [6...(size.width * 0.36), (size.width * 0.64)...(size.width - 6)] : [0...size.width]
        let wood = level == 1 ? Color(hex: 0x9C6B3C) : Color(hex: 0x46536B)
        let woodDark = level == 1 ? Color(hex: 0x6B4526) : Color(hex: 0x2B3548)
        for row in stride(from: rows - 1, through: 0, by: -1) {
            let base = size.height - CGFloat(row) * rowHeight
            for (s, section) in sections.enumerated() {
                let width = section.upperBound - section.lowerBound
                let count = Int((width - 3) / seatWidth)
                for i in 0..<count {
                    let n = seed * 1_000 + s * 331 + row * 97 + i
                    guard Wander.unit(n, 0, salt: 21) < fill else { continue }
                    let cheer = Wander.unit(n, beat, salt: 22) < 0.05 ? 1.0 : 0
                    let x = section.lowerBound + 2 + CGFloat(i) * seatWidth + (row.isMultiple(of: 2) ? 0 : 1.5)
                    let y = base - 3 - CGFloat(cheer)
                    func pick(_ list: [Color], _ salt: UInt64) -> Color { list[Int(Wander.unit(n, 0, salt: salt) * Double(list.count))] }
                    func rect(_ dx: CGFloat, _ dy: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: Color) {
                        context.fill(Path(CGRect(x: x + dx, y: y + dy, width: w, height: h)), with: .color(c))
                    }
                    rect(0, -1, 4, 4, pick(Self.shirts, 23))
                    rect(0.5, -3.5, 3, 2.5, pick(Self.skins, 24))
                    rect(0.5, -4, 3, 1.5, pick(Self.hairs, 25))
                }
                let bench = CGRect(x: section.lowerBound, y: base - 2, width: width, height: row == 0 ? 5 : rowHeight)
                context.fill(Path(bench), with: .color(woodDark))
                context.fill(Path(CGRect(x: bench.minX, y: bench.minY, width: bench.width, height: 1)), with: .color(wood))
            }
        }
        guard level >= 3 else { return }
        // The grandstand's pennants, in your gym's color.
        let y = size.height - CGFloat(rows) * rowHeight - 5
        context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 0.5)), with: .color(.white.opacity(0.5)))
        var x: CGFloat = 4
        var i = 0
        while x < size.width - 5 {
            var flag = Path()
            flag.move(to: CGPoint(x: x, y: y))
            flag.addLine(to: CGPoint(x: x + 5, y: y))
            flag.addLine(to: CGPoint(x: x + 2.5, y: y + 4))
            flag.closeSubpath()
            context.fill(flag, with: .color(i.isMultiple(of: 2) ? color : .white.opacity(0.8)))
            x += 9
            i += 1
        }
    }
}

/// The battle court painted on the floor.
private struct GymCourt: View {
    let lines: Bool
    let fill: Bool
    let color: Color

    var body: some View {
        Canvas { context, size in
            let top = size.height - GymBack.line + 4, bottom = size.height + 1
            func corner(_ t: CGFloat, _ side: CGFloat, inset: CGFloat = 0) -> CGPoint {
                let half = size.width * (0.35 + 0.13 * t) - inset
                return CGPoint(x: size.width / 2 + side * half, y: top + (bottom - top) * t)
            }
            func outline(inset: CGFloat) -> Path {
                var p = Path()
                p.move(to: corner(0.04, -1, inset: inset))
                p.addLine(to: corner(0.04, 1, inset: inset))
                p.addLine(to: corner(0.96, 1, inset: inset))
                p.addLine(to: corner(0.96, -1, inset: inset))
                p.closeSubpath()
                return p
            }
            if fill { context.fill(outline(inset: 0), with: .color(color.opacity(0.34))) }
            guard lines else { return }
            let line = GraphicsContext.Shading.color(.white.opacity(0.5))
            context.stroke(outline(inset: 0), with: line, lineWidth: 1)
            var middle = Path()
            middle.move(to: CGPoint(x: size.width / 2, y: top + 1))
            middle.addLine(to: CGPoint(x: size.width / 2, y: bottom - 1))
            context.stroke(middle, with: line, lineWidth: 1)
            let ball = CGRect(x: size.width / 2 - 24, y: (top + bottom) / 2 - 6, width: 48, height: 12)
            context.stroke(Path(ellipseIn: ball), with: line, lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}

/// Stage lights from above.
private struct GymLights: View {
    var body: some View {
        Canvas { context, size in
            for (x, lean) in [(0.16, 0.16), (0.84, -0.16)] {
                var beam = Path()
                let from = size.width * x, to = size.width * (x + lean)
                beam.move(to: CGPoint(x: from - 3, y: -4))
                beam.addLine(to: CGPoint(x: from + 3, y: -4))
                beam.addLine(to: CGPoint(x: to + 34, y: size.height))
                beam.addLine(to: CGPoint(x: to - 34, y: size.height))
                beam.closeSubpath()
                context.fill(beam, with: .linearGradient(Gradient(colors: [.white.opacity(0.2), .white.opacity(0.01)]),
                                                         startPoint: CGPoint(x: from, y: 0), endPoint: CGPoint(x: to, y: size.height)))
            }
        }
        .accessibilityHidden(true)
    }
}
