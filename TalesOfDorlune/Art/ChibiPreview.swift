import ImageIO
import SpriteKit

/// Extra directions used by the 64 px sheets. The game's four-way facing and movement
/// rules remain in Direction. Compass headings here select visual frames only.
nonisolated enum ChibiHeading: Int, CaseIterable {
    case north, northeast, east, southeast, south, southwest, west, northwest

    init(_ direction: Direction) {
        self = switch direction {
        case .up: .north
        case .right: .east
        case .down: .south
        case .left: .west
        }
    }

    init(_ vector: CGVector, keeping current: Self) {
        guard vector.length > 0 else { self = current; return }
        let eighths = atan2(vector.dx, vector.dy) / (.pi / 4)
        let previous = Double(current.rawValue)
        let difference = abs(eighths - previous).truncatingRemainder(dividingBy: 8)
        let row = (Int(eighths.rounded()) + 8) % 8
        self = min(difference, 8 - difference) < 0.58 ? current : Self(rawValue: row)!
    }
}

struct ChibiMotion {
    let walk: [[SKTexture]]
    let idle: [[SKTexture]]
    let blink: [[SKTexture]]
    let attack: [[SKTexture]]?
    static let size = CGSize(width: 64, height: 64)
    // Three clear pixel rows below the standing contact (row 60).
    static let anchor = CGPoint(x: 0.5, y: 3.0 / 64)
    static let idleTime: TimeInterval = 0.3
    static let walkTime: TimeInterval = 0.083
    static let runTime: TimeInterval = 0.05

    var cycle: WalkCycle { cycle(scale: 1) }

    func cycle(scale: CGFloat) -> WalkCycle {
        let cardinal = Dictionary(uniqueKeysWithValues: Direction.allCases.map {
            ($0, walk[ChibiHeading($0).rawValue])
        })
        return WalkCycle(frames: cardinal, size: Self.size * scale, chibi: self)
    }
}

/// Composes both native 64-pixel wardrobe sets. The pilot and town-scale assets have separate roots
/// so missing production sheets cannot pick up similarly named pilot pixels.
final class ChibiPreview {
    static let shared = ChibiPreview(directory: "chibi-preview")
    static let town = ChibiPreview(directory: "chibi")
    // The same standing height in the town renderer is painted in 35 rows instead of 51.
    // Scale the node, so SpriteKit still samples the original 64-pixel frame at display resolution.
    static let playerDisplayScale: CGFloat = 35.0 / 51.0

    struct HeroModels: Decodable {
        struct Model: Decodable {
            struct Hair: Decodable {
                let front: String
                let back: String?
                let trimmedFront: String?
                let trimmedBack: String?
            }

            let body: String
            let face: String
            let blink: String
            let outfit: String
            let portrait: [Int]
            let styles: [String: Hair]

            var portraitRect: CGRect? {
                guard portrait.count == 3 else { return nil }
                let (x, y, side) = (portrait[0], portrait[1], portrait[2])
                guard (0..<64).contains(x), (0..<64).contains(y),
                      (1...min(64 - x, 64 - y)).contains(side) else { return nil }
                return CGRect(x: x, y: y, width: side, height: side)
            }
        }

        let version: Int
        let bodies: [String: Model]
    }

    struct Fitting {
        let race: String
        let style: String
        let look: Look
        let items: [ItemDef]
        var body: String? = nil
        var model: HeroModels.Model? = nil
        var larger = false

        var renderer: ChibiPreview { larger || model == nil ? .shared : .town }
    }

    private enum Pose: String, CaseIterable {
        case idle, walk, attack
        var columns: Int {
            switch self {
            case .idle: 4
            case .walk: 8
            case .attack: 6
            }
        }
    }

    private struct Wardrobe: Decodable {
        struct Piece: Decodable {
            let slot: ItemType
            let sheets: [String]
            let group: String?
            let hair: String?
        }
        struct Swatch: Decodable {
            let hue: Double?
            let saturation: Double?
            let value: Double?
        }
        struct HeadwearHair: Decodable {
            let paperCrownLiftPx: [String: Int]?
        }
        let items: [String: Piece]
        let headwearHair: HeadwearHair?
        let saveStyleToLayer: [String: String]?
        let hair: [String: Swatch]
        let tunic: [String: Swatch]
        let hairProtectedRGB: [String]
    }

