//
//  PokeDockViews.swift
//  PokeNotch
//
//  The PokéDock bar (Finder, pinned apps, open apps, widgets, Pokétch, Trash)
//  in the games' window style, and the panels that open above it.
//

import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Entries

enum DockEntry: Identifiable, Equatable {
    case finder
    case app(String, pinned: Bool)
    case separator(String)
    case widget(PoketchApp)
    case catalog
    case trash

    var id: String {
        switch self {
        case .finder: "finder"
        case let .app(path, _): "app:" + path
        case let .separator(name): "sep:" + name
        case let .widget(app): "widget:" + app.rawValue
        case .catalog: "catalog"
        case .trash: "trash"
        }
    }

    func units(_ widgets: DockWidgetWidth = .wide) -> Double {
        switch self {
        case .separator: 0.2
        case let .widget(app): DockLayout.units(for: app, width: widgets)
        default: 1
        }
    }

    /// Separators are 10 points wide: a thin line in a grabbable strip (drag to resize).
    func baseWidth(icon: CGFloat, widgets: DockWidgetWidth = .wide) -> CGFloat {
        switch self {
        case .separator: 10
        default: icon * CGFloat(units(widgets))
        }
    }

    /// How it takes the pointer.
    var kind: DockBarPlan.Kind {
        switch self {
        case .separator: .separator
        case .widget: .tile
        case .finder, .app, .catalog, .trash: .icon
        }
    }

    var name: String {
        switch self {
        case .finder: "Finder"
        case let .app(path, _): DockActions.name(path)
        case .separator: ""
        case let .widget(app): app.title
        case .catalog: "Pokétch"
        case .trash: "Trash"
        }
    }

    var appPath: String? {
        switch self {
        case .finder: DockLayout.finderPath
        case let .app(path, _): path
        default: nil
        }
    }
}

// MARK: - Bar

/// The bar. Its layout is worked out once; following the pointer only moves and scales
/// what's already drawn (see DockMotion): laying everything out again on each move cost
/// half a processor core.
struct PokeDockBarRoot: View {
    let controller: PokeDockController
    @ObservedObject var state: PokeDockState
    @ObservedObject var bar: PokeDockBarState
    @ObservedObject var hub: PoketchHub
    @ObservedObject var running: DockRunningApps
    @EnvironmentObject private var game: GameStore

    static let spacing: CGFloat = 6
    static let hPad: CGFloat = 9
    /// Room under the icons, where the open mark sits.
    static let bottomPad: CGFloat = 10

    private var entries: [DockEntry] {
        let prefs = hub.state.dock
        let pinned = prefs.pinned ?? []
        var list: [DockEntry] = [.finder] + pinned.map { .app($0, pinned: true) }
        if prefs.showRunning {
            let pinnedSet = Set(pinned + [DockLayout.finderPath])
            let open = running.apps.filter { !pinnedSet.contains($0.path) }
            if !open.isEmpty {
                list.append(.separator("open"))
                list += open.map { .app($0.path, pinned: false) }
            }
        }
        list.append(.separator("widgets"))
        list += prefs.widgetApps.map { .widget($0) }
        list.append(.catalog)
        list.append(.separator("trash"))
        list.append(.trash)
        return list
    }

    var body: some View {
        GeometryReader { geo in
            let items = entries
            let prefs = hub.state.dock
            let units = items.reduce(0) { $0 + $1.units(prefs.widgetWidth) }
            let icon = CGFloat(DockLayout.fittedIcon(preferred: state.liveIconSize ?? prefs.iconSize, units: units,
                                                     gaps: items.count - 1, spacing: Self.spacing, available: geo.size.width - 120))
            let base = items.map { $0.baseWidth(icon: icon, widgets: prefs.widgetWidth) }
            let plan = DockBarPlan(slots: zip(items, base).map { DockBarPlan.Slot(id: $0.id, width: Double($1), kind: $0.kind) },
                                   icon: Double(icon), hover: prefs.hover, spacing: Self.spacing, padding: Self.hPad,
                                   size: geo.size, barHeight: PokeDockController.barHeight(icon: icon))
            let motion = bar.motion

            ZStack(alignment: .bottom) {
                // The look: Liquid Glass by default, like the macOS Dock (see DockLook).
                DockBackdrop(extraWidth: motion.extraWidth, restWidth: plan.restWidth, height: plan.barHeight, look: prefs.look,
                             partner: prefs.look.usesPartner ? game.activePokemon()?.typeColor ?? PokeUI.red : PokeUI.red,
                             bar: bar, hub: hub, controller: controller)
                    .frame(width: geo.size.width, height: plan.barHeight)
                HStack(alignment: .bottom, spacing: Self.spacing) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, entry in
                        slot(entry, prefs: prefs, icon: icon, width: base[i], motion: motion.slot(entry.id))
                    }
                }
                .padding(.bottom, Self.bottomPad)
                DockHoverTag(name: motion.tag.name, motion: motion.tag, items: items, openID: openID)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
                    .allowsHitTesting(false)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
            .offset(y: bar.revealed ? 0 : plan.barHeight + 30)
            // Hidden, nothing in it moves: the Pokéwalker would walk for nobody.
            .environment(\.loopsPaused, !bar.revealed)
            .onChange(of: plan, initial: true) { _, plan in
                bar.setPlan(plan)
                if abs(bar.effectiveIcon - plan.icon) > 0.5 { bar.effectiveIcon = plan.icon }
            }
        }
    }

    /// The widget whose panel is open on this screen.
    private var openID: String? {
        guard case let .app(app) = state.popover, state.popoverDisplay == bar.displayID else { return nil }
        return DockEntry.widget(app).id
    }

    private func slot(_ entry: DockEntry, prefs: DockPrefs, icon: CGFloat, width: CGFloat, motion: DockSlotMotion) -> some View {
        DockSlot(entry: entry, icon: icon, width: width, hover: prefs.hover,
                 isTargeted: bar.dropTarget == entry.id, isOpen: entry.id == openID,
                 launchAnimation: prefs.launchAnimation, tiles: prefs.look.tiles, look: motion.look,
                 state: state, bar: bar, hub: hub, running: running, controller: controller)
            .equatable()
            .modifier(DockSlotScale(scale: motion.scale))
            .overlay(alignment: .bottom) {
                if let path = entry.appPath {
                    DockRunningMark(path: path, style: prefs.indicator, icon: icon, running: running)
                }
            }
            .modifier(DockSlotShift(shift: motion.shift))
    }
}

