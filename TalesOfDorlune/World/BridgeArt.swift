import SpriteKit
import ImageIO

/// Draws the bridges where roads cross a map's river, and the footbridges and jetties out into its
/// lakes (`WorldMap.Bridge`): a deck of planks lying on the water in the ground's own layer
/// (`deck`), and posts and rails standing along its sides (`rails`), the near side sorted in front
/// of whoever walks the deck and the far side behind. Native PNGs supply the material colours,
/// graded with the rest of the map, while the bridge model supplies placement and geometry.
enum BridgeArt {
    /// How far a deck reaches on over the land at an end that meets it, in cells: well onto the bank
    /// (`WorldMap.bank`), its end posts standing on land. A third of a cell only touched the shore.
    static let overlap: CGFloat = 0.6

    private typealias Tone = (r: Double, g: Double, b: Double)

    /// Three cells of deck and two independent four-pixel stringers. Both bridge ends use
    /// the same course of boards. Only the bank mask and the projection change at a landing.
    private struct DeckSwatch {
        static let face = 132, edge = 4, rows = 88
        let rgba: [UInt8]
        /// Source pixels to one of the pixel-art swatch's: 1, or 3 for a cartoon atlas
        /// (art/cartoon/bridges, 420 × 264, `cartoonworld` only).
        let scale: Int
        var face: Int { Self.face * scale }
        var edge: Int { Self.edge * scale }
        var rows: Int { Self.rows * scale }

        init?(_ name: String, cartoon: Bool = false) {
            scale = cartoon ? 3 : 1
            let width = (Self.face + 2 * Self.edge) * scale, height = Self.rows * scale
            guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: cartoon ? "art/cartoon/bridges" : "art/bridges"),
                  let file = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let picture = CGImageSourceCreateImageAtIndex(file, 0, nil),
                  picture.width == width, picture.height == height,
                  let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            let decoded = bytes.withUnsafeMutableBytes { buffer -> Bool in
                guard let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                    bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
                else { return false }
                context.setBlendMode(.copy)
                context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            guard decoded else { return nil }
            rgba = bytes
        }

        /// Sample at the authored 44 px/cell (132 for a cartoon atlas), including lower-resolution map passes.
        func column(_ across: Int, width: Int, pixels: Int) -> Int {
            let x = across * 44 * scale / pixels
            let fromFar = (width - 1 - across) * 44 * scale / pixels
            if x < edge { return face + x }
            if fromFar < edge { return face + 2 * edge - 1 - fromFar }
            return x % face
        }

        func tone(_ x: Int, row: Int) -> Tone {
            let index = (row * (face + 2 * edge) + x) * 4
            return (Double(rgba[index]), Double(rgba[index+1]), Double(rgba[index+2]))
        }

        /// The pixel-art sheet's pixel `x`, `row` (its coordinates whatever the scale), at `sub`
        /// within it on a cartoon atlas (each of its 3 × 3 source pixels).
        func fit(_ x: Int, row: Int, _ sub: (x: Int, y: Int)) -> Tone {
            tone(x * scale + min(sub.x, scale - 1), row: row * scale + min(sub.y, scale - 1))
        }

        /// Its alpha there, 0...1 (a cartoon fitting's cut-out edges).
        func alpha(_ x: Int, row: Int, _ sub: (x: Int, y: Int)) -> Double {
            let index = ((row * scale + min(sub.y, scale - 1)) * (face + 2 * edge) + x * scale + min(sub.x, scale - 1)) * 4
            return Double(rgba[index + 3]) / 255
        }
    }

    private static let woodDeck = DeckSwatch("wood"), stoneDeck = DeckSwatch("stone")
    private static let lacquerDeck = DeckSwatch("lacquer"), ropeDeck = DeckSwatch("rope")

    // The fitting sheet shares the deck PNG dimensions. Each material has a 16-row band:
    // post at x:0, pile at x:6, rail/parapet at x:10 and fascia at x:60. Two 12-row
    // bands at the bottom supply the stone and lacquer arch faces.
    private static let fittings = DeckSwatch("fittings")

    // The cartoon atlases (Art Designer's batch T, 420 × 264, 3 px a point), with debug `cartoonworld`
    // only (Jurgen, 2026-12-07: cartoon bridges drawn as their own textures, smooth, not palette-graded).
    private static let cartoonDecks: [WorldMap.Bridge.Material: DeckSwatch] = [
        .wood: DeckSwatch("wood", cartoon: true), .stone: DeckSwatch("stone", cartoon: true),
        .lacquer: DeckSwatch("lacquer", cartoon: true), .rope: DeckSwatch("rope", cartoon: true),
    ].compactMapValues { $0 }
    private static let cartoonFittings = DeckSwatch("fittings", cartoon: true)

    /// Whether bridges draw from the cartoon atlases now.
    static var isCartoon: Bool { DebugLaunch.cartoonWorld && cartoonFittings != nil && !cartoonDecks.isEmpty }

    /// The fittings the posts, rails, piles and beams are cut from: the cartoon sheet when on.
    private static var pieceFittings: DeckSwatch? { isCartoon ? cartoonFittings : fittings }

    private static func fittingRow(_ material: WorldMap.Bridge.Material) -> Int {
        switch material {
        case .wood: 0
        case .stone: 16
        case .lacquer: 32
        case .rope: 48
        }
    }

    /// A strip's row (and the row within it on the 3× sheet) drawn from a band of the cartoon
    /// fittings, its 3× rows `from..<to` (the rail's or beam's own, not the clear rows round it)
    /// stretched over the strip's `height` pixels, so a one-pixel rail is all rail.
    private static func cartoonBand(_ row: Int, _ sub: Int, height: Int, reversed: Bool, from: Int, to: Int) -> (Int, Int) {
        let tall = height * 3
        let down = min(tall - 1, max(0, row * 3 + sub))
        let at = reversed ? tall - 1 - down : down
        let source = from + at * (to - from) / tall
        return (source / 3, source % 3)
    }

    /// Keep both end fittings attached to the posts; repeat only the interior of long rails.
    private static func stripColumn(_ x: Int, width: Int) -> Int {
        if width < 16 { return x * 47 / max(1, width - 1) }
        if x < 8 { return x }
        let fromEnd = width - 1 - x
        if fromEnd < 8 { return 47 - fromEnd }
        return 8 + (x - 8) % 32
    }

    private static func swatch(_ material: WorldMap.Bridge.Material, cartoon: Bool = false) -> DeckSwatch? {
        if cartoon { return cartoonDecks[material] }
        return switch material {
        case .wood: woodDeck
        case .stone: stoneDeck
        case .lacquer: lacquerDeck
        case .rope: ropeDeck
        }
    }

