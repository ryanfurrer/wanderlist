-- The list window's layouts (the windowLayout setting): where its parts go and
-- which tasks they show. The parts are made in UI/ListWindow.lua.
--   here      what you can do where you are, then everywhere else, folded
--   filter    a word per kind of task above the list
--   tabs      an icon per kind of task down the window's side
--   pages     a wide window: views and places on the left, tasks on the right
-- Every one has the same form and toolbar in the same places.
local _, ns = ...
local app, Kit, Groups, Views = ns.app, ns.Kit, ns.Groups, ns.Views
local List, GRID = ns.List, ns.List.GRID
local PAD = GRID.PAD

local LAYOUTS = {
    here = { name = 'Here first', filters = true, foldsElsewhere = true },
    filter = { name = 'Filter', filters = true },
    tabs = { name = 'Side tabs' },
    pages = { name = 'Two pages' },
}
local ORDER = { 'here', 'filter', 'tabs', 'pages' }

List.LAYOUT_CHOICES = {}
for index, id in ipairs(ORDER) do List.LAYOUT_CHOICES[index] = { value = id, label = LAYOUTS[id].name } end

local SIZE = {
    width = 'listWidth', height = 'listHeight',
    default = { GRID.WIDTH, GRID.HEIGHT }, min = GRID.MIN, max = GRID.MAX,
}
local PAGES_SIZE = {
    width = 'pagesWidth', height = 'pagesHeight', default = { 720, 540 }, min = { 520, 340 }, max = { 1200, 1200 },
}

local TITLES = { all = 'All tasks' }
local EMPTY = {
    none = 'No tasks yet. Type one above and choose where to do it. Wanderlist reminds you when you get there.',
    done = 'Everything on your list is done.',
    all = 'Nothing here.',
    shopping = 'Nothing to buy. To add something, type "Buy 20 " and Shift-click the item.',
    farming = 'Nothing to farm. To add something, type a goal like "Gather 40 Copper Ore".',
    quests = 'No quests on your list. The ... menu at the top adds them from your quest log.',
    repeating = 'No repeating tasks. To make a task repeat, click it and change When.',
    goals = 'Only farming goals are left.',
}

local WORD_GAP, WORD_GAP_MIN, WORD_HEIGHT = 16, 8, 20
-- As tabs, they and what replaces them while selecting are this tall.
local TAB_LINE = 24
local TAB, TAB_GAP, TAB_TOP = 36, 6, 48
-- The left page of Two pages: its rows' highlight sits NAV_INSET in from the
-- page's edges, and their icons, in line with its title, NAV_PAD in from that.
local NAV, NAV_ROW, NAV_HEADING, NAV_INSET, NAV_PAD = 216, 28, 34, 6, 8
local NAV_ICON, NAV_PLATE_GAP = 16, 10
-- Under the title, and between the form, the filters and the toolbar.
local HEADER_GAP, BLOCK_GAP = 12, 10
-- In Forever: how far the stone behind them stays off the window's edge.
local STONE_INSET = 3
local BIG_TITLE = 22

---------------------------------------------------------------- parts