private struct DockSlotScale: ViewModifier {
    @ObservedObject var scale: DockValue
    func body(content: Content) -> some View { content.scaleEffect(scale.value, anchor: .bottom) }
}

private struct DockSlotShift: ViewModifier {
    @ObservedObject var shift: DockValue
    func body(content: Content) -> some View { content.offset(x: shift.value) }
}

/// The bar itself, as wide as what's on it: its look, and the area that takes drops and
/// right-clicks between the icons.
private struct DockBackdrop: View {
    @ObservedObject var extraWidth: DockValue
    let restWidth: CGFloat
    let height: CGFloat
    let look: DockLook
    let partner: Color
    let bar: PokeDockBarState
    let hub: PoketchHub
    let controller: PokeDockController

    var body: some View {
        let width = restWidth + extraWidth.value
        ZStack {
            DockBarSurface(look: look, partner: partner, width: width, height: height)
            DockBarArea(bar: bar, hub: hub, controller: controller)
                .equatable()
                .frame(width: width, height: height)
        }
    }
}

/// The name over whatever the pointer is on.
private struct DockHoverTag: View {
    @ObservedObject var name: DockTagMotion.Name
    let motion: DockTagMotion
    let items: [DockEntry]
    let openID: String?

    var body: some View {
        if let id = name.id, id != openID, let item = items.first(where: { $0.id == id }) {
            DockNameTag(name: item.name)
                .modifier(DockTagPlace(x: motion.x, top: motion.top))
        }
    }
}

private struct DockTagPlace: ViewModifier {
    @ObservedObject var x: DockValue
    @ObservedObject var top: DockValue
    func body(content: Content) -> some View {
        content.offset(x: x.value, y: -(PokeDockBarRoot.bottomPad + top.value + 5))
    }
}

/// Sizes and settings, on the bar itself and on its separators.
private struct DockSizeMenu: View {
    let bar: PokeDockBarState
    let hub: PoketchHub
    let controller: PokeDockController

    var body: some View {
        Button("Bigger") { controller.resize(by: 1) }
        Button("Smaller") { controller.resize(by: -1) }
        Menu("Widget Width") {
            ForEach(DockWidgetWidth.allCases, id: \.self) { w in
                Button(w.title.capitalized) { hub.updateDock { $0.widgetWidth = w } }
            }
        }
        Divider()
        Button("Dock Settings…") { controller.open(.settings, anchorX: nil, on: bar) }
    }
}

/// The bar's own area: takes drops and right-clicks between the icons.
private struct DockBarArea: View, Equatable {
    let bar: PokeDockBarState
    let hub: PoketchHub
    let controller: PokeDockController

    static func == (a: Self, b: Self) -> Bool { a.bar === b.bar && a.controller === b.controller }

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .onDrop(of: [.fileURL, .plainText], delegate: DockDropDelegate(entry: .separator("bar"), controller: controller, bar: bar))
            .contextMenu { DockSizeMenu(bar: bar, hub: hub, controller: controller) }
    }
}

/// One thing in the bar, at its resting size. It's drawn again only when something it
/// shows changes; the bar moves and scales it from outside.
private struct DockSlot: View, Equatable {
    let entry: DockEntry
    let icon: CGFloat
    let width: CGFloat
    let hover: DockHover
    let isTargeted: Bool
    let isOpen: Bool
    let launchAnimation: DockLaunchAnimation
    let tiles: DockTileStyle
    @ObservedObject var look: DockSlotLook
    let state: PokeDockState
    let bar: PokeDockBarState
    let hub: PoketchHub
    let running: DockRunningApps
    let controller: PokeDockController

