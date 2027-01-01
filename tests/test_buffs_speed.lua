local stub = require("stub")
local World = require("reminderworld")
local Retail = require("retailworld")

-- Work the buffs did that never changed what a player saw: Missing Buffs looking
-- again at every aura change of a raid whose auras it can't read, and new icons
-- styled twice.

local entry = World.Entry
local FORT = { name = "Power Word: Fortitude", spellId = 1243 }

local function raid(class)
    local units = { player = { name = "Me", class = class } }
    units.raid1 = units.player
    for i = 2, 40 do units["raid" .. i] = { name = "M" .. i, class = "WARRIOR" } end
    return units
end

-- A raid of 40 where raid12 and raid13 lack Fortitude.
local function login(class, known)
    local BL = World.Login(raid(class), { known = known, where = "raid", difficulty = 9, mine = false })
    stub.SetGroup(true, true)
    for i = 1, 40 do stub.SetAuras("raid" .. i, "HELPFUL", { FORT }) end
    stub.SetAuras("raid12", "HELPFUL", {})
    stub.SetAuras("raid13", "HELPFUL", {})
    BL.Reminder.Refresh()
    stub.RunTimers()
    World.Settle()
    return BL
end

-- Retail: a priest and a warrior in a dungeon, the warrior without Fortitude.
local function retailLogin()
    stub.Load({ game = "retail", buffs = true, before = function()
        _G.GameTooltip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
        CreateFrame("Frame", "BuffFrame", UIParent)
        CreateFrame("Frame", "DebuffFrame", UIParent)
        Retail.Player({ class = "PRIEST", spec = 2 })
        stub.units.player.level = 90
        stub.units.party1 = { name = "War", class = "WARRIOR", isPlayer = true }
        stub.spells[21562] = { name = "Power Word: Fortitude" }
        stub.BagReads()
    end })
    for id in pairs(stub.knownSpells) do stub.knownSpells[id] = nil end
    stub.knownSpells[21562] = true
    stub.neverSecretAuras = {}
    stub.SetInstance("party")
    stub.difficulty = 1
    stub.SetGroup(true, false)
    stub.buffs.Reminder.Refresh()
    stub.RunTimers()
    return stub.buffs
end

-- Counts the looks and keeps the last one's list.
local function looks(BL)
    local R, n = BL.Reminder, { count = 0 }
    local real = R.Collect
    R.Collect = function(...)
        n.count = n.count + 1
        n.list = real(...)
        return n.list
    end
    return n
end

local function watched(BL, unit)
    for _, f in ipairs(BL.Reminder.watchers) do
        if f.a == unit or f.b == unit then return true end
    end
    return false
end

local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end

T.test("buffs speed: in a fight where raid buffs read secret, nobody's auras start a look; after it the row is right", function()
    local BL = login("PRIEST", { 1243 })
    T.truthy(watched(BL, "raid12"), "watched out of a fight")
    stub.EnterCombat()
    stub.RunTimers()
    T.falsy(watched(BL, "raid12"), "not while they can't be read")
    local n = looks(BL)
    for i = 1, 20 do
        stub.FireEvent("UNIT_AURA", "raid" .. (i + 1))
        stub.FireEvent("UNIT_AURA", "player")
        stub.RunTimers()
    end
    T.eq(n.count, 0, "no looks")
    -- raid12 got it during the fight.
    stub.SetAuras("raid12", "HELPFUL", { FORT })
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(entry(n.list, "fortitude").have, 39, "read afresh once the fight ends")
    T.truthy(watched(BL, "raid13"), "and watched again")
    stub.SetAuras("raid13", "HELPFUL", { FORT })
    stub.FireEvent("UNIT_AURA", "raid13")
    stub.RunTimers()
    T.isnil(entry(n.list, "fortitude"), "everyone has it")
    clean()
end)

T.test("buffs speed: a class that gives nothing never looks again for its own auras in a fight", function()
    local BL = login("ROGUE", {})
    stub.EnterCombat()
    stub.RunTimers()
    local n = looks(BL)
    for _ = 1, 20 do
        stub.FireEvent("UNIT_AURA", "player")
        stub.RunTimers()
    end
    T.eq(n.count, 0)
    stub.FireEvent("GROUP_ROSTER_UPDATE")
    stub.RunTimers()
    T.truthy(n.count > 0, "everything else still looks")
    stub.LeaveCombat()
    clean()
end)

