-- The game client's objects, for tests: SND's fixture, closer to the client where
-- Wanderlist depends on it. Returns the fixture and the methods its objects share.
local W = dofile('Wanderlist/Libs/SomethingNeedDoing/tests/wow.lua')

local methods = getmetatable(CreateFrame('Frame')).__index
function methods:SetToplevel() end
function methods:SetMaxLetters(value) self.maxLetters = value end
-- A frame on the screen is where its one anchor to it says, in its own scale. The
-- fixture doesn't work out the others.
local AT = { LEFT = 0, RIGHT = 1, BOTTOM = 0, TOP = 1 }
local function part(point, low, high)
    return point:find(low) and AT[low] or point:find(high) and AT[high] or 0.5
end
local function corner(self)
    local point, relative, relativePoint, x, y = unpack(self.points or {})
    if relative ~= UIParent or not y then return nil end
    local ratio = UIParent:GetEffectiveScale() / self:GetEffectiveScale()
    return UIParent:GetWidth() * ratio * part(relativePoint, 'LEFT', 'RIGHT') + x - self:GetWidth() * part(point, 'LEFT', 'RIGHT'),
        UIParent:GetHeight() * ratio * part(relativePoint, 'BOTTOM', 'TOP') + y - self:GetHeight() * part(point, 'BOTTOM', 'TOP')
end
local fixtureLeft, fixtureBottom = methods.GetLeft, methods.GetBottom
function methods:GetLeft() return corner(self) or fixtureLeft(self) end
function methods:GetBottom() return select(2, corner(self)) or fixtureBottom(self) end
function methods:GetTop() return self:GetBottom() and self:GetBottom() + self:GetHeight() end
function methods:GetCenter()
    local left, bottom = corner(self)
    if left then return left + self:GetWidth() / 2, bottom + self:GetHeight() / 2 end
    if self == UIParent then return self:GetWidth() / 2, self:GetHeight() / 2 end
    return 640, 360
end
function methods:GetMinMaxValues() return self.minimum or 0, self.maximum or 0 end
function methods:HighlightText() end
function methods:SetCursorPosition() end
function methods:SetAltArrowKeyMode() end
function methods:IsMouseOver() return self.mouseOver == true end
function methods:SetHighlightTexture(value) self.highlight = value end
function methods:SetClipsChildren(value) self.clipsChildren = value end
function methods:SetParent(parent)
    for index, child in ipairs(self.parent and self.parent.children or {}) do
        if child == self then table.remove(self.parent.children, index) break end
    end
    self.parent = parent
    table.insert(parent.children, self)
end
function methods:SetFrameLevel(value) self.level = value end
function methods:GetFrameLevel() return self.level or self.parent and self.parent:GetFrameLevel() + 1 or 0 end
function methods:SetNormalTexture(value) self.normalTexture = value end
function methods:SetPushedTexture(value) self.pushedTexture = value end
-- With several anchors, each in the client's full form: point, frame, point, x, y.
function methods:GetNumPoints()
    local count = 0
    for _ in pairs(self.anchors or {}) do count = count + 1 end
    return count
end
function methods:GetPoint(index)
    if not index or self:GetNumPoints() < 2 then return unpack(self.points or {}) end
    local names = {}
    for name in pairs(self.anchors) do names[#names + 1] = name end
    table.sort(names)
    local at = self.anchors[names[index]]
    if type(at[2]) == 'number' then return at[1], self.parent, at[1], at[2], at[3] end
    return unpack(at)
end
function methods:GetVerticalScroll() return self.offset or 0 end
-- MenuTemplates.lua: the dropdown template's OnLoad sets the text translator
-- the game's menu code calls on every selection.
WowStyle1DropdownMixin = {}
function WowStyle1DropdownMixin.OnLoad(self) self.selectionTranslator = function(selection) return selection.text end end
-- Like the client: a size change runs OnSizeChanged.
local setSize = methods.SetSize
function methods:SetSize(width, height)
    local changed = width ~= self.width or height ~= self.height
    setSize(self, width, height)
    if changed and self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self, width, height) end
