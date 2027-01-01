-- The Profiles page of the settings window: which one is in use, and making,
-- filling and resetting them. What can't be undone asks first, in its own row.
local _, ns = ...
local app, Kit = ns.app, ns.Kit
local profiles = app.profiles

local GAP, NAME_MAX, MOST = 8, 48, 32

-- ask: 'copy' or 'reset', while that row asks. source: the profile to copy from.
-- said: what a row's hint says instead, { row, text, wrong }.
local state = {}

local function render() ns.options:Render() end
local function say(row, text, wrong) state.said = { row = row, text = text, wrong = wrong == true } end
local function ask(what)
    state.ask, state.said = what, nil
    render()
end

local function others()
    local active, choices = profiles:Active(), {}
    for _, name in ipairs(profiles:List()) do
        if name ~= active then choices[#choices + 1] = { value = name, label = name } end
    end
    return choices
end

-- The chosen source, or the first there is.
local function source()
    local choices = others()
    for _, choice in ipairs(choices) do
        if choice.value == state.source then return choice.value end
    end
    return choices[1] and choices[1].value
end

-- A row's hint: what it just did or what's wrong, else what it does.
local function hint(row, usual)
    return function()
        local said = state.said
        if said and said.row == row then return said.text, said.wrong end
        return usual()
    end
end

---------------------------------------------------------------- the rows' controls

local function holder(parent)
    local frame = CreateFrame('Frame', nil, parent)
    frame:SetHeight(Kit.CONTROL)
    return frame
end

-- Cancel comes first, where the button that asked was, so clicking twice by
-- accident changes nothing.
local function question(frame, confirm, onConfirm)
    local cancel = Kit.Button(frame, { label = 'Cancel', variant = 'secondary', onClick = function() ask(nil) end })
    local yes = Kit.Button(frame, { label = confirm, variant = 'destructive', onClick = onConfirm })
    cancel:SetPoint('TOPLEFT')
    yes:SetPoint('LEFT', cancel, 'RIGHT', GAP, 0)
    return function(shown)
        cancel:SetShown(shown)
        yes:SetShown(shown)
        Kit.FitControl(cancel)
        Kit.FitControl(yes)
    end
end

local function inUse(parent)
    local dropdown = Kit.Dropdown(parent, 'profile', {
        choices = function()
            local choices = {}
            for index, name in ipairs(profiles:List()) do choices[index] = { value = name, label = name } end
            return choices
        end,
        get = function() return profiles:Active() end,
        set = function(name) if name ~= profiles:Active() then Kit.Check(profiles:Switch(name)) end end,
    })
    return {
        frame = dropdown,
        Layout = function(_, width) dropdown:SetWidth(width) end,
        Update = function(_, off)
            dropdown:Update()
            dropdown:SetEnabled(not off)
        end,
    }
end

local function wrongWith(name)
    if name == '' then return 'Type a name for the new profile first.' end
    if name:find('[%c|]') then return "A profile's name can't have a | in it." end
    if #name > NAME_MAX then return 'That name is too long. Try a shorter one.' end
    local names = profiles:List()
    for _, other in ipairs(names) do
        if other == name then return 'You already have a profile called ' .. name .. '.' end
    end
    if #names >= MOST then return 'You have ' .. MOST .. ' profiles, which is the most you can have.' end
end

local function newProfile(parent)
    local frame = holder(parent)
    local input = Kit.Input(frame, 'name', NAME_MAX)
    local placeholder = Kit.Placeholder(input, 'Name')
    input:SetPoint('TOPLEFT')
    local function create()
        local name = (input:GetText() or ''):match('^%s*(.-)%s*$')
        local wrong = wrongWith(name)
        if not wrong then
            local ok, err = profiles:Duplicate(name)
            if not ok then wrong = "The profile couldn't be made: " .. tostring(err and err.message) end
        end
        if wrong then
            say('new', wrong, true)
            input:SetFocus()
        else
            input:SetText('')
            input:ClearFocus()
            say('new', 'You made ' .. name .. ", and it's now in use.")
        end
        render()
    end
    local button = Kit.Button(frame, { label = 'Create', variant = 'secondary', onClick = create })
    button:SetPoint('TOPRIGHT')
    input:SetPoint('RIGHT', button, 'LEFT', -GAP, 0)
    input:SetScript('OnEnterPressed', create)
    input:SetScript('OnEscapePressed', function(self) self:ClearFocus() end)
    input:HookScript('OnTextChanged', function()
        if not (state.said and state.said.row == 'new' and input:HasFocus()) then return end
        state.said = nil
        ns.options.RenderSoon()
    end)
    Kit.FocusRing(input)
    local order = { input, Kit.Focusable(button) }
    for _, field in ipairs(order) do
        field:SetScript('OnTabPressed', function() Kit.FocusNext(order, field, Kit.ShiftDown()) end)
    end
    return {
        frame = frame, input = input, button = button, flush = true,
        Layout = function(_, width) frame:SetWidth(width) end,
        Update = function(_, off)
            for _, text in ipairs({ input, placeholder }) do
                Kit.Font(text, 'control', { size = Kit.ControlSize() })
            end
            Kit.FitControl(button)
            input:SetEnabled(not off)
            button:SetEnabled(not off)
        end,
    }
end

local function copyProfile(parent)
    local frame = holder(parent)
    local dropdown = Kit.Dropdown(frame, 'source', {
        choices = others, get = source,
        set = function(name)
            state.source, state.said = name, nil
            ns.options.RenderSoon()
        end,
    })
    dropdown:SetPoint('TOPLEFT')
    local button = Kit.Button(frame, { label = 'Copy', variant = 'secondary', onClick = function() ask('copy') end })
    button:SetPoint('TOPRIGHT')
    dropdown:SetPoint('RIGHT', button, 'LEFT', -GAP, 0)
    local showQuestion = question(frame, 'Replace', function()
        local from = source()
        local ok, err = profiles:CopyFrom(from)
        if Kit.Check(ok, err) then say('copy', profiles:Active() .. ' now has the same settings as ' .. from .. '.') end
        state.ask = nil
        render()
    end)
    return {
        frame = frame, dropdown = dropdown, button = button,
        Layout = function(_, width) frame:SetWidth(width) end,
        Update = function(_, off)
            Kit.FitControl(button)
            local asking, any = state.ask == 'copy', source() ~= nil
            dropdown:Update()
            if not any then dropdown:OverrideText('None') end
            dropdown:SetEnabled(any and not off)
            button:SetEnabled(any and not off)
            dropdown:SetShown(not asking)
            button:SetShown(not asking)
            showQuestion(asking)
        end,
    }
end

local function resetProfile(parent)
    local frame = holder(parent)
    local button = Kit.Button(frame, { label = 'Reset all settings...', variant = 'secondary', onClick = function() ask('reset') end })
    button:SetPoint('TOPLEFT')
    local showQuestion = question(frame, 'Reset', function()
        if Kit.Check(profiles:Reset()) then say('reset', 'Every setting in ' .. profiles:Active() .. ' is back to its default.') end
        state.ask = nil
        render()
    end)
    return {
        frame = frame, button = button,
        Layout = function(_, width) frame:SetWidth(width) end,
        Update = function(_, off)
            Kit.FitControl(button)
            button:SetEnabled(not off)
            button:SetShown(state.ask ~= 'reset')
            showQuestion(state.ask == 'reset')
        end,
    }
end

---------------------------------------------------------------- the page

ns.ProfilesPage = {
    id = 'profiles', name = 'Profiles', icon = Kit.ICONS.profiles, apart = true,
    onLeave = function() state.ask, state.said = nil, nil end,
    rows = {
        {
            name = 'Profile in use', make = inUse,
            hint = 'A profile is a full set of these settings. Every character uses the one you choose.',
        },
        { name = 'New profile', make = newProfile, hint = hint('new', function() return 'Starts as a copy of the one in use.' end) },
        {
            name = 'Copy settings from', make = copyProfile,
            hint = hint('copy', function()
                local active, from = profiles:Active(), source()
                if not from then return 'Make another profile first, then you can copy settings between them.' end
                if state.ask == 'copy' then return 'Replace everything in ' .. active .. ' with ' .. from .. "'s settings?" end
                return 'Replaces the settings in ' .. active .. '. Your tasks stay the same.'
            end),
        },
        {
            name = 'Start over', make = resetProfile,
            hint = hint('reset', function()
                local active = profiles:Active()
                if state.ask == 'reset' then return 'Put every setting in ' .. active .. ' back to its default?' end
                return 'Puts every setting in ' .. active .. ' back to its default. Your tasks stay the same.'
            end),
        },
    },
}
