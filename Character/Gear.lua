-- Reads equipped gear into plain tables (name, quality, item level, durability,
-- ammo, the line under each name). No frames here, so it's easy to test.

local _, DUI = ...
DUI.Char = DUI.Char or {}   -- the character window's own namespace
local ns = DUI.Char
local L = DUI.L

local Gear = {}
ns.Gear = Gear

-- Slot layout: eight per side, weapons in a row underneath. Ammo is a small
-- slot beside the ranged icon, as in the game's window.
Gear.LEFT = { "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard", "Wrist" }
Gear.RIGHT = { "Hands", "Waist", "Legs", "Feet", "Finger0", "Finger1", "Trinket0", "Trinket1" }
Gear.BOTTOM = { "MainHand", "SecondaryHand", "Ranged" }
Gear.RANGED, Gear.AMMO = true, true

-- Retail has no ranged or ammo slot. Its own window asks the client whether the
-- ranged slot shows and never asks for either slot's id when it doesn't.
if DUI.IS_RETAIL then
    local P = C_PaperDollInfo
    Gear.RANGED = type(P) == "table" and type(P.IsRangedSlotShown) == "function" and P.IsRangedSlotShown() == true
    Gear.AMMO = Gear.RANGED and type(P.AmmoNeeded) == "function" and P.AmmoNeeded() == true
    if not Gear.RANGED then Gear.BOTTOM = { "MainHand", "SecondaryHand" } end
end

-- Only classes that use ammo get the ammo slot, matching PaperDollFrame_OnShow.
-- unit defaults to "player". The inspect window passes its own.
function Gear.UsesAmmo(unit)
    if not Gear.AMMO then return false end
    return type(UnitUsesAmmo) == "function" and UnitUsesAmmo(unit or "player") == true
end

-- The character window's own slot names (the game's globals), so each language says what
-- the game says; our own text is the fallback.
DUI.WithLanguage(function()
    Gear.LABEL = { Head = HEADSLOT or L["Head"], Neck = NECKSLOT or L["Neck"], Shoulder = SHOULDERSLOT or L["Shoulders"],
        Back = BACKSLOT or L["Back@@slot"], Chest = CHESTSLOT or L["Chest"], Shirt = SHIRTSLOT or L["Shirt"],
        Tabard = TABARDSLOT or L["Tabard"], Wrist = WRISTSLOT or L["Wrists"], Hands = HANDSSLOT or L["Hands"],
        Waist = WAISTSLOT or L["Waist"], Legs = LEGSSLOT or L["Legs"], Feet = FEETSLOT or L["Feet"],
        Finger0 = FINGER0SLOT or L["Ring"], Finger1 = FINGER1SLOT or L["Ring"],
        Trinket0 = TRINKET0SLOT or L["Trinket"], Trinket1 = TRINKET1SLOT or L["Trinket"],
        MainHand = MAINHANDSLOT or L["Main hand"], SecondaryHand = SECONDARYHANDSLOT or L["Off hand"],
        Ranged = RANGEDSLOT or L["Ranged"], Ammo = AMMOSLOT or L["Ammo"] }
end)

-- Shirt and tabard say what they are instead of an item level.
Gear.NO_LEVEL = { Shirt = true, Tabard = true }

Gear.AMMO_WORD = { Arrow = "arrows", Bullet = "bullets" }
Gear.GREY = DUI.Style.INK.OFF   -- a quality the game has no color for

local ids = {}
-- Slot id and empty-slot texture for a key like "Head".
function Gear.SlotId(key)
    if ids[key] == nil then
        -- The plain global is one of the client's old names, which retail only keeps
        -- while its fallbacks setting is on.
        local get = GetInventorySlotInfo or (C_PaperDollInfo and C_PaperDollInfo.GetInventorySlotInfo)
        local ok, id, empty = pcall(get, key .. "Slot")
        ids[key] = (ok and type(id) == "number") and { id, empty } or false
    end
    local e = ids[key]
    if e then return e[1], e[2] end
end

-- Retail scaled old gear down and a link alone can give the level from before, so
-- there the worn item's own tooltip is asked first.
local function levelOf(link, id, unit)
    local tip = DUI.IS_RETAIL and link and C_TooltipInfo and C_TooltipInfo.GetInventoryItem
    if tip then
        local okT, data = DUI.SafeReturn(tip, unit, id)
        local worn = okT and DUI.TooltipLevel(data) or nil
        if worn then return worn end
    end
    local get = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
    if not (link and get) then return nil end
    local ok, level = pcall(get, link)
    return ok and type(level) == "number" and level or nil
end

-- A bow, a gun or a crossbow: the ranged weapons that shoot ammo (item class 2, subclasses 2, 3, 18).
-- By ids, not by the localized name.
Gear.AMMO_WEAPONS = { [2] = true, [3] = true, [18] = true }
local function needsAmmo(link)
    local get = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not (link and get) then return false end
    local ok, _, _, _, _, _, class, sub = pcall(get, link)
    return ok and class == 2 and Gear.AMMO_WEAPONS[sub] == true
end

