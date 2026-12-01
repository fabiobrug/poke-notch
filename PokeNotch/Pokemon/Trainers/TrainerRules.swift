//
//  TrainerRules.swift
//  PokeNotch
//
//  Random trainer battles, the games' way: while you work, a trainer of your level
//  spots you ("!") and challenges you. Beat them for Exp. Points and a prize — an
//  item that boosts your Exp. for a while (X Speed, X Attack, Lucky Egg), an Egg,
//  or a big Exp. payout. Each trainer class has its own team, words and prizes
//  (Pokémon Breeders always hand over an Egg). Pure value logic — unit tested.
//

import Foundation

// MARK: - Trainer classes

/// What a trainer class tends to give when beaten.
nonisolated enum TrainerPrizeStyle: Sendable, Equatable {
    /// XP, items or an Egg.
    case standard
    /// Always an Egg (Pokémon Breeders).
    case eggs
    /// Mostly a big Exp. payout (Gentleman, Lady).
    case rich
    /// Mostly items, Lucky Eggs more often (Ace Trainers).
    case expert
    /// Mostly items (Scientists).
    case gadgets
}

nonisolated struct TrainerClass: Sendable, Equatable, Identifiable {
    /// Stable key ("youngster", "swimmer-f").
    let id: String
    /// How the games introduce them ("Bug Catcher").
    let title: String
    /// Pokémon Showdown trainer sprite id.
    let sprite: String
    let names: [String]
    /// Rosters by level band: below 20, 20–39, 40+.
    let low: [Int]
    let mid: [Int]
    let high: [Int]
    /// The line they open with, and what they say after losing / winning.
    let greeting: String
    let defeat: String
    let victory: String
    var prize: TrainerPrizeStyle = .standard
    /// Relative chance of meeting this class.
    var weight: Int = 3
    /// Only shows up once your team is at least this level.
    var minLevel: Int = 1
    /// Fights a couple of levels above you.
    var strong = false

    func roster(forLevel level: Int) -> [Int] {
        level < 20 ? low : (level < 40 ? mid : high)
    }
}

