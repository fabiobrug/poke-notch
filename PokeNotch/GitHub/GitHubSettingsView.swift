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
                } else if github.isUnlocking || github.isTokenBlocked {
                    blockedCard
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

    /// The token is saved but macOS hasn't let the app read it.
    private var blockedCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(github.isUnlocking ? "Waiting for macOS" : "Your token is safe, but macOS blocked it").font(.headline)
            Text("This happens after PokeNotch changes version. Commits aren't counting right now. Click **Try Again**, type your Mac's password and choose **Always Allow**. The last 7 days are counted as soon as it's back.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(github.isUnlocking ? "Waiting…" : "Try Again") {
                Task { await github.unlock(retry: true) }
            }
            .buttonStyle(.borderedProminent)
            .disabled(github.isUnlocking)
            Divider()
            Text("Or paste a new token:").font(.caption).foregroundStyle(.secondary)
            tokenEntry
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12).fill(.quaternary.opacity(0.4)))
    }

    @ViewBuilder private var tokenEntry: some View {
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

            Link("Create token", destination: Self.newTokenURL)
                .font(.caption)
        }

        if !github.isConnected, let error = github.lastError {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .font(.caption).foregroundStyle(.red)
        }
    }

    private var connectCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Not connected").font(.headline)
            Text("Create a token (classic) with the **repo** scope and paste it below. **Create token** opens GitHub with it already ticked. **repo** is needed for commits in private repositories.")
                .font(.caption)
                .foregroundStyle(.secondary)

            tokenEntry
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

            if let warning = github.tokenAccess.warning {
                Label {
                    Text(.init(warning)).fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.bubble.fill")
                }
                .font(.caption).foregroundStyle(.orange)
                tokenEntry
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

            if github.isConnected {
                HStack(spacing: 10) {
                    Button {
                        Task { await github.checkLastCommit() }
                    } label: {
                        Label(github.isCheckingCommit ? "Checking…" : "Check my last commit", systemImage: "stethoscope")
                    }
                    .disabled(github.isCheckingCommit)
                    Text("Looks at your latest push on GitHub and says why it does or doesn't count.")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                if let check = github.commitCheck {
                    Label {
                        Text(.init(check.message)).fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: check.isOK ? "checkmark.seal.fill" : "exclamationmark.bubble.fill")
                    }
                    .font(.caption)
                    .foregroundStyle(check.isOK ? Color.green : Color.orange)
                }
            }

            DisclosureGroup("A commit didn't count?") {
                VStack(alignment: .leading, spacing: 4) {
                    Text("• It has to be **pushed** to GitHub: commits only on your Mac don't count.")
                    Text("• It has to be on the repository's **default branch** (usually main). GitHub only searches there, so a branch counts once it's merged.")
                    Text("• Your git email (`git config user.email`) has to be one of the emails on your GitHub account, or GitHub can't tell the commit is yours.")
                    Text("• In a **private** repository, the token needs the **repo** scope. Use a **classic** token: a fine-grained one only sees one owner's repositories.")
                    Text("• In an **organization** that uses SSO, authorize the token for it: GitHub ▸ Settings ▸ Developer settings ▸ Tokens (classic) ▸ **Configure SSO**.")
                    Text("• GitHub's search can take a few minutes to see a new commit. PokeNotch checks every 10 minutes; **Sync Now** checks right away.")
                }
                .font(.caption2).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
            }
            .font(.caption)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12).fill(.quaternary.opacity(0.4)))
    }

    /// GitHub's "new token (classic)" page with the repo scope ticked and a name filled in.
    static let newTokenURL = URL(string: "https://github.com/settings/tokens/new?scopes=repo&description=PokeNotch")!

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
