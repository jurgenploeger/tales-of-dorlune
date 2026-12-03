import Foundation
import Testing
import SpriteKit
@testable import TalesOfDorlune

/// Curated outfits (items.json `outfit`, `OutfitArt`): new body wear drawn from whole hero sheets. Old
/// saves and old armour are read and drawn as before; nothing converts.
@MainActor
struct OutfitTests {
    private var outfits: [ItemDef] { Content.shared.items.filter { $0.outfit != nil } }

    private func pixels(_ texture: SKTexture) -> [UInt8] {
        let image = ArtLibrary.shared.picture(of: texture)
        return PixelImage.pixels(of: image, width: image.width, height: image.height) ?? []
    }

    /// How many rows the frame paints, top to bottom.
    private func paintedHeight(_ texture: SKTexture) -> Int {
        let image = ArtLibrary.shared.picture(of: texture)
        let bytes = PixelImage.pixels(of: image, width: image.width, height: image.height) ?? []
        let rows = (0..<image.height).filter { y in (0..<image.width).contains { bytes[(y * image.width + $0) * 4 + 3] != 0 } }
        guard let first = rows.first, let last = rows.last else { return 0 }
        return last - first + 1
    }

    private func heroFrame() -> [UInt8] {
        let cycle = ArtLibrary.shared.walkCycle(GameSession.heroArt)
        return pixels(cycle.chibi?.walk[ChibiHeading.south.rawValue][0] ?? cycle.frames(.down)[0])
    }

    private func veteran(race: String = "human") -> SaveData {
        var save = GameSession.newGame(name: "Veteran", raceID: race).data
        save.hero.classID = "fighter"
        save.hero.level = 30
        let worn: [ItemType: String] = [
            .armor: "chain_mail", .head: "chain_coif", .gloves: "leather_gloves", .boots: "straw_sandals",
            .necklace: "shell_pendant", .accessory: "ruby_ring", .weapon: "wooden_sword",
        ]
        for (slot, id) in worn { save.hero.equipment[slot] = id }
        return save
    }

    @Test func outfitsAreBodyWearSoldInAShop() throws {
        #expect(outfits.count == 2)
        let stocked = Set(Content.shared.maps.flatMap { ($0.npcs ?? []).flatMap { $0.stock ?? [] } })
        for outfit in outfits {
            #expect(outfit.type == .armor)
            #expect(stocked.contains(outfit.id), "no shop sells \(outfit.id)")
            #expect(outfit.canBeDyed && outfit.takesTrim)
            #expect(outfit.hides?.contains(.head) == true && outfit.hides?.contains(.weapon) != true)
            #expect(outfit.sheets == nil && outfit.headpiece == nil)
        }
    }

    @Test func anOldSaveLoadsWithTheSameEquipmentAndStats() throws {
        let save = veteran()
        let before = GameSession(data: save)
        // A save written before outfits existed: the same JSON, read back as a player's game would be.
        let raw = try JSONEncoder().encode(save)
        let json = try #require(try JSONSerialization.jsonObject(with: raw) as? [String: Any])
        let loaded = try SaveStore.imported(JSONSerialization.data(withJSONObject: json))
        let after = GameSession(data: loaded)
        #expect(loaded.hero.equipment == save.hero.equipment)
        #expect(after.heroStats == before.heroStats)
        #expect(after.data.inventory == before.data.inventory)
        #expect(GameSession.lookKey(for: loaded.hero) == GameSession.lookKey(for: save.hero))
        // No old armour is an outfit, so none is drawn through the outfit sheets.
        let human = Content.shared.race("human")
        for armour in Content.shared.items where armour.type == .armor && armour.outfit == nil {
            #expect(GameSession.outfitFitting(race: human, look: .standard, armor: armour, weapon: nil) == nil)
        }
    }

    @Test func equippingAndUnequippingAnOutfitIsReversible() throws {
        for outfit in outfits {
            var save = veteran(race: "elf")
            save.inventory[outfit.id] = 1
            let session = GameSession(data: save)
            session.applyLook()
            let equipment = session.data.hero.equipment
            let stats = session.heroStats
            let plain = heroFrame()

            session.equip(outfit.id)
            #expect(session.equipped(.armor)?.id == outfit.id)
            #expect(session.count(of: "chain_mail") == 1)
            // Every other piece stays on, and its stats still count.
            for slot in ItemType.equipmentSlots where slot != .armor {
                #expect(session.data.hero.equipment[slot] == equipment[slot])
            }
            let chain = try #require(Content.shared.item("chain_mail")?.stats)
            #expect(session.heroStats + chain == stats + (outfit.stats ?? Stats()))
            let cycle = ArtLibrary.shared.walkCycle(GameSession.heroArt)
            let chibi = try #require(cycle.chibi)
            #expect(cycle.size == ChibiMotion.size)
            // NPC size: 36 painted rows standing, 35 breathing in; never the old 35/51 reduction.
            let standing = paintedHeight(chibi.idle[ChibiHeading.south.rawValue][0])
            #expect((35...36).contains(standing), "painted \(standing) rows")
            #expect(heroFrame() != plain)

            session.equip("chain_mail")
            #expect(session.data.hero.equipment == equipment)
            #expect(session.heroStats == stats)
            #expect(session.count(of: outfit.id) == 1)
            #expect(heroFrame() == plain)

            session.equip(outfit.id)
            session.unequip(.armor)
            #expect(session.equipped(.armor) == nil)
            #expect(session.count(of: outfit.id) == 1)
        }
    }

