import CoreGraphics
import Foundation
import Observation

/// The tag next to someone's name: BOT for the computer-run adventurers.
nonisolated enum PlayerBadge: String, Sendable {
    case bot = "BOT"

    /// The tag as shown over a name and in the chat.
    var title: String {
        switch self {
        case .bot: L("BOT")
        }
    }
}

/// The player's progress: hero, companions, bag, quests. All rules for levelling,
/// equipment, class choice and quests live here; the scenes and UI just call in.
@Observable
final class GameSession {
    /// Like Fairyland Online, a handful of companions; catch a sixth and one has to stay behind.
    static let maxPets = 5
    /// A newly caught companion waiting for room in a full party.
    var pendingPet: Pet?
    /// The adventurer you're standing next to (the HUD shows their card).
    var nearbyAdventurer: Adventurer?
    /// Everyone travelling together with them, whoever leads first (`Crowd.group`): just them on
    /// their own, no one with no one near.
    var nearbyGroup: [Adventurer] = []
    /// How many travel together with them, them among them: 1 on their own.
    var nearbyGroupSize: Int { max(1, nearbyGroup.count) }
    /// Who leads the adventurer you're next to, when they travel with others.
    var nearbyLeader: Adventurer? { nearbyGroup.count > 1 ? nearbyGroup.first : nil }
    /// Whether you can challenge `adventurer` to a duel: on their own, or leading their party, and
    /// then the duel is with the whole party (playtesting 2026-11-14: "You can only challenge the
    /// leader of another party for a duel").
    func canChallenge(_ adventurer: Adventurer) -> Bool {
        guard let leader = nearbyLeader, nearbyGroup.contains(where: { $0.id == adventurer.id }) else { return true }
        return leader.id == adventurer.id
    }
    /// The adventurers' party you've joined (`askToJoin`), if any: you follow them about, and they
    /// fight beside you.
    var joinedParty: JoinedParty?
    /// Who said no to partying up lately, and till when they'd say no again (`askAlong`, `askToJoin`).
    @ObservationIgnored var declinedUntil: [UUID: Date] = [:]
    /// Guests who just left your party (`leaveParty`): gone from your list, but still about, so the
    /// map keeps them there for you to ask along again.
    @ObservationIgnored var partedGuests: [UUID: Adventurer] = [:]
    /// When the party you've joined heads off on its own (`passPartyTime`).
    @ObservationIgnored var joinedUntil: Date = .distantFuture
    /// Since when the game's been closed or in the background, till `passPartyTime` next looks (from
    /// launch, the whole time before it): whoever's time with you ran out then leaves quietly, with no
    /// line in the chat for each (the user, 2026-11-20). Set by `wentAway`.
    @ObservationIgnored var awaySince: Date? = .distantPast
    /// Whether the weaver has a cape for you (`capesWaiting`), as of the last time a milestone could
    /// have been met (`checkTitles`) or a cape was woven: the "!" over her, without working out every
    /// cape's progress each frame.
    var capeReady = false
    /// Adventurers walking around near you on this map: only they can be invited along.
    var adventurersAround: Set<UUID> = []
    /// Up to four friends can travel with you, a party of five, each with their companion. (In a
    /// battle, friends take ids 2…5 and their companions 6…9, below the monsters' 10 and up.)
    static let maxAllies = 4

    var data: SaveData
    /// Name of the map the player is on, for the HUD.
    var mapName = ""
    /// NPC close enough to talk to, for the HUD's Talk button.
    var nearbyNPC: String?
    /// What you lost, lying near enough to pick up (`LostPile`), for the HUD's Pick up button.
    var nearbyPile: UUID?
    /// An adventurer's offer for something you've put up for trade, waiting for your answer
    /// (`GameSession+TradeList`).
    var pendingBid: Bid?
    /// Whether its window is open: the buyer walks up, and the HUD's Trade button opens it (the user,
    /// 2026-11-25: "they come up to me and a button should appear to open the trading modal").
    var bidOpen = false
    /// The tile the hero stands on, for the minimap.
    var mapCell = GridPoint(col: 0, row: 0)
    /// Everyone else on this map, as dots on the minimap.
    var minimapDots: [MinimapDot] = []
    /// Who does what on this map, as icons on the minimap.
    var minimapMarks: [MinimapMark] = []
    /// The light over the land you're in, the colour the map is multiplied by (`Sky.tint`): the
    /// minimap's map takes it too, so it darkens at dusk and night as the land does (the user,
    /// 2026-11-16: "When it's evening, also update the mini map at the top with the same colors").
    var skyTint = SkyTint.day

    struct SkyTint: Equatable {
        var r, g, b: Double
        static let day = SkyTint(r: 1, g: 1, b: 1)
    }

    /// Someone else on the minimap: an adventurer, a friend you've made, a red-named one looking for
    /// a fight, a friend in your party, or one of the folk who live there (villagers and locals).
    struct MinimapDot: Hashable {
        enum Kind { case adventurer, friend, hostile, party, folk }
        let cell: GridPoint
        let kind: Kind

        /// An adventurer's dot: red-named, in the party you've joined, a friend, or anyone.
        static func kind(of adventurer: Adventurer, friends: Set<UUID>, party: Set<UUID>) -> Kind {
            if adventurer.hostile { return .hostile }
            if party.contains(adventurer.id) { return .party }
            return friends.contains(adventurer.id) ? .friend : .adventurer
        }
    }

    /// Someone with a job, as an icon on the minimap (like RuneScape's): a quest giver (with a quest
    /// for you, or one to hand in), the healer, the shop, the smith, the weaver, a guild, a chest
    /// still to open, a boss still to beat, and a cave's stairs down or up.
    struct MinimapMark: Hashable {
        /// `lost`: what you lost when you fell, where it lies (`LostPile`).
        enum Kind { case quest, questNew, questReady, healer, shop, smith, weaver, barber, bank, guild, chest, stairsDown, stairsUp, waystone, lost }
        let cell: GridPoint
        let kind: Kind
        /// Whose it is (their NPC art), for their portrait on its pin (`MapPin`); none for a thing.
        var art: String? = nil
    }
    /// Recent system messages, shown Fairyland Online-style in the HUD.
    private(set) var log: [LogLine] = []
    /// When the game was last written to disk (the HUD flashes "Saved").
    private(set) var lastSaved: Date?

    struct LogLine: Identifiable {
        /// `announcement`: the game's own notices.
        enum Kind { case system, quest, battle, reward, announcement }
        let id = UUID()
        let text: String
        let kind: Kind
        let time = Date()
    }

    /// What people on this map have said: the Chat window. Starts over on each map, but for the
    /// game's announcements, which stay.
    struct ChatLine: Identifiable {
        /// `announcement`: the game's own notice of what's happening where and when
        /// (content/announcements.json). `notice`: what just happened to you (`post`: EXP won, an
        /// item found, a quest's step), shown a moment as a toast first, its `tone` its log line's.
        /// `player`: another real player in the land's online chat (`OnlineChat`); `whisper`: a private
        /// message with one (to them or from them).
        enum Kind { case you, adventurer, villager, npc, system, announcement, notice, player, whisper }
        let id = UUID()
        let speaker: String
        let text: String
        let kind: Kind
        /// BOT, next to the speaker's name.
        var badge: PlayerBadge? = nil
        /// A notice's kind of news (`LogLine.Kind`), for its colour.
        var tone: LogLine.Kind? = nil
        /// When it was said: now, or a real player's message's own time (`OnlineChat`).
        var time = Date()
        /// Who said it, for their face by it in the chat (`ChatLineView`): their picture, and an
        /// adventurer's profile, opened from it.
        var art: String? = nil
        var adventurer: Adventurer? = nil
        /// A real player's Stream user id and hero name (`OnlineChat`): their name, tapped, whispers to them.
        var onlineID: String? = nil
        var onlineName: String? = nil
    }

    private(set) var chat: [ChatLine] = []
    var unreadChat = 0

    func postChat(_ text: String, from speaker: String, kind: ChatLine.Kind, onlineID: String? = nil, onlineName: String? = nil,
                  art: String? = nil, adventurer: Adventurer? = nil, at time: Date = Date()) {
        // Adventurers are computer-run for now, and say so; real players (`OnlineChat`) don't.
        let badge: PlayerBadge? = switch kind {
        case .adventurer: .bot
        case .you, .villager, .npc, .system, .announcement, .notice, .player, .whisper: nil
        }
        // Your own lines with your face.
        let face = kind == .you ? Self.heroArt : art
        let line = ChatLine(speaker: speaker, text: text, kind: kind, badge: badge, time: time, art: face, adventurer: adventurer,
                            onlineID: onlineID, onlineName: onlineName)
        // A line said earlier (another player's, from before you came) goes in at its time, not at the end.
        if let later = chat.firstIndex(where: { $0.time > time }) {
            chat.insert(line, at: later)
        } else {
            chat.append(line)
        }
        if chat.count > 80 { chat.removeFirst(chat.count - 80) }
        if kind != .you { unreadChat += 1 }
    }

    func startChat(on mapName: String) {
        // The game's notices and what's happened to you lately stay; what people said starts over.
        // The game's notices stay; what people said starts over. No line for where you are: the chat is
        // for what people say (the user, 2026-12-04: "remove any non-chat related messages from here").
        chat = Array(chat.filter { $0.kind == .announcement }.suffix(20))
        unreadChat = 0
    }

    /// One of the game's own notices: in the chat, set apart from what people say, and the message log.
    func announce(_ text: String) {
        postChat(text, from: "", kind: .announcement)
        post(text, .announcement)
    }

    /// A rare monster sighted somewhere (an announcement): it turns up `boost` times as often on that
    /// map until `until`.
    struct Sighting {
        let mapID: String
        let monsterID: String
        let boost: Int
        let until: Date
    }

    @ObservationIgnored var sighting: Sighting?

    /// Something that just happened (`LogLine`): a toast on the map for a few seconds (`WorldHUD`;
    /// playtesting 2026-10-24: it piled up in the top-left corner), never in the chat (2026-12-04).
    /// `toast: false` for what a window has just shown (a battle's pay, on its result card).
    func post(_ text: String, _ kind: LogLine.Kind = .system, toast: Bool = true) {
        if toast {
            log.append(LogLine(text: text, kind: kind))
            if log.count > 12 { log.removeFirst(log.count - 12) }
        }
        // Not in the chat: your loot, EXP, gold, travel and zone news filled it, pushing what people said
        // off the screen (the user, 2026-12-04: "remove any non-chat related messages from here"). They
        // toast here, and a battle's pay is on its result card.
    }
    /// Last known position on the current map (saved with the game).
    @ObservationIgnored var playerPosition: CGPoint?
    /// Set by the game while you're on a map: casts a field spell like Bridge of Light. Nil on the
    /// title screen and in tests, where there's nowhere to go.
    @ObservationIgnored var onCastField: ((SkillDef) -> Void)?
    /// The same for a travel item from the bag (a Homeward Feather).
    @ObservationIgnored var onTravel: ((ItemDef) -> Void)?
    /// Set by the game while you're on a map: shows the world map in place of the window that's
    /// open, on `mapFocus` when that's set (a quest's Show on map, `QuestWindow`).
    @ObservationIgnored var onShowMap: (() -> Void)?
    /// The land (or cave) the world map opens on next, in place of where you are: `MapOverlay`
    /// takes it as it opens.
    @ObservationIgnored var mapFocus: String?
    /// A quest whose window the Quests window opens with next (the HUD's tracked quest, tapped):
    /// `MenuView` takes it as it opens.
    @ObservationIgnored var questToOpen: String?

    var content: Content { .shared }

    init(data: SaveData) {
        self.data = data
        Self.playerHair = (data.hero.look ?? .standard).hair
        if let position = data.position, position.count == 2 {
            playerPosition = CGPoint(x: position[0], y: position[1])
        }
        if self.data.hero.learnedSkills == nil {
            // Older saves learned skills automatically; keep them, and don't charge for them.
            let legacy = classSkills(upTo: data.hero.level).map(\.id)
            self.data.hero.learnedSkills = legacy
            self.data.hero.bonusSkillPoints = legacy.count
        }
        Self.moveGearToItsSlot(&self.data)
        stockBankOnce()
        returnBankedGold()
        fitBag()
        deliverQuestTreasures()
        applyLook()
    }

    /// Quest treasures you're owed: a quest finished before it gave its treasure (an older save)
    /// sends it now, once, with a note from whoever gave the quest. What came.
    @discardableResult
    func deliverQuestTreasures() -> [ItemDef] {
        var given = Set(data.questTreasuresGiven ?? [])
        var sent: [ItemDef] = []
        for quest in content.quests where data.quests[quest.id]?.state == .completed {
            for id in quest.reward.items ?? [] where content.isQuestTreasure(id) && !given.contains(id) {
                // Not while the bag is full: it waits, and comes once there's room.
                guard let item = content.item(id), hasRoom(for: [id]) else { continue }
                addItem(id)
                given.insert(id)
                sent.append(item)
                let giver = content.npc(quest.giver)?.name ?? quest.giver
                post(L("{giver} sends you {item}, for “{quest}”.", ["giver": giver, "item": item.name, "quest": quest.title]), .reward)
            }
        }
        data.questTreasuresGiven = given.sorted()
        return sent
    }

    /// Gear worn in a slot that isn't its own goes where it belongs: Speed Boots were an accessory
    /// before boots had a slot. If that slot is taken, it goes back in the bag.
    static func moveGearToItsSlot(_ data: inout SaveData) {
        for slot in ItemType.equipmentSlots {
            guard let id = data.hero.equipment[slot], let item = Content.shared.item(id), item.type != slot else { continue }
            data.hero.equipment[slot] = nil
            if ItemType.equipmentSlots.contains(item.type), data.hero.equipment[item.type] == nil {
                data.hero.equipment[item.type] = id
            } else {
                data.inventory[id, default: 0] += 1
            }
        }
    }

    static func newGame(name: String, raceID: String, look: Look = .standard) -> GameSession {
        let content = Content.shared
        let hero = Hero(
            name: name, raceID: content.appearanceRace(raceID).id, classID: "novice", level: 1, exp: 0, hp: 1, mp: 0,
            equipment: Equipment(armor: "cloth_tunic"), look: look
        )
        let data = SaveData(
            hero: hero, pets: [], activePetID: nil, gold: 30, inventory: ["potion": 3],
            quests: [:], mapID: content.startMap, position: nil, startedAt: Date()
        )
        var slotted = data
        slotted.slot = UUID().uuidString   // every new game gets its own save
        slotted.skillLevelsDoubled = true  // already on the 10-step skill scale
        slotted.skillsRefunded = true      // nothing to give back: a new game has no skills yet
        slotted.skillPointRewardsTold = true   // nothing done yet to be told of
        slotted.companionSkillPointsTold = true    // no companion yet
        slotted.levelsRescaled = true      // and on the 100-level scale (a debug level isn't stretched)
        slotted.levelsHalved = true
        slotted.giftDay = GameSession.dayKey()  // the first daily gift is tomorrow's: today has the story and the tour
        slotted.bankStocked = true         // nothing to put in the bank: a new game starts with it
        let session = GameSession(data: slotted)
        session.restoreHero()
        // Like Fairyland Online, your first companion comes from an egg in the first quest.
        return session
    }

    func save() {
        guard !isDeleted else { return }
        data.position = playerPosition.map { [Double($0.x), Double($0.y)] }
        if !seen.isEmpty { data.explored = (data.explored ?? [:]).merging(seen) { $1 } }
        tidyItemOrders()
        data.savedAt = Date()
        SaveStore.save(data)
        lastSaved = Date()
    }

    /// Set once the game is deleted, so a late autosave can't bring it back.
    private(set) var isDeleted = false

    /// Deletes this game's save for good (Settings → Danger zone).
    func deleteGame() {
        isDeleted = true
        if let slot = data.slot { SaveStore.delete(slot: slot) }
    }

    // MARK: - Looks

    /// Art id of the hero as customised: a recoloured copy of player_walk.
    static let heroArt = "hero"

    /// A whole sheet's colours (other adventurers; the hero's hood or helmet). Worn armour takes
    /// over the outfit's colours (leather, steel, silk…).
    static func rules(for look: Look, armor: ItemDef? = nil) -> [RecolorRule] {
        let options = Content.shared.appearance
        let skin: [RecolorRule] = options.skin.first { $0.id == look.skin }?.recolor ?? []
        let hair: [RecolorRule] = options.hair.first { $0.id == look.hair }?.recolor ?? []
        // Skin first (pale), then hair (saturated), then outfit (green): they never overlap.
        return skin + hair + outfitRules(for: look, armor: armor)
    }

    private static func outfitRules(for look: Look, armor: ItemDef?) -> [RecolorRule] {
        if let worn = armor?.recolor, !worn.isEmpty { return worn }
        return Content.shared.appearance.outfits.first { $0.id == look.outfit }?.recolor ?? []
    }

    /// The bald body's colours: skin and outfit. Its hair is on the hair and locks layers, so a dye
    /// leaves the rest alone (ginger boots and belts keep their colour).
    static func bodyRules(for look: Look, armor: ItemDef? = nil) -> [RecolorRule] {
        let skin: [RecolorRule] = Content.shared.appearance.skin.first { $0.id == look.skin }?.recolor ?? []
        return skin + outfitRules(for: look, armor: armor)
    }

    /// The hair and locks layers hold nothing but hair, so the hair colour's rules widen to the
    /// `hairLayer` window there: every shade of the ginger takes the colour, down to the deep red
    /// shadows and the pale tips. The outfit's rules follow for a collar showing through.
    static func hairLayerRules(for look: Look, armor: ItemDef? = nil) -> [RecolorRule] {
        let options = Content.shared.appearance
        var hair: [RecolorRule] = options.hair.first { $0.id == look.hair }?.recolor ?? []
        if let window = options.hairLayer {
            hair = hair.map { $0.within(window) }
        }
        return hair + outfitRules(for: look, armor: armor)
    }

    /// The hairstyle a hero wears: their pick, else their walk sheet's own hair (a gender's: a
    /// ponytail, braids), else their race's.
    static func style(for look: Look, race: RaceDef) -> String {
        let styles = Content.shared.appearance.styles(for: race.sheet(for: look.gender))
        if let picked = look.style, styles.contains(where: { $0.id == picked }) { return picked }
        if let own = styles.first(where: { $0.sheet == race.sheet(for: look.gender) }) { return own.id }
        return race.hair ?? styles.first?.id ?? "spiky"
    }

