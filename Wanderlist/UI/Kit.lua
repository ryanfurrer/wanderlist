-- Shared building blocks for Wanderlist windows. Everything is registered with SND
-- (ui:Style, fonts:Apply, ui:Color) so both skins and font settings apply.
local _, ns = ...
local app, Native = ns.app, ns.Native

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
local function tintAlpha(texture)
    local role, theme = tintRoles[texture], ns.THEMES and ns.THEMES[app:Get('theme')]
    local color = role and theme and theme.colors[role]
    return (tinted[texture] or 1) * (color and color[4] or 1)
end
Kit.TintAlpha = tintAlpha
function Kit.SetTint(texture, alpha)
    tinted[texture] = alpha
    texture:SetAlpha(tintAlpha(texture))
end
function Kit.Tint(texture, role, alpha)
    texture:SetColorTexture(1, 1, 1, 1)
    Kit.Check(app.ui:Color(texture, role))
    tintRoles[texture] = role
    Kit.SetTint(texture, alpha)
end

-- How the skin draws Kit's pieces: 'forever' (the game's art) or 'minimal'
-- (flat; every other skin, each in its own colors).
function Kit.Look()
    return app:Get('theme') == 'forever' and 'forever' or 'minimal'
end

-- Whether windows wear the game's own panel frame.
function Kit.Framed()
    return Kit.Look() == 'forever' and Native.HasFrame()
end

-- Whether sections are named on the game's plates and stripes.
function Kit.Plated()
    return Kit.Look() == 'forever' and Native.HasHeadings()
end

-- Whether progress bars are the game's, with the count inside.
function Kit.StatBars()
    return Kit.Look() == 'forever' and Native.HasStatBar()
end

-- The text size everything's own sizes are for.
local TEXT_SIZE = 13
-- A width for the usual text size, wider for larger text, up to `most`.
function Kit.WidthForText(usual, most)
    return math.min(most, math.floor(usual * math.max(1, app:Get('fontSize') / TEXT_SIZE) + 0.5))
end
-- A height for the usual text size, taller by what one line of larger text adds.
local LINE_HEIGHT = 1.2
function Kit.HeightForLine(usual)
    return usual + math.ceil(math.max(0, app:Get('fontSize') - TEXT_SIZE) * LINE_HEIGHT)
end

-- Which of several arrangements a pane has room for. room: how wide it is, with
-- the scrollbar's place left out whether or not it shows, so what's chosen can't
-- change the room. steps: { { name, from }, ... }, widest first, `from` counted in
-- text sizes; the last has none. was: the one in use, which stays until the room
-- is STAY under its `from`, so dragging across a step doesn't flicker.
local STAY = 1
function Kit.Arrangement(room, steps, was)
    local sizes, kept = room / app:Get('fontSize'), false
    for _, step in ipairs(steps) do
        kept = kept or step[1] == was
        if not step[2] or sizes >= step[2] - (kept and STAY or 0) then return step[1] end
    end
end

-- How tall a heading is, with room for the text size. kind: 'plate' or 'stripe'.
function Kit.HeadingHeight(kind)
    local size = app:Get('fontSize')
    if kind == 'plate' then return math.max(Native.PLATE, size + 14) end
    return math.max(26, size + 12)
end

-- What's on a plate sits a unit above its middle, and the middle of an arrow this
-- far in, clear of the plate's end.
Kit.PLATE_RAISE = 1
function Kit.PlateArrow(height) return 8 + 11 * height / Native.PLATE end

-- A plate with a name in the middle. plate:Fit(width) sizes it.
local PLATE_NAME_PAD = 16
function Kit.Plate(parent, text)
    local plate = CreateFrame('Frame', nil, parent)
    plate.name = Kit.Text(plate, 'body', 'heading')
    plate.name:SetJustifyH('CENTER')
    plate.name:SetJustifyV('MIDDLE')
    plate.name:SetWordWrap(false)
    plate.name:SetPoint('LEFT', PLATE_NAME_PAD, Kit.PLATE_RAISE)
    plate.name:SetPoint('RIGHT', -PLATE_NAME_PAD, Kit.PLATE_RAISE)
    plate.name:SetText(text or '')
    function plate:Fit(width)
        local height = Kit.HeadingHeight('plate')
        self:SetSize(width, height)
        Native.SetHeading(self, 'plate', height)
    end
    return plate
end

-- The light on something that's pointed at or chosen, as big as its parent. In
-- Forever it's the game's art, which fades out at its ends; the other skins
-- have a flat tint.
-- kind (Native.LIGHTS): 'row'      a row that's pointed at
--                       'item'     one in a list to choose from
--                       'chosen'   the chosen one in such a list
--                       'picked'   a row that's open or selected
-- light:Set(alpha): its alpha in the flat skins, 0 for off.
local WARM = 0.17
local lights = setmetatable({}, { __mode = 'k' })
local function paintLight(light)
    local art = Kit.Look() == 'forever' and Native.HasLight(light.shape)
    if light.art ~= art then
        light.art = art
        if art then
            tinted[light] = nil
            Native.SetLight(light, light.shape)
        else
            light:SetTexCoord(0, 1, 0, 1)
            light:SetBlendMode('BLEND')
            Kit.Tint(light, light.role, 0)
        end
    end
    if art then
        light:SetVertexColor(1, 1, 1, 1)
        light:SetAlpha(light.on > 0 and 1 or 0)
    else
        local warm = light.role == 'hover' and light.on > 0 and Kit.Look() == 'forever'
        Kit.SetTint(light, warm and WARM or light.on)
    end
end
function Kit.Light(parent, kind, sublevel)
    local light = parent:CreateTexture(nil, 'BACKGROUND', nil, sublevel or 1)
    light.shape, light.role, light.on = kind, (kind == 'row' or kind == 'item') and 'hover' or 'accent', 0
    light:SetAllPoints()
    function light:Set(alpha)
        if self.on == alpha then return end
        self.on = alpha
        paintLight(self)
    end
    lights[light] = true
    paintLight(light)
    return light
end

-- Gives text its font: a role of SND's, with { size, flags } to change them.
-- Settings once came up with all its text at one size. The cause isn't proven, but
-- when the client refuses a font, SND gives every text the game's own font object
-- from then on. So each text is checked: one that lost its size gets it back at
-- once, and SND is asked to start over a little later.
local ROLE_SIZES = { heading = 16, emphasis = 14, control = 13 }
local RETRY_AFTER = { 0, 2, 15 }
local asked = setmetatable({}, { __mode = 'k' })
local retries, retrying = 0, false
local fontScope = app:Scope('kit-fonts')

local function keepsSize(object, size)
    local read, _, height = pcall(object.GetFont, object)
    return read and type(height) == 'number' and math.abs(height - size) < 0.5
end

