-- Retail's class resources (Resources.lua): one row per resource your class
-- has, above the player frame on a new profile. Counts go whole into the pips,
-- secret or not. Nothing of it exists on WoW: Forever.
local stub = require("stub")
local RW = require("retailworld")
local P = RW.POWER

local function errors() return tostring(stub.errors[1]) end

-- A retail character with its resources. set: fields for the player's record.
local function login(class, spec, set, game)
    local DUI, ns = stub.Load({ game = game or "retail", module = true, before = function()
        stub.units.player = { name = "Daylight", isPlayer = true, class = class, level = 80, health = 1000, maxHealth = 1000,
                              powerType = 0, powerToken = "MANA", mana = 500, maxMana = 1000, power = 0, maxPower = 100 }
        if (game or "retail") == "retail" then
            RW.Player({ class = class, spec = spec or 1 })
            RW.Resources(set)
        else
            for k, v in pairs(set or {}) do stub.units.player[k] = v end
        end
    end })
    stub.RunTimers()
    return DUI, ns, ns.Resources
end

local function values(r)
    local out = {}
    for i, pip in ipairs(r.pips) do out[i] = stub.Plain(pip.bar.__value) end
    return out
end

-- How many pips a count fills, the way a status bar draws it.
local function filled(r)
    local n = 0
    for _, pip in ipairs(r.pips) do
        local v = stub.Plain(pip.bar.__value)
        if v >= pip.bar.__max then n = n + 1 end
    end
    return n
end

