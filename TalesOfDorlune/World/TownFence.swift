import SpriteKit

/// A town's fence as one continuous picket fence round its square: the picket art is slanted onto
/// each edge's diagonal so neighbouring pieces join up and turn at the corners, and a stone gate
/// arch stands over every road that runs through it. A city's is a wall of stone instead, round
/// towers at its corners and along it between, none beside a gate (`stone`).
enum TownFence {
    /// Pickets are drawn one picture per cell, this tall (points).
    private static let height: CGFloat = 21
    private static let gateHeight: CGFloat = 51
    /// A city wall's towers stand at most this many cells apart along a straight stretch.
    private static let towerEvery = 8

    /// What it set down that casts shade (`LandStage.placeFence`): a city's towers and every gate.
    struct Placed {
        var towers: [SKSpriteNode] = []
        var gates: [SKSpriteNode] = []
    }

    /// `stone`: a city's wall (art/sprites/city_wall.png and city_tower.png, `tools/city_wall_art.py`)
    /// rather than a village's pickets.
    @discardableResult
    static func place(cells: [GridPoint], map: WorldMap, world: SKNode, art: ArtLibrary, stone: Bool = false) -> Placed {
        var placed = Placed()
        let fence = Set(cells)
        let palette = map.def.theme.palette
        let source = stone ? art.gradedTile("city_wall", palette: palette) : art.sprite("fence").texture.cgImage()
        let height = stone ? BorderArt.wallHeight : Self.height
        guard !fence.isEmpty, let source else { return placed }
        func has(_ dc: Int, _ dr: Int, _ cell: GridPoint) -> Bool { fence.contains(GridPoint(col: cell.col + dc, row: cell.row + dr)) }
        // A wall's stretches along the grid's x axis show their south face, turned from the light (from
        // the upper left, as everything is): a step darker, as a terrace's south wall is.
        let top = stone ? art.gradedTile("city_wall_top", palette: palette) : nil
        // A face-on gate's far fence end standing inside its opening on screen is left out (`openedEnds`), so the
        // wall starts behind its pillar.
        let opened = openedEnds(map: map, drawn: true)
        for piece in pieces(cells: cells.filter { !opened.contains($0) }, picture: source, height: height, shaded: stone ? 0.8 : 1, top: top) {
            let node = SKSpriteNode(texture: piece.texture, size: piece.size)
            node.anchorPoint = piece.anchor
            node.position = map.center(of: piece.cell)
            node.zPosition = -node.position.y
            world.addChild(node)
        }

        // A city wall's towers: at its corners and along each straight stretch between, no two closer than
        // half the stretch they're spread along; none beside a gate.
        if stone, let tower = art.gradedTile("city_tower", palette: palette) {
            let texture = SKTexture(cgImage: tower)
            texture.filteringMode = .nearest
            // Either side of each gate first (always), then the corners, then along the stretches, each of
            // those only where no tower stands within 3 cells: a corner beside a gate stood a second tower
            // right next to the gate's (the user, 2026-11-26: "There shouldn't be two round towers so close
            // to each other").
            var candidates: [(rank: Int, cell: GridPoint)] = []
            for cell in cells.sorted(by: WorldMap.inOrder) {
                let east = has(1, 0, cell) || has(-1, 0, cell), north = has(0, 1, cell) || has(0, -1, cell)
                let ends = [(1, 0), (0, 1), (-1, 0), (0, -1)].filter { has($0.0, $0.1, cell) }.count < 2
                let along = east && !north ? cell.col : !east && north ? cell.row : 0
                if ends { candidates.append((0, cell)) }
                else if east && north { candidates.append((1, cell)) }
                else if along % towerEvery == 0 { candidates.append((2, cell)) }
            }
            // No tower either side of a gate: its arch's posts stand there, the wall running straight into
            // them (the user, 2026-12-04: "with this entrance there does not need to be two wall towers").
            // A gate's ends still keep the other towers 3 cells off.
            var spots: [GridPoint] = [], gateEnds: [GridPoint] = []
            for candidate in candidates.sorted(by: { $0.rank != $1.rank ? $0.rank < $1.rank : WorldMap.inOrder($0.cell, $1.cell) }) {
                let cell = candidate.cell
                if candidate.rank == 0 {
                    gateEnds.append(cell)
                    continue
                }
                guard (spots + gateEnds).allSatisfy({ max(abs($0.col - cell.col), abs($0.row - cell.row)) > 3 }) else { continue }
                spots.append(cell)
            }
            for cell in spots {
                let node = SKSpriteNode(texture: texture, size: BorderArt.towerSize)
                node.anchorPoint = CGPoint(x: 0.5, y: 0.06)
                node.position = map.center(of: cell)
                node.zPosition = -node.position.y + 0.01
                world.addChild(node)
                placed.towers.append(node)
            }
        }

        // Gates: the two ends of each gap where a road runs through, joined by its arch (the town's own).
        let gateArt = map.def.town?.gate ?? "town_gate"
        guard let arch = cropped(art.sprite(gateArt).texture.cgImage()) else { return placed }
        for (from, to) in gaps(cells) {
            let a = map.center(of: from), b = map.center(of: to)
            if let frontal = FrontalGate.parts(gateArt, nearLeft: (a.y <= b.y) == (a.x <= b.x)) {
                let scale = FrontalGate.fit(gateArt, from: from, to: to, a: a, b: b)
                let (back, front) = frontalGate(frontal, from: a, to: b, scale: scale)
                world.addChild(back)
                world.addChild(front)
                placed.gates.append(back)
                continue
            }
            let node = CartoonGate.parts(gateArt, rising: b.y >= a.y).map { cartoonGate($0, from: a, to: b) }
                ?? gate(arch, from: a, to: b, top: depthPiece(gateArt + "_top", art: art), side: depthPiece(gateArt + "_side", art: art))
            world.addChild(node)
            placed.gates.append(node)
        }
        return placed
    }