end
function methods:SetDesaturated(value) self.desaturated = value end
function methods:SetBlendMode(value) self.blendMode = value end
function methods:SetHorizTile(value) self.horizTile = value end
function methods:SetVertTile(value) self.vertTile = value end
-- The fixture doesn't work out anchored widths, so text fits unless a test says it's `measured`.
function methods:GetUnboundedStringWidth() return self.measured and self:GetStringWidth() or 0 end
function CreateColor(r, g, b, a) return { r = r, g = g, b = b, a = a } end
function methods:GetAlpha() return self.alpha or 1 end
function methods:SetShadowColor(...) self.shadow = { ... } end
function methods:SetShadowOffset(...) self.shadowOffset = { ... } end
function methods:SetWordWrap(value) self.wordWrap = value end
function methods:SetJustifyV(justify) self.justifyV = justify end
function methods:SetTextInsets(...) self.textInsets = { ... } end
-- A font object brings its color and shadow along with its font.
local setFontObject = methods.SetFontObject
function methods:SetFontObject(font)
    setFontObject(self, font)
    self.textColor, self.shadow = font.textColor or self.textColor, font.shadow or self.shadow
end
function methods:SetAllPoints(other) self.fills = other or self.parent end
function methods:SetFrameStrata(strata) self.strata = strata end
function methods:GetFrameStrata() return self.strata or 'MEDIUM' end

-- What a texture shows is its last atlas, file or color. The rest of its state
-- outlives that, until something replaces it: its vertex color or gradient, blend
-- mode, tiling, rotation, desaturation, and
--   its crop: NineSlice.lua sets it before the atlas and counts on it staying. A file
--     put where an atlas was is cut to the atlas's place, until it's given a crop.
--   its fixed corners: an atlas that has its own (sliceData, from the client's
--     UiTextureAtlasElementSliceData) brings them, in the art's own measure. Margins
--     set after the atlas replace them and aren't the same, even with the same
--     numbers: the client then stretched the whole button . A file or
--     color leaves them; Blizzard_NamePlateUnitFrame.lua takes them off by hand.
-- Its alpha is its vertex color's.
local function show(texture, atlas, file, color)
    texture.atlas, texture.texture, texture.color = atlas, file, color
end
function methods:SetAtlas(atlas)
    show(self, atlas)
    if self.texCoord == 'the last atlas' then self.texCoord = nil end
    local own = C_Texture.GetAtlasInfo(atlas)
    own = own and own.sliceData
    if own then
        self.slice = { 'the art', own.marginLeft, own.marginTop, own.marginRight, own.marginBottom }
        self.sliceMode = own.sliceMode
    end
end
function methods:SetTexture(file, wrapAcross, wrapDown)
    if self.atlas and not self.texCoord then self.texCoord = 'the last atlas' end
    show(self, nil, file)
    self.wrap = { wrapAcross or 'CLAMP', wrapDown or 'CLAMP' }
end
function methods:SetColorTexture(...)
    show(self, nil, nil, { ... })
    self.wrap = nil
end
function methods:SetTexCoord(...) self.texCoord = { ... } end
function methods:SetTextureSliceMargins(...) self.slice = { 'by hand', ... } end
function methods:SetTextureSliceMode(mode) self.sliceMode = mode end
function methods:ClearTextureSlice() self.slice, self.sliceMode = nil, nil end
function methods:SetVertexColor(r, g, b, a)
    self.tint, self.alpha, self.gradient = { r, g, b, a }, a or 1, nil
end
function methods:SetGradient(orientation, from, to) self.gradient = { orientation, from, to } end
-- BackdropTemplate: setting the backdrop it already has changes nothing, a new one
-- starts out white, and without one there's nothing to color.
function methods:SetBackdrop(backdrop)
    if backdrop == self.backdrop then return end
    self.backdrop = backdrop
    self.background, self.border = backdrop and { 1, 1, 1, 1 }, backdrop and { 1, 1, 1, 1 }
end
function methods:SetBackdropColor(...) if self.backdrop then self.background = { ... } end end
function methods:SetBackdropBorderColor(...) if self.backdrop then self.border = { ... } end end
function methods:GetBackdropBorderColor() return unpack(self.border or { 0, 0, 0, 1 }) end
function methods:CreateTexture(_, layer, _, sublevel)
    local texture = self:CreateFontString()
    texture.kind, texture.object = 'Texture', 'Texture'
    texture.layer, texture.subLevel = layer or 'ARTWORK', sublevel or 0
    return texture
end

