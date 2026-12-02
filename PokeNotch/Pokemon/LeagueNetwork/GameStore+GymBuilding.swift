//
//  GameStore+GymBuilding.swift
//  PokeNotch
//
//  Your gym's prize money and what you build with it, the garden's candy, and
//  what happens to all of it when you move to another region.
//  Rules: GymBuilding.swift.
//

import Combine
import Foundation

extension GameStore {

    /// Your current gym (nil before your career starts).
    var gymBuild: GymBuild? { leagueCareer.map { regionLeague($0).build } }

    /// Stars you've brought from the gyms you left.
    var heritageStars: Int { network.heritageStars }

    // MARK: Prize money

    /// What a fight like this pays in `region` right now.
    func gymPrize(_ region: GymRegion, kind: LeagueChallengeKind, won: Bool) -> Int {
        let r = regionLeague(region)
        return GymBuilding.prize(kind: kind, won: won, rank: r.rank, reputation: r.reputation, build: r.build,
                                 heritage: heritageStars)
    }

    func earnPrize(_ region: GymRegion, _ amount: Int) {
        guard amount > 0 else { return }
        updateRegion(region) { s in
            s.build.funds += amount
            s.build.earned += amount
        }
    }

    /// Gyms from before prize money: paid once for the fights they've had.
    func settleGymBackPay(now: Date = Date()) {
        guard let region = leagueCareer else { return }
        let r = regionLeague(region)
        guard !r.build.settled else { return }
        let amount = GymBuilding.backPay(wins: r.wins, losses: r.losses)
        updateRegion(region) { $0.build.settled = true }
        guard amount > 0 else { return }
        earnPrize(region, amount)
        addNews(region, "Your gym's prize money so far: \(GymBuilding.money(amount)). Time to build!", personal: true, now: now)
    }

    // MARK: Building

    /// Builds the next level of `part`. False if you can't yet.
    @discardableResult
    func buildGym(_ part: GymPart, now: Date = Date()) -> Bool {
        guard let region = leagueCareer, let gym = regionLeague(region).gym else { return false }
        let before = regionLeague(region).build
        guard case .ready(let price) = GymBuilding.next(part, before) else { return false }
        let level = before.level(part) + 1
        updateRegion(region) { s in
            s.build.funds -= price
            s.build.levels[part.rawValue] = level
            // Planted today, first candy tomorrow.
            if part == .garden, s.build.pickedAt == nil { s.build.pickedAt = now }
        }
        announceUpgrade(region, gym: gym, text: "\(gym.name) got something new: \(part.built(level)).", before: before, now: now)
        return true
    }

    /// Raises the region's golden statue. False if you can't yet.
    @discardableResult
    func buildStatue(now: Date = Date()) -> Bool {
        guard let region = leagueCareer, let gym = regionLeague(region).gym else { return false }
        let before = regionLeague(region).build
        guard case .ready(let price) = GymBuilding.nextStatue(before) else { return false }
        updateRegion(region) { s in
            s.build.funds -= price
            s.build.statue = true
        }
        extras.update { $0.leagueNetwork.statues.insert(region.rawValue) }
        addLegacy(region, "Raised the \(GymStatue.name(region)) at \(gym.name).", now: now)
        announceUpgrade(region, gym: gym, text: "The \(GymStatue.name(region)) now stands in \(gym.name).", before: before, now: now)
        return true
    }

    // MARK: Decor

    /// Shows or hides something you own in your room.
    func toggleGymPiece(_ part: GymPart, _ level: Int) {
        guard let region = leagueCareer else { return }
        updateRegion(region) { $0.build.toggle(part, level) }
    }

    func toggleStatueShown() {
        guard let region = leagueCareer else { return }
        updateRegion(region) { $0.build.toggleStatue() }
    }

    private func announceUpgrade(_ region: GymRegion, gym: PlayerGym, text: String, before: GymBuild, now: Date) {
        addNews(region, text, personal: true, now: now)
        let after = regionLeague(region).build
        guard after.stars > before.stars else { return }
        let grade = GymBuilding.grade(after.stars)
        addLegacy(region, "\(gym.name) became a \(grade).", now: now)
        postLeagueToast(LeagueToast(region: region, text: "\(grade)!", sprite: trainerSpriteID, tone: .good))
    }

    // MARK: Garden

    /// Candy waiting in your garden.
    func gardenCandy(now: Date = Date()) -> Int { gymBuild.map { GymBuilding.gardenReady($0, now: now) } ?? 0 }

    @discardableResult
    func pickGarden(now: Date = Date()) -> Int {
        guard let region = leagueCareer else { return 0 }
        let candy = GymBuilding.gardenReady(regionLeague(region).build, now: now)
        guard candy > 0 else { return 0 }
        updateRegion(region) { $0.build.pickedAt = now }
        extras.update { $0.candy += candy }
        objectWillChange.send()
        return candy
    }

    // MARK: Training hall

    /// Your gym won on its own: your team trained while it did.
    func trainTeam(_ region: GymRegion, against level: Int) {
        let exp = level * GymBuilding.trainingExp[regionLeague(region).build.level(.training)]
        guard exp > 0 else { return }
        for mon in teamMembers() { xp.grant(xp: exp, to: mon) }
        Task { await checkEvolution() }
    }

    // MARK: Moving

    /// The gym you're leaving: remembered, its stars yours for good.
    func bankGym(_ region: GymRegion, now: Date = Date()) {
        let r = regionLeague(region)
        guard let gym = r.gym else { return }
        let past = PastGym(region: region, state: r, gym: gym, closedAt: now)
        extras.update { s in
            s.leagueNetwork.pastGyms.insert(past, at: 0)
            if s.leagueNetwork.pastGyms.count > GymBuilding.maxPastGyms { s.leagueNetwork.pastGyms.removeLast() }
            s.leagueNetwork.heritage[region.rawValue] = max(s.leagueNetwork.heritage[region.rawValue] ?? 0, past.stars)
        }
    }

    /// Stars you'd have after leaving now (the best each region ever had counts once).
    func heritageAfterLeaving(_ region: GymRegion) -> Int {
        let stars = regionLeague(region).build.stars, kept = network.heritage[region.rawValue] ?? 0
        return heritageStars + max(0, stars - kept)
    }
}
