//
//  GitHubCommitCheck.swift
//  PokeNotch
//
//  "Why didn't my last commit count?" — looks at the user's latest push on GitHub
//  and names the reason. A commit counts on any branch when it's pushed, made with an
//  email that's on the account, in a repository the token can see, and isn't a merge.
//  `diagnose` is pure (tested); GitHubService fetches its inputs.
//

import Foundation

/// The latest push from the user's events feed (only what the check needs).
nonisolated struct GitHubPushProbe: Codable, Sendable {
    let type: String?
    let createdAt: Date?
    let repo: Repo?
    let payload: Payload?

    enum CodingKeys: String, CodingKey {
        case type, repo, payload
        case createdAt = "created_at"
    }

    nonisolated struct Repo: Codable, Sendable { let name: String }

    nonisolated struct Payload: Codable, Sendable {
        /// The newest commit of the push.
        let head: String?
    }
}

/// A repository the token can open.
nonisolated struct GitHubRepoInfo: Codable, Sendable {
    let fullName: String
    enum CodingKeys: String, CodingKey { case fullName = "full_name" }
}

/// One commit: the email git recorded, and the GitHub account it maps to (nil
/// when that email isn't on any account).
nonisolated struct GitHubCommitDetail: Codable, Sendable {
    let sha: String
    let commit: Info
    let author: Account?

    nonisolated struct Info: Codable, Sendable {
        let author: Person?
        let message: String?
        nonisolated struct Person: Codable, Sendable { let email: String? }
    }

    nonisolated struct Account: Codable, Sendable { let login: String }
}

nonisolated enum GitHubCommitCheck: Equatable, Sendable {
    /// No push in the feed the token can see (nothing pushed, or a private /
    /// organization repository the token can't read).
    case noRecentPush
    /// The token can't open the repository (scope, or organization SSO).
    case cantSeeRepo(repo: String)
    /// The commit's email isn't on any GitHub account.
    case emailNotLinked(repo: String, email: String)
    /// The commit belongs to another account.
    case otherAccount(repo: String, login: String)
    /// Merges don't count.
    case merge(repo: String)
    /// GitHub didn't show the commit yet.
    case notVisibleYet(repo: String)
    /// It counts (or already did).
    case counts(repo: String)
    case failed(String)

    /// Pure reasoning from what GitHub returned.
    static func diagnose(push: GitHubPushProbe?, repo: GitHubRepoInfo?, commit: GitHubCommitDetail?,
                         username: String) -> GitHubCommitCheck {
        guard let push, let repoName = push.repo?.name else { return .noRecentPush }
        guard repo != nil else { return .cantSeeRepo(repo: repoName) }
        guard let commit else { return .notVisibleYet(repo: repoName) }
        guard let account = commit.author else {
            return .emailNotLinked(repo: repoName, email: commit.commit.author?.email ?? "?")
        }
        if account.login.lowercased() != username.lowercased() {
            return .otherAccount(repo: repoName, login: account.login)
        }
        if commit.commit.message?.hasPrefix("Merge ") == true { return .merge(repo: repoName) }
        return .counts(repo: repoName)
    }

    /// Whether it's good news.
    var isOK: Bool { if case .counts = self { true } else { false } }

    /// What to tell the player.
    var message: String {
        switch self {
        case .noRecentPush:
            return "GitHub shows no recent push from you that this token can see. Did you `git push`? Commits only on your Mac don't count. If the repository is private or belongs to an organization, the token needs the **repo** scope, and for an organization with SSO, authorize the token for it (GitHub ▸ Settings ▸ Tokens ▸ Configure SSO)."
        case .cantSeeRepo(let repo):
            return "Your token can't open **\(repo)**. Give it the **repo** scope. If the repository belongs to an organization with SSO, authorize the token for it (GitHub ▸ Settings ▸ Tokens ▸ Configure SSO)."
        case .emailNotLinked(let repo, let email):
            return "Your last commit in \(repo) was made with **\(email)**, which isn't on your GitHub account, so GitHub can't tell it's yours. Add it in GitHub ▸ Settings ▸ Emails, or set `git config --global user.email` to an email that's there. Commits already made count once the email is added."
        case .otherAccount(let repo, let login):
            return "Your last commit in \(repo) belongs to **@\(login)** on GitHub, not to this account. Check `git config user.email`."
        case .merge(let repo):
            return "Your last commit in \(repo) is a merge. Merges don't count, but the commits they bring do."
        case .notVisibleYet(let repo):
            return "GitHub doesn't show your last commit in \(repo) yet. Try **Sync Now** in a few minutes."
        case .counts(let repo):
            return "Your last commit in \(repo) counts, on whatever branch it is. If you don't see the EXP yet, click **Sync Now**."
        case .failed(let reason):
            return "Couldn't check: \(reason)"
        }
    }
}
