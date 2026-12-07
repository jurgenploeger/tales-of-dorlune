import SpriteKit

/// The lands one at a time again, as Fairyland Online had them (Jurgen, 2026-12-07: separate lands
/// with a loading card between them, the screen going black near a land's edge): the continent
/// scene draws only the land you're in (`ContinentScene.singleLand`), and over the last cells
/// before a border with another land everything fades smoothly into fog (`fade` cells), the other
/// land never drawn. The fog is the land's own: its border or ground tile's colour, hazed pale (a
/// cave's dark), as the lands' edges were before the continent (Jurgen, 2026-12-07: "instead of pure
/// black, a fog that matches the land's esthetic"). Walkers (you, your party, its people) and the walls a quest keeps closed stay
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

    /// How many cells round a chunk are looked at for another land (`picture`, `distance`).
    static let margin = Int(fade.rounded(.up)) + 1

    /// The fog over a chunk as RGBA pixels (`tint`, the land's fog colour, its alpha the fog's depth;
    /// premultiplied; black by default), `side`
    /// cells a side at `pixelsPerCell`, top row first; nil where no other land comes near it.
    /// `foreign`: `(side + 2 * margin)²` flags, row by row from the south-west, true where another
    /// land lies. Pure: run off the main thread.
    static func picture(side: Int, foreign: [Bool], tint: (r: UInt8, g: UInt8, b: UInt8) = (0, 0, 0)) -> [UInt8]? {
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
                let alpha = darkness(distance: nearest)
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
