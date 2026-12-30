-- /wanderlist (or /wl) chat commands.
local _, ns = ...
local app = ns.app

local HELP = {
    '/wanderlist (or /wl) - show or hide the task list',
    '/wanderlist add <task> - add a task',
    '/wanderlist here - show or hide the tasks for where you are',
    '/wanderlist here <task> - add a task pinned to where you are',
    '/wanderlist quests - add quests from your quest log',
    '/wanderlist reagents - add what your tracked recipes still need',
    '/wanderlist export - export your open tasks to share',
    '/wanderlist import - add tasks someone exported',
    '/wanderlist new - see what changed in this version',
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
        ns.AddTask(rest, false, ns.Farming.ItemIn(rest))
    elseif command == 'here' and rest ~= '' then
        ns.AddTask(rest, true, ns.Farming.ItemIn(rest))
    elseif command == 'here' then
        ns.Tracker.ToggleHere()
    elseif command == 'new' or command == 'changelog' then
        ns.WhatsNew:Open()
    elseif command == 'quests' then
        ns.QuestPicker:Toggle()
    elseif command == 'reagents' then
        ns.Recipes.AddMissing()
    elseif command == 'export' then
        ns.ShareText:CopyAll()
    elseif command == 'import' then
        ns.ShareText:OpenAdd()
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
    elseif command == 'mapdebug' then
        -- What the map markers did last on OpenMap's map (not in the help list).
        local report = ns.MapPins._stitched
        ns.Notify('OpenMap stitched = ' .. tostring(ns.OpenMap.Stitched()))
        if not report then
            ns.Notify('No markers picked on OpenMap\'s map yet: open the world map first.')
        else
            local view = report.view
            ns.Notify(string.format('Map underneath = %s, canvas scale = %s', tostring(report.host), tostring(report.scale)))
            ns.Notify(view and string.format('View = %.3f..%.3f x %.3f..%.3f', view.left, view.right, view.top, view.bottom) or 'View = none')
            for _, zone in ipairs(report.zones) do
                ns.Notify(string.format('  zone %s: near=%s detail=%s detail markers=%d',
                    tostring(zone.mapID), tostring(zone.near), tostring(zone.detail), zone.pins))
            end
            ns.Notify('Markers shown = ' .. tostring(ns.MapPins._world.count))
        end
        local mini = ns.MapPins.MinimapReport()
        ns.Notify(string.format('Minimap: shape %s (height/width %.2f), strata %s; Alt-click layer %s at %s',
            mini.shape, mini.aspect, mini.minimapStrata, mini.taking and 'on' or 'off', mini.strata))
        if mini.missed then
            ns.Notify('The minimap got an Alt-click itself (layer was ' .. (mini.missed.taking and 'on' or 'off')
                .. '); under the cursor: ' .. (mini.missed.under ~= '' and mini.missed.under or 'nothing'))
        end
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
