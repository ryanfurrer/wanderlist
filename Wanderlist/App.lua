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

-- SND (UI.lua, ui:Control) builds dropdowns from 'WowStyle1DropdownTemplate,
-- BackdropTemplate', so the backdrop's OnLoad replaces the dropdown's and the
-- game's menu code later calls a missing selectionTranslator. Run the skipped
-- OnLoad until SND fixes the template order upstream.
local createControl = app.ui.Control
function app.ui:Control(parent, id, kind)
    local ok, frame = createControl(self, parent, id, kind)
    if ok and kind == 'dropdown' and not frame.selectionTranslator then
        WowStyle1DropdownMixin.OnLoad(frame)
    end
    return ok, frame
end

-- Settings are per SND profile (the Profiles page in settings). Tasks live separately
-- in WanderlistDB, owned by Core/TaskStore.lua.
local FIELDS = {
    -- 'trail' was a skin in v0.3 and v0.4. A saved value that isn't listed here
    -- stops every setting from loading, so it stays, and is replaced below.
    theme = { type = 'enum', default = 'forever', values = { 'minimal', 'forever', 'veil', 'frost', 'mist', 'wayfarer', 'seaglass', 'trail' }, label = 'Skin' },
    font = { type = 'font', default = 'Game tooltip', label = 'Font' },
    fontSize = { type = 'integer', default = 13, min = 10, max = 20, label = 'Text size' },
    scale = { type = 'number', default = 1, min = 0.6, max = 1.6, label = 'Window scale' },
    -- The list's rows fade toward a scrolling edge (Kit.Scroller).
    listScrollFade = { type = 'boolean', default = true, label = 'List scroll fade' },

    -- Things slide and fade into place (Kit.Tween).
    animations = { type = 'boolean', default = true, label = 'Animations' },

    -- Whether the list's Done section is open.
    showCompleted = { type = 'boolean', default = false, label = 'Show completed tasks' },
    pinPrecision = { type = 'enum', default = 'zone', values = { 'zone', 'subzone', 'spot' }, label = 'Shift+Enter pins to' },
    spotRadius = { type = 'integer', default = 40, min = 10, max = 200, label = 'Spot radius (yards)' },
    newTasksAllCharacters = { type = 'boolean', default = false, label = 'New tasks are shared by all characters' },
    keepLocation = { type = 'boolean', default = false, label = 'Keep location for the next task' },
    -- Collapsed task list sections: zone names, one per line (Core/Groups.lua).
    collapsedZones = { type = 'string', default = '', maxLength = 4000 },
    -- How the list window is laid out (UI/ListLayouts.lua).
    windowLayout = {
        type = 'enum', default = 'here', values = { 'here', 'filter', 'tabs', 'pages' },
        label = 'Window layout',
    },
    -- Off: All leaves the farming goals out and says how many (UI/ListLayouts.lua).
    farmingInAll = { type = 'boolean', default = true, label = 'Show farming goals in All' },
    -- The places opened under "Elsewhere" in Here first, where they start closed.
    openedZones = { type = 'string', default = '', maxLength = 4000 },

    -- Off: Escape leaves the list open (close it with its X, the minimap
    -- button or a key binding).
    listEscapeCloses = { type = 'boolean', default = false, label = 'Escape closes the list' },
    -- The list opens when you log in (or reload).
    openAtLogin = { type = 'boolean', default = true, label = 'Open the list at login' },
    -- After an update, open the release notes too, not only a chat line (UI/WhatsNew.lua).
    whatsNewAfterUpdate = { type = 'boolean', default = true, label = 'Show what\'s new after an update' },

    minimapButton = { type = 'boolean', default = true, label = 'Show minimap button' },
    -- Position around the minimap, in degrees (0 = right, 90 = top).
    minimapAngle = { type = 'number', default = 200, min = 0, max = 360 },

    -- The logo where tasks are, and Alt-click to add one (UI/MapPins.lua).
    mapIcons = { type = 'boolean', default = true, label = 'Show tasks on the world map' },
    minimapIcons = { type = 'boolean', default = true, label = 'Show tasks on the minimap' },
    mapClickAdd = { type = 'boolean', default = true, label = 'Alt-click a map to add a task there' },
    -- Add quests to the list as they're accepted (Quests.lua).
    questAutoAdd = { type = 'boolean', default = false, label = 'Add quests when I accept them' },

    popupEnabled = { type = 'boolean', default = true, label = 'Show tasks when I arrive' },
    popupSound = { type = 'boolean', default = true, label = 'Play a sound' },
    popupWaitForCombat = { type = 'boolean', default = true, label = 'Stay out of the way in combat' },
    -- Off: Escape leaves the popup open (close it with its X or Dismiss).
    popupEscapeCloses = { type = 'boolean', default = false, label = 'Escape closes the popup' },
    popupNearby = { type = 'boolean', default = true, label = 'Include tasks from the rest of the zone' },

    -- Window centers, in UIParent units from the screen center. Until a
    -- window is dragged (listMoved/popupMoved), it opens at its default
    -- spot instead (DEFAULT_CENTER in UI/ListWindow.lua and UI/Popup.lua).
    listX = { type = 'number', default = 0, min = -5000, max = 5000 },
    listY = { type = 'number', default = 0, min = -5000, max = 5000 },
    listMoved = { type = 'boolean', default = false },
    -- The list's size, dragged from its bottom-right corner. Defaults and
    -- limits match WIDTH/HEIGHT and the bounds in UI/ListWindow.lua.
    listWidth = { type = 'number', default = 380, min = 300, max = 900 },
    listHeight = { type = 'number', default = 540, min = 340, max = 1200 },
    -- The same for Two pages, which needs more width.
    pagesWidth = { type = 'number', default = 720, min = 520, max = 1200 },
    pagesHeight = { type = 'number', default = 540, min = 340, max = 1200 },
    popupX = { type = 'number', default = 0, min = -5000, max = 5000 },
    popupY = { type = 'number', default = 0, min = -5000, max = 5000 },
    popupMoved = { type = 'boolean', default = false },
    -- The settings window: where it is and how big (UI/SettingsWindow.lua).
    settingsX = { type = 'number', default = 0, min = -5000, max = 5000 },
    settingsY = { type = 'number', default = 0, min = -5000, max = 5000 },
    settingsWidth = { type = 'number', default = 760, min = 340, max = 980 },
    settingsHeight = { type = 'number', default = 500, min = 380, max = 900 },
}
ns.FIELDS = FIELDS
app:Settings({ savedVariables = { 'WanderlistSettings' }, fields = FIELDS })

