# Plan: dungeons and raids as places

Status: planned for later (decided 2026-12-18).

## Problem

Location search only finds a dungeon when the outdoor area at its entrance has
the same name (Razorfen Kraul in The Barrens, Gnomeregan in Dun Morogh). Instanced
maps aren't part of any zone in the game's tables, so The Stockade, Wailing
Caverns, The Deadmines, Ragefire Chasm and the raids can't be picked, and a task
pinned to an entrance area doesn't match once you're inside.

## What the data says (WoW Forever build 1.60.1.71542, wago.tools)

- `Map` has every instance with `InstanceType`: 1 = dungeon, 2 = raid
  (also 3 = battleground). Examples: 34 Stormwind Stockade, 43 Wailing Caverns,
  47 Razorfen Kraul, 409 Molten Core, 249 Onyxia's Lair.
- `AreaTable` has each instance's own area (`ContinentID` = the Map ID,
  `ParentAreaID` = 0), e.g. 717 The Stockade, 718 Wailing Caverns, 491 Razorfen Kraul.
- `UiMap` in Forever has no dungeon maps at all (only 60 rows: continents and
  zones), so `C_Map` can't name or position anything inside an instance.

## Approach

1. **Data.** Extend `tools/build-areas.py` to also write
   `instances = { { mapID = 34, name = 'The Stockade', kind = 'dungeon' }, ... }`
   from `Map` rows with InstanceType 1 or 2. Use the AreaTable name (what the
   game shows in the zone text) and skip test/unused rows with the same junk filter.
   Optional: the entrance zone for the detail line ("Dungeon, Stormwind City").
   `Map.Corpse_0/1` (the ghost run-back point) plus the zone polygons might give
   it; otherwise keep a small hand-checked table in the generator, not in Areas.lua.
2. **Place kind.** Add `instance` to `Core/TaskStore.lua`:
   `{ kind = 'instance', instanceID, label }`. Validate the ID (positive integer).
   No data migration needed; old saved data simply has no such places.
3. **Where am I.** In `Locator.Here()`, read
   `local name, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()` (pcall
   and guard with SND.Values like the rest). Add `instanceID` (only when
   instanceType is 'party' or 'raid') to the snapshot.
4. **Matching.** `Core/Match.lua`: an `instance` place matches when
   `here.instanceID == place.instanceID`. Plus unit tests.
5. **Search.** `Locator.Places()` adds the instances with detail "Dungeon" or
   "Raid". `Core/Groups.lua` gives them their own section ("Dungeons and raids"),
   or a section per entrance zone if we have it.
6. **Quick choices.** While inside an instance, the Location dropdown offers
   "This dungeon" instead of zone/subzone/spot.
7. **Popup.** Entering an instance goes through a loading screen
   (PLAYER_ENTERING_WORLD), which already triggers an announcing check. Confirm
   it works and that zoning out and back in re-announces (current rule).

## Verify in game before building

- `/dump GetInstanceInfo()` inside a dungeon in Forever: does it return the
  instance ID as the 8th value, matching `Map.ID`?
- Does `GetRealZoneText()` inside return the AreaTable name ("The Stockade")?
- `C_Map.GetBestMapForUnit('player')` inside: nil? (Locator must cope.)
- Raids and dungeon difficulty: does Forever have them at all? Matching ignores difficulty.

## Done when

- Searching "stockade", "wailing", "molten" finds them, labelled Dungeon/Raid.
- A task pinned to The Stockade pops up after the loading screen into it.
- Unit tests for the new place kind and matching; a smoke step that enters an
  instance (fake `GetInstanceInfo`) and announces.
- README "Places" table and the note about dungeons updated.
