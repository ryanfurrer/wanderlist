-- Shared building blocks for Wanderlist windows. Everything is registered with SND
-- (ui:Style, fonts:Apply, ui:Color) so every skin and font setting applies.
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

-- Colors a font string or texture: a theme color role (follows the skin) or
-- a fixed RGBA table (Kit.DANGER).
function Kit.Paint(object, color)
    if type(color) == 'table' then
        local set = object.SetTextColor or object.SetVertexColor
        set(object, unpack(color))
    else
        Kit.Check(app.ui:Color(object, color or 'text'))
    end
end

-- A see-through texture in a theme color, like a section band. A texture's
-- alpha is its vertex color's alpha, and SND recolors with SetVertexColor at
-- full alpha on skin changes, so Kit puts the alpha back afterwards. Change it
-- with Kit.SetTint, not SetAlpha, or a skin change undoes it.
local tinted = setmetatable({}, { __mode = 'k' })
function Kit.SetTint(texture, alpha)
    tinted[texture] = alpha
    texture:SetAlpha(alpha)
end
function Kit.Tint(texture, role, alpha)
    texture:SetColorTexture(1, 1, 1, 1)
    Kit.Check(app.ui:Color(texture, role))
    Kit.SetTint(texture, alpha)
end

-- The current skin: its ID, its look ('minimal' or 'forever') and whether it
-- is a light one. An unknown ID is shown as WoW Forever, as SND does.
local SKINS = {
    minimal = { look = 'minimal' }, minimalLight = { look = 'minimal', light = true },
    forever = { look = 'forever' }, foreverLight = { look = 'forever', light = true },
}
function Kit.Skin()
    local id = app:Get('theme')
    if not SKINS[id] then id = 'forever' end
    return id, SKINS[id].look, SKINS[id].light == true
end

-- The game's fonts cast a black shadow. Dark ink on a light skin is cleaner
-- without it, so Kit's text drops it there and gets it back on dark skins.
local shaded = setmetatable({}, { __mode = 'k' })
function Kit.Shadow(text, on)
    if not text.SetShadowColor then return end
    text:SetShadowColor(0, 0, 0, on and 1 or 0)
end
local function shade(text)
    shaded[text] = true
    local _, _, light = Kit.Skin()
    Kit.Shadow(text, not light)
end

function Kit.Text(parent, role, color)
    local text = parent:CreateFontString(nil, 'OVERLAY', 'GameFontHighlight')
    Kit.Check(app.fonts:Apply(text, role or 'body'))
    Kit.Paint(text, color)
    shade(text)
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
    Kit.Paint(icon.texture, color)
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
-- Buttons in the variants and sizes of shadcn/ui's Button:
--
--   variant  'default'      The primary button. In WoW Forever, the game's red
--                           button with white text.
--            'outline'      Just a border.
--            'secondary'    Quieter than default, for an action beside one.
--                           In WoW Forever, SND's dark bordered button.
--            'ghost'        Nothing until you point at it, then secondary's
--                           fill without its border. For small, frequent
--                           actions that shouldn't compete with the content.
--            'destructive'  For deleting. In WoW Forever, the red button with
--                           yellow text; in Minimal, red.
--            'link'         Clickable text.
--   In the WoW Forever skin each is built from the game's own pieces (see
--   STYLES below), so they feel like WoW; Minimal keeps them flat.
--   size     'xs' 18, 'sm' 20, 'default' 24, 'lg' 28 tall;
--            'icon-xs', 'icon-sm', 'icon', 'icon-lg': square, icon only.
--
-- Kit.Button(parent, {
--     label = 'Add',           -- text; for icon sizes, shown only if the art is missing
--     icon = Kit.ICONS.plus,   -- optional; with a label it sits before the text
--     variant = 'ghost', size = 'icon-sm',
--     width = 64,              -- optional; otherwise it fits the content
--     tooltip = { 'Title', 'Body or function' },
--     onClick = function(button) end,
-- })
--
-- See them all in game with /wanderlist buttons (UI/Gallery.lua).
local SIZES = {
    xs = { height = 18, pad = 6, icon = 12 },
    sm = { height = 20, pad = 8, icon = 14 },
    default = { height = 24, pad = 12, icon = 16 },
    lg = { height = 28, pad = 16, icon = 18 },
    ['icon-xs'] = { height = 18, pad = 4, icon = 12, square = true },
    ['icon-sm'] = { height = 20, pad = 6, icon = 14, square = true },
    icon = { height = 24, pad = 8, icon = 16, square = true },
    ['icon-lg'] = { height = 28, pad = 8, icon = 18, square = true },
}
Kit.BUTTON_SIZES = { 'xs', 'sm', 'default', 'lg', 'icon-xs', 'icon-sm', 'icon', 'icon-lg' }

