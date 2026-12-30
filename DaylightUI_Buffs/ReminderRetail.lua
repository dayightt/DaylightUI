-- Missing buffs on retail, the class reminders that aren't a plain buff on you
-- (ReminderSelf.lua runs it): the stance or form your specialization fights in,
-- a buff you keep on someone else, and the wrong demon out. Their rows are in
-- ReminderDataRetail.lua, each with a kind: "stance", "ally" or "demon".
--
-- Most show out of a fight only. In a fight: Moonkin Form (forms are always
-- readable), Beacons (the game lights their button when one is missing), and
-- an ally's buff while the client says that spell can be read.

local _, BL = ...
local DUI = DaylightUI
if not DUI.IS_RETAIL then return end

local Retail = {}
BL.ReminderRetail = Retail

local Data = BL.ReminderData

local function H() return BL.Reminder.H end

-- Your specialization's id, or nil.
local function mySpec()
    local h, S = H(), C_SpecializationInfo
    local index = S and h.call(S.GetSpecialization)
    return type(index) == "number" and h.call(S.GetSpecializationInfo, index) or nil
end

-- ---------------------------------------------------------------------
-- Stances and forms
-- ---------------------------------------------------------------------

-- Whether a stance or form is on; nil when you don't have it or can't tell.
local function formOn(id)
    local h = H()
    local n = h.call(GetNumShapeshiftForms)
    for i = 1, type(n) == "number" and n or 0 do
        local ok, _, active, _, spell = h.read(GetShapeshiftFormInfo, i)
        if ok and h.plain(spell) == id then
            if DUI.IsSecret(active) then return nil end
            return active == true or active == 1
        end
    end
    return nil
end

local function stance(state, buff)
    if (buff.fight == true) ~= state.fighting then return nil end
    local id = buff.forms[mySpec() or 0]
    if id and formOn(id) == false then return id, "[nocombat] " end
    return nil
end

-- ---------------------------------------------------------------------
-- A buff you keep on someone else
-- ---------------------------------------------------------------------

local without = {} -- [key][unit] = true: read, and yours wasn't on them
local holders = {} -- [key] = the guid of the one who last had it

-- Your own copy of a buff on a unit: true, false, or nil when the client won't say.
local function mineOn(unit, name)
    BL.Reminder.readAuras = true
    local ok, aura = H().read(C_UnitAuras.GetAuraDataBySpellName, unit, name, "HELPFUL|PLAYER")
    if not ok or DUI.IsSecret(aura) then return nil end
    return aura ~= nil
end

local function onAnyone(buff, name)
    local h = H()
    local off = without[buff.key]
    if not off then off = {}; without[buff.key] = off end
    local unknown = false
    for _, u in ipairs(h.tokens()) do
        if (buff.me or not h.isMe(u)) and h.call(UnitExists, u) == true and h.call(UnitIsConnected, u) ~= false then
            -- In a raid someone's auras change many times a second: only theirs are read again.
            if not (off[u] and h.unchanged(u)) then
                local has = mineOn(u, name)
                local guid = h.call(UnitGUID, u)
                off[u] = has == false or nil
                if has then
                    holders[buff.key] = guid
                    return true
                elseif has == nil then
                    unknown = true
                elseif guid and guid == holders[buff.key] and h.call(UnitIsVisible, u) == false then
                    -- Too far off for the client to know their buffs: it may well still be on.
                    off[u] = nil
                    unknown = true
                end
            end
        end
    end
    if unknown then return nil end
    return false
end

-- Whether it's up: true, false, or nil when the client won't say.
local function up(state, buff)
    local h = H()
    local id = buff.aura or buff.lines[1][1]
    if not state.fighting or not buff.glow then
        if not state.secret or h.ranksReadable({ buff.onMe or id }) then
            state.watch = true
            if buff.onMe then
                local aura = h.playerAura(buff.onMe)
                if aura == nil then return nil end
                return aura ~= false
            end
            local name = h.spellName(id)
            if not name then return nil end
            return onAnyone(buff, name)
        end
        if not buff.glow then return nil end
    end
    local O = C_SpellActivationOverlay
    local lit = O and h.call(O.IsSpellOverlayed, buff.lines[1][1])
    if lit == nil then return nil end
    return not lit
end

