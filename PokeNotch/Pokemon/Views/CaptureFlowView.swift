//
//  CaptureFlowView.swift
//  PokeNotch
//
//  A wild encounter, staged like a DS battle: a real background, the wild Pokémon
//  on its ground top-right with its light plate, your partner bottom-left seen
//  from behind, the white text box and the battle commands.
//  Throw a Poké Ball and it plays out like the games (CaptureChoreography): the
//  Pokémon is caught or breaks free based on its catch chance (PokéAPI
//  capture_rate).
//

import SwiftUI

struct CaptureFlowView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let encounter: PendingEncounter?
    let chancePercent: Int
    let probability: Double
    let wobbles: (_ caught: Bool) -> Int
    /// Commits the catch (adds to Box + clears the encounter). Called only after the
    /// success animation completes.
    let onCaught: () async -> Void
    /// The Pokémon ran out of chances and fled (removes the encounter).
    let onFled: () -> Void
    let onLater: () -> Void
    /// The player ran away: skips this encounter for good, no capture attempt.
    let onRun: () -> Void
    /// Runs from every queued wild encounter.
    var onRunAll: () -> Void = {}
    /// Encounters waiting, including this one.
    var queuedCount: Int = 1
    /// Species not registered in the Pokédex yet.
    var isNewSpecies: Bool = false
    /// Total Poké Ball throws allowed (base 3, +1 with the Fairy team buff).
    var maxAttempts: Int = Self.baseAttempts
    /// Your partner, standing on your side of the field.
    var partnerPath: String? = nil
    var partnerTypes: [String] = []
    /// The ball thrown: the Champion's legendary gets one Master Ball (guaranteed
    /// catch), a beaten raid boss gets Premier Balls.
    var ball: PokeballStyle = .poke
    /// Why it showed up ("Community Day", "Found near your Rust code").
    var note: String? = nil
    /// Its level (it joins your Box at this level).
    var level: Int? = nil

    static let baseAttempts = 3

    private enum Phase { case ready, throwing, wobbling, caught, breakingOut, brokeFree, fled }
    @State private var phase: Phase = .ready
    @State private var attempts = 0
    /// The throw on screen (nil: none yet, or the Pokémon is back out).
    @State private var run: CaptureChoreography?
    @State private var runStart = Date.distantPast
    /// The throw has played out: hold its last frame (also Reduce Motion's only frame).
    @State private var runSettled = false

    private var attemptsLeft: Int { max(0, maxAttempts - attempts) }
    private var masterBall: Bool { ball == .master }
    private var name: String { encounter?.name.capitalized ?? "Pokémon" }

    private var isLegendary: Bool {
        guard let id = encounter?.speciesID else { return false }
        return PokemonPool.legendaryIDs.contains(id)
    }

    /// The partner's "!" when the wild Pokémon appears.
    @State private var spottedReaction = PartnerReaction(kind: .exclaim, at: Date(), duration: 2.2)

    /// How the partner feels about the throw.
    private var partnerMood: EmoteKind? {
        switch phase {
        case .ready, .throwing: nil
        case .wobbling: .ellipsis
        case .caught: .joy
        case .breakingOut, .brokeFree: .sweat
        case .fled: .sad
        }
    }

    private var wildColor: Color { TypePalette.color(encounter?.types.first ?? "normal") }
    private var partnerColor: Color { TypePalette.color(partnerTypes.first ?? "normal") }

    var body: some View {
        VStack(spacing: 6) {
            arena
            commandBar
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Arena

    private var arena: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: run == nil || runSettled)) { context in
            CaptureStage(
                wildPath: encounter?.spriteLocalPath,
                wildColor: wildColor,
                aura: isLegendary ? PokeColors.lilac : (encounter?.isShiny == true ? Color.yellow : nil),
                partnerPath: partnerPath,
                partnerColor: partnerColor,
                art: BattleScenery.wildArt(forType: encounter?.types.first),
                partnerReaction: spottedReaction,
                partnerMood: partnerMood,
                ball: ball,
                choreography: run,
                elapsed: elapsed(at: context.date),
                reduceMotion: reduceMotion
            ) { size in
                wildCard
                    .frame(width: 210)
                    .position(x: 116, y: 30)
                ballsCard
                    .position(x: size.width - 70, y: size.height - 20)
            }
        }
        .pokeStage()
    }

    private func elapsed(at date: Date) -> Double {
        guard let run else { return 0 }
        return runSettled ? run.total : date.timeIntervalSince(runStart)
    }

    /// The wild Pokémon's DS plate: name, types, NEW (or the ball if it's in your
    /// Pokédex), then the catch chance as a gold bar.
    private var wildCard: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                if isLegendary {
                    Image(systemName: "crown.fill").font(.system(size: 8)).foregroundStyle(Color(hex: 0xB07818))
                }
                Text(name).font(.poke(12)).dsText().lineLimit(1).minimumScaleFactor(0.7)
                if let level {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text("Lv").font(.poke(8))
                        Text("\(level)").font(.poke(11).monospacedDigit())
                    }
                    .dsText()
                    .fixedSize()
                    .help("It joins your Box at level \(level)")
                }
                if encounter?.isShiny == true {
                    ShinyStar().fill(Color(hex: 0xE8B020)).frame(width: 9, height: 9).help("Shiny!")
                }
                ForEach(encounter?.types ?? [], id: \.self) { TypeChip(type: $0, compact: true) }
                Spacer(minLength: 2)
                if isNewSpecies {
                    Text("NEW").font(.poke(8))
                        .padding(.horizontal, 4).padding(.vertical, 1)
                        .background(Capsule().fill(PokeGameColors.fight))
                        .foregroundStyle(.white)
                } else {
                    PokeballView(size: 10).help("Already registered in your Pokédex")
                }
            }
            HStack(spacing: 4) {
                Text("CATCH").font(.poke(8)).foregroundStyle(Color(hex: 0xB07818))
                DSMeter(fraction: probability, color: Color(hex: 0xF0B828)).frame(height: 6)
                Text("\(chancePercent)%").font(.poke(8.5).monospacedDigit()).dsText()
            }
        }
        .padding(.leading, 9).padding(.trailing, 15).padding(.vertical, 6)
        .dsPlate(pointsRight: true)
    }

    private var ballsCard: some View {
        HStack(spacing: 3) {
            ForEach(0..<maxAttempts, id: \.self) { index in
                PokeballView(size: 11, style: ball).opacity(index < attemptsLeft ? 1 : 0.2)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .dsPlate()
        .help("\(attemptsLeft) \(ball.displayName)s left")
    }

    // MARK: Commands

    private var message: String {
        switch phase {
        case .ready:
            if masterBall { return "The legendary \(name) appeared before the new Champion! Use your Master Ball!" }
            let base = isLegendary ? "The legendary \(name) appeared!" : "A wild \(name) appeared!"
            let intro = note.map { "\(base) (\($0))" } ?? base
            return queuedCount > 1 ? "\(intro) (\(queuedCount - 1) more waiting)" : "\(intro) What will you do?"
        case .throwing: return ball.throwLine
        case .wobbling: return "…"
        case .caught: return "Gotcha! \(name) was caught!"
        case .breakingOut, .brokeFree: return CaptureChoreography.breakFreeLine(shakes: run?.shakes ?? 0)
        case .fled: return "The wild \(name) fled!"
        }
    }

    private var commandBar: some View {
        HStack(spacing: 8) {
            PokeDialogBox(text: message, light: true)
            if phase == .ready || phase == .brokeFree {
                VStack(spacing: 4) {
                    HStack(spacing: 4) {
                        Button(action: throwBall) {
                            HStack(spacing: 5) {
                                PokeballView(size: 12, style: ball)
                                Text(masterBall ? "MASTER BALL" : "BALL")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.game(masterBall ? Color(hex: 0x7E22CE) : PokeGameColors.fight, compact: true))
                        if !masterBall {
                            Button(action: onRun) {
                                Text("RUN").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.game(PokeGameColors.run, compact: true))
                            .help("Run away — skips this Pokémon for good")
                        }
                    }
                    HStack(spacing: 4) {
                        Button(action: onLater) {
                            Text("LATER").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.gameSecondary(compact: true))
                        if queuedCount > 1 {
                            Button(action: onRunAll) {
                                Text("RUN ALL").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.gameSecondary(compact: true))
                            .help("Run from every waiting wild Pokémon")
                        }
                    }
                }
                .frame(width: 170)
            }
        }
        .frame(height: 52)
    }

    // MARK: Flow

    private func throwBall() {
        guard phase == .ready || phase == .brokeFree, attemptsLeft > 0 else { return }
        attempts += 1
        let caught = Double.random(in: 0..<1) < probability
        let outcome: CaptureChoreography.Outcome = caught ? .caught : (attempts >= maxAttempts ? .fled : .brokeFree)
        let plan = CaptureChoreography(outcome: outcome, shakes: wobbles(caught))

        if reduceMotion {
            // No flight, no rocking: cross-fade to how the throw ends.
            withAnimation(.easeInOut(duration: 0.25)) {
                run = plan
                runSettled = true
            }
            Task {
                switch outcome {
                case .caught:
                    phase = .caught
                    try? await Task.sleep(for: .milliseconds(700))
                    await onCaught()
                case .fled:
                    phase = .fled
                    try? await Task.sleep(for: .milliseconds(900))
                    onFled()
                case .brokeFree:
                    phase = .brokeFree
                }
            }
            return
        }

        let start = Date()
        runStart = start
        runSettled = false
        run = plan
        phase = .throwing
        Task {
            func until(_ mark: Double) async {
                let wait = start.addingTimeInterval(mark).timeIntervalSinceNow
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            }
            await until(plan.shakesStart)
            phase = .wobbling
            await until(plan.resolveTime)
            switch outcome {
            case .caught:
                phase = .caught
                await until(plan.total)
                runSettled = true
                try? await Task.sleep(for: .milliseconds(450))
                await onCaught()
            case .brokeFree:
                phase = .breakingOut
                await until(plan.total)
                runSettled = true
                phase = .brokeFree
            case .fled:
                phase = .breakingOut
                await until(plan.fleeStart)
                phase = .fled
                await until(plan.total)
                runSettled = true
                try? await Task.sleep(for: .milliseconds(500))
                onFled()
            }
        }
    }
}
