//
//  PoketchCatalog.swift
//  PokeNotch
//
//  The Pokétch: the notch's widget dock, named after the Pokémon Watch from
//  Diamond & Pearl (a device that runs little apps). Every widget of a classic
//  "Dock" has a Pokétch app here, re-imagined in the games' voice: the battery is
//  your Mac's HP, Claude usage is PP, Shortcuts are field moves, the clipboard is
//  Copycat…
//

import Foundation

/// One Pokétch app (a widget). Raw values are stored in extras.json — never rename.
nonisolated enum PoketchApp: String, CaseIterable, Codable, Sendable, Identifiable {
    case appBag, fieldMoves, fly, dowsing, itemStorage, linkTrade
    case watch, stopwatch, kitchenTimer, pomodoro, countdown, timeExp
    case calendar, quests, memo, radio
    case macHP, activity, fans, network
    case sketch, copycat, emotes, snap
    case freshWater, converter, hypnosis, walker
    case claude, github, weather

    var id: String { rawValue }

    /// Name on the tile and the app's title bar.
    var title: String {
        switch self {
        case .appBag: "App Bag"
        case .fieldMoves: "Field Moves"
        case .fly: "Fly"
        case .dowsing: "Dowsing"
        case .itemStorage: "Item Storage"
        case .linkTrade: "Link Trade"
        case .watch: "Watch"
        case .stopwatch: "Stopwatch"
        case .kitchenTimer: "Timer"
        case .pomodoro: "Pomodoro"
        case .countdown: "Countdown"
        case .timeExp: "Time EXP"
        case .calendar: "Calendar"
        case .quests: "Quests"
        case .memo: "Memo Pad"
        case .radio: "Radio"
        case .macHP: "Mac HP"
        case .activity: "Activity"
        case .fans: "Fans"
        case .network: "Network"
        case .sketch: "Sketch"
        case .copycat: "Copycat"
        case .emotes: "Emotes"
        case .snap: "Snap"
        case .freshWater: "Fresh Water"
        case .converter: "Converter"
        case .hypnosis: "Hypnosis"
        case .walker: "Pokéwalker"
        case .claude: "Claude PP"
        case .github: "GitHub"
        case .weather: "Weather"
        }
    }

    /// What it does, in one line (the app's subtitle).
    var flavor: String {
        switch self {
        case .appBag: "Your apps, sorted into Bag pockets."
        case .fieldMoves: "Shortcuts your partner uses as field moves."
        case .fly: "Fly straight to the sites you open every day."
        case .dowsing: "Reacts to new files in a folder."
        case .itemStorage: "Drop files mid-drag; pick them up later."
        case .linkTrade: "Drop files to trade them over AirDrop."
        case .watch: "The time here and in a faraway city."
        case .stopwatch: "Counts up, with laps."
        case .kitchenTimer: "Counts down. Your partner calls when it ends."
        case .pomodoro: "Focus, short break, long break."
        case .countdown: "Days left until a day you care about."
        case .timeExp: "The EXP the day, week, month and year have gained."
        case .calendar: "Today's date and what's coming up."
        case .quests: "Your Reminders as a quest log."
        case .memo: "A note that stays in the Pokétch."
        case .radio: "What's playing, with controls."
        case .macHP: "Your Mac's charge and time left."
        case .activity: "Live CPU and memory use."
        case .fans: "Fan speed and how hot the Mac runs."
        case .network: "Upload and download speed right now."
        case .sketch: "Pick any color on screen; its code is copied."
        case .copycat: "Everything you copied, with pins."
        case .emotes: "One click copies an emoji."
        case .snap: "Recent screenshots, ready to drag out."
        case .freshWater: "One glass at a time toward today's goal."
        case .converter: "Length, weight, temperature and data."
        case .hypnosis: "Puts the keyboard and mouse to sleep to clean them."
        case .walker: "Sits when the Mac is calm, runs when it's busy."
        case .claude: "Your weekly Claude usage, as PP."
        case .github: "Pull requests waiting, yours with checks."
        case .weather: "Battle weather for your city."
        }
    }

    /// The Dock widget this app re-imagines (kept for reference and tests).
    var dockName: String {
        switch self {
        case .appBag: "App collections"
        case .fieldMoves: "Shortcut"
        case .fly: "Bookmarks"
        case .dowsing: "Files"
        case .itemStorage: "Shelf"
        case .linkTrade: "AirDrop"
        case .watch: "Clock"
        case .stopwatch: "Stopwatch"
        case .kitchenTimer: "Timer"
        case .pomodoro: "Pomodoro"
        case .countdown: "Countdown"
        case .timeExp: "Time progress"
        case .calendar: "Calendar"
        case .quests: "Reminders"
        case .memo: "Note"
        case .radio: "Music"
        case .macHP: "Battery"
        case .activity: "Activity"
        case .fans: "Fans"
        case .network: "Network"
        case .sketch: "Color picker"
        case .copycat: "Clipboard"
        case .emotes: "Emoji"
        case .snap: "Screenshots"
        case .freshWater: "Drink water"
        case .converter: "Converter"
        case .hypnosis: "Keyboard lock"
        case .walker: "Pet"
        case .claude: "Claude usage"
        case .github: "GitHub"
        case .weather: "Weather"
        }
    }

    /// Wide tiles have more to show (two grid units); square tiles show one thing.
    var isWide: Bool {
        switch self {
        case .fieldMoves, .linkTrade, .stopwatch, .fans, .network, .copycat, .hypnosis: false
        default: true
        }
    }

    var units: Int { isWide ? 2 : 1 }

    /// The tile's small glyph (SF Symbol; words stay the main thing).
    var symbol: String {
        switch self {
        case .appBag: "bag.fill"
        case .fieldMoves: "bolt.fill"
        case .fly: "bird.fill"
        case .dowsing: "dot.radiowaves.up.forward"
        case .itemStorage: "archivebox.fill"
        case .linkTrade: "arrow.left.arrow.right"
        case .watch: "clock.fill"
        case .stopwatch: "stopwatch.fill"
        case .kitchenTimer: "timer"
        case .pomodoro: "flame.fill"
        case .countdown: "flag.checkered"
        case .timeExp: "chart.bar.fill"
        case .calendar: "calendar"
        case .quests: "checklist"
        case .memo: "note.text"
        case .radio: "radio.fill"
        case .macHP: "heart.fill"
        case .activity: "waveform.path.ecg"
        case .fans: "fan.fill"
        case .network: "arrow.up.arrow.down"
        case .sketch: "paintbrush.pointed.fill"
        case .copycat: "doc.on.doc.fill"
        case .emotes: "bubble.left.fill"
        case .snap: "camera.fill"
        case .freshWater: "drop.fill"
        case .converter: "ruler.fill"
        case .hypnosis: "moon.zzz.fill"
        case .walker: "figure.walk"
        case .claude: "sparkle"
        case .github: "arrow.triangle.pull"
        case .weather: "cloud.sun.fill"
        }
    }

    /// Default dock order: time, then work, then the Mac, then little helpers.
    /// Each row is three wide tiles and one square one, so the 7-unit rows close.
    static let defaultOrder: [PoketchApp] = [
        .watch, .walker, .macHP, .stopwatch,
        .weather, .calendar, .quests, .network,
        .pomodoro, .kitchenTimer, .github, .fans,
        .claude, .radio, .timeExp, .copycat,
        .countdown, .freshWater, .memo, .hypnosis,
        .activity, .snap, .dowsing, .linkTrade,
        .itemStorage, .fly, .appBag, .fieldMoves,
        .sketch, .emotes, .converter,
    ]
}

