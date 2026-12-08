import Foundation
import StoreKit

/// Level-cap heroes (99) to test with, one of each class (the user, 2026-12-02: "3 characters that are lvl
/// 200 but each have a different class", in TestFlight and in Xcode, keeping the existing Jurgen), and
/// one who has beaten the game (the user, 2026-12-07: "one that has everything unlocked, basically beat
/// the game (every quest etc)"): `makeLegend`.
/// Title screen → Settings → Advanced → Developer. Only in debug builds and TestFlight, never in the
/// App Store's (`isAvailable`).
///
/// It keeps the game whose hero is Jurgen (the most recently played, if there are several), raises
/// him to the level cap if he isn't, deletes every other game, and adds a level-cap hero for each class
/// Jurgen isn't, with every class skill learned and their points spent, the best gear they can wear,
/// a level-cap companion, plenty of gold and every land visited. Pressed again, the added heroes
/// are made afresh. With no Jurgen it deletes nothing and adds one hero of each class. The legend
/// is added either way.
enum TestHeroes {
    static let keptName = "Jurgen"
    static let classes = ["fighter", "mage", "tamer"]
    /// Each class's race and companion, so the three look different.
    private static let looks: [String: (race: String, pet: String)] = [
        "fighter": ("dwarf", "treefrog"),
        "mage": ("elf", "pineapple"),
        "tamer": ("human", "jelly"),
    ]

    /// Every build that isn't the App Store's: Xcode's debug builds, and TestFlight, whose receipt is
    /// named `sandboxReceipt` (the App Store's is `receipt`). That's a local file, so it needs no
    /// network and can't fail: the button was missing in 0.9.277 when `AppTransaction` didn't answer
    /// (the user, 2026-12-02: "whenever we launch a new version, it should be for all non-app-store
    /// builds"). Anything that fails to say it's the App Store's counts as not.
    static func isAvailable() async -> Bool {
        #if DEBUG
        return true
        #else
        if Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" { return true }
        if let result = try? await AppTransaction.shared {
            switch result {
            case .verified(let transaction), .unverified(let transaction, _):
                return transaction.environment != .production
            }
        }
        return Bundle.main.appStoreReceiptURL?.lastPathComponent != "receipt"
        #endif
    }

    /// The game kept (Jurgen's) and the games that would go.
    static func plan() -> (kept: SaveData?, deleted: [SaveData]) {
        let games = SaveStore.all()
        guard let kept = games.first(where: isKept) else { return (nil, []) }
        return (kept, games.filter { $0.slot != kept.slot })
    }

