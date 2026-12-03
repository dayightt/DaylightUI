local stub = require("stub")
local LW = require("lfgworld")

local function plain(t) return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- Forever's own dungeons are in the game's group finder (GroupFinderActivity, build
-- 1.60.1.70334: Hall of Thanes is activity 1984 on map 3065, 13-20), but the zone's
-- name may not be the activity's: the zone is "The Hall of Thanes", the activity
-- "Hall of Thanes", and in another language neither is the English one the map's
-- hand list falls back to. The entrance's level range is found by its map id.
T.test("map levels: Forever's new dungeons get their range by map id", function()
    LW.ACTIVITIES[1984] = { fullName = "Hall of Thanes", shortName = "", categoryID = 2, groupFinderActivityGroupID = 285,
        minLevelSuggestion = 13, maxLevelSuggestion = 20, maxNumPlayers = 5, displayType = 1, orderIndex = 4, mapID = 3065 }
    stub.Load({ skins = true, before = function()
        LW.world({ level = 15 })()
        _G.DaylightUIDB = { modules = { NPC = { enabled = false }, Professions = { enabled = false }, Social = { enabled = false } } }
    end })
    stub.RunTimers()
    local zone = _G.GetRealZoneText
    _G.GetRealZoneText = function(id) if id == 3065 then return "The Hall of Thanes" end return zone(id) end
    _G.C_Map = _G.C_Map or {}
    local info = C_Map.GetMapInfo
    C_Map.GetMapInfo = function(id)
        if id == 1455 then return { mapType = 3, name = "Ironforge" } end
    end
    stub.lfg.Data.Forget()
    local P, Levels = stub.skins.MapPins, stub.skins.MapLevels
    local line
    for _, p in ipairs(P.For(1455)) do
        for _, l in ipairs(p.lines) do if l[1] == "The Hall of Thanes" then line = l end end
    end
    T.truthy(line, "Hall of Thanes' entrance is on the map")
    T.eq(line[4], 3065, "the line keeps the dungeon's map id")
    T.eq(plain(Levels.InstanceText(line[1], 15, line[3] == "raid", line[4])), " (13-20)", "found by map id, not the zone's name")
    T.eq(plain(Levels.InstanceText("Ragefire Chasm", 15)), " (13-18)", "the classic ones still by name")
    T.eq(Levels.InstanceText("The Hall of Thanes", 15), "", "without the map id the name alone doesn't match")
    _G.GetRealZoneText, C_Map.GetMapInfo = zone, info
    LW.ACTIVITIES[1984] = nil
    stub.lfg.Data.Forget()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
