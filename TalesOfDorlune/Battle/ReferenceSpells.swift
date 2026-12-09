import SpriteKit
import UIKit

/// The reference spells the art team drew in full (Fire Bolt, First Aid, Power Strike, and Water03 for the
/// water skills; Jurgen approved their release on 2026-12-08), played on the motion designer's cue clock
/// (`BattleScene.castReference`). Each spell is one trimmed atlas (`tools/spell_reference_atlas.py`):
/// six layers of four drawings (charge, projectile, trail, impact, ground, glow), about 2 to 2.7 MB
/// decoded, loaded when it's first cast and let go after the battle (`release`).
///
/// Bundled in `art/cartoon/spells/reference/` (`<id>.json` and its atlas) and played in the cartoon world
/// only (`DebugLaunch.cartoonWorld`); a debug launch can point `TALES_OF_DORLUNE_SPELLREF` at another folder.
@MainActor
enum ReferenceSpells {
    struct Layer {
        let frames: [SKTexture]
        /// The trimmed drawing's size and its pivot inside it, in the art's own cell pixels.
        let crop: CGSize
        let anchor: CGPoint
        let cell: CGFloat
        let fps: Double
        let loop: Bool

        /// Its size on the field for a layer drawn `canvas` points across its whole cell.
        func size(canvas: CGFloat) -> CGSize {
            CGSize(width: crop.width * canvas / cell, height: crop.height * canvas / cell)
        }
    }

    struct Spell {
        let id: String
        let layers: [String: Layer]
        /// Points across each layer's whole cell at an actor scale of 2 (fieldScale 1).
        let chargeCanvas: CGFloat
        let projectileCanvas: CGFloat
        let impactCanvas: CGFloat
        /// Water03's own sizes for its trail, ground and glows (else the projectile's, the impact's and the
        /// parent's), and where the trail's own drawing hangs off the bolt's tail.
        let trailCanvas: CGFloat?
        let groundCanvas: CGFloat?
        let glowCanvas: CGFloat?
        let travelGlowCanvas: CGFloat?
        let trailAttachment: CGPoint?
        /// Water03's glow is screen-blended, its 30% applied once (`screen_alpha_once`); the three
        /// approved first are added at 30%, as Jurgen saw them.
        let screenGlow: Bool
        /// Where the bolt's tail sits in its cell (0...1, top-down), so the trail hangs off it.
        let tailSocket: CGPoint?
        let slashRotation: CGFloat

        func layer(_ name: String) -> Layer? { layers[name] }
    }

    static let ids: Set<String> = ["fire_bolt", "first_aid", "power_strike", "water"]
    /// Skills that play another skill's art: Water03 for the water spells (Frost Breath, ice, stays held).
    static let artFor: [String: String] = ["jelly_splash": "water", "bubble": "water", "dancing_fountain": "water"]
    private static var loaded: [String: Spell?] = [:]

