//
//  GymArt.swift
//  PokeNotch
//
//  Pixel art for what you build in your gym, drawn in code (no downloads): the
//  equipment, the healing machine, the candy plants, small icons for the Build
//  screen, and who trains at a gym of each type. One picture per sprite, kept.
//

import SwiftUI

// MARK: - Little pixel pictures

/// A picture written as rows of letters. `t` / `T` take the gym's color.
nonisolated struct PixelArt: Sendable {
    let id: String
    let rows: [String]
    var width: Int { rows.map(\.count).max() ?? 0 }
    var height: Int { rows.count }

    private static let palette: [Character: UInt32] = [
        "k": 0x10141E, "w": 0xF6F8FB, "g": 0xB4BFCE, "G": 0x6C788C, "d": 0x3A4558,
        "r": 0xE5432D, "R": 0xA32A1B, "b": 0x3D9BE9, "B": 0x24619F, "c": 0xA6EEF2,
        "y": 0xF5CB5C, "Y": 0xB98522, "o": 0xE88A35, "n": 0xB07B45, "N": 0x74502B,
        "v": 0x62C065, "V": 0x2F7F41, "p": 0xF58DB5, "P": 0xC44F80, "s": 0xF3CBA4,
    ]

    /// `gray`: not built yet.
    func rgba(tint: UInt32, gray: Bool = false) -> [UInt8] {
        let w = width
        var bytes = [UInt8](repeating: 0, count: w * height * 4)
        for (y, row) in rows.enumerated() {
            for (x, c) in row.enumerated() {
                let hex: UInt32? = c == "t" ? tint : (c == "T" ? Self.shade(tint, 0.62) : Self.palette[c])
                guard var hex else { continue }
                if gray {
                    let l = (0.3 * Double(hex >> 16 & 0xFF) + 0.59 * Double(hex >> 8 & 0xFF) + 0.11 * Double(hex & 0xFF)) * 0.5
                    hex = UInt32(l) << 16 | UInt32(l * 1.08) << 8 | UInt32(l * 1.25)
                }
                let i = (y * w + x) * 4
                bytes[i] = UInt8(hex >> 16 & 0xFF); bytes[i + 1] = UInt8(hex >> 8 & 0xFF)
                bytes[i + 2] = UInt8(hex & 0xFF); bytes[i + 3] = 255
            }
        }
        return bytes
    }

    static func shade(_ hex: UInt32, _ k: Double) -> UInt32 {
        func part(_ shift: UInt32) -> UInt32 { UInt32(min(255, Double(hex >> shift & 0xFF) * k)) << shift }
        return part(16) | part(8) | part(0)
    }

    func cgImage(tint: UInt32, gray: Bool = false) -> CGImage? {
        guard width > 0, let provider = CGDataProvider(data: Data(rgba(tint: tint, gray: gray)) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

/// One of those pictures on screen, `scale` points per pixel.
struct PixelArtView: View {
    let art: PixelArt
    var tint: UInt32 = 0x9FA19F
    var scale: CGFloat = 1
    var gray = false

    private static var cache: [String: CGImage] = [:]

    private var image: CGImage? {
        let key = "\(art.id)-\(tint)-\(gray)"
        if let hit = Self.cache[key] { return hit }
        let made = art.cgImage(tint: tint, gray: gray)
        Self.cache[key] = made
        return made
    }

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1).interpolation(.none).resizable()
            } else {
                Color.clear
            }
        }
        .frame(width: CGFloat(art.width) * scale, height: CGFloat(art.height) * scale)
        .accessibilityHidden(true)
    }
}

// MARK: - The pictures

