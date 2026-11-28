import Foundation
import Testing
@testable import TalesOfDorlune

@MainActor
struct RangerGearTests {
    @Test func bowsAndOpenHatsUseNormalShopEquipmentAndSavePaths() throws {
        let ids = ["short_bow", "long_bow", "waywatch_sallet", "reedguard_helm", "wayfarer_beret"]
        let content = Content.shared
        let stocked = Set(content.maps.flatMap { ($0.npcs ?? []).flatMap { $0.stock ?? [] } })
        #expect(Set(ids).isSubset(of: stocked))

        let novice = GameSession.newGame(name: "Test", raceID: "elf")
        let short = try #require(content.item("short_bow"))
        #expect(short.isBow)
        #expect(novice.equipIssue(short) != nil)
        var save = novice.data
        save.hero.classID = "tamer"
        save.hero.level = 24
        save.gold = 2_000
        let ranger = GameSession(data: save)
        for id in ids {
            let item = try #require(content.item(id))
            #expect(ranger.equipIssue(item) == nil)
            #expect(ranger.buy(id))
            ranger.equip(id)
            #expect(ranger.equipped(item.type)?.id == id)
        }
        let encoded = try JSONEncoder().encode(ranger.data)
        let recovered = GameSession(data: try JSONDecoder().decode(SaveData.self, from: encoded))
        #expect(recovered.equipped(.weapon)?.id == "long_bow")
        #expect(recovered.equipped(.head)?.id == "wayfarer_beret")
        recovered.unequip(.weapon)
        #expect(recovered.equipped(.weapon) == nil)
        #expect(recovered.count(of: "long_bow") == 1)
    }

    @Test func arrowUsesEightArtDirectionsAndBoundedTravelTime() {
        let origin = CGPoint.zero
        for (index, pair) in [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)].enumerated() {
            #expect(Archery.heading(from: origin, to: CGPoint(x: pair.0, y: pair.1)) == index)
        }
        #expect(Archery.travelTime(from: origin, to: origin) == 0.14)
        #expect(Archery.travelTime(from: origin, to: CGPoint(x: 1_000, y: 0)) == 0.45)
    }
}
