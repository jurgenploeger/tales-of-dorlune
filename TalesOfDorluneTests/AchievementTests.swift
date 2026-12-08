import Foundation
import Testing
@testable import TalesOfDorlune

/// Achievements (content/achievements.json, GameSession+Achievements): earned once and kept, an older
/// save's backfilled quietly with no invented dates, new ones dated and said, and the save still reads.
@MainActor
struct AchievementTests {
    private func achievement(_ id: String) throws -> AchievementDef {
        try #require(Content.shared.achievements.first { $0.id == id })
    }

    @Test func contentIsWellFormed() {
        let all = Content.shared.achievements
        #expect(all.count >= 60)
        #expect(Set(all.map(\.id)).count == all.count)
        // No achievement shares a name with a hero title.
        let titleNames = Set(Content.shared.titles.map(\.name))
        #expect(all.allSatisfy { !titleNames.contains($0.name) })
        for a in all {
            #expect((1...3).contains(a.tier), "\(a.id) tier")
            let need = GameSession.newGame(name: "T", raceID: "human").achievementProgress(a).need
            #expect(need >= 1, "\(a.id) need")
            switch a.kind {
            case .quest: #expect(Content.shared.quests.contains { $0.id == a.target }, "\(a.id) quest")
            case .boss:
                let npc = Content.shared.maps.flatMap { $0.npcs ?? [] }.first { $0.id == a.target }
                #expect(npc?.role == .boss, "\(a.id) boss")
            default: break
            }
            if let art = a.art, art.hasPrefix("icon:") { #expect(GameIcon(rawValue: String(art.dropFirst(5))) != nil, "\(a.id) icon") }
            if let art = a.art, art.hasPrefix("badge:") {
                #expect(AchievementBadge.badge(String(art.dropFirst(6)), earned: true, size: 56) != nil, "\(a.id) badge")
                #expect(AchievementBadge.badge(String(art.dropFirst(6)), earned: false, size: 56) != nil, "\(a.id) locked badge")
            }
        }
        // Every boss has one.
        let bosses = Set(Content.shared.maps.flatMap { $0.npcs ?? [] }.filter { $0.role == .boss }.map(\.id))
        #expect(bosses == Set(all.filter { $0.kind == .boss }.compactMap(\.target)))
    }

    @Test func olderSaveIsBackfilledQuietlyWithoutDates() throws {
        let session = GameSession.newGame(name: "Test", raceID: "human")
        // A save from before achievements.
        session.data.achievements = nil
        session.data.achievementDates = nil
        session.data.hero.level = 30
        session.data.gold = 1500
        let lines = session.log.count
        let new = session.checkAchievements()
        #expect(Set(new.map(\.id)).isSuperset(of: ["finding_your_feet", "twenty_five_strong", "pocket_money"]))
        #expect(session.log.count == lines, "backfill says nothing")
        #expect(session.data.achievementDates?.isEmpty ?? true, "no invented dates")
        #expect(session.earnedDate(try achievement("finding_your_feet")) == nil)
        // Backfilled ones are new to you: unseen until the list is looked at.
        #expect(session.hasUnseenAchievements)
        session.markAchievementsSeen()
        #expect(!session.hasUnseenAchievements)

        // After that, a new one is dated and said.
        session.data.hero.level = 40
        let next = session.checkAchievements()
        #expect(next.map(\.id) == ["rising_star"])
        #expect(session.earnedDate(try achievement("rising_star")) != nil)
        #expect(session.log.count > lines)
        #expect(session.isUnseen(try achievement("rising_star")))

        // Earned for good: spending the gold doesn't take it back.
        session.data.gold = 0
        #expect(session.checkAchievements().isEmpty)
        #expect(session.hasEarned(try achievement("pocket_money")))
    }

    @Test func titlesCheckAlsoChecksAchievements() throws {
        let session = GameSession.newGame(name: "Test", raceID: "human")
        session.checkAchievements()
        session.data.hero.level = 10
        session.checkTitles()
        #expect(session.hasEarned(try achievement("finding_your_feet")))
    }

    @Test func saveFromBeforeAchievementsStillDecodes() throws {
        let session = GameSession.newGame(name: "Test", raceID: "human")
        session.data.achievements = nil
        session.data.achievementDates = nil
        session.data.achievementsSeen = nil
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(session.data)) as? [String: Any])
        #expect(json["achievements"] == nil)
        json.removeValue(forKey: "achievementsSeen")
        let decoded = try JSONDecoder().decode(SaveData.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.achievements == nil)

        // And the new fields round-trip.
        session.checkAchievements()
        session.data.hero.level = 10
        session.checkAchievements()
        let again = try JSONDecoder().decode(SaveData.self, from: JSONEncoder().encode(session.data))
        #expect(again.achievements?.contains("finding_your_feet") == true)
        #expect(again.achievementDates?["finding_your_feet"] != nil)
    }
}
