-- Tracked profession recipes as tasks: one for each reagent you're short of.
-- All C_TradeSkillUI calls are here.
local _, ns = ...
local app, Match = ns.app, ns.Match
local V = ns.SomethingNeedDoing.Values

local Recipes = {}
ns.Recipes = Recipes

local BASIC = (Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic) or 1

local function call(name, ...)
    local ok, result = pcall(C_TradeSkillUI and C_TradeSkillUI[name] or error, ...)
    return ok and type(result) == 'table' and result or nil
end

-- What crafting each tracked recipe once takes, added up:
--   { { id, count }, ... } in the recipes' order, and how many recipes.
function Recipes.Needed()
    local needed, byID = {}, {}
    local recipes = call('GetRecipesTracked', false) or {}
    for _, recipeID in ipairs(recipes) do
        local schematic = call('GetRecipeSchematic', recipeID, false)
        for _, slot in ipairs(schematic and schematic.reagentSlotSchematics or {}) do
            local id = slot.reagents and slot.reagents[1] and slot.reagents[1].itemID
            if slot.required and slot.reagentType == BASIC and V.Number(id) and V.Number(slot.quantityRequired) then
                if not byID[id] then
                    byID[id] = { id = id, count = 0 }
                    needed[#needed + 1] = byID[id]
                end
                byID[id].count = byID[id].count + slot.quantityRequired
            end
        end
    end
    return needed, #recipes
end

local function onList(itemID)
    local character = ns.CharacterKey()
    for _, task in ipairs(ns.tasks:All()) do
        if task.item and task.item.id == itemID and not task.done and Match.Visible(task, character) then return true end
    end
    return false
end

-- "Gather 12 Copper Ore" for what has farming spots, else "Get 2 Copper Bar".
local function addTask(id, name, count)
    local verb = #ns.Farming.Spots(id) > 0 and 'Gather' or 'Get'
    return ns.AddTask(string.format('%s %d %s', verb, count, name), false, { id = id, name = name, count = count })
end

-- Adds a task for each reagent the bags don't have enough of, and says so.
function Recipes.AddMissing()
    if not ns.tasks then return end
    local needed, recipes = Recipes.Needed()
    if recipes == 0 then
        return ns.Notify("You aren't tracking any recipes. Track one in your profession's window first.")
    end
    local missing = {}
    for _, reagent in ipairs(needed) do
        if (ns.Shopping.Count(reagent.id) or 0) < reagent.count and not onList(reagent.id) then
            reagent.name = ns.Shopping.Name(reagent.id)
            missing[#missing + 1] = reagent
        end
    end
    if #missing == 0 then
        return ns.Notify('Nothing to add: every reagent for your tracked recipes is in your bags or on your list.')
    end
    local added, unnamed = 0, 0
    for _, reagent in ipairs(missing) do
        if not reagent.name then
            unnamed = unnamed + 1
        elseif addTask(reagent.id, reagent.name, reagent.count) then
            added = added + 1
        end
    end
    if added > 0 then
        ns.Notify(added == 1 and 'Added 1 reagent to your list.' or string.format('Added %d reagents to your list.', added))
    end
    if unnamed > 0 then
        ns.Notify("The game hasn't loaded some reagents' names yet. Try again in a moment to add them.")
    end
end

app:OnReady(function()
    if not (Menu and Menu.ModifyMenu) then return end
    Menu.ModifyMenu('MENU_PROFESSIONS_RECIPE_TRACKER', function(_, root)
        root:CreateDivider()
        root:CreateButton('Add to Wanderlist: missing reagents for all tracked recipes', Recipes.AddMissing)
    end)
end)
