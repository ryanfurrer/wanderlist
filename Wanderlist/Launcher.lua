-- Ways to open Wanderlist from outside its windows: a minimap button you can drag
-- around the minimap, and an entry in the minimap's addon menu (the Addon
-- Compartment, named in Wanderlist.toc; ignored by clients without one).
-- Left-click toggles the task list, Shift-click the tasks for where you are,
-- right-click opens settings. Bindings.xml offers keys for the first two, and
-- one that opens the tasks here ready to type a new one.
--
-- The minimap button uses the game's own minimap-button frame in both skins,
-- like every other addon's, so it sits in with its neighbors. The icon inside
-- is Wanderlist's logo, cut to a circle (Media\Minimap.tga).
local _, ns = ...
local app, Kit, Match = ns.app, ns.Kit, ns.Match

local Launcher = {}
ns.Launcher = Launcher

local ICON = 'Interface\\AddOns\\Wanderlist\\Media\\Minimap'

local function click(mouse)
    if mouse == 'RightButton' then
        Kit.Check(ns.options:Open())
    elseif IsShiftKeyDown and IsShiftKeyDown() then
        ns.Tracker.ToggleHere()
    else
        ns.List:Toggle()
    end
end

-- Key bindings (Bindings.xml; Key Bindings > Wanderlist).
local BINDINGS_SECTION = 'Wanderlist'
BINDING_NAME_WANDERLIST_LIST = 'Show or hide the task list'
BINDING_NAME_WANDERLIST_HERE = 'Show or hide tasks here'
BINDING_NAME_WANDERLIST_ADD_HERE = 'Add a task here'
function Wanderlist_ToggleList() ns.List:Toggle() end
function Wanderlist_ToggleHere() ns.Tracker.ToggleHere() end
function Wanderlist_AddHere() ns.Tracker.AddHere() end

-- Opens the game's Key Bindings with Wanderlist's section expanded, the way
-- the game opens its Movement keys (Blizzard_RPE_TurnStrafe.lua).
function ns.OpenKeyBindings()
    ns.options:Close()
    local category = SettingsPanel:GetCategory(Settings.KEYBINDINGS_CATEGORY_ID)
    for _, initializer in SettingsPanel:GetLayout(category):EnumerateInitializers() do
        if initializer.data.name == BINDINGS_SECTION then initializer.data.expanded = true end
    end
    Settings.OpenToCategory(Settings.KEYBINDINGS_CATEGORY_ID, BINDINGS_SECTION)
end

local function openCount()
    local count, character = 0, ns.CharacterKey()
    for _, task in ipairs(ns.tasks and ns.tasks:All() or {}) do
        if not task.done and Match.Visible(task, character) then count = count + 1 end
    end
    return count
end

local function fillTooltip(tooltip)
    tooltip:SetText('Wanderlist')
    local count = openCount()
    tooltip:AddLine(count == 1 and '1 open task' or (count .. ' open tasks'), 1, 1, 1)
    tooltip:AddLine('Left-click: task list', 0.7, 0.7, 0.7)
    tooltip:AddLine('Shift-click: tasks here', 0.7, 0.7, 0.7)
    tooltip:AddLine('Right-click: settings', 0.7, 0.7, 0.7)
end

local function showTooltip(owner, anchor)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, anchor or 'ANCHOR_LEFT')
    fillTooltip(GameTooltip)
    GameTooltip:Show()
end

local function hideTooltip()
    if GameTooltip then GameTooltip:Hide() end
end

-- Addon Compartment callbacks (named in Wanderlist.toc, so they must be globals).
function Wanderlist_OnAddonCompartmentClick(_, mouse) click(mouse) end
function Wanderlist_OnAddonCompartmentEnter(_, frame) showTooltip(frame, 'ANCHOR_LEFT') end
function Wanderlist_OnAddonCompartmentLeave() hideTooltip() end

