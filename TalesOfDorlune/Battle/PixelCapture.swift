import SpriteKit

/// The same seal sequence runs in battle and in the story reenactment. Only battle awards the capture.
enum PixelCapture {
    static func animation(from thrower: BattleActor, to target: BattleActor, success: Bool, wobbles: Int,
                          art: String? = nil, field: CGSize, in stage: SKNode) -> SKAction {
        let still = BattlePixels.reduceMotion
        let dim = SKSpriteNode(color: .black, size: CGSize(width: field.width * 3, height: field.height * 3))
        dim.position = CGPoint(x: field.width / 2, y: field.height / 2)
        dim.zPosition = 14_000
        dim.alpha = 0
        stage.addChild(dim)
        dim.run(.fadeAlpha(to: still ? 0.18 : 0.35, duration: 0.4))

        let texture = ArtLibrary.shared.sprite(art ?? "item_seal_stone").texture
        let stone = BattlePixels.sprite(texture, scale: 34 / max(1, texture.size().width), in: stage)
        stone.zPosition = 15_000
        let lifted = thrower.center + CGVector(dx: 0, dy: 22)
        let hover = target.center + CGVector(dx: 0, dy: target.height * 0.5 + 30)
        BattlePixels.position(stone, at: still ? hover : thrower.center, in: stage)
        stage.addChild(stone)
        let lift = snapped(stone, from: thrower.center, to: lifted, duration: 0.25, in: stage)
        let trail = SKAction.repeat(.sequence([.run { [weak stone, weak stage] in
            guard let stone, let stage else { return }
            BattlePixels.play(BattlePixels.spark, at: stone.position, scale: 0.55, tint: .systemTeal, z: 14_900, in: stage)
        }, .wait(forDuration: 0.05)]), count: 12)
        let glide = snapped(stone, from: lifted, to: hover, duration: 0.6, arc: 25, in: stage)

        let feet = target.position
        let runeScale = max(1.25, target.height * 1.1 / 64)
        let runeFrames = BattlePixels.art("rune", 64, 32, 4)
        let rune = BattlePixels.sprite(runeFrames[still ? 3 : 0], scale: runeScale, in: stage)
        BattlePixels.position(rune, at: feet, in: stage)
        rune.zPosition = 14_600
        let markFrames = BattlePixels.art("seal_mark", 7, 7, 2)
        let marks = (0..<wobbles).map { index in
            let angle = CGFloat(index) / CGFloat(wobbles) * 2 * .pi + .pi / 2
            let point = feet + CGVector(dx: cos(angle) * rune.size.width * 0.42, dy: sin(angle) * rune.size.height * 0.28)
            let mark = BattlePixels.sprite(markFrames[0], scale: runeScale, in: stage)
            BattlePixels.position(mark, at: point, in: stage)
            mark.zPosition = rune.zPosition + 1
            return mark
        }
        let beam = beam(from: feet, to: hover, in: stage)
        beam.isHidden = true
        let light = UIColor(red: 0.6, green: 1, blue: 0.92, alpha: 1)
        var steps: [SKAction] = [
            still ? .wait(forDuration: 0.85) : .sequence([lift, .group([glide, trail])]),
            .run { [weak stage] in
                guard let stage else { return }
                stage.addChild(rune)
                if !still { rune.run(.animate(with: runeFrames, timePerFrame: 0.075)) }
                beam.isHidden = false
            },
            .wait(forDuration: 0.3),
            .run { [weak stage, weak target] in
                guard let stage, let target else { return }
                marks.forEach { stage.addChild($0) }
                if !still { spiral(from: feet, to: hover, in: stage) }
                // Retain the source silhouette and contact point throughout the transfer.
                target.sprite.color = light
                if still {
                    target.run(.sequence([.wait(forDuration: 0.6), .hide()]), withKey: "sealed")
                } else {
                    target.sprite.colorBlendFactor = 0.55
                    target.run(.sequence([.wait(forDuration: 0.15), .fadeAlpha(to: 0.65, duration: 0),
                                          .wait(forDuration: 0.15), .fadeAlpha(to: 0.3, duration: 0),
                                          .wait(forDuration: 0.15), .fadeAlpha(to: 0, duration: 0)]), withKey: "sealed")
                }
            },
            .wait(forDuration: 0.9),
            .run { [weak beam, weak target] in
                beam?.removeFromParent()
                // Match the battle's ordinary hidden-fighter state instead of leaving isHidden set.
                if let target, still {
                    target.alpha = 0
                    target.isHidden = false
                }
            },
        ]
        for index in 0..<wobbles {
            let nudge = CGVector(dx: index.isMultiple(of: 2) ? 3 : -3, dy: 2)
            let wobble = SKAction.sequence([
                snapped(stone, from: hover, to: hover + nudge, duration: 0.08, in: stage),
                snapped(stone, from: hover + nudge, to: hover, duration: 0.16, in: stage),
            ])
            steps += [.wait(forDuration: 0.32), .run { [weak stage, weak stone] in
                guard let stage else { return }
                marks[index].texture = markFrames[1]
                BattlePixels.play(BattlePixels.spark, at: hover, scale: 1.2, tint: light, z: 14_999, in: stage)
                if !still { stone?.run(wobble, withKey: "wobble") }
            }, .wait(forDuration: 0.3)]
        }
        let outcome = BattlePixels.art(success ? "seal_close" : "seal_break", 32, 32, 5)
        steps += [.wait(forDuration: 0.35), .run { [weak stage, weak target, weak stone] in
            guard let stage, let target else { return }
            rune.removeFromParent()
            marks.forEach { $0.removeFromParent() }
            target.sprite.colorBlendFactor = 0
            BattlePixels.play(outcome, at: hover, scale: 2.2, z: 15_001, in: stage)
            if success {
                Effects.floatingText(L("Sealed!"), color: Nodes.gold, at: hover + CGVector(dx: 0, dy: 36), in: stage, size: 24)
            } else {
                stone?.isHidden = true
                if !still { spiral(from: feet, to: hover, reverse: true, in: stage) }
            }
        }]
        if success {
            steps += [.wait(forDuration: 0.74), still ? .wait(forDuration: 0.45) :
                      snapped(stone, from: hover, to: thrower.center, duration: 0.45, in: stage)]
        } else {
            steps += [.wait(forDuration: 0.45), .run { [weak target] in
                guard let target else { return }
                target.position = target.home
                target.run(.fadeIn(withDuration: still ? 0 : 0.15), withKey: "freed")
            }, .wait(forDuration: 0.22), .run { [weak stage, weak target] in
                guard let stage, let target else { return }
                Effects.floatingText(L("Broke free!"), color: .white, at: target.top, in: stage, size: 18)
            }]
        }
        steps += [.run { [weak stone, weak dim] in
            stone?.removeFromParent()
            dim?.run(.sequence([.fadeOut(withDuration: 0.3), .removeFromParent()]), withKey: "dim")
        }, .wait(forDuration: 0.3)]
        return .sequence(steps)
    }

