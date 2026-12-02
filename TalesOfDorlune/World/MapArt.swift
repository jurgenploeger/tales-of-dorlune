import CoreGraphics
import UIKit

/// The world map and the minimap drawn as pixel art from the land as it's laid out (the user, 2026-12-02: a map
/// "in this style", after a cosy painted town map, "really correct with the actual world", "it should be pixel
/// art"): `scale` pixels a cell. Its ground the land's own (`WorldScene.overview`'s colour a cell, its hills in
/// their tones), grown by AdvMAME3x so its water, roads and coast round their corners in clean diagonals, not
/// stairs of whole cells; a pale bank round the lakes and rivers, a sand rim and broken foam along the sea and
/// the shallows paler, a road's edge a shade darker on the grass; and over it the land's own trees, bushes and
/// rocks where its plan set them down (`LandPlan`), and its buildings, each a little picture in its own roof's
/// colour, all lit from the top left with a deep outline and a shadow down and right, as the game's sprites are.
@MainActor
enum MapArt {
    /// Pixels a cell, on every map that shows the world (the minimap, the world map).
    static let scale = 3

    /// What a cell is, for how its edge is drawn.
    private enum Kind: UInt8 {
        case away = 0, land, path, water, sea, bridge
    }

    /// `base`: the land's picture a pixel a cell, north up (`WorldScene.overview`). `plan`: what it set down, for
    /// its trees, rocks and buildings; none (a land the world map laid out on its own) leaves them off.
    static func illustrate(base: CGImage, map: WorldMap, plan: LandPlan?, art: ArtLibrary) -> CGImage {
        let columns = map.columns, rows = map.rows
        guard base.width == columns, base.height == rows,
              let source = PixelImage.pixels(of: base, width: columns, height: rows) else { return base }
        let k = scale
        // What each cell is, north up as the picture is.
        var kinds = [Kind](repeating: .away, count: columns * rows)
        for y in 0..<rows {
            let row = rows - 1 - y
            for col in 0..<columns {
                let cell = GridPoint(col: col, row: row)
                let alpha = source[(y * columns + col) * 4 + 3]
                let kind: Kind
                if alpha == 0 {
                    kind = .away
                } else if map.bridgeCells.contains(cell) {
                    kind = .bridge
                } else {
                    switch map.ground[row][col] {
                    case .water: kind = .water
                    case .sea: kind = .sea
                    case .path: kind = .path
                    case .away: kind = .away
                    case .ground, .accent, .border: kind = map.trailCells.contains(cell) ? .path : .land
                    }
                }
                kinds[y * columns + col] = kind
            }
        }
        // Grown three times: each cell's 3 × 3 by AdvMAME3x on what the cells are, and on land by their colour
        // too (so the water, the roads and the coast round off, and so do two lands' grounds where they meet and a
        // hill's tones), a pixel taking the colour of the cell it's grown from.
        var keys = [UInt32](repeating: 0, count: columns * rows)
        for index in 0..<(columns * rows) {
            let kindBits = UInt32(kinds[index].rawValue) << 24
            keys[index] = kinds[index] == .land
                ? kindBits | UInt32(source[index * 4]) << 16 | UInt32(source[index * 4 + 1]) << 8 | UInt32(source[index * 4 + 2])
                : kindBits
        }
        let width = columns * k, height = rows * k
        var kind = [Kind](repeating: .away, count: width * height)
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        func at(_ col: Int, _ y: Int) -> Int { min(max(y, 0), rows - 1) * columns + min(max(col, 0), columns - 1) }
        for y in 0..<rows {
            for col in 0..<columns {
                let a = at(col - 1, y - 1), b = at(col, y - 1), c = at(col + 1, y - 1)
                let d = at(col - 1, y), e = at(col, y), f = at(col + 1, y)
                let g = at(col - 1, y + 1), h = at(col, y + 1), i = at(col + 1, y + 1)
                let A = keys[a], B = keys[b], C = keys[c], D = keys[d], E = keys[e], F = keys[f]
                let G = keys[g], H = keys[h], I = keys[i]
                var out = [Int](repeating: e, count: 9)
                if B != H && D != F {
                    if D == B { out[0] = d }
                    if (D == B && E != C) || (B == F && E != A) { out[1] = b }
                    if B == F { out[2] = f }
                    if (D == B && E != G) || (D == H && E != A) { out[3] = d }
                    if (B == F && E != I) || (H == F && E != C) { out[5] = f }
                    if D == H { out[6] = d }
                    if (D == H && E != I) || (H == F && E != G) { out[7] = h }
                    if H == F { out[8] = f }
                }
                for n in 0..<9 {
                    let px = col * k + n % 3, py = y * k + n / 3
                    let from = out[n], to = py * width + px
                    kind[to] = kinds[from]
                    for channel in 0..<4 { rgba[to * 4 + channel] = source[from * 4 + channel] }
                }
            }
        }
        // The edges, from what each pixel's neighbours are as grown.
        let grown = kind
        func neighbour(_ x: Int, _ y: Int, _ test: (Kind) -> Bool) -> Bool {
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let nx = x + dx, ny = y + dy
                guard nx >= 0, ny >= 0, nx < width, ny < height else { continue }
                if test(grown[ny * width + nx]) { return true }
            }
            return false
        }
        func near(_ x: Int, _ y: Int, within reach: Int, _ test: (Kind) -> Bool) -> Bool {
            for dy in -reach...reach {
                for dx in -reach...reach where abs(dx) + abs(dy) <= reach {
                    let nx = x + dx, ny = y + dy
                    guard nx >= 0, ny >= 0, nx < width, ny < height else { continue }
                    if test(grown[ny * width + nx]) { return true }
                }
            }
            return false
        }
        func set(_ index: Int, _ color: PixelColor) {
            rgba[index * 4] = color.r
            rgba[index * 4 + 1] = color.g
            rgba[index * 4 + 2] = color.b
            rgba[index * 4 + 3] = 255
        }
        func color(_ index: Int) -> PixelColor {
            PixelColor(r: rgba[index * 4], g: rgba[index * 4 + 1], b: rgba[index * 4 + 2])
        }
        let isLand: (Kind) -> Bool = { $0 == .land || $0 == .path || $0 == .bridge }
        for y in 0..<height {
            for x in 0..<width {
                let index = y * width + x
                switch grown[index] {
                case .land:
                    if neighbour(x, y, { $0 == .sea }) {
                        // A rim of sand along the sea.
                        set(index, mix(color(index), Self.sand, 0.75))
                    } else if neighbour(x, y, { $0 == .water }) {
                        // A pale bank round the lakes and rivers.
                        set(index, mix(color(index), Self.bank, 0.65))
                    } else if neighbour(x, y, { $0 == .path }) {
                        // A road's edge a shade darker on the grass beside it.
                        set(index, color(index).shaded(0.8))
                    }
                case .path:
                    // Roads a creamy pale, as the map's roads are.
                    set(index, mix(color(index), Self.cream, 0.35))
                case .water:
                    if neighbour(x, y, isLand) { set(index, color(index).shaded(1.18)) }
                case .sea:
                    if neighbour(x, y, isLand) {
                        // Broken foam on the water's edge.
                        if (x / 2 + y / 3) % 4 != 3 { set(index, Self.foam) }
                    } else if near(x, y, within: 4, isLand) {
                        // The shallows, paler.
                        set(index, mix(color(index), Self.foam, 0.28))
                    }
                case .bridge, .away:
                    break
                }
            }
        }
        // What stands on it: trees, bushes and rocks, then buildings, north first so the nearer stand in front.
        if let plan {
            var stands: [(x: Int, y: Int, glyph: Glyph)] = []
            func place(_ placement: Placement) {
                guard let look = glyph(for: placement.art, art: art) else { return }
                let x = placement.cell.col * k + k / 2, y = (rows - 1 - placement.cell.row) * k + k - 1
                stands.append((x, y, look))
            }
            for placement in plan.props + plan.seamProps + plan.outcrops + plan.localProps { place(placement) }
            for placement in plan.lots + plan.buildings + plan.decor { place(placement) }
            stands.sort { $0.y < $1.y }
            for stand in stands { draw(stand.glyph, footX: stand.x, footY: stand.y, into: &rgba, width: width, height: height) }
        }
        return PixelImage.make(rgba, width: width, height: height) ?? base
    }

    // MARK: Colours

    private static let sand = PixelColor(0xF2E2B0)
    private static let bank = PixelColor(0xEEE8C8)
    private static let cream = PixelColor(0xF6EDCF)
    private static let foam = PixelColor(0xECF8FC)
    private static let trunk = PixelColor(0x7A4E2E)
    private static let wall = PixelColor(0xF0E2C2)
    private static let ink = PixelColor(0x3C281E)

    private static func mix(_ a: PixelColor, _ b: PixelColor, _ t: Double) -> PixelColor {
        func channel(_ x: UInt8, _ y: UInt8) -> UInt8 { UInt8((Double(x) * (1 - t) + Double(y) * t).rounded()) }
        return PixelColor(r: channel(a.r, b.r), g: channel(a.g, b.g), b: channel(a.b, b.b))
    }

    // MARK: What stands

    /// A little picture of what stands on a cell: rows of letters, top down, its foot the middle of its last
    /// row. `o` its outline, `l` lit, `c` its colour, `d` shaded, `t` a trunk, `w` a wall, `s` a wall in shade,
    /// `x` a door or window, `.` clear.
    private struct Glyph {
        let rows: [[Character]]
        let color: PixelColor
    }

    private static let bigTree = ["..ooo..", ".ollco.", "ollccco", "olcccdo", "occcddo", ".ocddo.", "..oto..", "...t..."]
    private static let tree = [".ooo.", "ollco", "olcco", "occdo", ".odo.", "..t.."]
    private static let pine = ["..o..", ".olo.", "olcdo", ".olo.", "olcdo", "ooooo", "..t.."]
    private static let bush = [".oo.", "olco", ".oo."]
    private static let rock = [".oo.", "olco", "oddo", ".oo."]

    /// Each art's picture, worked out once (nil for what the map leaves off: flowers, mushrooms, signs...).
    private static var glyphs: [String: Glyph?] = [:]
    /// Each building's roof colour, worked out once.
    private static var roofs: [String: PixelColor] = [:]

    private static func glyph(for id: String, art: ArtLibrary) -> Glyph? {
        if let known = glyphs[id] { return known }
        let made = makeGlyph(id, art: art)
        glyphs[id] = made
        return made
    }

    private static func makeGlyph(_ id: String, art: ArtLibrary) -> Glyph? {
        let kind = art.asset(id)?.kind
        let sprite = art.sprite(id)
        if kind == "building" {
            let roof = averageColor(of: art.picture(of: sprite.texture), top: 0, bottom: 0.45) ?? PixelColor(0xB85C4A)
            let cells = sprite.size.width / WorldMap.tileSize
            return Glyph(rows: houseRows(width: cells >= 3.5 ? 11 : cells >= 2.4 ? 9 : 7), color: roof)
        }
        let name = id.lowercased()
        let treeWords = ["tree", "maple", "willow", "palm", "jacaranda", "birch", "oak", "lollipop", "fairy_great"]
        let pineWords = ["pine", "fir", "spruce"]
        let bushWords = ["bush", "thicket", "sapling", "bramble", "shrub", "tumbleweed", "hedge", "fern_clump"]
        let rows: [String]
        if pineWords.contains(where: { name.contains($0) }) {
            rows = pine
        } else if treeWords.contains(where: { name.contains($0) }), !name.contains("stump") {
            rows = sprite.size.height >= 80 ? bigTree : tree
        } else if bushWords.contains(where: { name.contains($0) }) {
            rows = bush
        } else if CanopyShade.isRock(id) {
            rows = rock
        } else {
            return nil
        }
        guard let crown = averageColor(of: art.picture(of: sprite.texture), top: 0, bottom: 0.6) else { return nil }
        return Glyph(rows: rows.map(Array.init), color: crown)
    }

    /// A house `width` pixels across (odd): a roof stepping out to its eaves over a wall with a door.
    private static func houseRows(width: Int) -> [[Character]] {
        let roofRows = (width + 1) / 2 - 1
        var rows: [[Character]] = []
        for step in 0..<roofRows {
            let inset = roofRows - 1 - step
            var row = [Character](repeating: ".", count: width)
            for x in inset..<(width - inset) {
                let edge = x == inset || x == width - 1 - inset
                row[x] = step == 0 || edge ? "o" : (x < width / 2 ? "l" : x == width / 2 ? "c" : "d")
            }
            rows.append(row)
        }
        rows.append([Character](repeating: "o", count: width))
        for wallRow in 0..<2 {
            var row = [Character](repeating: ".", count: width)
            for x in 1..<(width - 1) {
                let edge = x == 1 || x == width - 2
                row[x] = edge ? "o" : (x == width / 2 && wallRow == 1 ? "x" : x == width / 2 - 2 && wallRow == 0 ? "x" : x > width / 2 ? "s" : "w")
            }
            rows.append(row)
        }
        var foot = [Character](repeating: ".", count: width)
        for x in 1..<(width - 1) { foot[x] = "o" }
        rows.append(foot)
        return rows
    }

    /// Draws `glyph` with the middle of its last row at (`footX`, `footY`), its shadow down and to the right.
    private static func draw(_ glyph: Glyph, footX: Int, footY: Int, into rgba: inout [UInt8], width: Int, height: Int) {
        let rows = glyph.rows
        guard let span = rows.first?.count else { return }
        let left = footX - span / 2, top = footY - rows.count + 1
        let base = glyph.color
        func put(_ x: Int, _ y: Int, _ color: PixelColor) {
            guard x >= 0, y >= 0, x < width, y < height else { return }
            let index = (y * width + x) * 4
            rgba[index] = color.r
            rgba[index + 1] = color.g
            rgba[index + 2] = color.b
            rgba[index + 3] = 255
        }
        func shade(_ x: Int, _ y: Int) {
            guard x >= 0, y >= 0, x < width, y < height else { return }
            let index = (y * width + x) * 4
            guard rgba[index + 3] > 0 else { return }
            for channel in 0..<3 { rgba[index + channel] = UInt8(Double(rgba[index + channel]) * 0.72) }
        }
        // Its shadow: its bottom half moved a pixel right and down, on the ground.
        for (dy, row) in rows.enumerated() where dy >= rows.count / 2 {
            for (dx, mark) in row.enumerated() where mark != "." { shade(left + dx + 1, top + dy + 1) }
        }
        for (dy, row) in rows.enumerated() {
            for (dx, mark) in row.enumerated() {
                let color: PixelColor
                switch mark {
                case "o": color = mix(base.shaded(0.42), Self.ink, 0.35)
                case "l": color = base.shaded(1.25)
                case "c": color = base
                case "d": color = base.shaded(0.72)
                case "t": color = Self.trunk
                case "w": color = Self.wall
                case "s": color = Self.wall.shaded(0.84)
                case "x": color = Self.ink
                default: continue
                }
                put(left + dx, top + dy, color)
            }
        }
    }

    /// The average colour of `image`'s opaque pixels between `top` and `bottom` of its height (0 the top).
    private static func averageColor(of image: CGImage, top: Double, bottom: Double) -> PixelColor? {
        let width = image.width, height = image.height
        guard width > 0, height > 0, let pixels = PixelImage.pixels(of: image, width: width, height: height) else { return nil }
        var r = 0.0, g = 0.0, b = 0.0, n = 0.0
        let from = Int(Double(height) * top), to = max(from + 1, Int(Double(height) * bottom))
        for y in from..<min(to, height) {
            for x in 0..<width {
                let index = (y * width + x) * 4
                let alpha = Double(pixels[index + 3])
                guard alpha > 200 else { continue }
                // Premultiplied: back to the colour itself.
                r += Double(pixels[index]) * 255 / alpha
                g += Double(pixels[index + 1]) * 255 / alpha
                b += Double(pixels[index + 2]) * 255 / alpha
                n += 1
            }
        }
        guard n > 0 else { return nil }
        return PixelColor(r: UInt8(min(255, r / n)), g: UInt8(min(255, g / n)), b: UInt8(min(255, b / n)))
    }
}
