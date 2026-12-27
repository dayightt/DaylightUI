-- One slow walk over every achievement of a list, for what no single call answers: the
-- ones closest to done, the points earned this month, the days of the last 30 and the
-- newest earned. There are over six thousand, so it takes a small slice of each frame, only
-- while the window is open, and rests in a fight. What it found stays until it is old.
-- The earned ones go first: they are few, quick to read, and fill most of the first page.
--
-- Scan.Of(kind) -> { close = { { a, p } }, points, days = { [day] = n }, newest = { a } }
-- or nil before the earned ones are in. Until a new walk ends, close is the last one's, kept
-- over a logout too; the very first time it is the closest seen so far, nil before any.

local _, DUI = ...
DUI.Achievements = DUI.Achievements or {}
local ns = DUI.Achievements

local Scan = {}
ns.Scan = Scan

Scan.SLICE = 5          -- ms of each frame at most
Scan.CALM = 2           -- the same with the last list to look at meanwhile
Scan.TELL = 0.5         -- seconds between two looks at the closest so far
Scan.START = 12         -- how many of the last list are read at once, on opening
Scan.CLOSE = 100        -- how many "almost there" are kept
Scan.NEWEST = 30
Scan.DAYS = 30
Scan.OLD = 3600         -- seconds until it is walked again
Scan.MOVED = 900        -- the same once steps moved on, which any kill can do

local found = {}        -- by kind
local walk              -- the walk going on

function Scan.Of(kind) return found[kind] end
function Scan.Busy() return walk ~= nil end

-- Days are counted from noon, so a clock change never moves one.
local function dayOf(year, month, day)
    if year < 1000 then year = year + 2000 end   -- the game gives the year without its century
    return math.floor(time({ year = year, month = month, day = day, hour = 12 }) / 86400)
end
function Scan.Today()
    local now = date("*t")
    return dayOf(now.year, now.month, now.day), now
end
function Scan.DayOf(a)
    if not (a.year and a.month and a.day) then return nil end
    return dayOf(a.year, a.month, a.day)
end

local function newer(a, b)
    local x, y = ns.Data.When(a), ns.Data.When(b)
    if x ~= y then return x > y end
    return a.id > b.id
end

local function closer(x, y)
    if x.p.share ~= y.p.share then return x.p.share > y.p.share end
    local lx, ly = x.p.need - x.p.have, y.p.need - y.p.have
    if lx ~= ly then return lx < ly end
    return x.a.id < y.a.id
end