nonisolated enum GymArt {
    /// The photo button.
    static let camera = PixelArt(id: "camera", rows: [
        "....www....",
        "wwwwwwwwwww",
        "wwww...ww.w",
        "www.www.www",
        "ww.ww.ww.ww",
        "ww.w.w.w.ww",
        "ww.ww.ww.ww",
        "www.www.www",
        "wwwwwwwwwww",
    ])
    // Training hall
    static let bag = PixelArt(id: "bag", rows: [
        "kkkkkkkkkkkkkk",
        "kGgggggggggGGk",
        "kGkkkkkkkkgkkk",
        "kGk......kgk..",
        "kGk.....kkkkk.",
        "kGk....krrrrrk",
        "kGk....krwrrRk",
        "kGk....krwrrRk",
        "kGk....krrrrRk",
        "kGk....kwwwwgk",
        "kGk....kwwwwgk",
        "kGk....krrrrRk",
        "kGk....krrrrRk",
        "kGk....krrrRRk",
        "kGk....kRRRRRk",
        "kGk.....kkkkk.",
        "kGk...........",
        "kGk...........",
        "kGk...........",
        "kGkkkk........",
        "kGGGGgkk......",
        "kkkkkkkkk.....",
    ])
    static let weights = PixelArt(id: "weights", rows: [
        ".kkk..............kkk.",
        "kGGdk............kGGdk",
        "kGgdkk..........kkGgdk",
        "kGgdkGkkkkkkkkkkGkGgdk",
        "kGgdkGkggggggggkGkGgdk",
        "kGgdkGkkkkkkkkkkGkGgdk",
        "kGgdkk..k....k..kkGgdk",
        "kGGdk..kGk..kGk..kGGdk",
        ".kkk...kGk..kGk...kkk.",
        ".....kkkGkkkkGkkk.....",
        ".....kGGGGGGGGGGk.....",
        ".....kkkkkkkkkkkk.....",
    ])
    static let machine = PixelArt(id: "machine", rows: [
        "....kkkkkkkk....",
        "...kcccccccck...",
        "...kcwcccccck...",
        "...kccccvvcck...",
        "...kccvvccvck...",
        "...kvvcccccck...",
        "....kkkkkkkk....",
        "......kggk......",
        "..kkkkkGGkkkkk..",
        ".kGGGGGGGGGGGGk.",
        ".kkkkkkkkkkkkkk.",
        "...kGk....kGk...",
        "...kGk....kGk...",
        "...kGk....kGk...",
        "kkkkkkkkkkkkkkkk",
        "kdtdtdtdtdtdtddk",
        "kddddddddddddddk",
        "kkkkkkkkkkkkkkkk",
    ])

    // Healing room
    static let firstAid = PixelArt(id: "firstAid", rows: [
        "......kkkk......",
        ".....kGGGGk.....",
        ".kkkkkkkkkkkkkk.",
        ".kwwwwwrrwwwwgk.",
        ".kwwwwwrrwwwwgk.",
        ".kwwwrrrrrrwwgk.",
        ".kwwwrrrrrrwwgk.",
        ".kwwwwwrrwwwwgk.",
        ".kwwwwwrrwwwwgk.",
        ".kggggggggggggk.",
        "kkkkkkkkkkkkkkkk",
        "knnnnnnnnnnnnnNk",
        "kkkkkkkkkkkkkkkk",
        ".kNk........kNk.",
        ".kNk........kNk.",
        ".kkk........kkk.",
    ])
    static let healer = PixelArt(id: "healer", rows: [
        "....kkkkkkkkkkkkkk....",
        "...kcccccccccccccck...",
        "..kcwcccccccccccccck..",
        "..kckkkckkkckkkckkck..",
        "..kkrrrkrrrkrrrkrrrk..",
        "..kkrwrkrwrkrwrkrwrk..",
        "..kkwwwkwwwkwwwkwwwk..",
        "..kckkkckkkckkkckkck..",
        ".kkkkkkkkkkkkkkkkkkkk.",
        ".kwwwwwwwwwwwwwwwwwgk.",
        ".kwrrwwwwwwwwwwwkbbgk.",
        ".kwrrwwwwwwwwwwwkbbgk.",
        ".kwwwwwwwwwwwwwwwwwgk.",
        ".kgggggggggggggggggGk.",
        ".kkkkkkkkkkkkkkkkkkkk.",
        ".kpppppppppppppppppPk.",
        ".kpppppppppppppppppPk.",
        ".kPPPPPPPPPPPPPPPPPPk.",
        "kkkkkkkkkkkkkkkkkkkkkk",
    ])
    static let clinic = PixelArt(id: "clinic", rows: [
        "..........kkkkkkkkkkkk..........",
        ".........kwwwwwrrwwwwgk.........",
        ".........kwwwrrrrrrwwgk.........",
        ".........kwwwwwrrwwwwgk.........",
        ".........kkkkkkkkkkkkkk.........",
        "....kkkkkkkkkkkkkkkkkkkkkkkk....",
        "...kcccccccccccccccccccccccck...",
        "..kcwccccccccccccccccccccccck...",
        "..kckkkckkkckkkckkkckkkckkkck...",
        "..kkrrrkrrrkrrrkrrrkrrrkrrrkk...",
        "..kkrwrkrwrkrwrkrwrkrwrkrwrkk...",
        "..kkwwwkwwwkwwwkwwwkwwwkwwwkk...",
        "..kckkkckkkckkkckkkckkkckkkck...",
        ".kkkkkkkkkkkkkkkkkkkkkkkkkkkkkk.",
        ".kwwwwwwwwwwwwwwwwwwwwwwwwwwwgk.",
        ".kwrrwwwvvwwwwwwwwwwwwwwkcccbgk.",
        ".kwrrwwwvvwwwwwwwwwwwwwwkcccbgk.",
        ".kwwwwwwwwwwwwwwwwwwwwwwkkkkkgk.",
        ".kggggggggggggggggggggggggggggk.",
        ".kkkkkkkkkkkkkkkkkkkkkkkkkkkkkk.",
        ".kppppppppppppppppppppppppppPPk.",
        ".kppppppppppppppppppppppppppPPk.",
        ".kPPPPPPPPPPPPPPPPPPPPPPPPPPPPk.",
        "kkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkk",
    ])

    // Candy garden
    static let pot = PixelArt(id: "pot", rows: [
        "....vvv.....",
        "..vvVvvv....",
        ".vvppvvVv...",
        ".vVpPvvppv..",
        "..vvvVvpPv..",
        "...vvvvvv...",
        ".....V......",
        ".kkkkkkkkkk.",
        ".koooooooNk.",
        "..koooooNk..",
        "..koooooNk..",
        "...kkkkkk...",
    ])
    static let bush = PixelArt(id: "bush", rows: [
        "......vvvvv.......",
        "....vvvvVvvvv.....",
        "..vvvppvvvvyyvv...",
        ".vvVvpPvVvvyYvvv..",
        ".vvvvvvvvvvvvvVv..",
        "vvbbvvvppvvvbbvvv.",
        "vvbBvVvpPvvvbBvVv.",
        ".vvvvvvvvvVvvvvv..",
        "..VvvvVvvvvvvVv...",
        ".kkkkkkkkkkkkkkk..",
        ".knnnnnnnnnnnnNk..",
        ".knNnnNnnNnnNnNk..",
        ".kkkkkkkkkkkkkkk..",
    ])
    static let hedge = PixelArt(id: "hedge", rows: [
        "....vvvv......vvvvv.....vvvv....",
        "..vvvVvvvv..vvvVvvvv..vvvVvvvv..",
        ".vvppvvvyyvvvvbbvvvppvvvyyvvvvv.",
        "vvVpPvvvyYvVvvbBvvvpPvVvyYvvVvvv",
        "vvvvvVvvvvvvvvvvvVvvvvvvvvvvvvvv",
        "vyyvvvvbbvvppvvvvvvyyvvvbbvvppvv",
        "vyYvVvvbBvvpPvVvvvvyYvVvbBvvpPvv",
        "vvvvvvvvvvvvvvvvvvvvvvvvvvvvvvvv",
        ".VvvvVvvvvVvvvvVvvvvVvvvvVvvvvV.",
        "kkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkk",
        "knnnNnnnnNnnnnNnnnnNnnnnNnnnnNNk",
        "kNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNk",
        "kkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkk",
    ])

    // The statue's base
    static let pedestal = PixelArt(id: "pedestal", rows: [
        "..kkkkkkkkkkkkkkkkkkkkkkkkkkkk..",
        "..kyyyyyyyyyyyyyyyyyyyyyyyyYYk..",
        "..kYYYYYYYYYYYYYYYYYYYYYYYYYYk..",
        ".kkkkkkkkkkkkkkkkkkkkkkkkkkkkkk.",
        "...kwggggggggggggggggggggGGdk...",
        "...kwggggggggggggggggggggGGdk...",
        "...kwgggkkkkkkkkkkkkkkgggGGdk...",
        "...kwgggkttttttttttttkgggGGdk...",
        "...kwgggktwtwwtwwwtwtkgggGGdk...",
        "...kwgggkttttttttttttkgggGGdk...",
        "...kwgggkTTTTTTTTTTTTkgggGGdk...",
        "...kwgggkkkkkkkkkkkkkkgggGGdk...",
        "...kwggggggggggggggggggggGGdk...",
        "...kwggggggggggggggggggggGGdk...",
        "...kwggggggggggggggggggggGGdk...",
        ".kkkkkkkkkkkkkkkkkkkkkkkkkkkkkk.",
        ".kggggggggggggggggggggggggGGGdk.",
        "kkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkk",
        "kGGGGGGGGGGGGGGGGGGGGGGGGGGGdddk",
        "kkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkk",
    ])

    /// The World Championship's trophy, on its stand.
    static let trophy = PixelArt(id: "trophy", rows: [
        "...kkkkkkkkkkk...",
        "...kyyyyyyyyYk...",
        ".kkkwyyyyyyYYkkk.",
        "kyykwyyyyyyYYkYYk",
        "kykkwyyyyyyYYkkYk",
        "kyk.kwyyyyYYk.kYk",
        "kyykkwyyyyYYkkYYk",
        ".kyykkwyyYYkkYYk.",
        "..kkk.kwyYk.kkk..",
        ".......kyk.......",
        ".......kyk.......",
        "......kyYYk......",
        ".....kyyyYYk.....",
        "....kkkkkkkkk....",
        "....kNnnnnNNk....",
        "....kNttttTNk....",
        "....kNnnnnNNk....",
        "..kkkkkkkkkkkkk..",
        "..kwgggggggGGGk..",
        "..kkkkkkkkkkkkk..",
        "...kwgggggGGdk...",
        "...kwgggggGGdk...",
        "...kwgggggGGdk...",
        "..kkkkkkkkkkkkk..",
        "..kgggggggGGGdk..",
        "..kkkkkkkkkkkkk..",
    ])

    // Icons that aren't equipment
    static let courtIcon = PixelArt(id: "courtIcon", rows: [
        "....................",
        ".kkkkkkkkkkkkkkkkkk.",
        ".kttttttttwttttttttk",
        ".ktwwwwwwwwwwwwwwwtk",
        ".ktwtttttwwwtttttwtk",
        ".ktwttttwtwtwttttwtk",
        ".kwwwwwwtwwwtwwwwwwk",
        ".ktwttttwtwtwttttwtk",
        ".ktwtttttwwwtttttwtk",
        ".ktwwwwwwwwwwwwwwwtk",
        ".kttttttttwttttttttk",
        ".kTTTTTTTTTTTTTTTTTk",
        ".kkkkkkkkkkkkkkkkkk.",
        "....................",
    ])
    static let standsIcon = PixelArt(id: "standsIcon", rows: [
        "..kkk...kkk...kkk...",
        "..ksk...ksk...ksk...",
        ".krrrk.kbbbk.kyyyk..",
        "kkkkkkkkkkkkkkkkkkk.",
        "knnnnnnnnnnnnnnnnNk.",
        "kkkkkkkkkkkkkkkkkkkk",
        "...kkk...kkk...kkk..",
        "...ksk...ksk...ksk..",
        "..kvvvk.kpppk.krrrk.",
        "kkkkkkkkkkkkkkkkkkkk",
        "knnnnnnnnnnnnnnnnnNk",
        "knNnnnnNnnnnNnnnnNNk",
        "kkkkkkkkkkkkkkkkkkkk",
    ])
    static let crewIcon = PixelArt(id: "crewIcon", rows: [
        "......kkkkkk......",
        ".....krrrrrrk.....",
        "....krrwwwwrrk....",
        "....kkkkkkkkkkk...",
        "....kssssssssk....",
        "....ksksssksk.....",
        "....kssssssssk....",
        ".....kssssssk.....",
        "...kkkkkkkkkkkk...",
        "..kttttwwwwttttk..",
        ".ksktttTwwTtttksk.",
        ".ksktttTwwTtttksk.",
        ".kkktttTTTTtttkkk.",
        "...kttttttttttk...",
        "...kkkkkkkkkkkk...",
    ])

    /// What a part looks like in the Build screen.
    static func icon(_ part: GymPart, level: Int) -> PixelArt {
        switch part {
        case .floor: courtIcon
        case .stands: standsIcon
        case .training: [bag, bag, weights, machine][min(3, max(0, level))]
        case .crew: crewIcon
        case .healing: [firstAid, firstAid, healer, clinic][min(3, max(0, level))]
        case .garden: [pot, pot, bush, hedge][min(3, max(0, level))]
        }
    }

    /// Who trains at a gym of this type (never a rival's look).
    static func crew(type: String) -> [String] {
        switch type {
        case "fire": ["kindler-gen3", "punkgirl", "guitarist-gen4"]
        case "water": ["fisherman-gen4", "swimmerf-gen4", "swimmer-gen4"]
        case "grass": ["aromalady-gen6", "gardener", "pokemonranger-gen4"]
        case "electric": ["engineer-gen3", "guitarist-gen4", "punkguy"]
        case "ice": ["skierf-gen4dp", "acetrainerf-gen4dp", "backpackerf"]
        case "fighting": ["blackbelt-gen4", "battlegirl-gen4", "blackbelt-gen6"]
        case "poison": ["scientist-gen4", "punkgirl", "punkguy"]
        case "ground": ["hiker-gen4", "worker-gen6", "pokemonranger-gen6"]
        case "flying": ["birdkeeper-gen4dp", "parasollady-gen4", "cyclist-gen4"]
        case "psychic": ["psychic-gen4", "psychicf-gen4", "channeler-gen3"]
        case "bug": ["bugcatcher-gen4dp", "lass-gen4", "youngster-gen4"]
        case "rock": ["hiker-gen6", "worker-gen6", "backpackerf"]
        case "ghost": ["channeler-gen3", "hexmaniac-gen3", "kimonogirl"]
        case "dragon": ["dragontamer-gen3", "acetrainerf-gen6", "dragontamer-gen6"]
        case "dark": ["punkguy", "punkgirl", "guitarist-gen4"]
        case "steel": ["worker-gen6", "scientist-gen4", "engineer-gen3"]
        case "fairy": ["lady-gen4", "beauty-gen6", "parasollady-gen4"]
        default: ["youngster-gen4", "lass-gen4", "pokemonranger-gen6"]
        }
    }
}

