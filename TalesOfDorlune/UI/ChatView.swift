import SwiftUI

/// The map's chat window: everything adventurers, villagers and NPCs have said here, the game's
/// announcements, and a box to say something yourself (someone might answer).
struct ChatView: View {
    let session: GameSession
    let onSay: (String) -> Void
    let onClose: () -> Void
    /// A whisper to another real player (`OnlineChat`): the text, their id and name.
    var onWhisper: (String, String, String) -> Void = { _, _, _ in }
    /// For an adventurer's profile, opened over the chat from their face or name.
    var coordinator: GameCoordinator? = nil
    /// An emote picked by the box (`Emote`): popped over your head on the map.
    var onEmote: (Emote) -> Void = { _ in }
    /// The emotes laid out over the box, to pick one.
    @State private var showsEmotes = DebugLaunch.chatEmotes
    /// The adventurer whose profile is open over the chat.
    @State private var profile: Adventurer?
    /// How far down the list's foot is in the scroll view, and how tall the scroll view is: whether
    /// the latest line is in sight (`atLatest`).
    @State private var footY: CGFloat = 0
    @State private var shownHeight: CGFloat = 0
    /// Lines said since you scrolled up from the latest, counted on the button back down.
    @State private var unseen = 0
    /// Whether you're following the latest: at the foot when the last line came in, and not scrolled
    /// up since. Kept apart from `atLatest`, which a new line pushing the foot down turns false for a
    /// moment: read then, a line that came in while you were at the latest was counted, not shown
    /// (Jurgen, 2026-12-08: at the bottom, a new message must scroll into sight).
    @State private var following = true
    /// While the list is being taken down to a new line, so the foot's moving doesn't count as you
    /// scrolling up.
    @State private var catchingUp = false
    @State private var draft = ""
    /// The player you're whispering to, picked by tapping their name (`ChatLineView.onWhisper`): what
    /// you type goes only to them until you clear it.
    @State private var whisperTo: (id: String, name: String)?
    @FocusState private var typing: Bool
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)

            VStack(spacing: 0) {
                // No dot after Chat before you're in a land (the design review, 2026-12-04: "Chat ·").
                WindowTitle(session.mapName.isEmpty ? L("Chat") : L("Chat · {map}", ["map": session.mapName]), onClose: onClose)
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                        LazyVStack(alignment: .leading, spacing: 6) {
                            // Only what people say is here (2026-12-04), so a quiet map's chat can be empty.
                            if session.chat.isEmpty {
                                EmptyNote(L("No one has said anything here yet. Say hello!"))
                            }
                            ForEach(session.chat) { line in
                                ChatLineView(line: line, onProfile: { person in
                                    withAnimation(ModalMotion.fade) { profile = person }
                                }, onWhisper: { id, name in
                                    withAnimation(.easeOut(duration: 0.2)) { whisperTo = (id, name) }
                                    typing = true
                                })
                                .id(line.id)
                            }
                        }
                        // The list's foot, to tell whether you've scrolled up from the latest. Outside the
                        // lazy stack, so it's always there to measure and scroll to (inside it, once
                        // scrolled out of a small screen it went stale and the chat stopped following).
                        Color.clear
                            .frame(height: 1)
                            .id(Self.foot)
                            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.scroll)).minY } action: { footY = $0 }
                        }
                        .padding(HUDStyle.windowInset)
                    }
                    .coordinateSpace(name: Self.scroll)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { shownHeight = $0 }
                    // What you type stands over the bottom of the lines, which scroll on under it (`composer`).
                    .safeAreaInset(edge: .bottom, spacing: 0) { composer(reader) }
                    .animation(.easeOut(duration: 0.2), value: atLatest)
                    // Short, it starts at the top (anchored to the bottom, a few lines sat at the foot
                    // under empty glass); opened, and as lines come in, it shows the latest (the user,
                    // 2026-11-16: "The chat should start from the top here. Then when new messages come
                    // in, it stays pinned at the latest").
                    .onAppear {
                        if DebugLaunch.chatAtTop {
                            following = false
                            if let first = session.chat.first?.id { reader.scrollTo(first, anchor: .top) }
                        } else {
                            reader.scrollTo(Self.foot, anchor: .bottom)
                        }
                    }
                    .onChange(of: session.chat.last?.id) {
                        session.unreadChat = 0
                        // Only while you're at the latest: scrolled up to read, a new line doesn't pull
                        // you down, it's counted on the button back down (the user, 2026-11-16); what
                        // you say yourself does take you down.
                        let yours = session.chat.last?.kind == .you
                        guard following || yours else {
                            unseen += 1
                            return
                        }
                        followLatest(reader)
                    }
                    .onChange(of: atLatest) { _, latest in
                        if latest {
                            unseen = 0
                            following = true
                        } else if !catchingUp {
                            following = false
                        }
                    }
                }
                .frame(maxHeight: .infinity)

            }
            // As big as the menu's windows (playtesting 2026-10-25: "Make the chat modal the same size as
            // the other modals"): out to the HUD's own margins (`HUDMargins`).
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gameWindow()
            .popIn()
            .padding(.horizontal, HUDMargins.side)
            .padding(.top, HUDMargins.side)
            .padding(.bottom, HUDMargins.bottom(onItsSide: verticalSizeClass == .compact))
            .ignoresSafeArea(.container, edges: HUDMargins.bottomEdge(onItsSide: verticalSizeClass == .compact))
        }
        // Their profile over the chat, which shows again as it closes (the user, 2026-11-16: "When
        // tapping on the name and avatar, it should open their profile above the chat").
        .overlay {
            if let person = profile, let coordinator {
                ProfileWindow(coordinator: coordinator, person: person) {
                    withAnimation(ModalMotion.fade) { profile = nil }
                }
                .modalFade()
            }
        }
        .onAppear { session.unreadChat = 0 }
    }

    /// What you type and Send, over the bottom of the lines on a blur that fades in from above (the
    /// user, 2026-11-16: "There should be a progressive gradient blur behind the chat composer"), and,
    /// scrolled up from the latest, a button back down over Send with how many lines came in since.
    private func composer(_ reader: ScrollViewProxy) -> some View {
        VStack(spacing: 10) {
            if showsEmotes { emotes }
            if let whisperTo { whisperChip(whisperTo.name) }
            HStack(spacing: 8) {
            Button {
                showsEmotes.toggle()
            } label: {
                Group {
                    // The bubble an emote pops up in, as it looks over your head.
                    if let picture = Emote.happy.bubble ?? Emote.happy.image {
                        Image(uiImage: picture).resizable().scaledToFit().frame(width: 24, height: 22)
                    }
                }
                .frame(width: 38, height: 38)
                // Style A's glossy round (the user, 2026-12-03), a shade darker while the emotes are open.
                .background(GameRoundTile(tint: RoundTile.commandTint, size: 38) { EmptyView() }
                    .brightness(showsEmotes ? RoundTile.pressedDarken : 0))
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityLabel(L("Emotes"))
            TextField(whisperTo == nil ? L("Say something…") : L("Whisper…"), text: $draft)
                .font(HUDStyle.font(13))
                .foregroundStyle(HUDStyle.text)
                .tint(HUDStyle.gold)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                // A white field in a honey line (direction B, the user, 2026-12-05).
                .background(Capsule().fill(HUDStyle.cardTop).overlay(Capsule().strokeBorder(HUDStyle.paperLine, lineWidth: 2)))
                .focused($typing)
                .submitLabel(.send)
                .onSubmit(send)
            Button(action: send) {
                IconImage(.arrowRight, size: 18)
                    .foregroundStyle(PaperInk.fixed(HUDStyle.cream))
                    .frame(width: 38, height: 38)
                    // Style A's glossy round (the user, 2026-12-03: every button glossy).
                    .background(GameRoundTile(tint: RoundTile.commandTint, size: 38) { EmptyView() })
            }
            .buttonStyle(RoundTilePressStyle())
            .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityLabel(L("Send"))
            }
        }
        .animation(.easeOut(duration: 0.2), value: showsEmotes)
        .padding(HUDStyle.windowInset)
        .background(alignment: .bottom) {
            // Blurred under the bar, fading out above it, in the window's own blue (the user,
            // 2026-11-17: the material alone was a grey haze over the glass).
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(LinearGradient(colors: [HUDStyle.glassFoot.opacity(0.7), HUDStyle.glassFoot.opacity(0.94)], startPoint: .top, endPoint: .bottom))
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.4),
                                             .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom))
                .padding(.top, -28)
                .allowsHitTesting(false)
        }
        // Scrolled up, a button back down to the latest, over Send (the user, 2026-11-16: "When scrolling
        // up in the chat, there should be an arrow down button in the bottom right (aligned with the
        // send button)"), with how many lines came in since.
        .overlay(alignment: .topTrailing) {
            if !atLatest {
                // A chevron pointing down on the round brown button (Jurgen, 2026-12-08: the arrow over
                // a tray read as save or download).
                Button {
                    SoundEffects.shared.play(.tap, volume: 0.7)
                    followLatest(reader)
                } label: {
                    IconImage(.chevronDown, size: 20)
                        .foregroundStyle(PaperInk.fixed(HUDStyle.cream))
                        .shadow(color: .black.opacity(0.6), radius: 0, x: 0, y: 1.5)
                        .frame(width: 44, height: 44)
                        .background(GameRoundTile(tint: RoundTile.commandTint, size: 44) { EmptyView() })
                        .contentShape(Circle())
                }
                .buttonStyle(RoundTilePressStyle())
                .accessibilityLabel(L("Latest messages"))
                .overlay(alignment: .topTrailing) {
                    if unseen > 0 {
                        CountBadge(count: unseen)
                            .offset(x: 6, y: -6)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.trailing, HUDStyle.windowInset - 3)
                .offset(y: -52)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
                .accessibilityValue(unseen > 0 ? "\(unseen)" : "")
            }
        }
    }

    /// The emotes to pick from, five to a row, each its own picture (the user, 2026-11-17: "Can we add these
    /// emote/reactions features to the game?"): one tapped closes the chat and pops over your head.
    private var emotes: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
            ForEach(Emote.allCases) { emote in
                Button {
                    // The window goes first, then the emote: behind it you never saw the one
                    // you'd sent (the user, 2026-11-17).
                    showsEmotes = false
                    onClose()
                    onEmote(emote)
                } label: {
                    if let glyph = emote.pickerGlyph {
                        // The cartoon glyph alone, 32 points in its 48 × 40 cell, as drawn.
                        Image(uiImage: glyph)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFit()
                            .frame(width: 32, height: 32)
                            .frame(width: 48, height: 40)
                            .contentShape(Rectangle())
                    } else if let picture = emote.bubble ?? emote.image {
                        Image(uiImage: picture)
                            .frame(width: 48, height: 40)
                    }
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityLabel(emote.label)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 14).fill(HUDStyle.ink.opacity(0.55)))
        .offPaper()
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    /// Who you're whispering to, over the box, with a cross to go back to the land's chat.
    private func whisperChip(_ name: String) -> some View {
        HStack(spacing: 6) {
            IconImage(.talk, size: 12)
            Text(L("Whisper to {name}", ["name": name]))
                .font(HUDStyle.font(12))
                .lineLimit(1)
            Button {
                withAnimation(.easeOut(duration: 0.2)) { whisperTo = nil }
            } label: {
                IconImage(.close, size: 10)
                    .frame(width: 34, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("Stop whispering"))
        }
        .foregroundStyle(PaperInk.fixed(HUDStyle.cream))
        .padding(.leading, 12)
        .frame(height: 30)
        .background(Capsule().fill(HUDStyle.rosePink))
        .frame(maxWidth: .infinity, alignment: .leading)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    /// Down to the latest line, once it's laid out (scrolled to in the same update, a line just come
    /// in wasn't there yet to scroll to), following it from then on.
    private func followLatest(_ reader: ScrollViewProxy) {
        following = true
        catchingUp = true
        unseen = 0
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.25)) { reader.scrollTo(Self.foot, anchor: .bottom) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { catchingUp = false }
        }
    }

    /// The list's foot, the last thing in it: what the chat scrolls to for the latest.
    private static var foot: String { "ChatView.foot" }

    /// The scroll view, for where the list's foot is in it.
    private static var scroll: String { "ChatView.scroll" }

    /// Whether the latest line is in sight: the list's foot no lower than the scroll view's own,
    /// give or take a line's worth.
    private var atLatest: Bool { shownHeight <= 0 || footY <= shownHeight + 60 }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if let whisperTo {
            onWhisper(String(text.prefix(80)), whisperTo.id, whisperTo.name)
        } else {
            onSay(String(text.prefix(80)))
        }
        draft = ""
    }
}

