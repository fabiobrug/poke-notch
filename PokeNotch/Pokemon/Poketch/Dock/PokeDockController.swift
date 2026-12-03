//
//  PokeDockController.swift
//  PokeNotch
//
//  Owns the PokéDock's windows: a bar at the bottom of each screen that has the
//  dock (see DockScreens) and the one panel that opens above a widget (its Pokétch
//  app). A bar window is wider and taller than the bar itself (room for magnified
//  icons and name tags), so a 60 Hz pointer poll decides when it takes clicks;
//  everywhere else clicks fall through to the apps underneath. The same poll
//  drives magnification and the dock's own auto-hide.
//

import AppKit
import Combine
import SwiftUI

/// What every bar shares: the open panel and the size you're dragging to.
@MainActor
final class PokeDockState: ObservableObject {
    enum Popover: Equatable {
        case app(PoketchApp)
        case catalog
        case settings
        case welcome
    }

    @Published var popover: Popover?
    /// The screen whose bar the popover belongs to.
    @Published var popoverDisplay: CGDirectDisplayID?
    /// Icon size while you drag a separator or the size slider (saved when you let go).
    @Published var liveIconSize: Double?
    /// The x (window points) the popover points at.
    var anchorX: CGFloat = 0
}

/// One screen's bar.
@MainActor
final class PokeDockBarState: ObservableObject {
    /// The screen it's on.
    @Published var displayID: CGDirectDisplayID
    /// Pointer x in the bar window (nil = not over the bar): drives magnification.
    var hoverX: CGFloat? {
        didSet { if hoverX != oldValue { follow() } }
    }
    /// Auto-hide: whether the bar is up.
    @Published var revealed = true
    /// Where a drag is hovering (entry id), for drop highlights.
    @Published var dropTarget: String?
    /// The size actually drawn (smaller than the setting when the screen is full).
    @Published var effectiveIcon: Double = 48
    /// A separator drag is in progress: keep taking the pointer even off the bar.
    var isResizing = false
    /// The bar's frame in the window, for hit-testing.
    private(set) var barFrame: CGRect = .zero
    /// The views following the pointer.
    let motion = DockMotion()
    private var plan: DockBarPlan?
    private var pose: DockBarPlan.Pose?

    init(displayID: CGDirectDisplayID = 0) {
        self.displayID = displayID
    }

    /// What's on the bar changed (or its size, or the screen's).
    func setPlan(_ plan: DockBarPlan) {
        self.plan = plan
        follow()
    }

    /// Where something in the bar is now, for its panel to point at.
    func anchor(_ id: String) -> CGFloat? {
        guard let plan, let pose, let i = plan.slots.firstIndex(where: { $0.id == id }) else { return nil }
        return CGFloat(pose.centers[i])
    }

    private func follow() {
        guard let plan else { return }
        let pose = plan.pose(hoverX: hoverX.map(Double.init))
        self.pose = pose
        barFrame = CGRect(x: (plan.size.width - pose.width) / 2, y: plan.size.height - plan.barHeight,
                          width: pose.width, height: plan.barHeight)
        motion.show(pose, of: plan)
    }
}

extension NSScreen {
    fileprivate var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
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

    /// A bar window and what it knows about its screen.
    private final class Bar {
        let panel: PokeDockPanel
        let state: PokeDockBarState
        var screenFrame: CGRect = .zero
        var lastNear = Date()

        init(panel: PokeDockPanel, state: PokeDockBarState) {
            self.panel = panel
            self.state = state
        }
    }