-- Which objects have a method. The fixture gives every object all of them, so
-- calling one the client's lacks would only fail in game.
local function only(...)
    local kinds = {}
    for _, kind in ipairs({ ... }) do kinds[kind] = true end
    return kinds
end
local BACKDROP, CONTROL = {}, only('Button', 'CheckButton', 'DropdownButton', 'EditBox', 'Slider')
local HAS = { SetTextColor = only('FontString', 'EditBox', 'Font'), SetVertexColor = only('Texture', 'FontString') }
for kinds, names in pairs({
    [BACKDROP] = { 'SetBackdrop', 'GetBackdrop', 'SetBackdropColor', 'GetBackdropColor', 'SetBackdropBorderColor', 'GetBackdropBorderColor' },
    [CONTROL] = { 'IsEnabled', 'SetEnabled' },
    [only('CheckButton')] = { 'SetChecked', 'GetChecked', 'SetCheckedTexture', 'SetDisabledCheckedTexture' },
    [only('Slider')] = { 'SetValue', 'GetValue', 'SetMinMaxValues', 'GetMinMaxValues', 'SetThumbTexture', 'SetValueStep', 'SetObeyStepOnDrag' },
    [only('Texture')] = {
        'SetAtlas', 'SetTexture', 'SetColorTexture', 'SetTexCoord', 'SetTextureSliceMargins', 'SetTextureSliceMode',
        'ClearTextureSlice', 'SetGradient', 'SetRotation',
        'SetBlendMode', 'SetDesaturated', 'SetHorizTile', 'SetVertTile',
    },
}) do
    for _, name in ipairs(names) do HAS[name] = kinds end
end
local meta = {
    __index = function(object, name)
        local kinds = HAS[name]
        if kinds == BACKDROP then
            if not (rawget(object, 'template') or ''):find('BackdropTemplate', 1, true) then return nil end
        elseif kinds and not kinds[rawget(object, 'object')] then
            return nil
        end
        return methods[name]
    end,
}
local function asInClient(object)
    object.object = object.kind
    setmetatable(object, meta)
end
local made = W.frames
W.frames = setmetatable({}, {
    __newindex = function(frames, index, object)
        rawset(frames, index, object)
        asInClient(object)
    end,
})
for index, object in ipairs(made) do W.frames[index] = object end

-- The client's icon art: the "uitools" set exists, older fallbacks don't.
function methods:GetObjectType() return self.object end
-- The game's panel art (UI/Native.lua), as named in the client.
local GAME_ART = {
    '^[_!]?UI%-Frame%-Metal%-', '^UI%-Character%-Info%-', '^_?128%-RedButton%-', '^RedButton%-', '^common%-search%-border%-',
    '^checkbox%-minimal$', '^Options_Tab_', '^!?minimal%-scrollbar%-', '^common%-stat%-bar%-', '^_?Minimal_SliderBar_', '^checkmark%-minimal$',
}
-- The ones Wanderlist uses that have fixed corners of their own: left, right (1.60.1.71619).
local CORNERS = {
    ['common-button-tertiary-normal'] = { 9, 9 }, ['common-button-tertiary-hover'] = { 9, 9 },
    ['common-button-tertiary-pressed'] = { 11, 9 }, ['common-button-tertiary-disabled'] = { 9, 9 },
    ['common-stat-bar-BG'] = { 29, 14 },
}
local function sliceData(name)
    local ends = CORNERS[name]
    return ends and { marginLeft = ends[1], marginTop = 0, marginRight = ends[2], marginBottom = 0, sliceMode = 0 } or nil
end
C_Texture = {
    GetAtlasInfo = function(name)
        for _, pattern in ipairs(GAME_ART) do
            if name:find(pattern) then return { width = 20, height = 20, tilesHorizontally = name:find('^_') ~= nil, tilesVertically = name:find('^!') ~= nil, sliceData = sliceData(name) } end
        end
        if name:find('^uitools%-icon%-') or name:find('^common%-button%-tertiary%-') or name:find('^ui%-dialogbox%-button%-')
            or name:find('^Options_List_') or name == 'UI-QuestPoi-OuterGlow' or name == 'questnormal'
            or name == 'common-search-magnifyingglass' then
            return { width = 20, height = 20, sliceData = sliceData(name) }
        end
    end,
}

return W, methods
