-- The card for one task. A click on a task, in the list or the popup, slides it
-- out from that window's side, so the tasks themselves never move:
--   Farm 20 Fadeleaf                 x
--   In your bags
--   6 of 20
--   =======-------------
--   Where
--   Arathi Highlands                 >
--   Badlands                         >
--   Also found in Feralas          Add
--   Add another place                +
--   When
--   Any time                         >
--   [ Set waypoint ]  [    More    ]
-- One card is open at a time. It hangs off its window, so it moves, scales and
-- closes with it. The menus are the list's (UI/ListWindow.lua).
local _, ns = ...
local app, Kit, Places, TaskRow = ns.app, ns.Kit, ns.Places, ns.TaskRow

local Card = { values = {}, labels = {}, slide = 0 }
ns.TaskCard = Card

local PAD = Kit.PAD
-- At the default text size; larger text gets a wider card.
local WIDTH, MAX_WIDTH = 264, 360
-- How far under its window's top the card hangs, and from the screen's edges.
local TOP, MARGIN = 26, 8
local GROUP_GAP, LABEL_GAP, VALUE_PAD, VALUE_INSET = 14, 3, 5, 4
local ICON, BUTTON, BUTTON_GAP = 12, 24, 6
local CARD_BAR_GAP = 6
local SLIDE, SWAP = 0.2, 0.16
local HOVER_ALPHA = 0.08

function Card:Build()
    if self.frame then return self.frame end
    -- Clips the card while it slides, and the border on the side it joins.
    local clip = CreateFrame('Frame', 'WanderlistTaskCard', UIParent)
    self.clip = clip
    clip:Hide()
    clip:SetClipsChildren(true)
    Kit.SetEscapeCloses('WanderlistTaskCard', true)

    local f = CreateFrame('Frame', nil, clip, 'BackdropTemplate')
    self.frame = f
    f:EnableMouse(true)
    Kit.Dialog(f)
    local content = CreateFrame('Frame', nil, f)
    self.content = content
    content:SetClipsChildren(true)

    f.close = Kit.Button(content, {
        label = 'X', icon = Kit.ICONS.close, variant = 'ghost', size = 'icon', closes = true, onClick = function() self:Close() end,
    })
    f.title = Kit.Text(content, 'heading', 'text')
    f.title:SetWordWrap(true)
    f.items = Kit.Text(content, 'body', 'text')
    f.bar = TaskRow.ProgressBar(content)
    f.waypoint = Kit.Button(content, {
        label = 'Set waypoint', onClick = function(button) ns.List:SetWaypoint(button, self.id) end,
    })
    f.more = Kit.Button(content, {
        label = 'More', variant = 'secondary',
        onClick = function(button) ns.List:OpenMenu(button, self.id, self.host.popup) end,
    })
    clip:HookScript('OnHide', function() self:Deactivate() end)
    return f
end

---------------------------------------------------------------- its parts

-- role: its color, when it isn't what a value is.
function Card:Label(index, text, role)
    local label = self.labels[index] or Kit.Text(self.content, 'muted', 'label')
    self.labels[index] = label
    Kit.Paint(label, role or 'label')
    label:SetText(text)
    label:Show()
    return label
end

-- A value that opens what changes it: the whole line is the button.
function Card:Value(index)
    local value = self.values[index]
    if value then return value end
    value = CreateFrame('Button', nil, self.content)
    value:RegisterForClicks('LeftButtonUp')
    value.band = value:CreateTexture(nil, 'BACKGROUND')
    Kit.Tint(value.band, 'hover', 0)
    value.band:SetAllPoints(value)
    value.text = Kit.Text(value, 'body', 'text')
    value.text:SetPoint('TOPLEFT', VALUE_INSET, -VALUE_PAD)
    value.text:SetWordWrap(true)
    value.icon = Kit.Icon(value, ICON, 'muted')
    value.icon:SetPoint('RIGHT', -VALUE_INSET, 0)
    value.action = Kit.Text(value, 'body', 'accent')
    value.action:SetPoint('TOPRIGHT', -VALUE_INSET, -VALUE_PAD)
    local function paint(hovered)
        Kit.Hover(value.band, hovered, HOVER_ALPHA)
        Kit.Paint(value.icon.texture, hovered and 'text' or 'muted')
        Kit.Paint(value.icon.label, hovered and 'text' or 'muted')
        Kit.Paint(value.action, hovered and 'text' or 'accent')
    end
    value:SetScript('OnEnter', function() paint(true) end)
    value:SetScript('OnLeave', function() paint(false) end)
    value:SetScript('OnClick', function(button) button.onClick(button) end)
    self.values[index] = value
    return value
