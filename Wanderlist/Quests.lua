-- Quests on the list. All C_QuestLog calls, and quest tracking (C_SuperTrack),
-- live in this file.
--   * Quests.Add makes a task from a quest: its title, in its zone (the quest
--     log's heading, when that names a zone), for this character only.
--   * From the quest log: each quest's right-click menu and its details page
--     get "Add to Wanderlist"; the list's quest button opens a checklist
--     (UI/QuestPicker.lua). Setting questAutoAdd adds quests as you accept them.
--   * When a quest's objectives are done, its task moves to where you turn it
--     in, if the game marks that on the map (else it stays in its zone).
--   * Turning the quest in ticks its task; abandoning it deletes the task.
--   * Clicking a quest's task on the list opens it in the quest log (Show).
local _, ns = ...
local app = ns.app
local V = ns.SomethingNeedDoing.Values

local Quests = {}
ns.Quests = Quests

local scope = app:Scope('quests')
local turnedIn = {}   -- questID -> true this session (QUEST_REMOVED follows)

local function warn(ok, err)
    if not ok then app.log:Warn(err and err.message or tostring(err)) end
    return ok
end

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local results = { pcall(fn, ...) }
    if not results[1] then return nil end
    return unpack(results, 2)
end

local function log() return C_QuestLog end

local function text(value)
    return V.Readable(value) and type(value) == 'string' and value ~= '' and value or nil
end

function Quests.Available()
    local api = log()
    return api ~= nil and type(api.GetNumQuestLogEntries) == 'function' and type(api.GetInfo) == 'function'
end

local function isComplete(questID)
    local api = log()
    return call(api.ReadyForTurnIn, questID) == true or call(api.IsComplete, questID) == true
end

-- The quests in your log, in its order:
--   { { questID, title, header, complete }, ... }
-- header is the heading the quest sits under (usually its zone).
function Quests.Log()
    local result = {}
    if not Quests.Available() then return result end
    local api = log()
    local count = call(api.GetNumQuestLogEntries)
    if not V.Number(count) then return result end
    local header
    for index = 1, count do
        local info = call(api.GetInfo, index)
        if type(info) == 'table' and V.Readable(info) then
            if info.isHeader then
                header = text(info.title)
            elseif V.Number(info.questID) and info.questID > 0 and not info.isHidden and text(info.title) then
                result[#result + 1] = {
                    questID = info.questID, title = info.title, header = header,
                    complete = isComplete(info.questID),
                }
            end
        end
    end
    return result
end

function Quests.Entry(questID)
    for _, entry in ipairs(Quests.Log()) do
        if entry.questID == questID then return entry end
    end
end

-- Whether the quest is in your log now.
function Quests.InLog(questID)
    local api = log()
    local index = api and call(api.GetLogIndexForQuestID, questID)
    if V.Number(index) then return index > 0 end
    return Quests.Entry(questID) ~= nil
end

-- Opens the quest log at a quest's details. Returns true if it did.
function Quests.Show(questID)
    if not V.Number(questID) then return false end
    if not (Quests.Available() and Quests.InLog(questID)) then
        ns.Notify("That quest isn't in your quest log any more.")
        return false
    end
    -- Opening game panels from an addon in combat can block your actions.
    if InCombatLockdown and InCombatLockdown() then
        ns.Notify('You can open the quest log from here after combat.')
        return false
    end
    local ok = false
    if type(QuestMapFrame_OpenToQuestDetails) == 'function' then
        ok = pcall(QuestMapFrame_OpenToQuestDetails, questID)
    elseif type(OpenQuestLog) == 'function' and type(QuestMapFrame_ShowQuestDetails) == 'function' then
        ok = pcall(function()
            OpenQuestLog()
            QuestMapFrame_ShowQuestDetails(questID)
        end)
    end
    if not ok then ns.Notify("Wanderlist couldn't open the quest log.") end
    return ok
end

-- Has the game guide you to a quest, as clicking its map icon does: to its
-- objectives, then to where you turn it in. Returns true if it did.
function Quests.Track(questID)
    if not (Quests.Available() and Quests.InLog(questID)) then return false end
    local tracker = C_SuperTrack
    if not (tracker and tracker.SetSuperTrackedQuestID and tracker.GetSuperTrackedQuestID) then return false end
    call(tracker.SetSuperTrackedQuestID, questID)
    return call(tracker.GetSuperTrackedQuestID) == questID
end

-- Where the quest is turned in, if the game marks it on the map: a spot.
-- Asks the quest's zone first, then the zone you're in.
local function turnInPlace(entry, zonePlace)
    local api = log()
    if type(api.GetQuestsOnMap) ~= 'function' then return nil end
    local maps, seen = {}, {}
    local here = ns.Locator.Here()
    for _, mapID in ipairs({ zonePlace and zonePlace.mapID, here and here.zoneMapID }) do
        if mapID and not seen[mapID] then
            seen[mapID] = true
            maps[#maps + 1] = mapID
        end
    end
    for _, mapID in ipairs(maps) do
        local quests = call(api.GetQuestsOnMap, mapID)
        if type(quests) == 'table' and V.Readable(quests) then
            for _, poi in ipairs(quests) do
                if type(poi) == 'table' and poi.questID == entry.questID and V.Number(poi.x) and V.Number(poi.y)
                    and poi.x > 0 and poi.y > 0 and poi.x <= 1 and poi.y <= 1 then
                    return ns.Locator.Spot(mapID, poi.x, poi.y, app:Get('spotRadius'), 'Turn in')
                end
            end
        end
    end
end

-- The place for a quest's task: its turn-in once the objectives are done (if
-- known), else its zone (if its heading names one), else none.
function Quests.PlaceFor(entry)
    local zone = entry.header and ns.Locator.ZonePlaceNamed(entry.header)
    if entry.complete then
        local turnIn = turnInPlace(entry, zone)
        if turnIn then return turnIn, true end
    end
    return zone, false
end

-- The tasks for a quest: this character's, and ones you've since shared with
-- all your characters. Several when you've duplicated its task.
function Quests.TasksFor(questID)
    local character = ns.CharacterKey()
    if not (ns.tasks and character) then return {} end
    return ns.tasks:QuestTasks(questID, character)
end

function Quests.OnList(questID)
    return #Quests.TasksFor(questID) > 0
end

local function openTasksFor(questID)
    local open = {}
    for _, task in ipairs(Quests.TasksFor(questID)) do
        if not task.done then open[#open + 1] = task end
    end
    return open
end

-- Adds a quest to the list. quiet: no chat message when it's already there.
-- Returns ok, task or reason.
function Quests.Add(questID, quiet)
    if not ns.tasks then return false, 'Wanderlist is still loading.' end
    local character = ns.CharacterKey()
    if not character then
        local reason = "Couldn't tell which character you're on, so the quest wasn't added."
        ns.Notify(reason)
        return false, reason
    end
    if Quests.OnList(questID) then
        if not quiet then ns.Notify('That quest is already on your list.') end
        return false, 'already'
    end
    local entry = Quests.Entry(questID)
    if not entry then
        local reason = "That quest isn't in your quest log."
        if not quiet then ns.Notify(reason) end
        return false, reason
    end
    local place, atTurnIn = Quests.PlaceFor(entry)
    local ok, task = ns.Command('Add', entry.title, { place = place, owner = character, quest = questID })
    if ok and atTurnIn then ns.Command('SetQuestTurnIn', task.id, nil) end
    return ok, task
end

-- Adds several quests; returns how many were added.
function Quests.AddMany(questIDs)
    local added = 0
    for _, questID in ipairs(questIDs) do
        if Quests.Add(questID, true) then added = added + 1 end
    end
    return added
end

-- Moves tasks whose quests are ready to turn in, once the map marks where.
-- The marker can come a moment after the objectives are done (or never, for
-- some quests), so this runs again on every quest log or marker update until
-- it does; a task moves once. Of a duplicated task's open copies, one moves
-- and the rest are ticked: what they were for is done.
function Quests.Update()
    if not ns.tasks then return end
    for _, entry in ipairs(Quests.Log()) do
        if entry.complete then
            local waiting = {}
            for _, task in ipairs(openTasksFor(entry.questID)) do
                if not task.questTurnIn then waiting[#waiting + 1] = task end
            end
            if #waiting > 0 then
                local zone = entry.header and ns.Locator.ZonePlaceNamed(entry.header)
                local place = turnInPlace(entry, zone)
                for index, task in ipairs(place and waiting or {}) do
                    ns.Command('SetQuestTurnIn', task.id, index == 1 and place or nil)
                    if index > 1 then ns.Command('SetDone', task.id, true) end
                end
            end
        end
    end
end

local function turnIn(questID)
    turnedIn[questID] = true
    for _, task in ipairs(openTasksFor(questID)) do ns.Command('SetDone', task.id, true) end
end

-- QUEST_REMOVED comes for turn-ins too. Wait a moment for QUEST_TURNED_IN
-- (or the game's completed flag) before calling it abandoned.
local function removed(questID)
    warn(scope:After(0.5, 'removed-' .. questID, function()
        if turnedIn[questID] then return end
        if call(log().IsQuestFlaggedCompleted, questID) == true then return turnIn(questID) end
        for _, task in ipairs(openTasksFor(questID)) do ns.Command('Remove', task.id) end
    end))
end

-- Catches up on quests turned in or abandoned while Wanderlist wasn't
-- running. Tasks for quests the game says are completed are ticked. The rest
-- are deleted only while the log has quests in it, so a log that hasn't
-- loaded yet can't wipe them.
function Quests.Reconcile()
    if not (ns.tasks and Quests.Available()) then return end
    local character = ns.CharacterKey()
    if not character then return end
    local inLog = {}
    local entries = Quests.Log()
    for _, entry in ipairs(entries) do inLog[entry.questID] = true end
    for _, task in ipairs(ns.tasks:All()) do
        if task.quest and (task.owner == character or task.owner == nil) and not task.done and not inLog[task.quest] then
            if call(log().IsQuestFlaggedCompleted, task.quest) == true then
                ns.Command('SetDone', task.id, true)
            elseif #entries > 0 then
                ns.Command('Remove', task.id)
            end
        end
    end
end

---------------------------------------------------------------- the game's quest log
-- Its right-click menu on a quest, and a button on a quest's details page.
-- These are the game's own windows, so the button is the game's own too.

function Quests.HookMenu()
    if Quests.menuHooked or not (Menu and Menu.ModifyMenu) then return end
    Quests.menuHooked = true
    Menu.ModifyMenu('MENU_QUEST_MAP_LOG_TITLE', function(owner, root)
        local questID = owner and owner.questID
        if not V.Number(questID) or questID <= 0 then return end
        root:CreateDivider()
        local onList = Quests.OnList(questID)
        local button = root:CreateButton(onList and 'On your Wanderlist' or 'Add to Wanderlist', function()
            Quests.Add(questID)
        end)
        if onList then button:SetEnabled(false) end
    end)
end

local function detailQuestID()
    local details = QuestMapFrame and QuestMapFrame.DetailsFrame
    return details and details.questID
end

function Quests.UpdateDetailsButton()
    local button = Quests.detailsButton
    if not button then return end
    local questID = detailQuestID()
    local onList = V.Number(questID) and Quests.OnList(questID)
    button:SetText(onList and 'On Wanderlist' or 'Add to Wanderlist')
    button:SetEnabled(V.Number(questID) and not onList or false)
end

function Quests.HookDetails()
    if Quests.detailsButton then return end
    local details = QuestMapFrame and QuestMapFrame.DetailsFrame
    local back = details and details.BackFrame
    if not back then return end
    -- The Back button sits on the left of this bar; this one mirrors it.
    local button = CreateFrame('Button', 'WanderlistQuestDetailsButton', back, 'UIPanelButtonTemplate')
    button:SetSize(130, 22)
    button:SetPoint('RIGHT', back, 'RIGHT', -11, 4)
    button:SetScript('OnClick', function()
        local questID = detailQuestID()
        if questID then Quests.Add(questID) end
    end)
    Quests.detailsButton = button
    details:HookScript('OnShow', Quests.UpdateDetailsButton)
    if QuestMapFrame_ShowQuestDetails then
        warn(scope:PostHook('QuestMapFrame_ShowQuestDetails', Quests.UpdateDetailsButton))
    end
    Quests.UpdateDetailsButton()
end

---------------------------------------------------------------- events
app:OnReady(function()
    if not Quests.Available() then return end
    Quests.HookMenu()
    Quests.HookDetails()
    if not Quests.detailsButton then
        warn(scope:Event('ADDON_LOADED', function() Quests.HookDetails() end))
    end

    local reconciled = false
    local function update()
        warn(scope:After(0.5, 'update', function()
            if not reconciled then
                reconciled = true
                Quests.Reconcile()
            end
            Quests.Update()
        end))
    end
    warn(scope:Event('QUEST_LOG_UPDATE', update))
    warn(scope:Event('QUEST_POI_UPDATE', update))
    warn(scope:Event('QUEST_ACCEPTED', function(questID)
        if not app:Get('questAutoAdd') or not V.Number(questID) then return end
        -- The log has the quest by the next frame.
        warn(scope:After(0, 'accept-' .. questID, function() Quests.Add(questID, true) end))
    end))
    warn(scope:Event('QUEST_TURNED_IN', function(questID)
        if V.Number(questID) then turnIn(questID) end
    end))
    warn(scope:Event('QUEST_REMOVED', function(questID)
        if V.Number(questID) then removed(questID) end
    end))
    scope:Watch(ns.tasksState:Select(function(state) return state.revision end), Quests.UpdateDetailsButton)
end)
