-- The main task list: add, complete, edit, pin and delete tasks, in sections
-- per zone that expand and collapse. UI/ListLayouts.lua arranges these parts
-- in the window and picks what's shown, one way per windowLayout setting.
local _, ns = ...
local app, Kit, Match, Groups, Places, Due, Views = ns.app, ns.Kit, ns.Match, ns.Groups, ns.Places, ns.Due, ns.Views
local TaskRow, TaskCard, Native = ns.TaskRow, ns.TaskCard, ns.Native

local List = { rows = {}, headers = {}, selected = {}, settling = {}, shownAt = {}, kind = 'all', page = 'here' }
ns.List = List
-- The section for finished tasks, last in every layout.
List.DONE = '#done'

-- The default size; it can be dragged between MIN and MAX (the same as the
-- listWidth/listHeight settings in App.lua).
local WIDTH, HEIGHT = 380, 540
local MIN, MAX = { 300, 340 }, { 900, 1200 }
-- Where the list opens until it's dragged: its center at 66% of the screen's
-- width, vertically centered.
local DEFAULT_CENTER = { 0.66, 0.5 }
local PAD = Kit.PAD
local HEADER, SECTION_GAP = 24, 6
-- The grid, from the left of the task box (PAD in from the window):
--   0   the task box, section bands
--   8   inside a section: the expand arrow and the task checkboxes (CHECK wide)
--   34  section names and task text (INDENT + CHECK + GAP)
-- On the right, a section's + and a row's arrow share a column, 4 in from the
-- band so their icons are centered 16 in. The scrollbar takes Kit.BarRoom()
-- from the right edge only while it's showing.
-- Forever's plates: above one, under it, and before a name with no arrow.
local PLATE_GAP, PLATE_UNDER, PLATE_PAD = 14, 4, 20
local INDENT, CHECK, GAP = TaskRow.GRID.INDENT, TaskRow.GRID.CHECK, TaskRow.GRID.GAP
local TEXT_X = INDENT + CHECK + GAP
local ACTION, ACTION_INSET = Kit.MORE_WIDTH, Kit.MORE_INSET
-- Counts end just left of that column.
local COUNT_INSET = TaskRow.GRID.COUNT_INSET
-- The new-task card: above it, inside it, between its lines, its buttons.
local CARD_GAP, CARD_PAD, CARD_LINE, FORM_GAP, FORM_BUTTON = 6, 8, 6, 6, 64
local FIELD = 24
local CARD_ALPHA = 0.08
-- How long tasks take to slide to their places, how long a ticked one waits
-- before it leaves for Done, and how long Undo stays.
local GLIDE, SETTLE, UNDO_DONE, UNDO_DELETE = 0.2, 0.4, 8, 20
-- How long the hidden goals' line says one was added.
local ADDED = 8
-- Between that line's button and Select, where they share a row.
local MERGED_GAP = 16
-- What the parts are spaced by, for UI/ListLayouts.lua.
List.GRID = {
    PAD = PAD, INDENT = INDENT, GAP = GAP, TOOLBAR = 24,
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
            escape = 'listEscapeCloses', title = 'Wanderlist',
        })
    self.frame = f
    -- Sections and rows are laid out for the width, so redo them on a resize.
    f:HookScript('OnSizeChanged', function() self:RequestRender() end)

    -- The title and the "You are in" line get explicit sizes: everything
    -- below hangs off them, and at login their fonts may not be ready, which
    -- left the form and list stuck in the window's middle until it moved.
    f.title = Kit.Text(f, 'heading', 'heading')
    f.title:SetHeight(TITLE_H)
    f.title:SetWordWrap(false)
    f.title:SetText('Wanderlist')

    f.more = Kit.Button(f, {
        label = '...', variant = 'ghost', size = 'icon',
        tooltip = { 'More', 'Add quests, export or import tasks, change the window layout, or open settings.' },
        onClick = function(button) self:OpenWindowMenu(button) end,
    })

    f.here = Kit.Text(f, 'muted', 'muted')
    f.here:SetWordWrap(false)
    f.here:SetHeight(LINE_H)

    -- New task: one box, and once there's something in it, a card under it with
    -- these lines (UI/TaskRow.lua):
    --   [ task                                      ]
    --     Where  [ location (combobox)            ]
    --     When   Any time                    Change
    --     Items  26 of 40 in your bags
    --     [o--] Keep location        Cancel   [Add]
    -- Tab / Shift+Tab move between them; Enter adds from any of them. Escape
    -- goes back a step: it closes the locations, then returns to the task, then
    -- drops it. Editing a task shows only the card's buttons.
    f.form = CreateFrame('Frame', nil, f)
    f.form:SetHeight(FIELD)
    local function tab(box) self:FocusNext(box, Kit.ShiftDown()) end

    local input = Kit.Input(f.form, 'newTask', ns.TaskStore.MAX_TEXT)
    f.input = input
    input:SetPoint('TOPLEFT')
    input:SetPoint('TOPRIGHT')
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

    local card = CreateFrame('Frame', nil, f.form)
    f.card = card
    card:SetPoint('TOPLEFT', input, 'BOTTOMLEFT', 0, -CARD_GAP)
    card:SetPoint('TOPRIGHT', input, 'BOTTOMRIGHT', 0, -CARD_GAP)
    card.band = card:CreateTexture(nil, 'BACKGROUND')
    Kit.Tint(card.band, 'text', CARD_ALPHA)
    card.band:SetAllPoints(card)
    card:Hide()

    f.add = Kit.Button(card, { label = 'Add', width = FORM_BUTTON, primary = true, onClick = function() self:Submit(false) end })
    f.add:SetPoint('BOTTOMRIGHT', -CARD_PAD, CARD_PAD)
    f.add:SetMotionScriptsWhileDisabled(true)
    Kit.Tooltip(f.add, 'Add', 'Enter adds the task. Shift+Enter adds it pinned to where you are.')
    Kit.Focusable(f.add):SetScript('OnTabPressed', tab)

    -- Location combobox: type to search, Down/Up to browse, Enter to pick.
    f.whereName = Kit.Text(card, 'muted', 'label')
    f.whereName:SetText('Where')
    local location = Kit.Input(card, 'locationField', 80)
    f.location = location
    addPlaceholder(location, 'Anywhere')
    Kit.FocusRing(location)
    Kit.Tooltip(location, 'Where',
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
    location:HookScript('OnMouseUp', function()
        if not ns.PlaceDropdown:IsOpen() then self:OpenLocations('') end
    end)
    location:SetScript('OnArrowPressed', function(_, key) self:LocationArrow(key) end)
    location:SetScript('OnEnterPressed', function() self:LocationEnter() end)
    location:SetScript('OnEscapePressed', function()
        if ns.PlaceDropdown:IsOpen() then self:CloseLocations() else input:SetFocus() end
    end)
    location:SetScript('OnTabPressed', function() self:LocationTab(Kit.ShiftDown()) end)

    f.when = TaskRow.Line(card, 'When', 'Change', function(link) self:OpenDraftWhen(link) end)
    Kit.Focusable(f.when.link):SetScript('OnTabPressed', tab)
    f.items = TaskRow.Line(card, 'Items')

    f.keep = Kit.Switch(card, 'Keep location', function(box)
        Kit.Check(app:Set('keepLocation', box:GetChecked() and true or false))
    end)
    Kit.Tooltip(f.keep, 'Keep location',
        'Leave this location filled in for the next task, for several errands in one place.')
    local keepFocus = Kit.Focusable(f.keep, { onEnter = function() self:Submit(Kit.ShiftDown()) end })
    keepFocus:SetScript('OnTabPressed', tab)

    f.cancel = Kit.Button(card, {
        label = 'Cancel', variant = 'outline', width = FORM_BUTTON,
        onClick = function()
            self:DropDraft()
            input:ClearFocus()
        end,
    })
    f.cancel:SetPoint('RIGHT', f.add, 'LEFT', -FORM_GAP, 0)
    Kit.Focusable(f.cancel):SetScript('OnTabPressed', tab)
    f.editing = Kit.Text(card, 'muted', 'muted')
    f.editing:SetPoint('LEFT', card, 'BOTTOMLEFT', CARD_PAD, CARD_PAD + FIELD / 2)
    f.editing:SetPoint('RIGHT', f.cancel, 'LEFT', -GAP, 0)
    f.editing:SetJustifyV('MIDDLE')
    f.editing:SetWordWrap(false)
    f.editing:SetText('Editing a task')
    f.editing:Hide()

    -- The toolbar above the tasks: how many are left (or what just happened, with
    -- Undo) and Select. While selecting, a box on the left picks every task shown
    -- and shows the count, Cancel takes Select's place, and what you can do with
    -- the tasks takes the filters' (UI/ListLayouts.lua):
    --   5 to do here ..................................... Select
    --   [Mark done] [Location...] [Share...] [Delete]
    --   [x] 3 selected ................................... Cancel
    -- Select starts it; so does Ctrl- or Shift-clicking a task.
    f.toolbar = CreateFrame('Frame', nil, f)
    f.toolbar:SetHeight(List.GRID.TOOLBAR)
    f.select = Kit.Button(f.toolbar, {
        label = 'Select', variant = 'link', size = 'sm', onClick = function() self:SetSelecting(not self.selecting) end,
    })
    Kit.PlaceLink(f.select, 'RIGHT', f.toolbar, 'RIGHT', 0, 0)
    f.tally = Kit.Text(f.toolbar, 'muted', 'muted')
    f.tally:SetPoint('LEFT')
    f.tally:SetJustifyV('MIDDLE')
    f.tally:SetWordWrap(false)
    f.undo = Kit.Button(f.toolbar, {
        label = 'Undo', variant = 'link', size = 'sm', onClick = function() self:Undo() end,
    })
    f.undo:SetPoint('LEFT', f.tally, 'RIGHT', 4, 0)
    f.selAll = Kit.LabeledCheckbox(f.toolbar, 'selectAll', 'Select all', function() self:ToggleAll() end)
    f.selAll:SetPoint('LEFT', INDENT, 0)
    Kit.Tooltip(f.selAll, 'Select all', 'Pick every task shown, or none once they all are.')

    f.actions = CreateFrame('Frame', nil, f)
    f.selDone = Kit.Button(f.actions, { label = 'Mark done', variant = 'outline', size = 'sm', onClick = function() self:BulkDone() end })
    f.selPlace = Kit.Button(f.actions, {
        label = 'Location...', variant = 'outline', size = 'sm',
        onClick = function(button) self:BulkPlace(button) end,
    })
    f.selShare = Kit.Button(f.actions, {
        label = 'Share...', variant = 'outline', size = 'sm',
        onClick = function(button) self:BulkShareMenu(button) end,
    })
    f.selDelete = Kit.Button(f.actions, { label = 'Delete', variant = 'destructive', size = 'sm', onClick = function() self:BulkDelete() end })
    f.actionButtons = { f.selDone, f.selPlace, f.selShare, f.selDelete }

    -- While All leaves farming goals out: how many, and the way back.
    local goals = CreateFrame('Frame', nil, f)
    f.goals = goals
    goals.show = Kit.Button(goals, {
        label = 'Show', variant = 'link', size = 'sm',
        tooltip = { 'Show farming goals in All', 'To hide them again, use the ... menu at the top.' },
        onClick = function() Kit.Check(app:Set('farmingInAll', true)) end,
    })
    Kit.PlaceLink(goals.show, 'TOPRIGHT', goals, 'TOPRIGHT', 0, 0)
    goals.text = Kit.Text(goals, 'muted', 'muted')
    goals:Hide()

    self.scroller = Kit.Scroller(f)
    self.scroller.bar.onStep = function()
        Kit.FinishTween('list')
        Kit.StopTween('list-scroll')
    end
    f.elsewhere = Kit.Text(self.scroller.content, 'muted', 'muted')
    f.elsewhere:SetText('Elsewhere')
    f.elsewhere:Hide()

    f.nothingHere = Kit.Text(self.scroller.content, 'body', 'muted')
    f.nothingHere:Hide()

    f.empty = Kit.Text(self.scroller.content, 'body', 'muted')
    f.empty:SetPoint('TOPLEFT', 0, -4)
    -- The first line of the Done section, while it's open.
    local cleanup = CreateFrame('Frame', nil, self.scroller.content)
    f.cleanup = cleanup
    cleanup:SetHeight(HEADER)
    cleanup.delete = Kit.Button(cleanup, {
        label = 'Delete done', variant = 'link', size = 'sm', onClick = function() self:DeleteTasks(self.doneIDs) end,
    })
    Kit.PlaceLink(cleanup.delete, 'RIGHT', cleanup, 'RIGHT', -INDENT, 0)
    cleanup.note = Kit.Text(cleanup, 'muted', 'muted')
    cleanup.note:SetPoint('LEFT', TEXT_X, 0)
    cleanup.note:SetPoint('RIGHT', cleanup.delete, 'LEFT', 0, 0)
    cleanup.note:SetJustifyV('MIDDLE')
    cleanup.note:SetWordWrap(false)
    cleanup:Hide()
    -- What a task's card needs to know about this window (UI/TaskCard.lua).
    self.cardHost = {
        frame = f, onChange = function() self:Render() end, tabs = function() return self:TabsBeside() end,
    }
    self:BuildSearch()
    self:BuildLayouts()
    self:Arrange()

    self:SetDraftPlace(nil)
    self:UpdateForm()
    f:HookScript('OnShow', function() self:Activate() end)
    f:HookScript('OnHide', function() self:Deactivate() end)
    return f
end

---------------------------------------------------------------- tasks

function List:Row(index)
    local row = self.rows[index]
    if row then return row end
    row = TaskRow.New(self.scroller.content, {
        onClick = function(clicked)
            if self.selecting then
                self:ClickSelect(clicked.taskID, clicked.index)
            elseif Kit.CtrlDown() or Kit.ShiftDown() then
                self:SetSelecting(true, clicked.taskID)
            else
                self.openKey = clicked.sectionKey
                TaskCard:Toggle(self.cardHost, clicked.taskID)
            end
        end,
        onMenu = function(clicked)
            if self.selecting then self:OpenBulkMenu(clicked) else self:OpenMenu(clicked, clicked.taskID) end
        end,
        onCheck = function(clicked, checked)
            if self.selecting then return self:ClickSelect(clicked.taskID, clicked.index) end
            self:SetTaskDone(clicked.taskID, checked)
        end,
    })
    self.rows[index] = row
    return row
end

-- A task you tick keeps its place long enough to see the tick, then goes to Done.
function List:SetTaskDone(id, done)
    if TaskCard:Shows(self.cardHost, id) then TaskCard:Close() end
    self.settling[id] = done or nil
    self.gliding = true
    if not ns.Command('SetDone', id, done) then
        self.settling[id] = nil
        return
    end
    if not done then return end
    self:OfferUndoDone({ [id] = false })
    Kit.Check(self.view:After(SETTLE, 'settle' .. id, function()
        self.settling[id] = nil
        self.gliding = true
        self:Render()
    end))
end

---------------------------------------------------------------- undo

-- text: what happened. run: takes it back. seconds: how long it's offered.
function List:OfferUndo(text, seconds, run)
    self.undo = { text = text, run = run }
    if not self.view then return end
    Kit.Check(self.view:After(seconds, 'undo', function()
        self.undo = nil
        self:UpdateToolbar()
    end))
    self:UpdateToolbar()
end

-- before: { [task id] = whether it was done }. Ticks made while Undo is still
-- offered are undone together.
function List:OfferUndoDone(before)
    local all, count = {}, 0
    for id, was in pairs(self.undo and self.undo.done or {}) do all[id] = was end
    for id, was in pairs(before) do
        if all[id] == nil then all[id] = was end
    end
    for _ in pairs(all) do count = count + 1 end
    self:OfferUndo(count .. ' done', UNDO_DONE, function()
        for id, was in pairs(all) do
            self.settling[id] = nil
            if ns.tasks:Get(id) then ns.Command('SetDone', id, was) end
        end
    end)
    self.undo.done = all
end

function List:Undo()
    local undo = self.undo
    if not undo then return end
    self.undo, self.gliding = nil, true
    undo.run()
    self:Render()
end

function List:DeleteTasks(ids)
    local removed = {}
    for _, id in ipairs(ids) do
        local task = ns.tasks:Get(id)
        if task and ns.Command('Remove', id) then removed[#removed + 1] = task end
    end
    if #removed == 0 then return end
    self.gliding = true
    self:OfferUndo(#removed .. ' deleted', UNDO_DELETE, function()
        for _, task in ipairs(removed) do ns.Command('Restore', task) end
    end)
end

---------------------------------------------------------------- sections

-- A folded section's header has an icon for each kind of task in it.
local KIND_ICON, KIND_GAP = 18, 8

-- A section header, styled like a quest log category: a tinted band with the
-- zone name in the accent color, an expand arrow, the open count and an add
-- button on the right. The zone you're in says "You are here". Click to expand
-- or collapse; the + starts a new task in that zone.
--   v Stormwind City                    You are here   3   +
--   > Duskwood                                   ! $   2   +
-- Forever names its groups (To do here, Elsewhere, Done) on the character panel's
-- plates instead, and zones on quiet rows with its stripe.
local BAND_ALPHA, BAND_HOVER_ALPHA, BAND_FLASH_ALPHA = 0.10, 0.18, 0.40
local FLASH_SECONDS = 1.2

-- on: whether the mouse is on the header or its + button.
local function hoverHeader(header, on, flash)
    local lit = header.plated and (header.folds and on or flash) or false
    if header.light then header.light:Set(lit and not header.onPlate and 1 or 0) end
    Native.SetPlateLight(header, lit and header.onPlate)
    if header.plated then
        Kit.SetTint(header.band, 0)
    else
        Kit.SetTint(header.band, flash and BAND_FLASH_ALPHA or on and BAND_HOVER_ALPHA or header.restAlpha or BAND_ALPHA)
    end
    header.add:SetShown(header.canAdd == true and not List.selecting and on)
end

function List:Header(index)
    local header = self.headers[index]
    if header then return header end
    header = CreateFrame('Button', nil, self.scroller.content)
    header:RegisterForClicks('LeftButtonUp')
    header:SetScript('OnClick', function(button)
        if button.folds then self:ToggleSection(button.key) end
    end)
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
            if section.key == Views.HERE then return 'Start a new task in ' .. section.zone .. '.' end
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
    header.toggle = Kit.Icon(header, 14, 'soft')
    -- While selecting, a box in its place selects the whole section.
    header.pick = Kit.Checkbox(header, 'pickSection', function(box)
        self:SelectSection(header.key, box:GetChecked() and true or false)
    end)
    header.pick:Hide()

    header.count = Kit.Text(header, 'muted', 'count')
    header.count:SetPoint('RIGHT', -COUNT_INSET, 0)
    header.count:SetJustifyH('RIGHT')
    header.count:SetJustifyV('MIDDLE')

    header.hereLabel = Kit.Text(header, 'muted', 'muted')
    header.hereLabel:SetPoint('RIGHT', header.count, 'LEFT', -12, 0)
    header.hereLabel:SetJustifyV('MIDDLE')

    header.name = Kit.Text(header, 'emphasis', 'heading')
    header.name:SetJustifyV('MIDDLE')
    header.name:SetWordWrap(false)

    header.kinds = {}
    header.moreKinds = self:HeaderNote(header)
    header.moreKinds.label = Kit.Text(header.moreKinds, 'muted', 'muted')
    header.moreKinds.label:SetPoint('RIGHT')
    header.moreKinds.label:SetJustifyV('MIDDLE')
    Kit.Tooltip(header, function() return header.unshownKinds end)

    self.headers[index] = header
    return header
end

-- Something on a header to point at: it says note.tip, and clicking it folds or
-- opens the section like the rest of the header.
function List:HeaderNote(header)
    local note = CreateFrame('Button', nil, header)
    note:SetHeight(HEADER)
    note:RegisterForClicks('LeftButtonUp')
    note:SetScript('OnClick', function()
        if header.folds then self:ToggleSection(header.key) end
    end)
    note:SetScript('OnEnter', function() hoverHeader(header, true) end)
    note:SetScript('OnLeave', function() hoverHeader(header, header:IsMouseOver()) end)
    Kit.Tooltip(note, function() return note.tip end)
    note:Hide()
    return note
end

function List:KindNote(header, index)
    local note = header.kinds[index]
    if note then return note end
    note = self:HeaderNote(header)
    note:SetWidth(KIND_ICON)
    note.icon = Kit.Icon(note, KIND_ICON, 'muted')
    note.icon:SetPoint('CENTER')
    header.kinds[index] = note
    return note
end

-- The icons go in the space the name leaves, so opening a section moves nothing.
-- What doesn't fit is counted ('+2'), and with no room at all, pointing at the
-- header says it. kinds: from Views.KindsIn.
function List:LayoutKinds(header, kinds, width)
    for _, note in ipairs(header.kinds) do note:Hide() end
    header.moreKinds:Hide()
    header.unshownKinds = nil
    if #kinds == 0 then return end
    header.moreKinds:SetHeight(header:GetHeight())
    local count = header.count
    local digits = count:GetStringWidth() / math.max(1, #count:GetText())
    local right = COUNT_INSET + math.ceil(math.max(count:GetStringWidth(), digits * 2)) + KIND_GAP
    if header.hereLabel:IsShown() then
        right = COUNT_INSET + count:GetStringWidth() + 12 + header.hereLabel:GetStringWidth() + KIND_GAP
    end
    local room = width - TEXT_X - header.name:GetStringWidth() - KIND_GAP - right
    local fits, more = math.min(#kinds, math.floor(room / KIND_ICON)), header.moreKinds
    if fits < #kinds then
        more.label:SetText('+' .. #kinds)
        fits = math.floor((room - more.label:GetStringWidth()) / KIND_ICON)
    end
    local texts = {}
    for index, each in ipairs(kinds) do texts[index] = Views.CountText(each.kind, each.count) end
    if fits < 1 then
        header.unshownKinds = table.concat(texts, ', ')
        return
    end
    if fits < #kinds then
        more.label:SetText('+' .. #kinds - fits)
        more.tip = table.concat(texts, ', ', fits + 1)
        more:SetWidth(math.ceil(more.label:GetStringWidth()))
        more:ClearAllPoints()
        more:SetPoint('RIGHT', -right, 0)
        more:Show()
        right = right + more:GetWidth()
    end
    for index = fits, 1, -1 do
        local note = self:KindNote(header, index)
        note:SetHeight(header:GetHeight())
        note.icon:Set(Kit.KindIcon(kinds[index].kind))
        note.tip = texts[index]
        note:ClearAllPoints()
        note:SetPoint('RIGHT', -right, 0)
        note:Show()
        right = right + KIND_ICON
    end
end

-- In Forever: 'plate' or 'stripe' for the art behind a header, which grows with
-- the text size, 'row' for neither, or nil in the other skins. A plate's name is
-- centered while there's room between its arrow and its count.
local function dressHeader(header, section, kind, width)
    local plated = kind ~= nil
    if header.plated ~= plated then
        header.plated = plated
        Kit.Font(header.name, plated and 'body' or 'emphasis')
    end
    if plated and not header.light then header.light = Kit.Light(header, 'row') end
    header.onPlate = kind == 'plate'
    local height = plated and Kit.HeadingHeight(kind) or HEADER
    header:SetHeight(height)
    Native.SetHeading(header, kind ~= 'row' and kind or nil, height)
    header.name:SetJustifyH('LEFT')
    -- On a plate, the + sits as far in as the arrow, clear of the plate's end.
    local raise = header.onPlate and Kit.PLATE_RAISE or 0
    local action = header.onPlate and Kit.PlateArrow(height) or ACTION_INSET + ACTION / 2
    local countInset = header.onPlate and math.max(COUNT_INSET, action + ACTION / 2) or COUNT_INSET
    header.add:SetPoint('RIGHT', ACTION / 2 - action, raise)
    header.count:SetPoint('RIGHT', -countInset, raise)
    if kind == nil then return end
    if kind ~= 'plate' then
        -- Your zone's whole name matters more than "You are here", which is also at the top.
        local room = width - TEXT_X - COUNT_INSET - header.count:GetStringWidth() - header.hereLabel:GetStringWidth() - 20
        if section.here and header.name:GetStringWidth() > room then
            header.hereLabel:Hide()
            header.name:SetPoint('RIGHT', header.count, 'LEFT', -8, 0)
        end
        return
    end
    local arrow = Kit.PlateArrow(height)
    header.toggle:SetPoint('CENTER', header, 'LEFT', arrow, Kit.PLATE_RAISE)
    header.pick:SetPoint('LEFT', header, 'LEFT', arrow - CHECK / 2 + 3, Kit.PLATE_RAISE)
    local left = header.folds and arrow + CHECK or PLATE_PAD
    local right = countInset + math.ceil(header.count:GetStringWidth()) + 8
    if header.hereLabel:IsShown() then
        local noted = right + math.ceil(header.hereLabel:GetStringWidth()) + 8
        if header.name:GetStringWidth() <= width - left - noted then right = noted else header.hereLabel:Hide() end
    end
    local side = math.max(left, right)
    header.name:ClearAllPoints()
    if header.name:GetStringWidth() <= width - side * 2 then
        header.name:SetJustifyH('CENTER')
        header.name:SetPoint('LEFT', side, Kit.PLATE_RAISE)
        header.name:SetPoint('RIGHT', -side, Kit.PLATE_RAISE)
    else
        header.name:SetPoint('LEFT', left, Kit.PLATE_RAISE)
        header.name:SetPoint('RIGHT', -right, Kit.PLATE_RAISE)
    end
end

-- The name fills the space up to the note ("You are here", if shown) or the count.
local function layoutHeader(header, section, indent, kind, width)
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
    header.canAdd = section.repeats == nil and not section.apart and not section.finished
        and (section.key ~= Views.HERE or section.zone ~= '')
    dressHeader(header, section, kind, width)
    hoverHeader(header, header:IsMouseOver())
end

local function sortTasks(tasks, here)
    table.sort(tasks, function(a, b)
        local aHere, bHere = here[a.id] == true, here[b.id] == true
        if aHere ~= bHere then return aHere end
        local sooner = Due.Before(a, b)
        if sooner ~= nil then return sooner end
        return a.id < b.id
    end)
end

-- The tasks finished last come first.
local function sortDone(tasks)
    table.sort(tasks, function(a, b)
        local aAt, bAt = a.completed or 0, b.completed or 0
        if aAt ~= bAt then return aAt > bAt end
        return a.id > b.id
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

    local shownAt = self.shownAt
    local gliding = Kit.StopTween('list') or self.gliding
    self.gliding = false
    local here = self:HereNow()
    local character = ns.CharacterKey()
    f.keep:SetChecked(app:Get('keepLocation'))
    f.keep:FitLabel()

    local all, tasks = {}, {}
    self.sectionKeys = {}
    self.sectionByKey = {}
    for _, task in ipairs(ns.tasks and ns.tasks:All() or {}) do
        if Match.Visible(task, character) then
            for _, keyOf in ipairs({ Groups.KeyOfPlace, Groups.ServiceKey }) do
                for _, key in ipairs(Groups.KeysOf(task, keyOf)) do self.sectionKeys[key] = true end
            end
            if task.repeats then self.sectionKeys['#' .. task.repeats] = true end
            all[#all + 1] = task
            if not task.done or self.settling[task.id] then tasks[#tasks + 1] = task end
        end
    end
    sortTasks(tasks, here.ids)

    local sections, empty = self:SectionsFor(tasks, here, all)
    local nothing, tally = #sections == 0, #all > 0 and self:Tally(sections) or ''
    local found, unfound, elsewhere = self:SearchSections(all, here)
    if found then
        sections, empty, nothing, self.doneIDs = found, unfound, #found == 0, {}
        self.goalsText = nil
        local count = 0
        for _, section in ipairs(found) do count = count + #section.tasks end
        tally = count > 0 and count .. ' found' or ''
    else
        sections[#sections + 1] = self:DoneSection(all, here)
    end
    self.plated = Kit.Plated() and self.layoutID == 'here' and not found and not nothing and self.kind ~= 'farming'
    if self.framed ~= Kit.Framed() then self:PlaceHeader() end
    self:FitHeader()
    self:LayoutForm()
    self.tally, self.hasTasks = tally, #all > 0 and not (found and nothing)
    f.find:SetShown(#all > 0 or self.finding ~= nil)
    f.searchAll:SetShown(elsewhere == true)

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
    f.empty:SetShown(nothing)
    if nothing then f.empty:SetText(empty) end
    local function layOut(width)
        local y = 0
        if nothing then
            f.empty:SetWidth(width)
            y = 4 + f.empty:GetStringHeight() + 8
            if elsewhere then
                Kit.PlaceLink(f.searchAll, 'TOPLEFT', self.scroller.content, 'TOPLEFT', 0, -y)
                y = y + f.searchAll:GetHeight()
            end
        end
        return self:LayoutSections(sections, width, y)
    end
    local width = self:FitScroller(false)
    self.bars = TaskRow.Arrange(width - Kit.BarRoom(), self.bars and self.bars.place)
    local y = layOut(width)
    if y > (self.scroller.scroll:GetHeight() or 0) then
        width = self:FitScroller(true)
        y = layOut(width)
    end
    self.scroller:SetContentHeight(y, width)
    self:UpdateToolbar()
    -- The line about hidden goals moves the whole list, so tasks slide from where
    -- they were on screen.
    local apart = f.goals:IsShown() and not self.goalsMerged
    local above, before = apart and f.goals:GetHeight() or 0, self.goalsHeight or 0
    self.goalsHeight = above
    for key, at in pairs(shownAt) do shownAt[key] = at - (above - before) end
    self:Glide(gliding and shownAt or nil, above > 0 and before == 0)
    self:ShowOpened()
end

-- Finished tasks, in a section of their own. Deleting them leaves out the ones
-- that repeat, which come back by themselves.
function List:DoneSection(all, here)
    local done = {}
    self.doneIDs = {}
    for _, task in ipairs(self:InView(all, here)) do
        if task.done and not self.settling[task.id] then
            done[#done + 1] = task
            if not task.repeats then self.doneIDs[#self.doneIDs + 1] = task.id end
        end
    end
    if #done == 0 then return nil end
    sortDone(done)
    return {
        key = List.DONE, name = 'Done', tasks = done, open = 0, bare = true, finished = true, zone = '',
        covers = function(_, index) return index == 1 end,
    }
end

-- Slides what's in the list from where it was to where it is now, and fades in
-- what's new. Scrolling finishes it at once. from: where everything was, by key,
-- or nil to change at once. goalsEnter: the line about hidden goals is new too.
function List:Glide(from, goalsEnter)
    local moving, view, goals = {}, self.scroller:ViewHeight(), self.frame.goals
    goalsEnter = goalsEnter and from ~= nil
    goals:SetAlpha(1)
    self.shownAt = {}
    for _, item in ipairs(self.scroller.items) do
        self.shownAt[item.key] = item.y
        local start = from and from[item.key]
        if from and not start then
            moving[#moving + 1] = { item = item, offset = -6, new = true }
        elseif start and start ~= item.y and math.abs(start - item.y) <= view then
            moving[#moving + 1] = { item = item, offset = start - item.y }
        end
    end
    if #moving == 0 and not goalsEnter then return end
    Kit.Tween('list', GLIDE, function(progress)
        if goalsEnter then goals:SetAlpha(progress) end
        for _, move in ipairs(moving) do
            local item = move.item
            local y = item.y + move.offset * (1 - progress)
            item.frame:SetPoint('TOPLEFT', 0, -y)
            item.entered = move.new and progress or 1
            self.shownAt[item.key] = y
        end
        self.scroller:Fade()
    end)
end

-- Scrolls down just enough to show a section you opened near the window's
-- bottom, keeping its header in view.
function List:ShowOpened()
    local key, scroller = self.justOpened, self.scroller
    self.justOpened = nil
    local header = key and self:IsOpen(key) and self.headerByKey[key]
    if not header then return end
    local bottom = header.y + header:GetHeight()
    for _, row in ipairs(self.rows) do
        if row:IsShown() and row.sectionKey == key then bottom = math.max(bottom, row.y + row:GetHeight()) end
    end
    local from = scroller.bar:GetValue()
    local to = math.min(header.y, bottom - scroller:ViewHeight())
    if to <= from then return end
    Kit.Tween('list-scroll', GLIDE, function(progress) scroller.bar:SetValue(from + (to - from) * progress) end)
end

-- Places the section headers and rows; returns the content height.
-- Sections: from Core/Groups.lua and Core/Views.lua. plain: only its rows.
-- bare: its header has no band. heading: a line above it (true: "Elsewhere").
-- places: the place to name on each task, by ID (search results). goals: all its
-- places, by ID (Views.Goals). finished:
-- the Done section. y: where to start.
function List:LayoutSections(sections, width, y)
    local rowCount, headerCount, zones = 0, 0, 0
    local items, keys = {}, {}
    local cleanup, plated = self.frame.cleanup, Kit.Plated()
    self.frame.elsewhere:Hide()
    self.frame.nothingHere:Hide()
    cleanup:Hide()
    self.headerByKey, self.order = {}, {}
    local spare = 0
    local function abovePlate()
        if y > 0 then y = y + PLATE_GAP - spare end
    end
    -- A plate that names what's under it, and doesn't fold.
    local function plate(section, name, count)
        headerCount = headerCount + 1
        local header = self:Header(headerCount)
        abovePlate()
        header.key, header.y, header.folds = section.key, y, false
        header:SetWidth(width)
        header:ClearAllPoints()
        header:SetPoint('TOPLEFT', 0, -y)
        header.toggle:Hide()
        header.pick:Hide()
        header.name:SetText(name)
        header.count:SetText(tostring(count))
        layoutHeader(header, section, INDENT, 'plate', width)
        self:LayoutKinds(header, {}, width)
        header:Show()
        items[#items + 1] = { frame = header, key = 'plate ' .. section.key, y = y, height = header:GetHeight() }
        y = y + header:GetHeight() + PLATE_UNDER
        spare = 0
    end
    if self.plated then
        local first = sections[1]
        local here = first and first.key == Views.HERE and first or { key = Views.HERE, zone = self:HereNow().zone, tasks = {}, open = 0 }
        self.sectionByKey[Views.HERE] = here
        plate(here, 'To do here', here.open)
        if #here.tasks == 0 then
            local note = self.frame.nothingHere
            note:SetText(self:NothingText(' here'))
            note:SetWidth(width - INDENT * 2)
            note:ClearAllPoints()
            note:SetPoint('TOPLEFT', INDENT, -y)
            note:Show()
            items[#items + 1] = { frame = note, key = 'nothing here', y = y, height = note:GetStringHeight() }
            y = y + note:GetStringHeight()
        end
    end
    for index, section in ipairs(sections) do
        self.sectionByKey[section.key] = section
        local open = section.plain or self:IsOpen(section.key)
        if section.heading and plated then
            local name, count = section.heading, #section.tasks
            if name == true then
                name, count = 'Elsewhere', 0
                for at = index, #sections do count = count + sections[at].open end
            end
            plate({ key = '#' .. name, apart = true }, name, count)
        elseif section.heading then
            local heading = self.frame.elsewhere
            heading:SetText(section.heading == true and 'Elsewhere' or section.heading)
            y = y + (y > 0 and SECTION_GAP or 0)
            heading:ClearAllPoints()
            heading:SetPoint('TOPLEFT', 0, -y)
            heading:Show()
            local height = heading:GetStringHeight()
            items[#items + 1] = { frame = heading, key = 'elsewhere', y = y, height = height }
            y = y + height + SECTION_GAP
        end
        local kind
        if plated then
            kind = (section.finished or section.repeats) and 'plate' or 'stripe'
            if kind == 'stripe' and not section.plain then
                zones = zones + 1
                if self.layout.foldsElsewhere and zones % 2 == 0 then kind = 'row' end
            end
        end
        if kind == 'plate' and not section.plain then abovePlate() end
        if section.finished and not plated and y > 0 then y = y + SECTION_GAP * 2 end
        if not section.plain then
            headerCount = headerCount + 1
            local header = self:Header(headerCount)
            header.key, header.y, header.folds = section.key, y, true
            self.headerByKey[section.key] = header
            header:SetWidth(width)
            header:ClearAllPoints()
            header:SetPoint('TOPLEFT', 0, -y)
            header.toggle.open = open
            header.toggle:Set(open and Kit.ICONS.expanded or Kit.ICONS.collapsed, open and '-' or '+')
            header.name:SetText(Kit.Escape(section.name))
            header.count:SetText(tostring(section.finished and #section.tasks or section.open))
            header.toggle:SetShown(not self.selecting)
            header.pick:SetShown(self.selecting == true)
            if self.selecting then header.pick:SetChecked(self:SectionPicked(section)) end
            layoutHeader(header, section, INDENT, kind, width)
            local folded = not open and not section.finished and self:View() == 'all'
            self:LayoutKinds(header, folded and Views.KindsIn(section.tasks) or {}, width)
            header:Show()
            items[#items + 1] = { frame = header, key = 'section ' .. section.key, y = y, height = header:GetHeight() }
            y = y + header:GetHeight() + (kind == 'plate' and open and PLATE_UNDER or 0)
        end
        if section.finished and open and #self.doneIDs > 0 and not self.selecting then
            local staying = #section.tasks - #self.doneIDs
            cleanup.delete.label:SetText(string.format('Delete %d done', #self.doneIDs))
            cleanup.delete:Fit()
            cleanup.note:SetText(staying == 0 and '' or staying == 1 and '1 repeating task stays'
                or string.format('%d repeating tasks stay', staying))
            if cleanup.note:GetStringWidth() > width - TEXT_X - INDENT - cleanup.delete:GetWidth() then
                cleanup.note:SetText(staying == 1 and '1 stays' or staying .. ' stay')
            end
            cleanup:SetWidth(width)
            cleanup:ClearAllPoints()
            cleanup:SetPoint('TOPLEFT', 0, -y)
            cleanup:Show()
            items[#items + 1] = { frame = cleanup, key = 'cleanup', y = y, height = HEADER }
            y = y + HEADER
        end

        if open then
            for _, task in ipairs(section.tasks) do
                rowCount = rowCount + 1
                local row = self:Row(rowCount)
                local height = self:LayoutRow(row, task, section, y, width)
                self.order[#self.order + 1] = task.id
                row.index = #self.order
                -- A task in several sections has a row in each.
                local rowKey = 'task ' .. task.id
                if keys[rowKey] then rowKey = rowKey .. ' ' .. section.key end
                keys[rowKey] = true
                items[#items + 1] = { frame = row, key = rowKey, y = y, height = height, alpha = row:GetAlpha() }
                y = y + height
            end
        end
        local gap = section.bare and 2 or 4 + SECTION_GAP
        if open then
            gap = SECTION_GAP
        elseif plated then
            gap = kind == 'plate' and SECTION_GAP or self.layout.foldsElsewhere and 0 or 2
        end
        y, spare = y + gap, gap
    end
    for index = headerCount + 1, #self.headers do self.headers[index]:Hide() end
    for index = rowCount + 1, #self.rows do self.rows[index]:Hide() end
    self.scroller:SetItems(items)
    return y
end

-- Places a task's row in a section at y and returns its height.
function List:LayoutRow(row, task, section, y, width)
    row.y, row.sectionKey = y, section.key
    row:ClearAllPoints()
    row:SetPoint('TOPLEFT', 0, -y)
    local detail, others, highlight = {}, 0, nil
    if section.places then
        highlight = function(text) return self:Highlight(text) end
        local place = section.places[task.id]
        if place then detail[1], others = highlight(place.label), #Places.Of(task) - 1 end
    elseif section.goals then
        for index, at in ipairs(section.goals[task.id]) do
            local label = Kit.Escape(at.place.label)
            detail[index] = at.here and Kit.ColorText(label, 'accent') or label
        end
    else
        local inside, rest = Groups.Detail(task, section)
        detail[1], others = inside and Kit.Escape(inside), #rest
    end
    if others > 0 then detail[#detail + 1] = others == 1 and '+1 place' or string.format('+%d places', others) end
    if task.owner == nil then detail[#detail + 1] = 'All characters' end
    return row:Update(task, {
        width = width, indent = INDENT, detail = detail, bar = self:ShowsBars(), bars = self.bars, inReset = section.repeats ~= nil,
        highlight = highlight,
        open = self:ShowsCard(task, section),
        selecting = self.selecting == true, picked = self.selecting and self.selected[task.id] == true,
    })
end

-- Only the row you clicked is marked, when its task has one in several sections.
-- If it moved to another section, any of its rows are.
function List:ShowsCard(task, section)
    if not TaskCard:Shows(self.cardHost, task.id) then return false end
    if self.openKey == section.key then return true end
    local at = self.sectionByKey[self.openKey]
    for _, other in ipairs(at and at.tasks or {}) do
        if other.id == task.id then return false end
    end
    return true
end

-- Whether a section shows its tasks. Sections are open until you close them,
-- except where the layout starts them closed (foldsElsewhere).
function List:IsOpen(key)
    if key == List.DONE then return app:Get('showCompleted') end
    if self.layout.foldsElsewhere then return Groups.ParseCollapsed(app:Get('openedZones'))[key] == true end
    return Groups.ParseCollapsed(app:Get('collapsedZones'))[key] ~= true
end

-- collapsed: true/false, or nil to toggle.
function List:SetSectionCollapsed(key, collapsed)
    if collapsed == nil then collapsed = self:IsOpen(key) end
    if key == List.DONE then return Kit.Check(app:Set('showCompleted', not collapsed)) end
    local setting, listed = 'collapsedZones', collapsed
    if self.layout.foldsElsewhere then setting, listed = 'openedZones', not collapsed end
    local saved = app:Get(setting)
    local updated = Groups.SetCollapsed(saved, key, listed, self.sectionKeys)
    if updated ~= saved then Kit.Check(app:Set(setting, updated)) end
end

function List:ToggleSection(key)
    self.gliding = true
    self.justOpened = not self:IsOpen(key) and key or nil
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

-- The new-task box, and the card under it while there's a task being typed or
-- edited. Sets the form's height, which everything below hangs from.
function List:LayoutForm()
    local f = self.frame
    if not (f and f.card and f.editing) then return end
    local card, editing = f.card, self.editing ~= nil
    local shown = not self.finding and (editing or self.formReady == true or self.drafting == true)
    card:SetShown(shown)
    if not shown then
        f.form:SetHeight(FIELD)
        return
    end
    local buttonWidth = FORM_BUTTON
    for _, button in ipairs({ f.add, f.cancel }) do
        buttonWidth = math.max(buttonWidth, math.ceil(button.label:GetStringWidth()) + button.sizeSpec.pad * 2)
    end
    for _, button in ipairs({ f.add, f.cancel }) do
        button.fixedWidth = buttonWidth
        button:Fit()
    end
    local width = (f:GetWidth() or WIDTH) - (self.contentLeft or PAD) - PAD - CARD_PAD * 2
    local item = not editing and ns.Shopping.ItemIn(f.input) or nil
    for _, part in ipairs({ f.whereName, f.location, f.when }) do part:SetShown(not editing) end
    f.items:SetShown(item ~= nil)
    f.editing:SetShown(editing)
    local y = CARD_PAD
    if not editing then
        local column = TaskRow.Column({ f.whereName, f.when.name, f.items.name })
        f.whereName:ClearAllPoints()
        f.whereName:SetPoint('TOPLEFT', CARD_PAD, -(y + (FIELD - f.whereName:GetStringHeight()) / 2))
        f.location:ClearAllPoints()
        f.location:SetPoint('TOPLEFT', CARD_PAD + column, -y)
        f.location:SetPoint('TOPRIGHT', -CARD_PAD, -y)
        f.location.placeholder:SetText(self:SuggestedPlaces(item) or 'Anywhere')
        y = y + FIELD + CARD_LINE
        f.when.value:SetText(TaskRow.WhenText(self.draftWhen or {}))
        y = y + f.when:Place(CARD_PAD, y, width, column)
        if item then
            local have = ns.Shopping.Count(item.id)
            f.items.value:SetText(TaskRow.ItemsText(item, have))
            y = y + f.items:Place(CARD_PAD, y, width, column, have, item.count)
        end
        y = y + CARD_LINE
    end
    -- Only useful with a location. On its own line where it doesn't fit.
    local keeping = not editing and (self.draftPlace ~= nil or app:Get('keepLocation') == true)
    f.keep:SetShown(keeping)
    if keeping then
        local wanted = f.keep:GetWidth() + 6 + f.keep.label:GetStringWidth() + GAP
        local buttons = f.add:GetWidth() + FORM_GAP + f.cancel:GetWidth()
        if wanted + buttons > width then
            f.keep:ClearAllPoints()
            f.keep:SetPoint('LEFT', card, 'TOPLEFT', CARD_PAD, -(y + FIELD / 2))
            y = y + FIELD + CARD_LINE
        else
            f.keep:ClearAllPoints()
            f.keep:SetPoint('LEFT', card, 'TOPLEFT', CARD_PAD, -(y + FIELD / 2))
        end
    end
    local height = y + FIELD + CARD_PAD
    card:SetHeight(height)
    f.form:SetHeight(FIELD + CARD_GAP + height)
end

-- The line about hidden farming goals, as tall as its text.
function List:LayoutGoals(width)
    local goals = self.frame.goals
    self.goalsMerged = false
    if not self.goalsText then return end
    goals.show:Fit()
    Kit.Paint(goals.text, self.addedGoal and 'text' or 'muted')
    if self.plated and self:MergeGoals(width) then return end
    local room = width - goals.show:GetWidth() - GAP
    goals.text:SetJustifyV('TOP')
    goals.text:SetWordWrap(true)
    goals.text:ClearAllPoints()
    Kit.PlaceLink(goals.show, 'TOPRIGHT', goals, 'TOPRIGHT', 0, 0)
    goals.text:SetText(self.goalsText)
    for _, shorter in ipairs(Kit.Plated() and self.goalsShorter or {}) do
        if goals.text:GetStringWidth() <= room then break end
        goals.text:SetText(shorter)
    end
    goals.text:SetWidth(room)
    local height = goals.show:GetHeight()
    local lines = goals.text:GetStringHeight()
    local _, size = goals.text:GetFont()
    local top = math.max(0, (height - (tonumber(size) or 12) * 1.2) / 2)
    goals.text:SetPoint('TOPLEFT', 0, -top)
    goals:SetHeight(math.max(height, top + lines) + 4)
end

-- With the count on its plate, the line about hidden goals fits in the toolbar,
-- beside Select. Returns whether it does.
function List:MergeGoals(width)
    local f = self.frame
    local goals = f.goals
    -- As when nothing's being selected, so starting to moves nothing.
    f.select.label:SetText('Select')
    f.select:Fit()
    local room = width - f.select:GetWidth() - goals.show:GetWidth() - GAP - MERGED_GAP
    for _, text in ipairs({ self.goalsText, unpack(self.goalsShorter) }) do
        goals.text:SetText(text)
        if goals.text:GetStringWidth() <= room then
            goals.text:SetWidth(math.ceil(goals.text:GetStringWidth()) + 1)
            goals.text:SetJustifyV('MIDDLE')
            goals.text:SetWordWrap(false)
            goals.text:ClearAllPoints()
            goals.text:SetPoint('LEFT')
            goals.show:ClearAllPoints()
            goals.show:SetPoint('LEFT', goals.text, 'RIGHT', GAP, 0)
            self.goalsMerged = true
            return true
        end
    end
    return false
end

-- Says a goal was added, on the line that says they're hidden.
function List:SayGoalAdded()
    self.addedGoal = true
    Kit.Check(self.view:After(ADDED, 'added-goal', function()
        self.addedGoal = nil
        self:Render()
    end))
    self:Render()
end

-- The places a typed farming goal gets by itself (App.lua's AddTask), or nil.
-- Reading them can mean going through every node GatherMate2 knows, so it's
-- once per item, not per letter.
function List:SuggestedPlaces(item)
    local goal = item and ns.Farm.Goal(self.frame.input:GetText(), { item }) ~= nil and item.id or nil
    if goal ~= self.suggestedFor then
        self.suggestedFor, self.suggested = goal, nil
        local names = {}
        for _, place in ipairs(goal and ns.Farming.PlacesFor(self.frame.input:GetText(), item) or {}) do
            names[#names + 1] = place.label
        end
        if #names > 0 then self.suggested = table.concat(names, ', ') end
    end
    return self.suggested
end

function List:Tally(sections)
    local open, seen = 0, {}
    local onlyHere = self.layoutID == 'here' and not (sections[1] and sections[1].goals)
    for _, section in ipairs(sections) do
        for _, task in ipairs(section.tasks) do
            if (not onlyHere or section.key == Views.HERE) and not seen[task.id] then
                seen[task.id] = true
                if not task.done then open = open + 1 end
            end
        end
    end
    local where = onlyHere and ' here' or ''
    if open > 0 then return string.format('%d to do%s', open, where) end
    return self:NothingText(where)
end

function List:NothingText(where)
    return (self.hiddenHere > 0 and 'Nothing else to do' or 'Nothing to do') .. where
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
    view:Watch(app:SelectSettings(function(values) return values.farmingInAll end), function(_, previous)
        if previous == nil then return end
        Kit.Check(view:After(0, 'goals', function()
            self.gliding, self.addedGoal = true, nil
            TaskCard:Close()
            self:Render()
        end))
    end)
    view:Watch(app:SelectSettings(function(values) return values.listScrollFade end), function() self.scroller:Fade() end)
    self:Render()
end

function List:Deactivate()
    self:CloseSearch()
    self:CancelEdit()
    if self.selecting then self:SetSelecting(false) end
    ns.PlaceDropdown:Close()
    self.drafting, self.undo, self.settling, self.shownAt, self.addedGoal = false, nil, {}, {}, nil
    Kit.StopTween('list')
    Kit.StopTween('list-scroll')
    Kit.StopTween('actions')
    if app:Get('keepLocation') then self:ShowDraftPlace() else self:SetDraftPlace(nil) end
    self:UpdateForm()
    ns.PlacePicker:Close()
    if self.view then
        self.view:Cancel()
        self.view = nil
    end
end

-- The card comes and goes with the text; Add waits for some.
function List:UpdateForm()
    local f = self.frame
    if not (f and f.add and f.editing) then return end
    local ready = f.input:GetText():match('%S') ~= nil
    if ready and not self.formReady and not self.editing and not self.draftPlace then
        self:SetDraftPlace(self:PagePlace())
    end
    self.formReady = ready
    f.add:SetEnabled(ready)
    if not ready and ns.PlaceDropdown:IsOpen() then self:CloseLocations() end
    local before = f.form:GetHeight()
    self:LayoutForm()
    if f.form:GetHeight() ~= before then self:RequestRender() end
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
        local when = self.draftWhen
        if ok and when then ns.Command('SetWhen', task.id, when.due, when.repeats) end
        if ok then self.draftWhen, self.drafting = nil, false end
        -- Make sure the new task is visible, even if its section was collapsed.
        if ok and type(task) == 'table' then
            self:ShowTask(task)
            if self:Hides(task) then self:SayGoalAdded() end
        end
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
    self:CloseSearch()
    self:CancelEdit()
    self:CloseLocations()
    local section = self.sectionByKey and self.sectionByKey[key]
    local place
    if section and section.key == Views.HERE then
        place = (ns.Locator.Capture('zone'))
    elseif section and section.key ~= Groups.NONE then
        place = ns.Locator.ZonePlaceNamed(section.key) or Groups.SectionPlace(section)
    end
    self:SetDraftPlace(place)
    self.drafting = true
    f.input:SetFocus()
    self:UpdateForm()
end

-- Tab order of the new-task form. Hidden or disabled fields are skipped.
function List:FocusNext(from, backwards)
    local f = self.frame
    Kit.FocusNext({ f.input, f.location, f.when.link.focus, f.keep.focus, f.cancel.focus, f.add.focus }, from, backwards)
end

-- The location the next added task gets (nil = none).
function List:SetDraftPlace(place)
    self.draftPlace = place
    self:ShowDraftPlace()
    self:LayoutForm()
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
    TaskCard:Close()
    self:CloseSearch()
    self.editing = id
    f.input:SetText(task.text)
    f.input:SetFocus()
    f.add.label:SetText('Save')
    self:CloseLocations()
    self:ShowEditing()
end

function List:CancelEdit()
    if not self.editing then return end
    self.editing = nil
    local f = self.frame
    f.input:SetText('')
    f.add.label:SetText('Add')
    self:ShowEditing()
end

function List:ShowEditing()
    self.drafting = false
    self:UpdateForm()
end

-- Escape in the task box, or Cancel: stops editing, or drops the task being typed.
function List:DropDraft()
    if self.editing then return self:CancelEdit() end
    self.frame.input:SetText('')
    self.draftWhen, self.drafting = nil, false
    if not app:Get('keepLocation') then self:SetDraftPlace(nil) end
    self:UpdateForm()
end

function List:OpenDraftWhen(owner)
    Kit.Menu(owner, function(root)
        self:AddWhenChoices(root, true, function(due, repeats)
            local when = self.draftWhen or {}
            return when.due == due and when.repeats == repeats
        end, function(due, repeats)
            self.draftWhen = (due or repeats) and { due = due, repeats = repeats } or nil
            self:LayoutForm()
        end)
    end)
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

-- Asks for a place and gives it to the task, beside any it has.
function List:AddPlace(owner, id)
    local task = ns.tasks:Get(id)
    if not task then return end
    local first = #Places.Of(task) == 0
    ns.PlacePicker:Open(owner, {
        title = not first and 'Add another place' or nil,
        item = task.item and task.item.id,
        onChoose = function(place) ns.Command(first and 'SetPlace' or 'AddPlace', id, place) end,
    })
end

-- What you can do with one of a task's places, from its line on the card.
function List:OpenPlaceMenu(owner, id, key)
    local task = ns.tasks:Get(id)
    local location = task and Places.Find(task, key)
    if not location then return end
    local target = ns.Waypoints.Target(task, location)
    Kit.Menu(owner, function(root)
        root:CreateTitle(Kit.Escape(shorten(location.place.label, 40)))
        root:CreateButton('Change location...', function()
            ns.PlacePicker:Open(owner, {
                item = task.item and task.item.id,
                onChoose = function(place) ns.Command('ReplacePlace', id, key, place) end,
            })
        end)
        if target ~= 'quest' and #Places.Of(task) > 1 then
            root:CreateButton(target == 'pick' and 'Set waypoint...' or 'Set waypoint', function() self:GoTo(id, location) end)
        end
        if target == 'saved' then
            root:CreateButton('Change waypoint...', function() ns.WaypointPicker:Start(id, key) end)
            root:CreateButton('Remove waypoint', function() ns.Command('SetWaypoint', id, nil, key) end)
        end
        root:CreateButton('Remove location', function() ns.Command('RemovePlace', id, key) end)
    end)
end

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
    root:CreateButton('Add another place to this task...', function() self:AddPlace(owner, id) end)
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

-- The choices for when a task is for: any time, a date, or every reset.
-- repeating: offer the resets. chosen(due, repeats) and choose(due, repeats).
function List:AddWhenChoices(root, repeating, chosen, choose)
    local today = ns.Schedule.Today()
    local function choice(menu, label, due, repeats)
        menu:CreateRadio(label, function() return chosen(due, repeats) end, function() choose(due, repeats) end)
    end

    choice(root, 'Any time')
    root:CreateDivider()
    for days = 0, 6 do
        local date = Due.Add(today, days)
        choice(root, Due.Text(date, today), date)
    end
    local later = root:CreateButton('Due later')
    for week = 1, WEEKS_AHEAD do
        local first = Due.Add(today, week * 7)
        local days = later:CreateButton(string.format('%s to %s', Due.Name(first, today), Due.Name(Due.Add(first, 6), today)))
        for day = 0, 6 do
            local date = Due.Add(first, day)
            choice(days, string.format('%s, %s', Due.Weekday(date), Due.Name(date, today)), date)
        end
    end
    if not repeating then return end
    root:CreateDivider()
    if ns.Schedule.Knows('daily') then choice(root, 'Every day, unticked at the daily reset', nil, 'daily') end
    if ns.Schedule.Knows('weekly') then choice(root, 'Every week, unticked at the weekly reset', nil, 'weekly') end
end

-- The same for tasks on the list. A quest's task follows the quest instead of repeating.
function List:AddWhenItems(root, ids)
    local anyQuest = false
    for _, id in ipairs(ids) do anyQuest = anyQuest or ns.tasks:Get(id).quest ~= nil end
    self:AddWhenChoices(root, not anyQuest, function(due, repeats)
        for _, id in ipairs(ids) do
            local task = ns.tasks:Get(id)
            if not task or task.due ~= due or task.repeats ~= repeats then return false end
        end
        return true
    end, function(due, repeats)
        for _, id in ipairs(ids) do ns.Command('SetWhen', id, due, repeats) end
    end)
end

function List:OpenWhenMenu(owner, ids)
    Kit.Menu(owner, function(root) self:AddWhenItems(root, ids) end)
end

-- Goes to one of a task's places, or asks for a point on the map first when a
-- zone or subzone has none yet.
function List:GoTo(id, location)
    local task = ns.tasks:Get(id)
    if ns.Waypoints.Target(task, location) == 'pick' then
        return ns.WaypointPicker:Start(id, Places.Key(location.place))
    end
    ns.Waypoints.Set(task, location)
end

-- The card's Set waypoint button: asks which place when there are several.
function List:SetWaypoint(owner, id)
    local task = ns.tasks:Get(id)
    if not task then return end
    local locations = Places.Of(task)
    if ns.Waypoints.Target(task) == 'quest' or #locations < 2 then return self:GoTo(id, locations[1]) end
    Kit.Menu(owner, function(root)
        for _, location in ipairs(locations) do
            local asking = ns.Waypoints.Target(task, location) == 'pick' and '...' or ''
            root:CreateButton(Kit.Escape(location.place.label) .. asking, function() self:GoTo(id, location) end)
        end
    end)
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
    end, function(location) self:GoTo(id, location) end)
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

-- Undo is on the list, so deleting from the popup asks first.
local function confirmDelete(id)
    ns.Confirm:Open({
        title = 'Delete this task?', body = "This can't be undone.", confirm = 'Delete',
        onConfirm = function() ns.Command('Remove', id) end,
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
        self:AddWhenItems(root:CreateButton('When'), { id })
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
        root:CreateButton(popup and 'Delete...' or 'Delete', function()
            if popup then return confirmDelete(id) end
            self:DeleteTasks({ id })
        end)
    end)
end

---------------------------------------------------------------- selecting
-- Select mode: Select above the tasks, Ctrl- or Shift-clicking a
-- task, or Select in a task's menu. Click tasks (or their boxes) to pick them,
-- Shift-click for everything between, a section's box for all of it. The
-- toolbar shows the count and the actions; Cancel (or closing the list) ends it.

-- on: true/false. firstID: a task to start with.
function List:SetSelecting(on, firstID)
    on = on == true
    if on then
        self:CancelEdit()
        TaskCard:Close()
    end
    self.selecting = on
    self.selected, self.anchor = {}, nil
    if on and firstID then
        self.selected[firstID] = true
        self.anchor = firstID
    end
    if not self.frame then return end
    self:Render()
    if on then
        Kit.Tween('actions', 0.15, function(progress) self.frame.actions:SetAlpha(progress) end)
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

function List:UpdateToolbar()
    local f = self.frame
    if not (f and f.selAll) then return end
    local on = self.selecting == true
    f.selAll:SetShown(on)
    f.select:SetShown(on or self.hasTasks == true)
    f.select.label:SetText(on and 'Cancel' or 'Select')
    f.select:Fit()
    f.tally:SetShown(not on)
    f.undo:SetShown(not on and self.undo ~= nil)
    if self.goalsMerged then f.goals:SetShown(not on and not self.undo) end
    if not on then
        -- What's counted on the plate under it isn't said twice.
        local counted = self.plated and (self.goalsText == nil or self.goalsMerged)
        f.tally:SetText(self.undo and self.undo.text or not counted and self.tally or '')
        local room = (f:GetWidth() or WIDTH) - (self.contentLeft or PAD) - PAD - f.select:GetWidth()
        if self.undo then room = room - f.undo:GetWidth() - 4 end
        f.tally:SetWidth(math.max(1, math.min(room, math.ceil(f.tally:GetStringWidth()) + 1)))
        return
    end
    local ids = self:SelectedIDs()
    local any = #ids > 0
    f.selAll:SetChecked(self:AllShownPicked())
    f.selAll.label:SetText(any and string.format('%d selected', #ids) or 'Select all')
    f.selAll:FitLabel()
    f.selDone.label:SetText(allDone(ids) and 'Not done' or 'Mark done')
    for _, button in ipairs(f.actionButtons) do button:SetEnabled(any) end
end

-- Mark done, or not done when all of them are.
function List:BulkDone()
    local ids = self:SelectedIDs()
    local done, before = not allDone(ids), {}
    for _, id in ipairs(ids) do
        before[id] = ns.tasks:Get(id).done
        ns.Command('SetDone', id, done)
    end
    self.gliding = true
    self:SetSelecting(false)
    if done then self:OfferUndoDone(before) end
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
    self.gliding = true
    self:SetSelecting(false)
    self:DeleteTasks(ids)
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
        self:AddWhenItems(root:CreateButton('When'), ids)
        root:CreateDivider()
        root:CreateButton('Shared by all characters', function() self:BulkShare(true) end)
        root:CreateButton('This character only', function() self:BulkShare(false) end)
        root:CreateButton('Export...', function() self:BulkCopy() end)
        root:CreateDivider()
        root:CreateButton(#ids == 1 and 'Delete 1 task' or string.format('Delete %d tasks', #ids),
            function() self:BulkDelete() end)
    end)
end

---------------------------------------------------------------- from the map
-- While All leaves farming goals out, one shows in Farming, and only when there's
-- nothing else at that marker.
local function goalHidden(task) return not app:Get('farmingInAll') and Views.Is(task, 'farming') end

-- Opens the list at a section (key) with these tasks: opened if it was
-- collapsed, scrolled to the top, its band lit for a moment.
function List:Reveal(ids, key)
    local f = self:Build()
    f:Show()
    local task
    for _, id in ipairs(type(ids) == 'table' and ns.tasks and ids or {}) do
        local each = ns.tasks:Get(id)
        if each and (not task or goalHidden(task) and not goalHidden(each)) then task = each end
    end
    if not task then return end
    self:ShowTask(task, key)
    self:Render()
    local header = self.headerByKey and self.headerByKey[key]
    if not header then
        for _, row in ipairs(self.rows) do
            if row:IsShown() and row.taskID == task.id then return self.scroller:ScrollTo(row.y) end
        end
        return self.scroller:ScrollTo(0)
    end
    self.scroller:ScrollTo(header.y)
    hoverHeader(header, header:IsMouseOver(), true)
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
