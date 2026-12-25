-- The missing-buffs row on retail, each class's own reminders
-- (DaylightUI_Buffs/ReminderRetail.lua): stances and forms, buffs you put on
-- someone else, a second poison, weapon oils beside an imbue, and your demon.
local stub = require("stub")
local RW = require("retailworld")
local World = require("reminderworld")
local entry, keys, settle = World.Entry, World.Keys, World.Settle

local NAMES = {
    [2823] = "Deadly Poison", [381664] = "Amplifying Poison", [315584] = "Instant Poison", [8679] = "Wound Poison",
    [3408] = "Crippling Poison", [381637] = "Atrophic Poison", [5761] = "Numbing Poison",
    [52127] = "Water Shield", [974] = "Earth Shield", [383648] = "Earth Shield", [33757] = "Windfury Weapon",
    [318038] = "Flametongue Weapon", [382021] = "Earthliving Weapon", [457481] = "Tidecaller's Guard",
    [457496] = "Tidecaller's Guard", [462757] = "Thunderstrike Ward", [462742] = "Thunderstrike Ward",
    [474750] = "Symbiotic Relationship", [474754] = "Symbiotic Relationship", [24858] = "Moonkin Form",
    [386164] = "Battle Stance", [386196] = "Berserker Stance", [386208] = "Defensive Stance",
    [53563] = "Beacon of Light", [156910] = "Beacon of Faith", [369459] = "Source of Magic",
    [360827] = "Blistering Scales", [412710] = "Timelessness", [408233] = "Bestow Weyrnstone",
    [410318] = "Bestow Weyrnstone", [20707] = "Soulstone", [30146] = "Summon Felguard", [688] = "Summon Imp",
    [697] = "Summon Voidwalker", [366222] = "Summon Sayaad", [691] = "Summon Felhunter", [465] = "Devotion Aura",
    [433583] = "Rite of Adjuration",
}