local function startOver()
    if retrying or retries == #RETRY_AFTER then return end
    retries, retrying = retries + 1, true
    fontScope:After(RETRY_AFTER[retries], 'fonts', function()
        retrying = false
        app.fonts:Refresh()
        ns.options.RenderSoon()
    end)
end

local function checkFont(object)
    local role, options = unpack(asked[object])
    local size = options.size or ROLE_SIZES[role] or app:Get('fontSize')
    if keepsSize(object, size) then return end
    local _, got = object:GetFont()
    local family = GameFontNormal:GetFont()
    pcall(object.SetFont, object, family, size, options.flags or role == 'emphasis' and 'OUTLINE' or '')
    local fixed = keepsSize(object, size)
    if not retrying or not fixed then
        app.log:Warn('A text lost its font size', { role = role, asked = size, got = got, family = tostring(family), fixed = fixed })
    end
    startOver()
end

function Kit.Font(object, role, options)
    Kit.Check(app.fonts:Apply(object, role, options))
    asked[object] = { role, options or {} }
    if app:IsReady() then checkFont(object) end
end

function Kit.Text(parent, role, color)
    local text = parent:CreateFontString(nil, 'OVERLAY', 'GameFontHighlight')
    Kit.Font(text, role or 'body')
    Kit.Paint(text, color)
    text:SetJustifyH('LEFT')
    text:SetJustifyV('TOP')
    return text
end

-- Whether a line of text is wider than its place, so its end isn't shown.
function Kit.CutOff(text)
    local width = text:GetWidth() or 0
    return width > 0 and text:GetUnboundedStringWidth() > width + 0.5
end

-- A checkbox (or icon) beside wrapping text, lined up with the text's first
-- line: returns how far down from the row's top the text and the box go.
-- The middle of a line's letters is half the font size below the line's top
-- (measured in a screenshot: 0.51). Not rounded: a whole unit off shows.
Kit.LETTER_MIDDLE = 0.5
function Kit.FirstLineOffsets(text, boxHeight)
    local _, size = text:GetFont()
    size = tonumber(size) or 12
    local letters = size * Kit.LETTER_MIDDLE
    local middle = math.max(letters, boxHeight / 2 + 1)
    return middle - letters, math.floor(middle - boxHeight / 2 + 0.5)
end

function Kit.Control(parent, id, kind)
    local ok, frame = app.ui:Control(parent, id, kind)
    if not ok then error('Wanderlist: could not create ' .. kind .. ': ' .. tostring(frame.message), 2) end
    return frame
end

---------------------------------------------------------------- motion
-- Runs step(progress) every frame for `seconds`, with progress easing out from
-- just over 0 to exactly 1. Starting another with the same key replaces it. With
-- the animations setting off it goes straight to 1.
local tweens, driver = {}, nil
local function advance(_, elapsed)
    local running = {}
    for key, tween in pairs(tweens) do running[#running + 1] = { key, tween } end
    for _, entry in ipairs(running) do
        local key, tween = entry[1], entry[2]
        if tweens[key] == tween then
            tween.spent = tween.spent + elapsed
            local part = math.min(1, tween.spent / tween.seconds)
            if part == 1 then tweens[key] = nil end
            tween.step(1 - (1 - part) ^ 3)
        end
    end
    if not next(tweens) then driver:SetScript('OnUpdate', nil) end
end
function Kit.Tween(key, seconds, step)
    tweens[key] = nil
    if not app:Get('animations') then return step(1) end
    driver = driver or CreateFrame('Frame')
    tweens[key] = { seconds = seconds, spent = 0, step = step }
    step(0)
    driver:SetScript('OnUpdate', advance)
end
-- Leaves things where they are.
function Kit.StopTween(key)
    local running = tweens[key] ~= nil
    tweens[key] = nil
    return running
end
-- Puts things where they were going.
function Kit.FinishTween(key)
    local tween = tweens[key]
    tweens[key] = nil
    if tween then tween.step(1) end
end

---------------------------------------------------------------- icons
-- Line icons from the client's own UI art (the "uitools" set, plus older
-- look-alikes), desaturated and tinted to a theme color so they suit both
-- skins. Each entry lists atlases to try in order, or names one of our own
-- files; a client with none of the atlases shows the button's text instead.
Kit.ICONS = {
    settings = { 'uitools-icon-settings', 'questlog-icon-setting', 'gm-icon-settings' },
    quests = { 'questnormal' },
    close = { 'uitools-icon-close' },
    search = { 'common-search-magnifyingglass' },
    plus = { 'uitools-icon-plus' },
    met = { 'checkmark-minimal', 'common-icon-checkmark' },
    expanded = { 'uitools-icon-chevron-down' },
    collapsed = { 'uitools-icon-chevron-right' },
    less = { 'uitools-icon-chevron-left' },
    -- Ours (tools/make-tab-icons.py): the client has no such set.
    here = { file = 'Interface\\AddOns\\Wanderlist\\Media\\TabHere' },
    list = { file = 'Interface\\AddOns\\Wanderlist\\Media\\TabList' },
    shopping = { file = 'Interface\\AddOns\\Wanderlist\\Media\\TabShopping' },
    farming = { file = 'Interface\\AddOns\\Wanderlist\\Media\\TabFarming' },
    repeating = { file = 'Interface\\AddOns\\Wanderlist\\Media\\TabRepeating' },
    questing = { file = 'Interface\\AddOns\\Wanderlist\\Media\\TabQuests' },
    look = { file = 'Interface\\AddOns\\Wanderlist\\Media\\TabLook' },
    adding = { file = 'Interface\\AddOns\\Wanderlist\\Media\\TabAdd' },
    arrival = { file = 'Interface\\AddOns\\Wanderlist\\Media\\TabPopup' },
    maps = { file = 'Interface\\AddOns\\Wanderlist\\Media\\TabMaps' },
    profiles = { file = 'Interface\\AddOns\\Wanderlist\\Media\\TabProfiles' },
}

-- The icon for a kind of task (Core/Views.lua). `quests` is the quest log's own
-- mark, for a task's row.
function Kit.KindIcon(kind)
    return Kit.ICONS[kind == 'all' and 'list' or kind == 'quests' and 'questing' or kind]