    /// How tall the pickets of a fence along a road stand (points): a little lower than a town's.
    private static let roadsideHeight: CGFloat = 18

    /// The picket fences and low walls along stretches of a land's roads
    /// (`LandPlanner.planRoadsides`; its rows of props are drawn as its other props are), joined from
    /// cell to cell as a town's fence is, each piece on its cell's middle, up on the ground there.
    /// `put` sets each down (in the piece of the land it stands in).
    static func placeRoadsides(_ lines: [RoadsideLine], map: WorldMap, art: ArtLibrary, put: (SKSpriteNode) -> Void) {
        guard lines.contains(where: { $0.kind != .row }) else { return }
        let pickets = art.picture(of: art.sprite("fence").texture)
        // ChatGPT's drawings (`tools/city_wall_art.py` `PICKED`), else the ones drawn in Swift.
        let palette = map.def.theme.palette
        let stones = art.gradedTile("low_wall", palette: palette) ?? BorderArt.lowWallPicture(palette: palette)
        let capstones = art.gradedTile("low_wall_top", palette: palette) ?? BorderArt.lowWallTop(palette: palette)
        let wallEnd = art.gradedTile("low_wall_end", palette: palette)
        for line in lines where line.kind != .row {
            let wall = line.kind == .wall
            guard let picture = wall ? stones : pickets else { continue }
            // A low wall shows how thick it is: its capstones going back from its top (the user,
            // 2026-11-18: "These little walls are also very thin").
            let made = wall
                ? pieces(cells: line.cells, picture: picture, height: BorderArt.lowWallHeight, top: capstones,
                         topLevel: BorderArt.lowWallHeight, thickness: BorderArt.lowWallThickness, endPicture: wallEnd)
                : pieces(cells: line.cells, picture: picture, height: roadsideHeight)
            for piece in made {
                let node = SKSpriteNode(texture: piece.texture, size: piece.size)
                node.anchorPoint = piece.anchor
                let foot = map.center(of: piece.cell)
                node.position = CGPoint(x: foot.x, y: foot.y + map.height(at: foot))
                node.zPosition = -foot.y
                put(node)
            }
        }
    }

