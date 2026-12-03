import SpriteKit
import UIKit

/// The time of day and the weather over a map. The light follows the game clock (`GameClock`): warm
/// at dawn and dusk, deep blue at night, and the clouds of the weather (`Weather`) dim it further.
/// Settings can switch either off: then it's always midday, or always clear.
/// Rain falls in slanting streaks and rings the ground, a storm adds lightning, fog drifts past in
/// banks, and snow flurries. When the weather turns, the old fades out as the new fades in. A dark
/// map (a cave) has no sky. It lives on the camera, so a battle's backdrop is the map without it.
final class Sky {
    private let shade = SKSpriteNode(color: .white, size: CGSize(width: 3000, height: 3000))
    /// The night's moonlit haze over the shade: one flat navy sheet at a fraction of its alpha, which
    /// mixes every colour toward the same navy and so takes the colour out of the grass and the water
    /// as moonlight does (after SpriteCook's day and night colour table, made cheap: plain alpha
    /// blending, no shader and no render to a texture; `tools/night_preview.py`).
    private let haze = SKSpriteNode(color: Sky.hazeColor, size: CGSize(width: 3000, height: 3000))
    private static let hazeColor = UIColor(red: 22 / 255, green: 30 / 255, blue: 70 / 255, alpha: 1)
    /// The haze's alpha at the deepest of the night.
    /// 0.42 at first: every colour went grey and flat (the user, 2026-11-17: "the colors look very muted").
    private static let hazeAlpha = 0.25
    /// The wet weather's veil (`Weather.veil`): one flat slate sheet over the shade and haze, plain alpha
    /// like the haze, so rain greys and cools the whole land at the cost of one sprite. Under the lit
    /// windows and flames (43 100), which stay bright.
    private let veil = SKSpriteNode(color: Sky.veilColor, size: CGSize(width: 3000, height: 3000))
    private static let veilColor = UIColor(red: 74 / 255, green: 86 / 255, blue: 98 / 255, alpha: 1)
    /// How much of the veil shows now, eased toward the weather's, so rain greys the land gradually.
    private var wet: Double = 0
    private let camera: SKCameraNode
    /// Fireflies at night on green lands, in clear or cloudy weather (the user, 2026-12-03): above the
    /// night's shade, so they glow, a few round you, each a pixel blinking in two steps. None on
    /// snow or sand.
    private let fireflies: SKEmitterNode?
    private static let fireflyRate: CGFloat = 1.6
    /// The weather's rain, fog or snow, faded with the map's mood (`setMood`).
    private let weatherLayer = SKNode()
    private let map: MapDef
    private var start: Date?
    private(set) var weather: Weather?
    private var layer: SKNode?
    private var color: (r: Double, g: Double, b: Double) = (1, 1, 1)
    /// How much of the night's haze shows, 0 by day to 1 at night.
    private var night: Double = 0
    private var checkTimer: TimeInterval = 0
    /// Sunlight now, 0 at night to 1 by day, for the sun's flare and sunbeams (`Lighting.sunlight`).
    /// Clouds hide them.
    private(set) var sunlight: CGFloat = 1
    /// How much of its light shows (`setMood`).
    private var strength: CGFloat = 1

    /// The colour the time of day multiplies the map by, and how much of the night's haze lies over
    /// it, at hours of the day, eased between. The night's multiply is lighter than it was alone
    /// (0.42, 0.47, 0.78), as the haze darkens it too.
    private static let light: [(hour: Double, r: Double, g: Double, b: Double, haze: Double)] = [
        (0, 0.52, 0.58, 0.84, 1),
        (4.5, 0.52, 0.58, 0.84, 1),
        (6, 1, 0.8, 0.76, 0),
        (7.5, 1, 1, 1, 0),
        (16.5, 1, 1, 1, 0),
        (18, 1, 0.78, 0.6, 0),
        (19.5, 0.52, 0.58, 0.84, 1),
        (24, 0.52, 0.58, 0.84, 1),
    ]