-- opts: known, group = { party1 = { class, role } }, where, forms = { { spell, active } }.
local function login(class, spec, opts)
    opts = opts or {}
    stub.Load({ game = "retail", buffs = true, before = function()
        _G.GameTooltip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
        CreateFrame("Frame", "BuffFrame", UIParent)
        CreateFrame("Frame", "DebuffFrame", UIParent)
        RW.Player({ class = class, spec = spec })
        stub.units.player.level = 90
        for u, m in pairs(opts.group or {}) do
            stub.units[u] = { name = u, class = m[1], role = m[2], isPlayer = true, guid = "Player-1-" .. u }
        end
        for id, n in pairs(NAMES) do stub.spells[id] = { name = n } end
        stub.BagReads()
        stub.SpellReads()
        stub.overlay = stub.overlay or {}
        _G.C_SpellActivationOverlay = { IsSpellOverlayed = function(id) return stub.overlay[id] == true end }
        stub.formBar = opts.forms or {}
        local hadN, hadInfo = GetNumShapeshiftForms, GetShapeshiftFormInfo
        _G.GetNumShapeshiftForms = function() return #stub.formBar end
        _G.GetShapeshiftFormInfo = function(i)
            local f = stub.formBar[i]
            if f then return 1, f[2] == true, true, f[1] end
        end
        local had = C_UnitAuras.GetPlayerAuraBySpellID
        C_UnitAuras.GetPlayerAuraBySpellID = function(id)
            if stub.AurasRestricted() and not stub.neverSecretAuras[id] then return nil end
            for _, a in ipairs(stub.auras.player and stub.auras.player.HELPFUL or {}) do
                if a.spellId == id then return a end
            end
        end
        stub.onReset[#stub.onReset + 1] = function()
            C_UnitAuras.GetPlayerAuraBySpellID = had
            _G.GetNumShapeshiftForms, _G.GetShapeshiftFormInfo = hadN, hadInfo
        end
    end })
    for id in pairs(stub.knownSpells) do stub.knownSpells[id] = nil end
    for _, id in ipairs(opts.known or {}) do stub.knownSpells[id] = true end
    stub.neverSecretAuras, stub.overlay, stub.spellCooldowns = {}, {}, {}
    if opts.where ~= "world" then
        stub.SetInstance(opts.where or "party")
        stub.difficulty = opts.where == "raid" and 14 or 1
    end
    stub.SetGroup(opts.group ~= nil, opts.raid == true)
    stub.RunTimers()
    return stub.buffs
end
local function mine(id, extra)
    local a = { name = NAMES[id], spellId = id, isFromPlayerOrPlayerPet = true, sourceUnit = "player", expirationTime = 0 }
    for k, v in pairs(extra or {}) do a[k] = v end
    return a
end
-- The same buff from someone else.
local function theirs(id) return { name = NAMES[id], spellId = id, sourceUnit = "party4", isFromPlayerOrPlayerPet = true, expirationTime = 0 } end
local function wear(u, ...)
    stub.SetAuras(u, "HELPFUL", { ... })
end
local function set(key, v) DaylightUI:Set("Buffs", "settings.reminder." .. key, v) end
local function list(BL) return table.concat(keys(BL.Reminder.Collect()), " ") end
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function tileOf(BL, key)
    for _, t in ipairs(BL.ReminderRow.active) do if t.key == key and t:IsShown() then return t end end
end

T.test("retail class reminder: two poisons of each kind with Dragon-Tempered Blades, one without", function()
    local BL = login("ROGUE", 1, { known = { 2823, 381664, 315584, 3408, 381637, 381801 } })
    T.eq(list(BL), "lethal nonlethal")
    T.eq(entry(BL.Reminder.Collect(), "lethal").spell, 2823)
    wear("player", mine(2823), mine(3408))
    T.eq(list(BL), "lethal nonlethal", "one of each isn't enough")
    T.eq(entry(BL.Reminder.Collect(), "lethal").spell, 381664, "the one that isn't on")
    T.eq(entry(BL.Reminder.Collect(), "nonlethal").spell, 381637)
    wear("player", mine(2823), mine(315584), mine(3408), mine(381637))
    T.eq(list(BL), "")
    -- The pair last worn is what the icon offers next.
    wear("player", mine(2823), mine(3408), mine(381637))
    T.eq(entry(BL.Reminder.Collect(), "lethal").spell, 315584)
    -- Picked by hand, and already on: the icon offers another one.
    set("picker", true)
    set("self.classActions", { lethal = { castSpellID = 2823 } })
    T.eq(entry(BL.Reminder.Collect(), "lethal").spell, 315584)
    -- Only one of a kind known: one is all there is to ask for.
    stub.knownSpells[381637] = nil
    wear("player", mine(2823), mine(315584), mine(3408))
    T.eq(list(BL), "")
    stub.knownSpells[381637], stub.knownSpells[381801] = true, nil
    wear("player", mine(2823), mine(3408))
    T.eq(list(BL), "", "without the talent")
    clean()
end)

T.test("retail class reminder: no oil over an imbue or a rite, other classes still asked", function()
    local function oils(class, spec, known)
        local BL = login(class, spec, { known = known })
        set("items.oil", true)
        stub.equipped[16] = { id = 7, class = 2, subClass = 4 }
        stub.bagItems = { [243734] = 3 }
        return entry(BL.Reminder.Collect(), "weapon_mh_temp")
    end
    T.isnil(oils("SHAMAN", 2, { 33757, 318038 }), "Enhancement")
    T.isnil(oils("SHAMAN", 3, { 382021 }), "Restoration")
    T.isnil(oils("PALADIN", 2, { 433583 }), "a paladin with a rite")
    T.truthy(oils("PALADIN", 3, {}), "a paladin with none")
    T.truthy(oils("WARRIOR", 1, {}), "a warrior")
end)

T.test("retail class reminder: another paladin's aura isn't yours", function()
    local BL = login("PALADIN", 3, { known = { 465 }, group = { party1 = { "PALADIN", "TANK" } } })
    -- The client's flag says any player cast it; who did is sourceUnit.
    wear("player", mine(465, { sourceUnit = "party1" }))
    T.eq(list(BL), "paladinaura")
    wear("player", mine(465))
    T.eq(list(BL), "")
end)

T.test("retail class reminder: Tidecaller's Guard with a shield, and Thunderstrike Ward gives way", function()
    local BL = login("SHAMAN", 3, { known = { 457481, 462757 } })
    T.eq(list(BL), "", "no shield")
    stub.equipped[17] = { id = 5, class = 4, subClass = 6, equipLoc = "INVTYPE_SHIELD" }
    T.eq(list(BL), "tidecaller")
    stub.SetWeaponEnchants({ { slot = 1, enchantID = 7528, enchantType = 3, timeLeft = 60000 } })
    T.eq(list(BL), "")
    set("self.picks.tidecaller", false)
    T.eq(list(BL), "", "Thunderstrike Ward doesn't ask to replace it")
    stub.SetWeaponEnchants({})
    T.eq(list(BL), "thunderstrike", "as before with Tidecaller's Guard unticked")
end)

T.test("retail class reminder: Earth Shield on an ally, yours only, off until ticked", function()
    local BL = login("SHAMAN", 3, { known = { 974, 383010, 52127 },
        group = { party1 = { "WARRIOR", "TANK" }, party2 = { "MAGE", "DAMAGER" } } })
    wear("player", mine(52127), mine(383648))
    T.eq(list(BL), "", "off by default")
    set("self.picks.earthally", true)
    local e = entry(BL.Reminder.Collect(), "earthally")
    T.truthy(e)
    T.eq(e.macro, "/cast [nocombat,@target,help,nodead][nocombat,@party1] Earth Shield", "your target, else the tank")
    wear("party1", theirs(974))
    T.eq(list(BL), "earthally", "another shaman's")
    wear("party2", mine(974))
    T.eq(list(BL), "")
    stub.SetGroup(false, false)
    wear("party2")
    T.eq(list(BL), "", "alone")
    clean()
end)

T.test("retail class reminder: Symbiotic Relationship in a group, another druid's doesn't count", function()
    local BL = login("DRUID", 4, { known = { 474750 }, group = { party1 = { "WARRIOR", "TANK" } } })
    T.eq(list(BL), "symbiotic")
    wear("player", mine(474750, { sourceUnit = "party1" }))
    T.eq(list(BL), "symbiotic", "you were chosen, you chose nobody")
    wear("player", mine(474754))
    T.eq(list(BL), "")
    wear("player")
    stub.SetGroup(false, false)
    T.eq(list(BL), "", "alone")
end)

T.test("retail class reminder: Moonkin Form only in a fight, for Balance, and it stays in sight", function()
    local opts = { known = { 24858 }, forms = { { 5487 }, { 768 }, { 24858 } } }
    local BL = login("DRUID", 1, opts)
    set("self.picks.moonkin", true)
    T.eq(list(BL), "", "out of a fight")
    stub.EnterCombat(); stub.RunTimers(); settle()
    local e = entry(BL.Reminder.Collect(), "moonkin")
    T.truthy(e); T.isnil(e.macro, "nothing to click in a fight")
    stub.FireEvent("UPDATE_SHAPESHIFT_FORM"); stub.RunTimers(); settle()
    local t = tileOf(BL, "moonkin")
    T.truthy(t, "drawn"); T.truthy(t:GetAlpha() > 0.4, "and not faded away: " .. tostring(t:GetAlpha()))
    stub.formBar[3][2] = true
    stub.FireEvent("UPDATE_SHAPESHIFT_FORM"); stub.RunTimers(); settle()
    T.isnil(tileOf(BL, "moonkin"), "gone once in the form")
    stub.LeaveCombat()
    BL = login("DRUID", 2, opts)
    set("self.picks.moonkin", true)
    stub.EnterCombat()
    T.eq(list(BL), "", "a Feral druid")
    stub.LeaveCombat()
    clean()
end)

T.test("retail class reminder: the stance your specialization fights in", function()
    local want = { 386164, 386196, 386208 }
    for spec = 1, 3 do
        local other = spec == 3 and 386164 or 386208
        local BL = login("WARRIOR", spec, { known = { 386164, 386196, 386208 },
            forms = { { want[spec] }, { other, true } } })
        local e = entry(BL.Reminder.Collect(), "stance")
        T.truthy(e, "spec " .. spec); T.eq(e.spell, want[spec])
        T.eq(e.macro, "/cast [nocombat] " .. NAMES[want[spec]])
        stub.EnterCombat()
        T.eq(list(BL), "", "a stance changed on purpose in a fight")
        stub.LeaveCombat()
        stub.formBar[1][2], stub.formBar[2][2] = true, false
        T.eq(list(BL), "")
        stub.formBar = { { other, true } }
        T.eq(list(BL), "", "a stance you don't have")
    end
    clean()
end)

T.test("retail class reminder: beacons from the auras, and from the game's glow in a fight or a key", function()
    local BL = login("PALADIN", 1, { known = { 53563, 156910 },
        group = { party1 = { "WARRIOR", "TANK" }, party2 = { "PALADIN", "DAMAGER" } } })
    T.eq(list(BL), "beacon beaconfaith")
    wear("party1", mine(53563)); wear("party2", theirs(156910))
    T.eq(list(BL), "beaconfaith", "another paladin's Beacon of Faith isn't yours")
    wear("player", mine(156910))
    T.eq(list(BL), "", "one on yourself counts")
    -- A key, between pulls: the auras can't be read.
    stub.SetRestriction("ChallengeMode", true)
    T.eq(list(BL), "")
    stub.overlay[53563] = true
    T.eq(list(BL), "beacon")
    stub.EnterCombat()
    BL.Reminder.Refresh()
    local e = entry(BL.Reminder.Collect(), "beacon")
    T.truthy(e, "the tank died in the fight"); T.isnil(e.macro)
    stub.overlay[53563] = nil
    stub.FireEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 53563); stub.RunTimers(); settle()
    T.isnil(tileOf(BL, "beacon"))
    stub.LeaveCombat()
    stub.SetRestriction("ChallengeMode", false)
    wear("party1"); wear("player")
    stub.knownSpells[200025] = true
    T.eq(list(BL), "beaconfaith", "Beacon of Virtue took Beacon of Light's place")
    stub.SetInstance("none")
    T.eq(list(BL), "", "the open world")
    clean()
end)

