-- One task as a row. The list and the popup both use it, so a task looks and
-- works the same in each:
--   [ ] Gather 40 Copper Ore                26 / 40   >
--       Elwynn Forest
-- In Forever, farming goals have the game's bar with the count inside. Where it goes
-- depends on the room (TaskRow.Arrange), for all rows at once:
--   under    the name, the bar under it, then the places
--   beside   the name and the bar, then the places
--   line     the name, the places and the bar
-- A click opens the task's card beside the window (UI/TaskCard.lua). The new-task
-- form (UI/ListWindow.lua) uses this file's lines and progress bar too.
local _, ns = ...
local app, Kit, Due, Native = ns.app, ns.Kit, ns.Due, ns.Native

local TaskRow = {}
ns.TaskRow = TaskRow

local INDENT, CHECK, GAP = 8, 18, 8
-- Above and below a row's content, so its highlight is even around it.
local PAD_Y = 4
-- Counts end just left of the arrow's column.
local COUNT_INSET = Kit.MORE_WIDTH + 8
local ARROW = 12
local BAR, BAR_GAP = 4, 6
-- The arrangements, by the room right of the checkbox, and the bar's width. Counted in text
-- sizes, and the bar's `share` in parts of the room.
local ARRANGEMENTS = { { 'line', 46 }, { 'beside', 20 }, { 'under' } }
local STAT_LEAST, STAT_SHARE, STAT_MOST = 8.5, 0.38, 14
-- Around that bar: above and under it on its own line, and between it, a row's
-- edge, and what's beside or under it otherwise.
local STAT_GAP, STAT_EDGE, STAT_ASIDE, STAT_UNDER = 4, 3, 8, 2
-- On one line, the places are this much wider than the name, and this far from it.
local PLACES_SHARE, PLACES_GAP = 1.3, 12
local LINK, LINK_PAD = 20, 8
local COLUMN_GAP = 12
local HOVER_ALPHA, PICKED_ALPHA = 0.06, 0.14
local DONE_ALPHA = 0.55
local REPEATS = { daily = 'Daily', weekly = 'Weekly' }

TaskRow.GRID = { INDENT = INDENT, CHECK = CHECK, GAP = GAP, COUNT_INSET = COUNT_INSET }

---------------------------------------------------------------- pieces

function TaskRow.ProgressBar(parent)
    local track = parent:CreateTexture(nil, 'ARTWORK')
    Kit.Tint(track, 'text', 0.14)
    track:SetHeight(BAR)
    local fill = parent:CreateTexture(nil, 'ARTWORK', nil, 1)
    Kit.Tint(fill, 'progress', 1)
    fill:SetHeight(BAR)
    fill:SetPoint('TOPLEFT', track, 'TOPLEFT')
    local bar = { track = track, fill = fill }
    function bar:Hide()
        track:Hide()
        fill:Hide()
        if self.stat then
            Native.HideStatBar(self.stat)
            self.count:Hide()
        end
    end
    -- Returns its height. The game's has the count inside.
    function bar:Place(x, y, width, have, need)
        self:Hide()
        local fraction = have / need
        if Kit.StatBars() then
            if not self.stat then
                self.stat = Native.StatBar(parent)
                self.count = Kit.Text(parent, 'body', 'text')
                self.count:SetJustifyH('CENTER')
                self.count:SetJustifyV('MIDDLE')
                self.count:SetWordWrap(false)
            end
            local size = app:Get('fontSize')
            local middle = Native.PlaceStatBar(self.stat, x, y, width, size, fraction)
            local tick = have >= need and Kit.AtlasMarkup(Kit.ICONS.met, size + 5) or ''
            self.count:SetText(string.format('%s%d / %d', tick, have, need))
            self.count:ClearAllPoints()
            self.count:SetPoint('CENTER', parent, 'TOPLEFT', x + width / 2, -(y + middle))
            self.count:Show()
            return Native.StatBarHeight(size)
        end
        track:ClearAllPoints()
        track:SetPoint('TOPLEFT', x, -y)
        track:SetWidth(width)
        track:Show()
        fill:SetWidth(math.max(1, width * math.min(1, fraction)))
        fill:SetShown(fraction > 0)
        return BAR
    end
    bar:Hide()
    return bar
end