    /// A fence's pieces, one a cell (`cells`), each `picture` (pickets, or a wall's stones) slanted
    /// from the cell's middle to each side it joins the next cell of the fence at, so the pieces
    /// join up and turn at the corners: what each cell shows, and the anchor to stand it on the
    /// cell's middle with. `height`: how tall the picture stands, in points.
    /// `top`: a city wall's walk (`BorderArt.wallTop`), drawn over each stretch at `wallTopLevel`,
    /// going back into the screen (north from a stretch along x, east from one along y).
    /// `topLevel` and `thickness`: how high the top lies (points) and how far back it goes (cells): a
    /// city wall's walk, or a low wall's capstones (`BorderArt.lowWallTop`).
    static func pieces(cells: [GridPoint], picture source: CGImage, height: CGFloat,
                       shaded: CGFloat = 1, top: CGImage? = nil, topLevel: CGFloat = BorderArt.wallTopLevel,
                       thickness: CGFloat = BorderArt.wallThickness,
                       endPicture: CGImage? = nil) -> [(cell: GridPoint, texture: SKTexture, size: CGSize, anchor: CGPoint)] {
        let fence = Set(cells)
        guard !fence.isEmpty, let pickets = cropped(source) else { return [] }
        // `shaded`: how much darker the stretches along x are drawn (their south face, from the light).
        let southern = shaded < 1 ? dimmed(pickets, by: shaded) : pickets
        let southernTop = top.map { shaded < 1 ? dimmed($0, by: shaded) : $0 }
        let tile = WorldMap.tileSize
        let c = CGFloat(0.5).squareRoot()
        // Half a cell along the grid's x axis on screen; along y it's (-dx, dy).
        let east = CGVector(dx: c * tile / 2, dy: c * tile / 4)
        let north = CGVector(dx: -east.dx, dy: east.dy)
        let deep = top == nil ? 0 : thickness
        let lift = CGVector(dx: 0, dy: topLevel)
        // A wall's parapet along the walk's outer edge too, merlons standing up from it (the user,
        // 2026-11-18: "The walls miss the ridge on the outer edge"): the face's own top, what of it
        // stands over the walk, from the top down to the walk's level.
        let crestHeight = top == nil ? 0 : max(0, height - topLevel)
        let crestRows = Int((crestHeight / height * CGFloat(pickets.height)).rounded())
        let crest = crestRows > 0 ? pickets.cropping(to: CGRect(x: 0, y: 0, width: pickets.width, height: crestRows)) : nil
        let southernCrest = crest.map { shaded < 1 ? dimmed($0, by: shaded) : $0 }
        let pad: CGFloat = 2 + (east.dx * deep).rounded(.up)
        let size = CGSize(width: east.dx * 2 + pad * 2, height: east.dy * 2 + height + pad * 2 + (east.dy * deep).rounded(.up))
        let middle = CGPoint(x: size.width / 2, y: east.dy + pad)
        let anchor = CGPoint(x: 0.5, y: middle.y / size.height)

        func has(_ dc: Int, _ dr: Int, _ cell: GridPoint) -> Bool { fence.contains(GridPoint(col: cell.col + dc, row: cell.row + dr)) }
        // A thick wall's end, where it turns its side to you (its west end along x, its south end
        // along y): the stones' own colour a shade darker, from its foot up to its top and back as
        // deep as its top goes (the user, 2026-11-25: "The small walls are missing their side
        // parts, so now it shows a hole").
        let side = top == nil ? nil : averageColour(pickets, shade: 0.78)
        let sideLip = top == nil ? nil : averageColour(pickets, shade: 1.05)
        // `endPicture`: the end drawn (a low wall's, `low_wall_end`), its column 0 at the near edge, standing
        // from the foot back as deep as the top goes, a shade darker where it turns its side to the right.
        func end(at foot: CGPoint, back: CGVector, in context: CGContext) {
            guard deep > 0 else { return }
            if let endPicture {
                draw(back.dx < 0 ? endPicture : dimmed(endPicture, by: 0.88), in: context, from: foot, along: back, part: nil, height: topLevel)
                return
            }
            guard let side, let sideLip else { return }
            let corners = [foot, foot + back, foot + back + lift, foot + lift]
            context.setFillColor(side)
            context.beginPath()
            context.addLines(between: corners)
            context.closePath()
            context.fillPath()
            context.setStrokeColor(sideLip)
            context.setLineWidth(1)
            context.strokeLineSegments(between: [foot + lift + CGVector(dx: 0, dy: -0.5), foot + back + lift + CGVector(dx: 0, dy: -0.5)])
        }
        var textures: [Int: SKTexture] = [:]
        var found: [(cell: GridPoint, texture: SKTexture, size: CGSize, anchor: CGPoint)] = []
        for cell in cells {
            var mask = 0
            if has(1, 0, cell) { mask |= 1 }
            if has(0, 1, cell) { mask |= 2 }
            if has(-1, 0, cell) { mask |= 4 }
            if has(0, -1, cell) { mask |= 8 }
            let alone = mask == 0
            if alone { mask = 5 }
            let key = alone ? -1 : mask
            if textures[key] == nil {
                textures[key] = render(size: size) { context in
                    // Along x the picture runs from the west end to the east end; along y from the
                    // north end to the south end, so it reads left to right on screen. Each half of
                    // the cell shows its half of the picture, so straight runs repeat seamlessly.
                    // The far halves (north, east) first.
                    // A wall's walk first, back from its top, and the parapet along its far edge
                    // standing on it; then its face over them.
                    func walk(_ image: CGImage?, from origin: CGPoint, along: CGVector, back: CGVector, part: Int) {
                        guard let image else { return }
                        drawTop(image, in: context, from: origin + lift, along: along, back: back, part: part)
                        let rim = image === top ? crest : southernCrest
                        if let rim { draw(rim, in: context, from: origin + lift + back, along: along, part: part, height: crestHeight) }
                    }
                    if mask & 2 != 0 {
                        walk(top, from: middle + north, along: north * -2, back: east * deep, part: 0)
                        draw(pickets, in: context, from: middle + north, along: north * -2, part: 0, height: height)
                    }
                    if mask & 1 != 0 {
                        walk(southernTop, from: middle + east * -1, along: east * 2, back: north * deep, part: 1)
                        draw(southern, in: context, from: middle + east * -1, along: east * 2, part: 1, height: height)
                    }
                    if mask & 4 != 0 {
                        walk(southernTop, from: middle + east * -1, along: east * 2, back: north * deep, part: 0)
                        draw(southern, in: context, from: middle + east * -1, along: east * 2, part: 0, height: height)
                    }
                    if mask & 8 != 0 {
                        walk(top, from: middle + north, along: north * -2, back: east * deep, part: 1)
                        draw(pickets, in: context, from: middle + north, along: north * -2, part: 1, height: height)
                    }
                    // Its ends that face you.
                    if alone {
                        end(at: middle + east * -1, back: north * deep, in: context)
                    } else if mask == 1 {
                        end(at: middle, back: north * deep, in: context)
                    } else if mask == 2 {
                        end(at: middle, back: east * deep, in: context)
                    }
                }
            }
            guard let texture = textures[key] else { continue }
            found.append((cell: cell, texture: texture, size: size, anchor: anchor))
        }
        return found
    }

