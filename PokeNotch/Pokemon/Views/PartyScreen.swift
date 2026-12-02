//
//  PartyScreen.swift
//  PokeNotch
//
//  The Party tab, drawn like the HeartGold/SoulSilver party screen: six green
//  cards in two staggered columns — Poké Ball, the Pokémon's small menu icon,
//  name, HP bar, level and HP — with the text box and commands underneath.
//  Picking a Pokémon opens its ball and it answers with an emotion bubble.
//

import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Small menu icons

/// The games' small party/box icons (PokéAPI's Gen 7 set: #1–807 and some forms),
/// downloaded once into `Sprites/icons`. Newer Pokémon fall back to their sprite.
nonisolated enum PokemonIconArt {
    static let remoteBase = "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/versions/generation-vii/icons/"
    /// Icons are 40×30 pixels.
    static let pixelSize = CGSize(width: 40, height: 30)

    static var directory: URL { AppPaths.sprites.appendingPathComponent("icons", isDirectory: true) }

    /// Only ids the set can have (base species and the 10001+ forms).
    static func hasIcon(_ pokemonID: Int) -> Bool {
        (1...807).contains(pokemonID) || (10001...10300).contains(pokemonID)
    }

    static func path(_ pokemonID: Int) -> String {
        directory.appendingPathComponent("\(pokemonID).png").path
    }

    private static func missingMarker(_ pokemonID: Int) -> String {
        directory.appendingPathComponent("\(pokemonID).missing").path
    }

    static func cachedPath(_ pokemonID: Int) -> String? {
        let p = path(pokemonID)
        return FileManager.default.fileExists(atPath: p) ? p : nil
    }

    /// The icon's local path, downloading it the first time (nil = no icon exists).
    static func ensure(_ pokemonID: Int) async -> String? {
        guard hasIcon(pokemonID) else { return nil }
        if let cached = cachedPath(pokemonID) { return cached }
        if FileManager.default.fileExists(atPath: missingMarker(pokemonID)) { return nil }
        guard let url = URL(string: remoteBase + "\(pokemonID).png"),
              let (data, response) = try? await URLSession.shared.data(from: url) else { return nil }
        AppPaths.ensureDirectory(directory)
        guard (response as? HTTPURLResponse)?.statusCode == 200, NSImage(data: data) != nil else {
            // Remember real misses (404) so we don't ask again every launch.
            if (response as? HTTPURLResponse)?.statusCode == 404 {
                FileManager.default.createFile(atPath: missingMarker(pokemonID), contents: Data())
            }
            return nil
        }
        try? data.write(to: URL(fileURLWithPath: path(pokemonID)), options: .atomic)
        return cachedPath(pokemonID)
    }
}

/// A Pokémon's small menu icon, pixel-crisp; its sprite stands in until (or if
/// there's no) icon.
struct PokemonIcon: View {
    let pokemonID: Int
    let spritePath: String?
    /// Points per icon pixel (1 = 40×30 pt).
    var scale: CGFloat = 1

    /// The icon this view downloaded, with the Pokémon it's for. Grids reuse a slot
    /// for another Pokémon (the PC Box's 30 slots when you change boxes), and a
    /// path kept on its own went on showing the previous Pokémon's icon.
    @State private var downloaded: Downloaded?

    struct Downloaded: Equatable {
        let pokemonID: Int
        let path: String
    }

    /// The icon to draw for `pokemonID`: the download only if it's this Pokémon's.
    nonisolated static func iconPath(for pokemonID: Int, downloaded: Downloaded?,
                                     cached: (Int) -> String? = PokemonIconArt.cachedPath) -> String? {
        if let downloaded, downloaded.pokemonID == pokemonID { return downloaded.path }
        return cached(pokemonID)
    }

