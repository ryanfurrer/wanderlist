-- /wanderlist (or /wl) chat commands.
local _, ns = ...
local app = ns.app

local HELP = {
    '/wanderlist (or /wl) - show or hide the task list',
    '/wanderlist add <task> - add a task',
    '/wanderlist here - show or hide the tasks for where you are',
    '/wanderlist here <task> - add a task pinned to where you are',
    '/wanderlist quests - add quests from your quest log',
    '/wanderlist options - open settings',
    '/wanderlist debug - show character details for bug reports',
}

local function handle(input)
    input = (input or ''):gsub('^%s+', ''):gsub('%s+$', '')
    local command, rest = input:match('^(%S+)%s*(.*)$')
    command = command and command:lower() or ''

    if command == '' then
        ns.List:Toggle()
    elseif command == 'add' then
        ns.AddTask(rest, false)
    elseif command == 'here' and rest ~= '' then
        ns.AddTask(rest, true)
    elseif command == 'here' then
        ns.Tracker.ToggleHere()
    elseif command == 'quests' then
        ns.QuestPicker:Toggle()
    elseif command == 'check' then
        -- Older name for the same thing; always opens.
        ns.Tracker.ShowHere()
    elseif command == 'debug' then
        local sources = ns.CharacterSources()
        for _, key in ipairs({ 'UnitName', 'UnitFullName', 'UnitFullNameRealm', 'GetNormalizedRealmName', 'GetRealmName' }) do
            ns.Notify(key .. ' = ' .. tostring(sources[key]))
        end
        ns.Notify('Character = ' .. tostring(ns.CharacterKey()))
        ns.Notify('New tasks shared = ' .. tostring(app:Get('newTasksAllCharacters')))
    elseif command == 'buttons' then
        -- Every button style, for checking the look (not in the help list).
        ns.Gallery:Toggle()
    elseif command == 'options' or command == 'settings' or command == 'config' then
        local ok, err = ns.options:Open()
        if not ok then ns.Notify(err.message) end
    else
        for _, line in ipairs(HELP) do ns.Notify(line) end
    end
end

-- /wl is a shortcut; if another addon already owns it, /wanderlist still works.
for _, command in ipairs({ '/wanderlist', '/wl' }) do
    local registered, err = app:Slash(command, handle)
    if not registered then app.log:Info(command .. ' unavailable: ' .. tostring(err and err.message)) end
end
