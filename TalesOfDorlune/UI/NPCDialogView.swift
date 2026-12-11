import SwiftUI

/// Talking to someone: the healer, the shop, the quest giver, a guild master or a boss.
struct NPCDialogView: View {
    let npc: NPCDef
    let session: GameSession
    let onClose: () -> Void
    /// Bosses: start the fight.
    var onFight: (NPCDef) -> Void = { _ in }
    /// Bankers: open the bank's window.
    var onBank: (NPCDef) -> Void = { _ in }
    /// A boss that's cornered you (`GameCoordinator.corner`): its story over what it says, and no way
    /// out but the fight.
    var cornered = false
    @State private var reply: String?
    /// A quest just handed in: its reward card covers the dialog until you continue.
    @State private var finished: FinishedQuest?
    /// An item tapped in the shop or at the smith, for a closer look.
    @State private var info: ItemDef? = DebugLaunch.itemInfo
    /// How many of a potion or material to buy or sell, in a window over the shop. Debug
    /// `deal=<item>` (or `sell=<item>`) opens one.
    @State private var deal: ShopDeal? = DebugLaunch.shopDeal.flatMap { wanted in
        Content.shared.item(wanted.item).map { ShopDeal(item: $0, selling: wanted.selling) }
    }
    /// The weaver's or a barber's dyeing, in a window over the dialog (`DyeWindow`).
    @State private var dyeing = DebugLaunch.opensDyeing
    /// What a shop, a smith, the weaver or a barber has for you, open in a window of its own
    /// (`waresWindow`).
    @State private var browsing = DebugLaunch.opensWares
    /// A shop's page: what it sells, or what it buys from you. Debug `sell=<item>` opens on Sell.
    @State private var shopPage: ShopPage = DebugLaunch.shopDeal?.selling == true ? .sell : .buy
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        if npc.role == .guild, let path = GuildPath(rawValue: npc.classId ?? "") {
            GuildWindow(session: session, npc: npc, localPath: path, onClose: onClose)
                .id(npc.id)
        } else {
            conversation
        }
    }

    private var conversation: some View {
        // The screen's safe area, measured outside the dialog (which runs under the notch and the home
        // indicator, and inside reads none): the wares' window keeps to it, as big as a menu window.
        GeometryReader { screen in
        GeometryReader { proxy in
            // Fairyland Online-style: the character stands big in the bottom-right corner, cut off by the
            // edge of the screen, over the window they talk from, which runs the width of the screen
            // (playtesting 2026-10-26: a speech bubble beside them, its tail pointing at them, was
            // narrow). What's in the window keeps clear of them (`speakerRoom`).
            // Big, as Fairyland Online's were (0.9.75: at 42% of the width they stood small by a strip).
            let portrait = min(proxy.size.width * 0.48, proxy.size.height * 0.55, 280)
            let bottom = max(16, proxy.safeAreaInsets.bottom)
            let art = ArtLibrary.shared
            let bust = art.npcConversationPortrait(npc.art)
            let bustHeight = portrait * 0.8
            let room = bust == nil ? portrait * 0.5 : bustHeight * 0.8 - HUDMargins.side + 4
            let rise = bust == nil ? portrait * 0.84 - bottom + 6 : bustHeight - bottom
            ZStack(alignment: .bottomTrailing) {
                Color.black.opacity(cornered ? 0.5 : (parchment ? DebugLaunch.dialogueDim : 0.35))
                    .onTapGesture { if !cornered { onClose() } }

                // Out of sight under the wares' window, so what they said doesn't show through it.
                // One view (a ZStack, not a Group, whose modifiers went to each child), so the close button
                // below is drawn over the character.
                ZStack(alignment: .bottomTrailing) {
                    if parchment {
                        parchmentStack(proxy: proxy, screen: screen, bust: bust, bottom: bottom)
                    } else {
                        // How high they stand over the window's foot: their top, less a little of the
                        // picture's own clear margin, is where what's beside them has to give them room.
                        // As wide as a menu window (`menuWindowMargins`): inside the safe area, 8 points in from
                        // it (the user, 2026-11-25: on a phone on its side it ran into the notch's side).
                        bubble(maxHeight: proxy.size.height * 0.5, speakerRoom: room, speakerRise: rise)
                            .padding(.leading, screen.safeAreaInsets.leading + HUDMargins.side)
                            .padding(.trailing, screen.safeAreaInsets.trailing + HUDMargins.side)
                            .padding(.bottom, bottom)

                        // Standing where the window's corner is, past it to the screen's edge.
                        Image(uiImage: bust ?? art.npcDoll(npc, mapID: session.data.mapID))
                            .interpolation(art.isCartoonSpeaker(npc.art) ? .high : .none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: bust == nil ? portrait : bustHeight * 0.8,
                                   height: bust == nil ? portrait : bustHeight, alignment: .bottom)
                            .offset(x: (bust == nil ? portrait * 0.22 : 0) - screen.safeAreaInsets.trailing,
                                    y: bust == nil ? portrait * 0.16 : 0)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                // In the kit's frame its close button sits inside the window's corner, where the character
                // stands over it: drawn here, over them both, at the window's corner (`SpeechWindowKey`).
                .overlayPreferenceValue(SpeechWindowKey.self) { window in
                    if fairy, !cornered, let window {
                        GeometryReader { space in
                            let corner = space[window]
                            FairyCloseButton(action: onClose)
                                .frame(width: corner.width, height: corner.height, alignment: .topTrailing)
                                .offset(x: corner.minX, y: corner.minY)
                        }
                    }
                }
                // Nor under the dyeing window: the speech window's close button and its Dye gear button
                // showed round it.
                .opacity((browsing && hasWares) || dyeing ? 0 : 1)

                if browsing, hasWares {
                    waresWindow(safeArea: screen.safeAreaInsets)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .modalFade()
                }

                if let finished {
                    QuestCompleteCard(session: session, finished: finished) { self.finished = nil }
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .modalFade()
                }

                if let info {
                    ItemInfoCard(session: session, item: info) { self.info = nil }
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .modalFade()
                }

                if let deal {
                    ItemDealWindow(session: session, item: deal.item, selling: deal.selling,
                                   price: deal.selling ? GameSession.sellPrice(of: deal.item) : deal.item.price,
                                   onDeal: { count in
                                       let said: String? = deal.selling ? ShopPanel.sell(deal.item, count, session: session)
                                                               : ShopPanel.buy(deal.item, count, session: session)
                                       if let said { reply = said }
                                       self.deal = nil
                                   },
                                   onClose: { self.deal = nil })
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .modalFade()
                }

                if dyeing {
                    DyeWindow(session: session) { said in
                        // Closed, the conversation under it closes too; done dyeing, they say so in it.
                        if let said {
                            reply = said
                            dyeing = false
                        } else {
                            onClose()
                        }
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .modalFade()
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .animation(ModalMotion.fade, value: dyeing)
            .animation(ModalMotion.fade, value: browsing)
            .animation(ModalMotion.fade, value: finished?.quest.id)
            .animation(ModalMotion.fade, value: info?.id)
            .animation(ModalMotion.fade, value: deal?.id)
        }
        .ignoresSafeArea()
        }
    }

    /// The window they talk from: what they say and its buttons lined up under their name, all
    /// clear of the `speakerRoom` the character stands in at the right.
    /// The prototype dialogue (the user, 2026-12-01, after Caramel): the character big above a flat parchment
    /// box, overlapping its top edge, a name tab on the box's top-left corner, the world dimmed.
    /// Debug flag `parchment`.
    /// Not in the kit's frame (`FairyFrame`, debug `fairyui`): speech takes its plain variant instead.
    private var parchment: Bool { DebugLaunch.parchmentDialogue && !FairyFrame.enabled }
    /// The speech window in the kit's plain frame (`FairyFrame`).
    private var fairy: Bool { FairyFrame.enabled }
    private static let parchmentColor = Color(red: 0.98, green: 0.94, blue: 0.84)
    /// Every parchment conversation's box this tall (the user, 2026-12-02: "The conversation boxes should always have
    /// the same height"): room for three lines and a row of buttons; only more than that (a quest's offer) grows it.
    private static let parchmentHeight: CGFloat = 150
    /// The speaker's share of the screen's height (30% before Jurgen's 2026-12-09 "a bit bigger"), and how much of
    /// them sinks behind the box's top edge, hiding the waist cut.
    private static let bustShare: CGFloat = 0.34
    /// How far the speaker's lowest opaque row sinks behind the box's top edge (the iOS App Designer, 2026-12-10,
    /// IMG_8348: 8 to 16 points). Measured from the picture's opaque box, not its canvas: a bust whose canvas ran on
    /// clear below its cut (Puss in Boots) stood off the box with a gap when 12% of the canvas sank.
    private static let bustOverlap: CGFloat = 12

    /// The clear rows under a picture's lowest opaque pixel, as a share of its height (cached by `key`: the bust is
    /// read from disk afresh each time, so the image itself is no key).
    @MainActor private static var clearFoot: [String: CGFloat] = [:]
    @MainActor static func clearFootShare(of picture: UIImage, key: String) -> CGFloat {
        if let known = clearFoot[key] { return known }
        var share: CGFloat = 0
        if let image = picture.cgImage, image.width > 0, image.height > 0,
           let pixels = PixelImage.pixels(of: image, width: image.width, height: image.height) {
            let w = image.width, h = image.height
            var lowest = -1
            rows: for y in stride(from: h - 1, through: 0, by: -1) {
                for x in 0..<w where pixels[(y * w + x) * 4 + 3] > 24 { lowest = y; break rows }
            }
            if lowest >= 0 { share = CGFloat(h - 1 - lowest) / CGFloat(h) }
        }
        clearFoot[key] = share
        return share
    }

    private func parchmentStack(proxy: GeometryProxy, screen: GeometryProxy, bust: UIImage?, bottom: CGFloat) -> some View {
        let art = ArtLibrary.shared
        let picture = bust ?? art.npcDoll(npc, mapID: session.data.mapID)
        let pixelsHigh = max(1, (picture.cgImage?.height ?? Int(picture.size.height)))
        let pixelsWide = max(1, (picture.cgImage?.width ?? Int(picture.size.width)))
        // Counted in the screen's own pixels, not whole points (at whole points it fell back to one a pixel), so each
        // art pixel is still a whole number of the screen's, crisp. About 30% of the screen's height (the user,
        // 2026-12-03, between 0.9.281's fifth, "still way too big" before it, and the other session's 38%), the
        // nearest whole number of screen pixels to that, at least a point's worth.
        let deviceScale = max(1, displayScale)
        let devicePixels = max(Int(deviceScale.rounded()), Int((proxy.size.height * Self.bustShare * deviceScale / CGFloat(pixelsHigh)).rounded()))
        // Cartoon art (`isCartoonSpeaker`) is drawn smooth at that height as it is, not in whole pixels.
        let cartoon = art.isCartoonSpeaker(npc.art)
        let perPixel = cartoon ? proxy.size.height * Self.bustShare / CGFloat(pixelsHigh) : CGFloat(devicePixels) / deviceScale
        let height = CGFloat(pixelsHigh) * perPixel, width = CGFloat(pixelsWide) * perPixel
        return VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 0)
                .allowsHitTesting(false)
            // Standing on the box's top edge (the user, 2026-12-02: "left aligned and correctly pinned above the
            // conversation box"), at its left, in line with what's said in it, and turned to face right, into the
            // box, whichever way it was drawn. The name tab stands over its foot (`bubble`).
            Image(uiImage: picture)
                .interpolation(cartoon ? .high : .none)
                .resizable()
                .frame(width: width, height: height)
                .scaleEffect(x: -1, y: 1)
                .padding(.leading, screen.safeAreaInsets.leading + HUDMargins.side + HUDStyle.windowInset)
                // Sunk into the box by its lowest part, so the box (drawn over it) hides where the art is cut off at
                // the waist (Jurgen, 2026-12-09, the banker: "a bit bigger and lower").
                .padding(.bottom, -(height * Self.clearFootShare(of: picture, key: "\(npc.id)|\(bust != nil)|\(picture.size.width)x\(picture.size.height)") + Self.bustOverlap))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            bubble(maxHeight: proxy.size.height * 0.5, speakerRoom: 0, speakerRise: 0)
                .padding(.leading, screen.safeAreaInsets.leading + HUDMargins.side)
                .padding(.trailing, screen.safeAreaInsets.trailing + HUDMargins.side)
                // Over the home indicator and a gap (the user, 2026-12-02), not touching the screen's foot;
                // the picture stands on its top edge, so it rises with it.
                .padding(.bottom, max(bottom, screen.safeAreaInsets.bottom + 8))
                // Over the picture, so the name tab stands in front of its foot.
                .zIndex(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }

    /// The speech window is as tall as what's said, at least this: the speaker stands above it where it's
    /// shorter than them (the iOS App Designer's review of 0.9.323: at twice the speaker's room the Elder's
    /// window stood half empty).
    private static let shortestWindow: CGFloat = 116

    private func bubble(maxHeight: CGFloat, speakerRoom: CGFloat, speakerRise: CGFloat) -> some View {
        let window = RoundedRectangle(cornerRadius: HUDStyle.windowRadius)
        // What they say runs the window's width, and only what would stand beside the character gives
        // them room (the user, 2026-11-16: "The content in these conversations should wrap around the
        // character. So if there is space, it can go to the edge on the right"): `AroundSpeaker`.
        // As tall as the character standing by it (their room is half their height): a line or two left
        // it a strip under their feet. 0.9.74's floor (1.2 times their room) and 0.9.75's (1.6) were
        // about as tall as the window already was, so it didn't grow (0.9.76, the user's call). Held on
        // its side, no more than most of the room it has.
        return AroundSpeaker(room: speakerRoom, rise: speakerRise, minHeight: parchment ? Self.parchmentHeight : min(Self.shortestWindow, maxHeight * 0.8)) {
            // The prototype's name is a tab over the box's corner instead (below).
            if parchment { Color.clear.frame(height: 4) } else { SpeakerPlaque(name: npc.name) }
            // Clear of the close button over the corner (`OrangeCloseButton.room`) all the way down the right:
            // a long first line ran under it (the user, 2026-12-03, the Fallen Star).
            Group {
                if npc.role == .quests {
                    QuestConversation(session: session, giver: npc, reply: $reply, finished: $finished,
                                      room: min(260, max(120, maxHeight - 110)))
                } else {
                    talk(maxHeight: maxHeight)
                }
            }
            .padding(.trailing, parchment && !cornered ? OrangeCloseButton.room + 6 : 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(parchment ? PaperInk.fixed(HUDStyle.ink) : HUDStyle.text)
        // In the kit's frame (`FairyFrame`, debug `fairyui`): its plain variant, cream text on its glass.
        .environment(\.onPaper, !fairy)
        .clipShape(fairy ? AnyShape(FairyFrame.pane) : AnyShape(window))
        // The frame all the way round, like every window's (`gameWindow`), the close button over its corner.
        // The prototype: flat parchment with a thin dark border, no glow.
        .background(parchment ? AnyView(window.fill(Self.parchmentColor))
                    : fairy ? AnyView(FairyWindowArt(titled: false))
                    : AnyView(window.fill(HUDStyle.glass).shadow(color: .black.opacity(0.35), radius: 3, x: 0, y: 2)))
        .overlay { if parchment { window.strokeBorder(HUDStyle.ink, lineWidth: 2) } else if !fairy { WoodFrame() } }
        .overlay(alignment: .topLeading) {
            if parchment {
                // A line of no height along the box's top edge, the name tab's foot on it: the tab stands wholly
                // above the box (an `alignmentGuide` on it did nothing here, and it sat inside the box). It's
                // inset from the box's corner as a modal window's tabs are, its feet flaring into the edge
                // (`NameTab`): one shape with the box, the same fill and line, none along the box's edge under
                // it (the user, 2026-12-02). A long name wraps, never truncated, clear of the close button.
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: 0)
                    .overlay(alignment: .bottomLeading) {
                        Text(npc.name)
                            .font(HUDStyle.title(15))
                            .foregroundStyle(HUDStyle.ink)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, NameTab.flare + 14)
                            .padding(.vertical, 6)
                            .background(NameTab(fill: Self.parchmentColor, line: HUDStyle.ink))
                            .padding(.leading, HUDStyle.windowRadius)
                            .padding(.trailing, HUDStyle.windowRadius + OrangeCloseButton.overhang + 24)
                            .accessibilityAddTraits(.isHeader)
                    }
            }
        }
        // The close button over its corner; none while a boss has you cornered.
        .overlay(alignment: .topTrailing) {
            if !cornered {
                if fairy {
                    // Drawn over the character instead (`SpeechWindowKey`).
                    EmptyView()
                } else {
                    OrangeCloseButton(action: onClose)
                        .offset(x: OrangeCloseButton.overhang, y: -OrangeCloseButton.overhang)
                }
            }
        }
        .anchorPreference(key: SpeechWindowKey.self, value: .bounds) { $0 }
        // Opens as every window does.
        .popIn()
    }

    /// What everyone but a quest giver says, and what they do for you under it.
    @ViewBuilder
    private func talk(maxHeight: CGFloat) -> some View {
        // A boss that's cornered you: its story first, told, then what it says to you.
        if cornered, let lore = npc.monster.flatMap(session.content.monster)?.lore {
            Text(lore)
                .font(HUDStyle.body(12))
                .foregroundStyle(SpeechInk.dim)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        Text(reply ?? npc.greeting)
            .font(HUDStyle.body(13))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        // No scroll inside the speech window: it grows to hold what they say (the user, 2026-11-16:
        // "There is a vertical scroll inside the conversation block, that should never be there").
        VStack(alignment: .leading, spacing: 0) {
                // A favour you're carrying to them, whoever they are.
                ErrandPanel(session: session, npcID: npc.id, reply: $reply)
                Group {
                    switch npc.role {
                    case .healer: EmptyView()   // its button stands at the window's foot (`actions`)
                    case .quests: EmptyView()   // QuestConversation
                    case .guild: EmptyView()   // GuildWindow
                    case .chest, .stairs, .waystone: EmptyView()   // straight from the map (GameCoordinator.open)
                    case .boss: BossPanel(session: session, boss: npc, onFight: onFight, fights: false)
                    // Their buttons stand at the window's foot (`actions`).
                    case .shop, .smith, .weaver, .barber, .bank: EmptyView()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        actions
    }

    /// What you can do with them, along the speech window's foot whatever's said over it (the user,
    /// 2026-11-16: "Conversation CTA buttons should always be aligned bottom of the chat window"):
    /// rest at a healer's, look through a shop's wares (in a window of its own, with room to see it all: playtesting
    /// 2026-10-30), dye gear at the weaver's or a barber's, open the bank, take on a boss.
    @ViewBuilder
    private var actions: some View {
        let shop = hasWares
        // Dyeing is for worn gear: none while it's paused (`ItemType.pausedWearables`).
        let dyes = (npc.role == .weaver || npc.role == .barber) && ItemType.pausedWearables.isEmpty
        if shop || dyes || npc.role == .bank || npc.role == .boss || npc.role == .healer {
            WrapRows(spacing: 8) {
                if npc.role == .healer {
                    HealerPanel(session: session, reply: $reply)
                }
                if shop {
                    Button {
                        browsing = true
                    } label: {
                        Text(waresTitle)
                    }
                    .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, compact: true))
                }
                // The weaver and every barber dye armour too (Dyes.swift), a piece at a time.
                if dyes {
                    Button {
                        dyeing = true
                    } label: {
                        Text(L("Dye gear"))
                    }
                    .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, compact: true))
                }
                if npc.role == .bank {
                    // The bank itself opens in a window of its own (`BankView`), with room to see it all.
                    Button {
                        onBank(npc)
                    } label: {
                        Text(L("Open the bank"))
                    }
                    .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, compact: true))
                }
                if npc.role == .boss {
                    BossPanel.fight(session: session, boss: npc, onFight: onFight)
                }
            }
            .speechFooter()
        }
    }

    /// Whether they have wares to look through in a window (`waresWindow`).
    /// The weaver sells only capes: none while wearables are paused (`ItemType.pausedWearables`).
    private var hasWares: Bool {
        if npc.role == .weaver, ItemType.cape.isPaused { return false }
        return ([.shop, .smith, .weaver, .barber] as [NPCRole]).contains(npc.role)
    }

    private var waresTitle: String {
        switch npc.role {
        case .smith: L("View the forge")
        case .weaver: L("View the capes")
        case .barber: L("Change your look")
        default: L("View the wares")
        }
    }

    /// What they have, in a window as big as a menu window's (as the bank's is, `BankView`): their name,
    /// what they just said, and their wares under it. An item's card and how many to buy or sell open over it.
    /// A shop's Buy and Sell are its pages, tabs on the title bar as every window's pages are
    /// (`PageTabs`), its keeper's name over the page beside your gold.
    private func waresWindow(safeArea: EdgeInsets) -> some View {
        let shop = npc.role == .shop
        return ZStack {
            Color.black.opacity(0.5)
                // Closing the wares closes the conversation under it too (the user, 2026-11-16: "When
                // closing a modal like this, it should also close the conversation box with the character").
                .onTapGesture(perform: onClose)
            VStack(spacing: 0) {
                if shop {
                    PageTabs(page: $shopPage, title: { $0.title })
                } else {
                    WindowTitle(npc.name)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if shop {
                            // Who you're trading with, and what you have to spend.
                            HStack(spacing: 8) {
                                Text(npc.name)
                                    .font(HUDStyle.title(15))
                                    .foregroundStyle(HUDStyle.textGold)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                    .accessibilityAddTraits(.isHeader)
                                Spacer(minLength: 8)
                                GoldPill(amount: session.data.gold, size: 12)
                            }
                        }
                        if let reply {
                            Text(reply)
                                .font(HUDStyle.font(12))
                                .foregroundStyle(HUDStyle.text)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if shop {
                            // Sliding in from its tab's side (`pageSlide`).
                            ShopPanel(session: session, stock: npc.stock ?? [], selling: shopPage == .sell,
                                      reply: $reply, info: $info, deal: $deal)
                                .pageSlide(shopPage)
                        } else {
                            wares
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(HUDStyle.windowInset)
                }
            }
            .pageSlideScope()
            .foregroundStyle(HUDStyle.text)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gameWindow()
            // Over the corner, whether the bar holds tabs or a name.
            .windowCloseButton(onClose)
            .popIn()
            .menuWindowMargins()
            // The dialog runs under the notch and the home indicator; the window keeps clear of them.
            .padding(.top, safeArea.top)
            .padding(.leading, safeArea.leading)
            .padding(.trailing, safeArea.trailing)
            // On its side, down in the home indicator's strip, as a menu window is (`menuWindowMargins`).
            .padding(.bottom, verticalSizeClass == .compact ? 0 : safeArea.bottom)
        }
    }

    @ViewBuilder
    private var wares: some View {
        switch npc.role {
        case .shop: ShopPanel(session: session, stock: npc.stock ?? [], selling: shopPage == .sell, reply: $reply, info: $info, deal: $deal)
        case .smith: SmithPanel(session: session, reply: $reply, info: $info)
        case .weaver: CapePanel(session: session, reply: $reply, info: $info)
        case .barber: BarberPanel(session: session, price: npc.price ?? 1000, reply: $reply)
        default: EmptyView()
        }
    }
}

/// The weaver's capes (rewards.json `prizes`), like RuneScape's capes for a skill at 99: each with
/// what it takes and how far along you are, those she can weave you now first. Tap one to see it.
private struct CapePanel: View {
    let session: GameSession
    @Binding var reply: String?
    @Binding var info: ItemDef?

    var body: some View {
        let waiting = session.capesWaiting
        let rest = session.prizes.filter { prize in !waiting.contains { $0.item == prize.item } }
        VStack(alignment: .leading, spacing: 8) {
            ForEach(waiting + rest) { prize in
                if let item = session.content.item(prize.item) { row(prize, item) }
            }
        }
    }

    private func row(_ prize: RewardsDef.Prize, _ item: ItemDef) -> some View {
        let progress = session.prizeProgress(prize)
        let earned = session.hasEarned(prize)
        return HStack(spacing: 8) {
            Button { info = item } label: {
                ItemIcon(item: item, size: 32).opacity(earned ? 1 : 0.55)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(HUDStyle.font(12)).foregroundStyle(earned ? HUDStyle.textGold : HUDStyle.text)
                Text(session.prizeRequirement(prize)).font(HUDStyle.font(10)).foregroundStyle(SpeechInk.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            if session.hasCape(prize) {
                IconImage(.checkCircle, size: 16).foregroundStyle(SpeechInk.gold)
            } else if earned {
                Button(L("Weave it")) {
                    if session.takeCape(prize) {
                        reply = L("There: the {cape}. Wear it with pride.", ["cape": item.name])
                    }
                }
                .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, compact: true))
            } else {
                Text(verbatim: "\(progress.have)/\(progress.need)").font(HUDStyle.mono(10)).foregroundStyle(SpeechInk.dim)
            }
        }
    }
}

/// A barber (playtesting 2026-10-21: "You should be able to change your hair style and color
/// somewhere in the game, at a barber in a town"): the hairstyles and hair colours you made your hero
/// with, tried on the turning preview first (bare-headed, so a helmet doesn't hide the cut), and the
/// fee (`NPCDef.price`) once you like it. Only the hair changes; the rest of the look stays.
private struct BarberPanel: View {
    let session: GameSession
    let price: Int
    @Binding var reply: String?
    @State private var look: Look

    init(session: GameSession, price: Int, reply: Binding<String?>) {
        self.session = session
        self.price = price
        _reply = reply
        _look = State(initialValue: session.data.hero.look ?? .standard)
    }

    var body: some View {
        let race = session.heroAppearanceRace
        let current = session.data.hero.look ?? .standard
        let changed = look.hair != current.hair || GameSession.style(for: look, race: race) != GameSession.style(for: current, race: race)
        // Down the window's height, as it has the room (the user, 2026-11-11: "This should use more
        // of the vertical space"): your hero big and turning, then every style and every colour at
        // once, each on a plate of its own, then the fee.
        VStack(alignment: .leading, spacing: 12) {
            // In an outfit the hero turns in it (its sheets draw the hair short or long), as the game shows them.
            TurntablePreview(look: look, race: race, size: 168, outfit: session.equipped(.armor), weapon: session.equipped(.weapon))
                .frame(maxWidth: .infinity)
            StylePicker(look: $look, race: race, wraps: true)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(GlassCard())
            SwatchPicker(title: L("Hair"), presets: session.content.appearance.hair, selection: $look.hair, wraps: true)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(GlassCard())
            HStack {
                GoldPill(amount: session.data.gold, size: 12)
                Spacer()
                Button {
                    reply = session.restyle(look, price: price)
                        ? L("There! It suits you.")
                        : L("That'll be {gold} gold, when you have it.", ["gold": price])
                } label: {
                    Text(L("New look for {gold} gold", ["gold": price]))
                }
                .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold))
                .disabled(!changed)
            }
        }
    }
}

private struct HealerPanel: View {
    let session: GameSession
    @Binding var reply: String?

    var body: some View {
        Button {
            session.restParty()
            session.post(L("Your party is fully rested."), .reward)
            session.save()
            reply = L("There you go! Everyone is fully rested.")
        } label: {
            Text(L("Rest and recover (free)"))
        }
        .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold))
    }
}

