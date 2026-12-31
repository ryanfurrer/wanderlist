-- Ways to look at the task list: by kind of task, what you can do where you
-- are, and by reset. Plain Lua only; UI/ListLayouts.lua draws them.
local _, ns = ...
ns = ns or {}
local Groups, Places, Farm, Match, Services, Due = ns.Groups, ns.Places, ns.Farm, ns.Match, ns.Services, ns.Due

local Views = {}
ns.Views = Views

Views.KINDS = { 'all', 'shopping', 'farming', 'quests', 'repeating' }
Views.NAMES = { all = 'All', shopping = 'Shopping', farming = 'Farming', quests = 'Quests', repeating = 'Repeating' }
Views.HERE = '#here'

local BUYING = { buy = true, purchase = true }
local FARMING = { farm = true, gather = true, mine = true }

local function isFarming(task)
    if task.quest then return false end
    if task.item and Farm.Goal(task.text, { task.item }) then return true end
    return FARMING[task.text:lower():match('^%s*(%a+)')] == true
end

local function isShopping(task)
    if task.quest or isFarming(task) then return false end
    return task.item ~= nil or BUYING[task.text:lower():match('^%s*(%a+)')] == true
end

local TESTS = {
    all = function() return true end,
    shopping = isShopping,
    farming = isFarming,
    quests = function(task) return task.quest ~= nil end,
    repeating = function(task) return task.repeats ~= nil end,
}

-- Whether a task is of a kind. A repeating shopping task is both.
function Views.Is(task, kind) return TESTS[kind](task) end

function Views.OfKind(tasks, kind)
    local result = {}
    for _, task in ipairs(tasks) do
        if Views.Is(task, kind) then result[#result + 1] = task end
    end
    return result
end

-- The tasks for a kind's view. With goalsHidden, All leaves the farming goals
-- out, and they come back second.
function Views.Listed(tasks, kind, goalsHidden)
    if kind ~= 'all' or not goalsHidden then return Views.OfKind(tasks, kind), {} end
    local listed, hidden = {}, {}
    for _, task in ipairs(tasks) do
        local list = isFarming(task) and hidden or listed
        list[#list + 1] = task
    end
    return listed, hidden
end

-- The kinds among these tasks' open ones, in the order of KINDS:
--   { { kind, count }, ... }
function Views.KindsIn(tasks)
    local kinds = {}
    for _, kind in ipairs(Views.KINDS) do
        local count = kind == 'all' and 0 or Views.Open(Views.OfKind(tasks, kind))
        if count > 0 then kinds[#kinds + 1] = { kind = kind, count = count } end
    end
    return kinds
end

local NOUNS = {
    shopping = { 'shopping task', 'shopping tasks' }, farming = { 'farming goal', 'farming goals' },
    quests = { 'quest', 'quests' }, repeating = { 'repeating task', 'repeating tasks' },
}

-- '1 quest', '3 farming goals'
function Views.CountText(kind, count)
    return string.format('%d %s', count, NOUNS[kind][count == 1 and 1 or 2])
end

function Views.Open(tasks)
    local open = 0
    for _, task in ipairs(tasks) do
        if not task.done then open = open + 1 end
    end
    return open
end

-- What you can do where you are, as one section with no header of its own, and
-- the tasks left over. A bank or a vendor in this zone counts.
-- here: { zone, zoneMapID, faction, ids = { [task id] = true } (tasks matched here) }
function Views.Here(tasks, here)
    local function covers(place)
        if place.kind == 'instance' then return Groups.KeyOfPlace(place) == here.zone end
        return Match.InZone(place, here.zoneMapID, here.faction)
    end
    local section, rest = { key = Views.HERE, zone = here.zone, covers = covers, plain = true, tasks = {} }, {}
    for _, task in ipairs(tasks) do
        local found = here.ids[task.id] == true
        for _, location in ipairs(Places.Of(task)) do found = found or covers(location.place) end
        local list = found and section.tasks or rest
        list[#list + 1] = task
    end
    section.open = Views.Open(section.tasks)
    return section, rest
end

-- The tasks for one place (a Groups key), without a header.
function Views.Place(tasks, key)
    for _, section in ipairs(Groups.Build(tasks, '')) do
        if section.key == key then
            section.plain = true
            return section
        end
    end
end

-- Farming goals, each once however many places it has, as one section without a
-- header: the ones you can work on where you are, then by date, then the nearest
-- to finished. here: as for Views.Here. progress(task): 0 to 1, or nil if unknown.
-- section.goals[task id]: { { place, here }, ... }, the ones here first.
function Views.Goals(tasks, here, progress)
    if #tasks == 0 then return {} end
    local now, rest = Views.Here(tasks, here)
    local section = { key = '#goals', zone = '', plain = true, tasks = {}, goals = {}, open = Views.Open(tasks) }
    for _, list in ipairs({ now.tasks, rest }) do
        local order, far = {}, {}
        for index, task in ipairs(list) do
            order[task.id], far[task.id] = index, math.min(1, progress(task) or 0)
        end
        table.sort(list, function(a, b)
            local sooner = Due.Before(a, b)
            if sooner ~= nil then return sooner end
            if far[a.id] ~= far[b.id] then return far[a.id] > far[b.id] end
            return order[a.id] < order[b.id]
        end)
        for _, task in ipairs(list) do
            local places, others = {}, {}
            for _, location in ipairs(Places.Of(task)) do
                local covered = now.covers(location.place)
                local into = covered and places or others
                into[#into + 1] = { place = location.place, here = covered }
            end
            for _, other in ipairs(others) do places[#places + 1] = other end
            section.goals[task.id] = places
            section.tasks[#section.tasks + 1] = task
        end
    end
    return { section }
end

local RESETS = { { repeats = 'daily', name = 'Every day' }, { repeats = 'weekly', name = 'Every week' } }

-- Repeating tasks under their resets: sections with `repeats` instead of a place.
function Views.Resets(tasks)
    local sections = {}
    for _, reset in ipairs(RESETS) do
        local section = {
            key = '#' .. reset.repeats, name = reset.name, repeats = reset.repeats, tasks = {},
            covers = function(_, index) return index == 1 end, zone = '',
        }
        for _, task in ipairs(tasks) do
            if task.repeats == reset.repeats then section.tasks[#section.tasks + 1] = task end
        end
        section.open = Views.Open(section.tasks)
        if #section.tasks > 0 then sections[#sections + 1] = section end
    end
    return sections
end

return Views
