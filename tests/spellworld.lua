-- Retail's spellbook for the fake game (stub.Load({ game = "retail" })): a level 80
-- Frost Death Knight's book as the client answered it, cut short. Use
-- SW.world(spec) as stub.Load's `before`; it plays the game's window too
-- (bookworld.lua: BW.Open(3)).
--
-- What retail does that Forever doesn't:
--   The lines are General, the class, the spec in use, then every other spec
--   (offSpecID), whose spells are flagged isOffSpec. A line can come after the
--   last spec that the game's book never shows.
--   A group that pops out (Hero's Path) is one item; the spells in it sit in slots
--   past the line's own count, so between two lines there are slots no line owns.
--   A spell that turns into another one has the base spell in actionID and the
--   one it is now in spellID.
--   There are no spell ranks, but two spells of one line can share a name, one of
--   them called "Rank 2" (Dark Transformation).
--   subName is empty until the client has loaded the spell; SPELL_TEXT_UPDATE says so.
-- Guess: that the assistant's own spell isn't an item in the book.
--
-- spec: spec = 1..3 (Blood, Frost, Unholy; 2), level, loose = true lists a group's
--   spells inside the line too, unloaded = { [spellID] = true }, assist = false.
-- SW.book is the book; SW.SetSpec(n) changes the spec as the client does.
local stub = require("stub")
local BW = require("bookworld")
local TW = require("talentworld")
local RW = require("retailworld")

local SW = {}

SW.PATH, SW.ASSIST = 96, 1229376

local GENERAL = {
    { name = "Aerial Halt", sub = "Skyriding", spellID = 403092, icon = 5003205 },
    { name = "Ancestral Call", sub = "Racial", spellID = 274738, icon = 2021574 },
    { name = "Auto Attack", spellID = 6603, icon = 5357845 },
    { name = "Hero's Path: Warlords of Draenor", flyout = SW.PATH, icon = 519384 },
    { name = "Savage Blood", sub = "Racial Passive", spellID = 273220, icon = 3, passive = true },
}
-- known = false: a dungeon not finished yet.
SW.GROUPS = { [SW.PATH] = { name = "Hero's Path: Warlords of Draenor", known = true, spells = {
    { spellID = 159897, name = "Path of the Vigilant", icon = 1002596 },
    { spellID = 159895, name = "Path of the Bloodmaul", icon = 1002597 },
    { spellID = 159901, name = "Path of the Verdant", icon = 1002598, known = false },
} } }
local CLASS = {
    { name = "Anti-Magic Shell", spellID = 48707, icon = 136120 },
    { name = "Death Grip", spellID = 49576, icon = 237532 },
    { name = "Raise Ally", spellID = 61999, icon = 136143, future = true, level = 99 },
}
local SPECS = {
    { id = 250, name = "Blood", icon = 135770, items = {
        { name = "Blood Boil", spellID = 50842, icon = 237513 },
        { name = "Heart Strike", spellID = 206930, icon = 135675 },
        { name = "Riposte", spellID = 161797, icon = 135340, passive = true },
    } },
    { id = 251, name = "Frost", icon = 135773, items = {
        { name = "Frost Strike", spellID = 49143, icon = 237520 },
        { name = "Frostbane", spellID = 1228433, base = 49020, icon = 7439190 },
        { name = "Mastery: Frozen Heart", spellID = 77514, icon = 135833, passive = true },
    } },
    { id = 252, name = "Unholy", icon = 135775, items = {
        { name = "Army of the Dead", spellID = 42650, icon = 237511, level = 99 },
        { name = "Dark Transformation", spellID = 1233448, icon = 342913 },
        { name = "Dark Transformation", sub = "Rank 2", spellID = 325554, icon = 342913, passive = true },
    } },
}

SW.SPECS = SPECS

local function lines()
    local general = { name = "General", icon = 136830, items = {} }
    for _, it in ipairs(GENERAL) do general.items[#general.items + 1] = it end
    if SW.spec.loose then
        for _, x in ipairs(SW.GROUPS[SW.PATH].spells) do
            if x.known ~= false then
                general.items[#general.items + 1] = { name = x.name, spellID = x.spellID, icon = x.icon, loose = true }
            end
        end
    end
    general.hidden = SW.GROUPS[SW.PATH].spells
    local out = { general, { name = "Death Knight", icon = 135771, items = CLASS, hidden = {} } }
    local function add(i, off)
        local s = SPECS[i]
        out[#out + 1] = { name = s.name, icon = s.icon, items = s.items, specID = s.id, offSpecID = off and s.id or nil, hidden = {} }
    end
    add(RW.spec)
    for i = 1, #SPECS do if i ~= RW.spec then add(i, true) end end
    out[#out + 1] = { name = "Initial", icon = 1, items = { { name = "Nothing", spellID = 9, icon = 1 } }, hidden = {} }
    out[#out + 1] = { name = "Past the specs", icon = 1, items = { { name = "Never Shown", spellID = 10, icon = 1 } }, hidden = {} }
    return out
end

local function item(slot)
    local n = 0
    for _, line in ipairs(SW.book) do
        if slot <= n + #line.items then return line.items[slot - n], line end
        n = n + #line.items
        if slot <= n + #line.hidden then return line.hidden[slot - n], line end
        n = n + #line.hidden
    end
end

local function spell(id)
    for _, line in ipairs(SW.book) do
        for _, it in ipairs(line.items) do if it.spellID == id or it.base == id then return it end end
    end
    for _, g in pairs(SW.GROUPS) do for _, it in ipairs(g.spells) do if it.spellID == id then return it end end end
end

local function text(it) return SW.unloaded[it.spellID] and "" or it.sub or "" end

local function install()
    local SB = _G.C_SpellBook
    SB.GetNumSpellBookSkillLines = function() return #SW.book end
    SB.GetSpellBookSkillLineInfo = function(i)
        local n = 0
        for k = 1, i - 1 do n = n + #SW.book[k].items + #SW.book[k].hidden end
        local line = SW.book[i]
        return { name = line.name, iconID = line.icon, itemIndexOffset = n, numSpellBookItems = #line.items,
            shouldHide = false, isGuild = false, specID = line.specID, offSpecID = line.offSpecID }
    end
    SB.GetSpellBookItemInfo = function(slot, bank)
        if bank ~= BW.PLAYER then return nil end
        local it, line = item(slot)
        if not it then return nil end
        return { actionID = it.flyout or it.base or it.spellID, spellID = it.spellID,
            itemType = it.flyout and 4 or it.future and 2 or 1, name = it.name, subName = it.flyout and "" or text(it),
            iconID = it.icon, isPassive = it.passive or false, isOffSpec = line.offSpecID ~= nil }
    end
    SB.GetSpellBookItemLevelLearned = function(slot) local it = item(slot); return it and it.level or 0 end
    SB.IsSpellBookItemLowRank = function(slot) local it = item(slot); return it and it.low or false end
    SB.IsSpellBookItemLooseFlyoutMember = function(slot) local it = item(slot); return it and it.loose or false end
    SB.GetSpellBookItemAutoCast = function() return false, false end
    SB.GetSpellBookItemLink = function(slot) local it = item(slot); return it and it.spellID and ("|Hspell:" .. it.spellID .. "|h[" .. it.name .. "]|h") end
    SB.HasPetSpells = function() return nil end
    SB.IsSpellInSpellBook = function(id) return spell(id) ~= nil end
    _G.GetNumSpecializations = function() return #SPECS end
    _G.GetFlyoutInfo = function(id)
        local g = SW.GROUPS[id]
        if g then return g.name, "", #g.spells, g.known end
    end
    _G.GetFlyoutSlotInfo = function(id, i)
        local x = SW.GROUPS[id] and SW.GROUPS[id].spells[i]
        if x then return x.spellID, x.spellID, x.known ~= false, x.name, x.specID or 0 end
    end
    C_Spell.GetSpellSubtext = function(id) local it = spell(id); return it and text(it) end
    C_Spell.IsSpellDataCached = function(id) return not SW.unloaded[id] end
    C_Spell.RequestLoadSpellData = function(id) SW.asked[id] = (SW.asked[id] or 0) + 1 end
    C_Spell.GetSpellTexture = function(id) local it = spell(id); return it and it.icon or 1 end
    C_Spell.GetSpellInfo = function(id)
        if id == SW.ASSIST then return { name = "Single-Button Assistant", iconID = 7, spellID = id } end
        local it = spell(id)
        return it and { name = it.name, iconID = it.icon, originalIconID = it.icon, spellID = id }
    end
    C_Spell.GetSpellName = function(id) local s = C_Spell.GetSpellInfo(id); return s and s.name end
    C_Spell.GetSpellDescription = function(id) return id == SW.ASSIST and "Casts the next spell of your rotation." or "" end
    C_Spell.GetSpellCooldownDuration = function(id) return { id = id } end
    C_Spell.IsSpellPassive = function(id) local it = spell(id); return it ~= nil and it.passive == true end
    C_ActionBar.FindFlyoutActionButtons = function(id)
        local out = {}
        for slot, s in pairs(stub.slots or {}) do if s.flyout == id then out[#out + 1] = slot end end
        return out
    end
    C_ActionBar.HasAssistedCombatActionButtons = function() return SW.assistOnBar == true end
    _G.C_AssistedCombat = {
        GetActionSpell = function() if SW.spec.assist ~= false then return SW.ASSIST end end,
        GetRotationSpells = function() return { 49143, 1228433 } end,
    }
    _G.C_LevelLink = { IsSpellLocked = function(id) return SW.locked[id] == true end }
    _G.HasAttachedGlyph = function(id) return SW.glyphs[id] == true end
    _G.HasPendingGlyphCast = function() return SW.glyphPending == true end
    _G.InClickBindingMode = function() return SW.clickBinding == true end
    _G.IsCharacterNewlyBoosted = function() return false end
    _G.ASSISTED_COMBAT_ROTATION = "Single-Button Assistant"
    _G.ASSISTED_COMBAT_ROTATION_SPELL_INCLUDED = "Used by Single-Button Assistant"
    _G.ASSISTED_COMBAT_HIGHLIGHT_SPELL_INCLUDED = "Used by Assisted Highlight"
    _G.ASSISTED_COMBAT_SPELL_INCLUDED = "Used by both"
end

function SW.world(spec)
    spec = spec or {}
    return function()
        SW.spec, SW.unloaded, SW.asked, SW.locked, SW.glyphs = spec, spec.unloaded or {}, {}, {}, {}
        SW.assistOnBar, SW.glyphPending, SW.clickBinding = nil, nil, nil
        TW.world({ level = spec.level })()
        RW.spec = spec.spec or 2
        SW.book = lines()
        install()
        stub.onReset[#stub.onReset + 1] = function()
            for _, n in ipairs({ "GetNumSpecializations", "C_AssistedCombat", "C_LevelLink", "HasAttachedGlyph",
                "HasPendingGlyphCast", "InClickBindingMode", "IsCharacterNewlyBoosted",
                "ASSISTED_COMBAT_ROTATION", "ASSISTED_COMBAT_ROTATION_SPELL_INCLUDED",
                "ASSISTED_COMBAT_HIGHLIGHT_SPELL_INCLUDED", "ASSISTED_COMBAT_SPELL_INCLUDED" }) do _G[n] = nil end
        end
        if spec.before then spec.before() end
    end
end

-- The other specs' spells become yours and yours theirs, then the client says so.
function SW.SetSpec(n)
    RW.spec = n
    SW.book = lines()
    RW.SetSpec(n)
end

-- The client has the spell's text now.
function SW.Loaded(id)
    SW.unloaded[id] = nil
    stub.FireEvent("SPELL_TEXT_UPDATE", id)
end

return SW
