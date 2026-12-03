//
//  TrainerArt.swift
//  PokeNotch
//
//  Trainer sprites. PokéAPI has none, so they come from Pokémon Showdown's sprite
//  set (the games' 80×80 trainer art), downloaded once into Sprites/trainers/ and
//  drawn without smoothing like the Pokémon.
//

import SwiftUI
import os

/// A look you can pick for yourself (the games' player characters).
nonisolated struct PlayerCharacter: Sendable, Equatable, Identifiable {
    let id: String
    let name: String
    /// Not a player character in the games: only offered to one trainer.
    var exclusive = false
}

nonisolated enum TrainerArt {
    static let remoteBase = "https://play.pokemonshowdown.com/sprites/trainers/"

    static let playerCharacters: [PlayerCharacter] = [
        .init(id: "red", name: "Red"), .init(id: "leaf-gen3", name: "Leaf"),
        .init(id: "ethan", name: "Ethan"), .init(id: "lyra", name: "Lyra"), .init(id: "kris", name: "Kris"),
        .init(id: "brendan", name: "Brendan"), .init(id: "may", name: "May"),
        .init(id: "lucas", name: "Lucas"), .init(id: "dawn", name: "Dawn"),
        .init(id: "hilbert", name: "Hilbert"), .init(id: "hilda", name: "Hilda"),
        .init(id: "nate", name: "Nate"), .init(id: "rosa", name: "Rosa"),
        .init(id: "calem", name: "Calem"), .init(id: "serena", name: "Serena"),
        .init(id: "elio", name: "Elio"), .init(id: "selene", name: "Selene"),
        .init(id: "victor", name: "Victor"), .init(id: "gloria", name: "Gloria"),
        .init(id: "florian-s", name: "Florian"), .init(id: "juliana-s", name: "Juliana"),
    ]

    /// Personal looks, offered only to the trainer with that GitHub username
    /// (lowercased) — nobody else sees them in the picker.
    static let exclusiveCharacters: [String: [PlayerCharacter]] = [
        "kizzcross": [
            .init(id: "n", name: "N", exclusive: true),
            .init(id: "n-masters", name: "N Masters", exclusive: true),
        ],
        "fabiobrug": [
            .init(id: "pokemaniac", name: "PokéManiac", exclusive: true),
        ],
    ]

    /// What the picker offers you: everyone's looks, plus your own.
    static func characters(forUser username: String) -> [PlayerCharacter] {
        let key = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return playerCharacters + (exclusiveCharacters[key] ?? [])
    }

    static var directory: URL { AppPaths.sprites.appendingPathComponent("trainers", isDirectory: true) }

    /// Only plain sprite ids ("acetrainer-gen4dp") ever become file names / URLs.
    static func isValidID(_ id: String) -> Bool {
        !id.isEmpty && id.count <= 40 && id.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" }
    }

    static func path(_ id: String) -> String {
        directory.appendingPathComponent("\(id).png").path
    }

    /// The sprite if it's already on disk (cheap; safe in a view body).
    static func cachedPath(_ id: String) -> String? {
        guard isValidID(id) else { return nil }
        let p = path(id)
        return FileManager.default.fileExists(atPath: p) ? p : nil
    }

    /// Downloads the sprite once; nil offline.
    static func ensure(_ id: String) async -> String? {
        guard isValidID(id) else { return nil }
        if let cached = cachedPath(id) { return cached }
        guard let url = URL(string: remoteBase + "\(id).png"),
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              NSImage(data: data) != nil else { return nil }
        AppPaths.ensureDirectory(directory)
        do {
            try data.write(to: URL(fileURLWithPath: path(id)), options: .atomic)
            return path(id)
        } catch {
            Log.cache.error("trainer sprite \(id, privacy: .public) save failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}

/// A trainer standing on the ground (downloads its sprite the first time).
struct TrainerSprite: View {
    let id: String
    var size: CGFloat = 80
    /// Faces left (opponents look at you from the right).
    var flipped = false
    /// Draw the trainer themself this tall (to scale with Pokémon, see RealSize)
    /// instead of their sprite canvas at `size`.
    var figureHeight: CGFloat?

    /// The trainer it's for too: lists reuse a view for another trainer.
    @State private var loaded: (id: String, path: String?)?

    var body: some View {
        let path = (loaded?.id == id ? loaded?.path : nil) ?? TrainerArt.cachedPath(id)
        Group {
            if let figureHeight {
                HeightSprite(path: path, height: figureHeight, maxWidth: figureHeight, flipped: flipped)
            } else {
                SpriteImage(path: path, size: size, grounded: true)
                    .scaleEffect(x: flipped ? -1 : 1, y: 1)
                    .frame(width: size, height: size)
            }
        }
        .task(id: id) {
            guard TrainerArt.cachedPath(id) == nil else { return }
            let path = await TrainerArt.ensure(id)
            guard !Task.isCancelled else { return }
            loaded = (id, path)
        }
        .accessibilityHidden(true)
    }
}
