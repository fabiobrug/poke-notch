//
//  GameStore+Rivals.swift
//  PokeNotch
//
//  Your rivals: who shows up, what a fight or a talk changes between you two, and
//  their visits to your gym. Checked on demand, like the rest of the League.
//

import Foundation

extension GameStore {
    func rival(_ id: String?) -> LeagueRival? { network.rivals.first { $0.id == id } }

    func rivalContext(_ region: GymRegion, now: Date = Date()) -> RivalContext {
        let r = regionLeague(region)
        var moments: Set<RivalMoment> = []
        if r.rank == .champion { moments.insert(.champion) }
        if r.rank == .eliteFour { moments.insert(.eliteFour) }
        if network.gymsFounded > 1 { moments.insert(.moved) }
        if career.losses == 0, career.wins >= 10 { moments.insert(.unbeaten) }
        return RivalContext(you: trainerName, gym: r.gym?.name ?? "your gym", region: region.name,
                            type: (r.gym?.type ?? "normal").capitalized, record: "\(career.wins)–\(career.losses)",
                            lead: teamMembers().first?.displayName ?? "your partner", moments: moments, now: now)
    }

    /// A returning rival first, then someone new who has a reason to come by now, or
    /// someone you know (more often the ones you've fought the most). Nil when
    /// everyone is already at your gym.
    func nextRival(rng: inout SeededGenerator) -> LeagueRival? {
        let rivals = network.rivals
        let busy = busyRivals()
        let known = rivals.filter { !busy.contains($0.id) }
        if let back = known.first(where: \.returning) { return back }
        let fresh = RivalCast.all.first { c in
            !rivals.contains { $0.id == c.id } && c.unlock.isOpen(career, gymsFounded: network.gymsFounded)
        }
        if let fresh, known.isEmpty || rng.next() % 2 == 0 {
            let rival = LeagueRival(fresh)
            extras.update { $0.leagueNetwork.rivals.append(rival) }
            return rival
        }
        guard !known.isEmpty else { return nil }
        let weights = known.map { 1 + min(4, $0.meetings) }
        var roll = Int(rng.next() % UInt64(weights.reduce(0, +)))
        for (i, w) in weights.enumerated() {
            roll -= w
            if roll < 0 { return known[i] }
        }
        return known.last
    }

    /// Waiting to battle you, or visiting.
    private func busyRivals() -> Set<String> {
        var busy = Set(unlockedNetworkRegions.flatMap { regionLeague($0).pending.compactMap(\.foe.rivalID) })
        if let visit = network.visit { busy.insert(visit.rivalID) }
        return busy
    }

    /// Books a fight with a rival. Returns what they say and, if you two got closer, that too.
    func recordRivalFight(_ id: String, region: GymRegion, foe: LeagueFoe, won: Bool, detail: FightDetail?,
                          now: Date) -> (closing: [String], after: [String]) {
        guard let before = rival(id) else { return ([], []) }
        let ctx = rivalContext(region, now: now)
        let said = RivalVoice.intro(before, ctx).moment
        updateRival(id) { r in
            // Met just now: what you already are isn't news to them.
            if r.meetings == 0 { r.heard.formUnion(ctx.moments.map(\.rawValue)) }
            if let said { r.heard.insert(said.rawValue) }
            r.meetings += 1
            r.lastMet = now
            r.returning = false
            r.lastWon = won
            r.lastMVP = won && (detail?.knockouts ?? 0) >= 2 ? detail?.mvp : nil
            if won { r.playerWins += 1; r.careerLosses += 1 } else { r.rivalWins += 1; r.careerWins += 1 }
            for species in foe.team.map(\.species) where !r.seenTeam.contains(species) && r.seenTeam.count < 6 {
                r.seenTeam.append(species)
            }
        }
        if before.meetings == 0 { addLegacy(region, "Met \(before.name)\(before.epithet.map { ", \($0)" } ?? "").", now: now) }
        let line = RivalVoice.closing(before, playerWon: won, ctx).map { "\(before.name): \($0)" }
        return (line.map { [$0] } ?? [], announceBond(id, before: before, region: region, now: now))
    }