end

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
        if names and names.file then
            self.texture:SetTexture(names.file)
            atlas = names.file
        end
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
--                           In Forever, the game's small dark button.
--            'ghost'        Nothing until you point at it, then secondary's
--                           fill without its border (in Forever, it just
--                           gets brighter). For small, frequent
--                           actions that shouldn't compete with the content.
--            'destructive'  For deleting. In Forever, the same red button; in
--                           Minimal, red.
--            'link'         Clickable text. In Forever, secondary's button.
--   In the Forever skin each is built from the game's own pieces (see
--   STYLES below), so they feel like WoW; Minimal keeps them flat.
--            'tab'          On the outside of a window, so it has the window's
--                           fill and a border. Kit.SelectButton lights one up.
--   size     'xs' 18, 'sm' 20, 'default' 24, 'lg' 28 tall;
--            'icon-xs', 'icon-sm', 'icon', 'icon-lg', 'icon-xl': square, icon only.
--
-- Kit.Button(parent, {
--     label = 'Add',           -- text; for icon sizes, shown only if the art is missing
--     icon = Kit.ICONS.plus,   -- optional; with a label it sits before the text
--     variant = 'ghost', size = 'icon-sm',
--     width = 64,              -- optional; otherwise it fits the content
--     primary = true,          -- optional; the window's main action (Add), which
--                              -- every skin but Forever fills (PRIMARY)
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
    ['icon-xl'] = { height = 36, pad = 8, icon = 20, square = true },
}
Kit.BUTTON_SIZES = { 'xs', 'sm', 'default', 'lg', 'icon-xs', 'icon-sm', 'icon', 'icon-lg', 'icon-xl' }

-- Colors outside the themes. DANGER reads on both skins' dark backgrounds; GOLD and WHITE are the
-- game's own text colors (NORMAL_FONT_COLOR, HIGHLIGHT_FONT_COLOR).
Kit.DANGER = { 0.96, 0.42, 0.36, 1 }
-- Destructive buttons' text over their red fill: lighter, so it stays at
-- 4.5:1 or more on the lighter see-through skins (Mist, Sea glass).
local DANGER_TEXT = { 1, 0.76, 0.72, 1 }
Kit.GOLD = { 1, 0.82, 0, 1 }
Kit.WHITE = { 1, 1, 1, 1 }
-- The fill of SND's Forever controls (UI.lua), for a client without the game's
-- own button art.
local GAME_FILL = { 0.13, 0.105, 0.075, 0.98 }
local TAB_FILL = { 0.10, 0.065, 0.045, 1 }
-- The game's red button, drawn in three pieces (Native.RedButton).
local RED = '128-RedButton-Left'
local RED_GLOW = '128-RedButton-Highlight'
-- The game's small dark button.
local DARK_ART = {
    rest = 'common-button-tertiary-normal', hover = 'common-button-tertiary-hover',
    pressed = 'common-button-tertiary-pressed', disabled = 'common-button-tertiary-disabled',
}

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
--   red                 the game's three-piece red button
--   art                 an atlas per state; it brings its own fixed corners
--   out                 how far that atlas reaches past the button, and its fill
--                       stays inside it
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
        tab = { color = 'muted', hoverColor = 'text', backdrop = 'thin' },
    },
    forever = {
        default = { color = 'text', red = true, glow = RED_GLOW, fallback = { color = 'text', backdrop = 'game' } },
        secondary = {
            color = 'text', art = DARK_ART, fallback = { color = 'text', backdrop = 'game' },
        },
        outline = { color = 'text', art = DARK_ART, fallback = { color = 'text', backdrop = 'edge' } },
        -- Lights up itself: a box behind it would show its corners on a plate.
        ghost = { color = 'muted', hoverColor = 'text' },
        destructive = { color = 'text', red = true, glow = RED_GLOW, fallback = { color = Kit.GOLD, backdrop = 'game' } },
        -- The game has few text links: these are its small dark buttons.
        link = {
            color = 'text', art = DARK_ART, fallback = { color = 'accent', hoverColor = 'text' },
        },
        close = {
            color = 'text', glow = 'RedButton-Highlight', bare = true,
            art = { rest = 'RedButton-Exit', pressed = 'RedButton-exit-pressed', disabled = 'RedButton-Exit-Disabled' },
        },
        -- The character panel's, on its side. The art is 3 bigger all around.
        tab = {
            color = 'soft', hoverColor = 'text', out = 3, fill = TAB_FILL, rest = 1, hover = 1, pressed = 1,
            art = { rest = 'UI-Character-Info-StatTab', selected = 'UI-Character-Info-StatTab-Selected' },
            fallback = { color = 'muted', hoverColor = 'text', backdrop = 'game' },
        },
    },
}
-- Buttons made with `primary = true` (Add) are filled with the accent in every
-- skin but Forever, which keeps the game's red button.
local PRIMARY = {
    color = { 0.05, 0.06, 0.07, 1 }, fill = 'accent', rest = 0.80, hover = 1, pressed = 0.66, shadow = false,
    disabled = { fill = 0.10, color = 'accent', content = 1 },
}
-- Disabled buttons stay readable (Add is disabled until you type something):
-- the text in a quieter color at (nearly) full strength, while the box, border
-- or fill around it fades. Per look and variant; a
-- style with its own `disabled` (PRIMARY) keeps that.
local GREY_TEXT = { 0.75, 0.75, 0.75, 1 }      -- on the game's grey disabled button
local quiet = { color = 'muted', content = 0.85, alpha = 1, frame = 0.45 }
local DISABLED_STYLES = {
    forever = {
        default = { color = GREY_TEXT, content = 1, alpha = 1, frame = 0.45 },
        destructive = { color = GREY_TEXT, content = 1, alpha = 1, frame = 0.45 },
        secondary = quiet, outline = quiet, ghost = quiet, link = quiet, tab = quiet, close = quiet,
    },
    minimal = {
        default = quiet, outline = quiet, ghost = quiet, link = quiet, tab = quiet,
        secondary = { color = 'muted', content = 0.95, fill = 0.04 },
        destructive = { color = DANGER_TEXT, content = 0.85, fill = 0.04 },
    },
}
-- Sea glass is the lightest panel, so its disabled text needs a little more
-- strength to stay readable (by theme id; the least content alpha).
local DISABLED_CONTENT = { seaglass = 0.95 }

Kit.BUTTON_VARIANTS = { 'default', 'outline', 'secondary', 'ghost', 'destructive', 'link', 'tab' }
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
    if button.exit then return end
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

-- The client sets an atlas's fixed corners along with it. Never set slice margins on
-- top: they replace the art's own, and the whole picture stretches.
local function setAtlas(texture, name)
    if texture.atlasName == name then return true end
    local ok = pcall(texture.SetAtlas, texture, name)
    if ok then texture.atlasName = name end
    return ok
end

local function state(button)
    if not button:IsEnabled() then return 'disabled' end
    if button.pressed then return 'pressed' end
    if button.hovered or button.selected then return 'hover' end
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
    if button.red then
        for _, texture in ipairs(button.red) do texture:SetShown(style.red == true) end
        if style.red then Native.SetRedButton(button, button.red, now) end
    end
    if button.art then
        local art = style.art
        button.art:SetShown(art ~= nil)
        if art then setAtlas(button.art, button.selected and art.selected or art[now] or art.rest) end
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
    if button.underline then button.underline:SetShown(style.underline == true and lit) end
    if button.edges and style.border then
        local edge, frame = themeColor(style.border), off and off.frame or 1
        for _, texture in ipairs(button.edges) do
            texture:SetVertexColor(edge[1], edge[2], edge[3], (edge[4] or 1) * frame)
        end
    end

    local color = (off and off.color) or (button.selected and 'accent') or (lit and style.hoverColor) or style.color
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

