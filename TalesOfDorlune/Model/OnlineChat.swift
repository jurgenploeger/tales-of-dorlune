import Combine
import CryptoKit
import Foundation
import StreamChat

/// Chat with real players, over Stream (getstream.io; Jurgen, 2026-12-07: "Start applying Stream's Chat
/// and Moderation SDK to the game", for a demo). Two kinds of talk, both in the Chat window beside the
/// game's own adventurers and villagers:
/// - **The land's chat**: one public channel per land (`livestream:land-<map id>`, made on the server
///   ahead), joined as you walk into the land and left as you walk out. What other players say there
///   comes in as `.player` lines.
/// - **Whispers**: one-to-one messages with another player (`messaging:dm-<a>-<b>`), as MMOs have them:
///   tap a player's name in the chat to whisper to them; theirs to you come in as `.whisper` lines.
///
/// Moderation runs on Stream's side (the app's moderation policies `chat:livestream` and
/// `chat:messaging`): a message it stops (`bounce`) never reaches anyone, and you're told so. The
/// game's own word filter (`ChatFilter`) still stars words out before anything is sent.
///
/// A demo: players sign in with development tokens (the Stream app has auth checks off), as their hero,
/// one Stream user per hero (`userID`). Off without a key in the build (`StreamAPIKey` in Info.plist),
/// in unit tests and with the debug flag `offlinechat`.
@MainActor
final class OnlineChat {
    static let shared = OnlineChat()

    /// The game's session, for the chat's lines; set as a game starts (`GameCoordinator`).
    weak var session: GameSession?

    private var client: ChatClient?
    private var me: UserId?
    /// The land's channel you're in, and the land's id.
    private var land: LivestreamChat?
    private var landID: String?
    /// The land's channel for sending: a `Chat` answers with the server's own copy of the message,
    /// so a message moderation stopped says so (a `LivestreamChat` only gives back its local id).
    private var landSender: Chat?
    private var watching: AnyCancellable?
    private var events: [AnyCancellable] = []
    /// Whisper channels opened this session, by the other player's id.
    private var whispers: [UserId: Chat] = [:]
    /// Messages already shown (from the land's list, or an event), so none shows twice.
    private var shown: Set<MessageId> = []
    /// Our own messages already checked for moderation.
    private var checked: Set<MessageId> = []
    /// Whether the connection is up (the Chat window says when it isn't).
    private(set) var isOnline = false

    private init() {}

    /// The Stream app's key, from the build (Config/Local.xcconfig `STREAM_API_KEY`); nil: chat stays offline.
    static var apiKey: String? {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil,
              !DebugLaunch.offlineChat,
              let key = Bundle.main.object(forInfoDictionaryKey: "StreamAPIKey") as? String,
              !key.isEmpty, !key.hasPrefix("$(") else { return nil }
        return key
    }

    /// The Stream user for this hero on this phone: an id of its own per install and save, so two
    /// phones' first saves are never the same player.
    static func userID(slot: String?) -> String {
        let defaults = UserDefaults.standard
        let install: String
        if let saved = defaults.string(forKey: "onlineChatInstall") {
            install = saved
        } else {
            install = String(UUID().uuidString.lowercased().prefix(8))
            defaults.set(install, forKey: "onlineChatInstall")
        }
        let save = (slot ?? "main").lowercased().filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        return "p-\(install)-\(save.prefix(40))"
    }

    // MARK: - Signing in

