<!-- Project description for CurseForge (paste into the project's Description). Keep each paragraph and bullet on one line: CurseForge turns wrapped lines into separate paragraphs. -->

# Wanderlist

**A to-do list that knows where you are.** Pin a task to a zone, a subzone or an exact spot, and Wanderlist reminds you when you get there.

Made for **WoW Forever**.

## Features

- **Tasks tied to places.** "Sell herbs in the Trade District", "Buy fish in Menethil Harbor", "Meet at the dock" (pinned to an exact spot).
- **Plan from anywhere.** Type to search every zone, subzone, dungeon and raid in the game, or pick where you're standing or your world map pin.
- **Four window layouts.** Here first starts with what you can do in the zone you're in. Filter shows the whole list by zone, Side tabs puts each kind of task on its own tab, and Two pages is a wide window with your places on the left.
- **Sorted for you.** Look at only your Shopping, Farming, Quests or Repeating tasks. Wanderlist works out which is which.
- **Hide farming goals from All** when they crowd out everything else. A line says how many are hidden, and one click brings them back.
- **See inside folded zones.** Each one shows an icon for every kind of task in it.
- **Any bank, auction house or reagent vendor.** Pin a task to any of these and it comes up at whichever one you visit next. Set waypoint goes to the nearest one Wanderlist knows on your continent.
- **Vendors you've met.** Wanderlist remembers what each vendor you open sells, so a task for an item can point you back to them.
- **Several places for one task.** Add every place you could do it. Tick it off once and it's done everywhere.
- **A popup when you arrive** listing what you wanted to do there. Tick tasks off right in the popup, or add another task for where you are. It also lists what's left elsewhere in the zone, including the city inside it (Stormwind shows up while you're in Elwynn Forest). It stays out of the way in combat and comes back after (optional). Closed it? Shift-click the minimap button, type `/wl here`, or bind a key to bring it back. Another key opens it ready to type a new task for where you are.
- **On the map.** Wanderlist markers show zones, subzones and spots with tasks on the world map and minimap; click one to jump to those tasks. Alt-click either map to add a task right there. Works with OpenMap's stitched map and with square minimaps from minimap addons.
- **Waypoints.** Set waypoint on a quest's task tracks the quest, so the game points to its objectives, then the turn-in. On a task pinned to a spot, it places the game's map pin there. For a zone, Ctrl-click the map once to choose where to go, and the task remembers it. WoW Forever shows waypoints only on the map and minimap; install WaypointUI or TomTom for a marker on screen.
- **Quests too.** Add quests from your quest log (or automatically as you accept them). The task moves to the turn-in when the objectives are done, ticks off when you turn it in, and goes away if you abandon the quest. Click a quest's task to open it in the quest log.
- **Sections that expand and collapse,** so you can fold away places you're not heading to.
- **Select several** tasks to mark done, move, share or delete them together.
- **Shopping lists.** Shift-click an item while typing a task: "Buy 20 Silk Cloth" shows how many you have and ticks itself off when your bags reach 20.
- **Farming goals.** Type "Gather 40 Copper Ore" and pick from zones to try. Wanderlist remembers where you've looted it, uses GatherMate2's nodes if you have it, and starts you off with a short list for ores and herbs.
- **Recipes.** Track a recipe, then add everything you're short of in one go.
- **Due dates and repeats.** Give a task a date, or have it come back at every daily or weekly reset.
- **Share with friends.** Export tasks as a code, send it on Discord, and anyone with Wanderlist can import them to their own list, locations included.
- **Per character or shared.** Tasks belong to the character who made them, or to all your characters.
- **Seven skins:** Forever, made to look like the game's own windows; Minimal, clean and flat; Veil and Wayfarer, lighter see-through glass; and Frost, Mist and Sea glass, frosted glass.
- **Keyboard friendly.** Tab between fields, arrow keys through location results, Enter to add.
- **Resizable list.** Drag its corner; double-click the corner to reset it.
- **Opens at login** (optional), so your list is there when you log in.
- **What's new** after an update, so you know what changed (you can turn it off).
- Minimap button (drag it around, or hide it), an addon-menu entry, and a feed for Titan Panel, ChocolateBar and other LibDataBroker displays.

## Commands

- `/wanderlist` or `/wl` - show or hide the list
- `/wanderlist add <task>` - add a task
- `/wanderlist here` - show or hide the popup for where you are
- `/wanderlist here <task>` - add a task pinned to where you are
- `/wanderlist quests` - add quests from your quest log
- `/wanderlist reagents` - add what your tracked recipes still need
- `/wanderlist export` - export your open tasks to share
- `/wanderlist import` - add tasks someone exported
- `/wanderlist new` - see what changed in this version
- `/wanderlist options` - settings

## Known limits

- Building interiors such as inns can only be pinned while you're standing in them.

Bugs and ideas: https://github.com/ryanfurrer/wanderlist/issues