    /// What a bridge is built of, as 0...255 channels (`WorldMap.Bridge.Material`): its deck's
    /// boards (or slabs), the gaps between them, the beam along each side and its dark edge, and the nails.
    private struct Look {
        let plank: Tone, gap: Tone, beam: Tone, edge: Tone, nail: Tone
        /// Stone slabs, twice as deep as planks, their joints staggered, and no nails.
        var slabs = false
        /// A sill of rough stones on the bank past each end, and the deck whole to its end; without,
        /// the deck's last boards break off on the bank (`deckPicture`).
        var sill = false
    }

    private static func look(_ material: WorldMap.Bridge.Material) -> Look {
        switch material {
        case .wood:
            Look(plank: (164, 116, 70), gap: (78, 52, 34), beam: (112, 76, 46), edge: (84, 56, 34), nail: (60, 52, 48))
        case .stone:
            Look(plank: (156, 152, 144), gap: (92, 90, 90), beam: (124, 120, 114), edge: (78, 76, 78), nail: (92, 90, 90), slabs: true, sill: true)
        case .lacquer:
            Look(plank: (136, 92, 60), gap: (66, 42, 30), beam: (176, 50, 44), edge: (104, 28, 30), nail: (60, 44, 40), sill: true)
        case .rope:
            Look(plank: (188, 150, 100), gap: (70, 52, 38), beam: (150, 118, 76), edge: (96, 72, 46), nail: (70, 52, 38))
        }
    }

    /// A bridge's deck for the ground's own (unprojected) layer, where it lies over its cells
    /// (`deckPicture`). Nil if it can't be drawn.
    static func deck(for bridge: WorldMap.Bridge, pixels: Int, palette: MapPalette?) -> SKSpriteNode? {
        guard let picture = deckPicture(for: bridge, pixels: pixels, palette: palette) else { return nil }
        let texture = SKTexture(cgImage: picture.image)
        texture.filteringMode = isCartoon ? .linear : .nearest
        let tile = WorldMap.tileSize
        let sprite = SKSpriteNode(texture: texture, size: CGSize(width: picture.frame.width * tile, height: picture.frame.height * tile))
        sprite.anchorPoint = .zero
        sprite.position = CGPoint(x: picture.frame.minX * tile, y: picture.frame.minY * tile)
        return sprite
    }

