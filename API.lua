-- The public API other addons build on (DaylightUI.API; Plugins.lua creates
-- the table and handles which version a plugin needs). Find Daylight UI's frames, hear
-- when they're created, change unit, go away or get restyled, and read
-- settings.
--
-- Frame kinds (fixed): "unit" (player, target, targettarget, pet, focus,
-- focustarget, pettarget), "party", "raid", "partypet", "nameplate", "actionbutton".
-- List rows in Daylight UI's windows (1.2): "shoptile" (the vendor's shelf, unit =
-- "buy:<index>" or "buyback:<index>", see API.ShopItem) and "craftrow" (the
-- profession window's recipe lines, unit = the recipe id). 1.4: "platecast",
-- a nameplate's cast bar (unit = its plate's). 1.5: "actionbar", the action
-- bars' holders (unit = the bar's key: "main", "bar2"... "stance", "pet").
-- 1.6: "meterrow", a damage meter window's row (unit = "<window>:<place>").
-- 1.13: "rollcard", a loot roll's card (unit = the game's roll id).
-- 1.31, item rows and tiles in Daylight UI's windows (Report.Shelf):
-- "auctionrow" (unit = "buy:<price key>" or "mine:<auction id>", see
-- API.AuctionItem), "mailrow" (unit = the letter's index), "mailitem" (unit =
-- "<letter>:<attachment>"), "senditem" (unit = the send slot), "questitem"
-- (unit = "<quest id>:<type>:<index>", see API.QuestItem) and "craftresult"
-- (the picked recipe's result, unit = the recipe id).
-- 1.19, painted only (no unit): "window" (the window kit's), "gamewindow"
-- (the game's windows the Skins module dresses), "aura" (buff and debuff
-- icons, locked while auras are secret: Report.Lockable), "chat", "infopanel",
-- "datatext", "xpbar", "combattext".
-- Frame events, args (kind, frame, unit, isPreview): FrameMade,
-- FrameUnitChanged, FrameRemoved, FrameStyled. A frame that changes unit (a
-- pooled plate) first gets FrameRemoved for the old one. Preview frames (test
-- mode, options samples) get the events too, with isPreview, but are never
-- returned by lookups. Other events passed on from the core: StyleChanged,
-- SettingChanged (scope, path, value), TestModeChanged, UnlockChanged, Login.
-- The profession window's own (1.2, Report.Event): CraftShown, CraftHidden,
-- CraftProfessionChanged (skillLine), CraftRecipeSelected (recipeID),
-- CraftStarted (recipeID, count), CraftMade (recipeID, done, count),
-- CraftStopped (recipeID, done, count).
--
-- Daylight UI's frames call the reporters below (DUI.APIReport: Made, Unit, Back, Gone,
-- Occupant, Styled), each behind Report.Wants where it costs anything, so
-- with nobody listening a report is just a table read. They're internal and
-- not part of DaylightUI.API (another addon could break the lookups through
-- them). Modules reach the core only through the global DaylightUI, so
-- DaylightUI.APIReport is reachable from outside too. It's internal by
-- promise (never documented, and a test keeps it off the API), not by being
-- hidden.
-- Handlers run through SafeCallAs under their owner's name.

local ADDON_NAME, DUI = ...
local L = DUI.L

local API = DUI.API
local Report = {}
DUI.APIReport = Report

-- Who is changing settings right now (1.26), handed to plugins with
-- SettingChanged: "player" (a row of the options window), "plugin:<name>",
-- "hold" (a plugin's setting held for a while, or given back), or nil.
local source
local function sourceDone(ok, ...)
    source = nil
    if ok then return ... end
end
-- Runs fn with src as the source. Inside another one, the outer one stays:
-- a plugin saving through an options row is still the plugin.
function DUI.WithSource(src, fn, ...)
    if source ~= nil then return fn(...) end
    source = src
    return sourceDone(DUI.SafeReturn(fn, ...))
end
function Report.Source() return source end

local FRAME_EVENTS = { FrameMade = true, FrameUnitChanged = true, FrameRemoved = true, FrameStyled = true,
    FrameThreat = true }
local PASSED_ON = { "StyleChanged", "SettingChanged", "TestModeChanged", "UnlockChanged", "Login",
    -- 1.7
    "AfkScreenShown", "AfkScreenHidden",
    -- 1.23
    "ChatTabsChanged", "CampfireShown", "CampfireHidden", "SetupShown", "SetupClosed",
    -- 1.26 (chat)
    "ChatUnreadChanged", "ChatChannelChanged", "ChatWhispersChanged" }
local passedOn = {}
for _, name in ipairs(PASSED_ON) do passedOn[name] = true end
-- The only events Daylight UI's windows may send (Report.Event).
local OWN_EVENTS = { CraftShown = true, CraftHidden = true, CraftProfessionChanged = true,
    CraftRecipeSelected = true, CraftStarted = true, CraftMade = true, CraftStopped = true,
    -- The damage meter's (1.6).
    MeterFightStarted = true, MeterFightEnded = true, MeterReset = true,
    -- The Cooldown Manager's (1.7): spellID, piece key.
    CooldownReady = true, CooldownStarted = true,
    -- 1.14: spellID, piece key (CooldownProc adds true or false).
    CooldownUsable = true, CooldownProc = true, CooldownBuffUp = true, CooldownBuffDown = true,
    -- The tooltips' look switched (1.12): "rich" or "simple".
    TooltipStyleChanged = true,
    -- Proc Alerts' (1.16): key, stacks (ProcHidden: key).
    ProcShown = true, ProcRenewed = true, ProcHidden = true,
    -- The XP orbs' (1.17): amount, kind, x, y, known (XPOrbsLanded: amount).
    XPGained = true, XPOrbsLanded = true }

local lists = {} -- event -> array of listeners { fn, owner, event, dead }
local counts = {} -- event -> listeners still alive
local firing = {} -- event -> how many fires of it are running
local dirty = {} -- event -> a dead listener awaits compaction

local live = {}       -- live[kind][frame] = unit (real frames only)
local byUnit = {}     -- byUnit[kind][unit] = frame
local previews = {}   -- previews[kind][frame] = unit or false
local made = {} -- made[kind][frame] = isPreview, every frame ever made (kept after Gone)
local rowInfo = setmetatable({}, { __mode = "k" }) -- frame -> what it shows (Report.Row, Report.SetInfo)

local function str(v) return type(v) == "string" and v ~= "" and v or nil end

-- Listeners

local function compact(event)
    local list = lists[event]
    local j = 0
    for i = 1, #list do
        local e = list[i]
        if not e.dead then
            j = j + 1
            list[j] = e
        end
    end
    for i = #list, j + 1, -1 do list[i] = nil end
    dirty[event] = nil
end

-- Returns a handle, or nil (with one line in chat) for an unknown event or a
-- missing function. owner is the plugin's name, used in its errors.
function API.On(event, fn, owner)
    if DUI.Plugins.Refused() then return nil end
    if not (FRAME_EVENTS[event] or passedOn[event] or OWN_EVENTS[event]) then
        DUI.Print(string.format(L["%s: DaylightUI has no event called %s."], str(owner) or L["an addon"], tostring(event)))
        return nil
    end
    if type(fn) ~= "function" then
        DUI.Print(string.format(L["%s: %s needs a function."], str(owner) or L["an addon"], tostring(event)))
        return nil
    end
    if FRAME_EVENTS[event] and event ~= "FrameThreat" then Report.Wake() end
    local list = lists[event]
    if not list then list = {}; lists[event] = list end
    local e = { fn = fn, owner = str(owner), event = event }
    list[#list + 1] = e
    counts[event] = (counts[event] or 0) + 1
    if event == "FrameThreat" and Report.ThreatNow then Report.ThreatNow(e) end
    if event == "FrameMade" then
        -- Replays every frame made before this listener was added (buttons are built
        -- at file load) with its current unit, to this listener only, real frames
        -- then previews. Copied first since a handler may report more.
        local owner = e.owner or L["an addon"]
        local todo, n = {}, 0
        for pass = 1, 2 do
            local wantPreview = pass == 2
            for kind, m in pairs(made) do
                for frame, isPreview in pairs(m) do
                    if isPreview == wantPreview then
                        local unit
                        if isPreview then unit = (previews[kind] and previews[kind][frame]) or nil
                        else unit = live[kind] and live[kind][frame] end
                        n = n + 1
                        todo[n] = { kind, frame, unit, isPreview }
                    end
                end
            end
        end
        for i = 1, n do
            if e.dead then break end
            local t = todo[i]
            DUI.SafeCallAs(owner, fn, t[1], t[2], t[3], t[4])
        end
    end
    return e
end

local stopPainterRef -- the Paint section's stopper (defined below)

function API.Off(handle)
    if type(handle) == "table" and handle.tooltipLines == true then return Report.DropTooltipLines(handle) end
    if type(handle) == "table" and handle.chatFormatter == true then return Report.DropFormatter(handle) end
    if type(handle) == "table" and handle.shopFilter == true then
        if Report.DropShopFilter then Report.DropShopFilter(handle) end
        return
    end
    if type(handle) == "table" and handle.gameFrame == true then
        if Report.DropGameFrame then Report.DropGameFrame(handle) end
        return
    end
    if type(handle) == "table" and handle.chatPiece == true then
        if Report.DropChatPiece then Report.DropChatPiece(handle) end
        return
    end
    if type(handle) == "table" and handle.iconHold == true then
        for _, h in ipairs(handle.holds) do DUI.Widgets.IconDrop(h) end
        return
    end
    if type(handle) == "table" and handle.standIn == true then
        if Report.DropStandIn then Report.DropStandIn(handle) end
        return
    end
    if type(handle) == "table" and handle.clickCast == true then
        local cc = handle.cc
        if cc and cc.extra[handle.frame] then DUI.SafeCall(cc.DropFrame, handle.frame) end
        return
    end
    if type(handle) == "table" and handle.override == true then
        if Report.DropOverride then Report.DropOverride(handle, true) end
        return
    end
    if type(handle) == "table" and handle.painter == true then
        if stopPainterRef then stopPainterRef(handle) end
        return
    end
    if type(handle) == "table" and (handle.cooldownWatch == true or handle.procWatch == true) then
        for _, h in ipairs(handle.handles) do API.Off(h) end
        return
    end
    if type(handle) ~= "table" or handle.dead or not handle.event or not handle.fn then return end
    handle.dead = true
    local event = handle.event
    counts[event] = (counts[event] or 1) - 1
    if (firing[event] or 0) == 0 then compact(event) else dirty[event] = true end
end

function Report.Wants(event)
    return (counts[event] or 0) > 0
end

-- Notifies everyone listening to event: the listeners present when it began
-- (one added now waits for the next fire, though FrameMade's replay hands it
-- the frame in progress at once), skipping any removed since.
local function fire(event, a, b, c, d, f)
    local list = lists[event]
    if not list then return end
    local n = #list
    if n == 0 then return end
    firing[event] = (firing[event] or 0) + 1
    for i = 1, n do
        local e = list[i]
        if not e.dead then DUI.SafeCallAs(e.owner or L["an addon"], e.fn, a, b, c, d, f) end
    end
    local depth = firing[event] - 1
    firing[event] = depth
    if depth == 0 and dirty[event] then compact(event) end
end

-- Reporters (internal): the registry behind the lookups, and the events

local function bucket(tbl, kind)
    local t = tbl[kind]
    if not t then t = {}; tbl[kind] = t end
    return t
end

local function setUnit(kind, frame, unit)
    local l, u = bucket(live, kind), bucket(byUnit, kind)
    local old = l[frame]
    if old ~= nil and u[old] == frame then u[old] = nil end
    l[frame] = unit
    if unit ~= nil then u[unit] = frame end
end

function Report.Made(kind, frame, unit, isPreview)
    bucket(made, kind)[frame] = isPreview and true or false
    if isPreview then
        bucket(previews, kind)[frame] = unit or false
    elseif unit ~= nil then
        setUnit(kind, frame, unit)
    end
    fire("FrameMade", kind, frame, unit, isPreview and true or false)
    -- A frame painted before it was reported (built, then reported): plugins
    -- painting its kind apply their look now.
    if Report.Painted then Report.Painted(kind, frame, rowInfo[frame]) end
end

-- The frame lets go of its unit (a plate released, a tile cleared, a preview
-- discarded). It stays known as made, so a later Unit is only a unit change,
-- never a second FrameMade.
function Report.Gone(kind, frame, isPreview)
    if isPreview then
        local p = bucket(previews, kind)
        local old = p[frame]
        p[frame] = nil
        if old ~= nil then fire("FrameRemoved", kind, frame, old or nil, true) end
        return
    end
    local old = bucket(live, kind)[frame]
    if old == nil then return end
    setUnit(kind, frame, nil)
    fire("FrameRemoved", kind, frame, old, false)
end

-- The frame now shows unit. If it showed another, that one is removed first.
function Report.Unit(kind, frame, unit, isPreview)
    if unit == nil then return Report.Gone(kind, frame, isPreview) end
    if isPreview then
        local p = bucket(previews, kind)
        local old = p[frame]
        if old == unit then return end
        if old then fire("FrameRemoved", kind, frame, old, true) end
        p[frame] = unit
        return fire("FrameUnitChanged", kind, frame, unit, true)
    end
    local old = bucket(live, kind)[frame]
    if old == unit then return end
    if old ~= nil then
        setUnit(kind, frame, nil)
        fire("FrameRemoved", kind, frame, old, false)
    end
    setUnit(kind, frame, unit)
    fire("FrameUnitChanged", kind, frame, unit, false)
end

-- A preview shown again with no unit (the nameplate samples, created with
-- none): FrameUnitChanged with nil.
function Report.Back(kind, frame)
    local p = bucket(previews, kind)
    if p[frame] ~= nil then return end
    p[frame] = false
    fire("FrameUnitChanged", kind, frame, nil, true)
end

-- A frame that keeps its unit token for good (target, focus, found by that
-- token even when empty) has a new occupant, or none: FrameUnitChanged.
function Report.Occupant(kind, frame, unit)
    local l = live[kind]
    if not (l and l[frame] == unit) then return Report.Unit(kind, frame, unit) end
    fire("FrameUnitChanged", kind, frame, unit, false)
end

function Report.Styled(kind, frame, isPreview)
    local unit
    if isPreview then unit = (previews[kind] and previews[kind][frame]) or nil
    else unit = live[kind] and live[kind][frame] end
    fire("FrameStyled", kind, frame, unit, isPreview and true or false)
end

-- Threat and state on unit frames, party members and raid tiles (1.29), for a
-- plugin that draws the frame's edge or body itself. In a block: this file is
-- at Lua's limit of 200 locals.
do
    local function unitOf(kind, frame)
        local l, p = live[kind], previews[kind]
        return (l and l[frame]) or (p and p[frame]) or nil
    end
    -- frame -> the threat it shows now ("aggro", "warn"), kept whether or not
    -- anyone listens so a listener added mid-fight hears it.
    local shows = setmetatable({}, { __mode = "k" })
    -- FrameThreat(kind, frame, unit, level): once per change. level is what
    -- Daylight UI draws, after the frame's own Show threat switch, never the
    -- secret "is tanking" answer a boss gives.
    function Report.Threat(frame, level)
        if type(level) ~= "string" then level = nil end
        if shows[frame] == level then return end
        shows[frame] = level
        if (counts.FrameThreat or 0) == 0 then return end
        local kind = Report.KindOf(frame)
        if kind then fire("FrameThreat", kind, frame, unitOf(kind, frame), level) end
    end
    function Report.ThreatNow(e)
        local todo = {}
        for frame, level in pairs(shows) do todo[#todo + 1] = { frame, level } end
        for _, t in ipairs(todo) do
            if e.dead then break end
            local kind = Report.KindOf(t[1])
            if kind then DUI.SafeCallAs(e.owner or L["an addon"], e.fn, kind, t[1], unitOf(kind, t[1]), t[2]) end
        end
    end

    -- API.FrameState(frame): "dead", "ghost", "offline" or nil, as the frame drew it.
    local stateOf = {}
    function Report.State(kind, fn) stateOf[kind] = fn end
    function API.FrameState(frame)
        if type(frame) ~= "table" then return nil end
        local kind = Report.KindOf(frame)
        local get = kind and stateOf[kind]
        if not get then return nil end
        local state = get(frame)
        return type(state) == "string" and state or nil
    end

    -- API.FrameReach(frame): how far the frame's pieces can reach past it.
    local reachOf = {}
    function Report.Reach(kind, fn) reachOf[kind] = fn end
    function API.FrameReach(frame)
        if type(frame) ~= "table" then return nil end
        local kind = Report.KindOf(frame)
        local get = kind and reachOf[kind]
        if not get then return nil end
        -- SafeCall says only whether it worked, so the numbers come out by hand.
        local up, down, left, right
        DUI.SafeCall(function() up, down, left, right = get(frame) end)
        if type(up) ~= "number" then return nil end
        return up, down, left, right
    end
end

-- A window's event (OWN_EVENTS only; just a table read when nobody listens).
function Report.Event(event, a, b, c, d, f)
    if OWN_EVENTS[event] and (counts[event] or 0) > 0 then fire(event, a, b, c, d, f) end
end

-- Rows of a list refilled repeatedly from a pool (shop tiles, profession list
-- lines). Call Report.Row for each visible row in order, then Report.ListDone.
-- A known row is a unit change when its key moved, or a new occupant when the
-- same key now holds something else (info.id, like another shop's item at the
-- same index). A row not in this fill lets go of its key. Then FrameStyled
-- fires for each, so a plugin repaints over Daylight UI's fresh paint. info (a table or
-- nil) is what API.ShopItem returns.
local fills = {} -- kind -> { now = { [frame] = isPreview }, was = {...}, order }

function Report.Row(kind, frame, key, info, isPreview)
    isPreview = isPreview and true or false
    local f = fills[kind]
    if not f then f = { now = {}, was = {}, order = {} }; fills[kind] = f end
    f.now[frame] = isPreview
    f.order[#f.order + 1] = frame
    return Report.Holds(kind, frame, key, info, isPreview)
end

-- What a pooled row holds now: made, another unit, or a new occupant.
function Report.Holds(kind, frame, key, info, isPreview)
    local old = rowInfo[frame]
    rowInfo[frame] = info
    local m = bucket(made, kind)
    if m[frame] == nil then return Report.Made(kind, frame, key, isPreview) end
    if m[frame] ~= isPreview then
        -- A pooled row moving between the sample shop and a real one.
        Report.Gone(kind, frame, m[frame])
        m[frame] = isPreview
    end
    local cur
    if isPreview then cur = previews[kind] and previews[kind][frame] or nil
    else cur = live[kind] and live[kind][frame] end
    if cur == key and not isPreview and type(old) == "table" and type(info) == "table" and old.id ~= info.id then
        return Report.Occupant(kind, frame, key)
    end
    Report.Unit(kind, frame, key, isPreview)
end

function Report.ListDone(kind)
    local f = fills[kind]
    if not f then return end
    for frame, isPreview in pairs(f.was) do
        if f.now[frame] == nil then
            rowInfo[frame] = nil
            Report.Gone(kind, frame, isPreview)
        end
    end
    local order = f.order
    f.was, f.now, f.order = f.now, {}, {}
    if (counts.FrameStyled or 0) > 0 then
        for i = 1, #order do Report.Styled(kind, order[i], f.was[order[i]]) end
    end
    if Report.Painting and Report.Painting(kind) then
        for i = 1, #order do
            local frame = order[i]
            Report.Painted(kind, frame, rowInfo[frame])
        end
    end
end

-- What a frame shows, passed to Paint as its info (a table owned by the caller).
function Report.SetInfo(frame, info) rowInfo[frame] = info end

-- Item rows and tiles of one list in a window (1.31). Until a plugin asks for
-- them (a frame event, Paint or API.Frames), nothing is worked out on a fill;
-- the first one to ask gets what's on show. From then on it stays on.
--   spec.kind, spec.host (the list's frame: hidden, its rows let go)
--   spec.frames(put)   put(frame, unit, info, isPreview) for each one on show
--   spec.parts(frame)  its named pieces; spec.refill() fills the list again
--   shelf.Tell(fresh)  after each fill; fresh = { [frame] = true } when only
--                      some were filled (a scroll), nil = all of them
-- Several lists can share a kind, so each lets go of its own frames only.
do
    local awake, awakeAll = {}, false
    local shelves = {} -- kind -> its lists
    Report.onlyOnShow = {} -- kinds whose frames are painted only while they hold something

    function Report.Wake(kind)
        if awakeAll or (kind ~= nil and awake[kind]) then return end
        if kind ~= nil then awake[kind] = true else awakeAll = true end
        for k, list in pairs(shelves) do
            if kind == nil or k == kind then
                for _, shelf in ipairs(list) do shelf.Tell() end
            end
        end
    end

    local function gone(kind, frame)
        rowInfo[frame] = nil
        local m = made[kind]
        if m and m[frame] ~= nil then Report.Gone(kind, frame, m[frame]) end
    end

    function Report.Shelf(spec)
        local kind, host = spec.kind, spec.host
        local shelf = {}
        local told, run = {}, 0 -- frame -> whether it's been told what it holds

        function shelf.On() return awakeAll or awake[kind] == true end

        function shelf.Clear()
            if next(told) == nil then return end
            run = run + 1
            local was = told
            told = {}
            for frame in pairs(was) do gone(kind, frame) end
        end

        function shelf.Tell(fresh)
            if not shelf.On() then return end
            if not host:IsVisible() then return shelf.Clear() end
            -- A plugin's handler can make the list fill again. That fill tells
            -- everything left, so this older one stops.
            run = run + 1
            local mine = run
            local was, now, list, drop = told, {}, {}, {}
            DUI.SafeCall(spec.frames, function(frame, unit, info, isPreview)
                local keep = fresh ~= nil and was[frame] == true and not fresh[frame]
                now[frame] = keep
                if not keep then list[#list + 1] = { frame, unit, info, isPreview == true } end
            end)
            for frame in pairs(was) do
                if now[frame] == nil then drop[#drop + 1] = frame end
            end
            for _, frame in ipairs(drop) do now[frame] = false end
            told = now
            for _, frame in ipairs(drop) do
                now[frame] = nil
                gone(kind, frame)
                if run ~= mine then return end
            end
            for _, t in ipairs(list) do
                local frame = t[1]
                now[frame] = true
                Report.Holds(kind, frame, t[2], t[3], t[4])
                if run == mine and (counts.FrameStyled or 0) > 0 then Report.Styled(kind, frame, t[4]) end
                if run == mine and Report.Painting(kind) then Report.Painted(kind, frame, t[3]) end
                if run ~= mine then return end
            end
        end

        host:HookScript("OnShow", function() shelf.Tell() end)
        host:HookScript("OnHide", shelf.Clear)
        local all = shelves[kind]
        if not all then
            all = {}
            shelves[kind] = all
            Report.onlyOnShow[kind] = true
            Report.Parts(kind, spec.parts)
            Report.Repainter(kind, function()
                for _, s in ipairs(all) do
                    if s.host:IsVisible() then s.refill() end
                end
            end, true)
        end
        shelf.host, shelf.refill = host, spec.refill
        all[#all + 1] = shelf
        return shelf
    end
end

-- The list went away (its window closed), so every row lets go of its key.
function Report.ListClear(kind)
    local f = fills[kind]
    if not f then return end
    f.now, f.order = {}, {}
    Report.ListDone(kind)
end

-- Paint (1.3): a plugin's look applied to Daylight UI's frames right after each of its
-- own paints. A module that opens a kind provides its frames' named parts
-- (Report.Parts), reports when it painted one (Report.Painted), checks before
-- coloring a piece a plugin claimed (Report.Owned), and can repaint a frame
-- back to Daylight UI's look (Report.Repainter).

local partsOf = {} -- kind -> fn(frame) -> { name = region }
local infoOf = {} -- kind -> fn(frame) -> what it shows now, for a paint with none given
local repaint = {} -- kind -> fn(frame)
local painters = {} -- kind -> array of { fn, owner, owns = { part = true }, dead, painter = true }
local owners = {} -- kind -> { part -> the painter holding it }

local paintAsked -- painters requested before their kind's module loaded (below)
function Report.Parts(kind, fn)
    local had = partsOf[kind]
    partsOf[kind] = fn
    if not had and paintAsked then paintAsked(kind) end
end
-- A kind whose frames can say what they show at any time (action buttons):
-- a painter started, stopped or caught up gets that instead of nothing.
function Report.Info(kind, fn) infoOf[kind] = fn end

-- Is anyone painting kind? A module skips gathering info when nobody is.
function Report.Painting(kind) return painters[kind] ~= nil end

-- The kind a frame was made as (each frame has one kind), or nil.
function Report.KindOf(frame)
    for kind, m in pairs(made) do
        if m[frame] ~= nil then return kind end
    end
    return nil
end

-- The same calls by frame, for code that paints frames of several kinds (unit
-- frames: "unit", "party", "raid", "partypet"). Each starts with a table read
-- and stops there while no plugin paints or claims anything.
local ownedAny = 0 -- pieces claimed, across all kinds
function Report.PaintedFrame(frame, info)
    if next(painters) == nil then return end
    local kind = Report.KindOf(frame)
    if kind then Report.Painted(kind, frame, info) end
end

function Report.OwnedOn(frame, part)
    if ownedAny == 0 then return false end
    local kind = Report.KindOf(frame)
    return kind ~= nil and Report.Owned(kind, part)
end
-- whole: fn() repaints every frame of the kind at once (a list refilled),
-- otherwise fn(frame) one frame at a time.
local repaintWhole = {}
function Report.Repainter(kind, fn, whole)
    repaint[kind] = fn
    repaintWhole[kind] = whole == true or nil
end

-- The visible frames of kind, frame -> unit. Read only, never keep or change it.
function Report.Live(kind) return live[kind] end

function Report.Owned(kind, part)
    local o = owners[kind]
    return o ~= nil and o[part] ~= nil
end

local function paintOne(e, kind, frame, info)
    local get = partsOf[kind]
    if not get then return end
    local ok, parts = pcall(get, frame)
    if not ok or type(parts) ~= "table" then return end
    if info == nil and infoOf[kind] then
        local got, i = pcall(infoOf[kind], frame)
        if got then info = i end
    end
    DUI.SafeCallAs(e.owner or L["an addon"], e.fn, frame, parts, info)
end

-- Right after Daylight UI painted frame, runs every painter of its kind in the order
-- they registered. With none it's just a table read. A painter stopped while
-- its kind is being painted (by itself or another) is only marked, and the
-- list is cleaned up after the loop.
local paintingNow, paintDirty = {}, {}
local function tidy(kind)
    local list = painters[kind]
    if not list then return end
    for i = #list, 1, -1 do if list[i].dead then table.remove(list, i) end end
    if #list == 0 then painters[kind] = nil end
    paintDirty[kind] = nil
end

-- Kinds whose frames the client locks while auras are secret (its aura
-- buttons: combat, a boss, a keystone, a PvP match). Any call on them then
-- errors, so their paints wait until that lifts (DUI.AfterRestrictions).
local lockable = {}
function Report.Lockable(kind) lockable[kind] = true end

local function locked(kind) return lockable[kind] and DUI.Restricted and DUI.Restricted() end

-- Runs fn now, or once restrictions lift for a lockable kind (key: one queued run each).
local function whenOpen(kind, key, fn)
    if locked(kind) then DUI.AfterRestrictions(fn, "api-paint:" .. kind .. ":" .. key) else fn() end
end

local heldPaints = {} -- lockable kind -> { frame -> info or false } waiting for restrictions to lift
function Report.Painted(kind, frame, info)
    local list = painters[kind]
    if not list then return end
    if locked(kind) then
        local held = heldPaints[kind]
        if not held then
            held = setmetatable({}, { __mode = "k" })
            heldPaints[kind] = held
        end
        held[frame] = info or false
        DUI.AfterRestrictions(function()
            local now = heldPaints[kind]
            heldPaints[kind] = nil
            for f, i in pairs(now or {}) do Report.Painted(kind, f, i or nil) end
        end, "api-paint:" .. kind .. ":held")
        return
    end
    paintingNow[kind] = (paintingNow[kind] or 0) + 1
    for i = 1, #list do
        local e = list[i]
        if e and not e.dead then paintOne(e, kind, frame, info) end
    end
    local depth = paintingNow[kind] - 1
    paintingNow[kind] = depth
    if depth == 0 and paintDirty[kind] then tidy(kind) end
end

-- A kind several modules paint (aura buttons: the buffs and the unit frames).
-- Each hands over a frame's parts, what it shows and how to repaint it as it
-- makes it, instead of registering the kind's functions itself.
local shared = setmetatable({}, { __mode = "k" }) -- frame -> { parts, info, repaint }
function Report.MadeShared(kind, frame, parts, info, repaint)
    shared[frame] = { parts = parts, info = info, repaint = repaint }
    Report.Made(kind, frame)
end
local function openShared(kind)
    Report.Parts(kind, function(f) local s = shared[f]; return s and s.parts end)
    Report.Info(kind, function(f) local s = shared[f]; return s and s.info end)
    Report.Repainter(kind, function(f)
        local s = shared[f]
        if s and s.repaint then s.repaint(f) end
    end)
end
openShared("aura")
Report.Lockable("aura")

-- Holding something now, real or preview.
function Report.OnShow(kind, frame)
    return (live[kind] and live[kind][frame] ~= nil) or (previews[kind] and previews[kind][frame] ~= nil) or false
end

-- Every frame of kind ever made (real first, then previews), once each.
local function eachMade(kind, fn)
    local m = made[kind]
    if not m then return end
    local list = {}
    for pass = 1, 2 do
        for frame, isPreview in pairs(m) do
            if isPreview == (pass == 2) and (not Report.onlyOnShow[kind] or Report.OnShow(kind, frame)) then
                list[#list + 1] = frame
            end
        end
    end
    for _, frame in ipairs(list) do fn(frame) end
end

-- Puts Daylight UI's own look back on every frame of kind (when a claim begins or ends).
local function repaintAll(kind)
    local back = repaint[kind]
    if not back then return end
    if repaintWhole[kind] then DUI.SafeCall(back) return end
    eachMade(kind, function(frame) DUI.SafeCall(back, frame) end)
end

local function claim(kind, e)
    local o = owners[kind]
    if not o then o = {}; owners[kind] = o end
    for part in pairs(e.owns) do
        local held = o[part]
        if held and held ~= e then
            DUI.Print(string.format(L["%s and %s both want to paint the %s of %s; %s keeps it."],
                held.owner or L["an addon"], e.owner or L["an addon"], part, kind, held.owner or L["an addon"]))
        else
            o[part] = e
            ownedAny = ownedAny + 1
        end
    end
end

-- A painter stops: its pieces pass to the next painter that asked for them,
-- and every frame of the kind gets Daylight UI's own look back at once.
local function stopPainter(e)
    if e.dead then return end
    e.dead = true
    if e.owner and Report.Count then Report.Count(e.owner, "paints", e.kind, -1) end
    local kind = e.kind
    local o = owners[kind]
    if o then
        for part, held in pairs(o) do
            if held == e then
                o[part] = nil
                ownedAny = ownedAny - 1
                for _, other in ipairs(painters[kind] or {}) do
                    if not other.dead and other.owns[part] then
                        o[part] = other
                        ownedAny = ownedAny + 1
                        break
                    end
                end
            end
        end
    end
    if (paintingNow[kind] or 0) > 0 then paintDirty[kind] = true else tidy(kind) end
    whenOpen(kind, "stop", function()
        repaintAll(kind)
        -- What the others paint goes back on top of Daylight UI's look.
        for _, other in ipairs(painters[kind] or {}) do
            if not other.dead then
                eachMade(kind, function(frame) paintOne(other, kind, frame, rowInfo[frame]) end)
            end
        end
    end)
end

stopPainterRef = stopPainter

-- me.Paint(kind, fn, { owns = { "fill", ... } }) runs fn(frame, parts, info) on
-- every existing frame of kind, then after each of Daylight UI's paints. Returns a
-- handle (API.Off stops it). A kind whose module hasn't loaded yet (the
-- plugin's name sorts first) is kept and painted once its parts are known.
local function startPainter(owner, kind, fn, opts)
    if type(kind) ~= "string" or kind == "" or type(fn) ~= "function" then return nil end
    Report.Wake(kind)
    local e = { fn = fn, owner = owner, kind = kind, owns = {}, painter = true }
    if type(opts) == "table" and type(opts.owns) == "table" then
        for _, part in ipairs(opts.owns) do
            if type(part) == "string" then e.owns[part] = true end
        end
    end
    local list = painters[kind]
    if not list then list = {}; painters[kind] = list end
    list[#list + 1] = e
    claim(kind, e)
    -- A claimed piece is no longer Daylight UI's, so remove Daylight UI's look from it before the
    -- plugin paints (a gradient overlay, a vertex color).
    if partsOf[kind] then
        whenOpen(kind, tostring(e), function()
            if e.dead then return end
            if next(e.owns) then repaintAll(kind) end
            eachMade(kind, function(frame) if not e.dead then paintOne(e, kind, frame, rowInfo[frame]) end end)
        end)
    end
    if DUI.Fire then DUI.Fire("PluginsChanged") end
    return e
end

-- A kind's parts just arrived (its module loaded after the plugin asked).
-- Claims take effect and every frame made so far is painted.
paintAsked = function(kind)
    if not painters[kind] then return end
    whenOpen(kind, "parts", function()
        local list = painters[kind]
        if not list then return end
        local claims = false
        for _, e in ipairs(list) do if not e.dead and next(e.owns) then claims = true end end
        if claims then repaintAll(kind) end
        for _, e in ipairs(list) do
            if not e.dead then eachMade(kind, function(frame) paintOne(e, kind, frame, rowInfo[frame]) end) end
        end
    end)
end
Report.StartPainter = startPainter

-- The named parts of a frame of an opened kind, or nil.
function API.Parts(frame)
    if type(frame) ~= "table" then return nil end
    for kind, get in pairs(partsOf) do
        local m = made[kind]
        if m and m[frame] ~= nil then
            local ok, parts = pcall(get, frame)
            if ok and type(parts) == "table" then return parts end
            return nil
        end
    end
    return nil
end

-- Lookups (real frames only, never previews)

local function lookup(kind, unit)
    if type(unit) ~= "string" then return nil end
    local u = byUnit[kind]
    return u and u[unit] or nil
end

-- Visible now (Daylight UI's own frames, so a plain read).
local function shown(f)
    local v = f:IsVisible()
    return not DUI.IsSecret(v) and v == true
end

-- A frame of kind showing unit: the visible one first when wantShown is set
-- (a hidden header's tile can keep a stale unit), else any. byUnit holds the
-- last one reported; another with the same unit is found by walking.
local function find(kind, unit, wantShown)
    if type(unit) ~= "string" then return nil end
    local f = lookup(kind, unit)
    if f and (not wantShown or shown(f)) then return f end
    local l = live[kind]
    if not l then return nil end
    for frame, tok in pairs(l) do
        if tok == unit and frame ~= f and (not wantShown or shown(frame)) then return frame end
    end
    if not wantShown then return f end
end

-- "player" in a raid: the tile whose unit is you. UnitIsUnit is secret in a
-- PvP match or restricted map, so then only a tile that is literally "player".
local function playerTile(wantShown)
    local l = live.raid
    if not l then return nil end
    for frame, tok in pairs(l) do
        if type(tok) == "string" and (not wantShown or shown(frame)) then
            local same = UnitIsUnit("player", tok)
            if not DUI.IsSecret(same) and same then return frame end
        end
    end
end

-- LibGetFrame-style lookup: a visible raid tile for that unit, else a party
-- tile, else Daylight UI's own frame for it (player, target, focus...), else a party
-- pet. If none is visible, the same order including hidden ones.
local ORDER = { "raid", "party", "player", "unit", "partypet" }
function API.GetUnitFrame(unit)
    if type(unit) ~= "string" then return nil end
    for pass = 1, 2 do
        local wantShown = pass == 1
        for _, kind in ipairs(ORDER) do
            local f
            if kind == "player" then
                if unit == "player" then f = playerTile(wantShown) end
            else
                f = find(kind, unit, wantShown)
            end
            if f then return f end
        end
    end
end

function API.GetNameplate(unit)
    return lookup("nameplate", unit)
end

-- bar is its number (1-8) or its key in ActionBars' Bars.DEFS (same names;
-- tests/test_api_frames.lua checks they match).
local BAR_NUM = { main = 1, bar2 = 2, left = 3, right = 4, bar5 = 5, bar6 = 6, bar7 = 7, bar8 = 8 }
function API.GetActionButton(bar, i)
    if bar == nil or i == nil then return nil end
    bar = BAR_NUM[bar] or bar
    return lookup("actionbutton", tostring(bar) .. ":" .. tostring(i))
end

-- A bar's holder (1.5): its number 1-8 or any key in Bars.DEFS ("stance",
-- "pet", "possess", "totem" too).
local BAR_KEY = {}
for key, n in pairs(BAR_NUM) do BAR_KEY[n] = key end
function API.GetActionBar(bar)
    if bar == nil then return nil end
    return lookup("actionbar", BAR_KEY[bar] or tostring(bar))
end

-- What one of the bars' buttons shows and how it reads right now (1.5): the
-- same table its paint gets. Nil for anything else.
function API.ButtonInfo(button)
    local m, fn = made.actionbutton, infoOf.actionbutton
    if type(button) ~= "table" or not (m and m[button] ~= nil) or not fn then return nil end
    local ok, info = pcall(fn, button)
    return ok and info or nil
end

local function barsNs()
    local mod = DUI:GetModule("ActionBars")
    return mod and mod.enabled and mod.ns or nil
end

-- Opens the game's key binding mode on the bars (1.5), as the Action Bars
-- page's Bind keys button does. False in a fight or with the bars off.
function API.BindKeys()
    local ns = barsNs()
    if not (ns and ns.Keys and ns.Keys.OpenQuick) then return false end
    return ns.Keys.OpenQuick() == true
end

-- The Cooldown Manager's glow (1.5) on one of Daylight UI's frames: the game's
-- proc ring, easing in and out. It sits on the frame's API.Attach holder, so
-- it never fights Daylight UI's own glows. r, g, b: its color, else the accent.
function API.Glow(frame, on, r, g, b)
    local ns = barsNs()
    local Fx = ns and ns.CdmEffects
    if not (Fx and Fx.SetGlow) then return false end
    local h = API.Attach(frame)
    if not h then return false end
    local c = type(r) == "number" and type(g) == "number" and type(b) == "number" and { r, g, b } or nil
    Fx.SetGlow(h, on == true, c)
    return true
end

-- The damage meter (1.6). Window ids are the Meters page's: "main" (the
-- panel's meter), "threat", and "w<n>" for the player's own windows.
local function panelNs()
    local mod = DUI:GetModule("InfoPanel")
    return mod and mod.enabled and mod.ns or nil
end

-- The XP orbs (1.17): the player's orb settings { on, size, flight, color },
-- nil while the info panel is off.
function API.XPOrbs()
    local ns = panelNs()
    return ns and ns.XPOrbs and ns.XPOrbs.Settings() or nil
end

function API.MeterWindows()
    local ns = panelNs()
    local out = {}
    if not (ns and ns.Windows) then return out end
    for _, e in ipairs(ns.Windows.List()) do
        out[#out + 1] = { id = e.id, kind = e.kind or "meter", name = ns.Windows.Name(e),
                          mode = type(e.cfg) == "table" and e.cfg.mode or nil, path = e.path }
    end
    return out
end

function API.GetMeterWindow(id)
    local ns = panelNs()
    if not ns or type(id) ~= "string" then return nil end
    local h = ns.MeterFrame and ns.MeterFrame.hosts[id]
    if h and not h.dead then return h.frame end
    if id == "main" and ns.Meter then return ns.Meter.Area() end
end

-- What a meter window shows now, in its order: { rank, name, class, amount,
-- perSecond, isMine, guid, mode, window, sample } each. Names and amounts can
-- be secret in a fight. Nil for a window that isn't a meter.
function API.MeterRows(id)
    local ns = panelNs()
    if not (ns and ns.Meter) then return nil end
    return ns.Meter.Read(type(id) == "string" and id or "main")
end

function API.MeterModes()
    local ns = panelNs()
    local out = {}
    if not (ns and ns.Meter) then return out end
    for _, md in ipairs(ns.Meter.MODES) do
        out[#out + 1] = { key = md.key, name = L[md.name], group = md.group }
    end
    return out
end

-- Switches a meter window to another mode ("damage", "dps", "healing"...),
-- as its header's menu does. True when it did.
function API.SetMeterMode(id, mode)
    local ns = panelNs()
    if not (ns and ns.Meter and ns.Windows) or type(id) ~= "string" then return false end
    local known = false
    for _, md in ipairs(ns.Meter.MODES) do if md.key == mode then known = true end end
    local e = known and ns.Windows.Get(nil, id)
    if not (e and (e.kind or "meter") == "meter" and e.path) then return false end
    DUI:Set("InfoPanel", e.path .. ".mode", mode)
    return true
end

-- Clears every fight, as the meter's reset button does (without asking).
function API.ResetMeters()
    local ns = panelNs()
    if not (ns and ns.Meter) then return false end
    ns.Meter.ResetAll()
    return true
end

-- Opens the breakdown window (spells, targets, deaths) for the player at
-- rank in a meter window, as a click on their row does.
function API.OpenMeterBreakdown(id, rank)
    local ns = panelNs()
    local m = ns and ns.Meter and ns.Meter.ViewOf(type(id) == "string" and id or "main")
    if not (m and ns.BreakdownWindow and type(rank) == "number") then return false end
    local sources = m.Sources()
    local src = type(sources) == "table" and sources[rank]
    if not src then return false end
    ns.BreakdownWindow.Open(m, src)
    return true
end

-- The meter's fights (1.25), as its fight menu offers them: Overall, the
-- current fight, then each earlier one. picked = the one it shows now.
local function meterView(ns, id)
    return ns and ns.Meter and ns.Meter.ViewOf(type(id) == "string" and id or "main")
end
function API.MeterFights(id)
    local m = meterView(panelNs(), id)
    if not (m and m.FightChoices) or m.Mode().threat then return {} end
    local cfg = m.Config() or {}
    local out = {}
    for i, c in ipairs(m.FightChoices()) do
        out[i] = { key = c.key, text = c.text, fight = c.fight, session = c.session,
                   picked = (c.fight ~= nil and c.fight == m.fight)
                       or (c.fight == nil and m.fight == nil and c.session == cfg.session) }
    end
    return out
end

-- Shows a fight from MeterFights by its key, as a pick from the menu does.
function API.PickMeterFight(id, key)
    local m = meterView(panelNs(), id)
    if not (m and m.FightChoices and m.PickFight and str(key)) or m.Mode().threat then return false end
    for _, c in ipairs(m.FightChoices()) do
        if c.key == key then
            m.PickFight(c)
            return true
        end
    end
    return false
end

-- A meter or fight summary window on "current" or "overall".
function API.SetMeterSession(id, session)
    local ns = panelNs()
    if not (ns and ns.Windows and type(id) == "string") then return false end
    if session ~= "current" and session ~= "overall" then return false end
    local e = ns.Windows.Get(nil, id)
    local kind = e and (e.kind or "meter")
    if not (kind == "meter" or kind == "summary") then return false end
    local m = kind == "meter" and meterView(ns, id)
    if m and m.PickFight and not m.Mode().threat then
        m.PickFight({ session = session })
    else
        DUI:Set("InfoPanel", e.path .. ".session", session)
    end
    return true
end

-- Opens the report window for the player at rank, as Shift-click on their
-- row does. The player picks where it goes and sends it.
function API.ReportMeterPlayer(id, rank)
    local ns = panelNs()
    local m = meterView(ns, id)
    if not (m and ns.Report and type(rank) == "number") or m.Mode().threat then return false end
    local sources = m.Sources()
    local src = type(sources) == "table" and sources[rank]
    if type(src) ~= "table" then return false end
    local R = ns.Report
    -- Toggle shuts the window when it's open for the same window: open it
    -- fresh instead.
    if R.frame and R.frame:IsShown() and R.meter == m then R.meter = nil end
    R.Toggle(m, nil, src)
    return true
end

-- What a new window can start as: { key, label, kind }.
function API.MeterPresets()
    local ns = panelNs()
    local out = {}
    if not (ns and ns.Windows) then return out end
    for _, p in ipairs(ns.Windows.PRESETS) do out[#out + 1] = { key = p.key, label = L[p.label], kind = p.kind } end
    return out
end

-- The player's own windows: added from a preset (its id, or nil at the most
-- there can be), removed, renamed and moved up (-1) or down (1) their list,
-- each saved as the player's own click on the Meters page would be. The
-- panel's meter and the threat meter can't be removed or moved.
function API.AddMeterWindow(preset)
    local ns = panelNs()
    if not (ns and ns.Windows and str(preset)) then return nil end
    return ns.Windows.Add(preset)
end
function API.RemoveMeterWindow(id)
    local ns = panelNs()
    if not (ns and ns.Windows and str(id)) then return false end
    return ns.Windows.Remove(id) == true
end
function API.RenameMeterWindow(id, name)
    local ns = panelNs()
    if not (ns and ns.Windows and str(id) and type(name) == "string") then return false end
    return ns.Windows.Rename(id, name) == true
end
function API.MoveMeterWindow(id, delta)
    local ns = panelNs()
    if not (ns and ns.Windows and str(id)) or (delta ~= -1 and delta ~= 1) then return false end
    return ns.Windows.Move(id, delta) == true
end

-- A player's breakdown as data (1.25), what the breakdown window shows for
-- the player at rank: { key, spells, targets, deaths, why }. A list that
-- can't be read now is nil, and why.<list> says "wait" when it comes after
-- the fight. Every list is a copy; amounts and names may be secret in a fight.
local function copyRows(list)
    if type(list) ~= "table" then return nil end
    local out = {}
    for i, row in ipairs(list) do
        local c = {}
        for k, val in pairs(row) do c[k] = val end
        out[i] = c
    end
    return out
end
function API.MeterBreakdown(id, rank)
    local ns = panelNs()
    local m = ns and ns.Meter and ns.Meter.ViewOf(type(id) == "string" and id or "main")
    if not (m and ns.Breakdown and ns.DeathLog and type(rank) == "number") or m.Mode().threat then return nil end
    local sources = m.Sources()
    local src = type(sources) == "table" and sources[rank]
    if type(src) ~= "table" then return nil end
    local B = ns.Breakdown
    local out = { key = ns.Meter.KeyOf(src, m), why = {} }
    local function why(reason) if reason == B.WAIT then return "wait" end end
    if m.Mode().key ~= "deaths" then
        local spells, w1 = B.Spells(src, m)
        local targets, w2 = B.Targets(src, m)
        out.spells, out.why.spells = copyRows(spells), why(w1)
        out.targets, out.why.targets = copyRows(targets), why(w2)
    end
    local log, w3 = ns.DeathLog.Read(src.deathRecapID)
    out.deaths, out.why.deaths = copyRows(log and log.events), why(w3)
    return out
end

-- The Cooldown Manager (1.7). Its pieces are frames of kind "cdmpiece" (unit =
-- the piece's key: the game's cooldown id, or "s<spell>" for Daylight UI's
-- own), Attach and Glow work on them.
local function cdmRows()
    local ns = barsNs()
    return ns and ns.Cooldowns and ns.Cooldowns.enabled and ns.CdmRows or nil
end
function API.GetCooldownPiece(spellID)
    local Rows = cdmRows()
    if not (Rows and type(spellID) == "number") then return nil end
    return Rows.PieceOf(spellID)
end
-- What a piece shows: { key, spellID, shape ("icon" | "bar"), drawnBy, chain }.
function API.CooldownPieceInfo(frame)
    local Rows = cdmRows()
    local info = Rows and type(frame) == "table" and Rows.pieceInfo[frame]
    if not info then return nil end
    return { key = info.key, spellID = info.spellID, shape = info.shape, drawnBy = info.drawnBy,
        chain = info.chain }
end

-- What a shown piece reads now (1.14), by its frame, a spell id (any rank) or its
-- key: a fresh table, every answer plain, nil where the game won't say.
function API.CooldownState(what)
    local Rows = cdmRows()
    if not Rows then return nil end
    local f = what
    if type(what) ~= "table" then
        if type(what) ~= "number" and type(what) ~= "string" then return nil end
        f = Rows.PieceOf(what)
    end
    return f and Rows.StateOf(f) or nil
end

-- Opens the Cooldown Manager's layout editor (1.14). False in a fight or with it off.
function API.OpenCooldownEditor()
    local Rows = cdmRows()
    local ns = Rows and barsNs()
    if not (ns and ns.CdmEditor) or InCombatLockdown() then return false end
    return ns.CdmEditor.Open() == true
end

-- Proc Alerts (1.16): the procs this character watches, what's up now, and a
-- flare to show for a moment. Nil or false while the module is off.
local function procsNs()
    local mod = DUI:GetModule("Procs")
    local ns = mod and mod.enabled and mod.ns
    if not (ns and ns.Data and ns.Flares and ns.Alerts) then return nil end
    if DUI:Get("Procs", "enabled") == false then return nil end
    return ns
end

function API.ProcAlerts()
    local ns = procsNs()
    if not ns then return nil end
    local out = {}
    for _, p in ipairs(ns.Data.Mine()) do
        out[#out + 1] = { key = p.key, name = ns.Data.Name(p), spellID = p.spell, itemID = p.item,
            design = ns.Alerts.Get(p.key, "design"), enabled = ns.Alerts.Get(p.key, "enabled") ~= false,
            -- A buff-only proc is shown by the client itself, so Daylight UI
            -- never sees when it comes: no state and no events for it.
            drawnBy = p.mode == "aura" and "game" or "daylight" }
    end
    return out
end

-- A flare that's up: { key, stacks, left, dur, test }. Nil when it isn't.
function API.ProcState(key)
    local ns = procsNs()
    local f = ns and str(key) and ns.Flares.live[key]
    if not f then return nil end
    local info = f.info or {}
    return { key = key, stacks = info.stacks, dur = info.dur, test = f.test ~= nil and f.test ~= false,
        left = f.endsAt and math.max(0, f.endsAt - GetTime()) or nil }
end

-- Shows a proc's flare for seconds (10 by default), as the options' Show
-- button does: no sound and no events, so it never counts as a real proc.
function API.TestProcAlert(key, seconds)
    local ns = procsNs()
    if not (ns and str(key) and ns.Data.BY[key] and ns.Flares.holder) then return false end
    if seconds ~= nil and not (type(seconds) == "number" and seconds > 0) then return false end
    ns.Flares.Test(key, seconds)
    return true
end

-- Daylight UI's big frames by a fixed name (1.7), for a plugin to dock to or
-- stay clear of. Nil when that part is off or not made yet.
local NAMED = {
    infopanel = "DaylightUIInfoPanelBody", minimap = "Minimap", meter = "DaylightUIDamageMeter",
    threat = "DaylightUIThreatMeter", databar = "DaylightUIDataBar", chat = "DaylightUIChatPanel",
    questtracker = "DaylightUIQuestTracker", bags = "DaylightUIBag", bank = "DaylightUIBank",
    afk = "DaylightUIAfkScreen", npc = "DaylightUINpc",
    -- 1.13: the loot roll cards' holder.
    rolls = "DaylightUIRollStack",
    -- 1.16: the area round the character the proc flares hang in.
    procs = "DaylightUIProcs",
    -- 1.17: the missing-buffs row.
    reminders = "DaylightUIBuffRemindersHolder",
    -- 1.23: the buff and debuff rows (their holders, what their movers place),
    -- the zone title and the campfire's glow.
    buffs = "DaylightUIBuffsHolder", debuffs = "DaylightUIDebuffsHolder",
    zonetitle = "DaylightUIZoneTitle", campfire = "DaylightUICampfire",
}
-- 1.23: frames with no global name, found through their module.
local FOUND = {}
API.FRAME_NAMES = {}
for k in pairs(NAMED) do API.FRAME_NAMES[#API.FRAME_NAMES + 1] = k end
table.sort(API.FRAME_NAMES)
function API.GetFrame(name)
    local g = type(name) == "string" and NAMED[name]
    local f = g and _G[g]
    if not g and type(name) == "string" and FOUND[name] then f = FOUND[name]() end
    if type(f) == "table" and type(f.GetObjectType) == "function" then return f end
    return nil
end

-- Chat tabs (1.23): read, pick and hide Daylight UI's chat box tabs, for a
-- plugin that draws its own way to get around the chat.
local function chatBox()
    local mod = DUI:GetModule("Chat")
    local B = mod and mod.enabled and type(mod.ns) == "table" and mod.ns.Box
    if type(B) == "table" and B.On and B.On() then return B end
end
-- The strip the tabs sit in, along the top of the chat (it keeps its room
-- while HideChatTabs holds the tabs away).
FOUND.chattabs = function()
    local B = chatBox()
    return B and B.main and B.main.strip
end
API.FRAME_NAMES[#API.FRAME_NAMES + 1] = "chattabs"
table.sort(API.FRAME_NAMES)

-- Every tab in order: { index, name, unread, picked, side, combat }. Empty
-- with the chat off or in its Classic look.
function API.ChatTabs()
    local B, out = chatBox(), {}
    if not B then return out end
    for i, tab in ipairs(B.Tabs()) do
        local b = B.PaneOf(tab).buttons[i]
        out[#out + 1] = { index = i, name = tab.name or "", unread = b and b.unread or 0,
            picked = b ~= nil and b.picked == true, side = tab.side == true, combat = tab.combat == true }
    end
    return out
end

-- Opens a tab, as a click on it does. False with the chat off or no such tab.
function API.SelectChatTab(index)
    local B = chatBox()
    if not (B and type(index) == "number" and B.Tabs()[index]) then return false end
    DUI.SafeCall(B.Pick, index, true)
    -- A click also makes the tab where you talk: the typing box follows it.
    DUI.SafeCall(DUI:GetModule("Chat").ns.Tabs.TalkHere, index)
    return true
end

-- A chat a plugin draws whole (1.26). The calls below are the chat's own
-- actions, each the same code a click runs; all are false with the chat off
-- or in its Classic look.
local function chatNs()
    if not chatBox() then return nil end
    return DUI:GetModule("Chat").ns
end
local function tabIndex(i)
    local B = chatBox()
    return B and type(i) == "number" and B.Tabs()[i] ~= nil
end

-- A panel's message frame ("main" or "side"), to place and size. Links,
-- time stamps, fades, the scroll bar and the "Newest" pill live on it.
function API.ChatLines(pane)
    local B = chatBox()
    if not B then return nil end
    local P = pane == "main" and B.main or pane == "side" and B.side or nil
    return P and P.frame or nil
end

function API.RenameChatTab(index, name)
    local ns = chatNs()
    if not (ns and tabIndex(index) and str(name)) then return false end
    DUI.SafeCall(ns.Tabs.Rename, index, name)
    return ns.Box.Tabs()[index].name == name
end

-- A new tab at the end (combat: the combat log's, one at most; side: on the
-- second panel). Its index, or false.
function API.AddChatTab(combat, side)
    local ns = chatNs()
    if not ns or (combat and ns.Tabs.HasCombat()) then return false end
    local ok, n = DUI.SafeReturn(ns.Tabs.Add, combat and true or nil, side and true or nil)
    return ok and n or false
end

-- The corner panel always keeps a tab: removing its last one is false.
function API.RemoveChatTab(index)
    local ns = chatNs()
    if not (ns and tabIndex(index)) then return false end
    local n = #ns.Box.Tabs()
    DUI.SafeCall(ns.Tabs.Remove, index)
    return #ns.Box.Tabs() < n
end

function API.MoveChatTab(from, to)
    local ns = chatNs()
    if not (ns and tabIndex(from) and tabIndex(to)) or from == to then return false end
    return (DUI.SafeCall(ns.Tabs.MoveTo, from, to))
end

-- To the second panel (on) or back to the corner one.
function API.SetChatTabSide(index, on)
    local ns = chatNs()
    if not (ns and tabIndex(index)) then return false end
    local ok, done = DUI.SafeReturn(ns.Tabs.SetSide, index, on and true or nil)
    return ok and done == true
end

-- The window of switches for what a tab shows.
function API.ShowChatChannels(index)
    local ns = chatNs()
    if not (ns and tabIndex(index)) then return false end
    return (DUI.SafeCall(ns.Filter.Open, index))
end

-- The header icons as calls. The chat menu isn't one: the game's own button
-- has to take that click (me.ChatMenuButton).
local CHAT_ACTIONS = {
    whispers = function(ns) ns.Hub.Toggle() end,
    voice = function(ns) ns.Box.ToggleVoice() end,
    copy = function(ns) ns.Copy.Show(ns.Box.main.frame) end,
    lock = function() DUI:Set("Chat", "locked", not DUI:Get("Chat", "locked")) end,
    options = function() DUI.OptionsPanel.Show("Chat.chat") end,
}
function API.ChatAction(name)
    local ns, fn = chatNs(), CHAT_ACTIONS[name]
    if not (ns and fn) then return false end
    return (DUI.SafeCall(fn, ns))
end

-- Icon rows (1.28): the small icon buttons in the chat's header ("chat",
-- "chatside"), the meter's header ("meter"), the bags' tool rows ("bags",
-- "bank", "viewer") and a window's header (the window's name). The names of
-- the rows that exist right now, sorted.
function API.IconRows() return DUI.Widgets.IconRowNames() end

-- A row's icons left to right: { key, shown, heldBy }. shown is whether the
-- icon is in the row now (its switch on, and no plugin hiding it); heldBy
-- names a plugin that hides, moves or changes it. Empty for an unknown row.
function API.Icons(row)
    local W, out = DUI.Widgets, {}
    local r = str(row) and W.IconRowsOf(row)[1]
    if not r then return out end
    for i, key in ipairs(r.Order()) do
        out[i] = { key = key, shown = r.Wanted(key), heldBy = W.IconHeldBy(row, key) }
    end
    return out
end

-- Whisper conversations' unread lines, the number on the bubble.
function API.ChatWhispersUnread()
    local ns = chatNs()
    if not ns then return 0 end
    local ok, n = DUI.SafeReturn(ns.Talk.Unread)
    return ok and n or 0
end

-- Where the typing box talks: { type, target, color = { r, g, b } }, the
-- channel's number as target. Nil when the game keeps it secret.
function API.ChatChannel()
    local ns = chatNs()
    local eb = ns and ns.Chat.TypingBox()
    if type(eb) ~= "table" or not eb.GetAttribute then return nil end
    -- Plain reads: a secret answer is only looked at by type, never compared.
    local kind = eb:GetAttribute("chatType")
    if type(kind) ~= "string" or (issecretvalue and issecretvalue(kind)) then return nil end
    local target
    if kind == "CHANNEL" then
        local t = eb:GetAttribute("channelTarget")
        if not (issecretvalue and issecretvalue(t)) then target = t end
    end
    local _, color = ns.Feel.ChannelColor(eb)
    return { type = kind, target = target, color = color }
end

-- The frame placed under a mover key (1.7): "unitframes.player",
-- "actionbars.main", "infopanel", a plugin's "plugin.<name>.<key>".
function API.GetMoverFrame(key)
    local M = DUI.Movers
    local e = type(key) == "string" and M and M.Get(key)
    local f = type(e) == "table" and e.frame
    if type(f) == "table" and type(f.GetObjectType) == "function" then return f end
    return nil
end

-- Unlock mode on (/dui unlock).
function API.IsUnlocked() return DUI.Movers ~= nil and DUI.Movers.unlocked == true end

-- The tooltips' look (1.12): "rich" (Daylight UI's own cards) or "simple" (the
-- game's tooltip in Daylight UI's look); nil while the Tooltip module is off
-- or another addon draws the tooltips.
function API.TooltipStyle()
    local mod = DUI:GetModule("Tooltip")
    if not (mod and mod.enabled) then return nil end
    if DUI.PrettyAside and DUI.PrettyAside.Draws() then return nil end
    return DUI:Get("Tooltip", "style") == "rich" and "rich" or "simple"
end

-- Whether the player lets Daylight UI animate (General > Motion).
function API.MotionOn() return not (DUI.Motion and DUI.Motion.On) or DUI.Motion.On() ~= false end

-- A file in Daylight UI's media folder, to use where it is ("ui-mail.png").
function API.Media(file)
    if type(file) ~= "string" or file == "" or string.find(file, "..", 1, true) then return nil end
    return DUI.MEDIA .. file
end

-- The AFK screen is up (Quality of Life's), so the plugin can step aside.
function API.IsAfkScreen()
    local f = _G.DaylightUIAfkScreen
    return type(f) == "table" and f.IsShown ~= nil and f:IsShown() == true
end

-- A visible shop tile: tab "buy" or "buyback", and the game's index there.
function API.GetShopTile(tab, index)
    if (tab ~= "buy" and tab ~= "buyback") or type(index) ~= "number" then return nil end
    return lookup("shoptile", tab .. ":" .. index)
end

-- What a shop tile shows: tab ("buy" | "buyback"), index (the game's, for
-- GetMerchantItemInfo / GetBuybackItemInfo), itemID (nil when the game hasn't
-- provided it yet), link. Nil for anything else.
function API.ShopItem(frame)
    local m = made.shoptile
    if type(frame) ~= "table" or not (m and m[frame] ~= nil) then return nil end
    local t = rowInfo[frame]
    if type(t) ~= "table" then return nil end
    return t.tab, t.index, t.id, t.link
end

-- What an Auction House row shows (1.31): page ("buy" | "mine"), the game's
-- item key (a copy), itemID, and on My auctions the auction's ID. Nil for
-- anything else.
function API.AuctionItem(frame)
    local m = made.auctionrow
    local t = type(frame) == "table" and m and m[frame] ~= nil and rowInfo[frame]
    if type(t) ~= "table" then return nil end
    local key
    if type(t.itemKey) == "table" then
        key = {}
        for k, v in pairs(t.itemKey) do key[k] = v end
    end
    return t.page, key, t.id, t.auctionID
end

-- What a quest's item tile shows (1.31): questID, type ("required" | "choice"
-- | "reward"), the game's index within that type, link (nil until the game
-- has the item). Nil for anything else.
function API.QuestItem(frame)
    local m = made.questitem
    local t = type(frame) == "table" and m and m[frame] ~= nil and rowInfo[frame]
    if type(t) ~= "table" then return nil end
    return t.questID, t.type, t.index, t.link
end

-- The quest tracker's row for a quest, while visible.
function API.GetQuestRow(questID)
    if type(questID) ~= "number" then return nil end
    local u = byUnit.questrow
    return u and u[questID] or nil
end

-- The card showing a loot roll (1.13), by the game's roll id, while it shows.
function API.GetRollCard(rollID)
    if type(rollID) ~= "number" then return nil end
    local u = byUnit.rollcard
    return u and u[rollID] or nil
end

-- The profession window's line for a recipe, while visible.
function API.GetCraftRow(recipeID)
    if type(recipeID) ~= "number" then return nil end
    local u = byUnit.craftrow
    return u and u[recipeID] or nil
end

-- for frame, unit in API.Frames("raid") do ... end
function API.Frames(kind)
    if type(kind) == "string" then Report.Wake(kind) end
    local l = type(kind) == "string" and live[kind]
    local frames, units, n, i = {}, {}, 0, 0
    if l then
        for frame, unit in pairs(l) do
            n = n + 1
            frames[n], units[n] = frame, unit
        end
    end
    return function()
        i = i + 1
        if i <= n then return frames[i], units[i] end
    end
end

-- Settings and modules

-- Read only, through DUI:Get (nil for a module that's off).
function API.GetSetting(scope, path)
    if type(scope) ~= "string" or type(path) ~= "string" then return nil end
    return DUI:Get(scope, path)
end

function API.IsModuleEnabled(name)
    local mod = type(name) == "string" and DUI:GetModule(name)
    return mod and mod.enabled and true or false
end

-- Fitting in: Daylight UI's look for other addons. All wrappers, each reading the
-- player's font, accent and sizes when called, never cached.

local HOLDER = "__duiApiHolder"

-- A plain child of Daylight UI's frame, above its art, to draw on. Created once and the
-- same one returned every call. It isn't protected, so it can be created on a
-- secure tile in combat too (the game allows a plain child of a protected
-- frame, and nothing here moves, shows or resizes the tile). Only for Daylight UI's own
-- frames (ones the reporters know, previews included). A game frame or
-- another addon's gets nothing, so no Daylight UI field is ever written on it
-- (taint).
local function isOurs(frame)
    for _, m in pairs(made) do
        if m[frame] ~= nil then return true end
    end
    return false
end

function API.Attach(frame)
    if type(frame) ~= "table" or not isOurs(frame) then return nil end
    local h = rawget(frame, HOLDER)
    if h then return h end
    h = CreateFrame("Frame", nil, frame)
    h:SetAllPoints(frame)
    h:SetFrameLevel(frame:GetFrameLevel() + 20)
    frame[HOLDER] = h
    return h
end

-- One named piece of a frame of an opened kind (1.2; API.Parts returns all of them).
function API.GetPart(frame, part)
    if type(part) ~= "string" then return nil end
    local parts = API.Parts(frame)
    local p = parts and parts[part]
    return type(p) == "table" and p or nil
end

-- Selects a recipe in the profession window (highlighted in the list,
-- scrolled into view, shown on the right). True when it worked: the window is
-- open on your own profession and the recipe is learned.
function API.SelectCraftRecipe(recipeID)
    local Craft = DUI.Craft and DUI.Craft.Window
    if type(recipeID) ~= "number" or type(Craft) ~= "table" or type(Craft.Select) ~= "function" then return false end
    return Craft.Select(recipeID) == true
end

-- The profession window's open profession as skillLine, name; nil while closed.
function API.GetCraftProfession()
    local Craft = DUI.Craft and DUI.Craft.Window
    if type(Craft) ~= "table" or type(Craft.Current) ~= "function" then return nil end
    return Craft.Current()
end

-- Style.Shell with a copy of the caller's opts (a shell writes into its own).
function API.Skin(frame, opts)
    local copy
    if type(opts) == "table" then
        copy = {}
        for k, v in pairs(opts) do copy[k] = v end
    end
    return DUI.Style.Shell(frame, copy)
end

-- size: "tiny" "small" "body" "head" "title"; anything else is "body".
function API.Text(parent, size, justify)
    local Style = DUI.Style
    return Style.Text(parent, Style.SIZE[size] or Style.SIZE.body, justify)
end

function API.Bar(parent)
    local bar = DUI.Style.Bar(parent)
    DUI.Style.SetBarGradient(bar, true)
    return bar
end

function API.Button(...) return DUI.Widgets.Button(...) end
function API.Close(...) return DUI.Widgets.Close(...) end
function API.Switch(...) return DUI.Widgets.Switch(...) end
function API.Input(...) return DUI.Widgets.Input(...) end
function API.Menu(...) return DUI.Widgets.OpenMenu(...) end

-- A window's main action (1.8): the lifted band, green text and the accent
-- lights circling it, as on Daylight UI's own Accept buttons. Only buttons
-- made by API.Button take it.
function API.MainButton(button, on)
    if type(button) ~= "table" or type(button.SetGlow) ~= "function" or type(button.text) ~= "table" then return false end
    DUI.Win.Parts.Tone(button, on ~= false and "main" or nil)
    return true
end

-- Glow styles (1.9): the animated lights of the main buttons, the nameplate
-- target outline and the Cooldown Manager, with any plugin's own.
function API.GlowStyles()
    local M, out = DUI.Motion, {}
    for _, key in ipairs(M.GLOW_STYLE_ORDER) do out[#out + 1] = { key = key, label = M.GLOW_STYLES[key] } end
    return out
end

-- Runs a glow style round any frame (1.9). opts: style (a GlowStyles key,
-- Circling when left out), r, g, b (one color, else the accent's two ends),
-- inset (in from the edges, negative = outside), thick (a strip's width),
-- size (a light's size). Motion off keeps it away.
local glowHosts = setmetatable({}, { __mode = "k" })
function API.GlowAround(frame, on, opts)
    if type(frame) ~= "table" or type(frame.CreateTexture) ~= "function" then return false end
    opts = type(opts) == "table" and opts or {}
    local host = glowHosts[frame]
    if not host then
        if on == false then return true end
        host = {}
        glowHosts[frame] = host
    end
    local num = function(x) return type(x) == "number" and x or nil end
    local c
    if num(opts.r) and num(opts.g) and num(opts.b) then c = { opts.r, opts.g, opts.b } end
    DUI.Widgets.GlowAround(host, on ~= false, {
        style = DUI.Motion.GLOW_STYLES[opts.style] and opts.style or nil, frame = frame, parent = frame, layer = "OVERLAY", sub = 7,
        inset = num(opts.inset) or 0, thick = num(opts.thick) or DUI.Pixel.Px(frame, 2),
        size = num(opts.size), lo = c,
    })
    return true
end

-- The rest of the window kit's pieces (1.18), each the one Daylight UI's own
-- windows use, so a plugin's window looks and moves the same.
function API.Scroll(...) return DUI.Widgets.Scroll(...) end
function API.Light(...) return DUI.Win.Parts.Light(...) end
function API.Rule(...) return DUI.Win.Parts.Rule(...) end
function API.Tab(...) return DUI.Widgets.Tab(...) end
function API.TabLook(...) return DUI.Widgets.TabLook(...) end
function API.Link(...) return DUI.Widgets.Link(...) end
function API.Chip(...) return DUI.Widgets.Chip(...) end
function API.Icon(...) return DUI.Widgets.Icon(...) end
function API.IconButton(...) return DUI.Widgets.IconButton(...) end
function API.ProgressBar(...) return DUI.Widgets.Bar(...) end
function API.Grip(...) return DUI.Win.Grip(...) end
function API.Money(...) return DUI.Widgets.Coins(...) end

-- Only bars from API.ProgressBar have the fill this paints.
function API.BarAccent(bar, alpha)
    if type(bar) ~= "table" or type(bar.fill) ~= "table" then return false end
    DUI.Widgets.BarAccent(bar, alpha)
    return true
end

function API.PaintAccent(tex, alpha, orientation)
    if type(tex) ~= "table" or type(tex.SetVertexColor) ~= "function" then return false end
    DUI.Style.PaintAccent(tex, alpha, orientation)
    return true
end

-- How tall the accent line along a window's top is (Win.LINE; the window kit
-- loads after this file, so the number is kept here and a test holds them equal).
API.LINE = 2

-- The secure button a row of a window opens to cast through. It needs a
-- global name: a secure button without one can't be clicked by key bindings
-- or found again after a reload.
function API.Caster(spec)
    if type(spec) ~= "table" or type(spec.name) ~= "string" then return nil end
    return DUI.Win.Caster(spec)
end

-- The options window's surface colors (window, card, control, line...), each
-- a copy so a plugin can't change Daylight UI's own.
function API.CardColors()
    local out = {}
    for k, c in pairs(DUI.Widgets.COLORS) do
        if type(c) == "table" then out[k] = { c[1], c[2], c[3], c[4] } end
    end
    return out
end

function API.Accent() return DUI.Style.Accent() end

local INK_KEYS = { "TITLE", "VALUE", "TEXT", "LABEL", "OFF", "GOOD", "WARN", "BAD", "DAMAGE", "MONEY" }
function API.Colors()
    local ink, out = DUI.Style.INK, {}
    for _, k in ipairs(INK_KEYS) do
        local c = ink[k]
        if c then out[k] = { c[1], c[2], c[3] } end
    end
    return out
end

function API.Font() return DUI.Style.FONT end

-- An options row that picks a font, each shown in its own face (1.2), the
-- same picker Daylight UI's own pages use. Its value is a font key, with
-- "general" meaning the player's font; API.FontFile turns it into a path. For
-- AddOptionsGroup or a module's own pages (default "general").
function API.FontRow(key, label, desc)
    if type(key) ~= "string" or type(label) ~= "string" then return nil end
    return DUI.Options.MediaPick("font", key, label, type(desc) == "string" and desc or nil)
end

function API.FontFile(key)
    if type(key) ~= "string" or key == DUI.Media.GENERAL then return DUI.Style.FONT end
    return DUI.Style.FontFileOf(key)
end

function API.ClassColor(token) return DUI.Style.ClassColor(token) end

API.Speed = { FAST = DUI.Motion.FAST, NORMAL = DUI.Motion.NORMAL, SLOW = DUI.Motion.SLOW }

do
    local function num(v) return type(v) == "number" and not DUI.IsSecret(v) end
    -- A speed's seconds: a number, or a name from API.Speed (any other key of
    -- Motion is a function), else NORMAL.
    local function seconds(speed)
        if num(speed) then return speed end
        return type(speed) == "string" and API.Speed[speed] or DUI.Motion.NORMAL
    end

    -- Eases a region of yours to toAlpha. speed is a number or "FAST"/"NORMAL"/"SLOW".
    -- Stepped from its current alpha (Motion.AlphaTo, no animation group). A
    -- hidden region only gets its alpha set; it is never shown (it may be protected).
    function API.Fade(region, toAlpha, speed)
        if type(region) ~= "table" or not num(toAlpha) then return end
        local Motion = DUI.Motion
        if not region:IsShown() then
            Motion.HoldAlpha(region, toAlpha)
            return
        end
        Motion.StopEntrance(region)
        Motion.AlphaTo(region, toAlpha, seconds(speed))
    end

    -- Entrances for a region of yours (1.32), ending at rest and full alpha. Pop
    -- grows it from a share of its size; SlideIn glides it in from dx, dy pixels
    -- away, after delay seconds. Only drawn that way: its anchors and size never
    -- change. A hidden region only gets its alpha set (false).
    local function entering(region)
        if type(region) ~= "table" or not region.CreateAnimationGroup then return false end
        DUI.Motion.HoldAlpha(region, 1)
        return region:IsShown() == true
    end
    function API.Pop(region, from, speed)
        if not entering(region) then return false end
        DUI.Motion.Pop(region, num(from) and math.max(0.01, from) or nil, seconds(speed))
        return true
    end
    function API.SlideIn(region, dx, dy, speed, delay)
        if not (num(dx) and num(dy)) or not entering(region) then return false end
        DUI.Motion.SlideIn(region, dx, dy, seconds(speed), num(delay) and math.max(0, delay) or nil)
        return true
    end

    -- me.Tween(key, from, to, speed, step, done) (1.32): step(value) each frame on
    -- the way, then done(). Keys are each addon's own (a name or a frame), and a
    -- new tween on a key replaces the one running.
    local tweenKeys = {}   -- addon -> { [key] = its token for Motion.Tween }
    function Report.Tween(name, key, from, to, speed, step, done)
        if type(key) == "nil" or not (num(from) and num(to)) or type(step) ~= "function" then return false end
        local keys = tweenKeys[name]
        if not keys then keys = setmetatable({}, { __mode = "k" }); tweenKeys[name] = keys end
        local token = keys[key]
        if not token then token = {}; keys[key] = token end
        DUI.Motion.Tween(token, from, to, seconds(speed),
            function(v) DUI.SafeCallAs(name, step, v) end,
            type(done) == "function" and function() DUI.SafeCallAs(name, done) end or nil)
        return true
    end
end

-- Named things. API.For(name) returns a view tied to a plugin's (or addon's)
-- name. Everything it creates is namespaced by it ("plugin.<name>.<key>") and
-- its errors carry the name.

local views = {}
local pending = {} -- groups held until login { pageId, group, after, name }, in order

local function chat(fmt, ...) DUI.Print(string.format(fmt, ...)) end

-- Runs a plugin's function under its name. An error is reported (named, with
-- the core's one-report-per-error count) and returns nil so it can't stop the
-- caller. Returns ok, then fn's first result. No closure per call, since a
-- fade's wake and cap run every tick.
local box
local function keep(fn, ...) box = fn(...) end
local function callAs(name, fn, ...)
    box = nil
    local ok = DUI.SafeCallAs(name, keep, fn, ...)
    local r = box
    box = nil
    return ok, r
end

-- A plugin's options row, reading and writing its key in scope.
local function pluginRow(src, scope, owner)
    local item = {}
    for k, v in pairs(DUI.Options.GuardCustom(src, owner or scope)) do item[k] = v end
    item.anySize = true -- the Raid 20/40 "follows Raid 10" lock doesn't apply to these
    local function getter(key) return DUI:Get(scope, key) end
    -- Only wrapped when they're functions; anything else is left for
    -- Options.Validate to reject.
    if type(src.disabled) == "function" then item.disabled = function() return src.disabled(getter) end end
    if type(src.hidden) == "function" then item.hidden = function() return src.hidden(getter) end end
    if src.type ~= "button" and src.type ~= "text" and src.type ~= "custom" and not src.get and type(src.key) == "string" then
        local key, default = src.key, src.default
        item.key = nil
        item.saves = { scope, key }
        -- Found by "<scope>:<key>" for a jump (a plugin mover's settings button):
        -- on another module's page a bare key could name that module's setting.
        item.alsoKeys = { scope .. ":" .. key }
        item.get = function()
            local v = DUI:Get(scope, key)
            if v == nil then
                if type(default) == "function" then return default() end
                return default
            end
            return v
        end
        item.set = function(v) return DUI:Set(scope, key, v) end
        item.default = function()
            if type(default) == "function" then return default() end
            return default
        end
    end
    return item
end

-- Puts a plugin's group in the plugin's own section: on the page it names when
-- that page is the plugin's, else on its Settings page (Options.AddPluginCard).
local function placeGroup(entry)
    local scope = str(entry.group.scope) or entry.name
    if not DUI:GetModule(scope) then
        DUI.Print(string.format(L["%s: its options need a module called %s."], entry.name, scope))
        return
    end
    local card = {}
    for k, v in pairs(entry.group) do card[k] = v end
    card.tab = nil -- never starts a tab of the page
    card.label = str(entry.group.label) or entry.name
    local items = {}
    for i, src in ipairs(entry.group.items or {}) do
        -- Validated like Daylight UI's own pages' rows (Options.Validate). A bad one is left
        -- out with one line in chat so it can't break the page.
        local item, bad
        if type(src) ~= "table" then
            bad = L["not a table"]
        else
            item = pluginRow(src, scope, entry.name)
            bad = DUI.Options.Validate({ item }, {}, {}, "")[1]
            if bad then bad = string.match(bad, "^%[1%]: (.*)$") or bad end
        end
        if bad then
            DUI.Print(string.format(L["%s: options row %d left out (%s)."], entry.name, i, bad))
        else
            items[#items + 1] = item
        end
    end
    card.items = items
    local page = DUI.Options.GetPage(entry.pageId)
    if not (page and page.owner and page.section == DUI.Options.PluginSection(entry.name).id) then
        DUI.Options.AddPluginCard(entry.name, card, scope)
        return
    end
    local at = #page.groups + 1
    if type(entry.after) == "string" then
        for i, g in ipairs(page.groups) do
            if g.label == entry.after then at = i + 1 break end
        end
    end
    table.insert(page.groups, at, card)
    DUI.Fire("OptionsChanged")
end

-- Each runs under its plugin's name, so one that errors is reported and dropped
-- without taking other plugins' waiting groups with it.
DUI.On("Login", function()
    local list = pending
    pending = {}
    for _, entry in ipairs(list) do callAs(entry.name, placeGroup, entry) end
end)

local View = {}

-- What a refused addon (Plugins.Refused) gets from API.For: every call does
-- nothing and returns nil, so its code runs on without an error.
Report.deadView = setmetatable({}, { __index = function() return function() end end })

function API.For(name)
    if not str(name) then return nil end
    if DUI.Plugins.Refused() then return Report.deadView end
    local v = views[name]
    if not v then
        v = { name = name }
        for fname, fn in pairs(View) do
            v[fname] = function(...) return fn(v, ...) end
        end
        views[name] = v
    end
    return v
end

local function prefixed(v, key) return "plugin." .. v.name .. "." .. tostring(key) end

-- Something the fade engine can paint and check the mouse against: a region.
local function isRegion(f)
    return type(f) == "table" and type(f.SetAlpha) == "function" and type(f.IsShown) == "function"
        and type(f.GetLeft) == "function"
end

-- RegisterMover and RegisterFade return true once registered, false when
-- rejected (bad arguments) or on error (reported under the plugin's name).
-- Movers.Register and Fade.Register return nothing else.
-- opts (1.22): page = an options page id ("MyAddon.main", or a Daylight UI page
-- the plugin added a group to), setting = a row's key there, scope = the
-- settings scope that row saves in (the plugin's name by default). The handle's
-- settings button then opens that page at that row, as Daylight UI's own do.
function View.RegisterMover(v, frame, key, label, default, opts)
    if type(frame) ~= "table" or not str(key) then return false end
    -- The default is a SetPoint list; anything else would only fail later, when
    -- the mover places the frame.
    if type(default) == "table" and not str(default[1]) then return false end
    if opts ~= nil and (type(opts) ~= "table" or not str(opts.page)
            or (opts.setting ~= nil and not str(opts.setting)) or (opts.scope ~= nil and not str(opts.scope))) then
        chat(L["%s: a mover's settings need a page id, and a setting's key if any."], v.name)
        return false
    end
    local full = prefixed(v, key)
    local ok = DUI.SafeCallAs(v.name, DUI.Movers.Register, frame, full, label, default)
    if ok and opts then
        local setting = opts.setting
        DUI.Movers.OPTIONS[full] = { opts.page, setting,
            setting and ((opts.scope or v.name) .. ":" .. setting) or nil }
    end
    return ok
end

function View.RegisterFade(v, def)
    if type(def) ~= "table" or not str(def.key) then return false end
    local name = v.name
    local copy = {}
    for k, val in pairs(def) do copy[k] = val end
    copy.key = prefixed(v, def.key)
    -- The engine steps every area in one loop each tick. The plugin's functions
    -- run guarded and only regions from its list are passed on (a cached table,
    -- as the engine expects), so a plugin's bug stays its own.
    local frames, wake, cap, paint = def.frames, def.wake, def.cap, def.paint
    if type(frames) == "function" then
        local list, warned = {}, false
        copy.frames = function()
            local ok, got = callAs(name, frames)
            local n = 0
            if ok and type(got) == "table" then
                for _, f in ipairs(got) do
                    if isRegion(f) then
                        n = n + 1
                        list[n] = f
                    elseif not warned then
                        warned = true
                        chat(L["%s: fade %s left out something that isn't a frame."], name, tostring(def.key))
                    end
                end
            end
            for i = #list, n + 1, -1 do list[i] = nil end
            return list
        end
    end
    if type(wake) == "function" then
        copy.wake = function() local ok, r = callAs(name, wake); return ok and r or nil end
    end
    if type(cap) == "function" then
        copy.cap = function() local ok, r = callAs(name, cap); return ok and r or nil end
    end
    if type(paint) == "function" then
        copy.paint = function(f, a) callAs(name, paint, f, a) end
    end
    return DUI.SafeCallAs(name, DUI.Fade.Register, copy)
end

-- Chat (1.7), Daylight UI's chat box only (Chat module on, Daylight style):
-- me.FormatChat(fn(text, info) -> text | false | nil) on every plain line
-- after Daylight UI's own touches; nil keeps it, false leaves it out.
-- info = { event, kind ("say", "guild", "whisper", "system"...), sender,
-- guid, body (what they typed), channel, line }. Lines the game keeps secret
-- never reach it. me.ChatLink(data, text) makes a link whose click runs the
-- plugin's me.OnChatLink(fn(data)).
local formatters = {}
local chatLinks = {}
function Report.ChatFormatting() return #formatters > 0 end
local fmtOut
local function fmtCall(fn, text, info) fmtOut = fn(text, info) end
function Report.FormatChat(text, info)
    for _, e in ipairs(formatters) do
        fmtOut = nil
        if DUI.SafeCallAs(e.owner, fmtCall, e.fn, text, info) then
            if fmtOut == false then return false end
            if type(fmtOut) == "string" then text = fmtOut end
        end
    end
    return text
end
function View.FormatChat(v, fn)
    if type(fn) ~= "function" then return nil end
    local e = { fn = fn, owner = v.name, chatFormatter = true }
    formatters[#formatters + 1] = e
    Report.Count(v.name, "chat")
    return e
end
function Report.DropFormatter(e)
    for i, x in ipairs(formatters) do
        if x == e then
            table.remove(formatters, i)
            Report.Count(e.owner, "chat", nil, -1)
            return
        end
    end
end
function View.ChatLink(v, data, text)
    if type(text) ~= "string" then return nil end
    data = string.gsub(tostring(data or ""), "|", "")
    local r, g, b = DUI.Style.Accent()
    return string.format("|cff%02x%02x%02x|Hdaylightchat:plugin:%s:%s|h[%s]|h|r",
        math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), v.name, data, text)
end
function View.OnChatLink(v, fn)
    chatLinks[v.name] = type(fn) == "function" and fn or nil
end
function Report.ChatLinkClicked(name, data)
    local fn = chatLinks[name]
    if fn then DUI.SafeCallAs(name, fn, data) end
end

-- Buff categories (1.7): me.AddBuffCategory(key, { label, spells = { ids },
-- color }) gives the buff bar a category of the plugin's, made once in the
-- player's list (theirs after that to move, recolor, hide or delete) holding
-- those spells by id, in fights too. Called again, it updates the spells.
local buffCats = {}
function Report.BuffCategories() return buffCats end
function View.AddBuffCategory(v, key, spec)
    if not str(key) or type(spec) ~= "table" or not str(spec.label) or type(spec.spells) ~= "table" then
        chat(L["%s: a buff category needs a key, a label and a list of spell ids."], v.name)
        return false
    end
    local full = v.name .. ":" .. key
    local spells = {}
    for _, sid in ipairs(spec.spells) do if type(sid) == "number" then spells[#spells + 1] = sid end end
    local color = type(spec.color) == "table" and type(spec.color[1]) == "number"
        and { spec.color[1], spec.color[2], spec.color[3] } or nil
    local entry
    for _, x in ipairs(buffCats) do if x.key == full then entry = x end end
    if not entry then
        entry = { key = full, owner = v.name }
        buffCats[#buffCats + 1] = entry
        Report.Count(v.name, "buffcats")
    end
    entry.label, entry.spells, entry.color = spec.label, spells, color
    DUI.Fire("BuffCategoriesChanged")
    return true
end

-- Missing buffs of a plugin's own (1.17): me.AddBuffReminder(key, { label,
-- spells = { ids }, icon?, when? }) puts an icon in the missing-buffs row
-- while none of those spells is on the player (and when(), if given, says
-- true), under the row's own rules (a group, not resting, never in a fight).
-- A click casts the highest one the player knows. Its key in the row is
-- "<plugin>:<key>". Called again, it replaces the spec.
local buffReminders = {}
function Report.BuffReminders() return buffReminders end
function View.AddBuffReminder(v, key, spec)
    if not str(key) or type(spec) ~= "table" or not str(spec.label) or type(spec.spells) ~= "table"
            or (spec.when ~= nil and type(spec.when) ~= "function") then
        chat(L["%s: a missing buff needs a key, a label and a list of spell ids."], v.name)
        return false
    end
    local spells = {}
    for _, sid in ipairs(spec.spells) do if type(sid) == "number" then spells[#spells + 1] = sid end end
    if #spells == 0 then
        chat(L["%s: a missing buff needs a key, a label and a list of spell ids."], v.name)
        return false
    end
    local full = v.name .. ":" .. key
    local entry
    for _, x in ipairs(buffReminders) do if x.key == full then entry = x end end
    if not entry then
        entry = { key = full, owner = v.name }
        buffReminders[#buffReminders + 1] = entry
        Report.Count(v.name, "buffreminders")
    end
    entry.label, entry.spells, entry.when = spec.label, spells, spec.when
    entry.icon = (type(spec.icon) == "number" or str(spec.icon)) and spec.icon or nil
    DUI.Fire("BuffRemindersChanged")
    return true
end
function View.RemoveBuffReminder(v, key)
    local full = str(key) and v.name .. ":" .. key
    for i, x in ipairs(buffReminders) do
        if x.key == full then
            table.remove(buffReminders, i)
            Report.Count(v.name, "buffreminders", nil, -1)
            DUI.Fire("BuffRemindersChanged")
            return true
        end
    end
    return false
end

-- Bag groups (1.7): me.AddBagGroup(key, { label, match = fn(item) -> true })
-- puts matching items in a group of the plugin's in the bags' Categories
-- view, after the player's own groups and before Daylight UI's. item = the
-- bags' facts: itemID, link, name, quality, classID, subClassID, count,
-- maxStack, bound, bindType, itemLevel, questItem, craftingReagent, recent.
local bagGroups = {}
function Report.BagGroups() return bagGroups end
function View.AddBagGroup(v, key, spec)
    if not str(key) or type(spec) ~= "table" or not str(spec.label) or type(spec.match) ~= "function" then
        chat(L["%s: a bag group needs a key, a label and a match function."], v.name)
        return false
    end
    local full = v.name .. ":" .. key
    local g = { key = full, name = spec.label, match = spec.match, owner = v.name }
    local found = false
    for i, x in ipairs(bagGroups) do
        if x.key == full then bagGroups[i], found = g, true end
    end
    if not found then
        bagGroups[#bagGroups + 1] = g
        Report.Count(v.name, "baggroups")
    end
    DUI.Fire("BagGroupsChanged")
    return true
end
function View.RemoveBagGroup(v, key)
    local full = v.name .. ":" .. tostring(key)
    for i, x in ipairs(bagGroups) do
        if x.key == full then
            table.remove(bagGroups, i)
            Report.Count(v.name, "baggroups", nil, -1)
            DUI.Fire("BagGroupsChanged")
            return true
        end
    end
    return false
end
-- Sorts the bags' groups again (what a plugin's match says changed).
function API.RefreshBags() DUI.Fire("BagGroupsChanged") end

-- Aura filters (1.7): me.AddAuraFilter(key, { label, what, spells, mine })
-- adds a spell list to the Filter choices of the party and raid aura rows.
-- The game's aura containers match by spell id, and on someone you can help
-- they only allow it for buffs and for debuffs the game marks never secret,
-- so any other debuff id is left out (a boss's debuffs could otherwise spell
-- out "move now").
local auraFilters = {}
function Report.AuraFilters() return auraFilters end
local function neverSecret(id)
    local get = C_Secrets and C_Secrets.GetSpellAuraSecrecy
    local levels = Enum and Enum.SecrecyLevel
    if not (get and levels) then return false end
    local ok, s = pcall(get, id)
    return ok and s == levels.NeverSecret
end
function View.AddAuraFilter(v, key, spec)
    local what = type(spec) == "table" and (spec.what or "buffs")
    if not str(key) or type(spec) ~= "table" or not str(spec.label) or type(spec.spells) ~= "table"
       or (what ~= "buffs" and what ~= "debuffs") then
        chat(L["%s: an aura filter needs a key, a label and a list of spell ids."], v.name)
        return false
    end
    local ids, any = {}, false
    for _, id in ipairs(spec.spells) do
        if type(id) == "number" and (what == "buffs" or neverSecret(id)) then ids[id], any = true, true end
    end
    if not any then
        chat(L["%s: the game doesn't let aura filter %s pick out any of its spells on group members."], v.name, key)
        return false
    end
    local full = v.name .. ":" .. key
    local entry
    for _, x in ipairs(auraFilters) do if x.key == full then entry = x end end
    if not entry then
        entry = { key = full, owner = v.name }
        auraFilters[#auraFilters + 1] = entry
        Report.Count(v.name, "aurafilters")
    end
    entry.label, entry.what, entry.ids, entry.mine = spec.label, what, ids, spec.mine == true
    DUI.Fire("AuraFiltersChanged")
    return true
end

-- Frame styles (1.8): me.AddFrameStyle(key, { label, desc, row, line, ring,
-- sizes }) adds a style to every Frame style menu and the setup guide's
-- cards, built from the unit frames' own pieces: row = the name and health
-- number on a bare row above the bar, line = the power as a thin line under
-- it, ring = the portrait's radius as a share of the whole frame (0.3 to 1),
-- sizes = { player = { height, powerHeight, tabHeight }, party = { ..., spacing } }
-- (missing ones are Daylight's). The plugin paints its own look on top through
-- the parts (style, row, line) and Paint. Called again, it updates the style.
-- 1.29: rowAlways = true keeps the row whatever the text settings, rowNumber =
-- false leaves the health number on the bar, lineEnds = "square" gives the line
-- straight ends, frames = { "party" } offers and stores the style for those
-- frames only (never as the style for every frame).
local frameStyles = {}
local STYLE_FRAMES = { player = true, target = true, focus = true, party = true, arena = true }
local STYLE_SIZES = { height = { 6, 120 }, powerHeight = { 1, 40 }, tabHeight = { 6, 40 }, spacing = { 0, 200 } }
function Report.FrameStyles() return frameStyles end
function View.AddFrameStyle(v, key, spec)
    if not str(key) or type(spec) ~= "table" or not str(spec.label) then
        chat(L["%s: a frame style needs a key and a label."], v.name)
        return false
    end
    local frames
    if type(spec.frames) == "table" then
        frames = {}
        for _, frame in ipairs(spec.frames) do
            if STYLE_FRAMES[frame] then frames[frame] = true
            else chat(L["%s: a frame style can be for player, target, focus, party or arena, not %s."], v.name, tostring(frame)) end
        end
    end
    local sizes = {}
    for frame, t in pairs(type(spec.sizes) == "table" and spec.sizes or {}) do
        if STYLE_FRAMES[frame] and (not frames or frames[frame]) and type(t) == "table" then
            local own = {}
            for k, range in pairs(STYLE_SIZES) do
                local n = t[k]
                if type(n) == "number" then own[k] = math.max(range[1], math.min(range[2], math.floor(n + 0.5))) end
            end
            sizes[frame] = own
        end
    end
    local ring = type(spec.ring) == "number" and math.max(0.3, math.min(1, spec.ring)) or nil
    local full = v.name .. ":" .. key
    local entry
    for _, x in ipairs(frameStyles) do if x.key == full then entry = x end end
    if not entry then
        entry = { key = full, owner = v.name }
        frameStyles[#frameStyles + 1] = entry
        Report.Count(v.name, "framestyles")
    end
    entry.label, entry.desc = spec.label, str(spec.desc) and spec.desc or nil
    entry.row, entry.line, entry.ring, entry.sizes = spec.row == true, spec.line == true, ring, sizes
    entry.rowAlways, entry.rowNumber = spec.rowAlways == true or nil, spec.rowNumber ~= false
    entry.lineEnds, entry.frames = spec.lineEnds == "square" and "square" or nil, frames
    DUI.Fire("FrameStylesChanged")
    return true
end

-- Glow styles (1.9): me.AddGlowStyle(key, { label, lap, draw }) adds a style
-- to every glow menu (main buttons, the nameplate outline, the Cooldown
-- Manager) as "Plugin:key". draw(g, at, lo, hi, size) runs every frame while
-- it shows: at = 0 to 1 through a turn of lap seconds; g:Light, g:Trail and
-- g:Edge lay its lights (API.md). Called again, it updates the style.
function View.AddGlowStyle(v, key, spec)
    if not str(key) or type(spec) ~= "table" or not str(spec.label) or type(spec.draw) ~= "function" then
        chat(L["%s: a glow style needs a key, a label and a draw function."], v.name)
        return false
    end
    local full = v.name .. ":" .. key
    local lap = type(spec.lap) == "number" and math.max(0.5, math.min(20, spec.lap)) or 3
    if not DUI.Motion.GLOW_STYLES[full] then Report.Count(v.name, "glowstyles") end
    DUI.Widgets.AddGlowStyle(full, spec.label, lap, spec.draw)
    return true
end

-- NPC portraits (1.27): me.AddNpcPortraits(key, { label, friendly, foes,
-- foesMirror, size, group }) adds a set of NPC pictures to Unit Frames >
-- Portrait Icons as "Plugin:key". friendly = one picture for every NPC you can't
-- attack; foes = a 4 x 4 sheet where cell N is creature type ID N (the game
-- picks the cell itself, so a secret type still draws); foesMirror = the same
-- sheet flipped, for a portrait at a frame's right end; size = one cell's
-- pixels. Called again, it updates the set.
local npcPortraits = {}
function Report.NpcPortraits() return npcPortraits end
function View.AddNpcPortraits(v, key, spec)
    if not str(key) or type(spec) ~= "table" or not str(spec.label) or not str(spec.friendly)
        or not str(spec.foes) or type(spec.size) ~= "number" or spec.size <= 0 then
        chat(L["%s: NPC portraits need a key, a label, a friendly picture, a sheet of foes and its cell size."], v.name)
        return false
    end
    local full = v.name .. ":" .. key
    local entry
    for _, x in ipairs(npcPortraits) do if x.key == full then entry = x end end
    if not entry then
        entry = { key = full, owner = v.name }
        npcPortraits[#npcPortraits + 1] = entry
        Report.Count(v.name, "npcportraits")
    end
    entry.label, entry.friendly, entry.foes = spec.label, spec.friendly, spec.foes
    entry.foesMirror, entry.size = str(spec.foesMirror), math.floor(spec.size + 0.5)
    entry.group = str(spec.group)   -- as AddClassIcons (1.28)
    DUI.Fire("NpcPortraitsChanged")
    return true
end

-- Class icons (1.28): me.AddClassIcons(key, { label, icons, specs, group }) adds
-- a set of class icons to Unit Frames > Portrait Icons as "Plugin:key", to wear
-- whole or mixed class by class. icons = { WARRIOR = path, or { path, left,
-- right, top, bottom } for one on a sheet, ... }; a class left out keeps
-- Daylight UI's own. Sets with the same group sit together under that name.
-- specs (1.33) = the same by spec id ([71] = path, ...), for a picture per spec.
-- Forever's talent trees go by the id of the same retail spec. The set then
-- also stands with the spec icons there, as "spec:Plugin:key". A set can have
-- icons, specs or both. Called again, it updates the set.
do
    local sets = {}
    function Report.ClassIcons() return sets end

    local function art(x)
        if str(x) then return { x, 0, 1, 0, 1 } end
        if type(x) ~= "table" or not str(x[1]) then return nil end
        local out = { x[1], 0, 1, 0, 1 }
        for i = 2, 5 do
            if type(x[i]) == "number" then out[i] = x[i] end
        end
        return out
    end

    function View.AddClassIcons(v, key, spec)
        local icons, specs = {}, {}
        if type(spec) == "table" and type(spec.icons) == "table" then
            for token, x in pairs(spec.icons) do
                if str(token) then icons[string.upper(token)] = art(x) end
            end
        end
        if type(spec) == "table" and type(spec.specs) == "table" then
            for id, x in pairs(spec.specs) do
                if type(id) == "number" then specs[id] = art(x) end
            end
        end
        if not str(key) or (next(icons) == nil and next(specs) == nil) or not str(spec.label) then
            chat(L["%s: class icons need a key, a label and a picture for at least one class or spec."], v.name)
            return false
        end
        local full = v.name .. ":" .. key
        local entry
        for _, x in ipairs(sets) do if x.key == full then entry = x end end
        if not entry then
            entry = { key = full, owner = v.name }
            sets[#sets + 1] = entry
            Report.Count(v.name, "classicons")
        end
        entry.label, entry.icons, entry.group = spec.label, icons, str(spec.group)
        entry.specs = specs
        DUI.Fire("ClassIconsChanged")
        return true
    end
end

-- Shell styles (1.20): me.AddShellStyle(key, { label, desc, hide, layout, lean })
-- adds a way to draw every shell (border, band, shadow, background, bevel) to
-- General > Borders and shadows, as "Plugin:key". Daylight UI hides the piece
-- groups in hide and runs layout(layer, look) after each layout of a shell
-- (Style.lua). Called again, it updates the style.
local SHELL_PIECE = {}
for _, k in ipairs(DUI.Style.SHELL_PIECES) do SHELL_PIECE[k] = true end
function View.AddShellStyle(v, key, spec)
    if not str(key) or type(spec) ~= "table" or not str(spec.label) or type(spec.layout) ~= "function" then
        chat(L["%s: a shell style needs a key, a label and a layout function."], v.name)
        return false
    end
    local hide = {}
    for _, group in ipairs(type(spec.hide) == "table" and spec.hide or {}) do
        if SHELL_PIECE[group] then hide[#hide + 1] = group
        else chat(L["%s: a shell style can hide border, band, shadow, background or bevel, not %s."], v.name, tostring(group)) end
    end
    local full = v.name .. ":" .. key
    if not DUI.Style.SHELL_STYLES[full] then Report.Count(v.name, "shellstyles") end
    DUI.Style.AddShellStyle(full, { label = spec.label, desc = str(spec.desc), hide = hide, layout = spec.layout,
                                    lean = spec.lean == true, owner = v.name })
    DUI.Fire("ShellStylesChanged")
    return true
end

-- The shell styles a player can pick (1.20), Daylight first: a list of { key, label }.
function API.ShellStyles()
    local out = {}
    for _, k in ipairs(DUI.Style.SHELL_STYLE_ORDER) do
        out[#out + 1] = { key = k, label = DUI.Style.SHELL_STYLES[k].label }
    end
    return out
end

-- Window motions (1.20): me.AddWindowMotion(key, { label, open, close }) adds a
-- way for Daylight UI's windows to open and close to General > Motion, as
-- "Plugin:key". open(m, t) and close(m, t) run each frame of the move, t from
-- 0 to 1 over Daylight UI's own time (Motion.lua). Called again, it updates it.
function View.AddWindowMotion(v, key, spec)
    if not str(key) or type(spec) ~= "table" or not str(spec.label)
        or (type(spec.open) ~= "function" and type(spec.close) ~= "function") then
        chat(L["%s: a window motion needs a key, a label and an open or close function."], v.name)
        return false
    end
    local full = v.name .. ":" .. key
    if not DUI.Motion.WINDOW_MOTIONS[full] then Report.Count(v.name, "motions") end
    DUI.Motion.AddWindowMotion(full, { label = spec.label, owner = v.name,
        open = type(spec.open) == "function" and spec.open or nil,
        close = type(spec.close) == "function" and spec.close or nil })
    DUI.Fire("WindowMotionsChanged")
    return true
end

-- Number tweens (1.32): API.lua's Report.Tween, next to API.Fade.
function View.Tween(v, ...) return Report.Tween(v.name, ...) end

-- Bar animations (1.32): me.AddBarMotion(key, { label, flow, build, layout,
-- paint, react }) adds one to every Bar animation menu as "Plugin:key", drawn
-- with the handle m (BarFxPlugin.lua). Called again, it updates it.
function View.AddBarMotion(v, key, spec)
    if not str(key) or type(spec) ~= "table" or not str(spec.label)
        or type(spec.build) ~= "function" or type(spec.paint) ~= "function" then
        chat(L["%s: a bar animation needs a key, a label, a build and a paint function."], v.name)
        return false
    end
    local full = v.name .. ":" .. key
    if not DUI.BarFx.STYLES[full] then Report.Count(v.name, "barmotions") end
    DUI.BarFx.AddPlugin(full, v.name, { label = spec.label, flow = spec.flow == true, build = spec.build, paint = spec.paint,
        layout = type(spec.layout) == "function" and spec.layout or nil,
        react = type(spec.react) == "function" and spec.react or nil })
    return true
end

-- The window motions a player can pick (1.20), Glide first: a list of { key, label }.
function API.WindowMotions()
    local M, out = DUI.Motion, {}
    for _, k in ipairs(M.WINDOW_MOTION_ORDER) do out[#out + 1] = { key = k, label = M.WINDOW_MOTIONS[k].label } end
    return out
end

-- Accents (1.20): me.AddAccent(key, { label, stops }) adds an accent to
-- General > Color's Accent color menu, as "Plugin:key": one color, or a
-- gradient of 2 to 5 drawn like the custom gradient (Style.lua). Called again,
-- it changes the colors and repaints once, after any fight.
function View.AddAccent(v, key, spec)
    local stops = type(spec) == "table" and spec.stops
    local good = str(key) and str(spec and spec.label) and type(stops) == "table" and #stops >= 1 and #stops <= 5
    for _, c in ipairs(good and stops or {}) do
        if type(c) ~= "table" or type(c[1]) ~= "number" or type(c[2]) ~= "number" or type(c[3]) ~= "number" then good = false end
    end
    if not good then
        chat(L["%s: an accent needs a key, a label and 1 to 5 colors, each { r, g, b }."], v.name)
        return false
    end
    local clamp = function(x) return math.max(0, math.min(1, x)) end
    local own = {}
    for i, c in ipairs(stops) do own[i] = { clamp(c[1]), clamp(c[2]), clamp(c[3]) } end
    local full = v.name .. ":" .. key
    if not DUI.Style.PLUGIN_ACCENTS[full] then Report.Count(v.name, "accents") end
    DUI.Style.AddAccent(full, { label = spec.label, stops = own, owner = v.name })
    return true
end

-- The accents a player can pick (1.20), Daylight UI's first: a list of { key, label }.
function API.Accents()
    local S, out = DUI.Style, {}
    for _, k in ipairs(S.ACCENT_ORDER) do out[#out + 1] = { key = k, label = S.ACCENTS[k] } end
    return out
end

-- Sound sets (1.20): me.AddSoundSet(key, { label, sounds }) adds a choice to
-- each of General > Sounds' menus, as "Plugin:key". sounds: any of open,
-- close, click, toggle, dismiss, snap, spend, refund, apply, done, gone, each a
-- file path, a file id or "lsm:<name>"; one it has no file for plays Daylight UI's.
function View.AddSoundSet(v, key, spec)
    local sounds = type(spec) == "table" and spec.sounds
    if not str(key) or not str(spec and spec.label) or type(sounds) ~= "table" then
        chat(L["%s: a sound set needs a key, a label and its sounds."], v.name)
        return false
    end
    local own = {}
    for name, file in pairs(sounds) do
        if DUI.Sound.KINDS[name] and (str(file) or type(file) == "number") then own[name] = file
        else chat(L["%s: a sound set has no sound called %s."], v.name, tostring(name)) end
    end
    local full = v.name .. ":" .. key
    if not DUI.Sound.SETS[full] then Report.Count(v.name, "soundsets") end
    DUI.Sound.AddSet(full, { label = spec.label, owner = v.name, sounds = own })
    return true
end

-- The sound sets a player can pick (1.20): a list of { key, label }.
function API.SoundSets()
    local out = {}
    for _, k in ipairs(DUI.Sound.SET_ORDER) do out[#out + 1] = { key = k, label = DUI.Sound.SETS[k].label } end
    return out
end

-- Themes (1.21): me.AddTheme(key, { label, desc, preview, settings }) adds a
-- card to General > Appearance's Themes row. A theme is a one-time apply of
-- look settings (THEME_KEYS, General only): the player clicks its card, says
-- yes, and those settings are set; every one stays theirs to change after.
-- Daylight's own card puts the same keys back to their defaults.
local THEME_KEYS = { accent = true, accentColor = true, accentGradient = true, font = true, gameText = true,
    textOutline = true, textShadow = true, barTexture = true, barBack = true, windowBar = true, windowBack = true,
    shellStyle = true, windowMotion = true, buttonGlow = true, soundKinds = true }
for _, k in ipairs(DUI.DB.LOOK_KEYS) do THEME_KEYS[k] = true end
Report.THEME_KEYS = THEME_KEYS

local function copyValue(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copyValue(x) end
    return out
end

local function sameValue(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, x in pairs(a) do if not sameValue(x, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

-- A theme's value for key, checked like the options check theirs: the same
-- kind as the default, a known font. Returns the value, or nil and why.
local function themeValue(key, v)
    local default = DUI.DB.GENERAL_DEFAULTS[key]
    if type(v) ~= type(default) then return nil, L["not the right kind of value"] end
    if key == "font" and not (DUI.Style.FONTS[v] or (DUI.Media and DUI.Media.SharedName(v))) then
        return nil, L["no such font"]
    end
    if key == "soundKinds" then
        local out = {}
        for kind, mode in pairs(v) do
            if default[kind] ~= nil and type(mode) == "string" then out[kind] = mode end
        end
        return out
    end
    return copyValue(v)
end

local themes, themeOrder = {}, {}
function Report.Themes()
    local out = {}
    for _, k in ipairs(themeOrder) do out[#out + 1] = themes[k] end
    return out
end

function View.AddTheme(v, key, spec)
    if not str(key) or type(spec) ~= "table" or not str(spec.label) or type(spec.settings) ~= "table" then
        chat(L["%s: a theme needs a key, a label and its settings."], v.name)
        return false
    end
    local settings = {}
    for k, value in pairs(spec.settings) do
        if not THEME_KEYS[k] then
            chat(L["%s: a theme can only set look settings, not %s."], v.name, tostring(k))
        else
            local ok, why = themeValue(k, value)
            if ok == nil then chat(L["%s: the theme's %s was left out: %s."], v.name, k, why)
            else settings[k] = ok end
        end
    end
    local full = v.name .. ":" .. key
    if not themes[full] then
        themeOrder[#themeOrder + 1] = full
        Report.Count(v.name, "themes")
    end
    themes[full] = { key = full, label = spec.label, desc = str(spec.desc), owner = v.name,
                     preview = str(spec.preview), settings = settings }
    DUI.Fire("ThemesChanged")
    return true
end

-- Every look key back to its default: what Daylight's own card applies.
local function daylightSettings()
    local out = {}
    for k in pairs(THEME_KEYS) do out[k] = DUI.DB.GENERAL_DEFAULTS[k] end
    return out
end

-- The settings a theme sets ("daylight" for Daylight's own), or nil.
function Report.ThemeSettings(key)
    if key == "daylight" then return daylightSettings() end
    return themes[key] and themes[key].settings
end

-- Whether everything the theme sets is what the player has now.
function Report.ThemeInUse(key)
    local settings = Report.ThemeSettings(key)
    if not settings then return false end
    for k, value in pairs(settings) do
        if k == "soundKinds" then
            for kind, mode in pairs(value) do
                if DUI:Get("general", "soundKinds." .. kind) ~= mode then return false end
            end
        elseif not sameValue(DUI:Get("general", k), value) then
            return false
        end
    end
    return true
end

-- Applies a theme (1.21): sets its look settings, at once. Daylight UI repaints
-- once, after any fight. The Themes row asks the player first; a plugin
-- calling this from its own button should too. false for an unknown theme.
function API.ApplyTheme(key)
    local settings = Report.ThemeSettings(key)
    if not settings then return false end
    for k, value in pairs(settings) do
        if k == "soundKinds" then
            for kind, mode in pairs(value) do DUI:Set("general", "soundKinds." .. kind, mode) end
        else
            DUI:Set("general", k, copyValue(value))
        end
    end
    DUI.Fire("ThemeApplied", key)
    return true
end

-- The themes a player can pick (1.21), Daylight first: a list of { key, label, owner }.
function API.Themes()
    local out = { { key = "daylight", label = "Daylight" } }
    for _, t in ipairs(Report.Themes()) do out[#out + 1] = { key = t.key, label = t.label, owner = t.owner } end
    return out
end

-- Setup guide pages (1.7): me.AddSetupStep({ id, title, desc, groups,
-- onFinish, quick }), after Daylight UI's own pages. groups are the guide's
-- own (rows = { { scope, key } }, cards...) over options of the plugin's
-- module; onFinish runs on Finish (set up another addon there). Since 1.10 a
-- page may show its own text, image, buttons or build(holder, width) too.
function View.AddSetupStep(v, def)
    local Pages = DUI.InstallerPages
    if not Pages then return false end
    local ok, why = Pages.AddStep(v.name, def)
    if not ok then
        chat(L["%s: the setup step was left out (%s)."], v.name, tostring(why))
        return false
    end
    Report.Count(v.name, "steps")
    return true
end

-- A plugin's own setup guide (1.10): me.AddInstaller({ title, version,
-- account, pages, onFinish, reload }), shown after Daylight UI's own guide,
-- like ElvUI plugins' installers. pages are AddSetupStep's (groups, text,
-- image, buttons, build). me.ShowInstaller() opens it again.
function View.AddInstaller(v, spec)
    local PI = DUI.InstallerPlugins
    local had = PI.list[v.name] ~= nil
    local ok, why = PI.Add(v.name, spec)
    if not ok then
        chat(L["%s: the setup guide was left out (%s)."], v.name, tostring(why))
        return false
    end
    if not had then Report.Count(v.name, "guides") end
    return true
end

function View.ShowInstaller(v)
    return DUI.InstallerPlugins.Show(v.name)
end
-- The version of the plugin's guide this character went through (1.24), 0
-- for never: to tell a fresh install from an update before showing it.
function View.InstallerSeen(v)
    local PI = DUI.InstallerPlugins
    if not (PI and PI.SeenVersion and DUI.loggedIn) then return 0 end
    return PI.SeenVersion(v.name)
end

-- The profile import box (1.24), for a plugin that hands out a profile
-- string. Opens empty: the player pastes. False before login or in a fight.
function API.OpenImport()
    if not DUI.loggedIn or InCombatLockdown() then return false end
    local P = DUI.Profiles
    if type(P) ~= "table" or type(P.ShowImport) ~= "function" then return false end
    return DUI.SafeCall(P.ShowImport) ~= false
end

-- Quest menu rows (1.11): me.AddQuestMenu(key, { label, onClick, show? })
-- adds a row to the right-click menu of a quest, in the tracker and in the
-- quest journal. label is a string or fn(quest) -> string; show(quest) -> false
-- leaves it out for that quest; onClick(quest) runs on a click. quest =
-- { questID, title, level, zone, state ("active", "ready", "failed") }, a
-- fresh copy each time.
local questMenu = {}
function View.AddQuestMenu(v, key, spec)
    local label = type(spec) == "table" and spec.label
    if not str(key) or not (str(label) or type(label) == "function") or type(spec.onClick) ~= "function"
            or (spec.show ~= nil and type(spec.show) ~= "function") then
        chat(L["%s: a quest menu row needs a key, a label and an onClick function."], v.name)
        return false
    end
    local full = "plugin:" .. v.name .. ":" .. key
    local e = { key = full, label = label, onClick = spec.onClick, show = spec.show, owner = v.name }
    for i, x in ipairs(questMenu) do
        if x.key == full then questMenu[i] = e; return true end
    end
    questMenu[#questMenu + 1] = e
    Report.Count(v.name, "questmenu")
    return true
end
function View.RemoveQuestMenu(v, key)
    local full = "plugin:" .. v.name .. ":" .. tostring(key)
    for i, x in ipairs(questMenu) do
        if x.key == full then
            table.remove(questMenu, i)
            Report.Count(v.name, "questmenu", nil, -1)
            return true
        end
    end
    return false
end

local function questFacts(q)
    return { questID = q.id, title = q.title, level = q.level, zone = q.zone, state = q.state }
end

-- Adds the plugins' rows for quest q to a menu's keys and text (each plugin's
-- answer guarded, a broken one just left out). Returns true when it added any.
function Report.QuestMenu(q, keys, text)
    local added = false
    for _, e in ipairs(questMenu) do
        local ok, shown = true, true
        if e.show then ok, shown = callAs(e.owner, e.show, questFacts(q)) end
        if ok and shown ~= false then
            local label = e.label
            if type(label) == "function" then
                local fine, got = callAs(e.owner, label, questFacts(q))
                label = fine and str(got) or nil
            end
            if label then
                keys[#keys + 1] = e.key
                text[e.key] = label
                added = true
            end
        end
    end
    return added
end

-- A click on a plugin's row: false when the key isn't one.
function Report.QuestMenuClick(k, q)
    for _, e in ipairs(questMenu) do
        if e.key == k then
            callAs(e.owner, e.onClick, questFacts(q))
            return true
        end
    end
    return false
end

-- Quest title slots (1.22): me.AddQuestSlot(key, { width, draw, show? }) keeps
-- width pixels (0 to 64) free at the right end of each quest's title in the
-- tracker and hands draw(slot, quest) a plain frame of that size there after
-- every layout. show(quest) returning false leaves that quest's title its full
-- width and the slot hidden. The tracker's own rows are not protected, so the
-- slot moves with them in a fight; anything secure on it would be blocked.
Report.QUEST_SLOT_MAX = 64
local questSlots = {}
local function questSlotsChanged() DUI.Fire("QuestSlotsChanged") end

function View.AddQuestSlot(v, key, spec)
    local w = type(spec) == "table" and spec.width
    if not str(key) or type(w) ~= "number" or w < 0 or w > Report.QUEST_SLOT_MAX or type(spec.draw) ~= "function"
            or (spec.show ~= nil and type(spec.show) ~= "function") then
        chat(L["%s: a quest slot needs a key, a width from 0 to 64 and a draw function."], v.name)
        return false
    end
    local full = v.name .. ":" .. key
    local e = { key = full, width = math.floor(w + 0.5), draw = spec.draw, show = spec.show, owner = v.name }
    local found = false
    for i, x in ipairs(questSlots) do
        if x.key == full then questSlots[i] = e; found = true end
    end
    if not found then
        questSlots[#questSlots + 1] = e
        Report.Count(v.name, "questslots")
    end
    questSlotsChanged()
    return true
end

function View.RemoveQuestSlot(v, key)
    local full = v.name .. ":" .. tostring(key)
    for i, x in ipairs(questSlots) do
        if x.key == full then
            table.remove(questSlots, i)
            Report.Count(v.name, "questslots", nil, -1)
            questSlotsChanged()
            return true
        end
    end
    return false
end

-- Lays the tracker out again, so every slot's draw runs with the plugin's new state.
function View.RefreshQuestSlots(v)
    questSlotsChanged()
    return true
end

-- The slots quest q shows, in the order plugins added them: a list of
-- { key, w } (plain data, so the tracker can tell a layout changed), or nil.
function Report.QuestSlots(q)
    local list
    for _, e in ipairs(questSlots) do
        local ok, shown = true, true
        if e.show then ok, shown = callAs(e.owner, e.show, questFacts(q)) end
        if ok and shown ~= false then
            list = list or {}
            list[#list + 1] = { key = e.key, w = e.width }
        end
    end
    return list
end

-- Runs a slot's draw for quest q; false when the slot is gone or draw errored.
function Report.QuestSlotDraw(key, slot, q)
    for _, e in ipairs(questSlots) do
        if e.key == key then return (callAs(e.owner, e.draw, slot, questFacts(q))) end
    end
    return false
end

-- Tooltip lines (1.7): me.AddTooltipLines(kind, fn(lines, data)), kind
-- "unit" (data.unit), "item" (data.link, data.itemID) or "spell"
-- (data.spellID); 1.12 adds "world" (data.name) and "compare" (an equipped
-- item's compare tooltip, as item), and data.style ("rich" or "simple").
-- lines.Line(label, value, color), lines.Text(text, color), lines.Hint(text),
-- lines.Gap(); 1.12: lines.Row, Bar, Tag, Section, Tiles; 1.31: lines.Chip (a
-- compare card's "If you swap" row). Runs after Daylight UI's own lines.
local tooltipLines = { unit = {}, item = {}, spell = {}, world = {}, compare = {} }
function Report.TooltipLines(kind) return tooltipLines[kind] end
function View.AddTooltipLines(v, kind, fn)
    local list = tooltipLines[kind]
    if not list or type(fn) ~= "function" then
        chat(L["%s: tooltip lines need a kind (unit, item, spell, world or compare) and a function."], v.name)
        return nil
    end
    local e = { fn = fn, owner = v.name, kind = kind, tooltipLines = true }
    list[#list + 1] = e
    Report.Count(v.name, "tooltips")
    return e
end
function Report.DropTooltipLines(e)
    local list = tooltipLines[e.kind]
    for i, x in ipairs(list or {}) do
        if x == e then
            table.remove(list, i)
            Report.Count(e.owner, "tooltips", nil, -1)
            return
        end
    end
end

-- Shop filters (1.7): me.FilterShop(fn(item) -> false to leave it out) on
-- the vendor window's shelf, before its tiles are drawn. item = { index,
-- name, link, texture, price, stack, quality, usable... } as the shelf has it.
local shopFilters = {}
function View.FilterShop(v, fn)
    if type(fn) ~= "function" then return nil end
    local e = { fn = fn, owner = v.name, shopFilter = true }
    shopFilters[#shopFilters + 1] = e
    Report.Count(v.name, "filters")
    API.RefreshShop()
    return e
end
function Report.FilterShop(list)
    if #shopFilters == 0 or type(list) ~= "table" then return list end
    local out = {}
    for _, item in ipairs(list) do
        local stay = true
        for _, e in ipairs(shopFilters) do
            box = nil
            if DUI.SafeCallAs(e.owner, keep, e.fn, item) and box == false then stay = false break end
        end
        if stay then out[#out + 1] = item end
    end
    return out
end
local function dropShopFilter(e)
    for i, x in ipairs(shopFilters) do
        if x == e then
            table.remove(shopFilters, i)
            Report.Count(e.owner, "filters", nil, -1)
            API.RefreshShop()
            return
        end
    end
end
Report.DropShopFilter = dropShopFilter

-- DaylightMogul's vendor window, when it stands in for ours (DUI.vendorMogul),
-- is the shelf plugins see: its tiles are "shoptile" frames (API.ShopItem,
-- GetPart, FrameStyled, as ours) and FilterShop runs on its list. Mogul's
-- Bridge/Shop.lua calls these, pinned by tests/test_mogul_contract.lua.
--   MogulShop.Hook(parts, refill)  parts(tile) -> { icon, name }; refill() fills its shelf again
--   MogulShop.Tiles(list)          after each fill: { { frame, tab, index, id, link } } on show
--   MogulShop.Clear()              its window closed
--   MogulShop.Filter(items)        the shelf without what plugins leave off
local MogulShop = {}
DUI.MogulShop = MogulShop
local mogulRefill
function MogulShop.Hook(parts, refill)
    if type(parts) ~= "function" or type(refill) ~= "function" then return end
    mogulRefill = refill
    Report.Parts("shoptile", parts)
    Report.Repainter("shoptile", refill, true)
end
function MogulShop.Tiles(list)
    for _, t in ipairs(type(list) == "table" and list or {}) do
        if type(t) == "table" and type(t.frame) == "table" and (t.tab == "buy" or t.tab == "buyback") and t.index then
            Report.Row("shoptile", t.frame, t.tab .. ":" .. t.index,
                { tab = t.tab, index = t.index, id = t.id, link = t.link }, false)
        end
    end
    Report.ListDone("shoptile")
end
function MogulShop.Clear() Report.ListClear("shoptile") end
function MogulShop.Filter(items) return Report.FilterShop(items) end

-- Fills the vendor window's shelf again (a plugin's filter changed).
function API.RefreshShop()
    if mogulRefill then DUI.SafeCall(mogulRefill) end
    local Npc = DUI.Npc
    local Shop = type(Npc) == "table" and Npc.Shop
    if type(Shop) == "table" and type(Shop.Refresh) == "function" then DUI.SafeCall(Shop.Refresh, true) end
end

-- Whether one of the plugin's parts shows its sample now (1.7): unlock mode,
-- or test mode with its test part ticked.
function View.IsPreviewing(v, key)
    if API.IsUnlocked() then return true end
    if DUI.testMode ~= true or not str(key) then return false end
    return DUI.TestPartShown(prefixed(v, key)) == true
end

-- Stops Daylight UI placing one of the plugin's movers while the plugin docks
-- it to something itself (1.7). Its saved spot stays, and unlock mode shows
-- no handle for it until it's given back (suspended false).
-- The player's click-cast bindings on a plugin's own secure unit button, or
-- on every button of its group header (1.25). Written out of combat, again
-- whenever the bindings change; a header hands them to buttons it makes in
-- a fight. With Clique loaded the frame goes in Clique's list instead.
function View.ClickCast(v, frame)
    local mod = DUI:GetModule("UnitFrames")
    local cc = mod and mod.enabled and mod.ns and mod.ns.ClickCast
    if not cc or type(frame) ~= "table" then return false end
    local ok, added = DUI.SafeReturn(cc.AddFrame, frame)
    if not (ok and added) then return false end
    return { clickCast = true, frame = frame, cc = cc, owner = v.name }
end

-- A row of auras on the plugin's frame (1.25), built and styled by Daylight
-- UI as a unit frame's row: the client's own container, the player's aura
-- lists and look, secret-safe in every fight. The plugin places the holder
-- it gets; holder.SetUnit(unit) points it at someone else.
function View.AuraRow(v, parent, unit, opts)
    local mod = DUI:GetModule("UnitFrames")
    local auras = mod and mod.enabled and mod.ns and mod.ns.Auras
    if not (auras and type(parent) == "table" and type(parent.GetObjectType) == "function") then return nil end
    local ok, row = DUI.SafeReturn(auras.PluginRow, parent, unit, opts)
    return ok and row or nil
end

-- Daylight UI's aura lists, for an AuraRow's hide and only: { id, name, mode }.
function API.AuraLists()
    local AL = DUI.AuraLists
    local out = {}
    if not AL then return out end
    for _, id in ipairs(AL.All()) do out[#out + 1] = { id = id, name = AL.Label(id), mode = AL.ModeOf(id) } end
    return out
end

-- The plugin's own movers (1.25): its size (the mouse wheel's step, 0.5 to
-- 2), back to its default spot and size, and saved where it stands after the
-- plugin resized it (the corner the player pinned stays put). Only movers the
-- plugin registered: Daylight UI's own pieces are the player's layout.
local function ownMover(v, key)
    if not str(key) then return nil end
    local full = prefixed(v, key)
    return DUI.Movers.Get(full) and full or nil
end
function View.SetMoverScale(v, key, scale)
    local full = ownMover(v, key)
    if not full or type(scale) ~= "number" or scale ~= scale or not DUI.Movers.Scalable(full) then return false end
    return DUI.SafeCallAs(v.name, DUI.Movers.SetPieceScale, full, scale) ~= false
end
function View.ResetMover(v, key)
    local full = ownMover(v, key)
    if not full then return false end
    return DUI.SafeCallAs(v.name, DUI.Movers.Reset, full) ~= false
end
function View.SaveMover(v, key)
    local full = ownMover(v, key)
    if not full then return false end
    -- Still on its default spot: nothing to save, it follows the default.
    if not DUI.Movers.Valid(DUI.DB.Positions()[full]) then return true end
    return DUI.SafeCallAs(v.name, DUI.Movers.Save, full, true) ~= false
end

function View.SuspendMover(v, key, suspended)
    if not str(key) then return false end
    return DUI.SafeCallAs(v.name, DUI.Movers.Suspend, prefixed(v, key), suspended and true or false)
end

-- A temporary value for one of Daylight UI's settings (1.7), as a fishing
-- mode hiding the fishing water while it runs. Never saved: the player's own
-- value is back on API.Off(handle), at logout, and the moment the player
-- changes that setting themself (they win).
-- 1.23: a table of settings in one call (one redraw per module), tables such
-- as colors, and a module that isn't up yet (before login) gets them once it
-- is. Each value the player had is also written to the saved root's
-- pluginHolds while it's held, so a crash (no logout) can't leave the
-- plugin's value in their profile: the next login puts theirs back first.
local overrides = {}       -- applied: { scope, path, value, was, owner }
local queued = {}          -- waiting for their module: { scope, path, value, owner }
local overriding = false
local function overrideKey(o) return o.scope .. "\1" .. o.path end
local function copyValue(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = copyValue(x) end
    return t
end
local function holds()
    local root = DUI.DB.Root()
    if type(root.pluginHolds) ~= "table" then root.pluginHolds = {} end
    local name = DUI.DB.ActiveName() or "?"
    local mine = root.pluginHolds[name]
    if type(mine) ~= "table" then mine = {}; root.pluginHolds[name] = mine end
    return mine
end
local function forgetHold(o)
    local root = DUI.DB.Root()
    local mine = type(root.pluginHolds) == "table" and root.pluginHolds[DUI.DB.ActiveName() or "?"]
    if type(mine) ~= "table" then return end
    mine[overrideKey(o)] = nil
    if next(mine) == nil then root.pluginHolds[DUI.DB.ActiveName() or "?"] = nil end
    if next(root.pluginHolds) == nil then root.pluginHolds = nil end
end
local function putBack(o)
    overriding = true
    DUI.WithSource("hold", DUI.SafeCall, DUI.Set, DUI, o.scope, o.path, copyValue(o.was))
    overriding = false
    forgetHold(o)
end
local function isUp(scope)
    if not DUI.loggedIn then return false end
    if scope == "general" then return true end
    local mod = DUI:GetModule(scope)
    return mod ~= nil and mod.enabled == true
end
-- quiet: the module is starting and hasn't drawn anything yet, so the value
-- goes straight into its settings and it is built with it from the start.
local function rawSet(scope, path, value)
    local t = scope == "general" and DUI.DB.General() or DUI:GetModule(scope).db
    DUI.DB.SetPath(t, path, value)
end
local function apply(o, quiet)
    o.was = copyValue(DUI:Get(o.scope, o.path))
    holds()[overrideKey(o)] = { scope = o.scope, path = o.path, was = copyValue(o.was) }
    overrides[#overrides + 1] = o
    overriding = true
    local ok
    if quiet then
        ok = DUI.SafeCallAs(o.owner, rawSet, o.scope, o.path, copyValue(o.value))
    else
        ok = DUI.WithSource("hold", DUI.SafeCallAs, o.owner, DUI.Set, DUI, o.scope, o.path, copyValue(o.value))
    end
    overriding = false
    if not ok then
        table.remove(overrides)
        forgetHold(o)
    end
    return ok
end
local function heldBy(scope, path)
    local key = scope .. "\1" .. path
    for _, x in ipairs(overrides) do if overrideKey(x) == key then return x end end
    for _, x in ipairs(queued) do if overrideKey(x) == key then return x end end
end
-- Set while a module is coming up: a hold made then waits in the queue, which
-- Report.ModuleUp puts straight into the settings before the module builds.
local queueing = false
local resolveMeterStandIns
local function overrideOne(v, scope, path, value)
    if not str(path) then return nil end
    local o = { scope = scope, path = path, value = copyValue(value), owner = v.name, override = true }
    -- Two plugins on one setting: the first keeps it.
    local x = heldBy(scope, path)
    if x then
        if x.owner ~= v.name then chat(L["%s and %s both want to change %s; %s keeps it."], x.owner, v.name, path, x.owner) end
        return nil
    end
    if queueing or not isUp(scope) then
        queued[#queued + 1] = o
        return o
    end
    if not apply(o) then return nil end
    return o
end
function View.Override(v, scope, path, value)
    if not str(scope) or not DUI:GetModule(scope) and scope ~= "general" then return nil end
    if type(path) ~= "table" then return overrideOne(v, scope, path, value) end
    -- Many at once: one handle, and the module redraws once for all of them.
    local handle = { override = true, parts = {}, owner = v.name }
    local keys = {}
    for k in pairs(path) do if str(k) then keys[#keys + 1] = k end end
    table.sort(keys)
    DUI.Batch(function()
        for _, k in ipairs(keys) do
            local o = overrideOne(v, scope, k, path[k])
            if o then handle.parts[#handle.parts + 1] = o end
        end
    end)
    if #handle.parts == 0 then return nil end
    return handle
end
local function dropOne(o, restore)
    for i, x in ipairs(queued) do
        if x == o then table.remove(queued, i) return end
    end
    for i, x in ipairs(overrides) do
        if x == o then
            table.remove(overrides, i)
            if restore then putBack(o) else forgetHold(o) end
            return
        end
    end
end
local function dropOverride(o, restore)
    if o.parts then
        DUI.Batch(function() for _, p in ipairs(o.parts) do dropOne(p, restore) end end)
        return
    end
    dropOne(o, restore)
end
Report.DropOverride = dropOverride
-- The plugin holding one setting now, by its name (the options rows say so).
function Report.HeldBy(scope, path)
    if not (str(scope) and str(path)) then return nil end
    for _, x in ipairs(overrides) do
        if x.scope == scope and x.path == path then
            local p = DUI.Plugins and DUI.Plugins.list[x.owner]
            return p and p.title or x.owner
        end
    end
end
-- A module is coming up (Core's EnableModule, before its OnEnable; "general"
-- at login, before any module): first what a crash left held put back, then
-- what waited for it, both straight into its settings so it's built with them.
function Report.ModuleUp(scope)
    -- The meter windows' settings exist from now on: hold the ones stood in for.
    if scope == "InfoPanel" and resolveMeterStandIns then
        queueing = true
        DUI.SafeCall(resolveMeterStandIns)
        queueing = false
    end
    local root = DUI.DB.Root()
    local mine = type(root.pluginHolds) == "table" and root.pluginHolds[DUI.DB.ActiveName() or "?"]
    if type(mine) == "table" then
        overriding = true
        for key, h in pairs(mine) do
            if type(h) == "table" and h.scope == scope and str(h.path) then
                DUI.SafeCall(rawSet, scope, h.path, copyValue(h.was))
                mine[key] = nil
            end
        end
        overriding = false
        forgetHold({ scope = "", path = "" })
    end
    local due = {}
    for i = #queued, 1, -1 do
        if queued[i].scope == scope then table.insert(due, 1, table.remove(queued, i)) end
    end
    for _, o in ipairs(due) do apply(o, true) end
end
DUI.On("SettingChanged", function(scope, path)
    if overriding then return end
    for i = #overrides, 1, -1 do
        local o = overrides[i]
        if o.scope == scope and o.path == path then
            table.remove(overrides, i)
            forgetHold(o)
        end
    end
end)
DUI.RegisterEvent("PLAYER_LOGOUT", function()
    for i = #overrides, 1, -1 do putBack(overrides[i]) end
end)

-- A plugin drawing a piece of Daylight UI its own way (1.23, more in 1.24):
-- Daylight UI's piece steps aside, and the game's own (which comes back
-- whenever Daylight UI's is off) stays hidden too. Pieces with a switch are
-- turned off with it for as long as it's held, like Override; the buff and
-- debuff bars and the campfire's count step aside on their own, told by
-- the "StandInChanged" callback. API.Off(handle) gives it back.
local STAND_INS = {
    player = { "UnitFrames", "player.enabled" }, target = { "UnitFrames", "target.enabled" },
    targettarget = { "UnitFrames", "targettarget.enabled" }, pet = { "UnitFrames", "pet.enabled" },
    focus = { "UnitFrames", "focus.enabled" }, focustarget = { "UnitFrames", "focustarget.enabled" },
    pettarget = { "UnitFrames", "pettarget.enabled" },
    party = { "UnitFrames", "party.enabled" }, raid = { "UnitFrames", "raid.enabled" },
    playerCastbar = { "UnitFrames", "playerCastbar.enabled" },
    targetCastbar = { "UnitFrames", "targetCastbar.enabled" },
    swing = { "UnitFrames", "swing.enabled" },
    xpbar = { "InfoPanel", "xp.enabled" },
    threat = { "InfoPanel", "threat.enabled" },
    meter = "meter",
    combattext = { "general", "sct.enabled" },
    buffs = false, debuffs = false, campfireCount = false,
    -- 1.26: the chat's panels, tab rows, header icons and typing box shell.
    chat = false,
}
API.STAND_INS = {}
for what in pairs(STAND_INS) do API.STAND_INS[#API.STAND_INS + 1] = what end
table.sort(API.STAND_INS)
local standIns = {} -- what -> handle
function Report.StoodIn(what) return standIns[what] ~= nil end

-- The meter windows (1.25): "meter" is every damage meter and fight summary
-- window, the player's own included, and "meter:<id>" one of them. A window's
-- settings only exist once the info panel is up, and the player adds and
-- removes windows, so each handle's holds are worked out again then.
local function meterModule()
    local mod = DUI:GetModule("InfoPanel")
    if not (mod and mod.enabled and type(mod.db) == "table" and mod.ns and mod.ns.Windows) then return nil end
    return mod
end
local function meterPaths(h, mod)
    local W, want = mod.ns.Windows, {}
    for _, e in ipairs(W.List(mod.db)) do
        local kind = e.kind or "meter"
        local all = h.window == nil and (kind == "meter" or kind == "summary")
        if (all or e.id == h.window) and type(e.cfg) == "table" then want[e.path .. ".enabled"] = true end
    end
    return want
end
local function resolveMeter(h)
    local mod = meterModule()
    if not mod or h.gone then return end
    local want = meterPaths(h, mod)
    for path, o in pairs(h.holds) do
        -- A window the player removed: let it go without putting the value
        -- back, which would bring its settings back to life.
        if not want[path] then
            dropOverride(o, false)
            h.holds[path] = nil
        end
    end
    for path in pairs(want) do
        if not h.holds[path] then h.holds[path] = overrideOne(h.view, "InfoPanel", path, false) end
    end
end
resolveMeterStandIns = function()
    for _, h in pairs(standIns) do
        if h.holds then resolveMeter(h) end
    end
end
DUI.On("MeterWindowsChanged", resolveMeterStandIns)

local function standInMeter(v, what)
    local window = what:match("^meter:(.+)$")
    if what ~= "meter" and not window then return nil end
    local mod = meterModule()
    if window and mod and not mod.ns.Windows.Get(mod.db, window) then return nil end
    local h = { standIn = true, what = what, owner = v.name, view = v, window = window, holds = {} }
    standIns[what] = h
    resolveMeter(h)
    DUI.Fire("StandInChanged", what, true)
    return h
end

function View.StandIn(v, what)
    if str(what) and (what == "meter" or what:find("^meter:")) then
        local x = standIns[what]
        if x then
            if x.owner ~= v.name then chat(L["%s and %s both want to change %s; %s keeps it."], x.owner, v.name, what, x.owner) end
            return nil
        end
        return standInMeter(v, what)
    end
    local switch = str(what) and STAND_INS[what]
    if switch == nil then return nil end
    -- A unit frame listed as plain true turns off its own switch.
    if switch == true then switch = { "UnitFrames", what .. ".enabled" } end
    local x = standIns[what]
    if x then
        if x.owner ~= v.name then chat(L["%s and %s both want to change %s; %s keeps it."], x.owner, v.name, what, x.owner) end
        return nil
    end
    local h = { standIn = true, what = what, owner = v.name }
    standIns[what] = h
    if switch then h.held = View.Override(v, switch[1], switch[2], false) end
    DUI.Fire("StandInChanged", what, true)
    return h
end
function Report.DropStandIn(h)
    if standIns[h.what] ~= h then return end
    standIns[h.what] = nil
    if h.held then dropOverride(h.held, true) end
    if h.holds then
        h.gone = true
        DUI.Batch(function()
            for _, o in pairs(h.holds) do dropOverride(o, true) end
        end)
        h.holds = {}
    end
    DUI.Fire("StandInChanged", h.what, false)
end

-- A game frame a plugin's own pieces replace (1.24), hidden the way Daylight
-- UI hides the game's frames: moved under a hidden parent, never a hook on
-- its methods. A protected frame waits for the fight to end, both ways.
-- Looked at again as the world loads, in case the game moved it back.
local parked = {} -- frame -> handle
local parkParent
local function parkedUnder()
    if not parkParent then
        parkParent = CreateFrame("Frame", "DaylightUIPluginParked", UIParent)
        parkParent:Hide()
    end
    return parkParent
end
local function daylights(frame)
    for _, frames in pairs(made) do
        if frames[frame] ~= nil then return true end
    end
    local name = frame.GetName and frame:GetName()
    return type(name) == "string" and name:find("^DaylightUI") ~= nil
end
local function waits(frame) return frame:IsProtected() and InCombatLockdown() end
local park
park = function(h)
    if h.dead then return end
    local f = h.frame
    if waits(f) then
        DUI.AfterCombat(function() park(h) end, "plugin:park:" .. tostring(f))
        return
    end
    local under = parkedUnder()
    if f:GetParent() == under then return end
    if not h.parked then h.parent, h.parked = f:GetParent(), true end
    f:SetParent(under)
end
local function unpark(h)
    local f = h.frame
    if waits(f) then
        DUI.AfterCombat(function() unpark(h) end, "plugin:park:" .. tostring(f))
        return
    end
    if h.parked and f:GetParent() == parkParent then f:SetParent(h.parent) end
    h.parked = nil
end
function View.HideGameFrame(v, frame)
    if type(frame) == "string" then frame = _G[frame] end
    if type(frame) ~= "table" or type(frame.GetObjectType) ~= "function" or type(frame.SetParent) ~= "function" then
        return nil
    end
    if frame.IsForbidden and frame:IsForbidden() then return nil end
    if frame == UIParent or frame == WorldFrame or daylights(frame) then return nil end
    local x = parked[frame]
    if x then
        if x.owner ~= v.name then
            chat(L["%s and %s both want to change %s; %s keeps it."], x.owner, v.name, tostring(frame:GetName() or "a frame"), x.owner)
        end
        return nil
    end
    local h = { gameFrame = true, frame = frame, owner = v.name }
    parked[frame] = h
    park(h)
    return h
end
function Report.DropGameFrame(h)
    if h.dead or parked[h.frame] ~= h then return end
    h.dead = true
    parked[h.frame] = nil
    unpark(h)
end
DUI.RegisterEvent("PLAYER_ENTERING_WORLD", function()
    for _, h in pairs(parked) do park(h) end
end)

-- The campfire (1.23). Events CampfireShown (isPreview) and CampfireHidden
-- (snap) come from the scene itself; this says where it stands.
local function campfire()
    local mod = DUI:GetModule("QoL")
    local C = mod and mod.enabled and type(mod.ns) == "table" and mod.ns.Campfire
    return type(C) == "table" and C or nil
end
-- { state = "idle" | "sitting" | "resting", timeLeft = seconds of the minute or nil }.
function API.Campfire()
    local C = campfire()
    if not C then return { state = "idle" } end
    return { state = C.state or "idle", timeLeft = C.TimeLeft and C.TimeLeft() or nil }
end
-- A plugin's fade areas (its RegisterFade keys) go with the fire, as the
-- action bars and unit frames do. Off unless the plugin asks.
local campfireHush = {} -- plugin name -> its prefix
function Report.CampfireHushes()
    local out = {}
    for _, p in pairs(campfireHush) do out[#out + 1] = p end
    table.sort(out)
    return out
end
function View.HushWithCampfire(v, on)
    campfireHush[v.name] = on ~= false and ("plugin." .. v.name .. ".") or nil
    local C = campfire()
    if C and C.Rehush then DUI.SafeCall(C.Rehush) end
    return true
end

-- Every fading area (Daylight UI's and plugins'), in order: { key, scope,
-- path, float }. Read one's choices with API.GetSetting(scope, path .. ".mode").
function API.FadeAreas()
    return DUI.Fade and DUI.Fade.Areas and DUI.Fade.Areas() or {}
end
-- One fade choice for every area at once, saved as the player's own pick:
-- only for a control the player uses on a plugin's page. field = "mode",
-- "alpha", "mouseover", "target" or "delay".
function API.SetFadeAll(field, value)
    local F = DUI.Fade
    if not (F and F.SetAll) then return false end
    if field == "mode" then
        local known = false
        for _, m in ipairs(F.MODE_ORDER) do if m == value then known = true end end
        if not known then return false end
    end
    return F.SetAll(field, value)
end

-- A plugin's own settings (1.23), in its own modules (RegisterModule with
-- plugin = its name). Get also works before login, while the plugin's files
-- load, reading what's saved (or the default once the module is registered).
local function ownModule(v, module)
    if not str(module) then return nil, false end
    local mod = DUI:GetModule(module)
    if mod and mod.plugin ~= v.name then return nil, false end
    return mod, true
end
function View.Get(v, module, path)
    local mod, mine = ownModule(v, module)
    if not (mine and str(path)) then return nil end
    if mod and mod.enabled then return DUI:Get(module, path) end
    local mods = DUI.DB.Active().modules
    local t = type(mods) == "table" and mods[module]
    local val
    if type(t) == "table" then val = DUI.DB.GetPath(t, path) end -- no "and/or": it would drop a saved false
    if val ~= nil then return copyValue(val) end
    if mod and type(mod.defaults) == "table" then return copyValue(DUI.DB.GetPath(mod.defaults, path)) end
    return nil
end
-- Saves one of the plugin's own settings, as its options page would: its
-- module hears it. False before login or for another addon's module.
function View.Set(v, module, path, value)
    local mod, mine = ownModule(v, module)
    if not (mine and mod and mod.enabled and str(path)) then return false end
    return DUI.WithSource("plugin:" .. v.name, DUI.Set, DUI, module, path, value) == true
end

-- The plugin's own font objects (1.26), or their global names: the "game
-- text" option's pass leaves them alone. Returns how many were fonts.
function View.OwnFonts(v, ...)
    local n = 0
    for i = 1, select("#", ...) do
        local obj = select(i, ...)
        if type(obj) == "string" then obj = _G[obj] end
        if DUI.GameFonts.Keep(obj) then n = n + 1 end
    end
    return n
end

-- Daylight UI's settings as its options window shows them (1.26), for a
-- plugin that shows them in a window of its own. A row is found by the
-- setting it saves. Its value is the row's, as the window shows it: a
-- switch with invert gives its shown sense, a bar end menu "straight",
-- "slash" or "backslash" (API.GetSetting and SettingChanged stay the saved
-- value).
local function rowFor(scope, path)
    if not (str(scope) and str(path)) then return nil end
    if scope ~= "general" and not API.IsModuleEnabled(scope) then return nil end
    return DUI.Options.FindRow(scope, path)
end

local function pageHidden(page)
    return page.hidden ~= nil and page.hidden(DUI.Options.Getter(page)) == true
end

-- A menu's choices in the menu's own order: { { key, text } ... }.
local function choiceList(item)
    local values, order
    if item.choices then values, order = item.choices() else values, order = item.values, item.order end
    if type(values) ~= "table" then return nil end
    local out = {}
    for _, k in ipairs(order or DUI.Widgets.SortedKeys(values)) do
        if values[k] ~= nil then out[#out + 1] = { key = k, text = DUI.Options.Text(values[k]) } end
    end
    return out
end

local function describe(row, order)
    local O, page, item = DUI.Options, row.page, row.item
    return O.Within(row, function()
        local t = {
            scope = row.scope, path = row.path, type = item.ends and "ends" or item.type,
            label = O.Label(item), desc = O.Text(item.desc), page = page.id, order = order,
            group = row.group and O.Text(row.group.label) or nil,
            invert = item.invert == true or nil, reload = item.reload == true or nil,
            restart = item.restart ~= nil or nil,
            value = copyValue(O.Get(page, item)), default = copyValue(O.Default(page, item)),
            isDefault = O.IsDefault(page, item), locked = O.Locked(page, item),
            disabled = O.IsDisabled(page, item), hidden = O.IsHidden(page, item) or pageHidden(page),
            heldBy = Report.HeldBy(row.scope, row.path),
        }
        if item.type == "slider" then t.min, t.max, t.step, t.unit = item.min, item.max, item.step, item.unit end
        if item.type == "dropdown" then t.choices = choiceList(item) end
        if item.type == "color" then t.alpha = item.alpha == true or nil end
        return t
    end)
end

-- A meter window's settings path, as a target for its page's rows.
local function meterTarget(window)
    local ns = panelNs()
    local e = ns and ns.Windows and ns.Windows.Get(nil, window)
    return e and (e.path .. ".") or nil
end

-- Every row saving one of scope's settings, in the options window's order.
-- meterWindow: a damage meter window's id (API.MeterWindows), so the Meters
-- page's rows are that window's.
function API.SettingRows(scope, meterWindow)
    if not str(scope) or (scope ~= "general" and not API.IsModuleEnabled(scope)) then return {} end
    local target
    if meterWindow ~= nil then
        target = meterTarget(meterWindow)
        if not target then return {} end
    end
    local out = {}
    for i, row in ipairs(DUI.Options.Rows(scope, target)) do
        local t = describe(row, i)
        if t then out[#out + 1] = t end
    end
    return out
end

-- One row by the setting it saves (a meter window's: its path from
-- API.MeterWindows), or nil when no row saves it.
function API.SettingInfo(scope, path)
    local row = rowFor(scope, path)
    if not row then return nil end
    local order
    for i, r in ipairs(DUI.Options.Rows(scope, path)) do
        if r.item == row.item then order = i break end
    end
    return describe(row, order)
end

function API.GetDefault(scope, path)
    local row = rowFor(scope, path)
    if not row then return nil end
    return copyValue(DUI.Options.Within(row, function() return DUI.Options.Default(row.page, row.item) end))
end

function API.IsDefault(scope, path)
    local row = rowFor(scope, path)
    if not row then return nil end
    return DUI.Options.Within(row, function() return DUI.Options.IsDefault(row.page, row.item) end) == true
end

local function isUnit(n) return type(n) == "number" and n >= 0 and n <= 1 end
local function color(c, alpha)
    if type(c) ~= "table" or not (isUnit(c[1]) and isUnit(c[2]) and isUnit(c[3])) then return nil end
    if alpha and c[4] ~= nil then
        if not isUnit(c[4]) then return nil end
        return { c[1], c[2], c[3], c[4] }
    end
    return { c[1], c[2], c[3] }
end

-- The value to save for a row, as the window would save it, or nil when
-- the row can't take it.
local function rowValue(item, v)
    if item.ends or item.type == "dropdown" then
        for _, c in ipairs(choiceList(item) or {}) do
            if c.key == v then return v end
        end
        return nil
    end
    if item.type == "toggle" then
        if type(v) == "boolean" then return v end
        return nil
    end
    if item.type == "slider" then
        if type(v) ~= "number" or v ~= v or v < item.min or v > item.max then return nil end
        return DUI.Widgets.SnapValue(item, v)
    end
    if item.type == "color" then return color(v, item.alpha) end
    if item.type == "gradient" then
        local lo, hi = type(v) == "table" and color(v.lo), type(v) == "table" and color(v.hi)
        return lo and hi and { lo = lo, hi = hi } or nil
    end
end

-- Why the window wouldn't let the player change a row now, or nil.
local function refused(row)
    local O, page, item = DUI.Options, row.page, row.item
    if O.Locked(page, item) then return "locked" end
    if O.IsHidden(page, item) or pageHidden(page) then return "hidden" end
    if O.IsDisabled(page, item) then return "disabled" end
end

-- Saves one of Daylight UI's settings as the player's own, through its
-- options row: its checks, its reload question, its module told, as a click
-- there. Only from a control the player uses. True, or false and why: "no
-- row", "locked", "hidden", "disabled", "value", "refused".
function View.SetSetting(v, scope, path, value)
    local row = rowFor(scope, path)
    if not row then return false, "no row" end
    local why
    DUI.Options.Within(row, function()
        why = refused(row)
        if why then return end
        local want = rowValue(row.item, value)
        if want == nil then why = "value" return end
        if DUI.WithSource("plugin:" .. v.name, DUI.Options.Set, row.page, row.item, want) ~= true then why = "refused" end
    end)
    if why then return false, why end
    return true
end

-- Puts one back to its default, as the row's reset arrow does.
function View.ResetSetting(v, scope, path)
    local row = rowFor(scope, path)
    if not row then return false, "no row" end
    local why
    DUI.Options.Within(row, function()
        why = refused(row)
        if not why then DUI.WithSource("plugin:" .. v.name, DUI.Options.ResetItem, row.page, row.item) end
    end)
    if why then return false, why end
    return true
end

-- The options window (1.23): opened at a page (an id: "<Module>.<id>", a
-- Daylight UI page, or "plugin:<name>" for the plugin's whole section),
-- scrolled to a setting's row and flashing it. Nothing: just opens it.
function API.OpenOptions(where, setting)
    local P, O = DUI.OptionsPanel, DUI.Options
    if not (P and O) then return false end
    if where ~= nil and not str(where) then return false end
    if where and string.sub(where, 1, 7) == "plugin:" then
        local p = DUI.Plugins.list[string.sub(where, 8)]
        local first = p and DUI.Plugins.FirstPage(p)
        if not first then return false end
        where = first
    end
    if where and not O.GetPage(where) then return false end
    DUI.SafeCall(P.Show, where)
    if where and str(setting) then DUI.SafeCall(P.JumpTo, { setting }) end
    return true
end
-- Redraws the open page, after a plugin changed what its rows show.
function API.RefreshOptions()
    local P = DUI.OptionsPanel
    if P and P.IsShown() then DUI.SafeCall(P.Refresh) end
end
function API.IsOptionsShown()
    local P = DUI.OptionsPanel
    return P ~= nil and P.IsShown() == true
end

-- The setup guide's window is up (Daylight UI's guide or a plugin's).
-- Events SetupShown and SetupClosed.
function API.IsSetupShown()
    local U = DUI.InstallerUI
    return U ~= nil and U.IsShown() == true
end

-- Profile packs (1.23 makes them part of the API): DaylightUI.RegisterPack
-- as API.RegisterPack. me.UsePack(name) switches this character to one of a
-- pack's profiles, creating it the first time; the player's own profiles stay.
-- It takes a reload, which Daylight UI asks for. Returns true, or false and why.
function API.RegisterPack(id, spec) return DUI.RegisterPack(id, spec) end
function View.UsePack(v, name)
    local P = DUI.Profiles
    if not (P and str(name) and P.PackOf(name)) then return false, L["there's no such profile in a pack"] end
    local got, why
    local ok = DUI.SafeCallAs(v.name, function() got, why = P.AddPreset(name) end)
    if not ok then return false end
    if not got then return false, why end
    return DUI.SafeCallAs(v.name, P.Choose, P.CurrentSlot(), got) == true
end

-- Daylight UI's bar animations (Flow, Tide, Comet...) on a plugin's own
-- StatusBar (1.23). kind = "health", "power", "cast" or "swing"; style = one
-- of API.BarMotions()'s keys or "none"; unit = the unit it shows (Tide reacts
-- to its hits and heals). Call again to change it; "none" stops it.
function API.BarMotions()
    local B = DUI.BarFx
    if not B then return {}, {} end
    return B.Choices(false)
end
local MOTION_KINDS = { health = true, power = true, cast = true, swing = true }
function API.BarMotion(bar, kind, style, unit)
    local B = DUI.BarFx
    if not (B and type(bar) == "table" and bar.GetStatusBarTexture and MOTION_KINDS[kind] and str(style)) then return false end
    if style ~= "none" and not B.STYLES[style] then return false end
    if isOurs and isOurs(bar) then return false end
    local cfg = { style = style }
    DUI.SafeCall(B.Track, bar, kind, nil, str(unit), nil, function(key) return cfg[key] end)
    return true
end

-- The client's own font (the one that writes every language, Korean,
-- Chinese and Russian included), for text a plugin's own font can't show.
function API.ClientFont()
    local G = DUI.GameFonts
    return G and G.ClientFont and G.ClientFont() or STANDARD_TEXT_FONT
end

-- The game's typing box and chat menu button over a plugin's own frames
-- (1.26): the box sits over it as over the footer, and the menu button lies
-- unseen over the plugin's icon, so the click and the language pick stay the
-- game's own. One plugin each; API.Off gives them back to Daylight UI's.
local chatPieces = {} -- "input" | "menu" -> handle
local function chatPiece(v, which, frame)
    if type(frame) ~= "table" or type(frame.GetObjectType) ~= "function" then return nil end
    local x = chatPieces[which]
    if x then
        if x.owner ~= v.name then chat(L["%s and %s both want to change %s; %s keeps it."], x.owner, v.name, "chat " .. which, x.owner) end
        return nil
    end
    local mod = DUI:GetModule("Chat")
    local B = mod and type(mod.ns) == "table" and mod.ns.Box
    if type(B) ~= "table" then return nil end
    local h = { chatPiece = true, which = which, owner = v.name, box = B }
    chatPieces[which] = h
    DUI.SafeCallAs(v.name, which == "input" and B.SetInputFrame or B.SetMenuFrame, frame)
    return h
end
function Report.DropChatPiece(h)
    if chatPieces[h.which] ~= h then return end
    chatPieces[h.which] = nil
    DUI.SafeCall(h.which == "input" and h.box.SetInputFrame or h.box.SetMenuFrame, nil)
end
function View.ChatInput(v, frame) return chatPiece(v, "input", frame) end
function View.ChatMenuButton(v, frame) return chatPiece(v, "menu", frame) end

-- The chat box's tabs out of the row while a plugin draws its own (1.23).
-- One plugin at a time; the tabs come back when it says false or logs out.
local chatTabsBy
function View.HideChatTabs(v, on)
    on = on ~= false
    if on and chatTabsBy and chatTabsBy ~= v.name then
        chat(L["%s and %s both want to change %s; %s keeps it."], chatTabsBy, v.name, "chat tabs", chatTabsBy)
        return false
    end
    if not on and chatTabsBy ~= v.name then return false end
    chatTabsBy = on and v.name or nil
    local mod = DUI:GetModule("Chat")
    local B = mod and type(mod.ns) == "table" and mod.ns.Box
    if type(B) ~= "table" or not B.HideTabs then return false end
    DUI.SafeCallAs(v.name, B.HideTabs, on)
    return true
end

-- Icon rows (1.28): hide an icon, give it another place in its row, or
-- another picture and words. Each call holds what it changed until API.Off;
-- one plugin per icon and thing. A row that doesn't exist yet (a second chat
-- panel, a window not opened) takes the hold when it's made.
-- In a block of its own: the file is at Lua's limit of 200 locals.
do
    local function iconHolds(v, row, key, parts)
        if not (str(row) and str(key)) or #parts == 0 then return nil end
        local W = DUI.Widgets
        for _, p in ipairs(parts) do
            local x = W.IconHeld(row, key, p[1])
            if x and x.owner ~= v.name then
                chat(L["%s and %s both want to change %s; %s keeps it."], x.owner, v.name, row .. " " .. key, x.owner)
                return nil
            end
        end
        local h = { iconHold = true, owner = v.name, holds = {} }
        for _, p in ipairs(parts) do h.holds[#h.holds + 1] = W.IconHold(row, key, p[1], p[2], v.name) end
        return h
    end
    function View.HideIcon(v, row, key) return iconHolds(v, row, key, { { "hide", true } }) end
    function View.MoveIcon(v, row, key, place)
        if type(place) ~= "number" then return nil end
        return iconHolds(v, row, key, { { "place", place } })
    end
    -- spec: icon (a texture path, one of Daylight UI's media files, or a function
    -- given the icon's own file, so a two-state icon can have two pictures), tip
    -- and desc (text, or a function). Called again, what's left out goes back.
    local ICON_LOOKS = { "icon", "tip", "desc" }
    function View.SetIcon(v, row, key, spec)
        if type(spec) ~= "table" or not (str(row) and str(key)) then return nil end
        local W, name, parts = DUI.Widgets, v.name, {}
        for _, what in ipairs(ICON_LOOKS) do
            local value = spec[what]
            if type(value) == "function" then
                local fn = value
                value = function(...)
                    local ok, r = callAs(name, fn, ...)
                    if ok then return r end
                end
            end
            if type(value) == "string" and value ~= "" or type(value) == "function" then
                parts[#parts + 1] = { what, value }
            end
        end
        local h = iconHolds(v, row, key, parts)
        if not h then return nil end
        for _, what in ipairs(ICON_LOOKS) do
            local x = spec[what] == nil and W.IconHeld(row, key, what)
            if x and x.owner == name then W.IconDrop(x) end
        end
        return h
    end
end

function View.RegisterTestPart(v, key, label, available)
    if not str(key) then return end
    -- Asked when /dui test lists its checkboxes. Guarded; an error leaves it out.
    local asked
    if type(available) == "function" then
        local name = v.name
        asked = function()
            local ok, r = callAs(name, available)
            if not ok then return false end
            return r
        end
    end
    DUI.RegisterTestPart(prefixed(v, key), label, 2000, asked)
    return true
end

function View.RegisterCommand(v, word, fn, help)
    if not str(word) or type(fn) ~= "function" then return end
    word = string.lower(word)
    if DUI.HasCommand(word) then
        chat(L["%s: /dui %s is already taken."], v.name, word)
        return false
    end
    local name = v.name
    DUI.RegisterCommand(word, function(rest) DUI.SafeCallAs(name, fn, rest) end, help)
    return true
end

-- group = { label, desc?, items }. Rows with a key store it in the plugin's
-- own settings. It always lands in the plugin's own section: on pageId when
-- that is one of the plugin's pages (after the group labeled after), else on
-- the plugin's Settings page. Before login it waits, since the plugin's own
-- module and pages may still be on their way.
function View.AddOptionsGroup(v, pageId, group, after)
    if not str(pageId) or type(group) ~= "table" or type(group.items) ~= "table" then return false end
    local entry = { pageId = pageId, group = group, after = after, name = v.name }
    if not DUI.loggedIn then
        pending[#pending + 1] = entry
        return true
    end
    return (callAs(v.name, placeGroup, entry))
end

-- Skins another addon's window in Daylight UI's look when that addon loads: fn(Kit)
-- runs once it's there (return false to be called again as more addons
-- load). This is the Skins engine's third-party kind: an error in fn names
-- the addon once in chat and stops it. The player gets a switch for it in the
-- plugin's own section. False when the Skins module isn't present. A plugin the game
-- loads before DaylightUI_Skins (name sorts first) has its skin held until
-- Skins loads.
local SKINS_ADDON = "DaylightUI_Skins"
local skinKeys = {}
local skinsWaiting = {} -- defs held until Skins loads

local function skinsReady()
    local Skins = DUI.Skins
    return type(Skins) == "table" and type(Skins.Register) == "function" and Skins or nil
end

-- Installed, enabled for this character and not loaded yet.
local function skinsComing()
    local api = C_AddOns
    if type(api) ~= "table" then return false end
    if api.IsAddOnLoaded and api.IsAddOnLoaded(SKINS_ADDON) then return false end
    if not (api.DoesAddOnExist and api.DoesAddOnExist(SKINS_ADDON)) then return false end
    return DUI.InstallerPages.EnabledFor(SKINS_ADDON) == true
end

local function registerWaiting()
    local Skins = skinsReady()
    if not Skins or #skinsWaiting == 0 then return end
    local list = skinsWaiting
    skinsWaiting = {}
    for _, def in ipairs(list) do Skins.Register(def) end
end

DUI.RegisterEvent("ADDON_LOADED", function(_, name) if name == SKINS_ADDON then registerWaiting() end end)
DUI.On("Login", registerWaiting)

function View.RegisterSkin(v, addon, fn)
    if not str(addon) or type(fn) ~= "function" then return false end
    local key = prefixed(v, addon)
    if skinKeys[key] then return true end
    local Skins = skinsReady()
    -- Its own switch, on the plugin's Settings page. Saved per profile beside
    -- the skins Daylight UI ships; no dots in the key (a path).
    local switch = ("plugin_" .. v.name .. "_" .. addon):gsub("[^%w_]", "_")
    local def = { key = key, addon = addon, label = addon, apply = fn, switch = switch,
        switchSpec = { addon = addon, label = addon, plugin = v.name,
            desc = string.format(L["Its windows in Daylight UI style, dressed by %s."], v.name) } }
    if Skins then
        skinKeys[key] = true
        Skins.Register(def)
        return true
    end
    if not skinsComing() then return false end
    skinKeys[key] = true
    skinsWaiting[#skinsWaiting + 1] = def
    return true
end

-- A plugin panel docked to the profession window's right edge (1.2). It moves,
-- scales, opens and closes with the window, uses the window's shell, and the
-- game's windows beside it make room for it. One per plugin (the same frame
-- each call; a new width is applied). Never shown when Daylight UI's
-- profession window isn't in use (turned off, or DaylightMogul's instead).
function View.AttachCraftPane(v, width)
    if type(width) ~= "number" or width <= 0 then return nil end
    local Craft = DUI.Craft and DUI.Craft.Window
    if type(Craft) ~= "table" or type(Craft.Pane) ~= "function" then return nil end
    return Craft.Pane(v.name, width)
end

function View.On(v, event, fn) return API.On(event, fn, v.name) end

-- One spell's Cooldown Manager moments (1.14). what = a spell id (any rank) or a
-- piece key; handlers by moment, each (spellID, key), proc's with true or false,
-- and changed(state) once now (when the piece shows) and after each of them.
local WATCH = { ready = "CooldownReady", started = "CooldownStarted", usable = "CooldownUsable",
    proc = "CooldownProc", buffUp = "CooldownBuffUp", buffDown = "CooldownBuffDown" }
function View.WatchCooldown(v, what, handlers)
    if not ((type(what) == "number" or str(what)) and type(handlers) == "table") then return nil end
    if next(handlers) == nil then return nil end
    for name, fn in pairs(handlers) do
        if not (WATCH[name] or name == "changed") or type(fn) ~= "function" then
            DUI.Print(string.format(L["%s: WatchCooldown has no moment called %s."], v.name, tostring(name)))
            return nil
        end
    end
    local changed = handlers.changed
    local handle = { cooldownWatch = true, handles = {} }
    for name, event in pairs(WATCH) do
        local fn = handlers[name]
        if fn or changed then
            handle.handles[#handle.handles + 1] = API.On(event, function(sid, key, on)
                local Rows = cdmRows()
                if not (Rows and Rows.Matches(what, sid, key)) then return end
                if fn then fn(sid, key, on) end
                if changed then changed(API.CooldownState(key or sid)) end
            end, v.name)
        end
    end
    if changed then
        local now = API.CooldownState(what)
        if now then DUI.SafeCallAs(v.name, changed, now) end
    end
    return handle
end

-- A burst of XP orbs of the plugin's own (1.17): count orbs from x, y
-- (UIParent units) into the experience bar. It only looks: the bar keeps its
-- value and no event fires. False while the orbs are off.
function View.ShowXPOrbs(v, x, y, count)
    local ns = panelNs()
    if not (ns and ns.XPOrbs) then return false end
    return ns.XPOrbs.Show(x, y, count)
end

-- One proc's moments (1.16): shown, renewed (each with key, stacks), hidden
-- (key), and changed(state) once now and after each of them.
local PROC_WATCH = { shown = "ProcShown", renewed = "ProcRenewed", hidden = "ProcHidden" }
function View.WatchProc(v, key, handlers)
    if not (str(key) and type(handlers) == "table" and next(handlers) ~= nil and procsNs()) then return nil end
    for name, fn in pairs(handlers) do
        if not (PROC_WATCH[name] or name == "changed") or type(fn) ~= "function" then
            DUI.Print(string.format(L["%s: WatchProc has no moment called %s."], v.name, tostring(name)))
            return nil
        end
    end
    local changed = handlers.changed
    local handle = { procWatch = true, handles = {} }
    for name, event in pairs(PROC_WATCH) do
        local fn = handlers[name]
        if fn or changed then
            handle.handles[#handle.handles + 1] = API.On(event, function(k, stacks)
                if k ~= key then return end
                if fn then fn(k, stacks) end
                if changed then changed(API.ProcState(key)) end
            end, v.name)
        end
    end
    if changed then DUI.SafeCallAs(v.name, changed, API.ProcState(key)) end
    return handle
end

-- An alert of the plugin's own (1.16), in Daylight UI's flares: the plugin
-- says when it shows and goes. Its key is "<plugin>:<key>" to everyone else.
local function ownProc(v, key) return str(key) and (v.name .. ":" .. key) or nil end
function View.AddProcAlert(v, key, spec)
    local ns = procsNs()
    local full = ownProc(v, key)
    if not (ns and full and type(spec) == "table") then return false end
    local design, anim = spec.design or "sun", spec.anim or "pulse"
    if not (ns.Data.DESIGNS[design] and ns.Data.ANIMS[anim]) then return false end
    if spec.stacks ~= nil and not (type(spec.stacks) == "number" and spec.stacks >= 1) then return false end
    if spec.sound ~= nil and type(spec.sound) ~= "string" and type(spec.sound) ~= "number" then return false end
    local was = ns.Data.BY[full]
    if was and was.owner ~= v.name then return false end
    ns.Data.AddPlugin({ key = full, class = "PLUGIN", owner = v.name, label = str(spec.name) or key,
        design = design, anim = anim, stacks = spec.stacks and math.floor(spec.stacks) or nil,
        sound = spec.sound, combatOnly = false })
    if ns.Flares.live[full] then ns.Flares.Repaint() end
    return true
end

-- info: left and dur (seconds) for the time drain, stacks. False while Proc
-- Alerts is off or for an alert never added.
function View.ShowProcAlert(v, key, info)
    local ns = procsNs()
    local full = ownProc(v, key)
    local p = ns and full and ns.Data.BY[full]
    if not (p and p.owner == v.name and ns.Flares.holder) then return false end
    if info ~= nil and type(info) ~= "table" then return false end
    info = info or {}
    local left, dur = tonumber(info.left), tonumber(info.dur)
    local f = ns.Flares.Show(full, { left = left, dur = dur or left, stacks = tonumber(info.stacks) })
    return f ~= nil
end

function View.HideProcAlert(v, key)
    local ns = procsNs()
    local full = ownProc(v, key)
    if not (ns and full and ns.Flares.live[full]) then return false end
    ns.Flares.Hide(full)
    return true
end

function View.Paint(v, kind, fn, opts)
    local h = Report.StartPainter(v.name, kind, fn, opts)
    if h then Report.Count(v.name, "paints", kind) end
    return h
end

-- What each plugin changes (shown on the Plugins page), counted as it asks.

local changes = {} -- name -> { paints = { kind = n }, hooks = n, texts = n, defaults = n }
local changeOrder = {}

function Report.Count(name, what, kind, by)
    local c = changes[name]
    if not c then
        c = { paints = {}, hooks = 0, texts = 0, defaults = 0 }
        changes[name] = c
        changeOrder[#changeOrder + 1] = name
    end
    by = by or 1
    if what == "paints" then c.paints[kind] = math.max(0, (c.paints[kind] or 0) + by)
    else c[what] = math.max(0, (c[what] or 0) + by) end
    if DUI.Fire then DUI.Fire("PluginsChanged") end
end

function Report.Changes(name) return changes[name] end
-- Every name that changed something, in the order they first did.
function Report.Changers() return changeOrder end

-- Named hooks (1.3): me.Hook(tbl, "Fn", after), me.Wrap(tbl, "Fn",
-- fn(original, ...)), me.Unhook(handle). Only on Daylight UI's own tables (the
-- core, a module's ns, or a table inside either), never a frame and never the
-- game's, even one Daylight UI keeps a reference to. Several plugins on one function all keep working, each runs under
-- its own name, and a wrap that errors falls back to Daylight UI's own.

local hooked = {} -- tbl -> name -> { orig, wraps = {}, afters = {}, fn }

local function pk(...) return { n = select("#", ...), ... } end

local function isWidget(t)
    local ok, got = pcall(function() return t.GetObjectType end)
    return not ok or type(got) == "function"
end

-- Daylight UI keeps references to some of the game's tables. Those are globals
-- under the game's names, and hooking one would taint the game's own calls.
local function gameTable(tbl)
    for name, v in pairs(_G) do
        if v == tbl and not (type(name) == "string" and name:find("^DaylightUI")) then return true end
    end
    return false
end

-- How far below the core table or a module's ns a plugin can reach to hook.
local HOOK_DEPTH = 4

-- Daylight UI's own: the core table, a module's ns, or a table up to
-- HOOK_DEPTH levels inside either, searched nearest first.
local function ours(tbl)
    if type(tbl) ~= "table" or tbl == _G or isWidget(tbl) or gameTable(tbl) then return false end
    local level, seen = { DUI }, { [DUI] = true }
    for _, mod in DUI.Modules() do
        local ns = mod.ns
        if type(ns) == "table" and not seen[ns] then seen[ns] = true; level[#level + 1] = ns end
    end
    for depth = 0, HOOK_DEPTH do
        local deeper = {}
        for _, t in ipairs(level) do
            if t == tbl then return true end
            if depth < HOOK_DEPTH then
                for _, v in pairs(t) do
                    if type(v) == "table" and not seen[v] and v ~= _G and not isWidget(v) then
                        seen[v] = true
                        deeper[#deeper + 1] = v
                    end
                end
            end
        end
        level = deeper
    end
    return false
end

local function reportAs(owner, err)
    DUI.SafeCallAs(owner, function() error(err, 0) end)
end

-- The call chain, innermost first: Daylight UI's function, then each wrap
-- around the previous one.
local function rebuild(rec)
    local call = rec.orig
    for _, w in ipairs(rec.wraps) do
        local inner, fn, owner = call, w.fn, w.owner
        call = function(...)
            local ran, out, failed, err = false, nil, false, nil
            -- Daylight UI's own function. Its error is its own and is re-raised
            -- unchanged, never blamed on the wrap around it.
            local function once(...)
                ran = true
                -- Counted so a call the wrap only passes along isn't taken for the plugin's own.
                local P = DUI.Plugins
                P.passing = P.passing + 1
                local r = pk(pcall(inner, ...))
                P.passing = P.passing - 1
                if not r[1] then
                    failed, err = true, r[2]
                    error(r[2], 0)
                end
                out = pk(unpack(r, 2, r.n))
                return unpack(out, 1, out.n)
            end
            local r = pk(pcall(fn, once, ...))
            if r[1] then return unpack(r, 2, r.n) end
            if failed then error(err, 0) end
            reportAs(owner, r[2])
            if ran and out then return unpack(out, 1, out.n) end
            return inner(...)
        end
    end
    rec.call = call
end

-- Never hookable: the error reporting every hook runs through (it would call itself).
local NEVER = { SafeCall = true, SafeCallAs = true }

local function addHook(v, tbl, name, fn, kind)
    if type(name) ~= "string" or type(fn) ~= "function" then return false end
    if tbl == DUI and NEVER[name] then
        chat(L["%s: only Daylight UI's own functions can be hooked, not %s."], v.name, name)
        return false
    end
    if not ours(tbl) then
        chat(L["%s: only Daylight UI's own functions can be hooked, not %s."], v.name, tostring(name))
        return false
    end
    local byName = hooked[tbl]
    local rec = byName and byName[name]
    if not rec then
        local orig = rawget(tbl, name)
        if type(orig) ~= "function" then return false end
        rec = { orig = orig, wraps = {}, afters = {} }
        rec.fn = function(...)
            local out = pk(rec.call(...))
            local afters = rec.afters
            rec.firing = (rec.firing or 0) + 1
            for i = 1, #afters do
                local a = afters[i]
                if a and not a.dead then DUI.SafeCallAs(a.owner, a.fn, ...) end
            end
            rec.firing = rec.firing - 1
            if rec.firing == 0 and rec.dirty then rec.tidy() end
            return unpack(out, 1, out.n)
        end
        -- Hooks removed mid-call are only marked, and cleaned up once the call is over.
        rec.tidy = function()
            rec.dirty = nil
            for i = #rec.afters, 1, -1 do if rec.afters[i].dead then table.remove(rec.afters, i) end end
            if #rec.wraps == 0 and #rec.afters == 0 and hooked[tbl] and hooked[tbl][name] == rec then
                hooked[tbl][name] = nil
                if rawget(tbl, name) == rec.fn then tbl[name] = rec.orig end
            end
        end
        if not byName then byName = {}; hooked[tbl] = byName end
        byName[name] = rec
        rebuild(rec)
        tbl[name] = rec.fn
    end
    local e = { fn = fn, owner = v.name, kind = kind, tbl = tbl, name = name, hook = true }
    if kind == "wrap" then
        rec.wraps[#rec.wraps + 1] = e
        rebuild(rec)
    else
        rec.afters[#rec.afters + 1] = e
    end
    Report.Count(v.name, "hooks")
    return e
end

function View.Hook(v, tbl, name, after) return addHook(v, tbl, name, after, "after") end

-- Plugin settings on Daylight UI's modules (1.3): me.AddDefaults(module, tbl) adds new
-- top-level keys to a module's defaults (never one it already has), saved and
-- stripped like Daylight UI's own. DB.PluginKeys records their owner. A module not on yet
-- picks them up when it turns on (Core.lua's EnableModule).

local waitingDefaults = {} -- module -> list of { owner, tbl }

local function clashes(defaults, tbl)
    for k in pairs(tbl) do
        if defaults[k] ~= nil then return k end
    end
end

local function addDefaults(mod, owner, tbl)
    mod.defaults = mod.defaults or {}
    local bad = clashes(mod.defaults, tbl)
    if bad then
        chat(L["%s: %s already has a setting called %s."], owner, mod.name, tostring(bad))
        return false
    end
    local keys = DUI.DB.PluginKeys()
    keys[mod.name] = keys[mod.name] or {}
    local added = {}
    for k, v in pairs(tbl) do
        mod.defaults[k] = DUI.DB.Copy(v)
        added[k] = mod.defaults[k]
        keys[mod.name][k] = owner
    end
    if mod.enabled and type(mod.db) == "table" then DUI.DB.MergeDefaults(mod.db, added) end
    return true
end

function Report.ApplyDefaults(mod)
    local list = waitingDefaults[mod.name]
    if not list then return end
    waitingDefaults[mod.name] = nil
    for _, w in ipairs(list) do
        if not addDefaults(mod, w.owner, w.tbl) then Report.Count(w.owner, "defaults", nil, -1) end
    end
end

function View.AddDefaults(v, module, tbl)
    if type(module) ~= "string" or type(tbl) ~= "table" then return false end
    local mod = DUI:GetModule(module)
    local ok
    if mod and mod.enabled then
        ok = addDefaults(mod, v.name, tbl)
    else
        if mod and mod.defaults then
            local bad = clashes(mod.defaults, tbl)
            if bad then
                chat(L["%s: %s already has a setting called %s."], v.name, module, tostring(bad))
                return false
            end
        end
        local list = waitingDefaults[module] or {}
        waitingDefaults[module] = list
        list[#list + 1] = { owner = v.name, tbl = tbl }
        ok = true
    end
    if ok then Report.Count(v.name, "defaults") end
    return ok
end

-- Plugin texts on the unit frames (1.3): me.AddText(key, { label, on, events,
-- text = fn(unit, frame) -> text[, r, g, b], sample }). Saved as
-- "<name>:<key>". The unit frames pick them up as they load or right away
-- (TextsChanged); see Texts.AddKind in Texts.lua.

local texts, textOrder = {}, {}

function Report.Texts() return textOrder, texts end

function View.AddText(v, key, spec)
    if type(key) ~= "string" or key == "" or type(spec) ~= "table" or type(spec.label) ~= "string"
        or type(spec.text) ~= "function" then
        return false
    end
    local full = v.name .. ":" .. key
    if not texts[full] then textOrder[#textOrder + 1] = full end
    texts[full] = { key = full, owner = v.name, label = spec.label, on = spec.on, events = spec.events,
                    text = spec.text, sample = spec.sample }
    Report.Count(v.name, "texts")
    if DUI.Fire then DUI.Fire("TextsChanged", full) end
    return true
end
-- Data texts and data panels (1.6), the way ElvUI's DT:RegisterDatatext and
-- DT:RegisterPanel work: kept here, taken in by the Info Panel module (its
-- Broker.lua) as it enables and whenever one is added.
local dataTexts, dataOrder = {}, {}
local dataPanels, panelOrder = {}, {}
function Report.DataTexts() return dataOrder, dataTexts end
function Report.DataPanels() return panelOrder, dataPanels end

local function eventList(events)
    if type(events) == "string" then
        local out = {}
        for e in string.gmatch(events, "[%w_]+") do out[#out + 1] = e end
        return out
    end
    if type(events) ~= "table" then return nil end
    local out = {}
    for _, e in ipairs(events) do if type(e) == "string" then out[#out + 1] = e end end
    return out
end
local function fnOrNil(f) return type(f) == "function" and f or nil end

-- me.AddDataText(key, { label, text = fn() -> label, value, r, g, b, events,
-- onEvent, poll, tooltip = fn(tip), click = fn(button, slot), wheel, icon,
-- sample }). Players pick it in any data text slot. Saved as "<plugin>:<key>".
function View.AddDataText(v, key, spec)
    if type(key) ~= "string" or key == "" or type(spec) ~= "table" or type(spec.label) ~= "string"
        or type(spec.text) ~= "function" then
        chat(L["%s: a data text needs a key, a label and a text function."], v.name)
        return false
    end
    local full = v.name .. ":" .. key
    if not dataTexts[full] then dataOrder[#dataOrder + 1] = full end
    dataTexts[full] = {
        key = full, owner = v.name, label = spec.label, text = spec.text, events = eventList(spec.events),
        onEvent = fnOrNil(spec.onEvent), poll = spec.poll == true, tooltip = fnOrNil(spec.tooltip),
        click = fnOrNil(spec.click), wheel = fnOrNil(spec.wheel),
        icon = (type(spec.icon) == "string" or type(spec.icon) == "number" or type(spec.icon) == "function") and spec.icon or nil,
        sample = (type(spec.sample) == "string" or type(spec.sample) == "number") and spec.sample or nil,
    }
    Report.Count(v.name, "datatexts")
    if DUI.Fire then DUI.Fire("DataTextsChanged", full) end
    return true
end

-- Draws a data text again now (its value changed outside its events).
function View.UpdateDataText(v, key)
    if type(key) ~= "string" then return end
    if DUI.Fire then DUI.Fire("DataTextRedraw", v.name .. ":" .. key) end
end

-- me.AddDataPanel(key, frame, { count = 1-5, slots = { "gold", "MyAddon:fish" },
-- labels, icons, textSize }): data text slots on a frame of the plugin's.
function View.AddDataPanel(v, key, frame, spec)
    spec = type(spec) == "table" and spec or {}
    if type(key) ~= "string" or key == "" or not isRegion(frame) then
        chat(L["%s: a data panel needs a key and a frame."], v.name)
        return false
    end
    local full = v.name .. ":" .. key
    local slots = {}
    if type(spec.slots) == "table" then
        for i, k in ipairs(spec.slots) do if type(k) == "string" then slots[i] = k end end
    end
    local count = math.max(1, math.min(5, math.floor(tonumber(spec.count) or #slots)))
    if not dataPanels[full] then panelOrder[#panelOrder + 1] = full end
    local size = DUI.Style and DUI.Style.SIZE
    dataPanels[full] = {
        key = full, owner = v.name, frame = frame, count = count, slots = slots,
        labels = spec.labels ~= false, icons = spec.icons == true,
        textSize = type(spec.textSize) == "number" and spec.textSize or (size and size.small or 12),
    }
    Report.Count(v.name, "datapanels")
    if DUI.Fire then DUI.Fire("DataPanelsChanged", full) end
    return true
end

function View.Wrap(v, tbl, name, fn) return addHook(v, tbl, name, fn, "wrap") end

function View.Unhook(v, handle)
    if type(handle) ~= "table" or not handle.hook or handle.dead then return end
    handle.dead = true
    local byName = hooked[handle.tbl]
    local rec = byName and byName[handle.name]
    if not rec then return end
    Report.Count(handle.owner, "hooks", nil, -1)
    if handle.kind == "wrap" then
        for i = #rec.wraps, 1, -1 do if rec.wraps[i] == handle then table.remove(rec.wraps, i) end end
        rebuild(rec)
    end
    if (rec.firing or 0) > 0 then rec.dirty = true else rec.tidy() end
end

-- Passed on from the core (one DUI.On each, created at file load)

for _, name in ipairs(PASSED_ON) do
    if name == "SettingChanged" then
        DUI.On(name, function(scope, path, value) fire(name, scope, path, value, source) end)
    else
        DUI.On(name, function(a, b, c, d) fire(name, a, b, c, d) end)
    end
end
-- A frame put on its spot by its mover (1.7): a profile, a move, unlock mode.
-- Plugins follow it here instead of hooking its SetPoint.
passedOn.FramePlaced = true
DUI.On("MoverApplied", function(key) fire("FramePlaced", key) end)