    static func == (a: Self, b: Self) -> Bool {
        a.entry == b.entry && a.icon == b.icon && a.width == b.width && a.hover == b.hover
            && a.isTargeted == b.isTargeted && a.isOpen == b.isOpen
            && a.launchAnimation == b.launchAnimation && a.tiles == b.tiles && a.look === b.look
            && a.bar === b.bar && a.controller === b.controller
    }

    var body: some View {
        let drop = DockDropDelegate(entry: entry, controller: controller, bar: bar)
        // While it's magnified, it's drawn bigger and scaled back, so it stays sharp.
        let zoom = look.isZoomed ? CGFloat(hover.maxScale) : 1
        switch entry {
        case .separator:
            DockSeparator(width: width, icon: icon, state: state, bar: bar, hub: hub, controller: controller)
        case .finder, .app:
            DockAppItem(entry: entry, path: entry.appPath ?? "", icon: icon, zoom: zoom, isTargeted: isTargeted,
                        launchAnimation: launchAnimation, running: running, controller: controller)
                .onDrop(of: [.fileURL, .plainText], delegate: drop)
        case let .widget(app):
            DockWidgetItem(app: app, icon: icon, width: width, isHovered: look.isHovered, isOpen: isOpen,
                           isTargeted: isTargeted, tiles: tiles, hub: hub, bar: bar, controller: controller)
                .onDrop(of: [.fileURL, .plainText], delegate: drop)
        case .catalog:
            DockSymbolItem(name: "Pokétch", icon: icon, zoom: zoom, isTargeted: isTargeted) {
                PoketchDeviceIcon()
            } action: {
                controller.open(.catalog, anchorX: bar.anchor(entry.id), on: bar)
            }
            .contextMenu {
                Button("Widgets…") { controller.open(.catalog, anchorX: bar.anchor(entry.id), on: bar) }
                Button("Dock Settings…") { controller.open(.settings, anchorX: bar.anchor(entry.id), on: bar) }
                Divider()
                DockSizeMenu(bar: bar, hub: hub, controller: controller)
            }
            .onDrop(of: [.fileURL, .plainText], delegate: drop)
        case .trash:
            DockSymbolItem(name: "Trash", icon: icon, zoom: zoom, isTargeted: isTargeted) {
                Image(nsImage: NSImage(named: NSImage.trashEmptyName) ?? NSImage()).resizable().interpolation(.high)
            } action: {
                DockActions.openTrash()
            }
            .contextMenu {
                Button("Open") { DockActions.openTrash() }
                Divider()
                Button("Empty Trash…") { DockActions.emptyTrash() }
            }
            .onDrop(of: [.fileURL, .plainText], delegate: drop)
        }
    }
}

/// Like the macOS Dock's divider: drag it up or down to resize the dock.
private struct DockSeparator: View {
    let width: CGFloat
    let icon: CGFloat
    let state: PokeDockState
    let bar: PokeDockBarState
    let hub: PoketchHub
    let controller: PokeDockController
    /// The size when the drag began.
    @State private var dragStart: Double?

    var body: some View {
        Rectangle().fill(Color.white.opacity(0.28))
            .frame(width: 1.5, height: icon * 0.72)
            .padding(.bottom, icon * 0.14)
            .frame(width: width, height: icon)
            .contentShape(Rectangle())
            .onHover { inside in
                if inside { NSCursor.resizeUpDown.set() } else { NSCursor.arrow.set() }
            }
            .gesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .global)
                    .onChanged { value in
                        let prefs = hub.state.dock
                        if dragStart == nil {
                            // Start from what's on screen (the dock may be shrunk to fit).
                            dragStart = min(prefs.iconSize, bar.effectiveIcon)
                            bar.isResizing = true
                        }
                        state.liveIconSize = DockLayout.resized(from: dragStart ?? prefs.iconSize,
                                                                dragUp: -Double(value.translation.height))
                    }
                    .onEnded { _ in
                        dragStart = nil
                        controller.commitLiveSize()
                        NSCursor.arrow.set()
                    }
            )
            .contextMenu { DockSizeMenu(bar: bar, hub: hub, controller: controller) }
            .help("Drag up or down to resize the dock")
    }
}

extension View {
    /// Drawn `zoom` times bigger than `icon` and scaled back down to it.
    fileprivate func dockDrawn(icon: CGFloat, zoom: CGFloat) -> some View {
        frame(width: icon * zoom, height: icon * zoom)
            .scaleEffect(1 / zoom, anchor: .bottom)
            .frame(width: icon, height: icon, alignment: .bottom)
    }
}

// MARK: - Items

