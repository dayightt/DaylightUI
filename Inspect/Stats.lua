-- Adds up what a player's gear gives: every stat the game reports for each worn item,
-- their permanent enchants, and which item sets they wear. Only gear counts: the game
-- tells an addon nothing about someone else's talents or buffs, so the player's own
-- column is counted the same way and the two compare fairly. No frames.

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
        { id = "spell", label = L["Spell"], keys = { "SPELL_CRIT_PCT", "ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT",
            "ITEM_MOD_SPELL_HEALING_DONE_SHORT", "ITEM_MOD_HIT_SPELL_RATING_SHORT", "ITEM_MOD_CRIT_SPELL_RATING_SHORT",
            "ITEM_MOD_MANA_REGENERATION_SHORT", "ITEM_MOD_SPELL_PENETRATION_SHORT" } },
        { id = "attributes", label = L["Attributes"], keys = { "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT",
            "ITEM_MOD_STAMINA_SHORT", "ITEM_MOD_INTELLECT_SHORT", "ITEM_MOD_SPIRIT_SHORT" } },
        { id = "defense", label = L["Defense"], keys = { "RESISTANCE0_NAME", "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT",
            "DODGE_PCT", "PARRY_PCT", "BLOCK_PCT",
            "ITEM_MOD_DODGE_RATING_SHORT", "ITEM_MOD_PARRY_RATING_SHORT", "ITEM_MOD_BLOCK_RATING_SHORT",
            "ITEM_MOD_BLOCK_VALUE_SHORT", "RESISTANCE6_NAME", "RESISTANCE2_NAME", "RESISTANCE3_NAME", "RESISTANCE4_NAME",
            "RESISTANCE5_NAME", "RESISTANCE1_NAME" } },
        { id = "other", label = L["Other"], keys = {} },
    }
end)

-- Keys that aren't something worn adds up: a weapon's damage per second, empty sockets.
Stats.SKIP = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = true }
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

function Stats.Label(key)
    local own = DUI.ItemStats.Label(key)
    if own then return own end
    local word = _G[key]
    if type(word) == "string" and word ~= "" and not secret(word) then return word end
    return (key:gsub("^ITEM_MOD_", ""):gsub("_SHORT$", ""):gsub("_", " "):lower())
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
            if type(key) == "string" and type(n) == "number" and not secret(n) and not Stats.SKIP[key]
                and not key:find("^EMPTY_SOCKET") then
                out[key] = n
            end
        end
    end
    local lines, loaded = equipLines(unit, slot)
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

function Stats.Read(unit)
    return Stats.Sum(DUI.Char.Gear.All(nil, unit), unit)
end
