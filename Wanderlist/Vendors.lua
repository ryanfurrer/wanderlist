-- Remembers each vendor you open: where it stands and what it sells, for "Any
-- reagent vendor" and "Any vendor that sells it". What's kept is Core/Vendors.lua.
local _, ns = ...
local app, Kit, Book = ns.app, ns.Kit, ns.VendorBook
local V = ns.SomethingNeedDoing.Values

local scope = app:Scope('vendors')
local db = Book.Normalize(nil)

-- Changes when a vendor or something it sells is new. Views watch it.
ns.vendorState = app:State({ revision = 0 })

local function readable(fn, ...)
    local ok, value = pcall(fn, ...)
    return ok and V.Readable(value) and value or nil
end

local function goods()
    local items, reagents = {}, false
    local count = readable(GetMerchantNumItems)
    for index = 1, V.Number(count) and count or 0 do
        local id = readable(GetMerchantItemID, index)
        if V.Number(id) then
            items[id] = true
            reagents = reagents or ns.Shopping.IsClassReagent(id)
        end
    end
    return items, reagents
end

local function learn()
    local place = ns.Locator.Capture('spot')
    if not place or place.kind ~= 'spot' then return end
    local items, reagents = goods()
    local news = Book.Learn(db, {
        name = readable(UnitName, 'npc'), faction = readable(UnitFactionGroup, 'npc'),
        mapID = place.mapID, x = place.x, y = place.y, subzone = place.subzone or place.zone,
        items = items, classReagents = reagents,
    })
    if not news then return end
    ns.vendorState:Update(function(draft) draft.revision = draft.revision + 1 end)
    ns.Tracker.Check(false)
end

app:OnReady(function()
    local saved, err = Book.Normalize(WanderlistVendors)
    if saved then
        db, WanderlistVendors = saved, saved
    else
        app.log:Error(err)
    end
    ns.Services.Learned = function(place) return Book.Spots(db, place) end
    Kit.Check(scope:Event('MERCHANT_SHOW', learn))
    Kit.Check(scope:Event('MERCHANT_UPDATE', learn))
end)
