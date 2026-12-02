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
                            Circle()
                                .fill(HUDStyle.gold)
                                .padding(3)
                                .background { Circle().fill(HUDStyle.ink) }
                                .frame(width: 16, height: 16)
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
                HeroPlateRow(face: ArtLibrary.shared.heroPortrait(hero), level: hero.level, name: hero.name,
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
        // The plate's pixels to points (its drawing is 376 tall, from row 452, its caps fixed).
        let k: CGFloat = Self.plateHeight / 376
        let grooveX: CGFloat = Self.plateX + 386 * k
        let grooveWidth: CGFloat = Self.plateX + plateWidth - 138 * k - grooveX
        let nameX: CGFloat = grooveX + GrooveBar.labelInset
        let nameWidth: CGFloat = grooveWidth - 2 * GrooveBar.labelInset
        let grooveHeight: CGFloat = 53 * k
        let hpY: CGFloat = plateY + 109 * k
        let nameHeight: CGFloat = 16
        let nameY: CGFloat = hpY - nameHeight - 1
        let mpY: CGFloat = plateY + 190 * k
        let xpY: CGFloat = plateY + 269 * k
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
        let detailText = Text(verbatim: detail).foregroundStyle(HUDStyle.cream)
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
            GameRoundTile(tint: RoundTile.commandTint, size: Self.button) {
                GameControlArt(icon: .more, size: Self.button * RoundTile.inner)
            }
                .brightness(open ? RoundTile.pressedDarken : 0)
                .overlay(alignment: .topTrailing) {
                    if !open, items.contains(where: badge) {
                        Image("WoodNoticeDot").resizable().frame(width: 14, height: 14)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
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
                .overlay { Image(decorative: "WoodMinimapSage").resizable() }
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
/// pin styles", the ring dark brown): a carved dark-wood ring round a disc in the kind's colour, its picture in it, and
/// a point under it whose tip is on the spot (`MapPinArt`). On the world map (`compact: false`) a person's pin shows
/// their face (`art`, their portrait), a quest's "!" or "?" over its corner; on the minimap and the cave map, small,
/// the place's own icon. `pointed: false`, its round head alone (the map filter's rows).
struct MinimapIcon: View {
    let kind: GameSession.MinimapMark.Kind
    var compact = true
    /// Whose it is (their NPC art), for their face on the pin.
    var art: String? = nil
    var pointed = true

    var body: some View {
        let pin = MapPinArt.pin(kind: kind, icon: key, art: compact ? nil : art, compact: compact, pointed: pointed)
        Image(decorative: pin.image, scale: 1)
            .interpolation(.none)
            .fixedSize()
            .overlay(alignment: .topTrailing) {
                // A face doesn't say "!" or "?": the quest's own little mark over the pin's corner.
                if pin.face, let flag {
                    MapPOIArt(flag)
                        .offset(x: 5, y: -4)
                }
            }
            // Its point's tip on the spot it marks.
            .offset(y: pointed ? -CGFloat(pin.image.height) / 2 : 0)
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

/// The map's pins drawn as pixel art, a pixel a point as the map's icons are (`MapPOIArt`), each worked out once:
/// an outline of deep brown, the ring's carved wood lit from the top left and shaded to the bottom right, a dark
/// line inside it, the disc in its kind's colour (lit on its upper left half), and the point under it.
enum MapPinArt {
    struct Pin {
        let image: CGImage
        /// Whether it shows a face, not an icon.
        let face: Bool
    }

    private static var made: [String: Pin] = [:]

    private static let outline = PixelColor(0x42281A)
    private static let wood = PixelColor(0x6E4628)
    private static let woodLit = PixelColor(0x96683F)
    private static let woodShade = PixelColor(0x56361E)
    private static let inner = PixelColor(0x2E1C12)

    /// The disc's colour for each kind of place.
    private static func disc(_ kind: GameSession.MinimapMark.Kind) -> PixelColor {
        switch kind {
        case .quest, .questNew, .questReady: PixelColor(0xF6C85A)
        case .healer: PixelColor(0xE8788C)
        case .shop: PixelColor(0x78C478)
        case .smith: PixelColor(0xECA046)
        case .weaver: PixelColor(0xD296D2)
        case .barber: PixelColor(0x78B4E6)
        case .bank: PixelColor(0xF0D26E)
        case .guild: PixelColor(0xAA8CDC)
        case .chest: PixelColor(0xC48C5A)
        case .stairsDown, .stairsUp: PixelColor(0x9696AA)
        case .waystone: PixelColor(0x78BEEB)
        case .lost: PixelColor(0xE26050)
        }
    }

    static func pin(kind: GameSession.MinimapMark.Kind, icon: String, art: String?, compact: Bool, pointed: Bool) -> Pin {
        let key = "\(icon)|\(art ?? "")|\(compact)|\(pointed)"
        if let known = made[key] { return known }
        // Across, the ring's width, and the point's height, in pixels: the disc 12 across on the minimap (its icons'
        // size), 20 on the world map.
        let size = compact ? 18 : 28, ring = compact ? 1 : 2, point = pointed ? (compact ? 5 : 7) : 0
        let width = size, height = size + point
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        func put(_ x: Int, _ y: Int, _ color: PixelColor) {
            guard x >= 0, y >= 0, x < width, y < height else { return }
            let index = (y * width + x) * 4
            pixels[index] = color.r
            pixels[index + 1] = color.g
            pixels[index + 2] = color.b
            pixels[index + 3] = 255
        }
        let centre = Double(size - 1) / 2, radius = Double(size) / 2
        // The point, under the ring: narrowing to a pixel at its tip.
        if point > 0 {
            let top = size - 3, widest = size / 4
            for y in top..<height {
                let step = y - top, span = height - top
                let half = Int((Double(widest) * Double(span - step) / Double(span)).rounded())
                for dx in -half...half {
                    let x = Int(centre.rounded()) + dx - (size % 2 == 0 && dx > 0 ? 1 : 0)
                    put(x, y, abs(dx) == half || y == height - 1 ? outline : (dx < 0 ? woodLit : wood))
                }
            }
        }
        // The ring and the disc.
        var inside: [(x: Int, y: Int)] = []
        let fill = disc(kind)
        for y in 0..<size {
            for x in 0..<size {
                let dx = Double(x) - centre, dy = Double(y) - centre
                let depth = radius - (dx * dx + dy * dy).squareRoot()
                guard depth > 0 else { continue }
                let toward = (dx + dy) / radius
                if depth < 1 {
                    put(x, y, outline)
                } else if depth < Double(1 + ring) {
                    put(x, y, toward < -0.45 ? woodLit : toward > 0.45 ? woodShade : wood)
                } else if depth < Double(2 + ring) {
                    put(x, y, inner)
                } else {
                    put(x, y, toward < 0 ? fill.shaded(1.12) : fill)
                    inside.append((x, y))
                }
            }
        }
        // What's in it: their face, else the place's icon, laid on the disc only.
        let discSize = size - 2 * (2 + ring)
        var face = false
        if let art, let portrait = ArtLibrary.shared.npcConversationPortrait(art)?.cgImage,
           let crop = portrait.cropping(to: CGRect(x: portrait.width * 14 / 128, y: portrait.height * 6 / 160,
                                                   width: portrait.width * 100 / 128, height: portrait.width * 100 / 128)),
           let shrunk = shrink(crop, to: discSize) {
            face = true
            let offset = 2 + ring
            let inDisc = Set(inside.map { $0.y * width + $0.x })
            for y in 0..<discSize {
                for x in 0..<discSize {
                    let source = (y * discSize + x) * 4
                    guard shrunk[source + 3] > 128, inDisc.contains((y + offset) * width + x + offset) else { continue }
                    let alpha = Double(shrunk[source + 3]) / 255
                    put(x + offset, y + offset, PixelColor(r: UInt8(min(255, Double(shrunk[source]) / alpha)),
                                                           g: UInt8(min(255, Double(shrunk[source + 1]) / alpha)),
                                                           b: UInt8(min(255, Double(shrunk[source + 2]) / alpha))))
                }
            }
        } else if let picture = ArtLibrary.shared.artImage("map_poi_" + icon + (compact ? "_small" : ""))?.cgImage,
                  let iconPixels = PixelImage.pixels(of: picture, width: picture.width, height: picture.height) {
            let left = (size - picture.width) / 2, top = (size - picture.height) / 2
            let inDisc = Set(inside.map { $0.y * width + $0.x })
            for y in 0..<picture.height {
                for x in 0..<picture.width {
                    let source = (y * picture.width + x) * 4
                    let alpha = iconPixels[source + 3]
                    guard alpha > 128, inDisc.contains((y + top) * width + x + left) else { continue }
                    let a = Double(alpha) / 255
                    put(x + left, y + top, PixelColor(r: UInt8(min(255, Double(iconPixels[source]) / a)),
                                                      g: UInt8(min(255, Double(iconPixels[source + 1]) / a)),
                                                      b: UInt8(min(255, Double(iconPixels[source + 2]) / a))))
                }
            }
        }
        let drawn = PixelImage.make(pixels, width: width, height: height) ?? ArtLibrary.shared.artImage("map_poi_" + icon)?.cgImage
        guard let image = drawn else {
            // Never without a picture: a pixel, clear.
            let blank = PixelImage.make([0, 0, 0, 0], width: 1, height: 1)!
            return Pin(image: blank, face: false)
        }
        let pin = Pin(image: image, face: face)
        made[key] = pin
        return pin
    }

    /// `image` shrunk to `side` pixels square, smoothly (its pixels' colours averaged), as premultiplied RGBA.
    private static func shrink(_ image: CGImage, to side: Int) -> [UInt8]? {
        guard side > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        let drawn: Bool = bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        return drawn ? bytes : nil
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

    var body: some View {
        let innerSize = max(0, size - 2 * inset)
        Image(uiImage: image)
            .interpolation(.none)
            .resizable()
            .scaledToFit()
            .frame(width: innerSize, height: innerSize)
            .frame(width: size, height: size)
    }
}