    private static var folder: String? {
        guard DebugLaunch.cartoonWorld else { return nil }
        #if DEBUG
        if DebugLaunch.isActive, let path = ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_SPELLREF"], !path.isEmpty {
            return path
        }
        #endif
        return Bundle.main.resourceURL?.appendingPathComponent("art/cartoon/spells/reference").path
    }

    /// The reference spell a skill plays, if any (its own id, or the art it borrows).
    static func spell(_ skillID: String) -> Spell? {
        let id = artFor[skillID] ?? skillID
        guard ids.contains(id), let folder else { return nil }
        if let found = loaded[id] { return found }
        // One atlas held at a time (each is under 4 MB decoded; all three 6.8 MB).
        loaded.removeAll()
        let made = load(id, from: folder)
        loaded[id] = made
        return made
    }

    /// Lets the atlas go (the battle scene leaving the screen).
    static func release() { loaded.removeAll() }

    private static func load(_ id: String, from folder: String) -> Spell? {
        let base = URL(fileURLWithPath: folder)
        guard let data = try? Data(contentsOf: base.appendingPathComponent("\(id).json")),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let atlasName = root["atlas"] as? String,
              let image = UIImage(contentsOfFile: base.appendingPathComponent(atlasName).path),
              let layers = root["layers"] as? [String: [String: Any]] else { return nil }
        let atlas = SKTexture(image: image)
        atlas.filteringMode = .linear
        let width = image.size.width * image.scale, height = image.size.height * image.scale
        func number(_ value: Any?) -> CGFloat { CGFloat((value as? NSNumber)?.doubleValue ?? 0) }
        var out: [String: Layer] = [:]
        for (name, layer) in layers {
            guard let rects = layer["frames"] as? [[NSNumber]], let crop = layer["crop"] as? [NSNumber], crop.count == 4,
                  let pivot = layer["pivot"] as? [NSNumber], pivot.count == 2 else { continue }
            let cell = number(layer["cell"])
            let x0 = CGFloat(crop[0].doubleValue), y0 = CGFloat(crop[1].doubleValue)
            let x1 = CGFloat(crop[2].doubleValue), y1 = CGFloat(crop[3].doubleValue)
            let cropW = max(1, x1 - x0), cropH = max(1, y1 - y0)
            let px = CGFloat(pivot[0].doubleValue) * cell, py = CGFloat(pivot[1].doubleValue) * cell
            // The atlas runs top-down; SpriteKit's texture rects and anchors bottom-up.
            let frames = rects.compactMap { rect -> SKTexture? in
                guard rect.count == 4 else { return nil }
                let x = CGFloat(rect[0].doubleValue), y = CGFloat(rect[1].doubleValue)
                let w = CGFloat(rect[2].doubleValue), h = CGFloat(rect[3].doubleValue)
                let texture = SKTexture(rect: CGRect(x: x / width, y: (height - y - h) / height, width: w / width, height: h / height), in: atlas)
                texture.filteringMode = .linear
                return texture
            }
            guard frames.count == 4 else { continue }
            out[name] = Layer(frames: frames, crop: CGSize(width: cropW, height: cropH),
                              anchor: CGPoint(x: (px - x0) / cropW, y: (y1 - py) / cropH),
                              cell: cell, fps: Double(number(layer["fps"])), loop: layer["loop"] as? Bool ?? false)
        }
        guard ["charge", "impact", "ground", "glow"].allSatisfy({ out[$0] != nil }) else { return nil }
        let presentation = root["presentation"] as? [String: Any] ?? [:]
        func point(_ value: Any?) -> CGPoint? {
            (value as? [NSNumber]).flatMap { $0.count == 2 ? CGPoint(x: $0[0].doubleValue, y: $0[1].doubleValue) : nil }
        }
        func optional(_ key: String) -> CGFloat? { presentation[key] == nil ? nil : number(presentation[key]) }
        let water = id == "water"
        return Spell(id: id, layers: out,
                     chargeCanvas: number(presentation["charge_canvas_pt"] ?? 128),
                     projectileCanvas: number(presentation["projectile_canvas_pt"] ?? 96),
                     impactCanvas: number(presentation["impact_canvas_pt"] ?? 112),
                     trailCanvas: water ? optional("trail_canvas_pt") : nil,
                     groundCanvas: water ? optional("ground_canvas_pt") : nil,
                     glowCanvas: water ? optional("glow_canvas_pt") : nil,
                     travelGlowCanvas: water ? optional("travel_glow_canvas_pt") : nil,
                     trailAttachment: water ? point(root["trail_attachment"]) : nil,
                     screenGlow: water && (layers["glow"]?["blend"] as? String) == "screen_alpha_once",
                     tailSocket: point(root["tail_socket"]),
                     slashRotation: number(presentation["slash_rotation_clockwise_degrees"] ?? 0) * .pi / 180)
    }

    /// One layer at `point`, its four drawings spread over `duration` (or at its own rate, looping,
    /// when `duration` is nil and the caller removes it). `fadeLast` eases its opacity out over the
    /// last so many seconds. Returns the node so a glow can follow it.
    @discardableResult
    static func play(_ layer: Layer, canvas: CGFloat, at point: CGPoint, duration: TimeInterval?, z: CGFloat,
                     rotation: CGFloat = 0, fadeLast: TimeInterval = 0, held: Int? = nil, in parent: SKNode) -> SKSpriteNode {
        let node = SKSpriteNode(texture: layer.frames[held ?? 0], size: layer.size(canvas: canvas))
        node.anchorPoint = layer.anchor
        node.position = point
        node.zPosition = z
        node.zRotation = rotation
        parent.addChild(node)
        if let duration {
            var steps: [SKAction] = []
            if held == nil {
                steps.append(.animate(with: layer.frames, timePerFrame: duration / Double(layer.frames.count)))
            } else {
                steps.append(.wait(forDuration: duration))
            }
            if fadeLast > 0 {
                node.run(.sequence([.wait(forDuration: max(0, duration - fadeLast)), .fadeOut(withDuration: fadeLast)]))
            }
            node.run(.sequence(steps + [.removeFromParent()]))
        } else {
            node.run(.repeatForever(.animate(with: layer.frames, timePerFrame: 1 / max(1, layer.fps))))
        }
        return node
    }

    /// The layer's glow over `parent`'s pivot, once per anchor, at 30%: added (the first three), or
    /// Water03's screen blend, its 30% applied once on the node (the drawing's own alpha untouched),
    /// `canvas` its own glow canvas when the art gives one.
    static func glow(_ spell: Spell, over parent: SKSpriteNode, canvas: CGFloat, duration: TimeInterval) {
        guard let layer = spell.layer("glow") else { return }
        // Glow cells are half the others' size and drawn for the same canvas.
        let node = SKSpriteNode(texture: layer.frames[0], size: layer.size(canvas: canvas))
        node.anchorPoint = layer.anchor
        node.blendMode = spell.screenGlow ? .screen : .add
        node.alpha = 0.30
        node.zPosition = -10
        // Drawn over its parent's pivot, which is the parent's own origin (a flipped parent flips it too).
        parent.addChild(node)
        node.run(.sequence([.animate(with: layer.frames, timePerFrame: duration / 4), .removeFromParent()]))
    }
}
