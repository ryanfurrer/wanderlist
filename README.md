# A to-do list that knows where you are

You're in Tanaris when you remember what you meant to do in Stormwind. Write it down, pick the place, and Wanderlist reminds you when you get there.

Made for **WoW Forever**. Free on [CurseForge](https://www.curseforge.com/wow/addons/wanderlist).

![The popup you see when you arrive in Stormwind Harbor, listing six tasks to do there](docs/curseforge-images/02-popup.png)

## Install

1. Get Wanderlist from [CurseForge](https://www.curseforge.com/wow/addons/wanderlist), with their app or as a download.
2. If you downloaded it, unzip it into `World of Warcraft\_forever_\Interface\AddOns`.
3. Start the game, then type `/wl` or click the minimap button.

## How it works

1. **Write a task.** "Train First Aid", "Sell herbs", "Meet at the dock".
2. **Pick a place.** Any zone, city, dungeon or raid, or the exact spot you're standing on.
3. **Go play.** When you arrive, a popup shows what you wanted to do there.

## Everything it does

### Shopping

- **Count as you buy.** Click the task box, Shift-click Silk Cloth, type 20 and press Enter. The task counts what's in your bags and ticks itself off at 20.
- **Find a vendor again.** Wanderlist remembers what each vendor you open sells, so a task can send you back to them.
- **Stock up for a recipe.** Track it, type `/wl reagents`, and everything you're short of goes on your list.

[How shopping works](docs/guide.md#shopping)

### Farming

- **Set a goal by typing it.** "Gather 40 Iron Ore" follows your progress and picks zones to try.
- **Better tips as you play.** It learns where you loot things, and uses GatherMate2's map if you have it.
- **Out of the way when you want.** Hide farming goals from the main list, and bring them back with one click.

[How farming works](docs/guide.md#farming)

### Quests

- **Straight from your quest log.** Add the quests you choose, or have each one added as you accept it.
- **They keep up with you.** When the objectives are done, the task moves to the turn-in, if the map shows where that is. Turn the quest in and it's ticked off.

[How quests work](docs/guide.md#quests)

### Dailies, weeklies and due dates

- **Tasks that come back.** Tick off a daily or weekly, and it returns at the next reset.
- **Dates for the rest.** When you log in, a line in chat says what's due today or overdue.

[How dates and repeats work](docs/guide.md#due-dates-and-repeats)

### Places

- **Plan from anywhere.** Search every zone, subzone, dungeon and raid, without having to go there first.
- **Any bank will do.** Choose any bank, auction house or reagent vendor, and the task comes up at the next one you visit.
- **More than one place.** Give a task every place you could do it. Tick it once and it's done in all of them.

[How places work](docs/guide.md#places)

### The popup when you arrive

- **Do it all from there.** Tick tasks off, open one for details, or add another for where you are.
- **See what's close.** It also counts what's left in the rest of the zone. In Elwynn Forest, that includes Stormwind.
- **Polite in combat.** It waits until the fight is over.
- **Easy to get back.** Shift-click the minimap button, type `/wl here`, or set a key.

[When the popup appears](docs/guide.md#when-the-popup-appears)

### Maps and waypoints

- **Your tasks on the map.** Markers show them on the world map and minimap. Click one to open the list there.
- **Add one from the map.** Alt-click the spot and start typing.
- **Find your way.** Set a waypoint for any task with a place, even the nearest bank. For directions on screen as well as on the map, add WaypointUI or TomTom.

[How maps and waypoints work](docs/guide.md#maps-and-waypoints)

### Your list

- **Four layouts.** Start with the zone you're in, filter by kind of task, use side tabs, or open up a wide two-page view.
- **Sorted for you.** See only Shopping, Farming, Quests or Repeating. Fold away the zones you're not heading to, and icons show what's inside.
- **Details beside it.** Click a task for a card with its place, date and item count.
- **Quick to tidy.** Search it, select several tasks at once, and undo a tick or a delete.
- **Yours to arrange.** Drag a corner to resize it, move around the new-task form with Tab, and choose whether it opens at login.

[How the list works](docs/guide.md#your-list)

### Friends and alts

- **Share tasks as a code.** Paste it on Discord, and anyone with Wanderlist can import them, places included.
- **One list or many.** Keep a task on one character, or share it with all of yours.

[How sharing works](docs/guide.md#sharing)

### Looks and settings

- **Seven skins.** Forever matches the game's own windows. The others are Minimal, Veil, Wayfarer, Frost, Mist and Sea glass.
- **Comfortable to read.** Change the font, the text size and how big the windows are.
- **Open it your way.** Use the minimap button, a key, or a display such as Titan Panel or ChocolateBar.
- **No mystery updates.** After each one, a window shows what changed. You can turn it off.

[Settings](docs/guide.md#settings) and [skins](docs/guide.md#skins)

## Commands

`/wl` is short for `/wanderlist`. If another addon already uses `/wl`, type the long one.

| Type this | To do this |
| --- | --- |
| `/wl` | Show or hide your list |
| `/wl add <task>` | Add a task |
| `/wl here` | Show or hide the popup for where you are |
| `/wl here <task>` | Add a task for where you are |
| `/wl quests` | Add quests from your quest log |
| `/wl reagents` | Add what your tracked recipes still need |
| `/wl export` | Turn your open tasks into a code to share |
| `/wl import` | Add tasks from someone's code |
| `/wl new` | See what changed in this version |
| `/wl options` | Open settings |
| `/wl debug` | Show character details for a bug report |

## Good to know

- You can only pin a task to the inside of a building, such as an inn, while you're standing in it.
- City districts, such as the Trade District, have English names in the search, whatever language you play in.

## Help and ideas

Read [the full guide](docs/guide.md), see [what changed in each version](CHANGELOG.md), or [report a bug or share an idea](https://github.com/ryanfurrer/wanderlist/issues).

Want to work on the code? Start with [the developer page](docs/development.md).

## License

MIT, see [LICENSE](LICENSE). The bundled SomethingNeedDoing framework is Apache-2.0 ([its license](Wanderlist/Libs/SomethingNeedDoing/LICENSE)).
