-- Unit tests for the plain-Lua domain (Core/). Run from the repository root:
--   lua tests/run.lua            (any Lua 5.1)
--   python tools/test.py         (no Lua installed: uses the lupa package)
local ns = {}
assert(loadfile('Wanderlist/Core/Places.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/Items.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/Due.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/TaskStore.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/Farm.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/Services.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/Vendors.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/Match.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/Search.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/Groups.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/Views.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/Pins.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/Changelog.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Core/Share.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Data/Areas.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Data/Services.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Data/Farming.lua'))('Wanderlist', ns)
assert(loadfile('Wanderlist/Data/Changelog.lua'))('Wanderlist', ns)
local Places = ns.Places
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

test('a removed task can be put back as it was, in its old place', function()
    local store = newStore()
    local _, first = store:Add('First')
    local _, second = store:Add('Second')
    store:Add('Third')
    store:SetDone(second.id, true)
    local removed = store:Get(second.id)
    assert(store:Remove(second.id) and store:Restore(removed))
    local all = store:All()
    assert(#all == 3 and all[1].id == first.id and all[2].id == second.id and all[2].text == 'Second' and all[2].done)
    assert(not store:Restore(removed), 'only once')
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
    assert(not ok, 'a spot is its own waypoint')
    local _, nowhere = store:Add('Somewhere')
    assert(not store:SetWaypoint(nowhere.id, point), 'nor does a task with no location')
end)

test('locations: add, change and remove, each with its own waypoint', function()
    local store = newStore()
    local stormwind = { kind = 'zone', mapID = STORMWIND, zone = 'Stormwind City', label = 'Stormwind City' }
    local point = { mapID = STORMWIND, x = 0.5, y = 0.5, label = 'Bank' }
    local _, task = store:Add('Bank')
    assert(store:AddPlace(task.id, zonePlace), 'the first one')
    assert(store:AddPlace(task.id, stormwind))
    local ok, err = store:AddPlace(task.id, stormwind)
    assert(not ok and err == 'That task already has that location.')
    assert(not store:AddPlace(task.id, { kind = 'nope' }))

    assert(store:SetWaypoint(task.id, point, Places.Key(stormwind)))
    local saved = store:Get(task.id)
    assert(saved.waypoint == nil and saved.alsoAt[1].waypoint.label == 'Bank')
    saved.alsoAt[1].place.label = 'changed'
    assert(store:Get(task.id).alsoAt[1].place.label == 'Stormwind City', 'returned as a copy')

    assert(store:ReplacePlace(task.id, Places.Key(zonePlace), subzonePlace))
    saved = store:Get(task.id)
    assert(saved.place.subzone == 'Goldshire' and saved.alsoAt[1].waypoint, 'the other location is untouched')
    assert(not store:ReplacePlace(task.id, Places.Key(subzonePlace), stormwind), 'not the same place twice')
    assert(not store:ReplacePlace(task.id, Places.Key(zonePlace), spotPlace), 'gone')

    assert(store:RemovePlace(task.id, Places.Key(subzonePlace)))
    saved = store:Get(task.id)
    assert(saved.place.mapID == STORMWIND and saved.waypoint.label == 'Bank' and saved.alsoAt == nil, 'the next one takes over')
    assert(store:RemovePlace(task.id, Places.Key(stormwind)) and store:Get(task.id).place == nil)

    store:SetPlace(task.id, zonePlace)
    store:AddPlace(task.id, stormwind)
    assert(store:SetPlace(task.id, subzonePlace) and store:Get(task.id).alsoAt == nil, 'setting the location replaces them all')
end)

test('locations survive a save, and a broken one costs only itself', function()
    local stormwind = { kind = 'zone', mapID = STORMWIND, zone = 'Stormwind City', label = 'Stormwind City' }
    local db = Store.Normalize({ version = 1, nextID = 9, tasks = {
        { id = 1, text = 'Fine', place = zonePlace, alsoAt = { { place = stormwind }, { place = zonePlace }, { place = { kind = 'x' } } } },
        { id = 2, text = 'First is broken', place = { kind = 'x' }, alsoAt = { { place = stormwind } } },
        { id = 3, text = 'Junk', place = zonePlace, alsoAt = 'x' },
        { id = 4, text = 'Before several locations', place = zonePlace },
    } })
    assert(#Places.Of(db.tasks[1]) == 2 and db.tasks[1].alsoAt[1].place.mapID == STORMWIND)
    assert(db.tasks[2].place.mapID == STORMWIND and db.tasks[2].alsoAt == nil)
    assert(db.tasks[3].place and db.tasks[3].alsoAt == nil)
    assert(db.tasks[4].place.mapID == ELWYNN and db.tasks[4].alsoAt == nil)
    assert(#db.invalid == 2, 'both broken places are kept aside')
end)

test('a duplicate is open, separate, and keeps its quest only when asked', function()
    local store = newStore()
    local _, task = store:Add('Wolves', { place = zonePlace, owner = 'A-R', quest = 62 })
    store:AddPlace(task.id, spotPlace)
    store:SetDone(task.id, true)
    local ok, copy = store:Duplicate(task.id, true)
    assert(ok and copy.id ~= task.id and not copy.done and copy.completed == nil)
    assert(copy.quest == 62 and copy.owner == 'A-R' and copy.text == 'Wolves' and #Places.Of(copy) == 2)
    store:RemovePlace(copy.id, Places.Key(zonePlace))
    assert(#Places.Of(store:Get(task.id)) == 2, 'changing the copy leaves the original alone')
    local _, plain = store:Duplicate(task.id, false)
    assert(plain.quest == nil)
    assert(not store:Duplicate(999, true))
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
    local one, two, three = { id = 1 }, { id = 2 }, { id = 3 }
    local a, b = { a = true }, { b = true }
    assert(#Match.Arrivals({ one, two }, { [1] = a, [2] = a }, {}) == 2)
    local arrived = Match.Arrivals({ two, three }, { [2] = a, [3] = a }, { [1] = a, [2] = a })
    assert(#arrived == 1 and arrived[1] == 3)
    assert(#Match.Arrivals({}, {}, { [2] = a }) == 0)
    assert(#Match.Arrivals({ two }, { [2] = a }, {}) == 1, 'leaving and coming back counts as arriving again')
    assert(#Match.Arrivals({ two }, { [2] = b }, { [2] = a }) == 1, 'so does going straight to another location')
    assert(#Match.Arrivals({ two }, { [2] = b }, { [2] = a }, { [2] = b }) == 0, 'known from either earlier check')
end)

test('a task with several locations is here at any of them', function()
    local store = newStore()
    local stormwind = { kind = 'zone', mapID = STORMWIND, zone = 'Stormwind City', label = 'Stormwind City' }
    local _, task = store:Add('Bank', { place = subzonePlace })
    assert(store:AddPlace(task.id, stormwind))
    local inCity = here({ chain = { STORMWIND } })
    inCity.zoneMapID = STORMWIND
    local wild, goldshire = here(), here({ subzone = 'Goldshire' })
    assert(#Match.TasksHere(store:All(), wild, 'Me-Realm') == 0)
    assert(#Match.TasksHere(store:All(), goldshire, 'Me-Realm') == 1)
    assert(#Match.TasksHere(store:All(), inCity, 'Me-Realm') == 1)

    -- At one location in the zone with another elsewhere in it: here, not
    -- nearby, and walking back out of the first doesn't count as arriving.
    local _, present = Match.TasksHere(store:All(), goldshire, 'Me-Realm')
    local nearby, inZone = Match.TasksNearby(store:All(), goldshire, 'Me-Realm', present)
    assert(#nearby == 0)
    local _, away = Match.TasksHere(store:All(), wild, 'Me-Realm', present)
    local elsewhere, stillInZone = Match.TasksNearby(store:All(), wild, 'Me-Realm', away)
    assert(#elsewhere == 1, 'one row, though both locations are in the zone')
    assert(#Match.Arrivals(elsewhere, stillInZone, inZone, present) == 0)

    assert(store:AddPlace(task.id, spotPlace))
    assert(Match.NeedsPolling(store:All(), wild, 'Me-Realm'), 'a spot that is not the first location is polled')
end)

test('being at one spot does not widen another', function()
    local store = newStore()
    local far = { kind = 'spot', mapID = ELWYNN, zone = 'Elwynn Forest', x = 0.50, y = 0.65, radius = 40, label = 'Far' }
    local _, task = store:Add('Buy thread', { place = spotPlace })
    store:AddPlace(task.id, far)
    local _, present = Match.TasksHere(store:All(), here({ x = 0.42, y = 0.65 }), 'Me-Realm')
    assert(present[task.id][Places.Key(spotPlace)] and not present[task.id][Places.Key(far)])
    -- 45 yards from the far one: inside only the leaving distance.
    assert(#Match.TasksHere(store:All(), here({ x = 0.545, y = 0.65 }), 'Me-Realm', present) == 0)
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
    local _, present = Match.TasksHere(store:All(), at, 'Me-Realm')
    assert(present[zone.id])
    local ids = {}
    for _, task in ipairs(Match.TasksNearby(store:All(), at, 'Me-Realm', present)) do ids[#ids + 1] = task.id end
    assert(table.concat(ids, ',') == table.concat({ sub.id, spot.id, city.id }, ','), table.concat(ids, ','))

    -- In Goldshire, its task is here instead.
    at = here({ subzone = 'Goldshire' })
    _, present = Match.TasksHere(store:All(), at, 'Me-Realm')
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

local function found(tasks, query)
    local result = {}
    for index, hit in ipairs(Search.Tasks(tasks, query)) do result[index] = hit.task.text end
    return table.concat(result, ', ')
end

test('task search: every word, in any order, in the text, places or item', function()
    local store = newStore()
    store:Add('Hand in the crate', { place = subzonePlace })
    store:Add('Empty my bags', { place = ns.Services.Place('bank') })
    store:Add('Buy 20 Silk Cloth', { item = { id = 4306, name = 'Silk Cloth', count = 20 }, place = spotPlace })
    store:Add('No place at all')
    local tasks = store:All()
    assert(found(tasks, 'goldshire crate') == 'Hand in the crate')
    assert(found(tasks, 'elwynn') == 'Hand in the crate, Buy 20 Silk Cloth')
    assert(found(tasks, 'any bank') == 'Empty my bags')
    assert(found(tasks, 'cloth elwynn silk') == 'Buy 20 Silk Cloth')
    assert(found(tasks, '42.0') == '', 'a spot\'s coordinates are not its name')
    assert(found(tasks, 'crate bank') == '', 'one word is not enough')
    assert(found({ { text = 'Restock', item = { name = 'Silk Cloth' } } }, 'silk') == 'Restock')
end)

test('task search: a blank query is no search, not an empty result', function()
    for _, query in ipairs({ '', '   ', '|', "'!" }) do assert(Search.Tasks({}, query) == nil, query) end
    assert(#Search.Tasks({}, 'mail') == 0)
end)

test('task search: open tasks first, then the best match, then the list order', function()
    local tasks = {
        { text = 'Mail', done = true }, { text = 'Check the mailbox' }, { text = 'Blackmail Ada' },
        { text = 'Mail Ada a potion' }, { text = 'Mail the ore' }, { text = 'Mail' },
    }
    local result = found(tasks, 'mail')
    assert(result == 'Mail, Mail Ada a potion, Mail the ore, Check the mailbox, Blackmail Ada, Mail', result)
end)

test('task search: says which of a task\'s places matched', function()
    local store = newStore()
    local _, task = store:Add('Farm 20 Fadeleaf', { place = subzonePlace })
    store:AddPlace(task.id, { kind = 'zone', mapID = STORMWIND, zone = 'Stormwind City', label = 'Stormwind City' })
    assert(Search.Tasks(store:All(), 'stormwind')[1].place.mapID == STORMWIND)
    assert(Search.Tasks(store:All(), 'fadeleaf')[1].place.subzone == 'Goldshire', 'the first when none is named')
end)

test('task search: accents, curly quotes and pipes do not get in the way', function()
    local tasks = { { text = 'Meet Zoë at the CAFÉ' }, { text = 'Khadgar’s Whisker' }, { text = 'Tin|Copper' } }
    assert(found(tasks, 'cafe zoe') == 'Meet Zoë at the CAFÉ')
    assert(found(tasks, 'ZOË') == 'Meet Zoë at the CAFÉ')
    assert(found(tasks, "khadgar's") == 'Khadgar’s Whisker')
    assert(found(tasks, 'copper||tin') == 'Tin|Copper')
    assert(found(tasks, '%a+') == '', 'a query is text, not a pattern')
end)

test('task search: highlights cover the text as it was typed', function()
    local function marked(text, query)
        local result = {}
        for index, range in ipairs(Search.Ranges(text, query)) do result[index] = text:sub(range[1], range[2]) end
        return table.concat(result, '/')
    end
    assert(marked('Meet Zoë at the CAFÉ', 'cafe zoe') == 'Zoë/CAFÉ')
    assert(marked("Lion's Pride, lions", 'lions') == "Lion's/lions")
    assert(marked('Tin||Copper', 'copper') == 'Copper')
    assert(marked('Mailbox', 'mail ilbo') == 'Mailbo', 'overlapping words make one highlight')
    assert(marked('Buy bread', 'ironforge') == '')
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
    assert(Groups.KeyOfPlace({ kind = 'spot', label = 'Somewhere (1, 2)' }) == 'Somewhere (1, 2)')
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
    assert(Groups.KeyOfPlace(Groups.SectionPlace(byKey['Somewhere (10.0, 10.0)'])) == 'Somewhere (10.0, 10.0)')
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

test('sections: a task is under every zone it has a location in', function()
    local ironforge = { kind = 'zone', mapID = 1455, zone = 'Ironforge', label = 'Ironforge' }
    local task = { id = 1, place = subzonePlace, alsoAt = { { place = spotPlace }, { place = ironforge } } }
    local sections = Groups.Build({ task }, 'Ironforge')
    assert(#sections == 2 and sections[1].key == 'Ironforge' and sections[2].key == 'Elwynn Forest')
    assert(#sections[2].tasks == 1 and sections[2].open == 1, 'once per zone')
    local inside, others = Groups.Detail(task, { key = 'Elwynn Forest' })
    assert(inside == 'Goldshire, Goldshire (42.0, 65.0)' and table.concat(others, '; ') == 'Ironforge')
    inside, others = Groups.Detail(task, { key = 'Ironforge' })
    assert(inside == nil and table.concat(others, '; ') == 'Goldshire, Elwynn Forest; Goldshire (42.0, 65.0)')
    -- The popup's sections go by the location that's in this zone.
    local nearby = Groups.Nearby({ { id = 2, place = ironforge, alsoAt = { { place = subzonePlace } } } }, ELWYNN)
    assert(#nearby == 1 and nearby[1].name == 'Goldshire')
end)

test('map pins: one at each location, and a zone counts a task once', function()
    local function city(subzone)
        return { kind = 'subzone', mapID = STORMWIND, zone = 'Stormwind City', subzone = subzone, label = subzone }
    end
    local task = { id = 7, place = city('Trade District'), alsoAt = { { place = city('Old Town') }, { place = zonePlace } } }
    local pins = Pins.ForMap({ task }, nil, 13, { childCenter = function(mapID) return mapID / 10000, 0.5 end })
    assert(#pins == 2 and #pins[1].ids == 1 and pins[1].section == 'Stormwind City' and pins[2].section == 'Elwynn Forest')
    pins = Pins.ForMap({ task }, nil, STORMWIND, { subzoneCenter = function() return 0.5, 0.5 end })
    assert(#pins == 2 and pins[1].label == 'Trade District' and pins[2].label == 'Old Town')
end)

local stockade = { kind = 'instance', instanceID = 34, label = 'The Stockade' }

test('a dungeon place: saved, matched only inside, and its own section', function()
    local store = newStore()
    assert(not store:Add('x', { place = { kind = 'instance', label = 'Nowhere' } }), 'needs an instance ID')
    local ok, task = store:Add('Loot Hogger', { place = stockade })
    assert(ok and store:AddPlace(task.id, zonePlace))
    local saved = Store.Normalize(store.db).tasks[1]
    assert(saved.place.instanceID == 34 and saved.alsoAt[1].place.mapID == ELWYNN, 'survives a save')

    local inside = { instanceID = 34, zone = 'The Stockade', subzone = '', inChain = {} }
    assert(Match.IsAt(stockade, inside) and not Match.IsAt(zonePlace, inside))
    assert(not Match.IsAt(stockade, here()), 'standing outside is not inside')
    inside.instanceID = 36
    assert(not Match.IsAt(stockade, inside), 'nor is another dungeon')
    assert(#Match.TasksNearby({ saved }, inside, nil, {}) == 0)

    local section = Groups.Build({ saved }, 'The Stockade')[1]
    assert(section.name == 'The Stockade' and section.here)
    assert(Groups.SectionPlace(section).instanceID == 34, 'the + button adds to the dungeon')
    local inSection, others = Groups.Detail(saved, { key = 'The Stockade' })
    assert(inSection == nil and others[1] == 'Elwynn Forest')

    local pins = Pins.ForMap({ saved }, nil, 13, { childCenter = function() return 0.5, 0.5 end })
    assert(#pins == 1 and pins[1].key == 'zone:' .. ELWYNN, 'only the zone is on the map')
end)

test('search finds a dungeon by its other names, ahead of a subzone named the same', function()
    local list = Search.Prepare({
        { name = 'Razorfen Kraul', detail = 'The Barrens' },
        { name = 'Razorfen Kraul', detail = 'Dungeon', instance = true },
        { name = 'The Stockade', detail = 'Dungeon', instance = true, aliases = { 'Stormwind Stockades' } },
    })
    assert(Search.Find(list, 'razorfen')[1].instance)
    assert(names(Search.Find(list, 'stockades')) == 'The Stockade')
end)

test('generated area data has the dungeons and raids in WoW Forever', function()
    local byID, names = {}, {}
    for _, instance in ipairs(ns.AreaData.instances) do
        assert(not byID[instance.instanceID] and not names[instance.name], instance.name .. ' is listed twice')
        byID[instance.instanceID], names[instance.name] = instance, true
    end
    assert(byID[34].name == 'The Stockade' and byID[34].kind == 'dungeon')
    assert(byID[409].name == 'Molten Core' and byID[409].kind == 'raid')
    assert(byID[2999].name == 'Ruins of Lordaeron', 'new in Forever')
    assert(not byID[2784], 'Season of Discovery leftovers stay out')
end)

test('any bank: at each bank your faction can use, and nowhere else', function()
    local store = newStore()
    local bank = ns.Services.Place('bank')
    local ok, task = store:Add('Deposit herbs', { place = bank })
    assert(ok and Store.Normalize(store.db).tasks[1].place.service == 'bank', 'survives a save')
    assert(not store:SetWaypoint(task.id, { mapID = 1453, x = 0.5, y = 0.5, label = 'x' }), 'the nearest bank is its waypoint')

    local function at(mapID, x, y, faction)
        return {
            faction = faction, zoneMapID = mapID, inChain = { [mapID] = true },
            positionOn = function() return x, y end, yardsBetween = here().yardsBetween,
        }
    end
    assert(Match.IsAt(bank, at(1453, 0.64, 0.80, 'Alliance')), 'at the banker')
    assert(not Match.IsAt(bank, at(1453, 0.3, 0.3, 'Alliance')), 'elsewhere in the city')
    assert(not Match.IsAt(bank, at(1453, 0.64, 0.80, 'Horde')), "the other faction's bank")
    assert(not Match.IsAt(bank, at(1453, 0.64, 0.80, nil)), 'faction not known yet')
    assert(Match.IsAt(bank, at(1434, 0.265, 0.765, 'Horde')) and Match.IsAt(bank, at(1434, 0.265, 0.765, 'Alliance')))

    local tasks = store:All()
    assert(Match.NeedsPolling(tasks, at(1453, 0, 0, 'Alliance')) and not Match.NeedsPolling(tasks, at(1453, 0, 0, 'Horde')))
    assert(#Match.TasksNearby(tasks, at(1453, 0.3, 0.3, 'Alliance'), nil, {}) == 1, 'nearby anywhere in the city')
    assert(#Match.TasksNearby(tasks, at(ELWYNN, 0.3, 0.3, 'Alliance'), nil, {}) == 0, 'not in the zone around it')
    assert(Groups.Nearby(tasks, 1453, 'Alliance')[1].name == 'Trade District')

    local function pins(mapID, faction)
        return Pins.ForMap(tasks, nil, mapID, { faction = faction, childCenter = function() return 0.5, 0.5 end })
    end
    assert(#pins(1453, 'Alliance') == 1 and #pins(1453, 'Horde') == 0 and #pins(13, 'Alliance') == 0)
end)

test('sections: any bank is listed once, under Anywhere, after the zone you are in', function()
    local bank = ns.Services.Place('bank')
    local tasks = {
        { id = 1, place = { kind = 'zone', mapID = 1, zone = 'Ashenvale' } },
        { id = 2, place = bank },
        { id = 3, place = zonePlace, alsoAt = { { place = bank } } },
        { id = 4 },
    }
    local list = {}
    for _, section in ipairs(Groups.Build(tasks, 'Elwynn Forest')) do list[#list + 1] = section.name .. #section.tasks end
    assert(table.concat(list, ', ') == 'Elwynn Forest1, Anywhere2, Ashenvale1, No location1', table.concat(list, ', '))
    assert(Groups.Detail(tasks[2], { key = Groups.ANYWHERE }) == 'Any bank')
    local inside, others = Groups.Detail(tasks[3], { key = 'Elwynn Forest' })
    assert(inside == nil and #others == 1 and others[1] == 'Any bank')
    inside, others = Groups.Detail(tasks[3], { key = Groups.ANYWHERE })
    assert(inside == 'Any bank' and #others == 1 and others[1] == 'Elwynn Forest')
end)

test('every bank, auction house and reagent vendor is in a zone the search knows, at a point on its map', function()
    local zones = {}
    for _, zone in ipairs(ns.AreaData.zones) do zones[zone.mapID] = zone.name end
    for _, service in ipairs({ 'bank', 'auction', 'reagents' }) do
        for _, spot in ipairs(ns.ServiceData[service].spots) do
            assert(zones[spot.mapID], spot.name .. ' is on an unknown map')
            assert(spot.x > 0 and spot.x < 1 and spot.y > 0 and spot.y < 1, spot.name)
            assert(spot.faction == nil or spot.faction == 'Alliance' or spot.faction == 'Horde', spot.name)
        end
    end
end)

local function vendor(name, items, options)
    options = options or {}
    local sold = {}
    for _, id in ipairs(items) do sold[id] = true end
    return {
        name = name, mapID = options.mapID or STORMWIND, x = 0.5, y = 0.5, subzone = 'Trade District',
        faction = options.faction, classReagents = options.reagents, items = sold,
    }
end

test('vendors: remembers who sells what, and drops saved entries that make no sense', function()
    local Book = ns.VendorBook
    local db = Book.Normalize(nil)
    assert(Book.Learn(db, vendor('Ada', { 3371 }, { reagents = true })), 'a new vendor is news')
    assert(not Book.Learn(db, vendor('Ada', { 3371 })), 'the same again is not')
    assert(Book.Learn(db, vendor('Ada', { 2880 })), 'something new it sells is')
    assert(not Book.Learn(db, vendor('Ben', {})) and not Book.Learn(db, vendor(nil, { 1 })), 'nothing for sale, or no name')
    db.vendors.broken = { name = 'Cid', items = { [1] = true } }
    db = assert(Book.Normalize(db))
    assert(db.vendors.broken == nil)
    local spots = Book.Spots(db, { item = 3371 })
    assert(#spots == 1 and spots[1].label == 'Ada', 'still sells what it sold before')
    assert(#Book.Spots(db, {}) == 1 and #Book.Spots(db, { item = 99 }) == 0)
    assert(Book.Normalize({ version = 99 }) == nil, 'a newer version is left alone')
end)

test('any vendor that sells it: follows the task\'s item, wherever one is known', function()
    local Book, Services = ns.VendorBook, ns.Services
    local db, usual = Book.Normalize(nil), Services.Learned
    Services.Learned = function(place) return Book.Spots(db, place) end
    Book.Learn(db, vendor('Ada', { 3371 }, { reagents = true, faction = 'Alliance' }))
    Book.Learn(db, vendor('Ben', { 3371 }))
    local place = Services.Place('vendor', 3371)
    assert(#Services.Spots(place, 'Alliance') == 2 and #Services.Spots(place, 'Horde') == 1)
    local reagents = Services.Place('reagents')
    local builtIn = #Services.Spots(reagents, 'Alliance')
    assert(builtIn > 1 and Services.InZone(reagents, STORMWIND, 'Alliance').label == 'Ada, Trade District')
    Book.Learn(db, vendor('Owen Vaughn', { 17020 }, { reagents = true, faction = 'Alliance' }))
    assert(#Services.Spots(reagents, 'Alliance') == builtIn, 'a built-in vendor you open is not listed twice')
    for _, spot in ipairs(Services.AllInZone(reagents, STORMWIND, 'Alliance')) do
        assert(spot.label ~= 'Owen Vaughn, Trade District' or spot.x == 0.5, 'where you found it wins')
    end

    local store = newStore()
    local vial = { id = 3371, name = 'Empty Vial', count = 10 }
    local _, task = store:Add('Buy 10 Empty Vial', { place = place, item = vial })
    assert(#Pins.ForMap(store:All(), nil, STORMWIND, { faction = 'Alliance' }) == 2, 'a marker at each')
    assert(Store.Normalize(store.db).tasks[1].place.item == 3371, 'survives a save')
    local text = assert(ns.Share.Encode(store:All()))
    assert(ns.Share.Decode(text)[1].locations[1].place.item == 3371, 'and an export')

    store:SetText(task.id, 'Buy 5 Fishing Bait', { id = 6530, name = 'Fishing Bait', count = 5 })
    assert(store:Get(task.id).place.item == 6530, 'a different item, a different vendor')
    store:AddPlace(task.id, zonePlace)
    store:SetText(task.id, 'Buy lunch')
    assert(store:Get(task.id).place.kind == 'zone' and store:Get(task.id).alsoAt == nil, 'no item, no vendor')
    Services.Learned = usual
end)

test('views: kinds of task, what you can do here, and resets', function()
    local Views = ns.Views
    local cloth = { id = 2589, name = 'Linen Cloth', count = 20 }
    local tasks = {
        { id = 1, text = 'Buy 20 Linen Cloth', item = cloth, place = ns.Services.Place('auction') },
        { id = 2, text = 'Gather 20 Linen Cloth', item = cloth, place = zonePlace },
        { id = 3, text = 'Gather Rot Blossoms', quest = 156, place = subzonePlace },
        { id = 4, text = 'buy a fishing pole', repeats = 'daily', done = true },
        { id = 5, text = 'Collect mail', repeats = 'weekly', place = subzonePlace, alsoAt = { { place = ns.Services.Place('bank') } } },
    }
    local function ids(list)
        local result = {}
        for index, task in ipairs(list) do result[index] = task.id end
        return table.concat(result, ',')
    end
    assert(ids(Views.OfKind(tasks, 'shopping')) == '1,4' and ids(Views.OfKind(tasks, 'farming')) == '2')
    assert(ids(Views.OfKind(tasks, 'quests')) == '3' and ids(Views.OfKind(tasks, 'repeating')) == '4,5')
    assert(#Views.OfKind(tasks, 'all') == 5 and Views.Open(tasks) == 4)

    local city = { zone = 'Stormwind City', zoneMapID = STORMWIND, faction = 'Alliance', ids = {} }
    local now, rest = Views.Here(tasks, city)
    assert(ids(now.tasks) == '1,5' and ids(rest) == '2,3,4', 'its auction house and bank count: ' .. ids(now.tasks))
    local inside, others = Groups.Detail(tasks[5], now)
    assert(inside == 'Any bank' and others[1] == 'Goldshire, Elwynn Forest')
    assert(Groups.Detail(tasks[1], now) == 'Any auction house')
    now = Views.Here(tasks, { zone = 'Elwynn Forest', zoneMapID = ELWYNN, faction = 'Alliance', ids = {} })
    assert(ids(now.tasks) == '2,3,5' and Groups.Detail(tasks[3], now) == 'Goldshire' and Groups.Detail(tasks[2], now) == nil)

    local shops = Groups.Build(Views.OfKind(tasks, 'shopping'), '', true)
    assert(shops[1].name == 'Any auction house' and shops[1].any and shops[2].key == Groups.NONE)
    assert(Groups.Detail(tasks[1], shops[1]) == nil, 'the header says it')
    assert(Groups.SectionPlace(shops[1]).service == 'auction')

    local resets = Views.Resets(Views.OfKind(tasks, 'repeating'))
    assert(resets[1].repeats == 'daily' and resets[1].open == 0 and resets[2].name == 'Every week')
    inside, others = Groups.Detail(tasks[5], resets[2])
    assert(inside == 'Goldshire, Elwynn Forest' and #others == 1)
    assert(ids(Views.Place(tasks, 'Elwynn Forest').tasks) == '2,3,5' and Views.Place(tasks, 'Durotar') == nil)
end)

test('views: All can leave farming goals out, and the kinds inside a section', function()
    local Views = ns.Views
    local tasks = {
        { id = 1, text = 'Gather Peacebloom', place = zonePlace, repeats = 'daily' },
        { id = 2, text = 'Buy bread', repeats = 'daily' },
        { id = 3, text = 'Gather Rot Blossoms', quest = 156 },
        { id = 4, text = 'Call mom' },
        { id = 5, text = 'Buy milk', done = true },
    }
    local listed, hidden = Views.Listed(tasks, 'all', true)
    assert(#listed == 4 and #hidden == 1 and hidden[1].id == 1, 'a quest that says Gather stays')
    listed, hidden = Views.Listed(tasks, 'all', false)
    assert(#listed == 5 and #hidden == 0)
    listed, hidden = Views.Listed(tasks, 'repeating', true)
    assert(#listed == 2 and #hidden == 0, 'only All leaves them out')

    local kinds = {}
    for index, each in ipairs(Views.KindsIn(tasks)) do kinds[index] = Views.CountText(each.kind, each.count) end
    assert(table.concat(kinds, ', ') == '1 shopping task, 1 farming goal, 1 quest, 2 repeating tasks', table.concat(kinds, ', '))
    assert(#Views.KindsIn({ tasks[4], tasks[5] }) == 0, 'nothing for a plain task or a done one')
end)

test('farm: a goal is offered a zone its item was looted in, the one here first', function()
    local Farm = ns.Farm
    local marsh = { kind = 'zone', mapID = 1445, zone = 'Dustwallow Marsh', label = 'Dustwallow Marsh' }
    local hills = { kind = 'zone', mapID = 1417, zone = 'Arathi Highlands', label = 'Arathi Highlands' }
    local db = Farm.Normalize(nil)
    local task = { id = 1, text = 'Farm 5 Fadeleaf', place = subzonePlace }
    local function offer(here)
        local place = Farm.Offer(db, 3818, task, here)
        return place and place.zone
    end
    assert(offer('') == nil, 'nothing looted yet')
    Farm.Learn(db, 3818, 'Fadeleaf', zonePlace)
    assert(offer(zonePlace.zone) == nil, 'a spot in the zone covers it')
    Farm.Learn(db, 3818, 'Fadeleaf', marsh)
    Farm.Learn(db, 3818, 'Fadeleaf', hills)
    Farm.Learn(db, 3818, 'Fadeleaf', hills)
    assert(offer('') == 'Arathi Highlands' and offer('Dustwallow Marsh') == 'Dustwallow Marsh')
    task.alsoAt = { { place = marsh }, { place = hills } }
    assert(offer('Dustwallow Marsh') == nil, 'it has them all')
end)

test('views: farming goals once each, the ones here first, then the nearest to finished', function()
    local Views = ns.Views
    local marsh = { kind = 'zone', mapID = 1445, zone = 'Dustwallow Marsh', label = 'Dustwallow Marsh' }
    local hills = { kind = 'zone', mapID = 1417, zone = 'Arathi Highlands', label = 'Arathi Highlands' }
    local tasks = {
        { id = 1, text = 'Farm A', place = marsh },
        { id = 2, text = 'Farm B', place = marsh, alsoAt = { { place = hills }, { place = zonePlace } } },
        { id = 3, text = 'Farm C', place = marsh },
        { id = 4, text = 'Farm D' },
        { id = 5, text = 'Farm E', due = '2026-01-01' },
    }
    local far = { 0.2, 0, 0.9 }
    local here = { zone = 'Elwynn Forest', zoneMapID = ELWYNN, faction = 'Alliance', ids = {} }
    local section = Views.Goals(tasks, here, function(task) return far[task.id] end)[1]
    local ids = {}
    for index, task in ipairs(section.tasks) do ids[index] = task.id end
    assert(table.concat(ids, ',') == '2,5,3,1,4', table.concat(ids, ','))
    local places = section.goals[2]
    assert(#places == 3 and places[1].place == zonePlace and places[1].here and places[2].place == marsh and not places[2].here)
    assert(#section.goals[4] == 0 and section.open == 5)
    assert(#Views.Goals({}, here, function() end) == 0)
end)

local function sharedTasks()
    return {
        { text = 'Sell herbs', place = zonePlace, waypoint = { mapID = ELWYNN, x = 0.25, y = 0.5, label = 'The mill' },
            alsoAt = { { place = subzonePlace }, { place = spotPlace } }, quest = 12, owner = 'Me-Realm', done = true },
        { text = 'Köpa fisk', place = { kind = 'instance', instanceID = 34, label = 'The Stockade' }, alsoAt = { { place = ns.Services.Place('bank') } } },
        { text = 'No place\t|Hlink|h' },
    }
end

test('share: tasks survive the trip as text, without what is personal', function()
    local tasks, unreadable = ns.Share.Decode('Here you go:  ' .. assert(ns.Share.Encode(sharedTasks())) .. ' enjoy!')
    assert(tasks and #tasks == 3 and unreadable == 0, tostring(unreadable))
    local store = newStore()
    assert(store:AddMany(tasks, 'You-Realm'))
    local first, second, third = store:Get(1), store:Get(2), store:Get(3)
    assert(first.text == 'Sell herbs' and first.owner == 'You-Realm' and not first.done and first.quest == nil)
    assert(first.waypoint.label == 'The mill' and first.waypoint.x == 0.25)
    for index, place in ipairs({ zonePlace, subzonePlace, spotPlace }) do
        local got = Places.Of(first)[index].place
        assert(Places.Key(got) == Places.Key(place) and got.label == place.label and got.zone == place.zone)
    end
    assert(second.text == 'Köpa fisk' and second.place.instanceID == 34 and second.alsoAt[1].place.service == 'bank')
    assert(third.text == 'No place /Hlink/h' and third.place == nil, 'no game text codes')
    assert(store.revision == 1 and store.db.nextID == 4)
    assert(#Store.Normalize(store.db).tasks == 3 and not Store.Normalize(store.db).invalid)
end)

test('share: text of every length encodes, and line breaks are ignored', function()
    for length = 1, 12 do
        local name = ('x'):rep(length)
        local text = ns.Share.Encode({ { text = name } })
        assert(ns.Share.Decode((text:gsub('(....)', '%1\n')))[1].text == name)
    end
end)

test('share: damaged, foreign and newer text is refused with the reason', function()
    local text = ns.Share.Encode(sharedTasks())
    local function why(input) local tasks, err = ns.Share.Decode(input); assert(tasks == nil); return err end
    assert(why('hello'):find("isn't a Wanderlist code"))
    assert(why(text:sub(1, -20)):find('missing or changed'))
    assert(why((text:gsub('^WL1:(.)', function(c) return 'WL1:' .. (c == 'A' and 'B' or 'A') end))):find('missing or changed'))
    assert(why((text:gsub('^WL1', 'WL2'))):find('newer version'))
    assert(why(('x'):rep(ns.Share.MAX_LENGTH + 1)):find('too long'))
end)

test('share: a crafted task is left out, the rest are kept', function()
    local bad = {
        { kind = 'spot', mapID = 1, x = 0 / 0, y = 0.5, radius = 40, label = 'x' },
        { kind = 'spot', mapID = 1, x = 7, y = 0.5, radius = 40, label = 'x' },
        { kind = 'spot', mapID = 1, x = 0.5, y = 0.5, radius = 1e9, label = 'x' },
        { kind = 'zone', mapID = -4, zone = 'x', label = 'x' },
        { kind = 'zone', mapID = 4, label = ('x'):rep(500) },
        { kind = 'any', service = 'nothing', label = 'x' },
    }
    local tasks = { { text = 'good' }, { text = ('x'):rep(Store.MAX_TEXT + 1) } }
    for _, place in ipairs(bad) do tasks[#tasks + 1] = { text = 'bad', place = place } end
    local read, unreadable = ns.Share.Decode(ns.Share.Encode(tasks))
    assert(#read == 1 and read[1].text == 'good' and unreadable == #bad + 1, tostring(unreadable))
    local many = {}
    for index = 1, ns.Share.MAX_TASKS + 1 do many[index] = { text = 'x' } end
    assert(ns.Share.Encode(many) == nil)
end)

test('share: tasks already open on the list are not added twice', function()
    local store = newStore()
    local tasks = ns.Share.Decode(ns.Share.Encode(sharedTasks()))
    store:AddMany({ tasks[1], tasks[2] })
    store:SetDone(2, true)
    local new, already = ns.Share.New(tasks, store:All())
    assert(#new == 2 and already == 1 and new[1].text == 'Köpa fisk', 'a finished one can be added again')
end)

test('add many: all or nothing', function()
    local store = newStore()
    assert(not store:AddMany({ { text = 'ok', locations = {} }, { text = ' ', locations = {} } }))
    assert(#store:All() == 0 and store.revision == 0)
end)

local SILK = { id = 4306, name = 'Silk Cloth', count = 20 }

test('shopping: the text says how many, and whether it is still about the item', function()
    local function count(text) local item = ns.Items.FromText(SILK, text); return item and item.count end
    for text, expected in pairs({
        ['Buy 20 Silk Cloth'] = 20, ['buy 5x silk cloth for bandages'] = 5, ['Silk Cloth x12'] = 12,
        ['Silk Cloth'] = 1, ['Buy 0 Silk Cloth'] = 1, ['Buy 99999999 Silk Cloth'] = ns.Items.MAX_COUNT,
        ['Silk Cloth before 9'] = 1,
    }) do assert(count(text) == expected, text .. ' = ' .. tostring(count(text))) end
    assert(count('Buy 20 Wool Cloth') == nil)

    local item = ns.Items.FromLink('|cffffffff|Hitem:4306::::::::20:::::|h[Silk Cloth]|h|r')
    assert(item.id == 4306 and item.name == 'Silk Cloth')
    assert(ns.Items.FromLink('|cffffffff|Hspell:1:0|h[Silk Cloth]|h|r') == nil and ns.Items.FromLink(nil) == nil)
end)

test('shopping: the item survives saving, copying, sharing and edits that keep its name', function()
    local store = newStore()
    local ok, task = store:Add('Buy 20 Silk Cloth', { item = SILK })
    assert(ok and store:Get(task.id).item.count == 20)
    assert(select(2, store:Duplicate(task.id)).item.id == 4306)
    store:SetText(task.id, 'Buy 40 Silk Cloth')
    assert(store:Get(task.id).item.count == 40)
    assert(Store.Normalize(store.db).tasks[1].item.count == 40)
    assert(ns.Share.Decode(ns.Share.Encode({ store:Get(task.id) }))[1].item.count == 40)
    store:SetText(task.id, 'Buy 40 Wool Cloth')
    assert(store:Get(task.id).item == nil)

    assert(not store:Add('x', { item = { id = -1, name = 'x', count = 1 } }))
    local db = Store.Normalize({ version = 1, tasks = { { id = 1, text = 'x', item = { id = 1, count = 0.5, name = 'x' } } } })
    assert(db.tasks[1].item == nil and db.invalid[1].reason == 'item', 'a broken item goes, the task stays')
    local read, unreadable = ns.Share.Decode(ns.Share.Encode({ { text = 'a' }, { text = 'b', item = { id = 1, count = 1e8, name = 'x' } } }))
    assert(#read == 1 and unreadable == 1)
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
    assert(store:QuestTasks(62, 'A-R')[1].id == task.id)
    assert(#store:QuestTasks(62, 'B-R') == 0, 'another character has their own')
    assert(#store:QuestTasks(63, 'A-R') == 0)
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

test('due dates: calendar math holds over months, leap years and every weekday', function()
    local Due = ns.Due
    assert(Due.Add('2026-12-30', 3) == '2027-01-02' and Due.Add('2028-02-28', 1) == '2028-02-29')
    assert(Due.Add('2027-02-28', 1) == '2027-03-01' and Due.Add('2027-01-01', -1) == '2026-12-31')
    local day = '2026-01-01'
    for offset = 0, 1500 do
        local date = Due.Add(day, offset)
        assert(Due.Valid(date), date)
        local y, m, d = date:match('(%d+)-(%d+)-(%d+)')
        assert(os.date('%A', os.time({ year = y, month = m, day = d, hour = 12 })) == Due.Weekday(date), date)
    end
    for _, bad in ipairs({ '2027-02-29', '2027-13-01', '2027-00-10', '2027-04-31', '27-01-01', '', 5 }) do
        assert(not Due.Valid(bad), tostring(bad))
    end
end)

test('due dates: the text says how near the day is', function()
    local function text(date) return ns.Due.Text(date, '2026-12-30') end
    assert(text('2026-12-30') == 'Due today' and text('2026-12-31') == 'Due tomorrow')
    assert(text('2027-01-05') == 'Due Tuesday' and text('2027-01-06') == 'Due Jan 6, 2027')
    assert(text('2026-12-29') == 'Was due yesterday' and text('2026-12-01') == 'Was due Dec 1')
end)

test('due dates: a repeating task comes back only after its own reset, and is never cleared', function()
    local now = 1000
    local store = Store.New(Store.Normalize(nil), function() return now end)
    local ids = {}
    for index, repeats in ipairs({ 'daily', 'weekly', false }) do
        local _, task = store:Add('Task ' .. index)
        ids[index] = task.id
        assert(store:SetWhen(task.id, nil, repeats or nil))
        store:SetDone(task.id, true)
    end
    local _, count = store:ReopenRepeating({ daily = 900, weekly = 500 })
    assert(count == 0, 'ticked since the reset')
    _, count = store:ReopenRepeating({ daily = 1001, weekly = 500 })
    assert(count == 1 and not store:Get(ids[1]).done and store:Get(ids[2]).done and store:Get(ids[3]).done)
    _, count = store:ClearCompleted(nil)
    assert(count == 1 and store:Get(ids[2]) and not store:Get(ids[3]), 'a repeating task is coming back')
    _, count = store:ReopenRepeating({})
    assert(count == 0, 'an unknown reset changes nothing')
end)

test('due dates: a task has a date or a repeat, checked on every way in', function()
    local store = newStore()
    local _, task = store:Add('Quest', { quest = 5 })
    assert(not store:SetWhen(task.id, nil, 'daily'), 'a quest follows its quest')
    assert(store:SetWhen(task.id, '2027-01-02'))
    assert(not store:SetWhen(task.id, '2027-01-02', 'daily') and not store:SetWhen(task.id, 'soon'))
    assert(Store.Normalize(store.db).tasks[1].due == '2027-01-02')
    local damaged = Store.Normalize({ version = 1, tasks = { { id = 1, text = 'x', due = 'soon' }, { id = 2, text = 'y', repeats = 'hourly' } } })
    assert(damaged.tasks[1].due == nil and damaged.tasks[2].repeats == nil and #damaged.invalid == 2)
    local _, chore = store:Add('Chore')
    store:SetWhen(chore.id, nil, 'weekly')
    local tasks = ns.Share.Decode(ns.Share.Encode(store:All()))
    assert(tasks[1].due == '2027-01-02' and tasks[2].repeats == 'weekly')
    assert(store:AddMany(tasks) and not store:AddMany({ { text = 'x', due = 'soon', locations = {} } }))
end)

local function zoneOf(mapID, name) return { kind = 'zone', mapID = mapID, zone = name, label = name } end

test('farming: loot is remembered by place, and names the subzone most of it came from', function()
    local Farm = ns.Farm
    local db = Farm.Normalize(nil)
    for _ = 1, 2 do assert(Farm.Learn(db, 2770, 'Copper Ore', zoneOf(1411, 'Durotar'), 'Razor Hill')) end
    assert(Farm.Learned(db, 2770)[1].subzone == nil, 'too little loot to name a subzone')
    Farm.Learn(db, 2770, 'Copper Ore', zoneOf(1411, 'Durotar'), '')
    local spot = Farm.Learned(db, 2770)[1]
    assert(spot.times == 3 and spot.subzone == 'Razor Hill')
    for _ = 1, 3 do Farm.Learn(db, 2770, 'Copper Ore', zoneOf(1411, 'Durotar'), 'Sen\'jin Village') end
    assert(Farm.Learned(db, 2770)[1].subzone == nil, 'no subzone has most of it')
    assert(Farm.Learn(db, 2770, 'Copper Ore', { kind = 'instance', instanceID = 36, label = 'The Deadmines' }))
    assert(not Farm.Learn(db, 2770, 'Copper Ore', spotPlace), 'only whole zones, dungeons and raids')
    assert(#Farm.Learned(db, 2770) == 2 and #Farm.Learned(db, 1) == 0)
end)

test('farming: damaged loot data is dropped, and an unknown version is refused', function()
    local Farm = ns.Farm
    local db = Farm.Normalize(nil)
    Farm.Learn(db, 2770, 'Copper Ore', zoneOf(1411, 'Durotar'), 'Razor Hill')
    db.items[2771] = { name = 'Tin Ore', places = { { place = { kind = 'zone' }, times = 2 }, 'x' } }
    db.items.junk = 5
    local clean = Farm.Normalize(db)
    assert(clean.items[2771] == nil and clean.items.junk == nil)
    assert(clean.items[2770].places[1].subzones['Razor Hill'] == 1)
    assert(Farm.Normalize({ version = 2, items = {} }) == nil)
end)

test('farming: where you often loot it, then mapped nodes, then one-off loot, then the built-in list, each once', function()
    local spots = ns.Farm.Suggest(
        { { place = zoneOf(1, 'A'), times = 2 }, { place = zoneOf(2, 'B'), times = 9 } },
        { { place = zoneOf(2, 'B'), nodes = 50 }, { place = zoneOf(3, 'C'), nodes = 5 }, { place = zoneOf(4, 'D'), nodes = 40 } },
        { { place = zoneOf(3, 'C') }, { place = zoneOf(5, 'E') }, { place = zoneOf(6, 'F') } }, 5)
    local order = {}
    for index, spot in ipairs(spots) do order[index] = spot.place.label end
    assert(table.concat(order) == 'BDCAE', table.concat(order))
    assert(spots[1].times == 9 and spots[1].nodes == nil)
end)

test('farming: a typed goal names its item only after a gathering word and a count', function()
    local items = { { id = 1, name = 'Iron' }, { id = 2, name = 'Iron Ore' }, { id = 3, name = "Khadgar's Whisker" } }
    local function goal(text) return ns.Farm.Goal(text, items) end
    local item = goal('Gather 40 iron ore for Bob')
    assert(item.id == 2 and item.count == 40, 'the longest name wins')
    assert(goal("farm 5x Khadgar's Whisker").id == 3)
    assert(goal('Mine 99999 Iron Ore').count == ns.Items.MAX_COUNT)
    items[#items + 1] = { id = 4, name = 'Copper Ore' }
    for _, text in ipairs({ 'Gather 40 copper', 'gather 40 Copper.', 'Farm 40 copper in Durotar', 'Mine 40 copper ores' }) do
        local found = goal(text)
        assert(found and found.id == 4 and found.count == 40, text)
    end
    for _, text in ipairs({ 'Gather 20 copper bars', 'Gather 20 coppers', 'Gather 20 copper rods', 'Sell 20 Iron Ore', 'Gather Iron Ore', 'Gather 20 Ironwood', 'Gather 0 Iron Ore', 'Iron Ore' }) do
        assert(goal(text) == nil, text)
    end
end)

test('farming: every built-in zone is a real one, for an item listed once', function()
    local zones, seen = {}, {}
    for _, zone in ipairs(ns.AreaData.zones) do zones[zone.name] = true end
    for name in pairs(ns.FarmingData.factions) do assert(zones[name], name) end
    for _, item in ipairs(ns.FarmingData.items) do
        assert(not seen[item.id], item.name)
        seen[item.id] = true
        assert(#item.nodes > 0, item.name)
        for _, name in ipairs(item.zones) do assert(zones[name], item.name .. ': ' .. name) end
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