T.test("retail class reminder: an evoker's four, each on the right ally", function()
    local group = { party1 = { "WARRIOR", "TANK" }, party2 = { "PRIEST", "HEALER" }, party3 = { "MAGE", "DAMAGER" } }
    local BL = login("EVOKER", 3, { known = { 369459, 360827, 412710, 408233 }, group = group })
    T.eq(list(BL), "sourcemagic scales timelessness weyrnstone")
    local l = BL.Reminder.Collect()
    T.eq(entry(l, "sourcemagic").macro, "/cast [nocombat,@target,help,nodead][nocombat,@party2] Source of Magic")
    T.eq(entry(l, "scales").macro, "/cast [nocombat,@target,help,nodead][nocombat,@party1] Blistering Scales")
    T.eq(entry(l, "timelessness").macro, "/cast [nocombat,@target,help,nodead][nocombat] Timelessness")
    wear("party2", mine(369459)); wear("party1", mine(360827)); wear("party3", mine(412710), mine(410318))
    wear("player", mine(410318))
    T.eq(list(BL), "")
    wear("party3", mine(412710))
    T.eq(list(BL), "weyrnstone", "your own half of the pair doesn't count")
    -- Used and on cooldown: nothing to press yet.
    stub.spellCooldowns[408233] = true
    local cd = C_Spell.GetSpellCooldown
    C_Spell.GetSpellCooldown = function(id)
        local c = cd(id)
        c.startTime, c.duration = GetTime() - 10, 60
        return c
    end
    T.eq(list(BL), "")
    T.near(BL.Reminder.nextLook, GetTime() + 50, 0.01, "looks again when it's ready")
    stub.spellCooldowns[408233] = "gcd"
    T.eq(list(BL), "weyrnstone", "the global cooldown isn't one")
    C_Spell.GetSpellCooldown = cd
    -- In a fight: only what the client says is readable.
    stub.EnterCombat()
    wear("party2")
    T.eq(list(BL), "")
    stub.neverSecretAuras[369459] = true
    T.eq(list(BL), "sourcemagic")
    stub.LeaveCombat()
    clean()
end)

