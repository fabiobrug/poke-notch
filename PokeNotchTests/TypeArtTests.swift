import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import PokeNotch

struct TypeArtTests {
    /// A fake 200×40 SV label: grass-green fill, a white square inside the symbol box,
    /// one pixel halfway between fill and white.
    private func makeLabel() -> Data {
        let w = 200, h = 40
        var px = [UInt8](repeating: 0, count: w * h * 4)
        func set(_ x: Int, _ y: Int, _ r: UInt8, _ g: UInt8, _ b: UInt8) {
            let i = (y * w + x) * 4
            px[i] = r; px[i + 1] = g; px[i + 2] = b; px[i + 3] = 255
        }
        for y in 0..<h { for x in 0..<w { set(x, y, 0x3F, 0xA1, 0x29) } }
        for y in 10..<20 { for x in 20..<30 { set(x, y, 255, 255, 255) } }
        set(40, 30, 0x9F, 0xD0, 0x94)   // ~50% toward white
        let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let out = NSMutableData()
        let dest = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
        CGImageDestinationFinalize(dest)
        return out as Data
    }

    private func alphas(_ png: Data) -> (n: Int, a: [UInt8]) {
        let img = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithData(png as CFData, nil)!, 0, nil)!
        let n = img.width
        var px = [UInt8](repeating: 0, count: n * n * 4)
        let ctx = CGContext(data: &px, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: n, height: n))
        return (n, stride(from: 3, to: px.count, by: 4).map { px[$0] })
    }

    @Test func cutsTheWhiteSymbolOutOfTheLabel() throws {
        let glyph = try #require(TypeArt.extractGlyph(makeLabel()))
        let (n, a) = alphas(glyph)
        #expect(n == TypeArt.glyphBox.size)
        let box = TypeArt.glyphBox
        func alpha(_ x: Int, _ y: Int) -> UInt8 { a[(y - box.y) * n + (x - box.x)] }
        #expect(alpha(25, 15) == 255)          // symbol
        #expect(alpha(16, 30) == 0)            // label fill
        #expect((110...145).contains(alpha(40, 30)))   // anti-aliased edge kept
    }

    @Test func everyTypeHasArt() {
        #expect(TypeArt.ids.count == 18)
        #expect(Set(TypeArt.ids.values) == Set(1...18))
    }
}
