import SwiftUI
import UIKit

/// Battle HUD: what just happened in a slim line top centre, the time left to choose in a ring round
/// your face bottom left (upright and on its side alike), and the commands in a row
/// along the bottom, all one size, your skills among them, in one strip that scrolls (with how fast the
/// fight plays and Auto; no More since 2026-12-05). Results at the end. Names, levels, HP and MP sit on the fighters themselves. No chat in a fight: it's back on the map once the fight is over.
struct BattleView: View {
    let controller: BattleController
    /// A phone on its side: the line of what just happened can run wider.
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        ZStack {
            topBar
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.horizontal, 8)
                .padding(.top, 4)

            if showsStrip {
                LockInStrip(controller: controller, ringed: ringed)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(.leading, 14)
                    // Upright, above the commands' row, which can reach across the bottom.
                    .padding(.bottom, verticalSizeClass == .compact ? 18 : 104)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            // While the strip's buttons wiggle, a tap anywhere off it stops them, and nothing on the field
            // takes a tap meanwhile.
            if controller.arrangingButtons, controller.phase == .command {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .onTapGesture { controller.arrangingButtons = false }
                    .accessibilityHidden(true)
            }

            commands
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.trailing, 14)
                // On a phone with no room under the screen's edge the strip stays clear of the frame
                // counter in its bottom corner when it shows.
                .padding(.bottom, 14 + counterRoom)
                // While a round plays nothing here takes a tap, but Auto's button, to take over.
                .allowsHitTesting(controller.phase != .animating || controller.isAuto)

            if controller.phase == .finished, let result = controller.result {
                ResultPanel(result: result, session: controller.session,
                            foes: controller.combatants.filter { $0.side == .enemies }.map(\.name), onContinue: controller.leave)
                    .modalFade()
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { safeBottom = $0 }
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: controller.phase)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: controller.choosingForCompanion)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: controller.isAuto)
    }

    /// The bottom safe area, for `counterRoom`.
    @State private var safeBottom: CGFloat = 0
    @AppStorage(GameSettings.devStatsKey) private var devStats = false

    /// SpriteKit's frame counter sits in the screen's bottom-right corner, under the strip's names on a
    /// phone without a home bar (an iPhone SE): room for it there while it shows (`SpriteKitView`).
    private var counterRoom: CGFloat {
        var shows = devStats
        #if DEBUG
        if !DebugLaunch.hidesFrameCounter { shows = true }
        #endif
        return shows ? max(0, 24 - safeBottom) : 0
    }

    /// With a turn clock: the time to choose runs as a ring round your own face in the party's row
    /// bottom left (`TurnRing`), not in a pill at the top (the user, 2026-11-25: the top of the screen
    /// is the monsters' room). On a phone on its side too since 2026-11-26 (the user: "The landscape
    /// still show the old battle stuff, like the timer and characters in the top left corner").
    private var ringed: Bool {
        BattleController.turnSeconds != nil
    }

    /// The party's faces while you choose: with the commands, and upright with a turn clock in every
    /// phase of the turn the clock runs in (a list, picking a target), as the pill did.
    private var showsStrip: Bool {
        switch controller.phase {
        case .command: return true
        case .items, .stones, .target: return ringed
        case .animating, .finished: return false
        }
    }

    /// Along the top: what just happened in the middle, and under it, in a boss fight, how far
    /// through its waves you are. No party plate and no time pill (the user, 2026-11-25, a boss
    /// fight's monsters covering each other: "In portrait mode, the hero and companion stats at the
    /// top can be removed"; on its side too, 2026-11-26): your HP and MP are under your feet and the
    /// time runs round your face bottom left (`TurnRing`). No boss bar either: the boss's HP is on its
    /// own plate under its feet, as everyone's is (the user, the same day).
    private var topBar: some View {
        Group {
            if let cast = controller.castNotice, controller.phase != .finished {
                BattleCastAnnouncement(cast: cast, compact: verticalSizeClass == .compact)
                    // No wave pill while a blow plays out: it sat beside the skill's name over the field (the
                    // user, 2026-12-03: "While attacking, the wave pill can be hidden").
                    .frame(maxWidth: .infinity)
            } else {
                VStack(spacing: 6) {
                    logLine
                        .frame(minHeight: Self.topRowHeight)
                        .frame(maxWidth: verticalSizeClass == .compact ? 520 : 360)
                    if controller.waveCount > 1, controller.phase != .animating {
                        WaveTracker(wave: controller.wave, total: controller.waveCount)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        // Consecutive casts replace one another immediately, also under Reduce Motion.
        .transaction { $0.animation = nil }
        .allowsHitTesting(false)
    }

    /// The top row's height: the field below is laid out clear of it (`BattleScene.portraitTopInset`).
    private static let topRowHeight: CGFloat = 40

    /// What just happened, wrapping long messages to fit, as on the map.
    private var logLine: some View {
        ToastLabel(text: controller.message)
    }

    @ViewBuilder
    private var commands: some View {
        switch controller.phase {
        case .command:
            // One strip for your hero's turn and your companion's: the same buttons in the same places.
            BattleStrip(controller: controller, chip: !(ringed || controller.lockIns != nil))
                .padding(.top, 64)   // clear of the log line
                .transition(.scale(scale: 0.6, anchor: .bottomTrailing).combined(with: .opacity))
        case .items:
            ChoiceCard(title: L("Items"), onBack: controller.back) {
                if controller.items.isEmpty {
                    EmptyNote(L("Your bag is empty.\nShops in town sell potions."))
                }
                ForEach(controller.items) { item in
                    // A Seal Stone is thrown like Capture, so it's dim when there's nothing to seal.
                    ChoiceRow(action: { controller.useItem(item) }, enabled: item.capture != true || controller.canCapture) {
                        ItemIcon(item: item, size: 26, count: controller.session.count(of: item.id))
                        Text(item.name)
                        Spacer()
                        // How much a stone helps: stronger ones are likelier to hold, a Wishing Seal always does.
                        if item.capture == true {
                            Text(item.sure == true ? L("Never fails") : L("Odds ×{power}", ["power": (item.sealPower ?? 1).formatted()]))
                                .font(HUDStyle.font(10))
                                .foregroundStyle(item.sure == true ? HUDStyle.gold : HUDStyle.frameDark)
                        }
                    }
                }
            }
            // Fades in, its window popping in as every window does (`popIn`).
            .modalFade()
        case .stones:
            // Capture with more than one kind of Seal Stone: which to throw, with what each brings.
            ChoiceCard(title: L("Seal Stones"), onBack: controller.back) {
                ForEach(controller.stones) { stone in
                    ChoiceRow(action: { controller.capture(with: stone) }, enabled: controller.canCapture) {
                        ItemIcon(item: stone, size: 26, count: controller.session.count(of: stone.id))
                        Text(stone.name)
                        Spacer()
                        Text(stone.sure == true ? L("Never fails") : L("Odds ×{power}", ["power": (stone.sealPower ?? 1).formatted()]))
                            .font(HUDStyle.font(10))
                            .foregroundStyle(stone.sure == true ? HUDStyle.gold : HUDStyle.frameDark)
                    }
                }
            }
            // Fades in, its window popping in as every window does (`popIn`).
            .modalFade()
        case .target:
            HStack(spacing: 10) {
                IconImage(.tap, size: 18).foregroundStyle(HUDStyle.textGold)
                Text(controller.prompt).font(HUDStyle.font(13))
                Button(L("Cancel"), action: controller.back)
                    .buttonStyle(PixelButtonStyle(compact: true))
            }
            .foregroundStyle(HUDStyle.text)
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .padding(.vertical, 8)
            .background(Capsule().fill(HUDStyle.ink.opacity(0.9)).overlay(Capsule().strokeBorder(HUDStyle.gold.opacity(0.8), lineWidth: 2)))
            .transition(.move(edge: .trailing).combined(with: .opacity))
        case .animating where controller.isAuto:
            AutoPlaying { controller.toggleAuto() }
                .transition(.scale(scale: 0.6, anchor: .bottomTrailing).combined(with: .opacity))
        case .animating, .finished:
            EmptyView()
        }
    }
}

private struct BattleCastAnnouncement: View {
    let cast: BattleController.CastNotice
    let compact: Bool

    @Environment(\.displayScale) private var displayScale

    private var compact2x: Bool { compact && displayScale == 2 }

    private var artSize: CGFloat {
        guard compact else { return 76 }
        // A 46-point box forces many paintings down to one screen pixel per texel at 2×.
        return compact2x ? 54 : 46
    }

    var body: some View {
        VStack(spacing: compact ? 2 : 4) {
            painting
                .frame(width: artSize, height: artSize)
                .accessibilityHidden(true)
            Text(cast.skill.name)
                .font(HUDStyle.title(compact ? 15 : 20))
                .foregroundStyle(HUDStyle.text)
                // Keep the title legible on light terrain with shading confined to its letters.
                .shadow(color: .black, radius: 0, y: 1)
                .shadow(color: .black, radius: 1)
                .multilineTextAlignment(.center)
                .lineLimit(compact2x ? 1 : 2)
                .minimumScaleFactor(0.75)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: compact ? 226 : 276)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(cast.skill.name)
        .accessibilityValue([cast.caster, cast.rank].compactMap { $0 }.joined(separator: ", "))
    }

    @ViewBuilder
    private var painting: some View {
        if let art = cast.skill.art.flatMap(ArtLibrary.shared.trimmedArtImage) {
            // Enlarge whole source texels at the current screen density.
            let pixelScale = max(1, floor(artSize * displayScale / max(art.size.width, art.size.height)))
            Image(uiImage: art)
                .interpolation(.none)
                .resizable()
                .frame(width: art.size.width * pixelScale / displayScale,
                       height: art.size.height * pixelScale / displayScale)
        } else {
            IconImage(cast.skill.icon.flatMap(GameIcon.init) ?? .sparkles, size: artSize * 0.72)
                .foregroundStyle(HUDStyle.textGold)
        }
    }
}

/// A boss fight's waves: a pip for each, the boss's a star, gold once you've reached it.
private struct WaveTracker: View {
    let wave: Int
    let total: Int

    var body: some View {
        HStack(spacing: 5) {
            Text(wave == total ? L("Boss wave") : L("Wave {wave} of {total}", ["wave": wave, "total": total]))
                .font(HUDStyle.font(11))
                .padding(.trailing, 2)
            ForEach(1...total, id: \.self) { index in
                Group {
                    if index == total {
                        IconImage(.star, size: 11)
                    } else {
                        Circle().frame(width: 7, height: 7)
                    }
                }
                .foregroundStyle(index <= wave ? HUDStyle.gold : HUDStyle.cream.opacity(0.3))
            }
        }
        .foregroundStyle(HUDStyle.text)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Capsule().fill(HUDStyle.ink.opacity(0.8)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(wave == total ? L("Boss wave, the last of {total}", ["total": total]) : L("Wave {wave} of {total}", ["wave": wave, "total": total]))
    }
}

/// Your hero's HP and MP as numbers at the top left, as the map's hero panel shows them
/// (`WorldHUD`'s `StatusCluster`): your face and two bars with what's left of each over its whole
/// (the user, 2026-11-19: with only the thin bars under the feet you judged a heal by a bar's
/// length). Your companion, while one fights at your side, in a smaller row under yours (beside it
/// on a phone on its side, so the plate stays as low as the top row), greyed once it's fainted.
/// Friends keep the bars under their feet. It takes no taps.
private struct PartyPlate: View {
    let controller: BattleController
    /// On its side: your companion beside you, not under you.
    var beside = false

    /// Upright, clear of the time to choose's pill centred on the narrowest phone (375 points: the
    /// pill starts at about 151, the plate ends at 8 + 136).
    static let width: CGFloat = 136

    /// Your own companion on the field, standing or fainted (`BattleController.companion` is only
    /// one that's standing).
    private var companion: Combatant? {
        guard let id = controller.session.activePet?.id else { return nil }
        return controller.combatants.first { $0.petID == id }
    }

    var body: some View {
        let layout = beside ? AnyLayout(HStackLayout(alignment: .top, spacing: 6))
                            : AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
        layout {
            if let hero = controller.hero {
                row(hero, face: 32, bar: 11)
                    .frame(width: Self.width)
            }
            if let pet = companion {
                row(pet, face: 22, bar: 9)
                    .frame(width: beside ? 122 : Self.width)
            }
        }
        .allowsHitTesting(false)
    }

    /// A face in its round frame, and HP over MP, each with its numbers.
    private func row(_ fighter: Combatant, face: CGFloat, bar: CGFloat) -> some View {
        let down = fighter.hp <= 0
        return HStack(spacing: 6) {
            Image(uiImage: ArtLibrary.shared.face(fighter.art))
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .padding(face * 0.08)
                .frame(width: face, height: face)
                .background(Circle().fill(RadialGradient(colors: [HUDStyle.portrait, HUDStyle.portraitRim],
                                                         center: UnitPoint(x: 0.4, y: 0.35), startRadius: 1, endRadius: face * 0.7)))
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(HUDStyle.bevel, lineWidth: 2))
            VStack(spacing: 3) {
                tagged(L("HP"), value: fighter.hp, maximum: fighter.stats.hp, color: HUDStyle.hp, height: bar)
                tagged(L("MP"), value: fighter.mp, maximum: fighter.stats.mp, color: HUDStyle.mp, height: bar)
            }
        }
        .padding(.leading, 4)
        .padding(.trailing, 6)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .paperPanel(HUDStyle.hudPanelShape)
        .saturation(down ? 0 : 1)
        .opacity(down ? 0.75 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("{name}: HP {hp} of {maxHP}, MP {mp} of {maxMP}",
                              ["name": fighter.name, "hp": max(0, fighter.hp), "maxHP": fighter.stats.hp,
                               "mp": fighter.mp, "maxMP": fighter.stats.mp]))
    }

    /// A bar with its numbers over it and its tag on a dark chip after it, as the map's are.
    private func tagged(_ tag: String, value: Int, maximum: Int, color: Color, height: CGFloat) -> some View {
        HStack(spacing: 3) {
            StatBar(label: "", value: max(0, value), maximum: maximum, color: color, height: height)
            Text(tag)
                .font(HUDStyle.font(9))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 1)
                .frame(width: 20, height: 11)
                .background(RoundedRectangle(cornerRadius: 3).fill(HUDStyle.frameDark))
        }
    }
}

/// While you choose, your party's faces bottom left, each ticked once that one has locked in their
/// move: your friends one by one as the time to choose runs (`BattleController.lockIns`), you when
/// you've chosen. Your side acts in the order it chose, as in Fairyland Online, so the ticks show who
/// you'd go before. Only with friends at your side, or upright with a turn clock (`ringed`), when
/// your own face wears the time left as a ring (`TurnRing`), alone without friends.
private struct LockInStrip: View {
    let controller: BattleController
    /// The time to choose as a ring round your face.
    var ringed = false

    var body: some View {
        let lockIns = controller.lockIns
        if lockIns != nil || ringed {
            TimelineView(.periodic(from: lockIns?.since ?? Date(), by: 0.25)) { context in
                HStack(spacing: 4) {
                    ForEach(lockIns == nil ? controller.choosers.filter(\.isHero) : controller.choosers) { fighter in
                        // Your place shows whoever you're choosing for, with the ring: you, then on its turn
                        // your companion in your place (the user, 2026-11-25: "it should show the companion's
                        // little avatar with the countdown"; "It shouldn't show my hero and companion avatar
                        // ... at the same time, only when it's the companion's turn, it swaps with the hero").
                        if fighter.isHero, controller.choosingForCompanion, let companion = controller.companion {
                            slot(companion, ready: false, active: true)
                        } else {
                            slot(fighter, ready: isReady(fighter, at: context.date), active: fighter.isHero)
                        }
                    }
                }
            }
        }
    }

    /// A face in the row: with a turn clock (`ringed`) the one being chosen for (`active`, always the
    /// first: your companion takes your place on its turn) wears the ring, and the others keep its room
    /// above and below only, so the row stands still: round them all it set the faces far apart (the
    /// user, 2026-11-26: "The spacing between the small avatars ... should be less").
    @ViewBuilder
    private func slot(_ fighter: Combatant, ready: Bool, active: Bool) -> some View {
        if ringed && active {
            ringedFace(fighter, ready: ready)
        } else if ringed {
            face(fighter, ready: ready).padding(.vertical, TurnRing.inset)
        } else {
            face(fighter, ready: ready)
        }
    }

    /// A face with the time to choose as a ring round it (`TurnRing`).
    private func ringedFace(_ fighter: Combatant, ready: Bool) -> some View {
        face(fighter, ready: ready)
            .padding(TurnRing.inset)
            .overlay {
                TurnRing(deadline: controller.turnDeadline, window: BattleController.turnSeconds ?? 10)
            }
    }

    /// You once you've chosen; a friend once the time to choose has run to their share of it.
    private func isReady(_ fighter: Combatant, at date: Date) -> Bool {
        if fighter.isHero { return controller.choosingForCompanion }
        guard let lockIns = controller.lockIns, let share = lockIns.friends[fighter.id] else { return false }
        return date >= lockIns.since.addingTimeInterval(share * lockIns.window)
    }

    private func face(_ fighter: Combatant, ready: Bool) -> some View {
        let art = ArtLibrary.shared
        let image = fighter.isHero ? art.heroPortrait(controller.session.data.hero) : art.face(fighter.art)
        return AvatarImage(image: image, size: 32, inset: 3)
            .background(Circle().fill(RadialGradient(colors: [HUDStyle.portrait, HUDStyle.portraitRim],
                                                     center: UnitPoint(x: 0.4, y: 0.35), startRadius: 1, endRadius: 22)))
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(ready ? AnyShapeStyle(HUDStyle.gold) : AnyShapeStyle(HUDStyle.bevel), lineWidth: 2))
            .overlay(alignment: .bottomTrailing) {
                if ready {
                    IconImage(.check, size: 9)
                        .foregroundStyle(.white)
                        .frame(width: 15, height: 15)
                        .background(Circle().fill(Color(red: 0.25, green: 0.7, blue: 0.35)).overlay(Circle().strokeBorder(.white, lineWidth: 1.2)))
                        .offset(x: 3, y: 3)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .opacity(ready ? 1 : 0.75)
            .shadow(color: .black.opacity(0.35), radius: 2, y: 2)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: ready)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(ready ? "\(fighter.name), \(L("Ready"))" : fighter.name)
    }
}

/// The time left to choose as a ring round your face in the party's row, upright (`LockInStrip`;
/// the user, 2026-11-25: "The timer at the top should be incorporated as a circle line around the
/// little hero avatar in the bottom left corner"): a high-contrast arc that empties from the top,
/// with a distinct finish color for the last three seconds. With Reduce Motion it steps a
/// whole second at a time instead of sweeping. Unseen while no clock ticks.
private struct TurnRing: View {
    let deadline: Date?
    /// The whole time a turn gives, in seconds: the ring is full at it.
    let window: TimeInterval
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How far the ring stands out round the 32-point face (its stroke clear of the face's rim).
    static let inset: CGFloat = 6
    private static let lineWidth: CGFloat = 3.5

    private static let separatorWidth: CGFloat = lineWidth + 2
    private static let lightProgress = Color(red: 69.0 / 255, green: 38.0 / 255, blue: 95.0 / 255)
    private static let lightUrgent = Color(red: 1, green: 225.0 / 255, blue: 203.0 / 255)
    private static let warmIvory = Color(red: 1, green: 241.0 / 255, blue: 226.0 / 255)
    private static let deepPlum = Color(red: 51.0 / 255, green: 33.0 / 255, blue: 63.0 / 255)

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 0.25 : nil, paused: deadline == nil)) { context in
            let left = deadline.map { max(0, $0.timeIntervalSince(context.date)) } ?? 0
            let seconds = Int(left.rounded(.up))
            let shown = reduceMotion ? Double(seconds) : left
            let share = CGFloat(min(1, shown / max(window, 1)))
            let urgent = deadline != nil && left <= TurnClockPill.urgentSeconds
            ZStack {
                let arc = Circle().trim(from: 0, to: share)
                if FairyHUD.enabled {
                    // Art Designer 2's HUD (`FairyHUD`): a deep blue ring in the kit's light line, the time
                    // left a gold line along it, red for the last three seconds.
                    Circle().stroke(FairyHUD.deep, lineWidth: Self.separatorWidth + 1)
                    Circle().stroke(FairyHUD.trackLine, lineWidth: 1).padding(-(Self.separatorWidth + 1) / 2)
                    arc.stroke(urgent ? FairyHUD.urgent : FairyHUD.gold,
                               style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                } else {
                    // The carved timer ring (tools/hud_game_art.py), the time left a line along it.
                    Image("WoodTimerRing").resizable().padding(-Self.lineWidth)
                    let progress = Self.lightProgress
                    let finalSeconds = Self.lightUrgent
                    ZStack {
                        arc.stroke(!urgent ? Self.warmIvory : Self.deepPlum,
                                   style: StrokeStyle(lineWidth: Self.separatorWidth, lineCap: .round))
                        arc.stroke(urgent ? finalSeconds : progress,
                                   style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round))
                    }
                    .rotationEffect(.degrees(-90))
                }
            }
            .padding(Self.lineWidth / 2)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L("Time left to choose before you attack"))
            .accessibilityValue(L("{seconds} s", ["seconds": seconds]))
        }
        .opacity(deadline == nil ? 0 : 1)
        .animation(.easeOut(duration: 0.2), value: deadline == nil)
        .allowsHitTesting(false)
        .accessibilityHidden(deadline == nil)
    }
}

