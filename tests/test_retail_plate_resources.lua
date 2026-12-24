-- Every class's points on your target's plate on retail (Nameplates/Combo.lua):
-- the row rogues have on WoW: Forever, for each resource drawn as points.
local stub = require("stub")
local RW = require("retailworld")
local P = RW.POWER

local np
local function plate()
    np = CreateFrame("Frame", "NamePlate1", UIParent)
    np.UnitFrame = CreateFrame("Frame", nil, np)
    np.UnitFrame.castBar = CreateFrame("StatusBar", nil, np.UnitFrame)
    np.UnitFrame.WidgetContainer = CreateFrame("Frame", nil, np.UnitFrame)
    np.UnitFrame.name = np.UnitFrame:CreateFontString(nil, "OVERLAY")
    function np:CanChangeHitTestPoints() return true end
    function np:SetAllHitTestPoints() end
    function np:SetHitTestPoints() end
    function np:ClearAllHitTestPoints() end
    function np:SetStackingBoundsFrame() end
    function np.UnitFrame.UpdateHitTestArea() end
end

-- A class with a hostile target whose plate is up. frames: the unit frames too.
local function login(class, spec, set, frames)
    np = nil
    stub.Load({ game = "retail", nameplates = true, module = frames or nil, before = function()
        _G.C_NamePlate = { GetNamePlateForUnit = function(unit)
            if unit ~= "nameplate1" and unit ~= "target" then return nil end
            if not np then plate() end
            return np
        end }
        _G.issecure = function() return false end
        _G.UnitCanAttack = function(_, u) local x = stub.units[u]; return x ~= nil and x.hostile == true end
        _G.UnitReaction = function(u) local x = stub.units[u]; return x and x.reaction end
        _G.UnitPlayerControlled = function() return false end
        _G.IsInInstance = function() return false end
        local mob = { name = "Whelp", hostile = true, reaction = 2, health = 60, maxHealth = 100, pct = 60 }
        stub.units = { player = { name = "Me", class = class, isPlayer = true, level = 80, health = 100, maxHealth = 100 },
                       nameplate1 = mob, target = mob }
        RW.Player({ class = class, spec = spec })
        set = set or {}
        set.maxPowers = set.maxPowers or {}
        RW.Resources(set)
    end })
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate1")
    stub.RunTimers()
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    stub.RunTimers()
    return stub.nameplates
end
-- How far each pip is filled: 0 to 1.
local function fills(row, which)
    local out = {}
    for i, pip in ipairs(row.pips) do
        local bar = pip[which or "bar"]
        local lo, hi = bar:GetMinMaxValues()
        local v = stub.Plain(bar:GetValue())
        out[i] = math.max(0, math.min(1, (v - lo) / (hi - lo)))
    end
    return table.concat(out, " ")
end

local POINTS = {
    { "PALADIN", 3, "HolyPower", "HOLY_POWER", 5 }, { "ROGUE", 1, "ComboPoints", "COMBO_POINTS", 5 },
    { "WARLOCK", 1, "SoulShards", "SOUL_SHARDS", 5 }, { "MONK", 3, "Chi", "CHI", 6 },
    { "MAGE", 1, "ArcaneCharges", "ARCANE_CHARGES", 4 }, { "EVOKER", 1, "Essence", "ESSENCE", 5 },
}

