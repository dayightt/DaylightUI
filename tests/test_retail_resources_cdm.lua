-- A class resource standing on its own as a Cooldown Manager lead, the same
-- way the power bar on its own is one: listed under Attach to, followed when
-- it moves, resizes or changes scale, and named as off while it is hidden.
local stub = require("stub")
local RW = require("retailworld")
local LW = require("cdmlayoutworld")
local P = RW.POWER

local ATTACHED_X, ATTACHED_Y = -150, 20

local function world(free)
    local DUI, UF = LW.loadWorld({ game = "retail", actionbars = true, module = true, before = function()
        stub.units.player = { name = "Daylight", isPlayer = true, class = "PALADIN", level = 80, health = 1000, maxHealth = 1000,
                              powerType = 0, powerToken = "MANA", mana = 500, maxMana = 1000 }
        RW.Player({ class = "PALADIN", spec = 3 })
        RW.Resources({ powers = { [P.HolyPower] = 2 }, maxPowers = { [P.HolyPower] = 5 } })
        LW.fakeRegistry()
        LW.fakeViewer("EssentialCooldownViewer", { 11, 12, 13 })
    end })
    stub.RunTimers()
    UIParent.__w, UIParent.__h = 1920, 1080
    local AB = stub.actionbars
    local w = { DUI = DUI, AB = AB, D = AB.CdmData, Tether = AB.CdmTether, Res = UF.Resources }
    w.row = w.Res.rows.holyPower
    w.key = w.Res.KeyFor("holyPower")
    if free then
        DUI:Set("UnitFrames", "resources.holyPower.anchor", "free")
        stub.RunTimers()
    end
    w.set = w.D.Current()
    w.D.AddChain(w.set, { 11, 12, 13 }, "icon", 50, -20)
    return w
end

local function attach(w)
    w.D.SetChainValue(w.set, 11, "tether", w.key)
    w.D.SetChainValue(w.set, 11, "tetherAt", "TOP")
    w.D.SetChainValue(w.set, 11, "tetherX", ATTACHED_X)
    w.D.SetChainValue(w.set, 11, "tetherY", ATTACHED_Y)
    w.Tether.Stale()
    LW.settledPass(w.AB)
end

-- Retail keeps one layout per spec: Retribution is the third.
local function tetherFrame() return _G.DaylightUICdmTether3_11 end

-- Where the group's frame is, in UIParent units from the screen's center.
local function spot(w)
    local t = tetherFrame()
    local p, rel, rp, x, y = t:GetPoint(1)
    T.eq(p, "TOPLEFT")
    if rel == w.row.holder then
        local bx, by = w.Tether.PointAt(rel, rp)
        return bx + x, by + y, true
    end
    return x, y, false
end

local function expectOnLead(w, context)
    local x, y = spot(w)
    local lx, ly = w.Tether.PointAt(w.row.holder, "TOP")
    T.near(x, lx + ATTACHED_X, 1, context .. ": x")
    T.near(y, ly + ATTACHED_Y, 1, context .. ": y")
end

local function has(keys, key)
    for _, k in ipairs(keys) do if k == key then return true end end
    return false
end

T.test("resource lead: a resource on its own is listed under Attach to with its name", function()
    local w = world(true)
    local values, keys = w.Tether.Choices()
    T.truthy(has(keys, w.key), "listed")
    T.eq(values[w.key], w.Tether.Label(w.key))
    T.eq(w.Tether.State(w.key), "ready")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("resource lead: a group hung on it follows a move, a resize and a scale change", function()
    local w = world(true)
    LW.moveLead(w.row.holder, 860, 500, w.row.holder:GetWidth(), w.row.holder:GetHeight())
    attach(w)
    expectOnLead(w, "attached")
    LW.moveLead(w.row.holder, 400, 300, w.row.holder:GetWidth(), w.row.holder:GetHeight())
    w.DUI.Fire("MoverApplied", w.key)
    LW.settledPass(w.AB)
    expectOnLead(w, "moved")
    local before = { w.Tether.PointAt(w.row.holder, "TOP") }
    local passes = 0
    local real = w.AB.CdmRows.Refresh
    w.AB.CdmRows.Refresh = function(...) passes = passes + 1; return real(...) end
    w.DUI:Set("UnitFrames", "resources.holyPower.height", 20)
    stub.RunTimers()
    w.AB.CdmRows.Refresh = real
    T.truthy(passes >= 1, "a resize places the group again")
    w.row.holder.__center = { 400 + w.row.holder:GetWidth() / 2, 300 + w.row.holder:GetHeight() / 2 }
    LW.settledPass(w.AB)
    local after = { w.Tether.PointAt(w.row.holder, "TOP") }
    T.truthy(after[2] ~= before[2], "its top moved with the new height")
    expectOnLead(w, "resized")
    w.row.holder:SetScale(1.5)
    w.DUI.Fire("MoverApplied", w.key)
    LW.settledPass(w.AB)
    expectOnLead(w, "scaled")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("resource lead: named as off while the resource is hidden or sits on the player frame, the group keeps following", function()
    local w = world(true)
    LW.moveLead(w.row.holder, 860, 500, w.row.holder:GetWidth(), w.row.holder:GetHeight())
    attach(w)
    local label = w.Tether.Label(w.key)
    local off = w.DUI.L["%s (off)"]:format(label)
    T.eq(w.Tether.Name(w.key), label)
    stub.units.player.vehicle = true
    stub.FireEvent("UNIT_ENTERED_VEHICLE", "player")
    stub.RunTimers()
    T.eq(w.Tether.State(w.key), "off", "hidden by the game, no setting changed")
    T.eq(w.Tether.Name(w.key), off)
    expectOnLead(w, "still on its lead")
    stub.units.player.vehicle = nil
    stub.FireEvent("UNIT_EXITED_VEHICLE", "player")
    stub.RunTimers()
    T.eq(w.Tether.State(w.key), "ready")
    w.DUI:Set("UnitFrames", "resources.holyPower.enabled", false)
    stub.RunTimers()
    T.eq(w.Tether.Name(w.key), off, "switched off")
    w.DUI:Set("UnitFrames", "resources.holyPower.enabled", true)
    w.DUI:Set("UnitFrames", "resources.holyPower.anchor", "player")
    stub.RunTimers()
    T.eq(w.Tether.Name(w.key), off, "back on the player frame: not a piece of its own")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
