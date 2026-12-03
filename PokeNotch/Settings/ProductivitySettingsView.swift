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
    @State private var soundEnabled = true
    @State private var pendingImport: SaveArchive?
    @State private var saveMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Productivity")
                    .font(.title2.weight(.semibold))

                keyboardCard

                Text("GitHub commit XP is configured in the GitHub section.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                soundCard
                saveDataCard

                newGameCard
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
                Text("Turn **PokeNotch** on under System Settings ▸ Privacy & Security ▸ Input Monitoring (and Accessibility, if it's listed). Already on? Turn it **off and on again**: macOS can forget it after an update. If it still won't count, quit and reopen PokeNotch.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private var soundCard: some View {
        Toggle(isOn: Binding(get: { soundEnabled }, set: setSound)) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Pokémon cries").font(.headline)
                Text("Your partner cries when it levels up, evolves, hatches or Mega Evolves, and when you catch something.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .toggleStyle(.switch)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12).fill(.quaternary.opacity(0.4)))
    }

    private var saveDataCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Save data").font(.headline)
            Text("Export your whole game (Pokémon, badges, eggs, progress) to a .pokenotch file, or restore one. PokeNotch also keeps a copy of each of the last 7 days. Tokens and typed text are never part of a save.")
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Button("Export Save…", action: exportSave)
                Button("Import Save…", action: chooseImport)
                Button("Show Backups") {
                    let folder = AppPaths.applicationSupport.appendingPathComponent("SaveBackups", isDirectory: true)
                    AppPaths.ensureDirectory(folder)
                    NSWorkspace.shared.activateFileViewerSelecting([folder])
                }
            }
            .controlSize(.small)
            if let saveMessage {
                Text(saveMessage).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(.quaternary.opacity(0.4)))
        .confirmationDialog(
            "Replace your current game with this save?",
            isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } }),
            titleVisibility: .visible
        ) {
            Button("Replace my game", role: .destructive) {
                if let archive = pendingImport { game.importSave(archive) }
                saveMessage = "Save restored. Your previous game was backed up to SaveBackups."
                pendingImport = nil
            }
            Button("Cancel", role: .cancel) { pendingImport = nil }
        } message: {
            if let archive = pendingImport {
                Text("\(archive.pokemon.count) Pokémon, exported \(archive.exportedAt.formatted(date: .abbreviated, time: .shortened)). Your current game is backed up first.")
            }
        }
    }

    private func exportSave() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "PokeNotch \(DayKey.string(for: Date())).\(SaveArchive.fileExtension)"
        panel.canCreateDirectories = true
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try game.exportSave(to: url)
            saveMessage = "Saved \(game.allOwned().count) Pokémon to \(url.lastPathComponent)."
        } catch {
            saveMessage = "Export failed: \(error.localizedDescription)"
        }
    }

    private func chooseImport() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            pendingImport = try SaveArchive.decode(Data(contentsOf: url))
        } catch {
            saveMessage = error.localizedDescription
        }
    }

    private func setSound(_ enabled: Bool) {
        soundEnabled = enabled
        game.xp.gameSettings().soundEnabled = enabled
        game.save()
    }

    private var newGameCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            Text("New game").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text("Start over from zero and choose a new starter. Your current game is backed up first. Your settings and PokéDock stay.")
                .font(.caption2).foregroundStyle(.secondary)
            Button("Start a new game…", role: .destructive) { showResetConfirm = true }
                .controlSize(.regular)
                .confirmationDialog(
                    "Start a new game?",
                    isPresented: $showResetConfirm,
                    titleVisibility: .visible
                ) {
                    Button("Start a new game", role: .destructive) { resetAccount() }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("You'll have no Pokémon, badges or progress. Your current game is saved to SaveBackups first, and Import Save brings it back.")
                }
        }
        .padding(.top, 4)
    }

    // MARK: - Actions

    private func resetAccount() {
        guard game.resetAccount() else {
            saveMessage = "Nothing was changed: your game couldn't be backed up. Try Export Save first."
            return
        }
        saveMessage = "Your previous game is in SaveBackups. Import Save brings it back."
        // Replay onboarding → starter selection.
        settings.hasCompletedOnboarding = false
    }

    private func reload() {
        keyboardEnabled = game.xp.gameSettings().keyboardTrackingEnabled
        soundEnabled = game.xp.gameSettings().soundEnabled
        keyboard.permissions.refresh()
    }

    private func setKeyboard(_ enabled: Bool) {
        keyboardEnabled = enabled
        keyboard.setEnabled(enabled)
    }
}
