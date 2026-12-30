-- Places found in many towns, such as banks. Plain Lua only; where they are is
-- Data/Services.lua.
--
-- A task pinned to { kind = 'any', service = 'bank', label } belongs at every
-- one of that service's spots that the player's faction can use. A `learned`
-- service (vendors) also has the ones you've opened, from Core/Vendors.lua; with
-- `forItem`, its place also has the item it must sell: { ..., item = itemID }.
local _, ns = ...
ns = ns or {}

local Services = {}
ns.Services = Services

Services.RADIUS = 40

function Services.Place(service, item)
    return { kind = 'any', service = service, label = ns.ServiceData[service].label, item = item }
end

-- The services in the order they're offered; the ones for an item only with one.
function Services.List(item)
    local list = {}
    for service, data in pairs(ns.ServiceData) do
        if item or not data.forItem then list[#list + 1] = service end
    end
    table.sort(list, function(a, b) return ns.ServiceData[a].order < ns.ServiceData[b].order end)
    return list
end

-- The learned spots for a place: { { mapID, x, y, name, label, faction? }, ... }.
-- Vendors.lua replaces this once your vendors are loaded.
function Services.Learned() return {} end

-- Built-in and learned, without a vendor twice: where you found one wins.
local function known(place)
    local service = ns.ServiceData[place.service]
    if not service then return {} end
    if not service.learned then return service.spots end
    local list, seen = {}, {}
    for _, spots in ipairs({ Services.Learned(place), service.spots or {} }) do
        for _, spot in ipairs(spots) do
            local key = spot.mapID .. ':' .. spot.label
            if not seen[key] then
                seen[key] = true
                list[#list + 1] = spot
            end
        end
    end
    return list
end

-- Every exact point a place stands for, as spot places: itself for a spot,
-- each of a service's spots, none for anything else.
-- faction: 'Alliance', 'Horde', or nil when unknown (only spots open to both).
function Services.Spots(place, faction)
    if place.kind == 'spot' then return { place } end
    local spots = {}
    local service = place.kind == 'any' and ns.ServiceData[place.service]
    for _, spot in ipairs(service and known(place) or {}) do
        if spot.faction == nil or spot.faction == faction then
            spots[#spots + 1] = {
                kind = 'spot', mapID = spot.mapID, x = spot.x, y = spot.y, radius = Services.RADIUS,
                subzone = spot.name, label = (spot.label or service.spotLabel) .. ', ' .. spot.name,
            }
        end
    end
    return spots
end

-- The service's spots in a zone.
function Services.AllInZone(place, zoneMapID, faction)
    local spots = {}
    for _, spot in ipairs(place.kind == 'any' and Services.Spots(place, faction) or {}) do
        if spot.mapID == zoneMapID then spots[#spots + 1] = spot end
    end
    return spots
end

-- The first of them, or nil.
function Services.InZone(place, zoneMapID, faction)
    return Services.AllInZone(place, zoneMapID, faction)[1]
end

return Services