    /// A bridge's deck as a picture, north up, and where it lies, in cells: planks across it, a beam
    /// along each side and a strip of shadow on the water past them, `pixels` to a cell like the
    /// tiles. Nil if it can't be drawn.
    static func deckPicture(for bridge: WorldMap.Bridge, pixels mapPixels: Int, palette: MapPalette?,
                            cartoon: Bool = isCartoon) -> (image: CGImage, frame: CGRect)? {
        guard mapPixels > 0 else { return nil }
        // A cartoon deck is drawn at three times the map's pixels (3 px a point at full size).
        let cartoon = cartoon && swatch(bridge.material, cartoon: true) != nil
        let pixels = cartoon ? mapPixels * 3 : mapPixels
        let before = bridge.landsAtStart ? overlap : 0, after = bridge.landsAtEnd ? overlap : 0
        let style = look(bridge.material)
        // How its ends meet the land (the user's picks from tools/bridge_preview.py --ends,
        // 2026-11-17: "the overlap with the land and bridge, it's a straight line now"). Wood and
        // rope: the deck's last boards break off raggedly on the bank, the road showing between
        // them. Stone and red lacquer, which are built, not worn: the deck whole, and past each
        // end a sill of rough stones on the bank, wider than the deck.
        // (The sill went the same day: in the game it read as flaps on a flat slab, and stone and
        // red lacquer became bow bridges, `bowSprite`. One of them out over a sunk lake keeps a
        // plain whole end.)
        // A harbor's pier ends whole on the land: worn through to what's under it there, its boards
        // showed the shore's shallows and grass, a patch of land on the deck (the user, 2026-11-26: "There
        // is a bit of land covering the bridge here").
        let worn = !style.sill && bridge.kind != .jetty
        let sillDeep = 0
        let lead = bridge.landsAtStart ? sillDeep : 0, tail = bridge.landsAtEnd ? sillDeep : 0
        let shadow = max(2, pixels / 8), beamWidth = max(2, pixels / 10)
        // The picture's margin either side of the deck: its shadow's, or a sill's reach past it.
        let margin = shadow
        let deckWide = bridge.lanes * pixels
        let surface = swatch(bridge.material, cartoon: cartoon)
        let columns = surface.map { swatch in (0..<deckWide).map { swatch.column($0, width: deckWide, pixels: pixels) } } ?? []
        let courseOffset = ((bridge.lane &* 3 &+ bridge.start) & 3) * 22 * (surface?.scale ?? 1)
        let across = deckWide + 2 * margin
        let deckAlong = Int(((CGFloat(bridge.end - bridge.start + 1) + before + after) * CGFloat(pixels)).rounded())
        let along = deckAlong + lead + tail
        let plank = style.plank, gap = style.gap, beam = style.beam, edge = style.edge, nail = style.nail
        let plankDeep = style.slabs ? max(4, pixels / 2) : max(3, pixels / 4)
        // Grid-space orientation: x east, y north (image rows top down).
        let width = bridge.northward ? across : along, height = bridge.northward ? along : across
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        func put(_ x: Int, _ y: Int, _ color: (r: Double, g: Double, b: Double), alpha: Double = 1) {
            let index = ((height - 1 - y) * width + x) * 4
            bytes[index] = UInt8(min(255, max(0, color.r * alpha)))
            bytes[index + 1] = UInt8(min(255, max(0, color.g * alpha)))
            bytes[index + 2] = UInt8(min(255, max(0, color.b * alpha)))
            bytes[index + 3] = UInt8(alpha * 255)
        }
        let sillStone: Tone = (150, 146, 138), sillDark: Tone = (86, 84, 86)
        let stoneWide = max(5, pixels * 7 / 16)
        for row in 0..<along {
            // The row within the deck itself; outside it, a sill's rows.
            let v = row - lead
            if v < 0 || v >= deckAlong {
                // How far out from the deck's end this row is, and the sill across it: stones side
                // by side, each its own shade, dark joints between them and a dark rim round it.
                let out = v < 0 ? -v - 1 : v - deckAlong
                for u in 0..<across {
                    let x = bridge.northward ? u : row, y = bridge.northward ? row : u
                    let stone = (u + (v < 0 ? 0 : stoneWide / 2)) / stoneWide
                    let rim = out == 0 || out == sillDeep - 1 || u == 0 || u == across - 1
                    if rim || (u + (v < 0 ? 0 : stoneWide / 2)) % stoneWide == 0 {
                        put(x, y, sillDark)
                    } else {
                        var shade = 0.84 + 0.28 * noise(stone, bridge.lane &* 13 &+ (v < 0 ? 1 : 2))
                        if out == 1 { shade *= 1.1 }
                        if noise(u, out &* 5 &+ bridge.start) < 0.07 { shade *= 0.86 }
                        put(x, y, (sillStone.r * shade, sillStone.g * shade, sillStone.b * shade))
                    }
                }
                continue
            }
            let board = v / plankDeep, inBoard = v % plankDeep
            let swatchRow = (courseOffset + v * 44 * (surface?.scale ?? 1) / pixels) % (surface?.rows ?? DeckSwatch.rows)
            // Each plank a little lighter or darker than the next.
            let tone = 0.92 + 0.16 * noise(board, bridge.lane &* 31 &+ bridge.start)
            // How far onto a bank this row lies, in cells (0 over the water): there a worn deck's
            // boards break off, more of them gone the further on.
            let onto = max(before > 0 ? before - CGFloat(v) / CGFloat(pixels) : 0,
                           after > 0 ? after - CGFloat(deckAlong - 1 - v) / CGFloat(pixels) : 0)
            let gone = worn ? Double(max(0, (onto - 0.2) / 0.4)) : 0
            for u in 0..<across {
                let x = bridge.northward ? u : row, y = bridge.northward ? row : u
                let inside = u - margin
                guard inside >= -shadow, inside < deckWide + shadow else { continue }
                if gone > 0, noise(u / 2 &+ 3, v / 2 &+ 91 &+ bridge.lane) < gone * 1.15 { continue }
                if inside < 0 || inside >= deckWide {
                    put(x, y, (0, 0, 0), alpha: 0.28)
                    continue
                }
                // The far side's wall or rails cast their shade on the deck (the user, 2026-11-17:
                // "they should have a shadow on the bridge because of the direction of the sun"):
                // the sun's up the screen and to the left, so on a bridge that runs east it falls
                // across the deck from its far side, a band as deep as a stone wall stands (a
                // thin one under rails), softer along its edge. On one that runs north the shade
                // falls along the wall's own foot, off the boards.
                var dim = 1.0
                if !bridge.northward {
                    let fromFar = deckWide - 1 - inside
                    let deep = style.slabs ? max(4, pixels / 4) : max(2, pixels / 10)
                    dim = fromFar < deep ? (style.slabs ? 0.7 : 0.86) : fromFar < deep + 2 ? 0.88 : 1
                }
                func shaded(_ color: Tone) -> Tone { (color.r * dim, color.g * dim, color.b * dim) }
                if let surface {
                    put(x, y, shaded(surface.tone(columns[inside], row: swatchRow)))
                } else if inside == 0 || inside == deckWide - 1 {
                    put(x, y, shaded(edge))
                } else if inside < beamWidth || inside >= deckWide - beamWidth {
                    put(x, y, shaded(beam))
                } else if inBoard == plankDeep - 1 {
                    put(x, y, shaded(gap))
                } else if style.slabs, (inside + (board % 2) * plankDeep / 2) % plankDeep == 0 {
                    // A slab's joint with the one beside it, staggered from course to course.
                    put(x, y, shaded(gap))
                } else if !style.slabs, inBoard == plankDeep / 2, inside == beamWidth + 1 || inside == deckWide - beamWidth - 2 {
                    put(x, y, shaded(nail))
                } else {
                    var shade = tone * (inBoard == 0 ? 1.12 : 1) * dim
                    // A darker fleck of grain here and there.
                    if noise(inside, v &* 7 &+ bridge.lane) < 0.06 { shade *= 0.85 }
                    put(x, y, (plank.r * shade, plank.g * shade, plank.b * shade))
                }
            }
        }
        guard var image = Self.image(bytes, width: width, height: height) else { return nil }
        if !cartoon, let palette, let graded = Recolor.grade(palette, image: image) { image = graded }
        let low = CGFloat(bridge.start) - before - CGFloat(lead) / CGFloat(pixels)
        let side = CGFloat(bridge.lane) - CGFloat(margin) / CGFloat(pixels)
        let size = CGSize(width: CGFloat(width) / CGFloat(pixels), height: CGFloat(height) / CGFloat(pixels))
        return (image, CGRect(origin: bridge.northward ? CGPoint(x: side, y: low) : CGPoint(x: low, y: side), size: size))
    }