    /// Signs in as `session`'s hero (their name, race and look, so other players see their face), or
    /// switches to them from another hero.
    func start(_ session: GameSession) {
        self.session = session
        guard let key = Self.apiKey else { return }
        let hero = session.data.hero
        let id = Self.userID(slot: session.data.slot)
        if me == id, client != nil { return }
        let previous = client
        var config = ChatClientConfig(apiKeyString: key)
        config.isLocalStorageEnabled = false
        config.staysConnectedInBackground = false
        let client = ChatClient(config: config)
        self.client = client
        me = id
        land = nil
        landID = nil
        landSender = nil
        whispers = [:]
        shown = []
        let look = hero.look ?? .standard
        var extra: [String: RawJSON] = [
            "race": .string(hero.raceID), "class": .string(hero.classID), "level": .number(Double(hero.level)),
            "hair": .string(look.hair), "outfit": .string(look.outfit), "skin": .string(look.skin),
        ]
        if let gender = look.gender { extra["gender"] = .string(gender) }
        if let style = look.style { extra["style"] = .string(style) }
        let info = UserInfo(id: id, name: hero.name, extraData: extra)
        // The land the game is in, until the scene says it's arrived in one (`enter`).
        if pendingLand == nil || pendingLand?.id != session.data.mapID, let map = Content.shared.map(session.data.mapID) {
            pendingLand = (map.id, map.name)
        }
        listen(to: client)
        Task {
            await previous?.disconnect()
            do {
                try await client.connectUser(userInfo: info, token: .development(userId: id))
                guard self.client === client else { return }
                isOnline = true
                print("💬 ONLINE chat: signed in as \(id)")
                if let pending = pendingLand { enter(land: pending.id, named: pending.name) }
            } catch {
                print("💬 ONLINE chat: couldn't sign in: \(error)")
            }
        }
    }

    /// Signs out (back to the title screen).
    func stop() {
        let client = client
        self.client = nil
        me = nil
        land = nil
        landID = nil
        landSender = nil
        whispers = [:]
        watching = nil
        events = []
        isOnline = false
        Task { await client?.disconnect() }
    }

    // MARK: - The land's chat

    private var pendingLand: (id: String, name: String)?

    /// You've walked into a land: its chat, and the last few things said in it.
    func enter(land id: String, named name: String) {
        pendingLand = (id, name)
        print("💬 ONLINE chat: enter \(id), online \(isOnline)")
        guard let client, isOnline, landID != id else { return }
        let old = land
        landID = id
        let chat = client.makeLivestreamChat(for: ChannelId(type: .livestream, id: "land-\(id)"))
        land = chat
        landSender = nil
        watching = nil
        Task {
            try? await old?.stopWatching()
            do {
                try await chat.get()
                try await chat.watch()
                guard land === chat else { return }
                print("💬 ONLINE chat: watching land-\(id), \(chat.state.messages.count) messages")
                #if DEBUG
                if let line = DebugLaunch.chatSay, let session {
                    session.postChat(line, from: session.data.hero.name, kind: .you)
                    say(line)
                }
                if let user = DebugLaunch.chatWhisper { whisper("Hello from the game, a test whisper!", to: user, named: user) }
                #endif
                // The last few said before you came, then everything as it's said.
                watching = chat.state.$messages.sink { [weak self] messages in
                    Task { @MainActor in self?.receive(messages, in: id) }
                }
            } catch {
                print("💬 ONLINE chat: couldn't join land-\(id): \(error)")
            }
        }
    }

    /// What's in the land's channel: new lines from other players into the chat, and whether any of
    /// yours was stopped by moderation.
    private func receive(_ messages: [ChatMessage], in id: String) {
        guard id == landID else { return }
        let recent = messages.sorted { $0.createdAt < $1.createdAt }.suffix(12)
        for message in recent {
            if message.author.id == me {
                checkModeration(message)
                continue
            }
            guard message.type == .regular, message.deletedAt == nil, shown.insert(message.id).inserted else { continue }
            show(message, kind: .player)
        }
    }

    /// Says `text` in the land's chat (already through `ChatFilter`).
    func say(_ text: String) {
        guard let client, let landID, isOnline else { return }
        Task {
            do {
                let sender: Chat
                if let open = landSender {
                    sender = open
                } else {
                    sender = client.makeChat(for: ChannelId(type: .livestream, id: "land-\(landID)"))
                    try await sender.get(watch: false)
                    landSender = sender
                }
                let sent = try await sender.sendMessage(with: text)
                shown.insert(sent.id)
                checkModeration(sent)
            } catch {
                print("💬 ONLINE chat: couldn't send: \(error)")
            }
        }
    }

    // MARK: - Whispers

