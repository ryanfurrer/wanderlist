-- The "you've arrived" popup listing tasks for the current place, with a box
-- to add another task for where you are. It also opens by hand (see
-- Tracker.ShowHere), and then stays open, even with nothing to show yet.
local _, ns = ...
local app, Kit = ns.app, ns.Kit

local Popup = { ids = {}, rows = {} }
ns.Popup = Popup

local WIDTH = 320
local PAD = Kit.PAD
local MAX_ROWS = 6
local CHECK = 18
local INPUT, BUTTON, GAP = 24, 24, 8
-- Where the popup opens until it's dragged: center at 66% of the screen's
-- width and 70% of its height (measured from the bottom).
local DEFAULT_CENTER = { 0.66, 0.7 }

local SAMPLE = {
    { id = -1, text = 'Pick up the package from the innkeeper' },
    { id = -2, text = 'Sell gray items and repair' },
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
    input:SetScript('OnEnterPressed', function() self:Submit() end)
    input:SetScript('OnEscapePressed', function(box) box:ClearFocus() end)

    f.dismiss = Kit.Button(f, 'dismiss', 'Dismiss', 84, function() f:Hide() end)
    f.dismiss:SetPoint('BOTTOMRIGHT', -PAD, PAD)
    Kit.Tooltip(f.dismiss, 'Dismiss',
        'Bring it back with Shift-click on the minimap button, /wl here, or a key you set in Key Bindings > AddOns > Wanderlist.')
    f.open = Kit.Button(f, 'open', 'Open list', 96, function()
        ns.List:Open()
        f:Hide()
    end)
    f.open:SetPoint('RIGHT', f.dismiss, 'LEFT', -6, 0)

    f:HookScript('OnShow', function() self:Activate() end)
    f:HookScript('OnHide', function() self:Deactivate() end)
    return f
end

function Popup:Row(index)
    local row = self.rows[index]
    if row then return row end
    row = CreateFrame('Frame', nil, self.frame.body)
    row.check = Kit.Checkbox(row, 'done', function(box)
        if row.taskID and row.taskID > 0 then
            ns.Command('SetDone', row.taskID, box:GetChecked() and true or false)
        end
    end)
    row.check:SetPoint('TOPLEFT', 0, -1)
    row.text = Kit.Text(row, 'body', 'text')
    row.text:SetPoint('TOPLEFT', row.check, 'TOPRIGHT', 8, 0)
    row.text:SetWordWrap(true)
    self.rows[index] = row
    return row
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

function Popup:Render()
    local f = self.frame
    if not f or not f:IsShown() then return end
    local tasks = self:Tasks()
    if #tasks == 0 and not self.manual then
        f:Hide()
        return
    end

    local label = self.preview and 'Preview' or ns.hereState:Read().label
    f.where:SetText(label ~= '' and label or ' ')

    -- The hint names where a new task would be pinned.
    local place = not self.preview and ns.CaptureHere() or nil
    f.input.placeholder:SetText(place and ('Add a task for ' .. place.label .. '...') or 'Add a task here...')
    f.input:SetEnabled(not self.preview)
    Kit.UpdatePlaceholder(f.input)

    local width = WIDTH - PAD * 2
    local textWidth = width - CHECK - 8
    local y, open = 0, 0
    local shown = math.min(#tasks, MAX_ROWS)
    for index = 1, shown do
        local task = tasks[index]
        local row = self:Row(index)
        row.taskID = task.id
        row:ClearAllPoints()
        row:SetPoint('TOPLEFT', 0, -y)
        row:SetWidth(width)
        row.check:SetChecked(task.done == true)
        row.check:SetEnabled(not self.preview)
        row.text:SetWidth(textWidth)
        row.text:SetText(Kit.Escape(task.text))
        row:SetAlpha(task.done and 0.55 or 1)
        local height = math.max(CHECK + 2, row.text:GetStringHeight()) + 6
        row:SetHeight(height)
        row:Show()
        y = y + height
    end
    for index = shown + 1, #self.rows do self.rows[index]:Hide() end
    for _, task in ipairs(tasks) do
        if not task.done then open = open + 1 end
    end

    local hidden = #tasks - shown
    f.more:SetShown(hidden > 0)
    if hidden > 0 then
        f.more:ClearAllPoints()
        f.more:SetPoint('TOPLEFT', 0, -y)
        f.more:SetText(string.format('+%d more in your list', hidden))
        y = y + f.more:GetStringHeight() + 6
    end
    f.empty:SetShown(#tasks == 0)
    if #tasks == 0 then y = f.empty:GetStringHeight() + 6 end
    f.body:SetHeight(math.max(1, y))

    local top = PAD + f.title:GetStringHeight() + 6 + f.where:GetStringHeight() + 12
    f:SetHeight(top + y + 12 + INPUT + GAP + BUTTON + PAD)

    -- Everything checked off: close shortly after the last tick. Not when you
    -- opened it yourself, or while you're typing a new task.
    local typing = f.input:HasFocus() or f.input:GetText() ~= ''
    if self.view then
        if open == 0 and not self.manual and not typing then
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
    self.preview = nil
    self.manual = nil
    if self.frame then self.frame.input:SetText('') end
end

-- Enter in the popup's box: add the task where you are and list it here.
function Popup:Submit()
    local f = self.frame
    if not f or self.preview then return end
    local text = f.input:GetText()
    if not text:match('%S') then return end
    local ok, task = ns.AddTask(text, true)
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

-- Show tasks by ID, merging with any already on screen.
function Popup:Add(ids)
    local f = self:Build()
    if self.preview then
        self.preview = nil
        self.ids = {}
    end
    local seen = {}
    for _, id in ipairs(self.ids) do seen[id] = true end
    local added = false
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
-- popup that opened on arrival only comes back if something is still open.
-- Merges into the popup if it's already showing. Returns whether it showed.
function Popup:Restore(saved)
    local ids, open = {}, false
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
