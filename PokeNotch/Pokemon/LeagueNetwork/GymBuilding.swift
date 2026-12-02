//
//  GymBuilding.swift
//  PokeNotch
//
//  Building up your gym. Every League fight pays prize money; you spend it on six
//  parts of the gym (three levels each) and, at the end, a golden statue of the
//  region's legend. All of it belongs to the region: when you move, you start from
//  nothing again. What stays with you for good are the stars that gym earned (more
//  prize money everywhere, and money to start with) and one part you pack.
//
//  Pure rules and a small record in extras.json (it never grows). Unit tested.
//

import Foundation

// MARK: - The parts of a gym

/// Raw values are saved: never rename them.
nonisolated enum GymPart: String, Codable, Sendable, CaseIterable, Identifiable {
    case floor, stands, training, crew, healing, garden

    static let maxLevel = 3

    var id: String { rawValue }

    var name: String {
        switch self {
        case .floor: "Battle Floor"
        case .stands: "Stands"
        case .training: "Training Hall"
        case .crew: "Gym Trainers"
        case .healing: "Healing Room"
        case .garden: "Candy Garden"
        }
    }

    /// What you own at `level` ("Wooden benches").
    func built(_ level: Int) -> String {
        let names: [String] = switch self {
        case .floor: ["Painted court", "Colored court", "Stage lights"]
        case .stands: ["Wooden benches", "Full stands", "Grandstand"]
        case .training: ["Punching bag", "Weights", "Full equipment"]
        case .crew: ["One trainer", "Two trainers", "Three trainers"]
        case .healing: ["First aid", "Healing machine", "Full clinic"]
        case .garden: ["Candy pot", "Candy bushes", "Candy hedge"]
        }
        return names[min(names.count, max(1, level)) - 1]
    }

    /// The thing each level adds to your room, on the Decor page.
    func piece(_ level: Int) -> String {
        let names: [String] = switch self {
        case .floor: ["Court lines", "Court color", "Stage lights"]
        case .stands: ["Benches", "Full stands", "Grandstand"]
        case .training: ["Punching bag", "Weights", "Machine"]
        case .crew: ["Trainer 1", "Trainer 2", "Trainer 3"]
        case .healing: ["First aid", "Healer", "Clinic"]
        case .garden: ["Pot", "Bushes", "Hedge"]
        }
        return names[min(names.count, max(1, level)) - 1]
    }

    /// Each level adds something beside the last one (a bag, then weights). The
    /// others replace it (benches become full stands).
    var stacks: Bool {
        switch self {
        case .floor, .training, .crew: true
        case .stands, .healing, .garden: false
        }
    }

    /// What `level` does, in a few words.
    func effect(_ level: Int) -> String {
        let l = min(Self.maxLevel, max(1, level))
        switch self {
        case .floor:
            let stats = Int(((LeagueBalance.typeStatBonus + GymBuilding.floorStats[l]) * 100).rounded())
            return "Your type: stats +\(stats)%, moves +\(Int(((LeagueBalance.typeMovePower + GymBuilding.floorMoves[l] - 1) * 100).rounded()))%"
        case .stands: return "Prize money +\(Int((GymBuilding.standsPrize[l] * 100).rounded()))%"
        case .training:
            return ["", "Team gets Exp. from the gym's own wins", "Team gets twice the Exp. from its wins",
                    "Team gets triple Exp. from its wins"][l]
        case .crew: return "\(Int((GymBuilding.crewHelp[l] * 100).rounded()))% fewer losses in the gym's own fights"
        case .healing: return "Losses cost \(Int((GymBuilding.healingCut[l] * 100).rounded()))% less PDL"
        case .garden: return "\(GymBuilding.gardenCandy[l]) candy every day"
        }
    }
}

// MARK: - What's built (saved)

