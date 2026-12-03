//
//  BagView.swift
//  PokeNotch
//
//  The Bag: Key Items and Mega Stones on the left, the one you picked on the right —
//  what it does, who can use it and what they become. Items you haven't found say
//  where to look. Using one plays a short scene.
//

import SwiftUI

struct BagView: View {
    @EnvironmentObject var game: GameStore

    /// What the list shows.
    enum Entry: Identifiable {
        case item(KeyItem)
        case ring(found: Bool)
        case stone(MegaForm)
        case missing(KeyItem)

        var id: String {
            switch self {
            case .item(let item): "item-\(item.id)"
            case .ring: "ring"
            case .stone(let form): "stone-\(form.formName)"
            case .missing(let item): "missing-\(item.id)"
            }
        }

        var name: String {
            switch self {
            case .item(let item), .missing(let item): item.name
            case .ring: "Mega Ring"
            case .stone(let form): form.stoneName
            }
        }
    }

    @State private var picked: String?
    @State private var scene: FormSceneInfo?

    init(initialItem: String? = nil) {
        _picked = State(initialValue: initialItem.map { "item-\($0)" })
    }

    var body: some View {
        let items = game.keyItems().map(Entry.item)
        let stones = game.ownedMegaStones().map(Entry.stone)
        let mega = (game.hasMegaRing ? [Entry.ring(found: true)] : []) + stones
        let missing = game.missingKeyItems().map(Entry.missing) + (game.hasMegaRing ? [] : [Entry.ring(found: false)])
        let all = items + mega + missing
        let current = all.first { $0.id == picked } ?? all.first

        ZStack {
            HStack(spacing: 6) {
                BagList(sections: [("Key Items", items), ("Mega Evolution", mega), ("Not found yet", missing)],
                        current: current?.id) { entry in
                    picked = entry.id
                    if case .item(let item) = entry { game.markBagSeen(item.id) }
                }
                .frame(width: 182)
                if let current {
                    detail(current).id(current.id)
                }
            }
            if let scene {
                FormScene(info: scene) { self.scene = nil }
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            if case .item(let item) = current { game.markBagSeen(item.id) }
        }
    }

    @ViewBuilder
    private func detail(_ entry: Entry) -> some View {
        switch entry {
        case .item(let item):
            if item.id == KeyItems.lightStone {
                BagNote(slug: item.spriteSlug, symbol: item.symbol, name: item.name, text: item.text,
                        label: "Day \(game.lightStoneDays()) of \(LightStoneRules.days)",
                        note: "A day counts when you type \(LightStoneRules.charactersPerDay.formatted()) characters or make a commit.")
            } else {
                KeyItemDetail(item: item) { info in
                    withAnimation(.easeOut(duration: 0.2)) { scene = info }
                }
            }
        case .missing(let item):
            BagNote(slug: item.spriteSlug, symbol: item.symbol, name: item.name, text: item.text,
                    label: "Where to find it", note: item.hint, found: false)
        case .ring(let found):
            BagNote(slug: "mega-ring", symbol: "circle.circle", name: "Mega Ring",
                    text: "A Pokémon that trusts you and has its Mega Stone can Mega Evolve.",
                    label: found ? "How it works" : "Where to find it",
                    note: found ? "Fill the Mega Gauge with work, then Mega Evolve your partner on its page."
                                : "Earn \(MegaRules.ringBadges) Gym badges.", found: found)
        case .stone(let form):
            BagNote(slug: form.stoneSlug, symbol: "suit.diamond.fill", name: form.stoneName,
                    text: "Its Pokémon can become \(form.displayName).",
                    label: "How it works", note: "It needs the Mega Ring and a strong friendship.")
        }
    }
}

// MARK: - List

private struct BagList: View {
    @EnvironmentObject var game: GameStore
    let sections: [(title: String, entries: [BagView.Entry])]
    let current: String?
    let onPick: (BagView.Entry) -> Void

    var body: some View {
        ScrollView(.vertical) {
            LazyVStack(alignment: .leading, spacing: 1) {
                ForEach(sections.filter { !$0.entries.isEmpty }, id: \.title) { section in
                    Text(section.title.uppercased()).font(.poke(9)).foregroundStyle(PokeUI.gold).pokeTextShadow()
                        .padding(.leading, 6).padding(.top, 5).padding(.bottom, 1)
                    ForEach(section.entries) { entry in
                        BagRow(entry: entry, selected: entry.id == current, isNew: isNew(entry)) { onPick(entry) }
                    }
                }
            }
            .padding(.horizontal, 5).padding(.bottom, 6)
        }
        .scrollIndicators(.never)
        .padding(.vertical, 3)
        .frame(maxHeight: .infinity)
        .pokeWindow()
    }

