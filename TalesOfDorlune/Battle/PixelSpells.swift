import SpriteKit

/// A native skill's cast, optional directional bolt and impact. The strips are exported by
/// tools/spell_effect_art.py. Battle-only embellishments come from tools/battle_effect_art.py.
struct PixelSpell {
    let cast: [SKTexture]
    let fly: [SKTexture]?
    let flyUp: [SKTexture]?
    let impact: [SKTexture]

    static let frameTime: TimeInterval = 0.06
    private static var known: [String: PixelSpell?] = [:]

    static func of(_ skillID: String) -> PixelSpell? {
        if let found = known[skillID] { return found }
        let cast = BattlePixels.frames("spell_\(skillID)_cast", width: 64, height: 64, count: 6)
        let impact = BattlePixels.frames("spell_\(skillID)_impact", width: 64, height: 64, count: 8)
        let right = BattlePixels.frames("spell_\(skillID)_fly", width: 64, height: 64, count: 4)
        let up = BattlePixels.frames("spell_\(skillID)_flyup", width: 64, height: 64, count: 4)
        let made = cast.isEmpty || impact.isEmpty ? nil :
            PixelSpell(cast: cast, fly: right.isEmpty ? nil : right, flyUp: up.isEmpty ? nil : up, impact: impact)
        known.updateValue(made, forKey: skillID)
        return made
    }

    /// The three painted accents share the original impact's anchor, frames and timing.
    static func of(_ skillID: String, level: Int) -> PixelSpell? {
        guard let spell = of(skillID) else { return nil }
        // From skill level 3 (5 of 10 before), the high tier at mastery (it was at 30, past mastery).
        guard level >= 3, ["fire_bolt", "stone_spike", "recovery"].contains(skillID) else { return spell }
        let impactID = "spell_\(skillID)_impact"
        let tier = level >= GameSession.maxSkillLevel ? "high" : "mid"
        guard let impact = BattlePixels.accentedImpact(impactID, tier: tier) else { return spell }
        return PixelSpell(cast: spell.cast, fly: spell.fly, flyUp: spell.flyUp, impact: impact)
    }

    @discardableResult
    static func play(_ frames: [SKTexture], at point: CGPoint, scale: CGFloat, glow: UIColor? = nil,
                     in stage: SKNode) -> TimeInterval {
        BattlePixels.play(frames, at: point, scale: scale, glow: glow, in: stage)
    }

    /// Dominant-axis artwork keeps its original square pixels, including left and down travel.
    @discardableResult
    func fly(from: CGPoint, to: CGPoint, scale: CGFloat, duration: TimeInterval? = nil, glow: UIColor? = nil,
             in stage: SKNode) -> TimeInterval {
        let dx = to.x - from.x, dy = to.y - from.y
        let vertical = flyUp != nil && (fly == nil || abs(dy) > abs(dx))
        guard let frames = vertical ? flyUp : fly else { return 0 }
        let duration = duration ?? max(0.25, min(0.5, Double(hypot(dx, dy)) / 700))
        BattlePixels.travel(frames, from: from, to: to, scale: scale, duration: duration,
                            flipX: !vertical && dx < 0, flipY: vertical && dy < 0, glow: glow, in: stage)
        return duration
    }
}

enum BattlePixels {
    static var reduceMotion: Bool {
        #if DEBUG
        if DebugLaunch.reducesBattleMotion { return true }
        #endif
        return UIAccessibility.isReduceMotionEnabled
    }
    static let violet = UIColor(red: 0.75, green: 0.5, blue: 1, alpha: 1)
    static var choosingRune: SKTexture { art("rune", 64, 32, 4)[2] }

