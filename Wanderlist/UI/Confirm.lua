-- A small confirmation box, like the game's "Delete this item?":
--   Delete 3 tasks?
--   This can't be undone.
--                         [Cancel] [Delete]
-- Escape or Cancel closes it without doing anything. Our own frame rather
-- than the game's StaticPopup, so the game's popups stay untouched.
local _, ns = ...
local app, Kit = ns.app, ns.Kit

local Confirm = {}
ns.Confirm = Confirm

local WIDTH = 300
local PAD = Kit.PAD

function Confirm:Build()
    if self.frame then return self.frame end
    local f = CreateFrame('Frame', 'WanderlistConfirm', UIParent, 'BackdropTemplate')
    self.frame = f
    f:Hide()
    f:SetSize(WIDTH, 112)
    f:SetFrameStrata('FULLSCREEN_DIALOG')
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    Kit.Check(app.ui:Style(f, 'dialog'))
    Kit.Solid(f)
    if UISpecialFrames then table.insert(UISpecialFrames, 'WanderlistConfirm') end

    f.title = Kit.Text(f, 'heading', 'accent')
    f.title:SetPoint('TOPLEFT', PAD, -PAD)
    f.title:SetPoint('RIGHT', f, 'RIGHT', -PAD, 0)
    f.body = Kit.Text(f, 'body', 'text')
    f.body:SetPoint('TOPLEFT', f.title, 'BOTTOMLEFT', 0, -8)
    f.body:SetPoint('RIGHT', f, 'RIGHT', -PAD, 0)
    f.body:SetWordWrap(true)

    f.confirm = Kit.Button(f, {
        label = 'Delete', variant = 'destructive', width = 96,
        onClick = function() self:Choose() end,
    })
    f.confirm:SetPoint('BOTTOMRIGHT', -PAD, PAD)
    f.cancel = Kit.Button(f, {
        label = 'Cancel', variant = 'secondary', width = 96,
        onClick = function() f:Hide() end,
    })
    f.cancel:SetPoint('RIGHT', f.confirm, 'LEFT', -8, 0)
    f:HookScript('OnHide', function() self.onConfirm = nil end)
    return f
end

-- spec = { title, body, confirm = button label, onConfirm = fn }
function Confirm:Open(spec)
    local f = self:Build()
    f:SetScale(app:Get('scale'))
    f.title:SetText(spec.title or 'Are you sure?')
    f.body:SetText(spec.body or '')
    f.confirm.label:SetText(spec.confirm or 'OK')
    self.onConfirm = spec.onConfirm
    f:ClearAllPoints()
    f:SetPoint('CENTER', UIParent, 'CENTER', 0, 120)
    local height = PAD * 2 + f.title:GetStringHeight() + 8 + f.body:GetStringHeight() + 16 + 24
    f:SetHeight(math.max(96, height))
    f:Show()
    f:Raise()
end

function Confirm:Choose()
    local run = self.onConfirm
    self.frame:Hide()
    if run then run() end
end

function Confirm:IsOpen()
    return self.frame ~= nil and self.frame:IsShown()
end
