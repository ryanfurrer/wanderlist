-- What's new: after an update, the release notes since the version you had.
--   What's new in Wanderlist      [X]
--   v0.4.0
--   New
--     •  Waypoints: a task pinned to a spot...
--   [x] Show this after updates      [Close]
-- At the first login on a new version, a chat line links here, and the window
-- opens too unless the whatsNewAfterUpdate setting is off. /wl new opens it
-- any time. The notes are Data/Changelog.lua, built from CHANGELOG.md.
local _, ns = ...
local app, Kit, Changelog = ns.app, ns.Kit, ns.Changelog

local WhatsNew = { lines = {} }
ns.WhatsNew = WhatsNew

local WIDTH, MAX_BODY = 420, 360
local PAD = Kit.PAD
-- The list's grid: headings at the edge, bullets where checkboxes go, text at TEXT_X.
local BULLET_X, TEXT_X = 8, 34
local ITEM_GAP, SECTION_GAP, RELEASE_GAP = 6, 12, 18
local FOOTER = 24
local BODY_WIDTH = WIDTH - PAD * 2 - 14
local LINK = 'addon:Wanderlist:whatsnew'
-- Wait a moment after the loading screen, so the chat line lands after the
-- game's own login messages and the window after the list opens.
local LOGIN_DELAY = 2

function WhatsNew:Build()
    if self.frame then return self.frame end
    local f = CreateFrame('Frame', 'WanderlistWhatsNew', UIParent, 'BackdropTemplate')
    self.frame = f
    f:Hide()
    f:SetSize(WIDTH, 200)
    f:SetFrameStrata('DIALOG')
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    Kit.Dialog(f)
    Kit.Solid(f)
    if UISpecialFrames then table.insert(UISpecialFrames, 'WanderlistWhatsNew') end

    f.title = Kit.Text(f, 'heading', 'accent')
    f.title:SetPoint('TOPLEFT', PAD, -PAD)
    f.title:SetText("What's new in Wanderlist")
    f.close = Kit.CloseButton(f)
    f.version = Kit.Text(f, 'muted', 'muted')
    f.version:SetPoint('TOPLEFT', f.title, 'BOTTOMLEFT', 0, -6)

    self.scroller = Kit.Scroller(f)
    local scroll = self.scroller.scroll
    scroll:SetPoint('TOPLEFT', f.version, 'BOTTOMLEFT', 0, -SECTION_GAP)
    scroll:SetWidth(BODY_WIDTH)

    f.done = Kit.Button(f, { label = 'Close', width = 84, onClick = function() f:Hide() end })
    f.done:SetPoint('BOTTOMRIGHT', -PAD, PAD)
    f.again = Kit.LabeledCheckbox(f, 'whatsNewAfterUpdate', 'Show this after updates', function(box)
        Kit.Check(app:Set('whatsNewAfterUpdate', box:GetChecked() and true or false))
    end)
    f.again:SetPoint('LEFT', f, 'BOTTOMLEFT', PAD, PAD + FOOTER / 2)
    Kit.Tooltip(f.again, 'Show this after updates',
        "Opens this window the first time you log in after Wanderlist updates. When off, only a line in chat links to it.")

    f:HookScript('OnShow', function() self:Activate() end)
    f:HookScript('OnHide', function() self:Deactivate() end)
    return f
end

-- Font strings by kind, made once: 'release' and 'section' headings, and
-- 'item' lines with a bullet.
local STYLE = {
    release = { font = 'control', color = 'accent' },
    section = { font = 'control', color = 'muted' },
    item = { font = 'body', color = 'text' },
}

function WhatsNew:Line(kind, index)
    local pool = self.lines[kind]
    if not pool then
        pool = {}
        self.lines[kind] = pool
    end
    local line = pool[index]
    if line then return line end
    local content, style = self.scroller.content, STYLE[kind]
    line = { text = Kit.Text(content, style.font, style.color) }
    line.text:SetWordWrap(true)
    if kind == 'item' then
        line.bullet = Kit.Text(content, 'body', 'accent')
        line.bullet:SetText('•')
    end
    pool[index] = line
    return line
end

local function bold(text) return Kit.ColorText(text, 'accent') end