function List:BuildLayouts()
    local f = self.frame
    f.filters = CreateFrame('Frame', nil, f)
    f.filters:SetHeight(WORD_HEIGHT)
    self.words = {}
    for index, kind in ipairs(Views.KINDS) do self.words[index] = self:FilterWord(kind) end

    f.tabs = CreateFrame('Frame', nil, f)
    f.tabs:SetSize(TAB, #Views.KINDS * (TAB + TAB_GAP) - TAB_GAP)
    self.tabs = {}
    for index, kind in ipairs(Views.KINDS) do
        local tab = Kit.Button(f.tabs, {
            label = Views.NAMES[kind], icon = Kit.KindIcon(kind), variant = 'tab', size = 'icon-xl',
            tooltip = { TITLES[kind] or Views.NAMES[kind] },
            onClick = function() self:SetKind(kind) end,
        })
        tab.kind = kind
        tab:SetPoint('TOPLEFT', 0, -(index - 1) * (TAB + TAB_GAP))
        self.tabs[index] = tab
    end
    f:HookScript('OnDragStop', function() self:PlaceTabs() end)

    local nav = CreateFrame('Frame', nil, f)
    f.nav = nav
    nav:SetWidth(NAV)
    nav:SetPoint('TOPLEFT')
    nav:SetPoint('BOTTOMLEFT')
    nav.shade = nav:CreateTexture(nil, 'BACKGROUND', nil, 3)
    Kit.Tint(nav.shade, 'text', 0.06)
    nav.title = Kit.Text(nav, 'heading', 'heading')
    nav.title:SetText('Wanderlist')
    nav.scroller = Kit.Scroller(nav)
    nav.places = Kit.Text(nav.scroller.content, 'muted', 'muted')
    nav.places:SetText('Places')
    self.navRows = {}
end

-- As one of the game's tabs, or a word with a line under it.
local function paintWord(word, over)
    local chosen = List.kind == word.kind
    if not word.isTab then
        Kit.Paint(word.label, chosen and 'accent' or over and 'text' or 'muted')
        return
    end
    local color = (chosen or over) and 'text' or 'soft'
    ns.Native.SetTab(word, chosen and 'chosen' or over and 'hover' or 'rest')
    Kit.Paint(word.label, color)
    if word.icon then Kit.Paint(word.icon.texture, color) end
end

function List:FilterWord(kind)
    local word = CreateFrame('Button', nil, self.frame.filters)
    word.kind = kind
    word:RegisterForClicks('LeftButtonUp')
    word:SetHeight(WORD_HEIGHT)
    word.label = Kit.Text(word, 'control', 'muted')
    word.label:SetPoint('TOPLEFT')
    word.label:SetText(Views.NAMES[kind])
    word.line = word:CreateTexture(nil, 'ARTWORK')
    Kit.Tint(word.line, 'accent', 1)
    word.line:SetHeight(2)
    word.line:SetPoint('BOTTOMLEFT')
    word.line:SetPoint('BOTTOMRIGHT')
    word:SetScript('OnClick', function() self:SetKind(kind) end)
    word:SetScript('OnEnter', function() paintWord(word, true) end)
    word:SetScript('OnLeave', function() paintWord(word, false) end)
    Kit.Tooltip(word, function() return word.isTab and not word.label:IsShown() and Views.NAMES[kind] or nil end)
    return word
end

-- The kinds worth offering: those that pick out some of these tasks but not
-- all of them, and Farming while All leaves its goals out. The one you're on
-- stays until you leave it.
function List:ShownKinds(tasks)
    local shown, count = { all = true }, 0
    for _, kind in ipairs(Views.KINDS) do
        if kind ~= 'all' then
            local matching = #Views.OfKind(tasks, kind)
            local apart = matching < #tasks or kind == 'farming' and not app:Get('farmingInAll')
            shown[kind] = matching > 0 and apart or kind == self.kind or kind == self.page
            if shown[kind] then count = count + 1 end
        end
    end
    return shown, count > 0
end

local TAB_SIZES, TAB_PAD_MIN, TAB_PAD_MAX, TAB_BETWEEN, TAB_ICON = { 13, 12, 11 }, 4, 18, 2, 16
-- The words as tabs that fill the line: smaller letters when it's narrow, and
-- where even those don't fit (a wide font), icons, with only the chosen one named.
local function layoutTabs(words, width)
    local room = width - TAB_BETWEEN * (#words - 1)
    local total
    for _, size in ipairs(TAB_SIZES) do
        total = 0
        for _, word in ipairs(words) do
            Kit.Check(app.fonts:Apply(word.label, 'control', { size = size }))
            total = total + math.ceil(word.label:GetStringWidth())
        end
        if total + #words * TAB_PAD_MIN * 2 <= room then break end
    end
    local icons = total + #words * TAB_PAD_MIN * 2 > room
    if icons then total = 0 end
    for _, word in ipairs(words) do
        local chosen = word.kind == List.kind
        if icons and not word.icon then
            word.icon = Kit.Icon(word, TAB_ICON, 'soft')
            word.icon:Set(Kit.KindIcon(word.kind))
        end
        if word.icon then word.icon:SetShown(icons and not chosen) end
        word.label:SetShown(not icons or chosen)
        if icons then total = total + (chosen and math.ceil(word.label:GetStringWidth()) or TAB_ICON) end
    end
    local pad = math.max(TAB_PAD_MIN, math.min(TAB_PAD_MAX, (room - total) / #words / 2))
    local x = 0
    for _, word in ipairs(words) do
        local chosen = word.kind == List.kind
        local content = word.label:IsShown() and math.ceil(word.label:GetStringWidth()) or TAB_ICON
        word:SetSize(content + pad * 2, chosen and ns.Native.TAB_CHOSEN or ns.Native.TAB)
        word:ClearAllPoints()
        word:SetPoint('BOTTOMLEFT', x, chosen and -ns.Native.TAB_DROP or 0)
        word:SetFrameLevel(word:GetParent():GetFrameLevel() + (chosen and 2 or 1))
        x = x + content + pad * 2 + TAB_BETWEEN
        word.line:Hide()
        word.label:ClearAllPoints()
        word.label:SetPoint('CENTER', 0, chosen and 0 or -1)
        if word.icon then word.icon:SetPoint('CENTER', 0, -1) end
        paintWord(word, word:IsMouseOver())
    end
end

-- Spreads the words over one line, closer together when it's narrow, and onto
-- another line when they still don't fit.
function List:LayoutFilters(width)
    local words, total, tabs = {}, 0, Kit.Framed() and ns.Native.HasTabs()
    for _, word in ipairs(self.words) do
        word:SetShown(self.shownKinds == nil or self.shownKinds[word.kind] == true)
        if word:IsShown() then words[#words + 1] = word end
        if word.isTab and not tabs then
            ns.Native.SetTab(word, nil)
            Kit.Check(app.fonts:Apply(word.label, 'control'))
            word.label:ClearAllPoints()
            word.label:SetPoint('TOPLEFT')
            word.label:Show()
            word:SetHeight(WORD_HEIGHT)
            word:SetFrameLevel(word:GetParent():GetFrameLevel() + 1)
            if word.icon then word.icon:Hide() end
        end
        word.isTab = tabs
    end
    if tabs then
        layoutTabs(words, width)
        self.frame.filters:SetHeight(TAB_LINE)
        return
    end
    for _, word in ipairs(words) do
        word:SetWidth(math.ceil(word.label:GetStringWidth()))
        total = total + word:GetWidth()
    end
    local gap = math.max(WORD_GAP_MIN, math.min(WORD_GAP, math.floor((width - total) / math.max(1, #words - 1))))
    local x, y = 0, 0
    for _, word in ipairs(words) do
        if x > 0 and x + word:GetWidth() > width then x, y = 0, y + WORD_HEIGHT + 4 end
        word:ClearAllPoints()
        word:SetPoint('TOPLEFT', x, -y)
        x = x + word:GetWidth() + gap
        word.line:SetShown(word.kind == self.kind)
        paintWord(word, word:IsMouseOver())
    end
    self.frame.filters:SetHeight(y + WORD_HEIGHT)
end

-- Selecting swaps the filters for what you can do with the tasks, so nothing
-- under them moves. Without filters it goes under the toolbar instead, which
-- keeps Cancel where Select was. The line about hidden farming goals is last,
-- right above the tasks. Returns what the tasks hang from.
function List:PlaceBars()
    local f = self.frame
    local above = self:PlaceTools()
    f.goals:SetShown(self.goalsText ~= nil)
    if not self.goalsText then return above end
    f.goals:ClearAllPoints()
    if self.goalsMerged then
        f.goals:SetShown(not self.selecting and not self.undo)
        f.goals:SetPoint('TOPLEFT', f.toolbar)
        f.goals:SetPoint('BOTTOMRIGHT', f.toolbar)
        return above
    end
    f.goals:SetPoint('TOPLEFT', above, 'BOTTOMLEFT', 0, above == f.actions and -6 or Kit.Plated() and -4 or 0)
    f.goals:SetPoint('RIGHT', f, 'RIGHT', -PAD, 0)
    return f.goals
end

function List:PlaceTools()
    local f = self.frame
    local filters = self.layout.filters == true and self.anyKinds ~= false
    local selecting = self.selecting == true
    f.filters:SetShown(filters and not selecting)
    f.actions:SetShown(selecting)
    for _, bar in ipairs({ f.filters, f.actions, f.toolbar }) do bar:ClearAllPoints() end
    local function under(bar, above, gap)
        bar:SetPoint('TOPLEFT', above, 'BOTTOMLEFT', 0, -gap)
        bar:SetPoint('RIGHT', f, 'RIGHT', -PAD, 0)
    end
    local stone = Kit.Framed() and ns.Native.HasStone()
    if stone and not f.stone then f.stone = ns.Native.Stone(f) end
    if f.stone then f.stone:SetShown(stone) end
    if not filters then
        under(f.toolbar, f.form, BLOCK_GAP + (stone and 8 or 0))
        if stone then self:PlaceStone(f.form, BLOCK_GAP) end
        if selecting then under(f.actions, f.toolbar, 6) end
        return selecting and f.actions or f.toolbar
    end
    local bar = selecting and f.actions or f.filters
    under(bar, f.form, BLOCK_GAP + (stone and 1 or 4))
    under(f.toolbar, bar, stone and 8 or BLOCK_GAP)
    if stone then self:PlaceStone(bar, 0) end
    return f.toolbar
end

-- The stone behind everything down to `bar`, whose line the tabs stand on. below:
-- how far past it the stone goes.
function List:PlaceStone(bar, below)
    local f = self.frame
    local fill = f.stone.fill
    fill:ClearAllPoints()
    fill:SetPoint('TOPLEFT', self.layoutID == 'pages' and NAV or STONE_INSET, -ns.Native.STRIP)
    fill:SetPoint('BOTTOMRIGHT', bar, 'BOTTOMRIGHT', PAD - STONE_INSET, -below)
end

-- The tabs hang off the window's right side, or its left when that's where
-- there's room on the screen.
function List:PlaceTabs()
    local f = self.frame
    if self.layoutID ~= 'tabs' then return end
    local left = f:GetLeft()
    local right = left and (left + f:GetWidth() + TAB) * f:GetEffectiveScale()
    local y = 0
    for _, tab in ipairs(self.tabs) do
        tab:SetShown(self.shownKinds == nil or self.shownKinds[tab.kind] == true)
        if tab:IsShown() then
            tab:ClearAllPoints()
            tab:SetPoint('TOPLEFT', 0, -y)
            y = y + TAB + TAB_GAP
        end
    end
    f.tabs:SetHeight(math.max(TAB, y - TAB_GAP))
    f.tabs:SetShown(self.anyKinds ~= false)
    f.tabs:ClearAllPoints()
    if right and right > UIParent:GetWidth() * UIParent:GetEffectiveScale() then
        self.tabsSide = 'left'
        f.tabs:SetPoint('TOPRIGHT', f, 'TOPLEFT', 0, -TAB_TOP)
    else
        self.tabsSide = 'right'
        f.tabs:SetPoint('TOPLEFT', f, 'TOPRIGHT', 0, -TAB_TOP)
    end
end

function List:NavRow(index)
    local row = self.navRows[index]
    if row then return row end
    row = CreateFrame('Button', nil, self.frame.nav.scroller.content)
    row:RegisterForClicks('LeftButtonUp')
    row:SetHeight(NAV_ROW)
    row.band = row:CreateTexture(nil, 'BACKGROUND')
    Kit.Tint(row.band, 'accent', 0)
    row.band:SetAllPoints()
    row.light = row:CreateTexture(nil, 'BACKGROUND', nil, 1)
    Kit.Tint(row.light, 'hover', 0)
    row.light:SetAllPoints()
    row.icon = Kit.Icon(row, NAV_ICON, 'muted')
    row.icon:SetPoint('LEFT', NAV_PAD, 0)
    row.count = Kit.Text(row, 'muted', 'muted')
    row.count:SetPoint('RIGHT', -NAV_PAD, 0)
    row.count:SetJustifyH('RIGHT')
    row.count:SetJustifyV('MIDDLE')
    row.label = Kit.Text(row, 'body', 'text')
    row.label:SetPoint('LEFT', NAV_PAD + NAV_ICON + GRID.GAP, 0)
    row.label:SetPoint('RIGHT', row.count, 'LEFT', -8, 0)
    row.label:SetJustifyV('MIDDLE')
    row.label:SetWordWrap(false)
    local function paint(hovered)
        local chosen = row.page == self.page
        local warm = hovered and not chosen and Kit.Look() == 'forever'
        Kit.SetTint(row.band, chosen and 0.16 or hovered and not warm and 0.07 or 0)
        Kit.Hover(row.light, warm)
        local color = chosen and 'accent' or (row.open or hovered) and 'text' or 'muted'
        Kit.Paint(row.label, color)
        Kit.Paint(row.icon.texture, chosen and 'accent' or 'muted')
        Kit.Paint(row.icon.label, chosen and 'accent' or 'muted')
    end
    row.Paint = paint
    row:SetScript('OnEnter', function() paint(true) end)
    row:SetScript('OnLeave', function() paint(false) end)
    row:SetScript('OnClick', function() self:SetPage(row.page) end)
    Kit.Tooltip(row, function() return Kit.CutOff(row.label) and row.label:GetText() or nil end)
    self.navRows[index] = row
    return row
end

-- items: { { page, name, open, icon }, ... }; the ones from `places` on go under "Places".
function List:LayoutNav(items, places)
    local f, nav = self.frame, self.frame.nav
    local inset = Kit.BorderInset()
    self:FitHeader()
    local left = inset + NAV_INSET
    local titleBottom = Kit.Top(f) + f.title:GetHeight()
    -- The game's frame already says "Wanderlist".
    nav.title:SetShown(not Kit.Framed())
    nav.title:ClearAllPoints()
    nav.title:SetPoint('BOTTOMLEFT', nav, 'TOPLEFT', left + NAV_PAD, -titleBottom)
    nav.shade:ClearAllPoints()
    nav.shade:SetPoint('TOPLEFT', inset, -(Kit.Framed() and ns.Native.STRIP or inset))
    nav.shade:SetPoint('BOTTOMRIGHT', 0, inset)
    local top = Kit.Framed() and Kit.Top(f) or titleBottom + HEADER_GAP
    local plated = Kit.Plated()
    local plate = Kit.HeadingHeight('plate')
    local heading = plated and NAV_PLATE_GAP + plate + 4 or NAV_HEADING
    local scroll = nav.scroller.scroll
    scroll:ClearAllPoints()
    scroll:SetPoint('TOPLEFT', left, -top)
    local view = f:GetHeight() - top - PAD
    local full = #items * NAV_ROW + (#items >= places and heading or 0)
    local right = full > view and Kit.BarRoom() + 4 or NAV_INSET
    local width = NAV - left - right
    scroll:SetPoint('BOTTOMRIGHT', -right, PAD)

    local y = 0
    nav.places:SetShown(#items >= places and not plated)
    if plated and not nav.plate then nav.plate = Kit.Plate(nav.scroller.content, 'Places') end
    if nav.plate then nav.plate:SetShown(plated and #items >= places) end
    for index, item in ipairs(items) do
        if index == places then
            nav.places:ClearAllPoints()
            if plated then
                nav.plate:SetPoint('TOPLEFT', 0, -(y + NAV_PLATE_GAP))
                nav.plate:Fit(width)
            else
                nav.places:SetPoint('BOTTOMLEFT', nav.scroller.content, 'TOPLEFT', NAV_PAD, -(y + NAV_HEADING - 6))
            end
            y = y + heading
        end
        local row = self:NavRow(index)
        row.page, row.open = item.page, item.open > 0
        row.icon:SetShown(item.icon ~= nil)
        if item.icon then row.icon:Set(item.icon, '') end
        row.label:SetText(Kit.Escape(item.name))
        row.count:SetText(row.open and tostring(item.open) or '')
        row:SetWidth(width)
        row:ClearAllPoints()
        row:SetPoint('TOPLEFT', 0, -y)
        row.Paint(row:IsMouseOver())
        row:Show()
        y = y + NAV_ROW
    end
    for index = #items + 1, #self.navRows do self.navRows[index]:Hide() end
    nav.scroller:SetContentHeight(full, width, view)
end

---------------------------------------------------------------- arranging

local TOOLS_INSET, TOOLS_RAISE = 12, 4
-- The lines at the top, the buttons beside them, and the form under them. In
-- the game's frame its strip says "Wanderlist" and holds the X, so the title
-- line stays only where it says something else.
function List:PlaceHeader()
    local f, id = self.frame, self.layoutID
    local left, top = self.contentLeft, Kit.Top(f)
    self.framed = Kit.Framed()
    for _, part in ipairs({ f.title, f.here, f.form, f.more }) do part:ClearAllPoints() end
    if self.framed then
        f.more:SetPoint('TOPRIGHT', -TOOLS_INSET, TOOLS_RAISE - top)
    else
        f.more:SetPoint('RIGHT', f.close, 'LEFT', -2, 0)
    end

    local header = f.title
    f.title:SetShown(id == 'here' or id == 'pages' or not self.framed)
    if id == 'here' then
        f.here:SetPoint('TOPLEFT', left, -top)
        f.here:SetPoint('RIGHT', f.find, 'LEFT', -8, 0)
        f.title:SetPoint('TOPLEFT', f.here, 'BOTTOMLEFT', 0, -6)
        f.title:SetPoint('RIGHT', f, 'RIGHT', -PAD, 0)
    elseif f.title:IsShown() then
        f.title:SetPoint('TOPLEFT', left, -top)
        f.title:SetPoint('RIGHT', f.find, 'LEFT', -8, 0)
        if id ~= 'pages' then
            f.here:SetPoint('TOPLEFT', f.title, 'BOTTOMLEFT', 0, -8)
            f.here:SetPoint('RIGHT', f, 'RIGHT', -PAD, 0)
            header = f.here
        end
    else
        f.here:SetPoint('TOPLEFT', left, -top)
        f.here:SetPoint('RIGHT', f.find, 'LEFT', -8, 0)
        header = f.here
    end
    f.form:SetPoint('TOPLEFT', header, 'BOTTOMLEFT', 0, -HEADER_GAP)
    f.form:SetPoint('RIGHT', f, 'RIGHT', -PAD, 0)
end

-- Puts the window's parts where the chosen layout has them.
function List:Arrange()
    local f, id = self.frame, app:Get('windowLayout')
    local layout = LAYOUTS[id]
    if self.selecting then self:SetSelecting(false) end
    ns.TaskCard:Hide()
    self:CloseSearch()
    self:CancelEdit()
    self.layoutID, self.layout = id, layout
    self.kind, self.page = 'all', 'here'

    local left = PAD + (id == 'pages' and NAV or 0)
    self.contentLeft = left
    f.tabs:SetShown(id == 'tabs')
    f.nav:SetShown(id == 'pages')
    f.here:SetShown(id ~= 'pages')
    -- These two are titled by the place, so that's what stands out.
    local big = (id == 'here' or id == 'pages') and { size = BIG_TITLE } or nil
    Kit.Check(app.fonts:Apply(f.title, 'heading', big))

    self:PlaceHeader()
    self.shownKinds, self.anyKinds = nil, nil
    self:PlaceBars()

    Kit.UseSize(f, id == 'pages' and PAGES_SIZE or SIZE)
    self:PlaceTabs()
    self.formReady = false
    self:UpdateForm()
    self:UpdateToolbar()
    self.scroller.bar:SetValue(0)
end

-- What you can do with the picked tasks: one line, or two even rows when the
-- window is too narrow for that.
local ACTION_GAP, ACTION_PAD_MIN, ACTION_MAX = 6, 6, 120
function List:LayoutActions(width)
    if not self.selecting then return end
    local f = self.frame
    local buttons, text = f.actionButtons, 0
    f.selDone.label:SetText('Mark done')
    for _, button in ipairs(buttons) do text = text + math.ceil(button.label:GetStringWidth()) end
    local spare = (width - text - ACTION_GAP * (#buttons - 1)) / #buttons
    local columns = spare >= ACTION_PAD_MIN * 2 and #buttons or 2
    local x, y = 0, 0
    for index, button in ipairs(buttons) do
        local own = math.ceil(button.label:GetStringWidth()) + spare
        button.fixedWidth = columns == 2 and (width - ACTION_GAP) / 2 or math.min(ACTION_MAX, own)
        button:Fit()
        button:ClearAllPoints()
        button:SetPoint('TOPLEFT', x, -y)
        x = x + button.fixedWidth + ACTION_GAP
        if index % columns == 0 then x, y = 0, y + button:GetHeight() + ACTION_GAP end
    end
    f.actions:SetHeight(y - ACTION_GAP + (Kit.Framed() and f.filters:GetHeight() == TAB_LINE and TAB_LINE - buttons[1]:GetHeight() or 0))
end

-- The task area spans the same width as the form, minus room for the
-- scrollbar while it's showing.
function List:FitScroller(withBar)
    local f, scroll = self.frame, self.scroller.scroll
    local bar = withBar and Kit.BarRoom() or 0
    local full = (f:GetWidth() or GRID.WIDTH) - self.contentLeft - PAD
    if self.layout.filters then self:LayoutFilters(full) end
    self:LayoutActions(full)
    self:LayoutGoals(full)
    local above = self:PlaceBars()
    scroll:ClearAllPoints()
    scroll:SetPoint('TOPLEFT', above, 'BOTTOMLEFT', 0, -6)
    scroll:SetPoint('BOTTOMRIGHT', f, 'BOTTOMRIGHT', -PAD - bar, PAD)
    return full - bar
end

---------------------------------------------------------------- what's shown

function List:SetKind(kind)
    ns.TaskCard:Close()
    self.kind = kind
    self.scroller.bar:SetValue(0)
    self:Render()
end

function List:SetPage(page)
    ns.TaskCard:Close()
    self.page = page
    self.scroller.bar:SetValue(0)
    self:Render()
end

-- Progress bars go with farming goals, where they're all that's listed.
function List:ShowsBars()
    if self.layoutID == 'pages' then return self.page == 'farming' end
    return self.kind == 'farming'
end

-- 'all', a kind, or in Two pages, a page.
function List:View()
    if self.layoutID == 'pages' then return self.page end
    return self.kind
end

-- Whether All leaves this task out.
function List:Hides(task)
    return self:View() == 'all' and not app:Get('farmingInAll') and Views.Is(task, 'farming')
end

local function listed(tasks, kind) return Views.Listed(tasks, kind, not app:Get('farmingInAll')) end

-- What the line about hidden goals says, and how many there are where the count
-- above it counts.
function List:CountHidden(tasks, here)
    self.goalsText, self.goalsShorter, self.hiddenHere = nil, nil, 0
    if self:View() ~= 'all' then return end
    local _, hidden = listed(tasks, 'all')
    if #hidden == 0 then return end
    self.hiddenHere = #hidden
    local added, atHere = self.addedGoal and 'Added. ' or '', ''
    if self.layoutID == 'here' then
        self.hiddenHere = #Views.Here(hidden, here).tasks
        if self.hiddenHere > 0 then atHere = ', ' .. self.hiddenHere .. ' here' end
    end
    self.goalsText = added .. Views.CountText('farming', #hidden) .. ' hidden' .. atHere
    -- For where there's little room, longest first.
    local short = added .. #hidden .. (#hidden == 1 and ' goal' or ' goals') .. ' hidden'
    self.goalsShorter = { short .. atHere, short }
end

local function progress(task)
    local have = task.item and ns.Shopping.Count(task.item.id)
    return have and have / task.item.count
end

-- Sections for one kind of task: shopping by where to buy it, repeating tasks
-- by their reset, farming goals once each, the rest by zone.
local function byKind(tasks, kind, here)
    local shown, zone = listed(tasks, kind), here.zone
    if kind == 'farming' then return Views.Goals(shown, here, progress) end
    if kind == 'repeating' then return Views.Resets(shown) end
    return Groups.Build(shown, zone, kind == 'shopping')
end

function List:HereSections(tasks, here)
    local f = self.frame
    local shown = listed(tasks, self.kind)
    local now, rest = Views.Here(shown, here)
    local state = ns.hereState:Read()
    local subzone = state.label:match('^(.-), ') or ''
    f.here:SetText(subzone ~= '' and Kit.Escape(subzone) or 'You are in')
    f.title:SetText(here.zone ~= '' and Kit.Escape(here.zone) or 'Wanderlist')
    if self.kind == 'farming' then return byKind(tasks, 'farming', here) end
    local sections = {}
    if #now.tasks > 0 then sections[1] = now end
    for index, section in ipairs(Groups.Build(rest, '')) do
        section.bare = true
        section.heading = index == 1
        sections[#sections + 1] = section
    end
    return sections
end

-- The page's own tasks, and the nav beside them.
function List:PageSections(tasks, here, all)
    local now = Views.Here(tasks, here)
    local places = Groups.Build(tasks, here.zone)
    local items = { { page = 'here', name = 'Here', open = now.open, icon = Kit.ICONS.here } }
    for _, kind in ipairs(Views.KINDS) do
        if self.shownKinds[kind] then
            items[#items + 1] = {
                page = kind, name = Views.NAMES[kind], open = Views.Open((listed(tasks, kind))),
                icon = Kit.KindIcon(kind),
            }
        end
    end
    local first, title = #items + 1, nil
    for _, section in ipairs(places) do
        local page = 'place:' .. section.key
        items[#items + 1] = { page = page, name = section.name, open = section.open }
        if page == self.page then title = section.name end
    end
    -- A place whose tasks are all done keeps its page while you're on it.
    if self.page:find('^place:') and not title then
        local place = Views.Place(all, self.page:sub(#'place:' + 1))
        if place then
            title = place.name
            items[#items + 1] = { page = self.page, name = title, open = 0 }
        end
    end
    -- The last task for the place you're looking at is gone.
    if self.page:find('^place:') and not title then self.page = 'here' end
    self:LayoutNav(items, first)

    local sections
    if self.page == 'here' then
        title = here.zone ~= '' and here.zone or 'Here'
        sections = #now.tasks > 0 and { now } or {}
    elseif Views.NAMES[self.page] then
        title = TITLES[self.page] or Views.NAMES[self.page]
        sections = byKind(tasks, self.page, here)
    else
        local place = Views.Place(tasks, self.page:sub(#'place:' + 1))
        sections = { place }
    end
    self.frame.title:SetText(Kit.Escape(title))
    return sections, self.page
end

-- The tasks of the kind or page on show.
function List:InView(tasks, here)
    if self.layoutID ~= 'pages' then return Views.OfKind(tasks, self.kind) end
    if self.page == 'here' then return (Views.Here(tasks, here)).tasks end
    if Views.NAMES[self.page] then return Views.OfKind(tasks, self.page) end
    local place = Views.Place(tasks, self.page:sub(#'place:' + 1))
    return place and place.tasks or {}
end

-- "You are in Goldshire, Elwynn Forest", or as much of it as fits.
function List:SayWhere(label)
    local here = self.frame.here
    here:SetText(label ~= '' and ('You are in ' .. label) or ' ')
    for _, shorter in ipairs({ label, (label:match('^(.-), ')) }) do
        if not Kit.CutOff(here) then return end
        here:SetText(shorter)
    end
end

-- The sections to show and what to say when there are none; also fills in
-- the header. all: the done ones too.
function List:SectionsFor(tasks, here, all)
    local f, label = self.frame, ns.hereState:Read().label
    self.shownKinds, self.anyKinds = self:ShownKinds(tasks)
    self:SayWhere(label)
    f.title:SetText('Wanderlist')
    local sections, view = nil, self.kind
    if self.layoutID == 'here' then
        sections = self:HereSections(tasks, here)
    elseif self.layoutID == 'pages' then
        sections, view = self:PageSections(tasks, here, all)
    elseif self.layoutID == 'tabs' then
        self:PlaceTabs()
        for _, tab in ipairs(self.tabs) do Kit.SelectButton(tab, tab.kind == self.kind) end
        f.title:SetText(TITLES[self.kind] or Views.NAMES[self.kind])
        sections = byKind(tasks, self.kind, here)
    else
        sections = self.kind == 'farming' and byKind(tasks, 'farming', here)
            or Groups.Build(listed(tasks, self.kind), here.zone)
    end
    self:CountHidden(tasks, here)
    if #all == 0 then return sections, EMPTY.none end
    if #tasks == 0 then return sections, EMPTY.done end
    if view == 'here' then return sections, 'Nothing to do in ' .. (here.zone ~= '' and here.zone or 'this place') .. '.' end
    if self.goalsText then return sections, EMPTY.goals end
    return sections, EMPTY[view] or EMPTY.all
end

-- Makes sure a task is on show: the kind or page it's on, its section open.
-- key: the section to show it in (default: its first location's). A goal All
-- leaves out stays hidden unless there's a key, which means someone asked for it.
function List:ShowTask(task, key)
    self:CloseSearch()
    -- Farming goals have no section per place to show it in.
    if not Views.Is(task, self.kind) or key and self.kind == 'farming' then self.kind = 'all' end
    if self.layoutID == 'pages' then
        local page = self.page
        local here = Views.Here({ task }, self:HereNow())
        local shown = page == 'here' and #here.tasks > 0
            or Views.NAMES[page] ~= nil and Views.Is(task, page)
            or page == 'place:' .. Groups.KeyOfPlace(task.place)
        if key then self.page = 'place:' .. key elseif not shown then self.page = 'all' end
    end
    if self:Hides(task) then
        if key then self.kind = 'farming' end
        return
    end
    local keys = { [key or Groups.KeyOfPlace(task.place)] = true }
    if not key then keys[Groups.ServiceKey(task.place)] = true end
    for section in pairs(keys) do
        if not self:IsOpen(section) then self:SetSectionCollapsed(section, false) end
    end
end

-- The side the tabs are on and how far they stick out, for a task's card.
function List:TabsBeside()
    if self.layoutID ~= 'tabs' or not self.frame.tabs:IsShown() then return nil, 0 end
    return self.tabsSide, TAB
end

-- The location a new task starts with: the place whose page you're on.
function List:PagePlace()
    local key = self.layoutID == 'pages' and self.page:match('^place:(.+)$')
    if not key or key == Groups.NONE then return nil end
    return ns.Locator.ZonePlaceNamed(key) or self.sectionByKey[key] and Groups.SectionPlace(self.sectionByKey[key])
end

---------------------------------------------------------------- the ... menu

function List:OpenWindowMenu(owner)
    Kit.Menu(owner, function(root)
        root:CreateButton('Add from quest log...', function() ns.QuestPicker:Open() end)
        local layouts = root:CreateButton('Window layout')
        for _, choice in ipairs(List.LAYOUT_CHOICES) do
            layouts:CreateRadio(choice.label, function() return app:Get('windowLayout') == choice.value end, function()
                Kit.Check(app:Set('windowLayout', choice.value))
            end)
        end
        root:CreateCheckbox('Show farming goals in All', function() return app:Get('farmingInAll') end, function()
            Kit.Check(app:Set('farmingInAll', not app:Get('farmingInAll')))
        end)
        root:CreateDivider()
        root:CreateButton('Settings', function() Kit.Check(ns.options:Open()) end)
    end)
end
