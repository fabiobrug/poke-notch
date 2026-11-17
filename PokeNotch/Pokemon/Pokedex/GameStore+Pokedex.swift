//
//  GameStore+Pokedex.swift
//  PokeNotch
//
//  Regional Pokédex progress and the Professors' completion rewards.
//

import Combine
import Foundation

extension GameStore {
    func dexProgress(_ region: PokedexRegion) -> PokedexProgress {
        PokedexRules.progress(region, seen: extras.state.seenSpecies, caught: extras.state.caughtSpecies)
    }

    func isCaught(_ speciesID: Int) -> Bool { extras.state.caughtSpecies.contains(speciesID) }
    func isSeen(_ speciesID: Int) -> Bool {
        extras.state.seenSpecies.contains(speciesID) || extras.state.caughtSpecies.contains(speciesID)
    }

    func hasDiploma(_ region: PokedexRegion) -> Bool {
        extras.state.dexRewards.contains(PokedexRules.rewardKey(region, percent: 100))
    }

    /// Pays every newly reached completion milestone (25/50/75/100%).
    func checkDexRewards() {
        var lines: [String] = []
        for region in PokedexRegion.allCases {
            let progress = dexProgress(region)
            for reward in PokedexRules.newRewards(progress, paid: extras.state.dexRewards) {
                extras.update {
                    $0.dexRewards.insert(reward.key)
                    $0.candy += reward.candy
                }
                lines.append(reward.percent == 100
                    ? "\(region.professor): You completed the \(region.name) Pokédex! Here's your Diploma and \(reward.candy) Candy!"
                    : "\(region.professor): \(reward.percent)% of the \(region.name) Pokédex already? Take \(reward.candy) Candy!")
            }
        }
        if let last = lines.last {
            announce(last, icon: "book.closed.fill")
            objectWillChange.send()
        }
    }

    func dexEntry(speciesID: Int) async -> DexEntry? {
        await repository.dexEntry(speciesID: speciesID)
    }

    /// The species' sprite on disk if cached (no network).
    func cachedSpeciesSprite(_ speciesID: Int) -> String? {
        let path = AppPaths.spritesNormal.appendingPathComponent("\(speciesID).png").path
        return FileManager.default.fileExists(atPath: path) ? path : nil
    }

    func loadSpeciesSprite(_ speciesID: Int) async -> String? {
        await repository.speciesSpritePath(speciesID)
    }
}
