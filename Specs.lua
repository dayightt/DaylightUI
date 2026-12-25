-- A player's talent spec on Forever, where the game has no call for it: an
-- inspect reads their talents, and the tree with the most points is their spec.
-- Answers are remembered until you log out.
--
-- The game holds one inspect at a time and the server drops requests that come
-- too fast. So everything that wants a spec goes through the one queue here: it
-- keeps clear of anyone else's request, and never asks in a fight or while the
-- player is inspecting someone.
--
--   Specs.Of(unit), Specs.ByGUID(guid)  what's known: { spec, top, points, level }
--   Specs.Listen(key, on)               keep the answers that come in
--   Specs.Use(key, on)                  the same, and look up your target, your
--                                       group and the players around you
--   Specs.Want(unit, guid, unitOf)      look this one up first (the mouse's)
--   Specs.Asking(guid)                  the answer is on its way, so worth a short wait
--   "SpecKnown" (guid)                  fired when one gets known or changes
--
-- On retail nothing here runs: the client tells specs by itself.

local _, DUI = ...
local isSecret = DUI.IsSecret

local Specs = {}
DUI.Specs = Specs

Specs.DWELL = 0.9    -- how long someone is wanted before asking
Specs.GAP = 2        -- seconds after anyone's last request
Specs.WAIT = 5       -- an answer later than this isn't coming
Specs.TRIES = 3
Specs.REST = 30      -- then this long before trying the same player again
Specs.FAR = 10       -- a target or party member too far away is looked at again
Specs.FRESH = 600    -- an answer older than this is asked for again
Specs.OWN_FRESH = 2  -- your own talents are read again after this
Specs.LEVEL_AT = 1.5 -- their items land a moment after the answer
Specs.KEEP = 300     -- players remembered

-- What differs from those for some. A target is asked about at once: you are
-- looking at them. Everyone else near you comes last and one at a time, so they
-- are known by the time you click them. They get one try before a rest, and an
-- answer keeps longer.
Specs.TARGET = { dwell = 0, gap = 0.2, urgent = true }
Specs.HOLD = 1.5    -- no answer by then: likely none is coming
Specs.SCAN = { dwell = 0, gap = 2.5, tries = 1, wait = 2.5, fresh = 3600, scan = true }
Specs.SCAN_LEVEL = 10              -- talents start here
Specs.BURST, Specs.BURST_IN = 6, 10 -- never more requests than this in so many seconds

Specs.UNITS = { "target", "party1", "party2", "party3", "party4" }

-- Who there is a unit for besides those: the mouse's, the raid, and everyone
-- whose name plate shows. The game has no way to ask about anyone else.
local NEARBY = { "mouseover" }
for i = 1, 40 do NEARBY[#NEARBY + 1] = "raid" .. i end
for i = 1, 40 do NEARBY[#NEARBY + 1] = "nameplate" .. i end

local known, count = {}, 0  -- guid -> { spec, points, top, level, at }
local failed = {}           -- guid -> { tries, rest }
local own = { at = -1000 }
local first                 -- wanted before the rest: { guid, since, unitOf }
local listeners, users = {}, {}
local changedAt = 0         -- when the party last changed
local targetAt = 0          -- and the target
local recent = {}           -- when the last few requests went out
local lastAny = -1000       -- when anyone last asked for an inspect
local observed              -- the guid it was for
local observedUnit
local pendingUntil = 0      -- our own request is out until then
local pendingScan = false   -- and it was only for someone nearby
local pendingGuid           -- who that was
local askedGuid, askedAt = nil, 0  -- whose answer is on its way, and since when
local mine, hooked = false, false
local timerAt, timerID = nil, 0

local function plain(v)
    if isSecret(v) then return nil end
    return v
end

function Specs.GUID(unit)
    local guid = plain(UnitGUID(unit))
    return type(guid) == "string" and guid or nil
end
local guidOf = Specs.GUID

function Specs.IsYou(unit) return plain(UnitIsUnit(unit, "player")) == true end

local function listening() return next(listeners) ~= nil or next(users) ~= nil end

-- ---------------------------------------------------------------------
-- Reading and remembering
-- ---------------------------------------------------------------------

-- The points in a talent config's trees, into data. Nothing spent (a low
-- level player) leaves data with no points.
local function read(data, configID, unit)
    data.points, data.top, data.spec = nil, nil, nil
    local TD = DUI.Book and DUI.Book.TalentData
    local talents = TD and configID and TD.Read(configID, nil, unit)
    if not talents then return false end
    if talents.spent <= 0 then return true end
    local points, best, top = {}, 0, nil
    for i, tree in ipairs(talents.trees) do
        points[i] = tree.spent
        if tree.spent > best then
            best, top = tree.spent, i
        elseif tree.spent == best then
            top = nil
        end
    end
    data.points, data.top = points, top
    local name = top and plain(talents.trees[top].name)
    if type(name) == "string" and name ~= "" then data.spec = name end
    return true
end

local function entry(guid)
    local e = known[guid]
    if e then return e, false end
    if count >= Specs.KEEP then
        local oldest
        for g, x in pairs(known) do
            if not oldest or x.at < known[oldest].at then oldest = g end
        end
        known[oldest] = nil
        count = count - 1
    end
    e = {}
    known[guid] = e
    count = count + 1
    return e, true
end

local function readOwn()
    own.at = GetTime()
    local TD = DUI.Book and DUI.Book.TalentData
    read(own, TD and TD.ConfigID(), "player")
end

function Specs.ByGUID(guid)
    if DUI.IS_RETAIL or isSecret(guid) or type(guid) ~= "string" then return nil end
    if guid == guidOf("player") then
        if GetTime() - own.at >= Specs.OWN_FRESH then readOwn() end
        return own
    end
    return known[guid]
end

-- What's known of a unit, or nil. Your own is read from your talents.
function Specs.Of(unit)
    if DUI.IS_RETAIL then return nil end
    return Specs.ByGUID(Specs.IsYou(unit) and guidOf("player") or guidOf(unit))
end

-- ---------------------------------------------------------------------
-- Asking
-- ---------------------------------------------------------------------

-- The player is looking at an inspect, or waiting for theirs to open. The
-- game's window opens itself on any answer for the player it was last asked
-- to show, so that player is never asked about here.
local function inspecting(guid)
    local f = _G.InspectFrame
    if type(f) == "table" then
        if f:IsShown() then return true end
        local unit = f.unit
        if isSecret(unit) then return true end
        if type(unit) == "string" and guidOf(unit) == guid then return true end
    end
    local book = _G.PlayerSpellsFrame
    if type(book) == "table" and book:IsShown() and type(book.IsInspecting) == "function" then
        local on = book:IsInspecting()
        if isSecret(on) or on then return true end
    end
    return false
end

local step

-- One timer at a time: an earlier need replaces a later one.
local function arm(delay)
    local at = GetTime() + math.max(delay, 0.05)
    if timerAt and timerAt <= at then return end
    timerAt, timerID = at, timerID + 1
    local id = timerID
    C_Timer.After(at - GetTime(), function()
        if id ~= timerID then return end
        timerAt = nil
        DUI.SafeCall(step)
    end)
end

-- When this player may be asked about: a time, or nil when there's no need.
local NORMAL = {}
local function due(guid, since, how)
    how = how or NORMAL
    local e = known[guid]
    if e and GetTime() - e.at < (how.fresh or Specs.FRESH) then return nil end
    local at = math.max(since + (how.dwell or Specs.DWELL), lastAny + (how.gap or Specs.GAP))
    -- A target doesn't wait for the answer about someone nearby.
    if not (how.urgent and pendingScan and pendingGuid ~= guid) then at = math.max(at, pendingUntil) end
    if #recent >= Specs.BURST then at = math.max(at, recent[#recent - Specs.BURST + 1] + Specs.BURST_IN) end
    local f = failed[guid]
    if f and f.tries >= (how.tries or Specs.TRIES) then
        f.rest = f.rest or math.max(GetTime(), pendingUntil) + Specs.REST
        if GetTime() >= f.rest then failed[guid] = nil else at = math.max(at, f.rest) end
    end
    return at
end

-- Asks now if it can. Returns how long until it's worth another look, and
-- whether the request went out.
local function try(unit, guid, since, far, how)
    how = how or NORMAL
    local at = due(guid, since, how)
    if not at then return nil end
    local now = GetTime()
    if at > now then return at - now end
    if inspecting(guid) then return Specs.GAP end
    if plain(CanInspect(unit)) ~= true then return far end
    local f = failed[guid] or { tries = 0 }
    failed[guid] = f
    f.tries = f.tries + 1
    pendingUntil = now + (how.wait or Specs.WAIT)
    pendingScan = how.scan == true
    pendingGuid, askedGuid, askedAt = guid, guid, now
    mine = true
    NotifyInspect(unit)
    mine = false
    return how.wait or Specs.WAIT, true
end

local function player(unit)
    return plain(UnitExists(unit)) == true and plain(UnitIsPlayer(unit)) == true and not Specs.IsYou(unit)
end

-- Only the first try: someone who didn't answer isn't waited for again.
function Specs.Asking(guid)
    if isSecret(guid) or guid == nil or guid ~= askedGuid or known[guid] then return false end
    local f = failed[guid]
    return GetTime() - askedAt < Specs.HOLD and (f == nil or f.tries == 1)
end

-- Someone old enough to have talents. A skull (-1) is.
local function scannable(unit)
    if not player(unit) then return false end
    local level = plain(UnitLevel(unit))
    return type(level) == "number" and (level >= Specs.SCAN_LEVEL or level < 0)
end

step = function()
    if InCombatLockdown() then
        first = nil
        return
    end
    local now = GetTime()
    local wants = next(users) ~= nil
    if wants and player("target") then
        local guid, wait, asked = guidOf("target"), nil, nil
        if guid then wait, asked = try("target", guid, targetAt, Specs.FAR, Specs.TARGET) end
        if wait then arm(wait) end
        -- Up in a moment, after someone else's request.
        if wait and not asked and not failed[guid] and wait <= Specs.TARGET.gap and plain(CanInspect("target")) == true then
            askedGuid, askedAt = guid, now
        end
        if asked or wait and now < targetAt + Specs.TARGET.dwell then return end
    end
    if first then
        -- Moved on: the next time starts over.
        local unit = first.unitOf(first.guid)
        local wait, asked
        if unit then wait, asked = try(unit, first.guid, first.since, Specs.GAP) end
        if not wait then
            first = nil
        else
            arm(wait)
            -- The others wait while this one is about to be asked about.
            if asked or now < first.since + Specs.DWELL then return end
        end
    end
    if not wants then return end
    for _, unit in ipairs(Specs.UNITS) do
        if unit ~= "target" and player(unit) then
            local guid = guidOf(unit)
            local wait, asked
            if guid then wait, asked = try(unit, guid, changedAt, Specs.FAR) end
            if wait then arm(wait) end
            if asked then return end
        end
    end
    for _, unit in ipairs(NEARBY) do
        if scannable(unit) then
            local guid = guidOf(unit)
            local wait, asked
            if guid then wait, asked = try(unit, guid, 0, Specs.FAR, Specs.SCAN) end
            if wait then arm(wait) end
            if asked then return end
        end
    end
end

-- Every request, whoever made it: when, and who the next answer is for.
local function noted(unit)
    lastAny = GetTime()
    recent[#recent + 1] = lastAny
    if #recent > Specs.BURST then table.remove(recent, 1) end
    observed = not isSecret(unit) and type(unit) == "string" and guidOf(unit) or nil
    observedUnit = observed and unit or nil
    if not mine then pendingUntil = 0 end
end

local function able()
    return not DUI.IS_RETAIL and type(NotifyInspect) == "function" and type(CanInspect) == "function"
end

-- Put on once something wants specs, so nobody else's request is missed.
local function watch()
    if hooked or not listening() then return end
    hooked = true
    hooksecurefunc("NotifyInspect", noted)
end

function Specs.Listen(key, on)
    if not able() then return end
    listeners[key] = on and true or nil
    watch()
end

function Specs.Use(key, on)
    if not able() then return end
    local was = users[key]
    users[key] = on and true or nil
    watch()
    if on and not was then
        changedAt = GetTime()
        arm(Specs.TARGET.dwell)
    end
end

-- unitOf(guid) gives the unit to ask with, or nil once they aren't wanted.
function Specs.Want(unit, guid, unitOf)
    if not able() or not listening() or InCombatLockdown() then return end
    if plain(UnitIsPlayer(unit)) ~= true or Specs.IsYou(unit) then return end
    if not due(guid, 0) then return end
    if not first or first.guid ~= guid then first = { guid = guid, since = GetTime(), unitOf = unitOf } end
    arm(Specs.DWELL)
end

-- ---------------------------------------------------------------------
-- The answer
-- ---------------------------------------------------------------------

local function unitFor(guid)
    local unit = first and first.guid == guid and first.unitOf(guid)
    if unit then return unit end
    if guidOf("mouseover") == guid then return "mouseover" end
    for _, u in ipairs(Specs.UNITS) do
        if guidOf(u) == guid then return u end
    end
    if observedUnit and guidOf(observedUnit) == guid then return observedUnit end
    return nil
end

local function readLevel(e, guid)
    local unit = unitFor(guid)
    local get = C_PaperDollInfo and C_PaperDollInfo.GetInspectItemLevel
    local v = unit and type(get) == "function" and plain(get(unit)) or nil
    if type(v) ~= "number" or v <= 0 then return false end
    v = math.floor(v)
    if e.level == v then return false end
    e.level = v
    return true
end

local function same(a, b)
    if a == nil or b == nil then return a == b end
    for i = 1, math.max(#a, #b) do
        if a[i] ~= b[i] then return false end
    end
    return true
end

local function answered(guid)
    if not listening() or isSecret(guid) or type(guid) ~= "string" then return end
    -- The game keeps one answer: it is the last asked player's, nobody else's.
    if observed ~= guid or guid == guidOf("player") then return end
    pendingUntil = 0
    if type(C_Traits) ~= "table" or (C_Traits.HasValidInspectData and plain(C_Traits.HasValidInspectData()) ~= true) then return end
    local consts = Constants and Constants.TraitConsts
    local fresh = {}
    if not read(fresh, consts and consts.INSPECT_TRAIT_CONFIG_ID or -1) then return end
    local e, new = entry(guid)
    local changed = new or not same(e.points, fresh.points)
    e.points, e.top, e.spec, e.at = fresh.points, fresh.top, fresh.spec, GetTime()
    failed[guid] = nil
    if readLevel(e, guid) then changed = true end
    C_Timer.After(Specs.LEVEL_AT, function()
        if observed == guid and known[guid] == e and readLevel(e, guid) then DUI.Fire("SpecKnown", guid) end
    end)
    if changed then DUI.Fire("SpecKnown", guid) end
    -- On to the next of the party, once the gap is over.
    if next(users) ~= nil then arm(Specs.GAP) end
end

if DUI.IS_RETAIL then return end

DUI.RegisterEvent("INSPECT_READY", function(_, guid) answered(guid) end)

DUI.RegisterEvent("PLAYER_TARGET_CHANGED", function()
    if next(users) == nil then return end
    targetAt = GetTime()
    DUI.SafeCall(step)
end)

-- Someone new in sight. Most plates are mobs: those are out right here.
local function seen(unit)
    if next(users) == nil or InCombatLockdown() or not scannable(unit) then return end
    local guid = guidOf(unit)
    local at = guid and due(guid, 0, Specs.SCAN)
    if at then arm(at - GetTime()) end
end
DUI.RegisterEvent("NAME_PLATE_UNIT_ADDED", function(_, unit) if type(plain(unit)) == "string" then seen(unit) end end)
DUI.RegisterEvent("UPDATE_MOUSEOVER_UNIT", function() seen("mouseover") end)

for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }) do
    DUI.RegisterEvent(event, function()
        if next(users) == nil then return end
        changedAt = GetTime()
        arm(Specs.DWELL)
    end)
end

for _, event in ipairs({ "TRAIT_CONFIG_UPDATED", "ACTIVE_TALENT_GROUP_CHANGED" }) do
    DUI.RegisterEvent(event, function()
        if not listening() then return end
        local before = own.points
        readOwn()
        local guid = guidOf("player")
        if guid and not same(before, own.points) then DUI.Fire("SpecKnown", guid) end
    end)
end
