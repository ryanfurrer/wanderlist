-- The quick-add box: Alt-click the world map or minimap (UI/MapPins.lua) and
-- it opens at the click with that place filled in.
--   New task                     [X]
--   Goldshire, Elwynn Forest  Change
--   [ task                    ][Add]
-- Enter adds and closes it; Escape closes it.
local _, ns = ...
local app, Kit = ns.app, ns.Kit

local QuickAdd = {}
ns.QuickAdd = QuickAdd

local WIDTH, HEIGHT = 320, 116
local PAD = Kit.PAD

function QuickAdd:Build()
    if self.frame then return self.frame end
    local f = CreateFrame('Frame', 'WanderlistQuickAdd', UIParent, 'BackdropTemplate')
    self.frame = f
    f:Hide()
    f:SetSize(WIDTH, Kit.HeightForLine(HEIGHT))
    -- Above the world map, which can fill the screen.
    f:SetFrameStrata('FULLSCREEN_DIALOG')
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    Kit.Titled(f, 'New task')
    Kit.Solid(f)
    if UISpecialFrames then table.insert(UISpecialFrames, 'WanderlistQuickAdd') end

    f.close = Kit.CloseButton(f)

    -- The place, and a link to pick another one beside it.
    f.where = Kit.Text(f, 'muted', 'muted')
    f.where:SetPoint('TOPLEFT', f.title, 'BOTTOMLEFT', 0, -8)
    f.where:SetWidth(WIDTH - PAD * 2 - 64)
    f.where:SetWordWrap(false)
    f.change = Kit.Button(f, {
        label = 'Change', variant = 'link', size = 'sm',
        tooltip = { 'Change location', 'Search for another place, or take the task off the map.' },
        onClick = function() self:ChangePlace() end,
    })
    f.change:SetPoint('LEFT', f.where, 'RIGHT', 4, 0)

    f.add = Kit.Button(f, { label = 'Add', width = 64, primary = true, onClick = function() self:Submit() end })
    f.add:SetPoint('BOTTOMRIGHT', -PAD, PAD)
    local input = Kit.Input(f, 'quickAddTask', ns.TaskStore.MAX_TEXT)
    f.input = input
    input:SetPoint('BOTTOMLEFT', PAD, PAD)
    input:SetPoint('RIGHT', f.add, 'LEFT', -6, 0)
    Kit.Placeholder(input, 'New task...')
    Kit.FocusRing(input)
    ns.Shopping.Listen(input)
    input:HookScript('OnTextChanged', function() self:UpdateForm() end)
    input:SetScript('OnEnterPressed', function() self:Submit() end)
    input:SetScript('OnEscapePressed', function() f:Hide() end)

    f:HookScript('OnHide', function()
        input:ClearFocus()
        ns.PlacePicker:Close()
    end)
    app:Scope('quick-add'):Watch(app:SelectAppearance(function(value) return value end), function()
        f:SetHeight(Kit.HeightForLine(HEIGHT))
    end)
    return f
end

function QuickAdd:UpdateForm()
    local f = self.frame
    f.add:SetEnabled(f.input:GetText():match('%S') ~= nil)
end

function QuickAdd:SetPlace(place)
    self.place = place
    self.frame.where:SetText(Kit.Escape(place and place.label or 'No location'))
end

-- Opens the box for `place`, its corner at the cursor, kept on screen.
function QuickAdd:Open(place)
    local f = self:Build()
    ns.PlacePicker:Close()
    f:SetScale(app:Get('scale'))
    self:SetPlace(place)
    f:ClearAllPoints()
    local x, y = GetCursorPosition()
    local scale = f:GetEffectiveScale()
    if x and y and scale and scale > 0 then
        f:SetPoint('TOPLEFT', UIParent, 'BOTTOMLEFT', x / scale + 12, y / scale - 12)
    else
        f:SetPoint('CENTER')
    end
    f.input:SetText('')
    f:Show()
    f:Raise()
    self:UpdateForm()
    f.input:SetFocus()
end

function QuickAdd:ChangePlace()
    ns.PlacePicker:Open(self.frame.change, {
        allowNone = true,
        onChoose = function(place)
            self:SetPlace(place)
            self.frame.input:SetFocus()
        end,
    })
end

function QuickAdd:Submit()
    local f = self.frame
    local text = f.input:GetText()
    if not text:match('%S') then return end
    local ok = ns.AddTask(text, self.place or false, ns.Shopping.ItemIn(f.input))
    if ok then f:Hide() end
end

function QuickAdd:IsOpen()
    return self.frame ~= nil and self.frame:IsShown()
end