-- Nothing to press while it's on cooldown; the row looks again when it's ready.
local function ready(state, id)
    local h = H()
    local ok, cd = h.read(C_Spell.GetSpellCooldown, id)
    cd = ok and BL.PlainTable(cd) or nil
    if not cd or h.plain(cd.isActive) == false or h.plain(cd.isOnGCD) == true then return true end
    local from, long = h.plain(cd.startTime), h.plain(cd.duration)
    if type(from) == "number" and type(long) == "number" then
        local at = from + long
        if at <= state.now then return true end
        if not state.nextLook or at < state.nextLook then state.nextLook = at end
    end
    return false
end

-- Who a click goes on when your target isn't a friend: the one with the role
-- it's for. The second answer is whether anyone is in reach at all.
local function pickAlly(buff)
    local h = H()
    local anyone = false
    for _, u in ipairs(h.tokens()) do
        if not h.isMe(u) and h.unitOk(u) and h.inRange(u) then
            anyone = true
            if buff.role and UnitGroupRolesAssigned and h.plain(UnitGroupRolesAssigned(u)) == buff.role then
                return u, true
            end
        end
    end
    return nil, anyone
end

local INSTANCE = { party = true, raid = true, scenario = true }

local function ally(state, buff)
    local h = H()
    local grouped = IsInGroup() == true
    if state.fighting and not buff.fight then return nil end
    if not grouped and not buff.solo then return nil end
    if buff.instance and not INSTANCE[state.kind] then return nil end
    local unit, anyone
    if grouped then unit, anyone = pickAlly(buff) end
    if not buff.me and not anyone or buff.roleOnly and not unit then return nil end
    if up(state, buff) ~= false then return nil end
    local id = buff.lines[1][1]
    if buff.cooldown and not ready(state, id) then return nil end
    if not grouped then unit = "player" end
    -- No one picked: the cast waits for you to click someone.
    return id, "[nocombat,@target,help,nodead][nocombat" .. (unit and ",@" .. unit or "") .. "] "
end

-- ---------------------------------------------------------------------
-- The wrong demon out
-- ---------------------------------------------------------------------

local function demon(state)
    local h = H()
    if state.fighting or h.call(UnitExists, "pet") ~= true or h.call(UnitIsDead, "pet") == true then return nil end
    local want = BL.Reminder.Section("self").wantDemon
    if want == nil or want == "auto" then want = "felguard" end
    for _, d in ipairs(Data.DEMONS) do
        if d.key == want then
            if not h.known(d.summon) then return nil end
            local ok, _, family = h.read(UnitCreatureFamily, "pet")
            family = ok and h.plain(family) or nil
            if not family or d.families[family] then return nil end
            return d.summon, "[nocombat] "
        end
    end
    return nil
end

-- ---------------------------------------------------------------------

local KINDS = { stance = stance, ally = ally, demon = demon }

-- Your class's reminders of these kinds; in a fight they're only to be seen.
function Retail.Collect(state, out, mine)
    if state.pvp then return end
    local h, S = H(), BL.ReminderSelf
    local riding = h.call(IsMounted) == true
    for _, buff in ipairs(Data.CLASS_BUFFS[mine] or {}) do
        local look = KINDS[buff.kind]
        if look and S.ClassBuffOn(buff) and not (buff.unmounted and riding) and not S.StandsDown(buff)
            and (buff.kind ~= "ally" or h.known(buff.lines[1][1])) then
            local id, where = look(state, buff)
            if id then
                local e = S.SpellEntry(out, buff.key, id, buff.label)
                e.buff = buff
                if state.fighting then
                    e.macro, e.fight = nil, true
                else
                    local name = h.spellName(id)
                    e.macro = name and ("/cast " .. where .. name) or nil
                end
            end
        end
    end
end

-- The events your class's ticked reminders need.
function Retail.Watch(want, mine)
    local S = BL.ReminderSelf
    local forms, glow, pet = false, false, false
    for _, buff in ipairs(Data.CLASS_BUFFS[mine] or {}) do
        if buff.kind and S.ClassBuffOn(buff) then
            forms = forms or buff.kind == "stance"
            pet = pet or buff.kind == "demon"
            glow = glow or buff.glow == true
        end
    end
    want("UPDATE_SHAPESHIFT_FORM", forms)
    want("UPDATE_SHAPESHIFT_FORMS", forms)
    want("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", glow)
    want("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", glow)
    want("UNIT_PET", pet, "player")
end
