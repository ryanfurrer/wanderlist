-- Which map icons to show for which tasks, and the minimap's geometry.
-- Plain Lua only: the map lookups come in as functions from Locator.lua.
local _, ns = ...
ns = ns or {}

local Pins = {}
ns.Pins = Pins
local Places, Groups, Services = ns.Places, ns.Groups, ns.Services

local function visible(task, character)
    return task.owner == nil or task.owner == character
end

-- Icons for the map `mapID`, one per place with open tasks:
--   * Tasks for a zone or city that sits inside this map (a continent, or a
--     zone with a city in it) share one icon at its middle.
--   * On a zone's own map: one icon per subzone, at its middle, and one per
--     spot. Tasks for the whole zone have no point of their own, so none.
--   * A quest's task at a spot (where you turn it in) is where the game
--     shows the quest's own icon, so it's kind 'quest': the map draws a small
--     badge beside the game's icon instead of covering it.
-- lookup (from Locator):
--   childCenter(zoneMapID) -> x, y | nil   the middle of that zone on this map
--   subzoneCenter(subzone) -> x, y | nil   the middle of a subzone of this map
--   spotOn(place) -> x, y | nil            a spot's point on this map
--   faction                                the player's, for banks and such
-- A task with several locations has an icon at each. Dungeons and raids aren't
-- on any map, so they have none. "Any bank" has one at each bank on a zone's
-- own map, and none on a continent: it would fill it.
-- Returns { { key, kind, x, y, label, section, ids = { taskID, ... },
-- shows = { [task id] = { [place key] = true } } }, ... }, in the order the
-- tasks come. section: the list section (Groups.KeyOfPlace) of its places.
function Pins.ForMap(tasks, character, mapID, lookup)
    local pins, byKey = {}, {}
    local function add(key, kind, x, y, label, task, place)
        local pin = byKey[key]
        if not pin then
            pin = { key = key, kind = kind, x = x, y = y, label = label, section = Groups.KeyOfPlace(place), ids = {}, shows = {} }
            byKey[key] = pin
            pins[#pins + 1] = pin
        end
        if not pin.shows[task.id] then
            pin.shows[task.id] = {}
            pin.ids[#pin.ids + 1] = task.id
        end
        pin.shows[task.id][Places.Key(place)] = true
    end
    local function addSpot(task, place, x, y)
        local kind = task.quest and 'quest' or 'spot'
        add(string.format('%s:%.4f:%.4f', kind, x, y), kind, x, y, place.label, task, place)
    end
    local function addPlace(task, place)
        if place.kind == 'instance' then return end
        if place.kind == 'any' then
            for index, spot in ipairs(Services.AllInZone(place, mapID, lookup.faction)) do
                add(Places.Key(place) .. ':' .. index, 'spot', spot.x, spot.y, spot.label, task, place)
            end
            return
        end
        if place.mapID == mapID then
            if place.kind == 'subzone' and lookup.subzoneCenter then
                local x, y = lookup.subzoneCenter(place.subzone)
                if x then add('subzone:' .. place.subzone, 'subzone', x, y, place.label, task, place) end
            elseif place.kind == 'spot' and lookup.spotOn then
                local x, y = lookup.spotOn(place)
                if x then addSpot(task, place, x, y) end
            end
            return
        end
        local x, y
        if lookup.childCenter then x, y = lookup.childCenter(place.mapID) end
        if x then
            add('zone:' .. place.mapID, 'zone', x, y, place.zone or place.label, task, place)
        elseif place.kind == 'spot' and lookup.spotOn then
            -- A spot pinned on another map (a parent's, say) that
            -- still falls on this one.
            x, y = lookup.spotOn(place)
            if x then addSpot(task, place, x, y) end
        end
    end
    for _, task in ipairs(tasks) do
        if not task.done and visible(task, character) then
            for _, location in ipairs(Places.Of(task)) do addPlace(task, location.place) end
        end
    end
    return pins
end

---------------------------------------------------------------- minimap
-- view (from Locator.MinimapView): the player's zone map and position on it,
-- that map's size in yards, the minimap's view radius in yards, and the
-- player's facing (radians, 0 = north, counterclockwise) when the minimap
-- rotates, else nil.
--   { mapID, x, y, width, height, radius, facing }
-- Minimap offsets are in yards: right and up from the minimap's middle.

-- A point on the view's map -> its offset on the minimap.
function Pins.MinimapOffset(view, x, y)
    local east = (x - view.x) * view.width
    local north = -(y - view.y) * view.height
    local facing = view.facing
    if not facing then return east, north end
    -- Turn the world so the way the player faces points up.
    local c, s = math.cos(facing), math.sin(facing)
    return c * east + s * north, -s * east + c * north
end

-- The reverse: a minimap offset -> a point on the view's map.
function Pins.MinimapPoint(view, right, up)
    local east, north = right, up
    local facing = view.facing
    if facing then
        local c, s = math.cos(facing), math.sin(facing)
        east, north = c * right - s * up, s * right + c * up
    end
    return view.x + east / view.width, view.y - north / view.height
end

-- Minimap shapes, as minimap addons report them (GetMinimapShape, the
-- convention LibDBIcon uses): for each quarter, whether its edge is round.
-- Quarters: 1 bottom-right, 2 bottom-left, 3 top-right, 4 top-left.
local ROUNDED = {
    ROUND = { true, true, true, true },
    SQUARE = { false, false, false, false },
    ['CORNER-TOPLEFT'] = { false, false, false, true },
    ['CORNER-TOPRIGHT'] = { false, false, true, false },
    ['CORNER-BOTTOMLEFT'] = { false, true, false, false },
    ['CORNER-BOTTOMRIGHT'] = { true, false, false, false },
    ['SIDE-LEFT'] = { false, true, false, true },
    ['SIDE-RIGHT'] = { true, false, true, false },
    ['SIDE-TOP'] = { false, false, true, true },
    ['SIDE-BOTTOM'] = { true, true, false, false },
    ['TRICORNER-TOPLEFT'] = { false, true, true, true },
    ['TRICORNER-TOPRIGHT'] = { true, false, true, true },
    ['TRICORNER-BOTTOMLEFT'] = { true, true, false, true },
    ['TRICORNER-BOTTOMRIGHT'] = { true, true, true, false },
}

-- Whether an offset is inside the minimap. shape: GetMinimapShape's answer
-- (default round). aspect: its height over its width (default 1), for a
-- minimap that isn't as tall as it is wide.
function Pins.OnMinimap(view, right, up, shape, aspect)
    local radius, tall = view.radius, view.radius * (aspect or 1)
    local quarter = 1
    if right < 0 then quarter = quarter + 1 end
    if up > 0 then quarter = quarter + 2 end
    local round = (ROUNDED[shape or 'ROUND'] or ROUNDED.ROUND)[quarter]
    if round then
        return (right / radius) ^ 2 + (up / tall) ^ 2 <= 1
    end
    return math.abs(right) <= radius and math.abs(up) <= tall
end

return Pins
