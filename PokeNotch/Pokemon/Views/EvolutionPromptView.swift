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
    var onChoose: (EvolutionCandidate) -> Void = { _ in }

    private var tint: Color { pokemon?.typeColor ?? PokeColors.lilac }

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
                    .font(.system(size: 17, weight: .heavy))
                HStack(spacing: 5) {
                    Text("Into").font(.system(size: 11)).foregroundStyle(.secondary)
                    Text(candidate?.toSpeciesName.capitalized ?? "its next form")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(LinearGradient(colors: [PokeColors.lavender, PokeColors.orchid], startPoint: .leading, endPoint: .trailing))
                    ForEach(pokemon?.types ?? [], id: \.self) { TypeChip(type: $0, compact: true) }
                }
                if choices.count > 1 {
                    HStack(spacing: 4) {
                        ForEach(choices) { choice in
                            let selected = choice == candidate
                            Button(choice.toSpeciesName.capitalized) { onChoose(choice) }
                                .buttonStyle(GameButtonStyle(tint: selected ? PokeColors.lilac : Color.white.opacity(0.25),
                                                             prominent: selected, compact: true))
                        }
                    }
                } else if let label = candidate?.requirementLabel {
                    Label(label, systemImage: candidate?.minAffection != nil ? "heart.fill" : "clock.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else if candidate?.wasConverted == true {
                    Label("Rule adapted for PokeNotch", systemImage: "wand.and.stars")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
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
