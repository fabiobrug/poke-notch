//
//  DockModel.swift
//  PokeNotch
//
//  The PokéDock: PokeNotch's own Dock at the bottom of the screen (like
//  PrimoDock), with Finder, your pinned and open apps, the Pokétch widgets as
//  live tiles and the Trash. This file is the pure part: preferences, layout and
//  magnification math, reading the macOS Dock's pinned apps and reordering.
//

import CoreGraphics
import Foundation

nonisolated enum DockHover: String, Codable, Sendable, CaseIterable {
    case none, scale, magnify

    var title: String {
        switch self {
        case .none: "NONE"
        case .scale: "SCALE"
        case .magnify: "MAGNIFY"
        }
    }
}

nonisolated enum DockLaunchAnimation: String, Codable, Sendable, CaseIterable {
    case bounce, pulse, shake

    var title: String { rawValue.uppercased() }
}

nonisolated enum DockIndicator: String, Codable, Sendable, CaseIterable {
    case pokeBall, dot, dash

    var title: String {
        switch self {
        case .pokeBall: "POKÉ BALL"
        case .dot: "DOT"
        case .dash: "DASH"
        }
    }
}

/// How wide the widget tiles are (narrower tiles leave room for bigger icons).
nonisolated enum DockWidgetWidth: String, Codable, Sendable, CaseIterable {
    case wide, narrow, square

    var title: String { rawValue.uppercased() }
}

/// Which screens have the PokéDock.
nonisolated enum DockScreens: String, Codable, Sendable, CaseIterable {
    case all, main, others, mouse

    var name: String {
        switch self {
        case .all: "All screens"
        case .main: "Main screen"
        case .others: "Other screens"
        case .mouse: "Follow the mouse"
        }
    }

    var title: String { name.uppercased() }

    var detail: String {
        switch self {
        case .all: "Every screen has the PokéDock."
        case .main: "Only your Mac's main screen has the PokéDock."
        case .others: "Every screen except the main one has the PokéDock."
        case .mouse: "Rest the mouse at the bottom of a screen to bring the PokéDock there."
        }
    }

    /// The displays that get a bar. `connected` has the main one first. It never ends
    /// up empty while a screen is connected, so the dock can't get lost.
    func displays(connected: [UInt32], mouse: UInt32?) -> [UInt32] {
        switch self {
        case .all: return connected
        case .main: return Array(connected.prefix(1))
        case .others: return connected.count > 1 ? Array(connected.dropFirst()) : connected
        case .mouse:
            guard let mouse, connected.contains(mouse) else { return Array(connected.prefix(1)) }
            return [mouse]
        }
    }
}

/// Follow Mouse: the dock moves once the pointer rests at the bottom of a screen
/// (passing through on the way to a screen below doesn't count).
nonisolated struct DockMouseFollow: Sendable {
    static let edge: CGFloat = 3
    static let rest: TimeInterval = 0.25

    private var waiting: (display: UInt32, since: Date)?

    /// The display to move to now, or nil to stay on `current`.
    mutating func move(mouse: CGPoint, screens: [(id: UInt32, frame: CGRect)], current: UInt32?, now: Date) -> UInt32? {
        guard let id = screens.first(where: { Self.atBottom(mouse, of: $0.frame) })?.id, id != current else {
            waiting = nil
            return nil
        }
        guard let waiting, waiting.display == id else {
            waiting = (id, now)
            return nil
        }
        guard now.timeIntervalSince(waiting.since) >= Self.rest else { return nil }
        self.waiting = nil
        return id
    }

    /// Whether the pointer is at the bottom edge of this screen (not of one above or beside it).
    static func atBottom(_ mouse: CGPoint, of frame: CGRect) -> Bool {
        mouse.x >= frame.minX && mouse.x < frame.maxX && mouse.y >= frame.minY - 1 && mouse.y <= frame.minY + edge
    }
}

/// What happens to the macOS Dock while the PokéDock runs.
///
/// There's no "auto-hide" choice: an auto-hidden macOS Dock still slides up when
/// the pointer reaches the bottom, right over the PokéDock (both docks at once).
nonisolated enum MacDockMode: String, Codable, Sendable, CaseIterable {
    case hidden, unchanged

    var title: String {
        switch self {
        case .hidden: "HIDE IT"
        case .unchanged: "NO CHANGE"
        }
    }

    var detail: String {
        switch self {
        case .hidden: "The macOS Dock never shows while the PokéDock runs, so only one dock is on screen."
        case .unchanged: "The macOS Dock stays as it is. If it auto-hides, it can slide up over the PokéDock."
        }
    }

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        // The old "autoHide" choice meant "get the macOS Dock out of the way".
        self = raw == "unchanged" ? .unchanged : .hidden
    }
}

