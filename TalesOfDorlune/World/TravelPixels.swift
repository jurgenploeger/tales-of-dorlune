import SpriteKit

/// Deliberate visual steps on the device-pixel grid, shared by the two world renderers.
enum TravelPixels {
    static let depth: CGFloat = 30_000

    static func opacity(_ levels: [CGFloat], step: TimeInterval) -> SKAction {
        .sequence(levels.flatMap { [.wait(forDuration: step), .fadeAlpha(to: $0, duration: 0)] })
    }

    @discardableResult
    static func portal(_ style: String, at feet: CGPoint, duration: TimeInterval, tint: UIColor? = nil, in parent: SKNode) -> SKNode {
        let frames = BattlePixels.frames("travel_\(style)", width: 48, height: 96, count: 6)
        let textures = frames.isEmpty ? BattlePixels.spark : frames
        let still = BattlePixels.reduceMotion
        let initial = textures[still ? min(3, textures.count - 1) : 0]
        let gate = BattlePixels.sprite(initial, scale: 1, in: parent)
        gate.anchorPoint = CGPoint(x: 0.5, y: 0)
        BattlePixels.position(gate, at: feet, in: parent)
        gate.zPosition = depth
        if let tint {
            gate.color = tint
            gate.colorBlendFactor = 0.62
        }
        parent.addChild(gate)
        let animation: SKAction = still ? .wait(forDuration: duration)
            : .animate(with: textures, timePerFrame: duration / Double(textures.count))
        gate.run(.sequence([animation, .removeFromParent()]))
        return gate
    }

    static func mote(from start: CGPoint, to end: CGPoint, tint: UIColor, delay: TimeInterval, in parent: SKNode) {
        let spark = BattlePixels.sprite(BattlePixels.spark[1], scale: 0.4, in: parent)
        spark.color = tint
        spark.colorBlendFactor = 0.75
        spark.zPosition = depth + 1
        spark.isHidden = true
        BattlePixels.position(spark, at: start, in: parent)
        parent.addChild(spark)
        let flight: TimeInterval = 0.55
        let move = SKAction.customAction(withDuration: flight) { [weak parent] node, elapsed in
            MainActor.assumeIsolated {
                guard let parent, let sprite = node as? SKSpriteNode else { return }
                let t = min(1, floor(elapsed / CGFloat(flight) * 10) / 10)
                let point = start + (end - start) * t + CGVector(dx: 0, dy: sin(t * .pi) * 18)
                BattlePixels.position(sprite, at: point, in: parent)
            }
        }
        spark.run(.sequence([.wait(forDuration: delay), .unhide(), move, .removeFromParent()]))
    }

    static func bridge(at feet: CGPoint, in parent: SKNode) {
        BattlePixels.impact("bridge_of_light", at: feet + CGVector(dx: 0, dy: 23),
                            scale: 1.15, z: depth, in: parent)
    }
}

/// The feather's departure and arrival use the same silhouettes and timing on the continent and
/// individual maps. The item that was used remains visible in the feather trail.
enum FeatherMagic {
    static let height: CGFloat = 90
    static let drop: TimeInterval = 0.85
    static let appear: TimeInterval = 0.45
    private static let count = 12
    private static let flight: TimeInterval = 1.2
    private static let stagger: TimeInterval = 0.04
    static let length = flight + stagger * Double(count - 1)

    @discardableResult
    static func away(_ player: Walker, in parent: SKNode, then done: @escaping () -> Void) -> SKNode {
        let portal = TravelPixels.portal("feather", at: player.position, duration: length, in: parent)
        if BattlePixels.reduceMotion {
            player.run(.sequence([.wait(forDuration: length), .fadeAlpha(to: 0, duration: 0)]), withKey: "feather")
        } else {
            gust(around: player.position, backwards: true, in: parent)
            player.sprite.run(.sequence([.wait(forDuration: length - drop), lift(upward: true)]), withKey: "feather")
            player.run(.sequence([.wait(forDuration: length - appear), TravelPixels.opacity([0.7, 0.35, 0], step: appear / 3)]), withKey: "feather")
        }
        parent.run(.sequence([.wait(forDuration: length), .run(done)]))
        return portal
    }

    static func hold(_ player: Walker) {
        player.removeAction(forKey: "feather")
        player.sprite.removeAction(forKey: "feather")
        player.alpha = 0
        player.sprite.position = CGPoint(x: 0, y: BattlePixels.reduceMotion ? 0 : height)
    }

    static func arrive(_ player: Walker, in parent: SKNode, then done: @escaping () -> Void) {
        TravelPixels.portal("feather", at: player.position, duration: length, in: parent)
        if BattlePixels.reduceMotion {
            player.sprite.position = .zero
            player.run(.sequence([.wait(forDuration: appear), .fadeAlpha(to: 1, duration: 0)]), withKey: "feather")
        } else {
            gust(around: player.position, backwards: false, in: parent)
            player.run(TravelPixels.opacity([0.35, 0.7, 1], step: appear / 3), withKey: "feather")
            player.sprite.run(lift(upward: false), withKey: "feather")
        }
        parent.run(.sequence([.wait(forDuration: drop), .run(done)]))
    }

    private static func lift(upward: Bool) -> SKAction {
        let travel = SKAction.customAction(withDuration: drop) { node, elapsed in
            let raw = min(1, elapsed / CGFloat(drop))
            let stepped = floor(raw * 16) / 16
            let amount = upward ? stepped * stepped : (1 - stepped) * (1 - stepped)
            node.position.y = (amount * height).rounded()
        }
        return .sequence([travel, .moveTo(y: upward ? height : 0, duration: 0)])
    }

    private static func gust(around feet: CGPoint, backwards: Bool, in parent: SKNode) {
        let texture = BattlePixels.frames("travel_feather_mote", width: 18, height: 18, count: 1).first
            ?? BattlePixels.spark[1]
        let scale = 18 / max(1, texture.size().width)
        for index in 0..<count {
            let feather = BattlePixels.sprite(texture, scale: scale, in: parent)
            feather.zPosition = TravelPixels.depth + 1
            feather.isHidden = true
            feather.xScale = index.isMultiple(of: 2) ? 1 : -1
            parent.addChild(feather)
            let phase = CGFloat(index) / CGFloat(count) * 2 * .pi
            let drift = SKAction.customAction(withDuration: flight) { [weak parent] node, elapsed in
                MainActor.assumeIsolated {
                    guard let parent, let sprite = node as? SKSpriteNode else { return }
                    let progress = min(1, floor(elapsed / CGFloat(flight) * 18) / 18)
                    let p = backwards ? progress : 1 - progress
                    let angle = phase + p * 4.4 * .pi
                    let radius = 34 - 14 * p
                    let point = feet + CGVector(dx: cos(angle) * radius, dy: 6 + p * 140 + sin(angle) * radius * 0.35)
                    BattlePixels.position(sprite, at: point, in: parent)
                }
            }
            let order = backwards ? count - 1 - index : index
            feather.run(.sequence([.wait(forDuration: Double(order) * stagger), .unhide(), drift, .removeFromParent()]))
        }
    }
}
