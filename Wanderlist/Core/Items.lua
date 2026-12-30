-- Shopping tasks: "Buy 20 Silk Cloth". Plain Lua only.
--
-- A task's `item` is { id, name, count }. The task's text says how many, so
-- there's no second place to change it: the count is the number beside the
-- item's name, and a text without the name is no longer about the item.
local _, ns = ...
ns = ns or {}

local Items = {}
ns.Items = Items

Items.MAX_COUNT = 9999

local function whole(value, most)
    return type(value) == 'number' and value >= 1 and value <= most and value == math.floor(value)
end

function Items.Valid(item)
    return type(item) == 'table' and whole(item.id, 2 ^ 31) and whole(item.count, Items.MAX_COUNT)
        and type(item.name) == 'string' and item.name ~= ''
end

function Items.Copy(item)
    return item and { id = item.id, name = item.name, count = item.count } or nil
end

-- The item with the count the text gives it, or nil when the text doesn't
-- name it: 'Buy 20 Silk Cloth', '20x Silk Cloth', 'Silk Cloth x20', or
-- 'Silk Cloth' for one.
function Items.FromText(item, text)
    local from, to = text:lower():find(item.name:lower(), 1, true)
    if not from then return nil end
    local count = text:sub(1, from - 1):match('(%d+)%s*[xX]?%s*$') or text:sub(to + 1):match('^%s*[xX]%s*(%d+)')
    count = math.max(1, math.min(Items.MAX_COUNT, tonumber(count) or 1))
    return { id = item.id, name = item.name, count = count }
end

-- The ID and name in one of the game's item links, or nil.
function Items.FromLink(link)
    if type(link) ~= 'string' then return nil end
    local id, name = link:match('|Hitem:(%d+)[^|]*|h%[(.-)%]|h')
    name = name and name:gsub('|A.-|a', ''):gsub('|T.-|t', ''):gsub('%s+$', '')
    if not name or name == '' or name:find('|', 1, true) then return nil end
    return { id = tonumber(id), name = name, count = 1 }
end

return Items
