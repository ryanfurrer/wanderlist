-- "Set waypoint..." for a task pinned to a zone, subzone, dungeon or raid: the
-- world map opens at the task's zone (a dungeon or raid has none, so at the
-- map you're on), and the next map pin you place there (Ctrl-click, the
-- game's own way) becomes the task's waypoint and is set at once. A chat line
-- and a banner on the map say what to do:
--   [ Ctrl-click where you want to go for Train.        [Cancel] ]
-- Cancel, or closing the map, stops waiting. The task keeps its
-- location; the waypoint is saved with it (TaskStore SetWaypoint).
local _, ns = ...
local app, Kit, Places = ns.app, ns.Kit, ns.Places

local Picker = {}
ns.WaypointPicker = Picker

local PAD = Kit.PAD
local MAX_TEXT, NAME_LIMIT, GAP = 360, 40, 12

local function shorten(text, limit)
    if #text <= limit then return text end
    return text:sub(1, limit - 3) .. '...'
end

function Picker:Build()
    if self.banner then return self.banner end
    local b = CreateFrame('Frame', nil, WorldMapFrame, 'BackdropTemplate')
    self.banner = b
    b:Hide()
    b:SetFrameStrata('DIALOG')
    b:EnableMouse(true)
    Kit.Dialog(b)
    Kit.Solid(b)
    b:SetPoint('TOP', WorldMapFrame.ScrollContainer or WorldMapFrame, 'TOP', 0, -PAD)

    b.text = Kit.Text(b, 'body', 'text')
    b.text:SetPoint('LEFT', PAD, 0)
    b.text:SetJustifyH('LEFT')
    b.cancel = Kit.Button(b, { label = 'Cancel', variant = 'secondary', size = 'sm', onClick = function() self:Stop() end })
    b.cancel:SetPoint('RIGHT', -PAD, 0)

    WorldMapFrame:HookScript('OnHide', function() self:Stop() end)
    return b
end

function Picker:ShowBanner(message)
    local b = self:Build()
    b.text:SetWidth(0)
    b.text:SetText(message)
    local width = math.min(MAX_TEXT, math.ceil(b.text:GetStringWidth() or 0))
    b.text:SetWidth(width)
    local height = math.max(b.text:GetStringHeight() or 0, b.cancel:GetHeight() or 0)
    b:SetSize(PAD + width + GAP + (b.cancel:GetWidth() or 0) + PAD, height + PAD * 2)
    b:Show()
end

function Picker:IsWaiting()
    return self.taskID ~= nil
end

-- Waits for a map pin for one of task id's locations (key: Places.Key of its
-- place), with the map open at its zone.
function Picker:Start(id, key)
    local task = ns.tasks:Get(id)
    local location = Places.Find(task, key)
    if not location then return end
    -- Opening game panels from an addon in combat can block your actions.
    if InCombatLockdown and InCombatLockdown() then
        return ns.Notify('You can pick a waypoint on the map after combat.')
    end
    if not (WorldMapFrame and type(OpenWorldMap) == 'function' and pcall(OpenWorldMap, location.place.mapID)) then
        return ns.Notify("Wanderlist couldn't open the world map.")
    end
    self.taskID, self.placeKey = id, key
    local message = 'Ctrl-click where you want to go for ' .. Kit.Escape(shorten(task.text, NAME_LIMIT)) .. '.'
    ns.Notify('Ctrl-click the map where you want to go for ' .. Kit.Escape(task.text) .. '.')
    self:ShowBanner(message)
end

function Picker:Stop()
    self.taskID, self.placeKey = nil, nil
    if self.banner then self.banner:Hide() end
end

-- The game says the map pin changed: placed (the click we're waiting for),
-- moved, or removed (no pin, so keep waiting).
function Picker:OnPin()
    if not self.taskID then return end
    local pin = ns.Locator.MapPin(app:Get('spotRadius'))
    if not pin then return end
    local id, key = self.taskID, self.placeKey
    self:Stop()
    local point = { mapID = pin.mapID, x = pin.x, y = pin.y, label = pin.label }
    if ns.Command('SetWaypoint', id, point, key) then
        local task = ns.tasks:Get(id)
        ns.Waypoints.Set(task, (Places.Find(task, key)))
    end
end

local scope = app:Scope('waypoint-picker')
Kit.Check(scope:Event('USER_WAYPOINT_UPDATED', function() Picker:OnPin() end))
