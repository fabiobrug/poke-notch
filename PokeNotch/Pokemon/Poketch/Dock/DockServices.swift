//
//  DockServices.swift
//  PokeNotch
//
//  The PokéDock's link to the system: open apps (and the ones launching), app
//  actions (open, reveal, hide, quit), icons, the Trash, and the macOS Dock's
//  own auto-hide setting (changed only when you choose to, restored on quit).
//

import AppKit
import Combine
import Foundation

// MARK: - Open apps

@MainActor
final class DockRunningApps: ObservableObject {
    struct App: Equatable, Identifiable {
        var path: String
        var name: String
        var isActive: Bool
        var isHidden: Bool
        var id: String { path }
    }

    @Published private(set) var apps: [App] = []
    /// Apps you clicked that are still starting (path → when), for the launch animation.
    @Published private(set) var launching: [String: Date] = [:]
    private var observers: [NSObjectProtocol] = []

    init() {
        refresh()
        let center = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [NSWorkspace.didLaunchApplicationNotification,
                                          NSWorkspace.didTerminateApplicationNotification,
                                          NSWorkspace.didActivateApplicationNotification,
                                          NSWorkspace.didHideApplicationNotification,
                                          NSWorkspace.didUnhideApplicationNotification]
        for name in names {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                MainActor.assumeIsolated {
                    if note.name == NSWorkspace.didLaunchApplicationNotification,
                       let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                       let path = app.bundleURL?.path {
                        self?.launching[DockLayout.normalized(path)] = nil
                    }
                    self?.refresh()
                }
            })
        }
    }

    func refresh() {
        let me = Bundle.main.bundleURL.path
        apps = NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular, let url = app.bundleURL, url.path != me else { return nil }
            return App(path: DockLayout.normalized(url.path),
                       name: app.localizedName ?? url.deletingPathExtension().lastPathComponent,
                       isActive: app.isActive, isHidden: app.isHidden)
        }
        let now = Date()
        launching = launching.filter { now.timeIntervalSince($0.value) < 6 && !isRunning($0.key) }
    }

    func isRunning(_ path: String) -> Bool { apps.contains { $0.path == path } }
    func isActive(_ path: String) -> Bool { apps.contains { $0.path == path && $0.isActive } }

    func markLaunching(_ path: String) {
        guard !isRunning(path) else { return }
        launching[path] = Date()
        // Clears itself if the app never reports in.
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func running(_ path: String) -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first { app in
            app.bundleURL.map { DockLayout.normalized($0.path) } == path
        }
    }
}

// MARK: - App actions

@MainActor
enum DockActions {
    private static var icons: [String: NSImage] = [:]

    static func icon(_ path: String) -> NSImage {
        if let cached = icons[path] { return cached }
        let image = withoutTinyDrawings(NSWorkspace.shared.icon(forFile: path))
        image.size = NSSize(width: 256, height: 256)
        icons[path] = image
        return image
    }

    /// Drops an icon's drawings below 48 pixels, so a bigger one is scaled down
    /// instead. Docker Desktop ships broken 16 and 32 pixel ones, which came out as
    /// colored noise on a screen that isn't Retina.
    static func withoutTinyDrawings(_ icon: NSImage) -> NSImage {
        guard let image = icon.copy() as? NSImage else { return icon }
        let tiny = image.representations.filter { $0.pixelsWide < 48 }
        guard tiny.count < image.representations.count else { return image }
        for drawing in tiny { image.removeRepresentation(drawing) }
        return image
    }

    private static var names: [String: String] = [:]

    /// Remembered: the bar asks for every name on each move of the pointer over it,
    /// and each answer comes from the disk.
    static func name(_ path: String) -> String {
        if path == DockLayout.finderPath { return "Finder" }
        if let cached = names[path] { return cached }
        let name = FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: "")
        names[path] = name
        return name
    }

    /// Opens or brings forward an app (a click on its icon). ⌥ hides the app in
    /// front; ⌥⌘ hides all the others; ⌘ reveals it in Finder instead.
    static func open(_ path: String, modifiers: NSEvent.ModifierFlags, running: DockRunningApps) {
        let url = URL(fileURLWithPath: path)
        if modifiers.contains(.command) && !modifiers.contains(.option) {
            reveal(path)
            return
        }
        let front = NSWorkspace.shared.frontmostApplication
        if !running.isRunning(path) { running.markLaunching(path) }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config) { app, _ in
            guard modifiers.contains(.option) else { return }
            DispatchQueue.main.async {
                if modifiers.contains(.command) {
                    for other in NSWorkspace.shared.runningApplications
                    where other.activationPolicy == .regular && other.processIdentifier != app?.processIdentifier {
                        other.hide()
                    }
                } else if let front, front.processIdentifier != app?.processIdentifier {
                    front.hide()
                }
            }
        }
    }

    static func reveal(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    static func hide(_ path: String, running: DockRunningApps) {
        running.running(path)?.hide()
    }

    static func hideOthers(than path: String) {
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular && app.bundleURL.map({ DockLayout.normalized($0.path) }) != path {
            app.hide()
        }
    }

    static func quit(_ path: String, running: DockRunningApps) {
        running.running(path)?.terminate()
    }

    static func forceQuit(_ path: String, running: DockRunningApps) {
        guard let app = running.running(path) else { return }
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Force quit \(name(path))?"
        alert.informativeText = "Unsaved changes in \(name(path)) will be lost."
        alert.addButton(withTitle: "Force Quit")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn { app.forceTerminate() }
    }

    /// Files dropped on an app icon open with that app.
    static func open(_ urls: [URL], with path: String, running: DockRunningApps) {
        guard !urls.isEmpty else { return }
        if !running.isRunning(path) { running.markLaunching(path) }
        NSWorkspace.shared.open(urls, withApplicationAt: URL(fileURLWithPath: path),
                                configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
    }

    // MARK: Trash

    static var trashURL: URL? {
        FileManager.default.urls(for: .trashDirectory, in: .userDomainMask).first
    }

    static func openTrash() {
        if let url = trashURL { NSWorkspace.shared.open(url) }
    }

    /// Files dropped on the Trash go to the Trash (recoverable, like the Dock).
    static func trash(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.recycle(urls) { _, _ in }
    }

    static func emptyTrash() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Empty the Trash?"
        alert.informativeText = "Everything in the Trash is deleted for good. This can't be undone."
        alert.addButton(withTitle: "Empty Trash")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        var error: NSDictionary?
        NSAppleScript(source: "tell application \"Finder\" to empty trash")?.executeAndReturnError(&error)
    }
}

