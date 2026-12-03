import ImageIO
import SpriteKit

/// Curated hero outfits (items.json `outfit`, art/outfits/, tools/outfit_art.py): body wear in the armour
/// slot drawn as one whole hero sheet per outfit, race and hair length, at NPC size (36 pixels painted in
/// a 64-pixel cell, feet at (32, 61): `ChibiMotion.anchor`, never the old 35/51 reduction). Rows N, NE, E,
/// SE, S, SW, W, NW (no body is ever mirrored); idle 4 columns, walk 8, battle-ready 6, and `idle_shut`
/// for the blink.
///
/// The sheets are recoloured, never redrawn: skin and hair by exact source-colour lookups (skin.json,
/// hair-dyes.json: the saved look's ids) on their own masks only, an outfit's dyes on its dye mask's main
/// cloth (red) and trim (green) only. The weapon in hand is laid at each frame's hand
/// (weapon-anchors.json), in front of the body or behind it as that frame says. Nothing else worn is
/// drawn (the item's `hides`); its stats still count. Without an outfit nothing here runs and the hero is
/// drawn exactly as before.
final class OutfitArt {
    static let shared = OutfitArt()

    nonisolated struct Manifest: Decodable, Sendable {
        nonisolated struct Channel: Decodable, Sendable {
            let source: [String]
            let targets: [String: [String]]
        }
        nonisolated struct Outfit: Decodable, Sendable {
            let prefix: String
            /// Its hair colours' table (a file in art/outfits/, `hair-dyes` unless its sheets need their own).
            let hair: String
            /// Its exact dye lookups, `main` cloth and `trim`: four source shades and each dye's four.
            let dyes: [String: Channel]
        }
        let version: Int
        let outfits: [String: Outfit]
        let races: [String]
        let poses: [String: Int]
        let styleLength: [String: String]
        let defaultLength: String
        let portrait: [Int]
        /// Main and trim dye pairs the dye window offers first, colours that stand apart.
        let dyePairs: [[String]]
    }

    nonisolated struct Anchor: Decodable, Sendable {
        let hand: [Int]
        let front: Bool
    }

    /// Everything a hero's outfit is drawn from: equal fittings draw the same frames.
    struct Fitting: Equatable {
        let outfit: String
        let prefix: String
        let race: String
        let length: String
        let skin: String
        let hair: String
        let mainDye: String?
        let trimDye: String?
        /// The weapon in hand (an item id, dyed or not), or nil.
        let weapon: String?

        var stem: String { "\(prefix)_\(length)_\(race)" }
        var key: String { [stem, skin, hair, mainDye ?? "-", trimDye ?? "-", weapon ?? "-"].joined(separator: "/") }
    }

    private static let headings = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
    private static let cell = 64
    private static let rows = 8

    private let root: URL?
    private(set) lazy var manifest: Manifest? = read("outfits")
    private lazy var anchors: [String: Anchor]? = read("weapon-anchors")
    private lazy var eyes: [String: [[Int]]]? = read("eyes")
    private lazy var skins: [String: [String: String]]? = read("skin")
    private var hairTables: [String: [String: [String: String]]] = [:]
    private var motions: [String: ChibiMotion] = [:]
    private var motionOrder: [String] = []

    private init() {
        root = Bundle.main.resourceURL?.appendingPathComponent("art/outfits", isDirectory: true)
    }

    /// The HUD portrait's square in a 64-pixel cell.
    var portraitRect: CGRect {
        guard let square = manifest?.portrait, square.count == 3 else { return CGRect(x: 17, y: 19, width: 30, height: 30) }
        return CGRect(x: square[0], y: square[1], width: square[2], height: square[2])
    }

    /// The hair length the outfit sheets draw for a saved hairstyle.
    func length(for style: String) -> String {
        guard let manifest else { return "short" }
        return manifest.styleLength[style] ?? manifest.defaultLength
    }