    /// The hero as paper-doll layers (art/sprites, made by tools/hero_layers.py): the bald body, the
    /// locks it keeps (a beard), then the hairstyle. Locks and hair take the hair colour on every
    /// shade; the body only skin and outfit. Armour with its own walk sheet for the race (items.json
    /// `sheets`) takes the body's place, its head cut off (`bareHead`) and the hero's own over it.
    /// On the head, `hat`: a festive one sits on the hair (GearOverlay.hat). One that goes with an
    /// armour (`headgear`) takes the hair's place: an armour sheet's helmet, hood or coif
    /// (`hat_<kind>_<race>`, in the skin tone and its tint) over the hair from a fifth of the way down
    /// the head (`nape_*`), so long hair, a ponytail or braids show below it, the beard on top; or a
    /// hide cloak's hood (`hood_*`, painted in its colour by GearOverlay.hood). Under the helmet the
    /// head lies over the nape, as it should facing you or side on; from behind its back view
    /// (`napeback_*`) goes over the head, or a band of scalp showed below the helmet (playtesting
    /// 2026-10-24).
    static func layers(race: RaceDef, look: Look, armor: ItemDef? = nil, hat: ItemDef? = nil) -> [ArtLayer] {
        let style = Self.style(for: look, race: race)
        let body = Self.body(race: race, look: look)
        let hair = hairLayerRules(for: look, armor: armor)
        let skin = Content.shared.appearance.skin.first { $0.id == look.skin }?.recolor ?? []
        let locks = ArtLayer(id: "locks_\(body)", recolor: hair)
        // What's on the head, and the hair still showing below it.
        var under: [ArtLayer] = []
        var back: [ArtLayer] = []
        var top = [locks, ArtLayer(id: "hair_\(style)_\(body)", recolor: hair)]
        if hat?.helmetForm != nil || hat?.hat == "waywatch_sallet" || hat?.hat == "reedguard_helm" {
            // A rigid open shell replaces the hair above the brim. The nape and beard
            // belong to the selected body and its real face stays available for blinking.
            under = [ArtLayer(id: "nape_\(style)_\(body)", recolor: hair)]
            back = [ArtLayer(id: "napeback_\(style)_\(body)", recolor: hair)]
            top = [locks]
        } else if let kind = hat?.headgear {
            if kind == "hood" {
                top = [locks, ArtLayer(id: "hood_\(body)", recolor: [])]
            } else {
                under = [ArtLayer(id: "nape_\(style)_\(body)", recolor: hair)]
                back = [ArtLayer(id: "napeback_\(style)_\(body)", recolor: hair)]
                // A dyed trim is a layer of its own over the hat (`ItemDef.trimLayer`).
                let art = "hat_\(kind)_\(race.id)"
                var worn = [ArtLayer(id: art, recolor: skin + (hat?.sheetTint(over: art) ?? []))]
                if let trim = hat?.trimLayer(over: art) { worn.append(trim) }
                top = worn + [locks]
            }
        }
        if let base = armor?.sheets?[race.id] {
            // The race's sheet, or the one fitted to this body where its head sits higher than the
            // race's collar in some frames (`RaceDef.fitted`, tools/armour_fit.py: the armour a little
            // taller there, so the shoulders meet the head). Its dyes are the race's sheet's.
            let sheet = race.fitted?.contains(body) == true ? "\(base)_fit_\(body)" : base
            var worn = [ArtLayer(id: sheet)]
            if let trim = armor?.trimLayer(over: base) { worn.append(ArtLayer(id: sheet + "_trim", recolor: trim.recolor)) }
            // Its head is cut off: the hero's own over it, in their skin tone, and their neck under it
            // (`neck_<body>`, tools/wear_art.py necks): a race's sheets are cut at its highest neck, so
            // where a body's chin sits higher than the collar the neck shows, not the ground under a
            // floating head (2026-11-04).
            if armor?.bareHead == true {
                let neck = ArtLayer(id: "neck_\(body)", recolor: skin)
                return under + [neck] + worn + [ArtLayer(id: "head_\(body)", recolor: skin)] + back + top
            }
            return [ArtLayer(id: "nape_\(style)_\(body)", recolor: hair)] + worn
        }
        return under + [ArtLayer(id: "body_\(body)", recolor: bodyRules(for: look, armor: armor))] + back + top
    }

    /// Which of the paper-doll bodies a hero wears: each gender's walk sheet has its own set, and the
    /// race's default sheet keeps the plain names (body_elf, body_elf_male).
    static func body(race: RaceDef, look: Look) -> String {
        look.gender.flatMap { race.sheets?[$0] != nil ? "\(race.id)_\($0)" : nil } ?? race.id
    }

    func equipped(_ slot: ItemType) -> ItemDef? {
        data.hero.equipment[slot].flatMap(content.item)
    }

    /// Changes whenever the hero's sprite should be redrawn (look, race or gear).
    var heroLookKey: String { Self.lookKey(for: data.hero) }

    static func lookKey(for hero: Hero) -> String {
        let gear = ItemType.equipmentSlots.map { hero.equipment[$0] ?? "-" }.joined(separator: ",")
        let look = hero.look ?? .standard
        return "\(Content.shared.appearanceRace(hero.raceID).sheet(for: look.gender))/\(look.key)/\(gear)" + (drawsCartoonHero ? "/cartoon" : "")
    }

    /// The hero in the cartoon style: always for players (`GameSettings.cartoonHero`), or debug `cartoon`;
    /// debug `nocartoon` keeps the pixel hero for captures.
    static var drawsCartoonHero: Bool {
        if DebugLaunch.cartoonHero { return true }
        return !DebugLaunch.noCartoonHero && GameSettings.cartoonHero
    }

    /// Redraws the hero everywhere after Cartoon hero (preview) is switched: the map's and the fight's
    /// sprite, the HUD's face (they follow `heroLookKey`, which `data` wakes).
    func cartoonHeroChanged() {
        applyLook()
        data.hero = data.hero
    }

    func applyLook() {
        Self.registerHero(data.hero, as: Self.heroArt)
    }

    static func townHeroFitting(race: RaceDef, look: Look, items: [ItemDef] = []) -> ChibiPreview.Fitting? {
        ChibiPreview.town.townFitting(race: race.id, body: race.sheet(for: look.gender),
                                      style: style(for: look, race: race), look: look, items: items)
    }

    /// Draws a hero exactly as the game shows them (race, gender, hairstyle, colours, worn gear)
    /// under the art id `id`: the hero in play, or a saved hero on the title screen.
    static func registerHero(_ hero: Hero, as id: String) {
        let content = Content.shared
        let complete = ItemType.equipmentSlots.allSatisfy { slot in
            hero.equipment[slot].map { content.item($0) != nil } ?? true
        }
        registerArt(id, race: content.appearanceRace(hero.raceID), look: hero.look ?? .standard,
                    armor: hero.equipment[.armor].flatMap(content.item),
                    worn: [ItemType.gloves, .boots, .necklace, .head, .legs, .accessory].compactMap { hero.equipment[$0].flatMap(content.item) },
                    cape: hero.equipment[.cape].flatMap(content.item), weapon: hero.equipment[.weapon].flatMap(content.item), isHero: true,
                    allowsTownArt: complete, key: Self.lookKey(for: hero))
    }

    /// Draws someone of `race` in `look` under the art id `id`: the hero, or another adventurer. Worn
    /// armour takes over the outfit's colours and adds its cut (or brings its own walk sheet); gloves,
    /// boots and a necklace (`worn`) show in their colours. A status cape hangs on their back, and a
    /// festive hat (`worn` too) sits on their head, over everything.
    private static func registerArt(_ id: String, race: RaceDef, look: Look, armor: ItemDef?, worn: [ItemDef] = [],
                                    cape: ItemDef? = nil, weapon: ItemDef? = nil, isHero: Bool = false, allowsTownArt: Bool = true,
                                    cartoonOutfit: String? = nil, key: String) {
        // Paused wearables (`ItemType.pausedWearables`) aren't drawn: the starter outfit instead.
        let armor = armor.flatMap { $0.isPaused ? nil : $0 }
        let worn = worn.filter { !$0.type.isPaused }
        let cape = cape.flatMap { $0.type.isPaused ? nil : $0 }
        let weapon = weapon.flatMap { $0.type.isPaused ? nil : $0 }
        let necklace = worn.first { $0.type == .necklace }
        // A festive scarf is worn as a necklace, drawn round the neck instead of a pendant.
        let scarf = necklace?.wear == "scarf" ? necklace : nil
        let pendant = scarf == nil ? necklace : nil
        let hat = worn.first { $0.type == .head }
        // A festive hat is fitted to the head; a hood that goes with a hide cloak is painted in its colour.
        let fittedHat = hat?.headgear == nil || hat?.helmetForm != nil ? hat : nil
        let hood = hat?.headgear == "hood" ? hat : nil
        let legs = worn.first { $0.type == .legs }
        var gear = GearLook(wear: armor?.wear, accent: armor?.accent, pattern: armor?.pattern,
                            cape: cape?.color, capeTrim: cape?.accent, cloak: armor?.wear == "cloak" ? armor?.color : nil,
                            gloves: worn.first { $0.type == .gloves }?.color, boots: worn.first { $0.type == .boots }?.color,
                            necklace: pendant?.color, chain: pendant?.accent,
                            hat: fittedHat?.helmetForm ?? fittedHat?.hat, hatColor: fittedHat?.color, hatTrim: fittedHat?.accent,
                            scarf: scarf?.color, hood: hood?.color, hoodTrim: hood?.accent, hoodFur: hood?.pattern == "fur",
                            body: "body_\(Self.body(race: race, look: look))",
                            legStyle: legs?.legStyle, legPalette: legs?.legPalette,
                            replaceTunic: isHero && armor?.wear != nil,
                            accessory: worn.first { $0.type == .accessory }.flatMap { AccessoryArt.byItem[$0.baseID] })
        if fittedHat?.helmetForm != nil {
            gear.helmetItem = fittedHat?.baseID
            gear.hatColor = fittedHat?.mainDye?.color
            gear.hatTrim = fittedHat?.trimDye?.color
        }
        if let kind = gear.hat, GearOverlay.isOpenHat(kind) || kind == "santa" || kind == "crown" {
            gear.openHatBody = gear.body
        }
        var rules = Self.rules(for: look, armor: armor)
        if let armor, let sheet = armor.sheets?[race.id] {
            // The armour's own sheet is already drawn and coloured: only the skin tone applies, plus a
            // rare colour variant's tint. It's drawn on the race's own body, poses and all.
            gear.wear = nil
            gear.replaceTunic = false
            gear.legArmorSheet = true
            // The 48px full sheets have no separate hem or exposed-leg mask. Keep the opaque
            // garments and their trim intact, including on fitted bodies.
            gear.coversLegwear = armor.wear == "robe" || armor.wear == "cloak"
            gear.accent = nil
            gear.pattern = nil
            gear.cloak = nil
            gear.body = "body_\(race.id)"
            rules = (Content.shared.appearance.skin.first { $0.id == look.skin }?.recolor ?? []) + armor.sheetTint(over: sheet)
        }
        let items = worn + [armor, cape, weapon].compactMap { $0 }
        let town = allowsTownArt ? Self.townHeroFitting(race: race, look: look, items: items) : nil
        let larger = allowsTownArt ? Self.betaFitting(race: race, look: look, items: items) : nil
        ArtLibrary.shared.register(id, from: race.sheet(for: look.gender), recolor: rules, key: key,
                                   gear: gear, layers: Self.layers(race: race, look: look, armor: armor, hat: hat),
                                   chibi: larger ?? town, fallbackChibi: larger == nil ? nil : town,
                                   outfit: cartoonOutfit.flatMap { OutfitArt.shared.cartoonFitting(race: race.id, style: style(for: look, race: race), look: look, outfit: $0) }
                                       ?? outfitFitting(race: race, look: look, armor: armor, weapon: weapon,
                                                        plain: isHero && worn.isEmpty && cape == nil))
    }

    /// The tunic a new hero starts in (`newGame`): worn with nothing else, they're drawn in the starter outfit.
    static let starterTunic = "cloth_tunic"

    /// An outfit's fitting (items.json `outfit`, `OutfitArt`): the whole hero drawn from its sheets in
    /// the look's skin, hair colour and hair length and the outfit's dyes; what else is worn isn't drawn.
    /// The hero (not a townsperson or another adventurer) with nothing on but the starter tunic, or nothing at
    /// all, and nothing else worn (`plain`): the starter outfit (the user, 2026-12-04: "C is the starter look when nothing is worn"). No weapon in
    /// hand on the 48-pixel sheets yet (their anchors wait for a design of their own, 2026-12-04). Nil
    /// otherwise, or for a race or look with no sheets, and the hero is drawn as before.
    static func outfitFitting(race: RaceDef, look: Look, armor: ItemDef?, weapon: ItemDef?, plain: Bool = true) -> OutfitArt.Fitting? {
        let style = style(for: look, race: race)
        // Settings > Advanced's Cartoon hero (preview), or debug `cartoon` (`cartoondye=<dye>` on its
        // tunic): the cartoon hero's starter (docs/ai-sprite-test/cartoon-hero).
        // A cartoon tunic worn (items.json `cartoonDye`: the Ocean Blue Tunic) is the starter in its colours.
        if drawsCartoonHero, plain,
           let fitting = OutfitArt.shared.cartoonFitting(race: race.id, style: style, look: look,
                                                         mainDye: armor?.cartoonDye ?? DebugLaunch.cartoonDye) {
            return fitting
        }
        if let fitting = OutfitArt.shared.fitting(race: race.id, style: style, look: look, outfit: armor, weapon: nil) { return fitting }
        guard plain, armor == nil || armor?.id == starterTunic else { return nil }
        return OutfitArt.shared.starterFitting(race: race.id, style: style, look: look)
    }

    private static func betaFitting(race: RaceDef, look: Look, items: [ItemDef]) -> ChibiPreview.Fitting? {
        guard look.gender == nil || Content.shared.appearance.genders.contains(where: { $0.id == look.gender }) else { return nil }
        let savedStyle = style(for: look, race: race)
        guard look.style == nil || look.style == savedStyle else { return nil }
        return ChibiPreview.shared.townFitting(race: race.id, body: race.sheet(for: look.gender),
                                            style: savedStyle, look: look, items: items)
    }

    /// A companion looks like its species; colourful ones are rarer variants you catch.
    func artID(for pet: Pet) -> String {
        species(of: pet)?.art ?? ""
    }

    func renamePet(_ id: UUID, to name: String) {
        guard let index = data.pets.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        data.pets[index].name = String(trimmed.prefix(12))
        post(L("{pet} loves the new name!", ["pet": data.pets[index].name]), .reward)
        save()
    }

    // MARK: - Hero

    var heroRace: RaceDef { content.race(data.hero.raceID) }
    var heroAppearanceRace: RaceDef { content.appearanceRace(data.hero.raceID) }
    var heroClass: ClassDef { content.classDef(data.hero.classID) }

    var heroStats: Stats {
        heroRace.base + heroClass.growth * (data.hero.level - 1) + equipmentBonus + cardBonus
    }

    // MARK: - Levels
    //
    // Levels went to 100 in 0.9.305 (the user, 2026-12-05: "I want heroes to reach max lvl 100"),
    // each one two of the old 200 (Fairyland Online's cap, `halveLevelsIfNeeded`), and to 99 since
    // 0.9.315 (the user, 2026-12-07: "the max level should be 99 instead of 100"; `capLevelsIfNeeded`).
    // There's no rebirth (playtesting 2026-10-17): the Goldleaf gear Elder Oak gives at the cap is the
    // prize at the top.

    static let levelCap = 99

    /// A hero or companion over the level cap (level 100, from before the cap was 99) comes down to
    /// it, keeping the EXP toward mastery; friends follow in `capFriendLevels`. Run on every load:
    /// it changes nothing in a game within the cap.
    func capLevelsIfNeeded() {
        var changed = false
        if data.hero.level > Self.levelCap {
            data.hero.level = Self.levelCap
            data.hero.exp = min(data.hero.exp, Self.masteryBar - 1)
            restoreHero()
            changed = true
        }
        for index in data.pets.indices where data.pets[index].level > Self.levelCap {
            data.pets[index].level = Self.levelCap
            data.pets[index].exp = 0
            let stats = stats(of: data.pets[index])
            data.pets[index].hp = stats.hp
            data.pets[index].mp = stats.mp
            changed = true
        }
        if changed { save() }
    }

    /// Rebirth was taken out in 0.7.27. A hero reborn before then is put back at the level their
    /// last rebirth started from (101, and 5 more for each earlier one), with the skills they'd
    /// learned, and the rebirth titles go.
    func retireRebirthsIfNeeded() {
        guard let rebirths = data.hero.rebirths else { return }
        data.hero.rebirths = nil
        let retired: Set<String> = ["reborn", "twice_reborn", "phoenix"]
        data.titles = data.titles?.filter { !retired.contains($0) }
        if let title = data.title, retired.contains(title) { data.title = nil }
        guard rebirths > 0 else { save(); return }
        let level = min(200, 101 + 5 * (rebirths - 1))   // the old 200-level scale, halved after
        if data.hero.level < level {
            data.hero.level = level
            data.hero.exp = 0
        }
        restoreHero()
        post(L("Rebirth is gone from Dorlune: you're back at level {level}, where your rebirth began.", ["level": Self.halvedLevel(data.hero.level)]), .reward)
        checkTitles(quietly: true)
        save()
    }

    /// A new hairstyle and hair colour at a barber (`NPCRole.barber`), for `price` gold: only the
    /// hair changes, the rest of the look stays as the hero was made. False if the gold isn't there.
    func restyle(_ look: Look, price: Int) -> Bool {
        guard data.gold >= price else { return false }
        var restyled = data.hero.look ?? .standard
        restyled.hair = look.hair
        restyled.style = look.style
        data.gold -= price
        data.hero.look = restyled
        applyLook()
        save()
        return true
    }

    /// Since 0.7.59 an armour's helmet, hood or coif is a hat of its own (items.json `headpiece`),
    /// worth a quarter of what the armour was (playtesting 2026-10-21: "any armor that shows a hat
    /// should have that as a hat item"). A save from before gets the hat of every such armour it has,
    /// and the one it wears goes on its head if nothing's there, so no one loses a thing.
    func handOutArmourHatsIfNeeded() {
        guard data.armourHatsGiven != true else { return }
        data.armourHatsGiven = true
        var given = 0
        for (id, count) in data.inventory where count > 0 {
            guard let hat = content.item(id)?.headpiece else { continue }
            addItem(hat, count, force: true)
            given += count
        }
        if let hat = data.hero.equipment[.armor].flatMap(content.item)?.headpiece {
            if data.hero.equipment[.head] == nil { data.hero.equipment[.head] = hat } else { addItem(hat, force: true) }
            given += 1
            applyLook()
        }
        if given > 0 { post(L("Helmets and hoods are hats of their own now: yours are in your bag, or on your head."), .reward) }
        save()
    }

    /// A level on the old 200-level scale on today's 100: two old levels to one, rounded up.
    static func halvedLevel(_ old: Int) -> Int {
        min(levelCap, max(1, (old + 1) / 2))
    }

