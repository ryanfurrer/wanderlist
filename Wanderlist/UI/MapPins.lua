-- Wanderlist on the world map and the minimap:
--   * A marker (Media/MapPin) shows places with open tasks. On a continent there's one per
--     zone; on a zone's map, one per subzone you've explored and one per spot
--     (Core/Pins.lua decides which). Point at one for its tasks; click it to
--     open the list. The minimap shows the zone you're in the same way.
--   * Alt-click the world map or the minimap to add a task there: the quick-add
--     box opens with the place filled in (Locator.PlaceAt picks it).
-- The world map gets a data provider of its own, with a click handler ahead of
-- the game's (so Alt-click doesn't also open the zone you clicked). The
-- minimap gets a click layer that only takes the mouse while Alt is held, so
-- plain clicks still ping.
local _, ns = ...
local app, Kit, Pins, Locator = ns.app, ns.Kit, ns.Pins, ns.Locator

local MapPins = {}
ns.MapPins = MapPins

-- The marker: our disc with a gold rim like the game's quest markers. On
-- hover it brightens and gets the quest markers' glow; pressed, it dips.
local PIN = 'Interface\\AddOns\\Wanderlist\\Media\\MapPin'
local GLOW = 'UI-QuestPoi-OuterGlow'
local WORLD_SIZE, MINIMAP_SIZE = 28, 18
local CLICK_PRIORITY = 100 -- the game's map pin (Ctrl-click) is 90
local MAX_TOOLTIP = 8

local scope = app:Scope('map-pins')
local world = { pins = {}, count = 0 }
local mini = { pins = {}, count = 0 }
-- For the offline tests.
MapPins._world, MapPins._minimap = world, mini

local function warn(ok, err)
    if not ok then app.log:Warn(err and err.message or tostring(err)) end
    return ok
end

local function altDown()
    return IsAltKeyDown ~= nil and IsAltKeyDown() == true
end

