//
//  EventCalendar.swift
//  PokeNotch
//
//  The year's events: festivals on fixed or moving dates (Easter, Carnival, Lunar
//  New Year, the full moon…), a swarm of one evolution line at the start of every
//  month, a theme for each work day, two time-of-day events, the weekend's Community
//  Day and a different outbreak every day. Adding one is adding a row to a table.
//  Pure value logic — unit tested.
//

import Foundation

nonisolated struct GameEvent: Sendable, Equatable, Identifiable {
    let id: String
    let name: String
    /// The line shown on the Partner screen, in the games' voice.
    let detail: String
    let icon: String
    let boostedTypes: [String]
    /// A species listed twice is twice as likely.
    var featuredSpecies: [Int]
    /// Chance an encounter is drawn from this event (featured species / types).
    let biasChance: Double
    /// Shiny odds are divided by this for featured species.
    let shinyBoost: Int

    /// The event without species past the player's newest generation (nil when
    /// that leaves nothing to find).
    func limited(toLastSpecies last: Int) -> GameEvent? {
        var copy = self
        copy.featuredSpecies = featuredSpecies.filter { $0 <= last }
        return copy.featuredSpecies.isEmpty && boostedTypes.isEmpty ? nil : copy
    }

    /// The event for an encounter at `level`: each featured species steps down its
    /// line until it fits ("Gible and Gabite" at level 10 is all Gible), and the
    /// ones with nothing that fits (Lapras at 10) drop out. Nil when that leaves
    /// nothing to find.
    func fitted(level: Int, lastSpeciesID: Int = 1025) -> GameEvent? {
        var copy = self
        copy.featuredSpecies = featuredSpecies.compactMap { WildLevels.fitDown($0, level: level, lastSpeciesID: lastSpeciesID)?.id }
        return copy.featuredSpecies.isEmpty && boostedTypes.isEmpty ? nil : copy
    }
}

/// When an event is on.
nonisolated enum EventWhen: Sendable, Equatable {
    /// First and last day as month × 100 + day, every year (1231 → 102 wraps the year).
    case dates(Int, Int)
    /// Calendar weekdays (1 = Sunday … 7 = Saturday).
    case weekdays(Set<Int>)
    case hours(Range<Int>)
    /// Days counted from Easter Sunday (Carnival is before it).
    case easter(ClosedRange<Int>)
    /// Days counted from the nth such weekday of a month (Black Friday is the day
    /// after November's 4th Thursday).
    case nthWeekday(Int, weekday: Int, month: Int, days: ClosedRange<Int>)
    /// The nth day of the year.
    case dayOfYear(Int)
    case friday13
    case fullMoon

    func contains(_ date: Date, calendar: Calendar) -> Bool {
        let c = calendar.dateComponents([.year, .month, .day, .weekday, .hour], from: date)
        guard let year = c.year, let month = c.month, let day = c.day, let weekday = c.weekday, let hour = c.hour else { return false }
        func daysFrom(_ month: Int, _ day: Int) -> Int {
            guard let other = calendar.date(from: DateComponents(year: year, month: month, day: day)) else { return .max }
            return calendar.dateComponents([.day], from: other, to: calendar.startOfDay(for: date)).day ?? .max
        }
        switch self {
        case let .dates(first, last):
            let today = month * 100 + day
            return first <= last ? (first...last).contains(today) : today >= first || today <= last
        case let .weekdays(days): return days.contains(weekday)
        case let .hours(range): return range.contains(hour)
        case let .easter(range):
            let easter = EventDates.easter(year: year)
            return range.contains(daysFrom(easter.month, easter.day))
        case let .nthWeekday(n, wanted, wantedMonth, range):
            guard let first = calendar.date(from: DateComponents(year: year, month: wantedMonth, day: 1)) else { return false }
            let firstWeekday = calendar.component(.weekday, from: first)
            return range.contains(daysFrom(wantedMonth, 1 + (wanted - firstWeekday + 7) % 7 + (n - 1) * 7))
        case let .dayOfYear(n): return daysFrom(1, 1) + 1 == n
        case .friday13: return weekday == 6 && day == 13
        case .fullMoon: return EventDates.isFullMoon(on: date, calendar: calendar)
        }
    }
}

