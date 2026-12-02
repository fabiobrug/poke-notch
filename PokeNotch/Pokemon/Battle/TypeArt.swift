//
//  TypeArt.swift
//  PokeNotch
//
//  The real type icons. Scarlet/Violet's official type labels (PokéAPI sprites repo)
//  are downloaded once; the white type symbol is cut out of each label so it can be
//  drawn on its own (the round icons of HOME/SV) as well as the full label.
//

import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import os

nonisolated enum TypeArt {
    static let remoteBase = "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/types/generation-ix/scarlet-violet/"

    /// PokéAPI type ids.
    static let ids: [String: Int] = [
        "normal": 1, "fighting": 2, "flying": 3, "poison": 4, "ground": 5, "rock": 6,
        "bug": 7, "ghost": 8, "steel": 9, "fire": 10, "water": 11, "grass": 12,
        "electric": 13, "psychic": 14, "ice": 15, "dragon": 16, "dark": 17, "fairy": 18,
    ]

    /// Scarlet/Violet's type colors, measured from the official labels.
    private static let colors: [String: UInt] = [
        "normal": 0x9FA19F, "fighting": 0xFF8000, "flying": 0x81B9EF, "poison": 0x9040CC,
        "ground": 0x915121, "rock": 0xAFA981, "bug": 0x91A119, "ghost": 0x704170,
        "steel": 0x60A1B8, "fire": 0xE62829, "water": 0x2980EF, "grass": 0x3FA129,
        "electric": 0xFAC000, "psychic": 0xEF4179, "ice": 0x3FD8FF, "dragon": 0x5061E1,
        "dark": 0x50413F, "fairy": 0xEF71EF,
    ]

    static func hex(_ type: String) -> UInt32 { UInt32(colors[type.lowercased()] ?? 0x9FA19F) }

    static func color(_ type: String) -> Color { Color(hex: colors[type.lowercased()] ?? 0x9FA19F) }

    /// Every SV label draws its symbol inside the same 30×30 square (x 15–44,
    /// y 5–34 of the 200×40 label); one pixel of margin around it.
    static let glyphBox = (x: 14, y: 4, size: 32)

    static var directory: URL { AppPaths.sprites.appendingPathComponent("types", isDirectory: true) }

    static func labelPath(_ id: Int) -> String { directory.appendingPathComponent("sv-\(id).png").path }
    static func glyphPath(_ id: Int) -> String { directory.appendingPathComponent("sv-\(id)-glyph.png").path }

    static func id(_ type: String) -> Int? { ids[type.lowercased()] }

    /// Label + symbol already on disk (cheap; safe in a view body).
    static func isCached(_ type: String) -> Bool {
        guard let id = id(type) else { return false }
        let fm = FileManager.default
        return fm.fileExists(atPath: labelPath(id)) && fm.fileExists(atPath: glyphPath(id))
    }

    /// Downloads the label and cuts out its symbol, once. False offline.
    @discardableResult
    static func ensure(_ type: String) async -> Bool {
        guard let id = id(type) else { return false }
        if isCached(type) { return true }
        guard let url = URL(string: remoteBase + "\(id).png"),
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let glyph = extractGlyph(data) else { return false }
        AppPaths.ensureDirectory(directory)
        do {
            try data.write(to: URL(fileURLWithPath: labelPath(id)), options: .atomic)
            try glyph.write(to: URL(fileURLWithPath: glyphPath(id)), options: .atomic)
            return true
        } catch {
            Log.cache.error("type art \(id) save failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// Warms all 18 types (first launch, snapshots).
    static func preloadAll() async {
        await withTaskGroup(of: Void.self) { group in
            for type in ids.keys { group.addTask { await ensure(type) } }
        }
    }

    /// Cuts the white symbol out of a label: each pixel's alpha is how far it moved
    /// from the label's flat background color toward white, so anti-aliased edges
    /// survive. Returns a white-on-transparent PNG (use it as a template image).
    static func extractGlyph(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let w = image.width, h = image.height
        let box = glyphBox
        guard w >= box.x + box.size, h >= box.y + box.size else { return nil }
        var src = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &src, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))

        // Background = the most common fully opaque color (the label's fill).
        var counts: [UInt32: Int] = [:]
        for i in 0..<(w * h) where src[i * 4 + 3] == 255 {
            counts[UInt32(src[i * 4]) << 16 | UInt32(src[i * 4 + 1]) << 8 | UInt32(src[i * 4 + 2]), default: 0] += 1
        }
        guard let bg = counts.max(by: { $0.value < $1.value })?.key else { return nil }
        let background = [Double(bg >> 16 & 0xFF), Double(bg >> 8 & 0xFF), Double(bg & 0xFF)]
        // Channels already near white can't tell symbol from fill (electric's red).
        let usable = (0..<3).filter { background[$0] < 235 }
        guard !usable.isEmpty else { return nil }

        let n = box.size
        var out = [UInt8](repeating: 0, count: n * n * 4)
        for y in 0..<n {
            for x in 0..<n {
                let s = ((box.y + y) * w + box.x + x) * 4
                guard src[s + 3] == 255 else { continue }
                let lift = usable.reduce(0.0) { acc, c in acc + (Double(src[s + c]) - background[c]) / (255 - background[c]) }
                let alpha = max(0, min(1, lift / Double(usable.count)))
                let a = UInt8((alpha * 255).rounded())
                let d = (y * n + x) * 4
                out[d] = a; out[d + 1] = a; out[d + 2] = a; out[d + 3] = a   // premultiplied white
            }
        }
        guard let outCtx = CGContext(data: &out, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                                     space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let glyph = outCtx.makeImage() else { return nil }
        let result = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(result, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, glyph, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return result as Data
    }

    /// Decoded label/symbol images (tiny; 36 at most).
    @MainActor private static var images: [String: NSImage] = [:]

    @MainActor static func image(_ path: String) -> NSImage? {
        if let cached = images[path] { return cached }
        guard let image = NSImage(contentsOfFile: path) else { return nil }
        images[path] = image
        return image
    }

    @MainActor static func glyph(_ type: String) -> NSImage? {
        guard let id = id(type), isCached(type) else { return nil }
        return image(glyphPath(id))
    }

    @MainActor static func label(_ type: String) -> NSImage? {
        guard let id = id(type), isCached(type) else { return nil }
        return image(labelPath(id))
    }
}

/// A type's symbol alone (leaf, flame, dragon head…), tinted. Empty until the art
/// has been downloaded once.
struct TypeGlyph: View {
    let type: String
    var size: CGFloat = 12
    var color: Color = .white

    @State private var ready = false

    var body: some View {
        Group {
            if (ready || TypeArt.isCached(type)), let glyph = TypeArt.glyph(type) {
                Image(nsImage: glyph)
                    .renderingMode(.template)
                    .interpolation(.high)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(color)
            } else {
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .task(id: type) {
            guard !TypeArt.isCached(type) else { return }
            ready = await TypeArt.ensure(type)
        }
    }
}

/// The round type icon of HOME / Scarlet & Violet: the type's color with its white
/// symbol.
struct TypeIcon: View {
    let type: String
    var size: CGFloat = 16

    var body: some View {
        ZStack {
            Circle().fill(TypeArt.color(type))
            TypeGlyph(type: type, size: size * 0.64)
                .shadow(color: .black.opacity(0.18), radius: 0.5, y: 0.5)
        }
        .frame(width: size, height: size)
        .help(type.capitalized)
    }
}