-- Center of the button on a circle just outside the minimap's edge.
function Launcher.Place(button, angle)
    local radians = math.rad(angle)
    local radius = (Minimap:GetWidth() or 140) / 2 + 10
    button:ClearAllPoints()
    button:SetPoint('CENTER', Minimap, 'CENTER', math.cos(radians) * radius, math.sin(radians) * radius)
end

-- Angle of the cursor around the minimap's center, in degrees 0..360.
local function cursorAngle()
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    if not (mx and my and cx and cy) then return nil end
    local scale = Minimap:GetEffectiveScale()
    return math.deg(math.atan2(cy / scale - my, cx / scale - mx)) % 360
end

function Launcher:Build()
    if self.button then return self.button end
    if not Minimap then return nil end
    local b = CreateFrame('Button', 'WanderlistMinimapButton', Minimap)
    self.button = b
    b:SetSize(31, 31)
    b:SetFrameStrata('MEDIUM')
    b:SetFrameLevel(8)
    b:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
    b:RegisterForDrag('LeftButton')
    b:SetHighlightTexture('Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight')

    local background = b:CreateTexture(nil, 'BACKGROUND')
    background:SetSize(20, 20)
    background:SetTexture('Interface\\Minimap\\UI-Minimap-Background')
    background:SetPoint('TOPLEFT', 7, -5)
    local icon = b:CreateTexture(nil, 'ARTWORK')
    icon:SetSize(17, 17)
    icon:SetTexture(ICON)
    icon:SetPoint('TOPLEFT', 7, -6)
    local border = b:CreateTexture(nil, 'OVERLAY')
    border:SetSize(53, 53)
    border:SetTexture('Interface\\Minimap\\MiniMap-TrackingBorder')
    border:SetPoint('TOPLEFT')

    b:SetScript('OnClick', function(_, mouse) click(mouse) end)
    b:SetScript('OnEnter', function(button) showTooltip(button, 'ANCHOR_LEFT') end)
    b:SetScript('OnLeave', hideTooltip)
    b:SetScript('OnDragStart', function(button)
        hideTooltip()
        button:SetScript('OnUpdate', function()
            local angle = cursorAngle()
            if angle then
                button.angle = angle
                Launcher.Place(button, angle)
            end
        end)
    end)
    b:SetScript('OnDragStop', function(button)
        button:SetScript('OnUpdate', nil)
        if button.angle then Kit.Check(app:Set('minimapAngle', button.angle)) end
    end)
    return b
end

local scope = app:Scope('launcher')
scope:Watch(app:SelectSettings(function(values)
    return { shown = values.minimapButton, angle = values.minimapAngle }
end), function(values)
    local button = Launcher:Build()
    if not button then return end
    button.angle = values.angle
    Launcher.Place(button, values.angle)
    button:SetShown(values.shown)
end)

---------------------------------------------------------------- broker displays
-- Titan Panel, ChocolateBar and the like show what's registered with
-- LibDataBroker. They bring the library, so Wanderlist doesn't: without a
-- display there's nothing to feed.

local function feedText()
    return string.format('%d here, %d open', #ns.hereState:Read().ids, openCount())
end

local function feed()
    if Launcher.feed then return end
    local ok, library = pcall(function() return LibStub('LibDataBroker-1.1', true) end)
    if not (ok and library) then return end
    local made, object = pcall(library.NewDataObject, library, 'Wanderlist', {
        type = 'data source', label = 'Wanderlist', icon = ICON, text = feedText(),
        OnClick = function(_, mouse) click(mouse) end,
        OnTooltipShow = fillTooltip,
    })
    if not (made and object) then return end
    Launcher.feed = object
    local function update()
        local text = feedText()
        if object.text ~= text then object.text = text end
    end
    scope:Watch(ns.tasksState:Select(function(state) return state.revision end), update)
    scope:Watch(ns.hereState:Select(function(state) return state.ids end), update)
end

-- By now every addon that loads with the game has loaded.
app:OnReady(function() Kit.Check(scope:Event('PLAYER_ENTERING_WORLD', feed)) end)
