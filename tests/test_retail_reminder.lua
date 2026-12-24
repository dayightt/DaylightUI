-- The missing-buffs row on retail: retail's raid buffs, class buffs and
-- consumables in place of WoW: Forever's.
local stub = require("stub")
local RW = require("retailworld")
local World = require("reminderworld")
local entry, keys = World.Entry, World.Keys

local NAMES = {
    [21562] = "Power Word: Fortitude", [1126] = "Mark of the Wild", [1459] = "Arcane Intellect", [6673] = "Battle Shout",
    [462854] = "Skyfury", [364342] = "Blessing of the Bronze", [381732] = "Blessing of the Bronze",
    [381748] = "Blessing of the Bronze", [465] = "Devotion Aura", [32223] = "Crusader Aura", [2823] = "Deadly Poison",
    [315584] = "Instant Poison", [3408] = "Crippling Poison", [52127] = "Water Shield", [192106] = "Lightning Shield",
    [974] = "Earth Shield", [383648] = "Earth Shield", [33757] = "Windfury Weapon", [318038] = "Flametongue Weapon",
    [382021] = "Earthliving Weapon", [433583] = "Rite of Adjuration", [433568] = "Rite of Sanctification",
    [462757] = "Thunderstrike Ward", [461960] = "Well Fed", [1232076] = "Hearty Well Fed",
}

