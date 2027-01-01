-- "Add from quest log": a checklist of the quests in your log, under the
-- log's own headings. Quests already on the list are ticked and greyed out;
-- the rest start ticked, so Add takes them all unless you untick some.
--   Add from quest log              [X]
--   Each quest becomes a task in its zone...
--   Elwynn Forest
--   [x] The Fargodeep Mine
--   [x] Princess Must Die!   (on your list)
--   [All] [None]          [Cancel] [Add 1]
local _, ns = ...
local app, Kit = ns.app, ns.Kit

local QuestPicker = { rows = {}, headers = {} }
ns.QuestPicker = QuestPicker

local WIDTH, HEIGHT = 340, 420
local PAD = Kit.PAD
local INDENT, ROW, HEADER, GAP = 8, 24, 22, 4

function QuestPicker:Build()
    if self.frame then return self.frame end
    local f = CreateFrame('Frame', 'WanderlistQuestPicker', UIParent, 'BackdropTemplate')
    self.frame = f
    f:Hide()
    f:SetSize(WIDTH, HEIGHT)
    f:SetFrameStrata('FULLSCREEN_DIALOG')
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag('LeftButton')
    f:SetScript('OnDragStart', function(frame) frame:StartMoving() end)
    f:SetScript('OnDragStop', function(frame) frame:StopMovingOrSizing() end)
    f:SetClampedToScreen(true)
    Kit.Titled(f, 'Add from quest log')
    Kit.Solid(f)
    if UISpecialFrames then table.insert(UISpecialFrames, 'WanderlistQuestPicker') end

    f.close = Kit.CloseButton(f)

    f.hint = Kit.Text(f, 'muted', 'muted')
    f.hint:SetPoint('TOPLEFT', f.title, 'BOTTOMLEFT', 0, -8)
    f.hint:SetWidth(WIDTH - PAD * 2)
    f.hint:SetText('Each quest becomes a task in its zone. When its objectives are done, the task '
        .. 'moves to where you turn it in, and turning it in ticks it off.')

    f.add = Kit.Button(f, { label = 'Add', width = 84, primary = true, onClick = function() self:Submit() end })
    f.add:SetPoint('BOTTOMRIGHT', -PAD, PAD)
    f.cancel = Kit.Button(f, { label = 'Cancel', variant = 'secondary', onClick = function() f:Hide() end })
    f.cancel:SetPoint('RIGHT', f.add, 'LEFT', -6, 0)
    f.all = Kit.Button(f, { label = 'All', variant = 'ghost', size = 'sm', onClick = function() self:SetAll(true) end })
    f.all:SetPoint('BOTTOMLEFT', PAD, PAD + 2)
    f.none = Kit.Button(f, { label = 'None', variant = 'ghost', size = 'sm', onClick = function() self:SetAll(false) end })
    f.none:SetPoint('LEFT', f.all, 'RIGHT', 4, 0)

    self.scroller = Kit.Scroller(f)
    self.scroller.scroll:SetPoint('TOPLEFT', f.hint, 'BOTTOMLEFT', 0, -12)
    self.scroller:SetCorner(f, -PAD, PAD + 24 + 12)

    f.empty = Kit.Text(self.scroller.content, 'body', 'muted')
    f.empty:SetPoint('TOPLEFT', 0, -4)
    f.empty:SetWidth(WIDTH - PAD * 2 - 14)
    f.empty:SetText('Your quest log is empty.')

    f:HookScript('OnHide', function() self.entries = nil end)
    return f
end

function QuestPicker:Header(index)
    local header = self.headers[index]
    if header then return header end
    header = Kit.Text(self.scroller.content, 'emphasis', 'heading')
    header:SetWordWrap(false)
    self.headers[index] = header
    return header
end

function QuestPicker:Row(index)
    local row = self.rows[index]
    if row then return row end
    row = Kit.LabeledCheckbox(self.scroller.content, 'questPick' .. index, '', function(box)
        local entry = box.entry
        if entry and not entry.onList then entry.picked = box:GetChecked() and true or false end
        self:UpdateForm()
    end)
    self.rows[index] = row
    return row
end

