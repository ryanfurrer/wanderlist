-- Places found in many towns, such as banks. Plain Lua only; where they are is
-- Data/Services.lua.
--
-- A task pinned to { kind = 'any', service = 'bank', label } belongs at every
-- one of that service's spots that the player's faction can use.
local _, ns = ...
ns = ns or {}

local Services = {}
ns.Services = Services

Services.RADIUS = 40

function Services.Place(service)
    return { kind = 'any', service = service, label = ns.ServiceData[service].label }
end

-- Every exact point a place stands for, as spot places: itself for a spot,
-- each of a service's spots, none for anything else.
-- faction: 'Alliance', 'Horde', or nil when unknown (only spots open to both).
function Services.Spots(place, faction)
    if place.kind == 'spot' then return { place } end
    local spots = {}
    local service = place.kind == 'any' and ns.ServiceData[place.service]
    for _, spot in ipairs(service and service.spots or {}) do
        if spot.faction == nil or spot.faction == faction then
            spots[#spots + 1] = {
                kind = 'spot', mapID = spot.mapID, x = spot.x, y = spot.y, radius = Services.RADIUS,
                subzone = spot.name, label = service.spotLabel .. ', ' .. spot.name,
            }
        end
    end
    return spots
end

-- The service's spot in a zone, or nil.
function Services.InZone(place, zoneMapID, faction)
    if place.kind ~= 'any' then return nil end
    for _, spot in ipairs(Services.Spots(place, faction)) do
        if spot.mapID == zoneMapID then return spot end
    end
end

return Services
