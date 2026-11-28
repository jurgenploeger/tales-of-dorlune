import SpriteKit

/// Poison and curses (Fairyland Online's dark arts): the spell sinking into its target, the word as it
/// takes hold, and poison's bite at the end of each round; and any stat a spell raises or lowers
/// (a buff, a curse), by how much. The marks by the HP bar are BattleActor's.
extension SkillEffects {
    /// Poison is purple, a curse crimson, so the two never look alike.
    static let poisonPurple = UIColor(red: 0.74, green: 0.42, blue: 1, alpha: 1)
    static let poisonLilac = UIColor(red: 0.88, green: 0.72, blue: 1, alpha: 1)
    static let curseCrimson = UIColor(red: 0.86, green: 0.24, blue: 0.38, alpha: 1)
    static let iceBlue = UIColor(red: 0.62, green: 0.88, blue: 1, alpha: 1)

    /// The colour of an ailment's word, marks and effects.
    static func color(of effect: Ailment) -> UIColor {
        switch effect {
        case .poison: poisonPurple
        case .curse: curseCrimson
        case .freeze: iceBlue
        }
    }

    /// The poison or curse taking hold: its word over the target's head.
    static func afflicted(_ target: BattleActor, effect: Ailment, in parent: SKNode) {
        let tint = color(of: effect)
        switch effect {
        case .poison: bubbles(on: target, count: 5, in: parent)
        case .curse:
            BattlePixels.play(BattlePixels.art("lowered", 11, 13, 1), at: target.center,
                              scale: 1.5, in: parent)
        case .freeze: frostCrackle(on: target, in: parent)
        }
        let word = switch effect {
        case .poison: L("Poisoned!")
        case .curse: L("Cursed!")
        case .freeze: L("Frozen!")
        }
        Effects.floatingText(word, color: tint, at: target.top + CGVector(dx: 0, dy: 10), in: parent, size: 14)
    }

    /// A transient confirmation apart from the clear-centred shell held by BattleActor.
    static func frostCrackle(on target: BattleActor, in parent: SKNode) {
        BattlePixels.play(BattlePixels.spark, at: target.position, scale: 0.9, tint: iceBlue, in: parent)
    }

    /// A frozen fighter's turn passing by: it shivers in place inside the ice.
    static func frozenShiver(on target: BattleActor, in parent: SKNode) {
        if !BattlePixels.reduceMotion {
            target.run(.sequence([
                .moveBy(x: 2, y: 0, duration: 0.04), .moveBy(x: -4, y: 0, duration: 0.06),
                .moveBy(x: 4, y: 0, duration: 0.06), .moveBy(x: -2, y: 0, duration: 0.04),
            ]), withKey: "shudder")
        }
        Effects.floatingText(L("Frozen!"), color: iceBlue, at: target.top + CGVector(dx: 0, dy: 10), in: parent, size: 14)
    }

    /// Poison's bite at the end of a round: the target shudders purple and bubbles rise off it.
    static func poisonBite(on target: BattleActor, in parent: SKNode) {
        bubbles(on: target, count: 4, in: parent)
        guard !BattlePixels.reduceMotion else { return }
        target.run(.sequence([
            .moveBy(x: 3, y: 0, duration: 0.05), .moveBy(x: -6, y: 0, duration: 0.08), .moveBy(x: 3, y: 0, duration: 0.05),
        ]), withKey: "shudder")
    }

    /// Raised stats: the blue of the up-arrow mark by the HP bar.
    static let raiseBlue = UIColor(red: 0.45, green: 0.8, blue: 1, alpha: 1)
    /// Lowered stats: the curse's crimson, lighter so it reads on the field.
    static let lowerRose = UIColor(red: 1, green: 0.55, blue: 0.62, alpha: 1)

    /// Stats raised or lowered: each by name and by how much over the fighter's head ("ATK +25%"
    /// in blue, "DEF −20%" in rose), held long enough to read, with motes of light rising off
    /// them for a raise and sinking for a drop.
    static func statChanges(_ changes: [StatChange], on target: BattleActor, in parent: SKNode) {
        guard !changes.isEmpty else { return }
        for (index, change) in changes.enumerated() {
            let line = NameTag("\(change.stat.short) \(BattleController.percent(change.amount))",
                               color: change.amount > 0 ? raiseBlue : lowerRose, size: 14, alignment: .center)
            line.position = target.top + CGVector(dx: 0, dy: 30 + CGFloat(index) * 17)
            line.zPosition = 21_500
            line.isHidden = true
            parent.addChild(line)
            line.run(.sequence([
                .wait(forDuration: Double(index) * 0.08),
                .unhide(), .wait(forDuration: 0.9), .fadeOut(withDuration: 0.35), .removeFromParent(),
            ]))
        }
        for up in [false, true] where changes.contains(where: { ($0.amount > 0) == up }) {
            let sign = BattlePixels.art(up ? "raised" : "lowered", 11, 13, 1)
            let point = target.center + CGVector(dx: up ? 15 : -15, dy: up ? -10 : 10)
            if BattlePixels.reduceMotion {
                BattlePixels.play(sign, at: point, scale: 1, in: parent)
            } else {
                BattlePixels.travel(sign, from: point, to: point + CGVector(dx: 0, dy: up ? 40 : -34),
                                    scale: 1, duration: 0.6, in: parent)
            }
        }
    }

    /// Hard-edged ring bubbles stagger upward without additive blending or radial light.
    private static func bubbles(on target: BattleActor, count: Int, in parent: SKNode) {
        guard let texture = fxTexture("bubble") else {
            BattlePixels.play(BattlePixels.art("poison", 11, 13, 1), at: target.center, scale: 1, in: parent)
            return
        }
        texture.filteringMode = .nearest
        if BattlePixels.reduceMotion {
            BattlePixels.play([texture, texture, texture, texture], at: target.center, scale: 1.5, tint: poisonPurple, in: parent)
            return
        }
        for index in 0..<count {
            let bubble = BattlePixels.sprite(texture, scale: index.isMultiple(of: 2) ? 1 : 1.4, in: parent)
            bubble.color = index.isMultiple(of: 3) ? poisonLilac : poisonPurple
            bubble.colorBlendFactor = 0.8
            let start = target.position + CGVector(dx: CGFloat(index % 3 - 1) * 12, dy: 8 + CGFloat(index) * 6)
            BattlePixels.position(bubble, at: start, in: parent)
            bubble.zPosition = 18_500
            bubble.isHidden = true
            parent.addChild(bubble)
            let rise = SKAction.customAction(withDuration: 0.5) { [weak parent] node, time in
                MainActor.assumeIsolated {
                    guard let parent, let bubble = node as? SKSpriteNode else { return }
                    BattlePixels.position(bubble, at: start + CGVector(dx: 0, dy: time * 56), in: parent)
                }
            }
            bubble.run(.sequence([.wait(forDuration: Double(index) * 0.05), .unhide(), rise, .removeFromParent()]))
        }
    }
}