    /// Since 0.9.305 levels go to 100 and skills to 5 (the user, 2026-12-05: "I want heroes to reach max
    /// lvl 100. Every 5 levels they earn a skill point to spend"). A save from before is brought over
    /// once: the hero, companions and friends at half their level (rounded up), the EXP toward the
    /// next kept (an even old level's is the odd one's whole bar and what it had), and every skill
    /// known back at level 1, the points it took to raise them free to spend again. After
    /// `retireRebirthsIfNeeded`, which works on the old scale.
    func halveLevelsIfNeeded() {
        guard data.levelsHalved != true else { return }
        data.levelsHalved = true
        guard data.hero.level > 1 || data.pets.contains(where: { $0.level > 1 }) else { save(); return }
        let (level, exp) = Self.halved(level: data.hero.level, exp: data.hero.exp)
        data.hero.level = level
        data.hero.exp = level >= Self.levelCap ? min(exp, Self.masteryBar - 1) : exp
        if var levels = data.hero.skillLevels {
            for id in levels.keys { levels[id] = 1 }
            data.hero.skillLevels = levels
        }
        for index in data.pets.indices {
            let (level, exp) = Self.halved(level: data.pets[index].level, exp: data.pets[index].exp)
            data.pets[index].level = level
            data.pets[index].exp = level >= Self.levelCap ? 0 : exp
            if var levels = data.pets[index].skillLevels {
                for id in levels.keys { levels[id] = 1 }
                data.pets[index].skillLevels = levels
            }
            let stats = stats(of: data.pets[index])
            data.pets[index].hp = stats.hp
            data.pets[index].mp = stats.mp
        }
        // Read first, then write (see `rescaleLevelsIfNeeded`).
        if var friends = data.friends {
            for index in friends.indices {
                friends[index].level = Self.halvedLevel(friends[index].level)
            }
            data.friends = friends
        }
        restoreHero()
        post(L("Levels now go to {cap} and skills to 5: you're level {level}, your skills are back at level 1 and their points are yours to spend again.", ["cap": Self.levelCap, "level": data.hero.level]), .reward)
        save()
    }

    /// An old level and its EXP on the 100-level scale (`halveLevelsIfNeeded`).
    static func halved(level old: Int, exp: Int) -> (level: Int, exp: Int) {
        let level = halvedLevel(old)
        guard old > 1, old < 200 else { return (level, exp) }
        let carried = old % 2 == 0 ? oldExpToNext(old - 1) + exp : exp
        return (level, min(carried, expToNext(level: level) - 1))
    }

    /// Maps a level from before the stretch (monsters topped out at 32) onto today's 1–105.
    static func stretchedLevel(_ old: Int) -> Int {
        max(1, Int((1 + Double(old - 1) * 104 / 31).rounded()))
    }

    /// Skills used to master at level 5; now it takes 10. Older saves keep their progress: a skill
    /// at level L becomes 2L (level 1 stays 1), so a mastered skill is still mastered.
    func rescaleSkillLevelsIfNeeded() {
        guard data.skillLevelsDoubled != true else { return }
        data.skillLevelsDoubled = true
        guard var levels = data.hero.skillLevels else { return }
        for (id, level) in levels where level > 1 {
            levels[id] = min(Self.maxSkillLevel, level * 2)
        }
        data.hero.skillLevels = levels
    }

    /// Every skill point back, once (playtesting 2026-11-01: with the Fighter's, Beast Tamer's and
    /// Mage's late skills new, "for one time reset my skills so I can choose over again"): what
    /// you'd learned and raised is cleared, and as points are what your level gives less what's
    /// spent (`unspentSkillPoints`), every one is yours to spend again.
    func refundSkillsIfNeeded() {
        guard data.skillsRefunded != true else { return }
        data.skillsRefunded = true
        guard !(data.hero.learnedSkills ?? []).isEmpty || !(data.hero.skillLevels ?? [:]).isEmpty else { return }
        data.hero.learnedSkills = []
        data.hero.skillLevels = [:]
        data.skillOrder = nil
        post(L("New skills are here: all your skill points are back, to choose your skills again."), .reward)
        save()
    }

    /// Once, when Hard and Elite quests began to give skill points (0.9.46): what you'd already done
    /// counts (`rewardSkillPoints` is worked out from the save), and a line in the chat says so.
    func announceSkillPointRewardsIfNeeded() {
        guard data.skillPointRewardsTold != true else { return }
        data.skillPointRewardsTold = true
        let earned = rewardSkillPoints
        if earned > 0 {
            post(L("Hard and Elite quests now give a skill point: {count} for those you've already done!", ["count": earned]), .reward)
        }
        save()
    }

    /// Adventurers met before the crowd kept to the level cap could stand past it (level 202 at
    /// the top of the game): friends saved like that come back down to it.
    func capFriendLevels() {
        guard var friends = data.friends, friends.contains(where: { $0.level > Self.levelCap }) else { return }
        for index in friends.indices where friends[index].level > Self.levelCap {
            friends[index].level = Self.levelCap
        }
        data.friends = friends
    }

    func rescaleLevelsIfNeeded() {
        guard data.levelsRescaled != true else { return }
        data.levelsRescaled = true
        guard data.hero.level > 1 || data.pets.contains(where: { $0.level > 1 }) else { return }
        data.hero.level = Self.stretchedLevel(data.hero.level)
        data.hero.exp = 0
        for index in data.pets.indices {
            data.pets[index].level = Self.stretchedLevel(data.pets[index].level)
            data.pets[index].exp = 0
            let stats = stats(of: data.pets[index])
            data.pets[index].hp = stats.hp
            data.pets[index].mp = stats.mp
        }
        // Read first, then write: `data.friends?[i].level = f(data…)` reads `data` while the
        // optional-chained write already holds it, which Swift's exclusivity check aborts on.
        if var friends = data.friends {
            for index in friends.indices {
                friends[index].level = Self.stretchedLevel(friends[index].level)
            }
            data.friends = friends
        }
        restoreHero()
        post(L("The world grew bigger! You're now level {level}.", ["level": data.hero.level]), .reward)
    }

    var equipmentBonus: Stats {
        ItemType.equipmentSlots
            .compactMap { data.hero.equipment[$0] }
            .compactMap { content.item($0)?.stats }
            .reduce(Stats.zero, +)
    }

    // MARK: - Skills
    //
    // Every level gives a skill point. Your class unlocks new skills at milestone levels;
    // a point either learns one of those or raises a skill you know (up to level 10).

    /// Skills you've learned that your current class uses.
    /// The skills you've learned, in your order (`skillOrder`, set on the Skills page: playtesting
    /// 2026-10-30, "so you can decide which ones are one tap"), the battle row's from More rightward
    /// (what it has no room for waits behind More); ones you haven't placed after, in your class's order.
    var heroSkills: [SkillDef] {
        let learned = Set(data.hero.learnedSkills ?? [])
        return Self.ordered(classSkills(upTo: data.hero.level).filter { learned.contains($0.id) }, by: data.skillOrder)
    }

    /// `skills` in `order`, those it doesn't have after, as they came.
    static func ordered(_ skills: [SkillDef], by order: [String]?) -> [SkillDef] {
        guard let order else { return skills }
        let place = Dictionary(order.enumerated().map { ($0.element, $0.offset) }) { first, _ in first }
        return skills.enumerated()
            .sorted { (place[$0.element.id] ?? order.count + $0.offset, $0.offset) < (place[$1.element.id] ?? order.count + $1.offset, $1.offset) }
            .map(\.element)
    }

    /// `order` with `id` put where `target` is, the rest shifting along; nil when either isn't in
    /// it, or they're the same.
    private static func moved(_ id: String, onto target: String, in order: [String]) -> [String]? {
        var order = order
        guard id != target, let from = order.firstIndex(of: id), let to = order.firstIndex(of: target) else { return nil }
        order.remove(at: from)
        order.insert(id, at: to)
        return order
    }

    /// The skills a companion has learned (you choose them: playtesting 2026-11-01, "When they level
    /// up we should also be able to choose their skills"), in your order of them (the Companions
    /// page: playtesting 2026-10-30, "Same for the companion"), as its battle row shows them.
    func skills(of pet: Pet) -> [SkillDef] {
        let learned = Set(pet.learnedSkills ?? [])
        return Self.ordered(offeredSkills(of: pet).filter { learned.contains($0.id) }, by: pet.skillOrder)
    }

    /// What a companion can learn at its level: its species' own, and what its kind and element
    /// open as it grows (`companionLessons`), in that order.
    func offeredSkills(of pet: Pet) -> [SkillDef] {
        guard let species = species(of: pet) else { return [] }
        let ids = species.skills + Self.companionLessons(element: species.element, level: pet.level).filter { !species.skills.contains($0) }
        return ids.compactMap { content.skill($0) }
    }

    /// What it could learn now and hasn't.
    func learnableSkills(of pet: Pet) -> [SkillDef] {
        let learned = Set(pet.learnedSkills ?? [])
        return offeredSkills(of: pet).filter { !learned.contains($0.id) }
    }

    /// How far you've raised a companion's skill (1 once learned).
    func skillLevel(_ id: String, of pet: Pet) -> Int {
        max(1, pet.skillLevels?[id] ?? 1)
    }

    /// A companion's points, as your hero's: one a level, less one to learn a skill and one for each
    /// step up (points in skills it no longer has come back).
    func unspentSkillPoints(of pet: Pet) -> Int {
        let spent = skills(of: pet).reduce(0) { $0 + skillLevel($1.id, of: pet) }
        return max(0, pet.level - 1 - spent)
    }

    func learnSkill(_ id: String, for petID: UUID) {
        guard let index = data.pets.firstIndex(where: { $0.id == petID }) else { return }
        let pet = data.pets[index]
        guard unspentSkillPoints(of: pet) > 0, let skill = learnableSkills(of: pet).first(where: { $0.id == id }) else { return }
        SoundEffects.shared.play(.learn)
        data.pets[index].learnedSkills = (pet.learnedSkills ?? []) + [id]
        var levels = pet.skillLevels ?? [:]
        levels[id] = 1
        data.pets[index].skillLevels = levels
        post(L("{name} learned {skill}!", ["name": pet.name, "skill": skill.name]), .reward)
    }

    func upgradeSkill(_ id: String, for petID: UUID) {
        guard let index = data.pets.firstIndex(where: { $0.id == petID }) else { return }
        let pet = data.pets[index]
        guard unspentSkillPoints(of: pet) > 0, skills(of: pet).contains(where: { $0.id == id }),
              skillLevel(id, of: pet) < Self.skillLevelCap else { return }
        var levels = pet.skillLevels ?? [:]
        levels[id] = skillLevel(id, of: pet) + 1
        data.pets[index].skillLevels = levels
    }

    /// Spends all a companion's points as it would have grown on its own: what it can learn, then a
    /// level at a time round what it knows, quietly (debug launches' companions, for screenshots).
    func spendSkillPointsEvenly(for petID: UUID) {
        guard let index = data.pets.firstIndex(where: { $0.id == petID }) else { return }
        var pet = data.pets[index]
        var budget = unspentSkillPoints(of: pet)
        var learned = pet.learnedSkills ?? []
        var levels = pet.skillLevels ?? [:]
        for skill in learnableSkills(of: pet) where budget > 0 {
            learned.append(skill.id)
            levels[skill.id] = 1
            budget -= 1
        }
        var raised = true
        while budget > 0 && raised {
            raised = false
            for id in learned where budget > 0 && (levels[id] ?? 1) < Self.skillLevelCap {
                levels[id] = (levels[id] ?? 1) + 1
                budget -= 1
                raised = true
            }
        }
        pet.learnedSkills = learned
        pet.skillLevels = levels
        data.pets[index] = pet
    }

    // The hero's skills (`owner` nil) or a companion's (its id), for what shows either (`SkillChoices`).
    func learnableSkills(owner: UUID?) -> [SkillDef] {
        if let pet = ownedPet(owner) { return learnableSkills(of: pet) }
        return learnableSkills
    }
    func knownSkills(owner: UUID?) -> [SkillDef] {
        if let pet = ownedPet(owner) { return skills(of: pet) }
        return heroSkills
    }
    func skillLevel(_ id: String, owner: UUID?) -> Int {
        if let pet = ownedPet(owner) { return skillLevel(id, of: pet) }
        return skillLevel(id)
    }
    func unspentSkillPoints(owner: UUID?) -> Int {
        if let pet = ownedPet(owner) { return unspentSkillPoints(of: pet) }
        return unspentSkillPoints
    }
    func learnSkill(_ id: String, owner: UUID?) {
        if let owner { learnSkill(id, for: owner) } else { learnSkill(id) }
    }
    func upgradeSkill(_ id: String, owner: UUID?) {
        if let owner { upgradeSkill(id, for: owner) } else { upgradeSkill(id) }
    }
    @discardableResult
    func moveSkill(_ id: String, onto target: String, owner: UUID?) -> Bool {
        if let owner { return moveSkill(id, onto: target, of: owner) }
        return moveSkill(id, onto: target)
    }
    private func ownedPet(_ id: UUID?) -> Pet? {
        guard let id else { return nil }
        return data.pets.first { $0.id == id }
    }

    /// Once, when companions began to choose their skills (0.9.51): every companion's points are its
    /// own to spend (none was chosen before, so all are free), and a line in the chat says so.
    func announceCompanionSkillPointsIfNeeded() {
        guard data.companionSkillPointsTold != true else { return }
        data.companionSkillPointsTold = true
        if !data.pets.isEmpty {
            post(L("Companions choose their skills now: each has its skill points to spend in Companions."), .reward)
        }
        save()
    }

    /// What a companion learns as it grows, on top of its kind's own (playtesting 2026-11-01: they
    /// stopped at their kind's one to three; Fairyland Online's pets learned skills by species and
    /// element as they levelled, Boost, Super Boost, Heal and Full Heal among them): Boost at 15, one
    /// of its element's at 30 (`elementLessons`), and at 50 Full Heal if it's of light, else Super
    /// Boost.
    static func companionLessons(element: Element, level: Int) -> [String] {
        var lessons: [String] = []
        if level >= 15 { lessons.append("boost") }
        if level >= 30 { lessons.append(elementLessons[element] ?? "berserk") }
        if level >= 50 { lessons.append(element == .light ? "full_heal" : "super_boost") }
        return lessons
    }

    /// The skill each element teaches a companion at 30: a blow in its own element, Light's mending
    /// and Dark's curse.
    static let elementLessons: [Element: String] = [
        .fire: "ember", .water: "bubble", .wood: "vine_whip", .earth: "rock_throw", .metal: "golden_spin",
        .light: "recovery", .dark: "curse",
    ]

    /// Puts a companion's skill `id` where `target` is in its order. False when either isn't one it
    /// has, or they're the same.
    @discardableResult
    func moveSkill(_ id: String, onto target: String, of petID: UUID) -> Bool {
        guard let index = data.pets.firstIndex(where: { $0.id == petID }),
              let order = Self.moved(id, onto: target, in: skills(of: data.pets[index]).map(\.id)) else { return false }
        data.pets[index].skillOrder = order
        SoundEffects.shared.play(.tap, volume: 0.7)
        return true
    }

    /// Puts skill `id` where `target` is in your order, the rest shifting along. False when either
    /// isn't one you know, or they're the same.
    @discardableResult
    func moveSkill(_ id: String, onto target: String) -> Bool {
        guard let order = Self.moved(id, onto: target, in: heroSkills.map(\.id)) else { return false }
        data.skillOrder = order
        SoundEffects.shared.play(.tap, volume: 0.7)
        return true
    }

    // MARK: - Battle buttons

    /// In `battleButtons`, where the skills went before each was a place of its own (an order saved in
    /// 0.9.308 and 0.9.309): read as your battle skills, in their order, there.
    static let skillsSlot = "skills"
    /// A skill's place in `battleButtons`.
    static func skillPlace(_ id: String) -> String { "skill:" + id }
    /// The battle strip read from the right (the user, 2026-12-05): Attack at the right end, then the
    /// skills (`skillsSlot`, each its own place once read), Guard, Items, Capture, Run, Auto and the pace.
    static let defaultBattleButtons = ["attack", skillsSlot, "guard", "items", "capture", "run", "auto", "pace"]
    private static let battleCommands: Set<String> = ["attack", "guard", "items", "capture", "run", "auto", "pace"]

    /// The skills you fight with, in your order: the battle strip's skill places.
    var battleSkillIDs: [String] { heroSkills.filter { $0.kind != .field }.map(\.id) }

    /// The default order with your skills in it, for Reset: Attack, then your skills (the last of your
    /// order next to Attack, so the strip reads in your order left to right), then the rest.
    var defaultBattleOrder: [String] { Self.expanded(Self.defaultBattleButtons, skills: battleSkillIDs) }

    /// The battle strip's places in your order, the first at the right end, every command and every skill
    /// a place of its own ("skill:<id>"; the user, 2026-12-05: "every button must be an individual
    /// reorder item"), the same order on your hero's turn and your companion's. An order saved with the
    /// skills as one place (`skillsSlot`) keeps it, the skills there in their order; one from before the
    /// one strip (no pace in it: More's divider, pinned skills, the old Skills button) starts from the
    /// default. A skill learned since joins just left of Attack, one no longer known drops out, and a
    /// missing command comes back at the left end.
    var battleButtons: [String] {
        let skills = battleSkillIDs
        guard let saved = data.battleButtons, saved.contains("pace") else { return defaultBattleOrder }
        let known = Set(skills.map(Self.skillPlace))
        var order: [String] = []
        for id in Self.expanded(saved, skills: skills) where (Self.battleCommands.contains(id) || known.contains(id)) && !order.contains(id) {
            order.append(id)
        }
        for id in Self.battleCommands.sorted(by: { Self.defaultBattleButtons.firstIndex(of: $0)! < Self.defaultBattleButtons.firstIndex(of: $1)! })
        where !order.contains(id) { order.append(id) }
        let new = skills.map(Self.skillPlace).filter { !order.contains($0) }
        if !new.isEmpty, let attack = order.firstIndex(of: "attack") {
            // In your order left to right, the last of them next to Attack.
            order.insert(contentsOf: new.reversed(), at: attack + 1)
        }
        return order
    }

    /// A companion's skill's place in its order (`companionBattleButtons(for:)`).
    static func companionSkillPlace(_ id: String) -> String { "cskill:" + id }
    static let companionSkillPrefix = "cskill:"

    /// The commands alone in your order (Attack, Guard, Items, Capture, Run, Auto, Pace), the first at the
    /// right end: one order for your hero's turn and your companion's.
    var battleCommandOrder: [String] { battleButtons.filter { Self.battleCommands.contains($0) } }

    /// `order` with its commands put in `commands`' order, every skill staying just left of the command it
    /// stood left of (after it, read from the right), those before any command staying at the right end.
    static func reseated(_ order: [String], commands: [String]) -> [String] {
        var lead: [String] = []
        var after: [String: [String]] = [:]
        var current: String?
        for id in order {
            if battleCommands.contains(id) { current = id } else if let current { after[current, default: []].append(id) } else { lead.append(id) }
        }
        return lead + commands.flatMap { [$0] + (after[$0] ?? []) }
    }