nonisolated enum TrainerCatalog {
    static let classes: [TrainerClass] = [
        TrainerClass(id: "youngster", title: "Youngster", sprite: "youngster-gen4",
                     names: ["Joey", "Ben", "Timmy", "Dan", "Mikey", "Calvin", "Owen", "Albert", "Tiago", "Pedro"],
                     low: [19, 16, 21, 161, 263, 399, 504, 659], mid: [20, 17, 22, 162, 264, 400],
                     high: [20, 18, 22, 128, 203, 264],
                     greeting: "Hey! You've been typing forever. Let's battle!",
                     defeat: "Aw, man! My team needs more training…",
                     victory: "Yes! All that typing made you slow!"),
        TrainerClass(id: "lass", title: "Lass", sprite: "lass-gen4",
                     names: ["Ali", "Haley", "Dana", "Crissy", "Robin", "Sally", "Natalie", "Bia", "Lu"],
                     low: [35, 39, 43, 183, 300, 427], mid: [35, 39, 44, 184, 301, 281],
                     high: [36, 40, 45, 184, 282, 428],
                     greeting: "You look so busy… battle me anyway!",
                     defeat: "Hmph! Your Pokémon are cute, but tough.",
                     victory: "Teehee! My Pokémon are cuter AND stronger!"),
        TrainerClass(id: "bugcatcher", title: "Bug Catcher", sprite: "bugcatcher-gen4dp",
                     names: ["Rick", "Doug", "Wade", "Brent", "Don", "Greg", "Sammy", "Kevin"],
                     low: [10, 13, 265, 401, 290, 412, 165, 167], mid: [12, 15, 267, 402, 291, 166, 168, 49],
                     high: [123, 212, 214, 127, 469, 291],
                     greeting: "I caught these this morning! Wanna battle?",
                     defeat: "No way! My bugs got squished!",
                     victory: "Bugs are the best! I knew it!"),
        TrainerClass(id: "hiker", title: "Hiker", sprite: "hiker-gen4",
                     names: ["Clark", "Eric", "Anthony", "Russell", "Bruce", "Marcos", "Daniel", "Tomás"],
                     low: [74, 66, 95, 299, 524, 246], mid: [75, 67, 111, 207, 525, 105],
                     high: [76, 112, 208, 526, 464, 248],
                     greeting: "Hah! The mountains made me tough. Show me your team!",
                     defeat: "Whoa! You hit harder than a rockslide!",
                     victory: "Hahaha! Solid as a rock!"),
        TrainerClass(id: "swimmer-m", title: "Swimmer", sprite: "swimmer-gen4",
                     names: ["Luis", "Dirk", "Reed", "Kenji", "Caio", "Matt"],
                     low: [72, 118, 120, 129, 116, 418], mid: [73, 119, 117, 419, 279, 222],
                     high: [121, 130, 230, 131, 73, 350],
                     greeting: "Taking a break from the water — battle me!",
                     defeat: "Glub… I'm all washed up.",
                     victory: "Making waves! Better luck next time!"),
        TrainerClass(id: "swimmer-f", title: "Swimmer", sprite: "swimmerf-gen4",
                     names: ["Mary", "Dawn", "Nicole", "Kara", "Mel", "Rita"],
                     low: [72, 118, 120, 129, 116, 418], mid: [73, 119, 117, 419, 279, 222],
                     high: [121, 130, 230, 131, 73, 350],
                     greeting: "The water's great, but a battle is better!",
                     defeat: "I got swept away…",
                     victory: "Splash! That one was mine!"),
        TrainerClass(id: "fisherman", title: "Fisherman", sprite: "fisherman-gen4",
                     names: ["Ralph", "Wilton", "Andre", "Chris", "Zé", "Hank"],
                     low: [129, 118, 60, 98, 339, 223], mid: [119, 61, 99, 340, 224, 130],
                     high: [130, 99, 62, 340, 224, 186],
                     greeting: "Nothing's biting today. A battle, then!",
                     defeat: "The big one got away again…",
                     victory: "Hooked you!"),
        TrainerClass(id: "birdkeeper", title: "Bird Keeper", sprite: "birdkeeper-gen4dp",
                     names: ["Abe", "Toby", "Perry", "Roy", "Hugo", "Vince"],
                     low: [16, 21, 163, 276, 396, 519, 661], mid: [17, 22, 164, 277, 397, 84, 662],
                     high: [18, 398, 277, 142, 227, 663],
                     greeting: "My birds want to fly against your team!",
                     defeat: "My birds got their wings clipped…",
                     victory: "Sky-high! That's how it's done!"),
        TrainerClass(id: "blackbelt", title: "Black Belt", sprite: "blackbelt-gen4",
                     names: ["Kiyo", "Koji", "Nob", "Ricky", "Takashi", "Hitoshi"],
                     low: [66, 56, 236, 296, 447, 307, 532], mid: [67, 57, 237, 106, 107, 308, 533],
                     high: [68, 297, 448, 106, 107, 534],
                     greeting: "Hiyah! Let me test your fighting spirit!",
                     defeat: "Ugh! I must train harder!",
                     victory: "Hiyah! Discipline wins!", weight: 2),
        TrainerClass(id: "battlegirl", title: "Battle Girl", sprite: "battlegirl-gen4",
                     names: ["Mei", "Helen", "Aya", "Nina", "Kali", "Jéssica"],
                     low: [66, 56, 236, 296, 447, 307, 532], mid: [67, 57, 237, 106, 107, 308, 533],
                     high: [68, 297, 448, 106, 107, 534],
                     greeting: "I've been training all day. Are you ready?",
                     defeat: "That was a real workout!",
                     victory: "Training pays off!", weight: 2),
        TrainerClass(id: "psychic-m", title: "Psychic", sprite: "psychic-gen4",
                     names: ["Greg", "Mark", "Fidel", "Norton", "Jared"],
                     low: [63, 79, 96, 177, 280, 433], mid: [64, 97, 178, 281, 203, 122],
                     high: [65, 80, 196, 282, 475, 97],
                     greeting: "I sensed you coming… and that you'd accept.",
                     defeat: "I didn't foresee that!",
                     victory: "Just as I predicted.", weight: 2),
        TrainerClass(id: "psychic-f", title: "Psychic", sprite: "psychicf-gen4",
                     names: ["Sasha", "Luna", "Emma", "Valéria", "Kayla"],
                     low: [63, 79, 96, 177, 280, 433], mid: [64, 97, 178, 281, 203, 122],
                     high: [65, 80, 196, 282, 475, 97],
                     greeting: "Your next keystroke… is a battle with me.",
                     defeat: "My visions were clouded…",
                     victory: "The future was clear to me.", weight: 2),
        TrainerClass(id: "scientist", title: "Scientist", sprite: "scientist-gen4",
                     names: ["Marc", "Ted", "Ed", "José", "Rodney", "Lowell"],
                     low: [81, 100, 88, 109, 137, 403], mid: [82, 101, 89, 110, 233, 404],
                     high: [462, 474, 110, 89, 405, 101],
                     greeting: "Fascinating keystroke rate! Allow me to collect some battle data.",
                     defeat: "The data… it doesn't lie. You're strong.",
                     victory: "Hypothesis confirmed!", prize: .gadgets, weight: 2),
        TrainerClass(id: "breeder-m", title: "Pokémon Breeder", sprite: "pokemonbreeder-gen4",
                     names: ["Theo", "Julio", "Kahlil", "Danilo"],
                     low: [172, 173, 174, 175, 298, 440, 447], mid: [25, 35, 176, 183, 113, 39],
                     high: [26, 468, 242, 36, 184, 40],
                     greeting: "I raise Pokémon with love. Show me how you raise yours!",
                     defeat: "You raise them well. Here — this Egg deserves a trainer like you.",
                     victory: "Love and care make Pokémon strong!", prize: .eggs, weight: 2),
        TrainerClass(id: "breeder-f", title: "Pokémon Breeder", sprite: "pokemonbreederf-gen4",
                     names: ["Ana", "Lydia", "Kim", "Sofia", "Tereza"],
                     low: [172, 173, 174, 175, 298, 440, 447], mid: [25, 35, 176, 183, 113, 39],
                     high: [26, 468, 242, 36, 184, 40],
                     greeting: "My Pokémon found an Egg! Battle me and maybe it's yours.",
                     defeat: "What a bond you have! Please, take care of this Egg.",
                     victory: "Raise them with love and come back!", prize: .eggs, weight: 2),
        TrainerClass(id: "gentleman", title: "Gentleman", sprite: "gentleman-gen4",
                     names: ["Arthur", "Thomas", "Alfred", "Preston", "Edmundo"],
                     low: [58, 52, 133, 209, 37, 228], mid: [58, 53, 210, 229, 38, 134],
                     high: [59, 229, 210, 53, 128, 241],
                     greeting: "Ah, a fellow trainer. Shall we have a civilized battle?",
                     defeat: "Splendid! Allow me to reward such a fine performance.",
                     victory: "A gentleman never boasts… but that was good.", prize: .rich, weight: 2),
        TrainerClass(id: "lady", title: "Lady", sprite: "lady-gen4",
                     names: ["Jessica", "Daphne", "Celia", "Gabriela", "Selma"],
                     low: [37, 52, 133, 300, 431, 174], mid: [38, 53, 135, 136, 432, 301],
                     high: [38, 196, 197, 470, 471, 700],
                     greeting: "A battle? How delightful. Do entertain me.",
                     defeat: "Oh my! You deserve a little something.",
                     victory: "Elegance always wins, dear.", prize: .rich, weight: 2),
        TrainerClass(id: "acetrainer-m", title: "Ace Trainer", sprite: "acetrainer-gen4dp",
                     names: ["Allen", "Zach", "Felix", "Rafael", "Bruno"],
                     low: [1, 4, 7, 152, 155, 158], mid: [2, 5, 8, 153, 156, 159],
                     high: [3, 6, 9, 154, 157, 160, 149, 445],
                     greeting: "I've been watching your commits. Let's see if you're the real deal.",
                     defeat: "You're the real deal. Take this — you've earned it.",
                     victory: "Not bad. Come back when you're stronger.",
                     prize: .expert, weight: 1, minLevel: 10, strong: true),
        TrainerClass(id: "acetrainer-f", title: "Ace Trainer", sprite: "acetrainerf-gen4dp",
                     names: ["Jennifer", "Laura", "Maria", "Camila", "Irene"],
                     low: [1, 4, 7, 152, 155, 158], mid: [2, 5, 8, 153, 156, 159],
                     high: [3, 6, 9, 154, 157, 160, 149, 445],
                     greeting: "Only the best trainers get my attention. You're one of them.",
                     defeat: "Impressive. This is for you.",
                     victory: "Keep training. You're close.",
                     prize: .expert, weight: 1, minLevel: 10, strong: true),
        TrainerClass(id: "dragontamer", title: "Dragon Tamer", sprite: "dragontamer-gen3",
                     names: ["Darien", "Aaron", "Erick", "Paulo"],
                     low: [147, 371, 443, 610], mid: [148, 372, 444, 611, 334],
                     high: [149, 373, 445, 612, 334, 230],
                     greeting: "Dragons answer only to the strong. Are you?",
                     defeat: "My dragons… bow to you.",
                     victory: "The dragons have spoken!",
                     prize: .expert, weight: 1, minLevel: 30, strong: true),
    ]

    static func byID(_ id: String) -> TrainerClass? { classes.first { $0.id == id } }
}

