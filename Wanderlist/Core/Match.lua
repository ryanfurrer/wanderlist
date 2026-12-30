-- Decides which tasks belong to where the player is. Plain Lua only.
--
-- `here` is a location snapshot built by Locator.lua (or a test fixture):
--   {
--     mapID, zoneMapID, zone, subzone,
--     faction,                               -- 'Alliance' | 'Horde' | nil when unknown
--     instanceID,                            -- in a dungeon or raid, which has no maps: inChain is empty
--     inChain = { [mapID] = true },          -- player's map and every parent map
--     positionOn = function(mapID) -> x, y   -- player's 0..1 position on that map, or nil
--     yardsBetween = function(mapID, x1, y1, x2, y2) -> yards or nil
--   }
local _, ns = ...
ns = ns or {}

local Match = {}
ns.Match = Match
local Places, Services = ns.Places, ns.Services

-- Leaving a spot takes a little more distance than entering it, so standing on
-- the edge of the radius does not flicker in and out.
Match.SPOT_EXIT_FACTOR = 1.2

function Match.Visible(task, character)
    return task.owner == nil or task.owner == character
end

-- wasHere: whether this place matched on the previous check (for spot hysteresis).
function Match.IsAt(place, here, wasHere)
    if type(place) ~= 'table' or type(here) ~= 'table' or not here.inChain then return false end
    if place.kind == 'any' then
        for _, spot in ipairs(Services.Spots(place, here.faction)) do
            if Match.IsAt(spot, here, wasHere) then return true end
        end
        return false
    end
    if place.kind == 'instance' then return here.instanceID == place.instanceID end
    if not here.inChain[place.mapID] then return false end
    if place.kind == 'zone' then return true end
    if place.kind == 'subzone' then
        return here.subzone ~= nil and here.subzone ~= '' and here.subzone == place.subzone
    end
    if place.kind == 'spot' then
        if not here.positionOn or not here.yardsBetween then return false end
        local x, y = here.positionOn(place.mapID)
        if not x then return false end
        local yards = here.yardsBetween(place.mapID, x, y, place.x, place.y)
        if not yards then return false end
        local limit = place.radius * (wasHere and Match.SPOT_EXIT_FACTOR or 1)
        return yards <= limit
    end
    return false
end

-- The keys (Places.Key) of a task's locations that pass, as a set, or nil.
local function matching(task, passes)
    local keys
    for _, location in ipairs(Places.Of(task)) do
        local key = Places.Key(location.place)
        if passes(location.place, key) then
            keys = keys or {}
            keys[key] = true
        end
    end
    return keys
end

-- Open tasks, visible to `character`, with a location that matches `here`.
-- present: what this returned second last time (may be nil).
-- Also returns which locations matched: { [task id] = { [place key] = true } }.
function Match.TasksHere(tasks, here, character, present)
    local result, matched = {}, {}
    if not here then return result, matched end
    for _, task in ipairs(tasks) do
        if not task.done and Match.Visible(task, character) then
            local before = present and present[task.id] or {}
            local keys = matching(task, function(place, key) return Match.IsAt(place, here, before[key]) end)
            if keys then
                result[#result + 1] = task
                matched[task.id] = keys
            end
        end
    end
    return result, matched
end

-- Capital cities are their own zones in the game's map data, but on the map
-- they sit inside another zone. City map -> the zone around it.
Match.CITY_IN_ZONE = {
    [1453] = 1429, -- Stormwind City, in Elwynn Forest
    [1455] = 1426, -- Ironforge, in Dun Morogh
    [1457] = 1438, -- Darnassus, in Teldrassil
    [1454] = 1411, -- Orgrimmar, in Durotar
    [1456] = 1412, -- Thunder Bluff, in Mulgore
    [1458] = 1420, -- Undercity, in Tirisfal Glades
}

-- Whether a place is somewhere in a zone: the zone itself, one of its
-- subzones or spots, or a city inside it. (Zone, subzone and most spot places
-- keep the zone's map as their mapID.) Somewhere like "Any bank" counts only in
-- the bank's own zone, not in the zone around its city: that would come up in
-- half the world.
function Match.InZone(place, zoneMapID, faction)
    if type(place) ~= 'table' or zoneMapID == nil then return false end
    if place.kind == 'any' then return Services.InZone(place, zoneMapID, faction) ~= nil end
    return place.mapID == zoneMapID or Match.CITY_IN_ZONE[place.mapID] == zoneMapID
end

-- Open tasks, visible to `character`, elsewhere in the zone the player is in:
-- in another subzone, at a spot they're not at, or in a city inside the zone.
-- presentNow: the tasks that match `here`, by ID (those are left out).
-- Also returns the locations in the zone, like TasksHere, for every task that
-- has one: a task that's here too can have more of them elsewhere in the zone.
function Match.TasksNearby(tasks, here, character, presentNow)
    local result, inZone = {}, {}
    if not here or here.zoneMapID == nil then return result, inZone end
    for _, task in ipairs(tasks) do
        if not task.done and Match.Visible(task, character) then
            local keys = matching(task, function(place) return Match.InZone(place, here.zoneMapID, here.faction) end)
            if keys then
                inZone[task.id] = keys
                if not (presentNow and presentNow[task.id]) then result[#result + 1] = task end
            end
        end
    end
    return result, inZone
end

-- Whether any open spot task is on a map the player is currently inside, in
-- which case distance has to be polled (zone events don't fire for spots).
function Match.NeedsPolling(tasks, here, character)
    if not here or not here.inChain then return false end
    for _, task in ipairs(tasks) do
        if not task.done and Match.Visible(task, character) and matching(task, function(place)
            for _, spot in ipairs(Services.Spots(place, here.faction)) do
                if here.inChain[spot.mapID] then return true end
            end
            return false
        end) then
            return true
        end
    end
    return false
end

-- The IDs of the tasks with a location matched now that none of the earlier
-- checks (each { [task id] = { [place key] = true } }) had, in task order. So
-- going straight from one of a task's locations to another counts as arriving.
function Match.Arrivals(tasks, matched, ...)
    local arrived = {}
    for _, task in ipairs(tasks) do
        for key in pairs(matched[task.id]) do
            local known = false
            for index = 1, select('#', ...) do
                local before = select(index, ...)[task.id]
                known = known or (before ~= nil and before[key] == true)
            end
            if not known then
                arrived[#arrived + 1] = task.id
                break
            end
        end
    end
    return arrived
end

function Match.Describe(here)
    if not here then return '' end
    local zone, subzone = here.zone or '', here.subzone or ''
    if subzone ~= '' and subzone ~= zone then
        if zone ~= '' then return subzone .. ', ' .. zone end
        return subzone
    end
    return zone
end

return Match
