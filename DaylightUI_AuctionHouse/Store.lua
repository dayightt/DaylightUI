-- Store: what has been seen on the Auction House, per ruleset.
-- Saved per ruleset key (ns.Ruleset.Key(), through ns.DB.RulesetData):
--   { packed = { [key] = "t;m;q;day;low;day;low..." },
--     full = time of the last full scan, asked = when one was last asked
--     of the game, offered = true, n = how many items it knows (Count:
--     plain keys only),
--     last = the newest sighting's time (LastAt) }
-- t = when the item was last seen, m = the lowest unit buyout then, q = how
-- many were for sale, then the daily lows (Market.AddLow). One text per item:
-- a full scan knows tens of thousands, and two tables each took far more memory.
-- Versions up to 3.5.2 saved items = { [key] = { l = lows, m, t, q } } instead.
-- Those are read as they are until the login walk has packed them all. An older
-- version put back on doesn't know `packed`, leaves it alone and starts a new
-- `items`; the walk puts the two together. With no ruleset key nothing is
-- stored. Reads never make entries.
-- Store fires nothing: ns.Scan tells the rest once per batch.

local _, ns = ...

local Store = {}
ns.Store = Store

local DB, Market = ns.DB, ns.Market
Store.STALE_DAYS = 60   -- an item not seen for this many days is dropped
-- The player's pick from the options, STALE_DAYS until the settings are read.
function Store.KeepDays()
    local v = ns.Setting and ns.Setting("keepDays")
    return type(v) == "number" and v >= 1 and v or Store.STALE_DAYS
end
local function staleAfter() return Store.KeepDays() * 86400 end
Store.TRIM_SLICE = 2000          -- items the login trim looks at a frame (a compare each)
Store.PACK_SLICE = 250           -- old items it packs a frame

local added = 0   -- new keys recorded so far: a walk across frames starts again after one

-- The ruleset's table for reading, nil when it has none (a read makes no
-- entry).
local function peek(rkey)
    if rkey == nil then return nil end
    local prices = DB.Prices()
    local rulesets = prices and prices.rulesets
    local data = type(rulesets) == "table" and rulesets[rkey]
    return type(data) == "table" and data or nil
end

-- A plain key ("2589"), not a suffixed one ("7429:-15"): every suffixed
-- sighting is also recorded under its plain key, so items are counted by these.
local function plain(key)
    return type(key) ~= "string" or not key:find(":", 1, true)
end

-- The one item read last, unpacked: { t, m, q, l }. Its tables are used again for
-- the next one, so a price read makes none. viewOf = the text it came from.
local view, viewOf = { l = {} }, nil
local function unpackItem(text)
    if viewOf == text then return view end
    viewOf = nil
    local lows, n = view.l, 0
    wipe(lows)
    for number in text:gmatch("[^;]+") do
        n = n + 1
        local v = tonumber(number)
        if n == 1 then view.t = v elseif n == 2 then view.m = v elseif n == 3 then view.q = v
        else lows[n - 3] = v end
    end
    viewOf = text
    return view
end

local parts = {}
local function packItem(t, m, q, lows)
    wipe(parts)
    parts[1], parts[2], parts[3] = t, m, q
    for i = 1, #lows do parts[i + 3] = lows[i] end
    return table.concat(parts, ";")
end

local function seenAt(text) return tonumber(text:match("^[^;]+")) end

-- What is saved under a key: its packed text and its old table, either can be nil.
local function saved(data, key)
    if not data or key == nil then return nil end
    local packed, items = data.packed, data.items
    local text, old = type(packed) == "table" and packed[key], type(items) == "table" and items[key]
    return type(text) == "string" and text or nil, type(old) == "table" and old or nil
end

-- An old table packed, together with the text already there: every day's lower
-- price, and the newer of the two sightings.
local function merged(text, old)
    local t, m, q, lows = old.t, old.m, old.q or 0, {}
    for i = 1, type(old.l) == "table" and #old.l or 0, 2 do
        if type(old.l[i]) == "number" and type(old.l[i + 1]) == "number" then
            Market.AddLow(lows, old.l[i], old.l[i + 1])
        end
    end
    if text then
        local item = unpackItem(text)
        for i = 1, #item.l, 2 do Market.AddLow(lows, item.l[i], item.l[i + 1]) end
        if not t or item.t >= t then t, m, q = item.t, item.m, item.q end
    end
    return packItem(t, m, q, lows)
end

-- An item to read, nil when never seen. Good until the next read.
local function itemOf(rkey, key)
    local text, old = saved(peek(rkey), key)
    if not text then return old end
    if old and type(old.t) == "number" and type(old.m) == "number" then text = merged(text, old) end
    return unpackItem(text)
end