struct ChatLineView: View {
    let line: GameSession.ChatLine
    /// An adventurer's face or name tapped: their profile.
    var onProfile: (Adventurer) -> Void = { _ in }
    /// A real player's face or name tapped: whisper to them (their id and name).
    var onWhisper: (String, String) -> Void = { _, _ in }

    private var color: Color {
        switch line.kind {
        case .you: HUDStyle.gold
        case .adventurer: HUDStyle.adventurer
        case .villager: HUDStyle.cream
        case .npc: HUDStyle.green
        case .system: HUDStyle.dim
        case .announcement: HUDStyle.gold
        case .notice: ChatLineView.color(of: line.tone ?? .system)
        case .player: HUDStyle.skyBlue
        case .whisper: HUDStyle.rosePink
        }
    }

    /// A notice's colour, by its kind of news: as the HUD's toasts mark it (`WorldHUD`).
    static func color(of tone: GameSession.LogLine.Kind) -> Color {
        switch tone {
        case .system: HUDStyle.nameYellow
        case .quest: Color(red: 0.55, green: 0.95, blue: 1)
        case .battle: .white
        case .reward: HUDStyle.green
        case .announcement: HUDStyle.gold
        }
    }

    /// A notice's mark, by its kind of news.
    static func icon(of tone: GameSession.LogLine.Kind) -> GameIcon {
        switch tone {
        case .system: .sparkles
        case .quest: .star
        case .battle: .sword
        case .reward: .gift
        case .announcement: .sparkles
        }
    }