/// The time left to choose on a phone on its side (upright it's a ring round your face, `TurnRing`),
/// top centre in a dark pill like the map's (`mapPill`): an hourglass and
/// the seconds over a yellow bar running down as the time does (playtesting 2026-10-26: "The timer
/// should show a yellow bar"), the same in every phase of a turn (the commands, a list, picking a
/// target). Red for the last three, with a beat as each goes. When it runs out the hero attacks. While no clock
/// ticks (a round playing, the buttons being rearranged) it keeps its place unseen.
private struct TurnClockPill: View {
    let deadline: Date?
    /// The whole time a turn gives, in seconds: the bar is full at it.
    let window: TimeInterval
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let urgentSeconds: TimeInterval = 3
    /// Red that reads on the navy (`HUDStyle.hp` is too deep there).
    static let urgentRed = Color(red: 1, green: 0.45, blue: 0.4)

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: deadline == nil)) { context in
            let left = deadline.map { max(0, $0.timeIntervalSince(context.date)) } ?? 0
            let urgent = deadline != nil && left <= Self.urgentSeconds
            // How much of the second on show is left: 1 just as it shows, down to 0 as it goes.
            let into = CGFloat(left - left.rounded(.down))
            pill(seconds: Int(left.rounded(.up)), share: CGFloat(min(1, left / max(window, 1))), urgent: urgent)
                .scaleEffect(urgent && !reduceMotion ? 1 + 0.14 * into * into : 1)
        }
        .opacity(deadline == nil ? 0 : 1)
        .animation(.easeOut(duration: 0.2), value: deadline == nil)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Time left to choose before you attack"))
        .accessibilityHidden(deadline == nil)
    }

    private func pill(seconds: Int, share: CGFloat, urgent: Bool) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 5) {
                IconImage(.hourglass, size: 13)
                    .foregroundStyle(urgent ? Self.urgentRed : HUDStyle.gold)
                Text(verbatim: String(seconds))
                    .font(HUDStyle.mono(13))
                    .foregroundStyle(urgent ? Self.urgentRed : HUDStyle.cream)
                    // Two digits' room, so the pill keeps its width as they count down.
                    .frame(minWidth: 16)
            }
            // The time left as a bar, emptying from the right; red with the numbers at the end.
            Capsule()
                .fill(HUDStyle.cream.opacity(0.18))
                .frame(width: 52, height: 4)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(urgent ? Self.urgentRed : HUDStyle.gold)
                        .frame(width: 52 * share, height: 4)
                }
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 1)
        .modifier(ClockPillBackground())
        .overlay(Capsule().strokeBorder(Self.urgentRed, lineWidth: 1.5).opacity(urgent ? 1 : 0))
    }
}

