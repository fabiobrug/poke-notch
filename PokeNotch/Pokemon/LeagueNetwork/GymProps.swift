//
//  GymProps.swift
//  PokeNotch
//
//  Everything you've built, standing in your gym's scene: the court on the floor,
//  the stands and their crowd, equipment, your gym trainers, the golden statue
//  and the garden. Drawn once; only the crowd moves, a few times a minute.
//

import SwiftUI

/// Behind everyone who walks around.
struct GymBackProps: View {
    let build: GymBuild
    let type: String
    let region: GymRegion
    let reputation: Int
    /// How tall a person is in this scene.
    let personHeight: CGFloat
    let size: CGSize
    /// The scene's clock step (gym trainers look around on it).
    let tick: Int64

    /// Points per pixel of equipment: about right beside a person.
    static let scale: CGFloat = 1.5

    var body: some View {
        let tint = TypeArt.hex(type)
        let floor = build.level(.floor), stands = build.level(.stands)
        ZStack(alignment: .topLeading) {
            if stands > 0 {
                GymStands(level: stands, reputation: build.statue ? 100 : reputation, seed: region.rawValue.count,
                          color: TypeArt.color(type))
                    .frame(width: size.width, height: size.height - 28)
            }
            if floor > 0 {
                GymCourt(level: floor, color: TypeArt.color(type))
                    .frame(width: size.width, height: size.height)
            }
            if floor >= 3 { GymLights(color: TypeArt.color(type)).frame(width: size.width, height: size.height) }
            if build.statue {
                VStack(spacing: -2) {
                    GoldenStatue(species: GymStatue.species(region), height: 42, maxWidth: 62)
                    PixelArtView(art: GymArt.pedestal, tint: tint)
                }
                // Tall enough to rise over everyone's heads.
                .position(x: size.width * 0.47, y: size.height - 19 - 30)
                .help("The \(GymStatue.name(region))")
            }
            switch build.level(.training) {
            case 1: standing(GymArt.bag, x: 22, tint: tint)
            case 2:
                standing(GymArt.bag, x: 18, tint: tint)
                standing(GymArt.weights, x: 52, tint: tint)
            case 3...:
                standing(GymArt.machine, x: 46, tint: tint)
                standing(GymArt.bag, x: 18, tint: tint)
                standing(GymArt.weights, x: 78, tint: tint)
            default: EmptyView()
            }
            switch build.level(.healing) {
            case 1: standing(GymArt.firstAid, x: size.width - 22, tint: tint)
            case 2: standing(GymArt.healer, x: size.width - 26, tint: tint)
            case 3...: standing(GymArt.clinic, x: size.width - 34, tint: tint)
            default: EmptyView()
            }
            let crew = Array(GymArt.crew(type: type).prefix(build.level(.crew)))
            // Between the spots everyone strolls around.
            let spots: [CGFloat] = [0.23, 0.77, 0.59]
            ForEach(Array(crew.enumerated()), id: \.offset) { i, id in
                let right = Wander.unit(71 + i * 13, tick / 2, salt: 3) < 0.5
                TrainerSprite(id: id, flipped: right, figureHeight: personHeight)
                    .brightness(-0.06)
                    .help("Your gym trainer")
                    .frame(width: 60, height: personHeight, alignment: .bottom)
                    .position(x: size.width * spots[i], y: size.height - 20 - personHeight / 2)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// A piece of equipment, standing at the back of the room.
    private func standing(_ art: PixelArt, x: CGFloat, tint: UInt32) -> some View {
        PixelArtView(art: art, tint: tint, scale: Self.scale)
            .position(x: x, y: size.height - 19 - CGFloat(art.height) * Self.scale / 2)
    }
}

/// In front of everyone: the candy plants. Ready candy waits in a bubble.
struct GymFrontProps: View {
    let build: GymBuild
    let size: CGSize
    let ready: Int
    let onPick: () -> Void

    var body: some View {
        let level = build.level(.garden)
        if level > 0 {
            let art = GymArt.icon(.garden, level: level)
            let width = CGFloat(art.width) * GymBackProps.scale, height = CGFloat(art.height) * GymBackProps.scale
            ZStack(alignment: .topLeading) {
                PixelArtView(art: art, scale: GymBackProps.scale)
                    .position(x: 7 + width / 2, y: size.height - height / 2 + 2)
                if ready > 0 {
                    Button(action: onPick) {
                        LoopingPhase(period: 1.4) { p in
                            CandyIcon(size: 13).offset(y: -2 * p)
                        }
                        .padding(3)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Pick \(ready) candy from your garden")
                    .position(x: 7 + width / 2, y: size.height - height - 6)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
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
        let rowHeight: CGFloat = 10, seatWidth: CGFloat = 8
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
                let count = Int((width - 4) / seatWidth)
                for i in 0..<count {
                    let n = seed * 1_000 + s * 331 + row * 97 + i
                    guard Wander.unit(n, 0, salt: 21) < fill else { continue }
                    let cheer = Wander.unit(n, beat, salt: 22) < 0.07 ? 2.0 : 0
                    let x = (section.lowerBound + 3 + CGFloat(i) * seatWidth + (row.isMultiple(of: 2) ? 0 : 2)).rounded()
                    let y = base - 5 - CGFloat(cheer)
                    func pick(_ list: [Color], _ salt: UInt64) -> Color { list[Int(Wander.unit(n, 0, salt: salt) * Double(list.count))] }
                    func rect(_ dx: CGFloat, _ dy: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: Color) {
                        context.fill(Path(CGRect(x: x + dx, y: y + dy, width: w, height: h)), with: .color(c))
                    }
                    rect(0, -1, 6, 6, pick(Self.shirts, 23))
                    rect(1, -5, 4, 4, pick(Self.skins, 24))
                    rect(1, -6, 4, 2, pick(Self.hairs, 25))
                    if cheer > 0 {   // arms up
                        rect(-1, -4, 1, 4, pick(Self.skins, 24))
                        rect(6, -4, 1, 4, pick(Self.skins, 24))
                    }
                }
                let bench = CGRect(x: section.lowerBound, y: base - 3, width: width, height: row == 0 ? 8 : rowHeight)
                context.fill(Path(bench), with: .color(woodDark))
                context.fill(Path(CGRect(x: bench.minX, y: bench.minY, width: bench.width, height: 2)), with: .color(wood))
            }
        }
        guard level >= 3 else { return }
        // The grandstand's pennants, in your gym's color.
        let y = size.height - CGFloat(rows) * rowHeight - 9
        context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.white.opacity(0.75)))
        var x: CGFloat = 4
        var i = 0
        while x < size.width - 6 {
            var flag = Path()
            flag.move(to: CGPoint(x: x, y: y))
            flag.addLine(to: CGPoint(x: x + 8, y: y))
            flag.addLine(to: CGPoint(x: x + 4, y: y + 6))
            flag.closeSubpath()
            context.fill(flag, with: .color(i.isMultiple(of: 2) ? color : .white.opacity(0.9)))
            x += 13
            i += 1
        }
    }
}

/// The battle court painted on the floor.
private struct GymCourt: View {
    let level: Int
    let color: Color

    var body: some View {
        Canvas { context, size in
            let top = size.height - 25, bottom = size.height + 1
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
            if level >= 2 {
                context.fill(outline(inset: 0), with: .color(color.opacity(0.42)))
            }
            let line = GraphicsContext.Shading.color(.white.opacity(level == 1 ? 0.6 : 0.85))
            context.stroke(outline(inset: 0), with: line, lineWidth: 1.5)
            var middle = Path()
            middle.move(to: CGPoint(x: size.width / 2, y: top + 1))
            middle.addLine(to: CGPoint(x: size.width / 2, y: bottom - 1))
            context.stroke(middle, with: line, lineWidth: 1)
            let ball = CGRect(x: size.width / 2 - 24, y: (top + bottom) / 2 - 6, width: 48, height: 12)
            context.stroke(Path(ellipseIn: ball), with: line, lineWidth: 1.5)
            if level >= 2 {
                context.fill(Path(ellipseIn: ball.insetBy(dx: 18, dy: 4)), with: line)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Stage lights from above.
private struct GymLights: View {
    let color: Color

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
                context.fill(beam, with: .linearGradient(Gradient(colors: [.white.opacity(0.4), .white.opacity(0.02)]),
                                                         startPoint: CGPoint(x: from, y: 0), endPoint: CGPoint(x: to, y: size.height)))
            }
        }
        .accessibilityHidden(true)
    }
}