local function subTypeOf(link)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not (link and get) then return nil end
    local ok, _, _, _, _, _, _, subType = pcall(get, link)
    return ok and subType or nil
end

-- The permanent enchant's text ("+7 Agility"), read from the item tooltip's
-- ItemEnchantmentPermanent line. Links without an enchant id skip the tooltip,
-- and results are cached per link so each enchant is read once.
Gear.ENCHANT_LINE = 15
local enchants = {}

-- The line is localized ENCHANTED_TOOLTIP_LINE ("Enchanted: %s"). Keep only the %s part.
local function bareEnchant(text)
    local fmt = ENCHANTED_TOOLTIP_LINE
    if type(fmt) ~= "string" then return text end
    local pattern = "^" .. fmt:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
        :gsub("%%%%%d?%%?%$?s", "(.+)", 1) .. "$"
    return text:match(pattern) or text
end

-- Slots that take a permanent enchant. On Forever: enchanting's, plus head, leg and
-- shoulder enchants. On retail: what Midnight's enchants and leg kits go on, from the
-- game's item tables (12.1.7: ItemSparse, SpellEquippedItems). It has none for cloaks
-- or bracers any more. Gloves only take a drop meant for delves, so they are left out.
Gear.ENCHANTABLE = DUI.ForGame(
    { Head = true, Shoulder = true, Back = true, Chest = true, Wrist = true, Hands = true,
      Legs = true, Feet = true, MainHand = true, SecondaryHand = true, Ranged = true },
    { Head = true, Shoulder = true, Chest = true, Legs = true, Feet = true, Finger0 = true, Finger1 = true,
      MainHand = true, SecondaryHand = true })
Gear.SHIELD_ENCHANTS = DUI.IS_FOREVER

-- Whether this item could carry an enchant it doesn't have. An off hand takes
-- one as a weapon, on Forever as a shield too (not a held-in-off-hand item), a
-- ranged slot only as a bow, gun or crossbow (a scope), never a wand, thrown or relic.
function Gear.MissingEnchant(e)
    if e.empty or e.enchant or not Gear.ENCHANTABLE[e.key] then return false end
    if e.key ~= "SecondaryHand" and e.key ~= "Ranged" then return true end
    local get = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not (e.link and get) then return false end
    local _, _, _, _, _, class, sub = get(e.link)
    if e.key == "Ranged" then return class == 2 and Gear.AMMO_WEAPONS[sub] == true end
    return class == 2 or (Gear.SHIELD_ENCHANTS and class == 4 and sub == 6)
end

function Gear.Enchant(link, slotId, unit)
    local eid = link and string.match(link, "item:%-?%d+:(%d+)")
    if not eid or eid == "0" then return nil end
    if enchants[link] then return enchants[link] end
    local get = C_TooltipInfo and C_TooltipInfo.GetInventoryItem
    if not get then return nil end
    local ok, data = pcall(get, unit or "player", slotId)
    if not (ok and type(data) == "table" and type(data.lines) == "table") then return nil end
    local kind = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.ItemEnchantmentPermanent or Gear.ENCHANT_LINE
    for _, line in ipairs(data.lines) do
        local text = line.leftText
        if line.type == kind and type(text) == "string" and not DUI.IsSecret(text) then
            text = bareEnchant(text)
            enchants[link] = text
            return text
        end
    end
end

-- One slot. repairAt is the durability fraction that triggers "Repair soon".
-- Durability is only read for the player, since the game's call takes no unit.
function Gear.Read(key, repairAt, unit)
    unit = unit or "player"
    local id, empty = Gear.SlotId(key)
    local e = { key = key, id = id, label = Gear.LABEL[key] or key, emptyIcon = empty }
    -- No icon means empty, as in PaperDollItemSlotButton_Update. An empty ammo
    -- slot still returns an id and a count of 1, so the id alone isn't enough.
    local icon = id and GetInventoryItemTexture(unit, id)
    if not icon then
        e.empty = true
        return e
    end
    local link = GetInventoryItemLink(unit, id)
    -- The ammo slot gives an item id but no link. Get the link from the item
    -- info, which is nil until cached. The icon still shows and the name
    -- fills in on a later refresh.
    local itemID
    if not link and type(GetInventoryItemID) == "function" then
        itemID = GetInventoryItemID(unit, id)
        local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        if itemID and get then
            local ok, _, itemLink, quality = pcall(get, itemID)
            if ok then link, e.quality = itemLink, quality end
        end
    end
    e.name = link and string.match(link, "%[(.-)%]")
    e.quality = GetInventoryItemQuality(unit, id) or e.quality
    e.icon = icon
    e.level = levelOf(link, id, unit)
    e.link = link
    e.enchant = Gear.Enchant(link, id, unit)
    local cur, max
    if unit == "player" then cur, max = GetInventoryItemDurability(id) end
    if type(cur) == "number" and type(max) == "number" and max > 0 then
        e.cur, e.max, e.pct = cur, max, cur / max
        if cur <= 0 then e.wear = "broken"
        elseif e.pct <= (repairAt or 0.25) then e.wear = "low" end
    end
    if key == "Ranged" then e.needsAmmo = needsAmmo(link) end
    if key == "Ammo" then
        e.ammo = GetInventoryItemCount(unit, id) or 0
        e.ammoWord = Gear.AMMO_WORD[subTypeOf(link) or ""] or "ammo"
    end
    return e
