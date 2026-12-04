//
//  GeneralSettingsView.swift
//  PokeNotch
//
//  Developed by Rudra Shah — Author & Creator of NotchLand.
//  Copyright © 2026 Rudra Shah. All rights reserved.
//

import SwiftUI

struct GeneralSettingsView: View {
    @EnvironmentObject var settings: NotchSettings
    @EnvironmentObject var focusMode: FocusModeController
    /// The PokéDock's saved preferences (it lives in the Pokétch state).
    @ObservedObject private var poketch = PoketchHub.shared
    @State private var confirmingReset = false

    var body: some View {
        Form {
            Section {
                Toggle("Show PokeNotch", isOn: $settings.showNotch)
                Toggle("Launch at Login", isOn: $settings.launchAtLogin)
            }

            Section("Features") {
                Toggle("AirDrop", isOn: $settings.airDropEnabled)
                Text("Drag files onto the notch to AirDrop them.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("PokéDock") {
                Toggle("Show the PokéDock", isOn: Binding(
                    get: { poketch.state.dock.enabled },
                    set: { on in
                        if let dock = PokeDockController.shared { dock.setEnabled(on) } else { poketch.updateDock { $0.enabled = on } }
                    }
                ))
                Text("PokeNotch's own Dock at the bottom of the screen, with your apps and the Pokétch widgets. Turning it off puts the macOS Dock back exactly as it was.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Toggle("Hide the macOS Dock while the PokéDock runs", isOn: Binding(
                    get: { poketch.state.dock.macDock == .hidden },
                    set: { hide in PokeDockController.shared?.setMacDock(hide ? .hidden : .unchanged) }
                ))
                .disabled(!poketch.state.dock.enabled)
                Toggle("Auto-hide the PokéDock", isOn: Binding(
                    get: { poketch.state.dock.autoHide },
                    set: { on in poketch.updateDock { $0.autoHide = on } }
                ))
                .disabled(!poketch.state.dock.enabled)
                Picker("Show the PokéDock on", selection: Binding(
                    get: { poketch.state.dock.screens },
                    set: { choice in poketch.updateDock { $0.screens = choice } }
                )) {
                    ForEach(DockScreens.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                .disabled(!poketch.state.dock.enabled)
                Button("Look & More Settings…") { PokeDockController.shared?.open(.settings, anchorX: nil) }
                    .disabled(!poketch.state.dock.enabled)
            }

            Section("Focus") {
                LabeledContent("Focus Detection") {
                    Text(focusDetectionLabel)
                        .foregroundStyle(focusDetectionColor)
                }

                LabeledContent("Current Focus") {
                    Text(focusMode.isFocusActive ? "On" : "Off")
                        .foregroundStyle(focusMode.isFocusActive ? .blue : .secondary)
                }

                Button("Restart Focus Monitor") {
                    focusMode.stop()
                    focusMode.start()
                }
            }

            Section("Something Not Working?") {
                Button("Restart PokeNotch") { AppRestart.now() }
                Text("Quits PokeNotch and opens it again, just like quitting it yourself. Your game stays as it is.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Reset Settings to Default…") { confirmingReset = true }
                Text("Puts the notch's settings back as they came: showing it, its size, behavior, look, AirDrop and the calendar countdown. Your game, the PokéDock, your GitHub token, Launch at Login and the macOS permissions stay as they are.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .alert("Reset the settings to default?", isPresented: $confirmingReset) {
            Button("Reset", role: .destructive) {
                settings.resetPreferencesToDefaults()
                WindowManager.matchHardwareNotch(settings)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only the notch's settings change. Your game, your Pokémon, the PokéDock, your GitHub token and the macOS permissions are kept.")
        }
    }

    private var focusDetectionLabel: String {
        switch focusMode.authorizationStatus {
        case .monitoring: "Listening"
        case .stopped: "Stopped"
        }
    }

    private var focusDetectionColor: Color {
        switch focusMode.authorizationStatus {
        case .monitoring: .green
        case .stopped: .secondary
        }
    }
}

#if DEBUG
#Preview("General Settings") {
    NotchPreviewContainer {
        GeneralSettingsView()
            .frame(width: 510, height: 520)
    }
}
#endif

// ─────────────────────────────────────────────────────────────────────────────
// Developed by Rudra Shah — Author & Creator of NotchLand.
// ─────────────────────────────────────────────────────────────────────────────