    private struct GearDyes: Decodable {
        struct Item: Decodable {
            let sheets: [String]
            let takesTrim: Bool
        }

        let version: Int
        let dyeIDs: [String]
        let items: [String: Item]
    }

    struct GearPalette: Decodable {
        let source: [String]
        let destinations: [String: [String]]

        func colors(for dye: String) -> [UInt32: UInt32]? {
            guard let target = destinations[dye], source.count == target.count else { return nil }
            var result: [UInt32: UInt32] = [:]
            for (old, new) in zip(source, target) {
                guard let from = UInt32(old, radix: 16), let to = UInt32(new, radix: 16),
                      from < 0x1000000, to < 0x1000000, result[from] == nil else { return nil }
                result[from] = to
            }
            return result.isEmpty ? nil : result
        }
    }

    private struct BodyProfiles: Decodable {
        let format: Int
        let sourceColumns: [[Int]]
        let profiles: [String: [[Int]]]
    }

    private struct Skins: Decodable {
        let bodySourceRGB: [String]
        let faceSourceRGB: [String]
        let blinkSourceRGB: [String]
        let sourceRGBToTargetBySaveID: [String: [String: String]]
    }

    private struct NPCs: Decodable {
        struct Entry: Decodable {
            struct Sheet: Decodable { let file: String }
            struct Placement: Decodable { let map: String; let id: String }
            let placements: [Placement]
            let sheets: [String: Sheet]
        }
        let sprites: [String: Entry]
    }

    private struct LocalRoutes: Decodable {
        struct Entry: Decodable {
            struct Appearance: Decodable, Equatable {
                let race: String
                let gender: String?
                let hair: String
                let outfit: String
                let skin: String
                let style: String?
            }
            let route: String
            let look: Appearance
            let baseSheet: String
            let wear: String?
            let head: String?
            let hold: String?
        }
        let localCases: [String: Entry]
    }

    private let root: URL?
    private lazy var heroModels = read("hero-models", as: HeroModels.self)
    private lazy var hairDyes = read("hair-dyes", as: [String: [String: String]].self)
    private lazy var gearDyes = read("gear-dyes", as: GearDyes.self)
    private lazy var gearPalettes = read("gear-dye-colors", as: [String: [String: GearPalette]].self)
    private lazy var bodyProfiles = read("body-profiles", as: BodyProfiles.self)
    private lazy var wardrobe = read("wardrobe", as: Wardrobe.self)
    private lazy var skins = read("skin", as: Skins.self)
    private lazy var npcs = read("npcs", as: NPCs.self)
    private lazy var localRoutes = read("appearance-routes", as: LocalRoutes.self)
    private let images = NSCache<NSString, CGImage>()

    private init(directory: String) {
        root = Bundle.main.resourceURL?.appendingPathComponent("art/\(directory)", isDirectory: true)
        images.totalCostLimit = 32 * 1024 * 1024
    }

    func townFitting(race: String, body: String, style: String, look: Look, items: [ItemDef]) -> Fitting? {
        guard heroModels?.version == 1, let model = heroModels?.bodies[body], model.portraitRect != nil else { return nil }
        let fitting = Fitting(race: race, style: style, look: look, items: items, body: body, model: model,
                              larger: self === Self.shared)
        return supports(fitting) ? fitting : nil
    }

    private func piece(_ item: ItemDef) -> Wardrobe.Piece? {
        wardrobe?.items[item.baseID]
    }