    /// Long soft shafts of sunlight at the golden hours (the user, 2026-12-03, after Rivervale): a few
    /// beams across the screen from the sun, in hard-stepped bands, drifting and breathing slowly.
    /// Under the sky's shade, so the hour's colour tints them and labels stay clear; none in a battle.
    private let streaks = SKNode()
    private var streakBeams: [(node: SKSpriteNode, offset: CGFloat)] = []
    private var streakGlow: Double = 0
    private let streakColour: UIColor
    /// How strong the land's streaks are: forests most, open sand least.
    private let streakWeight: Double

    init?(map: MapDef, camera: SKCameraNode, start: Date?, streaks showsStreaks: Bool = true) {
        guard map.ambience?.darkness == nil, map.ambience?.weather?.isEmpty != true else { return nil }
        self.map = map
        self.camera = camera
        self.start = start
        shade.blendMode = .multiply
        shade.zPosition = 43_000
        camera.addChild(shade)
        haze.blendMode = .alpha
        haze.zPosition = 43_001
        camera.addChild(haze)
        veil.blendMode = .alpha
        veil.zPosition = 43_002
        camera.addChild(veil)
        camera.addChild(weatherLayer)
        let ground = map.theme.ground
        let snowy = map.theme.frozen == true || ground.contains("snow")
        streakColour = snowy ? UIColor(red: 0.9, green: 0.95, blue: 1, alpha: 1) : UIColor(red: 1, green: 0.93, blue: 0.74, alpha: 1)
        streakWeight = !showsStreaks ? 0
            : ground.contains("forest") || ground.contains("dark_grass") ? 1
            : ground.contains("grass") || ground.contains("swamp") ? 0.8
            : snowy ? 0.6 : 0.45
        if streakWeight > 0 {
            streaks.zPosition = 42_900
            camera.addChild(streaks)
            let texture = Self.streakTexture
            // Five beams across the screen, of different widths, a little apart.
            for (index, width) in [86, 54, 118, 64, 96].enumerated() {
                let beam = SKSpriteNode(texture: texture, size: CGSize(width: CGFloat(width), height: 2400))
                beam.color = streakColour
                beam.colorBlendFactor = 1
                beam.blendMode = .add
                beam.alpha = [1, 0.7, 0.85, 0.6, 0.9][index]
                streaks.addChild(beam)
                streakBeams.append((beam, CGFloat(index - 2) * 190 + CGFloat([0, 30, -20, 40, -10][index])))
                if !UIAccessibility.isReduceMotionEnabled {
                    let breathe = Double(5 + index)
                    beam.run(.repeatForever(.sequence([.fadeAlpha(by: -0.25, duration: breathe), .fadeAlpha(by: 0.25, duration: breathe)])))
                }
            }
            streaks.isHidden = true
        }
        if map.theme.frozen != true, !ground.contains("snow"), !ground.contains("sand"), !ground.contains("desert") {
            let flies = Self.fireflyEmitter()
            flies.zPosition = 43_060
            camera.addChild(flies)
            fireflies = flies
        } else {
            fireflies = nil
        }
        turn(to: Weather.on(map, since: start), fade: 0)
        color = target()
        night = nightGoal()
        wet = weather?.veil ?? 0
        streakGlow = streakGoal()
        apply()
        sunlight = sunGoal()
        placeStreaks(0)
    }

    /// The hour the light follows: the clock's, or always midday with night and day switched off
    /// in Settings.
    private var hour: Double {
        GameSettings.dayAndNight ? GameClock.hours(since: start).truncatingRemainder(dividingBy: 24) : 12
    }

    /// How dark it's grown, 0 by day to 1 at night (the night's shade's green, 0.47 at its deepest):
    /// the lamps' light on what stands round them fades in with it (`LampLight`).
    var darkness: CGFloat { CGFloat(max(0, min(1, max(night, (1 - color.g) / 0.5)))) }

    /// Where the sun (or the moon) is at this hour: the hills' light and the shadows follow it.
    var sun: Sun { Sun(hour: hour) }

    private func sunGoal() -> CGFloat {
        guard weather?.sunny ?? true else { return 0 }
        let hour = self.hour
        return CGFloat(max(0, min(1, min(hour - 6, 18.5 - hour) / 1.5)))
    }

