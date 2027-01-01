-- The settings window. Options.lua says what the settings are; this draws them: the
-- categories down the left side, or as tabs when the window is narrow, and the
-- chosen one's settings, each with its name beside its control, or above it when
-- there's no room for both.
--
-- Render runs after any setting changes: Prepare puts in the values, fonts, colors
-- and art, for every arrangement, and measures the texts, then Layout places it all.
-- While the window is resized only Layout runs, so going from one arrangement to
-- another costs no more than any other step.
-- While you drag a slider or use Text size, the window keeps its arrangement, so
-- nothing moves away from the pointer.
local _, ns = ...
local app, Kit, Native = ns.app, ns.Kit, ns.Native

local Window = { pages = {}, scrolled = {}, rulers = {} }
ns.options = Window

local PAD = Kit.PAD
local FIELDS = ns.FIELDS
local SIZE = { FIELDS.settingsWidth, FIELDS.settingsHeight }
-- The side list, its rows' highlight inset like the task list's Two pages.
local NAV, NAV_INSET, NAV_APART = 198, 6, 14
-- Under the title strip, or a title; and from the tabs to what's under them.
local STRIP_GAP, TITLE_GAP, BODY_GAP = 9, 12, 12
local HEADING, HEADING_GAP, HEADING_SIZE = 32, 6, 22
-- A row: its inner space, the line its name and control share, and the control's
-- column, which starts at the same place on every row.
local ROW_X, ROW_Y, LINE, COLUMN_GAP, COLUMN, CONTROL_MAX = 8, 5, 26, 14, 0.46, 240
local BOX, BOX_GAP, INDENT = 18, 10, 18
local HINT_GAP, HINT_WIDTH = 3, 40
-- How much a name and its control need beside each other, in text sizes.
local ROOM = 22.6
local FOOT_BOTTOM, FOOT_GAP, FOOT_LINE = 10, 6, 24

local scope = app:Scope('settings-window')
local function renderSoon() scope:After(0, 'render', function() Window:Render() end) end

local function readOnly() return app.profiles:Capabilities().readOnly == true end

---------------------------------------------------------------- settings

local function save(key, value) Kit.Check(app:Set(key, value)) end

-- The fields: what's in a row's control column. Each has a frame, Update(off), which
-- shows its value, and Layout(width, numbers), which only sizes it to the column.
-- `flush`: it starts with something that has no empty space around it, like a text box.

local function checkbox(frame, spec)
    local box = Kit.Checkbox(frame, 'box', function(self) save(spec.key, self:GetChecked() and true or false) end)
    return {
        frame = box, isCheck = true,
        Layout = function() end,
        Update = function(_, off)
            box:SetChecked(app:Get(spec.key))
            box:SetEnabled(not off)
        end,
    }
end

local function dropdown(frame, spec)
    local control = Kit.Dropdown(frame, 'choice', {
        choices = spec.choices, fonts = spec.fonts,
        get = function() return app:Get(spec.key) end,
        set = function(value) save(spec.key, value) end,
    })
    return {
        frame = control,
        Layout = function(_, width) control:SetWidth(width) end,
        Update = function(_, off)
            control:Update()
            control:SetEnabled(not off)
        end,
    }
end

-- spec.times: how many of what's shown make one of what's saved.
local function slider(frame, spec)
    local field, times = FIELDS[spec.key], spec.times or 1
    local control = Kit.Slider(frame, {
        min = field.min * times, max = field.max * times, step = spec.step, text = spec.text,
        get = function() return math.floor(app:Get(spec.key) * times + 0.5) end,
        set = function(value) save(spec.key, value / times) end,
    })
    return {
        frame = control, slider = control,
        Layout = function(_, width, numbers) control:Layout(width, numbers) end,
        Update = function(_, off) control:SetEnabled(not off) end,
    }
end

local function button(frame, spec)
    local control = Kit.Button(frame, { label = spec.button, variant = 'secondary', onClick = spec.onClick })
    return {
        frame = control,
        Layout = function() end,
        Update = function() Kit.FitControl(control) end,
    }
end

local function newField(frame, spec)
    if spec.make then return spec.make(frame) end
    return (spec.choices and dropdown or spec.step and slider or spec.button and button or checkbox)(frame, spec)
end

---------------------------------------------------------------- rows

