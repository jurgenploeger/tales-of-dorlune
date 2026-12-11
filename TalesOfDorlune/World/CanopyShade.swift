import SpriteKit
import UIKit

/// Shade under the trees, buildings and everything else that stands (the user, 2026-11-14, after a
/// clip of a pixel-art forest whose floor lies in deep shade under the trees, light falling through
/// between them, and its prototype in `tools/canopy_preview.py`: "looks great so we can apply
/// that"; then "every building and other object in the game should also have the shadow"). Each
/// thing's own outline is laid on the ground away from the sun (`Sun`), its top falling farthest,
/// so it's short at midday and long in the evening; all of it is merged into one, so where two
/// shadows overlap it doesn't darken twice, deepest at the foot and fading toward the tip, with a
/// soft, blurred edge (in hard steps it was too stark, playtesting 2026-11-14) and soft flecks of
/// light where the leaves part. It multiplies the ground, as the night's shade does
/// (`Sky`): an opaque picture, white where there's no shade, so its texture still shows, a little
/// cool (`CanopyPainter.lean`, the same in every land: leaning toward each palette's own shadow
/// colour turned a desert's sand red, playtesting 2026-11-14). It stops at a town's wall: it doesn't
/// fall on past it. Walkers and scenery stand over it in their own colours.
///
/// Drawn one of `LandStage`'s chunks at a time, a pixel a point, while the chunk is shown, and again
/// once the sun has moved on far enough to show. The pixels are worked out off the main thread
/// (`CanopyPainter.render`, from a copy of what reaches the chunk), so the game doesn't stall while
/// they're drawn (worked out on it, the game went slow, playtesting 2026-11-14); only the finished
/// picture is put in on the main thread. Each chunk's picture covers its own square and no more,
/// from every caster near enough to reach it, so the chunks meet without a seam. Only on flat
/// ground: on a hill or the sunk shore a prop keeps its round shadow (`Lighting.Shadow`), sorted
/// with the strips it lies over. `tools/canopy_preview.py` mirrors it; keep the two in step.
final class CanopyShade {
    /// The chunks' size in points (`LandStage.chunkSize`).
    private let size: CGFloat
    /// The layer of `LandStage`'s chunk at a point where the ground's shadows lie.
    private let layer: (CGPoint) -> SKNode
    /// Its town's wall cells, which the shade stops at, and the map they're in.
    private let walls: Set<GridPoint>
    private let map: WorldMap
    private var casters: [GridPoint: [CanopyPainter.Caster]] = [:]
    private var outlines: [Outline: (slices: [CanopyPainter.Slice], lift: CGFloat)] = [:]
    private var nodes: [GridPoint: SKSpriteNode] = [:]
    /// The chunks any caster's shade could reach, those to draw again, and those being drawn now.
    private var reached: Set<GridPoint> = []
    private var stale: Set<GridPoint> = []
    private var drawing: Set<GridPoint> = []
    /// Counts each move of the sun: a picture drawn for an earlier one is drawn again.
    private var generation = 0
    /// The chunks in the scene now (`show(low:high:)`).
    private var shown: (low: GridPoint, high: GridPoint)?
    /// Where the shade falls per point of height (right and up on screen), and how strong it is,
    /// as drawn.
    private var fall: CGVector
    private var strength: Double
    /// How many chunks round a caster its shade can reach: a tall building's 2.2 heights.
    private static let reachChunks = 2
    /// Pictures being worked out at once, at most.
    private static let parallel = 2
    /// Things shorter than this (points) cast none: a flower's would be a speck.
    private static let shortest: CGFloat = 12

    /// A texture anchored at a height: its outline's slices are the same at any size, in its widths
    /// and heights.
    private struct Outline: Hashable {
        let texture: ObjectIdentifier
        let anchor: CGFloat
    }

    init(size: CGFloat, walls: Set<GridPoint>, map: WorldMap, layer: @escaping (CGPoint) -> SKNode) {
        self.size = size
        self.walls = walls
        self.map = map
        self.layer = layer
        let noon = CanopyShade.falling(from: .noon)
        fall = noon.fall
        strength = noon.strength
    }

    /// Where shade falls from `sun`, per point of height above the ground, on screen, and how strong.
    static func falling(from sun: Sun) -> (fall: CGVector, strength: Double) {
        let reach = CanopyPainter.reach, longest = CanopyPainter.longest
        let k = reach / 0.866 / max(sun.z, 0.05)
        var dx = 0.70710678 * (sun.y - sun.x) * k
        var dy = 0.35355339 * (-sun.x - sun.y) * k
        let length = (dx * dx + dy * dy).squareRoot()
        if length > longest {
            dx *= longest / length
            dy *= longest / length
        }
        return (CGVector(dx: CGFloat(dx), dy: CGFloat(dy)), sun.strength)
    }

