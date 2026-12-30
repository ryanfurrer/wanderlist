-- Dates and resets in the game: what day it is, when the daily and weekly
-- resets are (all C_DateAndTime calls), and what happens then. The rules are
-- Core/Due.lua.
local _, ns = ...
local app, Kit, Due, Match = ns.app, ns.Kit, ns.Due, ns.Match
local V = ns.SomethingNeedDoing.Values

local Schedule = {}
ns.Schedule = Schedule

local DAY = 24 * 60 * 60
local LENGTHS = { daily = DAY, weekly = 7 * DAY }
-- The server may be a moment behind its own countdown.
local AFTER_RESET = 5

local scope = app:Scope('schedule')

-- Changes at midnight, when what's due changes. Views watch it.
ns.dayState = app:State({ today = '' })

function Schedule.Today() return date('%Y-%m-%d', time()) end

local function secondsUntil(kind)
    local read = C_DateAndTime and C_DateAndTime[kind == 'daily' and 'GetSecondsUntilDailyReset' or 'GetSecondsUntilWeeklyReset']
    local ok, seconds = pcall(read or error)
    return ok and V.Number(seconds) and seconds > 0 and seconds <= LENGTHS[kind] and seconds or nil
end

-- Whether the game says when this reset is.
function Schedule.Knows(kind) return secondsUntil(kind) ~= nil end

-- 'Resets in 5 hours', or nil while the game hasn't said.
function Schedule.ResetsIn(kind)
    local seconds = secondsUntil(kind)
    if not seconds then return nil end
    local amount, unit = math.ceil(seconds / 60), 'minute'
    if seconds > DAY then
        amount, unit = math.floor(seconds / DAY + 0.5), 'day'
    elseif amount >= 60 then
        amount, unit = math.floor(seconds / 3600 + 0.5), 'hour'
    end
    return string.format('Resets in %d %s%s', amount, unit, amount == 1 and '' or 's')
end

local function reopen()
    local since, soonest = {}, nil
    for kind, length in pairs(LENGTHS) do
        local seconds = secondsUntil(kind)
        if seconds then
            since[kind] = time() + seconds - length
            soonest = math.min(soonest or seconds, seconds)
        end
    end
    ns.Command('ReopenRepeating', since)
    if soonest then Kit.Check(scope:After(soonest + AFTER_RESET, 'reset', reopen)) end
end

local function turnOver()
    local now = date('*t', time())
    ns.dayState:Update(function(draft) draft.today = Schedule.Today() end)
    Kit.Check(scope:After(DAY - (now.hour * 60 + now.min) * 60 - now.sec + 1, 'midnight', turnOver))
end

-- What a task's row says about when it's for, colored when it's due; or nil.
function Schedule.Describe(task)
    local text, pressing = Due.Describe(task, Schedule.Today())
    return text and pressing and Kit.ColorText(text, 'accent') or text
end

local function remind()
    local today, now, late = Schedule.Today(), 0, 0
    local character = ns.CharacterKey()
    for _, task in ipairs(ns.tasks:All()) do
        if task.due and not task.done and Match.Visible(task, character) then
            if task.due == today then now = now + 1 elseif task.due < today then late = late + 1 end
        end
    end
    local function count(number) return number .. (number == 1 and ' task' or ' tasks') end
    local parts = {}
    if now > 0 then parts[#parts + 1] = 'Due today: ' .. count(now) .. '.' end
    if late > 0 then parts[#parts + 1] = 'Overdue: ' .. count(late) .. '.' end
    if #parts > 0 then ns.Notify(table.concat(parts, ' ')) end
end

app:OnReady(function()
    turnOver()
    Kit.Check(scope:Event('PLAYER_ENTERING_WORLD', function(initialLogin)
        reopen()
        if initialLogin == true then remind() end
    end))
end)
