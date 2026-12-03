//
//  CryService.swift
//  PokeNotch
//
//  Pokémon cries. The source of truth is PokéAPI's `cries.latest`; most of those
//  files are Ogg Vorbis, which macOS can't decode natively, so when the PokéAPI
//  file isn't playable (anything but MP3/WAV/AAC) the same cry is fetched as MP3
//  from Pokémon Showdown's public audio folder. Only the Pokémon's name ever
//  leaves the Mac. Files are cached under Application Support/Cries.
//

import AVFoundation
import Foundation
import os

actor CryService {
    private let api: PokeAPIClient
    private let transport: NetworkClient
    private let directory: URL
    private var failed: Set<Int> = []

    init(api: PokeAPIClient = PokeAPIClient(), transport: NetworkClient = NetworkClient(),
         directory: URL = AppPaths.applicationSupport.appendingPathComponent("Cries", isDirectory: true)) {
        self.api = api
        self.transport = transport
        self.directory = directory
    }

    /// A playable local file for this Pokémon's cry (nil offline / unavailable).
    func localCry(pokemonID: Int) async -> URL? {
        let target = directory.appendingPathComponent("\(pokemonID).mp3")
        if FileManager.default.fileExists(atPath: target.path) { return target }
        guard !failed.contains(pokemonID) else { return nil }
        AppPaths.ensureDirectory(directory)

        guard let dto = try? await api.pokemonCries(id: pokemonID) else { return nil }
        if let latest = dto.cries?.latest, let url = URL(string: latest),
           let data = try? await transport.data(from: url), Self.isNativelyPlayable(data) {
            try? data.write(to: target, options: .atomic)
            return target
        }
        // The form's own cry, else the species' (Showdown has no "raichu-alola": a
        // regional form cries like its species in the games).
        for id in Self.showdownIDs(pokemonSlug: dto.name, speciesSlug: dto.species.name, isDefaultForm: dto.id < 10_000) {
            if let url = URL(string: "https://play.pokemonshowdown.com/audio/cries/\(id).mp3"),
               let data = try? await transport.data(from: url), Self.isNativelyPlayable(data) {
                try? data.write(to: target, options: .atomic)
                return target
            }
        }
        failed.insert(pokemonID)
        Log.pokemon.info("no playable cry for #\(pokemonID)")
        return nil
    }

    /// MP3 (ID3 tag or frame sync), WAV/AIFF/CAF or MP4 audio. Ogg ("OggS") is not.
    nonisolated static func isNativelyPlayable(_ data: Data) -> Bool {
        let bytes = [UInt8](data.prefix(12))
        guard bytes.count >= 4 else { return false }
        if bytes[0] == 0x49, bytes[1] == 0x44, bytes[2] == 0x33 { return true }           // "ID3"
        if bytes[0] == 0xFF, bytes[1] & 0xE0 == 0xE0 { return true }                        // MPEG frame
        let head = String(decoding: bytes.prefix(4), as: UTF8.self)
        if head == "RIFF" || head == "FORM" || head == "caff" { return true }
        if bytes.count >= 8, String(decoding: bytes[4..<8], as: UTF8.self) == "ftyp" { return true }
        return false
    }

    /// Showdown ids to try, best first: the form's ("raichu-alola"), then the
    /// species' ("raichu").
    nonisolated static func showdownIDs(pokemonSlug: String, speciesSlug: String, isDefaultForm: Bool) -> [String] {
        let form = showdownID(pokemonSlug: pokemonSlug, speciesSlug: speciesSlug, isDefaultForm: isDefaultForm)
        let species = showdownID(pokemonSlug: speciesSlug, speciesSlug: speciesSlug, isDefaultForm: true)
        return form == species ? [form] : [form, species]
    }

    /// Showdown's id: the species slug without punctuation, plus the form for
    /// alternate forms ("charizard-mega-x" → "charizard-megax").
    nonisolated static func showdownID(pokemonSlug: String, speciesSlug: String, isDefaultForm: Bool) -> String {
        let base = speciesSlug.lowercased().filter { $0.isLetter || $0.isNumber }
        guard !isDefaultForm, pokemonSlug.hasPrefix(speciesSlug + "-") else { return base }
        let form = pokemonSlug.dropFirst(speciesSlug.count + 1).lowercased().filter { $0.isLetter || $0.isNumber }
        return form.isEmpty ? base : "\(base)-\(form)"
    }
}

/// Plays cries on the main thread, rate-limited so bursts never overlap noisily.
@MainActor
final class CryPlayer {
    private var player: AVAudioPlayer?
    private var lastPlayedAt: Date = .distantPast
    static let minimumGap: TimeInterval = 1.5
    /// You clicked a Pokémon: it answers right away, cutting off the cry before it.
    static let clickGap: TimeInterval = 0.25

    /// Every cry asked for, before the Sound setting (tests listen here).
    var onRequest: ((Int) -> Void)?

    static func mayPlay(sinceLast: TimeInterval, clicked: Bool) -> Bool {
        sinceLast >= (clicked ? clickGap : minimumGap)
    }

    func play(_ url: URL, volume: Float, clicked: Bool = false) {
        guard Self.mayPlay(sinceLast: Date().timeIntervalSince(lastPlayedAt), clicked: clicked) else { return }
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.volume = volume
            self.player?.stop()
            player.play()
            self.player = player
            lastPlayedAt = Date()
        } catch {
            Log.pokemon.error("cry playback failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
