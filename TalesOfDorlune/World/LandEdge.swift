import SpriteKit

/// The lands one at a time again, as Fairyland Online had them (Jurgen, 2026-12-07: separate lands
/// with a loading card between them, the screen going black near a land's edge): the continent
/// scene draws only the land you're in (`ContinentScene.singleLand`), and over the last cells
/// before a border with another land everything fades smoothly into fog (`fade` cells), the other
/// land never drawn. The fog is the land's own (Jurgen, 2026-12-07: "instead of pure black, a fog that
/// matches the land's esthetic"): a deep shade of its border or ground tile's colour (`WorldScene.edgeFogColor`:
/// pale, it washed out the HUD and hid a corner's edge, the designer's review; Jurgen picked dark land-tinted),
/// drifting in over the land in soft banks (`mist`). Walkers (you, your party, its people) and the walls a quest keeps closed stay
/// lit over the dark (`ContinentScene.liftOutOfTheDark`). You cross only where a road does, through
/// a short fade into the loading card.
nonisolated enum LandEdge {
    /// Over how many cells before a border the land fades to black.
    static let fade: CGFloat = 5
    /// Pixels a cell in the darkness's picture (smoothed when drawn, so a soft ramp).
    static let pixelsPerCell = 4
    /// Where the darkness sits: over every land's scenery (sorted by depth, at most ±25,000), under
    /// the particles (30,000) and what a land lifts above everything (`LandStage.above`).
    static let darknessZ: CGFloat = 29_000
    /// Where walkers and closed walls in the dark are lifted to: over the darkness, in the same
    /// order among themselves (their own depth, shrunk).
    static func lifted(_ depth: CGFloat) -> CGFloat { 29_500 + depth / 100 }

    /// How dark it is `distance` cells in from the nearest cell of another land: black on the
    /// border, nothing `fade` cells in, eased between.
    static func darkness(distance: CGFloat) -> CGFloat {
        guard distance > 0 else { return 1 }
        guard distance < fade else { return 0 }
        let t = 1 - distance / fade
        return t * t * (3 - 2 * t)
    }

    /// How far the mist's edge wanders in and out, in cells (`mist`): it drifts into the land in soft
    /// banks rather than along a ruled line (Jurgen, 2026-12-07: "The haze should be nicely
    /// incorporated in the land").
    static let wander: CGFloat = 1.6

    /// Smooth value noise, −1...1, about `scale` cells across, at a point in world cells: the same at
    /// a chunk's seam from either side.
    static func mist(x: CGFloat, y: CGFloat, scale: CGFloat = 3.5) -> CGFloat {
        let fx = x / scale, fy = y / scale
        let x0 = Int(fx.rounded(.down)), y0 = Int(fy.rounded(.down))
        let tx = fx - CGFloat(x0), ty = fy - CGFloat(y0)
        func corner(_ cx: Int, _ cy: Int) -> CGFloat {
            var h = UInt64(bitPattern: Int64(cx)) &* 0x9E37_79B9_7F4A_7C15 ^ UInt64(bitPattern: Int64(cy)) &* 0xC2B2_AE3D_27D4_EB4F
            h ^= h >> 29
            h = h &* 0xBF58_476D_1CE4_E5B9
            h ^= h >> 32
            return CGFloat(h % 10_000) / 5_000 - 1
        }
        let sx = tx * tx * (3 - 2 * tx), sy = ty * ty * (3 - 2 * ty)
        let top = corner(x0, y0) + (corner(x0 + 1, y0) - corner(x0, y0)) * sx
        let bottom = corner(x0, y0 + 1) + (corner(x0 + 1, y0 + 1) - corner(x0, y0 + 1)) * sx
        return top + (bottom - top) * sy
    }

    /// How many cells round a chunk are looked at for another land (`picture`, `distance`).
    static let margin = Int(fade.rounded(.up)) + 1

    /// The fog over a chunk as RGBA pixels (`tint`, the land's fog colour, its alpha the fog's depth;
    /// premultiplied; black by default), `side`
    /// cells a side at `pixelsPerCell`, top row first; nil where no other land comes near it.
    /// `foreign`: `(side + 2 * margin)²` flags, row by row from the south-west, true where another
    /// land lies. Pure: run off the main thread.
    static func picture(side: Int, foreign: [Bool], tint: (r: UInt8, g: UInt8, b: UInt8) = (0, 0, 0),
                        origin: GridPoint? = nil) -> [UInt8]? {
        guard foreign.contains(true) else { return nil }
        let span = side + 2 * margin
        let k = pixelsPerCell, size = side * k
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        let reach = margin
        var any = false
        for py in 0..<size {
            let y = (CGFloat(py) + 0.5) / CGFloat(k)
            let cy = Int(y.rounded(.down))
            for px in 0..<size {
                let x = (CGFloat(px) + 0.5) / CGFloat(k)
                let cx = Int(x.rounded(.down))
                var nearest = CGFloat.greatestFiniteMagnitude
                for dy in -reach...reach {
                    let row = cy + dy + margin
                    guard row >= 0, row < span else { continue }
                    for dx in -reach...reach {
                        let col = cx + dx + margin
                        guard col >= 0, col < span, foreign[row * span + col] else { continue }
                        // From the point to that cell's square.
                        let left = CGFloat(cx + dx), bottom = CGFloat(cy + dy)
                        let ox = max(left - x, 0, x - (left + 1)), oy = max(bottom - y, 0, y - (bottom + 1))
                        let d = (ox * ox + oy * oy).squareRoot()
                        if d < nearest { nearest = d }
                    }
                }
                // Given its world place (`origin`, the chunk's first cell), the mist's edge wanders.
                var distance = nearest
                if let origin, nearest > 0 {
                    let drift = mist(x: CGFloat(origin.col) + x, y: CGFloat(origin.row) + y) * wander
                    distance = max(0.05, nearest + drift * min(1, nearest))
                }
                let alpha = darkness(distance: distance)
                guard alpha > 0 else { continue }
                any = true
                let index = ((size - 1 - py) * size + px) * 4
                pixels[index] = UInt8((CGFloat(tint.r) * alpha).rounded())
                pixels[index + 1] = UInt8((CGFloat(tint.g) * alpha).rounded())
                pixels[index + 2] = UInt8((CGFloat(tint.b) * alpha).rounded())
                pixels[index + 3] = UInt8((alpha * 255).rounded())
            }
        }
        return any ? pixels : nil
    }

    /// How many cells `cell` lies from the nearest cell of another land (`foreign`), at most
    /// `margin`: for walkers, a cell at a time.
    static func distance(of cell: GridPoint, foreign: (GridPoint) -> Bool) -> CGFloat {
        var nearest = CGFloat(margin + 1)
        for dy in -margin...margin {
            for dx in -margin...margin {
                let other = GridPoint(col: cell.col + dx, row: cell.row + dy)
                guard foreign(other) else { continue }
                // From the cell's middle to that cell's square.
                let ox = max(CGFloat(abs(dx)) - 0.5, 0), oy = max(CGFloat(abs(dy)) - 0.5, 0)
                nearest = min(nearest, (ox * ox + oy * oy).squareRoot())
            }
        }
        return nearest
    }
}
