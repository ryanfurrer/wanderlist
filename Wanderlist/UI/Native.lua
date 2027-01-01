-- The Forever skin's art: the client's own panel frame, buttons and controls,
-- by atlas name. The Forever client swaps its bronze versions in under the names
-- every client uses. Kit decides when each is used; a client without the art
-- keeps SND's Forever look.
local _, ns = ...

local Native = {}
ns.Native = Native

local FRAME = {
    topLeft = 'UI-Frame-Metal-CornerTopLeft', topRight = 'UI-Frame-Metal-CornerTopRight',
    bottomLeft = 'UI-Frame-Metal-CornerBottomLeft', bottomRight = 'UI-Frame-Metal-CornerBottomRight',
    top = '_UI-Frame-Metal-EdgeTop', bottom = '_UI-Frame-Metal-EdgeBottom',
    left = '!UI-Frame-Metal-EdgeLeft', right = '!UI-Frame-Metal-EdgeRight',
}
local BODY = 'UI-Character-Info-Stat-BG'
local INPUT = { 'common-search-border-left', 'common-search-border-middle', 'common-search-border-right' }
local CHECKBOX = 'checkbox-minimal'
local THUMB = { 'minimal-scrollbar-small-thumb-top', 'minimal-scrollbar-small-thumb-middle', 'minimal-scrollbar-small-thumb-bottom' }
local TRACK = { 'minimal-scrollbar-track-top', '!minimal-scrollbar-track-middle', 'minimal-scrollbar-track-bottom' }
local ARROW = { top = 'minimal-scrollbar-arrow-top', bottom = 'minimal-scrollbar-arrow-bottom' }
-- The character panel's: the plate its groups are named on, the stripe behind
-- every other stat, and the stone above them.
local PLATE, STRIPE, STONE = 'UI-Character-Info-Title', 'UI-Character-Info-Line-Bounce2', 'UI-Character-Info-Stat-StoneBG3'
local TAB = {
    rest = { 'Options_Tab_Left', 'Options_Tab_Middle', 'Options_Tab_Right' },
    chosen = { 'Options_Tab_Active_Left', 'Options_Tab_Active_Middle', 'Options_Tab_Active_Right' },
}

local function info(name)
    if not (C_Texture and C_Texture.GetAtlasInfo) then return nil end
    local ok, found = pcall(C_Texture.GetAtlasInfo, name)
    return ok and found or nil
end

function Native.Has(...)
    for _, name in ipairs({ ... }) do
        if not info(name) then return false end
    end
    return true
end

-- Tiling and mirroring go on before the atlas, as in Blizzard's NineSlice.lua.
local function setPiece(texture, name, upsideDown)
    local atlas = info(name)
    texture:SetHorizTile(false)
    texture:SetVertTile(false)
    if upsideDown then texture:SetTexCoord(0, 1, 1, 0) else texture:SetTexCoord(0, 1, 0, 1) end
    texture:SetHorizTile(atlas and atlas.tilesHorizontally or false)
    texture:SetVertTile(atlas and atlas.tilesVertically or false)
    texture:SetAtlas(name)
end

---------------------------------------------------------------- the frame
-- Measured from the art, in interface units (the client's 2x files are twice
-- that). OUT is how far each side reaches past the window's edge so the bronze
-- rim sits flush with it; past the rim there's only shadow.
local CORNER, TOP_ART, BOTTOM_ART = 95, 95, 100
local OUT = { left = 12.5, right = 2.5, stripTop = 13, plainTop = 6.5, bottom = 6.5 }
local STRIP_CROP, PLAIN_CROP, MIN_CROP = 52, 52, 18
Native.RIM = 6
Native.STRIP = 27
-- A window narrower than this has no room for the strip's corners.
local STRIP_WIDTH = CORNER * 2 - OUT.left - OUT.right

local PIECES = { 'topLeft', 'topRight', 'bottomLeft', 'bottomRight', 'top', 'bottom', 'left', 'right' }

function Native.HasFrame()
    for _, piece in ipairs(PIECES) do
        if not info(FRAME[piece]) then return false end
    end
    return info(BODY) ~= nil
end

