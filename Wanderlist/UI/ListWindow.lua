-- The main task list: add, complete, edit, pin and delete tasks, in sections
-- per zone that expand and collapse.
local _, ns = ...
local app, Kit, Match, Groups, Places, Due = ns.app, ns.Kit, ns.Match, ns.Groups, ns.Places, ns.Due

local List = { rows = {}, headers = {}, selected = {} }
ns.List = List

-- The default size; it can be dragged between MIN and MAX (the same as the
-- listWidth/listHeight settings in App.lua).
local WIDTH, HEIGHT = 380, 480
local MIN, MAX = { 300, 340 }, { 900, 1200 }
-- Where the list opens until it's dragged: its center at 66% of the screen's
-- width, vertically centered.
local DEFAULT_CENTER = { 0.66, 0.5 }
local PAD = Kit.PAD
local ROW_GAP = 8
local HEADER, SECTION_GAP = 24, 6
-- The grid, from the left of the input boxes (PAD in from the window):
--   0   input boxes, section bands, the Keep location and Show completed boxes
--   8   inside a section: the expand arrow and the task checkboxes (CHECK wide)
--   34  section names and task text (INDENT + CHECK + GAP)
-- On the right, a section's + and a row's ... share a column, 4 in from the
-- band so their icons sit 8 in, matching the left. The scrollbar takes BAR
-- from the right edge only while it's showing.
local INDENT, CHECK, GAP = 8, 18, 8
local TEXT_X = INDENT + CHECK + GAP
local ACTION, ACTION_INSET = 24, 4
local BAR = 14
-- Weeks offered under "Due later" in a task's menu, after the next seven days.
local WEEKS_AHEAD = 8
-- The footer's height, and the selection bar above it while selecting.
local FOOTER = 24
-- The toolbar above the tasks, and the row of actions under it while selecting.
local TOOLBAR, ACTIONS, ACTIONS_GAP = 24, 22, 6
-- The title's and "You are in" line's heights until their fonts settle (see
-- FitHeader).
local TITLE_H, HERE_H = 20, 14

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
    f.title:SetPoint('TOPLEFT', PAD, -PAD)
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
    f.quests:SetPoint('RIGHT', f.settings, 'LEFT', -2, 0)
    f.title:SetPoint('RIGHT', f.quests, 'LEFT', -8, 0)

    f.here = Kit.Text(f, 'muted', 'muted')
    f.here:SetPoint('TOPLEFT', f.title, 'BOTTOMLEFT', 0, -8)
    f.here:SetPoint('RIGHT', f, 'RIGHT', -PAD, 0)
    f.here:SetWordWrap(false)
    f.here:SetHeight(HERE_H)

    -- New task, a small form that works like one on the web:
    --   [ task                          ]
    --   [ location (combobox)     ][Add ]
    --   [x] Keep location for the next task
    -- Tab / Shift+Tab move between them; Enter adds from any of them. Location
    -- and Add wait until there's a task to add.
    local function tab(box) self:FocusNext(box, Kit.ShiftDown()) end

    local input = Kit.Input(f, 'newTask', ns.TaskStore.MAX_TEXT)
    f.input = input
    input:SetPoint('TOPLEFT', f.here, 'BOTTOMLEFT', 0, -10)
    input:SetPoint('RIGHT', f, 'RIGHT', -PAD, 0)
    addPlaceholder(input, 'New task...')
    Kit.FocusRing(input)
    ns.Shopping.Listen(input)
    Kit.Tooltip(input, 'New task',
        'To track an item, Shift-click it while typing here, or drop it in. "Buy 20 Silk Cloth" then ticks itself off when your bags reach 20.')
    input:HookScript('OnTextChanged', function() self:UpdateForm() end)
    input:SetScript('OnEnterPressed', function() self:Submit(Kit.ShiftDown()) end)
    input:SetScript('OnEscapePressed', function(box)
        self:CancelEdit()
        box:ClearFocus()
    end)
    input:SetScript('OnTabPressed', tab)

    f.add = Kit.Button(f, { label = 'Add', width = 64, primary = true, onClick = function() self:Submit(false) end })
    f.add:SetPoint('TOPRIGHT', input, 'BOTTOMRIGHT', 0, -6)
    f.add:SetMotionScriptsWhileDisabled(true)
    Kit.Tooltip(f.add, 'Add', 'Enter adds the task. Shift+Enter adds it pinned to where you are.')
    Kit.Focusable(f.add):SetScript('OnTabPressed', tab)

    -- Location combobox: type to search, Down/Up to browse, Enter to pick.
    local location = Kit.Input(f, 'locationField', 80)
    f.location = location
    location:SetPoint('TOPLEFT', input, 'BOTTOMLEFT', 0, -6)
    location:SetPoint('RIGHT', f.add, 'LEFT', -6, 0)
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
    location:SetScript('OnEscapePressed', function(box)
        if ns.PlaceDropdown:IsOpen() then self:CloseLocations() else box:ClearFocus() end
    end)
    location:SetScript('OnTabPressed', function() self:LocationTab(Kit.ShiftDown()) end)

    -- A switch, so it doesn't read as one more task checkbox.
    f.keep = Kit.Switch(f, 'Keep location', function(box)
        Kit.Check(app:Set('keepLocation', box:GetChecked() and true or false))
    end)
    f.keep:SetPoint('TOPLEFT', location, 'BOTTOMLEFT', 0, -8)
    Kit.Tooltip(f.keep, 'Keep location',
        'Leave the location filled in after adding a task, for jotting down several errands for the same place.')
    local keepFocus = Kit.Focusable(f.keep, { onEnter = function() self:Submit(Kit.ShiftDown()) end })
    keepFocus:SetScript('OnTabPressed', tab)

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

    -- The toolbar above the tasks: on the right, one button that enters
    -- select mode and, in it, says Cancel (same place, same width, so nothing
    -- moves). While selecting, a box on the left picks every task shown (or
    -- none) and shows the count, with a row of actions under it:
    --   ............................................ [Multi-select]
    --   [x] 3 selected ............................. [   Cancel   ]
    --   [Mark done] [Location...] [Share...] [Delete]
    f.toolbar = CreateFrame('Frame', nil, f)
    f.toolbar:SetHeight(TOOLBAR)
    f.toolbar:SetPoint('TOPLEFT', f.keep, 'BOTTOMLEFT', 0, -10)
    f.toolbar:SetPoint('RIGHT', f, 'RIGHT', -PAD, 0)
    f.selMode = Kit.Button(f.toolbar, {
        label = 'Multi-select', variant = 'outline', size = 'sm',
        tooltip = { 'Multi-select', function()
            if self.selecting then return 'Stop selecting.' end
            return 'Pick several tasks to mark done, move, share or delete together. Shortcut: Ctrl-click or Shift-click a task.'
        end },
        onClick = function() self:SetSelecting(not self.selecting) end,
    })
    f.selMode:SetPoint('RIGHT', 0, 0)
    f.selAll = Kit.LabeledCheckbox(f.toolbar, 'selectAll', 'Select all', function() self:ToggleAll() end)
    f.selAll:SetPoint('LEFT', INDENT, 0)
    Kit.Tooltip(f.selAll, 'Select all', 'Pick every task shown, or none once they all are.')

    f.actions = CreateFrame('Frame', nil, f)
    f.actions:SetHeight(ACTIONS)
    f.actions:SetPoint('TOPLEFT', f.toolbar, 'BOTTOMLEFT', 0, -ACTIONS_GAP)
    f.actions:SetPoint('RIGHT', f, 'RIGHT', -PAD, 0)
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
    self:UpdateSelectionBar()

    self.scroller = Kit.Scroller(f)
    self:FitScroller(false)

    f.empty = Kit.Text(self.scroller.content, 'body', 'muted')
    f.empty:SetPoint('TOPLEFT', 0, -4)
    f.empty:SetText('No tasks yet. Type one above and choose a location, and Wanderlist reminds you when you get there.')

    self:SetDraftPlace(nil)
    self:UpdateForm()
    f:HookScript('OnShow', function() self:Activate() end)
    f:HookScript('OnHide', function() self:Deactivate() end)
    return f