// MARK: - Boost items (temporary multipliers)

nonisolated enum TrainerBoostKind: String, Codable, Sendable, CaseIterable {
    case xSpeed, xAttack, luckyEgg

    var itemName: String {
        switch self {
        case .xSpeed: "X Speed"
        case .xAttack: "X Attack"
        case .luckyEgg: "Lucky Egg"
        }
    }

    /// What it does, in a few words.
    var effect: String {
        switch self {
        case .xSpeed: "Keyboard Exp. ×1.5"
        case .xAttack: "Commit Exp. ×1.5"
        case .luckyEgg: "All Exp. ×1.5"
        }
    }

    /// Extra multiplier while active (added to the source's multiplier).
    var bonus: Double { 0.5 }

    var duration: TimeInterval {
        switch self {
        case .xSpeed: 30 * 60
        case .xAttack: 60 * 60
        case .luckyEgg: 30 * 60
        }
    }
}

nonisolated struct TimedBoost: Codable, Sendable, Equatable {
    var kind: TrainerBoostKind
    var until: Date
}

nonisolated enum TrainerBoosts {
    /// Getting the same item again adds its time, up to this much in total.
    static let maxRemaining: TimeInterval = 3 * 60 * 60

    /// Adds an item: a fresh one starts now, a repeat extends the running one.
    static func granting(_ kind: TrainerBoostKind, to boosts: [TimedBoost], now: Date) -> [TimedBoost] {
        var result = active(boosts, now: now)
        let cap = now.addingTimeInterval(maxRemaining)
        if let i = result.firstIndex(where: { $0.kind == kind }) {
            result[i].until = min(cap, result[i].until.addingTimeInterval(kind.duration))
        } else {
            result.append(TimedBoost(kind: kind, until: min(cap, now.addingTimeInterval(kind.duration))))
        }
        return result
    }

    static func active(_ boosts: [TimedBoost], now: Date) -> [TimedBoost] {
        boosts.filter { $0.until > now }
    }

    /// The bonus an item adds right now (0 when it isn't running).
    static func bonus(_ kind: TrainerBoostKind, in boosts: [TimedBoost], now: Date) -> Double {
        active(boosts, now: now).contains { $0.kind == kind } ? kind.bonus : 0
    }
}

