//
//  CaptureChoreography.swift
//  PokeNotch
//
//  The Poké Ball throw as pure data, staged like the handheld games: the ball is
//  lobbed with spin, strikes the Pokémon, rebounds and pops open with a flash,
//  the Pokémon turns to red energy and is pulled inside, the ball drops and
//  bounces on the ground, pauses, rocks up to three times with its button
//  blinking, then clicks shut (stars) or bursts open (the Pokémon pops back out).
//
//  `frame(at:in:)` gives every animated value at any moment, so the view only
//  draws it (TimelineView) and the timing is unit tested.
//

import CoreGraphics
import Foundation

nonisolated struct CaptureChoreography: Equatable, Sendable {
    enum Outcome: Equatable, Sendable {
        case caught
        /// It escaped, and there are balls left.
        case brokeFree
        /// It escaped the last ball and runs off.
        case fled
    }

    enum Stage: Equatable, Sendable {
        case windup, flight, recoil, absorb, drop, pause
        /// 0-based rock of the ball on the ground.
        case shake(Int)
        case click, stars
        case burst
        case flee
        case done
    }

    /// Seconds per stage. Snappy — the games' rhythm at a faster text speed.
    enum Timing {
        static let windup = 0.10
        static let flight = 0.48
        static let recoil = 0.10
        static let absorb = 0.46
        static let drop = 0.46
        /// Of the drop: the fall, then two bounces.
        static let fall = 0.24
        static let bounce1 = 0.14
        static let bounce2 = 0.08
        static let pause = 0.26
        static let shake = 0.44
        static let click = 0.22
        static let stars = 0.55
        static let burst = 0.42
        static let flee = 0.50
    }

    /// The ball's tilt while it hangs open, so its mouth faces the Pokémon.
    static let mouthTilt = 20.0
    /// Bounce heights (points) after the drop.
    static let bounceHeights: (CGFloat, CGFloat) = (7, 2.5)

    let outcome: Outcome
    /// Rocks before the outcome: a catch always rocks three times then clicks; a
    /// break-out can come straight away (0) or after one to three rocks.
    let shakes: Int

    init(outcome: Outcome, shakes: Int) {
        self.outcome = outcome
        self.shakes = outcome == .caught ? 3 : min(max(shakes, 0), 3)
    }

    // MARK: Timeline

    var flightStart: Double { Timing.windup }
    var hitTime: Double { flightStart + Timing.flight }
    var absorbStart: Double { hitTime + Timing.recoil }
    var dropStart: Double { absorbStart + Timing.absorb }
    var landTime: Double { dropStart + Timing.drop }
    var shakesStart: Double { landTime + Timing.pause }
    /// The click (caught) or the burst (escaped).
    var resolveTime: Double { shakesStart + Double(shakes) * Timing.shake }
    var fleeStart: Double { resolveTime + Timing.burst }
    var total: Double {
        switch outcome {
        case .caught: resolveTime + Timing.click + Timing.stars
        case .brokeFree: resolveTime + Timing.burst
        case .fled: fleeStart + Timing.flee
        }
    }

    func stage(at t: Double) -> Stage {
        if t >= total { return .done }
        if t < flightStart { return .windup }
        if t < hitTime { return .flight }
        if t < absorbStart { return .recoil }
        if t < dropStart { return .absorb }
        if t < landTime { return .drop }
        if t < shakesStart { return .pause }
        if t < resolveTime { return .shake(min(shakes - 1, Int((t - shakesStart) / Timing.shake))) }
        switch outcome {
        case .caught: return t < resolveTime + Timing.click ? .click : .stars
        case .brokeFree: return .burst
        case .fled: return t < fleeStart ? .burst : .flee
        }
    }

    /// The games' break-out lines: the more rocks, the closer it was.
    static func breakFreeLine(shakes: Int) -> String {
        switch shakes {
        case ...0: "Oh no! The Pokémon broke free!"
        case 1: "Aww! It appeared to be caught!"
        case 2: "Aargh! Almost had it!"
        default: "Gah! It was so close, too!"
        }
    }

    // MARK: Frames

    /// Every animated value at `t` seconds after the throw (t < 0: nothing thrown yet).
    func frame(at t: Double, in g: CaptureGeometry) -> CaptureFrame {
        var f = CaptureFrame()
        guard t >= 0 else { return f }
        let r = g.ballSize / 2
        let restCenter = CGPoint(x: g.rest.x, y: g.rest.y - r)
        f.partnerOffset = Self.partnerLunge(t)

        switch stage(at: t) {
        case .windup:
            break

        case .flight:
            let u = (t - flightStart) / Timing.flight
            f.ballVisible = true
            f.ballCenter = g.arcPoint(u)
            // Thrown away from the viewer: a touch bigger as it leaves the hand.
            f.ballScale = 1.3 - 0.3 * CGFloat(u)
            f.ballAngle = 720 * u

        case .recoil:
            let p = Ease.out((t - hitTime) / Timing.recoil)
            f.ballVisible = true
            f.ballCenter = Ease.lerp(g.hit, g.hover, p)
            f.ballAngle = Self.mouthTilt * p

        case .absorb:
            let s = (t - absorbStart) / Timing.absorb
            f.ballVisible = true
            f.ballCenter = g.hover
            if s < 0.14 {
                f.lidOpen = Ease.out(s / 0.14)
            } else if s < 0.78 {
                f.lidOpen = 1
            } else {
                f.lidOpen = 1 - Ease.in((s - 0.78) / 0.14)
            }
            f.ballAngle = Self.mouthTilt * (1 - Ease.inOut((s - 0.78) / 0.22))
            if s < 0.4 {
                f.flash = s / 0.4
                f.flashCenter = g.mouth
            }
            // Turns to red energy, then shrinks into the ball's mouth.
            f.wildEnergy = Ease.out((s - 0.04) / 0.16)
            let k = Ease.in((s - 0.16) / 0.58)
            f.wildScale = 1 - CGFloat(k)
            f.wildOffset = CGSize(width: (g.mouth.x - g.wildBody.x) * CGFloat(k),
                                  height: (g.mouth.y - g.wildBody.y) * CGFloat(k))
            f.wildOpacity = k > 0.9 ? max(0, 1 - (k - 0.9) / 0.1) : 1
            f.beam = sin(.pi * Ease.clamp((s - 0.1) / 0.7))

        case .drop:
            f.hideWild()
            f.ballVisible = true
            let dt = t - dropStart
            f.ballCenter = dropPoint(dt, from: g.hover, to: restCenter)
            if dt >= Timing.fall, dt < Timing.fall + 0.2 {
                f.impact = (dt - Timing.fall) / 0.2
            }

        case .pause:
            f.hideWild()
            f.ballVisible = true
            f.ballCenter = restCenter

        case .shake:
            f.hideWild()
            f.ballVisible = true
            let dt = (t - shakesStart).truncatingRemainder(dividingBy: Timing.shake)
            let angle = Self.shakeAngle(dt)
            f.ballAngle = angle
            f.ballCenter = Self.rolled(restCenter, radius: r, angle: angle)
            f.buttonRed = Self.shakeButton(dt)

        case .click, .stars:
            f.hideWild()
            f.ballVisible = true
            f.ballCenter = restCenter
            let dt = t - resolveTime
            // The click: a little clunk that keeps the ball's bottom on the floor.
            f.ballScale = dt < 0.12 ? 1 - 0.07 * CGFloat(sin(.pi * dt / 0.12)) : 1
            f.ballCenter.y = g.rest.y - r * f.ballScale
            f.buttonFlash = dt < 0.32 ? 1 - dt / 0.32 : 0
            f.locked = Ease.out((dt - 0.1) / 0.25)
            if dt >= 0.05 {
                f.stars = Ease.clamp((dt - 0.05) / (Timing.click + Timing.stars - 0.05))
            }

        case .burst:
            let dt = t - resolveTime
            let jolt = dt < 0.07 ? -9 * sin(.pi * dt / 0.07) : 0
            f.ballAngle = jolt
            f.ballCenter = Self.rolled(restCenter, radius: r, angle: jolt)
            f.lidOpen = Ease.clamp((dt - 0.05) / 0.05)
            f.lidFly = Ease.out((dt - 0.07) / 0.28)
            f.ballOpacity = 1 - Ease.clamp((dt - 0.12) / 0.2)
            f.ballScale = 1 - 0.15 * CGFloat(Ease.clamp((dt - 0.1) / 0.25))
            f.ballVisible = f.ballOpacity > 0
            if dt >= 0.05, dt < 0.33 {
                f.flash = (dt - 0.05) / 0.28
                f.flashCenter = restCenter
            }
            if dt < 0.06 {
                f.hideWild()
            } else {
                // Pops back out of the ball, overshoots a little, colors return.
                f.wildScale = CGFloat(Ease.backOut((dt - 0.06) / 0.3))
                let back = 1 - Ease.out((dt - 0.06) / 0.22)
                f.wildOffset = CGSize(width: (restCenter.x - g.wildBody.x) * CGFloat(back),
                                      height: (restCenter.y - g.wildBody.y) * CGFloat(back))
                f.wildEnergy = 1 - Ease.clamp((dt - 0.14) / 0.24)
            }

        case .flee:
            let p = (t - fleeStart) / Timing.flee
            f.wildFacingAway = true
            f.wildOffset = CGSize(width: 90 * CGFloat(Ease.in(p)),
                                  height: -5 * CGFloat(sin(.pi * Ease.clamp(p / 0.35))))
            f.wildOpacity = 1 - Ease.clamp((p - 0.45) / 0.55)

        case .done:
            switch outcome {
            case .caught:
                f.hideWild()
                f.ballVisible = true
                f.ballCenter = restCenter
                f.locked = 1
            case .brokeFree:
                break
            case .fled:
                f.wildOpacity = 0
            }
        }
        return f
    }

    /// Falls with gravity from where it hung open, then two shrinking bounces.
    private func dropPoint(_ dt: Double, from hover: CGPoint, to rest: CGPoint) -> CGPoint {
        if dt < Timing.fall {
            let p = dt / Timing.fall
            return CGPoint(x: Ease.lerp(hover.x, rest.x, p), y: Ease.lerp(hover.y, rest.y, p * p))
        }
        let (h1, h2) = Self.bounceHeights
        let b = dt - Timing.fall
        if b < Timing.bounce1 {
            let p = b / Timing.bounce1
            return CGPoint(x: rest.x, y: rest.y - h1 * CGFloat(4 * p * (1 - p)))
        }
        let p = Ease.clamp((b - Timing.bounce1) / Timing.bounce2)
        return CGPoint(x: rest.x, y: rest.y - h2 * CGFloat(4 * p * (1 - p)))
    }

    /// One rock: tips back, swings past center the other way, settles — then rests.
    static func shakeAngle(_ dt: Double) -> Double {
        if dt < 0.08 { return -24 * Ease.out(dt / 0.08) }
        if dt < 0.20 { return -24 + 40 * Ease.inOut((dt - 0.08) / 0.12) }
        if dt < 0.28 { return 16 * (1 - Ease.in((dt - 0.20) / 0.08)) }
        return 0
    }

    /// The button lights red while the ball rocks and goes out while it rests.
    static func shakeButton(_ dt: Double) -> Double {
        if dt < 0.03 { return dt / 0.03 }
        if dt < 0.26 { return 1 }
        return 1 - Ease.clamp((dt - 0.26) / 0.06)
    }

    /// A ball rocking on the ground rolls: it tilts while its bottom stays on the
    /// floor (the contact point moves with the tilt, so it never sinks or lifts).
    static func rolled(_ restCenter: CGPoint, radius: CGFloat, angle: Double) -> CGPoint {
        CGPoint(x: restCenter.x + radius * CGFloat(angle * .pi / 180), y: restCenter.y)
    }

    /// Your partner leans back and lunges forward as the ball leaves.
    static func partnerLunge(_ t: Double) -> CGSize {
        if t < 0.10 {
            let p = Ease.out(t / 0.10)
            return CGSize(width: -3 * p, height: 1 * p)
        }
        if t < 0.18 {
            let p = Ease.out((t - 0.10) / 0.08)
            return CGSize(width: -3 + 7 * p, height: 1 - 3 * p)
        }
        if t < 0.40 {
            let p = Ease.inOut((t - 0.18) / 0.22)
            return CGSize(width: 4 * (1 - p), height: -2 * (1 - p))
        }
        return .zero
    }
}

