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

    @Test func arrowsLeaveUpwardAndReachTheirTargetsAtTheSameTravelTimes() {
        let origin = CGPoint(x: 20, y: 20)
        for way: CGFloat in [-1, 1] {
            for height: CGFloat in [-100, 0, 100] {
                let target = CGPoint(x: origin.x + 120 * way, y: origin.y + height)
                let shot = Archery.Shot(from: origin, to: target, way: way, pitch: 2)
                #expect(shot.tip(at: 0) == origin)
                #expect(shot.heading(at: 0) == (way > 0 ? 8 : 9))
                #expect(shot.tip(at: 0.02).y > origin.y)
                #expect((shot.tip(at: 0.02).x - origin.x) * way > 0)
                #expect(shot.tip(at: 1) == target)
            }
        }
        #expect(Archery.travelTime(from: origin, to: origin) == 0.14)
        #expect(Archery.travelTime(from: origin, to: CGPoint(x: 1_000, y: 0)) == 0.45)
    }
}