/// How many of a thing to buy or sell at a shop, in a window over the dialog (`ItemDealWindow`).
private struct ShopDeal {
    let item: ItemDef
    let selling: Bool
    var id: String { "\(selling ? "sell" : "buy").\(item.id)" }
}

/// A shop's pages (`PageTabs` on its window's bar): what it sells, and what it buys from you.
/// Nonisolated like the other pages' enums.
nonisolated enum ShopPage: String, CaseIterable {
    case buy, sell

    var title: String {
        switch self {
        case .buy: L("Buy")
        case .sell: L("Sell")
        }
    }
}

private struct ShopPanel: View {
    let session: GameSession
    let stock: [String]
    /// Its Sell page, what it buys from you, rather than what it sells (`ShopPage`).
    let selling: Bool
    @Binding var reply: String?
    /// Tap an item for everything about it (who can use it, from what level).
    @Binding var info: ItemDef?
    /// A potion or material with more than one to buy or sell: how many, in a window of its own.
    @Binding var deal: ShopDeal?

    /// Buys `count` and says so; what the shopkeeper says back.
    static func buy(_ item: ItemDef, _ count: Int, session: GameSession) -> String {
        guard session.buy(item.id, count) else { return L("Hmm, you're a bit short on gold.") }
        let name = count > 1 ? "\(item.name) ×\(count)" : item.name
        session.post(L("Bought {item}.", ["item": name]), .reward)
        return L("Thanks! Enjoy your {item}.", ["item": name])
    }

