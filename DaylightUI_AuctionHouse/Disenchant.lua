-- What disenchanting an item gives on average, priced from the Auction House.
--
-- The game has no call for this, so the classic rates are kept here: an
-- item's quality, item level and kind (weapon or armor) pick a row, and each
-- row lists its materials with the average number one disenchant gives.
-- Armor gives mostly dust and a weapon mostly essence; both have a small
-- chance of a shard. Blues give a shard, epics shards or a Nexus Crystal.

local _, ns = ...

local D = {}
ns.Disenchant = D

D.SPELL = 13262

local WEAPON, ARMOR = 2, 4

-- Materials by item ID.
local STRANGE, SOUL, VISION, DREAM, ILLUSION = 10940, 11083, 11137, 11176, 16204
local L_MAGIC, G_MAGIC, L_ASTRAL, G_ASTRAL = 10938, 10939, 10998, 11082
local L_MYSTIC, G_MYSTIC, L_NETHER, G_NETHER = 11134, 11135, 11174, 11175
local L_ETERNAL, G_ETERNAL = 16202, 16203
local S_GLIMMER, L_GLIMMER, S_GLOW, L_GLOW = 10978, 11084, 11138, 11139
local S_RADIANT, L_RADIANT, S_BRILLIANT, L_BRILLIANT = 11177, 11178, 14343, 14344
local NEXUS = 20725

-- Each row: lowest item level, highest, then pairs of material and average count.
local GREEN = {
    [ARMOR] = {
        { 5, 15, STRANGE, 1.2, L_MAGIC, 0.3 },
        { 16, 20, STRANGE, 1.875, G_MAGIC, 0.3, S_GLIMMER, 0.05 },
        { 21, 25, STRANGE, 3.75, L_ASTRAL, 0.225, S_GLIMMER, 0.1 },
        { 26, 30, SOUL, 1.125, G_ASTRAL, 0.3, L_GLIMMER, 0.05 },
        { 31, 35, SOUL, 2.625, L_MYSTIC, 0.3, S_GLOW, 0.05 },
        { 36, 40, VISION, 1.125, G_MYSTIC, 0.3, L_GLOW, 0.05 },
        { 41, 45, VISION, 2.625, L_NETHER, 0.3, S_RADIANT, 0.05 },
        { 46, 50, DREAM, 1.125, G_NETHER, 0.3, L_RADIANT, 0.05 },
        { 51, 55, DREAM, 2.625, L_ETERNAL, 0.3, S_BRILLIANT, 0.05 },
        { 56, 60, ILLUSION, 1.125, G_ETERNAL, 0.3, L_BRILLIANT, 0.05 },
        { 61, 65, ILLUSION, 2.625, G_ETERNAL, 0.5, L_BRILLIANT, 0.05 },
    },
    [WEAPON] = {
        { 5, 15, STRANGE, 0.3, L_MAGIC, 1.2 },
        { 16, 20, STRANGE, 0.5, G_MAGIC, 1.125, S_GLIMMER, 0.05 },
        { 21, 25, STRANGE, 0.75, L_ASTRAL, 1.125, S_GLIMMER, 0.1 },
        { 26, 30, SOUL, 0.3, G_ASTRAL, 1.125, L_GLIMMER, 0.05 },
        { 31, 35, SOUL, 0.7, L_MYSTIC, 1.125, S_GLOW, 0.05 },
        { 36, 40, VISION, 0.3, G_MYSTIC, 1.125, L_GLOW, 0.05 },
        { 41, 45, VISION, 0.7, L_NETHER, 1.125, S_RADIANT, 0.05 },
        { 46, 50, DREAM, 0.3, G_NETHER, 1.125, L_RADIANT, 0.05 },
        { 51, 55, DREAM, 0.7, L_ETERNAL, 1.125, S_BRILLIANT, 0.05 },
        { 56, 60, ILLUSION, 0.3, G_ETERNAL, 1.125, L_BRILLIANT, 0.05 },
        { 61, 65, ILLUSION, 0.7, G_ETERNAL, 1.875, L_BRILLIANT, 0.05 },
    },
}

local BLUE = {
    { 11, 25, S_GLIMMER, 1 },
    { 26, 30, L_GLIMMER, 1 },
    { 31, 35, S_GLOW, 1 },
    { 36, 40, L_GLOW, 1 },
    { 41, 45, S_RADIANT, 1 },
    { 46, 50, L_RADIANT, 1 },
    { 51, 55, S_BRILLIANT, 1 },
    { 56, 65, L_BRILLIANT, 0.995, NEXUS, 0.005 },
}

local EPIC = {
    [ARMOR] = {
        { 40, 45, S_RADIANT, 3 },
        { 46, 50, L_RADIANT, 3 },
        { 51, 55, S_BRILLIANT, 3 },
        { 56, 60, NEXUS, 1 },
        { 61, 80, NEXUS, 1.5 },
    },
}
EPIC[WEAPON] = { EPIC[ARMOR][1], EPIC[ARMOR][2], EPIC[ARMOR][3], EPIC[ARMOR][4], { 61, 80, NEXUS, 1.666 } }

D.ROWS = { [2] = GREEN, [3] = { [ARMOR] = BLUE, [WEAPON] = BLUE }, [4] = EPIC }

-- Whether this character can disenchant.
function D.Known()
    local known = IsPlayerSpell or (C_SpellBook and C_SpellBook.IsSpellKnown)
    return type(known) == "function" and known(D.SPELL) == true
end

-- The row for an item of this quality, item level and class, or nil when it
-- can't be disenchanted or its level has no known materials.
function D.Mats(quality, level, classID)
    if DaylightUI.IS_RETAIL then return nil end   -- the amounts are classic gear's
    local byClass = D.ROWS[quality]
    local rows = byClass and byClass[classID]
    if not rows or type(level) ~= "number" then return nil end
    for _, row in ipairs(rows) do
        if level >= row[1] and level <= row[2] then return row end
    end
    return nil
end

-- The item's level as its link has it, else the plain item's.
local function levelOf(link, base)
    local get = C_Item and C_Item.GetDetailedItemLevelInfo
    if type(link) == "string" and type(get) == "function" then
        local level = get(link)
        if type(level) == "number" and level > 0 then return level end
    end
    return base
end

-- The last answer: the game fills a hovered item's tooltip again every 0.2 s.
local memo = {}

-- What disenchanting the item gives on average, in copper. Nil for an item
-- that can't be disenchanted (or isn't loaded yet). With a material that has
-- no price yet: nil, true, since part of the value would read as the whole.
function D.Value(link)
    local rkey = ns.Ruleset.Key()
    if not rkey then return nil end
    local now = ns.Game.Now()
    if memo.link == link and memo.rkey == rkey and memo.now == now and memo.version == ns.Store.version then
        return memo.value, memo.missing
    end
    local id = type(link) == "number" and link or (type(link) == "string" and tonumber(link:match("item:(%d+)")))
    if not id then return nil end
    local quality, base, classID = ns.Items.Gear(id)
    if not quality then return nil end
    local value, missing
    local row = D.Mats(quality, levelOf(link, base), classID)
    if row then
        value = 0
        for i = 3, #row, 2 do
            local price = ns.Bridge.Item(row[i])
            if not price then
                value, missing = nil, true
                break
            end
            value = value + price * row[i + 1]
        end
        if value then value = math.floor(value + 0.5) end
    end
    memo.link, memo.rkey, memo.now, memo.version = link, rkey, now, ns.Store.version
    memo.value, memo.missing = value, missing
    return value, missing
end
