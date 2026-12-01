//
//  EmotionBubble.swift
//  PokeNotch
//
//  The emotion bubbles a following Pokémon pops in HeartGold/SoulSilver: a small
//  white pixel balloon with a face, a heart, a note, "!"… over its head. Drawn
//  here as 16×16 pixel art (our own), scaled with nearest-neighbor like the
//  sprites, so it sits naturally next to them.
//
//  Pure parts (the art, which emote a pet earns, the pop-in curve) are tested.
//

import CoreGraphics
import Foundation
import SwiftUI

/// What the Pokémon "says".
nonisolated enum EmoteKind: String, CaseIterable, Sendable, Equatable {
    /// Open-mouthed smile (the classic follower bubble).
    case happy
    /// ^‿^ eyes and blushing: really happy.
    case joy
    case heart
    case music
    case exclaim
    case question
    case ellipsis
    case sleep
    case angry
    case sad
    case sweat

    /// The bubble a mood shows on its own (nil = none).
    static func `for`(_ activity: CompanionActivity) -> EmoteKind? {
        switch activity {
        case .sleeping, .napping: .sleep
        case .waking: .exclaim
        case .celebrating: .happy
        case .dancing: .music
        case .busy: .ellipsis
        case .idle, .typing, .running: nil
        }
    }
}

// MARK: - Reactions

/// A one-shot bubble (pet, level up, a battle won…), shown for a few seconds.
nonisolated struct PartnerReaction: Sendable, Equatable {
    let kind: EmoteKind
    let at: Date
    var duration: TimeInterval = PartnerReaction.defaultDuration
    /// Bumps on every reaction so two equal ones in a row still re-pop.
    var serial: Int = 0

    static let defaultDuration: TimeInterval = 2.6
    /// Results you may only see after the notch closes (battle over, a catch).
    static let longDuration: TimeInterval = 4.5

    func isShowing(at now: Date) -> Bool {
        now >= at && now < at.addingTimeInterval(duration)
    }

    /// Scale and opacity at `now` (nil when not showing): pops up from the tail,
    /// overshoots a little, then fades at the end.
    func appearance(at now: Date) -> EmotePop? {
        guard isShowing(at: now) else { return nil }
        return EmotePop(age: now.timeIntervalSince(at), duration: duration)
    }
}

nonisolated struct EmotePop: Sendable, Equatable {
    var scale: Double
    var opacity: Double

    static let growTime: TimeInterval = 0.12
    static let settleTime: TimeInterval = 0.22
    static let fadeTime: TimeInterval = 0.25

    init(scale: Double, opacity: Double) {
        self.scale = scale
        self.opacity = opacity
    }

    init(age: TimeInterval, duration: TimeInterval) {
        let a = max(0, age)
        if a < Self.growTime {
            scale = 0.3 + (1.15 - 0.3) * (a / Self.growTime)
        } else if a < Self.settleTime {
            scale = 1.15 - 0.15 * ((a - Self.growTime) / (Self.settleTime - Self.growTime))
        } else {
            scale = 1
        }
        let left = duration - a
        opacity = left < Self.fadeTime ? max(0, left / Self.fadeTime) : 1
    }
}

nonisolated enum ReactionRules {
    /// Which bubble a Pokémon answers with when you pet it (or pick it in the
    /// party), by friendship — the closer it is to you, the warmer the answer,
    /// like talking to your follower in HGSS. `roll` is 0..<1.
    static func petEmote(affection: Int, roll: Double) -> EmoteKind {
        let r = min(max(roll, 0), 0.999)
        switch BondRules.clamp(affection) {
        case 200...: return r < 0.6 ? .heart : .joy
        case 150..<200: return r < 0.4 ? .heart : (r < 0.8 ? .joy : .music)
        case 100..<150: return r < 0.5 ? .happy : (r < 0.8 ? .music : .joy)
        case 50..<100: return r < 0.55 ? .happy : (r < 0.8 ? .ellipsis : .question)
        default: return r < 0.5 ? .ellipsis : (r < 0.8 ? .question : .sweat)
        }
    }

    /// The "!" a wild Pokémon or a trainer pops when it first shows up.
    static let spottedDuration: TimeInterval = 4

    static func spotted(since appeared: Date?, now: Date) -> Bool {
        guard let appeared else { return false }
        let age = now.timeIntervalSince(appeared)
        return age >= 0 && age < spottedDuration
    }
}

// MARK: - Pixel art

