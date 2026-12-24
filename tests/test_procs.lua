local stub = require("stub")

-- Proc Alerts' engine (DaylightUI_Procs/Engine.lua): it reads the boosted
-- spell itself (usable, cast time, cost, cooldown), since buffs are hidden
-- from addons in a fight, and shows or hides each proc's flare.

local OVERPOWER, REVENGE, EXECUTE, VICTORY = 7384, 6572, 5308, 402927

local function load(class, known, before)
    stub.Load({ procs = true, before = function()
        stub.SpellReads()
        stub.SetUnits({ player = { name = "Me", class = class or "WARRIOR", isPlayer = true },
                        target = { name = "Mob", reaction = 2, health = 100, maxHealth = 100 } })
        for _, id in ipairs(known or {}) do stub.knownSpells[id] = true end
        if before then before() end
    end })
    return stub.procs
end

-- A moment passes: events handled, the poll runs.
local function step(dt)
    if dt then stub.Advance(dt) end
    stub.RunTimers()
    stub.RunTickers()
    stub.RunTimers()
end

local function usable(id, yes, short) stub.spellUsable[id] = { yes, short } end
local function cast(id) stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", id) end

-- Your attack dodged: the target's DODGE, then your combo point.
local function myDodge() stub.MyDodge(0.05) end

local function polling()
    for _, t in ipairs(stub.tickers) do
        if not t.cancelled and t.interval == 0.2 then return true end
    end
    return false
end

T.test("procs: a proc shows its flare in a fight and hides it when the spell is cast", function()
    local ns = load("WARRIOR", { OVERPOWER })
    stub.EnterCombat()
    step()
    T.falsy(ns.Flares.Shown("overpower"), "nothing until the game says usable")
    usable(OVERPOWER, true)
    stub.FireEvent("SPELL_UPDATE_USABLE")
    step()
    T.truthy(ns.Flares.Shown("overpower"))
    cast(OVERPOWER)
    step()
    T.falsy(ns.Flares.Shown("overpower"), "gone as it's cast")
    step(3)
    T.falsy(ns.Flares.Shown("overpower"), "held for its cooldown though the game still says usable")
    step(2.1)
    T.truthy(ns.Flares.Shown("overpower"), "back once the cooldown is over and it's still usable")
end)

-- On Forever the game says Overpower can't be used outside Battle Stance, even
-- right after a dodge, so a warrior in Defensive or Berserker Stance never saw
-- the flare that would tell them to swap.
T.test("procs: Overpower lights up after the target dodges, in any stance", function()
    local stance = 3
    local spells = { 2457, 71, 2458 }
    local ns = load("WARRIOR", { OVERPOWER }, function()
        _G.GetNumShapeshiftForms = function() return #spells end
        _G.GetShapeshiftFormInfo = function(i) return 132349 + i, stance == i, true, spells[i] end
    end)
    stub.EnterCombat()
    usable(OVERPOWER, false)
    step()
    T.falsy(ns.Flares.Shown("overpower"), "no dodge yet")
    stub.FireEvent("UNIT_COMBAT", "target", "WOUND", "", stub.Secret(40), 1)
    step()
    T.falsy(ns.Flares.Shown("overpower"), "a hit isn't a dodge")
    myDodge()
    step()
    T.truthy(ns.Flares.Shown("overpower"), "dodged in Berserker Stance: lit at once")
    T.near(ns.Flares.live.overpower.info.left, 5, 0.05, "the window counts from the dodge")
    step(4)
    T.truthy(ns.Flares.Shown("overpower"), "still inside the 5 s")
    step(1.1); step(0.4)
    T.falsy(ns.Flares.Shown("overpower"), "the window ran out")
    -- A new target: the dodge was the old one's.
    myDodge(); step()
    T.truthy(ns.Flares.Shown("overpower"))
    stub.FireEvent("PLAYER_TARGET_CHANGED"); step(); step(0.4)
    T.falsy(ns.Flares.Shown("overpower"), "another target: gone")
    -- Cast it: spent, and the old dodge doesn't bring it back after its cooldown.
    myDodge(); step()
    T.truthy(ns.Flares.Shown("overpower"))
    cast(OVERPOWER); step()
    T.falsy(ns.Flares.Shown("overpower"), "used: gone")
    step(5.1)
    T.falsy(ns.Flares.Shown("overpower"), "the dodge was spent")
    -- In Battle Stance the game knows whose dodge it was: its answer stands.
    stance = 1
    stub.FireEvent("UPDATE_SHAPESHIFT_FORM")
    stub.FireEvent("UNIT_COMBAT", "target", "DODGE", "", 0, 1); step()
    T.falsy(ns.Flares.Shown("overpower"), "Battle Stance, no combo point: someone else's dodge")
    step(6)
    myDodge(); step()
    T.truthy(ns.Flares.Shown("overpower"), "Battle Stance, your dodge: lit before the game says so")
    usable(OVERPOWER, true)
    stub.FireEvent("SPELL_UPDATE_USABLE"); step()
    T.truthy(ns.Flares.Shown("overpower"), "the game says yes")
end)

