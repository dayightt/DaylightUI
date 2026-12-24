-- Retail's skyriding charges (Skyriding.lua): one more resource row, shown on
-- a skyriding mount. Midnight has no vigor bar; the charges are Surge
-- Forward's spell charges. Nothing of it exists on WoW: Forever.
local stub = require("stub")
local RW = require("retailworld")
local SW = require("skyworld")

local function errors() return tostring(stub.errors[1]) end

-- A retail character. sky: the skyriding state it logs in with.
local function login(sky, class, game, saved)
    game = game or "retail"
    local DUI, ns = stub.Load({ game = game, module = true, before = function()
        stub.units.player = { name = "Daylight", isPlayer = true, class = class or "WARRIOR", level = 80, health = 1000,
                              maxHealth = 1000, powerType = 1, powerToken = "RAGE", power = 0, maxPower = 100 }
        if game == "retail" then
            RW.Player({ class = class or "WARRIOR", spec = 1 })
            RW.Resources()
        end
        SW.Install(sky)
        if saved then _G.DaylightUIDB = saved end
    end })
    stub.RunTimers()
    return DUI, ns, ns.Resources, ns.Skyriding
end

-- How many pips are full, the way a status bar draws a count.
local function filled(r)
    local n = 0
    for _, pip in ipairs(r.pips) do
        if stub.Plain(pip.bar.__value) >= pip.bar.__max then n = n + 1 end
    end
    return n
end

