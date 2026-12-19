-- Reads the player's location from the game and builds the `here` snapshot
-- that Core/Match.lua understands. All C_Map access lives in this file.
local _, ns = ...
local V = ns.SomethingNeedDoing.Values

local Locator = {}
ns.Locator = Locator

local ZONE = (Enum and Enum.UIMapType and Enum.UIMapType.Zone) or 3
local CONTINENT = (Enum and Enum.UIMapType and Enum.UIMapType.Continent) or 2
local MAX_DEPTH = 12

-- pcall a native function that may be missing; returns its results or nil.
local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local results = { pcall(fn, ...) }
    if not results[1] then return nil end
    return unpack(results, 2)
end

local function mapInfo(mapID)
    if not (C_Map and C_Map.GetMapInfo) then return nil end
    local ok, info = pcall(C_Map.GetMapInfo, mapID)
    if ok and type(info) == 'table' then return info end
end

local function readableString(value)
    return V.Readable(value) and type(value) == 'string' and value or ''
end

-- Player's 0..1 position on a map, or nil (e.g. inside instances).
local function positionOn(mapID)
    if not (C_Map and C_Map.GetPlayerMapPosition) then return nil end
    local ok, position = pcall(C_Map.GetPlayerMapPosition, mapID, 'player')
    if not ok or not position or not V.Readable(position) then return nil end
    local readOK, x, y = pcall(position.GetXY, position)
    if not readOK or not V.Number(x) or not V.Number(y) then return nil end
    if x == 0 and y == 0 then return nil end
    return x, y
end

local function distance(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

-- Distance in yards between two 0..1 points on the same map.
local function yardsBetween(mapID, x1, y1, x2, y2)
    if C_Map and C_Map.GetMapWorldSize then
        local ok, width, height = pcall(C_Map.GetMapWorldSize, mapID)
        if ok and V.Number(width) and V.Number(height) and width > 0 and height > 0 then
            return distance(x1 * width, y1 * height, x2 * width, y2 * height)
        end
    end
    if C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
        local ok1, continent1, world1 = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x1, y1))
        local ok2, continent2, world2 = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x2, y2))
        if ok1 and ok2 and world1 and world2 and continent1 == continent2 then
            local ax, ay = world1:GetXY()
            local bx, by = world2:GetXY()
            if V.Number(ax) and V.Number(ay) and V.Number(bx) and V.Number(by) then
                return distance(ax, ay, bx, by)
            end
        end
    end
    return nil
end