    /// The fitting for someone of `race` with hairstyle `style` in `look`, wearing `outfit` and holding
    /// `weapon`; nil when it isn't an outfit, or the race, skin, hair or a dye has no sheets or colours
    /// (they're then drawn as before).
    func fitting(race: String, style: String, look: Look, outfit item: ItemDef?, weapon: ItemDef?) -> Fitting? {
        guard let item, let name = item.outfit, let manifest, manifest.version == 2,
              let entry = manifest.outfits[name], manifest.races.contains(race),
              skins?[look.skin] != nil, hair(entry)?[look.hair] != nil else { return nil }
        if let dye = item.dyeID, entry.dyes["main"]?.targets[dye] == nil { return nil }
        if let dye = item.trimDyeID, entry.dyes["trim"]?.targets[dye] == nil { return nil }
        return Fitting(outfit: name, prefix: entry.prefix, race: race, length: length(for: style), skin: look.skin,
                       hair: look.hair, mainDye: item.dyeID, trimDye: item.trimDyeID, weapon: weapon?.type == .weapon ? weapon?.id : nil)
    }

    /// Whether every sheet and mask of an outfit is there for this race and hair length.
    func hasSheets(outfit: String, race: String, length: String) -> Bool {
        guard let manifest, let prefix = manifest.outfits[outfit]?.prefix else { return false }
        let stem = "\(prefix)_\(length)_\(race)"
        return manifest.poses.allSatisfy { pose, columns in
            let names = ["native/\(stem)_\(pose).png"] + ["skin", "hair", "dye"].map { "masks/\(stem)_\(pose)_\($0).png" }
                + (pose == "idle" ? ["native/\(stem)_idle_shut.png"] + ["skin", "hair", "dye"].map { "masks/\(stem)_idle_shut_\($0).png" } : [])
            return names.allSatisfy { name in png(name).map { $0.width == columns * Self.cell && $0.height == Self.rows * Self.cell } ?? false }
        }
    }

    /// The hero in the outfit: walk, idle, blink and the battle-ready pose (played as the attack).
    func motion(_ fitting: Fitting) -> ChibiMotion? {
        if let made = motions[fitting.key] { return made }
        guard let idle = sheet(fitting, pose: "idle"),
              let shut = sheet(fitting, pose: "idle", shut: true),
              let walk = sheet(fitting, pose: "walk"),
              let battle = sheet(fitting, pose: "battle"),
              let idleFrames = textures(idle, columns: 4),
              let blinkFrames = textures(blink(open: idle, shut: shut, fitting: fitting), columns: 4),
              let walkFrames = textures(walk, columns: 8),
              let battleFrames = textures(battle, columns: 6) else { return nil }
        let made = ChibiMotion(walk: walkFrames, idle: idleFrames, blink: blinkFrames, attack: battleFrames)
        motions[fitting.key] = made
        motionOrder.append(fitting.key)
        // A few at most: the hero, a saved hero on the title screen, the barber's previews.
        while motionOrder.count > 12 { motions[motionOrder.removeFirst()] = nil }
        return made
    }

    // MARK: Drawing

    /// A recoloured, armed sheet's pixels (RGBA, rows top down), its width in cells times 64.
    private struct Sheet {
        var pixels: [UInt8]
        let width: Int
    }

    private func sheet(_ fitting: Fitting, pose: String, shut: Bool = false) -> Sheet? {
        let name = "\(fitting.stem)_\(pose)\(shut ? "_shut" : "")"
        guard let columns = manifest?.poses[pose], let entry = manifest?.outfits[fitting.outfit],
              let base = png("native/\(name).png"),
              let skinMask = png("masks/\(name)_skin.png"),
              let hairMask = png("masks/\(name)_hair.png"),
              let dyeMask = png("masks/\(name)_dye.png") else { return nil }
        let width = columns * Self.cell, height = Self.rows * Self.cell
        guard [base, skinMask, hairMask, dyeMask].allSatisfy({ $0.width == width && $0.height == height }),
              var pixels = PixelImage.pixels(of: base, width: width, height: height),
              let skin = PixelImage.pixels(of: skinMask, width: width, height: height),
              let hair = PixelImage.pixels(of: hairMask, width: width, height: height),
              let dye = PixelImage.pixels(of: dyeMask, width: width, height: height) else { return nil }
        let skinMap = Self.lookup(skins?[fitting.skin])
        let hairMap = Self.lookup(self.hair(entry)?[fitting.hair])
        let mainMap = Self.channel(entry.dyes["main"], fitting.mainDye)
        let trimMap = Self.channel(entry.dyes["trim"], fitting.trimDye)
        for i in stride(from: 0, to: pixels.count, by: 4) where pixels[i + 3] != 0 {
            let map: [UInt32: UInt32]
            if skin[i + 3] != 0 {
                map = skinMap
            } else if hair[i + 3] != 0 {
                map = hairMap
            } else if dye[i + 3] != 0, dye[i] == 255, dye[i + 1] == 0 {
                map = mainMap
            } else if dye[i + 3] != 0, dye[i] == 0, dye[i + 1] == 255 {
                map = trimMap
            } else {
                continue
            }
            let old = UInt32(pixels[i]) << 16 | UInt32(pixels[i + 1]) << 8 | UInt32(pixels[i + 2])
            guard let new = map[old] else { continue }
            pixels[i] = UInt8(new >> 16)
            pixels[i + 1] = UInt8(truncatingIfNeeded: new >> 8)
            pixels[i + 2] = UInt8(truncatingIfNeeded: new)
        }
        var result = Sheet(pixels: pixels, width: width)
        if let id = fitting.weapon, let weapon = Content.shared.item(id) {
            arm(&result, columns: columns, pose: pose, fitting: fitting, weapon: weapon)
        }
        return result
    }