    func update(_ dt: TimeInterval) {
        checkTimer -= dt
        if checkTimer <= 0 {
            checkTimer = 1
            let now = Weather.on(map, since: start)
            if now != weather { turn(to: now, fade: 5) }
        }
        // Ease toward the light of the hour, so a change of weather dims the map gradually.
        let goal = target()
        let t = dt == 0 ? 1 : min(1, dt / 2.5)
        color = (color.r + (goal.r - color.r) * t, color.g + (goal.g - color.g) * t, color.b + (goal.b - color.b) * t)
        sunlight += (sunGoal() - sunlight) * CGFloat(t)
        night += (nightGoal() - night) * t
        wet += ((weather?.veil ?? 0) - wet) * t
        streakGlow += (streakGoal() - streakGlow) * t
        apply()
        placeStreaks(dt)
    }

    /// How strong the streaks are at this hour and weather: strongest at sunrise and sunset, gone by
    /// midday and at night, faint under cloud, fog or snow, none in rain or a storm.
    private func streakGoal() -> Double {
        guard streakWeight > 0 else { return 0 }
        let hour = self.hour
        func bell(_ peak: Double, _ half: Double) -> Double { max(0, 1 - abs(hour - peak) / half) }
        let golden = min(1, 1.5 * max(bell(7, 2.2), bell(17.5, 2.2)))
        let sky: Double = switch weather {
        case .clear, nil: 1
        case .cloudy: 0.35
        case .fog, .snow: 0.25
        case .rain, .storm: 0
        }
        return golden * sky * streakWeight
    }

    private var streakDrift: Double = 0

    /// The streaks along the sun's fall on screen, from its side down across the screen, slowly
    /// drifting sideways (still with Reduce Motion).
    private func placeStreaks(_ dt: TimeInterval) {
        guard !streakBeams.isEmpty else { return }
        let alpha = CGFloat(streakGlow) * 0.3 * strength
        streaks.alpha = alpha
        streaks.isHidden = alpha < 0.005
        guard !streaks.isHidden else { return }
        if !UIAccessibility.isReduceMotionEnabled { streakDrift += dt }
        let angle = CGFloat(sun.angleOnScreen)
        // Each beam's length along the light; across it, spread out and drifting.
        let across = CGVector(dx: -sin(angle), dy: cos(angle))
        for (index, beam) in streakBeams.enumerated() {
            let sway = CGFloat(sin(streakDrift / Double(18 + 4 * index) + Double(index))) * 30
            beam.node.zRotation = angle - .pi / 2
            beam.node.position = CGPoint(x: across.dx * (beam.offset + sway), y: across.dy * (beam.offset + sway))
        }
    }

