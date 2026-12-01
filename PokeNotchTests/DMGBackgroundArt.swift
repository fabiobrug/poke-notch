//
//  DMGBackgroundArt.swift
//  PokeNotchTests
//
//  Draws the installer window's background (scripts/dmg/background.png and
//  @2x) from SwiftUI. Disabled: run it by hand after changing the design, then
//  rebuild the TIFF:
//    tiffutil -cathidpicheck scripts/dmg/background.png scripts/dmg/background@2x.png \
//      -out scripts/dmg/background.tiff
//

import AppKit
import SwiftUI
import Testing
@testable import PokeNotch

@MainActor
struct DMGBackgroundArt {
    static let out = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("scripts/dmg")

    @Test(.disabled("Redraws scripts/dmg/background*.png; run by hand"))
    func drawBackground() throws {
        for scale in [1.0, 2.0] {
            let renderer = ImageRenderer(content: DMGBackground())
            renderer.scale = scale
            guard let cg = renderer.cgImage else { Issue.record("no image"); return }
            let rep = NSBitmapImageRep(cgImage: cg)
            rep.size = NSSize(width: 640, height: 400)
            let name = scale == 1 ? "background.png" : "background@2x.png"
            try rep.representation(using: .png, properties: [:])!.write(to: Self.out.appendingPathComponent(name))
        }
    }
}

/// 640 × 400: the app's icon centers at (170, 186), Applications' at (470, 186)
/// (scripts/dmg/dmgbuild-settings.py); their pads sit a bit lower for the labels.
private struct DMGBackground: View {
    var body: some View {
        ZStack(alignment: .top) {
            // Mid-tone steel blue: Finder's icon labels (black in Light Mode, white in
            // Dark Mode) both read on it.
            LinearGradient(colors: [Color(hex: 0x7C8CAB), Color(hex: 0x6B7A98)], startPoint: .top, endPoint: .bottom)
            Canvas { context, size in
                var x: CGFloat = -size.height
                while x < size.width {
                    var p = Path()
                    p.move(to: CGPoint(x: x, y: size.height))
                    p.addLine(to: CGPoint(x: x + size.height, y: 0))
                    context.stroke(p, with: .color(.white.opacity(0.05)), lineWidth: 10)
                    x += 26
                }
            }
            PokeballOutline()
                .stroke(Color.white.opacity(0.1), lineWidth: 14)
                .frame(width: 380, height: 380)
                .position(x: 560, y: 330)

            // Title band.
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    PokeballView(size: 26)
                    Text("PokeNotch").font(.custom("Silom", size: 26)).foregroundStyle(.white)
                        .shadow(color: Color(hex: 0x1A2240), radius: 0, x: 2, y: 2)
                    Text("a Pokémon partner in your notch").font(.custom("Silom", size: 12))
                        .foregroundStyle(.white.opacity(0.85))
                        .shadow(color: Color(hex: 0x1A2240), radius: 0, x: 1, y: 1)
                        .padding(.top, 8)
                    Spacer()
                }
                .padding(.horizontal, 24)
                .frame(height: 62)
                .background(Color(hex: 0x1F2A48))
                Rectangle().fill(Color(hex: 0xE3350D)).frame(height: 4)
            }

            // Where the two icons sit, and the arrow between them.
            ZStack {
                pad.position(x: 170, y: 196)
                pad.position(x: 470, y: 196)
                Arrow()
                    .stroke(Color.white, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round, dash: [10, 9]))
                    .frame(width: 150, height: 28)
                    .shadow(color: Color(hex: 0x1A2240).opacity(0.6), radius: 0, x: 2, y: 2)
                    .position(x: 320, y: 190)
                Text("drag it in").font(.custom("Silom", size: 13)).foregroundStyle(.white)
                    .shadow(color: Color(hex: 0x1A2240), radius: 0, x: 1, y: 1)
                    .position(x: 320, y: 222)
            }

            // The first-launch note.
            VStack(alignment: .leading, spacing: 4) {
                Text("macOS says it can't verify PokeNotch?").font(.custom("Silom", size: 12))
                    .foregroundStyle(Color(hex: 0xB0260A))
                Text("System Settings ▸ Privacy & Security ▸ Open Anyway").font(.custom("Silom", size: 11))
                    .foregroundStyle(Color(hex: 0x2A2F3A))
                Text("Ajustes do Sistema ▸ Privacidade e Segurança ▸ Abrir Mesmo Assim").font(.custom("Silom", size: 10))
                    .foregroundStyle(Color(hex: 0x2A2F3A).opacity(0.8))
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
            .frame(width: 560, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0xF7F5EE)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(hex: 0x1F2A48), lineWidth: 2))
            .position(x: 320, y: 340)
        }
        .frame(width: 640, height: 400)
    }

    private var pad: some View {
        RoundedRectangle(cornerRadius: 26, style: .continuous)
            .fill(Color.white.opacity(0.16))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color.white.opacity(0.35), lineWidth: 2))
            .frame(width: 150, height: 150)
    }

    private struct Arrow: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: r.minX, y: r.midY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
            p.move(to: CGPoint(x: r.maxX - 16, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
            p.addLine(to: CGPoint(x: r.maxX - 16, y: r.maxY))
            return p
        }
    }
}