-- The target dodging a teammate's attack gives that teammate the window, not
-- you. Matching dodges to your swings by time missed your own dodges and lit
-- for others' (a raid boss dodges someone every moment, and any dodge right
-- after a special attack of yours counted). On Forever only your own dodged
-- attack gives you the combo point that is the window, so that decides. In a
-- fight the count reads secret: the point's change, paired with the target's
-- dodge, is the sign.
T.test("procs: Overpower lights only for the combo point your own dodged attack gives", function()
    local spells = { 2457, 71, 2458 }
    local ns = load("WARRIOR", { OVERPOWER }, function()
        _G.GetNumShapeshiftForms = function() return #spells end
        _G.GetShapeshiftFormInfo = function(i) return 132349 + i, i == 3, true, spells[i] end
    end)
    local BLOODTHIRST = 23881
    stub.SetGroup(true, true, 20)
    stub.EnterCombat()
    usable(OVERPOWER, false)
    step()
    T.truthy(DaylightUI.IsSecret(UnitPower("player", 4)), "the count reads secret in a fight")
    -- Teammates' attacks dodged around your swings and casts: no point, not yours.
    for _ = 1, 4 do
        stub.FireEvent("PLAYER_SWING", 2.6, Enum.PlayerSwingType.MainHand)
        stub.Advance(0.45)
        stub.FireEvent("UNIT_COMBAT", "target", "DODGE", "", 0, 1); step()
        T.falsy(ns.Flares.Shown("overpower"), "a teammate's dodge after your swing: not lit")
        stub.Advance(2)
    end
    cast(BLOODTHIRST)
    stub.FireEvent("UNIT_COMBAT", "target", "DODGE", "", 0, 1); step()
    T.falsy(ns.Flares.Shown("overpower"), "a teammate's dodge as Bloodthirst lands: not lit")
    -- Your attack dodged: the point comes just after the dodge, or just before.
    stub.Advance(3)
    myDodge(); step()
    T.truthy(ns.Flares.Shown("overpower"), "your dodge: lit")
    cast(OVERPOWER); stub.ComboGone(); step()
    T.falsy(ns.Flares.Shown("overpower"), "used: gone")
    stub.Advance(0.2)
    stub.FireEvent("UNIT_COMBAT", "target", "DODGE", "", 0, 1); step()
    T.falsy(ns.Flares.Shown("overpower"), "the point spent as a teammate's attack is dodged: not lit")
    step(6)
    stub.units.player.comboPoints = 1
    stub.FireEvent("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    stub.Advance(0.4)
    stub.FireEvent("UNIT_COMBAT", "target", "DODGE", "", 0, 1); step()
    T.truthy(ns.Flares.Shown("overpower"), "the point first, the dodge a moment later: lit")
    -- The window runs out as a teammate's attack is dodged: the point going
    -- away isn't a new one.
    step(4.9)
    stub.ComboGone()
    stub.FireEvent("UNIT_COMBAT", "target", "DODGE", "", 0, 1); step(); step(0.4)
    T.falsy(ns.Flares.Shown("overpower"), "the window ran out: not lit again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A low-level warrior who hasn't trained Overpower still gets the dodge's combo
-- point: no flare for a spell they can't cast, until they learn it.
T.test("procs: no Overpower flare for a warrior who doesn't know it", function()
    local ns = load("WARRIOR", {}, function() stub.knownSpells[OVERPOWER] = nil end)
    stub.EnterCombat()
    usable(OVERPOWER, false)
    step()
    myDodge(); step()
    T.falsy(ns.Flares.Shown("overpower"), "not trained: a dodge lights nothing")
    step(6)
    stub.knownSpells[OVERPOWER] = true
    stub.FireEvent("SPELLS_CHANGED"); step()
    myDodge(); step()
    T.truthy(ns.Flares.Shown("overpower"), "trained: the next dodge lights it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Where the count reads plain, a gained point opens the window and the point
-- gone closes it.
T.test("procs: a plain combo point opens and closes the Overpower window", function()
    local spells = { 2457, 71, 2458 }
    local ns = load("WARRIOR", { OVERPOWER }, function()
        _G.GetNumShapeshiftForms = function() return #spells end
        _G.GetShapeshiftFormInfo = function(i) return 132349 + i, i == 2, true, spells[i] end
    end)
    -- Plain in a fight too, as OverpowerAlert reports seeing it.
    local real = _G.UnitPower
    _G.UnitPower = function(u, kind)
        if kind == 4 then return stub.units.player.comboPoints or 0 end
        return real(u, kind)
    end
    stub.EnterCombat()
    usable(OVERPOWER, false)
    step()
    stub.FireEvent("UNIT_COMBAT", "target", "DODGE", "", 0, 1); step()
    T.falsy(ns.Flares.Shown("overpower"), "a dodge with no point: not yours")
    myDodge(); step()
    T.truthy(ns.Flares.Shown("overpower"), "Defensive Stance, your point: lit")
    step(2)
    stub.ComboGone(); step(); step(0.4)
    T.falsy(ns.Flares.Shown("overpower"), "the point gone: the window closed early")
    _G.UnitPower = real
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A mob that isn't your target dodged your attack (Cleave, Whirlwind): the
-- combo point all the same, its dodge reported on its own nameplate.
local function otherMobDodge()
    stub.FireEvent("UNIT_COMBAT", "nameplate2", "DODGE", "", 0, 1)
    local me = stub.units.player
    me.comboPoints = (me.comboPoints or 0) + 1
    stub.FireEvent("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
end

-- Cleave, Whirlwind or Sweeping Strikes dodged by a mob you're not targeting
-- still gives the combo point, and the flare lit for an Overpower that only
-- works on that other mob. The point counts only with the target's own dodge.
T.test("procs: another mob's dodge doesn't light Overpower", function()
    local spells = { 2457, 71, 2458 }
    local ns = load("WARRIOR", { OVERPOWER }, function()
        _G.GetNumShapeshiftForms = function() return #spells end
        _G.GetShapeshiftFormInfo = function(i) return 132349 + i, i == 3, true, spells[i] end
    end)
    local real = _G.UnitPower
    _G.UnitPower = function(u, kind)
        if kind == 4 then return stub.units.player.comboPoints or 0 end
        return real(u, kind)
    end
    stub.EnterCombat()
    usable(OVERPOWER, false)
    step()
    otherMobDodge(); step(); step(1.2)
    T.falsy(ns.Flares.Shown("overpower"), "plain count: the other mob dodged, not lit")
    step(6)
    stub.ComboGone(); step()
    _G.UnitPower = real
    -- The count secret in a fight: the same.
    otherMobDodge(); step(); step(1.2)
    T.falsy(ns.Flares.Shown("overpower"), "secret count: the other mob dodged, not lit")
    step(6)
    myDodge(); step()
    T.truthy(ns.Flares.Shown("overpower"), "the target dodged you: lit")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("procs: a 'no' shorter than 0.3 s does not hide the flare", function()
    local ns = load("WARRIOR", { OVERPOWER })
    stub.EnterCombat()
    usable(OVERPOWER, true)
    step()
    T.truthy(ns.Flares.Shown("overpower"))
    usable(OVERPOWER, false)
    step(0.1)
    T.truthy(ns.Flares.Shown("overpower"), "a moment's no is ignored")
    usable(OVERPOWER, true)
    step(0.1)
    T.truthy(ns.Flares.Shown("overpower"))
    usable(OVERPOWER, false)
    step(0.1)
    step(0.31)
    T.falsy(ns.Flares.Shown("overpower"), "a real no hides it")
end)

T.test("procs: usable but short of rage still counts for Overpower and Revenge, not for Execute", function()
    local ns = load("WARRIOR", { OVERPOWER, REVENGE, EXECUTE })
    stub.EnterCombat()
    usable(OVERPOWER, false, true)
    usable(REVENGE, false, true)
    usable(EXECUTE, false, true)
    step()
    T.truthy(ns.Flares.Shown("overpower"))
    T.truthy(ns.Flares.Shown("revenge"))
    T.falsy(ns.Flares.Shown("execute"), "Execute needs the rage now")
    usable(EXECUTE, true)
    step()
    T.truthy(ns.Flares.Shown("execute"))
end)

T.test("procs: Execute is not hidden by its own cast", function()
    local ns = load("WARRIOR", { EXECUTE })
    stub.EnterCombat()
    usable(EXECUTE, true)
    step()
    cast(EXECUTE)
    step()
    T.truthy(ns.Flares.Shown("execute"))
end)

T.test("procs: leaving combat hides combat-only flares and stops the ticker; entering again starts it", function()
    local ns = load("WARRIOR", { OVERPOWER, VICTORY })
    step()
    T.falsy(polling(), "idle out of combat")
    stub.EnterCombat()
    step()
    T.truthy(polling(), "polls in a fight")
    usable(OVERPOWER, true)
    usable(VICTORY, true)
    step()
    T.truthy(ns.Flares.Shown("overpower"))
    stub.LeaveCombat()
    usable(OVERPOWER, false)
    step()
    T.falsy(ns.Flares.Shown("overpower"), "combat only")
    T.truthy(ns.Flares.Shown("victoryrush"), "Victory Rush stays after the fight")
    T.truthy(polling(), "still polling while a flare is up")
    usable(VICTORY, false)
    step(0.5)
    step(0.5)
    T.falsy(ns.Flares.Shown("victoryrush"))
    T.falsy(polling(), "stopped once nothing is up")
    stub.EnterCombat()
    step()
    T.truthy(polling(), "starts again")
end)

T.test("procs: a secret cast time, cost or usable answer changes nothing and raises no error", function()
    local ns = load("WARRIOR", { OVERPOWER, EXECUTE })
    stub.EnterCombat()
    usable(OVERPOWER, true)
    step()
    T.truthy(ns.Flares.Shown("overpower"))
    stub.secretSpellReads = true
    usable(OVERPOWER, false)
    step(0.5)
    step()
    T.truthy(ns.Flares.Shown("overpower"), "a secret answer keeps the last one")
    T.falsy(ns.Flares.Shown("execute"))
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
    stub.secretSpellReads = nil
    step(0.5)
    step(0.5)
    T.falsy(ns.Flares.Shown("overpower"))
end)

T.test("procs: only the player's class procs (and enabled gear) are watched", function()
    local ns = load("WARRIOR", { OVERPOWER })
    step()
    T.truthy(ns.Engine.Watched("overpower"), "a warrior's")
    T.falsy(ns.Engine.Watched("clearcasting"), "never a mage's")
    T.falsy(ns.Engine.Watched("edward"), "gear procs start off")
    ns.Alerts.Set("edward", "enabled", true)
    step()
    T.truthy(ns.Engine.Watched("edward"), "on once ticked")
end)

T.test("procs: a proc turned off never shows", function()
    local ns = load("WARRIOR", { OVERPOWER })
    ns.Alerts.Set("overpower", "enabled", false)
    stub.EnterCombat()
    usable(OVERPOWER, true)
    step()
    T.falsy(ns.Flares.Shown("overpower"))
    ns.Alerts.Set("overpower", "enabled", true)
    step()
    T.truthy(ns.Flares.Shown("overpower"))
end)

T.test("procs: a usable window ends after its length even while the game still says yes", function()
    local ns = load("WARRIOR", { OVERPOWER })
    stub.EnterCombat()
    usable(OVERPOWER, true)
    step()
    local f = ns.Flares.live.overpower
    T.near(f.info.left, 5, 0.01, "five seconds to use it")
    step(5.1)
    T.falsy(ns.Flares.Shown("overpower"), "its time is up")
end)

-- Cast time and cost --------------------------------------------------------

local SHADOWBOLT, SOULFIRE, FROSTBOLT, FIREBALL, MISSILES = 686, 6353, 116, 133, 5143
local LIGHTNING, CHAIN, NOVA, SMITE = 403, 421, 15237, 585

local function cost(id, n) stub.spellCosts[id] = { { cost = n } } end

T.test("procs: Shadow Bolt going instant shows Shadow Trance; its cast time coming back hides it", function()
    local ns = load("WARLOCK", { SHADOWBOLT })
    stub.EnterCombat()
    stub.castTimes[SHADOWBOLT] = 3000
    step()
    T.falsy(ns.Flares.Shown("trance"))
    stub.castTimes[SHADOWBOLT] = 0
    step(0.2)
    T.truthy(ns.Flares.Shown("trance"), "instant Shadow Bolt")
    stub.castTimes[SHADOWBOLT] = 3000
    step(0.2)
    T.falsy(ns.Flares.Shown("trance"), "back to its cast time")
end)

T.test("procs: instant needs a real cast time seen first", function()
    local ns = load("SHAMAN", { LIGHTNING })
    stub.EnterCombat()
    stub.castTimes[LIGHTNING] = 0
    step()
    step(0.2)
    T.falsy(ns.Flares.Shown("maelstrom"), "instant from the start is not a proc")
    stub.castTimes[LIGHTNING] = 2000
    step(0.2)
    stub.castTimes[LIGHTNING] = 0
    step(0.2)
    T.truthy(ns.Flares.Shown("maelstrom"))
end)

T.test("procs: haste on both spells is not a proc; the usual ratio is learned again after a talent change", function()
    local ns = load("WARLOCK", { SHADOWBOLT, SOULFIRE })
    stub.EnterCombat()
    stub.castTimes[SOULFIRE], stub.castTimes[SHADOWBOLT] = 4000, 3000
    step()
    stub.castTimes[SOULFIRE], stub.castTimes[SHADOWBOLT] = 2800, 2100
    step(0.2)
    T.falsy(ns.Flares.Shown("decimation"), "both 30% faster: haste")
    stub.castTimes[SOULFIRE], stub.castTimes[SHADOWBOLT] = 2400, 3000
    step(0.2)
    T.truthy(ns.Flares.Shown("decimation"), "Soul Fire alone faster")
    stub.castTimes[SOULFIRE], stub.castTimes[SHADOWBOLT] = 4000, 3000
    step(0.2)
    T.falsy(ns.Flares.Shown("decimation"))
    -- A talent makes Soul Fire faster for good: that's its new usual speed.
    stub.castTimes[SOULFIRE] = 2400
    stub.FireEvent("PLAYER_TALENT_UPDATE")
    step(0.2)
    step(0.2)
    T.falsy(ns.Flares.Shown("decimation"), "learned again, not a proc")
    stub.castTimes[SOULFIRE] = 1400
    step(0.2)
    T.truthy(ns.Flares.Shown("decimation"), "faster than the new usual")
end)

-- A warlock with Bane: Soul Fire 4 s against Shadow Bolt 2.5 s. The first look came
-- before the talent counted (6 s against 3 s), so his own usual speed read as a proc
-- and the flare came up at every pull.
local DECIMATION_BUFF = 440873
local function bane() stub.castTimes[SOULFIRE], stub.castTimes[SHADOWBOLT] = 4000, 2500 end
-- The fight's own event comes just before the lockdown, then buffs are hidden.
local function pull() stub.FireEvent("PLAYER_REGEN_DISABLED"); stub.EnterCombat(); step(); step(0.2) end
local function endFight() stub.LeaveCombat(); stub.FireEvent("PLAYER_REGEN_ENABLED"); step() end

for _, seen in ipairs({ "at an event before the pull", "only at the pull itself" }) do
T.test("procs: Decimation stays quiet at a pull when the first speed was read too early, put right " .. seen, function()
    local ns = load("WARLOCK", { SHADOWBOLT, SOULFIRE }, function()
        stub.castTimes[SOULFIRE], stub.castTimes[SHADOWBOLT] = 6000, 3000
    end)
    step()
    bane()     -- the talent counts now
    local before = seen == "at an event before the pull"
    if before then stub.FireEvent("SPELL_UPDATE_USABLE"); step() end
    for i = 1, 2 do
        if before then stub.EnterCombat(); step(); step(0.2) else pull() end
        T.falsy(ns.Flares.Shown("decimation"), "pull " .. i .. ": no proc")
        stub.castTimes[SOULFIRE] = 2400
        step(0.2)
        T.truthy(ns.Flares.Shown("decimation"), "pull " .. i .. ": the real proc")
        bane()
        step(0.2)
        T.falsy(ns.Flares.Shown("decimation"), "pull " .. i .. ": used")
        endFight()
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end

T.test("procs: Decimation isn't left on by a Shadow Bolt that was faster for a moment", function()
    local ns = load("WARLOCK", { SHADOWBOLT, SOULFIRE }, bane)
    step()
    pull()
    stub.castTimes[SHADOWBOLT] = 1500
    step(0.2)
    bane()
    step(0.2)
    T.falsy(ns.Flares.Shown("decimation"), "Shadow Bolt back to its usual speed is no proc")
end)

T.test("procs: a pull with Decimation's buff already up shows it and keeps the usual speed", function()
    local ns = load("WARLOCK", { SHADOWBOLT, SOULFIRE }, bane)
    step()
    stub.SetAuras("player", "HELPFUL", { { name = "Decimation", spellId = DECIMATION_BUFF } })
    stub.castTimes[SOULFIRE] = 2400
    stub.FireEvent("UNIT_AURA", "player")
    step()
    pull()
    T.truthy(ns.Flares.Shown("decimation"), "up from before the fight")
    stub.SetAuras("player", "HELPFUL", {})
    bane()
    step(0.2)
    T.falsy(ns.Flares.Shown("decimation"), "gone with the buff")
    stub.castTimes[SOULFIRE] = 2400
    step(0.2)
    T.truthy(ns.Flares.Shown("decimation"), "and seen again")
end)

-- Missile Barrage is shown by the client from its buff (test_procs_aura), so
-- free spells only ever light Clearcasting here, whatever Missiles costs.
T.test("procs: free spells show Clearcasting and never light Missile Barrage from a cost", function()
    local ns = load("MAGE", { FROSTBOLT, FIREBALL, MISSILES })
    stub.EnterCombat()
    cost(FROSTBOLT, 100); cost(FIREBALL, 120); cost(MISSILES, 200)
    step()
    cost(FROSTBOLT, 0); cost(FIREBALL, 0); cost(MISSILES, 0)
    step(0.2)
    T.truthy(ns.Flares.Shown("clearcasting"))
    T.falsy(ns.Flares.Shown("missilebarrage"), "a free Missiles says nothing about Missile Barrage")
    cost(FROSTBOLT, 100); cost(FIREBALL, 120)
    step(0.2)
    T.falsy(ns.Flares.Shown("clearcasting"))
    T.falsy(ns.Flares.Shown("missilebarrage"), "only its buff shows it")
end)

-- The client lists every cost a spell can have; one tied to an aura (a form,
-- a buff) applies only while the caster has that aura (hasRequiredAura).
T.test("procs: a cost tied to an aura the player lacks is not read as the spell's cost", function()
    local ns = load("MAGE", { FROSTBOLT, FIREBALL, MISSILES })
    stub.EnterCombat()
    local function tied(id, base, has)
        stub.spellCosts[id] = {
            { cost = 0, requiredAuraID = 12536, hasRequiredAura = has },
            { cost = base, requiredAuraID = 0, hasRequiredAura = false },
        }
    end
    local function both(has) tied(FROSTBOLT, 100, has); tied(FIREBALL, 120, has) end
    both(false)
    step()
    step(0.2)
    T.falsy(ns.Flares.Shown("clearcasting"), "the free cost needs a buff the player hasn't got")
    both(true)
    step(0.2)
    T.truthy(ns.Flares.Shown("clearcasting"), "the buff is there: free")
    both(false)
    step(0.2)
    T.falsy(ns.Flares.Shown("clearcasting"), "gone with the buff")
end)

T.test("procs: Elemental Focus ignores a Lightning Bolt that is instant", function()
    local ns = load("SHAMAN", { LIGHTNING, CHAIN })
    stub.EnterCombat()
    cost(LIGHTNING, 100); cost(CHAIN, 200)
    stub.castTimes[LIGHTNING], stub.castTimes[CHAIN] = 2000, 2000
    step()
    cost(LIGHTNING, 0)
    stub.castTimes[LIGHTNING] = 0
    step(0.2)
    T.falsy(ns.Flares.Shown("elemfocus"), "free and instant: Maelstrom's doing")
    T.truthy(ns.Flares.Shown("maelstrom"))
    cost(CHAIN, 0)
    step(0.2)
    T.truthy(ns.Flares.Shown("elemfocus"), "Chain Lightning free too")
end)

T.test("procs: Searing Light does not show when Smite is free too", function()
    local ns = load("PRIEST", { NOVA, SMITE })
    stub.EnterCombat()
    cost(NOVA, 100); cost(SMITE, 50)
    step()
    cost(NOVA, 0)
    step(0.2)
    T.truthy(ns.Flares.Shown("searinglight"))
    cost(SMITE, 0)
    step(0.2)
    T.falsy(ns.Flares.Shown("searinglight"), "every spell free: Inner Focus")
end)

T.test("procs: when the cost can no longer be read the flare ends after the proc's usual length", function()
    local ns = load("MAGE", { FROSTBOLT, FIREBALL })
    stub.EnterCombat()
    cost(FROSTBOLT, 100); cost(FIREBALL, 120)
    step()
    cost(FROSTBOLT, 0); cost(FIREBALL, 0)
    step(0.2)
    T.truthy(ns.Flares.Shown("clearcasting"))
    stub.secretSpellReads = true
    step(5)
    T.truthy(ns.Flares.Shown("clearcasting"), "kept while unreadable")
    step(11)
    T.falsy(ns.Flares.Shown("clearcasting"), "gone after its 15 s")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("procs: Maelstrom Weapon counts stacks from Lightning Bolt's cost, 20% a stack", function()
    local ns = load("SHAMAN", { LIGHTNING })
    ns.Alerts.Set("maelstrom", "fromStacks", 1)
    stub.EnterCombat()
    cost(LIGHTNING, 100)
    stub.castTimes[LIGHTNING] = 2000
    step()
    T.falsy(ns.Flares.Shown("maelstrom"))
    cost(LIGHTNING, 60)
    step(0.2)
    T.truthy(ns.Flares.Shown("maelstrom"))
    T.eq(ns.Flares.live.maelstrom.info.stacks, 2)
    cost(LIGHTNING, 0)
    stub.castTimes[LIGHTNING] = 0
    step(0.2)
    T.eq(ns.Flares.live.maelstrom.info.stacks, 5, "instant at the most")
end)

-- The game's own alert, resets and casts --------------------------------------

local STORMSTRIKE, ARCANEBLAST = 17364, 400574

local function overlay(id, on)
    if on then
        stub.FireEvent("SPELL_ACTIVATION_OVERLAY_SHOW", id, 449489, 0, 1, 255, 255, 255)
    else
        stub.FireEvent("SPELL_ACTIVATION_OVERLAY_HIDE", id)
    end
end

-- Fingers of Frost's picture is the client's aura frame (test_procs_aura); the
-- game's alert event still tells when it lands, so its sound plays from it, once,
-- and Daylight UI draws no second flare of its own.
T.test("procs: the game's alert for Fingers of Frost plays its sound and draws no second flare", function()
    for _, id in ipairs({ 400670, 400669, 400647, 44544 }) do
        local ns = load("MAGE")
        local played = {}
        local alert = DaylightUI.Sound.Alert
        DaylightUI.Sound.Alert = function(name) played[#played + 1] = name end
        stub.EnterCombat()
        step()
        overlay(id, true)
        step()
        T.eq(#played, 1, "its sound, spell " .. id)
        T.falsy(ns.Flares.Shown("fingers"), "no flare of Daylight UI's own: the client shows it")
        overlay(id, true)
        step()
        T.eq(#played, 1, "the same alert again plays nothing more")
        overlay(id, false)
        overlay(id, true)
        step()
        T.eq(#played, 2, "a new one after it ended")
        ns.Alerts.Set("fingers", "enabled", false)
        step()
        overlay(id, false)
        overlay(id, true)
        step()
        T.eq(#played, 2, "turned off: silent")
        DaylightUI.Sound.Alert = alert
    end
end)

T.test("procs: Shadow Trance shows from the game's alert OR an instant Shadow Bolt, once", function()
    local ns = load("WARLOCK", { SHADOWBOLT })
    local played = 0
    local real = DaylightUI.Sound.Alert
    DaylightUI.Sound.Alert = function() played = played + 1 end
    stub.EnterCombat()
    stub.castTimes[SHADOWBOLT] = 3000
    step()
    overlay(17941, true)
    step()
    T.truthy(ns.Flares.Shown("trance"), "the game's alert alone")
    stub.castTimes[SHADOWBOLT] = 0
    step(0.2)
    T.truthy(ns.Flares.Shown("trance"))
    T.eq(played, 1, "both signals: one flare, one sound")
    overlay(17941, false)
    step(0.2)
    T.truthy(ns.Flares.Shown("trance"), "still instant")
    stub.castTimes[SHADOWBOLT] = 3000
    step(0.2)
    T.falsy(ns.Flares.Shown("trance"))
    DaylightUI.Sound.Alert = real
end)

-- Nightfall landing again while Shadow Trance is up: Shadow Bolt stays instant,
-- so only the game's alert firing again says the buff started over.
T.test("procs: Shadow Trance procced again while up starts its time over", function()
    local ns = load("WARLOCK", { SHADOWBOLT })
    ns.Alerts.Set("trance", "drain", true)
    stub.EnterCombat()
    stub.castTimes[SHADOWBOLT] = 3000
    step()
    stub.castTimes[SHADOWBOLT] = 0
    overlay(17941, true)
    step()
    local f = ns.Flares.live.trance
    T.truthy(f, "shown")
    T.near(f.endsAt - GetTime(), 10, 0.3, "its full time")
    step(6)
    T.near(f.endsAt - GetTime(), 4, 0.3, "ticking down")
    overlay(17941, true)
    step()
    T.near(ns.Flares.live.trance.endsAt - GetTime(), 10, 0.3, "procced again: full time again")
    T.near(ns.Flares.live.trance.drainEnd - GetTime(), 10, 0.3, "the drain starts over too")
    -- The client may also hide its alert and show it again for a refresh.
    step(5)
    overlay(17941, false)
    overlay(17941, true)
    step()
    T.near(ns.Flares.live.trance.endsAt - GetTime(), 10, 0.3, "hidden and shown again: full time again")
end)

T.test("procs: a Stormstrike cooldown that ends early shows the reset flare; a normal 8 s one does not", function()
    local ns = load("SHAMAN", { STORMSTRIKE })
    stub.EnterCombat()
    step()
    -- A normal cooldown: on for 8 s.
    cast(STORMSTRIKE)
    stub.spellCooldowns[STORMSTRIKE] = true
    for _ = 1, 37 do step(0.2) end
    T.falsy(ns.Flares.Shown("stormstrike"), "still on its cooldown")
    stub.spellCooldowns[STORMSTRIKE] = nil
    step(0.2)
    step(0.2)
    T.falsy(ns.Flares.Shown("stormstrike"), "its usual end is not a reset")
    -- Reset after 2 s.
    cast(STORMSTRIKE)
    stub.spellCooldowns[STORMSTRIKE] = true
    step(0.5)
    stub.spellCooldowns[STORMSTRIKE] = nil
    step(0.2)
    T.falsy(ns.Flares.Shown("stormstrike"), "the first second is skipped")
    stub.spellCooldowns[STORMSTRIKE] = true
    step(1)
    stub.spellCooldowns[STORMSTRIKE] = nil
    step(0.2)
    T.truthy(ns.Flares.Shown("stormstrike"), "ended early: reset")
    cast(STORMSTRIKE)
    step()
    T.falsy(ns.Flares.Shown("stormstrike"), "used")
    -- Only the global cooldown left, told in SPELL_UPDATE_COOLDOWN.
    stub.spellCooldowns[STORMSTRIKE] = true
    step(1.5)
    stub.spellCooldowns[STORMSTRIKE] = "gcd"
    stub.FireEvent("SPELL_UPDATE_COOLDOWN")
    step()
    T.truthy(ns.Flares.Shown("stormstrike"), "the global cooldown alone is a reset")
end)

T.test("procs: Arcane Blast counts a stack per cast up to 4 and clears 18 s after the first", function()
    local ns = load("MAGE", { ARCANEBLAST })
    stub.EnterCombat()
    step()
    for i = 1, 5 do
        cast(ARCANEBLAST)
        step(1)
        T.truthy(ns.Flares.Shown("arcaneblast"))
        T.eq(ns.Flares.live.arcaneblast.info.stacks, math.min(i, 4), "cast " .. i)
    end
    T.near(ns.Flares.live.arcaneblast.info.left, 13, 0.01, "its time runs from the first cast")
    step(13.1)
    T.falsy(ns.Flares.Shown("arcaneblast"), "gone 18 s after the first")
end)

T.test("procs: the module puts the game's alert setting back when it is turned off", function()
    local cvars = { displaySpellActivationOverlays = "1" }
    local function world()
        _G.GetCVar = function(k) return cvars[k] end
        _G.SetCVar = function(k, v) cvars[k] = tostring(v) end
    end
    local ns = load("WARLOCK", { SHADOWBOLT }, world)
    step()
    T.eq(cvars.displaySpellActivationOverlays, "0", "the game's art would double Shadow Trance's flare")
    DaylightUI:Set("Procs", "enabled", false)
    step()
    T.eq(cvars.displaySpellActivationOverlays, "1", "the player's own value back")
    DaylightUI:Set("Procs", "enabled", true)
    step()
    T.eq(cvars.displaySpellActivationOverlays, "0")
    stub.FireEvent("PLAYER_LOGOUT")
    T.eq(cvars.displaySpellActivationOverlays, "1", "back at logout, so turning the module off in the AddOns list leaves it right")
    -- A mage's Fingers of Frost has no other signal: the game's alert stays as the player set it.
    cvars.displaySpellActivationOverlays = "1"
    load("MAGE", nil, world)
    step()
    T.eq(cvars.displaySpellActivationOverlays, "1")
    cvars.displaySpellActivationOverlays = "0"
    load("WARLOCK", { SHADOWBOLT }, world)
    DaylightUI:Set("Procs", "enabled", false)
    step()
    T.eq(cvars.displaySpellActivationOverlays, "0", "a player who had it off keeps it off")
end)

local HOLYLIGHT, FLASHLIGHT = 635, 19750

T.test("procs: Infusion of Light shows when the proc comes with a spells-changed event", function()
    local ns = load("PALADIN", { HOLYLIGHT, FLASHLIGHT })
    stub.EnterCombat()
    stub.castTimes[HOLYLIGHT], stub.castTimes[FLASHLIGHT] = 2500, 1500
    step()
    step(0.2)
    T.falsy(ns.Flares.Shown("infusion"))
    -- The buff changes Holy Light's cast time, and the client also says the
    -- spells changed: the usual speed must not be forgotten for that.
    stub.castTimes[HOLYLIGHT] = 1500
    stub.FireEvent("SPELLS_CHANGED")
    step(0.2)
    step(0.2)
    T.truthy(ns.Flares.Shown("infusion"), "faster Holy Light")
    stub.castTimes[HOLYLIGHT] = 2500
    step(0.2)
    T.falsy(ns.Flares.Shown("infusion"), "used up")
end)

T.test("procs: with Only in combat off, Infusion of Light shows out of a fight when the buff lands", function()
    local ns = load("PALADIN", { HOLYLIGHT, FLASHLIGHT })
    ns.Alerts.Set("infusion", "combatOnly", false)
    stub.castTimes[HOLYLIGHT], stub.castTimes[FLASHLIGHT] = 2500, 1500
    step()
    T.falsy(polling(), "idle out of a fight")
    stub.castTimes[HOLYLIGHT] = 1500
    stub.FireEvent("UNIT_AURA", "player")
    step()
    T.truthy(ns.Flares.Shown("infusion"), "seen at once")
end)

-- The engine checks five times a second in a fight and on every usable change.
T.test("procs: a check while a flare is up makes no garbage and repaints nothing", function()
    local ns = load("WARRIOR", { OVERPOWER })
    stub.EnterCombat()
    step()
    usable(OVERPOWER, true)
    stub.FireEvent("SPELL_UPDATE_USABLE")
    step()
    T.truthy(ns.Flares.Shown("overpower"))
    T.eq(ns.Data.Mine(), ns.Data.Mine(), "the class's list is kept")
    -- With the drain off (Overpower's default) the flare was shown as renewed by
    -- every check: repainted, and listeners told of a renewal.
    local paints, paint = 0, ns.Flares.Paint
    ns.Flares.Paint = function(...) paints = paints + 1; return paint(...) end
    for _ = 1, 5 do ns.Engine.Refresh() end
    T.eq(paints, 0, "five checks, no repaint")
    ns.Flares.Paint = paint
    local kb = require("helpers").garbageMadeBy(function() ns.Engine.Refresh() end, 20)
    T.truthy(kb < 2, "garbage of 20 checks: " .. kb .. " KB")
    -- Still the same proc and time left.
    local f = ns.Flares.live.overpower
    T.truthy(f.info.left and f.info.left > 0 and f.info.left <= 5, "time left " .. tostring(f.info.left))
end)

-- A character who hasn't trained a proc's spell never sees its alert, whatever
-- the game says about that spell: ready, instant, free, a dodge's combo point,
-- a parry or a block.
T.test("procs: no alert for a spell the character hasn't learned, every class", function()
    local classes = {}
    for _, p in ipairs(stub.procs and stub.procs.Data.PROCS or {}) do classes[p.class] = true end
    if not next(classes) then
        for _, c in ipairs({ "WARRIOR", "MAGE", "DRUID", "SHAMAN", "PALADIN", "PRIEST", "ROGUE", "HUNTER", "WARLOCK" }) do
            classes[c] = true
        end
    end
    classes.GEAR = nil
    for class in pairs(classes) do
        local ns = load(class, {}, function()
            for id in pairs(stub.knownSpells) do stub.knownSpells[id] = nil end
        end)
        stub.EnterCombat()
        local ids = {}
        for _, list in pairs(ns.Data.RANKS) do
            for _, id in ipairs(list) do ids[#ids + 1] = id end
        end
        -- Slow and full price first, so a change would count as a proc.
        for _, id in ipairs(ids) do
            usable(id, false); stub.castTimes[id] = 2500; stub.spellCosts[id] = { { cost = 100 } }
        end
        step()
        for _, id in ipairs(ids) do
            usable(id, true); stub.castTimes[id] = 0; stub.spellCosts[id] = { { cost = 0 } }
        end
        myDodge()
        stub.FireEvent("UNIT_COMBAT", "player", "PARRY", "", 0, 1)
        stub.FireEvent("UNIT_COMBAT", "player", "BLOCK", "", 0, 1)
        stub.FireEvent("SPELL_UPDATE_USABLE")
        step(); step(0.4)
        for _, p in ipairs(ns.Data.Mine()) do
            T.falsy(ns.Flares.Shown(p.key), class .. ": " .. p.key .. " lit though not learned")
        end
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end
end)