nonisolated struct GymBuild: Codable, Sendable, Equatable {
    /// Prize money in hand.
    var funds = 0
    /// Everything this gym has paid you.
    var earned = 0
    /// Part → level (missing = not built).
    var levels: [String: Int] = [:]
    /// The region's golden statue.
    var statue = false
    /// The last time you picked the garden's candy.
    var pickedAt: Date?
    /// Paid for the fights from before gyms had prize money.
    var settled = false
    /// Things you own but don't want to see in your room ("training.1", "statue").
    /// Only their looks: hidden things keep working.
    var hidden: Set<String> = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        funds = max(0, c.value(.funds, or: 0))
        earned = max(0, c.value(.earned, or: 0))
        levels = c.value(.levels, or: [:])
        statue = c.value(.statue, or: false)
        pickedAt = c.value(.pickedAt, or: nil)
        settled = c.value(.settled, or: false)
        hidden = c.value(.hidden, or: [])
    }

    func level(_ part: GymPart) -> Int { min(GymPart.maxLevel, max(0, levels[part.rawValue] ?? 0)) }

    /// How many upgrades are done, out of `GymBuilding.totalUpgrades`.
    var upgrades: Int { GymPart.allCases.reduce(0) { $0 + level($1) } + (statue ? 1 : 0) }
    /// 1 (just opened) to 20 (everything built).
    var gymLevel: Int { 1 + upgrades }
    var stars: Int { GymBuilding.stars(level: gymLevel, statue: statue) }
    var builtParts: [GymPart] { GymPart.allCases.filter { level($0) > 0 } }
}

// MARK: - What shows in your room

nonisolated extension GymBuild {
    private static let statueKey = "statue"
    private static func key(_ part: GymPart, _ level: Int) -> String { "\(part.rawValue).\(level)" }

    /// The levels you see: every one you didn't hide, or just the best of them for
    /// parts where each level replaces the last.
    func shown(_ part: GymPart) -> Set<Int> {
        let levels = (0..<level(part)).map { $0 + 1 }.filter { !hidden.contains(Self.key(part, $0)) }
        return part.stacks ? Set(levels) : Set(levels.suffix(1))
    }

    var showsStatue: Bool { statue && !hidden.contains(Self.statueKey) }

    /// Shows or hides one thing you own. For parts where levels replace each other,
    /// this picks which one you see; picking the one you see hides the part.
    mutating func toggle(_ part: GymPart, _ level: Int) {
        let owned = self.level(part)
        guard (1...GymPart.maxLevel).contains(level), level <= owned else { return }
        let key = Self.key(part, level)
        if part.stacks {
            if hidden.remove(key) == nil { hidden.insert(key) }
        } else {
            let hide = shown(part).contains(level)
            for l in 1...owned {
                if hide || l > level { hidden.insert(Self.key(part, l)) } else { hidden.remove(Self.key(part, l)) }
            }
        }
    }

    mutating func toggleStatue() {
        guard statue else { return }
        if hidden.remove(Self.statueKey) == nil { hidden.insert(Self.statueKey) }
    }
}

/// A gym you left behind.
nonisolated struct PastGym: Codable, Sendable, Equatable, Identifiable {
    var region: String
    var name: String
    var type: String
    var badgeArt: Int
    var badgeTint: Int
    var level: Int
    var stars: Int
    var statue: Bool
    var rank: LeagueRank
    var wins: Int
    var losses: Int
    var earned: Int
    var foundedAt: Date
    var closedAt: Date

    var id: String { "\(region)-\(closedAt.timeIntervalSince1970)" }
    var days: Int { max(0, Int(closedAt.timeIntervalSince(foundedAt) / 86_400)) }

    init(region: GymRegion, state: RegionLeagueState, gym: PlayerGym, closedAt: Date) {
        self.region = region.rawValue
        name = gym.name; type = gym.type; badgeArt = gym.badgeArt; badgeTint = gym.badgeTint
        level = state.build.gymLevel; stars = state.build.stars; statue = state.build.statue
        rank = state.rank; wins = state.wins; losses = state.losses; earned = state.build.earned
        foundedAt = gym.foundedAt
        self.closedAt = closedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        region = c.value(.region, or: "kanto")
        name = c.value(.name, or: "My Gym")
        type = c.value(.type, or: "normal")
        badgeArt = c.value(.badgeArt, or: 1)
        badgeTint = c.value(.badgeTint, or: 0)
        level = c.value(.level, or: 1)
        stars = c.value(.stars, or: 0)
        statue = c.value(.statue, or: false)
        rank = c.value(.rank, or: .gymLeader)
        wins = c.value(.wins, or: 0)
        losses = c.value(.losses, or: 0)
        earned = c.value(.earned, or: 0)
        closedAt = c.value(.closedAt, or: Date())
        foundedAt = c.value(.foundedAt, or: closedAt)
    }
}