-- Colors outside the themes. The WoW Forever skin must stay identical to
-- SND's preset (that's what turns on the game's dialog art), so it can't gain
-- any. DANGER reads on dark backgrounds, DANGER_LIGHT on light ones; GOLD and
-- WHITE are the game's own text colors (NORMAL_FONT_COLOR,
-- HIGHLIGHT_FONT_COLOR).
Kit.DANGER = { 0.96, 0.42, 0.36, 1 }
Kit.DANGER_LIGHT = { 0.74, 0.16, 0.12, 1 }
Kit.GOLD = { 1, 0.82, 0, 1 }
Kit.WHITE = { 1, 1, 1, 1 }
-- The fill of SND's Forever controls (UI.lua), our secondary button.
local GAME_FILL = { 0.13, 0.105, 0.075, 0.98 }

-- How each drawn variant (all but default) looks in each skin.
--   color, hoverColor   text and icon (theme role or RGBA)
--   fill                a flat background (theme role or RGBA), at alpha
--                       rest / hover / pressed
--   border              a 1-pixel outline (theme role)
--   underline           a line under the text on hover
--   dim                 content alpha at rest
--   backdrop            SND's control look, copied: 'game' (Forever's dark
--                       fill and tooltip border), 'edge' (that border alone)
--                       or 'thin' (Minimal's line around the surface color).
--                       The border lights up (hoverEdge, else accent) when
--                       pointed at; disabled fades the whole button, like SND.
-- WoW Forever uses the game's own pieces, so they feel like WoW:
--   art                 an atlas per state, stretched with SLICE-wide edges kept
--   glow                an atlas added on hover
--   pressed content moves 1 down and right, like the game's buttons.
-- A Forever style whose art the client lacks uses its `fallback` style (or
-- the Minimal one of the same shade). Light skins are below the table.
local STYLES = {
    minimal = {
        -- SND's own Minimal button.
        default = { color = 'text', backdrop = 'thin' },
        outline = { color = 'text', fill = 'accent', rest = 0, hover = 0.12, pressed = 0.22, border = 'border' },
        secondary = { color = 'text', fill = 'text', rest = 0.08, hover = 0.14, pressed = 0.20 },
        -- Secondary's fill, but only when pointed at or pressed.
        ghost = { color = 'text', fill = 'text', rest = 0, hover = 0.14, pressed = 0.20, dim = 0.75 },
        destructive = { color = Kit.DANGER, fill = Kit.DANGER, rest = 0.14, hover = 0.24, pressed = 0.34 },
        link = { color = 'accent', underline = true },
    },
    forever = {
        -- The game's red button, white text (the dialog box button).
        default = {
            color = Kit.WHITE, slice = 6, glow = 'ui-dialogbox-button-highlight', fallback = 'secondary',
            art = {
                rest = 'ui-dialogbox-button-up', pressed = 'ui-dialogbox-button-down',
                disabled = 'ui-dialogbox-button-disabled',
            },
        },
        -- SND's own Forever button: dark, with the tooltip-style border.
        secondary = { color = 'text', backdrop = 'game' },
        -- The same border, no fill.
        outline = { color = 'text', backdrop = 'edge' },
        -- Secondary's dark fill when pointed at or pressed, without its border.
        ghost = { color = 'text', fill = GAME_FILL, rest = 0, hover = 1, pressed = 1, dim = 0.75 },
        -- The same red button as default, with the game's yellow text (some of
        -- its own buttons use it). Without the art: the dark button, yellow text.
        destructive = {
            color = Kit.GOLD, slice = 6, glow = 'ui-dialogbox-button-highlight',
            fallback = { color = Kit.GOLD, backdrop = 'game' },
            art = {
                rest = 'ui-dialogbox-button-up', pressed = 'ui-dialogbox-button-down',
                disabled = 'ui-dialogbox-button-disabled',
            },
        },
        -- Clickable text in the game: gold, lighter when pointed at.
        link = { color = 'accent', hoverColor = 'text' },
    },
}
-- Minimal Light: the same, with a red that reads on white.
STYLES.minimalLight = {}
for variant, style in pairs(STYLES.minimal) do STYLES.minimalLight[variant] = style end
STYLES.minimalLight.destructive = {
    color = Kit.DANGER_LIGHT, fill = Kit.DANGER_LIGHT, rest = 0.10, hover = 0.16, pressed = 0.24,
}
-- Parchment: the same red buttons; the dark ones become the tooltip-style
-- border around a darker wash of the paper, which ghost shows on hover.
STYLES.foreverLight = {
    default = STYLES.forever.default,
    destructive = STYLES.forever.destructive,
    secondary = { color = 'text', backdrop = 'edge', fill = 'border', rest = 0.22, hover = 0.32, pressed = 0.40 },
    outline = { color = 'text', backdrop = 'edge' },
    ghost = { color = 'text', fill = 'border', rest = 0, hover = 0.32, pressed = 0.40, dim = 0.8 },
    link = { color = 'accent', hoverColor = 'text' },
}
-- Where a Forever skin's buttons go when the client lacks their art.
local PLAIN = { forever = 'minimal', foreverLight = 'minimalLight' }
Kit.BUTTON_VARIANTS = { 'default', 'outline', 'secondary', 'ghost', 'destructive', 'link' }
local ICON_GAP = 6
local DISABLED = 0.35
-- SND's control backdrops (UI.lua), so these match its other controls.
local BACKDROPS = {
    game = {
        bgFile = 'Interface\\Buttons\\WHITE8X8', edgeFile = 'Interface\\Tooltips\\UI-Tooltip-Border', edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    },
    edge = { edgeFile = 'Interface\\Tooltips\\UI-Tooltip-Border', edgeSize = 8 },
    thin = {
        bgFile = 'Interface\\Buttons\\WHITE8X8', edgeFile = 'Interface\\Buttons\\WHITE8X8', edgeSize = 1,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    },
}
local SND_DISABLED = 0.45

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
        icon:SetPoint('CENTER', button.content or button, 'CENTER', left + iconWidth / 2, 0)
    end
    if showText then
        label:ClearAllPoints()
        label:SetPoint('CENTER', button.content or button, 'CENTER', left + iconWidth + gap + textWidth / 2, raise)
    end