    static var targetRune: SKTexture? { frames("battle_fx_opponent_rune", width: 64, height: 32, count: 1).first }
    private static var cache: [String: [SKTexture]] = [:]
    private static let fallback: SKTexture = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 7, height: 7), format: format).image { renderer in
            renderer.cgContext.setFillColor(UIColor.systemOrange.cgColor)
            renderer.cgContext.fill(CGRect(x: 0, y: 3, width: 7, height: 1))
            renderer.cgContext.fill(CGRect(x: 3, y: 0, width: 1, height: 7))
            renderer.cgContext.setFillColor(UIColor.white.cgColor)
            renderer.cgContext.fill(CGRect(x: 2, y: 2, width: 3, height: 3))
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .nearest
        return texture
    }()

    static func frames(_ id: String, width: Int, height: Int, count: Int) -> [SKTexture] {
        if let cached = cache[id] { return cached }
        guard let image = ArtLibrary.shared.artImage(id)?.cgImage else { return [] }
        let loaded = slice(image, width: width, height: height, count: count)
        guard !loaded.isEmpty else { return [] }
        cache[id] = loaded
        return loaded
    }

    /// Composite the accent underneath the original pixels once per tier, so a splash
    /// still draws a single impact sprite for each target. Keep the same static pose.
    fileprivate static func accentedImpact(_ id: String, tier: String) -> [SKTexture]? {
        let key = "\(id)_accent_\(tier)"
        if let cached = cache[key] { return cached }
        guard let impact = ArtLibrary.shared.artImage(id), let accent = ArtLibrary.shared.artImage(key),
              impact.size == CGSize(width: 512, height: 64), accent.size == impact.size else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let composite = UIGraphicsImageRenderer(size: impact.size, format: format).image { renderer in
            renderer.cgContext.interpolationQuality = .none
            accent.draw(at: .zero)
            impact.draw(at: .zero)
        }
        guard let image = composite.cgImage else { return nil }
        let loaded = slice(image, width: 64, height: 64, count: 8)
        guard !loaded.isEmpty else { return nil }
        cache[key] = loaded
        return loaded
    }

    private static func slice(_ image: CGImage, width: Int, height: Int, count: Int) -> [SKTexture] {
        guard image.width == width * count, image.height == height else { return [] }
        let loaded = (0..<count).compactMap { index -> SKTexture? in
            guard let cell = image.cropping(to: CGRect(x: index * width, y: 0, width: width, height: height)) else { return nil }
            let texture = SKTexture(cgImage: cell)
            texture.filteringMode = .nearest
            return texture
        }
        return loaded.count == count ? loaded : []
    }

    static func art(_ name: String, _ width: Int, _ height: Int, _ count: Int) -> [SKTexture] {
        let loaded = frames("battle_fx_\(name)", width: width, height: height, count: count)
        return loaded.isEmpty ? Array(repeating: fallback, count: count) : loaded
    }

    static var spark: [SKTexture] { art("spark", 32, 32, 4) }
    static var basicBolt: PixelSpell {
        PixelSpell(cast: art("rune", 64, 32, 4), fly: art("bolt", 16, 16, 4), flyUp: art("bolt_up", 16, 16, 4),
                   impact: spark)
    }

    /// Round the sprite scale and its lower-left corner in actual drawable pixels, accounting
    /// for the stage's scale and origin (including the story scene's transformed stage).
    private static func grid(in stage: SKNode) -> (scale: CGFloat, origin: CGPoint) {
        guard let scene = (stage as? SKScene) ?? stage.scene, let view = scene.view else { return (1, .zero) }
        let origin = view.convert(stage.convert(CGPoint.zero, to: scene), from: scene)
        let unit = view.convert(stage.convert(CGPoint(x: 1, y: 0), to: scene), from: scene)
        let density = view.contentScaleFactor
        let scale = hypot(unit.x - origin.x, unit.y - origin.y) * density
        return (max(0.001, scale), CGPoint(x: origin.x * density, y: -origin.y * density))
    }

    static func position(_ node: SKSpriteNode, at point: CGPoint, in stage: SKNode) {
        let grid = grid(in: stage)
        let cornerX = point.x - node.size.width * node.anchorPoint.x
        let cornerY = point.y - node.size.height * node.anchorPoint.y
        node.position = CGPoint(
            x: point.x + ((cornerX * grid.scale + grid.origin.x).rounded() - (cornerX * grid.scale + grid.origin.x)) / grid.scale,
            y: point.y + ((cornerY * grid.scale + grid.origin.y).rounded() - (cornerY * grid.scale + grid.origin.y)) / grid.scale)
    }

    static func sprite(_ texture: SKTexture, scale: CGFloat, in stage: SKNode) -> SKSpriteNode {
        let density = grid(in: stage).scale
        let pitch = max(1, (scale * density).rounded()) / density
        return SKSpriteNode(texture: texture, size: CGSize(width: texture.size().width * pitch, height: texture.size().height * pitch))
    }

    /// The soft layer lives in the same node as the sharp pixels, so movement
    /// and removal give it the effect's existing lifetime with no extra actions.
    private static func addSpellLight(to core: SKSpriteNode, color: UIColor, moving: Bool) {
        let dimensions = core.size * (moving ? 0.64 : 0.87)
        let size = CGSize(width: min(dimensions.width, moving ? 42 : 96),
                          height: min(dimensions.height, moving ? 38 : 86))
        let light = underlay(texture: SoftTextures.glow, size: size, color: color, opacity: moving ? 0.16 : 0.23)
        light.name = "spellGlow"
        core.addChild(light)
    }

    static func underlay(texture: SKTexture, size: CGSize, color: UIColor, opacity: CGFloat) -> SKSpriteNode {
        let light = SKSpriteNode(texture: texture, size: size)
        light.color = color
        light.colorBlendFactor = 1
        light.alpha = opacity
        light.blendMode = .add
        light.zPosition = -1
        return light
    }

    @discardableResult
    static func play(_ frames: [SKTexture], at point: CGPoint, scale: CGFloat, tint: UIColor? = nil,
                     z: CGFloat = 20_000, glow: UIColor? = nil, in stage: SKNode) -> TimeInterval {
        guard let first = frames.first else { return 0 }
        let duration = Double(frames.count) * PixelSpell.frameTime
        let node = sprite(first, scale: scale, in: stage)
        position(node, at: point, in: stage)
        node.zPosition = z
        if let tint {
            node.color = tint
            node.colorBlendFactor = 0.7
        }
        if let glow { addSpellLight(to: node, color: glow, moving: false) }
        stage.addChild(node)
        if reduceMotion {
            node.texture = frames[min(2, frames.count - 1)]
            node.run(.sequence([.wait(forDuration: duration), .removeFromParent()]))
        } else {
            node.run(.sequence([.animate(with: frames, timePerFrame: PixelSpell.frameTime), .removeFromParent()]))
        }
        return duration
    }

    static func travel(_ frames: [SKTexture], from start: CGPoint, to end: CGPoint, scale: CGFloat,
                       duration: TimeInterval, flipX: Bool = false, flipY: Bool = false, glow: UIColor? = nil,
                       in stage: SKNode) {
        guard !reduceMotion, let first = frames.first, duration > 0 else { return }
        let node = sprite(first, scale: scale, in: stage)
        node.xScale = flipX ? -1 : 1
        node.yScale = flipY ? -1 : 1
        position(node, at: start, in: stage)
        node.zPosition = 20_000
        if let glow { addSpellLight(to: node, color: glow, moving: true) }
        stage.addChild(node)
        node.run(.repeatForever(.animate(with: frames, timePerFrame: PixelSpell.frameTime)))
        node.run(.sequence([.customAction(withDuration: duration) { [weak stage] node, time in
            MainActor.assumeIsolated {
                guard let stage, let sprite = node as? SKSpriteNode else { return }
                let t = min(1, time / CGFloat(duration))
                position(sprite, at: start + (end - start) * t, in: stage)
            }
        }, .removeFromParent()]))
    }

    @discardableResult
    static func impact(_ skill: String, at point: CGPoint, scale: CGFloat = 1.5, tint: UIColor? = nil,
                       z: CGFloat = 20_000, in stage: SKNode) -> TimeInterval {
        play(PixelSpell.of(skill)?.impact ?? spark, at: point, scale: scale, tint: tint, z: z, in: stage)
    }

    static func groundImpact(_ skill: String, at feet: CGPoint, scale: CGFloat, tint: UIColor? = nil, in stage: SKNode) {
        // Existing 64-pixel spell strips draw the ground motif in their bottom quarter.
        impact(skill, at: feet + CGVector(dx: 0, dy: 20 * scale), scale: scale, tint: tint, in: stage)
    }

    static func puff(at point: CGPoint, in stage: SKNode) {
        play(art("puff", 24, 24, 4), at: point, scale: 2, in: stage)
    }

    static func basicHit(classID: String?, at point: CGPoint, critical: Bool = false, splash: Bool = false, in stage: SKNode) {
        let strike = PixelSpell.of(critical ? "double_combo" : "power_strike")?.impact ?? spark
        let frames = switch classID {
        case "mage": spark
        case "tamer": art("claws", 32, 32, 4)
        default: strike
        }
        let scale: CGFloat = critical ? 1.6 : splash ? 0.75 : 1.15
        play(frames, at: point, scale: frames.count == 4 ? scale * 1.4 : scale, tint: classID == "mage" ? violet : nil, in: stage)
    }

    static func accent(raceID: String?, on actor: BattleActor, in stage: SKNode) {
        switch raceID {
        case "dwarf":
            play(spark, at: actor.position, scale: 1, tint: .systemOrange, in: stage)
        case "elf":
            play(spark, at: actor.center + CGVector(dx: 11, dy: 12), scale: 0.85, tint: .systemGreen, in: stage)
        default: break
        }
    }

    static func flourish(on caster: BattleActor, classID: String?, raceID: String?, color: UIColor, in stage: SKNode) {
        switch classID {
        case "mage":
            play(basicBolt.cast, at: caster.position, scale: 1, tint: color, z: caster.zPosition - 1, in: stage)
        case "fighter", "tamer":
            play(spark, at: caster.position, scale: 1, tint: classID == "tamer" ? .systemGreen : .systemOrange, in: stage)
        default: break
        }
        accent(raceID: raceID, on: caster, in: stage)
    }

    static func actorScale(_ actor: BattleActor) -> CGFloat {
        2 * actor.fieldScale * (actor.isBoss ? 1.5 : 1)
    }

    static func levelUp(on actor: BattleActor, in stage: SKNode) {
        groundImpact("holy_glow", at: actor.position, scale: actorScale(actor), in: stage)
        if !reduceMotion {
            actor.sprite.run(.sequence([.moveBy(x: 0, y: 16, duration: 0.16),
                                        .moveBy(x: 0, y: -16, duration: 0.2)]), withKey: "cheer")
        }
    }

    static func bannerSparks(at point: CGPoint, color: UIColor, spread: CGFloat, in stage: SKNode) {
        for side in [-1.0, 1.0] {
            play(spark, at: point + CGVector(dx: side * spread, dy: 0), scale: 2, tint: color, z: 30_900, in: stage)
        }
    }
}