local function newRow(parent, spec)
    local frame = CreateFrame('Frame', nil, parent)
    local row = { frame = frame, spec = spec }
    row.band = frame:CreateTexture(nil, 'BACKGROUND')
    Kit.Tint(row.band, 'text', 0.035)
    row.band:SetAllPoints()
    row.light = Kit.Light(frame, 'row')
    row.name = Kit.Text(frame, 'body', 'text')
    row.name:SetWordWrap(true)
    row.name:SetText(spec.name)
    row.hint = Kit.Text(frame, 'muted', 'muted')
    row.hint:SetWordWrap(true)
    row.field = newField(frame, spec)
    if row.field.isCheck then
        local box = row.field.frame
        local function light() row.light:Set(box.pointedAt and box:IsEnabled() and 0.06 or 0) end
        for _, event in ipairs({ 'OnEnter', 'OnLeave', 'OnHide' }) do box:HookScript(event, light) end
        row.Light = light
    end
    return row
end

-- Alternate rows are striped, so a name is easy to follow to its control.
local function paintRow(row, striped, off)
    local plated = Kit.Plated()
    if plated and not row.stripe then
        row.stripe = Native.Stripe(row.frame)
        row.stripe:SetAllPoints()
    end
    if row.stripe then row.stripe:SetShown(plated and striped) end
    row.band:SetShown(striped and not plated)
    Kit.Paint(row.name, off and 'muted' or Kit.Look() == 'forever' and 'label' or 'text')
    if row.Light then row.Light() end
end

-- How wide a text is on one line, so that while it fits, a new width costs nothing.
local function measure(text)
    text.whole, text.at = math.ceil(text:GetUnboundedStringWidth()) + 1, nil
end
local function height(text, width)
    width = math.min(width, text.whole)
    if text.at ~= width then
        text:SetWidth(width)
        text.at, text.tall = width, text:GetStringHeight()
    end
    return text.tall
end

local function prepareRow(row, index)
    local spec, size = row.spec, app:Get('fontSize')
    local off = readOnly() or spec.needs ~= nil and not app:Get(spec.needs)
    row.field:Update(off)
    paintRow(row, index % 2 == 1, off)
    row.top, row.laid = Kit.FirstLineOffsets(row.name, Kit.CONTROL), nil
    measure(row.name)
    local hint, wrong = spec.hint, false
    if type(hint) == 'function' then hint, wrong = hint() end
    row.hinted = hint ~= nil
    row.hint:SetShown(row.hinted)
    if hint then
        Kit.Font(row.hint, 'muted', { size = math.max(12, size - 1) })
        Kit.Paint(row.hint, wrong and Kit.DANGER or 'muted')
        row.hint:SetText(hint)
        measure(row.hint)
    end
    row.frame:Show()
end

-- Returns how tall the row is.
local function layoutRow(row, y, width, stacked, numbers)
    local spec, field, frame = row.spec, row.field, row.frame
    local laid = row.laid
    if laid and laid.y == y and laid.width == width and laid.stacked == stacked then return laid.tall end
    local size = app:Get('fontSize')
    frame:SetWidth(width)
    frame:ClearAllPoints()
    frame:SetPoint('TOPLEFT', 0, -y)

    local inner = width - ROW_X * 2
    local left = ROW_X + (spec.needs and INDENT or 0)
    local column = math.floor((inner - COLUMN_GAP) * COLUMN)
    local controlX, controlY, nameX = width - ROW_X - column, ROW_Y, left
    local nameWidth, hintWidth = controlX - COLUMN_GAP - left, inner + ROW_X - left
    if stacked and field.isCheck then
        controlX, nameX = left, left + BOX + BOX_GAP
        nameWidth = width - ROW_X - nameX
        hintWidth = nameWidth
    elseif stacked then
        column, nameWidth, controlX = inner, inner, left
    end

    local named = height(row.name, nameWidth)
    local line = named > size * 1.6 and row.top + named + HINT_GAP or LINE
    row.name:ClearAllPoints()
    row.name:SetPoint('TOPLEFT', nameX, -(ROW_Y + row.top))
    local bottom = ROW_Y + line
    if stacked and not field.isCheck then controlY, bottom = bottom, bottom + LINE end

    local edge = (field.isCheck or field.flush) and 0 or Kit.ArtEdge()
    field:Layout(math.min(CONTROL_MAX, column) + edge, numbers)
    controlY = controlY + (LINE - (field.isCheck and BOX or Kit.CONTROL)) / 2
    field.frame:ClearAllPoints()
    field.frame:SetPoint('TOPLEFT', controlX - edge, -controlY)

    if row.hinted then
        row.hint:ClearAllPoints()
        row.hint:SetPoint('TOPLEFT', nameX, -bottom)
        bottom = bottom + height(row.hint, math.min(hintWidth, math.max(12, size - 1) * HINT_WIDTH)) + HINT_GAP
    end
    local tall = bottom + ROW_Y
    frame:SetHeight(tall)
    -- A checkbox answers to its whole row.
    if field.isCheck then
        field.frame:SetHitRectInsets(-controlX, controlX + BOX - width, -controlY, controlY + BOX - tall)
    end
    row.laid = { y = y, width = width, stacked = stacked, tall = tall }
    return tall
