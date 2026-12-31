-- Farming spots in the game: remembers where you loot materials, reads
-- GatherMate2's nodes when it's installed (all GatherMate2 calls are here), and
-- suggests zones for a task's item. Merging and ranking are Core/Farm.lua.
local _, ns = ...
local app, Kit, Farm = ns.app, ns.Kit, ns.Farm
local V = ns.SomethingNeedDoing.Values

local Farming = {}
ns.Farming = Farming

local LIMIT = 5
local AUTOMATIC = 3

local scope = app:Scope('farming')
local db = Farm.Normalize(nil)
local byID, mapIDs, looted = {}, {}, {}
for _, item in ipairs(ns.FarmingData.items) do byID[item.id] = item end
for _, zone in ipairs(ns.AreaData.zones) do mapIDs[zone.name] = zone.mapID end

local factions = {}
for name, faction in pairs(ns.FarmingData.factions) do factions[mapIDs[name]] = faction end

---------------------------------------------------------------- suggestions

local function friendly(mapID)
    local faction = ns.Locator.Faction()
    return not (factions[mapID] and faction) or factions[mapID] == faction
end

-- { { place, nodes }, ... } from GatherMate2's own and imported nodes.
local function mapped(item)
    local GatherMate = _G.GatherMate2
    if type(GatherMate) ~= 'table' or type(GatherMate.GetNodesForZone) ~= 'function' then return {} end
    local wanted, result = {}, {}
    for _, nodeID in ipairs(item.nodes) do wanted[nodeID] = true end
    for _, zone in ipairs(ns.AreaData.zones) do
        local nodes = 0
        local ok = friendly(zone.mapID) and pcall(function()
            for _, nodeID in GatherMate:GetNodesForZone(zone.mapID, item.nodeType, true) do
                if wanted[nodeID] then nodes = nodes + 1 end
            end
        end)
        local place = ok and nodes > 0 and ns.Locator.ZonePlaceFor(zone.mapID)
        if place then result[#result + 1] = { place = place, nodes = nodes } end
    end
    return result
end

local function listed(item)
    local result = {}
    for _, name in ipairs(item.zones) do
        local place = friendly(mapIDs[name]) and ns.Locator.ZonePlaceFor(mapIDs[name])
        if place then result[#result + 1] = { place = place, checked = item.checked } end
    end
    return result
end

-- Where to farm an item, best first: { { place, times?, subzone?, nodes? }, ... }
function Farming.Spots(itemID)
    local item = byID[itemID]
    return Farm.Suggest(Farm.Learned(db, itemID), item and mapped(item) or {}, item and listed(item) or {}, LIMIT)
end

-- Somewhere you looted an open farming goal's item that isn't one of its places.
function Farming.Offer(task)
    if task.done or not (task.item and ns.Views.Is(task, 'farming')) then return nil end
    return Farm.Offer(db, task.item.id, task, ns.hereState:Read().zone)
end

-- Why a spot is suggested, for its menu row.
function Farming.Reason(spot)
    if spot.times then
        local times = spot.times == 1 and 'looted once' or string.format('looted %d times', spot.times)
        return spot.subzone and times .. ', mostly in ' .. spot.subzone or times
    end
    if spot.nodes then
        return spot.nodes == 1 and '1 node in GatherMate2' or string.format('%d nodes in GatherMate2', spot.nodes)
    end
    return spot.checked and 'suggested' or 'a good spot in original WoW'
end

-- The places to give a new goal by itself: the best few known to be right in
-- this game (looted, on GatherMate2's map, or checked), or none.
function Farming.PlacesFor(text, item)
    local places = {}
    if not (item and Farm.Goal(text, { item })) then return places end
    for _, spot in ipairs(Farming.Spots(item.id)) do
        if #places < AUTOMATIC and (spot.times or spot.nodes or spot.checked) then places[#places + 1] = spot.place end
    end
    return places
end

-- The item in a typed goal ("Gather 40 Copper Ore"), or nil.
function Farming.ItemIn(text)
    local items = {}
    for _, item in ipairs(ns.FarmingData.items) do items[#items + 1] = item end
    for id, item in pairs(db.items) do
        if not byID[id] then items[#items + 1] = { id = id, name = item.name } end
    end
    return Farm.Goal(text, items)
end

---------------------------------------------------------------- learning

-- The game may not say what a slot's loot came from (GetLootSourceInfo isn't
-- in its documentation); then each opened loot window counts once.
local function sourceOf(slot)
    if type(GetLootSourceInfo) ~= 'function' then return nil end
    local ok, guid = pcall(GetLootSourceInfo, slot)
    return ok and V.Readable(guid) and type(guid) == 'string' and guid or nil
end

local function itemIn(slot)
    local ok, link = pcall(GetLootSlotLink, slot)
    local item = ok and V.Readable(link) and ns.Items.FromLink(link)
    return item and ns.Shopping.Matters(item.id) and item or nil
end

-- Whether this window's loot of an item was counted already. Closing a corpse
-- and opening it again shows what's left of the same loot.
local function firstTime(item, slot, counted)
    if counted[item.id] then return false end
    counted[item.id] = true
    local guid = sourceOf(slot)
    if not guid then return true end
    local key = guid .. ':' .. item.id
    if looted[key] or guid:find('^Item%-') then return false end
    looted[key] = true
    return true
end

local function learn(_, isFromItem)
    if not V.Readable(isFromItem) or isFromItem then return end
    local ok, slots = pcall(GetNumLootItems)
    local place, here = ns.Locator.Capture('zone'), ns.Locator.Here()
    if not (ok and V.Number(slots) and place) then return end
    local counted = {}
    for slot = 1, slots do
        local item = itemIn(slot)
        if item and firstTime(item, slot, counted) then
            Farm.Learn(db, item.id, item.name, place, here and here.subzone)
        end
    end
end

app:OnReady(function()
    local saved, err = Farm.Normalize(WanderlistLoot)
    if saved then
        db, WanderlistLoot = saved, saved
    else
        app.log:Error(err)
    end
    Kit.Check(scope:Event('LOOT_OPENED', learn))
end)