/// The name tag over a hovered item (a small game window).
private struct DockNameTag: View {
    let name: String

    var body: some View {
        Text(name)
            .font(.poke(10.5)).foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, 9).frame(height: 21)
            .glassEffect(.regular.tint(Color.black.opacity(0.45)), in: Capsule())
            .fixedSize()
            .allowsHitTesting(false)
    }
}

/// An app (or Finder): its icon, launch animation, menu, drag.
private struct DockAppItem: View {
    let entry: DockEntry
    let path: String
    let icon: CGFloat
    let zoom: CGFloat
    let isTargeted: Bool
    let launchAnimation: DockLaunchAnimation
    @ObservedObject var running: DockRunningApps
    let controller: PokeDockController

    private var isPinned: Bool {
        if case .app(_, let pinned) = entry { return pinned }
        return true
    }

    var body: some View {
        let isRunning = path == DockLayout.finderPath || running.isRunning(path)
        Button {
            controller.closePopover()
            DockActions.open(path, modifiers: NSEvent.modifierFlags, running: running)
        } label: {
            launchAnimated(
                Image(nsImage: DockActions.icon(path)).resizable().interpolation(.high)
                    .dockDrawn(icon: icon, zoom: zoom)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay {
            if isTargeted {
                RoundedRectangle(cornerRadius: icon * 0.22).strokeBorder(PokeUI.gold, lineWidth: 2).allowsHitTesting(false)
            }
        }
        .onDrag { NSItemProvider(object: ("pokedock-app:" + path) as NSString) }
        .contextMenu { menu(isRunning: isRunning) }
        .accessibilityLabel(entry.name)
    }

    @ViewBuilder
    private func launchAnimated<V: View>(_ view: V) -> some View {
        if running.launching[path] != nil {
            LoopingPhase(period: 0.6, curve: .linear) { p in
                let wave = sin(p * 2 * .pi)
                view
                    .offset(y: launchAnimation == .bounce ? -abs(sin(p * .pi)) * icon * 0.38 : 0)
                    .scaleEffect(launchAnimation == .pulse ? 1 + 0.09 * wave : 1, anchor: .bottom)
                    .rotationEffect(.degrees(launchAnimation == .shake ? sin(p * 4 * .pi) * 7 : 0), anchor: .bottom)
            }
        } else {
            view
        }
    }

    @ViewBuilder
    private func menu(isRunning: Bool) -> some View {
        if path != DockLayout.finderPath {
            if isPinned {
                Button("Remove from Dock") { controller.hub.unpin(path) }
                Button("Move Left") { controller.hub.nudgePinned(path, by: -1) }
                Button("Move Right") { controller.hub.nudgePinned(path, by: 1) }
            } else {
                Button("Keep in Dock") { controller.hub.pin(path) }
            }
            Divider()
        }
        Button("Show in Finder") { DockActions.reveal(path) }
        if isRunning {
            Button("Hide") { DockActions.hide(path, running: running) }
            Button("Hide Others") { DockActions.hideOthers(than: path) }
            if path != DockLayout.finderPath {
                Divider()
                Button("Quit") { DockActions.quit(path, running: running) }
                Button("Force Quit…") { DockActions.forceQuit(path, running: running) }
            }
        }
    }
}

/// The mark under an app that's open (it doesn't grow with the icon).
private struct DockRunningMark: View {
    let path: String
    let style: DockIndicator
    let icon: CGFloat
    @ObservedObject var running: DockRunningApps

    var body: some View {
        if path == DockLayout.finderPath || running.isRunning(path) {
            let ball = CGFloat(DockLayout.ballSize(icon: Double(icon)))
            DockOpenMark(style: style, active: running.isActive(path), ball: ball)
                // The ball sits in the middle of the room under the icon.
                .offset(y: style == .pokeBall ? (PokeDockBarRoot.bottomPad + ball) / 2 : 8)
        }
    }
}

/// The open-app mark under an icon: a tiny Poké Ball, a dot or a dash.
private struct DockOpenMark: View {
    let style: DockIndicator
    let active: Bool
    let ball: CGFloat

    var body: some View {
        Group {
            switch style {
            case .pokeBall: DockBallMark(size: ball)
            case .dot: Circle().fill(active ? PokeUI.text : PokeUI.dim).frame(width: 4, height: 4)
            case .dash: Capsule().fill(active ? PokeUI.text : PokeUI.dim).frame(width: 10, height: 3)
            }
        }
        .opacity(active || style == .pokeBall ? 1 : 0.8)
        .allowsHitTesting(false)
    }
}

/// A Poké Ball a few points wide: no outline and no button, which would cover it at
/// this size.
private struct DockBallMark: View {
    let size: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            PokeUI.red
            PokeUI.frame
        }
        .overlay(PokeUI.ink.frame(height: 0.5))
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

/// Pokétch and Trash: a drawn or system icon that magnifies like an app.
private struct DockSymbolItem<Icon: View>: View {
    let name: String
    let icon: CGFloat
    let zoom: CGFloat
    let isTargeted: Bool
    @ViewBuilder var image: Icon
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            image
                .dockDrawn(icon: icon, zoom: zoom)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay {
            if isTargeted {
                RoundedRectangle(cornerRadius: icon * 0.22).strokeBorder(PokeUI.gold, lineWidth: 2).allowsHitTesting(false)
            }
        }
        .accessibilityLabel(name)
    }
}

/// The Pokétch's own icon: a small handheld with a Poké Ball on its screen.
struct PoketchDeviceIcon: View {
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                RoundedRectangle(cornerRadius: s * 0.22).fill(Color(hex: 0xB8432F))
                RoundedRectangle(cornerRadius: s * 0.22).strokeBorder(PokeUI.ink.opacity(0.8), lineWidth: max(1, s * 0.04))
                RoundedRectangle(cornerRadius: s * 0.1).fill(Color(hex: 0x1C2A24))
                    .frame(width: s * 0.66, height: s * 0.56)
                    .overlay(RoundedRectangle(cornerRadius: s * 0.1).strokeBorder(PokeUI.ink, lineWidth: max(1, s * 0.03)))
                    .offset(y: -s * 0.06)
                PokeBallMark(filled: true, size: s * 0.34).offset(y: -s * 0.06)
                Capsule().fill(PokeUI.ink.opacity(0.5)).frame(width: s * 0.3, height: s * 0.05).offset(y: s * 0.32)
            }
            .frame(width: s, height: s)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// A widget: its live Pokétch tile, drawn at the base size and scaled to the dock.
private struct DockWidgetItem: View {
    let app: PoketchApp
    let icon: CGFloat
    let width: CGFloat
    let isHovered: Bool
    let isOpen: Bool
    let isTargeted: Bool
    let tiles: DockTileStyle
    @ObservedObject var hub: PoketchHub
    let bar: PokeDockBarState
    let controller: PokeDockController

