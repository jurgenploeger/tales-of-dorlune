import Foundation
import StoreKit

/// Level-cap heroes (100) to test with, one of each class (the user, 2026-12-02: "3 characters that are lvl
/// 200 but each have a different class", in TestFlight and in Xcode, keeping the existing Jurgen).
/// Title screen → Settings → Advanced → Developer. Only in debug builds and TestFlight, never in the
/// App Store's (`isAvailable`).
///
/// It keeps the game whose hero is Jurgen (the most recently played, if there are several), raises
/// him to the level cap if he isn't, deletes every other game, and adds a level-cap hero for each class
/// Jurgen isn't, with every class skill learned and their points spent, the best gear they can wear,
/// a level-cap companion, plenty of gold and every land visited. Pressed again, the two added heroes
/// are made afresh. With no Jurgen it deletes nothing and adds one hero of each class.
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
        return kept?.slot ?? firstAdded
    }

    /// Jurgen to the level cap, his gear and skills as he has them (the skills a level unlocks wait at his
    /// guild, marked NEW). A novice joins the class the others don't take: the Beast Tamers.
    private static func raise(_ session: GameSession) {
        let before = Set(session.learnableSkills.map(\.id))
        if session.data.hero.level < GameSession.levelCap {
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
        let look = looks[classID] ?? ("human", "jelly")
        let name = "Test " + (Content.shared.classDef(classID).name.split(separator: " ").last.map(String.init) ?? classID)
        let session = GameSession.newGame(name: String(name.prefix(12)), raceID: look.race)
        let slot = "test-\(classID)"
        session.data.slot = slot
        session.data.hero.classID = classID
        session.data.hero.level = GameSession.levelCap
        session.data.gold = 1_000_000
        session.data.inventory["potion"] = 50
        session.data.visitedMaps = Content.shared.maps.map(\.id)
        learnEverything(session)
        dress(session)
        session.restoreHero()
        if let pet = session.makePet(species: look.pet, level: GameSession.levelCap) {
            session.addPet(pet, countsForQuests: false)
            session.spendSkillPointsEvenly(for: pet.id)
            session.data.activePetID = pet.id
        }
        SaveStore.save(session.data)
        return slot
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