end

---------------------------------------------------------------- the window

local function resetButton(parent)
    return Kit.Button(parent, { label = 'Reset to defaults', variant = 'secondary', onClick = function() Window:Reset() end })
end

function Window:Build()
    if self.frame then return self.frame end
    local f = Kit.Window('WanderlistSettingsWindow', SIZE[1].default, SIZE[2].default, {
        title = 'Settings', x = 'settingsX', y = 'settingsY', width = 'settingsWidth', height = 'settingsHeight',
        min = { SIZE[1].min, SIZE[2].min }, max = { SIZE[1].max, SIZE[2].max },
    })
    self.frame = f
    Kit.Title(f, 'Settings')

    f.nav = CreateFrame('Frame', nil, f)
    f.nav:SetPoint('TOPLEFT')
    f.nav:SetPoint('BOTTOMLEFT')
    f.nav:SetWidth(NAV)
    f.nav.shade = f.nav:CreateTexture(nil, 'BACKGROUND', nil, 3)
    Kit.Tint(f.nav.shade, 'text', 0.06)
    self.navRows = {}
    local choices = {}
    for index, page in ipairs(self.pages) do
        local row = Kit.NavRow(f.nav, false, function() self:Select(page) end)
        row.label:SetText(page.name)
        row.open = true
        self.navRows[index] = row
        choices[index] = { value = page.id, label = page.name, icon = page.icon }
    end
    self.tabs = Kit.TabStrip(f, { choices = choices, onChoose = function(id) self:Open(id) end })

    f.heading = Kit.Text(f, 'heading', 'heading')
    f.heading:SetJustifyV('MIDDLE')
    f.heading:SetWordWrap(false)
    f.reset = resetButton(f)
    self.scroller = Kit.Scroller(f)
    self.scroller.content.reset = resetButton(self.scroller.content)

    f.message = Kit.Text(f, 'control', 'muted')
    f.undo = Kit.Button(f, { label = 'Undo', variant = 'link', size = 'sm', onClick = function() self:Undo() end })
    f.version = Kit.Text(f, 'control', 'muted')
    f.version:SetText(app.version)
    f.news = Kit.Button(f, { label = "What's new", variant = 'link', size = 'sm', onClick = function() ns.WhatsNew:Open() end })

    f:HookScript('OnSizeChanged', function() self:Layout() end)
    f.grip:HookScript('OnMouseUp', function() self:Render() end)
    f:HookScript('OnHide', function() self:Leave() end)
    f.grip:HookScript('OnDoubleClick', function() self:Place() end)
    return f
end

-- Where and how big it was last. Only when it opens: another profile's place
-- mustn't move it away while you use it. It ignores Window scale, which you set here.
function Window:Place()
    Kit.ApplyPlacement(self.frame, setmetatable({ scale = 1 }, { __index = function(_, key) return app:Get(key) end }))
end

-- id: the category to show; without one, the last one shown. Returns ok, and an
-- error with a message.
function Window:Open(id)
    if not app:IsReady() then return false, { message = 'Wanderlist is still loading. Try again in a moment.' } end
    local f = self:Build()
    if not f:IsShown() then
        self:Place()
        f:Show()
    end
    f:Raise()
    for _, page in ipairs(self.pages) do
        if page.id == id then self:Select(page) end
    end
    self:Render()
    return true
end

function Window:Close() if self.frame then self.frame:Hide() end end
function Window:IsShown() return self.frame ~= nil and self.frame:IsShown() end

-- What was being asked or offered on a page doesn't wait for you to come back.
function Window:Leave()
    self.undo = nil
    if self.page and self.page.onLeave then self.page.onLeave() end
end

