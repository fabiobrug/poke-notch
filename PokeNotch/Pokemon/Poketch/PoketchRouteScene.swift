//
//  PoketchRouteScene.swift
//  PokeNotch
//
//  The Pokéwalker's little route, shared by its dock tile and its panel: a sky
//  that follows the time of day (stars at night), hills on the horizon, a grass
//  strip, and your Pokémon walking it — the leader in front and party members
//  following — at the Mac's pace (resting with a "z", walking, running).
//

import SwiftUI

/// Where a walker is on its back-and-forth stroll (pure, so followers can trail).
nonisolated enum RouteWalk {
    /// x in 0…1 across the route and whether it's heading right, at loop phase `p`.
    static func position(phase p: Double) -> (x: Double, headingRight: Bool) {
        let t = p - floor(p)
        return t < 0.5 ? (t * 2, true) : ((1 - t) * 2, false)
    }

    /// Steps → watts, like the Pokéwalker (20 steps = 1 watt).
    static func watts(steps: Int) -> Int { max(0, steps) / 20 }
}

struct RouteScene: View {
    let leader: OwnedPokemon?
    var followers: [OwnedPokemon] = []
    let pace: WalkerPace
    /// Sprite height of the leader (followers are a bit smaller).
    var spriteSize: CGFloat
    /// Show the sky details (hills, stars); off for tiny tiles.
    var scenery = true
    var date = Date()

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let ground = max(8, h * 0.24)
            ZStack(alignment: .topLeading) {
                RouteSky(time: TimeOfDay.at(date), scenery: scenery)
                    .frame(width: w, height: h - ground + 2)
                if scenery {
                    RouteHills(color: leader?.typeColor ?? PokeUI.green)
                        .frame(width: w, height: (h - ground) * 0.45)
                        .offset(y: (h - ground) * 0.55 + 1)
                }
                RouteGround(color: leader?.typeColor ?? PokeUI.green, height: ground)
                    .frame(width: w, height: h, alignment: .bottom)
                walkers(width: w, height: h, ground: ground)
            }
            .clipped()
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func walkers(width w: CGFloat, height h: CGFloat, ground: CGFloat) -> some View {
        let party = [leader].compactMap { $0 } + followers
        let span = max(0, w - spriteSize - 12)
        let feet = h - ground * 0.5
        if pace == .sitting {
            // Resting together on the grass.
            ZStack {
                ForEach(Array(party.enumerated()), id: \.element.uuid) { i, mon in
                    let size = i == 0 ? spriteSize : spriteSize * 0.82
                    SpriteImage(path: mon.spriteLocalPath, size: size, trimmed: true, grounded: true)
                        .scaleEffect(x: i % 2 == 0 ? 1 : -1, y: 0.93, anchor: .bottom)
                        .frame(width: size, height: size, alignment: .bottom)
                        .position(x: 6 + span * (0.58 - Double(i) * 0.22) + size / 2, y: feet - size / 2)
                        .zIndex(Double(party.count - i))
                }
                LoopingPhase(period: 2.4, curve: .linear) { p in
                    Text("z").font(.poke(7 + spriteSize * 0.08 + 3 * p)).foregroundStyle(PokeUI.text.opacity(0.9 - 0.8 * p))
                        .position(x: 6 + span * 0.58 + spriteSize * 0.85 + 5 * p, y: feet - spriteSize * 0.95 - 8 * p)
                }
            }
        } else {
            LoopingPhase(period: pace == .running ? 3.0 : 7.0, curve: .linear) { p in
                ZStack {
                    ForEach(Array(party.enumerated()), id: \.element.uuid) { i, mon in
                        let size = i == 0 ? spriteSize : spriteSize * 0.82
                        // Each follower trails the one ahead along the same path.
                        let spot = RouteWalk.position(phase: p - Double(i) * (spriteSize * 1.4 / max(1, span * 2)))
                        let step = abs(sin((p - Double(i) * 0.03) * .pi * (pace == .running ? 36 : 20)))
                        SpriteImage(path: mon.spriteLocalPath, size: size, trimmed: true, grounded: true)
                            // Sprites face left; flip when heading right.
                            .scaleEffect(x: spot.headingRight ? -1 : 1, y: 1, anchor: .bottom)
                            .offset(y: -step * size * (pace == .running ? 0.08 : 0.04))
                            .frame(width: size, height: size, alignment: .bottom)
                            .position(x: 6 + span * spot.x + size / 2, y: feet - size / 2)
                            // The leader walks in front.
                            .zIndex(Double(party.count - i))
                    }
                }
            }
        }
    }
}

/// The sky band, tinted by the time of day; a few stars at night.
private struct RouteSky: View {
    let time: TimeOfDay
    var scenery = true

    var body: some View {
        ZStack {
            Color(hex: 0x141B29)
            switch time {
            case .morning: PokeUI.gold.opacity(0.07)
            case .day: PokeUI.blue.opacity(0.1)
            case .dusk: Color(hex: 0xE5662D).opacity(0.1)
            case .night: Color(hex: 0x060912).opacity(0.5)
            }
            if scenery && time == .night {
                GeometryReader { geo in
                    ForEach(0..<14, id: \.self) { i in
                        let x = CGFloat((i * 73) % 100) / 100 * geo.size.width
                        let y = CGFloat((i * 37) % 60) / 100 * geo.size.height
                        Circle().fill(Color.white.opacity(i % 3 == 0 ? 0.7 : 0.35))
                            .frame(width: i % 4 == 0 ? 2 : 1.2, height: i % 4 == 0 ? 2 : 1.2)
                            .position(x: x + 4, y: y + 3)
                    }
                }
            }
        }
    }
}

/// Two soft hills on the horizon.
private struct RouteHills: View {
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .bottom) {
                Ellipse().fill(Color(hex: 0x1A2620)).frame(width: w * 0.9, height: h * 1.6).offset(x: -w * 0.3, y: h * 0.5)
                Ellipse().fill(Color(hex: 0x1C2A22)).frame(width: w * 0.8, height: h * 1.3).offset(x: w * 0.35, y: h * 0.55)
                Ellipse().fill(color.opacity(0.06)).frame(width: w * 0.8, height: h * 1.3).offset(x: w * 0.35, y: h * 0.55)
            }
            .frame(width: w, height: h, alignment: .bottom)
            .clipped()
        }
    }
}

/// The route's grass strip with tufts.
struct RouteGround: View {
    let color: Color
    let height: CGFloat

    var body: some View {
        ZStack(alignment: .top) {
            Rectangle().fill(Color(hex: 0x1E2B22))
            Rectangle().fill(color.opacity(0.1))
            Rectangle().fill(Color(hex: 0x3E6B45).opacity(0.75)).frame(height: 1.5)
            HStack(spacing: 7) {
                ForEach(0..<60, id: \.self) { i in
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: 4))
                        p.addLine(to: CGPoint(x: 1.5, y: 0))
                        p.addLine(to: CGPoint(x: 3, y: 4))
                    }
                    .stroke(Color(hex: 0x5C9A5F).opacity(i % 3 == 0 ? 0.55 : 0.3), lineWidth: 1)
                    .frame(width: 3, height: 4)
                    .offset(y: CGFloat(i % 2) * 2 + 2 + CGFloat(i % 5 == 0 ? height * 0.35 : 0))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipped()
        }
        .frame(height: height)
        .allowsHitTesting(false)
    }
}