/// Where everything stands in the capture arena (the view lays itself out from this).
nonisolated struct CaptureGeometry: Equatable, Sendable {
    var size: CGSize
    var wildCenter: CGPoint
    var wildSpriteSize: CGFloat = 76
    var wildPlatform: CGPoint
    var partnerCenter: CGPoint
    var partnerSpriteSize: CGFloat = 58
    var partnerPlatform: CGPoint
    var ballSize: CGFloat = 22
    /// Where the ball leaves your side.
    var launch: CGPoint
    /// Where it strikes the Pokémon.
    var hit: CGPoint
    /// Where it hangs open after rebounding.
    var hover: CGPoint
    /// The ground point under the resting ball (its bottom touches this).
    var rest: CGPoint
    /// Arc height above the launch→hit line.
    var apex: CGFloat

    init(size: CGSize) {
        self.size = size
        let w = size.width, h = size.height
        wildCenter = CGPoint(x: w * 0.74, y: h * 0.42)
        wildPlatform = CGPoint(x: w * 0.74, y: h * 0.66)
        partnerCenter = CGPoint(x: w * 0.24, y: h * 0.78)
        partnerPlatform = CGPoint(x: w * 0.24, y: h * 0.95)
        // Grounded sprites stand on their frame's bottom edge.
        let feet = wildCenter.y + wildSpriteSize / 2
        launch = CGPoint(x: partnerCenter.x + 8, y: partnerCenter.y - 22)
        hit = CGPoint(x: wildCenter.x - 4, y: wildCenter.y - 4)
        hover = CGPoint(x: hit.x - 14, y: hit.y - 16)
        // Lands a step in front of the Pokémon (a little lower = nearer the viewer).
        rest = CGPoint(x: hover.x + 2, y: feet + 3)
        apex = max(24, h * 0.22)
    }

    /// How far below the sprite frame's center a grounded Pokémon's body sits
    /// (fraction of the frame): it shrinks into, and pops out of, the ball from there.
    static let bodyDrop: CGFloat = 0.16

    /// The middle of the wild Pokémon's body.
    var wildBody: CGPoint { CGPoint(x: wildCenter.x, y: wildCenter.y + wildSpriteSize * Self.bodyDrop) }

    /// The ball's mouth while it hangs open (tilted toward the Pokémon).
    var mouth: CGPoint { CGPoint(x: hover.x + ballSize * 0.3, y: hover.y - ballSize * 0.1) }

    /// The lob: straight-line travel plus a parabola (u: 0 at launch, 1 at the hit).
    func arcPoint(_ u: Double) -> CGPoint {
        let u = Ease.clamp(u)
        return CGPoint(x: Ease.lerp(launch.x, hit.x, u),
                       y: Ease.lerp(launch.y, hit.y, u) - apex * CGFloat(4 * u * (1 - u)))
    }
}