    /// `node` casts shade from now on, its outline that of `picture` (its texture's).
    /// `throughWalls`: something standing in a town's wall itself (its gate), whose shade the wall
    /// mustn't cut off at its own foot (`reachBeforeWall`).
    /// `thin`: as thin as a gate's arch (`Caster.thin`).
    /// `flatBase`: drawn on a base that lies flat on the ground, a palm in its pond (`flatBases`,
    /// `CanopyPainter.pool`).
    func add(_ node: SKSpriteNode, picture: CGImage, walls: Bool = false, throughWalls: Bool = false, thin: Bool = false,
             flatBase: Bool = false) {
        guard let texture = node.texture, node.size.height >= Self.shortest else { return }
        let outline = Outline(texture: ObjectIdentifier(texture), anchor: node.anchorPoint.y)
        let unit = outlines[outline] ?? CanopyPainter.slices(of: picture, anchor: node.anchorPoint, flatBase: flatBase)
        outlines[outline] = unit
        guard !unit.slices.isEmpty else { return }
        let w = node.size.width, h = node.size.height
        let slices = unit.slices.map { CanopyPainter.Slice(dx: $0.dx * w, up: $0.up * h, half: $0.half * w) }
        // From where it stands up: the middle of a base of its own (`CanopyPainter.base`).
        let foot = CGPoint(x: node.position.x, y: node.position.y + unit.lift * h)
        let caster = CanopyPainter.Caster(foot: foot, slices: slices, walls: walls, throughWalls: throughWalls, thin: thin)
        let home = key(at: node.position)
        casters[home, default: []].append(caster)
        for dc in -Self.reachChunks...Self.reachChunks {
            for dr in -Self.reachChunks...Self.reachChunks {
                let spot = GridPoint(col: home.col + dc, row: home.row + dr)
                reached.insert(spot)
                stale.insert(spot)
            }
        }
    }

    /// A gate across a road (`TownFence.gate`), standing on the diagonal line from its anchor `span`
    /// along, its depth `back` behind it: its shade cast column by column, each from its own foot on
    /// that line (or, past the front's ends, on the back's), each pixel as high as it stands above
    /// it. One foot for the whole picture read the ground's rise along the line as height, so one
    /// pillar's shade floated off its foot or was lost (the user's screenshot, 2026-12-03, Larkspur's
    /// gate). The opening stays empty, so the lintel's shade falls through it onto the road.
    func addGate(_ node: SKSpriteNode, picture: CGImage, span: CGVector, back: CGVector) {
        let slices = CanopyPainter.gateSlices(of: picture, size: node.size, anchor: node.anchorPoint, span: span, back: back)
        guard !slices.isEmpty else { return }
        let caster = CanopyPainter.Caster(foot: node.position, slices: slices, walls: true, throughWalls: true, thin: true)
        let home = key(at: node.position)
        casters[home, default: []].append(caster)
        for dc in -Self.reachChunks...Self.reachChunks {
            for dr in -Self.reachChunks...Self.reachChunks {
                let spot = GridPoint(col: home.col + dc, row: home.row + dr)
                reached.insert(spot)
                stale.insert(spot)
            }
        }
    }

    /// Sprites drawn on a base that lies flat on the ground: only what stands on it casts shade, not
    /// the base (`CanopyPainter.pool`). Named one by one: found by their outline alone, the wide bases
    /// of spires, tents and lamps' plinths, which stand, were taken for flat too.
    static let flatBases: Set<String> = ["oasis_palm"]

    /// A rock or boulder, by its art's name: solid to the ground, it casts its shade as a building does,
    /// a block set back from its front (`Caster.walls`), not as a crown's rounds about its foot, which
    /// laid shade out in front of it (the user, 2026-11-25: "The shadow on this boulder or rocks is
    /// not correct", Snow White Forest's `rock_formation_large`). Not what's in the water (its own
    /// round, `LandStage`) or a rocking horse.
    static func isRock(_ id: String) -> Bool {
        guard !id.hasPrefix("water_rock"), !id.contains("rocking") else { return false }
        return id.contains("boulder") || id.contains("rock_formation") || id == "rock" || id.hasSuffix("_rock")
    }