T.test("retail class reminder: Source of Magic needs a healer in reach, and one out of sight still counts", function()
    local BL = login("EVOKER", 1, { known = { 369459 }, group = { party1 = { "WARRIOR", "TANK" } } })
    T.eq(list(BL), "", "no healer")
    stub.units.party2 = { name = "party2", class = "PRIEST", role = "HEALER", isPlayer = true, guid = "Player-1-party2" }
    wear("party2", mine(369459))
    T.eq(list(BL), "")
    -- The healer runs off: the client drops their auras, not the buff.
    local vis = UnitIsVisible
    _G.UnitIsVisible = function(u) return u ~= "party2" end
    wear("party2")
    stub.units.party3 = { name = "party3", class = "PRIEST", role = "HEALER", isPlayer = true, guid = "Player-1-party3" }
    T.eq(list(BL), "", "can't tell, so nothing")
    _G.UnitIsVisible = vis
    T.eq(list(BL), "sourcemagic", "back in sight without it")
end)

T.test("retail class reminder: Soulstone on you or anyone, off until ticked, quiet on cooldown", function()
    local BL = login("WARLOCK", 2, { known = { 20707 }, group = { party1 = { "PRIEST", "HEALER" } } })
    T.eq(list(BL), "")
    set("self.picks.soulstone", true)
    T.eq(entry(BL.Reminder.Collect(), "soulstone").macro,
        "/cast [nocombat,@target,help,nodead][nocombat,@party1] Soulstone")
    wear("party1", mine(20707))
    T.eq(list(BL), "")
    wear("party1"); wear("player", mine(20707))
    T.eq(list(BL), "")
    wear("player")
    stub.SetGroup(false, false)
    T.eq(entry(BL.Reminder.Collect(), "soulstone").macro,
        "/cast [nocombat,@target,help,nodead][nocombat,@player] Soulstone", "alone")
    C_Spell.GetSpellCooldown = function()
        return { isActive = true, isEnabled = true, startTime = GetTime() - 5, duration = 600 }
    end
    T.eq(list(BL), "")
end)

