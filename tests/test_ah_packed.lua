local AHW = require("ahworld")
local stub = require("stub")

-- Saved auction prices are one short text per item instead of two tables. Players
-- arrive with the old tables, from any earlier version, and may go back and forth.
local DAY, NOW = 86400, 1700000000
local R = "US-PvE"
local today = math.floor(NOW / DAY)

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

-- prices: the saved table as it was on disk.
local function load(prices, game)
    return AHW.Mog({ ah = {}, game = game, prices = prices, before = function()
        stub.SetTime(NOW)
        _G.GetServerTime = function() return NOW end
    end })
end

local function frames(n) for _ = 1, n or 60 do AHW.Frame() end end
local function data() return DaylightUIAuctionDB.rulesets[R] end

-- Every shape an earlier version could have saved: 1 to 14 days, gaps, suffixes.
local function oldItems(n)
    local items = {}
    for i = 1, n do
        local l = {}
        for d = 14 - i % 14, 14 do
            if (i + d) % 3 ~= 0 or d == 14 then
                l[#l + 1] = today - 14 + d
                l[#l + 1] = 100 + (i * 7919 + d * 104729) % 99999999
            end
        end
        local key = i % 5 == 0 and (i .. ":-" .. (i % 40 + 1)) or tostring(i)
        items[key] = { l = l, m = l[#l] + i % 3, t = NOW - i, q = i % 200 }
    end
    return items
end

-- Whether the store answers for each item just what its old tables say.
local function same(M, items, when)
    for key, was in pairs(items) do
        T.deq(M.Store.Seen(R, key), { min = was.m, t = was.t, q = was.q }, when .. ": seen " .. key)
        T.eq(M.Store.Min(R, key), was.m, when)
        T.eq(M.Store.SeenAt(R, key), was.t, when)
        T.eq(M.Store.Qty(R, key), was.q, when)
        T.deq(M.Store.Lows(R, key), was.l, when .. ": lows " .. key)
        T.eq(M.Store.Market(R, key, NOW), M.Market.Value(was.l, today), when)
        T.eq(M.Store.Prior(R, key, NOW), M.Market.Value(was.l, today, true), when)
    end
end

for _, game in ipairs({ "forever", "retail" }) do
    T.test("packed prices (" .. game .. "): an old save is packed over frames, and every answer stays the same", function()
        local items = oldItems(1500)
        local M = load({ rulesets = { [R] = { items = copy(items), full = 5, last = NOW } } }, game == "retail" and "retail" or nil)
        frames(1)
        T.truthy(next(data().items) ~= nil, "not all in one frame")
        T.truthy(next(data().packed) ~= nil, "but begun")
        same(M, items, "halfway")
        frames()
        T.isnil(data().items, "the old tables are gone")
        for key, v in pairs(data().packed) do T.eq(type(v), "string", key) end
        T.eq(T.count(data().packed), 1500)
        same(M, items, "after")
        T.eq(M.Store.Count(R), 1200, "items known: the suffixed ones not counted")
        T.eq(data().full, 5); T.eq(M.Store.LastAt(R), NOW)
        -- And read back from disk at the next login.
        M = load(copy(DaylightUIAuctionDB), game == "retail" and "retail" or nil)
        frames()
        same(M, items, "next login")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

T.test("packed prices: logging out halfway loses nothing", function()
    local items = oldItems(1500)
    load({ rulesets = { [R] = { items = copy(items) } } })
    frames(2)
    T.truthy(next(data().items) ~= nil and next(data().packed) ~= nil, "set up: half and half")
    local M = load(copy(DaylightUIAuctionDB))
    frames()
    T.isnil(data().items)
    same(M, items, "after")
    T.eq(M.Store.Count(R), 1200)
end)

T.test("packed prices: an older version leaves them alone, and coming back puts both together", function()
    local items = oldItems(20)
    load({ rulesets = { [R] = { items = copy(items) } } })
    frames()
    local disk = copy(DaylightUIAuctionDB)
    -- The older version knows only items: it starts a list of its own.
    disk.rulesets[R].items = {
        ["1"] = { l = { today - 1, 40, today, 30 }, m = 35, t = NOW + 60, q = 9 },       -- newer, a lower day
        ["2"] = { l = { today, 999999999 }, m = 999999999, t = NOW - 5000, q = 1 },      -- older than the packed one
        ["777"] = { l = { today, 12 }, m = 12, t = NOW, q = 3 },                         -- only there
    }
    local M = load(disk)
    T.eq(M.Store.Min(R, "1"), 35, "the newest sighting, before it's put together too")
    T.eq(M.Store.Min(R, "2"), items["2"].m)
    frames()
    T.isnil(data().items)
    T.deq(M.Store.Seen(R, "1"), { min = 35, t = NOW + 60, q = 9 })
    T.eq(M.Store.Lows(R, "1")[#M.Store.Lows(R, "1")], 30, "the day's lower price")
    T.deq(M.Store.Seen(R, "2"), { min = items["2"].m, t = items["2"].t, q = items["2"].q })
    T.deq(M.Store.Lows(R, "2"), items["2"].l)
    T.eq(M.Store.Min(R, "777"), 12)
    items["1"], items["2"] = nil, nil
    same(M, items, "the rest untouched")
    T.eq(M.Store.Count(R), 17, "sixteen and the new one")
end)

T.test("packed prices: sightings, a clear and stale items while the old ones are packed", function()
    local items = oldItems(1500)
    items.stale = { l = { today - 90, 5 }, m = 5, t = NOW - 90 * DAY, q = 1 }
    items.broken = { m = 5 }
    items.worse = 7
    local M = load({ rulesets = { [R] = { items = copy(items) } } })
    frames(1)
    local n = M.Store.Count(R)
    for _, key in ipairs({ "1", "2", "1499", "1498" }) do
        T.eq(M.Store.Record(R, key, 50, 8, NOW + 5), true)
        T.deq(M.Store.Seen(R, key), { min = 50, t = NOW + 5, q = 8 })
        local want = copy(items[key].l)
        M.Market.AddLow(want, today, 50)
        T.deq(M.Store.Lows(R, key), want, "its days kept: " .. key)
    end
    T.eq(M.Store.Count(R), n, "none of them new")
    M.Store.Record(R, "new", 10, 1, NOW)
    T.eq(M.Store.Count(R), n + 1)
    frames()
    T.eq(M.Store.Min(R, "1499"), 50)
    T.isnil(M.Store.Seen(R, "stale")); T.isnil(M.Store.Seen(R, "broken")); T.isnil(M.Store.Seen(R, "worse"))
    T.eq(M.Store.Count(R), 1201)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    -- Cleared halfway: nothing comes back.
    M = load({ rulesets = { [R] = { items = copy(items) } } })
    frames(1)
    M.Store.Clear(R)
    M.Store.Record(R, "5", 70, 1, NOW)
    frames()
    T.eq(M.Store.Count(R), 1)
    T.isnil(M.Store.Min(R, "1"))
    T.eq(M.Store.Min(R, "5"), 70)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("packed prices: a list handed out isn't changed by the next read", function()
    local M = load({})
    M.Store.Record(R, "1", 100, 1, NOW)
    M.Store.Record(R, "2", 200, 1, NOW)
    local lows = M.Store.Lows(R, "1")
    M.Store.Market(R, "2", NOW)
    T.deq(lows, { today, 100 })
end)

T.test("packed prices: the search box still finds items from an old save", function()
    local M = load({ rulesets = { [R] = { items = oldItems(20) } } })
    local function keys()
        local out = M.Store.Keys(R)
        table.sort(out)
        return #out
    end
    T.eq(keys(), 16, "before")
    frames()
    T.eq(keys(), 16, "and after")
end)
