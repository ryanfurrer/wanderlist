-- Shared building blocks for Wanderlist windows. Everything is registered with SND
-- (ui:Style, fonts:Apply, ui:Color) so both skins and font settings apply.
local _, ns = ...
local app = ns.app

local Kit = {}
ns.Kit = Kit

Kit.PAD = 16

function Kit.Check(ok, err)
    if not ok then app.log:Warn(type(err) == 'table' and err.message or tostring(err)) end
    return ok
end

-- WoW treats "|" as an escape character; show user text literally.
function Kit.Escape(text)
    return (tostring(text):gsub('|', '||'))
end

function Kit.Text(parent, role, color)
    local text = parent:CreateFontString(nil, 'OVERLAY', 'GameFontHighlight')
    Kit.Check(app.fonts:Apply(text, role or 'body'))
    Kit.Check(app.ui:Color(text, color or 'text'))
    text:SetJustifyH('LEFT')
    text:SetJustifyV('TOP')
    return text
end

local function control(parent, id, kind)
    local ok, frame = app.ui:Control(parent, id, kind)
    if not ok then error('Wanderlist: could not create ' .. kind .. ': ' .. tostring(frame.message), 2) end
    return frame
end

---------------------------------------------------------------- icons
-- Line icons from the client's own UI art (the "uitools" set, plus older
-- look-alikes), desaturated and tinted to a theme color so they suit both
-- skins. Each entry lists atlases to try in order; a client with none of them
-- shows the button's text instead.
Kit.ICONS = {
    settings = { 'uitools-icon-settings', 'questlog-icon-setting', 'gm-icon-settings' },
    close = { 'uitools-icon-close' },
    plus = { 'uitools-icon-plus' },
    expanded = { 'uitools-icon-chevron-down' },
    collapsed = { 'uitools-icon-chevron-right' },
}

local function firstAtlas(names)
    if not (C_Texture and C_Texture.GetAtlasInfo) then return nil end
    for _, name in ipairs(names or {}) do
        local ok, info = pcall(C_Texture.GetAtlasInfo, name)
        if ok and info then return name end
    end
    return nil
end

-- A size x size icon, or `fallback` text where the client lacks the art.
-- icon:Set(names, fallback) switches it; icon.atlas is the atlas shown (nil
-- when showing text).
function Kit.Icon(parent, size, color)
    local icon = CreateFrame('Frame', nil, parent)
    icon:SetSize(size, size)
    icon.texture = icon:CreateTexture(nil, 'ARTWORK')
    icon.texture:SetAllPoints()
    if icon.texture.SetDesaturated then icon.texture:SetDesaturated(true) end
    Kit.Check(app.ui:Color(icon.texture, color or 'text'))
    icon.label = Kit.Text(icon, 'control', color or 'text')
    icon.label:SetPoint('CENTER')
    icon.label:SetJustifyH('CENTER')
    icon.label:SetJustifyV('MIDDLE')
    function icon:Set(names, fallback)
        local atlas = firstAtlas(names)
        if atlas and not pcall(self.texture.SetAtlas, self.texture, atlas) then atlas = nil end
        self.atlas = atlas
        self.texture:SetShown(atlas ~= nil)
        self.label:SetShown(atlas == nil)
        self.label:SetText(atlas and '' or (fallback or ''))
    end
    return icon
end

---------------------------------------------------------------- buttons
-- Buttons in a few variants and sizes, after shadcn/ui's Button:
--
--   variant  'default'  SND's themed button: bordered, and the game's own
--                       look in the WoW Forever skin. For actions: Add,
--                       Dismiss, Clear completed.
--            'ghost'    No border or fill until you point at it. For small,
--                       frequent actions that shouldn't compete with the
--                       content: settings, close, a section's +, a row's ...
--   size     'default'  24 tall        'icon'     24 x 24, icon only
--            'sm'       20 tall        'icon-sm'  20 x 20, icon only
--
-- Kit.Button(parent, {
--     id = 'add',              -- required for 'default' (SND keys controls by id)
--     label = 'Add',           -- text; for icon sizes, shown only if the art is missing
--     icon = Kit.ICONS.plus,   -- optional; with a label it sits before the text
--     variant = 'ghost', size = 'icon-sm',
--     width = 64,              -- optional; otherwise it fits the content
--     tooltip = { 'Title', 'Body or function' },
--     onClick = function(button) end,
-- })
--
-- Not here because nothing needs them yet: outline (the default already is
-- one), secondary, destructive (needs a red in both themes) and link.
local SIZES = {
    default = { height = 24, pad = 12, icon = 16 },
    sm = { height = 20, pad = 8, icon = 14 },
    icon = { height = 24, pad = 8, icon = 16, square = true },
    ['icon-sm'] = { height = 20, pad = 6, icon = 14, square = true },
}
local ICON_GAP = 6
local GHOST = { rest = 0.75, hover = 0.16, pressed = 0.28, disabled = 0.35 }

