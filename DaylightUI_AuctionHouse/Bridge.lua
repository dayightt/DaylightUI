-- The prices this addon knows, handed to the rest of Daylight UI through
-- DaylightUI.AuctionPrices (the profession window works out profits with
-- them). Set at login unless DaylightMogul owns the Auction House; with this
-- addon switched off it's never set, and the profession window shows no
-- profit. "AuctionPricesChanged" tells the rest when prices move.

local _, ns = ...

local Bridge = {}
ns.Bridge = Bridge

-- The Auction House's share of a sale (the Sell tab's guess).
Bridge.CUT = ns.SellPage and ns.SellPage.CUT or 0.05

-- What one sells for at the Auction House, then when it was last seen; nil
-- when never seen. A price seen in the last few hours (a scan before going to
-- craft) is what the market is now, so it wins; an older one is only a guess,
-- so the usual price over the last days is used instead. Hours rather than
-- the calendar day: the day turns over in the middle of an evening's play.
Bridge.FRESH = 12 * 3600

function Bridge.Item(itemID)
    local rkey = ns.Ruleset.Key()
    local key = rkey and ns.Items.Key(itemID)
    if not key then return nil end
    local now = ns.Game.Now()
    local seen = ns.Store.SeenAt(rkey, key)
    local fresh = seen and now - seen < Bridge.FRESH
    local price = (fresh and ns.Store.Min(rkey, key))
        or ns.Store.Market(rkey, key, now) or ns.Store.Min(rkey, key)
    if not price then return nil end
    return price, ns.Store.SeenAt(rkey, key)
end

-- The same sighting, with how many were for sale: price, seen at, quantity.
-- Price sources outside Daylight UI read this one (a route planner needs the
-- stock as well as the price); nil when the item was never seen.
function Bridge.Offer(itemID)
    local price, at = Bridge.Item(itemID)
    if not price then return nil end
    local rkey = ns.Ruleset.Key()
    local key = rkey and ns.Items.Key(itemID)
    return price, at, key and ns.Store.Qty(rkey, key) or nil
end

-- When anything was last seen at the Auction House: a price source has to say
-- how old its numbers are. Nil before the first scan.
function Bridge.ScannedAt()
    local rkey = ns.Ruleset.Key()
    return rkey and ns.Store.LastAt(rkey) or nil
end

-- What a vendor sells one for, as last seen at a merchant.
function Bridge.Vendor(itemID) return ns.Vendor.Price(itemID) end

-- How long ago a time it gave was, in a few words ("2 h").
function Bridge.Ago(at) return ns.Ago(type(at) == "number" and ns.Game.Now() - at or nil) end

-- What the item tooltip's Auction line shows: the newest sighting's lowest
-- buyout however old (Item switches to the usual price after FRESH), when it
-- was seen, and whether the player has the price lines on. The switch answers
-- even for an item never seen.
function Bridge.Shown(itemID)
    local on = not (ns.Setting and ns.Setting("tooltip") == false)
    local rkey = ns.Ruleset.Key()
    local key, _, unplaced
    if rkey then key, _, unplaced = ns.Items.Key(itemID) end
    local price = key and not unplaced and ns.Store.Min(rkey, key) or nil
    if not price then return nil, nil, on end
    return price, ns.Store.SeenAt(rkey, key), on
end

-- What the Auction House answered when the item was last searched this visit:
-- the lowest price, how many were up, and when. Nil when it wasn't searched
-- since the Auction House opened.
function Bridge.Last(itemID)
    if not ns.Search then return nil end
    local rows, _, age = ns.Search.Last(itemID)
    if type(rows) ~= "table" then return nil end
    local low, qty = nil, 0
    for _, r in ipairs(rows) do
        if type(r.unit) == "number" and (not low or r.unit < low) then low = r.unit end
        qty = qty + (tonumber(r.qty) or 0)
    end
    if not low then return nil end
    return low, qty, ns.Game.Now() - math.floor((age or 0) + 0.5)
end

-- Searches the Auction House for each item, one at a time behind everything
-- else waiting there. callback(itemID, price, quantity, reason) runs once per
-- item: price nil and a reason when no price came ("closed", "timeout",
-- "uncached"...). Only the first page is read: results come cheapest first.
-- False and "closed" while the Auction House is shut.
function Bridge.Request(ids, callback)
    if type(ids) == "number" then ids = { ids } end
    if type(ids) ~= "table" or not ns.Search then return false, "error" end
    if not ns.AH.IsOpen() then return false, "closed" end
    local asked = {}
    for _, id in ipairs(ids) do
        if type(id) == "number" and id > 0 and id == math.floor(id) and not asked[id] then
            asked[id] = true
            ns.Search.Item(id, function(_, reason)
                if type(callback) ~= "function" then return end
                local price, qty = Bridge.Last(id)
                DaylightUI.SafeCall(callback, id, price, qty, not price and (reason or "none") or nil)
            end, { pages = 1 })
        end
    end
    return true
end

-- A bind-on-pickup item can never be sold.
function Bridge.Soulbound(itemID) return ns.Items.Soulbound(itemID) end

function Bridge.Publish()
    if ns.mogul then return end
    DaylightUI.AuctionPrices = Bridge
    DaylightUI.Fire("AuctionPricesChanged")
end

ns.On("PricesChanged", function() DaylightUI.Fire("AuctionPricesChanged") end)
