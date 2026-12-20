-- Sections of the task list: one per zone, plus "No location". Plain Lua only.
local _, ns = ...
ns = ns or {}

local Groups = {}
ns.Groups = Groups

-- Key of the "No location" section. Zone names never look like this.
Groups.NONE = '#none'

-- The section a task belongs to: its place's zone name.
function Groups.KeyOf(task)
    local place = task.place
    if type(place) ~= 'table' then return Groups.NONE end
    local zone = place.zone
    if type(zone) ~= 'string' or zone == '' then zone = place.label end
    if type(zone) ~= 'string' or zone == '' then return Groups.NONE end
    return zone
end

-- tasks: the tasks to show, already in display order (kept within a section).
-- hereZone: the zone the player is in, or ''.
-- Returns sections in display order: the zone you're in, then A to Z, then
-- "No location":
--   { { key, name, here, open = count of unfinished tasks, tasks = { ... } }, ... }
function Groups.Build(tasks, hereZone)
    local byKey, list = {}, {}
    for _, task in ipairs(tasks) do
        local key = Groups.KeyOf(task)
        local group = byKey[key]
        if not group then
            local none = key == Groups.NONE
            group = {
                key = key, name = none and 'No location' or key,
                here = not none and key == hereZone, open = 0, tasks = {},
            }
            byKey[key] = group
            list[#list + 1] = group
        end
        group.tasks[#group.tasks + 1] = task
        if not task.done then group.open = group.open + 1 end
    end
    table.sort(list, function(a, b)
        if a.here ~= b.here then return a.here end
        local aNone, bNone = a.key == Groups.NONE, b.key == Groups.NONE
        if aNone ~= bNone then return bNone end
        local aName, bName = a.name:lower(), b.name:lower()
        if aName ~= bName then return aName < bName end
        return a.key < b.key
    end)
    return list
end

-- The place for a task added from a section's "+" button: the section's zone.
-- A zone or subzone task gives it directly (their mapID is the zone's map).
-- Otherwise the first task's place is reused, so the new task still lands in
-- the same section. nil for "No location" or when no task has a place.
function Groups.SectionPlace(section)
    if type(section) ~= 'table' or section.key == Groups.NONE then return nil end
    local fallback
    for _, task in ipairs(section.tasks or {}) do
        local place = task.place
        if type(place) == 'table' and Groups.KeyOf(task) == section.key then
            if (place.kind == 'zone' or place.kind == 'subzone') and place.zone == section.key then
                return { kind = 'zone', mapID = place.mapID, zone = section.key, label = section.key }
            end
            fallback = fallback or place
        end
    end
    if not fallback then return nil end
    local copy = {}
    for key, value in pairs(fallback) do copy[key] = value end
    return copy
end

-- The popup's sections for tasks elsewhere in the zone you're in (see
-- Match.TasksNearby). A city inside the zone gets one section under its own
-- name; the zone's own tasks go by subzone (a spot without one, or a whole-zone
-- task, under the zone's name). A to Z, tasks kept in the order given:
--   { { key, name, tasks = { ... } }, ... }
function Groups.Nearby(tasks, zoneMapID)
    local byKey, list = {}, {}
    for _, task in ipairs(tasks) do
        local place = type(task.place) == 'table' and task.place or {}
        local name = Groups.KeyOf(task)
        if place.mapID == zoneMapID and type(place.subzone) == 'string' and place.subzone ~= '' then
            name = place.subzone
        end
        local group = byKey[name]
        if not group then
            group = { key = name, name = name == Groups.NONE and 'No location' or name, tasks = {} }
            byKey[name] = group
            list[#list + 1] = group
        end
        group.tasks[#group.tasks + 1] = task
    end
    table.sort(list, function(a, b)
        local aName, bName = a.name:lower(), b.name:lower()
        if aName ~= bName then return aName < bName end
        return a.key < b.key
    end)
    return list
end

-- Collapsed sections are saved as one string setting: keys, one per line.
function Groups.ParseCollapsed(text)
    local set = {}
    if type(text) == 'string' then
        for key in text:gmatch('[^\n]+') do set[key] = true end
    end
    return set
end

function Groups.FormatCollapsed(set)
    local keys = {}
    for key, on in pairs(set) do
        if on then keys[#keys + 1] = key end
    end
    table.sort(keys)
    return table.concat(keys, '\n')
end

-- Returns the saved string with key collapsed or expanded (toggled when
-- collapsed is nil). Keys of sections that no longer exist are dropped when
-- `existing` (a set of current keys) is given, so the string can't grow forever.
function Groups.SetCollapsed(text, key, collapsed, existing)
    local set = Groups.ParseCollapsed(text)
    if collapsed == nil then collapsed = not set[key] end
    set[key] = collapsed or nil
    if existing then
        for saved in pairs(set) do
            if not existing[saved] then set[saved] = nil end
        end
    end
    return Groups.FormatCollapsed(set)
end

return Groups
