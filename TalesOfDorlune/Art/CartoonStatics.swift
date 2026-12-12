import SpriteKit
import UIKit

/// The designers' final cartoon statics (2026-12-07; Shared/Art/cartoon-npcs-20261205 and
/// cartoon-remaining-20261207, brought in by `tools/cartoon_statics.py`), in the cartoon world only
/// (`DebugLaunch.cartoonWorld`); the pixel art stays as the fallback for everything not drawn yet.
///
/// - `art/cartoon/statics/<art>.png`: one row of 8 square cells, N NE E SE S SW W NW, 3 pixels a point
///   (a person's 192 px cell is 64 points, a monster's 120 is 40, a boss's 192). Standing frames; no idle
///   or blink yet. The game's four ways use the cardinal cells (0, 2, 4, 6).
/// - `art/cartoon/walks/`: a drawn walk for some (`walk`: villagers' 6-frame rows, grounded monsters'
///   4 keys), played by the ground walked (`Walker.walkByGround`, no bob); without one a walker bobs
///   softly on its standing frame.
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
        if let walk = walk(art, cell: cell, scale: scale) { cycle.walking = walk }
        cycle.battle = BattleClips.load(art, cell: cell)
        return cycle
    }

    // MARK: Drawn walks

    static let walkDirectory = "art/cartoon/walks"

    /// A villager's walk (art/cartoon/walks/npcs/registration.json, Art Designer 2): rows N E S W of
    /// `frames` cells, each frame `distance_px_per_frame` of its row's ground (screen pixels at 3 a
    /// point), lifted `rise_px`.
    private struct VillagerWalk: Decodable {
        let cell: Int
        let frames: Int
        let distance_px_per_frame: [CGFloat]
        let rise_px: [CGFloat]?
    }

    /// A grounded monster's walk (art/cartoon/walks/monsters/<art>.json): rows N E S W, each key shown
    /// from its `trialDistancesPx` till the next, the row looping every `loopPx`; no lift.
    private struct MonsterWalk: Decodable {
        let cell: Int
        let trialDistancesPx: [String: [CGFloat]]
        let loopPx: [String: CGFloat]
    }

    private static let villagerWalks: [String: VillagerWalk] = {
        guard let url = Bundle.main.url(forResource: "registration", withExtension: "json", subdirectory: walkDirectory + "/npcs"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: VillagerWalk].self, from: data)) ?? [:]
    }()

    /// A pet's walk sheet (art/cartoon/walks/pets/<pet>/registration.json): by its static's art, the
    /// sheet's name less `_walk` (`sheets/pet_walk_walk.png` is `pet_walk`'s).
    private struct PetWalk {
        let url: URL
        let cell: Int
        let frames: Int
        let framePxByRow: [CGFloat]
    }

    private static let petWalks: [String: PetWalk] = {
        guard let root = Bundle.main.resourceURL?.appending(path: walkDirectory + "/pets"),
              let pets = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return [:] }
        var walks: [String: PetWalk] = [:]
        for pet in pets {
            guard let data = try? Data(contentsOf: pet.appending(path: "registration.json")),
                  let entries = (try? JSONSerialization.jsonObject(with: data)) as? [String: [String: Any]] else { continue }
            for entry in entries.values {
                guard let file = entry["file"] as? String, let cell = entry["cell"] as? Int,
                      let frames = entry["frames"] as? Int,
                      let steps = (entry["framePxByRow"] as? [NSNumber])?.map({ CGFloat($0.doubleValue) }) else { continue }
                let stem = ((file as NSString).lastPathComponent as NSString).deletingPathExtension
                guard stem.hasSuffix("_walk") else { continue }
                walks[String(stem.dropLast(5))] = PetWalk(url: pet.appending(path: file), cell: cell, frames: frames, framePxByRow: steps)
            }
        }
        return walks
    }()

    /// Its drawn walk, when there's one for its static (`cell` the static's), `scale` times its drawn size.
    static func walk(_ art: String, cell: Int, scale: CGFloat) -> [Direction: WalkStride]? {
        guard enabled else { return nil }
        let rows: [(Direction, String)] = [(.up, "N"), (.right, "E"), (.down, "S"), (.left, "W")]
        let points = ArtLibrary.cartoonScale * scale
        // Each frame's share of the stride, where each ends, from where each starts (pixels).
        func ends(_ starts: [CGFloat], loop: CGFloat) -> [CGFloat] {
            (starts.dropFirst() + [loop]).map { $0 / loop }
        }
        if let walk = villagerWalks[art], walk.cell == cell, walk.frames > 1, walk.distance_px_per_frame.count == 4,
           let url = Bundle.main.url(forResource: art, withExtension: "png", subdirectory: walkDirectory + "/npcs"),
           let image = UIImage(contentsOfFile: url.path)?.cgImage,
           image.width == walk.frames * cell, image.height == 4 * cell {
            let rise = (0..<walk.frames).map { (walk.rise_px?.indices.contains($0) == true ? walk.rise_px![$0] : 0) * points }
            var strides: [Direction: WalkStride] = [:]
            for (row, (direction, _)) in rows.enumerated() {
                let step = walk.distance_px_per_frame[row]
                guard step > 0, let frames = cells(image, row: row, count: walk.frames, cell: cell) else { return nil }
                let loop = step * CGFloat(walk.frames)
                strides[direction] = WalkStride(frames: frames, ends: ends((0..<walk.frames).map { CGFloat($0) * step }, loop: loop),
                                                length: loop * points, rise: rise)
            }
            return strides
        }
        if let url = Bundle.main.url(forResource: art, withExtension: "json", subdirectory: walkDirectory + "/monsters"),
           let data = try? Data(contentsOf: url), let walk = try? JSONDecoder().decode(MonsterWalk.self, from: data),
           walk.cell == cell,
           let sheet = Bundle.main.url(forResource: art + "_walk", withExtension: "png", subdirectory: walkDirectory + "/monsters"),
           let image = UIImage(contentsOfFile: sheet.path)?.cgImage, image.height == 4 * cell, image.width % cell == 0 {
            let count = image.width / cell
            var strides: [Direction: WalkStride] = [:]
            for (row, (direction, name)) in rows.enumerated() {
                guard let starts = walk.trialDistancesPx[name], starts.count == count, let loop = walk.loopPx[name],
                      loop > (starts.last ?? 0), let frames = cells(image, row: row, count: count, cell: cell) else { return nil }
                strides[direction] = WalkStride(frames: frames, ends: ends(starts, loop: loop), length: loop * points,
                                                rise: Array(repeating: 0, count: count))
            }
            return strides
        }
        // A pet's walk (art/cartoon/walks/pets/<pet>/registration.json, Art Designer 1): rows N E S W of
        // `frames` cells, each frame `framePxByRow` of its row's ground; no lift.
        if let walk = petWalks[art], walk.cell == cell, walk.frames > 1, walk.framePxByRow.count == 4,
           let image = UIImage(contentsOfFile: walk.url.path)?.cgImage,
           image.width == walk.frames * cell, image.height == 4 * cell {
            var strides: [Direction: WalkStride] = [:]
            for (row, (direction, _)) in rows.enumerated() {
                let step = walk.framePxByRow[row]
                guard step > 0, let frames = cells(image, row: row, count: walk.frames, cell: cell) else { return nil }
                let loop = step * CGFloat(walk.frames)
                strides[direction] = WalkStride(frames: frames, ends: ends((0..<walk.frames).map { CGFloat($0) * step }, loop: loop),
                                                length: loop * points, rise: Array(repeating: 0, count: walk.frames))
            }
            return strides
        }
        // Art Designer 3's walks staged with the battle clips (art/cartoon/walks/battle/<id>/).
        return BattleClips.walk(art, cell: cell, points: points)
    }

    /// A row's `count` cells, top row first, smoothed as the statics are.
    private static func cells(_ image: CGImage, row: Int, count: Int, cell: Int) -> [SKTexture]? {
        var frames: [SKTexture] = []
        for column in 0..<count {
            guard let crop = image.cropping(to: CGRect(x: column * cell, y: row * cell, width: cell, height: cell)) else { return nil }
            let texture = SKTexture(cgImage: crop)
            texture.filteringMode = .linear
            frames.append(texture)
        }
        return frames
    }
}