    /// The strip on a companion's turn, the first at the right end: your commands in your order (moving
    /// Guard on either turn moves it on both), its skills ("cskill:<id>") each a place of its own wherever
    /// you put them on its turn, saved for that companion alone (the user, 2026-12-05). Its skills start,
    /// and one learned since joins, just left of Attack; one it no longer knows drops out.
    func companionBattleButtons(for pet: Pet) -> [String] {
        let places = skills(of: pet).map { Self.companionSkillPlace($0.id) }
        let known = Set(places)
        let commands = battleCommandOrder
        var order = commands
        if let saved = data.companionBattleButtons?[pet.id.uuidString] {
            var kept: [String] = []
            for id in saved where (Self.battleCommands.contains(id) || known.contains(id)) && !kept.contains(id) { kept.append(id) }
            order = Self.reseated(kept, commands: commands)
        }
        let new = places.filter { !order.contains($0) }
        if !new.isEmpty, let attack = order.firstIndex(of: "attack") {
            order.insert(contentsOf: new.reversed(), at: attack + 1)
        }
        return order
    }

    /// Saves a companion's strip as you left it on its turn: its skills' places for it, and the commands'
    /// order for everyone (your skills staying beside the commands they stood by).
    func arrangeCompanionButtons(_ order: [String], for pet: Pet) {
        var all = data.companionBattleButtons ?? [:]
        all[pet.id.uuidString] = order
        data.companionBattleButtons = all
        data.battleButtons = Self.reseated(battleButtons, commands: order.filter { Self.battleCommands.contains($0) })
    }

    /// Reset order: the default for your hero and for `pet` (other companions keep theirs).
    func resetBattleButtons(for pet: Pet?) {
        data.battleButtons = defaultBattleOrder
        if let pet { data.companionBattleButtons?[pet.id.uuidString] = nil }
    }

    /// `skillsSlot` read as the skills in your order there (the last of them first: next to what's right of it).
    private static func expanded(_ order: [String], skills: [String]) -> [String] {
        order.flatMap { $0 == skillsSlot ? skills.reversed().map(skillPlace) : [$0] }
    }

    /// Skills your class offers at your level that you haven't learned yet.
    var learnableSkills: [SkillDef] {
        let learned = Set(data.hero.learnedSkills ?? [])
        return classSkills(upTo: data.hero.level).filter { !learned.contains($0.id) }
    }

    /// The next skill your class unlocks at a higher level.
    var nextSkillUnlock: (skill: SkillDef, level: Int)? {
        heroClass.skills.filter { $0.level > data.hero.level }.min { $0.level < $1.level }
            .flatMap { unlock in content.skill(unlock.skill).map { ($0, unlock.level) } }
    }

    private func classSkills(upTo level: Int) -> [SkillDef] {
        heroClass.skills.filter { $0.level <= level }.compactMap { content.skill($0.skill) }
    }

    /// "No skills yet" plus what to do about it.
    var skillHint: String {
        if let skill = learnableSkills.first { return L("No skills yet.\nLearn {skill} at your guild.", ["skill": skill.name]) }
        if let next = nextSkillUnlock { return L("No skills yet.\nYou can learn {skill} at level {level}.", ["skill": next.skill.name, "level": next.level]) }
        return L("No skills yet.")
    }

    /// Five steps from learning a skill to mastering it, one bar each on the Skills page (the user,
    /// 2026-12-05: five bars a skill; ten steps before, and growth past mastery to 50 before that).
    static let maxSkillLevel = 5
    /// No skill grows past mastery any more: a point is scarce (one every `levelsPerSkillPoint`
    /// levels), so a hero picks which skills to master.
    static let skillLevelCap = maxSkillLevel
    /// A skill point every five levels (the user, 2026-12-05), twenty by level 100.
    static let levelsPerSkillPoint = 5

    /// The milestone a skill has reached: 0 before mastery, 1 (Mastered) at it. The ranks past it
    /// (Heroic to Legendary, 20 to 50) went with growth past mastery; their names stay for the
    /// battle effects that still read a rank.
    static func skillRank(_ level: Int) -> Int { level >= maxSkillLevel ? 1 : 0 }

    static func skillRankName(_ rank: Int) -> String? {
        switch rank {
        case 1: L("Mastered")
        case 2: L("Heroic")
        case 3: L("Epic")
        case 4: L("Mythic")
        case 5: L("Legendary")
        default: nil
        }
    }

    func skillLevel(_ id: String) -> Int {
        max(1, data.hero.skillLevels?[id] ?? 1)
    }

    /// A point to spend and something to spend it on: a skill to learn, or one not yet at its cap.
    /// Whether a point can go somewhere now: into raising a skill you know. Learning a new one is
    /// done at your guild (`guildMaster`; playtesting 2026-11-02: "learning new skills should go
    /// through your guild"), so a skill still to learn doesn't count here (`canLearnAtGuild`).
    var canSpendSkillPoint: Bool {
        unspentSkillPoints > 0 && heroSkills.contains { skillLevel($0.id) < Self.skillLevelCap }
    }

    /// Whether your guild master has a skill to teach you and you've a point to learn it with.
    var canLearnAtGuild: Bool { unspentSkillPoints > 0 && !learnableSkills.isEmpty }

    /// Whether a level-up (or joining a guild) unlocked `id` and it's still to learn: NEW in the
    /// Skills tab (playtesting 2026-11-02: "This new label should only be there once you hit a level
    /// and the skill gets added to your skill list"). Skills unlocked before this, never learned,
    /// show without it.
    func isNewSkill(_ id: String) -> Bool {
        data.hero.newSkills?.contains(id) == true && learnableSkills.contains { $0.id == id }
    }

    /// Whether any skill is NEW (the menu's Skills tab and the HUD's menu button light up for it).
    var hasNewSkills: Bool { learnableSkills.contains { isNewSkill($0.id) } }

    /// Your guild's master, who teaches your class's skills, and the town they're in.
    var guildMaster: (npc: NPCDef, town: String)? {
        for map in content.maps {
            if let npc = (map.npcs ?? []).first(where: { $0.role == .guild && $0.classId == data.hero.classID }) {
                return (npc, map.name)
            }
        }
        return nil
    }

    /// Where to learn a new skill: "Learn it from Captain Brann at the Warrior Guild in Meadowbrook."
    var guildHint: String {
        guard let master = guildMaster else { return L("Learn it at your guild.") }
        return L("Learn it from {master} at the {guild} in {town}.",
                 ["master": master.npc.name, "guild": heroClass.guild ?? L("guild"), "town": master.town])
    }

    /// The same for a companion: a point and something to spend it on (its Level Up card after a
    /// battle, as the hero's).
    func companionCanSpendSkillPoint(_ petID: UUID) -> Bool {
        unspentSkillPoints(owner: petID) > 0
            && (!learnableSkills(owner: petID).isEmpty
                || knownSkills(owner: petID).contains { skillLevel($0.id, owner: petID) < Self.skillLevelCap })
    }

    /// One point every `levelsPerSkillPoint` levels, and those bosses and quests give
    /// (`rewardSkillPoints`). Learning costs one (the skill's first level) and each step up one;
    /// points in skills your class no longer has come back.
    var unspentSkillPoints: Int {
        let spent = heroSkills.reduce(0) { $0 + skillLevel($1.id) }
        return max(0, data.hero.level / Self.levelsPerSkillPoint + (data.hero.bonusSkillPoints ?? 0) + (data.hero.masteryPoints ?? 0) + rewardSkillPoints - spent)
    }

    /// Skill points besides the levels' (playtesting 2026-11-01, with more skills than points: "Skill
    /// points as rewards from bosses or quests, but I already finished a lot of quests", then "Only
    /// difficult quests and bosses that are meaningful should reward it"): one for each quest that's
    /// hard in itself (`givesSkillPoint`), every boss's among them. Worked out from the save, so
    /// those finished before they began to count count.
    var rewardSkillPoints: Int {
        content.quests.filter { givesSkillPoint($0) && hasCompleted($0.id) }.count
    }

    /// A quest rated Hard or Elite in itself (`baseDifficulty`, not how hard it is for you now, so it
    /// pays the same whenever it's done): every boss's, the long hunts and the rarest finds.
    func givesSkillPoint(_ quest: QuestDef) -> Bool {
        baseDifficulty(of: quest) >= .hard
    }

    func learnSkill(_ id: String) {
        guard unspentSkillPoints > 0, let skill = learnableSkills.first(where: { $0.id == id }) else { return }
        SoundEffects.shared.play(.learn)
        data.hero.learnedSkills = (data.hero.learnedSkills ?? []) + [id]
        data.hero.newSkills = data.hero.newSkills?.filter { $0 != id }
        var levels = data.hero.skillLevels ?? [:]
        levels[id] = 1
        data.hero.skillLevels = levels
        post(L("You learned {skill}!", ["skill": skill.name]), .reward)
    }

    func upgradeSkill(_ id: String) {
        guard unspentSkillPoints > 0, heroSkills.contains(where: { $0.id == id }), skillLevel(id) < Self.skillLevelCap else { return }
        var levels = data.hero.skillLevels ?? [:]
        levels[id] = skillLevel(id) + 1
        data.hero.skillLevels = levels
    }

    /// Higher skill levels hit harder and cost a little more: two points of MP a step to mastery (a
    /// point a step when there were ten).
    static func mpCost(of skill: SkillDef, level: Int) -> Int {
        skill.mp + 2 * (min(max(level, 1), maxSkillLevel) - 1)
    }

    var canChooseClass: Bool {
        data.hero.classID == "novice" && data.hero.level >= content.classChoiceLevel
    }

    /// EXP for the next level: the two old levels it stands for (`halveLevelsIfNeeded`), so the climb
    /// to the cap takes what it did. Past half way it climbs faster, like Fairyland Online's slow late game.
    static func expToNext(level: Int) -> Int {
        oldExpToNext(2 * level - 1) + oldExpToNext(2 * level)
    }

    /// EXP for the next level on the old 200-level scale: past 100 twice as much by 140, 3.5 times by 200.
    private static func oldExpToNext(_ level: Int) -> Int {
        let base = 10 + level * level * 5
        guard level > 100 else { return base }
        return Int((Double(base) * (1 + Double(level - 100) / 40)).rounded())
    }

    func restoreHero() {
        let stats = heroStats
        data.hero.hp = stats.hp
        data.hero.mp = stats.mp
    }

    /// Mastery (the user, 2026-11-16: EXP at the top level "doesn't make sense", and "Yes build the
    /// mastery bar"): past the level cap EXP still counts, filling a bar as long as the last
    /// `levelsPerSkillPoint` levels', and each full bar is a skill point, as those levels were.
    static let masteryBar = expToNext(level: levelCap - 1) * levelsPerSkillPoint

    /// Adds EXP and returns how many levels the hero gained. At the level cap, it fills the mastery bar.
    @discardableResult
    func gainHeroEXP(_ amount: Int) -> Int {
        guard amount > 0 else { return 0 }
        data.hero.exp += amount
        defer { gainMastery() }
        guard data.hero.level < Self.levelCap else { return 0 }
        let unlocked = Set(learnableSkills.map(\.id))
        var levels = 0
        while data.hero.level < Self.levelCap, data.hero.exp >= Self.expToNext(level: data.hero.level) {
            data.hero.exp -= Self.expToNext(level: data.hero.level)
            data.hero.level += 1
            levels += 1
        }
        if levels > 0 {
            restoreHero()
            markNewSkills(besides: unlocked)
        }
        return levels
    }

    /// At the level cap, a skill point for each full mastery bar of EXP (`masteryBar`), the rest kept
    /// toward the next.
    private func gainMastery() {
        guard data.hero.level >= Self.levelCap, data.hero.exp >= Self.masteryBar else { return }
        let points = data.hero.exp / Self.masteryBar
        data.hero.exp %= Self.masteryBar
        data.hero.masteryPoints = (data.hero.masteryPoints ?? 0) + points
        post(L("Mastery! Skill points +{count}, for EXP earned past level {level}.", ["level": Self.levelCap, "count": points]), .reward)
    }

    /// Skills to learn now that weren't before (`unlocked`), marked NEW till learned at the guild.
    private func markNewSkills(besides unlocked: Set<String>) {
        let fresh = learnableSkills.map(\.id).filter { !unlocked.contains($0) }
        guard !fresh.isEmpty else { return }
        data.hero.newSkills = (data.hero.newSkills ?? []).filter { !fresh.contains($0) } + fresh
    }

    func chooseClass(_ id: String) {
        guard canChooseClass, content.classes.contains(where: { $0.id == id }) else { return }
        let unlocked = Set(learnableSkills.map(\.id))
        data.hero.classID = id
        markNewSkills(besides: unlocked)
        SoundEffects.shared.play(.levelUp)
        Haptics.success()
        post(L("You joined the {guild} as a {className}!", ["guild": content.classDef(id).guild ?? L("guild"), "className": content.classDef(id).name]), .reward)
        // Gear the new class can't use goes back into the bag.
        for slot in ItemType.equipmentSlots {
            if let itemID = data.hero.equipment[slot], let item = content.item(itemID), equipIssue(item) != nil {
                unequip(slot)
            }
        }
        restoreHero()
    }

    func clampHero() {
        let stats = heroStats
        data.hero.hp = min(data.hero.hp, stats.hp)
        data.hero.mp = min(data.hero.mp, stats.mp)
    }

    // MARK: - Companions

    var activePet: Pet? { data.pets.first { $0.id == data.activePetID } }

    func species(of pet: Pet) -> MonsterDef? { content.monster(pet.speciesID) }

    /// Its species at its level, and what its toys have added.
    func stats(of pet: Pet) -> Stats {
        guard let species = species(of: pet) else { return .zero }
        return species.stats(at: pet.level) + (pet.toyStats ?? .zero)
    }

    func makePet(species id: String, level: Int, name: String? = nil) -> Pet? {
        guard let species = content.monster(id) else { return nil }
        let stats = species.stats(at: level)
        return Pet(id: UUID(), speciesID: id, name: name ?? species.name, level: level, exp: 0, hp: stats.hp, mp: stats.mp)
    }

    @discardableResult
    func addPet(_ pet: Pet, countsForQuests: Bool = true) -> Bool {
        guard data.pets.count < Self.maxPets else { return false }
        data.pets.append(pet)
        if data.activePetID == nil { data.activePetID = pet.id }
        if countsForQuests { record(.capture, target: pet.speciesID) }
        checkTitles()
        return true
    }

    // MARK: - Exploring dark maps

    /// Cells seen on dark maps since the last save, kept out of `data` so exploring doesn't redraw
    /// everything that shows the save; `save()` writes them in.
    @ObservationIgnored private var seen: [String: Data] = [:]
    /// Goes up whenever you see somewhere new on a dark map, so the minimap redraws.
    private(set) var exploredVersion = 0

    /// The cells you've seen on a dark map, one bit each (`SaveData.explored`).
    func explored(_ mapID: String) -> Data? { seen[mapID] ?? data.explored?[mapID] }

    /// Marks cells of a dark map as seen. Returns true if any of them is new.
    @discardableResult
    func explore(_ cells: [GridPoint], on mapID: String, columns: Int, rows: Int) -> Bool {
        let size = (columns * rows + 7) / 8
        var bits = explored(mapID) ?? Data()
        // A map that changed size since: start afresh.
        if bits.count != size { bits = Data(count: size) }
        var fresh = false
        for cell in cells where cell.col >= 0 && cell.row >= 0 && cell.col < columns && cell.row < rows {
            let index = cell.row * columns + cell.col
            let mask = UInt8(1 << (index % 8))
            if bits[index / 8] & mask == 0 {
                bits[index / 8] |= mask
                fresh = true
            }
        }
        guard fresh else { return false }
        seen[mapID] = bits
        exploredVersion += 1
        return true
    }

    // MARK: - Friends & party

    /// The adventurers you've befriended (not the guests in your party).
    var friends: [Adventurer] { (data.friends ?? []).filter { $0.guest != true } }

    /// Everyone in your party, friends and guests (`Adventurer.guest`).
    var partyMembers: [Adventurer] {
        (data.partyIDs ?? []).compactMap { id in data.friends?.first { $0.id == id } }
    }

    /// Who's in your party without being your friend.
    var partyGuests: [Adventurer] { partyMembers.filter { $0.guest == true } }

    /// The friends in your party who are with you, not waiting somewhere for you to come back for
    /// them: they walk and fight beside you.
    var friendsAtYourSide: [Adventurer] { partyMembers.filter { $0.waitingAt == nil } }

    /// How strong your side is in a fight, as the levels of everyone who'd stand with you added up:
    /// you, your companion while it's up, and everyone fighting beside you with theirs (a step below
    /// their own level, as they fight).
    var partyStrength: Int {
        let companion = activePet.map { $0.hp > 0 ? $0.level : 0 } ?? 0
        return data.hero.level + companion + fightersAtYourSide.map(Self.strength).reduce(0, +)
    }

    /// An adventurer's strength with their companion, the same way.
    static func strength(of adventurer: Adventurer) -> Int {
        adventurer.level + (adventurer.petSpecies == nil ? 0 : max(1, adventurer.level - 1))
    }

    /// Whether a red-named troublemaker dares pick a fight with you: only one about as strong as
    /// your side or stronger (nine tenths of it, with their companion). Much stronger, or with a
    /// party that's more than a match together, and they leave you be.
    func dares(_ rival: Adventurer) -> Bool {
        Self.strength(of: rival) * 10 >= partyStrength * 9
    }

    func isFriend(_ adventurer: Adventurer) -> Bool { friends.contains { $0.id == adventurer.id } }
    func isInParty(_ adventurer: Adventurer) -> Bool { data.partyIDs?.contains(adventurer.id) == true }

    /// Most adventurers are happy to be friends; the grumpy red-named ones aren't. A guest in your
    /// party becomes a friend, and stays one after they leave it.
    @discardableResult
    func befriend(_ adventurer: Adventurer) -> Bool {
        guard !isFriend(adventurer), !adventurer.hostile else { return false }
        if let index = data.friends?.firstIndex(where: { $0.id == adventurer.id }) {
            data.friends?[index].guest = nil
        } else {
            var friend = adventurer
            friend.hostile = false
            data.friends = (data.friends ?? []) + [friend]
        }
        post(L("{name} is now your friend!", ["name": adventurer.name]), .reward)
        checkTitles()
        save()
        return true
    }

    /// Brings `id` into your party: a friend, or anyone else about (`met`, as you met them), who comes
    /// along as a guest (`Adventurer.guest`): you don't have to be friends to party up (playtesting
    /// 2026-10-26: "I shouldn't need to befriend someone to invite them to my party").
    func invite(_ id: UUID, met: Adventurer? = nil) {
        guard data.partyIDs?.contains(id) != true, !partyIsFull, adventurersAround.contains(id) else { return }
        if data.friends?.contains(where: { $0.id == id }) != true {
            guard var guest = met, guest.id == id, !guest.hostile else { return }
            guest.guest = true
            guest.waitingAt = nil
            data.friends = (data.friends ?? []) + [guest]
        }
        guard let friend = data.friends?.first(where: { $0.id == id }) else { return }
        // Friends keep up with you, and save where you last did. Read first, then write: the right
        // side of an optional-chained write runs while the write holds `data`, so reading `data`
        // there (`checkpoint` does) trips Swift's exclusivity check and the game aborts.
        let level = max(friend.level, data.hero.level - 1)
        let saved = checkpoint
        if let index = data.friends?.firstIndex(where: { $0.id == id }) {
            data.friends?[index].level = level
            data.friends?[index].waitingAt = nil
            data.friends?[index].checkpoint = saved
        }
        data.partyIDs = (data.partyIDs ?? []) + [id]
        var leaves = data.partyLeaves ?? [:]
        leaves[id.uuidString] = Date().addingTimeInterval(stayLength())
        data.partyLeaves = leaves
        post(L("{name} joined your party!", ["name": friend.name]), .reward)
        save()
    }

