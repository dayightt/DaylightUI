-- What retail knows about a worn item beyond its name and level: the upgrade
-- track, gems, the enchant's parts, and what the item could still get. No
-- frames here, so it's easy to test.

local _, DUI = ...
DUI.Char = DUI.Char or {}   -- the character window's own namespace
local ns = DUI.Char
if not DUI.IS_RETAIL then ns.GearInfo = false; return end   -- false, not missing: Module.lua lists it

local GearInfo = {}
ns.GearInfo = GearInfo

-- The bonus ids an Ascendant Venomstone puts on an item. No game call tells it
-- apart, and the tag's words change with the language.
GearInfo.VENOMFORGED = { [13852] = true, [12856] = true, [12848] = true }

-- Where a socket can be added. The game has no call for this either.
GearInfo.ADD_SOCKET = { Head = true, Wrist = true, Waist = true }

-- An item link's numbers by place: 2 the enchant, 3 to 6 the gems, 13 how many
-- bonus ids follow it.
local ENCHANT, BONUS_COUNT = 2, 13
local function fields(link)
    local body = string.match(link, "item:([%-%d:]+)")
    local out = {}
    if body then
        for part in string.gmatch(body .. ":", "([^:]*):") do out[#out + 1] = tonumber(part) or 0 end
    end
    return out
end

local function venomforged(f)
    for i = 1, f[BONUS_COUNT] or 0 do
        if GearInfo.VENOMFORGED[f[BONUS_COUNT + i]] then return true end
    end
    return false
end

-- The enchant's line without its colors and quality icon.
local function plain(text)
    text = text:gsub("|A.-|a", ""):gsub("|T.-|t", ""):gsub("|cn.-:", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return strtrim(text)
end

-- "Enchant Ring - Silvermoon's Alacrity" without the part before the dash. Leg
-- kits only say their stats, which stay whole.
local DASHES = { " - ", " \226\128\147 ", " \226\128\148 " }
local function short(text)
    if text:find("^[%+%d]") then return text end
    for _, dash in ipairs(DASHES) do
        local _, last = text:find(dash, 1, true)
        if last and last < #text then return text:sub(last + 1) end
    end
    return text
end

-- text: full | short | stats (the numbers when the game says them, else the short name).
function GearInfo.EnchantText(text, mode)
    if mode == "off" or type(text) ~= "string" then return nil end
    text = plain(text)
    if text == "" then return nil end
    return mode == "full" and text or short(text)
end

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = DUI.SafeReturn(fn, ...)
    if ok and not DUI.IsSecret(v) then return v end
end

-- What never changes for a link. Kept once the item's data is in, since before
-- that the game answers with nothing.
local known = {}
local function ofLink(link)
    if known[link] then return known[link] end
    local I, f = C_Item, fields(link)
    local up = call(I.GetItemUpgradeInfo, link)
    local info = { venom = venomforged(f), enchanted = (f[ENCHANT] or 0) ~= 0, sockets = {} }
    if type(up) == "table" and type(up.trackString) == "string" and up.trackString ~= "" then
        info.track, info.trackID = up.trackString, up.trackStringID
        if (up.maxLevel or 0) > 0 then info.rank, info.max = up.currentLevel, up.maxLevel end
    end
    info.crafted = type(call(C_TradeSkillUI and C_TradeSkillUI.GetItemCraftedQualityByItemInfo, link)) == "number"
    local whole = call(I.GetItemInfo, link) ~= nil
    for i = 1, call(I.GetItemNumSockets, link) or 0 do
        local gem = call(I.GetItemGemID, link, i)
        if type(gem) == "number" and gem > 0 then
            local icon = call(I.GetItemIconByID, gem)
            info.sockets[i] = { icon = icon }
            whole = whole and icon ~= nil
        else
            info.sockets[i] = { empty = true }
        end
    end
    if whole then known[link] = info end
    return info
end

-- e: a slot from Gear.Read. capped: whether you're at the level cap; under it
-- nothing is missing, since that gear is gone in an hour.
function GearInfo.Read(e, capped)
    if e.empty or type(e.link) ~= "string" or DUI.IsSecret(e.link) then return { sockets = {} } end
    local base = ofLink(e.link)
    local info = setmetatable({}, { __index = base })
    if not capped or ns.Gear.NO_LEVEL[e.key] then return info end
    -- The link says there is an enchant before its words are readable.
    info.missing = not base.enchanted and ns.Gear.MissingEnchant(e)
    for _, s in ipairs(base.sockets) do if s.empty then info.hole = true end end
    info.add = GearInfo.ADD_SOCKET[e.key] == true and #base.sockets == 0 and (base.track ~= nil or base.crafted)
    return info
end

function GearInfo.Capped()
    if call(IsPlayerAtEffectiveMaxLevel) == true then return true end
    local level, max = call(UnitLevel, "player"), call(GetMaxLevelForPlayerExpansion)
    return type(level) == "number" and type(max) == "number" and level >= max
end