    func supports(_ fitting: Fitting) -> Bool {
        guard let wardrobe, ["human", "elf"].contains(fitting.race),
              wardrobe.hair[fitting.look.hair] != nil,
              wardrobe.tunic[fitting.look.outfit] != nil,
              skins?.sourceRGBToTargetBySaveID[fitting.look.skin] != nil else { return false }
        if let model = fitting.model {
            guard model.styles[fitting.style] != nil else { return false }
        } else if !["tousled", "swept"].contains(fitting.style) {
            return false
        }
        // The fallback preserves the whole existing look when an item is unavailable.
        return fitting.items.allSatisfy { item in
            guard !item.isBow, let piece = piece(item), piece.slot == item.type else { return false }
            if fitting.larger, piece.group == "crown" || piece.group == "santa" {
                // These headpieces are fitted against the two original large hairstyles.
                guard fitting.style == "spiky" || fitting.style == "swept" else { return false }
            }
            return !item.isDyed || dyeColors(item, piece: piece) != nil
        }
    }

    struct DyeColors {
        var main: [UInt32: UInt32]?
        var trim: [UInt32: UInt32]?
    }

    private func dyeColors(_ item: ItemDef, piece: Wardrobe.Piece) -> DyeColors? {
        guard let gearDyes, gearDyes.version == 1, let entry = gearDyes.items[item.baseID],
              entry.sheets == piece.sheets, let channels = gearPalettes?[item.baseID] else { return nil }
        var result = DyeColors()
        if let id = item.dyeID {
            guard gearDyes.dyeIDs.contains(id), let colors = channels["main"]?.colors(for: id) else { return nil }
            result.main = colors
        }
        if let id = item.trimDyeID {
            guard entry.takesTrim, gearDyes.dyeIDs.contains(id),
                  let colors = channels["trim"]?.colors(for: id) else { return nil }
            result.trim = colors
        }
        return result
    }

    static func recoloredGear(_ image: CGImage, mask: CGImage, colors: DyeColors) -> CGImage? {
        let width = image.width, height = image.height
        guard let material = PixelImage.pixels(of: mask, width: width, height: height),
              var pixels = PixelImage.pixels(of: image, width: width, height: height) else { return nil }
        for i in stride(from: 0, to: pixels.count, by: 4) where material[i + 3] != 0 {
            guard material[i + 3] == 255, material[i + 2] == 0, pixels[i + 3] == 255 else { return nil }
            let palette: [UInt32: UInt32]?
            switch (material[i], material[i + 1]) {
            case (255, 0): palette = colors.main
            case (0, 255): palette = colors.trim
            default: return nil
            }
            guard let palette else { continue }
            let old = UInt32(pixels[i]) << 16 | UInt32(pixels[i + 1]) << 8 | UInt32(pixels[i + 2])
            guard let rgb = palette[old] else { return nil }
            pixels[i] = UInt8(rgb >> 16)
            pixels[i + 1] = UInt8(truncatingIfNeeded: rgb >> 8)
            pixels[i + 2] = UInt8(truncatingIfNeeded: rgb)
        }
        return PixelImage.make(pixels, width: width, height: height)
    }

    func hasNPC(_ artID: String, mapID: String, npcID: String) -> Bool {
        npcs?.sprites[artID]?.placements.contains { $0.map == mapID && $0.id == npcID } == true
    }

    func npc(_ id: String) -> ChibiMotion? {
        guard let entry = npcs?.sprites[id] else { return nil }
        func frames(_ key: String, columns: Int) -> [[SKTexture]]? {
            guard let sheet = entry.sheets[key],
                  let image = png("npc/" + URL(fileURLWithPath: sheet.file).lastPathComponent) else { return nil }
            return textures(image, columns: columns)
        }
        guard let idle = frames("idle", columns: 4), let walk = frames("walk", columns: 8),
              let blink = frames("idle_shut", columns: 4) else { return nil }
        return ChibiMotion(walk: walk, idle: idle, blink: blink, attack: nil)
    }

