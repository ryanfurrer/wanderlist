# Wanderlist v0.7.1

## Fixed

- **The outline around the box you're typing in** follows its shape, as do the ones you see when you move around with Tab. In Forever, a square outline used to sit around boxes and buttons with shaped corners.
- **The search box when you pick a place** has the same outline when you're typing in it.
- **The New task box that opens when you Alt-click the map** gets taller with larger text, so the place name doesn't run into the box below it.

# Wanderlist v0.7.0

## New

- **The Forever skin looks like the game's own windows.** It has the character window's frame and nameplates, along with the game's own tabs, buttons, boxes and scrollbars, in the list, the popup, task cards and Settings. Click a scrollbar's arrows to scroll, or hold one to keep going. Your other skins keep their own look.
- **Settings, redesigned:** six categories down the side, which become tabs when you make the window narrower. Names say what each setting does, and sizes have a slider with arrows. **Reset to defaults** covers one category at a time, and you can undo it. What you've already set stays the same.
- **Progress bars that fit:** in Forever, farming goals have the game's own bars, with your count inside. Make the list wider and they move from under the name to beside it, then places join them on one line. At larger text sizes that takes more room.
- **Hide farming goals in All:** turn off **Show farming goals in All** in the **...** menu or Settings. A line says how many are hidden, with **Show** to bring them back. **Farming**, search and the popup still show them.
- **Icons on folded zones:** in **All**, a folded zone shows an icon for each kind of task inside. Point at one to see how many.

## Improved

- **An empty list** says how to add your first task in one line. The three example tasks are gone.
- **Names that don't fit:** in **Two pages**, point at a cut-off place to see its full name. In a narrow **Filter** or **Side tabs** window, the line saying where you are gets shorter instead of being cut off.
- **Resizing the list** is steady: clicking its corner no longer changes its size, and a double-click goes straight to the default size.
- **The popup gets wider** with larger text, as task cards do.
- **The popup stays open when you press Escape**, as the list does. Close it with its X or **Dismiss**, or turn on **Escape closes the popup** in Settings > Arrival popup.
- **Export tasks...** and **Import tasks...** are in the **...** menu at the top of the list now, not in Settings. **Show what's new after an update** is in the What's new window, which opens from the bottom of Settings.

# Wanderlist v0.6.0

## New

- **Task cards:** click a task in the list or the popup and a card slides out beside it, showing where, when and how many are in your bags. Change any of it right there, or set a waypoint. Right-click still opens the full menu.
- **Search:** click the magnifying glass at the top of the list and type part of a task, a place or an item. Escape brings your list back.
- **Undo:** tick or delete something in the list by mistake? Click **Undo** above your tasks. It stays for 8 seconds after a tick and 20 after deleting.
- **New places for farming goals:** loot a goal's item in a zone the goal doesn't have, and its card offers to add that zone.

## Improved

- **Farming:** each goal shows once, with all its places on one line and a progress bar. Goals you can work on where you are come first. **All** still groups them by zone.
- **Better zones for new goals:** a zone where you looted something once or twice no longer beats one where GatherMate2 has known spots. For the best suggestions, install **GatherMate2** and **GatherMate2_Data**, both optional. Then open GatherMate2's options, go to **Import Data**, tick **Herbalism** and **Mining**, and press **Import GatherMate2Data**.
- **Done tasks** are together at the end of the list, folded until you open them. **Delete done** is in there too, and leaves repeating tasks alone.
- **Select**, which used to be **Multi-select**, has its buttons right above your tasks.
- **Motion:** tasks slide to their new places. Turn off **Animations** in Settings if you'd rather they didn't.
- **Settings** are in groups, and each group's line tells you how it's set.

## Fixed

- Checkboxes, task names and arrows line up.

# Wanderlist v0.5.1

## Improved

- **Task menu in the popup:** right-click a task in the popup, or click its **...** button, for the same menu as in the list. Change its location, set a waypoint or delete it right there. **Edit text** opens the list.
- **Moving tasks:** change a task's location while the popup is open and it moves to the right section, or leaves the popup if the new place is outside the zone.

# Wanderlist v0.5.0

## New