    var body: some View {
        let w = PokemonIconArt.pixelSize.width * scale, h = PokemonIconArt.pixelSize.height * scale
        Group {
            if let path = Self.iconPath(for: pokemonID, downloaded: downloaded) {
                SpriteImage(path: path, size: w)
                    .frame(width: w, height: h)
            } else {
                SpriteImage(path: spritePath, size: h * 0.95, trimmed: true, grounded: true)
                    .frame(width: w, height: h, alignment: .bottom)
            }
        }
        .frame(width: w, height: h)
        .task(id: pokemonID) {
            guard Self.iconPath(for: pokemonID, downloaded: downloaded) == nil else { return }
            let id = pokemonID
            if let path = await PokemonIconArt.ensure(id) { downloaded = Downloaded(pokemonID: id, path: path) }
        }
    }
}

// MARK: - Colors

/// The HGSS party screen palette (cards a touch deeper so they sit in the dark notch).
enum PartyColors {
    static let backdrop = Color(hex: 0x24686A)
    static let backdropStripe = Color(hex: 0x2B7577)
    static let cardOutline = Color(hex: 0x10401E)
    static let cardTop = Color(hex: 0x48A850)
    static let cardBottom = Color(hex: 0x38923F)
    static let cardHighlight = Color(hex: 0x7CD07E)
    static let selectedTop = Color(hex: 0x60C466)
    static let selectedBottom = Color(hex: 0x4CB054)
    static let cursor = Color(hex: 0xE8302A)
    static let barFrame = Color(hex: 0x203424)
    static let hpLabel = Color(hex: 0xF8A830)
    static let hpGreen = Color(hex: 0x58E070)
    static let hpGreenLight = Color(hex: 0x98F8A0)
    static let emptyCard = Color(hex: 0x1B4A4B)
    static let boxFill = Color(hex: 0xF8F8F4)
    static let boxBorder = Color(hex: 0xD89838)
    static let boxText = Color(hex: 0x484850)
    static let boxShadow = Color(hex: 0xD0D0C8)
}

// MARK: - Screen

struct PartyScreen: View {
    @EnvironmentObject var game: GameStore
    @Binding var editing: Bool
    @State private var selected: UUID?
    /// The member being dragged while reordering (Manage mode).
    @State private var dragging: UUID?
    /// The bubble the picked member answers with.
    @State private var greeting: PartnerReaction?
    @State private var greetingFor: UUID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Opens the picked member's move picker (the Party is also your League team).
    let onMoves: (OwnedPokemon) -> Void
    /// Opens the picked member's Summary.
    let onSummary: (OwnedPokemon) -> Void

    init(editing: Binding<Bool>, initialSelection: UUID? = nil,
         onMoves: @escaping (OwnedPokemon) -> Void = { _ in },
         onSummary: @escaping (OwnedPokemon) -> Void = { _ in }) {
        _editing = editing
        _selected = State(initialValue: initialSelection)
        self.onMoves = onMoves
        self.onSummary = onSummary
    }

    static let cardHeight: CGFloat = 42
    static let rowSpacing: CGFloat = 3
    /// The right column sits a little lower, like the games' staggered cards.
    static let stagger: CGFloat = 8