    /// `quietly`: no line in the chat (a friend whose time ran out while you were away, `passPartyTime`).
    func leaveParty(_ id: UUID, quietly: Bool = false) {
        guard let friend = data.friends?.first(where: { $0.id == id }) else { return }
        data.partyIDs?.removeAll { $0 == id }
        data.partyLeaves?[id.uuidString] = nil
        if let index = data.friends?.firstIndex(where: { $0.id == id }) {
            data.friends?[index].waitingAt = nil
        }
        if friend.guest == true {
            // Not a friend: gone from your list, still about to ask along again.
            data.friends?.removeAll { $0.id == id }
            var parted = friend
            parted.guest = nil
            parted.waitingAt = nil
            partedGuests[id] = parted
        }
        if !quietly { post(L("{name} left the party. See you around!", ["name": friend.name])) }
        save()
    }

    /// A friend who was waiting for you: you've found them, and off you go together again.
    func rejoin(_ id: UUID) {
        guard let index = data.friends?.firstIndex(where: { $0.id == id }), let friend = data.friends?[index],
              friend.waitingAt != nil else { return }
        data.friends?[index].waitingAt = nil
        post(L("{name} is back with you!", ["name": friend.name]), .reward)
        save()
    }

    /// Where a friend in your party is waiting for you ("the Sunny Meadow entrance", "Meadowbrook"),
    /// or nil while they're at your side.
    func whereabouts(of friend: Adventurer) -> String? {
        guard let spot = data.friends?.first(where: { $0.id == friend.id })?.waitingAt else { return nil }
        if spot.position == nil { return checkpointName(Checkpoint(mapID: spot.mapID, entry: spot.entry)) }
        return content.map(spot.mapID)?.name ?? L("somewhere")
    }

    func unfriend(_ id: UUID) {
        leaveParty(id)
        data.friends?.removeAll { $0.id == id }
        save()
    }

    func stats(of adventurer: Adventurer) -> Stats {
        content.race(adventurer.raceID).base + content.classDef(adventurer.classID).growth * (adventurer.level - 1)
    }

    func skills(of adventurer: Adventurer) -> [SkillDef] {
        content.classDef(adventurer.classID).skills.filter { $0.level <= adventurer.level }.compactMap { content.skill($0.skill) }
    }

    /// Their walk sheet in their colours, in the armour they wear.
    func artID(for adventurer: Adventurer) -> String {
        Self.registerAdventurer(adventurer)
    }

    /// Draws another adventurer like a hero, in the armour that suits them (`armor(for:)`), the
    /// gloves, boots and necklace they have on (`trinkets(for:)`) and in a festive season, the hat
    /// they wear for it (`hat(for:)`).
    static func registerAdventurer(_ adventurer: Adventurer) -> String {
        // In the cartoon style, every bot as the hero is drawn (Jurgen, 2026-12-08): see `registerCartoonBot`.
        if drawsCartoonHero, let id = registerCartoonBot(adventurer) { return id }
        // A festive scarf is a necklace: worn in place of theirs.
        let festive = Self.hat(for: adventurer)
        let armor = Self.armor(for: adventurer)
        // The hat that goes with their armour, unless a festive one is on their head.
        let headpiece = festive?.type == .head ? nil : Self.headpiece(of: armor)
        return registerPerson(race: adventurer.raceID, look: adventurer.look, armor: armor,
                              worn: Self.trinkets(for: adventurer).filter { $0.type != festive?.type } + [festive, headpiece].compactMap { $0 },
                              weapon: Self.weapon(for: adventurer))
    }

    /// A bot in the cartoon hero's artwork (Jurgen, 2026-12-08: "all bot players in the game should now use
    /// the new hero artwork"): the hero's starter tunic (art/outfits/cartoon-bots.json `outfits`), no
    /// armour, wearables, cape or weapon while those are paused, never a dwarf (drawn as a human), and
    /// told apart by hair colour (`cartoonBotHair`) on their own hairstyle's sheet. Nil where the sheets
    /// aren't there, and they're drawn as before.
    static func registerCartoonBot(_ adventurer: Adventurer) -> String? {
        guard let looks = OutfitArt.shared.botLooks, let outfit = looks.outfits.first else { return nil }
        let appearance = Content.appearanceRaceID(adventurer.raceID)
        let raceID = OutfitArt.shared.hasCartoonRace(appearance) ? appearance : "human"
        var look = adventurer.look
        look.hair = cartoonBotHair(for: adventurer, palette: looks.hair)
        let race = Content.shared.race(raceID)
        guard OutfitArt.shared.cartoonFitting(race: raceID, style: style(for: look, race: race), look: look, outfit: outfit) != nil else { return nil }
        let id = "bot:\(raceID):\(look.key):\(outfit)"
        registerArt(id, race: race, look: look, armor: nil, cartoonOutfit: outfit, key: id)
        return id
    }

    /// Each bot's cartoon hair colour, kept for the run: the palette's least-handed-out colour when they're
    /// first drawn (ties in the palette's order), so any nine bots met in a row all differ.
    private static var botHair: [UUID: String] = [:]
    /// The hero's own hair colour (the game last opened), which no bot gets while there's another: with
    /// one outfit, hair is all that tells them apart (iOS App Designer, 2026-12-08: bots shared the
    /// hero's orange).
    static var playerHair: String?
    private static func cartoonBotHair(for adventurer: Adventurer, palette full: [String]) -> String {
        if let hair = botHair[adventurer.id] { return hair }
        let others = full.filter { $0 != playerHair }
        let palette = others.isEmpty ? full : others
        guard !palette.isEmpty else { return adventurer.look.hair }
        var counts = Dictionary(uniqueKeysWithValues: palette.map { ($0, 0) })
        for hair in botHair.values where counts[hair] != nil { counts[hair, default: 0] += 1 }
        let hair = palette.min { counts[$0, default: 0] < counts[$1, default: 0] } ?? palette[0]
        botHair[adventurer.id] = hair
        return hair
    }

    /// Someone of a race and look (a villager in plain clothes without `armor`), drawn from the same
    /// paper-doll layers as a hero, so their hair takes its colour on every shade too (a whole-sheet
    /// recolour leaves the ginger's deep reds and pale tips).
    static func registerPerson(race sourceRaceID: String, look: Look, armor: ItemDef? = nil, worn: [ItemDef] = [],
                               weapon: ItemDef? = nil, allowsTownArt: Bool = true, allowPaused: Bool = false) -> String {
        let raceID = allowPaused ? sourceRaceID : Content.appearanceRaceID(sourceRaceID)
        let id = "adv:\(raceID):\(look.key):\(armor?.id ?? "-")" + worn.map { ":" + $0.id }.joined()
            + ":\(weapon?.id ?? "-"):\(allowsTownArt ? "town" : "classic")"
        let race = Content.shared.race(raceID)
        registerArt(id, race: race, look: look, armor: armor, worn: worn,
                    weapon: weapon, allowsTownArt: allowsTownArt, key: id)
        return id
    }

    /// Named characters based on the retired dwarf sheets keep their identity and quest
    /// roles. Their existing art remains bundled so it can return with the race.
    static func temporaryHumanNPCArt(_ id: String) -> String? {
        guard Content.pausedAppearanceRaces.contains("dwarf"), let look = temporaryHumanNPCLooks[id] else { return nil }
        return registerPerson(race: "human", look: look)
    }

    private static let temporaryHumanNPCLooks: [String: Look] = [
        "npc_beekeeper_barnaby": Look(hair: "brown", outfit: "gold", skin: "tan", style: "bob"),
        "npc_captain": Look(hair: "white", outfit: "blue", skin: "fair", style: "swept"),
        "npc_chandler_mabbott": Look(hair: "blonde", outfit: "red", skin: "fair", style: "long"),
        "npc_charcoal_hettie": Look(hair: "black", outfit: "black", skin: "brown", gender: "female", style: "shoulder"),
        "npc_chief": Look(hair: "white", outfit: "red", skin: "fair", style: "long"),
        "npc_cooper_beatrix": Look(hair: "brown", outfit: "red", skin: "tan", gender: "female", style: "braids"),
        "npc_emerald_guard": Look(hair: "black", outfit: "green", skin: "brown", style: "messy"),
        "npc_foreman_barrowby": Look(hair: "brown", outfit: "red", skin: "tan", style: "bob"),
        "npc_foreman_dobbs": Look(hair: "black", outfit: "gold", skin: "tan", style: "swept"),
        "npc_icecarver_sigrun": Look(hair: "blonde", outfit: "blue", skin: "fair", gender: "female", style: "ponytail"),
        "npc_innkeeper_bartholomew": Look(hair: "brown", outfit: "white", skin: "tan", style: "crop"),
        "npc_kitewright_bryn": Look(hair: "blonde", outfit: "red", skin: "rosy", gender: "female", style: "shoulder"),
        "npc_netmender_oskar": Look(hair: "white", outfit: "blue", skin: "rosy", style: "crop"),
        "npc_prospector_flint": Look(hair: "white", outfit: "green", skin: "fair", style: "messy"),
        "npc_roaster_bastian": Look(hair: "ginger", outfit: "gold", skin: "tan", style: "crop"),
        "npc_saltpanner_morrow": Look(hair: "white", outfit: "blue", skin: "tan", style: "bob"),
        "npc_smelter_bruna": Look(hair: "black", outfit: "red", skin: "brown", gender: "female", style: "long"),
        "npc_smith": Look(hair: "black", outfit: "black", skin: "tan", style: "crop"),
        "npc_toffee_tibbs": Look(hair: "black", outfit: "gold", skin: "tan", style: "spiky"),
        "npc_toymender_otto": Look(hair: "white", outfit: "white", skin: "fair", style: "bob"),
        "npc_trader": Look(hair: "ginger", outfit: "black", skin: "tan", style: "messy"),
        "npc_warrior": Look(hair: "black", outfit: "blue", skin: "tan", style: "swept"),
    ]

    /// The armour another adventurer wears, like a player would: one their class can wear at their
    /// level, mostly of the best kind (a third of the time the kind before it). Novices wear tunics
    /// and leather vests. The same adventurer always picks the same, until they outgrow it.
    static func armor(for adventurer: Adventurer) -> ItemDef? {
        // Never a quest treasure: those are yours alone. Never an outfit either: adventurers dress as
        // they did before outfits came (the same seed, the same armour).
        let wearable = Content.shared.items.filter {
            $0.type == .armor && $0.outfit == nil && ($0.level ?? 1) <= adventurer.level && ($0.classes?.contains(adventurer.classID) ?? true)
                && !Content.shared.isTreasure($0.id)
        }
        let tiers = Set(wearable.map { $0.level ?? 1 }).sorted(by: >)
        guard let best = tiers.first else { return nil }
        let seed = Self.seed(adventurer.id)
        let tier = tiers.count > 1 && seed % 3 == 0 ? tiers[1] : best
        let choices = wearable.filter { ($0.level ?? 1) == tier }
        return dyed(choices[Int((seed / 3) % UInt64(choices.count))], for: adventurer)
    }

    /// The hat that goes with an armour (`ItemDef.headpiece`), in the armour's dye if it's dyed.
    static func headpiece(of armor: ItemDef?) -> ItemDef? {
        guard let id = armor?.headpiece else { return nil }
        let dyed = armor?.dyeID.flatMap { Content.shared.item(ItemDef.dyedID(id, with: $0)) }
        return dyed ?? Content.shared.item(id)
    }

    /// Some adventurers dye their gear, as you can (playtesting 2026-10-30: "The bots in the game should
    /// also have dyed stuff (not all of them of course)"): about one in four, each in a colour of their
    /// own on everything of theirs that takes a dye (`ItemDef.canBeDyed`), the hat with the armour; half
    /// of them leave their weapon as it is. The same colour every time, like the gear itself.
    private static func dyed(_ item: ItemDef?, for adventurer: Adventurer, weapon: Bool = false) -> ItemDef? {
        guard let item, item.canBeDyed, !item.isDyed else { return item }
        let seed = Self.seed(adventurer.id) / 17
        guard seed % 4 == 0, !(weapon && (seed / 4) % 2 == 0) else { return item }
        let dyes = Content.shared.items.filter { $0.dye != nil }
        guard !dyes.isEmpty else { return item }
        let dye = dyes[Int((seed / 8) % UInt64(dyes.count))]
        return Content.shared.item(ItemDef.dyedID(item.id, with: dye.id)) ?? item
    }

    /// The weapon an adventurer fights with, in their hand on the map and in battle: one for their
    /// class, of the best kind they're old enough for (a kind lower for a third of them), the same
    /// one every time, like their armour.
    static func weapon(for adventurer: Adventurer) -> ItemDef? {
        let usable = Content.shared.items.filter {
            $0.type == .weapon && ($0.level ?? 1) <= adventurer.level && ($0.classes?.contains(adventurer.classID) ?? true)
                && !Content.shared.isTreasure($0.id)
        }
        let tiers = Set(usable.map { $0.level ?? 1 }).sorted(by: >)
        guard let best = tiers.first else { return nil }
        // A different draw from their armour's, so the two don't always step down together.
        let seed = Self.seed(adventurer.id) / 11
        let tier = tiers.count > 1 && seed % 3 == 0 ? tiers[1] : best
        let choices = usable.filter { ($0.level ?? 1) == tier }
        return dyed(choices[Int((seed / 3) % UInt64(choices.count))], for: adventurer, weapon: true)
    }

    /// The gloves, boots and necklace an adventurer has on, each like their armour: of the best kind
    /// for their level and class, never a quest treasure. A third go without each, the same ones
    /// every time.
    static func trinkets(for adventurer: Adventurer) -> [ItemDef] {
        let seed = Self.seed(adventurer.id) / 7
        let slots: [ItemType] = [.gloves, .boots, .necklace]
        return slots.indices.compactMap { index -> ItemDef? in
            let slot = slots[index]
            let draw = seed >> UInt64(index * 6)
            guard draw % 3 != 0 else { return nil }
            let wearable = Content.shared.items.filter {
                $0.type == slot && ($0.level ?? 1) <= adventurer.level && ($0.classes?.contains(adventurer.classID) ?? true)
                    && !Content.shared.isTreasure($0.id) && !Content.shared.isFestive($0.id)
            }
            guard let best = wearable.map({ $0.level ?? 1 }).max() else { return nil }
            let choices = wearable.filter { ($0.level ?? 1) == best }
            return dyed(choices[Int((draw / 3) % UInt64(choices.count))], for: adventurer)
        }
    }

    /// The hat an adventurer wears in a festive season (rewards.json `seasons`): one of its hats (or
    /// scarves) for half of them, the same one all season.
    static func hat(for adventurer: Adventurer, on date: Date = GameSession.today) -> ItemDef? {
        guard let festive = season(on: date)?.season, !festive.hats.isEmpty else { return nil }
        let seed = Self.seed(adventurer.id) / 13
        guard seed % 2 == 0 else { return nil }
        return Content.shared.item(festive.hats[Int((seed / 2) % UInt64(festive.hats.count))])
    }

    /// The same number for the same adventurer on every launch (Swift's own hashes change each run).
    private static func seed(_ id: UUID) -> UInt64 {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in id.uuidString.utf8 { hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211 }
        return hash
    }

    /// Party friends grow with you: after every win, the ones at your side keep up to a level behind
    /// you (with `standing`, only those still on their feet at the end; out cold, they learn nothing
    /// from it, like you). Returns who went up, with their new level.
    @discardableResult
    func growParty(standing: Set<UUID>? = nil) -> [(id: UUID, name: String, level: Int)] {
        let level = data.hero.level - 1
        let party = Set(data.partyIDs ?? [])
        guard var friends = data.friends else { return [] }
        var grown: [(id: UUID, name: String, level: Int)] = []
        for index in friends.indices where party.contains(friends[index].id) && friends[index].waitingAt == nil
            && standing?.contains(friends[index].id) != false && friends[index].level < level {
            friends[index].level = level
            grown.append((id: friends[index].id, name: friends[index].name, level: level))
        }
        data.friends = friends
        return grown
    }

    /// Full party: `id` stays behind (it may be the newcomer), and the newcomer takes its place.
    func leaveBehind(_ id: UUID) {
        guard let newcomer = pendingPet else { return }
        pendingPet = nil
        if id == newcomer.id {
            post(L("{pet} waves goodbye and hops back to the wild.", ["pet": newcomer.name]))
            return
        }
        guard let index = data.pets.firstIndex(where: { $0.id == id }) else { return }
        let parting = data.pets.remove(at: index)
        data.pets.append(newcomer)
        if data.activePetID == parting.id { data.activePetID = newcomer.id }
        post(L("{parting} stays behind. {pet} joined your party!", ["parting": parting.name, "pet": newcomer.name]), .reward)
        save()
    }

    func setActivePet(_ id: UUID) {
        guard data.pets.contains(where: { $0.id == id }) else { return }
        data.activePetID = id
    }

    /// Adds EXP to a companion and returns how many levels it gained.
    @discardableResult
    func gainPetEXP(_ id: UUID, _ amount: Int) -> Int {
        guard amount > 0, let index = data.pets.firstIndex(where: { $0.id == id }) else { return 0 }
        guard data.pets[index].level < Self.levelCap else { return 0 }
        data.pets[index].exp += amount
        var levels = 0
        while data.pets[index].level < Self.levelCap, data.pets[index].exp >= Self.expToNext(level: data.pets[index].level) {
            data.pets[index].exp -= Self.expToNext(level: data.pets[index].level)
            data.pets[index].level += 1
            levels += 1
        }
        if levels > 0 {
            let stats = stats(of: data.pets[index])
            data.pets[index].hp = stats.hp
            data.pets[index].mp = stats.mp
        }
        return levels
    }

    /// The healer: everyone back to full.
    func restParty() {
        SoundEffects.shared.play(.heal)
        restoreHero()
        for index in data.pets.indices {
            let stats = stats(of: data.pets[index])
            data.pets[index].hp = stats.hp
            data.pets[index].mp = stats.mp
        }
        // Friends in your party rest up too.
        if var friends = data.friends {
            for index in friends.indices {
                friends[index].hp = nil
                friends[index].mp = nil
            }
            data.friends = friends
        }
    }

    /// Where you wake up after fainting, and the first town Bridge of Light and Homeward Feathers
    /// offer to take you to (`townDestinations`): the square of the last town you walked into.
    /// (An older save could hold a wild map's entrance; that becomes the town nearest to it.)
    var checkpoint: Checkpoint {
        inTown(data.checkpoint) ?? Checkpoint(mapID: content.startMap, entry: nil)
    }

    /// A saved checkpoint as a town's square: itself if it's in a town, else the town fewest roads
    /// away from it.
    func inTown(_ point: Checkpoint?) -> Checkpoint? {
        guard let point else { return nil }
        if content.map(point.mapID)?.fence == true { return Checkpoint(mapID: point.mapID, entry: nil) }
        return nearestTown(to: point.mapID).map { Checkpoint(mapID: $0, entry: nil) }
    }

