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
    /// Stand the creature on the bottom edge of the frame: PNG sprites carry
    /// transparent space under the feet (a Geodude sits mid-canvas), which made
    /// Pokémon look like they hover over their platform. Grounded sprites are
    /// shifted down by exactly that empty space, keeping their relative size.
    var grounded = false

    /// The decoded image with the sprite it's for. Grids reuse a view for another
    /// Pokémon (the PC Box's slots when you change boxes): an image kept on its
    /// own showed the previous Pokémon until the new one loaded.
    @State private var loaded: Loaded?
    /// Set once the ground metrics are measured, to redraw. The value drawn always
    /// comes from `groundCache` for the current sprite, never a previous one's.
    @State private var ground: Ground?

    private struct Loaded {
        let key: NSString
        let image: NSImage
    }

    /// The image for the current path, if it's decoded.
    private var shownImage: NSImage? {
        if let loaded, loaded.key == cacheKey { return loaded.image }
        return cacheKey.flatMap { Self.cache.object(forKey: $0) }
    }

    /// Empty space under the creature (fraction of the image height) and the
    /// image's height/width ratio.
    nonisolated struct Ground: Sendable, Equatable {
        var bottomPad: CGFloat
        var aspect: CGFloat
    }

    /// Ground metrics per sprite, measured once.
    private static var groundCache: [String: Ground] = [:]

    /// Decoded sprites shared across every grid, so scrolling back (or reopening a
    /// tab) never re-reads and re-decodes the PNG.
    private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 600
        return cache
    }()

    var body: some View {
        ZStack {
            if let image = shownImage {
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
        .offset(y: groundShift)
        .frame(width: size, height: size)
        .task(id: cacheKey) {
            let image: NSImage?
            if let key = cacheKey, let cached = Self.cache.object(forKey: key) {
                image = cached
            } else {
                image = await Self.loadImage(path, trimmed: trimmed)
                if let key = cacheKey, let image { Self.cache.setObject(image, forKey: key) }
            }
            if let key = cacheKey, let image { loaded = Loaded(key: key, image: image) } else { loaded = nil }
            guard grounded, let key = cacheKey as String? else { return }
            if let cached = Self.groundCache[key] { ground = cached; return }
            var measured: Ground?
            if trimmed, let image {
                // Trimmed sprites have no padding: only the letterbox matters.
                measured = Ground(bottomPad: 0, aspect: image.size.height / max(1, image.size.width))
            } else if let data = await Self.loadData(path) {
                measured = await Task.detached(priority: .utility) { Self.groundMetrics(data) }.value
            }
            if let measured { Self.groundCache[key] = measured }
            ground = measured
        }
    }

    /// How far to push the sprite down so its lowest pixel meets the frame's bottom.
    private var groundShift: CGFloat {
        guard grounded, let g = cacheKey.flatMap({ Self.groundCache[$0 as String] }) else { return 0 }
        // scaledToFit: a wide sprite is letterboxed (centered) inside the square frame.
        let shown = g.aspect >= 1 ? size : size * g.aspect
        return ((size - shown) / 2 + g.bottomPad * shown).rounded()
    }

    /// Measures the transparent rows under the creature.
    nonisolated static func groundMetrics(_ data: Data) -> Ground? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let w = cg.width, h = cg.height
        guard w > 0, h > 0 else { return nil }
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        // Buffer rows run top → bottom: find the lowest row with an opaque pixel.
        var lowest = -1
        for y in stride(from: h - 1, through: 0, by: -1) {
            if (0..<w).contains(where: { pixels[(y * w + $0) * 4 + 3] > 8 }) { lowest = y; break }
        }
        guard lowest >= 0 else { return nil }
        return Ground(bottomPad: CGFloat(h - 1 - lowest) / CGFloat(h), aspect: CGFloat(h) / CGFloat(w))
    }

    private var cacheKey: NSString? {
        path.map { (trimmed ? $0 + "#trimmed" : $0) as NSString }
    }

    /// Synchronously warms the cache (previews/snapshots, where `.task` never runs).
    static func preload(_ path: String) {
        guard cache.object(forKey: path as NSString) == nil, let image = NSImage(contentsOfFile: path) else { return }
        cache.setObject(image, forKey: path as NSString)
    }

    /// The trimmed image if it's decoded already (cheap; safe in a view body).
    static func cachedTrimmed(_ path: String) -> NSImage? {
        cache.object(forKey: (path + "#trimmed") as NSString)
    }

    /// The trimmed image, decoding it once (shared with every trimmed SpriteImage).
    static func trimmedImage(_ path: String) async -> NSImage? {
        if let hit = cachedTrimmed(path) { return hit }
        guard let image = await loadImage(path, trimmed: true) else { return nil }
        cache.setObject(image, forKey: (path + "#trimmed") as NSString)
        return image
    }

    /// Same for the trimmed variant (snapshots of views that use `trimmed: true`).
    static func preloadTrimmed(_ path: String) {
        let key = (path + "#trimmed") as NSString
        guard cache.object(forKey: key) == nil, let data = FileManager.default.contents(atPath: path),
              let image = trimTransparentPadding(data) ?? NSImage(data: data) else { return }
        cache.setObject(image, forKey: key)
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

    fileprivate static func loadData(_ path: String?) async -> Data? {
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
