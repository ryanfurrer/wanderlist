-- The "you've arrived" popup listing tasks for the current place. It also
-- opens by hand (see Tracker.ShowHere), and then stays open, even with nothing
-- to show yet. What's open elsewhere in the zone (setting popupNearby;
-- Tracker.lua decides what counts) folds into one line that opens, unless
-- there's nothing right here:
--   To do here
--   Goldshire
--   [ ] Buy a drink                 >
--   > 2 more in Elwynn Forest
--   Add a task      Open list [Dismiss]
-- A click opens a task's card beside it, as in the list (UI/TaskCard.lua). "Add a
-- task" brings up a box for a new one where you are.
local _, ns = ...
local app, Kit, Groups, Places, TaskRow = ns.app, ns.Kit, ns.Groups, ns.Places, ns.TaskRow
local TaskCard, Native = ns.TaskCard, ns.Native

local Popup = { ids = {}, rows = {}, headers = {}, nearbyIDs = {}, placed = {} }
ns.Popup = Popup

-- At the default text size; larger text gets a wider popup.
local WIDTH, MAX_WIDTH = 320, 440
local PAD = Kit.PAD
local MAX_HERE, MAX_ROWS = 6, 10 -- rows for tasks here; rows in all
local INDENT, CHECK, GAP = TaskRow.GRID.INDENT, TaskRow.GRID.CHECK, TaskRow.GRID.GAP
local HEADER, HEADER_GAP, FOLD = 20, 6, 24
local BAND_ALPHA = 0.10
local INPUT, BUTTON = 24, 24
local PLATE_UNDER = 6
-- Where the popup opens until it's dragged: center at 66% of the screen's
-- width and 70% of its height (measured from the bottom).
local DEFAULT_CENTER = { 0.66, 0.7 }

local SAMPLE = {
    { id = -1, text = 'Pick up the package from the innkeeper' },
    { id = -2, text = 'Sell gray items and repair' },
}
local SAMPLE_NEARBY = {
    { key = 'Goldshire', name = 'Goldshire', tasks = { { id = -3, text = 'Buy a drink at the inn' } } },
}

