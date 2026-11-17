//
//  GameStore+GitHub.swift
//  PokeNotch
//
//  Rewards for GitHub work beyond commits (each item counted once):
//   • Pull request merged — a big XP bonus, a heavy raid hit, Mega Gauge, 1 Candy.
//   • Review given — the whole team trains together (shared XP), 1 Candy.
//   • Issue closed — bonus XP and 1 Candy.
//

import Combine
import Foundation
import os

extension GameStore {
    /// XP multiples of one commit for each kind.
    static let pullRequestXPMultiple = 3.0
    static let issueXPMultiple = 1.5
    /// Each team member's XP for a review.
    static let reviewTeamXP = 40

    func noteCommitRepository(_ repository: String) {
        guard extras.state.gitHub.lastRepo != repository else { return }
        extras.update { $0.gitHub.lastRepo = repository }
    }

    /// Awards one PR / review / issue (idempotent by item id). Returns true if new.
    @discardableResult
    func awardGitHubActivity(_ kind: GitHubActivityKind, itemID: Int, repository: String? = nil) -> Bool {
        let key = kind.key(itemID: itemID)
        guard !extras.state.gitHub.processed.contains(key) else { return false }
        let commitXP = Double(xp.gameSettings().xpPerCommit)
        extras.update {
            $0.gitHub.processed.insert(key)
            $0.candy += 1
            switch kind {
            case .pullRequestMerged:
                $0.gitHub.prsMerged += 1
                $0.log { $0.prsMerged += 1 }
            case .review:
                $0.gitHub.reviews += 1
                $0.log { $0.reviews += 1 }
            case .issueClosed:
                $0.gitHub.issuesClosed += 1
                $0.log { $0.issuesClosed += 1 }
            }
        }
        switch kind {
        case .pullRequestMerged:
            awardBonus(Int(commitXP * Self.pullRequestXPMultiple), metadata: key)
            applyRaidDamage(chars: 0, commits: 3)
            fillMegaGauge(pullRequests: 1)
            celebrateCommit()
            if let repository { noteCommitRepository(repository) }
        case .review:
            for member in homeTeam() { xp.grant(xp: Self.reviewTeamXP, to: member) }
            awardBonus(0, metadata: key)
        case .issueClosed:
            awardBonus(Int(commitXP * Self.issueXPMultiple), metadata: key)
        }
        objectWillChange.send()
        Log.github.info("github \(kind.rawValue, privacy: .public) rewarded")
        return true
    }

    /// Encounter habitat from the repo you last committed to.
    func habitatLanguage() -> String? {
        guard let repo = extras.state.gitHub.lastRepo,
              let language = extras.state.gitHub.repoLanguages[repo], !language.isEmpty else { return nil }
        return language
    }
}