    var body: some View {
        switch line.kind {
        case .system:
            ruled {
                Text(line.text)
                    .font(HUDStyle.body(11))
                    .foregroundStyle(PaperInk.matching(color))
                    .multilineTextAlignment(.center)
            }
        case .announcement:
            // The game's own notices: a gold banner, apart from what people say.
            // Centred on a soft gold plate, no rim, as round as the window's cards (the user, 2026-11-16).
            HStack(alignment: .top, spacing: 7) {
                IconImage(.sparkles, size: 14)
                    .foregroundStyle(HUDStyle.textGold)
                Text(line.text)
                    .font(HUDStyle.body(12))
                    .foregroundStyle(HUDStyle.textGold)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .center)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(HUDStyle.gold.opacity(0.15)))
            .accessibilityElement(children: .combine)
            .accessibilityLabel(L("Announcement: {text}", ["text": line.text]))
        case .notice:
            // What happened to you lately, toasted on the map first.
            ruled {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    IconImage(ChatLineView.icon(of: line.tone ?? .system), size: 11)
                        .foregroundStyle(PaperInk.matching(color))
                    Text(line.text)
                        .font(HUDStyle.body(11))
                        .foregroundStyle(PaperInk.matching(color))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        case .you, .adventurer, .villager, .npc, .player, .whisper:
            // Their face, then their name, BOT after it and the time at the right, and what they said
            // under it (the user, 2026-11-16). An adventurer's face and name open their profile.
            HStack(alignment: .top, spacing: 8) {
                who { ChatFace(art: line.art, namedNPC: line.kind == .npc, size: 30) }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        who {
                            Text(line.speaker)
                                .font(HUDStyle.font(12))
                                .foregroundStyle(PaperInk.matching(color))
                                .lineLimit(1)
                        }
                        if let badge = line.badge {
                            NameBadge(badge: badge)
                        }
                        Spacer(minLength: 6)
                        Text(line.time, format: .dateTime.hour().minute())
                            .font(HUDStyle.font(10))
                            .foregroundStyle(HUDStyle.textDim)
                            .monospacedDigit()
                    }
                    Text(line.text)
                        .font(HUDStyle.body(12))
                        .foregroundStyle(HUDStyle.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.vertical, 3)
            .accessibilityElement(children: .combine)
        }
    }

