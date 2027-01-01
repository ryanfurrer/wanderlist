-- Offline skin test: changing the skin must leave every window exactly as it looks
-- in a client that only ever had that skin. Each window is looked at in all the
-- skins, with its controls at rest, pointed at, pressed and disabled, then again
-- after every change from one skin to another, made while it's open and while it's
-- closed. Nothing may be left blank or plain white either,
-- and in Forever nothing may light up as a square box.
-- It compares what Wanderlist asks the client to draw, not the client's drawing.
-- Run from the repository root: lua tests/skins.lua  (or python tools/test.py)
--   lua tests/skins.lua gallery       only the windows named
local WANTED = {}
for _, name in ipairs(arg or {}) do WANTED[name] = true end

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
    function methods:SetWidth(width) self:SetSize(width, self.height) end
    function methods:SetHeight(height) self:SetSize(self.width, height) end
    function methods:Insert() end
end

-- Each client has its own globals, so many can run side by side.
local function newClient(theme)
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
local function window(name, open, frame) WINDOWS[#WINDOWS + 1] = { name = name, open = open, frame = frame } end
local function list(layout, after)
    return function(client)
        client.ns.app:Set('windowLayout', layout)
        client.ns.List:Open()
        client.settle()
        if after then after(client, client.ns.List) end
    end, function(ns) return ns.List.frame end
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
window('card', list('here', function(client, self) client.ns.TaskCard:Open(self.cardHost, client.ids[1]) end))
window('select', list('here', function(_, self) self:SetSelecting(true) end))
window('form', list('here', function(_, self)
    self.frame.input:SetText('Farm 20 Fadeleaf')
    self.frame.input:SetFocus()
end))
-- Every outline of the form at once, as if each control had the keyboard.
window('outlines', list('here', function(_, self)
    local f = self.frame
    f.input:SetText('Farm 20 Fadeleaf')
    f.input.scripts.OnTextChanged(f.input, true)
    self:SetDraftPlace(zone(1453))
    assert(f.card:IsVisible() and f.keep:IsVisible(), 'the whole form is open')
    for _, box in ipairs({ f.input, f.location, f.when.link.focus, f.keep.focus, f.cancel.focus, f.add.focus }) do
        box.scripts.OnEditFocusGained(box)
    end
end))
window('search', list('pages', function(_, self) self:OpenSearch() end))
window('popup', function(client) client.ns.Popup:ShowHere(client.ids) end, function(ns) return ns.Popup.frame end)
window('popup-card', function(client)
    client.ns.Popup:ShowHere(client.ids)
    client.ns.TaskCard:Open(client.ns.Popup.cardHost, client.ids[1])
end, function(ns) return ns.Popup.frame end)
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

local function open(client, window)
    window.open(client)
    client.settle()
    return assert(window.frame(client.ns), window.name .. ' has no window')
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
        if object.kind == 'FontString' then size = { object:GetStringWidth(), object:GetStringHeight() } end
        local low, high, middle = {}, {}, {}
        for point, anchor in pairs(object.all and {} or object.anchors or {}) do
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
        if object.all then
            local there = place(object.all)
            low, high = { there[1], there[2] }, { there[3], there[4] }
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

local function words(value)
    if type(value) == 'number' then return string.format('%.3g', value) end
    if type(value) ~= 'table' then return tostring(value) end
    if value.r then value = { value.r, value.g, value.b, value.a } end
    local parts = {}
    for index = 1, #value do parts[index] = words(value[index]) end
    return '(' .. table.concat(parts, ' ') .. ')'
end
local LOOKS = {
    Texture = {
        'layer', 'subLevel', 'atlas', 'texture', 'color', 'tint', 'alpha', 'gradient', 'texCoord', 'slice', 'sliceMode',
        'blendMode', 'desaturated', 'horizTile', 'vertTile', 'wrap', 'rotation',
    },
    FontString = { 'text', 'font', 'fontSize', 'flags', 'textColor', 'shadow', 'shadowOffset', 'alpha', 'justifyH', 'justifyV', 'wordWrap' },
    frame = {
        'alpha', 'enabled', 'text', 'font', 'fontSize', 'textColor', 'background', 'border', 'hitInsets', 'level', 'strata', 'checked',
        'minimum', 'maximum', 'value', 'scale', 'clipsChildren', 'mouseEnabled', 'textInsets',
    },
}
local WHITE = 'Interface\\Buttons\\WHITE8X8'
local function whole(color, least) return color and (color[1] + color[2] + color[3]) / 3 > 0.9 and (color[4] or 1) >= least end
-- What the game would show as an empty or plain white box.
local function unfinished(object, at)
    if object.object == 'Texture' then
        if not (object.atlas or object.texture or object.color) then return 'nothing to draw' end
        local big = at[3] - at[1] > 4 and at[4] - at[2] > 4
        if big and whole(object.color, 1) and not object.gradient and object:GetAlpha() > 0.9 and (not object.tint or whole(object.tint, 0)) then
            return 'plain white'
        end
    elseif object.backdrop and object.backdrop.bgFile == WHITE and whole(object.background, 0.9) then
        return 'a plain white background'
    end
end

local problems, shown = 0, 0
local function problem(...)
    problems = problems + 1
    if shown < 40 then
        shown = shown + 1
        print('FAIL ' .. table.concat({ ... }, ' '))
    end
end

-- One line for each thing in sight. It says where the thing is, not which of its
-- siblings it is: rows are reused, in any order.
local function look(object, place, path, lines, where)
    if not object.shown or object.object == 'Texture' and object:GetAlpha() == 0 then return lines end
    local at = place(object)
    local parts = { path, string.format('at %.2f %.2f %.2f %.2f', unpack(at)) }
    for _, key in ipairs(LOOKS[object.object] or LOOKS.frame) do
        local value = object[key]
        if key == 'alpha' then value = value or 1 end
        if key == 'level' then value = object:GetFrameLevel() end
        if type(value) ~= 'function' and value ~= nil and value ~= '' then parts[#parts + 1] = key .. '=' .. words(value) end
    end
    if object.backdrop then
        parts[#parts + 1] = 'backdrop=' .. words({ object.backdrop.bgFile or '-', object.backdrop.edgeFile or '-', object.backdrop.edgeSize })
    end
    lines[#lines + 1] = table.concat(parts, ' ')
    local wrong = unfinished(object, at)
    if wrong then problem(where .. ':', path, 'is', wrong) end
    for _, child in ipairs(object.children) do look(child, place, path .. '/' .. child.object, lines, where) end
    return lines
end

local function eachControl(object, visit)
    if not object.shown then return end
    if object.object ~= 'Frame' and object.scripts.OnEnter then visit(object) end
    for _, child in ipairs(object.children) do eachControl(child, visit) end
end
-- The flat, square-cornered boxes in sight.
local function boxes(object, found)
    if not object.shown then return found end
    if object.object == 'Texture' and object.color and object:GetAlpha() > 0 and (object.color[4] or 1) > 0 then found[object] = true end
    for _, child in ipairs(object.children) do boxes(child, found) end
    return found
end
-- The window, then each of its controls pointed at, pressed, left alone and disabled.
local function lookAll(client, frame, where)
    -- Like the client: an error stops that script, and is reported.
    local function run(object, event, ...)
        if not object.scripts[event] then return end
        local ok, err = pcall(object.scripts[event], object, ...)
        if not ok then table.insert(client.W.errors, err) end
    end
    local lines = look(frame, placer(client.root, frame), 'window', {}, where)
    local controls, kept = {}, {}
    eachControl(frame, function(control)
        controls[#controls + 1] = control
        if control.object == 'Slider' then kept[control] = control:GetValue() end
    end)
    for _, control in ipairs(controls) do
        local resting = boxes(frame, {})
        local function now(what)
            look(control, placer(client.root, frame), control.object .. ' ' .. what, lines, where)
            if client.ns.app:Get('theme') ~= 'forever' or what == 'left' or what == 'disabled' then return end
            for box in pairs(boxes(frame, {})) do
                if not resting[box] then problem(where .. ':', control.object, what, "lights a square box, not the game's art") break end
            end
        end
        control.mouseOver = true
        run(control, 'OnEnter')
        now('pointed at')
        if control.object == 'Button' and control.scripts.OnMouseUp then
            run(control, 'OnMouseDown', 'LeftButton')
            now('pressed')
            run(control, 'OnMouseUp', 'LeftButton')
        end
        control.mouseOver = false
        run(control, 'OnLeave')
        now('left')
        if control:IsEnabled() and control.scripts.OnDisable then
            control.enabled = false
            run(control, 'OnDisable')
            now('disabled')
            control.enabled = true
            run(control, 'OnEnable')
        end
    end
    for control, value in pairs(kept) do control:SetValue(value) end
    client.settle()
    return lines
end

---------------------------------------------------------------- the test
local SKINS = {}
for id in pairs(newClient('forever').ns.THEMES) do SKINS[#SKINS + 1] = id end
table.sort(SKINS)

-- A walk through the skins that makes every change from one to another once.
local function everyChange()
    local left, stack, walk = {}, { 1 }, {}
    for from = 1, #SKINS do
        left[from] = {}
        for to = 1, #SKINS do if to ~= from then table.insert(left[from], to) end end
    end
    while #stack > 0 do
        local here = stack[#stack]
        if #left[here] > 0 then stack[#stack + 1] = table.remove(left[here]) else table.insert(walk, 1, SKINS[table.remove(stack)]) end
    end
    return walk
end

-- The first line each look has and the other doesn't.
local function difference(fresh, changed)
    local function extra(from, other)
        local left = {}
        for _, line in ipairs(other) do left[line] = (left[line] or 0) + 1 end
        for _, line in ipairs(from) do
            if (left[line] or 0) == 0 then return line end
            left[line] = left[line] - 1
        end
    end
    local was, is = extra(fresh, changed), extra(changed, fresh)
    if was or is then return was or 'nothing', is or 'nothing' end
end

local function check(window)
    -- Looking moves things too (the last row pointed at stays picked), so every
    -- comparison is with a window that has been looked at as often: twice or more.
    local fresh = {}
    for _, skin in ipairs(SKINS) do
        local client = newClient(skin)
        lookAll(client, open(client, window), window.name .. ' in ' .. skin)
        local still = lookAll(client, window.frame(client.ns), window.name .. ' in ' .. skin)
        close(client, window)
        fresh[skin] = { open = still, closed = lookAll(client, open(client, window), window.name .. ' in ' .. skin) }
    end
    local walk = everyChange()
    for _, during in ipairs({ 'open', 'closed' }) do
        local client = newClient(walk[1])
        -- Settings is where a skin is picked, so it's there for every change.
        client.ns.options:Open('look')
        client.settle()
        lookAll(client, open(client, window), window.name)
        for step = 2, #walk do
            local from, to = walk[step - 1], walk[step]
            local where = string.format('%s, %s while it went from %s to %s', window.name, during, from, to)
            if during == 'closed' then close(client, window) end
            assert(client.ns.app:Set('theme', to))
            client.settle()
            if during == 'closed' then open(client, window) end
            local was, is = difference(fresh[to][during], lookAll(client, window.frame(client.ns), where))
            if was then problem(where .. '\n  only ever ' .. to .. ': ' .. was .. '\n  after the change: ' .. is) end
        end
        for _, err in ipairs(client.W.errors) do problem(window.name .. ', error: ' .. tostring(err):match('^[^\n]*')) end
    end
end

local checked = 0
for _, window in ipairs(WINDOWS) do
    if not next(WANTED) or WANTED[window.name] then
        local before = problems
        check(window)
        checked = checked + 1
        if problems == before then print('PASS ' .. window.name .. ' looks the same after every change of skin') end
    end
end
if problems > 0 then error(problems .. ' skin problems', 0) end
print(checked .. ' windows checked in ' .. #SKINS .. ' skins')