    /// Sells `count` and says so; what the shopkeeper says back, if they were sold.
    static func sell(_ item: ItemDef, _ count: Int, session: GameSession) -> String? {
        guard let paid = session.sell(item.id, count) else { return nil }
        let name = count > 1 ? "\(item.name) ×\(count)" : item.name
        session.post(L("Sold {item} for {gold} gold.", ["item": name, "gold": paid]), .reward)
        return L("A fine {item}! Here's {gold} gold.", ["item": name, "gold": paid])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if selling {
                sellList
            } else {
                buyList
            }
        }
    }

    /// The wares by kind, as the Bag's shelves are (items, gear, materials), each a group of its own
    /// (the user, 2026-11-11: "I like this grouping of content to make everything more scannable").
    private var buyList: some View {
        ForEach(WareShelf.of(stock.compactMap { session.content.item($0) }.filter { !$0.type.isPaused })) { shelf in
            SectionTitle(text: shelf.shelf.title, detail: "\(shelf.items.count)")
            GroupedRows(shelf.items) { buyRow($0) }
        }
    }

    private func buyRow(_ item: ItemDef) -> some View {
        HStack(spacing: 10) {
            Button { info = item } label: {
                HStack(spacing: 10) {
                    // How many you have already, as the Bag shows it: a badge on the icon. And gear
                    // better than what you wear, the Bag's gold arrow (`GameSession.isUpgrade`).
                    ItemIcon(item: item, size: 36, upgrade: session.isUpgrade(item))
                        .overlay(alignment: .topTrailing) {
                            let owned = session.count(of: item.id)
                            if owned > 0 {
                                CountBadge(count: owned)
                                    .offset(x: 6, y: -6)
                                    .accessibilityLabel(L("own {count}", ["count": owned]))
                            }
                        }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.name)
                        let detail = item.type == .consumable ? (item.description ?? "") : "\(item.type.displayName) · \(item.stats?.bonusSummary ?? "")"
                        // Two lines at most: a tap opens the card with all of it.
                        Text(detail).font(HUDStyle.font(10)).foregroundStyle(HUDStyle.textGreen).lineLimit(2)
                        if item.type != .consumable, let issue = session.equipIssue(item) {
                            Text(issue).font(HUDStyle.font(10)).foregroundStyle(HUDStyle.textOrange)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(L("Shows what it does and who can use it"))
            let short = item.price - session.data.gold
            VStack(spacing: 3) {
                Button {
                    // A potion or material, with coins and room for more than one: how many first.
                    if GameSession.sellsInBulk(item) && session.affordable(at: item.price) > 1 {
                        deal = ShopDeal(item: item, selling: false)
                    } else {
                        reply = Self.buy(item, 1, session: session)
                    }
                } label: {
                    ShopPriceLabel(title: L("{gold}g", ["gold": item.price]))
                }
                .buttonStyle(PixelButtonStyle(tint: short <= 0 ? HUDStyle.gold : HUDStyle.dim, compact: true))
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityHint(short > 0 ? L("Need {gold} more gold", ["gold": short]) : "")
                // Why its price is grey, short and quiet under it (0.9.74's orange line under the
                // name, on nearly every row at low gold, doubled the rows and turned the shop orange).
                if short > 0 {
                    Text(L("Need {gold}", ["gold": short]))
                        .font(HUDStyle.font(10))
                        .monospacedDigit()
                        .foregroundStyle(HUDStyle.textDim)
                        .lineLimit(1)
                        .fixedSize()
                        .accessibilityHidden(true)
                }
            }
        }
        .font(HUDStyle.font(12))
        .groupRow()
    }

    /// Everything in your bag the shop will take, at half price. What you're wearing stays on.
    @ViewBuilder
    private var sellList: some View {
        let items = session.sellableItems.filter { !$0.type.isPaused }
        if items.isEmpty {
            Text(L("Nothing to sell. Monsters drop materials, and gear you've outgrown can come here."))
                .font(HUDStyle.font(11))
                .foregroundStyle(HUDStyle.textDim)
        }
        GroupedRows(items) { item in
            HStack(spacing: 10) {
                Button { info = item } label: {
                    HStack(spacing: 10) {
                        ItemIcon(item: item, size: 36)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.name)
                            Text(L("{type} · you have {count}", ["type": item.type.displayName, "count": session.count(of: item.id)]))
                                .font(HUDStyle.font(10))
                                .foregroundStyle(HUDStyle.textDim)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(L("Shows what it does and who can use it"))
                Button {
                    // A potion or material you have more than one of: how many first.
                    if GameSession.sellsInBulk(item) && session.count(of: item.id) > 1 {
                        deal = ShopDeal(item: item, selling: true)
                    } else if let said = Self.sell(item, 1, session: session) {
                        reply = said
                    }
                } label: {
                    ShopPriceLabel(title: L("Sell {gold}g", ["gold": GameSession.sellPrice(of: item)]))
                }
                .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, compact: true))
                .fixedSize(horizontal: true, vertical: false)
            }
            .font(HUDStyle.font(12))
            .groupRow()
        }
    }
}

