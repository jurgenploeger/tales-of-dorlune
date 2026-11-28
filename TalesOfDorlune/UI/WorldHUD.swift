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
                    HStack(spacing: 8) {
                        Button {
                            menuOpen = false
                            coordinator.open(.menu(.bag))
                        } label: {
                            GoldPill(amount: session.data.gold, size: 13, short: true)
                                .frame(minHeight: 30)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        GameTimePill(session: session, size: 13)
                            .frame(minHeight: 30)
                            .allowsHitTesting(false)
                    }
                    // The party you've joined: whose it is, and a way out of it.
                    if let joined = session.joinedParty, let leader = joined.leader {
                        JoinedPartyPlate(leader: leader, count: joined.members.count) { coordinator.leaveJoinedParty() }
                    }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { facesHeight = $0 }
                // What just happened, top centre under the panels on both sides (walking into a land
                // too: its toast, no banner of its own; playtesting 2026-10-24).
                // The autosave's "Saved" under them, in the same style.
                VStack(spacing: 4) {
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

            JoystickView(input: coordinator.input)
                .coachTarget(.joystick)
                .stepsAside(controlsHidden || following)
                // As far in from the edge as every other control (the HUD's own 8 points; playtesting
                // 2026-10-17: it sat twice as far in as the toolbar opposite).
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .padding(.bottom, bottomGap.joystick)
                .ignoresSafeArea(.container, edges: bottomEdge)

            VStack(alignment: .trailing, spacing: 10) {
                if let id = session.nearbyNPC, let npc = Content.shared.npc(id) {
                    Button {
                        coordinator.talkToNearby()
                    } label: {
                        if npc.role == .chest {
                            Label(L("Open {name}", ["name": npc.name]), icon: .gift)
                        } else if npc.role == .waystone {
                            Label(L("Touch the waystone"), icon: .sparkles)
                        } else if npc.role == .stairs {
                            if Content.shared.leadsDown(npc) {
                                Label(L("Go down"), icon: .arrowDown)
                            } else {
                                Label(L("Go up"), icon: .arrowUp)
                            }
                        } else {
                            Label(L("Talk to {name}", ["name": npc.name]), icon: .talk)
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
                        Label(L("Pick up your things"), icon: .backpack)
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
                        Label(L("Trade with {name}", ["name": bid.buyer.name]), icon: .coins)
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
                    FLIconButton(icon: .talk, label: L("Chat"), size: 56, badge: session.unreadChat > 0) {
                        menuOpen = false
                        coordinator.open(.chat)
                    }
                    .coachTarget(.chat)
                    .stepsAside(controlsHidden)
                    // The Bag a tap away beside Chat (playtesting 2026-10-26: "Put an inventory button
                    // on the left of chat, so it's easier accessable"; 2026-10-30: right of it, by the
                    // menu): its window opens as from the menu.
                    FLIconButton(icon: MenuTab.bag.icon, label: MenuTab.bag.menuTitle, size: 56, badge: badge(for: .bag)) {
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
                HeroPlateRow(face: ArtLibrary.shared.face(GameSession.heroArt), level: hero.level, name: hero.name,
                             detail: session.heroClass.name,
                             hp: (hero.hp, stats.hp), mp: (hero.mp, stats.mp),
                             exp: (hero.exp, hero.level >= GameSession.levelCap ? GameSession.masteryBar : GameSession.expToNext(level: hero.level)),
                             glowing: session.canChooseClass || session.canSpendSkillPoint || session.hasNewSkills)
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
                    HStack(spacing: 4) {
                        Button { onInspect(.adventurer(friend)) } label: {
                            // With the fold arrow beside it (4 apart, 28 wide), together as wide as the rest.
                            PortraitRow(face: ArtLibrary.shared.face(session.artID(for: friend)), level: friend.level, name: friend.name,
                                        detail: away == nil ? session.content.classDef(friend.classID).name : L("Waiting"), size: 30,
                                        width: TopLeft.width - (crowded && friend.id == friends.last?.id ? 32 : 0)) {
                                EmptyView()
                            }
                            .saturation(away == nil ? 1 : 0)
                            .opacity(away == nil ? 1 : 0.75)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(statsLabel)
                        // Held down: send them on their way (also on their card, `ProfileWindow`).
                        .contextMenu {
                            Button(role: .destructive) { session.leaveParty(friend.id) } label: {
                                Label(L("Remove from party"), systemImage: "person.badge.minus")
                            }
                        }
                        .accessibilityAction(named: L("Remove from party")) { session.leaveParty(friend.id) }
                        if crowded && friend.id == friends.last?.id {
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

    private static let plateX: CGFloat = 40
    private static let plateHeight: CGFloat = 60

    var body: some View {
        let plateWidth: CGFloat = TopLeft.width - Self.plateX
        let plateY: CGFloat = (HeroRing.side - Self.plateHeight) / 2
        // The plate's pixels to points (its drawing is 376 tall, from row 452, its caps fixed).
        let k: CGFloat = Self.plateHeight / 376
        let grooveX: CGFloat = Self.plateX + 386 * k
        let grooveWidth: CGFloat = Self.plateX + plateWidth - 138 * k - grooveX
        let nameX: CGFloat = Self.plateX + 404 * k
        let nameWidth: CGFloat = Self.plateX + plateWidth - 169 * k - nameX
        let grooveHeight: CGFloat = 53 * k
        let nameY: CGFloat = plateY + 65 * k - 6
        let hpY: CGFloat = plateY + 109 * k
        let mpY: CGFloat = plateY + 190 * k
        let xpY: CGFloat = plateY + 269 * k
        ZStack(alignment: .topLeading) {
            WoodThreeSlice.heroPlate
                .frame(width: plateWidth, height: Self.plateHeight)
                .offset(x: Self.plateX, y: plateY)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(name).font(HUDStyle.font(10)).foregroundStyle(HUDStyle.woodText)
                Text(detail).font(HUDStyle.font(8)).foregroundStyle(HUDStyle.woodText.opacity(0.75))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: nameWidth, height: 12, alignment: .leading)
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
}

/// A bar in one of the hero plate's grooves: its tag at the left and the figures at the right, inside it.
private struct GrooveBar: View {
    let tag: String
    let value: Int
    let maximum: Int
    let color: Color
    var showsNumbers = true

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
                .padding(.horizontal, 4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tag)
        .accessibilityValue("\(value) / \(maximum)")
    }
}

/// Your face in the carved ring (`WoodPortraitRing`, its window 779 of the ring's 1041 pixels), the
/// whole ring inside `side` square (its drawing, socket and all, is 1122 by 1083), and your level on a
/// badge over the socket carved at its lower left, growing with its digits.
private struct HeroRing: View {
    let face: UIImage
    let level: Int
    let glowing: Bool
    @State private var pulse = false

    static let side: CGFloat = 72

    var body: some View {
        let k: CGFloat = Self.side / 1122
        let canvas: CGFloat = 1280 * k
        // The ring's middle (the canvas's) from the middle of its drawing's box, which sits in the square's.
        let centre = CGSize(width: 40.5 * k, height: -17.5 * k)
        let window: CGFloat = 779 * k
        // The socket's middle, (184, 1053) on the canvas, in the square, and the badge's offset from its
        // bottom-left corner (the badge 17 by 15 at least, centred on it, never past the square's left).
        let socketX: CGFloat = (184 - 640) * k + centre.width + Self.side / 2
        let socketY: CGFloat = (1053 - 640) * k + centre.height + Self.side / 2
        let badgeX: CGFloat = max(0, socketX - 8.5)
        let badgeY: CGFloat = socketY + 7.5 - Self.side
        let badgeFill = Color.adaptive(light: Color(red: 0.97, green: 0.9, blue: 0.76), dark: Color(red: 0.2, green: 0.13, blue: 0.09))
        ZStack {
            Image(uiImage: face)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .padding(window * 0.06)
                .frame(width: window, height: window)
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
                .background(Capsule().fill(badgeFill))
                .overlay(Capsule().strokeBorder(HUDStyle.ink.opacity(0.8), lineWidth: 1.2))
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
            .background(HUDStyle.panel(shape: HUDStyle.hudPanelShape))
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

/// One face in the top-left: a round portrait with a level chip, then a name and bars on a panel,
/// the portrait as tall as the panel (2026-10-26: "the same height as the block on the right").
private struct PortraitRow<Bars: View>: View {
    let face: UIImage
    let level: Int
    let name: String
    var detail: String? = nil
    /// The portrait's least size: it grows to the panel's height (`PortraitBeside`).
    let size: CGFloat
    var glowing = false
    /// The whole row's width, portrait and panel.
    var width: CGFloat = TopLeft.width
    @ViewBuilder let bars: () -> Bars

    /// A row with no bars, only a name (a friend's).
    private static var nameOnly: Bool { Bars.self == EmptyView.self }

    var body: some View {
        // Top-aligned: the panel's top edge lines up with the portrait's, and so with the
        // minimap's across the screen.
        // A little air between the face and the panel (playtesting 2026-10-26).
        PortraitBeside(width: width, least: size, spacing: 9) {
            GeometryReader { proxy in
                let side = min(proxy.size.width, proxy.size.height)
                // A friend's face inside the party frame's carved ring.
                Portrait(face: face, level: level, size: Self.nameOnly ? side * 0.76 : side, glowing: glowing)
                    .frame(width: side, height: side)
            }
            VStack(alignment: .leading, spacing: 2) {
                // Names and words in the game's rounded letters; only numbers are monospaced
                // (2026-10-26).
                HStack(spacing: 4) {
                    Text(name).font(HUDStyle.font(size > 40 ? 11 : 10)).foregroundStyle(HUDStyle.nameYellow).lineLimit(1)
                    if let detail {
                        Text(detail).font(HUDStyle.font(9)).foregroundStyle(HUDStyle.dim).lineLimit(1)
                    }
                }
                .shadow(color: .black, radius: 0, x: 1, y: 1)
                // The name up at the top and the bars right under it (playtesting 2026-10-26: the
                // name sat low, room above it; pushed apart, the gap between them was too big). A
                // friend's row, a name alone, keeps it in the middle.
                bars()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: Self.nameOnly ? .leading : .topLeading)
            .padding(.horizontal, 7)
            // Your name a little down from the panel's top edge (playtesting 2026-10-30: it sat
            // against it); a friend's, a name alone, is in the middle anyway.
            .padding(.top, Self.nameOnly ? 2 : 6)
            .padding(.bottom, 5)
            .background { if !Self.nameOnly { HUDStyle.panel(shape: HUDStyle.hudPanelShape) } }
        }
        // A friend's row on the carved party frame (tools/hud_game_art.py), its ring round the face.
        .background { if Self.nameOnly { WoodThreeSlice(name: "WoodPartyFrame", left: 1.0795, right: 0.304) } }
    }
}

/// A portrait beside its panel: the panel as tall as its name and bars, the portrait a square as
/// tall as that (at least `least`), the panel taking the rest of `width`. The panel's height doesn't
/// hang on its width (one line of name, bars of fixed height), so it's measured first.
private struct PortraitBeside: Layout {
    let width: CGFloat
    let least: CGFloat
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: width, height: side(subviews))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let length = side(subviews)
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: length, height: length))
        subviews[1].place(at: CGPoint(x: bounds.minX + length + spacing, y: bounds.minY), anchor: .topLeading,
                          proposal: ProposedViewSize(width: max(0, width - length - spacing), height: length))
    }

    private func side(_ subviews: Subviews) -> CGFloat {
        guard subviews.count == 2 else { return least }
        let panel = subviews[1].sizeThatFits(ProposedViewSize(width: max(0, width - least - spacing), height: nil)).height
        return max(least, panel.rounded(.up))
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
        Image(uiImage: face)
            .interpolation(.none)
            .resizable()
            .scaledToFit()
            .padding(size * 0.08)
            .frame(width: size, height: size)
            .background(Circle().fill(RadialGradient(colors: [HUDStyle.portrait, HUDStyle.portraitRim],
                                                     center: UnitPoint(x: 0.4, y: 0.35), startRadius: 1, endRadius: size * 0.7)))
            .clipShape(Circle())
            .overlay {
                if size > 40 {
                    // Your face in the carved ring (`WoodPortraitRing`, its window 779 of its 1041 pixels),
                    // your level in the socket carved on its lower left.
                    let canvas = size * 1280 / 779
                    Image("WoodPortraitRing")
                        .resizable()
                        .frame(width: canvas, height: canvas)
                        .overlay {
                            Text("\(level)")
                                .font(HUDStyle.mono(11))
                                .foregroundStyle(HUDStyle.ink)
                                .lineLimit(1)
                                .fixedSize()
                                .offset(x: -456.0 / 1280 * canvas, y: 413.0 / 1280 * canvas)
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
                        .foregroundStyle(HUDStyle.gold)
                    Text(quest.title)
                        .font(HUDStyle.font(11))
                        .foregroundStyle(HUDStyle.cream)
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
                            .foregroundStyle(HUDStyle.gold)
                            .fixedSize()
                    }
                } else if let step = session.nextStep(of: quest) {
                    Text(step)
                        .font(HUDStyle.font(10))
                        .foregroundStyle(ready ? HUDStyle.green : HUDStyle.gold)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(width: Self.width, alignment: .leading)
            .frame(minHeight: 34)
            .background(HUDStyle.panel(shape: HUDStyle.hudPanelShape))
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
                .foregroundStyle(HUDStyle.green)
            VStack(alignment: .leading, spacing: 0) {
                Text(L("In {name}'s party", ["name": leader.name]))
                    .font(HUDStyle.font(11))
                    .foregroundStyle(HUDStyle.cream)
                Text(L("{count} of them, and you", ["count": count]))
                    .font(HUDStyle.font(9))
                    .foregroundStyle(HUDStyle.dim)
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
        .background(HUDStyle.panel(shape: HUDStyle.hudPanelShape))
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
        // As wide as the battle's line runs at most: a long one wraps to two.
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

    private static let button: CGFloat = 56
    private static let spring = Animation.spring(response: 0.34, dampingFraction: 0.78)

    var body: some View {
        // The button stays where it is, and the menu opens over it, its foot just above the button
        // (the user, 2026-11-16: "Show this menu above the hamburger menu"): a tap on the button
        // again, or the menu's close button, closes it.
        Button {
            SoundEffects.shared.play(.tap, volume: 0.7)
            open.toggle()
        } label: {
            // The carved menu button (tools/hud_game_art.py); open, pressed in.
            Image(open ? "WoodButtonMenuPressed" : "WoodButtonMenu")
                .resizable()
                .frame(width: Self.button, height: Self.button)
                .overlay(alignment: .topTrailing) {
                    if !open, items.contains(where: badge) {
                        Image("WoodNoticeDot").resizable().frame(width: 14, height: 14)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle())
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
                    Image("WoodNoticeDot").resizable().frame(width: 12, height: 12)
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
    private var ringCanvas: CGFloat { ring * 1280 / 1127 }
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
                    Image(uiImage: picture.image)
                        .interpolation(.none)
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
                MinimapIcon(kind: mark.kind)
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
        let canvas = size * 1280 / 1033
        ZStack {
            Image("WoodCompass").resizable().frame(width: canvas, height: canvas)
            Image("WoodNeedle").resizable().frame(width: canvas, height: canvas)
                .rotationEffect(.degrees(atan2(-1.0, 0.5) * 180 / Double.pi))
        }
        .frame(width: size, height: size)
    }
}

/// One of the minimap's icons for who does what (`GameSession.MinimapMark`), RuneScape-style: a
/// small round in its own colour with a white sign, outlined like the dots. A quest giver shows the
/// "!" or "?" floating over their head in gold, else a book.
struct MinimapIcon: View {
    let kind: GameSession.MinimapMark.Kind
    /// Across, in points: 13 on the minimap, bigger on the world map.
    var size: CGFloat = 13

    var body: some View {
        ZStack {
            Circle().fill(fill)
            sign
        }
        .frame(width: size, height: size)
        .overlay(Circle().stroke(HUDStyle.ink, lineWidth: size > 16 ? 1.5 : 1))
    }

    @ViewBuilder private var sign: some View {
        switch kind {
        case .questNew: mark("!")
        case .questReady: mark("?")
        case .quest: glyph(.star)
        case .healer: glyph(.heart)
        case .shop: glyph(.coins)
        case .smith: glyph(.hammer)
        case .weaver: glyph(.shieldStar)
        case .barber: glyph(.palette)
        // RuneScape's bank: coins on gold.
        case .bank: glyph(.coins)
        case .guild: glyph(.shield)
        case .chest: glyph(.gift)
        case .stairsDown: glyph(.arrowDown)
        case .stairsUp: glyph(.arrowUp)
        case .waystone: glyph(.sparkles)
        // What you lost when you fell: a bag, on red.
        case .lost: glyph(.backpack)
        }
    }

    private func mark(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: 10 * size / 13, weight: .black, design: .rounded))
            .foregroundStyle(HUDStyle.ink)
    }

    private func glyph(_ icon: GameIcon) -> some View {
        IconImage(icon, size: 8 * size / 13).foregroundStyle(.white)
    }

    private var fill: Color {
        switch kind {
        case .questNew, .questReady: HUDStyle.gold
        case .quest: Color(red: 0.3, green: 0.55, blue: 0.95)
        case .healer: Color(red: 0.92, green: 0.32, blue: 0.42)
        case .shop: Color(red: 0.25, green: 0.68, blue: 0.36)
        case .smith: Color(red: 0.5, green: 0.52, blue: 0.6)
        case .weaver: Color(red: 0.78, green: 0.36, blue: 0.62)
        case .barber: Color(red: 0.2, green: 0.62, blue: 0.66)
        case .bank: Color(red: 0.86, green: 0.62, blue: 0.1)
        case .guild: Color(red: 0.58, green: 0.4, blue: 0.86)
        case .chest: Color(red: 0.74, green: 0.47, blue: 0.2)
        case .stairsDown, .stairsUp: Color(red: 0.42, green: 0.42, blue: 0.5)
        // A portal's own bright cyan: in the quest givers' blue it read as one of them (playtesting
        // 2026-10-23).
        case .waystone: Color(red: 0.05, green: 0.8, blue: 0.95)
        case .lost: Color(red: 0.9, green: 0.3, blue: 0.14)
        }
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