/// The macOS Dock's own settings before PokeNotch touched them.
nonisolated struct MacDockSnapshot: Codable, Sendable, Equatable {
    var autohide: Bool
    /// `autohide-delay` (nil = never set, the macOS default).
    var delay: Double?
}

nonisolated struct DockPrefs: Codable, Sendable, Equatable {
    /// Show the PokéDock at all.
    var enabled = true
    /// The first-run card (macOS Dock choice) was answered.
    var onboarded = false
    /// Pinned apps (.app paths, Finder excluded). nil = import the macOS Dock's on first run.
    var pinned: [String]?
    /// Widgets in the bar (PoketchApp raw values). nil = the default set.
    var widgets: [String]?
    var iconSize: Double = 48
    var widgetWidth = DockWidgetWidth.wide
    var hover = DockHover.magnify
    var launchAnimation = DockLaunchAnimation.bounce
    var indicator = DockIndicator.pokeBall
    var autoHide = false
    /// Auto-hide was set once to match the macOS Dock's own setting (like PrimoDock).
    var autoHideFollowed = false
    var showRunning = true
    /// Which screens have it.
    var screens = DockScreens.all
    /// The look: the theme last picked and the (possibly tuned) knobs.
    var theme = DockTheme.liquidGlass
    var look = DockLook()
    var macDock = MacDockMode.unchanged
    /// Set while PokeNotch has changed the macOS Dock (restored on quit / Restore).
    var macDockOriginal: MacDockSnapshot?

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = c.value(.enabled, or: true)
        onboarded = c.value(.onboarded, or: false)
        pinned = c.value(.pinned, or: nil)
        widgets = c.value(.widgets, or: nil)
        iconSize = DockLayout.clampIcon(c.value(.iconSize, or: 48))
        widgetWidth = c.value(.widgetWidth, or: .wide)
        hover = c.value(.hover, or: .magnify)
        launchAnimation = c.value(.launchAnimation, or: .bounce)
        indicator = c.value(.indicator, or: .pokeBall)
        autoHide = c.value(.autoHide, or: false)
        autoHideFollowed = c.value(.autoHideFollowed, or: false)
        showRunning = c.value(.showRunning, or: true)
        screens = c.value(.screens, or: .all)
        theme = c.value(.theme, or: .liquidGlass)
        look = c.value(.look, or: DockLook())
        macDock = c.value(.macDock, or: .unchanged)
        macDockOriginal = c.value(.macDockOriginal, or: nil)
    }

    /// The partner first (the dock's star), then the everyday ones.
    static let defaultWidgets: [PoketchApp] = [.walker, .radio, .watch, .weather, .pomodoro, .macHP]

    var widgetApps: [PoketchApp] {
        guard let widgets else { return Self.defaultWidgets }
        var seen = Set<PoketchApp>()
        return widgets.compactMap(PoketchApp.init(rawValue:)).filter { seen.insert($0).inserted }
    }
}

