//
//  CaptureStage.swift
//  PokeNotch
//
//  The wild-encounter arena, drawn from one `CaptureFrame` of the capture
//  choreography, like a DS battle: the place (a real battle background), the
//  wild Pokémon on its patch of ground (top-right), your partner seen from behind
//  (bottom-left), the ball, and its flat effects (the pop, the red energy, the
//  dust where it lands, the stars of a catch). No state and no animation of its
//  own — the caller supplies the moment (TimelineView), so frames are exact.
//

import SwiftUI

/// The Pokémon turned to energy, and the capture beam (the games' red light).
private let captureEnergy = Color(hex: 0xE85A48)

struct CaptureStage<HUD: View>: View {
    var wildPath: String?
    var wildColor: Color
    /// Legendary / shiny shimmer behind the wild Pokémon.
    var aura: Color?
    var partnerPath: String?
    var partnerColor: Color
    /// The battle background (Showdown art path); nil = the flat arena.
    var art: String? = nil
    /// Your partner's emotion bubble ("!" when the wild one appears, joy on a catch…).
    var partnerReaction: PartnerReaction? = nil
    var partnerMood: EmoteKind? = nil
    var ball: PokeballStyle = .poke
    /// The throw in progress (nil: nothing thrown).
    var choreography: CaptureChoreography?
    /// Seconds since the throw.
    var elapsed: Double = 0
    var reduceMotion = false
    /// Name and balls windows, laid over the field and under the ball.
    @ViewBuilder var hud: (CGSize) -> HUD


