-- The vendors you've opened: where they stand and what they sell. Plain Lua
-- only; Vendors.lua reads the game.
--
-- Kept in WanderlistVendors, apart from the tasks:
--   { version, vendors = { ['mapID:name'] = { name, mapID, x, y, subzone, faction?,
--       classReagents = true|nil, items = { [itemID] = true } } } }
local _, ns = ...
ns = ns or {}

local Vendors = {}
ns.VendorBook = Vendors

Vendors.VERSION = 1

local function whole(value)
    return type(value) == 'number' and value >= 1 and value < math.huge and value == math.floor(value)
end

local function named(value) return type(value) == 'string' and value ~= '' end

local function unit(value) return type(value) == 'number' and value >= 0 and value <= 1 end

local function clean(vendor)
    if type(vendor) ~= 'table' or not (named(vendor.name) and named(vendor.subzone) and whole(vendor.mapID)) then return nil end
    if not (unit(vendor.x) and unit(vendor.y) and type(vendor.items) == 'table') then return nil end
    local items = {}
    for id, sold in pairs(vendor.items) do
        if whole(id) and sold == true then items[id] = true end
    end
    if next(items) == nil then return nil end
    local faction = vendor.faction
    return {
        name = vendor.name, mapID = vendor.mapID, x = vendor.x, y = vendor.y, subzone = vendor.subzone,
        faction = (faction == 'Alliance' or faction == 'Horde') and faction or nil,
        classReagents = vendor.classReagents == true or nil, items = items,
    }
end

local function keyOf(vendor) return vendor.mapID .. ':' .. vendor.name end

-- A clean copy of the saved table, without entries that make no sense; or nil
-- and why when it's from an unknown version (leave the original untouched).
function Vendors.Normalize(saved)
    local db = { version = Vendors.VERSION, vendors = {} }
    if saved == nil then return db end
    if type(saved) ~= 'table' or saved.version ~= Vendors.VERSION then
        return nil, 'WanderlistVendors has an unknown version.'
    end
    for _, vendor in pairs(type(saved.vendors) == 'table' and saved.vendors or {}) do
        local good = clean(vendor)
        if good then db.vendors[keyOf(good)] = good end
    end
    return db
end

-- Remembers a vendor you opened, adding to what it was known to sell. Returns
-- whether that's a new vendor, or something new it sells.
function Vendors.Learn(db, vendor)
    local new = clean(vendor)
    if not new then return false end
    local key = keyOf(new)
    local known = db.vendors[key]
    local news = known == nil or (new.classReagents and not known.classReagents) or false
    for id in pairs(known and known.items or {}) do new.items[id] = true end
    for id in pairs(new.items) do news = news or not known.items[id] end
    new.classReagents = new.classReagents or known and known.classReagents or nil
    db.vendors[key] = new
    return news
end

-- The spots a learned service's place stands for (Services.Learned), by name.
function Vendors.Spots(db, place)
    local spots = {}
    for _, vendor in pairs(db.vendors) do
        local fits = vendor.classReagents
        if place.item then fits = vendor.items[place.item] end
        if fits then
            spots[#spots + 1] = {
                mapID = vendor.mapID, x = vendor.x, y = vendor.y, name = vendor.subzone,
                label = vendor.name, faction = vendor.faction,
            }
        end
    end
    table.sort(spots, function(a, b)
        if a.mapID ~= b.mapID then return a.mapID < b.mapID end
        return a.label < b.label
    end)
    return spots
end

return Vendors
