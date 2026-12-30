-- Sections of the task list: one per zone, dungeon or raid, plus "No location". Plain Lua only.
local _, ns = ...
ns = ns or {}

local Groups = {}
ns.Groups = Groups
local Places, Services = ns.Places, ns.Services

-- Key of the "No location" section. Zone names never look like this.
Groups.NONE = '#none'
-- Key of the "Anywhere" section: tasks for any bank, auction house or vendor.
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
-- order of its locations. keyOf: Groups.KeyOfPlace (the default) or ServiceKey.
function Groups.KeysOf(task, keyOf)
    local keys, seen = {}, {}
    for _, location in ipairs(Places.Of(task)) do
        local key = (keyOf or Groups.KeyOfPlace)(location.place)
        if not seen[key] then
            seen[key] = true
            keys[#keys + 1] = key
        end
    end
    if #keys == 0 then keys[1] = Groups.NONE end
    return keys
end

-- The section a place belongs to when each service has its own ("Any bank",
-- "Any auction house") instead of sharing "Anywhere".
function Groups.ServiceKey(place)
    if type(place) == 'table' and place.kind == 'any' then return 'any:' .. place.service end
    return Groups.KeyOfPlace(place)
end

local function placeName(place, zone)
    local inZone = zone ~= nil and Groups.KeyOfPlace(place) == zone
    if inZone and place.kind == 'subzone' then return place.subzone end
    if inZone and (place.kind == 'zone' or place.kind == 'instance') then return nil end
    return place.label
end

-- What a task's row says about its places in a section: the ones the section
-- covers, without repeating what its header says, then the names of the others.
--   'Trade District, Old Town'   { 'Ironforge', 'Any bank' }
-- section: { key, covers? = function(place), zone? = the zone its title names
-- (default: key) }. The first is nil when there's nothing to say.
function Groups.Detail(task, section)
    local inside, others = {}, {}
    for index, location in ipairs(Places.Of(task)) do
        local place = location.place
        local covered
        if section.covers then
            covered = section.covers(place, index)
        else
            covered = Groups.KeyOfPlace(place) == section.key or Groups.ServiceKey(place) == section.key
        end
        if not covered then
            others[#others + 1] = place.label
        elseif Groups.ServiceKey(place) ~= section.key or place.kind ~= 'any' then
            inside[#inside + 1] = placeName(place, section.zone or section.key)
        end
    end
    return #inside > 0 and table.concat(inside, ', ') or nil, others
end

-- tasks: the tasks to show, already in display order (kept within a section).
-- A task with locations in several zones is in each of their sections.
-- hereZone: the zone the player is in, or ''.
-- byService: a section for each service instead of "Anywhere".
-- Returns sections in display order: the zone you're in, then "Anywhere" (or
-- the services), then A to Z, then "No location":
--   { { key, name, here, open = count of unfinished tasks, tasks = { ... } }, ... }
function Groups.Build(tasks, hereZone, byService)
    local byKey, list = {}, {}
    local keyOf = byService and Groups.ServiceKey or Groups.KeyOfPlace
    for _, task in ipairs(tasks) do
        for _, key in ipairs(Groups.KeysOf(task, keyOf)) do
            local group = byKey[key]
            if not group then
                local service = ns.ServiceData[key:match('^any:(.+)$')]
                group = {
                    key = key, name = NAMES[key] or service and service.label or key,
                    any = key == Groups.ANYWHERE or service ~= nil,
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
        if a.any ~= b.any then return a.any end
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
-- the same section. nil for "No location", when no task has a place, or for a
-- vendor that sells one task's item.
function Groups.SectionPlace(section)
    if type(section) ~= 'table' or section.key == Groups.NONE then return nil end
    local fallback
    for _, task in ipairs(section.tasks or {}) do
        for _, location in ipairs(Places.Of(task)) do
            local place = location.place
            local fits = Groups.KeyOfPlace(place) == section.key or Groups.ServiceKey(place) == section.key
            if fits and not place.item then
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
