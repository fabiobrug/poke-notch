//
//  TeamView.swift
//  PokeNotch
//
//  The Team tab: your six are the star. Managing (add/remove/feed) and the boost
//  breakdown (type synergies, legendary amplifier, perks) stay out of the way until
//  you ask for them.
//

import SwiftUI
import UniformTypeIdentifiers

struct TeamView: View {
    @EnvironmentObject var game: GameStore
    @State private var editing = false
    @State private var showBoosts = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                SquadSection(editing: $editing)
                if editing {
                    BenchPicker()
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                NurserySection()
                BoostsDisclosure(expanded: $showBoosts)
            }
            .padding(.horizontal, 14)
            .padding(.top, 2)
            .padding(.bottom, 12)
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: editing)
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: showBoosts)
        }
        // The list fades out at the bottom (it scrolls on to the Day Care and
        // boosts) instead of ending on a hard, sliced-off edge.
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 18)
            }
        }
    }
}

// MARK: - Boosts (secondary, collapsed by default)

private struct BoostsDisclosure: View {
    @EnvironmentObject var game: GameStore
    @Binding var expanded: Bool

    var body: some View {
        let bonus = game.currentTeamBonus()
        let synergies = game.teamSynergies()
        VStack(alignment: .leading, spacing: 8) {
            Button { expanded.toggle() } label: {
                HStack(spacing: 6) {
                    SectionLabel(text: "Boosts", icon: "sparkles", color: .secondary)
                    Text(String(format: "Keys ×%.2f · Commits ×%.2f", bonus.keyboardMultiplier, bonus.commitMultiplier))
                        .font(.poke(9).monospacedDigit())
                        .foregroundStyle(.secondary)
                    if !synergies.isEmpty {
                        Text("· \(synergies.count) synerg\(synergies.count == 1 ? "y" : "ies")")
                            .font(.poke(9)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if expanded {
                VStack(alignment: .leading, spacing: 8) {
                    TeamBonusCard(bonus: bonus,
                                  synergies: synergies,
                                  count: game.teamCount,
                                  slots: game.unlockedTeamSlots(),
                                  power: game.teamPower(),
                                  streak: game.productivityStreak())
                    PerkChips()
                }
                .padding([.horizontal, .bottom], 10)
                .transition(.opacity)
            }
        }
        .gameTile(tint: PokeColors.primary)
    }
}

/// Account-wide perk buffs (Pokédex, Rested, music groove) and the break hint.
private struct PerkChips: View {
    @EnvironmentObject var game: GameStore

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            FlowRow(spacing: 5) {
                GameChip(text: "Pokédex +\(pct(game.dexBonus()))%", icon: "book.closed.fill")
                if game.isRested(now: now) {
                    GameChip(text: "Rested +\(pct(BreakTracker.restedBonus))%", icon: "leaf.fill", color: .green, filled: true)
                }
                if game.isMusicPlaying {
                    GameChip(text: "Groove +\(pct(game.grooveBonus()))% keys", icon: "music.note")
                }
                if game.needsBreak(now: now) {
                    GameChip(text: "\(game.minutesWorkedInBlock(now: now))m non-stop — take 5 for Rested",
                             icon: "cup.and.saucer.fill", color: .orange, filled: true)
                } else if !game.isRested(now: now) {
                    GameChip(text: "Work 50m, break 5m → Rested +10%", icon: "cup.and.saucer")
                }
            }
        }
    }

    private func pct(_ value: Double) -> Int { Int((value * 100).rounded()) }
}

// MARK: - Bonus summary

private struct TeamBonusCard: View {
    let bonus: TeamBonus
    let synergies: [TeamSynergy]
    let count: Int
    let slots: Int
    let power: Int
    let streak: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                if bonus.legendaryBoosted { badge("Legendary", "crown.fill", PokeColors.sparkle) }
                if bonus.fullTeam { badge("6/6", "checkmark.seal.fill", PokeColors.success) }
                if bonus.diverse { badge("Diverse", "circle.grid.cross.fill", PokeColors.orchid) }
                Spacer()
                if streak > 1 {
                    GameChip(text: "\(streak)d streak", icon: "flame.fill", color: .orange, filled: true)
                }
                GameChip(text: "Power \(power)", icon: "bolt.circle.fill", color: PokeColors.lilac, filled: true)
                GameChip(text: "\(count)/\(slots)", icon: "person.2.fill")
            }

            // Current numeric effect.
            HStack(spacing: 8) {
                statPill("keyboard", "keyboard", String(format: "×%.2f", bonus.keyboardMultiplier))
                statPill("Commits", "arrow.triangle.branch", String(format: "×%.2f", bonus.commitMultiplier))
            }
            HStack(spacing: 8) {
                statPill("Shared XP", "arrow.triangle.2.circlepath", "\(pct(bonus.sharedXPFraction))%")
                statPill("Bonus enc.", "sparkles", "\(pct(bonus.encounterRateBonus))%")
            }

            // Special per-type effects — only shown when active.
            let specials = activeSpecials
            if !specials.isEmpty {
                FlowRow(spacing: 5) {
                    ForEach(specials, id: \.0) { icon, text in
                        GameChip(text: text, icon: icon, color: PokeColors.lilac, filled: true)
                    }
                }
            }

            // Active type synergies (2+ of a type).
            if synergies.isEmpty {
                Text("Add 2+ Pokémon of the same type to unlock a type buff.")
                    .font(.poke(10)).foregroundStyle(.tertiary)
            } else {
                FlowRow(spacing: 5) {
                    ForEach(synergies) { syn in
                        SynergyChip(synergy: syn, boosted: bonus.legendaryBoosted)
                    }
                }
            }
            if bonus.legendaryBoosted {
                Text("A legendary is amplifying all buffs ×\(String(format: "%.1f", TeamBonusCalculator.legendaryBoost)).")
                    .font(.poke(9)).foregroundStyle(PokeColors.sparkle)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func pct(_ v: Double) -> Int { Int((v * 100).rounded()) }

    private func badge(_ text: String, _ icon: String, _ color: Color) -> some View {
        GameChip(text: text.uppercased(), icon: icon, color: color, filled: true)
    }

    /// Active special-type effects as (icon, label) pairs, in a stable order.
    private var activeSpecials: [(String, String)] {
        var out: [(String, String)] = []
        if bonus.allXPMultiplier > 1.001 {
            out.append(("flame.fill", "Dragon: all XP ×\(String(format: "%.2f", bonus.allXPMultiplier))"))
        }
        if bonus.shinyLuckBonus > 0.001 {
            out.append(("sparkle", "Shiny luck +\(pct(bonus.shinyLuckBonus))%"))
        }
        if bonus.captureBonus > 0.001 {
            out.append(("circle.circle.fill", "Catch +\(pct(bonus.captureBonus))%"))
        }
        if bonus.expeditionSpeedup > 0.001 {
            out.append(("snowflake", "Raid time +\(pct(bonus.expeditionSpeedup))%"))
        }
        if bonus.captureAttemptsBonus > 0 {
            out.append(("circle.hexagongrid.fill", "+\(bonus.captureAttemptsBonus) catch attempt"))
        }
        if bonus.comboEnabled { out.append(("bolt.fill", "Typing combo")) }
        if bonus.trickleEnabled { out.append(("drop.fill", "Passive XP trickle")) }
        if bonus.preservesBuffer { out.append(("shield.fill", "Buffer resists restarts")) }
        return out
    }

    private func statPill(_ label: String, _ icon: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(PokeColors.lilac)
                .frame(width: 20, height: 20)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.white.opacity(0.06)))
            Text(label.uppercased()).font(.poke(8)).tracking(0.4).foregroundStyle(.secondary)
            Spacer(minLength: 2)
            Text(value).font(.poke(12).monospacedDigit())
        }
        .padding(.horizontal, 7).padding(.vertical, 5)
        .frame(maxWidth: .infinity)
        .gameTile(tint: PokeColors.primary)
    }
}

