//
//  FriendCode.swift
//  PokeNotch
//
//  Your gym and team as one piece of text you send to a friend, who pastes it in
//  their PokeNotch to battle you. Everything is inside the text: there's no server,
//  no account and no connection between the two Macs. Anyone can write one by hand,
//  so nothing in it is trusted: see `FriendPass.checked`.
//

import Foundation

// MARK: - What's in a code

nonisolated struct FriendMon: Codable, Sendable, Equatable {
    /// PokéAPI id (a regional form has its own).
    var id: Int
    var level: Int
    var moves: [String] = []
    var nickname = ""
    var shiny = false
    var prestige = 0
    /// The Mega form it becomes in battle ("lucario-mega").
    var mega = ""

    enum CodingKeys: String, CodingKey {
        case id = "i", level = "l", moves = "m", nickname = "n", shiny = "s", prestige = "p", mega = "g"
    }

    init(id: Int, level: Int, moves: [String] = [], nickname: String = "", shiny: Bool = false, prestige: Int = 0, mega: String = "") {
        self.id = id; self.level = level; self.moves = moves; self.nickname = nickname
        self.shiny = shiny; self.prestige = prestige; self.mega = mega
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        level = c.value(.level, or: 1)
        moves = c.value(.moves, or: [])
        nickname = c.value(.nickname, or: "")
        shiny = c.value(.shiny, or: false)
        prestige = c.value(.prestige, or: 0)
        mega = c.value(.mega, or: "")
    }

    /// Plain fields are left out, to keep the code short.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(level, forKey: .level)
        if !moves.isEmpty { try c.encode(moves, forKey: .moves) }
        if !nickname.isEmpty { try c.encode(nickname, forKey: .nickname) }
        if shiny { try c.encode(shiny, forKey: .shiny) }
        if prestige > 0 { try c.encode(prestige, forKey: .prestige) }
        if !mega.isEmpty { try c.encode(mega, forKey: .mega) }
    }
}

