-- Shopping tasks in the game: taking items into a task box, counting what's in
-- your bags, and ticking a task off once you have enough. All C_Item calls and
-- item links are here; what a task's text says about its item is Core/Items.lua.
local _, ns = ...
local app, Kit, Items, Match = ns.app, ns.Kit, ns.Items, ns.Match
local V = ns.SomethingNeedDoing.Values

local Shopping = {}
ns.Shopping = Shopping

-- Bags can read as empty until a moment after the loading screen; filling up
-- then must not look like buying.
local LOGIN_DELAY = 2

local REAGENTS, TRADE_GOODS, MISCELLANEOUS = 5, 7, 15
local MISCELLANEOUS_REAGENT = 1
local FLASH_POWDER, BLINDING_POWDER = 5140, 5530

local scope = app:Scope('shopping')
local boxes = {}
local counts, ready = {}, false

-- Bumped when the count of an item on the list changes. Views watch it.
ns.bagState = app:State({ revision = 0 })

-- How many are in your bags (not the bank), or nil when the game can't say.
function Shopping.Count(itemID)
    if not (C_Item and C_Item.GetItemCount) then return nil end
    local ok, count = pcall(C_Item.GetItemCount, itemID)
    return ok and V.Number(count) and count or nil
end

-- An item's name, or nil while the game hasn't loaded it (this asks it to).
function Shopping.Name(itemID)
    local ok, name = pcall(C_Item.GetItemNameByID, itemID)
    if ok and V.Readable(name) and type(name) == 'string' and name ~= '' then return name end
    pcall(C_Item.RequestLoadItemDataByID, itemID)
    return nil
end

-- How many of a task's item you have, or nil for a task without one (or done).
function Shopping.Have(task)
    return task.item and not task.done and Shopping.Count(task.item.id) or nil
end

-- '12 of 20 in your bags', or nil for a task without an item (or done).
function Shopping.Progress(task)
    local count = Shopping.Have(task)
    return count and string.format('%d of %d in your bags', count, task.item.count) or nil
end

---------------------------------------------------------------- task boxes

-- Puts an item in a task box: at the cursor when there's text ("Buy 20 "),
-- else as "Buy 1 Silk Cloth" with the 1 selected, ready to type over.
local function take(box, item)
    if not box:IsEnabled() then return end
    box.items[item.name] = item
    if box:GetText():match('%S') then
        box:Insert(item.name)
    else
        box:SetText('Buy 1 ' .. item.name)
        box:HighlightText(4, 5)
    end
end

local function takeFromCursor(box)
    if not GetCursorInfo then return end
    local kind, _, link = GetCursorInfo()
    local item = kind == 'item' and Items.FromLink(link)
    if not item then return end
    ClearCursor()
    box:SetFocus()
    take(box, item)
end

-- Lets a task box take items: Shift-click one while typing, or drop one on it.
function Shopping.Listen(box)
    box.items = {}
    boxes[#boxes + 1] = box
    box:HookScript('OnReceiveDrag', takeFromCursor)
    box:HookScript('OnMouseUp', takeFromCursor)
    box:HookScript('OnTextChanged', function()
        if box:GetText() == '' then box.items = {} end
    end)
end

-- The item the box's text is about, with its count, or nil: one put in the
-- box, or one named in a typed goal ("Gather 40 Copper Ore").
function Shopping.ItemIn(box)
    local longest
    for _, item in pairs(box.items) do
        local named = Items.FromText(item, box:GetText())
        if named and (not longest or #named.name > #longest.name) then longest = named end
    end
    return longest or ns.Farming.ItemIn(box:GetText())
end

local function linkClicked(link)
    local item = Items.FromLink(link)
    if not item then return end
    for _, box in ipairs(boxes) do
        if box:IsVisible() and box:HasFocus() then
            take(box, item)
            -- With no chat box to take the link, the bags go on to ask how
            -- to split the stack.
            Kit.Check(scope:After(0, 'split', function()
                if StackSplitFrame and StackSplitFrame:IsShown() then StackSplitFrame:Hide() end
            end))
            return
        end
    end
end

---------------------------------------------------------------- counting

local function openTasks()
    local tasks, character = {}, ns.CharacterKey()
    for _, task in ipairs(ns.tasks and ns.tasks:All() or {}) do
        if task.item and not task.done and Match.Visible(task, character) then tasks[#tasks + 1] = task end
    end
    return tasks
end

-- Whether an item is a spell reagent that a reagent vendor sells. The rogue
-- powders are sold by other vendors, who have none of the rest.
function Shopping.IsClassReagent(itemID)
    if itemID == FLASH_POWDER or itemID == BLINDING_POWDER then return false end
    local ok, _, _, _, _, _, classID, subclassID = pcall(C_Item.GetItemInfoInstant, itemID)
    return ok and (classID == REAGENTS
        or classID == MISCELLANEOUS and subclassID == MISCELLANEOUS_REAGENT)
end

-- Whether to remember where an item was looted: materials (the game's "trade
-- goods": ore, herbs, cloth, leather), and anything on an open task.
function Shopping.Matters(itemID)
    local ok, _, _, _, _, _, classID = pcall(C_Item.GetItemInfoInstant, itemID)
    if ok and classID == TRADE_GOODS then return true end
    for _, task in ipairs(openTasks()) do
        if task.item.id == itemID then return true end
    end
    return false
end

-- Remembers the count of items not seen before, so a task added when you
-- already have enough waits until you get more.
local function remember()
    for _, task in ipairs(openTasks()) do
        if counts[task.item.id] == nil then counts[task.item.id] = Shopping.Count(task.item.id) end
    end
end

-- Ticks off each task whose item just went up to its count or past it.
function Shopping.Check()
    if not ready then return end
    local now, changed = {}, false
    for _, task in ipairs(openTasks()) do
        local id = task.item.id
        local count, before = Shopping.Count(id), counts[id]
        if count then
            now[id] = count
            changed = changed or count ~= before
            if before and count > before and count >= task.item.count then
                if ns.Command('SetDone', task.id, true) then
                    ns.Notify(string.format('Ticked off "%s": you have %d.', Kit.Escape(task.text), count))
                end
            end
        end
    end
    counts = now
    if changed then ns.bagState:Update(function(draft) draft.revision = draft.revision + 1 end) end
end

app:OnReady(function()
    Kit.Check(scope:Event('PLAYER_ENTERING_WORLD', function()
        if ready then return end
        Kit.Check(scope:After(LOGIN_DELAY, 'ready', function()
            counts, ready = {}, true
            remember()
            ns.bagState:Update(function(draft) draft.revision = draft.revision + 1 end)
        end))
    end))
    Kit.Check(scope:Event('BAG_UPDATE_DELAYED', Shopping.Check))
    scope:Watch(ns.tasksState:Select(function(state) return state.revision end), function()
        if ready then remember() end
    end)
    if ChatFrameUtil and ChatFrameUtil.InsertLink then
        Kit.Check(scope:PostHook(ChatFrameUtil, 'InsertLink', linkClicked))
    end
end)
