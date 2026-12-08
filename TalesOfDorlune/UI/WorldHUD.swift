import SwiftUI

/// On-map HUD in Fairyland Online's style: your round face with HP, MP and XP, your companion's
/// small face on its corner, and your party top-left (the date is on the map, `MapOverlay`), a framed minimap top-right with what
/// just happened toasting under it, joystick bottom-left, and Chat and the menu bottom-right (one
/// button that opens into the menu's pages). While you're talking to someone (or any window is open
/// over the map) the controls step aside, so nothing peeks out from behind the conversation.
/// The HUD's minimap, a view of its own (the speed audit, 2026-11-17): it reads where you are, the dots
/// and the sky's tint itself, so a step into another cell or a walker moving redraws only it, not the
/// whole HUD round it as when the HUD's own body read them.
private struct HUDMinimap: View {
    let coordinator: GameCoordinator

    var body: some View {
        let session = coordinator.session
        let minimap = coordinator.minimap(explored: session.exploredVersion, overviews: WorldOverview.shared.images.count)
        MinimapWindow(
            picture: minimap.picture,
            cell: session.mapCell,
            dots: session.minimapDots,
            marks: session.minimapMarks,
            tint: session.skyTint,
            onOpen: { coordinator.open(.worldMap) }
        )
    }
}

struct WorldHUD: View {
    let coordinator: GameCoordinator
    /// The menu button opened into its list of pages (`GameMenu`).
    @State private var menuOpen = DebugLaunch.opensHUDMenu
    /// Settings → Gameplay → Controls: hidden, a tap on the map walks you there as before.
    @AppStorage(GameSettings.showJoystickKey) private var showJoystick = true
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// The joystick and the buttons opposite it as far up from the screen's foot (the user, 2026-11-28:
    /// "equal margins from the screen edge").
    private var bottomGap: (joystick: CGFloat, buttons: CGFloat) {
        (joystick: HUDMargins.bottom(onItsSide: onItsSide), buttons: HUDMargins.bottom(onItsSide: onItsSide))
    }
    /// On a phone on its side the bottom controls sit down in the home indicator's strip, a few
    /// points off the screen's edge (playtesting 2026-10-16: "should sit lower"): the indicator hides
    /// itself and a swipe there moves the joystick first (`GameView`). Upright, they keep over it.
    private var onItsSide: Bool { verticalSizeClass == .compact }
    /// How tall the faces (and a joined party's plate) are, and the minimap with the gold under it,
    /// measured: upright, the toasts go below whichever reaches lower (playtesting 2026-10-26: a long
    /// toast ran under the minimap).
    @State private var facesHeight: CGFloat = 0
    @State private var minimapHeight: CGFloat = 0
    /// How wide the buttons along the bottom are (Chat, the Bag, the menu), for the adventurer card over them.
    @State private var toolbarWidth: CGFloat = 0
    private var toastGap: CGFloat {
        onItsSide ? 10 : max(10, minimapHeight + 8 - facesHeight - 6)
    }
    private var bottomEdge: SwiftUI.Edge.Set { HUDMargins.bottomEdge(onItsSide: onItsSide) }