/// Reserve the full translated price on one line, even in a tight shop row.
private struct ShopPriceLabel: View {
    let title: String

    var body: some View {
        Text(title).lineLimit(1)
    }
}

/// One kind of a shop's wares (`ItemShelf`: items, gear, materials), in the order the shop has them.
private struct WareShelf: Identifiable {
    let shelf: ItemShelf
    let items: [ItemDef]
    var id: ItemShelf { shelf }

    /// `items` by kind, the kinds that have none left out; anything that's neither gear nor a
    /// material with the items.
    static func of(_ items: [ItemDef]) -> [WareShelf] {
        let gear = items.filter { ItemShelf.gear.holds($0) }
        let materials = items.filter { ItemShelf.materials.holds($0) }
        let rest = items.filter { !ItemShelf.gear.holds($0) && !ItemShelf.materials.holds($0) }
        return [WareShelf(shelf: .items, items: rest), WareShelf(shelf: .gear, items: gear),
                WareShelf(shelf: .materials, items: materials)].filter { !$0.items.isEmpty }
    }
}

/// What you've brought someone for a `deliver` quest: a button to hand each one over. Nothing when
/// you've nothing for them.
struct ErrandPanel: View {
    let session: GameSession
    let npcID: String
    @Binding var reply: String?

    var body: some View {
        let errands = session.errands(for: npcID)
        if !errands.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(errands) { quest in
                    let item = quest.objective.item.flatMap(session.content.item)
                    HStack(spacing: 8) {
                        if let item { ItemIcon(item: item, size: 28) }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(quest.title).font(HUDStyle.font(12))
                            if let giver = session.content.npc(quest.giver) {
                                Text(L("A favour for {name}", ["name": giver.name])).font(HUDStyle.font(10)).foregroundStyle(SpeechInk.dim)
                            }
                        }
                        Spacer(minLength: 4)
                        Button(item.map { L("Give {item}", ["item": $0.name]) } ?? L("Pass it on")) {
                            if let said = session.deliver(quest.id) {
                                session.save()
                                reply = said
                            }
                        }
                        .buttonStyle(PixelButtonStyle(tint: HUDStyle.green, compact: true))
                    }
                }
            }
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// A quest giver, talked to a page at a time (playtesting 2026-10-25: "it needs to be conversational,
/// with next and back buttons [...] One should be completed first with storytelling"). They talk about
/// one quest at a time (`GameSession.currentQuest`): its story told in the sentences of its description,
/// Back and Next between them, and on the last page the quest itself and what you can do: take it on,
/// hear it again, or hand it in. Handing one in leads into the next one's story.
private struct QuestConversation: View {
    let session: GameSession
    let giver: NPCDef
    @Binding var reply: String?
    @Binding var finished: FinishedQuest?
    /// How tall the quest and its buttons may grow before they scroll.
    let room: CGFloat
    @State private var page = DebugLaunch.talkPage ?? 0
    /// What they said to what you just did (took the quest on, handed one in): it opens what follows.
    @State private var said: String?
    /// The quest you're on, told again from the start.
    @State private var retelling = false
    /// The answer picked to a quest's question, not yet confirmed.
    @State private var picked: String?