    var body: some View {
        let team = game.teamMembers()
        let slots = game.unlockedTeamSlots()
        let cells = Self.cells(team: team, slots: slots)
        let picked = team.first { $0.uuid == selected }

        VStack(spacing: 5) {
            TimelineView(.periodic(from: .now, by: 0.15)) { timeline in
                // Icons step like the games' two-frame icons: the picked one quickly.
                let tick = Int(timeline.date.timeIntervalSinceReferenceDate / 0.15)
                grid(cells, tick: reduceMotion ? 0 : tick)
            }
            .padding(.horizontal, 8)
            .padding(.top, 5)
            .padding(.bottom, 4 + Self.stagger)
            .background(PartyBackdrop())
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(PokeUI.frame.opacity(0.85), lineWidth: 1.5))

            commandBar(picked: picked)
        }
        .onChange(of: editing) { _, now in if now { selected = nil } }
        .onChange(of: team.map(\.uuid)) { _, ids in
            if let selected, !ids.contains(selected) { self.selected = nil }
        }
    }

    // MARK: Grid

    private func grid(_ cells: [TeamSlotItem], tick: Int) -> some View {
        HStack(alignment: .top, spacing: 6) {
            column(cells.enumerated().filter { $0.offset % 2 == 0 }.map(\.element), tick: tick)
            column(cells.enumerated().filter { $0.offset % 2 == 1 }.map(\.element), tick: tick)
                .offset(y: Self.stagger)
        }
    }

    private func column(_ cells: [TeamSlotItem], tick: Int) -> some View {
        VStack(spacing: Self.rowSpacing) {
            ForEach(cells) { cell in
                cellView(cell, tick: tick)
                    .frame(height: Self.cardHeight)
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func cellView(_ cell: TeamSlotItem, tick: Int) -> some View {
        switch cell.kind {
        case .member(let mon):
            let isPicked = selected == mon.uuid
            let card = PartyCard(
                info: PartyCardInfo(mon: mon, maxHP: game.partyMaxHP(mon), isLegendary: game.isLegendary(mon)),
                selected: isPicked,
                editing: editing,
                canRemove: !mon.isActive && mon.expeditionID == nil,
                bob: (isPicked ? tick : tick / 4) % 2 == 1,
                greeting: greetingFor == mon.uuid ? greeting : nil,
                onRemove: { game.setInTeam(mon, false) }
            )
            .task(id: "\(mon.pokemonID)-\(mon.level)-\(mon.prestige)") {
                await game.loadPartyMaxHP(mon)
            }
            if editing {
                // Drag a member onto another to reorder; the cards reflow live.
                card
                    .opacity(dragging == mon.uuid ? 0.35 : 1)
                    .onDrag {
                        dragging = mon.uuid
                        return NSItemProvider(object: mon.uuid.uuidString as NSString)
                    }
                    .onDrop(of: [.text], delegate: TeamReorderDropDelegate(
                        target: mon.uuid, dragging: $dragging, game: game))
            } else {
                card
                    .contentShape(Rectangle())
                    .onTapGesture { pick(mon) }
                    .accessibilityAddTraits(.isButton)
            }
        case .open:
            Button { editing = true } label: { PartyEmptyCard(requiredLevel: nil) }
                .buttonStyle(.plain)
                .help("Add a Pokémon from the PC")
        case .locked(let level):
            PartyEmptyCard(requiredLevel: level)
                .help("This slot opens when one of your Pokémon reaches Lv. \(level)")
        }
    }

    private func pick(_ mon: OwnedPokemon) {
        if selected == mon.uuid {
            selected = nil
            return
        }
        selected = mon.uuid
        greetingFor = mon.uuid
        greeting = PartnerReaction(kind: game.greetingEmote(for: mon), at: Date(),
                                   serial: (greeting?.serial ?? 0) &+ 1)
        game.playCry(pokemonID: mon.pokemonID, volume: 0.2)
    }

    // MARK: Text box + commands

    private func commandBar(picked: OwnedPokemon?) -> some View {
        HStack(spacing: 6) {
            PartyMessageBox(text: message(picked))
            if editing {
                Button("Done") { editing = false }
                    .buttonStyle(.game(PokeGameColors.run, compact: true))
            } else if let mon = picked {
                Button("Summary") { onSummary(mon) }
                    .buttonStyle(.game(PokeGameColors.pokemon, compact: true))
                    .help("See \(mon.displayName)'s info, stats and moves")
                if !mon.isActive {
                    Button("Partner") { game.setActive(mon) }
                        .buttonStyle(.game(PokeGameColors.pokemon, compact: true))
                        .help("Make \(mon.displayName) the Pokémon that lives in your notch")
                }
                if mon.level < LevelService().maxLevel {
                    let cost = game.feedCost(mon)
                    Button {
                        game.feedCandy(mon)
                        greetingFor = mon.uuid
                        greeting = PartnerReaction(kind: .heart, at: Date(), serial: (greeting?.serial ?? 0) &+ 1)
                    } label: {
                        HStack(spacing: 3) { CandyIcon(size: 9); Text("+1 Lv · \(cost)") }
                    }
                    .buttonStyle(.game(PokeGameColors.bag, compact: true))
                    .disabled(!game.canFeed(mon))
                    .help(game.canFeed(mon) ? "Spend \(cost) of your \(game.candy) candy for +1 level"
                                            : "Needs \(cost) candy (you have \(game.candy)) — earn it from daily tasks, battles and Box transfers")
                }
                Button("Moves") { onMoves(mon) }
                    .buttonStyle(.game(PokeGameColors.fight, compact: true))
                    .help(game.chosenMoves(for: mon).isEmpty
                          ? "Pick the four moves \(mon.displayName) battles with (now picked automatically)"
                          : "Change the moves you picked for \(mon.displayName)")
                Button("Cancel") { selected = nil }
                    .buttonStyle(.gameSecondary(PokeGameColors.run, compact: true))
            } else {
                Button("Manage") { editing = true }
                    .buttonStyle(.game(PokeGameColors.run, compact: true))
                    .help("Add, remove and reorder your party")
            }
        }
        .frame(height: 30)
    }

    private func message(_ picked: OwnedPokemon?) -> String {
        if editing { return "Drag to reorder (the first one goes out first). × sends it to the PC." }
        guard let mon = picked else {
            return game.leagueCareer == nil ? "Choose a Pokémon." : "Your party defends your gym. Choose a Pokémon."
        }
        if mon.isActive { return "\(mon.displayName) is your partner!" }
        return "Do what with \(mon.displayName)?"
    }

    // MARK: Layout

    private static func cells(team: [OwnedPokemon], slots: Int) -> [TeamSlotItem] {
        var items = team.map { TeamSlotItem(id: "m-\($0.uuid.uuidString)", kind: .member($0)) }
        let open = max(0, slots - team.count)
        items += (0..<open).map { TeamSlotItem(id: "open-\($0)", kind: .open) }
        for position in max(slots, team.count)..<TeamBonusCalculator.maxTeamSize {
            items.append(TeamSlotItem(id: "locked-\(position)",
                                      kind: .locked(requiredLevel: GameStore.levelForSlot(position))))
        }
        return items
    }
}

// MARK: - Card

/// What a party card shows — from your Pokémon (Party tab) or a battler (the
/// battle's "Pokémon" menu), so both screens use the very same card.
struct PartyCardInfo {
    let name: String
    let level: Int
    let types: [String]
    /// For the small menu icon (0 = none: the sprite stands in).
    let pokemonID: Int
    let spritePath: String?
    var isPartner = false
    var isShiny = false
    var isLegendary = false
    var prestige = 0
    /// 0…1.
    var hp: Double = 1
    /// "258/ 258".
    var hpText: String

    init(name: String, level: Int, types: [String], pokemonID: Int, spritePath: String?, hp: Double, hpText: String) {
        self.name = name
        self.level = level
        self.types = types
        self.pokemonID = pokemonID
        self.spritePath = spritePath
        self.hp = hp
        self.hpText = hpText
    }

    init(mon: OwnedPokemon, maxHP: Int?, isLegendary: Bool) {
        self.init(name: mon.displayName, level: mon.level, types: mon.types, pokemonID: mon.pokemonID,
                  spritePath: mon.spriteLocalPath, hp: 1, hpText: maxHP.map { "\($0)/ \($0)" } ?? "—/ —")
        isPartner = mon.isActive
        isShiny = mon.isShiny
        self.isLegendary = isLegendary
        prestige = mon.prestige
    }
}

struct PartyCard: View {
    let info: PartyCardInfo
    let selected: Bool
    var editing = false
    var canRemove = false
    /// Second frame of the icon's two-frame step.
    let bob: Bool
    var greeting: PartnerReaction? = nil
    /// A battle tag in the marks' corner ("FNT", "IN BATTLE", "NEXT").
    var tag: (text: String, color: Color)? = nil
    /// Fainted: greyed out.
    var dimmed = false
    var onRemove: () -> Void = {}

    /// Partner heart, legendary crown and types — where the games put gender.
    @ViewBuilder private var marks: some View {
        if let tag {
            Text(tag.text).font(.poke(8)).foregroundStyle(.white)
                .padding(.horizontal, 4).frame(height: 12)
                .background(RoundedRectangle(cornerRadius: 3).fill(tag.color))
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(PartyColors.cardOutline, lineWidth: 1))
                .fixedSize()
        } else if info.isPartner {
            Image(systemName: "heart.fill")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(PokeUI.gold)
                .shadow(color: PartyColors.cardOutline, radius: 0, x: 0.5, y: 0.5)
                .help("Your partner")
        }
        if tag == nil {
            if info.isLegendary {
                Image(systemName: "crown.fill")
                    .font(.system(size: 7))
                    .foregroundStyle(PokeUI.gold)
            }
            ForEach(info.types, id: \.self) { TypeIcon(type: $0, size: 10) }
        }
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .topLeading) {
                PartyCardShape(selected: selected)

                // Ball and the little Pokémon in front of it.
                PokeballView(size: 22, lidOpen: selected ? 0.55 : 0)
                    .position(x: 15, y: 15)
                PokemonIcon(pokemonID: info.pokemonID, spritePath: info.spritePath)
                    .offset(y: bob ? -1.5 : 0)
                    .overlay(alignment: .topTrailing) {
                        if let greeting {
                            MoodBubble(reaction: greeting, size: 16)
                                .id(greeting.serial)
                                .offset(x: 9, y: -8)
                        }
                    }
                    .position(x: 33, y: 15)

                // Name (and partner / legendary / type marks where the games put gender).
                HStack(spacing: 3) {
                    Text(info.name.uppercased())
                        .font(.poke(11.5))
                        .foregroundStyle(.white)
                        .shadow(color: PartyColors.cardOutline, radius: 0, x: 1, y: 1)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    if info.isShiny {
                        ShinyStar().fill(PokeUI.gold).frame(width: 8, height: 8).accessibilityLabel("Shiny")
                    }
                    Spacer(minLength: 2)
                    // While managing, the corner belongs to the × button.
                    if !(editing && canRemove) { marks }
                }
                .frame(width: max(0, w - 66 - 8), alignment: .leading)
                .position(x: 66 + (w - 66 - 8) / 2, y: 11)

                PartyHPBar(fraction: info.hp)
                    .frame(width: max(0, w - 66 - 10), height: 7)
                    .position(x: 66 + (w - 66 - 10) / 2, y: 24)

                // Level under the ball, HP under the bar.
                HStack(spacing: 2) {
                    Text("Lv.\(info.level)").font(.poke(10.5))
                    if info.prestige > 0 {
                        Image(systemName: "star.fill").font(.system(size: 6, weight: .bold)).foregroundStyle(PokeUI.gold)
                    }
                }
                .foregroundStyle(.white)
                .shadow(color: PartyColors.cardOutline, radius: 0, x: 1, y: 1)
                .position(x: 30, y: h - 8)

                Text(info.hpText)
                    .font(.poke(10.5).monospacedDigit())
                    .foregroundStyle(.white)
                    .shadow(color: PartyColors.cardOutline, radius: 0, x: 1, y: 1)
                    .frame(width: 90, alignment: .trailing)
                    .position(x: w - 10 - 45, y: h - 8)

                if editing, canRemove {
                    Button(action: onRemove) {
                        Text("×").font(.poke(11)).foregroundStyle(.white)
                            .frame(width: 15, height: 15)
                            .background(Circle().fill(PartyColors.cursor))
                            .overlay(Circle().strokeBorder(.white, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .position(x: w - 6, y: 4)
                    .help("Send \(info.name) back to the PC")
                }
            }
        }
        .saturation(dimmed ? 0 : 1)
        .opacity(dimmed ? 0.6 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(info.name), level \(info.level)\(info.isPartner ? ", your partner" : "")\(tag.map { ", \($0.text)" } ?? "")")
    }
}

/// The green card with the games' dark outline and light inner rim; the picked
/// one is brighter with a red cursor frame.
struct PartyCardShape: View {
    let selected: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        shape
            .fill(LinearGradient(colors: selected ? [PartyColors.selectedTop, PartyColors.selectedBottom]
                                                  : [PartyColors.cardTop, PartyColors.cardBottom],
                                 startPoint: .top, endPoint: .bottom))
            .overlay(shape.inset(by: 2).strokeBorder(PartyColors.cardHighlight.opacity(selected ? 0.7 : 0.45), lineWidth: 1))
            .overlay(shape.strokeBorder(PartyColors.cardOutline, lineWidth: 1.5))
            .overlay {
                if selected {
                    shape.inset(by: -2).strokeBorder(PartyColors.cursor, lineWidth: 2.5)
                }
            }
    }
}

/// "HP" tag + the green bar in its dark frame.
struct PartyHPBar: View {
    var fraction: Double

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            HStack(spacing: 0) {
                Text("HP")
                    .font(.system(size: h * 0.95, weight: .black, design: .rounded))
                    .foregroundStyle(PartyColors.hpLabel)
                    .padding(.horizontal, 2.5)
                    .frame(height: h)
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color(hex: 0x506858))
                    Rectangle()
                        .fill(LinearGradient(colors: [PartyColors.hpGreenLight, PartyColors.hpGreen],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: max(0, (geo.size.width - 20) * min(1, max(0, fraction))))
                }
                .padding(1.5)
            }
            .background(RoundedRectangle(cornerRadius: 2).fill(PartyColors.barFrame))
        }
    }
}