    /// The standing pose's painted height from its native front cell. NPC silhouettes vary,
    /// so preserve each named NPC's original height rather than using the player's ratio.
    func npcStandingHeight(_ id: String) -> CGFloat? {
        guard let sheet = npcs?.sprites[id]?.sheets["idle"],
              let image = png("npc/" + URL(fileURLWithPath: sheet.file).lastPathComponent) else { return nil }
        let side = Int(ChibiMotion.size.height)
        let row = ChibiHeading.south.rawValue
        let bounds = CGRect(x: 0, y: row * side, width: side, height: side)
        guard CGRect(x: 0, y: 0, width: image.width, height: image.height).contains(bounds),
              let frame = image.cropping(to: bounds),
              let pixels = PixelImage.pixels(of: frame, width: side, height: side) else { return nil }
        let painted = (0..<side).filter { y in
            (0..<side).contains { x in pixels[(y * side + x) * 4 + 3] != 0 }
        }
        guard let first = painted.first, let last = painted.last else { return nil }
        return CGFloat(last - first + 1)
    }

    /// Match the seed and the complete resolved look before replacing a local's world art.
    /// A fitted held item travels in the motion frames. Walker still handles the weapon
    /// attachment for the full existing appearance when the fitting does not apply.
    func authoredLocalCycle(seed: String, race: RaceDef, look: Look,
                            wearID: String?, holdID: String?, armor: ItemDef?, head: ItemDef?, held: ItemDef?) -> WalkCycle? {
        let appearance = LocalRoutes.Entry.Appearance(race: race.id, gender: look.gender, hair: look.hair,
                                                      outfit: look.outfit, skin: look.skin, style: look.style)
        guard let route = localRoutes?.localCases[seed], route.route == "exact fitted look",
              route.look == appearance, route.baseSheet == race.sheet(for: look.gender),
              route.wear == wearID, armor?.id == wearID, route.head == head?.id,
              route.hold == holdID, held?.id == holdID else { return nil }
        let items = [armor, head, held].compactMap { $0 }
        let style = GameSession.style(for: look, race: race)
        guard let fitting = townFitting(race: race.id, body: race.sheet(for: look.gender),
                                       style: style, look: look, items: items) else { return nil }
        let scale = self === Self.shared ? Self.playerDisplayScale : 1
        return hero(fitting)?.cycle(scale: scale)
    }

    /// Alternate saved bodies use the verified per-row source columns on the completed pose.
    private func applyBodyProfile(_ image: CGImage, fitting: Fitting) -> CGImage? {
        guard let body = fitting.body, body != "player_walk", body != "elf_walk" else { return image }
        guard let bodyProfiles, bodyProfiles.format == 1,
              let rows = bodyProfiles.profiles[body], rows.count == 8,
              rows.allSatisfy({ $0.count == 64 && $0.allSatisfy(bodyProfiles.sourceColumns.indices.contains) }),
              bodyProfiles.sourceColumns.allSatisfy({ $0.count == 64 && $0.allSatisfy((0..<64).contains) }),
              let source = PixelImage.pixels(of: image, width: image.width, height: image.height) else { return nil }
        var result = source
        for y in 0..<image.height {
            let columns = bodyProfiles.sourceColumns[rows[y / 64][y % 64]]
            if columns.enumerated().allSatisfy({ $0.offset == $0.element }) { continue }
            for x in 0..<image.width {
                let target = (y * image.width + x) * 4
                let original = (y * image.width + x / 64 * 64 + columns[x % 64]) * 4
                result[target..<(target + 4)] = source[original..<(original + 4)]
            }
        }
        return PixelImage.make(result, width: image.width, height: image.height)
    }

    func hero(_ fitting: Fitting) -> ChibiMotion? {
        guard supports(fitting),
              let idle = compose(fitting, pose: .idle, shut: false),
              let shut = compose(fitting, pose: .idle, shut: true),
              let blink = pairedBlink(open: idle, shut: shut, fitting: fitting),
              let walk = compose(fitting, pose: .walk, shut: false),
              let attack = compose(fitting, pose: .attack, shut: false),
              let profiledIdle = applyBodyProfile(idle, fitting: fitting),
              let profiledBlink = applyBodyProfile(blink, fitting: fitting),
              let profiledWalk = applyBodyProfile(walk, fitting: fitting),
              let profiledAttack = applyBodyProfile(attack, fitting: fitting),
              let idleFrames = textures(profiledIdle, columns: 4), let blinkFrames = textures(profiledBlink, columns: 4),
              let walkFrames = textures(profiledWalk, columns: 8),
              let attackFrames = textures(profiledAttack, columns: 6) else { return nil }
        return ChibiMotion(walk: walkFrames, idle: idleFrames, blink: blinkFrames, attack: attackFrames)
    }

