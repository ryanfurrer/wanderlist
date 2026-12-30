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
-- The tint is on top of the role's own alpha (a see-through skin's border
-- is faint), which setting the alpha would otherwise replace.
local tinted = setmetatable({}, { __mode = 'k' })
local tintRoles = setmetatable({}, { __mode = 'k' })
local fades = setmetatable({}, { __mode = 'k' })
local function tintAlpha(texture)
    local role, theme = tintRoles[texture], ns.THEMES and ns.THEMES[app:Get('theme')]
    local color = role and theme and theme.colors[role]
    return (tinted[texture] or 1) * (color and color[4] or 1)
end
Kit.TintAlpha = tintAlpha
function Kit.SetTint(texture, alpha)
    tinted[texture] = alpha
    if fades[texture] and Kit.PaintFade(texture) then return end
    texture:SetAlpha(tintAlpha(texture))
end
function Kit.Tint(texture, role, alpha)
    texture:SetColorTexture(1, 1, 1, 1)
    Kit.Check(app.ui:Color(texture, role))
    tintRoles[texture] = role
    Kit.SetTint(texture, alpha)
end

-- How the skin draws Kit's pieces: 'forever' (the game's art), 'trail' (no
-- window, like the quest tracker) or 'minimal' (flat; Minimal, Veil and
-- Wayfarer, each in its own colors).
function Kit.Look()
    local theme = app:Get('theme')
    if theme == 'forever' or theme == 'trail' then return theme end
    return 'minimal'
end

-- A band that fades out to the right in Trail (like the quest tracker's
-- headers), and is flat in the other skins. Use after Kit.Tint; its tint
-- (Kit.SetTint) is the left end's alpha, times boost. A gradient sets the
-- texture's color and alpha at its corners, so the tint goes into it.
-- Returns whether it drew the fade.
function Kit.PaintFade(texture)
    local fade = fades[texture]
    if Kit.Look() ~= 'trail' or not texture.SetGradient or not CreateColor then return false end
    local color = ns.THEMES.trail.colors[fade.role] or Kit.WHITE
    local r, g, b = color[1], color[2], color[3]
    local alpha = math.min(1, tintAlpha(texture) * fade.boost)
    texture:SetAlpha(1)
    texture:SetGradient('HORIZONTAL', CreateColor(r, g, b, alpha), CreateColor(r, g, b, 0))
    return true
end
function Kit.Fade(texture, role, boost)
    fades[texture] = { role = role, boost = boost or 1 }
    Kit.PaintFade(texture)
end

function Kit.Text(parent, role, color)
    local text = parent:CreateFontString(nil, 'OVERLAY', 'GameFontHighlight')
    Kit.Check(app.fonts:Apply(text, role or 'body'))
    Kit.Paint(text, color)
    text:SetJustifyH('LEFT')
    text:SetJustifyV('TOP')
    return text
end

-- A checkbox (or icon) beside wrapping text, lined up with the text's first
-- line: returns how far down from the row's top the text and the box go.
-- The middle of a line's letters sits about LETTER_MIDDLE of the font size
-- below the line's top (estimated from the game's fonts in a screenshot).
Kit.LETTER_MIDDLE = 0.37
function Kit.FirstLineOffsets(text, boxHeight)
    local _, size = text:GetFont()
    size = tonumber(size) or 12
    local letters = size * Kit.LETTER_MIDDLE
    local middle = math.max(letters, boxHeight / 2 + 1)
    return math.floor(middle - letters + 0.5), math.floor(middle - boxHeight / 2 + 0.5)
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
    quests = { 'questnormal' },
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
Kit.FirstAtlas = firstAtlas

