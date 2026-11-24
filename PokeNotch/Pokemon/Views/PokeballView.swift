//
//  PokeballView.swift
//  PokeNotch
//
//  The drawn Poké Ball family, flat like the handheld sprites: two halves with
//  one shade band and one highlight, the black band and the button. The capture
//  animation drives the lid (swings open on its back hinge, or flies off on a
//  break-out), the button light (blinks red while rocking, flashes on the click)
//  and the sealed look after a catch.
//

import SwiftUI

nonisolated enum PokeballStyle: String, CaseIterable, Sendable {
    case poke, great, ultra, master, premier

    var displayName: String {
        switch self {
        case .poke: "Poké Ball"
        case .great: "Great Ball"
        case .ultra: "Ultra Ball"
        case .master: "Master Ball"
        case .premier: "Premier Ball"
        }
    }

    /// The battle text for the throw, with the right article.
    var throwLine: String {
        switch self {
        case .master: "You threw the Master Ball!"
        case .ultra: "You threw an Ultra Ball!"
        default: "You threw a \(displayName)!"
        }
    }

    fileprivate var palette: PokeballPalette {
        switch self {
        case .poke: PokeballPalette(top: 0xD63A2C, topShade: 0xA12A22)
        case .great: PokeballPalette(top: 0x3A6CCF, topShade: 0x2A4F9C, accent: 0xD63A2C)
        case .ultra: PokeballPalette(top: 0x2B2E35, topShade: 0x1A1C21, accent: 0xEFC24A)
        case .master: PokeballPalette(top: 0x7B3FB5, topShade: 0x592C88, accent: 0xE27AB6)
        case .premier: PokeballPalette(top: 0xF3F3F5, topShade: 0xC7CCD6, band: 0xC8342A)
        }
    }
}

nonisolated private struct PokeballPalette {
    var top: UInt
    var topShade: UInt
    var accent: UInt = 0
    var band: UInt = 0x14161C
    var bottom: UInt = 0xEEEEF0
    var bottomShade: UInt = 0xB9BEC9
}

struct PokeballView: View {
    var size: CGFloat = 48
    var style: PokeballStyle = .poke
    /// 0 closed … 1 lid swung open on its back (left) hinge.
    var lidOpen: Double = 0
    /// 0…1: the lid flies off as the ball bursts open.
    var lidFly: Double = 0
    /// 0…1: the button glowing red while the ball rocks.
    var buttonRed: Double = 0
    /// 0…1: the white flash of the click.
    var buttonFlash: Double = 0
    /// 0…1: caught — the ball dims and its button goes dark.
    var locked: Double = 0

    /// Room around the ball for the swinging lid and the click ring.
    private var canvasScale: CGFloat { lidOpen > 0 || lidFly > 0 || buttonFlash > 0 ? 3 : 1 }

    var body: some View {
        Canvas { context, canvas in
            draw(context, center: CGPoint(x: canvas.width / 2, y: canvas.height / 2))
        }
        .frame(width: size * canvasScale, height: size * canvasScale)
        .frame(width: size, height: size)
    }

    private func draw(_ ctx: GraphicsContext, center c: CGPoint) {
        let p = style.palette
        let r = size / 2
        let ink = Color(hex: 0x14161C)
        let outline = max(0.8, size * 0.075)
        let band = max(1, size * 0.11)
        let shaded = size >= 10
        let rect = CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
        let circle = Path(ellipseIn: rect)
        let pad = outline
        let upper = Path(CGRect(x: rect.minX - pad, y: rect.minY - pad, width: rect.width + 2 * pad, height: r + pad))
        let lower = Path(CGRect(x: rect.minX - pad, y: c.y, width: rect.width + 2 * pad, height: r + pad))
        let open = max(lidOpen, lidFly)

        // The open mouth: light pouring out of the lower half.
        if open > 0.01 {
            let mouth = CGRect(x: c.x - r * 0.9, y: c.y - r * 0.34 * open, width: r * 1.8, height: r * 0.68 * open)
            ctx.fill(Path(ellipseIn: mouth), with: .color(Color(hex: 0xFFE4DA)))
        }

        // Lower half.
        var bottom = ctx
        bottom.clip(to: lower)
        bottom.fill(circle, with: .color(Color(hex: p.bottom)))
        if shaded { crescent(bottom, rect, dx: -0.18 * r, dy: -0.24 * r, color: p.bottomShade) }
        bottom.fill(Path(CGRect(x: rect.minX, y: c.y, width: rect.width, height: band / 2)), with: .color(Color(hex: p.band)))
        if locked > 0 { bottom.fill(circle, with: .color(ink.opacity(0.28 * locked))) }
        bottom.stroke(circle, with: .color(ink), lineWidth: outline)

        // Lid: swings about the back hinge, or flies off.
        var lid = ctx
        let hinge = CGPoint(x: rect.minX, y: c.y)
        if lidFly > 0 { lid.opacity = 1 - lidFly }
        lid.translateBy(x: hinge.x - r * 1.0 * lidFly, y: hinge.y - r * 2.2 * lidFly)
        lid.rotate(by: .degrees(-80 * lidOpen - 100 * lidFly))
        lid.translateBy(x: -hinge.x, y: -hinge.y)
        lid.clip(to: upper)
        lid.fill(circle, with: .color(Color(hex: p.top)))
        var art = lid
        art.clip(to: circle)
        pattern(art, rect)
        if shaded { crescent(lid, rect, dx: -0.22 * r, dy: 0.10 * r, color: p.topShade) }
        if size >= 12 {
            var shine = art
            shine.translateBy(x: c.x - 0.44 * r, y: c.y - 0.56 * r)
            shine.rotate(by: .degrees(-35))
            shine.fill(Path(ellipseIn: CGRect(x: -0.19 * r, y: -0.11 * r, width: 0.38 * r, height: 0.22 * r)),
                       with: .color(.white.opacity(0.85)))
        }
        lid.fill(Path(CGRect(x: rect.minX, y: c.y - band / 2, width: rect.width, height: band / 2)), with: .color(Color(hex: p.band)))
        if locked > 0 { lid.fill(circle, with: .color(ink.opacity(0.28 * locked))) }
        lid.stroke(circle, with: .color(ink), lineWidth: outline)

        // The button sits on the front of the lower half.
        var button = ctx
        if open > 0.02 { button.clip(to: lower) }
        let ring = r * 0.36, face = r * 0.24
        let rim = RGB(p.band).mixed(with: RGB(0xB3261C), buttonRed)
        button.fill(Path(ellipseIn: square(c, ring)), with: .color(rim.color))
        var faceColor = RGB(0xF6F6F6)
        faceColor = faceColor.mixed(with: RGB(0xFF4B3E), buttonRed)
        faceColor = faceColor.mixed(with: RGB(0x8A909B), locked)
        faceColor = faceColor.mixed(with: RGB(0xFFF4C4), buttonFlash)
        button.fill(Path(ellipseIn: square(c, face)), with: .color(faceColor.color))
        if size >= 16 {
            button.stroke(Path(ellipseIn: square(c, face * 0.55)), with: .color(ink.opacity(0.3)), lineWidth: outline * 0.4)
        }
        if buttonFlash > 0 {
            // The click's twinkle on the button: grows, then shrinks away.
            let twinkle = r * 1.2 * CGFloat(sin(.pi * (1 - buttonFlash)))
            if twinkle > 0.5 {
                var star = Path()
                for i in 0..<8 {
                    let a = Double(i) * .pi / 4 - .pi / 2
                    let len = i.isMultiple(of: 2) ? twinkle : twinkle * 0.22
                    let point = CGPoint(x: c.x + len * CGFloat(cos(a)), y: c.y + len * CGFloat(sin(a)))
                    if i == 0 { star.move(to: point) } else { star.addLine(to: point) }
                }
                star.closeSubpath()
                ctx.fill(star, with: .color(.white.opacity(0.95)))
            }
        }
    }

