-- The "you've arrived" popup listing tasks for the current place, with a box
-- to add another task for where you are. It also opens by hand (see
-- Tracker.ShowHere), and then stays open, even with nothing to show yet.
-- Below the tasks here, sections list what's open elsewhere in the zone
-- (setting popupNearby; Tracker.lua decides what counts):
--   To do here
--   Elwynn Forest
--   [ ] Kill wolves
--   | Goldshire           |   <- tinted band, like the list's sections
--   [ ] Buy a drink
--   | Stormwind City      |
--   [ ] Visit the bank
local _, ns = ...
local app, Kit, Groups, Places = ns.app, ns.Kit, ns.Groups, ns.Places

local Popup = { ids = {}, rows = {}, headers = {}, nearbyIDs = {}, placed = {} }
ns.Popup = Popup

local WIDTH = 320
local PAD = Kit.PAD
local MAX_HERE, MAX_ROWS = 6, 10 -- rows for tasks here; rows in all
-- Same grid as the list: bands and the input box at 0, checkboxes and section
-- names INDENT in, task text at TEXT_X.
local INDENT, CHECK, GAP = 8, 18, 8
local TEXT_X = INDENT + CHECK + GAP
local MORE_COLUMN = Kit.MORE_WIDTH + Kit.MORE_INSET * 2
local HEADER, HEADER_GAP = 20, 6
local BAND_ALPHA = 0.10
local INPUT, BUTTON, GAP = 24, 24, 8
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
        { x = 'popupX', y = 'popupY', moved = 'popupMoved', default = DEFAULT_CENTER })
    self.frame = f

    f.title = Kit.Text(f, 'heading', 'accent')
    f.title:SetPoint('TOPLEFT', PAD, -PAD)
    f.title:SetText('To do here')

    f.where = Kit.Text(f, 'muted', 'muted')
    f.where:SetPoint('TOPLEFT', f.title, 'BOTTOMLEFT', 0, -6)
    f.where:SetWidth(WIDTH - PAD * 2)
    f.where:SetWordWrap(false)

    f.body = CreateFrame('Frame', nil, f)
    f.body:SetPoint('TOPLEFT', f.where, 'BOTTOMLEFT', 0, -12)
    f.body:SetSize(WIDTH - PAD * 2, 1)

    f.more = Kit.Text(f.body, 'muted', 'muted')

    f.empty = Kit.Text(f.body, 'body', 'muted')
    f.empty:SetPoint('TOPLEFT', 0, 0)
    f.empty:SetWidth(WIDTH - PAD * 2)
    f.empty:SetText('Nothing to do here yet.')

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
    end)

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
    row = CreateFrame('Button', nil, self.frame.body)
    row:RegisterForClicks('RightButtonUp')
    row:SetScript('OnClick', function(button) ns.List:OpenMenu(button, button.taskID, self) end)
    Kit.DragWindow(row, self.frame)
    row.more = Kit.MoreButton(row, function(button) ns.List:OpenMenu(button, row.taskID, self) end)
    row.more:Hide()
    row.check = Kit.Checkbox(row, 'done', function(box)
        if row.taskID and row.taskID > 0 then
            ns.Command('SetDone', row.taskID, box:GetChecked() and true or false)
        end
    end)
    local function leave()
        if not row:IsMouseOver() then row.more:Hide() end
    end
    row:SetScript('OnEnter', function() row.more:SetShown(not self.preview) end)
    row:SetScript('OnLeave', leave)
    row.check:HookScript('OnLeave', leave)
    row.more:HookScript('OnLeave', leave)
    row.text = Kit.Text(row, 'body', 'text')
    row.text:SetWordWrap(true)
    self.rows[index] = row
    return row
end