    /// The town fewest roads away from `mapID` (searching outward along the maps' exits, both ways).
    func nearestTown(to mapID: String) -> String? {
        var seen: Set<String> = [mapID]
        var frontier = [mapID]
        while !frontier.isEmpty {
            var next: [String] = []
            for id in frontier {
                guard let map = content.map(id) else { continue }
                if map.fence == true { return id }
                // A cave's levels count as roads too, by their stairs (`NPCRole.stairs`).
                let stairs = (map.npcs ?? []).compactMap { $0.role == .stairs ? $0.to : nil }
                let roads = map.exits.map(\.to) + content.maps.filter { $0.exits.contains { $0.to == id } }.map(\.id) + stairs
                for other in roads where seen.insert(other).inserted { next.append(other) }
            }
            frontier = next
        }
        return nil
    }

    /// Behind the loading card (a cave's mouth, its stairs, a feather, a shard, a waystone, a ship,
    /// waking at your checkpoint) the clock skips ahead: an hour by day, three at night
    /// (`GameClock.skippedMinutes`), so a night out exploring isn't long.
    func skipTimeOnTravel() {
        let start = data.startedAt ?? GameClock.origin
        let hour = GameClock.hours(since: start).truncatingRemainder(dividingBy: 24)
        data.startedAt = start.addingTimeInterval(-GameClock.skippedMinutes(atHour: hour) * 60)
    }

    /// Walking into a town makes its square your checkpoint, and the friends at your side save there
    /// with you. Wild maps don't: waking up at the edge of a zone too hard for you could leave you
    /// fainting there over and over.
    func reachCheckpoint(_ map: MapDef) {
        guard map.fence == true else { return }
        let point = Checkpoint(mapID: map.id, entry: nil)
        let beside = Set(friendsAtYourSide.map(\.id))
        if var friends = data.friends, friends.contains(where: { beside.contains($0.id) && $0.checkpoint != point }) {
            for index in friends.indices where beside.contains(friends[index].id) {
                friends[index].checkpoint = point
            }
            data.friends = friends
        }
        guard point != data.checkpoint else { return }
        data.checkpoint = point
        post(L("Checkpoint saved at {place}.", ["place": checkpointName(point)]), .quest)
    }

    /// Where Bridge of Light and Homeward Feathers can take you: every town you've been to but the one
    /// you're in (by its map's id), your checkpoint first, then the rest in the order the world lists
    /// them. Never a waystone (playtesting 2026-11-01: "You shouldn't be able to use the feather item to
    /// go to a waystone"): that's a Waystone Shard's.
    var townDestinations: [String] {
        let towns = content.maps.filter { $0.fence == true && $0.id != data.mapID && hasVisited($0.id) }.map(\.id)
        let home = checkpoint.mapID
        return towns.filter { $0 == home } + towns.filter { $0 != home }
    }

    /// Where a Waystone Shard, or a waystone you touch, can take you: every waystone you've woken but
    /// one in the land you're in (by its own id). A waystone goes only to waystones (playtesting
    /// 2026-11-01), towns are Bridge of Light's and the feathers'.
    var waystoneDestinations: [String] {
        content.maps.filter { $0.id != data.mapID }
            .flatMap { $0.npcs ?? [] }
            .filter { $0.role == .waystone && isAwake($0) }
            .map(\.id)
    }

    /// A waystone (`NPCRole.waystone`) is awake once the quest that wakes it (`NPCDef.quest`) is
    /// done.
    func isAwake(_ waystone: NPCDef) -> Bool {
        guard let quest = waystone.quest else { return true }
        return data.quests[quest]?.state == .completed
    }

    func checkpointName(_ point: Checkpoint) -> String {
        let name = content.map(point.mapID)?.name ?? L("town")
        return point.entry == nil ? name : L("the {map} entrance", ["map": name])
    }

    /// After a fight, the party may split up. Whoever fainted wakes up at their own checkpoint: you at
    /// yours (`faint()`), each friend at theirs. Friends still standing when you fell stay where the
    /// fight was. Either way they wait there until you come back for them (`rejoin`); a friend who
    /// wakes up where you do is right beside you again. Returns what happened, for the battle log.
    func partWays(fainted: Set<UUID>, heroFainted: Bool) -> [String] {
        let here = Spot(mapID: data.mapID, position: playerPosition.map { [Double($0.x), Double($0.y)] })
        var lines: [String] = []
        var wokeWithYou: [String] = []
        var stayed: [String] = []
        for friend in friendsAtYourSide {
            guard let index = data.friends?.firstIndex(where: { $0.id == friend.id }) else { continue }
            if fainted.contains(friend.id) {
                // Rested when they wake, as you are: full HP and MP.
                let stats = stats(of: friend)
                data.friends?[index].hp = stats.hp
                data.friends?[index].mp = stats.mp
                let home = inTown(friend.checkpoint) ?? checkpoint
                if heroFainted && home == checkpoint {
                    wokeWithYou.append(friend.name)
                } else {
                    data.friends?[index].waitingAt = Spot(mapID: home.mapID, entry: home.entry)
                    lines.append(L("{name} fainted and wakes up at {place}.", ["name": friend.name, "place": checkpointName(home)]))
                }
            } else if heroFainted {
                data.friends?[index].waitingAt = here
                stayed.append(friend.name)
            }
        }
        if heroFainted {
            faint()
            let place = checkpointName(checkpoint)
            lines.insert(L("{names} wake up at {place}, fully rested.", ["names": Self.listed([L("You")] + wokeWithYou), "place": place]), at: 0)
        }
        if !stayed.isEmpty {
            lines.append(stayed.count == 1
                ? L("{names} waits for you where you fell.", ["names": Self.listed(stayed)])
                : L("{names} wait for you where you fell.", ["names": Self.listed(stayed)]))
        }
        return lines
    }

    /// "Maple", "Maple and Kip", "Maple, Kip and Sprout".
    static func listed(_ names: [String]) -> String {
        guard let last = names.last else { return "" }
        return names.count > 1 ? L("{names} and {last}", ["names": names.dropLast().joined(separator: ", "), "last": last]) : last
    }

    /// Lost a battle: wake up at the last checkpoint with full HP and MP, your companions too
    /// (playtesting 2026-11-01: "After you die you should have full hp and mp again"; it had been
    /// half, and a companion that fell woke on 1 HP).
    func faint() {
        restoreHero()
        for index in data.pets.indices {
            let stats = stats(of: data.pets[index])
            data.pets[index].hp = stats.hp
            data.pets[index].mp = stats.mp
        }
        data.mapID = checkpoint.mapID
        playerPosition = nil
    }

    // MARK: - Eggs & chests

    /// Whether a chest stands open and empty: opened, and not filled again yet (`refillsAt`).
    func isOpened(_ chestID: String) -> Bool {
        guard data.openedChests?.contains(chestID) == true else { return false }
        return refillsAt(chestID).map { $0 > Date() } ?? false
    }

    /// When a chest you've opened has something new in it: `rewards.chests.refillHours` after you
    /// last opened it. None for one opened before chests filled again (it's full already).
    func refillsAt(_ chestID: String) -> Date? {
        guard let opened = data.chestsOpenedAt?[chestID], let rules = content.rewards.chests else { return nil }
        return opened.addingTimeInterval(rules.refillHours * 3600)
    }

    /// Whether a chest can be opened yet (its quest, if it has one, has to be accepted first).
    func canOpen(_ chest: NPCDef) -> Bool {
        guard !isOpened(chest.id) else { return false }
        guard let questID = chest.quest else { return true }
        return data.quests[questID] != nil
    }

    /// Opens a chest and returns the item inside: the first time its own treasure (`gives`), and
    /// each time it's filled again after that, gold and something new for its level (`refill`).
    @discardableResult
    func openChest(_ chest: NPCDef) -> ItemDef? {
        guard canOpen(chest), let id = chest.gives, let treasure = content.item(id) else { return nil }
        var found = treasure, gold = 0
        if data.openedChests?.contains(chest.id) == true {
            let filled = refill(level: treasure.level ?? data.hero.level)
            guard let item = filled.item else { return nil }
            found = item
            gold = filled.gold
        } else {
            data.openedChests = (data.openedChests ?? []) + [chest.id]
        }
        // A chest's paused gear (`ItemType.pausedWearables`) gives way to what a refilled chest holds.
        if found.type.isPaused, let other = content.rewards.chests?.items.compactMap(content.item).filter({ !$0.type.isPaused }).randomElement() {
            found = other
        }
        guard hasRoom(for: [found.id]) else {
            post(L("Your bag is full. Make room, then open the chest."), .system)
            return nil
        }
        addItem(found.id)
        gainGold(gold)
        data.chestsOpenedAt = (data.chestsOpenedAt ?? [:]).merging([chest.id: Date()]) { $1 }
        SoundEffects.shared.play(.chest)
        record(.collect, target: "gift_box")
        // In the chat; the chest's own window shows them (`TreasureCard`), so no toasts.
        post(L("Found {item} in the treasure chest!", ["item": found.name]), .reward, toast: false)
        if gold > 0 { post(L("+{gold} gold", ["gold": gold]), .reward, toast: false) }
        return found
    }

    /// What a chest holds when it's filled again, for its `level` (its own treasure's): gold, and a
    /// piece of gear around that level (`equipmentDrop`) `gearChance` of the time, else one of its
    /// `items` (rewards.json `chests`).
    private func refill(level: Int) -> (gold: Int, item: ItemDef?) {
        guard let rules = content.rewards.chests else { return (0, nil) }
        let gear = Double.random(in: 0..<1) < rules.gearChance ? equipmentDrop(level: level) : nil
        return (rules.goldPerLevel * level, gear ?? rules.items.randomElement().flatMap(content.item))
    }

    /// Hatches an egg from the bag into a new companion.
    func hatch(_ eggID: String) -> Pet? {
        guard let egg = content.item(eggID), let pool = egg.hatches, !pool.isEmpty, count(of: eggID) > 0 else { return nil }
        let species = data.eggSpecies.flatMap { pool.contains($0) ? $0 : nil } ?? pool.randomElement()!
        guard let pet = makePet(species: species, level: 1), data.pets.count < Self.maxPets else { return nil }
        SoundEffects.shared.play(.hatch)
        Haptics.success()
        removeItem(eggID)
        addPet(pet, countsForQuests: false)
        data.activePetID = pet.id
        post(L("{pet} hatched and joined you!", ["pet": pet.name]), .reward)
        record(.hatch, target: nil)
        return pet
    }

    // MARK: - Items

    func count(of id: String) -> Int { data.inventory[id] ?? 0 }

    /// Into the bag, if they fit: each one takes one of its 50 slots (`GameSession+Bank`). False, and a
    /// note, when the bag hasn't room for them all: they're left behind. `force`: put in whatever the
    /// bag holds (what an older save is owed, a quest's own things).
    @discardableResult
    func addItem(_ id: String, _ amount: Int = 1, force: Bool = false) -> Bool {
        guard amount > 0 else { return true }
        // Paused gear (`ItemType.pausedWearables`) isn't found, won or given for now: only an older save's
        // dues and what comes off the hero (`force`) still go in, hidden, taking no room.
        if !force, content.item(id)?.isPaused == true { return false }
        guard force || amount <= bagSlotsFree else {
            post(L("Your bag is full: {item} left behind.", ["item": content.item(id)?.name ?? id]), .reward)
            return false
        }
        data.inventory[id, default: 0] += amount
        return true
    }

    @discardableResult
    func removeItem(_ id: String) -> Bool {
        guard count(of: id) > 0 else { return false }
        data.inventory[id]! -= 1
        if data.inventory[id] == 0 { data.inventory[id] = nil }
        return true
    }

    /// What you carry to use, in your order of the bag (`GameSession+ItemOrder`), as the gear and
    /// materials are.
    var consumables: [ItemDef] {
        bagItems.filter { $0.type == .consumable }
    }

    /// What you can drink or feed in battle (not eggs or Seal Stones).
    var battleItems: [ItemDef] {
        consumables.filter { ($0.heal ?? 0) > 0 || ($0.mp ?? 0) > 0 }
    }

    var sealStones: Int {
        content.items.filter { $0.capture == true }.reduce(0) { $0 + count(of: $1.id) }
    }

    /// The kinds of Seal Stone in the bag, plainest first and a sure one (the Wishing Seal) last.
    var sealStoneKinds: [ItemDef] {
        content.items
            .filter { $0.capture == true && count(of: $0.id) > 0 }
            .sorted { ($0.sure == true ? 1 : 0, $0.sealPower ?? 1) < ($1.sure == true ? 1 : 0, $1.sealPower ?? 1) }
    }

    var bagEquipment: [ItemDef] {
        bagItems.filter { ItemType.equipmentSlots.contains($0.type) }
    }

    var bagMaterials: [ItemDef] {
        bagItems.filter { $0.type == .material }
    }

    /// Why the hero can't equip `item`, or nil if they can.
    func equipIssue(_ item: ItemDef) -> String? {
        if item.isPaused { return L("Not worn for now") }
        if let classes = item.classes, !classes.contains(data.hero.classID) {
            let names = classes.map { content.classDef($0).name }.joined(separator: ", ")
            return L("Only for {classes}", ["classes": names])
        }
        if let level = item.level, data.hero.level < level {
            return L("Needs level {level}", ["level": level])
        }
        return nil
    }

    /// What a piece of gear is worth to the hero, to tell a better one from a worse: each bonus
    /// weighted by how much their class leans on that stat (its growth next to a novice's: a
    /// fighter's Attack, a mage's Magic), and by how big that stat's numbers run (a point of HP is
    /// worth less than a point of Attack, as a novice gains 9 HP a level and 2 Attack).
    func gearValue(_ item: ItemDef) -> Double {
        guard let bonus = item.stats else { return 0 }
        let lean = heroClass.growth, plain = content.classDef("novice").growth
        let stats: [KeyPath<Stats, Int>] = [\.hp, \.mp, \.attack, \.defense, \.magic, \.speed]
        return stats.reduce(0) { total, stat in
            let scale = Double(max(1, plain[keyPath: stat]))
            return total + Double(bonus[keyPath: stat]) * Double(lean[keyPath: stat]) / (scale * scale)
        }
    }

    /// Whether `item` (in the bag) would be an upgrade: the hero can wear it now, and it's worth
    /// more to them than what they have on in its slot, or the slot is empty.
    func isUpgrade(_ item: ItemDef) -> Bool {
        guard item.type != .legs, ItemType.equipmentSlots.contains(item.type), equipIssue(item) == nil else { return false }
        guard let worn = equipped(item.type) else { return true }
        return gearValue(item) > gearValue(worn) + 0.001
    }

    /// The best upgrade in the bag for `slot`, if there is one: the Character screen marks the slot.
    func upgrade(for slot: ItemType) -> ItemDef? {
        bagEquipment.filter { $0.type == slot && isUpgrade($0) }.max { gearValue($0) < gearValue($1) }
    }

    /// Something in the bag would be better than what the hero wears somewhere.
    var hasGearUpgrade: Bool { bagEquipment.contains { isUpgrade($0) } }

    func equip(_ id: String) {
        guard let item = content.item(id), ItemType.equipmentSlots.contains(item.type), equipIssue(item) == nil else { return }
        // What it replaces goes in the bag, in the slot this one leaves.
        guard removeItem(id) else { return }
        SoundEffects.shared.play(.equip)
        if let old = data.hero.equipment[item.type] { addItem(old, force: true) }
        data.hero.equipment[item.type] = id
        clampHero()
        applyLook()
    }

    func unequip(_ slot: ItemType) {
        guard let id = data.hero.equipment[slot], addItem(id) else { return }
        data.hero.equipment[slot] = nil
        clampHero()
        applyLook()
    }

    /// A body armour in the bag or on the hero supplies its matching cosmetic piece.
    func claimableLegwear(for armor: ItemDef) -> ItemDef? {
        guard armor.type == .armor,
              count(of: armor.id) > 0 || data.hero.equipment.armor == armor.id,
              let legs = content.items.first(where: { $0.matchingArmor == armor.baseID }),
              !owns(legs.id),
              !lostPiles.contains(where: { ($0.items[legs.id] ?? 0) > 0 }) else { return nil }
        return legs
    }

    func claimLegwear(for armor: ItemDef) -> Bool {
        guard let legs = claimableLegwear(for: armor), addItem(legs.id) else { return false }
        save()
        return true
    }

    /// Buys `amount` of a thing from a shop, if the coins pay for them all and the bag has room.
    @discardableResult
    func buy(_ id: String, _ amount: Int = 1) -> Bool {
        guard amount > 0, let item = content.item(id) else { return false }
        let cost = item.price * amount
        guard data.gold >= cost else { return false }
        guard amount <= bagSlotsFree else {
            post(L("Your bag is full. Put something in the bank first."), .system)
            return false
        }
        data.gold -= cost
        SoundEffects.shared.play(.coins)
        addItem(id, amount)
        return true
    }

    /// How many you could buy at `price` each: as many as your coins pay for and your bag has room
    /// for (coins take no slot, so spending them frees none).
    func affordable(at price: Int) -> Int {
        guard price > 0 else { return bagSlotsFree }
        return min(data.gold / price, bagSlotsFree)
    }

    /// Whether a thing is bought and sold several at once (potions, materials, eggs...): anything
    /// but gear, which goes one piece at a time.
    static func sellsInBulk(_ item: ItemDef) -> Bool {
        !ItemType.equipmentSlots.contains(item.type)
    }

    // MARK: - Selling and trading

    /// Shops buy things back for half their price, like Fairyland Online's NPC shops.
    static func sellPrice(of item: ItemDef) -> Int { max(1, item.price / 2) }

    /// What a shop will take: anything in the bag with a price (eggs have none), dyed pieces last.
    var sellableItems: [ItemDef] {
        content.items.filter { $0.price > 0 && count(of: $0.id) > 0 } + dyedInBag.filter { $0.price > 0 }
    }

    /// Sells `amount` to a shop. Returns the gold paid, or nil if there weren't that many to sell.
    @discardableResult
    func sell(_ id: String, _ amount: Int = 1) -> Int? {
        guard amount > 0, let item = content.item(id), item.price > 0 else { return nil }
        let held = count(of: id)
        guard held >= amount else { return nil }
        data.inventory[id] = held > amount ? held - amount : nil
        let paid = Self.sellPrice(of: item) * amount
        gainGold(paid)
        SoundEffects.shared.play(.coins)
        return paid
    }

    /// One deal an adventurer offers: they buy something of yours (for more than a shop pays), or
    /// sell you something they carry (for a little over the shop price, but shops may not stock it).
    struct TradeOffer: Identifiable {
        enum Kind { case theyBuy, theySell }
        let kind: Kind
        let item: ItemDef
        /// For one.
        let price: Int
        /// Who offered it, on which in-game day, for what: a deal is made once.
        let id: String
        /// The most the deal is for: a few of a potion or a material (they'd buy that many, or
        /// carry that many), one piece of gear.
        var stock = 1
    }