-- Marks a button as the one chosen of several: lit, in the accent color.
function Kit.SelectButton(button, selected)
    button.selected = selected == true
    paint(button)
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

-- Places a link by its text: `x` is where the words end (point's side), and the
-- padding around them hangs past it, until the skin draws a button there.
local function placeLink(button)
    local at = button.linkedTo
    if not at then return end
    local pad = button.style.art and 0 or button.sizeSpec.pad
    local point, relative, relativePoint, x, y = unpack(at)
    button:ClearAllPoints()
    button:SetPoint(point, relative, relativePoint, x + (point:find('LEFT') and -pad or pad), y)
end
function Kit.PlaceLink(button, point, relative, relativePoint, x, y)
    button.linkedTo = { point, relative, relativePoint, x, y }
    placeLink(button)
end

-- The X on the game's frame sits in the corner of its title strip; elsewhere it
-- lines up with the content (Kit.CORNER). A card places its own.
local EXIT = 28
local function placeClose(button)
    local size = button.exit and EXIT or button.sizeSpec.height
    button:SetSize(size, size)
    if not button.corner then return end
    button:ClearAllPoints()
    if button.exit then
        button:SetPoint('TOPRIGHT', button.corner, 'TOPRIGHT', 1, 0)
    else
        button:SetPoint('TOPRIGHT', -Kit.CORNER, -Kit.CORNER)
    end
end

-- Puts on the look for the current skin. Runs when the button is made and
-- whenever the skin changes. Layers are made the first time they're needed.
local function skin(button)
    local theme = Kit.Look()
    local style = STYLES[theme][button.variant]
    if button.closes then
        local framed = Kit.Framed() and Native.Has(STYLES.forever.close.art.rest)
        if framed then style = STYLES.forever.close end
        button.content:SetShown(not framed)
        button.exit = framed
        placeClose(button)
    elseif theme == 'forever' and (style.art or style.red) and not Native.Has(style.red and RED or style.art.rest) then
        style = style.fallback
    end
    if theme ~= 'forever' and button.primary then style = PRIMARY end
    local quieter = DISABLED_STYLES[theme] and DISABLED_STYLES[theme][button.variant]
    local least = DISABLED_CONTENT[app:Get('theme')]
    if quieter and least and (quieter.content or 1) < least then
        quieter = setmetatable({ content = least }, { __index = quieter })
    end
    if quieter and not style.disabled then
        style = setmetatable({ disabled = quieter }, { __index = style })
    end
    button.theme, button.style = theme, style
    placeLink(button)

    if style.fill then
        if not button.fill then
            button.fill = button:CreateTexture(nil, 'BACKGROUND')
            button.fill:SetColorTexture(1, 1, 1, 1)
        end
        local inset = style.out or 0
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
    if style.red and not button.red then button.red = Native.RedButton(button) end
    if style.art and not button.art then
        button.art = button:CreateTexture(nil, 'BACKGROUND', nil, 1)
        local out = style.out or 0
        button.art:SetPoint('TOPLEFT', -out, out)
        button.art:SetPoint('BOTTOMRIGHT', out, -out)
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
    button.closes = spec.closes == true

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
local switches = setmetatable({}, { __mode = 'k' })
local inputs = setmetatable({}, { __mode = 'k' })
local checkboxes = setmetatable({}, { __mode = 'k' })
local bars = setmetatable({}, { __mode = 'k' })
Kit.titled = setmetatable({}, { __mode = 'k' })

-- The game's button art has empty space around it, this wide. Things lined up with
-- text or a checkbox start that much earlier, so what shows lines up.
local ART_EDGE = 3
function Kit.ArtEdge()
    return Kit.Look() == 'forever' and Native.Has(DARK_ART.rest) and ART_EDGE or 0
end

-- SND repaints these when they're pointed at, left, enabled or hidden, so the
-- game's art goes back on after each.
function Kit.RepaintAfter(control, paintArt)
    for _, event in ipairs({ 'OnEnter', 'OnLeave', 'OnHide', 'OnEnable', 'OnDisable' }) do
        if event:find('able$') == nil or control.HasScript == nil or control:HasScript(event) then
            control:HookScript(event, function(self)
                if event == 'OnEnter' then self.pointedAt = true elseif event == 'OnLeave' or event == 'OnHide' then self.pointedAt = nil end
                paintArt(self)
            end)
        end
    end
end
local function nativeInputs() return Kit.Look() == 'forever' and Native.HasInput() end
local function paintInput(input) Native.SetInput(input, nativeInputs()) end
local function paintCheckbox(box)
    local shown = Kit.Look() == 'forever' and Native.HasCheckbox()
    Native.SetCheckbox(box, shown)
    if not shown then return end
    for _, mark in pairs(box._sndControlArt) do mark:SetVertexColor(1, 1, 1, 1) end
end
-- Draws a dropdown, which SND makes, as one of our secondary buttons.
function Kit.PaintDropdown(dropdown)
    local shown = Kit.Look() == 'forever' and Native.Has(DARK_ART.rest)
    if not dropdown.nativeArt and not shown then return end
    if not dropdown.nativeArt then
        dropdown.nativeArt = dropdown:CreateTexture(nil, 'BACKGROUND')
        dropdown.nativeArt:SetAllPoints()
    end
    dropdown.nativeArt:SetShown(shown)
    if not shown then return end
    dropdown:SetBackdrop(nil)
    setAtlas(dropdown.nativeArt, not dropdown:IsEnabled() and DARK_ART.disabled or dropdown.pointedAt and DARK_ART.hover or DARK_ART.rest)
end

-- Outlines for controls that aren't square, drawn by tools/make-focus-outlines.py to
-- go around the rim of each one's art. The files reach OUTLINE_OUT past a control `height` tall. Like the art,
-- their ends keep their shape and their middle stretches.
local OUTLINE_OUT, OUTLINE_WIDTH, OUTLINE_END = 4, 32, 14
local OUTLINES = {
    input = { file = 'FocusInput', height = 24 },
    button = { file = 'FocusButton', height = 24 },
    red = { file = 'FocusRed', height = 24 },
    switch = { file = 'FocusSwitch', height = 16 },
}
local function outlineShape(frame)
    if switches[frame] then return 'switch' end
    if inputs[frame] then return nativeInputs() and 'input' or 'square' end
    local style = buttons[frame] and frame.style
    if style and style.red then return 'red' end
    return style and style.art == DARK_ART and 'button' or 'square'
end

local function squareOutline(frame)
    local THICK, OUT = 2, 2
    local edges = {}
    local function edge(a, b, x1, y1, x2, y2, horizontal)
        local texture = frame:CreateTexture(nil, 'OVERLAY')
        texture:SetColorTexture(1, 1, 1, 1)
        texture:SetPoint(a, x1, y1)
        texture:SetPoint(b, x2, y2)
        if horizontal then texture:SetHeight(THICK) else texture:SetWidth(THICK) end
        edges[#edges + 1] = texture
    end
    edge('TOPLEFT', 'TOPRIGHT', -OUT, OUT, OUT, OUT, true)
    edge('BOTTOMLEFT', 'BOTTOMRIGHT', -OUT, -OUT, OUT, -OUT, true)
    edge('TOPLEFT', 'BOTTOMLEFT', -OUT, OUT, -OUT, -OUT, false)
    edge('TOPRIGHT', 'BOTTOMRIGHT', OUT, OUT, OUT, -OUT, false)
    return edges
end

local function shapedOutline(frame, shape)
    local parts, cut = {}, OUTLINE_END / OUTLINE_WIDTH
    for index, ends in ipairs({ { 0, cut }, { cut, 1 - cut }, { 1 - cut, 1 } }) do
        parts[index] = frame:CreateTexture(nil, 'OVERLAY')
        parts[index]:SetTexture('Interface\\AddOns\\Wanderlist\\Media\\' .. OUTLINES[shape].file)
        parts[index]:SetTexCoord(ends[1], ends[2], 0, 1)
    end
    local up = OUTLINE_OUT * frame:GetHeight() / OUTLINES[shape].height
    parts[1]:SetWidth(OUTLINE_END)
    parts[1]:SetPoint('TOPLEFT', -OUTLINE_OUT, up)
    parts[1]:SetPoint('BOTTOMLEFT', -OUTLINE_OUT, -up)
    parts[3]:SetWidth(OUTLINE_END)
    parts[3]:SetPoint('TOPRIGHT', OUTLINE_OUT, up)
    parts[3]:SetPoint('BOTTOMRIGHT', OUTLINE_OUT, -up)
    parts[2]:SetPoint('TOPLEFT', parts[1], 'TOPRIGHT')
    parts[2]:SetPoint('BOTTOMRIGHT', parts[3], 'BOTTOMLEFT')
    return parts
end

local rings = setmetatable({}, { __mode = 'k' })
local function paintRing(frame)
    local ring = frame.focusRing
    local shape = ring.focused and outlineShape(frame)
    if shape and not ring.outlines[shape] then
        local parts = shape == 'square' and squareOutline(frame) or shapedOutline(frame, shape)
        for _, texture in ipairs(parts) do Kit.Check(app.ui:Color(texture, 'accent')) end
        ring.outlines[shape] = parts
    end
    for name, parts in pairs(ring.outlines) do
        for _, texture in ipairs(parts) do texture:SetShown(name == shape) end
    end
end

local buttonScope = app:Scope('kit-buttons')

-- How far one click of a scrollbar's arrow or the mouse wheel goes, and, like
-- the game's, how long holding an arrow waits before it repeats, and how often.
local SCROLL_STEP, HOLD_DELAY, HOLD_EVERY = 40, 0.5, 0.1
local function playSound(name)
    if PlaySound and SOUNDKIT and SOUNDKIT[name] then PlaySound(SOUNDKIT[name]) end
end

-- direction: -1 is up.
local function stepBar(bar, direction)
    if bar.onStep then bar.onStep() end
    local low, high = bar:GetMinMaxValues()
    bar:SetValue(math.max(low, math.min(high, bar:GetValue() + direction * SCROLL_STEP)))
end

-- Runs step() when an arrow is pressed, then again and again while it's held.
-- arrow:Paint() draws it, from arrow.pressed and arrow.pointedAt.
function Kit.StepWhileHeld(arrow, step, sound)
    local function release()
        arrow.pressed = nil
        arrow:Paint()
    end
    local function again()
        if not (arrow.pressed and arrow:IsEnabled()) then return end
        if arrow.pointedAt then step() end
        buttonScope:After(HOLD_EVERY, 'held-arrow', again)
    end
    arrow:SetScript('OnMouseDown', function(_, mouse)
        if mouse ~= 'LeftButton' or not arrow:IsEnabled() then return end
        arrow.pressed = true
        if sound then playSound(sound) end
        step()
        arrow:Paint()
        buttonScope:After(HOLD_DELAY, 'held-arrow', again)
    end)
    arrow:SetScript('OnMouseUp', release)
    arrow:SetScript('OnHide', function()
        arrow.pointedAt = nil
        release()
    end)
    arrow:SetScript('OnEnter', function()
        arrow.pointedAt = true
        arrow:Paint()
    end)
    arrow:SetScript('OnLeave', function()
        arrow.pointedAt = nil
        arrow:Paint()
    end)
end

-- Whether scrollbars are the game's, with arrows.
local function nativeBars() return Kit.Look() == 'forever' and Native.HasScrollbar() end

-- What a scrollbar takes from the right of what it scrolls.
function Kit.BarRoom() return nativeBars() and Native.BAR_ROOM or 14 end

local paintBar
function paintBar(bar)
    local native = nativeBars()
    Native.SetScrollbar(bar, bar._sndControlArt.thumb, native)
    if native and not bar.wired then
        bar.wired = true
        Kit.StepWhileHeld(bar.nativeArt.up, function() stepBar(bar, -1) end, 'SCROLLBAR_STEP')
        Kit.StepWhileHeld(bar.nativeArt.down, function() stepBar(bar, 1) end, 'SCROLLBAR_STEP')
        bar:HookScript('OnValueChanged', function() Native.PaintArrows(bar) end)
        bar:HookScript('OnMouseDown', function(_, mouse)
            if mouse ~= 'LeftButton' or not nativeBars() then return end
            bar.pressed = true
            playSound('U_CHAT_SCROLL_BUTTON')
            paintBar(bar)
        end)
        for _, event in ipairs({ 'OnMouseUp', 'OnHide' }) do
            bar:HookScript(event, function()
                bar.pressed = nil
                paintBar(bar)
            end)
        end
    end
    if bar.native ~= native then
        bar.native = native
        local reach = native and -4 or 0
        bar:SetHitRectInsets(reach, reach, 0, 0)
        if bar.Place then bar:Place() end
    end
end

-- Fits a scrollbar to a page `content` tall seen through `view`. Returns how
-- far in from each end it goes, to leave room for its arrows.
function Kit.FitBar(bar, view, content)
    if not bar.native then return 0 end
    local inset = Native.FitScrollbar(bar, bar._sndControlArt.thumb, view, content)
    Native.PaintArrows(bar)
    return inset
end

buttonScope:Watch(app:SelectAppearance(function(value) return value end), function()
    for object in pairs(asked) do checkFont(object) end
    for light in pairs(lights) do paintLight(light) end
    for texture in pairs(tinted) do texture:SetAlpha(tintAlpha(texture)) end
    for switch in pairs(switches) do Kit.PaintSwitchColors(switch) end
    for frame in pairs(Kit.dialogs) do Kit.PaintDialog(frame) end
    for frame in pairs(Kit.solids) do Kit.PlaceSolid(frame) end
    for frame in pairs(Kit.titled) do Kit.PlaceTitle(frame) end
    for input in pairs(inputs) do paintInput(input) end
    for box in pairs(checkboxes) do paintCheckbox(box) end
    for bar in pairs(bars) do paintBar(bar) end
    for button in pairs(buttons) do
        skin(button)
        button:Fit()
    end
    for frame in pairs(rings) do paintRing(frame) end
end)

-- Hover tooltip. HookScript keeps SND's own OnEnter/OnLeave hover styling.
-- title and body may be functions, called on each hover, for text that changes;
-- without a title there's no tooltip.
-- place: puts it somewhere else than over the frame, once it has its size, and
-- returns false to leave it out.
function Kit.Tooltip(frame, title, body, place)
    frame:HookScript('OnEnter', function(self)
        local heading = title
        if type(heading) == 'function' then heading = heading(self) end
        if not GameTooltip or not heading then return end
        GameTooltip:SetOwner(self, place and 'ANCHOR_NONE' or 'ANCHOR_TOP')
        GameTooltip:SetText(heading)
        local text = body
        if type(text) == 'function' then text = text(self) end
        if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
        GameTooltip:Show()
        if place and not place() then GameTooltip:Hide() end
    end)
    frame:HookScript('OnLeave', function()
        if GameTooltip then GameTooltip:Hide() end
    end)
end

function Kit.Checkbox(parent, id, onClick)
    local box = Kit.Control(parent, id, 'checkbox')
    box.isCheckbox = true
    box:SetSize(18, 18)
    box:SetScript('OnClick', onClick)
    checkboxes[box] = true
    Kit.RepaintAfter(box, paintCheckbox)
    paintCheckbox(box)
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

function Kit.Input(parent, id, maxLetters)
    local input = Kit.Control(parent, id, 'input')
    input:SetHeight(24)
    input:SetMaxLetters(maxLetters or 0)
    -- Plain arrow keys reach OnArrowPressed (Up/Down move through lists).
    if input.SetAltArrowKeyMode then input:SetAltArrowKeyMode(false) end
    Kit.Font(input, 'control')
    Kit.Check(app.ui:Color(input, 'text'))
    inputs[input] = true
    paintInput(input)
    return input
end

---------------------------------------------------------------- keyboard focus
-- Web-style focus: an accent outline around whatever has keyboard focus, Tab
-- and Shift+Tab to move between fields, buttons reachable by Tab.

-- Outlines frame, in the shape of its art, while source (an EditBox, default
-- frame itself) has focus.
function Kit.FocusRing(frame, source)
    frame.focusRing = { outlines = {} }
    rings[frame] = true
    source = source or frame
    local function follow(focused)
        return function()
            frame.focusRing.focused = focused
            paintRing(frame)
        end
    end
    source:HookScript('OnEditFocusGained', follow(true))
    source:HookScript('OnEditFocusLost', follow(false))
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
    Kit.Font(proxy, 'control')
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

-- Two places or sizes this close are the same.
local SAME = 0.01
-- How close to the screen's edge a window may come.
local SCREEN_MARGIN = 8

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
    -- Fine enough that putting the window back where it was saved moves nothing.
    local function round(value) return math.floor(value * 1000 + 0.5) / 1000 end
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
    local inset = Kit.BorderInset()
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
--              escape = settingKey?, title = the title strip's text }
--   x/y hold the saved center. If `moved` is given, the window opens with its
--   center at `default` (fractions of the screen) until the player drags it.
--   With width/height the window gets a resize grip in its bottom-right
--   corner (double-click it, or call Kit.ResetSize, for the default size).
-- A window's look: SND's dialog style, plus the frost of the frosted skins.
Kit.dialogs = setmetatable({}, { __mode = 'k' })
local GRAIN = 'Interface\\AddOns\\Wanderlist\\Media\\Grain'
local GLINT = 'Interface\\AddOns\\Wanderlist\\Media\\Glint'
-- The frosted skins' drawn frost (ns.FROST), inside the window's 1-pixel
-- border: a fine tiled grain, a sheen (down from the top, or a diagonal glint
-- from the top-left corner, Media/Glint) and lit or shaded inner edges.
local EDGES = { 'top', 'left', 'bottom', 'right' }
-- Room at the strip's ends for the X.
local STRIP_SIDE = 34
function Kit.PaintDialog(frame)
    Native.SetFrame(frame, Kit.Framed(), frame.strip ~= nil)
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
            texture:SetVertexColor(1, 1, 1, 1)
            texture:SetGradient('VERTICAL', CreateColor(r, g, b, 0), CreateColor(r, g, b, sheen.alpha))
        else
            texture:SetVertexColor(r, g, b, sheen.alpha / 2)
        end
    end
end

-- What depends on the window's size: the frame's corners, and how deep the sheen is.
local function fitDialog(frame)
    Native.FitFrame(frame)
    local spec = ns.FROST and ns.FROST[app:Get('theme')]
    local sheen = spec and spec.sheen
    if sheen and not sheen.diagonal then
        frame.frost.sheen:SetHeight(math.max(1, (frame:GetHeight() or 0) * sheen.depth))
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

-- title: also gives the window the game's title strip, where the skin has one,
-- with this text on it.
function Kit.Dialog(frame, title)
    if title then
        frame.strip = Kit.Text(frame, 'control', 'heading')
        frame.strip:SetJustifyH('CENTER')
        frame.strip:SetJustifyV('MIDDLE')
        frame.strip:SetWordWrap(false)
        frame.strip:SetPoint('TOPLEFT', STRIP_SIDE, -Native.RIM)
        frame.strip:SetPoint('TOPRIGHT', -STRIP_SIDE, -Native.RIM)
        frame.strip:SetHeight(Native.STRIP - Native.RIM - 5)
        frame.strip:SetText(title)
        frame.strip:SetShown(Kit.Framed())
        Kit.titled[frame] = true
    end
    Kit.Check(app.ui:Style(frame, 'dialog'))
    makeFrost(frame)
    frame:HookScript('OnSizeChanged', fitDialog)
    Kit.dialogs[frame] = true
    Kit.PaintDialog(frame)
end

-- How far down a window's content starts: under the title strip, where there's one.
local UNDER_STRIP = 9
function Kit.Top(frame)
    return frame.strip and Kit.Framed() and Native.STRIP + UNDER_STRIP or Kit.PAD
end

-- A dialog's title (and its frame's look): on the strip in the game's frame, else
-- a heading at the top of the content. What's under it hangs off frame.title
-- either way, TITLE_GAP or so down.
local TITLE_GAP = 8
function Kit.Titled(frame, text)
    Kit.Dialog(frame, text)
    Kit.Title(frame, text)
end
-- The same for a frame that has its look, and its strip, already.
function Kit.Title(frame, text)
    frame.title = Kit.Text(frame, 'heading', 'heading')
    frame.title:SetText(text)
    frame.title:SetPoint('TOPLEFT', Kit.PAD, -Kit.PAD)
    frame.titled = true
    Kit.PlaceTitle(frame)
end
function Kit.SetTitle(frame, text)
    frame.strip:SetText(text)
    frame.title:SetText(text)
end
function Kit.PlaceTitle(frame)
    local framed = Kit.Framed()
    frame.strip:SetShown(framed)
    local title = frame.title
    if not frame.titled then return end
    if framed == (title.onStrip == true) then return end
    title.onStrip = framed
    title:SetShown(not framed)
    -- 0: back to the height of its text.
    title:SetHeight(framed and 1 or 0)
    title:ClearAllPoints()
    title:SetPoint('TOPLEFT', Kit.PAD, framed and TITLE_GAP + 1 - Kit.Top(frame) or -Kit.PAD)
end
-- From the window's top to the bottom of its title.
function Kit.TitleBottom(frame)
    if frame.title.onStrip then return Kit.Top(frame) - TITLE_GAP end
    return Kit.PAD + (frame.title:GetStringHeight() or 0)
end

function Kit.DragWindow(handle, window)
    handle:RegisterForDrag('LeftButton')
    handle:SetScript('OnDragStart', function() window:StartMoving() end)
    handle:SetScript('OnDragStop', function()
        window:StopMovingOrSizing()
        Kit.SavePosition(window)
    end)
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
    if frame.SetDontSavePosition then frame:SetDontSavePosition(true) end
    Kit.DragWindow(frame, frame)
    Kit.Dialog(frame, placement.title)
    local kept = app.layout:KeepOnScreen(frame, { margin = SCREEN_MARGIN })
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

local function screenSize(frame)
    local ratio = UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
    return UIParent:GetWidth() * ratio, UIParent:GetHeight() * ratio, SCREEN_MARGIN * ratio
end

local function between(value, low, high) return math.max(low, math.min(high, value)) end

local function placeCorner(frame, left, top, width, height)
    frame:ClearAllPoints()
    frame:SetPoint('TOPLEFT', UIParent, 'BOTTOMLEFT', left, top)
    frame:SetSize(width, height)
end

-- Back to the size the window was made with (its settings' defaults too). Its top
-- left corner stays, unless the window would leave the screen.
function Kit.ResetSize(frame)
    local width, height = unpack(frame.defaultSize)
    local left, top = frame:GetLeft(), frame:GetTop()
    if not (frame:IsShown() and left and top) then
        return Kit.Check(app:SetMany({ [frame.widthKey] = width, [frame.heightKey] = height }))
    end
    if math.abs(frame:GetWidth() - width) < SAME and math.abs(frame:GetHeight() - height) < SAME then return end
    local across, up, margin = screenSize(frame)
    left = math.max(margin, math.min(left, across - margin - width))
    top = math.min(up - margin, math.max(top, margin + height))
    placeCorner(frame, left, top, width, height)
    Kit.SavePosition(frame)
end

-- The tooltip goes outside the window, on the first side with room for it: inside,
-- it covers the controls by the corner. Returns whether there was room.
local TIP_GAP = 4
local TIP_SIDES = {
    { 'TOPRIGHT', 'BOTTOMRIGHT', 0, -1 }, { 'BOTTOMLEFT', 'BOTTOMRIGHT', 1, 0 },
    { 'BOTTOMRIGHT', 'BOTTOMLEFT', -1, 0 }, { 'BOTTOMRIGHT', 'TOPRIGHT', 0, 1 },
}
local function placeTip(frame)
    local ratio = frame:GetEffectiveScale() / GameTooltip:GetEffectiveScale()
    local wide, tall = GameTooltip:GetWidth(), GameTooltip:GetHeight()
    local left, bottom = frame:GetLeft() * ratio, frame:GetBottom() * ratio
    local right, top = left + frame:GetWidth() * ratio, bottom + frame:GetHeight() * ratio
    local across, up = screenSize(GameTooltip)
    for _, side in ipairs(TIP_SIDES) do
        local x = side[3] == 1 and right + TIP_GAP or side[3] == -1 and left - TIP_GAP - wide or right - wide
        local y = side[4] == 1 and top + TIP_GAP or side[4] == -1 and bottom - TIP_GAP - tall or bottom
        if x >= 0 and y >= 0 and x + wide <= across and y + tall <= up then
            GameTooltip:ClearAllPoints()
            GameTooltip:SetPoint(side[1], frame, side[2], side[3] * TIP_GAP, side[4] * TIP_GAP)
            return true
        end
    end
    return false
end

-- The corner follows the pointer from where it was pressed. With the client's own
-- StartSizing, even a click changed the size.
function Kit.ResizeGrip(frame, min, max)
    frame.sizeLimits = { min, max }
    local grip = CreateFrame('Button', nil, frame)
    grip:SetSize(GRIP_SIZE, GRIP_SIZE)
    grip:SetPoint('BOTTOMRIGHT', -3, 3)
    grip:SetFrameLevel(frame:GetFrameLevel() + 10)
    grip:SetNormalTexture(GRIP .. 'Up')
    grip:SetPushedTexture(GRIP .. 'Down')
    grip:SetHighlightTexture(GRIP .. 'Highlight')

    local pressed
    local function follow()
        local x, y = GetCursorPosition()
        if x == pressed.atX and y == pressed.atY then return end
        pressed.atX, pressed.atY = x, y
        local scale, low, high = frame:GetEffectiveScale(), unpack(frame.sizeLimits)
        local across, _, margin = screenSize(frame)
        local widest = math.max(pressed.width, math.min(high[1], across - margin - pressed.left))
        local tallest = math.max(pressed.height, math.min(high[2], pressed.top - margin))
        local width = between(pressed.width + (x - pressed.x) / scale, low[1], widest)
        local height = between(pressed.height - (y - pressed.y) / scale, low[2], tallest)
        if width == pressed.nowWidth and height == pressed.nowHeight then return end
        pressed.nowWidth, pressed.nowHeight = width, height
        if not frame.sizing then
            frame.sizing = true
            if GameTooltip then GameTooltip:Hide() end
        end
        placeCorner(frame, pressed.left, pressed.top, width, height)
    end
    local function letGo()
        pressed = nil
        grip:SetScript('OnUpdate', nil)
        if not frame.sizing then return end
        frame.sizing = false
        Kit.SavePosition(frame)
    end
    grip:SetScript('OnMouseDown', function(_, mouse)
        if mouse ~= 'LeftButton' then return end
        local x, y = GetCursorPosition()
        local width, height = frame:GetWidth(), frame:GetHeight()
        pressed = {
            x = x, y = y, atX = x, atY = y, left = frame:GetLeft(), top = frame:GetTop(),
            width = width, height = height, nowWidth = width, nowHeight = height,
        }
        grip:SetScript('OnUpdate', follow)
    end)
    grip:SetScript('OnMouseUp', function(_, mouse)
        if mouse ~= 'LeftButton' or not pressed then return end
        follow()
        letGo()
    end)
    grip:SetScript('OnDoubleClick', function()
        letGo()
        Kit.ResetSize(frame)
    end)
    grip:HookScript('OnHide', letGo)
    Kit.Tooltip(grip, 'Resize', 'Drag to resize. Double-click for the default size.', function() return placeTip(frame) end)
    frame.grip = grip
    return grip
end

-- The X in a window's top right corner. Its icon lines up with the content's
-- right edge and the title's top (PAD in from each), so the button itself
-- sits (24 - 16) / 2 = 4 further out.
Kit.CORNER = Kit.PAD - 4
function Kit.CloseButton(frame)
    local button = Kit.Button(frame, {
        label = 'X', icon = Kit.ICONS.close, variant = 'ghost', size = 'icon', closes = true,
        onClick = function() frame:Hide() end,
    })
    button.corner = frame
    placeClose(button)
    return button
end

-- Gives a window other size settings, for a layout that needs its own size.
-- size: { width = settingKey, height = settingKey, default = { w, h }, min = { w, h }, max = { w, h } }
function Kit.UseSize(frame, size)
    frame.widthKey, frame.heightKey, frame.defaultSize = size.width, size.height, size.default
    frame.sizeLimits = { size.min, size.max }
    Kit.ApplyPlacement(frame, setmetatable({}, { __index = function(_, key) return app:Get(key) end }))
end

-- How far a window's border reaches in, for content that runs up to it.
function Kit.BorderInset()
    if Kit.Framed() then return Native.RIM end
    return SOLID_INSET[Kit.Look() == 'forever' and 'forever' or 'minimal']
end

-- Whether a window is there already, so that saving where you left it doesn't
-- anchor it again, which can move it by part of a pixel.
local function isAt(frame, x, y, width, height)
    local cx, cy = frame:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if not (cx and cy and ux and uy) then return false end
    local ratio = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return math.abs(cx * ratio - ux - x) < SAME and math.abs(cy * ratio - uy - y) < SAME
        and math.abs(frame:GetWidth() - width) < SAME and math.abs(frame:GetHeight() - height) < SAME
end

-- Applies scale and saved position. Call when the window opens and on changes.
function Kit.ApplyPlacement(frame, values)
    if frame.sizing then return end
    frame:SetScale(values.scale)
    local x, y = values[frame.xKey], values[frame.yKey]
    if frame.movedKey and not values[frame.movedKey] and frame.defaultCenter then
        x = (frame.defaultCenter[1] - 0.5) * UIParent:GetWidth()
        y = (frame.defaultCenter[2] - 0.5) * UIParent:GetHeight()
    end
    if frame.widthKey then
        local width, height = values[frame.widthKey], values[frame.heightKey]
        if isAt(frame, x, y, width, height) then return end
        frame:SetSize(width, height)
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
-- SND's own thumb.
local BAR_THUMB = 32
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
    Kit.Check(app.ui:Style(bar, 'scrollbar'))
    local scroller
    bar:SetScript('OnValueChanged', function(_, value)
        scroll:SetVerticalScroll(value)
        scroller:Fade()
    end)

    scroll:EnableMouseWheel(true)
    scroll:SetScript('OnMouseWheel', function(_, delta)
        stepBar(bar, -delta)
    end)

    scroller = { scroll = scroll, content = content, bar = bar, items = {}, contentHeight = 0 }
    function scroller:Width()
        return math.max(1, scroll:GetWidth())
    end
    function scroller:ViewHeight()
        return self.viewHeight or scroll:GetHeight() or 0
    end
    -- Where the page's bottom right corner goes, past its scrollbar.
    function scroller:SetCorner(frame, x, y)
        self.corner = { frame, x, y }
        scroll:SetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', x - Kit.BarRoom(), y)
    end
    function bar:Place()
        if not bar.native then bar._sndControlArt.thumb:SetHeight(BAR_THUMB) end
        local x, inset = bar.native and Native.BAR_X or 6, Kit.FitBar(bar, scroller:ViewHeight(), scroller.contentHeight)
        bar:SetPoint('TOPLEFT', scroll, 'TOPRIGHT', x, -inset)
        bar:SetPoint('BOTTOMLEFT', scroll, 'BOTTOMRIGHT', x, inset)
        if scroller.corner then scroller:SetCorner(unpack(scroller.corner)) end
    end
    bars[bar] = true
    Kit.RepaintAfter(bar, paintBar)
    paintBar(bar)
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
        if bar.native then bar:Place() end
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
    -- height, alpha (the item's own, e.g. a finished task's), entered (0 to 1,
    -- while it's fading in) }. Set before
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
            item.frame:SetAlpha((item.alpha or 1) * (item.entered or 1) * alpha)
        end
    end
    return scroller
end

-- In Forever a menu gets an opaque fill, like SND's StyleMenu gives it.
-- StyleMenu (SND 0.6.2) stretches that fill over the whole menu frame, but the
-- frame also holds the border's drop shadow, so the fill spills past the
-- border, most at the bottom. Ours sits inside the border, clear of its
-- cut corners. The insets were measured from an in-game screenshot; the
-- border art is nine-sliced, so they hold for any menu size, and a dropdown's
-- menu has the same border. (StyleMenu's other Forever touch swaps a radio
-- row's ring for a gold check; ours keep the game's ring.)
Kit.MENU_FILL_INSET = { left = 7, top = 6, right = 1, bottom = 12 }

-- The column at a row's right end, for its arrow or button.
Kit.MORE_WIDTH, Kit.MORE_INSET = 24, 4

-- Gives an open menu, or a dropdown's, the skin's look.
function Kit.StyleMenu(root)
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
end

-- Opens a styled context menu. build(root) adds rows with MenuUtil's API.
function Kit.Menu(owner, build)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        build(root)
        Kit.StyleMenu(root)
    end)
end