    /// A streak's picture: across it, hard steps from faint at its edges to brightest in its middle,
    /// a pixel art band (no smooth fade); along it, a little fainter toward its far end.
    private static let streakTexture: SKTexture = {
        let steps: [CGFloat] = [0.25, 0.5, 0.5, 0.8, 1, 1, 0.8, 0.5, 0.5, 0.25]
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let length = 8
        let image = UIGraphicsImageRenderer(size: CGSize(width: steps.count, height: length), format: format).image { context in
            for (x, step) in steps.enumerated() {
                for y in 0..<length {
                    let along: CGFloat = y < 2 ? 0.55 : y < 5 ? 0.8 : 1
                    UIColor(white: 1, alpha: step * along).setFill()
                    context.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .nearest
        return texture
    }()

    /// The colour the map is multiplied by now (white by day), in hundredths so it changes only as
    /// often as it shows: the minimap takes it too (`GameSession.skyTint`).
    var tint: GameSession.SkyTint {
        let s = Double(strength)
        func step(_ channel: Double) -> Double { ((1 - (1 - channel) * s) * 100).rounded() / 100 }
        return GameSession.SkyTint(r: step(color.r), g: step(color.g), b: step(color.b))
    }

    /// Its light is drawn by the scene as a curve on every pixel instead (`ContinentScene.curveNight`,
    /// Settings → Richer night colours): its own shade and haze are put away, and `shown` and
    /// `hazed` say what they'd have been.
    var curved = false {
        didSet { if curved != oldValue { apply() } }
    }
    /// The colour its shade multiplies by now (white by day) and how much of its night haze shows,
    /// as much of them as shows (`setMood`).
    private(set) var shown: (r: Double, g: Double, b: Double) = (1, 1, 1)
    private(set) var hazed: Double = 0

    private func apply() {
        // Less of it shows as plain daylight (white), never as a fainter shade: a multiplied colour
        // faded by alpha darkens toward black (crossing into a land, the screen went dark).
        let s = Double(strength)
        let r = 1 - (1 - color.r) * s, g = 1 - (1 - color.g) * s, b = 1 - (1 - color.b) * s
        shown = (r, g, b)
        hazed = night * s
        shade.color = UIColor(red: r, green: g, blue: b, alpha: 1)
        // Plain daylight changes nothing; skip drawing it.
        shade.isHidden = curved || (r > 0.995 && g > 0.995 && b > 0.995)
        haze.alpha = CGFloat(Self.hazeAlpha * night * s)
        haze.isHidden = curved || haze.alpha < 0.005
        veil.alpha = CGFloat(wet * s)
        veil.isHidden = veil.alpha < 0.005
        if let fireflies {
            if fireflies.targetNode == nil { fireflies.targetNode = camera.parent }
            let dry = weather.map { $0 == .clear || $0 == .cloudy } ?? true
            let calm = UIAccessibility.isReduceMotionEnabled
            fireflies.particleBirthRate = dry && night > 0.5 ? Self.fireflyRate * CGFloat(night) * strength : 0
            fireflies.particleSpeed = calm ? 4 : 8
        }
    }

    /// One firefly: a 2×2 pixel of warm green-yellow, with a dim outer step, blinking on and off.
    private static func fireflyEmitter() -> SKEmitterNode {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4), format: format).image { context in
            UIColor(white: 1, alpha: 0.35).setFill()
            context.fill(CGRect(x: 0, y: 1, width: 4, height: 2))
            context.fill(CGRect(x: 1, y: 0, width: 2, height: 4))
            UIColor.white.setFill()
            context.fill(CGRect(x: 1, y: 1, width: 2, height: 2))
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .nearest
        let emitter = SKEmitterNode()
        emitter.particleTexture = texture
        emitter.particleColor = UIColor(red: 0.85, green: 1, blue: 0.45, alpha: 1)
        emitter.particleColorBlendFactor = 1
        emitter.particleBlendMode = .add
        emitter.particleBirthRate = 0
        emitter.particleLifetime = 6
        emitter.particleLifetimeRange = 2
        emitter.particlePositionRange = CGVector(dx: 460, dy: 760)
        emitter.particleSpeed = 8
        emitter.particleSpeedRange = 5
        emitter.emissionAngleRange = .pi * 2
        emitter.particleScale = 1.5
        // On, off, on: two hard steps, no fade.
        emitter.particleAlphaSequence = SKKeyframeSequence(keyframeValues: [0, 0.9, 0.9, 0.15, 0.15, 0.9, 0.9, 0],
                                                           times: [0, 0.01, 0.35, 0.36, 0.55, 0.56, 0.95, 0.96])
        emitter.particleAlphaSequence?.interpolationMode = .step
        return emitter
    }

    /// The table's light at this hour, eased between its hours.
    private func hourly() -> (r: Double, g: Double, b: Double, haze: Double) {
        let hour = self.hour
        for (a, b) in zip(Self.light, Self.light.dropFirst()) where hour >= a.hour && hour <= b.hour {
            let t = b.hour > a.hour ? (hour - a.hour) / (b.hour - a.hour) : 0
            let eased = t * t * (3 - 2 * t)
            return (a.r + (b.r - a.r) * eased, a.g + (b.g - a.g) * eased, a.b + (b.b - a.b) * eased,
                    a.haze + (b.haze - a.haze) * eased)
        }
        return (1, 1, 1, 0)
    }

    private func nightGoal() -> Double { hourly().haze }

    private func target() -> (r: Double, g: Double, b: Double) {
        let light = hourly()
        let day = (r: light.r, g: light.g, b: light.b)
        let cloud: (r: Double, g: Double, b: Double) = weather?.shade ?? (1, 1, 1)
        return (day.r * cloud.r, day.g * cloud.g, day.b * cloud.b)
    }

    private func turn(to next: Weather?, fade: TimeInterval) {
        weather = next
        if let old = layer {
            old.run(.sequence([.fadeOut(withDuration: fade), .removeFromParent()]))
        }
        layer = nil
        guard let next, next != .clear, next != .cloudy else { return }
        let node = SKNode()
        for child in Self.nodes(for: next) { node.addChild(child) }
        node.alpha = fade > 0 ? 0 : 1
        weatherLayer.addChild(node)
        if fade > 0 { node.run(.fadeIn(withDuration: fade)) }
        layer = node
    }

    /// How much of the map's weather and light shows, 0...1 (`WorldScene.mood`, a land's air on the
    /// continent): it thins out toward a border you can walk across, and the next land's comes in.
    func setMood(_ strength: CGFloat) {
        self.strength = strength
        weatherLayer.alpha = strength
        weatherLayer.isHidden = strength <= 0.01
        apply()
    }

    /// The clock skipped ahead behind the loading card (`GameSession.skipTimeOnTravel`): the hour
    /// and weather from `start` now, shown at once rather than eased into.
    func retime(_ start: Date?) {
        self.start = start
        let now = Weather.on(map, since: start)
        if now != weather { turn(to: now, fade: 0) }
        color = target()
        night = nightGoal()
        wet = weather?.veil ?? 0
        streakGlow = streakGoal()
        sunlight = sunGoal()
        apply()
    }

    /// Walked over a border from under `other`: the light and the clouds' shade go on from where
    /// they were, easing toward this map's own (`update`).
    func carryOn(from other: Sky) {
        color = other.color
        night = other.night
        wet = other.wet
        streakGlow = other.streakGlow
        sunlight = other.sunlight
        apply()
    }

    /// Lays its shade at depth `shade` (its haze just over it) and its weather round depth
    /// `weather` (rain, snow and fog about a thousand either side; lightning's flash 13 500 over), for
    /// a scene whose layers aren't the map's: a battle's, its shade under the fighters' bars.
    func stack(shade depth: CGFloat, weather: CGFloat) {
        shade.zPosition = depth
        haze.zPosition = depth + 1
        veil.zPosition = depth + 2
        weatherLayer.zPosition = weather - 30_000
    }

    // MARK: Weather

    private static func nodes(for weather: Weather) -> [SKNode] {
        switch weather {
        case .clear, .cloudy: []
        // Reduce Motion: fewer, slower drops, fewer rings, and no lightning's flashes.
        case .rain: [rain(heavy: false), splashes(heavy: false)]
        case .storm: UIAccessibility.isReduceMotionEnabled ? [rain(heavy: true), splashes(heavy: true)]
            : [rain(heavy: true), splashes(heavy: true), lightning()]
        case .fog: fog()
        case .snow: snow()
        }
    }

    /// A flurry: the snow of a snowy map's ambience, far flakes and near ones.
    private static func snow() -> [SKNode] {
        let far = Ambience.emitters("snow")
        far.forEach { $0.zPosition = 30_000 }
        let near = Ambience.nearSnow()
        near.zPosition = 30_500
        for emitter in far + [near] { emitter.advanceSimulationTime(TimeInterval(emitter.particleLifetime)) }
        return far + [near]
    }

    /// Long thin drops slanting down a little to the left, falling fast across the whole screen.
    private static func rain(heavy: Bool) -> SKEmitterNode {
        let emitter = SKEmitterNode()
        emitter.particleTexture = streak
        emitter.particleColor = UIColor(red: 0.78, green: 0.86, blue: 1, alpha: 1)
        emitter.particleColorBlendFactor = 1
        emitter.particlePositionRange = CGVector(dx: 1500, dy: 0)
        emitter.position = CGPoint(x: 80, y: 520)
        let calm = UIAccessibility.isReduceMotionEnabled
        emitter.particleBirthRate = (heavy ? 260 : 130) * (calm ? 0.4 : 1)
        emitter.particleLifetime = calm ? 4 : 2
        emitter.particleSpeed = (heavy ? 640 : 540) * (calm ? 0.5 : 1)
        emitter.particleSpeedRange = 80
        emitter.emissionAngle = -.pi / 2 - 0.22
        emitter.particleRotation = -0.22
        // Whole-pixel streaks at one size, so the rain stays as crisp as the pixel art under it.
        emitter.particleScale = 2
        emitter.particleScaleRange = 0
        emitter.particleAlpha = heavy ? 0.55 : 0.45
        emitter.particleAlphaRange = 0.2
        emitter.zPosition = 30_000
        emitter.advanceSimulationTime(2)
        return emitter
    }

    /// Little rings opening on the ground where drops land.
    private static func splashes(heavy: Bool) -> SKEmitterNode {
        let emitter = SKEmitterNode()
        emitter.particleTexture = ring
        emitter.particleColor = UIColor(red: 0.85, green: 0.92, blue: 1, alpha: 1)
        emitter.particleColorBlendFactor = 1
        emitter.particlePositionRange = CGVector(dx: 1200, dy: 1800)
        emitter.particleBirthRate = (heavy ? 70 : 35) * (UIAccessibility.isReduceMotionEnabled ? 0.4 : 1)
        emitter.particleLifetime = 0.45
        emitter.particleSpeed = 0
        emitter.particleScale = 0.4
        emitter.particleScaleSpeed = 2.2
        emitter.yScale = 0.5
        emitter.particleAlphaSequence = SKKeyframeSequence(keyframeValues: [0.55, 0], times: [0, 1])
        emitter.zPosition = 29_000
        emitter.advanceSimulationTime(1)
        return emitter
    }

    /// Now and then the whole sky flashes white, twice in quick succession.
    private static func lightning() -> SKNode {
        let flash = SKSpriteNode(color: UIColor(red: 0.92, green: 0.95, blue: 1, alpha: 1), size: CGSize(width: 3000, height: 3000))
        flash.blendMode = .add
        flash.alpha = 0
        flash.zPosition = 43_500
        let strike = SKAction.sequence([
            .wait(forDuration: 11, withRange: 14),
            .fadeAlpha(to: 0.5, duration: 0.05), .fadeAlpha(to: 0.05, duration: 0.12),
            .fadeAlpha(to: 0.35, duration: 0.05), .fadeAlpha(to: 0, duration: 0.6),
        ])
        flash.run(.repeatForever(strike))
        return flash
    }

    /// Big soft banks of mist drifting slowly across, plus a pale veil over everything.
    private static func fog() -> [SKNode] {
        let veil = SKSpriteNode(color: UIColor(red: 0.86, green: 0.89, blue: 0.93, alpha: 1), size: CGSize(width: 3000, height: 3000))
        veil.alpha = 0.18
        veil.zPosition = 31_000
        var nodes: [SKNode] = [veil]
        for index in 0..<7 {
            let bank = SKSpriteNode(texture: SoftTextures.cloud, size: CGSize(width: .random(in: 420...700), height: .random(in: 160...260)))
            bank.color = UIColor(red: 0.92, green: 0.94, blue: 0.97, alpha: 1)
            bank.colorBlendFactor = 1
            bank.alpha = .random(in: 0.25...0.4)
            bank.zPosition = 31_100
            let y = CGFloat(index) / 6 * 700 - 350 + .random(in: -40...40)
            let x = CGFloat.random(in: -700...700)
            bank.position = CGPoint(x: x, y: y)
            let speed = CGFloat.random(in: 6...14)
            let first = SKAction.moveTo(x: 900, duration: TimeInterval((900 - x) / speed))
            let loop = SKAction.repeatForever(.sequence([.moveTo(x: -900, duration: 0), .moveTo(x: 900, duration: TimeInterval(1800 / speed))]))
            bank.run(.sequence([first, loop]))
            nodes.append(bank)
        }
        return nodes
    }

    /// A raindrop as pixel art: one pixel wide, six tall, in three hard steps of alpha toward its tail
    /// (it was a soft 2 x 22 gradient, smoothed), tinted by the weather emitter and drawn nearest.
    private static let streak: SKTexture = {
        let steps: [CGFloat] = [0.35, 0.35, 0.65, 0.65, 1, 1]
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1, height: steps.count), format: {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return format
        }())
        let image = renderer.image { context in
            for (row, alpha) in steps.enumerated() {
                UIColor(white: 1, alpha: alpha).setFill()
                context.fill(CGRect(x: 0, y: row, width: 1, height: 1))
            }
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .nearest
        return texture
    }()

    /// The impact ring uses the emitter's existing scale and fade.
    private static let ring = WaterArtwork.texture("splash", filtering: .linear)
}
