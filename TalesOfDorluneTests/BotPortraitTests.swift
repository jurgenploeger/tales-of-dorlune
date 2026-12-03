import Testing
import UIKit
@testable import TalesOfDorlune

@MainActor
struct DollAvatarTests {
    @Test func combatantsUseTheSameRegisteredPortraitAsTheWorld() throws {
        let session = GameSession.newGame(name: "Synthetic hero", raceID: "human")
        let look = Look(hair: "white", outfit: "black", skin: "brown", gender: "other", style: "braids")
        let person = Adventurer(id: UUID(uuidString: "424F5452-4556-4945-5700-00000100000A")!, name: "Synthetic rival",
                                raceID: "dwarf", classID: "fighter", level: 35, look: look)
        let worldArt = session.artID(for: person)
        let controller = BattleController.duel(with: person, session: session)
        let fighter = try #require(controller.combatants.first { $0.source == .rival(person.id) })
        #expect(fighter.art == worldArt)
        #expect(try pixels(fighter.art) == pixels(worldArt))
        session.postChat("Synthetic chat", from: person.name, kind: .adventurer, art: worldArt, adventurer: person)
        #expect(session.chat.last?.art == worldArt)
    }

    @Test func namedDollsUseTheSameStandingFrameAsTheWorld() throws {
        let art = ArtLibrary.shared
        let elder = try #require(Content.shared.npc("elder"))
        let map = try #require(Content.shared.home(ofNPC: elder.id))
        let standing = try #require(art.npcWalkCycle(elder, mapID: map.id).standing(.down))
        let worldFrame = art.picture(of: standing)
        let doll = try #require(art.npcDoll(elder, mapID: map.id).cgImage)
        #expect(doll.width == worldFrame.width && doll.height == worldFrame.height)
        #expect(PixelImage.pixels(of: doll, width: worldFrame.width, height: worldFrame.height)
                == PixelImage.pixels(of: worldFrame, width: worldFrame.width, height: worldFrame.height))
        let avatar = try #require(art.npcAvatar(elder.art).cgImage)
        #expect(avatar.width == avatar.height && avatar.width < worldFrame.width)
        let waystone = try #require(art.npcAvatar("waystone").cgImage)
        #expect(try PixelImage.pixels(of: waystone, width: waystone.width, height: waystone.height) == pixels("waystone"))
    }

    @Test func illustratedPortraitsAreReservedForConversations() throws {
        let library = ArtLibrary.shared
        let elder = try #require(Content.shared.npc("elder"))
        let bust = try #require(library.npcConversationPortrait(elder.art))
        #expect(bust === library.artImage("portrait_npc_elder_neutral"))
        #expect(library.npcAvatar(elder.art) !== bust)
        #expect(library.npcConversationPortrait("waystone") == nil)
        if GameSession.temporaryHumanNPCArt("npc_smith") != nil {
            // A paused dwarf shows their human look's portrait (0.9.281), never the dwarf one.
            let smith = library.npcConversationPortrait("npc_smith")
            #expect(smith != nil && smith === library.artImage("portrait_npc_smith_human_neutral"))
            #expect(smith !== library.artImage("portrait_npc_smith_neutral"))
        }
        let resources = Bundle.main.resourceURL!
        let art = resources.appendingPathComponent("art")
        #expect(!FileManager.default.fileExists(atPath: art.appendingPathComponent("bot-portraits").path))
        #expect(!FileManager.default.fileExists(atPath: art.appendingPathComponent("player-portraits").path))
    }

    private func pixels(_ id: String) throws -> [UInt8] {
        let face = try #require(ArtLibrary.shared.face(id).cgImage)
        return try #require(PixelImage.pixels(of: face, width: face.width, height: face.height))
    }
}