end

local function addPlaceMenu(owner, id)
    local task = ns.tasks:Get(id)
    if not task then return end
    if not task.item then return ns.List:AddPlace(owner, id) end
    Kit.Menu(owner, function(root)
        ns.List:AddBuyingItems(root, task)
        ns.List:AddFarmingItems(root, task)
        root:CreateButton('Another place...', function() ns.List:AddPlace(owner, id) end)
    end)
end

-- What the card says about a task: { label, { { text, icon? or action?, onClick }, ... } }.
-- action: a word in place of the icon, for a line that does something at once.
local function groupsFor(task)
    local id, where = task.id, {}
    for _, location in ipairs(Places.Of(task)) do
        local key = Places.Key(location.place)
        where[#where + 1] = {
            text = Kit.Escape(location.place.label), onClick = function(owner) ns.List:OpenPlaceMenu(owner, id, key) end,
        }
    end
    local offer, hasPlaces = ns.Farming.Offer(task), #where > 0
    if not hasPlaces then
        where[1] = { text = 'Anywhere', onClick = function(owner) addPlaceMenu(owner, id) end }
    end
    if offer then
        where[#where + 1] = {
            text = (hasPlaces and 'Also found in ' or 'Found in ') .. Kit.Escape(offer.label), quiet = true, action = 'Add',
            onClick = function() ns.Command('AddPlace', id, offer) end,
        }
    end
    if hasPlaces then
        where[#where + 1] = {
            text = 'Add another place', quiet = true, icon = 'plus', onClick = function(owner) addPlaceMenu(owner, id) end,
        }
    end
    local groups = {
        { 'Where', where },
        { 'When', { { text = TaskRow.WhenText(task), onClick = function(owner) ns.List:OpenWhenMenu(owner, { id }) end } } },
    }
    if task.quest then
        groups[#groups + 1] = {
            'Quest', { { text = 'Show in quest log', onClick = function() ns.Quests.Show(task.quest) end } },
        }
    end
    return groups
end

