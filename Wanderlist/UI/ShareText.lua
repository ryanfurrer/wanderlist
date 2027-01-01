-- Tasks as text, to send to someone and to add from (Core/Share.lua):
--   Export 12 tasks                    [X]     Import tasks                       [X]
--   Press Ctrl+C, then paste it in...          Paste a code exported...
--   [ WL1:dAlTZWxsIGhlcmJz...           ]      [ WL1:dAlTZWxsIGhlcmJz...           ]
--   640 characters, fits in one...             Sell herbs, Buy fish and 10 more
--                               [Close]                     [Cancel] [Import 12 tasks]
local _, ns = ...
local app, Kit, Share, Match = ns.app, ns.Kit, ns.Share, ns.Match

local ShareText = {}
ns.ShareText = ShareText

local WIDTH = 380
local PAD = Kit.PAD
local GAP, BUTTONS = 10, 24
-- Room for two lines, so the window keeps its size as the text changes.
local STATUS = 34
local DISCORD_LIMIT = 2000
local NAMED = 3

local function tasksLabel(count)
    return count == 1 and '1 task' or count .. ' tasks'
end

local function digits(count)
    local text = tostring(count)
    return (text:reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', ''))
end

local function window(name, title)
    local f = CreateFrame('Frame', name, UIParent, 'BackdropTemplate')
    f:Hide()
    f:SetWidth(WIDTH)
    f:SetFrameStrata('FULLSCREEN_DIALOG')
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag('LeftButton')
    f:SetScript('OnDragStart', function(frame) frame:StartMoving() end)
    f:SetScript('OnDragStop', function(frame) frame:StopMovingOrSizing() end)
    f:SetClampedToScreen(true)
    Kit.Titled(f, title)
    Kit.Solid(f)
    if UISpecialFrames then table.insert(UISpecialFrames, name) end

    f.close = Kit.CloseButton(f)
    f.hint = Kit.Text(f, 'muted', 'muted')
    f.hint:SetPoint('TOPLEFT', f.title, 'BOTTOMLEFT', 0, -8)
    f.hint:SetWidth(WIDTH - PAD * 2)
    f.hint:SetWordWrap(true)
    f.box = Kit.Input(f, 'text', 0)
    f.box:SetPoint('TOPLEFT', f.hint, 'BOTTOMLEFT', 0, -GAP)
    f.box:SetPoint('RIGHT', f, 'RIGHT', -PAD, 0)
    Kit.FocusRing(f.box)
    f.box:SetScript('OnEscapePressed', function() f:Hide() end)
    f.status = Kit.Text(f, 'body', 'text')
    f.status:SetPoint('TOPLEFT', f.box, 'BOTTOMLEFT', 0, -GAP)
    f.status:SetWidth(WIDTH - PAD * 2)
    f.status:SetWordWrap(true)
    return f
end

local function fit(f)
    f:SetHeight(Kit.TitleBottom(f) + PAD + 8 + (f.hint:GetStringHeight() or 0)
        + GAP + f.box:GetHeight() + GAP + STATUS + GAP + BUTTONS)
end

local function open(f)
    f:SetScale(app:Get('scale'))
    f:ClearAllPoints()
    f:SetPoint('CENTER', UIParent, 'CENTER', 0, 60)
    fit(f)
    f:Show()
    f:Raise()
    f.box:SetFocus()
end

-- A skin change moves the title, and can change the text's size.
app:Scope('share-text'):Watch(app:SelectAppearance(function(value) return value end), function()
    for _, f in pairs({ ShareText.copy, ShareText.add }) do fit(f) end
end)

---------------------------------------------------------------- copy

function ShareText:BuildCopy()
    if self.copy then return self.copy end
    local f = window('WanderlistCopyText', '')
    self.copy = f
    -- Typing in the box would spoil the text: put it back, selected.
    f.box:HookScript('OnTextChanged', function(box, userInput)
        if not userInput then return end
        box:SetText(self.text or '')
        box:HighlightText()
    end)
    f.box:HookScript('OnEditFocusGained', function(box) box:HighlightText() end)
    f.box:HookScript('OnMouseUp', function(box) box:HighlightText() end)
    f.done = Kit.Button(f, { label = 'Close', width = 84, onClick = function() f:Hide() end })
    f.done:SetPoint('BOTTOMRIGHT', -PAD, PAD)
    return f
end

function ShareText:OpenCopy(tasks)
    if #tasks == 0 then return ns.Notify('There are no open tasks to export.') end
    local text, err = Share.Encode(tasks)
    if not text then return ns.Notify(err) end
    if self.add then self.add:Hide() end
    local f = self:BuildCopy()
    self.text = text
    Kit.SetTitle(f, 'Export ' .. tasksLabel(#tasks))
    f.hint:SetText('Press ' .. (IsMacClient and IsMacClient() and 'Command' or 'Ctrl')
        .. '+C, then paste it in a message. Anyone with Wanderlist can import the tasks with /wl import.')
    f.box:SetText(text)
    f.box:SetCursorPosition(0)
    local size = digits(#text) .. ' characters. '
    f.status:SetText(size .. (#text <= DISCORD_LIMIT and 'It fits in one Discord message.'
        or 'Too long for one Discord message: send it as a file, or export fewer tasks.'))
    open(f)
    f.box:HighlightText()
end

-- Every open task this character sees.
function ShareText:CopyAll()
    local tasks, character = {}, ns.CharacterKey()
    for _, task in ipairs(ns.tasks and ns.tasks:All() or {}) do
        if not task.done and Match.Visible(task, character) then tasks[#tasks + 1] = task end
    end
    self:OpenCopy(tasks)
end

---------------------------------------------------------------- add

function ShareText:BuildAdd()
    if self.add then return self.add end
    local f = window('WanderlistAddFromText', 'Import tasks')
    self.add = f
    f.hint:SetText('Paste a code exported from Wanderlist.')
    Kit.Placeholder(f.box, 'WL1:...')
    f.box:HookScript('OnTextChanged', function(box) self:Read(box:GetText()) end)
    f.box:SetScript('OnEnterPressed', function() self:Submit() end)
    f.submit = Kit.Button(f, { label = 'Import', width = 124, primary = true, onClick = function() self:Submit() end })
    f.submit:SetPoint('BOTTOMRIGHT', -PAD, PAD)
    f.cancel = Kit.Button(f, { label = 'Cancel', variant = 'secondary', onClick = function() f:Hide() end })
    f.cancel:SetPoint('RIGHT', f.submit, 'LEFT', -8, 0)
    f:HookScript('OnHide', function() self.new = nil end)
    return f
end

local function visibleTasks()
    local tasks, character = {}, ns.CharacterKey()
    for _, task in ipairs(ns.tasks:All()) do
        if Match.Visible(task, character) then tasks[#tasks + 1] = task end
    end
    return tasks
end

-- 'Sell herbs, Buy fish, Repair and 9 more.'
local function named(tasks)
    local names = {}
    for index = 1, math.min(NAMED, #tasks) do names[index] = Kit.Escape(tasks[index].text) end
    local more = #tasks - #names
    if more > 0 then return table.concat(names, ', ') .. ' and ' .. more .. ' more.' end
    return table.concat(names, ', ')
end

function ShareText:Read(text)
    local f = self.add
    self.new = nil
    local status, count = '', 0
    if text:match('%S') then
        local tasks, result = Share.Decode(text)
        if tasks then
            local new, already = Share.New(tasks, visibleTasks())
            count = #new
            if count > 0 then self.new = new end
            local notes = {}
            if already > 0 then
                notes[#notes + 1] = count == 0 and 'Everything in it is already on your list.'
                    or tasksLabel(already) .. ' already on your list won\'t be imported again.'
            end
            if result > 0 then notes[#notes + 1] = tasksLabel(result) .. ' couldn\'t be read. Try updating Wanderlist.' end
            if count > 0 then table.insert(notes, 1, named(new)) end
            status = table.concat(notes, '\n')
        else
            status = result
        end
    end
    f.status:SetText(status)
    f.submit.label:SetText(count > 0 and 'Import ' .. tasksLabel(count) or 'Import')
    f.submit:SetEnabled(count > 0)
end

function ShareText:OpenAdd()
    if not ns.tasks then return ns.Notify('Wanderlist is still loading.') end
    if self.copy then self.copy:Hide() end
    local f = self:BuildAdd()
    f.box:SetText('')
    self:Read('')
    open(f)
end

function ShareText:Submit()
    if not self.new then return end
    local known, owner = ns.NewTaskOwner()
    if not known then return ns.Notify(owner) end
    local ok, added = ns.Command('AddMany', self.new, owner)
    if not ok then return end
    self.add:Hide()
    ns.Notify('Imported ' .. tasksLabel(added) .. '.')
end
