import Foundation

/// Achievements (content/achievements.json; Jurgen, 2026-12-07: "Add more achievements to the game,
/// similar to what Fairyland Online had"): goals across the game, each earned once and kept for good,
/// shown on the Quests window's Achievements page. Separate from the hero titles (paused), and counted
/// only from what the save already keeps: nothing the game never counted is claimed for the past.
extension GameSession {
    /// The maps that are caves.
    private var caveIDs: [String] { content.maps.filter { $0.theme.cave != nil }.map(\.id) }

    /// The bosses (their NPC ids), each once.
    private var bossIDs: [String] {
        var seen: Set<String> = []
        return content.maps.flatMap { $0.npcs ?? [] }.filter { $0.role == .boss && seen.insert($0.id).inserted }.map(\.id)
    }

    /// How far along an achievement is: what you have, and what it takes. Some count what you have now
    /// (companions, friends, gold, a companion's level: their text says so), the rest what you've done.
    func achievementProgress(_ achievement: AchievementDef) -> (have: Int, need: Int) {
        let need = achievement.count ?? 1
        func done(_ yes: Bool) -> (have: Int, need: Int) { (have: yes ? 1 : 0, need: 1) }
        switch achievement.kind {
        case .quest: return done(achievement.target.map { data.quests[$0]?.state == .completed } ?? false)
        case .path: return done(data.hero.classID != "novice")
        case .quests: return (have: completedQuests.count, need: achievement.count ?? content.quests.count)
        case .bounties: return (have: data.bountiesDone ?? 0, need: need)
        case .level: return (have: data.hero.level, need: need)
        case .skills: return (have: data.hero.learnedSkills?.count ?? 0, need: need)
        case .lands: return (have: content.maps.filter { hasVisited($0.id) }.count, need: achievement.count ?? content.maps.count)
        case .caves:
            let caves = caveIDs
            return (have: caves.filter { hasVisited($0) }.count, need: achievement.count ?? caves.count)
        case .chests:
            // Treasure chests only, not the elder's old gift boxes.
            return (have: (data.openedChests ?? []).filter { !$0.hasPrefix("gift_box") }.count, need: need)
        case .book: return (have: data.monsterBook?.count ?? 0, need: achievement.count ?? content.monsters.count)
        case .cards: return (have: cardCount, need: achievement.count ?? content.monsters.count)
        case .defeated: return (have: data.monsterBook?.values.reduce(0) { $0 + $1.defeated } ?? 0, need: need)
        case .bosses:
            let beaten = Set(data.defeatedBosses ?? [])
            let all = bossIDs
            return (have: all.filter { beaten.contains($0) }.count, need: achievement.count ?? all.count)
        case .boss: return done(achievement.target.map { data.defeatedBosses?.contains($0) == true } ?? false)
        case .companions: return (have: data.pets.count, need: need)
        case .companionLevel: return (have: data.pets.map(\.level).max() ?? 0, need: need)
        case .friends: return (have: friends.count, need: need)
        case .trades: return (have: data.tradesDone?.count ?? 0, need: need)
        case .days: return (have: data.giftDays ?? 0, need: need)
        case .seasons: return (have: data.seasonGifts?.count ?? 0, need: need)
        case .gold: return (have: data.gold, need: need)
        }
    }

    /// For testing (`TestHeroes`): every achievement not yet earned is earned now, dated now and left
    /// unseen, so the Achievements page shows them as new.
    func earnAllAchievements() {
        let now = Date()
        let new = content.achievements.map(\.id).filter { !(data.achievements ?? []).contains($0) }
        data.achievements = (data.achievements ?? []) + new
        var dates = data.achievementDates ?? [:]
        for id in new { dates[id] = now }
        data.achievementDates = dates
    }

    func hasEarned(_ achievement: AchievementDef) -> Bool { data.achievements?.contains(achievement.id) == true }

    /// When it was earned, if that's known.
    func earnedDate(_ achievement: AchievementDef) -> Date? { data.achievementDates?[achievement.id] }

    /// Earned and not yet seen in the list: the gold dot on its badge, and on the page's tab.
    func isUnseen(_ achievement: AchievementDef) -> Bool {
        hasEarned(achievement) && data.achievementsSeen?.contains(achievement.id) != true
    }

    var hasUnseenAchievements: Bool { content.achievements.contains { isUnseen($0) } }

    /// Every earned one counted as seen (the list was looked at).
    func markAchievementsSeen() {
        let earned = data.achievements ?? []
        guard Set(earned) != Set(data.achievementsSeen ?? []) else { return }
        data.achievementsSeen = earned
        save()
    }

    /// Earns every achievement whose goal is met; earned ones stay earned, whatever happens to the count
    /// after. The first time a save is looked at (`data.achievements` nil: a game from before them) what it
    /// already deserves is earned quietly, with no date (it isn't known); after that each is dated and
    /// said, unless `quietly` (one line for the lot). Returns the new ones.
    @discardableResult
    func checkAchievements(quietly: Bool = false) -> [AchievementDef] {
        let backfill = data.achievements == nil
        let new = content.achievements.filter { achievement in
            guard !hasEarned(achievement) else { return false }
            let progress = achievementProgress(achievement)
            return progress.have >= progress.need
        }
        if backfill { data.achievements = [] }
        guard !new.isEmpty else { return [] }
        data.achievements = (data.achievements ?? []) + new.map(\.id)
        if !backfill {
            let now = Date()
            var dates = data.achievementDates ?? [:]
            for achievement in new { dates[achievement.id] = now }
            data.achievementDates = dates
        }
        guard !backfill else { return new }
        if quietly {
            if new.count > 1 {
                post(L("You've earned {count} achievements! See them in Quests → Achievements.", ["count": new.count]), .reward)
            } else if let one = new.first {
                post(L("Achievement: {name}!", ["name": one.name]), .reward)
            }
        } else {
            for achievement in new { post(L("Achievement: {name}!", ["name": achievement.name]), .reward) }
            SoundEffects.shared.play(.questDone)
        }
        return new
    }
}