    private func updateRival(_ id: String, _ change: (inout LeagueRival) -> Void) {
        extras.update { s in
            guard let i = s.leagueNetwork.rivals.firstIndex(where: { $0.id == id }) else { return }
            change(&s.leagueNetwork.rivals[i])
        }
    }

    /// You two got closer: a page for it, and part of your story.
    private func announceBond(_ id: String, before: LeagueRival, region: GymRegion, now: Date) -> [String] {
        guard let after = rival(id), after.bond > before.bond else { return [] }
        let text = after.bond == .rival ? "You and \(after.name) are rivals now!"
            : "\(after.name) is your \(after.bond.title.lowercased()) now!"
        addLegacy(region, "\(text.dropLast()) (\(after.playerWins)–\(after.rivalWins)).", now: now)
        return [text]
    }

    // MARK: Visits

    /// Someone you know comes by your gym now and then. Cheap: compares timestamps.
    func rivalVisitTick(now: Date = Date(), seed: UInt64 = UInt64.random(in: 1...UInt64.max)) {
        guard let region = leagueCareer, let gym = regionLeague(region).gym else { return }
        if let visit = network.visit {
            // They couldn't wait: the story stays for another day.
            if visit.expiresAt <= now || rival(visit.rivalID) == nil {
                extras.update { $0.leagueNetwork.visit = nil; $0.leagueNetwork.lastVisitAt = now }
            }
            return
        }
        if let last = network.lastVisitAt, now.timeIntervalSince(last) < RivalRules.visitInterval { return }
        guard let visit = RivalRules.visit(rivals: network.rivals, busy: busyRivals(), seed: seed, now: now),
              let rival = rival(visit.rivalID) else { return }
        extras.update { $0.leagueNetwork.visit = visit; $0.leagueNetwork.lastVisitAt = now }
        addNews(region, "\(rival.name) is visiting \(gym.name).", personal: true, now: now)
        postLeagueToast(LeagueToast(region: region, text: "\(rival.name) came to visit!", sprite: rival.look, tone: .info))
    }

    /// Who's visiting right now, and what they say ("Ren: …", a page at a time).
    var rivalVisit: (rival: LeagueRival, pages: [String])? {
        guard let region = leagueCareer, let visit = network.visit, visit.expiresAt > Date(),
              let rival = rival(visit.rivalID) else { return nil }
        let pages = RivalVoice.visit(visit, rival, rivalContext(region))
        return pages.isEmpty ? nil : (rival, pages.map { "\(rival.name): \($0)" })
    }

    /// You heard them out. Returns what they left you, to show after their words.
    @discardableResult
    func finishRivalVisit(now: Date = Date()) -> [String] {
        guard let region = leagueCareer, let visit = network.visit, let before = rival(visit.rivalID) else { return [] }
        extras.update { $0.leagueNetwork.visit = nil; $0.leagueNetwork.lastVisitAt = now }
        guard let scene = visit.scene, scene == before.scenes, let c = RivalCast.character(before.id) else { return [] }
        updateRival(before.id) { $0.scenes += 1; $0.lastMet = now }
        let candy = RivalRules.sceneCandy[min(scene, RivalRules.sceneCandy.count - 1)]
        extras.update { $0.candy += candy }
        var pages: [String] = []
        if scene == c.visits.count - 1 {
            addLegacy(region, "\(c.name) gave you \(keepsakeName(c)).", now: now)
            pages.append("\(c.name) gave you \(keepsakeName(c))!")
        }
        pages.append("\(c.name) left you \(candy) Candy.")
        return pages + announceBond(before.id, before: before, region: region, now: now)
    }

    /// "their notebook" reads better than "Ren's notebook" right after the name.
    private func keepsakeName(_ c: RivalCharacter) -> String {
        c.keepsake.replacingOccurrences(of: "\(c.name)'s ", with: "their ")
    }
}