private struct SynergyChip: View {
    let synergy: TeamSynergy
    let boosted: Bool

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: TypePalette.icon(synergy.type)).font(.system(size: 8, weight: .bold))
            Text("\(synergy.type.uppercased()) ×\(synergy.count)")
                .font(.poke(8))
            Text("→ \(synergy.category.label)")
                .font(.poke(8)).opacity(0.85)
        }
        .padding(.horizontal, 7).padding(.vertical, 3)
        .background(Capsule().fill(TypePalette.color(synergy.type).opacity(boosted ? 0.2 : 0.14)))
        .overlay(Capsule().strokeBorder(TypePalette.color(synergy.type).opacity(0.35), lineWidth: 0.5))
        .foregroundStyle(TypePalette.color(synergy.type))
    }
}

// MARK: - Roster + add from box

/// A grid cell: a team member, an open slot, or a level-locked slot. Stable ids so
/// SwiftUI diffs cleanly when the counts change (avoids `ForEach(0..<n)` glitches).
private struct TeamSlotItem: Identifiable {
    enum Kind { case member(OwnedPokemon); case open; case locked(requiredLevel: Int) }
    let id: String
    let kind: Kind
}

private func slotItems(team: [OwnedPokemon], slots: Int) -> [TeamSlotItem] {
    var items = team.map { TeamSlotItem(id: "m-\($0.uuid.uuidString)", kind: .member($0)) }
    let open = max(0, slots - team.count)
    items += (0..<open).map { TeamSlotItem(id: "open-\($0)", kind: .open) }
    // Locked slots sit at positions `slots ..< max`; each shows the level that unlocks it.
    for position in slots..<TeamBonusCalculator.maxTeamSize {
        items.append(TeamSlotItem(id: "locked-\(position)",
                                  kind: .locked(requiredLevel: GameStore.levelForSlot(position))))
    }
    return items
}

