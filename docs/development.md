# Developing Wanderlist

Setup, file layout and how things work inside. For what Wanderlist does, see the [guide](guide.md). Before you change any code, read the rules in [AGENTS.md](../AGENTS.md).

Wanderlist targets **WoW Forever** (interface 16001). It's built on the
[SomethingNeedDoing](https://github.com/elithrar/SomethingNeedDoing) (SND)
microframework, vendored at v0.6.2 in `Wanderlist/Libs/SomethingNeedDoing`.

- [Set up](#set-up)
- [File layout](#file-layout)
- [Saved data](#saved-data)
- [How things work inside](#how-things-work-inside)
- [Zone and subzone data](#zone-and-subzone-data)
- [Tests](#tests)
- [Releases](#releases)
- [Not done yet](#not-done-yet)

## Set up

Double-click **`Update Wanderlist.cmd`**: it links the addon into the game, brings
it up to date for the current WoW Forever build and runs the tests (see
[MAINTAINING.md](../MAINTAINING.md)). After that, `/reload` after each edit.

To only link the folder:

```powershell
powershell -ExecutionPolicy Bypass -File tools\link-addon.ps1
# or, for a non-default install location:
powershell -ExecutionPolicy Bypass -File tools\link-addon.ps1 -WowPath 'D:\Games\World of Warcraft'
```

Or copy the `Wanderlist` folder into `World of Warcraft\_forever_\Interface\AddOns\`.

Formerly called Errands. Running `Update Wanderlist.cmd` (or `tools\link-addon.ps1`)
with the game closed moves your saved tasks and settings over.

## File layout

```
Wanderlist/
  Wanderlist.toc
  Bindings.xml         The keys offered in Key Bindings > Wanderlist
  Core/Places.lua      A task's locations (plain Lua, unit tested)
  Core/Items.lua       What a shopping task's text says to buy (plain Lua, unit tested)
  Core/Due.lua         Due dates and repeats (plain Lua, unit tested)
  Core/TaskStore.lua   Task data, validation, WanderlistDB (plain Lua, unit tested)
  Core/Farm.lua        Where to farm an item: learning, ranking, typed goals (plain Lua, unit tested)
  Core/Services.lua    Places found in many towns, such as banks (plain Lua, unit tested)
  Core/Vendors.lua     The vendors you've opened and what they sell (plain Lua, unit tested)
  Core/Match.lua       "Is this task here?" rules (plain Lua, unit tested)
  Core/Search.lua      Type-to-search over places and tasks (plain Lua, unit tested)
  Core/Groups.lua      Task list sections per zone (plain Lua, unit tested)
  Core/Views.lua       Kinds of task, what you can do here, resets (plain Lua, unit tested)
  Core/Pins.lua        Map icons per place, and the minimap's math (plain Lua, unit tested)
  Core/Changelog.lua   Which release notes to show after an update (plain Lua, unit tested)
  Core/Share.lua       Tasks as text, and back (plain Lua, unit tested)
  Data/Areas.lua       Every zone and its subzones, dungeon and raid (generated, don't edit)
  Data/Services.lua    Where the banks and auction houses are (kept by hand)
  Data/Farming.lua     Good zones for each ore and herb (kept by hand)
  Data/Changelog.lua   CHANGELOG.md for the game (generated, don't edit)
  App.lua              SND app, settings, skins, task commands
  Locator.lua          Reads the player's location and the maps (all C_Map calls)
  Tracker.lua          Location events -> popup
  Quests.lua           Quests as tasks (all C_QuestLog calls), and the quest log's button and menu
  Schedule.lua         Midnight, the daily and weekly resets, the login reminder (all C_DateAndTime calls)
  Shopping.lua         Items in task boxes, and counting your bags (all C_Item calls)
  Farming.lua          Farming spots: learns from loot, reads GatherMate2 (all its calls)
  Vendors.lua          Remembers the vendors you open (all merchant calls)
  Recipes.lua          Tracked recipes' missing reagents (all C_TradeSkillUI calls)
  Waypoints.lua        Set waypoint: WaypointUI and TomTom (all their calls)
  UI/Native.lua        The game's art for the Forever skin: frame, plates, tabs, controls
  UI/Kit.lua           Shared window/button/text/scroll helpers
  UI/Controls.lua      Shared tabs, side-list rows, dropdowns and sliders
  UI/TaskRow.lua       A task's row, in the list and the popup
  UI/TaskCard.lua      The card a click on a task slides out, beside either window
  UI/ListWindow.lua    Task list window: its parts, rows, menus and form
  UI/ListLayouts.lua   The window's layouts, and which tasks each shows
  UI/ListSearch.lua    Searching the list
  UI/Popup.lua         Arrival popup
  UI/PlacePicker.lua   Location search: the dialog and the Location dropdown
  OpenMap.lua          OpenMap's stitched world map (all OpenMapAPI calls)
  UI/QuickAdd.lua      The box Alt-clicking a map opens
  UI/Confirm.lua       "Delete this task?" confirmation box
  UI/QuestPicker.lua   "Add from quest log" checklist
  UI/WaypointPicker.lua "Set waypoint...": pick a zone task's waypoint on the map
  UI/MapPins.lua       Markers on the world map and minimap, and Alt-click to add
  UI/WhatsNew.lua      Release notes after an update, and the chat line linking to them
  UI/ShareText.lua     The Export and Import windows
  UI/Gallery.lua       Every button style, for checking the look (/wl buttons)
  UI/SettingsWindow.lua   The Settings window: its categories, rows and layouts
  UI/SettingsProfiles.lua Its Profiles page
  Options.lua          What's in Settings: each category's rows, names and hints
  Slash.lua            /wanderlist
  Launcher.lua         Minimap button, addon-menu entry and LibDataBroker feed
  Media/               Icons (Icon.tga: addon list and menu; Minimap.tga: round;
                       MapPin.tga: map marker; Circle/Pill.tga: switch parts;
                       Grain.tga, Glint.tga: the frosted skins' grain and glint;
                       both from tools/make-map-pin.py)
  Libs/SomethingNeedDoing/   Vendored framework (don't edit; replace to upgrade)
Update Wanderlist.cmd  One-click link + patch update + tests
CHANGELOG.md           Release notes, every release, newest first
README.md              The GitHub front page, for players
docs/guide.md          How everything works, for players
docs/development.md    This page
docs/curseforge.md     The CurseForge project description
docs/curseforge-images/  The CurseForge gallery cards, and the page they're made from
docs/logo*.svg|png     The logo: logo = icon on its green square, logo-mark = the mark alone
.pkgmeta               What goes into the release zip
.github/workflows/     Tests on every push; releases on version tags
tests/run.lua          Unit tests for Core/
tests/smoke.lua        Boots the whole addon on SND's offline WoW fixture
tests/skins.lua        Checks that changing the skin leaves nothing of the last one behind
tests/layout.lua       Checks that nothing overlaps or leaves its window, and outlines fit
tests/package.lua      Checks that every file and picture is in the download
tests/draw.lua         Draws windows as a web page, to look at without the game
tests/windows.lua      Every window and state, for the skin, layout and package tests and the drawings
tests/measured.lua     Real letter widths and word wrapping, for the layout test and the drawings
tests/client.lua       The game client's objects, for all but the unit tests
.claude/skills/verify/ How to check a change, for AI agents, and the script that runs every check
tools/test.py          Runs the tests without a Lua install (via lupa)
tools/make-map-pin.py  Draws Media/MapPin.tga (from docs/logo-mark.png), Circle, Pill, Shade, Grain and Glint.tga (needs Pillow)
tools/make-cards.py    Makes the cards in docs/curseforge-images (needs Pillow, numpy and Chrome)
tools/make-focus-outlines.py  Draws Media/Focus*.tga, the outlines on what has the keyboard
tools/make-tab-icons.py  Draws Media/Tab*.tga, the icons for views of the list and for Settings
tools/build-areas.py   Regenerates Data/Areas.lua from the game's tables
tools/build-changelog.py  Regenerates Data/Changelog.lua from CHANGELOG.md
tools/update-for-patch.py  One command after a game patch (see MAINTAINING.md)
tools/link-addon.ps1   Links the addon into the game for development
```

`Core/` never calls WoW or SND. Supporting another game version later should
mean replacing `Locator.lua` and the UI layer, not the task model or matching.

## Saved data

All of it is account-wide.

- `WanderlistDB`: tasks. Each task belongs to one character (`Name-Realm`) or to all of them.
- `WanderlistSettings`: SND settings profiles (skin, fonts, popup options, window positions).
- `WanderlistLoot`: which zones you've looted materials in, for farming spots.
- `WanderlistVendors`: the vendors you've opened, where they stand and what they sell.
- `WanderlistLastVersion`: the version that ran last, for the notes after an update.

## How things work inside

### The popup

The rules live in `Wanderlist/Tracker.lua` (when to check and announce) and
`Wanderlist/Core/Match.lua` (what counts as "here"). When you change them, update
[When the popup appears](guide.md#when-the-popup-appears) in the guide.

Until they're dragged, the popup opens with its center at 66% across and 70% up the
screen, and the list at 66% across, mid-height.

### Places

- Zones are stored by map ID, and dungeons and raids by instance ID, so they work in any game language.
- Subzones are stored by name, which comes from the client in the player's language.
- Spots are checked once a second, only while you're on a map with a spot task. Tasks for any bank, auction house or vendor count as spots here.
- Banks, auction houses and the built-in reagent vendors are kept by hand in `Data/Services.lua`. Vendors you open are learned by `Vendors.lua`.

### Maps

- **OpenMap:** its stitched world map goes through its own API (`OpenMap.lua`). Markers show for every zone in and near the view, not only the one OpenMap's map sits on, above OpenMap's art. They're picked again as you pan and zoom rather than once the view stops. Alt-click adds a task for the zone under the cursor.
- **Square minimaps:** Wanderlist reads the shape from `GetMinimapShape`, the convention minimap addons follow.
- **Alt-clicking the minimap:** while Alt is held over it, the click layer rises a frame strata above it, over any frames a minimap addon (EllesmereUI, say) lays on top. If the minimap still gets the click, Wanderlist adds the task from it anyway, and `/wl mapdebug` says so.
- **WaypointUI and TomTom:** these calls live in `Waypoints.lua`. WaypointUI keeps the game's map pin in step.

### Farming spots

The built-in list is `Data/Farming.lua`. A new goal gets zones by itself only from your
loot, GatherMate2, and built-in zones marked as checked.

### Sharing

A checksum catches text that was cut off, and every field is checked before it's added
(`Core/Share.lua`).

### Release notes in the game

They're `CHANGELOG.md`, built into `Data/Changelog.lua` by `tools/build-changelog.py`.

### Skins

Every surface registers with SND (`ui:Style`, `Kit.Font`, `ui:Color`), so switching skins,
font or text size repaints the windows live.

- **To add a skin,** add a theme to `ns.THEMES` in `Wanderlist/App.lua` and its ID to the `theme` setting's values. Every skin but Forever draws like Minimal, in its own colors (`Kit.Look()`).
- **Forever** is made after the game's character and options windows. Groups are named on the character window's plates, zones on its quieter stripes. A piece of art the client doesn't have is left out, down to SND's Forever preset.
- **Only SND's untouched Forever preset gets the game artwork.** Recoloring or relabeling a copy makes it a flat theme, so Wanderlist changes that preset's colors in place. Its label (SND's "WoW Forever") is changed only in the Skin list (`Options.lua`), which puts Forever first and the rest from A to Z.
- **Minimal** uses SND's Modern palette.
- **Frost, Mist and Sea glass** are drawn, because addons can't blur what's behind a window: a fine grain, a sheen and lit or shaded inner edges, over glass opaque enough to soften the world behind. Frost has a bevel and a glint from the corner, Mist a lit top edge, and Sea glass a bevel and a glint.
- **Buttons made with `primary = true`** (Add) are filled with the accent (Kit's `PRIMARY`), except in Forever.
- **Disabled buttons** stay readable (Kit's `DISABLED_STYLES`): quieter text at nearly full strength while the box, border or fill fades, not the whole button faded out.
- **Windows** go through `Kit.Dialog` (not `ui:Style(frame, 'dialog')`), so the frosted skins can draw on them.

## Zone and subzone data

The game API can name an area but can't list a zone's subzones, so
`Data/Areas.lua` is generated from the client's own tables (AreaTable,
WMOAreaTable for city districts, UiMap, UiMapAssignment, and
GroupFinderActivity and Map for dungeons and raids) as exported by
[wago.tools](https://wago.tools) for WoW Forever (product `wowf`). After a game
patch, `python tools/update-for-patch.py` regenerates it along with everything
else (see [MAINTAINING.md](../MAINTAINING.md)). To regenerate only the data:

```sh
python tools/build-areas.py                 # latest WoW Forever build
python tools/build-areas.py --build 1.60.1.71542
```

Building interiors such as inns usually aren't tied to a zone in those tables,
so they aren't searchable. Pin them while standing there (Subzone, or This spot).

## Tests

```sh
sh .claude/skills/verify/checks.sh  # every check, about 10 seconds, with Lua 5.1 installed
python tools/test.py                # otherwise (pip install lupa)
```

The smoke test catches load errors and broken wiring. The skin test opens every
window in every skin and after every change from one skin to another, and the two
must match (about 20 seconds on its own; `lua tests/skins.lua gallery` does one). The
layout test checks that nothing overlaps or leaves its window, at three text sizes and
each window's narrowest and widest. The package test checks that every file and picture
is in git, so it's in the download: `git add` new files first.

GitHub runs them all on every pull request, and again before a release is built. None
can show the game's own art, its fonts or real map data. Those need the game.

## Releases

See [MAINTAINING.md](../MAINTAINING.md#releasing-a-version).

## Not done yet

- No drag-to-reorder.
- Subzone pins match by name, so they don't carry over if you change the game's language.
- City district names in search are English only (other languages would need locale exports from wago.tools).
