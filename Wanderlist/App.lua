-- App bootstrap: SND instance, settings, skins, shared state and task commands.
local ADDON, ns = ...
local SND = ns.SomethingNeedDoing

-- The version comes from the TOC, where the release packager writes the git tag
-- in place of @project-version@. A copy run straight from the repo says "dev".
local function addonVersion()
    local getMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local ok, version = pcall(getMetadata or error, ADDON, 'Version')
    if not ok or type(version) ~= 'string' or version == '' or version:find('@', 1, true) then return 'dev' end
    return version
end

local app = SND:NewAddon(ADDON, { version = addonVersion() })
ns.app = app

-- Settings are per SND profile (Profiles page in options). Tasks live separately
-- in WanderlistDB, owned by Core/TaskStore.lua.
app:Settings({
    savedVariables = { 'WanderlistSettings' },
    fields = {
        theme = {
            type = 'enum', default = 'forever', label = 'Skin',
            values = { 'minimal', 'minimalLight', 'forever', 'foreverLight' },
        },
        font = { type = 'font', default = 'Game tooltip', label = 'Font' },
        fontSize = { type = 'integer', default = 13, min = 10, max = 20, label = 'Text size' },
        scale = { type = 'number', default = 1, min = 0.6, max = 1.6, label = 'Window scale' },

        showCompleted = { type = 'boolean', default = true, label = 'Show completed tasks' },
        pinPrecision = { type = 'enum', default = 'zone', values = { 'zone', 'subzone', 'spot' }, label = 'Shift+Enter pins to' },
        spotRadius = { type = 'integer', default = 40, min = 10, max = 200, label = 'Spot radius (yards)' },
        newTasksAllCharacters = { type = 'boolean', default = false, label = 'New tasks are shared by all characters' },
        keepLocation = { type = 'boolean', default = false, label = 'Keep location for the next task' },
        -- Collapsed task list sections: zone names, one per line (Core/Groups.lua).
        collapsedZones = { type = 'string', default = '', maxLength = 4000 },

        minimapButton = { type = 'boolean', default = true, label = 'Show minimap button' },
        -- Position around the minimap, in degrees (0 = right, 90 = top).
        minimapAngle = { type = 'number', default = 200, min = 0, max = 360 },

        popupEnabled = { type = 'boolean', default = true, label = 'Show tasks when I arrive' },
        popupSound = { type = 'boolean', default = true, label = 'Play a sound' },
        popupWaitForCombat = { type = 'boolean', default = true, label = 'Stay out of the way in combat' },
        popupNearby = { type = 'boolean', default = true, label = 'Include tasks from the rest of the zone' },

        -- Window centers, in UIParent units from the screen center. Until a
        -- window is dragged (listMoved/popupMoved), it opens at its default
        -- spot instead (DEFAULT_CENTER in UI/ListWindow.lua and UI/Popup.lua).
        listX = { type = 'number', default = 0, min = -5000, max = 5000 },
        listY = { type = 'number', default = 0, min = -5000, max = 5000 },
        listMoved = { type = 'boolean', default = false },
        popupX = { type = 'number', default = 0, min = -5000, max = 5000 },
        popupY = { type = 'number', default = 0, min = -5000, max = 5000 },
        popupMoved = { type = 'boolean', default = false },
    },
})

-- Four skins, a dark and a light one per look:
--   minimal       SND's Modern palette: flat, thin borders.
--   minimalLight  the same, light.
--   forever       SND's WoW Forever preset. It must stay identical to the
--                 preset: that is what turns on the game's dialog artwork, so
--                 it can't be relabeled or recolored.
--   foreverLight  quest parchment: Kit draws the quest frame's paper inside the
--                 game's dialog border (Kit.Dialog), with dark ink colors.
-- Kit.Skin() says which look and shade the current one is.
local minimal = {}
for key, value in pairs(SND.Themes.modern) do minimal[key] = value end
minimal.label = 'Minimal'
ns.THEMES = {
    minimal = minimal,
    minimalLight = {
        label = 'Minimal Light', border = 'thin',
        colors = {
            surface = { 0.97, 0.97, 0.965, 0.98 }, border = { 0.78, 0.79, 0.81, 1 },
            accent = { 0.55, 0.40, 0.10, 1 }, text = { 0.10, 0.11, 0.13, 1 }, muted = { 0.40, 0.41, 0.44, 1 },
        },
    },
    forever = SND.Themes.forever,
    foreverLight = {
        label = 'WoW Forever Parchment', border = 'dialog',
        colors = {
            -- surface fills input boxes and checkboxes on the parchment.
            surface = { 0.96, 0.91, 0.79, 0.92 }, border = { 0.50, 0.37, 0.22, 1 },
            accent = { 0.47, 0.21, 0.05, 1 }, text = { 0.20, 0.13, 0.07, 1 }, muted = { 0.42, 0.31, 0.20, 1 },
        },
    },
}
app:Appearance({ defaultTheme = 'forever', themes = ns.THEMES })

