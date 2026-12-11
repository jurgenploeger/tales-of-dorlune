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
        // No old armour is an outfit, so none is drawn through the outfit sheets; the starter tunic alone
        // is the starter outfit, and with anything else on it's drawn as before.
        let human = Content.shared.race("human")
        for armour in Content.shared.items where armour.type == .armor && armour.outfit == nil {
            let fitting = GameSession.outfitFitting(race: human, look: .standard, armor: armour, weapon: nil)
            #expect(armour.id == GameSession.starterTunic ? fitting?.outfit == OutfitArt.starter : fitting == nil, "\(armour.id)")
            #expect(GameSession.outfitFitting(race: human, look: .standard, armor: armour, weapon: nil, plain: false) == nil)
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
            // 48 painted rows standing, 47 breathing out; never the old 35/51 reduction.
            let standing = paintedHeight(chibi.idle[ChibiHeading.south.rawValue][0])
            #expect((47...48).contains(standing), "painted \(standing) rows")
            #expect(abs(chibi.idleStep - 0.9) < 0.0001 && abs(chibi.walkStep - 0.083) < 0.0001)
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

    /// Faces that don't blink (tools/check_content.py `OUTFIT_BLINK_OWED`): Outfit B rev 3's long-haired humans
    /// facing SW, the far eye too unclear to box (2026-12-04, the Pixelart Designer).
    private static let blinkOwed: Set<String> = ["outfit_steel human long southwest"]

    @Test func outfitsBlinkWithBothEyesOrNone() throws {
        for outfit in outfits {
            for raceID in ["human", "elf"] {
                for style in ["crop", "long"] {
                    var look = Look.standard
                    look.style = style
                    let fitting = try #require(GameSession.outfitFitting(race: Content.shared.race(raceID), look: look,
                                                                          armor: outfit, weapon: nil))
                    let motion = try #require(OutfitArt.shared.motion(fitting))
                    // Facing you or side on the eyes shut; from straight behind there are none to shut (half turned
                    // away, NE and NW, the 48-pixel sheets show an eye, and it blinks).
                    for heading in [ChibiHeading.east, .south, .west, .southeast, .southwest]
                    where !Self.blinkOwed.contains("\(outfit.id) \(raceID) \(style) \(heading)") {
                        let shut = (0..<4).filter { pixels(motion.blink[heading.rawValue][$0]) != pixels(motion.idle[heading.rawValue][$0]) }
                        #expect(!shut.isEmpty, "\(outfit.id) \(raceID) \(style) \(heading) never blinks")
                    }
                    for heading in [ChibiHeading.north] {
                        for column in 0..<4 {
                            #expect(pixels(motion.blink[heading.rawValue][column]) == pixels(motion.idle[heading.rawValue][column]))
                        }
                    }
                }
            }
        }
    }

    /// A new hero, in nothing but the starter tunic, is drawn in the starter outfit (the user, 2026-12-04: "C is
    /// the starter look when nothing is worn"); anything else worn, or a race with no sheets, keeps the old art.
    @Test func aNewHeroWearsTheStarterOutfit() throws {
        for raceID in ["human", "elf"] {
            let session = GameSession.newGame(name: "New", raceID: raceID)
            #expect(session.equipped(.armor)?.id == GameSession.starterTunic)
            session.applyLook()
            let cycle = ArtLibrary.shared.walkCycle(GameSession.heroArt)
            let chibi = try #require(cycle.chibi, "\(raceID) has no outfit motion")
            let standing = paintedHeight(chibi.idle[ChibiHeading.south.rawValue][0])
            #expect((47...48).contains(standing), "\(raceID) painted \(standing) rows")
            let fitting = try #require(GameSession.outfitFitting(race: session.heroAppearanceRace, look: session.data.hero.look ?? .standard,
                                                                  armor: session.equipped(.armor), weapon: nil))
            #expect(fitting.outfit == OutfitArt.starter && fitting.weapon == nil)
            for length in ["short", "long"] {
                #expect(OutfitArt.shared.hasSheets(outfit: OutfitArt.starter, race: raceID, length: length))
            }
        }
        // A veteran's save (chain mail, a coif and the rest) is drawn as before.
        let veteran = GameSession(data: veteran())
        veteran.unequip(.armor)
        #expect(GameSession.outfitFitting(race: veteran.heroAppearanceRace, look: .standard, armor: nil, weapon: nil, plain: false) == nil)
        if let dwarf = Content.shared.races.first(where: { $0.id == "dwarf" }) {
            #expect(GameSession.outfitFitting(race: dwarf, look: .standard, armor: nil, weapon: nil) == nil)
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

    /// The cartoon starter (art/outfits `cartoon_starter`, 3 pixels a point): its frames are 192 pixels
    /// shown as the same 64-point cell, painted 144 rows tall, and blue hair leaves nothing orange in it.
    @Test func theCartoonStarterDrawsAtThreePixelsAPointAndRecoloursByTone() throws {
        var look = Look(hair: "blue", outfit: "green", skin: "fair", style: "crop")
        let fitting = try #require(OutfitArt.shared.cartoonFitting(race: "human", style: "crop", look: look, mainDye: "lavender_dye"))
        let motion = try #require(OutfitArt.shared.motion(fitting))
        let south = motion.idle[ChibiHeading.south.rawValue][0]
        let image = ArtLibrary.shared.picture(of: south)
        #expect(image.width == 192 && image.height == 192)
        #expect((142...145).contains(paintedHeight(south)))
        #expect(south.filteringMode == .linear)
        // Every pixel the recolour changed (hair and tunic) is clear of ginger's orange: no specks left at
        // the anti-aliased edges. Skin, boots and the gold clasps aren't touched and may be orange-ish.
        let blue = pixels(south)
        look.hair = "ginger"
        let gingerFitting = try #require(OutfitArt.shared.cartoonFitting(race: "human", style: "crop", look: look))
        let ginger = pixels(try #require(OutfitArt.shared.motion(gingerFitting)).idle[ChibiHeading.south.rawValue][0])
        #expect(blue.count == ginger.count)
        let changed = stride(from: 0, to: min(blue.count, ginger.count), by: 4).filter { blue[$0..<($0 + 3)] != ginger[$0..<($0 + 3)] }
        #expect(changed.count > 2000)
        #expect(Self.orangePixels(ginger, at: changed) > 300)
        #expect(Self.orangePixels(blue, at: changed) == 0)
        // The pixel outfits still draw as before: the starter is still 64 pixels with hard pixels.
        let old = try #require(OutfitArt.shared.starterFitting(race: "human", style: "crop", look: look))
        let oldFrame = try #require(OutfitArt.shared.motion(old)).idle[ChibiHeading.south.rawValue][0]
        #expect(ArtLibrary.shared.picture(of: oldFrame).width == 64)
        #expect(oldFrame.filteringMode == .nearest)
    }

    /// Bright opaque pixels of ginger's hue among `indices`: red well over green, green clearly over blue.
    private static func orangePixels(_ bytes: [UInt8], at indices: [Int]) -> Int {
        var count = 0
        for i in indices where bytes[i + 3] > 200 {
            let r = Int(bytes[i]), g = Int(bytes[i + 1]), b = Int(bytes[i + 2])
            if r > 150, r - b > 90, g - b > 30, r - g > 40 { count += 1 }
        }
        return count
    }

    /// The Ocean Blue Tunic (items.json `cartoonDye`): sold by Meadowbrook's outfitter, worn at level 2
    /// though body wear is paused, drawn as the cartoon starter in its blue, kept through a reload.
    @Test func oceanBlueTunicIsBoughtWornAndKept() throws {
        let id = "outfit_ocean_blue_tunic"
        let content = Content.shared
        let tunic = try #require(content.item(id))
        #expect(tunic.type == .armor && tunic.level == 2 && !tunic.isPaused)
        let shop = try #require(content.maps.first { $0.id == "meadowbrook" }?.npcs?.first { $0.id == "shop" })
        #expect(shop.stock?.contains(id) == true && shop.stock?.contains("outfit_traveller") == true)

        let novice = GameSession.newGame(name: "Test", raceID: "human")
        #expect(novice.equipIssue(tunic) != nil, "level 1 can't wear it")
        var save = novice.data
        save.hero.level = 2
        save.gold = 100
        let hero = GameSession(data: save)
        #expect(hero.buy(id))
        #expect(hero.data.gold == 100 - tunic.price)
        #expect(hero.count(of: id) == 1)
        hero.equip(id)
        #expect(hero.equipped(.armor)?.id == id)
        #expect(hero.count(of: id) == 0)

        let recovered = GameSession(data: try JSONDecoder().decode(SaveData.self, from: JSONEncoder().encode(hero.data)))
        #expect(recovered.equipped(.armor)?.id == id)
        recovered.unequip(.armor)
        #expect(recovered.equipped(.armor) == nil)
        #expect(recovered.count(of: id) == 1)
        recovered.equip(id)
        let again = GameSession(data: try JSONDecoder().decode(SaveData.self, from: JSONEncoder().encode(recovered.data)))
        #expect(again.equipped(.armor)?.id == id)

        let look = try #require(again.data.hero.look)
        let race = content.race("human")
        let style = GameSession.style(for: look, race: race)
        #expect(OutfitArt.shared.cartoonFitting(race: "human", style: style, look: look, mainDye: tunic.cartoonDye) != nil)
    }
}