    private var session: GameSession { coordinator.session }
    private var controlsHidden: Bool { coordinator.overlay != nil }
    /// In a party you've joined it leads you: the joystick and what you'd walk up to (someone to
    /// talk to, your things, an adventurer) step aside till you leave it.
    private var following: Bool { session.joinedParty != nil }

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 6) {
                // On its side, your face, the party and the gold in one row, so the toasts under them
                // sit near the top, not in the middle of the screen (playtesting 2026-10-30); upright, a column.
                let panels = onItsSide ? AnyLayout(HStackLayout(alignment: .top, spacing: 8))
                                       : AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                panels {
                    // The faces open their stats, and the party folds and unfolds; the rest lets taps
                    // through to the map.
                    StatusCluster(session: session, beside: onItsSide, onInspect: { coordinator.open(.profile($0)) })
                        .coachTarget(.status)
                    // The gold you carry under your face, as Pixel Heroes shows it (playtesting 2026-10-26;
                    // by the minimap till 2026-10-30); a tap opens the Bag, where the coins are. The time
                    // of day right of it (on the world map till 0.9.265; the user, 2026-11-27).
                    HStack(spacing: FairyHUD.enabled ? 4 : 8) {
                        Button {
                            menuOpen = false
                            coordinator.open(.menu(.bag))
                        } label: {
                            GoldPill(amount: session.data.gold, size: 13, short: true)
                                .frame(minHeight: 30)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        // A tap opens the weather and what's coming (the user, 2026-12-08).
                        Button {
                            menuOpen = false
                            coordinator.open(.weather)
                        } label: {
                            // 44 points to tap, the pill no taller: 7 invisible points over and under it
                            // (iOS App Designer, 2026-12-08), and it shrinks a touch while pressed.
                            GameTimePill(session: session, size: 13)
                                .frame(minHeight: 30)
                                .padding(.vertical, 7)
                                .contentShape(Rectangle())
                                .padding(.vertical, -7)
                        }
                        .buttonStyle(PressScaleStyle())
                        .accessibilityHint(L("Shows the weather and what's coming"))
                    }
                    // The party you've joined: whose it is, and a way out of it.
                    if let joined = session.joinedParty, let leader = joined.leader {
                        JoinedPartyPlate(leader: leader, count: joined.members.count) { coordinator.leaveJoinedParty() }
                    }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { facesHeight = $0 }
                // What just happened, top centre under the panels on both sides (walking into a land
                // too: its toast, no banner of its own; playtesting 2026-10-24).
                // The autosave's "Saved" under them, in the same style, 10 points clear of the toast over
                // it (at 4 it ran into a two-line rare sighting; the iOS App Designer, 2026-12-08).
                VStack(spacing: 10) {
                    GameToasts(lines: session.log)
                    SavedBadge(lastSaved: session.lastSaved)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, toastGap)
                .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            VStack(alignment: .trailing, spacing: 6) {
                HUDMinimap(coordinator: coordinator)
                    .coachTarget(.minimap)
                // The quest you follow (Track, in its window), under the minimap; a tap opens it.
                if let quest = session.trackedQuest {
                    TrackedQuestPlate(session: session, quest: quest) {
                        menuOpen = false
                        session.questToOpen = quest.id
                        coordinator.open(.menu(.quests))
                    }
                    .stepsAside(controlsHidden)
                    .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.2), value: session.trackedQuest?.id)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { minimapHeight = $0 }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)

            // While the menu's open, a tap anywhere else closes it.
            if menuOpen {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .onTapGesture { menuOpen = false }
            }

            if showJoystick {
                JoystickView(input: coordinator.input)
                    .coachTarget(.joystick)
                    .stepsAside(controlsHidden || following)
                    // As far in from the edge as every other control (the HUD's own 8 points; playtesting
                    // 2026-10-17: it sat twice as far in as the toolbar opposite).
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(.bottom, bottomGap.joystick)
                    .ignoresSafeArea(.container, edges: bottomEdge)
            }

            VStack(alignment: .trailing, spacing: 10) {
                if let id = session.nearbyNPC, let npc = Content.shared.npc(id) {
                    Button {
                        coordinator.talkToNearby()
                    } label: {
                        if npc.role == .chest {
                            Text(L("Open {name}", ["name": npc.name]))
                        } else if npc.role == .waystone {
                            Text(L("Touch the waystone"))
                        } else if npc.role == .stairs {
                            if Content.shared.leadsDown(npc) {
                                Text(L("Go down"))
                            } else {
                                Text(L("Go up"))
                            }
                        } else {
                            Text(L("Talk to {name}", ["name": npc.name]))
                        }
                    }
                    .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold))
                    .transition(.scale(scale: 0.7, anchor: .bottomTrailing).combined(with: .opacity))
                    .stepsAside(controlsHidden || following)
                } else if session.nearbyPile != nil {
                    // What you lost when you fell, lying here (`LostPile`).
                    Button {
                        coordinator.pickUpPile()
                    } label: {
                        Text(L("Pick up your things"))
                    }
                    .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold))
                    .transition(.scale(scale: 0.7, anchor: .bottomTrailing).combined(with: .opacity))
                    .stepsAside(controlsHidden || following)
                } else if let bid = session.pendingBid, !session.bidOpen {
                    // An adventurer has walked up to buy what you've put up for trade: their offer
                    // opens when you tap (`GameView`'s `TradeBidCard`).
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) { session.bidOpen = true }
                    } label: {
                        Text(L("Trade with {name}", ["name": bid.buyer.name]))
                    }
                    .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold))
                    .transition(.scale(scale: 0.7, anchor: .bottomTrailing).combined(with: .opacity))
                    .stepsAside(controlsHidden || following)
                } else if let adventurer = session.nearbyAdventurer {
                    AdventurerCard(coordinator: coordinator, adventurer: adventurer, width: toolbarWidth)
                        .transition(.scale(scale: 0.8, anchor: .bottomTrailing).combined(with: .opacity))
                        .stepsAside(controlsHidden || following)
                }
                // Chat, the Bag, then the menu: one button that opens into its pages (playtesting
                // 2026-10-24: a row of four buttons, Chat and Settings up by the minimap), each a window
                // of its own (2026-10-25), Friends too.
                HStack(alignment: .bottom, spacing: 7) {
                    FLIconButton(icon: .talk, label: L("Chat"), size: RoundTile.size, freestanding: true) {
                        menuOpen = false
                        coordinator.open(.chat)
                    }
                    .overlay(alignment: .topTrailing) {
                        if session.unreadChat > 0 {
                            NoticeDot(size: 14)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    .accessibilityValue(session.unreadChat > 0 ? session.unreadChat.formatted() : "")
                    .coachTarget(.chat)
                    .stepsAside(controlsHidden)
                    // The Bag a tap away beside Chat (playtesting 2026-10-26: "Put an inventory button
                    // on the left of chat, so it's easier accessable"; 2026-10-30: right of it, by the
                    // menu): its window opens as from the menu.
                    FLIconButton(icon: MenuTab.bag.icon, label: MenuTab.bag.menuTitle, size: RoundTile.size, badge: badge(for: .bag), freestanding: true) {
                        menuOpen = false
                        coordinator.open(.menu(.bag))
                    }
                    .stepsAside(controlsHidden)
                    // A window chosen from it just opens, the menu closing behind it: closing the window
                    // closes everything (playtesting 2026-10-26). The Bag isn't in it: it has its own
                    // button, beside Chat (playtesting 2026-10-26).
                    GameMenu(items: [.character, .companions, .friends, .quests, .settings], open: $menuOpen,
                             badge: { badge(for: $0) }) { tab in
                        menuOpen = false
                        coordinator.open(.menu(tab))
                    }
                    .coachTarget(.toolbar)
                    .stepsAside(controlsHidden)
                }
                // How wide the buttons are, for the card over them to run to the menu button's edge.
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { toolbarWidth = $0 }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .padding(.bottom, bottomGap.buttons)
            .ignoresSafeArea(.container, edges: bottomEdge)
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: session.nearbyNPC)
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: session.nearbyAdventurer?.id)
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: session.nearbyPile)
        }
        .padding(.horizontal, HUDMargins.side)
        .padding(.top, 4)
        .onChange(of: controlsHidden) { if controlsHidden { menuOpen = false } }
    }

    private func badge(for tab: MenuTab) -> Bool {
        switch tab {
        case .character: session.canChooseClass || session.canSpendSkillPoint || session.hasNewSkills || session.hasGearUpgrade
        case .quests: session.activeQuests.contains { session.status(of: $0) == .ready }
        case .bag: session.count(of: "pet_egg") > 0
        case .companions, .friends, .settings: false
        }
    }
}

/// The top-left column's width: every panel in it as wide as the next (playtesting 2026-10-18), and
/// clear of the minimap on the narrowest phones. A party folded into one row just fits.
private enum TopLeft {
    static let width: CGFloat = 214
}

/// Fairyland Online's top-left faces: you in a big round frame with your level, HP, MP and XP; your companion's
/// face small on its bottom-right corner, a button of its own (2026-10-26: one stats block, yours); and the friends in your party, smaller. Once two or more friends travel
/// with you, they fold into one row of small faces under yours so they don't cover the map: tap the row to see
/// everyone in full, and the arrow by the last friend to fold them again. Your face or your stats open the Hero
/// window, your companion's face the Companions window (`GameCoordinator.open`), a friend's face their card.
private struct StatusCluster: View {
    let session: GameSession
    /// On a phone on its side: the party beside your face, not under it.
    var beside = false
    let onInspect: (Profile) -> Void
    @AppStorage(GameSettings.partyFoldedKey) private var folded = true