    /// A raised terrace casts shade as a block `height` points tall (`LandStage.placePlateaus`): a round
    /// as wide as a cell (`half` its half width on screen) from each cell's middle at every few points up,
    /// so together they lay its outline on the ground away from the sun, its shade as long as its
    /// height. What falls under the terrace itself is hidden by its top.
    /// `throughWalls`: the town's wall itself (`LandStage.placeFence`), laid as rounds along its line,
    /// its shade not cut off by the wall it is.
    func addBlock(feet: [CGPoint], height: CGFloat, half: CGFloat, throughWalls: Bool = false) {
        guard height >= Self.shortest else { return }
        let slices = stride(from: CGFloat(0), through: height, by: 3).map { CanopyPainter.Slice(dx: 0, up: $0, half: half) }
        for foot in feet {
            let home = key(at: foot)
            casters[home, default: []].append(CanopyPainter.Caster(foot: foot, slices: slices, throughWalls: throughWalls))
            for dc in -Self.reachChunks...Self.reachChunks {
                for dr in -Self.reachChunks...Self.reachChunks {
                    let spot = GridPoint(col: home.col + dc, row: home.row + dr)
                    reached.insert(spot)
                    stale.insert(spot)
                }
            }
        }
    }

    /// In the cartoon world the shade is soft, not in the pixel art's hard steps: blurred, its depth
    /// kept as worked out and filtered smoothly (the designer, 2026-12-10: stepped blotches on the cartoon water).
    static let smooth = DebugLaunch.cartoonWorld

    /// Switched off in Settings → Developer: what's drawn hides, and nothing new is drawn (`LandStage.update`).
    private(set) var isOff = false

    /// Hides or shows every chunk's shade as Settings → Developer switches it.
    func setOff(_ off: Bool) {
        guard off != isOff else { return }
        isOff = off
        for node in nodes.values where node.texture != nil { node.isHidden = off }
    }

    /// Lays the shade away from `sun` from now on: drawn again once it has moved far enough to show
    /// (the tip of a tall tree's shade a few points).
    func follow(_ sun: Sun) {
        let next = CanopyShade.falling(from: sun)
        guard abs(next.fall.dx - fall.dx) + abs(next.fall.dy - fall.dy) > 0.03 || next.strength != strength else { return }
        fall = next.fall
        strength = next.strength
        generation += 1
        stale.formUnion(reached)
    }

    /// The chunks from `low` to `high` are in the scene. Those more than a chunk outside let their
    /// pictures go, to be drawn again when they're back; those just past the edge keep theirs, so
    /// walking to and fro doesn't draw them over and over.
    func show(low: GridPoint, high: GridPoint) {
        shown = (low, high)
        for (spot, node) in nodes where node.texture != nil {
            let near = spot.col >= low.col - 1 && spot.col <= high.col + 1 && spot.row >= low.row - 1 && spot.row <= high.row + 1
            guard !near else { continue }
            node.texture = nil
            node.isHidden = true
            stale.insert(spot)
        }
    }

    /// Starts working out shown chunks whose shade is out of date, a couple at a time, off the main
    /// thread. Call once a frame.
    func draw() {
        guard !stale.isEmpty, shown != nil, drawing.count < Self.parallel else { return }
        let due = stale.filter { isShown($0) && !drawing.contains($0) }.prefix(Self.parallel - drawing.count)
        for spot in due {
            stale.remove(spot)
            drawing.insert(spot)
            let job = CanopyPainter.Job(left: CGFloat(spot.col) * size, bottom: CGFloat(spot.row) * size, side: Int(size),
                                        fall: fall, strength: strength, casters: reaching(spot),
                                        walls: walls, map: walls.isEmpty ? nil : map, smooth: Self.smooth)
            let drawnFor = generation
            Task.detached(priority: .utility) { [weak self] in
                let pixels = CanopyPainter.render(job)
                await self?.finish(spot, pixels: pixels, generation: drawnFor)
            }
        }
    }