    /// A dye's colours for an outfit's main cloth or trim (its outfits.json `dyes`): none undyed.
    private static func channel(_ entry: Manifest.Channel?, _ dye: String?) -> [UInt32: UInt32] {
        guard let dye, let entry, let target = entry.targets[dye], target.count == entry.source.count else { return [:] }
        return lookup(Dictionary(zip(entry.source, target), uniquingKeysWith: { first, _ in first }))
    }

    /// An outfit's hair colours by saved id (its `hair` table), read once.
    private func hair(_ entry: Manifest.Outfit) -> [String: [String: String]]? {
        if let table = hairTables[entry.hair] { return table }
        let table: [String: [String: String]]? = read(entry.hair)
        hairTables[entry.hair] = table
        return table
    }

    /// Whether a main and a trim dye merge on an outfit (the 2026-12-03 review: two of one dye, or amber
    /// with golden), so the dye window steers away from it.
    static func merges(main: String?, trim: String?) -> Bool {
        guard let main, let trim else { return false }
        return main == trim || Set([main, trim]) == ["amber_dye", "golden_dye"]
    }

    /// The main and trim dye pairs that stand apart on an outfit, for the dye window to offer first.
    var dyePairs: [(main: String, trim: String)] {
        (manifest?.dyePairs ?? []).compactMap { $0.count == 2 ? ($0[0], $0[1]) : nil }
    }

    private static func lookup(_ table: [String: String]?) -> [UInt32: UInt32] {
        var result: [UInt32: UInt32] = [:]
        for (old, new) in table ?? [:] {
            if let from = UInt32(old, radix: 16), let to = UInt32(new, radix: 16), from != to { result[from] = to }
        }
        return result
    }

    /// A held weapon at its drawn size: pixels, size and grip (pixels from the top left).
    private struct Held {
        let pixels: [UInt8]
        let width: Int
        let height: Int
        let grip: (x: Int, y: Int)
    }

    /// The weapon as GearArt holds it facing `direction` (its held sprite, `_side` walking sideways),
    /// mirrored or not; one held pixel to one of the sheet's.
    private func held(_ weapon: ItemDef, facing direction: Direction, mirrored: Bool) -> Held? {
        guard let art = GearArt.heldImage(weapon, facing: direction), let image = art.image.cgImage else { return nil }
        let width = max(1, Int((art.scale * 48).rounded()))
        let height = max(1, Int((CGFloat(image.height) * CGFloat(width) / CGFloat(image.width)).rounded()))
        guard var pixels = PixelImage.pixels(of: image, width: width, height: height) else { return nil }
        var grip = (x: Int((art.grip.x * CGFloat(width)).rounded()), y: Int(((1 - art.grip.y) * CGFloat(height)).rounded()))
        if mirrored {
            var flipped = pixels
            for y in 0..<height {
                for x in 0..<width {
                    let from = (y * width + x) * 4, to = (y * width + (width - 1 - x)) * 4
                    flipped[to..<(to + 4)] = pixels[from..<(from + 4)]
                }
            }
            pixels = flipped
            grip.x = width - grip.x
        }
        return Held(pixels: pixels, width: width, height: height, grip: grip)
    }

