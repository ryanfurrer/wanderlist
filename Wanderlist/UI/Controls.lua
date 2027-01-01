-- Controls more than one window uses, built on UI/Kit.lua: a strip of tabs, a row
-- in a window's side list, a dropdown and a slider.
local _, ns = ...
local app, Kit, Native = ns.app, ns.Kit, ns.Native

-- Every control in a settings row is this tall, like Kit's buttons and inputs.
Kit.CONTROL = 24

---------------------------------------------------------------- tabs
-- In Forever, the game's tabs, standing on the line under them. In the other
-- skins, words, the chosen one with a line under it.

local WORD_GAP, WORD_GAP_MIN, WORD_HEIGHT = 16, 8, 20
-- How tall a strip of the game's tabs is, and whatever takes its place.
Kit.TAB_LINE = 24
local TAB_SIZES, TAB_PAD_MIN, TAB_PAD_MAX, TAB_BETWEEN, TAB_ICON = { 13, 12, 11 }, 4, 18, 2, 16

local function paintTab(tab, over)
    local chosen = tab.chosen
    local color = chosen and 'accent' or over and 'text' or 'muted'
    if tab.isTab then
        color = (chosen or over) and 'text' or 'soft'
        Native.SetTab(tab, chosen and 'chosen' or over and 'hover' or 'rest')
    end
    for _, label in pairs(tab.labels) do Kit.Paint(label, color) end
    Kit.Paint(tab.icon.texture, color)
end

-- Everything a tab can show is made once, a label for each size of letters too, so
-- changing between them while a window is resized sets no fonts.
local function newTab(strip, choice)
    local tab = CreateFrame('Button', nil, strip.frame)
    tab.value, tab.choice = choice.value, choice
    tab:RegisterForClicks('LeftButtonUp')
    tab:SetHeight(WORD_HEIGHT)
    tab.labels, tab.widths = {}, {}
    for _, size in ipairs(TAB_SIZES) do
        local label = Kit.Text(tab, 'control', 'muted')
        label:SetText(choice.label)
        label:Hide()
        tab.labels[size] = label
    end
    tab.label = tab.labels[TAB_SIZES[1]]
    tab.label:Show()
    tab.icon = Kit.Icon(tab, TAB_ICON, 'soft')
    tab.icon:Set(choice.icon)
    tab.icon:Hide()
    tab.line = tab:CreateTexture(nil, 'ARTWORK')
    Kit.Tint(tab.line, 'accent', 1)
    tab.line:SetHeight(2)
    tab.line:SetPoint('BOTTOM')
    tab:SetScript('OnClick', function() strip.onChoose(tab.value) end)
    tab:SetScript('OnEnter', function() paintTab(tab, true) end)
    tab:SetScript('OnLeave', function() paintTab(tab, false) end)
    Kit.Tooltip(tab, function() return not tab.label:IsShown() and choice.label or nil end)
    return tab
end

local function prepareTab(tab, native)
    for size, label in pairs(tab.labels) do
        Kit.Font(label, 'control', { size = size })
        tab.widths[size] = math.ceil(label:GetStringWidth())
        label:ClearAllPoints()
        if native then label:SetPoint('CENTER', 0, tab.chosen and 0 or -1) else label:SetPoint('TOP') end
    end
    tab.icon:SetPoint('CENTER', 0, native and -1 or 1)
    local raised = native and tab.chosen
    tab:SetFrameLevel(tab:GetParent():GetFrameLevel() + (raised and 2 or 1))
    tab:SetHeight(raised and Native.TAB_CHOSEN or native and Native.TAB or WORD_HEIGHT)
    tab.line:SetShown(not native and tab.chosen)
end

local function showLabel(tab, size)
    for each, label in pairs(tab.labels) do label:SetShown(each == size) end
    tab.label = tab.labels[size] or tab.label
end

