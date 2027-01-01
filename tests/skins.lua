-- Offline skin test: changing the skin must leave every window exactly as it looks
-- in a client that only ever had that skin. Each window is looked at in all the
-- skins, with its controls at rest, pointed at, pressed and disabled, then again
-- after every change from one skin to another, made while it's open and while it's
-- closed. Nothing may be left blank or plain white either,
-- and in Forever nothing may light up as a square box.
-- It compares what Wanderlist asks the client to draw, not the client's drawing.
-- Run from the repository root: lua tests/skins.lua  (or python tools/test.py)
--   lua tests/skins.lua gallery       only the windows named
--   lua tests/skins.lua --part=1/4    a quarter of the windows, to run four at once
local names, PART, PARTS = {}, 1, 1
for _, name in ipairs(arg or {}) do
    local part, parts = name:match('^%-%-part=(%d+)/(%d+)$')
    if part then PART, PARTS = tonumber(part), tonumber(parts) else names[#names + 1] = name end
end
assert(PART >= 1 and PART <= PARTS, 'no such part')

local Windows = dofile('tests/windows.lua')
local newClient, open, close, placer = Windows.newClient, Windows.open, Windows.close, Windows.placer
local showing = Windows.showing

---------------------------------------------------------------- what's drawn
local function words(value)
    if type(value) == 'number' then return string.format('%.3g', value) end
    if type(value) ~= 'table' then return tostring(value) end
    if value.r then value = { value.r, value.g, value.b, value.a } end
    local parts = {}
    for index = 1, #value do parts[index] = words(value[index]) end
    return '(' .. table.concat(parts, ' ') .. ')'
end
local LOOKS = {
    Texture = {
        'layer', 'subLevel', 'atlas', 'texture', 'color', 'tint', 'alpha', 'gradient', 'texCoord', 'slice', 'sliceMode',
        'blendMode', 'desaturated', 'horizTile', 'vertTile', 'wrap', 'rotation',
    },
    FontString = { 'text', 'font', 'fontSize', 'flags', 'textColor', 'shadow', 'shadowOffset', 'alpha', 'justifyH', 'justifyV', 'wordWrap' },
    frame = {
        'alpha', 'enabled', 'text', 'font', 'fontSize', 'textColor', 'background', 'border', 'hitInsets', 'level', 'strata', 'checked',
        'minimum', 'maximum', 'value', 'scale', 'clipsChildren', 'mouseEnabled', 'textInsets',
    },
}
local WHITE = 'Interface\\Buttons\\WHITE8X8'
local function whole(color, least) return color and (color[1] + color[2] + color[3]) / 3 > 0.9 and (color[4] or 1) >= least end
-- What the game would show as an empty or plain white box.
local function unfinished(object, at)
    if object.object == 'Texture' then
        if not (object.atlas or object.texture or object.color) then return 'nothing to draw' end
        local big = at[3] - at[1] > 4 and at[4] - at[2] > 4
        if big and whole(object.color, 1) and not object.gradient and object:GetAlpha() > 0.9 and (not object.tint or whole(object.tint, 0)) then
            return 'plain white'
        end
    elseif object.backdrop and object.backdrop.bgFile == WHITE and whole(object.background, 0.9) then
        return 'a plain white background'
    end
end

local problems, shown = 0, 0
local function problem(...)
    problems = problems + 1
    if shown < 40 then
        shown = shown + 1
        print('FAIL ' .. table.concat({ ... }, ' '))
    end
end

-- One line for each thing in sight. It says where the thing is, not which of its
-- siblings it is: rows are reused, in any order.
local function look(object, place, path, lines, where)
    if not object.shown or object.object == 'Texture' and object:GetAlpha() == 0 then return lines end
    local at = place(object)
    local parts = { path, string.format('at %.2f %.2f %.2f %.2f', unpack(at)) }
    for _, key in ipairs(LOOKS[object.object] or LOOKS.frame) do
        local value = object[key]
        if key == 'alpha' then value = value or 1 end
        if key == 'level' then value = object:GetFrameLevel() end
        if type(value) ~= 'function' and value ~= nil and value ~= '' then parts[#parts + 1] = key .. '=' .. words(value) end
    end
    if object.backdrop then
        parts[#parts + 1] = 'backdrop=' .. words({ object.backdrop.bgFile or '-', object.backdrop.edgeFile or '-', object.backdrop.edgeSize })
    end
    lines[#lines + 1] = table.concat(parts, ' ')
    local wrong = unfinished(object, at)
    if wrong then problem(where .. ':', path, 'is', wrong) end
    for _, child in ipairs(object.children) do look(child, place, path .. '/' .. child.object, lines, where) end
    return lines
end

local function eachControl(object, visit)
    if not object.shown then return end
    if object.object ~= 'Frame' and object.scripts.OnEnter then visit(object) end
    for _, child in ipairs(object.children) do eachControl(child, visit) end
end
-- The flat, square-cornered boxes in sight.
local function boxes(object, found)
    if not object.shown then return found end
    if object.object == 'Texture' and object.color and object:GetAlpha() > 0 and (object.color[4] or 1) > 0 then found[object] = true end
    for _, child in ipairs(object.children) do boxes(child, found) end
    return found
end
-- The window, then each of its controls pointed at, pressed, left alone and disabled.
local function lookAll(client, frame, where)
    -- Like the client: an error stops that script, and is reported.
    local function run(object, event, ...)
        if not object.scripts[event] then return end
        local ok, err = pcall(object.scripts[event], object, ...)
        if not ok then table.insert(client.W.errors, err) end
    end
    local lines = look(frame, placer(client.root, frame), 'window', {}, where)
    local controls, kept = {}, {}
    eachControl(frame, function(control)
        controls[#controls + 1] = control
        if control.object == 'Slider' then kept[control] = control:GetValue() end
    end)
    for _, control in ipairs(controls) do
        local resting = boxes(frame, {})
        local function now(what)
            look(control, placer(client.root, frame), control.object .. ' ' .. what, lines, where)
            if client.ns.app:Get('theme') ~= 'forever' or what == 'left' or what == 'disabled' then return end
            for box in pairs(boxes(frame, {})) do
                if not resting[box] then problem(where .. ':', control.object, what, "lights a square box, not the game's art") break end
            end
        end
        control.mouseOver = true
        run(control, 'OnEnter')
        now('pointed at')
        if control.object == 'Button' and control.scripts.OnMouseUp then
            run(control, 'OnMouseDown', 'LeftButton')
            now('pressed')
            run(control, 'OnMouseUp', 'LeftButton')
        end
        control.mouseOver = false
        run(control, 'OnLeave')
        now('left')
        if control:IsEnabled() and control.scripts.OnDisable then
            control.enabled = false
            run(control, 'OnDisable')
            now('disabled')
            control.enabled = true
            run(control, 'OnEnable')
        end
    end
    for control, value in pairs(kept) do control:SetValue(value) end
    client.settle()
    return lines
end

---------------------------------------------------------------- the test
local SKINS = {}
for id in pairs(newClient('forever').ns.THEMES) do SKINS[#SKINS + 1] = id end
table.sort(SKINS)

-- A walk through the skins that makes every change from one to another once.
local function everyChange()
    local left, stack, walk = {}, { 1 }, {}
    for from = 1, #SKINS do
        left[from] = {}
        for to = 1, #SKINS do if to ~= from then table.insert(left[from], to) end end
    end
    while #stack > 0 do
        local here = stack[#stack]
        if #left[here] > 0 then stack[#stack + 1] = table.remove(left[here]) else table.insert(walk, 1, SKINS[table.remove(stack)]) end
    end
    return walk
end

-- The first line each look has and the other doesn't.
local function difference(fresh, changed)
    local function extra(from, other)
        local left = {}
        for _, line in ipairs(other) do left[line] = (left[line] or 0) + 1 end
        for _, line in ipairs(from) do
            if (left[line] or 0) == 0 then return line end
            left[line] = left[line] - 1
        end
    end
    local was, is = extra(fresh, changed), extra(changed, fresh)
    if was or is then return was or 'nothing', is or 'nothing' end
end

local function check(window)
    -- Looking moves things too (the last row pointed at stays picked), so every
    -- comparison is with a window that has been looked at as often: twice or more.
    local fresh = {}
    for _, skin in ipairs(SKINS) do
        local client = newClient(skin)
        lookAll(client, open(client, window), window.name .. ' in ' .. skin)
        local still = lookAll(client, showing(client, window), window.name .. ' in ' .. skin)
        close(client, window)
        fresh[skin] = { open = still, closed = lookAll(client, open(client, window), window.name .. ' in ' .. skin) }
    end
    local walk = everyChange()
    for _, during in ipairs({ 'open', 'closed' }) do
        local client = newClient(walk[1])
        -- Settings is where a skin is picked, so it's there for every change.
        client.ns.options:Open('look')
        client.settle()
        lookAll(client, open(client, window), window.name)
        for step = 2, #walk do
            local from, to = walk[step - 1], walk[step]
            local where = string.format('%s, %s while it went from %s to %s', window.name, during, from, to)
            if during == 'closed' then close(client, window) end
            assert(client.ns.app:Set('theme', to))
            client.settle()
            if during == 'closed' then open(client, window) end
            local was, is = difference(fresh[to][during], lookAll(client, showing(client, window), where))
            if was then problem(where .. '\n  only ever ' .. to .. ': ' .. was .. '\n  after the change: ' .. is) end
        end
        for _, err in ipairs(client.W.errors) do problem(window.name .. ', error: ' .. tostring(err):match('^[^\n]*')) end
    end
end

local checked = 0
for index, window in ipairs(Windows.named(names)) do
    if (index - 1) % PARTS == PART - 1 then
        local before = problems
        check(window)
        checked = checked + 1
        if problems == before then print('PASS ' .. window.name .. ' looks the same after every change of skin') end
    end
end
if problems > 0 then error(problems .. ' skin problems', 0) end
assert(checked > 0, 'no windows in this part')
print(checked .. ' windows checked in ' .. #SKINS .. ' skins')
