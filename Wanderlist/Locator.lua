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

local function areaName(areaID)
    if not (V.Number(areaID) and areaID > 0 and C_Map and C_Map.GetAreaInfo) then return '' end
    return readableString(call(C_Map.GetAreaInfo, areaID))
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

local function instanceName(instance)
    local localized = areaName(instance.areaID)
    return localized ~= '' and localized or instance.name
end

-- The dungeon or raid the player is in, named as the location search names it:
--   { instanceID, kind = 'dungeon' | 'raid', name }, or nil anywhere else.
function Locator.Instance()
    local name, instanceType, _, _, _, _, _, instanceID = call(GetInstanceInfo)
    if instanceType ~= 'party' and instanceType ~= 'raid' then return nil end
    if not V.Number(instanceID) then return nil end
    for _, known in ipairs(ns.AreaData and ns.AreaData.instances or {}) do
        if known.instanceID == instanceID then
            return { instanceID = instanceID, kind = known.kind, name = instanceName(known) }
        end
    end
    name = readableString(name)
    if name == '' then return nil end
    return { instanceID = instanceID, kind = instanceType == 'raid' and 'raid' or 'dungeon', name = name }
end

local function instancePlace(instanceID, name)
    return { kind = 'instance', instanceID = instanceID, label = name }
end

-- 'Alliance' or 'Horde', or nil while the game hasn't said.
function Locator.Faction()
    local faction = readableString(call(UnitFactionGroup, 'player'))
    return (faction == 'Alliance' or faction == 'Horde') and faction or nil
end

function Locator.Here()
    local instance = Locator.Instance()
    if instance then
        return {
            faction = Locator.Faction(),
            instanceID = instance.instanceID, instanceKind = instance.kind,
            zone = instance.name, subzone = GetSubZoneText and readableString(GetSubZoneText()) or '',
            chain = {}, inChain = {},
        }
    end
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
        faction = Locator.Faction(),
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
-- isn't in a named subzone. In a dungeon or raid, it's always that dungeon or
-- raid. Returns place or nil, reason.
function Locator.Capture(kind, radius)
    local here = Locator.Here()
    if not here then return nil, "Your location isn't available right now." end
    if here.instanceID then return instancePlace(here.instanceID, here.zone) end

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

-- The zone place for a zone's map ID, named in the client's language, or nil
-- when the game has no such map.
function Locator.ZonePlaceFor(mapID)
    local info = mapInfo(mapID)
    local name = info and readableString(info.name) or ''
    return name ~= '' and Locator.ZonePlace({ mapID = mapID, name = name }) or nil
end

local function copy(place)
    local result = {}
    for key, value in pairs(place) do result[key] = value end
    return result
end