-- One earned achievement into the days, the month and the newest.
local function earned(r, a)
    if r.got[a.id] then return end
    r.got[a.id] = true
    local day = Scan.DayOf(a)
    if not day then return end
    local today, now = Scan.Today()
    if day > today - Scan.DAYS then r.days[day] = (r.days[day] or 0) + 1 end
    local year = a.year < 1000 and a.year + 2000 or a.year
    if year == now.year and a.month == now.month then r.points = r.points + a.points end
    r.newest[#r.newest + 1] = a
end

local function cut(list, order, most)
    table.sort(list, order)
    for i = #list, most + 1, -1 do list[i] = nil end
end

-- The last list of this character, by id: a start to show while a new one is made.
local function saved()
    local c = DUI.DB.Character()
    c.closeAchievements = c.closeAchievements or {}
    return c.closeAchievements
end
local function remember(kind, close)
    local ids = {}
    for i, x in ipairs(close) do ids[i] = x.a.id end
    saved()[kind] = ids
end
local function remembered(kind)
    local out = {}
    for _, id in ipairs(saved()[kind] or {}) do
        if #out == Scan.START then break end
        local a = ns.Data.Info(id)
        local p = a and not a.done and ns.Data.Progress(id)
        if p then out[#out + 1] = { a = a, p = p } end
    end
    cut(out, closer, Scan.CLOSE)
    return #out > 0 and out or nil
end

local function begin(kind)
    local cats = {}
    local _, by = ns.Data.Tree(kind)
    for id in pairs(by) do cats[#cats + 1] = id end
    table.sort(cats)
    local r = { days = {}, newest = {}, points = 0, got = {} }
    r.close = found[kind] and found[kind].close or remembered(kind)
    walk = { kind = kind, cats = cats, c = 1, i = 0, r = r, close = {}, least = ns.Data.CLOSE_MIN, done = {},
        known = r.close ~= nil, told = 0 }
    if not found[kind] and r.close then found[kind] = { days = {}, newest = {}, got = {}, close = r.close } end
end

local function look(w, a, cat)
    if a.warband or a.mine then
        earned(w.r, a)
        -- Only the newest are kept, so the list is cut now and then.
        if #w.r.newest > 400 then cut(w.r.newest, newer, Scan.NEWEST) end
        return
    end
    if ns.Data.NO_TOTAL[cat] then return end
    local p = ns.Data.Progress(a.id, w.least)
    if not (p and p.share >= w.least and p.share < 1) then return end
    w.close[#w.close + 1] = { a = a, p = p }
    w.more = true
    -- With the list full, the last one on it is what the next has to beat.
    if #w.close >= 2 * Scan.CLOSE then
        cut(w.close, closer, Scan.CLOSE)
        w.least = w.close[Scan.CLOSE].p.share
    end
end

local function step()
    local w = walk
    local cat = w.cats[w.c]
    if not cat then
        cut(w.r.newest, newer, Scan.NEWEST)
        found[w.kind] = w.r
        ns.Window.Refresh("scan")
        if not w.rest then
            w.rest, w.c, w.i = true, 1, 0
            return true
        end
        cut(w.close, closer, Scan.CLOSE)
        w.r.close, w.r.at, w.r.stale, walk = w.close, GetTime(), nil, nil
        remember(w.kind, w.close)
        return false
    end
    if w.i == 0 then
        -- The game lists a category's earned ones first.
        local total, done = ns.Data.call(GetCategoryNumAchievements, cat)
        if w.rest then w.i, w.total = w.done[cat] or 0, total or 0
        else w.done[cat], w.total = done or 0, done or 0 end
    end
    w.i = w.i + 1
    if w.i > w.total then
        w.c, w.i = w.c + 1, 0
        return true
    end
    local a = ns.Data.At(cat, w.i)
    if a then look(w, a, cat) end
    return true
end

-- Nothing known from before: the closest so far, now and then, instead of a wait.
local function tell(w)
    local now = GetTime()
    if w.known or not (w.rest and w.more) or now - w.told < Scan.TELL then return end
    w.told, w.more = now, false
    cut(w.close, closer, 2 * Scan.CLOSE)
    local so = {}
    for i = 1, math.min(#w.close, Scan.CLOSE) do so[i] = w.close[i] end
    w.r.close = so
    ns.Window.Refresh("scan")
end

local driver            -- Scan.driver, made at the first walk
local function tick()
    if InCombatLockdown() then return end
    local t0, slice = debugprofilestop(), walk.known and math.min(Scan.CALM, Scan.SLICE) or Scan.SLICE
    repeat
        if not step() then driver:Hide() return end
    until debugprofilestop() - t0 > slice
    tell(walk)
end

-- The window shows kind's list: walk it, unless what's known is fresh enough.
function Scan.Want(kind)
    local r = found[kind]
    if walk and walk.kind == kind then driver:Show() return end
    if r and r.at and GetTime() - r.at < (r.stale and Scan.MOVED or Scan.OLD) then return end
    if not driver then
        driver = CreateFrame("Frame")
        driver:Hide()
        driver:SetScript("OnUpdate", tick)
        Scan.driver = driver
    end
    begin(kind)
    driver:Show()
end
-- The window closed: the rest waits for the next time.
function Scan.Rest() if driver then driver:Hide() end end

-- Earned just now: into what's known, without walking again.
function Scan.Earned(id)
    local a = ns.Data.Info(id)
    if not a then return end
    local kind = a.guild and "guild" or "mine"
    local r = found[kind]
    if walk and walk.kind == kind and walk.r ~= r then earned(walk.r, a) end
    if not r then return end
    for i = #(r.close or {}), 1, -1 do if r.close[i].a.id == id then table.remove(r.close, i) end end
    if not r.points then return end
    earned(r, a)
    cut(r.newest, newer, Scan.NEWEST)
end
-- Steps moved on: the next opening walks again.
function Scan.Moved() for _, r in pairs(found) do r.stale = true end end
function Scan.Forget() found, walk = {}, nil end
