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

        let before = try heroPixels(hero)
        hero.equipment.legs = "mage_pantaloons"
        let after = try heroPixels(hero)
        #expect(after == before)
    }

    @Test func swappingPantsPreservesEveryEquippedBootPixel() throws {
        let session = GameSession.newGame(name: "Test", raceID: "human")
        var hero = session.data.hero
        hero.equipment.armor = "leather_vest"
        hero.equipment.legs = nil
        hero.equipment.boots = nil
        let bare = try heroPixels(hero)
        hero.equipment.boots = "traveler_boots"
        let boots = try heroPixels(hero)
        hero.equipment.legs = "sapphire_legplates"
        let both = try heroPixels(hero)
        hero.equipment.boots = nil
        let pants = try heroPixels(hero)

        let pixels = stride(from: 0, to: bare.count, by: 4).map { $0..<($0 + 4) }
        let footwear = pixels.filter { boots[$0] != bare[$0] }
        #expect(!footwear.isEmpty)
        #expect(boots != both)
        #expect(footwear == pixels.filter { both[$0] != pants[$0] })
        #expect(footwear.allSatisfy { boots[$0] == both[$0] && bare[$0] == pants[$0] })
    }

    private func heroPixels(_ hero: Hero) throws -> [UInt8] {
        let id = "legwear-test-" + UUID().uuidString
        GameSession.registerHero(hero, as: id)
        let image = try #require(ArtLibrary.shared.artImage(id)?.cgImage)
        return try #require(PixelImage.pixels(of: image, width: image.width, height: image.height))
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