/// Packs tiles into rows/pages for the Pokétch grid (pure, unit-tested).
nonisolated enum PoketchLayout {
    /// Rows of apps; a wide tile that doesn't fit in the row's space starts the
    /// next row, and a later square tile back-fills the gap it left.
    static func rows(_ apps: [PoketchApp], unitsPerRow: Int) -> [[PoketchApp]] {
        var rows: [[PoketchApp]] = []
        var pending = apps
        while !pending.isEmpty {
            var row: [PoketchApp] = []
            var used = 0
            var index = 0
            while index < pending.count, used < unitsPerRow {
                let app = pending[index]
                if used + app.units <= unitsPerRow {
                    row.append(app)
                    used += app.units
                    pending.remove(at: index)
                } else if app.units > unitsPerRow {
                    // Never strand a tile wider than a row.
                    row.append(app)
                    pending.remove(at: index)
                    used = unitsPerRow
                } else {
                    index += 1
                    // Only look a few tiles ahead, so the order stays recognizable.
                    if index > 3 { break }
                }
            }
            if row.isEmpty, let first = pending.first {
                row = [first]
                pending.removeFirst()
            }
            rows.append(row)
        }
        return rows
    }

    static func pages(_ apps: [PoketchApp], unitsPerRow: Int, rowsPerPage: Int) -> [[[PoketchApp]]] {
        let all = rows(apps, unitsPerRow: unitsPerRow)
        guard rowsPerPage > 0 else { return [all] }
        return stride(from: 0, to: all.count, by: rowsPerPage).map {
            Array(all[$0..<min($0 + rowsPerPage, all.count)])
        }
    }
}
