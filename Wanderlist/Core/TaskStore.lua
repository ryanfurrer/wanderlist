-- The authoritative task model. Plain Lua only: no WoW API, no SND.
-- It owns the WanderlistDB SavedVariables table and validates every write.
local _, ns = ...
ns = ns or {}

local Store = {}
ns.TaskStore = Store
local Places, Items, Due = ns.Places, ns.Items, ns.Due

Store.VERSION = 1
Store.MAX_TEXT = 200
Store.KINDS = { zone = true, subzone = true, spot = true, instance = true, any = true }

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
--   instance: { kind, instanceID, label }  (a dungeon or raid; it has no map)
--   any:     { kind, service, item?, label }  (wherever that service is, see
--            Core/Services.lua; item: what a vendor must sell, the task's own item)
function Store.ValidPlace(place)
    if type(place) ~= 'table' or not Store.KINDS[place.kind] then return false, 'Unknown place type.' end
    if place.kind == 'instance' then
        if not finite(place.instanceID) then return false, 'A dungeon or raid needs an ID.' end
    elseif place.kind == 'any' then
        if not nonEmptyString(place.service) then return false, 'A place found anywhere needs a service.' end
        if place.item ~= nil and not finite(place.item) then return false, 'Invalid item.' end
    elseif not finite(place.mapID) then
        return false, 'A place needs a map.'
    end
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

-- A waypoint is where to go for a task pinned to a zone, subzone, dungeon or
-- raid, picked on the map: { mapID, x, y, label } (x/y in 0..1). A spot is its own waypoint.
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
    return place ~= nil and place.kind ~= 'spot' and place.kind ~= 'any'
end
Store.KeepsWaypoint = keepsWaypoint

local function copyPlace(place)
    if not place then return nil end
    return {
        kind = place.kind, mapID = place.mapID, instanceID = place.instanceID, service = place.service, item = place.item,
        label = place.label,
        zone = nonEmptyString(place.zone) and place.zone or nil,
        subzone = nonEmptyString(place.subzone) and place.subzone or nil,
        x = place.x, y = place.y, radius = place.radius,
    }
end

-- A task made from a quest keeps its quest ID (quest), and questTurnIn once
-- Wanderlist has moved it to where the quest is turned in (see Quests.lua).
-- item is what a shopping task is to buy (see Core/Items.lua).
-- due or repeats (never both) is when it's for (see Core/Due.lua).
-- alsoAt holds the task's other locations (see Core/Places.lua).
local function copyTask(task)
    local alsoAt
    if task.alsoAt then
        alsoAt = {}
        for index, location in ipairs(task.alsoAt) do
            alsoAt[index] = { place = copyPlace(location.place), waypoint = copyWaypoint(location.waypoint) }
        end
    end
    return {
        id = task.id, text = task.text, done = task.done, created = task.created,
        completed = task.completed, owner = task.owner, place = copyPlace(task.place),
        quest = task.quest, questTurnIn = task.questTurnIn, waypoint = copyWaypoint(task.waypoint),
        alsoAt = alsoAt, item = Items.Copy(task.item), due = task.due, repeats = task.repeats,
    }
end

local function setLocations(task, locations)
    local first = locations[1] or {}
    task.place, task.waypoint, task.alsoAt = first.place, first.waypoint, nil
    if #locations > 1 then
        task.alsoAt = {}
        for index = 2, #locations do
            task.alsoAt[index - 1] = { place = locations[index].place, waypoint = locations[index].waypoint }
        end
    end
end

-- "Any vendor that sells it" follows the task's item, and goes when the text no
-- longer names one.
local function fitItem(task)
    local kept, changed = {}, false
    for _, location in ipairs(Places.Of(task)) do
        local id = task.item and task.item.id
        if location.place.item == nil or id then
            kept[#kept + 1] = location
            if location.place.item then location.place.item = id end
        else
            changed = true
        end
    end
    if changed then setLocations(task, kept) end
end

-- Whether a task can have this date and repeat (either may be nil, not both set).
function Store.ValidWhen(due, repeats)
    if due ~= nil and repeats ~= nil then return false, "A repeating task can't have a due date." end
    if due ~= nil and not Due.Valid(due) then return false, 'Invalid due date.' end
    if repeats ~= nil and not Due.REPEATS[repeats] then return false, 'Invalid repeat.' end
    return true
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
                if Items.Valid(task.item) then
                    clean.item = Items.Copy(task.item)
                elseif task.item ~= nil then
                    invalid[#invalid + 1] = { reason = 'item', task = task }
                end
                if clean.quest and task.questTurnIn == true then clean.questTurnIn = true end
                if Store.ValidWhen(task.due, task.repeats) and not (clean.quest and task.repeats) then
                    clean.due, clean.repeats = task.due, task.repeats
                else
                    invalid[#invalid + 1] = { reason = 'when', task = task }
                end
                local locations, known = {}, {}
                local function addLocation(saved)
                    local place, waypoint
                    if saved.place ~= nil then
                        if Store.ValidPlace(saved.place) then
                            place = copyPlace(saved.place)
                        else
                            invalid[#invalid + 1] = { reason = 'place', task = task }
                        end
                    end
                    if saved.waypoint ~= nil then
                        if keepsWaypoint(place) and Store.ValidWaypoint(saved.waypoint) then
                            waypoint = copyWaypoint(saved.waypoint)
                        else
                            invalid[#invalid + 1] = { reason = 'waypoint', task = task }
                        end
                    end
                    if place and not known[Places.Key(place)] then
                        known[Places.Key(place)] = true
                        locations[#locations + 1] = { place = place, waypoint = waypoint }
                    end
                end
                addLocation(task)
                if type(task.alsoAt) == 'table' then
                    for _, saved in ipairs(task.alsoAt) do
                        if type(saved) == 'table' then
                            addLocation(saved)
                        else
                            invalid[#invalid + 1] = { reason = 'place', task = task }
                        end
                    end
                end
                setLocations(clean, locations)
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

function Store.ValidText(text)
    local clean, err = cleanText(text)
    return clean ~= nil, err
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

-- Every task made from a quest that `character` sees: their own and shared
-- ones, oldest first. More than one when the task was duplicated.
function Methods:QuestTasks(quest, character)
    local result = {}
    for _, task in ipairs(self.db.tasks) do
        if task.quest == quest and (task.owner == character or task.owner == nil) then
            result[#result + 1] = copyTask(task)
        end
    end
    return result
end

-- options: { place = place?, owner = 'Name-Realm'?, quest = questID?, item = item? }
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
    if options.item ~= nil and not Items.Valid(options.item) then return false, 'Invalid item.' end
    local task = {
        id = self.db.nextID, text = clean, done = false, created = self.clock(),
        owner = options.owner, place = copyPlace(options.place), quest = options.quest,
        item = Items.Copy(options.item),
    }
    fitItem(task)
    self.db.nextID = self.db.nextID + 1
    self.db.tasks[#self.db.tasks + 1] = task
    changed(self)
    return true, copyTask(task)
end

-- Adds several tasks at once, or none if any is invalid.
-- tasks: { { text, item?, due?, repeats?, locations = { { place, waypoint? }, ... } }, ... }
-- Returns true and how many.
function Methods:AddMany(tasks, owner)
    local ownerOK, ownerErr = checkOwner(owner)
    if not ownerOK then return false, ownerErr end
    local added = {}
    for index, new in ipairs(tasks) do
        local text, err = cleanText(new.text)
        if not text then return false, err end
        if new.item ~= nil and not Items.Valid(new.item) then return false, 'Invalid item.' end
        local whenOK, whenErr = Store.ValidWhen(new.due, new.repeats)
        if not whenOK then return false, whenErr end
        local locations, known = {}, {}
        for _, location in ipairs(new.locations) do
            local ok, placeErr = Store.ValidPlace(location.place)
            if not ok then return false, placeErr end
            local point = location.waypoint
            if point then
                if not keepsWaypoint(location.place) then return false, "This location can't keep a waypoint." end
                ok, placeErr = Store.ValidWaypoint(point)
                if not ok then return false, placeErr end
            end
            local key = Places.Key(location.place)
            if not known[key] then
                known[key] = true
                locations[#locations + 1] = { place = copyPlace(location.place), waypoint = copyWaypoint(point) }
            end
        end
        local task = {
            id = self.db.nextID + index - 1, text = text, done = false, created = self.clock(), owner = owner,
            item = Items.Copy(new.item), due = new.due, repeats = new.repeats,
        }
        setLocations(task, locations)
        fitItem(task)
        added[index] = task
    end
    if #added == 0 then return true, 0 end
    for _, task in ipairs(added) do self.db.tasks[#self.db.tasks + 1] = task end
    self.db.nextID = self.db.nextID + #added
    changed(self)
    return true, #added
end

-- An open copy of a task, with its locations and waypoints. keepQuest: false
-- leaves out the link to its quest, for a quest that's no longer in the log.
function Methods:Duplicate(id, keepQuest)
    local original = find(self, id)
    if not original then return false, 'That task no longer exists.' end
    local copy = copyTask(original)
    copy.id, copy.created = self.db.nextID, self.clock()
    copy.done, copy.completed = false, nil
    if not keepQuest then copy.quest, copy.questTurnIn = nil, nil end
    self.db.nextID = self.db.nextID + 1
    self.db.tasks[#self.db.tasks + 1] = copy
    changed(self)
    return true, copyTask(copy)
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

-- item: a different item for a shopping task; by default it keeps its own,
-- with the count the new text gives it, for as long as the text names it.
function Methods:SetText(id, text, item)
    local task = find(self, id)
    if not task then return false, 'That task no longer exists.' end
    local clean, err = cleanText(text)
    if not clean then return false, err end
    if item ~= nil and not Items.Valid(item) then return false, 'Invalid item.' end
    if task.text == clean and item == nil then return true end
    task.text = clean
    task.item = Items.Copy(item) or task.item and Items.FromText(task.item, clean)
    fitItem(task)
    return changed(self)
end

-- When the task is for: a date or a repeat ('daily', 'weekly'), or neither.
function Methods:SetWhen(id, due, repeats)
    local task = find(self, id)
    if not task then return false, 'That task no longer exists.' end
    local ok, err = Store.ValidWhen(due, repeats)
    if not ok then return false, err end
    if repeats and task.quest then return false, "A quest's task can't repeat." end
    task.due, task.repeats = due, repeats
    return changed(self)
end

-- Unticks repeating tasks ticked before the last reset.
-- since: { daily = when the last daily reset was, weekly = ... }; a missing one
-- is not known, so its tasks stay as they are. Returns true and how many.
function Methods:ReopenRepeating(since)
    local reopened = 0
    for _, task in ipairs(self.db.tasks) do
        local reset = task.done and task.repeats and since[task.repeats]
        if reset and (task.completed or 0) < reset then
            task.done, task.completed = false, nil
            reopened = reopened + 1
        end
    end
    if reopened > 0 then changed(self) end
    return true, reopened
end

-- Makes this the task's only location. Pass nil to remove them all.
function Methods:SetPlace(id, place)
    local task = find(self, id)
    if not task then return false, 'That task no longer exists.' end
    if place ~= nil then
        local ok, err = Store.ValidPlace(place)
        if not ok then return false, err end
    end
    setLocations(task, { { place = copyPlace(place) } })
    return changed(self)
end

-- Adds a location to the ones the task has.
function Methods:AddPlace(id, place)
    local task = find(self, id)
    if not task then return false, 'That task no longer exists.' end
    local ok, err = Store.ValidPlace(place)
    if not ok then return false, err end
    if Places.Find(task, Places.Key(place)) then return false, 'That task already has that location.' end
    local locations = Places.Of(task)
    locations[#locations + 1] = { place = copyPlace(place) }
    setLocations(task, locations)
    return changed(self)
end

-- Swaps one location (key: Places.Key of its place) for another.
function Methods:ReplacePlace(id, key, place)
    local task = find(self, id)
    if not task then return false, 'That task no longer exists.' end
    local ok, err = Store.ValidPlace(place)
    if not ok then return false, err end
    local _, index = Places.Find(task, key)
    if not index then return false, 'That task no longer has that location.' end
    local newKey = Places.Key(place)
    if newKey == key then return true end
    if Places.Find(task, newKey) then return false, 'That task already has that location.' end
    local locations = Places.Of(task)
    locations[index] = { place = copyPlace(place) }
    setLocations(task, locations)
    return changed(self)
end

function Methods:RemovePlace(id, key)
    local task = find(self, id)
    if not task then return false, 'That task no longer exists.' end
    local _, index = Places.Find(task, key)
    if not index then return false, 'That task no longer has that location.' end
    local locations = Places.Of(task)
    table.remove(locations, index)
    setLocations(task, locations)
    return changed(self)
end

-- Where to go for a location with no exact point of its own (nil forgets it).
-- key: which location (default: the first). Changing it forgets the waypoint.
function Methods:SetWaypoint(id, point, key)
    local task = find(self, id)
    if not task then return false, 'That task no longer exists.' end
    local location = task
    if key ~= nil then
        location = Places.Find(task, key)
        if not location then return false, 'That task no longer has that location.' end
    end
    if point ~= nil then
        if not keepsWaypoint(location.place) then
            return false, "This location can't keep a waypoint."
        end
        local ok, err = Store.ValidWaypoint(point)
        if not ok then return false, err end
    end
    location.waypoint = copyWaypoint(point)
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
    if place ~= nil then setLocations(task, { { place = copyPlace(place) } }) end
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

-- Puts back a task that Remove took out: `task` is what Get returned before.
function Methods:Restore(task)
    if find(self, task.id) then return false, 'That task is already there.' end
    local index = #self.db.tasks + 1
    while index > 1 and self.db.tasks[index - 1].id > task.id do index = index - 1 end
    table.insert(self.db.tasks, index, copyTask(task))
    return changed(self)
end

-- Removes completed tasks visible to `character` (nil = every completed task),
-- except repeating ones, which come back.
function Methods:ClearCompleted(character)
    local kept, removed = {}, 0
    for _, task in ipairs(self.db.tasks) do
        local visible = character == nil or task.owner == nil or task.owner == character
        if task.done and visible and not task.repeats then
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