T.test("retail class reminder: the wrong demon out", function()
    local BL = login("WARLOCK", 2, { known = { 30146, 688, 697, 691 } })
    T.eq(list(BL), "", "none out")
    stub.units.pet = { name = "Zagmid", family = "Imp", familyID = 23 }
    local e = entry(BL.Reminder.Collect(), "demon")
    T.truthy(e); T.eq(e.macro, "/cast [nocombat] Summon Felguard")
    stub.units.pet.familyID = 104
    T.eq(list(BL), "", "a Felguard by another look")
    set("self.wantDemon", "felhunter")
    T.eq(entry(BL.Reminder.Collect(), "demon").spell, 691)
    set("self.wantDemon", "sayaad")
    T.eq(list(BL), "", "one you can't summon")
    set("self.wantDemon", "auto")
    stub.knownSpells[30146] = nil
    stub.units.pet.familyID = 23
    T.eq(list(BL), "", "Affliction and Destruction: any demon, until one is picked")
    set("self.wantDemon", "imp")
    stub.units.pet.familyID = stub.Secret(15)
    T.eq(list(BL), "", "hidden: can't tell")
    clean()
end)

-- A 40-man raid: one member's aura change reads that member, not everyone.
T.test("retail class reminder: a raid isn't read again when one member's auras change", function()
    local group = {}
    for i = 1, 40 do group["raid" .. i] = { "MAGE", i == 2 and "HEALER" or "DAMAGER" } end
    local BL = login("EVOKER", 1, { known = { 369459 }, group = group, raid = true, where = "raid" })
    BL.Reminder.RefreshSoon(); stub.RunTimers()
    local reads, get = 0, C_UnitAuras.GetAuraDataBySpellName
    C_UnitAuras.GetAuraDataBySpellName = function(...) reads = reads + 1; return get(...) end
    stub.FireEvent("UNIT_AURA", "raid7")
    stub.RunTimers()
    C_UnitAuras.GetAuraDataBySpellName = get
    T.truthy(reads > 0 and reads < 8, "reads: " .. reads)
end)

T.test("retail class reminder: existing profiles keep them off, new ones start with them", function()
    local function pick(p, k)
        local s = p.modules.Buffs and p.modules.Buffs.settings
        local picks = s and s.reminder and s.reminder.self and s.reminder.self.picks
        return picks and picks[k]
    end
    local DUI = stub.Load({ game = "retail", buffs = true, before = function()
        DaylightUIDB = { version = 2, profileData = {
            Old = { modules = {} },
            On = { modules = { Buffs = { settings = { reminder = { self = { picks = { stance = true } } } } } } } } }
    end })
    local pd = DaylightUIDB.profileData
    for _, k in ipairs({ "tidecaller", "symbiotic", "stance", "beacon", "beaconfaith", "sourcemagic", "scales",
        "timelessness", "weyrnstone", "demon" }) do T.eq(pick(pd.Old, k), false, k) end
    T.eq(pick(pd.On, "stance"), true, "one ticked stays on")
    pd.Old.modules.Buffs.settings.reminder.self.picks.stance = true
    DUI.DB.Init()
    T.eq(pick(pd.Old, "stance"), true, "only once")
    DUI.Profiles.Create("Fresh")
    T.eq(pd.Fresh.classReminders1, true)
    DUI = stub.Load({ game = "retail", buffs = true })
    local first = DaylightUIDB.profileData[DUI.DB.DEFAULT]
    T.eq(first.classReminders1, true)
    T.isnil(pick(first, "stance"), "a fresh install has them on")
end)
