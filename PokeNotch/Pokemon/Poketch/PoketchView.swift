//
//  PoketchView.swift
//  PokeNotch
//
//  The Pokétch catalog, opened from the PokéDock: your partner beside every app
//  as a live tile (paged, ◀ ▶). Tap a tile to open its app; "Edit" chooses which
//  apps sit in the dock as widgets.
//

import SwiftUI

struct PoketchView: View {
    @EnvironmentObject private var game: GameStore
    @ObservedObject var hub: PoketchHub
    @State private var page = 0
    @State private var open: PoketchApp?
    @State private var editing = false
    /// Opens the dock's settings (shown as a header button when set).
    var onSettings: (() -> Void)?

    /// Grid geometry: 7 units per row (wide tiles take 2), 4 rows per page.
    static let unitsPerRow = 7
    static let rowsPerPage = 4
    static let rowHeight: CGFloat = 52
    static let spacing: CGFloat = 4

    init(hub: PoketchHub? = nil, initialApp: PoketchApp? = nil, editing: Bool = false, page: Int = 0,
         onSettings: (() -> Void)? = nil) {
        self.hub = hub ?? .shared
        _open = State(initialValue: initialApp)
        _editing = State(initialValue: editing)
        _page = State(initialValue: page)
        self.onSettings = onSettings
    }

    private var pages: [[[PoketchApp]]] {
        PoketchLayout.pages(PoketchApp.defaultOrder, unitsPerRow: Self.unitsPerRow, rowsPerPage: Self.rowsPerPage)
    }

    var body: some View {
        VStack(spacing: 6) {
            header
            Group {
                if let open {
                    PoketchAppScreen(app: open, hub: hub)
                        .id(open)
                        .transition(.opacity)
                } else {
                    HStack(alignment: .top, spacing: 8) {
                        PoketchPartnerColumn(hub: hub)
                            .frame(width: 64)
                        grid
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .onAppear {
            hub.appear()
            hub.refresh(PoketchApp.defaultOrder)
        }
        .onDisappear { hub.disappear() }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            if let app = open {
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { open = nil }
                } label: {
                    HStack(spacing: 4) {
                        PokeArrow(color: PokeUI.frame, size: 7).scaleEffect(x: -1)
                        Text("POKÉTCH")
                    }
                }
                .buttonStyle(PokeMiniButtonStyle())
                .accessibilityLabel("Back to the Pokétch")
                Text(app.title.uppercased()).font(.poke(12.5)).foregroundStyle(PokeUI.text).pokeTextShadow()
                    .lineLimit(1).fixedSize()
                Text(hub.message ?? app.flavor)
                    .font(.poke(9)).foregroundStyle(hub.message == nil ? PokeUI.dim : PokeUI.gold)
                    .lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 0)
            } else {
                PokePagePlate(title: editing ? "EDIT" : "POKÉTCH",
                              detail: pages.count > 1 ? "\(min(page, pages.count - 1) + 1)/\(pages.count)" : nil,
                              accent: PokeUI.red, width: 132,
                              onPrevious: { flip(-1) }, onNext: { flip(1) })
                Text(editing ? "Tap an app to put it in the dock or take it out."
                             : (hub.message ?? "Open any app, or tap Edit to pick the dock's widgets."))
                    .font(.poke(9)).foregroundStyle(hub.message == nil || editing ? PokeUI.dim : PokeUI.gold)
                    .lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 0)
                if let onSettings, !editing {
                    Button("Dock", action: onSettings).buttonStyle(PokeMiniButtonStyle())
                }
                Button(editing ? "Done" : "Edit") {
                    withAnimation(.easeOut(duration: 0.15)) { editing.toggle() }
                }
                .buttonStyle(PokeMiniButtonStyle())
            }
        }
        .frame(height: 22)
    }

    private func flip(_ delta: Int) {
        guard pages.count > 1 else { return }
        withAnimation(.easeOut(duration: 0.15)) {
            page = (min(page, pages.count - 1) + delta + pages.count) % pages.count
        }
    }

    // MARK: Grid

    private var grid: some View {
        let current = pages.isEmpty ? [] : pages[min(page, pages.count - 1)]
        return GeometryReader { geo in
            let unit = (geo.size.width - Self.spacing * CGFloat(Self.unitsPerRow - 1)) / CGFloat(Self.unitsPerRow)
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(current.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: Self.spacing) {
                        ForEach(row) { app in
                            tile(app, width: unit * CGFloat(app.units) + Self.spacing * CGFloat(app.units - 1))
                        }
                    }
                }
            }
        }
        .frame(height: Self.rowHeight * CGFloat(Self.rowsPerPage) + 5 * CGFloat(Self.rowsPerPage - 1))
    }

    @ViewBuilder
    private func tile(_ app: PoketchApp, width: CGFloat) -> some View {
        if editing {
            PoketchEditTile(app: app, isOn: hub.isInDock(app),
                            onToggle: { hub.toggleDockWidget(app) }, onMove: { hub.nudgeDockWidget(app, by: $0) })
                .frame(width: width, height: Self.rowHeight)
        } else {
            Button {
                withAnimation(.easeOut(duration: 0.15)) { open = app }
                hub.refresh([app], force: false)
            } label: {
                PoketchTile(app: app, hub: hub)
                    .frame(width: width, height: Self.rowHeight)
            }
            .buttonStyle(PoketchTileButtonStyle())
            .accessibilityLabel(app.title)
        }
    }
}

