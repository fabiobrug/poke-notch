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

    /// Icons magnify; tiles and separators don't.
    var isIcon: Bool {
        switch self {
        case .finder, .app, .catalog, .trash: true
        case .separator, .widget: false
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

private struct DockIconKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct DockBarFrameKey: PreferenceKey {
    static let defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}

// MARK: - Bar

struct PokeDockBarRoot: View {
    let controller: PokeDockController
    @ObservedObject var state: PokeDockState
    @ObservedObject var bar: PokeDockBarState
    @ObservedObject var hub: PoketchHub
    @ObservedObject var running: DockRunningApps
    @EnvironmentObject private var game: GameStore
    /// The size when a separator drag began.
    @State private var dragStart: Double?

    static let spacing: CGFloat = 6
    static let hPad: CGFloat = 9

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
            let spacing = Self.spacing
            let widgets = prefs.widgetWidth
            let units = items.reduce(0) { $0 + $1.units(widgets) }
            let icon = CGFloat(DockLayout.fittedIcon(preferred: state.liveIconSize ?? prefs.iconSize, units: units,
                                                     gaps: items.count - 1, spacing: spacing, available: geo.size.width - 120))
            let base = items.map { $0.baseWidth(icon: icon, widgets: widgets) }
            let baseTotal = base.reduce(0, +) + spacing * CGFloat(max(0, items.count - 1))
            let leading = (geo.size.width - baseTotal) / 2
            let centers = DockLayout.centers(widths: base.map(Double.init), spacing: spacing, leading: leading)
            let hover = bar.hoverX
            let hovered = hoveredIndex(items: items, centers: centers, base: base, hover: hover)
            let scales: [CGFloat] = items.indices.map { i in
                guard items[i].isIcon, let hover else { return 1 }
                switch prefs.hover {
                case .magnify: return CGFloat(DockLayout.magnification(distance: Double(hover) - centers[i], icon: Double(icon)))
                case .scale: return i == hovered ? 1.22 : 1
                case .none: return 1
                }
            }
            let widths: [CGFloat] = items.indices.map { i in
                prefs.hover == .magnify && items[i].isIcon ? base[i] * scales[i] : base[i]
            }
            let total = widths.reduce(0, +) + spacing * CGFloat(max(0, items.count - 1)) + Self.hPad * 2
            let start = (geo.size.width - total) / 2 + Self.hPad
            let rendered = DockLayout.centers(widths: widths.map(Double.init), spacing: spacing, leading: start)
            let barHeight = PokeDockController.barHeight(icon: icon)

            ZStack(alignment: .bottom) {
                // The look: Liquid Glass by default, like the macOS Dock (see DockLook).
                DockBarSurface(look: prefs.look, partner: prefs.look.usesPartner ? game.activePokemon()?.typeColor ?? PokeUI.red : PokeUI.red,
                               width: total, height: barHeight)
                Color.clear
                    .frame(width: total, height: barHeight)
                    .contentShape(Rectangle())
                    .background(GeometryReader { g in
                        Color.clear.preference(key: DockBarFrameKey.self, value: g.frame(in: .named("dockRoot")))
                    })
                    .onDrop(of: [.fileURL, .plainText], delegate: DockDropDelegate(entry: .separator("bar"), controller: controller, bar: bar))
                    .contextMenu { sizeMenu }
                HStack(alignment: .bottom, spacing: spacing) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, entry in
                        item(entry, prefs: prefs, icon: icon, scale: scales[i], width: widths[i],
                             anchorX: CGFloat(rendered[i]), isHovered: i == hovered)
                    }
                }
                .padding(.bottom, 10)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
            .offset(y: bar.revealed ? 0 : barHeight + 30)
            // Hidden, nothing in it moves: the Pokéwalker would walk for nobody.
            .environment(\.loopsPaused, !bar.revealed)
            .preference(key: DockIconKey.self, value: icon)
        }
        .coordinateSpace(name: "dockRoot")
        .onPreferenceChange(DockIconKey.self) { icon in
            MainActor.assumeIsolated { if abs(bar.effectiveIcon - Double(icon)) > 0.5 { bar.effectiveIcon = Double(icon) } }
        }
        .onPreferenceChange(DockBarFrameKey.self) { frame in
            MainActor.assumeIsolated { bar.barFrame = frame }
        }
    }

    @ViewBuilder
    private var sizeMenu: some View {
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

    private func hoveredIndex(items: [DockEntry], centers: [Double], base: [CGFloat], hover: CGFloat?) -> Int? {
        guard let hover else { return nil }
        let x = Double(hover)
        guard let i = items.indices.min(by: { abs(centers[$0] - x) < abs(centers[$1] - x) }),
              abs(centers[i] - x) <= Double(base[i]) / 2 + Double(Self.spacing) else { return nil }
        if case .separator = items[i] { return nil }
        return i
    }

    @ViewBuilder
    private func item(_ entry: DockEntry, prefs: DockPrefs, icon: CGFloat, scale: CGFloat, width: CGFloat, anchorX: CGFloat, isHovered: Bool) -> some View {
        let drop = DockDropDelegate(entry: entry, controller: controller, bar: bar)
        let targeted = bar.dropTarget == entry.id
        switch entry {
        case .separator:
            // Like the macOS Dock's divider: drag it up or down to resize the dock.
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
                .contextMenu { sizeMenu }
                .help("Drag up or down to resize the dock")
        case .finder, .app:
            DockAppItem(entry: entry, path: entry.appPath ?? "", icon: icon, scale: scale, width: width,
                        isHovered: isHovered, isTargeted: targeted, hover: prefs.hover,
                        launchAnimation: prefs.launchAnimation, indicator: prefs.indicator,
                        running: running, controller: controller)
                .onDrop(of: [.fileURL, .plainText], delegate: drop)
        case let .widget(app):
            DockWidgetItem(app: app, icon: icon, width: width, anchorX: anchorX, isHovered: isHovered,
                           isOpen: state.popover == .app(app) && state.popoverDisplay == bar.displayID, isTargeted: targeted, tiles: prefs.look.tiles,
                           hub: hub, bar: bar, controller: controller)
                .onDrop(of: [.fileURL, .plainText], delegate: drop)
        case .catalog:
            DockSymbolItem(name: "Pokétch", icon: icon, scale: scale, width: width, isHovered: isHovered,
                           isTargeted: targeted, hoverMode: prefs.hover) {
                PoketchDeviceIcon()
            } action: {
                controller.open(.catalog, anchorX: anchorX, on: bar)
            }
            .contextMenu {
                Button("Widgets…") { controller.open(.catalog, anchorX: anchorX, on: bar) }
                Button("Dock Settings…") { controller.open(.settings, anchorX: anchorX, on: bar) }
                Divider()
                sizeMenu
            }
            .onDrop(of: [.fileURL, .plainText], delegate: drop)
        case .trash:
            DockSymbolItem(name: "Trash", icon: icon, scale: scale, width: width, isHovered: isHovered,
                           isTargeted: targeted, hoverMode: prefs.hover) {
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

/// An app (or Finder): its icon, the running indicator, launch animation, menu, drag.
private struct DockAppItem: View {
    let entry: DockEntry
    let path: String
    let icon: CGFloat
    let scale: CGFloat
    let width: CGFloat
    let isHovered: Bool
    let isTargeted: Bool
    // Only what it draws with: the whole settings would make every icon redraw.
    let hover: DockHover
    let launchAnimation: DockLaunchAnimation
    let indicator: DockIndicator
    @ObservedObject var running: DockRunningApps
    let controller: PokeDockController

    private var isPinned: Bool {
        if case .app(_, let pinned) = entry { return pinned }
        return true
    }

    var body: some View {
        let size = icon * (hover == .magnify ? scale : 1)
        let isRunning = path == DockLayout.finderPath || running.isRunning(path)
        Button {
            controller.closePopover()
            DockActions.open(path, modifiers: NSEvent.modifierFlags, running: running)
        } label: {
            launchAnimated(
                Image(nsImage: DockActions.icon(path)).resizable().interpolation(.high)
                    .frame(width: size, height: size)
                    .scaleEffect(hover == .scale && isHovered ? 1.22 : 1, anchor: .bottom)
            )
            .frame(width: width, height: size, alignment: .bottom)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) {
            if isRunning {
                DockOpenMark(style: indicator, active: running.isActive(path)).offset(y: 8)
            }
        }
        .overlay(alignment: .top) {
            if isHovered { DockNameTag(name: entry.name).offset(y: -(hover == .scale ? size * 0.22 : 0) - 26) }
        }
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

/// The open-app mark under an icon: a tiny Poké Ball, a dot or a dash.
private struct DockOpenMark: View {
    let style: DockIndicator
    let active: Bool

    var body: some View {
        Group {
            switch style {
            case .pokeBall: PokeBallMark(filled: true, size: 6)
            case .dot: Circle().fill(active ? PokeUI.text : PokeUI.dim).frame(width: 4, height: 4)
            case .dash: Capsule().fill(active ? PokeUI.text : PokeUI.dim).frame(width: 10, height: 3)
            }
        }
        .opacity(active || style == .pokeBall ? 1 : 0.8)
        .allowsHitTesting(false)
    }
}

/// Pokétch and Trash: a drawn or system icon that magnifies like an app.
private struct DockSymbolItem<Icon: View>: View {
    let name: String
    let icon: CGFloat
    let scale: CGFloat
    let width: CGFloat
    let isHovered: Bool
    let isTargeted: Bool
    let hoverMode: DockHover
    @ViewBuilder var image: Icon
    let action: () -> Void

    var body: some View {
        let size = icon * (hoverMode == .magnify ? scale : 1)
        Button(action: action) {
            image
                .frame(width: size, height: size)
                .scaleEffect(hoverMode == .scale && isHovered ? 1.22 : 1, anchor: .bottom)
                .frame(width: width, height: size, alignment: .bottom)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .top) {
            if isHovered { DockNameTag(name: name).offset(y: -(hoverMode == .scale ? size * 0.22 : 0) - 26) }
        }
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
    let anchorX: CGFloat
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
        .overlay(alignment: .top) {
            if isHovered && !isOpen { DockNameTag(name: app.title).offset(y: -26) }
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
