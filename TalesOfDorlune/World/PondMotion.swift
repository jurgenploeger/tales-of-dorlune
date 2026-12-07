import SpriteKit
import ImageIO

/// The water moving on a land's own lakes and rivers (after SpriteCook's "Pixel art pond water: reflections
/// and ripples", its moving layers; the user, 2026-11-17: "Start on the moving water parts"): light dashes
/// lapping in and out along the near and side shores, the far shore's waterline creeping, glints flickering
/// on the open water and drops rippling out from where they fall. Each a little picture in whole pixels the
/// size of the water's own (`pixel`), in the pond's light and dark tones, shown in steps, never faded
/// (`LandStage.placePondMotion` sets them down). Mirrored in `tools/pond_preview.py` (`layers`, 4 to 6).
enum PondMotion {
    /// One of the water's pixels on screen, in points: its tile's 32 a cell, turned and squashed as the
    /// ground is (about half again a walker's).
    static let pixel: CGFloat = 1.4

    /// The cartoon world's water marks (art/cartoon/water, batch G: 3 × the pixel-art canvases, smooth, not
    /// graded): shown at the same size on screen, so each of their pixels is a third of `pixel`.
    static let cartoon = DebugLaunch.cartoonWorld && WaterArtwork.hasCartoon

    /// `name`'s texture: the cartoon one in the cartoon world.
    private static func art(_ name: String) -> SKTexture {
        cartoon ? WaterArtwork.texture(name, cartoon: true) : WaterArtwork.texture(name)
    }

    /// Five fixed glint exposures, drawn at the same anchor in each frame.
    static let glint: [(texture: SKTexture, time: TimeInterval)] =
        [0.09, 0.09, 0.21, 0.12, 0.09].enumerated().map { index, time in
            (art("glint_\(index + 1)"), time)
        }

    static let ripple: [SKTexture] = (1...5).map { art("ripple_\($0)") }

    /// Whether it's raining where you are (`ContinentScene.updateAir`): drops ring the open water many
    /// times a second (`LandStage.placePondMotion`; the user, 2026-11-18: "Add the rain rings").
    static var raining = false

    /// A raindrop's rings: the drop's first four, quicker (`LandStage.placePondMotion`).
    static var rainRipple: [SKTexture] { Array(ripple.prefix(4)) }

    static let lap = art("lap")
    static let creep = art("creep")

    /// A node showing `texture` at the water's pixel size.
    static func sprite(_ texture: SKTexture) -> SKSpriteNode {
        let size = texture.size()
        let unit = cartoon ? pixel / 3 : pixel
        return SKSpriteNode(texture: texture, size: CGSize(width: size.width * unit, height: size.height * unit))
    }
}

