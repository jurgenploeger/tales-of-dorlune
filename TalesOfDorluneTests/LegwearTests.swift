import Foundation
import Testing
import UIKit
@testable import TalesOfDorlune

@MainActor
struct LegwearTests {
    @Test func existingEquipmentDecodesAndLegwearRoundTrips() throws {
        let json = Data(#"{"weapon":"wooden_sword","armor":"cloth_tunic","boots":"straw_sandals"}"#.utf8)
        var equipment = try JSONDecoder().decode(Equipment.self, from: json)
        #expect(equipment[.legs] == nil)
        equipment[.legs] = "cloth_trousers"
        let reloaded = try JSONDecoder().decode(Equipment.self, from: JSONEncoder().encode(equipment))
        #expect(reloaded == equipment)
        #expect(reloaded.weapon == "wooden_sword")
        #expect(reloaded.armor == "cloth_tunic")
        #expect(reloaded.boots == "straw_sandals")
    }

    @Test func allLegwearIsAvailableFromItsBodyArmor() throws {
        let session = GameSession.newGame(name: "Test", raceID: "human")
        let armors = session.content.items.filter { $0.type == .armor }
        let legs = session.content.items.filter { $0.type == .legs }
        #expect(armors.count == legs.count)
        let originalBag = session.data.inventory
        for armor in armors {
            session.data.inventory = [armor.id: 1]
            let match = try #require(session.claimableLegwear(for: armor))
            #expect(match.matchingArmor == armor.id)
            #expect(match.level == armor.level)
            #expect(match.classes == armor.classes)
            #expect(match.price == 0)
            #expect(match.stats == nil)
        }
        session.data.inventory = originalBag
    }

    @Test func aFullRobePreservesItsPixelsOverEquippedLegwear() throws {
        let session = GameSession.newGame(name: "Test", raceID: "elf")
        var hero = session.data.hero
        hero.equipment.armor = "mage_robe"

        func pixels(for hero: Hero) throws -> [UInt8] {
            let id = "legwear-robe-test-" + UUID().uuidString
            GameSession.registerHero(hero, as: id)
            let image = try #require(ArtLibrary.shared.artImage(id)?.cgImage)
            return try #require(PixelImage.pixels(of: image, width: image.width, height: image.height))
        }

        let before = try pixels(for: hero)
        hero.equipment.legs = "mage_pantaloons"
        let after = try pixels(for: hero)
        #expect(after == before)
    }

    @Test func claimedLegwearCanBeSwappedWithoutOwningItsArmor() throws {
        let session = GameSession.newGame(name: "Test", raceID: "human")
        let slot = try #require(session.data.slot)
        defer { SaveStore.delete(slot: slot) }
        let cloth = try #require(session.equipped(.armor))
        let leather = try #require(session.content.item("leather_vest"))
        let clothLegs = "cloth_trousers"
        let leatherLegs = "leather_breeches"

        #expect(session.claimableLegwear(for: leather) == nil)
        #expect(session.claimLegwear(for: cloth))
        #expect(session.addItem(leather.id))
        #expect(session.claimLegwear(for: leather))
        #expect(!session.claimLegwear(for: leather))
        #expect(session.removeItem(leather.id))
        #expect(!session.owns(leather.id))

        let stats = session.heroStats
        let look = session.heroLookKey
        session.equip(leatherLegs)
        #expect(session.equipped(.legs)?.id == leatherLegs)
        #expect(session.equipped(.armor)?.id == cloth.id)
        #expect(session.heroLookKey != look)
        #expect(session.heroStats == stats)

        session.equip(clothLegs)
        #expect(session.count(of: leatherLegs) == 1)
        #expect(!session.claimLegwear(for: cloth))
        session.unequip(.legs)
        #expect(session.equipped(.legs) == nil)
        #expect(session.heroLookKey == look)
        #expect(session.count(of: clothLegs) == 1)
        session.deposit(clothLegs)
        #expect(!session.claimLegwear(for: cloth))
        #expect(session.sell(leatherLegs) == nil)
    }
}
