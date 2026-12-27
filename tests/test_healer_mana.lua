-- The healer mana list (HealerMana.lua): a bar per healer in the group.
local stub = require("stub")
local RW = require("retailworld")

-- Motion's driver, until everything has landed.
local function settle()
    local d = DaylightUI.Motion.Driver()
    for _ = 1, 30 do if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 0.05) end end
end

local function errors() return tostring(stub.errors[1]) end

-- A curve answers from its points, so the low mark's red can be read back.
local function curve(color)
    local c = { points = {}, SetType = function() end }
    function c:AddPoint(x, y) self.points[#self.points + 1] = { x, y } end
    function c:At(x)
        local p = self.points
        if x <= p[1][1] then return p[1][2] end
        for i = 2, #p do
            if x <= p[i][1] then
                if color then return x == p[i][1] and p[i][2] or p[i - 1][2] end
                return p[i - 1][2] + (p[i][2] - p[i - 1][2]) * (x - p[i - 1][1]) / (p[i][1] - p[i - 1][1])
            end
        end
        return p[#p][2]
    end
    return c
end

-- Mana is secret in a fight, as the client's answers are.
local function world()
    local was = { UnitPower, UnitPowerMax, UnitPowerPercent, C_CurveUtil }
    _G.C_CurveUtil = { CreateCurve = function() return curve() end, CreateColorCurve = function() return curve(true) end }
    local function hide(v) if InCombatLockdown() then return stub.Secret(v) end return v end
    local power, max = UnitPower, UnitPowerMax
    _G.UnitPower = function(u, k, m)
        local x = stub.units[u]
        if x and x.manaPct then return hide(x.manaPct * 1000) end
        return power(u, k, m)
    end
    _G.UnitPowerMax = function(u, k, m)
        local x = stub.units[u]
        if x and x.manaPct then return hide(1000) end
        return max(u, k, m)
    end
    _G.UnitPowerPercent = function(u, _, _, c)
        local v = stub.units[u] and stub.units[u].manaPct or 0
        if c == CurveConstants.ScaleTo100 then return hide(v * 100) end
        if type(c) ~= "table" then return hide(v) end
        local got = c:At(v)
        if type(got) == "table" then
            local r, g, b = got.r, got.g, got.b
            return { GetRGB = function() return hide(r), hide(g), hide(b) end }
        end
        return hide(got)
    end
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function()
        _G.UnitPower, _G.UnitPowerMax, _G.UnitPowerPercent, _G.C_CurveUtil = was[1], was[2], was[3], was[4]
    end
end

local function member(name, class, role, mana)
    return { name = name, class = class, role = role, manaPct = mana, health = 10, maxHealth = 10, player = true, reaction = 5 }
end

local function login(game, raid, set)
    local DUI, ns = stub.Load({ game = game or "retail", module = true, before = function()
        if (game or "retail") == "retail" then RW.Player({ class = "MAGE" }) end
    end })
    world()
    if set then set(DUI) end
    stub.RunTimers()
    local pre = raid and "raid" or "party"
    stub.units[pre .. 1] = member("Kaladin", "WARRIOR", "TANK", 0)
    stub.units[pre .. 2] = member("Lift", "PRIEST", "HEALER", 0.82)
    stub.units[pre .. 3] = member("Rock", "DRUID", "HEALER", 0.41)
    stub.units[pre .. 4] = member("Peet", "SHAMAN", "HEALER", 0.12)
    stub.SetGroup(true, raid == true, 5)
    stub.FireEvent("GROUP_ROSTER_UPDATE")
    stub.RunTimers()
    settle()
    return DUI, ns
end

local function names(ns)
    local out = {}
    for _, r in ipairs(ns.HealerMana.Rows()) do
        if r:IsShown() then out[#out + 1] = stub.Text(r.name) end
    end
    return table.concat(out, " ")
end
local function alpha(o) return stub.Plain(o:GetAlpha()) end

T.test("healer mana: one row per healer in the group's order, with their mana", function()
    local _, ns = login()
    T.eq(names(ns), "Lift Rock Peet")
    local r = ns.HealerMana.Rows()
    T.eq(stub.Text(r[1].value), "82%")
    T.eq(alpha(r[1].low), 0)
    T.eq(alpha(r[3].low), 1, "12% is low")
    T.eq(#stub.errors, 0, errors())
end)

T.test("healer mana: secret mana in a fight still moves the bar, the percent and the red", function()
    local _, ns = login()
    stub.EnterCombat()
    stub.units.party2.manaPct = 0.2
    stub.FireEvent("UNIT_POWER_UPDATE", "party2", "MANA")
    local r = ns.HealerMana.Rows()[1]
    T.eq(stub.Text(r.value), "20%")
    T.eq(stub.Plain(r.bar:GetValue()), 200)
    T.eq(alpha(r.low), 1)
    T.eq(#stub.errors, 0, errors())
end)

T.test("healer mana: a healer who dies, drops out, comes back or stops healing", function()
    local _, ns = login()
    stub.EnterCombat()
    local r = ns.HealerMana.Rows()[1]
    stub.units.party2.dead = true
    stub.FireEvent("UNIT_FLAGS", "party2")
    T.eq(stub.Text(r.value), DEAD or "Dead")
    stub.units.party2.dead = nil
    stub.units.party2.offline = true
    stub.FireEvent("UNIT_CONNECTION", "party2", false)
    T.eq(stub.Text(r.value), PLAYER_OFFLINE or "Offline")
    stub.units.party2.offline = nil
    stub.FireEvent("UNIT_CONNECTION", "party2", true)
    T.eq(stub.Text(r.value), "82%")
    T.eq(alpha(r.bar), 1)
    stub.units.party2.role = "DAMAGER"
    stub.FireEvent("PLAYER_ROLES_ASSIGNED")
    stub.RunTimers(); settle()
    T.eq(names(ns), "Rock Peet")
    T.eq(#stub.errors, 0, errors())
end)

T.test("healer mana: a raid that fills up mid fight, and roles the client keeps secret", function()
    local _, ns = login("retail", true)
    stub.EnterCombat()
    for i = 5, 40 do stub.units["raid" .. i] = member("Bridge" .. i, "PALADIN", i % 5 == 0 and "HEALER" or "DAMAGER", 0.5) end
    stub.SetGroup(true, true, 40)
    stub.FireEvent("GROUP_ROSTER_UPDATE")
    stub.RunTimers(); settle()
    T.eq(#ns.HealerMana.Healers(), ns.HealerMana.MAX)
    local was = UnitGroupRolesAssigned
    _G.UnitGroupRolesAssigned = function(u) return stub.Secret(was(u)) end
    stub.FireEvent("GROUP_ROSTER_UPDATE")
    stub.RunTimers(); settle()
    _G.UnitGroupRolesAssigned = was
    T.eq(names(ns), "")
    T.eq(#stub.errors, 0, errors())
end)

T.test("healer mana: where and when it shows follows its settings", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "healerMana.showIn", "raid"); stub.RunTimers(); settle()
    T.eq(names(ns), "")
    DUI:Set("UnitFrames", "healerMana.showIn", "both")
    DUI:Set("UnitFrames", "healerMana.onlyCombat", true); stub.RunTimers(); settle()
    T.eq(names(ns), "")
    stub.EnterCombat(); settle()
    T.eq(names(ns), "Lift Rock Peet")
    stub.LeaveCombat(); settle()
    T.eq(names(ns), "")
    T.eq(#stub.errors, 0, errors())
end)

T.test("healer mana: it has its own unlock handle and rows can grow up from its bottom", function()
    local DUI, ns = login()
    T.truthy(DUI.Movers.Get("unitframes.healermana"), "a handle")
    local r = ns.HealerMana.Rows()
    T.eq((r[2]:GetPoint(1)), "TOPLEFT")
    DUI:Set("UnitFrames", "healerMana.growUp", true); stub.RunTimers(); settle()
    local p, _, _, _, y = r[2]:GetPoint(1)
    T.eq(p, "BOTTOMLEFT"); T.truthy(y > 0)
end)

T.test("healer mana: Forever has it off, and it works once switched on", function()
    local DUI, ns = login("forever")
    T.eq(DUI:Get("UnitFrames", "healerMana.enabled"), false)
    T.eq(names(ns), "")
    DUI:Set("UnitFrames", "healerMana.enabled", true); stub.RunTimers(); settle()
    T.eq(names(ns), "Lift Rock Peet")
    T.eq(#stub.errors, 0, errors())
end)

T.test("healer mana: test mode shows three healers", function()
    local DUI, ns = login()
    DUI:SetTestMode(true); stub.RunTimers(); settle()
    T.eq(names(ns), "Lift Rock Peet")
    T.eq(stub.Text(ns.HealerMana.Rows()[3].value), "12%")
    DUI:SetTestMode(false); stub.RunTimers(); settle()
    T.eq(#stub.errors, 0, errors())
end)

T.test("healer mana: its box in the test box takes the samples away and back", function()
    for _, game in ipairs({ "forever", "retail" }) do
        local DUI, ns = stub.Load({ module = true, game = game })
        DUI:Set("UnitFrames", "healerMana.enabled", true)
        DUI.SetTestMode(true); stub.RunTimers(); settle()
        T.truthy(ns.HealerMana.testing, game .. " starts with its samples")
        DUI.SetTestPartShown("healermana", false); stub.RunTimers(); settle()
        T.falsy(ns.HealerMana.testing, game .. " box off")
        DUI.SetTestPartShown("healermana", true); stub.RunTimers(); settle()
        T.truthy(ns.HealerMana.testing, game .. " box on again")
        DUI.SetTestMode(false)
        T.eq(#stub.errors, 0, errors())
    end
end)