function Locator.Here()
    if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
    local ok, best = pcall(C_Map.GetBestMapForUnit, 'player')
    if not ok or not V.Number(best) then return nil end

    local chain, inChain = {}, {}
    local zoneMapID, zoneName
    local mapID = best
    while V.Number(mapID) and mapID > 0 and not inChain[mapID] and #chain < MAX_DEPTH do
        chain[#chain + 1] = mapID
        inChain[mapID] = true
        local info = mapInfo(mapID)
        if not info then break end
        if not zoneMapID and info.mapType == ZONE then
            zoneMapID, zoneName = mapID, readableString(info.name)
        end
        mapID = info.parentMapID
    end
    if not zoneMapID then
        local info = mapInfo(best)
        zoneMapID, zoneName = best, info and readableString(info.name) or ''
    end
    if zoneName == '' and GetRealZoneText then zoneName = readableString(GetRealZoneText()) end

    return {
        mapID = best,
        zoneMapID = zoneMapID,
        zone = zoneName,
        subzone = GetSubZoneText and readableString(GetSubZoneText()) or '',
        chain = chain,
        inChain = inChain,
        positionOn = positionOn,
        yardsBetween = yardsBetween,
    }
end

local function hasSubzone(here)
    return here.subzone ~= '' and here.subzone ~= here.zone
end

-- Builds a place for the player's current location.
-- kind: 'zone' | 'subzone' | 'spot'. Subzone falls back to zone when the player
-- isn't in a named subzone. Returns place or nil, reason.
function Locator.Capture(kind, radius)
    local here = Locator.Here()
    if not here then return nil, "Your location isn't available right now." end

    if kind == 'spot' then
        -- Prefer zone coordinates (what players read off the map), then any parent/child map.
        local candidates = { here.zoneMapID }
        for _, mapID in ipairs(here.chain) do candidates[#candidates + 1] = mapID end
        for _, mapID in ipairs(candidates) do
            local x, y = positionOn(mapID)
            if x then
                local name = hasSubzone(here) and here.subzone or here.zone
                return {
                    kind = 'spot', mapID = mapID, zone = here.zone,
                    subzone = hasSubzone(here) and here.subzone or nil,
                    x = x, y = y, radius = radius or 40,
                    label = string.format('%s (%.1f, %.1f)', name, x * 100, y * 100),
                }
            end
        end
        return nil, "Your exact position isn't available here. Try pinning to the zone instead."
    end

    if kind == 'subzone' and hasSubzone(here) then
        return {
            kind = 'subzone', mapID = here.zoneMapID, zone = here.zone, subzone = here.subzone,
            label = here.subzone .. ', ' .. here.zone,
        }
    end

    if here.zone == '' then return nil, "This place doesn't have a name to pin to." end
    return { kind = 'zone', mapID = here.zoneMapID, zone = here.zone, label = here.zone }
end

local function children(mapID, mapType)
    if not (C_Map and C_Map.GetMapChildrenInfo) then return {} end
    local list = call(C_Map.GetMapChildrenInfo, mapID, mapType, true)
    return type(list) == 'table' and list or {}
end

local function byName(a, b) return a.name < b.name end

-- Every zone the client knows, grouped by continent:
--   { { mapID, name, zones = { { mapID, name }, ... } }, ... }
-- Built once per session (the map tree doesn't change while playing).
local zoneCache
function Locator.Zones()
    if zoneCache then return zoneCache end
    local roots = {}
    local here = Locator.Here()
    if here and #here.chain > 0 then roots[#roots + 1] = here.chain[#here.chain] end
    local fallback = C_Map and call(C_Map.GetFallbackWorldMapID)
    if V.Number(fallback) then roots[#roots + 1] = fallback end

    local continents, seenContinent = {}, {}
    local function addContinent(mapID, name)
        name = readableString(name)
        if V.Number(mapID) and name ~= '' and not seenContinent[mapID] then
            seenContinent[mapID] = true
            continents[#continents + 1] = { mapID = mapID, name = name }
        end
    end
    for _, root in ipairs(roots) do
        local info = mapInfo(root)
        if info and info.mapType == CONTINENT then addContinent(root, info.name) end
        for _, child in ipairs(children(root, CONTINENT)) do
            if type(child) == 'table' then addContinent(child.mapID, child.name) end
        end
    end

    local result = {}
    for _, continent in ipairs(continents) do
        local zones, seenZone = {}, {}
        for _, child in ipairs(children(continent.mapID, ZONE)) do
            local name = type(child) == 'table' and readableString(child.name) or ''
            if name ~= '' and V.Number(child.mapID) and not seenZone[child.mapID] then
                seenZone[child.mapID] = true
                zones[#zones + 1] = { mapID = child.mapID, name = name }
            end
        end
        if #zones > 0 then
            table.sort(zones, byName)
            continent.zones = zones
            result[#result + 1] = continent
        end
    end
    table.sort(result, byName)
    if #result > 0 then zoneCache = result end
    return result
end

function Locator.ZonePlace(zone)
    return { kind = 'zone', mapID = zone.mapID, zone = zone.name, label = zone.name }
end

local function copy(place)
    local result = {}
    for key, value in pairs(place) do result[key] = value end
    return result
end

-- Search entries for every zone and subzone (Data/Areas.lua, generated from the
-- client's tables), named in the client's language where the game can tell us:
-- zones via C_Map.GetMapInfo, subzones via C_Map.GetAreaInfo. City districts
-- have no area ID and keep their English name. Built once per session.
--   { name, detail, zone = true|nil, place }
local placeIndex
function Locator.Places()
    if placeIndex then return placeIndex end
    local continentOf, fallbackZones = {}, {}
    for _, continent in ipairs(Locator.Zones()) do
        for _, zone in ipairs(continent.zones) do
            continentOf[zone.mapID] = continent.name
            fallbackZones[#fallbackZones + 1] = zone
        end
    end

    local entries, seenZone = {}, {}
    local function addZone(mapID, englishName)
        local info = mapInfo(mapID)
        local name = info and readableString(info.name) or ''
        if name == '' then name = englishName end
        seenZone[mapID] = true
        entries[#entries + 1] = {
            name = name, detail = continentOf[mapID] or 'Zone', zone = true,
            place = { kind = 'zone', mapID = mapID, zone = name, label = name },
        }
        return name
    end

    local data = ns.AreaData and ns.AreaData.zones or {}
    for _, zone in ipairs(data) do
        if not seenZone[zone.mapID] then
            local zoneName = addZone(zone.mapID, zone.name)
            local seenSub = {}
            for _, sub in ipairs(zone.subzones) do
                local areaID, name = sub[1], sub[2]
                if areaID > 0 and C_Map and C_Map.GetAreaInfo then
                    local localized = readableString(call(C_Map.GetAreaInfo, areaID))
                    if localized ~= '' then name = localized end
                end
                if name ~= zoneName and not seenSub[name] then
                    seenSub[name] = true
                    entries[#entries + 1] = {
                        name = name, detail = zoneName,
                        place = {
                            kind = 'subzone', mapID = zone.mapID, zone = zoneName, subzone = name,
                            label = name .. ', ' .. zoneName,
                        },
                    }
                end
            end
        end
    end
    -- Zones the client knows that the data file doesn't (e.g. after a patch).
    for _, zone in ipairs(fallbackZones) do
        if not seenZone[zone.mapID] then addZone(zone.mapID, zone.name) end
    end

    placeIndex = ns.Search.Prepare(entries)
    return placeIndex
end

-- The zone place for a zone's name, as the location search gives it, or nil.
function Locator.ZonePlaceNamed(name)
    if type(name) ~= 'string' or name == '' then return nil end
    for _, entry in ipairs(Locator.Places()) do
        if entry.zone and entry.name == name then return copy(entry.place) end
    end
    return nil
end

function Locator.Search(query, limit)
    local result = {}
    for index, entry in ipairs(ns.Search.Find(Locator.Places(), query, limit)) do
        result[index] = { name = entry.name, detail = entry.detail, zone = entry.zone, place = copy(entry.place) }
    end
    return result
end

-- The world map pin (the waypoint placed by Ctrl-clicking the map) as a spot.
function Locator.MapPin(radius)
    if not (C_Map and C_Map.GetUserWaypoint) then
        return nil, "Map pins aren't available in this client."
    end
    local point = call(C_Map.GetUserWaypoint)
    local missing = 'No map pin set. Ctrl-click a spot on the world map to place one.'
    if type(point) ~= 'table' or not V.Readable(point) then return nil, missing end
    local mapID, position = point.uiMapID, point.position
    if not V.Number(mapID) or type(position) ~= 'table' then return nil, missing end
    local ok, x, y = pcall(position.GetXY, position)
    if not ok or not V.Number(x) or not V.Number(y) then return nil, missing end
    local info = mapInfo(mapID)
    local name = info and readableString(info.name) or ''
    if name == '' then name = 'Map pin' end
    return {
        kind = 'spot', mapID = mapID, zone = name, x = x, y = y, radius = radius or 40,
        label = string.format('%s (%.1f, %.1f)', name, x * 100, y * 100),
    }
end