// MARK: - The macOS Dock

/// Reads and changes the macOS Dock's auto-hide, the same switch as System
/// Settings → Desktop & Dock. Only ever called from your choice in the PokéDock.
@MainActor
enum MacDockControl {
    private static let domain = "com.apple.dock"

    static func snapshot() -> MacDockSnapshot {
        let defaults = UserDefaults(suiteName: domain)
        let delay = defaults?.object(forKey: "autohide-delay") as? Double
        return MacDockSnapshot(autohide: defaults?.bool(forKey: "autohide") ?? false, delay: delay)
    }

    /// The apps pinned in the macOS Dock (to start the PokéDock with the same ones).
    static func pinnedApps() -> [String] {
        guard let items = UserDefaults(suiteName: domain)?.array(forKey: "persistent-apps") as? [[String: Any]] else { return [] }
        return MacDockImport.paths(fromPersistentApps: items)
    }

    /// Puts the macOS Dock in `mode`, remembering how it was the first time.
    static func apply(_ mode: MacDockMode, prefs: inout DockPrefs) {
        guard !AppRuntime.isRunningTests else { return }
        if mode == .unchanged {
            restore(prefs: &prefs)
            return
        }
        let original = prefs.macDockOriginal ?? snapshot()
        prefs.macDockOriginal = original
        run(MacDockPlan.writes(for: mode, original: original))
    }

    /// Puts the macOS Dock back exactly as it was.
    static func restore(prefs: inout DockPrefs) {
        guard !AppRuntime.isRunningTests, let original = prefs.macDockOriginal else { return }
        run(MacDockPlan.restore(original))
        prefs.macDockOriginal = nil
    }

    private static func run(_ writes: [MacDockPlan.Write]) {
        for write in writes {
            switch write {
            case let .bool(key, value): shell("/usr/bin/defaults", ["write", domain, key, "-bool", value ? "true" : "false"])
            case let .float(key, value): shell("/usr/bin/defaults", ["write", domain, key, "-float", String(value)])
            case let .delete(key): shell("/usr/bin/defaults", ["delete", domain, key])
            }
        }
        // The Dock reads its settings when it starts.
        shell("/usr/bin/killall", ["Dock"])
    }

    private static func shell(_ tool: String, _ args: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = args
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
        process.waitUntilExit()
    }
}

// MARK: - Hub helpers

extension PoketchHub {
    var dockWidgets: [PoketchApp] { state.dock.widgetApps }

    func isInDock(_ app: PoketchApp) -> Bool { dockWidgets.contains(app) }

    func updateDock(_ body: (inout DockPrefs) -> Void) {
        mutate { body(&$0.dock) }
    }

    func toggleDockWidget(_ app: PoketchApp) {
        updateDock { d in
            var list = d.widgetApps.map(\.rawValue)
            if let i = list.firstIndex(of: app.rawValue) { list.remove(at: i) } else { list.append(app.rawValue) }
            d.widgets = list
        }
        message = isInDock(app) ? "\(app.title) is in the dock now." : "\(app.title) left the dock."
    }

    func nudgeDockWidget(_ app: PoketchApp, by delta: Int) {
        updateDock { d in d.widgets = DockLayout.nudging(app.rawValue, by: delta, in: d.widgetApps.map(\.rawValue)) }
    }

    func moveDockWidget(_ app: PoketchApp, before target: PoketchApp?) {
        updateDock { d in
            d.widgets = DockLayout.moving(app.rawValue, before: target?.rawValue, in: d.widgetApps.map(\.rawValue))
        }
    }

    var pinnedApps: [String] { state.dock.pinned ?? [] }

    func pin(_ path: String, before target: String? = nil) {
        let path = DockLayout.normalized(path)
        guard path != DockLayout.finderPath else { return }
        updateDock { d in d.pinned = DockLayout.moving(path, before: target, in: d.pinned ?? []) }
    }

    func unpin(_ path: String) {
        updateDock { d in d.pinned = (d.pinned ?? []).filter { $0 != path } }
    }

    func nudgePinned(_ path: String, by delta: Int) {
        updateDock { d in d.pinned = DockLayout.nudging(path, by: delta, in: d.pinned ?? []) }
    }
}
