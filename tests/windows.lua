-- Every window and state of Wanderlist, for the tests that look at them all. Opening
-- one fails unless it's really in sight. Returns what skins.lua and layout.lua share.
---------------------------------------------------------------- a client
local ZONES = { [1453] = 'Stormwind City', [1429] = 'Elwynn Forest', [1437] = 'Wetlands' }
local function zone(mapID) return { kind = 'zone', mapID = mapID, zone = ZONES[mapID], label = ZONES[mapID] } end

local function stubWorld(env, client)
    local function nothing() end
    env.DEFAULT_CHAT_FRAME = { AddMessage = nothing }
    env.UISpecialFrames, env.date, env.PlaySound = {}, os.date, nothing
    env.time = function() return 1700000000 end
    env.UnitName = function() return 'Tester' end
    env.GetNormalizedRealmName = function() return 'Realm' end
    env.InCombatLockdown = function() return false end
    env.GetCursorPosition = function() return 0, 0 end
    env.GetSubZoneText = function() return '' end
    env.GetRealZoneText = function() return ZONES[1453] end
    env.Minimap = env.CreateFrame('Frame', 'Minimap', env.UIParent)
    env.C_Map = {
        GetBestMapForUnit = function() return 1453 end,
        GetMapInfo = function(id)
            if ZONES[id] then return { mapID = id, name = ZONES[id], mapType = 3, parentMapID = 13 } end
            return id == 13 and { mapID = 13, name = 'Eastern Kingdoms', mapType = 2, parentMapID = 0 } or nil
        end,
        GetPlayerMapPosition = nothing,
        GetMapChildrenInfo = function(parent)
            local children = {}
            for id, name in pairs(parent == 13 and ZONES or {}) do
                children[#children + 1] = { mapID = id, name = name, mapType = 3, parentMapID = 13 }
            end
            return children
        end,
    }
    env.C_Item = { GetItemCount = function(id) return id == 2772 and 26 or 20 end }
    local quests = { { title = ZONES[1429], isHeader = true }, { title = 'The Fargodeep Mine', questID = 62 }, { title = 'Princess Must Die!', questID = 88 } }
    env.C_QuestLog = {
        GetNumQuestLogEntries = function() return #quests end,
        GetInfo = function(index)
            local quest = quests[index]
            return { title = quest.title, isHeader = quest.isHeader == true, questID = quest.questID or 0, isHidden = false }
        end,
        IsComplete = function() return false end,
        ReadyForTurnIn = function() return false end,
        IsQuestFlaggedCompleted = function() return false end,
    }
    local methods = client.methods
    function methods:Raise() end
    function methods:SetWidth(width)
        self.givenWidth = width
        self:SetSize(width, self.height)
    end
    function methods:SetHeight(height)
        self.givenHeight = height
        self:SetSize(self.width, height)
    end
    function methods:Insert() end
end

-- Each client has its own globals, so many can run side by side.
-- prepare: changes the client's objects before the add-on loads.
local function newClient(theme, prepare)
    local client = {}
    local env = setmetatable({}, { __index = _G })
    env._G = env
    function env.loadfile(path)
        local chunk, err = loadfile(path)
        return chunk and setfenv(chunk, env), err
    end
    function env.dofile(path) return assert(env.loadfile(path))() end
    client.W, client.methods = env.dofile('tests/client.lua')
    stubWorld(env, client)
    client.root = env.UIParent
    if prepare then prepare(client.methods, client.root) end

    local ns = {}
    client.ns = ns
    for _, file in ipairs({ 'Core', 'Diagnostics', 'Scope', 'State', 'Settings', 'UI', 'Options' }) do
        env.loadfile('Wanderlist/Libs/SomethingNeedDoing/src/' .. file .. '.lua')('Wanderlist', ns)
    end
    for line in io.lines('Wanderlist/Wanderlist.toc') do
        line = line:gsub('\r', '')
        if line:match('%.lua$') and not line:match('^#') then env.loadfile('Wanderlist/' .. line:gsub('\\', '/'))('Wanderlist', ns) end
    end
    function client.settle() for _ = 1, 3 do client.W.tick(0.1) end end

    client.W.event('ADDON_LOADED', 'Wanderlist')
    client.W.event('PLAYER_LOGIN')
    client.W.event('PLAYER_ENTERING_WORLD')
    client.settle()
    assert(ns.app:SetMany({ theme = theme, animations = false, listMoved = true, popupEnabled = false }))
    client.ids = {}
    local function add(text, place, item)
        local _, task = ns.AddTask(text, place or false, item)
        client.ids[#client.ids + 1] = task.id
        return task.id
    end
    local ore = add('Gather 40 Iron Ore', zone(1453), { id = 2772, name = 'Iron Ore', count = 40 })
    ns.Command('AddPlace', ore, zone(1437))
    add('Buy 20 Silk Cloth', zone(1453), { id = 4306, name = 'Silk Cloth', count = 20 })
    ns.Command('SetWhen', add('Collect mail', zone(1429)), nil, 'daily')
    add('Decide on a second profession')
    client.settle()
    return client
end

---------------------------------------------------------------- the windows
local WINDOWS = {}
-- parts: what has to be in sight for this to be the state it's named after.
local function window(name, open, frame, parts)
    WINDOWS[#WINDOWS + 1] = { name = name, open = open, frame = frame, parts = parts }
end
local function list(layout, after, parts)
    return function(client)
        client.ns.app:Set('windowLayout', layout)
        client.ns.List:Open()
        client.settle()
        if after then after(client, client.ns.List) end
    end, function(ns) return ns.List.frame end, parts
end
-- width: narrow enough for tabs, or for the names to go above their controls.
local function settings(page, width, after)
    return function(client)
        assert(client.ns.options:Open(page))
        local frame = client.ns.options.frame
        frame:SetSize(width or 760, 700)
        client.settle()
        if after then after(client, client.ns.options) end
    end, function(ns) return ns.options.frame end
end
-- The row's control on the page that's open.
local function field(self, name)
    for _, row in ipairs(self.page.built) do if row.spec.name == name then return row.field end end
end
for _, layout in ipairs({ 'here', 'filter', 'tabs', 'pages' }) do window(layout, list(layout)) end
local function cardParts(ns) return { ns.TaskCard.frame, ns.TaskCard.content } end
window('card', list('here', function(client, self) client.ns.TaskCard:Open(self.cardHost, client.ids[1]) end, cardParts))
window('select', list('here', function(_, self) self:SetSelecting(true) end, function(ns) return { ns.List.selecting and ns.List.frame.select or false } end))
local function typeTask(self)
    local f = self.frame
    f.input:SetText('Farm 20 Fadeleaf')
    f.input.scripts.OnTextChanged(f.input, true)
    self:SetDraftPlace(zone(1453))
end
local function formParts(ns)
    local f = ns.List.frame
    return { f.card, f.location, f.when.link, f.keep, f.cancel, f.add }
end
window('form', list('here', function(_, self)
    typeTask(self)
    self.frame.input:SetFocus()
end, formParts))
-- Every outline of the form at once, as if each control had the keyboard.
window('outlines', list('here', function(_, self)
    local f = self.frame
    typeTask(self)
    for _, box in ipairs({ f.input, f.location, f.when.link.focus, f.keep.focus, f.cancel.focus, f.add.focus }) do
        box.scripts.OnEditFocusGained(box)
    end
end, formParts))
window('search', list('pages', function(_, self) self:OpenSearch() end, function(ns) return { ns.List.frame.search, ns.List.frame.closeSearch } end))
window('popup', function(client) client.ns.Popup:ShowHere(client.ids) end, function(ns) return ns.Popup.frame end)
window('popup-card', function(client)
    client.ns.Popup:ShowHere(client.ids)
    client.ns.TaskCard:Open(client.ns.Popup.cardHost, client.ids[1])
end, function(ns) return ns.Popup.frame end, cardParts)
for _, page in ipairs({ 'look', 'list', 'add', 'popup', 'map', 'profiles' }) do window('settings-' .. page, settings(page)) end
window('settings-tabs', settings('look', 600))
window('settings-icons', settings('popup', 340, function(client) client.ns.app:Set('popupSound', false) end))
window('settings-asking', settings('profiles', 600, function(client, self)
    client.ns.app.profiles:Duplicate('Raiding')
    client.settle()
    field(self, 'Start over').button.scripts.OnClick()
end))
window('gallery', function(client) client.ns.Gallery:Toggle() end, function(ns) return ns.Gallery.frame end)
window('confirm', function(client)
    client.ns.Confirm:Open({ title = 'Delete 3 tasks?', body = 'You can undo this.', confirm = 'Delete' })
end, function(ns) return ns.Confirm.frame end)
window('whats-new', function(client) client.ns.WhatsNew:Open() end, function(ns) return ns.WhatsNew.frame end)
window('export', function(client) client.ns.ShareText:CopyAll() end, function(ns) return ns.ShareText.copy end)
window('import', function(client) client.ns.ShareText:OpenAdd() end, function(ns) return ns.ShareText.add end)
window('quests', function(client) client.ns.QuestPicker:Open() end, function(ns) return ns.QuestPicker.frame end)
window('quick-add', function(client) client.ns.QuickAdd:Open(zone(1437)) end, function(ns) return ns.QuickAdd.frame end)
window('places', list('here', function(client, self)
    client.ns.PlacePicker:Open(self.frame.add, { allowNone = true, onChoose = function() end })
end), nil)
WINDOWS[#WINDOWS].frame = function(ns) return ns.PlacePicker.frame end

local function showing(client, window)
    local frame = assert(window.frame(client.ns), window.name .. ' has no window')
    assert(frame:IsVisible(), window.name .. ' is not open')
    for index, part in ipairs(window.parts and window.parts(client.ns) or {}) do
        assert(part and part:IsVisible(), window.name .. ': part ' .. index .. ' of it is not showing')
    end
    return frame
end
local function open(client, window)
    window.open(client)
    client.settle()
    return showing(client, window)
end
local function close(client, window)
    local self = client.ns.List
    client.ns.TaskCard:Close()
    if self.frame then
        self:SetSelecting(false)
        self:CloseSearch()
        self:DropDraft()
        self.frame:Hide()
    end
    window.frame(client.ns):Hide()
    client.settle()
end

---------------------------------------------------------------- what's drawn
local AT = {
    TOPLEFT = { 0, 0 }, TOP = { 0.5, 0 }, TOPRIGHT = { 1, 0 }, LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 }, RIGHT = { 1, 0.5 },
    BOTTOMLEFT = { 0, 1 }, BOTTOM = { 0.5, 1 }, BOTTOMRIGHT = { 1, 1 },
}
-- Where an object is in a window, from its anchors: left, top, right, bottom. Where
-- the window itself is isn't up to the skin.
local function placer(root, window)
    local known = { [root] = { 0, 0, root:GetWidth(), root:GetHeight() } }
    local function place(object)
        if known[object] then return known[object] end
        local own = { 0, 0, 0, 0 }
        known[object] = own
        local size = { object.width or 0, object.height or 0 }
        if object.kind == 'FontString' then
            local width, height = object.givenWidth or 0, object.givenHeight or 0
            size = { width > 0 and width or object:GetStringWidth(), height > 0 and height or object:GetStringHeight() }
        end
        local low, high, middle = {}, {}, {}
        for point, anchor in pairs(object.fills and {} or object.anchors or {}) do
            local to, toPoint, x, y = object.parent, point, anchor[2], anchor[3]
            if type(anchor[2]) == 'table' then
                to, toPoint, x, y = anchor[2], anchor[3], anchor[4], anchor[5]
                if type(toPoint) ~= 'string' then toPoint, x, y = point, anchor[3], anchor[4] end
            elseif type(anchor[2]) == 'string' then
                toPoint, x, y = anchor[2], anchor[3], anchor[4]
            end
            local there, offset = place(to or root), { x or 0, -(y or 0) }
            for axis = 1, 2 do
                local at = there[axis] + (there[axis + 2] - there[axis]) * AT[toPoint][axis] + offset[axis]
                local side = AT[point][axis]
                if side == 0 then low[axis] = at elseif side == 1 then high[axis] = at else middle[axis] = at end
            end
        end
        if object.fills then
            local there = place(object.fills)
            low, high = { there[1], there[2] }, { there[3], there[4] }
        end
        if object.parent and object.parent.child == object then
            local there = place(object.parent)
            low, high, middle = { there[1], there[2] - (object.parent.offset or 0) }, {}, {}
        end
        for axis = 1, 2 do
            local from = low[axis] or high[axis] and high[axis] - size[axis] or (middle[axis] or 0) - size[axis] / 2
            own[axis], own[axis + 2] = from, high[axis] or from + size[axis]
        end
        return own
    end
    local corner = place(window)
    return function(object)
        local at = place(object)
        return { at[1] - corner[1], at[2] - corner[2], at[3] - corner[1], at[4] - corner[2] }
    end
end

local function named(names)
    if #names == 0 then return WINDOWS end
    local found = {}
    for _, name in ipairs(names) do
        local before = #found
        for _, window in ipairs(WINDOWS) do
            if window.name == name then found[#found + 1] = window end
        end
        assert(#found > before, 'no window called ' .. name)
    end
    return found
end

return { newClient = newClient, WINDOWS = WINDOWS, named = named, open = open, showing = showing, close = close, placer = placer, zone = zone }