/// 16×16 maps. The balloon is drawn first, then the glyph on top ('.' = leave as is).
nonisolated enum EmoteArt {
    static let side = 16

    /// White balloon, dark outline, a soft shade on the right, tail pointing down-left.
    static let balloon: [String] = [
        "..kkkkkkkkkkkk..",
        ".kwwwwwwwwwwwwk.",
        "kwwwwwwwwwwwwwwk",
        "kwwwwwwwwwwwwwsk",
        "kwwwwwwwwwwwwwsk",
        "kwwwwwwwwwwwwwsk",
        "kwwwwwwwwwwwwwsk",
        "kwwwwwwwwwwwwwsk",
        "kwwwwwwwwwwwwwsk",
        "kwwwwwwwwwwwwwsk",
        "kwwwwwwwwwwwwwsk",
        ".kwwwwwwwwwwwsk.",
        "..kkkwwwkkkkkk..",
        "....kwwk........",
        "...kwwk.........",
        "...kkk..........",
    ]

    /// How many animation frames a glyph has.
    static func frameCount(_ kind: EmoteKind) -> Int {
        switch kind {
        case .ellipsis: 3
        case .heart, .music, .sleep, .sad, .sweat: 2
        default: 1
        }
    }

    /// Frame for a 0…1 loop phase.
    static func frame(_ kind: EmoteKind, phase: Double) -> Int {
        let n = frameCount(kind)
        let p = phase - phase.rounded(.down)
        return min(n - 1, Int(p * Double(n)))
    }

    static func glyph(_ kind: EmoteKind, frame: Int = 0) -> [String] {
        let rows: [Int: String]
        switch kind {
        case .happy:
            rows = [
                3: ".....k....k.....",
                4: ".....k....k.....",
                6: "....kkkkkkkk....",
                7: "....krrrrrrk....",
                8: ".....kooook.....",
                9: "......kkkk......",
            ]
        case .joy:
            rows = [
                3: ".....k....k.....",
                4: "....k.k..k.k....",
                5: "..pp........pp..",
                6: "...kkkkkkkkkk...",
                7: "...krrrrrrrrk...",
                8: "....krroorrk....",
                9: ".....kooook.....",
                10: "......kkkk......",
            ]
        case .heart:
            let heart = [
                "....kk....kk....",
                "...kRRk..kRRk...",
                "..kRhRRkkRRRRk..",
                "..kRhRRRRRRRRk..",
                "..kRRRRRRRRRRk..",
                "...kRRRRRRRRk...",
                "....kRRRRRRk....",
                ".....kRRRRk.....",
                "......kRRk......",
                ".......kk.......",
            ]
            // Beats: one pixel up on the second frame.
            rows = Self.place(heart, top: frame == 0 ? 2 : 1)
        case .music:
            let note = [
                ".......NN.......",
                ".......NNN......",
                ".......N.NN.....",
                ".......N..NN....",
                ".......N...N....",
                ".......N........",
                "....NNNN........",
                "...NNNNN........",
                "...NNNN.........",
                "....NN..........",
            ]
            rows = Self.place(note, top: frame == 0 ? 2 : 1)
        case .exclaim:
            rows = [
                2: ".....kkkkkk.....",
                3: ".....kRRRRk.....",
                4: ".....kRRRRk.....",
                5: "......kRRk......",
                6: "......kRRk......",
                7: ".......kk.......",
                9: "......kkkk......",
                10: "......kRRk......",
                11: "......kkkk......",
            ]
        case .question:
            rows = [
                2: "......NNNN......",
                3: ".....NN..NN.....",
                4: ".....NN..NN.....",
                5: "........NN......",
                6: ".......NN.......",
                7: ".......NN.......",
                9: ".......NN.......",
                10: ".......NN.......",
            ]
        case .ellipsis:
            let dots = ["...KK...........", "...KK..KK.......", "...KK..KK..KK..."]
            let row = dots[min(max(frame, 0), 2)]
            rows = [7: row, 8: row]
        case .sleep:
            if frame == 0 {
                rows = [
                    3: "...NNNNN........",
                    4: "......NN........",
                    5: ".....NN.........",
                    6: "....NN..........",
                    7: "...NNNNN.NNNN...",
                    8: "...........N....",
                    9: "..........N.....",
                    10: ".........NNNN...",
                ]
            } else {
                rows = [
                    3: "...NNNNN........",
                    4: "......NN........",
                    5: ".....NN.........",
                    6: "....NN...NNNN...",
                    7: "...NNNNN...N....",
                    8: "..........N.....",
                    9: ".........NNNN...",
                ]
            }
        case .angry:
            rows = [
                3: ".....RR..RR.....",
                4: ".....RR..RR.....",
                5: "..RRRRr..rRRRR..",
                6: "..RRRr....rRRR..",
                8: "..RRRr....rRRR..",
                9: "..RRRRr..rRRRR..",
                10: ".....RR..RR.....",
                11: ".....RR..RR.....",
            ]
        case .sad:
            var face: [Int: String] = [
                4: ".....k....k.....",
                5: ".....k....k.....",
                8: "......kkkk......",
                9: ".....k....k.....",
            ]
            // A tear rolling down from the left eye.
            let tear = frame == 0 ? [6: "....B...........", 7: "...BB...........", 8: "...BB..........."]
                                  : [7: "....B...........", 8: "...BB...........", 9: "...BB..........."]
            for (y, line) in tear { face[y] = Self.merge(face[y], line) }
            rows = face
        case .sweat:
            let drop = [
                ".......dd.......",
                "......dBBd......",
                ".....dBBBBd.....",
                ".....dBlBBd.....",
                "....dBlBBBBd....",
                "....dBlBBBBd....",
                "....dBBBBBBd....",
                ".....dBBBBd.....",
                "......dddd......",
            ]
            rows = Self.place(drop, top: frame == 0 ? 2 : 3)
        }
        return (0..<side).map { rows[$0] ?? String(repeating: ".", count: side) }
    }

    private static func place(_ lines: [String], top: Int) -> [Int: String] {
        var out: [Int: String] = [:]
        for (i, line) in lines.enumerated() { out[top + i] = line }
        return out
    }

    /// Overlays `b` on `a` (non-'.' wins).
    private static func merge(_ a: String?, _ b: String) -> String {
        guard let a else { return b }
        return String(zip(a, b).map { $1 == "." ? $0 : $1 })
    }

    /// RGB for a map character (nil = transparent).
    static func color(_ c: Character) -> (UInt8, UInt8, UInt8)? {
        switch c {
        case "k", "K": (0x30, 0x30, 0x38)
        case "w": (0xF8, 0xF8, 0xF4)
        case "s": (0xCC, 0xCC, 0xD4)
        case "r": (0xB0, 0x28, 0x28)
        case "o": (0xF0, 0x88, 0x48)
        case "p": (0xF8, 0xA8, 0xB8)
        case "R": (0xE8, 0x38, 0x48)
        case "h": (0xFF, 0xD8, 0xDC)
        case "N": (0x28, 0x38, 0x78)
        case "B": (0x48, 0xA0, 0xF0)
        case "l": (0xE0, 0xF4, 0xFF)
        case "d": (0x28, 0x58, 0xA8)
        default: nil
        }
    }

    /// Balloon + glyph as a row-major map (top row first).
    static func composite(_ kind: EmoteKind, frame: Int) -> [String] {
        zip(balloon, glyph(kind, frame: frame)).map { merge($0, $1) }
    }

    /// RGBA bytes, row-major from the top (straight alpha, opaque or clear).
    static func rgba(_ kind: EmoteKind, frame: Int) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        for (y, line) in composite(kind, frame: frame).enumerated() {
            for (x, c) in line.enumerated() {
                guard let (r, g, b) = color(c) else { continue }
                let i = (y * side + x) * 4
                bytes[i] = r; bytes[i + 1] = g; bytes[i + 2] = b; bytes[i + 3] = 255
            }
        }
        return bytes
    }

    static func cgImage(_ kind: EmoteKind, frame: Int) -> CGImage? {
        let data = Data(rgba(kind, frame: frame)) as CFData
        guard let provider = CGDataProvider(data: data) else { return nil }
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

// MARK: - Views

/// The emotion bubble. Its tail is at the bottom-left, so place it up and to the
/// right of the Pokémon's head.
struct EmoteBalloon: View {
    let kind: EmoteKind
    var size: CGFloat = 16
    /// 0…1 loop phase for the little animations inside (Zz, notes, "…").
    var phase: Double = 0

    private static var images: [String: CGImage] = [:]

    private static func image(_ kind: EmoteKind, frame: Int) -> CGImage? {
        let key = "\(kind.rawValue)-\(frame)"
        if let cached = images[key] { return cached }
        let made = EmoteArt.cgImage(kind, frame: frame)
        images[key] = made
        return made
    }

    var body: some View {
        Group {
            if let cg = Self.image(kind, frame: EmoteArt.frame(kind, phase: phase)) {
                Image(decorative: cg, scale: 1)
                    .interpolation(.none)
                    .resizable()
            } else {
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A bubble that pops in from its tail and fades out on its own clock — for
/// one-shot reactions and the "!" when something shows up.
struct PoppingEmote: View {
    let reaction: PartnerReaction
    var size: CGFloat = 16
    var animated = true

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !animated)) { timeline in
            let now = animated ? timeline.date : reaction.at.addingTimeInterval(EmotePop.settleTime)
            if let pop = reaction.appearance(at: now) {
                EmoteBalloon(kind: reaction.kind, size: size,
                             phase: (now.timeIntervalSince(reaction.at) / 1.2).truncatingRemainder(dividingBy: 1))
                    .scaleEffect(pop.scale, anchor: UnitPoint(x: 0.25, y: 1))
                    .opacity(pop.opacity)
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }
}

/// A one-shot reaction while it lasts, otherwise the mood's own bubble (Zz while
/// asleep, a note while dancing…), otherwise nothing.
struct MoodBubble: View {
    var reaction: PartnerReaction?
    var mood: EmoteKind?
    var size: CGFloat = 16
    var animated = true

    var body: some View {
        Group {
            if let reaction, reaction.isShowing(at: Date()) {
                PoppingEmote(reaction: reaction, size: size, animated: animated)
                    .id(reaction.serial)
            } else if let mood {
                LoopingPhase(period: 1.6, curve: .linear, active: animated) { phase in
                    EmoteBalloon(kind: mood, size: size, phase: phase)
                }
                .transition(.scale(scale: 0.2, anchor: UnitPoint(x: 0.25, y: 1)).combined(with: .opacity))
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }
}