T.test("buffs speed: a raid buff the game lets be read in a fight is still followed there, several changes at once", function()
    local BL = login("PRIEST", { 1243 })
    for _, id in ipairs(BL.ReminderData.byKey.fortitude.ids) do stub.neverSecretAuras[id] = true end
    stub.EnterCombat()
    stub.RunTimers()
    T.truthy(watched(BL, "raid12"))
    local n = looks(BL)
    stub.SetAuras("raid12", "HELPFUL", { FORT })
    stub.SetAuras("raid20", "HELPFUL", {})
    stub.SetAuras("raid21", "HELPFUL", {})
    for _, u in ipairs({ "raid12", "raid20", "raid21", "player" }) do stub.FireEvent("UNIT_AURA", u) end
    stub.RunTimers()
    T.eq(n.count, 1, "one look for them all")
    T.eq(entry(n.list, "fortitude").have, 37, "13, 20 and 21 lack it")
    stub.LeaveCombat()
    clean()
end)

T.test("buffs speed: an aura change doesn't list the whole raid again; someone joining does", function()
    local BL = login("PRIEST", { 1243 })
    stub.units.raid40 = nil
    stub.FireEvent("GROUP_ROSTER_UPDATE")
    stub.RunTimers()
    T.falsy(watched(BL, "raid40"))
    local exists, asked = _G.UnitExists, 0
    _G.UnitExists = function(u, ...)
        if type(u) == "string" and u:find("^raid") then asked = asked + 1 end
        return exists(u, ...)
    end
    stub.FireEvent("UNIT_AURA", "raid12")
    stub.RunTimers()
    _G.UnitExists = exists
    T.truthy(asked > 0 and asked <= 45, "each spot asked once, by the look alone (" .. asked .. ")")
    stub.units.raid40 = { name = "Late", class = "MAGE", isPlayer = true }
    stub.FireEvent("GROUP_ROSTER_UPDATE")
    stub.RunTimers()
    T.truthy(watched(BL, "raid40"), "the newcomer is watched")
    clean()
end)

T.test("buffs speed (retail): a priest's group starts no looks in a fight, and is followed after it", function()
    local BL = retailLogin()
    T.truthy(watched(BL, "party1"), "watched out of a fight")
    stub.EnterCombat()
    stub.RunTimers()
    T.falsy(watched(BL, "party1"))
    local n = looks(BL)
    for _ = 1, 10 do
        stub.FireEvent("UNIT_AURA", "party1")
        stub.FireEvent("UNIT_AURA", "player")
        stub.RunTimers()
    end
    T.eq(n.count, 0, "no looks")
    stub.LeaveCombat()
    stub.RunTimers()
    T.truthy(entry(n.list, "fortitude"), "still missing after the fight")
    T.truthy(watched(BL, "party1"))
    clean()
end)

T.test("buffs speed: a buff icon is styled once as it's made, and icons already there still restyle", function()
    local BL = World.Login({ player = { name = "Me", class = "PRIEST" } }, {})
    local bar = BL.Bar
    local styled, real = {}, bar.StyleButton
    bar.StyleButton = function(self, btn, key)
        styled[btn] = (styled[btn] or 0) + 1
        return real(self, btn, key)
    end
    local old = {}
    for _, btn in ipairs(bar.buttons.priest) do old[btn] = true end
    -- The category's group made anew, as at login.
    DaylightUIBuffs.__groups.priest, bar.groups.priest = nil, nil
    bar:ApplyGroups()
    local new, was = 0, 0
    for _, btn in ipairs(bar.buttons.priest) do
        T.eq(styled[btn], 1, "once")
        if old[btn] then was = was + 1 else new = new + 1 end
    end
    T.truthy(new > 0 and was > 0, "new ones and old ones")
    -- A later change reaches them all, the new ones too.
    wipe(styled)
    bar:Restyle()
    for _, btn in ipairs(bar.buttons.priest) do T.eq(styled[btn], 1) end
    bar.StyleButton = real
    clean()
end)