    /// Every caster whose shade could reach the chunk at `spot` (worked out on the main thread, as
    /// cheap as a box round each shade can make it).
    private func reaching(_ spot: GridPoint) -> [CanopyPainter.Caster] {
        let left = CGFloat(spot.col) * size, bottom = CGFloat(spot.row) * size
        let margin = CGFloat(CanopyPainter.margin) + 1
        var found: [CanopyPainter.Caster] = []
        for dc in -Self.reachChunks...Self.reachChunks {
            for dr in -Self.reachChunks...Self.reachChunks {
                guard let near = casters[GridPoint(col: spot.col + dc, row: spot.row + dr)] else { continue }
                for caster in near {
                    let tip = CGPoint(x: caster.foot.x + fall.dx * caster.tallest, y: caster.foot.y + fall.dy * caster.tallest)
                    let reach = caster.widest + margin
                    guard max(caster.foot.x, tip.x) + reach >= left, min(caster.foot.x, tip.x) - reach <= left + size,
                          max(caster.foot.y, tip.y) + reach >= bottom, min(caster.foot.y, tip.y) - reach <= bottom + size else { continue }
                    found.append(caster)
                }
            }
        }
        return found
    }

    /// A chunk's picture is worked out: put in, unless the sun has moved on since (then it's drawn again).
    private func finish(_ spot: GridPoint, pixels: [UInt8]?, generation drawnFor: Int) {
        drawing.remove(spot)
        guard drawnFor == generation else {
            stale.insert(spot)
            return
        }
        guard let pixels else {
            nodes[spot]?.removeFromParent()
            nodes[spot] = nil
            return
        }
        let side = Int(size)
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let image = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { return }
        let texture = SKTexture(cgImage: image)
        texture.filteringMode = Self.smooth ? .linear : .nearest
        let node: SKSpriteNode
        if let known = nodes[spot] {
            node = known
        } else {
            node = SKSpriteNode(texture: nil, size: CGSize(width: size, height: size))
            // Multiplied over the ground, as the night's shade is (`Sky`): white leaves it as it is.
            node.blendMode = .multiply
            node.position = CGPoint(x: (CGFloat(spot.col) + 0.5) * size, y: (CGFloat(spot.row) + 0.5) * size)
            // Where the round shadows on flat ground lay: over the ground, under everything that stands.
            node.zPosition = -99_300
            layer(node.position).addChild(node)
            nodes[spot] = node
        }
        node.texture = texture
        node.size = CGSize(width: size, height: size)
        node.isHidden = isOff
    }

    private func isShown(_ spot: GridPoint) -> Bool {
        guard let shown else { return false }
        return spot.col >= shown.low.col && spot.col <= shown.high.col && spot.row >= shown.low.row && spot.row <= shown.high.row
    }

    private func key(at point: CGPoint) -> GridPoint {
        GridPoint(col: Int((point.x / size).rounded(.down)), row: Int((point.y / size).rounded(.down)))
    }
}

