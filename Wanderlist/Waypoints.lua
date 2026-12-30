-- "Set waypoint" for a quest's task, a task pinned to a spot, or the waypoint
-- picked on the map for a zone or subzone task. All TomTom and WaypointUI
-- calls live here; each is optional and fails quietly.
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

-- Where Set waypoint goes for a task: 'quest' (the game tracks it), 'spot'
-- or 'saved' (with the point: the task's spot, or the waypoint picked on the
-- map for its zone or subzone), 'nearest' for any bank or such (with the nearest one,
-- or no point when none is on this continent), or 'pick' when it has none yet
-- (UI/WaypointPicker.lua). nil for a task with no location.
-- location: which of the task's (Places.Of; default: the first).
function Waypoints.Target(task, location)
    if not task then return nil end
    if questInLog(task) then return 'quest' end
    location = location or task
    local place = location.place
    if not place then return nil end
    if place.kind == 'spot' then return 'spot', place end
    if place.kind == 'any' then
        return 'nearest', ns.Locator.Nearest(ns.Services.Spots(place, ns.Locator.Faction()))
    end
    if location.waypoint then return 'saved', location.waypoint end
    return 'pick'
end

-- Returns true when at least one waypoint was set; reports in chat either way.
function Waypoints.Set(task, location)
    local target, point = Waypoints.Target(task, location)
    local name = ns.Kit.Escape(task and task.text or '')
    if target == 'quest' then
        if ns.Quests.Track(task.quest) then
            ns.Notify('Waypoint set for ' .. name .. '.')
            return true
        end
        ns.Notify("Couldn't set a waypoint. The game didn't track that quest.")
        return false
    end
    if not point then
        if target == 'nearest' then
            local place = (location or task).place
            local service = ns.ServiceData[place.service]
            if service.learned and #ns.Services.Spots(place, ns.Locator.Faction()) == 0 then
                ns.Notify("You haven't opened a vendor that sells it yet. Once you do, Wanderlist remembers where that vendor is.")
                return false
            end
            ns.Notify("Couldn't tell which " .. service.spotLabel:lower() .. ' is nearest from here. Try again outdoors.')
        end
        return false
    end
    local guided = waypointUI(point.mapID, point.x, point.y, name)
    local err
    if not guided then guided, err = ns.Locator.SetMapPin(point.mapID, point.x, point.y) end
    local arrow = tomTom(point.mapID, point.x, point.y, name)
    if guided or arrow then
        ns.Notify('Waypoint set: ' .. ns.Kit.Escape(point.label) .. '.')
        return true
    end
    ns.Notify("Couldn't set a waypoint. " .. (err or ''))
    return false
end
