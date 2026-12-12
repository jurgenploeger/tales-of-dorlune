import SpriteKit
import UIKit

/// Art Designer 3's keyed battle playback (art/cartoon/walks/battle/<id>/, the iOS App Designer,
/// 2026-12-12), in the cartoon world only (`CartoonStatics.enabled`):
///
/// - `registration.json`: `source` (the static's art id), `cell` (120) with the foot at (60, 111), and
///   `battle` per side (`NW` the party in portrait, `W` in landscape; `S` an enemy in portrait, `E` in
///   landscape): each action's `stripIndices` (the strip's cell shown from each key) and `keys`
///   (`[ms, [dx, dy, scaleX, scaleY, alpha]]`), `hitMs`/`releaseMs` (else the top level's
///   `markersMs.attackHit`/`castRelease`), and `reducedIndices` for Reduce Motion where drawn.
///   Art Designer 2's 40 regular enemies (battle only): no `stripIndices` (a strip has one cell a key),
///   keys `[ms, column]` on the drawn routes (no transform) or the transform on the Code route, the
///   top level's `hit_ms`/`release_ms`, and `defeatOpacity` fading the defeat.
///   A walk too: `<source>_walk.png`, rows N E S W, `trialDistancesPx` and `loopPx`; with `hover`
///   (`liftPx` over `periodMs`, `driver` "time") lifted by the clock, or with a top level `periodMs` and
///   `driver` "time" (the butterfly, its lift drawn in) its frames played by the clock.
/// - `strips/<SIDE>-<action>.png`: one row of `cell` squares.
///
/// Playback (the folder's READMEs): each key's strip frame held from its time to the next (repeated
/// indices are holds); between keys the transform eased by a cosine; scaled about the foot (the
/// sprite's anchor), moved in source pixels, right and down positive; alpha on its own. Reduce Motion
/// holds the frames at the same cues, `reducedIndices` where there are, with no travel or scaling.
struct BattleClips {
    enum Action: String, CaseIterable { case idle, attack, cast, hurt, defeat }

    struct Key {
        let ms: Double
        let dx: CGFloat, dy: CGFloat, sx: CGFloat, sy: CGFloat, alpha: CGFloat
    }

    struct Clip {
        /// The strip cell shown from each key on (one a key).
        let frames: [SKTexture]
        /// Reduce Motion's (`reducedIndices`), one a key, when drawn.
        let reduced: [SKTexture]?
        let keys: [Key]
        var duration: TimeInterval { (keys.last?.ms ?? 0) / 1000 }
    }

    struct Side {
        var clips: [Action: Clip] = [:]
        /// When the blow lands and the spell leaves, from the action's start (seconds).
        var hit: TimeInterval?
        var release: TimeInterval?
        /// Where the spell leaves and where a blow lands, in the cell's pixels (`castOriginPx`,
        /// `contactPx`; x right, y down, the foot at (60, 111)).
        var castOrigin: CGPoint?
        var contact: CGPoint?
        /// The skills it's drawn casting (`castSupport`, else `[castSkill]`), when it says.
        var castSkills: [String]?
    }

    /// The foot in a cell's pixels, every registration's (`anchor`).
    static let foot = CGPoint(x: 60, y: 111)

    /// The skills a registration's art casts (`castSupport`, else `castSkill`, from any side), or nil
    /// where it doesn't say (Art Designer 2's 40 and the older sets keep their skills).
    /// A monster's skills kept to the casts its battle art draws, where its registration names them
    /// (`castSupport`, else `castSkill`); all of them where it names none, or none of them match.
    /// Its gameplay skills: spells it isn't drawn casting are left out (castSupport only picks the cast
    /// animation); physical skills and any not found play the attack strip and are always kept.
    static func limited(_ skills: [String], art: String) -> [String] {
        guard let casts = castSkills(art) else { return skills }
        let kept = skills.filter { casts.contains($0) || Content.shared.skill($0)?.kind != .magic }
        return kept.isEmpty ? skills : kept
    }

    static func castSkills(_ art: String) -> [String]? {
        guard let battle = registration(art)?.json["battle"] as? [String: Any] else { return nil }
        for name in ["E", "S", "W", "NW"] {
            guard let entry = battle[name] as? [String: Any] else { continue }
            if let skills = entry["castSupport"] as? [String], !skills.isEmpty { return skills }
            if let skill = entry["castSkill"] as? String { return [skill] }
        }
        return nil
    }

    let cell: Int
    var sides: [String: Side]

    static let directory = "art/cartoon/walks/battle"

