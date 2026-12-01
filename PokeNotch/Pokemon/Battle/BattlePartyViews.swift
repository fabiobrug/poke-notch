//
//  BattlePartyViews.swift
//  PokeNotch
//
//  The party screens around a battle, like the games':
//  - BattlePartyMenu: the "Pokémon" command mid-battle — switch who's fighting, or
//    pick who goes out after a faint.
//  - BattleLineupEditor: before a battle, set who leads and the send-out order
//    (click one Pokémon, then another, to swap them — the games' "Switch").
//

import SwiftUI

// MARK: - Party slot

/// One party slot: sprite, name, level and (optionally) HP, with an order number
/// and a small status tag. Hover shows the games' › cursor.
struct PartySlotCard: View {
    let name: String
    let level: Int
    let types: [String]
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
        let color = TypePalette.color(types.first ?? "normal")
        let active = (hovering && enabled) || selected
        Button(action: action) {
            HStack(spacing: 4) {
                SpriteImage(path: spritePath, size: 30, trimmed: true)
                    .frame(width: 30, height: 30)
                    .saturation(dimmed ? 0 : 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.poke(9))
                        .lineLimit(1).minimumScaleFactor(0.7)
                    HStack(spacing: 3) {
                        Text("Lv\(level)").font(.poke(7.5).monospacedDigit())
                            .foregroundStyle(.secondary)
                        if let hpText {
                            Spacer(minLength: 0)
                            Text(hpText).font(.poke(7).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    if let hp { HPBar(fraction: hp, height: 3.5) }
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 4).padding(.trailing, 6).padding(.vertical, 4)
            .frame(maxWidth: 124, minHeight: 46)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(LinearGradient(colors: [color.opacity(dimmed ? 0.03 : 0.13), Color(hex: 0x111114)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(active ? Color.white.opacity(0.9) : Color.white.opacity(0.1), lineWidth: active ? 1.5 : 1))
            .overlay(alignment: .topLeading) {
                if let number {
                    Text("\(number)")
                        .font(.poke(7.5).monospacedDigit())
                        .foregroundStyle(Color(hex: 0x111111))
                        .frame(width: 13, height: 11)
                        .background(SlantedShape(slant: 0.35).fill(number == 1 ? Color(hex: 0xFACC15) : Color(hex: 0xF4F4F5)))
                        .offset(x: -3, y: -4)
                }
            }
            .overlay(alignment: .topTrailing) {
                if let tag {
                    Text(tag.text)
                        .font(.poke(6)).tracking(0.4)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(SlantedShape(slant: 0.5).fill(tag.color))
                        .foregroundStyle(tag.color == .white ? Color(hex: 0x111111) : .white)
                        .offset(x: 2, y: -4)
                }
            }
            .overlay(alignment: .leading) {
                if active && enabled { PokeCursor(size: 8).offset(x: -8) }
            }
            .opacity(dimmed ? 0.5 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        // Not `.disabled`: that greys the whole card, and only fainted ones should look dim.
        .allowsHitTesting(enabled)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: active)
    }
}

/// Slanted white header plate with a colored underline ("POKÉMON", "BATTLE ORDER").
struct PartyHeaderPlate: View {
    let title: String
    var color: Color = PokeGameColors.pokemon

    var body: some View {
        Text(title)
            .font(.poke(9))
            .foregroundStyle(Color(hex: 0x111111))
            .padding(.horizontal, 12).frame(height: 17)
            .background(SlantedShape(slant: 0.45).fill(Color(hex: 0xF4F4F5)))
            .overlay(alignment: .bottom) { SlantedShape(slant: 0.45).fill(color).frame(height: 2.5) }
    }
}

// MARK: - In battle

/// The "Pokémon" command: your party over the dimmed arena. Picking one queues the
/// switch for the start of the next turn; after a faint (or U-turn), the pick is
/// sent out right away.
struct BattlePartyMenu: View {
    @ObservedObject var session: BattleSession
    let onPick: (Int) -> Void
    let onClose: () -> Void

    var body: some View {
        let team = session.team(.player)
        let replacing = session.choosingReplacement
        ZStack {
            Color.black.opacity(0.86)
            VStack(spacing: 9) {
                HStack(spacing: 8) {
                    PartyHeaderPlate(title: "POKÉMON")
                    Text(replacing ? "Pick who goes next — or the next in your order goes out."
                                   : session.switchBlockedReason ?? "Choose a Pokémon to switch in. It goes in on your next turn.")
                        .font(.poke(9))
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if replacing, let deadline = session.replacementDeadline {
                        ReplacementCountdown(deadline: deadline, window: BattleSession.replacementWindow)
                    } else {
                        Button(action: onClose) {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .black))
                                .foregroundStyle(.white.opacity(0.8))
                                .frame(width: 20, height: 18)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Back to the battle")
                    }
                }
                HStack(spacing: 7) {
                    ForEach(Array(team.enumerated()), id: \.element.id) { index, member in
                        slot(member, index: index, replacing: replacing)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 14)
        }
    }

    private func slot(_ member: Combatant, index: Int, replacing: Bool) -> some View {
        let fraction = session.displayHP[member.id] ?? member.hpFraction
        let fainted = member.isFainted
        let inBattle = !replacing && index == session.shownPlayerIndex
        let pending = session.pendingSwitch == index
        let tag: (text: String, color: Color)? = fainted ? ("FNT", PokeGameColors.fight)
            : inBattle ? ("IN BATTLE", PokeGameColors.pokemon)
            : pending ? ("NEXT", .white) : nil
        return PartySlotCard(
            name: member.name, level: member.level, types: member.types, spritePath: member.spritePath,
            hp: fraction,
            hpText: "\(Int((fraction * Double(member.stats.maxHP)).rounded()))/\(member.stats.maxHP)",
            tag: tag, selected: pending, dimmed: fainted,
            enabled: pending || session.canSwitch(to: index)
        ) { onPick(index) }
        .help(fainted ? "\(member.name) has fainted" : inBattle ? "\(member.name) is already battling"
              : pending ? "Click again to cancel the switch" : "Send out \(member.name)")
    }
}

/// Shrinking bar + seconds left to pick the next Pokémon.
private struct ReplacementCountdown: View {
    let deadline: Date
    let window: TimeInterval

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { context in
            let left = max(0, deadline.timeIntervalSince(context.date))
            HStack(spacing: 5) {
                HPBar(fraction: left / window, height: 4).frame(width: 60)
                Text("\(Int(left.rounded(.up)))s")
                    .font(.poke(9).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.8))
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
                PartyHeaderPlate(title: "BATTLE ORDER", color: PokeGameColors.fight)
                Text(hint(party: party))
                    .font(.poke(9))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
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
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0x0B0B0F)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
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
            name: mon.displayName, level: mon.level, types: mon.types, spritePath: mon.spriteLocalPath,
            hp: hp, number: benched ? nil : order, tag: tag,
            selected: selected == mon.uuid, dimmed: benched || fainted
        ) { tap(mon.uuid) }
        .help(fainted ? "\(mon.displayName) has fainted and sits this battle out"
              : benched ? "On the bench — swap it with a battler to bring it in"
              : order == 1 ? "Leads the battle" : "Goes out #\(order ?? index + 1)")
    }

    private var benchDivider: some View {
        Rectangle().fill(Color.white.opacity(0.15)).frame(width: 1, height: 36)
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
