-- Type-to-search over places. Plain Lua only.
--
-- entries: { { name = 'Goldshire', detail = 'Elwynn Forest', zone = true|nil, instance = true|nil,
--   service = true|nil, aliases = { other names }|nil, ... }, ... }
-- Every word typed must appear in the entry's name, detail or aliases. Best matches first:
-- exact name or alias, name prefix, a word in the name starting with the query, then
-- anything else. Ties: "Any bank" and such, then zones, then dungeons and raids,
-- then alphabetical.
local _, ns = ...
ns = ns or {}

local Search = {}
ns.Search = Search

-- Lowercase and drop punctuation so "lions pride" finds "Lion's Pride Inn";
-- hyphens become spaces so "cut throat" finds "Cut-Throat Alley".
-- Only ASCII punctuation is touched; accented letters are kept.
function Search.Normalize(text)
    text = tostring(text or ''):lower()
    text = text:gsub('%-', ' ')
    text = text:gsub("[%'%.,:!%?%(%)\"]", '')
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

return Search