nonisolated enum EventDates {
    /// Easter Sunday (Gregorian), by the anonymous Computus.
    static func easter(year: Int) -> (month: Int, day: Int) {
        let a = year % 19, b = year / 100, c = year % 100
        let d = b / 4, e = b % 4, f = (b + 8) / 25, g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30, i = c / 4, k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7, m = (a + 11 * h + 22 * l) / 451
        let n = h + l - 7 * m + 114
        return (n / 31, n % 31 + 1)
    }

    /// The day the (mean) full moon falls on.
    static func isFullMoon(on date: Date, calendar: Calendar) -> Bool {
        let synodicMonth = 29.530588853 * 86_400
        // New moon of 2000-01-06 18:14 UTC; full half a month later.
        let full = 947_182_440.0 + synodicMonth / 2
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return false }
        func moons(_ d: Date) -> Double { ((d.timeIntervalSince1970 - full) / synodicMonth).rounded(.up) }
        return moons(end) > moons(start)
    }

    /// Lunar New Year to the Lantern Festival: the year's animal (0 = Rat … 11 = Pig), nil otherwise.
    static func lunarNewYearAnimal(on date: Date, calendar: Calendar) -> Int? {
        var lunar = Calendar(identifier: .chinese)
        lunar.timeZone = calendar.timeZone
        let c = lunar.dateComponents([.year, .month, .day], from: date)
        guard let year = c.year, c.month == 1, c.isLeapMonth != true, let day = c.day, day <= 15 else { return nil }
        return (year - 1) % 12
    }

    /// Whole days since a fixed Saturday (2001-01-06), by the calendar's own days.
    static func dayNumber(of date: Date, calendar: Calendar) -> Int {
        guard let start = calendar.date(from: DateComponents(year: 2001, month: 1, day: 6)) else { return 0 }
        return calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: date)).day ?? 0
    }
}

nonisolated struct EventRule: Sendable {
    let key: String
    let name: String
    let when: EventWhen
    let icon: String
    var types: [String] = []
    let featured: [Int]
    var bias = 0.35
    var shiny = 2
    let detail: String

    func event(year: Int) -> GameEvent {
        GameEvent(id: "\(key)-\(year)", name: name, detail: detail, icon: icon, boostedTypes: types,
                  featuredSpecies: featured, biasChance: bias, shinyBoost: shiny)
    }
}

