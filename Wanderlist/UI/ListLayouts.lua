-- The list window's layouts (the windowLayout setting): where its parts go and
-- which tasks they show. The parts are made in UI/ListWindow.lua.
--   here      what you can do where you are, then everywhere else, folded
--   filter    a word per kind of task above the list
--   tabs      an icon per kind of task down the window's side
--   pages     a wide window: views and places on the left, tasks on the right
-- Every one has the same form, toolbar and footer in the same places.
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
    none = 'No tasks yet. Type one in the box and choose a location, and Wanderlist reminds you when you get there.',
    all = 'Nothing here.',
    shopping = 'Nothing to buy. To add something, type "Buy 20 " and Shift-click the item.',
    farming = 'Nothing to farm. To add something, type a goal like "Gather 40 Copper Ore".',
    quests = 'No quests on your list. The ! at the top adds them from your quest log.',
    repeating = 'No repeating tasks. To make a task repeat, right-click it and choose When.',
}

local WORD_GAP, WORD_GAP_MIN, WORD_HEIGHT = 16, 8, 20
local TAB, TAB_GAP, TAB_TOP = 36, 6, 48
-- The left page of Two pages: its rows' highlight sits NAV_INSET in from the
-- page's edges, and their icons, in line with its title, NAV_PAD in from that.
local NAV, NAV_ROW, NAV_HEADING, NAV_INSET, NAV_PAD = 216, 28, 34, 6, 8
local NAV_ICON = 16
-- Under the title, and between the form, the filters and the toolbar.
local HEADER_GAP, BLOCK_GAP = 12, 10
local BIG_TITLE = 22

local function kindIcon(kind) return Kit.ICONS[kind == 'all' and 'list' or kind] end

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
            label = Views.NAMES[kind], icon = kindIcon(kind), variant = 'tab', size = 'icon-xl',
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
    nav.title = Kit.Text(nav, 'heading', 'accent')
    nav.title:SetText('Wanderlist')
    nav.scroller = Kit.Scroller(nav)
    nav.places = Kit.Text(nav.scroller.content, 'muted', 'muted')
    nav.places:SetText('Places')
    self.navRows = {}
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
    word:SetScript('OnEnter', function()
        if self.kind ~= kind then Kit.Paint(word.label, 'text') end
    end)
    word:SetScript('OnLeave', function() Kit.Paint(word.label, self.kind == kind and 'accent' or 'muted') end)
    return word
end

