local stub = require("stub")
local BW = require("bookworld")
local IW = require("inspectworld")

-- Whose talents are what on Forever (the core's Specs.lua), with no tooltip in
-- it: portraits and meters ask for your target and party. Retail runs none of it.

local clock, fired = 0, {}

local function tree(arms, fury, prot)
    local left = { [BW.ARMS] = arms, [BW.FURY] = fury, [BW.PROT] = prot }
    local nodes = BW.WarriorNodes()
    for _, n in ipairs(nodes) do
        n.rank = nil
        if (left[n.group] or 0) > 0 then n.rank, n.max, left[n.group] = left[n.group], left[n.group], 0 end
    end
    return BW.NewTree({ nodes = nodes })
end

local function someone(n) return { name = "P" .. n, class = "WARRIOR", isPlayer = true, level = 60, guid = "Player-90" .. n } end

local function login()
    local setup = IW.world({})
    stub.Load({ before = function()
        setup()
        stub.units.target = nil
        BW.trees[IW.CONFIG] = tree(5, 46, 0)
        C_Traits.HasValidInspectData = function() return true end
    end })
    clock, fired = 1000, {}
    _G.GetTime = function() return clock end
    DaylightUI.On("SpecKnown", function(guid) fired[#fired + 1] = guid end)
end

local function wait(s)
    for _ = 1, s do clock = clock + 1; stub.RunTimers() end
end
local function asked()
    local out = {}
    for _, a in ipairs(IW.Calls("NotifyInspect")) do out[#out + 1] = a[1] end
    return table.concat(out, ",")
end
local function answer(n) stub.FireEvent("INSPECT_READY", "Player-90" .. n) end
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function party(n)
    for i = 1, n do stub.units["party" .. i] = someone(i) end
    stub.FireEvent("GROUP_ROSTER_UPDATE")
end

T.test("specs: nobody is looked up in the background until something wants specs", function()
    login()
    party(2)
    stub.units.target = someone(9)
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    wait(20)
    T.eq(asked(), "")
    DaylightUI.Specs.Use("portraits", true)
    wait(4)
    T.eq(asked(), "target")
    clean()
end)

T.test("specs: the target first, then the party one by one, each told once", function()
    login()
    DaylightUI.Specs.Use("portraits", true)
    party(2)
    stub.units.target = someone(9)
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    wait(3)
    T.eq(asked(), "target", "one request at a time")
    answer(9)
    T.eq(DaylightUI.Specs.ByGUID("Player-909").top, 2)
    T.eq(DaylightUI.Specs.Of("target").spec, "Fury")
    wait(3); answer(1); wait(3); answer(2); wait(30)
    T.eq(asked(), "target,party1,party2", "and no one is asked about again")
    T.eq(table.concat(fired, ","), "Player-909,Player-901,Player-902")
    clean()
end)

T.test("specs: a fight asks nothing, and goes on after it", function()
    login()
    DaylightUI.Specs.Use("portraits", true)
    stub.combat = true
    party(1)
    wait(20)
    T.eq(asked(), "")
    stub.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    wait(3)
    T.eq(asked(), "party1")
    clean()
end)

T.test("specs: one who never answers or is far away doesn't hold up the rest", function()
    login()
    local far = { party1 = true }
    _G.CanInspect = function(u) return not far[u] end
    DaylightUI.Specs.Use("portraits", true)
    party(3)
    wait(15)
    T.eq(asked(), "party2,party2,party2", "too far: skipped")
    wait(9)
    T.eq(asked(), "party2,party2,party2,party3,party3", "no answer: the next one's turn")
    answer(3)
    far.party1 = nil
    wait(14)
    T.truthy(asked():find("party1", 1, true), "close enough now")
    clean()
end)

local function plate(n, unit)
    stub.units["nameplate" .. n] = unit or someone(n)
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate" .. n)
end
local function count(unit)
    local n = 0
    for u in asked():gmatch("[^,]+") do if u == unit then n = n + 1 end end
    return n
end

T.test("specs: people whose name plates show are looked up one by one, so a click finds them known", function()
    login()
    plate(1)
    wait(10)
    T.eq(asked(), "", "nothing wants specs yet")
    DaylightUI.Specs.Use("portraits", true)
    plate(2)
    plate(3, { name = "Wolf", class = "WARRIOR", level = 60, guid = "Creature-0-1" })
    plate(4, { name = "Newbie", class = "WARRIOR", isPlayer = true, level = 6, guid = "Player-904" })
    for _ = 1, 12 do
        wait(1)
        local last = asked():match("nameplate(%d)$")
        if last then answer(tonumber(last)) end
    end
    T.eq(asked(), "nameplate1,nameplate2", "no mobs, nobody too low for talents")
    stub.units.target = someone(2)
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.eq(DaylightUI.Specs.Of("target").spec, "Fury", "known before the click")
    wait(20)
    T.eq(count("target"), 0)
    clean()
end)

T.test("specs: a target is asked about at once, also in the middle of a scan that gets no answer", function()
    login()
    DaylightUI.Specs.Use("portraits", true)
    for i = 1, 8 do plate(i) end
    wait(1)
    T.truthy(asked():find("^nameplate"), asked())
    stub.units.target = someone(9)
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    wait(1)
    T.eq(count("target"), 1, asked())
    -- An answer for the one before isn't theirs.
    answer(1)
    T.isnil(DaylightUI.Specs.ByGUID("Player-901"))
    answer(9)
    T.eq(DaylightUI.Specs.Of("target").spec, "Fury")
    clean()
end)

T.test("specs: a crowd that never answers is asked calmly, and clicking through people too", function()
    login()
    DaylightUI.Specs.Use("portraits", true)
    for i = 1, 8 do plate(i) end
    local at, had = {}, 0
    for i = 1, 60 do
        if i % 2 == 0 then
            stub.units.target = someone(20 + i)
            stub.FireEvent("PLAYER_TARGET_CHANGED")
        end
        wait(1)
        for _ = had + 1, #IW.Calls("NotifyInspect") do at[#at + 1] = clock end
        had = #at
    end
    for i = DaylightUI.Specs.BURST + 1, #at do
        T.truthy(at[i] - at[i - DaylightUI.Specs.BURST] >= DaylightUI.Specs.BURST_IN, "too many at once: " .. i)
    end
    stub.units.target = nil
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    local before = #IW.Calls("NotifyInspect")
    wait(60)
    T.truthy(#IW.Calls("NotifyInspect") - before <= 26, "a scan that fails rests")
    -- Off again: it stops.
    DaylightUI.Specs.Use("portraits", false)
    before = #IW.Calls("NotifyInspect")
    plate(9)
    wait(30)
    T.eq(#IW.Calls("NotifyInspect"), before)
    clean()
end)

T.test("specs: no scan in a fight or while you inspect someone", function()
    login()
    DaylightUI.Specs.Use("portraits", true)
    stub.combat = true
    plate(1)
    wait(20)
    T.eq(asked(), "")
    stub.combat = false
    local shown = true
    _G.InspectFrame = { IsShown = function() return shown end, unit = "target" }
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    wait(20)
    T.eq(asked(), "", "your own inspect is left alone")
    shown = false
    wait(5)
    T.eq(count("nameplate1"), 1)
    _G.InspectFrame = nil
    clean()
end)

T.test("specs: a player with a secret guid is never asked about", function()
    login()
    local guid = _G.UnitGUID
    _G.UnitGUID = function(u) if u == "party1" then return stub.Secret("Player-901") end return guid(u) end
    DaylightUI.Specs.Use("portraits", true)
    party(1)
    wait(20)
    T.eq(asked(), "")
    T.isnil(DaylightUI.Specs.Of("party1"))
    clean()
end)

T.test("specs: switched off again, the lookups stop", function()
    login()
    DaylightUI.Specs.Use("portraits", true)
    DaylightUI.Specs.Use("portraits", false)
    party(3)
    wait(20)
    T.eq(asked(), "")
    clean()
end)

T.test("specs: retail asks for no inspects of its own", function()
    stub.Load({ game = "retail" })
    local n = 0
    hooksecurefunc("NotifyInspect", function() n = n + 1 end)
    DaylightUI.Specs.Use("portraits", true)
    party(2)
    stub.RunTimers()
    T.eq(n, 0)
    T.isnil(DaylightUI.Specs.Of("party1"))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
