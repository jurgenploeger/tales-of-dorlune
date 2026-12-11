import ImageIO
import SpriteKit

/// Curated hero outfits (items.json `outfit`, art/outfits/, tools/outfit_art.py): body wear in the armour
/// slot drawn as one whole hero sheet per outfit, race and hair length, 48 pixels painted standing in a
/// 64-pixel cell (feet at (32, 61): `ChibiMotion.anchor`, never the old 35/51 reduction); the starter
/// outfit (`starter`) with nothing worn. Rows N, NE, E,
/// SE, S, SW, W, NW (no body is ever mirrored); idle 4 columns, walk 8, battle-ready 6, and `idle_shut`
/// for the blink.
///
/// The sheets are recoloured, never redrawn: skin and hair by exact source-colour lookups (skin.json,
/// hair-dyes.json: the saved look's ids) on their own masks only, an outfit's dyes on its dye mask's main
/// cloth (red) and trim (green) only. The weapon in hand is laid at each frame's hand
/// (weapon-anchors.json), in front of the body or behind it as that frame says, once a fitting has one (none
/// yet on the 48-pixel sheets: `GameSession.outfitFitting`). Nothing else worn is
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
            /// Its sheets' own layout and beat, where they aren't the manifest's `poses` (the 48-pixel
            /// sheets: walk columns in the order [2, 7, 3, 8, 4, 9, 5, 10] at 83 ms, idle at 900 ms). Same
            /// 64-pixel cell and feet at (32, 61). None: as the pilot's.
            var cadence: Cadence?
            /// Its cell in pixels, shown as 64 points: 64 (one pixel a point), or the cartoon hero's 192 (3
            /// pixels a point, the hero 144 pixels, feet at (96, 183): the same anchor). None: 64.
            var cell: Int?
            /// Smooth art (the cartoon hero's anti-aliased lines), sampled linearly, not as hard pixels.
            var smooth: Bool?
            /// Every pose drawn from one standing frame, `<stem>_stand.png` (until its frames are drawn).
            var stand: Bool?
            /// Recoloured by tone (tools/cartoon_art.py, smooth art): each masked pixel's luminance placed
            /// among the colour tables' own source shades and coloured between their targets. None: by
            /// exact colour lookups.
            var tone: Bool?
            /// Tunics of its own (items.json `cartoonDye`, the Ocean Blue Tunic): the main cloth's four
            /// shades in place of a dye's, and a woven stripe above the hem, drawn on the recoloured cloth in
            /// every heading and pose, as no sheet has a hem mask of its own.
            var tunics: [String: Tunic]?
        }
        /// A cartoon tunic: its `main` shades (for the `dyes.main` source shades), its `hem` stripe's colour
        /// (hex) and the `rows` the stripe runs over, counted up from each column's lowest main-cloth pixel
        /// ([6, 6]: six above, half on five and seven, in a 192-pixel cell).
        nonisolated struct Tunic: Decodable, Sendable {
            let main: [String]
            let hem: String
            let rows: [Int]
        }
        nonisolated struct Cadence: Decodable, Sendable {
            /// Each pose's sheet width in cells (`idle`, `walk`, `battle`), where it isn't `poses`'.
            var columns: [String: Int]?
            /// The walk's frames, columns of its sheet in the order played; all of them, left to right, else.
            var walk: [Int]?
            /// The idle's frames (and the blink's, from `idle_shut`), likewise.
            var idle: [Int]?
            var walkMs: Int?
            var idleMs: Int?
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

    /// The HUD portrait's square in a fitting's own cell (the 64-pixel square scaled to it).
    func portraitRect(for fitting: Fitting?) -> CGRect {
        let k = CGFloat(fitting.map(cell) ?? Self.cell) / CGFloat(Self.cell)
        // The cartoon hero's head and shoulders with a little headroom, so a round frame cuts neither
        // (Jurgen, 2026-12-08: the pixel square cut him off at the chest, his hair at the ring).
        let r = fitting.map { manifest?.outfits[$0.outfit]?.smooth == true } == true
            ? CGRect(x: 44.0 / 3, y: 26.0 / 3, width: 104.0 / 3, height: 104.0 / 3) : portraitRect
        return CGRect(x: r.minX * k, y: r.minY * k, width: r.width * k, height: r.height * k)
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

    /// The outfit worn with nothing on (art/outfits/outfits.json `starter`): no item, no dyes.
    static let starter = "starter"

    /// The starter outfit's fitting (`GameSession.outfitFitting`), nil where its sheets or the look's
    /// colours aren't there (then drawn as before).
    func starterFitting(race: String, style: String, look: Look) -> Fitting? {
        guard let manifest, manifest.version == 2, let entry = manifest.outfits[Self.starter], manifest.races.contains(race),
              skins?[look.skin] != nil, hair(entry)?[look.hair] != nil,
              hasSheets(outfit: Self.starter, race: race, length: length(for: style)) else { return nil }
        return Fitting(outfit: Self.starter, prefix: entry.prefix, race: race, length: length(for: style), skin: look.skin,
                       hair: look.hair, mainDye: nil, trimDye: nil, weapon: nil)
    }

    /// The cartoon hero's starter (art/outfits/outfits.json `cartoon_starter`, tools/cartoon_art.py).
    static let cartoonStarter = "cartoon_starter"

    /// The cartoon starter's fitting, with a main dye on its tunic or none; nil where its sheets or the
    /// look's colours aren't there. Shown only with the debug flag `cartoon` for now.
    func cartoonFitting(race: String, style: String, look: Look, mainDye: String? = nil, outfit: String = OutfitArt.cartoonStarter) -> Fitting? {
        guard let manifest, manifest.version == 2, let entry = manifest.outfits[outfit], manifest.races.contains(race),
              skins?[look.skin] != nil, hair(entry)?[look.hair] != nil,
              mainDye.map({ Self.mainChannel(entry, $0)?.targets[$0] != nil }) ?? true,
              hasSheets(outfit: outfit, race: race, length: length(for: style)) else { return nil }
        return Fitting(outfit: outfit, prefix: entry.prefix, race: race, length: length(for: style), skin: look.skin,
                       hair: look.hair, mainDye: mainDye, trimDye: nil, weapon: nil)
    }

    /// How bots are drawn in the cartoon style (art/outfits/cartoon-bots.json): the outfits they wear and
    /// the hair colours handed out in turn, so bots seen together differ. Hair and outfit are separate
    /// lists, so more of either is a data change.
    nonisolated struct BotLooks: Decodable, Sendable {
        let outfits: [String]
        let hair: [String]
    }

    private(set) lazy var botLooks: BotLooks? = read("cartoon-bots")

    /// Whether `race` has cartoon sheets (dwarves and other races without them are drawn as humans).
    func hasCartoonRace(_ race: String) -> Bool { manifest?.races.contains(race) == true }

    /// Whether every sheet and mask of an outfit is there for this race and hair length.
    func hasSheets(outfit: String, race: String, length: String) -> Bool {
        guard let manifest, let entry = manifest.outfits[outfit] else { return false }
        let stem = "\(entry.prefix)_\(length)_\(race)"
        let cell = entry.cell ?? Self.cell
        if entry.stand == true {
            let names = ["native/\(stem)_stand.png"] + ["skin", "hair", "dye"].map { "masks/\(stem)_stand_\($0).png" }
            return names.allSatisfy { name in png(name).map { $0.width == cell && $0.height == Self.rows * cell } ?? false }
        }
        let cadence = entry.cadence
        return manifest.poses.allSatisfy { pose, standard in
            let columns = cadence?.columns?[pose] ?? standard
            let names = ["native/\(stem)_\(pose).png"] + ["skin", "hair", "dye"].map { "masks/\(stem)_\(pose)_\($0).png" }
                + (pose == "idle" ? ["native/\(stem)_idle_shut.png"] + ["skin", "hair", "dye"].map { "masks/\(stem)_idle_shut_\($0).png" } : [])
            return names.allSatisfy { name in png(name).map { $0.width == columns * cell && $0.height == Self.rows * cell } ?? false }
        }
    }

    /// The hero in the outfit: walk, idle, blink and the battle-ready pose (played as the attack).
    func motion(_ fitting: Fitting) -> ChibiMotion? {
        if let made = motions[fitting.key] { return made }
        // A standing-only outfit draws every pose from its one recoloured frame (worked out once).
        let standing = manifest?.outfits[fitting.outfit]?.stand == true ? sheet(fitting, pose: "idle") : nil
        guard let idle = standing ?? sheet(fitting, pose: "idle"),
              let shut = standing ?? sheet(fitting, pose: "idle", shut: true),
              let walk = standing ?? sheet(fitting, pose: "walk"),
              let battle = standing ?? sheet(fitting, pose: "battle"),
              let idleFrames = textures(idle, columns: columns("idle", fitting), order: cadence(fitting)?.idle),
              let blinkFrames = textures(blink(open: idle, shut: shut, fitting: fitting), columns: columns("idle", fitting), order: cadence(fitting)?.idle),
              let walkFrames = textures(walk, columns: columns("walk", fitting), order: cadence(fitting)?.walk),
              let battleFrames = textures(battle, columns: columns("battle", fitting)) else { return nil }
        var made = ChibiMotion(walk: walkFrames, idle: idleFrames, blink: blinkFrames, attack: battleFrames)
        if let ms = cadence(fitting)?.walkMs, ms > 0 { made.walkStep = TimeInterval(ms) / 1000 }
        if let ms = cadence(fitting)?.idleMs, ms > 0 { made.idleStep = TimeInterval(ms) / 1000 }
        if DebugLaunch.cartoonWorld, let walking = cartoonWalk(fitting) {
            made.walk = walking.frames
            made.walkTimes = walking.times
            made.walkSpeed = walking.speed
        }
        motions[fitting.key] = made
        motionOrder.append(fitting.key)
        // A few at most: the hero, a saved hero on the title screen, the barber's previews.
        while motionOrder.count > 12 { motions[motionOrder.removeFirst()] = nil }
        return made
    }

    /// The cartoon starter's walk (walk trial A, the designer's, 2026-12-07; art/outfits/cartoon-walk.json):
    /// eight frames a heading from `native/<stem>_walk.png` (192-pixel cells, headings N to NW down),
    /// recoloured by tone on its masks (tools/cartoon_walk_masks.py) as the standing frame is, each frame
    /// its own time, at its own speed. In the cartoon world only; elsewhere, or for a fitting it isn't
    /// drawn for (long hair, an elf), the hero walks on the standing frame as before.
    private func cartoonWalk(_ fitting: Fitting) -> (frames: [[SKTexture]], times: [[TimeInterval]], speed: CGFloat)? {
        struct Book: Decodable {
            let stems: [String]
            let speed: Double
            /// The speed the frames' times are drawn for; walked faster, each frame is shorter in step.
            let drawnFor: Double?
            let times: [[Double]]
        }
        guard fitting.outfit == Self.cartoonStarter, let entry = manifest?.outfits[fitting.outfit],
              let book: Book = read("cartoon-walk"), book.stems.contains(fitting.stem),
              book.times.count == Self.rows, book.times.allSatisfy({ $0.count == 8 && $0.allSatisfy { $0 > 0 } }) else { return nil }
        let name = "\(fitting.stem)_walk", cell = self.cell(fitting), columns = 8
        let width = columns * cell, height = Self.rows * cell
        guard let base = png("native/\(name).png"), let skinMask = png("masks/\(name)_skin.png"),
              let hairMask = png("masks/\(name)_hair.png"), let dyeMask = png("masks/\(name)_dye.png"),
              [base, skinMask, hairMask, dyeMask].allSatisfy({ $0.width == width && $0.height == height }),
              var pixels = PixelImage.pixels(of: base, width: width, height: height),
              let skin = PixelImage.pixels(of: skinMask, width: width, height: height),
              let hair = PixelImage.pixels(of: hairMask, width: width, height: height),
              let dye = PixelImage.pixels(of: dyeMask, width: width, height: height) else { return nil }
        toneRecolour(&pixels, skin: skin, hair: hair, dye: dye, entry: entry, fitting: fitting, width: width)
        guard let frames = textures(Sheet(pixels: pixels, width: width, cell: cell), columns: columns) else { return nil }
        let quicker = book.speed > 0 ? (book.drawnFor ?? book.speed) / book.speed : 1
        return (frames, book.times.map { $0.map { $0 / 1000 * quicker } }, CGFloat(book.speed))
    }

    // MARK: Drawing

    /// A recoloured, armed sheet's pixels (RGBA, rows top down), its width in cells times its cell.
    private struct Sheet {
        var pixels: [UInt8]
        let width: Int
        var cell: Int = OutfitArt.cell
    }

    private func cadence(_ fitting: Fitting) -> Manifest.Cadence? { manifest?.outfits[fitting.outfit]?.cadence }

    /// A fitting's cell in pixels (shown as 64 points either way).
    private func cell(_ fitting: Fitting) -> Int { manifest?.outfits[fitting.outfit]?.cell ?? Self.cell }

    /// A pose's sheet width in cells: the outfit's own (`cadence`), else the manifest's.
    private func columns(_ pose: String, _ fitting: Fitting) -> Int {
        cadence(fitting)?.columns?[pose] ?? manifest?.poses[pose] ?? 1
    }

    private func sheet(_ fitting: Fitting, pose: String, shut: Bool = false) -> Sheet? {
        let stands = manifest?.outfits[fitting.outfit]?.stand == true
        let name = stands ? "\(fitting.stem)_stand" : "\(fitting.stem)_\(pose)\(shut ? "_shut" : "")"
        let columns = stands ? 1 : self.columns(pose, fitting)
        let cell = self.cell(fitting)
        guard manifest?.poses[pose] != nil, let entry = manifest?.outfits[fitting.outfit],
              let base = png("native/\(name).png"),
              let skinMask = png("masks/\(name)_skin.png"),
              let hairMask = png("masks/\(name)_hair.png"),
              let dyeMask = png("masks/\(name)_dye.png") else { return nil }
        let width = columns * cell, height = Self.rows * cell
        guard [base, skinMask, hairMask, dyeMask].allSatisfy({ $0.width == width && $0.height == height }),
              var pixels = PixelImage.pixels(of: base, width: width, height: height),
              let skin = PixelImage.pixels(of: skinMask, width: width, height: height),
              let hair = PixelImage.pixels(of: hairMask, width: width, height: height),
              let dye = PixelImage.pixels(of: dyeMask, width: width, height: height) else { return nil }
        if entry.tone == true {
            toneRecolour(&pixels, skin: skin, hair: hair, dye: dye, entry: entry, fitting: fitting, width: width)
            return Sheet(pixels: pixels, width: width, cell: cell)
        }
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
        var result = Sheet(pixels: pixels, width: width, cell: cell)
        if let id = fitting.weapon, let weapon = Content.shared.item(id) {
            arm(&result, columns: columns, pose: pose, fitting: fitting, weapon: weapon)
        }
        return result
    }

    /// Recolours smooth, cel-shaded art by tone (`Manifest.Outfit.tone`): each masked pixel's luminance is
    /// placed among the luminances of its colour table's source shades (the base colour the tables
    /// recolour from: ginger hair, fair skin, the starter's green tunic and gold clasps, the families the
    /// cartoon art is drawn in) and coloured between those shades' targets, so the tone steps stay, a dark
    /// cloth stays dark in any dye, and nothing of the drawn colour is left at an anti-aliased edge (every
    /// pixel any mask touches is recoloured whole). The dark outline lies outside the masks and stays. A
    /// colour as drawn (an identity table, no dye) is left alone.
    private func toneRecolour(_ pixels: inout [UInt8], skin: [UInt8], hair: [UInt8], dye: [UInt8],
                              entry: Manifest.Outfit, fitting: Fitting, width: Int) {
        let maps = [ToneMap(table: skins?[fitting.skin]), ToneMap(table: self.hair(entry)?[fitting.hair]),
                    ToneMap(channel: Self.mainChannel(entry, fitting.mainDye), dye: fitting.mainDye),
                    ToneMap(channel: entry.dyes["trim"], dye: fitting.trimDye)]
        var cache: [[UInt32: UInt32]] = Array(repeating: [:], count: maps.count)
        for i in stride(from: 0, to: pixels.count, by: 4) where pixels[i + 3] != 0 {
            let channel: Int
            if skin[i + 3] != 0 {
                channel = 0
            } else if hair[i + 3] != 0 {
                channel = 1
            } else if dye[i + 3] != 0 {
                channel = dye[i] >= dye[i + 1] ? 2 : 3
            } else {
                continue
            }
            guard let map = maps[channel] else { continue }
            let old = UInt32(pixels[i]) << 16 | UInt32(pixels[i + 1]) << 8 | UInt32(pixels[i + 2])
            let new: UInt32
            if let known = cache[channel][old] {
                new = known
            } else {
                new = map.apply(old)
                cache[channel][old] = new
            }
            pixels[i] = UInt8(new >> 16)
            pixels[i + 1] = UInt8(truncatingIfNeeded: new >> 8)
            pixels[i + 2] = UInt8(truncatingIfNeeded: new)
        }
        if let dyeID = fitting.mainDye, let tunic = entry.tunics?[dyeID] {
            paintHem(&pixels, dye: dye, width: width, cell: cell(fitting), hem: tunic)
        }
    }

    /// The main cloth's colour table: the outfit's dyes, a tunic of its own (`tunics`) among them.
    static func mainChannel(_ entry: Manifest.Outfit, _ dye: String?) -> Manifest.Channel? {
        guard let main = entry.dyes["main"] else { return nil }
        guard let dye, let tunic = entry.tunics?[dye], tunic.main.count == main.source.count else { return main }
        return Manifest.Channel(source: main.source, targets: [dye: tunic.main])
    }

    /// Weaves a hem stripe (`Manifest.Hem`) into the main cloth of every cell: the skirt's foot is the
    /// lowest row with a broad run of cloth (stray cloth pixels lower down, a hand or a fold, don't count);
    /// each column reaching within a few pixels of it takes the stripe `rows` above its own lowest cloth
    /// pixel, full in the middle row and half on the rows either side, lit as the cloth under it is.
    private func paintHem(_ pixels: inout [UInt8], dye: [UInt8], width: Int, cell: Int, hem: Manifest.Tunic) {
        guard hem.rows.count == 2, let colour = UInt32(hem.hem, radix: 16), cell > 0 else { return }
        let low = min(hem.rows[0], hem.rows[1]), high = max(hem.rows[0], hem.rows[1])
        let height = pixels.count / 4 / max(1, width)
        let hr = Double(colour >> 16 & 255), hg = Double(colour >> 8 & 255), hb = Double(colour & 255)
        let hemLight = 0.299 * hr + 0.587 * hg + 0.114 * hb
        let broad = max(4, cell / 24), reach = max(2, cell / 48)
        func isCloth(_ i: Int) -> Bool { dye[i + 3] != 0 && dye[i] >= dye[i + 1] && pixels[i + 3] != 0 }
        for top in stride(from: 0, to: height - cell + 1, by: cell) {
            for left in stride(from: 0, to: width - cell + 1, by: cell) {
                var foot = -1
                for y in stride(from: top + cell - 1, through: top, by: -1) {
                    var run = 0
                    for x in left..<(left + cell) where isCloth((y * width + x) * 4) { run += 1 }
                    if run >= broad { foot = y; break }
                }
                guard foot >= 0 else { continue }
                for x in left..<(left + cell) {
                    var bottom = -1
                    for y in stride(from: min(foot + reach, top + cell - 1), through: top, by: -1)
                    where isCloth((y * width + x) * 4) { bottom = y; break }
                    guard bottom >= foot - reach else { continue }
                    for step in (low - 1)...(high + 1) {
                        let y = bottom - step
                        guard y >= top else { continue }
                        let i = (y * width + x) * 4
                        guard isCloth(i) else { continue }
                        let weight = step < low || step > high ? 0.45 : 1.0
                        let r = Double(pixels[i]), g = Double(pixels[i + 1]), b = Double(pixels[i + 2])
                        let shade = min(1.12, max(0.55, (0.299 * r + 0.587 * g + 0.114 * b) / max(1, hemLight * 0.5)))
                        pixels[i] = UInt8(min(255, (r + (hr * shade - r) * weight).rounded()))
                        pixels[i + 1] = UInt8(min(255, (g + (hg * shade - g) * weight).rounded()))
                        pixels[i + 2] = UInt8(min(255, (b + (hb * shade - b) * weight).rounded()))
                    }
                }
            }
        }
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
        let cell = open.cell
        for (row, heading) in Self.headings.enumerated() {
            for column in 0..<(open.width / cell) {
                let boxes = eyes?["\(fitting.stem)_idle_\(heading)_\(column)"] ?? []
                let x0 = column * cell, y0 = row * cell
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
                for y in y0..<(y0 + cell) {
                    let start = (y * open.width + x0) * 4
                    result.pixels[start..<(start + cell * 4)] = open.pixels[start..<(start + cell * 4)]
                }
            }
        }
        return result
    }

    /// Each heading's frames, `order` (columns, as played) or all of them left to right.
    private func textures(_ sheet: Sheet, columns: Int, order: [Int]? = nil) -> [[SKTexture]]? {
        // A standing-only sheet is one column whatever the pose asks.
        let columns = sheet.width / sheet.cell == 1 ? 1 : columns
        let picked = (order ?? Array(0..<columns)).filter { columns > 1 || $0 == 0 }
        let picks = picked.isEmpty ? [0] : picked
        guard sheet.width == columns * sheet.cell, picks.allSatisfy({ (0..<columns).contains($0) }),
              let image = PixelImage.make(sheet.pixels, width: sheet.width, height: Self.rows * sheet.cell) else { return nil }
        let atlas = SKTexture(cgImage: image)
        // Pixel art keeps hard pixels; smooth art (3 pixels a point, drawn 1:1 on a 3x screen) is sampled
        // linearly so its anti-aliased lines stay clean wherever it lands between pixels or is zoomed.
        let filtering: SKTextureFilteringMode = sheet.cell == Self.cell ? .nearest : .linear
        atlas.filteringMode = filtering
        return (0..<Self.rows).map { row in
            picks.map { column in
                let tile = SKTexture(rect: CGRect(x: CGFloat(column) / CGFloat(columns), y: CGFloat(Self.rows - 1 - row) / CGFloat(Self.rows),
                                                 width: 1 / CGFloat(columns), height: 1 / CGFloat(Self.rows)), in: atlas)
                tile.filteringMode = filtering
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

/// A tone map for smooth art (`OutfitArt.toneRecolour`): a colour table's source shades by luminance
/// (`anchors`, dark to light), each with its target (`shades`); a pixel between two takes the colour
/// between their targets, below the first its target darkened in step, above the last its target toward
/// white. Nil where the table changes nothing (the art's own colour) or there's none.
struct ToneMap {
    let anchors: [Double]
    let shades: [SIMD3<Double>]

    /// A hair or skin table (source shade → target, hex).
    init?(table: [String: String]?) {
        guard let table, table.contains(where: { $0.key.lowercased() != $0.value.lowercased() }) else { return nil }
        self.init(pairs: table.compactMap { key, value in UInt32(key, radix: 16).flatMap { k in UInt32(value, radix: 16).map { (k, $0) } } })
    }

    /// An outfit's dye channel, its source shades to a dye's, shade for shade; nil undyed.
    init?(channel: OutfitArt.Manifest.Channel?, dye: String?) {
        guard let dye, let channel, let target = channel.targets[dye], target.count == channel.source.count else { return nil }
        self.init(pairs: zip(channel.source, target).compactMap { key, value in
            UInt32(key, radix: 16).flatMap { k in UInt32(value, radix: 16).map { (k, $0) } }
        })
    }

    private init?(pairs: [(UInt32, UInt32)]) {
        // Sorted by the source's luminance; sources of one luminance share their targets' mean.
        var grouped: [Double: [SIMD3<Double>]] = [:]
        for (source, target) in pairs { grouped[(Self.luminance(source) * 1000).rounded() / 1000, default: []].append(Self.rgb(target)) }
        let keys = grouped.keys.sorted()
        guard keys.count >= 2 else { return nil }
        anchors = keys
        shades = keys.map { key in
            let colours = grouped[key] ?? []
            return colours.reduce(SIMD3<Double>(repeating: 0), +) / Double(max(1, colours.count))
        }
    }

    static func rgb(_ c: UInt32) -> SIMD3<Double> {
        SIMD3(Double(c >> 16 & 0xff), Double(c >> 8 & 0xff), Double(c & 0xff)) / 255
    }

    static func luminance(_ c: UInt32) -> Double {
        let v = rgb(c)
        return 0.299 * v.x + 0.587 * v.y + 0.114 * v.z
    }

    func colour(at l: Double) -> SIMD3<Double> {
        if l <= anchors[0] {
            return shades[0] * (anchors[0] > 0 ? max(0, l) / anchors[0] : 1)
        }
        if l >= anchors[anchors.count - 1] {
            let top = anchors[anchors.count - 1]
            let t = top < 1 ? min(1, (l - top) / (1 - top)) * 0.6 : 0
            return shades[shades.count - 1] * (1 - t) + SIMD3(repeating: 1) * t
        }
        let high = anchors.firstIndex { $0 >= l } ?? anchors.count - 1
        let low = max(0, high - 1)
        let span = anchors[high] - anchors[low]
        let t = span > 0 ? (l - anchors[low]) / span : 0
        return shades[low] * (1 - t) + shades[high] * t
    }

    func apply(_ c: UInt32) -> UInt32 {
        let v = colour(at: Self.luminance(c))
        let r = UInt32(max(0, min(255, (v.x * 255).rounded())))
        let g = UInt32(max(0, min(255, (v.y * 255).rounded())))
        let b = UInt32(max(0, min(255, (v.z * 255).rounded())))
        return r << 16 | g << 8 | b
    }
}