/// The star of the tab: your six, big, on their platforms.
private struct SquadSection: View {
    @EnvironmentObject var game: GameStore
    @Binding var editing: Bool
    /// The member being dragged while reordering (Manage mode).
    @State private var dragging: UUID?

    var body: some View {
        let team = game.teamMembers()
        let slots = game.unlockedTeamSlots()
        let items = slotItems(team: team, slots: slots)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: TeamBonusCalculator.maxTeamSize)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                SectionLabel(text: "Your team", icon: "shield.lefthalf.filled")
                Text("\(team.count)/\(slots)").font(.poke(9).monospacedDigit()).foregroundStyle(.tertiary)
                Spacer()
                GameChip(text: "\(game.candy) candy", icon: "birthday.cake.fill", color: PokeColors.lilac, filled: true)
                    .help("Tap +1 Lv under a Pokémon to feed it a level")
                Button {
                    editing.toggle()
                } label: {
                    Text(editing ? "Done" : "Manage")
                }
                .buttonStyle(editing ? .game(compact: true) : .gameSecondary(compact: true))
            }

            // One ForEach over stably-identified items — a dynamic `ForEach(0..<n)`
            // range glitches when the slot count changes on add/remove.
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(items) { item in
                    switch item.kind {
                    case .member(let mon):
                        let slot = TeamSlot(mon: mon,
                                            isLegendary: game.isLegendary(mon),
                                            editing: editing,
                                            canRemove: !mon.isActive && mon.expeditionID == nil,
                                            feedCost: game.feedCost(mon),
                                            canFeed: game.canFeed(mon),
                                            onRemove: { game.setInTeam(mon, false) },
                                            onFeed: { game.feedCandy(mon) })
                        if editing {
                            // Drag a member onto another to reorder; the row reflows live.
                            slot
                                .opacity(dragging == mon.uuid ? 0.35 : 1)
                                .onDrag {
                                    dragging = mon.uuid
                                    return NSItemProvider(object: mon.uuid.uuidString as NSString)
                                }
                                .onDrop(of: [.text], delegate: TeamReorderDropDelegate(
                                    target: mon.uuid, dragging: $dragging, game: game))
                        } else {
                            slot
                        }
                    case .open:
                        Button { editing = true } label: { EmptySlot(requiredLevel: nil) }
                            .buttonStyle(.plain)
                            .help("Add a Pokémon")
                    case .locked(let requiredLevel):
                        EmptySlot(requiredLevel: requiredLevel)
                    }
                }
            }

            if editing {
                Label("Drag to reorder — the order is who steps up first in raids and dances first.",
                      systemImage: "hand.draw")
                    .font(.poke(9)).foregroundStyle(.tertiary)
            }
            if editing, let next = game.nextSlotUnlockLevel() {
                Label("Next slot unlocks at Lv. \(next) — your highest is Lv. \(game.highestOwnedLevel())",
                      systemImage: "lock.open")
                    .font(.poke(9)).foregroundStyle(.tertiary)
            }
        }
        .padding(10)
        .gamePanel(tint: game.activePokemon()?.typeColor ?? PokeColors.primary, glow: UnitPoint(x: 0.5, y: 0.35), strength: 0.8)
    }
}

/// Live reorder: hovering a dragged member over another moves it into that spot.
private struct TeamReorderDropDelegate: DropDelegate {
    let target: UUID
    @Binding var dragging: UUID?
    let game: GameStore

