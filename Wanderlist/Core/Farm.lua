-- Where to farm an item: what was learned from looting, merged with what
-- others know. Plain Lua only; Farming.lua reads the game.
--
-- Learned places are kept in WanderlistLoot, apart from the tasks:
--   { version, items = { [itemID] = { name, places = { { place, times, subzones = { [name] = times } }, ... } } } }
local _, ns = ...
ns = ns or {}
local Places, Store = ns.Places, ns.TaskStore

local Farm = {}
ns.Farm = Farm

Farm.VERSION = 1

-- Looting something this often in a zone is more than a lucky find. A subzone is
-- worth naming once most of a zone's loot came from it.
local ENOUGH_TIMES, MOST = 3, 0.6

local VERBS = { gather = true, farm = true, mine = true, collect = true, pick = true }
local LINKING = { ['in'] = true, from = true, ['for'] = true, at = true, around = true, near = true }

local function whole(value)
    return type(value) == 'number' and value >= 1 and value < math.huge and value == math.floor(value)
end

local function named(value) return type(value) == 'string' and value ~= '' end

local function copyPlace(place)
    return {
        kind = place.kind, mapID = place.mapID, instanceID = place.instanceID,
        zone = place.zone, label = place.label,
    }
end

-- Only whole zones, dungeons and raids are learned.
local function learnable(place)
    return Store.ValidPlace(place) and (place.kind == 'zone' or place.kind == 'instance')
end

-- A clean copy of the saved table, without entries that make no sense; or nil
-- and why when it's from an unknown version (leave the original untouched).
function Farm.Normalize(saved)
    local db = { version = Farm.VERSION, items = {} }
    if saved == nil then return db end
    if type(saved) ~= 'table' or saved.version ~= Farm.VERSION then
        return nil, 'WanderlistLoot has an unknown version.'
    end
    for id, item in pairs(type(saved.items) == 'table' and saved.items or {}) do
        if whole(id) and type(item) == 'table' and named(item.name) and type(item.places) == 'table' then
            local places = {}
            for _, entry in ipairs(item.places) do
                if type(entry) == 'table' and whole(entry.times) and learnable(entry.place) then
                    local subzones = {}
                    for name, times in pairs(type(entry.subzones) == 'table' and entry.subzones or {}) do
                        if named(name) and whole(times) then subzones[name] = times end
                    end
                    places[#places + 1] = { place = copyPlace(entry.place), times = entry.times, subzones = subzones }
                end
            end
            if #places > 0 then db.items[id] = { name = item.name, places = places } end
        end
    end
    return db
end

-- Remembers that an item was looted in a place, `subzone` being '' for none.
function Farm.Learn(db, id, name, place, subzone)
    if not (whole(id) and named(name) and learnable(place)) then return false end
    local item = db.items[id] or { places = {} }
    db.items[id], item.name = item, name
    local key, entry = Places.Key(place), nil
    for _, known in ipairs(item.places) do
        if Places.Key(known.place) == key then entry = known end
    end
    if not entry then
        entry = { place = copyPlace(place), times = 0, subzones = {} }
        item.places[#item.places + 1] = entry
    end
    entry.times = entry.times + 1
    if named(subzone) then entry.subzones[subzone] = (entry.subzones[subzone] or 0) + 1 end
    return true
end

local function busiest(entry)
    if entry.times < ENOUGH_TIMES then return nil end
    for name, times in pairs(entry.subzones) do
        if times / entry.times >= MOST then return name end
    end
end

-- The places an item was looted in: { { place, times, subzone? }, ... }
function Farm.Learned(db, id)
    local result = {}
    for index, entry in ipairs(db.items[id] and db.items[id].places or {}) do
        result[index] = { place = copyPlace(entry.place), times = entry.times, subzone = busiest(entry) }
    end
    return result
end

-- The place to offer for a farming goal: somewhere the item was looted, in a
-- zone the goal has no location in. The one you're in (here: a Groups key)
-- comes first, then the one it was looted in most. nil when there's none.
function Farm.Offer(db, id, task, here)
    local covered, best, most = {}, nil, 0
    for _, key in ipairs(ns.Groups.KeysOf(task)) do covered[key] = true end
    for _, entry in ipairs(Farm.Learned(db, id)) do
        local key = ns.Groups.KeyOfPlace(entry.place)
        local times = key == here and math.huge or entry.times
        if not covered[key] and times > most then best, most = entry.place, times end
    end
    return best
end

local function ranked(list, field)
    local result = {}
    for index, entry in ipairs(list) do result[index] = entry end
    table.sort(result, function(a, b)
        if a[field] ~= b[field] then return a[field] > b[field] end
        return a.place.label < b.place.label
    end)
    return result
end

-- The best `limit` places, each once, most trusted first: where you've often
-- looted it (learned: by `times`), where a gathering addon has it (mapped: by
-- `nodes`), where you looted it once or twice, then the built-in list (listed:
-- { { place }, ... }, in its own order).
function Farm.Suggest(learned, mapped, listed, limit)
    local result, seen, often, seldom = {}, {}, {}, {}
    for _, entry in ipairs(learned) do
        local group = entry.times >= ENOUGH_TIMES and often or seldom
        group[#group + 1] = entry
    end
    for _, source in ipairs({ ranked(often, 'times'), ranked(mapped, 'nodes'), ranked(seldom, 'times'), listed }) do
        for _, entry in ipairs(source) do
            local key = Places.Key(entry.place)
            if not seen[key] and #result < limit then
                seen[key] = true
                result[#result + 1] = entry
            end
        end
    end
    return result
end

-- How much of `rest` names the item: its name ('copper ore', 'peaceblooms'),
-- or an ore's metal alone ('copper', but not 'copper bars'). nil when it doesn't.
local function nameLength(rest, name)
    name = name:lower()
    if rest:sub(1, #name) == name then
        local ending = rest:sub(#name + 1):match("^[%w']*")
        if ending == '' or ending == 's' or ending == 'es' then return #name end
    end
    local metal = name:match('^(.+) ore$')
    if not metal or rest:sub(1, #metal) ~= metal then return nil end
    local after = rest:sub(#metal + 1)
    local nextWord = after:match('^%s+(%a+)')
    if after:match('^%s*%p*%s*$') or nextWord and LINKING[nextWord] then return #metal end
end

-- The item a typed goal is about: 'Gather 40 Copper Ore' names it without a
-- link. Only a gathering word, a count, then the item's name will do, so that
-- 'Sell 20 Copper Ore' isn't ticked off by having them.
-- items: { { id, name }, ... }
function Farm.Goal(text, items)
    local verb, count, rest = text:lower():match('^%s*(%a+)%s+(%d+)%s*x?%s+(.+)$')
    count = tonumber(count)
    if not (VERBS[verb] and count and count >= 1) then return nil end
    local best, longest
    for _, item in ipairs(items) do
        local length = nameLength(rest, item.name)
        if length and (not longest or length > longest) then best, longest = item, length end
    end
    return best and { id = best.id, name = best.name, count = math.min(count, ns.Items.MAX_COUNT) } or nil
end

return Farm