    /// The stone arch over a road through a fence, from `a` to `b` on screen (the west or north
    /// end first), standing on the line between them. `picture`: the arch, cropped (`cropped`).
    /// `top` and `side`: its depth drawn (ChatGPT's, docs/ai-sprite-test/gate-depth): the top seen from above, laid
    /// back from the front's top edge and widened as the front is, and a pillar's side at the end that shows, over the
    /// flat tones (which still fill the pillars' inner sides).
    static func gate(_ picture: CGImage, from a: CGPoint, to b: CGPoint, top: CGImage? = nil, side: CGImage? = nil) -> SKSpriteNode {
        let pad: CGFloat = 2
        let span = CGVector(dx: b.x - a.x, dy: b.y - a.y)
        // Its depth (the user, 2026-11-25: "The gates should also be thicker because now it's too
        // flat"): its pillars and beam go back into the screen `gateThickness` of a cell, at right
        // angles to the line (north from a gate along x, east from one along y), as a city wall's
        // walk does.
        let c = CGFloat(0.5).squareRoot() * WorldMap.tileSize
        let back = CGVector(dx: (span.dy >= 0 ? -c : c) * gateThickness, dy: c / 2 * gateThickness)
        let gateSize = CGSize(width: abs(span.dx) + abs(back.dx) + pad * 2, height: abs(span.dy) + back.dy + gateHeight + pad * 2)
        let left = min(0, span.dx, back.dx, span.dx + back.dx)
        let start = CGPoint(x: pad - left, y: span.dy >= 0 ? pad : gateSize.height - gateHeight - back.dy - pad)
        // As wide as the gap, its pillars and banner as they are (`widened`).
        let arch = widened(picture, to: Int((abs(span.dx) / gateHeight * CGFloat(picture.height)).rounded()))
        // In flat tones of its own colour (copies of its pixels stacked, each one's outline showed as
        // stripes): its tops lit, its ends a shade darker, as a city wall's are.
        let solid = solidParts(arch, of: picture)
        let tops = filled(solid, averageColour(solid, shade: 1.05))
        let sides = filled(solid, averageColour(solid, shade: 0.78))
        let steps = max(1, Int(abs(back.dx).rounded(.up)))
        let texture = render(size: gateSize) { context in
            // Its body: a lit copy a step from the back to the front. Then over the body only
            // (`sourceAtop`), shaded copies as deep down as the tops go back, so the lit band left
            // is its tops and the rest its ends; the arch's face last, over them.
            for step in stride(from: steps, through: 1, by: -1) {
                draw(tops, in: context, from: start + back * (CGFloat(step) / CGFloat(steps)), along: span, part: nil, height: gateHeight)
            }
            context.setBlendMode(.sourceAtop)
            for step in stride(from: steps, through: 1, by: -1) {
                let at = start + back * (CGFloat(step) / CGFloat(steps)) + CGVector(dx: 0, dy: -back.dy)
                draw(sides, in: context, from: at, along: span, part: nil, height: gateHeight)
            }
            context.setBlendMode(.normal)
            if let top {
                let wide = widenedTop(top, to: arch.width)
                drawTop(wide, in: context, from: start + CGVector(dx: 0, dy: gateHeight), along: span, back: back, part: nil)
            }
            if let side {
                // At the end that shows: the west end of a gate along x (its depth going back up the left), the
                // south end of one along y (up the right), turned from the light there, a step darker.
                let end = back.dx < 0 ? start : start + span
                draw(back.dx < 0 ? side : dimmed(side, by: 0.82), in: context, from: end, along: back, part: nil, height: gateHeight)
            }
            draw(arch, in: context, from: start, along: span, part: nil, height: gateHeight)
        }
        let node = SKSpriteNode(texture: texture, size: gateSize)
        node.anchorPoint = CGPoint(x: start.x / gateSize.width, y: start.y / gateSize.height)
        node.position = a
        node.zPosition = -(a.y + b.y) / 2
        // Its line on the ground and its depth, for its shade (`CanopyShade.addGate`).
        node.userData = ["gateSpan": NSValue(cgVector: span), "gateBack": NSValue(cgVector: back)]
        return node
    }

    /// The town gate's arch (`cropped`) widened to `width` pixels without stretching it: its pillars
    /// at either end and its banner in the middle as they are, a beam of the pillars' stones laid
    /// across their tops between them. Stretched across a wide road (a quest's gate across a border
    /// spans six cells) its pillars came out smeared sideways (playtesting 2026-10-16). Narrower
    /// than the picture, it's the picture. Its parts, as shares of the picture's size: each pillar
    /// `pillar` of its width (the banner between them, `hangs` of its height down from the top), and
    /// the beam the stones `stones` across the left pillar's top, `beam` down from the top.
    static func widened(_ picture: CGImage, to width: Int) -> CGImage {
        let w = picture.width, h = picture.height
        guard width > w else { return picture }
        let side = Int((Double(w) * pillar).rounded())
        let top = Int((Double(h) * beam.lowerBound).rounded()), bottom = Int((Double(h) * beam.upperBound).rounded())
        let from = Int((Double(w) * stones.lowerBound).rounded()), to = Int((Double(w) * stones.upperBound).rounded())
        guard side > 0, side * 2 < w, bottom > top, to > from,
              let left = picture.cropping(to: CGRect(x: 0, y: 0, width: side, height: h)),
              let right = picture.cropping(to: CGRect(x: w - side, y: 0, width: side, height: h)),
              let banner = picture.cropping(to: CGRect(x: side, y: 0, width: w - 2 * side, height: Int((Double(h) * hangs).rounded()))),
              let block = picture.cropping(to: CGRect(x: from, y: top, width: to - from, height: bottom - top)),
              let context = CGContext(data: nil, width: width, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return picture }
        context.interpolationQuality = .none
        // Rows run up from the bottom here: a part `y` rows down from the picture's top lies at
        // `h - y - its height`. The beam first, from just inside one pillar to just inside the other.
        context.saveGState()
        context.clip(to: CGRect(x: side - 2, y: 0, width: width - 2 * side + 4, height: h))
        var x = side - 2
        while x < width - side + 2 {
            context.draw(block, in: CGRect(x: x, y: h - bottom, width: block.width, height: block.height))
            x += block.width
        }
        context.restoreGState()
        context.draw(left, in: CGRect(x: 0, y: 0, width: side, height: h))
        context.draw(right, in: CGRect(x: width - side, y: 0, width: side, height: h))
        context.draw(banner, in: CGRect(x: (width - banner.width) / 2, y: h - banner.height, width: banner.width, height: banner.height))
        return context.makeImage() ?? picture
    }