/// A friend as their code describes them.
nonisolated struct FriendPass: Codable, Sendable, Equatable {
    /// Made once per save: a newer code from the same friend replaces the old one.
    var id: String
    var name: String
    var look: String
    var gym: String
    var type: String
    var badgeArt: Int
    var badgeTint: Int
    var region: String
    var rank: LeagueRank
    /// Their room at that rank (GymLook, EliteRoomLook or ChampionRoomLook).
    var room: Int
    var stars: Int
    var wins: Int
    var losses: Int
    var title: String
    var intro: String
    /// What they say when they beat you, and when you beat them.
    var onWin: String
    var onLose: String
    var team: [FriendMon]
    /// When they copied it (seconds since 1970): an older code never replaces a newer one.
    var made: Int

    enum CodingKeys: String, CodingKey {
        case id = "i", name = "n", look = "l", gym = "g", type = "t", badgeArt = "b", badgeTint = "c", region = "r"
        case rank = "k", room = "o", stars = "s", wins = "w", losses = "x", title = "e", intro = "a", onWin = "v"
        case onLose = "d", team = "m", made = "z"
    }

    init(id: String, name: String, look: String, gym: PlayerGym, region: GymRegion, rank: LeagueRank, stars: Int,
         wins: Int, losses: Int, team: [FriendMon], made: Int = 0) {
        self.made = made
        self.id = id; self.name = name; self.look = look
        self.gym = gym.name; type = gym.type; badgeArt = gym.badgeArt; badgeTint = gym.badgeTint
        self.region = region.rawValue; self.rank = rank; room = gym.room(for: rank); self.stars = stars
        self.wins = wins; self.losses = losses
        title = gym.title; intro = gym.intro; onWin = gym.onWin; onLose = gym.onLose
        self.team = team
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        team = try c.decode([FriendMon].self, forKey: .team)
        name = c.value(.name, or: "")
        look = c.value(.look, or: "")
        gym = c.value(.gym, or: "")
        type = c.value(.type, or: "normal")
        badgeArt = c.value(.badgeArt, or: 1)
        badgeTint = c.value(.badgeTint, or: 0)
        region = c.value(.region, or: "")
        rank = c.value(.rank, or: .gymLeader)
        room = c.value(.room, or: 0)
        stars = c.value(.stars, or: 0)
        wins = c.value(.wins, or: 0)
        losses = c.value(.losses, or: 0)
        title = c.value(.title, or: "")
        intro = c.value(.intro, or: "")
        onWin = c.value(.onWin, or: "")
        onLose = c.value(.onLose, or: "")
        made = c.value(.made, or: 0)
    }

    /// The day this team was copied (nil when the code doesn't say).
    var madeAt: Date? { made > 0 ? Date(timeIntervalSince1970: TimeInterval(made)) : nil }

    /// Nothing but the moment it was copied is different.
    func sameTeam(as other: FriendPass) -> Bool {
        var a = self, b = other
        a.made = 0; b.made = 0
        return a == b
    }

    /// The same friend with everything kept inside what the game allows, or nil when
    /// there's no team to battle.
    var checked: FriendPass? {
        func clean(_ text: String, _ limit: Int) -> String {
            let plain = text.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) && !CharacterSet.newlines.contains($0) }
            return String(String.UnicodeScalarView(plain).prefix(limit * 4)).trimmingCharacters(in: .whitespaces).prefix(limit).description
        }
        func slug(_ text: String, _ limit: Int) -> Bool {
            !text.isEmpty && text.count <= limit && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        }
        guard slug(id, 16) else { return nil }
        var p = self
        p.name = clean(name, 24)
        if p.name.isEmpty { p.name = "Trainer" }
        p.look = slug(look, 40) ? look : "acetrainer-gen4dp"
        p.type = TypeChart.allTypes.contains(type) ? type : "normal"
        p.gym = clean(gym, 28)
        if p.gym.isEmpty { p.gym = GymPresets.gymName(trainer: p.name, type: p.type) }
        p.badgeArt = GymPresets.badgeArts.contains(badgeArt) ? badgeArt : 1
        p.badgeTint = BadgeTint(rawValue: badgeTint) == nil ? 0 : badgeTint
        p.region = GymRegion(rawValue: region)?.rawValue ?? GymRegion.kanto.rawValue
        p.stars = min(5, max(0, stars))
        p.wins = min(999_999, max(0, wins))
        p.losses = min(999_999, max(0, losses))
        // A date far ahead would make every newer code look old.
        p.made = min(Int(Date().timeIntervalSince1970) + 86_400, max(0, made))
        p.title = clean(title, GymPresets.maxTitle)
        p.intro = clean(intro, GymPresets.maxLine)
        p.onWin = clean(onWin, GymPresets.maxLine)
        p.onLose = clean(onLose, GymPresets.maxLine)
        p.team = team.prefix(LeagueBalance.teamSize).compactMap { mon in
            // Real species, then PokéAPI's range of other forms.
            guard (1...1_025).contains(mon.id) || (10_001...10_400).contains(mon.id) else { return nil }
            var m = mon
            m.level = min(100, max(1, mon.level))
            m.moves = Array(mon.moves.prefix(4)).filter { MoveCatalog.move($0) != nil }
            m.nickname = clean(mon.nickname, 14)
            m.prestige = min(FriendRules.maxPrestige, max(0, mon.prestige))
            m.mega = slug(mon.mega, 40) ? mon.mega : ""
            return m
        }
        return p.team.isEmpty ? nil : p
    }

    var level: Int { team.map(\.level).max() ?? 1 }
    /// "Ana, the Ice Queen".
    var speaker: String { title.isEmpty ? name : "\(name), \(title)" }
}

// MARK: - The text itself

nonisolated enum FriendCode {
    static let version = 1
    static let prefix = "POKENOTCH"

    enum Problem: Error, Sendable, Equatable {
        case notFound, broken, newer

        var text: String {
            switch self {
            case .notFound: "There's no gym code in what you copied. Copy your friend's whole message first."
            case .broken: "Part of that code is missing. Ask your friend to send it again and copy the whole message."
            case .newer: "That code is from a newer version of PokeNotch. Update yours to battle this friend."
            }
        }
    }

    /// "POKENOTCH1-…": only letters and digits, so chats never reformat it.
    static func encode(_ pass: FriendPass) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let json = try? encoder.encode(pass),
              let packed = try? (json as NSData).compressed(using: .zlib) as Data else { return nil }
        return "\(prefix)\(version)-\(Base62.encode(packed + checksum(packed)))"
    }

    /// Reads a code out of any text (a whole chat message is fine).
    static func decode(_ text: String) -> Result<FriendPass, Problem> {
        guard text.utf8.count <= 20_000,
              let match = text.firstMatch(of: /POKENOTCH([0-9]{1,3})-([0-9A-Za-z]+)/) else { return .failure(.notFound) }
        guard let found = Int(match.1), found <= version else { return .failure(.newer) }
        guard match.2.utf8.count <= 4_000, let bytes = Base62.decode(String(match.2)), bytes.count > 4 else { return .failure(.broken) }
        let packed = bytes.dropLast(4)
        guard Data(bytes.suffix(4)) == checksum(Data(packed)),
              let json = try? (Data(packed) as NSData).decompressed(using: .zlib) as Data, json.count <= 64_000,
              let pass = try? JSONDecoder().decode(FriendPass.self, from: json), let checked = pass.checked else {
            return .failure(.broken)
        }
        return .success(checked)
    }

    /// Catches a code that was cut short or mistyped (FNV-1a).
    private static func checksum(_ data: Data) -> Data {
        var hash: UInt32 = 0x811C_9DC5
        for byte in data { hash = (hash ^ UInt32(byte)) &* 0x0100_0193 }
        return Data([24, 16, 8, 0].map { UInt8(truncatingIfNeeded: hash >> $0) })
    }
}

