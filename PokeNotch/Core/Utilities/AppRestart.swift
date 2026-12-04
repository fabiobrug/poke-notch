//
//  AppRestart.swift
//  PokeNotch
//
//  Settings ▸ "Restart PokeNotch": quits the way "Quit PokeNotch" does (the
//  macOS Dock is put back, every service stops) and opens the same app again.
//  A small shell waits for this process to end before opening it, so the two
//  never run side by side.
//

import AppKit
import Foundation

enum AppRestart {
    /// How long the shell waits for PokeNotch to quit (0.2 s steps). If quitting
    /// was cancelled, it gives up instead of opening a second PokeNotch later.
    nonisolated static let maxWaitSteps = 150

    @MainActor
    static func now() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = arguments(pid: ProcessInfo.processInfo.processIdentifier,
                                   app: Bundle.main.bundleURL.path)
        do {
            try task.run()
        } catch {
            NSLog("PokeNotch couldn't restart: \(error.localizedDescription)")
            return
        }
        NSApp.terminate(nil)
    }

    /// `sh -c <script> <app>`: the app's path goes in as `$0`, never inside the
    /// script, so a path with spaces or quotes can't break it.
    nonisolated static func arguments(pid: Int32, app: String) -> [String] {
        let script = """
        i=0
        while /bin/kill -0 \(pid) 2>/dev/null && [ $i -lt \(maxWaitSteps) ]; do /bin/sleep 0.2; i=$((i+1)); done
        /bin/kill -0 \(pid) 2>/dev/null || /usr/bin/open "$0"
        """
        return ["-c", script, app]
    }
}