    var body: some View {
        let quest = session.currentQuest(from: giver.id)
        let told = (reply.map { [$0] } ?? []) + script(quest)
        let lines = told.isEmpty ? [giver.greeting] : told
        let index = min(page, lines.count - 1)
        let last = index == lines.count - 1
        // Its parts one by one in the speech window (`AroundSpeaker`), so only those beside the
        // speaker give them room.
        Group {
            // A favour you're carrying to them: what they say to it comes first.
            ErrandPanel(session: session, npcID: giver.id, reply: $reply)
            Text(lines[index])
                .font(HUDStyle.body(13))
                .fixedSize(horizontal: false, vertical: true)
                // No floor under a line or two: 50 points left a gap over the quest under it (the user,
                // 2026-11-16: "the spacing between the text and that quest card is too big").
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .contentShape(Rectangle())
                // A tap on what they're saying reads on, as Next does.
                .onTapGesture { if !last { turn(from: index, by: 1, of: lines.count) } }
                .accessibilityAddTraits(last ? [] : .isButton)
                .accessibilityHint(last ? "" : L("Next"))
                .id(index)
                .transition(.opacity)
            // No scroll: the window grows to hold it.
            if last, let quest {
                offer(quest)
            }
            // What you can do, and Back, the page dots and Next, along the window's foot whatever's
            // said over them (the user, 2026-11-16: "Conversation CTA buttons should always be aligned
            // bottom of the chat window. Same with the back and next buttons and carousel indicators").
            let action = last ? quest.flatMap(questAction) : nil
            if action != nil || lines.count > 1 {
                VStack(alignment: .leading, spacing: 8) {
                    if let action { action }
                    if lines.count > 1 {
                        navigation(index: index, count: lines.count)
                    }
                }
                .speechFooter()
            }
        }
        .onChange(of: reply) { _, _ in page = 0 }
    }

    /// What they say, page by page, about where you are with them.
    private func script(_ quest: QuestDef?) -> [String] {
        let opening = said ?? giver.greeting
        guard let quest else { return [opening, session.questGiverNote(giver.id)] }
        switch session.status(of: quest) {
        case .available:
            // The question (which egg hatches) is asked on the last page, its answers taking it on.
            return [opening] + Conversation.pages(quest.description) + (quest.question.map { [$0.text] } ?? [])
        case .ready:
            return [said ?? L("You're back! Did you manage it?")]
        default:
            return retelling ? Conversation.pages(quest.description) : [said ?? L("How are you getting on?")]
        }
    }

