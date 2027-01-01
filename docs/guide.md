# The Wanderlist guide

How everything works, in detail. For the short version, see the [front page](../README.md).

- [Opening Wanderlist](#opening-wanderlist)
- [Adding a task](#adding-a-task)
- [Your list](#your-list)
- [Window layouts](#window-layouts)
- [Places](#places)
- [When the popup appears](#when-the-popup-appears)
- [Shopping](#shopping)
- [Farming](#farming)
- [Quests](#quests)
- [Due dates and repeats](#due-dates-and-repeats)
- [Maps and waypoints](#maps-and-waypoints)
- [Sharing](#sharing)
- [Settings](#settings)
- [Skins](#skins)
- [After an update](#after-an-update)

## Opening Wanderlist

Type `/wl`, or use the **minimap button**:

| Click | What it does |
| --- | --- |
| Left-click | Show or hide the list |
| Shift-click | Show or hide the popup for where you are |
| Right-click | Open settings |

Drag the button around the minimap, or hide it in Settings > Maps. If your game has an addon menu on the minimap, Wanderlist is in there too, with the same clicks.

**Keys:** the game's Key Bindings have a Wanderlist section, with keys for the list, the popup, and **Add a task here**, which opens the popup ready to type. Settings > Task list > **Set keys...** takes you there.

**Titan Panel, ChocolateBar** and other LibDataBroker displays can show Wanderlist ("3 here, 12 open"), with the same clicks as the minimap button.

**At login:** the list opens when you log in or reload. To stop that, turn off **Open the list at login** in Settings > Task list.

**Escape** leaves the list and the popup open, so they stay put while you do other things. To change that, turn on **Escape closes the list** (Settings > Task list) or **Escape closes the popup** (Settings > Arrival popup). The popup's X and **Dismiss** always close it.

## Adding a task

Type in the box at the top of the list and press Enter. As you type, a small form opens: **Where**, **When**, and for an item, what's in your bags, with **Cancel** and **Add**. It closes once the task is added.

**Where** finds a place in two ways:

- **Type to search** every zone, subzone, dungeon and raid, from anywhere. "gold" finds Goldshire, and "menethil" finds Menethil Harbor and Menethil Keep.
- **Click it or press Down** for quick choices: where you are (the zone, the subzone or this exact spot), **Any bank**, **Any auction house**, **Any reagent vendor**, and your map pin. Ctrl-click the world map to place the pin.

After you add a task, Where clears. To write down several tasks for one place, turn on **Keep location**, which shows once you've picked a place. It stays filled in, even after you close the list.

**Shift+Enter** ignores Where and pins the task to where you are. It uses the whole zone, unless you choose something else for **Shift+Enter pins to** in Settings > Adding tasks. `/wl here <task>` does the same.

**From the popup:** **Add a task** at the bottom turns into a box. Type and press Enter to add a task for where you are, pinned the same way as Shift+Enter.

**Whose task is it?** New tasks belong to the character you're on. To share them with all your characters, change **New tasks are for** in Settings > Adding tasks. If the game hasn't said which character you're on yet, the task isn't added and a chat message tells you, so nothing is shared by mistake.

### Using the keyboard

| Key | Task box | Where | When, Cancel and Add | Keep location |
| --- | --- | --- | --- | --- |
| Tab / Shift+Tab | Next / previous, and around again | Next / previous. Keeps the highlighted match if you typed or used the arrows | Next / previous | Next / previous |
| Up / Down | | Open the choices, then move through them | | |
| Enter | Add the task | Pick the highlighted match, or add the task if the choices are closed | Press it | Add the task |
| Space | | | Press it | Turn on or off |
| Escape | Drop the task, or stop editing | Close the choices and put back the last one. Again to return to the task | Stop typing | Stop typing |

Tab skips anything that isn't showing, and an outline shows where you are. While you're typing, movement and other keys are paused, as in chat. Escape gives them back. After you add a task, you're back in the task box for the next one.

## Your list

### Sections

The list has a **section for each zone**. Yours comes first and says "You are here". Next is **Anywhere**, for tasks you can do at any bank, auction house or vendor. The rest go from A to Z, with **No location** last. ([Here first](#window-layouts) starts with what you can do in your zone instead.)

- Click a section's name to fold or open it. Wanderlist remembers which ones you folded, and adding a task to a folded section opens it.
- In **All**, a folded zone shows an icon for each kind of task inside. Point at one for how many. If they don't all fit, "+2" stands for the rest, or you can point at the section's name to see them.
- Point at a section and a **+** appears, to start a task in that zone. On **No location**, it starts one without a place. **Done** has no **+**.
- Under a zone, each task names only the subzone or spot.
- Within a section, tasks for where you are come first, then dated ones, soonest first.

If the list is too long to fit, tasks near its top or bottom edge fade to show there's more. Settings > Appearance > **Fade the ends of long lists** turns that off.

### Opening a task

**Click a task**, in the list or the popup, and a card slides out from the side of the window with room for it: where, when, what's in your bags, and a button to set a waypoint. Click a place or the date to change it, or **More** for everything else. The list itself doesn't move.

To close the card, click the task again, press Escape or use its X. Click another task to switch to that one.

**Right-click a task** for the full menu: set, change or remove its places, set a waypoint or a date, share it with your characters, edit it, copy it or delete it. The popup's menu leaves out **Select**, which is for the list. **Edit text** there opens the list to edit it.

### Searching

Click the magnifying glass at the top of the list, then type any part of a task, its place or its item. Matches replace the list, with finished tasks last. Capitals and accents don't matter, and words can be in any order.

It searches every task at first. The filters, tabs or pages narrow it. **Close**, Escape or the magnifying glass brings your list back, along with anything you were typing.

### Selecting several

To start, click **Select** above the tasks, Ctrl-click or Shift-click a task, or choose **Select** in a task's menu. Then:

- Click tasks to pick them, or Shift-click to pick everything in between.
- Tick a section's box for all of it, or **Select all** for every task shown.

Above the tasks are **Mark done** (**Not done** when they all are), **Location...**, **Share...** and **Delete**. Right-click any task for these and a few more, such as **When**. **Mark done**, **Delete**, **Cancel** or closing the list ends selecting. Setting a location replaces every place those tasks had.

### Undo

After you tick or delete tasks in the list, **Undo** shows above them: for 8 seconds after a tick, and 20 after deleting. Closing the list ends it. The popup has no Undo, so it asks before deleting.

### Finished tasks

They go to **Done** at the end of the list, folded until you click it. **Delete 3 done** clears them. Repeating tasks stay, since they come back at their reset.

### Size

Drag the bottom-right corner, and the list keeps that size. To go back, double-click the corner or use Settings > Task list > **Reset size**.

## Window layouts

Choose one in Settings > Task list > **Layout**, or from **...** at the top of the list.

- **Here first** (the default): what you can do in your zone, including at its banks, auction house and the vendors you know. Everywhere else is folded below.
- **Filter**: the whole list, by zone.
- **Side tabs**: each kind of task has an icon down the side of the window.
- **Two pages**: a wide window, with views and your places on the left. It keeps its own size. A task you type on a place's page starts with that place. Point at a place whose name is cut off to see all of it.

Every layout can show one kind of task: **Shopping**, **Farming**, **Quests** or **Repeating**. In Here first and Filter, they're in a row above the list. A kind shows up only when choosing it would narrow the list, or when it's Farming and its goals are [hidden from All](#hiding-them-from-all).

In Side tabs and Two pages, Shopping is grouped by where to buy things, and Repeating by daily or weekly reset.

Wanderlist works out the kind from the task:

| Kind | What counts |
| --- | --- |
| Quests | Tasks from your quest log |
| Repeating | Tasks that come back every day or week |
| Farming | A farming goal, or text that starts with "farm", "gather" or "mine" |
| Shopping | Any other task about an item, or text that starts with "buy" or "purchase" |

A repeating task can be another kind too.

The form at the top, **Select**, **Done** and the cards work the same in every layout.

**Escape in the form** goes back a step at a time: it closes the places, returns to the task, then drops what you typed. While you edit a task, it cancels the edit.

## Places

| Pin to | You're there when | Good to know |
| --- | --- | --- |
| Zone | You're anywhere in it, including its caves and buildings | Works in any game language |
| Subzone | You're in that part of the zone, such as Goldshire or the Trade District | Saved by name, in your game's language. City district names are English only for now |
| Spot | You're within 40 yards of it. Change that in Settings > Adding tasks > **Size of an exact spot** | Use where you're standing or your map pin. Not available in dungeons and raids |
| Dungeon or raid | You're inside, at any difficulty | Works in any game language. Standing at the entrance doesn't count |
| Any bank, any auction house | You're within 40 yards of one your faction can use | A zone's map marks the ones in it. A continent's doesn't |
| Any reagent vendor | You're within 40 yards of one your faction can use | Wanderlist knows some already, and adds any you open |
| Any vendor that sells it | You're within 40 yards of one you've opened before | For tasks about an item. Learned as you play, so there are none until you open one |

**Insides of buildings**, such as inns, usually aren't in the search. Pin them while you're standing there, as a subzone or a spot.

**Inside a dungeon or raid**, "where you are" always means the whole of it. The game has no maps for them, so there are no subzones, spots or markers. **Set waypoint...** still works: pick the entrance on the map once, and the task remembers it. Where the area outside shares the dungeon's name, search lists both. For Razorfen Kraul, "Dungeon" is the inside and "The Barrens" is the outside.

**If Shift+Enter pins to a subzone** and you aren't in a named one, it uses the zone.

### More than one place

For something you can do in several places, choose **Add another place to this task...** from its menu. It's still one task, so tick it once and it's done everywhere. It shows under each of its zones with "+1 place", has a marker at each place on the map, and pops up at any of them. Click it to see them all. **Change location**, **Remove location** and **Set waypoint** then ask which one.

For work you need to do in each place, use **Copy as a separate task...** in its menu. It asks where the copy belongs. Press Escape to leave it where the original is.

## When the popup appears

This is still being tuned in the game, so it may change.

- **You arrive at a task's place.** Leave and come back, and it appears again. Going straight from one of a task's places to another counts too.
- **You log in, or go through a loading screen,** and there's something to do there. `/reload` doesn't count.
- **You ask for it:** Shift-click the minimap button, type `/wl here`, or press your key.

Adding a task where you're standing doesn't bring it up. Neither does pinning one there, or unticking it.

**If you opened it yourself,** it stays until you dismiss it, even with nothing to show, so you can add the first task. It leaves the keyboard alone until you click **Add a task**.

**The rest of the zone:**

- A line counts your other open tasks there, such as "2 more in Elwynn Forest". Click it to see them. If there's nothing right where you are, they're listed from the start.
- That covers other subzones, spots you're not at, and the capital inside the zone: Stormwind City in Elwynn Forest, Ironforge in Dun Morogh, Darnassus in Teldrassil, Orgrimmar in Durotar, Thunder Bluff in Mulgore, and Undercity in Tirisfal Glades.
- Entering a zone with tasks like these brings up the popup. Walking into one of its subzones brings up that subzone's tasks again, at the top. Walking back out doesn't.
- It works one way: in Stormwind, you won't see tasks for Elwynn Forest. An "Any bank" task counts only in the bank's own zone or city, not in the zone around it.
- To leave these out, turn off **Include the rest of the zone** in Settings > Arrival popup.

**In combat,** a new popup waits until the fight is over. One that's already open hides, then comes back with the same tasks if any are still open. To change that, turn off **Hide it during combat** in Settings > Arrival popup.

**When it closes:** tick off everything here and it closes by itself, unless you opened it yourself or you're typing. If nothing was here, it closes once the rest of the zone is done. Until then, tasks you tick stay in view, greyed out.

**If you change a task's place** while the popup is open, the task moves to where it now belongs. If that's outside the zone, it leaves the popup.

**Where it opens:** the popup starts right of center and above the middle of the screen, and the list right of center, halfway up. Drag either one and it remembers the new spot.

## Shopping

While you type a task, **Shift-click an item** in the Auction House, a recipe, your bags or chat, or drop one on the box. An empty box becomes "Buy 1 Silk Cloth", with the 1 selected so you can type how many.

Typing the name alone isn't enough: Wanderlist only counts an item you Shift-clicked or dropped in. ([Farming goals](#farming) are different.)

The task shows "12 / 20" and ticks itself off when your bags go up to that many. Your bank doesn't count. If you already have enough when you add the task, it waits until you get more.

The number in the text is the count, so edit the text to change it. Take out the item's name and it becomes an ordinary task.

### Vendors

Wanderlist remembers each vendor you open: where they stand and what they sell. It starts the first time you open one, so it knows more as you shop. Your characters share what it learns, and it never leaves your computer.

- **Any reagent vendor** covers a built-in list of vendors who sell spell reagents, and any others you've opened.
- **Any vendor that sells it** is one of the choices for a task about an item.
- **Where to buy it**, in a task's menu, turns that and **Any auction house** on or off.

### Recipes

Track recipes in your profession's window, then type `/wl reagents`, or right-click a recipe in the game's tracker. Each reagent you don't have enough of becomes a task, with the amounts for all your tracked recipes added up. Any that are already on your list stay as they are. Reagents with known farming spots start with "Gather", and the rest with "Get".

## Farming

Type a goal like **"Gather 40 Copper Ore"**. You can also start with "farm", "mine", "collect" or "pick", then a number and the name. For ore, "copper" is enough.

That works for any ore or herb Wanderlist knows, and any material you've looted. For anything else, Shift-click the item, as you would for shopping. Goals count your bags and tick themselves off the same way.

If you didn't choose a place, a new goal gets up to three of the best zones, and chat names them. If Wanderlist doesn't know any good ones, the goal has no place.

### Where to farm

**Farming spots**, in a task's menu, lists up to five zones to try. Tick the ones you want, and the task comes up there. To add your own, use **Add another place to this task...**. The best come first:

1. **Where you've looted it** at least three times. Wanderlist remembers the zone of every material you loot, and of anything on an open task. Once most of it came from one subzone, it names that too.
2. **GatherMate2's map**, if you have it: the spots you've found and any you've imported.
3. **Where you've looted it once or twice**, which may have been luck.
4. **A short built-in list** for ores and herbs, checked against WoW Forever farming guides. Only a few of its zones have been seen in the game so far.

GatherMate2's zones and the built-in ones leave out the other faction's starting areas. Your characters share what Wanderlist learns from your loot, and it never leaves your computer.

**For the best suggestions,** install **GatherMate2** and **GatherMate2_Data**, which has thousands of known herb and ore spots. In GatherMate2's options, go to **Import Data**, tick **Herbalism** and **Mining**, and press **Import GatherMate2Data**. Both are optional.

**If you loot a goal's item somewhere new,** its card offers that zone: "Also found in Dustwallow Marsh", with **Add**. It offers one at a time: the zone you're in, or else the one where you've looted it most. Nothing is added until you click.

### Seeing your goals

**Farming** looks the same in every layout. Each goal shows once, with a progress bar and all its places. Goals you can work on where you are come first, with that place first and in the accent color, and the rest follow. In both groups, dated goals come first, then the ones closest to finished. **All** still groups them by zone, so you can see what one trip covers.

In the Forever skin, the bars are the game's own, with your count inside. They sit under the name in a narrow list, beside it in a wider one, and on one line with the name and places in a wide one. Larger text needs a wider window for each. All the goals switch together.

### Hiding them from All

Turn off **Show farming goals in All**, in the **...** menu or Settings > Task list. All then leaves them out of its sections and counts, and a zone with nothing else in it goes away.

A line above the tasks says how many are hidden ("5 farming goals hidden, 1 here"), with **Show** to bring them back. If you add one while they're hidden, the line says so.

You'll still see them in Farming, search, the popup and the map, and on the Here and place pages of Two pages. Finished ones are in Done. A map marker with only farming goals opens Farming.

## Quests

- **Choose from your log:** use **Add from quest log...** in the list's **...** menu, or type `/wl quests`. Quests that aren't on your list yet start ticked.
- **From the game's quest log:** right-click a quest, or use the **Add to Wanderlist** button on its page.
- **Every quest, as you accept it:** turn on **Add quests when I accept them** in Settings > Adding tasks. It's off to start with.

Each quest becomes a task with its name, for this character, in the zone it's listed under in your quest log. If it isn't listed under a zone, the task has no place. Then it follows the quest:

| What happens | What the task does |
| --- | --- |
| You finish the objectives | Moves to the turn-in, if the map marks it. After that, it stays where you put it |
| You turn the quest in | Ticks itself off |
| You abandon it | Is deleted |
| You made copies of the task | One open copy moves to the turn-in, and the others are ticked off |
| You turn it in or abandon it while Wanderlist isn't running | Catches up when you log in |

Quest tasks have the quest log's yellow **!**. Click one, then **Show in quest log** to open it there. That isn't possible in combat, so Wanderlist asks you to try again afterwards.

## Due dates and repeats

Use **When**, on a new task, a task's card, or the menu for one or several tasks. A task can have a date or repeat, but not both.

- **Due dates** follow your computer's calendar. What's due today or overdue is in the accent color. When you log in, one line in chat sums it up: "Due today: 2 tasks. Overdue: 1 task."
- **Every day** and **Every week** tasks come back unticked at the game's daily or weekly reset, whether or not you're playing then. A quest's task can't repeat, because it follows its quest.

## Maps and waypoints

### Markers

A green marker with a gold rim shows where you have open tasks. Point at one to see them, or click it to open the list at that zone, which lights up for a moment.

- **World map, on a continent:** one for each zone with tasks. Stormwind City gets its own.
- **World map, on a zone:** one for each subzone, at its middle, and one for each spot. The game only says where a subzone is once you've explored it, so others have no marker yet. Tasks for the whole zone show on the continent instead.
- **Minimap:** the same as the zone map, for the zone you're in.
- **Where you turn in a quest:** the game already has an icon there, so Wanderlist adds a small badge to its corner. You can still point at and click the game's icon.

You can turn off the world map's or the minimap's markers in Settings > Maps.

**With OpenMap,** every zone in and near the view has markers, and they keep up as you move and zoom. A zone that fills a good part of the view shows its subzones and spots. Smaller ones have one marker in the middle. So do tasks for the whole zone, or for a subzone you haven't explored.

### Adding a task from the map

**Alt-click** the world map or the minimap. A small box opens with the place filled in: the subzone if you've explored it, or else that spot, in the size you chose in Settings. On a continent, it's the zone. **Change** picks another place.

Plain clicks do what they always do. Square minimaps from other addons work too. To turn this off, use **Alt-click a map to add a task** in Settings > Adding tasks.

### Waypoints

Every task with a place has **Set waypoint**, on its card and in its menu. Where it goes depends on the task:

| Task | Where the waypoint goes |
| --- | --- |
| A quest in your log | The game tracks the quest, to its objectives and then the turn-in |
| A spot | The game's map pin goes there |
| A zone, subzone, dungeon or raid | You choose. The first time, the map opens and asks you to Ctrl-click where you want to go |
| Any bank, auction house or vendor | The nearest one on your continent that your faction can use |

The point you choose is saved with the task, so next time **Set waypoint** goes straight there. **Change waypoint...** and **Remove waypoint** are beside it in the menu. To stop choosing, press **Cancel** or close the map. Changing the task's place forgets its waypoint.

WoW Forever shows waypoints only on the world map and minimap. With **WaypointUI**, you also see the way on screen, named after the task. With **TomTom**, its arrow points there.

## Sharing

**With friends:** select some tasks, then **Share... > Export...**. For every open task, type `/wl export` or use **Export tasks...** in the **...** menu. You get a code to send, on Discord for example.

Whoever gets it types `/wl import`, or uses **Import tasks...** in the **...** menu, and pastes it. The window names what's in it before adding anything, and leaves out tasks already on their list.

The code holds each task with its places, waypoints, and its date or repeat. It leaves out whose task it was, whether it was done, and the quest it follows, so a quest arrives as a plain task. It's a copy, so nothing stays linked. If part of the code is missing, Wanderlist can tell.

**With your own characters:** choose **Shared by all characters** in a task's menu, or under **Share...** for several.

## Settings

There are six categories: Appearance, Task list, Adding tasks, Arrival popup, Maps and Profiles. They're down the side, and become tabs when you make the window narrower, then icons with the open one named. In a narrow window or with large text, each name goes above its control. Drag the bottom-right corner to resize the window, and double-click it to put it back.

Changes apply right away. A setting that needs another one is greyed out while that one is off, such as the popup's sound.

**Reset to defaults** shows once you've changed something in a category, and resets only that category. **Undo** stays beside it until you change one of those settings or leave.

**Profiles** are full sets of settings. Every character uses the one you choose, and a new one starts as a copy of it. Wanderlist asks before you copy another profile's settings over this one, or reset everything. Your tasks aren't part of a profile.

**Animations**, in Appearance, turns off the sliding and fading.

## Skins

Choose one in Settings > Appearance > **Skin**.

- **Forever** (the default): made of the game's own art, like its character and options windows. It has the bronze frame, red X, tabs and scrollbars, with white names and gold for labels and what's chosen.
- **Minimal**: flat, dark and clean, with thin borders.
- **Veil**: a lighter Minimal, in see-through dark glass.
- **Wayfarer**: see-through like Veil, in Wanderlist's own green with cream.
- **Frost**: icy dark frosted glass, with ice-blue headers.
- **Mist**: slate frosted glass, lit along the top.
- **Sea glass**: Wayfarer's green as frosted glass.

## After an update

The first time you log in after an update, a line in chat links to **See what's new**, and a window lists everything that changed since the version you had. To get only the chat line, turn off **Show this after updates** in that window. A new install shows nothing.

To open it any time, type `/wl new` or click **What's new** at the bottom of Settings.