end

-- A theme role's color in the current skin, or an RGBA table as is.
local function themeColor(color)
    if type(color) == 'table' then return color end
    local id = Kit.Skin()
    return ns.THEMES[id].colors[color] or Kit.WHITE
end

local function setAtlas(texture, name)
    if texture.atlasName == name then return true end
    local ok = pcall(texture.SetAtlas, texture, name)
    if ok then texture.atlasName = name end
    return ok
end

local function state(button)
    if not button:IsEnabled() then return 'disabled' end
    if button.pressed then return 'pressed' end
    if button.hovered then return 'hover' end
    return 'rest'
end

local function paint(button)
    local style, now = button.style, state(button)
    local lit = now == 'hover' or now == 'pressed'
    if button.fill then
        button.fill:SetShown(style.fill ~= nil)
        button.fill:SetAlpha(now == 'disabled' and (style.rest or 0) * DISABLED or style[now] or 0)
    end
    if button.art then
        local art = style.art
        button.art:SetShown(art ~= nil)
        if art then setAtlas(button.art, art[now] or art.rest) end
    end
    if button.glow then
        button.glow:SetShown(style.glow ~= nil and lit)
        button.glow:SetAlpha(now == 'pressed' and 0.6 or 1)
    end
    if style.backdrop and button.SetBackdropBorderColor then
        local edge = (lit and now ~= 'disabled') and (style.hoverEdge or 'accent') or 'border'
        button:SetBackdropBorderColor(unpack(themeColor(edge)))
    end
    if button.underline then button.underline:SetShown(style.underline == true and lit) end

    local color = (lit and style.hoverColor) or style.color
    Kit.Paint(button.label, color)
    if button.icon then Kit.Paint(button.icon.texture, color) end
    if style.backdrop then
        -- Like SND's controls: the whole button fades when disabled.
        button:SetAlpha(now == 'disabled' and SND_DISABLED or 1)
        button.content:SetAlpha(1)
    else
        button:SetAlpha(1)
        button.content:SetAlpha(now == 'disabled' and DISABLED or (now == 'rest' and style.dim) or 1)
    end
    -- The game's buttons push their label down and right while pressed.
    local push = (button.theme == 'forever' and now == 'pressed') and 1 or 0
    button.content:ClearAllPoints()
    button.content:SetPoint('TOPLEFT', push, -push)
    button.content:SetPoint('BOTTOMRIGHT', push, -push)
end