local buttons = setmetatable({}, { __mode = 'k' })

-- Sizes the button to its content: square for icon sizes (wider if it fell
-- back to text), otherwise padding + icon + text. A label of only dots ("...")
-- is raised so the dots sit in the middle instead of on the baseline.
local function fit(button)
    local size, icon, label = button.sizeSpec, button.icon, button.label
    local hasIcon = icon and icon.atlas ~= nil
    local text = label:GetText() or ''
    local showText = text ~= '' and not (size.square and hasIcon)
    label:SetShown(showText)
    if icon then icon:SetShown(hasIcon) end

    local raise = 0
    if text:match('^%.+$') then
        local _, fontSize = label:GetFont()
        raise = math.floor((tonumber(fontSize) or 13) * 0.3 + 0.5)
    end

    local textWidth = showText and label:GetStringWidth() or 0
    local iconWidth = hasIcon and size.icon or 0
    local gap = (hasIcon and showText) and ICON_GAP or 0
    local content = iconWidth + gap + textWidth
    local width = button.fixedWidth
    if not width then
        if size.square and not showText then width = size.height else width = content + size.pad * 2 end
    end
    button:SetSize(math.max(width, size.height), size.height)

    -- Center the icon and text together.
    local left = -content / 2
    if hasIcon then
        icon:ClearAllPoints()
        icon:SetPoint('CENTER', button, 'CENTER', left + iconWidth / 2, 0)
    end
    if showText then
        label:ClearAllPoints()
        label:SetPoint('CENTER', button, 'CENTER', left + iconWidth + gap + textWidth / 2, raise)
    end
end

local function paintGhost(button)
    local content = button.content
    if not button:IsEnabled() then
        button.hover:SetAlpha(0)
        content:SetAlpha(GHOST.disabled)
    elseif button.pressed then
        button.hover:SetAlpha(GHOST.pressed)
        content:SetAlpha(1)
    elseif button.hovered then
        button.hover:SetAlpha(GHOST.hover)
        content:SetAlpha(1)
    else
        button.hover:SetAlpha(0)
        content:SetAlpha(GHOST.rest)
    end
end

function Kit.Button(parent, spec)
    local variant = spec.variant or 'default'
    local size = SIZES[spec.size or 'default'] or error('Wanderlist: unknown button size ' .. tostring(spec.size), 2)
    local button
    if variant == 'default' then
        button = control(parent, spec.id or error('Wanderlist: a default button needs an id', 2), 'button')
    elseif variant == 'ghost' then
        button = CreateFrame('Button', nil, parent)
        button:RegisterForClicks('LeftButtonUp')
        -- Content sits in its own frame so hover and disabled fade it as one.
        button.content = CreateFrame('Frame', nil, button)
        button.content:SetAllPoints()
        button.hover = button:CreateTexture(nil, 'BACKGROUND')
        button.hover:SetColorTexture(1, 1, 1, 1)
        Kit.Check(app.ui:Color(button.hover, 'accent'))
        button.hover:SetAllPoints()
        button:SetScript('OnEnter', function(self) self.hovered = true; paintGhost(self) end)
        button:SetScript('OnLeave', function(self) self.hovered, self.pressed = false, false; paintGhost(self) end)
        button:SetScript('OnMouseDown', function(self) self.pressed = true; paintGhost(self) end)
        button:SetScript('OnMouseUp', function(self) self.pressed = false; paintGhost(self) end)
        button:SetScript('OnEnable', paintGhost)
        button:SetScript('OnDisable', paintGhost)
    else
        error('Wanderlist: unknown button variant ' .. tostring(variant), 2)
    end
    button.variant, button.sizeSpec, button.fixedWidth = variant, size, spec.width

    local holder = button.content or button
    if not button.label then
        button.label = Kit.Text(holder, 'control', 'text')
        button.label:SetJustifyH('CENTER')
        button.label:SetJustifyV('MIDDLE')
    end
    button.label:SetText(spec.label or '')
    if spec.icon then
        button.icon = button.icon or Kit.Icon(holder, size.icon, 'text')
        button.icon:Set(spec.icon, nil)
    end
    button.Fit = fit
    fit(button)
    if variant == 'ghost' then paintGhost(button) end
    buttons[button] = true

    button:SetScript('OnClick', spec.onClick)
    if spec.tooltip then Kit.Tooltip(button, spec.tooltip[1], spec.tooltip[2]) end
    return button
