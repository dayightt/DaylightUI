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