    private func isNew(_ entry: BagView.Entry) -> Bool {
        if case .item(let item) = entry { return game.bag.unseen.contains(item.id) }
        return false
    }
}

private struct BagRow: View {
    let entry: BagView.Entry
    let selected: Bool
    let isNew: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                PokeArrow(size: 7).opacity(selected ? 1 : (hovering ? 0.5 : 0))
                icon.frame(width: 18, height: 18)
                Text(entry.name).font(.poke(10.5)).foregroundStyle(found ? PokeUI.text : PokeUI.dim)
                    .pokeTextShadow().lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                if isNew {
                    Text("NEW").font(.poke(8)).foregroundStyle(PokeUI.red).pokeTextShadow()
                }
            }
            .padding(.horizontal, 5)
            .frame(height: 21)
            .background(RoundedRectangle(cornerRadius: 4).fill(selected ? PokeUI.cell : (hovering ? PokeUI.panelAlt : .clear)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var found: Bool {
        switch entry {
        case .item, .stone: true
        case .ring(let found): found
        case .missing: false
        }
    }

    @ViewBuilder
    private var icon: some View {
        switch entry {
        case .item(let item): KeyItemIcon(slug: item.spriteSlug, symbol: item.symbol, size: 18)
        case .missing(let item): KeyItemIcon(slug: item.spriteSlug, symbol: item.symbol, size: 18, found: false)
        case .ring(let found): KeyItemIcon(slug: "mega-ring", symbol: "circle.circle", size: 18, found: found)
        case .stone(let form): KeyItemIcon(slug: form.stoneSlug, symbol: "suit.diamond.fill", size: 18)
        }
    }
}

// MARK: - Details

/// Icon, name and what it does.
private struct BagHeader: View {
    let slug: String?
    let symbol: String
    let name: String
    let text: String
    var found = true

    var body: some View {
        HStack(spacing: 10) {
            KeyItemIcon(slug: slug, symbol: symbol, size: 36, found: found)
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 6).fill(PokeUI.panelAlt))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(PokeUI.keyline, lineWidth: 1))
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.poke(14)).foregroundStyle(PokeUI.text).pokeTextShadow()
                Text(text).font(.poke(10)).foregroundStyle(PokeUI.text.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 11).padding(.top, 10)
    }
}

/// An item with nothing to choose: what it does and one thing to know.
private struct BagNote: View {
    let slug: String?
    let symbol: String
    let name: String
    let text: String
    let label: String
    let note: String
    var found = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            BagHeader(slug: slug, symbol: symbol, name: name, text: text, found: found)
            VStack(alignment: .leading, spacing: 4) {
                SectionLabel(text: label, color: PokeUI.gold)
                Text(note).font(.poke(11)).foregroundStyle(PokeUI.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 11)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .pokeWindow()
    }
}

/// A Key Item: who uses it, what they become, and the Use button.
private struct KeyItemDetail: View {
    @EnvironmentObject var game: GameStore
    let item: KeyItem
    let onScene: (FormSceneInfo) -> Void

    @State private var pickedUser: UUID?
    @State private var pickedChoice: String?
    @State private var pickedPartner: UUID?
    @State private var working = false
    @State private var failed = false

    /// A form it can take, or its usual one.
    private struct Choice: Identifiable, Equatable {
        let form: ItemForm?
        var id: String { form?.id ?? "usual" }
    }

    var body: some View {
        let users = game.itemUsers(item)
        let mon = users.first { $0.uuid == pickedUser } ?? users.first
        let choices = mon.map { game.formChoices(item, for: $0).map(Choice.init) } ?? []
        let choice = choices.first { $0.id == pickedChoice } ?? choices.first
        let partners = choice?.form.map(game.fusionPartners(for:)) ?? []
        let partner = partners.first { $0.uuid == pickedPartner } ?? partners.first
        let block: String? = if let mon, let choice { game.formBlock(choice.form, for: mon) } else { nil }

        VStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 7) {
                BagHeader(slug: item.spriteSlug, symbol: item.symbol, name: item.name, text: item.text)
                if let mon {
                    ScrollView(.vertical) {
                        VStack(alignment: .leading, spacing: 7) {
                            row("Who") { tiles(users, selected: mon.uuid) { pickedUser = $0; pickedChoice = nil } }
                            if choices.count > 1 { row("Becomes") { choiceChips(choices, selected: choice, mon: mon) } }
                            if partners.count > 1 { row("With") { tiles(partners, selected: partner?.uuid) { pickedPartner = $0 } } }
                        }
                        .padding(.horizontal, 11).padding(.bottom, 6)
                    }
                    .scrollIndicators(.never)
                } else {
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .pokeWindow()

            PokeCommandRow {
                PokeTextBox(text: message(mon: mon, choice: choice, partner: partner, block: block), light: true)
            } commands: {
                if let mon, let choice {
                    Button(working ? "…" : "Use") { use(on: mon, choice: choice.form, partner: partner) }
                        .buttonStyle(.game(PokeGameColors.bag, compact: true))
                        .disabled(working || block != nil)
                }
            }
        }
        .onChange(of: pickedChoice) { failed = false }
        .onChange(of: pickedUser) { failed = false }
    }

