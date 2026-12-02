//
//  XPService.swift
//  PokeNotch
//
//  The single entry point for granting XP. No feature mutates XP directly — every
//  grant goes through `award(...)` so counts stay consistent and level-ups cascade
//  through LevelService. Operates on the SwiftData store.
//

import Foundation
import SwiftData
import os

@MainActor
final class XPService {
    private let context: ModelContext
    private let levels: LevelService
    /// In-memory character remainder (< charactersPerXP). Normally lost on restart
    /// (bounded, < 1 XP), but the Rock/Ground "resilience" buff persists it.
    private(set) var characterBuffer: Int = 0
    private static let bufferKey = "poke.keyboard.buffer"
    /// Extra account-wide XP multiplier supplied by the game layer (Pokédex, focus,
    /// rested buffs). Defaults to 1 so the service stays deterministic in tests.
    var perkMultiplier: () -> Double = { 1 }
    /// Extra keyboard-only multiplier (music groove). Defaults to 1.
    var keyboardPerkMultiplier: () -> Double = { 1 }
    /// Extra commit-only multiplier (gym badges). Defaults to 1.
    var commitPerkMultiplier: () -> Double = { 1 }
    /// Extra days that count as active for the streak (meeting-heavy days). Empty by default.
    var extraActiveDays: () -> Set<Date> = { [] }
    /// Called with whoever gains a level: the partner, the team or the Box.
    var onLevelUp: (OwnedPokemon) -> Void = { _ in }

    init(context: ModelContext, levels: LevelService = LevelService()) {
        self.context = context
        self.levels = levels
        // Restore any buffer preserved by a previous session (Rock/Ground buff).
        characterBuffer = UserDefaults.standard.integer(forKey: Self.bufferKey)
    }

    // MARK: - Singletons (fetch-or-create)

    func playerProgress() -> PlayerProgress {
        if let existing = try? context.fetch(FetchDescriptor<PlayerProgress>()).first {
            return existing
        }
        let created = PlayerProgress()
        context.insert(created)
        return created
    }

    func gameSettings() -> GameSettings {
        if let existing = try? context.fetch(FetchDescriptor<GameSettings>()).first {
            return existing
        }
        let created = GameSettings()
        context.insert(created)
        return created
    }

