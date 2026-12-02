//
//  GameStore+LeagueRecord.swift
//  PokeNotch
//
//  Books every League fight into your record (LeagueRecord.swift).
//

import Foundation

extension GameStore {
    var career: CareerRecord { network.career }

    /// Next to extras.json, never inside it.
    var fightLog: FightLog { FightLog(url: extras.fightLogURL, readOnly: extras.isUserSaveUnderTests) }

    /// Adds a finished fight to the file, the totals and your fame.
    func recordFight(_ region: GymRegion, foe: LeagueFoe, kind: LeagueChallengeKind, won: Bool, manual: Bool, pdl: Int,
                     rank: LeagueRank, detail: FightDetail? = nil, now: Date = Date()) {
        importFightHistoryIfNeeded()
        var fight = LeagueFight(date: now, region: region.rawValue, foe: foe.fullName, sprite: foe.sprite, kind: kind,
                                won: won, manual: manual, pdl: pdl, rank: rank)
        fight.foeLevel = foe.level
        fight.teamLevel = leagueTeamLevel()
        fight.stars = foe.stars
        fight.rivalID = foe.rivalID
        fight.left = detail?.left
        fight.team = detail?.team
        fight.mvp = detail?.mvp
        fight.knockouts = detail?.knockouts
        fight.chance = detail?.chance
        fight.reason = detail?.reason
        fightLog.append([fight])
        extras.update { $0.leagueNetwork.career.add(fight) }
        announceFame(region, now: now)
    }

    /// A tier reached for the first time is news, and part of your story.
    private func announceFame(_ region: GymRegion, now: Date) {
        let tier = career.tier
        guard tier.rawValue > career.bestTier else { return }
        extras.update { $0.leagueNetwork.career.bestTier = tier.rawValue }
        addLegacy(region, "The world calls you a \(tier.title) now (\(career.wins)–\(career.losses)).", now: now)
        addNews(region, "\(trainerName) is a \(tier.title)!", personal: true, now: now)
        postLeagueToast(LeagueToast(region: region, text: "You're a \(tier.title)!", sprite: trainerSpriteID, tone: .good))
    }

    /// Once: the fights from before the record was kept (each region remembered its
    /// last eight), plus older ones that only survive as totals. Fights already in
    /// the file count too, so the totals can always be rebuilt from it (an older
    /// version of the app drops them when it saves).
    func importFightHistoryIfNeeded() {
        guard !career.imported else { return }
        let logged = fightLog.all()
        let since = logged.last?.date ?? .distantPast
        var missing: [LeagueFight] = []
        var wins = 0, losses = 0
        for region in GymRegion.allCases {
            let r = regionLeague(region)
            wins += r.wins
            losses += r.losses
            for old in r.recent where old.date > since {
                // The level and stars weren't kept.
                var fight = LeagueFight(date: old.date, region: region.rawValue, foe: old.foeName, sprite: old.foeSprite,
                                        kind: old.kind, won: old.won, manual: old.manual, pdl: old.pdlDelta, rank: r.rank)
                if old.kind == .rival { fight.rivalID = network.rivals.first { old.foeName.hasSuffix($0.name) }?.id }
                missing.append(fight)
            }
        }
        missing.sort { $0.date < $1.date }
        let fights = logged + missing
        var record = CareerRecord()
        for fight in fights { record.add(fight) }
        let knownWins = record.wins, knownLosses = record.losses
        record.wins = max(wins, knownWins)
        record.losses = max(losses, knownLosses)
        record.fame = max(0, record.fame + (record.wins - knownWins) * 2 - (record.losses - knownLosses) * 3)
        record.bestStreak = max(record.bestStreak, network.bestStreak)
        if let region = leagueCareer { record.streak = regionLeague(region).streak }
        // Rank-ups weren't kept as fights: they come from the saved counters.
        let rankUps = fights.filter { $0.kind == .promotion && $0.won }
        let titles = network.titlesWon - rankUps.filter { $0.rank == .eliteFour }.count
        let seats = network.promotions - rankUps.count - titles
        record.fame += max(0, titles) * 150 + max(0, seats) * 60
        if network.titlesWon > 0 {
            record.highestRank = .champion
            var regions = network.lostTitles
            if let region = leagueCareer, regionLeague(region).rank == .champion { regions.insert(region.rawValue) }
            for region in regions where record.belts[region] == nil { record.belts[region] = 1 }
        } else if network.promotions > 0 {
            record.highestRank = max(record.highestRank, .eliteFour)
        }
        record.bestTier = record.tier.rawValue
        record.imported = true
        fightLog.append(missing)
        extras.update { $0.leagueNetwork.career = record }
    }
}

extension FightDetail {
    /// How a hand-fought battle ended.
    @MainActor
    init(session: BattleSession) {
        let mine = session.team(.player)
        team = mine.count
        left = mine.filter { !$0.isFainted }.count
        if let best = session.knockouts.max(by: { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }),
           mine.indices.contains(best.key) {
            mvp = mine[best.key].name
            knockouts = best.value
        }
    }
}
