-- What's in the settings window, by category. UI/SettingsWindow.lua draws it.
-- A row is { name, hint, and one of:
--     key                          a checkbox
--     key, choices = function      a dropdown; fonts: each choice shown in itself
--     key, step, text, times       a slider; text: how a value reads; times: how many
--                                  of what it shows make one of what's saved
--     button, onClick              a button
--     make                         its own control (UI/SettingsProfiles.lua) }
-- needs: a setting that has to be on for this one to do anything.
local _, ns = ...
local app, Kit = ns.app, ns.Kit

-- The Skin list: Forever first (shown without SND's "WoW " prefix; its label
-- can't change in the theme itself, see App.lua), then the rest A-Z.
function ns.SkinChoices()
    local choices, forever = {}, nil
    for _, choice in ipairs(app.ui:Themes()) do
        if choice.value == 'forever' then
            forever = { value = choice.value, label = 'Forever' }
        else
            choices[#choices + 1] = { value = choice.value, label = choice.label }
        end
    end
    table.sort(choices, function(a, b) return a.label:lower() < b.label:lower() end)
    if forever then table.insert(choices, 1, forever) end
    return choices
end

local function always(choices) return function() return choices end end
local OWNERS = always({ { value = false, label = 'This character' }, { value = true, label = 'All characters' } })
local PINS = always({
    { value = 'zone', label = 'Zone' }, { value = 'subzone', label = 'Subzone' }, { value = 'spot', label = 'Exact spot' },
})

ns.options.pages = {
    {
        id = 'look', name = 'Appearance', icon = Kit.ICONS.look,
        rows = {
            { key = 'theme', name = 'Skin', choices = ns.SkinChoices },
            { key = 'font', name = 'Font', choices = function() return app.fonts:Entries() end, fonts = true },
            { key = 'fontSize', name = 'Text size', step = 1, text = tostring },
            {
                key = 'scale', name = 'Window scale', step = 5, times = 100, text = function(value) return value .. '%' end,
                hint = 'Makes the list, popup and cards bigger or smaller. Settings stays this size.',
            },
            { key = 'animations', name = 'Animations', hint = 'Tasks slide to their new places, and cards slide out.' },
            { key = 'listScrollFade', name = 'Fade the ends of long lists', hint = "Shows there's more to scroll to." },
        },
    },
    {
        id = 'list', name = 'Task list', icon = Kit.ICONS.list,
        rows = {
            {
                key = 'windowLayout', name = 'Layout', choices = always(ns.List.LAYOUT_CHOICES),
                hint = 'Also in the ... menu at the top of the list.',
            },
            { key = 'farmingInAll', name = 'Show farming goals in All', hint = 'Farming and search always show them.' },
            { key = 'openAtLogin', name = 'Open the list at login' },
            { key = 'listEscapeCloses', name = 'Escape closes the list' },
            {
                name = 'List size', button = 'Reset size', onClick = function() ns.List:ResetSize() end,
                hint = "Drag the list's bottom-right corner to resize it.",
            },
            {
                name = 'Keyboard shortcuts', button = 'Set keys...', onClick = function() ns.OpenKeyBindings() end,
                hint = 'Show the list, show tasks here, or add a task here.',
            },
        },
    },
    {
        id = 'add', name = 'Adding tasks', icon = Kit.ICONS.adding,
        rows = {
            { key = 'newTasksAllCharacters', name = 'New tasks are for', choices = OWNERS },
            { key = 'pinPrecision', name = 'Shift+Enter pins to', choices = PINS, hint = "Adds the task where you're standing." },
            {
                key = 'spotRadius', name = 'Size of an exact spot', step = 5, text = function(value) return value .. ' yards' end,
                hint = 'How close you need to be for its tasks to show up.',
            },
            { key = 'mapClickAdd', name = 'Alt-click a map to add a task', hint = 'Works on the world map and the minimap.' },
            {
                key = 'questAutoAdd', name = 'Add quests when I accept them',
                hint = 'Turning a quest in ticks it off. Abandoning it deletes the task.',
            },
        },
    },
    {
        id = 'popup', name = 'Arrival popup', icon = Kit.ICONS.arrival,
        rows = {
            {
                key = 'popupEnabled', name = 'Show tasks when I arrive somewhere',
                hint = 'When this is off, the popup only opens when you ask for it.',
            },
            { key = 'popupSound', name = 'Play a sound', needs = 'popupEnabled' },
            {
                key = 'popupWaitForCombat', name = 'Hide it during combat', needs = 'popupEnabled',
                hint = 'It comes back when the fight ends.',
            },
            {
                key = 'popupNearby', name = 'Include the rest of the zone',
                hint = 'In Goldshire, it also counts tasks elsewhere in Elwynn Forest.',
            },
            { key = 'popupEscapeCloses', name = 'Escape closes the popup' },
            { name = 'See how it looks', button = 'Preview popup', onClick = function() ns.Popup:Preview() end },
        },
    },
    {
        id = 'map', name = 'Maps', icon = Kit.ICONS.maps,
        rows = {
            { key = 'mapIcons', name = 'Show tasks on the world map', hint = "Subzones appear once you've explored them." },
            { key = 'minimapIcons', name = 'Show tasks on the minimap' },
            { key = 'minimapButton', name = 'Show the minimap button', hint = 'Without it, type /wl to open the list.' },
        },
    },
    ns.ProfilesPage,
}