    func dropEntered(info: DropInfo) {
        guard let dragging, dragging != target else { return }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            game.moveTeamMember(dragging, to: target)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }
}

/// Shown only while managing the team: pick from the Box.
private struct BenchPicker: View {
    @EnvironmentObject var game: GameStore

    /// Bench cells rendered per "page"; more load as you scroll to the end.
    static let pageSize = 24
    @State private var query = ""
    @State private var visibleCount = pageSize

    var body: some View {
        let team = game.teamMembers()
        let slots = game.unlockedTeamSlots()
        // Computed ONCE per render — per-cell calls used to refetch the whole store
        // for every benched Pokémon, which is what made this tab stutter.
        let teamFull = team.count >= slots
        let hasLegendary = team.contains { game.isLegendary($0) }
        let benched = game.ownedInDexOrder().filter { !$0.inTeam }
        let filtered = TeamRosterFilter.apply(benched, query: query)
        let visible = filtered.prefix(visibleCount)

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                SectionLabel(text: teamFull ? "Team full — remove one to swap" : "Add from Box",
                             icon: "tray.full.fill", color: .secondary)
                Spacer()
                SearchField(text: $query, prompt: "Filter by name or #")
                    .frame(maxWidth: 180)
            }
            .onChange(of: query) { _, _ in visibleCount = Self.pageSize }

            if filtered.isEmpty {
                Text(benched.isEmpty ? "Every Pokémon you own is on the team." : "No Pokémon match “\(query)”")
                    .font(.poke(10)).foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
            }

            // A wrapping grid (like the Box) instead of a horizontal scroll — the
            // notch's constant-envelope panel breaks horizontal scrolling, which
            // hid Pokémon past the right edge with no way to reach them.
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 56), spacing: 6)], spacing: 6) {
                ForEach(visible, id: \.uuid) { mon in
                    let legendary = game.isLegendary(mon)
                    let blocked: String? = teamFull
                        ? "\(slots) slots (level up for more)"
                        : (legendary && hasLegendary ? "Only one legendary allowed" : nil)
                    BenchCell(mon: mon, isLegendary: legendary, blockReason: blocked) {
                        game.setInTeam(mon, true)
                    }
                    .onAppear {
                        // Infinite scroll: reaching the last cell loads the next page.
                        if mon.uuid == visible.last?.uuid, visibleCount < filtered.count {
                            visibleCount += Self.pageSize
                        }
                    }
                }
            }
            if visibleCount < filtered.count {
                Button("Show more (\(filtered.count - visibleCount) left)") {
                    visibleCount += Self.pageSize
                }
                .buttonStyle(.gameSecondary(compact: true))
                .frame(maxWidth: .infinity)
            }
        }
        .padding(10)
        .gameTile(tint: PokeColors.primary)
    }
}

/// Name (nickname or species) substring match, or "#25" / "25" for a Dex number.
enum TeamRosterFilter {
    static func apply(_ mons: [OwnedPokemon], query: String) -> [OwnedPokemon] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return mons }
        let digits = q.hasPrefix("#") ? String(q.dropFirst()) : q
        if let number = Int(digits) { return mons.filter { $0.speciesID == number } }
        return mons.filter { $0.displayName.lowercased().contains(q) || $0.name.lowercased().contains(q) }
    }
}

private struct BenchCell: View {
    let mon: OwnedPokemon
    let isLegendary: Bool
    let blockReason: String?
    let onAdd: () -> Void

    var body: some View {
        Button(action: onAdd) {
            VStack(spacing: 1) {
                ZStack(alignment: .topTrailing) {
                    ZStack(alignment: .bottom) {
                        BattlePlatform(color: mon.typeColor, width: 34).offset(y: 3)
                        SpriteImage(path: mon.spriteLocalPath, size: 32, grounded: true)
                    }
                    .frame(maxWidth: .infinity)
                    if isLegendary {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 7))
                            .foregroundStyle(PokeColors.sparkle)
                    }
                }
                Text(mon.displayName).font(.poke(8)).lineLimit(1).minimumScaleFactor(0.7)
                Text("Lv \(mon.level)").font(.poke(7)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(4)
            .gameTile(tint: mon.typeColor, radius: 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(blockReason != nil)
        .opacity(blockReason != nil ? 0.4 : 1)
        .help(blockReason ?? "Add to team")
    }
}

/// A compact search field for the notch (plain TextField + magnifier + clear).
struct SearchField: View {
    @Binding var text: String
    var prompt: String = "Filter"

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "magnifyingglass").font(.system(size: 9)).foregroundStyle(.secondary)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(.poke(10))
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 9)).foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 6).frame(height: 18)
        .background(RoundedRectangle(cornerRadius: 4).fill(PokeUI.ink.opacity(0.55)))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(PokeUI.frame.opacity(0.2), lineWidth: 1))
    }
}

