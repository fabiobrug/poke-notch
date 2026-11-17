//
//  Log.swift
//  PokeNotch
//
//  Centralized os.Logger categories. Never log tokens, typed content, or secrets.
//

import os

nonisolated enum Log {
    private static let subsystem = "com.basehit.PokeNotch"

    static let app = Logger(subsystem: subsystem, category: "app")
    static let pokemon = Logger(subsystem: subsystem, category: "pokemon")
    static let pokeapi = Logger(subsystem: subsystem, category: "pokeapi")
    static let github = Logger(subsystem: subsystem, category: "github")
    static let keyboard = Logger(subsystem: subsystem, category: "keyboard")
    static let xp = Logger(subsystem: subsystem, category: "xp")
    static let media = Logger(subsystem: subsystem, category: "media")
    static let cache = Logger(subsystem: subsystem, category: "cache")
}