/// The shade's drawing (`CanopyShade`), on any thread: only values in and pixels out.
nonisolated enum CanopyPainter {
    /// Half how deep a gate's shade lies up the screen: the gate goes back `TownFence.gateThickness` (0.35) of a
    /// cell at right angles to its line, `c / 2` of it up the screen (`TownFence.gate`), and its shade lies as deep.
    /// Two points, from before gates had depth, read as a sliver (the user, 2026-12-02: "too thin"). Keep in step.
    static let gateDepth = CGFloat(0.5).squareRoot() * WorldMap.tileSize / 2 * 0.35 / 2 + 1.5
    /// How far the ground is pulled into shade at its darkest, by an object's foot (playtesting
    /// 2026-11-14: in hard steps, a core and a one-pixel rim, it was too stark).
    static let core = 0.62
    /// How much lighter it is at the far end, the tip of the shade, than at the foot: it fades along it.
    static let tipFade: Float = 0.65
    /// How much of the shade a fleck of light where the leaves part leaves.
    static let fleckShade: Float = 0.3
    /// How long the shade is next to real geometry (real shadows read far too long at midday), and
    /// the longest it gets, in heights of what casts it (the low evening sun).
    static let reach = 0.55
    static let longest = 2.2
    /// The flecks of light: blobs of value noise about this many points across, where it's over
    /// `fleckCut` (about 3.5% of it), only well inside the shade.
    static let fleckCell = 9.0
    static let fleckCut = 0.875
    /// What a shaded pixel multiplies the ground by, at full shade, per channel: darker, a little cool.
    static let lean = (r: 0.42, g: 0.5, b: 0.72)
    /// A border round each chunk's picture worked out but not shown, so its rim and flecks meet the
    /// next chunk's.
    static let margin = 8

    /// A run of one row of an outline: how far right of the foot its middle is, how high above the
    /// foot, and half its width: in points, or in the texture's widths and heights in an outline.
    struct Slice: Sendable {
        let dx: CGFloat
        let up: CGFloat
        let half: CGFloat
        /// How far up the screen from the caster's foot the ground under this slice is: a gate's
        /// columns each stand on their own spot of its diagonal line (`gateSlices`); 0 for the rest.
        var ground: CGFloat = 0
    }

    /// Something that casts shade: where its foot is, its outline's slices in points, and how tall
    /// and how far its outline reaches out from the foot.
    struct Caster: Sendable {
        let foot: CGPoint
        let slices: [Slice]
        /// A building: each run of its outline its cross-section at that height, a round set back from
        /// its front by its depth. As rounds about its foot, a building's widest rows (its base's) laid
        /// a round shade out past the front of its base (playtesting 2026-11-16: "the weird round
        /// shadow in the front"); as thin bands, its shade at midday was a sliver (2026-11-18).
        let walls: Bool
        /// Standing in the town's wall (the wall, its gates, its towers): its shade isn't cut off there.
        let throughWalls: Bool
        /// Thin as a gate's arch: each run laid as a band as deep as the gate (`gateDepth`), set back from its
        /// front as a building's are, not a round as deep as it's wide.
        let thin: Bool
        let tallest: CGFloat
        let widest: CGFloat

        init(foot: CGPoint, slices: [Slice], walls: Bool = false, throughWalls: Bool = false, thin: Bool = false) {
            self.foot = foot
            self.slices = slices
            self.walls = walls
            self.throughWalls = throughWalls
            self.thin = thin
            tallest = slices.map(\.up).max() ?? 0
            widest = slices.map { abs($0.dx) + $0.half }.max() ?? 0
        }
    }

    /// One chunk's picture to work out: its bottom left corner in the land's points, its side in
    /// pixels, the sun's fall and strength, what reaches it, and the town's wall in `map`, if any.
    struct Job: Sendable {
        let left: CGFloat
        let bottom: CGFloat
        let side: Int
        let fall: CGVector
        let strength: Double
        let casters: [Caster]
        let walls: Set<GridPoint>
        let map: WorldMap?
        /// Soft (the cartoon world): blurred and unstepped, no flecks.
        var smooth = false
    }

    /// The chunk's picture, RGBA a pixel a point from its top left, or nil where no shade falls on it.
    static func render(_ job: Job) -> [UInt8]? {
        let side = job.side, m = margin, full = side + 2 * m
        // The picture's top left corner, in the land's points (y up), and each pixel a point.
        let left = job.left - CGFloat(m)
        let top = job.bottom + CGFloat(side + m)
        // How deep the shade lies at each pixel, 0 to 1: the deepest of any shade falling there, so
        // two overlapping don't darken twice.
        var mask = [Float](repeating: 0, count: full * full)
        var any = false
        for caster in job.casters {
            let stop = caster.throughWalls ? .greatestFiniteMagnitude : reachBeforeWall(caster, job: job)
            let tallest = max(1, caster.tallest)
            for slice in caster.slices where slice.up <= stop {
                // Each run of the outline is a slice of a round crown: its shade a round on the
                // ground (an ellipse half as tall as it's wide, as `WorldMap.project` draws it),
                // moved along the ground by the slice's height above the foot, and lighter the
                // higher the slice, so the shade fades toward its tip.
                let cx = caster.foot.x + slice.dx + job.fall.dx * slice.up - left
                // A gate's arch: each run a band as deep as the gate goes back into the screen (`Caster.thin`).
                let ry = caster.thin ? min(gateDepth, max(0.5, slice.half / 2)) : max(0.5, slice.half / 2)
                // A building is a block: each slice its cross-section, a round as deep as it is wide,
                // set back from its front so none lies out in front of its base (as rounds about its
                // foot, one did, playtesting 2026-11-16; as thin bands, it cast only slivers at midday,
                // the user, 2026-11-18).
                let cy = top - (caster.foot.y + slice.ground + job.fall.dy * slice.up) - (caster.walls ? ry : 0)
                let depth = 1 - tipFade * Float(min(1, slice.up / tallest))
                if fill(&mask, side: full, cx: cx, cy: cy, rx: slice.half, ry: ry, depth: depth) { any = true }
            }
        }
        guard any else { return nil }
        if job.smooth {
            blur(&mask, side: full, radius: 3)
            blur(&mask, side: full, radius: 3)
        }
        // Flecks of light where the leaves part: only well inside the shade, so a fleck never
        // opens onto its edge.
        for y in 3..<(full - 3) where !job.smooth {
            for x in 4..<(full - 4) where mask[y * full + x] > 0 {
                guard mask[y * full + x - 4] > 0, mask[y * full + x + 4] > 0, mask[(y - 3) * full + x] > 0, mask[(y + 3) * full + x] > 0
                else { continue }
                if noise(Double(left) + Double(x) + 0.5, Double(top) - Double(y) - 0.5) > fleckCut { mask[y * full + x] *= fleckShade }
            }
        }
        var pixels = [UInt8](repeating: 255, count: side * side * 4)
        let power = job.strength
        for y in 0..<side {
            for x in 0..<side {
                let raw = mask[(y + m) * full + x + m]
                let depth = job.smooth ? (raw < 0.01 ? 0 : raw * 0.88) : PixelShadow.depth(raw)
                guard depth > 0 else { continue }
                let a = Double(depth) * core * power, o = (y * side + x) * 4
                pixels[o] = UInt8((255 * (1 - a * (1 - lean.r))).rounded())
                pixels[o + 1] = UInt8((255 * (1 - a * (1 - lean.g))).rounded())
                pixels[o + 2] = UInt8((255 * (1 - a * (1 - lean.b))).rounded())
            }
        }
        return pixels
    }

    /// How high up `caster` its shade can come from before it would fall past the town's wall: the
    /// shade is followed from its foot away from the sun, a few points at a time, to the first point
    /// in a wall. Unlimited where the land has no wall.
    private static func reachBeforeWall(_ caster: Caster, job: Job) -> CGFloat {
        guard let map = job.map else { return .greatestFiniteMagnitude }
        let length = (job.fall.dx * job.fall.dx + job.fall.dy * job.fall.dy).squareRoot()
        guard length > 0.01 else { return .greatestFiniteMagnitude }
        let reach = caster.tallest * length, step: CGFloat = 4
        var along: CGFloat = step
        while along <= reach {
            let point = CGPoint(x: caster.foot.x + job.fall.dx / length * along, y: caster.foot.y + job.fall.dy / length * along)
            if job.walls.contains(map.cell(at: point)) { return along / length }
            along += step
        }
        return .greatestFiniteMagnitude
    }

    /// Fills an ellipse into `mask` (`side` pixels square, row 0 at the top) to `depth` where it's
    /// shallower: its middle at (`cx`, `cy`) in pixels from the top left, `rx` and `ry` its half
    /// width and height. Whether it touched the mask at all.
    private static func fill(_ mask: inout [Float], side: Int, cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat, depth: Float) -> Bool {
        let extent = CGFloat(side)
        guard cx + rx >= 0, cx - rx <= extent, cy + ry >= 0, cy - ry <= extent else { return false }
        let first = max(0, Int((cy - ry - 0.5).rounded(.up))), last = min(side - 1, Int((cy + ry - 0.5).rounded(.down)))
        guard first <= last else { return false }
        var touched = false
        for row in first...last {
            let dy = (CGFloat(row) + 0.5 - cy) / ry
            let left = 1 - dy * dy
            guard left >= 0 else { continue }
            let half = rx * left.squareRoot()
            let from = max(0, Int((cx - half - 0.5).rounded(.up))), to = min(side - 1, Int((cx + half - 0.5).rounded(.down)))
            guard from <= to else { continue }
            for x in from...to where mask[row * side + x] < depth { mask[row * side + x] = depth }
            touched = true
        }
        return touched
    }

    /// A box blur of `radius` pixels across and then down, in place (twice is near a Gaussian). The
    /// margin round the chunk (`margin`, 5) keeps its edge meeting the next chunk's.
    private static func blur(_ mask: inout [Float], side: Int, radius: Int) {
        var line = [Float](repeating: 0, count: side)
        let width = Float(2 * radius + 1)
        for pass in 0..<2 {
            for a in 0..<side {
                var sum: Float = 0
                func at(_ b: Int) -> Float {
                    let c = min(side - 1, max(0, b))
                    return pass == 0 ? mask[a * side + c] : mask[c * side + a]
                }
                for b in -radius...radius { sum += at(b) }
                for b in 0..<side {
                    line[b] = sum / width
                    sum += at(b + radius + 1) - at(b - radius)
                }
                for b in 0..<side {
                    if pass == 0 { mask[a * side + b] = line[b] } else { mask[b * side + a] = line[b] }
                }
            }
        }
    }

    /// Smooth value noise over the land's points, about `fleckCell` across, 0...1, the same on
    /// either side of a chunk's border.
    private static func noise(_ x: Double, _ y: Double) -> Double {
        let fx = x / fleckCell, fy = y / fleckCell
        let ix = fx.rounded(.down), iy = fy.rounded(.down)
        var tx = fx - ix, ty = fy - iy
        tx = tx * tx * (3 - 2 * tx)
        ty = ty * ty * (3 - 2 * ty)
        let i = Int(ix), j = Int(iy)
        let a = lattice(i, j), b = lattice(i + 1, j), c = lattice(i, j + 1), d = lattice(i + 1, j + 1)
        let low = a + (b - a) * tx, high = c + (d - c) * tx
        return low + (high - low) * ty
    }

    /// A value 0..<1 for each corner of the noise's grid, from a hash of where it is.
    private static func lattice(_ i: Int, _ j: Int) -> Double {
        var h = (UInt64(bitPattern: Int64(i)) &* 0x9E37_79B9_7F4A_7C15) ^ (UInt64(bitPattern: Int64(j)) &* 0xC2B2_AE3D_27D4_EB4F)
        h ^= h >> 33
        h = h &* 0xFF51_AFD7_ED55_8CCD
        h ^= h >> 33
        return Double(h >> 11) / Double(UInt64(1) << 53)
    }

    /// A base of its own lies in the bottom this much of a picture's height, and what stands on it is
    /// narrower than this much of its width (`base`).
    static let baseBand = 0.35
    static let baseNarrows = 0.85

    /// The row (from the top) a picture stands up from: a sprite drawn on a base of its own (a
    /// house's grass skirt, a plinth, a tree's roots) has its widest row near its foot, the middle of
    /// that flat base; the rows under it are ground in front of it, not something standing, and cast
    /// none (as walls they laid shade out in front of the house, playtesting 2026-11-16). Its lowest
    /// row where it has no such base. `widths`: how many solid pixels each row has, from the top.
    static func base(_ widths: [Int]) -> Int? {
        guard let top = widths.firstIndex(where: { $0 > 0 }), let foot = widths.lastIndex(where: { $0 > 0 }) else { return nil }
        let band = Int(Double(foot - top + 1) * baseBand)
        guard band >= 8 else { return foot }
        // From the foot up.
        let low = (0...band).map { widths[foot - $0] }
        let widest = low.max() ?? 0
        guard Double(low[band]) < baseNarrows * Double(widest) else { return foot }
        let near = low.indices.filter { Double(low[$0]) >= 0.97 * Double(widest) }
        let lift = Int((Double(near.reduce(0, +)) / Double(max(1, near.count))).rounded())
        guard lift >= 3, lift <= band - 3 else { return foot }
        return foot - lift
    }

    /// A flat base wider than the base band (`base`) and narrowing to a neck above it: a palm in its
    /// pond (`oasis_palm`; only for `CanopyShade.flatBases`). Looked for in the bottom `poolBand` of the picture: its
    /// widest row there, and above it a row under `poolNeck` of that wide, with what stands over it.
    static let poolBand = 0.6
    static let poolNeck = 0.35

    /// The row (from the top) a picture on a wide flat base stands up from, the middle of the base's
    /// widest rows, and the neck's row and its columns: the base's rows from the neck down cast only
    /// what's in line with the neck (the trunk), the rest of it lying flat on the ground (the user,
    /// 2026-11-20: "It's strange how much shadow the round part below the palm tree casts"). Nil
    /// where there's no such base. `widths` from the top; `solid(row, column)`.
    static func pool(_ widths: [Int], width: Int, solid: (Int, Int) -> Bool) -> (standing: Int, neck: Int, columns: ClosedRange<Int>)? {
        guard let top = widths.firstIndex(where: { $0 > 0 }), let foot = widths.lastIndex(where: { $0 > 0 }) else { return nil }
        let start = foot - Int(Double(foot - top + 1) * poolBand)
        guard start > top, foot - start >= 8 else { return nil }
        let widest = (start...foot).max { widths[$0] < widths[$1] } ?? foot
        let wide = widths[widest]
        guard Double(wide) >= 0.6 * Double(widths.max() ?? 0) else { return nil }
        // The neck: the narrowest row above the widest, under `poolNeck` of it, with more standing over it.
        let neck = (start..<widest).min { widths[$0] < widths[$1] } ?? widest
        guard neck < widest, widths[neck] > 0, Double(widths[neck]) < poolNeck * Double(wide), neck - top >= 6 else { return nil }
        let near = (neck...foot).filter { Double(widths[$0]) >= 0.97 * Double(wide) }
        guard !near.isEmpty else { return nil }
        let standing = Int((Double(near.reduce(0, +)) / Double(near.count)).rounded())
        let columns = (0..<width).filter { solid(neck, $0) }
        guard let left = columns.first, let right = columns.last else { return nil }
        return (standing, neck, max(0, left - 1)...min(width - 1, right + 1))
    }

    /// A gate's outline (`CanopyShade.addGate`) as columns two points wide, in points from its anchor:
    /// each opaque run of a column a slice every two points up, its height above the gate's ground
    /// line under that column (the front's from the anchor `span` along, past its ends the back's,
    /// `back` behind it), and that ground's rise in `ground`.
    static func gateSlices(of picture: CGImage, size: CGSize, anchor: CGPoint, span: CGVector, back: CGVector) -> [Slice] {
        let w = picture.width, h = picture.height
        guard w > 0, h > 0, size.width > 0, size.height > 0, abs(span.dx) > 0.5 else { return [] }
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(picture, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return [] }
        let sx = size.width / CGFloat(w), sy = size.height / CGFloat(h)
        let ax = anchor.x * size.width, ay = anchor.y * size.height
        let slope = span.dy / span.dx
        let front = min(0, span.dx)...max(0, span.dx)
        let behind = min(back.dx, back.dx + span.dx)...max(back.dx, back.dx + span.dx)
        /// The ground under a point `x` across from the anchor, up the screen from it.
        func ground(_ x: CGFloat) -> CGFloat {
            if front.contains(x) { return x * slope }
            let t = min(max(x, behind.lowerBound), behind.upperBound)
            return back.dy + (t - back.dx) * slope
        }
        var slices: [Slice] = []
        let band = max(1, Int((2 / sx).rounded()))
        var col = 0
        while col < w {
            let cols = col..<min(w, col + band)
            let x = (CGFloat(cols.lowerBound + cols.upperBound) / 2) * sx - ax
            let base = ground(x)
            let half = CGFloat(cols.count) * sx / 2 + 0.5
            // Row 0 is the picture's top; every other point up the column, where it's solid.
            let step = max(1, Int((2 / sy).rounded()))
            var row = 0
            while row < h {
                let solid = cols.contains { pixels[(row * w + $0) * 4 + 3] > 127 }
                if solid {
                    let y = (CGFloat(h - row) - 0.5) * sy - ay
                    let up = y - base
                    if up >= 0 { slices.append(Slice(dx: x, up: up, half: half, ground: base)) }
                }
                row += step
            }
            col += band
        }
        return slices
    }

    /// `picture`'s outline as runs of each row (alpha over half), from where it stands up (`base`),
    /// in its widths and heights, and how far that is above the foot of a node anchored at `anchor`
    /// (in its heights): rows below it left out.
    /// `flatBase`: its base lies flat on the ground (`pool`).
    static func slices(of picture: CGImage, anchor: CGPoint, flatBase: Bool = false) -> (slices: [Slice], lift: CGFloat) {
        let w = picture.width, h = picture.height
        guard w > 0, h > 0 else { return ([], 0) }
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(picture, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return ([], 0) }
        let widths = (0..<h).map { row in (0..<w).reduce(0) { $0 + (pixels[(row * w + $1) * 4 + 3] > 127 ? 1 : 0) } }
        let flat = flatBase ? pool(widths, width: w) { row, x in pixels[(row * w + x) * 4 + 3] > 127 } : nil
        guard let standing = flat?.standing ?? base(widths) else { return ([], 0) }
        // Where it stands up from, in heights above the picture's bottom (never under the node's
        // foot: its sprite sinks a little into the ground), and above that foot.
        let from = max(anchor.y, (CGFloat(h - 1 - standing) + 0.5) / CGFloat(h))
        let lift = from - anchor.y
        var slices: [Slice] = []
        // Row 0 is the picture's top.
        for row in 0...standing {
            let up = (CGFloat(h - row) - 0.5) / CGFloat(h) - from
            guard up >= 0 else { continue }
            var start: Int?
            // On a flat base, below its neck only what's in line with the neck stands.
            let columns = flat.flatMap { row > $0.neck ? $0.columns : nil }
            for x in 0...w {
                let solid = x < w && pixels[(row * w + x) * 4 + 3] > 127 && columns?.contains(x) != false
                if solid, start == nil { start = x }
                if !solid, let from = start {
                    let middle = CGFloat(from + x) / 2 / CGFloat(w) - anchor.x
                    slices.append(Slice(dx: middle, up: up, half: CGFloat(x - from) / 2 / CGFloat(w)))
                    start = nil
                }
            }
        }
        return (slices, lift)
    }
}