    /// A gate's top piece (70 × 10, `gate`) widened to `width` pixels as the front is (`widened`): its pillars' caps
    /// at either end as they are, the stretch over x 14 to 25 repeated between, and its middle centred.
    private static func widenedTop(_ top: CGImage, to width: Int) -> CGImage {
        let w = top.width, h = top.height
        guard width > w else { return top }
        let side = Int((Double(w) * pillar).rounded())
        let from = Int((Double(w) * stones.lowerBound).rounded()), to = Int((Double(w) * stones.upperBound).rounded())
        guard side > 0, side * 2 < w, to > from,
              let left = top.cropping(to: CGRect(x: 0, y: 0, width: side, height: h)),
              let right = top.cropping(to: CGRect(x: w - side, y: 0, width: side, height: h)),
              let middle = top.cropping(to: CGRect(x: side, y: 0, width: w - 2 * side, height: h)),
              let block = top.cropping(to: CGRect(x: from, y: 0, width: to - from, height: h)),
              let context = CGContext(data: nil, width: width, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return top }
        context.interpolationQuality = .none
        var x = side - 2
        while x < width - side + 2 {
            context.draw(block, in: CGRect(x: x, y: 0, width: block.width, height: h))
            x += block.width
        }
        context.draw(middle, in: CGRect(x: (width - middle.width) / 2, y: 0, width: middle.width, height: h))
        context.draw(left, in: CGRect(x: 0, y: 0, width: side, height: h))
        context.draw(right, in: CGRect(x: width - side, y: 0, width: side, height: h))
        return context.makeImage() ?? top
    }