-- Small read-only projections for views. TaskStore stays the source of truth.
ns.tasksState = app:State({ revision = 0 })
-- ids: tasks here. nearby: open tasks elsewhere in the zone (setting popupNearby).
ns.hereState = app:State({ label = '', zone = '', zoneMapID = 0, ids = {}, nearby = {} })

function ns.Notify(message)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage('|cffd4b87bWanderlist:|r ' .. tostring(message))
    end
end

local function text(value)
    return SND.Values.Readable(value) and type(value) == 'string' and value ~= '' and value or nil
end

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local results = { pcall(fn, ...) }
    if not results[1] then return nil end
    return unpack(results, 2)
end

-- Raw identity sources, for /wanderlist debug.
function ns.CharacterSources()
    local fullName, fullRealm = call(UnitFullName, 'player')
    return {
        UnitName = text(call(UnitName, 'player')),
        UnitFullName = text(fullName),
        UnitFullNameRealm = text(fullRealm),
        GetNormalizedRealmName = text(call(GetNormalizedRealmName)),
        GetRealmName = text(call(GetRealmName)),
    }
end

-- "Name-Realm" for the current character, or nil while the game hasn't said yet.
local character
function ns.CharacterKey()
    if character then return character end
    local s = ns.CharacterSources()
    local name = s.UnitFullName or s.UnitName
    local realm = s.UnitFullNameRealm or s.GetNormalizedRealmName
        or (s.GetRealmName and (s.GetRealmName:gsub('%s', '')))
    if name and name ~= UNKNOWNOBJECT and realm and realm ~= '' then
        character = name .. '-' .. realm
    end
    return character
end

app:OnReady(function()
    local db, err = ns.TaskStore.Normalize(WanderlistDB)
    if db then
        WanderlistDB = db
    else
        -- Unknown data (e.g. written by a newer version): keep it untouched and
        -- run with an empty, unsaved list instead of overwriting it.
        ns.dbError = err
        db = ns.TaskStore.Normalize(nil)
        app.log:Error(err)
        ns.Notify(err .. ' Your saved tasks were left untouched; changes this session will not be saved.')
    end
    ns.tasks = ns.TaskStore.New(db, time)
end)

-- Run a TaskStore command and publish the new revision to the views.
-- Returns ok, result like the store does; failures are reported in chat.
function ns.Command(method, ...)
    if not ns.tasks then return false, 'Wanderlist is still loading.' end
    local ok, result = ns.tasks[method](ns.tasks, ...)
    if not ok then
        ns.Notify(result)
        return false, result
    end
    local revision = ns.tasks:Revision()
    local published, err = ns.tasksState:Update(function(draft) draft.revision = revision end)
    if not published then app.log:Warn('Task view update failed: ' .. tostring(err and err.message)) end
    return true, result
end

-- Owner for a new task, following the "shared by all characters" setting.
-- Returns false when the task should be this character's but the character
-- isn't known: never fall back to shared silently.
function ns.NewTaskOwner()
    if app:Get('newTasksAllCharacters') then return true, nil end
    local character = ns.CharacterKey()
    if not character then
        return false, "Couldn't tell which character you're on, so the task wasn't added. Try again in a moment, or run /wanderlist debug."
    end
    return true, character
end

-- Where the player is, at the precision chosen in settings (Shift+Enter, /wanderlist here).
function ns.CaptureHere()
    return ns.Locator.Capture(app:Get('pinPrecision'), app:Get('spotRadius'))
end

-- where: nil/false (no location), true (where the player is now) or a place table.
function ns.AddTask(text, where)
    local known, owner = ns.NewTaskOwner()
    if not known then
        ns.Notify(owner)
        return false, owner
    end
    local place = type(where) == 'table' and where or nil
    if where == true then
        local err
        place, err = ns.CaptureHere()
        if not place then
            ns.Notify(err)
            return false, err
        end
    end
    return ns.Command('Add', text, { place = place, owner = owner })
end
