//
//  KeyboardActivityTracker.swift
//  PokeNotch
//
//  Counts keyboard *activity* — never content. A listen-only CGEventTap increments
//  an in-memory counter for each printable character; the counter is flushed to the
//  XP system in batches (not per keystroke), and the actual characters are never
//  stored, logged, or transmitted.
//
//  PokeNotch is not a keylogger: it records only "a valid character event occurred".
//

import CoreGraphics
import Foundation
import os

@MainActor
final class KeyboardActivityTracker {
    /// Called on the main actor with a batch of newly-counted characters (for XP +
    /// persistence — batched to protect battery).
    private let onCharacters: (Int) -> Void
    /// Called immediately per keystroke (for live UI: the running count + a Bongo
    /// Cat-style reaction). Display-only; never writes to disk.
    var onLive: ((Int) -> Void)?
    private let flushInterval: TimeInterval

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var flushTimer: Timer?
    private var pending = 0
    private(set) var isRunning = false

    init(flushInterval: TimeInterval = 2, onCharacters: @escaping (Int) -> Void) {
        self.flushInterval = flushInterval
        self.onCharacters = onCharacters
    }

    /// Installs the listen-only tap. Returns false if the tap can't be created
    /// (usually missing Input Monitoring permission).
    @discardableResult
    func start() -> Bool {
        guard !isRunning else { return true }

        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: keyboardTapCallback,
            userInfo: refcon
        ) else {
            Log.keyboard.error("event tap creation FAILED (permission not granted yet)")
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        eventTap = tap
        runLoopSource = source
        isRunning = true
        startFlushTimer()
        Log.keyboard.notice("keyboard activity tracker STARTED (tap live; counts only)")
        return true
    }

    func stop() {
        guard isRunning else { return }
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        isRunning = false
        flushTimer?.invalidate()
        flushTimer = nil
        flush() // deliver any remaining counts
        Log.keyboard.info("keyboard activity tracker stopped")
    }

    /// Called from the tap callback (on the main run loop) — increments the batch
    /// buffer and fires the live per-keystroke callback immediately.
    fileprivate func recordCharacters(_ count: Int) {
        guard count > 0 else { return }
        pending += count
        onLive?(count)
    }

    /// The tap can be disabled by the system (timeout/user input) — re-enable it.
    fileprivate func reEnableTap() {
        guard let eventTap else { return }
        CGEvent.tapEnable(tap: eventTap, enable: true)
        Log.keyboard.debug("event tap re-enabled after system disable")
    }

    private func startFlushTimer() {
        flushTimer?.invalidate()
        let timer = Timer(timeInterval: flushInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.flush() }
        }
        flushTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func flush() {
        guard pending > 0 else { return }
        let batch = pending
        pending = 0
        onCharacters(batch)
    }
}

// C-compatible callback. Runs on the main run loop (source added to CFRunLoopGetMain),
// so hopping onto the MainActor via assumeIsolated is safe.
private nonisolated func keyboardTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let tracker = Unmanaged<KeyboardActivityTracker>.fromOpaque(refcon).takeUnretainedValue()

    switch type {
    case .keyDown:
        let count = KeyEventClassifier.printableCount(in: event)
        if count > 0 {
            MainActor.assumeIsolated { tracker.recordCharacters(count) }
        }
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
        MainActor.assumeIsolated { tracker.reEnableTap() }
    default:
        break
    }
    // Listen-only: pass the event through untouched.
    return Unmanaged.passUnretained(event)
}