nonisolated enum SeasonalEvents {
    // MARK: Festivals

    static let festivals: [EventRule] = [
        EventRule(key: "newyear", name: "New Year Fireworks", when: .dates(1231, 102), icon: "fireworks", types: ["fire"],
                  featured: [433, 358, 175, 607, 311, 312], shiny: 4,
                  detail: "Happy New Year! Bells are ringing and Fire types light up the sky."),
        EventRule(key: "beach", name: "Beach Week", when: .dates(110, 120), icon: "beach.umbrella.fill", types: ["water"],
                  featured: [98, 120, 222, 278, 739, 769],
                  detail: "Beach Week! Water types are splashing about, and Krabby is hiding in the sand."),
        EventRule(key: "psychicfair", name: "Psychic Fair", when: .dates(122, 128), icon: "eye.fill", types: ["psychic"],
                  featured: [63, 96, 177, 280, 574, 577, 856],
                  detail: "The Psychic Fair knew you'd come! Psychic types are appearing more often."),
        EventRule(key: "valentine", name: "Lovely Week", when: .dates(207, 214), icon: "heart.fill", types: ["fairy"],
                  featured: [370, 238, 682, 669, 173], bias: 0.3,
                  detail: "Love is in the air! Fairy types and Luvdisc are appearing more often."),
        EventRule(key: "carnival", name: "Carnival", when: .easter(-50 ... -46), icon: "music.mic", types: ["flying"],
                  featured: [741, 270, 272, 731, 182, 556], shiny: 4,
                  detail: "It's Carnival! Oricorio and Ludicolo are dancing in the streets!"),
        EventRule(key: "poisonlab", name: "Toxic Lab", when: .dates(216, 222), icon: "flask.fill", types: ["poison"],
                  featured: [88, 109, 451, 747, 757, 848],
                  detail: "Something is bubbling in the Toxic Lab… Poison types are leaking out!"),
        EventRule(key: "anniversary", name: "Partners' Birthday", when: .dates(226, 228), icon: "birthday.cake.fill",
                  featured: [25, 133, 1, 4, 7], bias: 0.4, shiny: 6,
                  detail: "Happy birthday, partners! Pikachu, Eevee and old friends came to the party."),
        EventRule(key: "leapday", name: "Leap Day", when: .dates(229, 229), icon: "hare.fill",
                  featured: [60, 187, 325, 427, 656], bias: 0.5, shiny: 12,
                  detail: "It's Leap Day! Every Pokémon that hops is out, and shinies are very common."),
        EventRule(key: "safari", name: "Safari Week", when: .dates(301, 307), icon: "binoculars.fill", types: ["normal"],
                  featured: [123, 127, 111, 115, 128, 203],
                  detail: "Safari Week! Scyther, Pinsir and Tauros were seen in the tall grass."),
        EventRule(key: "piday", name: "Pi Day", when: .dates(314, 314), icon: "pi", types: ["psychic"],
                  featured: [137, 81, 82, 51, 201], shiny: 4,
                  detail: "3.14159… It's Pi Day! Porygon and Magnemite are counting the digits."),
        EventRule(key: "clover", name: "Lucky Clover", when: .dates(316, 317), icon: "leaf.fill", types: ["grass"],
                  featured: [113, 252, 406, 420, 753], shiny: 7,
                  detail: "You feel lucky! Grass types are out, and shinies are much more common."),
        EventRule(key: "nap", name: "Nap Day", when: .dates(318, 319), icon: "bed.double.fill",
                  featured: [143, 96, 287, 39, 517, 775],
                  detail: "Zzz… It's Nap Day. Snorlax and Slakoth are sleeping everywhere."),
        EventRule(key: "equinox", name: "Sun and Moon Days", when: .dates(320, 323), icon: "sun.horizon.fill", types: ["rock"],
                  featured: [338, 337], shiny: 3,
                  detail: "Day and night are the same length! Solrock and Lunatone met in the sky."),
        EventRule(key: "thunder", name: "Thunder Week", when: .dates(324, 330), icon: "bolt.fill", types: ["electric"],
                  featured: [179, 403, 417, 522, 595, 602, 921],
                  detail: "The air is crackling! Electric types are gathering for Thunder Week."),
        EventRule(key: "aprilfools", name: "April Fools", when: .dates(401, 401), icon: "theatermasks.fill",
                  featured: [132, 570, 185, 100, 590, 778], bias: 0.5, shiny: 4,
                  detail: "Nothing is what it seems today! Ditto, Zorua and Sudowoodo are up to something."),
        EventRule(key: "easter", name: "Egg Hunt", when: .easter(-2 ... 1), icon: "oval.portrait.fill", types: ["normal"],
                  featured: [427, 813, 102, 175, 440, 659], shiny: 4,
                  detail: "The Egg Hunt is on! Buneary, Togepi and Exeggcute are hiding everywhere."),
        EventRule(key: "forge", name: "Forge Week", when: .dates(408, 414), icon: "hammer.fill", types: ["steel"],
                  featured: [212, 208, 304, 374, 624, 679, 957],
                  detail: "The forge is hot! Scizor, Steelix and other Steel types are here."),
        EventRule(key: "earth", name: "Earth Days", when: .dates(420, 424), icon: "globe.americas.fill", types: ["ground", "grass"],
                  featured: [387, 546, 568, 328, 449],
                  detail: "Earth Days! Turtwig is planting trees, and Trubbish is helping to clean up."),
        EventRule(key: "penguin", name: "Penguin Day", when: .dates(425, 426), icon: "figure.walk", types: ["ice"],
                  featured: [393, 875, 225], shiny: 4,
                  detail: "Waddle, waddle! Piplup and Eiscue are marching by for Penguin Day."),
        EventRule(key: "golden", name: "Golden Days", when: .dates(429, 505), icon: "dollarsign.circle.fill", types: ["dark"],
                  featured: [52, 302, 703, 999],
                  detail: "Something glitters… Meowth and Gimmighoul are hoarding coins for Golden Days!"),
        EventRule(key: "mothers", name: "Mothers' Day", when: .nthWeekday(2, weekday: 1, month: 5, days: -1 ... 0), icon: "figure.and.child.holdinghands",
                  featured: [115, 113, 241, 440], bias: 0.4, shiny: 4,
                  detail: "Happy Mothers' Day! Kangaskhan, Chansey and Miltank are out with the little ones."),
        EventRule(key: "dojo", name: "Dojo Week", when: .dates(512, 518), icon: "figure.martial.arts", types: ["fighting"],
                  featured: [66, 106, 107, 237, 447, 619, 674],
                  detail: "Hiyah! Fighting types are training hard for Dojo Week."),
        EventRule(key: "bee", name: "Bee Day", when: .dates(520, 521), icon: "ant.fill", types: ["bug"],
                  featured: [415, 415, 13, 742], shiny: 4,
                  detail: "Bzzz! Combee and Cutiefly are busy for Bee Day."),
        EventRule(key: "turtle", name: "Turtle Day", when: .dates(523, 524), icon: "tortoise.fill",
                  featured: [7, 324, 387, 564, 776, 833], shiny: 4,
                  detail: "Slow and steady! Squirtle and Torkoal are out for Turtle Day."),
        EventRule(key: "geek", name: "Geek Pride Day", when: .dates(525, 526), icon: "desktopcomputer", types: ["electric"],
                  featured: [137, 81, 479, 599, 605], shiny: 4,
                  detail: "Wear it with pride! Porygon, Rotom and Elgyem love Geek Pride Day."),
        EventRule(key: "sky", name: "Sky Week", when: .dates(527, 602), icon: "bird.fill", types: ["flying"],
                  featured: [16, 207, 276, 333, 396, 627, 714],
                  detail: "Look up! Flying types fill the sky for Sky Week."),
        EventRule(key: "ocean", name: "Ocean Days", when: .dates(605, 609), icon: "water.waves", types: ["water"],
                  featured: [131, 226, 320, 456, 592],
                  detail: "Ocean Days! Lapras and Wailmer are swimming close to shore."),
        EventRule(key: "sweethearts", name: "Sweethearts' Days", when: .dates(610, 612), icon: "heart.circle.fill", types: ["fairy"],
                  featured: [29, 32, 311, 312, 313, 314, 370], shiny: 3,
                  detail: "Pairs are everywhere! Plusle found Minun, and Volbeat found Illumise."),
        EventRule(key: "bonfire", name: "Bonfire Festival", when: .dates(613, 630), icon: "flame.fill", types: ["fire"],
                  featured: [218, 228, 322, 636, 667, 757, 837, 935],
                  detail: "The Bonfire Festival is here! Fire types dance around the flames all night."),
        EventRule(key: "music", name: "Music Day", when: .dates(621, 622), icon: "music.note.list",
                  featured: [39, 293, 401, 441, 728, 848], bias: 0.4, shiny: 4,
                  detail: "La la la! Jigglypuff, Chatot and Kricketot started a band for Music Day."),
        EventRule(key: "stars", name: "Star Festival", when: .dates(705, 709), icon: "star.fill", types: ["psychic"],
                  featured: [35, 120, 605, 774], shiny: 3,
                  detail: "Make a wish! Staryu and Minior are twinkling for the Star Festival."),
        EventRule(key: "rock", name: "Rock Festival", when: .dates(711, 715), icon: "guitars.fill", types: ["rock"],
                  featured: [74, 185, 294, 524, 744, 848],
                  detail: "Let's rock! Rock types are on stage, and Toxel plugged in the guitar."),
        EventRule(key: "moonlanding", name: "Moon Landing Days", when: .dates(718, 722), icon: "moon.stars.fill", types: ["fairy"],
                  featured: [35, 173, 337, 517, 605], shiny: 3,
                  detail: "One small hop for Clefairy! Pokémon from the Moon are visiting."),
        EventRule(key: "friends", name: "Friendship Days", when: .dates(728, 801), icon: "person.2.fill",
                  featured: [133, 175, 427, 447, 172], bias: 0.4, shiny: 4,
                  detail: "Friends forever! Eevee, Riolu and Togepi want to meet you."),
        EventRule(key: "cat", name: "Cat Days", when: .dates(807, 809), icon: "cat.fill",
                  featured: [52, 300, 431, 509, 677, 725, 906], bias: 0.45, shiny: 4,
                  detail: "Meow! Meowth, Skitty and Sprigatito are napping on keyboards for Cat Days."),
        EventRule(key: "meteors", name: "Meteor Shower", when: .dates(811, 814), icon: "sparkles", types: ["rock", "psychic"],
                  featured: [774, 774, 374, 337, 338, 120], shiny: 4,
                  detail: "Shooting stars! Minior and Beldum are falling from the sky!"),
        EventRule(key: "elephant", name: "Elephant Day", when: .dates(815, 816), icon: "pawprint.fill", types: ["ground"],
                  featured: [231, 878], shiny: 4,
                  detail: "The ground is shaking! Phanpy and Cufant are parading for Elephant Day."),
        EventRule(key: "fossil", name: "Fossil Week", when: .dates(817, 823), icon: "fossil.shell.fill", types: ["rock"],
                  featured: [138, 140, 142, 345, 347, 408, 410, 564, 566, 696, 698], bias: 0.45, shiny: 3,
                  detail: "A dig site opened! Pokémon from ancient times are back for Fossil Week."),
        EventRule(key: "dog", name: "Dog Days", when: .dates(825, 828), icon: "dog.fill",
                  featured: [58, 209, 228, 261, 309, 506, 744, 835, 926], bias: 0.45, shiny: 4,
                  detail: "Woof! Growlithe, Yamper and Rockruff want to play fetch for Dog Days."),
        EventRule(key: "rainforest", name: "Rainforest Days", when: .dates(904, 908), icon: "tree.fill", types: ["grass", "bug"],
                  featured: [193, 357, 731, 761, 765, 766],
                  detail: "The rainforest is alive! Tropius and Pikipek are in the treetops."),
        EventRule(key: "programmer", name: "Programmers' Day", when: .dayOfYear(256), icon: "chevron.left.forwardslash.chevron.right",
                  featured: [137, 81, 201, 479, 599], bias: 0.5, shiny: 10,
                  detail: "Day 256: it's Programmers' Day! Porygon came to thank you, and shinies are common."),
        EventRule(key: "pirate", name: "Pirate Days", when: .dates(918, 920), icon: "sailboat.fill", types: ["water", "dark"],
                  featured: [441, 551, 688, 692, 781],
                  detail: "Arrr! Chatot is on your shoulder, and Dhelmise raised the anchor."),
        EventRule(key: "blossom", name: "Blossom Festival", when: .dates(922, 930), icon: "camera.macro", types: ["grass"],
                  featured: [43, 315, 420, 548, 669, 753],
                  detail: "Flowers are blooming! Grass types are dancing at the Blossom Festival."),
        EventRule(key: "coffee", name: "Coffee Break", when: .dates(1001, 1002), icon: "cup.and.saucer.fill",
                  featured: [854, 324, 1012], bias: 0.4, shiny: 4,
                  detail: "Take a Coffee Break! Something is moving inside your cup…"),
        EventRule(key: "sweets", name: "Sweets Week", when: .dates(1003, 1009), icon: "birthday.cake.fill", types: ["fairy"],
                  featured: [684, 868, 840, 926, 582, 420],
                  detail: "Sweets Week! Swirlix, Milcery and Vanillite smell delicious."),
        EventRule(key: "babies", name: "Baby Boom", when: .dates(1010, 1014), icon: "figure.child",
                  featured: [172, 173, 174, 175, 236, 238, 239, 240, 298, 360, 446, 447], bias: 0.45, shiny: 4,
                  detail: "So cute! Baby Pokémon like Pichu, Togepi and Riolu are out to play."),
        EventRule(key: "halloween", name: "Halloween", when: .dates(1015, 1101), icon: "moon.haze.fill", types: ["ghost", "dark"],
                  featured: [92, 355, 425, 607, 708, 710, 854],
                  detail: "Something spooky is in the air… Ghost and Dark types are appearing more often!"),
        EventRule(key: "memory", name: "Days of Memory", when: .dates(1102, 1104), icon: "flame.circle.fill", types: ["ghost"],
                  featured: [104, 105, 562, 971, 607], shiny: 3,
                  detail: "Candles are lit for old friends. Cubone, Yamask and Greavard are near."),
        EventRule(key: "dragon", name: "Dragon Week", when: .dates(1111, 1118), icon: "lizard.fill", types: ["dragon"],
                  featured: [147, 371, 443, 610, 633, 704, 782, 885, 996], bias: 0.4, shiny: 3,
                  detail: "A roar in the distance! Dragon types are gathering for Dragon Week."),
        EventRule(key: "harvest", name: "Harvest Festival", when: .dates(1119, 1130), icon: "basket.fill", types: ["grass", "normal"],
                  featured: [83, 415, 446, 761, 840, 928],
                  detail: "The harvest is in! Farfetch'd and Munchlax smell the feast."),
        EventRule(key: "blackfriday", name: "Black Friday", when: .nthWeekday(4, weekday: 5, month: 11, days: 1 ... 1), icon: "cart.fill", types: ["dark"],
                  featured: [52, 198, 352, 302], shiny: 8,
                  detail: "Black Friday! Dark types everywhere, and shiny odds are on sale."),
        EventRule(key: "winter", name: "Winter Festival", when: .dates(1201, 1231), icon: "snowflake", types: ["ice"],
                  featured: [225, 459, 613, 363, 582, 872, 215], shiny: 4,
                  detail: "It's the Winter Festival! Ice types are everywhere, and Delibird is out delivering presents."),
        EventRule(key: "geminids", name: "Winter Meteors", when: .dates(1212, 1215), icon: "sparkles", types: ["rock"],
                  featured: [774, 35, 374, 337], shiny: 4,
                  detail: "Shooting stars in the cold sky! Minior and Clefairy are falling with the snow."),
        EventRule(key: "gifts", name: "Gift Days", when: .dates(1223, 1226), icon: "gift.fill",
                  featured: [225, 225, 225, 133, 175, 234], bias: 0.45, shiny: 8,
                  detail: "Delibird has a present for you! Shinies are far more common on Gift Days."),
        // The sky and the calendar's oddities.
        EventRule(key: "fullmoon", name: "Full Moon", when: .fullMoon, icon: "moon.fill", types: ["fairy", "dark"],
                  featured: [35, 197, 216, 261, 744], shiny: 3,
                  detail: "The moon is full tonight! Clefairy dance, and something howls far away…"),
        EventRule(key: "friday13", name: "Friday the 13th", when: .friday13, icon: "exclamationmark.triangle.fill", types: ["ghost", "dark"],
                  featured: [198, 302, 359, 353, 778], bias: 0.45, shiny: 6,
                  detail: "Friday the 13th… Absol tried to warn you. Ghost types are everywhere!"),
    ]

    // MARK: Swarms (days 1 to 10 of every month)

    static let swarms: [EventRule] = [
        swarm(1, "Aura Swarm", [447, 447, 447, 448], "Riolu and Lucario"),
        swarm(2, "Psychic Swarm", [280, 280, 280, 281], "Ralts and Kirlia"),
        swarm(3, "Splash Swarm", [129, 129, 129, 130], "Magikarp and Gyarados"),
        swarm(4, "Shadow Swarm", [92, 92, 92, 93], "Gastly and Haunter"),
        swarm(5, "Flame Swarm", [58, 58, 58, 59], "Growlithe and Arcanine"),
        swarm(6, "Trickster Swarm", [570, 570, 570, 571], "Zorua and Zoroark"),
        swarm(7, "Sand Swarm", [443, 443, 443, 444], "Gible and Gabite"),
        swarm(8, "Mountain Swarm", [246, 246, 246, 247], "Larvitar and Pupitar"),
        swarm(9, "Iron Swarm", [374, 374, 374, 375], "Beldum and Metang"),
        swarm(10, "Lantern Swarm", [607, 607, 607, 608], "Litwick and Lampent"),
        swarm(11, "Sword Swarm", [679, 679, 679, 680], "Honedge and Doublade"),
        swarm(12, "Blade Swarm", [123, 123, 212, 212, 900], "Scyther, Scizor and Kleavor"),
    ]

    private static func swarm(_ month: Int, _ name: String, _ featured: [Int], _ who: String) -> EventRule {
        EventRule(key: "swarm\(month)", name: name, when: .dates(month * 100 + 1, month * 100 + 10),
                  icon: "circle.hexagongrid.fill", featured: featured, bias: 0.5, shiny: 3,
                  detail: "A \(name)! \(who) are gathering in great numbers until day 10.")
    }

    // MARK: Every week, every day

    static let weekly: [EventRule] = [
        EventRule(key: "monday", name: "Monday Blues", when: .weekdays([2]), icon: "drop.fill", types: ["water"],
                  featured: [54, 79, 194, 258], bias: 0.25,
                  detail: "Monday Blues… Psyduck has a headache too. Water types came to cheer you up."),
        EventRule(key: "bughunt", name: "Bug Hunt", when: .weekdays([3, 5]), icon: "ladybug.fill", types: ["bug"],
                  featured: [123, 123, 127, 214], bias: 0.4,
                  detail: "The Bug Hunt is on! Scyther, Pinsir and Heracross got into your code."),
        EventRule(key: "wednesday", name: "Hump Day", when: .weekdays([4]), icon: "mountain.2.fill", types: ["ground", "rock"],
                  featured: [322, 749, 529, 843], bias: 0.25,
                  detail: "It's Hump Day! Numel says the week is all downhill from here."),
        EventRule(key: "friday", name: "Deploy Friday", when: .weekdays([6]), icon: "shippingbox.fill", types: ["electric", "fire"],
                  featured: [100, 109, 74, 204], bias: 0.25,
                  detail: "Deploying on a Friday? Voltorb and Koffing look ready to explode…"),
        EventRule(key: "nightowl", name: "Night Owl", when: .hours(0..<5), icon: "moon.zzz.fill",
                  featured: [163, 41, 92, 517], bias: 0.2,
                  detail: "Still up? Hoothoot and the other night owls are keeping you company."),
        EventRule(key: "earlybird", name: "Early Bird", when: .hours(5..<8), icon: "sunrise.fill",
                  featured: [16, 276, 396, 661, 821], bias: 0.2,
                  detail: "Up early! Pidgey, Taillow and Starly are singing in the morning."),
    ]

    /// A different Pokémon breaks out every day.
    static let outbreakSpecies: [(id: Int, name: String)] = [
        (131, "Lapras"), (359, "Absol"), (37, "Vulpix"), (447, "Riolu"), (133, "Eevee"), (143, "Snorlax"),
        (227, "Skarmory"), (302, "Sableye"), (328, "Trapinch"), (349, "Feebas"), (361, "Snorunt"), (403, "Shinx"),
        (434, "Stunky"), (453, "Croagunk"), (479, "Rotom"), (532, "Timburr"), (551, "Sandile"), (559, "Scraggy"),
        (570, "Zorua"), (607, "Litwick"), (621, "Druddigon"), (628, "Braviary"), (636, "Larvesta"), (679, "Honedge"),
        (701, "Hawlucha"), (714, "Noibat"), (744, "Rockruff"), (759, "Stufful"), (767, "Wimpod"), (778, "Mimikyu"),
        (821, "Rookidee"), (831, "Wooloo"), (835, "Yamper"), (848, "Toxel"), (859, "Impidimp"), (870, "Falinks"),
        (58, "Growlithe"), (63, "Abra"), (66, "Machop"), (77, "Ponyta"), (92, "Gastly"), (95, "Onix"),
        (104, "Cubone"), (123, "Scyther"), (127, "Pinsir"), (137, "Porygon"), (147, "Dratini"), (179, "Mareep"),
        (207, "Gligar"), (214, "Heracross"), (215, "Sneasel"), (220, "Swinub"), (228, "Houndour"), (246, "Larvitar"),
        (280, "Ralts"), (304, "Aron"), (333, "Swablu"), (363, "Spheal"), (371, "Bagon"), (374, "Beldum"),
        (443, "Gible"), (935, "Charcadet"), (957, "Tinkatink"), (971, "Greavard"),
    ]

    /// `level`: only species that can be met there break out (the outbreak on the
    /// Partner screen is always one you can catch).
    static func outbreak(on date: Date, calendar: Calendar = .current, level: Int = 100) -> GameEvent {
        let day = EventDates.dayNumber(of: date, calendar: calendar)
        let fitting = outbreakSpecies.filter { WildLevels.fits($0.id, level: level) }
        let list = fitting.isEmpty ? outbreakSpecies : fitting
        let mon = list[cycle(day, list.count)]
        return GameEvent(id: "outbreak-\(day)", name: "Outbreak",
                         detail: "\(mon.name) outbreak! Lots of \(mon.name) are appearing, but only today.",
                         icon: "exclamationmark.bubble.fill", boostedTypes: [], featuredSpecies: [mon.id],
                         biasChance: 0.12, shinyBoost: 3)
    }

    // MARK: Lunar New Year

    /// The zodiac's animals, Rat to Pig.
    static let zodiac: [(animal: String, species: [Int])] = [
        ("Rat", [19, 25, 417]), ("Ox", [128, 241, 626]), ("Tiger", [725, 727, 403]),
        ("Rabbit", [427, 659, 813]), ("Dragon", [147, 116, 780]), ("Snake", [23, 336, 843]),
        ("Horse", [77, 749, 522]), ("Goat", [179, 672, 831]), ("Monkey", [56, 190, 390]),
        ("Rooster", [255, 83, 701]), ("Dog", [58, 506, 835]), ("Pig", [220, 498, 915]),
    ]

    static func lunarNewYear(on date: Date, calendar: Calendar = .current) -> GameEvent? {
        guard let animal = EventDates.lunarNewYearAnimal(on: date, calendar: calendar) else { return nil }
        let sign = zodiac[animal]
        return GameEvent(id: "lunar-\(calendar.component(.year, from: date))", name: "Lunar New Year",
                         detail: "Lunar New Year! It's the Year of the \(sign.animal), and lanterns fill the sky.",
                         icon: "lamp.ceiling.fill", boostedTypes: ["fire"], featuredSpecies: sign.species,
                         biasChance: 0.35, shinyBoost: 4)
    }

    // MARK: Community Day

    /// Community Day species rotate by week: starters, Pikachu, Eevee and the
    /// pseudo-legendaries' first stages.
    static let communityDaySpecies = [
        147, 1, 4, 7, 25, 133, 246, 152, 155, 158, 371, 252, 255, 258, 374, 387, 390, 393, 443,
        495, 498, 501, 610, 633, 650, 653, 656, 704, 722, 725, 728, 782, 810, 813, 816, 885,
        906, 909, 912, 996,
    ]

    static let communityDayNames: [Int: String] = [
        147: "Dratini", 1: "Bulbasaur", 4: "Charmander", 7: "Squirtle", 25: "Pikachu", 133: "Eevee",
        246: "Larvitar", 152: "Chikorita", 155: "Cyndaquil", 158: "Totodile", 371: "Bagon", 252: "Treecko",
        255: "Torchic", 258: "Mudkip", 374: "Beldum", 387: "Turtwig", 390: "Chimchar", 393: "Piplup",
        443: "Gible", 495: "Snivy", 498: "Tepig", 501: "Oshawott", 610: "Axew", 633: "Deino",
        650: "Chespin", 653: "Fennekin", 656: "Froakie", 704: "Goomy", 722: "Rowlet", 725: "Litten",
        728: "Popplio", 782: "Jangmo-o", 810: "Grookey", 813: "Scorbunny", 816: "Sobble", 885: "Dreepy",
        906: "Sprigatito", 909: "Fuecoco", 912: "Quaxly", 996: "Frigibax",
    ]

    /// Saturdays and Sundays: one featured species, with much better shiny odds.
    static func communityDay(on date: Date, calendar: Calendar = .current) -> GameEvent? {
        guard let weekend = weekendIndex(of: date, calendar: calendar) else { return nil }
        let species = communityDaySpecies(on: date, calendar: calendar)
        let name = communityDayNames[species] ?? "A special Pokémon"
        return GameEvent(
            id: "community-\(weekend)", name: "Community Day",
            detail: "It's Community Day! \(name) is appearing everywhere today — and shinies are far more common.",
            icon: "person.3.sequence.fill", boostedTypes: [],
            featuredSpecies: [species], biasChance: 0.3, shinyBoost: 8)
    }

    /// The weekend's featured species (the same on Saturday and Sunday).
    static func communityDaySpecies(on date: Date, calendar: Calendar = .current) -> Int {
        communityDaySpecies[cycle(weekendIndex(of: date, calendar: calendar) ?? 0, communityDaySpecies.count)]
    }

    /// A number for the weekend `date` falls in, keyed by its Saturday (weeks roll
    /// over on Sunday in many calendars, so the week number can't be used). Nil on weekdays.
    static func weekendIndex(of date: Date, calendar: Calendar = .current) -> Int? {
        let weekday = calendar.component(.weekday, from: date) // 1 = Sunday, 7 = Saturday
        guard weekday == 1 || weekday == 7 else { return nil }
        let saturday = weekday == 1 ? calendar.date(byAdding: .day, value: -1, to: date) ?? date : date
        let days = Int((calendar.startOfDay(for: saturday).timeIntervalSinceReferenceDate / 86_400).rounded())
        return days / 7
    }

    // MARK: What's on

    /// Everything on at `date`, rarest first: festivals, the swarm, the weekend or
    /// work day, the hour, then the day's outbreak (among the species that can be
    /// met at `outbreakLevel`).
    static func active(on date: Date, calendar: Calendar = .current, outbreakLevel: Int = 100) -> [GameEvent] {
        let year = calendar.component(.year, from: date)
        func on(_ rules: [EventRule]) -> [GameEvent] {
            rules.filter { $0.when.contains(date, calendar: calendar) }.map { $0.event(year: year) }
        }
        return on(festivals) + [lunarNewYear(on: date, calendar: calendar)].compactMap { $0 } + on(swarms)
            + [communityDay(on: date, calendar: calendar)].compactMap { $0 } + on(weekly)
            + [outbreak(on: date, calendar: calendar, level: outbreakLevel)]
    }

    private static func cycle(_ n: Int, _ count: Int) -> Int { ((n % count) + count) % count }
}