    /// A bridge's posts and rails, standing in `world`: a post at each corner and about every cell
    /// and a quarter along both sides, two rails between each pair, and across a jetty's far end.
    /// `pixels`: the tiles' pixels to a cell, so the wood's pixels are the same size as theirs.
    /// `ground`: how high the deck lies under a spot on screen (sunk with a lake, `WorldMap.shore`).
    /// `railed`: false for posts alone, as along a harbor's pier, where you step off it aboard.
    static func rails(for bridge: WorldMap.Bridge, pixels: Int, palette: MapPalette?, in world: SKNode,
                      railed: Bool = true, ground: (CGPoint) -> CGFloat = { _ in 0 }) {
        let tile = WorldMap.tileSize
        let scale = tile / CGFloat(max(1, pixels))
        let style = look(bridge.material)
        let paint = railPaint(bridge.material)
        guard let post = postTexture(bridge.material, paint: paint, palette: palette) else { return }
        // Reuse equal-length spans on this bridge. Its only variable-size pieces are strips
        // painted at the displayed pixel width, so pegs and rope twists stay the same size.
        var strips: [RailSpan: SKTexture] = [:]
        let before = bridge.landsAtStart ? overlap : 0, after = bridge.landsAtEnd ? overlap : 0
        let first = CGFloat(bridge.start) - before + 0.1, last = CGFloat(bridge.end + 1) + after - 0.1
        let count = max(2, Int(((last - first) / 1.25).rounded()) + 1)
        /// Where a spot on the deck (lanes across, cells along) stands on screen.
        func spot(_ across: CGFloat, _ along: CGFloat) -> CGPoint {
            WorldMap.project(bridge.northward ? CGPoint(x: across * tile, y: along * tile) : CGPoint(x: along * tile, y: across * tile))
        }
        let near = CGFloat(bridge.lane) + 0.12, far = CGFloat(bridge.lane + bridge.lanes) - 0.12
        let middle = spot((near + far) / 2, (first + last) / 2)
        /// A post at each spot, and two rails from each to the next, sorted in front of the deck
        /// if the line runs along its near side, behind if along its far side.
        func line(_ spots: [CGPoint], inFront: Bool) {
            // Sorted by where they stand on the ground, drawn as high as it lies there.
            let raised = spots.map { CGPoint(x: $0.x, y: $0.y + ground($0)) }
            for (base, top) in zip(spots, raised) {
                // A stone bridge's are pillars, stouter and a little taller than its wall.
                let node = SKSpriteNode(texture: post, size: style.slabs ? CGSize(width: 5 * scale, height: 12 * scale) : CGSize(width: 3 * scale, height: 10 * scale))
                node.anchorPoint = CGPoint(x: 0.5, y: 0.05)
                node.position = top
                node.zPosition = -base.y
                world.addChild(node)
            }
            for ((a, b), (from, to)) in zip(zip(spots, spots.dropFirst()), zip(raised, raised.dropFirst())) where railed {
                let z = inFront ? -min(a.y, b.y) + 0.01 : -max(a.y, b.y) - 0.01
                // A stone bridge's sides are stone too (the user, 2026-11-17: "if it's a stone bridge,
                // the rails should be solid stones as well"): a low wall of stacked stones from post
                // to post (`parapet`), in place of two rails.
                let long = from.distance(to: to) + scale
                if style.slabs, let wall = parapet(paint, wide: Int((long / scale).rounded()), seed: Int(a.x) &+ Int(a.y) &* 7, reversed: to.x < from.x, palette: palette) {
                    let node = SKSpriteNode(texture: wall, size: CGSize(width: long, height: 10 * scale))
                    node.anchorPoint = .zero
                    node.position = from
                    node.zRotation = atan2(to.y - from.y, to.x - from.x)
                    node.zPosition = z
                    world.addChild(node)
                    continue
                }
                // Ropes hang between their posts, in four short stretches; rails run straight.
                let parts = bridge.material == .rope ? 4 : 1
                let sag = bridge.material == .rope ? 2.5 * scale : 0
                for (lift, thick) in [(8.5 * scale, 2 * scale), (4.5 * scale, scale)] {
                    var twist = 0
                    for part in 0..<parts {
                        let t0 = CGFloat(part) / CGFloat(parts), t1 = CGFloat(part + 1) / CGFloat(parts)
                        let p0 = CGPoint(x: from.x + (to.x - from.x) * t0, y: from.y + (to.y - from.y) * t0 + lift - sag * sin(.pi * t0))
                        let p1 = CGPoint(x: from.x + (to.x - from.x) * t1, y: from.y + (to.y - from.y) * t1 + lift - sag * sin(.pi * t1))
                        let length = p0.distance(to: p1) + scale
                        let span = RailSpan(width: max(1, Int((length / scale).rounded())),
                                            height: max(1, Int((thick / scale).rounded())),
                                            twist: twist % 5, reversed: p1.x < p0.x)
                        twist += span.width - 1  // one shared pixel where two slopes meet
                        if strips[span] == nil {
                            strips[span] = railTexture(span, material: bridge.material, paint: paint, palette: palette)
                        }
                        guard let rail = strips[span] else { continue }
                        let node = SKSpriteNode(texture: rail, size: CGSize(width: length, height: thick))
                        node.anchorPoint = CGPoint(x: 0, y: 0.5)
                        node.position = p0
                        node.zRotation = atan2(p1.y - p0.y, p1.x - p0.x)
                        node.zPosition = z
                        world.addChild(node)
                    }
                }
            }
        }
        let steps = (0..<count).map { first + (last - first) * CGFloat($0) / CGFloat(count - 1) }
        // Standing over the water, not lying on it (the user, 2026-11-17: "They look a bit too flat,
        // and shouldn't there be a shadow underneath as well and a reflection in the water?"; their
        // pick from tools/bridge_preview.py): along the side nearer you, the deck's thickness, piles
        // under it into the water, its shadow on the water, and its side, posts and rails mirrored
        // in the water, darker than it, swaying a point like ripples. A road's bridge and a
        // footbridge, a jetty and a harbor's pier.
        // A bow bridge: its deck, the wall under it and its reflection, one picture (`bowSprite`).
        if bridge.bowed, let bow = bowSprite(for: bridge, pixels: pixels, palette: palette) { world.addChild(bow) }
        // A jetty out into a lake too, on its own legs (the user, 2026-11-17: "because this bridge
        // ends in the water, it should have wooden stands in the water"), and a harbor's pier out
        // over the sea (`railed` false; without, it lay flat on the sea: the user, 2026-11-20).
        if !bridge.bowed, let pile = pileTexture(bridge.material, paint: paint, palette: palette) {
            let thick = 5 * scale
            let edge = CGFloat(bridge.lane)
            // Only over the water (its cells from `start` to `end`), a little in from each bank:
            // run the deck's whole length, its shadow and reflection lay across the banks too (the
            // user, 2026-11-17: "the shadow over the water and land is a bit strange").
            let wetFrom = CGFloat(bridge.start) + 0.2, wetTo = CGFloat(bridge.end + 1) - 0.2
            let over = [wetFrom] + steps.filter { $0 > wetFrom + 0.3 && $0 < wetTo - 0.3 } + [wetTo]
            let rim = over.map { spot(edge, $0) }
            let lifted = rim.map { CGPoint(x: $0.x, y: $0.y + ground($0)) }
            let mirror = SKNode()
            mirror.zPosition = -(rim.map(\.y).min() ?? 0) + 0.002
            let dark = UIColor(red: 0.04, green: 0.16, blue: 0.28, alpha: 1)
            for ((a, b), (from, to)) in zip(zip(rim, rim.dropFirst()), zip(lifted, lifted.dropFirst())) {
                let z = -min(a.y, b.y)
                let turn = atan2(to.y - from.y, to.x - from.x), length = from.distance(to: to) + scale
                // Its shadow on the water, away from the sun: down the screen and a little right.
                let shade = SKSpriteNode(color: .black, size: CGSize(width: length, height: 1.6 * thick))
                shade.alpha = 0.2
                shade.anchorPoint = CGPoint(x: 0, y: 1)
                shade.position = CGPoint(x: from.x, y: from.y - thick * 0.8)
                shade.zRotation = turn
                shade.zPosition = z + 0.001
                world.addChild(shade)
                // Its thickness.
                let wide = max(1, Int((length / scale).rounded()))
                let span = RailSpan(width: wide, height: 5, twist: 0, reversed: to.x < from.x)
                if strips[span] == nil {
                    strips[span] = fasciaTexture(bridge.material, paint: paint, wide: wide,
                                                 reversed: span.reversed, palette: palette)
                }
                if let side = strips[span] {
                    let face = SKSpriteNode(texture: side, size: CGSize(width: length, height: thick))
                    face.anchorPoint = CGPoint(x: 0, y: 1)
                    face.position = from
                    face.zRotation = turn
                    face.zPosition = z + 0.005
                    world.addChild(face)
                }
                // Its side and rails in the water, as far under the water's level as they stand over it.
                for (drop, tall) in [(thick + 1.5 * scale, 3 * scale), (thick + 5.5 * scale, scale), (thick + 9.5 * scale, 2 * scale)] where railed {
                    let streak = SKSpriteNode(color: dark, size: CGSize(width: length, height: tall))
                    streak.alpha = 0.5
                    streak.anchorPoint = CGPoint(x: 0, y: 1)
                    streak.position = CGPoint(x: from.x, y: from.y - drop)
                    streak.zRotation = turn
                    mirror.addChild(streak)
                }
            }
            for (index, top) in lifted.enumerated() {
                // A post's reflection under each post.
                let post = SKSpriteNode(color: dark, size: CGSize(width: 3 * scale, height: 9 * scale))
                post.alpha = 0.5
                post.anchorPoint = CGPoint(x: 0.5, y: 1)
                post.position = CGPoint(x: top.x, y: top.y - thick - 1.5 * scale)
                mirror.addChild(post)
                // Piles under it, not at the water's edge by the banks, each with a pale line where
                // it stands in the water.
                guard index > 0, index < lifted.count - 1 else { continue }
                let leg = SKSpriteNode(texture: pile, size: CGSize(width: 3 * scale, height: thick + 3 * scale))
                leg.anchorPoint = CGPoint(x: 0.5, y: 1)
                leg.position = top
                leg.zPosition = -rim[index].y + 0.004
                world.addChild(leg)
                let foam = SKSpriteNode(color: UIColor(red: 0.82, green: 0.92, blue: 0.96, alpha: 1), size: CGSize(width: 5 * scale, height: scale))
                foam.alpha = 0.8
                foam.anchorPoint = CGPoint(x: 0.5, y: 1)
                foam.position = CGPoint(x: top.x, y: top.y - thick - 3 * scale)
                foam.zPosition = -rim[index].y + 0.0045
                world.addChild(foam)
            }
            // A jetty's far end, out in the water: legs under both its corners and between, where that
            // end faces you (the deck hides them where it faces away).
            if bridge.kind == .jetty, !bridge.landsAtStart || !bridge.landsAtEnd {
                let end = bridge.landsAtStart ? CGFloat(bridge.end + 1) - 0.12 : CGFloat(bridge.start) + 0.12
                let corners = [spot(edge, end), spot(edge + CGFloat(bridge.lanes) / 2, end), spot(edge + CGFloat(bridge.lanes), end)]
                let facesYou = corners[2].y < spot(edge + CGFloat(bridge.lanes), (CGFloat(bridge.start) + CGFloat(bridge.end + 1)) / 2).y
                if facesYou {
                    for corner in corners {
                        let top = CGPoint(x: corner.x, y: corner.y + ground(corner))
                        let leg = SKSpriteNode(texture: pile, size: CGSize(width: 3 * scale, height: thick + 3 * scale))
                        leg.anchorPoint = CGPoint(x: 0.5, y: 1)
                        leg.position = top
                        leg.zPosition = -corner.y + 0.004
                        world.addChild(leg)
                        let foam = SKSpriteNode(color: UIColor(red: 0.82, green: 0.92, blue: 0.96, alpha: 1), size: CGSize(width: 5 * scale, height: scale))
                        foam.alpha = 0.8
                        foam.anchorPoint = CGPoint(x: 0.5, y: 1)
                        foam.position = CGPoint(x: top.x, y: top.y - thick - 3 * scale)
                        foam.zPosition = -corner.y + 0.0045
                        world.addChild(foam)
                    }
                }
            }
            let sway = SKAction.sequence([.moveBy(x: scale, y: 0, duration: 0), .wait(forDuration: 0.7),
                                          .moveBy(x: -scale, y: 0, duration: 0), .wait(forDuration: 0.7)])
            mirror.run(.repeatForever(sway))
            world.addChild(mirror)
        }
        // The lane nearer you is the one lower on the screen, across (west or south) of the deck.
        line(steps.map { spot(near, $0) }, inFront: true)
        line(steps.map { spot(far, $0) }, inFront: false)
        // A jetty's far end, out in the water.
        if !bridge.landsAtStart || !bridge.landsAtEnd {
            let end = bridge.landsAtStart ? last : first
            let across = [spot(near, end), spot(far, end)]
            line(across, inFront: (across[0].y + across[1].y) / 2 < middle.y)
        }
    }