-- Under the leather, which has soft edges, and behind the title strip.
local INSET, BASE, BAND = 3, { 0.11, 0.07, 0.05, 1 }, { 0.09, 0.05, 0.03, 1 }

local function build(frame)
    local art = {}
    local function layer(sublevel, color)
        local texture = frame:CreateTexture(nil, 'BACKGROUND', nil, sublevel)
        if color then texture:SetColorTexture(unpack(color)) end
        texture:SetPoint('TOPLEFT', INSET, -INSET)
        return texture
    end
    art.base = layer(-8, BASE)
    art.base:SetPoint('BOTTOMRIGHT', -INSET, INSET)
    art.body = layer(-7)
    art.body:SetPoint('BOTTOMRIGHT', -INSET, INSET)
    art.band = layer(-6, BAND)
    art.band:SetPoint('TOPRIGHT', -INSET, -INSET)
    art.band:SetHeight(Native.STRIP + 1)
    for _, piece in ipairs(PIECES) do art[piece] = frame:CreateTexture(nil, 'BORDER') end
    return art
end

-- The part of each corner that's drawn: all of its width, and as much of its
-- height as a short window has room for.
function Native.FitFrame(frame)
    local art = frame.native
    if not (art and art.shown) then return end
    local width, height = frame:GetWidth() or 0, frame:GetHeight() or 0
    local strip = art.strip and width >= STRIP_WIDTH
    local topCrop = strip and STRIP_CROP or math.max(MIN_CROP, math.min(PLAIN_CROP, height / 2))
    local bottomCrop = math.max(MIN_CROP, math.min(PLAIN_CROP, strip and height - topCrop + OUT.stripTop or height / 2))
    local across = math.min(CORNER, (width + OUT.left + OUT.right) / 2)
    local fitted = art.fitted
    if fitted and strip == art.stripped and across == fitted[1] and topCrop == fitted[2] and bottomCrop == fitted[3] then return end
    art.fitted = { across, topCrop, bottomCrop }
    local w = across / CORNER
    if strip ~= art.stripped then
        art.stripped = strip
        for _, piece in ipairs({ 'topLeft', 'topRight', 'top' }) do
            setPiece(art[piece], FRAME[strip and piece or piece:gsub('^top', 'bottom')], not strip)
        end
    end
    local top = strip and OUT.stripTop or OUT.plainTop
    local function corner(piece, point, x, y, tall, l, r, t, b)
        art[piece]:ClearAllPoints()
        art[piece]:SetPoint(point, x, y)
        art[piece]:SetSize(across, tall)
        art[piece]:SetTexCoord(l, r, t, b)
    end
    local t, b = 0, topCrop / TOP_ART
    if not strip then t, b = 1, 1 - topCrop / BOTTOM_ART end
    corner('topLeft', 'TOPLEFT', -OUT.left, top, topCrop, 0, w, t, b)
    corner('topRight', 'TOPRIGHT', OUT.right, top, topCrop, 1 - w, 1, t, b)
    local from = 1 - bottomCrop / BOTTOM_ART
    corner('bottomLeft', 'BOTTOMLEFT', -OUT.left, -OUT.bottom, bottomCrop, 0, w, from, 1)
    corner('bottomRight', 'BOTTOMRIGHT', OUT.right, -OUT.bottom, bottomCrop, 1 - w, 1, from, 1)
    art.top:SetHeight(strip and TOP_ART or BOTTOM_ART)
end

