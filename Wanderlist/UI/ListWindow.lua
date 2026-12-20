-- The main task list: add, complete, edit, pin and delete tasks, in sections
-- per zone that expand and collapse.
local _, ns = ...
local app, Kit, Match, Groups = ns.app, ns.Kit, ns.Match, ns.Groups

local List = { rows = {}, headers = {} }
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

local function shorten(text, limit)
    if #text <= limit then return text end
    return text:sub(1, limit - 3) .. '...'
end

local setPlaceholder, addPlaceholder = Kit.UpdatePlaceholder, Kit.Placeholder

-- What a task row says about its place. The section already names the zone.
local function placeDetail(place)
    if not place or place.kind == 'zone' then return nil end
    if place.kind == 'subzone' then return place.subzone end
    return place.label
end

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

    f.title = Kit.Text(f, 'heading', 'accent')
    f.title:SetPoint('TOPLEFT', PAD, -PAD)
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

    f.here = Kit.Text(f, 'muted', 'muted')
    f.here:SetPoint('TOPLEFT', f.title, 'BOTTOMLEFT', 0, -8)
    f.here:SetPoint('RIGHT', f, 'RIGHT', -PAD, 0)
    f.here:SetWordWrap(false)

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
    input:HookScript('OnTextChanged', function() self:UpdateForm() end)
    input:SetScript('OnEnterPressed', function() self:Submit(Kit.ShiftDown()) end)
    input:SetScript('OnEscapePressed', function(box)
        self:CancelEdit()
        box:ClearFocus()
    end)
    input:SetScript('OnTabPressed', tab)

    f.add = Kit.Button(f, { label = 'Add', width = 64, onClick = function() self:Submit(false) end })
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
        'Where the new task belongs. Type to search every zone and subzone, or press Down (or click) for where you are and your map pin.')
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

    f.keep = Kit.LabeledCheckbox(f, 'keepLocation', 'Keep location for the next task', function(box)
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
    scroll:SetPoint('TOPLEFT', f.location, 'BOTTOMLEFT', 0, -8 - CHECK - 12)
    scroll:SetPoint('BOTTOMRIGHT', f, 'BOTTOMRIGHT', -PAD - (withBar and BAR or 0), PAD + 24 + 12)
    return (f:GetWidth() or WIDTH) - PAD * 2 - (withBar and BAR or 0)
end

-- Quest tasks open the quest log on click, so they light up on hover.
local ROW_HOVER_ALPHA = 0.06

local function hoverRow(row)
    if not row.quest then return end
    Kit.SetTint(row.band, ROW_HOVER_ALPHA)
    local task = ns.tasks and ns.tasks:Get(row.taskID)
    if GameTooltip and task then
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
    if row.quest and GameTooltip then GameTooltip:Hide() end
end

function List:Row(index)
    local row = self.rows[index]
    if row then return row end
    row = CreateFrame('Button', nil, self.scroller.content)
    row:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
    row:SetScript('OnClick', function(button, mouse)
        if mouse == 'RightButton' then
            self:OpenMenu(button, button.taskID)
        elseif button.quest then
            ns.Quests.Show(button.quest)
        end
    end)

    row.band = row:CreateTexture(nil, 'BACKGROUND')
    Kit.Tint(row.band, 'text', 0)
    row.band:SetAllPoints(row)
    row:SetScript('OnEnter', hoverRow)
    row:SetScript('OnLeave', leaveRow)

    row.check = Kit.Checkbox(row, 'done', function(box)
        ns.Command('SetDone', row.taskID, box:GetChecked() and true or false)
    end)
    row.check:SetPoint('TOPLEFT', INDENT, -1)

    row.more = Kit.Button(row, {
        label = '...', variant = 'ghost', size = 'sm', width = ACTION,
        tooltip = { 'More', 'Edit, set the location, share with all characters, or delete. Right-click the task works too.' },
        onClick = function(button) self:OpenMenu(button, row.taskID) end,
    })
    row.more:SetPoint('TOPRIGHT', -ACTION_INSET, 0)

    row.text = Kit.Text(row, 'body', 'text')
    row.text:SetPoint('TOPLEFT', TEXT_X, 0)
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
local BAND_ALPHA, BAND_HOVER_ALPHA = 0.10, 0.18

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
    header:SetScript('OnEnter', function(button) Kit.SetTint(button.band, BAND_HOVER_ALPHA) end)
    header:SetScript('OnLeave', function(button) Kit.SetTint(button.band, BAND_ALPHA) end)

    header.add = Kit.Button(header, {
        label = '+', icon = Kit.ICONS.plus, variant = 'ghost', size = 'icon-sm', width = ACTION,
        tooltip = { 'Add a task here', function()
            local section = self.sectionByKey and self.sectionByKey[header.key]
            if not section or section.key == Groups.NONE then return 'Start a new task with no location.' end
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
        return a.id < b.id
    end)
end

function List:Render()
    local f = self.frame
    if not f or not f:IsShown() then return end

    local hereState = ns.hereState:Read()
    f.here:SetText(hereState.label ~= '' and ('You are in ' .. hereState.label) or ' ')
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
            self.sectionKeys[Groups.KeyOf(task)] = true
            if task.done then anyDone = true end
            if showDone or not task.done then tasks[#tasks + 1] = task end
        end
    end
    sortTasks(tasks, here)
    f.clear:SetEnabled(anyDone)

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
end

-- Places the section headers and rows; returns the content height.
function List:LayoutSections(sections, collapsed, here, width)
    local textWidth = math.max(40, width - TEXT_X - (ACTION + ACTION_INSET + GAP))
    local y, rowCount = 0, 0
    local items = {}
    for index, section in ipairs(sections) do
        local header = self:Header(index)
        local open = not collapsed[section.key]
        header.key = section.key
        self.sectionByKey[section.key] = section
        header:SetWidth(width)
        header:ClearAllPoints()
        header:SetPoint('TOPLEFT', 0, -y)
        header.toggle.open = open
        header.toggle:Set(open and Kit.ICONS.expanded or Kit.ICONS.collapsed, open and '-' or '+')
        header.name:SetText(Kit.Escape(section.name))
        header.count:SetText(section.open > 0 and tostring(section.open) or 'done')
        layoutHeader(header, section)
        header:Show()
        items[#items + 1] = { frame = header, y = y, height = HEADER }
        y = y + HEADER + 4

        if open then
            for _, task in ipairs(section.tasks) do
                rowCount = rowCount + 1
                local row = self:Row(rowCount)
                local height = self:LayoutRow(row, task, y, width, textWidth, here)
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

-- Places one task row at y and returns its height.
function List:LayoutRow(row, task, y, width, textWidth, here)
    row.taskID = task.id
    if row.quest ~= task.quest then
        row.quest = task.quest
        if not row.quest then Kit.SetTint(row.band, 0) end
    end
    row:SetWidth(width)
    row:ClearAllPoints()
    row:SetPoint('TOPLEFT', 0, -y)

    row.check:SetChecked(task.done)
    row.text:SetWidth(textWidth)
    local mark = ''
    if task.quest then
        local _, size = row.text:GetFont()
        mark = Kit.AtlasMarkup(Kit.ICONS.quests, (tonumber(size) or 12) + 2)
    end
    row.text:SetText(mark .. Kit.Escape(task.text))

    local meta = {}
    meta[#meta + 1] = placeDetail(task.place)
    if task.owner == nil then meta[#meta + 1] = 'All characters' end
    row.meta:SetWidth(textWidth)
    row.meta:SetText(Kit.Escape(table.concat(meta, ' - ')))
    row.meta:SetShown(#meta > 0)

    row:SetAlpha(task.done and 0.55 or 1)

    local height = row.text:GetStringHeight()
    if #meta > 0 then height = height + 3 + row.meta:GetStringHeight() end
    height = math.max(CHECK + 2, height) + ROW_GAP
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
    view:Watch(app:SelectAppearance(function(value) return value end), function() self:RequestRender() end)
    view:Watch(app:SelectSettings(function(values)
        return { showCompleted = values.showCompleted, keepLocation = values.keepLocation, collapsedZones = values.collapsedZones }
    end), function() self:RequestRender() end)
    view:Watch(app:SelectSettings(function(values) return values.listScrollFade end), function() self.scroller:Fade() end)
    self:Render()
end

function List:Deactivate()
    self:CancelEdit()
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
        ok = ns.Command('SetText', self.editing, text)
        if ok then self:CancelEdit() end
    else
        ok, task = ns.AddTask(text, pinHere or self.draftPlace)
        -- Make sure the new task is visible, even if its section was collapsed.
        if ok and type(task) == 'table' then self:SetSectionCollapsed(Groups.KeyOf(task), false) end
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

function List:OpenMenu(owner, id)
    local task = id and ns.tasks and ns.tasks:Get(id)
    if not task then return end
    Kit.Menu(owner, function(root)
        root:CreateTitle(Kit.Escape(shorten(task.text, 40)))
        if task.quest then
            root:CreateButton('Show in quest log', function() ns.Quests.Show(task.quest) end)
        end
        root:CreateButton(task.place and 'Change location...' or 'Set location...', function()
            ns.PlacePicker:Open(owner, {
                onChoose = function(place) ns.Command('SetPlace', id, place) end,
            })
        end)
        if task.place then
            root:CreateButton('Remove location', function() ns.Command('SetPlace', id, nil) end)
        end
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
        root:CreateButton('Delete', function() ns.Command('Remove', id) end)
    end)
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
