-- Location pickers. Both search every zone, subzone, dungeon and raid, or offer where you are
-- and your map pin, and share this code:
--   ns.PlacePicker    a dialog with its own search box, opened beside a button
--                     (a task's "Set location..."). Up/Down or Tab move the
--                     selection, Enter picks, Escape closes.
--   ns.PlaceDropdown  a list hanging under the task list's Location field. The
--                     field does the typing and keys (see ListWindow.lua) and
--                     drives it with SetQuery, Move and ChooseSelected.
local _, ns = ...
local app, Kit = ns.app, ns.Kit

local Picker = {}
Picker.__index = Picker

local LIMIT = 50
local ROW_GAP = 6
local DIALOG_WIDTH, DIALOG_HEIGHT = 320, 380
local DROPDOWN_HEIGHT = 240

local function New(name, dialog)
    return setmetatable({ name = name, dialog = dialog, rows = {}, items = {}, selected = 0, query = '' }, Picker)
end

function Picker:Build()
    if self.frame then return self.frame end
    local f = CreateFrame('Frame', self.name, UIParent, 'BackdropTemplate')
    self.frame = f
    f:Hide()
    f:SetFrameStrata('FULLSCREEN_DIALOG')
    f:SetToplevel(true)
    f:EnableMouse(true)
    if self.dialog then Kit.Titled(f, 'Choose a location') else Kit.Dialog(f) end
    -- Both open over the list, so the list mustn't show through.
    Kit.Solid(f)
    local pad = self.dialog and Kit.PAD or 8

    f.hint = Kit.Text(f, 'muted', 'muted')
    f.hint:SetPoint('BOTTOMLEFT', pad, pad)
    f.hint:SetPoint('RIGHT', f, 'RIGHT', -pad, 0)
    f.hint:SetWordWrap(false)

    local scroller = Kit.Scroller(f)
    self.scroller = scroller
    scroller:SetCorner(f, -pad, pad + 24)

    if not self.dialog then
        -- Width comes from the field it hangs under (see Open).
        f:SetHeight(DROPDOWN_HEIGHT)
        scroller.scroll:SetPoint('TOPLEFT', pad, -pad)
    else
        f:SetSize(DIALOG_WIDTH, DIALOG_HEIGHT)
        if UISpecialFrames then table.insert(UISpecialFrames, self.name) end

        f.close = Kit.CloseButton(f)

        local input = Kit.Input(f, 'search', 60)
        f.input = input
        input:SetPoint('TOPLEFT', f.title, 'BOTTOMLEFT', 0, -12)
        input:SetPoint('RIGHT', f, 'RIGHT', -pad, 0)
        input.placeholder = Kit.Text(input, 'control', 'muted')
        input.placeholder:SetPoint('LEFT', 8, 0)
        input.placeholder:SetPoint('RIGHT', -8, 0)
        input.placeholder:SetWordWrap(false)
        input.placeholder:SetText('Search for a place...')
        Kit.FocusRing(input)
        input:HookScript('OnTextChanged', function(box)
            box.placeholder:SetShown(box:GetText() == '')
            self:SetQuery(box:GetText())
        end)
        input:SetScript('OnEnterPressed', function() self:ChooseSelected() end)
        input:SetScript('OnEscapePressed', function() f:Hide() end)
        input:SetScript('OnTabPressed', function() self:Move(Kit.ShiftDown() and -1 or 1) end)
        input:HookScript('OnArrowPressed', function(_, key)
            if key == 'UP' then self:Move(-1) elseif key == 'DOWN' then self:Move(1) end
        end)
        scroller.scroll:SetPoint('TOPLEFT', input, 'BOTTOMLEFT', 0, -10)
    end

    f:HookScript('OnShow', function() self:Activate() end)
    f:HookScript('OnHide', function() self:Deactivate() end)
    return f
end

-- The row Enter picks: on the game's light in Forever, else with a mark beside it.
local function markRow(row, selected)
    row.light:Set(selected and row.light.art and 1 or 0)
    row.marker:SetShown(selected and not row.light.art)
end

function Picker:Row(index)
    local row = self.rows[index]
    if row then return row end
    row = CreateFrame('Button', nil, self.scroller.content)
    row:RegisterForClicks('LeftButtonUp')
    row:SetScript('OnClick', function(button) self:Choose(button.index) end)
    row:SetScript('OnEnter', function(button) self:Select(button.index, true) end)

    row.marker = row:CreateTexture(nil, 'ARTWORK')
    row.marker:SetColorTexture(1, 1, 1, 1)
    Kit.Check(app.ui:Color(row.marker, 'accent'))
    row.marker:SetWidth(2)
    row.marker:SetPoint('TOPLEFT', 0, 0)
    row.marker:SetPoint('BOTTOMLEFT', 0, ROW_GAP)
    row.light = Kit.Light(row, 'chosen', 0)
    row.light:ClearAllPoints()
    row.light:SetPoint('TOPLEFT', 0, ROW_GAP / 2)
    row.light:SetPoint('BOTTOMRIGHT', 0, ROW_GAP / 2)

    row.name = Kit.Text(row, 'body', 'text')
    row.name:SetPoint('TOPLEFT', 10, 0)
    row.name:SetWordWrap(false)
    row.detail = Kit.Text(row, 'muted', 'muted')
    row.detail:SetPoint('TOPLEFT', row.name, 'BOTTOMLEFT', 0, -2)
    row.detail:SetWordWrap(false)

    self.rows[index] = row
    return row
end

function Picker:ServiceItem(service)
    local data = ns.ServiceData[service]
    local item = data.forItem and self.item or nil
    return {
        name = data.label, detail = ns.Locator.ServiceDetail(service, item), place = ns.Services.Place(service, item),
    }
end

-- Items shown before anything is typed: no location, where you are, any bank and such, map pin.
function Picker:QuickItems()
    local items = {}
    if self.allowNone then
        items[#items + 1] = { name = 'No location', detail = 'The task is not tied to a place', none = true }
    end
    local here = ns.Locator.Here()
    if here and here.instanceID then
        items[#items + 1] = { name = here.zone, detail = 'Where you are: this ' .. here.instanceKind, capture = 'zone' }
    elseif here and here.zone ~= '' then
        items[#items + 1] = { name = here.zone, detail = 'Where you are: whole zone', capture = 'zone' }
        if here.subzone ~= '' and here.subzone ~= here.zone then
            items[#items + 1] = { name = here.subzone, detail = 'Where you are: subzone of ' .. here.zone, capture = 'subzone' }
        end
        items[#items + 1] = {
            name = 'This spot', detail = string.format('Where you are: within %d yards', app:Get('spotRadius')),
            capture = 'spot',
        }
    end
    for _, service in ipairs(ns.Services.List(self.item)) do items[#items + 1] = self:ServiceItem(service) end
    local pin = ns.Locator.MapPin(app:Get('spotRadius'))
    if pin then
        items[#items + 1] = { name = pin.label, detail = 'Your map pin', mapPin = true }
    else
        items[#items + 1] = { name = 'Map pin', detail = 'Ctrl-click the world map to place one', disabled = true }
    end
    return items
end

-- Shows matches for query, or the quick items when it's blank. The first
-- usable item is selected, so Enter picks the best match.
function Picker:SetQuery(query)
    self.query = query or ''
    self:Refresh()
end

function Picker:Refresh()
    local f = self.frame
    if not f or not f:IsShown() then return end
    local items
    if self.query:match('%S') then
        items = {}
        local wanted = ns.Search.Normalize(self.query)
        for _, service in ipairs(self.item and ns.Services.List(self.item) or {}) do
            local data = ns.ServiceData[service]
            if data.forItem and ns.Search.Normalize(data.label):find(wanted, 1, true) then
                items[#items + 1] = self:ServiceItem(service)
            end
        end
        for _, entry in ipairs(ns.Locator.Search(self.query, LIMIT)) do
            items[#items + 1] = {
                name = entry.name,
                detail = entry.zone and ('Zone, ' .. entry.detail) or entry.detail,
                place = entry.place,
            }
        end
        f.hint:SetText(#items == 0 and 'No matches' or (#items >= LIMIT and 'Showing the first ' .. LIMIT .. ' matches' or ' '))
    else
        items = self:QuickItems()
        f.hint:SetText('Type to search zones, subzones, dungeons and raids')
    end
    self.items = items
    self.selected = 0
    self:Move(1)
    self:Render()
    self.scroller.bar:SetValue(0)
end

function Picker:Render()
    local width = self.scroller:Width()
    local y = 0
    for index, item in ipairs(self.items) do
        local row = self:Row(index)
        row.index = index
        row:ClearAllPoints()
        row:SetPoint('TOPLEFT', 0, -y)
        row:SetWidth(width)
        row.name:SetWidth(width - 14)
        row.name:SetText(Kit.Escape(item.name))
        row.detail:SetWidth(width - 14)
        row.detail:SetText(Kit.Escape(item.detail or ''))
        row:SetAlpha(item.disabled and 0.45 or 1)
        markRow(row, index == self.selected)
        local height = row.name:GetStringHeight() + 2 + row.detail:GetStringHeight() + ROW_GAP
        row:SetHeight(height)
        row.top, row.height = y, height
        row:Show()
        y = y + height
    end
    for index = #self.items + 1, #self.rows do self.rows[index]:Hide() end
    self.scroller:SetContentHeight(y)
end

-- hover: selection follows the mouse without scrolling the list.
function Picker:Select(index, hover)
    if not self.items[index] or self.items[index].disabled then return end
    self.selected = index
    for i, row in ipairs(self.rows) do markRow(row, i == index and row:IsShown()) end
    local row = self.rows[index]
    if hover or not row or not row.top then return end
    local bar, view = self.scroller.bar, self.scroller.scroll:GetHeight()
    local offset = bar:GetValue()
    if row.top < offset then
        bar:SetValue(row.top)
    elseif row.top + row.height > offset + view then
        bar:SetValue(row.top + row.height - view)
    end
end

-- Moves the selection by delta, skipping disabled items and wrapping around.
function Picker:Move(delta)
    local count = #self.items
    if count == 0 then
        self.selected = 0
        return
    end
    local index = self.selected
    for _ = 1, count do
        index = index + delta
        if index < 1 then index = count elseif index > count then index = 1 end
        if not self.items[index].disabled then
            self:Select(index)
            return
        end
    end
end

-- Returns true if a place (or "No location") was chosen.
function Picker:Choose(index)
    local item = self.items[index]
    if not item or item.disabled then return false end
    local place, err
    if item.none then
        place = nil
    elseif item.capture then
        place, err = ns.Locator.Capture(item.capture, app:Get('spotRadius'))
    elseif item.mapPin then
        place, err = ns.Locator.MapPin(app:Get('spotRadius'))
    else
        place = item.place
    end
    if err then
        ns.Notify(err)
        return false
    end
    local onChoose = self.onChoose
    self.frame:Hide()
    if onChoose then onChoose(place) end
    return true
end

function Picker:ChooseSelected()
    return self:Choose(self.selected)
end

function Picker:Activate()
    if self.view then self.view:Cancel() end
    self.view = app:Scope()
    self.view:Watch(app:SelectAppearance(function(value) return value end), function()
        Kit.Check(self.view:After(0, 'render', function() self:Render() end))
    end)
end

function Picker:Deactivate()
    if self.view then
        self.view:Cancel()
        self.view = nil
    end
    if self.placement then
        self.placement:Cancel()
        self.placement = nil
    end
    self.onChoose = nil
    self.anchor = nil
end

-- options:
--   title      dialog only: its heading (default: "Choose a location")
--   allowNone  offer "No location"
--   item       the ID of the task's item, to offer any vendor that sells it
--   onChoose   function(place|nil), called after the picker closes
--   right      dropdown only: frame whose right edge the list stretches to
--   query      dropdown only: initial search text
function Picker:Open(anchor, options)
    local f = self:Build()
    if f:IsShown() then f:Hide() end
    self.allowNone = options.allowNone == true
    self.item = options.item
    f:SetScale(app:Get('scale'))
    -- Start below the anchor. A frame with no anchor point has no position, and
    -- PlacePopup measures the frame itself, so without this it silently leaves
    -- the picker unplaced (and invisible).
    f:ClearAllPoints()
    f:SetPoint('TOPLEFT', anchor, 'BOTTOMLEFT', 0, -4)
    if not self.dialog then f:SetPoint('TOPRIGHT', options.right or anchor, 'BOTTOMRIGHT', 0, -4) end
    f:SetClampedToScreen(true)
    f:Show()
    self.onChoose = options.onChoose
    self.anchor = anchor

    if self.dialog then
        -- Then move it beside the anchor, keeping it on screen.
        local placed, handle = app.layout:PlacePopup(f, anchor, { preferredSide = 'right', fallbackSide = 'left', margin = 8 })
        if placed then
            self.placement = handle
            local refreshed, err = handle:Refresh()
            if not refreshed then app.log:Debug('Picker stays below its button: ' .. tostring(err and err.message)) end
        end
        Kit.SetTitle(f, options.title or 'Choose a location')
        f.input:SetText('')
        f.input.placeholder:Show()
        f.input:SetFocus()
    end
    self:SetQuery(options.query or '')
end

function Picker:IsOpen()
    return self.frame ~= nil and self.frame:IsShown()
end

function Picker:Close()
    if self:IsOpen() then self.frame:Hide() end
end

ns.PlacePicker = New('WanderlistPlacePicker', true)
ns.PlaceDropdown = New('WanderlistPlaceDropdown', false)
