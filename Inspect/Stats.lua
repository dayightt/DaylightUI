-- Adds up what a player's gear gives: every stat the game reports for each worn item,
-- their permanent enchants, and which item sets they wear. Only gear counts: the game
-- tells an addon nothing about someone else's talents or buffs. On top, what their
-- strength, agility, stamina and intellect from that gear turn into for their class
-- (Stats.Convert). No frames.

local _, DUI = ...
DUI.Inspect = DUI.Inspect or {}
local ns = DUI.Inspect
local L = DUI.L

local Stats = {}
ns.Stats = Stats

local secret = DUI.IsSecret

-- Stat keys are the game's own global string names (C_Item.GetItemStats), so a label
-- is the game's word in the client's language, and Daylight UI's own for what the
-- Equip sentences give in percent (DUI.ItemStats). Keys not listed here still show,
-- under Other.
DUI.WithLanguage(function()
    Stats.GROUPS = {
        { id = "attack", label = L["Attack"], keys = { "HIT_PCT", "CRIT_PCT", "HASTE_PCT", "ITEM_MOD_ATTACK_POWER_SHORT", "ITEM_MOD_RANGED_ATTACK_POWER_SHORT",
            "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_HIT_MELEE_RATING_SHORT", "ITEM_MOD_HIT_RANGED_RATING_SHORT",
            "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_CRIT_MELEE_RATING_SHORT", "ITEM_MOD_CRIT_RANGED_RATING_SHORT",
            "ITEM_MOD_HASTE_RATING_SHORT", "ITEM_MOD_EXPERTISE_RATING_SHORT", "ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT" } },
        { id = "spell", label = L["Spell@@stats"], keys = { "SPELL_CRIT_PCT", "ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT",
            "ITEM_MOD_SPELL_HEALING_DONE_SHORT", "ITEM_MOD_HIT_SPELL_RATING_SHORT", "ITEM_MOD_CRIT_SPELL_RATING_SHORT",
            "ITEM_MOD_MANA_REGENERATION_SHORT", "ITEM_MOD_SPELL_PENETRATION_SHORT" } },
        { id = "attributes", label = L["Attributes"], keys = { "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT",
            "ITEM_MOD_STAMINA_SHORT", "ITEM_MOD_INTELLECT_SHORT", "ITEM_MOD_SPIRIT_SHORT", "HEALTH", "MANA" } },
        { id = "defense", label = L["Defense"], keys = { "RESISTANCE0_NAME", "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT",
            "DODGE_PCT", "PARRY_PCT", "BLOCK_PCT",
            "ITEM_MOD_DODGE_RATING_SHORT", "ITEM_MOD_PARRY_RATING_SHORT", "ITEM_MOD_BLOCK_RATING_SHORT",
            "ITEM_MOD_BLOCK_VALUE_SHORT", "RESISTANCE6_NAME", "RESISTANCE2_NAME", "RESISTANCE3_NAME", "RESISTANCE4_NAME",
            "RESISTANCE5_NAME", "RESISTANCE1_NAME" } },
        { id = "other", label = L["Other"], keys = {} },
    }
    -- Retail's gear carries a main stat, stamina and ratings, as its own sheet groups them.
    if DUI.IS_RETAIL then
        Stats.GROUPS = {
            { id = "attributes", label = L["Attributes"], keys = { "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT",
                "ITEM_MOD_INTELLECT_SHORT", "ITEM_MOD_STAMINA_SHORT", "RESISTANCE0_NAME" } },
            { id = "enhancements", label = STAT_CATEGORY_ENHANCEMENTS or L["Enhancements"], keys = { "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_HASTE_RATING_SHORT",
                "ITEM_MOD_MASTERY_RATING_SHORT", "ITEM_MOD_VERSATILITY", "ITEM_MOD_CR_LIFESTEAL_SHORT",
                "ITEM_MOD_CR_AVOIDANCE_SHORT", "ITEM_MOD_CR_SPEED_SHORT" } },
            { id = "other", label = L["Other"], keys = {} },
        }
    end
end)

