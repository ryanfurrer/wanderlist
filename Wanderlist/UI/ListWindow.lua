-- The main task list: add, complete, edit, pin and delete tasks, in sections
-- per zone that expand and collapse. UI/ListLayouts.lua arranges these parts
-- in the window and picks what's shown, one way per windowLayout setting.
local _, ns = ...
local app, Kit, Match, Groups, Places, Due, Views = ns.app, ns.Kit, ns.Match, ns.Groups, ns.Places, ns.Due, ns.Views

local List = { rows = {}, headers = {}, selected = {}, kind = 'all', page = 'here' }
ns.List = List

-- The default size; it can be dragged between MIN and MAX (the same as the
-- listWidth/listHeight settings in App.lua).
local WIDTH, HEIGHT = 380, 540
local MIN, MAX = { 300, 340 }, { 900, 1200 }
-- Where the list opens until it's dragged: its center at 66% of the screen's
-- width, vertically centered.
local DEFAULT_CENTER = { 0.66, 0.5 }
local PAD = Kit.PAD
local ROW_GAP = 8
local HEADER, SECTION_GAP = 24, 6
-- The grid, from the left of the input boxes (PAD in from the window):
--   0   input boxes, section bands, the Show completed box
--   8   inside a section: the expand arrow and the task checkboxes (CHECK wide)
--   34  section names and task text (INDENT + CHECK + GAP)
-- On the right, a section's + and a row's ... share a column, 4 in from the
-- band so their icons sit 8 in, matching the left. The scrollbar takes BAR
-- from the right edge only while it's showing.
local INDENT, CHECK, GAP = 8, 18, 8
local ACTION, ACTION_INSET = Kit.MORE_WIDTH, Kit.MORE_INSET
-- Counts end just left of that column.
local COUNT_INSET = ACTION + 8
local BAR = 14
-- The new-task form: between its fields, and its right column.
local FORM_GAP, FORM_COLUMN = 6, 64
-- A farming goal's progress bar, and the space above it.
local PROGRESS, PROGRESS_GAP = 4, 6
-- What the parts are spaced by, for UI/ListLayouts.lua.
List.GRID = {
    PAD = PAD, INDENT = INDENT, GAP = GAP, BAR = BAR, FOOTER = 24, TOOLBAR = 24, FIELD = 24,
    WIDTH = WIDTH, HEIGHT = HEIGHT, MIN = MIN, MAX = MAX,
}
-- Weeks offered under "Due later" in a task's menu, after the next seven days.
local WEEKS_AHEAD = 8
-- The title's and the lines beside it's heights until their fonts settle (see
-- FitHeader).
local TITLE_H, LINE_H = 20, 14

local function shorten(text, limit)
    if #text <= limit then return text end
    return text:sub(1, limit - 3) .. '...'
end

local setPlaceholder, addPlaceholder = Kit.UpdatePlaceholder, Kit.Placeholder

