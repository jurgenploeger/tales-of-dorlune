import SpriteKit

extension BattlePixels {
    static func masteryStart(caster: BattleActor?, color: UIColor, field: CGSize, rank: Int, in stage: SKNode) -> SKNode {
        let dim = SKSpriteNode(color: .black, size: CGSize(width: field.width * 3, height: field.height * 3))
        dim.position = CGPoint(x: field.width / 2, y: field.height / 2)
        dim.zPosition = -9_000
        dim.alpha = reduceMotion ? 0.15 : 0
        stage.addChild(dim)
        if !reduceMotion { dim.run(.fadeAlpha(to: 0.6, duration: 0.25)) }
        if let caster {
            let scale = 1.4 + 0.25 * CGFloat(rank - 1)
            play(art("rune", 64, 32, 4), at: caster.position, scale: scale, tint: color, z: caster.zPosition - 1, in: stage)
            groundImpact("holy_glow", at: caster.position, scale: scale, tint: color, in: stage)
        }
        return dim
    }

    static func masteryFinale(on targets: [BattleActor], style: String, color: UIColor, field: CGSize, rank: Int, in stage: SKNode) {
        masteryBeat(on: targets, style: style, color: nil, field: field, rank: rank, in: stage)
        guard rank >= 4, !reduceMotion else { return }
        stage.run(.sequence([.wait(forDuration: 0.4), .run { [weak stage] in
            guard let stage else { return }
            masteryBeat(on: targets, style: style, color: rank >= 5 ? nil : color, field: field, rank: rank,
                        legendary: rank >= 5, in: stage)
        }]))
    }

    private static func masteryBeat(on targets: [BattleActor], style: String, color: UIColor?, field: CGSize,
                                    rank: Int, legendary: Bool = false, in stage: SKNode) {
        guard !targets.isEmpty else { return }
        let skill = switch style {
        case "fire": "meteor_blast"
        case "water": "dancing_fountain"
        case "stone": "stone_spike"
        case "leaves": "leaf_storm"
        case "holy", "heal": "holy_glow"
        case "whirlwind": "whirlwind"
        default: "double_combo"
        }
        for (index, target) in targets.enumerated() {
            let tint = legendary ? SkillEffects.rainbow[index % SkillEffects.rainbow.count] : color
            let scale = (1.5 + 0.2 * CGFloat(rank - 1)) * target.fieldScale
            if ["holy_glow", "stone_spike", "dancing_fountain"].contains(skill) {
                groundImpact(skill, at: target.position, scale: scale, tint: tint, in: stage)
            } else {
                impact(skill, at: target.center, scale: scale, tint: tint, in: stage)
            }
        }
        if style == "water", !reduceMotion {
            let crest = art("wave", 64, 32, 4)
            let width = sprite(crest[0], scale: 1.5, in: stage).size.width
            let band = Int(ceil(field.width / width)) + 1
            let height = targets.map(\.position.y).reduce(0, +) / CGFloat(targets.count)
            for index in 0..<band {
                let end = CGPoint(x: (CGFloat(index) + 0.5) * width, y: height)
                let start = CGPoint(x: end.x - width, y: height)
                travel(crest, from: start, to: end, scale: 1.5, duration: 0.55, in: stage)
            }
        }
    }

    static func masteryEnd(_ dim: SKNode, color: UIColor, field: CGSize, rank: Int, in stage: SKNode) {
        dim.run(.sequence([.fadeOut(withDuration: 0.45), .removeFromParent()]))
        guard !reduceMotion else { return }
        for index in 0..<(rank + 3) {
            let tint = rank >= 5 ? SkillEffects.rainbow[index % SkillEffects.rainbow.count] : color
            let x = field.width * CGFloat(index + 1) / CGFloat(rank + 4)
            let y = field.height * (index.isMultiple(of: 2) ? 0.71 : 0.81)
            play(spark, at: CGPoint(x: x, y: y), scale: 1.25, tint: tint, z: 19_500, in: stage)
        }
    }
}
