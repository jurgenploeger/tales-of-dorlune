import Foundation
import SpriteKit

/// Debug-only shortcuts for testing, via the TALES_OF_DORLUNE_DEBUG environment variable
/// (Xcode: Product → Scheme → Edit Scheme → Run → Environment Variables), comma-separated:
///
///   newgame        skip the title screen with a fresh hero
///   level=5        start at a level
///   levelup        start one EXP short of the next level
///   hp=0.2         start with this fraction of HP left
///   gold=1457603   start with this much gold
///   map=<id>       start on a map from content/maps.json
///   at=x_y         start at this offset from the map's centre (e.g. at=0_14); at=terrace (or
///                  terrace_side) at the foot of the first terrace's front (or side) stairs; at=place (place1…)
///                  in front of the land's first (nth) place to find; at=gate (gate1…) in front of the town's
///                  first (nth) gate; at=local (local1…) a few cells in front of the land's first (nth) local's home
///   walkloop       the hero walks a small square over and over (the stick, as a player would), so a
///                  companion follows and its walk shows (with pet=; debug builds)
///   ring=0         beside the land's first fairy ring (debug builds)
///   hill=n         start at the foot of the first trail up the map's nth range of hills (0 first);
///                  `hill=tallest` the range with the highest top, up its highest trail; `trail=k`
///                  its kth trail instead; with `ontop`, where the trail comes out on the top;
///                  with `face`, a few cells out in front of its tallest summit's face
///   summit=n       start up on the map's nth summit (0 the tallest; `WorldMap.summits`), just in
///                  front of its top
///   roadside=k     start on the road by the map's first stretch lined with a fence, wall or row
///                  (`LandPlanner.planRoadsides`)
///   local=n        start a couple of steps in front of the map's nth local (maps.json `locals`, 0
///                  first), who starts on their story, the first line in a bubble that stays
///   bridge=n       start on the map's nth bridge (0 first: those over the river, then the
///                  footbridges and jetties out into its lakes; `WorldMap.bridges`), at its land end
///                  (a jetty's) or its middle
///   from=<map>     start where the map's road back to that one comes in (inside a cave, its way out)
///   mouth=n        start on the road six cells in front of the mouth of the map's nth cave
///                  (`WorldMap.crags`, 0 first), looking up at it; mouth=n:d, d cells in front
///   harbor=n       start where the map's nth harbor's pier leaves the land (`WorldMap.harbors`, 0
///                  first), its ship moored out at the end
///   equip=a+b      start wearing these items (ids from content/items.json, joined with +)
///   bag=a+b        put these items in the bag
///   taken=a+b      these quests on, not done yet (a carving quest's Carve button on its piece's card)
///   track=<quest>  that quest followed on the HUD under the minimap (taken first if it isn't)
///   done=a+b       these quests (ids from content/quests.json) already handed in (their treasures
///                  come by post, as for a save from before they gave them)
///   pet=<species>  a companion of that species (content/monsters.json), out with you
///   friends=n      that many friends (up to GameSession.maxAllies) travelling in your party
///   pals=n         that many friends who aren't in your party (the Friends list: online, and where)
///   away=n         with friends: the first n of them wait for you a few steps east of where you start
///   unfold         the top-left HUD shows a big party in full instead of folded into one row
///   change=<slot>  open the Character tab's window of gear for weapon | armor | accessory (with menu=character)
///   inspect=<item> with change: that piece's card is open in it, with Cancel and Equip; with
///                  menu=bag (no change): that item's card over the Bag; with bank=: its card on
///                  the bag's side of the bank
///   itemwindow=<w> with menu=bag and inspect: the card's drop | trade window is open over it (use=<item>
///                  with inspect opens who gets it over the card)
///   sortopen       the Bag's (or the bank's, or the Quests') Sort button has its panel of orders out
///   compare        a piece of gear's card (inspect=, info=) opens with its Compare row open
///   deal=<item>    with npc=<a shop>: the window for how many of that item to buy is open
///   sell=<item>    with npc=<a shop>: the window for how many of that item to sell is open (put
///                  some in the bag with bag=)
///   more           with bank and inspect=<item>: the item's card has Delete out from behind "…"
///   race=<id>      play this race (content/classes.json); with titlepage=create, the new hero's race
///   style=<id>     wear this hairstyle (content/appearance.json `styles`)
///   hair=<id>      dye the hair this colour (content/appearance.json `hair`)
///   skin=<id>      this skin tone (content/appearance.json `skin`)
///   gender=<id>    male | female | other (picks the race's matching sheet)
///   battle[=n]     start in a random battle on the current map (n: exactly that many monsters)
///   foes=<id[:level]>[+<id[:level]>…]  with battle: exactly these monsters, in this order
///   win            with battle, duel or boss: the foes fall at once and the victory plays out
///   duel           start in a duel with an adventurer of your level (with win: their dropped goods);
///                  `duel=party`, with the two others they travel with too
///   boss=<npc>     once the map is on screen, fight that boss (as if you'd pressed Fight)
///   invite=n       once the map is on screen, the n nearest adventurers come over, become friends
///                  and join your party, through the same steps as their card's buttons
///   guest          with invite: they join your party without becoming friends (`Adventurer.guest`)
///   group          every adventurer who can travels with friends (crowd.json `groupChance` 1), and
///                  once the map is on screen the nearest group comes over, in line
///   joinparty      with group: their leader lets you join them, and you follow them about
///   declined       with meet=1: they become your friend, and turn down your invite to your party
///   stay=s         anyone in a party with you heads off after s seconds of play, and the crowd's
///                  adventurers leave their group or join one every s seconds
///   wave=<n>       with boss: the fight opens at that wave (3: the boss's own)
///   orders         with battle: the hero picks Attack on the first monster, so your companion's turn shows
///   more           with battle: the More buttons are open (the commands behind it, Auto and the pace)
///   items          with battle: the Items list opens (potions, then Seal Stones)
///   stones         with battle: Capture is pressed (with more than one kind of Seal Stone, it asks which)
///   aim=<stone>    with battle: the hero aims that Seal Stone (an item id), its odds over each monster
///   afflict        with battle: the first monster poisoned, the next one cursed, and the hero poisoned
///   herodown       with battle: the hero faints at once, and any friends fight on without them
///   cast=<skill>[:n[:t]]  with battle: once everyone is in, the hero casts that skill (at skill level n;
///                  a one-target skill at monster t on the field, counting from 0, else the first)
///   fxstop=<s>     with cast: the battle slows right down and freezes s seconds into the cast
///   stillfx        exercise the battle renderer's Reduce Motion path on a synthetic launch
///   seal=ok|fail[:stone]  with battle: once everyone is in, the hero's Seal Stone flies at the first
///                  monster and holds or breaks (that kind of stone; with fxstop, frozen part-way)
///   turntimer=<s>  battles give you s seconds to choose before you attack (none otherwise in debug)
///   auto           battles start on Auto where it's allowed (monsters well below you)
///   fast           battles play at 2×
///   announce       once the map is on screen: a rare sighting and news of another adventurer (with
///                  chat: then the chat opens)
///   chat           open the chat window
///   say=<text>     once the map is on screen, the hero says that (no commas) in a bubble that stays
///   facing=<way>   once the map is on screen, the hero turns up | down | left | right (up: a cape's back)
///   beaten=a+b     every monster of these lands beaten (`all`: every monster), for the weaver's capes
///   meet=n         once the map is on screen, the n nearest adventurers come over as strangers, so the
///                  nearest one's card shows Befriend, Trade (and Duel where duels are allowed)
///   tap=<what>     with meet=: a second later, as if the nearest one's card was tapped: face (their
///                  window) | befriend | invite | trade
///   quiet          footsteps switched off in Settings, and left off (so its screenshot runs last)
///   menu=<tab>     open that menu window: character | companions | friends | bag | quests | settings
///   sub=<page>     a menu window's tab: skills | titles (menu=character), daily | achievements (menu=quests),
///                  sound | gameplay | saves | advanced (menu=settings, or titlepage=settings),
///                  companion (profile=friend: their companion's page)
///   profile=<who>  tap a face in the top-left corner: hero (the Hero window) | pet (with pet=: the
///                  Companions window) | friend (with friends=: their window) | friend2 (with
///                  friends=2: the second, who has no companion)
///   bottom         open the menu scrolled to the end
///   finishall      every quest handed in and every achievement earned first, as Settings → Developer's
///                  Finish all quests and achievements does (`TestHeroes.finishQuestsAndAchievements`)
///   npc=<id>       open an NPC dialog
///   opened=<ids>   those chests (npc ids, `+` between) opened just now, so they stand in their open look
///   bank=<id>      open that banker's bank window
///   drop=a+b       once the map's up, drop all of those (put in the bag with bag=) in a pile beside you
///   info=<item>    with npc=<a shop>: open that item's info card
///   worldmap       open the world map
///   weatherwindow  open the weather window (the time chip's)
///   mapall         with worldmap: open it with the whole continent in view
///   mapspot=x_y    with worldmap: open it centred that far across and down (fractions of the canvas)
///   turn=<deg>     with worldmap: the map opens turned that far clockwise (its compass turned with it)
///   mapquest=<q>   with worldmap: the map opens on where that quest is done, as its Show on map does
///   visited=a+b    those lands visited (`all`: every one), for the world map
///   far            the lands next door aren't built: past the borders, their world map pictures
///   travel         every town visited, and the window for where a Homeward Feather takes you open;
///                  `travel=shard`, a Waystone Shard's (the waystones woken, with `done=`)
///                  `travel=waystone`, a waystone's (the other waystones woken, no towns)
///   book           open the Monster Book, with the first 24 monsters already met
///   page=<monster> with book: open that monster's page
///   cards=n        the first n monsters' cards found (and those monsters met), for the Book
///   card           with battle and win: every beaten monster leaves its card
///   toys=n         with pet: the companion has played with n toys (each kind in turn)
///   title=<id>     that title (content/titles.json) earned and worn over your name
///   gift[=day]     today's daily gift not given yet: once the map is up it's handed out, that day of
///                  the round (1 unless set)
///   bounties=<n>   today's bounties made at once, the first n of them done and waiting to be claimed
///   landscape      lock the app to landscape
///   feather        once the map is up, a Homeward Feather's lift, held mid-rise (nothing is used up)
///   waystone=<t>   once the map is up, a waystone's light taking you, held <t> seconds in (`WaystoneMagic`)
///   curtain        the loading screen (the logo over the sky and its bar), held at 41%;
///                  curtain=travel the card for travelling to another map (Genie Desert) instead
///   clean          no frame counter in the corner (App Store screenshots; tools/store_slides.py crops
///                  off the Dynamic Island the simulator draws in)
///   nohud          the map without its HUD (App Store slides of the world)
///   hudmenu        the HUD's menu button opened into its list of pages
///   notices        once the map is up, three of the game's notices toast under the minimap, again
///                  every few seconds (so a still catches them; they pile up in the chat too)
///   zoom=<z>       the map opens zoomed as if pinched (0.85 to 2.2; 2 = twice as close)
///   walk=dx_dy     once the map is up, the hero walks a loop that way (walk=1_0: east, a step up, west,
///                  a step down) over and over, with no fights, so a still catches them mid-stride
///   glide=dx_dy    once the map is up, push the stick that way 1.2 s, let go 2 s, back, let go (ice glide)
///   walkout=<land> once the map is up, walk over the road's crossing into that land (one land at a time)
///   tapwalk=dx_dy  once the map is up, tap the cell that far away, then back, every 5 s
///   openworld      the continuous world (no black edges, no loading card between lands)
///   bench=<s>      frame timing on, 20 s still, then 24 cells east every 8 s; per second fps, frame
///                  time, worst frame and memory to Documents/bench.jsonl (a phone's numbers)
///   side=k         with bridge=: start k lanes out beside the deck (-k: the other side), on the water
///   hour=<h>       the calendar starts at that hour of the day (0-23: 21 for night, 18 for dusk)
///   date=<MM-DD>   it's that day (or YYYY-MM-DD) for the festive seasons and the daily gift
///                  (rewards.json `seasons`: date=10-31 is Halloween, and with gift, its hat comes too)
///   weather=<kind> every map with a sky has this weather (clear | cloudy | rain | storm | fog | snow)
///   lang=<code>    play in this language (content/i18n/languages.json), without changing the saved choice
///   intro[=page]   open the title screen's story slides at that slide (1 = the story, 4 to 9 = how
///                  to play's steps, 10 = the world)
///   clip=<n>       with intro=4…9: How to play's picture plays that part (0 walk … 4 town, 5 quest) instead of
///                  the slide's own, and marks debug-ready as it starts
///   titlepage=<p>  the title screen opens on settings | news (What's new) | languages | create
///   saves=n        the title screen lists n made-up games (up to 3, in a folder of their own), with
///                  What's new not read yet
///   chibi          opt into the private 64 px sprite fittings
///   use=<item>     with menu=bag: the window for who gets that item is open (a potion, or a toy)
enum DebugLaunch {
    /// The app's memory as the system counts it against its limit (phys_footprint), in MB.
    static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? (Double(info.phys_footprint) / 1_048_576).rounded() : -1
    }

    private static var flags: [String: String] {
        #if DEBUG
        let raw = ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_DEBUG"] ?? ""
        var flags: [String: String] = [:]
        for part in raw.split(separator: ",") {
            let pair = part.split(separator: "=", maxSplits: 1).map(String.init)
            flags[pair[0]] = pair.count > 1 ? pair[1] : ""
        }
        return flags
        #else
        return [:]
        #endif
    }

    static let previewsChibi = flags["chibi"] != nil
    /// `openworld`: the one continuous world again, every land round you drawn (`ContinentScene.singleLand`).
    static let opensWorld = flags["openworld"] != nil
    static var reducesBattleMotion: Bool { flags["stillfx"] != nil }
    /// Fixed Rat Cavern lineup and a local geometry/action receipt for a new synthetic game.
    static var checksCaptureCrowd: Bool { isActive && flags["capturecrowd"] != nil }
    /// `foes=red_bull:40+shadow_red_bull:40`: with `battle`, exactly these monsters, in this order (no
    /// level for one picks a level from the map's encounter range). For a screenshot of one monster.
    static var battleFoes: [(String, Int)]? {
        guard isActive, let raw = flags["foes"] else { return nil }
        let foes = raw.split(whereSeparator: { $0 == "+" || $0 == "," }).compactMap { part -> (String, Int)? in
            let bits = part.split(separator: ":")
            guard let id = bits.first.map(String.init), !id.isEmpty else { return nil }
            return (id, bits.count > 1 ? Int(bits[1]) ?? 0 : 0)
        }
        return foes.isEmpty ? nil : foes
    }

    #if DEBUG
    static func writeCaptureCheck(_ name: String, _ values: [String: Any]) {
        guard checksCaptureCrowd,
              let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
              let data = try? JSONSerialization.data(withJSONObject: values, options: [.sortedKeys]) else { return }
        try? data.write(to: folder.appending(path: "capture-check-\(name).json"), options: .atomic)
    }
    #endif

    static var forcesLandscape: Bool { flags["landscape"] != nil }
    #if DEBUG
    static var forcesPortraitForCaptureCheck: Bool { checksCaptureCrowd && flags["portrait"] != nil }
    #endif
    /// `curtain`: the loading screen, held at 41%, instead of the title.
    static var holdsLoadingCurtain: Bool { flags["curtain"] != nil }
    /// `curtain=travel`: the travelling card instead.
    static var holdsTravelCard: Bool { flags["curtain"] == "travel" }
    /// `turntimer=40`: battles give you that many seconds to choose (debug launches have no clock
    /// otherwise, so screenshots can wait in a battle).
    static var turnSeconds: TimeInterval? { flags["turntimer"].flatMap(Double.init) }
    /// Every NPC conversation is the parchment one since 2026-12-01 (the user's pick; flat parchment box, the
    /// character above it); `classicdialog` (debug) shows the old wood window. `dim=0.4` its dimming.
    static var parchmentDialogue: Bool { flags["classicdialog"] == nil }
    static var dialogueDim: Double { flags["dim"].flatMap(Double.init) ?? 0.4 }
    /// `flipmouth`: cave mouths drawn the other way round (the drawings no land uses).
    static var flipMouth: Bool { flags["flipmouth"] != nil }
    /// Which way the stick points straight into the cave mouth `mouth=` stood the hero before (`enter`).
    nonisolated(unsafe) static var enterStick: CGVector?
    /// `wave=3`: a boss fight opens at that wave, skipping the ones before.
    static var bossWave: Int? { flags["wave"].flatMap { Int($0) } }
    /// `turn=30`: the world map opens turned that many degrees clockwise, as if twisted with two fingers.
    static var mapTurn: Double? { flags["turn"].flatMap(Double.init) }
    /// The world map opened this close, in points a cell (`mapzoom=4`), or as close as it goes (`mapzoom=max`).
    static var mapZoom: String? { flags["mapzoom"] }
    /// `mapspot=0.1_0.5`: the world map opens centred that far across and down its canvas (fractions), for
    /// captures of its edges and coasts.
    static var mapSpot: CGPoint? {
        guard let parts = flags["mapspot"]?.split(separator: "_").compactMap({ Double($0) }), parts.count == 2 else { return nil }
        return CGPoint(x: parts[0], y: parts[1])
    }
    /// `arrange`: battles open with the buttons already wiggling, ready to rearrange.
    static var arrangesButtons: Bool { flags["arrange"] != nil }
    /// `dragbutton=guard`: with `arrange`, that button picked up and carried a place and a half left.
    static var draggedButton: String? { flags["dragbutton"] }
    /// `dragby=2.5`: how many places right (negative: left) `dragbutton` is carried.
    static var dragBy: CGFloat? { flags["dragby"].flatMap(Double.init).map { CGFloat($0) } }
    /// `stripdemo`: the battle strip rearranged by itself, then the companion's turn (for a recording).
    static var stripDemo: Bool { flags["stripdemo"] != nil }
    /// `cstripdemo`: the same on your companion's turn (its skill carried left past Guard, `dragby=` places), then it guards.
    static var companionStripDemo: Bool { flags["cstripdemo"] != nil }
    /// `order=guard+attack+skills+…`: the battle strip's order saved, its first at the right end.
    static var buttonOrder: [String]? { flags["order"].map { $0.split(separator: "+").map(String.init) } }
    /// `cartoon`: the hero is drawn as the cartoon starter (art/outfits `cartoon_starter`), not yet in play;
    /// `cartoondye=<dye id>` dyes its tunic.
    static var cartoonHero: Bool { flags["cartoon"] != nil }
    /// `nocartoon`: the pixel hero whatever the setting says, for captures.
    static var noCartoonHero: Bool { flags["nocartoon"] != nil }
    static var cartoonDye: String? { flags["cartoondye"] }
    /// `fairyui`: windows in Art Designer 2's Fairyland frame kit 01 (`FairyFrame`), not yet in play.
    static var fairyUI: Bool { flags["fairyui"] != nil }
    /// `oldhud`: the carved HUD and round buttons in the cartoon world, not Art Designer 2's (`FairyHUD`).
    static var oldHUD: Bool { flags["oldhud"] != nil }
    /// `bluehud`: Art Designer 2's HUD in its blue, as 0.9.325 was reviewed, not the warm brown (`FairyHUD.warm`).
    static var blueHUD: Bool { flags["bluehud"] != nil }
    /// `cartoonworld`: the cartoon repaints of the starting land's trees and bushes (art/cartoon/props) and
    /// Meadowbrook's cartoon gate (art/cartoon/gate) instead of the pixel art, not yet in play.
    /// Outside a debug launch, Settings > Advanced's Cartoon world (`GameSettings.cartoonWorld`), as it was
    /// when the game opened: the art already made stays as it is till the next launch.
    static let cartoonWorld: Bool = isActive ? flags["cartoonworld"] != nil : GameSettings.cartoonWorld
    /// `cliffs=flat|toon|kit`: how a terraced range's faces look in the cartoon world (`HillArt`, the cartoon cliffs
    /// trial, 2026-12-10): one flat fill (0.9.339), graded with a lip, an ink line and shade at the foot (the default),
    /// or the cliff kit's drawn rock tiled over them.
    static let cliffStyle: String = flags["cliffs"] ?? "toon"
    /// `seticon=<character id>`: picks that character's app icon once the game opens (`SeasonalIcon.choose`,
    /// as Settings does; logs "SeasonalIcon: set …"), to prove the switch in the Simulator. iOS shows its notice.
    static var setIcon: String? { flags["seticon"] }
    /// `offlinechat`: no online chat (`OnlineChat`), only the game's own adventurers and villagers.
    static var offlineChat: Bool { flags["offlinechat"] != nil }
    /// `mapall`: with worldmap, the map opens with the whole continent in view, for captures.
    static var mapFitAll: Bool { flags["mapall"] != nil }
    /// `chatsay=<words_with_underscores>`: once in a land's online chat, the hero says this there (captures
    /// and tests of `OnlineChat` without typing). `chatwhisper=<user id>`: and whispers a line to that player.
    static var chatSay: String? { flags["chatsay"]?.replacingOccurrences(of: "_", with: " ") }
    static var chatWhisper: String? { flags["chatwhisper"] }
    /// `stripstart`: battles open with the commands' strip scrolled to its left end, not on Attack.
    static var opensStripAtStart: Bool { flags["stripstart"] != nil }
    /// `skills`: battles open with the first skill's card over the row, as when its button is held.
    static var showsSkillCard: Bool { flags["skills"] != nil }

    /// A debug game (tests, screenshots): the first-play tour stays hidden unless `coach` is set.
    static var isActive: Bool { flags["newgame"] != nil }
    /// `chattop`: the chat opens at its first line, scrolled up from the latest, so its button back down shows.
    static var chatAtTop: Bool { isActive && flags["chattop"] != nil }
    /// `chatemotes`: the chat opens with its emotes laid out over the box.
    static var chatEmotes: Bool { isActive && flags["chatemotes"] != nil }
    /// `use=potion`: with menu=bag, the Bag's window for who gets it is open for that item.
    static var picksTargetFor: String? { flags["use"] }
    /// `sub=skills`: the menu tab opens on that page of its smaller tabs (`book` opens the Monster Book).
    static var subTab: String? { flags["sub"] }
    /// `shelf=earned`: with sub=achievements, the list opens on that filter (all | earned | going).
    static var achievementShelf: String? { flags["shelf"] }

    /// Debug launches leave `Documents/debug-ready` once the map or battle is on screen (or How to
    /// play's part, with `clip`), so tools/screenshots.sh knows when to shoot (the loading curtain
    /// alone can look "drawn").
    static func markReady(nextDoorShown: Bool = false) {
        // `crossing`: not till you've walked over into the next land (`apply`).
        guard flags["crossing"] == nil || nextDoorShown else { return }
        guard isActive || introClip != nil, let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        try? Data().write(to: folder.appending(path: "debug-ready"))
    }
    static var showsCoachMarks: Bool { flags["coach"] != nil }
    /// `demo`: filmed for the App Store preview, so no frame counter in the corner.
    static var isFilming: Bool { flags["demo"] != nil }
    /// `clean`: no frame counter in the corner either, for App Store screenshots.
    static var hidesFrameCounter: Bool { isFilming || flags["clean"] != nil }
    /// The night curve drawn however big the scene is (`ContinentScene.curveFits` skipped), to see it fail.
    static var unguardedCurve: Bool { flags["curveguard"] == "off" }
    /// `nohud`: the map on its own, without the HUD over it or the passers-by's speech bubbles (App Store slides of the world).
    static var hidesHUD: Bool { flags["nohud"] != nil }
    /// `hudmenu`: the HUD's menu opened into its pages (`WorldHUD`'s `GameMenu`).
    static var opensHUDMenu: Bool { flags["hudmenu"] != nil }
    /// `mapfilter`: with worldmap, its filter's dropdown open.
    static var opensMapFilter: Bool { flags["mapfilter"] != nil }
    static var opensMonsterBook: Bool { flags["book"] != nil }
    /// `page=<monster>`: with book, the Monster Book opens at that monster's page.
    static var bookPage: String? { flags["page"] }
    /// `card`: every beaten monster leaves its card (the victory's "New card!" for screenshots).
    static var dropsCards: Bool { flags["card"] != nil }
    /// `date=10-31` (this year) or `date=2027-03-28`: the day it is for the festive seasons and the
    /// daily gift (`GameSession.today`), at noon.
    static var today: Date? {
        guard let text = flags["date"] else { return nil }
        let numbers = text.split(separator: "-").compactMap { Int($0) }
        let calendar = Calendar(identifier: .gregorian)
        let year = numbers.count == 3 ? numbers[0] : calendar.component(.year, from: Date())
        guard numbers.count >= 2 else { return nil }
        return calendar.date(from: DateComponents(year: year, month: numbers[numbers.count - 2], day: numbers[numbers.count - 1], hour: 12))
    }
    /// `change=armor`: the Character tab opens with that slot's list of things to wear.
    static var changingSlot: ItemType? { flags["change"].flatMap(ItemType.init(rawValue:)) }
    static var inspectedItem: String? { flags["inspect"] }
    /// `questcard=<quest>`: with menu=quests, that quest's window opens over the list (`QuestWindow`).
    static var openedQuest: String? { flags["questcard"] }
    /// `friendmap`: with menu=friends, the first friend's map opens over the list (`FriendMapWindow`).
    static var opensFriendMap: Bool { flags["friendmap"] != nil }
    /// `itemwindow=drop` or `trade`: with menu=bag and inspect, that window over the item's card.
    static var itemWindow: String? { flags["itemwindow"] }
    /// `sortopen`: a list's Sort button (the Bag's, the bank's, the Quests') opens with its panel out.
    static var opensSort: Bool { flags["sortopen"] != nil }
    /// `compare`: a piece of gear's card opens with its Compare row open, each stat against what you wear.
    static var opensComparison: Bool { flags["compare"] != nil }
    /// `dyeing`: with npc=<the weaver or a barber>, the window for dyeing gear is open (`DyeWindow`).
    static var opensDyeing: Bool { flags["dyeing"] != nil }
    /// `dyeing=trim`: the window opens on the pieces' trims (`DyeWindow`'s Trim).
    static var dyesTrim: Bool { flags["dyeing"] == "trim" }
    /// `wares`: with npc=<a shop, smith, the weaver or a barber>, what they have is open in its window
    /// (`NPCDialogView.waresWindow`); `deal`, `sell` and `info` open it too.
    static var opensWares: Bool { flags["wares"] != nil || flags["deal"] != nil || flags["sell"] != nil || flags["info"] != nil }
    /// `deal=<item>`: with npc=<a shop>, the window for how many of it to buy is open (`sell=<item>`:
    /// to sell).
    static var shopDeal: (item: String, selling: Bool)? {
        if let id = flags["deal"] { return (id, false) }
        if let id = flags["sell"] { return (id, true) }
        return nil
    }
    /// `titlepage=settings`: the title screen opens on that page instead of its menu.
    static var titlePage: String? { flags["titlepage"] }
    /// With `titlepage=book` (the cartoon home's storybook): `bookpage=<n>` opens it at that page (1 = the cover).
    static var storybookPage: Int? { flags["bookpage"].map { max(0, (Int($0) ?? 1) - 1) } }
    static var opensMenuAtBottom: Bool { flags["bottom"] != nil }
    /// With `titlepage=create`: the new hero starts as `race`, `gender`, `style` and `hair` say.
    static var createRace: String? { flags["race"] }
    static func createLook(_ base: Look) -> Look {
        var look = base
        if let gender = flags["gender"] { look.gender = gender }
        if let style = flags["style"] { look.style = style }
        if let hair = flags["hair"] { look.hair = hair }
        return look
    }
    /// `info=iron_axe`: the shop's info card for that item opens with the dialog.
    static var itemInfo: ItemDef? { flags["info"].flatMap { Content.shared.item($0) } }
    /// `talk=<page>`: a quest giver's conversation opens at that page (1 = the first; `last` its last).
    static var talkPage: Int? { flags["talk"].map { $0 == "last" ? Int.max : max(0, (Int($0) ?? 1) - 1) } }
    /// `intro` or `intro=<page>` opens the title screen's story pages (1 = the story).
    static var introPage: Int? { flags["intro"].map { Int($0).map { $0 - 1 } ?? 0 } }
    /// `clip=<n>`: How to play's picture plays that part (0 walk, 1 battle, 2 seal, 3 victory, 4 town, 5 quest).
    static var introClip: Int? { flags["clip"].flatMap { Int($0) } }

    /// `battle[=n]` once the map is up: a fight on the current map (exactly n monsters), and the
    /// flags that act on it.
    private static func startBattle(on coordinator: GameCoordinator, flags: [String: String], backdrop: SKTexture?) {
        let encounters = Content.shared.map(coordinator.session.data.mapID)?.encounters
            ?? Content.shared.maps.compactMap(\.encounters).first
        // battle=8: exactly that many monsters (to check big formations).
        if let encounters, let count = flags["battle"].flatMap({ Int($0) }) {
            coordinator.startBattle(MapDef.Encounters(rate: encounters.rate, graceSteps: encounters.graceSteps,
                                                      levels: encounters.levels, groupSize: [count, count],
                                                      monsters: encounters.monsters), backdrop: backdrop)
        } else if let encounters {
            coordinator.startBattle(encounters, backdrop: backdrop)
        }
        #if DEBUG
        // `win`: once everyone has marched in, the monsters fall and the victory plays out. With
        // `back`, then Continue, back on the map (where playtesting saw ground gone after a fight).
        if flags["win"] != nil, let battle = coordinator.battle {
            Task {
                try? await Task.sleep(for: .seconds(2))
                battle.winForDebug()
                guard flags["back"] != nil else { return }
                for _ in 0..<40 where battle.phase != .finished {
                    try? await Task.sleep(for: .milliseconds(250))
                }
                try? await Task.sleep(for: .seconds(2))
                battle.leave()
            }
        }
        // `orders`: the hero goes for the first monster, and it's your companion's turn.
        if flags["orders"] != nil, let battle = coordinator.battle {
            Task {
                try? await Task.sleep(for: .seconds(2))
                battle.attack()
                if let first = battle.enemies.first(where: \.isAlive) { battle.select(first.id) }
            }
        }
        // `items`: once everyone is in, the Items list opens (potions first, then Seal Stones).
        if flags["items"] != nil, let battle = coordinator.battle {
            Task {
                try? await Task.sleep(for: .seconds(2))
                for _ in 0..<40 where battle.phase != .command { try? await Task.sleep(for: .milliseconds(250)) }
                battle.openItems()
            }
        }
        if flags["stones"] != nil, let battle = coordinator.battle {
            Task {
                try? await Task.sleep(for: .seconds(2))
                for _ in 0..<40 where battle.phase != .command { try? await Task.sleep(for: .milliseconds(250)) }
                battle.capture()
            }
        }
        // `pickfoe`: once everyone is in, the hero picks Attack, so the monsters' rings light up for
        // choosing (the hero's own ring lit as it is all through the choice).
        if flags["pickfoe"] != nil, let battle = coordinator.battle {
            Task {
                try? await Task.sleep(for: .seconds(2))
                for _ in 0..<40 where battle.phase != .command { try? await Task.sleep(for: .milliseconds(250)) }
                battle.attack()
            }
        }
        // `aim=<stone>`: once everyone is in, the hero aims that Seal Stone, its odds over each monster.
        if let id = flags["aim"], let stone = Content.shared.item(id), let battle = coordinator.battle {
            Task {
                try? await Task.sleep(for: .seconds(2))
                for _ in 0..<40 where battle.phase != .command { try? await Task.sleep(for: .milliseconds(250)) }
                battle.capture(with: stone)
            }
        }
        // `afflict`: poison and a curse on the field, so their marks show.
        if flags["afflict"] != nil, let battle = coordinator.battle {
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                battle.afflictForDebug()
            }
        }
        // `herodown`: once everyone has marched in, the hero faints and the friends fight on.
        if flags["herodown"] != nil, let battle = coordinator.battle {
            Task {
                try? await Task.sleep(for: .seconds(2))
                battle.knockOutHeroForDebug()
            }
        }
        // `cast=stone_spike:5` (or `cast=fire_bolt:9:2`, at the third monster): once the battle is
        // on screen and everyone is in, the hero casts.
        if let cast = flags["cast"], let skillID = cast.split(separator: ":").first.map(String.init),
           let battle = coordinator.battle {
            let numbers = cast.split(separator: ":").dropFirst().compactMap { Int($0) }
            let level = numbers.first ?? 1
            let target = numbers.dropFirst().first
            let stop = flags["fxstop"].flatMap(Double.init)
            Task {
                for _ in 0..<240 {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard let scene = battle.scene, scene.view != nil else { continue }
                    try? await Task.sleep(for: .seconds(2))
                    scene.castForDebug(skillID, level: level, target: target, stopAt: stop)
                    return
                }
            }
        }
        // `seal=ok` or `seal=fail`: once everyone is in, the hero seals the first monster (just the
        // animation, frozen at `fxstop` like a cast); `seal=ok:<stone>` throws that kind of stone.
        if let seal = flags["seal"], let battle = coordinator.battle {
            let stop = flags["fxstop"].flatMap(Double.init)
            Task {
                for _ in 0..<240 {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard let scene = battle.scene, scene.view != nil else { continue }
                    try? await Task.sleep(for: .seconds(2))
                    let parts = seal.split(separator: ":").map(String.init)
                    scene.sealForDebug(success: parts.first != "fail", stopAt: stop, stone: parts.dropFirst().first)
                    return
                }
            }
        }
        #endif
    }

    #if DEBUG
    /// `demo`: a stretch of play as a player would play it, for the App Store video
    /// (tools/screenshots.sh records it with `record=`): a stroll with the stick, a monster
    /// encounter, a spell and some blows, a Seal Stone on the last monster when it's weak enough,
    /// the victory, and on along the road.
    /// `walkloop`: the hero walks a small square with the stick, over and over (no fights), so a
    /// companion following shows its walk in every heading.
    private static func walkLoop(on coordinator: GameCoordinator) {
        Task {
            func pause(_ seconds: Double) async { try? await Task.sleep(for: .milliseconds(Int(seconds * 1000))) }
            for _ in 0..<240 {
                if coordinator.isReady, coordinator.mapScene.view != nil { break }
                await pause(0.25)
            }
            await pause(3)
            coordinator.mapScene.holdsEncounters = true
            let square: [CGVector] = [CGVector(dx: 1, dy: 0), CGVector(dx: 0, dy: -1), CGVector(dx: -1, dy: 0), CGVector(dx: 0, dy: 1)]
            while true {
                for move in square {
                    coordinator.input.move = move
                    await pause(2)
                    coordinator.input.move = .zero
                    await pause(0.8)
                }
            }
        }
    }

    private static func playDemo(on coordinator: GameCoordinator) {
        Task {
            func pause(_ seconds: Double) async { try? await Task.sleep(for: .milliseconds(Int(seconds * 1000))) }
            for _ in 0..<240 {
                if coordinator.isReady, coordinator.mapScene.view != nil { break }
                await pause(0.25)
            }
            // tools/screenshots.sh starts filming a few seconds after the map is up, so wait for it.
            await pause(5)
            // A quest giver first, when one stands nearby (the scene starts you beside them): talk as
            // the talk button does, read their offer, and head off.
            // The demo picks its own moment for a fight, so no monster cuts in on the way.
            coordinator.mapScene.holdsEncounters = true
            coordinator.input.move = CGVector(dx: 1, dy: 0)
            for _ in 0..<10 where coordinator.session.nearbyNPC == nil { await pause(0.2) }
            coordinator.input.move = .zero
            await pause(0.4)
            if coordinator.session.nearbyNPC != nil {
                for _ in 0..<6 where coordinator.overlay == nil {
                    coordinator.talkToNearby()
                    await pause(0.5)
                }
                await pause(4)
                coordinator.closeOverlay()
                await pause(0.8)
            }
            let stroll: [(CGVector, Double)] = [
                (CGVector(dx: 0.9, dy: 0.35), 1.6), (CGVector(dx: 0.25, dy: 1), 1.3),
                (CGVector(dx: -0.8, dy: 0.55), 1.2), (CGVector(dx: 0.7, dy: -0.4), 1.0),
            ]
            for (move, seconds) in stroll {
                coordinator.input.move = move
                await pause(seconds)
            }
            coordinator.input.move = .zero
            await pause(0.5)
            coordinator.mapScene.encounterForDebug()
            for _ in 0..<40 where coordinator.battle == nil { await pause(0.25) }
            guard let battle = coordinator.battle else { return }
            // Everyone marches in.
            await pause(2.5)
            var turns = 0
            var casts = 0
            while battle.result == nil, turns < 40 {
                guard battle.phase == .command else {
                    await pause(0.3)
                    continue
                }
                turns += 1
                await pause(0.8)
                let foes = battle.enemies.filter(\.isAlive)
                guard let foe = foes.min(by: { $0.hp < $1.hp }) else { continue }
                if battle.choosingForCompanion {
                    battle.attack()
                } else if battle.canCapture, foes.count == 1, foe.hp * 5 <= foe.stats.hp {
                    // The last one, once it's weak: the odds are best then.
                    if let stone = battle.stones.first(where: { $0.sure != true }) { battle.capture(with: stone) }
                } else if let hero = battle.combatants.first(where: \.isHero),
                          case let spells = battle.skills.filter({ [.enemy, .allEnemies].contains($0.target) && battle.cost(of: $0) <= hero.mp }),
                          !spells.isEmpty, foes.count > 1 || foe.hp > foe.stats.hp / 2 {
                    // Take turns with the spells you have, so the video shows more than one.
                    await pause(0.7)
                    battle.useSkill(spells[casts % spells.count])
                    casts += 1
                } else {
                    battle.attack()
                }
                await pause(0.6)
                battle.select(foe.id)
            }
            // The rewards, then back to the map.
            await pause(4)
            battle.leave()
            for _ in 0..<40 where coordinator.battle != nil { await pause(0.25) }
            await pause(1)
            coordinator.input.move = CGVector(dx: 0.8, dy: 0.5)
            await pause(2.5)
            coordinator.input.move = .zero
        }
    }
    #endif

    /// `lang=de`: the game speaks that language for this launch (title screen included).
    static func applyLanguage() {
        if let code = flags["lang"] { Localizer.shared.choose(code, remember: false) }
    }

    /// `saves=3`: the title screen lists that many made-up games (up to three, in a folder of their
    /// own so no real game is touched), last played 9 hours, 2 days and 9 days ago, with What's new
    /// not read yet.
    static func seedTitleGames() {
        #if DEBUG
        guard let count = flags["saves"].flatMap(Int.init), count > 0 else { return }
        SaveStore.fileName = "fairyland-debug-title.json"
        try? FileManager.default.removeItem(at: SaveStore.folder)
        UserDefaults.standard.removeObject(forKey: GameSettings.seenReleaseKey)
        let games: [(name: String, race: String, classID: String, level: Int, map: String, pet: String, hoursAgo: Double)] = [
            ("Rowan", "human", "fighter", 24, "frog_swamp", "treefrog", 9),
            ("Mira", "elf", "mage", 13, "candy_mountain", "pineapple", 48),
            ("Bram", "dwarf", "novice", 4, "sunny_meadow", "jelly", 216),
        ]
        for game in games.prefix(count) {
            let session = GameSession.newGame(name: game.name, raceID: game.race)
            session.data.hero.classID = game.classID
            session.data.hero.level = game.level
            session.restoreHero()
            session.data.mapID = game.map
            if let pet = session.makePet(species: game.pet, level: max(1, game.level - 5)) {
                session.addPet(pet, countsForQuests: false)
                session.spendSkillPointsEvenly(for: pet.id)
                session.data.activePetID = pet.id
            }
            SaveStore.save(session.data)
            // The carousel goes by when each file was last written: the most recent first.
            if let slot = session.data.slot {
                try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -game.hoursAgo * 3600)],
                                                       ofItemAtPath: SaveStore.url(for: slot).path(percentEncoded: false))
            }
        }
        #endif
    }

    static func session() -> GameSession? {
        let flags = flags
        guard flags["newgame"] != nil else { return nil }
        SaveStore.fileName = "fairyland-debug-save.json"
        let session = GameSession.newGame(name: "Hero", raceID: flags["race"] ?? "human")
        if let level = flags["level"].flatMap(Int.init), level > 1 {
            session.data.hero.level = min(level, GameSession.levelCap)
            session.restoreHero()
        }
        if flags["levelup"] != nil {
            session.data.hero.exp = GameSession.expToNext(level: session.data.hero.level) - 1
        }
        if let gold = flags["gold"].flatMap({ Int($0) }) {
            session.data.gold = gold
        }
        if let fraction = flags["hp"].flatMap(Double.init) {
            session.data.hero.hp = max(1, Int(Double(session.heroStats.hp) * fraction))
        }
        // `mp=0.1`: the hero's MP at that share (a fight's skills greyed out for want of it).
        if let fraction = flags["mp"].flatMap(Double.init) {
            session.data.hero.mp = max(0, Int(Double(session.heroStats.mp) * fraction))
        }
        if let map = flags["map"], Content.shared.map(map) != nil {
            session.data.mapID = map
        }
        // `border=<land>` (or `near=<land>`): you start just inside the border with that land, on the
        // road over it if one crosses (else halfway along it), looking across (`crossing` walks you
        // over). `edge=<north|south|east|west>`: halfway
        // along that side of the land's box, 3 cells in from where its land begins.
        if let here = Content.shared.map(session.data.mapID) {
            let neighbour = (flags["border"] ?? flags["near"]).flatMap { id in Continent.neighbours(of: here).first { $0.def.id == id } }
            let edge = flags["edge"].flatMap(Edge.init(rawValue:))
            if neighbour != nil || edge != nil {
                let map = WorldMap(def: here)
                var spot: GridPoint?
                if let neighbour {
                    if let exit = neighbour.exit, let road = neighbour.road {
                        spot = road.stepped(exit.edge.opposite, by: 5)
                    } else if !neighbour.border.isEmpty {
                        let pair = neighbour.border[neighbour.border.count / 2]
                        let inward = (col: pair.inside.col - pair.outside.col, row: pair.inside.row - pair.outside.row)
                        spot = GridPoint(col: pair.inside.col + inward.col * 5, row: pair.inside.row + inward.row * 5)
                    }
                } else if let edge {
                    var cell: GridPoint = switch edge {
                    case .east: GridPoint(col: here.width - 1, row: here.height / 2)
                    case .west: GridPoint(col: 0, row: here.height / 2)
                    case .north: GridPoint(col: here.width / 2, row: here.height - 1)
                    case .south: GridPoint(col: here.width / 2, row: 0)
                    }
                    while map.contains(cell), !map.isWalkable(cell) { cell = cell.stepped(edge.opposite) }
                    spot = cell.stepped(edge.opposite, by: 3)
                }
                if let spot {
                    session.playerPosition = map.center(of: map.isWalkable(spot) ? spot : map.nearestWalkable(to: spot) ?? spot)
                }
            }
        }
        #if DEBUG
        if let zoom = flags["zoom"].flatMap(Double.init) {
            WorldScene.zoomForDebug(CGFloat(zoom))
        }
        ContinentScene.hillsForDebug = flags["hills"]
        LandStage.offForDebug = Set((flags["off"] ?? "").split(separator: "+").map(String.init))
        #endif
        if let hour = flags["hour"].flatMap({ Int($0) }), (0..<24).contains(hour) {
            // The calendar opens at 9hr (`GameClock.hours`); start the game as long ago as it takes to get here.
            session.data.startedAt = Date().addingTimeInterval(-GameClock.minutes(untilHour: hour) * 60)
            // And held there while the lands build and the shot is taken (`GameClock.frozenAt`).
            GameClock.frozenAt = Date()
        }
        Weather.forced = flags["weather"].flatMap(Weather.init(rawValue:))
        // `curve` (or `nocurve`): the night by a curve on every pixel (Settings → Richer night colours), or not.
        if flags["curve"] != nil { UserDefaults.standard.set(true, forKey: GameSettings.curveNightKey) }
        if flags["nocurve"] != nil { UserDefaults.standard.set(false, forKey: GameSettings.curveNightKey) }
        // Settings > Advanced's Cartoon hero (preview), saved as the switch saves it.
        if flags["cartoonon"] != nil { UserDefaults.standard.set(true, forKey: GameSettings.cartoonHeroKey) }
        if flags["cartoonoff"] != nil { UserDefaults.standard.set(false, forKey: GameSettings.cartoonHeroKey) }
        if flags["book"] != nil {
            for (index, monster) in Content.shared.monsters.prefix(24).enumerated() {
                session.sawMonster(monster.id, level: 3 + index)
            }
        }
        for id in flags["equip"]?.split(separator: "+").map(String.init) ?? [] {
            if let item = Content.shared.item(id), ItemType.equipmentSlots.contains(item.type) {
                session.data.hero.equipment[item.type] = id
            }
        }
        for id in flags["bag"]?.split(separator: "+").map(String.init) ?? [] where Content.shared.item(id) != nil {
            session.addItem(id)
        }
        // `beaten=a+b`: every monster living in those lands beaten once (`all`: every monster).
        for land in flags["beaten"]?.split(separator: "+").map(String.init) ?? [] {
            let monsters = land == "all" ? Content.shared.monsters.map(\.id) : session.monsters(of: land)
            for monster in monsters { session.beatMonster(monster, level: session.data.hero.level) }
        }
        for id in flags["done"]?.split(separator: "+").map(String.init) ?? [] where Content.shared.quest(id) != nil {
            session.data.quests[id] = QuestProgress(state: .completed, count: 0)
        }
        // Like a save from before those quests gave their treasures: they come by post.
        if flags["done"] != nil { session.deliverQuestTreasures() }
        // Taken in the order given, a minute apart: the last at the top of the Quests list.
        let taken = (flags["taken"]?.split(separator: "+").map(String.init) ?? []).filter { Content.shared.quest($0) != nil }
        for (index, id) in taken.enumerated() {
            session.data.quests[id] = QuestProgress(state: .active, count: 0, taken: Date(timeIntervalSinceNow: Double(index - taken.count) * 60))
        }
        #if DEBUG
        // `track=<quest>`: that quest followed on the HUD (`GameSession.trackedQuest`), taken first if it isn't.
        if let id = flags["track"], Content.shared.quest(id) != nil {
            if session.data.quests[id] == nil { session.data.quests[id] = QuestProgress(state: .active, count: 0, taken: Date()) }
            session.data.trackedQuest = id
        }
        #endif
        // `pet=a+b`: the first follows you, the rest wait on the Companions tab, each a little lower.
        for (index, species) in (flags["pet"]?.split(separator: "+").map(String.init) ?? []).enumerated() {
            guard let pet = session.makePet(species: species, level: max(1, session.data.hero.level - 8 - 5 * index)) else { continue }
            session.addPet(pet, countsForQuests: false)
            session.spendSkillPointsEvenly(for: pet.id)
            if index == 0 { session.data.activePetID = pet.id }
        }
        if let count = flags["cards"].flatMap({ Int($0) }) {
            for monster in Content.shared.monsters.prefix(max(0, count)) {
                session.sawMonster(monster.id, level: Content.shared.cardLevel(monster.id))
                session.findCard(of: monster)
            }
        }
        if let count = flags["toys"].flatMap({ Int($0) }), let pet = session.activePet {
            let toys = Content.shared.items.filter { $0.toy == true }
            for index in 0..<max(0, count) where !toys.isEmpty {
                let toy = toys[index % toys.count]
                session.addItem(toy.id)
                session.giveToy(toy.id, to: pet.id)
            }
        }
        if let count = flags["friends"].flatMap({ Int($0) }) {
            // Most bring a companion, as friends do.
            let people: [(name: String, race: String, classID: String, pet: String?)] = [
                ("Dumpling", "human", "fighter", "jelly"), ("Sprout", "elf", "mage", nil),
                ("Clover", "dwarf", "tamer", "bunny"), ("Maple", "human", "mage", "hedgehog"),
            ]
            let friends = people.prefix(min(count, GameSession.maxAllies)).map { person in
                Adventurer(name: person.name, raceID: person.race, classID: person.classID, level: session.data.hero.level,
                           look: .standard, petSpecies: person.pet)
            }
            session.data.friends = (session.data.friends ?? []) + friends
            session.data.partyIDs = (session.data.partyIDs ?? []) + friends.map(\.id)
        }
        // `pals=n`: that many friends who aren't in your party, at a spread of levels round yours, for
        // the Friends list (who's online, and where).
        if let count = flags["pals"].flatMap({ Int($0) }) {
            let names = ["Biscuit", "Hazel", "Noodle", "Poppy", "Pebble", "Juniper", "Toffee", "Willow", "Bramble", "Mochi"]
            let classes = ["fighter", "mage", "tamer"], races = ["human", "elf", "dwarf"]
            let pals = names.prefix(count).enumerated().map { index, name in
                Adventurer(name: name, raceID: races[index % races.count], classID: classes[(index / 2) % classes.count],
                           level: max(1, session.data.hero.level + (index % 5 - 2) * 8), look: .standard,
                           petSpecies: index % 2 == 0 ? "jelly" : nil)
            }
            session.data.friends = (session.data.friends ?? []) + pals
        }
        if flags["unfold"] != nil {
            UserDefaults.standard.set(false, forKey: GameSettings.partyFoldedKey)
        }
        if flags["auto"] != nil {
            UserDefaults.standard.set(true, forKey: GameSettings.autoBattleKey)
        }
        if flags["fast"] != nil {
            UserDefaults.standard.set(2.0, forKey: GameSettings.battleSpeedKey)
        }
        if let style = flags["style"] {
            var look = session.data.hero.look ?? .standard
            look.style = style
            session.data.hero.look = look
        }
        if let gender = flags["gender"] {
            var look = session.data.hero.look ?? .standard
            look.gender = gender
            session.data.hero.look = look
        }
        if let hair = flags["hair"] {
            var look = session.data.hero.look ?? .standard
            look.hair = hair
            session.data.hero.look = look
        }
        if let skin = flags["skin"] {
            var look = session.data.hero.look ?? .standard
            look.skin = skin
            session.data.hero.look = look
        }
        session.applyLook()
        // `class=fighter`, and `learn=bash+power_strike` learns those skills.
        if let classID = flags["class"] {
            session.data.hero.classID = classID
        }
        let skills = flags["learn"]?.split(separator: "+").map(String.init) ?? []
        if !skills.isEmpty {
            session.data.hero.learnedSkills = (session.data.hero.learnedSkills ?? []) + skills
        }
        // `from=<map>`: where its road back to that map comes in, as if you'd just arrived by it (inside a
        // cave, on the side you walked into its mouth from).
        if let from = flags["from"], let def = Content.shared.map(session.data.mapID),
           let road = def.exits.first(where: { $0.to == from }) {
            let grid = WorldMap(def: def)
            session.playerPosition = grid.center(of: grid.entryCell(from: road.edge))
        } else if let from = flags["from"], let def = Content.shared.map(session.data.mapID) {
            // A cave's other level: in front of the stairs that lead back to it, as if just climbed.
            let grid = WorldMap(def: def)
            if let cell = grid.stairsArrival(from: from) { session.playerPosition = grid.center(of: cell) }
        }
        if flags["group"] != nil { Crowd.groupChanceOverride = 1 }
        if let chests = flags["opened"]?.split(separator: "+").map(String.init) {
            session.data.openedChests = (session.data.openedChests ?? []) + chests
            var at = session.data.chestsOpenedAt ?? [:]
            for chest in chests { at[chest] = Date() }
            session.data.chestsOpenedAt = at
        }
        if let seconds = flags["stay"].flatMap({ Double($0) }) {
            GameSession.stayOverride = seconds
            Crowd.mingleOverride = seconds...seconds
        }
        if let at = flags["at"]?.split(separator: ";").first ?? flags["at"].map({ Substring($0) }),
           let def = Content.shared.map(session.data.mapID) {
            let parts = at.split(separator: "_").compactMap { Int($0) }
            if at.hasPrefix("place") {
                // `at=place` (or `place1`, `place2`…): just in front of the land's first (or nth) place to find
                // (`WorldMap.places`), on its footpath or yard.
                let grid = WorldMap(def: def)
                let index = Int(at.dropFirst(5)) ?? 0
                if grid.places.indices.contains(index) {
                    let middle = grid.places[index].middle
                    session.playerPosition = grid.center(of: GridPoint(col: middle.col, row: middle.row - 3))
                }
            } else if at.hasPrefix("local") {
                // `at=local` (or `local1`, `local2`…): a few cells in front of the land's first (or nth,
                // maps.json `locals`, the index of art/cartoon/locals.json's `<land>/local/<n>`) local's home.
                let grid = WorldMap(def: def)
                let index = Int(at.dropFirst(5)) ?? 0
                if let local = def.locals?.dropFirst(index).first, let home = grid.spot(of: local.home) {
                    let spot = GridPoint(col: home.col, row: home.row - 3)
                    session.playerPosition = grid.center(of: grid.nearestWalkable(to: spot) ?? spot)
                }
            } else if at.hasPrefix("gate") {
                // `at=gate` (or `gate1`, `gate2`…): just in front of the town's first (or nth) gate, the
                // middle of a gap in its fence or wall where a road runs through (as `TownFence.place` finds it).
                let grid = WorldMap(def: def)
                // `gate1:0:0`: that far (columns, rows) from the gap's middle instead (the gate's own cell is 0:0).
                let fields = at.dropFirst(4).split(separator: ":", omittingEmptySubsequences: false)
                let index = fields.first.flatMap { Int($0) } ?? 0
                let offset = fields.count == 3 ? (Int(fields[1]) ?? -2, Int(fields[2]) ?? -2) : (-2, -2)
                let fence = Set(grid.fenceCells)
                var gaps: [GridPoint] = []
                for cell in grid.fenceCells.sorted(by: WorldMap.inOrder) {
                    let links = [(1, 0), (0, 1), (-1, 0), (0, -1)].filter { fence.contains(GridPoint(col: cell.col + $0.0, row: cell.row + $0.1)) }
                    guard links.count == 1 else { continue }
                    let step = (-links[0].0, -links[0].1)
                    guard let distance = (2...6).first(where: { fence.contains(GridPoint(col: cell.col + step.0 * $0, row: cell.row + step.1 * $0)) }) else { continue }
                    let middle = GridPoint(col: cell.col + step.0 * distance / 2, row: cell.row + step.1 * distance / 2)
                    if !gaps.contains(where: { abs($0.col - middle.col) + abs($0.row - middle.row) < 3 }) { gaps.append(middle) }
                }
                if gaps.indices.contains(index) {
                    let spot = GridPoint(col: gaps[index].col + offset.0, row: gaps[index].row + offset.1)
                    session.playerPosition = grid.center(of: grid.nearestWalkable(to: spot) ?? spot)
                }
            } else if at.hasPrefix("grass") {
                // `at=grass` (or `grass1`, `grass2`…): in the middle of the land's first (or nth) patch of
                // tall grass (`WorldMap.grassPatches`).
                let grid = WorldMap(def: def)
                let index = Int(at.dropFirst(5)) ?? 0
                if grid.grassPatches.indices.contains(index) {
                    session.playerPosition = grid.center(of: grid.grassPatches[index])
                }
            } else if at.hasPrefix("terrace") {
                // `at=terrace` (or `terrace_side`): at the foot of the town's first terrace's front (or side)
                // stairs, wherever it found room (`WorldMap.raiseTerrace`).
                let grid = WorldMap(def: def)
                if let terrace = grid.terraces.first, at.hasSuffix("back") {
                    // `at=terrace_back`: on the ground just behind its back, halfway along.
                    session.playerPosition = grid.center(of: GridPoint(col: terrace.origin.col + terrace.width / 2,
                                                                       row: terrace.origin.row + terrace.height))
                } else if let terrace = grid.terraces.first {
                    let stair = terrace.stairs[at.hasSuffix("side") ? 1 : 0]
                    let foot = at.hasSuffix("side") ? GridPoint(col: stair.col - 1, row: stair.row) : GridPoint(col: stair.col, row: stair.row - 1)
                    session.playerPosition = grid.center(of: foot)
                }
            } else if at.hasPrefix("mouthtop") {
                // `at=mouthtop` (or `mouthtop<cells>`): just past the far side of the crag over the land's cave
                // mouth, looking back over its top and upper faces (behind-the-wall captures of the cliff kit).
                // The crag is solid, nowhere on it walkable, so this walks straight in from the mouth to the first
                // walkable ground past it, that many cells (2) further on, or the nearest walkable cell to that.
                let grid = WorldMap(def: def)
                let beyond = Double(Int(at.dropFirst(8)) ?? 2)
                if let mouth = grid.hills.first(where: { $0.mouth != nil })?.mouth {
                    func cell(_ d: Double) -> GridPoint {
                        GridPoint(col: Int((mouth.x + mouth.into.x * d).rounded(.down)), row: Int((mouth.y + mouth.into.y * d).rounded(.down)))
                    }
                    var d = 2.0, inside = false
                    while d < 48 {
                        if !grid.isWalkable(cell(d)) { inside = true } else if inside { break }
                        d += 0.5
                    }
                    if inside, d < 48, let spot = grid.nearestWalkable(to: cell(d + beyond), within: 6) {
                        session.playerPosition = grid.center(of: spot)
                    }
                }
            } else if at.hasPrefix("corner"), at.count == 8 {
                // `at=cornerne` (ne, nw, se, sw): 6 cells in from that corner of the land's box (one land
                // at a time's edge captures), on the nearest cell you can walk.
                let grid = WorldMap(def: def)
                let north = at.hasSuffix("ne") || at.hasSuffix("nw"), east = at.hasSuffix("ne") || at.hasSuffix("se")
                let spot = GridPoint(col: east ? def.width - 7 : 6, row: north ? def.height - 7 : 6)
                session.playerPosition = grid.center(of: grid.nearestWalkable(to: spot, within: 24) ?? spot)
            } else if at == "takenriver", let shape = Continent.shape(of: def), let raw = Continent.region(of: def) {
                // `at=takenriver`: beside the middle of the river cells a boxed land took from a neighbour.
                let grid = WorldMap(def: def)
                var taken: [GridPoint] = []
                for row in 0..<def.height {
                    for col in 0..<def.width {
                        let cell = GridPoint(col: col, row: row)
                        if shape.isRiver(cell), shape.owns(cell), !raw.owns(cell) { taken.append(cell) }
                    }
                }
                if !taken.isEmpty {
                    let spot = taken[taken.count / 2]
                    session.playerPosition = grid.center(of: grid.nearestWalkable(to: spot, within: 12) ?? spot)
                }
            } else if at.hasPrefix("exit"), let shape = Continent.shape(of: def) {
                // `at=exit<land>`: on the road out to that land, 7 cells in from where it leaves the box.
                let to = String(at.dropFirst(4))
                let grid = WorldMap(def: def)
                if let road = shape.roads[to], let edge = def.exits.first(where: { $0.to == to })?.edge {
                    let spot = road.at.stepped(edge.opposite, by: 7)
                    session.playerPosition = grid.center(of: grid.nearestWalkable(to: spot, within: 8) ?? spot)
                }
            } else if at.hasPrefix("building") {
                // `at=building` (or `building<n>`): just in front of the land's first (nth) own building
                // (`WorldMap.buildings`), for its size beside the hero.
                let grid = WorldMap(def: def)
                let pick = Int(at.dropFirst(8)) ?? 0
                if grid.buildings.indices.contains(pick) {
                    let anchor = grid.buildings[pick].anchor
                    let spot = GridPoint(col: anchor.col + 1, row: anchor.row - 2)
                    session.playerPosition = grid.center(of: grid.nearestWalkable(to: spot, within: 6) ?? spot)
                }
            } else if at.hasPrefix("lamp") {
                // `at=lamp` (or `lamp<n>`): just in front of the town's first (nth) street lamp, for its glow.
                let grid = WorldMap(def: def)
                let lamps = grid.streetDecor.filter { $0.art == "street_lamp" }
                let pick = Int(at.dropFirst(4)) ?? 0
                if lamps.indices.contains(pick) {
                    let lamp = lamps[pick].cell
                    let spot = GridPoint(col: lamp.col + 1, row: lamp.row + 2)
                    session.playerPosition = grid.center(of: grid.nearestWalkable(to: spot, within: 4) ?? spot)
                }
            } else if parts.count == 2 {
                let grid = WorldMap(def: def)
                session.playerPosition = grid.center(of: grid.offset(parts[0], parts[1]))
            }
        }
        #if DEBUG
        // `roadside=fence|wall|row`: on the road by the land's first stretch lined with that
        // (`LandPlanner.planRoadsides`; any if it has none), two cells out from it.
        if let kind = flags["roadside"], let def = Content.shared.map(session.data.mapID) {
            let grid = WorldMap(def: def)
            let lines = LandPlanner(def: def, map: grid, art: ArtLibrary.shared).planRoadsidesForDebug()
            if let line = lines.first(where: { $0.kind.rawValue == kind }) ?? lines.first, !line.cells.isEmpty {
                let middle = line.cells[line.cells.count / 2]
                let road = [Edge.north, .east, .south, .west].map { middle.stepped($0, by: 2) }
                    .first(where: { grid.contains($0) && grid.ground[$0.row][$0.col] == .path }) ?? middle
                session.playerPosition = grid.center(of: road)
            }
        }
        // `ring=0`: a couple of cells south of the land's first fairy ring (`LandPlanner.planFairyRings`).
        if let pick = flags["ring"].flatMap({ Int($0) }), let def = Content.shared.map(session.data.mapID) {
            let grid = WorldMap(def: def)
            let rings = LandPlanner(def: def, map: grid, art: ArtLibrary.shared).planFairyRingsForDebug()
            if rings.indices.contains(pick) {
                let middle = rings[pick]
                let spot = GridPoint(col: middle.col - 2, row: middle.row - 2)
                session.playerPosition = grid.center(of: grid.nearestWalkable(to: spot) ?? spot)
            }
        }
        // `falls=0`: a few cells out in front of the land's first (nth) waterfall over a terrace's face
        // (`LandPlanner.planCliffFalls`), looking up at it.
        if let pick = flags["falls"].flatMap({ Int($0) }), let def = Content.shared.map(session.data.mapID) {
            let grid = WorldMap(def: def)
            let falls = LandPlanner(def: def, map: grid, art: ArtLibrary.shared).planCliffFallsForDebug()
            if falls.indices.contains(pick) {
                let foot = falls[pick].foot
                let spot = GridPoint(col: Int(foot.x) - 3, row: Int(foot.y) - 3)
                session.playerPosition = grid.center(of: grid.nearestWalkable(to: spot) ?? spot)
            }
        }
        #endif
        if let pick = flags["hill"], let def = Content.shared.map(session.data.mapID) {
            let grid = WorldMap(def: def)
            // A range by its place, or `tallest`: the one with the highest top, up its highest trail.
            let tallest = Int(pick) == nil
            let index = Int(pick) ?? grid.hills.indices.filter { !grid.hills[$0].isCrag }.max { grid.hills[$0].peak < grid.hills[$1].peak }
            if let index, grid.hills.indices.contains(index) {
                let hill = grid.hills[index]
                let highest = hill.trails.indices.max { hill.lobes[hill.trails[$0].lobe].peak < hill.lobes[hill.trails[$1].lobe].peak }
                let chosen: Int = tallest ? (highest ?? 0) : 0
                let which = flags["trail"].flatMap { Int($0) } ?? chosen
                if flags["face"] != nil || (hill.trails.isEmpty && flags["ontop"] == nil), let summit = hill.lobes.max(by: { $0.peak < $1.peak }) {
                    // A few cells out in front of its tallest summit's face, looking up it.
                    let out = (summit.front ?? summit.across) + 3
                    let spot = CGPoint(x: summit.x - out * 0.7071, y: summit.y - out * 0.7071)
                    session.playerPosition = WorldMap.project(CGPoint(x: spot.x * WorldMap.tileSize, y: spot.y * WorldMap.tileSize))
                } else if hill.trails.isEmpty, flags["ontop"] != nil,
                          let top = hill.cells.filter({ grid.isWalkable($0) }).max(by: { grid.height(at: grid.center(of: $0)) < grid.height(at: grid.center(of: $1)) }) {
                    // Terraces have no trail: up on their highest level you can walk on.
                    session.playerPosition = grid.center(of: top)
                } else if hill.trails.indices.contains(which), let foot = hill.trails[which].points.first, let top = hill.trails[which].points.last {
                    let spot = flags["ontop"] != nil ? top : foot
                    session.playerPosition = WorldMap.project(CGPoint(x: spot.x * WorldMap.tileSize, y: spot.y * WorldMap.tileSize))
                }
            }
        }
        if let pick = flags["summit"].flatMap({ Int($0) }), let def = Content.shared.map(session.data.mapID) {
            // Up on a summit (the tallest first), a step in front of its top and whoever's there.
            let grid = WorldMap(def: def)
            if grid.summits.indices.contains(pick) {
                let top = grid.summits[pick]
                session.playerPosition = WorldMap.project(CGPoint(x: (top.x - 2) * WorldMap.tileSize, y: (top.y - 2) * WorldMap.tileSize))
            }
        }
        if let pick = flags["local"].flatMap({ Int($0) }), let def = Content.shared.map(session.data.mapID),
           let local = def.locals?.dropFirst(pick).first {
            let grid = WorldMap(def: def)
            if let home = grid.spot(of: local.home) {
                session.playerPosition = grid.center(of: grid.nearestWalkable(to: GridPoint(col: home.col - 2, row: home.row - 2)) ?? home)
            }
        }
        if let pick = flags["bridge"].flatMap({ Int($0) }) ?? flags["jetty"].flatMap({ Int($0) }), let def = Content.shared.map(session.data.mapID) {
            let grid = WorldMap(def: def)
            // `jetty=N`: the Nth of its jetties, wherever its bridges come in the list.
            let bridges = flags["jetty"] != nil ? grid.bridges.filter { $0.kind == .jetty } : grid.bridges
            if bridges.indices.contains(pick) {
                let bridge = bridges[pick]
                // A jetty from where it leaves the shore, looking out; a bridge from its middle.
                let along = !bridge.landsAtEnd ? bridge.start : !bridge.landsAtStart ? bridge.end : (bridge.start + bridge.end) / 2
                // `side=k` (with bridge=): k lanes off the deck's side instead, out on the water (-k the other side).
                let side = flags["side"].flatMap { Int($0) } ?? 0
                let lane = side < 0 ? bridge.lane + side : side > 0 ? bridge.lane + bridge.lanes - 1 + side : bridge.lane
                session.playerPosition = grid.center(of: bridge.cell(lane: lane, along: along))
            }
        }
        // `lake=N`: out in the middle of the land's Nth lake (on the ice, where it's frozen over).
        if let pick = flags["lake"].flatMap({ Int($0) }), let def = Content.shared.map(session.data.mapID) {
            let grid = WorldMap(def: def)
            if grid.lakes.indices.contains(pick) {
                let water = grid.lakes[pick].water
                let count = Double(max(1, water.count))
                let mid = (x: water.reduce(0.0) { $0 + Double($1.col) } / count, y: water.reduce(0.0) { $0 + Double($1.row) } / count)
                if let cell = water.min(by: { hypot(Double($0.col) - mid.x, Double($0.row) - mid.y) < hypot(Double($1.col) - mid.x, Double($1.row) - mid.y) }) {
                    session.playerPosition = grid.center(of: cell)
                }
            }
        }
        // `pond=N`: beside the land's Nth pond (lakes and ponds alike), on the nearest walkable cell to its middle.
        if let pick = flags["pond"].flatMap({ Int($0) }), let def = Content.shared.map(session.data.mapID) {
            let grid = WorldMap(def: def)
            if grid.ponds.indices.contains(pick), !grid.ponds[pick].isEmpty {
                let water = grid.ponds[pick]
                let count = Double(water.count)
                let mid = GridPoint(col: Int((water.reduce(0.0) { $0 + Double($1.col) } / count).rounded()),
                                    row: Int((water.reduce(0.0) { $0 + Double($1.row) } / count).rounded()))
                // On its bank: the nearest dry cell beside its water.
                let inside = Set(water)
                let bank = water.flatMap { cell in
                    [(1, 0), (-1, 0), (0, 1), (0, -1)].map { GridPoint(col: cell.col + $0.0, row: cell.row + $0.1) }
                }.filter { !inside.contains($0) && grid.isWalkable($0) }
                // On a straight stretch of shore (at most three water cells round it), so the cartoon world's bank,
                // which draws the water half a cell into the grass, leaves its middle on dry ground.
                func wet(_ cell: GridPoint) -> Int {
                    (-1...1).flatMap { dr in (-1...1).map { GridPoint(col: cell.col + $0, row: cell.row + dr) } }.filter(inside.contains).count
                }
                let straight = bank.filter { wet($0) <= 3 }
                let spot = (straight.isEmpty ? bank : straight).min { hypot(Double($0.col - mid.col), Double($0.row - mid.row)) < hypot(Double($1.col - mid.col), Double($1.row - mid.row)) }
                session.playerPosition = grid.center(of: spot ?? mid)
                // `enter` (with `pond=`): walk straight toward the pond's middle, into its shore.
                if let spot {
                    let ahead = WorldMap.project(CGPoint(x: Double(mid.col - spot.col), y: Double(mid.row - spot.row)))
                    let length = max(0.001, (ahead.x * ahead.x + ahead.y * ahead.y).squareRoot())
                    enterStick = CGVector(dx: ahead.x / length, dy: ahead.y / length)
                }
            }
        }
        let mouthFlag = flags["mouth"]?.split(separator: ":").map(String.init) ?? []
        if let pick = mouthFlag.first.flatMap({ Int($0) }), let def = Content.shared.map(session.data.mapID) {
            let grid = WorldMap(def: def)
            let out = mouthFlag.count > 1 ? Double(mouthFlag[1]) ?? 6 : 6
            // `mouth=0:3:1`: that many cells to the side of its middle too, along the face (an outer trigger cell).
            let side = mouthFlag.count > 2 ? Double(mouthFlag[2]) ?? 0 : 0
            if grid.crags.indices.contains(pick), let mouth = grid.hills[grid.crags[pick].hill].mouth {
                let x = mouth.x - mouth.into.x * out - mouth.into.y * side
                let y = mouth.y - mouth.into.y * out + mouth.into.x * side
                let spot = GridPoint(col: Int(x.rounded(.down)), row: Int(y.rounded(.down)))
                session.playerPosition = grid.center(of: grid.nearestWalkable(to: spot) ?? spot)
                // `enter`: the stick held straight in, toward the mouth (a live walk through it).
                let ahead = WorldMap.project(CGPoint(x: mouth.into.x, y: mouth.into.y))
                let length = max(0.001, (ahead.x * ahead.x + ahead.y * ahead.y).squareRoot())
                enterStick = CGVector(dx: ahead.x / length, dy: ahead.y / length)
            }
        }
        if let pick = flags["harbor"].flatMap({ Int($0) }), let def = Content.shared.map(session.data.mapID) {
            let grid = WorldMap(def: def)
            if grid.harbors.indices.contains(pick) {
                let dock = grid.harbors[pick].road.at
                session.playerPosition = grid.center(of: grid.nearestWalkable(to: dock) ?? dock)
            }
        }
        if let id = flags["title"], Content.shared.title(id) != nil {
            session.data.titles = (session.data.titles ?? []) + [id]
            session.data.title = id
        }
        if let day = flags["gift"] {
            session.data.giftDay = nil
            session.data.giftDays = max(0, (Int(day) ?? 1) - 1)
        }
        if let done = flags["bounties"].flatMap({ Int($0) }) {
            // Made on the map you start on, as the game would once you're there.
            session.markVisited(session.data.mapID)
            let board = session.refreshBounties()
            for index in board.bounties.indices.prefix(done) {
                session.data.bounties?.bounties[index].progress = board.bounties[index].count
            }
        }
        // `away=1`: friends waiting for you to come back for them, a few steps east of you.
        if let count = flags["away"].flatMap({ Int($0) }), let def = Content.shared.map(session.data.mapID) {
            let grid = WorldMap(def: def)
            let start = session.playerPosition ?? grid.center(of: grid.center)
            for friend in session.partyMembers.prefix(count) {
                guard let index = session.data.friends?.firstIndex(where: { $0.id == friend.id }) else { continue }
                session.data.friends?[index].waitingAt = Spot(mapID: def.id, position: [Double(start.x) + 160, Double(start.y) + 20])
            }
        }
        // `buyequip=<item>`: bought from the bag's gold (`buy`, its level and price checks), worn (`equip`), saved to
        // the debug save file and read back from it, so what's shown is the reloaded game. Logs each step's result.
        if let id = flags["buyequip"], Content.shared.item(id) != nil {
            let bought = session.buy(id)
            session.equip(id)
            session.save()
            let reloaded = SaveStore.load().map(GameSession.init(data:))
            let line = "buyequip \(id): level \(session.data.hero.level), bought \(bought), worn \(session.equipped(.armor)?.id ?? "-"), gold \(session.data.gold), in bag \(session.count(of: id)), reloaded worn \(reloaded?.equipped(.armor)?.id ?? "-"), reloaded gold \(reloaded?.data.gold ?? -1)"
            print("🧪 " + line)
            if let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                try? line.write(to: docs.appendingPathComponent("buyequip.txt"), atomically: true, encoding: .utf8)
            }
            if let reloaded {
                reloaded.restoreHero()
                return reloaded
            }
        }
        return session
    }

    static func apply(to coordinator: GameCoordinator) {
        let flags = flags
        if flags["battle"] != nil {
            // Like a real encounter, the fight starts once the map is on screen, over the spot
            // you're standing on (WorldScene.battleBackdrop), not on plain grass.
            // As long as the screenshots wait for a first frame (tools/screenshots.sh, 480 s): a land
            // slow to build on CI (Starfall Isle took over a minute) was pictured half built after
            // 60, and SpriteKit crashed drawing its hills (2026-10-30). Not ready by then: no backdrop.
            Task {
                for _ in 0..<1880 {
                    if coordinator.isReady, coordinator.mapScene.view != nil { break }
                    try? await Task.sleep(for: .milliseconds(250))
                }
                let ready = coordinator.isReady && coordinator.mapScene.view != nil
                startBattle(on: coordinator, flags: flags, backdrop: ready ? coordinator.mapScene.battleBackdrop(hiding: nil) : nil)
            }
        }
        // `cartoonflip=<s>`: in one running game, Settings' Cartoon hero (preview) switched as the switch
        // does it (hero and HUD face redrawn at once), then a fight.
        if let flip = flags["cartoonflip"] {
            Task {
                for _ in 0..<1880 {
                    if coordinator.isReady, coordinator.mapScene.view != nil { break }
                    try? await Task.sleep(for: .milliseconds(250))
                }
                // Switched every `flip` seconds (8 unless set), 15 times (ending on), so a recording that
                // starts late still catches it; then the fight.
                for _ in 0..<15 {
                    try? await Task.sleep(for: .seconds(Double(flip) ?? 8))
                    UserDefaults.standard.set(!GameSettings.cartoonHero, forKey: GameSettings.cartoonHeroKey)
                    coordinator.session.cartoonHeroChanged()
                }
                try? await Task.sleep(for: .seconds(4))
                startBattle(on: coordinator, flags: flags, backdrop: coordinator.mapScene.battleBackdrop(hiding: nil))
            }
        }
        #if DEBUG
        if flags["demo"] != nil { playDemo(on: coordinator) }
        if flags["walkloop"] != nil { walkLoop(on: coordinator) }
        #endif
        #if DEBUG
        if let id = flags["boss"], let npc = Content.shared.npc(id) {
            Task {
                for _ in 0..<240 {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard coordinator.isReady, coordinator.mapScene.view != nil else { continue }
                    try? await Task.sleep(for: .seconds(1))
                    coordinator.fightBoss(npc)
                    // With `win`: the boss and its minions fall, and the first win's story is told.
                    if flags["win"] != nil, let battle = coordinator.battle {
                        try? await Task.sleep(for: .seconds(2))
                        battle.winForDebug()
                    }
                    return
                }
            }
        }
        // `invite=1`: like walking up to the nearest adventurers and pressing Befriend, then Invite.
        if let count = flags["invite"].flatMap({ Int($0) }) {
            Task {
                for _ in 0..<240 {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard coordinator.isReady, coordinator.mapScene.view != nil else { continue }
                    try? await Task.sleep(for: .seconds(1))
                    let newcomers = coordinator.mapScene.summonAdventurersForDebug(count)
                    // The map notes who's around every 0.4 s; inviting needs them counted.
                    try? await Task.sleep(for: .seconds(1))
                    for adventurer in newcomers {
                        if flags["guest"] == nil { coordinator.befriend(adventurer) }
                        try? await Task.sleep(for: .seconds(1))
                        // They always say yes here (`declined` shows a no).
                        coordinator.session.invite(adventurer.id, met: adventurer)
                        coordinator.session.nearbyAdventurer = nil
                        try? await Task.sleep(for: .seconds(1))
                    }
                    return
                }
            }
        }
        // `meet`: the nearest adventurer comes over and stays, so their card (`AdventurerCard`) shows.
        if flags["meet"] != nil {
            Task {
                for _ in 0..<240 {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard coordinator.isReady, coordinator.mapScene.view != nil else { continue }
                    try? await Task.sleep(for: .seconds(1))
                    _ = coordinator.mapScene.summonAdventurersForDebug(1)
                    return
                }
            }
        }
        // `group`: the nearest adventurers travelling together come over, in line.
        if flags["group"] != nil {
            Task {
                for _ in 0..<240 {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard coordinator.isReady, coordinator.mapScene.view != nil else { continue }
                    try? await Task.sleep(for: .seconds(1))
                    let group = coordinator.mapScene.summonAdventurersForDebug(0)
                    // `joinparty`: whoever leads lets you join, and they set off with you behind.
                    if flags["joinparty"] != nil, let leader = group.first,
                       let reply = coordinator.session.askToJoin(group, roll: 0) {
                        coordinator.mapScene.adventurerSays(reply.line, leader.id)
                    }
                    return
                }
            }
        }
        // `meet=1`: like `invite`, the nearest adventurers come over, but stay strangers: their card's buttons.
        if let count = flags["meet"].flatMap({ Int($0) }) {
            Task {
                for _ in 0..<240 {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard coordinator.isReady, coordinator.mapScene.view != nil else { continue }
                    try? await Task.sleep(for: .seconds(1))
                    let met = coordinator.mapScene.summonAdventurersForDebug(count)
                    // `declined`: friends now, they turn down your invite (the map notes who's around
                    // every 0.4 s first).
                    if flags["declined"] != nil, let first = met.first {
                        coordinator.befriend(first)
                        try? await Task.sleep(for: .seconds(1))
                        if let reply = coordinator.session.askAlong(first.id, roll: 1) {
                            coordinator.mapScene.adventurerSays(reply.line, first.id)
                        }
                    }
                    // `tap=<what>`: as if you tapped the nearest one's card: face (their window),
                    // befriend, invite or trade.
                    if let what = flags["tap"], let first = met.first {
                        try? await Task.sleep(for: .seconds(1))
                        let who = coordinator.session.nearbyAdventurer ?? first
                        switch what {
                        case "face": coordinator.open(.profile(.adventurer(who)))
                        case "befriend": coordinator.befriend(who)
                        case "invite": coordinator.invite(who)
                        case "trade": coordinator.trade(with: who)
                        default: break
                        }
                    }
                    return
                }
            }
        }
        // `notices`: once the map is on screen, three notices toast under the minimap, over and over.
        if flags["notices"] != nil {
            Task {
                while !(coordinator.isReady && coordinator.mapScene.view != nil) {
                    try? await Task.sleep(for: .milliseconds(500))
                }
                while true {
                    coordinator.session.post("+6389 EXP  +2699 gold", .reward)
                    try? await Task.sleep(for: .milliseconds(300))
                    coordinator.session.post("Found Copper Gauntlets!", .reward)
                    try? await Task.sleep(for: .milliseconds(300))
                    coordinator.session.post("Quest updated: Sleepy Stars (2/5)", .quest)
                    try? await Task.sleep(for: .seconds(3))
                }
            }
        }
        // `feather`: once the map is on screen, a Homeward Feather lifts the hero, held mid-rise.
        if flags["feather"] != nil {
            Task {
                for _ in 0..<240 {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard coordinator.isReady, coordinator.mapScene.view != nil else { continue }
                    try? await Task.sleep(for: .seconds(1))
                    coordinator.mapScene.featherAwayForDebug()
                    return
                }
            }
        }
        // `waystone=<seconds>`: once the map is on screen, a waystone's light takes the hero, held that far in.
        if let held = flags["waystone"].flatMap(Double.init) {
            Task {
                for _ in 0..<240 {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard coordinator.isReady, coordinator.mapScene.view != nil else { continue }
                    try? await Task.sleep(for: .seconds(1))
                    coordinator.mapScene.waystoneAwayForDebug(held: held)
                    return
                }
            }
        }
        // `crossing` (with `near=<land>`): once the continent's drawn round you, you walk over the line
        // into that land; ready as you arrive, its name at the top of the screen. `early`: before
        // it's laid out, onto its plain ground, ready once it's laid out round you.
        #if DEBUG
        if flags["crossing"] != nil, let id = flags["near"] {
            Task {
                for _ in 0..<480 {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard coordinator.isReady, coordinator.mapScene.view != nil, let continent = coordinator.continent else { continue }
                    await continent.walkIntoForDebug(id, early: flags["early"] != nil)
                    try? await Task.sleep(for: .seconds(1))
                    markReady(nextDoorShown: true)
                    return
                }
            }
        }
        #endif
        // `local=n`: once the map is on screen, the local you start beside starts on their story.
        if flags["local"] != nil {
            Task {
                for _ in 0..<240 {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard coordinator.isReady, coordinator.mapScene.view != nil else { continue }
                    try? await Task.sleep(for: .seconds(1))
                    coordinator.mapScene.localTellsForDebug()
                    return
                }
            }
        }
        // `say=<text>`: once the map is on screen, the hero says it in a bubble that stays.
        if let way = flags["facing"].flatMap(Direction.init(rawValue:)) {
            Task {
                for _ in 0..<240 {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard coordinator.isReady, coordinator.mapScene.view != nil else { continue }
                    try? await Task.sleep(for: .seconds(1))
                    coordinator.mapScene.turnForDebug(way)
                    return
                }
            }
        }
        if let text = flags["say"] {
            Task {
                for _ in 0..<240 {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard coordinator.isReady, coordinator.mapScene.view != nil else { continue }
                    try? await Task.sleep(for: .seconds(1))
                    coordinator.mapScene.sayForDebug(text)
                    return
                }
            }
        }
        // `quiet`: footsteps switched off in Settings. It stays off, so its scene runs last.
        if flags["quiet"] != nil {
            UserDefaults.standard.set(false, forKey: GameSettings.footstepsKey)
        }
        // `calm`: no monster cuts in while a screenshot waits.
        if flags["calm"] != nil {
            Task {
                for _ in 0..<720 where !(coordinator.isReady && coordinator.mapScene.view != nil) {
                    try? await Task.sleep(for: .milliseconds(250))
                }
                coordinator.mapScene.holdsEncounters = true
            }
        }
        // `out` (with `from=`, inside a cave): walk back out by the road to that map, the stick held toward its edge.
        if flags["out"] != nil, let from = flags["from"], let def = Content.shared.map(coordinator.session.data.mapID),
           let road = def.exits.first(where: { $0.to == from }) {
            let grid: CGPoint = switch road.edge {
            case .north: CGPoint(x: 0, y: 1)
            case .south: CGPoint(x: 0, y: -1)
            case .east: CGPoint(x: 1, y: 0)
            case .west: CGPoint(x: -1, y: 0)
            }
            let screen = WorldMap.project(grid)
            let length = max(0.001, (screen.x * screen.x + screen.y * screen.y).squareRoot())
            let stick = CGVector(dx: screen.x / length, dy: screen.y / length)
            Task {
                for _ in 0..<720 where !(coordinator.isReady && coordinator.mapScene.view != nil) {
                    try? await Task.sleep(for: .milliseconds(250))
                }
                coordinator.mapScene.holdsEncounters = true
                try? await Task.sleep(for: .seconds(4))
                // Until the map changes: out, you stand where the road brings you, not walking on.
                let cave = coordinator.session.data.mapID
                for _ in 0..<160 where coordinator.session.data.mapID == cave {
                    coordinator.input.move = stick
                    try? await Task.sleep(for: .milliseconds(100))
                }
                coordinator.input.move = .zero
            }
        }
        // `enter` (with `mouth=`): walk straight into the cave's mouth for ten seconds.
        if flags["enter"] != nil, let stick = enterStick {
            Task {
                for _ in 0..<720 where !(coordinator.isReady && coordinator.mapScene.view != nil) {
                    try? await Task.sleep(for: .milliseconds(250))
                }
                coordinator.mapScene.holdsEncounters = true
                try? await Task.sleep(for: .seconds(4))
                for _ in 0..<60 {
                    coordinator.input.move = stick
                    try? await Task.sleep(for: .milliseconds(250))
                }
                coordinator.input.move = .zero
            }
        }
        // `walk=1_0`: a loop round a long box, that way first, for as long as the app runs.
        if let walk = flags["walk"] {
            let way = walk.split(separator: "_").compactMap { Double($0) }
            if way.count == 2 {
                Task {
                    for _ in 0..<240 where !(coordinator.isReady && coordinator.mapScene.view != nil) {
                        try? await Task.sleep(for: .milliseconds(250))
                    }
                    coordinator.mapScene.holdsEncounters = true
                    let legs: [(CGVector, Double)] = [
                        (CGVector(dx: way[0], dy: way[1]), 3), (CGVector(dx: -way[1], dy: way[0]), 1),
                        (CGVector(dx: -way[0], dy: -way[1]), 3), (CGVector(dx: way[1], dy: -way[0]), 1),
                    ]
                    while !Task.isCancelled {
                        for (move, seconds) in legs {
                            coordinator.input.move = move
                            try? await Task.sleep(for: .seconds(seconds))
                        }
                    }
                }
            }
        }
        // `glide=1_0`: push that way 1.2 s, let go 2 s, push back 1.2 s, let go 2 s, over and over
        // (the glide on ice). `tapwalk=dx_dy`: as if you tapped that many cells away, then back.
        if let glide = flags["glide"] {
            let way = glide.split(separator: "_").compactMap { Double($0) }
            if way.count == 2 {
                Task {
                    for _ in 0..<720 where !(coordinator.isReady && coordinator.mapScene.view != nil) {
                        try? await Task.sleep(for: .milliseconds(250))
                    }
                    coordinator.mapScene.holdsEncounters = true
                    try? await Task.sleep(for: .seconds(2))
                    while !Task.isCancelled {
                        for sign in [1.0, -1.0] {
                            coordinator.input.move = CGVector(dx: way[0] * sign, dy: way[1] * sign)
                            try? await Task.sleep(for: .milliseconds(1200))
                            coordinator.input.move = .zero
                            try? await Task.sleep(for: .seconds(2))
                        }
                    }
                }
            }
        }
        #if DEBUG
        // `bench=<seconds>`: the frame timing on, 20 s standing, then 24 cells east every 8 s (about
        // the land a walk brings in that long), each second's frame rate, frame time, worst frame
        // and memory written to Documents/bench.jsonl (and the log), for a phone's numbers.
        if let seconds = flags["bench"].flatMap(Double.init) {
            Task {
                for _ in 0..<720 where !(coordinator.isReady && coordinator.mapScene.view != nil) {
                    try? await Task.sleep(for: .milliseconds(250))
                }
                coordinator.mapScene.holdsEncounters = true
                FrameTiming.isOn = true
                let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("bench.jsonl")
                try? Data().write(to: url)
                let began = Date()
                var lastJump = began.addingTimeInterval(12)
                while Date().timeIntervalSince(began) < seconds {
                    try? await Task.sleep(for: .seconds(1))
                    let t = Date().timeIntervalSince(began)
                    if ContinentScene.singleLand {
                        // One land at a time: over the roads to Sunny Meadow at 40 s, Twilight Woods at 90.
                        for (at, land) in [(40, "sunny_meadow"), (90, "twilight_woods")] where Int(t) == at {
                            (coordinator.mapScene as? ContinentScene)?.crossForDebug(land)
                        }
                    } else if t > 20, Date().timeIntervalSince(lastJump) >= 8 {
                        (coordinator.mapScene as? ContinentScene)?.jumpForDebug(24, 0)
                        lastJump = Date()
                    }
                    let head = FrameTiming.shared.summary.split(separator: "\n").map(String.init)
                    let land = (coordinator.mapScene as? ContinentScene)?.here?.id ?? "-"
                    let line: [String: Any] = ["t": Int(t), "timing": head, "footprintMB": Self.footprintMB(), "land": land,
                                               "ready": coordinator.isReady]
                    if let data = try? JSONSerialization.data(withJSONObject: line), let handle = try? FileHandle(forWritingTo: url) {
                        handle.seekToEndOfFile()
                        handle.write(data + Data("\n".utf8))
                        try? handle.close()
                    }
                    NSLog("BENCH %@", String(data: (try? JSONSerialization.data(withJSONObject: line)) ?? Data(), encoding: .utf8) ?? "")
                }
                NSLog("BENCH done")
            }
        }
        #endif
        // `walkout=<land>`: once the map is up (and 4 s on), walk to where the road to that land
        // crosses the border, into the dark and through the loading card (one land at a time).
        if let land = flags["walkout"] {
            Task {
                for _ in 0..<720 where !(coordinator.isReady && coordinator.mapScene.view != nil) {
                    try? await Task.sleep(for: .milliseconds(250))
                }
                coordinator.mapScene.holdsEncounters = true
                try? await Task.sleep(for: .seconds(4))
                (coordinator.mapScene as? ContinentScene)?.walkOutForDebug(land)
            }
        }
        if let tap = flags["tapwalk"] {
            let way = tap.split(separator: "_").compactMap { Int($0) }
            if way.count == 2 {
                Task {
                    for _ in 0..<720 where !(coordinator.isReady && coordinator.mapScene.view != nil) {
                        try? await Task.sleep(for: .milliseconds(250))
                    }
                    coordinator.mapScene.holdsEncounters = true
                    try? await Task.sleep(for: .seconds(2))
                    while !Task.isCancelled {
                        for sign in [1, -1] {
                            (coordinator.mapScene as? ContinentScene)?.tapWalkForDebug(way[0] * sign, way[1] * sign)
                            try? await Task.sleep(for: .seconds(5))
                        }
                    }
                }
            }
        }
        if flags["duel"] != nil {
            let level = coordinator.session.data.hero.level
            let hazel = Adventurer(name: "Hazel", raceID: "elf", classID: "tamer", level: level, look: .standard)
            // `duel=party`: Hazel travels with two others, and the duel takes on all three.
            if flags["duel"] == "party" {
                coordinator.session.nearbyGroup = [hazel,
                                                   Adventurer(name: "Bramble", raceID: "dwarf", classID: "fighter", level: level, look: .standard),
                                                   Adventurer(name: "Wren", raceID: "human", classID: "mage", level: level, look: .standard)]
            }
            coordinator.duelForDebug(hazel)
            if flags["win"] != nil, let battle = coordinator.battle {
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    battle.winForDebug()
                }
            }
        }
        #endif
        // `announce`: once the map is on screen, a few notices (and the chat, with `chat`).
        if flags["announce"] != nil {
            Task {
                for _ in 0..<240 {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard coordinator.isReady else { continue }
                    coordinator.announcer.showOffForDebug()
                    if flags["chat"] != nil { coordinator.open(.chat) }
                    return
                }
            }
        } else if flags["chat"] != nil {
            coordinator.open(.chat)
        }
        if flags["finishall"] != nil {
            TestHeroes.finishQuestsAndAchievements(coordinator.session)
        }
        // `chatfeed=<seconds>`: once the map is on screen, fourteen lines said at once, then one more every
        // that many seconds, to watch the chat follow the latest (or count what came in while you're scrolled up).
        if let every = flags["chatfeed"].flatMap(Double.init), every > 0 {
            let session = coordinator.session
            let names = ["Mira", "Tobin", "Wren", "Pell"]
            Task {
                for _ in 0..<600 {
                    if coordinator.isReady { break }
                    try? await Task.sleep(for: .milliseconds(500))
                }
                for index in 1...14 { session.postChat("Test line \(index): the road east is clear.", from: names[index % 4], kind: .villager) }
                var index = 15
                while index < 1000 {
                    try? await Task.sleep(for: .seconds(every))
                    session.postChat("Test line \(index): anyone heading to the market?", from: names[index % 4], kind: .villager)
                    index += 1
                }
            }
        }
        // `emote=<id>`: once the map is on screen, the hero shows that emote over their head, again every
        // 2.5 seconds, so a capture catches it.
        if let emote = flags["emote"].flatMap(Emote.init(rawValue:)) {
            Task {
                for _ in 0..<240 {
                    try? await Task.sleep(for: .milliseconds(500))
                    if coordinator.isReady { break }
                }
                for _ in 0..<40 {
                    coordinator.emote(emote)
                    try? await Task.sleep(for: .milliseconds(2500))
                }
            }
        }
        if let tab = flags["menu"].flatMap({ MenuTab(rawValue: $0.capitalized) }) {
            coordinator.open(.menu(tab))
        }
        if let npc = flags["npc"] {
            coordinator.open(.npc(npc))
        }
        // `bank=<banker>`: that banker's bank, its window open.
        if let banker = flags["bank"] {
            coordinator.open(.bank(banker))
        }
        // `drop=a+b`: once the map's up, all of each (put in the bag with `bag=`) dropped in a pile,
        // set down a step to your right so you don't stand on it.
        if let drop = flags["drop"] {
            Task {
                for _ in 0..<240 {
                    try? await Task.sleep(for: .milliseconds(500))
                    let session = coordinator.session
                    guard coordinator.isReady, session.playerPosition != nil else { continue }
                    for id in drop.split(separator: "+").map(String.init) { session.drop(id, session.count(of: id)) }
                    if var piles = session.data.lostPiles, let last = piles.indices.last, let at = piles[last].position, at.count == 2 {
                        piles[last].position = [at[0] + 48, at[1]]
                        session.data.lostPiles = piles
                    }
                    return
                }
            }
        }
        if let who = flags["profile"] {
            let session = coordinator.session
            let profile: Profile? = switch who {
            case "pet": session.activePet.map { .pet($0.id) }
            case "friend": session.partyMembers.first.map { .adventurer($0) }
            case "friend2": session.partyMembers.dropFirst().first.map { .adventurer($0) }
            default: .hero
            }
            if let profile { coordinator.open(.profile(profile)) }
        }
        if flags["book"] != nil {
            coordinator.open(.menu(.companions))
        }
        if let seen = flags["visited"] {
            let ids = seen.split(separator: "+").map(String.init)
            for map in Content.shared.maps where seen == "all" || ids.contains(map.id) { coordinator.session.markVisited(map.id) }
        }
        if flags["weatherwindow"] != nil {
            // Once the map's up, as a player taps the time chip: opened at launch it held the land back,
            // and the minimap stayed the sea's blue behind it (the iOS App Designer, 2026-12-08).
            Task {
                for _ in 0..<240 {
                    try? await Task.sleep(for: .milliseconds(500))
                    guard coordinator.isReady, coordinator.session.playerPosition != nil else { continue }
                    try? await Task.sleep(for: .seconds(2))
                    coordinator.open(.weather)
                    return
                }
            }
        }
        if flags["landmap"] != nil || flags["fullmap"] != nil {
            coordinator.open(flags["landmap"] != nil ? .landMap : .fullMap)
        }
        if flags["worldmap"] != nil {
            #if DEBUG
            // `mapquest=<quest>`: on where that quest is done, as its Show on map opens it.
            if let id = flags["mapquest"], let quest = Content.shared.quest(id) {
                coordinator.session.mapFocus = coordinator.session.questPlace(of: quest)
            }
            #endif
            coordinator.open(.worldMap)
        }
        if flags["travel"] != nil {
            for map in Content.shared.maps where map.fence == true { coordinator.session.markVisited(map.id) }
            // `travel=shard`: a Waystone Shard's choice, the waystones woken (with `done=`); `waystone`, a
            // waystone's, the same waystones and no towns; else a feather's.
            let travel: GameCoordinator.Travel = switch flags["travel"] {
            case "shard": .shard(GameSession.shardID)
            case "waystone": .waystone
            default: .feather(GameSession.featherID)
            }
            coordinator.open(.destinations(travel))
        }
    }
}