end

-- The task area spans the same width as the input boxes, minus room for the
-- scrollbar while it's showing (BAR: its 6 gap plus 8 width).
function List:FitScroller(withBar)
    local f, scroll = self.frame, self.scroller.scroll
    scroll:ClearAllPoints()
    scroll:SetPoint('TOPLEFT', f.toolbar, 'BOTTOMLEFT', 0, -6 - (self.selecting and (ACTIONS + ACTIONS_GAP) or 0))
    scroll:SetPoint('BOTTOMRIGHT', f, 'BOTTOMRIGHT', -PAD - (withBar and BAR or 0), PAD + FOOTER + 12)
    return (f:GetWidth() or WIDTH) - PAD * 2 - (withBar and BAR or 0)
end

-- Quest tasks open the quest log on click, so they light up on hover; so
-- does every task while selecting. Selected tasks are tinted gold.
local ROW_HOVER_ALPHA, ROW_PICKED_ALPHA = 0.06, 0.14

local function hoverRow(row)
    if not (row.quest or List.selecting) then return end
    Kit.SetTint(row.band, ROW_HOVER_ALPHA)
    local task = ns.tasks and ns.tasks:Get(row.taskID)
    if GameTooltip and task and not List.selecting then
        GameTooltip:SetOwner(row, 'ANCHOR_TOP')
        GameTooltip:SetText(Kit.Escape(task.text))
        GameTooltip:AddLine('Click to show it in your quest log.', 1, 1, 1, true)
        GameTooltip:Show()
    end