// MARK: - The golden statue

/// The region's legend in gold (a dark shape until you raise it).
struct GoldenStatue: View {
    let species: Int
    var height: CGFloat = 40
    var maxWidth: CGFloat = 60
    var raised = true
    @EnvironmentObject private var game: GameStore
    @State private var path: String?

    var body: some View {
        let shown = path ?? GymStatue.cachedSprite(species)
        Group {
            if let shown, let image = StatueArt.image(at: shown, gold: raised) {
                let aspect = image.size.width / max(1, image.size.height)
                let width = min(maxWidth, height * aspect)
                Image(nsImage: image).interpolation(.none).resizable()
                    .frame(width: width, height: width / max(0.01, aspect))
            } else {
                Color.clear.frame(width: height * 0.8, height: height)
            }
        }
        .frame(maxHeight: height, alignment: .bottom)
        .task(id: species) {
            guard GymStatue.cachedSprite(species) == nil else { return }
            path = await game.statueSprite(species)
        }
        .accessibilityHidden(true)
    }
}

/// A sprite cast in gold, or as a dark shape. Made once per statue and kept.
enum StatueArt {
    private static var cache: [String: NSImage] = [:]

    static func image(at path: String, gold: Bool) -> NSImage? {
        let key = "\(path)-\(gold)"
        if let hit = cache[key] { return hit }
        guard let data = FileManager.default.contents(atPath: path),
              let sprite = SpriteImage.trimTransparentPadding(data),
              let source = sprite.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let made = cast(source, gold: gold) else { return nil }
        let image = NSImage(cgImage: made, size: NSSize(width: made.width, height: made.height))
        cache[key] = image
        return image
    }