/// Every animated value of the capture scene at one moment.
nonisolated struct CaptureFrame: Equatable, Sendable {
    var ballVisible = false
    var ballCenter: CGPoint = .zero
    /// Degrees, about the ball's center (spin in flight, tilt while rocking).
    var ballAngle: Double = 0
    var ballScale: CGFloat = 1
    var ballOpacity: Double = 1
    var lidOpen: Double = 0
    var lidFly: Double = 0
    var buttonRed: Double = 0
    var buttonFlash: Double = 0
    var locked: Double = 0
    /// Progress 0…1 of the white pop at `flashCenter` (nil: none).
    var flash: Double?
    var flashCenter: CGPoint = .zero
    /// Strength of the red energy pulled from the Pokémon into the ball.
    var beam: Double = 0
    /// Progress of the little dust puff when the ball hits the ground.
    var impact: Double?
    /// Progress of the stars after the click.
    var stars: Double?
    var wildScale: CGFloat = 1
    var wildOffset: CGSize = .zero
    /// 0 = its own colors, 1 = a solid red-energy silhouette.
    var wildEnergy: Double = 0
    var wildOpacity: Double = 1
    var wildFacingAway = false
    var partnerOffset: CGSize = .zero

    var wildHidden: Bool { wildOpacity <= 0 || wildScale <= 0 }

    /// Inside the ball.
    mutating func hideWild() {
        wildScale = 0
        wildOpacity = 0
        wildEnergy = 1
    }
}

/// Easing curves for the choreography.
nonisolated enum Ease {
    static func clamp(_ x: Double) -> Double { min(max(x, 0), 1) }
    static func out(_ x: Double) -> Double { 1 - pow(1 - clamp(x), 3) }
    static func `in`(_ x: Double) -> Double { let t = clamp(x); return t * t }
    static func inOut(_ x: Double) -> Double {
        let t = clamp(x)
        return t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2
    }
    /// Overshoots to ~1.1 and settles at 1.
    static func backOut(_ x: Double) -> Double {
        let t = clamp(x), c1 = 1.70158, c3 = c1 + 1
        return 1 + c3 * pow(t - 1, 3) + c1 * pow(t - 1, 2)
    }
    static func lerp(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat { a + (b - a) * CGFloat(t) }
    static func lerp(_ a: CGPoint, _ b: CGPoint, _ t: Double) -> CGPoint {
        CGPoint(x: lerp(a.x, b.x, t), y: lerp(a.y, b.y, t))
    }
}