-- An item for several specs names every main stat it can give; only their spec's counts
-- (LE_UNIT_STAT: 1 Strength, 2 Agility, 4 Intellect).
Stats.MAIN = { [1] = "ITEM_MOD_STRENGTH_SHORT", [2] = "ITEM_MOD_AGILITY_SHORT", [4] = "ITEM_MOD_INTELLECT_SHORT" }
function Stats.MainStat(unit)
    local S = C_SpecializationInfo
    if type(S) ~= "table" or type(S.GetInspectSpecialization) ~= "function" or type(S.GetSpecializationInfo) ~= "function" then return nil end
    local want = S.GetInspectSpecialization(unit)
    local _, _, classID = UnitClass(unit)
    if secret(want) or type(want) ~= "number" or want <= 0 or secret(classID) or type(classID) ~= "number" then return nil end
    for i = 1, 4 do
        local id, _, _, _, _, main = S.GetSpecializationInfo(i, false, false, nil, nil, nil, classID)
        if id == want then return Stats.MAIN[main] end
    end
end

local function onlyMain(r, unit)
    local main = Stats.MainStat(unit)
    if not main then return r end
    for _, key in pairs(Stats.MAIN) do
        if key ~= main then r.totals[key], r.from[key] = nil, nil end
    end
    return r
end

-- Keys that aren't something worn adds up: a weapon's damage per second, empty sockets.
Stats.SKIP = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = true }
-- The game names a resistance two ways: an item's stat list may say FIRE_RESISTANCE
-- where the character sheet says RESISTANCE2. Both count as the sheet's one row.
Stats.ALIAS = { ITEM_MOD_HOLY_RESISTANCE_SHORT = "RESISTANCE1_NAME", ITEM_MOD_FIRE_RESISTANCE_SHORT = "RESISTANCE2_NAME",
    ITEM_MOD_NATURE_RESISTANCE_SHORT = "RESISTANCE3_NAME", ITEM_MOD_FROST_RESISTANCE_SHORT = "RESISTANCE4_NAME",
    ITEM_MOD_SHADOW_RESISTANCE_SHORT = "RESISTANCE5_NAME", ITEM_MOD_ARCANE_RESISTANCE_SHORT = "RESISTANCE6_NAME",
    ITEM_MOD_ARMOR_SHORT = "RESISTANCE0_NAME" }
-- Shirt, tabard and ammo give nothing worth counting.
Stats.NO_SLOTS = { Shirt = true, Tabard = true, Ammo = true }

-- Which group a key belongs to.
function Stats.GroupOf(key)
    for _, g in ipairs(Stats.GROUPS) do
        for _, k in ipairs(g.keys) do if k == key then return g.id end end
    end
    if key:find("^SCHOOL_") then return "spell" end
    if key:find("^SKILL_") then return "attack" end
    return "other"
end

function Stats.IsPercent(key) return DUI.ItemStats.PERCENT[key] == true end

DUI.WithLanguage(function()
    Stats.LABELS = { HEALTH = HEALTH or L["Health"], MANA = MANA or L["Mana"] }
end)

function Stats.Label(key)
    local own = DUI.ItemStats.Label(key) or Stats.LABELS[key]
    if own then return own end
    local word = _G[key]
    if type(word) == "string" and word ~= "" and not secret(word) then return word end
    -- A key the game has no word for: its own name, written like one ("Fire Resistance").
    local plain = key:gsub("^ITEM_MOD_", ""):gsub("_SHORT$", ""):gsub("_", " "):lower()
    return (plain:gsub("(%a)(%a*)", function(a, b) return a:upper() .. b end))
end