    /// Today's offers from `adventurer`. They change with the in-game day, and stay put while
    /// you think it over.
    func tradeOffers(with adventurer: Adventurer, at date: Date = Date()) -> [TradeOffer] {
        let moment = GameClock.moment(at: date, since: data.startedAt)
        // The English month name, as before translations: the same deals in every language.
        let day = "\(moment.year)/\(moment.month.rawValue.capitalized)/\(moment.day)"
        var rng = SeededRandom(text: "\(adventurer.id)|\(day)")
        let done = Set(data.tradesDone ?? [])
        func offer(_ kind: TradeOffer.Kind, _ item: ItemDef, _ price: Int) -> TradeOffer? {
            let id = "\(adventurer.id)|\(day)|\(kind == .theyBuy ? "buy" : "sell")|\(item.id)"
            guard !done.contains(id) else { return nil }
            // A few of a potion or a material, from the deal's own seed, so the day's offers stay
            // the ones they were.
            var roll = SeededRandom(text: id)
            let stock = GameSession.sellsInBulk(item) ? Int.random(in: 2...5, using: &roll) : 1
            return TradeOffer(kind: kind, item: item, price: price, id: id, stock: stock)
        }
        // They want a few of your things, each of a different kind (gear, potions, materials...; playtesting
        // 2026-10-25: "they should buy a lot of different items, currently they only buy materials"), and
        // pay half again what a shop would.
        // Not a dyed piece: it's yours, in your colour.
        let byKind = Dictionary(grouping: sellableItems.filter { !$0.isDyed }, by: \.type)
        let kinds = byKind.keys.sorted { $0.rawValue < $1.rawValue }.shuffled(using: &rng)
        let wanted = kinds.prefix(3).compactMap { byKind[$0]?.randomElement(using: &rng) }
        // And they carry a few things around their level.
        let level = adventurer.level
        let goods = content.items.filter { item in
            item.price > 0 && item.capture != true && item.hatches == nil && !content.isTreasure(item.id)
                && (item.type == .consumable || item.type == .material || abs((item.level ?? 1) - level) <= 6)
        }
        let carried = Array(goods.shuffled(using: &rng).prefix(3))
        return wanted.compactMap { offer(.theyBuy, $0, max(Self.sellPrice(of: $0) + 1, Self.sellPrice(of: $0) * 3 / 2)) }
            + carried.compactMap { offer(.theySell, $0, max(1, $0.price * 11 / 10)) }
    }

    /// A market trader's sign: the first thing they're selling today, and its price.
    func marketSign(for trader: Adventurer) -> String? {
        guard let offer = tradeOffers(with: trader).first(where: { $0.kind == .theySell }) else { return nil }
        return L("{item} · {price}g", ["item": offer.item.name, "price": offer.price])
    }

    /// What a market trader calls out on the map's chat: one of today's real deals, from
    /// content/crowd.json `traderLines` ({item} and {price} for what they sell, {buy} and {price}
    /// for what they'd buy from you).
    func marketShout(for trader: Adventurer) -> String? {
        guard let offer = tradeOffers(with: trader).randomElement() else { return nil }
        let placeholder = offer.kind == .theyBuy ? "{buy}" : "{item}"
        guard let line = (content.crowd.traderLines ?? []).filter({ $0.contains(placeholder) }).randomElement() else { return nil }
        return line
            .replacingOccurrences(of: placeholder, with: offer.item.name)
            .replacingOccurrences(of: "{price}", with: "\(offer.price)")
    }

    /// Beat an adventurer and they drop everything they carry: today's goods (what they'd have sold
    /// you) go into your bag, and those deals are gone. Returns what you got.
    func takeSpoils(from adventurer: Adventurer) -> [ItemDef] {
        let goods = tradeOffers(with: adventurer).filter { $0.kind == .theySell }
        // What doesn't fit in the bag is left behind.
        let taken = goods.filter { addItem($0.item.id) }
        data.tradesDone = Array((data.tradesDone ?? []).suffix(200)) + goods.map(\.id)
        return taken.map(\.item)
    }

    /// Makes a deal, for `amount` (up to its `stock`). Returns false if you can't (not enough gold
    /// or room, or not that many of the item). A deal is made once, however many it was for.
    @discardableResult
    func trade(_ offer: TradeOffer, _ amount: Int = 1) -> Bool {
        guard amount > 0, amount <= offer.stock, !(data.tradesDone ?? []).contains(offer.id) else { return false }
        let total = offer.price * amount
        switch offer.kind {
        case .theyBuy:
            let held = count(of: offer.item.id)
            guard held >= amount else { return false }
            data.inventory[offer.item.id] = held > amount ? held - amount : nil
            gainGold(total)
        case .theySell:
            guard data.gold >= total,
                  amount <= bagSlotsFree + (data.gold == total ? 1 : 0) else { return false }
            data.gold -= total
            addItem(offer.item.id, amount)
        }
        data.tradesDone = Array((data.tradesDone ?? []).suffix(200)) + [offer.id]
        SoundEffects.shared.play(.coins)
        return true
    }

    // MARK: - Crafting
    // Fairyland Online's blacksmiths forged weapons from gathered wood, metal and gems. Here
    // monsters drop the materials, and a smith in each town turns a recipe into the weapon.

    /// Everything a smith can forge, lowest level first (not what's made by hand, `make`).
    var recipes: [ItemDef] {
        content.items.filter { $0.recipe != nil && $0.make == nil }.sorted { ($0.level ?? 1) < ($1.level ?? 1) }
    }

    struct Ingredient: Identifiable {
        let material: ItemDef
        let needed: Int
        let owned: Int
        var id: String { material.id }
    }

    /// The ingredients of `item`, in a stable order, with how many you have.
    func ingredients(of item: ItemDef) -> [Ingredient] {
        var parts: [Ingredient] = []
        for (id, needed) in (item.recipe ?? [:]).sorted(by: { $0.key < $1.key }) {
            guard let material = content.item(id) else { continue }
            parts.append(Ingredient(material: material, needed: needed, owned: count(of: id)))
        }
        return parts
    }

    func canCraft(_ item: ItemDef) -> Bool {
        guard let recipe = item.recipe, !recipe.isEmpty else { return false }
        return recipe.allSatisfy { count(of: $0.key) >= $0.value }
    }

    @discardableResult
    func craft(_ id: String) -> Bool {
        guard let item = content.item(id), canCraft(item), let recipe = item.recipe else { return false }
        // What's made goes in a slot its materials leave.
        for (material, needed) in recipe {
            data.inventory[material, default: 0] -= needed
            if data.inventory[material] == 0 { data.inventory[material] = nil }
        }
        addItem(id)
        return true
    }

    /// A material a monster of `level` might drop: mostly the newest kind it can carry, now and
    /// then the one before. Gems are the rarest.
    func materialDrop(level: Int) -> ItemDef? {
        let kinds = ["wood", "wood", "wood", "metal", "metal", "metal", "hide", "hide", "gem"]
        guard let kind = kinds.randomElement() else { return nil }
        let options = content.items
            .filter { $0.type == .material && $0.material == kind && ($0.level ?? 1) <= level }
            .sorted { ($0.level ?? 1) > ($1.level ?? 1) }
        guard !options.isEmpty else { return nil }
        return Double.random(in: 0..<1) < 0.3 && options.count > 1 ? options[1] : options[0]
    }

    /// The Homeward Feather: sold in every town shop, and now and then dropped after a won fight.
    static let featherID = "homeward_feather"
    /// The Waystone Shard: dropped now and then after a won fight, as a feather is, but half as often, and
    /// by a boss one time in two (`shardDropChance`). No shop sells it.
    static let shardID = "waystone_shard"

    /// What a beaten monster counts for in what a fight drops, by its level next to yours
    /// (playtesting 2026-10-30: a level 2 monster beaten at level 179 left five things and gold): in
    /// full from three levels under you up, a tenth more for each level over (half again at most),
    /// a tenth less for each level further under, down to a tenth. A fight is worth what its
    /// monsters are together, so more of them, and stronger ones, drop more.
    static func dropWorth(level: Int, heroLevel: Int) -> Double {
        let gap = level - heroLevel
        if gap >= 0 { return min(1.5, 1 + 0.1 * Double(gap)) }
        return max(0.1, min(1, 1 - 0.1 * Double(-gap - 3)))
    }

    /// How likely a won fight is to leave a Homeward Feather: about one in twelve for three monsters
    /// at your level (`worth`, `dropWorth`), more for more and stronger ones, and always after a boss,
    /// so a hard zone always gives you a way home.
    static func featherDropChance(boss: Bool, worth: Double) -> Double { boss ? 1 : min(0.2, 0.027 * worth) }

    /// How likely a won fight is to leave a Waystone Shard: half a feather's chance, and a boss one time in
    /// two. Higher up, more (the user, 2026-11-16: "In higher level places it should have a bit of a
    /// higher drop rate"): by the beaten monsters' `level`, half as much again at level 30, twice at
    /// 60, two and a half times from 90, a fight's chance no more than 15%.
    static func shardDropChance(boss: Bool, worth: Double, level: Int = 0) -> Double {
        guard !boss else { return 0.5 }
        let higher = 1 + min(1.5, Double(max(0, level)) / 60)
        return min(0.15, featherDropChance(boss: false, worth: worth) / 2 * higher)
    }

    /// How likely a beaten wild monster is to drop a piece of equipment: 6%, two points more for each
    /// level it has over you (up to 16%) and two less for each below, down to 2% of what it's
    /// worth (`dropWorth`: 2% to a few levels under, a fifth of a point far under), so stronger fights
    /// pay better; a rare monster 35%, and a boss always.
    static func equipmentDropChance(level: Int, heroLevel: Int, rare: Bool, boss: Bool) -> Double {
        if boss { return 1 }
        if rare { return 0.35 }
        let floor = 0.02 * dropWorth(level: level, heroLevel: heroLevel)
        return min(0.16, max(floor, 0.06 + 0.02 * Double(level - heroLevel)))
    }

    /// How many equipment drops are trinkets (gloves, necklaces, boots, rings and charms). There
    /// are only a handful of each next to dozens of weapons and armours, so by level alone they'd
    /// hardly ever turn up.
    static let accessoryShare = 1.0 / 3

    /// The piece of equipment a beaten monster of `level` drops. One time in three
    /// (`accessoryShare`) a trinket: any up to its level, the stronger ones more often.
    /// Otherwise a weapon, an armour or the hat that goes with one, from the six levels up to its own (the top three from a rare
    /// monster or a boss), the higher ones more often, and three times in four something your
    /// class can use. Bosses' own rare drops aren't in it, nor are quest treasures; those stay theirs.
    func equipmentDrop(level: Int, best: Bool = false) -> ItemDef? {
        let span = best ? 3 : 6
        let kept = Set(content.monsters.flatMap { $0.drops ?? [] }.map(\.item)).union(content.items.map(\.id).filter(content.isTreasure))
        // Past the best gear a monster can drop, it drops from the top (quest treasures go higher).
        // Gear only: a quest's pieces have levels too, past any gear's.
        let gear = content.items.filter { ItemType.equipmentSlots.contains($0.type) && $0.type != .legs && !kept.contains($0.id) }
        let top = min(level, gear.compactMap(\.level).max() ?? level)
        let accessories = content.items.filter {
            $0.type.isTrinket && !$0.type.isPaused && !kept.contains($0.id) && ($0.level ?? 1) <= top && !content.isFestive($0.id)
        }
        if !accessories.isEmpty, Double.random(in: 0..<1) < Self.accessoryShare {
            let weights = accessories.map { Double($0.level ?? 1) + 5 }
            var roll = Double.random(in: 0..<weights.reduce(0, +))
            for (item, weight) in zip(accessories, weights) {
                if roll < weight { return item }
                roll -= weight
            }
            return accessories.last
        }
        // Outfits are a shop's (their tailor's), not spoils: the gear monsters drop stays as it was.
        let pool = content.items.filter {
            ($0.type == .weapon || ($0.type == .armor && $0.outfit == nil) || ($0.type == .head && $0.headgear != nil)) && !$0.type.isPaused && !kept.contains($0.id)
                && ($0.level ?? 1) <= top && ($0.level ?? 1) > top - span
        }
        guard !pool.isEmpty else { return nil }
        let yours = pool.filter { $0.classes?.contains(data.hero.classID) ?? true }
        let choices = !yours.isEmpty && Double.random(in: 0..<1) < 0.75 ? yours : pool
        // An item at the top of the range is `span` times as likely as one at the bottom.
        let weights = choices.map { Double(($0.level ?? 1) - (top - span)) }
        var roll = Double.random(in: 0..<max(1, weights.reduce(0, +)))
        for (item, weight) in zip(choices, weights) {
            if roll < weight { return item }
            roll -= weight
        }
        return choices.last
    }

    /// Uses a potion or ether outside battle, on the hero or a companion. Returns a message.
    /// Nothing is used up when it wouldn't help (Seal Stones and eggs aren't drunk at all).
    @discardableResult
    func use(_ id: String, onPet petID: UUID? = nil) -> String? {
        guard let item = content.item(id), item.type == .consumable, count(of: id) > 0 else { return nil }
        let heal = item.heal ?? 0, mp = item.mp ?? 0
        guard heal > 0 || mp > 0 else { return nil }
        if let petID, let index = data.pets.firstIndex(where: { $0.id == petID }) {
            let stats = stats(of: data.pets[index])
            let pet = data.pets[index]
            guard (heal > 0 && pet.hp < stats.hp) || (mp > 0 && pet.mp < stats.mp) else { return L("{name} doesn't need it.", ["name": pet.name]) }
            data.pets[index].hp = min(stats.hp, pet.hp + heal)
            data.pets[index].mp = min(stats.mp, pet.mp + mp)
            removeItem(id)
            return L("{name} feels better.", ["name": pet.name])
        }
        let stats = heroStats
        guard (heal > 0 && data.hero.hp < stats.hp) || (mp > 0 && data.hero.mp < stats.mp) else { return L("{name} doesn't need it.", ["name": data.hero.name]) }
        data.hero.hp = min(stats.hp, data.hero.hp + heal)
        data.hero.mp = min(stats.mp, data.hero.mp + mp)
        removeItem(id)
        return L("{name} feels better.", ["name": data.hero.name])
    }

    /// How many of a potion or ether it takes to fill the hero (no `petID`) or a companion up, as far
    /// as it can: none when it wouldn't help.
    func usesToFill(_ id: String, onPet petID: UUID? = nil) -> Int {
        guard let item = content.item(id), item.type == .consumable else { return 0 }
        let heal = item.heal ?? 0, mp = item.mp ?? 0
        let missing: (hp: Int, mp: Int)
        if let petID {
            guard let pet = data.pets.first(where: { $0.id == petID }) else { return 0 }
            let stats = stats(of: pet)
            missing = (max(0, stats.hp - pet.hp), max(0, stats.mp - pet.mp))
        } else {
            let stats = heroStats
            missing = (max(0, stats.hp - data.hero.hp), max(0, stats.mp - data.hero.mp))
        }
        let forHP = heal > 0 ? (missing.hp + heal - 1) / heal : 0
        let forMP = mp > 0 ? (missing.mp + mp - 1) / mp : 0
        return max(forHP, forMP)
    }

    /// Uses a potion or ether up to `times` times on the same one (playtesting 2026-10-26: "select
    /// the amount"), stopping once it wouldn't help any more or there's none left. How many were
    /// used, and a message.
    @discardableResult
    func use(_ id: String, times: Int, onPet petID: UUID? = nil) -> (used: Int, note: String?) {
        var used = 0
        var note: String?
        while used < times, count(of: id) > 0 {
            let before = count(of: id)
            let result = use(id, onPet: petID)
            guard count(of: id) < before else {
                if used == 0 { note = result }
                break
            }
            used += 1
            note = result
        }
        if used > 1, let note, let name = content.item(id)?.name {
            return (used, L("{item} ×{count}: {result}", ["item": name, "count": used, "result": note]))
        }
        return (used, note)
    }

    // MARK: - Quests

    enum QuestStatus: Equatable {
        case locked
        case available
        case active(progress: Int, goal: Int)
        case ready
        case completed
    }

    enum QuestNotice {
        case available, ready
    }

    func goal(of quest: QuestDef) -> Int {
        quest.objective.type == .chooseClass || quest.objective.type == .deliver ? 1 : (quest.objective.count ?? 1)
    }

    /// How hard a quest is for the hero now: how hard it is in itself (`baseDifficulty(of:)`),
    /// eased or toughened by how the level of what it has you fight compares with the hero's
    /// (playtesting 2026-10-23: "if I need to beat enemies that are way lower level than me, the
    /// quest difficulty is easy"). Ten levels under the hero is easy whatever the quest.
    func difficulty(of quest: QuestDef) -> QuestDifficulty {
        let base = baseDifficulty(of: quest)
        guard let level = level(of: quest) else { return base }
        let gap = level - data.hero.level
        if gap <= -10 { return .easy }
        let step = gap <= -4 ? -1 : gap >= 10 ? 2 : gap >= 4 ? 1 : 0
        return QuestDifficulty(rawValue: min(max(base.rawValue + step, 1), QuestDifficulty.elite.rawValue)) ?? base
    }

    /// The level of what a quest has you fight (`Content.habitatLevel`): its target's, or for one
    /// that asks for drops, the gentlest of the monsters that drop them. Nil for one with no fight.
    func level(of quest: QuestDef) -> Int? {
        switch quest.objective.type {
        case .defeat, .capture:
            return quest.objective.target.flatMap(content.habitatLevel)
        case .bring:
            return (quest.drops ?? []).flatMap(\.from).compactMap(content.habitatLevel).min()
        case .cards, .collect, .hatch, .reachLevel, .chooseClass, .deliver:
            return nil
        }
    }

    /// How hard a quest is in itself: as it says (`QuestDef.difficulty`), else by what it asks. Fights
    /// with a boss and long hunts are hard; a handful of monsters, an errand or a level to reach is easy.
    func baseDifficulty(of quest: QuestDef) -> QuestDifficulty {
        if let set = quest.difficulty.flatMap(QuestDifficulty.init(rawValue:)) { return set }
        let count = quest.objective.count ?? 1
        switch quest.objective.type {
        case .defeat, .capture:
            if quest.objective.target.flatMap(content.monster)?.boss == true { return .hard }
            return count >= 12 ? .hard : count >= 8 ? .normal : .easy
        case .bring:
            let made = quest.objective.target.flatMap(content.item)?.make != nil
            let scarce = (quest.drops ?? []).contains { $0.chance < 0.35 }
            return made || scarce || count >= 5 ? .normal : .easy
        case .cards:
            return count >= 50 ? .hard : count >= 20 ? .normal : .easy
        case .collect, .hatch, .reachLevel, .chooseClass, .deliver:
            return .easy
        }
    }

