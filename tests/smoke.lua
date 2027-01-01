-- Offline smoke test: boots the whole addon (SND + Wanderlist, in TOC order) on
-- SND's WoW boundary fixture and walks through the main flows. It catches load
-- errors, nil calls and broken wiring. It is NOT a rendering test: layout,
-- skins, fonts and real C_Map data still need the game client.
-- Run from the repository root: lua tests/smoke.lua  (or python tools/test.py)
local SND_DIR = 'Wanderlist/Libs/SomethingNeedDoing/'
local W, methods = dofile('tests/client.lua')
local function point(frame, on)
    frame.mouseOver = on
    frame.scripts[on and 'OnEnter' or 'OnLeave'](frame)
end
-- The minimap: 140 wide, centered at (1000, 500); the cursor is at (1000, 600).
Minimap = CreateFrame('Frame', 'Minimap', UIParent)
Minimap:SetSize(140, 140)
function Minimap:GetCenter() return 1000, 500 end
function Minimap:GetEffectiveScale() return 1 end
local cursor = { 1000, 600 }
function GetCursorPosition() return cursor[1], cursor[2] end
-- Like the client: a frame that has never been anchored has no position, so
-- geometry helpers (SND's PlacePopup/KeepOnScreen) can't place it.
local function anchored(frame) return frame == UIParent or (frame.points and #frame.points > 0) end
local fixtureLeft, fixtureBottom = methods.GetLeft, methods.GetBottom
function methods:GetLeft() if anchored(self) then return fixtureLeft(self) end end
function methods:GetBottom() if anchored(self) then return fixtureBottom(self) end end

-- The fixture's menu root only knows buttons and radios; add the rest of the
-- MenuUtil description API used by Wanderlist, including nested submenus.
local createContextMenu = MenuUtil.CreateContextMenu
local lastMenu
local function decorate(node, baseCreateButton)
    node.rows = node.rows or {}
    function node:CreateButton(...)
        local row = baseCreateButton(self, ...)
        return decorate(row, baseCreateButton)
    end
    function node:CreateTitle(label) local row = self:CreateButton(label); row.title = true; return row end
    function node:CreateDivider() end
    function node:CreateCheckbox(label, selected, choose) return self:CreateButton(label, choose) end
    function node:CreateRadio(label, selected, choose)
        local row = self:CreateButton(label, choose)
        row.selected = selected
        return row
    end
    function node:SetEnabled(value) self.disabled = not value end
    function node:SetScrollMode(extent) self.scrollExtent = extent end
    return node
end
function MenuUtil.CreateContextMenu(owner, build)
    return createContextMenu(owner, function(o, root)
        decorate(root, root.CreateButton)
        lastMenu = root
        build(o, root)
    end)
end
-- Finds a menu item by label prefix, searching submenus.
local function menuItem(node, prefix)
    for _, row in ipairs(node.rows or {}) do
        if type(row.label) == 'string' and row.label:sub(1, #prefix) == prefix then return row end
        local found = menuItem(row, prefix)
        if found then return found end
    end
end

local function menuLabel(node, label)
    for _, row in ipairs(node.rows or {}) do
        if row.label == label then return row end
        local found = menuLabel(row, label)
        if found then return found end
    end
end

local chat = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, message) chat[#chat + 1] = message end }
UISpecialFrames = {}
SOUNDKIT = { MAP_PING = 1 }
local sounds = 0
function PlaySound() sounds = sounds + 1 end
local clock = 1700000000
function time() return clock end
date = os.date
local resets = { daily = 3600, weekly = 90000 }
C_DateAndTime = {
    GetSecondsUntilDailyReset = function() return resets.daily end,
    GetSecondsUntilWeeklyReset = function() return resets.weekly end,
}
function UnitName() return 'Tester' end
function GetNormalizedRealmName() return 'Realm' end
function IsShiftKeyDown() return false end
local combat = false
function InCombatLockdown() return combat end
Enum = { UIMapType = { Continent = 2, Zone = 3, Micro = 5 } }
function CreateVector2D(x, y) return { x = x, y = y, GetXY = function(v) return v.x, v.y end } end

-- A tiny world: Azeroth > Eastern Kingdoms > Stormwind / Elwynn Forest (> Goldshire inn) / Wetlands.
local MAPS = {
    [947] = { name = 'Azeroth', mapType = 1, parentMapID = 0 },
    [13] = { name = 'Eastern Kingdoms', mapType = 2, parentMapID = 947 },
    [1453] = { name = 'Stormwind City', mapType = 3, parentMapID = 13 },
    [1429] = { name = 'Elwynn Forest', mapType = 3, parentMapID = 13 },
    [1437] = { name = 'Wetlands', mapType = 3, parentMapID = 13 },
    [9001] = { name = 'Lion\'s Pride Inn', mapType = 5, parentMapID = 1429 },
}
local player = {}
local mapPin
local function moveTo(mapID, subzone, x, y)
    player.mapID, player.subzone, player.x, player.y = mapID, subzone or '', x, y
end
C_Map = {
    GetBestMapForUnit = function() return player.mapID end,
    GetMapInfo = function(id) return MAPS[id] end,
    GetPlayerMapPosition = function(mapID)
        if not player.x then return nil end
        local id = player.mapID
        while id and id ~= 0 do
            if id == mapID then return CreateVector2D(player.x, player.y) end
            id = MAPS[id] and MAPS[id].parentMapID
        end
    end,
    GetMapWorldSize = function() return 1000, 1000 end,
    GetMapChildrenInfo = function(parent, mapType, all)
        local result = {}
        for id, info in pairs(MAPS) do
            local ancestor = info.parentMapID
            local match = ancestor == parent
            while all and not match and ancestor and ancestor ~= 0 do
                ancestor = MAPS[ancestor] and MAPS[ancestor].parentMapID
                match = ancestor == parent
            end
            if match and (mapType == nil or info.mapType == mapType) then
                result[#result + 1] = { mapID = id, name = info.name, mapType = info.mapType, parentMapID = info.parentMapID }
            end
        end
        return result
    end,
    GetUserWaypoint = function()
        if mapPin then return { uiMapID = mapPin.mapID, position = CreateVector2D(mapPin.x, mapPin.y) } end
    end,
    CanSetUserWaypointOnMap = function(mapID) return MAPS[mapID] ~= nil and MAPS[mapID].mapType == 3 end,
    SetUserWaypoint = function(point)
        mapPin = { mapID = point.uiMapID, x = point.position.x, y = point.position.y }
        return true
    end,
}
UiMapPoint = {
    CreateFromCoordinates = function(mapID, x, y) return { uiMapID = mapID, position = CreateVector2D(x, y) } end,
}
local superTracked, trackedQuest = false, nil
C_SuperTrack = {
    SetSuperTrackedUserWaypoint = function(on) superTracked = on end,
    SetSuperTrackedQuestID = function(questID) trackedQuest = questID end,
    GetSuperTrackedQuestID = function() return trackedQuest end,
}
-- Clicks on "|Haddon:...|h" chat links reach addons through this event.
EventRegistry = { callbacks = {} }
function EventRegistry:RegisterCallback(event, callback, owner)
    self.callbacks[event] = self.callbacks[event] or {}
    table.insert(self.callbacks[event], { callback = callback, owner = owner })
end
function EventRegistry:TriggerEvent(event, ...)
    for _, entry in ipairs(self.callbacks[event] or {}) do entry.callback(entry.owner, ...) end
end
function GetSubZoneText() return player.subzone end
function GetRealZoneText() return MAPS[player.mapID] and MAPS[player.mapID].name or '' end

-- The world map, the minimap's view and the quest log (UI/MapPins.lua, Quests.lua).
function methods:Raise() end
local altDown = false
function IsAltKeyDown() return altDown end
-- Where maps sit on others: { minX, maxX, minY, maxY }.
local RECTS = {
    [1429] = { [13] = { 0.40, 0.50, 0.70, 0.80 } },
    [1453] = { [13] = { 0.42, 0.46, 0.62, 0.66 }, [1429] = { 0.20, 0.40, 0.10, 0.30 } },
    [1437] = { [13] = { 0.45, 0.55, 0.30, 0.40 } },
}
C_Map.GetMapRectOnMap = function(child, top)
    local rect = RECTS[child] and RECTS[child][top]
    if rect then return rect[1], rect[2], rect[3], rect[4] end
    return 0, 0, 0, 0
end
C_Map.GetMapInfoAtPosition = function(mapID, x, y)
    for child, tops in pairs(RECTS) do
        local rect = tops[mapID]
        if rect and MAPS[child].parentMapID == mapID and x >= rect[1] and x <= rect[2] and y >= rect[3] and y <= rect[4] then
            local info = MAPS[child]
            return { mapID = child, name = info.name, mapType = info.mapType, parentMapID = info.parentMapID }
        end
    end
    local info = MAPS[mapID]
    return { mapID = mapID, name = info.name, mapType = info.mapType, parentMapID = info.parentMapID }
end
-- Elwynn Forest: the zone's own area everywhere, Goldshire in a box (explored).
local AREAS = { [12] = 'Elwynn Forest', [87] = 'Goldshire' }
C_Map.GetAreaInfo = function(areaID) return AREAS[areaID] end
local function inGoldshire(x, y) return x >= 0.38 and x <= 0.46 and y >= 0.60 and y <= 0.70 end
C_MapExplorationInfo = {
    GetExploredAreaIDsAtPosition = function(mapID, position)
        if mapID ~= 1429 then return nil end
        local x, y = position:GetXY()
        if inGoldshire(x, y) then return { 12, 87 } end
        return { 12 }
    end,
}
C_Minimap = { GetViewRadius = function() return 100 end }
local cvars = { rotateMinimap = '0' }
C_CVar = { GetCVar = function(name) return cvars[name] end }
function GetPlayerFacing() return 0 end

MapCanvasDataProviderMixin = {}
function MapCanvasDataProviderMixin:OnAdded(map) self.owningMap = map end
function MapCanvasDataProviderMixin:OnRemoved() self.owningMap = nil end
function MapCanvasDataProviderMixin:GetMap() return self.owningMap end
function CreateFromMixins(...)
    local result = {}
    for _, mixin in ipairs({ ... }) do for key, value in pairs(mixin) do result[key] = value end end
    return result
end
WorldMapFrame = CreateFrame('Frame', 'WorldMapFrame', UIParent)
WorldMapFrame:Hide()
WorldMapFrame.canvas = CreateFrame('Frame', nil, WorldMapFrame)
WorldMapFrame.canvas:SetSize(1000, 700)
WorldMapFrame.mapID, WorldMapFrame.clickHandlers, WorldMapFrame.providers = 1429, {}, {}
WorldMapFrame.ScrollContainer = CreateFrame('Frame', nil, WorldMapFrame)
WorldMapFrame.ScrollContainer:SetSize(500, 350)
function WorldMapFrame:GetCanvas() return self.canvas end
function WorldMapFrame:GetCanvasContainer() return self.ScrollContainer end
function WorldMapFrame:GetMapID() return self.mapID end
function OpenWorldMap(mapID)
    WorldMapFrame.mapID = mapID
    WorldMapFrame:Show()
end
function WorldMapFrame:GetCanvasScale() return 2 end
function WorldMapFrame:GetGlobalPinScale() return 1 end
function WorldMapFrame:AddCanvasClickHandler(handler) table.insert(self.clickHandlers, handler) end
function WorldMapFrame:RemoveCanvasClickHandler() end
function WorldMapFrame:AddDataProvider(provider)
    table.insert(self.providers, provider)
    provider:OnAdded(self)
end
-- OpenMap's API (its docs/api.md). Its stitched world here is the Eastern
-- Kingdoms' map, with zones laid out its own way: the Wetlands right beside
-- Elwynn Forest.
local OM_RECTS = {
    [1429] = { 0.40, 0.50, 0.70, 0.80 },
    [1453] = { 0.42, 0.46, 0.62, 0.66 },
    [1437] = { 0.50, 0.60, 0.70, 0.80 },
}
local om = { stitched = false, callbacks = {} }
OpenMapAPI = {
    major = 1, version = 7,
    IsStitched = function() return om.stitched end,
    WorldFromMap = function(mapID, x, y)
        if mapID == 13 then return x, y end
        local r = OM_RECTS[mapID]
        if r then return r[1] + x * (r[2] - r[1]), r[3] + y * (r[4] - r[3]) end
    end,
    MapFromWorld = function(mapID, u, v)
        if mapID == 13 then return u, v end
        local r = OM_RECTS[mapID]
        if r then return (u - r[1]) / (r[2] - r[1]), (v - r[3]) / (r[4] - r[3]) end
    end,
    ArtTopLevel = function() return 3000 end,
    CursorPosition = function() if om.cursor then return om.cursor[1], om.cursor[2] end end,
    MapAt = function(u, v)
        for _, mapID in ipairs({ 1453, 1429, 1437 }) do
            local r = OM_RECTS[mapID]
            if u >= r[1] and u <= r[2] and v >= r[3] and v <= r[4] then return mapID end
        end
    end,
    GetView = function() if om.view then return om.view[1], om.view[2], 4 end end,
    RegisterCallback = function(owner, event, fn) om.callbacks[event] = fn end,
}
local ctrlDown = false
function IsControlKeyDown() return ctrlDown end

local function showMap(mapID)
    WorldMapFrame.mapID = mapID
    WorldMapFrame:Show()
    for _, provider in ipairs(WorldMapFrame.providers) do provider:RefreshAllData() end
end
local function clickMap(x, y)
    for _, handler in ipairs(WorldMapFrame.clickHandlers) do
        if handler(WorldMapFrame, 'LeftButton', x, y) then return true end
    end
    return false
end

local questLog = {
    { title = 'Elwynn Forest', isHeader = true },
    { title = 'The Fargodeep Mine', questID = 62 },
    { title = 'Princess Must Die!', questID = 88 },
    { title = 'Wetlands', isHeader = true },
    { title = 'Daily Grind', questID = 300 },
}
local questComplete, questFlagged, questPOIs = {}, {}, {}
local function dropQuest(questID)
    for index, entry in ipairs(questLog) do
        if entry.questID == questID then table.remove(questLog, index) return end
    end
end
C_QuestLog = {
    GetNumQuestLogEntries = function() return #questLog end,
    GetInfo = function(index)
        local entry = questLog[index]
        if not entry then return nil end
        return { title = entry.title, isHeader = entry.isHeader == true, questID = entry.questID or 0, isHidden = false }
    end,
    IsComplete = function(questID) return questComplete[questID] == true end,
    ReadyForTurnIn = function(questID) return questComplete[questID] == true end,
    IsQuestFlaggedCompleted = function(questID) return questFlagged[questID] == true end,
    GetQuestsOnMap = function(mapID)
        local result = {}
        for questID, poi in pairs(questPOIs) do
            if poi.mapID == mapID then result[#result + 1] = { questID = questID, mapID = mapID, x = poi.x, y = poi.y } end
        end
        return result
    end,
}
local menuModifiers = {}
Menu = { ModifyMenu = function(tag, modify) menuModifiers[tag] = modify end }
QuestMapFrame = CreateFrame('Frame', 'QuestMapFrame', UIParent)
QuestMapFrame.DetailsFrame = CreateFrame('Frame', nil, QuestMapFrame)
QuestMapFrame.DetailsFrame.BackFrame = CreateFrame('Frame', nil, QuestMapFrame.DetailsFrame)
function QuestMapFrame_ShowQuestDetails(questID)
    QuestMapFrame.DetailsFrame.questID = questID
    QuestMapFrame.DetailsFrame:Show()
end
local questLogOpened
function QuestMapFrame_OpenToQuestDetails(questID)
    questLogOpened = questID
    QuestMapFrame_ShowQuestDetails(questID)
end

-- Bags, item links and what's on the cursor. The game's own chat box takes
-- none of the links (it isn't open).
local bags, onCursor = {}, nil
C_Item = { GetItemCount = function(itemID) return bags[itemID] or 0 end }
ChatFrameUtil = { InsertLink = function() return false end }
function GetCursorInfo() if onCursor then return 'item', 1, onCursor end end
function ClearCursor() onCursor = nil end
function methods:Insert(text) self:SetText((self:GetText() or '') .. text) end

---------------------------------------------------------------- load addon
local ns = {}
for _, file in ipairs({ 'Core', 'Diagnostics', 'Scope', 'State', 'Settings', 'UI', 'Options' }) do
    assert(loadfile(SND_DIR .. 'src/' .. file .. '.lua'))('Wanderlist', ns)
end
for line in io.lines('Wanderlist/Wanderlist.toc') do
    line = line:gsub('\r', '')
    if line:match('%.lua$') and not line:match('^#') then assert(loadfile('Wanderlist/' .. line:gsub('\\', '/')))('Wanderlist', ns) end
end

local total = 0
local function rightClick(row) row.scripts.OnClick(row, 'RightButton') end
local function step(name, run)
    run()
    total = total + 1
    print('PASS ' .. name)
end
-- Presses a window's corner, moves the pointer by this much, a bit at a time, and lets go.
local function dragCorner(grip, x, y, each)
    grip.scripts.OnMouseDown(grip, 'LeftButton')
    local fromX, fromY = cursor[1], cursor[2]
    for step = 1, 7 do
        cursor[1], cursor[2] = fromX + x * step / 7, fromY + y * step / 7
        W.tick(0.016)
        if each then each(cursor[1] - fromX, cursor[2] - fromY) end
    end
    grip.scripts.OnMouseUp(grip, 'LeftButton')
    cursor[1], cursor[2] = fromX, fromY
end
local function settle(seconds)
    for _ = 1, math.ceil((seconds or 0.3) / 0.1) do W.tick(0.1) end
end
local function zone(event)
    W.event(event or 'ZONE_CHANGED_NEW_AREA')
    settle()
end
local app = ns.app
-- The lines of the open card (UI/TaskCard.lua) that you can click, by text.
local function cardLines()
    local lines = {}
    for _, value in ipairs(ns.TaskCard.values) do
        if value:IsVisible() then lines[#lines + 1] = value.text:GetText() end
    end
    return table.concat(lines, '\n')
end
local function clickCard(text)
    for _, value in ipairs(ns.TaskCard.values) do
        if value:IsVisible() and value.text:GetText() == text then return value.scripts.OnClick(value) end
    end
    error('no "' .. text .. '" on the card: ' .. cardLines())
end
local popup = function() return ns.Popup.frame end
local function questTask(questID) return ns.Quests.TasksFor(questID)[1] end
local function popupIDs()
    local ids = {}
    for _, id in ipairs(ns.Popup.ids) do ids[#ids + 1] = id end
    return table.concat(ids, ',')
end

---------------------------------------------------------------- flows
step('boots and restores settings', function()
    W.event('ADDON_LOADED', 'Wanderlist')
    assert(app:IsReady())
    assert(WanderlistDB and WanderlistDB.version == 1, 'WanderlistDB created')
    assert(app:Get('theme') == 'forever')
end)

step('unknown character refuses to add a private task instead of sharing it', function()
    local realm = GetNormalizedRealmName
    GetNormalizedRealmName = function() return nil end
    assert(not ns.AddTask('Should not be shared'))
    assert(chat[#chat]:find("Couldn't tell which character", 1, true))
    assert(#ns.tasks:All() == 0)
    GetNormalizedRealmName = realm
    assert(ns.CharacterKey() == 'Tester-Realm')
end)

step('enter the world', function()
    moveTo(1453, 'Trade District', 0.6, 0.7)
    W.event('PLAYER_ENTERING_WORLD', true, false)
    settle()
    assert(ns.hereState:Read().label == 'Trade District, Stormwind City')
    -- "Open the list at login" is on by default: the list is up.
    assert(app:Get('openAtLogin') == true, 'on by default')
    assert(ns.List.frame and ns.List.frame:IsShown(), 'the list opened at login')
    ns.List.frame:Hide()
    -- The steps up to 'window layouts' want every section open.
    assert(app:Get('windowLayout') == 'here', 'the default')
    assert(app:Set('windowLayout', 'filter'))
end)

step('add here pins to the subzone without announcing', function()
    assert(app:Get('pinPrecision') == 'zone', 'Shift+Enter pins to the whole zone by default')
    assert(app:Set('pinPrecision', 'subzone'))
    assert(ns.AddTask('Buy bread', true))
    assert(ns.AddTask('Call mom'))
    settle()
    local bread = ns.tasks:Get(1)
    assert(bread.place.kind == 'subzone' and bread.place.subzone == 'Trade District')
    assert(bread.owner == 'Tester-Realm')
    assert(ns.tasks:Get(2).place == nil)
    assert(not (popup() and popup():IsShown()), 'no popup for a task added here')
    assert(ns.hereState:Read().ids[1] == 1)
end)

step('leaving and arriving announces the task', function()
    moveTo(1429, '', 0.4, 0.6)
    zone()
    assert(#ns.hereState:Read().ids == 0)
    moveTo(1453, 'Trade District', 0.6, 0.7)
    zone('ZONE_CHANGED')
    assert(popup():IsShown() and popupIDs() == '1', 'popup shows task 1, got ' .. popupIDs())
    assert(sounds == 1)
    -- Until dragged, the popup's center sits at 66% across and 70% up
    -- (UIParent is 1280x720 here: 0.16 * 1280 and 0.2 * 720 from center).
    local points = popup().points
    assert(points[1] == 'CENTER' and math.abs(points[4] - 204.8) < 0.01 and math.abs(points[5] - 144) < 0.01,
        'popup default spot, got ' .. tostring(points[4]) .. ', ' .. tostring(points[5]))
end)

step('ticking the task in the popup completes it and closes the popup', function()
    local row = ns.Popup.rows[1]
    row.check:SetChecked(true)
    row.check.scripts.OnClick(row.check)
    assert(ns.tasks:Get(1).done)
    settle(1.5)
    assert(not popup():IsShown(), 'popup closes after everything is done')
end)

step('task list renders, filters and edits', function()
    ns.List:Open()
    settle()
    local f = ns.List.frame
    assert(f:IsShown())
    assert(f.here.text == 'You are in Trade District, Stormwind City')
    -- Until dragged, the list opens with its center at 66% of the screen width
    -- (UIParent is 1280 wide here: 0.16 * 1280 right of center).
    assert(f.points[1] == 'CENTER' and math.abs(f.points[4] - 204.8) < 0.01 and f.points[5] == 0,
        'default spot, got x=' .. tostring(f.points[4]))
    f:ClearAllPoints()
    f:SetPoint('CENTER', UIParent, 'CENTER', 0, 0)
    f.scripts.OnDragStop(f)
    assert(app:Get('listMoved') == true and app:Get('listX') == 0, 'dragging remembers the spot')
    -- Reopening uses the saved spot, not the default.
    f:Hide()
    f:Show()
    assert(f.points[1] == 'CENTER' and f.points[4] == 0, 'saved spot used after dragging, got x=' .. tostring(f.points[4]))
    -- Sections: the zone you're in first ("You are here"), "No location" last.
    local headers = ns.List.headers
    -- Finished tasks have their own section at the end, closed to begin with.
    assert(headers[1].name.text == 'No location' and headers[1].count.text == '1')
    assert(headers[2].name.text == 'Done' and headers[2].count.text == '1' and not headers[2].add:IsShown())
    assert(ns.List.rows[1].taskID == 2 and not (ns.List.rows[2] and ns.List.rows[2]:IsShown()), 'Done starts closed')
    headers[2].scripts.OnClick(headers[2])
    settle()
    assert(app:Get('showCompleted') and ns.List.rows[2]:IsShown() and ns.List.rows[2].taskID == 1)
    assert(ns.List.rows[2].meta.text == 'Trade District, Stormwind City', ns.List.rows[2].meta.text)
    headers[2].scripts.OnClick(headers[2])
    settle()
    assert(not ns.List.rows[2]:IsShown())
    ns.Command('SetDone', 1, false)
    settle()
    assert(headers[1].name.text == 'Stormwind City' and headers[1].hereLabel:IsShown())
    assert(ns.List.rows[1].meta.text == 'Trade District', 'the row names the subzone; the section names the zone')
    ns.Command('SetDone', 1, true)
    settle()
    ns.List:BeginEdit(2)
    f.input:SetText('Call mom back')
    ns.List:Submit(false)
    assert(ns.tasks:Get(2).text == 'Call mom back')
    assert(f.add.label.text == 'Add')
end)

step('row menu pins a task to a spot', function()
    local row = ns.List.rows[1]
    rightClick(row)
    assert(lastMenu, 'menu opened')
    local setLocation = menuItem(lastMenu, 'Set location')
    assert(setLocation and setLocation.choose, 'Set location present')
    setLocation.choose()
    local picker = ns.PlacePicker
    assert(picker.frame:IsShown(), 'picker opened from the row menu')
    assert(picker.frame.points and #picker.frame.points > 0, 'picker has a position (an unanchored frame is invisible)')
    local spot
    for index, item in ipairs(picker.items) do
        if item.capture == 'spot' then spot = index end
        assert(not item.none, 'no "No location" item when changing a task (Remove location does that)')
    end
    assert(spot, 'spot option present')
    picker:Choose(spot)
    assert(not picker.frame:IsShown(), 'picker closes after choosing')
    local place = ns.tasks:Get(2).place
    assert(place.kind == 'spot' and place.mapID == 1453 and place.radius == 40, 'spot captured on zone map')
    settle() -- the tracker sees you're at the spot
end)

step('spot tasks are polled and announced on approach', function()
    moveTo(1453, 'Cathedral Square', 0.9, 0.9)
    zone('ZONE_CHANGED')
    assert(not popup():IsShown())
    moveTo(1453, 'Cathedral Square', 0.6 + 0.02, 0.7) -- 20 yards away, no zone event
    settle(1.2)
    assert(popup():IsShown() and popupIDs() == '2', 'spot announced, got ' .. popupIDs())
    popup():Hide()
end)

step('combat delays the popup until it ends', function()
    moveTo(1429, '', 0.4, 0.6)
    zone()
    combat = true
    moveTo(1453, 'Trade District', 0.6, 0.7)
    zone()
    assert(not popup():IsShown(), 'held during combat')
    combat = false
    W.event('PLAYER_REGEN_ENABLED')
    assert(popup():IsShown() and popupIDs() == '2')
    popup():Hide()
end)

step('an open popup hides in combat and comes back after', function()
    -- Task 2 (Trade District) is here, and the popup shows it.
    moveTo(1429, '', 0.4, 0.6)
    zone()
    moveTo(1453, 'Trade District', 0.6, 0.7)
    zone()
    local f = popup()
    assert(f:IsShown() and popupIDs() == '2', 'arrived, got ' .. popupIDs())
    ns.Popup:SetAdding(true)
    f.input:SetText('Buy a')

    combat = true
    W.event('PLAYER_REGEN_DISABLED')
    assert(not f:IsShown(), 'out of the way in combat')
    assert(not f.input:HasFocus(), 'keyboard back for the fight')
    combat = false
    local soundsBefore = sounds
    W.event('PLAYER_REGEN_ENABLED')
    settle()
    assert(f:IsShown() and popupIDs() == '2', 'back after combat, got ' .. popupIDs())
    assert(f.input:IsVisible() and f.input:GetText() == 'Buy a', 'half-typed task kept')
    assert(sounds == soundsBefore, 'coming back is quiet')

    -- Everything done during combat: it stays closed.
    combat = true
    W.event('PLAYER_REGEN_DISABLED')
    assert(ns.Command('SetDone', 2, true))
    combat = false
    W.event('PLAYER_REGEN_ENABLED')
    settle()
    assert(not f:IsShown(), 'nothing left to do, so it stays closed')
    assert(ns.Command('SetDone', 2, false))

    -- Opened by hand: comes back even with nothing open.
    ns.Tracker.ShowHere()
    assert(f:IsShown() and ns.Popup.manual)
    combat = true
    W.event('PLAYER_REGEN_DISABLED')
    assert(not f:IsShown())
    combat = false
    W.event('PLAYER_REGEN_ENABLED')
    assert(f:IsShown() and ns.Popup.manual, 'the one you opened comes back too')
    f:Hide()

    -- Setting off: it stays up through combat.
    assert(app:Set('popupWaitForCombat', false))
    ns.Tracker.ShowHere()
    W.event('PLAYER_REGEN_DISABLED')
    assert(f:IsShown(), 'left alone with the setting off')
    W.event('PLAYER_REGEN_ENABLED')
    assert(f:IsShown())
    f:Hide()
    assert(app:Set('popupWaitForCombat', true))
end)

step('reload does not announce', function()
    moveTo(1429, '', 0.4, 0.6)
    zone()
    moveTo(1453, 'Trade District', 0.6, 0.7)
    W.event('PLAYER_ENTERING_WORLD', false, true)
    settle()
    assert(not popup():IsShown())
end)

-- The settings window's row with this name, on the page that's open.
local function setting(name)
    for _, row in ipairs(ns.options.page.built) do
        if row.spec.name == name then return row, row.field.frame end
    end
    error('no setting called ' .. name)
end
local function openSettings(page)
    local ok, err = ns.options:Open(page)
    assert(ok, err and err.message)
    settle()
    return ns.options.frame
end
local function click(button)
    assert(button:IsVisible() and button:IsEnabled(), 'it takes a click')
    button.scripts.OnClick(button, 'LeftButton')
    settle()
end
local function toggle(box) box:SetChecked(not box:GetChecked()) click(box) end
-- Picks from a dropdown's menu, as a player would.
local function pick(dropdown, label)
    dropdown:OpenMenu()
    for _, row in ipairs(dropdown.root.rows) do
        if row.label == label then
            dropdown:CloseMenu()
            row.choose(row.value)
            settle()
            return
        end
    end
    error('no choice called ' .. label)
end
-- The saved settings of the profile in use, for what a step must leave alone.
local function savedSettings()
    local kept = {}
    for key, value in pairs(_G.WanderlistSettings.profiles[app.profiles:Active()]) do kept[key] = value end
    return kept
end

step('settings change as you use them, and depend on each other', function()
    assert(app:Set('theme', 'minimal'))
    assert(app:Set('scale', 1.2))
    settle()
    assert(ns.List.frame.scale == 1.2)
    local f = openSettings('look')
    assert(f.scale == 1, 'Settings keeps its size')
    assert(ns.options.page.name == 'Appearance' and f.heading:GetText() == 'Appearance')
    local _, skin = setting('Skin')
    assert(type(skin.selectionTranslator) == 'function', 'the game can show its selection')
    assert(skin.Text:GetText() == 'Minimal', skin.Text:GetText())
    pick(skin, 'Frost')
    assert(app:Get('theme') == 'frost' and skin.Text:GetText() == 'Frost')
    pick(skin, 'Minimal')

    openSettings('popup')
    local sound, soundBox = setting('Play a sound')
    local _, box = setting('Show tasks when I arrive somewhere')
    assert(box:GetChecked() and soundBox:IsEnabled())
    toggle(box)
    assert(app:Get('popupEnabled') == false)
    assert(sound.frame:IsShown() and not soundBox:IsEnabled(), 'what needs the popup is dimmed, not gone')
    assert(app:Get('popupSound') == true, 'and keeps its own setting')
    toggle(box)
    assert(app:Get('popupEnabled') == true and soundBox:IsEnabled())
    local _, preview = setting('See how it looks')
    click(preview)
    ns.options:Close()
    assert(not ns.options:IsShown())
    assert(popup():IsShown() and ns.Popup.rows[1].text.text:find('innkeeper'))
    popup():Hide()

    openSettings('add')
    local _, owner = setting('New tasks are for')
    assert(owner.Text:GetText() == 'This character')
    pick(owner, 'All characters')
    assert(app:Get('newTasksAllCharacters') == true)
    pick(owner, 'This character')
    assert(app:Get('newTasksAllCharacters') == false)
    ns.options:Close()
end)

step('sliders go by their steps, and only when you move them', function()
    openSettings('look')
    local scale = setting('Window scale').field.slider
    assert(scale.value:GetText() == '120%', scale.value:GetText())
    scale.arrows.more.scripts.OnEnter(scale.arrows.more)
    scale.arrows.more.scripts.OnMouseDown(scale.arrows.more, 'LeftButton')
    settle()
    assert(app:Get('scale') == 1.25 and scale.value:GetText() == '125%', tostring(app:Get('scale')))
    W.tick(0.5) W.tick(0.1) W.tick(0.1)
    assert(app:Get('scale') > 1.25, 'holding an arrow keeps going')
    scale.arrows.more.scripts.OnMouseUp(scale.arrows.more, 'LeftButton')
    local let = app:Get('scale')
    for _ = 1, 5 do W.tick(0.1) end
    assert(app:Get('scale') == let, 'until you let go')
    scale.track:SetValue(103)
    settle()
    assert(app:Get('scale') == 1.05, 'dragging lands on a step: ' .. app:Get('scale'))
    scale.track:SetValue(160)
    settle()
    assert(not scale.arrows.more:IsEnabled() and scale.arrows.less:IsEnabled(), "an arrow with nowhere to go can't be used")
    assert(app:Set('scale', 1))

    -- v0.6 let you type any number.
    assert(app:Set('spotRadius', 43))
    openSettings('add')
    local radius = setting('Size of an exact spot').field.slider
    assert(radius.value:GetText() == '43 yards' and app:Get('spotRadius') == 43, 'looking changes nothing')
    radius.arrows.less.scripts.OnMouseDown(radius.arrows.less, 'LeftButton')
    radius.arrows.less.scripts.OnMouseUp(radius.arrows.less, 'LeftButton')
    settle()
    assert(app:Get('spotRadius') == 40, 'the nearest step down')
    ns.options:Close()
end)

step('a category goes back to its defaults, and undo brings it back', function()
    local before = savedSettings()
    local f = openSettings('list')
    assert(app:SetMany({ windowLayout = 'here', farmingInAll = true, openAtLogin = true, listEscapeCloses = false }))
    settle()
    assert(not f.reset:IsShown(), 'nothing to reset')
    assert(app:SetMany({ farmingInAll = false, listEscapeCloses = true, popupSound = false }))
    settle()
    click(f.reset)
    assert(app:Get('farmingInAll') == true and app:Get('listEscapeCloses') == false)
    assert(app:Get('popupSound') == false, 'other categories stay')
    assert(f.message:GetText() == 'Task list is back to its defaults.' and f.undo:IsShown())
    click(f.undo)
    assert(app:Get('farmingInAll') == false and app:Get('listEscapeCloses') == true and not f.undo:IsShown())
    click(f.reset)
    assert(app:Set('farmingInAll', false))
    settle()
    assert(not f.undo:IsShown(), 'a later change of your own is never undone')
    click(f.reset)
    openSettings('map')
    assert(not f.undo:IsShown(), 'and it ends with the page')
    ns.options:Close()
    assert(app:SetMany(before))
    settle()
end)

step('settings fit the window: a side list, then tabs, then names above', function()
    for _, skin in ipairs({ 'forever', 'minimal' }) do
        assert(app:Set('theme', skin))
        local f = openSettings('look')
        local window = ns.options
        local function widen(width)
            f:SetSize(width, 500)
            settle()
            return window.arrangement
        end
        assert(widen(760) == 'side' and f.nav:IsShown() and not window.tabs.frame:IsShown(), skin)
        assert(widen(600) == 'tabs' and window.tabs.frame:IsShown() and not f.nav:IsShown(), skin)
        for _, tab in ipairs(window.tabs.tabs) do assert(tab.label:IsShown(), 'every tab is named') end
        assert(widen(340) == 'stacked', skin)
        for _, tab in ipairs(window.tabs.tabs) do
            assert(tab.label:IsShown() == tab.chosen and (tab.chosen or tab.icon:IsShown()), 'icons, with the chosen one named')
        end
        click(window.tabs.tabs[3])
        assert(window.page.id == 'add' and window.tabs.tabs[3].label:IsShown() and not window.tabs.tabs[1].label:IsShown())
        -- Dragging across a step doesn't flicker: it takes a little more to go back.
        local back
        for width = 340, 760 do
            if widen(width) == 'side' then back = width break end
        end
        assert(back and widen(back - 1) == 'side' and widen(back - 30) == 'tabs', skin .. ': it stays a little longer')
        widen(760)
        window:Close()
    end
end)

-- What `run` asks of the client, by kind.
local WORK = {
    font = { 'SetFont', 'SetFontObject' }, art = { 'SetAtlas', 'SetTexture', 'SetColorTexture', 'SetBackdrop' },
    made = { 'CreateTexture', 'CreateFontString' }, text = { 'SetText' }, measured = { 'GetStringWidth', 'GetStringHeight', 'GetUnboundedStringWidth' },
    placed = { 'SetPoint', 'ClearAllPoints', 'SetWidth', 'SetHeight', 'SetFrameLevel' }, shown = { 'Show', 'Hide', 'SetShown' },
}
local function workOf(run)
    local counts, real = { all = 0 }, {}
    for kind, names in pairs(WORK) do
        counts[kind] = 0
        for _, name in ipairs(names) do
            local call = methods[name]
            real[name] = call
            methods[name] = function(...)
                counts[kind], counts.all = counts[kind] + 1, counts.all + 1
                return call(...)
            end
        end
    end
    run()
    for name, call in pairs(real) do methods[name] = call end
    return counts
end

-- Where everything on show is, and what it says.
local function picture(frame, lines, depth)
    lines, depth = lines or {}, depth or 0
    for _, child in ipairs(frame.children) do
        if child:IsShown() then
            local at = {}
            for name, anchor in pairs(child.anchors or {}) do
                local parts = { name }
                for index = 2, 5 do parts[index] = type(anchor[index]) == 'table' and '-' or tostring(anchor[index]) end
                at[#at + 1] = table.concat(parts, ' ')
            end
            table.sort(at)
            lines[#lines + 1] = string.format('%d %s %s %s [%s] %s', depth, tostring(child.kind), tostring(child.width), tostring(child.height),
                table.concat(at, ', '), tostring(child.text))
            picture(child, lines, depth + 1)
        end
    end
    return lines
end

step('resizing Settings only moves things, also from one arrangement to another', function()
    -- Words that wrap, and fill their place, which the fixture leaves out.
    local plainWidth, plainWhole, plainHeight = methods.GetStringWidth, methods.GetUnboundedStringWidth, methods.GetStringHeight
    local function wide(text) return #(text.text or '') * (text.fontSize or 13) * 0.5 end
    function methods:GetStringWidth() return wide(self) end
    function methods:GetUnboundedStringWidth() return wide(self) end
    function methods:GetStringHeight()
        local room = self.width and self.width > 0 and self.width or 1e6
        return math.max(1, math.ceil(wide(self) / room)) * (self.fontSize or 13)
    end
    local window = ns.options
    local worn = app:Get('theme')
    for _, skin in ipairs({ 'minimal', 'forever' }) do
        assert(app:Set('theme', skin))
        for _, page in ipairs({ 'look', 'profiles' }) do
            local f = openSettings(page)
            local function arranged()
                local first = window.tabs.tabs[window.page == window.pages[1] and 2 or 1]
                return window.arrangement .. (window.arrangement == 'side' and '' or first.icon:IsShown() and ' icons' or first.label.fontSize)
            end
            f:SetSize(900, 500)
            settle()
            local was, seen, usual, crossed = arranged(), {}, 0, 0
            local widths = {}
            for width = 896, 340, -4 do widths[#widths + 1] = width end
            for width = 344, 900, 4 do widths[#widths + 1] = width end
            for _, width in ipairs(widths) do
                local barred = window.scroller.bar:IsShown()
                local work = workOf(function() f:SetSize(width, 500) end)
                local barChanged = window.scroller.bar:IsShown() ~= barred
                local where = skin .. ' ' .. page .. ' ' .. width
                -- SND and the scrollbar repaint it as it comes and goes.
                assert(work.font == 0 and work.art <= (barChanged and 12 or 0) and work.made == 0, string.format('%s: %d fonts set, %d art, %d made', where, work.font, work.art, work.made))
                local now = arranged()
                seen[now] = true
                if now ~= was then crossed = math.max(crossed, work.all) else usual = math.max(usual, work.all) end
                was = now
            end
            local arrangements = 0
            for _ in pairs(seen) do arrangements = arrangements + 1 end
            assert(seen.side and arrangements >= 4, 'it went through them all')
            assert(crossed <= usual + 60, string.format('%s %s: a switch takes %d calls, a usual step %d', skin, page, crossed, usual))
            assert(usual <= 130, skin .. ' ' .. page .. ': ' .. usual .. ' calls a step')
            local still = workOf(function() f:SetSize(900, 508) end)
            assert(still.measured == 0 and still.placed < usual, 'another height measures nothing')
            for _, width in ipairs({ 720, 600, 480, 350 }) do
                for at = f:GetWidth(), width, -6 do f:SetSize(at, 500) end
                f:SetSize(width, 500)
                local dragged = picture(f)
                window:Render()
                local fresh = picture(f)
                assert(#dragged == #fresh)
                for index, line in ipairs(fresh) do assert(dragged[index] == line, string.format('%s %s %d: %s, not %s', skin, page, width, dragged[index], line)) end
            end
        end
    end
    window:Close()
    assert(app:Set('theme', worn))
    settle()
    methods.GetStringWidth, methods.GetUnboundedStringWidth, methods.GetStringHeight = plainWidth, plainWhole, plainHeight
end)

step('the row you were reading stays on top when the arrangement changes', function()
    local f = openSettings('list')
    local window, bar = ns.options, ns.options.scroller.bar
    f:SetSize(800, 380)
    settle()
    local _, most = bar:GetMinMaxValues()
    assert(most > 0, 'it scrolls')
    bar:SetValue(most)
    local function topRow()
        for index, row in ipairs(window.page.built) do
            if row.laid.y + row.laid.tall > bar:GetValue() then return index end
        end
    end
    local before = topRow()
    assert(before > 1)
    f:SetSize(400, 380)
    assert(window.arrangement == 'stacked' and topRow() == before, 'the same row')
    f:SetSize(760, 500)
    window:Close()
end)

step('resizing the task list lays it out once a frame, and sets no fonts', function()
    local list = ns.List
    list:Open()
    settle()
    local before = { list.frame:GetWidth(), list.frame:GetHeight() }
    local renders, render = 0, list.Render
    function list:Render() renders = renders + 1 return render(self) end
    for _, width in ipairs({ 420, 520, 640, 760 }) do
        local work = workOf(function()
            list.frame:SetSize(width - 8, 480)
            list.frame:SetSize(width, 480)
            W.tick(0.016)
        end)
        assert(work.font == 0 and work.made == 0, 'no fonts set, nothing made')
    end
    assert(renders == 4, renders .. ' layouts in 4 frames')
    list.Render = render
    list.frame:SetSize(unpack(before))
    settle()
    list.frame:Hide()
end)

step('text size never moves its own slider away while you use it', function()
    -- Larger letters are wider, which the fixture leaves out.
    local plainWidth = methods.GetStringWidth
    function methods:GetStringWidth() return plainWidth(self) * (self.fontSize or 13) / 13 end
    local f = openSettings('look')
    f:SetSize(700, 500)
    settle()
    assert(ns.options.arrangement == 'side')
    local row = setting('Text size')
    row.frame.mouseOver = true
    assert(app:Set('fontSize', 20))
    settle()
    assert(ns.options.arrangement == 'side', 'held while the pointer is on it')
    row.frame.mouseOver = false
    W.tick(0.1) settle()
    assert(ns.options.arrangement ~= 'side', 'then it fits the larger text')
    assert(app:Set('fontSize', 13))
    settle()
    ns.options:Close()
    methods.GetStringWidth = plainWidth
end)

step('settings open where you left them, and the corner puts their size back', function()
    local f = openSettings('look')
    dragCorner(f.grip, -120, -20)
    settle()
    assert(app:Get('settingsWidth') == 640 and app:Get('settingsHeight') == 520)
    ns.options:Close()
    f:SetSize(500, 500)
    openSettings()
    assert(f:GetWidth() == 640 and f:GetHeight() == 520)
    f.grip.scripts.OnDoubleClick(f.grip)
    settle()
    assert(f:GetWidth() == 760 and f:GetHeight() == 500 and app:Get('settingsWidth') == 760)
    ns.options:Close()
    assert(app:SetMany({ settingsX = 0, settingsY = 0 }))
end)

step("a window's corner only moves when it's dragged, and stays under the pointer", function()
    local function near(a, b) return math.abs(a - b) < 0.02 end
    local before, uiScale = savedSettings(), UIParent.scale
    local writes, setMany = 0, app.SetMany
    app.SetMany = function(...) writes = writes + 1 return setMany(...) end
    local function check(frame, scale, name)
        local grip, moves = frame.grip, 0
        local low, high = unpack(frame.sizeLimits)
        local room = { UIParent:GetWidth() * uiScale / scale, UIParent:GetHeight() * uiScale / scale }
        local margin = 8 * uiScale / scale
        local function at() return { frame:GetLeft(), frame:GetTop(), frame:GetWidth(), frame:GetHeight() } end
        local function same(a, b, why)
            for index = 1, 4 do assert(a[index] == b[index], string.format('%s: %s (%s, was %s)', name, why, a[index], b[index])) end
        end
        local function put(left, top, width, height)
            frame:ClearAllPoints()
            frame:SetPoint('TOPLEFT', UIParent, 'BOTTOMLEFT', left, top)
            frame:SetSize(width, height)
            ns.Kit.SavePosition(frame)
            settle()
        end
        local setSize = frame.SetSize
        frame.SetSize = function(...) moves = moves + 1 return setSize(...) end
        local function press()
            grip.scripts.OnMouseDown(grip, 'LeftButton')
            W.tick(0.016)
            grip.scripts.OnMouseUp(grip, 'LeftButton')
            W.tick(0.016)
        end
        put(margin + 20.3, room[2] - margin - 10.7, low[1] + 31, low[2] + 21)
        local was = at()
        writes, moves = 0, 0
        press()
        same(at(), was, 'a click moves nothing')
        assert(writes == 0 and moves == 0, name .. ': and saves nothing')

        for _, by in ipairs({ { 60, -12 }, { -33, 7 }, { 1, 0 }, { 0, -1 }, { -3000, 3000 }, { 3000, -3000 } }) do
            put(margin + 20.3, room[2] - margin - 10.7, low[1] + 31, low[2] + 21)
            local from = at()
            dragCorner(grip, by[1], by[2], function(x, y)
                local now = at()
                assert(near(now[1], from[1]) and near(now[2], from[2]), name .. ': the other corner stays')
                local widest = math.max(from[3], math.min(high[1], room[1] - margin - from[1]))
                local tallest = math.max(from[4], math.min(high[2], from[2] - margin))
                assert(near(now[3], math.max(low[1], math.min(widest, from[3] + x / scale))), name .. ': as wide as the pointer says')
                assert(near(now[4], math.max(low[2], math.min(tallest, from[4] - y / scale))), name .. ': and as tall')
            end)
            local left = at()
            local anchor = frame.points[1]
            settle()
            same(at(), left, 'letting go moves nothing')
            assert(frame.points[1] == anchor, name .. ': not even to anchor it again')
        end

        put(margin + 20.3, room[2] - margin - 10.7, low[1] + 31, low[2] + 21)
        was = at()
        press()
        grip.scripts.OnMouseDown(grip, 'LeftButton')
        same(at(), was, 'nor does the first click of two')
        moves, writes = 0, 0
        grip.scripts.OnDoubleClick(grip)
        grip.scripts.OnMouseUp(grip, 'LeftButton')
        settle()
        local now, default = at(), frame.defaultSize
        assert(now[3] == default[1] and now[4] == default[2] and moves == 1 and writes == 1, name .. ': the default size, in one step')
        local fits = was[2] - default[2] >= margin and was[1] + default[1] <= room[1] - margin
        if fits then assert(near(now[1], was[1]) and near(now[2], was[2]), name .. ': from its top left corner') end
        moves, writes = 0, 0
        press()
        grip.scripts.OnDoubleClick(grip)
        same(at(), now, 'at its default size already')
        assert(moves == 0 and writes == 0)

        -- A window that has just opened hangs from its center.
        frame:SetSize(low[1], low[2])
        ns.Kit.Place(frame, 0, 0)
        was = at()
        grip.scripts.OnDoubleClick(grip)
        now = at()
        fits = was[2] - default[2] >= margin and was[1] + default[1] <= room[1] - margin
        if fits then assert(near(now[1], was[1]) and near(now[2], was[2]), name .. ': from its corner, not its center') end
        settle()

        -- By the bottom right of the screen, the default size only fits further in.
        put(room[1] - margin - low[1], margin + low[2], low[1], low[2])
        grip.scripts.OnDoubleClick(grip)
        settle()
        now = at()
        assert(now[3] == default[1] and now[4] == default[2])
        if default[1] + margin * 2 <= room[1] and default[2] + margin * 2 <= room[2] then
            assert(now[1] + now[3] <= room[1] - margin + 0.02 and now[2] - now[4] >= margin - 0.02, name .. ': on the screen')
        end
        frame.SetSize = nil
    end
    for _, ui in ipairs({ 0.64, 1 }) do
        uiScale = ui
        UIParent.scale = ui
        for _, scale in ipairs({ 0.8, 1, 1.35 }) do
            assert(app:SetMany({ scale = scale }))
            ns.List:Open()
            for _, layout in ipairs({ 'here', 'filter', 'tabs', 'pages' }) do
                assert(app:Set('windowLayout', layout))
                settle()
                check(ns.List.frame, ui * scale, string.format('%s, window %s, interface %s', layout, scale, ui))
            end
            ns.List.frame:Hide()
        end
        check(openSettings('look'), ui, 'settings, interface ' .. ui)
        ns.options:Close()
    end
    UIParent.scale = 1
    app.SetMany = setMany
    assert(app:SetMany(before))
    settle()
end)

step("the corner's tooltip stays off the window, and on the screen", function()
    local f = openSettings('look')
    local tip = CreateFrame('Frame', nil, UIParent)
    function tip:SetOwner() self:ClearAllPoints() end
    function tip:AddLine() self:SetSize(230, 52) end
    GameTooltip = tip
    local function hover(left, top, width, height)
        f:ClearAllPoints()
        f:SetPoint('TOPLEFT', UIParent, 'BOTTOMLEFT', left, top)
        f:SetSize(width, height)
        f.grip.scripts.OnEnter(f.grip)
        local at = tip:IsShown() and tip.points
        f.grip.scripts.OnLeave(f.grip)
        return at and at[1] .. ' ' .. at[3]
    end
    assert(hover(200, 700, 760, 500) == 'TOPRIGHT BOTTOMRIGHT', 'under it')
    assert(hover(200, 520, 760, 500) == 'BOTTOMLEFT BOTTOMRIGHT', 'beside it at the bottom of the screen')
    assert(hover(500, 520, 770, 500) == 'BOTTOMRIGHT BOTTOMLEFT', 'on the left in the corner')
    assert(hover(150, 520, 980, 500) == 'BOTTOMRIGHT TOPRIGHT', 'above it')
    assert(hover(150, 712, 980, 704) == false, 'nowhere, when the window fills the screen')
    GameTooltip = nil
    f:SetSize(760, 500)
    ns.options:Close()
end)

step('profiles: new, switch, copy and reset, asking before anything is lost', function()
    local before, width = savedSettings(), nil
    local f = openSettings('profiles')
    width = f:GetWidth()
    assert(not f.reset:IsShown(), 'a page with no settings of its own has nothing to reset')
    local _, used = setting('Profile in use')
    local made, copy, over = setting('New profile'), setting('Copy settings from'), setting('Start over')
    local first = app.profiles:Active()
    assert(used.Text:GetText() == first)
    assert(not copy.field.button:IsEnabled() and copy.hint:GetText():find('another profile'), 'nothing to copy from yet')

    local input, create = made.field.input, made.field.button
    click(create)
    assert(made.hint:GetText() == 'Type a name for the new profile first.' and input:HasFocus())
    input:SetText(first)
    click(create)
    assert(made.hint:GetText() == 'You already have a profile called ' .. first .. '.', made.hint:GetText())
    input:SetText('a|b')
    click(create)
    assert(made.hint:GetText():find('can\'t have a |', 1, true) and #app.profiles:List() == 1)
    input:SetText(' Raiding ')
    input.scripts.OnEnterPressed(input)
    settle()
    assert(app.profiles:Active() == 'Raiding' and used.Text:GetText() == 'Raiding' and input:GetText() == '')
    assert(made.hint:GetText() == "You made Raiding, and it's now in use.", made.hint:GetText())

    assert(app:SetMany({ spotRadius = 75, popupSound = false, settingsWidth = 900 }))
    settle()
    assert(f:GetWidth() == width, "a profile's own size doesn't move the open window")
    click(copy.field.button)
    assert(copy.hint:GetText() == "Replace everything in Raiding with " .. first .. "'s settings?", copy.hint:GetText())
    assert(app:Get('spotRadius') == 75, 'it asks first')
    local function button(row, label)
        for _, child in ipairs(row.field.frame.children) do
            if child:IsShown() and child.label and child.label:GetText() == label then return child end
        end
    end
    click(button(copy, 'Cancel'))
    assert(app:Get('spotRadius') == 75 and copy.field.button:IsShown())
    click(copy.field.button)
    click(button(copy, 'Replace'))
    assert(app:Get('spotRadius') == before.spotRadius and app:Get('popupSound') == before.popupSound)
    assert(copy.hint:GetText() == 'Raiding now has the same settings as ' .. first .. '.')

    assert(app:Set('spotRadius', 75))
    settle()
    click(over.field.button)
    assert(app:Get('spotRadius') == 75 and over.hint:GetText() == 'Put every setting in Raiding back to its default?')
    openSettings('look')
    openSettings('profiles')
    assert(over.field.button:IsShown(), 'the question goes when you leave the page')
    click(over.field.button)
    click(button(over, 'Reset'))
    for key, field in pairs(ns.FIELDS) do assert(app:Get(key) == field.default, key .. ' is back to its default') end

    pick(used, first)
    assert(app.profiles:Active() == first)
    local after = savedSettings()
    for key, value in pairs(before) do assert(after[key] == value, key .. ' in ' .. first .. ' is untouched') end
    _G.WanderlistSettings.profiles.Raiding = nil
    ns.options:Close()
    settle()
end)

step('slash commands', function()
    local handler
    for key, fn in pairs(SlashCmdList) do
        if type(key) == 'string' and key:find('WANDERLIST') then handler = fn end
    end
    assert(handler, 'slash registered')
    local short = false
    for name, value in pairs(_G) do
        if type(name) == 'string' and name:find('^SLASH_') and value == '/wl' then short = true end
    end
    assert(short, '/wl is registered as a shortcut')
    handler('add Feed the cat')
    assert(ns.tasks:Get(3).text == 'Feed the cat')
    handler('check')
    assert(popup():IsShown() and popupIDs() == '2')
    handler('debug')
    assert(chat[#chat - 1]:find('Character = Tester-Realm', 1, true))
    handler('nonsense')
    local listed = false
    for _, line in ipairs(chat) do
        if line:find('/wanderlist options', 1, true) then listed = true end
    end
    assert(listed, 'help lists commands')
    popup():Hide()
end)

-- The Location field is a combobox: these drive it the way the client does.
local function field() return ns.List.frame.location end
local function typeInto(box, text)
    box:SetText(text)
    box.scripts.OnTextChanged(box, true)
end
local function press(box, key, shift)
    local shiftKey = IsShiftKeyDown
    IsShiftKeyDown = function() return shift == true end
    if key == 'TAB' then box.scripts.OnTabPressed(box)
    elseif key == 'ENTER' then box.scripts.OnEnterPressed(box)
    elseif key == 'ESCAPE' then box.scripts.OnEscapePressed(box)
    elseif key == 'SPACE' then box.scripts.OnSpacePressed(box)
    else box.scripts.OnArrowPressed(box, key) end
    IsShiftKeyDown = shiftKey
end

step('add a task for a zone you are not in, and for the map pin', function()
    moveTo(1453, 'Trade District', 0.6, 0.7)
    zone()
    ns.List:Open()
    local f = ns.List.frame
    assert(field():GetText() == '' and field().placeholder:IsShown(), 'no location yet')

    -- Everything but the task box waits for a task.
    assert(not f.card:IsShown(), 'only the task box')
    local closed = f.form:GetHeight()
    typeInto(f.input, 'Buy fish')
    assert(field():IsVisible() and f.when.link:IsVisible() and f.add:IsVisible() and f.add:IsEnabled())
    assert(f.form:GetHeight() > closed and not f.items.value:IsShown() and f.when.value.text == 'Any time')
    assert(not f.keep:IsShown(), 'no location to keep yet')
    typeInto(f.input, '   ')
    assert(not f.card:IsShown() and f.form:GetHeight() == closed, 'spaces alone are not a task')
    typeInto(f.input, 'Buy fish')
    f.cancel.scripts.OnClick(f.cancel)
    assert(f.input:GetText() == '' and not f.card:IsShown(), 'Cancel drops it')

    local dropdown = ns.PlaceDropdown
    local function openDropdown()
        field().scripts.OnMouseUp(field(), 'LeftButton')
        assert(dropdown:IsOpen())
        assert(dropdown.frame.points and #dropdown.frame.points > 0, 'dropdown has a position (an unanchored frame is invisible)')
    end

    -- "Keep location" on: the place stays for the next task.
    assert(app:Get('keepLocation') == false, 'off by default')
    assert(f.keep.knobOff:IsShown() and not f.keep.knobOn:IsShown(), 'the switch shows off')
    f.keep:SetChecked(true)
    f.keep.scripts.OnClick(f.keep, 'LeftButton')
    assert(app:Get('keepLocation') == true)
    assert(f.keep.knobOn:IsShown() and not f.keep.knobOff:IsShown(), 'the switch slides on')
    for _, part in ipairs(f.keep.offParts) do assert(not part:IsShown(), 'only the on track shows') end

    typeInto(f.input, 'Buy fish')
    openDropdown()
    assert(dropdown.items[1].none, 'No location offered first')
    field():SetFocus()
    typeInto(field(), 'wetl')
    assert(dropdown.items[1].name == 'Wetlands' and dropdown.selected == 1, 'Wetlands found and selected')
    press(field(), 'ENTER')
    assert(not dropdown:IsOpen())
    assert(field():GetText() == 'Wetlands' and field():HasFocus(), 'chosen, focus stays in the field')
    ns.List:Submit(false)
    local fish = ns.tasks:Get(4)
    assert(fish.text == 'Buy fish' and fish.place.kind == 'zone' and fish.place.mapID == 1437)
    assert(field():GetText() == 'Wetlands', 'location kept')
    assert(f.input:HasFocus(), 'focus back in the task box after adding')
    assert(not f.card:IsShown(), 'the card goes until the next task')

    -- Subzones from the generated data, without being there.
    typeInto(f.input, 'Drink at the inn')
    field():SetFocus()
    typeInto(field(), 'goldsh')
    assert(dropdown.items[1].name == 'Goldshire' and dropdown.items[1].detail == 'Elwynn Forest')
    press(field(), 'ENTER')
    assert(field():GetText() == 'Goldshire, Elwynn Forest')
    ns.List:Submit(false)
    local inn = ns.tasks:Get(5).place
    assert(inn.kind == 'subzone' and inn.mapID == 1429 and inn.subzone == 'Goldshire')

    -- Arrow keys move the selection; Escape closes without choosing.
    typeInto(f.input, 'Meet at the dock')
    field():SetFocus()
    typeInto(field(), 'menethil')
    assert(#dropdown.items >= 2 and dropdown.selected == 1)
    press(field(), 'DOWN')
    assert(dropdown.selected == 2)
    press(field(), 'ESCAPE')
    assert(not dropdown:IsOpen() and field():HasFocus())
    assert(field():GetText() == 'Goldshire, Elwynn Forest', 'Escape puts back the previous choice')

    -- Map pin: disabled until one is placed.
    openDropdown()
    local pinItem
    for _, item in ipairs(dropdown.items) do if item.name == 'Map pin' then pinItem = item end end
    assert(pinItem and pinItem.disabled, 'map pin disabled without a pin')
    press(field(), 'ESCAPE')
    mapPin = { mapID = 1437, x = 0.5, y = 0.4 }
    openDropdown()
    for index, item in ipairs(dropdown.items) do
        if item.mapPin then dropdown.rows[index].scripts.OnClick(dropdown.rows[index], 'LeftButton') end
    end
    assert(field():GetText() == 'Wetlands (50.0, 40.0)', 'clicking a row chooses it')
    ns.List:Submit(false)
    local dock = ns.tasks:Get(6)
    assert(dock.place.kind == 'spot' and dock.place.mapID == 1437 and dock.place.x == 0.5)

    -- "Keep location" off: the field clears after each task.
    f.keep:SetChecked(false)
    f.keep.scripts.OnClick(f.keep, 'LeftButton')
    typeInto(f.input, 'Sell the fish')
    ns.List:Submit(false)
    assert(ns.tasks:Get(7).place.mapID == 1437)
    assert(field():GetText() == '' and ns.List.draftPlace == nil, 'location cleared for the next task')
    assert(ns.Command('Remove', 7))

    typeInto(f.input, 'x')
    openDropdown()
    dropdown:Choose(1)
    assert(field():GetText() == '' and ns.List.draftPlace == nil, 'No location clears it')
    typeInto(f.input, '')

    moveTo(1437, 'Menethil Harbor', 0.5, 0.41) -- 10 yards from the pin
    zone()
    assert(popup():IsShown() and popupIDs() == '4,6', 'both Wetlands tasks announced, got ' .. popupIDs())
    popup():Hide()

    moveTo(1429, 'Goldshire', 0.42, 0.65)
    zone()
    assert(popup():IsShown() and popupIDs() == '5', 'Goldshire task announced, got ' .. popupIDs())
    popup():Hide()
    f:Hide()
end)

step('sections expand and collapse, and remember it', function()
    ns.List:Open()
    settle()
    local f, headers = ns.List.frame, ns.List.headers
    local function section(name)
        for _, header in ipairs(headers) do
            if header:IsShown() and header.name.text == name then return header end
        end
    end
    local function rowsFor(ids)
        local shown = {}
        for _, row in ipairs(ns.List.rows) do if row:IsShown() then shown[#shown + 1] = row.taskID end end
        return table.concat(shown, ',') == ids, table.concat(shown, ',')
    end
    -- You're in Elwynn Forest: its section comes first, then A to Z, then No location.
    assert(headers[1].name.text == 'Elwynn Forest' and headers[1].hereLabel:IsShown())
    assert(not headers[2].hereLabel:IsShown(), 'only the zone you are in says so')
    assert(headers[2].name.text == 'Stormwind City' and headers[3].name.text == 'Wetlands')
    assert(headers[4].name.text == 'No location')
    assert(headers[3].count.text == '2' and headers[3].toggle.open == true)
    local ok, shown = rowsFor('5,2,4,6,3')
    assert(ok, 'rows ' .. shown)

    local wetlands = section('Wetlands')
    wetlands.scripts.OnClick(wetlands, 'LeftButton')
    settle()
    assert(section('Wetlands').toggle.open == false)
    ok, shown = rowsFor('5,2,3')
    assert(ok, 'Wetlands tasks hidden, rows ' .. shown)
    assert(app:Get('collapsedZones') == 'Wetlands', 'saved: ' .. app:Get('collapsedZones'))

    -- Reopening keeps it collapsed; adding a task there opens it again.
    f:Hide()
    f:Show()
    settle()
    assert(section('Wetlands').toggle.open == false)
    typeInto(f.input, 'Check the boat')
    ns.List:SetDraftPlace({ kind = 'zone', mapID = 1437, zone = 'Wetlands', label = 'Wetlands' })
    ns.List:Submit(false)
    settle()
    assert(section('Wetlands').toggle.open == true and app:Get('collapsedZones') == '', 'expanded for the new task')
    assert(ns.Command('Remove', ns.tasks:All()[#ns.tasks:All()].id))
    f:Hide()
end)

step('the + on a section header starts a task in that zone', function()
    ns.List:Open()
    settle()
    local f = ns.List.frame
    local function section(name)
        for _, header in ipairs(ns.List.headers) do
            if header:IsShown() and header.name.text == name then return header end
        end
    end
    local function click(button) button.scripts.OnClick(button, 'LeftButton') end
    local before = #ns.tasks:All()

    -- The tooltip names the zone.
    local lines = {}
    GameTooltip = {
        SetOwner = function() end, Show = function() end, Hide = function() end,
        SetText = function(_, text) lines[#lines + 1] = text end,
        AddLine = function(_, text) lines[#lines + 1] = text end,
    }
    local wetlands = section('Wetlands')
    wetlands.add.scripts.OnEnter(wetlands.add)
    GameTooltip = nil
    assert(table.concat(lines, '|') == 'Add a task here|Start a new task in Wetlands.', table.concat(lines, '|'))

    -- Wetlands' +: the zone is filled in, the cursor is in the task box, and
    -- the header click (collapse) didn't happen.
    click(wetlands.add)
    local draft = ns.List.draftPlace
    assert(draft and draft.kind == 'zone' and draft.zone == 'Wetlands' and draft.mapID == 1437, 'Wetlands drafted')
    assert(field():GetText() == 'Wetlands' and f.input:HasFocus())
    assert(section('Wetlands').toggle.open == true and app:Get('collapsedZones') == '', 'not collapsed by the +')
    typeInto(f.input, 'Buy fish')
    press(f.input, 'ENTER')
    settle()
    local all = ns.tasks:All()
    local added = all[#all]
    assert(#all == before + 1 and added.text == 'Buy fish', 'added')
    assert(added.place.kind == 'zone' and added.place.zone == 'Wetlands' and added.place.mapID == 1437)
    assert(ns.List.draftPlace == nil and f.input:HasFocus(), 'location cleared for the next task')

    -- Typed first, then +: the text stays and gets the zone.
    typeInto(f.input, 'Sell wool')
    click(section('Stormwind City').add)
    assert(f.input:GetText() == 'Sell wool' and ns.List.draftPlace.zone == 'Stormwind City')
    -- "No location" clears the location.
    click(section('No location').add)
    assert(ns.List.draftPlace == nil and field():GetText() == '' and f.input:GetText() == 'Sell wool')
    f.input:SetText('')

    -- While editing a task, + leaves the edit and starts a new task.
    ns.List:BeginEdit(added.id)
    assert(ns.List.editing == added.id)
    click(section('Elwynn Forest').add)
    assert(ns.List.editing == nil and f.input:GetText() == '' and ns.List.draftPlace.zone == 'Elwynn Forest')
    assert(ns.tasks:All()[#ns.tasks:All()].text == 'Buy fish', 'the edited task is unchanged')

    assert(ns.Command('Remove', added.id))
    ns.List:SetDraftPlace(nil)
    f:Hide()
end)

step('the outline has the shape of its control, in every skin', function()
    moveTo(1453, 'Trade District', 0.6, 0.7)
    zone()
    ns.List:Open()
    local f = ns.List.frame
    typeInto(f.input, 'Sell herbs')
    ns.List:SetDraftPlace(ns.Locator.Capture('zone'))
    settle()
    local before = app:Get('theme')
    local controls = {
        { f.input, f.input, 'FocusInput' }, { f.location, f.location, 'FocusInput' },
        { f.add, f.add.focus, 'FocusRed' }, { f.cancel, f.cancel.focus, 'FocusButton' },
        { f.when.link, f.when.link.focus, 'FocusButton' }, { f.keep, f.keep.focus, 'FocusSwitch' },
    }
    local function outlineOf(frame)
        local found
        for _, child in ipairs(frame.children) do
            local file = child.texture and tostring(child.texture):match('Focus%a+$')
            local strip = child.layer == 'OVERLAY' and child.color and 'square'
            if child:IsShown() and (file or strip) then
                assert(not found or found == (file or strip), 'two outlines at once')
                found = file or strip
            end
        end
        return found
    end
    local walk = { 'forever' }
    for theme in pairs(ns.THEMES) do
        if theme ~= 'forever' then
            walk[#walk + 1] = theme
            walk[#walk + 1] = 'forever'
        end
    end
    for _, control in ipairs(controls) do
        local frame, box, shape = unpack(control)
        box:SetFocus()
        for _, theme in ipairs(walk) do
            assert(app:Set('theme', theme))
            settle()
            local expected = (theme == 'forever' or shape == 'FocusSwitch') and shape or 'square'
            assert(box:HasFocus() and outlineOf(frame) == expected, shape .. ' in ' .. theme .. ': ' .. tostring(outlineOf(frame)))
            box:ClearFocus()
            assert(not outlineOf(frame), 'gone without focus')
            box:SetFocus()
        end
        box:ClearFocus()
    end
    assert(app:Set('theme', before))
    f.input:SetText('')
    ns.List:SetDraftPlace(nil)
    f:Hide()
    settle()
end)

step('keyboard only: tab through the new-task form like a web form', function()
    moveTo(1453, 'Trade District', 0.6, 0.7)
    zone()
    ns.List:Open()
    local f = ns.List.frame
    local dropdown = ns.PlaceDropdown
    local add, keep, when, cancel = f.add.focus, f.keep.focus, f.when.link.focus, f.cancel.focus
    local function ringShown(frame)
        for _, parts in pairs(frame.focusRing.outlines) do if parts[1]:IsShown() then return true end end
        return false
    end

    f.input:SetFocus()
    assert(ringShown(f.input), 'focus ring on the task box')
    -- With no task typed, there's nowhere else to go.
    press(f.input, 'TAB')
    assert(f.input:HasFocus())
    typeInto(f.input, 'Sell herbs')

    -- Tab into Location: nothing opens or changes until you type or press Down.
    press(f.input, 'TAB')
    assert(field():HasFocus() and ringShown(field()) and not ringShown(f.input))
    assert(not dropdown:IsOpen())
    press(field(), 'TAB')
    assert(when:HasFocus() and ringShown(f.when.link), 'then When')
    assert(ns.List.draftPlace == nil, 'tabbing straight through picks nothing')
    press(when, 'TAB')
    assert(cancel:HasFocus(), 'no Keep location without a location')
    press(cancel, 'TAB')
    assert(add:HasFocus() and ringShown(f.add), 'Add comes last')
    press(add, 'TAB')
    assert(f.input:HasFocus(), 'Tab wraps around to the task box')
    press(f.input, 'TAB', true)
    assert(add:HasFocus(), 'Shift+Tab goes backwards')
    press(add, 'TAB', true)
    press(cancel, 'TAB', true)
    press(when, 'TAB', true)
    assert(field():HasFocus())

    -- Down opens the quick choices; Down again and Enter picks where you are.
    press(field(), 'DOWN')
    assert(dropdown:IsOpen() and dropdown.items[1].none and dropdown.selected == 1)
    press(field(), 'DOWN')
    assert(dropdown.items[dropdown.selected].capture == 'zone')
    press(field(), 'ENTER')
    assert(not dropdown:IsOpen() and field():GetText() == 'Stormwind City')
    press(field(), 'TAB')
    press(when, 'TAB')
    assert(keep:HasFocus() and ringShown(f.keep), 'with a location, Keep location is in the order')
    press(keep, 'SPACE')
    assert(app:Get('keepLocation') == true and f.keep:GetChecked(), 'Space toggles it')
    press(keep, 'SPACE')
    assert(app:Get('keepLocation') == false)
    press(keep, 'TAB', true)
    press(when, 'TAB', true)
    assert(field():HasFocus())

    -- Type, then Tab: the highlighted match is kept and focus moves on.
    typeInto(field(), 'wetl')
    assert(dropdown:IsOpen())
    press(field(), 'TAB')
    assert(not dropdown:IsOpen() and when:HasFocus())
    assert(ns.List.draftPlace.mapID == 1437 and field():GetText() == 'Wetlands')

    -- A search with no matches is dropped on Tab.
    press(when, 'TAB', true)
    typeInto(field(), 'zzzz')
    assert(#dropdown.items == 0)
    press(field(), 'TAB')
    assert(field():GetText() == 'Wetlands' and ns.List.draftPlace.mapID == 1437)

    -- Enter on the Add button adds the task; focus goes back to the task box.
    press(when, 'TAB')
    press(keep, 'TAB')
    press(cancel, 'TAB')
    assert(add:HasFocus())
    press(add, 'ENTER')
    local herbs = ns.tasks:All()[#ns.tasks:All()]
    assert(herbs.text == 'Sell herbs' and herbs.place.mapID == 1437)
    assert(f.input:HasFocus() and f.input:GetText() == '')

    -- Enter in the Location field (list closed) adds too; Enter on the toggle
    -- adds like any field of the form; Space clicks Add.
    typeInto(f.input, 'Buy a boat')
    press(f.input, 'TAB')
    press(field(), 'ENTER')
    assert(ns.tasks:All()[#ns.tasks:All()].text == 'Buy a boat')
    typeInto(f.input, 'Buy bait')
    ns.List:SetDraftPlace({ kind = 'zone', mapID = 1437, zone = 'Wetlands', label = 'Wetlands' })
    keep:SetFocus()
    press(keep, 'ENTER')
    assert(ns.tasks:All()[#ns.tasks:All()].text == 'Buy bait' and app:Get('keepLocation') == false)
    typeInto(f.input, 'Fish')
    press(f.input, 'TAB', true)
    typeInto(add, ' ')
    press(add, 'SPACE')
    local fish = ns.tasks:All()[#ns.tasks:All()]
    assert(fish.text == 'Fish' and add:GetText() == '', 'Space clicks Add and types nothing')

    -- While editing a task, Location and the toggle are hidden and skipped.
    ns.List:BeginEdit(fish.id)
    press(f.input, 'TAB')
    assert(cancel:HasFocus(), 'Tab skips the hidden Location field')
    press(cancel, 'TAB')
    assert(add:HasFocus())
    press(add, 'TAB')
    assert(f.input:HasFocus())
    press(f.input, 'TAB', true)
    f:Hide()
    assert(not add:HasFocus(), 'closing the window lets go of the keyboard')
    assert(not dropdown:IsOpen())
end)

step('minimap button opens the list and can be dragged around the minimap', function()
    local button = _G.WanderlistMinimapButton
    assert(button and button:IsShown(), 'minimap button shown by default')
    assert(button.points[1] == 'CENTER' and button.points[2] == Minimap)
    button.scripts.OnClick(button, 'LeftButton')
    assert(ns.List.frame:IsShown(), 'left-click opens the list')
    button.scripts.OnClick(button, 'LeftButton')
    assert(not ns.List.frame:IsShown(), 'and closes it')
    button.scripts.OnClick(button, 'RightButton')
    ns.options:Close()

    -- Drag: the cursor is straight above the minimap's center.
    button.scripts.OnDragStart(button)
    button.scripts.OnUpdate(button, 0.1)
    button.scripts.OnDragStop(button)
    assert(math.abs(app:Get('minimapAngle') - 90) < 0.01, 'angle ' .. app:Get('minimapAngle'))
    settle()
    assert(math.abs(button.points[4]) < 0.01 and math.abs(button.points[5] - 80) < 0.01, 'placed above the minimap')

    assert(app:Set('minimapButton', false))
    settle()
    assert(not button:IsShown(), 'hidden from settings')
    assert(app:Set('minimapButton', true))
    settle()

    Wanderlist_OnAddonCompartmentClick('Wanderlist', 'LeftButton')
    assert(ns.List.frame:IsShown(), 'the addon menu entry toggles the list too')
    ns.List.frame:Hide()
end)

step('the popup adds tasks for where you are, and opens by hand', function()
    local handler
    for key, fn in pairs(SlashCmdList) do
        if type(key) == 'string' and key:find('WANDERLIST') then handler = fn end
    end
    local function shift(down) IsShiftKeyDown = function() return down end end
    local function last() local all = ns.tasks:All() return all[#all] end

    -- A zone with no tasks: nothing pops up by itself.
    if popup():IsShown() then popup():Hide() end
    MAPS[1440] = { name = 'Ashenvale', mapType = 3, parentMapID = 13 }
    moveTo(1440, '', 0.5, 0.5)
    zone()
    assert(not popup():IsShown(), 'nothing here to announce')

    -- Shift-click on the minimap button opens it anyway, empty, ready to add to,
    -- without taking the keyboard.
    local button = _G.WanderlistMinimapButton
    shift(true)
    button.scripts.OnClick(button, 'LeftButton')
    shift(false)
    settle()
    local f = popup()
    assert(f:IsShown() and popupIDs() == '' and f.empty:IsShown(), 'empty popup')
    assert(not ns.List.frame:IsShown(), 'Shift-click does not open the list')
    assert(not f.input:HasFocus(), 'the keyboard stays with the game')
    assert(f.input.placeholder.text == 'Add a task for Ashenvale...', f.input.placeholder.text)

    -- Type a task and press Enter: added for Ashenvale and listed right there.
    assert(not f.input:IsShown(), 'the box waits until you ask for it')
    local short = f:GetHeight()
    f.addTask.scripts.OnClick(f.addTask)
    assert(f.input:IsVisible() and f.input:HasFocus() and not f.addTask:IsShown() and f:GetHeight() > short)
    typeInto(f.input, 'Chop wood')
    press(f.input, 'ENTER')
    settle()
    local wood = last()
    assert(wood.text == 'Chop wood' and wood.place.kind == 'zone' and wood.place.zone == 'Ashenvale')
    assert(popupIDs() == tostring(wood.id) and not f.empty:IsShown(), 'listed in the popup')
    assert(f.input:GetText() == '' and f.input:HasFocus(), 'ready for the next one')
    press(f.input, 'ENTER')
    assert(last().id == wood.id, 'Enter on an empty box adds nothing')
    press(f.input, 'ESCAPE')
    assert(not f.input:HasFocus() and not f.input:IsShown() and f.addTask:IsShown() and f:GetHeight() < 1000)

    -- Ticking everything off doesn't close a popup you opened yourself.
    local row = ns.Popup.rows[1]
    row.check:SetChecked(true)
    row.check.scripts.OnClick(row.check)
    settle(2)
    assert(ns.tasks:Get(wood.id).done and f:IsShown(), 'opened by hand: stays open')

    -- /wl here and the key bindings toggle it; /wl here <task> still adds.
    handler('here')
    assert(not f:IsShown())
    handler('here')
    assert(f:IsShown() and f.empty:IsShown(), 'done tasks are not listed again')
    Wanderlist_ToggleHere()
    assert(not f:IsShown(), 'key binding closes it')
    Wanderlist_ToggleHere()
    assert(f:IsShown(), 'and opens it')
    f:Hide()
    local bindings = io.open('Wanderlist/Bindings.xml'):read('*a')
    for name in bindings:gmatch('<Binding name="([%w_]+)"') do
        assert(type(_G['BINDING_NAME_' .. name]) == 'string', name .. ' has a name in Key Bindings')
    end
    local _, sections = bindings:gsub('category="Wanderlist"', '')
    local _, total = bindings:gsub('<Binding ', '')
    assert(total == 3 and sections == total, 'every key is in the Wanderlist section')
    Wanderlist_ToggleList()
    assert(ns.List.frame:IsShown(), 'list key binding')
    ns.List.frame:Hide()
    handler('here Fish the lake')
    local fish = last()
    assert(fish.text == 'Fish the lake' and fish.place.zone == 'Ashenvale' and not f:IsShown())

    -- An arrival popup still closes when everything's done, but not while
    -- you're typing a new task in it.
    moveTo(1437, '', 0.5, 0.5)
    zone()
    if f:IsShown() then f:Hide() end
    moveTo(1440, '', 0.5, 0.5)
    zone()
    assert(f:IsShown() and popupIDs() == tostring(fish.id), 'arrival announces, got ' .. popupIDs())
    ns.Popup:SetAdding(true)
    typeInto(f.input, 'Half typed')
    row = ns.Popup.rows[1]
    row.check:SetChecked(true)
    row.check.scripts.OnClick(row.check)
    settle(2)
    assert(f:IsShown(), 'stays open while typing')
    f:Hide()
    assert(f.input:GetText() == '' and not f.input:HasFocus(), 'closing clears the box')

    assert(ns.Command('Remove', wood.id))
    assert(ns.Command('Remove', fish.id))
    MAPS[1440] = nil
end)

step('the popup lists the rest of the zone, and cities inside it', function()
    -- Open tasks by now: 5 "Drink at the inn" (Goldshire, Elwynn Forest) and
    -- 2 "Call mom back" (a spot in Stormwind City's Trade District).
    local f = popup()
    local function headers()
        local names = {}
        for _, header in ipairs(ns.Popup.headers) do
            if header:IsShown() then names[#names + 1] = header.name.text end
        end
        return table.concat(names, ',')
    end
    local function rowIDs()
        local ids = {}
        for _, row in ipairs(ns.Popup.rows) do
            if row:IsShown() then ids[#ids + 1] = row.taskID end
        end
        return table.concat(ids, ',')
    end
    local function tick(id, done)
        for _, row in ipairs(ns.Popup.rows) do
            if row:IsShown() and row.taskID == id then
                row.check:SetChecked(done)
                row.check.scripts.OnClick(row.check)
                return
            end
        end
        error('no row for task ' .. id)
    end
    local function arriveInElwynn()
        moveTo(1437, '', 0.5, 0.5)
        zone()
        if f:IsShown() then f:Hide() end
        moveTo(1429, '', 0.4, 0.6)
        zone()
    end
    assert(app:Get('popupNearby'), 'on by default')

    -- Nothing in Elwynn Forest itself, but Goldshire has a task, and so does
    -- Stormwind City, which sits inside Elwynn: entering the zone shows them.
    local before = sounds
    arriveInElwynn()
    assert(f:IsShown() and sounds == before + 2, 'entering the zone shows the rest of it')
    assert(popupIDs() == '', 'nothing is here itself')
    assert(f.where.text == 'To do nearby' and f.title.text == 'Elwynn Forest', f.where.text .. ' / ' .. f.title.text)
    assert(not f.fold:IsShown(), 'nothing right here, so the rest is not folded away')
    assert(headers() == 'Goldshire,Stormwind City', headers())
    assert(rowIDs() == '5,2', rowIDs())
    assert(not f.empty:IsShown())

    -- Walking into Goldshire announces its task, which moves up out of its section.
    moveTo(1429, 'Goldshire', 0.42, 0.65)
    zone('ZONE_CHANGED')
    assert(popupIDs() == '5' and sounds == before + 3, 'Goldshire announced, got ' .. popupIDs())
    settle()
    assert(f.where.text == 'To do here' and f.title.text == 'Goldshire')
    assert(headers() == '' and rowIDs() == '5' and f.fold:IsShown(), 'the rest of the zone folds into a line')
    assert(f.fold.label.text == '1 more in Elwynn Forest', f.fold.label.text)
    f.fold.scripts.OnClick(f.fold)
    assert(headers() == 'Stormwind City' and rowIDs() == '5,2', headers() .. ' / ' .. rowIDs())
    -- Walking back out doesn't announce it again.
    moveTo(1429, '', 0.4, 0.6)
    zone('ZONE_CHANGED')
    assert(sounds == before + 3 and f:IsShown() and rowIDs() == '5,2')
    -- Ticking what you came for closes it, even with Stormwind still open.
    tick(5, true)
    settle(1.5)
    assert(not f:IsShown(), 'closes once the tasks here are done')
    assert(ns.Command('SetDone', 5, false))
    settle()

    -- Opened by hand: tasks ticked in a section stay (greyed) until it closes.
    ns.Tracker.ShowHere()
    assert(f:IsShown() and headers() == 'Goldshire,Stormwind City')
    tick(2, true)
    settle()
    assert(ns.tasks:Get(2).done and rowIDs() == '5,2', 'still listed, got ' .. rowIDs())
    tick(2, false)
    settle()
    f:Hide()

    -- Combat hides it and brings it back, like any arrival popup.
    arriveInElwynn()
    assert(f:IsShown() and not ns.Popup.manual)
    combat = true
    W.event('PLAYER_REGEN_DISABLED')
    assert(not f:IsShown())
    combat = false
    W.event('PLAYER_REGEN_ENABLED')
    settle()
    assert(f:IsShown() and headers() == 'Goldshire,Stormwind City', 'back after combat')
    f:Hide()

    -- Only one way round: Elwynn's tasks don't show in Stormwind.
    moveTo(1453, 'Cathedral Square', 0.9, 0.9)
    zone()
    ns.Tracker.ShowHere()
    assert(headers() == 'Trade District' and rowIDs() == '2', headers() .. ' / ' .. rowIDs())
    f:Hide()

    -- The preview shows a sample section.
    ns.Popup:Preview()
    assert(headers() == '' and f.fold:IsShown())
    f.fold.scripts.OnClick(f.fold)
    assert(headers() == 'Goldshire')
    f:Hide()

    -- Setting off: back to just the tasks here.
    assert(app:Set('popupNearby', false))
    settle()
    assert(#ns.hereState:Read().nearby == 0)
    arriveInElwynn()
    assert(not f:IsShown(), 'nothing here, so no popup')
    ns.Tracker.ShowHere()
    assert(headers() == '' and f.empty:IsShown())
    f:Hide()
    ns.Popup:Preview()
    assert(headers() == '', 'no sample section either')
    f:Hide()
    assert(app:Set('popupNearby', true))
    settle()
    assert(#ns.hereState:Read().nearby == 2)
end)

step('buttons come in variants, and the list keeps to its grid', function()
    local Kit = ns.Kit
    ns.List:Open()
    settle()
    local f = ns.List.frame
    local function at(frame, point) return frame.anchors and frame.anchors[point] end

    -- Title bar: ghost icon buttons, their icons PAD in from the corner.
    assert(f.close.variant == 'ghost' and f.close.icon.atlas == 'uitools-icon-close')
    assert(not f.close.label:IsShown() and f.close.width == 24 and f.close.height == 24)
    local corner = at(f.close, 'TOPRIGHT')
    assert(corner[2] == -(Kit.PAD - 4) and corner[3] == -(Kit.PAD - 4), 'close sits PAD - 4 in')
    f.more.scripts.OnClick(f.more)
    menuLabel(lastMenu, 'Export tasks...').choose()
    assert(ns.ShareText.copy:IsShown(), 'the ... menu exports tasks')
    ns.ShareText.copy:Hide()
    menuLabel(lastMenu, 'Import tasks...').choose()
    assert(ns.ShareText.add:IsShown(), 'and imports them')
    ns.ShareText.add:Hide()
    menuLabel(lastMenu, 'Settings').choose()
    assert(ns.options:IsShown(), 'the ... menu opens settings')
    ns.options:Close()

    -- Ghost: quiet until pointed at, faded when disabled.
    local ghost = f.close
    assert(ghost.fill:GetAlpha() == 0 and ghost.content:GetAlpha() < 1)
    ghost.scripts.OnEnter(ghost)
    assert(ghost.fill:GetAlpha() > 0 and ghost.content:GetAlpha() == 1)
    ghost.scripts.OnLeave(ghost)
    assert(ghost.fill:GetAlpha() == 0)
    -- Art the client doesn't have: the text shows instead, and the button grows to fit.
    local missing = Kit.Button(f, { label = 'Settings', icon = { 'no-such-atlas' }, variant = 'ghost', size = 'icon' })
    assert(missing.icon.atlas == nil and missing.label:IsShown() and missing.width > 24)
    missing:Hide()
    -- Default buttons are SND's themed control, sized to fit unless given a width.
    assert(f.add.variant == 'default' and f.add.width >= 64 and f.add.label.text == 'Add')

    -- The grid: form controls at 0; arrows and checkboxes 8 in; names and
    -- task text 34 in; + and ... in one column on the right.
    assert(f.cancel.width == f.add.width, 'Cancel and Add are the same size')
    -- The form hangs off the title and "You are in" line, so they get sizes
    -- of their own (a font not ready at login left them unsized).
    assert(f.title:GetHeight() > 0 and f.here:GetHeight() > 0 and at(f.title, 'RIGHT'), 'the header has a size')
    local header, row = ns.List.headers[1], ns.List.rows[1]
    assert(at(header.toggle, 'CENTER')[4] == 8 + 18 / 2, 'arrow centered over the checkboxes')
    assert(header.toggle.atlas == 'uitools-icon-chevron-down' or header.toggle.atlas == 'uitools-icon-chevron-right')
    assert(at(header.name, 'LEFT')[4] == 34 and at(row.text, 'TOPLEFT')[2] == 34)
    assert(at(row.check, 'TOPLEFT')[2] == 8)
    assert(header.add.icon.atlas == 'uitools-icon-plus' and header.add.variant == 'ghost')
    assert(at(row.arrow, 'CENTER')[4] == at(header.add, 'RIGHT')[2] - header.add.width / 2, 'arrows center under the +')
    local dotsY = select(5, unpack(at(f.more.label, 'CENTER')))
    assert(dotsY > 0, 'the dots are raised to the middle')

    -- The task area reaches the inputs' right edge unless the scrollbar shows.
    local scroll = ns.List.scroller.scroll
    local height = scroll.height
    scroll.height = 10000
    ns.List:Render()
    assert(at(scroll, 'BOTTOMRIGHT')[4] == -Kit.PAD and not ns.List.scroller.bar:IsShown(), 'full width')
    scroll.height = 10
    ns.List:Render()
    assert(at(scroll, 'BOTTOMRIGHT')[4] == -Kit.PAD - 14 and ns.List.scroller.bar:IsShown(), 'room for the bar')
    scroll.height = height
    f:Hide()

    -- Every variant draws in every size; /wl buttons shows them all.
    for _, variant in ipairs(Kit.BUTTON_VARIANTS) do
        for _, size in ipairs(Kit.BUTTON_SIZES) do
            local button = Kit.Button(f, { label = 'Go', icon = Kit.ICONS.plus, variant = variant, size = size })
            assert(button.variant == variant and button.height == button.sizeSpec.height, variant .. ' ' .. size)
            if size:find('^icon') then assert(button.width == button.height and not button.label:IsShown()) end
            button:Hide()
        end
    end
    -- Minimal: SND's button for default, flat fills and lines for the rest.
    assert(app:Get('theme') == 'minimal')
    local themes = ns.SomethingNeedDoing.Themes
    local function point(button) button.scripts.OnEnter(button) end
    local function leave(button) button.scripts.OnLeave(button) end
    local primary = Kit.Button(f, { label = 'Go' })
    local outline = Kit.Button(f, { label = 'Go', variant = 'outline' })
    local secondary = Kit.Button(f, { label = 'Go', variant = 'secondary' })
    local ghost2 = Kit.Button(f, { label = 'Go', variant = 'ghost' })
    local destructive = Kit.Button(f, { label = 'Delete', variant = 'destructive' })
    local link = Kit.Button(f, { label = 'Open', variant = 'link' })
    assert(primary.variant == 'default' and primary.backdrop.edgeSize == 1, "SND's thin Minimal button")
    assert(primary.background[1] == themes.modern.colors.surface[1] and primary.border[1] == themes.modern.colors.border[1])
    point(primary)
    assert(primary.border[1] == themes.modern.colors.accent[1], 'border lights up')
    leave(primary)
    primary:SetEnabled(false)
    primary.scripts.OnDisable(primary)
    -- Disabled stays readable: muted text near full strength, the box fades.
    assert(primary:GetAlpha() == 1 and primary.content:GetAlpha() == 0.85, 'disabled text stays readable')
    assert(primary.label.textColor[1] == themes.modern.colors.muted[1], 'in the muted color')
    assert(primary.border[4] < themes.modern.colors.border[4], 'the box fades')
    primary:SetEnabled(true)
    primary.scripts.OnEnable(primary)
    assert(outline.theme == 'minimal' and outline.fill:GetAlpha() == 0 and outline.edges[1]:IsShown())
    assert(secondary.fill:GetAlpha() > 0 and secondary.backdrop == nil)
    assert(destructive.label.textColor[2] == 0.76 and (destructive.fill.tint or destructive.fill.textColor)[1] == Kit.DANGER[1], 'destructive: red fill, light red text')
    destructive:SetEnabled(false)
    destructive.scripts.OnDisable(destructive)
    assert(destructive.content:GetAlpha() == 0.85 and destructive.fill:GetAlpha() < 0.1, 'disabled: quieter, still red')
    destructive:SetEnabled(true)
    destructive.scripts.OnEnable(destructive)
    outline:SetEnabled(false)
    outline.scripts.OnDisable(outline)
    assert(outline.edges[1]:GetAlpha() < 1 and outline.label.textColor[1] == themes.modern.colors.muted[1], 'outline: faded border')
    outline:SetEnabled(true)
    outline.scripts.OnEnable(outline)
    assert(outline.edges[1]:GetAlpha() == themes.modern.colors.border[4], 'border back')
    assert(link.fill == nil and not link.underline:IsShown())
    point(link)
    assert(link.underline:IsShown(), 'link underlines on hover')
    leave(link)

    -- WoW Forever: the same buttons restyle with the game's own pieces.
    assert(header.band:GetAlpha() == 0.10)
    assert(app:Set('theme', 'forever'))
    settle()
    assert(header.band:GetAlpha() == 0.10, 'section bands stay see-through after a skin change')
    assert(primary.theme == 'forever' and primary.red[1]:IsShown())
    local function face(button) return button.red[1].atlas end
    assert(face(primary) == '128-RedButton-Left', "the game's red button")
    assert(primary.backdrop == nil and primary.label.textColor[1] == 1 and primary.label.textColor[3] == 1, 'red button, white text')
    point(primary)
    assert(primary.glow:IsShown() and primary.glow.atlasName == '128-RedButton-Highlight')
    primary.scripts.OnMouseDown(primary)
    assert(face(primary) == '128-RedButton-Left-Pressed')
    assert(primary.content.anchors.TOPLEFT[2] == 1 and primary.content.anchors.TOPLEFT[3] == -1, 'pressed nudges the text')
    primary.scripts.OnMouseUp(primary)
    leave(primary)
    assert(face(primary) == '128-RedButton-Left' and primary.content.anchors.TOPLEFT[2] == 0)
    primary:SetEnabled(false)
    primary.scripts.OnDisable(primary)
    assert(face(primary) == '128-RedButton-Left-Disabled')
    assert(primary.content:GetAlpha() == 1 and primary.label.textColor[1] == 0.75, "grey text on the game's grey button")
    primary:SetEnabled(true)
    primary.scripts.OnEnable(primary)

    for _, dark in ipairs({ secondary, outline, link }) do
        assert(dark.art:IsShown() and dark.art.atlasName == 'common-button-tertiary-normal' and dark.backdrop == nil,
            "secondary and link: the game's dark button")
        point(dark)
        assert(dark.art.atlasName == 'common-button-tertiary-hover')
        leave(dark)
    end
    assert(not secondary.fill:IsShown() and not link.underline:IsShown(), "Minimal's pieces are gone")
    assert(not outline.edges[1]:IsShown(), 'no flat outline around the art')
    assert(destructive.backdrop == nil and face(destructive) == '128-RedButton-Left' and destructive.label.textColor[3] == 1)
    assert(not ghost2.backdrop and not (ghost2.glow and ghost2.glow:IsShown()) and not ghost2.fill:IsShown())
    local resting = ghost2.label.textColor[1]
    point(ghost2)
    assert(not ghost2.fill:IsShown() and ghost2.label.textColor[1] > resting, 'it lights up itself, with no box')
    leave(ghost2)
    assert(ghost2.label.textColor[1] == resting)

    -- A client without the game's button art keeps SND's Forever buttons.
    local getAtlas = C_Texture.GetAtlasInfo
    C_Texture.GetAtlasInfo = function(name)
        if not name:find('RedButton') and not name:find('tertiary') then return getAtlas(name) end
    end
    for _, variant in ipairs({ 'default', 'secondary', 'destructive' }) do
        local plain = Kit.Button(f, { label = 'Go', variant = variant })
        assert(plain.theme == 'forever' and plain.backdrop.bgFile and not plain.red and not plain.art, variant .. ' falls back')
        plain:Hide()
    end
    C_Texture.GetAtlasInfo = getAtlas

    -- And back to Minimal.
    assert(app:Set('theme', 'minimal'))
    settle()
    assert(primary.theme == 'minimal' and not primary.red[1]:IsShown() and primary.backdrop.edgeSize == 1)
    assert(outline.backdrop == nil and outline.edges[1]:IsShown())
    assert(secondary.backdrop == nil and secondary.fill:IsShown())
    assert(destructive.backdrop == nil and not destructive.red[1]:IsShown() and not destructive.glow:IsShown()
        and destructive.label.textColor[2] == 0.76, 'Minimal destructive stays red')
    for _, b in ipairs({ primary, outline, secondary, ghost2, destructive, link }) do b:Hide() end
    assert(ns.Popup:Build().open.variant == 'link', 'Open list is a link, so Dismiss stands out')

    local handler
    for key, fn in pairs(SlashCmdList) do
        if type(key) == 'string' and key:find('WANDERLIST') then handler = fn end
    end
    handler('buttons')
    settle()
    local gallery = ns.Gallery.frame
    assert(gallery:IsShown() and #ns.Gallery.rows == #Kit.BUTTON_VARIANTS + 1, 'every variant, then primary')
    assert(#ns.Gallery.rows[1].buttons == #Kit.BUTTON_SIZES + 2)
    local sample = ns.Gallery.rows[#ns.Gallery.rows].buttons[3]
    for _, theme in ipairs({ 'minimal', 'wayfarer', 'seaglass' }) do
        assert(app:Set('theme', theme))
        settle()
        assert(sample.style.fill == 'accent', theme .. ' fills the main button')
        assert(ns.Gallery.rows[1].buttons[3].style.fill ~= 'accent', 'only the main button')
    end
    assert(app:Set('theme', 'forever'))
    settle()
    assert(sample.style.red, 'Forever keeps its red button')
    assert(app:Set('theme', 'minimal'))
    settle()
    assert(not ns.Gallery.rows[1].buttons[#Kit.BUTTON_SIZES + 2]:IsEnabled(), 'last column disabled')
    handler('buttons')
    assert(not gallery:IsShown())
end)

step('the list resizes from its corner, and resets to its default size', function()
    ns.List:Open()
    settle()
    local list = ns.List.frame
    local grip = list.grip
    assert(grip and grip:IsShown(), 'a grip in the corner')
    assert(list.width == 380 and list.height == 540)

    -- The size and the new center go in one write, so the window doesn't jump
    -- back to its old center in between.
    local writes = 0
    local setMany = app.SetMany
    app.SetMany = function(...) writes = writes + 1; return setMany(...) end
    dragCorner(grip, 140, -60)
    app.SetMany = setMany
    assert(writes == 1, 'size and position saved together')
    settle()
    assert(app:Get('listWidth') == 520 and app:Get('listHeight') == 600, 'size saved')
    assert(list.width == 520 and list.height == 600)
    -- Sections and rows fill the new width.
    local header = ns.List.headers[1]
    assert(header.width >= 520 - 2 * 16 - 14, 'sections laid out for the new width')

    -- It comes back at that size.
    list:Hide()
    ns.List:Open()
    settle()
    assert(list.width == 520 and list.height == 600)

    -- Double-click the grip, or Settings > Reset list size.
    grip.scripts.OnDoubleClick(grip)
    settle()
    assert(app:Get('listWidth') == 380 and app:Get('listHeight') == 540 and list.width == 380, 'double-click resets')
    assert(header.width <= 380 - 2 * 16, 'laid out for the default width again')
    assert(app:SetMany({ listWidth = 600, listHeight = 700 }))
    settle()
    assert(list.width == 600)
    ns.List:ResetSize()
    settle()
    assert(list.width == 380 and list.height == 540, 'Reset list size')
    list:Hide()
end)

step('scrolling content fades out toward an edge with more past it', function()
    local Kit = ns.Kit
    local holder = CreateFrame('Frame', nil, UIParent)
    local s = Kit.Scroller(holder)
    s.scroll.height = 100
    local items = {}
    for i = 1, 8 do
        items[i] = { frame = CreateFrame('Frame', nil, s.content), y = (i - 1) * 30, height = 24 }
    end
    items[3].alpha = 0.55
    s:SetItems(items)
    -- Rows fade over the last 80 pixels, on by default.
    assert(app:Get('listScrollFade') == true)
    s:SetContentHeight(240, 200)
    -- At the top: nothing above, so only the bottom edge fades.
    assert(items[1].frame:GetAlpha() == 1 and items[2].frame:GetAlpha() == 70 / 80, 'fades toward the bottom')
    assert(items[3].frame:GetAlpha() == 0.55 * 40 / 80 and items[4].frame:GetAlpha() == 0.15, 'the last rows in view fade')
    assert(items[6].frame:GetAlpha() == 0.15, 'rows out of view are faintest')
    -- Scrolled to the bottom: the top edge fades instead.
    s.bar:SetValue(140)
    s.bar.scripts.OnValueChanged(s.bar, 140)
    assert(math.abs(items[6].frame:GetAlpha() - 34 / 80) < 1e-9, 'the first row in view fades')
    assert(items[8].frame:GetAlpha() == 1, 'nothing below')
    -- The setting turns it off.
    s.bar:SetValue(0)
    s.bar.scripts.OnValueChanged(s.bar, 0)
    assert(app:Set('listScrollFade', false))
    settle()
    s:Fade()
    assert(items[4].frame:GetAlpha() == 1 and items[3].frame:GetAlpha() == 0.55, 'off; a finished task keeps its own dimming')
    assert(app:Set('listScrollFade', true))
    -- Everything fits: no fade.
    s:SetContentHeight(90, 200)
    assert(items[1].frame:GetAlpha() == 1 and items[2].frame:GetAlpha() == 1)
    holder:Hide()
end)

step('location pickers are solid, so the list does not show through', function()
    assert(app:Set('theme', 'forever'))
    settle()
    for _, picker in ipairs({ ns.PlaceDropdown, ns.PlacePicker }) do
        local f = picker:Build()
        local solid = f.solid
        assert(solid.color[4] == 1, 'opaque')
        assert(solid.anchors.TOPLEFT[2] == ns.Native.RIM, "inside the game's frame")
    end
    assert(app:Set('theme', 'minimal'))
    settle()
    assert(ns.PlaceDropdown.frame.solid.anchors.TOPLEFT[2] == 3, 'inside the Minimal border')
    assert(app:Set('theme', 'forever'))
    settle()
    assert(ns.PlaceDropdown.frame.solid.anchors.TOPLEFT[2] == ns.Native.RIM)
end)

-- A shown section heading of the list, by name.
local function plate(name)
    for _, header in ipairs(ns.List.headers) do
        if header:IsVisible() and header.name:GetText() == name and header.heading.plate[1]:IsShown() then return header end
    end
end
step("Forever wears the game's own window frame, and gives it back", function()
    local list = ns.List
    list:Open()
    ns.QuickAdd:Open(nil)
    settle()
    local windows = { list.frame, ns.QuickAdd.frame }
    local function framed(shown)
        for _, f in ipairs(windows) do
            assert((f.native ~= nil and f.native.topLeft:IsShown()) == shown, 'the frame')
            assert(f.strip:IsShown() == shown and (f.backdrop == nil) == shown, "the title strip, in place of SND's border")
            assert(f.close.exit == shown and f.close.content:IsShown() ~= shown, 'the red X')
        end
        assert(ns.QuickAdd.frame.title:IsShown() ~= shown, 'a dialog says its title once')
    end
    assert(app:Set('theme', 'forever'))
    settle()
    framed(true)
    assert(ns.QuickAdd.frame.strip:GetText() == 'New task')
    assert(list.frame.input.backdrop == nil and list.frame.input.nativeArt[1]:IsShown(), "the game's box")
    assert(app:Set('theme', 'frost'))
    settle()
    framed(false)
    assert(ns.QuickAdd.frame.title.anchors.TOPLEFT[3] == -ns.Kit.PAD, 'its title is back where it was')
    assert(list.frame.input.backdrop and not list.frame.input.nativeArt[1]:IsShown(), "Frost's own box")

    local getAtlas = C_Texture.GetAtlasInfo
    C_Texture.GetAtlasInfo = function(name) if not name:find('Frame%-Metal') then return getAtlas(name) end end
    assert(app:Set('theme', 'forever'))
    settle()
    framed(false)
    C_Texture.GetAtlasInfo = getAtlas
    assert(app:Set('theme', 'minimal'))
    settle()
    assert(app:Set('theme', 'forever'))
    settle()
    framed(true)
    ns.QuickAdd.frame:Hide()
    list.frame:Hide()
end)

step("Forever names groups on the game's plates, and gives them back", function()
    local list, getAtlas = ns.List, C_Texture.GetAtlasInfo
    local layoutBefore, pageBefore, kindBefore = app:Get('windowLayout'), list.page, list.kind
    list:Open()
    local function wear(theme, missing)
        assert(app:Set('theme', 'minimal'))
        settle()
        C_Texture.GetAtlasInfo = function(name)
            if missing and name:find(missing) then return nil end
            return getAtlas(name)
        end
        assert(app:Set('theme', theme))
        settle()
    end
    local function shown(kind)
        local count = 0
        for _, header in ipairs(list.headers) do
            if header:IsShown() and header.heading then
                local texture = kind == 'plate' and header.heading.plate[1] or header.heading.stripe
                if texture:IsShown() then count = count + 1 end
            end
        end
        return count
    end
    for _, layout in ipairs({ 'here', 'tabs', 'pages', 'filter' }) do
        assert(app:Set('windowLayout', layout))
        wear('forever')
        if layout == 'pages' then list:SetPage('all') else list:SetKind('all') end
        settle()
        assert(shown(layout == 'here' and 'plate' or 'stripe') > 0, layout .. ': its groups wear the art')
        wear('frost')
        assert(shown('plate') + shown('stripe') == 0, layout .. ': and Frost has none of it')
        wear('forever', '^UI%-Character%-Info%-Title')
        assert(shown('plate') + shown('stripe') == 0, layout .. ': nor does a client without the plate')
        assert(list.frame.native.topLeft:IsShown(), layout .. ': which still has the frame')
        wear('forever', '^Options_Tab_')
        assert(shown('plate') + shown('stripe') > 0, layout .. ': a client without the tabs still has plates')
    end
    list:SetPage(pageBefore)
    list:SetKind(kindBefore)
    assert(app:Set('windowLayout', layoutBefore))
    C_Texture.GetAtlasInfo = getAtlas
    wear('forever')
    list.frame:Hide()
end)

step('pointing at a heading lights its own art, and only Done has no +', function()
    local list = ns.List
    local layoutBefore, sizeBefore = app:Get('windowLayout'), app:Get('fontSize')
    assert(app:Set('windowLayout', 'here') and app:Set('theme', 'forever'))
    local _, done = ns.AddTask('Finished already', { kind = 'zone', mapID = 1453, zone = 'Stormwind City', label = 'Stormwind City' })
    ns.Command('SetDone', done.id, true)
    list:Open()
    local function point(header, on)
        header.mouseOver = on
        header.scripts[on and 'OnEnter' or 'OnLeave'](header)
    end
    local function places(header) return header.name.anchors.LEFT[2], header.count.anchors.RIGHT[2] end
    for _, size in ipairs({ 13, 20 }) do
        assert(app:Set('fontSize', size))
        settle()
        local header, here = assert(plate('Done'), 'Done is on a plate'), assert(plate('To do here'))
        local name, count = places(header)
        point(header, true)
        assert(header.light.alpha == 0, 'no box over the plate')
        for index, light in ipairs(header.heading.light) do
            local art = header.heading.plate[index]
            assert(light:IsShown() and light.atlas == art.atlas and light.fills == art and light.blendMode == 'ADD', 'the plate, lit')
            for side = 1, 4 do assert(light.texCoord[side] == art.texCoord[side], 'the same part of it') end
        end
        local nowName, nowCount = places(header)
        assert(nowName == name and nowCount == count, 'nothing moves')
        point(header, false)
        assert(not header.heading.light[1]:IsShown())

        local _, counted = places(here)
        assert(counted == count, 'the counts line up, with a + or without')
        point(here, true)
        assert(here.add:IsShown())
        local far = -here.add.anchors.RIGHT[2] + here.add:GetWidth() / 2
        assert(math.abs(far - ns.Kit.PlateArrow(here:GetHeight())) < 0.01, 'as far in as the arrow at the other end')
        assert(-counted >= far + here.add.sizeSpec.icon / 2 + 2, 'and clear of the count')
        point(here, false)
        assert(not here.add:IsShown())
    end
    assert(app:Set('fontSize', 13))
    for _, skin in ipairs({ 'minimal', 'forever' }) do
        for _, layout in ipairs({ 'here', 'filter', 'tabs', 'pages' }) do
            assert(app:SetMany({ theme = skin, windowLayout = layout }))
            settle()
            local header = assert(list.headerByKey[list.DONE], layout .. ' has Done')
            point(header, true)
            assert(not header.add:IsShown(), 'no + on Done: ' .. skin .. ', ' .. layout)
            point(header, false)
        end
    end
    list.frame:Hide()
    ns.Command('Remove', done.id)
    assert(app:Set('fontSize', sizeBefore) and app:Set('windowLayout', layoutBefore))
    settle()
end)

step('one refused font leaves every other text its size', function()
    assert(#app.log:Entries() == 0, 'nothing was refused before this')
    local Kit = ns.Kit
    local f = openSettings('look')
    f:SetSize(760, 560)
    settle()
    local heading = ns.options.frame.heading
    local function is(text, size) return math.abs(text.fontSize - size) < 0.5 end
    assert(is(heading, 22), 'the page heading is the largest')
    local refused = f:CreateFontString()
    local setFont = refused.SetFont
    refused.SetFont = function() return false end
    Kit.Font(refused, 'body')
    assert(is(heading, 22) and is(ns.options.frame.version, 13), 'straight away')
    local late = Kit.Text(f, 'heading', 'heading')
    assert(is(late, 16), 'and text made afterwards')
    settle(20)
    assert(is(heading, 22) and is(late, 16), 'however long it stays refused')
    refused.SetFont = setFont
    app.fonts:Refresh()
    settle()
    assert(is(refused, app:Get('fontSize')), 'and it gets its own once the game allows it')
    assert(app.log:Entries()[1].message == 'A text lost its font size', 'and the log says so')
    app.log:Clear()
    ns.options:Close()
end)

step("Forever's scrollbar is the game's, arrows and all, and steps aside", function()
    local list, kit, getAtlas = ns.List, ns.Kit, C_Texture.GetAtlasInfo
    local scroller = list.scroller
    local bar, scroll = scroller.bar, scroller.scroll
    local height = scroll.height
    list:Open()
    local function wear(theme, missing)
        assert(app:Set('theme', 'minimal'))
        C_Texture.GetAtlasInfo = function(name) return not (missing and name:find(missing)) and getAtlas(name) or nil end
        settle()
        assert(app:Set('theme', theme))
        settle()
    end
    local thumb = bar._sndControlArt.thumb
    wear('forever')
    local art = bar.nativeArt
    scroller:SetContentHeight(1000, nil, 200)
    assert(art.up:IsShown() and art.down:IsShown() and thumb.height == 162 * 0.2, 'the thumb is as long as the part on show')
    bar:SetValue(0)
    bar.scripts.OnValueChanged(bar, 0)
    assert(not art.up:IsEnabled() and art.down:IsEnabled(), 'nothing above to scroll to')
    art.down.scripts.OnEnter(art.down)
    art.down.scripts.OnMouseDown(art.down, 'LeftButton')
    assert(bar:GetValue() == 40 and art.down.art.atlas == 'minimal-scrollbar-arrow-bottom-down', 'a click scrolls')
    settle(1)
    assert(bar:GetValue() > 80, 'and holding it keeps going')
    art.down.scripts.OnMouseUp(art.down, 'LeftButton')
    local stopped = bar:GetValue()
    settle(1)
    assert(bar:GetValue() == stopped, 'until it is let go')
    scroller:SetContentHeight(1000, nil, 60)
    assert(not art.up:IsShown() and not art.down:IsShown() and thumb.height == 23, 'a short page has a thumb but no arrows')
    wear('frost')
    assert(not art.up:IsShown() and not art.track[1]:IsShown() and thumb.height == 32 and kit.BarRoom() == 14, "SND's bar is back")
    wear('forever', 'arrow')
    assert(not art.track[1]:IsShown() and kit.BarRoom() == 14, "and a client without the art keeps it")
    wear('forever')
    bar:SetValue(0)
    scroll.height = height
    list:Render()
    list.frame:Hide()
end)

step("Forever's progress bars are the game's, and go where the pane has room", function()
    local list, getAtlas = ns.List, C_Texture.GetAtlasInfo
    local layoutBefore, pageBefore, kindBefore = app:Get('windowLayout'), list.page, list.kind
    local function wear(theme, missing)
        assert(app:Set('theme', 'minimal'))
        C_Texture.GetAtlasInfo = function(name) return not (missing and name:find(missing)) and getAtlas(name) or nil end
        settle()
        assert(app:Set('theme', theme))
        settle()
    end
    local have, goals, ids = { [81] = 0, [82] = 990, [83] = 20 }, { [81] = 10, [82] = 1000, [83] = 20 }, {}
    local realCount = ns.Shopping.Count
    ns.Shopping.Count = function(itemID) return have[itemID] or realCount(itemID) end
    wear('forever')
    for item, need in pairs(goals) do
        local _, task = ns.AddTask('Farm ' .. item, assert(ns.Locator.Capture('zone')), { id = item, name = 'Thing ' .. item, count = need })
        ids[item] = task.id
    end
    list:Open()
    local function farming()
        if app:Get('windowLayout') == 'pages' then list:SetPage('farming') else list:SetKind('farming') end
        settle()
    end
    local function rows()
        local shown = {}
        for _, row in ipairs(list.rows) do if row:IsShown() and row.bar.stat then shown[#shown + 1] = row end end
        return shown
    end
    local function at(width)
        list.frame:SetWidth(width)
        list:Render()
        return list.bars.place
    end
    -- Where each way of arranging them starts, and where it's let go again.
    local SWITCHES = {
        here = { { 300, 900 }, [13] = { 378, 716, 702, 364 }, [20] = { 518, nil, nil, 497 } },
        pages = { { 520, 1200 }, [13] = { 594, 932, 918, 580 }, [20] = { 734, nil, nil, 713 } },
    }
    SWITCHES.filter, SWITCHES.tabs = SWITCHES.here, SWITCHES.here
    for _, layout in ipairs({ 'here', 'filter', 'tabs', 'pages' }) do
        for _, size in ipairs({ 13, 20 }) do
            assert(app:SetMany({ windowLayout = layout, fontSize = size }))
            settle()
            farming()
            local spec = SWITCHES[layout]
            local least, most, when = spec[1][1], spec[1][2], spec[size]
            local name, was = layout .. ' at ' .. size, at(least)
            assert(was == 'under', name)
            local function sweep(from, to, by, expected)
                for width = from, to, by do
                    local place = at(width)
                    if place ~= was then
                        assert(expected[width] == place, string.format('%s: %s at %d', name, place, width))
                        expected[width], was = nil, place
                    end
                    local shown, left, wide = rows(), nil, nil
                    assert(#shown >= 3)
                    for _, row in ipairs(shown) do
                        local rim = row.bar.stat.frame[1].anchors.TOPLEFT[2]
                        local across = row.bar.stat.fill.anchors.TOPLEFT[2]
                        left, wide = left or rim, wide or across
                        assert(rim == left and across == wide, name .. ': every bar starts at the same place')
                    end
                end
                assert(next(expected) == nil, name .. ': never switched')
            end
            sweep(least, most, 1, { [when[1]] = 'beside', [when[2] or 0] = when[2] and 'line' })
            sweep(most, least, -1, { [when[3] or 0] = when[3] and 'beside', [when[4]] = 'under' })
        end
    end

    assert(app:SetMany({ windowLayout = 'here', fontSize = 13 }))
    settle()
    farming()
    local function rowOf(item)
        for _, row in ipairs(rows()) do if row.taskID == ids[item] then return row end end
    end
    local none, some, all = rowOf(81).bar, rowOf(82).bar, rowOf(83).bar
    assert(none.count:GetText() == '0 / 10' and not none.stat.fill:IsShown(), 'nothing yet')
    assert(some.count:GetText() == '990 / 1000' and some.stat.fill.texCoord[2] == 0.99, 'cut off, not squashed')
    assert(all.count:GetText():find('checkmark%-minimal.* 20 / 20$') and all.stat.fill.tint[2] ~= some.stat.fill.tint[2], 'done')
    assert(not rowOf(81).count:IsShown(), 'the count is only said once')
    ns.TaskCard:Toggle(list.cardHost, ids[82])
    settle()
    local card = ns.TaskCard.frame
    assert(card.bar.count:GetText() == '990 / 1000' and not card.items:IsShown(), 'and on the card')
    ns.TaskCard:Close()
    settle()
    list:SetKind('all')
    settle()
    for _, row in ipairs(list.rows) do
        if row:IsShown() and row.taskID == ids[82] then
            assert(not (row.bar.stat and row.bar.stat.frame[1]:IsShown()) and row.count:IsShown(), 'All keeps its counts')
        end
    end

    list:SetKind('farming')
    for _, look in ipairs({ { 'frost' }, { 'forever', '^common%-stat%-bar' } }) do
        wear(look[1], look[2])
        list:Render()
        assert(list.bars == nil)
        for _, row in ipairs(list.rows) do
            if row:IsShown() and row.taskID == ids[82] then
                assert(row.bar.track:IsShown() and row.count:IsShown(), look[1] .. ' has its own flat bar')
                assert(not (row.bar.stat and row.bar.stat.frame[1]:IsShown()))
            end
        end
    end
    wear('forever')
    C_Texture.GetAtlasInfo, ns.Shopping.Count = getAtlas, realCount
    for _, id in pairs(ids) do assert(ns.Command('Remove', id)) end
    list:SetPage(pageBefore)
    list:SetKind(kindBefore)
    assert(app:Set('windowLayout', layoutBefore))
    settle()
    list.frame:Hide()
end)

step('narrow panes say what they cut off, and the popup grows with the text', function()
    local list, before = ns.List, app:Get('windowLayout')
    assert(app:Set('windowLayout', 'filter'))
    list:Open()
    settle()
    local here = list.frame.here
    local width = here.width
    here.measured = true
    for _, try in ipairs({
        { 1000, 'You are in Goldshire, Elwynn Forest' }, { 200, 'Goldshire, Elwynn Forest' }, { 100, 'Goldshire' },
    }) do
        here.width = try[1]
        list:SayWhere('Goldshire, Elwynn Forest')
        assert(here:GetText() == try[2], here:GetText())
    end
    here.width = 30
    list:SayWhere('Feralas')
    assert(here:GetText() == 'Feralas', here:GetText())
    here.width, here.measured = width, nil

    local place = assert(ns.Locator.ZonePlaceFor(1437))
    local _, task = ns.AddTask('Somewhere far', place)
    assert(app:Set('windowLayout', 'pages'))
    settle()
    local row
    for _, nav in ipairs(list.navRows) do if nav:IsShown() and nav.label:GetText() == place.label then row = nav end end
    local usual = row.label.width
    row.label.width, row.label.measured = 400, true
    local said
    GameTooltip = { SetOwner = function() end, SetText = function(_, text) said = text end, AddLine = function() end,
        Show = function() end, Hide = function() said = nil end }
    row.scripts.OnEnter(row)
    assert(not said, 'a name that fits needs no tooltip')
    row.scripts.OnLeave(row)
    row.label.width = 30
    row.scripts.OnEnter(row)
    assert(said == place.label, 'one that is cut off has its full name')
    row.scripts.OnLeave(row)
    GameTooltip = nil
    row.label.width, row.label.measured = usual, nil
    assert(ns.Command('Remove', task.id))
    assert(app:Set('windowLayout', before))
    list.frame:Hide()

    ns.Tracker.ShowHere()
    local popup = ns.Popup.frame
    for size, wide in pairs({ [13] = 320, [16] = 394, [20] = 440, [10] = 320 }) do
        assert(app:Set('fontSize', size))
        settle()
        assert(popup:GetWidth() == wide, size .. ': ' .. popup:GetWidth())
    end
    assert(app:Set('fontSize', 13))
    settle()
    popup:Hide()
end)

step('the quick-add box gets taller with larger text, open or not', function()
    local quick = ns.QuickAdd
    for _, size in ipairs({ 20, 10, 16, 13 }) do
        quick:Open(nil)
        assert(app:Set('fontSize', size))
        settle()
        local frame = quick.frame
        local height = frame:GetHeight()
        if size > 13 then
            assert(height >= 116 + (size - 13), size .. ': ' .. height)
        else
            assert(height == 116, size .. ': ' .. height)
        end
        frame:Hide()
        quick:Open(nil)
        assert(frame:GetHeight() == height, 'the same when it opens at that size')
        frame:Hide()
    end
end)

step("Settings wears Forever's frame and tabs, and gives them back", function()
    local f = openSettings('look')
    f:SetSize(600, 500)
    settle()
    local tab = ns.options.tabs.tabs[1]
    assert(f.native.topLeft:IsShown() and f.strip:GetText() == 'Settings' and not f.title:IsShown(), 'the frame and its strip')
    assert(tab.tabArt[1]:IsShown() and not tab.line:IsShown(), "the game's tabs")
    local slider, _, skin = setting('Text size').field.slider, setting('Skin')
    assert(slider.track.nativeRail[1]:IsShown() and not slider.track.rail:IsShown(), "the game's sliders")
    assert(skin.nativeArt:IsShown() and skin.backdrop == nil, "the game's dark buttons")
    assert(app:Set('theme', 'frost'))
    settle()
    assert(not f.native.topLeft:IsShown() and f.title:IsShown() and not tab.tabArt[1]:IsShown() and tab.line:IsShown())
    assert(not slider.track.nativeRail[1]:IsShown() and slider.track.rail:IsShown())
    assert(not skin.nativeArt:IsShown() and skin.backdrop ~= nil)
    ns.options:Close()
    assert(app:Set('theme', 'forever'))
    settle()
end)

step('the task menu is filled inside its border, not past it', function()
    -- Runs the menu's acquired callbacks against a stand-in popup and
    -- collects the textures they attach.
    local function openFills()
        local row = ns.List.rows[1]
        assert(row, 'a task row')
        rightClick(row)
        local fills, host = {}, CreateFrame('Frame')
        local menu = { AttachTexture = function()
            local texture = host:CreateTexture()
            fills[#fills + 1] = texture
            return texture
        end }
        for _, acquired in ipairs(lastMenu.acquired) do acquired(menu) end
        return fills
    end
    assert(app:Set('theme', 'forever'))
    settle()
    local fills = openFills()
    assert(#fills == 1, 'one fill')
    local fill, inset = fills[1], ns.Kit.MENU_FILL_INSET
    assert(fill.color[4] == 1, 'opaque')
    assert(fill.layer == 'BACKGROUND', 'under the border and rows')
    assert(not fill.fills, 'not stretched over the frame, which includes the shadow')
    assert(fill.anchors.TOPLEFT[2] == inset.left and fill.anchors.TOPLEFT[3] == -inset.top)
    assert(fill.anchors.BOTTOMRIGHT[2] == -inset.right and fill.anchors.BOTTOMRIGHT[3] == inset.bottom)
    assert(app:Set('theme', 'minimal'))
    settle()
    assert(#openFills() == 0, 'Minimal keeps the native menu')
    assert(app:Set('theme', 'forever'))
    settle()
end)

step('Veil and Wayfarer: see-through skins that draw like Minimal', function()
    local list = ns.List
    list:Open()
    settle()
    local f = list.frame
    for _, id in ipairs({ 'veil', 'wayfarer' }) do
        assert(app:Set('theme', id))
        settle()
        local theme = ns.THEMES[id]
        local r, g, b, a = f:GetBackdropColor()
        assert(a == theme.colors.surface[4] and a < 1, id .. ': the window is see-through')
        assert(f.add.theme == 'minimal', id .. ': buttons draw like Minimal')
        local add = f.add
        local accent = theme.colors.accent
        -- (The stub's SetText fires no OnTextChanged, nor SetEnabled OnEnable.)
        local function typed(text)
            f.input:SetText(text)
            list:UpdateForm()
            add:GetScript(add:IsEnabled() and 'OnEnable' or 'OnDisable')(add)
        end
        -- Nothing typed: disabled, a faint fill and readable accent text.
        typed('')
        assert(not add:IsEnabled() and add.fill:GetAlpha() == add.style.disabled.fill, 'faint fill when disabled')
        assert(add.label.textColor[1] == accent[1] and add.content:GetAlpha() == add.style.disabled.content, 'accent text when disabled')
        -- Something typed: the solid fill, dark text without the black shadow.
        typed('Water the plants')
        assert(add:IsEnabled(), 'typing enables Add')
        assert(add.style.fill == 'accent' and add.fill:IsShown() and add.fill:GetAlpha() == add.style.rest, 'filled Add')
        assert(add.label.textColor[1] < 0.2, 'dark text on the accent')
        assert(add.label.shadow[4] == 0, 'no black shadow under the dark text')
        typed('')
        -- Other buttons stay outlined. Disabled, the box fades but the text stays legible.
        local dismiss = popup().dismiss
        assert(dismiss.style.backdrop == 'thin', 'only Add is filled, not Dismiss')
        dismiss:SetEnabled(false)
        dismiss:GetScript('OnDisable')(dismiss)
        assert(dismiss:GetAlpha() == 1 and dismiss.content:GetAlpha() == 0.85, 'legible when disabled')
        assert(dismiss.label.textColor[1] == theme.colors.muted[1], 'muted text when disabled')
        assert(select(4, dismiss:GetBackdropBorderColor()) < theme.colors.border[4], 'its box fades')
        dismiss:SetEnabled(true)
        dismiss:GetScript('OnEnable')(dismiss)
        -- The switch stays opaque: its knob is the surface's color at full alpha.
        local knob = f.keep.knobOn.tint
        local surface = theme.colors.surface
        assert(knob[4] == 1 and math.abs(knob[1] - surface[1]) < 1e-9, id .. ': opaque knob')
        -- The off track's border is drawn as it looks over the surface.
        local edge = f.keep.offParts[1].tint
        local border = theme.colors.border
        local want = border[1] * border[4] + surface[1] * (1 - border[4])
        assert(edge[4] == 1 and math.abs(edge[1] - want) < 1e-9, id .. ': border flattened')
        -- A tinted line keeps the skin's faint border: its tint times the border's alpha.
        local line = f:CreateTexture(nil, 'ARTWORK')
        ns.Kit.Tint(line, 'border', 0.6)
        assert(math.abs(line:GetAlpha() - 0.6 * border[4]) < 1e-9, id .. ': faint tinted line')
    end
    assert(app:Set('theme', 'forever'))
    settle()
    assert(f.add.theme == 'forever')
    assert(not (f.add.fill and f.add.fill:IsShown()), 'the fill goes with the skin')
    assert(f.add.label.shadow[4] == 1, 'and the shadow comes back')
    -- The Skin list: Forever first, then A-Z.
    local labels = {}
    for _, choice in ipairs(ns.SkinChoices()) do labels[#labels + 1] = choice.label end
    assert(table.concat(labels, ',') == 'Forever,Frost,Minimal,Mist,Sea glass,Veil,Wayfarer',
        table.concat(labels, ','))
    f:Hide()
end)

step('Frost, Mist and Sea glass: drawn frost', function()
    local list = ns.List
    list:Open()
    settle()
    local f = list.frame
    local frost = f.frost
    assert(not frost.grain:IsShown() and not frost.sheen:IsShown(), 'not in WoW Forever')
    assert(app:Set('theme', 'frost'))
    settle()
    assert(frost.grain:IsShown() and frost.grain.tint[4] == ns.FROST.frost.grain, 'grain')
    assert(frost.sheen:IsShown() and frost.sheen.texture:find('Glint') and frost.sheen.tint[4] == 0.16, 'a glint from the corner')
    assert(frost.top:IsShown() and frost.top.tint[4] == 0.28 and frost.bottom.tint[1] == 0 and frost.bottom.tint[4] == 0.45, 'bevelled')
    assert(select(4, f:GetBackdropColor()) == ns.THEMES.frost.colors.surface[4] and f.add.theme == 'minimal')
    assert(app:Set('theme', 'mist'))
    settle()
    assert(frost.grain:IsShown() and frost.grain.tint[4] == ns.FROST.mist.grain, 'Mist: grain')
    assert(frost.top:IsShown() and not frost.left:IsShown() and not frost.bottom:IsShown(), 'Mist: a lit top edge only')
    assert(frost.sheen.gradient[3].a == 0.10 and frost.sheen.gradient[2].a == 0, 'Mist: a sheen down from the top')
    assert(app:Set('theme', 'seaglass'))
    settle()
    assert(frost.sheen.texture:find('Glint') and frost.left:IsShown() and f.add.theme == 'minimal', 'Sea glass')
    -- Its light panel gets stronger disabled text than the other flat skins.
    local probe = ns.Kit.Button(f, { label = 'Clear', variant = 'destructive' })
    probe:SetEnabled(false)
    probe.scripts.OnDisable(probe)
    assert(probe.content:GetAlpha() == 0.95, 'Sea glass: stronger disabled text')
    probe:Hide()
    assert(app:Set('theme', 'veil'))
    settle()
    assert(not frost.grain:IsShown() and not frost.sheen:IsShown() and not frost.top:IsShown(), 'plain Veil')
    assert(app:Set('theme', 'forever'))
    settle()
    f:Hide()
end)

step('a saved Trail skin, which is gone, becomes Forever', function()
    assert(app:Set('theme', 'trail'))
    settle()
    assert(app:Get('theme') == 'forever')
end)

step('Escape leaves the list and the popup open unless their settings say so', function()
    -- As the game does: Escape closes what's listed and shown, or else opens the game menu.
    local function escape()
        local closed = false
        for _, name in ipairs(UISpecialFrames) do
            local frame = _G[name]
            if frame and frame:IsShown() then
                frame:Hide()
                closed = true
            end
        end
        settle()
        return closed
    end
    local list, popup = ns.List, ns.Popup
    assert(app:Get('listEscapeCloses') == false and app:Get('popupEscapeCloses') == false, 'off by default')
    local _, task = ns.AddTask('Escape test', assert(ns.Locator.Capture('zone')))
    local id = task.id
    list:Open()
    ns.Tracker.ShowHere()
    settle()
    assert(list.frame:IsShown() and popup.frame:IsShown())
    assert(not escape(), 'nothing of ours takes Escape, so it opens the game menu')
    assert(list.frame:IsShown() and popup.frame:IsShown(), 'both stay open')

    ns.TaskCard:Toggle(popup.cardHost, id)
    settle()
    assert(ns.TaskCard.id == id and escape(), 'Escape closes a card')
    assert(not ns.TaskCard.id and popup.frame:IsShown(), 'but not the popup it came from')

    popup:SetAdding(true)
    press(popup.frame.input, 'ESCAPE')
    assert(not popup.frame.input:IsShown() and popup.frame:IsShown(), 'Escape in the box only puts the box away')

    assert(app:Set('popupEscapeCloses', true))
    settle()
    assert(escape() and not popup.frame:IsShown() and list.frame:IsShown(), 'each has its own setting')
    assert(app:Set('popupEscapeCloses', false))
    assert(app:Set('listEscapeCloses', true))
    ns.Tracker.ShowHere()
    settle()
    assert(escape() and not list.frame:IsShown() and popup.frame:IsShown())
    assert(app:Set('listEscapeCloses', false))
    settle()

    popup.frame.dismiss.scripts.OnClick(popup.frame.dismiss)
    assert(not popup.frame:IsShown(), 'Dismiss still closes it')
    ns.Tracker.ShowHere()
    settle()
    popup.frame.close.scripts.OnClick(popup.frame.close)
    assert(not popup.frame:IsShown(), 'and so does its X')
    assert(ns.Command('Remove', id))
    settle()
end)

local function shownPins(set)
    local result = {}
    for index = 1, set.count do
        local pin = set.pins[index]
        if pin:IsShown() then result[pin.data.key] = pin end
    end
    return result
end

step('the world map marks where tasks are', function()
    moveTo(1437, '', 0.5, 0.5) -- the Wetlands, out of the way
    zone()
    local goldshire = { kind = 'subzone', mapID = 1429, zone = 'Elwynn Forest', subzone = 'Goldshire', label = 'Goldshire, Elwynn Forest' }
    assert(ns.AddTask('Map: a drink at the inn', goldshire))
    assert(ns.AddTask('Map: by the river', { kind = 'spot', mapID = 1429, zone = 'Elwynn Forest', x = 0.8, y = 0.2, radius = 40, label = 'Elwynn Forest (80.0, 20.0)' }))
    assert(ns.AddTask('Map: the Wetlands', { kind = 'zone', mapID = 1437, zone = 'Wetlands', label = 'Wetlands' }))
    settle()

    showMap(1429)
    local world = ns.MapPins._world
    local pins = shownPins(world)
    local sub, spot = pins['subzone:Goldshire'], pins['spot:0.8000:0.2000']
    assert(sub and sub.data.x >= 0.38 and sub.data.x <= 0.46 and sub.data.y >= 0.60 and sub.data.y <= 0.70,
        'Goldshire marked inside Goldshire')
    assert(spot, 'the spot is marked')
    assert(sub.icon.texture:find('Media\\MapPin', 1, true), 'the marker')
    -- Hover: the quest markers' glow. Pressed: it dips, and comes back.
    assert(sub.glow and sub.glow.atlas == 'UI-QuestPoi-OuterGlow' and not sub.glow:IsShown())
    sub.scripts.OnEnter(sub)
    assert(sub.glow:IsShown())
    sub.scripts.OnMouseDown(sub, 'LeftButton')
    assert(sub.pressed and sub.icon.tint[1] < 1)
    sub.scripts.OnMouseUp(sub, 'LeftButton')
    assert(not sub.pressed and sub.icon.tint[1] == 1)
    sub.scripts.OnLeave(sub)
    assert(not sub.glow:IsShown())
    -- The canvas is zoomed 2x: the pin is scaled back to its size, and placed
    -- in its own units.
    assert(spot.scale == 0.5 and spot.points[1] == 'CENTER' and spot.points[2] == WorldMapFrame.canvas)
    assert(math.abs(spot.points[4] - 0.8 * 1000 / 0.5) < 1e-6 and math.abs(spot.points[5] + 0.2 * 700 / 0.5) < 1e-6)
    assert(pins['zone:1453'], 'Stormwind City (inside Elwynn) has tasks too')

    showMap(13)
    pins = shownPins(world)
    assert(pins['zone:1429'] and math.abs(pins['zone:1429'].data.x - 0.45) < 1e-9, 'Elwynn on the continent')
    assert(pins['zone:1437'] and pins['zone:1453'], 'the Wetlands and Stormwind too')
    assert(not pins['subzone:Goldshire'], 'subzones only on their zone')

    assert(app:Set('mapIcons', false))
    settle()
    showMap(13)
    assert(next(shownPins(world)) == nil, 'off in settings')
    assert(app:Set('mapIcons', true))
    settle()
    WorldMapFrame:Hide()
end)

step('Alt-click the world map to add a task there', function()
    showMap(1429)
    assert(not clickMap(0.42, 0.65), 'a plain click is the game\'s')
    altDown = true
    assert(clickMap(0.42, 0.65), 'Alt-click is ours')
    local quick = ns.QuickAdd
    assert(quick:IsOpen() and quick.place.kind == 'subzone' and quick.place.subzone == 'Goldshire', 'Goldshire, explored')
    assert(quick.frame.where:GetText() == 'Goldshire, Elwynn Forest')
    assert(not quick.frame.add:IsEnabled(), 'Add waits for text')
    quick.frame.input:SetText('Map: ask the innkeeper')
    quick:Submit()
    assert(not quick:IsOpen(), 'closes after adding')
    local added = ns.tasks:All()[#ns.tasks:All()]
    assert(added.text == 'Map: ask the innkeeper' and added.place.subzone == 'Goldshire')

    assert(clickMap(0.8, 0.3))
    assert(quick.place.kind == 'spot' and quick.place.mapID == 1429 and quick.place.label == 'Elwynn Forest (80.0, 30.0)',
        'no named area there: a spot')
    quick.frame:Hide()

    showMap(13)
    assert(clickMap(0.45, 0.75))
    assert(quick.place.kind == 'zone' and quick.place.mapID == 1429, 'on a continent: the zone')
    quick.frame:Hide()
    local said = #chat
    assert(clickMap(0.05, 0.05))
    assert(not quick:IsOpen() and #chat == said + 1 and chat[#chat]:find('inside a zone', 1, true))

    assert(app:Set('mapClickAdd', false))
    settle()
    assert(not clickMap(0.45, 0.75), 'off in settings')
    assert(app:Set('mapClickAdd', true))
    settle()
    altDown = false
    W.event('MODIFIER_STATE_CHANGED', 'LALT', 0)
    WorldMapFrame:Hide()
end)

step('the minimap shows the zone\'s tasks, and Alt-click adds one there', function()
    moveTo(1429, 'Goldshire', 0.42, 0.62)
    zone()
    local mini = ns.MapPins._minimap
    settle()
    local pins = shownPins(mini)
    local sub = pins['subzone:Goldshire']
    assert(sub, 'Goldshire is near')
    assert(not pins['spot:0.8000:0.2000'], 'the far spot is off the minimap')
    -- 70 units across 100 yards; north is up.
    local perYard = 70 / 100
    assert(math.abs(sub.points[4] - (sub.data.x - 0.42) * 1000 * perYard) < 1e-6)
    assert(math.abs(sub.points[5] + (sub.data.y - 0.62) * 1000 * perYard) < 1e-6)

    local overlay = _G.WanderlistMinimapClicks
    assert(overlay and not overlay.mouseEnabled, 'plain clicks still ping')
    -- Only while the cursor is over the minimap.
    local hovering = false
    Minimap.IsMouseOver = function() return hovering end
    Minimap:SetFrameStrata('LOW')
    altDown = true
    W.event('MODIFIER_STATE_CHANGED', 'LALT', 1)
    assert(not overlay.mouseEnabled, 'Alt elsewhere: the minimap is left alone')
    -- Alt checked while over the minimap, without the game's modifier event.
    hovering = true
    settle(0.1)
    assert(overlay.mouseEnabled, 'Alt down: Wanderlist takes the click')
    assert(overlay:GetFrameStrata() == 'MEDIUM', 'over a minimap addon\'s frames while Alt is down')
    altDown = false
    settle(0.1)
    assert(not overlay.mouseEnabled and overlay:GetFrameStrata() == 'LOW', 'back under them after')
    altDown = true
    W.event('MODIFIER_STATE_CHANGED', 'LALT', 1)
    assert(overlay.mouseEnabled)
    -- Alt let go without the game saying so: pointing at it lets go too.
    altDown = false
    overlay.scripts.OnEnter(overlay)
    assert(not overlay.mouseEnabled)
    altDown = true
    W.event('MODIFIER_STATE_CHANGED', 'LALT', 1)
    cursor[1], cursor[2] = 1000 + 35, 500 -- 50 yards east
    overlay.scripts.OnClick(overlay, 'LeftButton')
    local quick = ns.QuickAdd
    assert(quick:IsOpen() and quick.place.kind == 'spot', 'east of Goldshire: a spot')
    assert(quick.place.label == 'Elwynn Forest (47.0, 62.0)', quick.place.label)
    quick.frame:Hide()
    -- A round minimap's corner isn't on it; a square one's is (GetMinimapShape).
    cursor[1], cursor[2] = 1000 + 56, 500 + 56 -- 80 yards east and north
    overlay.scripts.OnClick(overlay, 'LeftButton')
    assert(not quick:IsOpen(), 'off the round minimap')
    GetMinimapShape = function() return 'SQUARE' end
    overlay.scripts.OnClick(overlay, 'LeftButton')
    assert(quick:IsOpen() and quick.place.kind == 'spot', 'a square minimap\'s corner')
    quick.frame:Hide()
    GetMinimapShape = nil
    -- Something over the click layer even so: the minimap's own click adds it.
    overlay:EnableMouse(false)
    cursor[1], cursor[2] = 1000 + 35, 500
    Minimap.scripts.OnMouseUp(Minimap, 'LeftButton')
    assert(quick:IsOpen(), 'the minimap\'s Alt-click adds a task too')
    quick.frame:Hide()
    assert(ns.MapPins.MinimapReport().missed, 'and /wl mapdebug can say so')
    local said = {}
    local notify = ns.Notify
    ns.Notify = function(text) said[#said + 1] = text end
    for key, fn in pairs(SlashCmdList) do
        if type(key) == 'string' and key:find('WANDERLIST') then fn('mapdebug') end
    end
    ns.Notify = notify
    assert(table.concat(said, '\n'):find('Minimap: shape ROUND'), table.concat(said, '\n'))
    altDown = false
    W.event('MODIFIER_STATE_CHANGED', 'LALT', 0)
    assert(not overlay.mouseEnabled)
    hovering = false
    Minimap.IsMouseOver = nil
    cursor[1], cursor[2] = 1000, 600

    assert(app:Set('minimapIcons', false))
    settle()
    assert(next(shownPins(mini)) == nil, 'off in settings')
    assert(app:Set('minimapIcons', true))
    settle()
end)

step('quests: pick them from the log, and they follow the quest', function()
    local Quests = ns.Quests
    ns.QuestPicker:Open()
    local picker = ns.QuestPicker
    assert(picker.frame:IsShown() and #picker.entries == 3)
    for _, entry in ipairs(picker.entries) do
        assert(entry.picked, 'all ticked to start')
        if entry.questID == 300 then entry.picked = false end
    end
    picker:UpdateForm()
    assert(picker.frame.add.label:GetText() == 'Add 2')
    picker:Submit()
    assert(not picker.frame:IsShown())
    local mine = questTask(62)
    assert(mine and mine.text == 'The Fargodeep Mine' and mine.owner == 'Tester-Realm')
    assert(mine.place and mine.place.kind == 'zone' and mine.place.mapID == 1429, 'in its zone')
    assert(questTask(88) and not questTask(300))
    picker:Open()
    for _, entry in ipairs(picker.entries) do
        if entry.questID == 62 then assert(entry.onList and not entry.picked, 'already on the list') end
    end
    picker.frame:Hide()

    -- The quest log's right-click menu.
    local function menuFor(questID)
        local root = { buttons = {} }
        function root:CreateDivider() end
        function root:CreateButton(label, onClick)
            local button = { label = label, onClick = onClick, enabled = true }
            function button:SetEnabled(value) self.enabled = value end
            self.buttons[#self.buttons + 1] = button
            return button
        end
        menuModifiers.MENU_QUEST_MAP_LOG_TITLE({ questID = questID }, root)
        return root.buttons[1]
    end
    local item = menuFor(300)
    assert(item.label == 'Add to Wanderlist' and item.enabled)
    item.onClick()
    assert(questTask(300) and questTask(300).place.mapID == 1437, 'Daily Grind, in the Wetlands')
    item = menuFor(300)
    assert(item.label == 'On your Wanderlist' and not item.enabled)

    -- The button on a quest's page.
    local button = _G.WanderlistQuestDetailsButton
    QuestMapFrame_ShowQuestDetails(62)
    assert(button:GetText() == 'On Wanderlist' and not button:IsEnabled())

    -- On the list, a quest's task has the quest icon; clicking it opens the
    -- quest log at that quest.
    ns.List:Open()
    settle()
    local function rowFor(id)
        for _, row in ipairs(ns.List.rows) do
            if row:IsShown() and row.taskID == id then return row end
        end
    end
    local row = rowFor(mine.id)
    assert(row and row.quest == 62 and row.text:GetText():find('|A:questnormal:', 1, true), 'quest icon')
    point(row, true)
    assert(row.band.alpha > 0, 'lit on hover')
    point(row, false)
    assert(row.band.alpha == 0)
    QuestMapFrame.DetailsFrame.questID = nil
    row.scripts.OnClick(row, 'LeftButton')
    row = rowFor(mine.id)
    assert(row.open and questLogOpened == nil, 'a click opens the task')
    clickCard('Show in quest log')
    assert(questLogOpened == 62 and QuestMapFrame.DetailsFrame.questID == 62, 'opened at the quest')
    local added, plain = ns.AddTask('Not a quest', false)
    assert(added and plain and plain.id, tostring(plain))
    settle()
    local plainRow = rowFor(plain.id)
    assert(not plainRow.text:GetText():find('|A:', 1, true), 'plain tasks stay plain')
    -- In combat it waits; a quest no longer in the log says so.
    questLogOpened = nil
    combat = true
    local said = #chat
    assert(not ns.Quests.Show(62) and questLogOpened == nil and chat[#chat]:find('after combat', 1, true))
    combat = false
    assert(not ns.Quests.Show(9999) and chat[#chat]:find("isn't in your quest log", 1, true) and #chat == said + 2)
    ns.Command('Remove', plain.id)
    ns.List.frame:Hide()

    -- Objectives done: the task moves to the turn-in, if the map shows it.
    questComplete[62], questPOIs[62] = true, { mapID = 1429, x = 0.41, y = 0.66 }
    questComplete[88] = true
    W.event('QUEST_LOG_UPDATE')
    settle(0.7)
    mine = questTask(62)
    assert(mine.questTurnIn and mine.place.kind == 'spot' and mine.place.label == 'Turn in, Elwynn Forest (41.0, 66.0)',
        mine.place.label)
    local princess = questTask(88)
    assert(not princess.questTurnIn and princess.place.kind == 'zone', 'no turn-in on the map yet: stays in its zone')
    -- The marker shows up a moment later.
    questPOIs[88] = { mapID = 1429, x = 0.5, y = 0.5 }
    W.event('QUEST_POI_UPDATE')
    settle(0.7)
    princess = questTask(88)
    assert(princess.questTurnIn and princess.place.kind == 'spot', 'then it moves')

    -- Turned in: ticked. Abandoned: deleted.
    dropQuest(62)
    W.event('QUEST_TURNED_IN', 62, 100, 0)
    W.event('QUEST_REMOVED', 62, false)
    dropQuest(300)
    W.event('QUEST_REMOVED', 300, false)
    settle(0.7)
    assert(questTask(62) and questTask(62).done, 'turned in')
    assert(questTask(300) == nil, 'abandoned')
end)

step('quests: added as you accept them, when that is on', function()
    local Quests = ns.Quests
    assert(app:Get('questAutoAdd') == false, 'off by default')
    table.insert(questLog, 2, { title = 'A Threat Within', questID = 400 })
    W.event('QUEST_ACCEPTED', 400)
    settle()
    assert(not questTask(400))
    assert(app:Set('questAutoAdd', true))
    table.insert(questLog, 2, { title = 'Wolves Across the Border', questID = 401 })
    W.event('QUEST_ACCEPTED', 401)
    settle()
    local task = questTask(401)
    assert(task and task.text == 'Wolves Across the Border' and task.place.mapID == 1429)
    assert(app:Set('questAutoAdd', false))

    -- Catching up after time away: turned in, or gone from the log.
    assert(ns.Command('Add', 'Old: done', { owner = 'Tester-Realm', quest = 500 }))
    assert(ns.Command('Add', 'Old: dropped', { owner = 'Tester-Realm', quest = 501 }))
    questFlagged[500] = true
    Quests.Reconcile()
    assert(questTask(500).done and questTask(501) == nil)
end)

step('quest turn-ins get a badge beside the game\'s icon, not a marker', function()
    -- The Princess's turn-in, at (50, 50) in Elwynn (from the quests step).
    showMap(1429)
    local pins = shownPins(ns.MapPins._world)
    local badge = pins['quest:0.5000:0.5000']
    assert(badge and badge.data.kind == 'quest', 'a badge')
    assert(badge.width == 12 and badge.mouseEnabled == false and badge.offset == 9, 'small, and lets the mouse through')
    assert(math.abs(badge.points[4] - (0.5 * 1000 / 0.5 + 9)) < 1e-6, 'up and right of the icon')
    local marker = pins['subzone:Goldshire']
    assert(marker.width == 28 and marker.mouseEnabled == true and marker.offset == 0)
    WorldMapFrame:Hide()
end)

step('clicking a map marker opens the list at its zone', function()
    local list = ns.List
    list:Build():Hide()
    assert(app:Set('collapsedZones', 'Elwynn Forest'))
    settle()
    showMap(1429)
    local marker = shownPins(ns.MapPins._world)['subzone:Goldshire']
    marker.scripts.OnClick(marker, 'LeftButton')
    assert(list.frame:IsShown(), 'the list opens')
    assert(not ns.Groups.ParseCollapsed(app:Get('collapsedZones'))['Elwynn Forest'], 'its section opens')
    local header = list.headerByKey['Elwynn Forest']
    assert(header and header.light.alpha == 1, 'and lights up')
    settle(1.5)
    assert(header.light.alpha == 0, 'for a moment')
    list.frame:Hide()
    WorldMapFrame:Hide()
end)

step("OpenMap's stitched map: every zone in view, over its art", function()
    local MapPins = ns.MapPins
    assert(ns.AddTask('Map: Wetlands spot', { kind = 'spot', mapID = 1437, zone = 'Wetlands', x = 0.5, y = 0.5, radius = 40, label = 'Wetlands (50.0, 50.0)' }))
    settle()
    om.stitched = true
    showMap(1429)
    local pins = shownPins(MapPins._world)
    assert(pins['1429:subzone:Goldshire'] and pins['zone:1453'], 'the zone underneath, as usual')
    local wet = pins['1437:spot:0.5000:0.5000']
    assert(wet and math.abs(wet.data.x - 1.5) < 1e-9 and math.abs(wet.data.y - 0.5) < 1e-9,
        'the Wetlands next door, placed by OpenMap')
    assert(wet.level == 3001, 'over the art')
    -- Zoomed out: zones at their middles on OpenMap's art.
    showMap(13)
    pins = shownPins(MapPins._world)
    assert(pins['zone:1437'] and math.abs(pins['zone:1437'].data.x - 0.55) < 1e-9 and math.abs(pins['zone:1437'].data.y - 0.75) < 1e-9)

    -- Icons follow OpenMap's view, not the map underneath (which trails it).
    -- The view is a quarter of Elwynn's width (container 500 / scale 2 on a
    -- 1000 wide canvas), on the Wetlands: theirs, in detail; Elwynn's, not.
    om.view = { 0.55, 0.75 }
    showMap(1429)
    pins = shownPins(MapPins._world)
    assert(pins['1437:spot:0.5000:0.5000'] and not pins['1429:subzone:Goldshire'], 'the zone in view, before the map catches up')
    -- Panning back to Elwynn: picked again as the view moves.
    om.view = { 0.45, 0.75 }
    om.callbacks.OpenMap_ViewChanged(0.45, 0.75, 4)
    pins = shownPins(MapPins._world)
    assert(pins['1429:subzone:Goldshire'] and not pins['1437:spot:0.5000:0.5000'], 'redone when the view moves')
    -- Zoomed far out over the continent: one icon per zone.
    WorldMapFrame.ScrollContainer:SetSize(2000, 1400)
    om.view = { 0.5, 0.75 }
    showMap(13)
    pins = shownPins(MapPins._world)
    assert(pins['zone:1437'] and pins['zone:1429'] and not pins['1437:spot:0.5000:0.5000'], 'small in the view: one icon')
    -- Zoomed in over the continent, before the map underneath is a zone: detail.
    WorldMapFrame.ScrollContainer:SetSize(100, 70)
    om.callbacks.OpenMap_ViewChanged(0.5, 0.75, 20)
    pins = shownPins(MapPins._world)
    local spotPin = pins['1437:spot:0.5000:0.5000']
    assert(spotPin, 'big in the view: its spots')
    -- (Earlier steps left Wetlands tasks without a point: they're at its middle.)
    local function idsOf(pin)
        local set = {}
        for _, id in ipairs(pin and pin.data.ids or {}) do set[id] = true end
        return set
    end
    for id in pairs(idsOf(spotPin)) do assert(not idsOf(pins['zone:1437'])[id], 'a task shows once') end
    -- A task for the whole zone has no point of its own: it keeps the icon
    -- at the zone's middle in detail too, instead of vanishing.
    local added, whole = ns.AddTask('Map: anywhere in the Wetlands', { kind = 'zone', mapID = 1437, zone = 'Wetlands', label = 'Wetlands' })
    assert(added and whole.place.kind == 'zone')
    settle()
    om.callbacks.OpenMap_ViewChanged(0.5, 0.75, 20)
    pins = shownPins(MapPins._world)
    assert(idsOf(pins['zone:1437'])[whole.id] and pins['1437:spot:0.5000:0.5000'], 'whole-zone task stays at the middle')
    -- So does one that also has a spot there: it's marked at both.
    assert(ns.Command('AddPlace', whole.id, { kind = 'spot', mapID = 1437, zone = 'Wetlands', x = 0.5, y = 0.5, radius = 40, label = 'Wetlands (50.0, 50.0)' }))
    settle()
    om.callbacks.OpenMap_ViewChanged(0.5, 0.75, 20)
    pins = shownPins(MapPins._world)
    assert(idsOf(pins['zone:1437'])[whole.id] and idsOf(pins['1437:spot:0.5000:0.5000'])[whole.id], 'marked at both')
    local said = #chat
    for key, fn in pairs(SlashCmdList) do
        if type(key) == 'string' and key:find('WANDERLIST') then fn('mapdebug') end
    end
    assert(#chat > said + 3, 'mapdebug reports')
    assert(ns.Command('Remove', whole.id))
    settle()
    WorldMapFrame.ScrollContainer:SetSize(500, 350)
    om.view = nil

    -- Alt-click asks OpenMap what's under the cursor.
    local quick = ns.QuickAdd
    showMap(1429)
    om.cursor = { 0.55, 0.75 }
    altDown = true
    assert(clickMap(0.5, 0.5))
    assert(quick:IsOpen() and quick.place.mapID == 1437 and quick.place.kind == 'spot', 'a spot in the Wetlands')
    quick.frame:Hide()
    showMap(13)
    assert(clickMap(0.5, 0.5))
    assert(quick:IsOpen() and quick.place.kind == 'zone' and quick.place.mapID == 1437, 'zoomed out: the zone')
    quick.frame:Hide()
    om.cursor = nil
    local said = #chat
    assert(clickMap(0.5, 0.5) and not quick:IsOpen() and #chat == said + 1, 'off the map: says so')
    altDown = false

    -- Back to the game's own map.
    om.stitched = false
    om.callbacks.OpenMap_StitchedChanged(true)
    showMap(1429)
    assert(not shownPins(MapPins._world)['1437:spot:0.5000:0.5000'])
    WorldMapFrame:Hide()
end)

step('task rows line the box up with the first line of text', function()
    ns.List:Open()
    settle()
    local row = ns.List.rows[1]
    -- The letters, the box and the arrow share a middle.
    local _, size = row.text:GetFont()
    local letters = -row.text.anchors.TOPLEFT[3] + size / 2
    local box = -row.check.anchors.TOPLEFT[3] + row.check:GetHeight() / 2
    assert(math.abs(letters - box) < 0.01 and -row.arrow.anchors.CENTER[5] == box, letters .. ' ' .. box)
    ns.List.frame:Hide()
end)

step('select several tasks and change them together', function()
    local list = ns.List
    assert(app:Set('collapsedZones', ''))
    list:Open()
    settle()
    local f = list.frame
    assert(not f.actions:IsShown() and not f.selAll:IsShown() and f.select.label:GetText() == 'Select')
    -- Select starts with nothing picked, and turns into Cancel. Select all
    -- picks every task shown; again, none.
    local function click(button) button.scripts.OnClick(button, 'LeftButton') end
    local above = f.toolbar.anchors.TOPLEFT[2]
    click(f.select)
    assert(list.selecting and #list:SelectedIDs() == 0 and f.actions:IsShown() and f.select.label:GetText() == 'Cancel')
    assert(f.selAll:IsShown() and not f.selAll:GetChecked() and f.selAll.label:GetText() == 'Select all')
    -- What to do with them is where the filters were, right above the tasks.
    assert(not f.filters:IsShown() and f.toolbar.anchors.TOPLEFT[2] == f.actions and above == f.filters)
    -- It fits the window: one line, or two rows of two.
    local normal = app:Get('listWidth')
    for _, width in ipairs({ 300, 380, 600 }) do
        assert(app:Set('listWidth', width))
        settle()
        list:Render()
        local room, right, bottom = width - ns.Kit.PAD * 2, {}, 0
        for _, button in ipairs(f.actionButtons) do
            local _, x, y = button:GetPoint(1)
            local before = right[y]
            assert(x >= 0 and x + button:GetWidth() <= room + 0.5, width .. ' wide: ' .. button.label:GetText())
            assert(not before or x > before, 'no two touch')
            right[y] = x + button:GetWidth()
            bottom = math.max(bottom, button:GetHeight() - y)
        end
        local under = f.actions:GetHeight() - bottom
        assert(under >= 0 and under <= 4, "the bar is as tall as its buttons, or as the tabs it takes the place of")
    end
    assert(app:Set('listWidth', normal))
    settle()
    f.selAll:SetChecked(true)
    click(f.selAll)
    assert(list.selecting and #list:SelectedIDs() == #list.order and #list.order > 0, 'all of them')
    assert(f.actions:IsShown() and f.selAll:GetChecked() and f.selAll.label:GetText() == #list.order .. ' selected')
    click(f.selAll)
    assert(list.selecting and #list:SelectedIDs() == 0 and f.selAll.label:GetText() == 'Select all')
    assert(not f.selDone:IsEnabled(), 'nothing to act on')
    click(f.select)
    assert(not list.selecting and not f.actions:IsShown() and f.filters:IsShown() and not f.selAll:IsShown())
    local function rowFor(id)
        for _, row in ipairs(list.rows) do
            if row:IsShown() and row.taskID == id then return row end
        end
    end
    local elwynn = list.sectionByKey['Elwynn Forest']
    local first, second = elwynn.tasks[1], elwynn.tasks[2]
    -- Ctrl-click starts with that task.
    ctrlDown = true
    local row = rowFor(first.id)
    row.scripts.OnClick(row, 'LeftButton')
    ctrlDown = false
    assert(list.selecting and list.selected[first.id], 'started with the task clicked')
    assert(f.actions:IsShown() and not f.tally:IsShown() and f.selAll.label:GetText() == '1 selected')
    assert(row.picked.alpha > 0 and row.check:GetChecked() and not row.arrow:IsShown())
    -- Shift-click: everything between.
    local third = elwynn.tasks[3]
    local shiftKey = IsShiftKeyDown
    IsShiftKeyDown = function() return true end
    row = rowFor(third.id)
    row.scripts.OnClick(row, 'LeftButton')
    IsShiftKeyDown = shiftKey
    assert(list.selected[second.id] and list.selected[third.id], 'a range')
    -- A plain click flips one.
    row = rowFor(second.id)
    row.scripts.OnClick(row, 'LeftButton')
    assert(not list.selected[second.id])
    -- The section's box: all of it.
    local header = list.headerByKey['Elwynn Forest']
    assert(header.pick:IsShown() and not header.add:IsShown())
    header.pick:SetChecked(true)
    header.pick.scripts.OnClick(header.pick)
    for _, task in ipairs(elwynn.tasks) do assert(list.selected[task.id]) end
    local count = #elwynn.tasks
    assert(f.selAll.label:GetText() == count .. ' selected')

    -- Share, move, mark done.
    list:BulkShare(true)
    for _, task in ipairs(elwynn.tasks) do assert(ns.tasks:Get(task.id).owner == nil, 'shared') end
    list:BulkShare(false)
    assert(ns.tasks:Get(first.id).owner == 'Tester-Realm')
    local wetlands = { kind = 'zone', mapID = 1437, zone = 'Wetlands', label = 'Wetlands' }
    list:BulkSetPlace(wetlands)
    settle()
    assert(ns.tasks:Get(first.id).place.zone == 'Wetlands' and list.selected[first.id], 'moved, still selected')
    -- Marking them done finishes selecting, and Undo takes it back.
    list:BulkDone()
    settle()
    assert(ns.tasks:Get(first.id).done and not list.selecting and not f.actions:IsShown())
    assert(f.tally:GetText() == count .. ' done' and f.undo:IsVisible(), f.tally:GetText())
    click(f.undo)
    settle()
    assert(not ns.tasks:Get(first.id).done and not f.undo:IsShown())
    -- When all of them are done already, the button undoes it.
    assert(app:Set('showCompleted', true))
    for _, task in ipairs(elwynn.tasks) do ns.Command('SetDone', task.id, true) end
    settle()
    list:SetSelecting(true)
    local ids = {}
    for index, task in ipairs(elwynn.tasks) do
        ids[index] = task.id
        list.selected[task.id] = true
    end
    list:Render()
    assert(#list:SelectedIDs() == count and f.selDone.label:GetText() == 'Not done')

    -- Deleting is undone the same way, with everything the tasks had.
    list:BulkDelete()
    settle()
    assert(not ns.tasks:Get(first.id) and not list.selecting and not ns.Confirm:IsOpen())
    assert(f.tally:GetText() == count .. ' deleted' and f.undo:IsVisible(), f.tally:GetText())
    click(f.undo)
    settle()
    for _, id in ipairs(ids) do assert(ns.tasks:Get(id), 'back again') end
    assert(ns.tasks:Get(first.id).place.zone == 'Wetlands' and ns.tasks:Get(first.id).done)
    list:DeleteTasks(ids)
    settle(21)
    assert(not f.undo:IsShown() and f.tally:GetText():find('to do', 1, true), 'offered for a while')

    -- The menu's Select, and closing the list, end it too.
    local other = ns.tasks:All()[1]
    list:SetSelecting(true, other.id)
    assert(list.selecting)
    f:Hide()
    assert(not list.selecting, 'closing the list ends it')
    assert(app:Set('showCompleted', false))
    settle()
end)

step('a key binding opens the tasks here, ready to type a new one', function()
    assert(BINDING_NAME_WANDERLIST_ADD_HERE, 'the binding has a name in Key Bindings')
    local f = popup()
    if f and f:IsShown() then f:Hide() end
    Wanderlist_AddHere()
    f = popup()
    assert(f:IsShown(), 'the popup opened')
    assert(not f.input:HasFocus(), 'focus waits a frame, so the key itself is not typed')
    settle()
    assert(f.input:HasFocus(), 'then the cursor is in the add box')
    f.input:SetText('Water the plants')
    f.input.scripts.OnEnterPressed(f.input)
    local added = ns.tasks:All()[#ns.tasks:All()]
    assert(added.text == 'Water the plants' and added.place, 'added where you are')
    f:Hide()
end)

step('set waypoint: map pin, WaypointUI and TomTom for a spot; the game for a quest', function()
    local spot = { kind = 'spot', mapID = 1429, zone = 'Elwynn Forest', x = 0.42, y = 0.65, radius = 40,
        label = 'Elwynn Forest (42.0, 65.0)' }
    local ok, task = ns.Command('Add', 'Meet at the stones', { place = spot })
    assert(ok)
    local _, zoneTask = ns.Command('Add', 'Somewhere in Elwynn',
        { place = { kind = 'zone', mapID = 1429, zone = 'Elwynn Forest', label = 'Elwynn Forest' } })
    ns.List:Open()
    settle()
    local function rowFor(id)
        for _, row in ipairs(ns.List.rows) do
            if row.taskID == id and row:IsShown() then return row end
        end
    end
    local zoneRow = rowFor(zoneTask.id)
    rightClick(zoneRow)
    assert(not menuLabel(lastMenu, 'Set waypoint'), 'a zone has no one place to go to')
    assert(menuItem(lastMenu, 'Set waypoint...'), 'so you pick one on the map')

    mapPin, superTracked = nil, false
    local row = rowFor(task.id)
    rightClick(row)
    local item = menuItem(lastMenu, 'Set waypoint')
    assert(item and item.choose, 'a spot task offers Set waypoint')
    item.choose()
    assert(mapPin and mapPin.mapID == 1429 and mapPin.x == 0.42 and mapPin.y == 0.65, 'the game map pin is there')
    assert(superTracked, 'and tracked')
    assert(chat[#chat]:find('Waypoint set: Elwynn Forest (42.0, 65.0)', 1, true))

    local guided, arrow
    WaypointUIAPI = { Navigation = { NewUserNavigation = function(options) guided = options; return {} end } }
    TomTom = { AddWaypoint = function(self, mapID, x, y, options)
        assert(self == TomTom, 'TomTom is called as a method')
        arrow = { mapID = mapID, x = x, y = y, title = options.title }
        return {}
    end }
    mapPin = nil
    assert(ns.Waypoints.Set(task))
    assert(guided and guided.mapID == 1429 and guided.x == 42 and guided.y == 65, 'WaypointUI takes percentages')
    assert(guided.name == 'Meet at the stones' and guided.syncNativeWaypoint, 'named, and it keeps the map pin in step')
    assert(mapPin == nil, 'WaypointUI sets the map pin itself')
    assert(arrow and arrow.mapID == 1429 and arrow.x == 0.42 and arrow.title == 'Meet at the stones', 'TomTom too')
    WaypointUIAPI, TomTom = nil, nil

    local cannot = { kind = 'spot', mapID = 13, zone = 'Eastern Kingdoms', x = 0.5, y = 0.5, radius = 40, label = 'Eastern Kingdoms (50.0, 50.0)' }
    assert(not ns.Waypoints.Set({ text = 'On a continent', place = cannot }))
    assert(chat[#chat]:find("Couldn't set a waypoint. The game doesn't allow a map pin on that map.", 1, true))

    local wetlands = { kind = 'zone', mapID = 1437, zone = 'Wetlands', label = 'Wetlands' }
    table.insert(questLog, { title = 'Wanted: Hogger', questID = 176 })
    local _, quest = ns.Command('Add', 'Wanted: Hogger', { place = wetlands, quest = 176 })
    local _, gone = ns.Command('Add', 'An abandoned quest', { place = wetlands, quest = 999 })
    settle()
    local questRow = rowFor(quest.id)
    rightClick(questRow)
    item = menuItem(lastMenu, 'Set waypoint')
    assert(item, 'a quest in your log offers Set waypoint, wherever its task is pinned')
    trackedQuest = nil
    item.choose()
    assert(trackedQuest == 176, 'the game tracks the quest, so it points to the objectives, then the turn-in')
    assert(chat[#chat]:find('Waypoint set for Wanted: Hogger.', 1, true))
    assert(ns.Waypoints.Target(ns.tasks:Get(gone.id)) == 'pick', 'a quest no longer in the log goes by its zone')

    for _, id in ipairs({ task.id, zoneTask.id, quest.id, gone.id }) do ns.Command('Remove', id) end
    dropQuest(176)
    ns.List.frame:Hide()
    settle()
end)

step('set waypoint... on a zone task: pick it on the map, then it is remembered', function()
    local Picker = ns.WaypointPicker
    local _, task = ns.Command('Add', 'Train',
        { place = { kind = 'zone', mapID = 1429, zone = 'Elwynn Forest', label = 'Elwynn Forest' } })
    ns.List:Open()
    settle()
    local function menuFor(id)
        for _, row in ipairs(ns.List.rows) do
            if row.taskID == id and row:IsShown() then rightClick(row) return lastMenu end
        end
    end
    mapPin, superTracked = nil, false
    WorldMapFrame.mapID = 1453
    WorldMapFrame:Hide()
    menuItem(menuFor(task.id), 'Set waypoint...').choose()
    assert(WorldMapFrame:IsShown() and WorldMapFrame:GetMapID() == 1429, 'the map opens at the task\'s zone')
    assert(chat[#chat]:find('Ctrl-click the map where you want to go for Train.', 1, true), 'chat says what to do')
    assert(Picker.banner:IsShown() and Picker.banner.text:GetText() == 'Ctrl-click where you want to go for Train.',
        'and so does a banner on the map')

    mapPin = { mapID = 1429, x = 0.3, y = 0.4 }
    W.event('USER_WAYPOINT_UPDATED')
    local saved = ns.tasks:Get(task.id)
    assert(saved.waypoint and saved.waypoint.x == 0.3 and saved.waypoint.label == 'Elwynn Forest (30.0, 40.0)',
        'the pin becomes the task\'s waypoint')
    assert(saved.place.kind == 'zone', 'and the task keeps its zone')
    assert(superTracked and chat[#chat]:find('Waypoint set: Elwynn Forest (30.0, 40.0).', 1, true), 'set at once')
    assert(not Picker:IsWaiting() and not Picker.banner:IsShown())

    mapPin = { mapID = 1429, x = 0.9, y = 0.9 }
    W.event('USER_WAYPOINT_UPDATED')
    assert(ns.tasks:Get(task.id).waypoint.x == 0.3, 'later pins leave it alone')
    WorldMapFrame:Hide()

    local menu = menuFor(task.id)
    assert(menuLabel(menu, 'Set waypoint') and menuItem(menu, 'Change waypoint...') and menuItem(menu, 'Remove waypoint'))
    assert(not menuItem(menu, 'Set waypoint...'))
    menuLabel(menu, 'Set waypoint').choose()
    assert(mapPin.x == 0.3 and mapPin.y == 0.4, 'next time it goes straight there')

    menuItem(menuFor(task.id), 'Change waypoint...').choose()
    assert(Picker:IsWaiting())
    Picker.banner.cancel.scripts.OnClick(Picker.banner.cancel)
    assert(not Picker:IsWaiting() and not Picker.banner:IsShown() and WorldMapFrame:IsShown(), 'Cancel stops waiting')
    mapPin = { mapID = 1429, x = 0.5, y = 0.5 }
    W.event('USER_WAYPOINT_UPDATED')
    assert(ns.tasks:Get(task.id).waypoint.x == 0.3, 'so a pin after Cancel changes nothing')

    menuItem(menuFor(task.id), 'Change waypoint...').choose()
    WorldMapFrame:Hide()
    assert(not Picker:IsWaiting(), 'closing the map stops waiting too')

    menuItem(menuFor(task.id), 'Remove waypoint').choose()
    assert(ns.tasks:Get(task.id).waypoint == nil, 'Remove waypoint forgets it')
    assert(menuItem(menuFor(task.id), 'Set waypoint...'))

    ns.Command('Remove', task.id)
    ns.List.frame:Hide()
    settle()
end)

step("what's new: after an update, a chat link and the window", function()
    local releases, version = ns.CHANGELOG, app.version
    ns.CHANGELOG = {
        { version = 'v0.5.0', sections = { { title = 'New', items = { '**Gardens:** grow `|cffff0000things|r`.' } } } },
        { version = 'v0.4.0', sections = { { title = 'Fixed', items = { 'The list at login.' } } } },
        { version = 'v0.3.0', sections = { { title = 'New', items = { 'Map markers.' } } } },
    }
    local function lastChat() return chat[#chat] or '' end
    local function window() return ns.WhatsNew.frame end
    local before = #chat

    app.version, WanderlistLastVersion = 'v0.5.0', nil
    ns.firstInstall = true
    ns.WhatsNew:CheckLogin()
    assert(#chat == before and not ns.WhatsNew:IsOpen(), 'a fresh install shows nothing')
    assert(WanderlistLastVersion == 'v0.5.0', 'but remembers the version')

    ns.firstInstall = false
    WanderlistLastVersion = 'v0.3.0'
    ns.WhatsNew:CheckLogin()
    assert(lastChat():find("Updated to v0.5.0. ", 1, true) and lastChat():find('|Haddon:Wanderlist:whatsnew|h', 1, true),
        'a chat line links to the notes')
    assert(ns.WhatsNew:IsOpen(), 'and the window opens')
    assert(WanderlistLastVersion == 'v0.5.0')
    local shown = {}
    for _, release in ipairs(ns.WhatsNew.releases) do shown[#shown + 1] = release.version end
    assert(table.concat(shown, ' ') == 'v0.5.0 v0.4.0', 'everything since the version you had')
    local item = ns.WhatsNew.lines.item[1].text:GetText()
    assert(item:find('Gardens:', 1, true) and item:find('||cffff0000things||r', 1, true),
        'Markdown turns into game text, and text from the notes never becomes color codes: ' .. item)
    assert(window().again:GetChecked(), 'Show after updates is on')
    assert(not ns.WhatsNew.scroller.bar:IsShown(), 'notes that fit have no scrollbar')
    window().close.scripts.OnClick(window().close)
    assert(not ns.WhatsNew:IsOpen())

    before = #chat
    ns.WhatsNew:CheckLogin()
    assert(#chat == before and not ns.WhatsNew:IsOpen(), 'once per version')

    EventRegistry:TriggerEvent('SetItemRef', 'addon:Wanderlist:whatsnew', "[See what's new]", 'LeftButton')
    assert(ns.WhatsNew:IsOpen(), 'the chat link opens it again')
    assert(#ns.WhatsNew.releases == 2, 'with the same notes')
    window().again:SetChecked(false)
    window().again.scripts.OnClick(window().again)
    assert(app:Get('whatsNewAfterUpdate') == false, 'the window turns itself off')
    window():Hide()

    ns.CHANGELOG[1].version, app.version = 'v0.6.0', 'v0.6.0'
    ns.WhatsNew:CheckLogin()
    assert(lastChat():find('Updated to v0.6.0.', 1, true), 'off: still a chat line')
    assert(not ns.WhatsNew:IsOpen(), 'but no window')

    assert(app:Set('whatsNewAfterUpdate', true))
    for key, fn in pairs(SlashCmdList) do
        if type(key) == 'string' and key:find('WANDERLIST') then fn('new') end
    end
    assert(ns.WhatsNew:IsOpen(), '/wl new opens it any time')
    window():Hide()
    ns.CHANGELOG, app.version, WanderlistLastVersion = releases, version, nil
end)

step('settings open Wanderlist\'s key bindings', function()
    local opened
    local section, other = { data = { name = 'Wanderlist' } }, { data = { name = 'AddOns' } }
    Settings = {
        KEYBINDINGS_CATEGORY_ID = 7,
        OpenToCategory = function(id, element) opened = { id = id, element = element } end,
    }
    SettingsPanel = {
        GetCategory = function(_, id) return id == 7 and 'keybindings' or nil end,
        GetLayout = function(_, category)
            assert(category == 'keybindings')
            return { EnumerateInitializers = function() return ipairs({ other, section }) end }
        end,
    }
    openSettings('list')
    local _, button = setting('Keyboard shortcuts')
    click(button)
    assert(opened and opened.id == 7 and opened.element == 'Wanderlist', 'opens Key Bindings at the Wanderlist section')
    assert(section.data.expanded and not other.data.expanded, 'with only that section expanded')
    assert(not ns.options:IsShown(), 'and closes Wanderlist settings so they do not cover it')
    Settings, SettingsPanel = nil, nil
end)

local function openTaskMenu(id)
    for _, row in ipairs(ns.List.rows) do
        if row.taskID == id and row:IsShown() then rightClick(row) return lastMenu end
    end
end
local function pickPlace(query)
    local picker = ns.PlacePicker
    assert(picker:IsOpen(), 'the picker is open')
    picker:SetQuery(query)
    assert(picker:ChooseSelected())
    settle()
end

step('several locations: add them from the menu, arrive at any, tick once', function()
    popup():Hide()
    moveTo(1437, '', 0.9, 0.9)
    zone()
    popup():Hide()
    local _, task = ns.AddTask('Deposit gold', { kind = 'zone', mapID = 1453, zone = 'Stormwind City', label = 'Stormwind City' })
    ns.List:Open()
    settle()
    menuItem(openTaskMenu(task.id), 'Add another place to this task...').choose()
    assert(ns.PlacePicker.frame.title:GetText() == 'Add another place')
    pickPlace('Elwynn Forest')
    assert(#ns.Places.Of(ns.tasks:Get(task.id)) == 2)

    local shown = {}
    for _, row in ipairs(ns.List.rows) do
        if row:IsShown() and row.taskID == task.id then
            assert(row.meta:GetText() == '+1 place', row.meta:GetText())
            shown[#shown + 1] = row
        end
    end
    assert(#shown == 2, 'a row in each zone')
    -- Only the row you click is marked; the card's Set waypoint asks which place.
    local clicked = shown[1]
    clicked.scripts.OnClick(clicked, 'LeftButton')
    local open = 0
    for _, row in ipairs(ns.List.rows) do if row:IsShown() and row.open then open = open + 1 end end
    assert(open == 1 and clicked.open)
    assert(cardLines() == 'Stormwind City\nElwynn Forest\nAdd another place\nAny time', cardLines())
    local waypoint = ns.TaskCard.frame.waypoint
    waypoint.scripts.OnClick(waypoint)
    assert(#lastMenu.rows == 2 and lastMenu.rows[2].label == 'Elwynn Forest...', 'one item per place')
    -- Each place has its own menu.
    clickCard('Elwynn Forest')
    assert(menuItem(lastMenu, 'Change location') and menuLabel(lastMenu, 'Remove location'))
    clicked.scripts.OnClick(clicked, 'LeftButton')
    assert(not clicked.open)

    -- Straight from one to the other: it comes up in both.
    local function announced()
        local ids = {}
        for _, id in ipairs(ns.Popup.ids) do ids[id] = true end
        return popup():IsShown() and ids[task.id] == true
    end
    moveTo(1429, '', 0.9, 0.9)
    zone()
    assert(announced(), 'in Elwynn')
    popup():Hide()
    moveTo(1453, '', 0.9, 0.9)
    zone()
    assert(announced(), 'and in Stormwind')
    popup():Hide()

    -- Waypoints and removal are per location.
    local menu = openTaskMenu(task.id)
    local waypoints = menuLabel(menu, 'Set waypoint')
    assert(#waypoints.rows == 2 and waypoints.rows[2].label == 'Elwynn Forest...')
    waypoints.rows[2].choose()
    assert(WorldMapFrame:GetMapID() == 1429, 'the map opens at that location')
    mapPin = { mapID = 1429, x = 0.3, y = 0.4 }
    W.event('USER_WAYPOINT_UPDATED')
    WorldMapFrame:Hide()
    local saved = ns.tasks:Get(task.id)
    assert(saved.waypoint == nil and saved.alsoAt[1].waypoint.x == 0.3)

    ns.Command('SetDone', task.id, true)
    settle()
    for _, row in ipairs(ns.List.rows) do
        assert(not (row:IsShown() and row.taskID == task.id) or row.check:GetChecked(), 'ticked everywhere')
    end
    ns.Command('SetDone', task.id, false)
    settle()
    local remove = menuLabel(openTaskMenu(task.id), 'Remove location')
    assert(#remove.rows == 3 and remove.rows[3].label == 'All locations')
    remove.rows[1].choose()
    settle()
    saved = ns.tasks:Get(task.id)
    assert(saved.place.mapID == 1429 and saved.alsoAt == nil)
    ns.Command('Remove', task.id)
    ns.List.frame:Hide()
    settle()
end)

step('right-click a task in the popup for the menu the list has', function()
    ns.List.frame:Hide()
    popup():Hide()
    moveTo(1437, '', 0.9, 0.9)
    zone()
    popup():Hide()
    local wetlands = { kind = 'zone', mapID = 1437, zone = 'Wetlands', label = 'Wetlands' }
    local _, task = ns.AddTask('Fish for eels', wetlands)
    settle()
    ns.Tracker.ShowHere()
    settle()
    local function rowOf(id)
        for _, row in ipairs(ns.Popup.rows) do
            if row:IsShown() and row.taskID == id then return row end
        end
    end
    local function rightClick(id)
        local row = assert(rowOf(id), 'listed in the popup')
        row.scripts.OnClick(row, 'RightButton')
        return lastMenu
    end

    rowOf(task.id).scripts.OnDragStart(rowOf(task.id))
    assert(popup().moving, 'dragging a task still moves the popup')
    rowOf(task.id).scripts.OnDragStop(rowOf(task.id))

    local menu = rightClick(task.id)
    assert(menuLabel(menu, 'When') and menuLabel(menu, 'Delete...') and menuItem(menu, 'Change location...'))
    assert(not menuLabel(menu, 'Select'), 'selecting is for the list')

    menuLabel(menu, 'Edit text').choose()
    assert(ns.List.frame:IsShown() and ns.List.editing == task.id, 'edits in the list')
    assert(ns.List.frame.input:GetText() == 'Fish for eels')
    ns.List.frame:Hide()

    menuItem(rightClick(task.id), 'Copy as a separate task...').choose()
    settle()
    local copy = ns.tasks:All()[#ns.tasks:All()]
    assert(copy.id ~= task.id and rowOf(copy.id), 'the copy is listed too')
    pickPlace('Stormwind City')
    settle()
    assert(not rowOf(copy.id) and rowOf(task.id), 'until it belongs somewhere else')

    local row = rowOf(task.id)
    row.scripts.OnClick(row, 'LeftButton')
    local card = ns.TaskCard
    assert(rowOf(task.id).open and card.clip:IsVisible() and card.clip:GetParent() == popup(), 'the same card, beside the popup')
    lastMenu = nil
    clickCard(ns.tasks:Get(task.id).place.label)
    menuItem(lastMenu, 'Change location...').choose()
    assert(ns.PlacePicker:IsOpen())
    popup():Hide()
    assert(not ns.PlacePicker:IsOpen() and not card.clip:IsShown() and not card.id, 'closing the popup closes its card and picker')
    ns.Tracker.ShowHere()
    settle()

    moveTo(1429, '', 0.9, 0.9)
    zone()
    ns.Tracker.ShowHere()
    settle()
    local header = ns.Popup.headers[1]
    assert(rowOf(copy.id) and header:IsShown(), 'Stormwind is listed under Elwynn Forest')
    menuItem(rightClick(copy.id), 'Change location...').choose()
    pickPlace('Elwynn Forest')
    settle()
    local listed = {}
    for _, id in ipairs(ns.Popup.ids) do listed[id] = true end
    assert(listed[copy.id] and rowOf(copy.id), 'moved up to the tasks here')
    menuItem(rightClick(copy.id), 'Change location...').choose()
    pickPlace('Stormwind City')
    settle()
    listed = {}
    for _, id in ipairs(ns.Popup.ids) do listed[id] = true end
    assert(not listed[copy.id] and rowOf(copy.id), 'and back down')

    -- Undo is in the list's window, so here it asks first.
    menuItem(rightClick(copy.id), 'Delete...').choose()
    assert(ns.Confirm:IsOpen() and ns.tasks:Get(copy.id), 'not until you say so')
    ns.Confirm:Choose()
    settle()
    assert(not ns.tasks:Get(copy.id) and not rowOf(copy.id))
    ns.Command('Remove', task.id)
    popup():Hide()
    settle()
end)

step('a map marker opens the list at the zone it marks', function()
    for _, other in ipairs(ns.tasks:All()) do
        if ns.Places.Find(other, 'zone:1437') or (other.place and other.place.mapID == 1437) then ns.Command('Remove', other.id) end
    end
    local _, task = ns.AddTask('Buy arrows', { kind = 'zone', mapID = 1453, zone = 'Stormwind City', label = 'Stormwind City' })
    ns.Command('AddPlace', task.id, { kind = 'zone', mapID = 1437, zone = 'Wetlands', label = 'Wetlands' })
    ns.List:Open()
    settle()
    showMap(13)
    for _, pin in ipairs(ns.MapPins._world.pins) do
        if pin:IsShown() and pin.data.key == 'zone:1437' then pin.scripts.OnClick(pin, 'LeftButton') end
    end
    assert(ns.List.headerByKey['Wetlands'].light.alpha == 1, 'the Wetlands, not the first location')
    settle(1.5)
    WorldMapFrame:Hide()
    ns.Command('Remove', task.id)
    ns.List.frame:Hide()
    settle()
end)

step('Shift-click picks the rows between, with a task shown in two zones', function()
    ns.List:Open()
    ns.List:SetSelecting(true)
    ns.List.order = { 71, 72, 73, 71, 74 }
    local isShift = IsShiftKeyDown
    IsShiftKeyDown = function() return true end
    local render = ns.List.Render
    ns.List.Render = function() end
    ns.List.anchor = 71
    ns.List:ClickSelect(74, 5)
    IsShiftKeyDown, ns.List.Render = isShift, render
    local picked = ns.List.selected
    assert(picked[71] and picked[74] and not picked[72] and not picked[73], 'from the nearest row, not the far one')
    ns.List:SetSelecting(false)
    ns.List.frame:Hide()
end)

step('duplicate a quest: each copy has its place, and all follow the quest', function()
    local Quests = ns.Quests
    table.insert(questLog, 2, { title = 'Hides for Everyone', questID = 600 })
    assert(Quests.Add(600))
    ns.List:Open()
    settle()
    local first = questTask(600)
    menuItem(openTaskMenu(first.id), 'Copy as a separate task...').choose()
    assert(ns.PlacePicker.frame.title:GetText() == 'Location for the copy')
    pickPlace('Wetlands')
    local copies = Quests.TasksFor(600)
    assert(#copies == 2 and copies[1].place.mapID == 1429 and copies[2].place.mapID == 1437)
    local ok, why = Quests.Add(600, true)
    assert(not ok and why == 'already', 'adding it from the log still makes no copy')

    -- Objectives done: one goes to the turn-in, the other is ticked.
    questComplete[600], questPOIs[600] = true, { mapID = 1429, x = 0.2, y = 0.2 }
    W.event('QUEST_LOG_UPDATE')
    settle(0.7)
    copies = Quests.TasksFor(600)
    assert(copies[1].place.kind == 'spot' and not copies[1].done and copies[2].done)
    ns.Command('SetDone', copies[2].id, false)
    W.event('QUEST_LOG_UPDATE')
    settle(0.7)
    copies = Quests.TasksFor(600)
    assert(not copies[2].done and copies[2].place.mapID == 1437, 'unticking it is respected')

    dropQuest(600)
    W.event('QUEST_TURNED_IN', 600, 100, 0)
    settle(0.7)
    copies = Quests.TasksFor(600)
    assert(copies[1].done and copies[2].done, 'turned in: every copy is ticked')

    table.insert(questLog, 2, { title = 'Lost Necklace', questID = 601 })
    assert(Quests.Add(601))
    assert(ns.Command('Duplicate', questTask(601).id, true))
    dropQuest(601)
    W.event('QUEST_REMOVED', 601, false)
    settle(0.7)
    assert(#Quests.TasksFor(601) == 0, 'abandoned: every copy is deleted')
    ns.List.frame:Hide()
end)

step('dungeons: pick one from outside, arrive inside, add a task there', function()
    local instance
    function GetInstanceInfo()
        if instance then return instance.name, instance.type, 1, 'Normal', 5, 0, false, instance.id end
        return 'Eastern Kingdoms', 'none', 0, '', 0, 0, false, 0
    end
    local function enter(id, name, kind)
        instance = { id = id, name = name, type = kind }
        moveTo(nil, '')
        W.event('PLAYER_ENTERING_WORLD', false, false)
        settle(0.5)
    end
    moveTo(1453, 'Trade District', 0.6, 0.7)
    zone()
    ns.List:Open()
    local found = ns.Locator.Search('stockade', 5)[1]
    assert(found.name == 'The Stockade' and found.detail == 'Dungeon')
    local _, task = ns.Command('Add', 'Kill Hogger', { place = found.place })
    zone()
    for _, id in ipairs(ns.hereState:Read().ids) do assert(id ~= task.id, 'not at the entrance') end
    popup():Hide()

    enter(34, 'Stormwind Stockade', 'party')
    assert(popup():IsShown() and popupIDs() == tostring(task.id), 'announced inside, got ' .. popupIDs())
    assert(ns.List.frame.here:GetText() == 'You are in The Stockade')
    assert(ns.List.headerByKey['The Stockade'].hereLabel:IsShown())
    popup().input:SetText('Loot the chest')
    ns.Popup:Submit()
    local all = ns.tasks:All()
    local added = all[#all]
    assert(added.place.kind == 'instance' and added.place.instanceID == 34, 'a task added inside belongs to the dungeon')
    popup():Hide()

    ns.PlacePicker:Open(ns.List.frame.add, { onChoose = function() end })
    assert(ns.PlacePicker.items[1].name == 'The Stockade' and ns.PlacePicker.items[1].detail == 'Where you are: this dungeon')
    assert(not ns.PlacePicker.items[2].capture, 'no subzone or spot inside')
    ns.PlacePicker:Close()

    enter(489, 'Warsong Gulch', 'pvp')
    assert(ns.Locator.Instance() == nil, 'battlegrounds are not dungeons')

    enter(34, 'Stormwind Stockade', 'party')
    assert(popup():IsShown(), 'going back in announces again')
    popup():Hide()

    instance = nil
    moveTo(1453, 'Trade District', 0.6, 0.7)
    W.event('PLAYER_ENTERING_WORLD', false, false)
    settle(0.5)
    showMap(13)
    WorldMapFrame:Hide()
    ns.Command('Remove', task.id)
    ns.Command('Remove', added.id)
    ns.List.frame:Hide()
    if popup():IsShown() then popup():Hide() end
    settle()
end)

step('any bank: listed once, pops up at the bank, waypoint to the nearest', function()
    function UnitFactionGroup() return 'Alliance', 'Alliance' end
    MAPS[1434] = { name = 'Stranglethorn Vale', mapType = 3, parentMapID = 13 }
    local origin = { [1453] = { 0, 0 }, [1429] = { 1000, 0 }, [1434] = { 9000, 0 } }
    C_Map.GetWorldPosFromMapPos = function(mapID, point)
        local at = origin[mapID]
        if at then return 0, CreateVector2D(at[1] + point.x * 1000, at[2] + point.y * 1000) end
    end
    moveTo(1429, 'Goldshire', 0.42, 0.65)
    zone()
    ns.List:Open()
    assert(ns.Locator.Search('bank', 5)[1].name == 'Any bank', 'search offers it first')
    ns.PlacePicker:Open(ns.List.frame.add, { onChoose = function() end })
    local quick
    for index, item in ipairs(ns.PlacePicker.items) do if item.name == 'Any bank' then quick = index end end
    local _, task = ns.Command('Add', 'Deposit herbs')
    ns.PlacePicker.onChoose = function(place) ns.Command('SetPlace', task.id, place) end
    assert(ns.PlacePicker:Choose(quick))
    settle()
    local rows = 0
    for _, id in ipairs(ns.List.order) do if id == task.id then rows = rows + 1 end end
    assert(rows == 1 and ns.List.headerByKey['#anywhere'].name:GetText() == 'Anywhere')

    ns.List:AddToSection('#anywhere')
    assert(ns.List.draftPlace.kind == 'any', 'the + button keeps it any bank')
    ns.List:SetDraftPlace(nil)

    mapPin = nil
    ns.Waypoints.Set(ns.tasks:Get(task.id))
    assert(mapPin and mapPin.mapID == 1453 and mapPin.x == 0.64, 'the nearest bank, not the farther one')

    moveTo(1453, 'Trade District', 0.64, 0.80)
    zone()
    assert(popup():IsShown() and (',' .. popupIDs() .. ','):find(',' .. task.id .. ',', 1, true), 'pops up at the bank')
    popup():Hide()
    showMap(1453)
    showMap(13)
    WorldMapFrame:Hide()

    origin = {}
    moveTo(1437, 'Menethil Harbor', 0.5, 0.41)
    zone()
    ns.Waypoints.Set(ns.tasks:Get(task.id))
    assert(chat[#chat]:find("Couldn't tell which bank is nearest", 1, true))

    ns.Command('Remove', task.id)
    ns.List.frame:Hide()
    if popup():IsShown() then popup():Hide() end
    MAPS[1434], C_Map.GetWorldPosFromMapPos, UnitFactionGroup = nil, nil, nil
    settle()
end)

step('export selected tasks, and import them', function()
    ns.List:Open()
    local _, herbs = ns.Command('Add', 'Sell herbs to share', { place = { kind = 'zone', mapID = 1429, zone = 'Elwynn Forest', label = 'Elwynn Forest' } })
    local _, fish = ns.Command('Add', 'Buy fish to share')
    settle()
    ns.List:SetSelecting(true, herbs.id)
    ns.List.selected[fish.id] = true
    ns.List:BulkShareMenu(ns.List.frame.selShare)
    menuItem(lastMenu, 'Export...').choose()
    local copy = ns.ShareText.copy
    assert(copy:IsShown() and copy.title:GetText() == 'Export 2 tasks', copy.title:GetText())
    local text = copy.box:GetText()
    assert(copy.status:GetText() == #text .. ' characters. It fits in one Discord message.', copy.status:GetText())
    copy.box:SetText('oops')
    copy.box.scripts.OnTextChanged(copy.box, true)
    assert(copy.box:GetText() == text, 'typing over it puts it back')
    ns.List:SetSelecting(false)

    ns.ShareText:OpenAdd()
    local add = ns.ShareText.add
    assert(add:IsShown() and not copy:IsShown() and not add.submit:IsEnabled(), 'nothing to add yet')
    typeInto(add.box, 'not a list')
    assert(add.status:GetText():find("isn't a Wanderlist code", 1, true) and not add.submit:IsEnabled())
    typeInto(add.box, text)
    assert(add.status:GetText() == 'Everything in it is already on your list.', add.status:GetText())
    ns.Command('Remove', herbs.id)
    typeInto(add.box, text)
    assert(add.submit:IsEnabled() and add.submit.label:GetText() == 'Import 1 task')
    assert(add.status:GetText():find("Sell herbs to share\n1 task already on your list", 1, true), add.status:GetText())
    ns.Command('Remove', fish.id)
    typeInto(add.box, text)
    assert(add.status:GetText() == 'Sell herbs to share, Buy fish to share')
    local before = #ns.tasks:All()
    add.box.scripts.OnEnterPressed(add.box)
    settle()
    local all = ns.tasks:All()
    assert(#all == before + 2 and not add:IsShown() and chat[#chat]:find('Imported 2 tasks.', 1, true))
    assert(all[#all].text == 'Buy fish to share' and all[#all].owner == 'Tester-Realm')

    ns.ShareText:CopyAll()
    assert(copy:IsShown())
    copy:Hide()
    ns.Command('Remove', all[#all].id)
    ns.Command('Remove', all[#all - 1].id)
    ns.List.frame:Hide()
    settle()
end)

step('shopping: add an item, watch the count, tick off when the bags have enough', function()
    local SILK = '|cffffffff|Hitem:4306::::::::20:::::|h[Silk Cloth]|h|r'
    bags[4306] = 30
    ns.List:Open()
    local input = ns.List.frame.input
    ChatFrameUtil.InsertLink(SILK)
    assert(input:GetText() == '', 'only while typing in the box')
    input:SetFocus()
    ChatFrameUtil.InsertLink(SILK)
    assert(input:GetText() == 'Buy 1 Silk Cloth', input:GetText())
    typeInto(input, 'Buy 20 Silk Cloth')
    ns.List:Submit(false)
    settle()
    local function task() local all = ns.tasks:All(); return all[#all] end
    local id = task().id
    assert(task().item.count == 20)
    local function count()
        for _, row in ipairs(ns.List.rows) do if row:IsShown() and row.taskID == id then return (row.count:GetText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')) end end
    end
    assert(count() == '30 / 20', count())
    W.event('BAG_UPDATE_DELAYED')
    assert(not task().done, 'already having enough does not tick it off')
    bags[4306] = 5
    W.event('BAG_UPDATE_DELAYED')
    settle()
    assert(not task().done and count() == '5 / 20', count())
    bags[4306] = 20
    W.event('BAG_UPDATE_DELAYED')
    settle()
    assert(task().done and chat[#chat]:find('Ticked off "Buy 20 Silk Cloth": you have 20.', 1, true), chat[#chat])
    ns.Command('SetDone', id, false)
    W.event('BAG_UPDATE_DELAYED')
    assert(not task().done, 'reopened by hand, it stays open')
    ns.Command('Remove', id)

    onCursor = SILK
    typeInto(input, 'Get 3 ')
    input.scripts.OnReceiveDrag(input)
    assert(onCursor == nil and input:GetText() == 'Get 3 Silk Cloth', input:GetText())
    typeInto(input, 'Get lunch')
    ns.List:Submit(false)
    assert(task().item == nil, 'a text without the item is an ordinary task')
    ns.Command('Remove', task().id)
    ns.List.frame:Hide()
    bags = {}
    settle()
end)

step('farming: a typed goal, spots from loot and GatherMate2, and the count', function()
    local ORE = '|cffffffff|Hitem:2770::::::::20:::::|h[Copper Ore]|h|r'
    local CAP = '|cffffffff|Hitem:9999::::::::20:::::|h[Old Cap]|h|r'
    local loot, source = {}, 'GameObject-0-1-0-1-1731-0000000001'
    function GetNumLootItems() return #loot end
    function GetLootSlotLink(slot) return loot[slot] end
    function GetLootSourceInfo() return source, 1 end
    C_Item.GetItemInfoInstant = function(itemID) return itemID, '', '', '', 1, itemID == 2770 and 7 or 4, 0 end
    function UnitFactionGroup() return 'Alliance', 'Alliance' end
    MAPS[1411] = { name = 'Durotar', mapType = 3, parentMapID = 13 }

    local copper, peacebloom = ns.Farming.ItemIn('Gather 4 Copper Ore'), ns.Farming.ItemIn('Gather 4 Peacebloom')
    for _, item in ipairs(ns.FarmingData.items) do
        if item.id == copper.id then copper = item elseif item.id == peacebloom.id then peacebloom = item end
    end
    copper.checked, peacebloom.checked = nil, nil

    ns.AddTask('Gather 4 Copper Ore', false, ns.Farming.ItemIn('Gather 4 Copper Ore'))
    local function task() local all = ns.tasks:All(); return all[#all] end
    local id = task().id
    assert(task().item.id == 2770 and task().item.count == 4, 'named without a link')
    local function spots()
        ns.List:OpenMenu(UIParent, id)
        return menuItem(lastMenu, 'Farming spots').rows
    end
    local function labels()
        local result = {}
        for index, row in ipairs(spots()) do result[index] = row.label end
        return table.concat(result, '; ')
    end
    assert(labels() == 'Elwynn Forest (a good spot in original WoW)', labels())

    moveTo(1437, 'Menethil Harbor', 0.5, 0.5)
    loot = { ORE, CAP }
    W.event('LOOT_OPENED', true, false)
    W.event('LOOT_OPENED', true, false)
    assert(labels() == 'Wetlands (looted once); Elwynn Forest (a good spot in original WoW)', 'reopening the same vein counts once: ' .. labels())
    assert(WanderlistLoot.items[2770] and not WanderlistLoot.items[9999], 'gear is not remembered')
    W.event('LOOT_OPENED', true, true)
    source = 'Item-1-0-0000000002'
    W.event('LOOT_OPENED', true, false)
    assert(labels():find('looted once', 1, true), 'opening an item says nothing about the zone')
    GetLootSourceInfo = nil
    W.event('LOOT_OPENED', true, false)
    W.event('LOOT_OPENED', true, false)
    assert(labels():find('Wetlands (looted 3 times, mostly in Menethil Harbor)', 1, true), labels())

    GatherMate2 = {
        GetNodesForZone = function(_, zone, nodeType)
            assert(nodeType == 'Mining')
            return pairs(zone == 1429 and { [1] = 201, [2] = 201, [3] = 202 } or zone == 1411 and { [1] = 201 } or {})
        end,
    }
    assert(labels():find('Elwynn Forest (2 nodes in GatherMate2)', 1, true), labels())
    assert(not labels():find('Durotar', 1, true), 'not the other side\'s starting zones')
    GatherMate2.GetNodesForZone = function() error('changed') end
    assert(labels():find('Elwynn Forest (a good spot in original WoW)', 1, true), 'without GatherMate2\'s help it still works')
    GatherMate2 = nil

    -- Its card offers where it was looted, until it's one of the goal's places.
    ns.List:Open()
    settle()
    ns.TaskCard:Open(ns.List.cardHost, id)
    settle()
    assert(cardLines() == 'Anywhere\nFound in Wetlands\nAny time', cardLines())
    clickCard('Found in Wetlands')
    settle()
    assert(not popup():IsShown(), 'no popup for the place you are in')
    assert(cardLines() == 'Wetlands\nAdd another place\nAny time', cardLines())
    ns.Command('SetPlace', id, { kind = 'zone', mapID = 1429, zone = 'Elwynn Forest', label = 'Elwynn Forest' })
    settle()
    assert(cardLines() == 'Elwynn Forest\nAlso found in Wetlands\nAdd another place\nAny time', cardLines())
    -- A new find shows on the card while it's open.
    moveTo(1411, 'Razor Hill', 0.5, 0.5)
    zone()
    settle()
    assert(cardLines():find('Also found in Wetlands', 1, true), cardLines())
    W.event('LOOT_OPENED', true, false)
    bags[2770] = 1
    W.event('BAG_UPDATE_DELAYED')
    settle()
    assert(cardLines():find('Also found in Durotar', 1, true), cardLines())
    bags[2770] = nil
    W.event('BAG_UPDATE_DELAYED')
    WanderlistLoot.items[2770].places[2] = nil
    moveTo(1437, 'Menethil Harbor', 0.5, 0.5)
    zone()
    settle()
    ns.Command('SetPlace', id, nil)
    ns.List.frame:Hide()

    spots()[1].choose()
    spots()[2].choose()
    assert(#ns.Places.Of(task()) == 2 and task().place.zone == 'Wetlands')
    spots()[1].choose()
    assert(#ns.Places.Of(task()) == 1 and task().place.zone == 'Elwynn Forest', 'picking a chosen spot takes it off')

    bags[2770] = 4
    W.event('BAG_UPDATE_DELAYED')
    assert(task().done, 'reaching the number ticks the goal off')
    ns.Command('Remove', id)

    local function add(text, where)
        ns.AddTask(text, where, ns.Farming.ItemIn(text))
        local names = {}
        for index, location in ipairs(ns.Places.Of(task())) do names[index] = location.place.label end
        ns.Command('Remove', task().id)
        return table.concat(names, ', ')
    end
    assert(add('Gather 40 copper') == 'Wetlands', 'only where it is known to be, not the unchecked list')
    assert(chat[#chat]:find('Farming spots added for Copper Ore: Wetlands.', 1, true), chat[#chat])
    assert(add('Gather 40 Peacebloom') == '' and add('Sell 40 copper') == '')
    assert(add('Gather 40 copper', { kind = 'zone', mapID = 1429, zone = 'Elwynn Forest', label = 'Elwynn Forest' }) == 'Elwynn Forest',
        'a location you chose stays the only one')
    copper.checked, peacebloom.checked = true, true
    assert(add('Gather 40 copper') == 'Wetlands, Elwynn Forest', 'checked zones count')

    ns.AddTask('Get 1 Old Cap', false, { id = 9999, name = 'Old Cap', count = 1 })
    id = task().id
    assert(labels():find('None known yet', 1, true) and spots()[1].disabled)
    W.event('LOOT_OPENED', true, false)
    assert(labels() == 'Wetlands (looted once)', 'anything on an open task is remembered: ' .. labels())
    ns.Command('Remove', id)
    MAPS[1411], UnitFactionGroup, bags = nil, nil, {}
    settle()
end)

step('when: due dates and repeats, from the menu to the reset', function()
    local Due, today = ns.Due, ns.Schedule.Today()
    assert(app:Set('showCompleted', true))
    ns.List:Open()
    ns.AddTask('Pay the guild', false)
    local all = ns.tasks:All()
    local id = all[#all].id
    ns.AddTask('Undated', false)
    all = ns.tasks:All()
    local other = all[#all].id
    local function choose(prefix, ids)
        if ids then
            ns.List:SetSelecting(true)
            for _, each in ipairs(ids) do ns.List.selected[each] = true end
            ns.List:OpenBulkMenu(UIParent)
        else
            ns.List:OpenMenu(UIParent, id)
        end
        local item = menuItem(menuItem(lastMenu, 'When'), prefix)
        assert(item, prefix)
        item.choose()
        assert(item.selected(), prefix .. ' shows as chosen')
        settle()
    end
    local function meta(taskID)
        for _, row in ipairs(ns.List.rows) do
            if row:IsShown() and row.taskID == taskID then return row.meta:IsShown() and row.meta:GetText() or '' end
        end
    end
    choose('Due today')
    assert(meta(id):find('|cff%x+Due today|r'), meta(id))
    choose('Due today', { id, other })
    assert(ns.tasks:Get(other).due == today, 'for several at once')
    ns.List:SetSelecting(false)
    ns.Command('SetWhen', other, Due.Add(today, -1))
    W.event('PLAYER_ENTERING_WORLD', true, false)
    settle()
    assert(chat[#chat]:find('Due today: 1 task. Overdue: 1 task.', 1, true), chat[#chat])
    choose(Due.Weekday(Due.Add(today, 8)) .. ', ')
    assert(ns.tasks:Get(id).due == Due.Add(today, 8), 'a date later on')

    choose('Every day')
    local repeating
    for _, row in ipairs(ns.List.rows) do if row:IsShown() and row.taskID == id then repeating = row end end
    assert(ns.tasks:Get(id).due == nil and meta(id) == '' and repeating.count:GetText() == 'Daily', repeating.count:GetText())
    ns.Command('SetDone', id, true)
    settle()
    assert(meta(id):find('Comes back at the daily reset', 1, true), meta(id))
    ns.Command('ClearCompleted', ns.CharacterKey())
    assert(ns.tasks:Get(id), 'clearing keeps what comes back')
    clock, resets.daily = clock + 3600, 86400
    W.event('PLAYER_ENTERING_WORLD', false, false)
    settle()
    assert(ns.tasks:Get(id).done == false, 'back after the reset')

    resets.daily = 2
    W.event('PLAYER_ENTERING_WORLD', false, false)
    ns.Command('SetDone', id, true)
    clock, resets.daily = clock + 7, 86395
    settle(8)
    assert(ns.tasks:Get(id).done == false, 'back at a reset while playing')
    resets.daily = nil
    ns.List:OpenMenu(UIParent, id)
    assert(not menuItem(menuItem(lastMenu, 'When'), 'Every day'), 'not offered when the game does not know the reset')
    ns.Command('Remove', id)
    ns.Command('Remove', other)
    ns.List.frame:Hide()
    settle()
end)

step('recipes: missing reagents of all tracked recipes become tasks', function()
    local before = #ns.tasks:All()
    local command
    for key, fn in pairs(SlashCmdList) do
        if key:lower():find('wanderlist', 1, true) then command = fn end
    end
    command('reagents')
    assert(chat[#chat]:find("aren't tracking any recipes", 1, true), chat[#chat])
    local function slot(itemID, count, required, reagentType)
        return { required = required ~= false, reagentType = reagentType or 1, quantityRequired = count, reagents = { { itemID = itemID } } }
    end
    local SCHEMATICS = {
        [1] = { reagentSlotSchematics = { slot(2770, 4), slot(2840, 2), slot(2841, 1, false) } },
        [2] = { reagentSlotSchematics = { slot(2770, 6), slot(4306, 3), slot(2842, 1, true, 0) } },
    }
    local names = { [2770] = 'Copper Ore', [4306] = 'Silk Cloth' }
    local requested
    C_TradeSkillUI = {
        GetRecipesTracked = function() return { 1, 2 } end,
        GetRecipeSchematic = function(recipeID) return SCHEMATICS[recipeID] end,
    }
    C_Item.GetItemNameByID = function(itemID) return names[itemID] end
    C_Item.RequestLoadItemDataByID = function(itemID) requested = itemID end
    bags = { [4306] = 3, [2770] = 5 }
    command('reagents')
    local all = ns.tasks:All()
    assert(#all == before + 1 and all[#all].text == 'Gather 10 Copper Ore', all[#all].text)
    assert(all[#all].item.count == 10, 'added up over the recipes')
    assert(requested == 2840 and chat[#chat]:find('Try again in a moment', 1, true), 'a name still loading')
    names[2840] = 'Copper Bar'
    command('reagents')
    all = ns.tasks:All()
    assert(#all == before + 2 and all[#all].text == 'Get 2 Copper Bar', all[#all].text)
    command('reagents')
    assert(#ns.tasks:All() == before + 2 and chat[#chat]:find('Nothing to add', 1, true), chat[#chat])
    ns.Command('Remove', all[#all].id)
    ns.Command('Remove', all[#all - 1].id)
    C_TradeSkillUI, bags = nil, {}
end)

step('broker feed: counts for Titan Panel and the like, only when one is there', function()
    W.event('PLAYER_ENTERING_WORLD', false, false)
    assert(ns.Launcher.feed == nil, 'no library, no feed')
    local objects = {}
    local real = LibStub
    LibStub = function(name)
        if name == 'LibDataBroker-1.1' then
            return { NewDataObject = function(_, id, object) assert(not objects[id]); objects[id] = object; return object end }
        end
    end
    W.event('PLAYER_ENTERING_WORLD', false, false)
    W.event('PLAYER_ENTERING_WORLD', false, false)
    settle()
    local feed = objects.Wanderlist
    local here, open = feed.text:match('^(%d+) here, (%d+) open$')
    assert(here, feed.text)
    ns.AddTask('Feed me', false)
    settle()
    assert(feed.text == here .. ' here, ' .. (open + 1) .. ' open', feed.text)
    local shown = ns.List.frame:IsShown()
    feed.OnClick(nil, 'LeftButton')
    assert(ns.List.frame:IsShown() ~= shown, 'clicking opens the list')
    feed.OnClick(nil, 'LeftButton')
    local all = ns.tasks:All()
    ns.Command('Remove', all[#all].id)
    LibStub = real
    settle()
end)

step('vendors: opening one remembers it, for the task menu, the search and the popup', function()
    local VIAL = { id = 3371, name = 'Empty Vial', count = 10 }
    local stock, vendorName = { 3371, 17020 }, 'Ada'
    function UnitFactionGroup() return 'Alliance', 'Alliance' end
    local unitName = UnitName
    function UnitName(unit) return unit == 'npc' and vendorName or 'Tester' end
    function GetMerchantNumItems() return #stock end
    function GetMerchantItemID(index) return stock[index] end
    C_Item.GetItemInfoInstant = function(itemID) return itemID, '', '', '', 1, itemID == 3371 and 7 or (itemID == 17020 or itemID == 5140) and 5 or 4, 0 end
    moveTo(1437, 'Menethil Harbor', 0.9, 0.9)
    zone()
    popup():Hide()
    ns.List:Open()
    local _, task = ns.AddTask('Buy 10 Empty Vial', false, VIAL)
    settle()
    local buy = menuLabel(openTaskMenu(task.id), 'Where to buy it')
    assert(buy.rows[1].label == 'Any auction house' and buy.rows[2].label == 'Any vendor that sells it (none found yet)')
    buy.rows[2].choose()
    settle()
    ns.Waypoints.Set(ns.tasks:Get(task.id))
    assert(chat[#chat]:find("You haven't opened a vendor that sells it yet", 1, true), chat[#chat])

    moveTo(1453, 'Trade District', 0.3, 0.3)
    W.event('MERCHANT_SHOW')
    settle()
    assert(WanderlistVendors.vendors['1453:Ada'].classReagents and not popup():IsShown(), 'learned, without a popup')
    vendorName, stock = 'Bo the Smith', { 25, 5140, 3371 + 1 }
    W.event('MERCHANT_SHOW')
    settle()
    buy = menuLabel(openTaskMenu(task.id), 'Where to buy it')
    assert(buy.rows[2].label == 'Any vendor that sells it (1 found)', buy.rows[2].label)
    local found = ns.Locator.Search('reagent', 5)[1]
    assert(found.name == 'Any reagent vendor' and found.detail:find('and any you open', 1, true), found.detail)
    assert(not WanderlistVendors.vendors['1453:Bo the Smith'].classReagents, 'rogue powders are not enough')

    ns.PlacePicker:Open(ns.List.frame.add, { onChoose = function() end })
    ns.PlacePicker:SetQuery('any vendor')
    assert(ns.PlacePicker.items[1] == nil or ns.PlacePicker.items[1].name ~= 'Any vendor that sells it', 'needs an item')
    ns.PlacePicker:Open(ns.List.frame.add, { item = 3371, onChoose = function() end })
    ns.PlacePicker:SetQuery('any vendor')
    assert(ns.PlacePicker.items[1].name == 'Any vendor that sells it' and ns.PlacePicker.items[1].place.item == 3371)
    ns.PlacePicker:Close()

    moveTo(1437, 'Menethil Harbor', 0.9, 0.9)
    zone()
    popup():Hide()
    moveTo(1453, 'Trade District', 0.3, 0.31)
    zone()
    assert(popup():IsShown() and (',' .. popupIDs() .. ','):find(',' .. task.id .. ',', 1, true), 'pops up at the vendor')
    popup():Hide()
    ns.Waypoints.Set(ns.tasks:Get(task.id))
    assert(mapPin.mapID == 1453 and mapPin.x == 0.3 and chat[#chat]:find('Ada, Trade District', 1, true), chat[#chat])

    ns.Command('Remove', task.id)
    ns.List.frame:Hide()
    UnitName, UnitFactionGroup, GetMerchantNumItems, GetMerchantItemID = unitName, nil, nil, nil
    settle()
end)

step('window layouts: every one shows, filters and adds tasks, in every skin', function()
    function UnitFactionGroup() return 'Alliance', 'Alliance' end
    local List = ns.List
    local before = {}
    for _, task in ipairs(ns.tasks:All()) do before[task.id] = true end
    local STORMWIND = { kind = 'zone', mapID = 1453, zone = 'Stormwind City', label = 'Stormwind City' }
    local WETLANDS = { kind = 'zone', mapID = 1437, zone = 'Wetlands', label = 'Wetlands' }
    local SILK, ORE = { id = 4306, name = 'Silk Cloth', count = 20 }, { id = 2770, name = 'Copper Ore', count = 40 }
    local function add(text, place, item) return select(2, ns.AddTask(text, place, item)).id end
    local silk = add('Buy 20 Silk Cloth', ns.Services.Place('auction'), SILK)
    local ore = add('Gather 40 Copper Ore', WETLANDS, ORE)
    local mail = add('Collect mail', ns.Services.Place('bank'))
    local maces = add('Train maces', STORMWIND)
    ns.Command('AddPlace', maces, WETLANDS)
    ns.Command('SetWhen', mail, nil, 'daily')
    bags = { [4306] = 12, [2770] = 10 }
    moveTo(1453, 'Trade District', 0.3, 0.3)
    zone()
    popup():Hide()

    List:Open()
    settle()
    local f = List.frame
    local function use(layout)
        List:OpenWindowMenu(f.more)
        menuLabel(lastMenu, layout).choose()
        settle()
    end
    local function rowOf(id)
        for _, row in ipairs(List.rows) do if row:IsShown() and row.taskID == id then return row end end
    end
    local function headers()
        local names = {}
        for _, header in ipairs(List.headers) do if header:IsShown() then names[#names + 1] = header.name:GetText() end end
        return table.concat(names, ',')
    end
    local function controlsShown()
        for _, name in ipairs({ 'input', 'add', 'location' }) do
            assert(f[name]:IsVisible(), name .. ' is hidden in ' .. List.layoutID)
        end
    end

    -- A click slides a task's card out; the list stays as it is. Another closes it.
    local function checkOpens(id)
        local row = rowOf(id)
        if not row then return end
        local tall, content = row:GetHeight(), List.scroller.content:GetHeight()
        row.scripts.OnClick(row, 'LeftButton')
        row = rowOf(id)
        assert(row.open and row:GetHeight() == tall and List.scroller.content:GetHeight() == content, List.layoutID)
        assert(cardLines() == 'Stormwind City\nWetlands\nAdd another place\nAny time', cardLines())
        row.scripts.OnClick(row, 'LeftButton')
        assert(not rowOf(id).open)
        settle()
        assert(not ns.TaskCard.clip:IsShown())
    end
    -- Select is beside the tasks, and what you can do with them right above.
    local function checkSelects()
        local first = f.select:GetPoint(1)
        f.select.scripts.OnClick(f.select, 'LeftButton')
        local above = List.scroller.scroll.anchors.TOPLEFT[2]
        assert(f.actions:IsVisible() and not f.filters:IsShown(), List.layoutID)
        assert(above == f.actions or above == f.toolbar and f.toolbar.anchors.TOPLEFT[2] == f.actions, List.layoutID)
        assert(f.select:GetPoint(1) == first and f.select.label:GetText() == 'Cancel')
        f.select.scripts.OnClick(f.select, 'LeftButton')
        assert(not f.actions:IsShown() and f.tally:IsVisible())
    end

    use('Filter')
    assert(app:Get('windowLayout') == 'filter' and f.filters:IsShown())
    List.kindTabs.tabs[2].scripts.OnClick(List.kindTabs.tabs[2])
    assert(rowOf(silk) and not rowOf(ore) and not rowOf(maces), 'only shopping')
    assert(rowOf(silk).count:GetText():find('12', 1, true) and rowOf(silk).count:GetText():find('/ 20', 1, true))
    assert(rowOf(silk).meta:GetText() == 'Any auction house', rowOf(silk).meta:GetText())
    assert(rowOf(silk).arrow:IsShown() and not rowOf(silk).open, 'the arrow is always there')
    typeInto(f.input, 'Call mom')
    assert(f.location:IsVisible() and f.add:IsEnabled())
    List:Submit(false)
    settle()
    assert(List.kind == 'all', 'the new task is on show')
    local all = ns.tasks:All()
    local mom = all[#all].id
    assert(rowOf(mom))
    checkSelects()
    -- Farming: a goal with several places shows once, in every layout.
    ns.Command('AddPlace', ore, { kind = 'zone', mapID = 1453, zone = 'Stormwind City', label = 'Stormwind City' })
    for _, choice in ipairs(List.LAYOUT_CHOICES) do
        use(choice.label)
        if choice.value == 'pages' then List:SetPage('farming') else List:SetKind('farming') end
        settle()
        local count = 0
        for _, row in ipairs(List.rows) do if row:IsShown() and row.taskID == ore then count = count + 1 end end
        assert(count == 1 and headers() == '' and rowOf(ore).bar.stat.frame[1]:IsShown(), choice.label)
        assert(rowOf(ore).meta:GetText():find('^|cff%x+Stormwind City|r, Wetlands$'), rowOf(ore).meta:GetText())
        assert(f.tally:GetText():find('to do$'), f.tally:GetText())
    end
    use('Filter')
    List:SetKind('farming')
    List:Reveal({ ore }, 'Wetlands')
    settle()
    assert(List.headerByKey['Wetlands'], 'a map marker shows it under its zone')
    ns.Command('RemovePlace', ore, 'zone:1453')
    List:SetKind('farming')
    ns.Command('SetDone', ore, true)
    assert(app:Set('showCompleted', false))
    settle()
    assert(f.empty:IsShown() and f.empty:GetText():find('Nothing to farm', 1, true), f.empty:GetText())
    assert(app:Set('showCompleted', true))
    ns.Command('SetDone', ore, false)
    settle()

    use('Here first')
    assert(f.title:GetText() == 'Stormwind City' and f.here:GetText() == 'Trade District')
    assert(rowOf(silk) and rowOf(mail) and rowOf(maces) and not rowOf(ore), 'its auction house and bank count')
    assert(plate('To do here').count:GetText() == '4' and plate('Elsewhere') and f.tally:GetText() == '', 'counted on its plate')
    assert(rowOf(maces).meta:GetText() == '+1 place' and not rowOf(maces).open)
    checkOpens(maces)
    local wetlands = List.headerByKey['Wetlands']
    wetlands.scripts.OnClick(wetlands)
    settle()
    assert(rowOf(ore) and app:Get('openedZones') == 'Wetlands')
    List:ToggleSection('Wetlands')
    settle()
    assert(not rowOf(ore) and app:Get('openedZones') == '')
    List:Reveal({ ore }, 'Wetlands')
    settle()
    assert(rowOf(ore), 'a map marker still finds its task')

    use('Side tabs')
    assert(f.tabs:IsShown() and #List.tabs == 5 and List.tabs[1].selected and f.title:GetText() == 'All tasks')
    List.tabs[2].scripts.OnClick(List.tabs[2])
    assert(List.tabs[2].selected and not List.tabs[1].selected and f.title:GetText() == 'Shopping')
    assert(headers():find('Any auction house', 1, true) and rowOf(silk).meta:GetText() == '', headers())
    assert(List.headerByKey['any:auction'].add.scripts.OnClick)
    List:AddToSection('any:auction')
    assert(List.draftPlace.service == 'auction')
    List:SetDraftPlace(nil)
    List:SetKind('farming')
    assert(rowOf(ore).bar.stat.frame[1]:IsShown() and rowOf(ore).bar.stat.fill.texCoord[2] == 0.25, 'a quarter of the way')
    resets.daily = 3600
    List:SetKind('repeating')
    assert(headers() == 'Every day' and List.headers[1].hereLabel:GetText() == 'Resets in 1 hour', List.headers[1].hereLabel:GetText())
    assert(not List.headers[1].add:IsShown(), 'nowhere to add to')

    use('Two pages')
    assert(f.nav:IsShown() and f.width == 720 and f.widthKey == 'pagesWidth')
    assert(f.title:GetText() == 'Stormwind City' and rowOf(silk) and not rowOf(ore))
    local function open(name)
        for _, row in ipairs(List.navRows) do
            if row:IsShown() and row.label:GetText() == name then row.scripts.OnClick(row) return row end
        end
        error('no page ' .. name)
    end
    assert(open('Wetlands').count:GetText() ~= '' and rowOf(ore) and rowOf(maces) and not rowOf(silk))
    typeInto(f.input, 'Fish')
    assert(List.draftPlace.zone == 'Wetlands' and f.location:GetText() == 'Wetlands', 'a new task starts with the page\'s place')
    List:Submit(false)
    settle()
    all = ns.tasks:All()
    local fish = all[#all].id
    assert(rowOf(fish) and List.page == 'place:Wetlands')
    open('Farming')
    assert(rowOf(ore).bar.stat.frame[1]:IsShown() and not rowOf(fish))
    List:Reveal({ silk }, '#anywhere')
    assert(f.title:GetText() == 'Anywhere' and rowOf(silk))
    ns.Command('Remove', silk)
    ns.Command('Remove', mail)
    for _, task in ipairs(ns.tasks:All()) do
        if not before[task.id] and task.id ~= ore and task.id ~= maces then ns.Command('Remove', task.id) end
    end
    settle()

    for _, choice in ipairs(List.LAYOUT_CHOICES) do
        use(choice.label)
        for _, theme in ipairs({ 'forever', 'seaglass', 'minimal' }) do
            assert(app:Set('theme', theme))
            settle()
        end
        f:Hide()
        List:Open()
        settle()
        assert(List.layoutID == choice.value)
        typeInto(f.input, 'Call mom')
        controlsShown()
        typeInto(f.input, '')
        assert(not f.card:IsShown())
        checkOpens(maces)
        checkSelects()
    end
    use('Filter')
    assert(f.width == 380 and f.filters:IsShown() and not (f.nav:IsShown() or f.tabs:IsShown()))
    ns.Command('Remove', ore)
    ns.Command('Remove', maces)
    f:Hide()
    if popup():IsShown() then popup():Hide() end
    bags, UnitFactionGroup = {}, nil
    settle()
end)

step("a task's card: one at a time, changed in place, beside the window", function()
    local List, Card = ns.List, ns.TaskCard
    local WETLANDS = { kind = 'zone', mapID = 1437, zone = 'Wetlands', label = 'Wetlands' }
    local first = select(2, ns.AddTask('Mend the nets', WETLANDS)).id
    local second = select(2, ns.AddTask('Paint the boat', WETLANDS)).id
    List:Open()
    settle()
    local function rowOf(id)
        for _, row in ipairs(List.rows) do if row:IsShown() and row.taskID == id then return row end end
    end
    local function click(button) button.scripts.OnClick(button, 'LeftButton') end
    click(rowOf(first))
    assert(Card.slide < 1 and Card.clip:IsVisible(), 'it slides')
    settle()
    assert(Card.slide == 1)
    click(rowOf(second))
    settle()
    assert(rowOf(second).open and not rowOf(first).open, 'opening one closes the other')
    local f = Card.frame
    assert(f.title:GetText() == 'Paint the boat' and f.waypoint.label.text == 'Set waypoint...' and not f.items:IsShown())
    assert(f.waypoint:GetWidth() == f.more:GetWidth(), 'two buttons share the width')

    clickCard('Any time')
    menuItem(lastMenu, 'Due tomorrow').choose()
    settle()
    assert(cardLines():find('Due tomorrow', 1, true) and rowOf(second).open)
    clickCard('Wetlands')
    menuItem(lastMenu, 'Change location...').choose()
    pickPlace('Stormwind City')
    settle()
    assert(rowOf(second).open and rowOf(second).sectionKey == 'Stormwind City', 'it moved, and is still open')
    assert(cardLines():find('^Stormwind City\n'), cardLines())
    click(f.more)
    menuLabel(lastMenu, 'Edit text').choose()
    assert(List.editing == second and List.frame.card:IsShown() and not Card.id, 'editing is in the task box')
    List:CancelEdit()
    settle()

    -- Ticking it, Escape, the x, and closing the window each close it.
    click(rowOf(first))
    rowOf(first).check:SetChecked(true)
    click(rowOf(first).check)
    settle()
    assert(not Card.id and not Card.clip:IsShown(), 'done, so it closes')
    ns.Command('SetDone', first, false)
    settle()
    click(rowOf(first))
    Card.clip:Hide()
    assert(not rowOf(first).open and not Card.id, 'Escape hides it')
    click(rowOf(first))
    settle()
    click(f.close)
    settle()
    assert(not Card.clip:IsShown() and List.frame:IsShown())
    click(rowOf(first))
    List.frame:Hide()
    assert(not Card.id and not Card.clip:IsShown())
    List:Open()
    settle()

    -- It goes on the side with room, past the window's own tabs, and stays on
    -- the screen when neither side has any.
    local window, screen = List.frame, UIParent:GetWidth()
    local tabs, width = Card.host and Card.host.tabs, nil
    local function sideAt(left, windowWidth)
        window.GetLeft = function() return left end
        window.GetWidth = function() return windowWidth end
        Card:ChooseSide()
        window.GetLeft, window.GetWidth = nil, nil
        return Card.side, Card.offset
    end
    click(rowOf(first))
    settle()
    width = Card.width
    local side, offset = sideAt(100, 380)
    assert(side == 'right' and offset == 0)
    side = sideAt(screen - 380, 380)
    assert(side == 'left')
    Card.host.tabs = function() return 'right', 36 end
    side = sideAt(500, 380)
    assert(side == 'left', 'away from the tabs')
    side, offset = sideAt(10, 380)
    assert(side == 'right' and offset == 36, 'or past them')
    Card.host.tabs = tabs
    side, offset = sideAt(50, screen - 100)
    local left = side == 'right' and 50 + screen - 100 + offset or 50 - offset - width
    assert(left >= 0 and left + width <= screen, 'on the screen')

    -- With animations off it's there at once.
    Card:Hide()
    assert(app:Set('animations', false))
    settle()
    click(rowOf(first))
    assert(Card.slide == 1)
    click(rowOf(first))
    assert(not Card.clip:IsShown())
    assert(app:Set('animations', true))
    ns.Command('Remove', first)
    ns.Command('Remove', second)
    List.frame:Hide()
    settle()
end)

step('ticked tasks stay a moment, then slide away to Done', function()
    local List = ns.List
    assert(app:Set('showCompleted', false))
    local ids = {}
    for index, text in ipairs({ 'Alpha', 'Bravo', 'Charlie' }) do ids[index] = select(2, ns.AddTask(text, false)).id end
    List:Open()
    settle()
    local function rowOf(id)
        for _, row in ipairs(List.rows) do if row:IsShown() and row.taskID == id then return row end end
    end
    local function drawnAt(id) return -rowOf(id).anchors.TOPLEFT[3] end
    local function tick(id)
        rowOf(id).check:SetChecked(true)
        rowOf(id).check.scripts.OnClick(rowOf(id).check)
    end
    local scroll = List.scroller.scroll
    local height = scroll.height
    scroll.height = 400
    local from = drawnAt(ids[3])
    tick(ids[1])
    W.tick(0.1)
    assert(rowOf(ids[1]) and rowOf(ids[1]).check:GetChecked() and drawnAt(ids[3]) == from, 'ticked, still in its place')
    local between = false
    for _ = 1, 20 do
        W.tick(0.05)
        local at = drawnAt(ids[3])
        if at < from and at > rowOf(ids[3]).y then between = true end
    end
    assert(between and not rowOf(ids[1]) and drawnAt(ids[3]) == rowOf(ids[3]).y, 'the rest slid up')
    -- Ticks close together are undone together.
    tick(ids[2])
    settle(1)
    local f = List.frame
    assert(f.tally:GetText() == '2 done' and f.undo:IsVisible(), f.tally:GetText())
    f.undo.scripts.OnClick(f.undo)
    settle(1)
    assert(not ns.tasks:Get(ids[1]).done and not ns.tasks:Get(ids[2]).done and rowOf(ids[1]) and drawnAt(ids[3]) == from)
    -- Scrolling finishes the slide.
    tick(ids[1])
    settle(0.4)
    W.tick(0.05)
    List.scroller.bar.onStep()
    if not rowOf(ids[1]) then assert(drawnAt(ids[3]) == rowOf(ids[3]).y) end
    scroll.height = height
    for _, id in ipairs(ids) do ns.Command('Remove', id) end
    f:Hide()
    settle()
end)

step('the new-task card: a date, the item, and the places it gets by itself', function()
    local List = ns.List
    List:Open()
    settle()
    local f = List.frame
    typeInto(f.input, 'Gather 40 Copper Ore')
    assert(f.items.value:IsVisible() and f.items.value.text == '0 of 40 in your bags', f.items.value.text)
    f.when.link.scripts.OnClick(f.when.link)
    menuItem(lastMenu, 'Every day').choose()
    assert(f.when.value.text == 'Every day')
    List:Submit(false)
    settle()
    local all = ns.tasks:All()
    local ore = all[#all]
    assert(ore.repeats == 'daily' and ore.item.count == 40 and List.draftWhen == nil and not f.card:IsShown())
    typeInto(f.input, 'Feed the cat')
    assert(f.when.value.text == 'Any time', 'the date is for one task')
    typeInto(f.input, '')
    ns.Command('Remove', ore.id)
    f:Hide()
    settle()
end)

step('farming goals: All can leave them out, and says so', function()
    local List = ns.List
    local usual, before = app:Get('windowLayout'), {}
    for _, task in ipairs(ns.tasks:All()) do before[task.id] = { done = task.done } end
    local marsh = { kind = 'zone', mapID = 1445, zone = 'Dustwallow Marsh', label = 'Dustwallow Marsh' }
    local goal = select(2, ns.AddTask('Farm Fadeleaf in the marsh', marsh)).id
    local plain = select(2, ns.AddTask('Ask Ada about the key', false)).id
    List:Open()
    settle()
    local f = List.frame
    local function shows(id)
        for _, row in ipairs(List.rows) do if row:IsShown() and row.taskID == id then return row end end
    end
    local function menuToggle()
        f.more.scripts.OnClick(f.more, 'LeftButton')
        menuItem(lastMenu, 'Show farming goals in All').choose()
        settle()
    end
    for _, layout in ipairs(List.LAYOUT_CHOICES) do
        assert(app:SetMany({ windowLayout = layout.value, farmingInAll = true, openedZones = 'Dustwallow Marsh\n#none', collapsedZones = '' }))
        settle()
        local pages = layout.value == 'pages'
        local function view(kind) if pages then List:SetPage(kind) else List:SetKind(kind) end settle() end
        view('all')
        assert(shows(goal) and shows(plain) and not f.goals:IsShown(), layout.value)
        menuToggle()
        assert(app:Get('farmingInAll') == false and not shows(goal) and shows(plain), layout.value)
        assert(not List.headerByKey['Dustwallow Marsh'], 'no empty zone')
        assert(f.goals:IsVisible() and f.goals.text:GetText() == '1 farming goal hidden', f.goals.text:GetText())
        assert(List.scroller.scroll.anchors.TOPLEFT[2] == f.goals, 'the tasks start under it')

        List:OpenSearch()
        typeInto(f.search, 'fadeleaf')
        settle()
        assert(shows(goal) and not f.goals:IsShown(), 'search finds it')
        List:CloseSearch()
        view('farming')
        assert(shows(goal) and not f.goals:IsShown(), 'Farming still lists it')

        view('all')
        typeInto(f.input, 'Farm Wildvine in the jungle')
        List:Submit(false)
        settle()
        assert(f.goals.text:GetText() == 'Added. 2 farming goals hidden', f.goals.text:GetText())
        settle(10)
        assert(f.goals.text:GetText() == '2 farming goals hidden', f.goals.text:GetText())
        local all = ns.tasks:All()
        ns.Command('Remove', all[#all].id)
        settle()

        List:Reveal({ goal }, 'Dustwallow Marsh')
        settle()
        assert(shows(goal), 'a map marker still finds it in ' .. layout.value)
        view('all')
        f.goals.show.scripts.OnClick(f.goals.show, 'LeftButton')
        settle()
        assert(app:Get('farmingInAll') == true and shows(goal) and not f.goals:IsShown())
    end

    assert(app:SetMany({ windowLayout = 'filter', farmingInAll = false, showCompleted = true }))
    settle()
    ns.Command('SetDone', goal, true)
    settle()
    assert(shows(goal) and not f.goals:IsShown(), 'a finished goal is in Done')
    ns.Command('SetDone', goal, false)
    for _, task in ipairs(ns.tasks:All()) do if task.id ~= goal then ns.Command('SetDone', task.id, true) end end
    assert(app:Set('showCompleted', false))
    settle()
    assert(f.goals:IsShown() and f.empty:GetText() == 'Only farming goals are left.', f.empty:GetText())
    assert(f.tally:GetText() == 'Nothing else to do' and f.filters:IsShown(), 'Farming is still offered')
    for id, was in pairs(before) do ns.Command('SetDone', id, was.done) end
    for _, task in ipairs(ns.tasks:All()) do if not before[task.id] then ns.Command('Remove', task.id) end end
    assert(app:SetMany({ windowLayout = usual, farmingInAll = true, openedZones = '', collapsedZones = '' }))
    settle()
end)

step('a folded zone shows the kinds of task inside, and folding moves nothing else', function()
    local List = ns.List
    local usual, ids = app:Get('windowLayout'), {}
    local vale = { kind = 'zone', mapID = 1434, zone = 'Stranglethorn Vale', label = 'Stranglethorn Vale' }
    for index, text in ipairs({ 'Buy bait', 'Farm Wildvine', 'Farm Goldthorn', 'Fish' }) do ids[index] = select(2, ns.AddTask(text, vale)).id end
    ns.Command('SetWhen', ids[4], nil, 'weekly')
    assert(app:Set('windowLayout', 'filter'))
    List:Open()
    List:SetKind('all')
    settle()
    local function header() return List.headerByKey['Stranglethorn Vale'] end
    local function kinds()
        local tips = {}
        for _, note in ipairs(header().kinds) do if note:IsShown() then tips[#tips + 1] = note.tip end end
        if header().moreKinds:IsShown() then tips[#tips + 1] = header().moreKinds.label:GetText() .. ' ' .. header().moreKinds.tip end
        return table.concat(tips, '; ')
    end
    local function placed()
        local h, at = header(), {}
        for _, part in ipairs({ h.toggle, h.name, h.count, h.hereLabel }) do
            for point, anchor in pairs(part.anchors) do at[#at + 1] = point .. ' ' .. tostring(anchor[2]) .. ' ' .. tostring(anchor[4]) .. ' ' .. tostring(anchor[5]) end
        end
        table.sort(at)
        return table.concat(at, '\n')
    end
    assert(kinds() == '', 'its rows say it while it is open')
    local open = placed()
    List:ToggleSection('Stranglethorn Vale')
    settle()
    assert(kinds() == '1 shopping task; 2 farming goals; 1 repeating task', kinds())
    assert(placed() == open, 'nothing else in the header moves')
    local tip
    GameTooltip = { SetOwner = function() end, SetText = function(_, text) tip = text end, Show = function() end, Hide = function() tip = nil end }
    point(header().kinds[1], true)
    assert(tip == '1 shopping task', tostring(tip))
    point(header().kinds[1], false)
    assert(tip == nil)
    GameTooltip = nil

    assert(app:Set('listWidth', 300))
    settle()
    assert(kinds() == '1 shopping task; +2 2 farming goals, 1 repeating task', kinds())
    header().name.GetStringWidth = function() return 1000 end
    List:Render()
    assert(kinds() == '' and header().unshownKinds == '1 shopping task, 2 farming goals, 1 repeating task')
    header().name.GetStringWidth = nil
    assert(app:Set('listWidth', 380))
    settle()
    header().kinds[1].scripts.OnClick(header().kinds[1], 'LeftButton')
    settle()
    assert(List:IsOpen('Stranglethorn Vale') and kinds() == '', 'clicking an icon opens the zone')
    List:SetKind('farming')
    List:SetKind('all')
    for _, id in ipairs(ids) do ns.Command('Remove', id) end
    assert(app:Set('windowLayout', usual))
    settle()
end)

step('done tasks: one group at the end, with a link that deletes them', function()
    local List = ns.List
    assert(app:Set('showCompleted', false))
    local ids = {}
    for index, text in ipairs({ 'One', 'Two', 'Three' }) do ids[index] = select(2, ns.AddTask(text, false)).id end
    ns.Command('SetWhen', ids[3], nil, 'daily')
    List:Open()
    settle()
    local f = List.frame
    for _, id in ipairs(ids) do ns.Command('SetDone', id, true) end
    settle()
    for _, layout in ipairs(List.LAYOUT_CHOICES) do
        assert(app:Set('windowLayout', layout.value))
        settle()
        List:Reveal({ ids[1] }, '#anywhere')
        settle()
    end
    assert(app:Set('windowLayout', 'filter'))
    settle()
    local header = List.headerByKey[List.DONE]
    local done = List.sectionByKey[List.DONE]
    assert(header:IsShown() and header.count:GetText() == tostring(#done.tasks) and not f.cleanup:IsShown())
    local bar = List.scroller.bar
    bar:SetValue(0)
    header.scripts.OnClick(header, 'LeftButton')
    settle()
    assert(bar:GetValue() > 0 and bar:GetValue() <= List.headerByKey[List.DONE].y, 'scrolled to what it opened')
    local deletable = #List.doneIDs
    local staying = #done.tasks - deletable
    assert(app:Get('showCompleted') and f.cleanup:IsShown())
    assert(f.cleanup.delete.label.text == string.format('Delete %d done', deletable))
    assert(f.cleanup.note:GetText() == (staying == 1 and '1 repeating task stays' or staying .. ' repeating tasks stay'))
    f.cleanup.delete.scripts.OnClick(f.cleanup.delete)
    settle()
    assert(not ns.tasks:Get(ids[1]) and not ns.tasks:Get(ids[2]) and ns.tasks:Get(ids[3]), 'what repeats stays')
    assert(f.undo:IsVisible() and not f.cleanup:IsShown(), 'nothing left to delete')
    f.undo.scripts.OnClick(f.undo)
    settle()
    assert(ns.tasks:Get(ids[1]) and ns.tasks:Get(ids[2]) and f.cleanup:IsShown())
    for _, id in ipairs(ids) do ns.Command('Remove', id) end
    f:Hide()
    settle()
end)

step('search: finds tasks in every layout, and leaves the list as it was', function()
    local List = ns.List
    local WETLANDS = { kind = 'zone', mapID = 1437, zone = 'Wetlands', label = 'Wetlands' }
    assert(app:Set('showCompleted', false))
    local swim = select(2, ns.AddTask('Swim | the zebra river', WETLANDS)).id
    local feed = select(2, ns.AddTask('Feed the zebra', false)).id
    local groom = select(2, ns.AddTask('Groom the zebra', false)).id
    ns.Command('SetDone', groom, true)
    List:Open()
    settle()
    local f = List.frame
    local function click(button) button.scripts.OnClick(button, 'LeftButton') end
    local function shown()
        local ids = {}
        for _, row in ipairs(List.rows) do if row:IsShown() then ids[#ids + 1] = row.taskID end end
        return table.concat(ids, ',')
    end
    local function find(text)
        typeInto(f.search, text)
        settle()
    end
    for _, layout in ipairs(List.LAYOUT_CHOICES) do
        assert(app:Set('windowLayout', layout.value))
        settle()
        if layout.value == 'pages' then List:SetPage('here') else List:SetKind('all') end
        settle()
        local before, tall = shown(), f.form:GetHeight()
        click(f.find)
        settle()
        assert(f.search:IsVisible() and f.search:HasFocus() and not f.input:IsShown() and f.form:GetHeight() == tall)
        find('zebra')
        assert(shown() == table.concat({ swim, feed, groom }, ','), layout.value .. ': ' .. shown())
        assert(f.tally:GetText() == '3 found' and f.elsewhere:GetText() == 'Done' and f.elsewhere:IsVisible())
        press(f.search, 'ESCAPE')
        settle()
        assert(not f.search:IsShown() and f.input:IsVisible() and shown() == before, layout.value .. ' is as it was')
    end
    assert(app:Set('windowLayout', 'filter'))
    settle()

    -- By place, with the words lit up and pipes still safe.
    click(f.find)
    find('zebra wet')
    assert(shown() == tostring(swim))
    local row = List.rows[1]
    assert(row.text:GetText():find('Swim || the |cff%x+zebra|r river'), row.text:GetText())
    assert(row.meta:GetText():find('^|cff%x+Wet|rlands$'), row.meta:GetText())

    -- A result works like any task: its card, and a tick that Undo takes back.
    click(row)
    assert(ns.TaskCard.id == swim)
    find('zebra')
    assert(not ns.TaskCard.id, 'typing closes it')
    row = List.rows[1]
    row.check:SetChecked(true)
    click(row.check)
    W.tick(0.1)
    assert(shown() == table.concat({ swim, feed, groom }, ','), 'it keeps its place for a moment')
    settle(1)
    assert(List.rows[1].taskID == feed and f.undo:IsVisible())
    click(f.undo)
    settle()
    assert(List.rows[1].taskID == swim)

    -- Select picks from what was found.
    click(f.select)
    click(f.selAll)
    assert(#List:SelectedIDs() == 3)
    click(f.select)

    -- Nothing found, here or anywhere.
    List:SetKind('shopping')
    settle()
    assert(f.empty:GetText() == 'No shopping tasks match "zebra".' and f.searchAll:IsVisible() and not f.select:IsShown())
    click(f.searchAll)
    settle()
    assert(f.tally:GetText() == '3 found' and not f.searchAll:IsShown())
    find('zzz')
    assert(f.empty:GetText():find('No tasks match "zzz"', 1, true) and not f.searchAll:IsShown())
    find('')
    assert(not f.empty:IsShown() and f.tally:GetText():find('to do', 1, true), 'blank shows the list')
    click(f.closeSearch)
    settle()

    -- A task being typed waits; editing one, and closing the window, end the search.
    typeInto(f.input, 'Half typed')
    click(f.find)
    settle()
    assert(not f.card:IsVisible())
    click(f.find)
    settle()
    assert(f.input:GetText() == 'Half typed' and f.card:IsVisible())
    typeInto(f.input, '')
    click(f.find)
    List:BeginEdit(feed)
    assert(f.input:IsVisible() and f.input:GetText() == 'Feed the zebra' and not List.finding)
    List:CancelEdit()
    click(f.find)
    find('zebra')
    f:Hide()
    assert(not List.finding and f.search:GetText() == '')
    for _, id in ipairs({ swim, feed, groom }) do ns.Command('Remove', id) end
    settle()
end)

step('an empty list says how to start, and filters wait for tasks to filter', function()
    local List, kept = ns.List, ns.tasks.db.tasks
    ns.tasks.db.tasks = {}
    assert(app:Set('windowLayout', 'filter'))
    List:Open()
    settle()
    local f = List.frame
    List:SetKind('all')
    assert(f.empty:IsVisible() and f.empty:GetText():find('^No tasks yet%.') and not f.filters:IsShown())
    typeInto(f.input, 'Deposit gold')
    List:Submit(false)
    settle()
    assert(not f.empty:IsShown() and #ns.tasks:All() == 1 and not f.filters:IsShown(), 'nothing to filter yet')
    ns.AddTask('Buy bread', false)
    settle()
    assert(f.filters:IsShown() and List.kindTabs.tabs[2]:IsShown() and not List.kindTabs.tabs[3]:IsShown(), 'only the kinds you have')
    for _, task in ipairs(ns.tasks:All()) do ns.Command('SetDone', task.id, true) end
    assert(app:Set('showCompleted', false))
    settle()
    assert(f.empty:GetText() == 'Everything on your list is done.')
    assert(app:Set('showCompleted', true))
    ns.tasks.db.tasks = kept
    f:Hide()
    settle()
end)

step('Escape goes back a step at a time: locations, task, then nothing typed', function()
    local List, count = ns.List, #ns.tasks:All()
    List:Open()
    settle()
    local f = List.frame
    typeInto(f.input, 'Sell the ore')
    press(f.input, 'TAB')
    typeInto(field(), 'wetl')
    press(field(), 'ESCAPE')
    assert(not ns.PlaceDropdown:IsOpen() and field():HasFocus() and field():GetText() == '')
    press(field(), 'ESCAPE')
    assert(f.input:HasFocus() and f.input:GetText() == 'Sell the ore', 'back to the task')
    press(f.input, 'ESCAPE')
    assert(f.input:GetText() == '' and not f.input:HasFocus() and not f.card:IsShown())
    assert(#ns.tasks:All() == count and f:IsShown())

    local id = select(2, ns.AddTask('Feed the cat')).id
    settle()
    List:BeginEdit(id)
    assert(f.editing:IsShown() and f.cancel:IsShown() and f.add.label:GetText() == 'Save')
    assert(not f.location:IsShown() and not f.keep:IsShown())
    typeInto(f.input, 'Feed the dog')
    f.cancel.scripts.OnClick(f.cancel, 'LeftButton')
    assert(ns.tasks:Get(id).text == 'Feed the cat' and f.input:GetText() == '' and not f.card:IsShown())
    assert( f.add.label:GetText() == 'Add')
    ns.Command('Remove', id)
    f:Hide()
    settle()
end)

step('no errors reported', function()
    assert(#W.errors == 0, 'errors: ' .. table.concat(W.errors, ' | '))
    for _, entry in ipairs(app.log:Entries()) do
        assert(entry.level ~= 'Error' and entry.level ~= 'Warn', 'log: ' .. tostring(entry.message))
    end
end)

print(string.format('%d smoke steps passed', total))