    private static func isKept(_ game: SaveData) -> Bool {
        game.hero.name.trimmingCharacters(in: .whitespaces)
            .compare(keptName, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }

    /// Does it; returns the kept game's slot (or the first added one's) to show on the title screen.
    @discardableResult
    static func setUp() -> String? {
        let (kept, deleted) = plan()
        for game in deleted {
            if let slot = game.slot { SaveStore.delete(slot: slot) }
        }
        var taken: Set<String> = []
        if let kept {
            let session = GameSession(data: kept)
            raise(session)
            taken.insert(session.data.hero.classID)
            SaveStore.save(session.data)
        }
        var firstAdded: String?
        for classID in classes where !taken.contains(classID) {
            let slot = make(classID)
            firstAdded = firstAdded ?? slot
        }
        let legend = makeLegend()
        return kept?.slot ?? firstAdded ?? legend
    }

    /// Jurgen to the level cap, his gear and skills as he has them (the skills a level unlocks wait at his
    /// guild, marked NEW). A novice joins the class the others don't take: the Beast Tamers.
    private static func raise(_ session: GameSession) {
        let before = Set(session.learnableSkills.map(\.id))
        if session.data.hero.level != GameSession.levelCap {
            session.data.hero.level = GameSession.levelCap
            session.data.hero.exp = 0
        }
        if session.data.hero.classID == "novice" {
            session.chooseClass("tamer")
        }
        let fresh = session.learnableSkills.map(\.id).filter { !before.contains($0) }
        session.data.hero.newSkills = (session.data.hero.newSkills ?? []).filter { !fresh.contains($0) } + fresh
        session.restoreHero()
    }

    /// A new level-cap hero of `classID`, saved in a slot of its own; returns the slot.
    private static func make(_ classID: String) -> String {
        let session = levelCapHero(classID, name: nil, slot: "test-\(classID)")
        SaveStore.save(session.data)
        return session.data.slot ?? "test-\(classID)"
    }

    /// A level-cap hero of `classID` with every class skill, the best gear and a level-cap companion,
    /// not saved yet.
    private static func levelCapHero(_ classID: String, name given: String?, slot: String, race: String? = nil, pet: String? = nil) -> GameSession {
        let look = looks[classID] ?? ("human", "jelly")
        let name = given ?? "Test " + (Content.shared.classDef(classID).name.split(separator: " ").last.map(String.init) ?? classID)
        let session = GameSession.newGame(name: String(name.prefix(12)), raceID: race ?? look.race)
        session.data.slot = slot
        session.data.hero.classID = classID
        session.data.hero.level = GameSession.levelCap
        session.data.gold = 1_000_000
        session.data.inventory["potion"] = 50
        session.data.visitedMaps = Content.shared.maps.map(\.id)
        learnEverything(session)
        dress(session)
        session.restoreHero()
        if let pet = session.makePet(species: pet ?? look.pet, level: GameSession.levelCap) {
            session.addPet(pet, countsForQuests: false)
            session.spendSkillPointsEvenly(for: pet.id)
            session.data.activePetID = pet.id
        }
        return session
    }

    static let legendSlot = "test-legend"

    /// A level-cap Fighter who has beaten the game, made afresh each time: every quest handed in
    /// (so every road, waystone and quest treasure is open), every boss beaten, every land visited
    /// and every cave's map seen, every monster in the Monster Book with its card and its
    /// milestones paid, every title earned and every cape woven (in the bank, with the quest
    /// treasures, so the bag has room). Chests are left closed, to test opening them.
    @discardableResult
    static func makeLegend() -> String {
        let session = levelCapHero("fighter", name: "Test Legend", slot: legendSlot, race: "human", pet: "pineapple")
        let content = Content.shared
        finishQuests(session)
        var bank = session.data.bank ?? [:]
        let bosses = content.maps.flatMap { $0.npcs ?? [] }.filter { $0.role == .boss }.map(\.id)
        session.data.defeatedBosses = Array(Set(bosses)).sorted()
        session.data.visitedMaps = content.maps.map(\.id)
        var explored = session.data.explored ?? [:]
        for map in content.maps where map.theme.cave != nil {
            explored[map.id] = Data(repeating: 0xFF, count: (map.width * map.height + 7) / 8)
        }
        session.data.explored = explored
        var cards = session.data.cards ?? [:]
        for monster in content.monsters {
            session.beatMonster(monster.id, level: max(1, content.cardLevel(monster.id)))
            cards[monster.id] = 1
        }
        session.data.cards = cards
        session.claimBookMilestones()
        // What the rest of the titles count, met too (bounties, daily gifts), then every title earned:
        // friends and companions it'd take hours to gather count as met as well.
        session.data.bountiesDone = max(session.data.bountiesDone ?? 0, content.titles.filter { $0.kind == .bounties }.compactMap(\.count).max() ?? 0)
        session.data.giftDays = max(session.data.giftDays ?? 0, content.titles.filter { $0.kind == .days }.compactMap(\.count).max() ?? 0)
        session.checkTitles(quietly: true)
        session.data.titles = content.titles.map(\.id)
        for prize in session.prizes where content.item(prize.item) != nil && !session.owns(prize.item) {
            bank[prize.item, default: 0] += 1
        }
        session.data.bank = bank
        session.data.capesTold = session.prizes.map(\.item)
        session.earnAllAchievements()
        session.restoreHero()
        SaveStore.save(session.data)
        return legendSlot
    }

    /// Every quest handed in, a minute apart up to now (not paid again: `paidGold`/`paidEXP` only
    /// record what it pays), and each quest treasure not given yet put in the bank, so the bag has room.
    private static func finishQuests(_ session: GameSession) {
        let content = Content.shared
        let finished = Date()
        for (index, quest) in content.quests.enumerated() where session.data.quests[quest.id]?.state != .completed {
            let pay = session.questPay(quest)
            let when = finished.addingTimeInterval(Double(index - content.quests.count) * 60)
            session.data.quests[quest.id] = QuestProgress(state: .completed, count: session.goal(of: quest),
                                                          paidGold: pay.gold, paidEXP: pay.exp, taken: when, finished: when)
        }
        var bank = session.data.bank ?? [:]
        var given = Set(session.data.questTreasuresGiven ?? [])
        for quest in content.quests {
            for id in quest.reward.items ?? [] where content.isQuestTreasure(id) && !given.contains(id) && content.item(id) != nil {
                bank[id, default: 0] += 1
                given.insert(id)
            }
        }
        session.data.questTreasuresGiven = given.sorted()
        session.data.bank = bank
    }

    /// The game being played with every quest handed in and every achievement earned (Jurgen,
    /// 2026-12-08: "a dev tool that I can have all the quests and achievements finished"), Settings →
    /// Developer. Its level, gold, bag and the rest are left as they are; saved at once.
    static func finishQuestsAndAchievements(_ session: GameSession) {
        finishQuests(session)
        session.checkTitles(quietly: true)
        session.earnAllAchievements()
        session.post(L("Every quest is done and every achievement earned."), .reward)
        session.save()
    }

    /// Every skill the class has by the level cap, then the points left a level at a time round them.
    private static func learnEverything(_ session: GameSession) {
        let skills = session.learnableSkills.map(\.id)
        session.data.hero.learnedSkills = skills
        session.data.hero.newSkills = []
        session.data.hero.skillLevels = Dictionary(uniqueKeysWithValues: skills.map { ($0, 1) })
        var raised = true
        while raised && session.unspentSkillPoints > 0 {
            raised = false
            for id in skills where session.unspentSkillPoints > 0 && session.skillLevel(id) < GameSession.skillLevelCap {
                session.upgradeSkill(id)
                raised = true
            }
        }
    }

    /// The highest-level piece they can wear in each slot (the best for their class among equals),
    /// with its matching legwear and hat.
    private static func dress(_ session: GameSession) {
        let items = Content.shared.items
        for slot: ItemType in [.weapon, .armor, .gloves, .boots, .necklace, .accessory] {
            let best = items
                .filter { $0.type == slot && session.equipIssue($0) == nil }
                .max { ($0.level ?? 0, session.gearValue($0)) < ($1.level ?? 0, session.gearValue($1)) }
            if let best { session.data.hero.equipment[slot] = best.id }
        }
        guard let armorID = session.data.hero.equipment.armor, let armor = Content.shared.item(armorID) else { return }
        if let legs = items.first(where: { $0.matchingArmor == armor.baseID }) {
            session.data.hero.equipment.legs = legs.id
        }
        if let hat = armor.headpiece.flatMap(Content.shared.item), session.equipIssue(hat) == nil {
            session.data.hero.equipment.head = hat.id
        }
    }
}