/// The clock pill's backdrop: the map's pill, or in Art Designer 2's HUD (`FairyHUD`) its blue capsule.
private struct ClockPillBackground: ViewModifier {
    func body(content: Self.Content) -> some View {
        if FairyHUD.enabled {
            content.padding(.horizontal, 12).padding(.vertical, 7).background(FairyCapsule())
        } else {
            content.mapPill()
        }
    }
}

// MARK: - Commands

/// The battle's one strip of commands along the bottom, every button the same size, no names under them
/// (the user, 2026-12-05: VoiceOver still reads each). Read from the right: Attack at the right end where
/// the thumb rests and where the strip opens every fight, then the skills, Guard, Items, Capture, Run,
/// Auto and the fight's pace further left. One order, yours (`GameSession.battleButtons`, its first at
/// the right end), every command and every skill a place of its own, saved with your game and the same
/// on your hero's turn and your companion's for the commands; your companion's skills each a place of its
/// own on its turn, where you put them, saved for that companion (`GameSession.companionBattleButtons(for:)`),
/// and what it can't do (Run, Items, Capture) dimmed where it stands. Nothing moves with the fight (playtesting
/// 2026-10-30): Capture stays in its place, faded while there's nothing to seal, and Items glows green
/// where it is when someone is low on HP. It scrolls sideways when they don't all fit, faded at an edge
/// with more past it, a chevron only at the left (it opens at its right end).
/// Holding any button makes them all wiggle, like the iPhone home screen: drag one (a skill too, on its
/// own, between any two; your companion's too, on its turn) and the others make room, let go to drop it, tap Done or anywhere off the strip to stop; Reset
/// puts the order back. While they wiggle no battle button works, and a skill tapped shows its card.
private struct BattleStrip: View {
    let controller: BattleController
    /// Whether the chip shows whose turn it is on your companion's: only where the party's row bottom
    /// left doesn't (the user, 2026-11-25).
    var chip = true

    /// While rearranging: the order, its first at the right end (nil otherwise): yours, or on its turn
    /// your companion's (its skills "cskill:<id>").
    @State private var editing: [String]?
    /// Whose order `editing` is: your companion's (set when rearranging starts).
    @State private var editingForCompanion = false
    /// Reset order tapped while rearranging: on Done the defaults come back for your hero and this
    /// companion before the order you leave is saved.
    @State private var resetting = false
    /// Debug: the demo plays once.
    @State private var demoPlayed = false
    /// Where each place in the strip sits, measured in the strip's own space outside the scrolling, for the
    /// drag and the chevrons.
    @State private var frames: [String: CGRect] = [:]
    @State private var dragging: String?
    @State private var dragPoint: CGPoint = .zero
    /// How far right of the dragged place's middle it was picked up.
    @State private var grab: CGFloat = 0
    /// Scrolling on while a dragged button is held near an edge.
    @State private var edgeScroll: Task<Void, Never>?
    /// The skill whose card shows.
    @State private var card: String?
    @State private var hideCard: Task<Void, Never>?
    @State private var width: CGFloat = 0
    @State private var stripWidth: CGFloat = 0
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private static let space = "BattleStrip"
    /// Room above the buttons inside the strip's clip, for Items' green glow, a press and a lifted button.
    private static let topRoom: CGFloat = 10
    /// Room under them inside the strip, for their shadows.
    private static let bottomRoom: CGFloat = shadowRoom
    private static let shadowRoom: CGFloat = 8
    /// Room either side of the buttons, for a shadow or glow past a button's edge.
    private static let edgeRoom: CGFloat = 6
    /// On its side, room kept at the left for the lock-in strip's faces.
    private static let lockInRoom: CGFloat = 190
    /// How near an edge a dragged button scrolls the strip on.
    private static let edgeZone: CGFloat = 44
    /// What your companion can't do: dimmed in their places on its turn.
    private static let heroOnly: Set<String> = ["run", "items", "capture"]

    private var forCompanion: Bool { controller.choosingForCompanion }
    private var skills: [SkillDef] { forCompanion ? controller.companionSkills : controller.skills }
    private var order: [String] { editing ?? savedOrder }
    /// The order saved for whoever is choosing: yours, or on its turn your companion's.
    private var savedOrder: [String] {
        if forCompanion, let pet = controller.session.activePet { return controller.session.companionBattleButtons(for: pet) }
        return controller.session.battleButtons
    }
    /// A companion's skill's place.
    private static let companionPrefix = GameSession.companionSkillPrefix
    /// The strip's places left to right.
    private var places: [String] { order.reversed() }
    private var buttonIDs: [String] { places }

