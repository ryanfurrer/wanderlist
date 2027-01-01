# Wanderlist

A World of Warcraft addon: a to-do list where tasks can be pinned to places.
When you arrive at a task's place, a popup lists what you wanted to do there.

Targets **WoW Forever** (interface 16001). Built on the
[SomethingNeedDoing](https://github.com/elithrar/SomethingNeedDoing) (SND)
microframework, vendored at v0.6.2 in `Wanderlist/Libs/SomethingNeedDoing`.

Formerly called Errands. Running `Update Wanderlist.cmd` (or `tools\link-addon.ps1`)
with the game closed moves your saved tasks and settings over.

## Install for development

Double-click **`Update Wanderlist.cmd`**: it links the addon into the game, brings
it up to date for the current WoW Forever build and runs the tests (see
[MAINTAINING.md](MAINTAINING.md)). After that, `/reload` after each edit.

To only link the folder:

```powershell
powershell -ExecutionPolicy Bypass -File tools\link-addon.ps1
# or, for a non-default install location:
powershell -ExecutionPolicy Bypass -File tools\link-addon.ps1 -WowPath 'D:\Games\World of Warcraft'
```

Or copy the `Wanderlist` folder into `World of Warcraft\_forever_\Interface\AddOns\`.

## Using it

| Command | What it does |
| --- | --- |
| `/wanderlist` | Show or hide the task list |
| `/wanderlist add <task>` | Add a task |
| `/wanderlist here` | Show or hide the popup for where you are |
| `/wanderlist here <task>` | Add a task pinned to where you are |
| `/wanderlist quests` | Add quests from your quest log |
| `/wanderlist reagents` | Add what your tracked recipes still need |
| `/wanderlist export` | Export your open tasks to share |
| `/wanderlist import` | Add tasks someone exported |
| `/wanderlist new` | See what changed in this version |
| `/wanderlist options` | Open settings |
| `/wanderlist debug` | Show character details (for bug reports) |

`/wl` works as a shortcut for `/wanderlist` (unless another addon already uses it).

You can also click the **minimap button** (left-click: list, Shift-click: the
popup for where you are, right-click: settings; drag it around the minimap;
hide it in settings) or the Wanderlist entry in the minimap's addon menu, where
the client has one. **Key Bindings > Wanderlist** has keys for the list,
the popup, and **Add a task here** (the popup with the cursor in its box,
ready to type). Settings > Task list > **Set keys...** opens it there.

**Click a task**, in the list or the popup, and a card slides out from the
window's side: where, when, what's in your bags, and a button to set a waypoint.
Click a place or the date to change it, or **More** for everything else. The list
itself doesn't move. Click the task again, press Escape or use the card's x to
close it; clicking another task swaps it. The card goes on whichever side of the
window has room. Right-click a task to go straight to its full menu. The popup's
menu leaves out **Select**, which is for the list, and **Edit text** there opens
the list to edit it.

**Add a task** at the popup's bottom turns into a box: type a task and press
Enter to add it for where you are (pinned to what Settings > Adding tasks >
**Shift+Enter pins to** says, the zone by default).

The list opens when you log in (or reload); turn off **Open the list at
login** (Settings > Task list) to keep it closed until you open it. Escape
doesn't close the list unless you turn on **Escape closes the list**
(Settings > Task list), so it stays put while you do other things. The popup works
the same way, with **Escape closes the popup** (Settings > Arrival popup); its X and
**Dismiss** always close it.

With **Titan Panel**, **ChocolateBar** or another LibDataBroker display,
Wanderlist offers a feed ("3 here, 12 open") with the same clicks as the
minimap button.

### On the map

A Wanderlist marker (the mark on a green disc with a gold rim, like the game's
quest markers) shows places with open tasks (Settings > Maps):

- **World map, on a continent:** one per zone with tasks (Stormwind City gets its own).
- **World map, on a zone:** one per subzone with tasks, at its middle, and one
  per spot. The game only says where a subzone is once you've explored it, so
  unexplored subzones have no marker yet. Tasks for a whole zone have no point
  of their own, so they show on the continent, not on the zone itself.
- **Minimap:** the same as the zone map, for the zone you're in.
- **A quest's turn-in:** the game already shows its own icon there, so instead
  of covering it, Wanderlist adds a small badge on that icon's corner. The
  mouse goes through the badge to the game's icon.

Point at one to see its tasks (it glows like a quest marker); click it to open
the list at that zone's section (opened if it was collapsed, and lit up for a
moment).

With **OpenMap**'s stitched world map, markers show for every zone in and
near the view (not only the one OpenMap's map sits on), above OpenMap's art,
and they're picked again as you pan and zoom rather than once the view stops.
A zone that fills a good part of the view shows its subzones and spots
(tasks for the whole zone, or a subzone not explored yet, stay on a marker at
its middle); smaller, one marker at its middle. Alt-click adds a task for the zone under
the cursor. This uses OpenMap's own API
(`OpenMap.lua`).

**Alt-click** the world map or the minimap to add a task there. A small box
opens at the click with the place filled in: the subzone there (if you've
explored it), else that spot (at your spot radius). On a continent, it's the
zone. **Change** picks another place. Plain clicks still do what they always do.
Square minimaps (from minimap addons) work too: Wanderlist reads the shape from
`GetMinimapShape`, the convention those addons follow. While Alt is held over
the minimap, the click layer rises a frame strata above it, over any frames a
minimap addon (EllesmereUI, say) lays on top; if the minimap still gets the
click, Wanderlist adds the task from it anyway and `/wl mapdebug` says so.

### Quests

- **Add from quest log...**: in the list's **...** menu (or `/wl quests`), it opens a checklist of your quests, all ticked except those
  already on the list. In the game's quest log, right-click a quest, or use the
  **Add to Wanderlist** button on its page.
- **Add quests when I accept them** (Settings > Adding tasks, off by default)
  does it for you.

A quest becomes a task named after it, for this character, in its zone (the
quest log heading it sits under, when that's a zone; else no location). Then
it follows the quest:

- Objectives done: the task moves to where you turn the quest in, if the map
  marks it (a spot labeled "Turn in"). Once moved, it stays where you put it.
- Turned in: ticked off. Abandoned: deleted.
- Duplicated: every copy follows the quest. When the objectives are done, one
  open copy moves to the turn-in and the other open ones are ticked off.
- Turned in or abandoned while Wanderlist wasn't running: caught up on login
  (ticked if the game says it's completed, else deleted).

On the list, quest tasks have the quest log's yellow **!**. Click one to open
it, then **Show in quest log** (also in its menu) to open the
quest log at that quest. Not in combat: it asks you to try again after combat.

In the list, type a task and press Enter. As you type, the box opens into a
small form: **Where**, **When**, and for an item, what's in your bags, with
**Cancel** and **Add**. It closes again once the task is added. The Where field is a
combobox:

- **Type in it to search** every zone, subzone, dungeon and raid in the game, from anywhere
  ("gold" finds Goldshire, "menethil" finds Menethil Harbor and Menethil Keep).
- **Click it or press Down** for the quick choices: **where you are** (zone,
  subzone, or this exact spot), **Any bank**, **Any auction house**, **Any
  reagent vendor**, and your **map pin** (the waypoint
  placed by Ctrl-clicking the world map, as an exact spot anywhere).

The form works from the keyboard like one on the web:

| Key | Task box | Where field | When, Cancel and Add | Keep location |
| --- | --- | --- | --- | --- |
| Tab / Shift+Tab | Next / previous (wraps around) | Next / previous; keeps the highlighted match if you typed or arrowed | Next / previous | Next / previous |
| Up / Down | | Open the list, then move through it | | |
| Enter | Add the task | Pick the highlighted match (list open), or add the task (list closed) | Press it | Add the task |
| Space | | | Press it | Turn on or off |
| Escape | Drop the task (cancels an edit) | Close the list and put back the previous choice; again to go back to the task | Stop typing | Stop typing |

Tab skips whatever isn't showing. The focused field has an accent outline. While any of them has focus, your
movement and keybinds are paused, as in chat; Escape gives them back. Adding a
task puts you back in the task box for the next one.

After you add a task the Where field clears, unless **Keep location** (it shows
once you've picked one) is switched on: then it stays filled in (even after closing the list)
for jotting down several errands for the same place. **Shift+Enter** ignores
it and pins the task to where you are (**Shift+Enter pins to** in Settings > Adding tasks sets how exactly).

The list has a **section per zone**, plus "No location" at the bottom. The zone
you're in comes first and says "You are here", then **Anywhere** (tasks for any
bank, auction house or vendor, listed once), and the rest are A to Z. Click a
section's header to collapse or expand it (remembered across sessions); adding
a task to a collapsed section opens it. The **+** button on the right of a
header starts a new task in that zone: it fills in the location and puts the
cursor in the task box (on "No location" it clears the location). **Done** has none. Rows only name the subzone or spot,
since the section names the zone.

Right-click a task to set or change its location (same choices), remove it,
share the task across characters, edit it, copy it or delete it. Tasks for where you are now sort first in their section.

**Several locations**: for something you can do in more than one place (a
reagent vendor, say), pick **Add another place to this task...** from its menu. The
task shows in the section of every zone it has a location in ("+1 place"; click
the task to see which), has a map marker at each, and pops up at any of them. It's still
one task: tick it once and it's done everywhere. With several, **Change
location**, **Remove location** and **Set waypoint** ask which one. Setting the
location of selected tasks replaces all the locations they had.

**Copy as a separate task...** makes a separate copy, for work that needs doing in each place,
and asks where the copy belongs (Escape leaves it where the original is).

Every task with a location has **Set waypoint** in its menu. For a quest
still in your log, the game tracks the quest, so it points you to the
objectives and then the turn-in. For a spot, it places the game's map pin
there and tracks it. A zone or subzone has no one place to go, so the first
time it's **Set waypoint...**: the world map opens at the task's zone, and
chat and a banner on the map ask you to Ctrl-click where you want to go
(Cancel, or closing the map, stops). That point is saved with the task, which
keeps its zone or subzone; after that, **Set waypoint** goes straight there,
and **Change waypoint...** and **Remove waypoint** sit beside it. Changing the
task's location forgets its waypoint. For any bank, auction house or vendor, it's the nearest one on
your continent that your faction can use. WoW Forever shows the game's waypoint only on
the world map and minimap, with no marker on screen. With **WaypointUI**
installed, WaypointUI shows the way on screen instead, named after the task
(it keeps the map pin in step); with **TomTom**, its arrow points there too. These calls live in `Waypoints.lua`.

### After an update

The first time you log in after Wanderlist updates, a line in chat says so,
with a **See what's new** link, and a window lists what changed since the
version you had (every release you skipped). Turn off **Show what's new after
an update**, in that window, to get only the chat line. A new install
shows nothing. `/wl new` or **What's new** at the bottom of Settings opens it any time.
The notes are `CHANGELOG.md`, built into `Data/Changelog.lua` by
`tools/build-changelog.py`.

**Finding a task**: click the magnifying glass at the top of the list. The task box
becomes a search box: type any part of a task's text, its place or its item, and
the matches replace the list, finished ones last. Capitals and accents don't matter,
and the words can be in any order. It starts from every task; the filters, tabs or
pages narrow it. **Close**, Escape or the magnifying glass goes back to the list as
it was, with anything you were typing.

**Selecting several tasks**: click **Select** above the tasks (it then reads
**Cancel**), Ctrl-click or Shift-click a task, or choose **Select** in a task's
menu. Then click tasks (or their boxes) to pick them, Shift-click to pick
everything between, tick a section's box for all of it, or **Select all** for
every task shown (again for none); it shows how many are picked. What you can do
with them is right above: **Mark done** (or **Not done** when they all are),
**Location...**, **Share...** and **Delete**. Right-click any task for the same
choices. **Mark done**, **Delete**, **Cancel** or closing the list stops selecting.

**Undo**: after you tick or delete tasks in the list, **Undo** shows above them
for a few seconds (8 for ticks, 20 for deleting). Closing the list ends it. The
popup has no Undo, so deleting a task there asks first.

**Shopping tasks**: while typing a task, Shift-click an item (in the Auction
House, a recipe, your bags or chat) or drop one on the box. An empty box becomes
"Buy 1 Silk Cloth" with the 1 selected, so you can type how many. The task shows
"12 / 20" and ticks itself off when your bags go up to that many.
The bank doesn't count, and if you already have enough when you add it, it
waits until you get more. The number in the text is the count: edit the text to
change it, and take the item's name out to make it an ordinary task.

**Vendors**: Wanderlist remembers each vendor you open: where it stands and
what it sells. **Any reagent vendor** is a built-in list of the
vendors who sell spell reagents, plus any others you've opened. For a task about an item, **Any vendor that sells it** is in the
location list too, and **Where to buy it** in its menu turns that and **Any
auction house** on or off. A vendor counts from the first time you open it, so
the more you shop, the more it knows. It's shared by your characters and never
leaves your computer.

**Done tasks** go to a **Done** group at the end of the list, folded until you
click it. While it's open, **Delete 3 done** clears them; repeating tasks stay, as
they come back at their reset.

**When**: the When line (on a new task or a task's card), or the menu for one or
several tasks, can give a due date or make it repeat; not both.

- **Due dates** are days on your own computer's calendar. Within a section,
  after tasks for where you are, dated tasks come first, soonest first. What's due today or
  overdue is in the accent color. Logging in puts one line in chat: "Due today:
  2 tasks. Overdue: 1 task."
- **Every day** and **Every week** tasks come back unticked at the game's daily
  or weekly reset, whether or not you're playing then. **Delete done**
  leaves them alone. A quest's task can't repeat: it follows its quest.

**Farming goals**: type "Gather 40 Copper Ore" (or farm, mine, collect or
pick, then a number and the name; "copper" will do for Copper Ore) for any ore or herb Wanderlist knows, or any
material you've looted; for anything else, Shift-click the item as above. It
counts your bags and ticks itself off like a shopping task. **Farming spots**
in its menu lists up to five zones to try; tick the ones you want and they
become the task's locations, so it pops up there. Add your own with **Add
another place to this task...**. The zones come from, in this order:

1. Where you've looted it at least three times. Wanderlist remembers the zone (and the subzone, once
   most of it came from one) of every material you loot, and of anything on an
   open task. It's shared by your characters and never leaves your computer.
2. **GatherMate2**, if it's installed: the nodes it has, both yours and imported.
   For the best suggestions, install **GatherMate2_Data** too, which has thousands
   of known herb and ore spots. Then open GatherMate2's options, go to **Import
   Data**, tick **Herbalism** and **Mining**, and press **Import GatherMate2Data**.
   Both are optional.
3. Where you've looted it once or twice, which may have been luck.
4. A short built-in list for ores and herbs (`Data/Farming.lua`), checked against
   WoW Forever farming guides. Few of its zones have been seen in game yet.

If you didn't choose a location, a new goal gets the best zones by itself, up
to three, and chat names them. That uses only 1 to 3, and built-in zones marked
as checked; when none are known, the task has no location.

Loot a goal's item in a zone it doesn't have, and its card offers that zone: "Also
found in Dustwallow Marsh", with **Add**. It offers one at a time: the zone you're in,
or else the one you've looted it in most. Nothing is added until you click.

GatherMate2's zones and the built-in ones leave out the other faction's starting areas.

**Recipes**: track recipes in your profession's window, then type
`/wl reagents` (or right-click a recipe in the game's tracker). Every reagent
your bags don't have enough of becomes a task, with the amounts for all your
tracked recipes added up. Ones already on your list are left as they are. Reagents with known farming spots
start with "Gather", the rest with "Get".

**Exporting and importing**: pick tasks, then **Share... > Export...** (or
`/wl export`, or **...** > **Export tasks...**, for every open task) gives a code to send, on Discord say.
Whoever gets it types `/wl import` (or **...** > **Import
tasks...** at the top of the list) and pastes it: the window names what's in it before anything is
added, and leaves out tasks already open on their list. The text holds each
task, its locations and its waypoints. Whose task it was, whether it was done,
and the quest it follows stay behind, so a quest arrives as a plain task.
Nothing stays linked: it's a copy. A checksum catches text that was cut off,
and every field is checked before it's added (`Core/Share.lua`).

### Window layouts

Settings > Task list > Layout, or the **...** at the top of the list:

- **Here first** (the default): what you can do in your zone, with its banks, auction
  house and the vendors you know, then everywhere else, folded. Words above the list
  show one kind of task: Shopping, Farming, Quests or Repeating. Only kinds you have
  show, so with none of them there are no words.
- **Filter**: the same words over the whole list, by zone.
- **Side tabs**: the same kinds as icons down the window's side. Shopping goes by
  where to buy it, and repeating tasks go by their reset.
- **Two pages**: a wide window with the views and your places on the left. It keeps
  its own size. A task typed on a place's page starts with that place. Point at a place
  whose name is cut off to see all of it.

**Farming** looks the same in every layout: each goal once, with a progress bar and
all its places on one line. Goals you can work on where you are come first, with that
place first and in the accent color, then the ones nearest to finished. **All** still
groups them by zone, so you can see what one trip covers.

In the Forever skin those bars are the game's, with the count inside, and go where the
list has room: under the name in a narrow one, beside it in a wider one, and on one line
with the name and places in a wide one. Larger text needs a wider window for each. All the
goals switch together.

**Show farming goals in All**, in the **...** menu and Settings > Task list, is on until you
turn it off. Off, All leaves your farming goals out of its sections and counts, and a zone
with nothing else in it goes away. A line above the tasks says how many are hidden ("5
farming goals hidden, 1 here"), with **Show** to bring them back. Add one while they're
hidden and that line says so. Farming, search, the popup, the map, and Two pages' Here and place
pages still show them, and a finished one is in Done. A map marker with only farming goals
opens Farming.

While a section in All is folded, its header has an icon for each kind of task inside; point
at one for how many. Where they don't all fit beside the name, "+2" stands for the rest, or
pointing at the header lists them.

A task's kind comes from the task: a quest, a repeat, a farming goal (or a text
starting with "farm", "gather" or "mine"), or an item (or a text starting with "buy").
Every layout has the same form at the top, Select above the tasks and Done at the
end, and a task's card works the same way in all of them. A section's `+` shows when you point at it.

**Escape** goes back a step at a time: it closes the locations, returns to the task,
then drops what you typed. While you edit a task, it cancels the edit.

Drag the list's bottom-right corner to **resize** it; it keeps that size.
Double-click the corner, or use Settings > Task list > **Reset size**, to put
it back to the default size. When the list is too long to fit, the rows
nearest its top or bottom edge fade out, so you can tell there's more to
scroll to; Settings > Appearance > **Fade the ends of long lists** turns that off.

New tasks belong to the current character unless "New tasks are shared by all
characters" is on. If the game hasn't reported which character you're on,
the task isn't added (you get a chat message) rather than being shared by mistake.

### Places

| Pin | Matches when | Notes |
| --- | --- | --- |
| Zone | You're anywhere in the zone, including caves and buildings inside it | Stored by map ID, so it works in any game language |
| Subzone | You're in that named subzone (e.g. Goldshire, or a city district like Trade District) of that zone | Stored by name. Subzone names come from the client in your language; city district names are English only for now |
| Spot | You're within the radius (default 40 yards) of a point | From where you stand or from your map pin. Checked once a second, only while you're on a map with a spot task. Not available in instances |
| Dungeon or raid | You're inside it, at any difficulty | Stored by instance ID, so it works in any game language. Being at the entrance doesn't count |
| Any bank, any auction house | You're within 40 yards of one your faction can use | Positions are kept by hand in `Data/Services.lua`. Each has a marker on its own zone's map, none on continents |
| Any reagent vendor | You're within 40 yards of one your faction can use | Built in (`Data/Services.lua`), plus the ones you open |
| Any vendor that sells it | You're within 40 yards of one you've opened before | Learned as you play (`Vendors.lua`), so none until you've opened one |

Shift+Enter and `/wanderlist here` use **Shift+Enter pins to** in Settings > Adding tasks (default:
the whole zone; Subzone falls back to the zone when you aren't in a named subzone).

Inside a dungeon or raid, "where you are" is always the whole dungeon or raid:
the game has no maps for them, so there are no subzones or spots to pin. For
the same reason they have no map marker. **Set waypoint...** still works: pick
the entrance on the map once and the task remembers it. Where the outdoor area
around an entrance shares the dungeon's name (Razorfen Kraul in The Barrens),
search lists both: "Dungeon" is inside, "The Barrens" is outside.

### When the popup appears

Current behavior, open to change after in-game testing:

- A task pops up when you arrive at its place. Leaving and coming back pops it up again.
  So does going straight from one of its locations to another.
- Logging in and zoning through a loading screen pop up whatever is here; `/reload` doesn't.
- Adding, pinning or reopening a task where you're standing doesn't pop it up.
- Below the tasks here, a line counts the open tasks elsewhere in the zone you're
  in ("2 more in Elwynn Forest"). Click it to list them in sections; with nothing
  right here they're listed from the start. They cover other subzones, spots
  you're not at, and capital cities that
  sit inside the zone (Stormwind City in Elwynn Forest, Ironforge in Dun Morogh,
  Darnassus in Teldrassil, Orgrimmar in Durotar, Thunder Bluff in Mulgore,
  Undercity in Tirisfal Glades). Entering a zone with such tasks pops it up.
  Walking into one of its subzones pops that task up again, moved to the top;
  walking back out doesn't. It only works one way: Elwynn's tasks don't show in
  Stormwind, and an "Any bank" task counts only in the bank's own zone or city,
  not in the zone around it. Settings > Arrival popup > **Include the rest of the zone** (on by default)
  turns this off.
- In combat, the popup stays out of the way (can be turned off): a new one waits
  until combat ends, and an open one hides and comes back afterwards with the
  same tasks, as long as any are still open.
- Ticking off everything here closes the popup (or, if nothing was here,
  everything elsewhere in the zone), unless you're typing a new task in it.
  Tasks you tick stay listed, greyed out, until it closes.
- Changing a task's location while the popup is open moves it to where it now
  belongs in the popup, or takes it off if that's outside the zone.
- You can open it yourself (Shift-click the minimap button, `/wl here`, or a key
  binding). Then it shows what's here even if that's nothing yet, so you can add
  the first task, and it stays open until you dismiss it. It doesn't take the
  keyboard: click **Add a task** to type.
- The popup opens right of center (its center at 66% across and 70% up the
  screen) and the list at 66% across, mid-height. Drag either one and it
  remembers that spot instead.

The rules live in `Wanderlist/Tracker.lua` (when to check and announce) and
`Wanderlist/Core/Match.lua` (what counts as "here").

### Settings

Six categories: Appearance, Task list, Adding tasks, Arrival popup, Maps and Profiles.
They're listed down the side. Make the window narrower and they become tabs, as in the
list's layouts, then icons with the open one named. In a narrow window or with large text,
each name goes above its control. Drag the bottom-right corner to resize it, and
double-click that corner to put it back.

Changes apply right away. A setting that needs another one is greyed out while that one is
off (the popup's sound, say). **Reset to defaults** shows once something in the category
differs from its default, and resets only that category, with **Undo** beside it until you
change one of those settings or leave.

**Profiles** are full sets of settings. Every character uses the one you choose. A new
profile starts as a copy of the one in use. Copying another profile's settings over this one,
or resetting everything, asks first. Your tasks aren't part of a profile.

Things slide and fade into place; Settings > Appearance > **Animations** turns that off.

### Skins

Settings > Appearance > Skin (Forever first, then A-Z):

- **Forever** (the default): made of the game's own art, after its character and options windows: the bronze frame with a title strip, red X, tabs, boxes and scrollbar. Groups are named on the character window's plates, zones on its quieter stripes. Names are white, and gold is for labels and what's chosen. A piece of art the client doesn't have is left out, down to SND's Forever preset.
- **Minimal**: flat dark surfaces, thin borders (SND's Modern palette).
- **Veil**: Minimal made lighter: see-through dark glass with a faint hairline border.
- **Frost**, **Mist** and **Sea glass**: frosted glass, drawn (addons can't blur what's behind a window): a fine grain, a sheen and lit or shaded inner edges, over glass opaque enough to soften the world behind. Frost is icy dark glass with a bevel, a glint from the corner and ice-blue headers; Mist is slate glass with a lit top edge; Sea glass is Wayfarer's green as frosted glass.
- **Wayfarer**: like Veil, see-through with a hairline border, in Wanderlist's own green with cream accents. Wayfarer and Sea glass fill the Add buttons with the accent.

Every surface registers with SND (`ui:Style`, `Kit.Font`, `ui:Color`), so
switching skins, font or text size repaints both windows live. To add a skin,
add a theme to `ns.THEMES` in `Wanderlist/App.lua` and its ID to the `theme`
setting's values; every skin but Forever draws like Minimal, in
its own colors (`Kit.Look()`). Buttons made with `primary = true` (Add) are
filled with the accent (Kit's `PRIMARY`), except in Forever.
Disabled buttons stay readable (Kit's `DISABLED_STYLES`): quieter text at
nearly full strength while the box, border or fill fades, not the whole
button faded out. Windows go through `Kit.Dialog` (not
`ui:Style(frame, 'dialog')`) so the frosted skins can draw on them. Note that only SND's untouched Forever preset gets the game
artwork; recoloring or relabeling it makes it a flat theme. Its label (SND's
"WoW Forever") is changed only in the Skin list (`Options.lua`).

## Layout

```
Wanderlist/
  Wanderlist.toc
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
docs/curseforge.md     The CurseForge project description
docs/logo*.svg|png     The logo: logo = icon on its green square, logo-mark = the mark alone
.pkgmeta               What goes into the release zip
.github/workflows/     Tests on every push; releases on version tags
tests/run.lua          Unit tests for Core/
tests/smoke.lua        Boots the whole addon on SND's offline WoW fixture
tests/skins.lua        Checks that changing the skin leaves nothing of the last one behind
tests/client.lua       The game client's objects, for both
tools/test.py          Runs the tests without a Lua install (via lupa)
tools/make-map-pin.py  Draws Media/MapPin.tga (from docs/logo-mark.png), Circle, Pill, Shade, Grain and Glint.tga (needs Pillow)
tools/make-tab-icons.py  Draws Media/Tab*.tga, the icons for views of the list and for Settings
tools/build-areas.py   Regenerates Data/Areas.lua from the game's tables
tools/build-changelog.py  Regenerates Data/Changelog.lua from CHANGELOG.md
tools/update-for-patch.py  One command after a game patch (see MAINTAINING.md)
tools/link-addon.ps1   Links the addon into the game for development
```

`Core/` never calls WoW or SND. Supporting another game version later should
mean replacing `Locator.lua` and the UI layer, not the task model or matching.

Saved data:

- `WanderlistDB` (account-wide): tasks. Each task belongs to one character
  (`Name-Realm`) or to all of them.
- `WanderlistSettings` (account-wide): SND settings profiles (skin, fonts, popup options, window positions).
- `WanderlistLoot` (account-wide): which zones you've looted materials in, for farming spots.

## Zone and subzone data

The game API can name an area but can't list a zone's subzones, so
`Data/Areas.lua` is generated from the client's own tables (AreaTable,
WMOAreaTable for city districts, UiMap, UiMapAssignment, and
GroupFinderActivity and Map for dungeons and raids) as exported by
[wago.tools](https://wago.tools) for WoW Forever (product `wowf`). After a game
patch, `python tools/update-for-patch.py` regenerates it along with everything
else (see [MAINTAINING.md](MAINTAINING.md)). To regenerate only the data:

```sh
python tools/build-areas.py                 # latest WoW Forever build
python tools/build-areas.py --build 1.60.1.71542
```

Building interiors such as inns usually aren't tied to a zone in those tables,
so they aren't searchable. Pin them while standing there (Subzone, or This spot).

## Tests

```sh
lua tests/run.lua && lua tests/smoke.lua && lua tests/skins.lua  # with Lua 5.1 installed
python tools/test.py                                             # otherwise (pip install lupa)
```

The smoke test catches load errors and broken wiring. The skin test opens every
window in every skin and after every change from one skin to another, and the two
must match (about 20 seconds; `lua tests/skins.lua gallery` does one). Neither can show layout,
skins, fonts or real map data. Those need the game.

## License

MIT, see [LICENSE](LICENSE). The bundled SomethingNeedDoing framework is
Apache-2.0 ([its license](Wanderlist/Libs/SomethingNeedDoing/LICENSE)).

Releases: see [MAINTAINING.md](MAINTAINING.md#releasing-a-version).

## Not done yet

- Only lightly tested in the game client so far.
- No drag-to-reorder.
- Subzone pins match by name, so they don't carry over if you change the game's language.
- City district names in search are English only (other languages would need locale exports from wago.tools).