    var body: some View {
        Group {
            if app == .radio {
                // The music tile has its own buttons (play, next…): no outer button.
                tile
            } else {
                Button { open() } label: { tile }
                    .buttonStyle(.plain)
            }
        }
        .onDrag { NSItemProvider(object: ("pokedock-widget:" + app.rawValue) as NSString) }
        .contextMenu {
            Button("Open \(app.title)") { open() }
            Button("Move Left") { hub.nudgeDockWidget(app, by: -1) }
            Button("Move Right") { hub.nudgeDockWidget(app, by: 1) }
            Divider()
            Button("Remove from Dock") { hub.toggleDockWidget(app) }
            Button("Widgets…") { controller.open(.catalog, anchorX: anchorX, on: bar) }
        }
        .accessibilityLabel(app.title)
    }
}

extension DockWidgetItem {
    /// Where it is right now (the bar spreads under the pointer).
    fileprivate var anchorX: CGFloat? { bar.anchor(DockEntry.widget(app).id) }

    fileprivate func open() { controller.open(.app(app), anchorX: anchorX, on: bar) }

    /// The tile drawn at the base size and scaled to the dock's icon size.
    fileprivate var tile: some View {
        let base = CGFloat(DockLayout.tileBase)
        let k = icon / base
        return Group {
            switch app {
            case .walker: DockPetTile(hub: hub)
            case .radio: DockMusicTile(onOpen: open)
            default: PoketchTile(app: app, hub: hub)
            }
        }
        .frame(width: width / k, height: base)
        .modifier(DockTileBackground(style: tiles, highlighted: isHovered || isTargeted, open: isOpen))
        .scaleEffect(k, anchor: .bottomLeading)
        .frame(width: width, height: icon, alignment: .bottomLeading)
        .contentShape(Rectangle())
    }
}

/// The Pokéwalker tile: the same little route as its panel, in miniature.
private struct DockPetTile: View {
    @ObservedObject var hub: PoketchHub
    @EnvironmentObject private var game: GameStore