    var body: some View {
        GeometryReader { proxy in
            let g = CaptureGeometry(size: proxy.size)
            let f = frame(in: g)
            ZStack {
                if let art {
                    BattleBackdrop(art: art, fallbackLeft: partnerColor, fallbackRight: wildColor)
                } else {
                    ArenaBackground(left: partnerColor, right: wildColor)
                }

                GroundBase(width: 124)
                    .position(g.wildPlatform)
                if let aura {
                    LoopingPhase(period: 2) { p in
                        Circle()
                            .fill(RadialGradient(colors: [aura.opacity(0.12 + 0.18 * p), .clear],
                                                 center: .center, startRadius: 2, endRadius: 60))
                            .frame(width: 120, height: 120)
                    }
                    .opacity(f.wildHidden ? 0 : f.wildOpacity * Double(f.wildScale) * (1 - f.wildEnergy))
                    .position(g.wildCenter)
                    .allowsHitTesting(false)
                }
                wildSprite(f, g)

                GroundBase(width: 150)
                    .position(g.partnerPlatform)
                if let partnerPath {
                    // From behind, like your Pokémon in a DS battle.
                    BattleSprite(frontPath: partnerPath, back: true, size: g.partnerSpriteSize)
                        .pokemonIdle(amplitude: 1.2, period: 1.4)
                        .overlay(alignment: .topTrailing) {
                            MoodBubble(reaction: partnerReaction, mood: partnerMood, size: 24, animated: !reduceMotion)
                                .offset(x: 6, y: -6)
                        }
                        .offset(f.partnerOffset)
                        .position(g.partnerCenter)
                }

                hud(proxy.size)

                CaptureEffects(frame: f, geometry: g)
                    .allowsHitTesting(false)
                if f.ballVisible {
                    PokeballView(size: g.ballSize, style: ball, lidOpen: f.lidOpen, lidFly: f.lidFly,
                                 buttonRed: f.buttonRed, buttonFlash: f.buttonFlash, locked: f.locked)
                        .scaleEffect(f.ballScale)
                        .rotationEffect(.degrees(f.ballAngle))
                        .opacity(f.ballOpacity)
                        .position(f.ballCenter)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private func frame(in g: CaptureGeometry) -> CaptureFrame {
        guard let choreography else { return CaptureFrame() }
        var f = choreography.frame(at: elapsed, in: g)
        if reduceMotion {
            // Only fades: no shrinking, pulling or running.
            f.wildScale = 1
            f.wildOffset = .zero
            f.wildEnergy = 0
            f.partnerOffset = .zero
        }
        return f
    }

    private func wildSprite(_ f: CaptureFrame, _ g: CaptureGeometry) -> some View {
        let size = g.wildSpriteSize
        return ZStack {
            SpriteImage(path: wildPath, size: size, grounded: true)
            if f.wildEnergy > 0 {
                // The Pokémon as red energy (the games' capture beam color).
                Rectangle()
                    .fill(captureEnergy)
                    .mask(SpriteImage(path: wildPath, size: size, grounded: true))
                    .opacity(f.wildEnergy)
            }
        }
        .frame(width: size, height: size)
        .pokemonIdle(amplitude: 1.5, period: 1.8)
        .scaleEffect(x: f.wildFacingAway ? -f.wildScale : f.wildScale, y: f.wildScale,
                     anchor: UnitPoint(x: 0.5, y: 0.5 + CaptureGeometry.bodyDrop))
        .opacity(f.wildOpacity)
        .offset(f.wildOffset)
        .position(g.wildCenter)
    }
}

/// The flat effects layer: energy beam, pop, dust puff and stars.
private struct CaptureEffects: View {
    let frame: CaptureFrame
    let geometry: CaptureGeometry

    var body: some View {
        Canvas { ctx, _ in
            beam(ctx)
            if let p = frame.flash { pop(ctx, at: frame.flashCenter, progress: p) }
            if let p = frame.impact { dust(ctx, progress: p) }
            if let p = frame.stars { stars(ctx, progress: p) }
        }
    }

    /// A tapering red band from the shrinking Pokémon to the ball's mouth.
    private func beam(_ ctx: GraphicsContext) {
        guard frame.beam > 0.01 else { return }
        let g = geometry
        let from = CGPoint(x: g.wildBody.x + frame.wildOffset.width, y: g.wildBody.y + frame.wildOffset.height)
        let to = g.mouth
        let dx = to.x - from.x, dy = to.y - from.y
        let len = max(1, hypot(dx, dy))
        let nx = -dy / len, ny = dx / len
        let wide = (5 + 14 * frame.wildScale) * CGFloat(frame.beam)
        var band = Path()
        band.move(to: CGPoint(x: from.x + nx * wide, y: from.y + ny * wide))
        band.addLine(to: CGPoint(x: to.x + nx * 1.5, y: to.y + ny * 1.5))
        band.addLine(to: CGPoint(x: to.x - nx * 1.5, y: to.y - ny * 1.5))
        band.addLine(to: CGPoint(x: from.x - nx * wide, y: from.y - ny * wide))
        band.closeSubpath()
        ctx.fill(band, with: .color(captureEnergy.opacity(0.55 * frame.beam)))
        var core = Path()
        core.move(to: from)
        core.addLine(to: to)
        ctx.stroke(core, with: .color(.white.opacity(0.85 * frame.beam)), lineWidth: 2)
    }

    /// The white pop of the ball opening: a flash disc, a four-point sparkle and
    /// short rays thrown outward.
    private func pop(_ ctx: GraphicsContext, at c: CGPoint, progress p: Double) {
        let p = CGFloat(Ease.clamp(p))
        if p < 0.35 {
            let disc = 10 * (1 - p / 0.35)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - disc, y: c.y - disc, width: 2 * disc, height: 2 * disc)),
                     with: .color(.white))
        }
        let sparkle = 15 * CGFloat(sin(.pi * Double(p)))
        if sparkle > 0.5 {
            ctx.fill(Self.sparklePath(center: c, radius: sparkle), with: .color(.white.opacity(0.95)))
        }
        for i in 0..<6 {
            let a = Double(i) * .pi / 3 + .pi / 6
            let inner = 8 + 14 * p, length = 7 * (1 - p)
            guard length > 0.5 else { continue }
            var ray = Path()
            ray.move(to: CGPoint(x: c.x + inner * CGFloat(cos(a)), y: c.y + inner * CGFloat(sin(a))))
            ray.addLine(to: CGPoint(x: c.x + (inner + length) * CGFloat(cos(a)), y: c.y + (inner + length) * CGFloat(sin(a))))
            let color = i.isMultiple(of: 2) ? Color.white : captureEnergy
            ctx.stroke(ray, with: .color(color), style: StrokeStyle(lineWidth: 2.5 * (1 - p) + 0.5, lineCap: .round))
        }
    }

    /// A four-point twinkle (thin diamond cross).
    static func sparklePath(center c: CGPoint, radius: CGFloat) -> Path {
        var path = Path()
        for i in 0..<8 {
            let a = Double(i) * .pi / 4 - .pi / 2
            let len = i.isMultiple(of: 2) ? radius : radius * 0.22
            let point = CGPoint(x: c.x + len * CGFloat(cos(a)), y: c.y + len * CGFloat(sin(a)))
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }

    /// Two little puffs kicked up where the ball first hits the ground.
    private func dust(_ ctx: GraphicsContext, progress p: Double) {
        let p = CGFloat(Ease.clamp(p))
        let ground = geometry.rest
        for side in [-1.0, 1.0] {
            let x = ground.x + CGFloat(side) * (5 + 10 * p)
            let y = ground.y - 1 - 3 * p
            let radius = 1.5 + 1.5 * p
            ctx.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)),
                     with: .color(PokeUI.frame.opacity(0.5 * Double(1 - p))))
        }
    }

    /// Three small stars fanning out of the ball after the click.
    private func stars(_ ctx: GraphicsContext, progress p: Double) {
        let top = CGPoint(x: geometry.rest.x, y: geometry.rest.y - geometry.ballSize)
        let out = CGFloat(Ease.out(p)) * 26
        let fall = CGFloat(p * p) * 8
        let opacity = p < 0.65 ? 1 : 1 - (p - 0.65) / 0.35
        for (i, degrees) in [-60.0, 0, 60].enumerated() {
            let a = (degrees - 90) * .pi / 180
            let center = CGPoint(x: top.x + out * CGFloat(cos(a)), y: top.y + out * CGFloat(sin(a)) + fall)
            let radius = (i == 1 ? 6.5 : 5.5) * (1 - 0.2 * CGFloat(p))
            let star = Self.starPath(center: center, radius: radius, rotation: 120 * p)
            ctx.fill(star, with: .color(PokeUI.gold.opacity(opacity)))
            ctx.stroke(star, with: .color(PokeUI.ink.opacity(opacity)), lineWidth: 0.8)
        }
    }

    static func starPath(center c: CGPoint, radius: CGFloat, rotation: Double) -> Path {
        var path = Path()
        for i in 0..<10 {
            let a = (rotation - 90 + Double(i) * 36) * .pi / 180
            let len = i.isMultiple(of: 2) ? radius : radius * 0.45
            let point = CGPoint(x: c.x + len * CGFloat(cos(a)), y: c.y + len * CGFloat(sin(a)))
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}