    /// The style's markings on the lid.
    private func pattern(_ ctx: GraphicsContext, _ rect: CGRect) {
        let p = style.palette
        let r = rect.width / 2, c = CGPoint(x: rect.midX, y: rect.midY)
        let accent = Color(hex: p.accent)
        switch style {
        case .poke, .premier:
            break
        case .great:
            // Two red wings sweeping up from the band.
            for side in [-1.0, 1.0] {
                var wing = ctx
                wing.translateBy(x: c.x + side * 0.56 * r, y: c.y - 0.42 * r)
                wing.rotate(by: .degrees(side * -32))
                wing.fill(Path(roundedRect: CGRect(x: -0.17 * r, y: -0.55 * r, width: 0.34 * r, height: 1.1 * r),
                               cornerRadius: 0.17 * r), with: .color(accent))
            }
        case .ultra:
            // The yellow H.
            for side in [-1.0, 1.0] {
                ctx.fill(Path(CGRect(x: c.x + side * 0.5 * r - 0.16 * r, y: rect.minY, width: 0.32 * r, height: r)),
                         with: .color(accent))
            }
        case .master:
            for side in [-1.0, 1.0] {
                ctx.fill(Path(ellipseIn: square(CGPoint(x: c.x + side * 0.6 * r, y: c.y - 0.5 * r), 0.26 * r)),
                         with: .color(accent))
            }
            if size >= 14 {
                var m = Path()
                m.move(to: CGPoint(x: c.x - 0.22 * r, y: c.y - 0.3 * r))
                m.addLine(to: CGPoint(x: c.x - 0.22 * r, y: c.y - 0.72 * r))
                m.addLine(to: CGPoint(x: c.x, y: c.y - 0.46 * r))
                m.addLine(to: CGPoint(x: c.x + 0.22 * r, y: c.y - 0.72 * r))
                m.addLine(to: CGPoint(x: c.x + 0.22 * r, y: c.y - 0.3 * r))
                ctx.stroke(m, with: .color(.white), style: StrokeStyle(lineWidth: max(1, 0.12 * r), lineJoin: .miter))
            }
        }
    }

    /// The flat shade band along the far edge: the disc minus itself shifted toward the light.
    private func crescent(_ ctx: GraphicsContext, _ rect: CGRect, dx: CGFloat, dy: CGFloat, color: UInt) {
        var shade = ctx
        shade.clip(to: Path(ellipseIn: rect))
        var path = Path(ellipseIn: rect)
        path.addEllipse(in: rect.offsetBy(dx: dx, dy: dy))
        shade.fill(path, with: .color(Color(hex: color)), style: FillStyle(eoFill: true))
    }

    private func square(_ c: CGPoint, _ radius: CGFloat) -> CGRect {
        CGRect(x: c.x - radius, y: c.y - radius, width: 2 * radius, height: 2 * radius)
    }
}

/// A color that can be blended (button light states).
nonisolated private struct RGB {
    var r: Double, g: Double, b: Double

    init(_ hex: UInt) {
        r = Double((hex >> 16) & 0xFF) / 255
        g = Double((hex >> 8) & 0xFF) / 255
        b = Double(hex & 0xFF) / 255
    }

    func mixed(with other: RGB, _ t: Double) -> RGB {
        let t = min(max(t, 0), 1)
        var out = self
        out.r += (other.r - r) * t
        out.g += (other.g - g) * t
        out.b += (other.b - b) * t
        return out
    }

    var color: Color { Color(red: r, green: g, blue: b) }
}
