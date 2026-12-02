local stub = require("stub")
local CW = require("cdmworld")
local ABW = require("abworld")

-- Work the action bars and the Cooldown Manager skip when nothing it reads has
-- changed: the reads, passes and timers a fight or an idle minute repeats. Each
-- test counts the waste its fix removes, and checks what the player sees still
-- follows the game.

local SHOUT, REND, BLOCK, RAGE, CLAP, WALL = 6673, 772, 2565, 2687, 6343, 871
local ESSENTIAL = 0

-- A warrior with the game's own Cooldown Manager (tests/cdmworld.lua), Rend held
-- by the game's icon and Thunder Clap drawn by Daylight UI's own.
local function cdm()
    stub.neverSecretAuras = {}
    local DUI = stub.Load({ actionbars = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "WARRIOR", friend = true },
                        target = { name = "Boar", reaction = 2 } })
        CW.Install({ with = SHOUT, known = { SHOUT, REND, BLOCK, RAGE, CLAP, WALL }, showAll = true })
    end })
    stub.RunTimers()
    DUI.DB.General().motion = false
    local AB = stub.actionbars
    local set = AB.CdmData.Current()
    AB.CdmData.AddPiece(set, CW.ID(REND, ESSENTIAL), "icon", 0, 0)
    AB.CdmData.AddPiece(set, CW.ID(CLAP, ESSENTIAL), "icon", 60, 0)
    AB.CdmData.Changed(); AB.CdmRows.Refresh(); stub.RunTimers()
    return DUI, AB
end

-- Counts C_Spell.GetSpellCooldown asked for the spells in ids. Returns the count
-- so far, and the undo.
local function countCooldownReads(ids)
    local n, real = 0, C_Spell.GetSpellCooldown
    C_Spell.GetSpellCooldown = function(id, ...)
        if ids[id] then n = n + 1 end
        return real(id, ...)
    end
    return function() return n end, function() C_Spell.GetSpellCooldown = real end
end

local function usableChange() stub.FireEvent("SPELL_UPDATE_USABLE"); stub.RunTimers() end

