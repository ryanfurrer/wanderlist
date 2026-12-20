# Plan: farming goals ("gather 40 Copper Ore")

Status: idea, for discussion (raised 2026-12-20). Nothing built yet.

## The idea

A task that's a target, not a chore: "Copper Ore, 12/40". Wanderlist finds
where that material comes from and adds a task at each of the best places to
farm it, so the popup tells you when you're in one. When your bags reach the
target, the place tasks go away and the goal is done.

## What the game gives us

- **Counting** is easy: `C_Item.GetItemCount(itemID, includeBank)`, rechecked on
  `BAG_UPDATE_DELAYED`. Item names and icons come from `C_Item.GetItemInfo` /
  `Item:CreateFromItemID` (async, so the goal may show "Loading..." for a moment).
- **Where things are** is the hard part. The client has no spawn data: ore,
  herbs and mobs are placed by the server. So locations must come from
  another addon, or from what you've gathered yourself.

## Where the places could come from

Ranked by how much they depend on other people's addons:

1. **Learned from you (built in).** On `LOOT_READY`/`LOOT_OPENED`, note the
   item IDs looted and where you were (Locator already knows the zone,
   subzone and coordinates). Over time Wanderlist knows your own farming
   spots for each item. No dependency, and works for mob drops (cloth,
   leather, meat) too, which no gathering addon covers. Weak on day one: it only
   knows places you've already looted.
2. **GatherMate2 (optional).** Stores herb, mining, fishing and gas node
   positions per zone, from your own gathering plus optional imported data
   packs. We'd ask it for nodes of the right type in each zone, count them per
   zone/subzone, and suggest the densest few. Needs a small table from
   material to node names (Copper Ore comes from Copper Vein, and so on). Things to
   verify first: that GatherMate2 runs in WoW Forever, and its current
   public API (node lookups per zone and type) and node IDs.
3. **Routes (optional, with GatherMate2).** Has whole farming loops per zone;
   a route could become one task for the zone with "follow your Copper route"
   in its note.
4. **Picked by hand.** Always available: the goal's menu gets "Add a farming
   spot..." using the existing place picker, the same as any task.

1 and 4 need nothing outside Wanderlist. 2 and 3 are adapters, loaded only when
those addons are present (`## OptionalDeps`).

## Shape in the code

- **TaskStore:** a goal is a task with `goal = { item = id, count = n }`.
  Its place tasks carry `goalOf = <goal task id>`, so they're removed together.
  New fields mean a `VERSION` bump plus a migration test (Normalize keeps
  unknown fields out today).
- **Core/Farm.lua (plain Lua, unit-tested):** ranks candidate points into
  places: group by zone/subzone, score by count (and recency for learned
  spots), keep the top N.
- **Farm.lua:** all `C_Item` and loot calls, item counting, and the
  done/cleanup rules (like Quests.lua for quests).
- **Integrations/GatherMate2.lua:** one file per outside addon, each
  returning candidate points `{ mapID, x, y, weight }` for an item, so Core
  doesn't care where they came from.
- **UI:** "New farming goal..." in the list's add form (item by name, link,
  or Shift-click from bags; target count), progress on the row
  ("12/40"), and the place tasks indented under it or shown in its tooltip.

## Questions for you

1. When the target is reached, should the goal **tick off** (like a turned-in
   quest) or **disappear**? And should the place tasks always disappear?
2. Count the **bank** too, or only bags?
3. Which of these do you actually run in WoW Forever: GatherMate2, Routes,
   TomTom, HandyNotes, an auction addon? That decides which adapter comes first.
4. Is "learn from what I loot" enough to start, with GatherMate2 later? It
   ships with no dependencies, but it's empty until you've farmed once.

## Other integrations worth a look

- **TomTom:** "Set waypoint" in a spot task's menu (TomTom:AddWaypoint), and the
  arrow points to it. Small and self-contained.
- **Tracked recipes:** the game's tracked profession recipes list their
  reagents; "Add missing reagents as farming goals" would chain into the
  above. Check that `C_TradeSkillUI` recipe tracking exists in Forever.
- **Auction addons (Auctionator, TSM):** "Buy 20 Silk Cloth" tasks in the
  Auction House zone that tick off when the count is reached, the same counting
  as farming goals.
- **LibDataBroker:** a broker feed ("3 here, 12 open") for Titan Panel,
  ChocolateBar and the like.
