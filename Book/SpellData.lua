-- Spellbook data, read from C_SpellBook the same way the game's Camelot
-- spellbook does (Blizzard_SpellBookCategory.lua). One section per visible
-- skill line, then Pet if the pet has a spellbook. No spell lists of its own.
--
-- Lower ranks (IsSpellBookItemLowRank) are nested under the top rank with the
-- same name in the same section. The book also holds flyouts (warrior stances,
-- Portal, Summon Demon, the paladin's Blessings and Auras), each spell of one
-- also listed on its own. Which of the two shows follows the game's book
-- (SpellBookFrameMixin:ShouldDisplaySpellBookItem): with the controller UI, or
-- with its "Use flyouts" menu choice, the flyout is one entry and its spells
-- aren't listed on their own but in its tray (Groups.lua, as retail's groups:
-- members); otherwise the spells are, one by one. Only the book window groups
-- them (SD.Read's opts.flyouts): the cast bar's spell colors and the range
-- check's spell list read every spell one by one.

local _, DUI = ...
DUI.Book = DUI.Book or {}   -- the book window's own namespace
local ns = DUI.Book
local L = DUI.L

local SD = {}
ns.SpellData = SD

-- Game enums, with their known values as fallback.
local function enum(kind, key, fallback)
    local e = Enum and Enum[kind]
    return (e and e[key]) or fallback
end
function SD.PLAYER() return enum("SpellBookSpellBank", "Player", 0) end
function SD.PET() return enum("SpellBookSpellBank", "Pet", 1) end
local function TYPE(key, n) return enum("SpellBookItemType", key, n) end
SD.Type = TYPE

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    return fn(...)
end

-- The game returns "" for no rank; normalize to nil.
local function rankText(s)
    return (type(s) == "string" and s ~= "") and s or nil
end

-- autocast: the pet spell can autocast; autoOn: it's set to (the game's second answer).
local function entry(slot, bank, info)
    local can, on
    if bank == SD.PET() and type(C_SpellBook.GetSpellBookItemAutoCast) == "function" then
        can, on = C_SpellBook.GetSpellBookItemAutoCast(slot, bank)
    end
    return { slot = slot, bank = bank, spellID = info.spellID, name = info.name or "",
        rank = rankText(info.subName),
        icon = info.iconID, passive = info.isPassive == true,
        future = info.itemType == TYPE("FutureSpell", 2), pet = bank == SD.PET(), lows = {},
        autocast = can == true or nil, autoOn = (can == true and on == true) or nil }
end
SD.Entry = entry

-- Sort key from the trailing number of the rank text ("Rank 2" in any
-- language), falling back to the book slot since the book lists ranks low to high.
function SD.RankOf(e)
    local n = e.rank and tonumber(string.match(e.rank, "(%d+)%D*$"))
    if n then return n * 1000 + (e.slot or 0) end
    return e.slot or 0
end

-- The game's book lists a flyout's spells one by one rather than the flyout.
function SD.HidingFlyouts()
    if type(InputUtil) == "table" and type(InputUtil.IsGamepadUIEnabled) == "function" and InputUtil.IsGamepadUIEnabled() then
        return false
    end
    if type(GetCVarBool) ~= "function" then return true end
    local v = GetCVarBool("spellBookHideFlyouts")
    if v == nil then return true end
    return v == true
end

