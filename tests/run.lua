-- Unit tests for the plain-Lua domain (Core/). Run from the repository root:
--   lua tests/run.lua            (any Lua 5.1)
--   python tools/test.py         (no Lua installed: uses the lupa package)
local ns = {}
assert(loadfile('Wanderlist/Core/TaskStore.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/Match.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/Search.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/Groups.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Data/Areas.lua'))('Wanderlist', ns)
local Store, Match, Search, Groups = ns.TaskStore, ns.Match, ns.Search, ns.Groups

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

print(string.format('%d/%d passed', total - failed, total))
if failed > 0 then error(failed .. ' test(s) failed', 0) end
