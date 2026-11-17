//
//  BadgeArt.swift
//  PokeNotch
//
//  The real badges. Official badge artwork comes from the same PokéAPI sprites repo
//  as the Pokémon, downloaded once and pixelated to 24×24 (hard alpha edges, drawn
//  without smoothing) so it sits naturally next to the pixel-art sprites.
//

import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import os

nonisolated enum BadgeArt {
    static let pixelSize = 24
    static let remoteBase = "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/badges/"

    static var directory: URL { AppPaths.sprites.appendingPathComponent("badges", isDirectory: true) }

    static func pixelPath(_ id: Int) -> String {
        directory.appendingPathComponent("\(id)-px\(pixelSize).png").path
    }

    /// The pixelated badge if it's already on disk (cheap; safe in a view body).
    static func cachedPath(_ id: Int) -> String? {
        let path = pixelPath(id)
        return FileManager.default.fileExists(atPath: path) ? path : nil
    }

    /// Downloads + pixelates the badge once; nil offline.
    static func ensure(_ id: Int) async -> String? {
        if let cached = cachedPath(id) { return cached }
        guard let url = URL(string: remoteBase + "\(id).png"),
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let png = pixelate(data, size: pixelSize) else { return nil }
        AppPaths.ensureDirectory(directory)
        do {
            try png.write(to: URL(fileURLWithPath: pixelPath(id)), options: .atomic)
            return pixelPath(id)
        } catch {
            Log.cache.error("badge \(id) save failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// Downsamples to `size`×`size` and hardens alpha (no soft edges), like a sprite.
    static func pixelate(_ data: Data, size: Int) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        // Keep the aspect ratio, centered.
        let scale = min(Double(size) / Double(image.width), Double(size) / Double(image.height))
        let w = Double(image.width) * scale, h = Double(image.height) * scale
        ctx.draw(image, in: CGRect(x: (Double(size) - w) / 2, y: (Double(size) - h) / 2, width: w, height: h))
        guard let raw = ctx.data else { return nil }
        let pixels = raw.bindMemory(to: UInt8.self, capacity: size * size * 4)
        for i in 0..<(size * size) {
            let a = pixels[i * 4 + 3]
            if a < 110 {
                for c in 0..<4 { pixels[i * 4 + c] = 0 }
            } else if a < 255 {
                let f = 255.0 / Double(a)
                for c in 0..<3 { pixels[i * 4 + c] = UInt8(min(255, Double(pixels[i * 4 + c]) * f)) }
                pixels[i * 4 + 3] = 255
            }
        }
        guard let out = ctx.makeImage() else { return nil }
        let result = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(result, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, out, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return result as Data
    }
}

/// A gym's real badge. Earned = full color; not yet earned = a dim grey silhouette
/// (like an empty slot in the badge case). Falls back to the type medallion offline.
struct BadgeIcon: View {
    let gym: Gym
    var earned: Bool = true
    var size: CGFloat = 24

    @State private var loadedPath: String?

    var body: some View {
        let path = loadedPath ?? gym.badgeArtID.flatMap(BadgeArt.cachedPath)
        Group {
            if let path {
                SpriteImage(path: path, size: size)
                    .saturation(earned ? 1 : 0)
                    .brightness(earned ? 0 : -0.3)
                    .opacity(earned ? 1 : 0.4)
                    .shadow(color: earned ? TypePalette.color(gym.type).opacity(0.45) : .clear, radius: 3)
            } else {
                BadgeMedallion(type: gym.type, earned: earned, size: size)
            }
        }
        .frame(width: size, height: size)
        .task(id: gym.id) {
            guard loadedPath == nil, let id = gym.badgeArtID else { return }
            loadedPath = await BadgeArt.ensure(id)
        }
    }
}

/// The League trophy (Champion / Hall of Fame).
struct TrophyEmblem: View {
    var size: CGFloat = 24
    var earned: Bool = true

    var body: some View {
        Image(systemName: "trophy.fill")
            .font(.system(size: size * 0.8, weight: .bold))
            .foregroundStyle(earned
                             ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xFDE68A), Color(hex: 0xD97706)], startPoint: .top, endPoint: .bottom))
                             : AnyShapeStyle(Color.white.opacity(0.25)))
            .shadow(color: earned ? Color(hex: 0xF59E0B).opacity(0.5) : .clear, radius: 3)
            .frame(width: size, height: size)
    }
}