-- A flyout's known spells, in its order, for its tray: the book's own loose
-- entry of each (its slot, top rank) when there is one, else made from the
-- flyout's slot (`loose` is those entries by name and by spell).
function SD.FlyoutMembers(flyout, loose)
    local out, id = {}, flyout.flyout
    if type(id) ~= "number" or type(GetFlyoutInfo) ~= "function" or type(GetFlyoutSlotInfo) ~= "function" then return out end
    local _, _, n = GetFlyoutInfo(id)
    local seen = {}
    for i = 1, tonumber(n) or 0 do
        local base, now, known, name = GetFlyoutSlotInfo(id, i)
        local spell = type(now) == "number" and now > 0 and now or base
        local e = loose and (loose[spell] or loose[base] or loose[name])
        if not e and known and type(name) == "string" and name ~= "" then
            local icon = C_Spell and type(C_Spell.GetSpellTexture) == "function" and C_Spell.GetSpellTexture(spell) or nil
            e = { spellID = spell, name = name, icon = icon, passive = false, lows = {} }
        end
        if e and not seen[e.name] then
            seen[e.name] = true
            e.inFlyout, e.groupName = id, flyout.name
            out[#out + 1] = e
        end
    end
    return out
end

-- Read a range of book slots into section.spells. Lower ranks nest under
-- their top rank; one with no top rank in the section gets its own row.
local function readRange(section, bank, first, count, showLow, data, group)
    local tops, lows, flyouts, loose = {}, {}, {}, {}
    local hiding = not group or SD.HidingFlyouts()
    for slot = first, first + count - 1 do
        local info = C_SpellBook.GetSpellBookItemInfo(slot, bank)
        if type(info) == "table" then
            local flyout = info.itemType == TYPE("Flyout", 4)
            if flyout and not hiding then
                -- One entry: no spell of its own, put on a bar from its book slot.
                local e = entry(slot, bank, info)
                e.spellID, e.rank, e.passive, e.flyout = nil, nil, false, info.actionID
                flyouts[#flyouts + 1] = e
                tops[#tops + 1] = e
            elseif not flyout and not hiding and call(C_SpellBook.IsSpellBookItemLooseFlyoutMember, slot, bank) then
                -- In its flyout's tray, not a row of its own: the highest rank.
                local e = entry(slot, bank, info)
                local have = loose[e.name]
                if not have or SD.RankOf(e) >= SD.RankOf(have) then
                    loose[e.name] = e
                    if e.spellID then loose[e.spellID] = e end
                end
            elseif not flyout then
                local e = entry(slot, bank, info)
                if e.passive then data.anyPassive = true end
                if call(C_SpellBook.IsSpellBookItemLowRank, slot, bank) then
                    e.low = true
                    lows[#lows + 1] = e
                else
                    tops[#tops + 1] = e
                end
            end
        end
    end
    -- IsSpellBookItemLowRank misses some (seen in game: Blessing of Might
    -- rank 1 next to rank 2 wasn't flagged). So when a name appears twice in
    -- a section, keep only the highest rank on top.
    local byName, kept = {}, {}
    for _, e in ipairs(tops) do
        local have = byName[e.name]
        if have then
            local top, low = have, e
            if SD.RankOf(e) >= SD.RankOf(have) then top, low = e, have end
            low.low = true
            lows[#lows + 1] = low
            byName[e.name] = top
            kept[top], kept[low] = true, nil
        else
            byName[e.name] = e
            kept[e] = true
        end
    end
    local still = {}
    for _, e in ipairs(tops) do if kept[e] then still[#still + 1] = e end end
    tops = still
    for _, e in ipairs(lows) do
        data.anyLow = true
        if showLow then
            local top = byName[e.name]
            if top then top.lows[#top.lows + 1] = e else tops[#tops + 1] = e end
        end
    end
    -- Sort lower ranks highest first, by rank rather than trusting the book's order.
    for _, e in ipairs(tops) do
        if #e.lows > 1 then
            local order = {}
            for i, l in ipairs(e.lows) do order[l] = i end
            table.sort(e.lows, function(a, b)
                local ra, rb = SD.RankOf(a), SD.RankOf(b)
                if ra ~= rb then return ra > rb end
                return order[a] > order[b]
            end)
        end
    end
    for _, e in ipairs(flyouts) do e.members = SD.FlyoutMembers(e, loose) end
    section.spells = tops
end

-- { sections = { { name, icon, pet?, spells = { { slot, bank, spellID,
-- name, rank, icon, passive, future, pet, low, lows, autocast, autoOn } } } }, anyLow, anyPassive }
-- opts.flyouts: group a flyout's spells into one entry when the game's book does
-- (the book window); without it every spell is its own entry.
function SD.Read(showLow, opts)
    if DUI.IS_RETAIL then return ns.RetailSpells.Read() end
    local group = type(opts) == "table" and opts.flyouts == true
    local data = { sections = {}, anyLow = false, anyPassive = false }
    if type(C_SpellBook) ~= "table" or type(C_SpellBook.GetNumSpellBookSkillLines) ~= "function" then return data end
    local bank = SD.PLAYER()
    for i = 1, C_SpellBook.GetNumSpellBookSkillLines() or 0 do
        local line = C_SpellBook.GetSpellBookSkillLineInfo(i)
        if type(line) == "table" and not line.shouldHide then
            local section = { name = line.name or "", icon = line.iconID }
            readRange(section, bank, (line.itemIndexOffset or 0) + 1, line.numSpellBookItems or 0, showLow, data, group)
            if #section.spells > 0 then data.sections[#data.sections + 1] = section end
        end
    end
    local numPet = call(C_SpellBook.HasPetSpells)
    if type(numPet) == "number" and numPet > 0 and call(PetHasSpellbook) then
        local section = { name = PET or L["Pet"], pet = true }
        readRange(section, SD.PET(), 1, numPet, showLow, data, group)
        if #section.spells > 0 then data.sections[#data.sections + 1] = section end
    end
    return data
end
