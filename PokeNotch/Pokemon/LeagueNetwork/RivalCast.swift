//
//  RivalCast.swift
//  PokeNotch
//
//  The eight people who keep crossing your career: who they are, how you meet
//  them, their own team, and everything they say. Text can use {you}, {gym},
//  {region}, {type}, {record} (yours), {theirs} (their record), {lead} (your first
//  Pokémon) and {mvp} (your Pokémon that beat most of theirs last time).
//  Ids are saved: never rename one.
//

import Foundation

/// Something big in your career that a rival brings up once.
nonisolated enum RivalMoment: String, CaseIterable, Sendable {
    case champion, eliteFour, moved, unbeaten
}

/// How you get to meet someone.
nonisolated enum RivalUnlock: Sendable, Equatable {
    case start
    case wins(Int)
    case fame(Int)
    /// A loss, or this many wins.
    case lossOrWins(Int)
    /// A second region, or this many wins.
    case movedOrWins(Int)
    case rank(LeagueRank)

    var hint: String {
        switch self {
        case .start: "Comes to your gym early on."
        case .wins(let n): "Comes after \(n) League wins."
        case .fame(let n): "Comes when your fame reaches \(n)."
        case .lossOrWins(let n): "Comes after your first loss, or \(n) wins."
        case .movedOrWins(let n): "Comes when you move region, or after \(n) wins."
        case .rank(let rank): "Comes when you reach the \(rank.title)."
        }
    }

    func isOpen(_ career: CareerRecord, gymsFounded: Int) -> Bool {
        switch self {
        case .start: true
        case .wins(let n): career.wins >= n
        case .fame(let n): career.fame >= n
        case .lossOrWins(let n): career.losses > 0 || career.wins >= n
        case .movedOrWins(let n): gymsFounded > 1 || career.wins >= n
        case .rank(let rank): career.highestRank >= rank
        }
    }
}

nonisolated struct RivalCharacter: Sendable, Identifiable {
    let id: String
    let name: String
    /// "the strategist"
    let epithet: String
    let sprite: String
    /// How they look from Worthy rival on (they grow up too).
    var grownSprite: String?
    let archetype: ChallengerArchetype
    let type: String
    /// Always the same six; the first is their partner, kept for last in battle.
    let team: [Int]
    let about: String
    let unlock: RivalUnlock
    /// Their own record when you first hear of them.
    let start: (wins: Int, losses: Int)

    let first: [String]
    /// Before a rematch, by how close you are (early, worthy, lifelong).
    let afterYouWon: [String]
    let afterTheyWon: [String]
    let longTime: String
    let moments: [RivalMoment: String]
    /// When the battle ends, by how close you are.
    let losing: [String]
    let winning: [String]
    /// Their story: three visits to your gym, one per step of your bond.
    let visits: [[String]]
    /// Short visits, once they've told you their story so far.
    let dropIns: [String]
    /// What they leave you on the last visit.
    let keepsake: String
}