    private struct RailPaint {
        let ink: Tone, shade: Tone, mid: Tone, light: Tone, rim: Tone, binding: Tone, glint: Tone
    }

    private static func railPaint(_ material: WorldMap.Bridge.Material) -> RailPaint {
        switch material {
        case .wood:
            RailPaint(ink: (58, 43, 43), shade: (96, 66, 53), mid: (138, 88, 56), light: (179, 122, 73),
                      rim: (215, 161, 103), binding: (80, 80, 77), glint: (155, 150, 124))
        case .stone:
            RailPaint(ink: (60, 64, 71), shade: (90, 93, 99), mid: (125, 127, 128), light: (150, 152, 146),
                      rim: (185, 184, 166), binding: (106, 118, 116), glint: (208, 204, 179))
        case .lacquer:
            RailPaint(ink: (70, 34, 43), shade: (117, 44, 50), mid: (164, 53, 49), light: (200, 71, 54),
                      rim: (225, 106, 67), binding: (180, 121, 59), glint: (247, 199, 110))
        case .rope:
            RailPaint(ink: (76, 55, 43), shade: (116, 81, 54), mid: (154, 111, 70), light: (185, 149, 95),
                      rim: (209, 173, 115), binding: (177, 137, 83), glint: (237, 202, 143))
        }
    }