end

local function leaveRow(row)
    -- Onto the checkbox or the ... button: still on the row.
    if row:IsMouseOver() then return end
    Kit.SetTint(row.band, 0)
    if row.quest and GameTooltip and not List.selecting then GameTooltip:Hide() end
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

    row.more = Kit.Button(row, {
        label = '...', variant = 'ghost', size = 'sm', width = ACTION,
        tooltip = { 'More', 'Edit, set the location, share with all characters, or delete. Right-click the task works too.' },
        onClick = function(button) self:OpenMenu(button, row.taskID) end,
    })

    row.text = Kit.Text(row, 'body', 'text')
    row.text:SetWordWrap(true)

    row.meta = Kit.Text(row, 'muted', 'muted')
    row.meta:SetPoint('TOPLEFT', row.text, 'BOTTOMLEFT', 0, -3)
    row.meta:SetWordWrap(true)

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

function List:Header(index)
    local header = self.headers[index]
    if header then return header end
    header = CreateFrame('Button', nil, self.scroller.content)
    header:RegisterForClicks('LeftButtonUp')
    header:SetScript('OnClick', function(button) self:ToggleSection(button.key) end)
    header:SetHeight(HEADER)

    header.band = header:CreateTexture(nil, 'BACKGROUND')
    Kit.Tint(header.band, 'accent', BAND_ALPHA)
    -- In Trail: a gold band fading out to the right, a little stronger.
    Kit.Fade(header.band, 'accent', 1.6)
    header.band:SetAllPoints(header)
    header:SetScript('OnEnter', function(button) Kit.SetTint(button.band, BAND_HOVER_ALPHA) end)
    header:SetScript('OnLeave', function(button) Kit.SetTint(button.band, BAND_ALPHA) end)

    header.add = Kit.Button(header, {
        label = '+', icon = Kit.ICONS.plus, variant = 'ghost', size = 'icon-sm', width = ACTION,
        tooltip = { 'Add a task here', function()
            local section = self.sectionByKey and self.sectionByKey[header.key]
            if not section or section.key == Groups.NONE then return 'Start a new task with no location.' end
            if section.key == Groups.ANYWHERE then return 'Start a new task for any bank.' end
            return 'Start a new task in ' .. section.name .. '.'
        end },
        onClick = function() self:AddToSection(header.key) end,
    })
    header.add:SetPoint('RIGHT', -ACTION_INSET, 0)
    -- Moving onto the button leaves the header; keep the band lit meanwhile.
    header.add:HookScript('OnEnter', function() Kit.SetTint(header.band, BAND_HOVER_ALPHA) end)
    header.add:HookScript('OnLeave', function()
        if not header:IsMouseOver() then Kit.SetTint(header.band, BAND_ALPHA) end
    end)

    -- The arrow is centered over the task checkboxes below it.
    header.toggle = Kit.Icon(header, 14, 'accent')
    header.toggle:SetPoint('CENTER', header, 'LEFT', INDENT + CHECK / 2, 0)
    -- While selecting, a box in its place selects the whole section.
    header.pick = Kit.Checkbox(header, 'pickSection', function(box)
        self:SelectSection(header.key, box:GetChecked() and true or false)
    end)
    header.pick:SetPoint('LEFT', header, 'LEFT', INDENT, 0)
    header.pick:Hide()

    header.count = Kit.Text(header, 'muted', 'muted')
    header.count:SetPoint('RIGHT', header.add, 'LEFT', -(8 - ACTION_INSET), 0)
    header.count:SetJustifyH('RIGHT')
    header.count:SetJustifyV('MIDDLE')

    header.hereLabel = Kit.Text(header, 'muted', 'muted')
    header.hereLabel:SetPoint('RIGHT', header.count, 'LEFT', -12, 0)
    header.hereLabel:SetJustifyV('MIDDLE')
    header.hereLabel:SetText('You are here')

    header.name = Kit.Text(header, 'emphasis', 'accent')
    header.name:SetJustifyV('MIDDLE')
    header.name:SetWordWrap(false)

    self.headers[index] = header
    return header
