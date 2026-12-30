-- A task's locations. Plain Lua only.
--
-- A task is at `place` (with an optional `waypoint`), and can also be done at
-- each of `alsoAt`: { { place, waypoint? }, ... }. A location is either of
-- those, so the task itself is its own first location.
local _, ns = ...
ns = ns or {}

local Places = {}
ns.Places = Places

-- Every location of a task, first one first; empty when it has none.
function Places.Of(task)
    if type(task) ~= 'table' or type(task.place) ~= 'table' then return {} end
    local locations = { task }
    for _, location in ipairs(task.alsoAt or {}) do locations[#locations + 1] = location end
    return locations
end

-- Identifies a place among a task's locations: two places with the same key
-- are the same place, whatever their labels say.
function Places.Key(place)
    if place.kind == 'subzone' then return string.format('subzone:%s:%s', place.mapID, place.subzone) end
    if place.kind == 'spot' then
        return string.format('spot:%s:%.4f:%.4f:%s', place.mapID, place.x, place.y, place.radius)
    end
    if place.kind == 'any' then
        return 'any:' .. place.service .. (place.item and ':' .. place.item or '')
    end
    if place.kind == 'instance' then return string.format('instance:%s', place.instanceID) end
    return string.format('%s:%s', tostring(place.kind), tostring(place.mapID))
end

-- The location whose place has this key and its index, or nil.
function Places.Find(task, key)
    for index, location in ipairs(Places.Of(task)) do
        if Places.Key(location.place) == key then return location, index end
    end
end

return Places