/// The cartoon skills and battle rings (Shared/Art cartoon-element-effects-20261207 and
/// cartoon-spells-map-pins-20261207; Jurgen, 2026-12-08: "start implementing the new skills and battle
/// rings now"). Each skill plays its element family's four tracks of four drawings: a cast at the
/// caster's hands and chest (80 ms a drawing), a bolt to the target (80 ms, looped), an impact on it
/// (60 ms; the hit lands on its second drawing, the art's peak) and a ground ring and glow behind its
/// feet (120 ms, once). Buffs show no impact (the art's routing hold: no slash on a blessing). The
/// selection rings (party cyan, opponent orange-red) replace the old ones, never stacked.
///
/// In the bundle since the art's release (Jurgen, 2026-12-08): `art/cartoon/spells/fx/<family>/<track>_0N.png`
/// and the round icons in `art/cartoon/spells/icons/<skill>.png`, played in the cartoon world only
/// (`DebugLaunch.cartoonWorld`). Earth's family (element review-04, revision 3) and the earth skills' icons
/// (Mud Shot and Stone Spike revision 2, Rock Throw's original) joined them in 0.9.351. A debug launch can point `TALES_OF_DORLUNE_SPELLFX` (the effects' selected-assets.json) and
/// `TALES_OF_DORLUNE_SPELLART` (the cast cards' and icons') at other art instead.
@MainActor
enum CartoonFX {
    struct Family {
        let cast: [SKTexture]
        let projectile: [SKTexture]
        let impact: [SKTexture]
        let ground: [SKTexture]
        let glow: [SKTexture]
    }