-- The skins. "Minimal" reuses SND's Modern palette (flat, thin borders).
-- Forever has to be SND's own preset table: that is what turns on the game's
-- artwork, so its colors change in place, before app:Appearance copies them, and
-- it keeps its label (the Skin list in Options.lua shows it as "Forever", not
-- SND's "WoW Forever"). They're the game's: white text, gold for what's chosen and
-- for labels, a warm light gray (UI/Native.lua draws the panels). "Veil"
-- and "Wayfarer" are lighter takes on Minimal: see-through
-- windows with a faint hairline border, Veil in dark glass, Wayfarer in
-- Wanderlist's own green with cream instead of gold. Every
-- skin but Forever draws like Minimal; only the colors differ.
local minimal = {}
for key, value in pairs(SND.Themes.modern) do minimal[key] = value end
minimal.label = 'Minimal'
minimal.colors = {}
for role, color in pairs(SND.Themes.modern.colors) do minimal.colors[role] = color end
SND.Themes.forever.colors = {
    surface = { 0.11, 0.07, 0.05, 1 }, border = { 0.44, 0.33, 0.20, 1 },
    accent = { 1, 0.82, 0, 1 }, text = { 1, 1, 1, 1 }, muted = { 0.66, 0.65, 0.63, 1 },
    heading = { 1, 1, 1, 1 }, label = { 1, 0.82, 0, 1 }, count = { 1, 1, 1, 1 }, soft = { 0.80, 0.78, 0.75, 1 },
    hover = { 0.79, 0.65, 0.48, 1 }, progress = { 0.10, 0.76, 0.10, 1 }, met = { 0.10, 0.89, 0.10, 1 },
}
local veil = {
    label = 'Veil', border = 'thin',
    colors = {
        surface = { 0.03, 0.04, 0.055, 0.66 }, border = { 1, 1, 1, 0.14 },
        accent = { 0.89, 0.83, 0.66, 1 }, text = { 0.93, 0.94, 0.95, 1 }, muted = { 0.66, 0.67, 0.70, 1 },
    },
}
local wayfarer = {
    label = 'Wayfarer', border = 'thin',
    colors = {
        surface = { 0.063, 0.172, 0.161, 0.82 }, border = { 0.63, 0.78, 0.72, 0.30 },
        accent = { 0.925, 0.85, 0.66, 1 }, text = { 0.93, 0.945, 0.92, 1 }, muted = { 0.62, 0.72, 0.69, 1 },
    },
}
-- Frosted glass. Addons can't blur what's behind a window,
-- so the frost is drawn on Wanderlist's own windows (Kit.Dialog, ns.FROST):
-- a fine grain, a sheen and lit or shaded inner edges, over glass opaque
-- enough to wash the world behind out a little, as blur would.
--   Frost: icy dark glass, bevelled (lit top and left, shaded bottom and
--     right), a glint from the top-left corner, ice-blue headers.
--   Mist: slate glass, more opaque, a lit top edge and a soft sheen.
--   Sea glass: Wayfarer's green as frosted glass, bevelled, with a glint.
local frost = {
    label = 'Frost', border = 'thin',
    colors = {
        surface = { 0.04, 0.07, 0.11, 0.72 }, border = { 0.745, 0.88, 1, 0.20 },
        accent = { 0.81, 0.90, 0.97, 1 }, text = { 0.93, 0.95, 0.97, 1 }, muted = { 0.62, 0.71, 0.78, 1 },
    },
}
local mist = {
    label = 'Mist', border = 'thin',
    colors = {
        surface = { 0.19, 0.23, 0.29, 0.80 }, border = { 1, 1, 1, 0.22 },
        accent = { 0.945, 0.886, 0.706, 1 }, text = { 0.95, 0.96, 0.97, 1 }, muted = { 0.79, 0.82, 0.85, 1 },
    },
}
local seaglass = {
    label = 'Sea glass', border = 'thin',
    colors = {
        surface = { 0.12, 0.31, 0.28, 0.66 }, border = { 0.745, 0.92, 0.86, 0.30 },
        accent = { 0.94, 0.875, 0.69, 1 }, text = { 0.94, 0.96, 0.94, 1 }, muted = { 0.71, 0.83, 0.79, 1 },
    },
}
-- grain: its alpha. sheen: alpha, color, and either diagonal (a glint from
-- the top-left corner) or depth (fading down over that much of the height).
-- edges: inner edge alphas, lit in edgeColor (positive) or shaded (negative).
ns.FROST = {
    frost = {
        grain = 0.035,
        sheen = { alpha = 0.16, diagonal = true, color = { 0.86, 0.94, 1 } },
        edges = { top = 0.28, left = 0.28, bottom = -0.45, right = -0.45 }, edgeColor = { 0.86, 0.94, 1 },
    },
    mist = {
        grain = 0.04,
        sheen = { alpha = 0.10, depth = 0.30 },
        edges = { top = 0.18 },
    },
    seaglass = {
        grain = 0.045,
        sheen = { alpha = 0.16, diagonal = true, color = { 0.86, 0.98, 0.94 } },
        edges = { top = 0.26, left = 0.26, bottom = -0.40, right = -0.40 }, edgeColor = { 0.82, 0.96, 0.91 },
    },
}
ns.THEMES = {
    minimal = minimal, forever = SND.Themes.forever, veil = veil, frost = frost, mist = mist,
    wayfarer = wayfarer, seaglass = seaglass,
}
-- Roles only Forever has colors of its own for, and what the other skins use.
--   heading   titles and place names      label      what a value is ("Where")
--   count     how many are in a section   soft       a section's arrow, a tab at rest
--   hover     the light over a row        progress   a progress bar
--   met       how many you have, once that's enough
local SAME_AS = {
    heading = 'accent', label = 'muted', count = 'muted', soft = 'accent', hover = 'text', progress = 'accent', met = 'text',
}
for _, theme in pairs(ns.THEMES) do
    for role, usual in pairs(SAME_AS) do theme.colors[role] = theme.colors[role] or theme.colors[usual] end
end
app:Appearance({
    defaultTheme = 'forever',
    themes = ns.THEMES,
})
app:OnReady(function()
    local scope = app:Scope('retired-skin')
    scope:Watch(app:SelectSettings(function(values) return values.theme end), function(theme)
        if theme ~= 'trail' then return end
        scope:After(0, 'replace', function() app:Set('theme', 'forever') end)
    end)
end)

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
    -- No saved tasks yet: a new install, with no release notes to catch up on (UI/WhatsNew.lua).
    ns.firstInstall = WanderlistDB == nil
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
-- item: what the task is to buy or gather, from Shopping.ItemIn, or nil. A
-- gathering goal with no location gets the best farming spots known.
function ns.AddTask(text, where, item)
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
    local spots = place and {} or ns.Farming.PlacesFor(text, item)
    local ok, task = ns.Command('Add', text, { place = place or spots[1], owner = owner, item = item })
    if not ok or #spots == 0 then return ok, task end
    local names = { spots[1].label }
    for index = 2, #spots do
        ns.Command('AddPlace', task.id, spots[index])
        names[index] = spots[index].label
    end
    ns.Notify(string.format('Farming spots added for %s: %s. Change them in the task\'s menu.',
        item.name, table.concat(names, ', ')))
    return true, ns.tasks:Get(task.id)
end
