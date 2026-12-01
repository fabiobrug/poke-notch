//
//  BattlePartyViews.swift
//  PokeNotch
//
//  The party screens around a battle, like the games':
//  - BattlePartyMenu: the "Pokémon" command mid-battle — the Party tab's own HGSS
//    screen (green cards, teal stripes) to switch who's fighting, or pick who goes
//    out after a faint. Its message and Cancel live in the battle's text row.
//  - BattleLineupEditor: before a battle, set who leads and the send-out order
//    (click one Pokémon, then another, to swap them — the games' "Switch").
//

import SwiftUI

// MARK: - Party slot

/// One Pokémon in the battle-order row: a small green HGSS card, top to bottom —
/// icon, name, level and HP, HP bar — so nothing ever wraps. The send-out number
/// sits top-left, a tag (FNT, BENCH) top-right; hover shows the ▶ cursor.
struct PartySlotCard: View {
    let name: String
    let level: Int
    let types: [String]
    var pokemonID = 0
    let spritePath: String?
    var hp: Double?
    var hpText: String?
    var number: Int?
    var tag: (text: String, color: Color)?
    var selected = false
    var dimmed = false
    var enabled = true
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        let active = (hovering && enabled) || selected
        Button(action: action) {
            VStack(spacing: 1) {
                PokemonIcon(pokemonID: pokemonID, spritePath: spritePath, scale: 0.8)
                    .saturation(dimmed ? 0 : 1)
                Text(name.uppercased())
                    .font(.poke(8.5)).foregroundStyle(.white)
                    .shadow(color: PartyColors.cardOutline, radius: 0, x: 1, y: 1)
                    .lineLimit(1).minimumScaleFactor(0.6)
                HStack(spacing: 2) {
                    Text("Lv.\(level)").fixedSize()
                    if let hpText {
                        Spacer(minLength: 2)
                        Text(hpText).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                .font(.poke(7.5)).foregroundStyle(.white)
                .shadow(color: PartyColors.cardOutline, radius: 0, x: 1, y: 1)
                if let hp { PartyHPBar(fraction: hp).frame(height: 5) }
            }
            .padding(.horizontal, 6).padding(.top, 3).padding(.bottom, 5)
            .frame(maxWidth: 96)
            .background(PartyCardShape(selected: active))
            .overlay(alignment: .topLeading) {
                if let number {
                    Text("\(number)")
                        .font(.poke(8).monospacedDigit())
                        .foregroundStyle(PartyColors.cardOutline)
                        .frame(width: 13, height: 13)
                        .background(Circle().fill(number == 1 ? PokeUI.gold : Color.white))
                        .overlay(Circle().strokeBorder(PartyColors.cardOutline, lineWidth: 1))
                        .offset(x: -3, y: -3)
                }
            }
            .overlay(alignment: .topTrailing) {
                if let tag {
                    Text(tag.text)
                        .font(.poke(7)).foregroundStyle(.white)
                        .padding(.horizontal, 4).frame(height: 11)
                        .background(RoundedRectangle(cornerRadius: 3).fill(tag.color))
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(PartyColors.cardOutline, lineWidth: 1))
                        .offset(x: 3, y: -3)
                }
            }
            .overlay(alignment: .leading) {
                if active && enabled { PokeArrow(size: 8).offset(x: -6) }
            }
            .opacity(dimmed ? 0.55 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        // Not `.disabled`: that greys the whole card, and only fainted ones should look dim.
        .allowsHitTesting(enabled)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: active)
    }
}

// MARK: - In battle

/// The "Pokémon" command: the HGSS party screen over the arena (same green cards
/// as the Party tab). Picking one queues the switch for the start of the next
/// turn; after a faint (or U-turn), the pick is sent out right away. The message
/// ("Choose a Pokémon…") and Cancel / the countdown are in the battle's text row.
struct BattlePartyMenu: View {
    @EnvironmentObject var game: GameStore
    @ObservedObject var session: BattleSession
    let onPick: (Int) -> Void

