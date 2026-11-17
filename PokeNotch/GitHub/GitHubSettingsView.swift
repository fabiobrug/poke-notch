//
//  GitHubSettingsView.swift
//  PokeNotch
//
//  Connect a GitHub account to earn XP for commits. The Personal Access Token is
//  entered here and stored only in the macOS Keychain — it never leaves the device.
//

import SwiftUI

struct GitHubSettingsView: View {
    @EnvironmentObject var github: GitHubService
    @State private var token = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("GitHub")
                    .font(.title2.weight(.semibold))

                if github.isConnected {
                    connectedCard
                } else {
                    connectCard
                }

                Label {
                    Text("Only commit identifiers and basic repository metadata (to prevent duplicate XP) are stored. Your token is kept in the macOS Keychain.")
                } icon: {
                    Image(systemName: "lock.shield")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var connectCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Not connected").font(.headline)
            Text("Create a Personal Access Token with the **repo** (or **public_repo**) scope and paste it below.")
                .font(.caption)
                .foregroundStyle(.secondary)

            SecureField("Personal Access Token", text: $token)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 360)

            HStack {
                Button("Connect") {
                    let entered = token
                    token = ""
                    Task { await github.connect(token: entered) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(token.trimmingCharacters(in: .whitespaces).isEmpty)

                Link("Create token", destination: URL(string: "https://github.com/settings/tokens/new")!)
                    .font(.caption)
            }

            if let error = github.lastError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(.red)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12).fill(.quaternary.opacity(0.4)))
    }

    private var connectedCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                AsyncImage(url: URL(string: github.avatarURL)) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Image(systemName: "person.crop.circle.fill").resizable().foregroundStyle(.secondary)
                }
                .frame(width: 44, height: 44)
                .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(github.username).font(.headline)
                    Text(lastSyncText).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }

            HStack(spacing: 28) {
                stat("Commits today", "\(github.commitsToday)")
                stat("XP from commits", "\(github.xpFromCommitsToday)")
            }
            HStack(spacing: 28) {
                stat("PRs merged", "\(github.activityTotals.prs)")
                stat("Reviews", "\(github.activityTotals.reviews)")
                stat("Issues closed", "\(github.activityTotals.issues)")
            }
            Text("Merged PRs give big XP and charge the Mega Gauge, reviews train your whole team, closed issues give bonus XP. Wild Pokémon from commits match your repo's language (Rust → Steel, Swift → Flying…).")
                .font(.caption2).foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Button {
                    Task { await github.syncNow() }
                } label: {
                    Label(github.isSyncing ? "Syncing…" : "Sync Now", systemImage: "arrow.clockwise")
                }
                .disabled(github.isSyncing)

                Button("Disconnect", role: .destructive) { github.disconnect() }
            }

            if let error = github.lastError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(.red)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12).fill(.quaternary.opacity(0.4)))
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.weight(.semibold).monospacedDigit())
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
    }

    private var lastSyncText: String {
        guard let date = github.lastSyncAt else { return "Not synced yet" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return "Last sync: \(formatter.localizedString(for: date, relativeTo: Date()))"
    }
}