    struct Rings {
        let party: [SKTexture]
        let partyGlow: [SKTexture]
        let opponent: [SKTexture]
        let opponentGlow: [SKTexture]
    }

    /// The drawing Reduce Motion holds for a track's whole lifetime (the art's `reduce_motion_frame`).
    static let heldFrame = 1

    private static var files: [String: [String: String]]? = loadEffects()
    private static var skillArt: [String: [String: String]]? = loadSkillArt()
    private static var families: [String: Family?] = [:]
    private static var icons: [String: UIImage?] = [:]

    static var enabled: Bool { DebugLaunch.cartoonWorld && files != nil }

    /// `family/track_0N` → its file: a debug launch's selected-assets.json, else the bundled set.
    private static func loadEffects() -> [String: [String: String]]? {
        guard DebugLaunch.cartoonWorld else { return nil }
        #if DEBUG
        if DebugLaunch.isActive, let path = ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_SPELLFX"], !path.isEmpty {
            guard let data = FileManager.default.contents(atPath: path),
                  let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
            var out: [String: [String: String]] = [:]
            for entry in list {
                guard let file = entry["file"] as? String, let family = entry["family"] as? String,
                      let name = file.split(separator: "/").last?.replacingOccurrences(of: ".png", with: "") else { continue }
                // "review-01-fire" → "fire"; "review-10-selection-rings" → "selection-rings".
                let key = family.split(separator: "-").dropFirst(2).joined(separator: "-")
                out[key, default: [:]][name] = file
            }
            return out.isEmpty ? nil : out
        }
        #endif
        guard let root = Bundle.main.resourceURL?.appendingPathComponent("art/cartoon/spells/fx"),
              let families = try? FileManager.default.contentsOfDirectory(atPath: root.path) else { return nil }
        var out: [String: [String: String]] = [:]
        for family in families {
            let folder = root.appendingPathComponent(family)
            for file in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where file.hasSuffix(".png") {
                out[family, default: [:]][String(file.dropLast(4))] = folder.appendingPathComponent(file).path
            }
        }
        return out.isEmpty ? nil : out
    }

    /// Skill → its `icon` file: a debug launch's selected-assets.json, else the bundled icons.
    private static func loadSkillArt() -> [String: [String: String]]? {
        guard DebugLaunch.cartoonWorld else { return nil }
        #if DEBUG
        if DebugLaunch.isActive, let path = ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_SPELLART"], !path.isEmpty {
            guard let data = FileManager.default.contents(atPath: path),
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let skills = root["skills"] as? [String: [String: String]] else { return nil }
            return skills
        }
        #endif
        guard let folder = Bundle.main.resourceURL?.appendingPathComponent("art/cartoon/spells/icons"),
              let files = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return nil }
        var out: [String: [String: String]] = [:]
        for file in files where file.hasSuffix(".png") {
            out[String(file.dropLast(4))] = ["icon": folder.appendingPathComponent(file).path]
        }
        return out.isEmpty ? nil : out
    }

    private static func textures(_ family: String, _ track: String) -> [SKTexture] {
        guard let names = files?[family] else { return [] }
        return (1...4).compactMap { index in
            guard let file = names[String(format: "%@_%02d", track, index)], let image = UIImage(contentsOfFile: file) else { return nil }
            let texture = SKTexture(image: image)
            texture.filteringMode = .linear
            return texture
        }
    }

    static func family(_ name: String) -> Family? {
        if let found = families[name] { return found }
        let made: Family? = {
            let cast = textures(name, "cast"), fly = textures(name, "projectile"), impact = textures(name, "impact"),
                ground = textures(name, "ground"), glow = textures(name, "glow")
            guard cast.count == 4, impact.count == 4, ground.count == 4 else { return nil }
            return Family(cast: cast, projectile: fly, impact: impact, ground: ground, glow: glow)
        }()
        families[name] = made
        return made
    }

    static var rings: Rings? = {
        guard enabled else { return nil }
        let party = textures("selection-rings", "party"), opponent = textures("selection-rings", "opponent")
        guard party.count == 4, opponent.count == 4 else { return nil }
        return Rings(party: party, partyGlow: textures("selection-rings", "party_glow"),
                     opponent: opponent, opponentGlow: textures("selection-rings", "opponent_glow"))
    }()

    /// A skill's round icon (its own disc and cream rim), for the battle buttons.
    static func icon(_ skillID: String) -> UIImage? {
        guard DebugLaunch.cartoonWorld else { return nil }
        if let found = icons[skillID] { return found }
        let image = skillArt?[skillID]?["icon"].flatMap(UIImage.init(contentsOfFile:))
        icons[skillID] = image
        return image
    }

    /// The buffs the art's routing left open (mapping.json `semantic_hold`), each given a family here
    /// until Jurgen picks (2026-12-08): a cast, then a ground ring and glow under each one it touches,
    /// never an impact.
    static let heldDefaults: [String: String] = [
        "bless": "light", "holy_glow": "light", "bridge_of_light": "light",
        "protection": "metal", "guardianship": "metal",
        "boost": "fire", "super_boost": "fire", "berserk": "fire",
        "animal_training": "wood", "beast_lore": "neutral",
    ]

    /// Which family a skill plays: a held buff's default, healing for heals and revives, its element's,
    /// else neutral (mapping.json's `candidate_family` for every routed skill comes out the same).
    static func familyName(for skill: SkillDef) -> String {
        if let held = heldDefaults[skill.id] { return held }
        if skill.kind == .heal || skill.kind == .revive { return "healing" }
        if skill.kind == .curse { return "dark" }
        if let element = skill.element, element != .neutral { return element.rawValue }
        return "neutral"
    }

    /// Whether it lands with an impact (attacks, heals, curses), or only rings the ground (buffs, fields).
    static func impacts(_ skill: SkillDef) -> Bool {
        heldDefaults[skill.id] == nil && skill.kind != .buff
    }

    /// Plays one track at `point`, `size` points across (its drawings' own aspect), `perFrame` a drawing;
    /// Reduce Motion holds `heldFrame` for as long. Smooth art: placed as is, not on the pixel grid.
    @discardableResult
    static func play(_ frames: [SKTexture], at point: CGPoint, width: CGFloat, perFrame: TimeInterval,
                     z: CGFloat = 20_000, additive: CGFloat? = nil, anchor: CGPoint = CGPoint(x: 0.5, y: 0.5),
                     in parent: SKNode) -> TimeInterval {
        guard let first = frames.first else { return 0 }
        let aspect = first.size().height / max(1, first.size().width)
        let node = SKSpriteNode(texture: first, size: CGSize(width: width, height: width * aspect))
        node.anchorPoint = anchor
        node.position = point
        node.zPosition = z
        if let additive {
            node.blendMode = .add
            node.alpha = additive
        }
        parent.addChild(node)
        let duration = Double(frames.count) * perFrame
        if BattlePixels.reduceMotion {
            node.texture = frames[min(heldFrame, frames.count - 1)]
            node.run(.sequence([.wait(forDuration: duration), .removeFromParent()]))
        } else {
            node.run(.sequence([.animate(with: frames, timePerFrame: perFrame), .removeFromParent()]))
        }
        return duration
    }

    /// A selection ring, one drawing held (its size never changes), its light over it brightening and
    /// dimming on a calm 2.2 s sine (1.1 s up, 1.1 s down), every ring on the battle's one clock
    /// (`ringPulse(at:)`), so the party's cyan and the opponents' orange peak together; Reduce Motion
    /// holds the light at its midpoint. (Till 0.9.336 ring and light turned through their four drawings
    /// at 0.12 s each, a 0.48 s loop each started on its own: Jurgen, 2026-12-10, IMG_8340, "too fast".)
    static func ring(_ frames: [SKTexture], glow: [SKTexture], size: CGSize) -> SKSpriteNode {
        let ring = SKSpriteNode(texture: frames[min(heldFrame, frames.count - 1)], size: size)
        if !glow.isEmpty {
            let light = SKSpriteNode(texture: glow[min(heldFrame, glow.count - 1)], size: size)
            light.blendMode = .add
            light.alpha = ringPulse.mid
            light.zPosition = 0.1
            ring.addChild(light)
            if !BattlePixels.reduceMotion {
                light.alpha = ringPulse(at: CACurrentMediaTime())
                light.run(.repeatForever(.customAction(withDuration: 1) { node, _ in
                    node.alpha = ringPulse(at: CACurrentMediaTime())
                }), withKey: "pulse")
            }
        }
        return ring
    }

    /// The rings' light: its period, and the alpha it swings round and by.
    static let ringPulse = (period: 2.2, mid: CGFloat(0.6), swing: CGFloat(0.2))

    /// The rings' light at `time` on the one shared clock (the media clock), a full sine eased in and out.
    static func ringPulse(at time: CFTimeInterval) -> CGFloat {
        let phase = time.truncatingRemainder(dividingBy: ringPulse.period) / ringPulse.period
        return ringPulse.mid - ringPulse.swing * CGFloat(cos(2 * .pi * phase))
    }

    /// The bolt from `start` to `end`, its drawings looping as it flies; it's drawn heading right, so
    /// it turns to face its way. None under Reduce Motion (the impact says it all).
    static func fly(_ frames: [SKTexture], from start: CGPoint, to end: CGPoint, width: CGFloat, in stage: SKNode) -> TimeInterval {
        guard !BattlePixels.reduceMotion, let first = frames.first else { return 0 }
        let dx = end.x - start.x, dy = end.y - start.y
        let duration = max(0.25, min(0.5, Double(hypot(dx, dy)) / 700))
        let aspect = first.size().height / max(1, first.size().width)
        let node = SKSpriteNode(texture: first, size: CGSize(width: width, height: width * aspect))
        node.position = start
        node.zPosition = 20_000
        // Leftward flights are mirrored, not turned upside down; a steep one leans toward its way.
        if dx < 0 { node.xScale = -1 }
        node.zRotation = dx < 0 ? -atan2(dy, -dx) : atan2(dy, dx)
        stage.addChild(node)
        node.run(.repeatForever(.animate(with: frames, timePerFrame: 0.08)))
        node.run(.sequence([.move(to: end, duration: duration), .removeFromParent()]))
        return duration
    }
}
