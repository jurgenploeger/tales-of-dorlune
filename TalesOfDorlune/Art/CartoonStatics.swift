import SpriteKit
import UIKit

/// The designers' final cartoon statics (2026-12-07; Shared/Art/cartoon-npcs-20261205 and
/// cartoon-remaining-20261207, brought in by `tools/cartoon_statics.py`), in the cartoon world only
/// (`DebugLaunch.cartoonWorld`); the pixel art stays as the fallback for everything not drawn yet.
///
/// - `art/cartoon/statics/<art>.png`: one row of 8 square cells, N NE E SE S SW W NW, 3 pixels a point
///   (a person's 192 px cell is 64 points, a monster's 120 is 40, a boss's 192). Standing only: no walk,
///   idle or blink yet, so a walker glides on its standing frame. The game's four ways use the cardinal
///   cells (0, 2, 4, 6).
/// - `art/cartoon/statics/icons/<art>.png`: its single picture (the south cell, for the Monster Book,
///   cards and icons), through `ArtLibrary.cartoonURL`.
/// - `art/cartoon/portraits/portrait_<art>_neutral.png`: a person's bust for the speech window, 384 × 480.
enum CartoonStatics {
    static let directory = "art/cartoon/statics"
    static let iconDirectory = "art/cartoon/statics/icons"
    static let portraitDirectory = "art/cartoon/portraits"

    /// Whether they're drawn: in the cartoon world, never in unit tests (which hold the pixel art's
    /// sprites and looks; `DebugLaunch.cartoonWorld` is on there, as the setting is by default).
    static var enabled = DebugLaunch.cartoonWorld && ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil

    /// The sole sits this far up its cell (183 of 192, 111 of 120: 8 clear rows), as a share of it.
    static func anchor(cell: Int) -> CGPoint { CGPoint(x: 0.5, y: 8.5 / CGFloat(cell)) }

    static func sheetURL(_ art: String) -> URL? {
        guard enabled else { return nil }
        return Bundle.main.url(forResource: art, withExtension: "png", subdirectory: directory)
    }

    static func iconURL(_ art: String) -> URL? {
        guard enabled else { return nil }
        return Bundle.main.url(forResource: art, withExtension: "png", subdirectory: iconDirectory)
    }

    static func portraitURL(_ art: String) -> URL? {
        guard enabled else { return nil }
        return Bundle.main.url(forResource: "portrait_\(art)_neutral", withExtension: "png", subdirectory: portraitDirectory)
    }

    /// Its standing cell facing `direction` (N 0, E 2, S 4, W 6), for the windows' pictures (`ArtLibrary.image`).
    static func picture(_ art: String, facing direction: Direction) -> CGImage? {
        guard let url = sheetURL(art), let image = UIImage(contentsOfFile: url.path)?.cgImage,
              image.width == image.height * 8 else { return nil }
        let index = [Direction.up: 0, .right: 2, .down: 4, .left: 6][direction] ?? 4
        return image.cropping(to: CGRect(x: index * image.height, y: 0, width: image.height, height: image.height))
    }

    /// Its standing frames as a walk cycle `scale` times its drawn size (an asset's `scale`: Thumbelina's 0.7).
    static func cycle(_ art: String, scale: CGFloat) -> WalkCycle? {
        guard let url = sheetURL(art), let image = UIImage(contentsOfFile: url.path)?.cgImage,
              image.width == image.height * 8 else { return nil }
        let cell = image.height
        func texture(_ index: Int) -> SKTexture? {
            guard let crop = image.cropping(to: CGRect(x: index * cell, y: 0, width: cell, height: cell)) else { return nil }
            let texture = SKTexture(cgImage: crop)
            texture.filteringMode = .linear
            return texture
        }
        let cells: [Direction: Int] = [.up: 0, .right: 2, .down: 4, .left: 6]
        var frames: [Direction: [SKTexture]] = [:]
        for (direction, index) in cells {
            guard let frame = texture(index) else { return nil }
            frames[direction] = [frame]
        }
        let side = CGFloat(cell) * ArtLibrary.cartoonScale * scale
        var cycle = WalkCycle(frames: frames, size: CGSize(width: side, height: side))
        cycle.idle = frames
        // Its up-left cell (index 7) for a portrait battle, where the party faces up-left (Jurgen's
        // direction); without it a companion stood side-on beside a hero turned up-left. No drawn
        // attack: it lunges, as it does side-on.
        if let northwest = texture(7) { cycle.northwest = (idle: [northwest], attack: []) }
        cycle.anchor = anchor(cell: cell)
        return cycle
    }
}