    /// Each pattern is drawn at the world pixel scale, including the wider 5 × 12 masonry pier.
    /// The visible fittings are forged straps, a cut-stone cap, a brass ferrule, or hemp lashings.
    private static func postTexture(_ material: WorldMap.Bridge.Material, paint: RailPaint,
                                    palette: MapPalette?) -> SKTexture? {
        if let fittings = pieceFittings {
            let row = fittingRow(material)
            return pieceTexture(width: material == .stone ? 5 : 3, height: material == .stone ? 12 : 10, palette: palette,
                                alphaAt: { x, y, sub in fittings.alpha(x, row: row + y, sub) }) { x, y, sub in fittings.fit(x, row: row + y, sub) }
        }
        let rows: [String]
        switch material {
        case .wood:    rows = ["443", "321", "210", "650", "550", "321", "321", "311", "210", "110"]
        case .rope:    rows = ["433", "321", "650", "565", "256", "321", "321", "650", "255", "210"]
        case .lacquer: rows = ["565", "650", "510", "321", "421", "321", "321", "321", "650", "110"]
        case .stone:   rows = ["34643", "43321", "21110", "23321", "43221", "33221",
                                "33321", "23221", "22110", "43322", "32211", "21110"]
        }
        let width = rows[0].count
        let pixels = Array(rows.joined().utf8)
        let colors = [paint.ink, paint.shade, paint.mid, paint.light, paint.rim, paint.binding, paint.glint]
        return pieceTexture(width: width, height: rows.count, palette: palette) { x, y, _ in
            colors[Int(pixels[y * width + x] - 48)]
        }
    }

    private struct RailSpan: Hashable {
        let width: Int, height: Int, twist: Int, reversed: Bool
    }

    private static func railTexture(_ span: RailSpan, material: WorldMap.Bridge.Material,
                                    paint: RailPaint, palette: MapPalette?) -> SKTexture? {
        let base = fittingRow(material)
        if let fittings = pieceFittings {
            func at(_ x: Int, _ row: Int, _ sub: (x: Int, y: Int)) -> (x: Int, row: Int, sub: (x: Int, y: Int)) {
                let col = material == .rope ? (x + span.twist) % 5 : stripColumn(x, width: span.width)
                let (y, subY) = cartoonBand(row, sub.y, height: span.height, reversed: span.reversed, from: 3, to: 12)
                return (10 + col, base + y, (sub.x, subY))
            }
            return pieceTexture(width: span.width, height: span.height, palette: palette,
                                alphaAt: { let p = at($0, $1, $2); return fittings.alpha(p.x, row: p.row, p.sub) }) {
                let p = at($0, $1, $2); return fittings.fit(p.x, row: p.row, p.sub)
            }
        }
        return pieceTexture(width: span.width, height: span.height, palette: palette) { x, row, sub in
            let y = span.reversed ? span.height - 1 - row : row
            let edge = min(x, span.width - 1 - x)
            if material == .rope {
                // A twisting strand crosses from the upper to the lower row every five pixels.
                let strand = (x + span.twist + y * 2) % 5
                if strand == 0 { return paint.mid }
                if y > 0 { return strand == 1 ? paint.binding : paint.light }
                return strand == 2 || strand == 3 ? paint.glint : paint.rim
            }
            if material == .lacquer {
                if edge == 2 { return y == 0 ? paint.glint : paint.binding }
                if edge == 3 { return paint.shade }
                if y == 0 { return edge > 4 && edge < 8 ? paint.rim : paint.light }
                return paint.mid
            }
            if edge == 2 { return y == 0 ? paint.glint : paint.binding }
            if edge == 3 { return paint.ink }
            if y > 0 { return edge % 17 < 3 ? paint.mid : paint.shade }
            return edge % 19 < 6 ? paint.rim : paint.light
        }
    }

    /// Two courses of dressed stone, with staggered joints, chipped corners and short top-left facets.
    private static func parapet(_ paint: RailPaint, wide: Int, seed: Int, reversed: Bool,
                                palette: MapPalette?) -> SKTexture? {
        if let fittings = pieceFittings {
            func at(_ x: Int, _ row: Int, _ sub: (x: Int, y: Int)) -> (x: Int, row: Int, sub: (x: Int, y: Int)) {
                (10 + (x + (seed & 7)) % 48, fittingRow(.stone) + (reversed ? 9 - row : row), (sub.x, reversed ? 2 - sub.y : sub.y))
            }
            return pieceTexture(width: max(4, wide), height: 10, palette: palette,
                                alphaAt: { let p = at($0, $1, $2); return fittings.alpha(p.x, row: p.row, p.sub) }) {
                let p = at($0, $1, $2); return fittings.fit(p.x, row: p.row, p.sub)
            }
        }
        return pieceTexture(width: max(4, wide), height: 10, palette: palette) { x, row, sub in
            let y = reversed ? 9 - row : row
            let phase = (seed & 7)
            if y <= 1 {
                let joint = (x + phase) % 13
                if joint == 0 { return y == 0 ? paint.light : paint.shade }
                if y == 0 { return joint < 4 ? paint.glint : paint.rim }
                return joint == 1 ? paint.light : paint.mid
            }
            let course = (y - 2) / 4, level = (y - 2) % 4
            let run = x + course * 6 + phase, joint = run % 12
            if joint == 0 || level == 3 { return joint == 2 && level == 3 ? paint.shade : paint.ink }
            if joint == 1 && level == 0 { return paint.shade }
            if level == 0 && joint < 8 { return paint.rim }
            if joint == 1 || (level == 0 && joint > 7) { return paint.light }
            if joint == 11 || (joint > 8 && level == 2) { return paint.shade }
            return (run / 12 + course + phase) % 4 == 0 ? paint.binding : paint.mid
        }
    }

    private static func pileTexture(_ material: WorldMap.Bridge.Material, paint: RailPaint, palette: MapPalette?) -> SKTexture? {
        let row = fittingRow(material)
        if let fittings = pieceFittings {
            return pieceTexture(width: 3, height: 8, palette: palette, alphaAt: { x, y, sub in fittings.alpha(6 + x, row: row + y, sub) }) { x, y, sub in
                fittings.fit(6 + x, row: row + y, sub)
            }
        }
        return pieceTexture(width: 3, height: 8, palette: palette) { x, y, sub in
            if y < 2 || x == 2 { return paint.ink }
            if y == 3 { return x == 0 ? paint.binding : paint.shade }
            if y > 5 { return x == 0 ? paint.shade : paint.ink }
            return x == 0 ? paint.mid : paint.shade
        }
    }