function Window:Select(page)
    if page == self.page then return end
    if self.page then self.scrolled[self.page] = self.scroller.bar:GetValue() end
    self:Leave()
    self.page, self.moved = page, true
    self:Render()
end

---------------------------------------------------------------- resetting a page

local function changedValues(page)
    local values
    for _, spec in ipairs(page.rows) do
        if spec.key and app:Get(spec.key) ~= FIELDS[spec.key].default then
            values = values or {}
            values[spec.key] = app:Get(spec.key)
        end
    end
    return values
end

function Window:Reset()
    local page, before = self.page, changedValues(self.page)
    if not before then return end
    local defaults = {}
    for key in pairs(before) do defaults[key] = FIELDS[key].default end
    if Kit.Check(app:SetMany(defaults)) then self.undo = { page = page, values = before } end
    self:Render()
end

function Window:Undo()
    local undo = self.undo
    self.undo = nil
    if undo then Kit.Check(app:SetMany(undo.values)) end
    self:Render()
end

---------------------------------------------------------------- arranging

-- A hidden text to measure others with, without changing theirs. One for each
-- `use`, so none has its font set over and over.
function Window:Ruler(use, size)
    local ruler = self.rulers[use]
    if not ruler then
        ruler = Kit.Text(self.frame, 'control', 'text')
        ruler:Hide()
        self.rulers[use] = ruler
    end
    Kit.Font(ruler, 'control', { size = size })
    return function(text)
        ruler:SetText(text)
        return ruler:GetStringWidth()
    end
end

-- How wide the longest value of any slider is, so they all line up.
function Window:Numbers()
    local wide, most = self:Ruler('control', Kit.ControlSize()), 0
    for _, page in ipairs(self.pages) do
        for _, spec in ipairs(page.rows) do
            if spec.step then
                local field = FIELDS[spec.key]
                for _, value in ipairs({ field.min, field.max }) do
                    most = math.max(most, math.ceil(wide(spec.text(value * (spec.times or 1)))))
                end
            end
        end
    end
    return most
end

function Window:Held()
    for _, row in ipairs(self.page.built or {}) do
        if row.field.slider and (row.field.slider.dragging or row.spec.key == 'fontSize' and row.frame:IsMouseOver()) then return true end
    end
    return false
end

-- 'side', 'tabs', or 'stacked': tabs, with the names above their controls.
function Window:Arrange()
    local f, size, numbers = self.frame, app:Get('fontSize'), self.numbers
    local need = math.max(size * ROOM, Kit.SliderRoom(numbers) / COLUMN + ROW_X * 2 + COLUMN_GAP)
    local room = f:GetWidth() - PAD * 2 - Kit.BarRoom()
    local fits = Kit.Arrangement(room, { { 'side', (NAV + need) / size }, { 'tabs', need / size }, { 'stacked' } }, self.arrangement)
    if self.arrangement and fits ~= self.arrangement and not f.sizing and self:Held() then
        scope:After(0.1, 'let-go', function() self:Render() end)
        return
    end
    self.arrangement = fits
end

-- The list of categories, with the heading beside it.
function Window:PrepareSide()
    local f, framed = self.frame, Kit.Framed()
    local inset = Kit.BorderInset()
    f.nav.shade:ClearAllPoints()
    f.nav.shade:SetPoint('TOPLEFT', inset, -(framed and Native.STRIP or inset))
    f.nav.shade:SetPoint('BOTTOMRIGHT', 0, inset)
    -- Without the frame, the names line up with the title above them.
    local left = framed and inset + NAV_INSET or PAD - Kit.NAV_PAD
    local top = framed and Native.STRIP + STRIP_GAP or Kit.TitleBottom(f) + TITLE_GAP
    local y = top
    for index, row in ipairs(self.navRows) do
        local page = self.pages[index]
        if page.apart then y = y + NAV_APART end
        row.chosen = page == self.page
        row:SetWidth(NAV - left - NAV_INSET)
        row:ClearAllPoints()
        row:SetPoint('TOPLEFT', left, -y)
        row:Paint(row:IsMouseOver())
        y = y + Kit.NAV_ROW
    end
    top = top - (HEADING - Kit.NAV_ROW) / 2
    Kit.FitControl(f.reset)
    f.reset:ClearAllPoints()
    f.reset:SetPoint('RIGHT', f, 'TOPRIGHT', -(PAD + Kit.BarRoom() + ROW_X), -(top + HEADING / 2))
    Kit.Font(f.heading, 'heading', { size = math.max(HEADING_SIZE, app:Get('fontSize') + 4) })
    f.heading:SetText(self.page.name)
    f.heading:ClearAllPoints()
    f.heading:SetPoint('LEFT', f, 'TOPLEFT', PAD + NAV + ROW_X, -(top + HEADING / 2))
    return top + HEADING + HEADING_GAP
