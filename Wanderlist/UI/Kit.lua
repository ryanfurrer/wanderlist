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

function Kit.Button(parent, id, label, width, onClick)
    local button = control(parent, id, 'button')
    button:SetSize(width or 80, 24)
    if not button.label then
        button.label = Kit.Text(button, 'control', 'text')
        button.label:SetPoint('CENTER')
        button.label:SetJustifyV('MIDDLE')
    end
    button.label:SetText(label)
    button:SetScript('OnClick', onClick)
    return button
end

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
    frame.close = Kit.Button(frame, 'close', 'X', 24, function() frame:Hide() end)
    frame.close:SetPoint('TOPRIGHT', -10, -10)
    return frame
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
    function scroller:SetContentHeight(height)
        content:SetWidth(self:Width())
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