-- Draws the game's panel frame on a window, or takes it off. strip: with the
-- title strip along the top.
function Native.SetFrame(frame, shown, strip)
    local art = frame.native
    if not art and not shown then return end
    if not art then
        art = build(frame)
        frame.native = art
        art.body:SetAtlas(BODY)
        for _, piece in ipairs({ 'bottomLeft', 'bottomRight', 'bottom', 'left', 'right' }) do setPiece(art[piece], FRAME[piece]) end
        art.top:SetPoint('TOPLEFT', art.topLeft, 'TOPRIGHT')
        art.top:SetPoint('TOPRIGHT', art.topRight, 'TOPLEFT')
        art.bottom:SetPoint('BOTTOMLEFT', art.bottomLeft, 'BOTTOMRIGHT')
        art.bottom:SetPoint('BOTTOMRIGHT', art.bottomRight, 'BOTTOMLEFT')
        art.bottom:SetHeight(BOTTOM_ART)
        art.left:SetPoint('TOPLEFT', art.topLeft, 'BOTTOMLEFT')
        art.left:SetPoint('BOTTOMLEFT', art.bottomLeft, 'TOPLEFT')
        art.left:SetWidth(CORNER)
        art.right:SetPoint('TOPRIGHT', art.topRight, 'BOTTOMRIGHT')
        art.right:SetPoint('BOTTOMRIGHT', art.bottomRight, 'TOPRIGHT')
        art.right:SetWidth(CORNER)
    end
    art.shown, art.strip = shown, strip
    art.base:SetShown(shown)
    art.body:SetShown(shown)
    art.band:SetShown(shown and strip == true)
    for _, piece in ipairs(PIECES) do art[piece]:SetShown(shown) end
    if not shown then return end
    -- SND puts its backdrop back on every skin change, so this has to follow it.
    frame:SetBackdrop(nil)
    Native.FitFrame(frame)
end

