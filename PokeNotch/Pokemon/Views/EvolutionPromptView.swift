//
//  EvolutionPromptView.swift
//  PokeNotch
//
//  Shown in the expanded notch when the active companion qualifies to evolve.
//  The user always decides — Evolve now or Later. Never automatic.
//

import SwiftUI

struct EvolutionPromptView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let pokemon: OwnedPokemon?
    let candidate: EvolutionCandidate?
    var isBusy: Bool = false
    let onEvolve: () -> Void
    let onLater: () -> Void
    /// Every branch it qualifies for (Eevee…); picking one selects it.
    var choices: [EvolutionCandidate] = []
    /// What else it could become if you wait ("Scizor at Lv 36").
    var wait: String? = nil
    var onChoose: (EvolutionCandidate) -> Void = { _ in }

    private var tint: Color { pokemon?.typeColor ?? PokeColors.lilac }

    /// Four names fit in a row; Eevee can have up to seven.
    private var choiceRows: [[EvolutionCandidate]] {
        stride(from: 0, to: choices.count, by: 4).map { Array(choices[$0..<min($0 + 4, choices.count)]) }
    }

    var body: some View {
        HStack(spacing: 18) {
            // Clock-driven glow (no withAnimation(.repeatForever) in onAppear — it can
            // capture the notch's own resize transaction and loop it forever).
            LoopingPhase(period: 2.2, active: !reduceMotion) { glow in
                ZStack {
                    BattlePlatform(color: tint, width: 90).offset(y: 36)
                    Circle()
                        .fill(RadialGradient(colors: [.white.opacity(0.9), PokeColors.lilac.opacity(0.35), .clear],
                                             center: .center, startRadius: 2, endRadius: 46))
                        .frame(width: 92, height: 92)
                        .opacity(0.35 + 0.55 * glow)
                        .blur(radius: 6)
                    SpriteImage(path: pokemon?.spriteLocalPath, size: 68)
                        .scaleEffect(1 + 0.06 * glow)
                }
            }
            .frame(width: 96, height: 96)

            VStack(alignment: .leading, spacing: 6) {
                SectionLabel(text: "Evolution", icon: "sparkles", color: PokeColors.lavender)
                Text("What? \(pokemon?.displayName ?? "Your Pokémon") is evolving!")
                    .font(.poke(17))
                HStack(spacing: 5) {
                    Text("Into").font(.poke(11)).foregroundStyle(.secondary)
                    Text(candidate?.displayName ?? "its next form")
                        .font(.poke(12))
                        .foregroundStyle(LinearGradient(colors: [PokeColors.lavender, PokeColors.orchid], startPoint: .leading, endPoint: .trailing))
                    ForEach(pokemon?.types ?? [], id: \.self) { TypeChip(type: $0, compact: true) }
                }
                if choices.count > 1 {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(choiceRows, id: \.first?.id) { row in
                            HStack(spacing: 4) {
                                ForEach(row) { choice in
                                    let selected = choice == candidate
                                    Button(choice.displayName) { onChoose(choice) }
                                        .buttonStyle(GameButtonStyle(tint: selected ? PokeColors.lilac : Color.white.opacity(0.25),
                                                                     prominent: selected, compact: true))
                                }
                            }
                        }
                    }
                } else if let label = candidate?.requirementLabel {
                    Label(label, systemImage: candidate?.minAffection != nil ? "heart.fill" : "clock.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else if candidate?.wasConverted == true, wait == nil {
                    Label("Rule adapted for PokeNotch", systemImage: "wand.and.stars")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if let wait {
                    // "Lv 36" stays on one line.
                    Text("If you wait: \(wait.replacingOccurrences(of: "Lv ", with: "Lv\u{00A0}"))")
                        .font(.poke(11))
                        .foregroundStyle(PokeUI.gold)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 10) {
                    Button(action: onEvolve) {
                        Text(isBusy ? "Evolving…" : "Evolve").frame(minWidth: 84)
                    }
                    .buttonStyle(.game())
                    .disabled(isBusy)

                    Button("Later", action: onLater)
                        .buttonStyle(.gameSecondary())
                        .disabled(isBusy)
                }
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .gamePanel(tint: tint, glow: UnitPoint(x: 0.14, y: 0.55))
        .padding(.horizontal, 14).padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