    /// The skill a place shows, yours or (on its turn) your companion's.
    private func skill(at id: String) -> SkillDef? {
        if id.hasPrefix("skill:") { return controller.skills.first { "skill:" + $0.id == id } }
        if id.hasPrefix(Self.companionPrefix) { return controller.companionSkills.first { Self.companionPrefix + $0.id == id } }
        return nil
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: 12) {
            if editing != nil {
                editBar
                    .transition(.scale(scale: 0.8, anchor: .bottomTrailing).combined(with: .opacity))
            } else if chip, forCompanion, let companion = controller.companion {
                HStack(spacing: 8) {
                    SpriteImage(art: companion.art, size: 30)
                    Text(L("{companion}'s turn", ["companion": companion.name]))
                        .font(HUDStyle.font(13))
                        .foregroundStyle(HUDStyle.text)
                }
                .padding(.leading, 8)
                .padding(.trailing, 12)
                .padding(.vertical, 5)
                .background(Capsule().fill(HUDStyle.ink.opacity(0.88)).overlay(Capsule().strokeBorder(HUDStyle.gold.opacity(0.7), lineWidth: 1.5)))
            }
            row
                .overlay(alignment: .top) {
                    if let id = card, let skill = skills.first(where: { $0.id == id }) {
                        SkillCard(skill: skill, level: level(of: skill), cost: cost(of: skill), enoughMP: mp >= cost(of: skill))
                            // Its foot a little above the buttons, over the middle of the row.
                            .alignmentGuide(.top) { $0[.bottom] + 16 }
                            .allowsHitTesting(false)
                            .transition(.scale(scale: 0.85, anchor: .bottom).combined(with: .opacity))
                    }
                }
        }
        .padding(.leading, 14)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: card)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: editing == nil)
        .animation(.spring(response: 0.38, dampingFraction: 0.72), value: controller.canCapture)
        .animation(.spring(response: 0.38, dampingFraction: 0.72), value: controller.needsHealing)
        .onAppear(perform: debugStart)
        // Moving the buttons around isn't choosing: the turn clock waits, and a tap off the strip stops it
        // (`BattleView`'s catcher, `BattleController.arrangingButtons`).
        .onChange(of: editing == nil) { _, settled in
            controller.holdTurnClock(!settled, for: "arrange")
            controller.arrangingButtons = !settled
        }
        .onChange(of: controller.arrangingButtons) { _, on in if !on, editing != nil { finish() } }
        // The turn passing mid-move (Auto): the order saved for whoever it was.
        .onChange(of: forCompanion) { _, companion in
            if editing != nil { finish() }
            // Debug `cstripdemo`: the strip is already up from your hero's turn.
            if companion, DebugLaunch.companionStripDemo, !demoPlayed { demo() }
        }
        // The strip can go mid-move (Auto playing the round): its hold goes with it, or the clock and
        // Auto would wait for it forever.
        .onDisappear {
            controller.holdTurnClock(false, for: "arrange")
            controller.arrangingButtons = false
            edgeScroll?.cancel()
            hideCard?.cancel()
        }
    }

    /// Upright as wide as the screen, closed up at the right; on its side no wider than the room right of
    /// the lock-in strip.
    private var row: some View {
        let upright = verticalSizeClass != .compact
        let reach = upright ? width : max(0, width - Self.lockInRoom)
        return VStack(spacing: 0) {
            // The room across, measured apart from the strip (measured on itself, a strip wider than the
            // screen measured itself as the room it had; playtesting 2026-10-30).
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: 0)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            strip(reach: reach)
                .frame(maxWidth: width > 0 ? reach : nil, alignment: .trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .onAppear { controller.commandButtonSize = RoundTile.size }
    }

    /// As wide as its buttons; when they don't all fit, as wide as a whole number of them beside the left
    /// chevron and its fade, so at rest (opened at its right end) no button or name is cut in half at the
    /// edge (the designer, 2026-12-05: "apture" on a phone on its side).
    private func strip(reach: CGFloat) -> some View {
        let size = RoundTile.size
        let spacing = CommandRow.spacing
        let count = CGFloat(max(1, buttonIDs.count))
        let all = count * size + (count - 1) * spacing + 2 * Self.edgeRoom
        // The chevron's room only: the fade beside it lies over the first whole button's edge.
        let edge = SideScroll<EmptyView>.chevronRoom
        let fits = max(1, ((reach - edge - 2 * Self.edgeRoom + spacing) / (size + spacing)).rounded(.down))
        let whole = reach > 0 && all > reach ? fits * (size + spacing) - spacing + 2 * Self.edgeRoom + edge : all
        return ScrollViewReader { reader in
            // The chevron level with the buttons' middles, not the strip's (its room below is deeper).
            SideScroll(fade: 18, step: { edge in
                guard let next = hidden(toward: edge) else { return }
                withAnimation(.easeOut(duration: 0.25)) { reader.scrollTo(next, anchor: .center) }
            }, chevronTop: (Self.topRoom - Self.bottomRoom) / 2,
               // Opens at its right end, on Attack, every fight.
               anchor: DebugLaunch.opensStripAtStart ? nil : .trailing, trailingChevron: false) {
                HStack(alignment: .top, spacing: spacing) {
                    ForEach(places, id: \.self) { id in
                        place(id, size: size, reader: reader)
                    }
                }
                .padding(.top, Self.topRoom)
                .padding(.bottom, Self.bottomRoom)
                .padding(.horizontal, Self.edgeRoom)
            }
            // While rearranging a drag moves a button, not the strip; it scrolls on by itself near an edge.
            .scrollDisabled(editing != nil)
            .coordinateSpace(name: Self.space)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { stripWidth = $0 }
        }
        .frame(maxWidth: whole, alignment: .trailing)
        // In the row as tall as its buttons and their names: the room for the glow above and the shadows
        // below is inside the clip, so they show, but outside the layout.
        .padding(.top, -Self.topRoom)
        .padding(.bottom, -Self.shadowRoom)
    }

    /// One place in the strip: a command or a skill.
    private func place(_ id: String, size: CGFloat, reader: ScrollViewProxy) -> some View {
        let isDragged = dragging == id
        let centre = isDragged ? slotMid(of: id) ?? dragPoint.x : 0
        return Group {
            if let skill = skill(at: id) {
                skillButton(skill, place: id, size: size)
            } else {
                button(id, size: size)
            }
        }
        // While rearranging the buttons themselves take no tap: the place is dragged.
        .allowsHitTesting(editing == nil)
        .modifier(Wiggle(active: editing != nil && !isDragged, seed: places.firstIndex(of: id) ?? 0, size: size))
        .id(id)
        .contentShape(Rectangle())
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { frames[id] = $0 }
        // Lifted: still, bigger and shadowed, over the others.
        .scaleEffect(isDragged ? 1.15 : 1)
        .offset(x: isDragged ? dragPoint.x - grab - centre : 0, y: isDragged ? -8 : 0)
        .shadow(color: .black.opacity(isDragged ? 0.45 : 0), radius: 8, x: 0, y: 6)
        .zIndex(isDragged ? 1 : 0)
        .gesture(drag(id, reader: reader), including: editing != nil ? .all : .subviews)
    }

    // MARK: Buttons

    @ViewBuilder
    private func button(_ id: String, size: CGFloat) -> some View {
        switch id {
        case "auto":
            if forCompanion {
                // On your companion's turn: it decides for itself this round.
                RoundCommandButton(title: L("Auto"), icon: .paw, size: size, tint: .quiet, onHold: arrange) {
                    controller.letCompanionDecide()
                }
                .modifier(MoveActions(move: { move(id, by: $0) }))
            } else {
                // Faded where it can't play (a boss, a duel, monsters too strong for it); a tap says why.
                RoundCommandButton(title: L("Auto"), icon: .paw, size: size, tint: controller.isAuto ? .lit : .normal,
                                   onHold: arrange, dimmed: !controller.isAuto && !controller.canAuto) {
                    SoundEffects.shared.play(.tap, volume: 0.7)
                    controller.toggleAuto()
                }
                .accessibilityHint(controller.isAuto ? L("Auto is on. Tap to choose yourself.") : L("Auto: fight on your own."))
                .modifier(MoveActions(move: { move(id, by: $0) }))
            }
        case "pace":
            let fast = controller.speed > 1
            RoundCommandButton(title: L("Pace"), icon: .wind, size: size, tint: fast ? .lit : .normal,
                               onHold: arrange, text: fast ? "2×" : "1×") {
                SoundEffects.shared.play(.tap, volume: 0.7)
                controller.toggleSpeed()
            }
            .accessibilityHint(fast ? L("Battle speed: double. Tap for normal.") : L("Battle speed: normal. Tap for double."))
            .modifier(MoveActions(move: { move(id, by: $0) }))
        default:
            let info = BattleCommand(id)
            let heroOnly = forCompanion && Self.heroOnly.contains(id)
            let faded = heroOnly || (id == "capture" && !controller.canCapture)
            RoundCommandButton(title: info.title, icon: id == "items" && controller.needsHealing && !heroOnly ? .heartPlus : info.icon,
                               size: size, tint: heroOnly ? .normal : tint(for: id), onHold: arrange, dimmed: faded) {
                perform(id)
            }
            .accessibilityHint(heroOnly ? L("Only on your hero's turn") : "")
            .modifier(MoveActions(move: { move(id, by: $0) }))
        }
    }

    @ViewBuilder
    private func skillButton(_ skill: SkillDef, place id: String, size: CGFloat) -> some View {
        // No MP badge and no name in battle (the user, 2026-12-05); holding it wiggles the strip, and a tap
        // while they wiggle (or VoiceOver's Skill details) shows its card with its name and MP.
        let button = SkillCommandButton(skill: skill, cost: cost(of: skill), usable: controller.canUse(skill), size: size,
                                        picked: card == skill.id, showsCost: false) {
            use(skill)
        } onHold: {
            arrange()
        } onDetails: {
            show(skill)
        }
        button.modifier(MoveActions(move: { move(id, by: $0) }))
    }

    private func tint(for id: String) -> RoundCommandButton.Tint {
        if id == "items", controller.needsHealing { return .heal }
        return id == "attack" ? .primary : .normal
    }

    private func perform(_ id: String) {
        if forCompanion, Self.heroOnly.contains(id) {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            return
        }
        switch id {
        case "attack": controller.attack()
        case "items": controller.openItems()
        case "guard": controller.defend()
        case "run": controller.escape()
        // Faded while there's nothing to seal: a tap does nothing.
        case "capture": if controller.canCapture { controller.capture() }
        default: break
        }
    }

    // MARK: Skills

    /// Whoever is choosing: your companion on its turn, else your hero.
    private var mp: Int { (forCompanion ? controller.companion?.mp : controller.hero?.mp) ?? 0 }

    private func level(of skill: SkillDef) -> Int {
        forCompanion ? controller.companionLevel(of: skill) : controller.level(of: skill)
    }

    private func cost(of skill: SkillDef) -> Int {
        forCompanion ? controller.companionCost(of: skill) : controller.cost(of: skill)
    }

    /// A greyed skill does nothing but say why (`BattleController.useSkill`).
    private func use(_ skill: SkillDef) {
        hideCard?.cancel()
        card = nil
        if !controller.canUse(skill) { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
        controller.useSkill(skill)
    }

    /// Its card, for a few seconds or until a skill is tapped.
    private func show(_ skill: SkillDef) {
        card = skill.id
        hideCard?.cancel()
        hideCard = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            card = nil
        }
    }

    // MARK: Rearranging

    private var editBar: some View {
        HStack(spacing: 8) {
            Text(L("Drag to rearrange"))
                .font(HUDStyle.font(11))
                .foregroundStyle(HUDStyle.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Button(L("Reset order")) {
                UISelectionFeedbackGenerator().selectionChanged()
                resetting = true
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { editing = defaultOrder }
            }
                .font(HUDStyle.font(12))
                .foregroundStyle(HUDStyle.text)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(minHeight: 32)
                .background(Capsule().fill(.white.opacity(0.15)))
                .contentShape(Capsule())
            Button {
                finish()
            } label: {
                Text(L("Done"))
                    .font(HUDStyle.font(13))
                    .foregroundStyle(HUDStyle.ink)
                    .lineLimit(1)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 32)
                    .background(Capsule().fill(HUDStyle.gold))
                    .contentShape(Capsule())
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Capsule().fill(HUDStyle.ink.opacity(0.85)))
    }

    /// Every button wiggles, a little nudge to say so.
    private func arrange() {
        guard editing == nil else { return }
        hideCard?.cancel()
        card = nil
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        startEditing()
    }

    private func startEditing() {
        editingForCompanion = forCompanion
        resetting = false
        editing = savedOrder
    }

    /// The default for whoever is choosing (Reset order): your commands and skills, or the commands with
    /// your companion's skills just left of Attack.
    private var defaultOrder: [String] {
        let commands = controller.session.defaultBattleOrder.filter { !$0.hasPrefix("skill:") }
        guard forCompanion else { return controller.session.defaultBattleOrder }
        var order = commands
        let at = order.firstIndex(of: "attack").map { $0 + 1 } ?? 0
        order.insert(contentsOf: controller.companionSkills.reversed().map { Self.companionPrefix + $0.id }, at: at)
        return order
    }

    /// Saves the order and stops the wiggle.
    private func finish() {
        edgeScroll?.cancel()
        edgeScroll = nil
        if let editing {
            if resetting { controller.resetButtons() }
            save(editing, forCompanion: editingForCompanion)
        }
        resetting = false
        dragging = nil
        editing = nil
    }

    /// Saves an order, yours or (on its turn) your companion's.
    private func save(_ order: [String], forCompanion: Bool) {
        if forCompanion { controller.arrangeCompanionButtons(order) } else { controller.arrangeButtons(order) }
    }

    /// The drag that moves a place while rearranging: picked up at once (a nudge), the others making room
    /// as its middle passes theirs, dropped where it is on letting go. Barely moved, it was a tap: on a
    /// skill, its card.
    private func drag(_ id: String, reader: ScrollViewProxy) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { value in
                guard editing != nil else { return }
                if dragging != id {
                    guard let mid = slotMid(of: id) else { return }
                    grab = value.startLocation.x - mid
                    dragPoint = value.location
                    dragging = id
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
                dragPoint = value.location
                moveDragged()
                scrollNearEdge(at: value.location.x, reader: reader)
            }
            .onEnded { value in
                edgeScroll?.cancel()
                edgeScroll = nil
                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { dragging = nil }
                let tapped = abs(value.translation.width) < 6 && abs(value.translation.height) < 6
                if tapped, let skill = skill(at: id) { show(skill) }
            }
    }

    /// Puts the dragged place where its middle is among the others' middles (theirs don't move with it, so
    /// it doesn't swap back and forth on a boundary).
    private func moveDragged() {
        guard let id = dragging, let order = editing else { return }
        let centre = dragPoint.x - grab
        var leftToRight = places.filter { $0 != id }
        let before = leftToRight.filter { (frames[$0]?.midX ?? .infinity) < centre }.count
        leftToRight.insert(id, at: before)
        guard leftToRight != places else { return }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { editing = newOrder(leftToRight) }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    /// The middle of a place's slot as laid out now, from a neighbour's measured place (every button is
    /// the same width): the lifted one's own measure lagged behind its moves, so it was drawn a place or
    /// two off the finger.
    private func slotMid(of id: String) -> CGFloat? {
        let unit = RoundTile.size + CommandRow.spacing
        guard let i = places.firstIndex(of: id),
              let ref = places.first(where: { $0 != id && frames[$0] != nil }),
              let j = places.firstIndex(of: ref), let frame = frames[ref] else { return frames[id]?.midX }
        return frame.midX + CGFloat(i - j) * unit
    }

    /// The order from the strip's places left to right (its first at the right end).
    private func newOrder(_ leftToRight: [String]) -> [String] { Array(leftToRight.reversed()) }

    /// One place left or right (VoiceOver's Move left and Move right), saved at once unless rearranging.
    private func move(_ id: String, by step: Int) {
        var leftToRight = places
        guard let from = leftToRight.firstIndex(of: id) else { return }
        let to = from + step
        guard leftToRight.indices.contains(to) else { return }
        leftToRight.swapAt(from, to)
        let new = newOrder(leftToRight)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            if editing != nil { editing = new } else { save(new, forCompanion: forCompanion) }
        }
    }

    /// Held near an edge, a dragged button scrolls the strip on toward it, a button at a time.
    private func scrollNearEdge(at x: CGFloat, reader: ScrollViewProxy) {
        let edge: HorizontalEdge? = x < Self.edgeZone ? .leading : x > stripWidth - Self.edgeZone ? .trailing : nil
        guard let edge else {
            edgeScroll?.cancel()
            edgeScroll = nil
            return
        }
        guard edgeScroll == nil else { return }
        edgeScroll = Task { @MainActor in
            while !Task.isCancelled {
                if let next = hidden(toward: edge) {
                    withAnimation(.easeOut(duration: 0.3)) { reader.scrollTo(next, anchor: edge == .leading ? .leading : .trailing) }
                    try? await Task.sleep(for: .milliseconds(320))
                    // The finger stayed, what's under it moved.
                    moveDragged()
                }
                try? await Task.sleep(for: .milliseconds(180))
            }
        }
    }

    /// The nearest button hidden past `edge` (not the one being dragged): under the left chevron or
    /// beyond it, or past the right edge's fade.
    private func hidden(toward edge: HorizontalEdge) -> String? {
        let ids = buttonIDs.filter { $0 != dragging }
        switch edge {
        case .leading:
            let room = SideScroll<EmptyView>.chevronRoom
            return ids.last { (frames[$0]?.minX ?? 0) < room - 1 }
        case .trailing:
            return ids.first { (frames[$0]?.maxX ?? 0) > stripWidth - Self.edgeRoom - 12 }
        }
    }

    /// Debug `arrange` (the buttons wiggling), `dragbutton=<id>` (that one picked up and carried
    /// `dragby=` places, -1.5 (left) unless set), `order=<id>+<id>…` (a saved order, first at the right
    /// end) and `stripdemo` (holding a button, the wiggle, a skill carried two places right and dropped,
    /// Done, then Guard for the companion's turn: for a recording, no touches).
    private func debugStart() {
        // Debug `skills`: the first skill's card, for screenshots.
        if DebugLaunch.showsSkillCard, card == nil { card = skills.first?.id }
        if let saved = DebugLaunch.buttonOrder, controller.session.data.battleButtons != saved {
            controller.arrangeButtons(saved)
        }
        if DebugLaunch.stripDemo, !forCompanion, editing == nil { demo(); return }
        if DebugLaunch.companionStripDemo, forCompanion, editing == nil, !demoPlayed { demo(); return }
        guard DebugLaunch.arrangesButtons, editing == nil else { return }
        startEditing()
        guard let id = DebugLaunch.draggedButton else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            guard let frame = frames[id] else { return }
            grab = 0
            dragging = id
            dragPoint = CGPoint(x: frame.midX + (DebugLaunch.dragBy ?? -1.5) * (RoundTile.size + CommandRow.spacing), y: frame.midY)
            moveDragged()
        }
    }

    /// Debug `stripdemo`: what a player does, played by itself for a recording.
    private func demo() {
        demoPlayed = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            arrange()
            try? await Task.sleep(for: .seconds(2))
            // The leftmost skill on screen, carried two places right, between two others; on your
            // companion's turn its rightmost skill, carried left past Guard.
            let companion = forCompanion
            let visible = places.filter { $0.hasPrefix(companion ? Self.companionPrefix : "skill:") && (frames[$0]?.minX ?? -1) >= SideScroll<EmptyView>.chevronRoom }
            guard let id = companion ? visible.last : visible.first, let frame = frames[id] else { return }
            grab = 0
            dragPoint = CGPoint(x: frame.midX, y: frame.midY)
            dragging = id
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            let distance = (companion ? -(DebugLaunch.dragBy ?? 2.5) : 2.5) * (RoundTile.size + CommandRow.spacing)
            for step in 1...40 {
                try? await Task.sleep(for: .milliseconds(30))
                dragPoint.x = frame.midX + distance * CGFloat(step) / 40
                moveDragged()
            }
            try? await Task.sleep(for: .seconds(1))
            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { dragging = nil }
            try? await Task.sleep(for: .seconds(2))
            finish()
            try? await Task.sleep(for: .seconds(1.5))
            controller.defend()
        }
    }
}

