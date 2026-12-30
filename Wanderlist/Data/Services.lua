-- Services found in many places, for "Any bank" tasks (Core/Services.lua).
-- Kept by hand: the game can't list where bankers stand.
--   spots[i] = { mapID, x, y (0..1), name, faction = 'Alliance' | 'Horde' | nil for both }
local _, ns = ...
ns = ns or {}
ns.ServiceData = {
    bank = {
        label = 'Any bank', spotLabel = 'Bank',
        aliases = { 'Bank', 'Banker' },
        spots = {
            { mapID = 1453, x = 0.64, y = 0.81, name = 'Trade District', faction = 'Alliance' },
            { mapID = 1455, x = 0.36, y = 0.60, name = 'The Commons', faction = 'Alliance' },
            { mapID = 1457, x = 0.40, y = 0.42, name = 'Tradesmen\'s Terrace', faction = 'Alliance' },
            { mapID = 1454, x = 0.50, y = 0.69, name = 'Valley of Strength', faction = 'Horde' },
            { mapID = 1458, x = 0.66, y = 0.44, name = 'Trade Quarter', faction = 'Horde' },
            { mapID = 1456, x = 0.47, y = 0.59, name = 'Lower Rise', faction = 'Horde' },
            { mapID = 1413, x = 0.626, y = 0.374, name = 'Ratchet' },
            { mapID = 1434, x = 0.265, y = 0.765, name = 'Booty Bay' },
            { mapID = 1446, x = 0.523, y = 0.289, name = 'Gadgetzan' },
            { mapID = 1452, x = 0.615, y = 0.370, name = 'Everlook' },
            { mapID = 2548, x = 0.767, y = 0.542, name = 'Powderfuse Port' },
            { mapID = 2521, x = 0.393, y = 0.752, name = 'Valanaar' },
        },
    },
}
return ns.ServiceData
