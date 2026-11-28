import Foundation
import Testing
import UIKit
@testable import TalesOfDorlune

@MainActor
struct WornAccessoryTests {
    @Test func catalogHasExactlyOneNativeDesignPerAccessory() {
        let ids = Content.shared.items.filter { $0.type == .accessory }.map(\.id)
        #expect(Set(ids) == Set(AccessoryArt.byItem.keys))
    }

    @Test func heroRegistrationDrawsEverySavedAccessory() throws {
        let session = GameSession.newGame(name: "Test", raceID: "human")
        var hero = session.data.hero
        let before = try render(hero)
        for item in session.content.items where item.type == .accessory {
            hero.equipment[.accessory] = item.id
            let oldFormat = try JSONEncoder().encode(hero.equipment)
            hero.equipment = try JSONDecoder().decode(Equipment.self, from: oldFormat)
            #expect(hero.equipment[.accessory] == item.id)
            #expect(try render(hero) != before)
        }
    }

    private func render(_ hero: Hero) throws -> [UInt8] {
        let id = "worn-accessory-test-" + UUID().uuidString
        GameSession.registerHero(hero, as: id)
        let image = try #require(ArtLibrary.shared.artImage(id)?.cgImage)
        return try #require(PixelImage.pixels(of: image, width: image.width, height: image.height))
    }
}