    private var bars: [Bar] = []
    /// The settings the poll needs 60 times a second (see applyPrefs).
    private var pollPrefs = DockPrefs()
    /// The connected screens, main first (cached: the poll reads them 60 times a second).
    private var screens: [(id: CGDirectDisplayID, frame: CGRect)] = []
    /// Follow Mouse: the screen it was last brought to.
    private var mouseDisplay: CGDirectDisplayID?
    private var mouseFollow = DockMouseFollow()
    private var popover: PokeDockPanel?
    private var pollTimer: Timer?
    private var refreshTimer: Timer?
    private var globalClicks: Any?
    private var localEvents: Any?
    private var cancellables: Set<AnyCancellable> = []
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
            .sink { [weak self] _ in self?.syncBars() }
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
        pollPrefs = prefs
        if prefs.enabled {
            if pollTimer == nil { startUp() }
            syncBars()
            // Auto-hiding, it may also live over full-screen apps (like the Dock);
            // always shown, it stays out of them.
            // `.transient`: Mission Control hides it (the macOS Dock shows there on
            // its own, so two docks would stack).
            for bar in bars {
                bar.panel.collectionBehavior = barBehavior
                if !prefs.autoHide { bar.state.revealed = true }
            }
        } else {
            tearDown()
        }
    }

    private func tearDown() {
        state.popover = nil
        if pollTimer != nil { hub.disappear() }
        pollTimer?.invalidate()
        pollTimer = nil
        refreshTimer?.invalidate()
        refreshTimer = nil
        for bar in bars { bar.panel.orderOut(nil) }
        bars = []
        popover?.orderOut(nil)
        popover = nil
        removeMonitors()
    }

    // MARK: Bar windows

    private var barBehavior: NSWindow.CollectionBehavior {
        prefs.autoHide
            ? [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
            : [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenNone]
    }

    /// What runs once, however many screens have a bar.
    private func startUp() {
        hub.appear()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.hub.refresh(self?.hub.dockWidgets ?? []) }
        }
        hub.refresh(hub.dockWidgets)
        installMonitors()
    }

    private func makeBar(on display: CGDirectDisplayID) -> Bar {
        let panel = makePanel(level: NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow))))
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = barBehavior
        let barState = PokeDockBarState(displayID: display)
        let root = PokeDockBarRoot(controller: self, state: state, bar: barState, hub: hub, running: running)
            .environmentObject(game)
            .environmentObject(calendar)
            .environmentObject(nowPlaying)
        panel.contentView = PokeDockHostingView(rootView: root)
        return Bar(panel: panel, state: barState)
    }

    /// Puts a bar on each screen you chose, and takes away the others.
    private func syncBars() {
        guard prefs.enabled, pollTimer != nil else { return }
        screens = NSScreen.screens.compactMap { screen in screen.displayID.map { ($0, screen.frame) } }
        // No screen at all (asleep): keep what's there until one comes back.
        guard !screens.isEmpty else { return }
        let wanted = prefs.screens.displays(connected: screens.map(\.id), mouse: mouseDisplay)
        // A bar whose screen is gone moves to a new one instead of being built again.
        var spare = bars.filter { !wanted.contains($0.state.displayID) }
        var added: [Bar] = []
        bars = wanted.map { id in
            if let bar = bars.first(where: { $0.state.displayID == id }) { return bar }
            if let bar = spare.popLast() {
                bar.state.displayID = id
                bar.state.hoverX = nil
                bar.lastNear = Date()
                return bar
            }
            let bar = makeBar(on: id)
            added.append(bar)
            return bar
        }
        for bar in spare { bar.panel.orderOut(nil) }
        if state.popover != nil, !wanted.contains(where: { $0 == state.popoverDisplay }) {
            state.popoverDisplay = wanted.first
            state.anchorX = (bars.first.flatMap { bar in screens.first { $0.id == bar.state.displayID } }?.frame.width ?? 0) / 2
        }
        layoutBars()
        for bar in added { bar.panel.orderFrontRegardless() }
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

    private func layoutBars() {
        // Tall enough for the biggest size, so resizing live never clips the bar.
        let icon = CGFloat(DockLayout.maxIcon)
        let height = Self.barHeight(icon: icon) + Self.headroom(icon: icon) + 10
        let connected = NSScreen.screens
        for bar in bars {
            guard let screen = connected.first(where: { $0.displayID == bar.state.displayID }) else { continue }
            bar.screenFrame = screen.frame
            // `visibleFrame` starts above the macOS Dock when it's shown, so the bars never overlap.
            let bottom = screen.visibleFrame.minY + 4
            bar.panel.setFrame(NSRect(x: screen.frame.minX, y: bottom, width: screen.frame.width, height: height), display: true)
        }
        if popover?.isVisible == true { positionPopover() }
    }

    // MARK: Pointer poll (hit-testing, magnification, auto-hide)

    private func poll() {
        let mouse = NSEvent.mouseLocation
        if pollPrefs.screens == .mouse { followMouse(mouse) }
        for bar in bars { poll(bar, mouse: mouse) }
    }

    /// Brings the bar to the screen where the pointer rests at the bottom (not while
    /// its panel is open or it's being resized).
    private func followMouse(_ mouse: CGPoint) {
        guard screens.count > 1, state.popover == nil, !bars.contains(where: \.state.isResizing),
              let display = mouseFollow.move(mouse: mouse, screens: screens,
                                             current: bars.first?.state.displayID, now: Date()) else { return }
        mouseDisplay = display
        syncBars()
    }

    private func poll(_ bar: Bar, mouse: CGPoint) {
        let state = bar.state
        if state.isResizing {
            if bar.panel.ignoresMouseEvents { bar.panel.ignoresMouseEvents = false }
            if state.hoverX != nil { state.hoverX = nil }
            bar.lastNear = Date()
            return
        }
        let window = bar.panel.frame
        let f = state.barFrame
        let barRect = NSRect(x: window.minX + f.minX, y: window.minY + (window.height - f.maxY), width: f.width, height: f.height)
        let icon = CGFloat(pollPrefs.iconSize)
        let hovering = state.hoverX != nil
        // While magnified, the icons reach above the bar: keep taking the pointer there.
        let hitRect = hovering ? NSRect(x: barRect.minX - 20, y: barRect.minY, width: barRect.width + 40,
                                        height: barRect.height + Self.headroom(icon: icon) - 24) : barRect
        let inside = state.revealed && f.width > 0 && hitRect.contains(mouse)
        if bar.panel.ignoresMouseEvents == inside { bar.panel.ignoresMouseEvents = !inside }
        let x: CGFloat? = inside ? mouse.x - window.minX : nil
        if x != state.hoverX {
            if let x, let old = state.hoverX, abs(x - old) < 0.5 {} else { state.hoverX = x }
        }

        guard pollPrefs.autoHide else { return }
        let near = inside || (state.revealed && barRect.insetBy(dx: -30, dy: -30).contains(mouse))
        let hasPanel = self.state.popover != nil && self.state.popoverDisplay == state.displayID
        if near || hasPanel { bar.lastNear = Date() }
        // Only at the bottom of its own screen: another one may be below it.
        if !state.revealed, DockMouseFollow.atBottom(mouse, of: bar.screenFrame),
           mouse.x >= barRect.minX - 60, mouse.x <= barRect.maxX + 60 {
            withAnimation(.easeOut(duration: 0.2)) { state.revealed = true }
            bar.lastNear = Date()
        } else if state.revealed, Date().timeIntervalSince(bar.lastNear) > 0.8 {
            withAnimation(.easeIn(duration: 0.2)) { state.revealed = false }
        }
    }

    // MARK: Popover

    /// The bar the panel belongs to.
    private var popoverBar: Bar? {
        bars.first { $0.state.displayID == state.popoverDisplay } ?? bars.first
    }

    /// The screen the pointer is on, if it has a bar.
    private var displayUnderMouse: CGDirectDisplayID? {
        let mouse = NSEvent.mouseLocation
        return bars.first { $0.screenFrame.insetBy(dx: -1, dy: -1).contains(mouse) }?.state.displayID
    }

    /// Opens (or toggles) the panel above a bar. `anchorX` = window x it points at.
    /// Without a bar it stays on the screen it's open on, or opens where the pointer is.
    func open(_ popover: PokeDockState.Popover, anchorX: CGFloat?, on bar: PokeDockBarState? = nil) {
        let isOpen = state.popover != nil
        let display = bar?.displayID ?? (isOpen ? state.popoverDisplay : displayUnderMouse) ?? bars.first?.state.displayID
        let same = state.popover == popover
        if same && state.popoverDisplay == display {
            state.popover = nil
            return
        }
        state.popoverDisplay = display
        state.anchorX = anchorX ?? (popoverBar.map { $0.panel.frame.width / 2 } ?? 0)
        if same {
            // Already open on another screen: bring it here.
            showPopover(popover)
        } else {
            state.popover = popover
        }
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
        let root = PokeDockPopoverRoot(kind: kind, controller: self, state: state,
                                       bar: popoverBar?.state ?? PokeDockBarState(), hub: hub)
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
        guard let popover, let bar = popoverBar,
              let screen = NSScreen.screens.first(where: { $0.displayID == bar.state.displayID }) else { return }
        let size = Self.popoverSize
        let frame = bar.panel.frame
        let f = bar.state.barFrame
        // Before the bar reported its frame, assume it sits at the window's bottom.
        let barHeight = f.height > 0 ? f.height : Self.barHeight(icon: CGFloat(prefs.iconSize))
        let barTop = f.height > 0 ? frame.minY + (frame.height - f.minY) : frame.minY + barHeight
        var x = frame.minX + state.anchorX - size.width / 2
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
                // Clicks in the panel or on a bar are handled there; anywhere else closes it.
                if window !== self.popover && !self.bars.contains(where: { $0.panel === window }) { self.closeOnOutsideClick() }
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
            MainActor.assumeIsolated { self?.layoutBars() }
        }
    }

    // MARK: Size

    /// Bigger (+) / smaller (−) in 8-point steps.
    func resize(by steps: Int) {
        hub.updateDock { $0.iconSize = DockLayout.stepped($0.iconSize, by: steps) }
    }

    /// Saves the size you dragged to.
    func commitLiveSize() {
        for bar in bars { bar.state.isResizing = false }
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
