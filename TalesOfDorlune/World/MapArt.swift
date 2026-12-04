import CoreGraphics
import UIKit

/// The world map and the minimap drawn as a soft painted map of the land as it's laid out (the user, 2026-12-02: a
/// map "in this style", after a cosy painted town map, "really correct with the actual world"; then, of the mock-up
/// `tools/map_style_preview.py` drew, "more like this what you had, also remove all the unnecessary trees and
/// buildings"): `scale` pixels a cell, shown smoothed (`WorldAtlas`, the minimap). Its ground the land's own
/// (`WorldScene.overview`'s colour a cell, its hills in their lit and shaded tones), blended softly from cell to
/// cell; its water, sea, roads and a town's wall in smooth shapes (each cell's mask blurred and cut at half), a pale
/// bank round the lakes and rivers, a sand rim, broken foam and paler shallows along the sea, a road's edge a shade
/// darker on the grass; and a tree here and there where the land's plan grew a wood (`LandPlan`), not every tree,
/// and no houses.
@MainActor
enum MapArt {
    /// Pixels a cell, on every map that shows the world (the minimap, the world map).
    static let scale = 3

    /// What a pixel is, for how it's coloured and its edge drawn.
    private enum Kind: UInt8 {
        case away = 0, land, path, water, sea, bridge, wall
    }

