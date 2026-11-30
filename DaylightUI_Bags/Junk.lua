-- Junk selling. Opening a vendor sells everything in the Junk group (gray items
-- plus anything the player moved there) and prints the total in chat. Uses the
-- game's own selling (using an item while a vendor is open), one item at a time
-- with a short gap so the vendor never refuses a burst. Stops if the vendor closes.

local _, ns = ...
local DUI = DaylightUI
local isSecret = DUI.IsSecret
local L = DUI.L

local Junk = {}
ns.Junk = Junk

Junk.STEP = 0.15             -- seconds between sales

local function priceOf(info)
    if C_Item and C_Item.GetItemInfo then
        local ok, _, _, _, _, _, _, _, _, _, _, sell = pcall(C_Item.GetItemInfo, info.hyperlink or info.itemID)
        if ok and type(sell) == "number" then return sell end
    end
    return 0
end
Junk.PriceOf = priceOf

-- Every junk slot that sells for something: { bag, slot, value }.
-- A bag the game's Sell Junk is told to leave alone (its bag menu's "Ignore"
-- Sell Junk, saved by the game). The game's sale skips it, so Daylight UI's
-- own sales do too, and so does the NPC window's Sell junk count (the core's
-- DUI.JunkSkipsBag).
function Junk.BagSkipped(bag) return DUI.JunkSkipsBag(bag) end

function Junk.Items()
    local out = {}
    for _, s in ipairs(ns.Bags.Slots()) do
        if s.section ~= "keyring" and not Junk.BagSkipped(s.bag) then
            local slot = s.button:GetID()
            local info = ns.Items.InfoAt(s.bag, slot)
            if info and not info.hasNoValue then
                local f = ns.Categories.Facts(s.bag, slot, info)
                f.recent = false        -- freshly looted junk is still junk
                if not f.locked and ns.Categories.Assign(f, s.section) == "junk" and not ns.ItemTree.Keeps(info, s.bag) then
                    local price = priceOf(info)
                    if price > 0 then
                        out[#out + 1] = { bag = s.bag, slot = slot, value = price * (info.stackCount or 1),
                                          link = info.hyperlink }
                    end
                end
            end
        end
    end
    return out
end

