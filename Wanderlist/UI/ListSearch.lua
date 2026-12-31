-- Searching the list. The magnifying glass by the title turns the task box into
-- a search box, and what matches takes the list's place until you close it:
--   [ bank...                          ]  Close
--   3 found                             Select
--   [ ] Deposit gold                          >
--       Any bank
--   Done
--   [x] Empty the bank
-- It starts from every task; the filters, tabs and pages narrow it. A new task
-- you were typing is still there afterwards. Matching is Core/Search.lua.
local _, ns = ...
local Kit, Search, Views = ns.Kit, ns.Search, ns.Views
local List = ns.List

local MAX_QUERY = 80

function List:BuildSearch()
    local f = self.frame
    f.find = Kit.Button(f, {
        label = 'Find', icon = Kit.ICONS.search, variant = 'ghost', size = 'icon',
        tooltip = { 'Search tasks', "Find tasks by their text, place or item." },
        onClick = function() if self.finding then self:CloseSearch() else self:OpenSearch() end end,
    })
    f.find:SetPoint('RIGHT', f.more, 'LEFT', -2, 0)

    f.closeSearch = Kit.Button(f.form, {
        label = 'Close', variant = 'link', size = 'sm', onClick = function() self:CloseSearch() end,
    })
    f.closeSearch:SetPoint('RIGHT', f.input, 'RIGHT', f.closeSearch.sizeSpec.pad, 0)

    local search = Kit.Input(f.form, 'searchTasks', MAX_QUERY)
    f.search = search
    search:SetPoint('TOPLEFT')
    search:SetPoint('RIGHT', f.closeSearch, 'LEFT', 0, 0)
    Kit.Placeholder(search, 'Search tasks and places...')
    Kit.FocusRing(search)
    search:HookScript('OnTextChanged', function(box) self:SetQuery(box:GetText()) end)
    search:SetScript('OnEnterPressed', function(box) box:ClearFocus() end)
    search:SetScript('OnEscapePressed', function() self:CloseSearch() end)
    local function tab(box) Kit.FocusNext({ search, f.closeSearch.focus }, box, Kit.ShiftDown()) end
    search:SetScript('OnTabPressed', tab)
    Kit.Focusable(f.closeSearch):SetScript('OnTabPressed', tab)

    f.searchAll = Kit.Button(self.scroller.content, {
        label = 'Search all tasks', variant = 'link', size = 'sm', onClick = function() self:SearchEverything() end,
    })
    f.searchAll:Hide()
    self:ShowSearchBox()
end

-- The search box or the task box: they share one place.
function List:ShowSearchBox()
    local f, finding = self.frame, self.finding ~= nil
    f.search:SetShown(finding)
    f.closeSearch:SetShown(finding)
    f.input:SetShown(not finding)
end

function List:OpenSearch()
    if self.finding then return self.frame.search:SetFocus() end
    self:CancelEdit()
    self:CloseLocations()
    if self.selecting then self:SetSelecting(false) end
    ns.TaskCard:Close()
    self.finding = { query = '', kind = self.kind, page = self.page }
    self.kind, self.page = 'all', 'all'
    self:ShowSearchBox()
    self:UpdateForm()
    self.scroller.bar:SetValue(0)
    self:Render()
    self.frame.search:SetFocus()
end

-- Back to the list as it was.
function List:CloseSearch()
    local finding = self.finding
    if not finding then return end
    self.finding = nil
    self.kind, self.page = finding.kind, finding.page
    if self.selecting then self:SetSelecting(false) end
    ns.TaskCard:Close()
    local f = self.frame
    f.search:SetText('')
    f.search:ClearFocus()
    self:ShowSearchBox()
    self:UpdateForm()
    self.scroller.bar:SetValue(0)
    self:Render()
end

function List:SetQuery(text)
    if not self.finding or text == self.finding.query then return end
    self.finding.query = text
    ns.TaskCard:Close()
    self.scroller.bar:SetValue(0)
    self:RequestRender()
end

function List:SearchEverything()
    if self.layoutID == 'pages' then self:SetPage('all') else self:SetKind('all') end
end

-- What matches, as sections for LayoutSections; or nil while nothing is typed.
-- all: every task the character can see. Also returns what to say when nothing
-- matches, and whether searching every task would.
function List:SearchSections(all, here)
    local query = self.finding and self.finding.query
    if not query or Search.Normalize(query) == '' then return nil end
    -- A task just ticked keeps its place for a moment, so it's searched as open.
    local function find(tasks)
        local searched = {}
        for index, task in ipairs(tasks) do
            searched[index] = self.settling[task.id]
                and setmetatable({ done = false }, { __index = task }) or task
        end
        return Search.Tasks(searched, query)
    end
    local byID = {}
    for _, task in ipairs(all) do byID[task.id] = task end
    local open = { key = '#found', plain = true, tasks = {}, places = {}, zone = '' }
    local done = { key = '#foundDone', plain = true, tasks = {}, places = {}, zone = '', heading = 'Done' }
    for _, hit in ipairs(find(self:InView(all, here))) do
        local section = hit.task.done and done or open
        section.tasks[#section.tasks + 1] = byID[hit.task.id]
        section.places[hit.task.id] = hit.place
    end
    local sections = {}
    for _, section in ipairs({ open, done }) do
        if #section.tasks > 0 then sections[#sections + 1] = section end
    end
    if #sections > 0 then return sections end

    local view = self.kind
    if self.layoutID == 'pages' then view = self.page end
    local typed = Kit.Escape(query:match('^%s*(.-)%s*$'))
    if view ~= 'all' and #find(all) > 0 then
        local name = Views.NAMES[view]
        local what = view == 'quests' and 'quests' or name and name:lower() .. ' tasks' or 'tasks here'
        return sections, string.format('No %s match "%s".', what, typed), true
    end
    return sections, string.format('No tasks match "%s". Try part of a task, a place or an item.', typed), false
end

-- text, safe to show, with the words you typed in the accent color.
function List:Highlight(text)
    local parts, at = {}, 1
    for _, range in ipairs(Search.Ranges(text, self.finding.query)) do
        parts[#parts + 1] = Kit.Escape(text:sub(at, range[1] - 1))
        parts[#parts + 1] = Kit.ColorText(Kit.Escape(text:sub(range[1], range[2])), 'accent')
        at = range[2] + 1
    end
    parts[#parts + 1] = Kit.Escape(text:sub(at))
    return table.concat(parts)
end