-- A section name for tasks elsewhere in the zone: a tinted band, no button.
function Popup:Header(index)
    local header = self.headers[index]
    if header then return header end
    header = CreateFrame('Frame', nil, self.frame.body)
    header:SetHeight(HEADER)
    header.band = header:CreateTexture(nil, 'BACKGROUND')
    Kit.Tint(header.band, 'accent', BAND_ALPHA)
    header.band:SetAllPoints(header)
    header.name = Kit.Text(header, 'emphasis', 'accent')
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

    local label = self.preview and 'Preview' or ns.hereState:Read().label
    f.where:SetText(label ~= '' and label or ' ')
    f.title:SetText((#tasks == 0 and #sections > 0) and 'To do nearby' or 'To do here')

    -- The hint names where a new task would be pinned.
    local place = not self.preview and ns.CaptureHere() or nil
    f.input.placeholder:SetText(place and ('Add a task for ' .. place.label .. '...') or 'Add a task here...')
    f.input:SetEnabled(not self.preview)
    Kit.UpdatePlaceholder(f.input)

    local width = WIDTH - PAD * 2
    local textWidth = width - TEXT_X - MORE_COLUMN
    local y, openHere, openNearby, rowCount, hidden = 0, 0, 0, 0, 0
    local function addRow(task)
        rowCount = rowCount + 1
        local row = self:Row(rowCount)
        row.taskID = task.id
        row:ClearAllPoints()
        row:SetPoint('TOPLEFT', 0, -y)
        row:SetWidth(width)
        row.check:SetChecked(task.done == true)
        row.check:SetEnabled(not self.preview)
        row.text:SetWidth(textWidth)
        local lines = { Kit.Escape(task.text) }
        lines[#lines + 1] = not self.preview and ns.Schedule.Describe(task) or nil
        local progress = ns.Shopping.Progress(task)
        lines[#lines + 1] = progress and Kit.ColorText(progress, 'muted')
        row.text:SetText(table.concat(lines, '\n'))
        row:SetAlpha(task.done and 0.55 or 1)
        -- The box lines up with the first line of text.
        local textY, checkY = Kit.FirstLineOffsets(row.text, CHECK)
        row.text:SetPoint('TOPLEFT', TEXT_X, -textY)
        row.check:SetPoint('TOPLEFT', INDENT, -checkY)
        row.more:SetPoint('TOPRIGHT', -Kit.MORE_INSET, -textY)
        row.more:SetShown(not self.preview and row:IsMouseOver())
        local height = math.max(checkY + CHECK + 2, textY + row.text:GetStringHeight()) + 6
        row:SetHeight(height)
        row:Show()
        y = y + height
    end

    for index, task in ipairs(tasks) do
        if index <= MAX_HERE then addRow(task) else hidden = hidden + 1 end
        if not task.done then openHere = openHere + 1 end
    end

    local headerCount = 0
    for _, section in ipairs(sections) do
        local room = MAX_ROWS - rowCount
        if room > 0 then
            headerCount = headerCount + 1
            local header = self:Header(headerCount)
            if y > 0 then y = y + HEADER_GAP end
            header:ClearAllPoints()
            header:SetPoint('TOPLEFT', 0, -y)
            header:SetWidth(width)
            header.name:SetText(Kit.Escape(section.name))
            header:Show()
            y = y + HEADER + 4
        end
        for index, task in ipairs(section.tasks) do
            if index <= room then addRow(task) else hidden = hidden + 1 end
            if not task.done then openNearby = openNearby + 1 end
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

    local top = PAD + f.title:GetStringHeight() + 6 + f.where:GetStringHeight() + 12
    f:SetHeight(top + y + 12 + INPUT + GAP + BUTTON + PAD)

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
    for _, row in ipairs(self.rows) do
        if ns.PlacePicker.anchor == row or ns.PlacePicker.anchor == row.more then ns.PlacePicker:Close() end
    end
    self.manual = nil
    if self.frame then self.frame.input:SetText('') end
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
    if saved.text and saved.text ~= '' then f.input:SetText(saved.text) end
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
