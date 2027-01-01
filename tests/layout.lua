-- Offline layout test: every window and state at the smallest, usual and largest text
-- size, and at its narrowest, default and widest. Nothing may leave its window or run
-- into its neighbor, and an outline must fit its control and clear what's around it.
-- It measures what Wanderlist asks the client to draw, with the real widths of the
-- game's letters, not the client's drawing.
-- Run from the repository root: lua tests/layout.lua
--   lua tests/layout.lua form settings-look    only the windows named
--   lua tests/layout.lua --every-skin          all skins, not only Forever and Minimal
local Measured = dofile('tests/measured.lua')
local Windows, newClient, textWidth, fontSize = Measured.Windows, Measured.newClient, Measured.textWidth, Measured.fontSize
local TEXT_SIZES = { 10, 13, 20 }
local ROUNDING = 0.5
local SKINS = { 'forever', 'minimal' }
local names = {}
for _, name in ipairs(arg or {}) do
    if name == '--every-skin' then
        SKINS = {}
        for id in pairs(Windows.newClient('forever').ns.THEMES) do SKINS[#SKINS + 1] = id end
        table.sort(SKINS)
    else
        names[#names + 1] = name
    end
end

---------------------------------------------------------------- measuring
local function isInside(object, ancestor)
    while object do
        if object == ancestor then return true end
        object = object.parent
    end
    return false
end
local function visible(object, found)
    if not object.shown or object.object == 'Texture' and object:GetAlpha() == 0 then return found end
    found[#found + 1] = object
    for _, child in ipairs(object.children) do visible(child, found) end
    return found
end
local function overlap(a, b)
    return { math.max(a[1], b[1]), math.max(a[2], b[2]), math.min(a[3], b[3]), math.min(a[4], b[4]) }
end
local function isEmpty(box) return box[3] <= box[1] or box[4] <= box[2] end
local function gap(a, b) return math.max(b[1] - a[3], a[1] - b[3], b[2] - a[4], a[2] - b[4]) end

-- Where the letters of each line of a text are, not the room it was given: a line has
-- empty space above and below them, as a part of the text size.
local ABOVE = 0.19
local function inked(text, at)
    local boxes, size = {}, fontSize(text)
    local lines, room = Measured.linesIn(text, at[3] - at[1]), at[3] - at[1]
    local height = size * Measured.line
    local top = text.justifyV == 'TOP' and at[2] or (at[2] + at[4] - #lines * height) / 2
    for index, line in ipairs(lines) do
        local width, left = math.min(line[2], room), at[1]
        if text.justifyH == 'CENTER' then left = (at[1] + at[3] - width) / 2 elseif text.justifyH == 'RIGHT' then left = at[3] - width end
        local from = top + (index - 1) * height
        boxes[index] = { left, from + size * ABOVE, left + width, from + height - size * ABOVE }
    end
    return boxes
end

---------------------------------------------------------------- the checks
local CONTROLS = { Button = true, CheckButton = true, DropdownButton = true, EditBox = true, Slider = true }
local function label(object)
    for _, text in ipairs({ object, object.label or false, object.Text or false, object.text or false, object.placeholder or false }) do
        local shown = type(text) == 'table' and text.text
        if type(shown) == 'string' and shown ~= '' then return string.format('%s "%s"', object.object, shown:sub(1, 30)) end
    end
    return object.object
end

local function clipOf(client, place, object)
    local clip = { -math.huge, -math.huge, math.huge, math.huge }
    local parent = object.parent
    while parent and parent ~= client.root do
        if parent.object == 'ScrollFrame' or parent.clipsChildren then clip = overlap(clip, place(parent)) end
        parent = parent.parent
    end
    return clip
end

-- The size grabber's picture is a triangle in its corner.
local GRIP_EMPTY = 4
-- A task's card floats over the window when there's no room beside it, so each is
-- only compared with what's on the same one.
local function layerOf(client, object)
    local card = client.ns.TaskCard.clip
    return card and isInside(object, card) and card or nil
end

local function sights(client, frame)
    local place, found, cut = Windows.placer(client.root, frame), {}, {}
    for _, object in ipairs(visible(frame, {})) do
        local control = CONTROLS[object.object] and object:GetAlpha() > 0
        if control or object.object == 'FontString' then
            local at, clip = place(object), clipOf(client, place, object)
            if object == frame.grip then at = { at[1] + GRIP_EMPTY, at[2] + GRIP_EMPTY, at[3], at[4] } end
            local sideways = 0
            for _, box in ipairs(control and { at } or inked(object, at)) do
                sideways = math.max(sideways, clip[1] - box[1], box[3] - clip[3])
                box = overlap(box, clip)
                if not isEmpty(box) then found[#found + 1] = { object = object, at = box, layer = layerOf(client, object) } end
            end
            if sideways > ROUNDING then cut[#cut + 1] = { object = object, by = sideways } end
        end
    end
    return found, place, cut
end

local function areNeighbors(a, b)
    return a.layer == b.layer and a.object ~= b.object and not isInside(a.object, b.object) and not isInside(b.object, a.object)
end

local function findCollisions(found, report)
    for i, a in ipairs(found) do
        for j = i + 1, #found do
            local b = found[j]
            if areNeighbors(a, b) then
                local distance = gap(a.at, b.at)
                if distance < -ROUNDING then report(string.format('%s runs into %s', label(a.object), label(b.object)), -distance) end
            end
        end
    end
end

-- The side tabs, a task's card and the game's red X hang off the window on purpose.
local function home(client, frame, object)
    if object == frame.close then return nil end
    local card = layerOf(client, object)
    if card then return card end
    for _, tab in ipairs(client.ns.List.tabs or {}) do
        if isInside(object, tab) then return nil end
    end
    return frame
end
local function outside(at, box) return math.max(box[1] - at[1], box[2] - at[2], at[3] - box[3], at[4] - box[4]) end
local function findStrays(client, frame, found, place, report)
    for _, sight in ipairs(found) do
        local window = home(client, frame, sight.object)
        local past = window and outside(sight.at, place(window)) or 0
        if past > ROUNDING then report(label(sight.object) .. " goes past its window's edge", past) end
    end
end

-- The outline made for each piece of the game's art (tools/make-focus-outlines.py).
local OUTLINE_FOR = {
    ['common-search-border'] = 'FocusInput', ['common-button-tertiary'] = 'FocusButton', ['128-RedButton'] = 'FocusRed',
}
-- How far the line in an outline's picture is from the picture's edges: left, top, right, bottom.
local drawn = {}
local function lineIn(name)
    if drawn[name] then return drawn[name] end
    local file = assert(io.open('Wanderlist/Media/' .. name .. '.tga', 'rb'), name .. '.tga is missing')
    local data = file:read('*a')
    file:close()
    local width, height = data:byte(13) + data:byte(14) * 256, data:byte(15) + data:byte(16) * 256
    local left, top, right, bottom = width, height, 0, 0
    for index = 0, width * height - 1 do
        if data:byte(18 + index * 4 + 4) > 127 then
            local x, y = index % width, height - 1 - math.floor(index / width)
            left, top, right, bottom = math.min(left, x), math.min(top, y), math.max(right, x + 1), math.max(bottom, y + 1)
        end
    end
    drawn[name] = { left / width, top / height, 1 - right / width, 1 - bottom / height }
    return drawn[name]
end
local OUTLINE_WIDTH = 32

local function artOf(control)
    for _, object in ipairs(visible(control, {})) do
        for art, outline in pairs(OUTLINE_FOR) do
            if object.atlas and object.atlas:find(art, 1, true) then return outline, art end
        end
    end
end
local function outlineOf(control, place)
    local box, name
    for _, parts in pairs(control.focusRing.outlines or { control.focusRing }) do
        for _, texture in ipairs(parts) do
            if texture:IsVisible() then
                local at = place(texture)
                box = box and { math.min(box[1], at[1]), math.min(box[2], at[2]), math.max(box[3], at[3]), math.max(box[4], at[4]) } or at
                name = texture.texture and tostring(texture.texture):match('(Focus%a+)$') or 'square'
            end
        end
    end
    if name and name ~= 'square' then
        local line, height = lineIn(name), box[4] - box[2]
        box = {
            box[1] + line[1] * OUTLINE_WIDTH, box[2] + line[2] * height, box[3] - line[3] * OUTLINE_WIDTH, box[4] - line[4] * height,
        }
    end
    return box, name
end

local function checkOutline(client, frame, control, report)
    local found, place = sights(client, frame)
    local name = label(control)
    if not control.focusRing then return report(name .. ' has no outline') end
    local line, outline = outlineOf(control, place)
    if not line then return report(name .. ' shows no outline when it has the keyboard') end
    local wanted, art = artOf(control)
    if wanted and outline ~= wanted then report(string.format('%s has a %s outline on %s art', name, outline, art)) end
    local past = outside(line, overlap(place(home(client, frame, control) or frame), clipOf(client, place, control)))
    if past > 0 then report('the outline of ' .. name .. ' is cut off', past) end
    local own = { object = control, layer = layerOf(client, control) }
    for _, sight in ipairs(found) do
        local distance = gap(line, sight.at)
        if distance < 0 and areNeighbors(own, sight) then report('the outline of ' .. name .. ' touches ' .. label(sight.object), -distance) end
    end
end

local function findBadOutlines(client, frame, place, report)
    for _, control in ipairs(visible(frame, {})) do
        local keyboard = control.object == 'EditBox' and not control.owner and control or control.focus
        local reached = CONTROLS[control.object] and type(keyboard) == 'table' and keyboard:IsEnabled() and control:IsEnabled()
        if reached and outside(place(control), clipOf(client, place, control)) <= 0 then
            keyboard:SetFocus()
            client.settle()
            checkOutline(client, frame, control, report)
            keyboard:ClearFocus()
            client.settle()
        end
    end
end

-- A window can be open with nothing of it in sight, and then there's nothing to find wrong.
local function findEmpty(client, frame, found, report)
    for _, area in ipairs(visible(frame, {})) do
        if area.object == 'ScrollFrame' and area.child then
            local filled = false
            for _, sight in ipairs(found) do filled = filled or isInside(sight.object, area.child) end
            if not filled then report('a scroll area shows nothing') end
        end
    end
end

local function inspect(client, frame, report)
    local found, place, cut = sights(client, frame)
    for _, sight in ipairs(cut) do report(label(sight.object) .. ' is cut off at the side of its scroll area', sight.by) end
    findEmpty(client, frame, found, report)
    findCollisions(found, report)
    findStrays(client, frame, found, place, report)
    findBadOutlines(client, frame, place, report)
end

---------------------------------------------------------------- the test
-- Problems that were there before this test, each to be taken out when it's fixed.
local SQUEEZED = {
    '^a scroll area shows nothing$', '^Button runs into Button "Select"$', '"2 to do here" goes past its window\'s edge$',
    '"Select" goes past its window\'s edge$', '"All" goes past its window\'s edge$', '"Shopping" goes past its window\'s edge$',
    '"Farming" goes past its window\'s edge$', '"Repeating" goes past its window\'s edge$',
}
local KNOWN = {
    { window = '^form$', width = 'narrowest', what = SQUEEZED, why = 'the open form needs more height than the smallest list has' },
    { window = '^outlines$', width = 'narrowest', what = SQUEEZED, why = 'the same form' },
    { window = '^gallery$', size = 20, what = { '^FontString "%a+" runs into' }, why = 'a page for building with, not for players' },
}
local function knownReason(window, size, width, what)
    for _, known in ipairs(KNOWN) do
        local same = window:find(known.window) and (known.size or size) == size and (known.width or width) == width
        for _, pattern in ipairs(same and known.what or {}) do
            if what:find(pattern) then return known.why end
        end
    end
end

local looks, problems, known = 0, { count = 0 }, { count = 0 }
local function note(list, line, where)
    if not list[line] then
        list.count = list.count + 1
        list[line] = {}
        list[list.count] = line
    end
    table.insert(list[line], where)
end
local function check(window, skin, size)
    local client = newClient(skin, size)
    local frame = Windows.open(client, window)
    for _, dimensions in ipairs(Measured.sizesOf(frame)) do
        Measured.resize(client, frame, dimensions)
        Windows.showing(client, window)
        looks = looks + 1
        inspect(client, frame, function(what, by)
            local why = knownReason(window.name, size, dimensions[1], what)
            local where = string.format('%s, text %d, %s%s', skin, size, dimensions[1], by and string.format(' (by %.1f)', by) or '')
            note(why and known or problems, window.name .. ': ' .. (why or what), where)
        end)
    end
    for _, err in ipairs(client.W.errors) do note(problems, window.name .. ', error: ' .. tostring(err):match('^[^\n]*'), skin .. ', text ' .. size) end
end

local windows = Windows.named(names)
for _, window in ipairs(windows) do
    for _, skin in ipairs(SKINS) do
        for _, size in ipairs(TEXT_SIZES) do check(window, skin, size) end
    end
end
local function show(word, list)
    for _, line in ipairs(list) do print(string.format('%s %s [%s; %d in all]', word, line, list[line][1], #list[line])) end
end
show('KNOWN', known)
show('FAIL', problems)
if problems.count > 0 then error(problems.count .. ' layout problems', 0) end
print(string.format('%d windows checked %d times: %d skins, %d text sizes, and each width they have', #windows, looks, #SKINS, #TEXT_SIZES))
