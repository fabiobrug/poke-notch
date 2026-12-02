//
//  GitHubCommitCheck.swift
//  PokeNotch
//
//  "Why didn't my last commit count?" — looks at the user's latest push on GitHub
//  and names the reason, since GitHub's commit search (what PokeNotch counts from)
//  only finds a commit when it's pushed, on the default branch, made with an email
//  that's on the account, in a repository the token can see, and indexed.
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
        /// "refs/heads/main".
        let ref: String?
        /// The newest commit of the push.
        let head: String?
    }

    var branch: String? {
        guard let ref = payload?.ref else { return nil }
        return ref.hasPrefix("refs/heads/") ? String(ref.dropFirst("refs/heads/".count)) : ref
    }
}

/// A repository's default branch and whether it's a fork (forks aren't searched).
nonisolated struct GitHubRepoInfo: Codable, Sendable {
    let fullName: String
    let defaultBranch: String
    let fork: Bool?

    enum CodingKeys: String, CodingKey {
        case fork
        case fullName = "full_name"
        case defaultBranch = "default_branch"
    }
}

/// One commit: the email git recorded, and the GitHub account it maps to (nil
/// when that email isn't on any account).
nonisolated struct GitHubCommitDetail: Codable, Sendable {
    let sha: String
    let commit: Info
    let author: Account?

    nonisolated struct Info: Codable, Sendable {
        let author: Person?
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
    case notDefaultBranch(repo: String, branch: String, defaultBranch: String)
    case fork(repo: String)
    /// The commit's email isn't on any GitHub account.
    case emailNotLinked(repo: String, email: String)
    /// The commit belongs to another account.
    case otherAccount(repo: String, login: String)
    /// GitHub's search hasn't indexed it yet.
    case notIndexedYet(repo: String)
    /// It's in GitHub's search: it counts (or already did).
    case counts(repo: String)
    case failed(String)

    /// Pure reasoning from what GitHub returned.
    static func diagnose(push: GitHubPushProbe?, repo: GitHubRepoInfo?, commit: GitHubCommitDetail?,
                         inSearch: Bool, username: String) -> GitHubCommitCheck {
        guard let push, let repoName = push.repo?.name else { return .noRecentPush }
        guard let repo else { return .cantSeeRepo(repo: repoName) }
        if let branch = push.branch, branch != repo.defaultBranch {
            return .notDefaultBranch(repo: repoName, branch: branch, defaultBranch: repo.defaultBranch)
        }
        if inSearch { return .counts(repo: repoName) }
        if repo.fork == true { return .fork(repo: repoName) }
        if let commit {
            guard let account = commit.author else {
                return .emailNotLinked(repo: repoName, email: commit.commit.author?.email ?? "?")
            }
            if account.login.lowercased() != username.lowercased() {
                return .otherAccount(repo: repoName, login: account.login)
            }
        }
        return .notIndexedYet(repo: repoName)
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
        case .notDefaultBranch(let repo, let branch, let defaultBranch):
            return "Your last push went to the **\(branch)** branch of \(repo). GitHub only searches the default branch (**\(defaultBranch)**), so those commits count once they're merged there."
        case .fork(let repo):
            return "**\(repo)** is a fork, and GitHub's commit search skips forks. Commits there don't count."
        case .emailNotLinked(let repo, let email):
            return "Your last commit in \(repo) was made with **\(email)**, which isn't on your GitHub account, so GitHub can't tell it's yours. Add it in GitHub ▸ Settings ▸ Emails, or set `git config --global user.email` to an email that's there. Commits already made count once the email is added."
        case .otherAccount(let repo, let login):
            return "Your last commit in \(repo) belongs to **@\(login)** on GitHub, not to this account. Check `git config user.email`."
        case .notIndexedYet(let repo):
            return "Your last push to \(repo) looks right, but GitHub's search doesn't list it yet. That can take a few minutes: try **Sync Now** in a bit."
        case .counts(let repo):
            return "Your last commit in \(repo) is in GitHub's search, so it counts. If you don't see the EXP yet, click **Sync Now**."
        case .failed(let reason):
            return "Couldn't check: \(reason)"
        }
    }
}