-- Search entries for every zone, subzone, dungeon and raid (Data/Areas.lua,
-- generated from the client's tables), named in the client's language where the game can tell us:
-- zones via C_Map.GetMapInfo, subzones via C_Map.GetAreaInfo. City districts
-- have no area ID and keep their English name. Built once per session.
--   { name, detail, zone = true|nil, instance = true|nil, service = true|nil, aliases, place }
-- What a service's place does, for the location search. item: for a vendor
-- that must sell it.
function Locator.ServiceDetail(service, item)
    local data = ns.ServiceData[service]
    if not data.learned then return 'Reminds you at every ' .. data.spotLabel:lower() .. ' you can use' end
    local known = #ns.Services.Spots(ns.Services.Place(service, item), Locator.Faction())
    if data.spots then return string.format('Reminds you at the %d Wanderlist knows, and any you open', known) end
    if known == 0 then
        return "No vendor you've opened sells it. Open one that does, and Wanderlist remembers it."
    end
    return known == 1 and "Reminds you at the one you've opened" or string.format("Reminds you at the %d you've opened", known)
end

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
                local localized = areaName(areaID)
                if localized ~= '' then name = localized end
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
    for _, instance in ipairs(ns.AreaData and ns.AreaData.instances or {}) do
        local name = instanceName(instance)
        entries[#entries + 1] = {
            name = name, detail = instance.kind == 'raid' and 'Raid' or 'Dungeon',
            instance = true, aliases = instance.aliases,
            place = instancePlace(instance.instanceID, name),
        }
    end
    for _, service in ipairs(ns.Services.List()) do
        local data = ns.ServiceData[service]
        entries[#entries + 1] = {
            name = data.label, detail = '', service = true,
            aliases = data.aliases, place = ns.Services.Place(service),
        }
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
        local detail = entry.service and Locator.ServiceDetail(entry.place.service) or entry.detail
        result[index] = { name = entry.name, detail = detail, zone = entry.zone, place = copy(entry.place) }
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

-- Places the world map pin at x, y (0..1) on mapID and tracks it, like
-- Ctrl-clicking the map and then clicking the pin. Returns true, or nil and why.
function Locator.SetMapPin(mapID, x, y)
    local ready = C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates
    if not ready then return nil, "Map pins aren't available in this client." end
    if C_Map.CanSetUserWaypointOnMap and not call(C_Map.CanSetUserWaypointOnMap, mapID) then
        return nil, "The game doesn't allow a map pin on that map."
    end
    local point = call(UiMapPoint.CreateFromCoordinates, mapID, x, y)
    if not (point and call(C_Map.SetUserWaypoint, point)) then
        return nil, "The game didn't place the map pin."
    end
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        call(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
    end
    return true
end

local function worldPoint(mapID, x, y)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local continent, world = call(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x, y))
    if not V.Number(continent) or type(world) ~= 'table' then return nil end
    local ok, wx, wy = pcall(world.GetXY, world)
    if ok and V.Number(wx) and V.Number(wy) then return continent, wx, wy end
end

-- The spot nearest the player, among those on the same continent, or nil.
function Locator.Nearest(spots)
    local here = Locator.Here()
    local mapID = here and here.zoneMapID
    if not mapID then return nil end
    local x, y = positionOn(mapID)
    local continent, px, py
    if x then continent, px, py = worldPoint(mapID, x, y) end
    local nearest, best
    for _, spot in ipairs(spots) do
        local away
        if spot.mapID == mapID then
            away = x and yardsBetween(mapID, x, y, spot.x, spot.y) or 0
        elseif continent then
            local other, sx, sy = worldPoint(spot.mapID, spot.x, spot.y)
            if other == continent then away = distance(px, py, sx, sy) end
        end
        if away and (not best or away < best) then nearest, best = spot, away end
    end
    return nearest
end

---------------------------------------------------------------- map icons and map clicks
-- For the icons on the world map and minimap (UI/MapPins.lua) and for adding
-- a task by Alt-clicking a map.

local function inUnit(value) return V.Number(value) and value >= 0 and value <= 1 end

-- The zone a map belongs to: itself, or the nearest zone above it (a city or
-- an inn's map belongs to its zone). Returns mapID, name, or nil.
local function zoneOf(mapID)
    local id = mapID
    for _ = 1, MAX_DEPTH do
        if not (V.Number(id) and id > 0) then return nil end
        local info = mapInfo(id)
        if not info then return nil end
        if info.mapType == ZONE then return id, readableString(info.name) end
        id = info.parentMapID
    end
end

-- Whether mapID is a zone or something inside one (a city, an inn's map),
-- rather than a continent or the world.
function Locator.IsZoneMap(mapID)
    local info = mapInfo(mapID)
    return info ~= nil and V.Number(info.mapType) and info.mapType >= ZONE or false
end

-- The zone place for the zone mapID belongs to, or nil.
function Locator.ZonePlaceOf(mapID)
    local zoneID, zoneName = zoneOf(mapID)
    if not zoneID or not zoneName or zoneName == '' then return nil end
    return { kind = 'zone', mapID = zoneID, zone = zoneName, label = zoneName }
end

-- A spot place at x, y (0..1) on mapID. note (optional) starts its label,
-- as in "Turn in, Elwynn Forest (42.0, 65.0)".
function Locator.Spot(mapID, x, y, radius, note)
    local _, zoneName = zoneOf(mapID)
    if not zoneName or zoneName == '' then
        local info = mapInfo(mapID)
        zoneName = info and readableString(info.name) or ''
    end
    if zoneName == '' then zoneName = 'Map' end
    local label = string.format('%s (%.1f, %.1f)', zoneName, x * 100, y * 100)
    if note then label = note .. ', ' .. label end
    return { kind = 'spot', mapID = mapID, zone = zoneName, x = x, y = y, radius = radius or 40, label = label }
end

-- The middle of a zone or city as drawn on a map that shows it whole (its
-- continent, or the zone a city sits in), or nil.
function Locator.CenterOn(childMapID, mapID)
    if childMapID == mapID or not (C_Map and C_Map.GetMapRectOnMap) then return nil end
    local minX, maxX, minY, maxY = call(C_Map.GetMapRectOnMap, childMapID, mapID)
    if not (V.Number(minX) and V.Number(maxX) and V.Number(minY) and V.Number(maxY)) then return nil end
    if maxX <= minX or maxY <= minY then return nil end
    -- A map that only overlaps this one (a parent, a neighbor) isn't on it.
    local SLACK = 0.02
    if minX < -SLACK or maxX > 1 + SLACK or minY < -SLACK or maxY > 1 + SLACK then return nil end
    return (minX + maxX) / 2, (minY + maxY) / 2
end

-- A spot's point on another map (one that contains it, or that it contains),
-- or nil when it doesn't fall on that map.
function Locator.SpotOn(place, mapID)
    if place.mapID == mapID then return place.x, place.y end
    if not (C_Map and C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return nil end
    local continent, world = call(C_Map.GetWorldPosFromMapPos, place.mapID, CreateVector2D(place.x, place.y))
    if not V.Number(continent) or type(world) ~= 'table' then return nil end
    local _, position = call(C_Map.GetMapPosFromWorldPos, continent, world, mapID)
    if type(position) ~= 'table' or not V.Readable(position) then return nil end
    local ok, x, y = pcall(position.GetXY, position)
    if ok and inUnit(x) and inUnit(y) then return x, y end
end

-- Subzones on a zone's map, found by asking the game which explored areas lie
-- under a grid of points (it has no other way to say where a subzone is):
--   { [name] = { x, y, size } }, x/y a point inside it near its middle, size
-- the number of grid points it covers. Unexplored subzones aren't known.
-- Kept per map until Locator.ForgetExplored (on exploring somewhere new).
local GRID = 48
local explored = {}
function Locator.Subzones(mapID)
    if explored[mapID] then return explored[mapID] end
    local result = {}
    local lookup = C_MapExplorationInfo and C_MapExplorationInfo.GetExploredAreaIDsAtPosition
    if type(lookup) ~= 'function' or not CreateVector2D then return result end
    local areas = {}
    for i = 0, GRID - 1 do
        for j = 0, GRID - 1 do
            local x, y = (i + 0.5) / GRID, (j + 0.5) / GRID
            local ids = call(lookup, mapID, CreateVector2D(x, y))
            if type(ids) == 'table' and V.Readable(ids) then
                for _, id in ipairs(ids) do
                    if V.Number(id) then
                        local area = areas[id]
                        if not area then
                            area = { sx = 0, sy = 0, points = {} }
                            areas[id] = area
                        end
                        area.sx, area.sy = area.sx + x, area.sy + y
                        area.points[#area.points + 1] = { x, y }
                    end
                end
            end
        end
    end
    for id, area in pairs(areas) do
        local name = areaName(id)
        if name ~= '' and not result[name] then
            -- The grid point nearest the middle, so a curved subzone's icon
            -- still lands inside it.
            local count = #area.points
            local cx, cy = area.sx / count, area.sy / count
            local best, bestDistance
            for _, point in ipairs(area.points) do
                local d = (point[1] - cx) ^ 2 + (point[2] - cy) ^ 2
                if not bestDistance or d < bestDistance then best, bestDistance = point, d end
            end
            result[name] = { best[1], best[2], count }
        end
    end
    explored[mapID] = result
    return result
end

function Locator.ForgetExplored()
    explored = {}
end

-- The place for an Alt-click at x, y (0..1) on mapID:
--   * on a continent: the zone there;
--   * on a zone (or a city, or an inn's map): the subzone there, if you've
--     explored it (the smallest, where subzones nest), else a spot.
-- Returns place or nil, reason.
function Locator.PlaceAt(mapID, x, y, radius)
    local info = mapInfo(mapID)
    if not info or not inUnit(x) or not inUnit(y) then return nil, "That map isn't available." end
    if V.Number(info.mapType) and info.mapType < ZONE then
        local child = C_Map and call(C_Map.GetMapInfoAtPosition, mapID, x, y)
        local zoneID, zoneName
        if type(child) == 'table' and V.Number(child.mapID) and child.mapID ~= mapID then
            zoneID, zoneName = zoneOf(child.mapID)
        end
        if not zoneID or zoneName == '' then return nil, 'Alt-click inside a zone to add a task there.' end
        return { kind = 'zone', mapID = zoneID, zone = zoneName, label = zoneName }
    end

    local zoneID, zoneName = zoneOf(mapID)
    if not zoneID or zoneName == '' then zoneID, zoneName = mapID, readableString(info.name) end
    local lookup = C_MapExplorationInfo and C_MapExplorationInfo.GetExploredAreaIDsAtPosition
    local ids = type(lookup) == 'function' and CreateVector2D and call(lookup, mapID, CreateVector2D(x, y))
    if type(ids) == 'table' and V.Readable(ids) then
        local sizes = Locator.Subzones(mapID)
        local best, bestSize
        for _, id in ipairs(ids) do
            local name = areaName(id)
            if name ~= '' and name ~= zoneName then
                local size = sizes[name] and sizes[name][3] or math.huge
                if not bestSize or size < bestSize then best, bestSize = name, size end
            end
        end
        if best then
            return {
                kind = 'subzone', mapID = zoneID, zone = zoneName, subzone = best,
                label = best .. ', ' .. zoneName,
            }
        end
    end
    return Locator.Spot(mapID, x, y, radius)
end

-- What the minimap shows, for Core/Pins.lua's minimap math: the player's zone
-- map and position on it, its size in yards, the minimap's radius in yards,
-- and which way the player faces if the minimap turns with them. nil where
-- the game won't say (inside instances, say).
function Locator.MinimapView()
    local here = Locator.Here()
    if not (here and here.zoneMapID) then return nil end
    local mapID = here.zoneMapID
    local x, y = positionOn(mapID)
    if not x then return nil end
    if not (C_Map and C_Map.GetMapWorldSize) then return nil end
    local width, height = call(C_Map.GetMapWorldSize, mapID)
    if not (V.Number(width) and V.Number(height) and width > 0 and height > 0) then return nil end
    local radius = C_Minimap and call(C_Minimap.GetViewRadius)
    if not (V.Number(radius) and radius > 0) then return nil end
    local getCVar = (C_CVar and C_CVar.GetCVar) or GetCVar
    local facing
    if call(getCVar, 'rotateMinimap') == '1' then
        facing = call(GetPlayerFacing)
        if not V.Number(facing) then return nil end
    end
    return { mapID = mapID, x = x, y = y, width = width, height = height, radius = radius, facing = facing }
end
