import Testing
import UIKit
@testable import TalesOfDorlune

@MainActor
struct BotPortraitTests {
    @Test(arguments: ["human", "elf", "dwarf"])
    func usesResolvedBodyAndHair(_ raceID: String) throws {
        let race = Content.shared.appearanceRace(raceID)
        let defaultBody = raceID == "elf" ? "female" : "male"
        let old = Look(hair: "blue", outfit: "green", skin: "deep")
        let resolved = Look(hair: old.hair, outfit: old.outfit, skin: old.skin,
                            gender: defaultBody, style: GameSession.style(for: old, race: race))
        let first = GameSession.registerPerson(race: raceID, look: old)
        let second = GameSession.registerPerson(race: raceID, look: resolved)
        let twin = GameSession.registerPerson(race: raceID, look: old)
        #expect(first == twin)
        #expect(try pixels(first) == pixels(second))

        var changed = resolved
        changed.hair = "white"
        let new = GameSession.registerPerson(race: raceID, look: changed)
        #expect(try pixels(first) != pixels(new))
    }

    @Test func visibleGearDyesAndSeasonalLayerAreCapturedInTheRegisteredID() throws {
        let look = Look(hair: "purple", outfit: "blue", skin: "tan", gender: "other", style: "spiky")
        let armor = try #require(Content.shared.item("ruby_plate"))
        let dyed = try #require(Content.shared.item("ruby_plate~snow_white_dye~crimson_dye"))
        let helmet = try #require(GameSession.headpiece(of: armor))
        let crown = try #require(Content.shared.item("red_party_hat"))
        let neck = try #require(Content.shared.item("moonstone_pendant"))
        let old = GameSession.registerPerson(race: "human", look: look, armor: armor, worn: [helmet, neck])
        let before = try pixels(old)
        let new = GameSession.registerPerson(race: "human", look: look, armor: dyed, worn: [crown, neck])
        #expect(try pixels(new) != before)
        #expect(try pixels(old) == before)

        let main = try #require(Content.shared.item("ruby_plate~snow_white_dye"))
        let mainOnly = GameSession.registerPerson(race: "human", look: look, armor: main, worn: [crown, neck])
        #expect(try pixels(mainOnly) != pixels(new))
    }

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

    @Test func unregisteredLooksKeepTheSpritePortrait() throws {
        let unsupported = Look(hair: "unregistered-color", outfit: "green", skin: "tan")
        let id = GameSession.registerPerson(race: "elf", look: unsupported)
        let art = ArtLibrary.shared
        #expect(art.botAvatar(id) == nil)
        #expect(art.avatar(id) === art.face(id))
        #expect(art.botAvatar("jelly") == nil)
    }

    @Test func namedSpeakersUseTheirOwnNeutralArtWhenAvailable() throws {
        let art = ArtLibrary.shared
        let elder = try #require(Content.shared.npc("elder"))
        let source = try #require(NPCPortrait.image(for: elder.art)?.cgImage)
        let crop = try #require(source.cropping(to: CGRect(x: (source.width - 112) / 2, y: 0,
                                                         width: 112, height: 112)))
        let avatar = try #require(art.npcAvatar(elder.art).cgImage)
        #expect(PixelImage.pixels(of: avatar, width: 112, height: 112) == PixelImage.pixels(of: crop, width: 112, height: 112))
        #expect(art.npcAvatar("waystone") === art.face("waystone"))
        #expect(art.avatar("jelly") === art.face("jelly"))
    }

    private func pixels(_ id: String) throws -> [UInt8] {
        let portrait = try #require(ArtLibrary.shared.botAvatar(id)?.cgImage)
        #expect(portrait.width == 112 && portrait.height == 112)
        let pixels = try #require(PixelImage.pixels(of: portrait, width: 112, height: 112))
        #expect(stride(from: 3, to: pixels.count, by: 4).allSatisfy { pixels[$0] == 0 || pixels[$0] == 255 })
        return pixels
    }
}