nonisolated enum RivalCast {
    static func character(_ id: String?) -> RivalCharacter? { id.flatMap { byID[$0] } }

    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    static let all: [RivalCharacter] = [ren, livia, marco, mira, kaito, yuna, fabio, zara]

    static let ren = RivalCharacter(
        id: "rival-ren", name: "Ren", epithet: "the strategist", sprite: "acetrainer-gen6", archetype: .counter, type: "dark",
        team: [461, 430, 248, 571, 359, 94],
        about: "Studies everyone before a fight. Your pages in the notebook keep growing.",
        unlock: .start, start: (12, 5),
        first: ["I'm Ren. I've watched {gym} from outside for a week.",
                "Page one of my notebook is your name. Let's see if you're worth the ink."],
        afterYouWon: ["I wrote down every move you made last time. I changed three of mine.",
                      "{lead} again? Good. I built half of this team to stop it.",
                      "I know you better than my own team by now. And you still surprise me."],
        afterTheyWon: ["You lost last time. I expected you back sooner.",
                       "I hope you fixed that gap. Show me you did.",
                       "Don't hold back because I won. That would be an insult. And it isn't like you."],
        longTime: "It's been a while. The notebook got lonely.",
        moments: [.eliteFour: "Elite Four already. My notes had you getting there later. I hate being wrong.",
                  .champion: "Champion. So now everyone studies you. Remember who started.",
                  .moved: "You moved to {region}. I had to start a new notebook. Good paper is expensive, you know.",
                  .unbeaten: "{record}. Nobody stays clean forever. I'd like it to be me."],
        losing: ["Three mistakes, all mine. I'll fix two by next time.",
                 "That wasn't in the notes. Nothing you do is ever in the notes.",
                 "I lost again and I'm smiling. Don't tell anyone."],
        winning: ["Just as I planned.",
                  "You waited too long at the end. I noticed. Others will too.",
                  "I won. It doesn't feel like beating an enemy anymore."],
        visits: [["I'm not here to battle. {lead} can rest.",
                  "I just wanted to see the gym with the lights on. From the street it looks smaller.",
                  "You train after everybody leaves, don't you? I wrote that down too."],
                 ["Can I ask you something? Why a gym?",
                  "I asked to run one once. They said a gym needs a heart, and I had brought them charts.",
                  "Your place has both. I keep coming back to find out how."],
                 ["Here. It's the notebook. All of it.",
                  "Every fight, every habit, every weak spot. With this, anyone could beat you.",
                  "So it should be yours. I don't need it. I know how you fight by heart."]],
        dropIns: ["Your front door squeaks. I could hear you coming. That tip is free.",
                  "I saw your last fight. Don't ask what I wrote."],
        keepsake: "Ren's notebook")

    static let livia = RivalCharacter(
        id: "rival-livia", name: "Lívia", epithet: "your biggest fan", sprite: "schoolkidf-gen4", grownSprite: "acetrainersnowf",
        archetype: .balanced, type: "water",
        team: [184, 350, 131, 260, 121, 186],
        about: "A kid who started training because of you. She's growing up fast.",
        unlock: .wins(3), start: (0, 1),
        first: ["Um! Hi! I'm Lívia! I've seen every one of your fights!",
                "I caught my Azumarill because of you. Will you… will you battle us?"],
        afterYouWon: ["I practiced every day since last time! Well, not Sunday. Sunday was for grandma.",
                      "I don't shake before our battles anymore. See? Okay, a little.",
                      "I used to want your autograph. Now I want your seat."],
        afterTheyWon: ["I told everyone at school I beat you and nobody believed me! Let's do it again!",
                       "Last time wasn't luck. I checked. I watched it eleven times.",
                       "You taught me how to win. So you can't be mad that I learned."],
        longTime: "You haven't seen me in ages! I grew two centimeters. Azumarill grew zero.",
        moments: [.eliteFour: "Elite Four! I screamed so loud the neighbors called my mom!",
                  .champion: "You did it. Champion. I think I cried before you did.",
                  .moved: "I begged mom to let me take the ferry to {region}. She's waiting outside. Say hi later?",
                  .unbeaten: "{record}! I made a poster! The zero is really big, so I drew a smile in it."],
        losing: ["Aww! But we took some of yours down, right? Right?!",
                 "So close! Did you see Azumarill? Did you SEE?",
                 "One day I'll win, and you'll be prouder than me. I know it."],
        winning: ["We… we won? WE WON! Can I call my mom from here?",
                  "I beat my hero. Please stay my hero, okay?",
                  "Good battle, {you}. That's how grown-ups say it, right?"],
        visits: [["I'm not here to fight! I brought cookies. Azumarill helped. Sorry about the bubbles.",
                  "Is this where you stand? Right here? Can I stand here?",
                  "Wow. Everything looks scarier from this side. How do you do it?"],
                 ["I lost in my first tournament. First round.",
                  "I wanted to hide. Then I thought: what does {you} do after a bad day? Opens the gym again.",
                  "So I signed up for the next one. That's all. I wanted you to know."],
                 ["Look! A trainer license! A real one! They let me pick the photo.",
                  "The form asked who my teacher was. I wrote your name. Is that okay?",
                  "This is the ribbon from my first win. You keep it. I'm going to get more."]],
        dropIns: ["I told my class you'd wave at us from the window. We're all outside. Please wave.",
                  "Azumarill says hi! It said \"zuma\", but it means hi."],
        keepsake: "Lívia's first ribbon")

    static let marco = RivalCharacter(
        id: "rival-marco", name: "Marco", epithet: "the loudest mouth in the League", sprite: "guitarist-gen6",
        archetype: .offensive, type: "fire",
        team: [392, 59, 229, 637, 467, 6],
        about: "Every fight is a show and every show needs a villain. He volunteers.",
        unlock: .fame(40), start: (18, 7),
        first: ["Cameras on? Good. {region}, I'm Marco, and today {you} goes down!",
                "Relax, it's a show. The fire, though? The fire is real."],
        afterYouWon: ["The crowd wants a sequel, and this time the villain wins. I'm the villain!",
                      "My fans say I should stop calling you out. My fans don't have my courage.",
                      "Off camera? You're the only fight that makes me nervous. Okay, cameras on!"],
        afterTheyWon: ["There you are! The one I beat on live TV! Great numbers, thanks!",
                       "Twice in a row? I already ordered the cake. It says \"Sorry, {you}\".",
                       "I beat you and the whole crowd stood up for YOU. I hated it. It was beautiful."],
        longTime: "Did you miss me? Don't answer. The answer is yes, and we're live.",
        moments: [.eliteFour: "ELITE FOUR! I've been telling people I made you. Please don't correct me.",
                  .champion: "Champ! I sold every seat with your name on the poster. Mine was bigger, but still.",
                  .moved: "You left for {region}? Without a goodbye show? I had fireworks!",
                  .unbeaten: "{record}! Unbeaten! Do you know what I could charge for tickets to ruin that?"],
        losing: ["Cut! CUT! Nobody show that!",
                 "Fine! Clap! You earned it. I said FINE!",
                 "That was the best show I've ever been in. And I lost it."],
        winning: ["AND THE CROWD GOES WILD! Any words for the cameras? No? Speechless!",
                  "Told you! I tell everyone everything, but I told you first!",
                  "I won. Huh. No speech today. Good fight, {you}."],
        visits: [["No cameras. Weird, right? I can hear myself think. I don't like it.",
                  "You know the trash talk isn't personal? Good. Some people don't get that.",
                  "Also, the lights in here are terrible. I'm sending a guy."],
                 ["I grew up in the back of a diner. The TV only showed League fights.",
                  "When a fight was boring, people changed the channel. I swore nobody would ever change mine.",
                  "That's the whole secret behind the mouth. Tell nobody."],
                 ["They offered me a show far away. Big money. I said no.",
                  "Because you're here. A story needs two people, and you're the good one.",
                  "Take my first microphone. It doesn't work. Neither did I, back then."]],
        dropIns: ["Quick question, for the fans: are you scared? Blink once for yes. HA! You blinked!",
                  "I'm just here to count the seats. I need the number for when I fill them."],
        keepsake: "Marco's broken microphone")

    static let mira = RivalCharacter(
        id: "rival-mira", name: "Mira", epithet: "the courier", sprite: "cyclistf-gen4", archetype: .speed, type: "electric",
        team: [135, 26, 405, 466, 169, 291],
        about: "Delivers to every gym in the world and is always eleven minutes late.",
        unlock: .wins(8), start: (15, 9),
        first: ["Delivery for {you}! Sign here. Now battle me, I've got eleven minutes.",
                "I'm Mira. I bring packages to every gym in {region}. Yours is the first I wanted to fight."],
        afterYouWon: ["I cut four minutes off my route so we'd have time for this. Go, go, go!",
                      "I keep losing to you at full speed. So I'll try… faster?",
                      "I cleared my whole afternoon for this. I never clear an afternoon."],
        afterTheyWon: ["Last time I won AND delivered on time. Best day ever. Again!",
                       "You're getting slow, {you}! I've got two more stops after I beat you!",
                       "I could find this address with my eyes closed. Ready?"],
        longTime: "Sorry, sorry, I know! Mountain road. Snow. A Snorlax. Long story, let's battle!",
        moments: [.eliteFour: "The Elite Four has stairs. SO many stairs. I'm charging you extra.",
                  .champion: "Package for the Champion! That's you! I practiced saying that the whole ride!",
                  .moved: "I changed my route to {region}. I told the boss the hills are nicer. They're not.",
                  .unbeaten: "{record}? I deliver to every gym and nobody else has a zero there. Yet. Always \"yet\"."],
        losing: ["Eight minutes flat! A loss, but a fast one!",
                 "Argh! I saw the move coming and Jolteon still blinked first!",
                 "If I have to lose to somebody, you never waste my time."],
        winning: ["Delivered! One defeat, no signature needed!",
                  "Fast beats strong! Sometimes! Today!",
                  "I won, and I don't even want to rush off. Weird."],
        visits: [["No package today. I had ten free minutes and went the wrong way on purpose.",
                  "Do you ever just stand here, in the quiet? I tried it once. Lasted forty seconds.",
                  "This is nice, though. Fifty-one. Fifty-two. New record!"],
                 ["My dad had this route before me. He knew the name of everyone at every door.",
                  "I only knew the house numbers. Then I started stopping here. Now I know all your Pokémon.",
                  "He would have liked you. He would have stayed for coffee. I should learn that."],
                 ["They offered me a desk job. No more riding.",
                  "I said no. Then I asked for one weekly stop that isn't on any list: this gym.",
                  "Here, my old bike bell. Ring it and I'll come. Well, I won't hear it. But I like the idea."]],
        dropIns: ["Can't stop! Just wanted to wave! This is me waving!",
                  "Your neighbors got six packages and you got zero. I'm just saying."],
        keepsake: "Mira's bike bell")

    static let kaito = RivalCharacter(
        id: "rival-kaito", name: "Kaito", epithet: "the one who almost won it all", sprite: "veteran-gen4",
        archetype: .defensive, type: "steel",
        team: [208, 227, 306, 437, 462, 376],
        about: "Twenty years ago he lost a title fight by one Pokémon. He still thinks about it.",
        unlock: .lossOrWins(12), start: (204, 88),
        first: ["Kaito. I ran a gym before your badge was even drawn.",
                "I fought for a title once and lost by a single Pokémon. Show me what the new ones are made of."],
        afterYouWon: ["You fight clean. I'd forgotten what that looks like. Again.",
                      "My knees hurt and we got up early for this, Steelix and I. Come.",
                      "I stopped counting our fights. Now I count the days between them."],
        afterTheyWon: ["Don't be sad. My first ten losses taught me more than my best win.",
                       "Last time you rushed. You don't beat a wall by running at it.",
                       "If I beat you today, promise you'll be angry about it. It keeps you sharp."],
        longTime: "I was starting to think you'd retired. Don't. It's boring, believe me.",
        moments: [.eliteFour: "The Elite Four. I know that hallway. Walk it slowly. I ran.",
                  .champion: "So that's how the title looks on someone. Good. It looks good.",
                  .moved: "{region}. Starting over from nothing. It takes a strong back to put a crown down.",
                  .unbeaten: "{record}. Careful. I was unbeaten too, until the fight that mattered."],
        losing: ["Hm. Good. That hurt in the right way.",
                 "Steelix bowed to you. It doesn't do that.",
                 "You just beat the best version of me. I'm glad it was you."],
        winning: ["Still got it. Don't tell my doctor.",
                  "You left one side open. A title fight will be the same. Fix it.",
                  "I won today. Tomorrow you come back better. That's the deal."],
        visits: [["Don't get up. I came to see the floor.",
                  "You can read a gym by its floor. Scratches by the door mean nervous challengers.",
                  "Yours has plenty. Good. Keep them nervous."],
                 ["You never asked about the title fight. Everyone asks.",
                  "One turn. I could have switched. I was proud, so I stayed in. I still hear that turn.",
                  "One day you'll know your move is wrong. Change it. That's all I came to say."],
                 ["I won't try for the title again. I decided this morning. It felt light.",
                  "I think you can finish what I couldn't. I'll be in the front row, complaining.",
                  "This was going to be my champion's pin. I had it made too early. Wear it."]],
        dropIns: ["I brought oil for the door. A steel man notices these things.",
                  "Sit up straight when you watch your own fights."],
        keepsake: "Kaito's champion pin")

    static let yuna = RivalCharacter(
        id: "rival-yuna", name: "Yuna", epithet: "the one who dreams your fights", sprite: "hexmaniac-gen6",
        archetype: .status, type: "psychic",
        team: [282, 429, 178, 579, 80, 609],
        about: "She has seen your fights before they happen. Dreams lie about half the time.",
        unlock: .wins(16), start: (21, 21),
        first: ["I dreamed of this room. You were taller.",
                "I'm Yuna. In the dream, I win. Dreams lie about half the time. Shall we?"],
        afterYouWon: ["Last night I dreamed you lost. I also dreamed of a giant sandwich.",
                      "I see forty ways this can go. You always choose number forty-one.",
                      "I stopped dreaming our fights. I think I'd rather be surprised."],
        afterTheyWon: ["I told you how it would end. You should have covered your ears.",
                       "{lead} looked at me before you did. It already knew.",
                       "You're calm today. That's new. That's dangerous."],
        longTime: "I knew you'd be here. I just didn't know when I would be.",
        moments: [.eliteFour: "Four chairs. I saw you in one. You kept fixing the cushion.",
                  .champion: "I saw this crown long ago and said nothing. Would you have believed me?",
                  .moved: "You changed regions, so my dreams have new trees. I like the ones in {region}.",
                  .unbeaten: "{record}. The zero is watching you. Be kind to it."],
        losing: ["Oh. So that's the ending. It's prettier than mine.",
                 "You changed it. You really changed it.",
                 "I knew I would lose and I slept well. Strange feeling."],
        winning: ["Just like I dreamed. Minus the talking fish.",
                  "I'm sorry. I knew, and I came anyway.",
                  "I won. In the dream, this is where you laugh. There it is."],
        visits: [["Shh. Your Pokémon are napping. They dream about food, mostly.",
                  "{lead} dreams about you. You throw a ball and it never comes down.",
                  "It's a good dream. I thought you should know."],
                 ["People ask me for lottery numbers. You never asked me for anything.",
                  "When I was small I told people what I saw. They laughed, so I stopped.",
                  "You listen without asking. It's quiet next to you. Thank you."],
                 ["I dreamed about your last day as a trainer. You're old. This room is full.",
                  "Everyone you ever fought came. I was late. I'm always late in that one.",
                  "Take this charm. It has no power at all. I made it because I wanted to."]],
        dropIns: ["You'll get a good idea today. Drink water first.",
                  "Don't mind me. I'm checking if the real room matches."],
        keepsake: "Yuna's plain charm")

    static let fabio = RivalCharacter(
        id: "rival-fabio", name: "Fabio", epithet: "the one who walked here", sprite: "backpacker-gen6", archetype: .balanced,
        type: "fighting",
        team: [68, 448, 530, 553, 534, 450],
        about: "No house, no town. He walks from gym to gym and remembers every one.",
        unlock: .movedOrWins(25), start: (57, 43),
        first: ["I walked three regions to get here. My boots say hello. I'm Fabio.",
                "On the road they told me: {you}, {record}. I said: that one I have to meet."],
        afterYouWon: ["I took the long way back to think about how you beat me.",
                      "I met people on the road who know your name. I told them I know your fists.",
                      "I have no town. But I always know which way this gym is."],
        afterTheyWon: ["Where I come from, the loser pays dinner. Today it's my turn to eat for free again!",
                       "A road that only goes up is a wall. You needed that loss. You're welcome.",
                       "Whatever we are by now, friend: no mercy today."],
        longTime: "A mountain fell on my road. I took a different mountain.",
        moments: [.eliteFour: "I was in a village with no phones and they'd heard: Elite Four! They fed me because I know you.",
                  .champion: "A Champion walks too. Just slower, with people watching. Don't forget to walk.",
                  .moved: "You moved on! I knew it. There's road in you. {region} suits you.",
                  .unbeaten: "{record}. A clean boot is a boot that hasn't walked. Let's get you muddy."],
        losing: ["Ha! Down I go. The ground and I are old friends.",
                 "Stronger than the last town, and the one before that.",
                 "I've lost in every region. Here is where I like it best."],
        winning: ["The road teaches. Sorry about your team!",
                  "Ate well, slept well, fought well. Good day.",
                  "I won, and I'll brag about it in eight languages. With love."],
        visits: [["Just passing. I brought salt from the coast. Don't eat it all at once.",
                  "Every gym has a smell. Yours is {type} and hard work. Nice mix.",
                  "I can stay for one cup. I say that everywhere. Here I mean two."],
                 ["I had a small gym, you know. Nobody came. So I left to see where everybody was.",
                  "It turned out they were all walking too. That was nineteen years ago.",
                  "You stay and people come to you. I'd like to learn that before my knees go."],
                 ["I bought a chair. My first furniture in nineteen years.",
                  "I'll open a small gym, half a day from here. You already know who I'll challenge first.",
                  "Take my walking stick. If I keep it, I'll leave. If you ever move, take it with you."]],
        dropIns: ["I left my boots outside. Trust me, that's a kindness.",
                  "There's a shortcut to the market behind your gym. Free of charge."],
        keepsake: "Fabio's walking stick")

    static let zara = RivalCharacter(
        id: "rival-zara", name: "Zara", epithet: "the one who never lost", sprite: "veteranf-gen6", archetype: .offensive,
        type: "dragon",
        team: [612, 373, 635, 887, 334, 330],
        about: "Everyone's favorite to be the next great Champion. Her parents keep the trophies.",
        unlock: .rank(.eliteFour), start: (31, 0),
        first: ["Zara. {theirs}. I keep the list short so I can remember their faces.",
                "I came because you're the only fight I can't already see the end of."],
        afterYouWon: ["I've slept badly since you beat me. I'd like my sleep back.",
                      "I trained against myself for a month. I lost to me. Then I thought of you.",
                      "I used to fight so I wouldn't lose. Against you I fight to see what happens."],
        afterTheyWon: ["You lost well. Most people lose loudly.",
                       "Again. You get up faster than anyone I've fought.",
                       "Every time I beat you, I check twice."],
        longTime: "I waited. I don't usually wait.",
        moments: [.champion: "You have the title. Everyone says it should be mine. Let's find out.",
                  .moved: "You gave up a seat to start again in {region}. I couldn't do that. I think about it a lot.",
                  .unbeaten: "{record}. I know how heavy that zero gets."],
        losing: ["So that's what it feels like. I want to feel it again.",
                 "I looked for an excuse on the way down. There wasn't one.",
                 "Thank you. I mean it. Nobody else makes me better."],
        winning: ["As expected. Except the part where my hands shook.",
                  "Closer than it looked. We both know.",
                  "I won. Stay a minute. I never get to talk to the other side."],
        visits: [["I don't visit people. I'm not sure how it's done. Do I sit?",
                  "Everyone I beat stops calling. You opened the door before I knocked.",
                  "I'll go now. Was that right? Was that a visit?"],
                 ["My parents keep every trophy in a glass case. I'm not allowed to touch them.",
                  "You never look at your badge. You look at the door, to see who's coming.",
                  "I'd like to learn to look at the door."],
                 ["I told my parents I'm done with the glass case. They asked who put that in my head.",
                  "I said: the one person who fights me and still saves me a seat.",
                  "This was trophy number one. Put it somewhere people can touch it."]],
        dropIns: ["I practiced knocking. Was that good?",
                  "I watched someone else's fight today. For fun. Is that allowed?"],
        keepsake: "Zara's first trophy")
}
