//
//  ProductivitySettingsView.swift
//  PokeNotch
//
//  Controls the productivity XP sources. Keyboard tracking is opt-in and its
//  permission is requested here, contextually — never on first launch.
//

import AppKit
import SwiftData
import SwiftUI

struct ProductivitySettingsView: View {
    @EnvironmentObject var game: GameStore
    @EnvironmentObject var keyboard: KeyboardController
    @EnvironmentObject var settings: NotchSettings

    @State private var keyboardEnabled = false
    @State private var showResetConfirm = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Productivity")
                    .font(.title2.weight(.semibold))

                keyboardCard

                Text("GitHub commit XP is configured in the GitHub section.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                dangerZone
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear(perform: reload)
    }

    private var keyboardCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(get: { keyboardEnabled }, set: setKeyboard)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Keyboard XP").font(.headline)
                    Text("Earn XP as you type.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)

            Label {
                Text("PokeNotch only counts keyboard activity. It never records what you type.")
            } icon: {
                Image(systemName: "lock.shield")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            if keyboardEnabled {
                permissionRow
                Divider()
                HStack {
                    Text("Rate")
                    Spacer()
                    Text("1 XP per \(XPService.charactersPerXP) characters")
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12).fill(.quaternary.opacity(0.4)))
    }

    @ViewBuilder private var permissionRow: some View {
        if keyboard.isActive {
            Label("Counting your keystrokes", systemImage: "checkmark.seal.fill")
                .font(.caption).foregroundStyle(PokeColors.success)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Label("Grant permission so PokeNotch can count keystrokes",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(.orange)
                    Spacer()
                    Button("Start") { keyboard.recheck() }.controlSize(.small)
                }
                HStack(spacing: 8) {
                    Button("Open Accessibility") { keyboard.permissions.openAccessibilitySettings() }
                        .controlSize(.small)
                    Button("Open Input Monitoring") { keyboard.permissions.openInputMonitoringSettings() }
                        .controlSize(.small)
                }
                Text("Enable **PokeNotch** under System Settings ▸ Privacy & Security ▸ Accessibility (or Input Monitoring), then click Start. If it still won't count, quit and reopen PokeNotch.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private var dangerZone: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            Text("Danger Zone").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text("Deletes all your Pokémon and progress. You'll choose a new starter.")
                .font(.caption2).foregroundStyle(.secondary)
            Button("Reset account…", role: .destructive) { showResetConfirm = true }
                .controlSize(.regular)
                .confirmationDialog(
                    "Reset your account? This permanently deletes every Pokémon and all progress.",
                    isPresented: $showResetConfirm,
                    titleVisibility: .visible
                ) {
                    Button("Reset everything", role: .destructive) { resetAccount() }
                    Button("Cancel", role: .cancel) {}
                }
        }
        .padding(.top, 4)
    }

    // MARK: - Actions

    private func resetAccount() {
        game.resetAccount()
        // Replay onboarding → starter selection.
        settings.hasCompletedOnboarding = false
    }

    private func reload() {
        keyboardEnabled = game.xp.gameSettings().keyboardTrackingEnabled
        keyboard.permissions.refresh()
    }

    private func setKeyboard(_ enabled: Bool) {
        keyboardEnabled = enabled
        keyboard.setEnabled(enabled)
    }
}