-- Puts the tabs on one line: smaller letters when it's narrow, and where even
-- those don't fit (a narrow window, a wide font), icons, with only the chosen
-- one named. Without the game's tabs, the first word starts at the strip's edge.
local function fitLine(strip, tabs, width, native)
    local overhang = native and 0 or TAB_PAD_MIN * 2
    local room, total, letters = width + overhang - TAB_BETWEEN * (#tabs - 1), 0, nil
    for _, size in ipairs(TAB_SIZES) do
        total, letters = 0, size
        for _, tab in ipairs(tabs) do total = total + tab.widths[size] end
        if total + #tabs * TAB_PAD_MIN * 2 <= room then break end
    end
    local icons = total + #tabs * TAB_PAD_MIN * 2 > room
    if icons then
        total = 0
        for _, tab in ipairs(tabs) do total = total + (tab.chosen and tab.widths[letters] or TAB_ICON) end
    end
    local most = native and TAB_PAD_MAX or WORD_GAP / 2 - TAB_BETWEEN / 2
    local pad = math.max(TAB_PAD_MIN, math.min(most, (room - total) / #tabs / 2))
    local now = strip.fitted
    if now and now.letters == letters and now.icons == icons and now.pad == pad then return end
    strip.fitted = { letters = letters, icons = icons, pad = pad }
    local x = native and 0 or -pad
    for _, tab in ipairs(tabs) do
        local named = not icons or tab.chosen
        if not now or now.letters ~= letters or now.icons ~= icons then
            showLabel(tab, named and letters)
            tab.icon:SetShown(not named)
        end
        local content = named and tab.widths[letters] or TAB_ICON
        tab:SetWidth(content + pad * 2)
        tab:ClearAllPoints()
        tab:SetPoint('BOTTOMLEFT', x, native and tab.chosen and -Native.TAB_DROP or 0)
        x = x + content + pad * 2 + TAB_BETWEEN
        tab.line:SetWidth(content)
    end
end

-- Spreads the words over one line, closer together when it's narrow, and onto
-- another line when they still don't fit.
local function wrapWords(tabs, width)
    local total = 0
    for _, tab in ipairs(tabs) do
        showLabel(tab, TAB_SIZES[1])
        tab.label:ClearAllPoints()
        tab.label:SetPoint('TOPLEFT')
        tab.icon:Hide()
        tab:SetWidth(tab.widths[TAB_SIZES[1]])
        total = total + tab:GetWidth()
    end
    local gap = math.max(WORD_GAP_MIN, math.min(WORD_GAP, math.floor((width - total) / math.max(1, #tabs - 1))))
    local x, y = 0, 0
    for _, tab in ipairs(tabs) do
        if x > 0 and x + tab:GetWidth() > width then x, y = 0, y + WORD_HEIGHT + 4 end
        tab:ClearAllPoints()
        tab:SetPoint('TOPLEFT', x, -y)
        x = x + tab:GetWidth() + gap
        tab.line:SetWidth(tab:GetWidth())
    end
    return y + WORD_HEIGHT
end

-- spec = {
--     choices = { { value, label, icon }, ... },
--     onChoose = function(value) end,
--     wraps = true,    -- without the game's tabs, words that don't fit go on another
--                      -- line, instead of turning into icons
-- }
-- Hide a tab in strip.tabs to leave it out, then strip:Layout(width, chosen), which
-- sets the height of strip.frame. When only the width changed, strip:Fit(width) does.
function Kit.TabStrip(parent, spec)
    local strip = { frame = CreateFrame('Frame', nil, parent), tabs = {}, onChoose = spec.onChoose }
    strip.frame:SetHeight(WORD_HEIGHT)
    for index, choice in ipairs(spec.choices) do strip.tabs[index] = newTab(strip, choice) end
    function strip:Prepare(chosen)
        local native = Kit.Framed() and Native.HasTabs()
        self.native, self.shown, self.fitted = native, {}, nil
        for _, tab in ipairs(self.tabs) do
            if tab.isTab and not native then Native.SetTab(tab, nil) end
            tab.isTab, tab.chosen = native, tab.value == chosen
            if tab:IsShown() then
                self.shown[#self.shown + 1] = tab
                prepareTab(tab, native)
                paintTab(tab, tab:IsMouseOver())
            end
        end
        self.oneLine = native or not spec.wraps
        if self.oneLine then self.frame:SetHeight(native and Kit.TAB_LINE or WORD_HEIGHT) end
    end
    function strip:Fit(width)
        if self.oneLine then return fitLine(self, self.shown, width, self.native) end
        self.frame:SetHeight(wrapWords(self.shown, width))
    end
    function strip:Layout(width, chosen)
        self:Prepare(chosen)
        self:Fit(width)
    end
    return strip
end

---------------------------------------------------------------- a side list's rows

Kit.NAV_ROW, Kit.NAV_PAD = 28, 8
local NAV_ICON, NAV_ICON_GAP = 16, 8

-- A view to choose in the list down a window's left side. Set row.chosen and
-- row.open (something's in it), then call row:Paint(). icons: leaves room for
-- row.icon.
function Kit.NavRow(parent, icons, onClick)
    local row = CreateFrame('Button', nil, parent)
    row:RegisterForClicks('LeftButtonUp')
    row:SetHeight(Kit.NAV_ROW)
    row.band = Kit.Light(row, 'chosen', 0)
    row.light = Kit.Light(row, 'item')
    row.icon = Kit.Icon(row, NAV_ICON, 'muted')
    row.icon:SetPoint('LEFT', Kit.NAV_PAD, 0)
    row.icon:SetShown(icons)
    row.count = Kit.Text(row, 'muted', 'muted')
    row.count:SetPoint('RIGHT', -Kit.NAV_PAD, 0)
    row.count:SetJustifyH('RIGHT')
    row.count:SetJustifyV('MIDDLE')
    row.label = Kit.Text(row, 'body', 'text')
    row.label:SetPoint('LEFT', Kit.NAV_PAD + (icons and NAV_ICON + NAV_ICON_GAP or 0), 0)
    row.label:SetPoint('RIGHT', row.count, 'LEFT', -8, 0)
    row.label:SetJustifyV('MIDDLE')
    row.label:SetWordWrap(false)
    function row:Paint(over)
        local chosen = self.chosen
        local warm = over and not chosen and Kit.Look() == 'forever'
        self.band:Set(chosen and 0.16 or over and not warm and 0.07 or 0)
        self.light:Set(warm and 0.07 or 0)
        Kit.Paint(self.label, chosen and 'accent' or (self.open or over) and 'text' or 'muted')
        Kit.Paint(self.icon.texture, chosen and 'accent' or 'muted')
        Kit.Paint(self.icon.label, chosen and 'accent' or 'muted')
    end
    row:SetScript('OnEnter', function() row:Paint(true) end)
    row:SetScript('OnLeave', function() row:Paint(false) end)
    row:SetScript('OnClick', function() onClick(row) end)
    Kit.Tooltip(row, function() return Kit.CutOff(row.label) and row.label:GetText() or nil end)
    return row
end

---------------------------------------------------------------- dropdowns

-- The letters in a settings control follow the text size, as far as fits in one.
function Kit.ControlSize()
    return math.max(13, math.min(16, app:Get('fontSize')))
end

function Kit.FitControl(button)
    Kit.Font(button.label, 'control', { size = Kit.ControlSize() })
    button:Fit()
end

local dropdowns = setmetatable({}, { __mode = 'k' })
local DROPDOWN_LEFT, DROPDOWN_RIGHT, MENU_HEIGHT = 10, 26, 240

-- spec = {
--     choices = function() return { { value, label }, ... } end,
--     get = function() end, set = function(value) end,
--     fonts = true,    -- the choices are fonts, each shown in itself
-- }
-- Call dropdown:Update() when the value may have changed.
function Kit.Dropdown(parent, id, spec)
    local dropdown = Kit.Control(parent, id, 'dropdown')
    dropdown:SetHeight(Kit.CONTROL)
    dropdown:SetupMenu(function(_, root)
        root:SetScrollMode(MENU_HEIGHT)
        for index, choice in ipairs(spec.choices()) do
            local row = root:CreateRadio(choice.label, function(value) return spec.get() == value end, spec.set, choice.value)
            if spec.fonts then
                row:AddInitializer(function(button)
                    if not button.fontString then return end
                    button.fontString:SetFontObject(app.fonts:_menuPreview(index, choice.value))
                    button.fontString:SetTextToFit(choice.label)
                end)
            end
        end
        Kit.StyleMenu(root)
    end)
    dropdown:HookScript('OnHide', function() if dropdown:IsMenuOpen() then dropdown:CloseMenu() end end)
    local text = dropdown.Text
    text:ClearAllPoints()
    text:SetPoint('LEFT', DROPDOWN_LEFT, 0)
    text:SetPoint('RIGHT', -DROPDOWN_RIGHT, 0)
    text:SetJustifyH('LEFT')
    text:SetWordWrap(false)
    function dropdown:Update()
        Kit.Font(text, 'control', { size = Kit.ControlSize() })
        local value = spec.get()
        for _, choice in ipairs(spec.choices()) do
            if choice.value == value then return self:OverrideText(choice.label) end
        end
        self:OverrideText(tostring(value or ''))
    end
    dropdowns[dropdown] = true
    Kit.RepaintAfter(dropdown, Kit.PaintDropdown)
    Kit.PaintDropdown(dropdown)
    dropdown:Update()
    return dropdown
end

---------------------------------------------------------------- sliders
-- An arrow, the track, another arrow, and the value. The values of every slider
-- shown together get a column as wide as the longest any of them can show, so
-- their parts line up.

local sliders = setmetatable({}, { __mode = 'k' })
local ARROW, ARROW_ICON, VALUE_GAP, RAIL, THUMB = 18, 12, 6, 4, { 10, 18 }
-- A track shorter than this is hard to set.
local TRACK_MIN = 92

-- The least room a slider needs when its values take `numbers`.
function Kit.SliderRoom(numbers) return TRACK_MIN + ARROW * 2 + VALUE_GAP + numbers end

local function paintArrow(arrow)
    local native, enabled = Kit.Look() == 'forever' and Native.HasSlider(), arrow:IsEnabled()
    if not enabled then arrow.pressed = nil end
    Native.SetSliderArrow(arrow, arrow.which, native)
    arrow.icon:SetShown(not native)
    arrow.icon:SetAlpha(enabled and 1 or 0.35)
    Kit.Paint(arrow.icon.texture, enabled and (arrow.pointedAt or arrow.pressed) and 'text' or 'muted')
end

local function paintSlider(slider)
    local native = Kit.Look() == 'forever' and Native.HasSlider()
    local track = slider.track
    track.rail:SetShown(not native)
    if not native then
        track.handle:SetColorTexture(1, 1, 1, 1)
        track.handle:SetSize(THUMB[1], THUMB[2])
        Kit.Paint(track.handle, 'accent')
    end
    Native.SetSlider(track, track.handle, native)
    for _, arrow in pairs(slider.arrows) do paintArrow(arrow) end
end

-- spec = {
--     min, max, step,
--     get = function() end, set = function(value) end,
--     text = function(value) return '40 yards' end,
-- }
-- It sets the value as it's dragged. slider:Layout(width, numbers) places it,
-- `numbers` being the width of the values' column; slider:Update() shows the value.
function Kit.Slider(parent, spec)
    local slider = CreateFrame('Frame', nil, parent)
    slider:SetHeight(Kit.CONTROL)
    local track = CreateFrame('Slider', nil, slider)
    slider.track, slider.arrows = track, {}
    track:SetOrientation('HORIZONTAL')
    track:SetPoint('TOPLEFT', ARROW, 0)
    track:SetHeight(Kit.CONTROL)
    track:EnableMouse(true)
    track.rail = track:CreateTexture(nil, 'BACKGROUND')
    Kit.Tint(track.rail, 'text', 0.28)
    track.rail:SetPoint('LEFT')
    track.rail:SetPoint('RIGHT')
    track.rail:SetHeight(RAIL)
    track.handle = track:CreateTexture(nil, 'ARTWORK')
    track.handle:SetColorTexture(1, 1, 1, 1)
    track:SetThumbTexture(track.handle)
    track:SetMinMaxValues(spec.min, spec.max)
    track:SetValueStep(spec.step)
    track:SetObeyStepOnDrag(true)

    local showing = false
    local function set(value)
        value = math.max(spec.min, math.min(spec.max, value))
        if value ~= spec.get() then spec.set(value) end
    end
    track:SetScript('OnValueChanged', function(_, value)
        if showing then return end
        set(spec.min + math.floor((value - spec.min) / spec.step + 0.5) * spec.step)
    end)
    track:SetScript('OnMouseDown', function() slider.dragging = true end)
    track:SetScript('OnMouseUp', function() slider.dragging = false end)
    track:SetScript('OnHide', function() slider.dragging = false end)

    -- From a value between two steps, an arrow goes to the nearest one its way.
    local function toNext(direction)
        local steps = (spec.get() - spec.min) / spec.step
        local at = direction > 0 and math.floor(steps + 1e-6) + 1 or math.ceil(steps - 1e-6) - 1
        set(spec.min + at * spec.step)
    end
    for which, direction in pairs({ less = -1, more = 1 }) do
        local arrow = CreateFrame('Button', nil, slider)
        slider.arrows[which] = arrow
        arrow.which, arrow.Paint = which, paintArrow
        arrow:SetSize(ARROW, Kit.CONTROL)
        arrow.icon = Kit.Icon(arrow, ARROW_ICON, 'muted')
        arrow.icon:SetPoint('CENTER')
        arrow.icon:Set(which == 'less' and Kit.ICONS.less or Kit.ICONS.collapsed, which == 'less' and '<' or '>')
        Kit.StepWhileHeld(arrow, function() toNext(direction) end)
    end
    slider.arrows.less:SetPoint('TOPLEFT')
    slider.arrows.more:SetPoint('LEFT', track, 'RIGHT')
    slider.value = Kit.Text(slider, 'control', 'text')
    slider.value:SetPoint('LEFT', slider.arrows.more, 'RIGHT', VALUE_GAP, 0)
    slider.value:SetJustifyV('MIDDLE')
    slider.value:SetWordWrap(false)

    function slider:Layout(width, numbers)
        self:SetWidth(width)
        track:SetWidth(width - ARROW * 2 - VALUE_GAP - numbers)
    end
    function slider:Update()
        local value = spec.get()
        showing = true
        track:SetValue(value)
        showing = false
        Kit.Font(self.value, 'control', { size = Kit.ControlSize() })
        self.value:SetText(spec.text(value))
        slider.arrows.less:SetEnabled(not self.off and value > spec.min)
        slider.arrows.more:SetEnabled(not self.off and value < spec.max)
        track:SetEnabled(not self.off)
        Kit.Paint(self.value, self.off and 'muted' or 'text')
        for _, arrow in pairs(slider.arrows) do paintArrow(arrow) end
    end
    function slider:SetEnabled(enabled)
        self.off = not enabled
        self:Update()
    end
    sliders[slider] = true
    paintSlider(slider)
    slider:Update()
    return slider
end

app:Scope('kit-controls'):Watch(app:SelectAppearance(function(value) return value end), function()
    for dropdown in pairs(dropdowns) do Kit.PaintDropdown(dropdown) end
    for slider in pairs(sliders) do paintSlider(slider) end
end)
