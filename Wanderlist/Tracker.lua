-- Watches the player's location and announces tasks when the player arrives at
-- their place.
--
-- Current behavior (to be tuned during in-game testing):
--   * A task is announced when it goes from "not here" to "here". Leaving and
--     coming back announces it again. So does reaching another of its locations.
--   * Logging in or changing zones through a loading screen announces whatever
--     is here; /reload does not.
--   * Adding, pinning or reopening a task while standing in its place does not
--     announce it.
--   * Spot tasks are checked once a second, only while the player is on a map
--     that has one.
--   * In combat (setting: "Stay out of the way in combat"), new arrivals
--     wait, and an open popup hides itself. When combat ends it comes back
--     with the same tasks (if any are still open), plus whatever waited.
--   * With "Include tasks from the rest of the zone" on, the popup also lists open
--     tasks elsewhere in the zone you're in: other subzones, spots you're not
--     at, and cities inside the zone (Stormwind City in Elwynn Forest; see
--     Match.CITY_IN_ZONE). Entering a zone that has such tasks opens it too.
--     A task that moves from "here" to "elsewhere in the zone" (you walked
--     out of its subzone) doesn't announce again; walking into its subzone
--     does, as before.
--   * The popup also opens by hand (Tracker.ShowHere: Shift-click the minimap
--     button, /wanderlist here, a key binding). Then it shows what's here even
--     if that's nothing, so you can add the first task, and it stays open
--     until dismissed.
local _, ns = ...
local app = ns.app
local Match = ns.Match

local Tracker = {}
ns.Tracker = Tracker

local scope = app:Scope('tracker')
local started = false        -- true after the first PLAYER_ENTERING_WORLD
local present = {}           -- task id -> the locations matched last check (Match.TasksHere)
local inZone = {}            -- task id -> its locations in the zone last check (Match.TasksNearby)
local nearby = {}            -- task id -> true for open tasks elsewhere in the zone
local waitingForCombat = {}  -- task id -> true, announced after combat
local hiddenForCombat        -- the popup's state when combat hid it
local announceNext = false
local polling                -- handle for spot polling, if active

local function warn(ok, err)
    if not ok then app.log:Warn(err and err.message or tostring(err)) end
    return ok
end

local function inCombat()
    return InCombatLockdown and InCombatLockdown()
end