    /// The quest on the last page, and what you can do about it.
    @ViewBuilder
    private func offer(_ quest: QuestDef) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            QuestRow(session: session, quest: quest, showsDescription: false)
            if session.status(of: quest) == .available, let question = quest.question {
                // Cards to pick from, one a row so a long answer reads whole; Confirm, bottom
                // right where Next was, takes the one picked (playtesting 2026-10-26: buttons
                // that answered at a tap, three a row, broke their words).
                VStack(spacing: 6) {
                    ForEach(question.answers, id: \.text) { answer in
                        AnswerCard(text: answer.text, picked: picked == answer.text) {
                            withAnimation(.easeOut(duration: 0.15)) { picked = answer.text }
                        }
                    }
                }
            }
        }
    }

    /// What you can do about `quest` (take it on, hand it in, hear it again), at the window's foot; none
    /// for a question, answered by Confirm by the page dots.
    private func questAction(_ quest: QuestDef) -> AnyView? {
        switch session.status(of: quest) {
        case .available where quest.question == nil:
            return AnyView(Button(L("Accept")) {
                        session.acceptQuest(quest.id)
                        begin(L("Wonderful! I knew I could count on you."))
                    }
                    .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, compact: true)))
        case .ready:
            return AnyView(Button(L("Complete quest")) { handIn(quest) }
                .buttonStyle(PixelButtonStyle(tint: HUDStyle.green, compact: true)))
        case .active:
            return AnyView(Button(L("Tell me again")) {
                    retelling = true
                    withAnimation(.easeOut(duration: 0.15)) { page = 0 }
                }
                .buttonStyle(PixelButtonStyle(compact: true)))
        default:
            return nil
        }
    }

    /// Between a quest giver's pages: in the parchment conversations only an arrow at the foot, which reads on,
    /// and none on the last page (the user, 2026-12-02: the arrow "we should show in all conversations replacing
    /// the previous/next buttons"; not where there is no next); Confirm still takes a question's answer.
    @ViewBuilder
    private func navigation(index: Int, count: Int) -> some View {
        if DebugLaunch.parchmentDialogue {
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                if let button = confirm(index: index, count: count) {
                    button
                } else if index < count - 1 {
                    Button { turn(from: index, by: 1, of: count) } label: {
                        Image(systemName: "arrowtriangle.right.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(HUDStyle.ink)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("Next"))
                    // Down in the box's corner (the user, 2026-12-02: "The arrow should be more to the bottom";
                    // 2026-12-03, "more in the right corner": its tip about 18 points in from the box's right edge).
                    .offset(x: 16, y: 16)
                }
            }
        } else {
            classicNavigation(index: index, count: count)
        }
    }

    /// On a question's page, Confirm, once an answer's picked; nil on any other page.
    private func confirm(index: Int, count: Int) -> AnyView? {
        guard index == count - 1, let quest = session.currentQuest(from: giver.id),
              session.status(of: quest) == .available, let question = quest.question else { return nil }
        let answer = question.answers.first { $0.text == picked }
        return AnyView(
            Button {
                guard let answer else { return }
                session.acceptQuest(quest.id, answer: answer)
                begin(L("{answer}… a fine answer. Here are your gifts. Hatch that egg and come show me!", ["answer": answer.text]))
            } label: {
                HStack(spacing: 5) {
                    Text(L("Confirm"))
                    IconImage(.check, size: 12)
                }
            }
            .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, compact: true))
            .opacity(answer == nil ? 0 : 1)
            .disabled(answer == nil)
            .accessibilityHidden(answer == nil)
        )
    }

    /// Back, the page dots and Next, in the classic glass conversations (debug flag `classicdialog`).
    private func classicNavigation(index: Int, count: Int) -> some View {
        HStack(spacing: 8) {
            // Back from the second page on (the onboarding's carousel does the same).
            Button { turn(from: index, by: -1, of: count) } label: { Label(L("Back"), icon: .arrowLeft, size: 12) }
                .buttonStyle(PixelButtonStyle(compact: true))
                .opacity(index == 0 ? 0 : 1)
                .disabled(index == 0)
                .accessibilityHidden(index == 0)
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                ForEach(0..<count, id: \.self) { dot in
                    Circle()
                        .fill(dot == index ? HUDStyle.gold : HUDStyle.cream.opacity(0.3))
                        .frame(width: 6, height: 6)
                }
            }
            .accessibilityHidden(true)
            Spacer(minLength: 0)
            if index == count - 1, let quest = session.currentQuest(from: giver.id),
               session.status(of: quest) == .available, let question = quest.question {
                // On the question's page: Confirm, once an answer's picked.
                let answer = question.answers.first { $0.text == picked }
                Button {
                    guard let answer else { return }
                    session.acceptQuest(quest.id, answer: answer)
                    begin(L("{answer}… a fine answer. Here are your gifts. Hatch that egg and come show me!", ["answer": answer.text]))
                } label: {
                    HStack(spacing: 5) {
                        Text(L("Confirm"))
                        IconImage(.check, size: 12)
                    }
                }
                .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, compact: true))
                .opacity(answer == nil ? 0 : 1)
                .disabled(answer == nil)
                .accessibilityHidden(answer == nil)
            } else {
                // The arrow after the word, pointing the way it goes.
                Button { turn(from: index, by: 1, of: count) } label: {
                    HStack(spacing: 5) {
                        Text(L("Next"))
                        IconImage(.arrowRight, size: 12)
                    }
                }
                .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, compact: true))
                .opacity(index == count - 1 ? 0.4 : 1)
                .disabled(index == count - 1)
            }
        }
    }

    private func turn(from index: Int, by step: Int, of count: Int) {
        withAnimation(.easeOut(duration: 0.15)) { page = max(0, min(index + step, count - 1)) }
    }

    /// The conversation starts over from what they just said.
    private func begin(_ line: String) {
        reply = nil
        said = line
        retelling = false
        picked = nil
        page = 0
    }

    private func handIn(_ quest: QuestDef) {
        let level = session.data.hero.level
        let masteredBefore = session.data.hero.masteryPoints ?? 0
        session.turnInQuest(quest.id)
        session.save()
        let reached = session.data.hero.level
        finished = FinishedQuest(quest: quest, newLevel: reached > level ? reached : nil, levelsGained: reached - level,
                                 masteryPoints: (session.data.hero.masteryPoints ?? 0) - masteredBefore)
        if reached > level {
            // The level-up jingle after the quest's own little fanfare.
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                SoundEffects.shared.play(.levelUp)
            }
        }
        // Thanks, and into the next one's story if they have one for you.
        let thanks = L("Thank you! You've been a great help.")
        begin(session.currentQuest(from: giver.id) == nil ? thanks : thanks + " " + L("There's more, if you'll hear me out."))
    }
}

/// One answer to a quest giver's question, as a card: tap to pick it (gold-edged, ticked), then
/// Confirm takes it.
private struct AnswerCard: View {
    let text: String
    let picked: Bool
    let pick: () -> Void