-- Spreads the words over one line, closer together when it's narrow, and onto
-- another line when they still don't fit.
function List:LayoutFilters(width)
    local total = 0
    for _, word in ipairs(self.words) do
        word:SetWidth(math.ceil(word.label:GetStringWidth()))
        total = total + word:GetWidth()
    end
    local gap = math.max(WORD_GAP_MIN, math.min(WORD_GAP, math.floor((width - total) / (#self.words - 1))))
    local x, y = 0, 0
    for _, word in ipairs(self.words) do
        if x > 0 and x + word:GetWidth() > width then x, y = 0, y + WORD_HEIGHT + 4 end
        word:ClearAllPoints()
        word:SetPoint('TOPLEFT', x, -y)
        x = x + word:GetWidth() + gap
        word.line:SetShown(word.kind == self.kind)
        Kit.Paint(word.label, word.kind == self.kind and 'accent' or word:IsMouseOver() and 'text' or 'muted')
    end
    self.frame.filters:SetHeight(y + WORD_HEIGHT)
end

-- The tabs hang off the window's right side, or its left when that's where
-- there's room on the screen.
function List:PlaceTabs()
    local f = self.frame
    if self.layoutID ~= 'tabs' then return end
    local left = f:GetLeft()
    local right = left and (left + f:GetWidth() + TAB) * f:GetEffectiveScale()
    f.tabs:ClearAllPoints()
    if right and right > UIParent:GetWidth() * UIParent:GetEffectiveScale() then
        f.tabs:SetPoint('TOPRIGHT', f, 'TOPLEFT', 0, -TAB_TOP)
    else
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
        Kit.SetTint(row.band, chosen and 0.16 or hovered and 0.07 or 0)
        local color = chosen and 'accent' or (row.open or hovered) and 'text' or 'muted'
        Kit.Paint(row.label, color)
        Kit.Paint(row.icon.texture, chosen and 'accent' or 'muted')
        Kit.Paint(row.icon.label, chosen and 'accent' or 'muted')
    end
    row.Paint = paint
    row:SetScript('OnEnter', function() paint(true) end)
    row:SetScript('OnLeave', function() paint(false) end)
    row:SetScript('OnClick', function() self:SetPage(row.page) end)
    self.navRows[index] = row
    return row
end

-- items: { { page, name, open, icon }, ... }; the ones from `places` on go under "Places".
function List:LayoutNav(items, places)
    local f, nav = self.frame, self.frame.nav
    local inset = Kit.BorderInset()
    self:FitHeader()
    local left = inset + NAV_INSET
    local titleBottom = PAD + f.title:GetHeight()
    nav.title:ClearAllPoints()
    nav.title:SetPoint('BOTTOMLEFT', nav, 'TOPLEFT', left + NAV_PAD, -titleBottom)
    nav.shade:ClearAllPoints()
    nav.shade:SetPoint('TOPLEFT', inset, -inset)
    nav.shade:SetPoint('BOTTOMRIGHT', 0, inset)
    local top = titleBottom + HEADER_GAP
    local scroll = nav.scroller.scroll
    scroll:ClearAllPoints()
    scroll:SetPoint('TOPLEFT', left, -top)
    local view = f:GetHeight() - top - PAD
    local full = #items * NAV_ROW + (#items >= places and NAV_HEADING or 0)
    local right = full > view and GRID.BAR + 4 or NAV_INSET
    local width = NAV - left - right
    scroll:SetPoint('BOTTOMRIGHT', -right, PAD)

    local y = 0
    nav.places:SetShown(#items >= places)
    for index, item in ipairs(items) do
        if index == places then
            nav.places:ClearAllPoints()
            nav.places:SetPoint('BOTTOMLEFT', nav.scroller.content, 'TOPLEFT', NAV_PAD, -(y + NAV_HEADING - 6))
            y = y + NAV_HEADING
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

-- Puts the window's parts where the chosen layout has them.
function List:Arrange()
    local f, id = self.frame, app:Get('windowLayout')
    local layout = LAYOUTS[id]
    if self.selecting then self:SetSelecting(false) end
    self:CancelEdit()
    self.layoutID, self.layout = id, layout
    self.kind, self.page = 'all', 'here'

    local left = PAD + (id == 'pages' and NAV or 0)
    self.contentLeft = left
    f.filters:SetShown(layout.filters == true)
    f.tabs:SetShown(id == 'tabs')
    f.nav:SetShown(id == 'pages')
    f.here:SetShown(id ~= 'pages')
    -- These two are titled by the place, so that's what stands out.
    local big = (id == 'here' or id == 'pages') and { size = BIG_TITLE } or nil
    Kit.Check(app.fonts:Apply(f.title, 'heading', big))

    for _, part in ipairs({ f.title, f.here, f.form, f.filters, f.toolbar, f.showDone, f.actions }) do part:ClearAllPoints() end

    local header = f.title
    if id == 'here' then
        f.here:SetPoint('TOPLEFT', left, -PAD)
        f.here:SetPoint('RIGHT', f.quests, 'LEFT', -8, 0)
        f.title:SetPoint('TOPLEFT', f.here, 'BOTTOMLEFT', 0, -6)
        f.title:SetPoint('RIGHT', f, 'RIGHT', -PAD, 0)
    else
        f.title:SetPoint('TOPLEFT', left, -PAD)
        f.title:SetPoint('RIGHT', f.quests, 'LEFT', -8, 0)
        if id ~= 'pages' then
            f.here:SetPoint('TOPLEFT', f.title, 'BOTTOMLEFT', 0, -8)
            f.here:SetPoint('RIGHT', f, 'RIGHT', -PAD, 0)
            header = f.here
        end
    end

    f.form:SetPoint('TOPLEFT', header, 'BOTTOMLEFT', 0, -HEADER_GAP)
    f.form:SetPoint('RIGHT', f, 'RIGHT', -PAD, 0)
    header = f.form
    if layout.filters then
        f.filters:SetPoint('TOPLEFT', header, 'BOTTOMLEFT', 0, -BLOCK_GAP - 4)
        f.filters:SetPoint('RIGHT', f, 'RIGHT', -PAD, 0)
        header = f.filters
    end
    f.toolbar:SetPoint('TOPLEFT', header, 'BOTTOMLEFT', 0, -BLOCK_GAP)
    f.toolbar:SetPoint('RIGHT', f, 'RIGHT', -PAD, 0)
    f.showDone:SetPoint('BOTTOMLEFT', left, PAD + 3)
    f.actions:SetPoint('BOTTOMLEFT', left, PAD)
    f.actions:SetPoint('RIGHT', f, 'RIGHT', -PAD, 0)

    Kit.UseSize(f, id == 'pages' and PAGES_SIZE or SIZE)
    self:PlaceTabs()
    self.formReady = false
    self:UpdateForm()
    self:UpdateSelectionBar()
    self.scroller.bar:SetValue(0)
end

-- The task area spans the same width as the form, minus room for the
-- scrollbar while it's showing (BAR: its 6 gap plus 8 width).
function List:FitScroller(withBar)
    local f, scroll = self.frame, self.scroller.scroll
    local bar = withBar and GRID.BAR or 0
    local full = (f:GetWidth() or GRID.WIDTH) - self.contentLeft - PAD
    if self.layout.filters then self:LayoutFilters(full) end
    scroll:ClearAllPoints()
    scroll:SetPoint('TOPLEFT', f.toolbar, 'BOTTOMLEFT', 0, -6)
    scroll:SetPoint('BOTTOMRIGHT', f, 'BOTTOMRIGHT', -PAD - bar, PAD + GRID.FOOTER + 12)
    return full - bar
end

---------------------------------------------------------------- what's shown

function List:SetKind(kind)
    self.kind = kind
    self.scroller.bar:SetValue(0)
    self:Render()
end

function List:SetPage(page)
    self.page = page
    self.scroller.bar:SetValue(0)
    self:Render()
end

-- Progress bars go on the page of farming goals, where they're all it lists.
function List:ShowsBars()
    return self.layoutID == 'tabs' and self.kind == 'farming' or self.layoutID == 'pages' and self.page == 'farming'
end

-- Sections for one kind of task: shopping by where to buy it, repeating tasks
-- by their reset, the rest by zone.
local function byKind(tasks, kind, zone)
    local shown = Views.OfKind(tasks, kind)
    if kind == 'repeating' then return Views.Resets(shown) end
    return Groups.Build(shown, zone, kind == 'shopping')
end

function List:HereSections(tasks, here)
    local f = self.frame
    local shown = Views.OfKind(tasks, self.kind)
    local now, rest = Views.Here(shown, here)
    local state = ns.hereState:Read()
    local subzone = state.label:match('^(.-), ') or ''
    f.here:SetText(subzone ~= '' and Kit.Escape(subzone) or 'You are in')
    f.title:SetText(here.zone ~= '' and Kit.Escape(here.zone) or 'Wanderlist')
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
function List:PageSections(tasks, here)
    local now = Views.Here(tasks, here)
    local places = Groups.Build(tasks, here.zone)
    local items = { { page = 'here', name = 'Here', open = now.open, icon = Kit.ICONS.here } }
    for _, kind in ipairs(Views.KINDS) do
        items[#items + 1] = {
            page = kind, name = Views.NAMES[kind], open = Views.Open(Views.OfKind(tasks, kind)),
            icon = kindIcon(kind),
        }
    end
    local first, title = #items + 1, nil
    for _, section in ipairs(places) do
        local page = 'place:' .. section.key
        items[#items + 1] = { page = page, name = section.name, open = section.open }
        if page == self.page then title = section.name end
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
        sections = byKind(tasks, self.page, here.zone)
    else
        sections = { Views.Place(tasks, self.page:sub(#'place:' + 1)) }
    end
    self.frame.title:SetText(Kit.Escape(title))
    return sections, self.page
end

-- The sections to show and what to say when there are none; also fills in
-- the header.
function List:SectionsFor(tasks, here)
    local f, label = self.frame, ns.hereState:Read().label
    f.here:SetText(label ~= '' and ('You are in ' .. label) or ' ')
    f.title:SetText('Wanderlist')
    local sections, view = nil, self.kind
    if self.layoutID == 'here' then
        sections = self:HereSections(tasks, here)
    elseif self.layoutID == 'pages' then
        sections, view = self:PageSections(tasks, here)
    elseif self.layoutID == 'tabs' then
        self:PlaceTabs()
        for _, tab in ipairs(self.tabs) do Kit.SelectButton(tab, tab.kind == self.kind) end
        f.title:SetText(TITLES[self.kind] or Views.NAMES[self.kind])
        sections = byKind(tasks, self.kind, here.zone)
    else
        sections = Groups.Build(Views.OfKind(tasks, self.kind), here.zone)
    end
    if #tasks == 0 then return sections, EMPTY.none end
    if view == 'here' then return sections, 'Nothing to do in ' .. (here.zone ~= '' and here.zone or 'this place') .. '.' end
    return sections, EMPTY[view] or EMPTY.all
end

-- Makes sure a task is on show: the kind or page it's on, its section open.
-- key: the section to show it in (default: its first location's).
function List:ShowTask(task, key)
    if not Views.Is(task, self.kind) then self.kind = 'all' end
    if self.layoutID == 'pages' then
        local page = self.page
        local here = Views.Here({ task }, self:HereNow())
        local shown = page == 'here' and #here.tasks > 0
            or Views.NAMES[page] ~= nil and Views.Is(task, page)
            or page == 'place:' .. Groups.KeyOfPlace(task.place)
        if key then self.page = 'place:' .. key elseif not shown then self.page = 'all' end
    end
    local keys = { [key or Groups.KeyOfPlace(task.place)] = true }
    if not key then keys[Groups.ServiceKey(task.place)] = true end
    for section in pairs(keys) do
        if not self:IsOpen(section) then self:SetSectionCollapsed(section, false) end
    end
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
        root:CreateTitle('Window layout')
        for _, choice in ipairs(List.LAYOUT_CHOICES) do
            root:CreateRadio(choice.label, function() return app:Get('windowLayout') == choice.value end, function()
                Kit.Check(app:Set('windowLayout', choice.value))
            end)
        end
    end)
end