/// VoiceOver's Move left and Move right on a battle button, moving its place in the strip.
private struct MoveActions: ViewModifier {
    let move: (Int) -> Void

    func body(content: Self.Content) -> some View {
        content
            .accessibilityAction(named: L("Move left")) { move(-1) }
            .accessibilityAction(named: L("Move right")) { move(1) }
    }
}

/// Auto at work: the commands' corner turns gold and says so, its ring turning, and a tap takes
/// the fight back from the next round. (The switch that starts it is in the commands' strip.)
private struct AutoPlaying: View {
    let onTakeOver: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turning = false

    var body: some View {
        VStack(alignment: .trailing, spacing: 16) {
            Text(L("Tap to take over"))
                .font(HUDStyle.font(10))
                .foregroundStyle(HUDStyle.text)
                .multilineTextAlignment(.trailing)
                .shadow(color: .black, radius: 0, x: 1, y: 1)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minWidth: 88)
                .accessibilityHidden(true)
            control
        }
    }

    private var control: some View {
        Button {
            SoundEffects.shared.play(.tap, volume: 0.7)
            onTakeOver()
        } label: {
            Text(L("AUTO"))
                .font(HUDStyle.font(16))
                .foregroundStyle(HUDStyle.ink)
                .frame(width: 88, height: 88)
                .background(
                    Circle()
                        .fill(RadialGradient(colors: [Color(red: 1, green: 0.92, blue: 0.55), Color(red: 0.98, green: 0.68, blue: 0.2)],
                                             center: UnitPoint(x: 0.35, y: 0.3), startRadius: 1, endRadius: 66))
                        .overlay(Circle().strokeBorder(.white.opacity(0.75), lineWidth: 2))
                )
                .overlay {
                    Circle()
                        .stroke(HUDStyle.gold, style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [9, 7]))
                        .frame(width: 104, height: 104)
                        .rotationEffect(.degrees(turning ? 360 : 0))
                }
        }
        .buttonStyle(RoundPressStyle())
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 4).repeatForever(autoreverses: false)) { turning = true }
        }
        .accessibilityLabel(L("Auto is on. Tap to choose yourself."))
    }
}

/// The commands' strip along the bottom (`BattleStrip`): every button the same size, evenly spaced.
nonisolated enum CommandRow {
    static let size: CGFloat = RoundTile.size
    static let spacing: CGFloat = 8
    static let narrowSize: CGFloat = 44
    static let narrowSpacing: CGFloat = 6
}

/// A freestanding skill pictogram with its MP badge. Holding it opens its details.
struct SkillCommandButton: View {
    let skill: SkillDef
    let cost: Int
    let usable: Bool
    let size: CGFloat
    /// Its card is showing: a gold rim.
    var picked = false
    /// Its MP as a badge at its top right (not in battle's row since 2026-12-05).
    var showsCost = true
    let action: () -> Void
    var onHold: (() -> Void)? = nil
    /// Its card (VoiceOver's Skill details); holding it calls `onHold`. Nil: `onHold`.
    var onDetails: (() -> Void)? = nil

    var body: some View {
        // No name under it (the user, 2026-12-05): VoiceOver reads it; holding it wiggles the strip.
        BattleRoundButton(size: size, enabled: usable, selected: picked, label: skill.name,
                          value: L("{cost} MP", ["cost": cost]), holdName: L("Skill details"),
                          action: action, onHold: onHold, onHoldAction: onDetails ?? onHold) {
            face
        }
        .overlay(alignment: .topTrailing) {
            if showsCost, cost > 0 {
                Text(verbatim: String(cost))
                    .font(HUDStyle.mono(max(8, size * 0.17)))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 3)
                    .frame(minWidth: size * 0.32, minHeight: size * 0.28)
                    .background(Capsule().fill(HUDStyle.mp).overlay(Capsule().strokeBorder(.white.opacity(0.85), lineWidth: 1)))
                    .offset(x: 3, y: -3)
                    .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder private var face: some View {
        // The Skills screen's framed tile (the user, 2026-11-30: "glossy boxed skill tiles are the
        // desired treatment"), with the battle skill's own picture inside; round since 2026-12-01.
        // The cartoon world's round skill icon has its own disc and rim: shown whole, the skill's colour
        // glowing behind it. It's the reference every battle button now follows (Design, 2026-12-11).
        let picture = GameControlArt.approvedImage(skill.id, inBattle: true)
            ?? skill.art.flatMap(ArtLibrary.shared.trimmedArtImage)
        if let icon = CartoonFX.icon(skill.id) {
            Image(uiImage: icon)
                .interpolation(.high)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .background(Circle().fill(Color(uiColor: skill.tileColor)).blur(radius: size * 0.1).opacity(0.7))
        } else if BattleSpellFrameArt.available {
            BattleSpellFrame(size: size, disc: Color(uiColor: skill.tileColor)) {
                if let picture {
                    Image(uiImage: picture)
                        .interpolation(picture.size.width > 64 ? .high : .none)
                        .resizable()
                        .scaledToFit()
                } else {
                    IconImage(skill.icon.flatMap(GameIcon.init) ?? .sparkles, size: size * BattleSpellFrameArt.picture)
                        .foregroundStyle(.white)
                }
            }
        } else {
            GameRoundTile(tint: Color(uiColor: skill.tileColor), size: size, glow: Color(uiColor: skill.tileColor)) {
                if let picture {
                    Image(uiImage: picture)
                        .interpolation(picture.size.width > 64 ? .high : .none)
                        .resizable()
                        .scaledToFit()
                } else {
                    IconImage(skill.icon.flatMap(GameIcon.init) ?? .sparkles, size: size * RoundTile.inner)
                        .foregroundStyle(.white)
                }
            }
        }
    }
}

/// Every battle button, the spell button's way (Design, 2026-12-11: "all battle buttons share the spell
/// button's style"): one round face at `size`, at least 44 points to tap; pressed it darkens and drops a
/// point; held it calls `onHold` (0.45 s); where it can't be used now grey and faded; chosen or switched on a
/// gold rim; `pulse` a soft breathing glow (Items when you're hurt). Only the face inside differs.
struct BattleRoundButton<Face: View>: View {
    let size: CGFloat
    var enabled = true
    var selected = false
    var pulse: Color? = nil
    let label: String
    var value: String = ""
    /// VoiceOver's name for what holding it does.
    var holdName: String = L("Arrange buttons")
    let action: () -> Void
    var onHold: (() -> Void)? = nil
    /// VoiceOver's hold action, where it isn't `onHold` (a skill's card).
    var onHoldAction: (() -> Void)? = nil
    @ViewBuilder let face: () -> Face

    @State private var pressed = false
    /// Set by a hold, so letting go afterwards doesn't also count as a tap.
    @State private var held = false
    @State private var breathing = false

    var body: some View {
        face()
            .frame(width: size, height: size)
            .overlay {
                if selected {
                    Circle().strokeBorder(HUDStyle.gold, lineWidth: max(2, (size * 0.055).rounded()))
                }
            }
            .shadow(color: pulse?.opacity(breathing ? 0.9 : 0.4) ?? .clear, radius: breathing ? 8 : 3)
            .saturation(enabled ? 1 : 0)
            .opacity(enabled ? 1 : 0.45)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
            .brightness(pressed ? RoundTile.pressedDarken : 0)
            .offset(y: pressed ? 1 : 0)
            .animation(.easeOut(duration: 0.08), value: pressed)
            .onTapGesture {
                if held { held = false } else { action() }
            }
            .onLongPressGesture(minimumDuration: 0.45) {
                guard let onHold else { return }
                held = true
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                onHold()
            } onPressingChanged: { pressing in
                pressed = pressing
                if pressing { held = false }
            }
            .onAppear { breathe() }
            .onChange(of: pulse != nil) { breathe() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityValue(value)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
            .accessibilityAction(named: holdName) { (onHoldAction ?? onHold)?() }
    }

    private func breathe() {
        guard pulse != nil else { breathing = false; return }
        withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { breathing = true }
    }
}

/// The cartoon skill icons' own frame (their dark edge, cream rim and the dark line inside it), cut from a
/// skill icon's art (`art/cartoon/spells/icons/bash.png`, its picture's disc taken out), round a coloured
/// disc with `picture` on it: how a battle button without a round icon of its own looks like one that has.
struct BattleSpellFrame<Picture: View>: View {
    let size: CGFloat
    var disc: Color = BattleSpellFrameArt.disc
    @ViewBuilder let picture: () -> Picture

    var body: some View {
        ZStack {
            Circle()
                .fill(disc)
                .overlay(Circle().fill(RadialGradient(stops: [.init(color: .white.opacity(0.22), location: 0),
                                                              .init(color: .clear, location: 0.5),
                                                              .init(color: .black.opacity(0.28), location: 1)],
                                                      center: UnitPoint(x: 0.5, y: 0.38), startRadius: 0,
                                                      endRadius: size * BattleSpellFrameArt.discShare * 0.55)))
                .frame(width: size * BattleSpellFrameArt.discShare, height: size * BattleSpellFrameArt.discShare)
            picture()
                .frame(width: size * BattleSpellFrameArt.picture, height: size * BattleSpellFrameArt.picture)
            if let frame = BattleSpellFrameArt.frame {
                Image(uiImage: frame).resizable().interpolation(.high)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

enum BattleSpellFrameArt {
    /// The share of the button its picture takes (a skill icon's picture fills about this much).
    static let picture: CGFloat = 0.56
    static var available: Bool { frame != nil }
    /// The skill icons' disc inside their rim: 132 of their 168 pixels.
    static let discShare: CGFloat = 132.0 / 168
    /// A skill icon's muted plum disc (bash's), for buttons with no colour of their own.
    static let disc = Color(red: 130 / 255, green: 98 / 255, blue: 100 / 255)

    /// bash.png with everything inside its rim's inner line cleared.
    static let frame: UIImage? = {
        guard DebugLaunch.cartoonWorld,
              let url = Bundle.main.url(forResource: "bash", withExtension: "png", subdirectory: "art/cartoon/spells/icons"),
              let data = try? Data(contentsOf: url), let source = UIImage(data: data), let cg = source.cgImage else { return nil }
        let side = CGFloat(cg.width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let cut = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            UIImage(cgImage: cg).draw(in: CGRect(x: 0, y: 0, width: side, height: side))
            let inner = side * discShare
            context.cgContext.setBlendMode(.clear)
            context.cgContext.fillEllipse(in: CGRect(x: (side - inner) / 2, y: (side - inner) / 2, width: inner, height: inner))
        }
        guard let out = cut.cgImage else { return nil }
        return UIImage(cgImage: out, scale: 3, orientation: .up)
    }()
}

/// A held skill's card, over the row: its name, element and level, its MP (red when there isn't
/// enough) and what it does.
private struct SkillCard: View {
    let skill: SkillDef
    let level: Int
    let cost: Int
    let enoughMP: Bool

    /// The MP's blue, lighter to read on the navy.
    private static let mpLight = Color(red: 0.55, green: 0.78, blue: 1)
    private static let shortRed = Color(red: 1, green: 0.45, blue: 0.4)

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if let element = skill.element {
                    ElementIcon(element: element, size: 16)
                }
                Text(skill.name)
                    .font(HUDStyle.font(13))
                    .foregroundStyle(HUDStyle.textGold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(L("Lv{level}", ["level": level]))
                    .font(HUDStyle.font(10).monospacedDigit())
                    .foregroundStyle(HUDStyle.text)
                    .fixedSize()
                Spacer(minLength: 6)
                Text(L("{cost} MP", ["cost": cost]))
                    .font(HUDStyle.font(11).monospacedDigit())
                    .foregroundStyle(enoughMP ? Self.mpLight : Self.shortRed)
                    .fixedSize()
            }
            if let description = skill.description, !description.isEmpty {
                Text(description)
                    .font(HUDStyle.body(11))
                    .foregroundStyle(HUDStyle.text.opacity(0.85))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(width: 220, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(HUDStyle.ink.opacity(0.92))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(HUDStyle.gold.opacity(0.6), lineWidth: 1.5))
        )
        .shadow(color: .black.opacity(0.35), radius: 3, x: 0, y: 2)
        .accessibilityElement(children: .combine)
    }
}

/// The name and icon of a battle button id (see `GameSession.battleButtons`).
private struct BattleCommand {
    let title: String
    let icon: GameIcon

    init(_ id: String) {
        switch id {
        case "attack": title = L("Attack"); icon = .sword
        case "items": title = L("Items"); icon = .backpack
        case "guard": title = L("Guard"); icon = .shield
        case "run": title = L("Run"); icon = .wind
        case "capture": title = L("Capture"); icon = .sealStone
        default: title = L("More"); icon = .more
        }
    }
}

/// The home-screen wiggle for buttons being rearranged, each a little out of step with the others.
/// About 3.5° each way, all at once, neighbours tilting opposite ways and each a little out of step
/// (`seed`), like the iPhone home screen; drawn from the clock, so a still catches it tilted. Under
/// Reduce Motion nothing turns: a gold dashed ring round the button says it can be moved instead.
private struct Wiggle: ViewModifier {
    let active: Bool
    var seed = 0
    var size: CGFloat = RoundTile.size
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // `Self.Content`: plain `Content` is the game's data store.
    func body(content: Self.Content) -> some View {
        if reduceMotion {
            content.overlay {
                if active {
                    Circle()
                        .strokeBorder(HUDStyle.gold, style: StrokeStyle(lineWidth: 2.5, dash: [6, 4]))
                        .frame(width: size + 6, height: size + 6)
                        .allowsHitTesting(false)
                }
            }
        } else {
            TimelineView(.animation(paused: !active)) { context in
                content.rotationEffect(.degrees(active ? angle(at: context.date) : 0))
            }
        }
    }

    private func angle(at date: Date) -> Double {
        let period = 0.28 + Double(seed % 3) * 0.02
        let wave = sin(2 * .pi * date.timeIntervalSinceReferenceDate / period + Double(seed) * 0.8)
        return 3.5 * wave * (seed.isMultiple(of: 2) ? 1 : -1)
    }
}

struct RoundCommandButton: View {
    enum Tint {
        /// Heal highlights Items when HP is low. Lit shows an active switch (Auto, double pace).
        case primary, normal, heal, quiet, lit
    }

    let title: String
    let icon: GameIcon
    let size: CGFloat
    let tint: Tint
    var onHold: (() -> Void)? = nil
    /// Faded and grey where it can't be used now (Capture with nothing to seal, Run on your companion's
    /// turn).
    var dimmed = false
    /// A word in the middle instead of the icon ("AUTO", "2×").
    var text: String? = nil
    let action: () -> Void

    var body: some View {
        // The spell button's look and states (Design, 2026-12-11): only the picture differs.
        BattleRoundButton(size: size, enabled: !dimmed, selected: tint == .lit,
                          pulse: tint == .heal ? HUDStyle.green : nil, label: title,
                          action: action, onHold: onHold) {
            if BattleSpellFrameArt.available {
                BattleSpellFrame(size: size) { inside }
            } else {
                GameRoundTile(tint: RoundTile.commandTint, size: size,
                              face: text == nil ? FairyHUD.face(icon, inBattle: true) : nil) { inside }
            }
        }
    }

    @ViewBuilder private var inside: some View {
        if let text {
            Text(text)
                .font(HUDStyle.font(size * 0.27))
                .foregroundStyle(tint == .lit ? AnyShapeStyle(FairyHUD.gold) : AnyShapeStyle(FairyHUD.cream))
                .shadow(color: .black.opacity(0.6), radius: 0, x: 0, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        } else {
            // More too, on the same tile and at the same size as the rest (the user, 2026-12-01).
            GameControlArt(icon: icon, size: size * (BattleSpellFrameArt.available ? BattleSpellFrameArt.picture : RoundTile.inner), inBattle: true)
        }
    }
}

/// A button that shrinks while pressed; holding it calls `onHold` instead of `action`.
private struct PressButton<Label: View>: View {
    let action: () -> Void
    let onHold: (() -> Void)?
    @ViewBuilder let label: () -> Label
    @State private var pressed = false
    /// Set by a hold, so letting go afterwards doesn't also count as a tap.
    @State private var held = false

    var body: some View {
        label()
            .contentShape(Rectangle())
            .brightness(pressed ? RoundTile.pressedDarken : 0)
            .offset(y: pressed ? 1 : 0)
            .animation(.easeOut(duration: 0.08), value: pressed)
            .onTapGesture {
                if held { held = false } else { action() }
            }
            .onLongPressGesture(minimumDuration: 0.45) {
                guard let onHold else { return }
                held = true
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                onHold()
            } onPressingChanged: { pressing in
                pressed = pressing
                if pressing { held = false }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
            .accessibilityAction(named: L("Arrange buttons")) { onHold?() }
    }
}

private struct RoundPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

// MARK: - Lists

private struct ChoiceCard<Content: View>: View {
    let title: String
    let onBack: () -> Void
    @ViewBuilder let content: () -> Content
    @State private var contentHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            WindowTitle(title, onClose: onBack)
            // Hug the rows; long lists scroll instead of growing past the scene.
            ScrollView {
                VStack(spacing: 6, content: content)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(max(contentHeight, 1), 220))
            .padding(HUDStyle.windowInset)
        }
        .frame(width: 300)
        .gameWindow()
        .popIn()
    }
}

private struct ChoiceRow<Label: View>: View {
    let action: () -> Void
    let enabled: Bool
    @ViewBuilder let label: () -> Label

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6, content: label)
                .font(HUDStyle.font(13))
                .foregroundStyle(HUDStyle.ink)
                .padding(.leading, 6)
                .padding(.trailing, 14)
                .padding(.vertical, 6)
                .background(Capsule().fill(enabled ? HUDStyle.cream : HUDStyle.dim))
        }
        .buttonStyle(RoundPressStyle())
    }
}

// MARK: - Status & results

/// A scrolling column as tall as its content, up to the room there is: when it all fits it's just
/// the content, no fade and nothing to scroll. When it doesn't, its bottom fades out while there's
/// more below (the end scrolls up clear of the fade), and its scroll bar runs down the window's
/// edge: it reaches `edge` out past the content on each side, the window's padding.
private struct FittedScroll<Content: View>: View {
    var edge: CGFloat = 0
    @ViewBuilder let content: () -> Content
    /// How tall the fade at the bottom is.
    private static var fade: CGFloat { 36 }
    @State private var contentHeight: CGFloat = 0
    @State private var viewHeight: CGFloat = 0
    /// How far it's scrolled down.
    @State private var scrolled: CGFloat = 0

    private var overflows: Bool { contentHeight > viewHeight + 1 }
    private var moreBelow: Bool { overflows && scrolled < contentHeight + Self.fade - viewHeight - 2 }

    var body: some View {
        ScrollView {
            content()
                .background(GeometryReader { proxy in
                    let frame = proxy.frame(in: .named("fittedScroll"))
                    Color.clear
                        .onAppear { contentHeight = frame.height; scrolled = -frame.minY }
                        .onChange(of: frame) { _, frame in
                            contentHeight = frame.height
                            scrolled = -frame.minY
                        }
                })
                .padding(.bottom, overflows ? Self.fade : 0)
                .padding(.horizontal, edge)
        }
        .coordinateSpace(name: "fittedScroll")
        .scrollBounceBehavior(.basedOnSize)
        .background(GeometryReader { proxy in
            Color.clear
                .onAppear { viewHeight = proxy.size.height }
                .onChange(of: proxy.size.height) { _, height in viewHeight = height }
        })
        .mask(
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, moreBelow ? .clear : .black], startPoint: .top, endPoint: .bottom)
                    .frame(height: Self.fade)
            }
        )
        // No taller than the content: a short list leaves the window short.
        .frame(maxHeight: contentHeight > 0 ? contentHeight : nil)
        .padding(.horizontal, -edge)
    }
}

