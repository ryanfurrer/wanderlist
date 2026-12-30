-- /wanderlist buttons: every button variant in every size, and the primary
-- look (Add: default with primary = true), for checking them in each skin.
-- Point at, press and click them to see their states; the last column is
-- disabled. Not part of the normal UI. The top row tries out looks for the
-- primary button everywhere, until the next reload (Kit.MAIN_LOOKS).
--
--   Buttons                                                        [x]
--   Main button  [As it is] [Solid] [Tint] [Line]     Showing: Solid
--   default      [xs] [sm] [ default ] [  lg  ]  [] [] [] []  [+ Add] [Off]
--   outline      ...
local _, ns = ...
local app, Kit = ns.app, ns.Kit

local Gallery = {}
ns.Gallery = Gallery

local PAD = Kit.PAD
local NAME = 96      -- width of the variant name column
local COLUMN_GAP, ROW_GAP = 10, 12

local function cells()
    local list = {}
    for _, size in ipairs(Kit.BUTTON_SIZES) do
        local square = size:find('^icon') ~= nil
        list[#list + 1] = { size = size, label = square and '+' or 'Button', icon = square and Kit.ICONS.plus or nil }
    end
    list[#list + 1] = { size = 'default', label = 'Add', icon = Kit.ICONS.plus }
    list[#list + 1] = { size = 'default', label = 'Disabled', disabled = true }
    return list
end

function Gallery:Build()
    if self.frame then return self.frame end
    local f = CreateFrame('Frame', 'WanderlistButtonGallery', UIParent, 'BackdropTemplate')
    self.frame = f
    f:Hide()
    f:SetFrameStrata('DIALOG')
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag('LeftButton')
    f:SetScript('OnDragStart', function(frame) frame:StartMoving() end)
    f:SetScript('OnDragStop', function(frame) frame:StopMovingOrSizing() end)
    f:SetClampedToScreen(true)
    Kit.Dialog(f)
    if UISpecialFrames then table.insert(UISpecialFrames, 'WanderlistButtonGallery') end
    f:SetPoint('CENTER')
    f.close = Kit.CloseButton(f)

    f.title = Kit.Text(f, 'heading', 'accent')
    f.title:SetPoint('TOPLEFT', PAD, -PAD)
    f.title:SetText('Buttons')
    f.hint = Kit.Text(f, 'muted', 'muted')
    f.hint:SetPoint('TOPLEFT', f.title, 'BOTTOMLEFT', 0, -8)
    f.hint:SetText('Every variant and size. Point at and press them to check their states; the last column is disabled.')

    f.looks = Kit.Text(f, 'body', 'text')
    f.looks:SetText('Main button')
    f.look = Kit.Text(f, 'muted', 'muted')
    self.lookButtons = {}
    for index, look in ipairs(Kit.MAIN_LOOKS) do
        self.lookButtons[index] = Kit.Button(f, {
            label = look.label, variant = 'secondary',
            onClick = function() self:ShowLook(look) end,
        })
    end
    self:ShowLook(Kit.MAIN_LOOKS[1])

    -- Build every button first, then line them up in columns as wide as
    -- their widest button.
    local layout = cells()
    self.rows = {}
    -- The variants, then default with primary = true (Add's look).
    local kinds = {}
    for _, variant in ipairs(Kit.BUTTON_VARIANTS) do kinds[#kinds + 1] = { name = variant, variant = variant } end
    kinds[#kinds + 1] = { name = 'primary', variant = 'default', primary = true }
    for _, kind in ipairs(kinds) do
        local variant = kind.variant
        local row = { variant = variant, buttons = {} }
        row.name = Kit.Text(f, 'body', 'muted')
        row.name:SetText(kind.name)
        for index, cell in ipairs(layout) do
            local button = Kit.Button(f, {
                label = cell.label, icon = cell.icon, variant = variant, size = cell.size, primary = kind.primary,
                tooltip = { kind.name .. ', ' .. cell.size },
                onClick = function() end,
            })
            if cell.disabled then button:SetEnabled(false) end
            row.buttons[index] = button
        end
        self.rows[#self.rows + 1] = row
    end
    self:Layout()
    f:HookScript('OnHide', function()
        if self.view then self.view:Cancel() end
        self.view = nil
    end)
    return f
end

function Gallery:ShowLook(look)
    Kit.SetMainLook(look.id)
    self.frame.look:SetText('Showing: ' .. look.label .. '. Forever keeps its red button.')
end

-- Positions everything; also run when fonts change (button widths follow).
function Gallery:Layout()
    local f = self.frame
    local widths, rowHeight = {}, 0
    for _, row in ipairs(self.rows) do
        for index, button in ipairs(row.buttons) do
            widths[index] = math.max(widths[index] or 0, button:GetWidth() or 0)
            rowHeight = math.max(rowHeight, button:GetHeight() or 0)
        end
    end
    local top = PAD + (f.title:GetStringHeight() or 0) + 8 + (f.hint:GetStringHeight() or 0) + 16
    local y, right = top, 0
    f.looks:ClearAllPoints()
    f.looks:SetPoint('LEFT', f, 'TOPLEFT', PAD, -(y + rowHeight / 2))
    local lookX = PAD + NAME
    for _, button in ipairs(self.lookButtons) do
        button:ClearAllPoints()
        button:SetPoint('LEFT', f, 'TOPLEFT', lookX, -(y + rowHeight / 2))
        lookX = lookX + (button:GetWidth() or 0) + COLUMN_GAP
    end
    f.look:ClearAllPoints()
    f.look:SetPoint('LEFT', f, 'TOPLEFT', lookX + 6, -(y + rowHeight / 2))
    y = y + rowHeight + ROW_GAP * 2
    for _, row in ipairs(self.rows) do
        row.name:ClearAllPoints()
        row.name:SetPoint('LEFT', f, 'TOPLEFT', PAD, -(y + rowHeight / 2))
        local x = PAD + NAME
        for index, button in ipairs(row.buttons) do
            button:ClearAllPoints()
            button:SetPoint('CENTER', f, 'TOPLEFT', x + widths[index] / 2, -(y + rowHeight / 2))
            x = x + widths[index] + COLUMN_GAP
        end
        right = math.max(right, x - COLUMN_GAP)
        y = y + rowHeight + ROW_GAP
    end
    local width = math.max(right + PAD, PAD * 2 + (f.hint:GetStringWidth() or 0))
    f:SetSize(width, y - ROW_GAP + PAD)
end

function Gallery:Toggle()
    local f = self:Build()
    if f:IsShown() then
        f:Hide()
        return
    end
    f:Show()
    if self.view then self.view:Cancel() end
    self.view = app:Scope()
    self.view:Watch(app:SelectAppearance(function(value) return value end), function()
        Kit.Check(self.view:After(0, 'layout', function() self:Layout() end))
    end)
end