    var body: some View {
        let card = RoundedRectangle(cornerRadius: 10)
        Button(action: pick) {
            HStack(spacing: 8) {
                Text(text)
                    .font(HUDStyle.font(13))
                    .foregroundStyle(picked ? HUDStyle.textGold : HUDStyle.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                // A ring, filled and ticked once picked.
                ZStack {
                    Circle().strokeBorder(picked ? HUDStyle.gold : HUDStyle.cream.opacity(0.45), lineWidth: 1.5)
                    if picked {
                        Circle().fill(HUDStyle.gold).padding(1)
                        IconImage(.check, size: 10).foregroundStyle(HUDStyle.ink)
                    }
                }
                .frame(width: 20, height: 20)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(card.fill(picked ? HUDStyle.gold.opacity(0.18) : HUDStyle.cream.opacity(0.07)))
            .overlay(card.strokeBorder(picked ? HUDStyle.gold : HUDStyle.cream.opacity(0.2), lineWidth: picked ? 2 : 1))
            .contentShape(card)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked ? .isSelected : [])
        .onChange(of: picked) { _, now in
            if now { SoundEffects.shared.play(.tap, volume: 0.7) }
        }
    }
}

/// What someone says, a page at a time.
nonisolated enum Conversation {
    /// `text` in pages to read one at a time: whole sentences, as many as fit in about three lines of
    /// the bubble (a character of Chinese, Japanese or Korean counts as two and a half of Latin).
    static func pages(_ text: String) -> [String] {
        var sentences: [String] = []
        text.enumerateSubstrings(in: text.startIndex..<text.endIndex, options: .bySentences) { sentence, _, _, _ in
            if let sentence = sentence?.trimmingCharacters(in: .whitespacesAndNewlines), !sentence.isEmpty {
                sentences.append(sentence)
            }
        }
        guard !sentences.isEmpty else { return text.isEmpty ? [] : [text] }
        let weight = { (line: String) in line.unicodeScalars.reduce(0.0) { $0 + ($1.value >= 0x2E80 ? 2.5 : 1) } }
        var pages: [String] = []
        for sentence in sentences {
            if let last = pages.last, weight(last) + weight(sentence) <= 150 {
                let wide = sentence.unicodeScalars.first.map { $0.value >= 0x2E80 } ?? false
                pages[pages.count - 1] = last + (wide ? "" : " ") + sentence
            } else {
                pages.append(sentence)
            }
        }
        return pages
    }
}

/// The speech window's own layout (`NPCDialogView.bubble`): its title along the top, then what's said
/// and done, one part under another 10 apart, each the window's width (16 in from its left, 12 from
/// its right) unless it would reach down beside the character standing in its bottom-right corner,
/// `rise` up from its foot and `room` in from its right: then it's narrowed to clear them. At least
/// `minHeight` tall, the character's height. Worked out in one go from the parts' sizes: which parts
/// stand beside the character is judged against the window as tall as the parts at full width make
/// it; a narrowed part that makes it taller still clears them, only a little sooner than it needed to.
/// Marks a part of the speech window to stand along its foot (`AroundSpeaker`).
private nonisolated struct SpeechFooter: LayoutValueKey {
    static let defaultValue = false
}

extension View {
    /// Stands along the speech window's foot, whatever's said over it (`AroundSpeaker`): its buttons,
    /// Back, the page dots and Next.
    fileprivate func speechFooter() -> some View {
        layoutValue(key: SpeechFooter.self, value: true)
    }
}

private struct AroundSpeaker: Layout {
    let room: CGFloat
    let rise: CGFloat
    let minHeight: CGFloat
    private let spacing: CGFloat = 10
    /// Round what's said and done: as far from the window's foot as from its left (the user, 2026-11-16:
    /// "Make sure the button has the same margin left and bottom of the block").
    private let inset = EdgeInsets(top: 10, leading: 16, bottom: 16, trailing: 12)

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 360
        return CGSize(width: width, height: arrange(width: width, subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrange(width: bounds.width, subviews).frames
        for (index, frame) in frames.enumerated() where index < subviews.count {
            subviews[index].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                                  proposal: ProposedViewSize(width: frame.width, height: frame.height))
        }
    }

    /// Where each part goes (the first, the title, across the top; those marked `speechFooter` along
    /// the foot, beside the character, as narrow as that leaves them), and how tall the window is.
    private func arrange(width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], height: CGFloat) {
        guard let title = subviews.first else { return ([], minHeight) }
        let titleHeight = title.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        var frames = [CGRect](repeating: .zero, count: subviews.count)
        frames[0] = CGRect(x: 0, y: 0, width: width, height: titleHeight)
        let wide = max(1, width - inset.leading - inset.trailing)
        let narrow = max(80, wide - room)
        let indices = Array(subviews.indices.dropFirst())
        let body = indices.filter { !subviews[$0][SpeechFooter.self] }
        let foot = indices.filter { subviews[$0][SpeechFooter.self] }
        // The foot's parts, beside the character.
        var footHeight: CGFloat = 0
        var footSizes: [Int: CGSize] = [:]
        for index in foot {
            let size = subviews[index].sizeThatFits(ProposedViewSize(width: narrow, height: nil))
            footSizes[index] = size
            guard size.height > 0 else { continue }
            footHeight += (footHeight > 0 ? spacing : 0) + size.height
        }
        let footRoom = footHeight > 0 ? footHeight + spacing : 0
        // As tall as the parts make it at full width: where the character's room begins.
        var natural: CGFloat = 0
        for index in body {
            let height = subviews[index].sizeThatFits(ProposedViewSize(width: wide, height: nil)).height
            guard height > 0 else { continue }
            natural += (natural > 0 ? spacing : 0) + height
        }
        let top = titleHeight + inset.top
        let beside = max(minHeight, top + natural + footRoom + inset.bottom) - rise
        var y = top
        var any = false
        for index in body {
            var size = subviews[index].sizeThatFits(ProposedViewSize(width: wide, height: nil))
            var across = wide
            if size.height > 0, y + (any ? spacing : 0) + size.height > beside {
                size = subviews[index].sizeThatFits(ProposedViewSize(width: narrow, height: nil))
                across = narrow
            }
            guard size.height > 0 else {
                frames[index] = CGRect(x: inset.leading, y: y, width: across, height: 0)
                continue
            }
            if any { y += spacing }
            frames[index] = CGRect(x: inset.leading, y: y, width: across, height: size.height)
            y += size.height
            any = true
        }
        let height = max(minHeight, y + footRoom + inset.bottom)
        // The foot's parts from the bottom up, in their order.
        var bottom = height - inset.bottom - footHeight
        for index in foot {
            let size = footSizes[index] ?? .zero
            frames[index] = CGRect(x: inset.leading, y: bottom, width: narrow, height: size.height)
            if size.height > 0 { bottom += size.height + spacing }
        }
        return (frames, height)
    }
}

/// A boss: how strong it is, and a button to take it on.
private struct BossPanel: View {
    let session: GameSession
    let boss: NPCDef
    let onFight: (NPCDef) -> Void
    /// Whether its Fight! is here: in the speech window it stands at the window's foot instead
    /// (`NPCDialogView.actions`, `fight`).
    var fights = true

    /// Fight! (Rematch! once beaten), or a note that it's beaten for now.
    @ViewBuilder
    static func fight(session: GameSession, boss: NPCDef, onFight: @escaping (NPCDef) -> Void) -> some View {
        if session.isBeatenHere(boss) {
            EmptyNote(L("Beaten! It'll be back next time you come by."))
        } else {
            // The game's one glossy capsule, warmed for a fight (the user, 2026-12-03: not the old flat one).
            Button(session.isDefeated(boss) ? L("Rematch!") : L("Fight!")) { onFight(boss) }
                .buttonStyle(PixelButtonStyle(tint: HUDStyle.danger))
        }
    }

    var body: some View {
        let species = boss.monster.flatMap(session.content.monster)
        let level = boss.level ?? 5
        VStack(alignment: .leading, spacing: 8) {
            if let species {
                HStack(spacing: 8) {
                    Text(L("Lv {level} {monster}", ["level": level, "monster": species.name])).foregroundStyle(SpeechInk.gold)
                    ElementBadge(element: species.element)
                }
                .font(HUDStyle.font(13))
                if level > session.data.hero.level + 1 {
                    Text(L("This looks really dangerous at your level…")).font(HUDStyle.font(11)).foregroundStyle(SpeechInk.orange)
                }
            }
            if let drops = species?.drops, !drops.isEmpty {
                let names = drops.compactMap { session.content.item($0.item)?.name }
                Text(L("Rare drops: {items}", ["items": names.joined(separator: ", ")])).font(HUDStyle.font(11)).foregroundStyle(SpeechInk.dim)
            }
            if fights { Self.fight(session: session, boss: boss, onFight: onFight) }
        }
    }
}

/// A quest you just handed in, and the level it took you to (if any).
struct FinishedQuest {
    let quest: QuestDef
    let newLevel: Int?
    var levelsGained = 0
    /// Skill points from mastery it filled the bar for, at the level cap: the skill card follows.
    var masteryPoints = 0
}

/// "Quest complete!": what the quest paid, laid out like the victory card after a battle (EXP with
/// a star, gold with coins, the level-up banner, items as tiles), then roads. A
/// level-up follows with the skill card, as after a battle.
private struct QuestCompleteCard: View {
    let session: GameSession
    let finished: FinishedQuest
    let onDone: () -> Void
    @State private var levelUp = false