---------------------------------------------------------------- buttons
-- The game's three-piece buttons: the ends keep their shape, the middle
-- stretches. Only the outer part of each end piece is used (as wide as END, in
-- the art's 128-tall pixels), so small buttons keep their corners.
local END, LEFT_ART, RIGHT_ART, ART_HEIGHT = 60, 114, 292, 128
function Native.RedButton(button)
    local parts = {}
    for index = 1, 3 do parts[index] = button:CreateTexture(nil, 'BACKGROUND') end
    parts[1]:SetPoint('TOPLEFT')
    parts[1]:SetPoint('BOTTOMLEFT')
    parts[3]:SetPoint('TOPRIGHT')
    parts[3]:SetPoint('BOTTOMRIGHT')
    parts[2]:SetPoint('TOPLEFT', parts[1], 'TOPRIGHT')
    parts[2]:SetPoint('BOTTOMRIGHT', parts[3], 'BOTTOMLEFT')
    return parts
end

function Native.SetRedButton(button, parts, state)
    local suffix = state == 'pressed' and '-Pressed' or state == 'disabled' and '-Disabled' or ''
    local across = (button:GetHeight() or 0) * END / ART_HEIGHT
    parts[1]:SetWidth(across)
    parts[3]:SetWidth(across)
    if parts.suffix == suffix then return end
    parts.suffix = suffix
    parts[1]:SetAtlas('128-RedButton-Left' .. suffix)
    parts[1]:SetTexCoord(0, END / LEFT_ART, 0, 1)
    parts[2]:SetHorizTile(false)
    parts[2]:SetAtlas('_128-RedButton-Center' .. suffix)
    parts[3]:SetAtlas('128-RedButton-Right' .. suffix)
    parts[3]:SetTexCoord(1 - END / RIGHT_ART, 1, 0, 1)
end

---------------------------------------------------------------- headings
-- The plate fills 195 by 25 of its 201 by 32 art, and the rest is its shadow. Its
-- ends (PLATE_END wide) keep their shape, and grow with a taller plate.
local PLATE_W, PLATE_H, PLATE_ART, PLATE_END, PLATE_SIDE, PLATE_TOP = 201, 25, 32, 27, 3, 3
local PLATE_PART = PLATE_END / PLATE_W
local PLATE_CUTS = { { 0, PLATE_PART, 0, 1 }, { PLATE_PART, 1 - PLATE_PART, 0, 1 }, { 1 - PLATE_PART, 1, 0, 1 } }
local PLATE_LIGHT = 0.6
Native.PLATE = PLATE_H

function Native.HasHeadings() return Native.Has(PLATE, STRIPE) end

-- Puts a heading's art behind the top `height` of a frame. kind: 'plate',
-- 'stripe', or nil for none.
function Native.SetHeading(frame, kind, height)
    local art = frame.heading
    if not art and not kind then return end
    if not art then
        art = { plate = {} }
        frame.heading = art
        for index = 1, 3 do
            art.plate[index] = frame:CreateTexture(nil, 'BACKGROUND', nil, -2)
            art.plate[index]:SetAtlas(PLATE)
            art.plate[index]:SetTexCoord(unpack(PLATE_CUTS[index]))
        end
        art.plate[2]:SetPoint('TOPLEFT', art.plate[1], 'TOPRIGHT')
        art.plate[2]:SetPoint('BOTTOMRIGHT', art.plate[3], 'BOTTOMLEFT')
        art.stripe = frame:CreateTexture(nil, 'BACKGROUND', nil, -2)
        art.stripe:SetAtlas(STRIPE)
        art.stripe:SetPoint('TOPLEFT')
        art.stripe:SetPoint('TOPRIGHT')
    end
    for _, texture in ipairs(art.plate) do texture:SetShown(kind == 'plate') end
    art.stripe:SetShown(kind == 'stripe')
    if kind == 'stripe' then
        art.stripe:SetHeight(height)
    elseif kind == 'plate' then
        local scale = height / PLATE_H
        art.plate[1]:SetPoint('TOPLEFT', -PLATE_SIDE, PLATE_TOP * scale)
        art.plate[3]:SetPoint('TOPRIGHT', PLATE_SIDE, PLATE_TOP * scale)
        art.plate[1]:SetSize(PLATE_END * scale, PLATE_ART * scale)
        art.plate[3]:SetSize(PLATE_END * scale, PLATE_ART * scale)
    end
end

-- Lights up a plate that's pointed at, by adding its own art to it once more.
function Native.SetPlateLight(frame, on)
    local art = frame.heading
    if not art or not art.light and not on then return end
    if not art.light then
        art.light = {}
        for index, piece in ipairs(art.plate) do
            local light = frame:CreateTexture(nil, 'BACKGROUND', nil, -1)
            light:SetAtlas(PLATE)
            light:SetTexCoord(unpack(PLATE_CUTS[index]))
            light:SetAllPoints(piece)
            light:SetBlendMode('ADD')
            light:SetAlpha(PLATE_LIGHT)
            art.light[index] = light
        end
    end
    for _, light in ipairs(art.light) do light:SetShown(on) end
end

---------------------------------------------------------------- lights
-- What's put on a row that's pointed at or chosen. All of these fade out at their
-- ends. 'row' is the stripe added to itself, so it fits a striped row exactly;
-- the others are from the game's own settings list. 'picked' is cut inside its
-- two bright lines, as picked rows touch.
local LIGHTS = {
    row = { STRIPE, 'ADD', { 0, 1, 0, 1 } },
    item = { 'Options_List_Hover', 'BLEND', { 0, 1, 0, 1 } },
    chosen = { 'Options_List_Active', 'BLEND', { 0, 1, 0, 1 } },
    picked = { 'Options_List_Active', 'BLEND', { 0, 1, 3 / 21, 18 / 21 } },
}
function Native.HasLight(kind) return Native.Has(LIGHTS[kind][1]) end
function Native.SetLight(texture, kind)
    local atlas, blend, cut = unpack(LIGHTS[kind])
    texture:SetAtlas(atlas)
    texture:SetTexCoord(unpack(cut))
    texture:SetBlendMode(blend)
end

function Native.Stripe(parent)
    local texture = parent:CreateTexture(nil, 'BACKGROUND')
    texture:SetAtlas(STRIPE)
    return texture
end

function Native.HasStone() return Native.Has(STONE) end
-- The stone at the top of a window, with a bronze line under it. The caller
-- places stone.fill.
function Native.Stone(frame)
    local stone = { fill = frame:CreateTexture(nil, 'BACKGROUND', nil, -5), line = frame:CreateTexture(nil, 'BACKGROUND', nil, -4) }
    stone.fill:SetAtlas(STONE)
    stone.line:SetColorTexture(0.275, 0.2, 0.122, 1)
    stone.line:SetHeight(1)
    stone.line:SetPoint('TOPLEFT', stone.fill, 'BOTTOMLEFT')
    stone.line:SetPoint('TOPRIGHT', stone.fill, 'BOTTOMRIGHT')
    function stone:SetShown(shown)
        self.fill:SetShown(shown)
        self.line:SetShown(shown)
    end
    return stone
end

---------------------------------------------------------------- tabs
-- The settings window's small tabs. A chosen one is taller, and drops past the
-- line it stands on (TAB_DROP), so it opens onto what's under it.
local TAB_END, TAB_INSET = 7, 2
local TAB_FILL = { rest = { 0.09, 0.06, 0.04, 1 }, hover = { 0.18, 0.13, 0.09, 1 }, chosen = { 0.11, 0.07, 0.05, 1 } }
Native.TAB, Native.TAB_CHOSEN, Native.TAB_DROP = 23, 26, 2

function Native.HasTabs()
    return Native.Has(unpack(TAB.rest)) and Native.Has(unpack(TAB.chosen))
end
-- state: 'rest', 'hover', 'chosen', or nil to take the art off.
function Native.SetTab(button, state)
    local art = button.tabArt
    if not art and not state then return end
    if not art then
        art = { fill = button:CreateTexture(nil, 'BACKGROUND', nil, -2) }
        button.tabArt = art
        art.fill:SetPoint('TOPLEFT', TAB_INSET, -TAB_INSET)
        art.fill:SetPoint('BOTTOMRIGHT', -TAB_INSET, 0)
        for index = 1, 3 do art[index] = button:CreateTexture(nil, 'BACKGROUND', nil, -1) end
        art[1]:SetWidth(TAB_END)
        art[1]:SetPoint('TOPLEFT')
        art[1]:SetPoint('BOTTOMLEFT')
        art[3]:SetWidth(TAB_END)
        art[3]:SetPoint('TOPRIGHT')
        art[3]:SetPoint('BOTTOMRIGHT')
        art[2]:SetPoint('TOPLEFT', art[1], 'TOPRIGHT')
        art[2]:SetPoint('BOTTOMRIGHT', art[3], 'BOTTOMLEFT')
    end
    art.fill:SetShown(state ~= nil)
    for index = 1, 3 do art[index]:SetShown(state ~= nil) end
    if not state then return end
    art.fill:SetColorTexture(unpack(TAB_FILL[state]))
    for index, name in ipairs(state == 'chosen' and TAB.chosen or TAB.rest) do art[index]:SetAtlas(name) end
end

---------------------------------------------------------------- controls
-- Each takes a control SND has just painted and swaps in the game's art, or
-- hands it back.
function Native.HasInput() return Native.Has(unpack(INPUT)) end
function Native.SetInput(input, shown)
    local art = input.nativeArt
    if not art and not shown then return end
    if not art then
        art = {}
        input.nativeArt = art
        for index, name in ipairs(INPUT) do
            art[index] = input:CreateTexture(nil, 'BACKGROUND')
            art[index]:SetAtlas(name)
        end
        art[1]:SetWidth(8)
        art[1]:SetPoint('TOPLEFT')
        art[1]:SetPoint('BOTTOMLEFT')
        art[3]:SetWidth(8)
        art[3]:SetPoint('TOPRIGHT')
        art[3]:SetPoint('BOTTOMRIGHT')
        art[2]:SetPoint('TOPLEFT', art[1], 'TOPRIGHT')
        art[2]:SetPoint('BOTTOMRIGHT', art[3], 'BOTTOMLEFT')
    end
    for _, texture in ipairs(art) do texture:SetShown(shown) end
    if shown then input:SetBackdrop(nil) end
end

function Native.HasCheckbox() return Native.Has(CHECKBOX) end
function Native.SetCheckbox(box, shown)
    if not box.nativeArt and not shown then return end
    if not box.nativeArt then
        box.nativeArt = box:CreateTexture(nil, 'BACKGROUND')
        box.nativeArt:SetAtlas(CHECKBOX)
        box.nativeArt:SetPoint('CENTER')
        box.nativeArt:SetSize(20, 19)
        box.nativeLight = box:CreateTexture(nil, 'BACKGROUND', nil, 1)
        box.nativeLight:SetAtlas(CHECKBOX)
        box.nativeLight:SetAllPoints(box.nativeArt)
        box.nativeLight:SetBlendMode('ADD')
    end
    box.nativeArt:SetShown(shown)
    box.nativeLight:SetShown(shown)
    if not shown then return end
    box.nativeLight:SetAlpha(box.pointedAt and box:IsEnabled() and 1 or 0.55)
    box:SetBackdrop(nil)
end

---------------------------------------------------------------- sliders
-- The settings window's: a rail with pointed ends, a round thumb, and an arrow
-- past each end. The rail is as long as the slider.
local RAIL = { 'Minimal_SliderBar_Left', '_Minimal_SliderBar_Middle', 'Minimal_SliderBar_Right' }
local SLIDER_THUMB = 'Minimal_SliderBar_Button'
local RAIL_END, RAIL_HEIGHT, THUMB_W, THUMB_H = 11, 17, 20, 19
local SLIDER_ARROW = {
    less = { 'Minimal_SliderBar_Button_Left', 11, 19 }, more = { 'Minimal_SliderBar_Button_Right', 9, 18 },
}

function Native.HasSlider()
    return Native.Has(RAIL[1], RAIL[2], RAIL[3], SLIDER_THUMB, SLIDER_ARROW.less[1], SLIDER_ARROW.more[1])
end

-- thumb: the Slider's own texture, which the caller draws in the other skins.
function Native.SetSlider(slider, thumb, shown)
    local rail = slider.nativeRail
    if not rail and not shown then return end
    if not rail then
        rail = {}
        slider.nativeRail = rail
        for index, name in ipairs(RAIL) do
            rail[index] = slider:CreateTexture(nil, 'BACKGROUND')
            setPiece(rail[index], name)
            rail[index]:SetHeight(RAIL_HEIGHT)
        end
        rail[1]:SetWidth(RAIL_END)
        rail[1]:SetPoint('LEFT')
        rail[3]:SetWidth(RAIL_END)
        rail[3]:SetPoint('RIGHT')
        rail[2]:SetPoint('LEFT', rail[1], 'RIGHT')
        rail[2]:SetPoint('RIGHT', rail[3], 'LEFT')
    end
    for _, texture in ipairs(rail) do texture:SetShown(shown) end
    if not shown then return end
    thumb:SetAtlas(SLIDER_THUMB)
    thumb:SetVertexColor(1, 1, 1, 1)
    thumb:SetSize(THUMB_W, THUMB_H)
end

-- which: 'less' or 'more'.
function Native.SetSliderArrow(arrow, which, shown)
    if not arrow.nativeArt and not shown then return end
    if not arrow.nativeArt then
        local name, width, height = unpack(SLIDER_ARROW[which])
        arrow.nativeArt = arrow:CreateTexture(nil, 'ARTWORK')
        arrow.nativeLight = arrow:CreateTexture(nil, 'ARTWORK', nil, 1)
        for _, texture in ipairs({ arrow.nativeArt, arrow.nativeLight }) do
            texture:SetAtlas(name)
            texture:SetPoint('CENTER')
            texture:SetSize(width, height)
        end
        arrow.nativeLight:SetBlendMode('ADD')
        arrow.nativeLight:SetAlpha(0.6)
    end
    local enabled = arrow:IsEnabled()
    arrow.nativeArt:SetShown(shown)
    arrow.nativeLight:SetShown(shown and enabled and (arrow.pointedAt or arrow.pressed) and true or false)
    arrow.nativeArt:SetDesaturated(not enabled)
    arrow.nativeArt:SetAlpha(enabled and 1 or 0.45)
end

---------------------------------------------------------------- progress bars
-- The character panel's stat bar: a frame whose ends keep their shape, with the
-- fill inside it, cut off where the progress ends. Measured in the frame's art:
-- its rim is STAT_SIDE in from the art's sides and goes from STAT_TOP to STAT_BOTTOM.
local STAT_BAR, STAT_FILL = 'common-stat-bar-BG', 'common-stat-bar-white'
local STAT_W, STAT_H, STAT_LEFT, STAT_RIGHT = 67, 29, 29, 14
local STAT_SIDE, STAT_TOP, STAT_BOTTOM = 3, 3.5, 24
local STAT_FILL_TOP, STAT_FILL_H, STAT_FILL_INSET = 6, 16, 3
local STAT_COLORS = { going = { 0.9, 0.7, 0 }, met = { 0, 0.6, 0.1 } }

function Native.HasStatBar() return Native.Has(STAT_BAR, STAT_FILL) end

function Native.StatBar(parent)
    local bar = { frame = {}, fill = parent:CreateTexture(nil, 'ARTWORK', nil, 2) }
    for index, cut in ipairs({ { 0, STAT_LEFT }, { STAT_LEFT, STAT_W - STAT_RIGHT }, { STAT_W - STAT_RIGHT, STAT_W } }) do
        local texture = parent:CreateTexture(nil, 'ARTWORK', nil, 1)
        texture:SetAtlas(STAT_BAR)
        texture:SetTexCoord(cut[1] / STAT_W, cut[2] / STAT_W, 0, 1)
        bar.frame[index] = texture
    end
    bar.frame[2]:SetPoint('TOPLEFT', bar.frame[1], 'TOPRIGHT')
    bar.frame[2]:SetPoint('BOTTOMRIGHT', bar.frame[3], 'BOTTOMLEFT')
    bar.fill:SetAtlas(STAT_FILL)
    return bar
end

-- How tall a bar looks for a text size, rim to rim.
local function statScale(textSize) return 1 + math.max(0, textSize - 13) * 9 / 7 / STAT_H end
function Native.StatBarHeight(textSize) return (STAT_BOTTOM - STAT_TOP) * statScale(textSize) end

-- x, y and width are the rim's. Returns how far under y the fill's middle is.
function Native.PlaceStatBar(bar, x, y, width, textSize, fraction)
    local scale = statScale(textSize)
    local top, height = y - STAT_TOP * scale, STAT_H * scale
    bar.frame[1]:ClearAllPoints()
    bar.frame[1]:SetPoint('TOPLEFT', x - STAT_SIDE, -top)
    bar.frame[1]:SetSize(STAT_LEFT, height)
    bar.frame[3]:ClearAllPoints()
    bar.frame[3]:SetPoint('TOPLEFT', x + width + STAT_SIDE - STAT_RIGHT, -top)
    bar.frame[3]:SetSize(STAT_RIGHT, height)
    for _, texture in ipairs(bar.frame) do texture:Show() end
    local part = math.min(1, fraction)
    bar.fill:ClearAllPoints()
    bar.fill:SetPoint('TOPLEFT', x + STAT_FILL_INSET, -(top + STAT_FILL_TOP * scale))
    bar.fill:SetSize(math.max(1, (width - STAT_FILL_INSET * 2) * part), STAT_FILL_H * scale)
    bar.fill:SetTexCoord(0, math.max(0.01, part), 0, 1)
    bar.fill:SetVertexColor(unpack(fraction >= 1 and STAT_COLORS.met or STAT_COLORS.going))
    bar.fill:SetShown(fraction > 0)
    return (STAT_FILL_TOP + STAT_FILL_H / 2 - STAT_TOP) * scale
end

function Native.HideStatBar(bar)
    for _, texture in ipairs(bar.frame) do texture:Hide() end
    bar.fill:Hide()
end

---------------------------------------------------------------- the scrollbar
-- The Reputation window's: an arrow at each end, a track with rounded ends
-- between them, and a thumb as long as the part of the page on show. The bar is
-- a Slider and covers only the track, so its thumb travels the right distance.
local BAR_WIDTH, BAR_CAP, ARROW_WIDTH, ARROW_HEIGHT, ARROW_ROOM = 8, 8, 17, 11, 19
local THUMB_MIN, THUMB_MIDDLE = 23, 715
-- Shorter than this, the arrows would leave the thumb nowhere to go.
local ARROWS_FROM = ARROW_ROOM * 2 + THUMB_MIN * 2
-- From the page to the track, and to the arrows' far side.
Native.BAR_X, Native.BAR_ROOM = 3 + (ARROW_WIDTH - BAR_WIDTH) / 2, 3 + ARROW_WIDTH

function Native.HasScrollbar()
    for _, part in ipairs(THUMB) do
        if not Native.Has(part, part .. '-over', part .. '-down') then return false end
    end
    for _, arrow in pairs(ARROW) do
        if not Native.Has(arrow, arrow .. '-over', arrow .. '-down') then return false end
    end
    return Native.Has(unpack(TRACK))
end

-- Two caps and a middle between them, along the height of `on`.
local function column(bar, layer, names, on)
    local parts = {}
    for index, name in ipairs(names) do
        parts[index] = bar:CreateTexture(nil, layer)
        setPiece(parts[index], name)
    end
    parts[1]:SetSize(BAR_WIDTH, BAR_CAP)
    parts[1]:SetPoint('TOPLEFT', on, 'TOPLEFT')
    parts[3]:SetSize(BAR_WIDTH, BAR_CAP)
    parts[3]:SetPoint('BOTTOMLEFT', on, 'BOTTOMLEFT')
    parts[2]:SetPoint('TOPLEFT', parts[1], 'BOTTOMLEFT')
    parts[2]:SetPoint('BOTTOMRIGHT', parts[3], 'TOPRIGHT')
    return parts
end

local function stateOf(control) return control.pressed and '-down' or control.pointedAt and '-over' or '' end

local function paintArrow(arrow)
    local enabled = arrow:IsEnabled()
    local name = ARROW[arrow.edge] .. (enabled and stateOf(arrow) or '')
    if arrow.atlas ~= name then
        arrow.atlas = name
        arrow.art:SetAtlas(name)
    end
    arrow.art:SetDesaturated(not enabled)
end

local function newArrow(bar, edge)
    local arrow = CreateFrame('Button', nil, bar)
    arrow.edge = edge
    arrow:SetSize(ARROW_WIDTH, ARROW_HEIGHT)
    if edge == 'top' then
        arrow:SetPoint('TOP', bar, 'TOP', 0, ARROW_ROOM)
    else
        arrow:SetPoint('BOTTOM', bar, 'BOTTOM', 0, -ARROW_ROOM)
    end
    arrow.art = arrow:CreateTexture(nil, 'ARTWORK')
    arrow.art:SetAllPoints()
    arrow.Paint = paintArrow
    paintArrow(arrow)
    return arrow
end

-- Draws the scrollbar on a Slider, or takes it off. thumb: the Slider's own,
-- which stays as the unseen handle the art follows.
function Native.SetScrollbar(bar, thumb, shown)
    local art = bar.nativeArt
    if not art and not shown then return end
    if not art then
        art = { track = column(bar, 'BACKGROUND', TRACK, bar), thumb = column(bar, 'ARTWORK', THUMB, thumb) }
        art.up, art.down = newArrow(bar, 'top'), newArrow(bar, 'bottom')
        bar.nativeArt = art
    end
    for index = 1, 3 do
        art.track[index]:SetShown(shown)
        art.thumb[index]:SetShown(shown)
    end
    if shown then
        bar:SetBackdrop(nil)
        thumb:SetColorTexture(1, 1, 1, 0)
        thumb:SetVertexColor(1, 1, 1, 0)
        for index, name in ipairs(THUMB) do art.thumb[index]:SetAtlas(name .. stateOf(bar)) end
        art.thumb[2]:SetTexCoord(0, 1, 0, art.cut or 1)
    elseif art.shown then
        thumb:SetColorTexture(1, 1, 1, 1)
        art.up:Hide()
        art.down:Hide()
    end
    art.shown = shown
end

-- Sizes the thumb for a page `content` tall seen through `view`, and shows the
-- arrows where there's room. Returns how far in from each end the bar goes.
function Native.FitScrollbar(bar, thumb, view, content)
    local art = bar.nativeArt
    local arrows = view >= ARROWS_FROM
    local inset = arrows and ARROW_ROOM or 0
    local track = math.max(1, view - inset * 2)
    local height = math.min(track, math.max(THUMB_MIN, track * math.min(1, view / math.max(1, content))))
    thumb:SetHeight(height)
    -- The middle's top part, as in Blizzard's MinimalScrollBar.lua, so its grain isn't squashed.
    art.cut = math.min(1, math.max(1, height - BAR_CAP * 2) / THUMB_MIDDLE)
    art.thumb[2]:SetTexCoord(0, 1, 0, art.cut)
    art.up:SetShown(arrows)
    art.down:SetShown(arrows)
    return inset
end

-- An arrow with nowhere further to go is gray.
function Native.PaintArrows(bar)
    local art, value = bar.nativeArt, bar:GetValue()
    local low, high = bar:GetMinMaxValues()
    art.up:SetEnabled(value > low + 0.5)
    art.down:SetEnabled(value < high - 0.5)
    paintArrow(art.up)
    paintArrow(art.down)
end