nonisolated enum DockLayout {
    static let finderPath = "/System/Library/CoreServices/Finder.app"
    /// Widget tiles are drawn at this size and scaled to the icon size.
    static let tileBase: Double = 52

    /// Icon sizes the dock can be set to (points).
    static let minIcon: Double = 24
    static let maxIcon: Double = 128

    /// Width of one widget in icon units (square tiles = 1; wide tiles per `width`).
    static func units(for app: PoketchApp, width: DockWidgetWidth = .wide) -> Double {
        // The music tile has art, titles and controls: it gets the most room.
        if app == .radio {
            switch width {
            case .wide: return 3.2
            case .narrow: return 2.2
            case .square: return 1
            }
        }
        guard app.isWide else { return 1 }
        switch width {
        case .wide: return 2.1
        case .narrow: return 1.5
        case .square: return 1
        }
    }

    static func clampIcon(_ size: Double) -> Double {
        guard size.isFinite else { return 48 }
        return min(maxIcon, max(minIcon, size.rounded()))
    }

    /// Dragging a separator: up (positive) grows the icons point for point.
    static func resized(from start: Double, dragUp: Double) -> Double { clampIcon(start + dragUp) }

    /// "Bigger" / "Smaller": 8-point steps.
    static func stepped(_ size: Double, by steps: Int) -> Double { clampIcon(size + Double(steps) * 8) }

    /// The icon size that fits `units` of items (plus gaps) in `available` points:
    /// like the macOS Dock, it shrinks instead of running off the screen.
    static func fittedIcon(preferred: Double, units: Double, gaps: Int, spacing: Double, available: Double) -> Double {
        guard units > 0 else { return preferred }
        let room = available - Double(max(0, gaps)) * spacing
        return max(minIcon, min(preferred, room / units))
    }

    /// How much an icon grows under the pointer.
    static let maxMagnification: Double = 1.55
    static let hoverScale: Double = 1.22

    /// The Poké Ball under an open app (whole points, so it stays sharp).
    static func ballSize(icon: Double) -> Double { icon < 56 ? 4 : 5 }

    /// Magnification for an item whose resting center is `distance` points from the
    /// pointer: a smooth cosine bump, `maxScale` under the pointer, 1 beyond `reach`.
    static func magnification(distance: Double, icon: Double, maxScale: Double = maxMagnification, reachIcons: Double = 2.2) -> Double {
        let reach = icon * reachIcons
        guard reach > 0, abs(distance) < reach else { return 1 }
        let t = abs(distance) / reach
        return 1 + (maxScale - 1) * (cos(t * .pi) + 1) / 2
    }

    /// Resting centers (x) of items laid out left to right.
    static func centers(widths: [Double], spacing: Double, leading: Double = 0) -> [Double] {
        var x = leading
        return widths.map { w in
            defer { x += w + spacing }
            return x + w / 2
        }
    }

    /// Moves `item` to just before `target` (nil = to the end). Unknown items are inserted.
    static func moving(_ item: String, before target: String?, in list: [String]) -> [String] {
        var result = list.filter { $0 != item }
        if let target, let i = result.firstIndex(of: target) {
            result.insert(item, at: i)
        } else {
            result.append(item)
        }
        return result
    }

    /// Swaps `item` with its neighbor (delta -1 = left, +1 = right).
    static func nudging(_ item: String, by delta: Int, in list: [String]) -> [String] {
        guard let i = list.firstIndex(of: item) else { return list }
        let j = min(list.count - 1, max(0, i + delta))
        var result = list
        result.swapAt(i, j)
        return result
    }

    /// Standardized .app path (so pinned and running apps match).
    static func normalized(_ path: String) -> String {
        var p = (path as NSString).standardizingPath
        while p.count > 1 && p.hasSuffix("/") { p.removeLast() }
        return p
    }
}

/// Reads the macOS Dock's pinned apps (`com.apple.dock` → `persistent-apps`).
nonisolated enum MacDockImport {
    static func paths(fromPersistentApps items: [[String: Any]]) -> [String] {
        var seen = Set<String>()
        return items.compactMap { item in
            guard let tile = item["tile-data"] as? [String: Any],
                  let file = tile["file-data"] as? [String: Any],
                  let raw = file["_CFURLString"] as? String else { return nil }
            let path: String
            if let url = URL(string: raw), url.isFileURL {
                path = url.path
            } else if raw.hasPrefix("/") {
                path = raw
            } else {
                return nil
            }
            let normalized = DockLayout.normalized(path)
            guard normalized.hasSuffix(".app"), normalized != DockLayout.finderPath,
                  seen.insert(normalized).inserted else { return nil }
            return normalized
        }
    }
}

/// The `defaults` writes that put the macOS Dock in a mode (pure, for tests).
nonisolated enum MacDockPlan {
    enum Write: Equatable {
        case bool(String, Bool)
        case float(String, Double)
        case delete(String)
    }

    static func writes(for mode: MacDockMode, original: MacDockSnapshot) -> [Write] {
        switch mode {
        case .unchanged: return restore(original)
        // A huge delay keeps the auto-hidden Dock from ever sliding up.
        case .hidden: return [.bool("autohide", true), .float("autohide-delay", 1000)]
        }
    }

    static func restore(_ original: MacDockSnapshot) -> [Write] {
        [.bool("autohide", original.autohide), original.delay.map { .float("autohide-delay", $0) } ?? .delete("autohide-delay")]
    }
}