private struct TeamSlot: View {
    let mon: OwnedPokemon
    let isLegendary: Bool
    var editing = false
    let canRemove: Bool
    var feedCost: Int = 1
    var canFeed: Bool = false
    let onRemove: () -> Void
    var onFeed: () -> Void = {}

    private var xpFraction: Double {
        let levels = LevelService()
        guard mon.level < levels.maxLevel else { return 1 }
        return Double(mon.currentXP) / Double(max(1, levels.xpToNext(level: mon.level)))
    }

    /// Every party card is the same height (feed button or not) so the row lines up.
    static let height: CGFloat = 124

    var body: some View {
        VStack(spacing: 3) {
            PokemonStage(path: mon.spriteLocalPath, types: mon.types, size: 48)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .topLeading) {
                    if editing {
                        Image(systemName: "line.3.horizontal")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(PokeUI.dim)
                            .help("Drag to reorder")
                    } else {
                        VStack(spacing: 2) { ForEach(mon.types, id: \.self) { TypeChip(type: $0, compact: true) } }
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if mon.isActive {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(PokeUI.gold)
                            .help("Your partner")
                    } else if editing, canRemove {
                        Button(action: onRemove) {
                            Image(systemName: "minus.circle.fill").font(.system(size: 12)).foregroundStyle(PokeUI.dim)
                        }
                        .buttonStyle(.plain)
                        .help("Remove from team")
                    }
                }
            HStack(spacing: 2) {
                if isLegendary {
                    Image(systemName: "crown.fill").font(.system(size: 7)).foregroundStyle(PokeUI.gold)
                }
                Text(mon.displayName).font(.poke(11)).foregroundStyle(PokeUI.text).pokeTextShadow()
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            HStack(spacing: 3) {
                LevelText(level: mon.level, size: 10.5)
                if mon.prestige > 0 {
                    HStack(spacing: 1) {
                        Image(systemName: "star.fill").font(.system(size: 6, weight: .bold))
                        Text("\(mon.prestige)").font(.poke(9))
                    }
                    .foregroundStyle(PokeUI.gold)
                }
            }
            GameBar(fraction: xpFraction, colors: [PokeUI.blue], height: 3)
                .padding(.horizontal, 6)
            Group {
                if mon.level < LevelService().maxLevel {
                    Button(action: onFeed) {
                        HStack(spacing: 2) { CandyIcon(size: 8); Text("+1 · \(feedCost)") }
                    }
                    .buttonStyle(PokeMiniButtonStyle())
                    .disabled(!canFeed)
                    .help(canFeed ? "Spend \(feedCost) candy to give +1 level"
                                  : "Needs \(feedCost) candy — earn it from daily tasks, gym and raid wins, and Box transfers")
                } else {
                    Text("MAX").font(.poke(9)).foregroundStyle(PokeUI.dim)
                }
            }
            .frame(height: 16)
        }
        .padding(.horizontal, 4).padding(.top, 6).padding(.bottom, 5)
        .frame(height: Self.height, alignment: .top)
        .gameTile(tint: mon.typeColor, selected: mon.isActive)
    }
}

private struct EmptySlot: View {
    /// nil = an open slot; a value = locked, unlocks at this level.
    var requiredLevel: Int?
    private var locked: Bool { requiredLevel != nil }

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: locked ? "lock.fill" : "plus")
                .font(.system(size: locked ? 11 : 14))
                .foregroundStyle(.tertiary)
            if let requiredLevel {
                Text("Lv. \(requiredLevel)")
                    .font(.poke(8))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: TeamSlot.height)
        .background(RoundedRectangle(cornerRadius: 7).fill(PokeUI.ink.opacity(0.35)))
        .background(RoundedRectangle(cornerRadius: 7)
            .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4]))
            .foregroundStyle(PokeUI.frame.opacity(locked ? 0.15 : 0.3)))
    }
}

// MARK: - Simple wrapping layout for synergy chips

struct FlowRow: Layout {
    var spacing: CGFloat = 5

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0; y += rowHeight + spacing; rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth == .infinity ? x : maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX; y += rowHeight + spacing; rowHeight = 0
            }
            sub.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