function List:Build()
    if self.frame then return self.frame end
    local f = Kit.Window('WanderlistListWindow', WIDTH, HEIGHT,
        {
            x = 'listX', y = 'listY', moved = 'listMoved', default = DEFAULT_CENTER,
            width = 'listWidth', height = 'listHeight', min = MIN, max = MAX,
            escape = 'listEscapeCloses',
        })
    self.frame = f
    -- Sections and rows are laid out for the width, so redo them on a resize.
    f:HookScript('OnSizeChanged', function() self:RequestRender() end)

    -- The title and the "You are in" line get explicit sizes: everything
    -- below hangs off them, and at login their fonts may not be ready, which
    -- left the form and list stuck in the window's middle until it moved.
    f.title = Kit.Text(f, 'heading', 'accent')
    f.title:SetHeight(TITLE_H)
    f.title:SetWordWrap(false)
    f.title:SetText('Wanderlist')

    f.settings = Kit.Button(f, {
        label = 'Settings', icon = Kit.ICONS.settings, variant = 'ghost', size = 'icon',
        tooltip = { 'Settings' },
        onClick = function() Kit.Check(ns.options:Open()) end,
    })
    f.settings:SetPoint('RIGHT', f.close, 'LEFT', -2, 0)

    f.quests = Kit.Button(f, {
        label = '!', icon = Kit.ICONS.quests, variant = 'ghost', size = 'icon',
        tooltip = { 'Add from quest log', 'Pick quests from your quest log to add as tasks.' },
        onClick = function() ns.QuestPicker:Toggle() end,
    })
    f.more = Kit.Button(f, {
        label = '...', variant = 'ghost', size = 'icon',
        tooltip = { 'Window layout' },
        onClick = function(button) self:OpenWindowMenu(button) end,
    })
    f.more:SetPoint('RIGHT', f.settings, 'LEFT', -2, 0)
    f.quests:SetPoint('RIGHT', f.more, 'LEFT', -2, 0)

    f.here = Kit.Text(f, 'muted', 'muted')
    f.here:SetWordWrap(false)
    f.here:SetHeight(LINE_H)

    -- New task, a small form that works like one on the web:
    --   [ task                          ] [Add      ]
    --   [ location (combobox)           ] [o--] Keep
    -- Tab / Shift+Tab move between them; Enter adds from any of them. Location
    -- and Add wait until there's a task to add. Escape goes back a step: it
    -- closes the locations, then returns to the task, then drops it. Editing a
    -- task puts Save and Cancel in the right column.
    f.form = CreateFrame('Frame', nil, f)
    f.form:SetHeight(List.GRID.FIELD * 2 + FORM_GAP)
    local function tab(box) self:FocusNext(box, Kit.ShiftDown()) end

    local input = Kit.Input(f.form, 'newTask', ns.TaskStore.MAX_TEXT)
    f.input = input
    addPlaceholder(input, 'New task...')
    Kit.FocusRing(input)
    ns.Shopping.Listen(input)
    Kit.Tooltip(input, 'New task',
        'To track an item, Shift-click it while typing here, or drop it in. "Buy 20 Silk Cloth" then ticks itself off when your bags reach 20.')
    input:HookScript('OnTextChanged', function() self:UpdateForm() end)
    input:SetScript('OnEnterPressed', function() self:Submit(Kit.ShiftDown()) end)
    input:SetScript('OnEscapePressed', function(box)
        self:DropDraft()
        box:ClearFocus()
    end)
    input:SetScript('OnTabPressed', tab)

    f.add = Kit.Button(f.form, { label = 'Add', width = FORM_COLUMN, primary = true, onClick = function() self:Submit(false) end })
    f.add:SetPoint('TOPRIGHT')
    input:SetPoint('TOPLEFT')
    input:SetPoint('RIGHT', f.add, 'LEFT', -FORM_GAP, 0)
    f.add:SetMotionScriptsWhileDisabled(true)
    Kit.Tooltip(f.add, 'Add', 'Enter adds the task. Shift+Enter adds it pinned to where you are.')
    Kit.Focusable(f.add):SetScript('OnTabPressed', tab)

    -- Location combobox: type to search, Down/Up to browse, Enter to pick.
    local location = Kit.Input(f.form, 'locationField', 80)
    f.location = location
    location:SetPoint('TOPLEFT', input, 'BOTTOMLEFT', 0, -FORM_GAP)
    location:SetPoint('TOPRIGHT', input, 'BOTTOMRIGHT', 0, -FORM_GAP)
    addPlaceholder(location, 'Location (optional)')
    Kit.FocusRing(location)
    Kit.Tooltip(location, 'Location',
        'Where the new task belongs. Type to search zones, subzones, dungeons and raids, or press Down (or click) for where you are and your map pin.')
    location:HookScript('OnTextChanged', function(box, userInput)
        if userInput then self:SearchLocations(box:GetText()) end
    end)
    location:HookScript('OnEditFocusGained', function(box) box:HighlightText() end)
    location:HookScript('OnEditFocusLost', function()
        -- A click on the dropdown takes focus in some cases; let that click choose.
        local dropdown = ns.PlaceDropdown
        if dropdown:IsOpen() and dropdown.frame:IsMouseOver() then return end
        self:CloseLocations()
    end)
    location:HookScript('OnMouseUp', function(box)
        if box:IsEnabled() and not ns.PlaceDropdown:IsOpen() then self:OpenLocations('') end
    end)
    location:SetScript('OnArrowPressed', function(_, key) self:LocationArrow(key) end)
    location:SetScript('OnEnterPressed', function() self:LocationEnter() end)
    location:SetScript('OnEscapePressed', function()
        if ns.PlaceDropdown:IsOpen() then self:CloseLocations() else input:SetFocus() end
    end)
    location:SetScript('OnTabPressed', function() self:LocationTab(Kit.ShiftDown()) end)

    -- A switch, so it doesn't read as one more task checkbox.
    f.keep = Kit.Switch(f.form, 'Keep', function(box)
        Kit.Check(app:Set('keepLocation', box:GetChecked() and true or false))
    end)
    f.keep:SetPoint('LEFT', location, 'RIGHT', FORM_GAP, 0)
    Kit.Tooltip(f.keep, 'Keep location',
        'Leave this location filled in for the next task, for several errands in one place.')
    local keepFocus = Kit.Focusable(f.keep, { onEnter = function() self:Submit(Kit.ShiftDown()) end })
    keepFocus:SetScript('OnTabPressed', tab)

    f.cancel = Kit.Button(f.form, {
        label = 'Cancel', variant = 'outline', width = FORM_COLUMN,
        tooltip = { 'Cancel', 'Leave the task as it was.' },
        onClick = function() self:CancelEdit() end,
    })
    f.cancel:SetPoint('BOTTOMRIGHT')
    f.cancel:Hide()
    Kit.Focusable(f.cancel):SetScript('OnTabPressed', tab)
    f.editing = Kit.Text(f.form, 'muted', 'muted')
    f.editing:SetPoint('LEFT', location, 'LEFT', 0, 0)
    f.editing:SetPoint('RIGHT', location, 'RIGHT', 0, 0)
    f.editing:SetWordWrap(false)
    f.editing:SetText('Editing a task on your list')
    f.editing:Hide()

    -- Footer: [x] Show completed ............ [Clear completed]
    f.showDone = Kit.LabeledCheckbox(f, 'showDone', 'Show completed', function(box)
        Kit.Check(app:Set('showCompleted', box:GetChecked() and true or false))
    end)
    f.showDone:SetPoint('BOTTOMLEFT', PAD, PAD + 3)
    -- Destructive: it deletes the completed tasks for good.
    f.clear = Kit.Button(f, {
        label = 'Clear completed', variant = 'destructive',
        onClick = function() ns.Command('ClearCompleted', ns.CharacterKey()) end,
    })
    f.clear:SetPoint('BOTTOMRIGHT', -PAD, PAD)

    -- The toolbar above the tasks: how many are left and, on the right, one
    -- button that enters select mode and, in it, says Cancel (same place, same
    -- width, so nothing moves). While selecting, a box on the left picks every
    -- task shown (or none) and shows the count, and the actions take the
    -- footer's place:
    --   5 to do .................................... [Multi-select]
    --   [x] 3 selected ............................. [   Cancel   ]
    --   ...
    --   [Mark done] [Location...] [Share...] [Delete]
    f.toolbar = CreateFrame('Frame', nil, f)
    f.toolbar:SetHeight(List.GRID.TOOLBAR)
    f.selMode = Kit.Button(f.toolbar, {
        label = 'Multi-select', variant = 'outline', size = 'sm',
        tooltip = { 'Multi-select', function()
            if self.selecting then return 'Stop selecting.' end
            return 'Pick several tasks to mark done, move, share or delete together. Shortcut: Ctrl-click or Shift-click a task.'
        end },
        onClick = function() self:SetSelecting(not self.selecting) end,
    })
    f.selMode:SetPoint('RIGHT', 0, 0)
    f.tally = Kit.Text(f.toolbar, 'muted', 'muted')
    f.tally:SetPoint('LEFT')
    f.tally:SetPoint('RIGHT', f.selMode, 'LEFT', -8, 0)
    f.tally:SetJustifyV('MIDDLE')
    f.tally:SetWordWrap(false)
    f.selAll = Kit.LabeledCheckbox(f.toolbar, 'selectAll', 'Select all', function() self:ToggleAll() end)
    f.selAll:SetPoint('LEFT', INDENT, 0)
    Kit.Tooltip(f.selAll, 'Select all', 'Pick every task shown, or none once they all are.')

    f.actions = CreateFrame('Frame', nil, f)
    f.actions:SetHeight(List.GRID.FOOTER)
    f.selDone = Kit.Button(f.actions, { label = 'Mark done', variant = 'outline', size = 'sm', onClick = function() self:BulkDone() end })
    f.selDone:SetPoint('LEFT', 0, 0)
    f.selPlace = Kit.Button(f.actions, {
        label = 'Location...', variant = 'outline', size = 'sm',
        onClick = function(button) self:BulkPlace(button) end,
    })
    f.selPlace:SetPoint('LEFT', f.selDone, 'RIGHT', 6, 0)
    f.selShare = Kit.Button(f.actions, {
        label = 'Share...', variant = 'outline', size = 'sm',
        onClick = function(button) self:BulkShareMenu(button) end,
    })
    f.selShare:SetPoint('LEFT', f.selPlace, 'RIGHT', 6, 0)
    f.selDelete = Kit.Button(f.actions, { label = 'Delete', variant = 'destructive', size = 'sm', onClick = function() self:BulkDelete() end })
    f.selDelete:SetPoint('LEFT', f.selShare, 'RIGHT', 6, 0)

    self.scroller = Kit.Scroller(f)
    f.elsewhere = Kit.Text(self.scroller.content, 'muted', 'muted')
    f.elsewhere:SetText('Elsewhere')
    f.elsewhere:Hide()

    f.empty = Kit.Text(self.scroller.content, 'body', 'muted')
    f.empty:SetPoint('TOPLEFT', 0, -4)
    self:BuildLayouts()
    self:Arrange()

    self:SetDraftPlace(nil)
    self:UpdateForm()
    f:HookScript('OnShow', function() self:Activate() end)
    f:HookScript('OnHide', function() self:Deactivate() end)
    return f
end

-- Quest tasks open the quest log on click, so they light up on hover; so
-- does every task while selecting. Selected tasks are tinted gold.
local ROW_HOVER_ALPHA, ROW_PICKED_ALPHA = 0.06, 0.14

local function atPlace(name) return 'Also at ' .. (name:gsub('^Any ', 'any ')) end