    var body: some View {
        let walker = hub.state.walkerID.flatMap { id in game.teamMembers().first { $0.uuid == id } } ?? game.activePokemon()
        let pace = WalkerPace.from(cpu: hub.system.cpu)
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                RouteScene(leader: walker, pace: pace, spriteSize: min(30, geo.size.height * 0.6), scenery: false)
                HStack(spacing: 3) {
                    Circle().fill(walker?.typeColor ?? PokeUI.green).frame(width: 4, height: 4)
                    Text(walker?.displayName.uppercased() ?? "PARTNER").font(.poke(7)).foregroundStyle(PokeUI.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Spacer(minLength: 2)
                    if geo.size.width > 70 {
                        Text(pace == .sitting ? "REST" : (pace == .walking ? "WALK" : "RUN"))
                            .font(.poke(6.5)).foregroundStyle(pace == .running ? PokeUI.gold : PokeUI.dim)
                    }
                }
                .padding(.horizontal, 5).padding(.top, 4)
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Drag & drop

private struct DockDropDelegate: DropDelegate {
    let entry: DockEntry
    let controller: PokeDockController
    let bar: PokeDockBarState

    func validateDrop(info: DropInfo) -> Bool {
        info.hasItemsConforming(to: [.fileURL, .plainText])
    }

    func dropEntered(info: DropInfo) {
        bar.dropTarget = entry.id
    }

    func dropExited(info: DropInfo) {
        if bar.dropTarget == entry.id { bar.dropTarget = nil }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: info.hasItemsConforming(to: [.fileURL]) ? .copy : .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        bar.dropTarget = nil
        let entry = entry
        let controller = controller
        let files = info.itemProviders(for: [.fileURL])
        if !files.isEmpty {
            DockDropLoader.urls(from: files) { urls in controller.handleFileDrop(urls, on: entry) }
            return true
        }
        if let provider = info.itemProviders(for: [.plainText]).first {
            _ = provider.loadObject(ofClass: NSString.self) { object, _ in
                guard let token = object as? String else { return }
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { controller.handleInternalDrop(token, on: entry) }
                }
            }
            return true
        }
        return false
    }
}

private enum DockDropLoader {
    static func urls(from providers: [NSItemProvider], completion: @escaping @MainActor ([URL]) -> Void) {
        let group = DispatchGroup()
        let lock = NSLock()
        var urls: [URL] = []
        for provider in providers {
            group.enter()
            _ = provider.loadObject(ofClass: NSURL.self) { object, _ in
                if let url = object as? URL ?? (object as? NSURL).map({ $0 as URL }), url.isFileURL {
                    lock.lock()
                    urls.append(url)
                    lock.unlock()
                }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            MainActor.assumeIsolated { completion(urls) }
        }
    }
}

extension PokeDockController {
    /// Something from the dock itself was dropped on `entry` (reorder, or onto the Trash to remove).
    func handleInternalDrop(_ token: String, on entry: DockEntry) {
        if token.hasPrefix("pokedock-app:") {
            let path = String(token.dropFirst("pokedock-app:".count))
            switch entry {
            case .trash: hub.unpin(path)
            case let .app(target, pinned: true) where target != path: hub.pin(path, before: target)
            case .finder: hub.pin(path, before: hub.pinnedApps.first)
            case .app(_, pinned: false): break
            default: if !hub.pinnedApps.contains(path) { hub.pin(path) }
            }
        } else if token.hasPrefix("pokedock-widget:"),
                  let app = PoketchApp(rawValue: String(token.dropFirst("pokedock-widget:".count))) {
            switch entry {
            case .trash: if hub.isInDock(app) { hub.toggleDockWidget(app) }
            case let .widget(target) where target != app: hub.moveDockWidget(app, before: target)
            case .catalog: hub.moveDockWidget(app, before: nil)
            default: break
            }
        }
    }

    /// Files from Finder (or anywhere) were dropped on `entry`.
    func handleFileDrop(_ urls: [URL], on entry: DockEntry) {
        guard !urls.isEmpty else { return }
        let apps = urls.filter { $0.pathExtension == "app" }
        switch entry {
        case .trash:
            DockActions.trash(urls)
        case let .app(path, pinned):
            if apps.count == urls.count {
                for app in apps { hub.pin(app.path, before: pinned ? path : nil) }
            } else {
                DockActions.open(urls, with: path, running: running)
            }
        case .finder:
            if apps.count == urls.count {
                for app in apps { hub.pin(app.path, before: hub.pinnedApps.first) }
            } else {
                NSWorkspace.shared.activateFileViewerSelecting(urls)
            }
        case .widget(.itemStorage):
            hub.addToStorage(urls)
        case .widget(.linkTrade):
            hub.trade(urls)
        default:
            if !apps.isEmpty {
                for app in apps { hub.pin(app.path) }
            } else if hub.isInDock(.itemStorage) {
                hub.addToStorage(urls)
            }
        }
    }
}

// MARK: - Panels above the bar

struct PokeDockPopoverRoot: View {
    let kind: PokeDockState.Popover
    let controller: PokeDockController
    @ObservedObject var state: PokeDockState
    let bar: PokeDockBarState
    @ObservedObject var hub: PoketchHub

    var body: some View {
        VStack(spacing: 6) {
            switch kind {
            case let .app(app):
                header(app)
                PoketchAppScreen(app: app, hub: hub)
            case .catalog:
                PoketchView(hub: hub, onSettings: { controller.open(.settings, anchorX: state.anchorX) })
            case .settings:
                DockSettingsView(controller: controller, hub: hub, state: state, bar: bar)
            case .welcome:
                DockWelcomeView(controller: controller, hub: hub)
            }
        }
        .padding(12)
        .frame(width: PokeDockController.popoverSize.width, height: PokeDockController.popoverSize.height, alignment: .top)
        .poketchCard(fill: PokeUI.panel.opacity(0.97), radius: 14, highlighted: true)
    }

    private func header(_ app: PoketchApp) -> some View {
        HStack(spacing: 8) {
            Text(app.title.uppercased()).font(.poke(12.5)).foregroundStyle(PokeUI.text).pokeTextShadow()
                .lineLimit(1).fixedSize()
            Text(hub.message ?? app.flavor)
                .font(.poke(9)).foregroundStyle(hub.message == nil ? PokeUI.dim : PokeUI.gold)
                .lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 0)
            Button("Pokétch") { controller.open(.catalog, anchorX: state.anchorX) }
                .buttonStyle(PokeMiniButtonStyle())
            Button { controller.closePopover() } label: {
                Image(systemName: "xmark").font(.system(size: 8, weight: .bold))
            }
            .buttonStyle(PokeMiniButtonStyle())
            .accessibilityLabel("Close")
        }
        .frame(height: 22)
    }
}

/// The dock's settings, in the game's style (PrimoDock's Appearance + General).
struct DockSettingsView: View {
    let controller: PokeDockController
    @ObservedObject var hub: PoketchHub
    @ObservedObject var state: PokeDockState
    @ObservedObject var bar: PokeDockBarState
    enum Page: Hashable { case look, dock }
    @State private var page: Page

    init(controller: PokeDockController, hub: PoketchHub, state: PokeDockState, bar: PokeDockBarState, page: Page = .look) {
        self.controller = controller
        self.hub = hub
        self.state = state
        self.bar = bar
        _page = State(initialValue: page)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("POKÉDOCK").font(.poke(12.5)).foregroundStyle(PokeUI.text).pokeTextShadow()
                PokeTabBar(items: [.init(id: Page.look, title: "Look"), .init(id: Page.dock, title: "Dock")],
                           selection: $page, size: 11)
                Spacer()
                Button("Widgets") { controller.open(.catalog, anchorX: controller.state.anchorX) }
                    .buttonStyle(PokeMiniButtonStyle())
                Button { controller.closePopover() } label: {
                    Image(systemName: "xmark").font(.system(size: 8, weight: .bold))
                }
                .buttonStyle(PokeMiniButtonStyle())
                .accessibilityLabel("Close")
            }
            .frame(height: 22)
            if page == .look {
                DockLookSettings(hub: hub)
            } else {
                dockPage
            }
            Spacer(minLength: 0)
        }
    }