function Popup:Build()
    if self.frame then return self.frame end
    local f = Kit.Window('WanderlistPopup', WIDTH, 160,
        { x = 'popupX', y = 'popupY', moved = 'popupMoved', default = DEFAULT_CENTER,
          escape = 'popupEscapeCloses', title = 'To do here' })
    self.frame = f
    self.cardHost = { frame = f, popup = self, onChange = function() self:Render() end }

    f.where = Kit.Text(f, 'muted', 'muted')
    f.where:SetPoint('TOPLEFT', PAD, -PAD)
    f.where:SetText('To do here')

    f.title = Kit.Text(f, 'heading', 'heading')
    f.title:SetPoint('TOPLEFT', f.where, 'BOTTOMLEFT', 0, -4)
    f.title:SetWordWrap(false)

    f.body = CreateFrame('Frame', nil, f)
    f.body:SetPoint('TOPLEFT', f.title, 'BOTTOMLEFT', 0, -8)
    f.body:SetHeight(1)

    f.more = Kit.Text(f.body, 'muted', 'muted')

    f.empty = Kit.Text(f.body, 'body', 'muted')
    f.empty:SetPoint('TOPLEFT', 0, 0)
    f.empty:SetText('Nothing to do here yet.')

    f.fold = CreateFrame('Button', nil, f.body)
    f.fold:RegisterForClicks('LeftButtonUp')
    f.fold:SetHeight(FOLD)
    f.fold.arrow = Kit.Icon(f.fold, 12, 'muted')
    f.fold.arrow:SetPoint('CENTER', f.fold, 'LEFT', INDENT + CHECK / 2, 0)
    f.fold.label = Kit.Text(f.fold, 'body', 'muted')
    f.fold.label:SetPoint('LEFT', INDENT + CHECK + GAP, 0)
    f.fold.label:SetPoint('RIGHT', -INDENT, 0)
    f.fold.label:SetJustifyV('MIDDLE')
    f.fold.label:SetWordWrap(false)
    local function paintFold(color)
        for _, part in ipairs({ f.fold.label, f.fold.arrow.texture, f.fold.arrow.label }) do Kit.Paint(part, color) end
    end
    f.fold:SetScript('OnEnter', function() paintFold('text') end)
    f.fold:SetScript('OnLeave', function() paintFold('muted') end)
    f.fold:SetScript('OnClick', function()
        self.unfolded = not self.unfolded
        self:Render()
    end)

    -- Add a task for where you are: type, Enter. Pinned like Shift+Enter in
    -- the list (Settings > pin precision, zone by default).
    local input = Kit.Input(f, 'hereTask', ns.TaskStore.MAX_TEXT)
    f.input = input
    input:SetPoint('BOTTOMLEFT', PAD, PAD + BUTTON + GAP)
    input:SetPoint('RIGHT', f, 'RIGHT', -PAD, 0)
    Kit.Placeholder(input, 'Add a task here...')
    Kit.FocusRing(input)
    ns.Shopping.Listen(input)
    input:SetScript('OnEnterPressed', function() self:Submit() end)
    input:SetScript('OnEscapePressed', function(box)
        box:SetText('')
        box:ClearFocus()
        self:SetAdding(false)
    end)
    input:Hide()
    f.addTask = Kit.Button(f, { label = 'Add a task', variant = 'link', onClick = function() self:SetAdding(true) end })
    Kit.PlaceLink(f.addTask, 'BOTTOMLEFT', f, 'BOTTOMLEFT', PAD, PAD)

    f.dismiss = Kit.Button(f, { label = 'Dismiss', width = 84, onClick = function() f:Hide() end })
    f.dismiss:SetPoint('BOTTOMRIGHT', -PAD, PAD)
    Kit.Tooltip(f.dismiss, 'Dismiss',
        'Bring it back with Shift-click on the minimap button, /wl here, or a key you set in Key Bindings > Wanderlist.')
    -- A link, so Dismiss is the one button that stands out.
    f.open = Kit.Button(f, {
        label = 'Open list', variant = 'link',
        onClick = function()
            ns.List:Open()
            f:Hide()
        end,
    })
    f.open:SetPoint('RIGHT', f.dismiss, 'LEFT', -6, 0)

    f:HookScript('OnShow', function() self:Activate() end)
    f:HookScript('OnHide', function() self:Deactivate() end)
    return f
end

function Popup:Row(index)
    local row = self.rows[index]
    if row then return row end
    row = TaskRow.New(self.frame.body, {
        window = self.frame,
        onClick = function(clicked)
            if not self.preview then TaskCard:Toggle(self.cardHost, clicked.taskID) end
        end,
        onMenu = function(clicked)
            if not self.preview then ns.List:OpenMenu(clicked, clicked.taskID, self) end
        end,
        onCheck = function(clicked, checked)
            if self.preview then return end
            if TaskCard:Shows(self.cardHost, clicked.taskID) then TaskCard:Close() end
            ns.Command('SetDone', clicked.taskID, checked)
        end,
    })
    self.rows[index] = row
    return row
end

-- A section name for tasks elsewhere in the zone: a tinted band, or the game's
-- stripe, and no button.
function Popup:Header(index)
    local header = self.headers[index]
    if header then return header end
    header = CreateFrame('Frame', nil, self.frame.body)
    header:SetHeight(HEADER)
    header.band = header:CreateTexture(nil, 'BACKGROUND')
    Kit.Tint(header.band, 'accent', BAND_ALPHA)
    header.band:SetAllPoints(header)
    header.name = Kit.Text(header, 'emphasis', 'heading')
    header.name:SetPoint('LEFT', INDENT, 0)
    header.name:SetPoint('RIGHT', -INDENT, 0)
    header.name:SetJustifyV('MIDDLE')
    header.name:SetWordWrap(false)
    self.headers[index] = header
    return header
end

