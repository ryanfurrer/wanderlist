-- A client that measures text with the real widths of the game's letters, for tests and
-- drawings where it matters what fits. Returns what layout.lua and draw.lua share.
local Windows = dofile('tests/windows.lua')
-- How wide the game's font (Friz Quadrata) draws each character from space to ~, and how
-- tall a line is, as parts of the text size. Read from the font's own tables.
local Letters = { line = 1.215, widths = {
    0.261, 0.426, 0.640, 0.640, 0.556, 0.738, 0.852, 0.426, 0.322, 0.325, 0.640, 0.640, 0.257, 0.393, 0.257, 0.430,
    0.640, 0.640, 0.640, 0.640, 0.640, 0.640, 0.640, 0.640, 0.640, 0.640, 0.257, 0.257, 0.521, 0.640, 0.521, 0.532,
    0.889, 0.767, 0.633, 0.670, 0.743, 0.550, 0.469, 0.793, 0.791, 0.304, 0.290, 0.657, 0.552, 1.003, 0.788, 0.856,
    0.577, 0.855, 0.633, 0.580, 0.538, 0.752, 0.655, 1.002, 0.722, 0.638, 0.654, 0.333, 0.374, 0.328, 0.521, 0.521,
    0.521, 0.545, 0.588, 0.521, 0.624, 0.582, 0.333, 0.619, 0.589, 0.256, 0.254, 0.528, 0.252, 0.926, 0.593, 0.631,
    0.627, 0.625, 0.349, 0.467, 0.347, 0.589, 0.568, 0.833, 0.552, 0.561, 0.517, 0.333, 0.521, 0.333, 0.695,
} }

local function fontSize(text) return tonumber(text.fontSize) or 13 end
local function widthOf(words, size)
    local width = 0
    for character in words:gmatch('[%z\1-\127\194-\244][\128-\191]*') do width = width + (Letters.widths[character:byte() - 31] or 0.6) end
    return width * size
end
-- What's drawn of a text: its codes for color are gone, and a picture is two letters wide.
local function plain(text) return ((text.text or ''):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''):gsub('|[TA].-|[ta]', 'MM')) end
local function textWidth(text) return widthOf(plain(text), fontSize(text)) end
local function linesIn(text, room)
    local size = fontSize(text)
    if text.wordWrap == false then return { { plain(text), textWidth(text) } } end
    local lines, space = {}, widthOf(' ', size)
    if plain(text) == '' then return lines end
    for paragraph in (plain(text):gsub('|n', '\n') .. '\n'):gmatch('(.-)\n') do
        local last
        for word in paragraph:gmatch('%S+') do
            local width = widthOf(word, size)
            if last and last[2] + space + width <= room + 0.01 then
                last[1], last[2] = last[1] .. ' ' .. word, last[2] + space + width
            else
                last = { word, width }
                lines[#lines + 1] = last
            end
        end
        if not last then lines[#lines + 1] = { '', 0 } end
    end
    return lines
end

local function newClient(skin, size)
    local client = Windows.newClient(skin, function(methods, root)
        local create = methods.CreateFontString
        function methods:CreateFontString(...)
            local text = create(self, ...)
            text.width = 0
            return text
        end
        local measuring = {}
        local function anchoredWidth(object)
            if measuring[object] then return nil end
            local left, right = object.fills ~= nil, object.fills ~= nil
            for point in pairs(object.anchors or {}) do
                left, right = left or point:find('LEFT') ~= nil, right or point:find('RIGHT') ~= nil
            end
            if not (left and right) then return nil end
            measuring[object] = true
            local at = Windows.placer(root, root)(object)
            measuring[object] = nil
            return at[3] - at[1]
        end
        local function room(text) return anchoredWidth(text) or text.width > 0 and text.width or math.huge end
        local width = methods.GetWidth
        function methods:GetWidth() return anchoredWidth(self) or width(self) end
        function methods:GetUnboundedStringWidth() return textWidth(self) end
        function methods:GetStringWidth()
            local widest = 0
            for _, line in ipairs(linesIn(self, room(self))) do widest = math.max(widest, line[2]) end
            return widest
        end
        function methods:GetStringHeight()
            return fontSize(self) * Letters.line * math.max(1, #linesIn(self, room(self)))
        end
    end)
    -- What's near the end of a list fades by where the client put it, which isn't known here.
    assert(client.ns.app:SetMany({ fontSize = size, listScrollFade = false }))
    client.settle()
    return client
end

-- The sizes a window is looked at in: { name, width, height }.
local SCREEN = { 1280, 720 }
local function sizesOf(frame)
    local sizes = { { 'default', frame:GetWidth(), frame:GetHeight() } }
    if frame.sizeLimits then
        local low, high = unpack(frame.sizeLimits)
        sizes[2] = { 'narrowest', low[1], low[2] }
        sizes[3] = { 'widest', math.min(high[1], SCREEN[1]), math.min(high[2], SCREEN[2]) }
    end
    return sizes
end
-- As the size a player left it at, through the settings that keep it. Settings itself
-- only reads those when it opens, so it's dragged there.
local function resize(client, frame, size)
    if not frame.sizeLimits then return end
    assert(client.ns.app:SetMany({ [frame.widthKey] = size[2], [frame.heightKey] = size[3] }))
    client.settle()
    if frame:GetWidth() ~= size[2] or frame:GetHeight() ~= size[3] then frame:SetSize(size[2], size[3]) end
    client.settle()
    assert(frame:GetWidth() == size[2] and frame:GetHeight() == size[3], 'the window took its new size')
end

return { newClient = newClient, textWidth = textWidth, linesIn = linesIn, fontSize = fontSize, line = Letters.line, sizesOf = sizesOf, resize = resize, Windows = Windows }
