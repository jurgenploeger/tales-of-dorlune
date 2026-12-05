---
name: game-ui
description: How Tales of Dorlune's interface looks and how to change it (every window, tab strip, list row, button, speech window, HUD panel, toast and the title and loading screens), the rules it keeps, where each piece lives in the code and in Figma, how to find references, and the review every UI change passes. Use it whenever someone asks to redesign, restyle, tidy, fix or "make better" any screen or modal (the menu windows and their tabs, the Bag, Character, Companions, Quests, Settings, a shop, the smith, the bank, the dye window, NPC conversations, chat, the world map, battle buttons, the title screen), when a window "looks off", is cramped or empty, clips, truncates, or doesn't fit a phone on its side, and whenever TalesOfDorlune/UI or Style.swift is edited, even if the word "UI" is never said.
---

# Game UI

Tales of Dorlune keeps **Fairyland Online's 2007 MMO look on purpose**: glossy light-blue bevels, deep-blue
glass windows, tan plates, gold headings, cream text and orange close buttons, done crisply. It isn't an iOS
app with a game inside, and it isn't a modern flat mobile game. A change is good when it reads as the same
game, only clearer.

## Sources of truth

Read these before changing anything. When they disagree, the code is what ships; fix the other.

1. **The code.** `TalesOfDorlune/UI/Style.swift` (`HUDStyle`: every colour, the window, the frame, the
   plates, fonts; `gameWindow()`, `WindowTitle`, `OrangeCloseButton`, `PixelButtonStyle`,
   `PixelSwitchStyle`, `FLIconButton`, `StatBar`, `GlossyBar`, `EmptyNote`, `FitOrScroll`, `Reveal`,
   `popIn()`, `menuWindowMargins()`), `MenuView.swift` (`PageTabs`, `SectionTitle`, `HowItWorks`),
   `NPCDialogView.swift` (the speech window), `TitleView.swift`, `BrandSky.swift` (`Brand`: the title and
   loading sky), `WorldHUD.swift` (`HUDMargins`), `GameIcon.swift` (`IconImage`).
2. **The brand guidelines in Figma**, file `521ECWenGbx2IP3rLgtIWo`, page **07 Game UI** (`132:353`): the
   components at 2x (`UI / Window` 156:48, `UI / Close button` 156:5, `UI / Pixel button` 156:16, `UI /
   Icon button` 156:9, `UI / Plate` 156:18, `UI / Bar` 156:42, `UI / Switch` 156:47), the window rules
   (156:264) and Keep / Avoid / Words (156:331). Its colours are variables named after the Swift ones
   (CLAUDE.md, Brand guidelines). Change Figma and `HUDStyle` together.
3. **What the user has asked for in playtesting** (below, and in the code's comments: grep the file for
   `playtesting`). Those are decisions, not suggestions: don't undo one without asking.

## The rules

From the Figma page, the code and playtesting. Every change keeps all of them.

**One window for everything.** Menus, shops, dialogue, the world map, cards over cards: the same deep-blue
glass (`HUDStyle.glass`) in the same glossy light-blue bevel (`HUDStyle.frame`), `windowRadius` 22
continuous corners (at 10 "everything felt too sharp", 2026-10-26), a soft shadow under it. Build every
modal with `.gameWindow()`, never a background of its own.

**Every window's content stands `HUDStyle.windowInset` (16) in from its sides**, in line with its title (the user, 2026-11-16): never 12, 14, 20 or 22 of its own; cards inside it keep their own smaller padding.