-- A 1-pixel outline in a theme color, inside the frame's edges.
local function outline(frame)
    local edges = {}
    local function edge(a, b, horizontal)
        local texture = frame:CreateTexture(nil, 'BORDER')
        texture:SetColorTexture(1, 1, 1, 1)
        texture:SetPoint(a)
        texture:SetPoint(b)
        if horizontal then texture:SetHeight(1) else texture:SetWidth(1) end
        edges[#edges + 1] = texture
    end
    edge('TOPLEFT', 'TOPRIGHT', true)
    edge('BOTTOMLEFT', 'BOTTOMRIGHT', true)
    edge('TOPLEFT', 'BOTTOMLEFT', false)
    edge('TOPRIGHT', 'BOTTOMRIGHT', false)
    return edges
end

-- Puts on the look for the current skin. Runs when the button is made and
-- whenever the skin changes. Layers are made the first time they're needed.
local function skin(button)
    local id, look, light = Kit.Skin()
    local style = STYLES[id][button.variant]
    if look == 'forever' and style.art and not firstAtlas({ style.art.rest }) then
        local fallback = style.fallback
        if type(fallback) == 'string' then fallback = STYLES[id][fallback] end
        if fallback then style = fallback else look, style = 'minimal', STYLES[PLAIN[id]][button.variant] end
    end
    -- button.theme is the look ('minimal' or 'forever') the button ended up with.
    button.theme, button.style = look, style
    -- White text on the red art keeps the game's shadow, even on parchment.
    Kit.Shadow(button.label, not light or style.art ~= nil)

    if style.fill then
        if not button.fill then
            button.fill = button:CreateTexture(nil, 'BACKGROUND')
            button.fill:SetColorTexture(1, 1, 1, 1)
        end
        -- Inside a backdrop's border, so it doesn't show past the round corners.
        local inset = style.backdrop and 2 or 0
        button.fill:ClearAllPoints()
        button.fill:SetPoint('TOPLEFT', inset, -inset)
        button.fill:SetPoint('BOTTOMRIGHT', -inset, inset)
        Kit.Paint(button.fill, style.fill)
    end
    if style.border and not button.edges then button.edges = outline(button) end
    for _, texture in ipairs(button.edges or {}) do
        texture:SetShown(style.border ~= nil)
        if style.border then Kit.Paint(texture, style.border) end
    end
    if button.SetBackdrop then
        button:SetBackdrop(style.backdrop and BACKDROPS[style.backdrop] or nil)
        if style.backdrop == 'game' then
            button:SetBackdropColor(unpack(GAME_FILL))
        elseif style.backdrop == 'thin' then
            button:SetBackdropColor(unpack(themeColor('surface')))
        end
    end
    if style.art and not button.art then
        button.art = button:CreateTexture(nil, 'BACKGROUND')
        button.art:SetAllPoints()
    end
    if button.art and style.slice and button.art.SetTextureSliceMargins then
        local s = style.slice
        button.art:SetTextureSliceMargins(s, s, s, s)
        if button.art.SetTextureSliceMode and Enum and Enum.UITextureSliceMode then
            button.art:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
        end
    end
    if style.glow then
        if not button.glow then
            button.glow = button:CreateTexture(nil, 'ARTWORK')
            button.glow:SetAllPoints()
            if button.glow.SetBlendMode then button.glow:SetBlendMode('ADD') end
        end
        setAtlas(button.glow, style.glow)
    end
    if style.underline and not button.underline then
        button.underline = button.content:CreateTexture(nil, 'ARTWORK')
        button.underline:SetColorTexture(1, 1, 1, 1)
        button.underline:SetHeight(1)
        button.underline:SetPoint('TOPLEFT', button.label, 'BOTTOMLEFT', 0, -1)
        button.underline:SetPoint('TOPRIGHT', button.label, 'BOTTOMRIGHT', 0, -1)
    end
    if button.underline and style.underline then Kit.Paint(button.underline, style.color) end
    paint(button)
end

local function drawn(parent)
    local button = CreateFrame('Button', nil, parent, 'BackdropTemplate')
    button:RegisterForClicks('LeftButtonUp')
    -- Content sits in its own frame so hover and disabled fade it as one, and
    -- a press can nudge it.
    button.content = CreateFrame('Frame', nil, button)
    button.content:SetAllPoints()
    button:SetScript('OnEnter', function(self) self.hovered = true; paint(self) end)
    button:SetScript('OnLeave', function(self) self.hovered, self.pressed = false, false; paint(self) end)
    button:SetScript('OnMouseDown', function(self) self.pressed = true; paint(self) end)
    button:SetScript('OnMouseUp', function(self) self.pressed = false; paint(self) end)
    button:SetScript('OnEnable', paint)
    button:SetScript('OnDisable', paint)
    return button
end

function Kit.Button(parent, spec)
    local variant = spec.variant or 'default'
    local size = SIZES[spec.size or 'default'] or error('Wanderlist: unknown button size ' .. tostring(spec.size), 2)
    if not STYLES.minimal[variant] then error('Wanderlist: unknown button variant ' .. tostring(variant), 2) end
    local button = drawn(parent)
    button.variant, button.sizeSpec, button.fixedWidth = variant, size, spec.width

    local holder = button.content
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
    skin(button)
    buttons[button] = true

    button:SetScript('OnClick', spec.onClick)
    if spec.tooltip then Kit.Tooltip(button, spec.tooltip[1], spec.tooltip[2]) end
    return button
end

-- Skin changes restyle drawn buttons and restore tints; font changes refit
-- every button.
local buttonScope = app:Scope('kit-buttons')
buttonScope:Watch(app:SelectAppearance(function(value) return value end), function()
    for texture, alpha in pairs(tinted) do texture:SetAlpha(alpha) end
    local _, _, light = Kit.Skin()
    for text in pairs(shaded) do Kit.Shadow(text, not light) end
    for frame in pairs(Kit.dialogs) do Kit.Dress(frame) end
    for button in pairs(buttons) do
        skin(button)
        button:Fit()
    end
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
    shade(input)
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
-- Window backgrounds. SND draws every dialog-styled frame for the skin; on
-- WoW Forever Parchment, Kit then puts the quest frame's paper inside the
-- game's dialog border (as SND draws it for WoW Forever). Without the paper
-- art the window keeps SND's flat parchment color.
local PARCHMENT = 'questbg-parchment'
local PARCHMENT_INSET = 7
local PARCHMENT_BACKDROP = {
    edgeFile = 'Interface\\DialogFrame\\UI-DialogBox-Border', tile = true, tileEdge = true, tileSize = 32,
    edgeSize = 32, insets = { left = 11, right = 12, top = 12, bottom = 11 },
}
Kit.dialogs = setmetatable({}, { __mode = 'k' })

-- Shows the middle of the paper at its own proportions (like CSS's
-- background-size: cover), so a short popup isn't a squashed page. The torn
-- edges (PARCHMENT_TRIM of each side) are left off; the border frames it.
local PARCHMENT_TRIM = 0.04
local function cover(frame)
    local paper = frame.parchment
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(PARCHMENT)
    local width = (frame:GetWidth() or 0) - PARCHMENT_INSET * 2
    local height = (frame:GetHeight() or 0) - PARCHMENT_INSET * 2
    if not (paper and info and info.leftTexCoord and info.width and info.height) then return end
    if width <= 0 or height <= 0 or info.width <= 0 or info.height <= 0 then return end
    local left, right, top, bottom = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
    local trimX, trimY = (right - left) * PARCHMENT_TRIM, (bottom - top) * PARCHMENT_TRIM
    left, right, top, bottom = left + trimX, right - trimX, top + trimY, bottom - trimY
    local paperRatio, frameRatio = info.width / info.height, width / height
    if frameRatio > paperRatio then
        local keep = (bottom - top) * paperRatio / frameRatio
        top = top + ((bottom - top) - keep) / 2
        bottom = top + keep
    else
        local keep = (right - left) * frameRatio / paperRatio
        left = left + ((right - left) - keep) / 2
        right = left + keep
    end
    paper:SetTexCoord(left, right, top, bottom)
end

function Kit.Dress(frame)
    local id = Kit.Skin()
    local on = id == 'foreverLight' and firstAtlas({ PARCHMENT }) ~= nil
    if on and not frame.parchment then
        frame.parchment = frame:CreateTexture(nil, 'BACKGROUND', nil, -8)
        frame.parchment:SetPoint('TOPLEFT', PARCHMENT_INSET, -PARCHMENT_INSET)
        frame.parchment:SetPoint('BOTTOMRIGHT', -PARCHMENT_INSET, PARCHMENT_INSET)
        frame:HookScript('OnSizeChanged', function(self) if self.parchment:IsShown() then cover(self) end end)
    end
    if frame.parchment then frame.parchment:SetShown(on) end
    if not on then return end
    frame.parchment.atlasName = nil
    setAtlas(frame.parchment, PARCHMENT)
    cover(frame)
    frame:SetBackdrop(PARCHMENT_BACKDROP)
    frame:SetBackdropBorderColor(0.98, 0.95, 0.87, 1)
end

-- Styles frame as a window for the current skin.
function Kit.Dialog(frame)
    Kit.Check(app.ui:Style(frame, 'dialog'))
    Kit.dialogs[frame] = true
    Kit.Dress(frame)
end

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
    Kit.Dialog(frame)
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