end

-- The categories as tabs.
function Window:PrepareTabs()
    local f, framed = self.frame, Kit.Framed()
    local strip = self.tabs.frame
    local top = framed and Native.STRIP + STRIP_GAP - 1 or Kit.TitleBottom(f) + TITLE_GAP
    strip:ClearAllPoints()
    strip:SetPoint('TOPLEFT', PAD, -top)
    strip:SetPoint('RIGHT', -PAD, 0)
    self.tabs:Prepare(self.page.id)
    Kit.FitControl(self.scroller.content.reset)
    local bottom = top + strip:GetHeight()
    self.stoned = framed and Native.HasStone()
    if self.stoned then
        if not f.stone then f.stone = Native.Stone(f) end
        f.stone.fill:SetPoint('TOPLEFT', 3, -Native.STRIP)
        f.stone.fill:SetPoint('BOTTOMRIGHT', f, 'TOPRIGHT', -3, -bottom)
    end
    return bottom + BODY_GAP
end

-- The line at the bottom, or two lines where its longest message doesn't fit beside
-- the version.
local function resetMessage(page) return page.name .. ' is back to its defaults.' end
local SHORT_MESSAGE, APART, FOOT_SMALL = 'Back to the defaults.', 16, 13
function Window:PrepareFoot()
    local f, size = self.frame, Kit.ControlSize()
    local function measured(use, at)
        local wide = self:Ruler(use, at)
        local function link(button) return wide(button.label:GetText()) + button.sizeSpec.pad * 2 end
        local longest = 0
        for _, page in ipairs(self.pages) do longest = math.max(longest, wide(resetMessage(page))) end
        return { size = at, longest = longest + 8 + link(f.undo), right = wide(f.version:GetText()) + 12 + link(f.news) }
    end
    self.foot = { measured('control', size), size > FOOT_SMALL and measured('small', FOOT_SMALL) or nil }
    self.footed = nil
    f.undo:SetShown(self.undo ~= nil)
    Kit.Paint(f.message, (readOnly() or self.undo) and 'text' or 'muted')
end

-- Returns how much of the window's bottom it takes.
function Window:LayoutFoot(left, width)
    local f, locked, inner = self.frame, readOnly(), width - ROW_X * 2
    local fit = self.foot[1]
    if fit.longest > inner and self.foot[2] then fit = self.foot[2] end
    local two = locked or fit.longest + APART + fit.right > inner
    local short = fit.longest > inner
    local now = self.footed
    if now and now.fit == fit and now.two == two and now.short == short and now.left == left and (not locked or now.inner == inner) then
        return now.room
    end
    if not now or now.fit ~= fit then
        for _, text in ipairs({ f.message, f.version, f.undo.label, f.news.label }) do
            Kit.Font(text, 'control', { size = fit.size })
        end
        f.undo:Fit()
        f.news:Fit()
    end
    local tall = FOOT_LINE
    f.message:SetWidth(locked and inner or 0)
    f.message:SetWordWrap(locked)
    if locked then
        f.message:SetText("Your saved settings are from another version of Wanderlist, so they can't be changed.")
        tall = math.max(tall, f.message:GetStringHeight() + 4)
    elseif self.undo then
        f.message:SetText(short and SHORT_MESSAGE or resetMessage(self.undo.page))
    else
        f.message:SetText('Changes apply right away.')
    end
    local middle = FOOT_BOTTOM + FOOT_LINE / 2
    f.message:ClearAllPoints()
    f.message:SetPoint('LEFT', f, 'BOTTOMLEFT', left + ROW_X, two and FOOT_BOTTOM + FOOT_LINE + tall / 2 or middle)
    Kit.PlaceLink(f.undo, 'LEFT', f.message, 'RIGHT', 8, 0)
    Kit.PlaceLink(f.news, 'RIGHT', f, 'BOTTOMRIGHT', -(PAD + Kit.BarRoom() + ROW_X), middle)
    f.version:ClearAllPoints()
    f.version:SetPoint('RIGHT', f.news.label, 'LEFT', -12 - (f.news:GetWidth() - f.news.label:GetStringWidth()) / 2, 0)
    local room = FOOT_BOTTOM + (two and FOOT_LINE or 0) + tall + FOOT_GAP
    self.footed = { fit = fit, two = two, short = short, left = left, inner = inner, room = room }
    return room