local function showTooltip(pin)
    if not (GameTooltip and pin.data) then return end
    GameTooltip:SetOwner(pin, 'ANCHOR_RIGHT')
    GameTooltip:SetText(Kit.Escape(pin.data.label))
    local ids = pin.data.ids
    for index, id in ipairs(ids) do
        if index > MAX_TOOLTIP then
            GameTooltip:AddLine(string.format('and %d more', #ids - MAX_TOOLTIP), 0.7, 0.7, 0.7)
            break
        end
        local task = ns.tasks and ns.tasks:Get(id)
        if task then GameTooltip:AddLine(Kit.Escape(task.text), 1, 1, 1, true) end
    end
    GameTooltip:AddLine('Click to open Wanderlist', 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

local function setPressed(pin, down)
    local icon = pin.icon
    icon:ClearAllPoints()
    if down then
        icon:SetPoint('TOPLEFT', pin, 'TOPLEFT', 1, -1)
        icon:SetPoint('BOTTOMRIGHT', pin, 'BOTTOMRIGHT', 1, -1)
        icon:SetVertexColor(0.8, 0.8, 0.8)
    else
        icon:SetAllPoints()
        icon:SetVertexColor(1, 1, 1)
    end
    pin.pressed = down
end

local function newPin(parent, size)
    local pin = CreateFrame('Button', nil, parent)
    pin:SetSize(size, size)
    pin:EnableMouse(true)
    pin:RegisterForClicks('LeftButtonUp')
    pin.icon = pin:CreateTexture(nil, 'ARTWORK')
    pin.icon:SetTexture(PIN)
    setPressed(pin, false)
    pin:SetHighlightTexture(PIN, 'ADD')
    local highlight = pin.GetHighlightTexture and pin:GetHighlightTexture()
    if highlight then highlight:SetAlpha(0.3) end
    if Kit.FirstAtlas({ GLOW }) then
        local glow = pin:CreateTexture(nil, 'BACKGROUND')
        if pcall(glow.SetAtlas, glow, GLOW) then
            glow:SetBlendMode('ADD')
            glow:SetSize(size * 2, size * 2)
            glow:SetPoint('CENTER')
            glow:Hide()
            pin.glow = glow
        end
    end
    pin:SetScript('OnEnter', function(self)
        if self.glow then self.glow:Show() end
        showTooltip(self)
    end)
    pin:SetScript('OnLeave', function(self)
        if self.glow then self.glow:Hide() end
        setPressed(self, false)
        if GameTooltip then GameTooltip:Hide() end
    end)
    pin:SetScript('OnMouseDown', function(self) setPressed(self, true) end)
    pin:SetScript('OnMouseUp', function(self) setPressed(self, false) end)
    pin:SetScript('OnClick', function() ns.List:Open() end)
    pin:Hide()
    return pin
end

-- Fills `set` with a pin per item in `data` (making more pins as needed) and
-- hides the rest.
local function fill(set, parent, size, data)
    for index, item in ipairs(data) do
        local pin = set.pins[index]
        if not pin then
            pin = newPin(parent, size)
            set.pins[index] = pin
        end
        pin.data = item
    end
    for index = #data + 1, #set.pins do
        set.pins[index]:Hide()
        set.pins[index].data = nil
    end
    set.count = #data
end

local function hideAll(set)
    for _, pin in ipairs(set.pins) do pin:Hide() end
    set.count = 0
end

-- Map lookups for Pins.ForMap on mapID. Subzones are only looked up (which
-- samples the map) when a subzone task needs one.
local function lookupFor(mapID, withChildren)
    return {
        childCenter = withChildren and function(child) return Locator.CenterOn(child, mapID) end or nil,
        subzoneCenter = function(name)
            local found = Locator.Subzones(mapID)[name]
            if found then return found[1], found[2] end
        end,
        spotOn = function(place) return Locator.SpotOn(place, mapID) end,
    }
end

local function openTasks()
    if not ns.tasks then return {} end
    return ns.tasks:All()
end

---------------------------------------------------------------- world map
local function worldMap()
    local provider = world.provider
    return provider and (provider.GetMap and provider:GetMap() or provider.owningMap)
end

-- Pins keep their size at any zoom, like the game's: scaled against the
-- canvas, and placed in their own (scaled) units.
function MapPins.PlaceWorldPins()
    local map = worldMap()
    if not map or world.count == 0 then return end
    local canvas = map:GetCanvas()
    local width, height = canvas:GetWidth(), canvas:GetHeight()
    local scale = 1 / (map:GetCanvasScale() or 1)
    if map.GetGlobalPinScale then scale = scale * (map:GetGlobalPinScale() or 1) end
    local level
    if map.GetPinFrameLevelsManager then
        local ok, value = pcall(function()
            return map:GetPinFrameLevelsManager():GetValidFrameLevel('PIN_FRAME_LEVEL_AREA_POI')
        end)
        if ok and type(value) == 'number' then level = value end
    end
    level = level or (canvas:GetFrameLevel() + 10)
    for index = 1, world.count do
        local pin = world.pins[index]
        pin:SetScale(scale)
        pin:SetFrameLevel(level)
        pin:ClearAllPoints()
        pin:SetPoint('CENTER', canvas, 'TOPLEFT', pin.data.x * width / scale, -pin.data.y * height / scale)
        pin:Show()
    end
end

function MapPins.RefreshWorldMap()
    local map = worldMap()
    hideAll(world)
    if not map or not app:Get('mapIcons') then return end
    local mapID = map:GetMapID()
    if not mapID then return end
    local data = Pins.ForMap(openTasks(), ns.CharacterKey(), mapID, lookupFor(mapID, true))
    fill(world, map:GetCanvas(), WORLD_SIZE, data)
    MapPins.PlaceWorldPins()
end

-- Alt-click on the world map: add a task for the place clicked.
function MapPins.WorldMapClick(map, button, x, y)
    if button ~= 'LeftButton' or not altDown() or not app:Get('mapClickAdd') then return false end
    local place, err = Locator.PlaceAt(map:GetMapID(), x, y, app:Get('spotRadius'))
    if place then ns.QuickAdd:Open(place) else ns.Notify(err) end
    return true
end

function MapPins.AttachWorldMap()
    if world.provider then return true end
    if not (WorldMapFrame and WorldMapFrame.AddDataProvider and MapCanvasDataProviderMixin and CreateFromMixins) then
        return false
    end
    local provider = CreateFromMixins(MapCanvasDataProviderMixin)
    function provider:OnAdded(map)
        MapCanvasDataProviderMixin.OnAdded(self, map)
        self.onClick = self.onClick or function(_, button, x, y) return MapPins.WorldMapClick(map, button, x, y) end
        map:AddCanvasClickHandler(self.onClick, CLICK_PRIORITY)
    end
    function provider:OnRemoved(map)
        map:RemoveCanvasClickHandler(self.onClick, CLICK_PRIORITY)
        MapCanvasDataProviderMixin.OnRemoved(self, map)
    end
    function provider:RemoveAllData() hideAll(world) end
    function provider:RefreshAllData() MapPins.RefreshWorldMap() end
    function provider:OnCanvasScaleChanged() MapPins.PlaceWorldPins() end
    function provider:OnCanvasSizeChanged() MapPins.PlaceWorldPins() end
    world.provider = provider
    WorldMapFrame:AddDataProvider(provider)
    return true
end

local function refreshWorldMapIfShown()
    if worldMap() and WorldMapFrame:IsShown() then MapPins.RefreshWorldMap() end
end

---------------------------------------------------------------- minimap
local function minimapRadiusUnits()
    return (Minimap:GetWidth() or 0) / 2
end

function MapPins.PlaceMinimapPins()
    if mini.count == 0 then return end
    local view = Locator.MinimapView()
    if not view or view.mapID ~= mini.mapID then
        for index = 1, mini.count do mini.pins[index]:Hide() end
        -- A new zone: the next refresh picks its tasks.
        if view then warn(scope:After(0, 'minimap-refresh', MapPins.RefreshMinimap)) end
        return
    end
    local perYard = minimapRadiusUnits() / view.radius
    for index = 1, mini.count do
        local pin = mini.pins[index]
        local right, up = Pins.MinimapOffset(view, pin.data.x, pin.data.y)
        if Pins.OnMinimap(view, right, up) then
            pin:ClearAllPoints()
            pin:SetPoint('CENTER', Minimap, 'CENTER', right * perYard, up * perYard)
            pin:Show()
        else
            pin:Hide()
        end
    end
end

-- Picks the pins for the zone you're in. While there are any, they follow
-- the minimap ten times a second.
function MapPins.RefreshMinimap()
    hideAll(mini)
    local here = Minimap and app:Get('minimapIcons') and Locator.Here()
    local data = {}
    if here then
        mini.mapID = here.zoneMapID
        data = Pins.ForMap(openTasks(), ns.CharacterKey(), here.zoneMapID, lookupFor(here.zoneMapID, false))
        fill(mini, Minimap, MINIMAP_SIZE, data)
        for index = 1, mini.count do mini.pins[index]:SetFrameLevel(Minimap:GetFrameLevel() + 5) end
    end
    if #data > 0 and not mini.ticker then
        local ok, handle = scope:Every(0.1, 'minimap', MapPins.PlaceMinimapPins)
        if warn(ok, handle) then mini.ticker = handle end
    elseif #data == 0 and mini.ticker then
        mini.ticker:Cancel()
        mini.ticker = nil
    end
    MapPins.PlaceMinimapPins()
end

-- Alt-click on the minimap: the point under the cursor, on your zone's map.
function MapPins.MinimapClick()
    local view = Locator.MinimapView()
    if not view then
        ns.Notify("Your position isn't available here, so Wanderlist can't tell where you clicked.")
        return
    end
    local cursorX, cursorY = GetCursorPosition()
    local centerX, centerY = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    if not (cursorX and centerX and scale and scale > 0) then return end
    local perYard = minimapRadiusUnits() / view.radius
    local right = (cursorX / scale - centerX) / perYard
    local up = (cursorY / scale - centerY) / perYard
    if not Pins.OnMinimap(view, right, up) then return end
    local x, y = Pins.MinimapPoint(view, right, up)
    if x < 0 or x > 1 or y < 0 or y > 1 then return end
    local place, err = Locator.PlaceAt(view.mapID, x, y, app:Get('spotRadius'))
    if place then ns.QuickAdd:Open(place) else ns.Notify(err) end
end

-- The click layer takes the mouse only while Alt is down.
function MapPins.UpdateMinimapClicks()
    if mini.overlay then mini.overlay:EnableMouse(altDown() and app:Get('mapClickAdd') == true) end
end

function MapPins.AttachMinimap()
    if mini.overlay or not Minimap then return end
    local overlay = CreateFrame('Button', 'WanderlistMinimapClicks', Minimap)
    overlay:SetAllPoints(Minimap)
    -- Under the task pins (+5) and the minimap buttons.
    overlay:SetFrameLevel(Minimap:GetFrameLevel() + 2)
    overlay:RegisterForClicks('LeftButtonUp')
    overlay:SetScript('OnClick', function()
        if altDown() then MapPins.MinimapClick() else MapPins.UpdateMinimapClicks() end
    end)
    -- If the game missed Alt coming back up (you switched windows, say),
    -- let go of the mouse as soon as it's pointed at.
    overlay:SetScript('OnEnter', MapPins.UpdateMinimapClicks)
    overlay:EnableMouse(false)
    mini.overlay = overlay
end

---------------------------------------------------------------- wiring
app:OnReady(function()
    MapPins.AttachMinimap()
    if not MapPins.AttachWorldMap() then
        -- On clients that load the world map later.
        warn(scope:Event('ADDON_LOADED', function(name)
            if name == 'Blizzard_WorldMap' then MapPins.AttachWorldMap() end
        end))
    end
    warn(scope:Event('MODIFIER_STATE_CHANGED', MapPins.UpdateMinimapClicks))
    warn(scope:Event('MAP_EXPLORATION_UPDATED', function()
        Locator.ForgetExplored()
        refreshWorldMapIfShown()
        MapPins.RefreshMinimap()
    end))
    local function refresh()
        refreshWorldMapIfShown()
        MapPins.RefreshMinimap()
    end
    scope:Watch(ns.tasksState:Select(function(state) return state.revision end), refresh)
    scope:Watch(ns.hereState:Select(function(state) return state.zoneMapID end), function() MapPins.RefreshMinimap() end)
    scope:Watch(app:SelectSettings(function(values)
        return { map = values.mapIcons, minimap = values.minimapIcons, click = values.mapClickAdd }
    end), function()
        refresh()
        MapPins.UpdateMinimapClicks()
    end)
end)
