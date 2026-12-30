-- Wanderlist on the world map and the minimap:
--   * A marker (Media/MapPin) shows places with open tasks. On a continent
--     there's one per zone; on a zone's map, one per subzone you've explored
--     and one per spot (Core/Pins.lua decides which). Point at one for its
--     tasks; click it to open the list at that zone's section. The minimap
--     shows the zone you're in the same way.
--   * Where a quest's task sits on the game's own quest icon (its turn-in),
--     it gets a small badge on that icon's corner instead, which lets the
--     mouse through to the game's icon.
--   * Alt-click the world map or the minimap to add a task there: the quick-add
--     box opens with the place filled in (Locator.PlaceAt picks it).
-- The world map gets a data provider of its own, with a click handler ahead of
-- the game's (so Alt-click doesn't also open the zone you clicked). The
-- minimap gets a click layer that only takes the mouse while Alt is held over
-- it, so plain clicks still ping. While it does, it rises a frame strata above
-- the minimap's, over whatever a minimap addon (EllesmereUI, say) lays on top.
-- Square and other minimap shapes come from GetMinimapShape, the convention
-- minimap addons follow. With OpenMap's stitched map, see OpenMap.lua.
local _, ns = ...
local app, Kit, Pins, Places, Locator, OpenMap = ns.app, ns.Kit, ns.Pins, ns.Places, ns.Locator, ns.OpenMap

local MapPins = {}
ns.MapPins = MapPins

