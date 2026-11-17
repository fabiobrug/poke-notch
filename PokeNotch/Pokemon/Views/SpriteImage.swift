//
//  SpriteImage.swift
//  PokeNotch
//
//  Renders a cached pixel-art sprite from a local path with crisp (non-interpolated)
//  scaling and a graceful placeholder. Decodes off the main thread; no broken images.
//

import SwiftUI

struct SpriteImage: View {
    let path: String?
    var size: CGFloat = 28
    /// Crop the sprite's transparent padding so the creature itself fills `size`
    /// (tight spots like the collapsed notch, where every point of height counts).
    var trimmed = false
    /// Draw only the outline-filled shape (Pokédex "seen", unknown opponents).
    var silhouette = false

    @State private var image: NSImage?

    /// Decoded sprites shared across every grid, so scrolling back (or reopening a
    /// tab) never re-reads and re-decodes the PNG.
    private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 600
        return cache
    }()

    var body: some View {
        ZStack {
            if let image = image ?? cacheKey.flatMap({ Self.cache.object(forKey: $0) }) {
                if silhouette {
                    Image(nsImage: image)
                        .renderingMode(.template)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(Color(white: 0.16))
                } else {
                    Image(nsImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                }
            } else {
                PlaceholderSprite()
            }
        }
        .frame(width: size, height: size)
        .task(id: cacheKey) {
            if let key = cacheKey, let cached = Self.cache.object(forKey: key) {
                image = cached
                return
            }
            image = await Self.loadImage(path, trimmed: trimmed)
            if let key = cacheKey, let image { Self.cache.setObject(image, forKey: key) }
        }
    }

    private var cacheKey: NSString? {
        path.map { (trimmed ? $0 + "#trimmed" : $0) as NSString }
    }

    /// Synchronously warms the cache (previews/snapshots, where `.task` never runs).
    static func preload(_ path: String) {
        guard cache.object(forKey: path as NSString) == nil, let image = NSImage(contentsOfFile: path) else { return }
        cache.setObject(image, forKey: path as NSString)
    }

    private static func loadImage(_ path: String?, trimmed: Bool) async -> NSImage? {
        guard let data = await loadData(path) else { return nil }
        guard trimmed else { return NSImage(data: data) }
        return await Task.detached(priority: .utility) { trimTransparentPadding(data) }.value ?? NSImage(data: data)
    }

    /// Crops fully transparent rows/columns around the sprite.
    nonisolated static func trimTransparentPadding(_ data: Data) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let w = cg.width, h = cg.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in 0..<h {
            for x in 0..<w where pixels[(y * w + x) * 4 + 3] > 8 {
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        // The bitmap buffer is bottom-up relative to CGImage cropping coordinates.
        let rect = CGRect(x: minX, y: h - 1 - maxY, width: maxX - minX + 1, height: maxY - minY + 1)
        guard let cropped = cg.cropping(to: rect) else { return nil }
        return NSImage(cgImage: cropped, size: NSSize(width: cropped.width, height: cropped.height))
    }

    private static func loadData(_ path: String?) async -> Data? {
        guard let path else { return nil }
        return await Task.detached(priority: .utility) {
            guard FileManager.default.fileExists(atPath: path) else { return nil }
            return try? Data(contentsOf: URL(fileURLWithPath: path))
        }.value
    }
}

/// Shown while a sprite is missing/loading. A neutral silhouette, never a broken image.
struct PlaceholderSprite: View {
    var body: some View {
        Image(systemName: "circle.dashed")
            .resizable()
            .scaledToFit()
            .foregroundStyle(.secondary.opacity(0.5))
            .padding(2)
    }
}
