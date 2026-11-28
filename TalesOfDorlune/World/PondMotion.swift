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

    /// Five fixed glint exposures, drawn at the same anchor in each frame.
    static let glint: [(texture: SKTexture, time: TimeInterval)] =
        [0.09, 0.09, 0.21, 0.12, 0.09].enumerated().map { index, time in
            (WaterArtwork.texture("glint_\(index + 1)"), time)
        }

    static let ripple: [SKTexture] = (1...5).map { WaterArtwork.texture("ripple_\($0)") }

    /// Whether it's raining where you are (`ContinentScene.updateAir`): drops ring the open water many
    /// times a second (`LandStage.placePondMotion`; the user, 2026-11-18: "Add the rain rings").
    static var raining = false

    /// A raindrop's rings: the drop's first four, quicker (`LandStage.placePondMotion`).
    static var rainRipple: [SKTexture] { Array(ripple.prefix(4)) }

    static let lap = WaterArtwork.texture("lap")
    static let creep = WaterArtwork.texture("creep")

    /// A node showing `texture` at the water's pixel size.
    static func sprite(_ texture: SKTexture) -> SKSpriteNode {
        let size = texture.size()
        return SKSpriteNode(texture: texture, size: CGSize(width: size.width * pixel, height: size.height * pixel))
    }
}

/// Raster sources for the pond, weather emitters and shoreline material.
nonisolated enum WaterArtwork {
    private static func image(_ name: String) -> CGImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "art/water"),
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