    private func read<T: Decodable>(_ file: String, as type: T.Type) -> T? {
        guard let path = root?.appendingPathComponent(file + ".json"),
              let data = try? Data(contentsOf: path) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func png(_ file: String) -> CGImage? {
        if let cached = images.object(forKey: file as NSString) { return cached }
        guard let url = root?.appendingPathComponent(file),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        images.setObject(image, forKey: file as NSString, cost: image.bytesPerRow * image.height)
        return image
    }

    private func textures(_ image: CGImage, columns: Int) -> [[SKTexture]]? {
        guard image.width == 64 * columns, image.height == 512 else { return nil }
        let atlas = SKTexture(cgImage: image)
        atlas.filteringMode = .nearest
        return ChibiHeading.allCases.map { heading in
            (0..<columns).map { column in
                let tile = SKTexture(rect: CGRect(x: CGFloat(column) / CGFloat(columns),
                                                 y: CGFloat(7 - heading.rawValue) / 8,
                                                 width: 1 / CGFloat(columns), height: 1.0 / 8), in: atlas)
                tile.filteringMode = .nearest
                return tile
            }
        }
    }

    private func compose(_ fitting: Fitting, pose: Pose, shut: Bool) -> CGImage? {
        guard let wardrobe, let skins,
              let skin = skins.sourceRGBToTargetBySaveID[fitting.look.skin] else { return nil }
        var items: [ItemType: Wardrobe.Piece] = [:]
        var dyes: [ItemType: DyeColors] = [:]
        for item in fitting.items {
            guard let piece = piece(item), items[item.type] == nil else { return nil }
            items[item.type] = piece
            if item.isDyed {
                guard let colors = dyeColors(item, piece: piece) else { return nil }
                dyes[item.type] = colors
            }
        }
        let hat = items[.head]
        let hairShown = hat?.hair != "hide"
        let trimmed = hat?.hair == "trim"
        let hairPrefix = trimmed ? "hat_hair_" : "hair_"
        let outfit = fitting.model?.outfit ?? "outfit"
        let frontHair: String?
        let backHair: String?
        if let model = fitting.model {
            let style = model.styles[fitting.style]
            frontHair = trimmed ? style?.trimmedFront : style?.front
            backHair = trimmed ? style?.trimmedBack : style?.back
            if hairShown && (frontHair == nil || (trimmed && style?.back != nil && backHair == nil)) { return nil }
        } else {
            frontHair = hairPrefix + fitting.style + "_" + fitting.race
            backHair = fitting.style == "swept" ? hairPrefix + "swept_back_" + fitting.race : nil
        }
        let width = pose.columns * 64
        let height = 512
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        func canvas() -> CGContext? {
            let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                    space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.interpolationQuality = .none
            return context
        }
        guard let context = canvas() else { return nil }
        let rearCapeRows = [7, 6, 0].map { CGRect(x: 0, y: $0 * 64, width: width, height: 64) }
        var valid = true
        func layer(_ directory: String, _ stem: String) -> CGImage? {
            let file = "\(directory)/\(stem)_\(pose.rawValue).png"
            guard let image = png(file), image.width == width, image.height == height else {
                valid = false
                return nil
            }
            return image
        }

        let capeFront = items[.cape]?.sheets.last.flatMap { layer("wear", $0) }
        func paint(_ image: CGImage?, behindCape: Bool = false) {
            guard let image else { return }
            if behindCape, let capeFront, let top = canvas() {
                top.draw(image, in: bounds)
                top.clip(to: rearCapeRows)
                top.setBlendMode(.destinationOut)
                top.draw(capeFront, in: bounds)
                guard let masked = top.makeImage() else { valid = false; return }
                context.draw(masked, in: bounds)
            } else {
                context.draw(image, in: bounds)
            }
        }
        func wear(_ slot: ItemType, back: Bool = false, behindCape: Bool = false) {
            guard let piece = items[slot], let sheet = back ? piece.sheets.first : piece.sheets.last else { return }
            guard var image = layer("wear", sheet) else { return }
            if let colors = dyes[slot] {
                guard let mask = layer("masks", sheet), let dyed = Self.recoloredGear(image, mask: mask, colors: colors) else {
                    valid = false
                    return
                }
                image = dyed
            }
            let hairLayer = wardrobe.saveStyleToLayer?[fitting.style] ?? fitting.style
            if fitting.model != nil, piece.group == "crown",
               let lift = wardrobe.headwearHair?.paperCrownLiftPx?[hairLayer], lift > 0 {
                for row in 0..<8 {
                    let cellRow = CGRect(x: 0, y: row * 64, width: width, height: 64)
                    context.saveGState()
                    context.clip(to: cellRow)
                    let source = CGRect(x: 0, y: (7 - row) * 64, width: width, height: 64)
                    if let stripe = image.cropping(to: source) {
                        context.draw(stripe, in: cellRow.offsetBy(dx: 0, dy: CGFloat(lift)))
                    }
                    context.restoreGState()
                }
            } else {
                paint(image, behindCape: behindCape)
            }
        }
        func core(_ stem: String, skinSource: [String]) {
            guard let base = layer("core", stem),
                  let colored = recoloredSkin(base, source: skinSource, target: skin) else {
                valid = false
                return
            }
            paint(colored)
        }
        func tinted(_ stem: String, hair: Bool) {
            guard let base = layer("core", stem) else { return }
            if hair, fitting.model != nil {
                guard let dye = hairDyes?[fitting.look.hair],
                      let colored = recoloredSkin(base, source: Array(dye.keys), target: dye) else {
                    valid = false
                    return
                }
                paint(colored)
                return
            }
            let dye = hair ? wardrobe.hair[fitting.look.hair] : wardrobe.tunic[fitting.look.outfit]
            guard let dye, let hue = dye.hue else { paint(base); return }
            let rule = RecolorRule(hue: hair ? [340, 70] : (fitting.model == nil ? [95, 140] : [85, 170]),
                                  minSaturation: hair || fitting.model != nil ? 0.3 : 0.4,
                                  maxSaturation: nil, minValue: hair ? 0.12 : nil, maxValue: nil,
                                  to: hue, shift: nil, spread: nil, saturation: dye.saturation, value: dye.value)
            let painted = Recolor.apply([rule], to: base)
            if let painted, hair {
                let protected = Set(wardrobe.hairProtectedRGB.compactMap { UInt32($0, radix: 16) })
                if var recolored = PixelImage.pixels(of: painted, width: width, height: height),
                   let original = PixelImage.pixels(of: base, width: width, height: height) {
                    for i in stride(from: 0, to: original.count, by: 4) where original[i + 3] == 255 {
                        let rgb = UInt32(original[i]) << 16 | UInt32(original[i + 1]) << 8 | UInt32(original[i + 2])
                        if protected.contains(rgb) { recolored[i..<(i + 3)] = original[i..<(i + 3)] }
                    }
                    paint(PixelImage.make(recolored, width: width, height: height))
                } else { valid = false }
            } else if let painted {
                paint(painted)
            } else {
                valid = false
            }
        }

        let accessory = items[.accessory]
        let hand = accessory?.group == "ring" || accessory?.group == "band"
        wear(.weapon, back: true)
        wear(.cape, back: true)
        if hairShown, let backHair { tinted(backHair, hair: true) }
        let body = fitting.model?.body ?? (fitting.race == "elf" ? "elf" : "doll")
        core(body, skinSource: skins.bodySourceRGB)
        core(fitting.model?.face ?? "chibi_" + fitting.race, skinSource: skins.faceSourceRGB)
        if shut {
            core(blinkStem(fitting), skinSource: skins.blinkSourceRGB)
        }
        wear(.legs)
        if fitting.model != nil {
            if items[.armor] == nil, items[.legs] == nil, items[.boots] == nil {
                tinted(outfit, hair: false)
            } else {
                if items[.legs] == nil { tinted(outfit + "_pants", hair: false) }
                if items[.armor] == nil { tinted(outfit + "_upper", hair: false) }
                if items[.boots] == nil { tinted(outfit + "_shoes", hair: false) }
            }
        } else if items[.armor] == nil {
            if items[.legs] == nil, items[.boots] == nil {
                tinted(outfit, hair: false)
            } else {
                if items[.legs] == nil { tinted(outfit + "_pants", hair: false) }
                tinted(outfit + "_upper", hair: false)
                if items[.boots] == nil { tinted(outfit + "_shoes", hair: false) }
            }
        }
        wear(.armor)
        wear(.boots)
        if !hand { wear(.accessory) }
        paint(capeFront)
        wear(.necklace, behindCape: true)
        if hairShown, let frontHair { tinted(frontHair, hair: true) }
        wear(.head)
        wear(.weapon, behindCape: true)
        wear(.gloves, behindCape: true)
        if hand { wear(.accessory, behindCape: true) }
        return valid ? context.makeImage() : nil
    }

    private func recoloredSkin(_ image: CGImage, source: [String], target: [String: String]) -> CGImage? {
        let colors = source.reduce(into: [UInt32: UInt32]()) { map, key in
            if let start = UInt32(key, radix: 16), let end = target[key].flatMap({ UInt32($0, radix: 16) }),
               start != end { map[start] = end }
        }
        guard !colors.isEmpty else { return image }
        let width = image.width, height = image.height
        guard var pixels = PixelImage.pixels(of: image, width: width, height: height) else { return nil }
        for i in stride(from: 0, to: pixels.count, by: 4) where pixels[i + 3] == 255 {
            let old = UInt32(pixels[i]) << 16 | UInt32(pixels[i + 1]) << 8 | UInt32(pixels[i + 2])
            if let new = colors[old] {
                pixels[i] = UInt8(new >> 16)
                pixels[i + 1] = UInt8(truncatingIfNeeded: new >> 8)
                pixels[i + 2] = UInt8(truncatingIfNeeded: new)
            }
        }
        return PixelImage.make(pixels, width: width, height: height)
    }

    private func blinkStem(_ fitting: Fitting) -> String {
        fitting.model?.blink ?? "blink_" + fitting.race
    }

    /// Accept a painted blink only when its entire paired eyelid patch survives the final
    /// wardrobe stack. Any occluded patch restores every eye in that frame to the open pose.
    private func pairedBlink(open: CGImage, shut: CGImage, fitting: Fitting) -> CGImage? {
        let width = open.width, height = open.height
        guard let skins, let target = skins.sourceRGBToTargetBySaveID[fitting.look.skin],
              let layer = png("core/" + blinkStem(fitting) + "_idle.png"),
              let eyelids = recoloredSkin(layer, source: skins.blinkSourceRGB, target: target),
              let patch = PixelImage.pixels(of: eyelids, width: width, height: height),
              let normal = PixelImage.pixels(of: open, width: width, height: height),
              var candidate = PixelImage.pixels(of: shut, width: width, height: height) else { return nil }
        for row in 0..<8 {
            for column in 0..<4 {
                var painted: [Int] = []
                for y in (row * 64)..<((row + 1) * 64) {
                    for x in (column * 64)..<((column + 1) * 64) {
                        let index = (y * width + x) * 4
                        if patch[index + 3] == 255 { painted.append(index) }
                    }
                }
                if painted.contains(where: { candidate[$0..<($0 + 4)] != patch[$0..<($0 + 4)] }) {
                    for i in painted { candidate[i..<(i + 4)] = normal[i..<(i + 4)] }
                }
            }
        }
        return PixelImage.make(candidate, width: width, height: height)
    }
}