    /// `base`: the land's picture a pixel a cell, north up (`WorldScene.overview`). `plan`: what it set down, for
    /// where its woods are; none (a land the world map laid out on its own before 0.9.279) leaves them off.
    static func illustrate(base: CGImage, map: WorldMap, plan: LandPlan?, art: ArtLibrary) -> CGImage {
        let columns = map.columns, rows = map.rows
        guard base.width == columns, base.height == rows,
              let source = PixelImage.pixels(of: base, width: columns, height: rows) else { return base }
        let k = scale
        let walls = Set(map.fenceCells)
        // What each cell is, north up as the picture is, and the colours of its water, roads and bridges.
        var kinds = [Kind](repeating: .away, count: columns * rows)
        var water = PixelColor(0x4FA3E0), path = PixelColor(0xE8C98C)
        for y in 0..<rows {
            let row = rows - 1 - y
            for col in 0..<columns {
                let cell = GridPoint(col: col, row: row)
                let index = y * columns + col
                let kind: Kind
                if source[index * 4 + 3] == 0 {
                    kind = .away
                } else if map.bridgeCells.contains(cell) {
                    kind = .bridge
                } else if walls.contains(cell) {
                    kind = .wall
                } else {
                    switch map.ground[row][col] {
                    case .water: kind = .water
                    case .sea: kind = .sea
                    case .path: kind = .path
                    case .away: kind = .away
                    case .ground, .accent, .border: kind = map.trailCells.contains(cell) ? .path : .land
                    }
                }
                kinds[index] = kind
                let color = PixelColor(r: source[index * 4], g: source[index * 4 + 1], b: source[index * 4 + 2])
                if kind == .water { water = color }
                if kind == .path { path = color }
            }
        }
        let width = columns * k, height = rows * k
        /// A cell-by-cell value grown to the picture and blurred twice (near enough a gaussian), so it changes
        /// smoothly from cell to cell.
        func field(_ value: (Int) -> Float) -> [Float] {
            var out = [Float](repeating: 0, count: width * height)
            for y in 0..<height {
                let cy = y / k
                for x in 0..<width { out[y * width + x] = value(cy * columns + x / k) }
            }
            blur(&out, width: width, height: height, radius: k)
            blur(&out, width: width, height: height, radius: k)
            return out
        }
        func mask(_ test: (Kind) -> Bool) -> [Float] { field { test(kinds[$0]) ? Float(1) : Float(0) } }
        let awayMask = mask { $0 == .away }
        let seaMask = mask { $0 == .sea }
        // How much sea round a pixel for its shallows, counting what's off the land's picture as sea: two lands'
        // seas meet along their pictures' edges, and each paled toward its own, a pale stroke running out from
        // the coast where they met (IMG_8195, the user, 2026-12-04: "remove the line sticking out").
        let openSeaMask = mask { $0 == .sea || $0 == .away }
        let waterMask = mask { $0 == .water }
        let pathMask = mask { $0 == .path }
        let bridgeMask = mask { $0 == .bridge }
        let wallMask = mask { $0 == .wall }
        // The land's colour, from its land cells only, so the water and roads don't run into it.
        let landWeight = mask { $0 == .land || $0 == .wall }
        let reds = field { kinds[$0] == .land || kinds[$0] == .wall ? Float(source[$0 * 4]) : 0 }
        let greens = field { kinds[$0] == .land || kinds[$0] == .wall ? Float(source[$0 * 4 + 1]) : 0 }
        let blues = field { kinds[$0] == .land || kinds[$0] == .wall ? Float(source[$0 * 4 + 2]) : 0 }
        // Each pixel's kind, its shapes cut at half (the deepest first, so a road over a river is its bridge); what
        // runs a cell wide (a trail, a stream, a town's wall) a little lower, or blurred it would break up.
        var kind = [Kind](repeating: .land, count: width * height)
        for index in 0..<(width * height) {
            kind[index] = awayMask[index] > 0.5 ? .away
                : bridgeMask[index] > 0.5 ? .bridge
                : seaMask[index] > 0.5 ? .sea
                : waterMask[index] > 0.4 ? .water
                : wallMask[index] > 0.3 ? .wall
                : pathMask[index] > 0.3 ? .path
                : .land
        }
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        func set(_ index: Int, _ color: PixelColor) {
            rgba[index * 4] = color.r
            rgba[index * 4 + 1] = color.g
            rgba[index * 4 + 2] = color.b
            rgba[index * 4 + 3] = 255
        }
        func landColor(_ index: Int) -> PixelColor {
            let weight = max(landWeight[index], 0.001)
            return PixelColor(r: UInt8(min(255, reds[index] / weight)), g: UInt8(min(255, greens[index] / weight)),
                              b: UInt8(min(255, blues[index] / weight)))
        }
        func neighbour(_ x: Int, _ y: Int, _ test: (Kind) -> Bool) -> Bool {
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let nx = x + dx, ny = y + dy
                guard nx >= 0, ny >= 0, nx < width, ny < height else { continue }
                if test(kind[ny * width + nx]) { return true }
            }
            return false
        }
        let isLand: (Kind) -> Bool = { $0 == .land || $0 == .path || $0 == .bridge || $0 == .wall }
        for y in 0..<height {
            for x in 0..<width {
                let index = y * width + x
                switch kind[index] {
                case .away:
                    continue
                case .land:
                    let ground = landColor(index)
                    if neighbour(x, y, { $0 == .sea }) {
                        // A rim of sand along the sea.
                        set(index, mix(ground, Self.sand, 0.75))
                    } else if neighbour(x, y, { $0 == .water }) {
                        // A pale bank round the lakes and rivers.
                        set(index, mix(ground, Self.bank, 0.65))
                    } else if neighbour(x, y, { $0 == .path }) {
                        // A road's edge a shade darker on the grass beside it.
                        set(index, ground.shaded(0.84))
                    } else {
                        set(index, ground)
                    }
                case .path:
                    // Roads a creamy pale, as the map's roads are.
                    set(index, mix(path, Self.cream, 0.45))
                case .bridge:
                    set(index, Self.bridge)
                case .wall:
                    // A town's wall, a line of stone, its edge darker.
                    set(index, neighbour(x, y, { $0 != .wall }) ? Self.stone.shaded(0.72) : Self.stone)
                case .water:
                    set(index, neighbour(x, y, isLand) ? water.shaded(1.18) : water)
                case .sea:
                    let sea = WorldMap.seaColor
                    if neighbour(x, y, isLand) {
                        // Broken foam on the water's edge.
                        set(index, (x / 2 + y / 3) % 4 != 3 ? Self.foam : sea)
                    } else {
                        // The shallows, paler the nearer the land (where the sea's own shape is less than whole).
                        let shallow = Double(max(0, min(1, (0.98 - openSeaMask[index]) * 6)))
                        set(index, mix(sea, Self.foam, 0.3 * shallow))
                    }
                }
            }
        }
        // A tree here and there where the plan grew a wood: one for each 4-cell square holding three or more of
        // its trees, not every tree (the user: "remove all the unnecessary trees and buildings").
        if let plan {
            var woods: [GridPoint: (count: Int, first: Placement)] = [:]
            for placement in plan.props + plan.seamProps + plan.localProps where isTree(placement.art) {
                let block = GridPoint(col: placement.cell.col / 4, row: placement.cell.row / 4)
                if let known = woods[block] {
                    woods[block] = (known.count + 1, known.first)
                } else {
                    woods[block] = (1, placement)
                }
            }
            var stands: [(x: Int, y: Int, art: String)] = []
            for wood in woods.values where wood.count >= 3 {
                let cell = wood.first.cell
                stands.append((x: cell.col * k + k / 2, y: (rows - 1 - cell.row) * k + k - 1, art: wood.first.art))
            }
            stands.sort { $0.y < $1.y }
            for stand in stands {
                let index = min(max(stand.y, 0), height - 1) * width + min(max(stand.x, 0), width - 1)
                guard kind[index] == .land, let look = glyph(for: stand.art, art: art) else { continue }
                draw(look, footX: stand.x, footY: stand.y, into: &rgba, width: width, height: height)
            }
        }
        return PixelImage.make(rgba, width: width, height: height) ?? base
    }

    /// A box blur of `radius` across and down, in place.
    private static func blur(_ values: inout [Float], width: Int, height: Int, radius: Int) {
        guard radius > 0 else { return }
        var temp = values
        let span = Float(radius * 2 + 1)
        for y in 0..<height {
            var sum: Float = 0
            for x in -radius...radius { sum += values[y * width + min(max(x, 0), width - 1)] }
            for x in 0..<width {
                temp[y * width + x] = sum / span
                sum += values[y * width + min(x + radius + 1, width - 1)] - values[y * width + max(x - radius, 0)]
            }
        }
        for x in 0..<width {
            var sum: Float = 0
            for y in -radius...radius { sum += temp[min(max(y, 0), height - 1) * width + x] }
            for y in 0..<height {
                values[y * width + x] = sum / span
                sum += temp[min(y + radius + 1, height - 1) * width + x] - temp[max(y - radius, 0) * width + x]
            }
        }
    }

    // MARK: Colours

    private static let sand = PixelColor(0xF2E2B0)
    private static let bank = PixelColor(0xEEE8C8)
    private static let cream = PixelColor(0xF6EDCF)
    private static let foam = PixelColor(0xECF8FC)
    private static let bridge = PixelColor(0x9C6B3E)
    private static let stone = PixelColor(0xCEC6B4)
    private static let trunk = PixelColor(0x7A4E2E)
    private static let ink = PixelColor(0x3C281E)

    private static func mix(_ a: PixelColor, _ b: PixelColor, _ t: Double) -> PixelColor {
        func channel(_ x: UInt8, _ y: UInt8) -> UInt8 { UInt8((Double(x) * (1 - t) + Double(y) * t).rounded()) }
        return PixelColor(r: channel(a.r, b.r), g: channel(a.g, b.g), b: channel(a.b, b.b))
    }

    // MARK: Trees

    /// A little tree: rows of letters, top down, its foot the middle of its last row. `o` its outline, `l` lit,
    /// `c` its colour, `d` shaded, `t` its trunk, `.` clear.
    private struct Glyph {
        let rows: [[Character]]
        let color: PixelColor
    }

    private static let tree = [".ooo.", "ollco", "olcco", "occdo", ".odo.", "..t.."]
    private static let pine = ["..o..", ".olo.", "olcdo", ".olo.", "olcdo", "ooooo", "..t.."]

    /// Each art's tree, its crown's colour worked out once.
    private static var glyphs: [String: Glyph?] = [:]

    private static func isTree(_ id: String) -> Bool {
        let name = id.lowercased()
        guard !name.contains("stump"), !name.contains("house") else { return false }
        return ["tree", "maple", "willow", "palm", "jacaranda", "birch", "oak", "pine", "fir", "spruce"].contains { name.contains($0) }
    }

    private static func glyph(for id: String, art: ArtLibrary) -> Glyph? {
        if let known = glyphs[id] { return known }
        let made = makeGlyph(id, art: art)
        glyphs[id] = made
        return made
    }

    private static func makeGlyph(_ id: String, art: ArtLibrary) -> Glyph? {
        let name = id.lowercased()
        let rows = ["pine", "fir", "spruce"].contains { name.contains($0) } ? pine : tree
        guard let crown = averageColor(of: art.picture(of: art.sprite(id).texture), top: 0, bottom: 0.6) else { return nil }
        return Glyph(rows: rows.map(Array.init), color: crown)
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
            for channel in 0..<3 { rgba[index + channel] = UInt8(Double(rgba[index + channel]) * 0.75) }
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