    @Test func outfitSheetsRegisterForBothRacesAndAllHairStyles() throws {
        let manifest = try #require(OutfitArt.shared.manifest)
        let styles = Content.shared.appearance.styles.map(\.id)
        #expect(styles.allSatisfy { manifest.styleLength[$0] != nil }, "a saved hairstyle has no hair length")
        #expect(Set(styles.map { OutfitArt.shared.length(for: $0) }) == ["short", "long"])
        let sword = Content.shared.item("wooden_sword")
        for outfit in outfits {
            for raceID in ["human", "elf"] {
                let race = Content.shared.race(raceID)
                for length in ["short", "long"] {
                    #expect(OutfitArt.shared.hasSheets(outfit: try #require(outfit.outfit), race: raceID, length: length))
                }
                for style in styles {
                    var look = Look.standard
                    look.style = style
                    let fitting = try #require(GameSession.outfitFitting(race: race, look: look, armor: outfit, weapon: sword),
                                               "\(outfit.id) \(raceID) \(style)")
                    #expect(fitting.race == raceID)
                    let motion = try #require(OutfitArt.shared.motion(fitting))
                    #expect(motion.walk.count == 8 && motion.walk.allSatisfy { $0.count == 8 })
                    #expect(motion.idle.count == 8 && motion.idle.allSatisfy { $0.count == 4 })
                    #expect(motion.blink.count == 8 && motion.blink.allSatisfy { $0.count == 4 })
                    #expect(motion.attack?.count == 8 && motion.attack?.allSatisfy { $0.count == 6 } == true)
                }
            }
        }
        // A race with no outfit sheets keeps the existing art.
        if let dwarf = Content.shared.races.first(where: { $0.id == "dwarf" }) {
            #expect(GameSession.outfitFitting(race: dwarf, look: .standard, armor: outfits.first, weapon: nil) == nil)
        }
    }

    @Test func outfitsBlinkWithBothEyesOrNone() throws {
        for outfit in outfits {
            for raceID in ["human", "elf"] {
                for style in ["crop", "long"] {
                    var look = Look.standard
                    look.style = style
                    let fitting = try #require(GameSession.outfitFitting(race: Content.shared.race(raceID), look: look,
                                                                          armor: outfit, weapon: nil))
                    let motion = try #require(OutfitArt.shared.motion(fitting))
                    // Facing you or side on the eyes shut; from behind there are none to shut.
                    for heading in [ChibiHeading.east, .south, .west, .southeast, .southwest] {
                        let shut = (0..<4).filter { pixels(motion.blink[heading.rawValue][$0]) != pixels(motion.idle[heading.rawValue][$0]) }
                        #expect(!shut.isEmpty, "\(outfit.id) \(raceID) \(style) \(heading) never blinks")
                    }
                    for heading in [ChibiHeading.north, .northeast, .northwest] {
                        for column in 0..<4 {
                            #expect(pixels(motion.blink[heading.rawValue][column]) == pixels(motion.idle[heading.rawValue][column]))
                        }
                    }
                }
            }
        }
    }

    @Test func aDyedOutfitRoundTrips() throws {
        let outfit = try #require(outfits.first { $0.id == "outfit_traveller" })
        let id = ItemDef.dyedID(outfit.id, with: "crimson_dye", trim: "golden_dye")
        let dyed = try #require(Content.shared.item(id))
        #expect(dyed.baseID == outfit.id && dyed.dyeID == "crimson_dye" && dyed.trimDyeID == "golden_dye")
        #expect(dyed.outfit == outfit.outfit)

        var save = veteran()
        save.inventory[outfit.id] = 1
        save.inventory["crimson_dye"] = 1
        save.inventory["golden_dye"] = 1
        let session = GameSession(data: save)
        session.equip(outfit.id)
        let undyed = heroFrame()
        let piece = GameSession.DyePiece(itemID: outfit.id, worn: true)
        #expect(session.dye(piece, with: "crimson_dye")?.id == ItemDef.dyedID(outfit.id, with: "crimson_dye"))
        let main = GameSession.DyePiece(itemID: ItemDef.dyedID(outfit.id, with: "crimson_dye"), worn: true)
        #expect(session.dye(main, with: "golden_dye", trim: true)?.id == id)
        #expect(session.data.hero.equipment.armor == id)
        #expect(heroFrame() != undyed)

        let recovered = GameSession(data: try JSONDecoder().decode(SaveData.self, from: JSONEncoder().encode(session.data)))
        #expect(recovered.data.hero.equipment.armor == id)
        let fitting = try #require(GameSession.outfitFitting(race: recovered.heroAppearanceRace, look: recovered.data.hero.look ?? .standard,
                                                              armor: recovered.equipped(.armor), weapon: nil))
        #expect(fitting.mainDye == "crimson_dye" && fitting.trimDye == "golden_dye")

        // Washed out, it's the outfit it was.
        #expect(session.washOut(GameSession.DyePiece(itemID: id, worn: true))?.id == outfit.id)
        #expect(heroFrame() == undyed)
    }
}
