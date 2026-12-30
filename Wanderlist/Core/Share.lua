-- Tasks as text to paste somewhere, and back. Plain Lua only.
--
--   WL1:<base64>:<checksum>
--
-- The base64 holds one record per line, fields split by tabs. A task's record
-- is followed by its locations, each with its waypoint, if any:
--   t  text
--   d  YYYY-MM-DD         (when it's due)
--   r  daily or weekly    (when it repeats)
--   b  itemID  count  name   (what a shopping task is to buy)
--   z  mapID  zone  label
--   s  mapID  zone  subzone  label
--   p  mapID  zone  subzone  x  y  radius  label
--   i  instanceID  label
--   a  service  label  itemID   (the item only for a vendor that must sell it)
--   w  mapID  x  y  label
-- An empty label is the usual one (Share.USUAL). The text comes from other
-- people: Decode checks its size, its checksum and every field.
local _, ns = ...
ns = ns or {}

local Share = {}
ns.Share = Share
local Places, Items, Store = ns.Places, ns.Items, ns.TaskStore

Share.FORMAT = 1
Share.MAX_TASKS = 300
Share.MAX_LOCATIONS = 20
Share.MAX_LENGTH = 200000
local MAX_NAME = 120
local MAX_RADIUS = 1000

local ALPHABET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
local VALUES = {}
for index = 1, #ALPHABET do VALUES[ALPHABET:byte(index)] = index - 1 end

local function encode64(data)
    local out = {}
    for index = 1, #data, 3 do
        local a, b, c = data:byte(index, index + 2)
        local bits = a * 65536 + (b or 0) * 256 + (c or 0)
        for place = 1, 4 do
            local value = math.floor(bits / 64 ^ (4 - place)) % 64
            local padded = (place == 3 and not b) or (place == 4 and not c)
            out[#out + 1] = padded and '=' or ALPHABET:sub(value + 1, value + 1)
        end
    end
    return table.concat(out)
end

local function decode64(text)
    if #text % 4 ~= 0 then return nil end
    local digits = text:gsub('=+$', '')
    if #text - #digits > 2 then return nil end
    local out = {}
    for index = 1, #digits, 4 do
        local bits, count = 0, 0
        for place = 0, 3 do
            local value = VALUES[digits:byte(index + place)]
            if value then count = count + 1 end
            bits = bits * 64 + (value or 0)
        end
        local bytes = string.char(math.floor(bits / 65536), math.floor(bits / 256) % 256, bits % 256)
        out[#out + 1] = bytes:sub(1, count - 1)
    end
    return table.concat(out)
end

local function checksum(data)
    local a, b = 1, 0
    for index = 1, #data do
        a = (a + data:byte(index)) % 65521
        b = (b + a) % 65521
    end
    return string.format('%04x%04x', b, a)
end

-- Tabs and newlines would split a record. A | would start one of the game's
-- text codes: links, colors, pictures.
local function clean(text)
    return (tostring(text or ''):gsub('%c+', ' '):gsub('|+', '/'))
end

Share.USUAL = {
    zone = function(place) return place.zone end,
    subzone = function(place) return place.subzone .. ', ' .. place.zone end,
}

local function label(place)
    local usual = Share.USUAL[place.kind]
    if usual and place.zone and usual(place) == place.label then return '' end
    return place.label
end

local WRITE = {
    zone = function(place) return 'z', place.mapID, place.zone, label(place) end,
    subzone = function(place) return 's', place.mapID, place.zone, place.subzone, label(place) end,
    spot = function(place)
        return 'p', place.mapID, place.zone, place.subzone or '',
            string.format('%.4f', place.x), string.format('%.4f', place.y), place.radius, place.label
    end,
    instance = function(place) return 'i', place.instanceID, place.label end,
    any = function(place) return 'a', place.service, place.label, place.item end,
}

-- The tasks as text, or nil and why not. Only what they say and where they
-- belong: not whose they are, whether they're done, or the quest they follow.
function Share.Encode(tasks)
    if #tasks > Share.MAX_TASKS then
        return nil, 'You can export up to ' .. Share.MAX_TASKS .. ' tasks at a time.'
    end
    local lines = {}
    local function add(...)
        local fields = {}
        for index = 1, select('#', ...) do fields[index] = clean((select(index, ...))) end
        lines[#lines + 1] = table.concat(fields, '\t')
    end
    for _, task in ipairs(tasks) do
        add('t', task.text)
        if task.due then add('d', task.due) end
        if task.repeats then add('r', task.repeats) end
        if task.item then add('b', task.item.id, task.item.count, task.item.name) end
        for _, location in ipairs(Places.Of(task)) do
            add(WRITE[location.place.kind](location.place))
            local point = location.waypoint
            if point then
                add('w', point.mapID, string.format('%.4f', point.x), string.format('%.4f', point.y), point.label)
            end
        end
    end
    local data = table.concat(lines, '\n')
    return string.format('WL%d:%s:%s', Share.FORMAT, encode64(data), checksum(data))
end

local function id(text)
    return text and #text <= 9 and text:match('^%d+$') and tonumber(text) or nil
end

local function name(text)
    if not text or text == '' or #text > MAX_NAME then return nil end
    return text
end

local READ = {
    z = function(f) return { kind = 'zone', mapID = id(f[2]), zone = name(f[3]), label = name(f[4]) } end,
    s = function(f)
        return { kind = 'subzone', mapID = id(f[2]), zone = name(f[3]), subzone = name(f[4]), label = name(f[5]) }
    end,
    p = function(f)
        return {
            kind = 'spot', mapID = id(f[2]), zone = name(f[3]), subzone = name(f[4]),
            x = tonumber(f[5]), y = tonumber(f[6]), radius = tonumber(f[7]), label = name(f[8]),
        }
    end,
    i = function(f) return { kind = 'instance', instanceID = id(f[2]), label = name(f[3]) } end,
    a = function(f)
        local service = ns.ServiceData[f[2]]
        local item = service and service.forItem and id(f[4]) or nil
        local known = service and (item or not service.forItem)
        return { kind = 'any', service = known and f[2] or nil, item = item, label = name(f[3]) }
    end,
}

local function readPlace(fields)
    local read = READ[fields[1]]
    local place = read and read(fields)
    if not place then return nil end
    local usual = Share.USUAL[place.kind]
    if not place.label and fields[#fields] == '' and usual and place.zone and (place.kind == 'zone' or place.subzone) then
        place.label = usual(place)
    end
    if place.radius and place.radius > MAX_RADIUS then return nil end
    return Store.ValidPlace(place) and place or nil
end

local function split(line)
    local fields = {}
    for field in (line .. '\t'):gmatch('(.-)\t') do fields[#fields + 1] = clean(field) end
    return fields
end

-- The tasks in some text someone copied: { { text, item, locations }, ... } for
-- TaskStore's AddMany, and how many couldn't be read (made by a newer version,
-- say). Or nil and what's wrong. Words around the text are ignored.
function Share.Decode(text)
    if #text > Share.MAX_LENGTH then return nil, "That's too long to be a Wanderlist code." end
    text = text:gsub('%s+', '')
    local format = text:match('WL(%d+):')
    if not format then return nil, "That isn't a Wanderlist code. They start with WL1:" end
    if tonumber(format) ~= Share.FORMAT then
        return nil, 'That was exported from a newer version of Wanderlist. Update yours to import it.'
    end
    local encoded, sum = text:match('WL%d+:([%w+/]*=*):(%x%x%x%x%x%x%x%x)')
    local data = encoded and decode64(encoded)
    if not data or checksum(data) ~= sum then
        return nil, 'Some of the code is missing or changed. Copy all of it again.'
    end

    local tasks, unreadable, task = {}, 0, nil
    local function finish()
        if not task then return end
        if task.bad then unreadable = unreadable + 1 else tasks[#tasks + 1] = task end
        task = nil
    end
    for line in (data .. '\n'):gmatch('(.-)\n') do
        local fields = split(line)
        if fields[1] == 't' then
            finish()
            if #tasks + unreadable >= Share.MAX_TASKS then
                return nil, 'That has more than ' .. Share.MAX_TASKS .. ' tasks, the most you can import at once.'
            end
            task = { text = fields[2] or '', locations = {} }
            task.bad = not Store.ValidText(task.text)
        elseif task and fields[1] == 'b' then
            task.item = { id = id(fields[2]), count = id(fields[3]), name = name(fields[4]) }
            task.bad = task.bad or not Items.Valid(task.item)
        elseif task and (fields[1] == 'd' or fields[1] == 'r') then
            task[fields[1] == 'd' and 'due' or 'repeats'] = fields[2] or ''
            task.bad = task.bad or not Store.ValidWhen(task.due, task.repeats)
        elseif task and fields[1] == 'w' then
            local location = task.locations[#task.locations]
            local point = { mapID = id(fields[2]), x = tonumber(fields[3]), y = tonumber(fields[4]), label = name(fields[5]) }
            if location and Store.KeepsWaypoint(location.place) and Store.ValidWaypoint(point) then
                location.waypoint = point
            else
                task.bad = true
            end
        elseif task then
            local place = readPlace(fields)
            if place and #task.locations < Share.MAX_LOCATIONS then
                task.locations[#task.locations + 1] = { place = place }
            else
                task.bad = true
            end
        end
    end
    finish()
    if #tasks == 0 then return nil, "Wanderlist can't read any of the tasks in that code. Try updating Wanderlist." end
    return tasks, unreadable
end

local function identity(text, locations)
    local keys = {}
    for index, location in ipairs(locations) do keys[index] = Places.Key(location.place) end
    table.sort(keys)
    return clean(text):lower() .. '\n' .. table.concat(keys, '\n')
end

-- The tasks that aren't already open on the list, and how many are.
function Share.New(tasks, existing)
    local known = {}
    for _, task in ipairs(existing) do
        if not task.done then known[identity(task.text, Places.Of(task))] = true end
    end
    local new = {}
    for _, task in ipairs(tasks) do
        local key = identity(task.text, task.locations)
        if not known[key] then
            known[key] = true
            new[#new + 1] = task
        end
    end
    return new, #tasks - #new
end

return Share