// MARK: - Partner column

/// The partner beside the dock, keeping pace with the Mac like on the Pokéwalker.
private struct PoketchPartnerColumn: View {
    @EnvironmentObject private var game: GameStore
    @ObservedObject var hub: PoketchHub

    var body: some View {
        let mon = game.activePokemon()
        VStack(spacing: 3) {
            Spacer(minLength: 0)
            Button { game.pet() } label: {
                PoketchWalkingSprite(path: mon?.spriteLocalPath, types: mon?.types ?? [],
                                     pace: WalkerPace.from(cpu: hub.system.cpu), size: 46)
            }
            .buttonStyle(.plain)
            .help("Pet \(mon?.displayName ?? "your partner")")
            Text(mon?.displayName ?? "Partner")
                .font(.poke(9)).foregroundStyle(PokeUI.text).pokeTextShadow()
                .lineLimit(1).minimumScaleFactor(0.7)
            HStack(spacing: 2) {
                ForEach(0..<4, id: \.self) { i in
                    PokeBallMark(filled: i < min(4, hub.state.pomodoro.cyclesToday(now: Date())), size: 7)
                }
            }
            .help("Pomodoro focus blocks today")
            Spacer(minLength: 0)
        }
        .frame(maxHeight: PoketchView.rowHeight * CGFloat(PoketchView.rowsPerPage) + 15)
        .padding(.vertical, 2)
        .gamePanel(tint: mon?.typeColor ?? PokeUI.red)
    }
}

// MARK: - Tile chrome

private struct PoketchTileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TileBody(configuration: configuration)
    }

    private struct TileBody: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .poketchCard(fill: hovering || configuration.isPressed ? PokeUI.panelAlt : PokeUI.panel, radius: 7,
                             highlighted: hovering || configuration.isPressed)
                .overlay(alignment: .topLeading) {
                    if hovering { PokeArrow(size: 6).padding(.leading, 3).padding(.top, 5) }
                }
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
    }
}

private struct PoketchEditTile: View {
    let app: PoketchApp
    let isOn: Bool
    let onToggle: () -> Void
    let onMove: (Int) -> Void

    var body: some View {
        HStack(spacing: 2) {
            Button { onMove(-1) } label: { PokeArrow(color: PokeUI.frame, size: 6).scaleEffect(x: -1) }
                .buttonStyle(.plain).frame(width: 10, height: 30).contentShape(Rectangle())
                .accessibilityLabel("Move \(app.title) left in the dock")
            Button(action: onToggle) {
                VStack(spacing: 2) {
                    Text(app.title.uppercased()).font(.poke(8.5)).lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundStyle(isOn ? PokeUI.text : PokeUI.dim)
                    Text(isOn ? "IN DOCK" : "ADD").font(.poke(8))
                        .foregroundStyle(isOn ? PokeUI.green : PokeUI.dim)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(app.title), \(isOn ? "in the dock" : "not in the dock")")
            Button { onMove(1) } label: { PokeArrow(color: PokeUI.frame, size: 6) }
                .buttonStyle(.plain).frame(width: 10, height: 30).contentShape(Rectangle())
                .accessibilityLabel("Move \(app.title) right in the dock")
        }
        .padding(.horizontal, 3)
        .poketchCard(fill: PokeUI.panel, radius: 7, highlighted: isOn)
        .opacity(isOn ? 1 : 0.6)
    }
}

// MARK: - Shared pieces

extension View {
    /// The Pokétch's window: solid fill with a thin, quiet frame (lighter than the
    /// games' double white text-box frame, which reads as a thick white bar here).
    func poketchCard(fill: Color = PokeUI.panel, radius: CGFloat = 8, highlighted: Bool = false) -> some View {
        background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill))
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(PokeUI.frame.opacity(highlighted ? 0.5 : 0.18), lineWidth: 1))
    }
}

/// A tiny Poké Ball (filled = earned), for Pomodoro cycles and the like.
struct PokeBallMark: View {
    var filled: Bool
    var size: CGFloat = 8

