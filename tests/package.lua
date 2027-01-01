-- Whether everything the add-on needs would be in the download: each file the TOC
-- loads, and each picture of ours that a window, the minimap button or the code asks for.
-- The download is made from what's in git, so a new file that isn't added yet fails.
-- Run from the repository root: lua tests/package.lua
-- tools/test.py sets GIT_FILES, because the Lua it runs can't start git.
local Windows = dofile('tests/windows.lua')

local function gitFiles()
    local pipe = assert(io.popen('git ls-files Wanderlist'))
    local list = pipe:read('*a')
    pipe:close()
    return list
end
local tracked = {}
for path in (GIT_FILES or gitFiles()):gmatch('[^\r\n]+') do tracked[path] = true end
assert(next(tracked), 'git lists no files: run this inside the repository')

local leftOut, ignoring = {}, false
for line in io.lines('.pkgmeta') do
    if line:match('^%S') and not line:match('^#') then ignoring = line:match('^ignore:') ~= nil end
    local path = ignoring and line:match('^%s+%-%s+(.-)%s*$')
    if path then leftOut[#leftOut + 1] = path end
end
local function isLeftOut(path)
    for _, start in ipairs(leftOut) do
        if path == start or path:sub(1, #start + 1) == start .. '/' then return true end
    end
    return false
end
local function exists(path)
    local file = io.open(path, 'rb')
    if file then file:close() end
    return file ~= nil
end

local problems, count = {}, 0
local function need(path, by)
    count = count + 1
    if not exists(path) then
        problems[#problems + 1] = path .. " doesn't exist, and " .. by .. ' asks for it'
    elseif not tracked[path] then
        problems[#problems + 1] = path .. " isn't in git yet, so the download wouldn't have it (git add it)"
    elseif isLeftOut(path) then
        problems[#problems + 1] = path .. ' is left out by .pkgmeta'
    end
end

local PICTURE = 'Interface[\\/]+AddOns[\\/]+Wanderlist[\\/]+(.+)$'
local pictures = {}
local function notePicture(name, by)
    name = name:gsub('\\+', '/')
    if not name:find('%.%a+$') then name = name .. '.tga' end
    pictures['Wanderlist/' .. name] = pictures['Wanderlist/' .. name] or by
end

local needListedIn
function needListedIn(file)
    if not file:find('%.xml$') or not exists(file) then return end
    local source = assert(io.open(file, 'rb'))
    local text = source:read('*a')
    source:close()
    for listed in text:gmatch('<%a+%s+file="([^"]+)"') do
        listed = file:match('^(.*/)') .. listed:gsub('\\', '/')
        need(listed, file)
        needListedIn(listed)
    end
end

need('Wanderlist/Bindings.xml', 'the game')
local sources = { 'Wanderlist/Wanderlist.toc' }
local loaded = {}
for line in io.lines('Wanderlist/Wanderlist.toc') do
    line = line:gsub('\r', '')
    local file = line:match('^[^#].*%.%a+$')
    if file then
        file = 'Wanderlist/' .. file:gsub('\\', '/')
        loaded[file] = true
        need(file, 'the TOC')
        needListedIn(file)
        if file:find('%.lua$') then sources[#sources + 1] = file end
    end
end
for path in pairs(tracked) do
    if path:find('%.lua$') and not path:find('^Wanderlist/Libs/') and not loaded[path] then
        problems[#problems + 1] = path .. " isn't in the TOC, so the game never loads it"
    end
end

-- A whole path in the code. One that's put together as it runs is found in the windows.
for _, source in ipairs(sources) do
    for line in io.lines(source) do
        for path in line:gmatch("Interface\\+AddOns\\+Wanderlist\\+Media\\+[%w_%.]+") do notePicture(path:match(PICTURE), source) end
    end
end
for _, skin in ipairs({ 'forever', 'minimal' }) do
    for _, window in ipairs(Windows.WINDOWS) do
        local client = Windows.newClient(skin)
        Windows.open(client, window)
        for _, object in ipairs(client.W.frames) do
            for _, key in ipairs({ 'texture', 'normalTexture', 'pushedTexture', 'highlight' }) do
                local picture = type(object[key]) == 'string' and object[key]:match(PICTURE)
                if picture then notePicture(picture, window.name .. ' in ' .. skin) end
            end
        end
    end
end
for path, by in pairs(pictures) do need(path, by) end

table.sort(problems)
for _, problem in ipairs(problems) do print('FAIL ' .. problem) end
if #problems > 0 then error(#problems .. ' files missing from the download', 0) end
print(count .. ' files the add-on needs are in the download')