local function refilling(r)
    local out = {}
    for i, pip in ipairs(r.pips) do
        if pip.refill and pip.refill:IsShown() then out[#out + 1] = i end
    end
    return table.concat(out, " ")
end

T.test("skyriding: the fake game's charges are plain out of a fight and secret in one", function()
    login({ charges = 4 })
    local info = C_Spell.GetSpellCharges(SW.SURGE)
    T.eq(info.currentCharges, 4); T.eq(info.maxCharges, 6)
    T.isnil(C_Spell.GetSpellCharges(1))
    stub.EnterCombat()
    T.truthy(issecretvalue(C_Spell.GetSpellCharges(SW.SURGE)) or issecretvalue(C_Spell.GetSpellCharges(SW.SURGE).currentCharges))
    T.falsy(issecretvalue(C_PlayerInfo.GetGlidingInfo()))
    stub.LeaveCombat()
end)

T.test("skyriding: on a skyriding mount the row shows your charges, six pips", function()
    local _, _, Res = login({ charges = 4 })
    local r = Res.rows.skyriding
    T.truthy(r, "every class has the row")
    T.falsy(r:IsShown(), "on foot: nothing")
    SW.Mount(true)
    T.truthy(r:IsShown(), "mounted on the ground")
    T.eq(#r.pips, 6)
    T.eq(filled(r), 4)
    SW.Mount(true, true)
    T.truthy(r:IsShown(), "in the air")
    SW.SetCharges(2)
    T.eq(filled(r), 2)
    SW.Mount(false)
    T.falsy(r:IsShown())
    T.eq(#stub.errors, 0, errors())
end)

T.test("skyriding: a class with a resource of its own has both rows", function()
    local _, _, Res = login({ charges = 6 }, "PALADIN")
    T.truthy(Res.rows.holyPower)
    T.truthy(Res.rows.skyriding)
    SW.Mount(true)
    T.truthy(Res.rows.skyriding:IsShown())
    T.truthy(Res.rows.holyPower:IsShown(), "your class resource stays while you fly")
end)

T.test("skyriding: a new retail profile has it 214 x 12, six pips 3 apart, detached, bottom middle", function()
    local DUI, ns, Res, Sky = login({ charges = 6, mounted = true })
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    stub.RunTimers()
    local r = Res.rows.skyriding
    local cfg = ns.module.db.resources.skyriding
    T.eq(cfg.anchor, "free"); T.eq(cfg.width, 214); T.eq(cfg.height, 12); T.eq(cfg.gap, 3)
    T.eq(cfg.stretch, false); T.eq(cfg.ownFade, true); T.eq(cfg.colorMode, "customGradient")
    T.truthy(r:IsShown())
    T.eq(r:GetParent(), r.holder, "its own piece, not the player frame's")
    T.truthy(r.holder:IsShown())
    T.near(r:GetWidth(), 214, 6, "whole pips, so a hair under")
    T.truthy(r:GetWidth() <= 214)
    T.near(r.pips[1]:GetHeight(), 12, 1)
    local w = r.pips[1]:GetWidth()
    T.near(w * 6 + 3 * 5, r:GetWidth(), 1.5)
    local entry = DUI.Movers.Get(Res.KeyFor("skyriding"))
    T.truthy(entry, "its own unlock handle")
    T.eq(entry.active(), true)
    local d = Sky.KIND.home
    T.eq(d[1], "CENTER"); T.eq(d[3], "CENTER"); T.eq(d[4], 0)
    T.truthy(d[5] <= -200 and d[5] > -330, "low in the middle, where the game's bar sat, clear of the class resources' spots")
end)

T.test("skyriding: its unlock handle keeps the spot you give it", function()
    local DUI, _, Res = login({ charges = 6, mounted = true })
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    stub.RunTimers()
    local key = Res.KeyFor("skyriding")
    DUI.Movers.SetExact(key, 120, -40)
    local r = Res.rows.skyriding
    local p, _, rp, x, y = r.holder:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(rp, "CENTER"); T.near(x, 120, 0.5); T.near(y, -40, 0.5)
    SW.Mount(false)
    SW.Mount(true)
    p, _, rp, x, y = r.holder:GetPoint(1)
    T.near(x, 120, 0.5, "still there after a dismount")
    T.eq(DUI.Movers.Get(key).active(), true)
end)

T.test("skyriding: the charge coming back fills on the client's timer, in the next pip only", function()
    local _, _, Res = login({ charges = 6 })
    local r = Res.rows.skyriding
    SW.Mount(true, true)
    T.eq(refilling(r), "", "full: nothing coming back")
    SW.SetCharges(3)
    T.eq(filled(r), 3)
    T.eq(refilling(r), "4")
    local t = r.pips[4].refill.__timer
    T.truthy(t and t[1] and t[1].fromGame, "the game's own duration object runs the bar")
    T.isnil(r:GetScript("OnUpdate"), "no Lua per frame")
    SW.SetCharges(4)
    T.eq(refilling(r), "5")
    SW.SetCharges(6)
    T.eq(refilling(r), "")
    T.eq(#stub.errors, 0, errors())
end)

T.test("skyriding: a charge coming back pops its pip, and a full row sweeps", function()
    local DUI, _, Res = login({ charges = 3 })
    local r = Res.rows.skyriding
    SW.Mount(true, true)
    local G, flashed, sweeps = DUI.Gradients, {}, 0
    local flash, sweep = G.FlashCombo, DUI.Motion.Sweep
    G.FlashCombo = function(pip, ...)
        for i, p in ipairs(r.pips) do if p == pip then flashed[#flashed + 1] = i end end
        return flash(pip, ...)
    end
    DUI.Motion.Sweep = function(...) sweeps = sweeps + 1 return sweep(...) end
    SW.SetCharges(4)
    T.eq(table.concat(flashed, " "), "4", "the pip that came back flashes")
    T.eq(sweeps, 0, "no sweep short of a full row")
    SW.SetCharges(6)
    T.eq(table.concat(flashed, " "), "4 5 6")
    T.eq(sweeps, 1, "the full row lights once")
    -- Spending flashes nothing.
    SW.SetCharges(3)
    T.eq(#flashed, 3)
    G.FlashCombo, DUI.Motion.Sweep = flash, sweep
    T.eq(#stub.errors, 0, errors())
end)

T.test("skyriding: in a fight the secret count still fills the right pips and nothing errors", function()
    local _, _, Res = login({ charges = 5 })
    local r = Res.rows.skyriding
    stub.EnterCombat()
    SW.Mount(true, true)
    T.truthy(r:IsShown(), "mounting in a fight shows it")
    T.truthy(issecretvalue(r.pips[1].bar.__value), "the count went in whole, secret")
    T.eq(filled(r), 5)
    T.eq(#r.pips, 6)
    SW.SetCharges(2)
    T.eq(filled(r), 2)
    T.eq(refilling(r), "", "which pip comes back is not known in a fight")
    stub.LeaveCombat()
    SW.SetCharges(2)
    T.eq(refilling(r), "3")
    stub.SetRestriction("Encounter", true)
    SW.SetCharges(1)
    T.eq(filled(r), 1)
    stub.SetRestriction("Encounter", false)
    T.eq(#stub.errors, 0, errors())
end)

T.test("skyriding: the maximum is the game's, and a change rebuilds the row", function()
    local _, _, Res = login({ charges = 3, max = 3 })
    local r = Res.rows.skyriding
    SW.Mount(true)
    T.eq(#r.pips, 3)
    SW.SetCharges(4, 6)
    T.eq(#r.pips, 6)
    T.eq(filled(r), 4)
    T.eq(#stub.errors, 0, errors())
end)

T.test("skyriding: not mounted, nothing listens for charges and nothing runs per frame", function()
    local _, _, Res, Sky = login({ charges = 3 })
    local ev = Sky.events
    T.truthy(ev, "the listener exists on retail")
    T.falsy(ev:IsEventRegistered("SPELL_UPDATE_CHARGES"))
    T.falsy(ev:IsEventRegistered("SPELL_UPDATE_COOLDOWN"))
    T.isnil(ev:GetScript("OnUpdate"))
    SW.Mount(true, true)
    T.truthy(ev:IsEventRegistered("SPELL_UPDATE_CHARGES"))
    T.isnil(ev:GetScript("OnUpdate"))
    -- Dismounting mid-refill: the row and its timer go, the events are dropped.
    local r = Res.rows.skyriding
    T.eq(refilling(r), "4")
    SW.Mount(false)
    T.falsy(r:IsShown())
    T.falsy(ev:IsEventRegistered("SPELL_UPDATE_CHARGES"))
    T.falsy(ev:IsEventRegistered("SPELL_UPDATE_COOLDOWN"))
    T.eq(#stub.errors, 0, errors())
end)

T.test("skyriding: a character who can't skyride yet has no row showing, mounted or not", function()
    local _, _, Res = login({ known = false })
    local r = Res.rows.skyriding
    SW.Mount(true)
    T.falsy(r and r:IsShown())
    T.eq(#stub.errors, 0, errors())
end)

T.test("skyriding: it has every setting a class resource has, and they reach the row", function()
    local DUI, ns, Res, Sky = login({ charges = 4, mounted = true })
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    stub.RunTimers()
    local K = DaylightUI.ResourceKinds
    local cfg = ns.module.db.resources.skyriding
    local base = K.Defaults(K.BY_ID.holyPower)
    for key in pairs(base) do
        if key ~= "chargedColor" then T.truthy(cfg[key] ~= nil, "skyriding lacks the setting " .. key) end
    end
    local r = Res.rows.skyriding
    local function set(path, v)
        DUI:Set("UnitFrames", "resources.skyriding." .. path, v)
        stub.RunTimers()
    end
    set("height", 20)
    T.near(r.pips[1]:GetHeight(), 20, 1)
    set("gap", 8)
    T.near(r.pips[1]:GetWidth() * 6 + 8 * 5, r:GetWidth(), 1.5)
    set("width", 300)
    T.near(r:GetWidth(), 300, 6)
    set("colorMode", "color")
    set("color", { 1, 0, 0 })
    set("slant", false)
    set("barFx.style", "flow")
    set("enabled", false)
    T.falsy(r:IsShown(), "off: no row")
    T.falsy(r.holder:IsShown())
    set("enabled", true)
    T.truthy(r:IsShown())
    T.eq(#stub.errors, 0, errors())
end)

T.test("skyriding: test mode shows a sample row on foot", function()
    local DUI, _, Res = login({ charges = 6 })
    local r = Res.rows.skyriding
    T.falsy(r:IsShown())
    DUI.SetTestMode(true)
    stub.RunTimers()
    T.truthy(r:IsShown(), "a sample while testing")
    T.truthy(filled(r) > 0 and filled(r) < 6)
    DUI.SetTestMode(false)
    stub.RunTimers()
    T.falsy(r:IsShown())
    T.eq(#stub.errors, 0, errors())
end)

-- A deep copy, so a test never writes into the release's saved data.
local function copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = copy(v) end
    return out
end

T.test("skyriding: a profile made on WoW: Forever has it on when it logs in on retail", function()
    -- What the last Forever release saved for a player who finished the setup guide.
    local saved = copy(require("release_data").saved)
    local DUI, ns, Res = login({ charges = 4 }, "WARRIOR", "retail", saved)
    T.falsy(DUI.DB.Active().unsaved, "the kept profile, not a new one")
    local cfg = ns.module.db.resources.skyriding
    T.eq(cfg.enabled, true)
    T.eq(cfg.anchor, "free")
    local r = Res.rows.skyriding
    SW.Mount(true, true)
    T.truthy(r:IsShown(), "an old profile sees the row on its first flight")
    T.truthy(r.holder:IsShown())
    T.eq(filled(r), 4)
    T.eq(#stub.errors, 0, errors())
end)

T.test("skyriding: a Forever profile imported on retail still has it on", function()
    local DUI, ns, Res = login({ charges = 5 })
    -- A shared string from Forever: unit frame settings of its own, nothing about resources.
    local shared = { v = 1, general = { accent = "class" }, positions = { ["unitframes.player"] = { -300, -200 } },
                     modules = { UnitFrames = { player = { width = 260 }, combo = { height = 9 } } } }
    DUI.Profiles.ImportInto(shared, { general = true, positions = true, UnitFrames = true })
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    stub.RunTimers()
    T.eq(ns.module.db.player.width, 260, "the import landed")
    T.eq(ns.module.db.resources.skyriding.enabled, true)
    SW.Mount(true)
    T.truthy(Res.rows.skyriding:IsShown())
    T.eq(filled(Res.rows.skyriding), 5)
    T.eq(#stub.errors, 0, errors())
end)

T.test("skyriding: WoW: Forever has no row, no kind and no listener", function()
    local _, ns, Res, Sky = login({ charges = 4, mounted = true }, "WARRIOR", "forever")
    T.isnil(Sky.events)
    T.isnil(Sky.KIND)
    T.isnil(Res.rows.skyriding)
    T.isnil(ns.module.db.resources)
    SW.Mount(true, true)
    SW.SetCharges(2)
    T.eq(#stub.errors, 0, errors())
end)