/// Raster sources for the pond, weather emitters and shoreline material.
nonisolated enum WaterArtwork {
    private static func image(_ name: String, cartoon: Bool = false) -> CGImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: cartoon ? "art/cartoon/water" : "art/water"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil)
        else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    static func texture(_ name: String, filtering: SKTextureFilteringMode = .nearest) -> SKTexture {
        guard let image = image(name) else { return SKTexture() }
        let texture = SKTexture(cgImage: image)
        texture.filteringMode = filtering
        return texture
    }

    /// A cartoon water picture (art/cartoon/water), smooth.
    static func texture(_ name: String, cartoon: Bool) -> SKTexture {
        guard let image = image(name, cartoon: true) else { return texture(name) }
        let texture = SKTexture(cgImage: image)
        texture.filteringMode = .linear
        return texture
    }

    /// Whether the cartoon water came with the app.
    static let hasCartoon = Bundle.main.url(forResource: "tile_water", withExtension: "png", subdirectory: "art/cartoon/water") != nil

    /// The cartoon lake water's two tiles (132 px a cell), as straight RGBA bytes: near the shore and out deep.
    static let cartoonWater: (shallow: [UInt8], deep: [UInt8])? = {
        func bytes(_ name: String) -> [UInt8]? {
            guard let image = image(name, cartoon: true), image.width == cartoonSide, image.height == cartoonSide,
                  let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
            var out = [UInt8](repeating: 0, count: cartoonSide * cartoonSide * 4)
            let ok = out.withUnsafeMutableBytes { buffer -> Bool in
                guard let context = CGContext(data: buffer.baseAddress, width: cartoonSide, height: cartoonSide, bitsPerComponent: 8,
                                              bytesPerRow: cartoonSide * 4, space: space,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
                else { return false }
                context.draw(image, in: CGRect(x: 0, y: 0, width: cartoonSide, height: cartoonSide))
                return true
            }
            return ok ? out : nil
        }
        guard let shallow = bytes("tile_water"), let deep = bytes("tile_water_deep") else { return nil }
        return (shallow, deep)
    }()
    static let cartoonSide = 132

    /// How deep the cartoon water is (0 the calm tile, 1 the deep one) at a cell's 17 × 17 spot corners, by
    /// the pond's tone there (`PondField.tone`: 0 darkest out in the middle to 6 the bright near shore, 7 the
    /// shallows, 8 and 9 the far bank mirrored, dark). Row 0 is the cell's top.
    static func deepCorners(_ cell: GridPoint, tone: (Double, Double) -> Int) -> [Double] {
        let deepness: [Double] = [1, 0.85, 0.65, 0.45, 0.25, 0.1, 0, 0, 0.7, 0.7]
        let s = 16
        var corners = [Double](repeating: 0, count: (s + 1) * (s + 1))
        for j in 0...s {
            for i in 0...s {
                let t = tone(Double(cell.col) + Double(i) / Double(s), Double(cell.row) + 1 - Double(j) / Double(s))
                corners[j * (s + 1) + i] = deepness[max(0, min(deepness.count - 1, t))]
            }
        }
        return corners
    }

    /// The depth at `u`, `v` (0...1 across the cell, `v` down from its top), blended between the corners.
    static func deep(_ corners: [Double], _ u: Double, _ v: Double) -> Double {
        let s = 16
        let x = min(Double(s) - 0.0001, max(0, u * Double(s))), y = min(Double(s) - 0.0001, max(0, v * Double(s)))
        let i = Int(x), j = Int(y), fu = x - Double(i), fv = y - Double(j)
        let top = corners[j * (s + 1) + i] * (1 - fu) + corners[j * (s + 1) + i + 1] * fu
        let bottom = corners[(j + 1) * (s + 1) + i] * (1 - fu) + corners[(j + 1) * (s + 1) + i + 1] * fu
        return top * (1 - fv) + bottom * fv
    }

    /// The cartoon water's colour (0...255) over the cell's pixel `px`, `py` of `size` a side: the 132-pixel
    /// tiles' pixels under it averaged, calm and deep blended by `deep`.
    static func colour(_ px: Int, _ py: Int, size: Int, deep: Double) -> (r: Double, g: Double, b: Double)? {
        guard let water = cartoonWater else { return nil }
        let n = cartoonSide
        let x0 = px * n / size, x1 = max(x0 + 1, (px + 1) * n / size)
        let y0 = py * n / size, y1 = max(y0 + 1, (py + 1) * n / size)
        var sum = (0.0, 0.0, 0.0), count = 0.0
        for y in y0..<min(n, y1) {
            for x in x0..<min(n, x1) {
                let k = (y * n + x) * 4
                for (c, keyPath) in [0, 1, 2].enumerated() {
                    let v = Double(water.shallow[k + keyPath]) * (1 - deep) + Double(water.deep[k + keyPath]) * deep
                    if c == 0 { sum.0 += v } else if c == 1 { sum.1 += v } else { sum.2 += v }
                }
                count += 1
            }
        }
        guard count > 0 else { return nil }
        return (sum.0 / count, sum.1 / count, sum.2 / count)
    }

    /// Red stores deposited frost, green the reflective ice flecks, blue the shore's stone/foam rank.
    private static let side = 128
    private static let brushes: [UInt8] = {
        guard let source = image("water_surface_brushes"), source.width == side, source.height == side,
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return [] }
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        let decoded = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side,
                bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
            else { return false }
            context.setBlendMode(.copy)
            context.draw(source, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        return decoded ? bytes : []
    }()

    private static func offset(_ u: Int, _ v: Int) -> Int {
        // The swatch repeats every 128 art pixels, including across the negative world axes.
        ((v & (side - 1)) * side + (u & (side - 1))) * 4
    }

    static func ice(_ u: Int, _ v: Int) -> (frost: Double, glare: Bool) {
        guard !brushes.isEmpty else { return (0.35, false) }
        let i = offset(u, v)
        return (Double(brushes[i]) / 255, brushes[i + 1] > 127)
    }

    static func bank(cell: GridPoint, x: Int, y: Int, size: Int) -> Double {
        guard !brushes.isEmpty else { return 0.5 }
        let tile = WorldMap.tilePixels
        let u = cell.col * tile + (2 * x + 1) * tile / (2 * size)
        let v = cell.row * tile + (2 * (size - 1 - y) + 1) * tile / (2 * size)
        return Double(brushes[offset(u, v) + 2]) / 255
    }
}