-- The words after "Equip:" on a worn item's tooltip, and whether the tooltip had
-- loaded (more than its name).
local function equipLines(unit, slot)
    local get = C_TooltipInfo and C_TooltipInfo.GetInventoryItem
    if not (get and unit and slot) then return {}, false end
    local data = get(unit, slot)
    local lines = type(data) == "table" and type(data.lines) == "table" and data.lines or {}
    local out = {}
    for _, line in ipairs(lines) do
        local words = DUI.ItemStats.EquipWords(line.leftText)
        if words then out[#out + 1] = words end
    end
    return out, #lines > 1
end

-- An item's stats: the game's stat list, with its Equip sentences over it. The same
-- bonus can be in both (a number in the list, a sentence on the tooltip): the
-- sentence wins, and a percent one leaves out the list's number for it
-- (DUI.ItemStats.COVERS), so nothing counts twice. Kept per link once the item has
-- loaded (links of the same item with another enchant differ).
Stats.cache = {}
function Stats.Of(link, unit, slot)
    if type(link) ~= "string" or secret(link) then return nil end
    local got = Stats.cache[link]
    if got then return got end
    local get = C_Item and C_Item.GetItemStats
    local raw = type(get) == "function" and get(link) or nil
    local out = {}
    if type(raw) == "table" then
        for key, n in pairs(raw) do
            if type(key) == "string" and type(n) == "number" and not secret(n) and n ~= 0 and not Stats.SKIP[key]
                and not key:find("^EMPTY_SOCKET") then
                key = Stats.ALIAS[key] or key
                out[key] = math.max(out[key] or 0, n)   -- named both ways: one bonus, counted once
            end
        end
    end
    local lines, loaded = equipLines(unit, slot)
    if DUI.IS_RETAIL then lines = {} end   -- its Equip sentences are effects, never a plain stat
    local said = {}
    for _, words in ipairs(lines) do DUI.ItemStats.Read(words, said) end
    for key, n in pairs(said) do
        for _, other in ipairs(DUI.ItemStats.COVERS[key] or {}) do out[other] = nil end
        out[key] = n
    end
    -- An item still loading has no stats and a bare tooltip yet: read it again next time.
    if type(raw) == "table" and loaded then Stats.cache[link] = out end
    return out
end

-- The game's word for each known stat, to read an enchant's line ("+8 Agility").
local words
local function wordMap()
    if words then return words end
    words = {}
    for _, g in ipairs(Stats.GROUPS) do
        for _, key in ipairs(g.keys) do
            local w = _G[key]
            if type(w) == "string" and w ~= "" then words[w:lower()] = key end
        end
    end
    return words
end
DUI.WithLanguage(function() words = nil end)

-- What an enchant's line adds: "+8 Agility", "+3 Stamina / +3 Agility". Words that
-- aren't a stat the game names (a proc, "Minor Speed Increase") count nothing.
function Stats.FromEnchant(text)
    local out = {}
    if type(text) ~= "string" or secret(text) then return out end
    for part in (text .. "/"):gmatch("([^/,]+)[/,]") do
        local n, word = part:match("^%s*%+(%d+)%%?%s+(.-)%s*$")
        local key = word and wordMap()[word:lower()]
        if key then out[key] = (out[key] or 0) + tonumber(n) end
    end
    return out
end

local function setOf(link)
    local get = C_Item and C_Item.GetItemInfo or GetItemInfo
    if type(get) ~= "function" then return nil end
    local id = select(16, get(link))
    if type(id) == "number" and not secret(id) and id > 0 then return id end
end

local function setInfo(id)
    local name = C_Item and C_Item.GetItemSetInfo and C_Item.GetItemSetInfo(id)
    local items = C_LootJournal and C_LootJournal.GetItemSetItems and C_LootJournal.GetItemSetItems(id)
    return type(name) == "string" and name or nil, type(items) == "table" and #items or nil
end

-- Gear.All's entries for unit summed: totals by key, the items behind each, and the sets worn.
function Stats.Sum(all, unit)
    local totals, from, sets, byId = {}, {}, {}, {}
    local function add(key, n, e)
        totals[key] = (totals[key] or 0) + n
        from[key] = from[key] or {}
        table.insert(from[key], { name = e.name, quality = e.quality, n = n })
    end
    for key, e in pairs(all) do
        if not e.empty and e.link and not Stats.NO_SLOTS[key] then
            for k, n in pairs(Stats.Of(e.link, unit, e.id) or {}) do add(k, n, e) end
            for k, n in pairs(Stats.FromEnchant(e.enchant)) do add(k, n, e) end
            local id = setOf(e.link)
            if id then
                local s = byId[id]
                if not s then
                    local name, total = setInfo(id)
                    s = { id = id, name = name or e.name, total = total, worn = 0, quality = e.quality, slots = {} }
                    byId[id] = s
                    sets[#sets + 1] = s
                end
                s.worn = s.worn + 1
                s.slots[#s.slots + 1] = e.id
                if type(e.quality) == "number" and (s.quality or 0) < e.quality then s.quality = e.quality end
            end
        end
    end
    -- Same order every time, whatever order the slots were read in.
    for _, list in pairs(from) do table.sort(list, function(a, b) return (a.name or "") < (b.name or "") end) end
    table.sort(sets, function(a, b) return (a.name or "") < (b.name or "") end)
    return { totals = totals, from = from, sets = sets }
end

-- What each class gets from a point of a stat, as the game's own stat tooltips list
-- it on Forever (DEFAULT_ and <CLASS>_STRENGTH/AGILITY_TOOLTIP): attack power from
-- strength and agility, ranged attack power from agility, block value from strength
-- for shield classes, mana from intellect for those with mana. Ranged attack power is
-- 2 per agility for warriors on Forever (seen from the game's own rate), so rogues,
-- who share their ranged rule, get 2 too. The game gives these
-- numbers only for the player's own character (GetAttackPowerForStat and the like), so
-- the classic rates are written out here. crit, dodge and spell are stat points per 1%
-- at level 60 and up; they change with level, so below 60 they're only known when
-- their class and level are the player's own (the game's numbers then).
Stats.CLASS = {
    WARRIOR = { ap = 2, rap = 2, block = true, crit = 20, dodge = 20 },
    PALADIN = { ap = 2, block = true, mana = true, crit = 20, dodge = 20, spell = 54 },
    SHAMAN = { ap = 2, block = true, mana = true, crit = 20, dodge = 20, spell = 59.2 },
    DRUID = { ap = 2, mana = true, crit = 20, dodge = 20, spell = 60 },
    ROGUE = { ap = 1, apAgi = 1, rap = 2, crit = 29, dodge = 14.5 },
    HUNTER = { ap = 1, apAgi = 1, rap = 2, mana = true, crit = 53, dodge = 26.5 },
    MAGE = { ap = 1, mana = true, crit = 20, dodge = 20, spell = 59.5 },
    PRIEST = { ap = 1, mana = true, crit = 20, dodge = 20, spell = 59.2 },
    WARLOCK = { ap = 1, mana = true, crit = 20, dodge = 20, spell = 60.6 },
}
Stats.ARMOR_PER_AGILITY = 2      -- the game's own, all classes
Stats.BLOCK_VALUE_PER_STRENGTH = 20
Stats.HEALTH_PER_STAMINA = 15    -- when the game won't say for them (15 at 60 on Forever)

-- A plain positive number from a game call, or nil (secret, missing, refused).
local function ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if ok and type(v) == "number" and not secret(v) and v > 0 then return v end
end

-- Percent per stat point for crit, dodge and spell crit: the game's own when they're
-- the player's class and level, else the table's at 60 and up, else unknown.
function Stats.Rates(class, level)
    local c = Stats.CLASS[class]
    if not c then return nil end
    local pclass = select(2, UnitClass("player"))
    local plevel = UnitLevel("player")
    local out = {}
    if pclass == class and plevel == level then
        local crit = ask(GetCritChanceFromStat, 2, 100)
        local spell = ask(GetSpellCritChanceFromStat, 4, 100)
        local agi = select(2, UnitStat("player", 2))
        local dodge = ask(GetDodgeChanceFromAttribute)
        -- The game answers a fraction for 100 points (its tooltip times 100): the same number is percent per point.
        out.crit = crit
        out.spell = spell
        out.dodge = dodge and type(agi) == "number" and not secret(agi) and agi > 0 and dodge * 100 / agi or nil
    end
    if type(level) == "number" and not secret(level) and level >= 60 then
        out.crit = out.crit or 1 / c.crit
        out.dodge = out.dodge or 1 / c.dodge
        out.spell = out.spell or (c.spell and 1 / c.spell)
    end
    return out
end

-- Is the off hand a shield (block value from strength only counts with one)?
local function shield(all)
    local e = all and all.SecondaryHand
    local get = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not (e and not e.empty and type(e.link) == "string" and not secret(e.link) and get) then return false end
    local ok, _, _, _, loc = pcall(get, e.link)
    return ok and loc == "INVTYPE_SHIELD"
end

-- Folds what their gear's attributes give into the sums, each with its own line in
-- the hover ("From Strength").
function Stats.Convert(r, unit, all)
    local class = select(2, UnitClass(unit))
    if type(class) ~= "string" or secret(class) then return r end
    local c = Stats.CLASS[class]
    if not c then return r end
    local level = UnitLevel(unit)
    local t = r.totals
    local str, agi = t.ITEM_MOD_STRENGTH_SHORT or 0, t.ITEM_MOD_AGILITY_SHORT or 0
    local sta, int = t.ITEM_MOD_STAMINA_SHORT or 0, t.ITEM_MOD_INTELLECT_SHORT or 0
    local function add(key, n, stat, percent)
        if not n or n <= 0 then return end
        n = percent and math.floor(n * 100 + 0.5) / 100 or math.floor(n)
        if n <= 0 then return end
        t[key] = (t[key] or 0) + n
        r.from[key] = r.from[key] or {}
        table.insert(r.from[key], 1, { name = string.format(L["From %s@@stat"], Stats.Label(stat)), n = n })
    end
    local S, A, ST, I = "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_STAMINA_SHORT", "ITEM_MOD_INTELLECT_SHORT"
    add("ITEM_MOD_ATTACK_POWER_SHORT", str * c.ap, S)
    add("ITEM_MOD_ATTACK_POWER_SHORT", agi * (c.apAgi or 0), A)
    add("ITEM_MOD_RANGED_ATTACK_POWER_SHORT", agi * (c.rap or 0), A)
    if c.block and shield(all) then add("ITEM_MOD_BLOCK_VALUE_SHORT", str / Stats.BLOCK_VALUE_PER_STRENGTH, S) end
    add("RESISTANCE0_NAME", agi * Stats.ARMOR_PER_AGILITY, A)
    local hp = ask(UnitHPPerStamina, unit) or Stats.HEALTH_PER_STAMINA
    add("HEALTH", sta * hp, ST)
    if c.mana then add("MANA", int * (type(MANA_PER_INTELLECT) == "number" and MANA_PER_INTELLECT or 15), I) end
    local rates = Stats.Rates(class, level) or {}
    if rates.crit then add("CRIT_PCT", agi * rates.crit, A, true) end
    if rates.dodge then add("DODGE_PCT", agi * rates.dodge, A, true) end
    if c.mana and rates.spell then add("SPELL_CRIT_PCT", int * rates.spell, I, true) end
    return r
end

function Stats.Read(unit)
    local all = DUI.Char.Gear.All(nil, unit)
    if DUI.IS_RETAIL then return onlyMain(Stats.Sum(all, unit), unit) end   -- no attribute turns into another stat there
    return Stats.Convert(Stats.Sum(all, unit), unit, all)
end
