local stub = require("stub")

-- The flight timer (QoL/Flight.lua): a banner while on a flight path, with the
-- time left from your own earlier flights or the game's path lengths.

local onTaxi, taken, mapNodes, hops, earlyAsked, mapHere

-- A flight master in Stormwind (slot 1, node 2) with Ironforge (slot 2, node 6)
-- and Menethil Harbor (slot 3, node 7, by way of Ironforge) reachable.
-- ids = false means a client without C_TaxiMap (names only).
local function world(ids)
    onTaxi, taken, earlyAsked, mapHere = false, {}, 0, 1453
    _G.C_Map = _G.C_Map or {}
    _G.C_Map.GetBestMapForUnit = function(unit) if unit == "player" then return mapHere end end
    mapNodes = {
        { slotIndex = 1, nodeID = 2, name = "Stormwind, Elwynn", state = 0 },
        { slotIndex = 2, nodeID = 6, name = "Ironforge, Dun Morogh", state = 1 },
        { slotIndex = 3, nodeID = 7, name = "Menethil Harbor, Wetlands", state = 1 },
    }
    -- Each slot's hops as { from slot, to slot }, like the flight master's map.
    hops = { [2] = { { 1, 2 } }, [3] = { { 1, 2 }, { 2, 3 } } }
    _G.GetNumRoutes = function(slot) return hops[slot] and #hops[slot] or 0 end
    _G.TaxiGetNodeSlot = function(slot, i, source)
        local h = hops[slot] and hops[slot][i]
        return h and (source and h[1] or h[2])
    end
    _G.UnitOnTaxi = function(unit) return unit == "player" and onTaxi end
    _G.TakeTaxiNode = function(slot) taken[#taken + 1] = slot end
    _G.TaxiRequestEarlyLanding = function() earlyAsked = earlyAsked + 1 end
    _G.NumTaxiNodes = function() return #mapNodes end
    _G.TaxiNodeName = function(i) return mapNodes[i] and mapNodes[i].name end
    _G.TaxiNodeGetType = function(i) return mapNodes[i] and (mapNodes[i].state == 0 and "CURRENT" or "REACHABLE") end
    _G.GetTaxiMapID = function() return 1415 end
    if ids == false then
        _G.C_TaxiMap = nil
    else
        _G.C_TaxiMap = { GetAllTaxiNodes = function(mapID)
            T.eq(mapID, 1415, "asks for the taxi map's id")
            return mapNodes
        end }
    end
end

local function login(ids, flightTimer)
    stub.Load({ qol = true, before = function() world(ids) end })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    if flightTimer ~= nil then DaylightUI:Set("QoL", "flightTimer", flightTimer) end
    return stub.qol.Flight
end

local function settle()
    local d = DaylightUI.Motion.Driver()
    for _ = 1, 60 do
        if not (d and d:GetScript("OnUpdate")) then return end
        stub.RunOnUpdate(d, 1 / 60)
    end
end

local function bar() return _G.DaylightUIFlightTimer end
local function shown() local h = bar(); return h ~= nil and h:IsShown() end

-- No path times from the game's table: every route is one you have to fly first.
local function noPaths() stub.qol.FlightPaths = {} end

-- Opens the map, picks Ironforge (or another slot) and takes off.
local function fly(F, slot)
    slot = slot or 2
    stub.FireEvent("TAXIMAP_OPENED", 1)
    TakeTaxiNode(slot)
    T.eq(taken[#taken], slot, "the game's TakeTaxiNode still runs")
    onTaxi = true
    F.Tick()
end

local function land(F)
    onTaxi = false
    F.Tick()
    settle()
end

local function welcome() return _G.DaylightUIFlightWelcome end
local function welcomed() local w = welcome(); return w ~= nil and w:IsShown() end

-- After the welcome has held, it fades away.
local function leave()
    stub.RunTimers()
    settle()
end

T.test("flight: on by default, the option is on its own page", function()
    login()
    T.eq(DaylightUI:Get("QoL", "flightTimer"), true)
    local page = DaylightUI.Options.GetPage("QoL.flight")
    local found = false
    for _, g in ipairs(page.groups) do
        for _, item in ipairs(g.items) do if item.key == "flightTimer" then found = true end end
    end
    T.truthy(found, "the toggle is on the page")
end)

T.test("flight: a route with no time anywhere counts up, then is learned on landing", function()
    local F = login()
    noPaths()
    fly(F)
    settle()
    T.truthy(shown(), "the banner is up")
    local box = bar().f
    T.eq(box.name:GetText(), "Ironforge", "destination, short name")
    T.eq(box.from:GetText(), "Stormwind", "where from, short name")
    T.eq(box.time:GetText(), "0:00", "no Learning word, just the clock")
    stub.Advance(83)
    F.Tick()
    T.eq(box.time:GetText(), "1:23")
    land(F)
    T.falsy(shown(), "the banner glides out on landing")
    T.truthy(welcomed(), "the welcome comes in")
    T.eq(welcome().name:GetText(), "Ironforge", "with the destination")
    leave()
    T.falsy(welcomed(), "then fades away")
    T.eq(F.Routes()["2>6"], 83, "the route's time, keyed by the two node ids")
    T.isnil(DaylightUI.DB.Character().flight, "the in-flight note is cleared")
end)

T.test("flight: a first flight counts down from the game's path length", function()
    local F = login()
    stub.qol.FlightPaths = { ["2>6"] = 60, ["7>6"] = 40 }
    fly(F, 3)
    local box = bar().f
    T.eq(box.name:GetText(), "Menethil Harbor")
    T.eq(box.time:GetText(), "1:40", "both legs added up, the second known only the other way")
    T.truthy(box.stops[1] and box.stops[1]:IsShown(), "a dot for the stop at Ironforge")
    T.near(select(4, box.stops[1]:GetPoint(1)), 0.6 * F.WIDTH, 0.01, "at its share of the way")
    stub.Advance(70)
    F.Tick()
    T.eq(box.time:GetText(), "0:30")
    stub.Advance(20)
    land(F)
    T.eq(F.Routes()["2>7"], 90, "your own time is learned all the same")
    leave()
    fly(F, 3)
    T.eq(box.time:GetText(), "1:30", "and beats the path's guess next time")
end)

T.test("flight: pointing at a stop's dot names it", function()
    local F = login()
    stub.qol.FlightPaths = { ["2>6"] = 60, ["7>6"] = 40 }
    fly(F, 3)
    settle()
    local tip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
    _G.GameTooltip = tip
    function tip:SetOwner(o) self.__owner = o end
    function tip:IsOwned(o) return self.__owner == o end
    local hit = bar().f.stops[1].hit
    T.truthy(hit and hit:IsShown(), "the dot takes the mouse")
    local Tips, title = DaylightUI.Tips
    local was = Tips.Title
    Tips.Title = function(text, ...) title = text return was(text, ...) end
    T.eq(hit:IsMouseClickEnabled(), false, "a click goes through to the world")
    hit:GetScript("OnEnter")(hit)
    Tips.Title = was
    T.truthy(GameTooltip:IsShown() and GameTooltip:IsOwned(hit), "a tooltip at once, over the dot")
    T.eq(title, "Ironforge", "with the stop's name")
    hit:GetScript("OnLeave")(hit)
    T.falsy(GameTooltip:IsShown(), "gone with the mouse")
end)

T.test("flight: the land-early button heads for the next stop", function()
    local F = login()
    stub.qol.FlightPaths = { ["2>6"] = 60, ["7>6"] = 40 }
    fly(F, 3)
    settle()
    local box = bar().f
    T.truthy(box.leave:IsShown(), "shown with a stop ahead")
    T.eq(F.LeaveTip(), "Get off at Ironforge", "its tooltip names the next stop")
    stub.Advance(20)
    F.Tick()
    box.leave:GetScript("OnClick")(box.leave, "LeftButton")
    T.eq(earlyAsked, 1, "asks the game to land early")
    T.eq(box.name:GetText(), "Ironforge", "now flying to the stop")
    T.eq(box.time:GetText(), "0:40", "the time left to it")
    settle()
    T.falsy(box.leave:IsShown(), "gone once asked")
    land(F)
    T.isnil(F.Routes()["2>7"], "not learned")
    T.falsy(welcomed(), "no welcome to the old destination")
    leave()
    fly(F, 2)
    settle()
    T.falsy(box.leave:IsShown(), "a direct flight has no stop to land at")
end)

T.test("flight: the shipped path table covers Stormwind to Ironforge", function()
    local F = login()
    fly(F)
    T.eq(bar().f.time:GetText(), F.FormatTime(stub.qol.FlightPaths["2>6"]))
end)

T.test("flight: a learned route shows the time left and fills as you fly", function()
    local F = login()
    noPaths()
    F.Routes()["2>6"] = 100
    fly(F)
    local box = bar().f
    T.eq(box.time:GetText(), "1:40")
    stub.Advance(40)
    F.Tick()
    T.eq(box.time:GetText(), "1:00")
    T.near(select(1, box.time:GetTextColor()), (DaylightUI.Style.Pop()), 0.001, "the time in the accent")
    stub.Advance(55)
    F.Tick()
    T.near(select(1, box.time:GetTextColor()), DaylightUI.Style.INK.WARN[1], 0.001, "under 10 s: amber")
    stub.Advance(-55)
    F.Tick()
    T.near(select(1, box.time:GetTextColor()), (DaylightUI.Style.Pop()), 0.001, "back to the accent")
    T.near(box.bar:GetValue(), 0.4, 0.001, "two fifths of the way")
    stub.Advance(65)
    F.Tick()
    T.eq(box.time:GetText(), "Almost there", "past the learned time")
    land(F)
    T.eq(F.Routes()["2>6"], 105, "the newest flight's time replaces the old one")
end)

-- A Horde flight master in Undercity (node 11) with Tarren Mill (node 13) and
-- Kargath (node 21, a direct path of its own) reachable.
local function undercity()
    mapNodes = {
        { slotIndex = 1, nodeID = 11, name = "Undercity, Tirisfal", state = 0 },
        { slotIndex = 2, nodeID = 13, name = "Tarren Mill, Hillsbrad", state = 1 },
        { slotIndex = 3, nodeID = 21, name = "Kargath, Badlands", state = 1 },
    }
    hops = { [2] = { { 1, 2 } }, [3] = { { 1, 3 } } }
end

T.test("flight: a learned time far under the path's doesn't end the flight early", function()
    local F = login()
    undercity()
    local path = stub.qol.FlightPaths["11>21"]
    T.truthy(path and path > 400, "the shipped table has Undercity to Kargath")
    -- An earlier flight saved about the time to Tarren Mill as the whole route.
    F.Routes()["11>21"] = 141
    fly(F, 3)
    local box = bar().f
    T.eq(box.name:GetText(), "Kargath")
    T.eq(box.time:GetText(), F.FormatTime(path), "counts down from the path, not the bad time")
    stub.Advance(131)   -- over the water by Tarren Mill
    F.Tick()
    T.eq(box.time:GetText(), F.FormatTime(path - 131), "minutes left, not 0:10")
    T.truthy(box.bar:GetValue() < 0.3, "the line isn't nearly full")
end)

T.test("flight: a flight cut far short of the path isn't learned", function()
    local F = login()
    undercity()
    fly(F, 3)
    stub.Advance(141)   -- off at Tarren Mill without the land-early call being seen
    land(F)
    T.isnil(F.Routes()["11>21"], "not saved as the route's time")
    leave()
    local path = stub.qol.FlightPaths["11>21"]
    fly(F, 3)
    stub.Advance(path - 3)
    land(F)
    T.eq(F.Routes()["11>21"], path - 3, "a whole flight still is")
end)

T.test("flight: running past the learned time hands over to the path's", function()
    local F = login()
    undercity()
    local path = stub.qol.FlightPaths["11>21"]
    F.Routes()["11>21"] = path - 60   -- close enough to trust
    fly(F, 3)
    local box = bar().f
    T.eq(box.time:GetText(), F.FormatTime(path - 60), "your own time first")
    stub.Advance(path - 40)
    F.Tick()
    T.eq(box.time:GetText(), F.FormatTime(40), "still flying: the path's time left, not Almost there")
end)

-- A client without the map's hop functions: the route's stops aren't known.
local function noHops()
    _G.GetNumRoutes = nil
    _G.TaxiGetNodeSlot = nil
end

T.test("flight: a route with no direct path is timed over the paths that join it", function()
    local F = login()
    noHops()
    stub.qol.FlightPaths = { ["2>6"] = 60, ["7>6"] = 300 }
    -- An earlier flight cut short at Ironforge saved about a fifth of the route.
    F.Routes()["2>7"] = 62
    fly(F, 3)
    local box = bar().f
    T.eq(box.time:GetText(), F.FormatTime(360), "the joined paths' time, not the cut-short one")
    stub.Advance(60)
    land(F)
    T.eq(F.Routes()["2>7"], 62, "a flight landing at the first stop isn't learned either")
end)

T.test("flight: without the map's stops, a whole flight longer than the paths is trusted", function()
    local F = login()
    noHops()
    stub.qol.FlightPaths = { ["2>6"] = 60 }
    fly(F)
    stub.Advance(360)   -- the game flew the long way round, over points the map didn't name
    land(F)
    T.eq(F.Routes()["2>6"], 360, "learned")
    leave()
    fly(F)
    T.eq(bar().f.time:GetText(), F.FormatTime(360), "and counted down from next time, not from 1:00")
    stub.Advance(300)
    F.Tick()
    T.eq(bar().f.time:GetText(), F.FormatTime(60), "minutes still shown as minutes")
end)

T.test("flight: a time learned over a longer way isn't used once the map flies a short one", function()
    local F = login()
    -- Menethil Harbor by way of Ironforge: six minutes, learned on landing.
    stub.qol.FlightPaths = { ["2>6"] = 60, ["6>7"] = 300, ["2>7"] = 20 }
    fly(F, 3)
    stub.Advance(360)
    land(F)
    T.eq(F.Routes()["2>7"], 360, "the long way's time is learned")
    leave()
    -- A new point learned: the map now flies straight there, twenty seconds.
    hops[3] = { { 1, 3 } }
    fly(F, 3)
    local box = bar().f
    T.eq(box.time:GetText(), "0:20", "the map's own route, not 6:00")
    stub.Advance(20)
    land(F)
    T.eq(F.Routes()["2>7"], 20, "the short way's time replaces it")
end)

T.test("flight: a saved time far over the route's path is not counted down from", function()
    local F = login()
    undercity()
    local path = stub.qol.FlightPaths["11>21"]
    -- Saved by an older release, which trusted any longer time.
    F.Routes()["11>21"] = path * 3
    fly(F, 3)
    local box = bar().f
    T.eq(box.time:GetText(), F.FormatTime(path), "the path's time, not minutes too many")
    stub.Advance(path)
    land(F)
    T.eq(F.Routes()["11>21"], path, "the real flight fixes the saved time")
end)

T.test("flight: a route the path table has wrong is learned once two flights agree", function()
    local F = login()
    stub.qol.FlightPaths = { ["2>6"] = 60 }
    fly(F)
    stub.Advance(360)
    land(F)
    leave()
    T.isnil(F.Routes()["2>6"], "one flight far off the map's own route isn't trusted yet")
    fly(F)
    T.eq(bar().f.time:GetText(), "1:00", "still the path's time")
    stub.Advance(350)
    land(F)
    leave()
    fly(F)
    T.eq(bar().f.time:GetText(), F.FormatTime(350), "two flights that agree beat the table")
    stub.Advance(355)
    land(F)
    leave()
    fly(F)
    T.eq(bar().f.time:GetText(), F.FormatTime(355), "the newest of them")
    stub.Advance(62)
    land(F)
    leave()
    fly(F)
    T.eq(bar().f.time:GetText(), "1:02", "a flight that fits the path again wins")
end)

T.test("flight: times that agreed against the table only count over that same route", function()
    local F = login()
    stub.qol.FlightPaths = { ["2>6"] = 60, ["2>7"] = 10, ["7>6"] = 10 }
    F.Doubts()["2>6"] = { t = 350, n = 2, g = 60 }
    fly(F)
    T.eq(bar().f.time:GetText(), "5:50", "two flights over this route agreed")
    stub.Advance(1)
    TaxiRequestEarlyLanding()
    land(F)
    leave()
    -- A new point: the map now flies by way of Menethil Harbor, twenty seconds.
    hops[2] = { { 1, 3 }, { 3, 2 } }
    fly(F)
    T.eq(bar().f.time:GetText(), "0:20", "the new route's time, not the old one's")
end)

T.test("flight: a /reload mid-flight keeps checking against the map's route", function()
    local F = login()
    stub.qol.FlightPaths = { ["2>6"] = 60 }
    fly(F)
    local s = {}
    for k, v in pairs(DaylightUI.DB.Character().flight) do s[k] = v end
    -- A /reload ten seconds in: the flight is read back from what was saved.
    F = login()
    stub.qol.FlightPaths = { ["2>6"] = 60 }
    s.wall = time() - 10
    DaylightUI.DB.Character().flight = s
    onTaxi = true
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    settle()
    T.truthy(shown(), "carried on")
    T.eq(s.sure, true, "the saved flight says its guess is the map's own route")
    stub.Advance(350)
    land(F)
    T.isnil(F.Routes()["2>6"], "a time far over the map's route isn't learned after a /reload either")
end)

T.test("flight: without the client's flight point list, names are the key", function()
    local F = login(false)
    noPaths()
    fly(F)
    stub.Advance(30)
    land(F)
    T.eq(F.Routes()["Stormwind, Elwynn>Ironforge, Dun Morogh"], 30)
end)

T.test("flight: a map opened before the client has its points still learns the route", function()
    local F = login()
    noPaths()
    local later = mapNodes
    mapNodes = {}
    stub.FireEvent("TAXIMAP_OPENED", 1)
    mapNodes = later
    TakeTaxiNode(2)
    onTaxi = true
    F.Tick()
    stub.Advance(40)
    land(F)
    T.eq(F.Routes()["2>6"], 40, "read again at the pick: from and to known")
end)

T.test("flight: a route flown only the other way counts down from that time", function()
    local F = login()
    noPaths()
    F.Routes()["6>2"] = 90
    fly(F)
    T.eq(bar().f.time:GetText(), "1:30", "the way back's time")
    stub.Advance(95)
    land(F)
    T.eq(F.Routes()["2>6"], 95, "this way is learned on landing")
    T.eq(F.Routes()["6>2"], 90, "the way back keeps its own")
end)

T.test("flight: a flight carried on after a login isn't learned", function()
    local F = login()
    DaylightUI.DB.Character().flight = { key = "2>6", name = "Ironforge", wall = time() - 30 }
    onTaxi = true
    F.Resume()
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    T.truthy(shown(), "still shown")
    stub.Advance(20)
    land(F)
    T.isnil(F.Routes()["2>6"], "the time logged out isn't flying")
end)

T.test("flight: an early landing and a hiccup aren't learned", function()
    local F = login()
    fly(F)
    stub.Advance(30)
    TaxiRequestEarlyLanding()
    land(F)
    T.isnil(F.Routes()["2>6"], "asked to land early")
    fly(F)
    stub.Advance(2)
    land(F)
    T.isnil(F.Routes()["2>6"], "too short to be a route")
end)

T.test("flight: no take-off within the wait drops the pick", function()
    local F = login()
    stub.FireEvent("TAXIMAP_OPENED", 1)
    TakeTaxiNode(2)
    stub.Advance(F.START_WAIT + 1)
    F.Tick()
    onTaxi = true
    F.Tick()
    T.falsy(shown(), "a later taxi ride without a pick shows nothing")
end)

-- The druids' flight out of Nighthaven starts from the flight master's words,
-- not his map: no TakeTaxiNode, no TAXIMAP_OPENED. Taking it closes the talk
-- and takes control away; the taxi flag can come a moment after either.
local function inMoonglade(faction)
    mapHere = 1450
    stub.units.player = stub.units.player or { name = "Tester", isPlayer = true }
    stub.units.player.faction = faction
end

T.test("flight: the druid flight from Nighthaven to Thunder Bluff shows the timer", function()
    local F = login()
    inMoonglade("Horde")
    stub.FireEvent("GOSSIP_CLOSED", false)
    stub.FireEvent("PLAYER_CONTROL_LOST")
    F.Tick()
    T.falsy(shown(), "nothing until the taxi flag is on")
    onTaxi = true
    F.Tick()
    settle()
    T.truthy(shown(), "the banner is up for a flight started by talking")
    local box = bar().f
    T.eq(box.name:GetText(), "Thunder Bluff", "the destination is known without the map")
    T.eq(box.from:GetText(), "Nighthaven", "and where it left from")
    T.eq(box.time:GetText(), "9:04", "counts down from the game's own path length")
    stub.Advance(530)
    land(F)
    T.truthy(welcomed(), "welcomed on landing")
    T.eq(welcome().name:GetText(), "Thunder Bluff")
    T.eq(F.Routes()["63>22"], 530, "the flight is learned like any other route")
    leave()
end)

T.test("flight: the Alliance druid flight from Nighthaven heads for Rut'theran Village", function()
    local F = login()
    inMoonglade("Alliance")
    -- Only the control event this time, with the taxi flag already on.
    onTaxi = true
    stub.FireEvent("PLAYER_CONTROL_LOST")
    F.Tick()
    settle()
    T.truthy(shown(), "the banner is up")
    T.eq(bar().f.name:GetText(), "Rut'theran Village")
    T.eq(bar().f.time:GetText(), "2:32")
end)

T.test("flight: the druid flight is caught from the talk closing alone", function()
    local F = login()
    inMoonglade("Horde")
    stub.FireEvent("GOSSIP_CLOSED", false)
    stub.Advance(1)
    F.Tick()
    onTaxi = true
    F.Tick()
    T.truthy(shown(), "no control event needed")
    T.eq(bar().f.name:GetText(), "Thunder Bluff")
end)

T.test("flight: a stun in Moonglade shows nothing and stops watching", function()
    local F = login()
    inMoonglade("Horde")
    stub.FireEvent("PLAYER_CONTROL_LOST")
    F.Tick()
    stub.Advance(F.START_WAIT + 1)
    F.Tick()
    onTaxi = true
    F.Tick()
    T.falsy(shown(), "a taxi much later isn't taken for the druid flight")
end)

T.test("flight: the flight master's map in Moonglade still names the picked point", function()
    local F = login()
    inMoonglade("Horde")
    stub.FireEvent("TAXIMAP_OPENED", 1)
    TakeTaxiNode(2)
    stub.FireEvent("PLAYER_CONTROL_LOST")
    onTaxi = true
    F.Tick()
    T.truthy(shown())
    T.eq(bar().f.name:GetText(), "Ironforge", "the map's pick wins over the druid flight")
end)

T.test("flight: elsewhere a taxi without a pick still shows nothing", function()
    local F = login()
    inMoonglade("Horde")
    mapHere = 1453
    stub.FireEvent("GOSSIP_CLOSED", false)
    stub.FireEvent("PLAYER_CONTROL_LOST")
    onTaxi = true
    F.Tick()
    T.falsy(shown())
end)

T.test("flight: switched off, nothing shows and nothing is learned", function()
    local F = login(nil, false)
    fly(F)
    T.falsy(shown())
    stub.Advance(30)
    land(F)
    T.isnil(F.Routes()["2>6"])
end)

T.test("flight: switching it off mid-flight glides the bar out", function()
    local F = login()
    fly(F)
    settle()
    T.truthy(shown())
    DaylightUI:Set("QoL", "flightTimer", false)
    settle()
    T.falsy(shown())
end)

T.test("flight: a /reload mid-flight carries on from the take-off", function()
    local F = login()
    F.Routes()["2>6"] = 100
    DaylightUI.DB.Character().flight = { key = "2>6", name = "Ironforge, Dun Morogh", wall = time() - 30 }
    onTaxi = true
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    settle()
    T.truthy(shown())
    T.eq(bar().f.time:GetText(), "1:10")
end)

T.test("flight: a saved flight is dropped when you're no longer on a taxi", function()
    local F = login()
    DaylightUI.DB.Character().flight = { key = "2>6", name = "Ironforge", wall = time() - 30 }
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    T.falsy(shown())
    T.truthy(DaylightUI.DB.Character().flight, "waits a moment for the taxi flag")
    stub.Advance(F.RESUME_WAIT + 1)
    F.Tick()
    T.falsy(shown())
    T.isnil(DaylightUI.DB.Character().flight, "no taxi came: dropped")
end)

-- A real login: the saved flight is there before the addon loads, and the
-- client sets the taxi flag a moment after entering the world.
local function loginInFlight(savedFlight)
    stub.Load({ qol = true, login = false, before = function() world() end })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    DaylightUI.DB.Character().flight = savedFlight
    stub.FireEvent("PLAYER_LOGIN")
    if DaylightUI.Fade then DaylightUI.Fade.SkipIntro() end
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    return stub.qol.Flight
end

T.test("flight: logging back in mid-flight brings the timer back once the taxi flag comes", function()
    local F = loginInFlight({ key = "2>6", name = "Ironforge, Dun Morogh", from = "Stormwind, Elwynn",
                              wall = time() - 40, seen = time() - 30 })
    T.truthy(DaylightUI.DB.Character().flight, "the saved flight outlives the moment before the taxi flag")
    onTaxi = true
    F.Tick()
    settle()
    T.truthy(shown(), "the timer is back")
    T.eq(bar().f.name:GetText(), "Ironforge")
    stub.Advance(5)
    land(F)
    T.falsy(shown(), "gone on landing")
    T.isnil(DaylightUI.DB.Character().flight, "and the saved flight with it")
    T.isnil(F.Routes()["2>6"], "a flight over a logout isn't learned")
end)

T.test("flight: after a logout the time left counts from where the flight was last seen", function()
    -- Ten seconds flown, then two minutes logged out: 90 of 100 s left.
    local F = loginInFlight({ key = "2>6", name = "Ironforge, Dun Morogh", wall = time() - 130,
                              seen = time() - 120 })
    F.Routes()["2>6"] = 100
    onTaxi = true
    F.Tick()
    settle()
    T.truthy(shown())
    T.eq(bar().f.time:GetText(), "1:30", "the time logged out isn't counted as flown")
end)

T.test("flight: a flight seen last over an hour ago still comes back at login", function()
    local F = loginInFlight({ key = "2>6", name = "Ironforge, Dun Morogh", wall = time() - 7210,
                              seen = time() - 7200 })
    F.Routes()["2>6"] = 100
    onTaxi = true
    F.Tick()
    settle()
    T.truthy(shown())
    T.eq(bar().f.time:GetText(), "1:30")
end)

T.test("flight: the saved flight keeps its last-seen time while flying", function()
    local F = login()
    fly(F)
    stub.Advance(3)
    F.Tick()
    T.eq(DaylightUI.DB.Character().flight.seen, time(), "written as it flies, for a logout")
end)

T.test("flight: a new pick while a saved flight waits for the taxi is the one shown", function()
    local F = loginInFlight({ key = "2>7", name = "Menethil Harbor, Wetlands", wall = time() - 40,
                              seen = time() - 30 })
    fly(F, 2)
    settle()
    T.truthy(shown())
    T.eq(bar().f.name:GetText(), "Ironforge", "the new flight, not the old saved one")
end)

T.test("flight: test mode shows a sample, and it has a mover", function()
    login()
    T.truthy(DaylightUI.Movers.Get("qol.flight"), "movable")
    DaylightUI.SetTestMode(true)
    settle()
    T.truthy(shown(), "sample in test mode")
    T.eq(bar().f.name:GetText(), "Stormwind")
    DaylightUI.SetTestMode(false)
    settle()
    T.falsy(shown(), "gone with test mode")
end)

T.test("flight: an early landing has no welcome", function()
    local F = login()
    fly(F)
    settle()
    stub.Advance(30)
    TaxiRequestEarlyLanding()
    land(F)
    T.falsy(shown())
    T.falsy(welcomed())
end)

T.test("flight: the welcome slides up into place and the zone title waits for it", function()
    local F = login()
    local Z = stub.qol.ZoneTitle
    fly(F)
    stub.Advance(30)
    land(F)
    local w = welcome()
    T.near(select(5, w.body:GetPoint(1)), 0, 0.01, "slid up to its place")
    T.near(w.body:GetAlpha(), 1, 0.01, "faded in")
    T.truthy(F.Welcoming())
    _G.GetZoneText = function() return "Ironforge" end
    _G.GetSubZoneText = function() return "" end
    stub.FireEvent("ZONE_CHANGED_NEW_AREA")
    T.falsy(Z.Showing(), "the zone title waits")
    leave()
    T.falsy(welcomed())
    T.truthy(Z.Showing(), "and plays once the welcome has gone")
end)

T.test("flight: a level-up sends the welcome away", function()
    local F = login()
    F.PreviewWelcome()
    T.truthy(welcomed())
    stub.qol.LevelUp.Play(10, 1, 1, 0)
    settle()
    T.falsy(welcomed())
end)

T.test("flight: the line moves on every frame in the air, the text on the tick", function()
    local F = login()
    noPaths()
    F.Routes()["2>6"] = 100
    fly(F)
    local box = bar().f
    T.near(box.bar:GetValue(), 0, 0.0001)
    stub.Advance(0.5)
    F.Step(0.01)
    T.near(box.bar:GetValue(), 0.005, 0.0001, "half a second along, between ticks")
    T.eq(box.time:GetText(), "1:40", "the time waits for the tick")
    T.near(select(4, box.head:GetPoint(1)), 0.005 * F.WIDTH, 0.0001, "the light at the exact spot, between pixels")
    T.near(select(4, box.spark:GetPoint(1)), 0.005 * F.WIDTH, 0.0001)
    F.Step(F.TICK)
    T.eq(box.time:GetText(), "1:40", "rounded to the second")
end)

T.test("flight: each piece turned off gives its room back", function()
    login()
    DaylightUI.SetTestMode(true)
    settle()
    local f = bar().f
    local full = bar():GetHeight()
    DaylightUI:Set("QoL", "flightLabel", false)
    T.falsy(f.label:IsShown(), "no Flying to")
    T.truthy(bar():GetHeight() < full, "shorter without it")
    DaylightUI:Set("QoL", "flightLine", false)
    T.falsy(f.bar:IsShown(), "no route line")
    T.falsy(f.head:IsShown(), "and no light")
    DaylightUI:Set("QoL", "flightFrom", false)
    DaylightUI:Set("QoL", "flightTime", false)
    T.falsy(f.from:IsShown())
    T.falsy(f.time:IsShown())
    T.truthy(f.name:IsShown(), "the destination stays")
    DaylightUI.SetTestMode(false)
end)

T.test("flight: width, sizes and the box follow their settings", function()
    login()
    DaylightUI.SetTestMode(true)
    settle()
    DaylightUI:Set("QoL", "flightWidth", 440)
    T.eq(bar():GetWidth(), 440)
    local f = bar().f
    T.near(select(4, f.stops[1]:GetPoint(1)), stub.qol.Flight.SAMPLE.stops[1] * 440, 0.01, "the stop moves with the width")
    local tall = bar():GetHeight()
    DaylightUI:Set("QoL", "flightNameSize", 30)
    T.eq(bar():GetHeight(), tall + 8, "a bigger name makes room for itself")
    DaylightUI:Set("QoL", "flightAccentLine", false)
    T.falsy(f.box.topLine:IsShown(), "no accent line")
    DaylightUI:Set("QoL", "flightBack", false)
    DaylightUI:Set("QoL", "flightFrame.global", false)
    DaylightUI:Set("QoL", "flightFrame.borderAlpha", 0)
    T.truthy(f.name:IsShown(), "the text without a box")
    DaylightUI.SetTestMode(false)
end)

T.test("flight: the welcome can be switched off and has its own handle", function()
    local F = login()
    F.PreviewWelcome()
    T.truthy(DaylightUI.Movers.Get("qol.welcome"), "movable in unlock mode")
    leave()
    DaylightUI:Set("QoL", "flightWelcome", false)
    fly(F)
    stub.Advance(30)
    land(F)
    T.falsy(welcomed(), "no welcome")
end)

T.test("flight: unlock mode shows the welcome too, standing still", function()
    local F = login()
    DaylightUI.Movers.unlocked = true
    F.Update()
    settle()
    T.truthy(welcomed(), "the welcome sample")
    T.falsy(F.Welcoming(), "a sample doesn't hold the zone title up")
    DaylightUI.Movers.unlocked = false
    F.Update()
    T.falsy(welcomed())
end)

-- The flight map's tooltip: a reachable point's flight time under its price.
local function mapTip()
    local tip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
    _G.GameTooltip = tip
    tip.rows, tip.colors = {}, {}
    -- Each row's words without their color codes; its colors kept apart.
    function tip:AddLine(text, r, g, b)
        self.rows[#self.rows + 1] = (tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
        self.colors[#self.rows] = { raw = text, r, g, b }
    end
    return tip
end

-- The game's own handler: the name, then the price or "You are here".
local function gameEnter(button)
    GameTooltip.rows, GameTooltip.colors = { TaxiNodeName(button:GetID()) }, {}
    GameTooltip:Show()
end

local function hover(slot)
    local b = CreateFrame("Button", nil, UIParent)
    b:SetID(slot)
    TaxiNodeOnButtonEnter(b)
    return GameTooltip.rows
end

local function withMap(ids)
    local was = world
    world = function(...)
        was(...)
        _G.TaxiNodeOnButtonEnter = gameEnter
    end
    local F = login(ids)
    world = was
    mapTip()
    stub.FireEvent("TAXIMAP_OPENED", 1)
    return F
end

T.test("flight map: a reachable point's tooltip says how long the flight takes", function()
    withMap()
    stub.qol.FlightPaths = { ["2>6"] = 60, ["7>6"] = 40 }
    local rows = hover(2)
    T.eq(rows[1], "Ironforge, Dun Morogh", "the game's own lines first")
    T.eq(rows[#rows], "Flight time: 1:00")
    rows = hover(3)
    T.eq(rows[#rows], "Flight time: 1:40", "over every hop the flight makes")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("flight map: your own flight of the route wins over the path length", function()
    local F = withMap()
    stub.qol.FlightPaths = { ["2>6"] = 60 }
    F.Routes()["2>6"] = 70
    T.eq(hover(2)[2], "Flight time: 1:10")
end)

T.test("flight map: no time where you are, on a route nothing knows, or with the option off", function()
    withMap()
    stub.qol.FlightPaths = { ["2>6"] = 60 }
    T.eq(#hover(1), 1, "you are here")
    noPaths()
    T.eq(#hover(2), 1, "no time known")
    stub.qol.FlightPaths = { ["2>6"] = 60 }
    DaylightUI:Set("QoL", "flightMapTime", false)
    T.eq(#hover(2), 1, "switched off")
    DaylightUI:Set("QoL", "flightMapTime", true)
    DaylightUI:Set("QoL", "flightTimer", false)
    T.eq(hover(2)[2], "Flight time: 1:00", "on its own, with the flight timer off")
end)

T.test("flight map: the line is in Daylight UI's label ink, the time in the accent", function()
    withMap()
    stub.qol.FlightPaths = { ["2>6"] = 60 }
    local rows = hover(2)
    local c = GameTooltip.colors[#rows]
    local ink = DaylightUI.Style.INK.LABEL
    T.eq(c[1], ink[1]); T.eq(c[2], ink[2]); T.eq(c[3], ink[3])
    local pop = DaylightUI.Win.Parts.Hex({ DaylightUI.Style.Pop() })
    T.truthy(c.raw:find(pop .. "1:00|r", 1, true), "the time in the accent: " .. c.raw)
    T.truthy(c.raw:find("^Flight time: "), "the words in the line's own ink")
end)

T.test("flight map: its option has a card of its own, open with the flight timer off", function()
    login()
    local page = DaylightUI.Options.GetPage("QoL.flight")
    local card, item
    for _, g in ipairs(page.groups) do
        for _, it in ipairs(g.items) do if it.key == "flightMapTime" then card, item = g, it end end
    end
    T.truthy(card, "the toggle is on the flight page")
    T.falsy(card.switch, "no switch closes its card")
    for _, it in ipairs(card.items) do
        T.falsy(it.key == "flightTimer", "not in the flight timer's card")
    end
    T.falsy(item.disabled, "never greyed out with the timer off")
    T.eq(item.since, "3.0.4", "marked new")
end)

-- ---------------------------------------------------------------------
-- Retail: its own path times, and a flight map made of pins
-- ---------------------------------------------------------------------

-- Retail's flight map as the game builds it: a map of pins that each run their
-- own hover script, made again (and more of them) when the map shown changes.
local pins, shownMap
local function pinMap(mapID)
    shownMap = mapID
    local lists = { [1978] = mapNodes }
    pins = pins or {}
    for i, info in ipairs(lists[mapID] or C_TaxiMap.GetAllTaxiNodes(mapID)) do
        local p = pins[i]
        if not p then
            p = CreateFrame("Button", nil, _G.FlightMapFrame)
            p:SetScript("OnEnter", function(self)
                GameTooltip.rows, GameTooltip.colors = { self.taxiNodeData.name }, {}
                GameTooltip:Show()
            end)
            pins[i] = p
        end
        p.taxiNodeData = info
    end
end

local otherMap   -- the points of a second map the flight map can switch to
local function retail(before)
    pins, shownMap, otherMap = nil, nil, nil
    _G.FlightMapFrame, _G.TaxiNodeOnButtonEnter, _G.GetAchievementInfo = nil, nil, nil
    stub.Load({ game = "retail", qol = true, before = function()
        world()
        _G.TaxiNodeOnButtonEnter = nil
        _G.GetTaxiMapID = function() return 1978 end
        _G.C_TaxiMap = { GetAllTaxiNodes = function(id) return id == 1978 and mapNodes or otherMap or {} end }
        if before then before() end
    end })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    mapTip()
    return stub.qol.Flight
end

-- The game's own answer to the flight master: its flight map loads and shows.
local function openPins()
    stub.FireEvent("TAXIMAP_OPENED", 1)
    if not _G.FlightMapFrame then
        local f = CreateFrame("Frame", "FlightMapFrame", UIParent)
        function f:GetMapID() return shownMap end
        function f:EnumeratePinsByTemplate(name)
            T.eq(name, "FlightMap_FlightPointPinTemplate", "the flight points' pins")
            local i = 0
            return function() i = i + 1 return pins[i] end
        end
    end
    pinMap(1978)
    _G.FlightMapFrame:Show()
    stub.RunTimers()
    stub.RunOnUpdate(_G.FlightMapFrame, 0.01)
end

local function point(i)
    pins[i]:GetScript("OnEnter")(pins[i])
    return GameTooltip.rows
end

T.test("flight retail: the timer runs from the pick to the landing, over retail's own path times", function()
    local F = retail()
    T.truthy(DaylightUI.Options.GetPage("QoL.flight"), "its options page")
    T.eq(stub.qol.FlightPaths["3120>3121"], 34, "retail's table, not WoW: Forever's")
    fly(F)
    settle()
    T.truthy(shown(), "the banner is up")
    T.eq(bar().f.name:GetText(), "Ironforge")
    T.eq(bar().f.time:GetText(), F.FormatTime(stub.qol.FlightPaths["2>6"]), "counts down from the first flight on")
    local took = stub.qol.FlightPaths["2>6"] + 3
    stub.Advance(took)
    land(F)
    T.eq(F.Routes()["2>6"], took, "and learns your own time")
    T.truthy(welcomed(), "with the welcome on landing")
    leave()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("flight retail: every new zone's flights have a time", function()
    retail()
    local P = stub.qol.FlightPaths
    for key, where in pairs({ ["3131>3132"] = false, ["3127>3128"] = "Zul'Aman", ["3119>3123"] = "Voidstorm",
        ["3192>3193"] = "Harandar", ["3029>3030"] = "K'aresh", ["2928>2962"] = "Khaz Algar" }) do
        if where then T.truthy(P[key], where) end
    end
end)

T.test("flight retail: a slow start counts once a flight, not once a stop", function()
    local F = retail()
    stub.qol.FlightPaths = { ["2>6"] = 60, ["6>7"] = 34 }
    stub.qol.FlightTakeOff = { [2] = 6, [6] = 6 }
    fly(F, 3)
    T.eq(bar().f.time:GetText(), "1:40")
    T.near(select(4, bar().f.stops[1]:GetPoint(1)), 0.66 * F.WIDTH, 0.01, "the stop sits after the slow start")
end)

T.test("flight retail: Khaz Algar flies slower until its flight master achievement is done", function()
    local done = false
    local F = retail(function()
        _G.GetAchievementInfo = function(id) return id, "Khaz Algar Flight Master", 10, id == 40430 and done end
    end)
    mapNodes[1].nodeID, mapNodes[2].nodeID = 2928, 2962
    stub.qol.FlightPaths = { ["2928>2962"] = 80 }
    stub.FireEvent("TAXIMAP_OPENED", 1)
    T.near(F.TimeTo(2), 100, 0.01)
    done = true
    T.near(F.TimeTo(2), 80, 0.01)
    _G.GetAchievementInfo = nil
end)

T.test("flight retail: pointing at a flight map pin says how long the flight takes", function()
    retail()
    stub.qol.FlightPaths = { ["2>6"] = 60, ["7>6"] = 40 }
    openPins()
    T.eq(point(2)[1], "Ironforge, Dun Morogh", "the game's own line first")
    T.eq(point(2)[2], "Flight time: 1:00")
    T.eq(point(3)[2], "Flight time: 1:40")
    T.eq(#point(1), 1, "nothing where you are")
    mapNodes[3].state = 2
    T.eq(#point(3), 1, "nor where you can't fly")
    openPins()
    T.eq(#point(2), 2, "one line, however often the map was opened")
    DaylightUI:Set("QoL", "flightMapTime", false)
    T.eq(#point(2), 1, "switched off")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("flight retail: a flight to a point on the flight map's other map is known too", function()
    local F = retail()
    stub.qol.FlightPaths = { ["2>6"] = 60, ["6>2863"] = 30 }
    otherMap = {
        { slotIndex = 4, nodeID = 2863, name = "Loamm, Zaralek Cavern", state = 1 },
        { slotIndex = 5, nodeID = 2864, name = "Obsidian Rest, Zaralek Cavern", state = 2 },
        { slotIndex = 6, nodeID = 2865, name = "Dragonscale Camp, Zaralek Cavern", state = 2 },
        { slotIndex = 7, nodeID = 2867, name = "Obsidian Observatory, Zaralek Cavern", state = 1 },
    }
    hops[4], hops[7] = { { 1, 2 }, { 2, 4 } }, { { 1, 2 }, { 2, 7 } }
    stub.qol.FlightPaths["6>2867"] = 40
    openPins()
    pinMap(2133)
    stub.RunOnUpdate(_G.FlightMapFrame, 0.01)
    T.eq(point(1)[2], "Flight time: 1:30")
    T.eq(point(4)[2], "Flight time: 1:40", "a pin made for the second map too")
    TakeTaxiNode(4)
    onTaxi = true
    F.Tick()
    T.eq(bar().f.name:GetText(), "Loamm")
    T.eq(bar().f.from:GetText(), "Stormwind")
    T.eq(bar().f.time:GetText(), "1:30")
end)

T.test("flight retail: the old flight map's buttons say it as well", function()
    retail()
    stub.qol.FlightPaths = { ["2>6"] = 60 }
    _G.NUM_TAXI_BUTTONS = 0
    stub.FireEvent("TAXIMAP_OPENED", 0)
    for i = 1, 3 do
        local b = CreateFrame("Button", "TaxiButton" .. i, UIParent)
        b:SetID(i)
        b:SetScript("OnEnter", gameEnter)
    end
    _G.NUM_TAXI_BUTTONS = 3
    stub.RunTimers()
    local b = _G.TaxiButton2
    b:GetScript("OnEnter")(b)
    T.eq(GameTooltip.rows[2], "Flight time: 1:00")
    stub.FireEvent("TAXIMAP_OPENED", 0)
    stub.RunTimers()
    b:GetScript("OnEnter")(b)
    T.eq(#GameTooltip.rows, 2, "once")
    for i = 1, 3 do _G["TaxiButton" .. i] = nil end
    _G.NUM_TAXI_BUTTONS = nil
end)

T.test("flight retail: a loading screen on the way isn't a landing", function()
    local F = retail()
    stub.qol.FlightPaths = { ["2>6"] = 60 }
    fly(F)
    stub.Advance(20)
    onTaxi = false
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    F.Tick()
    T.falsy(welcomed(), "no welcome over the middle of nowhere")
    T.eq(bar().f.name:GetText(), "Ironforge")
    stub.Advance(1)
    onTaxi = true
    F.Tick()
    stub.Advance(37)
    F.Tick()
    T.eq(bar().f.time:GetText(), "0:02", "still counting")
    land(F)
    T.truthy(welcomed(), "the real landing")
    T.eq(F.Routes()["2>6"], 58)
    leave()
    -- Taken off the flight by the loading screen: over, with nothing learned.
    fly(F)
    stub.Advance(10)
    onTaxi = false
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    stub.Advance(F.RESUME_WAIT + 1)
    F.Tick()
    settle()
    T.falsy(shown(), "the banner goes")
    T.falsy(welcomed(), "no welcome")
    T.eq(F.Routes()["2>6"], 58)
end)

T.test("flight retail: the druid flight from Nighthaven shows the timer", function()
    local F = retail()
    mapHere = 80
    local was = _G.UnitFactionGroup
    _G.UnitFactionGroup = function() return "Horde" end
    stub.FireEvent("GOSSIP_CLOSED")
    onTaxi = true
    F.Tick()
    T.eq(bar().f.name:GetText(), "Thunder Bluff")
    T.eq(bar().f.time:GetText(), F.FormatTime(stub.qol.FlightPaths["63>22"]))
    _G.UnitFactionGroup = was
end)

T.test("flight retail: a flight players have timed counts down from their time", function()
    local F = retail()
    stub.qol.FlightPaths = { ["2>6"] = 60, ["6>7"] = 40 }
    stub.qol.FlightMeasured = { [2] = { [6] = 66, [7] = 110 } }
    stub.FireEvent("TAXIMAP_OPENED", 1)
    T.eq(F.TimeTo(2), 66)
    T.eq(F.TimeTo(3), 110, "over stops too, for the whole flight")
    F.Routes()["2>6"] = 63
    T.eq(F.TimeTo(2), 63, "your own flight still wins")
    -- Not every point known, so the game flies another way than those players did.
    stub.qol.FlightMeasured[2][7] = 160
    T.eq(F.TimeTo(3), 100, "not when the route is another one")
    stub.qol.FlightPaths = { ["2>6"] = 60 }
    T.eq(F.TimeTo(3), 160, "and it's all there is when a leg's length isn't known")
end)

T.test("flight retail: Shadowlands flights through Oribos aren't timed by their length", function()
    retail()
    T.eq(stub.qol.FlightPaths["2395>2519"], 59)
end)