function Popup:Tasks()
    if self.preview then return SAMPLE end
    local tasks = {}
    for _, id in ipairs(self.ids) do
        local task = ns.tasks and ns.tasks:Get(id)
        if task then tasks[#tasks + 1] = task end
    end
    return tasks
end

-- Tasks elsewhere in the zone, from the tracker. Ones ticked off while the
-- popup is open stay (greyed out) until it closes, like the tasks here; the
-- list starts over in a new zone.
function Popup:NearbyTasks()
    if self.preview then return {} end
    local state = ns.hereState:Read()
    if self.nearbyZone ~= state.zoneMapID then
        self.nearbyZone = state.zoneMapID
        self.nearbyIDs = {}
    end
    local skip, live = {}, {}
    for _, id in ipairs(self.ids) do skip[id] = true end
    for _, id in ipairs(state.nearby or {}) do live[id] = true end
    local ids, tasks = {}, {}
    local function keep(id, task)
        skip[id] = true
        ids[#ids + 1] = id
        tasks[#tasks + 1] = task
    end
    for _, id in ipairs(self.nearbyIDs) do
        local task = not skip[id] and ns.tasks and ns.tasks:Get(id)
        if task and (live[id] or task.done) then keep(id, task) end
    end
    for _, id in ipairs(state.nearby or {}) do
        local task = not skip[id] and ns.tasks and ns.tasks:Get(id)
        if task then keep(id, task) end
    end
    self.nearbyIDs = ids
    return tasks
end

local function placesOf(task)
    local keys = {}
    for _, location in ipairs(Places.Of(task)) do keys[#keys + 1] = Places.Key(location.place) end
    return table.concat(keys, '|')
end

function Popup:Moved(id)
    local task = ns.tasks and ns.tasks:Get(id)
    return task ~= nil and not task.done and self.placed[id] ~= nil and self.placed[id] ~= placesOf(task)
end

-- Tasks stay listed when you walk away from them, but one whose locations were
-- changed while the popup is open goes where it now belongs. The tracker
-- works that out a moment after the change, and its update renders again.
function Popup:Regroup()
    local here, ids, listed = {}, {}, {}
    for _, id in ipairs(ns.hereState:Read().ids or {}) do here[id] = true end
    local function keep(id)
        if listed[id] then return end
        listed[id] = true
        ids[#ids + 1] = id
    end
    for _, id in ipairs(self.ids) do
        if here[id] or not self:Moved(id) then keep(id) else self.placed[id] = nil end
    end
    for _, id in ipairs(self.nearbyIDs) do
        if here[id] and self:Moved(id) then
            keep(id)
            self.placed[id] = nil
        end
    end
    self.ids = ids
end

function Popup:RememberPlaces(...)
    for _, tasks in ipairs({ ... }) do
        for _, task in ipairs(tasks) do self.placed[task.id] = self.placed[task.id] or placesOf(task) end
    end
end

-- A copy made from a row in the popup is listed with the original.
function Popup:ListCopy(id, copyID)
    for _, listed in ipairs(self.ids) do
        if listed == id then
            self.ids[#self.ids + 1] = copyID
            return self:RequestRender()
        end
    end
end

-- The place's name under what the window is for, which the game's frame has on
-- its title strip, with the name on a plate. Returns how far down the tasks start.
function Popup:PlaceHeader()
    local f, framed = self.frame, Kit.Framed()
    local plated = framed and Kit.Plated()
    f.where:SetShown(not framed)
    f.title:SetShown(not plated)
    f.title:ClearAllPoints()
    f.body:ClearAllPoints()
    if plated and not f.plate then f.plate = Kit.Plate(f) end
    if f.plate then f.plate:SetShown(plated) end
    if plated then
        f.plate.name:SetText(f.title:GetText())
        f.plate:SetPoint('TOPLEFT', PAD, -Kit.Top(f))
        f.plate:Fit(f:GetWidth() - PAD * 2)
        f.body:SetPoint('TOPLEFT', f.plate, 'BOTTOMLEFT', 0, -PLATE_UNDER)
        return Kit.Top(f) + f.plate:GetHeight() + PLATE_UNDER
    end
    f.body:SetPoint('TOPLEFT', f.title, 'BOTTOMLEFT', 0, -8)
    if framed then
        f.title:SetPoint('TOPLEFT', PAD, -Kit.Top(f))
        return Kit.Top(f) + f.title:GetStringHeight() + 8
    end
    f.title:SetPoint('TOPLEFT', f.where, 'BOTTOMLEFT', 0, -4)
    return PAD + f.where:GetStringHeight() + 4 + f.title:GetStringHeight() + 8
end

function Popup:Render()
    local f = self.frame
    if not f or not f:IsShown() then return end
    if not self.preview then self:Regroup() end
    local tasks = self:Tasks()
    local nearby = self:NearbyTasks()
    self:RememberPlaces(tasks, nearby)
    local sections = self.preview and app:Get('popupNearby') and SAMPLE_NEARBY
        or Groups.Nearby(nearby, ns.hereState:Read().zoneMapID, ns.Locator.Faction())
    if #tasks == 0 and #nearby == 0 and not self.manual then
        f:Hide()
        return
    end

    local state = ns.hereState:Read()
    local label = self.preview and 'Preview' or state.label:match('^(.-), ') or state.label
    f.title:SetText(label ~= '' and Kit.Escape(label) or 'Where you are')
    local what = (#tasks == 0 and #sections > 0) and 'To do nearby' or 'To do here'
    f.where:SetText(what)
    f.strip:SetText(what)
    f:SetWidth(Kit.WidthForText(WIDTH, MAX_WIDTH))
    local width = f:GetWidth() - PAD * 2
    f.title:SetWidth(width)
    f.body:SetWidth(width)
    f.empty:SetWidth(width)
    local top = self:PlaceHeader()

    -- The hint names where a new task would be pinned.
    local place = not self.preview and ns.CaptureHere() or nil
    f.input.placeholder:SetText(place and ('Add a task for ' .. place.label .. '...') or 'Add a task here...')
    f.input:SetEnabled(not self.preview)
    f.addTask:SetEnabled(not self.preview)
    Kit.UpdatePlaceholder(f.input)

    local y, openHere, openNearby, rowCount, hidden = 0, 0, 0, 0, 0
    local function addRow(task)
        rowCount = rowCount + 1
        local row = self:Row(rowCount)
        row:ClearAllPoints()
        row:SetPoint('TOPLEFT', 0, -y)
        local height = row:Update(task, {
            width = width, indent = INDENT, open = TaskCard:Shows(self.cardHost, task.id), sample = self.preview,
        })
        y = y + height
    end

    for index, task in ipairs(tasks) do
        if index <= MAX_HERE then addRow(task) else hidden = hidden + 1 end
        if not task.done then openHere = openHere + 1 end
    end

    for _, section in ipairs(sections) do
        for _, task in ipairs(section.tasks) do
            if not task.done then openNearby = openNearby + 1 end
        end
    end
    local folds = #tasks > 0 and #sections > 0 and (openNearby > 0 or self.unfolded)
    f.fold:SetShown(folds)
    if folds then
        local zone = self.preview and 'Elwynn Forest' or state.zone
        y = y + HEADER_GAP
        f.fold:ClearAllPoints()
        f.fold:SetPoint('TOPLEFT', 0, -y)
        f.fold:SetWidth(width)
        f.fold.label:SetText(string.format('%d more in %s', openNearby, Kit.Escape(zone)))
        f.fold.arrow:Set(self.unfolded and Kit.ICONS.expanded or Kit.ICONS.collapsed, self.unfolded and '-' or '+')
        y = y + FOLD
    end

    local headerCount, plated = 0, Kit.Plated()
    for _, section in ipairs((#tasks == 0 or self.unfolded) and sections or {}) do
        local room = MAX_ROWS - rowCount
        if room > 0 then
            headerCount = headerCount + 1
            local header = self:Header(headerCount)
            if y > 0 then y = y + HEADER_GAP end
            header:ClearAllPoints()
            header:SetPoint('TOPLEFT', 0, -y)
            header:SetWidth(width)
            header:SetHeight(plated and Kit.HeadingHeight('stripe') or HEADER)
            Native.SetHeading(header, plated and 'stripe' or nil, header:GetHeight())
            Kit.SetTint(header.band, plated and 0 or BAND_ALPHA)
            Kit.Check(app.fonts:Apply(header.name, plated and 'body' or 'emphasis'))
            header.name:SetText(Kit.Escape(section.name))
            header:Show()
            y = y + header:GetHeight()
        end
        for index, task in ipairs(section.tasks) do
            if index <= room then addRow(task) else hidden = hidden + 1 end
        end
    end
    for index = rowCount + 1, #self.rows do self.rows[index]:Hide() end
    for index = headerCount + 1, #self.headers do self.headers[index]:Hide() end

    f.more:SetShown(hidden > 0)
    if hidden > 0 then
        f.more:ClearAllPoints()
        f.more:SetPoint('TOPLEFT', INDENT, -y)
        f.more:SetText(string.format('+%d more in your list', hidden))
        y = y + f.more:GetStringHeight() + 6
    end
    local empty = #tasks == 0 and #sections == 0
    f.empty:SetShown(empty)
    if empty then y = f.empty:GetStringHeight() + 6 end
    f.body:SetHeight(math.max(1, y))

    self:FitHeight(top + y + 12 + (f.input:IsShown() and INPUT + 12 or 0) + BUTTON + PAD)

    -- Everything here checked off (or, when nothing's here, everything
    -- elsewhere in the zone): close shortly after the last tick. Not when you
    -- opened it yourself, or while you're typing a new task.
    local typing = f.input:HasFocus() or f.input:GetText() ~= ''
    local finished = (#tasks > 0 and openHere == 0) or (#tasks == 0 and openNearby == 0)
    if self.view then
        if finished and not self.manual and not typing then
            if self.autoclose then return end -- already counting down
            local ok, handle = self.view:After(1.2, 'autoclose', function() f:Hide() end)
            if Kit.Check(ok, handle) then self.autoclose = handle end
        elseif self.autoclose then
            self.autoclose:Cancel()
            self.autoclose = nil
        end
    end
end

-- Grows and shrinks downward: the popup hangs by its center, so a
-- change of height would otherwise move what's under the mouse.
function Popup:FitHeight(height)
    local f = self.frame
    local before = f:GetHeight()
    f:SetHeight(height)
    if self.fitted and height ~= before then
        local point, relative, relativePoint, x, y = f:GetPoint(1)
        if point == 'CENTER' then f:SetPoint(point, relative, relativePoint, x, y - (height - before) / 2) end
    end
    self.fitted = true
end

-- The box for a new task where you are, or the link that brings it up.
function Popup:SetAdding(on)
    local f = self.frame
    f.input:SetShown(on)
    f.addTask:SetShown(not on)
    if on then f.input:SetFocus() end
    self:Render()
end

function Popup:RequestRender()
    if self.view then Kit.Check(self.view:After(0, 'render', function() self:Render() end)) end
end

function Popup:Activate()
    if self.view then self.view:Cancel() end
    local view = app:Scope()
    self.view = view
    local f = self.frame
    view:Watch(Kit.SelectPlacement(f), function(values) Kit.ApplyPlacement(f, values) end)
    view:Watch(ns.tasksState:Select(function(state) return state.revision end), function() self:RequestRender() end)
    view:Watch(ns.hereState:Select(function(state) return state end), function() self:RequestRender() end)
    view:Watch(ns.bagState:Select(function(state) return state.revision end), function() self:RequestRender() end)
    view:Watch(app:SelectAppearance(function(value) return value end), function() self:RequestRender() end)
    self:Render()
end

function Popup:Deactivate()
    if self.view then
        self.view:Cancel()
        self.view = nil
    end
    self.autoclose = nil
    self.ids = {}
    self.nearbyIDs = {}
    self.placed = {}
    self.nearbyZone = nil
    self.preview = nil
    local anchor = ns.PlacePicker.anchor
    while anchor and anchor ~= self.frame do anchor = anchor:GetParent() end
    if anchor then ns.PlacePicker:Close() end
    self.manual = nil
    self.unfolded, self.fitted = nil, nil
    if self.frame then
        self.frame.input:SetText('')
        self.frame.input:Hide()
        self.frame.addTask:Show()
    end
end

-- Enter in the popup's box: add the task where you are and list it here.
function Popup:Submit()
    local f = self.frame
    if not f or self.preview then return end
    local text = f.input:GetText()
    if not text:match('%S') then return end
    local ok, task = ns.AddTask(text, true, ns.Shopping.ItemIn(f.input))
    if not ok then return end
    if type(task) == 'table' then self.ids[#self.ids + 1] = task.id end
    f.input:SetText('')
    f.input:SetFocus()
    self:RequestRender()
end

local function playSound()
    if not app:Get('popupSound') or not PlaySound or not SOUNDKIT then return end
    local sound = SOUNDKIT.MAP_PING or SOUNDKIT.RAID_WARNING
    if sound then PlaySound(sound) end
end

-- Show tasks by ID, merging with any already on screen. nearbyIDs: tasks
-- elsewhere in the zone that just came up; they show in the sections (which
-- read the tracker's list), so they only open the popup and play the sound.
function Popup:Add(ids, nearbyIDs)
    local f = self:Build()
    if self.preview then
        self.preview = nil
        self.ids = {}
    end
    local seen = {}
    for _, id in ipairs(self.ids) do seen[id] = true end
    local added = nearbyIDs ~= nil and #nearbyIDs > 0
    for _, id in ipairs(ids) do
        if not seen[id] then
            self.ids[#self.ids + 1] = id
            seen[id] = true
            added = true
        end
    end
    if not added then return end
    playSound()
    if f:IsShown() then
        self:RequestRender()
    else
        f:Show()
    end
end

-- What's on screen, to put back later (combat hides the popup), or nil when
-- it's closed or showing the preview.
function Popup:Snapshot()
    local f = self.frame
    if not f or not f:IsShown() or self.preview then return nil end
    local ids = {}
    for index, id in ipairs(self.ids) do ids[index] = id end
    return { ids = ids, manual = self.manual == true, text = f.input:GetText() }
end

-- Put a snapshot back, quietly: tasks deleted meanwhile are left out, and a
-- popup that opened on arrival only comes back if something is still open
-- (here, or elsewhere in the zone). Merges into the popup if it's already
-- showing. Returns whether it showed.
function Popup:Restore(saved)
    local ids, open = {}, #(ns.hereState:Read().nearby or {}) > 0
    for _, id in ipairs(saved.ids) do
        local task = ns.tasks and ns.tasks:Get(id)
        if task then
            ids[#ids + 1] = id
            if not task.done then open = true end
        end
    end
    if not open and not saved.manual then return false end
    local f = self:Build()
    if f:IsShown() and not self.preview then
        local seen = {}
        for _, id in ipairs(self.ids) do seen[id] = true end
        for _, id in ipairs(ids) do
            if not seen[id] then self.ids[#self.ids + 1] = id end
        end
        self.manual = self.manual or saved.manual
        self:RequestRender()
        return true
    end
    self.ids = ids
    self.preview = nil
    self.manual = saved.manual
    if f:IsShown() then self:RequestRender() else f:Show() end
    if saved.text and saved.text ~= '' then
        f.input:SetText(saved.text)
        f.input:Show()
        f.addTask:Hide()
        self:RequestRender()
    end
    return true
end

-- Opened by hand: these tasks (maybe none), kept open until dismissed. No
-- sound, and the keyboard stays with the game (click the box to type).
function Popup:ShowHere(ids)
    local f = self:Build()
    local list = {}
    for index, id in ipairs(ids) do list[index] = id end
    self.ids = list
    self.preview = nil
    self.manual = true
    if f:IsShown() then self:RequestRender() else f:Show() end
end

function Popup:Preview()
    local f = self:Build()
    self.ids = {}
    self.preview = true
    playSound()
    if f:IsShown() then self:Render() else f:Show() end
end
