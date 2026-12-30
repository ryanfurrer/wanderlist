-- Services found in many places, for "Any bank" tasks (Core/Services.lua).
-- Kept by hand: the game can't list where bankers stand. A learned service also
-- has the vendors you've opened (Vendors.lua).
--   spots[i] = { mapID, x, y (0..1), name, label? (who's there), faction = 'Alliance' | 'Horde' | nil for both }
local _, ns = ...
ns = ns or {}
ns.ServiceData = {
    bank = {
        order = 1, label = 'Any bank', spotLabel = 'Bank',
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
    auction = {
        order = 2, label = 'Any auction house', spotLabel = 'Auction house',
        aliases = { 'Auction house', 'Auctioneer', 'AH' },
        spots = {
            { mapID = 1453, x = 0.610, y = 0.704, name = 'Trade District', faction = 'Alliance' },
            { mapID = 1455, x = 0.254, y = 0.738, name = 'The Commons', faction = 'Alliance' },
            { mapID = 1457, x = 0.564, y = 0.538, name = 'Tradesmen\'s Terrace', faction = 'Alliance' },
            { mapID = 1454, x = 0.556, y = 0.628, name = 'Valley of Strength', faction = 'Horde' },
            { mapID = 1458, x = 0.634, y = 0.518, name = 'Trade Quarter', faction = 'Horde' },
            { mapID = 1456, x = 0.388, y = 0.504, name = 'Lower Rise', faction = 'Horde' },
            { mapID = 1434, x = 0.278, y = 0.770, name = 'Booty Bay' },
            { mapID = 1446, x = 0.520, y = 0.296, name = 'Gadgetzan' },
            { mapID = 1452, x = 0.614, y = 0.372, name = 'Everlook' },
            { mapID = 2521, x = 0.578, y = 0.770, name = 'Valanaar' },
        },
    },
    reagents = {
        order = 3, label = 'Any reagent vendor', spotLabel = 'Reagent vendor', learned = true,
        aliases = { 'Reagents', 'Reagent vendor' },
        -- From published WoW Forever vendor lists that agree; few seen in game
        -- yet. Hagatha Moorehead and Marla Bell come from one list only. Chepi
        -- walks around the pond, so that's its middle. Left out: Alaindia, who
        -- roams Darnassus, and the vendors in the PvP halls.
        spots = {
            { mapID = 1453, x = 0.631, y = 0.749, name = 'Trade District', label = 'Kyra Boucher', faction = 'Alliance' },
            { mapID = 1453, x = 0.474, y = 0.825, name = 'Mage Quarter', label = 'Owen Vaughn', faction = 'Alliance' },
            { mapID = 1453, x = 0.533, y = 0.453, name = 'Cathedral Square', label = 'Brother Cassius', faction = 'Alliance' },
            { mapID = 1455, x = 0.192, y = 0.561, name = 'The Commons', label = 'Barim Jurgenstaad', faction = 'Alliance' },
            { mapID = 1455, x = 0.313, y = 0.278, name = 'Mystic Ward', label = 'Ginny Longberry', faction = 'Alliance' },
            { mapID = 1457, x = 0.339, y = 0.095, name = 'Cenarion Enclave', label = 'Cyroen', faction = 'Alliance' },
            { mapID = 1454, x = 0.454, y = 0.565, name = 'Valley of Strength', label = 'Horthus', faction = 'Horde' },
            { mapID = 1454, x = 0.460, y = 0.457, name = 'Cleft of Shadow', label = 'Hagrus', faction = 'Horde' },
            { mapID = 1454, x = 0.457, y = 0.409, name = 'Valley of Wisdom', label = 'Magenius', faction = 'Horde' },
            { mapID = 1458, x = 0.697, y = 0.390, name = 'Trade Quarter', label = 'Thomas Mordan', faction = 'Horde' },
            { mapID = 1458, x = 0.828, y = 0.158, name = 'Magic Quarter', label = 'Hannah Akeley', faction = 'Horde' },
            { mapID = 1456, x = 0.395, y = 0.555, name = 'Lower Rise', label = 'Chepi', faction = 'Horde' },
            { mapID = 1429, x = 0.649, y = 0.692, name = 'Tower of Azora', label = 'Dawn Brightstar', faction = 'Alliance' },
            { mapID = 1431, x = 0.763, y = 0.453, name = 'Darkshire', label = 'Alyssa Eva', faction = 'Alliance' },
            { mapID = 1437, x = 0.083, y = 0.565, name = 'Menethil Harbor', label = 'Falkan Armonis', faction = 'Alliance' },
            { mapID = 1424, x = 0.508, y = 0.590, name = 'Southshore', label = 'Jaysin Lanyda', faction = 'Alliance' },
            { mapID = 1440, x = 0.350, y = 0.485, name = 'Astranaar', label = 'Llana', faction = 'Alliance' },
            { mapID = 1444, x = 0.309, y = 0.421, name = 'Feathermoon Stronghold', label = 'Jadenvis Seawatcher', faction = 'Alliance' },
            { mapID = 1417, x = 0.270, y = 0.588, name = 'Stromgarde Keep', label = 'Deneb Walker', faction = 'Alliance' },
            { mapID = 1416, x = 0.140, y = 0.635, name = 'Dalaran', label = 'Hagatha Moorehead', faction = 'Alliance' },
            { mapID = 2548, x = 0.623, y = 0.860, name = 'Farholde Keep', label = 'Marla Bell', faction = 'Alliance' },
            { mapID = 1413, x = 0.514, y = 0.302, name = 'The Crossroads', label = 'Hula\'mahi', faction = 'Horde' },
            { mapID = 1442, x = 0.476, y = 0.616, name = 'Sun Rock Retreat', label = 'Jeeda', faction = 'Horde' },
            { mapID = 1441, x = 0.451, y = 0.508, name = 'Freewind Post', label = 'Montarr', faction = 'Horde' },
            { mapID = 1445, x = 0.365, y = 0.304, name = 'Brackenwall Village', label = 'Balai Lok\'Wein', faction = 'Horde' },
            { mapID = 1444, x = 0.746, y = 0.449, name = 'Camp Mojache', label = 'Tarhus', faction = 'Horde' },
            { mapID = 1425, x = 0.788, y = 0.782, name = 'Revantusk Village', label = 'Mystic Yayo\'jin', faction = 'Horde' },
            { mapID = 1435, x = 0.458, y = 0.528, name = 'Stonard', label = 'Thultazor', faction = 'Horde' },
            { mapID = 1451, x = 0.487, y = 0.370, name = 'Cenarion Hold', label = 'Khur Hornstriker' },
            { mapID = 1452, x = 0.589, y = 0.784, name = 'Darkwhisper Gorge', label = 'Vi\'el' },
        },
    },
    vendor = {
        order = 4, label = 'Any vendor that sells it', spotLabel = 'Vendor', learned = true, forItem = true,
    },
}
return ns.ServiceData