    /// Whispers `text` to another player.
    func whisper(_ text: String, to user: UserId, named name: String) {
        guard let client, let me, isOnline else { return }
        session?.postChat(text, from: L("To {name}", ["name": name]), kind: .whisper, onlineID: user, onlineName: name,
                          art: GameSession.heroArt)
        Task {
            do {
                let chat: Chat
                if let open = whispers[user] {
                    chat = open
                } else {
                    chat = try client.makeChat(with: ChannelId(type: .messaging, id: Self.whisperChannel(me, user)), members: [user])
                    try await chat.get(watch: true)
                    whispers[user] = chat
                }
                let sent = try await chat.sendMessage(with: text)
                shown.insert(sent.id)
                // The server's moderation answers in the message itself: stopped, it says so.
                checkModeration(sent)
            } catch {
                print("💬 ONLINE chat: couldn't whisper: \(error)")
                session?.post(L("Your whisper couldn't be sent."), .system)
            }
        }
    }

    /// The one channel two players whisper in, whoever starts: a hash of their two ids, as both
    /// together run past a channel id's 64 characters.
    static func whisperChannel(_ a: UserId, _ b: UserId) -> String {
        let pair = [a, b].sorted().joined(separator: "|")
        let digest = SHA256.hash(data: Data(pair.utf8)).map { String(format: "%02x", $0) }.joined()
        return "dm-" + digest.prefix(32)
    }

    // MARK: - Events

    /// New messages wherever you are a member (whispers to you), and moderation's answers to yours.
    private func listen(to client: ChatClient) {
        events = [
            client.subscribe(toEvent: MessageNewEvent.self) { [weak self] event in
                let message = event.message, cid = event.cid
                Task { @MainActor in self?.incoming(message, in: cid) }
            },
            client.subscribe(toEvent: NotificationMessageNewEvent.self) { [weak self] event in
                let message = event.message, cid = event.cid
                Task { @MainActor in self?.incoming(message, in: cid) }
            },
        ]
    }

    private func incoming(_ message: ChatMessage, in cid: ChannelId) {
        guard cid.type == .messaging else { return }
        if message.author.id == me {
            checkModeration(message)
            return
        }
        guard message.type == .regular, shown.insert(message.id).inserted else { return }
        show(message, kind: .whisper)
    }

    /// A message of yours the moderation stopped (bounced) or took down: say so, once.
    private func checkModeration(_ message: ChatMessage) {
        let action = message.moderationDetails?.action
        let stopped = message.type == .error || action == .bounce || action == .remove
        guard stopped, checked.insert(message.id).inserted else { return }
        print("💬 ONLINE chat: moderation stopped \(message.id)")
        session?.post(L("That message wasn't sent: keep the chat friendly!"), .system)
        session?.postChat(L("Not sent: {text}", ["text": message.moderationDetails?.originalText ?? message.text]),
                          from: "", kind: .system)
    }

    /// Another player's message as a line in the chat, with their face drawn from their hero's look.
    private func show(_ message: ChatMessage, kind: GameSession.ChatLine.Kind) {
        let author = message.author
        let name = author.name ?? L("Adventurer")
        let art = Self.art(of: author)
        let speaker = kind == .whisper ? L("Whisper from {name}", ["name": name]) : name
        session?.postChat(message.text, from: speaker, kind: kind, onlineID: author.id, onlineName: name, art: art, at: message.createdAt)
    }

    /// A player's face: their hero's race and look, as they signed in with (`start`).
    private static func art(of user: ChatUser) -> String? {
        func text(_ key: String) -> String? {
            if case let .string(value)? = user.extraData[key] { return value }
            return nil
        }
        guard let race = text("race"), let hair = text("hair"), let outfit = text("outfit"), let skin = text("skin") else { return nil }
        let content = Content.shared
        guard content.races.contains(where: { $0.id == race }) else { return nil }
        let look = Look(hair: hair, outfit: outfit, skin: skin, gender: text("gender"), style: text("style"))
        return GameSession.registerPerson(race: race, look: look)
    }
}