local function hoverRow(row)
    row.more:SetShown(not List.selecting)
    if row.quest or List.selecting then Kit.SetTint(row.band, ROW_HOVER_ALPHA) end
    local task = ns.tasks and ns.tasks:Get(row.taskID)
    if not (GameTooltip and task) or List.selecting or not (row.quest or #row.others > 0) then return end
    GameTooltip:SetOwner(row, 'ANCHOR_TOP')
    GameTooltip:SetText(Kit.Escape(task.text))
    for _, name in ipairs(row.others) do GameTooltip:AddLine(Kit.Escape(atPlace(name)), 1, 1, 1, true) end
    if row.quest then GameTooltip:AddLine('Click to show it in your quest log.', 1, 1, 1, true) end
    GameTooltip:Show()
end

local function leaveRow(row)
    -- Onto the checkbox or the ... button: still on the row.
    if row:IsMouseOver() then return end
    Kit.SetTint(row.band, 0)
    row.more:Hide()
    if GameTooltip and not List.selecting then GameTooltip:Hide() end
end

function List:Row(index)
    local row = self.rows[index]
    if row then return row end
    row = CreateFrame('Button', nil, self.scroller.content)
    row:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
    row:SetScript('OnClick', function(button, mouse)
        if mouse == 'RightButton' then
            if self.selecting then self:OpenBulkMenu(button) else self:OpenMenu(button, button.taskID) end
        elseif self.selecting then
            self:ClickSelect(button.taskID, button.index)
        elseif Kit.CtrlDown() or Kit.ShiftDown() then
            self:SetSelecting(true, button.taskID)
        elseif button.quest then
            ns.Quests.Show(button.quest)
        end
    end)

    row.band = row:CreateTexture(nil, 'BACKGROUND')
    Kit.Tint(row.band, 'text', 0)
    row.band:SetAllPoints(row)
    row.picked = row:CreateTexture(nil, 'BACKGROUND', nil, 1)
    Kit.Tint(row.picked, 'accent', 0)
    row.picked:SetAllPoints(row)
    row:SetScript('OnEnter', hoverRow)
    row:SetScript('OnLeave', leaveRow)

    -- The done box, or while selecting, the selection box.
    row.check = Kit.Checkbox(row, 'done', function(box)
        if self.selecting then
            self:ClickSelect(row.taskID, row.index)
        else
            ns.Command('SetDone', row.taskID, box:GetChecked() and true or false)
        end
    end)

    row.more = Kit.MoreButton(row, function(button) self:OpenMenu(button, row.taskID) end)

    row.text = Kit.Text(row, 'body', 'text')
    row.text:SetWordWrap(true)

    row.meta = Kit.Text(row, 'muted', 'muted')
    row.meta:SetPoint('TOPLEFT', row.text, 'BOTTOMLEFT', 0, -3)
    row.meta:SetWordWrap(true)

    -- '12 / 20', in line with the section's count.
    row.count = Kit.Text(row, 'body', 'muted')
    row.count:SetJustifyH('RIGHT')

    row.track = row:CreateTexture(nil, 'ARTWORK')
    Kit.Tint(row.track, 'text', 0.14)
    row.track:SetHeight(PROGRESS)
    row.progress = row:CreateTexture(nil, 'ARTWORK', nil, 1)
    Kit.Tint(row.progress, 'accent', 1)
    row.progress:SetHeight(PROGRESS)
    row.progress:SetPoint('TOPLEFT', row.track, 'TOPLEFT')

    -- Leaving the checkbox or the ... button may also leave the row.
    local function leaveChild() leaveRow(row) end
    row.check:HookScript('OnLeave', leaveChild)
    row.more:HookScript('OnLeave', leaveChild)

    self.rows[index] = row
    return row
end

-- A section header, styled like a quest log category: a tinted band with the
-- zone name in the accent color, an expand arrow, the open count and an add
-- button on the right. The zone you're in says "You are here". Click to expand
-- or collapse; the + starts a new task in that zone.
--   v Stormwind City                    You are here   3   +
local BAND_ALPHA, BAND_HOVER_ALPHA, BAND_FLASH_ALPHA = 0.10, 0.18, 0.40
local FLASH_SECONDS = 1.2

-- on: whether the mouse is on the header or its + button.
local function hoverHeader(header, on)
    Kit.SetTint(header.band, on and BAND_HOVER_ALPHA or header.restAlpha or BAND_ALPHA)
    header.add:SetShown(header.canAdd == true and not List.selecting and on)
end

function List:Header(index)
    local header = self.headers[index]
    if header then return header end
    header = CreateFrame('Button', nil, self.scroller.content)
    header:RegisterForClicks('LeftButtonUp')
    header:SetScript('OnClick', function(button) self:ToggleSection(button.key) end)
    header:SetHeight(HEADER)

    header.band = header:CreateTexture(nil, 'BACKGROUND')
    Kit.Tint(header.band, 'accent', BAND_ALPHA)
    header.band:SetAllPoints(header)
    header:SetScript('OnEnter', function() hoverHeader(header, true) end)
    header:SetScript('OnLeave', function() hoverHeader(header, header:IsMouseOver()) end)

    header.add = Kit.Button(header, {
        label = '+', icon = Kit.ICONS.plus, variant = 'ghost', size = 'icon-sm', width = ACTION,
        tooltip = { 'Add a task here', function()
            local section = self.sectionByKey and self.sectionByKey[header.key]
            if not section or section.key == Groups.NONE then return 'Start a new task with no location.' end
            if section.any then
                local place = Groups.SectionPlace(section)
                return place and 'Start a new task for ' .. place.label:gsub('^Any ', 'any ') .. '.' or 'Start a new task.'
            end
            return 'Start a new task in ' .. section.name .. '.'
        end },
        onClick = function() self:AddToSection(header.key) end,
    })
    header.add:SetPoint('RIGHT', -ACTION_INSET, 0)
    header.add:HookScript('OnEnter', function() hoverHeader(header, true) end)
    header.add:HookScript('OnLeave', function() hoverHeader(header, header:IsMouseOver()) end)

    -- The arrow is centered over the task checkboxes below it.
    header.toggle = Kit.Icon(header, 14, 'accent')
    -- While selecting, a box in its place selects the whole section.
    header.pick = Kit.Checkbox(header, 'pickSection', function(box)
        self:SelectSection(header.key, box:GetChecked() and true or false)
    end)
    header.pick:Hide()

    header.count = Kit.Text(header, 'muted', 'muted')
    header.count:SetPoint('RIGHT', -COUNT_INSET, 0)
    header.count:SetJustifyH('RIGHT')
    header.count:SetJustifyV('MIDDLE')

    header.hereLabel = Kit.Text(header, 'muted', 'muted')
    header.hereLabel:SetPoint('RIGHT', header.count, 'LEFT', -12, 0)
    header.hereLabel:SetJustifyV('MIDDLE')

    header.name = Kit.Text(header, 'emphasis', 'accent')
    header.name:SetJustifyV('MIDDLE')
    header.name:SetWordWrap(false)

    self.headers[index] = header
    return header
end

-- The name fills the space up to the note ("You are here", if shown) or the count.
local function layoutHeader(header, section, indent)
    local note = section.here and 'You are here' or section.repeats and ns.Schedule.ResetsIn(section.repeats)
    header.hereLabel:SetText(note or '')
    header.hereLabel:SetShown(note ~= nil)
    header.toggle:ClearAllPoints()
    header.toggle:SetPoint('CENTER', header, 'LEFT', indent + CHECK / 2, 0)
    header.pick:ClearAllPoints()
    header.pick:SetPoint('LEFT', header, 'LEFT', indent, 0)
    header.name:ClearAllPoints()
    header.name:SetPoint('LEFT', header, 'LEFT', indent + CHECK + GAP, 0)
    header.name:SetPoint('RIGHT', note and header.hereLabel or header.count, 'LEFT', -8, 0)
    header.restAlpha = section.bare and 0 or BAND_ALPHA
    header.canAdd = section.repeats == nil
    hoverHeader(header, header:IsMouseOver())
end

local function sortTasks(tasks, here)
    table.sort(tasks, function(a, b)
        if a.done ~= b.done then return not a.done end
        local aHere, bHere = here[a.id] == true, here[b.id] == true
        if aHere ~= bHere then return aHere end
        local sooner = Due.Before(a, b)
        if sooner ~= nil then return sooner end
        return a.id < b.id
    end)
end

-- Where you are, for Views.Here.
function List:HereNow()
    local state = ns.hereState:Read()
    local ids = {}
    for _, id in ipairs(state.ids) do ids[id] = true end
    return { zone = state.zone, zoneMapID = state.zoneMapID, faction = ns.Locator.Faction(), ids = ids }
end

function List:Render()
    local f = self.frame
    if not f or not f:IsShown() then return end

    local here = self:HereNow()
    local character = ns.CharacterKey()
    local showDone = app:Get('showCompleted')
    f.showDone:SetChecked(showDone)
    f.keep:SetChecked(app:Get('keepLocation'))
    f.showDone:FitLabel()
    f.keep:FitLabel()

    local tasks = {}
    self.anyDone = false
    self.sectionKeys = {}
    self.sectionByKey = {}
    for _, task in ipairs(ns.tasks and ns.tasks:All() or {}) do
        if Match.Visible(task, character) then
            for _, keyOf in ipairs({ Groups.KeyOfPlace, Groups.ServiceKey }) do
                for _, key in ipairs(Groups.KeysOf(task, keyOf)) do self.sectionKeys[key] = true end
            end
            if task.repeats then self.sectionKeys['#' .. task.repeats] = true end
            if task.done and not task.repeats then self.anyDone = true end
            if showDone or not task.done then tasks[#tasks + 1] = task end
        end
    end
    sortTasks(tasks, here.ids)
    f.clear:SetEnabled(self.anyDone)

    local sections, empty = self:SectionsFor(tasks, here)
    self:FitHeader()
    self:FitForm()
    f.tally:SetText(self:Tally(sections))

    -- Only tasks on show stay selected.
    if self.selecting then
        local shown = {}
        for _, section in ipairs(sections) do
            for _, task in ipairs(section.tasks) do shown[task.id] = true end
        end
        for id in pairs(self.selected) do
            if not shown[id] then self.selected[id] = nil end
        end
    end

    -- Lay out at full width; if that overflows, again with room for the scrollbar.
    local width = self:FitScroller(false)
    local y = self:LayoutSections(sections, width)
    if y > (self.scroller.scroll:GetHeight() or 0) then
        width = self:FitScroller(true)
        y = self:LayoutSections(sections, width)
    end

    f.empty:SetWidth(width)
    f.empty:SetShown(#sections == 0)
    if #sections == 0 then
        f.empty:SetText(empty)
        y = f.empty:GetStringHeight() + 8
    end
    self.scroller:SetContentHeight(y, width)
    self:UpdateSelectionBar()
end

-- Places the section headers and rows; returns the content height.
-- Sections: from Core/Groups.lua and Core/Views.lua. plain: only its rows.
-- bare: its header has no band. heading: "Elsewhere" goes above it.
function List:LayoutSections(sections, width)
    local y, rowCount, headerCount = 0, 0, 0
    local items = {}
    -- Without bands there's nothing to sit inside, so rows start at the edge.
    local indent = 0
    for _, section in ipairs(sections) do
        if not section.plain and not section.bare then indent = INDENT end
    end
    self.frame.selAll:ClearAllPoints()
    self.frame.selAll:SetPoint('LEFT', indent, 0)
    self.frame.elsewhere:Hide()
    self.headerByKey, self.order = {}, {}
    for _, section in ipairs(sections) do
        self.sectionByKey[section.key] = section
        local open = section.plain or self:IsOpen(section.key)
        if section.heading then
            local heading = self.frame.elsewhere
            y = y + (y > 0 and SECTION_GAP or 0)
            heading:ClearAllPoints()
            heading:SetPoint('TOPLEFT', 0, -y)
            heading:Show()
            local height = heading:GetStringHeight()
            items[#items + 1] = { frame = heading, y = y, height = height }
            y = y + height + SECTION_GAP
        end
        if not section.plain then
            headerCount = headerCount + 1
            local header = self:Header(headerCount)
            header.key = section.key
            header.y = y
            self.headerByKey[section.key] = header
            header:SetWidth(width)
            header:ClearAllPoints()
            header:SetPoint('TOPLEFT', 0, -y)
            header.toggle.open = open
            header.toggle:Set(open and Kit.ICONS.expanded or Kit.ICONS.collapsed, open and '-' or '+')
            header.name:SetText(Kit.Escape(section.name))
            header.count:SetText(section.open > 0 and tostring(section.open) or 'done')
            header.toggle:SetShown(not self.selecting)
            header.pick:SetShown(self.selecting == true)
            if self.selecting then header.pick:SetChecked(self:SectionPicked(section)) end
            layoutHeader(header, section, indent)
            header:Show()
            items[#items + 1] = { frame = header, y = y, height = HEADER }
            y = y + HEADER + (open and 4 or 0)
        end

        if open then
            for _, task in ipairs(section.tasks) do
                rowCount = rowCount + 1
                local row = self:Row(rowCount)
                local height = self:LayoutRow(row, task, section, y, width, indent)
                self.order[#self.order + 1] = task.id
                row.index = #self.order
                items[#items + 1] = { frame = row, y = y, height = height - ROW_GAP, alpha = row:GetAlpha() }
                y = y + height
            end
        end
        if open then
            y = y + SECTION_GAP
        else
            y = y + (section.bare and 2 or 4 + SECTION_GAP)
        end
    end
    for index = headerCount + 1, #self.headers do self.headers[index]:Hide() end
    for index = rowCount + 1, #self.rows do self.rows[index]:Hide() end
    self.scroller:SetItems(items)
    return y
end

-- Places a task's row in a section at y and returns its height.
function List:LayoutRow(row, task, section, y, width, indent)
    local textX = indent + CHECK + GAP
    local have = ns.Shopping.Have(task)
    row.count:SetShown(have ~= nil and have ~= false)
    row.count:SetText(have and Kit.ColorText(have, 'text') .. ' / ' .. task.item.count or '')
    local textWidth = math.max(40, width - textX - COUNT_INSET - (have and row.count:GetStringWidth() + GAP or 0))
    row.taskID = task.id
    if row.quest ~= task.quest then
        row.quest = task.quest
        if not row.quest then Kit.SetTint(row.band, 0) end
    end
    row:SetWidth(width)
    row:ClearAllPoints()
    row:SetPoint('TOPLEFT', 0, -y)

    local picked = self.selecting and self.selected[task.id] == true
    if self.selecting then row.check:SetChecked(picked) else row.check:SetChecked(task.done) end
    Kit.SetTint(row.picked, picked and ROW_PICKED_ALPHA or 0)
    row.more:SetShown(not self.selecting and row:IsMouseOver())
    row.text:SetWidth(textWidth)
    local mark = ''
    if task.quest then
        local _, size = row.text:GetFont()
        mark = Kit.AtlasMarkup(Kit.ICONS.quests, (tonumber(size) or 12) + 2)
    end
    row.text:SetText(mark .. Kit.Escape(task.text))

    local inside, others = Groups.Detail(task, section)
    row.others = others
    local meta = {}
    meta[#meta + 1] = not section.repeats and ns.Schedule.Describe(task) or nil
    meta[#meta + 1] = inside and Kit.Escape(inside)
    if #others > 0 then meta[#meta + 1] = #others == 1 and '+1 place' or string.format('+%d places', #others) end
    if task.owner == nil then meta[#meta + 1] = 'All characters' end
    for index = 2, #meta do meta[index] = meta[index]:gsub('^Any ', 'any ') end
    row.meta:SetWidth(textWidth)
    row.meta:SetText(table.concat(meta, ', '))
    row.meta:SetShown(#meta > 0)

    row:SetAlpha(task.done and 0.55 or 1)

    -- The box and the ... line up with the first line of text.
    local textY, checkY = Kit.FirstLineOffsets(row.text, CHECK)
    row.text:SetPoint('TOPLEFT', textX, -textY)
    row.check:SetPoint('TOPLEFT', indent, -checkY)
    row.count:SetPoint('TOPRIGHT', -COUNT_INSET, -textY)
    row.more:SetPoint('TOPRIGHT', -ACTION_INSET, -textY)

    local height = textY + row.text:GetStringHeight()
    if #meta > 0 then height = height + 3 + row.meta:GetStringHeight() end
    local bar = have and self:ShowsBars()
    row.track:SetShown(bar == true)
    row.progress:SetShown(bar == true and have > 0)
    if bar then
        local length = width - textX - COUNT_INSET
        row.track:SetPoint('TOPLEFT', textX, -(height + PROGRESS_GAP))
        row.track:SetWidth(length)
        row.progress:SetWidth(math.max(1, length * math.min(1, have / task.item.count)))
        height = height + PROGRESS_GAP + PROGRESS
    end
    height = math.max(checkY + CHECK + 2, height) + ROW_GAP
    row:SetHeight(height)
    row:Show()
    return height
end

-- Whether a section shows its tasks. Sections are open until you close them,
-- except where the layout starts them closed (foldsElsewhere).
function List:IsOpen(key)
    if self.layout.foldsElsewhere then return Groups.ParseCollapsed(app:Get('openedZones'))[key] == true end
    return Groups.ParseCollapsed(app:Get('collapsedZones'))[key] ~= true
end

-- collapsed: true/false, or nil to toggle.
function List:SetSectionCollapsed(key, collapsed)
    if collapsed == nil then collapsed = self:IsOpen(key) end
    local setting, listed = 'collapsedZones', collapsed
    if self.layout.foldsElsewhere then setting, listed = 'openedZones', not collapsed end
    local saved = app:Get(setting)
    local updated = Groups.SetCollapsed(saved, key, listed, self.sectionKeys)
    if updated ~= saved then Kit.Check(app:Set(setting, updated)) end
end

function List:ToggleSection(key)
    self:SetSectionCollapsed(key, nil)
end

-- The title and the lines beside it, sized to their fonts once those are
-- ready (Render runs again when fonts settle).
function List:FitHeader()
    local f = self.frame
    for text, usual in pairs({ [f.title] = TITLE_H, [f.here] = LINE_H }) do
        local height = text:GetStringHeight() or 0
        text:SetHeight(height > 0 and height or usual)
    end
end

-- The form's right column fits Keep and its switch at any text size.
function List:FitForm()
    local f = self.frame
    local width = math.max(FORM_COLUMN, math.ceil(f.keep:GetWidth() + 6 + f.keep.label:GetStringWidth()))
    for _, button in ipairs({ f.add, f.cancel }) do
        button.fixedWidth = width
        button:Fit()
    end
end

function List:Tally(sections)
    local open, shown, seen = 0, 0, {}
    for _, section in ipairs(sections) do
        for _, task in ipairs(section.tasks) do
            if (self.layoutID ~= 'here' or section.key == Views.HERE) and not seen[task.id] then
                seen[task.id] = true
                shown = shown + 1
                if not task.done then open = open + 1 end
            end
        end
    end
    local where = self.layoutID == 'here' and ' here' or ''
    if open > 0 then return string.format('%d to do%s', open, where) end
    if shown > 0 then return 'All done' .. where end
    return where ~= '' and 'Nothing to do here' or ''
end

function List:RequestRender()
    if self.view then Kit.Check(self.view:After(0, 'render', function() self:Render() end)) end
end

function List:Activate()
    if self.view then self.view:Cancel() end
    local view = app:Scope()
    self.view = view
    local f = self.frame
    if self.layoutID ~= app:Get('windowLayout') then self:Arrange() end
    view:Watch(Kit.SelectPlacement(f), function(values) Kit.ApplyPlacement(f, values) end)
    view:Watch(ns.tasksState:Select(function(state) return state.revision end), function() self:RequestRender() end)
    view:Watch(ns.hereState:Select(function(state) return state end), function() self:RequestRender() end)
    view:Watch(ns.dayState:Select(function(state) return state.today end), function() self:RequestRender() end)
    view:Watch(ns.bagState:Select(function(state) return state.revision end), function() self:RequestRender() end)
    view:Watch(ns.vendorState:Select(function(state) return state.revision end), function() self:RequestRender() end)
    view:Watch(app:SelectSettings(function(values) return values.windowLayout end), function(layout)
        if layout == self.layoutID then return end
        Kit.Check(view:After(0, 'arrange', function()
            self:Arrange()
            self:Render()
        end))
    end)
    view:Watch(app:SelectAppearance(function(value) return value end), function() self:RequestRender() end)
    view:Watch(app:SelectSettings(function(values)
        return {
            showCompleted = values.showCompleted, keepLocation = values.keepLocation,
            collapsedZones = values.collapsedZones, openedZones = values.openedZones,
        }
    end), function() self:RequestRender() end)
    view:Watch(app:SelectSettings(function(values) return values.listScrollFade end), function() self.scroller:Fade() end)
    self:Render()
end

function List:Deactivate()
    self:CancelEdit()
    if self.selecting then self:SetSelecting(false) end
    ns.PlaceDropdown:Close()
    if app:Get('keepLocation') then self:ShowDraftPlace() else self:SetDraftPlace(nil) end
    ns.PlacePicker:Close()
    if self.view then
        self.view:Cancel()
        self.view = nil
    end
end

-- Location and Add wait until there's something to add (or save).
function List:UpdateForm()
    local f = self.frame
    if not (f and f.add and f.location) then return end
    local ready = f.input:GetText():match('%S') ~= nil
    if ready and not self.formReady and not self.editing and not self.draftPlace then
        self:SetDraftPlace(self:PagePlace())
    end
    self.formReady = ready
    f.add:SetEnabled(ready)
    if not ready and ns.PlaceDropdown:IsOpen() then self:CloseLocations() end
    f.location:SetEnabled(ready)
end

-- pinHere: Shift+Enter, which ignores the Location field and pins to where you are.
function List:Submit(pinHere)
    local input = self.frame.input
    local text = input:GetText()
    local ok, task
    if self.editing then
        ok = ns.Command('SetText', self.editing, text, ns.Shopping.ItemIn(input))
        if ok then self:CancelEdit() end
    else
        ok, task = ns.AddTask(text, pinHere or self.draftPlace, ns.Shopping.ItemIn(input))
        -- Make sure the new task is visible, even if its section was collapsed.
        if ok and type(task) == 'table' then self:ShowTask(task) end
        -- "Keep location" leaves the place filled in for the next task.
        if ok and not app:Get('keepLocation') then self:SetDraftPlace(nil) end
    end
    -- Focus returns to the task box for the next one.
    if ok then
        input:SetText('')
        input:SetFocus()
        self:UpdateForm()
    end
end

-- The header's "+": fill in that section's zone and put the cursor in the
-- task box. "No location" clears the location instead. The zone comes from the
-- location search when it knows the name, else from the section's tasks.
function List:AddToSection(key)
    local f = self.frame
    if not f then return end
    self:CancelEdit()
    self:CloseLocations()
    local section = self.sectionByKey and self.sectionByKey[key]
    local place
    if section and section.key ~= Groups.NONE then
        place = ns.Locator.ZonePlaceNamed(section.key) or Groups.SectionPlace(section)
    end
    self:SetDraftPlace(place)
    f.input:SetFocus()
    self:UpdateForm()
end

-- Tab order of the new-task form. Hidden or disabled fields are skipped.
function List:FocusNext(from, backwards)
    local f = self.frame
    Kit.FocusNext({ f.input, f.location, f.add.focus, f.keep.focus, f.cancel.focus }, from, backwards)
end

-- The location the next added task gets (nil = none).
function List:SetDraftPlace(place)
    self.draftPlace = place
    self:ShowDraftPlace()
end

-- Puts the chosen location's name back in the field, dropping any search text.
function List:ShowDraftPlace()
    local field = self.frame and self.frame.location
    if not field then return end
    self.locationBrowsed = false
    field:SetText(self.draftPlace and self.draftPlace.label or '')
    setPlaceholder(field)
end

-- The ID of the item the task being typed is about, or nil.
function List:DraftItem()
    local item = ns.Shopping.ItemIn(self.frame.input)
    return item and item.id
end

function List:OpenLocations(query)
    local f = self.frame
    ns.PlaceDropdown:Open(f.location, {
        right = f.form,
        allowNone = true,
        query = query,
        item = self:DraftItem(),
        onChoose = function(place)
            self:SetDraftPlace(place)
            f.location:SetFocus()
        end,
    })
end

function List:CloseLocations()
    ns.PlaceDropdown:Close()
    self:ShowDraftPlace()
end

-- Typing in the field searches; clearing it shows the quick choices again.
function List:SearchLocations(text)
    self.locationBrowsed = true
    local dropdown = ns.PlaceDropdown
    if dropdown:IsOpen() then dropdown:SetQuery(text) else self:OpenLocations(text) end
end

-- Down/Up open the list, then move through it.
function List:LocationArrow(key)
    local delta = (key == 'DOWN' and 1) or (key == 'UP' and -1)
    if not delta then return end
    local dropdown = ns.PlaceDropdown
    if not dropdown:IsOpen() then
        self:OpenLocations('')
        return
    end
    self.locationBrowsed = true
    dropdown:Move(delta)
end

-- Enter picks the highlighted location while the list is open, and otherwise
-- adds the task, like Enter in any field of a web form.
function List:LocationEnter()
    local dropdown = ns.PlaceDropdown
    if dropdown:IsOpen() then
        dropdown:ChooseSelected()
    else
        self:Submit(Kit.ShiftDown())
    end
end

-- Tab after typing or arrowing keeps the highlighted location ("wetl", Tab
-- picks Wetlands). Tabbing straight through changes nothing.
function List:LocationTab(backwards)
    local dropdown = ns.PlaceDropdown
    if dropdown:IsOpen() then
        if self.locationBrowsed then dropdown:ChooseSelected() end
        self:CloseLocations()
    end
    self:FocusNext(self.frame.location, backwards)
end

function List:BeginEdit(id)
    local task = ns.tasks and ns.tasks:Get(id)
    if not task then return end
    local f = self.frame
    if self.selecting then self:SetSelecting(false) end
    self.editing = id
    f.input:SetText(task.text)
    f.input:SetFocus()
    f.add.label:SetText('Save')
    self:CloseLocations()
    self:ShowEditing(true)
end

function List:CancelEdit()
    if not self.editing then return end
    self.editing = nil
    local f = self.frame
    f.input:SetText('')
    f.add.label:SetText('Add')
    self:ShowEditing(false)
end

function List:ShowEditing(on)
    local f = self.frame
    for _, part in ipairs({ f.location, f.keep }) do part:SetShown(not on) end
    for _, part in ipairs({ f.editing, f.cancel }) do part:SetShown(on) end
    self:UpdateForm()
end

-- Escape in the task box: stops editing, or drops the task being typed.
function List:DropDraft()
    if self.editing then return self:CancelEdit() end
    self.frame.input:SetText('')
    if not app:Get('keepLocation') then self:SetDraftPlace(nil) end
    self:UpdateForm()
end

-- A menu item for each of these locations: directly in the menu when the task
-- has one location, else under a submenu named `label`, by their names.
--   suffix(location): '...' when picking it asks for more, else ''
local function perLocation(root, label, task, locations, suffix, run)
    if #locations == 0 then return nil end
    if #Places.Of(task) == 1 then
        return root:CreateButton(label .. suffix(locations[1]), function() run(locations[1]) end)
    end
    local submenu = root:CreateButton(label)
    for _, location in ipairs(locations) do
        submenu:CreateButton(Kit.Escape(location.place.label) .. suffix(location), function() run(location) end)
    end
    return submenu
end

local function asks() return '...' end
local function acts() return '' end

function List:AddLocationItems(root, owner, task)
    local id, locations = task.id, Places.Of(task)
    local item = task.item and task.item.id
    if #locations == 0 then
        root:CreateButton('Set location...', function()
            ns.PlacePicker:Open(owner, { item = item, onChoose = function(place) ns.Command('SetPlace', id, place) end })
        end)
        return
    end
    perLocation(root, 'Change location', task, locations, asks, function(location)
        local key = Places.Key(location.place)
        ns.PlacePicker:Open(owner, { item = item, onChoose = function(place) ns.Command('ReplacePlace', id, key, place) end })
    end)
    root:CreateButton('Add another place to this task...', function()
        ns.PlacePicker:Open(owner, {
            title = 'Add another place',
            item = item,
            onChoose = function(place) ns.Command('AddPlace', id, place) end,
        })
    end)
    local remove = perLocation(root, 'Remove location', task, locations, acts, function(location)
        ns.Command('RemovePlace', id, Places.Key(location.place))
    end)
    if #locations > 1 then
        remove:CreateDivider()
        remove:CreateButton('All locations', function() ns.Command('SetPlace', id, nil) end)
    end
end

-- For a task about an item: zones to farm it in, each on or off the task.
function List:AddFarmingItems(root, task)
    if not task.item then return end
    local id = task.id
    local submenu = root:CreateButton('Farming spots')
    local spots = ns.Farming.Spots(task.item.id)
    for _, spot in ipairs(spots) do
        local place = spot.place
        local key = Places.Key(place)
        local function chosen()
            local current = ns.tasks:Get(id)
            return current ~= nil and Places.Find(current, key) ~= nil
        end
        submenu:CreateCheckbox(Kit.Escape(string.format('%s (%s)', place.label, ns.Farming.Reason(spot))), chosen, function()
            if chosen() then ns.Command('RemovePlace', id, key) else ns.Command('AddPlace', id, place) end
        end)
    end
    if #spots == 0 then
        submenu:CreateButton('None known yet. Loot one and that zone is listed here.'):SetEnabled(false)
    end
end

-- For a task about an item: anywhere that sells it, each on or off the task.
function List:AddBuyingItems(root, task)
    if not task.item then return end
    local id = task.id
    local submenu = root:CreateButton('Where to buy it')
    for _, service in ipairs({ 'auction', 'vendor' }) do
        local data = ns.ServiceData[service]
        local place = ns.Services.Place(service, data.forItem and task.item.id or nil)
        local key = Places.Key(place)
        local function chosen()
            local current = ns.tasks:Get(id)
            return current ~= nil and Places.Find(current, key) ~= nil
        end
        local label = data.label
        if data.learned then
            local known = #ns.Services.Spots(place, ns.Locator.Faction())
            label = string.format('%s (%s)', label, known == 0 and 'none found yet' or known .. ' found')
        end
        submenu:CreateCheckbox(label, chosen, function()
            if chosen() then ns.Command('RemovePlace', id, key) else ns.Command('AddPlace', id, place) end
        end)
    end
end

-- When these tasks are for: any time, a date, or every reset.
function List:AddWhenItems(root, ids)
    local today = ns.Schedule.Today()
    local submenu = root:CreateButton('When')
    local anyQuest = false
    for _, id in ipairs(ids) do anyQuest = anyQuest or ns.tasks:Get(id).quest ~= nil end
    local function choice(menu, label, due, repeats)
        menu:CreateRadio(label, function()
            for _, id in ipairs(ids) do
                local task = ns.tasks:Get(id)
                if not task or task.due ~= due or task.repeats ~= repeats then return false end
            end
            return true
        end, function()
            for _, id in ipairs(ids) do ns.Command('SetWhen', id, due, repeats) end
        end)
    end

    choice(submenu, 'Any time')
    submenu:CreateDivider()
    for days = 0, 6 do
        local date = Due.Add(today, days)
        choice(submenu, Due.Text(date, today), date)
    end
    local later = submenu:CreateButton('Due later')
    for week = 1, WEEKS_AHEAD do
        local first = Due.Add(today, week * 7)
        local days = later:CreateButton(string.format('%s to %s', Due.Name(first, today), Due.Name(Due.Add(first, 6), today)))
        for day = 0, 6 do
            local date = Due.Add(first, day)
            choice(days, string.format('%s, %s', Due.Weekday(date), Due.Name(date, today)), date)
        end
    end
    if anyQuest then return end
    submenu:CreateDivider()
    if ns.Schedule.Knows('daily') then choice(submenu, 'Every day, unticked at the daily reset', nil, 'daily') end
    if ns.Schedule.Knows('weekly') then choice(submenu, 'Every week, unticked at the weekly reset', nil, 'weekly') end
end

function List:AddWaypointItems(root, task)
    local id = task.id
    if ns.Waypoints.Target(task) == 'quest' then
        root:CreateButton('Set waypoint', function() ns.Waypoints.Set(ns.tasks:Get(id)) end)
        return
    end
    local locations, saved = Places.Of(task), {}
    for _, location in ipairs(locations) do
        if ns.Waypoints.Target(task, location) == 'saved' then saved[#saved + 1] = location end
    end
    local function pick(location) ns.WaypointPicker:Start(id, Places.Key(location.place)) end
    perLocation(root, 'Set waypoint', task, locations, function(location)
        return ns.Waypoints.Target(task, location) == 'pick' and '...' or ''
    end, function(location)
        if ns.Waypoints.Target(task, location) == 'pick' then return pick(location) end
        ns.Waypoints.Set(task, location)
    end)
    perLocation(root, 'Change waypoint', task, saved, asks, pick)
    perLocation(root, 'Remove waypoint', task, saved, acts, function(location)
        ns.Command('SetWaypoint', id, nil, Places.Key(location.place))
    end)
end

-- Copies a task, then asks where the copy belongs: usually why you'd want one.
-- Closing the picker leaves the copy where the original is.
function List:Duplicate(owner, id, popup)
    local task = ns.tasks:Get(id)
    if not task then return end
    local ok, copy = ns.Command('Duplicate', id, task.quest ~= nil and ns.Quests.InLog(task.quest))
    if not ok then return end
    if popup then popup:ListCopy(id, copy.id) end
    ns.PlacePicker:Open(owner, {
        title = 'Location for the copy',
        item = copy.item and copy.item.id,
        onChoose = function(place) ns.Command('SetPlace', copy.id, place) end,
    })
end

-- popup: ns.Popup when the task is one of its rows. Selecting is the list's
-- own, so the popup's menu leaves it out.
function List:OpenMenu(owner, id, popup)
    local task = id and ns.tasks and ns.tasks:Get(id)
    if not task then return end
    Kit.Menu(owner, function(root)
        root:CreateTitle(Kit.Escape(shorten(task.text, 40)))
        if task.quest then
            root:CreateButton('Show in quest log', function() ns.Quests.Show(task.quest) end)
        end
        self:AddLocationItems(root, owner, task)
        self:AddBuyingItems(root, task)
        self:AddFarmingItems(root, task)
        self:AddWaypointItems(root, task)
        self:AddWhenItems(root, { id })
        root:CreateDivider()
        root:CreateCheckbox('Shared by all characters', function()
            local current = ns.tasks:Get(id)
            return current ~= nil and current.owner == nil
        end, function()
            local current = ns.tasks:Get(id)
            if not current then return end
            if current.owner == nil then
                local character = ns.CharacterKey()
                if not character then return ns.Notify("Your character isn't known yet.") end
                ns.Command('SetOwner', id, character)
            else
                ns.Command('SetOwner', id, nil)
            end
        end)
        root:CreateButton('Edit text', function()
            self:Open()
            self:BeginEdit(id)
        end)
        root:CreateButton('Copy as a separate task...', function() self:Duplicate(owner, id, popup) end)
        if not popup then root:CreateButton('Select', function() self:SetSelecting(true, id) end) end
        root:CreateButton('Delete', function() ns.Command('Remove', id) end)
    end)
end

---------------------------------------------------------------- selecting
-- Select mode: the toolbar's Multi-select button above the tasks, Ctrl- or
-- Shift-clicking a task, or Select in a task's menu. Click tasks (or their boxes) to pick them,
-- Shift-click for everything between, a section's box for all of it. The
-- toolbar shows the count and the actions; Cancel (or closing the list) ends it.

-- on: true/false. firstID: a task to start with.
function List:SetSelecting(on, firstID)
    on = on == true
    if on then self:CancelEdit() end
    self.selecting = on
    self.selected, self.anchor = {}, nil
    if on and firstID then
        self.selected[firstID] = true
        self.anchor = firstID
    end
    if self.frame then
        self:Render()
        self:UpdateSelectionBar()
    end
end

function List:SelectedIDs()
    local ids = {}
    for id in pairs(self.selected or {}) do ids[#ids + 1] = id end
    table.sort(ids)
    return ids
end

-- A click on a task while selecting: flip it, or with Shift, pick everything
-- from the last task clicked to this one. index: the row clicked, as a task in
-- several zones has a row in each; the range runs to the last task's nearest.
function List:ClickSelect(id, index)
    if not id then return end
    local from = self.anchor and Kit.ShiftDown() and self.anchor
    if from then
        local a, b = nil, index
        for each, shown in ipairs(self.order or {}) do
            if shown == id and not b then b = each end
        end
        for each, shown in ipairs(self.order or {}) do
            if b and shown == from and (not a or math.abs(each - b) < math.abs(a - b)) then a = each end
        end
        if a and b then
            if a > b then a, b = b, a end
            for each = a, b do self.selected[self.order[each]] = true end
        else
            self.selected[id] = true
        end
    else
        self.selected[id] = not self.selected[id] or nil
    end
    self.anchor = id
    self:Render()
end

function List:SectionPicked(section)
    if #section.tasks == 0 then return false end
    for _, task in ipairs(section.tasks) do
        if not self.selected[task.id] then return false end
    end
    return true
end

function List:SelectSection(key, on)
    local section = self.sectionByKey and self.sectionByKey[key]
    if not section then return end
    for _, task in ipairs(section.tasks) do self.selected[task.id] = on or nil end
    self:Render()
end

local function allDone(ids)
    for _, id in ipairs(ids) do
        local task = ns.tasks:Get(id)
        if task and not task.done then return false end
    end
    return #ids > 0
end

-- Every task shown (in open sections), in order.
function List:ShownIDs()
    return self.order or {}
end

function List:AllShownPicked()
    local shown = self:ShownIDs()
    if #shown == 0 then return false end
    for _, id in ipairs(shown) do
        if not self.selected[id] then return false end
    end
    return true
end

-- The toolbar's Select all box: picks every task shown, or none once they
-- all are (and starts selecting, if it wasn't).
function List:ToggleAll()
    if not self.selecting then
        self:SetSelecting(true)
        for _, id in ipairs(self:ShownIDs()) do self.selected[id] = true end
    elseif self:AllShownPicked() then
        self.selected = {}
    else
        for _, id in ipairs(self:ShownIDs()) do self.selected[id] = true end
    end
    self.anchor = nil
    self:Render()
end

function List:UpdateSelectionBar()
    local f = self.frame
    if not (f and f.selAll) then return end
    local on = self.selecting == true
    f.actions:SetShown(on)
    f.selAll:SetShown(on)
    f.tally:SetShown(not on)
    f.showDone:SetShown(not on)
    f.clear:SetShown(not on)
    -- As wide as the wider of its two labels, so it stays put.
    local mode = f.selMode
    local widest = 0
    for _, text in ipairs({ 'Multi-select', 'Cancel' }) do
        mode.label:SetText(text)
        widest = math.max(widest, mode.label:GetStringWidth() or 0)
    end
    mode.label:SetText(on and 'Cancel' or 'Multi-select')
    mode.fixedWidth = math.ceil(widest) + mode.sizeSpec.pad * 2
    mode:Fit()
    mode:SetEnabled(on or #self:ShownIDs() > 0)
    if not on then return end
    local ids = self:SelectedIDs()
    local any = #ids > 0
    f.selAll:SetChecked(self:AllShownPicked())
    f.selAll.label:SetText(any and string.format('%d selected', #ids) or 'Select all')
    f.selAll:FitLabel()
    f.selDone.label:SetText(allDone(ids) and 'Not done' or 'Mark done')
    for _, button in ipairs({ f.selDone, f.selPlace, f.selShare, f.selDelete }) do button:SetEnabled(any) end
end

-- Mark done, or not done when all of them are.
function List:BulkDone()
    local ids = self:SelectedIDs()
    local done = not allDone(ids)
    for _, id in ipairs(ids) do ns.Command('SetDone', id, done) end
end

function List:BulkSetPlace(place)
    for _, id in ipairs(self:SelectedIDs()) do ns.Command('SetPlace', id, place) end
end

function List:BulkPlace(owner)
    local ids = self:SelectedIDs()
    if #ids == 0 then return end
    ns.PlacePicker:Open(owner, { allowNone = true, onChoose = function(place) self:BulkSetPlace(place) end })
end

-- shared: true for all characters, false for this one.
function List:BulkShare(shared)
    local owner = nil
    if not shared then
        owner = ns.CharacterKey()
        if not owner then return ns.Notify("Your character isn't known yet.") end
    end
    for _, id in ipairs(self:SelectedIDs()) do ns.Command('SetOwner', id, owner) end
end

-- Copies the selected tasks in the order they're listed.
function List:BulkCopy()
    local tasks, seen = {}, {}
    for _, id in ipairs(self:ShownIDs()) do
        if self.selected[id] and not seen[id] then
            seen[id] = true
            tasks[#tasks + 1] = ns.tasks:Get(id)
        end
    end
    for _, id in ipairs(self:SelectedIDs()) do
        if not seen[id] then tasks[#tasks + 1] = ns.tasks:Get(id) end
    end
    ns.ShareText:OpenCopy(tasks)
end

function List:BulkShareMenu(owner)
    Kit.Menu(owner, function(root)
        root:CreateButton('Shared by all characters', function() self:BulkShare(true) end)
        root:CreateButton('This character only', function() self:BulkShare(false) end)
        root:CreateDivider()
        root:CreateButton('Export...', function() self:BulkCopy() end)
    end)
end

function List:BulkDelete()
    local ids = self:SelectedIDs()
    if #ids == 0 then return end
    ns.Confirm:Open({
        title = #ids == 1 and 'Delete 1 task?' or string.format('Delete %d tasks?', #ids),
        body = "This can't be undone.",
        confirm = 'Delete',
        onConfirm = function()
            for _, id in ipairs(ids) do ns.Command('Remove', id) end
            self:SetSelecting(false)
        end,
    })
end

-- Right-click while selecting: the same actions, for all the selected tasks.
function List:OpenBulkMenu(owner)
    local ids = self:SelectedIDs()
    if #ids == 0 then return end
    Kit.Menu(owner, function(root)
        root:CreateTitle(#ids == 1 and '1 task' or string.format('%d tasks', #ids))
        root:CreateButton(allDone(ids) and 'Mark not done' or 'Mark done', function() self:BulkDone() end)
        root:CreateButton('Set location...', function() self:BulkPlace(owner) end)
        root:CreateButton('Remove location', function() self:BulkSetPlace(nil) end)
        self:AddWhenItems(root, ids)
        root:CreateDivider()
        root:CreateButton('Shared by all characters', function() self:BulkShare(true) end)
        root:CreateButton('This character only', function() self:BulkShare(false) end)
        root:CreateButton('Export...', function() self:BulkCopy() end)
        root:CreateDivider()
        root:CreateButton(#ids == 1 and 'Delete 1 task...' or string.format('Delete %d tasks...', #ids),
            function() self:BulkDelete() end)
    end)
end

---------------------------------------------------------------- from the map
-- Opens the list at a section (key) with these tasks: opened if it was
-- collapsed, scrolled to the top, its band lit for a moment.
function List:Reveal(ids, key)
    local f = self:Build()
    f:Show()
    local task = type(ids) == 'table' and ids[1] and ns.tasks and ns.tasks:Get(ids[1])
    if not task then return end
    self:ShowTask(task, key)
    self:Render()
    local header = self.headerByKey and self.headerByKey[key]
    if not header then return self.scroller:ScrollTo(0) end
    self.scroller:ScrollTo(header.y)
    Kit.SetTint(header.band, BAND_FLASH_ALPHA)
    if self.view then
        Kit.Check(self.view:After(FLASH_SECONDS, 'flash', function()
            hoverHeader(header, header:IsMouseOver())
        end))
    end
end

function List:ResetSize()
    Kit.ResetSize(self:Build())
end

function List:Open()
    self:Build():Show()
end

function List:Toggle()
    local f = self:Build()
    f:SetShown(not f:IsShown())
end

-- Open at login (a setting, on by default). A frame later, so the tasks and
-- where you are are ready first.
app:OnReady(function()
    if not app:Get('openAtLogin') then return end
    Kit.Check(app:Scope('list-login'):After(0, 'open', function() List:Open() end))
end)
