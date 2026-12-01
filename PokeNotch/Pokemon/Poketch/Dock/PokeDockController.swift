//
//  PokeDockController.swift
//  PokeNotch
//
//  Owns the PokéDock's two windows: the bar at the bottom of the screen and the
//  panel that opens above a widget (its Pokétch app). The bar window is wider
//  and taller than the bar itself (room for magnified icons and name tags), so a
//  60 Hz pointer poll decides when it takes clicks; everywhere else clicks fall
//  through to the apps underneath. The same poll drives magnification and the
//  dock's own auto-hide.
//

import AppKit
import Combine
import SwiftUI

@MainActor
final class PokeDockState: ObservableObject {
    enum Popover: Equatable {
        case app(PoketchApp)
        case catalog
        case settings
        case welcome
    }

    @Published var popover: Popover?
    /// Pointer x in the bar window (nil = not over the bar): drives magnification.
    @Published var hoverX: CGFloat?
    /// Auto-hide: whether the bar is up.
    @Published var revealed = true
    /// Where a drag is hovering (entry id), for drop highlights.
    @Published var dropTarget: String?
    /// Icon size while you drag a separator or the size slider (saved when you let go).
    @Published var liveIconSize: Double?
    /// The size actually drawn (smaller than the setting when the screen is full).
    @Published var effectiveIcon: Double = 48
    /// A separator drag is in progress: keep taking the pointer even off the bar.
    var isResizing = false
    /// The bar's frame in the window (from SwiftUI), for hit-testing.
    var barFrame: CGRect = .zero
    /// The x (window points) the popover points at.
    var anchorX: CGFloat = 0
}

/// A borderless panel that never activates PokeNotch (the app you're in keeps focus).
final class PokeDockPanel: NSPanel {
    var allowsKey = false
    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }
}

final class PokeDockHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class PokeDockController: NSObject {
    private(set) static weak var shared: PokeDockController?

    let hub: PoketchHub
    let game: GameStore
    let calendar: CalendarService
    let nowPlaying: NowPlayingService
    let running = DockRunningApps()
    let state = PokeDockState()

    private var bar: PokeDockPanel?
    private var popover: PokeDockPanel?
    private var pollTimer: Timer?
    private var refreshTimer: Timer?
    private var globalClicks: Any?
    private var localEvents: Any?
    private var cancellables: Set<AnyCancellable> = []
    private var lastNearBar = Date()
    private var started = false

    static let popoverSize = CGSize(width: 584, height: 286)

    init(hub: PoketchHub, game: GameStore, calendar: CalendarService, nowPlaying: NowPlayingService) {
        self.hub = hub
        self.game = game
        self.calendar = calendar
        self.nowPlaying = nowPlaying
        super.init()
    }

    private var prefs: DockPrefs { hub.state.dock }

    // MARK: Lifecycle