end

function Window:PrepareRows()
    for _, page in ipairs(self.pages) do
        if page ~= self.page then
            for _, row in ipairs(page.built or {}) do row.frame:Hide() end
        end
    end
    local page = self.page
    if not page.built then
        page.built = {}
        for index, spec in ipairs(page.rows) do page.built[index] = newRow(self.scroller.content, spec) end
    end
    self.changed = not readOnly() and changedValues(page) ~= nil
    self.resets = false
    for index, row in ipairs(page.built) do
        prepareRow(row, index)
        self.resets = self.resets or row.spec.key ~= nil
    end
end

function Window:Prepare()
    self.numbers = self:Numbers()
    self.sideTop, self.tabsTop = self:PrepareSide(), self:PrepareTabs()
    self:PrepareFoot()
    self:PrepareRows()
    self.placed = nil
end

-- The row at the top of the page, and how much of it is scrolled past.
function Window:TopRow()
    local offset = self.scroller.bar:GetValue()
    for _, row in ipairs(offset > 0 and self.page.built or {}) do
        local laid = row.laid
        if laid and laid.y + laid.tall > offset then return row, (offset - laid.y) / laid.tall end
    end
end

function Window:Show(arrangement)
    local f, side = self.frame, arrangement == 'side'
    f.nav:SetShown(side)
    f.heading:SetShown(side)
    f.reset:SetShown(side and self.changed)
    self.tabs.frame:SetShown(not side)
    self.scroller.content.reset:SetShown(not side and self.changed)
    if f.stone then f.stone:SetShown(not side and self.stoned) end
end

function Window:Layout()
    local f, scroller = self.frame, self.scroller
    if not (f:IsShown() and self.numbers) then return end
    local before, topRow, past = self.arrangement, self:TopRow()
    self:Arrange()
    local side, stacked = self.arrangement == 'side', self.arrangement == 'stacked'
    local left = PAD + (side and NAV or 0)
    local width = f:GetWidth() - left - PAD - Kit.BarRoom()
    local top = side and self.sideTop or self.tabsTop
    self.tabs:Fit(f:GetWidth() - PAD * 2)
    local bottom = self:LayoutFoot(left, width)
    local placed = self.placed
    if not placed or placed.arrangement ~= self.arrangement then self:Show(self.arrangement) end
    if not placed or placed.left ~= left or placed.top ~= top or placed.bottom ~= bottom then
        scroller.scroll:ClearAllPoints()
        scroller.scroll:SetPoint('TOPLEFT', left, -top)
        scroller:SetCorner(f, -PAD, bottom)
    end
    self.placed = { arrangement = self.arrangement, left = left, top = top, bottom = bottom }

    local tall = 0
    for _, row in ipairs(self.page.built) do tall = tall + layoutRow(row, tall, width, stacked, self.numbers) end
    if not side and self.resets then
        local tail = scroller.content.reset
        tail:ClearAllPoints()
        tail:SetPoint('TOPLEFT', ROW_X - Kit.ArtEdge(), -(tall + 10))
        tall = tall + 10 + Kit.CONTROL
    end
    scroller:SetContentHeight(tall, width, f:GetHeight() - top - bottom)
    if before and before ~= self.arrangement and topRow and not self.moved then
        scroller:ScrollTo(topRow.laid.y + topRow.laid.tall * past)
    end
end

function Window:Render()
    local f = self.frame
    if not (f and f:IsShown()) then return end
    self.page = self.page or self.pages[1]
    self:Prepare()
    self:Layout()
    if self.moved then
        self.moved = false
        self.scroller:ScrollTo(self.scrolled[self.page] or 0)
    end
end
Window.RenderSoon = renderSoon

app:OnSettingsChanged(function(_, change)
    if Window.undo then
        local stale = change.profileChanged or change.reason ~= 'set' and change.reason ~= 'patch'
        for key in pairs(Window.undo.values) do stale = stale or change:Touches(key) end
        if stale then Window.undo = nil end
    end
    if change.profileChanged and Window.page and Window.page.onLeave then Window.page.onLeave() end
    renderSoon()
end)
scope:Watch(app:SelectAppearance(function(value) return value end), renderSoon)
