-- What an item's green "Equip:" sentences give. On Forever hit, crit, spell power,
-- healing and the like are written as sentences ("Equip: Improves your chance to get a
-- critical strike by 1.0%."), in percent where the game means percent. The tooltip
-- shortens them ("+1.0% Crit") and the inspect window's stats panel adds them up, both
-- from this one list. English only: the sentences are the game's spell text, with no
-- global string to build a pattern from.

local _, DUI = ...
local L = DUI.L

local IS = {}
DUI.ItemStats = IS

-- Each entry: the pattern for the words after "Equip:", its short form (%1, %2 =
-- captures), and what it adds: { key, capture } pairs. A key is the game's stat name
-- (ITEM_MOD_*) where it has one, else Daylight UI's own (IS.LABELS). A percent may
-- have a decimal: Forever writes some as "1.0%". Hit is one stat on Forever for
-- melee, ranged and spells, so spell hit adds to Hit.
IS.SENTENCES = {
    { "^Improves your chance to hit with spells by (%d+%.?%d*)%%%.$", "+%1%% Spell Hit", { "HIT_PCT", 1 } },
    { "^Improves your chance to get a critical strike with spells by (%d+%.?%d*)%%%.$", "+%1%% Spell Crit", { "SPELL_CRIT_PCT", 1 } },
    { "^Improves your chance to hit by (%d+%.?%d*)%%%.$", "+%1%% Hit", { "HIT_PCT", 1 } },
    { "^Improves your chance to get a critical strike by (%d+%.?%d*)%%%.$", "+%1%% Crit", { "CRIT_PCT", 1 } },
    { "^Increases your attack speed by (%d+%.?%d*)%%%.$", "+%1%% Attack Speed", { "HASTE_PCT", 1 } },
    { "^Increases damage and healing done by magical spells and effects by up to (%d+)%.$", "+%1 Spell Power", { "ITEM_MOD_SPELL_POWER_SHORT", 1 } },
    { "^Increases healing done by spells and effects by up to (%d+)%.$", "+%1 Healing", { "ITEM_MOD_SPELL_HEALING_DONE_SHORT", 1 } },
    { "^Increases healing done by up to (%d+) and damage done by up to (%d+) for all magical spells and effects%.$", "+%1 Healing\n+%2 Spell Damage",
        { "ITEM_MOD_SPELL_HEALING_DONE_SHORT", 1 }, { "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT", 2 } },
    { "^Increases damage done by (%a+) spells and effects by up to (%d+)%.$", "+%2 %1 Damage", { "SCHOOL_%1", 2 } },
    { "^Restores (%d+) mana per 5 sec%.$", "+%1 Mana per 5 sec", { "ITEM_MOD_MANA_REGENERATION_SHORT", 1 } },
    { "^Restores (%d+) health per 5 sec%.$", "+%1 Health per 5 sec", { "ITEM_MOD_HEALTH_REGEN_SHORT", 1 } },
    { "^Restores (%d+) health every 5 sec%.$", "+%1 Health per 5 sec", { "ITEM_MOD_HEALTH_REGEN_SHORT", 1 } },
    { "^Increases attack power by (%d+)%.$", "+%1 Attack Power", { "ITEM_MOD_ATTACK_POWER_SHORT", 1 } },
    { "^Increases ranged attack power by (%d+)%.$", "+%1 Ranged Attack Power", { "ITEM_MOD_RANGED_ATTACK_POWER_SHORT", 1 } },
    { "^%+(%d+) Attack Power%.$", "+%1 Attack Power", { "ITEM_MOD_ATTACK_POWER_SHORT", 1 } },
    { "^%+(%d+) ranged Attack Power%.$", "+%1 Ranged Attack Power", { "ITEM_MOD_RANGED_ATTACK_POWER_SHORT", 1 } },
    { "^Increased Defense %+(%d+)%.$", "+%1 Defense", { "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT", 1 } },
    { "^Increases your chance to dodge an attack by (%d+%.?%d*)%%%.$", "+%1%% Dodge", { "DODGE_PCT", 1 } },
    { "^Increases your chance to parry an attack by (%d+%.?%d*)%%%.$", "+%1%% Parry", { "PARRY_PCT", 1 } },
    { "^Increases your chance to block attacks with a shield by (%d+%.?%d*)%%%.$", "+%1%% Block", { "BLOCK_PCT", 1 } },
    { "^Increases the block value of your shield by (%d+)%.$", "+%1 Block Value", { "ITEM_MOD_BLOCK_VALUE_SHORT", 1 } },
    { "^Decreases the magical resistances of your spell targets by (%d+)%.$", "+%1 Spell Penetration", { "ITEM_MOD_SPELL_PENETRATION_SHORT", 1 } },
    { "^Increased ([%a%- ]+) %+(%d+)%.$", "+%2 %1 Skill", { "SKILL_%1", 2 } },
}

-- Keys counted in percent.
IS.PERCENT = { HIT_PCT = true, CRIT_PCT = true, SPELL_CRIT_PCT = true, HASTE_PCT = true, DODGE_PCT = true,
    PARRY_PCT = true, BLOCK_PCT = true }

-- An item with the percent sentence may also carry a number of its own for the same
-- bonus in the game's stat list: that number is left out, so nothing counts twice.
IS.COVERS = {
    HIT_PCT = { "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_HIT_MELEE_RATING_SHORT", "ITEM_MOD_HIT_RANGED_RATING_SHORT",
        "ITEM_MOD_HIT_SPELL_RATING_SHORT" },
    CRIT_PCT = { "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_CRIT_MELEE_RATING_SHORT", "ITEM_MOD_CRIT_RANGED_RATING_SHORT" },
    SPELL_CRIT_PCT = { "ITEM_MOD_CRIT_SPELL_RATING_SHORT" },
    HASTE_PCT = { "ITEM_MOD_HASTE_RATING_SHORT" },
    DODGE_PCT = { "ITEM_MOD_DODGE_RATING_SHORT" },
    PARRY_PCT = { "ITEM_MOD_PARRY_RATING_SHORT" },
    BLOCK_PCT = { "ITEM_MOD_BLOCK_RATING_SHORT" },
}

DUI.WithLanguage(function()
    IS.LABELS = { HIT_PCT = L["Hit"], CRIT_PCT = L["Crit"], SPELL_CRIT_PCT = L["Spell crit"],
        HASTE_PCT = L["Attack speed"], DODGE_PCT = L["Dodge"], PARRY_PCT = L["Parry"], BLOCK_PCT = L["Block"] }
end)

-- A key's words for Daylight UI's own keys, nil for the game's (their word is _G[key]).
function IS.Label(key)
    if IS.LABELS[key] then return IS.LABELS[key] end
    local school = key:match("^SCHOOL_(.+)$")
    if school then return string.format(L["%s damage"], school) end
    local skill = key:match("^SKILL_(.+)$")
    if skill then return string.format(L["%s skill"], skill) end
end

local function prefix()
    return type(ITEM_SPELL_TRIGGER_ONEQUIP) == "string" and ITEM_SPELL_TRIGGER_ONEQUIP or "Equip:"
end

-- The entry an effect's own words match (after "Equip:", or a set bonus's), or nil.
function IS.Match(rest)
    if type(rest) ~= "string" or DUI.IsSecret(rest) then return nil end
    for _, s in ipairs(IS.SENTENCES) do
        if rest:find(s[1]) then return s end
    end
end

-- The short form of an effect's words ("+1.0% Crit"), or nil.
function IS.Short(rest)
    local s = IS.Match(rest)
    if s then return (rest:gsub(s[1], s[2])) end
end

-- The words after "Equip:" on a tooltip line, or nil for any other line.
function IS.EquipWords(text)
    if type(text) ~= "string" or DUI.IsSecret(text) then return nil end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local p = prefix()
    if text:sub(1, #p) ~= p then return nil end
    return (text:sub(#p + 1):gsub("^%s+", ""))
end

-- What one effect adds: { [key] = n }, added into `into` when given.
function IS.Read(rest, into)
    into = into or {}
    local s = IS.Match(rest)
    if not s then return into end
    local caps = { rest:match(s[1]) }
    for i = 3, #s do
        local key, cap = s[i][1], s[i][2]
        key = key:gsub("%%(%d)", function(n) return caps[tonumber(n)] or "" end)
        local n = tonumber(caps[cap])
        if n then into[key] = (into[key] or 0) + n end
    end
    return into
end
