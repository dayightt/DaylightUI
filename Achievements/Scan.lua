-- One slow walk over every achievement of a list, for what no single call answers: the
-- ones closest to done, the points earned this month, the days of the last 30 and the
-- newest earned. There are over six thousand, so it takes a small slice of each frame, only
-- while the window is open, and rests in a fight. What it found stays until it is old.
--
-- Scan.Of(kind) -> { close = { { a, p } }, points, days = { [day] = n }, newest = { a } }
-- or nil before the first walk ends.

local _, DUI = ...
DUI.Achievements = DUI.Achievements or {}
local ns = DUI.Achievements

local Scan = {}
ns.Scan = Scan

Scan.SLICE = 2          -- ms of each frame at most
Scan.CLOSE = 100        -- how many "almost there" are kept
Scan.NEWEST = 30
Scan.DAYS = 30
Scan.OLD = 300          -- seconds until it is walked again
Scan.MOVED = 30         -- the same once steps moved on, which any kill can do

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
    local day = Scan.DayOf(a)
    if not day then return end
    local today, now = Scan.Today()
    if day > today - Scan.DAYS then r.days[day] = (r.days[day] or 0) + 1 end
    local year = a.year < 1000 and a.year + 2000 or a.year
    if year == now.year and a.month == now.month then r.points = r.points + a.points end
    r.newest[#r.newest + 1] = a
end

local function tidy(r)
    table.sort(r.newest, newer)
    for i = #r.newest, Scan.NEWEST + 1, -1 do r.newest[i] = nil end
    table.sort(r.close, closer)
    for i = #r.close, Scan.CLOSE + 1, -1 do r.close[i] = nil end
end

local function begin(kind)
    local cats = {}
    local _, by = ns.Data.Tree(kind)
    for id in pairs(by) do cats[#cats + 1] = id end
    table.sort(cats)
    walk = { kind = kind, cats = cats, c = 1, i = 0, r = { close = {}, days = {}, newest = {}, points = 0 } }
end

local function look(w, a, cat)
    if a.warband or a.mine then
        earned(w.r, a)
        -- Only the newest are kept, so the list is cut now and then.
        if #w.r.newest > 400 then tidy(w.r) end
        return
    end
    if ns.Data.NO_TOTAL[cat] then return end
    local p = ns.Data.Progress(a.id)
    if p and p.share >= ns.Data.CLOSE_MIN and p.share < 1 then w.r.close[#w.r.close + 1] = { a = a, p = p } end
end

local function step()
    local w = walk
    local cat = w.cats[w.c]
    if not cat then
        tidy(w.r)
        w.r.at = GetTime()
        found[w.kind], walk = w.r, nil
        ns.Window.Refresh("scan")
        return false
    end
    if w.i == 0 then w.total = ns.Data.call(GetCategoryNumAchievements, cat) or 0 end
    w.i = w.i + 1
    if w.i > w.total then
        w.c, w.i = w.c + 1, 0
        return true
    end
    local a = ns.Data.At(cat, w.i)
    if a then look(w, a, cat) end
    return true
end

local driver            -- Scan.driver, made at the first walk
local function tick()
    if InCombatLockdown() then return end
    local t0 = debugprofilestop()
    repeat
        if not step() then driver:Hide() return end
    until debugprofilestop() - t0 > Scan.SLICE
end

-- The window shows kind's list: walk it, unless what's known is fresh enough.
function Scan.Want(kind)
    local r = found[kind]
    if walk and walk.kind == kind then driver:Show() return end
    if r and GetTime() - r.at < (r.stale and Scan.MOVED or Scan.OLD) then return end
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
    local r = a and found[a.guild and "guild" or "mine"]
    if not r then return end
    for i = #r.close, 1, -1 do if r.close[i].a.id == id then table.remove(r.close, i) end end
    for _, old in ipairs(r.newest) do if old.id == id then return end end
    earned(r, a)
    tidy(r)
end
-- Steps moved on: the next opening walks again.
function Scan.Moved() for _, r in pairs(found) do r.stale = true end end
function Scan.Forget() found, walk = {}, nil end