function WhatsNew:Render()
    local f, releases = self.frame, self.releases or {}
    f.again:SetChecked(app:Get('whatsNewAfterUpdate'))
    f.again:FitLabel()
    f.version:SetText(releases[1] and releases[1].version or '')

    local width = BODY_WIDTH
    local content = self.scroller.content
    local rows, y, used = {}, 0, {}
    local function add(kind, text, gap)
        used[kind] = (used[kind] or 0) + 1
        local line = self:Line(kind, used[kind])
        if #rows > 0 then y = y + gap end
        local x = kind == 'item' and TEXT_X or 0
        line.text:ClearAllPoints()
        line.text:SetPoint('TOPLEFT', content, 'TOPLEFT', x, -y)
        line.text:SetWidth(width - x)
        line.text:SetText(text)
        line.text:Show()
        if line.bullet then
            line.bullet:ClearAllPoints()
            line.bullet:SetPoint('TOPLEFT', content, 'TOPLEFT', BULLET_X, -y)
            line.bullet:Show()
        end
        local height = math.max(1, line.text:GetStringHeight() or 0)
        rows[#rows + 1] = { frame = line.text, y = y, height = height }
        if line.bullet then rows[#rows + 1] = { frame = line.bullet, y = y, height = height } end
        y = y + height
    end

    for r, release in ipairs(releases) do
        if #releases > 1 then add('release', release.version, RELEASE_GAP) end
        for s, section in ipairs(release.sections) do
            add('section', Kit.Escape(section.title), (s == 1 and r > 1) and ITEM_GAP or SECTION_GAP)
            for _, item in ipairs(section.items) do
                add('item', Changelog.Inline(Kit.Escape(item), bold), ITEM_GAP)
            end
        end
    end
    for kind, pool in pairs(self.lines) do
        for index = (used[kind] or 0) + 1, #pool do
            pool[index].text:Hide()
            if pool[index].bullet then pool[index].bullet:Hide() end
        end
    end

    local top = PAD + (f.title:GetStringHeight() or 0) + 6 + (f.version:GetStringHeight() or 0) + SECTION_GAP
    local bottom = SECTION_GAP + FOOTER + PAD
    local body = math.min(y, MAX_BODY)
    f:SetHeight(top + body + bottom)
    self.scroller.scroll:SetHeight(body)
    self.scroller:SetItems(rows)
    self.scroller:SetContentHeight(y, width, body)
end

function WhatsNew:Activate()
    if self.view then self.view:Cancel() end
    local view = app:Scope()
    self.view = view
    view:Watch(app:SelectAppearance(function(value) return value end), function()
        Kit.Check(view:After(0, 'render', function() self:Render() end))
    end)
    view:Watch(app:SelectSettings(function(values) return values.whatsNewAfterUpdate end), function(on)
        self.frame.again:SetChecked(on)
    end)
    self:Render()
end

function WhatsNew:Deactivate()
    if self.view then self.view:Cancel() end
    self.view = nil
end

-- Opens the window with `releases` (newest first), or the newest release's notes.
function WhatsNew:Open(releases)
    local f = self:Build()
    self.releases = releases or { ns.CHANGELOG[1] }
    f:SetScale(app:Get('scale'))
    f:ClearAllPoints()
    f:SetPoint('CENTER', UIParent, 'CENTER', 0, 60)
    if f:IsShown() then self:Render() else f:Show() end
    f:Raise()
end

function WhatsNew:IsOpen()
    return self.frame ~= nil and self.frame:IsShown()
end

local function link(text)
    return '|cffd4b87b|H' .. LINK .. '|h[' .. text .. ']|h|r'
end

-- The game passes clicks on addon links ("|Haddon:...|h") to EventRegistry's
-- SetItemRef event (ItemRefHandlersShared.lua in the game's UI).
if EventRegistry and EventRegistry.RegisterCallback then
    EventRegistry:RegisterCallback('SetItemRef', function(_, clicked)
        if clicked == LINK then WhatsNew:Open(WhatsNew.pending) end
    end, WhatsNew)
end

-- Once per login: compare this version with the one Wanderlist ran last.
-- WanderlistLastVersion is account-wide (Wanderlist.toc), so every character
-- and settings profile shares it.
function WhatsNew:CheckLogin()
    local current = app.version
    local action = Changelog.OnLogin(WanderlistLastVersion, current, ns.firstInstall)
    if not action then return end
    local seen = WanderlistLastVersion
    WanderlistLastVersion = current
    if action ~= 'show' then return end
    local releases = Changelog.Since(ns.CHANGELOG, seen, current)
    if #releases == 0 then return end
    self.pending = releases
    ns.Notify('Updated to ' .. current .. '. ' .. link("See what's new"))
    if app:Get('whatsNewAfterUpdate') then self:Open(releases) end
end

local scope = app:Scope('whats-new')
local function inCombat() return InCombatLockdown and InCombatLockdown() end
local checked = false
local function afterLoading()
    if checked then return end
    if inCombat() then return end
    checked = true
    WhatsNew:CheckLogin()
end
Kit.Check(scope:Event('PLAYER_ENTERING_WORLD', function()
    Kit.Check(scope:After(LOGIN_DELAY, 'check', afterLoading))
end))
Kit.Check(scope:Event('PLAYER_REGEN_ENABLED', afterLoading))