    private var dockPage: some View {
        let d = hub.state.dock
        return HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 7) {
                    SectionLabel(text: "Behavior")
                    row("SIZE") { DockSizeControl(controller: controller, state: state, hub: hub) }
                    row("WIDGETS") {
                        PoketchCycler(values: DockWidgetWidth.allCases, selection: bind(\.widgetWidth), label: { $0.title }, width: 110)
                    }
                    if bar.effectiveIcon + 1 < (state.liveIconSize ?? d.iconSize) {
                        Text("Your screen is full: showing at \(Int(bar.effectiveIcon)). Narrow widgets or fewer apps let it grow.")
                            .font(.poke(8)).foregroundStyle(PokeUI.gold).fixedSize(horizontal: false, vertical: true)
                    }
                    row("HOVER") {
                        PoketchCycler(values: DockHover.allCases, selection: bind(\.hover), label: { $0.title }, width: 110)
                    }
                    row("OPENING") {
                        PoketchCycler(values: DockLaunchAnimation.allCases, selection: bind(\.launchAnimation), label: { $0.title }, width: 110)
                    }
                    row("OPEN MARK") {
                        PoketchCycler(values: DockIndicator.allCases, selection: bind(\.indicator), label: { $0.title }, width: 110)
                    }
                    row("AUTO-HIDE") {
                        PoketchCycler(values: [false, true], selection: bind(\.autoHide), label: { $0 ? "ON" : "OFF" }, width: 110)
                    }
                    row("OPEN APPS") {
                        PoketchCycler(values: [true, false], selection: bind(\.showRunning), label: { $0 ? "SHOW" : "HIDE" }, width: 110)
                    }
                }
                .frame(width: 250)
                VStack(alignment: .leading, spacing: 7) {
                    SectionLabel(text: "Screens")
                    PoketchCycler(values: DockScreens.allCases, selection: bind(\.screens), label: { $0.title }, width: 170)
                    Text(d.screens.detail)
                        .font(.poke(8.5)).foregroundStyle(PokeUI.dim).fixedSize(horizontal: false, vertical: true)
                    SectionLabel(text: "macOS Dock")
                    HStack(spacing: 6) {
                        ForEach(MacDockMode.allCases, id: \.self) { mode in
                            if mode == d.macDock {
                                Button(mode.title) { controller.setMacDock(mode) }.buttonStyle(.game(PokeGameColors.run, compact: true))
                            } else {
                                Button(mode.title) { controller.setMacDock(mode) }.buttonStyle(.gameSecondary(compact: true))
                            }
                        }
                    }
                    Text(d.macDock.detail + " Quitting PokeNotch puts it back as it was.")
                        .font(.poke(8.5)).foregroundStyle(PokeUI.dim).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Button("Copy macOS Dock apps") { controller.reimportMacDockApps() }.buttonStyle(PokeMiniButtonStyle())
                        Button("Turn PokéDock off") { controller.setEnabled(false) }.buttonStyle(PokeMiniButtonStyle())
                    }
                    Text("Turn it back on from the PokeNotch icon in the menu bar.")
                        .font(.poke(8)).foregroundStyle(PokeUI.dim)
                }
            }
    }

    private func row<C: View>(_ label: String, @ViewBuilder _ control: () -> C) -> some View {
        HStack {
            Text(label).font(.poke(9)).foregroundStyle(PokeUI.dim)
            Spacer()
            control()
        }
    }

    private func bind<T>(_ key: WritableKeyPath<DockPrefs, T>) -> Binding<T> {
        Binding(get: { hub.state.dock[keyPath: key] }, set: { v in hub.updateDock { $0[keyPath: key] = v } })
    }
}