// MARK: - Rules

nonisolated enum GymBuilding {
    // What each level (0…3) gives.
    /// Added to the type bonus on stats / to the type bonus on move power.
    static let floorStats = [0, 0.02, 0.04, 0.06]
    static let floorMoves = [0, 0.03, 0.06, 0.10]
    static let standsPrize = [0, 0.20, 0.45, 0.80]
    /// Share of the fights your gym would lose on its own that it wins instead.
    static let crewHelp = [0, 0.10, 0.20, 0.30]
    /// Share of the PDL a loss would cost that you keep.
    static let healingCut = [0, 0.15, 0.30, 0.50]
    static let gardenCandy = [0, 1, 2, 3]
    /// Exp. per Pokémon when your gym wins on its own: their level × this.
    static let trainingExp = [0, 1, 2, 3]

    // Prices
    static func price(_ part: GymPart, level: Int) -> Int {
        let prices: [Int] = switch part {
        case .stands, .healing: [600, 2_400, 6_000]
        case .training: [700, 2_600, 6_500]
        case .garden: [800, 2_800, 7_000]
        case .floor, .crew: [900, 3_200, 7_500]
        }
        return prices[min(prices.count, max(1, level)) - 1]
    }
    static let statuePrice = 25_000

    /// The gym level each step needs: spread out first, then go deep.
    static let levelNeeded = [1, 5, 11]
    static let statueLevel = 17
    static let totalUpgrades = GymPart.allCases.count * GymPart.maxLevel + 1
    static let maxGymLevel = totalUpgrades + 1

    // Stars
    /// A star at gym levels 5, 9, 13 and 17; the fifth is the statue.
    static func stars(level: Int, statue: Bool) -> Int {
        statue ? 5 : min(4, max(0, (level - 1) / 4))
    }

    static func grade(_ stars: Int) -> String {
        ["Small Gym", "Town Gym", "City Gym", "Grand Gym", "Master Gym", "Legendary Gym"][min(5, max(0, stars))]
    }

    /// The gym level the next star needs (nil: the statue, or nothing left).
    static func nextStarLevel(_ build: GymBuild) -> Int? {
        let next = build.stars + 1
        return next <= 4 ? next * 4 + 1 : nil
    }

    // Building
    enum Step: Sendable, Equatable {
        case done
        case needsLevel(Int)
        case needsMoney(Int)
        case ready(Int)
    }

    static func next(_ part: GymPart, _ build: GymBuild) -> Step {
        let level = build.level(part)
        guard level < GymPart.maxLevel else { return .done }
        let needed = levelNeeded[level]
        if build.gymLevel < needed { return .needsLevel(needed) }
        let price = price(part, level: level + 1)
        return build.funds >= price ? .ready(price) : .needsMoney(price)
    }

    static func nextStatue(_ build: GymBuild) -> Step {
        if build.statue { return .done }
        if build.gymLevel < statueLevel { return .needsLevel(statueLevel) }
        return build.funds >= statuePrice ? .ready(statuePrice) : .needsMoney(statuePrice)
    }

    static func canBuild(_ build: GymBuild) -> Bool {
        func ready(_ step: Step) -> Bool { if case .ready = step { true } else { false } }
        return ready(nextStatue(build)) || GymPart.allCases.contains { ready(next($0, build)) }
    }

    // Prize money
    static let basePrize = 300
    static let hardPrize = 600
    static let promotionPrize = 1_500
    static let lossPrize = 100

    static func rankPrize(_ rank: LeagueRank) -> Double {
        switch rank {
        case .gymLeader: 1
        case .eliteFour: 1.25
        case .champion: 1.5
        }
    }

    /// The crowd: ×0.8 with no reputation, ×1.5 when everyone knows your gym.
    static func crowd(reputation: Int) -> Double { 0.8 + 0.7 * Double(min(100, max(0, reputation))) / 100 }

    static func crowdName(reputation: Int) -> String {
        switch reputation {
        case ..<20: "Almost empty"
        case ..<40: "A few fans"
        case ..<60: "Half full"
        case ..<80: "Good crowd"
        case ..<95: "Packed"
        default: "Sold out"
        }
    }

    /// What a fight pays. The statue keeps the house full whatever people say.
    static func prize(kind: LeagueChallengeKind, won: Bool, rank: LeagueRank, reputation: Int, build: GymBuild,
                      heritage: Int) -> Int {
        let base: Int = switch (won, kind) {
        case (false, _): lossPrize
        case (true, .promotion): promotionPrize
        case (true, _): kind.isHard ? hardPrize : basePrize
        }
        let crowd = crowd(reputation: build.statue ? 100 : reputation)
        let total = Double(base) * rankPrize(rank) * crowd * (1 + standsPrize[build.level(.stands)]) * heritagePrize(heritage)
        return Int((total / 10).rounded()) * 10
    }

    // What you keep when you move
    static let prizePerStar = 0.04
    static let startFundsPerStar = 400
    static let maxPastGyms = 24

    static func heritagePrize(_ stars: Int) -> Double { 1 + prizePerStar * Double(max(0, stars)) }
    static func startFunds(_ stars: Int) -> Int { startFundsPerStar * max(0, stars) }

    /// A new gym: the money your stars are worth and the part you packed.
    static func opening(heritage: Int, packed: GymPart?, now: Date) -> GymBuild {
        var build = GymBuild()
        build.settled = true
        build.funds = startFunds(heritage)
        if let packed {
            build.levels[packed.rawValue] = 1
            if packed == .garden { build.pickedAt = now }
        }
        return build
    }

    /// Prize money for the fights a gym had before prize money existed.
    static func backPay(wins: Int, losses: Int) -> Int { basePrize * max(0, wins) + lossPrize * max(0, losses) }

    // The garden
    /// Candy waiting in the garden (once a day).
    static func gardenReady(_ build: GymBuild, now: Date, calendar: Calendar = .current) -> Int {
        let level = build.level(.garden)
        guard level > 0 else { return 0 }
        if let picked = build.pickedAt, calendar.isDate(picked, inSameDayAs: now) || picked > now { return 0 }
        return gardenCandy[level]
    }

    /// The PDL a result moves, with your healing room.
    static func pdl(_ delta: Int, build: GymBuild) -> Int {
        guard delta < 0 else { return delta }
        return -Int((Double(-delta) * (1 - healingCut[build.level(.healing)])).rounded())
    }

    /// "3,200".
    static func amount(_ amount: Int) -> String { amount.formatted(.number.grouping(.automatic).locale(Locale(identifier: "en_US"))) }
    /// "₽3,200", for sentences (screens draw the sign: MoneyText).
    static func money(_ amount: Int) -> String { "₽" + self.amount(amount) }
}

// MARK: - The golden statues

/// One per region, only for a gym that has almost everything.
nonisolated enum GymStatue {
    static func species(_ region: GymRegion) -> Int {
        switch region {
        case .kanto: 150
        case .johto: 250
        case .hoenn: 384
        case .sinnoh: 483
        case .unova: 643
        case .kalos: 716
        case .galar: 888
        case .paldea: 1007
        }
    }

    static func legend(_ region: GymRegion) -> String {
        switch region {
        case .kanto: "Mewtwo"
        case .johto: "Ho-Oh"
        case .hoenn: "Rayquaza"
        case .sinnoh: "Dialga"
        case .unova: "Reshiram"
        case .kalos: "Xerneas"
        case .galar: "Zacian"
        case .paldea: "Koraidon"
        }
    }

    static func name(_ region: GymRegion) -> String { "Golden \(legend(region))" }
}