T.test("retail plates: each class's points sit on your target's plate and follow every gain", function()
    for _, c in ipairs(POINTS) do
        local class, spec, power, token, max = unpack(c)
        local ns = login(class, spec, { powers = { [P[power]] = 2 }, maxPowers = { [P[power]] = max } })
        local row = ns.Combo.row
        T.truthy(row and row:IsShown() and row.plate, class .. ": the row is on the plate")
        T.eq(#row.pips, max, class)
        T.eq(fills(row):sub(1, 5), "1 1 0", class)
        RW.SetPower(P[power], token, 3)
        T.eq(fills(row):sub(1, 7), "1 1 1 0", class .. ": one more")
        T.eq(#stub.errors, 0, class .. ": " .. tostring(stub.errors[1]))
    end
end)

T.test("retail plates: a death knight's runes fill as they come back", function()
    local runes = {}
    for i = 1, 6 do runes[i] = { ready = true } end
    runes[1] = { start = 100, duration = 10, ready = false }
    local ns = login("DEATHKNIGHT", 1, { runes = runes })
    local row = ns.Combo.row
    T.eq(#row.pips, 6)
    T.eq(row.pips[5].bar:GetValue(), 1, "ready ones first")
    T.truthy(row.pips[6].bar.timed, "the last one is on the client's timer")
    runes[1].ready = true
    stub.FireEvent("RUNE_POWER_UPDATE", 1, true)
    T.falsy(row.pips[6].bar.timed, "back")
end)

T.test("retail plates: points kept secret in a fight still fill the row", function()
    local ns = login("PALADIN", 3, { powers = { [P.HolyPower] = 2 }, maxPowers = { [P.HolyPower] = 5 } })
    stub.EnterCombat()
    local power = UnitPower
    _G.UnitPower = function(...) return stub.Secret(stub.Plain(power(...))) end
    RW.SetPower(P.HolyPower, "HOLY_POWER", 4)
    T.eq(fills(ns.Combo.row), "1 1 1 1 0")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    _G.UnitPower = power
    stub.LeaveCombat()
end)

T.test("retail plates: above or below the health bar, for every resource", function()
    local ns = login("PALADIN", 3, { powers = {}, maxPowers = { [P.HolyPower] = 5 } })
    local row, p = ns.Combo.row, ns.Combo.row.plate
    T.eq((row:GetPoint(1)), "TOPLEFT", "below to start with")
    T.truthy(ns.Combo.Drop(p) > 0, "the cast bar makes room"); T.eq(ns.Combo.Lift(p), 0)
    DaylightUI:Set("Nameplates", "comboPosition", "above")
    stub.RunTimers()
    T.eq((row:GetPoint(1)), "BOTTOMLEFT")
    T.truthy(ns.Combo.Lift(p) > 0, "the name makes room"); T.eq(ns.Combo.Drop(p), 0)
    DaylightUI:Set("Nameplates", "comboPoints", false)
    stub.RunTimers()
    T.falsy(row:IsShown(), "switched off")
end)

T.test("retail plates: a spec without points has none, and swapping spec brings them", function()
    local ns = login("MONK", 1, { powers = { [P.Chi] = 2 }, maxPowers = { [P.Chi] = 5 } })
    T.falsy(ns.Combo.row:IsShown(), "Brewmaster")
    RW.SetSpec(3)
    T.truthy(ns.Combo.row:IsShown(), "Windwalker")
    T.isnil(login("WARRIOR", 1).Combo.row, "a warrior never has a row")
    T.falsy(login("DRUID", 2, { powers = { [P.ComboPoints] = 2 } }).Combo.row:IsShown() and UnitPowerType("player") ~= 3)
end)

T.test("retail plates: Destruction's part of a shard and an evoker's returning essence show", function()
    local ns = login("WARLOCK", 3, { powers = { [P.SoulShards] = 25 }, maxPowers = { [P.SoulShards] = 5 }, powerMods = { [P.SoulShards] = 10 } })
    T.eq(fills(ns.Combo.row), "1 1 0.5 0 0")
    ns = login("EVOKER", 1, { powers = { [P.Essence] = 2 }, maxPowers = { [P.Essence] = 5 },
        partial = { [P.Essence] = 500 }, regen = { [P.Essence] = 0.2 } })
    T.truthy(ns.Combo.row.pips[3].refill:IsShown() and ns.Combo.row.pips[3].refill.timed, "the third is on its way")
    T.falsy(ns.Combo.row.pips[4].refill:IsShown())
end)

T.test("retail plates: the points take the color set for them on the unit frames", function()
    local ns = login("PALADIN", 3, { powers = {}, maxPowers = { [P.HolyPower] = 5 } }, true)
    local row = ns.Combo.row
    local function first() local c = row.pips[1].color; return c[1], c[2], c[3] end
    local K = DaylightUI.ResourceKinds.BY_ID.holyPower
    local r, g, b = DaylightUI.Style.Soften(unpack(K.color))
    local a, c, d = first()
    T.near(a, r, 0.001); T.near(c, g, 0.001); T.near(d, b, 0.001)
    DaylightUI:Set("UnitFrames", "resources.holyPower.colorMode", "color")
    DaylightUI:Set("UnitFrames", "resources.holyPower.color", { 0, 0, 1 })
    stub.RunTimers()
    a, c, d = first()
    T.truthy(d > a, "blue at once")
end)

T.test("retail plates: the options page and its preview speak of class resources", function()
    local ns = login("PALADIN", 3, { powers = {}, maxPowers = { [P.HolyPower] = 5 } })
    local found = {}
    for _, page in ipairs(ns.OPTIONS.pages or ns.OPTIONS) do
        for _, g in ipairs(page.groups or {}) do
            for _, i in ipairs(g.items or {}) do
                if i.key == "comboPosition" then found.label, found.values = i.label, i.values end
                T.falsy(i.label and i.label:find("Combo point"), tostring(i.label))
            end
        end
    end
    T.eq(found.label, "Class resource position")
    T.truthy(found.values.above and found.values.below)
    T.truthy(ns.Combo.Mine(), "the preview has the row")
end)

T.test("retail plates: runes take the new spec's color, with the unit frames off too", function()
    local runes = {}
    for i = 1, 6 do runes[i] = { ready = true } end
    local ns = login("DEATHKNIGHT", 1, { runes = runes })
    local c = ns.Combo.row.pips[1].color
    T.truthy(c[1] > c[3], "Blood is red")
    RW.SetSpec(2)
    c = ns.Combo.row.pips[1].color
    T.truthy(c[3] > c[1], "Frost is blue")
end)