/// Bytes as letters and digits.
nonisolated enum Base62 {
    private static let alphabet = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")
    private static let values = Dictionary(uniqueKeysWithValues: alphabet.enumerated().map { ($1, $0) })

    static func encode(_ data: Data) -> String {
        // A leading 1 keeps zeros at the front.
        String(convert([1] + data.map(Int.init), from: 256, to: 62).map { alphabet[$0] })
    }

    static func decode(_ text: String) -> Data? {
        let digits = text.compactMap { values[$0] }
        guard digits.count == text.count else { return nil }
        let bytes = convert(digits, from: 62, to: 256)
        guard bytes.first == 1 else { return nil }
        return Data(bytes.dropFirst().map { UInt8($0) })
    }

    /// A number's digits (biggest first) in another base.
    private static func convert(_ digits: [Int], from: Int, to: Int) -> [Int] {
        var out: [Int] = []
        for digit in digits {
            var carry = digit
            for i in out.indices {
                carry += out[i] * from
                out[i] = carry % to
                carry /= to
            }
            while carry > 0 {
                out.append(carry % to)
                carry /= to
            }
        }
        return out.reversed()
    }
}

// MARK: - Friends you've added (saved)

nonisolated struct LeagueFriend: Codable, Sendable, Equatable, Identifiable {
    var pass: FriendPass
    var addedAt: Date
    /// Battles you won and lost against their team.
    var wins = 0
    var losses = 0
    var lastFought: Date?

    var id: String { pass.id }

    init(pass: FriendPass, addedAt: Date) {
        self.pass = pass
        self.addedAt = addedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pass = try c.decode(FriendPass.self, forKey: .pass)
        addedAt = c.value(.addedAt, or: Date())
        wins = c.value(.wins, or: 0)
        losses = c.value(.losses, or: 0)
        lastFought = c.value(.lastFought, or: nil)
    }

    /// "You lead 2–1"
    var score: String {
        if wins + losses == 0 { return "No battles yet" }
        if wins == losses { return "Tied \(wins)–\(losses)" }
        return wins > losses ? "You lead \(wins)–\(losses)" : "\(pass.name) leads \(losses)–\(wins)"
    }
}

nonisolated struct FriendsState: Codable, Sendable, Equatable {
    /// Your own id, inside your codes.
    var myID = ""
    var list: [LeagueFriend] = []
    /// Everyone battles at the same level (like the games' link battles).
    var evenLevels = false
    /// The last day a win against a friend paid something.
    var paidDay = ""

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        myID = c.value(.myID, or: "")
        list = c.value(.list, or: [])
        evenLevels = c.value(.evenLevels, or: false)
        paidDay = c.value(.paidDay, or: "")
    }
}

nonisolated enum FriendRules {
    static let maxFriends = 20
    static let evenLevel = 50
    static let maxPrestige = 20
    /// Paid once a day, for your first win against any friend.
    static let candy = 3
    static let expPerLevel = 6

    /// Ten letters and digits, made once.
    static func newID() -> String {
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        return String((0..<10).map { _ in alphabet[Int.random(in: 0..<alphabet.count)] })
    }

    /// What gets copied: a message for your friend, with the code in it.
    static func message(code: String, gym: String) -> String {
        "Come battle me at \(gym) in PokeNotch! Copy this whole message, then open League, Challengers, Friends and click Paste a code.\n\n\(code)"
    }

}