end

-- Text widths change with the font; refit every button when it does.
local buttonScope = app:Scope('kit-buttons')
buttonScope:Watch(app:SelectAppearance(function(value) return value end), function()
    for button in pairs(buttons) do button:Fit() end
end)

-- Hover tooltip. HookScript keeps SND's own OnEnter/OnLeave hover styling.
-- body may be a function, called on each hover, for text that changes.
function Kit.Tooltip(frame, title, body)
    frame:HookScript('OnEnter', function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, 'ANCHOR_TOP')
        GameTooltip:SetText(title)
        local text = body
        if type(text) == 'function' then text = text(self) end
        if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    frame:HookScript('OnLeave', function()
        if GameTooltip then GameTooltip:Hide() end
    end)
end

function Kit.Checkbox(parent, id, onClick)
    local box = control(parent, id, 'checkbox')
    box.isCheckbox = true
    box:SetSize(18, 18)
    box:SetScript('OnClick', onClick)
    return box
end

-- A checkbox with a text label beside it; clicking the label clicks the box.
-- Call box:FitLabel() after fonts change (e.g. on render).
function Kit.LabeledCheckbox(parent, id, label, onClick)
    local box = Kit.Checkbox(parent, id, onClick)
    -- Parented to the box, so it hides and dims with it.
    box.label = Kit.Text(box, 'control', 'text')
    box.label:SetPoint('LEFT', box, 'RIGHT', 6, 0)
    box.label:SetJustifyV('MIDDLE')
    box.label:SetWordWrap(false)
    box.label:SetText(label)
    function box:FitLabel()
        self:SetHitRectInsets(0, -(6 + self.label:GetStringWidth()), 0, 0)
    end
    box:FitLabel()
    return box
end

-- Gray hint text inside an empty input, hidden while it has focus or text.
-- Both edges are anchored and it doesn't wrap, so a large font truncates it
-- instead of spilling out of the box.
function Kit.UpdatePlaceholder(input)
    input.placeholder:SetShown(input:GetText() == '' and not input:HasFocus())
end

function Kit.Placeholder(input, text)
    input.placeholder = Kit.Text(input, 'control', 'muted')
    input.placeholder:SetPoint('LEFT', 8, 0)
    input.placeholder:SetPoint('RIGHT', -8, 0)
    input.placeholder:SetWordWrap(false)
    input.placeholder:SetText(text)
    input:HookScript('OnTextChanged', Kit.UpdatePlaceholder)
    input:HookScript('OnEditFocusGained', Kit.UpdatePlaceholder)
    input:HookScript('OnEditFocusLost', Kit.UpdatePlaceholder)
    return input.placeholder
end

function Kit.Input(parent, id, maxLetters)
    local input = control(parent, id, 'input')
    input:SetHeight(24)
    input:SetMaxLetters(maxLetters or 0)
    -- Plain arrow keys reach OnArrowPressed (Up/Down move through lists).
    if input.SetAltArrowKeyMode then input:SetAltArrowKeyMode(false) end
    Kit.Check(app.fonts:Apply(input, 'control'))
    Kit.Check(app.ui:Color(input, 'text'))
    return input
end

---------------------------------------------------------------- keyboard focus
-- Web-style focus: an accent outline around whatever has keyboard focus, Tab
-- and Shift+Tab to move between fields, buttons reachable by Tab.