-- "Where   Elwynn Forest   Change": a name, a value that wraps, and a link.
-- Without a link there's no way to change it here.
function TaskRow.Line(parent, name, link, onClick)
    local line = { name = Kit.Text(parent, 'muted', 'label'), value = Kit.Text(parent, 'body', 'text') }
    line.name:SetText(name)
    line.name:SetWordWrap(false)
    line.value:SetWordWrap(true)
    line.bar = TaskRow.ProgressBar(parent)
    if link then
        line.link = Kit.Button(parent, { label = link, variant = 'link', size = 'sm', onClick = onClick })
    end
    function line:SetShown(shown)
        self.name:SetShown(shown)
        self.value:SetShown(shown)
        if self.link then self.link:SetShown(shown) end
        if not shown then self.bar:Hide() end
    end
    function line:SetLink(label)
        self.link.label:SetText(label)
        self.link:Fit()
    end
    -- column: how far in the value starts. have, need: for a progress bar under it.
    -- Returns the line's height.
    function line:Place(x, y, width, column, have, need)
        local nameY, valueY = Kit.FirstLineOffsets(self.name, LINK), Kit.FirstLineOffsets(self.value, LINK)
        self.name:ClearAllPoints()
        self.name:SetPoint('TOPLEFT', x, -(y + nameY))
        self.value:ClearAllPoints()
        self.value:SetPoint('TOPLEFT', x + column, -(y + valueY))
        local room = width - column
        if self.link then
            -- A button centers its label, so match the first line of text, not the button's edges.
            local linkY = valueY + (self.link.label:GetStringHeight() - LINK) / 2
            self.link:ClearAllPoints()
            self.link:SetPoint('TOPLEFT', x + width + LINK_PAD - self.link:GetWidth(), -(y + linkY))
            room = room - (self.link:GetWidth() - LINK_PAD * 2) - GAP
        end
        self.value:SetWidth(math.max(40, room))
        local height = math.max(LINK + 1, valueY + self.value:GetStringHeight())
        if have then
            height = height + 2 + self.bar:Place(x + column, y + height + 2, math.max(40, room), have, need) + 2
        else
            self.bar:Hide()
        end
        return height + 2
    end
    return line
end

-- How far in the values start: past the longest of these lines' names.
function TaskRow.Column(names)
    local widest = 0
    for _, name in ipairs(names) do widest = math.max(widest, name:GetStringWidth() or 0) end
    return math.ceil(widest) + COLUMN_GAP
end

function TaskRow.WhenText(task)
    if task.repeats then return Due.REPEATS[task.repeats][task.done and 'done' or 'open'] end
    if not task.due then return 'Any time' end
    return task.done and Due.Name(task.due, ns.Schedule.Today()) or ns.Schedule.Describe(task)
end

-- The items line's text. have: how many you have (nil when it can't be known).
function TaskRow.ItemsText(item, have)
    if not have then return string.format('%d %s', item.count, Kit.Escape(item.name)) end
    if Kit.StatBars() then return 'In your bags' end
    return string.format('%d of %d in your bags', have, item.count)
end

-- Where a list's bars go: { place, width }, or nil where they're flat ones. pane:
-- how wide its rows can be beside a scrollbar. was: the place in use.
function TaskRow.Arrange(pane, was)
    if not Kit.StatBars() then return nil end
    local room, size = pane - INDENT - CHECK - GAP - COUNT_INSET, app:Get('fontSize')
    local width = math.min(STAT_MOST * size, math.max(STAT_LEAST * size, room * STAT_SHARE))
    return { place = Kit.Arrangement(room, ARRANGEMENTS, was), width = math.floor(width + 0.5) }
end

---------------------------------------------------------------- the row

local Row = {}

function Row:PaintHover()
    local over = self:IsMouseOver() == true
    local color = self.open and 'accent' or over and 'text' or 'muted'
    Kit.Hover(self.band, over, HOVER_ALPHA)
    Kit.Paint(self.arrow.texture, color)
    Kit.Paint(self.arrow.label, color)
end