private struct ResultPanel: View {
    /// The window's padding, which the rewards' scroll bar reaches out across to the edge.
    private static let inset: CGFloat = HUDStyle.windowInset
    let result: BattleResult
    let session: GameSession
    /// The names of everyone you fought, to tell who dropped what (`drops`).
    var foes: [String] = []
    let onContinue: () -> Void

    /// A boss's story first (the first time you beat it), then the summary; then, if needed, who
    /// stays behind (full party) and skill choices.
    private enum Stage { case story, summary, release, levelUp, companionLevelUp }
    @State private var stage: Stage
    /// The companion that grew and has a point to spend, its card after yours.
    @State private var companion: LevelUp?

    init(result: BattleResult, session: GameSession, foes: [String] = [], onContinue: @escaping () -> Void) {
        self.result = result
        self.session = session
        self.foes = foes
        self.onContinue = onContinue
        _stage = State(initialValue: result.story == nil ? .summary : .story)
    }

    private var title: String {
        switch result.outcome {
        case .victory: L("Victory!")
        case .fled: L("It got away…")
        case .defeat: L("Defeated…")
        case .escaped: L("Escaped")
        case .ongoing: ""
        }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            switch stage {
            case .story:
                if let story = result.story {
                    BossStoryCard(story: story, onDone: advance)
                        .transition(.opacity)
                }
            case .summary:
                summary
            case .release:
                LeaveBehindCard(session: session, onDone: advance)
                    .transition(.opacity)
            case .levelUp:
                if let level = result.newLevel {
                    LevelUpCard(session: session, level: level, onDone: advance)
                        .transition(.opacity)
                } else if result.masteryPoints > 0 {
                    LevelUpCard(session: session, level: session.data.hero.level, onDone: advance, mastery: result.masteryPoints)
                        .transition(.opacity)
                }
            case .companionLevelUp:
                if let companion, let petID = companion.petID {
                    LevelUpCard(session: session, level: companion.level, onDone: onContinue, owner: petID, name: companion.name)
                        .transition(.opacity)
                }
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: stage)
    }

    private func advance() {
        if stage == .story {
            stage = .summary
        } else if stage == .summary, session.pendingPet != nil {
            stage = .release
        } else if stage != .levelUp, stage != .companionLevelUp, result.newLevel != nil || result.masteryPoints > 0,
                  session.canSpendSkillPoint {
            stage = .levelUp
        } else if stage != .companionLevelUp,
                  let grown = result.others.first(where: { up in up.petID.map { session.companionCanSpendSkillPoint($0) } ?? false }) {
            // Your companion's skills to choose too, as yours (it's levelled up with you, or alone).
            companion = grown
            stage = .companionLevelUp
        } else {
            onContinue()
        }
    }