    var body: some View {
        let hero = session.data.hero
        let stats = session.heroStats
        let friends = session.partyMembers
        let crowded = friends.count >= 2
        let layout = beside ? AnyLayout(HStackLayout(alignment: .top, spacing: 8))
                            : AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
        layout {
            Button { onInspect(.hero) } label: {
                // Your face in its carved ring, your name and bars on the carved plate behind it (the
                // user, 2026-11-28: the companion's small face on its corner is gone).
                let exp = (hero.exp, hero.level >= GameSession.levelCap ? GameSession.masteryBar : GameSession.expToNext(level: hero.level))
                let glowing = session.canChooseClass || session.canSpendSkillPoint || session.hasNewSkills
                if FairyHUD.enabled {
                    // Art Designer 2's plate (review-03; Jurgen, 2026-12-08).
                    FairyHeroPlate(face: ArtLibrary.shared.heroPortrait(hero), level: hero.level, name: hero.name,
                                   detail: session.heroClass.name, hp: (hero.hp, stats.hp), mp: (hero.mp, stats.mp),
                                   exp: exp, glowing: glowing, width: TopLeft.width)
                } else {
                    HeroPlateRow(face: ArtLibrary.shared.heroPortrait(hero), level: hero.level, name: hero.name,
                                 detail: session.heroClass.name,
                                 hp: (hero.hp, stats.hp), mp: (hero.mp, stats.mp),
                                 exp: exp, glowing: glowing)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("{name}, level {level}: stats", ["name": hero.name, "level": hero.level]))
            if !friends.isEmpty {
                party(friends, crowded: crowded)
            }
        }
    }

    /// Your friends: folded into one row, or each in full.
    private func party(_ friends: [Adventurer], crowded: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if crowded && folded {
                FoldedParty(session: session, friends: friends) { setFolded(false) }
                    .transition(.opacity)
            } else {
                ForEach(friends) { friend in
                    // A friend waiting somewhere for you to come back for them is greyed out.
                    let away = session.whereabouts(of: friend)
                    let statsLabel = away.map { L("{name}, level {level}, waiting at {map}: stats", ["name": friend.name, "level": friend.level, "map": $0]) } ?? L("{name}, level {level}: stats", ["name": friend.name, "level": friend.level])
                    let detail = away == nil ? session.content.classDef(friend.classID).name : L("Waiting")
                    let stats = session.stats(of: friend)
                    let hp = min(stats.hp, max(0, friend.hp ?? stats.hp))
                    let mp = min(stats.mp, max(0, friend.mp ?? stats.mp))
                    let hasFoldArrow = crowded && friend.id == friends.last?.id
                    HStack(spacing: 4) {
                        Button { onInspect(.adventurer(friend)) } label: {
                            PartyMemberRow(face: ArtLibrary.shared.face(session.artID(for: friend)), level: friend.level,
                                           name: friend.name, detail: detail,
                                           hp: (hp, stats.hp), mp: (mp, stats.mp),
                                           width: TopLeft.width - (hasFoldArrow ? 32 : 0))
                            .saturation(away == nil ? 1 : 0)
                            .opacity(away == nil ? 1 : 0.75)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(statsLabel)
                        .accessibilityValue("\(detail), \(L("HP")) \(hp) / \(stats.hp), \(L("MP")) \(mp) / \(stats.mp)")
                        // Held down: send them on their way (also on their card, `ProfileWindow`).
                        .contextMenu {
                            Button(role: .destructive) { session.leaveParty(friend.id) } label: {
                                Label(L("Remove from party"), systemImage: "person.badge.minus")
                            }
                        }
                        .accessibilityAction(named: L("Remove from party")) { session.leaveParty(friend.id) }
                        if hasFoldArrow {
                            Button { setFolded(true) } label: { FoldArrow(up: true) }
                                .buttonStyle(.plain)
                                .accessibilityLabel(L("Fold your party into one row"))
                        }
                    }
                }
            }
        }
    }

    private func setFolded(_ value: Bool) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { folded = value }
    }
}

/// Your face in the top-left: bigger than the rest (2026-10-26), at least this tall, taller if your
/// name and bars beside it need more.
private enum HeroFace {
    static let size: CGFloat = 72
    /// Your bars' height, beside it.
    static let bar: CGFloat = 11
}

/// Your face and bars, carved (tools/hud_game_art.py, the user's pick, 2026-11-27): the plate (`WoodHeroPlate`)
/// behind, its name strip along the top and its three grooves holding HP, MP and XP, laid where the plate's
/// own drawing has them (its 1280-pixel canvas, `asset_checks.json`), and your face in the carved ring over
/// its left end (`HeroRing`). As wide as the top-left column, as tall as the ring.
private struct HeroPlateRow: View {
    let face: UIImage
    let level: Int
    let name: String
    let detail: String
    let hp: (Int, Int)
    let mp: (Int, Int)
    let exp: (Int, Int)
    let glowing: Bool

    // Tuck the plate under the portrait so its carved grooves start just past the ring.
    private static let plateX: CGFloat = 18
    private static let plateHeight: CGFloat = 60

    var body: some View {
        let plateWidth: CGFloat = TopLeft.width - Self.plateX
        let plateY: CGFloat = (HeroRing.side - Self.plateHeight) / 2
        // The plate's pixels to points (kit B's drawing is 396 tall, from row 442 and column 58, its caps
        // fixed; its grooves' fills from column 437 to 85 short of its right end, `asset_checks.json`).
        let k: CGFloat = Self.plateHeight / 396
        let grooveX: CGFloat = Self.plateX + 379 * k
        let grooveWidth: CGFloat = Self.plateX + plateWidth - 85 * k - grooveX
        let nameX: CGFloat = grooveX + GrooveBar.labelInset
        let nameWidth: CGFloat = grooveWidth - 2 * GrooveBar.labelInset
        let grooveHeight: CGFloat = 52 * k
        let hpY: CGFloat = plateY + 125 * k
        let nameHeight: CGFloat = 16
        let nameY: CGFloat = hpY - nameHeight - 1
        let mpY: CGFloat = plateY + 205 * k
        let xpY: CGFloat = plateY + 285 * k
        ZStack(alignment: .topLeading) {
            WoodThreeSlice.heroPlate
                .frame(width: plateWidth, height: Self.plateHeight)
                .offset(x: Self.plateX, y: plateY)
            ViewThatFits(in: .horizontal) {
                identity(nameFont: HUDStyle.title(14)).fixedSize()
                identity(nameFont: HUDStyle.title(12)).fixedSize()
                identity(nameFont: HUDStyle.font(10)).minimumScaleFactor(0.7)
            }
            .frame(width: nameWidth, height: nameHeight, alignment: .leading)
            .offset(x: nameX, y: nameY)
            GrooveBar(tag: L("HP"), value: hp.0, maximum: hp.1, color: HUDStyle.hp)
                .frame(width: grooveWidth, height: grooveHeight)
                .offset(x: grooveX, y: hpY)
            GrooveBar(tag: L("MP"), value: mp.0, maximum: mp.1, color: HUDStyle.mp)
                .frame(width: grooveWidth, height: grooveHeight)
                .offset(x: grooveX, y: mpY)
            GrooveBar(tag: L("XP"), value: exp.0, maximum: exp.1, color: HUDStyle.exp, showsNumbers: false)
                .frame(width: grooveWidth, height: grooveHeight)
                .offset(x: grooveX, y: xpY)
            HeroRing(face: face, level: level, glowing: glowing)
        }
        .frame(width: TopLeft.width, height: HeroRing.side, alignment: .topLeading)
    }

    /// Fit the whole name and class at the largest size the plate can hold.
    private func identity(nameFont: Font) -> some View {
        let heroName = Text(name).font(nameFont)
        let heroClass = Text(detail).font(HUDStyle.font(8)).foregroundStyle(HUDStyle.woodText.opacity(0.85))
        return Text("\(heroName)  \(heroClass)")
            .foregroundStyle(HUDStyle.woodText)
            .lineLimit(1)
    }
}

/// A bar in one of the hero plate's grooves: its tag at the left and the figures at the right, inside it.
private struct GrooveBar: View {
    let tag: String
    let value: Int
    let maximum: Int
    let color: Color
    var showsNumbers = true

    static let labelInset: CGFloat = 4

    var body: some View {
        GeometryReader { proxy in
            let share: CGFloat = maximum > 0 ? min(1, max(0, CGFloat(value) / CGFloat(maximum))) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(HUDStyle.barTrack.opacity(0.5))
                if share > 0 {
                    Capsule()
                        .fill(LinearGradient(colors: [color.opacity(0.8), color], startPoint: .top, endPoint: .bottom))
                        .frame(width: max(proxy.size.height, proxy.size.width * share))
                }
            }
            .overlay {
                HStack(spacing: 2) {
                    Text(tag)
                    Spacer(minLength: 0)
                    if showsNumbers { Text("\(value)/\(maximum)").monospacedDigit() }
                }
                .font(HUDStyle.mono(7))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.8), radius: 0, x: 0.5, y: 0.5)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Self.labelInset)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tag)
        .accessibilityValue("\(value) / \(maximum)")
    }
}

