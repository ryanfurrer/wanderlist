-- Unit tests for the plain-Lua domain (Core/). Run from the repository root:
--   lua tests/run.lua            (any Lua 5.1)
--   python tools/test.py         (no Lua installed: uses the lupa package)
local ns = {}
assert(loadfile('Wanderlist/Core/TaskStore.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/Match.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/Search.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/Groups.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/Pins.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/Changelog.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Data/Areas.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Data/Changelog.lua'))('Wanderlist', ns)
local Store, Match, Search, Groups, Pins, Changelog = ns.TaskStore, ns.Match, ns.Search, ns.Groups, ns.Pins, ns.Changelog

local total, failed = 0, 0
local function test(name, run)
    total = total + 1
    local ok, err = pcall(run)
    if ok then
        print('PASS ' .. name)
    else
        failed = failed + 1
        print('FAIL ' .. name .. ': ' .. tostring(err))
    end
end

local function newStore()
    local clock = 1000
    return Store.New(Store.Normalize(nil), function() clock = clock + 1; return clock end)
end

local ELWYNN, GOLDSHIRE_INN, STORMWIND = 1429, 9001, 1453
local zonePlace = { kind = 'zone', mapID = ELWYNN, zone = 'Elwynn Forest', label = 'Elwynn Forest' }
local subzonePlace = { kind = 'subzone', mapID = ELWYNN, zone = 'Elwynn Forest', subzone = 'Goldshire', label = 'Goldshire, Elwynn Forest' }
local spotPlace = { kind = 'spot', mapID = ELWYNN, zone = 'Elwynn Forest', x = 0.42, y = 0.65, radius = 40, label = 'Goldshire (42.0, 65.0)' }

-- A fake location: 1000x1000-yard maps, player at (x, y) on Elwynn.
local function here(opts)
    opts = opts or {}
    local chain = opts.chain or { ELWYNN }
    local inChain = {}
    for _, id in ipairs(chain) do inChain[id] = true end
    return {
        mapID = chain[1], zoneMapID = ELWYNN, zone = opts.zone or 'Elwynn Forest', subzone = opts.subzone or '',
        inChain = inChain,
        positionOn = function(mapID)
            if opts.x and mapID == ELWYNN then return opts.x, opts.y end
        end,
        yardsBetween = function(_, x1, y1, x2, y2)
            local dx, dy = (x1 - x2) * 1000, (y1 - y2) * 1000
            return math.sqrt(dx * dx + dy * dy)
        end,
    }
end

