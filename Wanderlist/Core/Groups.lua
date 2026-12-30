-- Sections of the task list: one per zone, dungeon or raid, plus "No location". Plain Lua only.
local _, ns = ...
ns = ns or {}

local Groups = {}
ns.Groups = Groups
local Places, Services = ns.Places, ns.Services

-- Key of the "No location" section. Zone names never look like this.
Groups.NONE = '#none'
-- Key of the "Anywhere" section: tasks for any bank.
Groups.ANYWHERE = '#anywhere'

local NAMES = { [Groups.NONE] = 'No location', [Groups.ANYWHERE] = 'Anywhere' }

-- The section a place belongs to: its zone's name, or the dungeon's or raid's.
function Groups.KeyOfPlace(place)
    if type(place) ~= 'table' then return Groups.NONE end
    if place.kind == 'any' then return Groups.ANYWHERE end
    local zone = place.zone
    if type(zone) ~= 'string' or zone == '' then zone = place.label end
    if type(zone) ~= 'string' or zone == '' then return Groups.NONE end
    return zone
end

-- The sections a task belongs to: one per zone it has a location in, in the
-- order of its locations.
function Groups.KeysOf(task)
    local keys, seen = {}, {}
    for _, location in ipairs(Places.Of(task)) do
        local key = Groups.KeyOfPlace(location.place)
        if not seen[key] then
            seen[key] = true
            keys[#keys + 1] = key
        end
    end
    if #keys == 0 then keys[1] = Groups.NONE end
    return keys
end

-- What a task's row says about its places in the section `key`, which already
-- names the zone: the subzones and spots there, then where else it can be done.
--   'Trade District, Old Town'   'Also in Ironforge and Orgrimmar'
--   'Any bank'                   'Also in Ironforge and at any bank'
-- Either is nil when there's nothing to say.
function Groups.Detail(task, key)
    local inside, elsewhere, anywhere = {}, {}, {}
    for _, location in ipairs(Places.Of(task)) do
        local place = location.place
        if (place.kind == 'subzone' or place.kind == 'spot') and Groups.KeyOfPlace(place) == key then
            inside[#inside + 1] = place.kind == 'subzone' and place.subzone or place.label
        elseif place.kind == 'any' then
            local list = key == Groups.ANYWHERE and inside or anywhere
            list[#list + 1] = place.label
        end
    end
    for _, other in ipairs(Groups.KeysOf(task)) do
        if other ~= key and other ~= Groups.ANYWHERE then elsewhere[#elsewhere + 1] = other end
    end
    local also
    if #elsewhere > 2 then
        also = string.format('Also in %d other places', #elsewhere)
    elseif #elsewhere > 0 then
        also = 'Also in ' .. table.concat(elsewhere, ' and ')
    end
    for _, label in ipairs(anywhere) do
        also = (also and also .. ' and at ' or 'Also at ') .. label:sub(1, 1):lower() .. label:sub(2)
    end
    return #inside > 0 and table.concat(inside, ', ') or nil, also
end

-- tasks: the tasks to show, already in display order (kept within a section).
-- A task with locations in several zones is in each of their sections.
-- hereZone: the zone the player is in, or ''.
-- Returns sections in display order: the zone you're in, then "Anywhere", then
-- A to Z, then "No location":
--   { { key, name, here, open = count of unfinished tasks, tasks = { ... } }, ... }
function Groups.Build(tasks, hereZone)
    local byKey, list = {}, {}
    for _, task in ipairs(tasks) do
        for _, key in ipairs(Groups.KeysOf(task)) do
            local group = byKey[key]
            if not group then
                group = {
                    key = key, name = NAMES[key] or key,
                    here = not NAMES[key] and key == hereZone, open = 0, tasks = {},
                }
                byKey[key] = group
                list[#list + 1] = group
            end
            group.tasks[#group.tasks + 1] = task
            if not task.done then group.open = group.open + 1 end
        end
    end
    table.sort(list, function(a, b)
        if a.here ~= b.here then return a.here end
        local aAny, bAny = a.key == Groups.ANYWHERE, b.key == Groups.ANYWHERE
        if aAny ~= bAny then return aAny end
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
        for _, location in ipairs(Places.Of(task)) do
            local place = location.place
            if Groups.KeyOfPlace(place) == section.key then
                if (place.kind == 'zone' or place.kind == 'subzone') and place.zone == section.key then
                    return { kind = 'zone', mapID = place.mapID, zone = section.key, label = section.key }
                end
                fallback = fallback or place
            end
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
-- task, under the zone's name). A task with several locations in the zone goes
-- by its first one there. A to Z, tasks kept in the order given:
--   { { key, name, tasks = { ... } }, ... }
function Groups.Nearby(tasks, zoneMapID, faction)
    local byKey, list = {}, {}
    for _, task in ipairs(tasks) do
        local place = {}
        for _, location in ipairs(Places.Of(task)) do
            if ns.Match.InZone(location.place, zoneMapID, faction) then
                place = Services.InZone(location.place, zoneMapID, faction) or location.place
                break
            end
        end
        local name = Groups.KeyOfPlace(place)
        if place.mapID == zoneMapID and type(place.subzone) == 'string' and place.subzone ~= '' then
            name = place.subzone
        end
        local group = byKey[name]
        if not group then
            group = { key = name, name = NAMES[name] or name, tasks = {} }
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