    /// Dark, mid and light gold by how bright each pixel was.
    nonisolated static func cast(_ source: CGImage, gold: Bool) -> CGImage? {
        let w = source.width, h = source.height
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(source, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let data = ctx.data else { return nil }
        let p = data.bindMemory(to: UInt8.self, capacity: w * h * 4)
        let ramp: [(Double, Double, Double)] = [(58, 34, 6), (150, 98, 22), (226, 164, 44), (255, 222, 120), (255, 248, 214)]
        for i in stride(from: 0, to: w * h * 4, by: 4) where p[i + 3] > 8 {
            let l = (0.3 * Double(p[i]) + 0.59 * Double(p[i + 1]) + 0.11 * Double(p[i + 2])) / 255
            let t = min(0.999, pow(l, 0.75)) * Double(ramp.count - 1)
            let a = ramp[Int(t)], b = ramp[Int(t) + 1], f = t - Double(Int(t))
            p[i] = gold ? UInt8(a.0 + (b.0 - a.0) * f) : 52
            p[i + 1] = gold ? UInt8(a.1 + (b.1 - a.1) * f) : 64
            p[i + 2] = gold ? UInt8(a.2 + (b.2 - a.2) * f) : 88
            p[i + 3] = 255
        }
        return ctx.makeImage()
    }
}

extension GymStatue {
    /// The legend's sprite if it's already on disk.
    static func cachedSprite(_ species: Int) -> String? {
        let p = AppPaths.sprites.appendingPathComponent("normal/\(species).png").path
        return FileManager.default.fileExists(atPath: p) ? p : nil
    }
}

extension GameStore {
    /// Downloads it once; nil offline.
    func statueSprite(_ species: Int) async -> String? {
        try? await repository.resolve(idOrName: String(species), shiny: false).spriteLocalPath
    }
}