    var body: some View {
        ZStack {
            Circle().fill(filled ? PokeUI.red : PokeUI.panelAlt)
            Rectangle().fill(filled ? PokeUI.frame : PokeUI.panel).frame(height: size / 2).offset(y: size / 4)
                .clipShape(Circle())
            Rectangle().fill(PokeUI.ink).frame(height: max(0.8, size * 0.12))
            Circle().fill(PokeUI.frame).frame(width: size * 0.32, height: size * 0.32)
                .overlay(Circle().strokeBorder(PokeUI.ink, lineWidth: max(0.6, size * 0.08)))
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(PokeUI.ink.opacity(0.9), lineWidth: max(0.6, size * 0.1)))
        .opacity(filled ? 1 : 0.55)
        .accessibilityHidden(true)
    }
}

/// A flat progress ring (timers): dark track, colored arc, no glow.
struct PoketchRing: View {
    var fraction: Double
    var color: Color = PokeUI.red
    var lineWidth: CGFloat = 4

    var body: some View {
        ZStack {
            Circle().stroke(PokeUI.ink.opacity(0.85), lineWidth: lineWidth + 2)
            Circle().stroke(PokeUI.frame.opacity(0.12), lineWidth: lineWidth)
            Circle().trim(from: 0, to: min(1, max(0, fraction)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                .rotationEffect(.degrees(-90))
        }
    }
}

/// A sprite that sits, walks or runs: the ground scrolls under it at the pace.
struct PoketchWalkingSprite: View {
    let path: String?
    var types: [String] = []
    var pace: WalkerPace
    var size: CGFloat = 46

    private var speed: Double {
        switch pace {
        case .sitting: 0
        case .walking: 1
        case .running: 2.6
        }
    }

    var body: some View {
        LoopingPhase(period: 1.2, curve: .linear, active: pace != .sitting) { phase in
            let step = sin(phase * 2 * .pi * (pace == .running ? 3 : 2))
            ZStack(alignment: .bottom) {
                // Ground dashes scrolling right → left.
                HStack(spacing: size * 0.18) {
                    ForEach(0..<6, id: \.self) { _ in
                        Rectangle().fill(PokeUI.frame.opacity(0.18)).frame(width: size * 0.12, height: 1.5)
                    }
                }
                .offset(x: -CGFloat(phase * speed).truncatingRemainder(dividingBy: 1) * size * 0.3)
                .frame(width: size * 1.2, alignment: .leading)
                .clipped()
                .offset(y: 1)
                BattlePlatform(color: TypePalette.color(types.first ?? "normal"), width: size * 0.95)
                    .offset(y: size * 0.05)
                SpriteImage(path: path, size: size * 1.15, grounded: true)
                    .scaleEffect(x: 1, y: pace == .sitting ? 0.93 : 1, anchor: .bottom)
                    .offset(y: pace == .sitting ? 0 : -abs(step) * size * (pace == .running ? 0.08 : 0.05))
                    .rotationEffect(.degrees(pace == .running ? step * 4 : 0), anchor: .bottom)
            }
            .frame(width: size * 1.2, height: size * 1.15, alignment: .bottom)
        }
        .allowsHitTesting(false)
    }
}

/// The partner standing on its platform (used by most app screens).
struct PoketchPartner: View {
    @EnvironmentObject private var game: GameStore
    var size: CGFloat = 52
    var idle = true

    var body: some View {
        let mon = game.activePokemon()
        PokemonStage(path: mon?.spriteLocalPath, types: mon?.types ?? [], size: size, idle: idle)
    }
}

/// Small key/value line in the game font ("CPU  42%").
struct PoketchStat: View {
    let label: String
    let value: String
    var color: Color = PokeUI.text

    var body: some View {
        HStack(spacing: 6) {
            Text(label.uppercased()).font(.poke(8.5)).foregroundStyle(PokeUI.dim)
            Spacer(minLength: 2)
            Text(value).font(.poke(10)).foregroundStyle(color).pokeTextShadow().lineLimit(1)
        }
    }
}

/// A plain text field dressed as a game window.
struct PoketchField: View {
    let prompt: String
    @Binding var text: String
    var onSubmit: () -> Void = {}

    var body: some View {
        TextField(prompt, text: $text)
            .textFieldStyle(.plain)
            .font(.poke(10.5))
            .foregroundStyle(PokeUI.text)
            .padding(.horizontal, 6)
            .frame(height: 20)
            .background(RoundedRectangle(cornerRadius: 3).fill(PokeUI.ink.opacity(0.6)))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(PokeUI.frame.opacity(0.3), lineWidth: 1))
            .onSubmit(onSubmit)
    }
}

/// ◀ value ▶ picker in the game style (no system pop-up menus in the notch).
struct PoketchCycler<Value: Equatable>: View {
    let values: [Value]
    @Binding var selection: Value
    let label: (Value) -> String
    var width: CGFloat = 90

    var body: some View {
        PokePagePlate(title: label(selection), accent: PokeUI.blue, width: width,
                      onPrevious: { step(-1) }, onNext: { step(1) })
    }

    private func step(_ delta: Int) {
        guard !values.isEmpty else { return }
        let i = values.firstIndex(of: selection) ?? 0
        selection = values[(i + delta + values.count) % values.count]
    }
}
