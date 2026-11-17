//
//  SpriteTrimTests.swift
//  PokeNotchTests
//

import AppKit
import Testing
@testable import PokeNotch

struct SpriteTrimTests {
    /// 96×96 transparent canvas with an opaque 20×40 block (a "tall Pokémon").
    private func paddedPNG() -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 96, pixelsHigh: 96, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.clear.setFill()
        NSRect(x: 0, y: 0, width: 96, height: 96).fill()
        NSColor.red.setFill()
        NSRect(x: 30, y: 10, width: 20, height: 40).fill()
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])!
    }

    @Test func cropsToOpaqueBounds() throws {
        let trimmed = try #require(SpriteImage.trimTransparentPadding(paddedPNG()))
        #expect(trimmed.size.width == 20)
        #expect(trimmed.size.height == 40)
    }
}