-- SPELL_UPDATE_USABLE comes with every rage, energy or mana change and the
-- target's health, in a fight and with every regen tick out of one. It used to
-- read every held spell's cooldown and charges again.
T.test("ab speed: a usable change reads no cooldown for a spell read as ready, and still dims it", function()
    local _, AB = cdm()
    local Fx = AB.CdmEffects
    local rend = CW.Item(CW.ID(REND, ESSENTIAL))
    T.eq(AB.CdmRows.DrawnBy(CW.ID(REND, ESSENTIAL)), "game")
    T.eq(AB.CdmRows.DrawnBy(CW.ID(CLAP, ESSENTIAL)), "own icon")
    local can = { [REND] = true, [CLAP] = true }
    local realUsable = C_Spell.IsSpellUsable
    C_Spell.IsSpellUsable = function(id) return can[id] == true, false end
    local reads, undo = countCooldownReads({ [REND] = true, [CLAP] = true })
    usableChange()
    T.eq(reads(), 0, "both ready: no cooldown read")
    T.eq(Fx.State(rend).usable, true)
    can[REND] = false
    usableChange()
    T.eq(reads(), 0, "still none")
    T.eq(Fx.State(rend).usable, false, "the usable answer is read every time")
    T.eq(Fx.State(rend).onCooldown, false, "the cooldown state kept")
    can[REND] = true
    usableChange()
    T.eq(Fx.State(rend).usable, true)
    -- A cooldown event still reads in full, and a spell on cooldown is read on
    -- a usable change too (its end, a wand shot's lockout).
    CW.Cooldown(REND, 10); stub.RunTimers()
    T.truthy(reads() >= 2, "the cooldown event read both")
    T.eq(Fx.State(rend).onCooldown, true)
    local before = reads()
    usableChange()
    T.eq(reads() - before, 1, "only Rend, on cooldown, is read again")
    CW.Cooldown(REND, nil); stub.RunTimers()
    T.eq(Fx.State(rend).onCooldown, false, "ready again")
    -- A pull can turn the reads secret, so the first usable change in a fight
    -- reads everything once more.
    stub.EnterCombat()
    before = reads()
    usableChange()
    T.eq(reads() - before, 2, "after the pull: both read")
    before = reads()
    usableChange()
    T.eq(reads() - before, 0, "then the ready ones rest again")
    stub.LeaveCombat()
    undo()
    C_Spell.IsSpellUsable = realUsable
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Every pass in a fight asked the game for the whole spell list again once it was
-- forgotten (a viewer shown at the pull forgets it).
T.test("ab speed: the spell list read in a fight is kept for it, unless a read came back secret", function()
    local _, AB = cdm()
    local R, Own = AB.CdmRows, AB.CdmOwn
    local reads, realRead = 0, Own.Read
    Own.Read = function(...) reads = reads + 1; return realRead(...) end
    stub.EnterCombat()
    Own.Forget()
    for _ = 1, 3 do R.Refresh(); stub.RunTimers() end
    T.eq(reads, 1, "three passes in a fight, one read")
    stub.LeaveCombat(); stub.RunTimers()
    R.Refresh(); stub.RunTimers()
    T.eq(reads, 2, "read fresh once the fight is over")
    -- One secret id in the answer: nothing kept, every pass reads again.
    local CV = _G.C_CooldownViewer
    local realSet = CV.GetCooldownViewerCategorySet
    CV.GetCooldownViewerCategorySet = function(...)
        local out = {}
        for i, v in ipairs(realSet(...) or {}) do out[i] = v end
        out[#out + 1] = stub.Secret(999999)
        return out
    end
    stub.EnterCombat()
    Own.Forget()
    reads = 0
    for _ = 1, 3 do R.Refresh(); stub.RunTimers() end
    T.eq(reads, 3, "a secret answer is never kept")
    CV.GetCooldownViewerCategorySet = realSet
    stub.LeaveCombat()
    Own.Read = realRead
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A pass runs on every aura change in a fight, mostly with the same pieces up.
T.test("ab speed: a pass with the same pieces up lays nothing out again; a change or a dragged chain does", function()
    local _, AB = cdm()
    local R, D = AB.CdmRows, AB.CdmData
    local lays, realLayout = 0, D.Layout
    D.Layout = function(...) lays = lays + 1; return realLayout(...) end
    R.Refresh(); stub.RunTimers()
    R.Refresh(); stub.RunTimers()
    T.eq(lays, 0, "two passes, the layout kept")
    local set = D.Current()
    local rend = CW.ID(REND, ESSENTIAL)
    D.Changed(); R.Refresh(); stub.RunTimers()
    T.eq(lays, 1, "the layout changed: laid out")
    -- The editor moves a chain's spot while dragging, before it calls the
    -- change in.
    set.pieces[rend].x = 200
    R.Refresh(); stub.RunTimers()
    T.eq(lays, 2, "a chain moved: laid out")
    T.eq(_G["DaylightUICdmPiece1_" .. rend].goalX, 200, "and the piece follows")
    D.Layout = realLayout
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The pet's health comes several times a second in a fight.
T.test("ab speed: the pet's events are looked at once a frame, a new pet kept among them", function()
    local _, AB = cdm()
    local A = AB.CdmAuras
    local calls, realPet = {}, A.PetChanged
    A.PetChanged = function(newPet) calls[#calls + 1] = newPet == true; return realPet(newPet) end
    stub.FireEvent("UNIT_HEALTH", "pet")
    stub.FireEvent("UNIT_HEALTH", "pet")
    stub.FireEvent("UNIT_FLAGS", "pet")
    stub.RunTimers()
    T.deq(calls, { false }, "three events, one look")
    calls = {}
    stub.FireEvent("UNIT_HEALTH", "pet")
    stub.FireEvent("UNIT_PET", "player")
    stub.FireEvent("UNIT_HEALTH", "pet")
    stub.RunTimers()
    T.deq(calls, { true }, "a new pet among them: told so")
    A.PetChanged = realPet
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The action bars --------------------------------------------------------

local function bars(opts)
    opts = opts or {}
    return stub.Load({ actionbars = true, before = function() ABW.newWorld(opts) end })
end
local function btn(key, i) return stub.actionbars.Bars.buttons[key][i] end
local function cooldowns() stub.FireEvent("SPELL_UPDATE_COOLDOWN"); stub.RunTimers() end

-- During the global cooldown every button asks whether its cooldown is a real
-- one, each paint.
T.test("ab speed: one paint asks each spell's cooldown once, and every button with it still pings", function()
    local DUI = bars({ slots = { [1] = { texture = "a", spellID = 11 }, [2] = { texture = "a", spellID = 11 } } })
    local bumps, bump = {}, DUI.Motion.Bump
    DUI.Motion.Bump = function(region, ...) bumps[region] = (bumps[region] or 0) + 1; return bump(region, ...) end
    stub.EnterCombat()
    stub.slots[1].cooldown, stub.slots[2].cooldown = true, true
    local reads, undo = countCooldownReads({ [11] = true })
    stub.spellCooldowns[11] = "gcd"
    cooldowns()
    T.eq(reads(), 1, "two buttons, one spell: one read")
    stub.spellCooldowns[11] = "real"
    cooldowns()
    T.eq(reads(), 2, "a new paint asks again")
    undo()
    local b1, b2 = btn("main", 1), btn("main", 2)
    b1.cooldown:GetScript("OnCooldownDone")(b1.cooldown)
    b2.cooldown:GetScript("OnCooldownDone")(b2.cooldown)
    T.eq(bumps[b1.icon], 1, "the first pings")
    T.eq(bumps[b2.icon], 1, "and the second, from the same answer")
    stub.LeaveCombat()
    DUI.Motion.Bump = bump
end)

-- With a slot that can't be read (secret), the key map came back partial and was
-- built again for every icon of every pass.
T.test("ab speed: a key map read with a slot hidden is kept until the bars, bindings or fight change", function()
    bars({ bindings = { ACTIONBUTTON1 = { "1" }, ACTIONBUTTON2 = { "2" } },
        slots = { [1] = { texture = "a", spellID = 11 }, [2] = { texture = "b", spellID = 12 } } })
    local Keys = stub.actionbars.Keys
    local realName = C_Spell.GetSpellName
    C_Spell.GetSpellName = function(id) return ({ [11] = "Rend", [12] = "Hamstring" })[id] end
    stub.slots[1].spellID = stub.Secret(11)
    Keys.OnEvent("UPDATE_BINDINGS")
    local asked, real = 0, _G.GetActionInfo
    _G.GetActionInfo = function(...) asked = asked + 1; return real(...) end
    Keys.CastKey("Hamstring")
    local once = asked
    T.truthy(once > 0, "read")
    Keys.CastKey("Hamstring"); Keys.CastKey("Rend")
    T.eq(asked, once, "asked again: the same map")
    stub.slots[1].spellID = 11
    Keys.OnEvent("ACTIONBAR_SLOT_CHANGED")
    T.eq(Keys.CastKey("Hamstring"), "2", "the bars changed: read again, whole")
    stub.slots[1].spellID = stub.Secret(11)
    Keys.OnEvent("UPDATE_BINDINGS")
    Keys.CastKey("Rend")
    local partial = asked
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    Keys.CastKey("Rend")
    T.truthy(asked > partial, "a fight's end reads it again")
    _G.GetActionInfo = real
    C_Spell.GetSpellName = realName
end)

-- A totem's time was written ten times a second, its string made each time.
T.test("ab speed: a totem's time key changes exactly when its text does", function()
    bars()
    local Totems = stub.actionbars.Totems
    local lastKey, lastText
    local left = 0
    while left < 200000 do
        local key, text = Totems.TimeKey(left), Totems.Time(left)
        if lastKey ~= nil then
            T.eq(key ~= lastKey, text ~= lastText, "at " .. left .. "s: " .. text)
        end
        lastKey, lastText = key, text
        -- Fine steps where the text changes by the second, coarser for hours and days.
        left = left + (left < 4000 and 0.37 or 37)
    end
    T.eq(Totems.TimeKey(nil), 0)
    T.eq(Totems.Time(nil), "")
end)