end

-- The name fills the space up to "You are here" (if shown) or the count.
local function layoutHeader(header, section)
    header.hereLabel:SetShown(section.here)
    header.name:ClearAllPoints()
    header.name:SetPoint('LEFT', header, 'LEFT', TEXT_X, 0)
    header.name:SetPoint('RIGHT', section.here and header.hereLabel or header.count, 'LEFT', -8, 0)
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

function List:Render()
    local f = self.frame
    if not f or not f:IsShown() then return end

    local hereState = ns.hereState:Read()
    f.here:SetText(hereState.label ~= '' and ('You are in ' .. hereState.label) or ' ')
    self:FitHeader()
    local here = {}
    for _, id in ipairs(hereState.ids) do here[id] = true end

    local character = ns.CharacterKey()
    local showDone = app:Get('showCompleted')
    f.showDone:SetChecked(showDone)
    f.keep:SetChecked(app:Get('keepLocation'))
    f.showDone:FitLabel()
    f.keep:FitLabel()

    local tasks = {}
    local anyDone = false
    self.sectionKeys = {}
    self.sectionByKey = {}
    for _, task in ipairs(ns.tasks and ns.tasks:All() or {}) do
        if Match.Visible(task, character) then
            for _, key in ipairs(Groups.KeysOf(task)) do self.sectionKeys[key] = true end
            if task.done and not task.repeats then anyDone = true end
            if showDone or not task.done then tasks[#tasks + 1] = task end
        end
    end
    sortTasks(tasks, here)
    f.clear:SetEnabled(anyDone)

    -- Only tasks on show stay selected.
    if self.selecting then
        local shown = {}
        for _, task in ipairs(tasks) do shown[task.id] = true end
        for id in pairs(self.selected) do
            if not shown[id] then self.selected[id] = nil end
        end
    end

    local sections = Groups.Build(tasks, hereState.zone or '')
    local collapsed = Groups.ParseCollapsed(app:Get('collapsedZones'))
    -- Lay out at full width; if that overflows, again with room for the scrollbar.
    local width = self:FitScroller(false)
    local y = self:LayoutSections(sections, collapsed, here, width)
    if y > (self.scroller.scroll:GetHeight() or 0) then
        width = self:FitScroller(true)
        y = self:LayoutSections(sections, collapsed, here, width)
    end

    f.empty:SetWidth(width)
    f.empty:SetShown(#tasks == 0)
    if #tasks == 0 then y = f.empty:GetStringHeight() + 8 end
    self.scroller:SetContentHeight(y, width)
    self:UpdateSelectionBar()
end

-- Places the section headers and rows; returns the content height.
function List:LayoutSections(sections, collapsed, here, width)
    local textWidth = math.max(40, width - TEXT_X - (ACTION + ACTION_INSET + GAP))
    local y, rowCount = 0, 0
    local items = {}
    self.headerByKey, self.order = {}, {}
    for index, section in ipairs(sections) do
        local header = self:Header(index)
        local open = not collapsed[section.key]
        header.key = section.key
        header.y = y
        self.headerByKey[section.key] = header
        self.sectionByKey[section.key] = section
        header:SetWidth(width)
        header:ClearAllPoints()
        header:SetPoint('TOPLEFT', 0, -y)
        header.toggle.open = open
        header.toggle:Set(open and Kit.ICONS.expanded or Kit.ICONS.collapsed, open and '-' or '+')
        header.name:SetText(Kit.Escape(section.name))
        header.count:SetText(section.open > 0 and tostring(section.open) or 'done')
        header.toggle:SetShown(not self.selecting)
        header.add:SetShown(not self.selecting)
        header.pick:SetShown(self.selecting == true)
        if self.selecting then header.pick:SetChecked(self:SectionPicked(section)) end
        layoutHeader(header, section)
        header:Show()
        items[#items + 1] = { frame = header, y = y, height = HEADER }
        y = y + HEADER + 4

        if open then
            for _, task in ipairs(section.tasks) do
                rowCount = rowCount + 1
                local row = self:Row(rowCount)
                local height = self:LayoutRow(row, task, section.key, y, width, textWidth)
                self.order[#self.order + 1] = task.id
                row.index = #self.order
                items[#items + 1] = { frame = row, y = y, height = height - ROW_GAP, alpha = row:GetAlpha() }
                y = y + height
            end
        end
        y = y + SECTION_GAP
    end
    for index = #sections + 1, #self.headers do self.headers[index]:Hide() end
    for index = rowCount + 1, #self.rows do self.rows[index]:Hide() end
    self.scroller:SetItems(items)
    return y
end

-- Places a task's row in a section at y and returns its height.
function List:LayoutRow(row, task, sectionKey, y, width, textWidth)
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
    row.more:SetShown(not self.selecting)
    row.text:SetWidth(textWidth)
    local mark = ''
    if task.quest then
        local _, size = row.text:GetFont()
        mark = Kit.AtlasMarkup(Kit.ICONS.quests, (tonumber(size) or 12) + 2)
    end
    row.text:SetText(mark .. Kit.Escape(task.text))

    local meta = {}
    local inside, also = Groups.Detail(task, sectionKey)
    meta[#meta + 1] = ns.Schedule.Describe(task)
    meta[#meta + 1] = ns.Shopping.Progress(task)
    meta[#meta + 1] = inside and Kit.Escape(inside)
    meta[#meta + 1] = also and Kit.Escape(also)
    if task.owner == nil then meta[#meta + 1] = 'All characters' end
    row.meta:SetWidth(textWidth)
    row.meta:SetText(table.concat(meta, ' - '))
    row.meta:SetShown(#meta > 0)

    row:SetAlpha(task.done and 0.55 or 1)

    -- The box and the ... line up with the first line of text.
    local textY, checkY = Kit.FirstLineOffsets(row.text, CHECK)
    row.text:SetPoint('TOPLEFT', TEXT_X, -textY)
    row.check:SetPoint('TOPLEFT', INDENT, -checkY)
    row.more:SetPoint('TOPRIGHT', -ACTION_INSET, -textY)

    local height = textY + row.text:GetStringHeight()
    if #meta > 0 then height = height + 3 + row.meta:GetStringHeight() end
    height = math.max(checkY + CHECK + 2, height) + ROW_GAP
    row:SetHeight(height)
    row:Show()
    return height
end

-- collapsed: true/false, or nil to toggle.
function List:SetSectionCollapsed(key, collapsed)
    local saved = app:Get('collapsedZones')
    local updated = Groups.SetCollapsed(saved, key, collapsed, self.sectionKeys)
    if updated ~= saved then Kit.Check(app:Set('collapsedZones', updated)) end
end

function List:ToggleSection(key)
    self:SetSectionCollapsed(key, nil)
end

-- The title and "You are in" line, sized to their fonts once those are
-- ready (Render runs again when fonts settle).
function List:FitHeader()
    local f = self.frame
    f.title:SetText('Wanderlist')
    local title, here = f.title:GetStringHeight() or 0, f.here:GetStringHeight() or 0
    f.title:SetHeight(title > 0 and title or TITLE_H)
    f.here:SetHeight(here > 0 and here or HERE_H)
end

function List:RequestRender()
    if self.view then Kit.Check(self.view:After(0, 'render', function() self:Render() end)) end
end

function List:Activate()
    if self.view then self.view:Cancel() end
    local view = app:Scope()
    self.view = view
    local f = self.frame
    view:Watch(Kit.SelectPlacement(f), function(values) Kit.ApplyPlacement(f, values) end)
    view:Watch(ns.tasksState:Select(function(state) return state.revision end), function() self:RequestRender() end)
    view:Watch(ns.hereState:Select(function(state) return state end), function() self:RequestRender() end)
    view:Watch(ns.dayState:Select(function(state) return state.today end), function() self:RequestRender() end)
    view:Watch(ns.bagState:Select(function(state) return state.revision end), function() self:RequestRender() end)
    view:Watch(app:SelectAppearance(function(value) return value end), function() self:RequestRender() end)
    view:Watch(app:SelectSettings(function(values)
        return { showCompleted = values.showCompleted, keepLocation = values.keepLocation, collapsedZones = values.collapsedZones }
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
        if ok and type(task) == 'table' then self:SetSectionCollapsed(Groups.KeyOfPlace(task.place), false) end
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
    Kit.FocusNext({ f.input, f.location, f.add.focus, f.keep.focus }, from, backwards)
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

function List:OpenLocations(query)
    local f = self.frame
    ns.PlaceDropdown:Open(f.location, {
        right = f.add,
        allowNone = true,
        query = query,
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
    f.location:Hide()
    f.keep:Hide()
    self:UpdateForm()
end

function List:CancelEdit()
    if not self.editing then return end
    self.editing = nil
    local f = self.frame
    f.input:SetText('')
    f.add.label:SetText('Add')
    f.location:Show()
    f.keep:Show()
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
    if #locations == 0 then
        root:CreateButton('Set location...', function()
            ns.PlacePicker:Open(owner, { onChoose = function(place) ns.Command('SetPlace', id, place) end })
        end)
        return
    end
    perLocation(root, 'Change location', task, locations, asks, function(location)
        local key = Places.Key(location.place)
        ns.PlacePicker:Open(owner, { onChoose = function(place) ns.Command('ReplacePlace', id, key, place) end })
    end)
    root:CreateButton('Add another location...', function()
        ns.PlacePicker:Open(owner, {
            title = 'Add a location',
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
function List:Duplicate(owner, id)
    local task = ns.tasks:Get(id)
    if not task then return end
    local ok, copy = ns.Command('Duplicate', id, task.quest ~= nil and ns.Quests.InLog(task.quest))
    if not ok then return end
    ns.PlacePicker:Open(owner, {
        title = 'Location for the copy',
        onChoose = function(place) ns.Command('SetPlace', copy.id, place) end,
    })
end

function List:OpenMenu(owner, id)
    local task = id and ns.tasks and ns.tasks:Get(id)
    if not task then return end
    Kit.Menu(owner, function(root)
        root:CreateTitle(Kit.Escape(shorten(task.text, 40)))
        if task.quest then
            root:CreateButton('Show in quest log', function() ns.Quests.Show(task.quest) end)
        end
        self:AddLocationItems(root, owner, task)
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
        root:CreateButton('Edit text', function() self:BeginEdit(id) end)
        root:CreateButton('Duplicate', function() self:Duplicate(owner, id) end)
        root:CreateButton('Select', function() self:SetSelecting(true, id) end)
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
        self:FitScroller(false)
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
    self:SetSectionCollapsed(key, false)
    self:Render()
    local header = self.headerByKey and self.headerByKey[key]
    if not header then return end
    self.scroller:ScrollTo(header.y)
    Kit.SetTint(header.band, BAND_FLASH_ALPHA)
    if self.view then
        Kit.Check(self.view:After(FLASH_SECONDS, 'flash', function()
            Kit.SetTint(header.band, header:IsMouseOver() and BAND_HOVER_ALPHA or BAND_ALPHA)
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
