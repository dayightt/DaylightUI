local stub = require("stub")
local QW = require("questworld")

-- The in-world quest marker (Nav.lua), its map pin (Route.lua), the TomTom-style
-- arrow (Arrow.lua) and the quest spots from QuestieDB (Spots.lua).

-- The client's navigation: one frame on the target's screen spot.
local function navWorld(nav)
    nav.frame = nav.frame or CreateFrame("Frame", nil, UIParent)
    nav.frame:SetSize(1, 1)
    nav.frame.__center = { nav.x or 400, nav.y or 300 }   -- the fake game's GetCenter
    _G.C_Navigation = {
        GetFrame = function() return nav.on ~= false and nav.frame or nil end,
        GetDistance = function() return nav.distance or 120 end,
        GetTargetState = function() return nav.state or 2 end,
        HasValidScreenPosition = function() return true end,
        WasClampedToScreen = function() return nav.clamped == true end,
    }
    -- The game's own marker and its pieces.
    local g = CreateFrame("Frame", "SuperTrackedFrame", UIParent)
    for _, k in ipairs({ "Icon", "Arrow", "IconBorder" }) do g[k] = g:CreateTexture() end
    g.DistanceText = g:CreateFontString()
end

-- QuestieDB as its API says: spots by AreaID in 0-100.
local function questie(db)
    _G.LibQuestieDB = {
        RequireContract = function() return true end,
        Support = { Get = function() return { private = { areaIdToUiMapId = "return { [40] = 52 }" } } end },
    }
    local function entity(t)
        return { Get = function(id, key) local e = t[id]; return e and e[key] end }
    end
    _G.QuestDB = entity(db.quests or {})
    _G.NpcDB = entity(db.npcs or {})
    _G.ObjectDB = entity(db.objects or {})
    _G.ItemDB = entity(db.items or {})
end

-- The map: the player's spot and a waypoint the client keeps.
local function mapWorld(m)
    m.waypoint = nil
    local C = _G.C_Map
    C.GetBestMapForUnit = function() return 52 end
    C.GetPlayerMapPosition = function() return { x = m.px or 0.5, y = m.py or 0.5 } end
    C.GetMapWorldSize = function() return 1000, 1000 end
    C.CanSetUserWaypointOnMap = function() return true end
    C.SetUserWaypoint = function(p) m.waypoint = p end
    C.ClearUserWaypoint = function() m.waypoint = nil end
    C.HasUserWaypoint = function() return m.waypoint ~= nil end
    C.GetUserWaypoint = function() return m.waypoint end
    C.GetUserWaypointPositionForMap = function(map)
        if m.waypoint and m.waypoint.uiMapID == map then return m.waypoint.position end
    end
    _G.UiMapPoint = { CreateFromCoordinates = function(map, x, y) return { uiMapID = map, position = { x = x, y = y } } end }
    _G.GetPlayerFacing = function() return m.facing or 0 end
    local ST = _G.C_SuperTrack
    ST.SetSuperTrackedUserWaypoint = function(on) m.trackingWaypoint = on end
    ST.IsSuperTrackingUserWaypoint = function() return m.trackingWaypoint == true and m.waypoint ~= nil end
end

local function load(spec)
    local nav, map = { on = true }, {}
    local world = QW.world(spec.world or { quests = {} })
    stub.Load({ quests = true, game = spec.game, before = function()
        world()
        navWorld(nav)
        mapWorld(map)
        _G.LibQuestieDB, _G.QuestDB, _G.NpcDB, _G.ObjectDB, _G.ItemDB = nil, nil, nil, nil, nil
        if spec.questie then questie(spec.questie) end
        -- A /reload: what was saved, and the waypoint the client kept.
        if spec.saved then _G.DaylightUIDB = spec.saved end
        if spec.waypoint then map.waypoint = spec.waypoint end
        if spec.before then spec.before() end
    end })
    -- Both are off by default: the marker tests turn the marker on.
    for k, v in pairs(spec.settings or { ["nav.marker"] = true }) do DaylightUI:Set("Quests", k, v) end
    stub.quests.Nav.Refresh()
    stub.quests.Arrow.Refresh()
    return stub.quests, nav, map
end

local DB = {
    quests = {
        [100] = { objectives = { { { 7 } } }, finishedBy = { { 9 } } },
    },
    npcs = {
        [7] = { spawns = { [40] = { { 10, 10 }, { 60, 50 } } } },
        [9] = { spawns = { [40] = { { 52, 52 } } } },
    },
}

local KILL = QW.quest(100, "Wolves", { objs = { { text = "Wolf slain", have = 1, need = 5, type = "monster" } } })

T.test("quest marker: rides the client's frame and hides the game's pieces", function()
    local ns, nav = load({})
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    local f = ns.Nav.Frame()
    T.truthy(f and f:IsShown(), "our marker is up")
    T.eq(SuperTrackedFrame.Icon:GetAlpha(), 0, "the game's icon is hidden")
    T.eq(SuperTrackedFrame.DistanceText:GetAlpha(), 0, "the game's distance is hidden")
    stub.RunOnUpdate(f, 1)
    local _, _, _, x, y = f:GetPoint()
    T.near(x, 400, 1); T.near(y, 300, 1)
    T.truthy(stub.Text(f.dist):find("120"), "the distance shows")
end)

-- Seen in game: a picked quest with a screen spot and a distance, but
-- GetTargetState() = 0 (Invalid). The marker and its trail sat at alpha 0.
T.test("quest marker: an Invalid state with a spot on the screen still shows", function()
    local ns, nav = load({})
    nav.state, nav.distance = 0, 54
    local f = ns.Nav.Frame()
    for _ = 1, 20 do stub.RunOnUpdate(f, 0.1) end
    T.truthy(f:GetAlpha() > 0.9, "the marker shows, alpha " .. tostring(f:GetAlpha()))
    T.truthy(ns.Nav.Trail():GetAlpha() > 0.9, "the breadcrumbs show")
end)

T.test("quest marker: off gives the game's marker back", function()
    local ns = load({})
    DaylightUI:Set("Quests", "nav.marker", false)
    stub.RunTimers()
    T.eq(SuperTrackedFrame.Icon:GetAlpha(), 1, "the game's icon is back")
    T.falsy(ns.Nav.Frame():IsShown(), "ours is gone")
end)

T.test("quest marker: every look builds and off-screen shows the arrow", function()
    local ns, nav = load({})
    for _, look in ipairs(ns.Nav.STYLES) do
        DaylightUI:Set("Quests", "nav.style", look)
        stub.RunTimers()
        stub.RunOnUpdate(ns.Nav.Frame(), 0.1)
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    nav.clamped = true
    stub.RunOnUpdate(ns.Nav.Frame(), 0.1)
    local f = ns.Nav.Frame()
    T.truthy(f.arrow:IsShown(), "the arrow points the way")
    T.truthy(f.arrow:GetAlpha() > 0 and f.arrow:GetAlpha() < 1, "fading in, not popped")
    T.truthy(f.body:IsShown() and f.body:GetAlpha() < 1, "the marker fading out meanwhile")
    for _ = 1, 10 do stub.RunOnUpdate(f, 0.1) end
    T.eq(f.arrow:GetAlpha(), 1); T.falsy(f.body:IsShown(), "the marker gone once the arrow's in")
    nav.clamped = false
    stub.RunOnUpdate(f, 0.05)
    T.truthy(f.body:IsShown() and f.arrow:IsShown(), "back on screen: both, crossing")
    for _ = 1, 10 do stub.RunOnUpdate(f, 0.1) end
    T.falsy(f.arrow:IsShown()); T.eq(f.body:GetAlpha(), 1)
end)