-- ids: tasks that arrived here. nearbyIDs: tasks that just came into the
-- rest of the zone (they show in the popup's sections, not its main list).
function Tracker.Announce(ids, nearbyIDs)
    nearbyIDs = nearbyIDs or {}
    if (#ids == 0 and #nearbyIDs == 0) or not app:Get('popupEnabled') then return end
    if app:Get('popupWaitForCombat') and inCombat() then
        for _, id in ipairs(ids) do waitingForCombat[id] = true end
        for _, id in ipairs(nearbyIDs) do waitingForCombat[id] = true end
        return
    end
    ns.Popup:Add(ids, nearbyIDs)
end

local function setPolling(wanted)
    if wanted and not polling then
        local ok, handle = scope:Every(1, 'spots', function() Tracker.Check(true) end)
        if warn(ok, handle) then polling = handle end
    elseif not wanted and polling then
        polling:Cancel()
        polling = nil
    end
end

-- Recompute what's here. announce=false updates silently.
function Tracker.Check(announce)
    if not ns.tasks then return end
    local here = ns.Locator.Here()
    local character = ns.CharacterKey()
    local tasks = ns.tasks:All()
    local wasPresent, wasInZone = present, inZone
    local matched
    matched, present = Match.TasksHere(tasks, here, character, wasPresent)
    local arrived = Match.Arrivals(matched, present, wasPresent)

    local nearbyIDs, nearbyArrived = {}, {}
    nearby, inZone = {}, {}
    if app:Get('popupNearby') then
        local elsewhere
        elsewhere, inZone = Match.TasksNearby(tasks, here, character, present)
        nearbyArrived = Match.Arrivals(elsewhere, inZone, wasInZone, wasPresent)
        for _, task in ipairs(elsewhere) do
            nearbyIDs[#nearbyIDs + 1] = task.id
            nearby[task.id] = true
        end
    end

    for id in pairs(waitingForCombat) do
        if not present[id] and not nearby[id] then waitingForCombat[id] = nil end
    end
    setPolling(Match.NeedsPolling(tasks, here, character))

    local ids = {}
    for _, task in ipairs(matched) do ids[#ids + 1] = task.id end
    local label = Match.Describe(here)
    warn(ns.hereState:Update(function(draft)
        draft.label = label
        draft.zone = here and here.zone or ''
        draft.zoneMapID = here and here.zoneMapID or 0
        draft.ids = ids
        draft.nearby = nearbyIDs
    end))

    if announce then Tracker.Announce(arrived, nearbyArrived) end
end

-- Coalesce bursts of zone events into one check. Map data can lag the event
-- slightly, so wait a moment.
local function request(announce)
    if not started then return end
    announceNext = announceNext or announce
    warn(scope:After(0.25, 'check', function()
        local shouldAnnounce = announceNext
        announceNext = false
        Tracker.Check(shouldAnnounce)
    end))
end

-- Open the popup by hand for where you are now, even with no tasks here.
function Tracker.ShowHere()
    Tracker.Check(false)
    local ids = {}
    for id in pairs(present) do ids[#ids + 1] = id end
    table.sort(ids)
    ns.Popup:ShowHere(ids)
end

-- The same, or close the popup if it's already open.
function Tracker.ToggleHere()
    local frame = ns.Popup.frame
    if frame and frame:IsShown() then frame:Hide() else Tracker.ShowHere() end
end

-- The popup with the cursor in its "Add a task here" box. Focus waits a frame:
-- a key binding runs on key down, and focusing then would type the key itself.
function Tracker.AddHere()
    local frame = ns.Popup.frame
    if not (frame and frame:IsShown()) then Tracker.ShowHere() end
    warn(scope:After(0, 'focus-add-here', function()
        local popup = ns.Popup.frame
        if popup and popup:IsShown() then popup.input:SetFocus() end
    end))
end

for _, event in ipairs({ 'ZONE_CHANGED', 'ZONE_CHANGED_INDOORS', 'ZONE_CHANGED_NEW_AREA' }) do
    warn(scope:Event(event, function() request(true) end))
end

warn(scope:Event('PLAYER_ENTERING_WORLD', function(isInitialLogin, isReloadingUi)
    started = true
    request(not isReloadingUi)
end))

-- Combat starts: get the popup out of the way, and remember what it showed.
warn(scope:Event('PLAYER_REGEN_DISABLED', function()
    if not app:Get('popupWaitForCombat') then return end
    local saved = ns.Popup:Snapshot()
    if not saved then return end
    hiddenForCombat = saved
    ns.Popup.frame:Hide()
end))

warn(scope:Event('PLAYER_REGEN_ENABLED', function()
    local saved = hiddenForCombat
    hiddenForCombat = nil
    if saved then ns.Popup:Restore(saved) end
    local ids, nearbyIDs = {}, {}
    for id in pairs(waitingForCombat) do
        if present[id] then
            ids[#ids + 1] = id
        elseif nearby[id] then
            nearbyIDs[#nearbyIDs + 1] = id
        end
    end
    waitingForCombat = {}
    table.sort(ids)
    table.sort(nearbyIDs)
    if (#ids > 0 or #nearbyIDs > 0) and app:Get('popupEnabled') then ns.Popup:Add(ids, nearbyIDs) end
end))

-- Task edits change what's here, but never announce by themselves. Nor does
-- turning "Include tasks from the rest of the zone" on.
scope:Watch(ns.tasksState:Select(function(state) return state.revision end), function()
    request(false)
end)
scope:Watch(app:SelectSettings(function(values) return values.popupNearby end), function()
    request(false)
end)