    private static func snapped(_ sprite: SKSpriteNode, from: CGPoint, to: CGPoint, duration: TimeInterval,
                                arc: CGFloat = 0, in stage: SKNode) -> SKAction {
        .customAction(withDuration: duration) { [weak stage, weak sprite] _, time in
            MainActor.assumeIsolated {
                guard let stage, let sprite else { return }
                let t = min(1, time / CGFloat(duration))
                let travel = from + (to - from) * t
                BattlePixels.position(sprite, at: travel + CGVector(dx: 0, dy: 4 * arc * t * (1 - t)), in: stage)
            }
        }
    }

    private static func beam(from feet: CGPoint, to hover: CGPoint, in stage: SKNode) -> SKNode {
        let frames = BattlePixels.art("beam", 8, 16, 4)
        let beam = SKCropNode()
        beam.position = feet
        beam.zPosition = 14_500
        let height = max(1, hover.y - feet.y)
        let mask = SKSpriteNode(color: .white, size: CGSize(width: 40, height: height))
        mask.anchorPoint = CGPoint(x: 0.5, y: 0)
        beam.maskNode = mask
        stage.addChild(beam)
        let step = BattlePixels.sprite(frames[0], scale: 1.3, in: beam).size.height
        for y in stride(from: step / 2, to: height + step / 2, by: step) {
            let tile = BattlePixels.sprite(frames[0], scale: 1.3, in: beam)
            BattlePixels.position(tile, at: CGPoint(x: 0, y: y), in: beam)
            beam.addChild(tile)
            if !BattlePixels.reduceMotion { tile.run(.repeatForever(.animate(with: frames, timePerFrame: 0.08))) }
        }
        return beam
    }

    private static func spiral(from feet: CGPoint, to hover: CGPoint, reverse: Bool = false, in stage: SKNode) {
        let frames = BattlePixels.art("spiral", 32, 32, 4)
        for segment in 0..<3 {
            let progress = CGFloat(segment + 1) / 4
            let point = feet + (hover - feet) * progress
            let order = reverse ? 2 - segment : segment
            stage.run(.sequence([.wait(forDuration: Double(order) * 0.12), .run { [weak stage] in
                guard let stage else { return }
                BattlePixels.play(frames, at: point, scale: 1.35 - 0.35 * progress, z: 14_700, in: stage)
            }]))
        }
    }
}