local function shown(Res)
    local out = {}
    for _, r in ipairs(Res.order) do
        if r:IsShown() and not r.kind.everyone then out[#out + 1] = r.id end
    end
    table.sort(out)
    return table.concat(out, " ")
end

-- The rows that are a class's own (not one every class has, like skyriding charges).
local function classRows(Res)
    local n = 0
    for _, r in ipairs(Res.order) do if not r.kind.everyone then n = n + 1 end end
    return n
end

-- ---------------------------------------------------------------------
-- A new profile
-- ---------------------------------------------------------------------

T.test("resources: a new retail profile has the row above the player frame, 3 clear, the frame's width less 16", function()
    local DUI, ns, Res = login("PALADIN", 3, { powers = { [P.HolyPower] = 2 }, maxPowers = { [P.HolyPower] = 5 } })
    local r = Res.rows.holyPower
    T.truthy(r, "a paladin has a holy power row")
    T.truthy(r:IsShown())
    local f = ns.frames.player
    local p, rel, rp, x, y = r:GetPoint(1)
    T.eq(p, "BOTTOM"); T.eq(rel, f); T.eq(rp, "TOP"); T.eq(x, 0)
    local tab = f.tab and f.tab:IsShown() and f.tab:GetHeight() or 0
    T.truthy(y >= Res.CLEAR, "clear of the frame")
    if tab == 0 then T.eq(y, Res.CLEAR) end
    T.eq(#r.pips, 5)
    local w = r.pips[1]:GetWidth()
    T.near(r:GetWidth(), f:GetWidth() - Res.INSET, 5, "the frame's width less 16 (whole pips)")
    T.truthy(r:GetWidth() <= f:GetWidth() - Res.INSET)
    -- Sizes land on whole screen pixels, so a hair off the round numbers.
    local _, _, _, second = r.pips[2]:GetPoint(1)
    local gap = second - w
    T.near(gap, Res.GAP, 0.5, "3 between pips")
    T.near(r:GetWidth(), 5 * w + 4 * gap, 0.01)
    T.near(r:GetHeight(), Res.HEIGHT, 0.5)
    for i, pip in ipairs(r.pips) do
        local _, _, _, px = pip:GetPoint(1)
        T.near(px, (i - 1) * (w + gap), 0.01, "pip " .. i)
        T.near(pip:GetHeight(), 8, 0.5)
    end
    T.eq(filled(r), 2)
    T.falsy(r.holder:IsShown(), "no handle while it sits on the frame")
    T.eq(#stub.errors, 0, errors())
end)

local WHO = {
    { "PALADIN", 1, "holyPower" }, { "PALADIN", 3, "holyPower" },
    { "ROGUE", 2, "comboPoints" },
    { "DEATHKNIGHT", 2, "runes" },
    { "WARLOCK", 1, "soulShards" }, { "WARLOCK", 3, "soulShards" },
    { "MONK", 3, "chi" }, { "MONK", 1, "stagger" }, { "MONK", 2, "" },
    { "MAGE", 1, "arcaneCharges" }, { "MAGE", 2, "" },
    { "EVOKER", 1, "essence" }, { "EVOKER", 3, "ebonMight essence" },
    { "DEMONHUNTER", 3, "soulFragments" }, { "DEMONHUNTER", 1, "" },
    { "WARRIOR", 1, "" }, { "HUNTER", 1, "" },
}

T.test("resources: every class and spec shows what the game's player frame shows", function()
    for _, who in ipairs(WHO) do
        local _, _, Res = login(who[1], who[2])
        T.eq(shown(Res), who[3], who[1] .. " spec " .. who[2])
        T.eq(#stub.errors, 0, who[1] .. ": " .. errors())
    end
end)

T.test("resources: a class without one makes nothing and listens to nothing", function()
    local DUI, _, Res = login("WARRIOR", 1)
    T.eq(classRows(Res), 0)
    if #Res.order == 0 then T.isnil(Res.events, "no event frame") end
    for _, kind in ipairs({ "holyPower", "comboPoints", "runes", "mana" }) do
        T.isnil(_G["DaylightUIResource_" .. kind])
        T.isnil(DUI.Movers.Get(Res.KeyFor(kind)))
    end
end)

T.test("resources: only your class's rows are made", function()
    local DUI, _, Res = login("MONK", 3)
    T.truthy(Res.rows.chi); T.truthy(Res.rows.stagger)
    T.eq(classRows(Res), 2)
    T.isnil(DUI.Movers.Get(Res.KeyFor("holyPower")))
end)

T.test("resources: a spec swap shows the new spec's resource and hides the old", function()
    local _, _, Res = login("MONK", 3, { powers = { [P.Chi] = 1 }, maxPowers = { [P.Chi] = 5 } })
    T.eq(shown(Res), "chi")
    RW.SetSpec(1)
    T.eq(shown(Res), "stagger")
    RW.SetSpec(2)
    T.eq(shown(Res), "")
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: a warlock under level 10 has no shards yet, and gets them at 10", function()
    local _, _, Res = login("WARLOCK", 1, { level = 9 })
    T.eq(shown(Res), "")
    stub.units.player.level = 10
    stub.FireEvent("PLAYER_LEVEL_UP", 10)
    stub.RunTimers()
    T.eq(shown(Res), "soulShards")
end)

-- ---------------------------------------------------------------------
-- WoW: Forever
-- ---------------------------------------------------------------------

T.test("forever: no class resources: nothing built, no settings, no handles, the target's combo row as before", function()
    local DUI, ns, Res = login("ROGUE", 1, { comboPoints = 2 }, "forever")
    T.falsy(Res.built)
    T.eq(#Res.order, 0)
    T.isnil(Res.events)
    T.isnil(ns.DEFAULTS.resources, "no settings table")
    T.isnil(DUI.Movers.Get(Res.KeyFor("comboPoints")))
    T.isnil(_G.DaylightUIResource_comboPoints)
    T.truthy(ns.combo, "the target's combo row")
    T.falsy(DUI.Gradients.Has("RES_HOLYPOWER"), "no Gradients page section")
    T.truthy(DUI.SetTestMode(true))
    DUI.SetTestMode(false)
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: a retail rogue has one combo row, on the player frame", function()
    local _, ns, Res = login("ROGUE", 1, { powers = { [P.ComboPoints] = 3 }, maxPowers = { [P.ComboPoints] = 5 } })
    T.isnil(ns.combo, "the target's row is Forever's")
    T.truthy(Res.rows.comboPoints)
    T.eq(filled(Res.rows.comboPoints), 3)
end)

-- ---------------------------------------------------------------------
-- Counts
-- ---------------------------------------------------------------------

T.test("resources: a count that goes secret in a fight still fills the right pips", function()
    local _, _, Res = login("PALADIN", 3, { powers = { [P.HolyPower] = 1 }, maxPowers = { [P.HolyPower] = 5 } })
    local r = Res.rows.holyPower
    stub.EnterCombat()
    RW.SetPower(P.HolyPower, "HOLY_POWER", 4)
    T.truthy(issecretvalue(r.pips[1].bar.__value), "the count went in whole, secret")
    T.eq(filled(r), 4)
    T.eq(#r.pips, 5, "the row keeps its points while the maximum reads secret")
    stub.LeaveCombat()
    stub.SetRestriction("Encounter", true)
    RW.SetPower(P.HolyPower, "HOLY_POWER", 5)
    T.eq(filled(r), 5)
    stub.SetRestriction("Encounter", false)
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: another power's event changes nothing, the resource's own redraws", function()
    local _, _, Res = login("PALADIN", 3, { powers = { [P.HolyPower] = 1 }, maxPowers = { [P.HolyPower] = 5 } })
    local r = Res.rows.holyPower
    stub.units.player.powers[P.HolyPower] = 3
    stub.FireEvent("UNIT_POWER_FREQUENT", "player", "MANA")
    T.eq(filled(r), 1)
    stub.FireEvent("UNIT_POWER_FREQUENT", "player", "HOLY_POWER")
    T.eq(filled(r), 3)
end)

T.test("resources: more maximum points (a talent) adds pips, and the row stays as wide", function()
    local _, _, Res = login("ROGUE", 1, { powers = { [P.ComboPoints] = 2 }, maxPowers = { [P.ComboPoints] = 5 } })
    local r = Res.rows.comboPoints
    T.eq(#r.pips, 5)
    local wide = r:GetWidth()
    stub.units.player.maxPowers[P.ComboPoints] = 7
    stub.FireEvent("UNIT_MAXPOWER", "player", "COMBO_POINTS")
    stub.RunTimers()
    T.eq(#r.pips, 7)
    T.truthy(r.pips[7]:IsShown())
    T.near(r:GetWidth(), wide, 7)
    stub.units.player.maxPowers[P.ComboPoints] = 5
    stub.FireEvent("UNIT_MAXPOWER", "player", "COMBO_POINTS")
    stub.RunTimers()
    T.eq(#r.pips, 5)
    T.falsy(r.all[7]:IsShown())
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: more points in a fight wait for its end, then the pips are added", function()
    local _, _, Res = login("ROGUE", 1, { powers = { [P.ComboPoints] = 2 }, maxPowers = { [P.ComboPoints] = 5 } })
    local r = Res.rows.comboPoints
    stub.EnterCombat()
    stub.units.player.maxPowers[P.ComboPoints] = 6
    stub.FireEvent("UNIT_MAXPOWER", "player", "COMBO_POINTS")
    stub.RunTimers()
    T.eq(#r.pips, 5)
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(#r.pips, 6)
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: holy power lights up from the third point", function()
    local _, _, Res = login("PALADIN", 3, { powers = { [P.HolyPower] = 2 }, maxPowers = { [P.HolyPower] = 5 } })
    local r = Res.rows.holyPower
    local function lit()
        local n = 0
        for _, pip in ipairs(r.pips) do
            if pip.ready:IsShown() and stub.Plain(pip.ready.__value) >= pip.ready.__max then n = n + 1 end
        end
        return n
    end
    T.eq(lit(), 0)
    RW.SetPower(P.HolyPower, "HOLY_POWER", 3)
    T.eq(lit(), 3, "all three at once")
    RW.SetPower(P.HolyPower, "HOLY_POWER", 4)
    T.eq(lit(), 4)
    stub.EnterCombat()
    RW.SetPower(P.HolyPower, "HOLY_POWER", 2)
    T.eq(lit(), 0, "secret too")
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: a rogue's charged points wear their own color, and none while the list is secret", function()
    local DUI, _, Res = login("ROGUE", 1, { powers = { [P.ComboPoints] = 1 }, maxPowers = { [P.ComboPoints] = 5 }, charged = { 2, 4 } })
    local r = Res.rows.comboPoints
    stub.FireEvent("UNIT_POWER_POINT_CHARGE", "player")
    local c = DUI:Get("UnitFrames", "resources.comboPoints.chargedColor")
    local want = { DUI.Style.Soften(c[1], c[2], c[3]) }
    T.near(r.pips[2].color[1], want[1], 0.01); T.near(r.pips[4].color[3], want[3], 0.01)
    T.truthy(math.abs(r.pips[1].color[3] - want[3]) > 0.05, "the others keep theirs")
    stub.units.player.charged = nil
    stub.FireEvent("UNIT_POWER_POINT_CHARGE", "player")
    T.truthy(math.abs(r.pips[2].color[3] - want[3]) > 0.05, "back to normal")
    stub.units.player.charged = { 3 }
    stub.EnterCombat()
    stub.FireEvent("UNIT_POWER_POINT_CHARGE", "player")
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: Destruction's shards fill by tenths, the other specs by whole shards", function()
    local _, _, Res = login("WARLOCK", 3, { powers = { [P.SoulShards] = 25 }, maxPowers = { [P.SoulShards] = 5 },
                                            powerMods = { [P.SoulShards] = 10 } })
    local r = Res.rows.soulShards
    T.eq(r.pips[3].bar.__min, 20); T.eq(r.pips[3].bar.__max, 30)
    T.eq(stub.Plain(r.pips[3].bar.__value), 25, "half of the third shard")
    T.eq(filled(r), 2)
    RW.SetSpec(1)
    T.eq(r.pips[3].bar.__min, 2); T.eq(r.pips[3].bar.__max, 3)
    T.eq(filled(r), 2)
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: a druid has combo points only on energy, and they come and go with the form", function()
    local _, _, Res = login("DRUID", 2, { powers = { [P.ComboPoints] = 2 }, maxPowers = { [P.ComboPoints] = 5 } })
    T.eq(shown(Res), "")
    T.isnil(Res.rows.mana, "a druid's extra mana is the strip under the power bar")
    stub.units.player.powerType, stub.units.player.powerToken = 3, "ENERGY"
    stub.FireEvent("UNIT_DISPLAYPOWER", "player")
    T.eq(shown(Res), "comboPoints")
    T.eq(filled(Res.rows.comboPoints), 2)
    stub.units.player.powerType, stub.units.player.powerToken = 0, "MANA"
    stub.FireEvent("UNIT_DISPLAYPOWER", "player")
    T.eq(shown(Res), "")
end)

T.test("resources: a shadow priest and an elemental shaman get the extra mana bar, a holy priest none", function()
    local _, _, Res = login("PRIEST", 3, { powerType = 13, powerToken = "INSANITY", powers = { [0] = 400 }, maxPowers = { [0] = 1000 } })
    T.eq(shown(Res), "mana")
    local bar = Res.rows.mana.pips[1].bar
    T.eq(bar.__max, 1000); T.eq(stub.Plain(bar.__value), 400)
    stub.EnterCombat()
    RW.SetPower(0, "MANA", 300)
    T.eq(stub.Plain(bar.__value), 300, "secret value and maximum go in whole")
    T.eq(#stub.errors, 0, errors())
    _, _, Res = login("PRIEST", 2)
    T.eq(shown(Res), "")
    _, _, Res = login("SHAMAN", 1, { powerType = 11, powerToken = "MAELSTROM" })
    T.eq(shown(Res), "mana")
end)

T.test("resources: in a vehicle the rows hide, and come back after", function()
    local _, _, Res = login("PALADIN", 3)
    stub.units.player.vehicle = true
    stub.FireEvent("UNIT_ENTERED_VEHICLE", "player")
    T.eq(shown(Res), "")
    stub.units.player.vehicle = nil
    stub.FireEvent("UNIT_EXITED_VEHICLE", "player")
    T.eq(shown(Res), "holyPower")
end)

T.test("resources: switched off, a row is gone; back on, it is back", function()
    local DUI, _, Res = login("PALADIN", 3)
    DUI:Set("UnitFrames", "resources.holyPower.enabled", false)
    stub.RunTimers()
    T.eq(shown(Res), "")
    T.eq(DUI.Movers.Get(Res.KeyFor("holyPower")).active(), false)
    DUI:Set("UnitFrames", "resources.holyPower.enabled", true)
    stub.RunTimers()
    T.eq(shown(Res), "holyPower")
end)

-- ---------------------------------------------------------------------
-- Runes
-- ---------------------------------------------------------------------

local function runes(list)
    local out = {}
    for i = 1, 6 do out[i] = list[i] or { ready = true } end
    return out
end

T.test("resources: runes show ready ones first, then the one back soonest, each filled by the client", function()
    local _, _, Res = login("DEATHKNIGHT", 2, { runes = runes({ [1] = { start = 90, duration = 10, ready = false },
                                                               [4] = { start = 95, duration = 10, ready = false } }) })
    local r = Res.rows.runes
    T.eq(#r.pips, 6)
    for i = 1, 4 do
        T.falsy(r.pips[i].bar.timed, "pip " .. i .. " is a ready rune")
        T.eq(r.pips[i].bar.__value, 1)
    end
    local five, six = r.pips[5].bar, r.pips[6].bar
    T.truthy(five.timed and six.timed, "the two recharging runes run on the client's timer")
    T.eq(five.__timer[1]:GetStartTime(), 90, "the one back soonest first")
    T.eq(six.__timer[1]:GetStartTime(), 95)
    T.eq(five.__timer[1]:GetTotalDuration(), 10)
    T.eq(five.__timer[3], Enum.StatusBarTimerDirection.ElapsedTime)
    stub.units.player.runes[1].ready = true
    stub.FireEvent("RUNE_POWER_UPDATE", 1, false)
    T.falsy(r.pips[5].bar.timed)
    T.truthy(r.pips[6].bar.timed)
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: runes take their spec's color", function()
    local _, _, Res = login("DEATHKNIGHT", 1, { runes = runes({}) })
    local r = Res.rows.runes
    local blood = r.pips[1].color[1]
    RW.SetSpec(2)
    T.truthy(r.pips[1].color[1] < blood - 0.2, "frost is not red")
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: runes that can't be read in a fight show bright or dim by the game's own flag, no error", function()
    local _, _, Res = login("DEATHKNIGHT", 2, { runes = runes({ [2] = { start = 90, duration = 10, ready = false } }) })
    local r = Res.rows.runes
    -- The game's docs keep rune cooldowns plain; this is the fallback should a
    -- build hide them.
    local real = _G.GetRuneCooldown
    _G.GetRuneCooldown = function(i)
        local s, d, ready = real(i)
        return stub.Secret(s), stub.Secret(d), stub.Secret(ready)
    end
    stub.FireEvent("RUNE_POWER_UPDATE", 2, false)
    _G.GetRuneCooldown = real
    for i = 1, 6 do
        T.falsy(r.pips[i].bar.timed, "no timer from a secret")
        T.eq(r.pips[i].bar.__value, 1)
    end
    T.eq(#stub.errors, 0, errors())
end)

-- ---------------------------------------------------------------------
-- Essence, stagger, fragments, Ebon Might
-- ---------------------------------------------------------------------

T.test("resources: the next essence fills on the client's timer, and not while the count is secret", function()
    local _, _, Res = login("EVOKER", 1, { powers = { [P.Essence] = 2 }, maxPowers = { [P.Essence] = 5 },
                                           partial = { [P.Essence] = 500 }, regen = { [P.Essence] = 0.25 } })
    local r = Res.rows.essence
    T.eq(filled(r), 2)
    local o = r.pips[3].refill
    T.truthy(o:IsShown() and o.timed, "the third essence is coming back")
    T.eq(o.__timer[1]:GetTotalDuration(), 4, "one essence every four seconds")
    T.near(o.__timer[1]:GetStartTime(), GetTime() - 2, 0.01, "half way there")
    T.falsy(r.pips[4].refill:IsShown())
    RW.SetPower(P.Essence, "ESSENCE", 5)
    T.falsy(r.pips[3].refill:IsShown(), "full: nothing refills")
    stub.EnterCombat()
    RW.SetPower(P.Essence, "ESSENCE", 3)
    T.eq(filled(r), 3)
    for i = 1, 5 do T.falsy(r.pips[i].refill:IsShown(), "whole points only while secret") end
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: stagger is green, yellow from 30% of your health, red from 60%", function()
    local _, _, Res = login("MONK", 1, { stagger = 100 })
    local r = Res.rows.stagger
    local bar = r.pips[1].bar
    stub.FireEvent("UNIT_AURA", "player", {})
    T.eq(bar.__max, 1000); T.eq(stub.Plain(bar.__value), 100)
    T.eq(r.step, 1)
    stub.units.player.stagger = 300
    stub.FireEvent("UNIT_AURA", "player", {})
    T.eq(r.step, 2)
    stub.units.player.stagger = 600
    stub.FireEvent("UNIT_AURA", "player", {})
    T.eq(r.step, 3)
    T.near(r.pips[1].color[2], 0.42, 0.25, "red")
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: stagger is read only while there is some, never when idle", function()
    local _, _, Res = login("MONK", 1, { stagger = 0 })
    local r = Res.rows.stagger
    stub.FireEvent("UNIT_AURA", "player", {})
    T.isnil(r.poll, "no ticker with nothing staggered")
    stub.units.player.stagger = 200
    stub.FireEvent("UNIT_AURA", "player", {})
    T.truthy(r.poll, "polled while it drains")
    stub.units.player.stagger = 50
    stub.RunTickers()
    T.eq(stub.Plain(r.pips[1].bar.__value), 50, "the drain shows without an event")
    stub.units.player.stagger = 0
    stub.RunTickers()
    T.isnil(r.poll, "and stops at nothing")
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: secret stagger goes in whole, and the game picks the color through the threshold bars", function()
    local _, _, Res = login("MONK", 1, { stagger = 100 })
    local r = Res.rows.stagger
    local real = _G.UnitStagger
    _G.UnitStagger = function(u) return stub.Secret(real(u)) end
    stub.units.player.stagger = 700
    stub.FireEvent("UNIT_AURA", "player", {})
    local pip = r.pips[1]
    T.truthy(issecretvalue(pip.bar.__value))
    T.truthy(pip.steps[2]:IsShown() and pip.steps[3]:IsShown())
    T.eq(pip.steps[2].__min, 300); T.eq(pip.steps[3].__min, 600)
    T.eq(stub.Plain(pip.steps[3].__value), 700, "past the red line: the red bar draws")
    _G.UnitStagger = real
    stub.FireEvent("UNIT_AURA", "player", {})
    T.falsy(pip.steps[2]:IsShown(), "plain again: one bar in the step's color")
    T.eq(r.step, 3)
    if r.poll then r.poll:Cancel() end
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: Devourer's fragments count Dark Heart, then Silence the Whispers in the form, and keep what shows in a fight", function()
    local K
    local _, ns, Res = login("DEMONHUNTER", 3, { maxStacks = 35, starCost = 30 })
    K = DaylightUI.ResourceKinds
    local r = Res.rows.soulFragments
    local bar = r.pips[1].bar
    stub.SetAuras("player", "HELPFUL", { { spellId = K.DARK_HEART, applications = 12 } })
    stub.FireEvent("UNIT_AURA", "player", {})
    T.eq(bar.__max, 35); T.eq(bar.__value, 12)
    stub.SetAuras("player", "HELPFUL", { { spellId = K.VOID_META, applications = 0 }, { spellId = K.SILENCE_WHISPERS, applications = 9 } })
    stub.FireEvent("UNIT_AURA", "player", {})
    T.eq(bar.__max, 30); T.eq(bar.__value, 9)
    T.truthy(r.form, "the form's color")
    stub.EnterCombat()
    stub.FireEvent("UNIT_AURA", "player", {})
    T.eq(bar.__value, 9, "hidden by the game mid-fight: the bar keeps what it showed")
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: Ebon Might's bar is the game's own aura button, filled and timed by the client", function()
    local _, ns, Res = login("EVOKER", 3)
    local r = Res.rows.ebonMight
    T.truthy(r.aura, "a container for the one buff")
    local group = r.aura.__groups and r.aura.__groups.ebon
    T.truthy(group, "its aura group")
    T.eq(group.opts.candidateFilters.includeSpellIDs[1], DaylightUI.ResourceKinds.EBON_MIGHT)
    T.eq(group.opts.maxFrameCount, 1)
    T.eq(#stub.errors, 0, errors())
end)

-- ---------------------------------------------------------------------
-- Test mode
-- ---------------------------------------------------------------------

T.test("resources: test mode shows a sample on every row your class has, and puts the real count back after", function()
    local DUI, _, Res = login("MONK", 3, { powers = { [P.Chi] = 1 }, maxPowers = { [P.Chi] = 5 } })
    T.truthy(DUI.SetTestMode(true))
    stub.RunTimers()
    T.eq(shown(Res), "chi stagger", "whatever the spec")
    local yChi, yStagger = select(5, Res.rows.chi:GetPoint(1)), select(5, Res.rows.stagger:GetPoint(1))
    T.truthy(math.abs(yChi - yStagger) >= Res.HEIGHT, "each in its own place, not one over the other")
    T.eq(filled(Res.rows.chi), 3)
    DUI.SetTestMode(false)
    stub.RunTimers()
    T.eq(shown(Res), "chi")
    T.eq(filled(Res.rows.chi), 1)
    T.eq(#stub.errors, 0, errors())
end)

-- ---------------------------------------------------------------------
-- Placement
-- ---------------------------------------------------------------------

local HOLY = { powers = { [P.HolyPower] = 2 }, maxPowers = { [P.HolyPower] = 5 } }
local function set(DUI, key, v)
    DUI:Set("UnitFrames", "resources." .. key, v)
    stub.RunTimers()
end

T.test("resources: below goes under the player frame, past what hangs at its foot", function()
    local DUI, ns, Res = login("PALADIN", 3, HOLY)
    local r, f = Res.rows.holyPower, ns.frames.player
    set(DUI, "holyPower.side", "below")
    local p, rel, rp, x, y = r:GetPoint(1)
    T.eq(p, "TOP"); T.eq(rel, f); T.eq(rp, "BOTTOM"); T.eq(x, 0)
    T.near(y, -Res.CLEAR - (f.foot or 0), 0.01)
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: below follows the power bar when that stands on its own", function()
    local DUI, ns, Res = login("PALADIN", 3, HOLY)
    local r, f = Res.rows.holyPower, ns.frames.player
    DUI:Set("UnitFrames", "player.powerAt", "free")
    set(DUI, "holyPower.side", "below")
    local p, rel, rp, _, y = r:GetPoint(1)
    T.eq(rel, f.freePower, "under the power bar")
    T.eq(p, "TOP"); T.eq(rp, "BOTTOM"); T.near(y, -Res.CLEAR, 0.01)
    T.near(r:GetWidth(), f.freePower:GetWidth() - Res.INSET, 5, "as wide as the bar it sits under, less 16")
    set(DUI, "holyPower.side", "above")
    T.eq(select(2, r:GetPoint(1)), f, "above stays on the frame")
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: on its own it has a handle, its own width, and the row sits on it", function()
    local DUI, _, Res = login("PALADIN", 3, HOLY)
    local r = Res.rows.holyPower
    local key = Res.KeyFor("holyPower")
    T.truthy(DUI.Movers.Get(key).suspended, "no handle on the frame")
    T.eq(DUI.Movers.Get(key).active(), false)
    set(DUI, "holyPower.anchor", "free")
    T.falsy(DUI.Movers.Get(key).suspended)
    T.eq(DUI.Movers.Get(key).active(), true)
    T.truthy(r.holder:IsShown())
    T.eq(select(2, r:GetPoint(1)), r.holder)
    T.eq(r:GetParent(), r.holder)
    T.near(r:GetWidth(), 200, 5, "its own width")
    set(DUI, "holyPower.width", 300)
    T.near(r:GetWidth(), 300, 5)
    T.near(r.holder:GetWidth(), r:GetWidth(), 0.01, "the handle is the row's size")
    set(DUI, "holyPower.height", 14)
    T.near(r.pips[1]:GetHeight(), 14, 0.5)
    set(DUI, "holyPower.gap", 8)
    local _, _, _, second = r.pips[2]:GetPoint(1)
    T.near(second - r.pips[1]:GetWidth(), 8, 0.5)
    set(DUI, "holyPower.enabled", false)
    T.falsy(r.holder:IsShown(), "off: no row, no handle")
    T.eq(DUI.Movers.Get(key).active(), false)
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: on the personal display only while that is on, else back on the player frame", function()
    local DUI, ns, Res = login("PALADIN", 3, HOLY)
    local r = Res.rows.holyPower
    set(DUI, "holyPower.anchor", "personal")
    T.eq(select(2, r:GetPoint(1)), ns.frames.player, "the display is off: the pick is kept, the row stays on the frame")
    T.eq(DUI:Get("UnitFrames", "resources.holyPower.anchor"), "personal")
    DUI:Set("UnitFrames", "personal.enabled", true)
    stub.RunTimers()
    local display = ns.Personal.frame
    T.eq(select(2, r:GetPoint(1)), display)
    T.near(r:GetWidth(), display:GetWidth() - Res.INSET, 5)
    set(DUI, "holyPower.side", "below")
    T.eq((r:GetPoint(1)), "TOP")
    T.truthy((display.comboReach or 0) >= r:GetHeight(), "what docks under the display starts past the row")
    DUI:Set("UnitFrames", "personal.enabled", false)
    stub.RunTimers()
    T.eq(select(2, r:GetPoint(1)), ns.frames.player)
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: two rows on the same side stack, neither covers the other", function()
    local _, ns, Res = login("EVOKER", 3, { powers = { [P.Essence] = 2 }, maxPowers = { [P.Essence] = 5 } })
    local a, b = Res.rows.essence, Res.rows.ebonMight
    local _, relA, _, _, yA = a:GetPoint(1)
    local _, relB, _, _, yB = b:GetPoint(1)
    T.eq(relA, ns.frames.player); T.eq(relB, ns.frames.player)
    T.near(yB - yA, a:GetHeight() + Res.CLEAR, 0.01, "the second sits over the first")
end)

T.test("resources: a row not matching the frame's width lines up by its side, and nudges move it", function()
    local DUI, _, Res = login("PALADIN", 3, HOLY)
    local r = Res.rows.holyPower
    set(DUI, "holyPower.stretch", false)
    set(DUI, "holyPower.width", 120)
    T.near(r:GetWidth(), 120, 5)
    T.eq((r:GetPoint(1)), "BOTTOM")
    set(DUI, "holyPower.align", "inner")
    T.eq((r:GetPoint(1)), "BOTTOMRIGHT")
    set(DUI, "holyPower.align", "outer")
    T.eq((r:GetPoint(1)), "BOTTOMLEFT")
    local _, _, _, x0, y0 = r:GetPoint(1)
    set(DUI, "holyPower.x", 7); set(DUI, "holyPower.y", -4)
    local _, _, _, x1, y1 = r:GetPoint(1)
    T.eq(x1 - x0, 7); T.eq(y1 - y0, -4)
end)

T.test("resources: a setting changed in a fight waits for its end, the protected frame untouched", function()
    local DUI, ns, Res = login("PALADIN", 3, HOLY)
    local r = Res.rows.holyPower
    stub.EnterCombat()
    DUI:Set("UnitFrames", "resources.holyPower.side", "below")
    stub.RunTimers()
    T.eq((r:GetPoint(1)), "BOTTOM", "not moved in the fight")
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq((r:GetPoint(1)), "TOP")
    T.eq(#stub.errors, 0, errors())
end)

-- ---------------------------------------------------------------------
-- Fade
-- ---------------------------------------------------------------------

T.test("resources: on the frame it fades with the player frame; on its own it can have its own fade", function()
    local DUI, ns, Res = login("PALADIN", 3, HOLY)
    local r, f = Res.rows.holyPower, ns.frames.player
    T.falsy(ns.FadesAlone(f, r.holder))
    set(DUI, "holyPower.ownFade", true)
    T.falsy(ns.FadesAlone(f, r.holder), "on the frame its own fade means nothing")
    T.isnil(r.fadeArea, "no fade area made for it")
    set(DUI, "holyPower.anchor", "free")
    T.truthy(ns.FadesAlone(f, r.holder))
    T.truthy(r.fadeArea, "its own area")
    set(DUI, "holyPower.ownFade", false)
    T.falsy(ns.FadesAlone(f, r.holder), "back with the frame")
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: with its own fade, Fade when empty takes it out once it has been empty for the delay", function()
    local DUI, _, Res = login("PALADIN", 3, { powers = { [P.HolyPower] = 0 }, maxPowers = { [P.HolyPower] = 5 } })
    local r = Res.rows.holyPower
    set(DUI, "holyPower.anchor", "free")
    set(DUI, "holyPower.ownFade", true)
    set(DUI, "holyPower.fade.empty", true)
    set(DUI, "holyPower.fade.alpha", 0.2)
    set(DUI, "holyPower.fade.delay", 2)
    local function settle(secs)
        stub.Advance(secs or 3)
        stub.RunTimers()
        DUI.Fade.Step()
        for _ = 1, 120 do stub.RunOnUpdate(DUI.Fade.driver, 1 / 60) end
    end
    settle(0)
    settle(1)
    T.eq(r.holder:GetAlpha(), 1, "empty: waits for the delay first")
    settle()
    T.near(r.holder:GetAlpha(), 0.2, 0.01, "faded while empty")
    RW.SetPower(P.HolyPower, "HOLY_POWER", 2)
    settle(0)
    T.eq(r.holder:GetAlpha(), 1, "back with a point")
    set(DUI, "holyPower.fade.full", true)
    RW.SetPower(P.HolyPower, "HOLY_POWER", 5)
    settle(0)
    settle()
    T.near(r.holder:GetAlpha(), 0.2, 0.01, "and at full with Fade when full")
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: in a fade group with its own fade off, Fade when empty and full rest", function()
    local DUI, _, Res = login("PALADIN", 3, { powers = { [P.HolyPower] = 0 }, maxPowers = { [P.HolyPower] = 5 } })
    local r = Res.rows.holyPower
    local function settle()
        for _ = 1, 2 do
            stub.Advance(3)
            stub.RunTimers()
            DUI.Fade.Step()
            for _ = 1, 120 do stub.RunOnUpdate(DUI.Fade.driver, 1 / 60) end
        end
    end
    set(DUI, "holyPower.anchor", "free")
    set(DUI, "holyPower.ownFade", true)
    set(DUI, "holyPower.fade.empty", true)
    set(DUI, "holyPower.fade.full", true)
    set(DUI, "holyPower.fade.alpha", 0.2)
    set(DUI, "holyPower.fade.delay", 1)
    settle()
    T.near(r.holder:GetAlpha(), 0.2, 0.01, "its own fade on: faded while empty")
    set(DUI, "holyPower.ownFade", false)
    DUI.Fade.JoinGroup(DUI.Fade.NewGroup("Bars"), "UnitFrames:" .. Res.Path("holyPower") .. ".fade")
    settle()
    T.eq(r.holder:GetAlpha(), 1, "empty: stays with its group")
    RW.SetPower(P.HolyPower, "HOLY_POWER", 5)
    settle()
    T.eq(r.holder:GetAlpha(), 1, "full: stays with its group")
    set(DUI, "holyPower.ownFade", true)
    settle()
    T.near(r.holder:GetAlpha(), 0.2, 0.01, "its own fade on: faded at full again")
    T.eq(#stub.errors, 0, errors())
end)

-- ---------------------------------------------------------------------
-- The look: every setting does something
-- ---------------------------------------------------------------------

local function near3(c, want, msg)
    T.near(c[1], want[1], 0.02, msg); T.near(c[2], want[2], 0.02, msg); T.near(c[3], want[3], 0.02, msg)
end

T.test("resources: each color mode paints the pips its way", function()
    local DUI, ns, Res = login("PALADIN", 3, HOLY)
    local r, S, G = Res.rows.holyPower, DUI.Style, DUI.Gradients
    local kind = DaylightUI.ResourceKinds.BY_ID.holyPower
    near3(r.pips[1].color, { S.Soften(kind.color[1], kind.color[2], kind.color[3]) }, "the game's own color to start with")
    set(DUI, "holyPower.color", { 0.2, 0.8, 0.4 })
    set(DUI, "holyPower.colorMode", "color")
    near3(r.pips[3].color, { S.Soften(0.2, 0.8, 0.4) }, "one color")
    set(DUI, "holyPower.colorMode", "class")
    near3(r.pips[3].color, { S.ClassColor("PALADIN") }, "class color")
    set(DUI, "holyPower.colorMode", "gradient")
    T.truthy(G.Has("RES_HOLYPOWER"), "its pair on the Gradients page")
    near3(r.pips[2].color, { G.Mid("RES_HOLYPOWER") }, "the pair's middle")
    T.truthy(r.pips[2].pair, "painted as a pair")
    set(DUI, "holyPower.colorMode", "points")
    near3(r.pips[2].color, { G.Mid("COMBO_2") }, "a pair per point")
    set(DUI, "holyPower.colorMode", "blend")
    local full = DUI:Get("UnitFrames", "resources.holyPower.fullColor")
    near3(r.pips[1].color, { S.Soften(0.2, 0.8, 0.4) }, "from your color")
    near3(r.pips[5].color, { S.Soften(full[1], full[2], full[3]) }, "to the full color")
    set(DUI, "holyPower.customGradient", { n = 2, c1 = { 1, 0, 0 }, c2 = { 0, 0, 1 } })
    set(DUI, "holyPower.colorMode", "customGradient")
    T.truthy(r.pips[1].color[1] > r.pips[5].color[1], "your own colors run along the row")
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: the last point and the whole row can take the full color", function()
    local DUI, _, Res = login("PALADIN", 3, HOLY)
    local r = Res.rows.holyPower
    local full = DUI:Get("UnitFrames", "resources.holyPower.fullColor")
    local want = { DUI.Style.Soften(full[1], full[2], full[3]) }
    T.truthy(math.abs(r.pips[5].color[2] - want[2]) > 0.1, "off to start with")
    T.falsy(r.pips[1].full:IsShown())
    set(DUI, "holyPower.fullRed", true)
    near3(r.pips[5].color, want, "the last point")
    T.falsy(r.pips[1].full:IsShown())
    set(DUI, "holyPower.fullAll", true)
    T.truthy(r.pips[1].full:IsShown(), "the overlay that fills only at the last point")
    T.eq(r.pips[1].full.__min, 4); T.eq(r.pips[1].full.__max, 5)
end)

T.test("resources: its own border, ends and angle", function()
    local DUI, _, Res = login("PALADIN", 3, HOLY)
    local r = Res.rows.holyPower
    local function inset() return select(4, r.pips[1].bar:GetPoint(1)) end
    local px = DUI.Pixel.Px(r, 1)
    T.near(inset(), 2 * px, 0.01, "a 2 px border to start with")
    T.truthy(r.cut > 0, "angled ends")
    set(DUI, "holyPower.shell.own", true)
    set(DUI, "holyPower.shell.borderPx", 4)
    T.near(inset(), 4 * px, 0.01)
    set(DUI, "holyPower.shell.borderPx", 0)
    T.eq(inset(), 0, "no border")
    local cut = r.cut
    set(DUI, "holyPower.ownAngle", true)
    set(DUI, "holyPower.lean", 0.8)
    T.truthy(r.cut > cut, "its own, steeper angle")
    set(DUI, "holyPower.slant", false)
    set(DUI, "holyPower.slantOuter", false)
    T.eq(r.cut, 0, "both ends straight")
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: its own texture, and the empty part's color and opacity", function()
    local DUI, _, Res = login("PALADIN", 3, HOLY)
    local r = Res.rows.holyPower
    local bar = r.pips[1].bar
    local back = DUI.Style.BarBack(bar)
    local function file(x) local t = x:GetStatusBarTexture(); return (t and t.__texture) or x.__barTexture end
    local before = file(bar)
    set(DUI, "holyPower.media.bar", "glass")
    T.truthy(file(bar) ~= before, "its own texture")
    T.eq(file(bar), DUI.Style.BarFile("fill", "uf.res.holyPower"))
    set(DUI, "holyPower.back", "custom")
    set(DUI, "holyPower.backColor", { 0.5, 0.1, 0.9 })
    set(DUI, "holyPower.backAlpha", 0.3)
    local cr, cg, cb, ca = back:GetVertexColor()
    T.near(cr, 0.5, 0.02); T.near(cg, 0.1, 0.02); T.near(cb, 0.9, 0.02); T.near(ca, 0.3, 0.02)
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: a bar's text shows the amount, in the format and place picked; points have none", function()
    local DUI, _, Res = login("MONK", 1, { stagger = 250 })
    local r = Res.rows.stagger
    T.falsy(r.text:IsShown(), "off to start with")
    set(DUI, "stagger.showText", true)
    T.truthy(r.text:IsShown())
    T.eq(r.text:GetText(), "250")
    set(DUI, "stagger.textFormat", "valuemax")
    T.eq(r.text:GetText(), "250 / 1000")
    T.eq((r.text:GetPoint(1)), "CENTER")
    set(DUI, "stagger.textPos", "inner")
    T.eq((r.text:GetPoint(1)), "RIGHT")
    local _, _, _, x0, y0 = r.text:GetPoint(1)
    set(DUI, "stagger.textX", 5); set(DUI, "stagger.textY", 3)
    local _, _, _, x1, y1 = r.text:GetPoint(1)
    T.eq(x1 - x0, 5); T.eq(y1 - y0, 3)
    set(DUI, "stagger.textSize", 14)
    T.eq(select(2, r.text:GetFont()), 14)
    if r.poll then r.poll:Cancel() end
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: a bar style of its own, and none on a new profile", function()
    local DUI, _, Res = login("PALADIN", 3, HOLY)
    local bar = Res.rows.holyPower.pips[1].bar
    T.isnil(DUI.BarFx.StyleOf(bar), "still to start with")
    DUI:Set("UnitFrames", "resources.holyPower.barFx.style", "flow")
    stub.RunTimers()
    T.eq(DUI.BarFx.StyleOf(bar), "flow")
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: bars dim while you are dead, like the game's", function()
    local _, _, Res = login("MONK", 1, { stagger = 0 })
    local r = Res.rows.stagger
    T.eq(r:GetAlpha(), 1)
    stub.units.player.dead = true
    stub.FireEvent("PLAYER_DEAD")
    T.near(r:GetAlpha(), Res.DEAD_ALPHA, 0.01)
    stub.units.player.dead = nil
    stub.FireEvent("PLAYER_ALIVE")
    T.eq(r:GetAlpha(), 1)
end)

T.test("resources: each has its place in the player frame's draw order, only your class's", function()
    local function has(list, v)
        for _, x in ipairs(list) do if x == v then return true end end
        return false
    end
    local _, ns, Res = login("PALADIN", 3, HOLY)
    local shownParts = ns.Layers.Shown("player")
    T.truthy(has(shownParts, Res.PartKey("holyPower")))
    T.falsy(has(shownParts, Res.PartKey("runes")))
    local part = ns.Layers.Find("player", Res.PartKey("holyPower"))
    T.eq(part.get(ns.frames.player), Res.rows.holyPower)
    T.eq(part.mover(), Res.KeyFor("holyPower"))
    _, ns, Res = login("ROGUE", 1, {}, "forever")
    T.isnil(ns.Layers.Find("player", Res.PartKey("holyPower")), "none on Forever")
end)

T.test("resources: moved up the draw order, the row draws over the part it passed", function()
    local DUI, ns, Res = login("PALADIN", 3, HOLY)
    local r = Res.rows.holyPower
    local key = Res.PartKey("holyPower")
    local stack = ns.Layers.Stack("player")
    for i, k in ipairs(stack) do if k == key then table.remove(stack, i) break end end
    table.insert(stack, 1, key)
    ns.Layers.Save("player", stack)
    stub.RunTimers()
    local f = ns.frames.player
    T.truthy(r:GetFrameLevel() > f.health:GetFrameLevel(), "over the health bar")
    T.eq(ns.Layers.Shown("player")[1], key)
    local _ = DUI
    T.eq(#stub.errors, 0, errors())
end)

-- ---------------------------------------------------------------------
-- A profile made on WoW: Forever, loaded on retail
-- ---------------------------------------------------------------------

local function copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = copy(v) end
    return out
end

-- The settings file a Forever player has from the last release, copied to retail.
local function foreverFile(change)
    local sv = copy(require("release_data").saved)
    for _, profile in pairs(sv.profileData) do
        T.isnil(profile.modules and profile.modules.UnitFrames and profile.modules.UnitFrames.resources,
            "made before class resources: nothing saved for them")
        if change then change(profile) end
    end
    return sv
end

local function loginWith(sv, class, spec, set)
    local DUI, ns = stub.Load({ game = "retail", module = true, before = function()
        stub.units.player = { name = "Me", isPlayer = true, class = class, level = 80, health = 1000, maxHealth = 1000,
                              powerType = class == "ROGUE" and 3 or 0, powerToken = class == "ROGUE" and "ENERGY" or "MANA",
                              mana = 500, maxMana = 1000, power = 0, maxPower = 100 }
        RW.Player({ class = class, spec = spec })
        RW.Resources(set)
        _G.DaylightUIDB = sv
    end })
    stub.RunTimers()
    return DUI, ns, ns.Resources
end

T.test("resources: a profile made on Forever shows the class resource the first time it loads on retail, at its default spot", function()
    local sv = foreverFile()
    local DUI, ns, Res = loginWith(sv, "PALADIN", 3, HOLY)
    T.truthy(next(DUI.DB.Active()) ~= nil, "the Forever profile is the one in use")
    local r = Res.rows.holyPower
    T.truthy(r and r:IsShown(), "on, with nothing asked")
    T.eq(DUI:Get("UnitFrames", "resources.holyPower.enabled"), true)
    local p, rel, rp = r:GetPoint(1)
    T.eq(p, "BOTTOM"); T.eq(rel, ns.frames.player); T.eq(rp, "TOP")
    T.eq(filled(r), 2)
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: Forever's combo points switched off does not switch retail's combo points off", function()
    local sv = foreverFile(function(profile)
        profile.modules = profile.modules or {}
        profile.modules.UnitFrames = profile.modules.UnitFrames or {}
        profile.modules.UnitFrames.combo = { enabled = false }
    end)
    local DUI, _, Res = loginWith(sv, "ROGUE", 1, { powers = { [P.ComboPoints] = 3 }, maxPowers = { [P.ComboPoints] = 5 } })
    T.eq(DUI:Get("UnitFrames", "combo.enabled"), false, "the Forever setting is as saved")
    T.truthy(Res.rows.comboPoints:IsShown(), "retail's row is its own setting, on")
    T.eq(filled(Res.rows.comboPoints), 3)
    T.eq(#stub.errors, 0, errors())
end)

-- ---------------------------------------------------------------------
-- Numbers: the seconds until a rune or a point is back, stagger as a percent
-- ---------------------------------------------------------------------

T.test("resources: a recharging rune can show the seconds left, off until asked for", function()
    local DUI, _, Res = login("DEATHKNIGHT", 2, { runes = runes({ [1] = { start = 90, duration = 10, ready = false } }) })
    local r = Res.rows.runes
    T.eq(DUI:Get("UnitFrames", "resources.runes.showTime"), false, "off on a new profile")
    for i = 1, 6 do T.isnil(r.pips[i].time, "nothing made for it while off") end
    set(DUI, "runes.showTime", true)
    local cd = r.pips[6].time
    T.truthy(cd, "the recharging rune has a countdown")
    T.eq(cd.__cooldown[1], 90); T.eq(cd.__cooldown[2], 10)
    T.falsy(cd.__hideNumbers, "its numbers show")
    T.falsy(cd.__drawSwipe, "numbers only, no dark sweep")
    for i = 1, 5 do T.isnil(r.pips[i].time and r.pips[i].time.__cooldown, "a ready rune has no number") end
    set(DUI, "runes.showTime", false)
    T.isnil(r.pips[6].time.__cooldown, "switched off: the number goes")
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: the rune time's size and nudges move its number", function()
    local DUI, _, Res = login("DEATHKNIGHT", 2, { runes = runes({ [1] = { start = 90, duration = 10, ready = false } }) })
    set(DUI, "runes.showTime", true)
    set(DUI, "runes.timeSize", 14)
    set(DUI, "runes.timeX", 3)
    set(DUI, "runes.timeY", -2)
    local pip = Res.rows.runes.pips[6]
    local fs = pip.time:GetCountdownFontString()
    T.eq(select(2, fs:GetFont()), 14)
    local p, rel, rp, x, y = fs:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(rel, pip.bar); T.eq(x, 3); T.eq(y, -2)
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: the essence coming back can show its seconds, and none while the count is secret", function()
    local DUI, _, Res = login("EVOKER", 1, { powers = { [P.Essence] = 2 }, maxPowers = { [P.Essence] = 5 },
                                             partial = { [P.Essence] = 500 }, regen = { [P.Essence] = 0.25 } })
    set(DUI, "essence.showTime", true)
    local r = Res.rows.essence
    local cd = r.pips[3].time
    T.truthy(cd and cd.__cooldown, "on the point filling")
    T.near(cd.__cooldown[1], GetTime() - 2, 0.01); T.eq(cd.__cooldown[2], 4)
    T.isnil(r.pips[4].time and r.pips[4].time.__cooldown)
    stub.EnterCombat()
    RW.SetPower(P.Essence, "ESSENCE", 3)
    for i = 1, 5 do T.isnil(r.pips[i].time and r.pips[i].time.__cooldown, "no number while the count is secret") end
    T.eq(#stub.errors, 0, errors())
end)

T.test("resources: stagger's text can be a percent of your health, and falls back to the amount while it is secret", function()
    local DUI, _, Res = login("MONK", 1, { stagger = 250 })
    set(DUI, "stagger.showText", true)
    set(DUI, "stagger.textFormat", "percent")
    local r = Res.rows.stagger
    stub.FireEvent("UNIT_AURA", "player", {})
    T.eq(r.text:GetText(), "25%")
    stub.EnterCombat()
    stub.FireEvent("UNIT_AURA", "player", {})
    T.truthy(r.text:IsShown(), "still a number in a fight")
    T.eq(#stub.errors, 0, errors())
end)