    private var summary: some View {
        VStack(spacing: 10) {
            Text(title)
                .font(HUDStyle.title(26))
                .foregroundStyle(result.outcome == .victory ? HUDStyle.textGold : HUDStyle.text)
                // Clear of the close button, and still centred.
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 18)
            // As tall as the rewards, scrolling only when they can't all fit (a big win, or a
            // phone on its side), with its scroll bar along the window's right edge.
            FittedScroll(edge: Self.inset) { details }
            Button(L("Continue"), action: advance)
                .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold))
                .padding(.top, 6)
        }
        .padding(Self.inset)
        .frame(maxWidth: 420)
        .gameWindow()
        // Closing it is Continue: the pay is already in your bag.
        .windowCloseButton(advance)
        .popIn()
        .padding(20)
    }

    /// Who dropped each thing found (item id to the monster's name), from the lines that said so
    /// ("Golden Hamster dropped Green Bamboo Staff!", `BattleController.concludeVictory`), and those
    /// lines, which the card leaves out: the finds' slots say it, under each (the user, 2026-11-19:
    /// the card listed every drop twice).
    private var drops: (sources: [String: String], told: Set<String>) {
        var sources: [String: String] = [:]
        var told: Set<String> = []
        let names = Array(Set(foes)).sorted()
        for entry in result.loot {
            guard let item = Content.shared.item(entry.id) else { continue }
            for name in names {
                let line = L("{name} dropped {item}!", ["name": name, "item": item.name])
                guard result.lines.contains(line) else { continue }
                if sources[entry.id] == nil { sources[entry.id] = name }
                told.insert(line)
            }
        }
        return (sources, told)
    }

    /// The pay, the level-up, what was found, and what else happened.
    private var details: some View {
        let found = self.drops
        return VStack(spacing: 10) {
            if result.exp > 0 || result.gold > 0 {
                HStack(spacing: 18) {
                    // None when you were out cold at the end (your friends won it).
                    if result.exp > 0 {
                        Label { Text(L("+{exp} EXP", ["exp": result.exp])) } icon: {
                            RewardStar()
                        }
                        // Always one line (playtesting 2026-10-30: it broke before EXP beside the coins).
                        .lineLimit(1)
                        .fixedSize()
                    }
                    GoldReward(amount: result.gold)
                }
                .font(HUDStyle.font(16))
                .foregroundStyle(HUDStyle.text)
            }
            if result.exp > 0 {
                ExpGainBar(session: session, exp: result.exp, levels: result.levelsGained, masteryPoints: result.masteryPoints)
            }
            if let level = result.newLevel {
                LevelUpBanner(level: level, gains: session.heroClass.growth * result.levelsGained, after: session.heroStats)
            }
            if !result.others.isEmpty {
                PartyLevelUps(others: result.others)
            }
            if !result.loot.isEmpty {
                LootGrid(loot: result.loot, sources: found.sources)
            }
            if !result.newCards.isEmpty {
                NewCards(session: session, ids: result.newCards)
            }
            ForEach(Array(result.lines.filter { !found.told.contains($0) }.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(HUDStyle.font(13))
                    .foregroundStyle(HUDStyle.text)
                    .multilineTextAlignment(.center)
            }
        }
    }
}

/// A boss beaten for the first time: what the win means, told as a short story before the pay.
/// The boss in a ring of light over the title; the paragraphs come in one after another, at about
/// reading pace. A tap shows the rest at once; Continue goes on to the rewards.
private struct BossStoryCard: View {
    let story: BossStory
    let onDone: () -> Void
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How many paragraphs are showing.
    @State private var shown = 0

    private var told: Bool { shown >= story.paragraphs.count }

    var body: some View {
        Group {
            if verticalSizeClass == .compact {
                // Landscape: the boss beside the story, so it all fits.
                HStack(spacing: 18) {
                    portrait(size: 80)
                    VStack(spacing: 10) {
                        heading
                        ViewThatFits(in: .vertical) {
                            paragraphs
                            ScrollView { paragraphs }
                                .scrollBounceBehavior(.basedOnSize)
                        }
                        continueButton
                    }
                }
            } else {
                VStack(spacing: 12) {
                    portrait(size: 96)
                    heading
                    paragraphs
                    continueButton
                }
            }
        }
        .padding(HUDStyle.windowInset)
        .frame(maxWidth: verticalSizeClass == .compact ? 620 : 420)
        .gameWindow()
        .contentShape(HUDStyle.windowShape)
        .onTapGesture { revealAll() }
        // Closing it skips the rest of the story, on to the rewards.
        .windowCloseButton(onDone)
        .popIn()
        .padding(20)
        .task { await tell() }
    }

    private func portrait(size: CGFloat) -> some View {
        SpriteImage(art: story.art, size: size)
            .frame(width: size + 16, height: size + 16)
            .background(
                Circle()
                    .fill(RadialGradient(colors: [HUDStyle.gold.opacity(0.3), HUDStyle.gold.opacity(0.04)],
                                         center: .center, startRadius: 0, endRadius: size * 0.6))
                    .overlay(Circle().strokeBorder(HUDStyle.gold.opacity(0.5), lineWidth: 1.5))
            )
            .accessibilityHidden(true)
    }

    /// The title, with a little star rule under it like a storybook chapter.
    private var heading: some View {
        VStack(spacing: 6) {
            Text(story.title)
                .font(HUDStyle.title(22))
                .foregroundStyle(HUDStyle.textGold)
                .multilineTextAlignment(.center)
            HStack(spacing: 8) {
                Capsule().fill(HUDStyle.gold.opacity(0.45)).frame(width: 44, height: 1.5)
                Text("✦").font(HUDStyle.font(11)).foregroundStyle(HUDStyle.textGold.opacity(0.8))
                Capsule().fill(HUDStyle.gold.opacity(0.45)).frame(width: 44, height: 1.5)
            }
            .accessibilityHidden(true)
        }
    }

    /// Every paragraph takes its place from the start (unshown ones invisible), so nothing jumps.
    private var paragraphs: some View {
        VStack(spacing: 10) {
            ForEach(Array(story.paragraphs.enumerated()), id: \.offset) { index, paragraph in
                Text(paragraph)
                    .font(HUDStyle.body(14))
                    .foregroundStyle(HUDStyle.text)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(index < shown ? 1 : 0)
                    .offset(y: index < shown ? 0 : 8)
            }
        }
    }

    private var continueButton: some View {
        Button(L("Continue")) {
            if told { onDone() } else { revealAll() }
        }
        .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold))
        .opacity(told ? 1 : 0.5)
        .padding(.top, 4)
    }

    /// One paragraph after another, each given time to be read (all at once with Reduce Motion).
    private func tell() async {
        if reduceMotion {
            shown = story.paragraphs.count
            return
        }
        var pause = 0.5
        for (index, paragraph) in story.paragraphs.enumerated() {
            try? await Task.sleep(for: .seconds(pause))
            guard !Task.isCancelled else { return }
            if shown <= index {
                withAnimation(.easeOut(duration: 0.8)) { shown = index + 1 }
            }
            pause = min(3.5, max(1.5, Double(paragraph.count) * 0.022))
        }
    }

    private func revealAll() {
        guard !told else { return }
        withAnimation(.easeOut(duration: 0.3)) { shown = story.paragraphs.count }
    }
}

/// What a win (or a quest) turned up, as little item tiles with how many and the name underneath,
/// each slot filling in turn with a pop and a chime. All at once with Reduce Motion.
struct LootGrid: View {
    let loot: [(id: String, count: Int)]
    var title = L("Found")
    /// Who dropped each (item id to a monster's name), in small dim letters under its name ("from
    /// Golden Hamster"); none for what no one in particular left.
    var sources: [String: String] = [:]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0

    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(HUDStyle.font(11)).foregroundStyle(HUDStyle.textGold)
            CenteredRows(spacing: 8, rowSpacing: 8) {
                ForEach(Array(loot.enumerated()), id: \.offset) { index, entry in
                    if let item = Content.shared.item(entry.id) {
                        let rarity = Content.shared.rarity(of: entry.id)
                        VStack(spacing: 3) {
                            ZStack {
                                // The empty slot it fills.
                                RoundedRectangle(cornerRadius: 40 * 0.26)
                                    .strokeBorder(.white.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                                    .frame(width: 40, height: 40)
                                    .opacity(index < shown ? 0 : 1)
                                if index < shown {
                                    ItemIcon(item: item, size: 40, count: entry.count)
                                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                                }
                            }
                            .frame(width: 40, height: 40)
                            Text(item.name)
                                .font(HUDStyle.font(10))
                                .foregroundStyle(HUDStyle.text)
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                                .opacity(index < shown ? 1 : 0)
                            if let source = sources[entry.id] {
                                Text(L("from {name}", ["name": source]))
                                    .font(HUDStyle.font(10))
                                    .foregroundStyle(HUDStyle.textDim)
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.8)
                                    .multilineTextAlignment(.center)
                                    .opacity(index < shown ? 1 : 0)
                            }
                        }
                        .frame(width: 78)
                        .accessibilityElement(children: .combine)
                        .accessibilityValue(rarity == .common ? "" : rarity.name)
                    }
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(GlassCard(radius: 12))
        .task { await reveal() }
    }

    /// Fills the slots one after another, a pop each, longer over a rare find's chime.
    private func reveal() async {
        guard shown == 0 else { return }
        guard !reduceMotion else {
            shown = loot.count
            return
        }
        try? await Task.sleep(for: .milliseconds(250))
        for index in loot.indices {
            let rarity = Content.shared.rarity(of: loot[index].id)
            withAnimation(.spring(response: 0.28, dampingFraction: 0.55)) { shown = index + 1 }
            SoundEffects.shared.play(rarity == .legendary ? .lootLegend : rarity >= .rare ? .lootRare : .lootPop)
            try? await Task.sleep(for: .milliseconds(rarity >= .rare ? 320 : 120))
        }
    }
}

/// Monster cards new to the Book after a win, face up, each with what it gives for good.
private struct NewCards: View {
    let session: GameSession
    let ids: [String]

    var body: some View {
        VStack(spacing: 6) {
            Text(ids.count == 1 ? L("New card!") : L("New cards!"))
                .font(HUDStyle.title(14))
                .foregroundStyle(HUDStyle.textGold)
            CenteredRows(spacing: 10, rowSpacing: 8) {
                ForEach(ids, id: \.self) { id in
                    if let monster = session.content.monster(id) {
                        VStack(spacing: 4) {
                            MonsterCardFace(monster: monster, width: 56)
                            Text(session.cardGain(of: monster).bonusSummary)
                                .font(HUDStyle.font(10))
                                .foregroundStyle(HUDStyle.textGreen)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            Text(L("Kept in your Monster Book, for good."))
                .font(HUDStyle.font(10))
                .foregroundStyle(HUDStyle.textDim)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(HUDStyle.gold.opacity(0.1)))
    }
}

/// Friends and your companion who went up a level with the win, each with their new level, in a
/// gold box like the hero's banner.
private struct PartyLevelUps: View {
    let others: [LevelUp]

    var body: some View {
        VStack(spacing: 6) {
            Text(others.count == 1 ? L("Level up!") : L("Level ups!"))
                .font(HUDStyle.title(14))
                .foregroundStyle(HUDStyle.textGold)
            CenteredRows(spacing: 6, rowSpacing: 6) {
                ForEach(Array(others.enumerated()), id: \.offset) { _, other in
                    HStack(spacing: 4) {
                        IconImage(.arrowUp, size: 11)
                            .foregroundStyle(HUDStyle.textGold)
                        Text(other.name)
                            .foregroundStyle(HUDStyle.text)
                        Text(L("Lv {level}", ["level": other.level]))
                            .foregroundStyle(HUDStyle.textGold)
                    }
                    .font(HUDStyle.font(12))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(HUDStyle.gold.opacity(0.14)))
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(HUDStyle.gold.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(HUDStyle.gold.opacity(0.4), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(others.map { L("{name} reached level {level}", ["name": $0.name, "level": $0.level]) }.joined(separator: ". "))
    }
}

/// The EXP a win brought, on the victory card under "+31 EXP" (the user, 2026-11-19): the bar to your
/// next level filling from where it stood before the fight to where it stands now, rolling over for
/// each level gained, the level beside it ticking up as it does, and how much is left to the next
/// under it. At the level cap it's the mastery bar (`GameSession.masteryBar`), as the map's XP bar
/// is there: each full one a skill point. All at once with Reduce Motion.
private struct ExpGainBar: View {
    let session: GameSession
    /// What the fight brought, the levels it was worth and the skill points from mastery.
    let exp: Int
    let levels: Int
    let masteryPoints: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How full the bar shows, and the level beside it (nil till it starts playing).
    @State private var fill: CGFloat?
    @State private var shownLevel: Int?
    /// The level's little hop as the bar rolls over.
    @State private var bump = false

    /// A whole bar at `level`: to the next level, or the mastery bar at the cap.
    private static func barLength(_ level: Int) -> Int {
        level >= GameSession.levelCap ? GameSession.masteryBar : GameSession.expToNext(level: level)
    }

    private var level: Int { session.data.hero.level }
    private var atCap: Bool { level >= GameSession.levelCap }
    /// The level the fight started at.
    private var startLevel: Int { max(1, level - levels) }
    /// The times the bar fills up and starts again: each level, and each skill point from mastery.
    private var rolls: Int { levels + masteryPoints }

    /// Where the bar stood before the fight: the EXP now, plus what the levels and the skill points
    /// gained took off it (`GameSession.gainHeroEXP`), less what the fight brought.
    private var before: Int {
        var total = session.data.hero.exp + masteryPoints * GameSession.masteryBar
        for passed in startLevel..<level {
            total += GameSession.expToNext(level: passed)
        }
        return max(0, total - exp)
    }

    private func fraction(_ value: Int, at level: Int) -> CGFloat {
        let whole = Self.barLength(level)
        return whole > 0 ? min(1, max(0, CGFloat(value) / CGFloat(whole))) : 0
    }

    /// How much is left to fill: to the next level, or at the cap to the next skill point.
    private var caption: String {
        let left = max(0, Self.barLength(level) - session.data.hero.exp).formatted()
        return atCap ? L("{exp} to the next skill point", ["exp": left])
            : L("{exp} to level {level}", ["exp": left, "level": level + 1])
    }

    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 6) {
                Text(L("Lv{level}", ["level": shownLevel ?? startLevel]))
                    .font(HUDStyle.font(11).monospacedDigit())
                    .foregroundStyle(bump ? HUDStyle.textGold : HUDStyle.text)
                    .scaleEffect(bump ? 1.2 : 1)
                    .fixedSize()
                GlossyBar(fraction: fill ?? fraction(before, at: startLevel), color: HUDStyle.exp, height: GlossyBar.progress)
            }
            Text(caption)
                .font(HUDStyle.font(10).monospacedDigit())
                .foregroundStyle(HUDStyle.textDim)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: 260)
        .task { await play() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Level {level}", ["level": level]))
        .accessibilityValue(caption)
    }

    /// From before the fight to now: up to full and over for each roll (three at most played; a
    /// bigger jump lands on its last), then on to where the bar stands now.
    private func play() async {
        guard fill == nil else { return }
        let target = fraction(session.data.hero.exp, at: level)
        guard !reduceMotion else {
            fill = target
            shownLevel = level
            return
        }
        fill = fraction(before, at: startLevel)
        shownLevel = startLevel
        // While the card pops in.
        try? await Task.sleep(for: .milliseconds(450))
        let played = min(rolls, 3)
        for step in 0..<played {
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.45)) { fill = 1 }
            try? await Task.sleep(for: .milliseconds(480))
            guard !Task.isCancelled else { return }
            // Empty again at once, the level ticking up.
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                fill = 0
                shownLevel = step == played - 1 ? level : min(level, (shownLevel ?? startLevel) + 1)
            }
            withAnimation(.spring(response: 0.25, dampingFraction: 0.5)) { bump = true }
            try? await Task.sleep(for: .milliseconds(200))
            withAnimation(.easeOut(duration: 0.25)) { bump = false }
        }
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.6)) { fill = target }
    }
}

/// A level-up, made a fuss of on the victory and quest cards: the new level on a gold medal in a
/// slowly turning sunburst, stars flying off it, "LEVEL UP!", and what the new levels raised.
struct LevelUpBanner: View {
    let level: Int
    /// What the levels raised: the class's growth for each level gained.
    let gains: Stats
    /// The stats now, with the levels in them (`GameSession.heroStats`): given, each raised stat
    /// shows from what it was to what it is ("ATK 24 → 26", the user, 2026-11-19), else only what
    /// it gained ("ATK +2").
    var after: Stats? = nil
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var burst = false