    var body: some View {
        let team = session.team(.player)
        // Your Pokémon, for their small icons (one fetch per render).
        let owned = Dictionary(game.teamMembers().map { ($0.uuid.uuidString, $0.pokemonID) },
                               uniquingKeysWith: { a, _ in a })
        TimelineView(.periodic(from: .now, by: 0.3)) { timeline in
            let bob = Int(timeline.date.timeIntervalSinceReferenceDate / 0.3) % 2 == 1
            HStack(alignment: .top, spacing: 6) {
                column(team, from: 0, owned: owned, bob: bob)
                column(team, from: 1, owned: owned, bob: bob)
                    .offset(y: PartyScreen.stagger)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(PartyBackdrop())
    }

    private func column(_ team: [Combatant], from start: Int, owned: [String: Int], bob: Bool) -> some View {
        VStack(spacing: PartyScreen.rowSpacing) {
            ForEach(Array(stride(from: start, to: team.count, by: 2)), id: \.self) { index in
                card(team[index], index: index, pokemonID: owned[team[index].id] ?? 0, bob: bob)
                    .frame(height: PartyScreen.cardHeight)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func card(_ member: Combatant, index: Int, pokemonID: Int, bob: Bool) -> some View {
        let replacing = session.choosingReplacement
        let fraction = session.displayHP[member.id] ?? member.hpFraction
        let fainted = member.isFainted
        let inBattle = !replacing && index == session.shownPlayerIndex
        let pending = session.pendingSwitch == index
        let enabled = pending || session.canSwitch(to: index)
        let tag: (text: String, color: Color)? = fainted ? ("FNT", PokeGameColors.fight)
            : inBattle ? ("IN BATTLE", PokeGameColors.pokemon)
            : pending ? ("NEXT", PokeUI.blue) : nil
        let current = Int((fraction * Double(member.stats.maxHP)).rounded())
        return PartyCard(
            info: PartyCardInfo(name: member.name, level: member.level, types: member.types, pokemonID: pokemonID,
                                spritePath: member.spritePath, hp: fraction, hpText: "\(current)/ \(member.stats.maxHP)"),
            selected: pending, bob: pending && bob, tag: tag, dimmed: fainted
        )
        .contentShape(Rectangle())
        .onTapGesture { if enabled { onPick(index) } }
        .help(fainted ? "\(member.name) has fainted" : inBattle ? "\(member.name) is already battling"
              : pending ? "Click again to cancel the switch" : "Send out \(member.name)")
        .accessibilityAddTraits(.isButton)
    }
}

/// Shrinking bar + seconds left to pick the next Pokémon.
struct ReplacementCountdown: View {
    let deadline: Date
    let window: TimeInterval

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { context in
            let left = max(0, deadline.timeIntervalSince(context.date))
            HStack(spacing: 5) {
                HPBar(fraction: left / window, height: 4).frame(width: 60)
                Text("\(Int(left.rounded(.up)))s")
                    .font(.poke(9).monospacedDigit())
                    .foregroundStyle(PokeUI.text)
            }
        }
        .help("Then the next Pokémon in your order goes out")
    }
}

// MARK: - Before battle

/// Pre-battle order: the whole party left to right in send-out order; the first
/// `size` battle (#1 leads), the rest wait on the bench. Click one, then another,
/// to swap them. "Auto" goes back to the default order.
struct BattleLineupEditor: View {
    @EnvironmentObject var game: GameStore
    let context: BattleLineupContext
    /// What "Auto" restores, for its tooltip ("best matchup", "party order").
    var autoLabel = "your party order"
    /// League runs: each member's carried HP (0 = fainted, sits the battle out).
    var carriedHP: ((OwnedPokemon) -> Double)?
    let onDone: () -> Void

    @State private var selected: UUID?

    var body: some View {
        let party = game.battleParty(context)
        let size = game.lineupSize(context)
        VStack(spacing: 7) {
            HStack(spacing: 8) {
                SectionLabel(text: "Battle order")
                Text(hint(party: party))
                    .font(.poke(9))
                    .foregroundStyle(PokeUI.text)
                    .pokeTextShadow()
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                if game.hasCustomLineup(context) {
                    Button("Auto") {
                        selected = nil
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { game.resetLineup(context) }
                    }
                    .buttonStyle(.gameSecondary(compact: true))
                    .help("Go back to \(autoLabel)")
                }
                Button("Done", action: onDone)
                    .buttonStyle(.game(PokeGameColors.pokemon, compact: true))
            }
            HStack(spacing: 7) {
                ForEach(Array(party.enumerated()), id: \.element.uuid) { index, mon in
                    if index == size, party.count > size { benchDivider }
                    slot(mon, index: index, size: size, order: sendOutNumber(party, index))
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PartyBackdrop())
        .pokeStage()
        .onChange(of: context) { selected = nil }
    }

    private func hint(party: [OwnedPokemon]) -> String {
        if party.isEmpty { return "Add Pokémon to your team first." }
        if let selected, let mon = party.first(where: { $0.uuid == selected }) {
            return "Now click who \(mon.displayName) should swap places with."
        }
        return "Click a Pokémon, then another, to swap them. #1 leads."
    }

    /// Send-out position among the Pokémon that can still battle (fainted ones sit out).
    private func sendOutNumber(_ party: [OwnedPokemon], _ index: Int) -> Int? {
        guard (carriedHP?(party[index]) ?? 1) > 0 else { return nil }
        return party.prefix(index).filter { (carriedHP?($0) ?? 1) > 0 }.count + 1
    }

    private func slot(_ mon: OwnedPokemon, index: Int, size: Int, order: Int?) -> some View {
        let hp = carriedHP?(mon)
        let fainted = (hp ?? 1) <= 0
        let benched = index >= size
        let tag: (text: String, color: Color)? = fainted ? ("FNT", PokeGameColors.fight)
            : benched ? ("BENCH", Color(hex: 0x3F3F46)) : nil
        return PartySlotCard(
            name: mon.displayName, level: mon.level, types: mon.types, pokemonID: mon.pokemonID,
            spritePath: mon.spriteLocalPath,
            hp: hp, number: benched ? nil : order, tag: tag,
            selected: selected == mon.uuid, dimmed: benched || fainted
        ) { tap(mon.uuid) }
        .help(fainted ? "\(mon.displayName) has fainted and sits this battle out"
              : benched ? "On the bench — swap it with a battler to bring it in"
              : order == 1 ? "Leads the battle" : "Goes out #\(order ?? index + 1)")
    }

    private var benchDivider: some View {
        Rectangle().fill(Color.white.opacity(0.35)).frame(width: 1.5, height: 40)
    }

    private func tap(_ id: UUID) {
        guard let first = selected else {
            selected = id
            return
        }
        selected = nil
        guard first != id else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { game.swapInLineup(context, first, id) }
    }
}