-- The marker: our disc with a gold rim like the game's quest markers. On
-- hover it brightens and gets the quest markers' glow; pressed, it dips.
local PIN = 'Interface\\AddOns\\Wanderlist\\Media\\MapPin'
local GLOW = 'UI-QuestPoi-OuterGlow'
-- Marker and badge sizes, and how far a badge sits up and right of the
-- quest icon's middle (about the icon's corner).
local SIZES = {
    world = { marker = 28, badge = 12, offset = 9 },
    minimap = { marker = 18, badge = 9, offset = 6 },
}
local CLICK_PRIORITY = 100 -- the game's map pin (Ctrl-click) is 90
local MAX_TOOLTIP = 8
-- With OpenMap: zones within this many half-views of the view get icons
-- (so they're there before you pan to them), and a zone at least this wide
-- a part of the view shows its subzones and spots; narrower, one icon.
local VIEW_NEAR, DETAIL = 1.5, 0.35

local scope = app:Scope('map-pins')
local world = { pins = {}, count = 0, sizes = SIZES.world }
local mini = { pins = {}, count = 0, sizes = SIZES.minimap }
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
    GameTooltip:AddLine('Click to show them in Wanderlist', 0.7, 0.7, 0.7)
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

local function newPin(parent)
    local pin = CreateFrame('Button', nil, parent)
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
    pin:SetScript('OnClick', function(self)
        if self.data then ns.List:Reveal(self.data.ids, self.data.section) end
    end)
    pin:Hide()
    return pin
end

-- A marker, or a badge on a quest's icon: smaller, and the mouse goes
-- through it to the game's icon.
local function shape(pin, kind, sizes)
    local badge = kind == 'quest'
    local size = badge and sizes.badge or sizes.marker
    pin:SetSize(size, size)
    pin:EnableMouse(not badge)
    pin.offset = badge and sizes.offset or 0
    if pin.glow then
        pin.glow:SetSize(size * 2, size * 2)
        pin.glow:Hide()
    end
end

-- Fills `set` with a pin per item in `data` (making more pins as needed) and
-- hides the rest.
local function fill(set, parent, data)
    for index, item in ipairs(data) do
        local pin = set.pins[index]
        if not pin then
            pin = newPin(parent)
            set.pins[index] = pin
        end
        pin.data = item
        shape(pin, item.kind, set.sizes)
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
        faction = Locator.Faction(),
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
    -- Over OpenMap's art, which takes a range of levels on the canvas.
    local artTop = OpenMap.Stitched() and OpenMap.ArtTop()
    if artTop and artTop >= level then level = artTop + 1 end
    for index = 1, world.count do
        local pin = world.pins[index]
        pin:SetScale(scale)
        pin:SetFrameLevel(level)
        pin:ClearAllPoints()
        pin:SetPoint('CENTER', canvas, 'TOPLEFT',
            pin.data.x * width / scale + pin.offset, -pin.data.y * height / scale + pin.offset)
        pin:Show()
    end
end

-- On OpenMap's stitched map the map underneath (host) trails the view, so
-- icons are picked from the view itself: every zone with tasks near it, in
-- detail (subzones and spots) when it's big in the view, else one icon at
-- its middle. In detail, tasks with no point of their own (the whole zone,
-- or a subzone not explored yet) keep the icon at its middle, so nothing
-- vanishes as you zoom in. All placed on host through OpenMap's positions.

-- The view on host: { left, right, top, bottom } in host's 0..1 units, or
-- nil before OpenMap has a view.
local function stitchedView(map, host)
    local cx, cy = OpenMap.ViewCenter(host)
    local container = map.GetCanvasContainer and map:GetCanvasContainer() or map.ScrollContainer
    local canvas, scale = map:GetCanvas(), map:GetCanvasScale() or 1
    if not (cx and container and scale > 0) then return nil end
    local width, height = canvas:GetWidth() or 0, canvas:GetHeight() or 0
    if width <= 0 or height <= 0 then return nil end
    local halfX = (container:GetWidth() or 0) / scale / width / 2
    local halfY = (container:GetHeight() or 0) / scale / height / 2
    if halfX <= 0 or halfY <= 0 then return nil end
    return { left = cx - halfX, right = cx + halfX, top = cy - halfY, bottom = cy + halfY }
end

-- A zone's own icons: its subzones and spots, on its own map.
local function zoneLookup(mapID)
    local lookup = lookupFor(mapID, false)
    lookup.spotOn = function(place)
        if place.mapID == mapID then return place.x, place.y end
    end
    return lookup
end

function MapPins.StitchedPins(host, map)
    local tasks, character = openTasks(), ns.CharacterKey()
    local view = map and stitchedView(map, host)
    local nearX = view and (view.right - view.left) / 2 * VIEW_NEAR
    local nearY = view and (view.bottom - view.top) / 2 * VIEW_NEAR
    local data, zones, seen, overview, placed = {}, {}, {}, {}, {}
    local report = { host = host, view = view, scale = map and map:GetCanvasScale(), zones = {} }
    MapPins._stitched = report
    local function addZone(mapID)
        if mapID and not seen[mapID] then
            seen[mapID] = true
            zones[#zones + 1] = mapID
        end
    end
    for _, task in ipairs(tasks) do
        for _, location in ipairs(task.done and {} or Places.Of(task)) do
            addZone(location.place.mapID)
            for _, spot in ipairs(ns.Services.Spots(location.place, Locator.Faction())) do addZone(spot.mapID) end
        end
    end
    for _, mapID in ipairs(zones) do
        local left, top = OpenMap.Convert(mapID, 0, 0, host)
        local right, bottom = OpenMap.Convert(mapID, 1, 1, host)
        local near = left and right and (not view or (
            right >= view.left - nearX and left <= view.right + nearX
            and bottom >= view.top - nearY and top <= view.bottom + nearY))
        local note = { mapID = mapID, near = near and true or false, pins = 0 }
        report.zones[#report.zones + 1] = note
        if near then
            local detail
            if view then
                detail = (right - left) >= DETAIL * (view.right - view.left)
            else
                -- No view yet: as the map underneath would show it (a city
                -- inside it gets one icon).
                detail = mapID == host or (Locator.IsZoneMap(host) and Locator.CenterOn(mapID, host) == nil)
            end
            if detail then
                for _, pin in ipairs(Pins.ForMap(tasks, character, mapID, zoneLookup(mapID))) do
                    local x, y = OpenMap.Convert(mapID, pin.x, pin.y, host)
                    if x then
                        pin.x, pin.y, pin.key = x, y, mapID .. ':' .. pin.key
                        data[#data + 1] = pin
                        note.pins = note.pins + 1
                        for id, keys in pairs(pin.shows) do
                            placed[id] = placed[id] or {}
                            for key in pairs(keys) do placed[id][key] = true end
                        end
                    end
                end
            end
            note.detail = detail and true or false
            overview[mapID] = true
        end
    end
    -- The rest (zones small in the view, and tasks with no point of their
    -- own): one icon per zone, at its middle.
    local zoneTasks = {}
    for _, task in ipairs(tasks) do
        for _, location in ipairs(Places.Of(task)) do
            local place = location.place
            if place.mapID and overview[place.mapID] and not (placed[task.id] and placed[task.id][Places.Key(place)]) then
                zoneTasks[#zoneTasks + 1] = { id = task.id, done = task.done, owner = task.owner, quest = task.quest, place = place }
            end
        end
    end
    for _, pin in ipairs(Pins.ForMap(zoneTasks, character, false, {
        childCenter = function(child) return OpenMap.Convert(child, 0.5, 0.5, host) end,
    })) do
        data[#data + 1] = pin
    end
    return data
end

function MapPins.RefreshWorldMap()
    local map = worldMap()
    hideAll(world)
    if not map or not app:Get('mapIcons') then return end
    local mapID = map:GetMapID()
    if not mapID then return end
    local data
    if OpenMap.Stitched() then
        data = MapPins.StitchedPins(mapID, map)
    else
        data = Pins.ForMap(openTasks(), ns.CharacterKey(), mapID, lookupFor(mapID, true))
    end
    fill(world, map:GetCanvas(), data)
    MapPins.PlaceWorldPins()
end

-- Alt-click on the world map: add a task for the place clicked.
function MapPins.WorldMapClick(map, button, x, y)
    if button ~= 'LeftButton' or not altDown() or not app:Get('mapClickAdd') then return false end
    local mapID = map:GetMapID()
    local place, err
    if OpenMap.Stitched() then
        -- The map underneath may not be the zone clicked: ask OpenMap.
        local clicked, cx, cy = OpenMap.CursorPoint()
        if not clicked then
            err = 'Alt-click inside a zone to add a task there.'
        elseif Locator.IsZoneMap(mapID) then
            place, err = Locator.PlaceAt(clicked, cx, cy, app:Get('spotRadius'))
        else
            place = Locator.ZonePlaceOf(clicked)
            if not place then err = 'Alt-click inside a zone to add a task there.' end
        end
    else
        place, err = Locator.PlaceAt(mapID, x, y, app:Get('spotRadius'))
    end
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

-- The minimap's shape (a minimap addon may make it square) and its height
-- over its width, for Pins.OnMinimap.
local function minimapShape()
    local shape
    if type(GetMinimapShape) == 'function' then
        local ok, value = pcall(GetMinimapShape)
        if ok and type(value) == 'string' then shape = value end
    end
    local width, height = Minimap:GetWidth() or 0, Minimap:GetHeight() or 0
    return shape or 'ROUND', (width > 0 and height > 0) and height / width or 1
end
MapPins.MinimapShape = minimapShape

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
    local shape, aspect = minimapShape()
    for index = 1, mini.count do
        local pin = mini.pins[index]
        local right, up = Pins.MinimapOffset(view, pin.data.x, pin.data.y)
        if Pins.OnMinimap(view, right, up, shape, aspect) then
            pin:ClearAllPoints()
            pin:SetPoint('CENTER', Minimap, 'CENTER', right * perYard + pin.offset, up * perYard + pin.offset)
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
    if here and here.zoneMapID then
        mini.mapID = here.zoneMapID
        data = Pins.ForMap(openTasks(), ns.CharacterKey(), here.zoneMapID, lookupFor(here.zoneMapID, false))
        fill(mini, Minimap, data)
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
    if not Pins.OnMinimap(view, right, up, minimapShape()) then return end
    local x, y = Pins.MinimapPoint(view, right, up)
    if x < 0 or x > 1 or y < 0 or y > 1 then
        ns.Notify("That's past the edge of this zone's map.")
        return
    end
    local place, err = Locator.PlaceAt(view.mapID, x, y, app:Get('spotRadius'))
    if place then ns.QuickAdd:Open(place) else ns.Notify(err) end
end

-- The frame strata one above the minimap's.
local STRATA = { 'BACKGROUND', 'LOW', 'MEDIUM', 'HIGH', 'DIALOG', 'FULLSCREEN', 'FULLSCREEN_DIALOG', 'TOOLTIP' }
local function strataAbove(strata)
    for index, name in ipairs(STRATA) do
        if name == strata then return STRATA[math.min(index + 1, #STRATA)] end
    end
    return 'MEDIUM'
end

-- The click layer takes the mouse only while Alt is down over the minimap,
-- and then sits a strata above it, over any minimap addon's frames.
function MapPins.UpdateMinimapClicks()
    local overlay = mini.overlay
    if not overlay then return end
    local over = Minimap.IsMouseOver == nil or Minimap:IsMouseOver()
    local take = altDown() and app:Get('mapClickAdd') == true and over
    if take == overlay.taking then return end
    overlay.taking = take
    if take and Minimap.GetFrameStrata then
        overlay:SetFrameStrata(strataAbove(Minimap:GetFrameStrata()))
    elseif Minimap.GetFrameStrata then
        overlay:SetFrameStrata(Minimap:GetFrameStrata())
        overlay:SetFrameLevel(Minimap:GetFrameLevel() + 2)
    end
    overlay:EnableMouse(take)
end

-- For /wl mapdebug: the click layer's state, and the last Alt-click the
-- minimap got instead of it (with what was under the cursor then).
function MapPins.MinimapReport()
    local overlay = mini.overlay
    local shape, aspect = minimapShape()
    local report = {
        shape = shape, aspect = aspect,
        taking = overlay and overlay.taking or false,
        strata = overlay and overlay.GetFrameStrata and overlay:GetFrameStrata() or '?',
        minimapStrata = Minimap.GetFrameStrata and Minimap:GetFrameStrata() or '?',
        missed = mini.missed,
    }
    return report
end

-- What's under the cursor, by name (for the report).
local function underCursor()
    local names = {}
    local foci = type(GetMouseFoci) == 'function' and GetMouseFoci() or nil
    if type(foci) ~= 'table' and type(GetMouseFocus) == 'function' then foci = { GetMouseFocus() } end
    for _, frame in ipairs(foci or {}) do
        local ok, name = pcall(frame.GetDebugName or frame.GetName, frame)
        names[#names + 1] = ok and tostring(name) or '?'
    end
    return table.concat(names, ', ')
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
    overlay:SetScript('OnLeave', MapPins.UpdateMinimapClicks)
    overlay:EnableMouse(false)
    overlay.taking = false
    mini.overlay = overlay
    -- Alt is checked while the cursor is over the minimap too, not only when
    -- the game reports a modifier change (MODIFIER_STATE_CHANGED).
    local watch = CreateFrame('Frame', nil, Minimap)
    local since = 0
    watch:SetScript('OnUpdate', function(_, elapsed)
        since = since + (elapsed or 0)
        if since < 0.05 then return end
        since = 0
        MapPins.UpdateMinimapClicks()
    end)
    mini.watch = watch
    -- If the minimap still gets an Alt-click (something sits over the click
    -- layer even so), add the task anyway (the game pings as well) and note
    -- it for /wl mapdebug.
    if Minimap.HookScript then
        Minimap:HookScript('OnMouseUp', function(_, button)
            if button ~= 'LeftButton' or not altDown() or app:Get('mapClickAdd') ~= true then return end
            mini.missed = { under = underCursor(), taking = overlay.taking }
            MapPins.MinimapClick()
        end)
    end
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
    -- OpenMap: redo the icons when its map comes or goes, and as its view
    -- moves (a few times a second), so zones coming into view get theirs
    -- without waiting for the map underneath to change.
    OpenMap.Watch(refreshWorldMapIfShown, refreshWorldMapIfShown)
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
