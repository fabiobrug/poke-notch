//
//  RealSize.swift
//  PokeNotch
//
//  Drawing trainers and Pokémon to scale, with their real heights (PokéAPI): next
//  to a 1.8 m trainer a Joltik is a speck and a Wailord fills the frame. The tallest
//  figure in a scene gets the scene's height; everyone else keeps the real ratio.
//

import Combine
import SwiftUI

nonisolated enum RealSize {
    /// A trainer's height in meters.
    static let trainerMeters = 1.8
    /// Nobody is drawn smaller than this (a 0.1 m Joltik stays visible).
    static let minimumPoints: CGFloat = 9

    /// Visible heights for figures of `meters` sharing a scene `budget` points tall.
    static func heights(_ meters: [Double], budget: CGFloat, minimum: CGFloat = minimumPoints) -> [CGFloat] {
        guard let tallest = meters.max(), tallest > 0 else { return meters.map { _ in budget } }
        let scale = budget / CGFloat(tallest)
        return meters.map { max(minimum, (CGFloat($0) * scale).rounded()) }
    }

    /// The PokéAPI pokemon id in a cached sprite's file name (".../normal/123.png",
    /// ".../normal/493-fire.png").
    static func pokemonID(fromSpritePath path: String?) -> Int? {
        guard let path else { return nil }
        let file = (path as NSString).lastPathComponent
        return Int((file as NSString).deletingPathExtension.prefix { $0 != "-" })
    }
}

extension GameStore {
    /// A Pokémon's real height in meters, if known (nil until fetched once).
    func heightMeters(pokemonID: Int) -> Double? {
        extras.state.heights[pokemonID].map { Double($0) / 10 }
    }

    func heightMeters(spritePath: String?) -> Double? {
        RealSize.pokemonID(fromSpritePath: spritePath).flatMap(heightMeters(pokemonID:))
    }

    /// Fetches the heights still missing (PokéAPI, usually from its disk cache) and
    /// redraws when they arrive.
    func ensureHeights(_ ids: [Int]) async {
        let missing = Set(ids.filter { $0 > 0 && extras.state.heights[$0] == nil && !heightsInFlight.contains($0) })
        guard !missing.isEmpty else { return }
        heightsInFlight.formUnion(missing)
        var found: [Int: Int] = [:]
        for id in missing {
            if let dm = await repository.height(pokemonID: id), dm > 0 { found[id] = dm }
        }
        heightsInFlight.subtract(missing)
        guard !found.isEmpty else { return }
        extras.update { s in for (id, dm) in found { s.heights[id] = dm } }
        objectWillChange.send()
    }

    func ensureHeights(spritePaths: [String?]) async {
        await ensureHeights(spritePaths.compactMap(RealSize.pokemonID(fromSpritePath:)))
    }
}

/// A sprite drawn so the creature itself is `height` points tall (its transparent
/// padding trimmed), standing on the bottom edge. Never wider than `maxWidth`.
struct HeightSprite: View {
    let path: String?
    let height: CGFloat
    var maxWidth: CGFloat = .infinity
    var flipped = false
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image = image ?? path.flatMap(SpriteImage.cachedTrimmed) {
                // An exact frame from the sprite's own proportions (a flexible one let
                // neighbors squeeze wide Pokémon like Wailord below their real size).
                let aspect = image.size.width / max(1, image.size.height)
                let width = min(maxWidth, height * aspect)
                Image(nsImage: image)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: width, height: width / max(0.01, aspect))
                    .scaleEffect(x: flipped ? -1 : 1, y: 1)
            } else {
                PlaceholderSprite().frame(width: height, height: height)
            }
        }
        .task(id: path) {
            guard let path, SpriteImage.cachedTrimmed(path) == nil else { return }
            image = await SpriteImage.trimmedImage(path)
        }
        .accessibilityHidden(true)
    }
}
