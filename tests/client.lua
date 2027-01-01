-- The game client's objects, for tests: SND's fixture, closer to the client where
-- Wanderlist depends on it. Returns the fixture and the methods its objects share.
local W = dofile('Wanderlist/Libs/SomethingNeedDoing/tests/wow.lua')

local methods = getmetatable(CreateFrame('Frame')).__index
function methods:SetToplevel() end
function methods:SetMaxLetters(value) self.maxLetters = value end
function methods:GetCenter() return 640, 360 end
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
function methods:SetResizable(value) self.resizable = value end
function methods:SetResizeBounds(...) self.resizeBounds = { ... } end
function methods:StartSizing(corner) self.sizingFrom = corner end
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
function methods:SetAllPoints(other) self.all = other or self.parent end
function methods:SetFrameStrata(strata) self.strata = strata end
function methods:GetFrameStrata() return self.strata or 'MEDIUM' end

-- What a texture shows is its last atlas, file or color; a vertex color or a
-- gradient stays on it until another replaces it. Its alpha is its vertex color's.
local function show(texture, atlas, file, color)
    texture.atlas, texture.texture, texture.color = atlas, file, color
end
function methods:SetAtlas(atlas) show(self, atlas); self.texCoord = nil end
function methods:SetTexture(file) show(self, nil, file) end
function methods:SetColorTexture(...) show(self, nil, nil, { ... }) end
function methods:SetTexCoord(...) self.texCoord = { ... } end
function methods:SetTextureSliceMargins(...) self.slice = { ... } end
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
    [only('Slider')] = { 'SetValue', 'GetValue', 'SetMinMaxValues', 'GetMinMaxValues', 'SetThumbTexture' },
    [only('Texture')] = {
        'SetAtlas', 'SetTexture', 'SetColorTexture', 'SetTexCoord', 'SetTextureSliceMargins', 'SetGradient',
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
    '^checkbox%-minimal$', '^Options_Tab_', '^!?minimal%-scrollbar%-', '^common%-stat%-bar%-', '^checkmark%-minimal$',
}
C_Texture = {
    GetAtlasInfo = function(name)
        for _, pattern in ipairs(GAME_ART) do
            if name:find(pattern) then return { width = 20, height = 20, tilesHorizontally = name:find('^_') ~= nil, tilesVertically = name:find('^!') ~= nil } end
        end
        if name:find('^uitools%-icon%-') or name:find('^common%-button%-tertiary%-') or name:find('^ui%-dialogbox%-button%-')
            or name == 'options_list_hover' or name == 'UI-QuestPoi-OuterGlow' or name == 'questnormal'
            or name == 'common-search-magnifyingglass' then
            return { width = 20, height = 20 }
        end
    end,
}

return W, methods