/// Your face in the ring (`WoodPortraitRing`, kit B: its window 750 of the ring's 1000 pixels, moved to the
/// canvas's middle by tools/hud_game_art.py), the whole ring inside `side` square (its drawing, socket and
/// all, is 1020 square), and your level on a badge over the socket at its lower left, growing with its digits.
private struct HeroRing: View {
    let face: UIImage
    let level: Int
    let glowing: Bool
    @State private var pulse = false

    static let side: CGFloat = 72

    var body: some View {
        let k: CGFloat = Self.side / 1020
        let canvas: CGFloat = 1280 * k
        // The ring's middle (the canvas's) from the middle of its drawing's box, which sits in the square's.
        let centre = CGSize(width: 10 * k, height: -10 * k)
        let window: CGFloat = 750 * k
        // The socket's middle, (265, 1015) on the canvas, in the square, and the badge's offset from its
        // bottom-left corner (the badge 17 by 15 at least, centred on it, never past the square's left).
        let socketX: CGFloat = (265 - 640) * k + centre.width + Self.side / 2
        let socketY: CGFloat = (1015 - 640) * k + centre.height + Self.side / 2
        let badgeX: CGFloat = max(0, socketX - 8.5)
        let badgeY: CGFloat = socketY + 7.5 - Self.side
        // Light in both looks, as the ring is (kit B, the user, 2026-12-05: the HUD light only).
        let badgeFill = Color(red: 0.97, green: 0.9, blue: 0.76)
        ZStack {
            AvatarImage(image: face, size: window, inset: window * 0.06)
                .background(Circle().fill(RadialGradient(colors: [HUDStyle.portrait, HUDStyle.portraitRim],
                                                         center: UnitPoint(x: 0.4, y: 0.35), startRadius: 1, endRadius: window * 0.7)))
                .clipShape(Circle())
                .offset(centre)
            Image("WoodPortraitRing")
                .resizable()
                .frame(width: canvas, height: canvas)
                .offset(centre)
        }
        .frame(width: Self.side, height: Self.side)
        .overlay(alignment: .bottomLeading) {
            Text("\(level)")
                .font(HUDStyle.mono(9))
                .foregroundStyle(HUDStyle.woodText)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 3)
                .frame(minWidth: 17, minHeight: 15)
                .background {
                    Capsule().fill(badgeFill)
                        .overlay(Capsule().strokeBorder(HUDStyle.ink.opacity(0.8), lineWidth: 1.2))
                }
                .offset(x: badgeX, y: badgeY)
        }
        .shadow(color: glowing ? HUDStyle.gold.opacity(pulse ? 1 : 0.3) : .black.opacity(0.35), radius: glowing ? 8 : 2, y: glowing ? 0 : 2)
        .onAppear {
            guard glowing else { return }
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

/// Your companion's face as a button on the corner of yours: its name, level and HP read out, and a
/// tap opens the Companions window.
private struct CompanionBadgeButton: View {
    let session: GameSession
    let pet: Pet
    let open: () -> Void

    var body: some View {
        let stats = session.stats(of: pet)
        Button(action: open) {
            CompanionBadge(face: ArtLibrary.shared.face(session.artID(for: pet)), fainted: pet.hp <= 0)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("{name}, level {level}: stats", ["name": pet.name, "level": pet.level]))
        .accessibilityValue(pet.hp > 0 ? L("HP") + " \(pet.hp) / \(stats.hp)" : L("Fainted"))
    }
}

/// Your companion's small round face: a bevelled ring round it and a dark rim outside that, so it
/// reads as a button apart from your face beneath (no HP arc on it: playtesting 2026-10-26; its HP
/// is read out, and in the Companions window). Grey once it has fainted. No level chip, as small as it is: its level is in the Companions window, and read out.
/// Drawn `size` across, tapped anywhere in a circle `target` across (44 points, Apple's least).
private struct CompanionBadge: View {
    let face: UIImage
    let fainted: Bool

    static let size: CGFloat = 30
    static let target: CGFloat = 44
    /// Its middle this far in from your portrait's bottom-right corner (the square's, not the
    /// circle's): it covers the corner of your face and hangs a little past it.
    static let inset: CGFloat = 12
    /// How far its tap area reaches below your row.
    static var overhang: CGFloat { target / 2 - inset }

    var body: some View {
        Image(uiImage: face)
            .interpolation(.none)
            .resizable()
            .scaledToFit()
            .padding(Self.size * 0.1)
            .frame(width: Self.size, height: Self.size)
            .background(Circle().fill(RadialGradient(colors: [HUDStyle.portrait, HUDStyle.portraitRim],
                                                     center: UnitPoint(x: 0.4, y: 0.35), startRadius: 1, endRadius: Self.size * 0.7)))
            .clipShape(Circle())
            .saturation(fainted ? 0 : 1)
            .overlay(Circle().strokeBorder(HUDStyle.bevel, lineWidth: 2))
            .background(Circle().fill(HUDStyle.frameDark).padding(-1.5))
            .shadow(color: .black.opacity(0.45), radius: 1.5, y: 1)
            .frame(width: Self.target, height: Self.target)
            .contentShape(Circle())
    }
}

/// A big party folded into one row of small faces under yours: your friends' (grey while they wait
/// somewhere for you). Tap it to see everyone in full.
private struct FoldedParty: View {
    let session: GameSession
    let friends: [Adventurer]
    let unfold: () -> Void

    var body: some View {
        Button(action: unfold) {
            HStack(spacing: 4) {
                ForEach(friends) { friend in
                    Portrait(face: ArtLibrary.shared.face(session.artID(for: friend)), level: friend.level, size: 30)
                        .saturation(friend.waitingAt == nil ? 1 : 0)
                }
                FoldArrow(up: false)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            // As wide as the faces and the arrow (playtesting 2026-10-30: "The width of the bar of the
            // party should be auto width"), not the row above's.
            .paperPanel(HUDStyle.hudPanelShape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("Show your whole party"))
    }
}

/// The little orange arrow on the party's fold: down to unfold it, up to fold it again.
private struct FoldArrow: View {
    let up: Bool

    var body: some View {
        IconImage(up ? .chevronUp : .chevronDown, size: 12)
            .font(.system(size: 9, weight: .black))
            .foregroundStyle(.white)
            .frame(width: 18, height: 18)
            .background(Circle().fill(HUDStyle.orange).overlay(Circle().strokeBorder(.white.opacity(0.8), lineWidth: 1)))
            .shadow(color: .black.opacity(0.35), radius: 1, y: 1)
            .frame(width: 28, height: 28)
            .contentShape(Rectangle())
    }
}

/// A friend's portrait, labels and current vitals, on the carved party plate.
private struct PartyMemberRow: View {
    let face: UIImage
    let level: Int
    let name: String
    let detail: String
    let hp: (value: Int, maximum: Int)
    let mp: (value: Int, maximum: Int)
    let width: CGFloat

    private static let height: CGFloat = 36
    // The left cap contains the portrait, and the upper strip ends above the first groove.
    private static let leftCap: CGFloat = 1.0795
    private static let rightCap: CGFloat = 0.304
    // Align to the carved tracks, leaving enough space between the two rows for their figures.
    private static let grooveHeight: CGFloat = 5

    var body: some View {
        let nameStart = Self.height * Self.leftCap + 4
        let nameWidth = width - nameStart - Self.height * Self.rightCap - 4
        let grooveStart = Self.height * Self.leftCap - 1
        let grooveWidth = width - grooveStart - Self.height * Self.rightCap
        let nameText = Text(verbatim: name).foregroundStyle(HUDStyle.nameYellow)
        let detailText = Text(verbatim: detail).foregroundStyle(HUDStyle.text)
        return WoodThreeSlice(name: "WoodPartyFrame", left: Self.leftCap, right: Self.rightCap)
            .frame(width: width, height: Self.height)
            .overlay(alignment: .leading) {
                Portrait(face: face, level: level, size: Self.height * 0.76)
                    .frame(width: Self.height, height: Self.height)
            }
            .overlay(alignment: .topLeading) {
                Text("\(nameText)  \(detailText)")
                    .font(HUDStyle.font(10))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .shadow(color: .black.opacity(0.7), radius: 0, x: 0, y: 1)
                    .frame(width: nameWidth, height: 10, alignment: .leading)
                    .offset(x: nameStart, y: Self.height * 0.32 - 5)
            }
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    vital(L("HP"), hp, color: HUDStyle.hp, width: grooveWidth, center: 65)
                    vital(L("MP"), mp, color: HUDStyle.mp, width: grooveWidth, center: 89)
                }
                .offset(x: grooveStart)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
    }

    private func vital(_ tag: String, _ stat: (value: Int, maximum: Int), color: Color, width: CGFloat,
                       center: CGFloat) -> some View {
        GrooveBar(tag: tag, value: stat.value, maximum: stat.maximum, color: color)
            .frame(width: width, height: Self.grooveHeight)
            .offset(y: Self.height * center / 120 - Self.grooveHeight / 2)
    }
}

/// A round, bevelled portrait with Fairyland Online's little level chip at the bottom left: a circle for one
/// digit, a pill as wide as the number for more (playtesting 2026-10-17). It glows when
/// there's something to spend (a class to choose, skill points).
private struct Portrait: View {
    let face: UIImage
    let level: Int
    let size: CGFloat
    var glowing = false
    @State private var pulse = false

    var body: some View {
        AvatarImage(image: face, size: size, inset: size * 0.08)
            .background(Circle().fill(RadialGradient(colors: [HUDStyle.portrait, HUDStyle.portraitRim],
                                                     center: UnitPoint(x: 0.4, y: 0.35), startRadius: 1, endRadius: size * 0.7)))
            .clipShape(Circle())
            .overlay {
                if size > 40 {
                    // Your face in the ring (`WoodPortraitRing`, its window 750 of its 1000 pixels),
                    // your level in the socket on its lower left.
                    let canvas = size * 1280 / 750
                    Image("WoodPortraitRing")
                        .resizable()
                        .frame(width: canvas, height: canvas)
                        .overlay {
                            Text("\(level)")
                                .font(HUDStyle.mono(11))
                                .foregroundStyle(HUDStyle.ink)
                                .lineLimit(1)
                                .fixedSize()
                                .offset(x: -375.0 / 1280 * canvas, y: 375.0 / 1280 * canvas)
                        }
                        .allowsHitTesting(false)
                } else {
                    Circle().strokeBorder(HUDStyle.bevel, lineWidth: 2)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if size <= 40 {
                Text("\(level)")
                    .font(HUDStyle.mono(size > 40 ? 10 : 8))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, size > 40 ? 4 : 3)
                    .frame(minWidth: size * 0.34, minHeight: size * 0.34)
                    .background(Capsule().fill(HUDStyle.frameDark).overlay(Capsule().strokeBorder(HUDStyle.bevel, lineWidth: 1.5)))
                    .offset(x: -2, y: 2)
                }
            }
            .shadow(color: glowing ? HUDStyle.gold.opacity(pulse ? 1 : 0.3) : .black.opacity(0.35), radius: glowing ? 8 : 2, y: glowing ? 0 : 2)
            .onAppear {
                guard glowing else { return }
                withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true }
            }
    }
}

/// A bar in the top-left with its tag (HP, MP, XP) on a dark chip after it, the chips one width so
/// the bars line up. XP's bar is thinner and has no numbers.
private struct TaggedBar: View {
    let tag: String
    let value: Int
    let maximum: Int
    let color: Color
    var height: CGFloat = 9
    var showsNumbers = true

    var body: some View {
        HStack(spacing: 3) {
            StatBar(label: "", value: value, maximum: maximum, color: color, height: height, showsNumbers: showsNumbers)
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

/// The quest you follow (`GameSession.trackedQuest`, Track in its window), on a small plate under the
/// minimap (the user's UI review, 2026-11-19): its name, and what's next under it, how far along
/// ("0/10" over a thin bar), who to take it to, or who to report back to, in green once it's done.
/// Hardly wider than the minimap, so it keeps clear of the notices in the middle, the compass on the
/// minimap's rim and, on a 375-point phone, the top-left column (`TopLeft.width`); a long name runs
/// onto a second line. A tap opens the quest's window.
private struct TrackedQuestPlate: View {
    let session: GameSession
    let quest: QuestDef
    let onOpen: () -> Void

    private static let width: CGFloat = 140

    var body: some View {
        let status = session.status(of: quest)
        let ready = status == .ready
        Button {
            SoundEffects.shared.play(.tap, volume: 0.7)
            onOpen()
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    IconImage(MenuTab.quests.icon, size: 11)
                        .foregroundStyle(HUDStyle.textGold)
                    Text(quest.title)
                        .font(HUDStyle.font(11))
                        .foregroundStyle(HUDStyle.text)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if case .active(let done, let goal) = status, quest.objective.type != .deliver {
                    HStack(spacing: 5) {
                        GlossyBar(fraction: CGFloat(done) / CGFloat(max(goal, 1)), color: HUDStyle.gold, height: 6)
                        Text(verbatim: "\(done)/\(goal)")
                            .font(HUDStyle.font(10))
                            .monospacedDigit()
                            .foregroundStyle(HUDStyle.textGold)
                            .fixedSize()
                    }
                } else if let step = session.nextStep(of: quest) {
                    Text(step)
                        .font(HUDStyle.font(10))
                        .foregroundStyle(ready ? HUDStyle.textGreen : HUDStyle.textGold)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(width: Self.width, alignment: .leading)
            .frame(minHeight: 34)
            .paperPanel(HUDStyle.hudPanelShape)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L("Tracked quest: {quest}", ["quest": quest.title]))
        .accessibilityValue(session.nextStep(of: quest) ?? "")
        .accessibilityHint(L("Shows its story and rewards"))
    }
}

/// Under your party, while you travel in someone else's (`GameSession.joinedParty`): whose it is and
/// how many of them, and Leave party.
private struct JoinedPartyPlate: View {
    let leader: Adventurer
    let count: Int
    let leave: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            IconImage(.users, size: 13)
                .foregroundStyle(HUDStyle.textGreen)
            VStack(alignment: .leading, spacing: 0) {
                Text(L("In {name}'s party", ["name": leader.name]))
                    .font(HUDStyle.font(11))
                    .foregroundStyle(HUDStyle.text)
                Text(L("{count} of them, and you", ["count": count]))
                    .font(HUDStyle.font(9))
                    .foregroundStyle(HUDStyle.textDim)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            // On one line: the words beside it give way instead.
            Button(action: leave) {
                Text(L("Leave party"))
                    .lineLimit(1)
                    .fixedSize()
            }
            .buttonStyle(PixelButtonStyle(compact: true))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(width: TopLeft.width)
        .paperPanel(HUDStyle.hudPanelShape)
    }
}

/// What just happened (EXP and gold won, an item found, a quest's step, the land you walk into, the
/// game's announcements): toasts in the battle's style (`ToastLabel`), top centre, each for a few
/// seconds, three at most, newest last; then they live in the chat (`GameSession.post`; playtesting
/// 2026-10-24: Fairyland Online's yellow lines piled up in the top-left corner, then black pills with
/// icons down the right, unlike the battle's).
private struct GameToasts: View {
    let lines: [GameSession.LogLine]
    /// How long each shows.
    private static let shown: TimeInterval = 3.5

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let showing = Array(lines.filter { context.date.timeIntervalSince($0.time) < Self.shown }.suffix(3))
            VStack(spacing: 4) {
                ForEach(showing) { line in
                    ToastLabel(text: line.text)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: showing.map(\.id))
        }
        // As wide as the battle's line runs at most: long notices wrap within the plate.
        .frame(maxWidth: 300)
    }
}

/// XP toward the next level: a thin bar under HP and MP, tagged as they are and as long as theirs.
private struct ExpBar: View {
    let value: Int
    let maximum: Int
    var height: CGFloat = 9

    var body: some View {
        TaggedBar(tag: L("XP"), value: value, maximum: maximum, color: HUDStyle.exp, height: height, showsNumbers: false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L("XP"))
            .accessibilityValue("\(value) / \(maximum)")
    }
}

/// The menu: one round button with three lines that, tapped, grows into a panel listing the menu's
/// windows (Hero, Companion, Friends, Quests, Settings), the round close button in its top
/// right corner (playtesting 2026-10-25). A gold dot on the button while any window has something new,
/// and on that window's row. It takes the button's room only: open, the panel spreads up and to the
/// left over Chat, which stays put (playtesting 2026-10-24: it pushed Chat aside). Tapping a row opens
/// that window and closes the panel (playtesting 2026-10-26).
private struct GameMenu: View {
    let items: [MenuTab]
    @Binding var open: Bool
    let badge: (MenuTab) -> Bool
    let onPick: (MenuTab) -> Void

    private static let button: CGFloat = RoundTile.size
    private static let spring = Animation.spring(response: 0.34, dampingFraction: 0.78)

    var body: some View {
        // The button stays where it is, and the menu opens over it, its foot just above the button
        // (the user, 2026-11-16: "Show this menu above the hamburger menu"): a tap on the button
        // again, or the menu's close button, closes it.
        Button {
            SoundEffects.shared.play(.tap, volume: 0.7)
            open.toggle()
        } label: {
            GameRoundTile(tint: RoundTile.commandTint, size: Self.button, face: FairyHUD.face(.more, inBattle: false)) {
                GameControlArt(icon: .more, size: Self.button * RoundTile.inner)
            }
                .brightness(open ? RoundTile.pressedDarken : 0)
                .overlay(alignment: .topTrailing) {
                    if !open, items.contains(where: badge) {
                        NoticeDot(size: 14)
                            .allowsHitTesting(false)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(RoundTilePressStyle())
        .accessibilityLabel(open ? L("Close menu") : L("Open menu"))
        .overlay(alignment: .bottomTrailing) {
            if open {
                panel
                    .fixedSize()
                    .padding(.bottom, Self.button + 10)
                    .transition(.scale(scale: 0.4, anchor: .bottomTrailing).combined(with: .opacity))
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 2, x: 0, y: 2)
        .animation(Self.spring, value: open)
        .frame(width: Self.button, height: Self.button, alignment: .bottomTrailing)
    }

    /// The open menu: its windows, one after another, and the close button over its top right
    /// corner, as on every window (playtesting 2026-10-25).
    private var panel: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(items) { row($0) }
        }
        // As much room above the first row as below the last (playtesting 2026-10-26): the close
        // button hangs off the corner, clear of the rows' names on the left.
        .padding(.vertical, 6)
        .padding(.horizontal, 4)
        .frame(width: HUDMargins.width)
        .background(Self.surface(RoundedRectangle(cornerRadius: HUDMargins.radius)))
        .onPaper()
        .overlay(alignment: .topTrailing) {
            OrangeCloseButton {
                SoundEffects.shared.play(.tap, volume: 0.7)
                open = false
            }
            .accessibilityLabel(L("Close menu"))
            .offset(x: OrangeCloseButton.overhang, y: -OrangeCloseButton.overhang)
        }
    }

    /// The button's and the panel's face: the HUD's blue tile with its bevel.
    private static func surface(_ shape: some InsettableShape) -> some View {
        HUDStyle.panelSurface(shape)
    }

    private func row(_ tab: MenuTab) -> some View {
        Button {
            SoundEffects.shared.play(.tap, volume: 0.7)
            onPick(tab)
        } label: {
            HStack(spacing: 9) {
                IconImage(tab.icon, size: 24)
                Text(tab.menuTitle)
                    .font(HUDStyle.font(13))
                    .foregroundStyle(.white)
                    .shadow(color: HUDStyle.frameDark, radius: 0, x: 1, y: 1)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                if badge(tab) {
                    NoticeDot(size: 12)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
    }
}

/// The HUD's room from the screen's edges, which the big windows keep too (the menu's, the map, Chat:
/// playtesting 2026-10-25, "the same margin spaces on each side as the original menu button and
/// menu"), and the menu panel's size.
@MainActor
enum HUDMargins {
    static let width: CGFloat = 178
    static let radius: CGFloat = 18
    /// From the sides (inside the safe area) and the top: the HUD's own 8 points.
    static let side: CGFloat = 8

    /// From the bottom: the menu button's gap (a phone on its side keeps it in the home indicator's
    /// strip, the safe area ignored there; upright, over it).
    static func bottom(onItsSide: Bool) -> CGFloat { onItsSide ? 8 : 14 }
    static func bottomEdge(onItsSide: Bool) -> SwiftUI.Edge.Set { onItsSide ? .bottom : [] }
}

/// Three white lines.
private struct MenuGlyph: View {
    var body: some View {
        // A little smaller than it was (22 wide, 3.5 thick), to sit with the icons beside it.
        VStack(spacing: 3) {
            line
            line
            line
        }
        .frame(width: 24, height: 24)
    }

    private var line: some View {
        Capsule()
            .fill(.white)
            .frame(width: 18, height: 3)
            .shadow(color: HUDStyle.frameDark, radius: 0, x: 1, y: 1)
    }
}

/// A round minimap around the hero, framed like the HUD's buttons (playtesting 2026-10-25: round, no
/// title bar, its music and hide buttons gone; the music is in Settings; its compass moved, bigger, to
/// the map's window, `MapCompass`). Tap for the full map, where the land's name and your coordinates are.
private struct MinimapWindow: View {
    /// The land's map and what's round it (`WorldScene.minimapPicture`).
    let picture: WorldScene.MinimapPicture
    let cell: GridPoint
    let dots: [GameSession.MinimapDot]
    let marks: [GameSession.MinimapMark]
    /// The light over the land (`GameSession.skyTint`): its map darkens with it at dusk and night;
    /// the dots and icons over it keep their colours, to read.
    var tint = GameSession.SkyTint.day
    let onOpen: () -> Void

    /// The map's round, just under the carved ring's inner edge (its window 0.8 of it: 114 points).
    private let size: CGFloat = 118
    /// The carved ring round it (`WoodMinimapRing`), and the picture it's drawn on, its pendant and all.
    private let ring: CGFloat = 143
    private var ringCanvas: CGFloat { ring * 1280 / 1080 }
    private let zoom: CGFloat = 5
    /// The rotated map layer must be big enough to cover the window's corners.
    private let layer: CGFloat = 420

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.12, blue: 0.22)
                .colorMultiply(Color(red: tint.r, green: tint.g, blue: tint.b))
            // Turned and squashed like the world, so "up" on the minimap is "up" on screen.
            // The map rides in an overlay: an image bigger than the layer (maps over 84 tiles
            // wide) must not resize or re-centre it, or the hero's cell drifts off the marker.
            Color.clear
                .frame(width: layer, height: layer)
                .overlay(alignment: .topLeading) {
                    // A soft painted map (`MapArt`), smoothed as it's enlarged; a cave's, a pixel a cell, kept crisp.
                    Image(uiImage: picture.image)
                        .interpolation(picture.image.size.width > CGFloat(picture.columns) * 1.5 ? .medium : .none)
                        .resizable()
                        .frame(width: CGFloat(picture.columns) * zoom, height: CGFloat(picture.rows) * zoom)
                        .colorMultiply(Color(red: tint.r, green: tint.g, blue: tint.b))
                        .offset(
                            x: layer / 2 - (CGFloat(cell.col - picture.origin.col) + 0.5) * zoom,
                            y: layer / 2 - (CGFloat(picture.rows - 1 - (cell.row - picture.origin.row)) + 0.5) * zoom
                        )
                }
                .rotationEffect(.degrees(-45))
                .scaleEffect(x: 1, y: 0.5)
            // Everyone else, round dots on top of the turned map (drawn in it, they'd be
            // squashed flat): the folk who live here smaller.
            ForEach(Array(dots.enumerated()), id: \.offset) { _, dot in
                let size: CGFloat = dot.kind == .folk ? 4 : 5
                Circle()
                    .fill(color(of: dot.kind))
                    .frame(width: size, height: size)
                    .overlay(Circle().stroke(HUDStyle.ink, lineWidth: 1))
                    .offset(offset(of: dot.cell))
            }
            // Who does what, as icons over them.
            ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in
                MinimapIcon(kind: mark.kind, art: mark.art)
                    .offset(offset(of: mark.cell))
            }
            Circle()
                .fill(HUDStyle.gold)
                .frame(width: 8, height: 8)
                .overlay(Circle().stroke(HUDStyle.ink, lineWidth: 1.5))
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay {
            Image("WoodMinimapRing")
                .resizable()
                .frame(width: ringCanvas, height: ringCanvas)
                .allowsHitTesting(false)
        }
        .frame(width: ring, height: ring)
        .shadow(color: .black.opacity(0.35), radius: 3, x: 0, y: 2)
        // Which way north lies as you see the land (playtesting 2026-11-01): up and to the left, as
        // the map under it is turned. Top right (playtesting 2026-11-01), over the minimap's rim.
        .overlay(alignment: .topTrailing) {
            // Inside the minimap's square, so it keeps the HUD's margin from the screen's edge.
            WoodCompass(size: 42)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .contentShape(Circle())
        .onTapGesture(perform: onOpen)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Open map"))
        .accessibilityAddTraits(.isButton)
    }

    /// Where a cell lands in the window, from its centre (the hero): its distance on the map layer,
    /// turned 45° and squashed in half like the layer itself.
    private func offset(of other: GridPoint) -> CGSize {
        let x = CGFloat(other.col - cell.col) * zoom
        let y = CGFloat(cell.row - other.row) * zoom
        let half = CGFloat(0.5).squareRoot()
        return CGSize(width: (x + y) * half, height: (y - x) * half * 0.5)
    }

    /// Party friends green, other friends white, red-named adventurers red, the folk who live here
    /// yellow (as RuneScape's people are), everyone else the blue of their names.
    private func color(of kind: GameSession.MinimapDot.Kind) -> Color {
        switch kind {
        case .party: HUDStyle.green
        case .friend: .white
        case .hostile: Color(uiColor: Crowd.hostileColor)
        case .adventurer: Color(uiColor: Crowd.adventurerColor)
        case .folk: Color(red: 1, green: 0.88, blue: 0.3)
        }
    }
}

/// The minimap's carved compass (`WoodCompass`, `WoodNeedle`): the needle's red half points north as the
/// turned, squashed map under it lies (as `MapCompass`'s isometric needle does).
private struct WoodCompass: View {
    let size: CGFloat

    var body: some View {
        let canvas = size * 1280 / 1080
        ZStack {
            Image("WoodCompass").resizable().frame(width: canvas, height: canvas)
            Image("WoodNeedle").resizable().frame(width: canvas, height: canvas)
                .rotationEffect(.degrees(atan2(-1.0, 0.5) * 180 / Double.pi))
        }
        .frame(width: size, height: size)
    }
}

/// Map artwork is authored in points. One source pixel spans one point on every display scale.
struct MapPOIArt: View {
    let key: String

    init(_ key: String) {
        self.key = key
    }

    var body: some View {
        if let image = ArtLibrary.shared.artImage("map_poi_" + key)?.cgImage {
            Image(decorative: image, scale: 1)
                .interpolation(.none)
                .fixedSize()
        }
    }
}

/// A point of interest as a pin (the user, 2026-12-02, after a cosy town map: "for the point of interest have these
/// pin styles", the ring dark brown): a dark-wood ring round a disc in the kind's colour, its picture in it, and a
/// point under it whose tip is on the spot (`MapPin`). On the world map (`compact: false`) a person's pin shows their
/// face (`art`, their portrait, cut round), a quest's "!" or "?" over its corner; on the minimap and the cave map,
/// small, the place's own icon. `pointed: false`, its round head alone (the map filter's rows). Drawn smooth, not as
/// pixel art, a little bigger than before, and a face framed on its head and shoulders over a cream backing (the user,
/// 2026-12-03: "The pins shouldn't be pixel art, they should also be a bit bigger and the NPC should be better masked").
struct MinimapIcon: View {
    let kind: GameSession.MinimapMark.Kind
    var compact = true
    /// Whose it is (their NPC art), for their face on the pin.
    var art: String? = nil
    var pointed = true

    var body: some View {
        let face = compact ? nil : art.flatMap { MapPin.face($0) }
        MapPin(kind: kind, icon: key, compact: compact, pointed: pointed, face: face)
            .overlay(alignment: .topTrailing) {
                // A face doesn't say "!" or "?": the quest's own little mark over the pin's corner.
                if face != nil, let flag {
                    MapPOIArt(flag)
                        .offset(x: 5, y: -4)
                }
            }
            // Its point's tip on the spot it marks.
            .offset(y: pointed ? -MapPin.height(compact: compact, pointed: true) / 2 : 0)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: kind == .questNew ? "!" : "?"))
            .accessibilityHidden(kind != .questNew && kind != .questReady)
    }

    private var flag: String? {
        switch kind {
        case .questNew: "quest_new_small"
        case .questReady: "quest_ready_small"
        default: nil
        }
    }

    private var key: String {
        switch kind {
        case .quest: "quest"
        case .questNew: "quest_new"
        case .questReady: "quest_ready"
        case .healer: "healer"
        case .shop: "shop"
        case .smith: "smith"
        case .weaver: "weaver"
        case .barber: "barber"
        case .bank: "bank"
        case .guild: "guild"
        case .chest: "chest"
        case .stairsDown: "stairs_down"
        case .stairsUp: "stairs_up"
        case .waystone: "waystone"
        case .lost: "lost"
        }
    }
}

/// The map's pin, drawn in vectors: a dark-wood ring lit from the top left, a thin dark line inside it, the disc in
/// its kind's colour with a soft shine, and a point under it, with a soft shadow; a face or the place's icon on the disc.
struct MapPin: View {
    let kind: GameSession.MinimapMark.Kind
    let icon: String
    let compact: Bool
    let pointed: Bool
    let face: UIImage?

    /// The head's width: 22 points on the minimap, 38 on the world map (18 and 28 before, 2026-12-03).
    static func size(compact: Bool) -> CGFloat { compact ? 22 : 38 }
    static func point(compact: Bool) -> CGFloat { compact ? 6 : 9 }
    static func height(compact: Bool, pointed: Bool) -> CGFloat {
        size(compact: compact) + (pointed ? point(compact: compact) - 2 : 0)
    }

    private static let outline = Color(red: 0x42 / 255, green: 0x28 / 255, blue: 0x1A / 255)
    private static let woodLit = Color(red: 0x9A / 255, green: 0x6C / 255, blue: 0x42 / 255)
    private static let wood = Color(red: 0x6E / 255, green: 0x46 / 255, blue: 0x28 / 255)
    private static let woodShade = Color(red: 0x4A / 255, green: 0x2E / 255, blue: 0x1A / 255)
    private static let backing = Color(red: 0xF6 / 255, green: 0xE6 / 255, blue: 0xBE / 255)

    /// The disc's colour for each kind of place.
    private static func disc(_ kind: GameSession.MinimapMark.Kind) -> Color {
        let hex: Int = switch kind {
        case .quest, .questNew, .questReady: 0xF6C85A
        case .healer: 0xE8788C
        case .shop: 0x78C478
        case .smith: 0xECA046
        case .weaver: 0xD296D2
        case .barber: 0x78B4E6
        case .bank: 0xF0D26E
        case .guild: 0xAA8CDC
        case .chest: 0xC48C5A
        case .stairsDown, .stairsUp: 0x9696AA
        case .waystone: 0x78BEEB
        case .lost: 0xE26050
        }
        return Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                     blue: Double(hex & 0xFF) / 255)
    }

    private static var faces: [String: UIImage] = [:]

    /// Their portrait's head and shoulders, a square from (16, 14) 96 across of its 128 × 160 (the face in the middle,
    /// the hair round it; the old crop, 100 across from the top, cut many a chin), worked out once.
    static func face(_ art: String) -> UIImage? {
        if let known = faces[art] { return known }
        guard let portrait = ArtLibrary.shared.npcConversationPortrait(art)?.cgImage else { return nil }
        let unit = Double(portrait.width) / 128
        let box = CGRect(x: 16 * unit, y: 14 * unit, width: 96 * unit, height: 96 * unit).integral
        guard let crop = portrait.cropping(to: box) else { return nil }
        let image = UIImage(cgImage: crop)
        faces[art] = image
        return image
    }

    var body: some View {
        let size = Self.size(compact: compact)
        let ring: CGFloat = compact ? 2.5 : 4
        let point = Self.point(compact: compact)
        let fill = Self.disc(kind)
        ZStack(alignment: .top) {
            if pointed {
                PinPoint()
                    .fill(LinearGradient(colors: [Self.wood, Self.woodShade], startPoint: .leading, endPoint: .trailing))
                    .overlay(PinPoint().stroke(Self.outline, lineWidth: 1))
                    .frame(width: size * 0.42, height: point + 2)
                    .offset(y: size - 4)
            }
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Self.woodLit, Self.wood, Self.woodShade],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                Circle().strokeBorder(Self.outline, lineWidth: 1)
                Group {
                    if let face {
                        Image(uiImage: face)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFill()
                            .background(Self.backing)
                    } else {
                        ZStack {
                            Circle().fill(fill)
                            Circle().fill(LinearGradient(colors: [.white.opacity(0.35), .clear],
                                                         startPoint: .top, endPoint: .center))
                            MapPOIIcon(key: icon + (compact ? "_small" : ""), side: (size - 2 * ring) * 0.72)
                        }
                    }
                }
                .frame(width: size - 2 * ring, height: size - 2 * ring)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(Self.outline.opacity(0.85), lineWidth: 1))
            }
            .frame(width: size, height: size)
        }
        .frame(width: size, height: Self.height(compact: compact, pointed: pointed), alignment: .top)
        .shadow(color: .black.opacity(0.35), radius: 1.5, y: 1)
    }
}

/// A place's map icon in a pin, scaled to `side` (smoothed: the pin isn't pixel art).
private struct MapPOIIcon: View {
    let key: String
    let side: CGFloat

    var body: some View {
        if let image = ArtLibrary.shared.artImage("map_poi_" + key) {
            Image(uiImage: image)
                .resizable()
                .interpolation(.medium)
                .scaledToFit()
                .frame(width: side, height: side)
        }
    }
}

/// The pin's point: a rounded wedge narrowing to its tip.
nonisolated private struct PinPoint: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.maxY),
                          control: CGPoint(x: rect.maxX - rect.width * 0.2, y: rect.minY + rect.height * 0.55))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY),
                          control: CGPoint(x: rect.minX + rect.width * 0.2, y: rect.minY + rect.height * 0.55))
        path.closeSubpath()
        return path
    }
}