    func activePokemon() -> OwnedPokemon? {
        let descriptor = FetchDescriptor<OwnedPokemon>(predicate: #Predicate { $0.isActive })
        return try? context.fetch(descriptor).first
    }

    func teamMembers() -> [OwnedPokemon] {
        let descriptor = FetchDescriptor<OwnedPokemon>(predicate: #Predicate { $0.inTeam })
        return (try? context.fetch(descriptor)) ?? []
    }

    func teamBonus() -> TeamBonus {
        let snapshots = teamMembers().map {
            TeamMemberSnapshot(level: $0.level, types: $0.types,
                               isLegendary: PokemonPool.legendaryIDs.contains($0.speciesID))
        }
        return TeamBonusCalculator.compute(team: snapshots)
    }

    func todayActivity(now: Date = Date()) -> DailyActivity {
        let day = Calendar.current.startOfDay(for: now)
        let descriptor = FetchDescriptor<DailyActivity>(predicate: #Predicate { $0.date == day })
        if let existing = try? context.fetch(descriptor).first {
            return existing
        }
        let created = DailyActivity(date: day)
        context.insert(created)
        return created
    }

    // MARK: - Awarding

    /// Core grant. `amount` is clamped to >= 0. Updates global progress + today's
    /// activity, then applies the XP to the active Pokémon (cascading level-ups).
    @discardableResult
    func award(_ amount: Int, source: XPSource, metadata: String? = nil, now: Date = Date()) -> XPAwardOutcome {
        let bonus = teamBonus()
        let active = activePokemon()
        // The active companion's LEVEL (and evolution stage) speeds up XP gain, and
        // account-wide prestige stars add a small permanent boost. These stack with
        // Dragon's all-XP multiplier and the daily-streak multiplier.
        let streakMult = ProductivityStreak.multiplier(streak: streakDays(now: now))
        let companionMult = active.map(Self.companionMultiplier) ?? 1
        let prestigeMult = prestigeMultiplier()
        let grant = Int((Double(max(0, amount)) * bonus.allXPMultiplier * streakMult
                         * companionMult * prestigeMult * perkMultiplier()).rounded())
        let progress = playerProgress()
        progress.totalXP += grant
        progress.lastUpdatedAt = now

        let today = todayActivity(now: now)
        today.xpEarned += grant

        var outcome = XPAwardOutcome(xpApplied: grant, newLevel: 0, levelsGained: 0, reachedMaxLevel: false)

        if let mon = active {
            let result = levels.apply(xp: grant, level: mon.level, currentXP: mon.currentXP)
            mon.level = result.level
            mon.currentXP = result.currentXP
            mon.totalXP += grant
            outcome = XPAwardOutcome(
                xpApplied: grant,
                newLevel: result.level,
                levelsGained: result.levelsGained,
                reachedMaxLevel: result.reachedMax
            )
            if result.levelsGained > 0 { onLevelUp(mon) }
        }

        // Shared XP: every other team member also gains a fraction — and members BELOW
        // the active companion get a catch-up bonus so the squad levels together.
        let fraction = bonus.sharedXPFraction
        if fraction > 0 {
            let base = Double(grant) * fraction
            let activeLevel = active?.level ?? 0
            if base > 0 {
                for member in teamMembers() where member.uuid != active?.uuid {
                    let shared = Int((base * Self.catchupFactor(activeLevel: activeLevel, memberLevel: member.level)).rounded())
                    guard shared > 0 else { continue }
                    let result = levels.apply(xp: shared, level: member.level, currentXP: member.currentXP)
                    member.level = result.level
                    member.currentXP = result.currentXP
                    member.totalXP += shared
                    if result.levelsGained > 0 { onLevelUp(member) }
                }
            }
        }

        save()
        if outcome.didLevelUp {
            Log.xp.info("level up: \(source.rawValue, privacy: .public) +\(grant) -> Lv.\(outcome.newLevel)")
        }
        return outcome
    }

    /// One valid commit == `settings.xpPerCommit`. Dedup by SHA is the caller's job
    /// (GitHubService / ProcessedCommit) — this only awards.
    @discardableResult
    func awardCommit(metadata: String? = nil, now: Date = Date()) -> XPAwardOutcome {
        let settings = gameSettings()
        let progress = playerProgress()
        progress.lifetimeCommits += 1
        todayActivity(now: now).commitCount += 1
        let boosted = Int((Double(settings.xpPerCommit) * teamBonus().commitMultiplier * commitPerkMultiplier()).rounded())
        return award(boosted, source: .githubCommit, metadata: metadata, now: now)
    }

    /// Records a batch of typed characters (never the content), converting whole
    /// XP and carrying the remainder forward.
    /// Fixed conversion rate — 1 XP per 70 characters typed (not user-editable).
    static let charactersPerXP = 70

    @discardableResult
    func recordKeyboardCharacters(_ count: Int, now: Date = Date()) -> XPAwardOutcome {
        guard count > 0 else { return .none }
        let progress = playerProgress()
        progress.lifetimeCharacters += count
        todayActivity(now: now).characterCount += count

        let converter = KeyboardXPConverter(charactersPerXP: Self.charactersPerXP)
        let result = converter.convert(buffer: characterBuffer, addedCharacters: count)
        characterBuffer = result.remainder
        persistBuffer()

        guard result.xp > 0 else {
            save()
            return .none
        }
        let boosted = Int((Double(result.xp) * teamBonus().keyboardMultiplier * keyboardPerkMultiplier()).rounded())
        return award(max(result.xp, boosted), source: .keyboard, now: now)
    }

    /// Applies XP directly to a specific Pokémon (expedition rewards). Bypasses the
    /// active-companion routing since the reward is for the members who went.
    func grant(xp amount: Int, to mon: OwnedPokemon) {
        guard amount > 0 else { return }
        let result = levels.apply(xp: amount, level: mon.level, currentXP: mon.currentXP)
        mon.level = result.level
        mon.currentXP = result.currentXP
        mon.totalXP += amount
        if result.levelsGained > 0 { onLevelUp(mon) }
        let progress = playerProgress()
        progress.totalXP += amount
        progress.lastUpdatedAt = Date()
        save()
    }

    // MARK: - Level & prestige multipliers (pure)

    static let companionLevelPerLevel = 0.01   // +1% XP per companion level…
    static let companionLevelCap = 0.50        // …capped at +50%.
    static let companionStagePerStage = 0.05   // +5% per evolution stage (evolving pays off).
    static let catchupPerLevel = 0.02          // shared XP: +2% per level below the active…
    static let catchupCap = 1.0                // …up to +100% (double) for far-behind members.
    static let prestigePerStar = 0.01          // +1% per prestige star…
    static let prestigeCap = 0.15              // …capped at +15%.

    /// The active companion's XP multiplier from its level and evolution stage. The
    /// level bonus starts above Lv.1 (a fresh companion gives no bonus yet).
    nonisolated static func companionMultiplier(_ mon: OwnedPokemon) -> Double {
        1.0 + min(companionLevelCap, companionLevelPerLevel * Double(max(0, mon.level - 1)))
            + companionStagePerStage * Double(max(0, mon.currentEvolutionStage))
    }

    /// Shared-XP catch-up multiplier for a member below the active companion.
    nonisolated static func catchupFactor(activeLevel: Int, memberLevel: Int) -> Double {
        let gap = max(0, activeLevel - memberLevel)
        return 1.0 + min(catchupCap, catchupPerLevel * Double(gap))
    }

    /// Permanent account-wide XP bonus from all prestige stars.
    func prestigeMultiplier() -> Double {
        let stars = (try? context.fetch(FetchDescriptor<OwnedPokemon>()))?.reduce(0) { $0 + $1.prestige } ?? 0
        return 1.0 + min(Self.prestigeCap, Self.prestigePerStar * Double(stars))
    }

    /// Consecutive-day productivity streak (includes today, since a grant is happening).
    func streakDays(now: Date = Date()) -> Int {
        let days = (try? context.fetch(FetchDescriptor<DailyActivity>()))?.map(\.date) ?? []
        var set = Set(days)
        set.formUnion(extraActiveDays())
        set.insert(Calendar.current.startOfDay(for: now))
        return ProductivityStreak.streak(activeDays: set, today: now)
    }

    /// Persists the character buffer only while the Rock/Ground buff is active; clears
    /// the stored value otherwise so it doesn't linger.
    private func persistBuffer() {
        if teamBonus().preservesBuffer {
            UserDefaults.standard.set(characterBuffer, forKey: Self.bufferKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.bufferKey)
        }
    }

    private func save() {
        do {
            try context.save()
        } catch {
            Log.xp.error("save failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