- **Window layouts:** choose how your list is arranged. **Here first**, the new default, starts with what you can do in the zone you're in. **Filter** shows the whole list by zone, **Side tabs** puts each kind of task on its own tab, and **Two pages** is a wide window with your places on the left. Switch from the **...** at the top of the list or in Settings > General.
- **Kinds of task:** Wanderlist sorts tasks into Shopping, Farming, Quests and Repeating by itself, so you can look at one kind at a time.
- **Shopping tasks:** Shift-click an item while typing a task. "Buy 20 Silk Cloth" shows how many are in your bags and ticks itself off when you reach 20.
- **Farming goals:** type "Gather 40 Copper Ore" and it counts your bags the same way. **Farming spots** in its menu suggests zones, and Wanderlist remembers where you've looted things. It uses GatherMate2 too, if you have it.
- **Recipe reagents:** track a recipe, then type `/wl reagents` to add everything you're short of.
- **Any bank, auction house or reagent vendor:** pin a task to any of these. It pops up at whichever one you visit, and **Set waypoint** goes to the nearest one Wanderlist knows on your continent.
- **Any vendor that sells it:** Wanderlist remembers what each vendor you open sells, so a task for an item can point you back to them.
- **Due dates and repeating tasks:** give a task a due date, or have it come back every day or every week at the game's reset.
- **Several places for one task:** choose **Add another place to this task...** in its menu. Tick it off once and it's done everywhere. You can also copy a task as a separate one.
- **Dungeons and raids** are in the location search. The task pops up once you're inside.
- **Export and import:** turn tasks into a code to send to a friend. They add them with `/wl import`.
- **Titan Panel and ChocolateBar:** show how many tasks you have where you are, and how many are open in all.

## Improved

- **Keep**, which holds on to the location for your next task, is beside the location, and **Multi-select** is right above your tasks, so both are easier to find.
- Escape goes back one step at a time while you type, instead of dropping everything at once.
- Every skin except Forever fills the **Add** button with color, so it stands out.

## Removed

- **The Trail skin.** It didn't hold up well with the new layouts, so it's gone. If you used it, you'll be on Forever now, with your other settings unchanged.

# Wanderlist v0.4.0

## New

- **What's new:** after an update, a window shows what changed since the version you had. You can turn it off in Settings > General; a line in chat still links to it, and `/wl new` opens it any time.
- **Set waypoint:** every task with a location has **Set waypoint** in its menu. For a quest, the game tracks it and points you to the objectives, then the turn-in. For a zone or subzone, Ctrl-click the map once to choose where to go, and the task remembers it. For a spot or the point you chose, it places the game's map pin and tracks it. WoW Forever shows that pin only on the map and minimap; TomTom and WaypointUI point the way on screen too if you use them.
- **Add a task here** key binding: opens the tasks for where you are, ready to type.
- **Key bindings** button in Settings > General: opens Wanderlist's keys in the game's key bindings. They now have their own Wanderlist section there.

# Wanderlist v0.3.0

## New

- **Map markers** on the world map and minimap. Click one to open the list at that zone, or Alt-click either map to add a task right there.
- **OpenMap support:** markers on its stitched map that keep up as you zoom and pan.
- **Quests:** add them from your quest log, or automatically as you accept them. They move to the turn-in when ready, tick off when turned in, and get a badge on the game's quest icon. Click one to open it in the quest log.
- **Multi-select:** mark done, move, share or delete several tasks at once.
- **Open at login** (a setting, on by default).
- **Six new skins:** Veil, Wayfarer, Frost, Mist, Sea glass and Trail. The default is now called "Forever", and the Skin list is sorted A–Z with Forever first.
- **Escape option:** choose whether Escape closes the list.
- **Minimap addons:** Alt-click and markers work with square minimaps and with addons like EllesmereUI.

## Improved

- "Keep location" is now a switch, and the toolbar has one Multi-select / Cancel button that stays put.
- Disabled buttons stay readable in every skin, and Delete buttons have readable text.
- Wayfarer and Sea glass fill the Add button with their accent color.

## Fixed

- The list's layout right after login.
- Markers on OpenMap appearing late or vanishing while zooming.