-- Inline markup for the first atlas in `names` the client has, size x size
-- and in its own colors, followed by a space; '' when it has none.
function Kit.AtlasMarkup(names, size)
    local name = firstAtlas(names)
    if not name then return '' end
    size = math.floor(size or 14)
    return string.format('|A:%s:%d:%d|a ', name, size, size)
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
--   variant  'default'      The primary button. In Forever, the game's red
--                           button with white text.
--            'outline'      Just a border.
--            'secondary'    Quieter than default, for an action beside one.
--                           In Forever, SND's dark bordered button.
--            'ghost'        Nothing until you point at it, then secondary's
--                           fill without its border. For small, frequent
--                           actions that shouldn't compete with the content.
--            'destructive'  For deleting. In Forever, the red button with
--                           yellow text; in Minimal, red.
--            'link'         Clickable text.
--   In the Forever skin each is built from the game's own pieces (see
--   STYLES below), so they feel like WoW; Minimal keeps them flat.
--   size     'xs' 18, 'sm' 20, 'default' 24, 'lg' 28 tall;
--            'icon-xs', 'icon-sm', 'icon', 'icon-lg': square, icon only.
--
-- Kit.Button(parent, {
--     label = 'Add',           -- text; for icon sizes, shown only if the art is missing
--     icon = Kit.ICONS.plus,   -- optional; with a label it sits before the text
--     variant = 'ghost', size = 'icon-sm',
--     width = 64,              -- optional; otherwise it fits the content
--     primary = true,          -- optional; the window's main action (Add), which
--                              -- some skins fill (SKIN_STYLES)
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

-- Colors outside the themes. The Forever skin must stay identical to
-- SND's preset (that's what turns on the game's dialog art), so it can't gain
-- any. DANGER reads on both skins' dark backgrounds; GOLD and WHITE are the
-- game's own text colors (NORMAL_FONT_COLOR, HIGHLIGHT_FONT_COLOR).
Kit.DANGER = { 0.96, 0.42, 0.36, 1 }
-- Destructive buttons' text over their red fill: lighter, so it stays at
-- 4.5:1 or more on the lighter see-through skins (Mist, Sea glass).
local DANGER_TEXT = { 1, 0.76, 0.72, 1 }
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
--   disabled            how it looks disabled: { fill = alpha, color =
--                       text, content = alpha, alpha = the whole button's,
--                       with a backdrop, frame = its fill and border's
--                       alpha, times theirs } (else the rest fill times
--                       DISABLED, content at DISABLED, a backdrop button
--                       at SND's disabled alpha)
--   shadow              false: no drop shadow under the text (the game
--                       font's black shadow smudges dark text on a fill)
--   backdrop            SND's control look, copied: 'game' (Forever's dark
--                       fill and tooltip border), 'edge' (that border alone)
--                       or 'thin' (Minimal's line around the surface color).
--                       The border lights up (hoverEdge, else accent) when
--                       pointed at; disabled fades the whole button, like SND.
-- Forever uses the game's own pieces, so they feel like WoW:
--   art                 an atlas per state, stretched with SLICE-wide edges kept
--   glow                an atlas added on hover
--   pressed content moves 1 down and right, like the game's buttons.
-- A Forever style whose art the client lacks uses its `fallback` style (or
-- the Minimal one).
local STYLES = {
    minimal = {
        -- SND's own Minimal button.
        default = { color = 'text', backdrop = 'thin' },
        outline = { color = 'text', fill = 'accent', rest = 0, hover = 0.12, pressed = 0.22, border = 'border' },
        secondary = { color = 'text', fill = 'text', rest = 0.08, hover = 0.14, pressed = 0.20 },
        -- Secondary's fill, but only when pointed at or pressed.
        ghost = { color = 'text', fill = 'text', rest = 0, hover = 0.14, pressed = 0.20, dim = 0.75 },
        destructive = { color = DANGER_TEXT, fill = Kit.DANGER, rest = 0.10, hover = 0.16, pressed = 0.22 },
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
-- Trail: buttons are text, as in the quest tracker, underlined when pointed
-- at; the icon buttons keep Minimal's soft fill.
STYLES.trail = {
    default = { color = 'accent', hoverColor = 'text', underline = true },
    outline = { color = 'accent', hoverColor = 'text', underline = true },
    secondary = { color = 'text', underline = true },
    ghost = STYLES.minimal.ghost,
    destructive = { color = Kit.DANGER, underline = true },
    link = { color = 'accent', hoverColor = 'text', underline = true },
}
-- Skins drawn like Minimal can change a variant's look (by theme id), and
-- give buttons made with `primary = true` a look of their own. In Wayfarer
-- and Sea glass the primary buttons (Add) are filled with the accent, their
-- text in the panel's dark green (theme colors must exist in every theme, so
-- it's RGBA here).
local function filled(text)
    return {
        color = text, fill = 'accent', rest = 0.88, hover = 1, pressed = 0.75, shadow = false,
        -- Disabled (Add with nothing typed): a faint fill and cream text, still
        -- readable, rather than the solid fill faded out.
        disabled = { fill = 0.16, color = 'accent', content = 1 },
    }
end
-- Disabled buttons stay readable (Add and Clear completed are disabled
-- much of the time): the text in a quieter color at (nearly) full strength,
-- while the box, border or fill around it fades. Per look and variant; a
-- style with its own `disabled` (the filled Add) keeps that.
local GREY_TEXT = { 0.75, 0.75, 0.75, 1 }      -- on the game's grey disabled button
local quiet = { color = 'muted', content = 0.85, alpha = 1, frame = 0.45 }
local DISABLED_STYLES = {
    forever = {
        default = { color = GREY_TEXT, content = 1, alpha = 1, frame = 0.45 },
        destructive = { color = GREY_TEXT, content = 1, alpha = 1, frame = 0.45 },
        secondary = quiet, outline = quiet, ghost = quiet, link = quiet,
    },
    minimal = {
        default = quiet, outline = quiet, ghost = quiet, link = quiet,
        secondary = { color = 'muted', content = 0.95, fill = 0.04 },
        destructive = { color = DANGER_TEXT, content = 0.85, fill = 0.04 },
    },
    trail = {
        default = { color = 'muted', content = 0.8 }, outline = { color = 'muted', content = 0.8 },
        secondary = { color = 'muted', content = 0.8 }, link = { color = 'muted', content = 0.8 },
        ghost = { color = 'muted', content = 0.8 },
        destructive = { color = Kit.DANGER, content = 0.85 },
    },
}
-- Sea glass is the lightest panel, so its disabled text needs a little more
-- strength to stay readable (by theme id; the least content alpha).
local DISABLED_CONTENT = { seaglass = 0.95 }
local SKIN_STYLES = {
    wayfarer = { primary = filled({ 0.063, 0.172, 0.161, 1 }) },
    seaglass = { primary = filled({ 0.07, 0.2, 0.18, 1 }) },
}
-- Looks to choose between for the primary button in every skin but Forever,
-- tried out from /wanderlist buttons until the next reload. The one that's
-- picked becomes the primary style above, and the rest goes.
local INK = { 0.05, 0.06, 0.07, 1 }
Kit.MAIN_LOOKS = {
    { id = 'now', label = 'As it is' },
    {
        id = 'solid', label = 'Solid',
        style = {
            color = INK, fill = 'accent', rest = 0.80, hover = 1, pressed = 0.66, shadow = false,
            disabled = { fill = 0.10, color = 'accent', content = 0.9 },
        },
    },
    {
        id = 'tint', label = 'Tint',
        style = {
            color = 'accent', hoverColor = 'text', fill = 'accent', rest = 0.18, hover = 0.32, pressed = 0.10, border = 'accent',
            disabled = { fill = 0.04, color = 'muted', content = 0.95, frame = 0.3 },
        },
    },
    {
        id = 'line', label = 'Line',
        style = {
            color = 'accent', hoverColor = 'text', underline = 'always',
            disabled = { color = 'muted', content = 0.95 },
        },
    },
}
local mainLook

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
    local theme = ns.THEMES and ns.THEMES[app:Get('theme')] or ns.SomethingNeedDoing.Themes.modern
    return theme.colors[color] or Kit.WHITE
end

-- Text wrapped in a theme role's color, for part of a font string's text.
function Kit.ColorText(text, role)
    local color = themeColor(role)
    local function byte(value) return math.floor(math.max(0, math.min(1, value)) * 255 + 0.5) end
    return string.format('|cff%02x%02x%02x%s|r', byte(color[1]), byte(color[2]), byte(color[3]), text)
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
    local off = now == 'disabled' and style.disabled
    if button.fill then
        button.fill:SetShown(style.fill ~= nil)
        button.fill:SetAlpha(off and off.fill or now == 'disabled' and (style.rest or 0) * DISABLED or style[now] or 0)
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
        local edge = themeColor((lit and now ~= 'disabled') and (style.hoverEdge or 'accent') or 'border')
        local frame = off and off.frame or 1
        button:SetBackdropBorderColor(edge[1], edge[2], edge[3], (edge[4] or 1) * frame)
        if style.backdrop == 'thin' then
            local surface = themeColor('surface')
            button:SetBackdropColor(surface[1], surface[2], surface[3], (surface[4] or 1) * frame)
        end
    end
    if button.underline then button.underline:SetShown(style.underline == 'always' or style.underline == true and lit) end
    if button.edges and style.border then
        local edge, frame = themeColor(style.border), off and off.frame or 1
        for _, texture in ipairs(button.edges) do
            texture:SetVertexColor(edge[1], edge[2], edge[3], (edge[4] or 1) * frame)
        end
    end

    local color = (off and off.color) or (lit and style.hoverColor) or style.color
    Kit.Paint(button.label, color)
    if button.label.SetShadowColor then
        button.label:SetShadowColor(0, 0, 0, (style.shadow == false and not off) and 0 or 1)
    end
    if button.icon then Kit.Paint(button.icon.texture, color) end
    if style.backdrop then
        -- Like SND's controls: the whole button fades when disabled.
        button:SetAlpha(now == 'disabled' and (off and off.alpha or SND_DISABLED) or 1)
        button.content:SetAlpha(off and off.content or 1)
    else
        button:SetAlpha(1)
        button.content:SetAlpha(off and off.content or now == 'disabled' and DISABLED or (now == 'rest' and style.dim) or 1)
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
    local theme = Kit.Look()
    local style = STYLES[theme][button.variant]
    if theme == 'forever' and style.art and not firstAtlas({ style.art.rest }) then
        local fallback = style.fallback
        if type(fallback) == 'string' then fallback = STYLES.forever[fallback] end
        if fallback then style = fallback else theme, style = 'minimal', STYLES.minimal[button.variant] end
    end
    local own = theme == 'minimal' and SKIN_STYLES[app:Get('theme')]
    if own and button.primary and own.primary then
        style = own.primary
    elseif own and own[button.variant] then
        style = own[button.variant]
    end
    if theme ~= 'forever' and button.primary and mainLook then style = mainLook end
    local quieter = DISABLED_STYLES[theme] and DISABLED_STYLES[theme][button.variant]
    local least = DISABLED_CONTENT[app:Get('theme')]
    if quieter and least and (quieter.content or 1) < least then
        quieter = setmetatable({ content = least }, { __index = quieter })
    end
    if quieter and not style.disabled then
        style = setmetatable({ disabled = quieter }, { __index = style })
    end
    button.theme, button.style = theme, style

    if style.fill then
        if not button.fill then
            button.fill = button:CreateTexture(nil, 'BACKGROUND')
            button.fill:SetColorTexture(1, 1, 1, 1)
            button.fill:SetAllPoints()
        end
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
    button.primary = spec.primary == true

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

-- id: one of Kit.MAIN_LOOKS.
function Kit.SetMainLook(id)
    for _, look in ipairs(Kit.MAIN_LOOKS) do
        if look.id == id then mainLook = look.style end
    end
    for button in pairs(buttons) do
        if button.primary then skin(button) end
    end
end

-- Skin changes restyle drawn buttons and restore tints; font changes refit
-- every button.
local switches = setmetatable({}, { __mode = 'k' })
local buttonScope = app:Scope('kit-buttons')
buttonScope:Watch(app:SelectAppearance(function(value) return value end), function()
    for texture in pairs(tinted) do texture:SetAlpha(tintAlpha(texture)) end
    for switch in pairs(switches) do Kit.PaintSwitchColors(switch) end
    for frame in pairs(Kit.dialogs) do Kit.PaintDialog(frame) end
    for input in pairs(Kit.inputs) do Kit.PaintInput(input) end
    -- SND has just repainted these flat in the new skin.
    for texture in pairs(fades) do Kit.PaintFade(texture) end
    for frame in pairs(Kit.solids) do Kit.PlaceSolid(frame) end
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

-- An on/off switch with a label, for a setting that sits among checkboxes
-- for other things (Keep location, among the task checkboxes). WoW has no
-- switch art, so it's drawn from a pill (Media/Pill) and a disc
-- (Media/Circle) in the skin's colors, like the inputs: off, a dark track
-- with a border and a dim knob on the left; on, a gold track with a dark knob
-- on the right. Every part is opaque so overlaps don't show, even in a
-- see-through skin: a color with alpha is drawn as it looks over the skin's
-- surface. It works like a checkbox: SetChecked, GetChecked, a click flips
-- it, FitLabel after fonts change.
local PILL = 'Interface\\AddOns\\Wanderlist\\Media\\Pill'
local CIRCLE = 'Interface\\AddOns\\Wanderlist\\Media\\Circle'
local SWITCH_W, SWITCH_H, KNOB_INSET = 32, 16, 2

-- A theme color made opaque: as it looks over the surface.
local function opaque(role)
    local color, surface = themeColor(role), themeColor('surface')
    local a = role == 'surface' and 1 or (color[4] or 1)
    return {
        color[1] * a + surface[1] * (1 - a),
        color[2] * a + surface[2] * (1 - a),
        color[3] * a + surface[3] * (1 - a),
        1,
    }
end

function Kit.PaintSwitchColors(switch)
    for texture, role in pairs(switch.roles) do texture:SetVertexColor(unpack(opaque(role))) end
end

local function paintSwitch(switch)
    local on = switch:GetChecked() and true or false
    for _, part in ipairs(switch.onParts) do part:SetShown(on) end
    for _, part in ipairs(switch.offParts) do part:SetShown(not on) end
end

function Kit.Switch(parent, label, onClick)
    local switch = CreateFrame('CheckButton', nil, parent)
    switch.isCheckbox = true
    switch:SetSize(SWITCH_W, SWITCH_H)
    -- texture -> theme role, painted opaque (Kit.PaintSwitchColors).
    switch.roles = {}
    local function part(file, layer, sublevel, role, inset)
        local texture = switch:CreateTexture(nil, layer, nil, sublevel)
        texture:SetTexture(file)
        texture:SetPoint('TOPLEFT', inset, -inset)
        texture:SetPoint('BOTTOMRIGHT', -inset, inset)
        switch.roles[texture] = role
        return texture
    end
    local function knob(role, point, x)
        local texture = switch:CreateTexture(nil, 'ARTWORK')
        texture:SetTexture(CIRCLE)
        texture:SetSize(SWITCH_H - KNOB_INSET * 2, SWITCH_H - KNOB_INSET * 2)
        texture:SetPoint(point, x, 0)
        switch.roles[texture] = role
        return texture
    end
    switch.knobOn = knob('surface', 'RIGHT', -KNOB_INSET)
    switch.knobOff = knob('muted', 'LEFT', KNOB_INSET)
    switch.onParts = { part(PILL, 'BACKGROUND', 1, 'accent', 0), switch.knobOn }
    switch.offParts = {
        part(PILL, 'BACKGROUND', 1, 'border', 0),
        part(PILL, 'BACKGROUND', 2, 'surface', 1),
        switch.knobOff,
    }
    -- A soft light on hover, like the game's buttons.
    local glow = switch:CreateTexture(nil, 'HIGHLIGHT')
    glow:SetTexture(PILL)
    glow:SetAllPoints()
    glow:SetVertexColor(1, 1, 1, 0.12)

    local setChecked = switch.SetChecked
    function switch:SetChecked(value)
        setChecked(self, value)
        paintSwitch(self)
    end
    switch:SetScript('OnClick', function(self, ...)
        paintSwitch(self)
        if onClick then onClick(self, ...) end
    end)

    switch.label = Kit.Text(switch, 'control', 'text')
    switch.label:SetPoint('LEFT', switch, 'RIGHT', 6, 0)
    switch.label:SetJustifyV('MIDDLE')
    switch.label:SetWordWrap(false)
    switch.label:SetText(label)
    function switch:FitLabel()
        self:SetHitRectInsets(0, -(6 + self.label:GetStringWidth()), 0, 0)
    end
    switch:FitLabel()
    switch:SetChecked(false)
    Kit.PaintSwitchColors(switch)
    switches[switch] = true
    return switch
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

-- In Trail an input is an underline: SND's box is cleared after each of its
-- repaints (on hover too), and a line drawn under the text.
Kit.inputs = setmetatable({}, { __mode = 'k' })
function Kit.PaintInput(input)
    local trail = Kit.Look() == 'trail'
    input.underline:SetShown(trail)
    if not trail then return end
    input:SetBackdropColor(0, 0, 0, 0)
    input:SetBackdropBorderColor(0, 0, 0, 0)
    local hovered = input:IsMouseOver() or input:HasFocus()
    input.underline:SetVertexColor(unpack(themeColor(hovered and 'accent' or 'border')))
end

function Kit.Input(parent, id, maxLetters)
    local input = control(parent, id, 'input')
    input.underline = input:CreateTexture(nil, 'BORDER')
    input.underline:SetColorTexture(1, 1, 1, 1)
    input.underline:SetHeight(1)
    input.underline:SetPoint('BOTTOMLEFT', 0, 1)
    input.underline:SetPoint('BOTTOMRIGHT', 0, 1)
    -- After SND's own hooks, so this runs after its repaint.
    for _, event in ipairs({ 'OnEnter', 'OnLeave', 'OnShow', 'OnEnable', 'OnDisable', 'OnEditFocusGained', 'OnEditFocusLost' }) do
        input:HookScript(event, Kit.PaintInput)
    end
    Kit.inputs[input] = true
    Kit.PaintInput(input)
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

function Kit.CtrlDown()
    return IsControlKeyDown ~= nil and IsControlKeyDown() == true
end

-- Converts between a frame's center and an offset (in UIParent units) from the
-- screen center, so saved positions survive scale changes.
function Kit.Place(frame, x, y)
    local ratio = UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
    frame:ClearAllPoints()
    frame:SetPoint('CENTER', UIParent, 'CENTER', x * ratio, y * ratio)
end

-- Saves the window's center, and its size if it's resizable, in one write:
-- a size saved on its own would put the window back on its old center first.
function Kit.SavePosition(frame)
    local cx, cy = frame:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if not (cx and cy and ux and uy) then return end
    local ratio = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local function round(value) return math.floor(value + 0.5) end
    local values = { [frame.xKey] = round(cx * ratio - ux), [frame.yKey] = round(cy * ratio - uy) }
    if frame.movedKey then values[frame.movedKey] = true end
    if frame.widthKey then
        local width, height = frame:GetWidth(), frame:GetHeight()
        if width and height then
            values[frame.widthKey], values[frame.heightKey] = round(width), round(height)
        end
    end
    Kit.Check(app:SetMany(values))
end

-- A solid layer under a window's background. The game's dialog background
-- (Forever) is see-through, which is fine for a window over the world but
-- not for one that opens over another window, like the location suggestions
-- over the list. It sits inside the border: SND's backdrop insets per skin.
local SOLID_INSET = { forever = 11, minimal = 3 }
Kit.solids = setmetatable({}, { __mode = "k" })
function Kit.PlaceSolid(frame)
    local inset = SOLID_INSET[app:Get('theme') == 'forever' and 'forever' or 'minimal']
    frame.solid:ClearAllPoints()
    frame.solid:SetPoint('TOPLEFT', inset, -inset)
    frame.solid:SetPoint('BOTTOMRIGHT', -inset, inset)
end
function Kit.Solid(frame)
    -- Sublevel -8: under the backdrop's own background (BACKGROUND, 0).
    frame.solid = frame:CreateTexture(nil, 'BACKGROUND', nil, -8)
    frame.solid:SetColorTexture(0, 0, 0, 1)
    Kit.solids[frame] = true
    Kit.PlaceSolid(frame)
end

-- Whether Escape closes the frame named `name` (the game closes the frames
-- listed in UISpecialFrames).
function Kit.SetEscapeCloses(name, closes)
    if not UISpecialFrames then return end
    for index = #UISpecialFrames, 1, -1 do
        if UISpecialFrames[index] == name then table.remove(UISpecialFrames, index) end
    end
    if closes then table.insert(UISpecialFrames, name) end
end

local windowScope = app:Scope('kit-windows')

-- A movable, skinned window that closes with Escape (or only while the
-- boolean setting `escape` is on).
-- placement: { x = settingKey, y = settingKey, moved = settingKey?, default = { fx, fy }?,
--              width = settingKey?, height = settingKey?, min = { w, h }?, max = { w, h }?,
--              escape = settingKey? }
--   x/y hold the saved center. If `moved` is given, the window opens with its
--   center at `default` (fractions of the screen) until the player drags it.
--   With width/height the window gets a resize grip in its bottom-right
--   corner (double-click it, or call Kit.ResetSize, for the default size).
-- A window's look: SND's dialog style, and in Trail no panel or border but a
-- soft shade behind the text (Media/Shade): darkest on the left, gone by the
-- right edge, feathered at the top, bottom and left, which reach a little
-- past the window so the text sits on the dark part.
Kit.dialogs = setmetatable({}, { __mode = 'k' })
local SHADE = 'Interface\\AddOns\\Wanderlist\\Media\\Shade'
-- It reaches past the window (further on the left, where it fades in over a
-- longer way) so its soft edges fall mostly outside, not under the text.
local SHADE_ALPHA, SHADE_SPILL, SHADE_LEFT = 0.75, 44, 72
local GRAIN = 'Interface\\AddOns\\Wanderlist\\Media\\Grain'
local GLINT = 'Interface\\AddOns\\Wanderlist\\Media\\Glint'
-- The frosted skins' drawn frost (ns.FROST), inside the window's 1-pixel
-- border: a fine tiled grain, a sheen (down from the top, or a diagonal glint
-- from the top-left corner, Media/Glint) and lit or shaded inner edges.
local EDGES = { 'top', 'left', 'bottom', 'right' }
local function paintFrost(frame)
    local spec = ns.FROST and ns.FROST[app:Get('theme')]
    local layers = frame.frost
    layers.grain:SetShown(spec ~= nil)
    layers.sheen:SetShown(spec ~= nil and spec.sheen ~= nil)
    for _, side in ipairs(EDGES) do
        local alpha = spec and spec.edges and spec.edges[side]
        local texture = layers[side]
        texture:SetShown(alpha ~= nil)
        if alpha then
            -- Positive: lit (edgeColor); negative: shaded (black).
            local color = alpha > 0 and (spec.edgeColor or Kit.WHITE) or { 0, 0, 0 }
            texture:SetVertexColor(color[1], color[2], color[3], math.abs(alpha))
        end
    end
    if not spec then return end
    layers.grain:SetVertexColor(1, 1, 1, spec.grain)
    local sheen = spec.sheen
    if not sheen then return end
    local color = sheen.color or Kit.WHITE
    local r, g, b = color[1], color[2], color[3]
    local texture = layers.sheen
    texture:ClearAllPoints()
    texture:SetPoint('TOPLEFT', 1, -1)
    if sheen.diagonal then
        texture:SetTexture(GLINT)
        texture:SetPoint('BOTTOMRIGHT', -1, 1)
        texture:SetVertexColor(r, g, b, sheen.alpha)
    else
        texture:SetColorTexture(1, 1, 1, 1)
        texture:SetPoint('TOPRIGHT', -1, -1)
        texture:SetHeight(math.max(1, (frame:GetHeight() or 0) * sheen.depth))
        if texture.SetGradient and CreateColor then
            texture:SetGradient('VERTICAL', CreateColor(r, g, b, 0), CreateColor(r, g, b, sheen.alpha))
        else
            texture:SetVertexColor(r, g, b, sheen.alpha / 2)
        end
    end
end

local function makeFrost(frame)
    local grain = frame:CreateTexture(nil, 'BACKGROUND', nil, 1)
    grain:SetTexture(GRAIN, 'REPEAT', 'REPEAT')
    if grain.SetHorizTile then grain:SetHorizTile(true) end
    if grain.SetVertTile then grain:SetVertTile(true) end
    grain:SetPoint('TOPLEFT', 1, -1)
    grain:SetPoint('BOTTOMRIGHT', -1, 1)
    local sheen = frame:CreateTexture(nil, 'BACKGROUND', nil, 2)
    frame.frost = { grain = grain, sheen = sheen }
    local function edge(side, a, b, horizontal)
        local texture = frame:CreateTexture(nil, 'BORDER', nil, 1)
        texture:SetColorTexture(1, 1, 1, 1)
        texture:SetPoint(a[1], a[2], a[3])
        texture:SetPoint(b[1], b[2], b[3])
        if horizontal then texture:SetHeight(1) else texture:SetWidth(1) end
        frame.frost[side] = texture
    end
    edge('top', { 'TOPLEFT', 1, -1 }, { 'TOPRIGHT', -1, -1 }, true)
    edge('bottom', { 'BOTTOMLEFT', 1, 1 }, { 'BOTTOMRIGHT', -1, 1 }, true)
    edge('left', { 'TOPLEFT', 1, -2 }, { 'BOTTOMLEFT', 1, 2 }, false)
    edge('right', { 'TOPRIGHT', -1, -2 }, { 'BOTTOMRIGHT', -1, 2 }, false)
end

function Kit.PaintDialog(frame)
    paintFrost(frame)
    local trail = Kit.Look() == 'trail'
    frame.shade:SetShown(trail)
    if not trail then return end
    frame:SetBackdropColor(0, 0, 0, 0)
    frame:SetBackdropBorderColor(0, 0, 0, 0)
end
function Kit.Dialog(frame)
    Kit.Check(app.ui:Style(frame, 'dialog'))
    local shade = frame:CreateTexture(nil, 'BACKGROUND', nil, -7)
    shade:SetTexture(SHADE)
    shade:SetVertexColor(0, 0, 0, SHADE_ALPHA)
    shade:SetPoint('TOPLEFT', -SHADE_LEFT, SHADE_SPILL)
    shade:SetPoint('BOTTOMRIGHT', 0, -SHADE_SPILL)
    frame.shade = shade
    makeFrost(frame)
    -- The sheen's depth follows the window's height.
    frame:HookScript('OnSizeChanged', Kit.PaintDialog)
    Kit.dialogs[frame] = true
    Kit.PaintDialog(frame)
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
    if placement.escape then
        local key = placement.escape
        windowScope:Watch(app:SelectSettings(function(values) return values[key] end), function(closes)
            Kit.SetEscapeCloses(name, closes == true)
        end)
    else
        Kit.SetEscapeCloses(name, true)
    end

    frame.xKey, frame.yKey = xKey, yKey
    frame.movedKey, frame.defaultCenter = placement.moved, placement.default
    frame.close = Kit.CloseButton(frame)
    if placement.width and placement.height then
        frame.widthKey, frame.heightKey = placement.width, placement.height
        frame.defaultSize = { width, height }
        Kit.ResizeGrip(frame, placement.min or { width, height }, placement.max or { width, height })
    end
    return frame
end

-- Resizing ------------------------------------------------------------------
-- The game's own size grabber (as on chat windows), so it reads as one in
-- every skin, like the minimap button.
local GRIP = 'Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-'
local GRIP_SIZE = 16

-- Back to the size the window was made with (its settings' defaults too).
function Kit.ResetSize(frame)
    local size = frame.defaultSize
    Kit.Check(app:SetMany({ [frame.widthKey] = size[1], [frame.heightKey] = size[2] }))
end

function Kit.ResizeGrip(frame, min, max)
    frame:SetResizable(true)
    if frame.SetResizeBounds then
        frame:SetResizeBounds(min[1], min[2], max[1], max[2])
    elseif frame.SetMinResize then
        frame:SetMinResize(min[1], min[2])
        frame:SetMaxResize(max[1], max[2])
    end
    local grip = CreateFrame('Button', nil, frame)
    grip:SetSize(GRIP_SIZE, GRIP_SIZE)
    grip:SetPoint('BOTTOMRIGHT', -3, 3)
    grip:SetFrameLevel(frame:GetFrameLevel() + 10)
    grip:SetNormalTexture(GRIP .. 'Up')
    grip:SetPushedTexture(GRIP .. 'Down')
    grip:SetHighlightTexture(GRIP .. 'Highlight')
    grip:SetScript('OnMouseDown', function(_, mouse)
        if mouse ~= 'LeftButton' then return end
        frame.sizing = true
        frame:StartSizing('BOTTOMRIGHT')
    end)
    grip:SetScript('OnMouseUp', function()
        if not frame.sizing then return end
        frame.sizing = false
        frame:StopMovingOrSizing()
        -- Sizing anchors the frame by its corner; save its new center with
        -- the size.
        Kit.SavePosition(frame)
    end)
    grip:SetScript('OnDoubleClick', function() Kit.ResetSize(frame) end)
    grip:HookScript('OnHide', function() if frame.sizing then grip:GetScript('OnMouseUp')(grip) end end)
    Kit.Tooltip(grip, 'Resize', 'Drag to resize. Double-click for the default size.')
    frame.grip = grip
    return grip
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
    if frame.widthKey and not frame.sizing then
        frame:SetSize(values[frame.widthKey], values[frame.heightKey])
    end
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
        if frame.widthKey then
            selected[frame.widthKey], selected[frame.heightKey] = values[frame.widthKey], values[frame.heightKey]
        end
        return selected
    end)
end

-- Vertical scroll area with an SND-styled scrollbar.
-- The edge fade: an item's top within FADE of the bottom edge (or its bottom
-- within FADE of the top edge) fades, down to FADE_MIN. The listScrollFade
-- setting turns it off.
local FADE, FADE_MIN = 80, 0.15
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
    local scroller
    bar:SetScript('OnValueChanged', function(_, value)
        scroll:SetVerticalScroll(value)
        scroller:Fade()
    end)

    scroll:EnableMouseWheel(true)
    scroll:SetScript('OnMouseWheel', function(_, delta)
        local low, high = bar:GetMinMaxValues()
        bar:SetValue(math.max(low, math.min(high, bar:GetValue() - delta * 40)))
    end)

    scroller = { scroll = scroll, content = content, bar = bar, items = {}, contentHeight = 0 }
    function scroller:Width()
        return math.max(1, scroll:GetWidth())
    end
    function scroller:ViewHeight()
        return self.viewHeight or scroll:GetHeight() or 0
    end
    -- width and view: the content width and visible height, when the caller
    -- knows them (the scroll frame's own size can lag a re-anchor or resize
    -- until the next layout pass).
    function scroller:SetContentHeight(height, width, view)
        content:SetWidth(width or self:Width())
        content:SetHeight(math.max(1, height))
        self.contentHeight = height
        self.viewHeight = view
        local maximum = math.max(0, height - self:ViewHeight())
        bar:SetMinMaxValues(0, maximum)
        bar:SetShown(maximum > 0)
        if bar:GetValue() > maximum then bar:SetValue(maximum) end
        scroll:SetVerticalScroll(bar:GetValue())
        self:Fade()
    end
    -- Scrolls so that y (from the content's top) is at the top, as far as it goes.
    function scroller:ScrollTo(y)
        local low, high = bar:GetMinMaxValues()
        bar:SetValue(math.max(low, math.min(high, y)))
        scroll:SetVerticalScroll(bar:GetValue())
        self:Fade()
    end
    -- What's in the content, for the edge fade: { frame, y (from the top),
    -- height, alpha (the item's own, e.g. a finished task's) }. Set before
    -- SetContentHeight.
    function scroller:SetItems(items)
        self.items = items
    end
    -- Like the game's scrolling panes: items fade out toward an edge with
    -- more content past it, so it's clear there's more to scroll to.
    function scroller:Fade()
        local offset = scroll:GetVerticalScroll() or 0
        local view = self:ViewHeight()
        local fade = app:Get('listScrollFade') and FADE or 0
        local moreAbove = fade > 0 and offset > 0.5
        local moreBelow = fade > 0 and offset + view < self.contentHeight - 0.5
        for _, item in ipairs(self.items) do
            local top = item.y - offset
            local alpha = 1
            if moreBelow then alpha = math.min(alpha, (view - top) / fade) end
            if moreAbove then alpha = math.min(alpha, (top + item.height) / fade) end
            alpha = math.max(FADE_MIN, math.min(1, alpha))
            item.frame:SetAlpha((item.alpha or 1) * alpha)
        end
    end
    return scroller
end

-- In Forever a menu gets an opaque fill, like SND's StyleMenu gives it.
-- StyleMenu (SND 0.6.2) stretches that fill over the whole menu frame, but the
-- frame also holds the border's drop shadow, so the fill spills past the
-- border, most at the bottom. Ours sits inside the border, clear of its
-- cut corners. The insets were measured from an in-game screenshot; the
-- border art is nine-sliced, so they hold for any menu size. (StyleMenu's
-- other Forever touch, a gold check on radio rows, has no use here: these
-- menus have no radios.)
Kit.MENU_FILL_INSET = { left = 7, top = 6, right = 1, bottom = 12 }

-- Opens a styled context menu. build(root) adds rows with MenuUtil's API.
function Kit.Menu(owner, build)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        build(root)
        if app:Get('theme') ~= 'forever' then
            -- No game artwork: StyleMenu keeps the native menu (and any styling
            -- SND adds for flat themes later).
            Kit.Check(app.ui:StyleMenu(root))
            return
        end
        local surface, inset = themeColor('surface'), Kit.MENU_FILL_INSET
        root:AddMenuAcquiredCallback(function(menu)
            -- The menu releases the texture with the popup; the border and
            -- the rows draw above BACKGROUND.
            local fill = menu:AttachTexture()
            fill:SetDrawLayer('BACKGROUND')
            fill:SetColorTexture(surface[1], surface[2], surface[3], 1)
            fill:ClearAllPoints()
            fill:SetPoint('TOPLEFT', inset.left, -inset.top)
            fill:SetPoint('BOTTOMRIGHT', -inset.right, inset.bottom)
        end)
    end)
end