    /// Lays the weapon at each frame's hand, in front of the body or behind it (only where the body
    /// isn't), kept inside its own cell.
    private func arm(_ sheet: inout Sheet, columns: Int, pose: String, fitting: Fitting, weapon: ItemDef) {
        guard let anchors else { return }
        var views: [Int: Held] = [:]
        for (row, heading) in Self.headings.enumerated() {
            // Always the side view, pointing up and away from the body on the hand's side (the hand
            // lies left of the middle facing you and to the left): the upright front view, drawn for the
            // taller 48-pixel bodies, stood over the face of these 36-pixel ones.
            let mirrored = ["S", "SW", "W", "NW"].contains(heading)
            let view = views[row] ?? held(weapon, facing: .right, mirrored: mirrored)
            views[row] = view
            guard let view else { continue }
            for column in 0..<columns {
                guard let anchor = anchors["\(fitting.stem)_\(pose)_\(heading)_\(column)"], anchor.hand.count == 2 else { continue }
                let left = column * Self.cell + anchor.hand[0] - view.grip.x
                let top = row * Self.cell + anchor.hand[1] - view.grip.y
                let cellX = column * Self.cell, cellY = row * Self.cell
                for y in 0..<view.height {
                    let sy = top + y
                    guard sy >= cellY, sy < cellY + Self.cell else { continue }
                    for x in 0..<view.width {
                        let sx = left + x
                        guard sx >= cellX, sx < cellX + Self.cell else { continue }
                        let from = (y * view.width + x) * 4
                        guard view.pixels[from + 3] >= 128 else { continue }
                        let to = (sy * sheet.width + sx) * 4
                        if !anchor.front && sheet.pixels[to + 3] != 0 { continue }
                        sheet.pixels[to..<(to + 3)] = view.pixels[from..<(from + 3)]
                        sheet.pixels[to + 3] = 255
                    }
                }
            }
        }
    }

    /// The idle frames with their eyes shut, each only where every eye boxed in it (eyes.json) shut in the
    /// finished frame: a weapon held up in front of an eye leaves that frame open, never a wink.
    private func blink(open: Sheet, shut: Sheet, fitting: Fitting) -> Sheet {
        var result = shut
        for (row, heading) in Self.headings.enumerated() {
            for column in 0..<4 {
                let boxes = eyes?["\(fitting.stem)_idle_\(heading)_\(column)"] ?? []
                let x0 = column * Self.cell, y0 = row * Self.cell
                let shuts = !boxes.isEmpty && boxes.allSatisfy { box in
                    guard box.count >= 4 else { return false }
                    return (box[1]..<(box[1] + box[3])).contains { y in
                        (box[0]..<(box[0] + box[2])).contains { x in
                            let i = ((y0 + y) * open.width + x0 + x) * 4
                            return open.pixels[i..<(i + 4)] != shut.pixels[i..<(i + 4)]
                        }
                    }
                }
                guard !shuts else { continue }
                for y in y0..<(y0 + Self.cell) {
                    let start = (y * open.width + x0) * 4
                    result.pixels[start..<(start + Self.cell * 4)] = open.pixels[start..<(start + Self.cell * 4)]
                }
            }
        }
        return result
    }

    private func textures(_ sheet: Sheet, columns: Int) -> [[SKTexture]]? {
        guard sheet.width == columns * Self.cell,
              let image = PixelImage.make(sheet.pixels, width: sheet.width, height: Self.rows * Self.cell) else { return nil }
        let atlas = SKTexture(cgImage: image)
        atlas.filteringMode = .nearest
        return (0..<Self.rows).map { row in
            (0..<columns).map { column in
                let tile = SKTexture(rect: CGRect(x: CGFloat(column) / CGFloat(columns), y: CGFloat(Self.rows - 1 - row) / CGFloat(Self.rows),
                                                 width: 1 / CGFloat(columns), height: 1 / CGFloat(Self.rows)), in: atlas)
                tile.filteringMode = .nearest
                return tile
            }
        }
    }

    private func read<T: Decodable>(_ file: String) -> T? {
        guard let path = root?.appendingPathComponent(file + ".json"), let data = try? Data(contentsOf: path) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    /// Not kept: each outfit's frames are (`motions`), and a hero rarely changes.
    private func png(_ file: String) -> CGImage? {
        guard let url = root?.appendingPathComponent(file),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return image
    }
}
