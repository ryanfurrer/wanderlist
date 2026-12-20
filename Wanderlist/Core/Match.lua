-- Decides which tasks belong to where the player is. Plain Lua only.
--
-- `here` is a location snapshot built by Locator.lua (or a test fixture):
--   {
--     mapID, zoneMapID, zone, subzone,
--     inChain = { [mapID] = true },          -- player's map and every parent map
--     positionOn = function(mapID) -> x, y   -- player's 0..1 position on that map, or nil
--     yardsBetween = function(mapID, x1, y1, x2, y2) -> yards or nil
--   }
local _, ns = ...
ns = ns or {}

local Match = {}
ns.Match = Match

-- Leaving a spot takes a little more distance than entering it, so standing on
-- the edge of the radius does not flicker in and out.
Match.SPOT_EXIT_FACTOR = 1.2

function Match.Visible(task, character)
    return task.owner == nil or task.owner == character
end

-- wasHere: whether this place matched on the previous check (for spot hysteresis).
function Match.IsAt(place, here, wasHere)
    if type(place) ~= 'table' or type(here) ~= 'table' or not here.inChain then return false end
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

-- Open tasks, visible to `character`, whose place matches `here`.
-- present: set of task IDs that matched last time (may be nil).
function Match.TasksHere(tasks, here, character, present)
    local result = {}
    if not here then return result end
    for _, task in ipairs(tasks) do
        if not task.done and task.place and Match.Visible(task, character)
            and Match.IsAt(task.place, here, present and present[task.id]) then
            result[#result + 1] = task
        end
    end
    return result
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
-- keep the zone's map as their mapID.)
function Match.InZone(place, zoneMapID)
    if type(place) ~= 'table' or zoneMapID == nil then return false end
    return place.mapID == zoneMapID or Match.CITY_IN_ZONE[place.mapID] == zoneMapID
end

-- Open tasks, visible to `character`, elsewhere in the zone the player is in:
-- in another subzone, at a spot they're not at, or in a city inside the zone.
-- presentNow: set of task IDs that match `here` (those are left out).
function Match.TasksNearby(tasks, here, character, presentNow)
    local result = {}
    if not here or here.zoneMapID == nil then return result end
    for _, task in ipairs(tasks) do
        if not task.done and task.place and not (presentNow and presentNow[task.id])
            and Match.Visible(task, character) and Match.InZone(task.place, here.zoneMapID) then
            result[#result + 1] = task
        end
    end
    return result
end

-- Whether any open spot task is on a map the player is currently inside, in
-- which case distance has to be polled (zone events don't fire for spots).
function Match.NeedsPolling(tasks, here, character)
    if not here or not here.inChain then return false end
    for _, task in ipairs(tasks) do
        local place = task.place
        if not task.done and place and place.kind == 'spot' and here.inChain[place.mapID]
            and Match.Visible(task, character) then
            return true
        end
    end
    return false
end

-- Compares this check's matches with the previous set.
-- Returns the new present-set and the IDs that just arrived, in task order.
function Match.Arrivals(previous, current)
    local present, arrived = {}, {}
    for _, task in ipairs(current) do
        present[task.id] = true
        if not (previous and previous[task.id]) then arrived[#arrived + 1] = task.id end
    end
    return present, arrived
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
