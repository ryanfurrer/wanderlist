-- OpenMap (a stitched world map for WoW Forever) alongside Wanderlist. All
-- OpenMapAPI calls live here; each fails quietly to nil.
--
-- While the world map shows OpenMap's stitched map, the map underneath
-- (WorldMapFrame:GetMapID()) is only the part the view sits on, and it only
-- changes once the view stops moving. Icons placed for that map alone show
-- late and only for one zone, so UI/MapPins.lua places them through
-- OpenMap's positions instead (its docs/api.md, "Frames of your own on the
-- world map's canvas"): every zone in view gets its icons, over OpenMap's art,
-- picked again each time the view moves rather than when the map underneath
-- catches up.
local _, ns = ...
local V = ns.SomethingNeedDoing.Values

local OpenMap = {}
ns.OpenMap = OpenMap

local function api()
    local OM = rawget(_G, 'OpenMapAPI')
    if type(OM) == 'table' and OM.major == 1 and V.Number(OM.version) and OM.version >= 2 then return OM end
end

local function call(OM, name, ...)
    local fn = OM[name]
    if type(fn) ~= 'function' then return nil end
    local results = { pcall(fn, ...) }
    if not results[1] then return nil end
    return unpack(results, 2)
end

local function numbers(a, b)
    if V.Number(a) and V.Number(b) then return a, b end
end

-- Whether the world map shows OpenMap's stitched map now.
function OpenMap.Stitched()
    local OM = api()
    return OM ~= nil and call(OM, 'IsStitched') == true
end

-- A point on one map (x, y: 0..1) on another map, through OpenMap's world:
-- outside 0..1 where it's past that map's edge. nil if either map isn't
-- part of the stitched world.
function OpenMap.Convert(fromMap, x, y, toMap)
    local OM = api()
    if not OM then return nil end
    if fromMap == toMap then return x, y end
    local u, v = numbers(call(OM, 'WorldFromMap', fromMap, x, y))
    if not u then return nil end
    return numbers(call(OM, 'MapFromWorld', toMap, u, v))
end

-- The middle of OpenMap's view on mapID (x, y, outside 0..1 when the view is
-- past that map's edge), or nil.
function OpenMap.ViewCenter(mapID)
    local OM = api()
    if not OM then return nil end
    local u, v = numbers(call(OM, 'GetView'))
    if not u then return nil end
    return numbers(call(OM, 'MapFromWorld', mapID, u, v))
end

-- The highest frame level OpenMap's art takes on the canvas; icons go above it.
function OpenMap.ArtTop()
    local OM = api()
    local level = OM and call(OM, 'ArtTopLevel')
    if V.Number(level) then return level end
end

-- The zone (or city) under the cursor, and the cursor's point on it:
-- mapID, x, y, or nil (off the map, or an older OpenMap).
function OpenMap.CursorPoint()
    local OM = api()
    if not OM then return nil end
    local u, v = numbers(call(OM, 'CursorPosition'))
    if not u then return nil end
    local mapID = call(OM, 'MapAt', u, v)
    if not (V.Number(mapID) and mapID > 0) then return nil end
    local x, y = numbers(call(OM, 'MapFromWorld', mapID, u, v))
    if x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then return mapID, x, y end
end

-- onChange: the map switched between OpenMap's and the game's own.
-- onView: the stitched view moved (a few times a second at most).
function OpenMap.Watch(onChange, onView)
    local OM = api()
    if not (OM and type(OM.RegisterCallback) == 'function') then return false end
    pcall(OM.RegisterCallback, OpenMap, 'OpenMap_StitchedChanged', function() onChange() end)
    pcall(OM.RegisterCallback, OpenMap, 'OpenMap_Showing', function() onChange() end)
    pcall(OM.RegisterCallback, OpenMap, 'OpenMap_ViewChanged', function() onView() end)
    return true
end