/// Flashes briefly whenever the game autosaves: a toast like the rest (`ToastLabel`), top centre
/// (playtesting 2026-10-24: a green pill under the minimap).
private struct SavedBadge: View {
    let lastSaved: Date?
    @State private var visible = false

    var body: some View {
        ToastLabel(text: L("Saved"))
            .opacity(visible ? 1 : 0)
            .allowsHitTesting(false)
            .onChange(of: lastSaved) {
                withAnimation(.easeOut(duration: 0.2)) { visible = true }
                Task {
                    try? await Task.sleep(for: .seconds(1.6))
                    withAnimation(.easeIn(duration: 0.4)) { visible = false }
                }
            }
            .accessibilityHidden(true)
    }
}

private extension View {
    /// Fades a control out, and stops it taking taps, while a conversation or window covers the map.
    func stepsAside(_ hidden: Bool) -> some View {
        opacity(hidden ? 0 : 1)
            .allowsHitTesting(!hidden)
            .animation(.easeOut(duration: 0.2), value: hidden)
    }
}

struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon.font(.system(size: 8))
            configuration.title
        }
    }
}

/// An inset portrait cropped from the character's in-game sprite.
struct AvatarImage: View {
    let image: UIImage
    let size: CGFloat
    let inset: CGFloat
    /// Smooth art (the cartoon hero) scaled smoothly, pixel art kept crisp.
    var smooth = false

    var body: some View {
        let innerSize = max(0, size - 2 * inset)
        Image(uiImage: image)
            .interpolation(smooth ? .high : .none)
            .resizable()
            .scaledToFit()
            .frame(width: innerSize, height: innerSize)
            .frame(width: size, height: size)
    }
}