-- Outlines frame while source (an EditBox, default frame itself) has focus.
function Kit.FocusRing(frame, source)
    local THICK, OUT = 2, 2
    local edges = {}
    local function edge(a, b, x1, y1, x2, y2, horizontal)
        local texture = frame:CreateTexture(nil, 'OVERLAY')
        texture:SetColorTexture(1, 1, 1, 1)
        Kit.Check(app.ui:Color(texture, 'accent'))
        texture:SetPoint(a, x1, y1)
        texture:SetPoint(b, x2, y2)
        if horizontal then texture:SetHeight(THICK) else texture:SetWidth(THICK) end
        texture:Hide()
        edges[#edges + 1] = texture
    end
    edge('TOPLEFT', 'TOPRIGHT', -OUT, OUT, OUT, OUT, true)
    edge('BOTTOMLEFT', 'BOTTOMRIGHT', -OUT, -OUT, OUT, -OUT, true)
    edge('TOPLEFT', 'BOTTOMLEFT', -OUT, OUT, -OUT, -OUT, false)
    edge('TOPRIGHT', 'BOTTOMRIGHT', OUT, OUT, OUT, -OUT, false)
    local function show(value) for _, texture in ipairs(edges) do texture:SetShown(value) end end
    source = source or frame
    source:HookScript('OnEditFocusGained', function() show(true) end)
    source:HookScript('OnEditFocusLost', function() show(false) end)
    frame.focusRing = edges
end

-- Lets Tab reach a button or checkbox. WoW only gives keyboard focus to edit
-- boxes, so an invisible one sits on the control (mouse clicks pass through
-- it): Space clicks (a checkbox toggles), Enter clicks or calls
-- options.onEnter, Escape lets go. Returns that edit box; give it an
-- OnTabPressed script to continue the tab order.
function Kit.Focusable(button, options)
    options = options or {}
    local proxy = CreateFrame('EditBox', nil, button)
    proxy.owner = button
    proxy:SetAutoFocus(false)
    proxy:EnableMouse(false)
    proxy:SetAllPoints(button)
    proxy:SetAlpha(0)
    Kit.Check(app.fonts:Apply(proxy, 'control'))
    local function click()
        if not button:IsEnabled() then return end
        if button.isCheckbox then button:SetChecked(not button:GetChecked()) end
        local onClick = button:GetScript('OnClick')
        if onClick then onClick(button, 'LeftButton') end
    end
    proxy:SetScript('OnEnterPressed', options.onEnter or click)
    proxy:SetScript('OnSpacePressed', click)
    -- Swallow typing (including the space that just clicked).
    proxy:SetScript('OnTextChanged', function(box) if box:GetText() ~= '' then box:SetText('') end end)
    proxy:SetScript('OnEscapePressed', function(box) box:ClearFocus() end)
    -- Never keep the keyboard in an invisible box once its window closes.
    proxy:SetScript('OnHide', function(box) box:ClearFocus() end)
    Kit.FocusRing(button, proxy)
    button.focus = proxy
    return proxy
end

-- Focuses the next (or previous) visible, enabled edit box in order after
-- `from`, wrapping around. A Focusable's box is skipped while its control is
-- disabled.
function Kit.FocusNext(order, from, backwards)
    local count, index = #order, 0
    for i, field in ipairs(order) do
        if field == from then index = i end
    end
    local step = backwards and -1 or 1
    for _ = 1, count do
        index = index + step
        if index < 1 then index = count elseif index > count then index = 1 end
        local field = order[index]
        if field:IsVisible() and field:IsEnabled() and (not field.owner or field.owner:IsEnabled()) then
            field:SetFocus()
            return field
        end
    end
end

function Kit.ShiftDown()
    return IsShiftKeyDown ~= nil and IsShiftKeyDown() == true
end

-- Converts between a frame's center and an offset (in UIParent units) from the
-- screen center, so saved positions survive scale changes.
function Kit.Place(frame, x, y)
    local ratio = UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
    frame:ClearAllPoints()
    frame:SetPoint('CENTER', UIParent, 'CENTER', x * ratio, y * ratio)
end

function Kit.SavePosition(frame)
    local cx, cy = frame:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if not (cx and cy and ux and uy) then return end
    local ratio = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local function round(value) return math.floor(value + 0.5) end
    local values = { [frame.xKey] = round(cx * ratio - ux), [frame.yKey] = round(cy * ratio - uy) }
    if frame.movedKey then values[frame.movedKey] = true end
    Kit.Check(app:SetMany(values))
end

-- A movable, skinned window that closes with Escape.
-- placement: { x = settingKey, y = settingKey, moved = settingKey?, default = { fx, fy }? }
--   x/y hold the saved center. If `moved` is given, the window opens with its
--   center at `default` (fractions of the screen) until the player drags it.
function Kit.Window(name, width, height, placement)
    local xKey, yKey = placement.x, placement.y
    local frame = CreateFrame('Frame', name, UIParent, 'BackdropTemplate')
    frame:Hide()
    frame:SetSize(width, height)
    frame:SetFrameStrata('DIALOG')
    frame:SetToplevel(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag('LeftButton')
    if frame.SetDontSavePosition then frame:SetDontSavePosition(true) end
    frame:SetScript('OnDragStart', function(self) self:StartMoving() end)
    frame:SetScript('OnDragStop', function(self)
        self:StopMovingOrSizing()
        Kit.SavePosition(self)
    end)
    Kit.Check(app.ui:Style(frame, 'dialog'))
    local kept = app.layout:KeepOnScreen(frame, { margin = 8 })
    if not kept then frame:SetClampedToScreen(true) end
    if UISpecialFrames then table.insert(UISpecialFrames, name) end

    frame.xKey, frame.yKey = xKey, yKey
    frame.movedKey, frame.defaultCenter = placement.moved, placement.default
    frame.close = Kit.CloseButton(frame)
    return frame
end

-- The X in a window's top right corner. Its icon lines up with the content's
-- right edge and the title's top (PAD in from each), so the button itself
-- sits (24 - 16) / 2 = 4 further out.
Kit.CORNER = Kit.PAD - 4
function Kit.CloseButton(frame)
    local button = Kit.Button(frame, {
        label = 'X', icon = Kit.ICONS.close, variant = 'ghost', size = 'icon',
        onClick = function() frame:Hide() end,
    })
    button:SetPoint('TOPRIGHT', -Kit.CORNER, -Kit.CORNER)
    return button
end

-- Applies scale and saved position. Call when the window opens and on changes.
function Kit.ApplyPlacement(frame, values)
    frame:SetScale(values.scale)
    local x, y = values[frame.xKey], values[frame.yKey]
    if frame.movedKey and not values[frame.movedKey] and frame.defaultCenter then
        x = (frame.defaultCenter[1] - 0.5) * UIParent:GetWidth()
        y = (frame.defaultCenter[2] - 0.5) * UIParent:GetHeight()
    end
    Kit.Place(frame, x, y)
end

function Kit.SelectPlacement(frame)
    return app:SelectSettings(function(values)
        local selected = { scale = values.scale, [frame.xKey] = values[frame.xKey], [frame.yKey] = values[frame.yKey] }
        if frame.movedKey then selected[frame.movedKey] = values[frame.movedKey] end
        return selected
    end)
end

-- Vertical scroll area with an SND-styled scrollbar.
function Kit.Scroller(parent)
    local scroll = CreateFrame('ScrollFrame', nil, parent)
    local content = CreateFrame('Frame', nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)

    local bar = CreateFrame('Slider', nil, parent, 'BackdropTemplate')
    bar:SetOrientation('VERTICAL')
    bar:SetWidth(8)
    bar:SetMinMaxValues(0, 0)
    bar:SetValueStep(1)
    bar:SetValue(0)
    bar:EnableMouse(true)
    bar:SetPoint('TOPLEFT', scroll, 'TOPRIGHT', 6, 0)
    bar:SetPoint('BOTTOMLEFT', scroll, 'BOTTOMRIGHT', 6, 0)
    Kit.Check(app.ui:Style(bar, 'scrollbar'))
    bar:SetScript('OnValueChanged', function(_, value) scroll:SetVerticalScroll(value) end)

    scroll:EnableMouseWheel(true)
    scroll:SetScript('OnMouseWheel', function(_, delta)
        local low, high = bar:GetMinMaxValues()
        bar:SetValue(math.max(low, math.min(high, bar:GetValue() - delta * 40)))
    end)

    local scroller = { scroll = scroll, content = content, bar = bar }
    function scroller:Width()
        return math.max(1, scroll:GetWidth())
    end
    -- width: the content width, when the caller knows it (the scroll frame's
    -- own size can lag a re-anchor until the next layout pass).
    function scroller:SetContentHeight(height, width)
        content:SetWidth(width or self:Width())
        content:SetHeight(math.max(1, height))
        local maximum = math.max(0, height - scroll:GetHeight())
        bar:SetMinMaxValues(0, maximum)
        bar:SetShown(maximum > 0)
        if bar:GetValue() > maximum then bar:SetValue(maximum) end
        scroll:SetVerticalScroll(bar:GetValue())
    end
    return scroller
end

-- Opens a styled context menu. build(root) adds rows with MenuUtil's API.
function Kit.Menu(owner, build)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        build(root)
        Kit.Check(app.ui:StyleMenu(root))
    end)
end