/// A slot with no Pokémon: open ("+" adds one) or still locked.
private struct PartyEmptyCard: View {
    var requiredLevel: Int?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        ZStack {
            shape.fill(PartyColors.emptyCard.opacity(0.85))
            shape.strokeBorder(PartyColors.cardOutline.opacity(0.9), lineWidth: 1.5)
            HStack(spacing: 6) {
                PokeballView(size: 16, locked: 1).opacity(0.45)
                if let requiredLevel {
                    Text("Opens at Lv. \(requiredLevel)").font(.poke(10)).foregroundStyle(PokeUI.dim)
                } else {
                    Text("+ Add a Pokémon").font(.poke(10.5)).foregroundStyle(PokeUI.text.opacity(0.75))
                }
            }
        }
        .contentShape(shape)
    }
}

/// The games' white message box with the amber frame.
struct PartyMessageBox: View {
    let text: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        Text(text)
            .font(.poke(11.5))
            .foregroundStyle(PartyColors.boxText)
            .shadow(color: PartyColors.boxShadow, radius: 0, x: 1, y: 1)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .background(shape.fill(PartyColors.boxFill))
            .overlay(shape.inset(by: 1.5).strokeBorder(PartyColors.boxBorder, lineWidth: 2))
            .overlay(shape.strokeBorder(PartyColors.cardOutline.opacity(0.6), lineWidth: 1))
    }
}