    /// Each registration's folder by its `source` (the static's art id). "fast" subfolders are trials.
    private static let folders: [String: (url: URL, json: [String: Any])] = {
        guard let root = Bundle.main.resourceURL?.appendingPathComponent(directory),
              let names = try? FileManager.default.contentsOfDirectory(atPath: root.path) else { return [:] }
        var found: [String: (URL, [String: Any])] = [:]
        for name in names.sorted() {
            let folder = root.appendingPathComponent(name)
            guard let data = try? Data(contentsOf: folder.appendingPathComponent("registration.json")),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let source = json["source"] as? String, found[source] == nil else { continue }
            found[source] = (folder, json)
        }
        return found
    }()

    static func registration(_ art: String) -> (url: URL, json: [String: Any])? {
        guard CartoonStatics.enabled else { return nil }
        return folders[art]
    }

    private static func number(_ value: Any?) -> Double? {
        (value as? NSNumber)?.doubleValue
    }

    /// Its battle clips, when its folder has them for a static of `cell` squares.
    static func load(_ art: String, cell: Int) -> BattleClips? {
        guard let (folder, json) = registration(art), Int(number(json["cell"]) ?? 0) == cell,
              let battle = json["battle"] as? [String: Any] else { return nil }
        let markers = json["markersMs"] as? [String: Any] ?? [:]
        var sides: [String: Side] = [:]
        for (name, value) in battle {
            guard let entry = value as? [String: Any],
                  let keys = entry["keys"] as? [String: Any] else { continue }
            // Art Designer 2's 40 (no `stripIndices`): one strip cell a key, in order.
            let indices = entry["stripIndices"] as? [String: Any] ?? [:]
            let reducedIndices = entry["reducedIndices"] as? [String: Any] ?? [:]
            var side = Side()
            for action in Action.allCases {
                guard let rawKeys = keys[action.rawValue] as? [Any],
                      let url = Optional(folder.appendingPathComponent("strips/\(name)-\(action.rawValue).png")),
                      let image = UIImage(contentsOfFile: url.path)?.cgImage,
                      image.height == cell, image.width % cell == 0 else { continue }
                // `[ms, [dx, dy, sx, sy, alpha]]`, or Art Designer 2's drawn routes' `[ms, column]` (no transform).
                var parsed: [Key] = rawKeys.compactMap { raw in
                    guard let pair = raw as? [Any], pair.count == 2, let ms = number(pair[0]) else { return nil }
                    if number(pair[1]) != nil { return Key(ms: ms, dx: 0, dy: 0, sx: 1, sy: 1, alpha: 1) }
                    guard let t = (pair[1] as? [Any])?.compactMap(number), t.count >= 5 else { return nil }
                    return Key(ms: ms, dx: t[0], dy: t[1], sx: t[2], sy: t[3], alpha: t[4])
                }
                // Its fade as it falls (`defeatOpacity`, `[[ms, alpha]]`), where the keys don't fade it.
                if action == .defeat, let fade = (json["defeatOpacity"] as? [Any])?.compactMap({ ($0 as? [Any])?.compactMap(number) }),
                   fade.count >= 2, fade.allSatisfy({ $0.count == 2 }), parsed.allSatisfy({ $0.alpha == 1 }) {
                    parsed = parsed.map { key in
                        var alpha = fade[0][1]
                        for (a, b) in zip(fade, fade.dropFirst()) where key.ms >= a[0] {
                            alpha = key.ms >= b[0] ? b[1] : a[1] + (b[1] - a[1]) * (key.ms - a[0]) / max(1, b[0] - a[0])
                        }
                        return Key(ms: key.ms, dx: key.dx, dy: key.dy, sx: key.sx, sy: key.sy, alpha: CGFloat(alpha))
                    }
                }
                let rawIndices = (indices[action.rawValue] as? [Any])?.compactMap({ number($0).map(Int.init) })
                    ?? Array(0..<parsed.count)
                let count = min(parsed.count, rawIndices.count)
                guard count > 0 else { continue }
                let strip = cells(image, count: image.width / cell, cell: cell)
                func pick(_ list: [Int]) -> [SKTexture]? {
                    guard list.count >= count else { return nil }
                    let frames = list.prefix(count).compactMap { strip.indices.contains($0) ? strip[$0] : nil }
                    return frames.count == count ? frames : nil
                }
                guard let frames = pick(rawIndices) else { continue }
                let reduced = (reducedIndices[action.rawValue] as? [Any])?.compactMap { number($0).map(Int.init) }
                side.clips[action] = Clip(frames: frames, reduced: reduced.flatMap(pick), keys: Array(parsed.prefix(count)))
            }
            side.hit = (number(entry["hitMs"]) ?? number(markers["attackHit"]) ?? number(json["hit_ms"])).map { $0 / 1000 }
            side.release = (number(entry["releaseMs"]) ?? number(markers["castRelease"]) ?? number(json["release_ms"])).map { $0 / 1000 }
            func point(_ value: Any?) -> CGPoint? {
                guard let xy = (value as? [Any])?.compactMap(number), xy.count == 2 else { return nil }
                return CGPoint(x: xy[0], y: xy[1])
            }
            side.castOrigin = point(entry["castOriginPx"])
            side.contact = point(entry["contactPx"])
            if let skills = entry["castSupport"] as? [String], !skills.isEmpty { side.castSkills = skills }
            else if let skill = entry["castSkill"] as? String { side.castSkills = [skill] }
            if !side.clips.isEmpty { sides[name] = side }
        }
        return sides.isEmpty ? nil : BattleClips(cell: cell, sides: sides)
    }

