-- When a task is for: a date, or every daily or weekly reset. Plain Lua only.
--
-- A date is 'YYYY-MM-DD', the player's own calendar day, so dates sort as text.
-- `repeats` is one of Due.REPEATS; a repeating task comes back unticked at that
-- reset (TaskStore's ReopenRepeating).
local _, ns = ...
ns = ns or {}

local Due = {}
ns.Due = Due

Due.REPEATS = {
    daily = { open = 'Every day', done = 'Comes back at the daily reset' },
    weekly = { open = 'Every week', done = 'Comes back at the weekly reset' },
}

local MONTHS = { 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec' }
local WEEKDAYS = { [0] = 'Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday' }
local FEBRUARY_ENDS_YEAR = 306

local function parts(date)
    if type(date) ~= 'string' then return nil end
    local year, month, day = date:match('^(%d%d%d%d)%-(%d%d)%-(%d%d)$')
    return tonumber(year), tonumber(month), tonumber(day)
end

-- Days since 0000-03-01: with years starting in March, the leap day comes last.
local function dayNumber(year, month, day)
    if month < 3 then year, month = year - 1, month + 12 end
    return year * 365 + math.floor(year / 4) - math.floor(year / 100) + math.floor(year / 400)
        + math.floor((153 * (month - 3) + 2) / 5) + day - 1
end

local function fromDayNumber(number)
    local year = math.floor((number + FEBRUARY_ENDS_YEAR) / 365.2425) + 1
    while dayNumber(year, 1, 1) > number do year = year - 1 end
    local month = 12
    while dayNumber(year, month, 1) > number do month = month - 1 end
    return string.format('%04d-%02d-%02d', year, month, number - dayNumber(year, month, 1) + 1)
end

function Due.Add(date, days)
    return fromDayNumber(dayNumber(parts(date)) + days)
end

function Due.Valid(date)
    local year, month, day = parts(date)
    if not year or month < 1 or month > 12 or day < 1 or day > 31 then return false end
    return fromDayNumber(dayNumber(year, month, day)) == date
end

function Due.Weekday(date)
    return WEEKDAYS[(dayNumber(parts(date)) + 3) % 7]
end

-- 'Jan 5', with the year when it isn't this one.
function Due.Name(date, today)
    local year, month, day = parts(date)
    local name = MONTHS[month] .. ' ' .. day
    return year == parts(today) and name or name .. ', ' .. year
end

-- 'Due tomorrow', 'Due Friday', 'Due Jan 5', 'Was due Jan 5'
function Due.Text(date, today)
    local away = dayNumber(parts(date)) - dayNumber(parts(today))
    if away < 0 then return away == -1 and 'Was due yesterday' or 'Was due ' .. Due.Name(date, today) end
    if away == 0 then return 'Due today' end
    if away == 1 then return 'Due tomorrow' end
    return 'Due ' .. (away < 7 and Due.Weekday(date) or Due.Name(date, today))
end

-- What a task's row says about when it's for, and whether that's now or past;
-- nil when there's nothing to say.
function Due.Describe(task, today)
    if task.repeats then return Due.REPEATS[task.repeats][task.done and 'done' or 'open'], false end
    if task.due and not task.done then return Due.Text(task.due, today), task.due <= today end
end

-- Whether a comes before b by date: dated tasks first, soonest first. nil for a tie.
function Due.Before(a, b)
    if a.due == b.due then return nil end
    if not (a.due and b.due) then return a.due ~= nil end
    return a.due < b.due
end

return Due
