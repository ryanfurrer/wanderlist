-- The authoritative task model. Plain Lua only: no WoW API, no SND.
-- It owns the WanderlistDB SavedVariables table and validates every write.
local _, ns = ...
ns = ns or {}

local Store = {}
ns.TaskStore = Store

Store.VERSION = 1
Store.MAX_TEXT = 200
Store.KINDS = { zone = true, subzone = true, spot = true }

local function finite(n)
    return type(n) == 'number' and n == n and n ~= math.huge and n ~= -math.huge
end

local function trim(text)
    text = text:gsub('^%s+', '')
    text = text:gsub('%s+$', '')
    return text
end

local function nonEmptyString(value)
    return type(value) == 'string' and value ~= ''
end

-- A place says where a task belongs.
--   zone:    { kind, mapID, zone, label }
--   subzone: { kind, mapID, zone, subzone, label }  (mapID is the zone's map)
--   spot:    { kind, mapID, zone, subzone?, x, y, radius, label }  (x/y in 0..1, radius in yards)
function Store.ValidPlace(place)
    if type(place) ~= 'table' or not Store.KINDS[place.kind] then return false, 'Unknown place type.' end
    if not finite(place.mapID) then return false, 'A place needs a map.' end
    if not nonEmptyString(place.label) then return false, 'A place needs a label.' end
    if place.kind == 'subzone' and not nonEmptyString(place.subzone) then
        return false, 'A subzone place needs a subzone name.'
    end
    if place.kind == 'spot' then
        if not (finite(place.x) and finite(place.y) and place.x >= 0 and place.x <= 1 and place.y >= 0 and place.y <= 1) then
            return false, 'A spot needs map coordinates.'
        end
        if not (finite(place.radius) and place.radius > 0) then return false, 'A spot needs a radius.' end
    end
    return true
end

-- A waypoint is where to go for a task pinned to a zone or subzone, picked on
-- the map: { mapID, x, y, label } (x/y in 0..1). A spot is its own waypoint.
function Store.ValidWaypoint(point)
    if type(point) ~= 'table' or not finite(point.mapID) then return false, 'A waypoint needs a map.' end
    if not (finite(point.x) and finite(point.y) and point.x >= 0 and point.x <= 1 and point.y >= 0 and point.y <= 1) then
        return false, 'A waypoint needs map coordinates.'
    end
    if not nonEmptyString(point.label) then return false, 'A waypoint needs a label.' end
    return true
end

local function copyWaypoint(point)
    if not point then return nil end
    return { mapID = point.mapID, x = point.x, y = point.y, label = point.label }
end

local function keepsWaypoint(place)
    return place ~= nil and (place.kind == 'zone' or place.kind == 'subzone')
end

local function copyPlace(place)
    if not place then return nil end
    return {
        kind = place.kind, mapID = place.mapID, label = place.label,
        zone = nonEmptyString(place.zone) and place.zone or nil,
        subzone = nonEmptyString(place.subzone) and place.subzone or nil,
        x = place.x, y = place.y, radius = place.radius,
    }
end

-- A task made from a quest keeps its quest ID (quest), and questTurnIn once
-- Wanderlist has moved it to where the quest is turned in (see Quests.lua).
local function copyTask(task)
    return {
        id = task.id, text = task.text, done = task.done, created = task.created,
        completed = task.completed, owner = task.owner, place = copyPlace(task.place),
        quest = task.quest, questTurnIn = task.questTurnIn, waypoint = copyWaypoint(task.waypoint),
    }
end

local function validQuest(quest)
    return finite(quest) and quest > 0 and quest == math.floor(quest)
end
Store.CopyTask = copyTask

local function fresh()
    return { version = Store.VERSION, nextID = 1, tasks = {} }
end

-- Validate a saved table. Returns a clean database, or nil and a reason when the
-- data is from an unknown version (the caller must leave the original untouched).
-- Records that fail validation move to db.invalid rather than disappearing.
function Store.Normalize(saved)
    if saved == nil then return fresh() end
    if type(saved) ~= 'table' then return nil, 'WanderlistDB is not a table.' end
    if saved.version ~= Store.VERSION then
        return nil, 'WanderlistDB has unknown version ' .. tostring(saved.version) .. '.'
    end
    local db = fresh()
    local seen, maxID = {}, 0
    local invalid = type(saved.invalid) == 'table' and saved.invalid or {}
    if type(saved.tasks) == 'table' then
        for _, task in ipairs(saved.tasks) do
            local ok = type(task) == 'table' and finite(task.id) and not seen[task.id]
                and nonEmptyString(task.text)
            if ok then
                local clean = {
                    id = task.id, text = task.text, done = task.done == true,
                    created = finite(task.created) and task.created or 0,
                    completed = finite(task.completed) and task.completed or nil,
                    owner = nonEmptyString(task.owner) and task.owner or nil,
                    quest = validQuest(task.quest) and task.quest or nil,
                }
                if clean.quest and task.questTurnIn == true then clean.questTurnIn = true end
                if task.place ~= nil then
                    if Store.ValidPlace(task.place) then
                        clean.place = copyPlace(task.place)
                    else
                        invalid[#invalid + 1] = { reason = 'place', task = task }
                    end
                end
                if task.waypoint ~= nil then
                    if keepsWaypoint(clean.place) and Store.ValidWaypoint(task.waypoint) then
                        clean.waypoint = copyWaypoint(task.waypoint)
                    else
                        invalid[#invalid + 1] = { reason = 'waypoint', task = task }
                    end
                end
                db.tasks[#db.tasks + 1] = clean
                seen[task.id] = true
                if task.id > maxID then maxID = task.id end
            else
                invalid[#invalid + 1] = { reason = 'task', task = task }
            end
        end
    end
    if #invalid > 0 then db.invalid = invalid end
    local nextID = finite(saved.nextID) and saved.nextID or 1
    db.nextID = math.max(nextID, maxID + 1)
    return db
end

local Methods = {}
Methods.__index = Methods

-- clock() returns a timestamp for created/completed; inject os.time or WoW's time.
function Store.New(db, clock)
    return setmetatable({ db = db, clock = clock or function() return 0 end, revision = 0 }, Methods)
end

local function find(self, id)
    for index, task in ipairs(self.db.tasks) do
        if task.id == id then return task, index end
    end
end

local function changed(self)
    self.revision = self.revision + 1
    return true
end

local function cleanText(text)
    if type(text) ~= 'string' then return nil, 'Task text is required.' end
    text = trim(text)
    if text == '' then return nil, 'Task text is empty.' end
    if #text > Store.MAX_TEXT then
        return nil, 'Task text is too long (' .. Store.MAX_TEXT .. ' characters max).'
    end
    return text
end

local function checkOwner(owner)
    if owner == nil or nonEmptyString(owner) then return true end
    return false, 'Invalid character.'
end

-- In-memory revision, bumped on every successful change. Views watch this.
function Methods:Revision() return self.revision end

function Methods:Get(id)
    local task = find(self, id)
    return task and copyTask(task) or nil
end

function Methods:All()
    local result = {}
    for index, task in ipairs(self.db.tasks) do result[index] = copyTask(task) end
    return result
end

-- The task made from a quest for a character (owner nil = shared), or nil.
function Methods:QuestTask(quest, owner)
    for _, task in ipairs(self.db.tasks) do
        if task.quest == quest and task.owner == owner then return copyTask(task) end
    end
    return nil
end

-- options: { place = place?, owner = 'Name-Realm'?, quest = questID? }
-- (no owner = every character)
function Methods:Add(text, options)
    options = options or {}
    local clean, err = cleanText(text)
    if not clean then return false, err end
    if options.place ~= nil then
        local ok, placeErr = Store.ValidPlace(options.place)
        if not ok then return false, placeErr end
    end
    local ownerOK, ownerErr = checkOwner(options.owner)
    if not ownerOK then return false, ownerErr end
    if options.quest ~= nil and not validQuest(options.quest) then return false, 'Invalid quest.' end
    local task = {
        id = self.db.nextID, text = clean, done = false, created = self.clock(),
        owner = options.owner, place = copyPlace(options.place), quest = options.quest,
    }
    self.db.nextID = self.db.nextID + 1
    self.db.tasks[#self.db.tasks + 1] = task
    changed(self)
    return true, copyTask(task)
end

function Methods:SetDone(id, done)
    local task = find(self, id)
    if not task then return false, 'That task no longer exists.' end
    done = done == true
    if task.done == done then return true end
    task.done = done
    task.completed = done and self.clock() or nil
    return changed(self)
end

function Methods:SetText(id, text)
    local task = find(self, id)
    if not task then return false, 'That task no longer exists.' end
    local clean, err = cleanText(text)
    if not clean then return false, err end
    if task.text == clean then return true end
    task.text = clean
    return changed(self)
end

-- Pass nil to remove the location.
function Methods:SetPlace(id, place)
    local task = find(self, id)
    if not task then return false, 'That task no longer exists.' end
    if place ~= nil then
        local ok, err = Store.ValidPlace(place)
        if not ok then return false, err end
    end
    task.place = copyPlace(place)
    task.waypoint = nil
    return changed(self)
end

-- Where to go for a task pinned to a zone or subzone (nil forgets it).
-- Changing the task's place forgets it too.
function Methods:SetWaypoint(id, point)
    local task = find(self, id)
    if not task then return false, 'That task no longer exists.' end
    if point ~= nil then
        if not keepsWaypoint(task.place) then
            return false, 'Only a task pinned to a zone or subzone keeps a waypoint.'
        end
        local ok, err = Store.ValidWaypoint(point)
        if not ok then return false, err end
    end
    task.waypoint = copyWaypoint(point)
    return changed(self)
end

-- A quest task's objectives are done: move it to where the quest is turned in
-- (place; nil keeps its place) and remember that, so it moves only once.
function Methods:SetQuestTurnIn(id, place)
    local task = find(self, id)
    if not task then return false, 'That task no longer exists.' end
    if not task.quest then return false, 'That task is not a quest.' end
    if place ~= nil then
        local ok, err = Store.ValidPlace(place)
        if not ok then return false, err end
    end
    if task.questTurnIn and place == nil then return true end
    task.questTurnIn = true
    if place ~= nil then
        task.place = copyPlace(place)
        task.waypoint = nil
    end
    return changed(self)
end

function Methods:SetOwner(id, owner)
    local task = find(self, id)
    if not task then return false, 'That task no longer exists.' end
    local ok, err = checkOwner(owner)
    if not ok then return false, err end
    if task.owner == owner then return true end
    task.owner = owner
    return changed(self)
end

function Methods:Remove(id)
    local _, index = find(self, id)
    if not index then return false, 'That task no longer exists.' end
    table.remove(self.db.tasks, index)
    return changed(self)
end

-- Removes completed tasks visible to `character` (nil = every completed task).
function Methods:ClearCompleted(character)
    local kept, removed = {}, 0
    for _, task in ipairs(self.db.tasks) do
        local visible = character == nil or task.owner == nil or task.owner == character
        if task.done and visible then
            removed = removed + 1
        else
            kept[#kept + 1] = task
        end
    end
    if removed == 0 then return true, 0 end
    self.db.tasks = kept
    changed(self)
    return true, removed
end

return Store