    private var quest: QuestDef { finished.quest }

    /// Items in reward order, repeats counted.
    private var loot: [(id: String, count: Int)] {
        var result: [(id: String, count: Int)] = []
        for id in quest.reward.items ?? [] where session.content.item(id)?.type.isPaused != true {
            if let index = result.firstIndex(where: { $0.id == id }) {
                result[index].count += 1
            } else {
                result.append((id: id, count: 1))
            }
        }
        return result
    }

    private var roads: [String] {
        let content = session.content
        return content.maps.flatMap { map in
            map.exits.filter { $0.requires == quest.id }.map { "\(map.name) → \(content.map($0.to)?.name ?? $0.to)" }
        }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
                .onTapGesture {}
            if levelUp, let level = finished.newLevel {
                LevelUpCard(session: session, level: level, onDone: onDone)
                    .transition(.opacity)
            } else if levelUp, finished.masteryPoints > 0 {
                LevelUpCard(session: session, level: session.data.hero.level, onDone: onDone, mastery: finished.masteryPoints)
                    .transition(.opacity)
            } else {
                card
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: levelUp)
    }

    private func advance() {
        if !levelUp, finished.newLevel != nil || finished.masteryPoints > 0, session.canSpendSkillPoint {
            levelUp = true
        } else {
            onDone()
        }
    }

    private var card: some View {
        VStack(spacing: 10) {
            VStack(spacing: 2) {
                Text(L("Quest complete!"))
                    .font(HUDStyle.title(24))
                    .foregroundStyle(HUDStyle.textGold)
                    // Clear of the close button, and still centred.
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 18)
                Text(quest.title)
                    .font(HUDStyle.title(14))
                    .foregroundStyle(HUDStyle.text)
                    .multilineTextAlignment(.center)
            }
            // Scrolls only when it can't all fit (a phone on its side after a big quest).
            ViewThatFits(in: .vertical) {
                rewards
                ScrollView { rewards }
                    .scrollBounceBehavior(.basedOnSize)
            }
            Button(L("Continue"), action: advance)
                .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold))
                .padding(.top, 6)
        }
        .padding(22)
        .frame(maxWidth: 420)
        .gameWindow()
        // Closing it is Continue: the rewards are already yours.
        .windowCloseButton(advance)
        .popIn()
        .padding(20)
    }

    /// EXP and gold, the level-up, items, then roads.
    private var rewards: some View {
        VStack(spacing: 10) {
            let paid = session.paid(for: quest)
            let gold = paid.gold
            let exp = paid.exp
            if gold > 0 || exp > 0 {
                HStack(spacing: 18) {
                    if exp > 0 {
                        Label { Text(L("+{exp} EXP", ["exp": exp])) } icon: {
                            RewardStar()
                        }
                    }
                    if gold > 0 {
                        GoldReward(amount: gold)
                    }
                }
                .font(HUDStyle.font(16))
                .foregroundStyle(HUDStyle.text)
            }
            if let level = finished.newLevel {
                LevelUpBanner(level: level, gains: session.heroClass.growth * finished.levelsGained)
            }
            if !loot.isEmpty {
                LootGrid(loot: loot, title: L("Got"))
            }
            if !roads.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(roads, id: \.self) { road in
                        Label(L("Road open: {road}", ["road": road]), icon: .map, size: 14)
                    }
                }
                .font(HUDStyle.font(12))
                .foregroundStyle(HUDStyle.text)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(GlassCard(radius: 12))
            }
        }
    }
}

/// The speaker's name on the carved plaque (`WoodPlaque`, tools/hud_game_art.py), at the speech window's top left.
private struct SpeakerPlaque: View {
    let name: String

    var body: some View {
        Text(name)
            .font(HUDStyle.title(16))
            .foregroundStyle(HUDStyle.barText)
            .shadow(color: HUDStyle.barTextShadow, radius: 0, x: 0, y: 1.5)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 22)
            .padding(.vertical, 7)
            // A chocolate plate edged in gold (direction B, the user, 2026-12-05).
            .background(Capsule().fill(HUDStyle.barGradient).overlay(Capsule().strokeBorder(HUDStyle.frameMid, lineWidth: 2)))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 12)
            .padding(.top, 12)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }
}


/// The speaker's name tab over the parchment box (`NPCDialogView.bubble`): rounded top corners and feet that flare
/// out along the box's top edge with reverse curves, as `FlaredTab` does for a window's tabs. Its frame's foot is
/// the box's top edge; the fill runs a little below it so the box's line doesn't show under the tab, and the
/// line is the box's own width and colour, centred on the box's.
private struct NameTab: View {
    static let flare: CGFloat = 8
    static let lineWidth: CGFloat = 2
    let fill: Color
    let line: Color

    var body: some View {
        ZStack {
            NameTabShape(covering: true).fill(fill)
            NameTabShape(covering: false).stroke(line, style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .butt, lineJoin: .round))
        }
    }
}

private nonisolated struct NameTabShape: Shape {
    /// The fill, closed along the foot a little under the box's line; else the line, open at the foot.
    let covering: Bool

    func path(in rect: CGRect) -> Path {
        let flare = NameTab.flare, radius: CGFloat = 12, half = NameTab.lineWidth / 2
        // The line runs down the middle of the box's own (a 2-point border drawn inside it).
        let top = rect.minY + half, foot = rect.maxY + half
        let left = rect.minX + flare, right = rect.maxX - flare
        var path = Path()
        path.move(to: CGPoint(x: rect.minX - 1, y: foot))
        path.addArc(tangent1End: CGPoint(x: left, y: foot), tangent2End: CGPoint(x: left, y: top), radius: flare)
        path.addArc(tangent1End: CGPoint(x: left, y: top), tangent2End: CGPoint(x: right, y: top), radius: radius)
        path.addArc(tangent1End: CGPoint(x: right, y: top), tangent2End: CGPoint(x: right, y: foot), radius: radius)
        path.addArc(tangent1End: CGPoint(x: right, y: foot), tangent2End: CGPoint(x: rect.maxX + 1, y: foot), radius: flare)
        if covering {
            path.addLine(to: CGPoint(x: rect.maxX + 1, y: foot + 1.5))
            path.addLine(to: CGPoint(x: rect.minX - 1, y: foot + 1.5))
            path.closeSubpath()
        }
        return path
    }
}


/// Text colours inside the speech box: on the cream parchment (`DebugLaunch.parchmentDialogue`) the glass's
/// gold, dim and orange were all but invisible (the user, 2026-12-03, the Fallen Star's "Lv 150" line), so
/// there they're dark versions, each at least 4.5 : 1 against the parchment (measured: gold 5.8, dim 5.8,
/// orange 5.4, green 5.6); in the classic glass window, the glass's own.
enum SpeechInk {
    private static var parchment: Bool { DebugLaunch.parchmentDialogue }
    // The speech window's paper (direction B) takes the paper's own (`PaperInk`).
    static var gold: PaperInk { parchment ? .fixed(Color(red: 0.48, green: 0.33, blue: 0)) : HUDStyle.textGold }
    static var dim: PaperInk { parchment ? .fixed(Color(red: 0.42, green: 0.34, blue: 0.25)) : HUDStyle.textDim }
    static var orange: PaperInk { parchment ? .fixed(Color(red: 0.66, green: 0.24, blue: 0)) : HUDStyle.textOrange }
    static var green: PaperInk { parchment ? .fixed(Color(red: 0.12, green: 0.42, blue: 0.16)) : HUDStyle.textGreen }
}

/// Where the speech window is, so its close button in the kit's frame (`FairyFrame`) is drawn over the character.
private struct SpeechWindowKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}
