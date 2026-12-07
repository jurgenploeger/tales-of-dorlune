import Foundation
import Testing
import SpriteKit
@testable import TalesOfDorlune

/// The hero's sprite follows the Hat slot at once (the user, 2026-12-01: the Hero tab showed a
/// Santa hat in the slot and the Goldleaf helm still on the hero).
@MainActor
struct HatSwapTests {
    private func heroFrame() -> Data {
        let cycle = ArtLibrary.shared.walkCycle(GameSession.heroArt)
        let texture = cycle.chibi?.walk[0][0] ?? cycle.frames(.down)[0]
        let image = ArtLibrary.shared.picture(of: texture)
        return (image.dataProvider?.data as Data?) ?? Data()
    }

    @Test func swappingAHelmForTheSantaHatRedrawsTheHero() throws {
        var save = GameSession.newGame(name: "Synthetic hero", raceID: "human").data
        save.hero.classID = "fighter"
        save.hero.level = GameSession.levelCap
        let outfit: [ItemType: String] = [
            .armor: "goldleaf_plate", .head: "goldleaf_helm", .gloves: "goldleaf_gauntlets", .boots: "goldleaf_boots",
            .necklace: "goldleaf_pendant", .accessory: "goldleaf_ring", .weapon: "goldleaf_blade",
            .legs: "goldleaf_legplates", .cape: "legend_cape",
        ]
        for (slot, id) in outfit { save.hero.equipment[slot] = id }
        save.inventory["santa_hat"] = 1
        let session = GameSession(data: save)
        session.applyLook()
        let helm = heroFrame()

        session.equip("santa_hat")
        #expect(session.equipped(.head)?.id == "santa_hat")
        let swapped = heroFrame()
        #expect(helm != swapped)

        // The same as the hero drawn fresh from that save.
        ArtLibrary.shared.register(GameSession.heroArt, from: "player_walk", recolor: [], key: UUID().uuidString)
        GameSession(data: session.data).applyLook()
        #expect(heroFrame() == swapped)
    }
}
