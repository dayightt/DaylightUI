-- English dungeon names by activity, for messages read by players on other languages.
-- No game call answers an English name on a client in another language: an activity's
-- fullName and shortName are the client's own. So this is a hand list, read from an
-- English client: the short name when the game has one, else the full one, as the
-- game's list shows it.

local _, DUI = ...
DUI.Lfg = DUI.Lfg or {}
local ns = DUI.Lfg

local Names = {}
ns.Names = Names

-- Dungeons (category 2) and raids (category 114), by activity id. Some raids are
-- listed twice under two ids. A dungeon Forever adds later falls back to the
-- client's own name until it is added here.
Names.BY_ACTIVITY = {
    -- Dungeons
    [796] = "Wailing Caverns",
    [797] = "Scholomance",
    [798] = "Ragefire Chasm",
    [799] = "Deadmines",
    [800] = "Shadowfang Keep",
    [801] = "Blackfathom Deeps",
    [802] = "Stormwind Stockades",
    [803] = "Gnomeregan",
    [804] = "Razorfen Kraul",
    [805] = "Scarlet Graveyard",
    [806] = "Razorfen Downs",
    [807] = "Uldaman",
    [808] = "Zul'Farrak",
    [809] = "Maraudon",
    [810] = "Sunken Temple",
    [811] = "Blackrock Depths",
    [812] = "Lower Blackrock Spire",
    [813] = "Dire Maul (East)",
    [814] = "Dire Maul (West)",
    [815] = "Dire Maul (North)",
    [816] = "Stratholme (Main Gate)",
    [827] = "Scarlet Armory",
    [828] = "Scarlet Cathedral",
    [829] = "Scarlet Library",
    [837] = "Upper Blackrock Spire",
    [1603] = "Stratholme (Service Gate)",
    [1607] = "Demon Fall Canyon",
    [1693] = "Karazhan Crypts",
    [1978] = "The Shaper's Terrace",
    [1979] = "Blackmaw Hold",
    [1980] = "Alcaz Prison",
    [1981] = "Excavation Site: Wetlands",
    [1982] = "Ruins of Lordaeron",
    [1983] = "City of Dalaran",
    [1984] = "Hall of Thanes",
    [1985] = "The Drowned City",
    [1986] = "Krol'dok Stronghold",
    -- Raids
    [836] = "Zul'Gurub",
    [838] = "Onyxia's Lair",
    [839] = "Molten Core",
    [840] = "Blackwing Lair",
    [841] = "Naxxramas",
    [842] = "Ahn'Qiraj Ruins",
    [843] = "Ahn'Qiraj Temple",
    [1604] = "Blackfathom Deeps",
    [1605] = "Gnomeregan",
    [1606] = "Sunken Temple",
    [1608] = "Storm Cliffs",
    [1609] = "The Tainted Scar",
    [1610] = "Nightmare Grove",
    [1611] = "The Crystal Vale",
    [1612] = "Onyxia's Lair",
    [1613] = "Molten Core",
    [1614] = "Ahn'Qiraj Temple",
    [1615] = "Ahn'Qiraj Ruins",
    [1710] = "Scarlet Enclave",
}

-- Forever's own instances whose activity id isn't known yet, by the instance map the
-- activity names (its mapID). Only maps that hold one instance: a map shared by
-- several activities (Scarlet Monastery, Dire Maul) can't tell them apart.
Names.BY_MAP = {
    [3109] = "Manor Mistmantle",
    [3052] = "The Barrow Deeps",
    [2806] = "Shadow Hold",
    [2817] = "Starfall Barrow Den",
    [2720] = "The Searing Basin",
}

-- The English name of an activity, or nil when the list doesn't know it.
function Names.English(activityID)
    -- The lists are Forever's: retail uses the same numbers for other places.
    if DUI.IS_RETAIL or type(activityID) ~= "number" or DUI.IsSecret(activityID) then return nil end
    local name = Names.BY_ACTIVITY[activityID]
    if name then return name end
    local a = ns.Data and ns.Data.Activity(activityID)
    local map = a and ns.Data.Plain(a.mapID)
    return type(map) == "number" and Names.BY_MAP[map] or nil
end