    /// The stats that went up, in the Character tab's order, with what each is now (nil without `after`).
    private var raised: [(label: String, value: Int, now: Int?)] {
        let all: [(label: String, value: Int, now: Int?)] = [
            (L("HP"), gains.hp, after?.hp), (L("MP"), gains.mp, after?.mp), (L("ATK"), gains.attack, after?.attack),
            (L("DEF"), gains.defense, after?.defense), (L("MAG"), gains.magic, after?.magic), (L("SPD"), gains.speed, after?.speed),
        ]
        return all.filter { $0.value > 0 }
    }

    /// On its side, the gains in one line: "ATK 24 → 26  DEF 18 → 19", or "+2 ATK, +1 DEF" without `after`.
    private var summaryLine: String {
        guard after != nil else { return gains.bonusSummary }
        return raised.map { stat in
            stat.now.map { "\(stat.label) \($0 - stat.value) → \($0)" } ?? "\(stat.label) +\(stat.value)"
        }.joined(separator: "   ")
    }

    var body: some View {
        Group {
            if verticalSizeClass == .compact {
                // Landscape: the medal beside the words, so the card still fits the screen.
                HStack(spacing: 16) {
                    medal(size: 50)
                    VStack(alignment: .leading, spacing: 4) {
                        title(size: 22)
                        Text(summaryLine)
                            .font(HUDStyle.font(11).monospacedDigit())
                            .foregroundStyle(HUDStyle.textGreen)
                    }
                }
            } else {
                VStack(spacing: 8) {
                    medal(size: 66)
                    title(size: 28)
                    CenteredRows(spacing: 5, rowSpacing: 5) {
                        ForEach(Array(raised.enumerated()), id: \.offset) { _, stat in
                            chip(stat.label, stat.value, now: stat.now)
                        }
                    }
                    Text(L("HP and MP fully restored"))
                        .font(HUDStyle.font(10))
                        .foregroundStyle(HUDStyle.textDim)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(HUDStyle.gold.opacity(0.12)))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(HUDStyle.gold.opacity(0.55), lineWidth: 1.5))
        .scaleEffect(shown ? 1 : 0.6)
        .opacity(shown ? 1 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.55).delay(0.15)) { shown = true }
            withAnimation(.easeOut(duration: 0.9).delay(0.3)) { burst = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Level up! You're now level {level}. {bonuses}", ["level": level, "bonuses": gains.bonusSummary]))
    }

    private func medal(size: CGFloat) -> some View {
        ZStack {
            TimelineView(.animation(minimumInterval: nil, paused: reduceMotion)) { context in
                let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 20) / 20
                // A soft glow, not a stark one: faint where it leaves the medal, mostly gone halfway
                // out, its wedges' edges blurred into the window's blue.
                if let rays = ArtLibrary.shared.artImage("level_up_rays") {
                    Image(uiImage: rays)
                        .resizable()
                        .renderingMode(.template)
                        .foregroundStyle(RadialGradient(stops: [
                            .init(color: HUDStyle.gold.opacity(0.38), location: 0.4),
                            .init(color: HUDStyle.gold.opacity(0.14), location: 0.65),
                            .init(color: HUDStyle.gold.opacity(0.04), location: 0.85),
                            .init(color: HUDStyle.gold.opacity(0), location: 1),
                        ], center: .center, startRadius: 0, endRadius: size * 1.2))
                        .frame(width: size * 2.4, height: size * 2.4)
                        .blur(radius: size * 0.04)
                        .rotationEffect(.degrees(turn * 360))
                }
            }
            // Stars fly off from behind the medal as it lands.
            ForEach(0..<8, id: \.self) { index in
                IconImage(.star, size: size * 0.18)
                    .foregroundStyle(index % 2 == 0 ? HUDStyle.text : HUDStyle.textGold)
                    .offset(burst ? Self.flight(of: index, radius: size) : .zero)
                    .opacity(burst ? 0 : 1)
            }
            if let face = ArtLibrary.shared.artImage("level_up_medal") {
                Image(uiImage: face)
                    .resizable()
                    .interpolation(.none)
                    .accessibilityHidden(true)
                    .shadow(color: HUDStyle.gold.opacity(0.9), radius: 10)
                    .frame(width: size, height: size)
            }
            VStack(spacing: -4) {
                Text(L("LV")).font(HUDStyle.title(size * 0.19))
                Text("\(level)")
                    .font(HUDStyle.title(size * 0.42))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            }
            .foregroundStyle(HUDStyle.ink)
            .padding(.horizontal, size * 0.1)
        }
        .frame(width: size, height: size)
    }

    /// Where star `index` of eight ends up, all the way round the medal.
    private static func flight(of index: Int, radius: CGFloat) -> CGSize {
        let angle = CGFloat(index) / 8 * 2 * .pi
        return CGSize(width: cos(angle) * radius, height: sin(angle) * radius * 0.8)
    }

    private func title(size: CGFloat) -> some View {
        Text(L("LEVEL UP!"))
            .font(HUDStyle.title(size))
            .foregroundStyle(HUDStyle.textGold)
            .shadow(color: HUDStyle.orange.opacity(0.9), radius: 0, x: 2, y: 2)
    }

    /// "ATK 24 → 26" (or "ATK +2" without what it is now): one raised stat, in a little dark pill,
    /// what it was dim and what it is green.
    private func chip(_ label: String, _ value: Int, now: Int?) -> some View {
        let change: Text = now.map { now in
            Text(verbatim: "\(now - value) → ").foregroundStyle(HUDStyle.textDim) + Text(verbatim: "\(now)").foregroundStyle(HUDStyle.textGreen)
        } ?? Text(verbatim: "+\(value)").foregroundStyle(HUDStyle.textGreen)
        let text: Text = Text(label + " ").foregroundStyle(HUDStyle.text) + change
        return text
            .font(HUDStyle.font(11).monospacedDigit())
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(HUDStyle.ink.opacity(0.7)))
    }
}

/// Wraps its views into rows like text, each row centred.
private struct CenteredRows: Layout {
    var spacing: CGFloat = 8
    var rowSpacing: CGFloat = 8

    private func rows(_ sizes: [CGSize], maxWidth: CGFloat) -> [[Int]] {
        var rows: [[Int]] = [[]]
        var width: CGFloat = 0
        for (index, size) in sizes.enumerated() {
            let row = rows[rows.count - 1]
            let needed = row.isEmpty ? size.width : width + spacing + size.width
            if !row.isEmpty, needed > maxWidth {
                rows.append([index])
                width = size.width
            } else {
                rows[rows.count - 1].append(index)
                width = needed
            }
        }
        return rows
    }

    private func rowWidth(_ row: [Int], _ sizes: [CGSize]) -> CGFloat {
        row.map { sizes[$0].width }.reduce(0, +) + spacing * CGFloat(max(0, row.count - 1))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        guard !sizes.isEmpty else { return .zero }
        let maxWidth = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? .infinity
        let rows = rows(sizes, maxWidth: maxWidth)
        let heights = rows.map { row in row.map { sizes[$0].height }.max() ?? 0 }
        let widest = rows.map { rowWidth($0, sizes) }.max() ?? 0
        return CGSize(width: maxWidth.isFinite ? maxWidth : widest,
                      height: heights.reduce(0, +) + rowSpacing * CGFloat(max(0, rows.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        var y = bounds.minY
        for row in rows(sizes, maxWidth: bounds.width) {
            let height = row.map { sizes[$0].height }.max() ?? 0
            var x = bounds.midX - rowWidth(row, sizes) / 2
            for index in row {
                subviews[index].place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(sizes[index]))
                x += sizes[index].width + spacing
            }
            y += height + rowSpacing
        }
    }
}

/// What a treasure chest held, as a battle's pay is shown (the user, 2026-11-18: "the same modal
/// window with the items/coins as the modal window after a fight"): its gold, and the item in a
/// slot that fills (`LootGrid`).
struct TreasureCard: View {
    let chest: String
    /// The chest's own picture, over its name (the user, 2026-11-18: "it should show the treasure
    /// visual as well").
    let art: String
    let item: String
    let gold: Int
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
                .onTapGesture {}
            VStack(spacing: 10) {
                SpriteImage(art: art, size: 72)
                    .padding(.top, 4)
                VStack(spacing: 2) {
                    Text(L("Treasure!"))
                        .font(HUDStyle.title(26))
                        .foregroundStyle(HUDStyle.textGold)
                        // Clear of the close button, and still centred.
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 18)
                    Text(chest)
                        .font(HUDStyle.font(12))
                        .foregroundStyle(HUDStyle.text)
                }
                if gold > 0 {
                    GoldReward(amount: gold)
                        .font(HUDStyle.font(16))
                        .foregroundStyle(HUDStyle.text)
                }
                LootGrid(loot: [(id: item, count: 1)])
                Button(L("Continue"), action: onClose)
                    .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold))
                    .padding(.top, 6)
            }
            .padding(HUDStyle.windowInset)
            .frame(maxWidth: 420)
            .gameWindow()
            .windowCloseButton(onClose)
            .popIn()
            .padding(20)
        }
    }
}