-- Notes that `qty` of `key` were for sale at `at`, the cheapest at `unit`
-- (copper per unit). Adds to the item's daily lows; what was last seen is
-- replaced unless this sighting is older than the one stored. False when
-- nothing was stored (no ruleset, or a record that makes no sense).
-- Moves on every change to the stored prices, so a reader can keep an answer
-- until it does (the tooltip's price lines).
Store.version = 0

function Store.Record(rkey, key, unit, qty, at)
    if rkey == nil or key == nil then return false end
    if type(unit) ~= "number" or unit < 1 or type(at) ~= "number" then return false end
    unit = math.floor(unit)
    local data = DB.RulesetData(rkey)
    local text, old = saved(data, key)
    if not text then
        -- before the new key goes in: an old uncounted table is counted as it was
        local n = Store.Count(rkey)
        if type(data.packed) ~= "table" then data.packed = {} end
        added = added + 1
        data.n = (plain(key) and not old) and n + 1 or n
    end
    if old then
        -- An old table with no sighting still has its days.
        if type(old.t) ~= "number" or type(old.m) ~= "number" then old.t, old.m, old.q = 0, 0, 0 end
        text = merged(text, old)
        data.items[key] = nil
    end
    if type(data.last) ~= "number" or at > data.last then data.last = at end
    local item = text and unpackItem(text)
    local lows = item and item.l or {}
    viewOf = nil   -- its list changes here
    Market.AddLow(lows, Market.Day(at), unit)
    if not item or at >= item.t then
        data.packed[key] = packItem(at, unit, qty or 0, lows)
    else
        data.packed[key] = packItem(item.t, item.m, item.q, lows)
    end
    Store.version = Store.version + 1
    return true
end

-- { min, t, q } of the last sighting, nil when never seen.
function Store.Seen(rkey, key)
    local item = itemOf(rkey, key)
    if not item or item.t == nil then return nil end
    return { min = item.m, t = item.t, q = item.q }
end

-- When the item was last seen, nil when never. Like Min it makes no table
-- (Seen does): the tooltip reads it on every fill.
function Store.SeenAt(rkey, key)
    local item = itemOf(rkey, key)
    if not item then return nil end
    return item.t
end

-- How many were for sale at that sighting, nil when never seen. Makes no table
-- (Seen does): a price source reads it once per item of a recipe list.
function Store.Qty(rkey, key)
    local item = itemOf(rkey, key)
    if not item or item.t == nil then return nil end
    return item.q
end

-- The lowest unit buyout of the last sighting, nil when never seen. Makes no
-- table (Seen does): price sources read it for every formula and tooltip.
function Store.Min(rkey, key)
    local item = itemOf(rkey, key)
    if not item or item.t == nil then return nil end
    return item.m
end

-- The plain keys of every item the ruleset knows, a new list (autocomplete).
function Store.Keys(rkey)
    local data, keys = peek(rkey), {}
    if not data then return keys end
    if type(data.packed) == "table" then
        for key in pairs(data.packed) do if plain(key) then keys[#keys + 1] = key end end
    end
    if type(data.items) == "table" then
        for key, old in pairs(data.items) do
            if type(old) == "table" and plain(key) and not saved(data, key) then keys[#keys + 1] = key end
        end
    end
    return keys
end

-- How many items the ruleset knows (the header's "items known"): its plain
-- keys (a suffixed item's sightings are under its plain key too, so its
-- suffixes would count it twice). A counter kept by Record and Trim, never
-- a walk; data saved before the counter is counted once, here.
function Store.Count(rkey)
    local data = peek(rkey)
    if not data then return 0 end
    if type(data.n) == "number" then return data.n end
    local n = #Store.Keys(rkey)
    data.n = n
    return n
end

-- When anything of the ruleset was last seen (a full scan, a search, a
-- browse), nil when never.
function Store.LastAt(rkey)
    local data = peek(rkey)
    return data and type(data.last) == "number" and data.last or nil
end

local function lowsOf(rkey, key)
    local item = itemOf(rkey, key)
    return item and type(item.l) == "table" and item.l or nil
end

-- The daily lows (Market's flat list), a new list each time, nil when never seen.
function Store.Lows(rkey, key)
    local lows = lowsOf(rkey, key)
    if not lows then return nil end
    local out = {}
    for i = 1, #lows do out[i] = lows[i] end
    return out
end

-- The market value in copper as of `now`, nil with no data.
function Store.Market(rkey, key, now)
    local lows = lowsOf(rkey, key)
    if not lows then return nil end
    return Market.Value(lows, Market.Day(now))
end

-- The market from the days before today, nil with none: Search compares a
-- row against it (today's low is the row itself).
function Store.Prior(rkey, key, now)
    if not rkey then return nil end
    local lows = lowsOf(rkey, key)
    if not lows then return nil end
    return Market.Value(lows, Market.Day(now), true)
end

-- Packs up to `budget` old items (all without one); true when none are left.
-- Ones not seen for long, or that make no sense, go instead. Returns how many went.
local function packOld(data, oldest, budget)
    local items = data.items
    if type(items) ~= "table" then return true, 0 end
    local dropped = 0
    if type(data.packed) ~= "table" then data.packed = {} end
    for key, old in pairs(items) do
        if budget then
            if budget == 0 then return false, dropped end
            budget = budget - 1
        end
        if type(old) == "table" and type(old.t) == "number" and type(old.m) == "number" and old.t >= oldest then
            data.packed[key] = merged(saved(data, key), old)
        elseif not saved(data, key) then
            dropped = dropped + 1
        end
        items[key] = nil   -- clearing a field while walking the table is allowed
    end
    data.items = nil
    return true, dropped
end

local function stale(text, oldest)
    local t = type(text) == "string" and seenAt(text)
    return not t or t < oldest
end

-- Drops the items not seen for Store.KeepDays() days; returns how many.
function Store.Trim(rkey, now)
    local data = peek(rkey)
    if not data or (type(data.items) ~= "table" and type(data.packed) ~= "table") then return 0 end
    local oldest, kept = now - staleAfter(), 0
    local _, dropped = packOld(data, oldest)
    for key, text in pairs(data.packed) do
        if stale(text, oldest) then
            data.packed[key] = nil
            dropped = dropped + 1
        elseif plain(key) then
            kept = kept + 1
        end
    end
    added = added + 1   -- keys may be new to the packed table: a walk across frames starts again
    Store.version = Store.version + dropped
    data.n = kept   -- the walk is here anyway: the counter is set from it
    return dropped
end

-- When the last full scan finished, nil when none.
function Store.FullScanAt(rkey)
    local data = peek(rkey)
    return data and data.full or nil
end

function Store.MarkFullScan(rkey, at)
    if rkey == nil then return false end
    DB.RulesetData(rkey).full = at
    return true
end

-- When a full scan was last asked of the game (ReplicateItems sent), nil
-- when never. The game's cooldown runs from the ask, not from a finished
-- scan: a scan closed or timed out part way still started it.
function Store.AskedAt(rkey)
    local data = peek(rkey)
    return data and data.asked or nil
end

function Store.MarkAsked(rkey, at)
    if rkey == nil then return false end
    DB.RulesetData(rkey).asked = at
    return true
end

-- Whether the first-visit offer (a full scan) was already made.
function Store.Offered(rkey)
    local data = peek(rkey)
    return data ~= nil and data.offered == true
end

function Store.MarkOffered(rkey)
    if rkey == nil then return false end
    DB.RulesetData(rkey).offered = true
    return true
end

-- Trims the rulesets in `list` as Trim does, from the next frame on: first the old
-- items are packed, PACK_SLICE a frame, then TRIM_SLICE are looked at a frame (tens
-- of thousands of items in one frame would hitch). A key recorded meanwhile starts
-- that ruleset's look again (a new key may move the table's insides, and the count
-- must include it); items cleared while walking are fine. PricesChanged(rkey) once
-- for each ruleset that dropped something or whose count was off (the header's count).
local function trimSliced(list, now)
    local i, cursor, kept, dropped, mark = 1, nil, 0, 0, added
    local step
    local function later() C_Timer.After(0, function() ns.SafeCall(step) end) end
    step = function()
        local budget = Store.TRIM_SLICE
        while list[i] do
            local rkey = list[i]
            local data, oldest = peek(rkey), now - staleAfter()
            if data and type(data.items) == "table" then
                local _, gone = packOld(data, oldest, Store.PACK_SLICE)
                dropped, cursor, kept = dropped + gone, nil, 0
                Store.version = Store.version + 1
                return later()
            end
            local packed = data and data.packed
            if type(packed) == "table" then
                if mark ~= added then cursor, kept, mark = nil, 0, added end   -- from the start again
                local key, text = next(packed, cursor)
                while key ~= nil and budget > 0 do
                    budget = budget - 1
                    if stale(text, oldest) then
                        packed[key] = nil   -- clearing a field while walking the table is allowed
                        dropped = dropped + 1
                        Store.version = Store.version + 1
                    elseif plain(key) then
                        kept = kept + 1
                    end
                    cursor = key
                    key, text = next(packed, cursor)
                end
                if key ~= nil then return later() end
                local off = data.n ~= nil and data.n ~= kept
                data.n = kept
                if dropped > 0 or off then ns.Fire("PricesChanged", rkey) end
            end
            i, cursor, kept, dropped = i + 1, nil, 0, 0
        end
    end
    later()
end

-- Old items go at login, in every saved ruleset (an alt on another ruleset
-- would otherwise keep its stale items until someone plays there).
ns.On("Login", function()
    local now, current = ns.Game.Now(), ns.Ruleset.Key()
    local prices = DB.Prices()
    local rulesets = type(prices) == "table" and prices.rulesets
    local list = {}
    if type(rulesets) ~= "table" then
        list[1] = current
    else
        for rkey in pairs(rulesets) do list[#list + 1] = rkey end
    end
    if list[1] then trimSliced(list, now) end
end)

-- Forgets a ruleset's prices (items, their count, the last sighting, the
-- last full scan), so the next scan fills them again. The scan offer and the
-- server's cooldown stay.
function Store.Clear(rkey)
    local data = peek(rkey)
    if not data then return true end
    data.packed, data.items, data.n, data.last, data.full = nil, nil, nil, nil, nil
    Store.version = Store.version + 1
    added = added + 1   -- a walk across frames (the login trim) starts again
    return true
end