    /// Its walk from the battle folder (`<source>_walk.png`), `points` a source pixel, with its lift by
    /// the clock (`hover`) or its frames by the clock (`driver` "time"), when there is one.
    static func walk(_ art: String, cell: Int, points: CGFloat) -> [Direction: WalkStride]? {
        guard let (folder, json) = registration(art), Int(number(json["cell"]) ?? 0) == cell,
              let image = UIImage(contentsOfFile: folder.appendingPathComponent(art + "_walk.png").path)?.cgImage,
              image.height == 4 * cell, image.width % cell == 0,
              let starts = json["trialDistancesPx"] as? [String: Any],
              let loops = json["loopPx"] as? [String: Any] else { return nil }
        let count = image.width / cell
        var hover: WalkStride.Hover?
        if let lift = json["hover"] as? [String: Any], lift["driver"] as? String == "time",
           let period = number(lift["periodMs"]), period > 0,
           let px = (lift["liftPx"] as? [Any])?.compactMap(number), !px.isEmpty {
            hover = WalkStride.Hover(lift: px.map { CGFloat($0) * points }, period: period / 1000)
        }
        var period: TimeInterval?
        if json["driver"] as? String == "time", let ms = number(json["periodMs"]), ms > 0 { period = ms / 1000 }
        let rows: [(Direction, String)] = [(.up, "N"), (.right, "E"), (.down, "S"), (.left, "W")]
        var strides: [Direction: WalkStride] = [:]
        for (row, (direction, name)) in rows.enumerated() {
            guard let begin = (starts[name] as? [Any])?.compactMap(number).map({ CGFloat($0) }), begin.count == count,
                  let loop = number(loops[name]).map({ CGFloat($0) }), loop > (begin.last ?? 0) else { return nil }
            let frames = cells(image, row: row, count: count, cell: cell)
            guard frames.count == count else { return nil }
            var stride = WalkStride(frames: frames, ends: (begin.dropFirst() + [loop]).map { $0 / loop },
                                    length: loop * points, rise: Array(repeating: 0, count: count))
            stride.period = period
            stride.hover = hover
            strides[direction] = stride
        }
        return strides
    }

    private static func cells(_ image: CGImage, row: Int = 0, count: Int, cell: Int) -> [SKTexture] {
        (0..<count).compactMap { column in
            guard let crop = image.cropping(to: CGRect(x: column * cell, y: row * cell, width: cell, height: cell)) else { return nil }
            let texture = SKTexture(cgImage: crop)
            texture.filteringMode = .linear
            return texture
        }
    }
}

extension BattleClips.Clip {
    /// Its pose `t` seconds in: the frame held from the last key at or before it, and the transform
    /// eased by a cosine toward the next. `still` (Reduce Motion): its reduced frames, no travel or
    /// scaling, only alpha.
    func pose(at t: TimeInterval, still: Bool) -> (texture: SKTexture, dx: CGFloat, dy: CGFloat, sx: CGFloat, sy: CGFloat, alpha: CGFloat) {
        let ms = t * 1000
        let index = keys.lastIndex { $0.ms <= ms } ?? 0
        let shown = (still ? reduced : nil) ?? frames
        let texture = shown[min(index, shown.count - 1)]
        let a = keys[index], b = keys[min(index + 1, keys.count - 1)]
        let span = b.ms - a.ms
        let u = span > 0 ? CGFloat(min(1, max(0, (ms - a.ms) / span))) : 0
        let e = (1 - cos(.pi * u)) / 2
        func mix(_ x: CGFloat, _ y: CGFloat) -> CGFloat { x + (y - x) * e }
        let alpha = mix(a.alpha, b.alpha)
        if still { return (texture, 0, 0, 1, 1, alpha) }
        return (texture, mix(a.dx, b.dx), mix(a.dy, b.dy), mix(a.sx, b.sx), mix(a.sy, b.sy), alpha)
    }
}