/// First run: what to do with the macOS Dock (nothing changes until you pick).
struct DockWelcomeView: View {
    let controller: PokeDockController
    @ObservedObject var hub: PoketchHub
    @State private var choice: MacDockMode = .hidden

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack {
                Spacer(minLength: 0)
                PoketchPartner(size: 70)
                Spacer(minLength: 0)
            }
            .frame(width: 110)
            .frame(maxHeight: .infinity)
            .gamePanel(tint: PokeUI.red)
            VStack(alignment: .leading, spacing: 8) {
                Text("WELCOME TO THE POKÉDOCK!").font(.poke(14)).foregroundStyle(PokeUI.text).pokeTextShadow()
                Text("Your apps, the open ones and the Pokétch widgets now live in this dock. Drag apps in to keep them, drag them onto the Trash to remove them, right-click for more.")
                    .font(.poke(9.5)).foregroundStyle(PokeUI.dim).fixedSize(horizontal: false, vertical: true)
                SectionLabel(text: "And the macOS Dock?")
                HStack(spacing: 6) {
                    ForEach(MacDockMode.allCases, id: \.self) { mode in
                        if mode == choice {
                            Button(mode.title) { choice = mode }.buttonStyle(.game(PokeGameColors.run, compact: true))
                        } else {
                            Button(mode.title) { choice = mode }.buttonStyle(.gameSecondary(compact: true))
                        }
                    }
                }
                Text(choice.detail + " Quitting PokeNotch always puts it back as it was.")
                    .font(.poke(8.5)).foregroundStyle(PokeUI.dim).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                HStack {
                    Button("Later") { controller.closePopover() }
                        .buttonStyle(PokeMiniButtonStyle())
                    Spacer()
                    Button("Let's go!") {
                        controller.setMacDock(choice)
                        controller.closePopover()
                    }
                    .buttonStyle(.game(PokeGameColors.fight, compact: true))
                }
            }
        }
    }
}

/// − [slider] + for the dock's size; the dock resizes live behind the panel.
struct DockSizeControl: View {
    let controller: PokeDockController
    @ObservedObject var state: PokeDockState
    @ObservedObject var hub: PoketchHub

    var body: some View {
        let size = state.liveIconSize ?? hub.state.dock.iconSize
        let range = DockLayout.maxIcon - DockLayout.minIcon
        HStack(spacing: 4) {
            Button { controller.resize(by: -1) } label: { Image(systemName: "minus").font(.system(size: 7, weight: .heavy)) }
                .buttonStyle(PokeMiniButtonStyle())
                .accessibilityLabel("Smaller")
            GeometryReader { geo in
                let fraction = (size - DockLayout.minIcon) / range
                ZStack(alignment: .leading) {
                    GameBar(fraction: fraction, colors: [PokeUI.blue], height: 5)
                    Circle().fill(PokeUI.frame)
                        .overlay(Circle().strokeBorder(PokeUI.ink, lineWidth: 1.5))
                        .frame(width: 12, height: 12)
                        .offset(x: CGFloat(fraction) * (geo.size.width - 12))
                }
                .frame(height: geo.size.height)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let f = min(1, max(0, Double(value.location.x / max(1, geo.size.width))))
                        state.liveIconSize = DockLayout.clampIcon(DockLayout.minIcon + f * range)
                    }
                    .onEnded { _ in controller.commitLiveSize() })
            }
            .frame(width: 62, height: 18)
            Button { controller.resize(by: 1) } label: { Image(systemName: "plus").font(.system(size: 7, weight: .heavy)) }
                .buttonStyle(PokeMiniButtonStyle())
                .accessibilityLabel("Bigger")
            Text("\(Int(size))").font(.poke(9.5)).foregroundStyle(PokeUI.text).frame(width: 24, alignment: .trailing)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Dock size")
    }
}