-- units.player's class and spec come from me; stat is that spec's own (2 Agility, 4 Intellect).
local function login(me, opts)
    opts = opts or {}
    stub.Load({ game = "retail", buffs = true, before = function()
        _G.GameTooltip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
        CreateFrame("Frame", "BuffFrame", UIParent)
        CreateFrame("Frame", "DebuffFrame", UIParent)
        RW.Player({ class = me.class, spec = me.spec })
        stub.units.player.level = 90
        local info = C_SpecializationInfo.GetSpecializationInfo
        C_SpecializationInfo.GetSpecializationInfo = function(i)
            local id, name = info(i)
            return id, name, "", 1, "DAMAGER", me.stat
        end
        for u, class in pairs(opts.group or {}) do stub.units[u] = { name = u, class = class, isPlayer = true } end
        for id, n in pairs(NAMES) do stub.spells[id] = { name = n } end
        stub.BagReads()
        local had = C_UnitAuras.GetPlayerAuraBySpellID
        C_UnitAuras.GetPlayerAuraBySpellID = function(id)
            for _, a in ipairs(stub.auras.player and stub.auras.player.HELPFUL or {}) do
                if a.spellId == id then return a end
            end
        end
        stub.onReset[#stub.onReset + 1] = function() C_UnitAuras.GetPlayerAuraBySpellID = had end
    end })
    for id in pairs(stub.knownSpells) do stub.knownSpells[id] = nil end
    for _, id in ipairs(opts.known or {}) do stub.knownSpells[id] = true end
    stub.neverSecretAuras = {}
    stub.SetInstance("party")
    stub.difficulty = 1
    DaylightUI:Set("Buffs", "settings.reminder.raid.mine", true)
    stub.SetGroup(opts.group ~= nil, false)
    stub.RunTimers()
    return stub.buffs
end
local function aura(id, extra)
    local a = { name = NAMES[id], spellId = id, isFromPlayerOrPlayerPet = true, sourceUnit = "player", expirationTime = 0 }
    for k, v in pairs(extra or {}) do a[k] = v end
    return a
end
local function wear(...) stub.SetAuras("player", "HELPFUL", { ... }) end
local function set(key, v) DaylightUI:Set("Buffs", "settings.reminder." .. key, v) end

T.test("retail reminder: an evoker sees who lacks Blessing of the Bronze, whichever class's copy the rest wear", function()
    local BL = login({ class = "EVOKER", spec = 1, stat = 4 },
        { known = { 364342 }, group = { party1 = "WARRIOR", party2 = "MONK" } })
    stub.SetAuras("party1", "HELPFUL", { aura(381748) })
    local e = entry(BL.Reminder.Collect(), "bronze")
    T.truthy(e, "asked for")
    T.eq(e.kind, "give"); T.eq(e.have, 1); T.eq(e.total, 3)
    T.eq(e.spell, 364342); T.eq(e.unit, "player", "one cast on yourself reaches the group")
    wear(aura(381732)); stub.SetAuras("party2", "HELPFUL", { aura(381748) })
    T.isnil(entry(BL.Reminder.Collect(), "bronze"), "everyone has it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail reminder: you're asked only for raid buffs your specialization uses", function()
    local group = { party1 = "MAGE", party2 = "WARRIOR", party3 = "SHAMAN" }
    local BL = login({ class = "MONK", spec = 3, stat = 2 }, { group = group })
    local k = table.concat(keys(BL.Reminder.Collect()), " ")
    T.eq(k, "shout skyfury", "a Windwalker")
    BL = login({ class = "MONK", spec = 2, stat = 4 }, { group = group })
    k = table.concat(keys(BL.Reminder.Collect()), " ")
    T.eq(k, "intellect skyfury", "a Mistweaver")
end)

T.test("retail reminder: a rogue with no poisons sees one icon for each kind", function()
    local BL = login({ class = "ROGUE", spec = 1, stat = 2 }, { known = { 2823, 315584, 3408 } })
    local list = BL.Reminder.Collect()
    T.eq(table.concat(keys(list), " "), "lethal nonlethal")
    T.eq(entry(list, "lethal").spell, 2823)
    wear(aura(315584))
    T.eq(table.concat(keys(BL.Reminder.Collect()), " "), "nonlethal", "any lethal poison will do")
end)

T.test("retail reminder: a shaman's shields and imbues follow the specialization's spells", function()
    -- Restoration: Water Shield first, Earthliving and not Flametongue.
    local BL = login({ class = "SHAMAN", spec = 3, stat = 4 }, { known = { 52127, 192106, 974, 318038, 382021, 61295 } })
    local list = BL.Reminder.Collect()
    T.eq(table.concat(keys(list), " "), "shield earthliving")
    T.eq(entry(list, "shield").spell, 52127)
    wear(aura(974))
    T.eq(table.concat(keys(BL.Reminder.Collect()), " "), "earthliving", "Earth Shield is a shield")
    -- With Elemental Orbit it sits beside another one.
    stub.knownSpells[383010] = true
    T.eq(table.concat(keys(BL.Reminder.Collect()), " "), "shield earthliving")
    wear(aura(52127))
    T.eq(table.concat(keys(BL.Reminder.Collect()), " "), "earthshield earthliving")
    -- Enhancement: the weapon's own enchant counts when no buff shows.
    BL = login({ class = "SHAMAN", spec = 2, stat = 2 }, { known = { 192106, 33757, 318038 } })
    wear(aura(192106))
    T.eq(table.concat(keys(BL.Reminder.Collect()), " "), "windfury flametongue")
    stub.SetWeaponEnchants({ { slot = 0, enchantID = 5401, enchantType = 3, timeLeft = 60000 } })
    T.eq(table.concat(keys(BL.Reminder.Collect()), " "), "flametongue")
    stub.SetWeaponEnchants({})
end)

T.test("retail reminder: Thunderstrike Ward only with a shield, a paladin's rite either way", function()
    local BL = login({ class = "SHAMAN", spec = 1, stat = 4 }, { known = { 462757 } })
    T.eq(#BL.Reminder.Collect(), 0, "no shield")
    stub.equipped[17] = { id = 5, class = 4, subClass = 6, equipLoc = "INVTYPE_SHIELD" }
    T.eq(table.concat(keys(BL.Reminder.Collect()), " "), "thunderstrike")
    BL = login({ class = "PALADIN", spec = 1, stat = 4 }, { known = { 465, 32223, 433583 } })
    local list = BL.Reminder.Collect()
    T.eq(table.concat(keys(list), " "), "paladinaura rite")
    T.eq(entry(list, "paladinaura").spell, 465)
    stub.SetWeaponEnchants({ { slot = 0, enchantID = 7144, timeLeft = 60000 } })
    wear(aura(32223))
    T.eq(#BL.Reminder.Collect(), 0)
    stub.SetWeaponEnchants({})
end)

T.test("retail reminder: Well Fed eats a food that gives it, and Hearty food counts", function()
    local BL = login({ class = "MAGE", spec = 1, stat = 4 })
    set("items.wellFed", true)
    stub.bagSlots = { { id = 1111, count = 9 }, { id = 242275, count = 4 } }
    stub.itemInfo = { [1111] = { minLevel = 1 }, [242275] = { minLevel = 1 } }
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    local e = entry(BL.Reminder.Collect(), "wellfed")
    T.truthy(e); T.eq(e.item, 242275, "not the plain bread"); T.eq(e.count, 4)
    wear(aura(1232076))
    T.isnil(entry(BL.Reminder.Collect(), "wellfed"))
end)

T.test("retail reminder: a flask is asked for until one is on, and the click drinks your kind", function()
    local BL = login({ class = "MAGE", spec = 1, stat = 4 })
    set("items.flask", true); set("items.rune", true)
    stub.bagItems = { [241326] = 2, [241322] = 5 }
    stub.itemInfo = { [241326] = { minLevel = 1 }, [241322] = { minLevel = 1 } }
    local list = BL.Reminder.Collect()
    T.eq(table.concat(keys(list), " "), "flask rune")
    T.eq(entry(list, "flask").item, 241322)
    T.eq(entry(list, "flask").macro, "/use [nocombat] item:241322")
    T.isnil(entry(list, "rune").item, "none carried: shown, nothing to click")
    -- Another kind on, then gone: that kind is what the click drinks next.
    wear(aura(1235111), aura(1264426))
    T.eq(#BL.Reminder.Collect(), 0)
    wear()
    T.eq(entry(BL.Reminder.Collect(), "flask").item, 241326)
    -- Five minutes left with Show below at ten.
    set("items.flaskBelow", 10)
    wear(aura(1235111, { expirationTime = GetTime() + 300 }), aura(1264426))
    T.eq(entry(BL.Reminder.Collect(), "flask").expireAt, GetTime() + 300)
end)

T.test("retail reminder: oils, stones and a bow's shots, and a pick saved on WoW: Forever means Auto", function()
    local BL = login({ class = "HUNTER", spec = 2, stat = 2 })
    set("items.oil", true)
    stub.equipped[16] = { id = 7, class = 2, subClass = 2 }
    stub.bagItems = { [257750] = 3, [237371] = 3 }
    local e = entry(BL.Reminder.Collect(), "weapon_mh_temp")
    T.truthy(e); T.eq(e.item, 257750, "shots, never a whetstone on a bow")
    set("hands", { HUNTER = { mhTemp = "wizardoil" } })
    T.eq(entry(BL.Reminder.Collect(), "weapon_mh_temp").item, 257750)
    stub.equipped[16] = { id = 7, class = 2, subClass = 7 }
    T.eq(entry(BL.Reminder.Collect(), "weapon_mh_temp").item, 237371, "a sword takes the stone")
end)

-- A profile brought from WoW: Forever can have every one of its reminders on.
T.test("retail reminder: WoW: Forever's own reminders switched on do nothing and break nothing", function()
    for _, class in ipairs({ "MAGE", "WARLOCK", "HUNTER", "DRUID" }) do
        local BL = login({ class = class, spec = 1, stat = 4 })
        for _, k in ipairs({ "self.mageArmor", "self.sacrifice", "self.imbue", "self.gather", "self.treasure",
            "self.hunterTracking", "items.camp", "items.bag", "items.censer", "items.separate", "items.stronger" }) do set(k, true) end
        set("items.stats", { [class] = { intellect = true, stamina = true } })
        stub.FireEvent("PLAYER_ENTERING_WORLD", false, true)
        stub.RunTimers()
        T.eq(#BL.Reminder.Collect(), 0, class)
        local resting = IsResting
        _G.IsResting = function() return true end
        T.eq(#BL.Reminder.Collect(), 0, class .. " resting")
        _G.IsResting = resting
        stub.FireEvent("PLAYER_REGEN_DISABLED"); stub.FireEvent("PLAYER_REGEN_ENABLED")
        stub.RunTimers()
        T.eq(#stub.errors, 0, class .. ": " .. tostring(stub.errors[1]))
    end
end)