// MARK: - Challenges

nonisolated enum TrainerPrize: Sendable, Equatable {
    case exp
    case boost(TrainerBoostKind)
    case egg
}

nonisolated struct ChallengerMon: Sendable, Equatable {
    let speciesID: Int
    let level: Int
}

/// A trainer who spotted you.
nonisolated struct TrainerChallenger: Sendable, Equatable {
    let trainerClass: TrainerClass
    let name: String
    let team: [ChallengerMon]
    let prize: TrainerPrize

    var title: String { "\(trainerClass.title) \(name)" }
    var level: Int { team.map(\.level).max() ?? 1 }
}

nonisolated enum TrainerChallengeRules {
    /// At most this many challenges a day, at least this far apart.
    static let maxPerDay = 5
    static let minGap: TimeInterval = 30 * 60
    /// Only while you're actually working (typed in the last 3 minutes).
    static let activeWindow: TimeInterval = 3 * 60
    /// Rolled once a minute while active: about one challenge per active hour.
    static let chancePerMinute = 1.0 / 30
    /// A trainer waits this long before giving up.
    static let waitLimit: TimeInterval = 20 * 60
    /// Exp. per level: each fighter on a win / a loss, and the "rich" prize to the whole party.
    static let winXPPerLevel = 6
    static let lossXPPerLevel = 2
    static let prizeXPPerLevel = 12

    static func shouldOffer(now: Date, lastKeystrokeAt: Date?, lastOfferAt: Date?,
                            offersToday: Int, roll: Double) -> Bool {
        guard let typed = lastKeystrokeAt, now.timeIntervalSince(typed) <= activeWindow else { return false }
        guard offersToday < maxPerDay else { return false }
        if let last = lastOfferAt, now.timeIntervalSince(last) < minGap { return false }
        return roll < chancePerMinute
    }

    /// Builds a trainer around your team's level. `lastSpeciesID` keeps the
    /// species inside the generations you play with.
    static func challenger(playerLevel: Int, lastSpeciesID: Int, seed: UInt64) -> TrainerChallenger {
        var rng = SeededGenerator(seed: seed)
        let level = min(100, max(2, playerLevel))
        let eligible = TrainerCatalog.classes.filter { level >= $0.minLevel }
        let trainerClass = weightedPick(eligible, using: &rng) ?? TrainerCatalog.classes[0]
        let name = trainerClass.names[Int(rng.next() % UInt64(trainerClass.names.count))]

        // Team size grows with level; strong classes bring one more.
        var size = level < 10 ? 1 + Int(rng.next() % 2) : (level < 25 ? 2 : 2 + Int(rng.next() % 2))
        if trainerClass.strong { size += 1 }
        size = min(3, size)

        var pool = trainerClass.roster(forLevel: level).filter { $0 <= lastSpeciesID }
        if pool.isEmpty { pool = trainerClass.low.filter { $0 <= lastSpeciesID } }
        if pool.isEmpty { pool = [19, 16, 10].filter { $0 <= lastSpeciesID } }
        if pool.isEmpty { pool = [1] }
        var picks: [Int] = []
        while picks.count < min(size, pool.count) {
            let id = pool[Int(rng.next() % UInt64(pool.count))]
            if !picks.contains(id) { picks.append(id) }
        }
        let team = picks.map { id -> ChallengerMon in
            let offset = trainerClass.strong ? Int(rng.next() % 3) : -Int(rng.next() % 4)   // +0…2 / −3…0
            return ChallengerMon(speciesID: id, level: min(100, max(2, level + offset)))
        }
        return TrainerChallenger(trainerClass: trainerClass, name: name, team: team,
                                 prize: prize(for: trainerClass.prize, roll: unit(&rng), itemRoll: unit(&rng)))
    }

    /// The prize a class hands over, from two 0..<1 rolls.
    static func prize(for style: TrainerPrizeStyle, roll: Double, itemRoll: Double) -> TrainerPrize {
        func item(luckyChance: Double) -> TrainerPrize {
            if itemRoll < luckyChance { return .boost(.luckyEgg) }
            return itemRoll < luckyChance + (1 - luckyChance) * 0.55 ? .boost(.xSpeed) : .boost(.xAttack)
        }
        switch style {
        case .eggs: return .egg
        case .rich: return roll < 0.7 ? .exp : (roll < 0.9 ? item(luckyChance: 0.2) : .egg)
        case .expert: return roll < 0.7 ? item(luckyChance: 0.5) : (roll < 0.85 ? .egg : .exp)
        case .gadgets: return roll < 0.75 ? item(luckyChance: 0.15) : .exp
        case .standard: return roll < 0.4 ? .exp : (roll < 0.75 ? item(luckyChance: 0.2) : .egg)
        }
    }

    private static func weightedPick(_ classes: [TrainerClass], using rng: inout SeededGenerator) -> TrainerClass? {
        let total = classes.reduce(0) { $0 + max(0, $1.weight) }
        guard total > 0 else { return classes.first }
        var r = Int(rng.next() % UInt64(total))
        for c in classes {
            r -= max(0, c.weight)
            if r < 0 { return c }
        }
        return classes.last
    }

    private static func unit(_ rng: inout SeededGenerator) -> Double {
        Double(rng.next() % 1_000_000) / 1_000_000
    }
}

// MARK: - Saved state

nonisolated struct TrainerState: Codable, Sendable, Equatable {
    /// Your look (a Showdown trainer sprite id); "" until you pick one.
    var spriteID = ""
    /// Items running right now.
    var boosts: [TimedBoost] = []
    var defeated = 0
    var lost = 0
    /// Day (DayKey) the offer counter belongs to.
    var offerDay = ""
    var offersToday = 0
    var lastOfferAt: Date?

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        spriteID = c.value(.spriteID, or: "")
        boosts = c.value(.boosts, or: [])
        defeated = c.value(.defeated, or: 0)
        lost = c.value(.lost, or: 0)
        offerDay = c.value(.offerDay, or: "")
        offersToday = c.value(.offersToday, or: 0)
        lastOfferAt = c.value(.lastOfferAt, or: nil)
    }
}