-- Gray items the game's "sell all junk" would take, and whether a locked one is
-- among them (that sale can't be told to skip it).
function Junk.Grays()
    local out, kept = {}, false
    for _, s in ipairs(ns.Bags.Slots()) do
        if s.section ~= "keyring" and not Junk.BagSkipped(s.bag) then
            local slot = s.button:GetID()
            local info = ns.Items.InfoAt(s.bag, slot)
            if info and info.quality == 0 and not info.hasNoValue then
                if ns.Categories.Guarded(s.bag, slot, info) or ns.ItemTree.Keeps(info, s.bag) then kept = true
                else
                    out[#out + 1] = { bag = s.bag, slot = slot, link = info.hyperlink,
                                      value = priceOf(info) * (info.stackCount or 1) }
                end
            end
        end
    end
    return out, kept
end

-- The gray stack in the bag worth least, as shown (a combined stack counts as
-- one): { button, value }, or nil when there's none. Locked items and items
-- with no price (still loading, or no value) are left out.
function Junk.Cheapest()
    local best
    for _, s in ipairs(ns.Bags.Slots()) do
        local btn = s.button
        if s.section ~= "keyring" and btn:IsShown() then
            local info = ns.Items.InfoAt(s.bag, btn:GetID())
            if info and info.quality == 0 and not info.hasNoValue and not ns.Categories.Guarded(s.bag, btn:GetID(), info)
                and not ns.ItemTree.Keeps(info, s.bag) then
                local value = priceOf(info) * (btn.dluiCount or info.stackCount or 1)
                if value > 0 and (not best or value < best.value) then
                    best = { button = btn, value = value }
                end
            end
        end
    end
    return best
end

-- Moves the bag window's mark to the cheapest junk (setting markCheapJunk).
function Junk.MarkCheapest(f)
    local best = ns.Setting("markCheapJunk") ~= false and Junk.Cheapest() or nil
    local btn = best and best.button
    if f.cheapest and f.cheapest ~= btn then ns.Items.PaintCheap(f.cheapest, false) end
    f.cheapest, f.cheapValue = btn, best and best.value
    if btn then ns.Items.PaintCheap(btn, true) end
end

-- Extra Soul Shards. A warlock sets how many to keep (one number for a raid, one
-- for everywhere else, 0 = never); past that the bag window offers a button that
-- deletes the extra ones. Deleting only ever happens on that button's click,
-- confirmed, and only an item that is really a Soul Shard.
Junk.SHARD = 6265

function Junk.IsWarlock()
    local _, token = UnitClass("player")
    return token == "WARLOCK"
end

-- How many shards to keep right now, or nil when nothing should be deleted.
function Junk.ShardLimit()
    if not Junk.IsWarlock() then return nil end
    local key = (type(IsInRaid) == "function" and IsInRaid()) and "shardsKeepRaid" or "shardsKeep"
    local n = tonumber(ns.Setting(key))
    if n and n > 0 then return math.floor(n) end
    return nil
end

-- A Soul Bag's family bit: a bag only for shards.
Junk.SOUL_BAG = 4

local function soulBag(bag)
    local _, family = ns.Items.FreeAt(bag)
    return type(family) == "number" and family % (Junk.SOUL_BAG * 2) >= Junk.SOUL_BAG
end

-- Every slot in the bags holding a shard, in the order they get deleted: the
-- plain bags' first, last slot first, then a soul bag's, so it stays full. A
-- locked shard (being deleted, on the cursor, in a trade) isn't listed.
function Junk.ShardSlots()
    local plain, soul = {}, {}
    for _, s in ipairs(ns.Bags.Slots()) do
        if s.section ~= "keyring" then
            local slot = s.button:GetID()
            local info = ns.Items.InfoAt(s.bag, slot)
            if info and info.itemID == Junk.SHARD and not info.isLocked then
                table.insert(soulBag(s.bag) and soul or plain, 1, { bag = s.bag, slot = slot })
            end
        end
    end
    for _, at in ipairs(soul) do plain[#plain + 1] = at end
    return plain
end

-- How many shards are over the limit (0 when none, or no limit). A shard whose
-- delete is still on its way to the server reads locked and no longer counts, so
-- quick clicks never go under the limit.
function Junk.ExtraShards()
    local limit = Junk.ShardLimit()
    if not limit then return 0 end
    return math.max(0, #Junk.ShardSlots() - limit)
end

-- Deletes one extra shard. The game deletes one item per click, so this only
-- runs from the button's click: the slot is checked again right before, and the
-- cursor must hold a shard before it's deleted. Returns 1 when one went.
function Junk.DeleteShards()
    if ns.Items.InCombat() or ns.Items.CursorBusy() then return 0 end
    if type(C_Container.PickupContainerItem) ~= "function" or type(DeleteCursorItem) ~= "function" then return 0 end
    if Junk.ExtraShards() <= 0 then return 0 end
    for _, at in ipairs(Junk.ShardSlots()) do
        local ok, info = pcall(C_Container.GetContainerItemInfo, at.bag, at.slot)
        if ok and type(info) == "table" and info.itemID == Junk.SHARD and not info.isLocked then
            C_Container.PickupContainerItem(at.bag, at.slot)
            local kind, id = GetCursorInfo()
            if kind ~= "item" or id ~= Junk.SHARD then
                if type(ClearCursor) == "function" then ClearCursor() end
                return 0
            end
            DeleteCursorItem()
            return 1
        end
    end
    return 0
end

local selling = false

local money = DUI.MoneyString

Junk.SETTLE = 1              -- seconds the bag waits at most for the last sales to leave it

-- While the bag is open a sold item's slot keeps its place, so nothing slides
-- under the cursor mid-sale. Once the whole sale has left the bag (the server
-- answers each sale a moment later), the spots close up in one glide. f is the
-- window the items left (the bag when not given).
local function closeUp(sold, since, f)
    if GetTime() - since < Junk.SETTLE then
        for _, item in ipairs(sold) do
            local ok, info = pcall(C_Container.GetContainerItemInfo, item.bag, item.slot)
            if ok and type(info) == "table" and info.hyperlink == item.link then
                C_Timer.After(Junk.STEP, function() closeUp(sold, since, f) end)
                return
            end
        end
    end
    f = f or ns.window
    if f and ns.Window then ns.Window.EaseRelayout(f) end
end
Junk.CloseUp = closeUp

-- Sells the list one at a time and prints the total at the end (say(count,
-- total) instead, when given). done() runs once the selling stops.
function Junk.Sell(list, say, done)
    if selling or #list == 0 then
        if done then done() end
        return
    end
    selling = true
    local i, total, sold = 0, 0, {}
    local function finish()
        selling = false
        if #sold > 0 then closeUp(sold, GetTime()) end
        if done then done() end
    end
    local function step()
        if not Junk.vendorOpen then return finish() end
        i = i + 1
        local item = list[i]
        if not item then
            local count = #sold
            if count > 0 and say then
                say(count, total)
            elseif count > 0 then
                DUI.Print(count == 1 and string.format(L["Sold 1 junk item for %s."], money(total))
                    or string.format(L["Sold %d junk items for %s."], count, money(total)))
            end
            return finish()
        end
        -- Is the same item still there (not moved or locked since)?
        local ok, info = pcall(C_Container.GetContainerItemInfo, item.bag, item.slot)
        if ok and info and not info.isLocked and info.hyperlink == item.link then
            DUI.SafeCall(C_Container.UseContainerItem, item.bag, item.slot)
            sold[#sold + 1] = item
            total = total + item.value
        end
        C_Timer.After(Junk.STEP, step)
    end
    step()
end

-- The window's Sell junk button: the same sale as the automatic one.
function Junk.SellNow()
    if not Junk.vendorOpen or (InCombatLockdown and InCombatLockdown()) then return end
    Junk.Sell(Junk.Items())
end

local function refreshButton()
    if ns.window and ns.Window then ns.Window.UpdateSell(ns.window) end
end

function Junk.OnVendor()
    Junk.vendorOpen = true
    if ns.Setting("sellJunk") ~= true then return end
    if InCombatLockdown and InCombatLockdown() then return end
    Junk.Sell(Junk.Items())
end

-- Walking away from a vendor: the spots the open bag kept for sold items close
-- up. Right-click sales, and sales Daylight UI didn't start (the game's own
-- vendor button, another vendor addon), hold them only while the vendor is open.
function Junk.Fold()
    local f = ns.window
    if f and f:IsShown() and f.stale and not f.sorting and ns.Window then ns.Window.EaseRelayout(f) end
end

-- For the NPC window's Sell junk button. True when a locked gray item means
-- selling item by item here; false leaves it to the game's own sale.
function DUI.SellJunkAroundLocks()
    local list, kept = Junk.Grays()
    if kept then
        Junk.Sell(list)
    elseif #list > 0 then
        -- The game sells them all at once; the bag closes up once they've gone.
        local since = GetTime()
        C_Timer.After(Junk.STEP, function() closeUp(list, since) end)
    end
    return kept
end

-- The game vendor window's sell-all button is disabled while it would sell a
-- locked item. The rest was already sold here when the vendor opened.
function Junk.GameButton()
    local b = _G.MerchantSellAllJunkButton
    if type(b) == "table" and b.SetEnabled and select(2, Junk.Grays()) then b:SetEnabled(false) end
end

-- Items marked as junk say so in their tooltip with the game's junk coin:
-- "Junk, sold at the next vendor" while auto-sell is on, otherwise just "Junk".
-- Plain item IDs only; a secret one is skipped.
Junk.TIP_ICON = "|A:bags-junkcoin:14:14|a "

function Junk.TipText(itemID)
    if type(itemID) ~= "number" or isSecret(itemID) then return nil end
    if not ns.Categories.IsMarkedJunk(itemID) then return nil end
    if ns.ItemTree.Keeps({ itemID = itemID }) then return Junk.TIP_ICON .. L["Junk, but ItemTree says to keep it, so it isn't sold"] end
    return Junk.TIP_ICON .. (ns.Setting("sellJunk") == true and L["Junk, sold at the next vendor"] or L["Junk"])
end

-- "Cheapest junk: 3s" while the tooltip's owner is the marked slot.
function Junk.CheapText(owner)
    local f = ns.window
    if not (f and owner and owner == f.cheapest and type(f.cheapValue) == "number") then return nil end
    return string.format(L["Cheapest junk: %s"], DUI.Widgets.Money(f.cheapValue))
end

function Junk.OnTip(tip, data)
    if tip ~= GameTooltip or type(data) ~= "table" then return end
    local c = DUI.Style.INK.LABEL
    local cheap = Junk.CheapText(tip.GetOwner and tip:GetOwner())
    if cheap then tip:AddLine(cheap, c[1], c[2], c[3]) end
    local text = Junk.TipText(data.id)
    if not text then
        if cheap and tip.Show and tip:IsShown() then tip:Show() end
        return
    end
    tip:AddLine(text, c[1], c[2], c[3])
    -- Refit to the new line, but only if the tooltip is already showing (same as GiverTips.lua).
    if tip.Show and tip:IsShown() then tip:Show() end
end

local tipHooked = false

function Junk.Register()
    if type(MerchantFrame_UpdateMerchantInfo) == "function" then
        hooksecurefunc("MerchantFrame_UpdateMerchantInfo", Junk.GameButton)
    end
    local TDP, types = TooltipDataProcessor, Enum and Enum.TooltipDataType
    if not tipHooked and type(TDP) == "table" and type(TDP.AddTooltipPostCall) == "function" and types and types.Item then
        tipHooked = true
        TDP.AddTooltipPostCall(types.Item, function(tip, data) DUI.SafeCall(Junk.OnTip, tip, data) end)
    end
    DUI.RegisterEvent("MERCHANT_SHOW", function() Junk.OnVendor(); refreshButton() end)
    DUI.RegisterEvent("MERCHANT_CLOSED", function() Junk.vendorOpen = false; refreshButton(); Junk.Fold() end)
    -- Joining or leaving a raid switches which shard limit counts.
    DUI.RegisterEvent("GROUP_ROSTER_UPDATE", function()
        if ns.window and ns.Window and Junk.IsWarlock() then ns.Window.UpdateShards(ns.window) end
    end)
end
