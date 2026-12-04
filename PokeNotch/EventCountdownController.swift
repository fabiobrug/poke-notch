//
//  EventCountdownController.swift
//  PokeNotch
//
//  Developed by Rudra Shah — Author & Creator of NotchLand.
//  Copyright © 2026 Rudra Shah. All rights reserved.
//
//  Picks the calendar event the notch should currently surface (upcoming inside
//  the user-configured threshold, or actively running) and republishes a
//  presentation that drives the chip + hero. Runs a 1s ticker only while a
//  tracked event exists.
//

import Combine
import Foundation

@MainActor
final class EventCountdownController: ObservableObject {
    enum Presentation: Equatable {
        case upcoming(eventID: String, secondsUntilStart: TimeInterval)
        case active(eventID: String, secondsUntilEnd: TimeInterval)

        var eventID: String {
            switch self {
            case .upcoming(let id, _), .active(let id, _): id
            }
        }

        var isActive: Bool {
            if case .active = self { return true }
            return false
        }
    }

    @Published private(set) var presentation: Presentation?
    @Published private(set) var isDetailPresented = false

    private let calendar: CalendarService
    private let settings: NotchSettings
    private var cancellables: Set<AnyCancellable> = []
    private var ticker: Timer?

    /// Event IDs the user chose to skip — never surfaced by the countdown again.
    /// Persisted so a skip sticks across relaunches; pruned to events that still
    /// exist so the set can't grow without bound.
    private static let skippedDefaultsKey = "poke.calendar.skippedEventIDs"
    private var skippedEventIDs: Set<String> {
        didSet { UserDefaults.standard.set(Array(skippedEventIDs), forKey: Self.skippedDefaultsKey) }
    }

    init(calendar: CalendarService, settings: NotchSettings) {
        self.calendar = calendar
        self.settings = settings
        let stored = UserDefaults.standard.stringArray(forKey: Self.skippedDefaultsKey) ?? []
        self.skippedEventIDs = Set(stored)
    }

    func start() {
        // recompute() reads the calendar and settings back: wait until they
        // hold the new values, or the countdown lags one change behind.
        calendar.$events
            .afterStored()
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.recompute() }
            }
            .store(in: &cancellables)

        settings.$eventCountdownEnabled
            .afterStored()
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.recompute() }
            }
            .store(in: &cancellables)

        settings.$eventCountdownThresholdMinutes
            .afterStored()
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.recompute() }
            }
            .store(in: &cancellables)

        recompute()
    }

    func stop() {
        cancellables.removeAll()
        stopTicker()
        presentation = nil
        isDetailPresented = false
    }

    /// The event that the countdown is tracking, if any. Used by hero + agenda
    /// list to keep them in sync with the chip.
    var trackedEvent: CalendarService.Event? {
        guard let id = presentation?.eventID else { return nil }
        return calendar.events.first { $0.id == id }
    }

    func showDetail() {
        guard trackedEvent != nil else { return }
        isDetailPresented = true
    }

    /// Skips an event so the countdown never surfaces it again, then advances to the
    /// next eligible event (or clears the notch if there is none).
    func skip(_ eventID: String) {
        skippedEventIDs.insert(eventID)
        recompute()
        if presentation == nil { isDetailPresented = false }
    }

    func clearDetail() {
        isDetailPresented = false
    }

    private func recompute() {
        guard settings.eventCountdownEnabled else {
            updatePresentation(nil)
            isDetailPresented = false
            return
        }

        let now = Date()
        let threshold = TimeInterval(settings.eventCountdownThresholdMinutes * 60)

        // Prune skipped IDs down to events the calendar still knows about, so the
        // stored set can't grow forever as old events roll off.
        if !skippedEventIDs.isEmpty {
            let present = Set(calendar.events.map(\.id))
            let pruned = skippedEventIDs.intersection(present)
            if pruned != skippedEventIDs { skippedEventIDs = pruned }
        }

        let eligible = calendar.events.filter {
            $0.isCountdownEligible && !skippedEventIDs.contains($0.id)
        }

        let activeEvents = eligible
            .filter { $0.startDate <= now && now < $0.endDate }
            .sorted { $0.endDate < $1.endDate }

        if let active = activeEvents.first {
            let secondsLeft = active.endDate.timeIntervalSince(now)
            updatePresentation(.active(eventID: active.id, secondsUntilEnd: max(0, secondsLeft)))
            return
        }

        let upcoming = eligible
            .filter { $0.startDate > now }
            .sorted { $0.startDate < $1.startDate }

        if let next = upcoming.first {
            let secondsToStart = next.startDate.timeIntervalSince(now)
            if secondsToStart <= threshold {
                updatePresentation(.upcoming(eventID: next.id, secondsUntilStart: secondsToStart))
                return
            }
        }

        updatePresentation(nil)
    }

    private func updatePresentation(_ new: Presentation?) {
        if presentation != new {
            presentation = new
        }
        if new == nil {
            isDetailPresented = false
            stopTicker()
        } else {
            ensureTicker()
        }
    }

    private func ensureTicker() {
        guard ticker == nil else { return }
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.recompute() }
        }
        ticker = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// Developed by Rudra Shah — Author & Creator of NotchLand.
// ─────────────────────────────────────────────────────────────────────────────
