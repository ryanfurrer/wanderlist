-- "Set waypoint" for a quest's task or a task pinned to a spot. All TomTom and
-- WaypointUI calls live here; each is optional and fails quietly.
--   A quest still in your log: the game tracks the quest (Quests.Track), so it
--     points to the objectives, then the turn-in. WaypointUI follows the
--     game's tracked quest on its own.
--   WaypointUI (WaypointUIAPI, its API.lua): its in-world marker and
--     directions, named after the task. It keeps the game's map pin in step
--     (syncNativeWaypoint), so the map pin isn't set separately.
--   Without it: the game's map pin, tracked (Locator.SetMapPin).
--   TomTom, as well, when it's installed: its arrow.
local _, ns = ...

local Waypoints = {}
ns.Waypoints = Waypoints

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local results = { pcall(fn, ...) }
    if not results[1] then return nil end
    return unpack(results, 2)
end

local function waypointUI(mapID, x, y, name)
    local api = rawget(_G, 'WaypointUIAPI')
    local navigation = type(api) == 'table' and api.Navigation
    if type(navigation) ~= 'table' then return false end
    -- WaypointUI takes coordinates as percentages (0..100).
    return call(navigation.NewUserNavigation, {
        mapID = mapID, x = x * 100, y = y * 100, name = name, syncNativeWaypoint = true,
    }) ~= nil
end

local function tomTom(mapID, x, y, name)
    local addon = rawget(_G, 'TomTom')
    if type(addon) ~= 'table' then return false end
    return call(addon.AddWaypoint, addon, mapID, x, y, { title = name, from = 'Wanderlist' }) ~= nil
end

local function questInLog(task)
    return task.quest ~= nil and ns.Quests.InLog(task.quest)
end

function Waypoints.CanSet(task)
    if not task then return false end
    if questInLog(task) then return true end
    return task.place ~= nil and task.place.kind == 'spot'
end

-- Returns true when at least one waypoint was set; reports in chat either way.
function Waypoints.Set(task)
    if not Waypoints.CanSet(task) then return false end
    local name = ns.Kit.Escape(task.text)
    if questInLog(task) then
        if ns.Quests.Track(task.quest) then
            ns.Notify('Waypoint set for ' .. name .. '.')
            return true
        end
        ns.Notify("Couldn't set a waypoint. The game didn't track that quest.")
        return false
    end
    local place = task.place
    local guided = waypointUI(place.mapID, place.x, place.y, name)
    local err
    if not guided then guided, err = ns.Locator.SetMapPin(place.mapID, place.x, place.y) end
    local arrow = tomTom(place.mapID, place.x, place.y, name)
    if guided or arrow then
        ns.Notify('Waypoint set: ' .. ns.Kit.Escape(place.label) .. '.')
        return true
    end
    ns.Notify("Couldn't set a waypoint. " .. (err or ''))
    return false
end