-- Shows a task and returns the row's height. view:
--   width, indent   where the checkbox starts
--   open            whether its card is open
--   selecting, picked
--   detail          short facts for the line under the text, in order
--   inReset         the section already says when it repeats
--   bar             a progress bar
--   bars            where the game's goes (TaskRow.Arrange)
--   highlight(text) the text to show for the task's, escaped (default: as it is)
--   sample          not a real task (the popup's preview)
function Row:Update(task, view)
    local width, indent = view.width, view.indent
    local textX = indent + CHECK + GAP
    local open = view.open == true and not view.selecting
    self.taskID, self.quest, self.open = task.id, task.quest, open
    self:SetWidth(width)

    local have = ns.Shopping.Have(task)
    local repeats = task.repeats and not task.done and not view.inReset
    local place = view.bar and view.bars and view.bars.place or nil
    local barred = place ~= nil and have ~= nil
    local side = ''
    if barred then
        side = ''
    elseif have then
        side = Kit.ColorText(have, have >= task.item.count and 'met' or 'text') .. ' / ' .. task.item.count
    elseif repeats then
        side = REPEATS[task.repeats]
        repeats = false
    end
    self.count:SetText(side)
    self.count:SetShown(side ~= '')

    self.check:SetChecked(view.selecting and view.picked == true or not view.selecting and task.done == true)
    self.check:SetEnabled(not view.sample)
    Kit.SetTint(self.picked, (view.picked or open) and PICKED_ALPHA or 0)
    self.arrow:SetShown(not view.selecting and not view.sample)
    self.arrow:Set(Kit.ICONS.collapsed, '>')
    self:PaintHover()

    local room = width - textX - COUNT_INSET
    local textWidth, metaX, metaWidth = room - (side ~= '' and self.count:GetStringWidth() + GAP or 0), textX, room
    if place == 'line' then
        local free = room - view.bars.width - STAT_ASIDE - PLACES_GAP
        textWidth = math.floor(free / (1 + PLACES_SHARE))
        metaX = textX + textWidth + PLACES_GAP
        metaWidth = free - textWidth
    elseif place == 'beside' and barred then
        textWidth = room - view.bars.width - STAT_ASIDE
    end
    self.text:SetWidth(math.max(40, textWidth))
    local mark = ''
    if task.quest then
        local _, size = self.text:GetFont()
        mark = Kit.AtlasMarkup(Kit.ICONS.quests, (tonumber(size) or 12) + 2)
    end
    self.text:SetText(mark .. (view.highlight or Kit.Escape)(task.text))

    local meta = {}
    if not view.sample and (repeats or task.due or task.repeats and task.done and not view.inReset) then
        meta[1] = ns.Schedule.Describe(task)
    end
    for _, fact in ipairs(view.detail or {}) do meta[#meta + 1] = fact end
    for index = 2, #meta do meta[index] = meta[index]:gsub('^Any ', 'any ') end
    self.meta:SetWidth(math.max(40, metaWidth))
    self.meta:SetText(table.concat(meta, ', '))
    self.meta:SetShown(#meta > 0)
    self:SetAlpha(task.done and DONE_ALPHA or 1)

    -- The box, the count and the arrow line up with the first line of text.
    local textY, checkY = Kit.FirstLineOffsets(self.text, CHECK)
    local _, size = self.text:GetFont()
    local middle = textY + (tonumber(size) or 12) * Kit.LETTER_MIDDLE
    local padY, barTop, barBottom = PAD_Y, nil, 0
    if place and place ~= 'under' then
        -- Centered on the first line, and clear of the row's edge.
        local half = Native.StatBarHeight(app:Get('fontSize')) / 2
        padY = math.max(PAD_Y, math.ceil(half + STAT_EDGE - middle))
        if barred then barTop, barBottom = padY + middle - half, padY + middle + half end
    end
    textY, checkY = textY + padY, checkY + padY
    self.text:SetPoint('TOPLEFT', textX, -textY)
    self.check:SetPoint('TOPLEFT', indent, -checkY)
    self.count:SetPoint('TOPRIGHT', -COUNT_INSET, -textY)
    self.arrow:SetPoint('CENTER', self, 'TOPRIGHT', -(Kit.MORE_INSET + Kit.MORE_WIDTH / 2), -(checkY + CHECK / 2))

    local height = textY + self.text:GetStringHeight()
    self.bar:Hide()
    if barTop then
        self.bar:Place(textX + room - view.bars.width, barTop, view.bars.width, have, task.item.count)
    elseif barred then
        height = height + STAT_GAP
        height = height + self.bar:Place(textX, height, room, have, task.item.count)
    end
    if #meta > 0 then
        local metaY = height + (barred and place == 'under' and STAT_GAP or 3)
        if place == 'line' then
            metaY = padY + Kit.FirstLineOffsets(self.meta, CHECK)
        elseif barTop then
            metaY = math.max(metaY, barBottom + STAT_UNDER)
        end
        self.meta:SetPoint('TOPLEFT', metaX, -metaY)
        height = math.max(height, metaY + self.meta:GetStringHeight())
    end
    if have and view.bar and not barred then
        height = height + BAR_GAP
        height = height + self.bar:Place(textX, height, room, have, task.item.count)
    end
    height = math.max(checkY + CHECK, height, barBottom) + padY
    self:SetHeight(height)
    self:Show()
    return height
end

-- spec:
--   onClick(row)          a left-click
--   onMenu(row)           a right-click
--   onCheck(row, checked) the checkbox
--   window                drags this window, when the row covers it
function TaskRow.New(parent, spec)
    local row = CreateFrame('Button', nil, parent)
    row.spec = spec
    for name, method in pairs(Row) do row[name] = method end
    row:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
    row:SetScript('OnClick', function(_, mouse)
        if mouse == 'RightButton' then spec.onMenu(row) else spec.onClick(row) end
    end)
    if spec.window then Kit.DragWindow(row, spec.window) end

    row.band = row:CreateTexture(nil, 'BACKGROUND')
    Kit.Tint(row.band, 'hover', 0)
    row.band:SetAllPoints(row)
    row.picked = row:CreateTexture(nil, 'BACKGROUND', nil, 1)
    Kit.Tint(row.picked, 'accent', 0)
    row.picked:SetAllPoints(row)

    row.check = Kit.Checkbox(row, 'done', function(box) spec.onCheck(row, box:GetChecked() and true or false) end)
    row.arrow = Kit.Icon(row, ARROW, 'muted')
    row.text = Kit.Text(row, 'body', 'text')
    row.text:SetWordWrap(true)
    row.meta = Kit.Text(row, 'muted', 'muted')
    row.meta:SetWordWrap(true)
    row.count = Kit.Text(row, 'body', 'muted')
    row.count:SetJustifyH('RIGHT')
    row.bar = TaskRow.ProgressBar(row)

    local function paint() row:PaintHover() end
    row:SetScript('OnEnter', paint)
    row:SetScript('OnLeave', paint)
    row.check:HookScript('OnEnter', paint)
    row.check:HookScript('OnLeave', paint)
    return row
end