    func start() {
        guard !started else { return }
        started = true
        Self.shared = self
        if prefs.pinned == nil {
            let imported = MacDockControl.pinnedApps()
            hub.updateDock { $0.pinned = imported }
        }
        // Like PrimoDock: the dock's auto-hide starts out matching the macOS Dock's.
        if prefs.onboarded && !prefs.autoHideFollowed {
            let original = prefs.macDockOriginal?.autohide ?? MacDockControl.snapshot().autohide
            hub.updateDock { d in
                d.autoHide = original
                d.autoHideFollowed = true
            }
        }
        if prefs.enabled && prefs.onboarded && prefs.macDock != .unchanged {
            hub.updateDock { d in
                let mode = d.macDock
                MacDockControl.apply(mode, prefs: &d)
            }
        }
        // `@Published` sends on willSet: hop to the next turn so `prefs` (read from
        // the hub) is already the new value. Without it "Show PokéDock" off kept the
        // bar, and every dock setting applied one change late.
        hub.$state
            .map(\.dock)
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.applyPrefs() }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.layoutBar() }
            .store(in: &cancellables)
        state.$popover
            .removeDuplicates()
            .sink { [weak self] popover in self?.showPopover(popover) }
            .store(in: &cancellables)
        applyPrefs()
        if prefs.enabled && !prefs.onboarded {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                MainActor.assumeIsolated { self?.open(.welcome, anchorX: nil) }
            }
        }
    }

    /// Quitting puts the macOS Dock back exactly as it was (re-applied next launch).
    func stop() {
        hub.updateDock { MacDockControl.restore(prefs: &$0) }
        tearDown()
    }

    private func applyPrefs() {
        if prefs.enabled {
            if bar == nil { buildBar() }
            // Auto-hiding, it may also live over full-screen apps (like the Dock);
            // always shown, it stays out of them.
            // `.transient`: Mission Control hides it (the macOS Dock shows there on
            // its own, so two docks would stack).
            bar?.collectionBehavior = prefs.autoHide
                ? [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
                : [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenNone]
            layoutBar()
            if !prefs.autoHide { state.revealed = true }
        } else {
            tearDown()
        }
    }

    private func tearDown() {
        state.popover = nil
        pollTimer?.invalidate()
        pollTimer = nil
        refreshTimer?.invalidate()
        refreshTimer = nil
        if bar != nil { hub.disappear() }
        bar?.orderOut(nil)
        bar = nil
        popover?.orderOut(nil)
        popover = nil
        removeMonitors()
    }

    // MARK: Bar window

    private var screen: NSScreen? { NSScreen.screens.first }

    private func buildBar() {
        let panel = makePanel(level: NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow))))
        panel.ignoresMouseEvents = true
        let root = PokeDockBarRoot(controller: self, state: state, hub: hub, running: running)
            .environmentObject(game)
            .environmentObject(calendar)
            .environmentObject(nowPlaying)
        let host = PokeDockHostingView(rootView: root)
        panel.contentView = host
        bar = panel
        hub.appear()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.hub.refresh(self?.hub.dockWidgets ?? []) }
        }
        hub.refresh(hub.dockWidgets)
        installMonitors()
        panel.orderFrontRegardless()
    }

    private func makePanel(level: NSWindow.Level) -> PokeDockPanel {
        let panel = PokeDockPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                  backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        // `isFloatingPanel` resets the level to .floating, so set the level after it.
        panel.isFloatingPanel = true
        panel.level = level
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        // On every desktop, never over full-screen apps, and out of the way in Mission Control.
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenNone]
        return panel
    }

    /// Bar height for the chosen icon size (icon + indicator room + padding).
    static func barHeight(icon: CGFloat) -> CGFloat { icon + 16 }
    /// Room above the bar for magnified icons and the name tag.
    static func headroom(icon: CGFloat) -> CGFloat { icon * 0.62 + 34 }

    private func layoutBar() {
        guard let bar, let screen else { return }
        // Tall enough for the biggest size, so resizing live never clips the bar.
        let icon = CGFloat(DockLayout.maxIcon)
        let height = Self.barHeight(icon: icon) + Self.headroom(icon: icon) + 10
        // `visibleFrame` starts above the macOS Dock when it's shown, so the bars never overlap.
        let bottom = screen.visibleFrame.minY + 4
        bar.setFrame(NSRect(x: screen.frame.minX, y: bottom, width: screen.frame.width, height: height), display: true)
        if popover?.isVisible == true { positionPopover() }
    }

    // MARK: Pointer poll (hit-testing, magnification, auto-hide)

    private func poll() {
        guard let bar else { return }
        if state.isResizing {
            if bar.ignoresMouseEvents { bar.ignoresMouseEvents = false }
            if state.hoverX != nil { state.hoverX = nil }
            lastNearBar = Date()
            return
        }
        let mouse = NSEvent.mouseLocation
        let window = bar.frame
        let f = state.barFrame
        let barRect = NSRect(x: window.minX + f.minX, y: window.minY + (window.height - f.maxY), width: f.width, height: f.height)
        let icon = CGFloat(prefs.iconSize)
        let hovering = state.hoverX != nil
        // While magnified, the icons reach above the bar: keep taking the pointer there.
        let hitRect = hovering ? NSRect(x: barRect.minX - 20, y: barRect.minY, width: barRect.width + 40,
                                        height: barRect.height + Self.headroom(icon: icon) - 24) : barRect
        let inside = state.revealed && f.width > 0 && hitRect.contains(mouse)
        if bar.ignoresMouseEvents == inside { bar.ignoresMouseEvents = !inside }
        let x: CGFloat? = inside ? mouse.x - window.minX : nil
        if x != state.hoverX {
            if let x, let old = state.hoverX, abs(x - old) < 0.5 {} else { state.hoverX = x }
        }

        guard prefs.autoHide else { return }
        let near = inside || (state.revealed && barRect.insetBy(dx: -30, dy: -30).contains(mouse))
        if near || state.popover != nil { lastNearBar = Date() }
        if !state.revealed, let screen, mouse.y <= screen.frame.minY + 3,
           mouse.x >= barRect.minX - 60, mouse.x <= barRect.maxX + 60 {
            withAnimation(.easeOut(duration: 0.2)) { state.revealed = true }
            lastNearBar = Date()
        } else if state.revealed, Date().timeIntervalSince(lastNearBar) > 0.8 {
            withAnimation(.easeIn(duration: 0.2)) { state.revealed = false }
        }
    }

    // MARK: Popover

    /// Opens (or toggles) the panel above the bar. `anchorX` = window x it points at.
    func open(_ popover: PokeDockState.Popover, anchorX: CGFloat?) {
        if state.popover == popover {
            state.popover = nil
            return
        }
        state.anchorX = anchorX ?? (bar.map { $0.frame.width / 2 } ?? 0)
        state.popover = popover
    }

    func closePopover() { state.popover = nil }

    /// Outside clicks close panels like a popover, except the first-run card
    /// (it waits for your choice about the macOS Dock).
    private func closeOnOutsideClick() {
        guard state.popover != .welcome else { return }
        closePopover()
    }

    private func showPopover(_ kind: PokeDockState.Popover?) {
        guard let kind else {
            popover?.orderOut(nil)
            return
        }
        let panel = popover ?? makePanel(level: .popUpMenu)
        panel.allowsKey = true
        let root = PokeDockPopoverRoot(kind: kind, controller: self, state: state, hub: hub)
            .environmentObject(game)
            .environmentObject(calendar)
            .environmentObject(nowPlaying)
        panel.contentView = PokeDockHostingView(rootView: root)
        popover = panel
        positionPopover()
        panel.orderFrontRegardless()
        if case .app(let app) = kind { hub.refresh([app], force: true) }
    }

    private func positionPopover() {
        guard let popover, let bar, let screen else { return }
        let size = Self.popoverSize
        let f = state.barFrame
        // Before the bar reported its frame, assume it sits at the window's bottom.
        let barHeight = f.height > 0 ? f.height : Self.barHeight(icon: CGFloat(prefs.iconSize))
        let barTop = f.height > 0 ? bar.frame.minY + (bar.frame.height - f.minY) : bar.frame.minY + barHeight
        var x = bar.frame.minX + state.anchorX - size.width / 2
        x = min(max(x, screen.visibleFrame.minX + 8), screen.visibleFrame.maxX - size.width - 8)
        popover.setFrame(NSRect(x: x, y: barTop + 8, width: size.width, height: size.height), display: true)
    }

    // MARK: Event monitors (close the panel like a popover)

    private func installMonitors() {
        globalClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.closeOnOutsideClick() }
        }
        localEvents = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            let window = event.window
            let isEscape = event.type == .keyDown && event.keyCode == 53
            let isKey = event.type == .keyDown
            let swallow = MainActor.assumeIsolated { () -> Bool in
                guard let self, self.state.popover != nil else { return false }
                if isKey {
                    guard isEscape, window === self.popover else { return false }
                    self.closePopover()
                    return true
                }
                // Clicks in the panel or on the bar are handled there; anywhere else closes it.
                if window !== self.popover && window !== self.bar { self.closeOnOutsideClick() }
                return false
            }
            return swallow ? nil : event
        }
    }

    private func removeMonitors() {
        if let globalClicks { NSEvent.removeMonitor(globalClicks) }
        if let localEvents { NSEvent.removeMonitor(localEvents) }
        globalClicks = nil
        localEvents = nil
    }

    // MARK: Status menu

    func addMenuItems(to menu: NSMenu) {
        let show = NSMenuItem(title: "Show PokéDock", action: #selector(toggleDock(_:)), keyEquivalent: "")
        show.target = self
        show.state = prefs.enabled ? .on : .off
        menu.addItem(show)
        // Not "…Settings…": macOS adds a gear to such titles, which pushed this whole
        // section of the menu out of line with the rest.
        let settings = NSMenuItem(title: "Customize PokéDock…", action: #selector(openSettings), keyEquivalent: "")
        settings.target = self
        settings.isEnabled = prefs.enabled
        menu.addItem(settings)
        if prefs.macDockOriginal != nil {
            let restore = NSMenuItem(title: "Restore macOS Dock", action: #selector(restoreMacDock), keyEquivalent: "")
            restore.target = self
            menu.addItem(restore)
        }
    }

    @objc private func toggleDock(_ sender: NSMenuItem) {
        setEnabled(!prefs.enabled)
        sender.state = prefs.enabled ? .on : .off
    }

    @objc private func openSettings() {
        open(.settings, anchorX: nil)
    }

    @objc private func restoreMacDock() {
        setMacDock(.unchanged)
    }

    // MARK: Settings actions

    func setEnabled(_ on: Bool) {
        hub.updateDock { d in
            d.enabled = on
            if on {
                let mode = d.macDock
                if d.onboarded && mode != .unchanged { MacDockControl.apply(mode, prefs: &d) }
            } else {
                MacDockControl.restore(prefs: &d)
            }
        }
    }

    func setMacDock(_ mode: MacDockMode) {
        let before = prefs.macDockOriginal?.autohide ?? MacDockControl.snapshot().autohide
        hub.updateDock { d in
            d.macDock = mode
            d.onboarded = true
            if !d.autoHideFollowed {
                d.autoHide = before
                d.autoHideFollowed = true
            }
            MacDockControl.apply(mode, prefs: &d)
        }
        // The macOS Dock's space changes: settle the bar once the Dock restarted.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            MainActor.assumeIsolated { self?.layoutBar() }
        }
    }

    // MARK: Size

    /// Bigger (+) / smaller (−) in 8-point steps.
    func resize(by steps: Int) {
        hub.updateDock { $0.iconSize = DockLayout.stepped($0.iconSize, by: steps) }
    }

    /// Saves the size you dragged to.
    func commitLiveSize() {
        state.isResizing = false
        guard let live = state.liveIconSize else { return }
        hub.updateDock { $0.iconSize = DockLayout.clampIcon(live) }
        state.liveIconSize = nil
    }

    func reimportMacDockApps() {
        let imported = MacDockControl.pinnedApps()
        guard !imported.isEmpty else { return }
        hub.updateDock { $0.pinned = imported }
        hub.message = "Copied \(imported.count) apps from the macOS Dock."
    }
}
