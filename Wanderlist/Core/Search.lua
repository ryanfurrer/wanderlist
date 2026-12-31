-- Type-to-search over places and tasks. Plain Lua only.
--
-- entries: { { name = 'Goldshire', detail = 'Elwynn Forest', zone = true|nil, instance = true|nil,
--   service = true|nil, aliases = { other names }|nil, ... }, ... }
-- Every word typed must appear in the entry's name, detail or aliases. Best matches first:
-- exact name or alias, name prefix, a word in the name starting with the query, then
-- anything else. Ties: "Any bank" and such, then zones, then dungeons and raids,
-- then alphabetical.
-- Tasks match and rank the same way: see Search.Tasks.
local _, ns = ...
ns = ns or {}
local Places = ns.Places

local Search = {}
ns.Search = Search

-- What a character is searched as, when that isn't itself.
local FOLDED = { ['-'] = ' ', ['|'] = ' ', ['’'] = '', ['‘'] = '', ['“'] = '', ['”'] = '' }
for mark in ("'.,:!?()\""):gmatch('.') do FOLDED[mark] = '' end
for plain, accented in pairs({
    a = 'àáâãäåÀÁÂÃÄÅ', c = 'çÇ', e = 'èéêëÈÉÊË', i = 'ìíîïÌÍÎÏ', n = 'ñÑ', o = 'òóôõöøÒÓÔÕÖØ',
    u = 'ùúûüÙÚÛÜ', y = 'ýÿÝŸ', ae = 'æÆ', oe = 'œŒ', ss = 'ß',
}) do
    for letter in accented:gmatch('[\194-\244][\128-\191]*') do FOLDED[letter] = plain end
end

-- Lowercase, without accents or punctuation, so "lions pride" finds "Lion's
-- Pride Inn" and "cafe" finds "Café"; hyphens and pipes become spaces so
-- "cut throat" finds "Cut-Throat Alley".
function Search.Normalize(text)
    text = tostring(text or ''):lower()
    text = text:gsub('[%p\194-\244][\128-\191]*', FOLDED)
    text = text:gsub('%s+', ' ')
    text = text:gsub('^ ', '')
    text = text:gsub(' $', '')
    return text
end

local function words(text)
    local result = {}
    for word in text:gmatch('%S+') do result[#result + 1] = word end
    return result
end

local function startsWith(text, prefix)
    return text:sub(1, #prefix) == prefix
end

local function score(name, haystack, aliases, query, tokens)
    for _, token in ipairs(tokens) do
        if not haystack:find(token, 1, true) then return nil end
    end
    if name == query or aliases[query] then return 0 end
    if startsWith(name, query) then return 1 end
    for _, word in ipairs(words(name)) do
        if startsWith(word, tokens[1]) then return 2 end
    end
    if name:find(tokens[1], 1, true) then return 3 end
    return 4 -- matched only through the detail (e.g. the zone name) or an alias
end

local function size(entry)
    return entry.service and 3 or entry.zone and 2 or entry.instance and 1 or 0
end

-- Adds normalized search keys to entries in place. Call once per entry list.
function Search.Prepare(entries)
    for _, entry in ipairs(entries) do
        entry.key = Search.Normalize(entry.name)
        entry.haystack = entry.key .. ' ' .. Search.Normalize(entry.detail)
        entry.aliasKeys = {}
        for _, alias in ipairs(entry.aliases or {}) do
            local key = Search.Normalize(alias)
            entry.aliasKeys[key] = true
            entry.haystack = entry.haystack .. ' ' .. key
        end
    end
    return entries
end

function Search.Find(entries, query, limit)
    query = Search.Normalize(query)
    if query == '' then return {} end
    local tokens = words(query)
    local hits = {}
    for _, entry in ipairs(entries) do
        local rank = score(entry.key, entry.haystack, entry.aliasKeys, query, tokens)
        if rank then hits[#hits + 1] = { entry = entry, rank = rank } end
    end
    table.sort(hits, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        local aSize, bSize = size(a.entry), size(b.entry)
        if aSize ~= bSize then return aSize > bSize end
        if a.entry.key ~= b.entry.key then return a.entry.key < b.entry.key end
        return Search.Normalize(a.entry.detail) < Search.Normalize(b.entry.detail)
    end)
    local result = {}
    for index = 1, math.min(#hits, limit or 50) do result[index] = hits[index].entry end
    return result
end

local function placeNames(place)
    local label = place.label:gsub('%s*%([%d%.]+, [%d%.]+%)$', '')
    return Search.Normalize(table.concat({ label, place.subzone or '', place.zone or '' }, ' '))
end

local function countFound(text, tokens)
    local found = 0
    for _, token in ipairs(tokens) do
        if text:find(token, 1, true) then found = found + 1 end
    end
    return found
end

-- The tasks where every word typed is in the text, the item's name or the name
-- of any location (a spot's coordinates don't count). Open tasks first, then
-- best match in the text, then the order given.
-- Returns { { task, place }, ... }: place is the location that names the most
-- of the words, the first one when none does, nil when the task has none.
-- A blank query is no search: it returns nil, not an empty list.
function Search.Tasks(tasks, query)
    query = Search.Normalize(query)
    if query == '' then return nil end
    local tokens = words(query)
    local hits = {}
    for index, task in ipairs(tasks) do
        local name = Search.Normalize(task.text)
        local haystack = name .. ' ' .. Search.Normalize(task.item and task.item.name)
        local best, bestFound = nil, -1
        for _, location in ipairs(Places.Of(task)) do
            local where = placeNames(location.place)
            local found = countFound(where, tokens)
            if found > bestFound then best, bestFound = location.place, found end
            haystack = haystack .. ' ' .. where
        end
        local rank = score(name, haystack, {}, query, tokens)
        if rank then hits[#hits + 1] = { task = task, place = best, rank = rank, index = index } end
    end
    table.sort(hits, function(a, b)
        if a.task.done ~= b.task.done then return not a.task.done end
        if a.rank ~= b.rank then return a.rank < b.rank end
        return a.index < b.index
    end)
    local result = {}
    for index, hit in ipairs(hits) do result[index] = { task = hit.task, place = hit.place } end
    return result
end

-- Where the words typed are in any text shown for a result, to highlight them:
-- { { from, to }, ... } for text:sub(from, to), in order, never overlapping.
-- Cut the text up before Kit.Escape, which moves everything after a pipe.
function Search.Ranges(text, query)
    local folded, starts, stops = {}, {}, {}
    for from, character in text:gmatch('()([%z\1-\127\194-\244][\128-\191]*)') do
        local plain = character:lower()
        plain = FOLDED[plain] or plain
        for _ = 1, #plain do
            starts[#starts + 1], stops[#stops + 1] = from, from + #character - 1
        end
        folded[#folded + 1] = plain
    end
    folded = table.concat(folded)

    local marked = {}
    for _, token in ipairs(words(Search.Normalize(query))) do
        local from, to = folded:find(token, 1, true)
        while from do
            for at = starts[from], stops[to] do marked[at] = true end
            from, to = folded:find(token, to + 1, true)
        end
    end
    local ranges = {}
    for at = 1, #text do
        if marked[at] and marked[at - 1] then
            ranges[#ranges][2] = at
        elseif marked[at] then
            ranges[#ranges + 1] = { at, at }
        end
    end
    return ranges
end

return Search