    /// A side beam or a row of masonry under the deck. Its edge reads against the water at 1×.
    private static func fasciaTexture(_ material: WorldMap.Bridge.Material, paint: RailPaint,
                                      wide: Int, reversed: Bool, palette: MapPalette?) -> SKTexture? {
        let base = fittingRow(material)
        if let fittings = pieceFittings {
            func at(_ x: Int, _ row: Int, _ sub: (x: Int, y: Int)) -> (x: Int, row: Int, sub: (x: Int, y: Int)) {
                let (y, subY) = cartoonBand(row, sub.y, height: 5, reversed: reversed, from: 3, to: 15)
                // The beam's interior only: its rounded, bolted ends at every post showed as a notch at each
                // joint along a slanting side at 3 px a point.
                return (60 + (material == .stone ? x % 48 : 8 + x % 32), base + y, (sub.x, subY))
            }
            return pieceTexture(width: wide, height: 5, palette: palette,
                                alphaAt: { let p = at($0, $1, $2); return fittings.alpha(p.x, row: p.row, p.sub) }) {
                let p = at($0, $1, $2); return fittings.fit(p.x, row: p.row, p.sub)
            }
        }
        return pieceTexture(width: wide, height: 5, palette: palette) { x, row, sub in
            let y = reversed ? 4 - row : row
            let end = min(x, wide - 1 - x)
            if y == 4 { return paint.ink }
            if material == .stone {
                let joint = (x + 3) % 12
                if joint == 0 { return paint.ink }
                if y == 0 { return joint < 6 ? paint.light : paint.mid }
                if y == 3 || joint == 11 { return paint.shade }
                return paint.mid
            }
            if y == 0 { return paint.mid }
            if end == 2 && y == 2 { return paint.binding }
            return y == 3 && end % 16 < 5 ? paint.ink : paint.shade
        }
    }

    /// A piece `width` × `height` of the world's pixels. `colorAt(x, y, sub)`: its colour at that
    /// pixel, `sub` within it on a cartoon sheet, drawn at the sheet's 3 × 3 to a pixel, smooth and
    /// not palette-graded (`isCartoon`).
    private static func pieceTexture(width: Int, height: Int, palette: MapPalette?,
                                     alphaAt: ((Int, Int, (x: Int, y: Int)) -> Double)? = nil,
                                     colorAt: (Int, Int, (x: Int, y: Int)) -> Tone) -> SKTexture? {
        let k = isCartoon ? 3 : 1
        let wide = width * k, tall = height * k
        var bytes = [UInt8](repeating: 255, count: wide * tall * 4)
        for y in 0..<tall {
            for x in 0..<wide {
                let color = colorAt(x / k, y / k, (x % k, y % k)), i = (y * wide + x) * 4
                bytes[i] = UInt8(min(255, max(0, color.r)))
                bytes[i + 1] = UInt8(min(255, max(0, color.g)))
                bytes[i + 2] = UInt8(min(255, max(0, color.b)))
                // A cartoon fitting's own cut-out (its colours come premultiplied already).
                if let alphaAt { bytes[i + 3] = UInt8((min(1, max(0, alphaAt(x / k, y / k, (x % k, y % k)))) * 255).rounded()) }
            }
        }
        guard var image = Self.image(bytes, width: wide, height: tall) else { return nil }
        if k == 1, let palette, let graded = Recolor.grade(palette, image: image) { image = graded }
        let texture = SKTexture(cgImage: image)
        texture.filteringMode = k == 1 ? .nearest : .linear
        return texture
    }

