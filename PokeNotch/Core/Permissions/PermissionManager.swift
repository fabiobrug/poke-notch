//
//  PermissionManager.swift
//  PokeNotch
//
//  Detects, explains, and requests the macOS privacy permissions PokeNotch needs —
//  contextually, never all at once on first launch. Keyboard character counting
//  uses a listen-only event tap, which macOS gates behind Input Monitoring.
//

import AppKit
import ApplicationServices
import Combine
import Foundation
import IOKit.hid
import os

@MainActor
final class PermissionManager: ObservableObject {
    enum Status: Equatable {
        case granted
        case denied
        case notDetermined
    }

    @Published private(set) var inputMonitoring: Status = .notDetermined
    @Published private(set) var accessibility: Status = .notDetermined

    /// Keyboard counting works if EITHER permission is granted (a CGEvent session
    /// tap is authorized by Accessibility; a listen-only tap by Input Monitoring).
    var keyboardGranted: Bool {
        accessibility == .granted || inputMonitoring == .granted
    }

    init() {
        refresh()
    }

    func refresh() {
        inputMonitoring = Self.inputMonitoringStatus()
        accessibility = AXIsProcessTrusted() ? .granted : .notDetermined
    }

    // MARK: - Input Monitoring (for keyboard character counting)

    static func inputMonitoringStatus() -> Status {
        switch IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) {
        case kIOHIDAccessTypeGranted: return .granted
        case kIOHIDAccessTypeDenied: return .denied
        default: return .notDetermined
        }
    }

    /// Prompts for Input Monitoring (adds the app to the list). Returns whether it
    /// is granted afterward. Safe to call repeatedly.
    @discardableResult
    func requestInputMonitoring() -> Bool {
        let granted = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        refresh()
        Log.keyboard.info("input monitoring request -> granted=\(granted)")
        return granted
    }

    func openInputMonitoringSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")
    }

    // MARK: - Accessibility (for media-key HUD, inherited)

    /// Prompts for Accessibility, optionally showing the system dialog.
    func requestAccessibility(prompt: Bool = true) {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
        refresh()
    }

    func openAccessibilitySettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    // MARK: -

    private func open(_ urlString: String) {
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }
}