-- Lays out the headings and rows for self.entries.
function QuestPicker:Render()
    local width = self.scroller:Width()
    local y, rowIndex, headerIndex, items = 0, 0, 0, {}
    local lastHeader = false
    for _, entry in ipairs(self.entries) do
        if entry.header ~= lastHeader then
            lastHeader = entry.header
            headerIndex = headerIndex + 1
            local header = self:Header(headerIndex)
            header:ClearAllPoints()
            header:SetPoint('TOPLEFT', 0, -y - 4)
            header:SetWidth(width)
            header:SetText(Kit.Escape(entry.header or 'Other quests'))
            header:Show()
            local plated = Kit.Plated()
            if plated and not header.stripe then
                header.stripe = ns.Native.Stripe(self.scroller.content)
                header.stripe:SetPoint('TOPLEFT', header, 0, 4)
                header.stripe:SetPoint('RIGHT', header)
                header.stripe:SetHeight(HEADER)
            end
            if header.stripe then header.stripe:SetShown(plated) end
            items[#items + 1] = { frame = header, y = y, height = HEADER }
            y = y + HEADER
        end
        rowIndex = rowIndex + 1
        local row = self:Row(rowIndex)
        row.entry = entry
        row:ClearAllPoints()
        row:SetPoint('TOPLEFT', INDENT, -y - 3)
        local label = Kit.Escape(entry.title)
        if entry.onList then label = label .. '  |cff999999(on your list)|r' end
        row.label:SetText(label)
        row.label:SetWidth(width - INDENT - 18 - 6)
        row:FitLabel()
        row:SetChecked(entry.onList or entry.picked)
        row:SetEnabled(not entry.onList)
        row:SetAlpha(entry.onList and 0.55 or 1)
        row:Show()
        items[#items + 1] = { frame = row, y = y, height = ROW, alpha = row:GetAlpha() }
        y = y + ROW + GAP
    end
    for index = rowIndex + 1, #self.rows do self.rows[index]:Hide() end
    for index = headerIndex + 1, #self.headers do
        local header = self.headers[index]
        header:Hide()
        if header.stripe then header.stripe:Hide() end
    end
    self.frame.empty:SetShown(#self.entries == 0)
    self.scroller:SetItems(items)
    self.scroller:SetContentHeight(y, width)
    self:UpdateForm()
end

function QuestPicker:Picked()
    local ids = {}
    for _, entry in ipairs(self.entries or {}) do
        if entry.picked and not entry.onList then ids[#ids + 1] = entry.questID end
    end
    return ids
end

function QuestPicker:UpdateForm()
    local f = self.frame
    local count = #self:Picked()
    f.add.label:SetText(count > 0 and ('Add ' .. count) or 'Add')
    f.add:Fit()
    f.add:SetEnabled(count > 0)
end

function QuestPicker:SetAll(picked)
    for _, entry in ipairs(self.entries or {}) do
        if not entry.onList then entry.picked = picked end
    end
    self:Render()
end

function QuestPicker:Open()
    if not ns.Quests.Available() then
        ns.Notify("This game client doesn't have a quest log Wanderlist can read.")
        return
    end
    local f = self:Build()
    f:SetScale(app:Get('scale'))
    self.entries = {}
    for _, entry in ipairs(ns.Quests.Log()) do
        local onList = ns.Quests.OnList(entry.questID)
        self.entries[#self.entries + 1] = {
            questID = entry.questID, title = entry.title, header = entry.header,
            onList = onList, picked = not onList,
        }
    end
    -- Beside the list when it's open, else in the middle.
    f:ClearAllPoints()
    local list = ns.List.frame
    if list and list:IsShown() then
        f:SetPoint('TOPLEFT', list, 'TOPRIGHT', 8, 0)
    else
        f:SetPoint('CENTER')
    end
    f:Show()
    f:Raise()
    self:Render()
    self.scroller.bar:SetValue(0)
end

app:Scope('quest-picker'):Watch(app:SelectAppearance(function(value) return value end), function()
    if QuestPicker.frame and QuestPicker.frame:IsShown() then QuestPicker:Render() end
end)

function QuestPicker:Toggle()
    if self.frame and self.frame:IsShown() then self.frame:Hide() else self:Open() end
end

function QuestPicker:Submit()
    local ids = self:Picked()
    if #ids == 0 then return end
    local added = ns.Quests.AddMany(ids)
    self.frame:Hide()
    if added > 0 then
        ns.Notify(added == 1 and 'Added 1 quest to your list.' or ('Added ' .. added .. ' quests to your list.'))
    end
end
