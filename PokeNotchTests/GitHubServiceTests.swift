//
//  GitHubServiceTests.swift
//  PokeNotchTests
//

import Foundation
import Testing
@testable import PokeNotch

private func decodeEvents(_ json: String) throws -> [GitHubEvent] {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return try decoder.decode([GitHubEvent].self, from: Data(json.utf8))
}

private let eventsJSON = """
[
  {
    "type": "PushEvent",
    "created_at": "2026-01-10T12:00:00Z",
    "repo": {"name": "kizz/poke-notch"},
    "payload": {"commits": [
      {"sha": "aaa111", "message": "Add feature", "author": {"name": "Kizz", "email": "k@x.com"}},
      {"sha": "bbb222", "message": "Merge pull request #3", "author": {"name": "Kizz", "email": "k@x.com"}},
      {"sha": "ccc333", "message": "Bump deps", "author": {"name": "dependabot[bot]", "email": "bot@x.com"}}
    ]}
  },
  {
    "type": "WatchEvent",
    "created_at": "2026-01-10T11:00:00Z",
    "repo": {"name": "kizz/other"},
    "payload": {}
  },
  {
    "type": "PushEvent",
    "created_at": "2026-01-09T09:00:00Z",
    "repo": {"name": "kizz/poke-notch"},
    "payload": {"commits": [
      {"sha": "ddd444", "message": "Fix bug", "author": {"name": "Kizz", "email": "k@x.com"}}
    ]}
  }
]
"""

struct GitHubCommitProcessorTests {
    @Test func extractsOnlyPushEventCommits() throws {
        let events = try decodeEvents(eventsJSON)
        let commits = GitHubCommitProcessor.commits(from: events)
        // 3 from first push + 1 from second push; WatchEvent contributes none.
        #expect(commits.count == 4)
        #expect(commits.map(\.sha).contains("aaa111"))
        #expect(commits.first(where: { $0.sha == "aaa111" })?.repository == "kizz/poke-notch")
    }

    @Test func skipsMergesAndBotsAndDuplicates() throws {
        let events = try decodeEvents(eventsJSON)
        let commits = GitHubCommitProcessor.commits(from: events)
        let awardable = GitHubCommitProcessor.newAwardable(commits: commits, processedSHAs: [])
        // aaa111 + ddd444; bbb222 (merge) and ccc333 (bot) excluded.
        #expect(Set(awardable.map(\.sha)) == ["aaa111", "ddd444"])
    }

    @Test func sameSHANeverAwardedTwice() throws {
        let events = try decodeEvents(eventsJSON)
        let commits = GitHubCommitProcessor.commits(from: events)
        // aaa111 already processed -> only ddd444 remains.
        let awardable = GitHubCommitProcessor.newAwardable(commits: commits, processedSHAs: ["aaa111"])
        #expect(awardable.map(\.sha) == ["ddd444"])
    }

    @Test func botDetection() {
        #expect(GitHubCommitProcessor.isBot("dependabot[bot]"))
        #expect(GitHubCommitProcessor.isBot("github-actions"))
        #expect(!GitHubCommitProcessor.isBot("Kizz"))
    }
}

/// The search/commits path is the real source of commit XP (the events feed omits
/// the commit list). These verify decoding (incl. fractional-second dates) + mapping.
struct GitHubSearchTests {
    private let searchJSON = """
    {
      "total_count": 2,
      "items": [
        {
          "sha": "abc123",
          "commit": {
            "message": "feat: teams",
            "author": {"name": "Kizz", "email": "k@x.com", "date": "2026-09-03T15:14:54.000-03:00"}
          },
          "repository": {"full_name": "kizzcross/poke-notch"}
        },
        {
          "sha": "def456",
          "commit": {
            "message": "Merge pull request #7",
            "author": {"name": "Kizz", "email": "k@x.com", "date": "2026-09-03T12:00:00Z"}
          },
          "repository": {"full_name": "kizzcross/ridedeck"}
        }
      ]
    }
    """

    @Test func decodesFractionalAndPlainDates() throws {
        let result = try GitHubClient.makeDecoder().decode(GitHubCommitSearch.self, from: Data(searchJSON.utf8))
        #expect(result.totalCount == 2)
        #expect(result.items.count == 2)
        // The fractional-second date must decode (the stock .iso8601 strategy fails here).
        #expect(result.items[0].commit.author.date != nil)
        #expect(result.items[0].repository.fullName == "kizzcross/poke-notch")
    }

    @Test func mapsAndFiltersSearchCommits() throws {
        let result = try GitHubClient.makeDecoder().decode(GitHubCommitSearch.self, from: Data(searchJSON.utf8))
        let commits = GitHubCommitProcessor.commits(fromSearch: result.items)
        #expect(commits.count == 2)
        #expect(commits.first?.repository == "kizzcross/poke-notch")

        // The merge commit is filtered from awardable; the feature commit remains.
        let awardable = GitHubCommitProcessor.newAwardable(commits: commits, processedSHAs: [])
        #expect(awardable.map(\.sha) == ["abc123"])
    }
}