    func status(of quest: QuestDef) -> QuestStatus {
        if let progress = data.quests[quest.id] {
            if progress.state == .completed { return .completed }
            let goal = goal(of: quest)
            let current: Int = switch quest.objective.type {
            case .defeat, .capture, .collect, .hatch: progress.count
            case .reachLevel: data.hero.level
            case .chooseClass: data.hero.classID == "novice" ? 0 : 1
            case .cards: cardCount
            case .bring: min(goal, quest.objective.target.map { count(of: $0) } ?? 0)
            case .deliver: min(goal, progress.count)
            }
            return current >= goal ? .ready : .active(progress: current, goal: goal)
        }
        let prerequisitesDone = (quest.requires ?? []).allSatisfy { data.quests[$0]?.state == .completed }
        let levelOK = data.hero.level >= (quest.minLevel ?? 1)
        return prerequisitesDone && levelOK ? .available : .locked
    }

    func quests(from giver: String) -> [QuestDef] {
        content.quests.filter { $0.giver == giver && status(of: $0) != .locked }
    }

    /// The one quest a giver talks to you about (playtesting 2026-10-25: "One should be completed
    /// first with storytelling"): one you've done to hand in, else the one you're on for them, else
    /// the next they have for you, in the game's order. Nil when they have nothing (`questGiverNote`).
    func currentQuest(from giver: String) -> QuestDef? {
        let theirs = quests(from: giver)
        return theirs.first { status(of: $0) == .ready }
            ?? theirs.first { data.quests[$0.id]?.state == .active }
            ?? theirs.first { status(of: $0) == .available }
    }

    /// Whether you're on a quest for `giver`: they give you no other till it's handed in.
    func isOnQuest(for giver: String) -> Bool {
        content.quests.contains { $0.giver == giver && data.quests[$0.id]?.state == .active }
    }

    /// What a quest giver with nothing for the hero says: why (a level to reach, someone else's
    /// quest to finish first, or nothing left at all), and once they're all done, who has work
    /// instead: the quest open to you now that suits your level best, or else the next to open.
    func questGiverNote(_ giver: String) -> String {
        let locked = content.quests.filter { $0.giver == giver && status(of: $0) == .locked }
        let done = { (id: String) in self.data.quests[id]?.state == .completed }
        if let level = locked.filter({ ($0.requires ?? []).allSatisfy(done) }).map({ $0.minLevel ?? 1 }).min() {
            return L("Come back at level {level}, and I'll have something for you.", ["level": level])
        }
        if let first = locked.flatMap({ $0.requires ?? [] }).compactMap(content.quest).first(where: { !done($0.id) }),
           let who = content.npc(first.giver), let place = content.home(ofNPC: first.giver) {
            return L("Finish “{quest}” for {giver} in {place} first, and come back to me.",
                     ["quest": first.title, "giver": who.name, "place": place.name])
        }
        var note = L("That's all I had for you. Thank you!")
        let elsewhere = content.quests.filter { $0.giver != giver }
        let opensAt = { (quest: QuestDef) in quest.minLevel ?? 1 }
        if let now = elsewhere.filter({ status(of: $0) == .available }).max(by: { opensAt($0) < opensAt($1) }),
           let who = content.npc(now.giver), let place = content.home(ofNPC: now.giver) {
            note += " " + L("{giver} in {place} has work for someone like you.", ["giver": who.name, "place": place.name])
        } else if let later = elsewhere.filter({ status(of: $0) == .locked && opensAt($0) > data.hero.level }).min(by: { opensAt($0) < opensAt($1) }),
                  let who = content.npc(later.giver), let place = content.home(ofNPC: later.giver) {
            note += " " + L("{giver} in {place} will have work for you at level {level}.",
                            ["giver": who.name, "place": place.name, "level": opensAt(later)])
        }
        return note
    }

    /// The quests you're on, the one you took last first (playtesting 2026-10-16: new quests at the
    /// top), then any taken before 0.7.19 kept no date, in the order the game lists them.
    var activeQuests: [QuestDef] {
        Self.latestFirst(content.quests.filter { data.quests[$0.id]?.state == .active }) { data.quests[$0.id]?.taken }
    }

    /// Whether a map's minimap shows only what you've seen: a dark map you don't have the whole map of.
    func isFogged(_ map: MapDef) -> Bool {
        map.ambience?.darkness != nil && !isCharted(map)
    }

    /// Whether you have a dark map's whole map (`MapDef.chart`): its quest is done.
    func isCharted(_ map: MapDef) -> Bool {
        map.chart.map { data.quests[$0]?.state == .completed } ?? false
    }

    /// A quest's number in the Quests list: where it comes in content/quests.json, from 1.
    func questNumber(_ quest: QuestDef) -> Int {
        (content.quests.firstIndex { $0.id == quest.id } ?? 0) + 1
    }

    /// The quests you've handed in, the one you finished last first, as `activeQuests`.
    var completedQuests: [QuestDef] {
        Self.latestFirst(content.quests.filter { data.quests[$0.id]?.state == .completed }) { data.quests[$0.id]?.finished }
    }

    /// `quests` with a date the latest first, then those without one in their order.
    private static func latestFirst(_ quests: [QuestDef], by date: (QuestDef) -> Date?) -> [QuestDef] {
        let dated = quests.compactMap { quest in date(quest).map { (quest: quest, date: $0) } }
        return dated.sorted { $0.date > $1.date }.map(\.quest) + quests.filter { date($0) == nil }
    }

    /// The favours you're doing that end with `npcID` (`deliver` quests you're on): something to
    /// hand them, not handed over yet.
    func errands(for npcID: String) -> [QuestDef] {
        content.quests.filter { quest in
            quest.objective.type == .deliver && quest.objective.target == npcID
                && data.quests[quest.id]?.state == .active && data.quests[quest.id]?.count == 0
        }
    }

    /// Hands over what a `deliver` quest takes to its `target` (if it's still in the bag), takes
    /// what they give back for the one who asked, and returns what they say. Nil if it isn't
    /// waiting on them.
    @discardableResult
    func deliver(_ id: String) -> String? {
        guard let quest = content.quest(id), let target = quest.objective.target, errands(for: target).contains(where: { $0.id == id })
        else { return nil }
        if let item = quest.objective.item { removeItem(item) }
        data.quests[id]?.count = 1
        SoundEffects.shared.play(.questAccept)
        let who = content.npc(target)?.name ?? target
        let giver = content.npc(quest.giver)?.name ?? quest.giver
        if let back = quest.objective.returns, let item = content.item(back) {
            addItem(back, force: true)
            post(L("{name} gave you {item}. Take it back to {giver}.", ["name": who, "item": item.name, "giver": giver]), .quest)
        } else {
            post(L("Delivered to {name}. Go back to {giver}.", ["name": who, "giver": giver]), .quest)
        }
        return quest.objective.text ?? L("For me? How kind! Tell {giver} thank you.", ["giver": giver])
    }

    func notice(for giver: String) -> QuestNotice? {
        // Someone waiting on a favour you're carrying to them.
        if !errands(for: giver).isEmpty { return .ready }
        // A chest has no "!": it's found by stumbling on it (the user, 2026-11-26).
        if content.npc(giver)?.role == .chest { return nil }
        // The weaver, with a cape you've earned to weave.
        if content.npc(giver)?.role == .weaver {
            return capeReady ? .available : nil
        }
        let statuses = content.quests.filter { $0.giver == giver }.map { status(of: $0) }
        if statuses.contains(.ready) { return .ready }
        // One quest at a time: nothing new from them while you're on one of theirs.
        if statuses.contains(.available) && !isOnQuest(for: giver) { return .available }
        return nil
    }

    /// The elder's three gifts used to be gift boxes hidden around Meadowbrook. A save from then
    /// that took his quest without finding every box gets the missing gifts now, once.
    func handOutMissingStarterGifts() {
        guard data.version < 2 else { return }
        data.version = 2
        guard data.quests["hope_of_meadowbrook"]?.state == .active else { return }
        let boxes = [("gift_box_1", "wooden_sword"), ("gift_box_2", "novice_ring"), ("gift_box_3", "pet_egg")]
        for (box, item) in boxes where data.openedChests?.contains(box) != true {
            addItem(item, force: true)
            data.openedChests = (data.openedChests ?? []) + [box]
            if let name = content.item(item)?.name { post(L("Elder Oak left you a {item}.", ["item": name]), .reward) }
        }
    }

    func acceptQuest(_ id: String, answer: QuestDef.Question.Answer? = nil) {
        guard let quest = content.quest(id), status(of: quest) == .available, !isOnQuest(for: quest.giver) else { return }
        data.quests[id] = QuestProgress(state: .active, count: 0, taken: Date())
        SoundEffects.shared.play(.questAccept)
        if let answer { data.eggSpecies = answer.egg }
        post(L("Quest accepted: {quest}", ["quest": quest.title]), .quest)
        let starters = quest.starterItems ?? []
        // A quest's own things: they go in whatever the bag holds.
        for item in starters { addItem(item, force: true) }
        // "Received 3 Seal Stones." / "Received Wooden Sword, Novice Ring and Pet Egg."
        if let list = itemList(starters) {
            post(L("Received {items}.", ["items": list]), .reward)
        }
    }

    /// What the quests you're on have a beaten wild monster of `species` drop (`QuestDef.drops`):
    /// each item one wants that it drops, as often as its chance has it, till you have enough.
    func questDrops(from species: String) -> [ItemDef] {
        var found: [ItemDef] = []
        // Not once you've what it asks for (a carved flute: no more driftwood for it).
        for quest in activeQuests where status(of: quest) != .ready {
            for drop in quest.drops ?? [] where drop.from.contains(species) {
                let enough = drop.upTo ?? goal(of: quest)
                guard count(of: drop.item) < enough, let item = content.item(drop.item),
                      Double.random(in: 0..<1) < drop.chance, addItem(item.id) else { continue }
                found.append(item)
            }
        }
        return found
    }

    /// What you could make by hand from the bag with `item` (`ItemDef.make`): the thing a quest you're
    /// on asks you to bring, carved or joined from it, if you haven't got it yet; or, from a gem, its dye
    /// (mixed with a Sheepskin: offered on the gem's card, not the Sheepskin's, which goes into them all).
    func handmade(using item: ItemDef) -> ItemDef? {
        for quest in activeQuests where quest.objective.type == .bring {
            guard let id = quest.objective.target, let made = content.item(id), made.make != nil,
                  made.recipe?[item.id] != nil, count(of: id) < goal(of: quest) else { continue }
            return made
        }
        return dye(mixedFrom: item)
    }

    /// The dye a gem mixes into, with a Sheepskin (`ItemDef.make` `.mix`), if it's a gem.
    func dye(mixedFrom item: ItemDef) -> ItemDef? {
        guard item.material == "gem" else { return nil }
        return content.items.first { $0.dye != nil && $0.make == .mix && $0.recipe?[item.id] != nil }
    }

    /// Makes an item by hand from the bag (`ItemDef.make`): carves it, or pieces it together, from
    /// its `recipe`.
    @discardableResult
    func make(_ id: String) -> Bool {
        guard let item = content.item(id), let how = item.make, craft(id) else { return false }
        SoundEffects.shared.play(.equip)
        Haptics.success()
        switch how {
        case .carve: post(L("You carved {item}.", ["item": item.name]), .reward)
        case .join: post(L("You pieced together {item}.", ["item": item.name]), .reward)
        case .mix: post(L("You mixed {item}.", ["item": item.name]), .reward)
        }
        return true
    }

    /// Counts a defeat or capture toward matching active quests.
    func record(_ type: QuestDef.ObjectiveType, target: String?) {
        for quest in activeQuests where quest.objective.type == type {
            if let wanted = quest.objective.target, wanted != target { continue }
            data.quests[quest.id]?.count += 1
        }
    }

    /// What someone shows as on the minimap and the world map (`MinimapIcon`): a quest giver as their
    /// mark says ("!" news, "?" done), the healer, the shop, the smith, the weaver (or her news), the
    /// barber, a guild, stairs, a waystone, and a chest still to open; nil for an opened chest, and for a
    /// boss (playtesting 2026-10-30: "The bosses shouldn't be shown on the map": they're found, not
    /// pointed to; a quest that sends you to one says where).
    func minimapKind(for npc: NPCDef) -> MinimapMark.Kind? {
        if !errands(for: npc.id).isEmpty { return .questReady }
        switch npc.role {
        case .healer: return .healer
        case .shop: return .shop
        case .smith: return .smith
        case .weaver: return notice(for: npc.id) == nil ? .weaver : .questNew
        case .barber: return .barber
        case .bank: return .bank
        case .guild: return .guild
        case .boss: return nil
        case .stairs: return Content.shared.leadsDown(npc) ? .stairsDown : .stairsUp
        // Nor is it on the minimap or the world map: "people need to find them and stumble upon them"
        // (the user, 2026-11-26).
        case .chest: return nil
        case .waystone: return .waystone
        case .quests:
            switch notice(for: npc.id) {
            case .ready?: return .questReady
            case nil: return .quest
            default: return .questNew
            }
        }
    }

    func isDefeated(_ boss: NPCDef) -> Bool {
        data.defeatedBosses?.contains(boss.id) == true
    }

    /// Bosses beaten since arriving on this map. They're back for a rematch next visit.
    var bossesBeatenHere: Set<String> = []

    func isBeatenHere(_ boss: NPCDef) -> Bool {
        bossesBeatenHere.contains(boss.id)
    }

    /// Bosses that have cornered you since arriving on this map (`corners`), so one you ran from or
    /// lost to doesn't corner you again at once: next visit it does.
    var bossesFacedHere: Set<String> = []

    /// Whether walking up to `boss` corners you (the user, 2026-11-16: "when you come close to a boss,
    /// it should automatically open a modal with the narrative of the boss, which you cannot close, so
    /// you really have to go in a fight with them"): one you've never beaten, once a visit. Rematches
    /// stay yours to ask for.
    func corners(_ boss: NPCDef) -> Bool {
        boss.role == .boss && !isDefeated(boss) && !isBeatenHere(boss) && !bossesFacedHere.contains(boss.id)
    }

    /// Every win rolls the boss's rare drops (the colour variants of top armour).
    func defeatBoss(_ boss: NPCDef) {
        bossesBeatenHere.insert(boss.id)
        if !isDefeated(boss) {
            data.defeatedBosses = (data.defeatedBosses ?? []) + [boss.id]
        }
        let species = boss.monster.flatMap(content.monster)
        for drop in species?.drops ?? [] where Double.random(in: 0..<1) < drop.chance {
            guard let item = content.item(drop.item), addItem(item.id) else { continue }
            post(L("{monster} dropped {item}!", ["monster": species?.name ?? boss.name, "item": item.name]), .reward)
        }
        checkTitles()
        save()
    }

    func hasCompleted(_ questID: String) -> Bool {
        data.quests[questID]?.state == .completed
    }

    /// Quests open new roads.
    func canTravel(_ exit: MapDef.Exit) -> Bool {
        exit.requires.map(hasCompleted) ?? true
    }

    /// Whether you've been to a map (saves from before this was tracked know the start town,
    /// the current map and the last checkpoint).
    func hasVisited(_ mapID: String) -> Bool {
        data.visitedMaps?.contains(mapID) == true || mapID == data.mapID
            || mapID == content.startMap || mapID == data.checkpoint?.mapID
    }

    /// A species met in battle goes into the Monster Book (or widens the levels it was met at).
    func sawMonster(_ id: String, level: Int) {
        var book = data.monsterBook ?? [:]
        if var entry = book[id] {
            entry.lowestLevel = min(entry.lowestLevel, level)
            entry.highestLevel = max(entry.highestLevel, level)
            book[id] = entry
        } else {
            book[id] = MonsterSighting(lowestLevel: level, highestLevel: level)
        }
        data.monsterBook = book
    }

    func beatMonster(_ id: String, level: Int) {
        sawMonster(id, level: level)
        data.monsterBook?[id]?.defeated += 1
    }

    func sighting(of id: String) -> MonsterSighting? { data.monsterBook?[id] }

    func markVisited(_ mapID: String) {
        guard data.visitedMaps?.contains(mapID) != true else { return }
        data.visitedMaps = (data.visitedMaps ?? []) + [mapID]
        checkTitles()
    }

    /// What handing in `quest` pays: its own gold and EXP, whatever your level (playtesting
    /// 2026-10-20: "the xp you can win from a quest should be fixed [...] not based on my current
    /// level"; from 0.3.63 an outgrown quest paid for your level instead).
    func questPay(_ quest: QuestDef) -> (gold: Int, exp: Int) {
        (quest.reward.gold ?? 0, quest.reward.exp ?? 0)
    }

    /// What a finished quest paid: as noted when it was handed in, else (before 0.3.63) its own reward.
    func paid(for quest: QuestDef) -> (gold: Int, exp: Int) {
        let record = data.quests[quest.id]
        return (record?.paidGold ?? quest.reward.gold ?? 0, record?.paidEXP ?? quest.reward.exp ?? 0)
    }

    /// Hands in a finished quest and pays out. Returns what was earned.
    @discardableResult
    func turnInQuest(_ id: String) -> [String] {
        guard let quest = content.quest(id), status(of: quest) == .ready else { return [] }
        let pay = questPay(quest)
        // What it asked you to bring is handed over.
        if quest.objective.type == .bring, let item = quest.objective.target {
            for _ in 0..<goal(of: quest) { removeItem(item) }
        }
        // What the one you did the favour for sent back.
        if quest.objective.type == .deliver, let item = quest.objective.returns { removeItem(item) }
        data.quests[id]?.state = .completed
        data.quests[id]?.finished = Date()
        data.quests[id]?.paidGold = pay.gold
        data.quests[id]?.paidEXP = pay.exp
        SoundEffects.shared.play(.questDone)
        Haptics.success()
        post(L("Quest complete: {quest}", ["quest": quest.title]), .quest)
        var lines: [String] = []
        if pay.gold > 0 {
            gainGold(pay.gold)
            lines.append(L("+{gold} gold", ["gold": pay.gold]))
        }
        if pay.exp > 0 {
            lines.append(L("+{exp} EXP", ["exp": pay.exp]))
            if gainHeroEXP(pay.exp) > 0 { lines.append(L("Level up! You're now level {level}.", ["level": data.hero.level])) }
        }
        // A Hard or Elite quest, a skill point (`rewardSkillPoints`).
        if givesSkillPoint(quest) { lines.append(L("+1 skill point")) }
        // What doesn't fit is left behind; a quest's treasure waits instead, and comes once there's
        // room (`deliverQuestTreasures`).
        for itemID in quest.reward.items ?? [] where addItem(itemID) {
            lines.append(L("Got {item}", ["item": content.item(itemID)?.name ?? itemID]))
            if content.isQuestTreasure(itemID) { data.questTreasuresGiven = (data.questTreasuresGiven ?? []) + [itemID] }
        }
        for map in content.maps {
            for exit in map.exits where exit.requires == id {
                let place = content.map(exit.to)?.name ?? exit.to
                lines.append(exit.ship == true ? L("The ship from {from} to {map} is ready to sail!", ["from": map.name, "map": place])
                             : L("The road from {from} to {map} is open!", ["from": map.name, "map": place]))
            }
            for stone in map.npcs ?? [] where stone.role == .waystone && stone.quest == id {
                lines.append(L("The waystone in {map} is awake! Touch it to travel.", ["map": map.name]))
            }
        }
        checkTitles()
        return lines
    }
}