/// Teal backdrop with the party screen's diagonal stripes.
struct PartyBackdrop: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(PartyColors.backdrop))
            let step: CGFloat = 14
            var x: CGFloat = -size.height
            while x < size.width {
                var p = Path()
                p.move(to: CGPoint(x: x, y: size.height))
                p.addLine(to: CGPoint(x: x + size.height, y: 0))
                p.addLine(to: CGPoint(x: x + size.height + step / 2, y: 0))
                p.addLine(to: CGPoint(x: x + step / 2, y: size.height))
                p.closeSubpath()
                context.fill(p, with: .color(PartyColors.backdropStripe))
                x += step
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Store helpers

extension GameStore {
    /// Max HP at the Pokémon's level when its base stats are cached (nil = not yet).
    func partyMaxHP(_ mon: OwnedPokemon) -> Int? {
        extras.state.baseStats[mon.pokemonID].map {
            BattleStats.compute(base: $0, level: mon.level, prestige: mon.prestige).maxHP
        }
    }

    /// Fetches and caches base stats so the party card can show HP.
    func loadPartyMaxHP(_ mon: OwnedPokemon) async {
        guard extras.state.baseStats[mon.pokemonID] == nil else { return }
        _ = await baseStats(pokemonID: mon.pokemonID)
        objectWillChange.send()
    }
}