    /// What happened, not said by anyone (`.system`, `.notice`): centred between two thin rules in its
    /// own colour, running out to the window's sides (the user, 2026-11-16: "add horizontal lines left
    /// and right of those labels").
    private func ruled<Label: View>(@ViewBuilder _ label: () -> Label) -> some View {
        HStack(spacing: 8) {
            rule
            label().layoutPriority(1)
            rule
        }
        .frame(maxWidth: .infinity)
    }

    private var rule: some View {
        color.opacity(0.22).frame(minWidth: 12, maxWidth: .infinity).frame(height: 1)
    }

    /// Their face or name: a button to their profile, for an adventurer.
    @ViewBuilder
    private func who<Label: View>(@ViewBuilder _ label: () -> Label) -> some View {
        if let person = line.adventurer {
            Button { onProfile(person) } label: { label() }
                .buttonStyle(.plain)
                .accessibilityLabel(L("{name}'s stats", ["name": person.name]))
        } else if let id = line.onlineID, let name = line.onlineName {
            Button { onWhisper(id, name) } label: { label() }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Whisper to {name}", ["name": name]))
        } else {
            label()
        }
    }
}

/// Someone's face by what they said in the chat: their picture's head in a small round, as a quest
/// giver's is (`GiverFace`); a plain round for someone with no picture.
private struct ChatFace: View {
    let art: String?
    let namedNPC: Bool
    let size: CGFloat

    var body: some View {
        Group {
            if let art {
                let library = ArtLibrary.shared
                AvatarImage(image: namedNPC ? library.npcAvatar(art) : library.face(art), size: size, inset: size * 0.08)
            } else {
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .background(Circle().fill(HUDStyle.portrait.opacity(0.9)))
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(HUDStyle.bevel, lineWidth: 1.5))
    }
}