-- Fills the card in and returns its size.
function Card:Layout(task)
    local f = self.frame
    local width = Kit.WidthForText(WIDTH, MAX_WIDTH)
    local inner = width - PAD * 2
    local y, labels, values = PAD, 0, 0
    f.close:ClearAllPoints()
    local corner = f.close.exit and 0 or Kit.CORNER
    f.close:SetPoint('TOPLEFT', width - corner - f.close:GetWidth(), -corner)

    f.title:SetWidth(inner - f.close:GetWidth())
    f.title:SetPoint('TOPLEFT', PAD, -y)
    f.title:SetText(Kit.Escape(task.text))
    y = y + f.title:GetStringHeight()

    local function heading(text)
        labels = labels + 1
        y = y + GROUP_GAP
        local label = self:Label(labels, text)
        label:ClearAllPoints()
        label:SetPoint('TOPLEFT', PAD, -y)
        y = y + label:GetStringHeight()
    end

    f.items:Hide()
    f.bar:Hide()
    if task.item then
        local have = ns.Shopping.Have(task)
        heading(have and 'In your bags' or 'Items')
        -- The game's bar has the count inside.
        if not (have and Kit.StatBars()) then
            f.items:SetText(have and string.format('%d of %d', have, task.item.count)
                or string.format('%d %s', task.item.count, Kit.Escape(task.item.name)))
            Kit.Paint(f.items, have and have >= task.item.count and 'met' or 'text')
            f.items:SetWidth(inner)
            f.items:SetPoint('TOPLEFT', PAD, -(y + LABEL_GAP))
            f.items:Show()
            y = y + LABEL_GAP + f.items:GetStringHeight()
        end
        if have then
            y = y + CARD_BAR_GAP
            y = y + f.bar:Place(PAD, y, inner, have, task.item.count)
        end
    end

    for _, group in ipairs(groupsFor(task)) do
        heading(group[1])
        for _, spec in ipairs(group[2]) do
            values = values + 1
            local value = self:Value(values)
            value.onClick = spec.onClick
            value.icon:SetShown(not spec.action)
            value.icon:Set(Kit.ICONS[spec.icon or 'collapsed'], spec.icon and '+' or '>')
            value.action:SetShown(spec.action ~= nil)
            value.action:SetText(spec.action or '')
            Kit.Paint(value.text, spec.quiet and 'muted' or 'text')
            value.text:SetText(spec.text)
            local side = spec.action and math.ceil(value.action:GetStringWidth()) or ICON
            value.text:SetWidth(inner - side - VALUE_INSET * 2)
            local height = value.text:GetStringHeight() + VALUE_PAD * 2
            value:SetSize(inner + VALUE_INSET * 2, height)
            value:ClearAllPoints()
            value:SetPoint('TOPLEFT', PAD - VALUE_INSET, -y)
            value:Show()
            y = y + height
        end
    end
    if task.owner == nil then
        heading('For')
        labels = labels + 1
        local shared = self:Label(labels, 'All characters', 'muted')
        shared:ClearAllPoints()
        shared:SetPoint('TOPLEFT', PAD, -(y + LABEL_GAP))
        y = y + LABEL_GAP + shared:GetStringHeight()
    end
    for index = labels + 1, #self.labels do self.labels[index]:Hide() end
    for index = values + 1, #self.values do self.values[index]:Hide() end

    -- Two buttons share the width evenly; More has it all without a waypoint.
    y = y + GROUP_GAP + 4
    local target = ns.Waypoints.Target(task)
    f.waypoint:SetShown(target ~= nil)
    f.waypoint.label:SetText(target == 'pick' and #Places.Of(task) == 1 and 'Set waypoint...' or 'Set waypoint')
    f.waypoint.fixedWidth = (inner - BUTTON_GAP) / 2
    f.more.fixedWidth = target and f.waypoint.fixedWidth or inner
    f.waypoint:Fit()
    f.more:Fit()
    f.waypoint:ClearAllPoints()
    f.waypoint:SetPoint('TOPLEFT', PAD, -y)
    f.more:ClearAllPoints()
    f.more:SetPoint('TOPLEFT', target and PAD + f.waypoint.fixedWidth + BUTTON_GAP or PAD, -y)
    return width, y + BUTTON + PAD
end

---------------------------------------------------------------- where it goes

-- The side with room for it, away from the window's own tabs when it can be.
-- With no room on either, it covers the window's edge rather than leave the
-- screen.
function Card:ChooseSide()
    local window, width = self.host.frame, self.width
    local left = window:GetLeft()
    if not left then
        self.side, self.offset = 'right', 0
        return
    end
    local screen = UIParent:GetWidth() * UIParent:GetEffectiveScale() / window:GetEffectiveScale()
    local right = left + window:GetWidth()
    local tabs, tabsWidth = nil, 0
    if self.host.tabs then tabs, tabsWidth = self.host.tabs() end
    local function room(side)
        local taken = side == tabs and tabsWidth or 0
        return (side == 'right' and screen - right or left) - taken - width - MARGIN, taken
    end
    local order = tabs == 'right' and { 'left', 'right' } or { 'right', 'left' }
    for _, side in ipairs(order) do
        local spare, taken = room(side)
        if spare >= 0 then
            self.side, self.offset = side, taken
            return
        end
    end
    self.side, self.offset = 'right', (room('right'))
end

function Card:Place()
    local window, clip, f = self.host.frame, self.clip, self.frame
    -- The border on the joining side is cut off, so the two read as one piece. It's
    -- extra width, so what's on the card is PAD in from both sides.
    local tuck = self.offset == 0 and Kit.BorderInset() or 0
    local hidden = (1 - self.slide) * self.width
    local below = 0
    local bottom = window:GetBottom()
    if bottom then below = math.max(0, MARGIN - (bottom + window:GetHeight() - TOP - self.height)) end
    clip:ClearAllPoints()
    f:ClearAllPoints()
    self.content:ClearAllPoints()
    self.content:SetPoint('TOPLEFT', self.side == 'right' and tuck or 0, 0)
    self.content:SetSize(self.width, self.height)
    if self.side == 'right' then
        clip:SetPoint('TOPLEFT', window, 'TOPRIGHT', self.offset, below - TOP)
        f:SetPoint('TOPLEFT', clip, 'TOPLEFT', -tuck - hidden, 0)
    else
        clip:SetPoint('TOPRIGHT', window, 'TOPLEFT', -self.offset, below - TOP)
        f:SetPoint('TOPRIGHT', clip, 'TOPRIGHT', tuck + hidden, 0)
    end
    clip:SetSize(self.width, self.height)
    f:SetSize(self.width + tuck, self.height)
end

---------------------------------------------------------------- opening and closing

function Card:Render()
    if not self.id then return end
    local task = ns.tasks and ns.tasks:Get(self.id)
    if not task then return self:Close() end
    local swapped = self.shownID ~= nil and self.shownID ~= self.id
    self.shownID = self.id
    local from = self.height
    local width, height = self:Layout(task)
    self.width = width
    self:ChooseSide()
    if self.slide == 0 or not from or (from == height and not swapped) then
        Kit.StopTween('card')
        self.content:SetAlpha(1)
        self.height = height
        return self:Place()
    end
    Kit.Tween('card', SWAP, function(progress)
        self.height = from + (height - from) * progress
        self.content:SetAlpha(swapped and 0.25 + 0.75 * progress or 1)
        self:Place()
    end)
end

-- host: the window it hangs off, as { frame, onChange = called when the open
-- task changes, popup = ns.Popup for its tasks, tabs = function() -> the side
-- the window's own tabs are on, and their width }.
function Card:Open(host, id)
    self:Build()
    if self.host ~= host then
        self:Hide()
        self.host = host
        self.clip:SetParent(host.frame)
        self.clip:SetFrameLevel(host.frame:GetFrameLevel() + 30)
    end
    self.id = id
    if host.frame.Raise then host.frame:Raise() end
    if not self.view then self:Activate() end
    self.clip:Show()
    self:Render()
    host.onChange()
    self:SlideTo(1)
end

function Card:SlideTo(target, after)
    local from = self.slide
    if from == target then
        if after then after() end
        return
    end
    Kit.Tween('card-slide', SLIDE, function(progress)
        self.slide = from + (target - from) * progress
        self:Place()
        if progress == 1 and after then after() end
    end)
end

function Card:Toggle(host, id)
    if self:Shows(host, id) then self:Close() else self:Open(host, id) end
end

function Card:Shows(host, id)
    return self.host == host and self.id ~= nil and self.id == id
end

-- Slides it back in.
function Card:Close()
    if not self.id then return end
    self.id = nil
    self:ClosePicker()
    self.host.onChange()
    self:SlideTo(0, function() self:Hide() end)
end

-- Puts it away at once.
function Card:Hide()
    if self.clip and self.clip:IsShown() then self.clip:Hide() end
end

-- The location picker opens beside what was clicked, so it goes with the card.
function Card:ClosePicker()
    local anchor = ns.PlacePicker.anchor
    while anchor and anchor ~= self.clip do anchor = anchor:GetParent() end
    if anchor then ns.PlacePicker:Close() end
end

function Card:Activate()
    local view = app:Scope()
    self.view = view
    local function refresh() Kit.Check(view:After(0, 'render', function() self:Render() end)) end
    for _, state in ipairs({ ns.tasksState, ns.bagState, ns.vendorState }) do
        view:Watch(state:Select(function(value) return value.revision end), refresh)
    end
    view:Watch(ns.hereState:Select(function(here) return here.zone end), refresh)
    view:Watch(ns.dayState:Select(function(state) return state.today end), refresh)
    view:Watch(app:SelectAppearance(function(value) return value end), refresh)
    view:Watch(Kit.SelectPlacement(self.host.frame), refresh)
end

-- Runs when it's hidden, also by Escape or with its window.
function Card:Deactivate()
    if self.view then
        self.view:Cancel()
        self.view = nil
    end
    Kit.StopTween('card')
    Kit.StopTween('card-slide')
    local wasOpen = self.id ~= nil
    self:ClosePicker()
    self.id, self.shownID, self.height, self.slide = nil, nil, nil, 0
    self.clip:Hide()
    if wasOpen then self.host.onChange() end
end