-- Seen in game: in a dungeon, its map open, a target outside had a "valid" screen spot
-- and no distance, and the marker jumped around the screen.
T.test("quest marker: in a dungeon, a spot with no distance shows nothing", function()
    local ns, nav = load({})
    local f = ns.Nav.Frame()
    local function alpha()
        for _ = 1, 30 do stub.RunOnUpdate(f, 0.1) end
        return f:GetAlpha()
    end
    local distance = 120
    C_Navigation.GetDistance = function() return distance end
    stub.instance = "party"
    T.truthy(alpha() > 0.9, "a spot in the dungeon shows")
    distance = stub.Secret(50)
    T.truthy(alpha() > 0.9, "a secret distance is still a distance")
    distance = nil
    T.truthy(alpha() < 0.05, "no distance, no marker: " .. alpha())
    T.truthy(ns.Nav.Trail():GetAlpha() < 0.05, "and no breadcrumbs")
    stub.instance = nil
    T.truthy(alpha() > 0.9, "out in the world it is left as it was")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Retail's GetDistance returns nothing wherever the client restricts your position, as it can in
-- dungeons, and the game's own marker still shows there.
T.test("quest marker: on retail, a marker with no distance still shows in a dungeon", function()
    local ns, nav = load({ game = "retail" })
    C_Navigation.GetDistance = function() return nil end
    stub.instance = "party"
    local f = ns.Nav.Frame()
    for _ = 1, 30 do stub.RunOnUpdate(f, 0.1) end
    T.truthy(f:GetAlpha() > 0.9, "the marker shows, alpha " .. f:GetAlpha())
    stub.instance = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quest marker: a secret distance shows nothing, no error", function()
    local ns, nav = load({})
    nav.distance = stub.Secret(50)
    stub.RunOnUpdate(ns.Nav.Frame(), 0.1)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.eq(stub.Text(ns.Nav.Frame().dist) or "", "")
end)

-- Walking up to it, the marker seemed to move toward you. The game's spot does
-- stay put and slides down the screen toward your feet, as a spot on the ground
-- does, but a marker that never grew read as coming closer. It now grows as you
-- near it and fades out at the spot.
T.test("quest marker: grows as you near it and fades out at the spot", function()
    local ns, nav = load({ settings = { ["nav.marker"] = true, ["nav.style"] = "pillar" } })
    local f = ns.Nav.Frame()
    local function at(yards)
        nav.distance = yards
        for _ = 1, 30 do stub.RunOnUpdate(f, 0.1) end
        return f.look.frame:GetScale(), f:GetAlpha()
    end
    local far, farA = at(80)
    local mid, midA = at(30)
    local near = at(16)
    T.truthy(far < mid and mid < near, "bigger as you near it: " .. far .. ", " .. mid .. ", " .. near)
    T.truthy(near <= ns.Nav.SIZE_MAX and far >= ns.Nav.SIZE_MIN, "within its limits")
    T.truthy(farA > 0.9 and midA > 0.9, "shows on the way")
    local _, fading = at(10)
    T.truthy(fading > 0.05 and fading < 0.9, "fading in the last yards, alpha " .. fading)
    local _, gone = at(4)
    T.truthy(gone < 0.05, "gone at the spot, alpha " .. gone)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quest marker: breadcrumbs lie from your feet to the marker and drift forward", function()
    local ns = load({})
    local f = ns.Nav.Frame()
    for _ = 1, 30 do stub.RunOnUpdate(f, 0.1) end
    local trail = ns.Nav.Trail()
    T.truthy(trail and trail:GetAlpha() > 0.5, "the trail shows")
    local c = trail.crumbs[5]
    local _, _, _, x1, y1 = c:GetPoint()
    stub.RunOnUpdate(f, 0.2)
    local _, _, _, x2, y2 = c:GetPoint()
    T.truthy(y2 > y1, "a crumb moved on toward the marker")
    local w1 = trail.crumbs[2]:GetWidth()
    T.truthy(trail.crumbs[12]:GetWidth() < w1, "smaller far off")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quest marker: breadcrumbs off leaves only the marker", function()
    local ns = load({})
    DaylightUI:Set("Quests", "nav.trail", false)
    stub.RunTimers()
    for _ = 1, 30 do stub.RunOnUpdate(ns.Nav.Frame(), 0.1) end
    T.truthy(ns.Nav.Trail():GetAlpha() < 0.05, "no trail")
end)

T.test("quest marker: in the quest's area on the map everything fades away, and comes back outside", function()
    local ns = load({ world = { quests = { KILL }, focus = 100 } })
    local f = ns.Nav.Frame()
    for _ = 1, 30 do stub.RunOnUpdate(f, 0.1) end
    local zone = ns.Nav.ZoneFrame()
    T.truthy(zone, "a quest area frame of ours")
    T.eq(zone:GetObjectType(), "QuestPOIFrame")
    local inside = true
    local drawn
    zone.DrawBlob = function(_, id) drawn = id end
    zone.UpdateMouseOverTooltip = function() return inside and 100 or nil end
    ns.Nav.ForgetZone()
    for _ = 1, 40 do stub.RunOnUpdate(f, 0.1) end
    T.eq(drawn, 100, "the picked quest's area")
    T.truthy(ns.Nav.InZone(), "in the zone")
    T.truthy(f:GetAlpha() < 0.05, "the marker is gone")
    T.truthy(ns.Nav.Trail():GetAlpha() < 0.05, "the trail is gone")
    inside = false
    for _ = 1, 40 do stub.RunOnUpdate(f, 0.1) end
    T.truthy(f:GetAlpha() > 0.9, "back outside the area")
end)

-- Standing among the quest's dots, the marker stayed up because the game's area
-- check never said "in". Near any spot the quest still needs (QuestieDB's or the
-- map's) everything fades; away from all of them it comes back.
T.test("quest marker: near the quest's spots it fades away, and comes back away from them", function()
    local ns, _, map = load({ world = { quests = { KILL }, focus = 100 }, questie = DB })
    local f = ns.Nav.Frame()
    map.px, map.py = 0.3, 0.3              -- far from both wolves
    for _ = 1, 30 do stub.RunOnUpdate(f, 0.1) end
    T.truthy(f:GetAlpha() > 0.9, "shows on the way")
    map.px, map.py = 0.12, 0.13            -- among the wolves at 10, 10
    for _ = 1, 40 do stub.RunOnUpdate(f, 0.1) end
    T.truthy(ns.Nav.InZone(), "you're there")
    T.truthy(f:GetAlpha() < 0.05, "the marker is gone, alpha " .. f:GetAlpha())
    map.px, map.py = 0.152, 0.12           -- 56 yards off: inside the margin, no flicker
    for _ = 1, 10 do stub.RunOnUpdate(f, 0.1) end
    T.truthy(ns.Nav.InZone(), "still there at the edge")
    map.px, map.py = 0.3, 0.3
    for _ = 1, 40 do stub.RunOnUpdate(f, 0.1) end
    T.truthy(f:GetAlpha() > 0.9, "back once you leave")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quest spots: the spawns of what's still needed", function()
    local ns = load({ world = { quests = { KILL } }, questie = DB })
    local list = ns.Spots.Objectives(100)
    T.eq(#list, 2, "both wolf spawns")
    T.eq(list[1].map, 52, "on the map QuestieDB's area maps to")
    T.near(list[2].x, 0.6, 0.001); T.near(list[2].y, 0.5, 0.001)
end)

T.test("quest spots: a quest's turn-in is its quest giver", function()
    local ns = load({ world = { quests = { KILL } }, questie = DB })
    local list = ns.Spots.TurnIn(100)
    T.eq(#list, 1)
    T.near(list[1].x, 0.52, 0.001)
end)

T.test("quest arrow: puts no pin on the map and leaves the quest pick alone", function()
    local ns, _, map = load({ world = { quests = { KILL }, focus = 100 }, questie = DB, settings = { ["nav.arrow"] = true } })
    for _ = 1, 10 do
        stub.FireEvent("QUEST_LOG_UPDATE")
        stub.Advance(2)
        stub.RunOnUpdate(ns.Arrow.Frame(), 0.1)
    end
    T.isnil(map.waypoint, "no map pin")
    T.falsy(map.trackingWaypoint)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The quest's own spot on the map (where the world map draws its icon):
-- the marker's pin goes there.
local function onMap()
    C_QuestLog.GetQuestsOnMap = function(m)
        if m ~= 52 then return {} end
        return { { questID = 100, mapID = 52, x = 0.4, y = 0.7 } }
    end
end

T.test("marker pin: the player's own waypoint wins", function()
    local ns, _, map = load({ world = { quests = { KILL }, focus = 100 },
        settings = { ["nav.marker"] = true }, before = onMap })
    ns.Route.Refresh()
    T.truthy(map.waypoint, "our pin")
    map.waypoint = { uiMapID = 52, position = { x = 0.9, y = 0.9 } }
    ns.Route.Tick()
    T.near(map.waypoint.position.x, 0.9, 0.001, "theirs stays")
    T.isnil(ns.Route.quest, "we let go")
end)

-- A quest no longer tracked clears its map pin. One used to be left on the map
-- with nothing picked.
T.test("marker pin: untracking its quest clears the pin", function()
    local ns, _, map = load({ world = { quests = { KILL }, focus = 100 },
        settings = { ["nav.marker"] = true }, before = onMap })
    ns.Route.Refresh()
    T.truthy(map.waypoint, "our pin")
    C_QuestLog.RemoveQuestWatch(100)
    stub.FireEvent("QUEST_WATCH_LIST_CHANGED")
    stub.RunTimers()
    stub.RunTickers()
    T.isnil(map.waypoint, "the pin goes with the quest out of the tracker")
    T.isnil(ns.Route.quest)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Tracking the pin takes the game's pick off the quest. Untracking the quest then
-- handed the pick back on release, so the arrow kept pointing at a quest nothing
-- tracked (ticket: "arrow still showing even though no quests are being tracked").
T.test("marker pin: untracking its quest leaves nothing for the arrow", function()
    local ns, _, map = load({ world = { quests = { KILL }, focus = 100 }, questie = DB,
        settings = { ["nav.marker"] = true, ["nav.arrow"] = true }, before = onMap })
    ns.Route.Refresh()
    T.truthy(map.waypoint, "our pin")
    -- The game: one thing super-tracked at a time, now the pin.
    QW.state.focus = nil
    C_QuestLog.RemoveQuestWatch(100)
    stub.FireEvent("QUEST_WATCH_LIST_CHANGED")
    stub.RunTimers()
    stub.RunTickers()
    T.isnil(map.waypoint, "the pin goes")
    T.falsy((QW.state.focus or 0) > 0, "the untracked quest isn't picked again")
    local a = ns.Arrow.Frame()
    ns.Arrow.Wake()
    for _ = 1, 20 do stub.RunOnUpdate(a, 0.1) end
    T.isnil(ns.Arrow.Target(), "the arrow has nothing to point at")
    T.near(a:GetAlpha(), 0, 0.01, "and fades away")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The client keeps the pin over a relog while the game tracks the pin, not the
-- quest, so after it the pin's quest was unknown and the pin (and the arrow on
-- it) stayed for good, even with the quest untracked.
T.test("marker pin: after a relog, its quest is still known", function()
    local _, _, map = load({ world = { quests = { KILL }, focus = 100 },
        settings = { ["nav.marker"] = true }, before = onMap })
    local pin, saved = map.waypoint, _G.DaylightUIDB
    T.truthy(pin, "the marker set its pin")
    local function relog(quest)
        return load({ world = { quests = { quest } }, questie = DB, saved = saved, waypoint = pin,
            settings = { ["nav.arrow"] = true },
            before = function() onMap(); C_SuperTrack.SetSuperTrackedUserWaypoint(true) end })
    end
    -- Still tracked: the pin stays and is followed.
    local ns, _, map2 = relog(KILL)
    stub.RunTimers()
    T.truthy(map2.waypoint, "the pin stays")
    T.eq(ns.Route.quest, 100, "its quest is known again")
    -- Untracked while logged out: the pin goes, and so does the arrow.
    local untracked = QW.quest(100, "Wolves", { watched = false,
        objs = { { text = "Wolf slain", have = 1, need = 5, type = "monster" } } })
    local ns3, _, map3 = relog(untracked)
    stub.RunTimers()
    stub.RunTickers()
    T.isnil(map3.waypoint, "the pin goes")
    T.falsy((QW.state.focus or 0) > 0, "nothing picked")
    local a = ns3.Arrow.Frame()
    ns3.Arrow.Wake()
    for _ = 1, 20 do stub.RunOnUpdate(a, 0.1) end
    T.isnil(ns3.Arrow.Target(), "the arrow has nothing to point at")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("marker pin: nothing picked any more clears the pin", function()
    local ns, _, map = load({ world = { quests = { KILL }, focus = 100 },
        settings = { ["nav.marker"] = true }, before = onMap })
    ns.Route.Refresh()
    T.truthy(map.waypoint, "our pin")
    -- The game: nothing super-tracked, neither the quest nor our pin.
    QW.state.focus = nil
    map.trackingWaypoint = false
    stub.FireEvent("SUPER_TRACKING_CHANGED")
    stub.RunTimers()
    stub.RunTickers()
    T.isnil(map.waypoint, "the pin goes once nothing's picked")
    T.isnil(ns.Route.quest)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- QUEST_LOG_UPDATE comes in bursts, many a second in a fight. The marker looks
-- again once per burst, the same way the tracker does (LOG_WAIT).
T.test("quest marker: a burst of quest log updates looks again once", function()
    local ns = load({ world = { quests = { KILL }, focus = 100 }, settings = { ["nav.marker"] = true } })
    ns.Route.Refresh()
    stub.RunTimers()
    T.truthy(ns.Route.quest, "following the picked quest")
    local looks, tick = 0, ns.Route.Tick
    ns.Route.Tick = function(...) looks = looks + 1; return tick(...) end
    for _ = 1, 5 do stub.FireEvent("QUEST_LOG_UPDATE") end
    T.eq(looks, 0, "not on each event")
    stub.RunTimers()
    T.eq(looks, 1, "once for the burst")
    ns.Route.Tick = tick
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game's own spot for a quest slides along the edge of the quest's area as
-- you move. The marker instead plants a pin on the quest's spot on the map,
-- where the world map draws its icon (C_QuestLog.GetQuestsOnMap), and stays.
T.test("quest marker: plants on the quest's spot on the map and stays there", function()
    local ns, _, map = load({ world = { quests = { KILL }, focus = 100 },
        settings = { ["nav.marker"] = true },
        before = function()
            C_QuestLog.GetQuestsOnMap = function(m)
                if m ~= 52 then return {} end
                return { { questID = 100, mapID = 52, x = 0.4, y = 0.7 } }
            end
        end })
    ns.Route.Refresh()
    T.truthy(map.waypoint, "a pin of ours")
    T.near(map.waypoint.position.x, 0.4, 0.001, "on the quest's spot")
    T.near(map.waypoint.position.y, 0.7, 0.001)
    T.truthy(map.trackingWaypoint, "the marker stands on it")
    -- Side to side and closer: it stays.
    for _, p in ipairs({ { 0.45, 0.5 }, { 0.35, 0.55 }, { 0.42, 0.6 } }) do
        map.px, map.py = p[1], p[2]
        stub.FireEvent("QUEST_LOG_UPDATE")
        stub.Advance(2)
        T.near(map.waypoint.position.x, 0.4, 0.001, "still on the quest's spot")
        T.near(map.waypoint.position.y, 0.7, 0.001)
    end
    -- Marker off: the pin goes and the quest pick comes back.
    DaylightUI:Set("Quests", "nav.marker", false)
    stub.RunTimers()
    T.isnil(map.waypoint, "no pin left behind")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The arrow's turn, kept in -pi..pi to compare.
local function turnOf(ns)
    local r = ns.Arrow.Frame().arrow.__rotation or 0
    return (r + math.pi) % (2 * math.pi) - math.pi
end

T.test("defaults: the marker and the arrow are off, the game's marker is left alone", function()
    local ns = load({ settings = {} })
    local f = ns.Nav.Frame()
    T.truthy(not f or not f:IsShown(), "no marker of ours")
    T.eq(SuperTrackedFrame.Icon:GetAlpha(), 1, "the game's icon shows")
    local a = ns.Arrow.Frame()
    T.truthy(not a or not a:IsShown(), "no arrow")
end)

T.test("quest arrow: points to the nearest spawn still needed, with the yards", function()
    local ns = load({ world = { quests = { KILL }, focus = 100 }, questie = DB, settings = { ["nav.arrow"] = true } })
    local a = ns.Arrow.Frame()
    for _ = 1, 20 do stub.RunOnUpdate(a, 0.1) end
    T.near(ns.Arrow.Target().x, 0.6, 0.001, "the wolf at 60, 50 is nearer than 10, 10")
    T.near(turnOf(ns), -math.pi / 2, 0.01, "facing north, the wolf to the east: the arrow points right")
    T.truthy(stub.Text(a.dist):find("100"), "100 yards, got " .. tostring(stub.Text(a.dist)))
    T.truthy(a:GetAlpha() > 0.9, "it shows")
    DaylightUI:Set("general", "distance", "meters")
    stub.RunTimers()
    for _ = 1, 2 do stub.RunOnUpdate(a, 0.1) end
    T.eq(stub.Text(a.dist), "91 m", "in meters when picked")
end)

-- Seen in game: the marker on the game's spot, the arrow on the nearest wolf
-- 83 yards the other way. While the game shows a marker, the arrow points there.
T.test("quest arrow: points where the game's marker stands", function()
    local ns, nav = load({ world = { quests = { KILL }, focus = 100 }, questie = DB, settings = { ["nav.arrow"] = true } })
    C_Navigation.GetNextWaypointForMap = function(map) if map == 52 then return 0.5, 0.3, "" end end
    local a = ns.Arrow.Frame()
    for _ = 1, 20 do stub.RunOnUpdate(a, 0.1) end
    T.near(ns.Arrow.Target().x, 0.5, 0.001, "the marker's spot, not the wolf")
    T.near(ns.Arrow.Target().y, 0.3, 0.001)
    T.near(turnOf(ns), 0, 0.01, "facing north, the marker due north: straight up")
    -- The game guides you nowhere: the nearest spot again.
    nav.on = false
    ns.Arrow.Wake()
    for _ = 1, 5 do stub.RunOnUpdate(a, 0.1) end
    T.near(ns.Arrow.Target().x, 0.6, 0.001, "the wolf")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Seen in game: a map pin tracked, the marker on it 507 yards ahead, and
-- GetNextWaypointForMap returning nothing, so the arrow pointed at a wolf
-- 569 yards behind. A tracked pin is where the marker stands, so point there.
T.test("quest arrow: points at the tracked map pin when the game names no next step", function()
    local ns, _, map = load({ world = { quests = { KILL }, focus = 100 }, questie = DB, settings = { ["nav.arrow"] = true } })
    C_Navigation.GetNextWaypointForMap = function() end
    map.waypoint = { uiMapID = 52, position = { x = 0.5, y = 0.2 } }
    map.trackingWaypoint = true
    local a = ns.Arrow.Frame()
    for _ = 1, 20 do stub.RunOnUpdate(a, 0.1) end
    T.near(ns.Arrow.Target().x, 0.5, 0.001, "the pin, not the wolf")
    T.near(ns.Arrow.Target().y, 0.2, 0.001)
    T.near(turnOf(ns), 0, 0.01, "facing north, the pin due north: straight up")
    -- The pin no longer tracked: the nearest spot again.
    map.trackingWaypoint = false
    ns.Arrow.Wake()
    for _ = 1, 5 do stub.RunOnUpdate(a, 0.1) end
    T.near(ns.Arrow.Target().x, 0.6, 0.001, "the wolf")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quest arrow: turns with your facing", function()
    local ns, _, map = load({ world = { quests = { KILL }, focus = 100 }, questie = DB, settings = { ["nav.arrow"] = true } })
    map.facing = 3 * math.pi / 2   -- east
    local a = ns.Arrow.Frame()
    for _ = 1, 20 do stub.RunOnUpdate(a, 0.1) end
    T.near(turnOf(ns), 0, 0.01, "facing the wolf: straight up")
end)

T.test("quest arrow: a ready quest points to the quest giver", function()
    local ready = QW.quest(100, "Wolves", { complete = true, objs = { { text = "Wolf slain", have = 5, need = 5, done = true } } })
    local ns = load({ world = { quests = { ready }, focus = 100 }, questie = DB, settings = { ["nav.arrow"] = true } })
    for _ = 1, 5 do stub.RunOnUpdate(ns.Arrow.Frame(), 0.1) end
    T.near(ns.Arrow.Target().x, 0.52, 0.001, "the turn-in NPC")
end)

T.test("quest arrow: without QuestieDB it stays away, no error", function()
    local ns = load({ world = { quests = { KILL }, focus = 100 }, settings = { ["nav.arrow"] = true } })
    local a = ns.Arrow.Frame()
    for _ = 1, 20 do stub.RunOnUpdate(a, 0.1) end
    T.isnil(ns.Arrow.Target())
    T.eq(a:GetAlpha(), 0)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- With the marker on, the game tracks its map pin, not the quest
-- (GetSuperTrackedQuestID gives 0): the arrow follows the pin's quest.
T.test("quest arrow: with the marker's pin tracked it still finds the quest", function()
    local ns, _, map = load({ world = { quests = { KILL }, focus = 100 }, questie = DB,
        settings = { ["nav.marker"] = true, ["nav.arrow"] = true }, before = onMap })
    C_SuperTrack.GetSuperTrackedQuestID = function() return map.trackingWaypoint and 0 or 100 end
    local a = ns.Arrow.Frame()
    for _ = 1, 20 do stub.RunOnUpdate(a, 0.1) end
    T.truthy(map.trackingWaypoint, "the pin is tracked")
    T.truthy(ns.Arrow.Target(), "the arrow has somewhere to point")
    T.truthy(a:GetAlpha() > 0.9, "and shows")
end)

-- Seen in game: nothing picked (GetSuperTrackedQuestID returned nil), so the
-- arrow had nothing to point at. It falls back to the tracker's quests.
T.test("quest arrow: nothing picked, it points to the nearest spot of the tracked quests", function()
    local ns = load({ world = { quests = { KILL } }, questie = DB, settings = { ["nav.arrow"] = true } })
    C_SuperTrack.GetSuperTrackedQuestID = function() return nil end
    local a = ns.Arrow.Frame()
    for _ = 1, 20 do stub.RunOnUpdate(a, 0.1) end
    T.truthy(ns.Arrow.Target(), "a spot of the tracked quest")
    T.near(ns.Arrow.Target().x, 0.6, 0.001)
    T.truthy(a:GetAlpha() > 0.9, "it shows")
end)

-- After a /reload with the marker off, the pin stayed on the map, tracked in
-- place of the quest. It's remembered as ours and cleared.
T.test("marker pin: after a reload, turning the marker off clears its pin", function()
    local _, _, map = load({ world = { quests = { KILL }, focus = 100 },
        settings = { ["nav.marker"] = true }, before = onMap })
    local pin = map.waypoint
    T.truthy(pin, "the marker set its pin")
    -- Saved with the marker off (the default), the pin still on the map.
    local saved = _G.DaylightUIDB
    local function unmark(t)
        for k, v in pairs(t) do
            if k == "marker" then t[k] = nil elseif type(v) == "table" then unmark(v) end
        end
    end
    unmark(saved)
    local _, _, map2 = load({ world = { quests = { KILL }, focus = 100 },
        saved = saved, waypoint = pin, settings = {}, before = onMap })
    T.isnil(map2.waypoint, "the old pin is gone")
end)

T.test("quest arrow options: a custom color, no glow, no yards", function()
    local ns = load({ world = { quests = { KILL }, focus = 100 }, questie = DB, settings = {
        ["nav.arrow"] = true, ["nav.arrowColorMode"] = "custom", ["nav.arrowColor"] = { 0.2, 0.4, 0.6 },
        ["nav.arrowGlow"] = false, ["nav.arrowDistance"] = false } })
    local a = ns.Arrow.Frame()
    local r, g, b = a.arrow:GetVertexColor()
    T.near(r, 0.2, 0.01); T.near(g, 0.4, 0.01); T.near(b, 0.6, 0.01)
    T.falsy(a.glow:IsShown(), "no glow")
    T.falsy(a.dist:IsShown(), "no yards")
end)

T.test("quest arrow options: class color, the glow's strength", function()
    local ns = load({ world = { quests = { KILL }, focus = 100 }, questie = DB, settings = {
        ["nav.arrow"] = true, ["nav.arrowColorMode"] = "class", ["nav.arrowGlowAlpha"] = 0.8 } })
    local a = ns.Arrow.Frame()
    local r, g, b = a.arrow:GetVertexColor()
    local cr, cg, cb = DaylightUI.Style.ClassColor(select(2, UnitClass("player")))
    T.near(r, cr, 0.01); T.near(g, cg, 0.01); T.near(b, cb, 0.01)
    local _, _, _, ga = a.glow:GetVertexColor()
    T.near(ga, 0.8, 0.01)
    T.truthy(a.glow:IsShown())
end)

-- Reaching the pin used to leave it there, so the arrow pointed back at it as
-- you fought around. Now the pin goes once reached and stays gone while you're
-- at that spot. Walk away and it's back.
T.test("marker pin: reaching it wipes it, the arrow rests, leaving brings it back", function()
    local ns, _, map = load({ world = { quests = { KILL }, focus = 100 }, questie = DB,
        settings = { ["nav.marker"] = true, ["nav.arrow"] = true }, before = onMap })
    T.near(map.waypoint.position.x, 0.4, 0.001, "on the quest's spot")
    local a = ns.Arrow.Frame()
    map.px, map.py = 0.4, 0.71           -- 10 yards from the pin
    stub.RunTickers()
    for _ = 1, 20 do stub.RunOnUpdate(a, 0.1) end
    T.isnil(map.waypoint, "the pin is wiped once you're there")
    map.px, map.py = 0.4, 0.76           -- 60 yards off, still there
    stub.RunTickers()
    for _ = 1, 20 do stub.RunOnUpdate(a, 0.1) end
    T.isnil(map.waypoint, "no pin back while you're at that spot")
    T.truthy(a:GetAlpha() < 0.05, "the arrow doesn't point back, alpha " .. tostring(a:GetAlpha()))
    T.eq(ns.Route.quest, 100, "still follows the quest")
    map.px, map.py = 0.1, 0.1            -- walked off
    stub.RunTickers()
    T.truthy(map.waypoint, "the pin is back once you leave")
    T.near(map.waypoint.position.x, 0.4, 0.001)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quest arrow: reaching its spot it fades out, and comes back once you leave", function()
    local ns, _, map = load({ world = { quests = { KILL }, focus = 100 }, questie = DB, settings = { ["nav.arrow"] = true } })
    local a = ns.Arrow.Frame()
    for _ = 1, 5 do stub.RunOnUpdate(a, 0.3) end
    T.near(ns.Arrow.Target().x, 0.6, 0.001)
    map.px, map.py = 0.6, 0.51
    for _ = 1, 10 do stub.RunOnUpdate(a, 0.3) end
    map.px, map.py = 0.6, 0.56
    for _ = 1, 10 do stub.RunOnUpdate(a, 0.3) end
    T.truthy(a:GetAlpha() < 0.05, "gone at the spot, alpha " .. tostring(a:GetAlpha()))
    map.px, map.py = 0.2, 0.2
    for _ = 1, 10 do stub.RunOnUpdate(a, 0.3) end
    T.near(ns.Arrow.Target().x, 0.1, 0.001, "the next spot")
    T.truthy(a:GetAlpha() > 0.9, "back once you leave")
end)

T.test("quest arrow: its spot stays put as you walk toward another spawn", function()
    local ns, _, map = load({ world = { quests = { KILL }, focus = 100 }, questie = DB, settings = { ["nav.arrow"] = true } })
    local a = ns.Arrow.Frame()
    for _ = 1, 5 do stub.RunOnUpdate(a, 0.3) end
    T.near(ns.Arrow.Target().x, 0.6, 0.001)
    map.px, map.py = 0.12, 0.12
    for _ = 1, 10 do stub.RunOnUpdate(a, 0.3) end
    T.near(ns.Arrow.Target().x, 0.6, 0.001, "still the first one")
end)


T.test("marker pin: never touches the map pin while the world map is open", function()
    local ns, _, map = load({ world = { quests = { KILL }, focus = 100 },
        settings = { ["nav.marker"] = true },
        before = function() onMap(); CreateFrame("Frame", "WorldMapFrame", UIParent) end })
    WorldMapFrame:Show()
    ns.Route.Refresh()
    T.isnil(map.waypoint, "no pin set with the map open")
    WorldMapFrame:Hide()
    stub.RunTimers()
    T.truthy(map.waypoint, "set once the map closes")
    T.near(map.waypoint.position.x, 0.4, 0.001)
    WorldMapFrame:Show()
    ns.Route.Follow(nil)
    T.truthy(map.waypoint, "not cleared with the map open")
    WorldMapFrame:Hide()
    stub.RunTimers()
    T.isnil(map.waypoint, "cleared once the map closes")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("plate kind: a mob your quest needs is a kill, in the accent", function()
    load({ world = { quests = { KILL } }, questie = DB, settings = {} })
    local kind, r, g, b = DaylightUI.QuestKindForUnit("Creature-0-1-2-3-7-0")
    T.eq(kind, "kill")
    local ar, ag, ab = DaylightUI.Style.Accent()
    T.eq(r, ar); T.eq(g, ag); T.eq(b, ab)
    T.isnil(DaylightUI.QuestKindForUnit("Creature-0-1-2-3-99-0"), "one no quest needs")
    T.isnil(DaylightUI.QuestKindForUnit("Player-1-0001"), "a player")
end)

-- GatherMate2 as its source has it: GatherMate2.Visible[kind] (the kinds it shows,
-- from its per-kind Show setting), FindNearbyNode iterating coord, nodeID within a
-- radius in yards and only nodes its filter (db.profile.filter[kind][nodeID]) lets
-- through, DecodeLoc, GetNameForNode, phasing.
local function gatherMate(g)
    local function encode(x, y) return math.floor(x * 10000 + 0.5) * 1000000 + math.floor(y * 10000 + 0.5) * 100 end
    local nodes = {}
    for _, n in ipairs(g.nodes) do
        nodes[n.kind] = nodes[n.kind] or {}
        nodes[n.kind][encode(n.x, n.y)] = n.id
    end
    local GM = {
        db_types = { "Herb Gathering", "Mining", "Fishing", "Treasure" },
        Visible = g.visible,
        phasing = {},
        db = { profile = { filter = g.filter } },
    }
    function GM:DecodeLoc(id) return math.floor(id / 1000000) / 10000, math.floor(id % 1000000 / 100) / 10000 end
    function GM:GetNameForNode(kind, id) return g.names[id] end
    function GM:FindNearbyNode(zone, x, y, kind, radius)
        local data = zone == 52 and nodes[kind] or {}
        local keys = {}
        for coord, id in pairs(data) do
            local nx, ny = GM:DecodeLoc(coord)
            local dx, dy = (nx - x) * 1000, (ny - y) * 1000
            if g.filter[kind][id] ~= false and dx * dx + dy * dy <= radius * radius then keys[#keys + 1] = coord end
        end
        local i = 0
        return function() i = i + 1; local c = keys[i]; if c then return c, data[c] end end
    end
    _G.GatherMate2 = GM
    stub.loadedAddOns["GatherMate2"] = true
end

-- Player at 50, 50 on a 1000 yard map. Peacebloom 50 yards east is filtered out
-- in GatherMate, Copper 60 yards north is a kind it doesn't show, Silverleaf 70
-- yards south is the one, and a Mageroyal far off is out of range.
local GATHER = {
    visible = { ["Herb Gathering"] = true, Mining = false },
    filter = { ["Herb Gathering"] = { [401] = false }, Mining = {} },
    names = { [401] = "Peacebloom", [402] = "Silverleaf", [403] = "Mageroyal", [201] = "Copper Vein" },
    nodes = {
        { kind = "Herb Gathering", id = 401, x = 0.55, y = 0.50 },
        { kind = "Herb Gathering", id = 402, x = 0.50, y = 0.57 },
        { kind = "Herb Gathering", id = 403, x = 0.90, y = 0.90 },
        { kind = "Mining", id = 201, x = 0.50, y = 0.44 },
    },
}

T.test("gathering nodes: the arrow points to the nearest node GatherMate shows, with its name", function()
    local ns = load({ world = { quests = {} }, settings = { ["nav.arrow"] = true, ["nav.arrowNodes"] = true },
        before = function() gatherMate(GATHER) end })
    local a = ns.Arrow.Frame()
    for _ = 1, 20 do stub.RunOnUpdate(a, 0.1) end
    local t = ns.Arrow.Target()
    T.truthy(t, "a node to point at")
    T.near(t.x, 0.50, 0.001, "Silverleaf, not the filtered Peacebloom or the hidden Copper")
    T.near(t.y, 0.57, 0.001)
    T.near(math.abs(turnOf(ns)), math.pi, 0.01, "facing north, the herb due south: straight down")
    T.eq(stub.Text(a.what), "Silverleaf")
    T.truthy(stub.Text(a.dist):find("70"), "70 yards, got " .. tostring(stub.Text(a.dist)))
    T.truthy(a:GetAlpha() > 0.9, "it shows")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("gathering nodes: a nearby node comes first, then the arrow goes back to the quest", function()
    local ns, _, map = load({ world = { quests = { KILL }, focus = 100 }, questie = DB,
        settings = { ["nav.arrow"] = true, ["nav.arrowNodes"] = true }, before = function() gatherMate(GATHER) end })
    local a = ns.Arrow.Frame()
    for _ = 1, 5 do stub.RunOnUpdate(a, 0.3) end
    T.near(ns.Arrow.Target().y, 0.57, 0.001, "the herb first")
    -- At the herb: the arrow leaves it and goes back to the wolf.
    map.px, map.py = 0.5, 0.567
    for _ = 1, 10 do stub.RunOnUpdate(a, 0.3) end
    T.near(ns.Arrow.Target().x, 0.6, 0.001, "the wolf again")
    T.truthy(a:GetAlpha() > 0.9, "it shows")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("gathering nodes: switched off, the arrow leads to the quest as before", function()
    local ns = load({ world = { quests = { KILL }, focus = 100 }, questie = DB,
        settings = { ["nav.arrow"] = true }, before = function() gatherMate(GATHER) end })
    local a = ns.Arrow.Frame()
    for _ = 1, 5 do stub.RunOnUpdate(a, 0.3) end
    T.near(ns.Arrow.Target().x, 0.6, 0.001, "the wolf, not the herb")
    T.eq(stub.Text(a.what) or "", "", "no node name")
end)

T.test("gathering nodes: without GatherMate the arrow leads to the quest, no error", function()
    local ns = load({ world = { quests = { KILL }, focus = 100 }, questie = DB,
        settings = { ["nav.arrow"] = true, ["nav.arrowNodes"] = true } })
    local a = ns.Arrow.Frame()
    for _ = 1, 5 do stub.RunOnUpdate(a, 0.3) end
    T.near(ns.Arrow.Target().x, 0.6, 0.001, "the wolf")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("gathering nodes: asleep with nothing near, a slow look wakes it when a node comes in range", function()
    local ns, _, map = load({ world = { quests = {} }, settings = { ["nav.arrow"] = true, ["nav.arrowNodes"] = true },
        before = function() gatherMate(GATHER); end })
    map.px, map.py = 0.2, 0.2
    local a = ns.Arrow.Frame()
    for _ = 1, 20 do stub.RunOnUpdate(a, 0.1) end
    T.isnil(ns.Arrow.Target(), "nothing in range")
    T.isnil(a:GetScript("OnUpdate"), "the arrow sleeps")
    map.px, map.py = 0.5, 0.52
    stub.RunTickers()
    T.truthy(a:GetScript("OnUpdate"), "awake again")
    for _ = 1, 20 do stub.RunOnUpdate(a, 0.1) end
    T.near(ns.Arrow.Target().y, 0.57, 0.001, "the herb")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- ---------------------------------------------------------------------
-- Speed: the player's spot, the marker's anchor, the plate kind
-- ---------------------------------------------------------------------

-- The arrow asks for the player's spot every frame. The game's map position is
-- a new table each read, so standing still only the plain world position is read.
T.test("quest arrow: standing still it doesn't read the map position every frame", function()
    local ns, _, map = load({ world = { quests = { KILL }, focus = 100 }, questie = DB, settings = { ["nav.arrow"] = true } })
    local reads = 0
    local read = C_Map.GetPlayerMapPosition
    C_Map.GetPlayerMapPosition = function(...) reads = reads + 1; return read(...) end
    local wx, wy = 100.5, 200.5
    _G.UnitPosition = function() return wx, wy, 0, 0 end
    local a = ns.Arrow.Frame()
    stub.RunOnUpdate(a, 0.016)
    reads = 0
    for _ = 1, 30 do stub.RunOnUpdate(a, 0.016) end
    T.eq(reads, 0, "standing still: no map position read")
    T.near(ns.Arrow.Target().x, 0.6, 0.001, "still pointing")
    -- Walking: the spot is read again at once.
    map.px, map.py, wx = 0.12, 0.12, 120.5
    stub.RunOnUpdate(a, 0.016)
    T.eq(reads, 1)
    local spotMap, x, y = ns.Data.PlayerSpot()
    T.eq(spotMap, 52); T.near(x, 0.12, 0.001); T.near(y, 0.12, 0.001)
    _G.UnitPosition = nil
end)

T.test("quest arrow: a spot the game guides to keeps its target table from pick to pick", function()
    local ns = load({ world = { quests = { KILL }, focus = 100 }, questie = DB, settings = { ["nav.arrow"] = true } })
    C_Navigation.GetNextWaypointForMap = function() return 0.3, 0.4 end
    ns.Arrow.Pick()
    local first = ns.Arrow.Target()
    T.near(first.x, 0.3, 0.001)
    for _ = 1, 3 do ns.Arrow.Pick() end
    T.eq(ns.Arrow.Target(), first, "the same spot: no new table each second")
    C_Navigation.GetNextWaypointForMap = function() return 0.5, 0.4 end
    ns.Arrow.Pick()
    T.truthy(ns.Arrow.Target() ~= first, "a new spot: a new table")
    T.near(first.x, 0.3, 0.001, "the old one is left as it was")
    C_Navigation.GetNextWaypointForMap = nil
end)

T.test("quest marker: a spot that doesn't move isn't anchored again every frame", function()
    local ns = load({})
    local f = ns.Nav.Frame()
    stub.RunOnUpdate(f, 0.016)
    local points = 0
    local setPoint = f.SetPoint
    f.SetPoint = function(...) points = points + 1; return setPoint(...) end
    for _ = 1, 20 do stub.RunOnUpdate(f, 0.016) end
    T.eq(points, 0, "the client's frame stood still: no new anchor")
    stub.RunOnUpdate(f, 0.016)
    f.SetPoint = nil
    local _, _, _, x, y = f:GetPoint()
    T.near(x, 400, 1); T.near(y, 300, 1)
end)

T.test("plate kind: many plates read the quest log once per change, and not at all when Questie answers", function()
    local ns = load({ world = { quests = { KILL } }, questie = DB, settings = {} })
    local walks = 0
    local getInfo = C_QuestLog.GetInfo
    C_QuestLog.GetInfo = function(i)
        if i == 1 then walks = walks + 1 end
        return getInfo(i)
    end
    for _ = 1, 10 do T.eq(DaylightUI.QuestKindForUnit("Creature-0-1-2-3-7-0"), "kill") end
    T.eq(walks, 1, "ten plates, one walk of the log")
    stub.FireEvent("QUEST_LOG_UPDATE")
    DaylightUI.QuestKindForUnit("Creature-0-1-2-3-7-0")
    T.eq(walks, 2, "walked again after the log changed")
    T.isnil(DaylightUI.QuestKindForUnit("Creature-0-1-2-3-99-0"), "one no quest needs")
    T.eq(walks, 2)
    local plateKind = ns.Bridge.PlateKind
    ns.Bridge.PlateKind = function() return "loot" end
    stub.FireEvent("QUEST_LOG_UPDATE")
    T.eq(DaylightUI.QuestKindForUnit("Creature-0-1-2-3-7-0"), "loot", "Questie's answer")
    T.eq(walks, 2, "QuestieDB not asked when Questie answered")
    ns.Bridge.PlateKind = plateKind
end)

-- 1.60.2 (PTR) refuses addons the client's navigation frame: every C_Navigation
-- call, measuring the frame, and the game marker's icon, arrow, distance and
-- border. However the refusal shows (an error, a secret spot, a missing table,
-- a forbidden piece), the player must keep a marker: Daylight UI's gives way to
-- the game's, quietly.
local function gaveWay(ns, what)
    T.eq(#stub.errors, 0, what .. ": " .. tostring(stub.errors[1]))
    T.eq(SuperTrackedFrame.Icon:GetAlpha(), 1, what .. ": the game's icon is left showing")
    T.eq(SuperTrackedFrame.DistanceText:GetAlpha(), 1, what .. ": the game's distance is left showing")
    local f = ns.Nav.Frame()
    T.falsy(f and f:IsShown(), what .. ": Daylight UI's marker is gone")
end

T.test("quest marker: a client that refuses its navigation calls gets the game's marker back", function()
    local ns = load({})
    for k in pairs(C_Navigation) do C_Navigation[k] = function() error("blocked") end end
    for _ = 1, 3 do stub.RunOnUpdate(ns.Nav.Frame(), 0.1) end
    gaveWay(ns, "refused calls")
    DaylightUI:Set("Quests", "nav.style", "pillar"); stub.RunTimers()
    gaveWay(ns, "a setting change after")
end)

T.test("quest marker: a client without C_Navigation never hides the game's marker", function()
    local ns = load({ before = function() C_Navigation = nil end })
    gaveWay(ns, "no C_Navigation")
end)

T.test("quest marker: a frame that can't be measured gives the game's marker back", function()
    local ns, nav = load({})
    nav.frame.GetCenter = function() error("blocked") end
    stub.RunOnUpdate(ns.Nav.Frame(), 0.1)
    gaveWay(ns, "GetCenter refused")
end)

T.test("quest marker: a secret spot gives the game's marker back", function()
    local ns, nav = load({})
    nav.frame.GetCenter = function() return stub.Secret(400), stub.Secret(300) end
    stub.RunOnUpdate(ns.Nav.Frame(), 0.1)
    gaveWay(ns, "secret spot")
end)

T.test("quest marker: forbidden game marker pieces are left alone", function()
    local ns = load({ settings = {}, before = function() end })
    for _, k in ipairs({ "Icon", "Arrow", "IconBorder", "DistanceText" }) do
        local p = SuperTrackedFrame[k]
        p.IsForbidden = function() return true end
        p.SetAlpha = function() error("forbidden") end
    end
    DaylightUI:Set("Quests", "nav.marker", true); stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.falsy(ns.Nav.Frame() and ns.Nav.Frame():IsShown(), "Daylight UI's marker is gone")
end)

T.test("quest focus: a refused priority quest call doesn't break the click", function()
    local ns = load({ settings = {} })
    local set = C_SuperTrack.SetSuperTrackedQuestID
    C_SuperTrack.SetSuperTrackedQuestID = function() error("blocked") end
    local ok, err = pcall(ns.Clicks.Focus, { id = 100 })
    T.truthy(ok, tostring(err))
    ok, err = pcall(ns.Journal.Do, "focus", { id = 100 })
    T.truthy(ok, tostring(err))
    C_SuperTrack.SetSuperTrackedQuestID = set
    stub.errors = {}
end)

-- The client can drop the priority the moment its quest is finished, with the
-- hand-in still to come. Nothing in the game's own Lua does it.
local function drop()
    QW.state.focus = 0
    stub.FireEvent("SUPER_TRACKING_CHANGED")
end
local function finish(id, on)
    for _, q in ipairs(QW.state.quests) do if q.id == id then q.complete = on ~= false end end
    stub.FireEvent("QUEST_LOG_UPDATE")
end
local function later() for _ = 1, 3 do stub.RunTimers() end end
local function following(more)
    local spec = { world = { quests = { KILL, QW.quest(200, "Stew") }, focus = 100 }, settings = {} }
    for k, v in pairs(more or {}) do spec[k] = v end
    local ns, nav, map = load(spec)
    stub.FireEvent("SUPER_TRACKING_CHANGED"); later()
    return ns, nav, map
end

T.test("finished priority: dropped as it finishes, it comes back", function()
    following()
    finish(100); drop(); later()
    T.eq(QW.state.focus, 100, "finished, then dropped")
    following()
    drop(); later()
    T.eq(QW.state.focus, 0, "not finished yet")
    stub.Advance(1)
    finish(100); later()
    T.eq(QW.state.focus, 100, "dropped, then finished")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("finished priority: comes back in a fight and without an event for the drop", function()
    following()
    stub.combat = true
    QW.state.focus = 0
    finish(100); later()
    stub.combat = false
    T.eq(QW.state.focus, 100)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("finished priority: what the player does with it stands", function()
    local ns = following()
    finish(100); later()
    ns.Clicks.Focus({ id = 100 })
    stub.FireEvent("SUPER_TRACKING_CHANGED"); later()
    T.eq(QW.state.focus, 0, "cleared on its icon")

    ns = following()
    finish(100); later()
    ns.Journal.Do("focus", { id = 100 })
    stub.FireEvent("SUPER_TRACKING_CHANGED"); later()
    T.eq(QW.state.focus, 0, "cleared in the quest log")

    following()
    finish(100); later()
    C_QuestLog.RemoveQuestWatch(100)
    stub.FireEvent("QUEST_WATCH_LIST_CHANGED", 100, false)
    drop(); later()
    T.eq(QW.state.focus, 0, "untracked")

    following()
    finish(100); later()
    stub.FireEvent("QUEST_TURNED_IN", 100, 0, 0)
    drop(); later()
    T.eq(QW.state.focus, 0, "handed in at once")

    following()
    finish(100)
    QW.state.focus = 200
    stub.FireEvent("SUPER_TRACKING_CHANGED"); later()
    T.eq(QW.state.focus, 200, "another quest picked")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("finished priority: a map pin being followed stays followed", function()
    following()
    C_SuperTrack.IsSuperTrackingAnything = function() return true end
    finish(100); drop(); later()
    T.eq(QW.state.focus, 0)
end)

T.test("finished priority: a drop long after it finished is left alone", function()
    following()
    finish(100); later()
    stub.Advance(60)
    drop(); later()
    finish(100); later()
    T.eq(QW.state.focus, 0)
end)

T.test("finished priority: waits for an open map to close", function()
    following()
    local shown, shut = true, nil
    local before = _G.WorldMapFrame
    _G.WorldMapFrame = { IsShown = function() return shown end, HookScript = function(_, _, fn) shut = fn end }
    finish(100); drop(); later()
    T.eq(QW.state.focus, 0, "map open")
    T.truthy(shut, "listens for the map closing")
    stub.Advance(30)
    shown = false; shut(); later()
    T.eq(QW.state.focus, 100, "map closed")
    _G.WorldMapFrame = before
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("finished priority: a client that keeps refusing isn't asked forever", function()
    following()
    local asked = 0
    C_SuperTrack.SetSuperTrackedQuestID = function() asked = asked + 1 end
    finish(100); drop()
    for _ = 1, 20 do finish(100); drop(); later() end
    T.truthy(asked >= 1 and asked <= 3, "asked " .. asked)
end)