    /// A bow bridge (`WorldMap.Bridge.bowed`) as one picture, as it stands on the screen (mirrored in
    /// tools/bridge_preview.py `bow`): its deck's boards or slabs laid up the curve, each pixel
    /// where the view puts it and as high as the deck stands there (`Bridge.bow`), a little lighter
    /// where it climbs toward the sun and darker where it falls away; down its near side a wall
    /// with an arch through it over the water, in courses of stone (or the lacquer's dark red), a
    /// pale coping along its top; and the wall mirrored in the water under it. Sorted just behind
    /// its far corner, under everyone who walks it, as a harbor's pier is.
    static func bowSprite(for bridge: WorldMap.Bridge, pixels: Int, palette: MapPalette?) -> SKSpriteNode? {
        guard bridge.bowed, pixels > 0, let deck = deckPicture(for: bridge, pixels: pixels, palette: nil, cartoon: false),
              let source = PixelImage.pixels(of: deck.image, width: deck.image.width, height: deck.image.height) else { return nil }
        let style = look(bridge.material)
        let unit = WorldMap.tileSize / CGFloat(pixels)                 // points to one of the art's pixels
        let per = Double(pixels)
        let rise = Double(WorldMap.Bridge.rise / unit)
        let reach = Double(WorldMap.Bridge.reach)
        let low = Double(bridge.start) - reach, high = Double(bridge.end + 1) + reach
        let lane = Double(bridge.lane)
        let wet = (from: Double(bridge.start), to: Double(bridge.end + 1))
        func lift(_ along: Double) -> Double { rise * sin(Double.pi * min(1, max(0, (along - low) / (high - low)))) }
        /// Where a spot on it (lanes across, cells along, `z` pixels up) shows, in the art's pixels.
        func spot(_ across: Double, _ along: Double, _ z: Double) -> (x: Double, y: Double) {
            let gx = (bridge.northward ? across : along) * per, gy = (bridge.northward ? along : across) * per
            return ((gx - gy) * 0.70710678, (gx + gy) * 0.35355339 + z)
        }
        let corners = [spot(lane, low, 0), spot(lane + Double(bridge.lanes), low, 0), spot(lane, high, 0), spot(lane + Double(bridge.lanes), high, 0)]
        let xs = corners.map { $0.x }, ys = corners.map { $0.y }
        let minX = (xs.min() ?? 0).rounded(.down) - 2, maxX = (xs.max() ?? 0).rounded(.up) + 2
        let minY = (ys.min() ?? 0).rounded(.down) - rise - 16, maxY = (ys.max() ?? 0).rounded(.up) + rise + 3
        let width = Int(maxX - minX), height = Int(maxY - minY)
        guard width > 0, height > 0, width < 2048, height < 2048 else { return nil }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        func plot(_ at: (x: Double, y: Double), _ color: Tone, alpha: Double = 1) {
            let x = Int((at.x - minX).rounded(.down)), y = Int((at.y - minY).rounded(.down))
            guard x >= 0, y >= 0, x < width, y < height else { return }
            let index = ((height - 1 - y) * width + x) * 4
            bytes[index] = UInt8(min(255, max(0, color.r * alpha)))
            bytes[index + 1] = UInt8(min(255, max(0, color.g * alpha)))
            bytes[index + 2] = UInt8(min(255, max(0, color.b * alpha)))
            bytes[index + 3] = UInt8(alpha * 255)
        }
        /// How high the arch through its wall stands over the water at a spot along it: none over
        /// the banks, a ring of the wall left under the deck at its crown.
        func arch(_ along: Double) -> Double {
            let t = (along - wet.from) / max(1, wet.to - wet.from)
            guard t > 0, t < 1 else { return 0 }
            let across = (t - 0.5) / 0.42
            return max(0, rise - 5) * max(0, 1 - across * across).squareRoot()
        }
        let step = 1 / (per * 1.5)
        // Its shade on the water under it, a little toward you: the water's dark through the arch.
        for along in stride(from: wet.from + 0.1, to: wet.to - 0.1, by: step) {
            for across in stride(from: -0.45, to: Double(bridge.lanes), by: step) {
                plot(spot(lane + across, along, 0), (0, 0, 0), alpha: 0.24)
            }
        }
        // It mirrored in the water, as far under the water's level as it stands over it: the wall
        // with its arch, then its rails and posts under that (the user, 2026-11-17: "shouldn't the
        // reflection under the bridge be more? Not just the edge of the bridge").
        let dark: Tone = (24, 78, 112)
        for along in stride(from: wet.from, to: wet.to, by: step) {
            let top = Int(lift(along).rounded()), open = Int(arch(along))
            guard top >= open else { continue }
            for z in open...top { plot(spot(lane, along, -Double(z) - 1), dark, alpha: 0.55) }
            // Its rails, or a stone bridge's low wall.
            let sides = style.slabs ? Array((top + 1)...(top + 10)) : [top + 4, top + 5, top + 8, top + 9]
            for z in sides { plot(spot(lane, along, -Double(z) - 1), dark, alpha: 0.45) }
        }
        let first = low + 0.1, last = high - 0.1
        let posts = max(2, Int(((last - first) / 1.25).rounded()) + 1)
        for k in 0..<posts {
            let along = first + (last - first) * Double(k) / Double(posts - 1)
            guard along > wet.from, along < wet.to else { continue }
            let top = Int(lift(along).rounded())
            for z in top...(top + 10) {
                let at = spot(lane, along, -Double(z) - 1)
                for dx in [-1.0, 0, 1] { plot((at.x + dx, at.y), dark, alpha: 0.5) }
            }
        }
        // The deck, up the curve.
        let imageWide = deck.image.width, imageHigh = deck.image.height
        let margin = max(2, pixels / 8)
        let deckWide = bridge.lanes * pixels
        let deckAlong = (bridge.northward ? imageHigh : imageWide)
        for v in 0..<deckAlong {
            let along = low + (Double(v) + 0.5) / per
            let z = lift(along)
            let slope = cos(Double.pi * min(1, max(0, (along - low) / (high - low))))
            let lit = 1 + 0.1 * slope
            for u in 0..<deckWide {
                let x = bridge.northward ? margin + u : v, y = bridge.northward ? v : margin + u
                guard x < imageWide, y < imageHigh else { continue }
                let index = ((imageHigh - 1 - y) * imageWide + x) * 4
                guard source[index + 3] == 255 else { continue }
                plot(spot(lane + (Double(u) + 0.5) / per, along, z),
                     (Double(source[index]) * lit, Double(source[index + 1]) * lit, Double(source[index + 2]) * lit))
            }
        }
        // Dressed voussoirs follow the opening, each joint pointing toward the arch centre.
        // The lacquer arch instead has red framed panels and small brass pins at its ribs.
        let paint = railPaint(bridge.material)
        let wetMiddle = (wet.from + wet.to) / 2
        let halfOpening = max(0.01, (wet.to - wet.from) * 0.42)
        let archHeight = max(1, rise - 5)
        let face = style.slabs || bridge.material == .lacquer ? fittings : nil
        let faceRow = style.slabs ? 64 : 76
        for along in stride(from: low, to: high, by: step) {
            let top = Int(lift(along).rounded()), open = Int(arch(along))
            guard top >= open else { continue }
            let u = Int(((along - low) * per).rounded(.down))
            let relativeX = (along - wetMiddle) / halfOpening
            let faceColumn = min(139, max(0, Int(140 * (along - low) / (high - low))))
            for z in open...top {
                let distanceFromTop = top - z
                let ringHeight = abs(relativeX) < 0.12 ? 5 : 4
                let color: Tone
                if let face {
                    let row = distanceFromTop * 11 / max(1, top - open)
                    color = face.tone(faceColumn, row: faceRow + row)
                } else if distanceFromTop == 0 {
                    color = style.slabs ? paint.rim : paint.light
                } else if distanceFromTop == 1 {
                    color = style.slabs ? paint.mid : paint.shade
                } else if open > 0 && z - open < ringHeight && style.slabs {
                    let angle = atan2((Double(z) + 0.5) / archHeight, relativeX)
                    let wedge = angle * 15 / .pi
                    let joint = wedge - floor(wedge)
                    if z == open { color = paint.ink }
                    else if joint < 0.09 { color = paint.shade }
                    else if Int(wedge) == 7 { color = paint.glint }
                    else if z - open == ringHeight - 1 || joint < 0.23 { color = paint.rim }
                    else { color = Int(wedge).isMultiple(of: 3) ? paint.binding : paint.light }
                } else if style.slabs {
                    let course = z / 5, level = z % 5
                    let register = (u + (course % 2) * 7) % 15
                    if register == 0 || level == 0 { color = paint.shade }
                    else if level == 4 && register < 10 { color = paint.light }
                    else { color = paint.mid }
                } else {
                    let rib = u % 21
                    if z == open { color = paint.ink }
                    else if z == open + 1 { color = paint.mid }
                    else if distanceFromTop == 3 && rib == 4 { color = paint.glint }
                    else if rib == 3 || rib == 4 { color = paint.mid }
                    else if rib == 5 || distanceFromTop == 2 { color = paint.ink }
                    else { color = paint.shade }
                }
                plot(spot(lane, along, Double(z)), color)
            }
        }
        guard var image = Self.image(bytes, width: width, height: height) else { return nil }
        if let palette, let graded = Recolor.grade(palette, image: image) { image = graded }
        let texture = SKTexture(cgImage: image)
        texture.filteringMode = .nearest
        let sprite = SKSpriteNode(texture: texture, size: CGSize(width: CGFloat(width) * unit, height: CGFloat(height) * unit))
        sprite.anchorPoint = .zero
        sprite.position = CGPoint(x: CGFloat(minX) * unit, y: CGFloat(minY) * unit)
        sprite.zPosition = -CGFloat(ys.max() ?? 0) * unit - 1
        return sprite
    }

    /// A steady scatter from 0 to 1 for a pair of numbers.
    private static func noise(_ a: Int, _ b: Int) -> Double {
        var value = UInt32(truncatingIfNeeded: (a &* 73_856_093) ^ (b &* 19_349_663))
        value = (value ^ (value >> 13)) &* 0x5bd1_e995
        value ^= value >> 15
        return Double(value & 0xffff) / 65535
    }

    /// Premultiplied RGBA bytes, top row first, as an image.
    private static func image(_ bytes: [UInt8], width: Int, height: Int) -> CGImage? {
        guard width > 0, height > 0, let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