    private func row(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased()).font(.poke(9)).foregroundStyle(PokeUI.dim)
            content()
        }
    }

    private func tiles(_ mons: [OwnedPokemon], selected: UUID?, pick: @escaping (UUID) -> Void) -> some View {
        FlowRow(spacing: 4) {
            ForEach(mons, id: \.uuid) { mon in
                Button { pick(mon.uuid) } label: {
                    HStack(spacing: 4) {
                        SpriteImage(path: mon.spriteLocalPath, size: 26, trimmed: true).frame(width: 28, height: 26)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(mon.displayName).font(.poke(10)).foregroundStyle(PokeUI.text).lineLimit(1)
                            Text("Lv \(mon.level)").font(.poke(8)).foregroundStyle(PokeUI.dim)
                        }
                    }
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .gameTile(selected: mon.uuid == selected, radius: 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(mon.uuid == selected ? .isSelected : [])
            }
        }
    }

    private func choiceChips(_ choices: [Choice], selected: Choice?, mon: OwnedPokemon) -> some View {
        FlowRow(spacing: 4) {
            ForEach(choices) { choice in
                let isPicked = choice == selected
                Button { pickedChoice = choice.id } label: {
                    Group {
                        if item.id == "plates" || item.id == "memories", let type = choice.form?.type {
                            TypeChip(type: type, height: 11).padding(.horizontal, -2)
                        } else {
                            Text(choice.form?.label ?? backLabel(mon)).font(.poke(10)).foregroundStyle(PokeUI.text).lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 6).frame(height: 18)
                    .gameTile(selected: isPicked, radius: 5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isPicked ? .isSelected : [])
            }
        }
    }

    private func backLabel(_ mon: OwnedPokemon) -> String { game.isFused(mon) ? "Separate" : "Usual form" }

    private func message(mon: OwnedPokemon?, choice: Choice?, partner: OwnedPokemon?, block: String?) -> String {
        guard let mon, let choice else { return "None of your Pokémon can use it now." }
        if failed { return "It didn't work. Check your internet and try again." }
        if let block { return block }
        guard let form = choice.form else {
            if let inside = game.fusedPartner(of: mon) { return "\(inside.displayName) goes back to your PC Box." }
            return "\(mon.displayName) goes back to its usual form."
        }
        if form.isFusion, let partner { return "\(mon.displayName) and \(partner.displayName) become one." }
        if form.sharesID, let type = form.type {
            return item.id.hasSuffix("-drive") ? "\(mon.displayName) holds the \(item.name)."
                                               : "\(mon.displayName) becomes \(type.capitalized) type."
        }
        return "\(mon.displayName) becomes \(form.name)."
    }

    private func use(on mon: OwnedPokemon, choice: ItemForm?, partner: OwnedPokemon?) {
        let fused = game.isFused(mon), inside = game.fusedPartner(of: mon)
        let before = mon.spriteLocalPath, name = mon.displayName
        // What the scene shows, read before anything changes.
        let going = choice?.isFusion == true ? partner.map { (name: $0.displayName, sprite: $0.spriteLocalPath) } : nil
        let leaving = fused ? inside.map { (name: $0.displayName, sprite: $0.spriteLocalPath) } : nil
        working = true
        Task {
            let done = await game.use(item, on: mon, form: choice, partner: partner)
            working = false
            failed = !done
            guard done else { return }
            let text: String
            if let going { text = "\(name) and \(going.name) became \(choice?.name ?? mon.name)!" }
            else if let leaving { text = "\(mon.displayName) and \(leaving.name) are apart again!" }
            else { text = "\(name) changed form!" }
            onScene(FormSceneInfo(text: text, before: before, going: going?.sprite, after: mon.spriteLocalPath,
                                  leaving: leaving?.sprite, types: mon.types))
            pickedChoice = nil
        }
    }
}

// MARK: - Scene

struct FormSceneInfo {
    let text: String
    let before: String?
    /// The Pokémon that goes inside (fusions).
    var going: String? = nil
    let after: String?
    /// The Pokémon that comes out (separating).
    var leaving: String? = nil
    var types: [String] = []
}

/// The change itself: they meet, the screen flashes, and the new form is there.
/// With Reduce Motion it's a plain fade. Click (or wait) to go on.
struct FormScene: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let info: FormSceneInfo
    let onDone: () -> Void

    @State private var meeting = false
    @State private var flash = 0.0
    @State private var changed = false
    @State private var burst = 0

    var body: some View {
        let color = TypePalette.color(info.types.first ?? "normal")
        VStack(spacing: 6) {
            ZStack {
                ArenaBackground(left: color, right: color).allowsHitTesting(false)
                ZStack(alignment: .bottom) {
                    BattlePlatform(color: color, width: 150).offset(y: 8)
                    if changed {
                        HStack(alignment: .bottom, spacing: 18) {
                            SpriteImage(path: info.after, size: 96, grounded: true)
                            if let leaving = info.leaving { SpriteImage(path: leaving, size: 96, grounded: true) }
                        }
                    } else {
                        SpriteImage(path: info.before, size: 96, grounded: true)
                            // Sprites look left: turned to face the other one.
                            .scaleEffect(x: info.going == nil ? 1 : -1, y: 1)
                            .brightness(meeting ? 0.5 : 0)
                            .offset(x: info.going == nil || meeting ? 0 : -70)
                        if let going = info.going {
                            SpriteImage(path: going, size: 96, grounded: true)
                                .brightness(meeting ? 0.5 : 0)
                                .scaleEffect(meeting ? 0.4 : 1)
                                .opacity(meeting ? 0.2 : 1)
                                .offset(x: meeting ? 0 : 70)
                        }
                    }
                }
                .frame(height: 112, alignment: .bottom)
                // The rings are wider than the stage: drawn over it, never sizing it.
                .overlay { MegaBurst(tick: burst, size: 110).allowsHitTesting(false) }
                Color.white.opacity(flash).allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .pokeStage()
            PokeTextBox(text: changed ? info.text : "…", light: true).frame(height: 38)
        }
        .background(PokeUI.ink)
        .contentShape(Rectangle())
        .onTapGesture { if changed { onDone() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(info.text)
        .task { await play() }
    }

    private func play() async {
        if reduceMotion {
            withAnimation(.easeInOut(duration: 0.4)) { changed = true }
        } else {
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(.easeIn(duration: 0.8)) { meeting = true }
            try? await Task.sleep(for: .milliseconds(750))
            withAnimation(.easeIn(duration: 0.18)) { flash = 1 }
            try? await Task.sleep(for: .milliseconds(220))
            changed = true
            burst += 1
            withAnimation(.easeOut(duration: 0.6)) { flash = 0 }
        }
        try? await Task.sleep(for: .seconds(3.5))
        guard !Task.isCancelled else { return }
        onDone()
    }
}

// MARK: - Item pictures

/// PokéAPI's item pictures, kept on disk (Sprites/items).
nonisolated enum KeyItemArt {
    static var directory: URL { AppPaths.sprites.appendingPathComponent("items", isDirectory: true) }
    static func path(_ slug: String) -> String { directory.appendingPathComponent("\(slug).png").path }

    static func cachedPath(_ slug: String) -> String? {
        let p = path(slug)
        return FileManager.default.fileExists(atPath: p) ? p : nil
    }

    /// The picture's local path, downloading it the first time (nil = not there).
    static func ensure(_ slug: String) async -> String? {
        if let cached = cachedPath(slug) { return cached }
        guard let url = MegaRules.stoneSpriteURL(slug),
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200, NSImage(data: data) != nil else { return nil }
        AppPaths.ensureDirectory(directory)
        try? data.write(to: URL(fileURLWithPath: path(slug)), options: .atomic)
        return cachedPath(slug)
    }
}

/// An item's picture; a plain symbol until it arrives. Not found yet = gray.
struct KeyItemIcon: View {
    let slug: String?
    let symbol: String
    var size: CGFloat = 18
    var found = true

    @State private var downloaded: (slug: String, path: String)?

    var body: some View {
        Group {
            if let path = shownPath {
                SpriteImage(path: path, size: size)
                    .saturation(found ? 1 : 0)
                    .opacity(found ? 1 : 0.4)
            } else {
                Image(systemName: symbol).font(.system(size: size * 0.6))
                    .foregroundStyle(found ? PokeUI.gold : PokeUI.keyline)
            }
        }
        .frame(width: size, height: size)
        .task(id: slug) {
            guard let slug, shownPath == nil, let path = await KeyItemArt.ensure(slug) else { return }
            downloaded = (slug, path)
        }
    }

    private var shownPath: String? {
        guard let slug else { return nil }
        if let downloaded, downloaded.slug == slug { return downloaded.path }
        return KeyItemArt.cachedPath(slug)
    }
}