    /// `image`'s shape filled with one colour.
    private static func filled(_ image: CGImage, _ colour: CGColor) -> CGImage {
        let w = image.width, h = image.height
        guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return image }
        let rect = CGRect(x: 0, y: 0, width: w, height: h)
        context.draw(image, in: rect)
        context.setBlendMode(.sourceIn)
        context.setFillColor(colour)
        context.fill(rect)
        return context.makeImage() ?? image
    }

    /// A gate's depth piece (`gate`), where one's drawn.
    static func depthPiece(_ id: String, art: ArtLibrary) -> CGImage? {
        guard art.asset(id) != nil else { return nil }
        return art.sprite(id).texture.cgImage()
    }

    /// How far a gate goes back into the screen (`gate`), in cells.
    static let gateThickness: CGFloat = 0.35

    /// What of a gate's arch (`widened` from `picture`) has depth (`gate`): its pillars, full height,
    /// and the beam across their tops; not what hangs between them under the beam (a banner, a bell),
    /// which would come out a slab.
    private static func solidParts(_ arch: CGImage, of picture: CGImage) -> CGImage {
        let w = arch.width, h = arch.height
        let side = Int((Double(picture.width) * pillar).rounded())
        let under = Int((Double(picture.height) * beam.upperBound).rounded())
        guard side > 0, side * 2 < w, under < h,
              let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data
        else { return arch }
        context.draw(arch, in: CGRect(x: 0, y: 0, width: w, height: h))
        let pixels = data.bindMemory(to: UInt8.self, capacity: w * h * 4)
        // The bitmap's rows run top to bottom: everything between the pillars below the beam goes.
        for y in under..<h {
            for x in side..<(w - side) {
                for channel in 0..<4 { pixels[(y * w + x) * 4 + channel] = 0 }
            }
        }
        return context.makeImage() ?? arch
    }

    /// The town gate's parts (`widened`), as shares of its cropped picture (70 × 51 pixels).
    private static let pillar = 27.0 / 70
    private static let hangs = 32.0 / 51
    private static let beam = (2.0 / 51)...(12.0 / 51)
    private static let stones = (14.0 / 70)...(26.0 / 70)

    /// One cell's stretch of a railing picture that has a post at each end (`posts`: how far across
    /// the cropped picture their centres sit, 0...1), slanted along the edge it stands on: west to
    /// east (`alongColumns`) or north to south, left to right on screen either way. Its posts land
    /// on the cell's edges, where the next cell's posts land too, so a run reads as one railing.
    /// The anchor is the middle of its foot, to go on the cell's centre.
    static func railing(_ image: CGImage, posts: (CGFloat, CGFloat), height: CGFloat,
                        alongColumns: Bool) -> (texture: SKTexture, size: CGSize, anchor: CGPoint)? {
        guard let picture = cropped(image), posts.1 > posts.0 else { return nil }
        let c = CGFloat(0.5).squareRoot(), tile = WorldMap.tileSize
        // One cell along the edge: east climbs to the right, south drops to the right.
        let cell = CGVector(dx: c * tile, dy: alongColumns ? c * tile / 2 : -c * tile / 2)
        let full = cell * (1 / (posts.1 - posts.0))
        let pad: CGFloat = 2
        let size = CGSize(width: full.dx + pad * 2, height: abs(full.dy) + height + pad * 2)
        let origin = CGPoint(x: pad, y: pad + max(0, -full.dy))
        let texture = render(size: size) { context in
            draw(picture, in: context, from: origin, along: full, part: nil, height: height)
        }
        let middle = origin + full * ((posts.0 + posts.1) / 2)
        return (texture, size, CGPoint(x: middle.x / size.width, y: middle.y / size.height))
    }

    /// `image` slanted along `along` from `origin` (its bottom edge follows the line, its sides
    /// stay upright). `part` 0 or 1 draws only the first or second half of it.
    nonisolated private static func draw(_ image: CGImage, in context: CGContext, from origin: CGPoint, along: CGVector, part: Int?, height: CGFloat) {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        context.saveGState()
        context.concatenate(CGAffineTransform(a: along.dx / w, b: along.dy / w, c: 0, d: height / h, tx: origin.x, ty: origin.y))
        if let part { context.clip(to: CGRect(x: CGFloat(part) * w / 2, y: 0, width: w / 2, height: h)) }
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        context.restoreGState()
    }

    /// `image` laid flat from `origin`: its width along `along`, its height back along `back` (its top
    /// row the far edge), clipped to its half `part`, as `draw` does a face.
    nonisolated private static func drawTop(_ image: CGImage, in context: CGContext, from origin: CGPoint, along: CGVector, back: CGVector, part: Int?) {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        context.saveGState()
        context.concatenate(CGAffineTransform(a: along.dx / w, b: along.dy / w, c: back.dx / h, d: back.dy / h, tx: origin.x, ty: origin.y))
        if let part { context.clip(to: CGRect(x: CGFloat(part) * w / 2, y: 0, width: w / 2, height: h)) }
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        context.restoreGState()
    }

    /// A cartoon gate's flat pieces (art/cartoon/gate, debug `cartoonworld`): its front, a strip of its roof
    /// that tiles along it, and a post's side, each painted for the way the gate runs (lit from the top left
    /// either way), 3 pixels a point, 86 points tall (1.8 × the hero).
    struct CartoonGate {
        let arch: CGImage
        let tile: CGImage
        let side: CGImage
        static let height: CGFloat = 86
        /// The roof's front edge this far under the arch's highest point (the art's own join).
        static let roofDrop: CGFloat = 3
        /// The posts' sides this far in from the arch's ends (past the vines, onto the timber).
        static let sideInset: CGFloat = 5.0 / 3

        static func parts(_ id: String, rising: Bool) -> CartoonGate? {
            guard DebugLaunch.cartoonWorld else { return nil }
            let stem = id + (rising ? "_rising_right" : "_rising_left")
            func load(_ part: String) -> CGImage? {
                Bundle.main.url(forResource: stem + "_" + part, withExtension: "png", subdirectory: "art/cartoon/gate")
                    .flatMap { UIImage(contentsOfFile: $0.path)?.cgImage }
            }
            guard let arch = load("arch").flatMap(cropped), let side = load("side").flatMap(cropped),
                  let tile = load("top_tile").flatMap(cropped) else { return nil }
            return CartoonGate(arch: arch, tile: tile, side: side)
        }
    }

    /// A cartoon gate from `a` to `b` (`CartoonGate`), put together as the art's own diagram does: both
    /// posts' sides back into the screen (the near post's outside, the far post's inside, seen through the
    /// opening), the roof tiled along the top and laid back, the front over them.
    static func cartoonGate(_ parts: CartoonGate, from a: CGPoint, to b: CGPoint) -> SKSpriteNode {
        let pad: CGFloat = 2
        let height = CartoonGate.height
        let span = CGVector(dx: b.x - a.x, dy: b.y - a.y)
        let c = CGFloat(0.5).squareRoot() * WorldMap.tileSize
        let back = CGVector(dx: (span.dy >= 0 ? -c : c) * gateThickness, dy: c / 2 * gateThickness)
        let gateSize = CGSize(width: abs(span.dx) + abs(back.dx) + pad * 2, height: abs(span.dy) + back.dy + height + pad * 2)
        let left = min(0, span.dx, back.dx, span.dx + back.dx)
        let start = CGPoint(x: pad - left, y: span.dy >= 0 ? pad : gateSize.height - height - back.dy - pad)
        // The roof strip as long as the front, its tile repeated along it.
        let roof = tiled(parts.tile, to: parts.arch.width)
        let length = (span.dx * span.dx + span.dy * span.dy).squareRoot()
        let inset = span * (CartoonGate.sideInset / max(1, length))
        let texture = render(size: gateSize, scale: 3, smooth: true) { context in
            draw(parts.side, in: context, from: start + inset, along: back, part: nil, height: height)
            draw(parts.side, in: context, from: start + CGVector(dx: span.dx - inset.dx, dy: span.dy - inset.dy), along: back, part: nil, height: height)
            drawTop(roof, in: context, from: start + CGVector(dx: 0, dy: height - CartoonGate.roofDrop), along: span, back: back, part: nil)
            draw(parts.arch, in: context, from: start, along: span, part: nil, height: height)
        }
        let node = SKSpriteNode(texture: texture, size: gateSize)
        node.anchorPoint = CGPoint(x: start.x / gateSize.width, y: start.y / gateSize.height)
        node.position = a
        node.zPosition = -(a.y + b.y) / 2
        node.userData = ["gateSpan": NSValue(cgVector: span), "gateBack": NSValue(cgVector: back)]
        return node
    }

    /// Each gap in the fence `cells` where a road runs through it: its west or north end and its east or south end.
    nonisolated static func gaps(_ cells: [GridPoint]) -> [(from: GridPoint, to: GridPoint)] {
        let fence = Set(cells)
        var done: Set<GridPoint> = [], found: [(from: GridPoint, to: GridPoint)] = []
        for cell in cells where !done.contains(cell) {
            let links = [(1, 0), (0, 1), (-1, 0), (0, -1)].filter { fence.contains(GridPoint(col: cell.col + $0.0, row: cell.row + $0.1)) }
            guard links.count == 1 else { continue }
            // Look the other way along the fence for the end across the road.
            let step = (-links[0].0, -links[0].1)
            var other: GridPoint?
            for distance in 2...6 {
                let candidate = GridPoint(col: cell.col + step.0 * distance, row: cell.row + step.1 * distance)
                if fence.contains(candidate) { other = candidate; break }
            }
            guard let other else { continue }
            done.insert(cell)
            done.insert(other)
            found.append(step.0 + step.1 * -1 > 0 ? (cell, other) : (other, cell))
        }
        return found
    }

    /// The fence cells a face-on gate's opening stands in front of: its far end (higher on the screen) and any
    /// past it along the fence that lie within the opening's width of the gap's middle. Square to the screen, a
    /// wide opening reaches past a diagonal gap's ends; that wall would stand inside it (Prismhaven's 154-point
    /// opening over a 3-cell gap, 2026-12-11). They aren't walled off, so the whole opening is walkable; `drawn`
    /// also takes the next whose wall would reach into the opening (a piece runs a cell's step along the fence),
    /// which isn't drawn, so the wall starts behind the pillar.
    /// The cells under each face-on gate's pillars' feet, walled off so no one walks through a pillar: a gate
    /// square to the screen over a diagonal fence stands its pillars at the gap's middle's height, between the
    /// fence's ends, which are blocked already (AD2, 2026-12-11: the hero walked through Larkspur's right pillar).
    static func pillarCells(map: WorldMap) -> Set<GridPoint> {
        guard let id = map.def.town?.gate, let pillar = FrontalGate.pillars[id], FrontalGate.isOn(id) else { return [] }
        var cells: Set<GridPoint> = []
        for (from, to) in gaps(map.fenceCells) {
            let a = map.center(of: from), b = map.center(of: to)
            let middle = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            let scale = FrontalGate.fit(id, from: from, to: to, a: a, b: b)
            for side: CGFloat in [-1, 1] {
                let centre = middle.x + side * pillar.x * scale, half = pillar.half * scale
                for x in stride(from: centre - half, through: centre + half, by: 4) {
                    for dy: CGFloat in [-4, 0, 4] { cells.insert(map.cell(at: CGPoint(x: x, y: middle.y + dy))) }
                }
            }
        }
        return cells
    }

    static func openedEnds(map: WorldMap, drawn: Bool = false) -> Set<GridPoint> {
        guard let id = map.def.town?.gate, let opening = FrontalGate.openings[id], FrontalGate.isOn(id) else { return [] }
        let cells = map.fenceCells, fence = Set(cells)
        var opened: Set<GridPoint> = []
        for (from, to) in gaps(cells) {
            let a = map.center(of: from), b = map.center(of: to)
            let middle = (a.x + b.x) / 2
            let opening = opening * FrontalGate.fit(id, from: from, to: to, a: a, b: b)
            let (far, near) = a.y >= b.y ? (from, to) : (to, from)
            let away = GridPoint(col: (far.col - near.col).signum(), row: (far.row - near.row).signum())
            var cell = far
            let reach = drawn ? WorldMap.tileSize * CGFloat(0.5).squareRoot() : 0
            while fence.contains(cell), abs(map.center(of: cell).x - middle) - reach < opening / 2 {
                opened.insert(cell)
                cell = GridPoint(col: cell.col + away.col, row: cell.row + away.row)
            }
        }
        return opened
    }

    /// A town gate drawn face on (art/cartoon/gate/<id>_complete.png and its near pillar's layers, debug
    /// `cartoonworld`): the original picture as drawn, never sheared onto the fence's diagonal (Design's option B,
    /// 2026-12-11), standing square to the screen across the road, its foot on the middle of the gap, the fence's
    /// ends tucked behind its pillars. 3 pixels a point; the canvas's foot anchor (`footRow`) on the road.
    struct FrontalGate {
        let complete: CGImage
        /// The pillar nearer the screen (the fence end lower on it), sorted at its own end's depth.
        let front: CGImage
        /// The rest: the arch and the far pillar, sorted at the gap's middle.
        let back: CGImage
        /// The canvas's foot row from its top (each designer's registration.json `foot_anchor`).
        let footRow: CGFloat
        static let footRows: [String: CGFloat] = ["gate_larkspur": 371, "gate_prismhaven": 514]
        /// Each gate's clear opening between its pillars, in points.
        nonisolated static let openings: [String: CGFloat] = ["gate_larkspur": 64, "gate_prismhaven": 154]
        /// Where no one's name may stand over each gate, in points from its foot's middle: its hanging pendant and
        /// the lintel over it (AD1, 2026-12-11: names under the arch ran over Prismhaven's pendant). A name that
        /// would is lifted clear over the top (`Walker.declutterTags`).
        static let keepOuts: [String: CGRect] = ["gate_prismhaven": CGRect(x: -34, y: 100, width: 68, height: 76)]
        let keepOut: CGRect?

        /// How much bigger than drawn (uniformly, never stretched one way) `id` stands across the gap from `from` to
        /// `to` so its opening clears every walkable lane in the gap: a walker on the outer cells, `walkerWidth` wide,
        /// stays clear of both pillars (AD2, 2026-12-11: Larkspur's 64-point opening was narrower than its gaps'
        /// three and four cells). Never smaller than drawn.
        nonisolated static func fit(_ id: String, from: GridPoint, to: GridPoint, a: CGPoint, b: CGPoint) -> CGFloat {
            guard let opening = openings[id] else { return 1 }
            let steps = max(abs(to.col - from.col), abs(to.row - from.row))
            guard steps >= 2 else { return 1 }
            let lane = abs(a.x - b.x) / CGFloat(steps)
            let needed = CGFloat(steps - 2) * lane + walkerWidth
            return max(1, needed / opening)
        }
        /// Each gate's pillars' feet, in points as drawn: their middles' distance from the foot's middle and half
        /// their width (measured on each `_complete.png`'s bottom rows).
        nonisolated static let pillars: [String: (x: CGFloat, half: CGFloat)] = [
            "gate_larkspur": (x: 50.5, half: 17.5), "gate_prismhaven": (x: 101, half: 23),
        ]
        /// A walker's width at their feet, in points, with a little room either side.
        nonisolated static let walkerWidth: CGFloat = 24

        /// Whether `id` is drawn face on in this launch.
        static func isOn(_ id: String) -> Bool {
            DebugLaunch.cartoonWorld && footRows[id] != nil
                && Bundle.main.url(forResource: id + "_complete", withExtension: "png", subdirectory: "art/cartoon/gate") != nil
        }

        static func parts(_ id: String, nearLeft: Bool) -> FrontalGate? {
            guard DebugLaunch.cartoonWorld else { return nil }
            func load(_ part: String) -> CGImage? {
                Bundle.main.url(forResource: id + "_" + part, withExtension: "png", subdirectory: "art/cartoon/gate")
                    .flatMap { UIImage(contentsOfFile: $0.path)?.cgImage }
            }
            let side = nearLeft ? "near_left" : "near_right"
            guard let footRow = footRows[id], let complete = load("complete"), let front = load(side + "_front"),
                  let back = load(side + "_back") else { return nil }
            return FrontalGate(complete: complete, front: front, back: back, footRow: footRow, keepOut: keepOuts[id])
        }
    }

    /// How far behind the gate line (points up the screen) someone in the opening is still drawn over it.
    static let frontalOpening: CGFloat = 8

    /// A face-on gate across the gap from `a` to `b` (`FrontalGate`): the back layer at the gap's middle's depth,
    /// so whoever's past the gate line is behind its arch, and the near pillar at its fence end's depth, over
    /// that end. Uniform size only (3 pixels a point).
    static func frontalGate(_ parts: FrontalGate, from a: CGPoint, to b: CGPoint, scale: CGFloat = 1) -> (back: SKSpriteNode, front: SKSpriteNode) {
        let middle = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        let near = a.y <= b.y ? a : b
        func sprite(_ picture: CGImage) -> SKSpriteNode {
            let texture = SKTexture(cgImage: picture)
            texture.filteringMode = .linear
            let node = SKSpriteNode(texture: texture, size: CGSize(width: CGFloat(picture.width) / 3 * scale, height: CGFloat(picture.height) / 3 * scale))
            node.anchorPoint = CGPoint(x: 0.5, y: 1 - parts.footRow / CGFloat(picture.height))
            node.position = middle
            return node
        }
        let back = sprite(parts.back)
        // A little behind the gap's middle, so whoever stands in the opening is drawn whole over the lintel's
        // back and the far pillar (Design, 2026-12-11); only past that are they behind the arch.
        back.zPosition = -middle.y - Self.frontalOpening
        back.userData = ["frontalGate": parts.complete]
        if let keepOut = parts.keepOut {
            let scaled = CGRect(x: keepOut.minX * scale, y: keepOut.minY * scale, width: keepOut.width * scale, height: keepOut.height * scale)
            back.userData?["tagKeepOut"] = NSValue(cgRect: scaled)
            Walker.tagKeepOuts.add(back)
        }
        let front = sprite(parts.front)
        front.zPosition = -near.y + 1
        return (back, front)
    }

    /// `tile` repeated side by side to `width` pixels.
    private static func tiled(_ tile: CGImage, to width: Int) -> CGImage {
        let h = tile.height
        guard width > 0, let context = CGContext(data: nil, width: width, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                                 space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return tile }
        context.interpolationQuality = .none
        var x = 0
        while x < width {
            context.draw(tile, in: CGRect(x: x, y: 0, width: tile.width, height: h))
            x += tile.width
        }
        return context.makeImage() ?? tile
    }

    /// A texture `size` points big, drawn at two pixels per point (cartoon art: three, smooth).
    private static func render(size: CGSize, scale: CGFloat = 2, smooth: Bool = false, _ body: (CGContext) -> Void) -> SKTexture {
        guard let context = CGContext(data: nil, width: Int((size.width * scale).rounded(.up)), height: Int((size.height * scale).rounded(.up)),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return SKTexture() }
        context.interpolationQuality = smooth ? .high : .none
        // Hard edges: smoothed, each piece's ends came out half clear and a seam a pixel wide showed
        // between every two (the user, 2026-11-18).
        context.setAllowsAntialiasing(smooth)
        context.setShouldAntialias(smooth)
        context.scaleBy(x: scale, y: scale)
        body(context)
        guard let image = context.makeImage() else { return SKTexture() }
        let texture = SKTexture(cgImage: image)
        texture.filteringMode = smooth ? .linear : .nearest
        return texture
    }

    /// The image with its colour multiplied by `factor` (its alpha as it is).
    /// The average colour of `image`'s opaque pixels, `shade` times as bright (a wall's end, `pieces`).
    nonisolated private static func averageColour(_ image: CGImage, shade: CGFloat) -> CGColor {
        let w = image.width, h = image.height
        var r = 0.0, g = 0.0, b = 0.0, n = 0.0
        if w > 0, h > 0, let pixels = PixelImage.pixels(of: image, width: w, height: h) {
            for i in stride(from: 0, to: pixels.count, by: 4) where pixels[i + 3] > 200 {
                r += Double(pixels[i]); g += Double(pixels[i + 1]); b += Double(pixels[i + 2]); n += 1
            }
        }
        guard n > 0 else { return CGColor(red: 0.4, green: 0.4, blue: 0.42, alpha: 1) }
        func c(_ v: Double) -> CGFloat { min(1, CGFloat(v / n / 255) * shade) }
        return CGColor(red: c(r), green: c(g), blue: c(b), alpha: 1)
    }

    static func dimmed(_ image: CGImage, by factor: CGFloat) -> CGImage {
        let width = image.width, height = image.height
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data
        else { return image }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
        for index in 0..<(width * height) {
            for channel in 0..<3 {
                let at = index * 4 + channel
                pixels[at] = UInt8((CGFloat(pixels[at]) * factor).rounded())
            }
        }
        return context.makeImage() ?? image
    }

    /// The image without its transparent margins.
    static func cropped(_ image: CGImage) -> CGImage? {
        let width = image.width, height = image.height
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data
        else { return image }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
        var minX = width, minY = height, maxX = -1, maxY = -1
        for y in 0..<height {
            for x in 0..<width where pixels[(y * width + x) * 4 + 3] > 8 {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY else { return image }
        // The bitmap's rows run top to bottom, like the image's.
        return image.cropping(to: CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1))
    }
}