test('normalize creates a fresh database', function()
    local db = Store.Normalize(nil)
    assert(db.version == 1 and db.nextID == 1 and #db.tasks == 0)
end)

test('normalize refuses unknown versions instead of overwriting', function()
    local db, err = Store.Normalize({ version = 99, tasks = { 'future data' } })
    assert(db == nil and err:find('99'))
end)

test('normalize keeps valid tasks and quarantines broken ones', function()
    local db = Store.Normalize({
        version = 1, nextID = 2,
        tasks = {
            { id = 1, text = 'ok', done = true, place = zonePlace },
            { id = 1, text = 'duplicate id' },
            { id = 7, text = 'bad place', place = { kind = 'spot', mapID = 1 } },
            { text = 'no id' },
        },
    })
    assert(#db.tasks == 2, 'kept ' .. #db.tasks)
    assert(db.tasks[1].place.label == 'Elwynn Forest')
    assert(db.tasks[2].id == 7 and db.tasks[2].place == nil)
    assert(#db.invalid == 3)
    assert(db.nextID == 8, 'nextID ' .. db.nextID)
end)

test('add trims text and rejects empty or oversized text', function()
    local store = newStore()
    local ok, task = store:Add('  Buy bread  ')
    assert(ok and task.text == 'Buy bread' and task.id == 1 and task.done == false)
    assert(not store:Add('   '))
    assert(not store:Add(string.rep('a', Store.MAX_TEXT + 1)))
    assert(store:Revision() == 1)
end)

test('add validates place and owner', function()
    local store = newStore()
    assert(not store:Add('x', { place = { kind = 'spot', mapID = 1, label = 'x', x = 2, y = 0, radius = 5 } }))
    assert(not store:Add('x', { owner = '' }))
    local ok, task = store:Add('x', { place = spotPlace, owner = 'Name-Realm' })
    assert(ok and task.place.radius == 40 and task.owner == 'Name-Realm')
end)

test('returned tasks are copies', function()
    local store = newStore()
    local _, task = store:Add('a', { place = zonePlace })
    task.text = 'changed'
    task.place.label = 'changed'
    local again = store:Get(task.id)
    assert(again.text == 'a' and again.place.label == 'Elwynn Forest')
end)

test('done, text, place, owner, remove', function()
    local store = newStore()
    local _, task = store:Add('a')
    assert(store:SetDone(task.id, true))
    assert(store:Get(task.id).done and store:Get(task.id).completed)
    local revision = store:Revision()
    assert(store:SetDone(task.id, true) and store:Revision() == revision, 'no-op should not bump revision')
    assert(store:SetText(task.id, 'b') and store:Get(task.id).text == 'b')
    assert(store:SetPlace(task.id, subzonePlace) and store:Get(task.id).place.subzone == 'Goldshire')
    assert(store:SetPlace(task.id, nil) and store:Get(task.id).place == nil)
    assert(store:SetOwner(task.id, 'A-B') and store:Get(task.id).owner == 'A-B')
    assert(store:Remove(task.id) and store:Get(task.id) == nil)
    assert(not store:Remove(task.id))
end)

test('a zone or subzone task keeps a waypoint until its place changes', function()
    local store = newStore()
    local point = { mapID = 1429, x = 0.42, y = 0.65, label = 'Elwynn Forest (42.0, 65.0)' }
    local _, task = store:Add('Train', { place = zonePlace })
    assert(store:SetWaypoint(task.id, point))
    local saved = store:Get(task.id).waypoint
    assert(saved.x == 0.42 and saved.label == point.label, 'kept')
    saved.x = 0.9
    assert(store:Get(task.id).waypoint.x == 0.42, 'returned as a copy')
    assert(store:SetWaypoint(task.id, nil) and store:Get(task.id).waypoint == nil, 'forgotten')

    assert(store:SetWaypoint(task.id, point))
    assert(store:SetPlace(task.id, subzonePlace) and store:Get(task.id).waypoint == nil, 'a new place forgets it')

    local ok, err = store:SetWaypoint(task.id, { mapID = 1429, x = 2, y = 0.5, label = 'x' })
    assert(not ok and err == 'A waypoint needs map coordinates.')
    local _, spot = store:Add('Stones', { place = { kind = 'spot', mapID = 1429, zone = 'Elwynn Forest',
        x = 0.4, y = 0.6, radius = 40, label = 'Elwynn Forest (40.0, 60.0)' } })
    ok, err = store:SetWaypoint(spot.id, point)
    assert(not ok and err == 'Only a task pinned to a zone or subzone keeps a waypoint.', 'a spot is its own waypoint')
    local _, nowhere = store:Add('Somewhere')
    assert(not store:SetWaypoint(nowhere.id, point), 'nor does a task with no location')
end)

test('normalize keeps valid waypoints and quarantines the rest', function()
    local point = { mapID = 1429, x = 0.42, y = 0.65, label = 'Elwynn Forest (42.0, 65.0)' }
    local db = Store.Normalize({ version = Store.VERSION, nextID = 4, tasks = {
        { id = 1, text = 'Train', place = zonePlace, waypoint = point },
        { id = 2, text = 'Bad point', place = zonePlace, waypoint = { mapID = 1429, x = 'a', y = 0.5, label = 'x' } },
        { id = 3, text = 'No place', waypoint = point },
    } })
    assert(db.tasks[1].waypoint and db.tasks[1].waypoint.label == point.label)
    assert(db.tasks[2].waypoint == nil and db.tasks[3].waypoint == nil, 'the tasks stay, without the waypoint')
    assert(db.invalid and #db.invalid == 2 and db.invalid[1].reason == 'waypoint')
end)

test('clear completed only touches tasks visible to the character', function()
    local store = newStore()
    local _, mine = store:Add('mine', { owner = 'Me-Realm' })
    local _, alts = store:Add('alts', { owner = 'Alt-Realm' })
    local _, shared = store:Add('shared')
    for _, task in ipairs({ mine, alts, shared }) do store:SetDone(task.id, true) end
    local ok, removed = store:ClearCompleted('Me-Realm')
    assert(ok and removed == 2)
    assert(store:Get(alts.id) ~= nil)
end)

test('zone place matches anywhere in the zone, including child maps', function()
    assert(Match.IsAt(zonePlace, here()))
    assert(Match.IsAt(zonePlace, here({ chain = { GOLDSHIRE_INN, ELWYNN } })))
    assert(not Match.IsAt(zonePlace, here({ chain = { STORMWIND } })))
end)

test('subzone place needs the same subzone in the same zone', function()
    assert(Match.IsAt(subzonePlace, here({ subzone = 'Goldshire' })))
    assert(not Match.IsAt(subzonePlace, here({ subzone = 'Northshire Valley' })))
    assert(not Match.IsAt(subzonePlace, here({ subzone = '' })))
    assert(not Match.IsAt(subzonePlace, here({ chain = { STORMWIND }, subzone = 'Goldshire' })))
end)

test('spot place uses distance with exit hysteresis', function()
    assert(Match.IsAt(spotPlace, here({ x = 0.42, y = 0.65 })))
    assert(Match.IsAt(spotPlace, here({ x = 0.42 + 0.039, y = 0.65 })))      -- 39 yd
    assert(not Match.IsAt(spotPlace, here({ x = 0.42 + 0.045, y = 0.65 })))  -- 45 yd, arriving
    assert(Match.IsAt(spotPlace, here({ x = 0.42 + 0.045, y = 0.65 }), true)) -- 45 yd, already here
    assert(not Match.IsAt(spotPlace, here({ x = 0.42 + 0.05, y = 0.65 }), true)) -- 50 yd > 48
    assert(not Match.IsAt(spotPlace, here()))                                -- no position (instance)
end)

test('tasks here skips done, unpinned and other characters', function()
    local store = newStore()
    store:Add('zone', { place = zonePlace })
    store:Add('unpinned')
    local _, done = store:Add('done', { place = zonePlace })
    store:SetDone(done.id, true)
    store:Add('alt only', { place = zonePlace, owner = 'Alt-Realm' })
    store:Add('mine', { place = zonePlace, owner = 'Me-Realm' })
    local result = Match.TasksHere(store:All(), here(), 'Me-Realm')
    assert(#result == 2 and result[1].text == 'zone' and result[2].text == 'mine')
    assert(#Match.TasksHere(store:All(), nil, 'Me-Realm') == 0)
end)

test('arrivals are tasks that were not here last time', function()
    local present, arrived = Match.Arrivals(nil, { { id = 1 }, { id = 2 } })
    assert(#arrived == 2)
    present, arrived = Match.Arrivals(present, { { id = 2 }, { id = 3 } })
    assert(#arrived == 1 and arrived[1] == 3 and present[2] and not present[1])
    present, arrived = Match.Arrivals(present, {})
    assert(#arrived == 0 and next(present) == nil)
    -- Leaving and coming back counts as arriving again.
    present, arrived = Match.Arrivals(present, { { id = 2 } })
    assert(#arrived == 1 and arrived[1] == 2)
end)

test('polling is only needed on a map with an open spot task', function()
    local store = newStore()
    store:Add('zone', { place = zonePlace })
    assert(not Match.NeedsPolling(store:All(), here(), 'Me-Realm'))
    local _, spot = store:Add('spot', { place = spotPlace })
    assert(Match.NeedsPolling(store:All(), here(), 'Me-Realm'))
    assert(not Match.NeedsPolling(store:All(), here({ chain = { STORMWIND } }), 'Me-Realm'))
    store:SetDone(spot.id, true)
    assert(not Match.NeedsPolling(store:All(), here(), 'Me-Realm'))
end)

test('nearby: the rest of the zone, and cities inside it', function()
    local store = newStore()
    local stormwind = { kind = 'zone', mapID = STORMWIND, zone = 'Stormwind City', label = 'Stormwind City' }
    local wetlands = { kind = 'zone', mapID = 1437, zone = 'Wetlands', label = 'Wetlands' }
    local _, zone = store:Add('zone', { place = zonePlace })
    local _, sub = store:Add('goldshire', { place = subzonePlace })
    local _, spot = store:Add('spot', { place = spotPlace })
    local _, city = store:Add('bank', { place = stormwind })
    store:Add('wetlands', { place = wetlands })
    store:Add('unpinned')
    local _, done = store:Add('done', { place = subzonePlace })
    store:SetDone(done.id, true)
    store:Add('alt', { place = subzonePlace, owner = 'Alt-Realm' })

    -- In Elwynn, away from Goldshire and the spot. The zone task is here, so
    -- it's left out; everything else in Elwynn (and Stormwind) is nearby.
    local at = here()
    local present = Match.Arrivals(nil, Match.TasksHere(store:All(), at, 'Me-Realm'))
    assert(present[zone.id])
    local ids = {}
    for _, task in ipairs(Match.TasksNearby(store:All(), at, 'Me-Realm', present)) do ids[#ids + 1] = task.id end
    assert(table.concat(ids, ',') == table.concat({ sub.id, spot.id, city.id }, ','), table.concat(ids, ','))

    -- In Goldshire, its task is here instead.
    at = here({ subzone = 'Goldshire' })
    present = Match.Arrivals(nil, Match.TasksHere(store:All(), at, 'Me-Realm'))
    for _, task in ipairs(Match.TasksNearby(store:All(), at, 'Me-Realm', present)) do
        assert(task.id ~= sub.id, 'a task here is not also nearby')
    end

    -- Not the other way round: Elwynn isn't inside Stormwind.
    local inCity = here({ chain = { STORMWIND } })
    inCity.zoneMapID = STORMWIND
    local result = Match.TasksNearby(store:All(), inCity, 'Me-Realm', {})
    assert(#result == 1 and result[1].id == city.id)
    assert(#Match.TasksNearby(store:All(), nil, 'Me-Realm') == 0)
end)

test('nearby: every city is inside a real zone', function()
    local names = {}
    for _, zone in ipairs(ns.AreaData.zones) do names[zone.mapID] = zone.name end
    local expected = {
        ['Stormwind City'] = 'Elwynn Forest', Ironforge = 'Dun Morogh', Darnassus = 'Teldrassil',
        Orgrimmar = 'Durotar', ['Thunder Bluff'] = 'Mulgore', Undercity = 'Tirisfal Glades',
    }
    local count = 0
    for city, zone in pairs(Match.CITY_IN_ZONE) do
        count = count + 1
        assert(names[city] and expected[names[city]] == names[zone], tostring(names[city]) .. ' in ' .. tostring(names[zone]))
    end
    assert(count == 6)
end)

test('describe', function()
    assert(Match.Describe(here({ subzone = 'Goldshire' })) == 'Goldshire, Elwynn Forest')
    assert(Match.Describe(here({ subzone = 'Elwynn Forest' })) == 'Elwynn Forest')
    assert(Match.Describe(nil) == '')
end)

local function entries()
    return Search.Prepare({
        { name = 'Elwynn Forest', detail = 'Eastern Kingdoms', zone = true },
        { name = 'Goldshire', detail = 'Elwynn Forest' },
        { name = "Lion's Pride Inn", detail = 'Elwynn Forest' },
        { name = 'Wetlands', detail = 'Eastern Kingdoms', zone = true },
        { name = 'Menethil Harbor', detail = 'Wetlands' },
        { name = 'Menethil Keep', detail = 'Wetlands' },
        { name = 'The Golden Plains', detail = 'Somewhere' },
        { name = 'Trade District', detail = 'Stormwind City' },
    })
end

local function names(list)
    local result = {}
    for index, entry in ipairs(list) do result[index] = entry.name end
    return table.concat(result, ', ')
end

test('search ranks prefix before word-start before substring', function()
    local result = Search.Find(entries(), 'gold')
    assert(names(result) == 'Goldshire, The Golden Plains', names(result))
end)

test('search ignores case and punctuation', function()
    assert(names(Search.Find(entries(), 'LIONS PRIDE')) == "Lion's Pride Inn")
    assert(names(Search.Find(entries(), 'trade-district')) == 'Trade District')
end)

test('every word must match, and the zone name counts', function()
    assert(names(Search.Find(entries(), 'menethil keep')) == 'Menethil Keep')
    -- "wetlands" matches the zone itself first, then its subzones by detail.
    assert(names(Search.Find(entries(), 'wetlands')) == 'Wetlands, Menethil Harbor, Menethil Keep')
    assert(names(Search.Find(entries(), 'district trade')) == 'Trade District', 'word order does not matter')
    assert(#Search.Find(entries(), 'nothing like this') == 0)
    assert(#Search.Find(entries(), '   ') == 0)
end)

test('search limit', function()
    assert(#Search.Find(entries(), 'e', 3) == 3)
end)

test('generated area data has zones, subzones and city districts', function()
    local data = ns.AreaData
    assert(data and data.build and #data.zones > 40, 'zones: ' .. #(data and data.zones or {}))
    local byMap = {}
    for _, zone in ipairs(data.zones) do
        byMap[zone.mapID] = {}
        for _, sub in ipairs(zone.subzones) do
            assert(type(sub[1]) == 'number' and type(sub[2]) == 'string' and sub[2] ~= '')
            assert(not sub[2]:find('UNUSED', 1, true), sub[2])
            byMap[zone.mapID][sub[2]] = sub[1]
        end
    end
    assert(byMap[1429] and byMap[1429]['Goldshire'] == 87, 'Goldshire in Elwynn Forest')
    assert(byMap[1437] and byMap[1437]['Menethil Harbor'], 'Menethil Harbor in Wetlands')
    assert(byMap[1453] and byMap[1453]['Trade District'] == 0, 'Trade District (a city district) in Stormwind')
end)

test('the TOC leaves the version to the packager', function()
    -- A built zip unpacked over the source (e.g. into AddOns, which links here)
    -- would replace the token with a fixed version.
    local toc = assert(io.open('Wanderlist/Wanderlist.toc', 'rb')):read('*a')
    assert(toc:find('\n## Version: @project-version@', 1, true), 'TOC version must be @project-version@')
    assert(not io.open('Wanderlist/LICENSE', 'rb'), 'LICENSE belongs at the repo root; the packager copies it in')
end)

test('sections: zone you are in first, then A to Z, then no location', function()
    local wetlands = { kind = 'zone', mapID = 1437, zone = 'Wetlands', label = 'Wetlands' }
    local tasks = {
        { id = 1, text = 'a' },
        { id = 2, text = 'b', place = wetlands },
        { id = 3, text = 'c', place = subzonePlace },
        { id = 4, text = 'd', place = spotPlace, done = true },
        { id = 5, text = 'e', place = { kind = 'zone', mapID = 1453, zone = 'Stormwind City', label = 'Stormwind City' } },
    }
    local sections = Groups.Build(tasks, 'Stormwind City')
    local names = {}
    for i, s in ipairs(sections) do names[i] = s.name end
    assert(table.concat(names, ',') == 'Stormwind City,Elwynn Forest,Wetlands,No location', table.concat(names, ','))
    assert(sections[1].here and not sections[2].here)
    local elwynn = sections[2]
    assert(#elwynn.tasks == 2 and elwynn.tasks[1].id == 3 and elwynn.tasks[2].id == 4, 'subzone and spot share the zone, order kept')
    assert(elwynn.open == 1, 'done tasks are not counted as open')
    assert(sections[4].key == Groups.NONE)
    assert(#Groups.Build({}, 'Wetlands') == 0)
    -- A place without a zone name falls back to its label.
    assert(Groups.KeyOf({ place = { kind = 'spot', label = 'Somewhere (1, 2)' } }) == 'Somewhere (1, 2)')
end)

test('sections: the add button gets the section zone as a place', function()
    local subzone = { kind = 'subzone', mapID = 1429, zone = 'Elwynn Forest', subzone = 'Goldshire', label = 'Goldshire, Elwynn Forest' }
    local spot = { kind = 'spot', mapID = 1429, zone = 'Elwynn Forest', x = 0.4, y = 0.6, radius = 40, label = 'Elwynn Forest (40.0, 60.0)' }
    local sections = Groups.Build({
        { id = 1, text = 'a', place = spot },
        { id = 2, text = 'b', place = subzone },
        { id = 3, text = 'c' },
        { id = 4, text = 'd', place = { kind = 'spot', mapID = 13, x = 0.1, y = 0.1, radius = 40, label = 'Somewhere (10.0, 10.0)' } },
    }, '')
    local byKey = {}
    for _, section in ipairs(sections) do byKey[section.key] = section end
    -- A subzone task gives the whole zone, even when a spot task comes first.
    local place = Groups.SectionPlace(byKey['Elwynn Forest'])
    assert(place.kind == 'zone' and place.mapID == 1429 and place.zone == 'Elwynn Forest' and place.label == 'Elwynn Forest')
    assert(Store.ValidPlace(place))
    -- Only spots: reuse the place (a copy), so the task lands in the same section.
    local other = Groups.SectionPlace(byKey['Somewhere (10.0, 10.0)'])
    assert(other.kind == 'spot' and other.label == 'Somewhere (10.0, 10.0)')
    other.label = 'changed'
    assert(byKey['Somewhere (10.0, 10.0)'].tasks[1].place.label == 'Somewhere (10.0, 10.0)', 'copied, not shared')
    assert(Groups.KeyOf({ place = Groups.SectionPlace(byKey['Somewhere (10.0, 10.0)']) }) == 'Somewhere (10.0, 10.0)')
    -- No location has none.
    assert(Groups.SectionPlace(byKey[Groups.NONE]) == nil)
    assert(Groups.SectionPlace(nil) == nil)
end)

test('sections: the popup groups the rest of the zone by subzone and city', function()
    local stormwind = { kind = 'subzone', mapID = STORMWIND, zone = 'Stormwind City', subzone = 'Trade District', label = 'Trade District, Stormwind City' }
    local northshire = { kind = 'subzone', mapID = ELWYNN, zone = 'Elwynn Forest', subzone = 'Northshire Valley', label = 'Northshire Valley, Elwynn Forest' }
    local bareSpot = { kind = 'spot', mapID = ELWYNN, zone = 'Elwynn Forest', x = 0.1, y = 0.1, radius = 40, label = 'Elwynn Forest (10.0, 10.0)' }
    local sections = Groups.Nearby({
        { id = 1, text = 'a', place = subzonePlace },
        { id = 2, text = 'b', place = stormwind },
        { id = 3, text = 'c', place = spotPlace },
        { id = 4, text = 'd', place = northshire },
        { id = 5, text = 'e', place = bareSpot },
        { id = 6, text = 'f', place = subzonePlace },
    }, ELWYNN)
    local names = {}
    for i, s in ipairs(sections) do names[i] = s.name .. ':' .. #s.tasks end
    -- The city keeps its own name, not its district; a spot without a
    -- subzone goes under the zone.
    assert(table.concat(names, ',') == 'Elwynn Forest:2,Goldshire:2,Northshire Valley:1,Stormwind City:1', table.concat(names, ','))
    assert(sections[1].tasks[1].id == 3 and sections[1].tasks[2].id == 5)
    assert(sections[2].tasks[1].id == 1 and sections[2].tasks[2].id == 6, 'order kept within a section')
end)

test('sections: collapsed state round-trips through one string', function()
    local text = Groups.SetCollapsed('', 'Wetlands', true)
    text = Groups.SetCollapsed(text, Groups.NONE, true)
    local set = Groups.ParseCollapsed(text)
    assert(set['Wetlands'] and set[Groups.NONE])
    text = Groups.SetCollapsed(text, 'Wetlands', nil) -- toggle
    assert(not Groups.ParseCollapsed(text)['Wetlands'])
    text = Groups.SetCollapsed(text, 'Wetlands', nil)
    assert(Groups.ParseCollapsed(text)['Wetlands'])
    -- Sections that no longer exist are forgotten.
    text = Groups.SetCollapsed(text, 'Duskwood', true, { Duskwood = true, Wetlands = true })
    set = Groups.ParseCollapsed(text)
    assert(set['Duskwood'] and set['Wetlands'] and not set[Groups.NONE], text)
    assert(next(Groups.ParseCollapsed(nil)) == nil)
end)

test('generated area data has no developer leftovers', function()
    for _, zone in ipairs(ns.AreaData.zones) do
        for _, sub in ipairs(zone.subzones) do
            local lower = sub[2]:lower()
            assert(not lower:find('not used', 1, true) and not lower:find('delete me', 1, true) and not lower:find('unused', 1, true), sub[2])
        end
    end
end)

test('quest tasks keep their quest, one per character, and move to the turn-in once', function()
    local store = newStore()
    local ok, task = store:Add('The Fargodeep Mine', { place = zonePlace, owner = 'A-R', quest = 62 })
    assert(ok and task.quest == 62 and not task.questTurnIn)
    assert(not store:Add('Bad', { quest = 1.5 }), 'whole quest IDs only')
    assert(not store:Add('Bad', { quest = -3 }))
    assert(store:QuestTask(62, 'A-R').id == task.id)
    assert(store:QuestTask(62, 'B-R') == nil, 'another character has their own')
    assert(store:QuestTask(63, 'A-R') == nil)
    local revision = store:Revision()
    assert(store:SetQuestTurnIn(task.id, spotPlace))
    local moved = store:Get(task.id)
    assert(moved.questTurnIn and moved.place.kind == 'spot' and store:Revision() == revision + 1)
    assert(store:SetQuestTurnIn(task.id, nil) and store:Revision() == revision + 1, 'already moved: no change')
    local _, plain = store:Add('Plain task')
    assert(not store:SetQuestTurnIn(plain.id, spotPlace), 'only quest tasks')
    -- Survives a save and reload; junk is dropped.
    local db = Store.Normalize({ version = 1, nextID = 9, tasks = {
        { id = 1, text = 'Q', quest = 62, questTurnIn = true },
        { id = 2, text = 'Junk', quest = 'x', questTurnIn = true },
    } })
    assert(db.tasks[1].quest == 62 and db.tasks[1].questTurnIn == true)
    assert(db.tasks[2].quest == nil and db.tasks[2].questTurnIn == nil)
end)

test('map pins: zones on a continent, subzones and spots on their zone', function()
    local CONTINENT = 13
    local tasks = {
        { id = 1, text = 'Zone task', place = zonePlace },
        { id = 2, text = 'Subzone task', place = subzonePlace },
        { id = 3, text = 'Another in Goldshire', place = subzonePlace },
        { id = 4, text = 'Spot task', place = spotPlace },
        { id = 5, text = 'Done', done = true, place = spotPlace },
        { id = 6, text = 'Someone else', owner = 'B-R', place = spotPlace },
        { id = 7, text = 'City task', place = { kind = 'zone', mapID = STORMWIND, zone = 'Stormwind City', label = 'Stormwind City' } },
        { id = 8, text = 'Unexplored', place = { kind = 'subzone', mapID = ELWYNN, zone = 'Elwynn Forest', subzone = 'Nowhere', label = 'Nowhere, Elwynn Forest' } },
        { id = 9, text = 'No place' },
        { id = 10, text = 'Find Agmond', quest = 62, questTurnIn = true,
          place = { kind = 'spot', mapID = ELWYNN, zone = 'Elwynn Forest', x = 0.6, y = 0.3, radius = 40, label = 'Turn in, Elwynn Forest (60.0, 30.0)' } },
    }
    local centers = { [ELWYNN] = { 0.5, 0.7 }, [STORMWIND] = { 0.4, 0.6 } }
    local continent = Pins.ForMap(tasks, 'A-R', CONTINENT, {
        childCenter = function(mapID) local c = centers[mapID]; if c then return c[1], c[2] end end,
        spotOn = function() return 0.5, 0.7 end,
    })
    assert(#continent == 2, 'one icon per zone: ' .. #continent)
    assert(continent[1].key == 'zone:' .. ELWYNN and #continent[1].ids == 6 and continent[1].label == 'Elwynn Forest')
    assert(continent[2].label == 'Stormwind City' and continent[2].ids[1] == 7)

    local zone = Pins.ForMap(tasks, 'A-R', ELWYNN, {
        childCenter = function(mapID) if mapID == STORMWIND then return 0.3, 0.2 end end,
        subzoneCenter = function(name) if name == 'Goldshire' then return 0.42, 0.66 end end,
        spotOn = function(place) return place.x, place.y end,
    })
    local kinds = {}
    for _, pin in ipairs(zone) do kinds[pin.kind] = pin end
    assert(#zone == 4, 'Goldshire, the spot, Stormwind and the turn-in: ' .. #zone)
    assert(kinds.quest and kinds.quest.key == 'quest:0.6000:0.3000' and kinds.quest.ids[1] == 10,
        "a quest's turn-in gets a badge, not a marker")
    assert(#kinds.subzone.ids == 2 and kinds.subzone.x == 0.42)
    assert(kinds.spot.ids[1] == 4 and #kinds.spot.ids == 1, 'done and other characters\' tasks have no icon')
    assert(kinds.zone.ids[1] == 7, 'a city inside the zone')
end)

test('minimap offsets turn with the player and back', function()
    local view = { mapID = ELWYNN, x = 0.5, y = 0.5, width = 1000, height = 1000, radius = 100 }
    local right, up = Pins.MinimapOffset(view, 0.55, 0.45)
    assert(math.abs(right - 50) < 1e-9 and math.abs(up - 50) < 1e-9, 'north-east is up and right')
    assert(Pins.OnMinimap(view, right, up))
    assert(not Pins.OnMinimap(view, 80, 80), 'outside the round minimap')
    -- Square minimaps (GetMinimapShape) keep their corners.
    assert(Pins.OnMinimap(view, 80, 80, 'SQUARE') and Pins.OnMinimap(view, -95, -95, 'SQUARE'), 'square corners')
    assert(not Pins.OnMinimap(view, 101, 0, 'SQUARE'), 'past a square edge')
    assert(not Pins.OnMinimap(view, 80, 80, 'UNKNOWN'), 'an unknown shape counts as round')
    -- Mixed shapes: CORNER-TOPLEFT has a round top-left, the rest square;
    -- TRICORNER-TOPLEFT a square bottom-right, the rest round.
    assert(not Pins.OnMinimap(view, -80, 80, 'CORNER-TOPLEFT') and Pins.OnMinimap(view, 80, -80, 'CORNER-TOPLEFT'))
    assert(Pins.OnMinimap(view, 80, -80, 'TRICORNER-TOPLEFT') and not Pins.OnMinimap(view, -80, 80, 'TRICORNER-TOPLEFT'))
    -- A minimap half as tall as it is wide.
    assert(Pins.OnMinimap(view, 0, 45, 'SQUARE', 0.5) and not Pins.OnMinimap(view, 0, 55, 'SQUARE', 0.5))
    -- Facing west, with a rotating minimap: west is up.
    view.facing = math.pi / 2
    right, up = Pins.MinimapOffset(view, 0.45, 0.5)
    assert(math.abs(right) < 1e-9 and math.abs(up - 50) < 1e-9, right .. ',' .. up)
    for _, facing in ipairs({ 0, 1, 2.5, 4 }) do
        view.facing = facing
        local x, y = Pins.MinimapPoint(view, Pins.MinimapOffset(view, 0.61, 0.43))
        assert(math.abs(x - 0.61) < 1e-9 and math.abs(y - 0.43) < 1e-9, 'round trip at ' .. facing)
    end
end)

test('changelog: only release versions count, compared as numbers', function()
    assert(Changelog.Parse('dev') == nil and Changelog.Parse('next-1f36bec') == nil)
    assert(Changelog.Parse('v0.4.0-beta1') == nil, 'betas are not releases')
    assert(Changelog.Compare(Changelog.Parse('v0.10.0'), Changelog.Parse('0.9.3')) == 1, '10 sorts after 9')
    assert(Changelog.Compare(Changelog.Parse('v1.0.0'), Changelog.Parse('1.0.0')) == 0)
end)

test('changelog: after an update, show every release since the one you had', function()
    local releases = {
        { version = 'v0.6.0' }, { version = 'v0.5.0' }, { version = 'v0.4.1' }, { version = 'v0.4.0' },
    }
    local function versions(list)
        local out = {}
        for i, release in ipairs(list) do out[i] = release.version end
        return table.concat(out, ' ')
    end
    -- Notes newer than the running version (a changelog ahead of the zip) stay hidden.
    assert(versions(Changelog.Since(releases, 'v0.4.0', 'v0.5.0')) == 'v0.5.0 v0.4.1')
    assert(versions(Changelog.Since(releases, nil, 'v0.5.0')) == 'v0.5.0', 'untracked: current only')
    assert(#Changelog.Since(releases, 'v0.5.0', 'dev') == 0)

    assert(Changelog.OnLogin(nil, 'v0.5.0', true) == 'record', 'a fresh install shows nothing')
    assert(Changelog.OnLogin(nil, 'v0.5.0', false) == 'show', 'an update from before tracking shows')
    assert(Changelog.OnLogin('v0.4.0', 'v0.5.0', false) == 'show')
    assert(Changelog.OnLogin('v0.5.0', 'v0.5.0', false) == nil)
    assert(Changelog.OnLogin('v0.6.0', 'v0.5.0', false) == 'record', 'a downgrade shows nothing')
    assert(Changelog.OnLogin('v0.4.0', 'dev', false) == nil, 'a copy from the repo shows nothing')
end)

test('changelog: Markdown becomes game text', function()
    local text = Changelog.Inline('**Waypoints:** see `/wl new` and [the guide](https://example.com).',
        function(inner) return '<' .. inner .. '>' end)
    assert(text == '<Waypoints:> see /wl new and the guide.', text)
    assert(Changelog.Inline('**a** b') == 'a b')
end)

test('changelog: the generated data matches the newest release on top', function()
    local newest = ns.CHANGELOG[1]
    assert(Changelog.Parse(newest.version), 'newest release has a version')
    for i = 2, #ns.CHANGELOG do
        assert(Changelog.Compare(Changelog.Parse(ns.CHANGELOG[i - 1].version), Changelog.Parse(ns.CHANGELOG[i].version)) > 0,
            'releases are newest first')
    end
    assert(#newest.sections > 0 and #newest.sections[1].items > 0)
end)

print(string.format('%d/%d passed', total - failed, total))
if failed > 0 then error(failed .. ' test(s) failed', 0) end