end

-- Every slot this game has, in order: the two columns, the weapons, the ammo.
function Gear.Keys()
    local out = {}
    for _, list in ipairs({ Gear.LEFT, Gear.RIGHT, Gear.BOTTOM }) do
        for _, key in ipairs(list) do out[#out + 1] = key end
    end
    if Gear.AMMO then out[#out + 1] = "Ammo" end
    return out
end

-- Every slot drawn, by key.
function Gear.All(repairAt, unit)
    local out = {}
    for _, list in ipairs({ Gear.LEFT, Gear.RIGHT, Gear.BOTTOM }) do
        for _, key in ipairs(list) do out[key] = Gear.Read(key, repairAt, unit) end
    end
    if Gear.AMMO then out.Ammo = Gear.Read("Ammo", repairAt, unit) end
    return out
end

-- Footer numbers: average item level (plain even in combat), total durability
-- (nil if nothing wears) and average quality for the item level's color.
-- Shirt, tabard and ammo are left out of the quality. For another unit the
-- item level comes from the inspect data.
Gear.NO_QUALITY = { Shirt = true, Tabard = true, Ammo = true }

function Gear.Summary(all, unit)
    local cur, max, qSum, qN = 0, 0, 0, 0
    for key, e in pairs(all) do
        if e.max then cur, max = cur + e.cur, max + e.max end
        if type(e.quality) == "number" and not Gear.NO_QUALITY[key] then qSum, qN = qSum + e.quality, qN + 1 end
    end
    local avg
    if unit and unit ~= "player" then
        local get = C_PaperDollInfo and C_PaperDollInfo.GetInspectItemLevel
        local ok, v = pcall(get or error, unit)
        if ok and type(v) == "number" and v > 0 then avg = v end
    elseif type(GetAverageItemLevel) == "function" then
        local ok, overall, equipped = pcall(GetAverageItemLevel)
        if ok then avg = equipped or overall end
        -- Retail's sheet never shows less than the lowest item level the client allows.
        if DUI.IS_RETAIL and type(avg) == "number" and C_PaperDollInfo and C_PaperDollInfo.GetMinItemLevel then
            local low = C_PaperDollInfo.GetMinItemLevel()
            if type(low) == "number" and low > avg then avg = low end
        end
    end
    -- The ammo you carry: its count, or 0 with a bow, gun or crossbow and none in the slot; nil with
    -- neither (a mage's footer has no ammo in it).
    local ammo, ammoName
    if all.Ammo and all.Ammo.ammo then ammo, ammoName = all.Ammo.ammo, all.Ammo.name
    elseif all.Ranged and all.Ranged.needsAmmo then ammo = 0 end
    return { level = type(avg) == "number" and math.floor(avg) or nil, durability = max > 0 and cur / max or nil,
             quality = qN > 0 and math.floor(qSum / qN + 0.5) or nil, ammo = ammo, ammoName = ammoName }
end

-- Your item levels as retail's sheet works them out: the one it shows (what's
-- equipped, never under the lowest the client allows, rounded down), the overall
-- average with the bags, the equipped one as read, and the PvP one.
function Gear.Levels()
    if type(GetAverageItemLevel) ~= "function" then return nil end
    local ok, overall, equipped, pvp = DUI.SafeReturn(GetAverageItemLevel)
    if not ok or type(overall) ~= "number" or type(equipped) ~= "number" then return nil end
    local low = C_PaperDollInfo and C_PaperDollInfo.GetMinItemLevel and C_PaperDollInfo.GetMinItemLevel()
    local shown = math.floor(math.max(type(low) == "number" and low or 0, equipped))
    return shown, math.floor(overall), equipped, type(pvp) == "number" and math.floor(pvp) or nil
end

-- Colors a number inside a label line as a value, then restores the line color.
function Gear.Value(v) return DUI.Win.Parts.Hex(DUI.Style.INK.VALUE) .. tostring(v) .. "|r" end

-- The line under a slot's name, and its color.
function Gear.Line(e)
    if e.empty then return L["Empty"], "dim" end
    if e.wear == "broken" then return L["Broken · no stats until repaired"], "red" end
    if e.wear == "low" then return string.format(L["Repair soon · %d%% left"], math.floor(e.pct * 100 + 0.5)), "amber" end
    if e.ammo then return string.format("%d %s", e.ammo, e.ammoWord), "dim" end
    if Gear.NO_LEVEL[e.key] then return e.label, "dim" end
    return e.level and string.format(L["Item level %s"], Gear.Value(e.level)) or "", "dim"
end

function Gear.QualityColor(q)
    local c = type(ITEM_QUALITY_COLORS) == "table" and q and ITEM_QUALITY_COLORS[q]
    if c then return c.r, c.g, c.b end
    return Gear.GREY[1], Gear.GREY[2], Gear.GREY[3]
end