**Every window has a title bar** (`WindowBar`, since 0.9.74; the user, 2026-11-10: "We can have the title
bars with the tabs"): the frame's own bevel along the window's top, out to the frame, as Figma's `UI /
Window` has it. On it, the window's name in dark ink (`HUDStyle.barText`, white in Dark Mode; white on the light bar was
1.1 : 1, 2026-11-11) with a pale 1-point highlight (`WindowTitle`), on the bevel's light half only
(`HUDStyle.barGradient`: ending in its dark it merged with the glass under it), or its pages'
tabs (`PageTabs`). Put the title or tabs first in the window's `VStack(spacing: 0)`, flush to its top, with
no padding round them, or the bar stops short. The world map too, its atlas under the bar (0.9.76; the
user: "update the map with the new modal header"); `bar: false` (gold, no bar) is for a title laid
over a picture, which nothing now is.

**The close button is always orange and always over the top-right corner** (`windowCloseButton`, or a
`WindowTitle` with `onClose`), hanging 9 pt past it (2026-10-25: "Put all the close buttons overlayed top
right of the modals"). Keep `OrangeCloseButton.room` clear along the top. Orange means closing, losses and
warnings, nothing else.

**Contrast.** Text at least 4.5 : 1 against what's behind it, 3 : 1 for large bold text (14 pt bold and
up: titles), WCAG 1.4.3; a 1-point shadow doesn't count toward it. Measure it (relative luminance) for
any text on a gradient at the gradient's worst point, and in both looks. Neighbouring surfaces (a bar
and the glass under it) at least 3 : 1 apart, or a line between them, or they merge.

**Cream & Gold (since 0.9.306, the user, 2026-12-05).** The windows' "glass" is now warm cream paper
(`HUDStyle.glass`, deep cocoa in Dark Mode) in a quilted honey frame (`HoneyFrame`), under a chocolate title
bar edged in gold (`WindowBar`, cream lettering, a ✦ `Sparkle`); cards, slots, fields and dropdowns white
to cream in a honey line (`GlassCard`, `HUDStyle.cardTop`/`cardFoot`/`paperLine`); main buttons glossy sky
blue (`PixelButtonStyle` gold tint), risky ones rose pink (`danger`), badges pink; titles in Dorlune Title
(Fredoka, `tools/title_font.py`). Text colours for windows are `HUDStyle.text`, `textDim`, `textGold`,
`textGreen`, `textOrange` (`PaperInk`): dark on the paper, the old light ones off it and in Dark Mode,
following the environment's `onPaper` (`gameWindow`, `paperPanel` set it; `offPaper()` on anything dark
set on the paper). Never `foregroundStyle(HUDStyle.cream)` in a window: it vanishes on the paper. A colour
passed along as a `Color` goes through `PaperInk.matching`. The rules below that name blue glass, cream
text and gold headings read as the paper's equivalents. The HUD's own pieces (portrait ring, plate, pills,
joystick, minimap) wait for ChatGPT's kit (docs/ai-sprite-test/hud-b).

**Colour on glass.** Text cream (`HUDStyle.cream`); headings and the tab you're on gold (`gold`); minor text
`dim`; good news and bonuses `green`; dark ink (`ink`) only on light buttons, plates and the gold tab. The
brand's sky, its gold and midnight, and Luckiest Guy belong to the title and loading screens, **never inside
a game window**.

**Type.** Three faces (the user, 2026-11-20: Allo "throughout the app", the heavy rounded face "for
headlines and titles only"):
- `HUDStyle.title`, SF Pro Rounded Heavy: a window's title, section titles, tabs, a card's or hero's name
  as its heading, banners ("Victory!", "LEVEL UP!"), level badges, the map's names and compass.
- `HUDStyle.font`, Allo Dorlune Bold (weight 760): every other label (a row's name, buttons, prices,
  rewards, chips, a quiet note by a control).
- `HUDStyle.body`, Allo Dorlune Body (weight 620): what you read through (speech, chat, stories,
  descriptions, explanations).
10 to 17 pt in windows (18 for a window's title, up to 18 for a primary button). Numbers that tick:
`.monospacedDigit()` (Allo has tabular figures); `HUDStyle.mono` only for numbers on their own. Nothing
under 10 pt; body text 11 to 13.

**Buttons are glossy and bevelled, never flat.** `PixelButtonStyle` (a capsule with a shine, a dark rim and
a hard 3 pt shadow that presses down, and the tap sound), `primary: true` for a screen's main choice,
`compact` in tight rows; gold tint for the action that moves you on. `FLIconButton` for square icon
buttons. No borderless or outline-only buttons.

**Icons.** Pixel icons (`IconImage`, art/sprites/ui_*.png, tools/ui_icon_art.py) from 18 pt up; Iconaut's
vector glyphs below that.

**Tabs** (`PageTabs`): a window's pages' names and nothing else, in full, never truncated; the row scrolls
sideways when they don't fit (2026-10-26: "The tabs don't need icons and shouldn't get truncated. If it
doesn't fit, there should just be a horizontal scroll"), faded out at an edge with more past it, the right
at first and the left too once scrolled (`SideScroll`, 2026-11-11), with no scrollbar, and a small
glossy chevron button standing in the fade on each side with tabs hidden past it, only there; tapped, the
nearest hidden tab scrolls into the middle (`SideScroll(step:)`, `PageTabs.hidden`; the user, 2026-11-16, after a
Tabs design: "chevron buttons appear only on the sides with hidden tabs"). Every sideways row in a window (filter
chips, swatches, hairstyles) is a `SideScroll`, never a bare `ScrollView(.horizontal)`. They're folder tabs standing on the title bar:
the one you're on is the window's own glass (`HUDStyle.glassTop`) with its name in gold, joined to the page
under it, its foot flaring out into the bar in corners rounded the other way (`FlaredTab`, the user,
2026-11-11); their top corners concentric with the window's (`TabEdge.radius`: the window's 22 less the
tabs' 10-point inset from its top and side; the user, 2026-11-11); the others have no fill, only their names in the bar's ink on the bar, a faint upright line between two of them (the user,
2026-11-16). The page's top corners are rounded 16 points where its light edge along the bar's foot meets the
window's side (`PageCorner`; the user, 2026-11-16, with a picture of the corner), its line on the bar's own; the
strip starts past the left one, so the first tab, when you're on it, flares straight out of the corner's round
(the user, 2026-11-16: flush with the side, the corner didn't show). The bar shows
through the strip, and through the fade beside a chevron. One with something waiting wears the gold dot. Each of Character, Companions, Friends, Bag, Quests and Settings is
a window of its own, opened from the HUD menu (2026-10-25: "The menu items hero etc should become their
own modal window"), so a window's tabs are its own pages, never the other windows.

**Content sits in groups** (the user, 2026-11-11, on a mock-up's grouped party list: "I like this
grouping of content to make everything more scannable. I want UX improvements like that in all
windows"). A window's content is groups set into the glass, never one flat blue sheet:
- Each group has a `SectionTitle` over it: its name in gold capitals, how many it holds (`detail`:
  "Party · 3/4", "Active · 5"), a faint gold rule running on to the window's edge or to a control.
- A list is one `GroupedRows`: its rows on one plate sunk into the glass (`GlassCard`: darker than
  the glass, shadowed along its top, lit along its foot), split by hairlines, each row laid out with
  `groupRow()`. Split a long list by kind into several groups (a shop's Items, Gear, Materials; your
  Party, then your Friends) rather than one long run.
- A row that's ready gold (`groupRow(gold:)`: a quest to report, a recipe you can forge, a bounty to
  claim); one that's open `lit`. A row that stands alone (a quest as its giver offers it) is a
  `rowCard()`; a panel (a settings section, a stat) a `GlassCard` background. Never a hand-rolled
  `RoundedRectangle().fill(.white.opacity(…))`.
- What a group's title says, its rows don't repeat (no IN PARTY badge in the Party group).
- A long list (friends, quests, the Bag) gets search, sort and filter at its top: `ItemSearchField`
  and `SortMenu` in a row, `FilterChip`s in a `SideScroll` under it (Friends: All, Online, Offline;
  online first, last seen, name, level, first met). A person's row: their sprite in a fixed column 16
  points from the text, their status in a badge at the top right (`FriendStatusBadge`), a tap for
  more in a window over it (`FriendMapWindow`: where they are, on their land's map).
- How many a window holds goes in a count badge after its title (`WindowTitle(badge:)`, the Friends
  window), not again on a section title under it; a window of one group needs no section title.
- A row shows the least that tells it apart; the rest opens in a window of its own over the list,
  with Back on its title bar (a quest: the giver's round face, its number, small, over its name; tapped, `QuestWindow` with
  who asked, how far along, its story and rewards). The user, 2026-11-11: "The quest items show too
  much information."
- A grid of tiles is a group too: on a `GlassCard` plate under its `SectionTitle` (the Skills page:
  Known, To learn with where to learn it, Coming up as `GroupedRows`; Titles: Earned with its bar and
  badges, To earn). `SkillChoices(grouped: true)` on the Character screen only; the Level Up card and a
  companion's skills keep the one grid.
- How it works goes at the end once you know the ropes (`HowItWorks`): a gold link that opens the
  explanation in a small window over the menu (`ExplainWindow`, the user, 2026-11-11: "should open a
  smaller overlayed modal"), never text unrolling in the page; on the page itself only while the window
  is empty and it's all there is to show. Every explanation works this way.
- How many you own goes on the icon as a `CountBadge`, as the Bag shows it. A control that can't be
  used says why, short and quiet beside it (a price you can't pay: "Need 30" in `dim` under the grey
  price, the full sentence for VoiceOver), never just grey; orange only for a real warning ("Only
  for Fighter"): a line on every row turned the shop orange (0.9.74).

**A window over a window hides what's under it** where both would show through each other (the dye window
over a speech window: its close button and Dye gear button showed round it, until 0.9.74). A card over a
menu window is fine: the menu is a backdrop.

**The world map is a map first** (2026-11-11, the user: "a bit messy now", then where each goes): its
canvas clear, no band or blur along its edges; your coordinates at the top left, in a pill like the
gold's (`ArtPill`: a map pin; tools/hud_icon_art.py; the time of day moved to the HUD, right of the gold,
`GameTimePill`, 0.9.265: the user, 2026-11-27), no name over it (the pulsing gold ring on the map says where you are, as map apps do); the compass small at the
top right; the filter dropdown (`filterMenu`) at the bottom left; Where you are, zoom out and zoom in in
a row at the bottom right, in that order; all of it 16 points in from every edge (the bottom row
`ignoresSafeArea()`, or the safe area's inset lifts it). All the map's buttons gold, as the filter is,
40 points, 44 to tap. Nothing that takes a touch floats over the middle of the map.

**Fits a phone held either way.** Every window fits portrait and landscape; the part that scrolls gives way
first (`FitOrScroll`, a `ScrollView` under fixed tabs and title). Menu windows are as big as the HUD's
margins allow (`menuWindowMargins()`: 8 pt from the sides and top). Check both orientations, every time.

**Speech is Fairyland Online's** (`NPCDialogView`): the character stands big in the bottom-right corner, cut
off by the screen's edge, over a window running the screen's width, as wide as a menu window (inside the safe area, `HUDMargins.side` in from it; on a phone on its side it ran into the notch's side, 2026-11-25); the window's content keeps clear of
them (`speakerRoom`). A narrow bubble beside them with a tail was tried and dropped (2026-10-26). Their
name is the window's title.

**Motion.** Every window opens the same way, all through the game (the user, 2026-11-11: "Not all
modals have the same opening animation yet"): it pops in from a touch smaller (`popIn()`, after
`gameWindow()` and its `windowCloseButton`), and is presented with `.transition(.opacity)`, its backdrop
only fading. Never a scale or slide of its own at the call site: with `popIn` it doubled up. A HUD
button or pad (not a window) may grow from where it's anchored. Switching tabs, the pages push across: the new one in from the side its tab is on, the old one out the other (`pageSlide`,
`PageSlide`; the user, 2026-11-16). What a tap opens
under a row unrolls (`.transition(.reveal)` with `Reveal.animation`). Respect Reduce Motion.

**Dark Mode.** Light surfaces (frames, plates, buttons, portraits) are `Color.adaptive(light:dark:)`; the
glass goes deeper; lettering keeps its colours. Check both looks (debug flag `dark` / `light`).

**Labels never break inside themselves.** A row of labels (a quest's rewards, a bounty's pay) is a
`WrapRows`: one that doesn't fit moves whole onto the next row (the user, 2026-11-11: "+1 skill point"
broke onto two lines beside the EXP). Give each the same `frame(height:)` so a row's labels line up.
Progress bars are `GlossyBar.progress` (9) tall.

**Words.** Every visible string goes through `L("…")` and is translated into all ten other languages
(`tools/i18n.py missing <code>`, `merge`). Leave room: German and French run a third longer than English,
Russian too; Chinese, Japanese and Korean shorter but taller. Never fix a width to English text.

**Touch.** Every control at least 34 pt to tap, 44 where there's room (Apple's minimum); the close button's
34 pt tap area is the floor, not the target.

## Making a change

1. **Look at what's there first, as it is today.** Run the Screenshots workflow by hand for the scenes the
   change touches, on your branch (CLAUDE.md *Screenshots and tests*), and read them; never design from
   old shots (2026-11-10: a first mock-up was drawn from shots ten days and two redesigns old, and the user
   had to point it out). Add a scene to `tools/screenshots.txt` when none shows the screen. After the
   change, run the same scenes again and show both. On a Mac session, the Xcode plugin (`/plugin install
   xcode@claude-plugins-official`) builds, renders previews and drives a simulator: use it.
2. **Find references.** Fairyland Online itself first (docs/fairyland-online.md), then games of its kind
   (cosy MMOs and RPGs on iOS). Mobbin (`mobbin:search`) has real apps' screens but few games, and its
   search needs a paid Mobbin plan (on 2026-11-10 the account's was free: every search refused). Name what
   you take from a reference (a tab strip joined to the window, a row's layout), never copy a game's look.
   **The Game UI Database** (gameuidatabase.com, the user's pick, 2026-11-18): about 80,000 screens from
   2,000 games, by screen type. It's behind Cloudflare: curl and WebFetch get a 403, and headless Chromium
   got one page before a "Verify you are human" check. Don't try to get past that: ask the user to pick
   screens there and send them, and point them at the category. The ones that match our windows
   (`index.php?&scrn=<id>`): Rewards and Experience 54, Results Screen 53, Item Get 33, Enemy Health &
   Damage 143, Skill Use 172, Player Vitals 133, All Inventory 100 (Browse 71, Inspect Item 77, All
   Equipping 76), All Buying & Trading 72 (Browse 85, Confirm Purchase 80), Crafting 75, Upgrading 73,
   Change Skin or Accessory 20, Missions and Quests 81, Pinned Mission 155, Waypoints and Markers 163,
   World Map 6, Area Map 91, Minimap 135, Dialogue & Speech 162, Daily and Timed Rewards 124, Calendar 108,
   Challenges & Achievements 82, Friends List & Invite 196, Chat Shortcuts & Emotes 113, Settings Menu 26,
   Mobile Controls 147. The images are their games' makers': for reference only, never in the game.
3. **Propose before rebuilding.** For anything bigger than a spacing or colour fix, show the user a
   mock-up first: the current screen beside the proposal, at the phone's size, both orientations. An HTML
   page in the game's colours rendered with Playwright is quick (`HUDStyle`'s values; SF Pro Rounded isn't
   on Linux, so say the font is a stand-in). Wait for their pick.
4. **Build it from the pieces above.** Change a shared piece (`PageTabs`, `SectionTitle`, the frame) and
   every window follows; don't restyle one window by hand. New piece: put it in Style.swift (or the
   window's file if only it uses it), document it as the others are, and add it to Figma's 07 Game UI.
5. **Swift care.** Nothing compiles a `claude/**` branch by itself; `.github/workflows/testflight.yml`
   builds `main`, and the Screenshots workflow builds a branch when started. Read every changed line for
   what the compiler would catch. The game has a type named `Content` (`Content.shared`): in a
   `ViewModifier` write `func body(content: Self.Content)`, as the others do (0.9.76's first build failed
   on a bare `Content`).
6. **Pass the review below**, then say plainly what wasn't seen running.

## The review

A UI change ships when every line holds, in portrait and landscape, light and dark, in English and the
longest translation (usually German):

- It uses `gameWindow()`, a title bar with `WindowTitle` or `PageTabs` flush at its top, the orange close
  button over the corner, `SectionTitle` over each group, `GroupedRows` + `groupRow()` for lists, `GlassCard` for panels,
  `SideScroll` for sideways rows,
  `PixelButtonStyle` / `FLIconButton` for buttons, `SectionTitle` for sections, `EmptyNote` for nothing.
- Colours only from `HUDStyle`; no brand sky, midnight or Luckiest Guy inside a window.
- Text 10 pt or more, cream on glass, gold headings; dark ink only on light faces.
- Nothing truncated that matters (a name, a tab, a price); long text wraps (`fixedSize(horizontal: false,
  vertical: true)`), lists scroll, tabs scroll sideways.
- The window fits the screen held either way, the close button and tabs clear of the notch and corners.
- Every tap target 34 pt or more, the main one 44.
- An empty window says why and what to do (`EmptyNote`), not a sheet of empty glass.
- Every new string in `L("…")` and in all ten languages; `python3 tools/check_content.py` passes.
- Figma's 07 Game UI matches what changed.
- Seen running: on a Mac or TestFlight, or said plainly that it wasn't.

## Learned

Add what each UI change teaches, dated, with the case and what to do instead.

- 2026-11-10: the screenshots branch's scenes from before the workflow came back (the newest 2026-11-01)
  predate 0.9.72's bigger, cleaner windows and per-window menus: don't use them for how the game looks now.
- 2026-11-10: Figma's `UI / Window` had a bevelled title bar the code had dropped for a gold title on the
  glass; the user chose the bar, with the tabs on it (0.9.74). Figma's page still lacks the folder tabs and
  `rowCard`: add them when the file is next open.
- 2026-11-11: the world map "sometimes crashes when you rotate/zoom in out", with no crash log to
  go on. Hardened what a pinch or twist touches: a framing that isn't finite is refused
  (`clampedFocus`), a cell is never made of NaN (`cell(at:)`, lost piles), marks are unique by id,
  and the blurred edge copies (six more maps a frame) wait while two fingers are down. Ask for the
  crash log (TestFlight → the build → Crashes, or Xcode → Organizer) before guessing again.
- 2026-11-11: 0.9.75's raised cards (white at 9% over the glass) were too faint to group anything; the
  user picked a mock-up's darker sunk plates with hairline rows and gold-ruled section titles, for
  every window (0.9.76). The Screenshots workflow cancels a branch's run when another starts on it
  (`cancel-in-progress`): a tests-only run cancelled a screenshot run. Start one run with both, or
  wait.
- 2026-11-11: 0.9.75's speech window floor (1.6 times the speaker's room) was still about as tall
  as the window already was; 0.9.76 makes it the speaker's full height.
- 2026-11-11: 0.9.74's after-shots: "Need X more gold" in orange under the name showed on nearly every row
  at low gold, doubling the rows; the speech window's new floor was lower than it already was, so it
  didn't grow; Settings' last tab ran hard into the close button's room. Fixed in 0.9.75 (a quiet
  "Need 30" under the price, a taller floor and bigger speaker, `SideScroll`'s fades).
- 2026-11-10: fresh shots (0.9.73) showed a first mock-up's "now" was wrong: Friends and Settings rows
  were already on cards. Six real findings came from the shots instead (rows not alike, a grey price with
  no reason, a window showing under another, empty glass, the speech window a strip, the bar). Shoot first.

## The carved wood (0.9.266)

Since 2026-11-28 the HUD and windows are carved birch (walnut in Dark Mode), ChatGPT's art at game size in
`Assets.xcassets/Wood/` (`tools/hud_game_art.py`), each piece's dark twin the catalog's dark appearance:
`WoodFrame` (the window frame, a nine-slice tiling whole motifs) over `gameWindow`, `HUDStyle.panel` and the speech
window; `WoodButtonFace`/`WoodRoundButtonStyle` for `FLIconButton` and the battle's `RoundCommandButton` (a picture
per icon, `WoodArt.button`, else the plain round with the pixel icon); `OrangeCloseButton` is the carved close button.
The windows' pane stays dark (a warm walnut in both looks, `HUDStyle.glass`), so their cream text keeps its contrast:
the art's own light parchment pane would need dark text throughout. Since 0.9.267 also the title bar,
the open tab, the capsule buttons, the name plaque, the pills and the hero's plate (`WoodThreeSlice`: caps keep their shape by
height, the middle stretches) and the small panels (`WoodPanelFrame`). Since then every piece in `art-variants/hud/bits` and `last` but three:
the scroll bars (the system's), the coach arrow (the coach marks have none) and the gold selected dropdown row (the user
asked for a dark one with white lettering, 2026-11-16), and the banner ribbon (its middle can't stretch cleanly).

Since 0.9.294 (the user, 2026-12-03: "All the buttons in the game that has the HUD style should have the previous
glossy button style") no button is carved: every round button (`FLIconButton`, the title's, the map's, chat's, the
close button in orange) is Style A's `GameRoundTile` with `RoundTilePressStyle`, and every text button
(`PixelButtonStyle`) and the map's filter is the same finish on a capsule (`GlossyCapsule`), in its own tint, dark ink
on it. Frames, bars, tabs, plates, slots, pills and the joystick stay carved wood.

Since 0.9.304 (the user, 2026-12-05, with a Kingdom Rush Origins screenshot: "the round buttons with icon inside
to be like this, like inventory, all skills in battle") `GameRoundTile` is no longer Style A's glossy round: a thick
rim lit from the top with a glint (dark iron at first; the HUD's lighter brown and thinner, `RoundTile.rim` 0.085, the same day), a light band round a sunk disc in the tint, the picture big on
the disc (`RoundTile.inner` 0.66) and cut to it. Every round button follows. Skills in battle have no name under
them any more (holding one still shows its card); the other commands keep theirs.


The Skills page (the user, 2026-12-05, with Kingdom Rush Origins' hero skills: "In the skills tab, I want to have
bars like this"): each tile has its level as a column of ten sockets over it (`SkillGauge(upright: true)`), filling
from the foot in gold with a subtle glow (the user's second pick, after Kingdom Rush's trained levels; a rank's colour past mastery), dark till reached; a skill still
to learn shows them empty. Upright, five sockets of two levels each, half-lit at an odd level (the user, 2026-12-05:
"max 5 bars per skill"); on its side, ten. Only the grouped Skills page; the Level Up card and a companion's skills keep the plain grid.

Battle's row (the user, 2026-12-05): every button the HUD's size (`RoundTile.size`, as Chat, the Bag and More), never
shrunk; skills that don't fit scroll sideways between More and the commands in a `SideScroll` with the tabs' fade and
chevrons (`SkillRow.strip`), instead of going behind More.
