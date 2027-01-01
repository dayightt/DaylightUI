local stub = require("stub")
local QW = require("questworld")

-- Loads the core and the quest tracker into a fake quest world.
local function load(spec, opts)
    opts = opts or {}
    opts.quests = true
    local world = QW.world(spec or { quests = {} })
    local before = opts.before
    opts.before = function() world(); if before then before() end end
    local DUI = stub.Load(opts)
    return DUI, stub.quests
end

T.test("quests: the module registers", function()
    load()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.truthy(DaylightUI:GetModule("Quests"), "registered")
end)

-- A small FrameControlsManager that behaves like the game's for these calls
-- (Blizzard_GamepadSharedUtility/FrameControlsManager.lua): its own tracker
-- drops focus at once when it has no quests, as Daylight UI keeps it empty,
-- and every change ends with RefreshFocus, which reports it on EventRegistry.
-- failing: FrameShown errors after its last report, as it did in game on
-- some presses (anything hooked after the call never ran).
local function padManager()
    local m = { shownFrames = {}, isUIFocused = false }
    function m:GetActiveFrame() return self.focusedFrame end
    function m:RefreshFocus() EventRegistry:TriggerEvent("Gamepad.RefreshFrameFocus") end
    local function index(frame)
        for i, f in ipairs(m.shownFrames) do if f == frame then return i end end
    end
    local function focus(frame)
        if m.focusedFrame and m.focusedFrame ~= frame and m.focusedFrame.UnfocusGamepad then
            m.focusedFrame:UnfocusGamepad()
        end
        m.focusedFrame = frame
        if frame.FocusGamepad then frame:FocusGamepad() end
        if frame == ObjectiveTrackerFrame then
            m:FrameHidden(frame) -- empty: hands focus back
        end
    end
    function m:FrameShown(frame)
        if index(frame) then return false end
        self.shownFrames[#self.shownFrames + 1] = frame
        self.isUIFocused = true
        focus(frame)
        if not self.focusedFrame then self.focusedFrame = frame end
        self:RefreshFocus()
        if self.failing then error("the call fails after its last report") end
        return true
    end
    function m:FrameHidden(frame)
        local i = index(frame)
        if not i then return false end
        table.remove(self.shownFrames, i)
        if self.focusedFrame == frame then
            if frame.UnfocusGamepad then frame:UnfocusGamepad() end
            self.focusedFrame = nil
            if self.shownFrames[1] then focus(self.shownFrames[1]) end
        end
        if #self.shownFrames == 0 then self.isUIFocused = false end
        self:RefreshFocus()
        return true
    end
    _G.GamepadMode = { FrameControlsManager = m }
    _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    -- As at login: the tracker sets itself up in every profile.
    if stub.quests and stub.quests.Tracker then stub.quests.Tracker.SetupPad() end
    return m
end

T.test("quests: L+R+Up focuses Daylight UI's tracker on the first press", function()
    local DUI, ns = load()
    stub.RunTimers()
    local m = padManager()
    m:FrameShown(ObjectiveTrackerFrame) -- L+R+Up
    T.isnil(next(m.shownFrames), "the game's empty tracker gave focus back at once")
    stub.RunTimers()
    T.eq(m:GetActiveFrame(), ns.Tracker.holder, "first press reaches Daylight UI's tracker")
    T.truthy(m.isUIFocused)
    T.eq(DUI.Pad.focused, ns.Tracker.holder, "Daylight UI's focus and hints are active")
    T.eq(#m.shownFrames, 1, "only Daylight UI's tracker is listed")
    T.truthy(ns.Tracker.holder.SmartNavigationCloseHandler(), "Back")
    T.isnil(DUI.Pad.focused, "Back releases Daylight UI's keys")
    T.eq(#m.shownFrames, 0, "Back removes the tracker from the manager")
    T.falsy(m.isUIFocused, "control returns to the player")
    T.truthy(ns.Tracker.holder:IsShown(), "the tracker stays visible")
    stub.RunTimers()
    T.eq(#m.shownFrames, 0, "Back isn't taken for another press")
    m:FrameShown(ObjectiveTrackerFrame) -- second press
    stub.RunTimers()
    T.eq(m:GetActiveFrame(), ns.Tracker.holder, "second press works too")
    -- The game's menu clears its list without telling Daylight UI.
    m.shownFrames, m.focusedFrame, m.isUIFocused = {}, nil, false
    m:FrameShown(ObjectiveTrackerFrame)
    stub.RunTimers()
    T.eq(m:GetActiveFrame(), ns.Tracker.holder, "works after the game dropped the tracker")
    T.eq(#m.shownFrames, 1)
    _G.GamepadMode, _G.InputUtil = nil, nil
end)

T.test("quests: L+R+Up whose game call fails midway still reaches Daylight UI's tracker", function()
    local _, ns = load()
    stub.RunTimers()
    local m = padManager()
    m.failing = true
    T.falsy(pcall(m.FrameShown, m, ObjectiveTrackerFrame), "the game's call fails")
    m.failing = nil
    stub.RunTimers()
    T.eq(m:GetActiveFrame(), ns.Tracker.holder)
    T.truthy(m.isUIFocused)
    _G.GamepadMode, _G.InputUtil = nil, nil
end)

T.test("quests: L+R+Up leaves another focused window alone", function()
    local _, ns = load()
    stub.RunTimers()
    local m = padManager()
    local other = CreateFrame("Frame", nil, UIParent)
    m:FrameShown(other)
    m:FrameShown(ObjectiveTrackerFrame)
    stub.RunTimers()
    T.eq(m:GetActiveFrame(), other)
    T.falsy(ns.Tracker.holder == m:GetActiveFrame())
    _G.GamepadMode, _G.InputUtil = nil, nil
end)

-- No profile flag: the game's controller mode alone is enough.
T.test("quests: in a profile without the old controller flag L+R+Up reaches Daylight UI's tracker", function()
    local DUI, ns = load()
    stub.RunTimers()
    T.falsy(DUI.DB.General().padFeatures, "a profile without the flag")
    local m = padManager()
    m:FrameShown(ObjectiveTrackerFrame)
    stub.RunTimers()
    T.eq(m:GetActiveFrame(), ns.Tracker.holder, "Daylight UI's tracker is focused")
    ns.Tracker.holder.SmartNavigationCloseHandler()
    stub.RunTimers()
    _G.GamepadMode, _G.InputUtil = nil, nil
end)

T.test("quests: the tracker hooks nothing on the game's focus manager", function()
    local _, ns = load()
    stub.RunTimers()
    local m = padManager()
    local shown, hidden = m.FrameShown, m.FrameHidden
    m:FrameShown(ObjectiveTrackerFrame)
    stub.RunTimers()
    T.eq(rawget(m, "FrameShown"), shown)
    T.eq(rawget(m, "FrameHidden"), hidden)
    T.truthy(ns.Tracker.holder)
    _G.GamepadMode, _G.InputUtil = nil, nil
end)

T.test("quests: starving empties exactly the three setup functions", function()
    local _, ns = load()
    T.eq(ns.Blizzard.Starve(), true)
    local m = ObjectiveTrackerManager
    for _, name in ipairs({ "AddContainer", "AssignModulesOrder", "SetModuleContainer" }) do
        T.truthy(m[name] ~= QW.originals[name], name .. " emptied")
    end
    T.eq(m.UpdateAll, QW.originals.UpdateAll, "UpdateAll stays the game's own")
    T.eq(DaylightUI.questsOwnTracker, true)
end)

T.test("quests: the leftover frame goes see-through and deaf, never hidden", function()
    local _, ns = load()
    ns.Blizzard.Starve()
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    local f = ObjectiveTrackerFrame
    T.eq(f:GetAlpha(), 0)
    T.eq(f:IsShown(), true, "never hidden")
    T.eq(f:IsMouseEnabled(), false)
    T.eq(f.Header:IsMouseEnabled(), false)
    T.eq(f.Header.MinimizeButton:IsMouseEnabled(), false)
    T.eq(QuestTimerFrame:IsMouseEnabled(), false)
end)

-- In game (a new character, controller mode on) something put the frame
-- back to alpha 1 and its full-height black background showed.
T.test("quests: the leftover frame's own background stays see-through if the frame comes back", function()
    local _, ns = load()
    ns.Blizzard.Starve()
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    ObjectiveTrackerFrame:SetAlpha(1)
    T.eq(ObjectiveTrackerFrame.NineSlice:GetAlpha(), 0, "the background never shows")
end)

T.test("quests: with Kaliel's Tracker loaded ours stays off", function()
    local _, ns = load({ quests = {}, loaded = { "!KalielsTracker" } })
    T.eq(ns.Blizzard.Starve(), false)
    T.eq(ObjectiveTrackerManager.AddContainer, QW.originals.AddContainer, "the game's tracker left alone")
end)

-- The profile's `tracker` switch saved off, the way a player leaves it.
local function savedOff()
    load()
    local saved = _G.DaylightUIDB
    local p = saved.profileData[DaylightUI.DB.ActiveName()]
    p.modules = p.modules or {}
    p.modules.Quests = p.modules.Quests or {}
    p.modules.Quests.tracker = false
    return saved
end

T.test("quests: the tracker switched off leaves the game's tracker alone", function()
    local saved = savedOff()
    local _, ns = load(nil, { before = function() _G.DaylightUIDB = saved end })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.falsy(ns.Blizzard.starved, "the game's tracker starts")
    T.eq(ObjectiveTrackerManager.AddContainer, QW.originals.AddContainer, "its setup left alone")
    T.falsy(DaylightUI.questsOwnTracker, "the info panel places the game's tracker")
    T.falsy(_G.DaylightUIQuestTracker and DaylightUIQuestTracker:IsShown(), "ours not built")
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    T.eq(ObjectiveTrackerFrame:GetAlpha(), 1, "the game's tracker stays visible")
end)

-- Questie loads after this addon: its tracker is the one the switch picked,
-- so the game's still steps aside before it starts.
T.test("quests: the tracker switched off, Questie loading later still stops the game's", function()
    local saved = savedOff()
    local _, ns = load(nil, { before = function() _G.DaylightUIDB = saved end })
    T.falsy(ns.Blizzard.starved)
    stub.loadedAddOns.Questie = true
    stub.FireEvent("ADDON_LOADED", "Questie")
    T.eq(ns.Blizzard.starved, true, "Questie's tracker replaces the game's")
    stub.loadedAddOns.Questie = nil
end)

T.test("quests: the tracker switch shows without Questie", function()
    load()
    local item
    for _, page in ipairs(DaylightUI:GetModule("Quests").options.pages) do
        for _, g in ipairs(page.groups or {}) do
            for _, it in ipairs(g.items or {}) do
                if it.key == "tracker" then item = it end
            end
        end
    end
    T.truthy(item, "the switch exists")
    T.falsy(type(item.hidden) == "function" and item.hidden(function() end), "shown without Questie")
end)

local function snap(spec)
    local _, ns = load(spec)
    return ns.Data.Snapshot(), ns
end

T.test("quests data: objective text loses its count, either way round", function()
    local _, ns = load()
    local D = ns.Data
    T.deq({ D.SplitObjective("5/8 Murloc Fin") }, { "Murloc Fin", true })
    T.deq({ D.SplitObjective("Murloc Fin: 5/8") }, { "Murloc Fin", true })
    T.deq({ D.SplitObjective("Speak to Gryan Stoutmantle") }, { "Speak to Gryan Stoutmantle", false })
end)

T.test("quests data: groups by zone, the zone you're in first", function()
    local s = snap({ zone = "Elwynn Forest", quests = {
        QW.quest(1, "Westfall Stew"),
        QW.quest(2, "A Fishy Peril", { zone = "Elwynn Forest" }),
        QW.quest(3, "Red Leather Bandanas"),
    } })
    T.eq(#s.groups, 2)
    T.eq(s.groups[1].name, "Elwynn Forest", "current zone first")
    T.eq(s.groups[2].name, "Westfall")
    T.eq(#s.groups[2].quests, 2)
    T.eq(s.groups[2].quests[1].zone, "Westfall")
    T.eq(s.logCount, 3)
    T.eq(s.logMax, 25)
end)

-- Opening the world map makes the game refilter the quest log for the map's
-- zone (QuestMapFrame_ResetFilters folds every header not on that map) and the
-- log's own order can shift with it. The tracker's zones must not swap places.
T.test("quests data: zones keep their places when the log reorders itself", function()
    local _, ns = load({ zone = "Un'Goro Crater", quests = {
        QW.quest(1, "Roll the Bones", { zone = "Un'Goro Crater" }),
        QW.quest(2, "Wandering Shay", { zone = "Azshara" }),
        QW.quest(3, "Slime", { zone = "Ironforge" }),
        QW.quest(4, "Staghelm", { zone = "Stormwind City" }),
        QW.quest(5, "Tanaris Thing", { zone = "Tanaris" }),
    } })
    local function names()
        local out = {}
        for _, g in ipairs(ns.Data.Snapshot().groups) do out[#out + 1] = g.name end
        return table.concat(out, ",")
    end
    local before = names()
    -- The map shows Tanaris: the log now lists Tanaris and Stormwind first.
    local q = QW.state.quests
    QW.state.quests = { q[5], q[4], q[1], q[2], q[3] }
    T.eq(names(), before, "same zone order after the log reshuffled")
    -- A zone that's new to the log still goes where the log puts it.
    table.insert(QW.state.quests, 3, QW.quest(6, "Feralas Thing", { zone = "Feralas" }))
    T.eq(names(), "Un'Goro Crater,Azshara,Ironforge,Stormwind City,Feralas,Tanaris")
end)

T.test("quests data: a quest the log walk missed asks for its header", function()
    local _, ns = load({ quests = { QW.quest(1, "Westfall Stew") } })
    local getInfo = C_QuestLog.GetInfo
    -- The walk sees the header but not the quest (as if folded under it).
    C_QuestLog.GetNumQuestLogEntries = function() return 1, 1 end
    C_QuestLog.GetHeaderIndexForQuest = function() return 1 end
    C_QuestLog.GetLogIndexForQuestID = function() return 2 end
    C_QuestLog.GetInfo = getInfo
    local s = ns.Data.Snapshot()
    T.eq(s.groups[1].name, "Westfall", "still under its zone, not Other")
end)

T.test("quests data: unwatched quests stay out", function()
    local s = snap({ quests = { QW.quest(1, "A"), QW.quest(2, "B", { watched = false }) } })
    T.eq(#s.groups[1].quests, 1)
end)

T.test("quests data: objectives counted, plain and as a bar", function()
    local s = snap({ quests = { QW.quest(1, "Stew", { pct = 45, objs = {
        { text = "3/6 Goretusk Snout", have = 3, need = 6 },
        { text = "Speak to Salma" , need = 0 },
        { text = "Clear the farm: 45%", type = "progressbar" },
    } }) } })
    local o = s.groups[1].quests[1].objs
    T.eq(o[1].kind, "count"); T.eq(o[1].text, "Goretusk Snout"); T.eq(o[1].have, 3); T.eq(o[1].need, 6)
    T.eq(o[2].kind, "text"); T.eq(o[2].text, "Speak to Salma")
    T.eq(o[3].kind, "bar"); T.eq(o[3].pct, 45); T.eq(o[3].text, "Clear the farm")
end)

T.test("quests data: ready, auto-complete, failed, and the hand-in line", function()
    local s = snap({ quests = {
        QW.quest(1, "A", { complete = true, turnIn = "Return to Salma Saldean" }),
        QW.quest(2, "B", { complete = true }),
        QW.quest(3, "C", { complete = true, auto = true }),
        QW.quest(4, "D", { failed = true }),
    } })
    local q = s.groups[1].quests
    T.eq(q[1].state, "ready"); T.eq(q[1].turnIn, "Return to Salma Saldean")
    T.eq(q[2].turnIn, "Ready to turn in", "no text from the game: our fallback")
    T.eq(q[3].auto, true); T.eq(q[3].turnIn, "Click to complete")
    T.eq(q[4].state, "failed")
end)

T.test("quests data: titles take the quest log's colors, gray to red", function()
    local s = snap({ quests = {
        QW.quest(1, "A", { difficulty = 0 }), QW.quest(2, "B", { difficulty = 1 }),
        QW.quest(3, "C", { difficulty = 2 }), QW.quest(4, "D", { difficulty = 3 }),
        QW.quest(5, "E", { difficulty = 4 }),
    } })
    local q = s.groups[1].quests
    for i, name in ipairs({ "trivial", "standard", "difficult", "verydifficult", "impossible" }) do
        local c = QW.COLORS[name]
        T.deq(q[i].diff, { c.r, c.g, c.b }, name)
    end
end)

-- Seen in game: at level 5 a level 10 quest came back yellow from
-- the server, where the level math says red.
T.test("quests data: a quest well above you goes orange, then red, whatever the server says", function()
    local s = snap({ playerLevel = 5, quests = {
        QW.quest(1, "Near", { level = 6, difficulty = 2 }),
        QW.quest(2, "Tough", { level = 8, difficulty = 2 }),
        QW.quest(3, "Far", { level = 10, difficulty = 2 }),
        QW.quest(4, "Old", { level = 1, difficulty = 1 }),
    } })
    local q = s.groups[1].quests
    for i, name in ipairs({ "difficult", "verydifficult", "impossible", "standard" }) do
        local c = QW.COLORS[name]
        T.deq(q[i].diff, { c.r, c.g, c.b }, name)
    end
end)

T.test("quests data: without the server's verdict the level math colors a title", function()
    local _, ns = load({ quests = { QW.quest(1, "A", { difficulty = 1 }) } }, {
        before = function() _G.C_PlayerInfo = nil end })
    local c = QW.COLORS.difficult
    T.deq(ns.Data.Snapshot().groups[1].quests[1].diff, { c.r, c.g, c.b })
end)

T.test("quests data: items and timers ride on their quest", function()
    local s = snap({ quests = {
        QW.quest(1, "A", { item = { link = "|Hitem:5862:|h[Seaforium]|h", icon = 1234, charges = 3 } }),
        QW.quest(2, "B", { timer = 252 }),
    } })
    local q = s.groups[1].quests
    T.eq(q[1].item.icon, 1234); T.eq(q[1].item.charges, 3)
    T.isnil(q[2].item)
    T.eq(q[2].timer, 252)
end)

T.test("quests data: a ready quest drops its item button", function()
    local s = snap({ quests = {
        QW.quest(1, "A", { complete = true, item = { link = "|Hitem:5862:|h[Seaforium]|h", icon = 1234, charges = 3 } }),
    } })
    T.isnil(s.groups[1].quests[1].item)
end)

T.test("quests data: tracked achievements with their unfinished criteria", function()
    local s = snap({ achievements = { { id = 9, title = "Explore Westfall", criteria = {
        { text = "Moonbrook", done = true }, { text = "Jangolode Mine" }, { text = "Murlocs", have = 2, need = 10 },
    } } } })
    local a = s.achievements[1]
    T.eq(a.title, "Explore Westfall")
    T.eq(#a.objs, 2, "done criteria left out")
    T.eq(a.objs[2].kind, "count"); T.eq(a.objs[2].need, 10)
end)

T.test("quests data: a client without the quest APIs gives an empty picture", function()
    local _, ns = load()
    _G.C_QuestLog, _G.C_ContentTracking, _G.GetQuestLogCompletionText = nil, nil, nil
    local s
    T.noerror(function() s = ns.Data.Snapshot() end)
    T.eq(#s.groups, 0)
    T.eq(#s.achievements, 0)
end)

local function lay(spec, o)
    local _, ns = load(spec)
    local opts = { width = 226, sizes = { header = 12, title = 12, objective = 11, zone = 10 },
                   zoneNames = true, compact = false, hideDone = false, filter = "all", folds = {}, caps = false }
    for k, v in pairs(o or {}) do opts[k] = v end
    local one = function(_, size) return size + 3 end
    return ns.Layout.Build(ns.Data.Snapshot(), opts, o and o.measure or one), ns
end

local STEW = QW.quest(1, "Westfall Stew", { objs = {
    { text = "4/5 Stringy Vulture Meat", have = 4, need = 5 },
    { text = "3/6 Goretusk Snout", have = 3, need = 6 },
} })

T.test("quests layout: header, zone, quest at the anatomy board's sizes", function()
    local b = lay({ quests = { STEW } })
    T.eq(b[1].key, "section:quests"); T.eq(b[1].y, 0); T.eq(b[1].h, 28)       -- 2 + 15 + 3 + 2 + 6
    T.eq(b[1].count, "1/25")
    T.eq(b[2].key, "zone:Westfall"); T.eq(b[2].y, 28); T.eq(b[2].h, 18)        -- 2 + 13 + 3
    local q = b[3]
    T.eq(q.key, "quest:1"); T.eq(q.y, 46)
    T.eq(q.lines[1].kind, "title"); T.eq(q.lines[1].h, 15)
    T.eq(q.lines[2].key, "obj:1"); T.eq(q.lines[2].y, 16); T.eq(q.lines[2].h, 14)
    T.eq(q.lines[3].y, 31)
    T.eq(q.h, 45 + 7)
end)

T.test("quests layout: a ready quest folds into its hand-in line", function()
    local b = lay({ quests = { QW.quest(1, "A", { complete = true, turnIn = "Return to Salma", objs = STEW.objs }) } })
    local lines = b[3].lines
    T.eq(#lines, 2)
    T.eq(lines[2].kind, "turnin"); T.eq(lines[2].text, "Return to Salma")
end)

T.test("quests layout: a bar line under its objective, a timer line, a failed line", function()
    local b = lay({ quests = {
        QW.quest(1, "A", { pct = 45, timer = 90, objs = { { text = "Clear the farm: 45%", type = "progressbar" } } }),
        QW.quest(2, "B", { failed = true, timer = 0 }),
    } })
    local a = b[3].lines
    T.eq(a[2].kind, "obj"); T.eq(a[3].kind, "bar"); T.eq(a[3].pct, 45); T.eq(a[3].y, a[2].y + a[2].h + 3)
    T.eq(a[4].kind, "timer")
    local f = b[4].lines
    T.eq(f[2].kind, "failed"); T.eq(#f, 2, "no timer once failed")
end)

T.test("quests layout: long text wraps and pushes what's below down", function()
    local wrap = function(text, size, width) return math.ceil(#text * 6 / width) * (size + 3) end
    local long = QW.quest(1, string.rep("Long title ", 12), { objs = { { text = "1/2 Thing", have = 1, need = 2 } } })
    local b = lay({ quests = { long, QW.quest(2, "Short") } }, { measure = wrap })
    local title = b[3].lines[1]
    T.truthy(title.h > 15, "the title wrapped")
    T.eq(b[3].lines[2].y, title.h + 1, "the objective sits under the wrapped title")
    T.eq(b[4].y, b[3].y + b[3].h, "the next quest sits under it")
end)

T.test("quests layout: options change what's there", function()
    T.eq(#lay({ quests = { STEW } }, { zoneNames = false }), 2, "no zone row")
    local folded = lay({ quests = { STEW } }, { folds = { quests = true } })
    T.eq(#folded, 1); T.eq(folded[1].folded, true)
    local two = { STEW, QW.quest(2, "B", { zone = "Elwynn Forest" }) }
    local zf = lay({ quests = two }, { folds = { ["zone:Westfall"] = true } })
    T.eq(#zf, 4, "header, Westfall (folded), Elwynn, quest 2")
    T.eq(zf[2].folded, true); T.eq(zf[2].count, 1, "a folded zone counts its quests")
    T.eq(zf[4].key, "quest:2")
    T.eq(#lay({ quests = two }, { zoneNames = false, folds = { ["zone:Westfall"] = true } }), 3,
         "no zone names: nothing left to unfold it, so nothing is hidden")
    local done = QW.quest(1, "A", { objs = { { text = "1/1 X", have = 1, need = 1, done = true }, { text = "0/2 Y", have = 0, need = 2 } } })
    T.eq(#lay({ quests = { done } }, { hideDone = true })[3].lines, 2, "the done one hidden")
    local compact = lay({ quests = { STEW } }, { compact = true })
    T.eq(compact[3].h, 45 + 4)
    local zone = lay({ zone = "Elwynn Forest", quests = { STEW, QW.quest(2, "B", { zone = "Elwynn Forest" }) } }, { filter = "zone" })
    T.eq(#zone, 3, "header, Elwynn, one quest")
    T.eq(zone[3].key, "quest:2")
    T.eq(lay({ quests = { STEW } }, { caps = true })[3].lines[1].text, "WESTFALL STEW")
end)

T.test("quests layout: quest levels in front of titles, when switched on", function()
    T.eq(lay({ quests = { STEW } })[3].lines[1].text, "Westfall Stew", "off by default")
    T.eq(lay({ quests = { STEW } }, { levels = true })[3].lines[1].text, "[15] Westfall Stew")
    T.eq(lay({ quests = { STEW } }, { levels = true, caps = true })[3].lines[1].text, "[15] WESTFALL STEW")
    local none = QW.quest(2, "No level", { level = 0 })
    T.eq(lay({ quests = { none } }, { levels = true })[3].lines[1].text, "No level", "no level, no tag")
    local _, ns = load({ quests = { STEW } })
    T.eq(ns.DEFAULTS.questLevels, false)
end)

T.test("quests layout: achievements get their own section", function()
    local b = lay({ quests = { STEW }, achievements = { { id = 9, title = "Explore", criteria = { { text = "Mine" } } } } })
    local last = b[#b]
    T.eq(last.key, "ach:9")
    T.eq(b[#b - 1].key, "section:achievements")
    T.eq(b[#b - 1].y, b[3].y + b[3].h + 6, "a gap above the second section")
end)

T.test("quests layout: the diff by key", function()
    local _, ns = load()
    local L = ns.Layout
    local d = L.Diff({ { key = "a", y = 0 }, { key = "b", y = 10 } }, { { key = "b", y = 0 }, { key = "c", y = 10 } })
    T.deq(d.enter, { c = true }); T.deq(d.leave, { a = true }); T.deq(d.moved, { b = true })
end)

T.test("quests layout: would item buttons have to move", function()
    local _, ns = load()
    local L = ns.Layout
    local old = { { key = "quest:1", y = 0 }, { key = "quest:2", y = 50, item = true } }
    T.eq(L.WouldMoveItems(old, { { key = "quest:1", y = 0 }, { key = "quest:2", y = 50, item = true } }), false)
    T.eq(L.WouldMoveItems(old, { { key = "quest:1", y = 0, h = 20 }, { key = "quest:2", y = 30, item = true } }), true, "moved")
    T.eq(L.WouldMoveItems(old, { { key = "quest:1", y = 0 } }), true, "gone")
    T.eq(L.WouldMoveItems(old, { { key = "quest:2", y = 50, item = true }, { key = "quest:3", y = 90 } }), false, "below: fine")
end)

-- setup(db), optional: change settings after loading, before painting.
local function painted(spec, o, setup)
    local blocks, ns = lay(spec, o)
    local mod = DaylightUI:GetModule("Quests")
    if setup then setup(mod.db) end
    local look = ns.Look.Get(mod.db)
    look.width = 226
    local parent = CreateFrame("Frame", nil, UIParent)
    local frames = {}
    for _, b in ipairs(blocks) do
        local f = ns.Rows.Get(b.kind, parent)
        ns.Rows.Paint(f, b, look, {})
        frames[b.key] = f
    end
    return frames, ns, look, blocks
end

T.test("quests: a mark at the title's end says how many of your party are on it", function()
    local SHARED = QW.quest(2, "The Defias Brotherhood", { onParty = { "party1", "party3" } })
    local spec = { partySize = 3, quests = { STEW, SHARED } }
    local got = {}
    for _, q in ipairs(snap(spec).groups[1].quests) do got[q.id] = q.party end
    T.deq(got, { 0, 2 }, "the game's count, party1 on")
    T.eq(snap({ partySize = 1, quests = { SHARED } }).groups[1].quests[1].party, 1, "party3 has left: no such member")
    local b = lay(spec, { party = true })
    T.isnil(b[3].lines[1].party, "nobody else on it: nothing")
    T.eq(b[4].lines[1].party, 2)
    T.eq(b[4].lines[1].text, "The Defias Brotherhood", "drawn, not written into the title: [2] reads as a level")
    T.isnil(lay(spec, { party = false })[4].lines[1].party, "switched off")
    -- the title wraps short of the mark
    local widths = {}
    lay({ partySize = 3, quests = { SHARED } }, { party = true, measure = function(_, size, w) widths[#widths + 1] = w; return size + 3 end })
    T.eq(widths[3], 226 - 18 - 24, "header, zone, then the title")
    local frames, ns, look = painted(spec, { party = true })
    T.eq(ns.DEFAULTS.questParty, true, "on by default")
    T.eq(frames["quest:1"].lines.title.party:IsShown(), false)
    local mark = frames["quest:2"].lines.title.party
    T.eq(mark:IsShown(), true)
    T.eq(mark.count:GetText(), "2")
    T.eq(mark:IsMouseEnabled() == true, false, "the row under it keeps its hover and clicks")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests: the mark follows the party, in one look for a burst", function()
    local SHARED = QW.quest(2, "The Defias Brotherhood")
    local _, ns = load({ partySize = 2, quests = { SHARED } })
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    stub.RunTimers()
    local function mark() return ns.Tracker.frames["quest:2"].lines.title.party end
    T.eq(mark():IsShown(), false)
    QW.state.quests[1].onParty = { "party2" }
    stub.FireEvent("UNIT_QUEST_LOG_CHANGED", "party2")
    stub.FireEvent("UNIT_QUEST_LOG_CHANGED", "party1")
    stub.RunTimers()
    T.eq(mark():IsShown(), true, "someone took it")
    T.eq(mark().count:GetText(), "1")
    QW.state.quests[1].onParty = nil
    stub.FireEvent("GROUP_ROSTER_UPDATE")
    stub.RunTimers()
    T.eq(mark():IsShown(), false, "gone with them, after its fade")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Spoken (the quest voice-over addon), faked the way Spoken_Quests 3.8.4 hands
-- itself to a tracker: QuestOverlayUI:ShowsTrackerButton, :BindPlayButton
-- (which sets the button's OnClick, and its OnEnter/OnLeave when the button
-- carries setPlayState), .FollowQueue (calls button:SetState).
local function spoken(voiced)
    local s = { voiced = voiced, played = {}, state = {}, callbacks = {} }
    _G.Spoken = { RegisterCallback = function(_, event, fn) s.callbacks[event] = fn end }
    local Q = {}
    function Q:ShowsTrackerButton(id) return s.voiced[id] == true end
    function Q:BindPlayButton(b, id, title)
        s.bound = (s.bound or 0) + 1
        b:SetScript("OnClick", function() s.played[#s.played + 1] = { id = id, title = title } end)
        if b.setPlayState then
            b.questID = id
            b:SetScript("OnEnter", function() s.spokenTip = true end)
            b:SetScript("OnLeave", function() end)
        end
    end
    function Q.FollowQueue(b) b:SetState(s.state[b.questID] or "play") end
    _G.VoiceOver = { QuestOverlayUI = Q }
    return s
end
local function noSpoken() _G.Spoken, _G.VoiceOver = nil, nil end

T.test("quests: a Play button on a quest Spoken voices, its room kept", function()
    local VOICED = QW.quest(2, "The Defias Brotherhood")
    local spec = { quests = { STEW, VOICED } }
    noSpoken()
    T.isnil(snap(spec).groups[1].quests[2].voice, "no Spoken: no button")
    local s = spoken({ [2] = true })
    local got = {}
    for _, q in ipairs(snap(spec).groups[1].quests) do got[q.id] = q.voice or false end
    T.deq(got, { false, true })
    local widths = {}
    lay({ quests = { VOICED } }, { measure = function(_, size, w) widths[#widths + 1] = w; return size + 3 end })
    T.eq(widths[3], 226 - 18 - 18, "the title wraps short of the button")
    local frames = painted(spec, {})
    T.eq(frames["quest:1"].lines.title.voice:IsShown(), false)
    local v = frames["quest:2"].lines.title.voice
    T.eq(v:IsShown(), true)
    T.eq(v.icon:GetTexture(), DaylightUI.MEDIA .. "ui-play.png")
    v:Click()
    T.deq(s.played, { { id = 2, title = "The Defias Brotherhood" } }, "Spoken plays the quest's line")
    T.eq(v:GetScript("OnEnter"), v.enter, "our tooltip, not Spoken's, back on after the bind")
    s.state[2] = "stop"
    v.setPlayState(v)
    T.eq(v.icon:GetTexture(), DaylightUI.MEDIA .. "ui-stop.png", "playing: Stop")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    noSpoken()
end)

T.test("quests: the Play buttons look again when Spoken's packs load", function()
    local VOICED = QW.quest(2, "The Defias Brotherhood")
    local s
    local _, ns = load({ quests = { VOICED } }, { before = function() s = spoken({}) end })
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    stub.RunTimers()
    local function button() return ns.Tracker.frames["quest:2"].lines.title.voice end
    T.eq(button():IsShown(), false, "no pack has it yet")
    s.voiced[2] = true
    s.callbacks.VOICE_PACKS_LOADED()
    stub.RunTimers()
    T.eq(button():IsShown(), true, "the packs came: a button")
    local binds = s.bound
    stub.FireEvent("QUEST_LOG_UPDATE")
    stub.RunTimers()
    T.eq(s.bound, binds, "bound once, not on every look")
    s.voiced[2] = nil
    s.callbacks.PART_SWITCHED("quests")
    stub.RunTimers()
    T.eq(button():IsShown(), false, "Spoken's quest part off: gone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    noSpoken()
end)

T.test("quests: elite, dungeon, raid and PvP quests get a tag after their title", function()
    local ELITE_Q = QW.quest(2, "The Defias Brotherhood", { elite = true })
    local quests = { STEW, ELITE_Q, QW.quest(3, "Red Silk Bandanas", { tagID = 81 }),
                     QW.quest(4, "The Hand of Rag", { tagID = 62 }), QW.quest(5, "Warsong Mark", { tagID = 41 }),
                     QW.quest(6, "Tagged elite", { tagID = 1 }), QW.quest(7, "Other tag", { tagID = 102 }) }
    local got = {}
    for _, q in ipairs(snap({ quests = quests }).groups[1].quests) do got[q.id] = q.tag or "none" end
    T.deq(got, { "none", "elite", "dungeon", "raid", "pvp", "elite", "none" })
    local b = lay({ quests = { STEW, ELITE_Q } }, { tags = true })
    T.isnil(b[3].lines[1].tag)
    T.eq(b[4].lines[1].tag, "elite")
    T.eq(b[4].lines[1].text, "The Defias Brotherhood", "the tag is drawn, not written into the title")
    T.isnil(lay({ quests = { ELITE_Q } }, { tags = false })[3].lines[1].tag, "switched off")
    -- the title wraps short of the tag's room
    local widths = {}
    local _, lns = lay({ quests = { ELITE_Q } }, { tags = true, measure = function(_, size, w) widths[#widths + 1] = w; return size + 3 end })
    T.eq(widths[3], 226 - 18 - lns.Layout.TagRoom("elite"), "header, zone, then the title: what is left of the tag's measured room")
    local frames, ns, look = painted({ quests = quests }, { tags = true })
    T.eq(ns.DEFAULTS.questTags, true, "on by default")
    local tag = frames["quest:2"].lines.title.tag
    T.eq(tag:IsShown(), true)
    T.eq(ns.DEFAULTS.tagLetter, false, "the whole word by default")
    T.eq(tag.text:GetText(), string.upper(ELITE or "Elite"), "the whole word")
    T.rgb(tag.text.__textColor, look.c.elite)
    local sl = DaylightUI.Style.GetSlant(tag)
    T.eq(sl and sl.side, "both", "a slanted box, not a pill")
    T.eq(sl.under, "left", "leaning like the loot feed's rows")
    local dng = frames["quest:3"].lines.title.tag
    T.eq(dng.text:GetText(), string.upper(CALENDAR_TYPE_DUNGEON or "Dungeon"))
    T.rgb(dng.text.__textColor, look.c.dungeon)
    T.eq(frames["quest:1"].lines.title.tag:IsShown(), false)
    T.eq(frames["quest:7"].lines.title.tag:IsShown(), false, "a tag we don't show")
end)

-- Seen in game: in a narrow tracker "MAZMORRA" sat glued to the end of a title. With
-- Short quest tags on, a tag is its first letter, except a word that short already (JcJ, PvP).
T.test("quests: a short tag shows its first letter, and a word of three letters or less whole", function()
    local DNG, PVP = QW.quest(3, "Red Silk Bandanas", { tagID = 81 }), QW.quest(5, "Warsong Mark", { tagID = 41 })
    local frames, ns, look = painted({ quests = { DNG, PVP } }, { tags = true }, function(db) db.tagLetter = true end)
    local d = frames["quest:3"].lines.title.tag
    T.eq(d.text:GetText(), string.upper(string.sub(CALENDAR_TYPE_DUNGEON or "Dungeon", 1, 1)), "the first letter")
    T.rgb(d.text.__textColor, look.c.dungeon, "in its own color")
    T.eq(ns.Look.TagWord("elite"), string.upper(string.sub(ELITE or "Elite", 1, 1)), "E for Elite")
    T.eq(ns.Look.TagWord("raid"), string.upper(string.sub(RAID or "Raid", 1, 1)), "R for Raid")
    local word = string.upper(CALENDAR_TYPE_PVP or "PvP")
    T.eq(frames["quest:5"].lines.title.tag.text:GetText(), word, "PvP: already short, whole")
    -- Its room is its own width, and the title gets the rest.
    T.truthy(ns.Look.TagWidth("dungeon") < ns.Look.TagWidth("pvp") + 8, "a letter's box is the small one")
    local L = ns.Layout
    T.eq(L.TitleRoom(226, "dungeon"), 226 - L.TITLE_X - L.TagRoom("dungeon"), "the title's room")
    T.truthy(L.TitleRoom(226, "dungeon") > 226 - L.TITLE_X - 66, "more than the old whole-word reserve")
    T.eq(ns.Look.TagWord("dungeon", true), string.upper(CALENDAR_TYPE_DUNGEON or "Dungeon"), "the journal keeps it whole")
    DaylightUI:Set("Quests", "tagLetter", false)
    T.eq(ns.Look.TagWord("elite"), string.upper(ELITE or "Elite"), "off: the whole word again")
end)

T.test("quests rows: a quest's title, icon and objectives", function()
    local f = painted({ quests = { STEW } })["quest:1"]
    T.eq(f.lines.title.label:GetText(), "Westfall Stew")
    T.eq(f.ring:IsShown(), true); T.eq(f.ready:IsShown(), false)
    local o = f.lines["obj:2"]
    T.eq(o.label:GetText(), "Goretusk Snout")
    T.eq(o.count:GetText(), "3/6")
    T.eq(o.tick:IsShown(), false)
end)

-- Like the game's tracker: the title keeps its level color, the gold "?" and
-- the hand-in line say it's ready.
T.test("quests rows: a ready quest keeps its level color, with the '?' and its hand-in line", function()
    local frames, ns, look = painted({ quests = { QW.quest(1, "A", { complete = true, turnIn = "Return to Salma", difficulty = 1 }) } })
    local f = frames["quest:1"]
    T.eq(f.ready:IsShown(), true); T.eq(f.ring:IsShown(), false)
    local c = QW.COLORS.standard
    T.rgb(f.lines.title.label.__textColor, { DaylightUI.Style.Soften(c.r, c.g, c.b) })
    T.eq(f.lines.turnin.label:GetText(), "Return to Salma")
end)

T.test("quests rows: a done objective dims and shows the tick", function()
    local q = QW.quest(1, "A", { objs = { { text = "1/1 X", have = 1, need = 1, done = true } } })
    local frames, _, look = painted({ quests = { q } })
    local o = frames["quest:1"].lines["obj:1"]
    T.eq(o.tick:IsShown(), true); T.eq(o.count:IsShown(), false)
    T.rgb(o.label.__textColor, look.c.done)
end)

T.test("quests rows: one title color when asked", function()
    local frames, _, look = painted({ quests = { STEW } }, nil, function(db) db.colors.titleMode = "one" end)
    T.rgb(frames["quest:1"].lines.title.label.__textColor, look.c.title)
end)

T.test("quests rows: the header in capitals with its count, the zone name too", function()
    local frames = painted({ quests = { STEW } })
    local h = frames["section:quests"]
    T.eq(h.label:GetText(), "QUESTS"); T.eq(h.count:GetText(), "1/25")
    T.eq(frames["zone:Westfall"].label:GetText(), "WESTFALL")
end)

T.test("quests rows: headers, their line and zone names in the class color", function()
    local frames = painted({ quests = { STEW } }, nil, function(db)
        stub.SetUnits({ player = { name = "Me", class = "MAGE" } })
        db.colors.headerMode, db.colors.headerLineMode, db.colors.zoneMode = "class", "class", "class"
    end)
    local want = { DaylightUI.Style.ClassColor("MAGE") }
    local h = frames["section:quests"]
    T.rgb(h.label.__textColor, want)
    T.eq(h.label:GetText(), "QUESTS")
    T.rgb(h.rule.__vertex, want)
    T.rgb(frames["zone:Westfall"].label.__textColor, want)
end)

T.test("quests rows: headers, their line and zone names in the class gradient", function()
    local frames = painted({ quests = { STEW } }, nil, function(db)
        stub.SetUnits({ player = { name = "Me", class = "MAGE" } })
        db.colors.headerMode, db.colors.headerLineMode, db.colors.zoneMode = "gradient", "gradient", "gradient"
    end)
    local G = DaylightUI.Gradients
    local h = frames["section:quests"]
    T.eq(h.label:GetText(), G.Text("MAGE", "QUESTS"))
    T.rgb(h.label.__textColor, { 1, 1, 1 })
    T.eq(h.rule.__gradient[1], "HORIZONTAL")
    T.eq(frames["zone:Westfall"].label:GetText(), G.Text("MAGE", "WESTFALL"))
end)

T.test("quests rows: no class known, the gradient falls back to the class color", function()
    local frames, ns, look = painted({ quests = { STEW } }, nil, function(db)
        stub.SetUnits({})
        db.colors.headerMode = "gradient"
    end)
    T.eq(ns.Look.Mode(look, "header"), "class")
    T.eq(frames["section:quests"].label:GetText(), "QUESTS")
end)

T.test("quests rows: under the mouse the title lifts toward white, no box behind", function()
    local frames, ns = painted({ quests = { STEW } })
    local f = frames["quest:1"]
    T.isnil(f.hover, "no row box")
    local title = f.lines.title
    local base = { unpack(title.label.__textColor) }
    DaylightUI:Set("general", "motion", false); ns.Rows.Hover(f, true)
    local r, g, b = unpack(title.label.__textColor)
    local k = ns.Rows.LIFT
    T.near(r, base[1] + (1 - base[1]) * k); T.near(g, base[2] + (1 - base[2]) * k); T.near(b, base[3] + (1 - base[3]) * k)
    T.falsy(ns.Rows.Glow():IsShown(), "the icon stays dark")
    ns.Rows.Hover(f, false)
    T.rgb(title.label.__textColor, base)
end)

T.test("quests rows: over the icon only the icon lights, in the priority color", function()
    local frames, ns = painted({ quests = { STEW } })
    local f = frames["quest:1"]
    local base = { unpack(f.lines.title.label.__textColor) }
    DaylightUI:Set("general", "motion", false); ns.Rows.Hover(f, "icon")
    local glow = ns.Rows.Glow()
    T.truthy(glow:IsShown())
    T.eq(glow.__vertex[4], ns.Rows.GLOW_ALPHA, "its strength is in its color")
    T.eq(glow.__blend, "ADD")
    T.rgb(glow.__vertex, { DaylightUI.Style.Accent() }, "the accent by default")
    T.rgb(f.lines.title.label.__textColor, base, "the title stays as it is")
    ns.Rows.Hover(f, false)
    T.falsy(glow:IsShown())
end)

T.test("quests rows: the header line and the priority icon wear the accent by default", function()
    local frames = painted({ quests = { STEW }, focus = 1 }, nil, function()
        DaylightUI:Set("general", "accent", "custom")
        DaylightUI:Set("general", "accentColor", { 0.1, 0.9, 0.3 })
    end)
    T.rgb(frames["section:quests"].rule.__vertex, { 0.1, 0.9, 0.3 })
    T.rgb(frames["quest:1"].ring.__vertex, { 0.1, 0.9, 0.3 })
end)

T.test("quests rows: section headers and zones can wear the accent", function()
    local frames = painted({ quests = { STEW } }, nil, function(db)
        DaylightUI:Set("general", "accent", "custom")
        DaylightUI:Set("general", "accentColor", { 0.1, 0.9, 0.3 })
        db.colors.headerMode, db.colors.zoneMode = "accent", "accent"
    end)
    T.rgb(frames["section:quests"].label.__textColor, { 0.1, 0.9, 0.3 })
    T.eq(frames["section:quests"].label:GetText(), "QUESTS")
    T.rgb(frames["zone:Westfall"].label.__textColor, { 0.1, 0.9, 0.3 })
end)

T.test("quests rows: the priority color follows its setting", function()
    local frames, ns = painted({ quests = { STEW }, focus = 1 }, nil, function(db)
        db.colors.focusMode = "custom"; db.colors.focus = { 0.2, 0.4, 0.6 }
    end)
    T.rgb(frames["quest:1"].ring.__vertex, { 0.2, 0.4, 0.6 })
    DaylightUI:Set("general", "motion", false); ns.Rows.Hover(frames["quest:1"], "icon")
    T.rgb(ns.Rows.Glow().__vertex, { 0.2, 0.4, 0.6 })
end)

T.test("quests rows: a freed frame comes back clean for another quest", function()
    local frames, ns, look, blocks = painted({ quests = { STEW } })
    local f = frames["quest:1"]
    ns.Rows.Free(f)
    local g = ns.Rows.Get("quest", UIParent)
    T.eq(g, f, "pooled")
    T.isnil(g.key); T.isnil(next(g.lines), "no lines left over")
end)

T.test("quests rows: painting in place adds and removes no lines", function()
    local frames, ns, look, blocks = painted({ quests = { STEW } })
    local f = frames["quest:1"]
    local ready = { key = "quest:1", kind = "quest", y = 0, h = 30, quest = { id = 1, title = "Westfall Stew", state = "ready", diff = { 1, 1, 1 }, objs = {} },
                    lines = { { key = "title", kind = "title", y = 0, h = 15, text = "Westfall Stew" }, { key = "turnin", kind = "turnin", y = 16, h = 14, text = "Go" } } }
    ns.Rows.Paint(f, ready, look, { inPlace = true })
    T.isnil(f.lines.turnin, "no new line in place")
    T.truthy(f.lines["obj:1"], "old lines kept")
end)

T.test("quests rows: timer text", function()
    local _, ns = load()
    T.eq(ns.Rows.TimerText(252), "4:12 left")
    T.eq(ns.Rows.TimerText(48), "0:48 left")
end)

local function animator()
    local _, ns = load()
    local A = ns.Animate
    local placed = {}
    A.place = function(f, y, dx, a) placed[f] = { y = y, dx = dx, a = a } end
    local function run(secs) for _ = 1, math.floor(secs * 60 + 0.5) do stub.RunOnUpdate(A.driver, 1 / 60) end end
    return A, placed, run
end

T.test("quests motion: a jump places at once; a glide eases there", function()
    local A, placed, run = animator()
    local f = CreateFrame("Frame")
    A.Jump(f, 10)
    T.eq(placed[f].y, 10); T.eq(placed[f].a, 1)
    A.Glide(f, 50)
    run(0.15)
    T.truthy(placed[f].y > 10 and placed[f].y < 50, "partway")
    run(0.3)
    T.eq(placed[f].y, 50); T.eq(A.Moving(), false)
end)

T.test("quests motion: a new goal partway turns round from where it is", function()
    local A, placed, run = animator()
    local f = CreateFrame("Frame")
    A.Jump(f, 0)
    A.Glide(f, 100)
    run(0.15)
    local mid = placed[f].y
    A.Glide(f, 0)
    run(1 / 60)
    T.truthy(math.abs(placed[f].y - mid) < 5, "no jump back to the start")
end)

T.test("quests motion: enter slides in and fades up; leave slides out and tells when done", function()
    local A, placed, run = animator()
    local f = CreateFrame("Frame")
    A.Enter(f, 30)
    T.eq(placed[f].dx, 16); T.eq(placed[f].a, 0); T.eq(placed[f].y, 30)
    run(0.3)
    T.eq(placed[f].dx, 0); T.eq(placed[f].a, 1)
    local gone = false
    A.Leave(f, function() gone = true end)
    run(0.3)
    T.eq(placed[f].dx, 12); T.eq(placed[f].a, 0); T.eq(gone, true)
end)

T.test("quests motion: a far leave slides further and slower", function()
    local A, placed, run = animator()
    local f = CreateFrame("Frame")
    A.Jump(f, 0)
    local gone = false
    A.Leave(f, function() gone = true end, true)
    run(0.3)
    T.eq(gone, false, "still going after NORMAL")
    run(0.15)
    T.eq(placed[f].dx, 40); T.eq(placed[f].a, 0); T.eq(gone, true)
end)

T.test("quests motion: with motion off everything jumps", function()
    local A, placed = animator()
    DaylightUI.DB.General().motion = false
    local f = CreateFrame("Frame")
    A.Jump(f, 0)
    A.Glide(f, 40)
    T.eq(placed[f].y, 40)
    local gone = false
    A.Leave(f, function() gone = true end)
    T.eq(gone, true)
end)

T.test("quests motion: the tick hook runs while things move", function()
    local A, _, run = animator()
    local ticks = 0
    A.onTick = function() ticks = ticks + 1 end
    local f = CreateFrame("Frame")
    A.Jump(f, 0); A.Glide(f, 10)
    run(0.1)
    T.truthy(ticks > 0)
end)

-- The tracker built and at rest: renders run, the animator played out.
local function tracker(spec, opts)
    local DUI, ns = load(spec, opts)
    stub.RunTimers()
    local function settle() stub.RunTimers(); for _ = 1, 60 do stub.RunOnUpdate(ns.Animate.driver, 1 / 60) end end
    return ns.Tracker, ns, settle
end

T.test("quests rows: the zone name color changes at once from the options", function()
    local Tr = tracker({ quests = { STEW } })
    DaylightUI:Set("Quests", "colors.zone", { 0.1, 0.9, 0.3 })
    stub.RunTimers()
    T.rgb(Tr.frames["zone:Westfall"].label.__textColor, { 0.1, 0.9, 0.3 })
end)

T.test("quests tracker: login builds every block with no entrance", function()
    local Tr, ns = tracker({ quests = { STEW, QW.quest(2, "Red Leather Bandanas") } })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.eq(ns.Blizzard.starved, true, "the game's tracker is off")
    T.truthy(Tr.frames["quest:1"]); T.truthy(Tr.frames["quest:2"]); T.truthy(Tr.frames["section:quests"])
    for _, f in pairs(Tr.frames) do
        T.isnil(next(ns.Animate.State(f).ch), "nothing animating at login")
    end
end)

T.test("quests tracker: the login reveal slides the lines in one after another; a fight first: they land", function()
    local Tr, ns, settle = tracker({ quests = { STEW, QW.quest(2, "Red Leather Bandanas") } })
    local A = ns.Animate
    local f1, f2 = Tr.frames["quest:1"], Tr.frames["quest:2"]
    local y1 = A.State(f1).y
    DaylightUI.Fire("LoginReveal")
    T.eq(A.State(f1).a, 0, "clear until its turn")
    T.eq(A.State(f1).dx, A.ENTER_DX, "nudged right, like a new quest")
    stub.RunTimers()
    T.truthy(A.State(f1).ch.dx and A.State(f2).ch.dx, "each slides in")
    settle()
    T.eq(A.State(f1).a, 1); T.eq(A.State(f1).dx, 0)
    T.eq(A.State(f1).y, y1, "where it rests")

    Tr, ns = tracker({ quests = { STEW } })
    A = ns.Animate
    f1 = Tr.frames["quest:1"]
    DaylightUI.Fire("LoginReveal")
    stub.EnterCombat()
    stub.RunTimers()
    T.eq(A.State(f1).a, 1, "a fight: shown at once")
    T.eq(A.State(f1).dx, 0)
    T.isnil(next(A.State(f1).ch), "nothing moving")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Seen in game: a zone heading drawn over another until a reload. The log can
-- fill in while the reveal's lines still wait their turn, and a row's turn
-- used to stop the glide to its new place.
T.test("quests tracker: a quest arriving during the login reveal still glides every row to its place", function()
    local Tr, ns, settle = tracker({ quests = { QW.quest(1, "A", { zone = "Arathi Highlands" }),
        QW.quest(2, "B", { zone = "Arathi Highlands" }) } })
    local A = ns.Animate
    DaylightUI.Fire("LoginReveal")
    table.insert(QW.state.quests, 1, QW.quest(7, "New", { zone = "Alterac Mountains" }))
    Tr.reasons.enter[7] = true
    Tr.Render(true)
    stub.RunTimers()   -- the reveal's turns come after the new layout
    settle()
    for _, b in ipairs(Tr.shown) do
        T.near(A.State(Tr.frames[b.key]).y, b.y, 0.01, b.key .. " rests where the layout puts it")
        T.eq(A.State(Tr.frames[b.key]).a, 1, b.key .. " shown")
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests tracker: a turned-in quest leaves the others' frames and text untouched", function()
    local Tr, ns, settle = tracker({ quests = { STEW, QW.quest(2, "Red Leather Bandanas"), QW.quest(3, "Patrolling Westfall") } })
    local f2, f3 = Tr.frames["quest:2"], Tr.frames["quest:3"]
    local text3 = f3.lines.title.label:GetText()
    QW.state.quests[1].watched = false
    stub.FireEvent("QUEST_WATCH_LIST_CHANGED", 1, false)
    stub.RunTimers()
    T.eq(Tr.frames["quest:2"], f2, "same frame")
    T.eq(Tr.frames["quest:3"], f3, "same frame")
    T.eq(f3.lines.title.label:GetText(), text3)
    local ch = ns.Animate.State(f3).ch
    T.truthy(ch.y, "it glides up")
    T.isnil(ch.a, "no fade on a row that only moves"); T.isnil(ch.dx)
    settle()
    T.isnil(Tr.frames["quest:1"], "gone")
end)

T.test("quests tracker: a measured height of nothing falls back to one line", function()
    local Tr = tracker({ quests = { STEW } })
    T.eq(Tr.Measure("anything", 12, 200), 0, "the stub can't measure")
    T.eq(Tr.shown[3].lines[1].h, 15)
end)

T.test("quests tracker: folding a section frees its quests and is remembered per character", function()
    local Tr, ns, settle = tracker({ quests = { STEW } })
    Tr.ToggleFold("quests")
    settle()
    T.isnil(Tr.frames["quest:1"])
    T.eq(DaylightUI.DB.Character().questFolds.quests, true)
    T.eq(Tr.shown[1].folded, true, "the header knows (its chevron turns: Task 7)")
end)

T.test("quests tracker: This zone only, and the width follows the minimap", function()
    local Tr, ns, settle = tracker({ zone = "Elwynn Forest", quests = { STEW, QW.quest(2, "A Fishy Peril", { zone = "Elwynn Forest" }) } },
        { infopanel = true, before = QW.panelWorld })
    DaylightUI:Set("Quests", "filter", "zone")
    settle()
    T.isnil(Tr.frames["quest:1"]); T.truthy(Tr.frames["quest:2"])
    DaylightUI:Set("InfoPanel", "map.size", 260)
    T.eq(Tr.Width(), 260)
    T.eq(Tr.view:GetWidth(), 260, "the list follows the slider at once, no quest event needed")
    DaylightUI:Set("Quests", "matchMap", false)
    T.eq(Tr.Width(), 226)
end)

-- Ticket: with a thick minimap border, "Match the minimap's width" left the
-- tracker narrower than the minimap's frame: it matched the map picture alone
-- (its Size), not the box around it with its padding and border. The fake game
-- lays nothing out, so the panel's right edge is given and the rest follows
-- the anchors: the list hangs its top-right from the anchor, the box sits
-- BOX_PAD outside the list.
T.test("quests tracker: matching the minimap lines its box up with the minimap's frame, border and all", function()
    local Tr, ns, settle = tracker({ quests = { STEW } }, { infopanel = true, before = QW.panelWorld })
    local P, IT = stub.infopanel.Panel, stub.infopanel.Tracker
    function P.panel:GetRight() return 1900 end
    function P.panel:GetBottom() return 700 end
    DaylightUI:Set("Quests", "box", true)
    local pad = Tr.BOX_PAD[1]
    local function check(what)
        stub.RunTimers(); settle()
        T.truthy(P.side ~= "right", "the map is on the panel's right here")
        local frame = P.mapSize + 2 * P.inset
        local _, _, _, x = IT.anchor:GetPoint(1)
        local boxRight, boxW = x + pad, Tr.Width() + 2 * pad
        T.near(boxRight, 1900, 0.01, what .. ": the box's right edge is the minimap frame's")
        T.near(boxW, frame, 0.01, what .. ": as wide as the minimap's frame")
        T.near(Tr.view:GetWidth(), Tr.Width(), 0.01, what .. ": the list took that width")
    end
    check("default border")
    DaylightUI:Set("InfoPanel", "map.frameStyle.global", false)
    DaylightUI:Set("InfoPanel", "map.frameStyle.borderPx", 8)
    check("a thick border")
    DaylightUI:Set("InfoPanel", "map.size", 260)
    check("a bigger map")
    -- No box: the list's text lines up with the map picture itself.
    DaylightUI:Set("Quests", "box", false)
    stub.RunTimers(); settle()
    -- The anchor glides to its new spot.
    local d = DaylightUI.Motion.Driver()
    for _ = 1, 60 do stub.RunOnUpdate(d, 1 / 60) end
    local _, _, _, x = IT.anchor:GetPoint(1)
    T.near(x, 1900 - P.inset, 0.01, "no box: the list's right edge is the map's")
    T.near(Tr.Width(), P.mapSize, 0.01, "and as wide as the map")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The classic log files a starting area's quests under its own name (Northshire
-- Valley), while the game's zone text says Elwynn Forest. The subzone text names
-- it only in the open valley; in the Abbey it says Northshire Abbey.
local NORTHSHIRE = QW.quest(3, "Wolves Across the Border", { zone = "Northshire Valley" })
local function elwynnMaps(where)
    _G.GetSubZoneText = function() return where.sub end
    Enum.UIMapType = { Cosmic = 0, World = 1, Continent = 2, Zone = 3, Dungeon = 4, Micro = 5, Orphan = 6 }
    local maps = { [1429] = { mapID = 1429, name = "Elwynn Forest", mapType = 3, parentMapID = 1415 },
                   [1436] = { mapID = 1436, name = "Westfall", mapType = 3, parentMapID = 1415 },
                   [1415] = { mapID = 1415, name = "Eastern Kingdoms", mapType = 2, parentMapID = 947 } }
    C_Map.GetBestMapForUnit = function() return 1429 end
    C_Map.GetMapInfo = function(id) return maps[id] end
    C_Map.GetMapChildrenInfo = function(id)
        if id == 1415 then return { maps[1429], maps[1436] } end
    end
    -- Both quests have a spot on Elwynn's map, the Westfall one its hand-in.
    C_QuestLog.GetQuestsOnMap = function(id)
        if id == 1429 and where.spots then return { { questID = 3, x = 0.5, y = 0.4 }, { questID = 1, x = 0.4, y = 0.8 } } end
        return {}
    end
end
local function unElwynn() _G.GetSubZoneText = nil end

T.test("quests tracker: This zone counts the subzone the log names", function()
    local where = { sub = "Goldshire" }
    local Tr, ns, settle = tracker({ zone = "Elwynn Forest", quests = { STEW, NORTHSHIRE } },
        { before = function() elwynnMaps(where) end })
    DaylightUI:Set("Quests", "filter", "zone")
    settle()
    T.isnil(Tr.frames["quest:3"], "Goldshire isn't Northshire")
    where.sub = "Northshire Valley"
    stub.FireEvent("ZONE_CHANGED")
    settle()
    T.truthy(Tr.frames["quest:3"], "a new subzone in the same zone looks again")
    T.isnil(Tr.frames["quest:1"])
    unElwynn()
end)

T.test("quests tracker: This zone counts a part of the zone whose quests are on its map", function()
    local where = { sub = "Northshire Abbey", spots = true }
    local Tr, ns, settle = tracker({ zone = "Elwynn Forest", quests = { STEW, NORTHSHIRE } },
        { before = function() elwynnMaps(where) end })
    DaylightUI:Set("Quests", "filter", "zone")
    settle()
    T.truthy(Tr.frames["quest:3"], "Northshire Valley is in Elwynn: its quests are on Elwynn's map")
    T.isnil(Tr.frames["quest:1"], "Westfall is a zone of its own, though its hand-in is on this map")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    unElwynn()
end)

-- A zone on another continent is still a zone of its own: in the Riverglades
-- (Eastern Kingdoms) a tracked Desolace quest showed under "This zone".
T.test("quests tracker: This zone leaves out a zone on another continent", function()
    local maps = { [2548] = { mapID = 2548, name = "Riverglades", mapType = 3, parentMapID = 1415 },
                   [1415] = { mapID = 1415, name = "Eastern Kingdoms", mapType = 2, parentMapID = 947 },
                   [1443] = { mapID = 1443, name = "Desolace", mapType = 3, parentMapID = 1414 },
                   [1414] = { mapID = 1414, name = "Kalimdor", mapType = 2, parentMapID = 947 },
                   [947] = { mapID = 947, name = "Azeroth", mapType = 1, parentMapID = 946 } }
    local Tr, ns, settle = tracker({ zone = "Riverglades", quests = {
            QW.quest(5, "Down the Scarlet Path", { zone = "Desolace" }),
            QW.quest(6, "A Riverglades Errand", { zone = "Riverglades" }) } },
        { before = function()
            Enum.UIMapType = { Cosmic = 0, World = 1, Continent = 2, Zone = 3, Dungeon = 4, Micro = 5, Orphan = 6 }
            C_Map.GetBestMapForUnit = function() return 2548 end
            C_Map.GetMapInfo = function(id) return maps[id] end
            C_Map.GetMapChildrenInfo = function(id)
                if id == 1415 then return { maps[2548] } end
                if id == 1414 then return { maps[1443] } end
                if id == 947 then return { maps[1415], maps[2548], maps[1414], maps[1443] } end
            end
            C_QuestLog.GetQuestsOnMap = function(id)
                if id == 2548 then return { { questID = 5, x = 0.5, y = 0.5 }, { questID = 6, x = 0.4, y = 0.4 } } end
                return {}
            end
        end })
    DaylightUI:Set("Quests", "filter", "zone")
    settle()
    T.truthy(Tr.frames["quest:6"])
    T.isnil(Tr.frames["quest:5"], "Desolace is a zone in Kalimdor, not a part of the Riverglades")
end)

T.test("quests data: every header that counts as here comes first", function()
    local where = { sub = "Northshire Abbey", spots = true }
    local _, ns = load({ zone = "Elwynn Forest", quests = { STEW, QW.quest(2, "B", { zone = "Elwynn Forest" }), NORTHSHIRE } },
        { before = function() elwynnMaps(where) end })
    local d = ns.Data.Snapshot()
    T.truthy(d.here["Northshire Valley"]); T.truthy(d.here["Elwynn Forest"]); T.isnil(d.here.Westfall)
    T.eq(d.zone, "Elwynn Forest", "the zone itself stays the main one")
    T.eq(d.groups[3].name, "Westfall", "the zone and its part ahead of Westfall")
    unElwynn()
end)

T.test("quests tracker: the box only when asked", function()
    local Tr, ns, settle = tracker({ quests = { STEW } })
    T.eq(Tr.box:IsShown(), false)
    DaylightUI:Set("Quests", "box", true)
    settle()
    T.eq(Tr.box:IsShown(), true)
end)

T.test("quests tracker: hangs from the info panel's anchor, else under the screen's corner", function()
    local Tr = tracker({ quests = {} }, { infopanel = true, before = QW.panelWorld })
    T.eq(Tr.Default()[2], "DaylightUITrackerAnchor")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    Tr = tracker({ quests = {} })
    T.deq(Tr.Default(), Tr.FALLBACK)
end)

T.test("quests tracker: a spot the game's tracker was moved to carries over", function()
    load({ quests = {} }, { login = false })
    DaylightUI.DB.Positions()["infopanel.tracker"] = { 100, 50 }
    stub.FireEvent("PLAYER_LOGIN")
    stub.RunTimers()
    T.deq(DaylightUI.DB.Positions()["quests.tracker"], { 111, 50, follows = true }, "same top-right corner: (248 - 226) / 2 further right")
end)

T.test("quests tracker: Reset puts it under the panel, not where the game's tracker once was", function()
    load({ quests = {} }, { login = false, infopanel = true, before = QW.panelWorld })
    DaylightUI.DB.Positions()["infopanel.tracker"] = { -300, 100 }
    stub.FireEvent("PLAYER_LOGIN")
    stub.RunTimers()
    local P, IT = stub.infopanel.Panel, stub.infopanel.Tracker
    function P.panel:GetRight() return 1900 end
    function P.panel:GetBottom() return 700 end
    IT.Apply(DaylightUI:Get("InfoPanel", "tracker"))
    stub.RunTimers()
    local _, _, _, x, y = IT.anchor:GetPoint(1)
    T.near(x, IT.OwnX(1900), 0.01, "the anchor (our tracker's home) under the panel")
    T.eq(y, 700 - P.GAP)
end)

-- A player's report: with the meter under the minimap and a meter window
-- docked under it, the quest list's box sat flush on the window, with no gap.
-- The box reaches above the list's top (room for the header's buttons), so the
-- list hangs that much lower: the box keeps the panel's gap under the fold tab
-- and under each docked window.
T.test("quests tracker: with its box on, the box keeps clear of the fold tab and a docked meter window", function()
    load({ quests = { STEW } }, { login = false, infopanel = true, before = QW.panelWorld })
    stub.FireEvent("PLAYER_LOGIN")
    stub.RunTimers()
    local DUI, ns = DaylightUI, stub.infopanel
    local P, IT, MF, Q = ns.Panel, ns.Tracker, ns.MeterFrame, stub.quests.Tracker
    local TOP, RIGHT = 1000, 1900
    function P.holder:GetTop() return TOP end
    function P.holder:GetBottom() return TOP - self:GetHeight() end
    function P.holder:GetRight() return RIGHT end
    function P.holder:GetLeft() return RIGHT - self:GetWidth() end
    function P.panel:GetRight() return RIGHT end
    function P.panel:GetBottom() return TOP - P.holder:GetHeight() end
    local function settle()
        for _ = 1, 4 do
            stub.RunTimers()
            local d = DUI.Motion.Driver(); if d then stub.RunOnUpdate(d, 1) end
        end
    end
    DUI:Set("InfoPanel", "map.meterSide", "below")
    DUI:Set("Quests", "box", true)
    settle()
    IT.Apply(DUI:Get("InfoPanel", "tracker"))
    settle()
    T.eq(select(2, DaylightUIQuestTracker:GetPoint(1)), DaylightUITrackerAnchor, "the list hangs from the anchor")
    -- The box's top edge (scale 1): the anchor, then the box's own offset over the list.
    local function boxTop() return select(5, IT.anchor:GetPoint(1)) + select(5, Q.box:GetPoint(1)) end
    T.truthy(select(5, Q.box:GetPoint(1)) > 0, "the box reaches above the list's top")
    local tabBottom = P.panel:GetBottom() - P.tabBelow
    T.truthy(P.tabBelow > 0, "the fold tab hangs under the panel")
    T.near(boxTop(), tabBottom - P.GAP, 0.01, "the box's top a gap under the fold tab")
    -- A meter window docked under the panel: the box goes a gap under it.
    local id = ns.Windows.Add("damage")
    settle()
    local f = MF.hosts[id].frame
    local p = { f:GetPoint(1) }
    T.eq(p[2], P.holder, "the window docks under the panel")
    local winBottom = P.panel:GetBottom() + p[5] - f:GetHeight()
    T.near(boxTop(), winBottom - P.GAP, 0.01, "the box's top a gap under the window")
    -- Without the box the list's own top keeps that gap.
    DUI:Set("Quests", "box", false)
    settle()
    T.near(select(5, IT.anchor:GetPoint(1)), winBottom - P.GAP, 0.01, "no box: the list a gap under the window")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests tracker: a spot carried over from under the panel follows the data texts' strip", function()
    load({ quests = {} }, { login = false, infopanel = true, before = QW.panelWorld })
    local P, IT = stub.infopanel.Panel, stub.infopanel.Tracker
    local bottom = 700
    function P.panel:GetRight() return 1900 end
    function P.panel:GetBottom() return bottom end
    -- Where the game's tracker sat under the panel (saved by the info panel
    -- once it got there), carried over: its top-right at the panel's corner.
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    DaylightUI.DB.Positions()["infopanel.tracker"] = { 1900 - IT.HANDLE[1] / 2 - W / 2, 700 - P.GAP - IT.HANDLE[2] / 2 - H / 2 }
    stub.FireEvent("PLAYER_LOGIN")
    stub.RunTimers()
    T.truthy(DaylightUI.DB.Positions()["quests.tracker"], "carried over")
    -- The strip comes on: the panel grows down by its height.
    bottom = 700 - stub.infopanel.DataTexts.Room({ data = { enabled = true, textSize = 11 } })
    DaylightUI:Set("InfoPanel", "data.enabled", true)
    stub.RunTimers()
    T.isnil(DaylightUI.DB.Positions()["quests.tracker"], "the spot was the panel's, not the player's: dropped")
    local point, rel = DaylightUIQuestTracker:GetPoint(1)
    T.eq(point, "TOPRIGHT"); T.eq(rel, DaylightUITrackerAnchor, "hangs from the anchor again, so it follows from now on")
    -- A spot moved anywhere else stays.
    DaylightUI.DB.Positions()["quests.tracker"] = { -300, 100 }
    DaylightUI:Set("InfoPanel", "data.enabled", false)
    stub.RunTimers()
    T.deq(DaylightUI.DB.Positions()["quests.tracker"], { -300, 100 })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A player report: moved a little lower under the panel (the magnet keeps
-- its right edge on the panel's), it went back under the panel at the next
-- login. Only a spot carried over from the game's tracker follows the strip.
T.test("quests tracker: a spot moved by hand just under the panel stays after a reload", function()
    load({ quests = {} }, { login = false, infopanel = true, before = QW.panelWorld })
    local P = stub.infopanel.Panel
    function P.panel:GetRight() return 1900 end
    function P.panel:GetBottom() return 700 end
    stub.FireEvent("PLAYER_LOGIN")
    stub.RunTimers()
    local h = DaylightUIQuestTracker
    local Movers = DaylightUI.Movers
    -- Dragged one grid step lower, right edge still on the panel's.
    h.__center = { 1900 - h:GetWidth() / 2, 700 - P.GAP - Movers.GRID - h:GetHeight() / 2 }
    Movers.Save("quests.tracker", true)
    h.__center = nil
    local spot = DaylightUI.DB.Copy(DaylightUI.DB.Positions()["quests.tracker"])
    T.truthy(spot, "saved")
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    stub.RunTimers()
    T.deq(DaylightUI.DB.Positions()["quests.tracker"], spot, "kept")
    DaylightUI:Set("InfoPanel", "data.enabled", true)
    stub.RunTimers()
    T.deq(DaylightUI.DB.Positions()["quests.tracker"], spot, "the strip coming on doesn't take it either")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A player's report: snapping the tracker back onto the panel's bottom edge
-- never made it follow the meter again, and any other spot overlapped it.
-- Dropped flush on that edge (the magnet's snap), it hangs from the anchor again.
T.test("quests tracker: dropped flush on the panel's bottom edge, it hangs under the panel again", function()
    load({ quests = {} }, { login = false, infopanel = true, before = QW.panelWorld })
    local P = stub.infopanel.Panel
    function P.panel:GetRight() return 1900 end
    function P.panel:GetBottom() return 700 end
    stub.FireEvent("PLAYER_LOGIN")
    stub.RunTimers()
    local h = DaylightUIQuestTracker
    local Movers = DaylightUI.Movers
    h.__center = { 1900 - h:GetWidth() / 2, 700 - h:GetHeight() / 2 }
    Movers.Save("quests.tracker", true)
    h.__center = nil
    T.truthy(DaylightUI.DB.Positions()["quests.tracker"], "saved where it was dropped")
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    stub.RunTimers()
    T.isnil(DaylightUI.DB.Positions()["quests.tracker"], "flush on the panel: the panel's spot again")
    local point, rel = h:GetPoint(1)
    T.eq(point, "TOPRIGHT"); T.eq(rel, DaylightUITrackerAnchor, "hangs from the anchor, so it follows the meter")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests tracker: its box dropped flush on the panel's bottom edge hangs there again too", function()
    load({ quests = { STEW } }, { login = false, infopanel = true, before = QW.panelWorld })
    local P = stub.infopanel.Panel
    function P.panel:GetRight() return 1900 end
    function P.panel:GetBottom() return 700 end
    stub.FireEvent("PLAYER_LOGIN")
    DaylightUI:Set("Quests", "box", true)
    stub.RunTimers()
    local h, pad = DaylightUIQuestTracker, stub.quests.Tracker.BOX_PAD
    h.__center = { 1900 - pad[1] - h:GetWidth() / 2, 700 - pad[2] - h:GetHeight() / 2 }
    DaylightUI.Movers.Save("quests.tracker", true)
    h.__center = nil
    T.truthy(DaylightUI.DB.Positions()["quests.tracker"], "saved where it was dropped")
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    stub.RunTimers()
    T.isnil(DaylightUI.DB.Positions()["quests.tracker"], "the panel's spot again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests tracker: unlock mode lines up its box when that shows, else the list", function()
    local Tr, _, settle = tracker({ quests = { STEW } })
    local e = DaylightUI.Movers.Get(Tr.MOVER)
    T.eq(e.seen(), Tr.view, "no box: the list")
    DaylightUI:Set("Quests", "box", true)
    settle()
    T.eq(e.seen(), Tr.box, "the box")
end)

-- A player's report: with the meter under the minimap and two meter windows
-- docked under it, the list stayed right under the folded panel, over the
-- windows, and didn't move when the meter slid out at a pull. Its spot was the
-- game's tracker's old one under the panel, carried over at every login and
-- kept because the docked windows had moved the list's spot further down.
T.test("quests tracker: an old spot under the panel lets go with two windows docked, so the list hangs under both and slides with the meter", function()
    local Tr = tracker({ quests = { STEW } }, { infopanel = true, before = QW.panelWorld })
    local DUI = DaylightUI
    local IP = stub.infopanel
    local P, IT, MF = IP.Panel, IP.Tracker, IP.MeterFrame
    -- The fake game has no layout: the panel pinned by its top-right corner.
    local TOP, RIGHT = 1000, 1900
    function P.holder:GetTop() return TOP end
    function P.holder:GetBottom() return TOP - self:GetHeight() end
    function P.holder:GetRight() return RIGHT end
    function P.holder:GetLeft() return RIGHT - self:GetWidth() end
    function P.panel:GetRight() return RIGHT end
    function P.panel:GetBottom() return TOP - P.holder:GetHeight() end
    function P.panel:GetTop() return P.panel:GetBottom() + self:GetHeight() end
    local function y() return select(5, IT.anchor:GetPoint(1)) end
    local function glide() local d = DUI.Motion.Driver(); if d then stub.RunOnUpdate(d, 1) end end
    DUI:Set("InfoPanel", "map.meterSide", "below")
    -- The panel's meter (off in a new setup) only in a fight: folded now, out at the pull.
    DUI:Set("InfoPanel", "meter.enabled", true)
    DUI:Set("InfoPanel", "meter.inCombat", true)
    stub.RunTimers()
    stub.RunOnUpdate(P.slide.driver, 1)
    local one, two = IP.Windows.Add("damage"), IP.Windows.Add("healing")
    stub.RunTimers()
    stub.RunOnUpdate(P.slide.driver, 1)
    glide()
    local f1, f2 = MF.hosts[one].frame, MF.hosts[two].frame
    T.eq(select(2, f1:GetPoint(1)), P.holder, "the first window docks under the panel")
    T.eq(select(2, f2:GetPoint(1)), f1, "the second under the first")
    T.truthy(P.slide.p < 0.01, "the meter is folded")
    -- The game's tracker's spot from before: its top-right at the folded
    -- panel's bottom corner, carried over to this tracker at login.
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    local pos = DUI.DB.Positions()
    pos["infopanel.tracker"] = { RIGHT - IT.HANDLE[1] / 2 - W / 2, P.panel:GetBottom() - P.GAP - IT.HANDLE[2] / 2 - H / 2, follows = true }
    pos["quests.tracker"] = nil
    Tr.Migrate()
    T.truthy(pos["quests.tracker"], "carried over")
    DUI.Movers.Apply("quests.tracker")
    stub.RunTimers()
    IT.Apply(DUI:Get("InfoPanel", "tracker"))
    stub.RunTimers()
    glide()
    T.isnil(pos["quests.tracker"], "Daylight UI's spot under the panel: let go")
    local h = DaylightUIQuestTracker
    local point, rel = h:GetPoint(1)
    T.eq(point, "TOPRIGHT"); T.eq(rel, DaylightUITrackerAnchor, "hangs from the anchor again")
    local function under() return P.panel:GetBottom() - P.GAP - P.tabBelow - f1:GetHeight() - MF.GAP - f2:GetHeight() - MF.GAP end
    T.near(y(), under(), 0.01, "under both windows")
    -- The next login doesn't carry the old spot over again.
    Tr.Migrate()
    T.isnil(pos["quests.tracker"], "carried over once")
    -- The pull: the meter slides out, both windows ride its edge, the list under them.
    local folded = y()
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    stub.EnterCombat()
    stub.RunOnUpdate(P.slide.driver, P.SLIDE / 2)
    T.truthy(y() < folded, "on its way down mid-slide")
    T.near(y(), under(), 0.01, "mid-slide, under both windows")
    stub.RunOnUpdate(P.slide.driver, P.SLIDE * 2)
    glide()
    T.truthy(P.slide.p > 0.99, "the meter is out")
    T.near(y(), under(), 0.01, "under the meter and both windows")
    T.eq(select(2, h:GetPoint(1)), DaylightUITrackerAnchor, "still on the anchor")
    -- The fight ends: the meter folds and the list comes back up with it.
    stub.LeaveCombat()
    stub.RunTimers()
    stub.RunOnUpdate(P.slide.driver, P.SLIDE * 2)
    glide()
    T.truthy(P.slide.p < 0.01, "folded again")
    T.near(y(), folded, 0.01, "back under the windows at rest")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

local function spyMotion()
    local M, seen = DaylightUI.Motion, {}
    for _, name in ipairs({ "Bump", "Pop", "Flash" }) do
        local orig = M[name]
        M[name] = function(region, ...) table.insert(seen, { name, region }); return orig(region, ...) end
    end
    return seen
end
local function count(seen, name, region)
    local n = 0
    for _, s in ipairs(seen) do if s[1] == name and (region == nil or s[2] == region) then n = n + 1 end end
    return n
end

T.test("quests tracker: a level up recolors a title that turned green", function()
    local Tr = tracker({ quests = { QW.quest(1, "A", { difficulty = 2 }) } })
    local function title(name)
        local c = QW.COLORS[name]
        T.rgb(Tr.frames["quest:1"].lines.title.label.__textColor, { DaylightUI.Style.Soften(c.r, c.g, c.b) }, name)
    end
    title("difficult")
    QW.state.quests[1].difficulty = 1
    stub.FireEvent("PLAYER_LEVEL_UP"); stub.RunTimers()
    stub.RunOnUpdate(DaylightUI.Motion.Driver(), 1)
    title("standard")
end)

-- QUEST_LOG_UPDATE comes many a second in a fight, and each look reads the
-- whole log; anything that isn't a bare update still runs next frame.
T.test("quests tracker: a bare quest update waits longer in a fight, and progress still counts", function()
    local Tr, ns = tracker({ quests = { STEW, QW.quest(2, "B", { objs = { { text = "1/5 Y", have = 1, need = 5 } } }) } })
    stub.RunTimers()
    local waits, after = {}, C_Timer.After
    C_Timer.After = function(s, fn) waits[#waits + 1] = s; return after(s, fn) end
    stub.FireEvent("QUEST_LOG_UPDATE")
    T.eq(waits[#waits], Tr.LOG_WAIT, "out of a fight")
    stub.RunTimers()
    stub.combat = true
    stub.FireEvent("QUEST_LOG_UPDATE")
    T.eq(waits[#waits], Tr.LOG_WAIT_FIGHT, "in one")
    C_Timer.After = after
    local recent = Tr.Recent()
    QW.state.quests[2].objs[1] = { text = "2/5 Y", have = 2, need = 5 }
    stub.RunTimers()
    T.truthy(recent[2], "the count going up is seen once the wait is over")
    local first = recent[2]
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.eq(recent[2], first, "no second count for the same progress")
    QW.state.quests[2].objs[1] = { text = "3/5 Y", have = 3, need = 5 }
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.truthy(recent[2] > first, "and the next one counts too")
    stub.combat = false
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests tracker: a quest event that changes nothing shown paints nothing; a new subzone isn't a change", function()
    local Tr, ns = tracker({ quests = { STEW, QW.quest(2, "B", { objs = { { text = "1/5 Y", have = 1, need = 5 } } }) } })
    local paints, orig = 0, ns.Rows.Paint
    ns.Rows.Paint = function(...) paints = paints + 1; return orig(...) end
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.eq(paints, 0, "the same list: nothing repainted")
    local snaps, snap = 0, ns.Data.Snapshot
    ns.Data.Snapshot = function(...) snaps = snaps + 1; return snap(...) end
    stub.FireEvent("ZONE_CHANGED"); stub.RunTimers()
    T.eq(snaps, 0, "same zone, another part of it: not even a look at the log")
    QW.state.quests[2].objs[1] = { text = "2/5 Y", have = 2, need = 5 }
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.truthy(paints > 0, "a count going up does paint")
    paints = 0
    Tr.Apply()
    T.truthy(paints > 0, "a setting always lays it out")
    ns.Rows.Paint, ns.Data.Snapshot = orig, snap
end)

T.test("quests effects: a count going up rolls and bumps that number only", function()
    local Tr, ns, settle = tracker({ quests = { STEW, QW.quest(2, "B", { objs = { { text = "1/5 Y", have = 1, need = 5 } } }) } })
    local seen = spyMotion()
    QW.state.quests[1].objs[2] = { text = "4/6 Goretusk Snout", have = 4, need = 6 }
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    local count2 = Tr.frames["quest:1"].lines["obj:2"].count
    local roll = count2.__duiRoll
    T.truthy(roll and roll.holder:IsShown(), "the count rolls")
    T.eq(count(seen, "Bump", roll.holder), 1, "the rolled number bumps")
    T.eq(#seen, 1, "nothing else moved")
end)

T.test("quests effects: objective count rolls in a fight and nothing moves", function()
    local Tr, ns, settle = tracker({ quests = { STEW } })
    settle()
    local f = Tr.frames["quest:1"]
    local points = {}
    for key, l in pairs(f.lines) do if l.label then points[key] = { l.label:GetPoint(1) } end end
    local fpoint = { f:GetPoint(1) }
    stub.EnterCombat()
    QW.state.quests[1].objs[2] = { text = "4/6 Goretusk Snout", have = 4, need = 6 }
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    local c = f.lines["obj:2"].count
    T.eq(c:GetText(), "4/6", "the count is written at once")
    T.truthy(c.__duiRoll and c.__duiRoll.holder:IsShown(), "and rolls, in a fight too")
    local function same(a, b, why)
        for i = 1, 5 do T.truthy(a[i] == b[i], why .. " (" .. i .. "): " .. tostring(a[i]) .. " vs " .. tostring(b[i])) end
    end
    same({ f:GetPoint(1) }, fpoint, "the quest's block stays where it was")
    for key, l in pairs(f.lines) do
        if l.label then same({ l.label:GetPoint(1) }, points[key], "line " .. key .. " stays put") end
    end
    for _ = 1, 30 do stub.RunOnUpdate(DaylightUI.Motion.Driver(), 1 / 30) end
    T.eq(c:GetAlpha(), 1, "the count's own text is back after the roll")
    T.falsy(c.__duiRoll.holder:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    stub.LeaveCombat()
end)

T.test("quests effects: an objective done gets the sheen and the tick", function()
    local Tr, ns = tracker({ quests = { STEW } })
    local seen = spyMotion()
    QW.state.quests[1].objs[1] = { text = "5/5 Stringy Vulture Meat", have = 5, need = 5, done = true }
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    local l = Tr.frames["quest:1"].lines["obj:1"]
    T.eq(l.sheen.anim:IsPlaying(), true)
    T.eq(count(seen, "Pop", l.tick), 1)
end)

-- How often our quest chime played (Media/sounds/shh-quest3.ogg).
local function chimes()
    local n = 0
    for _, file in ipairs(QW.Calls("soundFile")) do
        if file == DaylightUI.Sound.FILES.quest then n = n + 1 end
    end
    return n
end

T.test("quests effects: a quest turning ready pops its '?' and plays our chime once", function()
    local Tr, ns = tracker({ quests = { STEW } })
    local seen = spyMotion()
    QW.state.quests[1].complete = true
    QW.state.quests[1].turnIn = "Return to Salma"
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.eq(count(seen, "Pop", Tr.frames["quest:1"].ready), 1)
    T.eq(chimes(), 1)
    T.eq(#QW.Calls("sound"), 0, "not the game's hand-in sound")
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.eq(chimes(), 1, "not again")
end)

-- The gold sheen on a quest's title: playing, in the ready color.
local function goldSheen(Tr, f)
    local s = f.lines.title.sheen
    T.truthy(s, "the title has a sheen")
    T.eq(s.anim:IsPlaying(), true, "it runs")
    local c = Tr.Look().c.ready
    local to = s.left.__gradient[3]
    T.rgb({ to.r, to.g, to.b }, { c[1], c[2], c[3] }, "gold")
end

T.test("quests effects: a quest turning ready runs a gold sheen across its title", function()
    local Tr = tracker({ quests = { STEW } })
    QW.state.quests[1].complete = true
    QW.state.quests[1].turnIn = "Return to Salma"
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    goldSheen(Tr, Tr.frames["quest:1"])
end)

T.test("quests effects: no gold sheen on a quest already ready at login", function()
    local Tr = tracker({ quests = { QW.quest(1, "A", { complete = true, turnIn = "Return" }) } })
    T.eq(Tr.frames["quest:1"].ready:IsShown(), true)
    T.eq(Tr.frames["quest:1"].lines.title.sheen.anim:IsPlaying(), false)
end)

T.test("quests effects: the gold sheen plays inside a combat hold", function()
    local Tr = tracker({ quests = { STEW, QW.quest(2, "B", { item = { link = "|cffffffff|Hitem:5862::::::::|h[Seaforium]|h|r", icon = 1, charges = 1 } }) } })
    stub.secure = true
    stub.EnterCombat()
    QW.state.quests[1].complete = true      -- quest 1 folds: quest 2 would move up
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.eq(Tr.held, true)
    goldSheen(Tr, Tr.frames["quest:1"])
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests effects: a turn-in leaves with the long slow slide; an untrack keeps the short one", function()
    local Tr, ns, settle = tracker({ quests = { STEW, QW.quest(2, "B"), QW.quest(3, "C") } })
    local M = DaylightUI.Motion
    local f1, f2 = Tr.frames["quest:1"], Tr.frames["quest:2"]
    table.remove(QW.state.quests, 1)
    stub.FireEvent("QUEST_TURNED_IN", 1, 0, 0)
    stub.FireEvent("QUEST_REMOVED", 1)
    stub.FireEvent("QUEST_WATCH_LIST_CHANGED", 1, false)
    stub.RunTimers()
    T.eq(ns.Animate.LEAVE_FAR_DX, 40)
    local dx = ns.Animate.State(f1).ch.dx
    T.eq(dx.to, ns.Animate.LEAVE_FAR_DX); T.eq(dx.dur, M.SLOW)
    settle()
    T.isnil(Tr.frames["quest:1"], "gone")
    QW.state.quests[1].watched = false
    stub.FireEvent("QUEST_WATCH_LIST_CHANGED", 2, false); stub.RunTimers()
    dx = ns.Animate.State(f2).ch.dx
    T.eq(dx.to, ns.Animate.LEAVE_DX); T.eq(dx.dur, M.NORMAL)
end)

T.test("quests effects: the chime can be turned off", function()
    local Tr = tracker({ quests = { STEW } })
    DaylightUI:Set("Quests", "sound", false)
    QW.state.quests[1].complete = true
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.eq(chimes(), 0)
end)

T.test("quests effects: Soft UI sounds off silences the chime too", function()
    local Tr = tracker({ quests = { STEW } })
    DaylightUI:Set("general", "sounds", false)
    QW.state.quests[1].complete = true
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.eq(chimes(), 0)
end)

-- The switch lives on General > Sound and writes the tracker's own setting.
local function chimeItem()
    for _, page in DaylightUI.Options.Pages() do
        for _, g in ipairs(page.groups or {}) do
            for _, item in ipairs(g.items or {}) do
                if item.label == "Quest ready chime" then return item, page, g end
            end
        end
    end
end

T.test("quests options: the chime's switch sits on General > Sound and writes Quests.sound", function()
    tracker({ quests = { STEW } })
    local item, page, g = chimeItem()
    T.truthy(item, "found")
    T.eq(g.label, "Sound")
    T.eq(item.get(), true, "on by default")
    item.set(false)
    T.eq(DaylightUI:Get("Quests", "sound"), false)
    T.eq(item.get(), false)
    T.eq(item.hidden(), false, "shown while the tracker is on")
    T.eq(item.disabled(function(k) if k == "sounds" then return false end end), true, "dims with Soft UI sounds off")
end)

T.test("quests effects: accepting slides one quest in; the rest only glide", function()
    local Tr, ns = tracker({ quests = { STEW } })
    table.insert(QW.state.quests, 1, QW.quest(7, "Goretusk Liver Pie"))
    stub.FireEvent("QUEST_ACCEPTED", 7); stub.RunTimers()
    local new, old = ns.Animate.State(Tr.frames["quest:7"]), ns.Animate.State(Tr.frames["quest:1"])
    T.truthy(new.ch.dx and new.ch.a, "slides and fades in")
    T.truthy(old.ch.y, "the other glides down")
    T.isnil(old.ch.a)
end)

T.test("quests effects: turn-in mid-glide turns round without a jump", function()
    local Tr, ns, settle = tracker({ quests = { STEW, QW.quest(2, "B"), QW.quest(3, "C") } })
    table.insert(QW.state.quests, 1, QW.quest(7, "New"))
    stub.FireEvent("QUEST_ACCEPTED", 7); stub.RunTimers()
    for _ = 1, 6 do stub.RunOnUpdate(ns.Animate.driver, 1 / 60) end
    local f3 = Tr.frames["quest:3"]
    local mid = ns.Animate.State(f3).y
    QW.state.quests[2].watched = false
    stub.FireEvent("QUEST_WATCH_LIST_CHANGED", 1, false); stub.RunTimers()
    stub.RunOnUpdate(ns.Animate.driver, 1 / 60)
    T.truthy(math.abs(ns.Animate.State(f3).y - mid) < 6, "turns round from where it was")
    T.eq(Tr.frames["quest:3"], f3)
end)

T.test("quests effects: nothing plays at login or after a loading screen", function()
    local seen
    local Tr = tracker({ quests = { STEW } }, { before = function() end })
    seen = spyMotion()
    stub.FireEvent("PLAYER_ENTERING_WORLD"); stub.RunTimers()
    T.eq(#seen, 0)
end)

-- Most recent progress first: the quests' order on screen, by id.
local function order(Tr)
    local out = {}
    for _, b in ipairs(Tr.shown) do if b.kind == "quest" then out[#out + 1] = b.quest.id end end
    return out
end
local function kills(have) return { { text = have .. "/14 Murloc", have = have, need = 14 } } end
local THREE = { quests = {
    QW.quest(1, "A", { objs = kills(1) }), QW.quest(2, "B", { objs = kills(1) }),
    QW.quest(3, "C", { zone = "Elwynn Forest", objs = kills(1) }) } }

T.test("quests order: progress moves a quest to the top of its zone, and its zone to the top", function()
    local Tr, ns = tracker(THREE)
    T.deq(order(Tr), { 1, 2, 3 })
    QW.state.quests[2].objs = kills(2)
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.deq(order(Tr), { 2, 1, 3 })
    T.truthy(ns.Animate.State(Tr.frames["quest:1"]).ch.y, "the others glide")
    QW.state.quests[3].objs = kills(2)
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.deq(order(Tr), { 3, 2, 1 }, "Elwynn rises over the zone you're in")
    QW.state.quests[1].objs = kills(2)
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.deq(order(Tr), { 1, 2, 3 }, "newest first")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests order: a bar filling, an objective done and a quest turning ready count", function()
    local Tr = tracker({ quests = {
        QW.quest(1, "A", { objs = kills(1) }),
        QW.quest(2, "B", { pct = 10, objs = { { text = "Explore: 10%", type = "progressbar" } } }),
        QW.quest(3, "C", { objs = { { text = "Speak to Gryan" } } }) } })
    QW.state.quests[2].pct = 40
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.deq(order(Tr), { 2, 1, 3 }, "bar")
    QW.state.quests[3].objs[1].done = true
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.deq(order(Tr), { 3, 2, 1 }, "done")
    QW.state.quests[1].complete = true
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.deq(order(Tr), { 1, 3, 2 }, "ready")
end)

T.test("quests order: a count going down or a new quest moves nothing", function()
    local Tr = tracker({ quests = { QW.quest(1, "A", { objs = kills(1) }), QW.quest(2, "B", { objs = kills(3) }) } })
    QW.state.quests[2].objs = kills(2)
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.deq(order(Tr), { 1, 2 }, "down")
    table.insert(QW.state.quests, QW.quest(7, "New", { objs = kills(5) }))
    stub.FireEvent("QUEST_ACCEPTED", 7); stub.RunTimers()
    T.deq(order(Tr), { 1, 2, 7 }, "a new quest isn't progress")
end)

T.test("quests order: switched off, the game's order stays", function()
    local Tr = tracker(THREE)
    DaylightUI:Set("Quests", "sort", "zone")
    stub.RunTimers()
    QW.state.quests[2].objs = kills(2)
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.deq(order(Tr), { 1, 2, 3 })
    DaylightUI:Set("Quests", "sort", "recent")
    stub.RunTimers()
    T.deq(order(Tr), { 2, 1, 3 }, "on again: what moved meanwhile goes first")
end)

-- Level across zones, and the zone you're in first: both off by default.
local LEVELS = { quests = {
    QW.quest(1, "A", { level = 12, objs = kills(1) }),
    QW.quest(2, "B", { level = 9, objs = kills(1) }),
    QW.quest(3, "C", { zone = "Elwynn Forest", level = 5, objs = kills(1) }),
    QW.quest(4, "D", { zone = "Elwynn Forest", level = 9, objs = kills(1) }),
    QW.quest(5, "E", { level = 9, objs = kills(1) }) } }

T.test("quests order: the level and zone-first picks leave the defaults alone", function()
    local Tr = tracker(LEVELS)
    T.eq(DaylightUI:Get("Quests", "sort"), "recent")
    T.eq(DaylightUI:Get("Quests", "hereFirst"), false)
    T.deq(order(Tr), { 1, 2, 5, 3, 4 }, "the game's order, the zone you're in first")
end)

T.test("quests order: level across zones orders the zones by their lowest quest, ties keep their place", function()
    local Tr = tracker(LEVELS)
    DaylightUI:Set("Quests", "sort", "levelAll")
    stub.RunTimers()
    T.deq(order(Tr), { 3, 4, 2, 5, 1 }, "Elwynn (5) over Westfall (9), each by level")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests order: level across zones with zone names off is one list by level", function()
    local Tr = tracker(LEVELS)
    DaylightUI:Set("Quests", "zoneNames", false)
    DaylightUI:Set("Quests", "sort", "levelAll")
    stub.RunTimers()
    T.deq(order(Tr), { 3, 2, 5, 4, 1 }, "levels 5, 9, 9, 9, 12; the 9s keep the list's order")
    stub.EnterCombat()
    QW.state.quests[1].level = 1
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.deq(order(Tr), { 3, 2, 5, 4, 1 }, "nothing re-sorts in a fight")
    stub.LeaveCombat(); stub.RunTimers()
    T.deq(order(Tr), { 1, 3, 2, 5, 4 })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests order: the zone you're in stays on top over newer progress, and follows you", function()
    local Tr = tracker(THREE)
    DaylightUI:Set("Quests", "hereFirst", true)
    stub.RunTimers()
    QW.state.quests[3].objs = kills(2)
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.deq(order(Tr), { 1, 2, 3 }, "Elwynn's progress doesn't rise over Westfall while you're in Westfall")
    QW.state.quests[2].objs = kills(2)
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.deq(order(Tr), { 2, 1, 3 }, "inside the zone, newest progress still goes first")
    QW.state.zone = "Elwynn Forest"
    stub.FireEvent("ZONE_CHANGED_NEW_AREA"); stub.RunTimers()
    T.deq(order(Tr), { 3, 2, 1 }, "walking into Elwynn brings it up over Westfall's newer progress")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests order: zone first and level across zones together", function()
    local Tr = tracker(LEVELS)
    DaylightUI:Set("Quests", "zoneNames", false)
    DaylightUI:Set("Quests", "sort", "levelAll")
    DaylightUI:Set("Quests", "hereFirst", true)
    stub.RunTimers()
    T.deq(order(Tr), { 2, 5, 1, 3, 4 }, "Westfall's by level, then Elwynn's")
    DaylightUI:Set("Quests", "zoneNames", true)
    stub.RunTimers()
    T.deq(order(Tr), { 2, 5, 1, 3, 4 }, "with zone names: Westfall's group first")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests saved data: the old map marks' and quest givers' lists are cleared at login", function()
    tracker({ quests = { STEW } })
    local saved = DaylightUIDB
    saved.characters["Other-Realm"] = { questGiversSeen = { [1] = true }, questMarksHidden = { [2] = true }, install = "installed" }
    local key = DaylightUI.DB.CharKey()
    saved.characters[key].questPinsHidden = { [3] = true }
    tracker({ quests = { STEW } }, { before = function() _G.DaylightUIDB = saved end })
    local other = DaylightUIDB.characters["Other-Realm"]
    T.isnil(other.questGiversSeen); T.isnil(other.questMarksHidden)
    T.eq(other.install, "installed", "the rest stays")
    T.isnil(DaylightUIDB.characters[key].questPinsHidden)
end)

T.test("quests order: in a fight the zones stay; after it the newest goes first", function()
    local Tr = tracker(THREE)
    QW.state.quests[3].objs = kills(2)
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.deq(order(Tr), { 3, 1, 2 })
    stub.EnterCombat()
    QW.state.quests[1].objs = kills(2)
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.deq(order(Tr), { 3, 1, 2 }, "nothing re-sorts in a fight")
    stub.LeaveCombat(); stub.RunTimers()
    T.deq(order(Tr), { 1, 2, 3 })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests order: kept per character through a reload; a quest that leaves is forgotten", function()
    local Tr = tracker(THREE)
    QW.state.quests[2].objs = kills(2)
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    local saved = DaylightUIDB
    local spec = { quests = { QW.quest(1, "A", { objs = kills(1) }), QW.quest(2, "B", { objs = kills(2) }),
                              QW.quest(3, "C", { zone = "Elwynn Forest", objs = kills(1) }) } }
    Tr = tracker(spec, { before = function() _G.DaylightUIDB = saved end })
    T.deq(order(Tr), { 2, 1, 3 }, "after the reload")
    table.remove(QW.state.quests, 2)
    stub.FireEvent("QUEST_REMOVED", 2); stub.RunTimers()
    T.isnil(DaylightUI.DB.Character().questRecent[2])
end)

T.test("quests order: in combat a move that would shift an item quest waits for the fight's end", function()
    local Tr = tracker({ quests = { QW.quest(1, "A", { objs = kills(1), item = { link = "|cffffffff|Hitem:5862::::::::|h[Seaforium]|h|r", icon = 1, charges = 1 } }),
                                    QW.quest(2, "B", { objs = kills(1) }) } })
    stub.secure = true
    stub.EnterCombat()
    QW.state.quests[2].objs = kills(2)
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.deq(order(Tr), { 1, 2 }, "nothing moves under the item button (nothing re-sorts in a fight)")
    stub.LeaveCombat(); stub.RunTimers()
    T.deq(order(Tr), { 2, 1 })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

local ITEM = { link = "|cffffffff|Hitem:5862::::::::|h[Seaforium]|h|r", icon = 1234, charges = 2 }

T.test("quests fight fold: in a fight only the priority quest and item quests stay, all back after", function()
    local Tr, ns = tracker({ quests = { QW.quest(1, "A", { objs = kills(1) }), QW.quest(2, "B", { objs = kills(1), item = ITEM }),
                                        QW.quest(3, "C", { objs = kills(1) }), QW.quest(4, "D", { objs = kills(1) }) } })
    DaylightUI:Set("Quests", "sort", "zone")
    DaylightUI:Set("Quests", "fightFocus", true)
    QW.state.focus = 3
    stub.FireEvent("SUPER_TRACKING_CHANGED"); stub.RunTimers()
    T.deq(order(Tr), { 1, 2, 3, 4 })
    stub.secure = true
    stub.EnterCombat()
    T.deq(order(Tr), { 2, 3 }, "folds as the fight starts, the item quest moving up with its button")
    T.eq(Tr.held, false)
    QW.state.quests[1].objs = kills(2)
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.deq(order(Tr), { 2, 3 }, "stays folded through the fight")
    QW.state.focus = 4
    stub.FireEvent("SUPER_TRACKING_CHANGED"); stub.RunTimers()
    T.deq(order(Tr), { 2, 4 }, "a new priority quest mid-fight shows instead")
    stub.LeaveCombat(); stub.RunTimers()
    T.deq(order(Tr), { 1, 2, 3, 4 }, "unfolds after the fight")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests fight fold: off by default, the list stays whole in a fight", function()
    local Tr = tracker({ quests = { QW.quest(1, "A"), QW.quest(2, "B") } })
    QW.state.focus = 2
    stub.EnterCombat(); stub.RunTimers()
    T.deq(order(Tr), { 1, 2 })
end)

T.test("quests items: one secure button per quest with an item", function()
    local Tr, ns = tracker({ quests = { QW.quest(1, "A", { item = ITEM }), QW.quest(2, "B") } })
    local b = ns.Items.buttons[1]
    T.truthy(b, "made")
    T.eq(b:IsProtected(), true)
    T.eq(b:GetAttribute("type"), "item")
    T.eq(b:GetAttribute("item"), "item:5862")
    T.isnil(ns.Items.buttons[2])
end)

T.test("quests items: in combat a change that would move an item quest waits", function()
    local Tr, ns, settle = tracker({ quests = { STEW, QW.quest(2, "B", { item = ITEM }) } })
    stub.secure = true
    local y2 = Tr.shown[4].y
    stub.EnterCombat()
    QW.state.quests[1].complete = true      -- quest 1 folds: quest 2 would move up
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.eq(Tr.held, true)
    T.eq(Tr.shown[4].y, y2, "the layout on screen is the old one")
    T.eq(Tr.frames["quest:1"].ready:IsShown(), true, "the '?' shows at once anyway")
    stub.LeaveCombat(); stub.RunTimers()
    T.eq(Tr.held, false)
    T.truthy(Tr.shown[4].y < y2, "after the fight it moves")
end)

T.test("quests items: in combat a change below the last item quest plays at once", function()
    -- (its own id: STEW is quest 1 too)
    local Tr, ns = tracker({ quests = { QW.quest(1, "A", { item = ITEM }), QW.quest(2, "Westfall Stew", { objs = STEW.objs }) } })
    DaylightUI:Set("Quests", "sort", "zone")   -- else turning ready takes quest 2 to the top
    stub.RunTimers()
    stub.EnterCombat()
    QW.state.quests[2].complete = true
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.eq(Tr.held, false)
end)

-- growUp: the list stands on its bottom, so a change below the item quest
-- that makes the list shorter still moves the item quest's row.
T.test("quests items: growing up, in combat a change below the item quest that changes the height waits", function()
    local Tr, ns = tracker({ quests = { QW.quest(1, "A", { item = ITEM }), QW.quest(2, "Westfall Stew", { objs = STEW.objs }) } })
    DaylightUI:Set("Quests", "sort", "zone")
    DaylightUI:Set("Quests", "growUp", true)
    stub.RunTimers()
    local h = Tr.contentHeight
    stub.EnterCombat()
    QW.state.quests[2].complete = true      -- quest 2 folds into its ready line: the list gets shorter
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.eq(Tr.held, true, "held: the row under the item button would slide")
    T.eq(Tr.contentHeight, h, "the height on screen is the old one")
    stub.LeaveCombat(); stub.RunTimers()
    T.eq(Tr.held, false)
    T.truthy(Tr.contentHeight < h, "after the fight it plays")
end)

-- Scrolled to the bottom of a long list: a shorter list pulls the scroll
-- back, moving every row (the item quest's too).
T.test("quests items: in combat a shorter list that pulls the scroll back waits", function()
    local Tr, ns = tracker({ quests = { QW.quest(1, "A", { item = ITEM }), QW.quest(2, "Westfall Stew", { objs = STEW.objs }) } })
    DaylightUI:Set("Quests", "sort", "zone")
    stub.RunTimers()
    DaylightUI:Set("Quests", "maxHeight", math.floor(Tr.contentHeight - 30))
    stub.RunTimers()
    ns.Scroll.To(1000)
    T.truthy(ns.Scroll.offset > 0, "scrolled down")
    stub.EnterCombat()
    QW.state.quests[2].complete = true
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.eq(Tr.held, true, "held: the scroll would move")
    stub.LeaveCombat(); stub.RunTimers()
    T.eq(Tr.held, false)
end)

T.test("quests items: an item used up in combat goes see-through, then away after", function()
    local Tr, ns = tracker({ quests = { QW.quest(1, "A", { item = ITEM }) } })
    stub.secure = true
    stub.EnterCombat()
    QW.state.quests[1].item = nil
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.eq(ns.Items.buttons[1]:GetAlpha(), 0)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    stub.LeaveCombat(); stub.RunTimers()
    T.eq(ns.Items.buttons[1]:IsShown(), false)
end)

T.test("quests items: a secret cooldown is never handed to SetCooldown", function()
    local Tr, ns = tracker({ quests = { QW.quest(1, "A", { item = ITEM }) } })
    local btn = ns.Items.buttons[1]
    local handed = 0
    btn.cooldown.SetCooldown = function(_, a, b)
        if issecretvalue(a) or issecretvalue(b) then handed = handed + 1 end
    end
    local old = _G.GetQuestLogSpecialItemCooldown
    _G.GetQuestLogSpecialItemCooldown = function() return stub.Secret(100), stub.Secret(30), 1 end
    ns.Items.Refresh()
    _G.GetQuestLogSpecialItemCooldown = old
    T.eq(handed, 0, "the client refuses secrets there from addon code")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests items: out of range tints the icon", function()
    local Tr, ns = tracker({ quests = { QW.quest(1, "A", { item = ITEM, itemRange = 0 }) } })
    ns.Items.Refresh()
    T.rgb(ns.Items.buttons[1].icon.__vertex, ns.Items.OUT_OF_RANGE)
end)

-- Fade's check, then two seconds of frames.
local function faded()
    local F = DaylightUI.Fade
    F.Step()
    for _ = 1, 120 do stub.RunOnUpdate(F.driver, 1 / 60) end
    return DaylightUIQuestTracker:GetAlpha()
end

local function fadeInCombat()
    DaylightUI:Set("Quests", "fade.mode", "combat")
    DaylightUI:Set("Quests", "fade.alpha", 0)
    DaylightUI:Set("Quests", "fade.delay", 0)
end

-- Seen in game: the salve for the sickly gazelles puts the player in combat with
-- the gazelle for about 30 s, and an "In combat" fade hid the whole tracker until
-- it ended.
local GAZELLE = "Sickly Gazelle"
local SALVE_SPELL = 4321

-- The item's spell, cast on target (UNIT_SPELLCAST_SENT names it).
local function useItem(target)
    stub.FireEvent("UNIT_SPELLCAST_SENT", "player", target, "Cast-1", SALVE_SPELL)
end

-- A unit in a fight with the player (in combat, the player on its threat list).
local function foe(name) return { name = name, combat = true, threat = 0 } end

local function itemWorld(units)
    local Tr, ns = tracker({ quests = { QW.quest(1, "A", { item = ITEM }) } })
    local spell = C_Item.GetItemSpell
    C_Item.GetItemSpell = function(id) if id == 5862 then return "Salve", SALVE_SPELL end end
    stub.SetUnits(units)
    fadeInCombat()
    return Tr, ns, function() C_Item.GetItemSpell = spell end
end

T.test("quests items: fighting what the item was used on keeps the tracker shown", function()
    local Tr, ns, done = itemWorld({ target = foe(GAZELLE) })
    T.eq(faded(), 1, "out of combat: shown")
    useItem(GAZELLE)
    stub.EnterCombat()
    T.eq(faded(), 1, "the gazelle's fight: still shown")
    stub.LeaveCombat()
    T.eq(faded(), 1, "after it")
    stub.EnterCombat()
    T.eq(faded(), 0, "the next fight, without a use: fades as usual")
    stub.LeaveCombat()
    done()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests items: something else joining the fight fades the tracker", function()
    local Tr, ns, done = itemWorld({ target = foe(GAZELLE) })
    useItem(GAZELLE)
    stub.EnterCombat()
    T.eq(faded(), 1)
    stub.units.nameplate1 = foe("Kolkar Bloodcharger")
    T.eq(faded(), 0, "a Kolkar attacks: a real fight")
    stub.LeaveCombat()
    done()
end)

T.test("quests items: a fight with something other than what the item was used on fades it", function()
    local Tr, ns, done = itemWorld({ target = foe("Kolkar Bloodcharger") })
    useItem(GAZELLE)
    stub.EnterCombat()
    T.eq(faded(), 0)
    stub.LeaveCombat()
    done()
end)

T.test("quests items: a use with no fight after it is forgotten, so a later fight with the same name fades", function()
    local Tr, ns, done = itemWorld({ target = foe(GAZELLE) })
    useItem(GAZELLE)
    stub.Advance(ns.Items.FORGET + 1); stub.RunTimers()   -- no fight followed
    stub.EnterCombat()
    T.eq(faded(), 0, "a later gazelle fight fades as usual")
    stub.LeaveCombat()
    done()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests items: a fight that starts a moment after the use still keeps the tracker shown", function()
    local Tr, ns, done = itemWorld({ target = foe(GAZELLE) })
    useItem(GAZELLE)
    stub.EnterCombat()   -- the salve's fight starts before the forget timer is due
    stub.RunTimers()     -- the stub runs every pending timer here: it fires mid-fight
    T.eq(faded(), 1, "still shown: the timer leaves a fight alone")
    stub.LeaveCombat()
    done()
end)

T.test("quests items: another spell's cast doesn't count as the item's use", function()
    local Tr, ns, done = itemWorld({ target = foe(GAZELLE) })
    stub.FireEvent("UNIT_SPELLCAST_SENT", "player", GAZELLE, "Cast-2", 133)
    stub.EnterCombat()
    T.eq(faded(), 0)
    stub.LeaveCombat()
    done()
end)

local function click(Tr, key, button)
    local f = Tr.frames[key]
    f:GetScript("OnClick")(f, button or "LeftButton")
end

-- Not pinged: a ping asked from addon code leaves the game's ping pin tainted, and
-- later map refreshes in a fight were blocked (SetPassThroughButtons).
T.test("quests clicks: a click opens the map to the quest, never pinging its pin", function()
    local Tr = tracker({ quests = { STEW } })
    click(Tr, "quest:1")
    T.deq(QW.Calls("map"), { 52 }); T.deq(QW.Calls("ping"), {})
end)

T.test("quests clicks: not in combat; the game's error line says so", function()
    local Tr, ns = tracker({ quests = { STEW } })
    stub.EnterCombat()
    click(Tr, "quest:1")
    T.eq(#QW.Calls("map"), 0)
    T.deq(QW.Calls("error"), { ns.Clicks.MAP_IN_COMBAT })
end)

T.test("quests clicks: shift-click stops tracking; it slides out", function()
    local Tr, ns = tracker({ quests = { STEW, QW.quest(2, "B") } })
    QW.state.shift = true
    click(Tr, "quest:1")
    T.deq(QW.Calls("untrack"), { 1 })
    stub.FireEvent("QUEST_WATCH_LIST_CHANGED", 1, false); stub.RunTimers()
    T.isnil(Tr.frames["quest:1"])
end)

T.test("quests clicks: an auto-complete quest completes on click", function()
    local Tr = tracker({ quests = { QW.quest(1, "A", { complete = true, auto = true }) } })
    click(Tr, "quest:1")
    T.deq(QW.Calls("complete"), { 1 })
end)

T.test("quests clicks: a click on the icon makes the quest the priority; again clears it", function()
    local Tr = tracker({ quests = { STEW, QW.quest(2, "B") } })
    local f = Tr.frames["quest:1"]
    f.IsMouseOver = function() return true end
    click(Tr, "quest:1")
    T.deq(QW.Calls("focus"), { 1 })
    T.eq(#QW.Calls("map"), 0, "the icon doesn't open the map")
    click(Tr, "quest:1")
    T.deq(QW.Calls("focus"), { 1, 0 })
end)

T.test("quests clicks: the mouse moving onto the icon lights it; off it the title lifts", function()
    local Tr, ns = tracker({ quests = { STEW } })
    DaylightUI:Set("general", "motion", false)
    local f = Tr.frames["quest:1"]
    local onIcon = true
    f.IsMouseOver = function() return onIcon end
    f:GetScript("OnEnter")(f)
    T.truthy(ns.Rows.Glow():IsShown())
    T.isnil(f.lift)
    onIcon = false
    stub.RunOnUpdate(f, 0.02)
    T.falsy(ns.Rows.Glow():IsShown())
    T.eq(f.lift, 1)
    f:GetScript("OnLeave")(f)
    T.isnil(f.lift); T.isnil(f:GetScript("OnUpdate"))
end)

T.test("quests tracker: the icon glow hangs off the tracker, outside the list that clips", function()
    local Tr, ns = tracker({ quests = { STEW } })
    DaylightUI:Set("general", "motion", false)
    ns.Rows.Hover(Tr.frames["quest:1"], "icon")
    local host = ns.Rows.Glow():GetParent()
    T.eq(host:GetParent(), DaylightUIQuestTracker)
    T.falsy(Tr.frames["quest:1"].glow, "no glow of its own, nothing always on")
end)

T.test("quests clicks: a click away from the icon still opens the map", function()
    local Tr = tracker({ quests = { STEW } })
    Tr.frames["quest:1"].IsMouseOver = function() return false end
    click(Tr, "quest:1")
    T.eq(#QW.Calls("focus"), 0)
    T.deq(QW.Calls("map"), { 52 })
end)

T.test("quests tracker: the priority quest's icon is painted in our gradient", function()
    local Tr, ns = tracker({ quests = { STEW, QW.quest(2, "B") }, focus = 1 })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    local ring1, ring2 = Tr.frames["quest:1"].ring, Tr.frames["quest:2"].ring
    T.truthy(ring1.__gradient or ring1.__vertex[1] ~= ns.Look.RING[1], "the priority quest stands out")
    T.isnil(ring2.__gradient)
    QW.state.focus = 2
    stub.FireEvent("SUPER_TRACKING_CHANGED"); stub.RunTimers()
    T.truthy(ring2.__gradient or ring2.__vertex[1] ~= ns.Look.RING[1], "the new priority follows")
    T.rgb(ring1.__vertex, ns.Look.RING)
end)

T.test("quests tracker: with the switch on, the priority quest's title takes the priority color", function()
    local Tr, ns, settle = tracker({ quests = { STEW, QW.quest(2, "B") }, focus = 1 })
    local function title(id) return Tr.frames["quest:" .. id].lines.title.label.__textColor end
    local level = { title(1)[1], title(1)[2], title(1)[3] }
    DaylightUI:Set("Quests", "colors.focusMode", "custom")
    DaylightUI:Set("Quests", "colors.focus", { 0.2, 0.4, 0.6 })
    settle()
    T.rgb(title(1), level, "off by default: its level color")
    DaylightUI:Set("Quests", "colors.focusTitle", true)
    settle()
    T.rgb(title(1), { 0.2, 0.4, 0.6 }, "the priority color")
    QW.state.focus = 2
    stub.FireEvent("SUPER_TRACKING_CHANGED"); settle()
    stub.RunOnUpdate(DaylightUI.Motion.Driver(), 1)   -- the title eases to its new color
    T.rgb(title(2), { 0.2, 0.4, 0.6 }, "follows the new priority")
    T.rgb(title(1), level, "the old one back to its level color")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests clicks: the menu, with Share only in a group", function()
    local Tr, ns = tracker({ quests = { STEW } })
    local q = Tr.shown[3].quest
    T.deq(ns.Clicks.MenuKeys(q), { "priority", "fold", "map", "details", "wowhead", "untrack", "abandon" })
    stub.SetGroup(true)
    T.deq(ns.Clicks.MenuKeys(q), { "priority", "fold", "map", "details", "share", "wowhead", "untrack", "abandon" })
    stub.EnterCombat()
    T.deq(ns.Clicks.MenuKeys(q), { "priority", "fold", "map", "details", "wowhead", "untrack", "abandon" }, "no Share in a fight")
    ns.Clicks.Do("share", q)
    T.deq(QW.Calls("shareBlocked"), {}, "a menu left open: never tried in a fight, the game blocks it")
    stub.LeaveCombat()
    ns.Clicks.Do("share", q); ns.Clicks.Do("abandon", q)
    T.deq(QW.Calls("share"), { q.logIndex })
    -- A yes/no box of its own, no map or journal needed; only the yes drops it.
    T.deq(QW.Calls("abandon"), {}, "nothing dropped yet")
    T.eq(stub.Asked(), "abandonQuest")
    T.truthy(stub.AskText():find(q.title, 1, true), "it names the quest")
    T.deq(QW.Calls("map"), {}, "no map opened")
    stub.Answer(true)
    T.deq(QW.Calls("abandon"), { q.id })
    T.eq(#QW.Calls("error"), 1, "only the refused Share in the fight said no")
end)

T.test("quests clicks: Abandon's box works in a fight, names what it destroys, and a quest gone meanwhile is left", function()
    local Tr, ns = tracker({ quests = { STEW } })
    local q = Tr.shown[3].quest
    local itemsWas, nameWas = C_QuestLog.GetAbandonQuestItems, C_Item.GetItemNameByID
    C_QuestLog.GetAbandonQuestItems = function() return { 101 } end
    C_Item.GetItemNameByID = function() return "Okra" end
    local combat = _G.InCombatLockdown
    _G.InCombatLockdown = function() return true end
    ns.Clicks.Do("abandon", q)
    T.truthy(stub.AskText():find("Okra", 1, true), "the item is named")
    T.deq(QW.Calls("error"), {}, "no refusal in a fight")
    _G.InCombatLockdown = combat
    local can = C_QuestLog.CanAbandonQuest
    C_QuestLog.CanAbandonQuest = function() return false end
    T.deq(ns.Clicks.MenuKeys(q), { "priority", "fold", "map", "details", "wowhead", "untrack" }, "no row when the game says no")
    stub.Answer(true)
    T.deq(QW.Calls("abandon"), {}, "gone meanwhile: nothing happens")
    C_QuestLog.CanAbandonQuest = can
    C_QuestLog.GetAbandonQuestItems, C_Item.GetItemNameByID = itemsWas, nameWas
end)

-- The card's heights come from the tracker's ruler (Tracker.Measure, the
-- Quests font): its texts wear the same font, or a font of its own makes
-- lines overlap.
T.test("quests details: the card's text wears the tracker's font, the one it's measured in", function()
    local Tr, ns = tracker({ quests = { QW.quest(1, "Westfall Stew", { text = "Salma needs stew." }) } })
    DaylightUI:Set("Quests", "media.font", "bangers")
    stub.RunTimers()
    ns.Clicks.Do("details", Tr.shown[3].quest)
    stub.RunTimers()
    local Style = DaylightUI.Style
    for _, fs in ipairs(ns.Details.card.texts) do
        if fs:IsShown() then T.eq(fs:GetFont(), Style.FONTS.bangers.file, fs:GetText()) end
    end
end)

-- The game's chat link insert (ChatFrameUtil.InsertLink) returns true when a
-- chat box is open. Calling ChatFrame_OpenChat from addon code would taint
-- the edit box and break whisper replies in instances.
local function linkWorld(open)
    local inserted = {}
    _G.GetQuestLink = function(id) return "|Hquest:" .. id .. "|h[Q" .. id .. "]|h" end
    _G.ChatFrameUtil = { InsertLink = function(text)
        if not text then return false end
        if open then inserted[#inserted + 1] = text; return true end
        return false
    end }
    _G.ChatFrame_OpenChat = function(text) inserted.opened = text end
    return inserted
end

T.test("quests clicks: Link in chat puts the link in the open chat box, else says to open one", function()
    local Tr, ns = tracker({ quests = { STEW } })
    local q = Tr.shown[3].quest
    local got = linkWorld(true)
    ns.Clicks.Do("link", q)
    T.deq(got, { "|Hquest:1|h[Q1]|h" }, "from a menu row: no Shift needed")
    got = linkWorld(false)
    ns.Clicks.Do("link", q)
    T.isnil(got.opened, "never opens the chat box from our code")
    T.deq(QW.Calls("error"), { ns.Clicks.LINK_NO_CHAT })
    -- Chat open, a Shift-click on the row links it (the game's CHATLINK).
    got = linkWorld(true)
    _G.IsModifiedClick = function(k) return k == "CHATLINK" end
    click(Tr, "quest:1")
    T.deq(got, { "|Hquest:1|h[Q1]|h" })
    T.deq(QW.Calls("untrack"), {}, "linked, not untracked")
    _G.IsModifiedClick = function() return false end
    _G.ChatFrameUtil, _G.GetQuestLink, _G.ChatFrame_OpenChat = nil, nil, nil
end)

-- A controller player's report: chat opened, then over to the quest log to link a
-- quest, and Enter (or Escape) got "the game blocked
-- SetPreferredGamepadInteractTarget() (DaylightUI_Quests)". Moving to the log
-- had cleared the box's focus; the game's InsertLink gave it back from inside
-- Daylight UI's click, so the chat's controller focus was taken under its taint.
T.test("quests clicks: a link into a chat box the controller left never takes the box's focus", function()
    local Tr, ns = tracker({ quests = { STEW } })
    local q = Tr.shown[3].quest
    _G.GetQuestLink = function(id) return "|Hquest:" .. id .. "|h[Q" .. id .. "]|h" end
    _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    local chat = stub.GameChat()
    chat.Open()
    chat.box:SetText("Just completed ")
    chat.Away()
    ns.Clicks.Do("link", q)
    T.eq(chat.box:GetText(), "Just completed |Hquest:1|h[Q1]|h", "the link went in after the text")
    chat.Open()      -- the player back in the box (the D-pad, a click or Enter)
    chat.Enter()
    T.deq(chat.blocked, {}, "nothing refused after sending")
    -- Shift-click on a row, then Escape.
    chat.Open(); chat.Away()
    _G.IsModifiedClick = function(k) return k == "CHATLINK" end
    click(Tr, "quest:1")
    _G.IsModifiedClick = function() return false end
    T.eq(chat.box:GetText(), "|Hquest:1|h[Q1]|h")
    chat.Open()
    chat.Enter()
    T.deq(chat.blocked, {}, "nothing refused after a Shift-click either")
    -- Still in the box (a mouse player): linked the same way.
    chat.Open()
    ns.Clicks.Do("link", q)
    T.eq(chat.box:GetText(), "|Hquest:1|h[Q1]|h")
    T.truthy(chat.box:HasFocus(), "the box keeps the keyboard")
    chat.Enter()
    T.deq(chat.blocked, {})
    chat.done()
    _G.InputUtil, _G.GetQuestLink = nil, nil
end)

-- Ticket #1362, in a dungeon: a quest Shift-clicked into party chat, then Enter, and
-- the game refused the whole line ("the game blocked UNKNOWN() (DaylightUI_Quests)");
-- typed again it went out. In a chat lockdown the game won't send a line whose text
-- an addon wrote into its box. So the link stays out and Daylight UI says why, and
-- the Shift-click doesn't fall through to stop tracking the quest.
T.test("quests clicks: in a chat lockdown a quest link never goes into the game's chat box", function()
    local Tr, ns = tracker({ quests = { STEW } })
    local q = Tr.shown[3].quest
    _G.GetQuestLink = function(id) return "|Hquest:" .. id .. "|h[Q" .. id .. "]|h" end
    local wasInfo = _G.C_ChatInfo
    _G.C_ChatInfo = setmetatable({}, { __index = wasInfo or {} })
    local locked = true
    C_ChatInfo.InChatMessagingLockdown = function() return locked end
    local chat = stub.GameChat()
    chat.Open()
    chat.Type("test ")
    _G.IsModifiedClick = function(k) return k == "CHATLINK" end
    click(Tr, "quest:1")
    _G.IsModifiedClick = function() return false end
    T.eq(chat.box:GetText(), "test ", "nothing written into the game's box")
    T.deq(QW.Calls("untrack"), {}, "a link click, not a stop-tracking click")
    T.eq(#QW.Calls("error"), 1, "says why there's no link")
    ns.Clicks.Do("link", q)
    T.eq(chat.box:GetText(), "test ", "the menu's Link in chat holds it back too")
    T.eq(#QW.Calls("error"), 2, "one line, not also 'open a chat box'")
    chat.Enter()
    T.deq(chat.blocked, {}, "the player's line went out")
    T.deq(chat.sent, { "test " })
    -- Out of the lockdown it links as before.
    locked = false
    chat.Open()
    _G.IsModifiedClick = function(k) return k == "CHATLINK" end
    click(Tr, "quest:1")
    _G.IsModifiedClick = function() return false end
    T.eq(chat.box:GetText(), "|Hquest:1|h[Q1]|h")
    chat.done()
    _G.C_ChatInfo = wasInfo
    _G.GetQuestLink = nil
end)

-- In a chat lockdown (a dungeon, a battleground, a boss fight) the game's own quest
-- log still links: only a line an addon wrote in is refused. So while the link keys
-- are held over a quest, the click has to land on the game's own link.
T.test("quests clicks: in a chat lockdown the game's own click links the quest you point at", function()
    local Tr, ns = tracker({ quests = { STEW, QW.quest(2, "B") } })
    _G.GetQuestLink = function(id) return "|Hquest:" .. id .. "|h[Q" .. id .. "]|h" end
    local was = { C_ChatInfo, GetModifiedClick, GetMouseFoci, SetItemRef, IsShiftKeyDown }
    _G.C_ChatInfo = setmetatable({}, { __index = was[1] or {} })
    local locked = true
    C_ChatInfo.InChatMessagingLockdown = function() return locked end
    _G.GetModifiedClick = function(k) return k == "CHATLINK" and "SHIFT-BUTTON1" or "NONE" end
    local at
    _G.GetMouseFoci = function() return { at } end
    for _, key in ipairs({ "quest:1", "quest:2" }) do
        local f = Tr.frames[key]
        f.IsMouseOver = function() return at == f end
    end
    local chat = stub.GameChat()
    _G.ACTIVE_CHAT_EDIT_BOX = nil
    -- The game's SetItemRef with the link keys held; who wrote the text in is kept.
    local wrote = {}
    _G.SetItemRef = function(_, text)
        wrote[#wrote + 1] = (stub.gameClick or 0) > 0 and "game" or "addon"
        ChatFrameUtil.InsertLink(text)
    end
    _G.IsShiftKeyDown = function() return stub.shift == true end
    local function shift(down)
        stub.shift = down
        stub.FireEvent("MODIFIER_STATE_CHANGED", "LSHIFT", down and 1 or 0)
    end
    local function step() if ns.Rows.linker:GetScript("OnUpdate") then stub.RunOnUpdate(ns.Rows.linker, 0.02) end end
    local function over() local o = ns.Rows.linkOver; return o and o:IsShown() and o or nil end
    local function press()
        local text = over().text:GetText()
        over():GetScript("OnHyperlinkClick")(over(), text:match("|H(.-)|h"), text, "LeftButton")
    end
    stub.EnterCombat()
    at = Tr.frames["quest:1"]
    shift(true); step()
    T.isnil(over(), "no chat box open: Shift-click keeps its own action")
    shift(false)
    chat.Open()
    shift(true)
    T.truthy(over(), "there the moment Shift goes down")
    press()
    T.eq(chat.box:GetText(), "|Hquest:1|h[Q1]|h")
    -- Shift still held, on to the next quest.
    at = Tr.frames["quest:2"]; step()
    press()
    T.eq(chat.box:GetText(), "|Hquest:1|h[Q1]|h|Hquest:2|h[Q2]|h")
    T.deq(wrote, { "game", "game" }, "never written by an addon")
    -- The quest log's rows and the tracker's item buttons too, nothing else.
    local row = CreateFrame("Button", nil, UIParent)
    row.quest = { id = 7 }
    at = row; step()
    T.eq(over().text:GetText(), "|Hquest:7|h[Q7]|h")
    local item = CreateFrame("Button", "DaylightUIQuestItem7", UIParent)
    item.questID, item.link = 7, "|Hitem:5862|h[Salve]|h"
    at = item; step()
    T.eq(over().text:GetText(), "|Hitem:5862|h[Salve]|h")
    at = CreateFrame("Button", "SomeoneElses", UIParent)
    at.questID, at.link = 7, "|Hitem:5862|h[Salve]|h"; step()
    T.isnil(over(), "another addon's button is left alone")
    at = nil; step()
    T.isnil(over(), "off the quests: gone")
    at = Tr.frames["quest:1"]; step()
    shift(false)
    T.isnil(over(), "Shift up: plain clicks are the row's again")
    T.isnil(ns.Rows.linker:GetScript("OnUpdate"), "nothing runs with Shift up")
    locked = false
    shift(true)
    T.isnil(over(), "no lockdown: the row links by itself")
    shift(false)
    stub.LeaveCombat()
    chat.done()
    _G.C_ChatInfo, _G.GetModifiedClick, _G.GetMouseFoci, _G.SetItemRef, _G.IsShiftKeyDown = unpack(was, 1, 5)
    _G.GetQuestLink = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests clicks: Quest details opens our own card, never the game's popup", function()
    local Tr, ns = tracker({ quests = { QW.quest(1, "Westfall Stew", { text = "Salma needs stew.", xp = 450, choices = 2,
        objs = { { text = "Okra: 2/3", have = 2, need = 3 } },
        rewards = { { name = "Stew Pot", icon = 1234, count = 2 } } }) } })
    local q = Tr.shown[3].quest
    ns.Clicks.Do("details", q)
    T.deq(QW.Calls("popup"), {}, "the game's quest popup taints the quest map")
    local D = ns.Details
    T.truthy(D.card:IsShown())
    local texts = {}
    for _, fs in ipairs(D.card.texts) do if fs:IsShown() then texts[#texts + 1] = fs:GetText() end end
    local all = table.concat(texts, "\n")
    T.truthy(all:find("Westfall Stew", 1, true), "the title")
    T.truthy(all:find("Salma needs stew.", 1, true), "the quest's own text")
    T.truthy(all:find("Okra 2/3", 1, true), "the objectives")
    T.truthy(all:find("450 XP", 1, true), "experience")
    T.truthy(all:find("Stew Pot x2", 1, true), "items it gives")
    T.truthy(all:find("choice of 2", 1, true), "a choice counted")
    T.truthy(D.card:GetHeight() > 60, "as tall as what it holds")
    local _, rel = D.card:GetPoint(1)
    T.eq(rel, Tr.view, "beside the list")
    -- Again on the same quest: closes. Works in combat too (our own frame).
    stub.EnterCombat()
    ns.Clicks.Do("details", q)
    T.falsy(DaylightUI.Motion.Shown(D.card), "closed")
    ns.Clicks.Do("details", q)
    T.truthy(DaylightUI.Motion.Shown(D.card), "opens in combat")
    stub.LeaveCombat()
    -- The quest leaves the log: its card goes.
    stub.FireEvent("QUEST_REMOVED", 1)
    T.falsy(DaylightUI.Motion.Shown(D.card))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests clicks: on a controller the details card's X makes it your priority and Y opens its options, as the game's quest log popup", function()
    local Tr, ns = tracker({ quests = { QW.quest(1, "Westfall Stew") } })
    local q = Tr.shown[3].quest
    ns.Clicks.Do("details", q)
    local card = ns.Details.card
    local function entry(key) for _, e in ipairs(card.padKeys) do if e.key == key then return e end end end
    local focused, was = nil, _G.C_SuperTrack
    _G.C_SuperTrack = { GetSuperTrackedQuestID = function() return 0 end,
                        SetSuperTrackedQuestID = function(id) focused = id end }
    entry("X").run()
    T.eq(focused, 1, "your priority")
    entry("Y").run()
    T.eq(DaylightUI.Widgets.menuOwner, card, "its options, under the card")
    DaylightUI.Widgets.CloseMenu()
    T.eq(card.padSelect(), false, "A does nothing on it")
    _G.C_SuperTrack = was
end)

T.test("quests clicks: right-click opens our drop-down", function()
    local Tr = tracker({ quests = { STEW } })
    click(Tr, "quest:1", "RightButton")
    T.eq(DaylightUI.Widgets.menuOwner, Tr.frames["quest:1"])
end)

T.test("quests clicks: a header click folds its section", function()
    local Tr, ns, settle = tracker({ quests = { STEW } })
    click(Tr, "section:quests")
    settle()
    T.isnil(Tr.frames["quest:1"])
end)

T.test("quests clicks: a zone name click folds its quests, again opens them", function()
    local Tr, ns, settle = tracker({ quests = { STEW } })
    click(Tr, "zone:Westfall")
    settle()
    T.isnil(Tr.frames["quest:1"])
    T.eq(DaylightUI.DB.Character().questFolds["zone:Westfall"], true)
    T.eq(Tr.frames["zone:Westfall"].chevron:IsShown(), true, "a folded zone shows its arrow")
    click(Tr, "zone:Westfall")
    settle()
    T.truthy(Tr.frames["quest:1"])
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests tracker: an open zone's arrow starts hidden, no blink at login", function()
    local Tr = tracker({ quests = { STEW } })
    local c = Tr.frames["zone:Westfall"].chevron
    T.eq(c:IsShown(), false, "hidden at once, not fading out from 1")
    T.eq(c:GetAlpha(), 0)
end)

T.test("quests tracker: a reused header shows its count, whatever its last use left", function()
    local Tr, ns = tracker({ quests = { STEW } })
    local h = Tr.frames["section:quests"]
    h.countGoal = 0
    h.count:SetAlpha(0)
    ns.Rows.Free(h)
    local again = ns.Rows.Get("header", UIParent)
    T.eq(again, h, "the same frame from the pool")
    T.isnil(again.countGoal)
    T.eq(again.count:GetAlpha(), 1, "its count shows")
end)

T.test("quests clicks: the tooltip lists objectives and the hint", function()
    local Tr, ns = tracker({ quests = { STEW } })
    local f = Tr.frames["quest:1"]
    f:GetScript("OnEnter")(f)
    local text = table.concat(GameTooltip.lines, "\n")
    T.truthy(text:find("Westfall Stew", 1, true))
    local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    T.truthy(GameTooltip.lines[2]:find("|cff", 1, true), "the level in its difficulty color")
    T.falsy(GameTooltip.lines[2]:find("·", 1, true), "the zone is not on the level's line")
    T.truthy(plain:find("3/6 Goretusk Snout", 1, true), "the count follows the text on one line, so a long objective wraps instead of being cut")
    for _, h in ipairs(ns.Clicks.HINTS) do
        local found
        for _, l in ipairs(GameTooltip.lines) do if l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") == h then found = true end end
        T.truthy(found, "each click hint on its own line: " .. h)
    end
end)

-- Moving from one quest straight down to the next: the leave lifted every dim
-- and the enter skipped the quests already dim, so they all lit up again.
T.test("quests clicks: moving from one quest to the next dims every other quest", function()
    local Tr, ns = tracker({ quests = { STEW, QW.quest(2, "A Fishy Peril"), QW.quest(3, "Red Leather Bandanas") } })
    local a, b, c = Tr.frames["quest:1"], Tr.frames["quest:2"], Tr.frames["quest:3"]
    local function settle() for _ = 1, 30 do stub.RunOnUpdate(DaylightUI.Motion.Driver(), 1 / 60) end end
    a:GetScript("OnEnter")(a)
    settle()
    T.eq(b.dim, Tr.DIM)
    a:GetScript("OnLeave")(a)
    b:GetScript("OnEnter")(b)
    settle()
    T.eq(b.dim, 1, "the quest under the mouse is lit")
    T.eq(a.dim, Tr.DIM, "the one left is dim")
    T.eq(c.dim, Tr.DIM, "the one that was already dim stays dim")
    b:GetScript("OnLeave")(b)
    settle()
    T.eq(c.dim, 1, "off the list: all lit")
end)

T.test("quests clicks: a hovered quest wears the list row wash, eased in and out", function()
    local Tr = tracker({ quests = { STEW, QW.quest(2, "A Fishy Peril") } })
    local a, b = Tr.frames["quest:1"], Tr.frames["quest:2"]
    local function settle() for _ = 1, 30 do stub.RunOnUpdate(DaylightUI.Motion.Driver(), 1 / 60) end end
    T.falsy(a.hi:IsShown(), "nothing at rest")
    a:GetScript("OnEnter")(a)
    settle()
    T.truthy(a.hi:IsShown(), "the hovered quest's wash")
    T.near(a.hi:GetAlpha(), DaylightUI.Win.Parts.HI[4], 0.001, "the shared row wash's strength")
    T.falsy(b.hi:IsShown(), "only that one")
    a:GetScript("OnLeave")(a)
    settle()
    T.falsy(a.hi:IsShown(), "gone with the mouse")
end)

T.test("quests clicks: the hover wash is flush at the sides and ends above the next title, with the same air under any last line", function()
    -- Text measured as the client does (7 px a letter, wrapped to the width it is given), so a
    -- wrapped description really is taller than a counted objective.
    stub.measure = function(fs, unbounded)
        local text = (fs.__text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        local w, set = #text * 7, fs:GetWidth() or 0
        if unbounded then return w, 14 end
        local lines = set > 0 and math.max(1, math.ceil(w / set)) or 1
        return (set > 0 and math.min(w, set) or w), lines * 14
    end
    local WRAPPED = QW.quest(2, "Bandanas", { objs = { { text = string.rep("Bring the bandanas to the foreman ", 6) } } })
    local THIRD = QW.quest(3, "Third", { objs = { { text = "1/1 Thing", have = 1, need = 1 } } })
    local Tr = tracker({ quests = { STEW, WRAPPED, THIRD } })
    -- Where a row's parts are, counted down from the top of the list.
    local function topOf(f) local _, _, _, _, y = f:GetPoint(1); return -y end
    local function washTop(f) local _, _, _, _, y = f.hi:GetPoint(1); return topOf(f) - y end
    local function washBottom(f)
        local _, _, p, _, y = f.hi:GetPoint(2)
        return topOf(f) + (p == "TOPRIGHT" and -y or f:GetHeight() - y)
    end
    local function textEnd(f)
        local label = f.lines[f.block.lines[#f.block.lines].key].label
        local _, _, _, _, y = label:GetPoint(1)
        return topOf(f) - y + label:GetStringHeight()
    end
    local function check(note)
        local rows = { Tr.frames["quest:1"], Tr.frames["quest:2"], Tr.frames["quest:3"] }
        for i, f in ipairs(rows) do
            local _, rel1, _, x1 = f.hi:GetPoint(1)
            local _, rel2, _, x2 = f.hi:GetPoint(2)
            T.eq(rel1, f, note); T.eq(rel2, f, note)
            T.eq(x1, 0, note .. ": flush at the left"); T.eq(x2, 0, note .. ": and at the right")
            T.eq(f.hi:GetParent(), f, note .. ": on its own row, so it fades and clips with it")
            T.truthy(washBottom(f) > textEnd(f), note .. ": the wash reaches past the last line")
            if rows[i + 1] then
                T.truthy(washBottom(f) < topOf(rows[i + 1]), note .. ": and ends above the next quest's title")
            end
        end
        local air1 = washBottom(rows[1]) - textEnd(rows[1])
        T.eq(washBottom(rows[2]) - textEnd(rows[2]), air1, note .. ": a wrapped description gets the same air as a counted objective")
        T.eq(washBottom(rows[3]) - textEnd(rows[3]), air1, note .. ": and so does the last quest")
        return washTop(rows[2]), topOf(rows[2])
    end
    local topNormal, rowNormal = check("normal")
    DaylightUI:Set("Quests", "compact", true); stub.RunTimers()
    local topCompact, rowCompact = check("compact")
    T.truthy(rowCompact - topCompact < rowNormal - topNormal, "a compact list leaves less room above the title")
    stub.measure = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests clicks: rowTips off, a quest under the mouse shows no tooltip but still lights", function()
    local Tr = tracker({ quests = { STEW } })
    local f = Tr.frames["quest:1"]
    DaylightUI:Set("Quests", "rowTips", false)
    GameTooltip:Hide()
    f:GetScript("OnEnter")(f)
    T.eq(GameTooltip:IsShown(), false, "no tooltip")
    T.truthy(f:GetScript("OnUpdate"), "the row still follows the mouse")
    f:GetScript("OnLeave")(f)
    DaylightUI:Set("Quests", "rowTips", true)
    f:GetScript("OnEnter")(f)
    T.eq(GameTooltip:IsShown(), true, "on again: the tooltip")
    f:GetScript("OnLeave")(f)
end)

T.test("quests clicks: rowTipKind details puts the quest's story and every reward in the hover tooltip", function()
    local q = QW.quest(1, "Westfall Stew", { text = "Salma needs meat for her stew.", xp = 450, objs = {
        { text = "4/5 Stringy Vulture Meat", have = 4, need = 5 },
    } })
    local Tr = tracker({ quests = { q } })
    local f = Tr.frames["quest:1"]
    local function shown()
        f:GetScript("OnEnter")(f)
        local all = table.concat(GameTooltip.lines, "\n")
        f:GetScript("OnLeave")(f)
        return all
    end
    local short = shown()
    T.eq(DaylightUI:Get("Quests", "rowTipKind"), "short", "the short tooltip by default")
    T.falsy(short:find("Salma", 1, true), "short: no story")
    T.truthy(short:find("Stringy Vulture Meat", 1, true), "short: the objectives")
    DaylightUI:Set("Quests", "rowTipKind", "details")
    local full = shown()
    T.truthy(full:find("Salma needs meat", 1, true), "details: the story")
    T.truthy(full:find("Stringy Vulture Meat", 1, true), "details: the objectives too")
    T.truthy(full:find("450 XP", 1, true), "details: the experience reward")
    T.truthy(full:find("Right-click", 1, true), "details: the click hints stay")
    DaylightUI:Set("Quests", "rowTipKind", "short")
    local O = DaylightUI.Options
    T.eq(O.CountMatches(O.GetPage("Quests.tracker"), "quest tooltip detail"), 1, "options search finds the setting")
end)

T.test("quests clicks: the tooltip spaces its heading from the objectives and puts the reward under its heading", function()
    local Tr = tracker({ quests = { STEW } })
    local f = Tr.frames["quest:1"]
    f:GetScript("OnEnter")(f)
    local lines = GameTooltip.lines
    local function at(pat) for i, l in ipairs(lines) do if l:find(pat, 1, true) then return i end end end
    T.eq(lines[at("Stringy") - 1], " ", "a gap between the heading and the first objective")
    local head = at("Rewards")
    T.truthy(head and not lines[head]:find(" | ", 1, true), "the heading alone on its line")
    T.truthy(lines[head + 1], "the reward under it")
end)

-- The Rich card wraps a row's long left side itself, so there an objective keeps its
-- two sides and the count its progress color; written count first, the card read the
-- tracker's tooltip as a game quest (accent counts, bars, the level line as a heading).
T.test("quests clicks: with the Rich look an objective keeps its count on the right, in its progress color", function()
    local Tr, ns = tracker({ quests = { STEW } })
    local API = DaylightUI.API
    local was = API.TooltipStyle
    API.TooltipStyle = function() return "rich" end
    local f = Tr.frames["quest:1"]
    f:GetScript("OnEnter")(f)
    API.TooltipStyle = was
    local plain = table.concat(GameTooltip.lines, "\n"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    T.truthy(plain:find("Goretusk Snout | 3/6", 1, true), "name on the left, count on the right: " .. plain)
    T.falsy(plain:find("3/6 Goretusk Snout", 1, true), "not written count first")
end)

T.test("quests clicks: a long achievement criterion is one wrapped line, count first", function()
    local Tips = DaylightUI.Tips
    local Tr, ns = tracker({ quests = { STEW } })
    ns.Clicks.AchievementTip({ title = "Explorer", objs = { { kind = "count", text = "Honor mark of the Arathi Basin", have = 1, need = 3 } } })
    local plain = table.concat(GameTooltip.lines, "\n"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    T.truthy(plain:find("1/3 Honor mark of the Arathi Basin", 1, true), plain)
end)

T.test("quests clicks: a dungeon or PvP quest's tooltip carries its tag after the level, in the tag's color", function()
    local dungeon = QW.quest(3, "Deep Work", { tagID = 81, level = 28, zone = "Gnomeregan", objs = { { text = "Gnome part", have = 0, need = 2, kind = "count" } } })
    local pvp = QW.quest(4, "Hold the Line", { tagID = 41 })
    local plain = QW.quest(5, "Plain Job")
    local Tr = tracker({ quests = { dungeon, pvp, plain } })
    local function level(key)
        local f = Tr.frames[key]
        f:GetScript("OnEnter")(f)
        for _, l in ipairs(GameTooltip.lines) do if l:find("Level", 1, true) then return l end end
    end
    local d = level("quest:3")
    T.truthy(d:find(" · ", 1, true) and d:find("|cff%x%x%x%x%x%x[^|]+|r$"), "the tag's word in its color, after the level: " .. tostring(d))
    T.truthy(level("quest:4"):find(" · ", 1, true), "PvP too")
    T.falsy(level("quest:5"):find(" · ", 1, true), "no tag, nothing after the level")
    DaylightUI:Set("Quests", "questTags", false)
    T.falsy(level("quest:3"):find(" · ", 1, true), "the Quest tags switch turns it off here too")
    DaylightUI:Set("Quests", "questTags", true)
end)

T.test("quests clicks: the tooltip's words are calm, a hint's click wears the accent; progress reads amber, done reads green", function()
    local done = QW.quest(2, "Done Deal", { objs = { { text = "6/6 Thing", have = 6, need = 6, done = true } } })
    local Tr, ns = tracker({ quests = { STEW, done } })
    DaylightUI:Set("general", "accent", "custom")
    DaylightUI:Set("general", "accentColor", { 0.2, 0.6, 0.9 })
    local function hover(key)
        local f = Tr.frames[key]
        f:GetScript("OnEnter")(f)
        local by = {}
        for i, l in ipairs(GameTooltip.lines) do by[(l:match("^(.-) | ") or l)] = GameTooltip.colors[i] end
        return by
    end
    local Tips = DaylightUI.Tips
    local by = hover("quest:1")
    -- An objective is one wrapped line, its count in the progress color.
    local function objective(key, name)
        for t, c in pairs(by) do
            local r, g, b = t:match("^|cff(%x%x)(%x%x)(%x%x)%d+/%d+|r " .. name)
            if r then return c, { tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255 } end
        end
    end
    local snout, count = objective(by, "Goretusk Snout")
    T.truthy(snout, "the objective's line")
    T.rgb(snout.lc, Tips.TEXT, "the objective's words calm, so rows read apart")
    T.truthy(count[1] > count[3] and count[2] > count[3], "3/6 reads amber")
    T.truthy(count[1] > Tips.GOOD[1] - 0.01, "not green yet")
    local key, what = ns.Clicks.HINTS[2]:match("^(.-:)(%s.*)$")
    local hint
    for t, c in pairs(by) do if t:find(key, 1, true) and t:find(what, 1, true) then hint = { t, c } end end
    T.truthy(hint and hint[1]:find("|c", 1, true), "a hint's click is colored apart")
    T.rgb(hint[2].lc, Tips.TEXT, "what it does: a calm label")
    by = hover("quest:2")
    local _, green = objective(by, "Thing")
    T.truthy(math.abs(green[1] - Tips.GOOD[1]) < 0.01 and math.abs(green[2] - Tips.GOOD[2]) < 0.01, "6/6 reads green")
end)

T.test("quests clicks: an achievement opens its window; shift-click stops tracking it", function()
    local Tr = tracker({ achievements = { { id = 9, title = "Explore", criteria = { { text = "Mine" } } } } })
    local show, asked = DaylightUI.ShowAchievement, nil
    DaylightUI.ShowAchievement = function(id) asked = id end
    click(Tr, "ach:9")
    DaylightUI.ShowAchievement = show
    T.eq(asked, 9)
    QW.state.shift = true
    click(Tr, "ach:9")
    T.deq(QW.Calls("stopAchievement"), { 9 })
end)

local function many(n)
    local list = {}
    for i = 1, n do list[i] = QW.quest(i, "Quest " .. i, { objs = { { text = "0/5 Thing", have = 0, need = 5 } } }) end
    return list
end

-- The wheel's glide, played to its end.
local function glide()
    local d = DaylightUI.Motion.Driver()
    for _ = 1, 30 do if d then stub.RunOnUpdate(d, 1 / 60) end end
end

-- Scrolled down, a list that gets shorter pulls the scroll back: rows the
-- top edge had faded out come back, and nothing jumps on the way.
T.test("quests scroll: rows scrolled away come back when untracking shortens the list", function()
    local Tr, ns, settle = tracker({ quests = many(20) })
    DaylightUI:Set("Quests", "maxHeight", 200)
    stub.RunTimers()
    ns.Scroll.To(1000)
    ns.Tracker.RefreshEdges()
    T.eq(Tr.frames["quest:1"]:GetAlpha(), 0, "above the view: faded out")
    T.eq(Tr.frames["section:quests"]:GetAlpha(), 1, "the header stays, pinned at the top")
    for i = 4, 20 do
        QW.state.quests[i].watched = false
        stub.FireEvent("QUEST_WATCH_LIST_CHANGED", i, false)
    end
    settle()
    T.eq(ns.Scroll.offset, 0)
    T.eq(Tr.frames["section:quests"]:GetAlpha(), 1, "the header is back")
    T.eq(Tr.frames["quest:1"]:GetAlpha(), 1, "and the first quest")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests scroll: untracking at the bottom of the list: the rows under it stay put on screen", function()
    local Tr, ns = tracker({ quests = many(20) })
    DaylightUI:Set("Quests", "maxHeight", 200)
    stub.RunTimers()
    ns.Scroll.To(1000)
    local last = Tr.frames["quest:20"]
    local A = ns.Animate
    local onScreen = A.State(last).y - ns.Scroll.offset
    QW.state.quests[19].watched = false
    stub.FireEvent("QUEST_WATCH_LIST_CHANGED", 19, false); stub.RunTimers()
    for _ = 1, 40 do
        stub.RunOnUpdate(A.driver, 1 / 60)
        T.truthy(math.abs(A.State(last).y - ns.Scroll.offset - onScreen) < 0.5, "no jump")
    end
    T.eq(ns.Scroll.offset, Tr.contentHeight - 200, "at the new bottom")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A quest whose title has slid under the pinned header still shows its lines below
-- it (cut at the header's edge), or a whole quest's height reads as an empty gap.
T.test("quests scroll: a quest half under the pinned header keeps the half below it", function()
    local Tr, ns = tracker({ quests = many(20) })
    DaylightUI:Set("Quests", "maxHeight", 200)
    stub.RunTimers()
    local q = Tr.frames["quest:5"]
    local y, h = ns.Animate.State(q).y, q:GetHeight()
    T.truthy(h > 10, "a quest of some height: " .. tostring(h))
    local inset = Tr.frames["section:quests"]:GetHeight()
    ns.Scroll.To(y - inset + 4)   -- its top 4 px under the header
    ns.Tracker.RefreshEdges()
    T.eq(q:GetAlpha(), 1, "most of it is still in view")
    local clip = q:GetParent()
    T.truthy(clip ~= Tr.content and clip.__clips, "the rows sit in a clip, so nothing shows through the header")
    T.truthy(Tr.frames["section:quests"]:GetParent() == Tr.content, "the header stays outside it")
    local _, _, _, _, top = clip:GetPoint(1)
    T.near(-top, ns.Scroll.offset + inset, 1e-6, "the clip starts at the header's bottom")
    ns.Scroll.To(y + h - inset)   -- now wholly under the header
    ns.Tracker.RefreshEdges()
    T.eq(q:GetAlpha(), 0, "gone once nothing of it is left")
end)

T.test("quests scroll: past the height limit the view stops and the wheel scrolls", function()
    local Tr, ns = tracker({ quests = many(20) })
    DaylightUI:Set("Quests", "maxHeight", 200)
    stub.RunTimers()
    T.eq(Tr.view:GetHeight(), 200)
    ns.Scroll.Wheel(-1); glide()
    T.eq(ns.Scroll.offset, 40)
    ns.Scroll.Wheel(100); glide()
    T.eq(ns.Scroll.offset, 0, "not past the top")
end)

T.test("quests scroll: the wheel glides there, and quick notches add up", function()
    local Tr, ns = tracker({ quests = many(20) })
    DaylightUI:Set("Quests", "maxHeight", 200)
    stub.RunTimers()
    ns.Scroll.Wheel(-1)
    T.eq(ns.Scroll.offset, 0, "no jump: it starts where it was")
    stub.RunOnUpdate(DaylightUI.Motion.Driver(), 1 / 60)
    local part = ns.Scroll.offset
    T.truthy(part > 0 and part < 40, "part way: " .. tostring(part))
    T.eq(Tr.view:GetVerticalScroll(), part, "the view with it")
    ns.Scroll.Wheel(-1)   -- a second notch mid-glide
    glide()
    T.eq(ns.Scroll.offset, 80, "both notches count")
end)

T.test("quests scroll: motion off, the wheel goes straight there", function()
    local _, ns = tracker({ quests = many(20) })
    DaylightUI:Set("Quests", "maxHeight", 200)
    DaylightUI:Set("general", "motion", false)
    stub.RunTimers()
    ns.Scroll.Wheel(-1)
    T.eq(ns.Scroll.offset, 40)
end)

T.test("quests scroll: a glide re-anchors no row, only their edges soften", function()
    local Tr, ns = tracker({ quests = many(20) })
    DaylightUI:Set("Quests", "maxHeight", 200)
    stub.RunTimers()
    local moved = 0
    local header = Tr.frames["section:quests"]
    for _, f in pairs(Tr.frames) do
        if f ~= header then
            local clear = f.ClearAllPoints
            f.ClearAllPoints = function(self) moved = moved + 1; return clear(self) end
        end
    end
    local first = Tr.frames["quest:1"]
    T.eq(first:GetAlpha(), 1, "at the top, nothing above")
    ns.Scroll.Wheel(-2); glide()
    T.eq(moved, 0, "a scroll moves the view, never the rows in it (only the pinned header rides along)")
    T.truthy(first:GetAlpha() < 1, "the row sliding under the header softens")
    T.eq(header:GetAlpha(), 1, "the header stays")
    local _, _, _, _, y = header:GetPoint(1)
    T.near(-y, ns.Scroll.offset, 1e-6, "at the view's top")
    T.truthy(header:GetFrameLevel() > first:GetFrameLevel(), "over the rows")
end)

T.test("quests scroll: a glide stops where it is when a fight starts over item buttons", function()
    local quests = many(20)
    quests[1].item = ITEM
    local _, ns = tracker({ quests = quests })
    DaylightUI:Set("Quests", "maxHeight", 200)
    stub.RunTimers()
    ns.Scroll.Wheel(-1)
    stub.RunOnUpdate(DaylightUI.Motion.Driver(), 1 / 60)
    local at = ns.Scroll.offset
    stub.EnterCombat()
    glide()
    T.eq(ns.Scroll.offset, at, "nothing moves under the buttons")
    ns.Scroll.Wheel(-1); glide()
    T.eq(ns.Scroll.offset, at, "the wheel waits too")
    stub.LeaveCombat(); stub.RunTimers()
    ns.Scroll.Wheel(-1); glide()
    T.eq(ns.Scroll.offset, at + 40, "from where it stopped, one notch: none saved up")
end)

T.test("quests scroll: the bar is our one scroll bar (W.Scroll), and a drag scrolls", function()
    local Tr, ns = tracker({ quests = many(20) })
    DaylightUI:Set("Quests", "maxHeight", 200)
    stub.RunTimers()
    local bar = ns.Scroll.bar
    T.truthy(bar and bar.thumb and bar.track, "W.Scroll's thumb and track")
    T.eq(bar:GetWidth(), DaylightUI.Widgets.SCROLL.width)
    bar.To(80)
    T.eq(ns.Scroll.offset, 80, "the bar's drag moves the list")
    T.eq(Tr.view:GetVerticalScroll(), 80)
end)

T.test("quests scroll: rows soften towards an edge with more beyond it", function()
    local _, ns = load()
    local S = ns.Scroll
    T.eq(S.EdgeAlpha(0, 30, 0, 200, false, true), 1)
    T.eq(S.EdgeAlpha(188, 30, 0, 200, false, true), 0.5, "12 px from the bottom edge")
    T.eq(S.EdgeAlpha(188, 30, 0, 200, false, false), 1, "nothing below: no softening")
    T.eq(S.EdgeAlpha(0, 30, 18, 200, true, false), 0.5, "12 px left above the top edge")
end)

T.test("quests scroll: no wheel in combat while item buttons show", function()
    local quests = many(20)
    quests[1].item = ITEM
    local Tr, ns = tracker({ quests = quests })
    DaylightUI:Set("Quests", "maxHeight", 200)
    stub.RunTimers()
    stub.EnterCombat()
    ns.Scroll.Wheel(-1); glide()
    T.eq(ns.Scroll.offset, 0)
end)

T.test("quests controls: they show while the mouse is over the list", function()
    local Tr, ns = tracker({ quests = { STEW } })
    T.eq(Tr.controls:IsShown(), false)
    function Tr.view:IsMouseOver() return true end
    Tr.Hovered()
    T.eq(Tr.controls:IsShown(), true)
end)

T.test("quests controls: a title too long to sit beside the buttons fades while they show", function()
    local Tr, ns, settle = tracker({ quests = { STEW } })
    local h = Tr.frames["section:quests"]
    function Tr.view:IsMouseOver() return true end
    function h.label:GetStringWidth() return Tr.Width() - 20 end   -- a long word in a small tracker
    T.falsy(Tr.TitleFits(h), "it would run under the buttons")
    Tr.Hovered(); stub.RunOnUpdate(DaylightUI.Motion.Driver(), 1)
    T.eq(h.label:GetAlpha(), 0, "the title makes way, as the count does")
    function Tr.view:IsMouseOver() return false end
    function Tr.controls:IsMouseOver() return false end
    stub.Advance(Tr.CONTROL_LINGER + 1)
    Tr.Hovered()
    for _ = 1, 4 do stub.RunOnUpdate(DaylightUI.Motion.Driver(), 1); Tr.Hovered(); stub.RunOnUpdate(DaylightUI.Motion.Driver(), 1) end
    T.eq(h.label:GetAlpha(), 1, "and comes back when they go")
end)

T.test("quests controls: a title that fits stays", function()
    local Tr, ns, settle = tracker({ quests = { STEW } })
    local h = Tr.frames["section:quests"]
    function Tr.view:IsMouseOver() return true end
    T.truthy(Tr.TitleFits(h))
    Tr.Hovered(); settle()
    T.eq(h.label:GetAlpha(), 1)
end)

T.test("quests tracker: a reused header shows its title, whatever its last use left", function()
    local Tr, ns = tracker({ quests = { STEW } })
    local h = Tr.frames["section:quests"]
    h.labelGoal = 0
    h.label:SetAlpha(0)
    ns.Rows.Free(h)
    local again = ns.Rows.Get("header", UIParent)
    T.isnil(again.labelGoal)
    T.eq(again.label:GetAlpha(), 1)
end)

T.test("quests filter row: off by default, the buttons stay and the header is as tall as ever", function()
    local Tr, ns = tracker({ quests = { STEW } })
    local h = Tr.frames["section:quests"]
    T.isnil(h.block.filter)
    T.isnil(h.filterWords)
    function Tr.view:IsMouseOver() return true end
    Tr.Hovered()
    T.eq(Tr.controls:IsShown(), true)
end)

T.test("quests filter row: with the option on, words under the line and no buttons", function()
    local Tr, ns, settle = tracker({ quests = { STEW } })
    local before = Tr.frames["section:quests"].block.h
    DaylightUI:Set("Quests", "filterRow", true); settle()
    local h = Tr.frames["section:quests"]
    T.eq(h.block.filter, "all")
    T.eq(h.block.h, before + ns.Layout.FilterH({ sizes = DaylightUI:Get("Quests", "sizes") }), "one row taller, from the text size")
    local all, zone = h.filterWords[1], h.filterWords[2]
    T.truthy(all.tab:IsShown() and not all.link:IsShown(), "the one showing is lit (a tab)")
    T.truthy(zone.link:IsShown() and not zone.tab:IsShown(), "the other is a link")
    function Tr.view:IsMouseOver() return true end
    Tr.Hovered()
    T.eq(Tr.controls:IsShown(), false, "the hover buttons stay away")
    local function slashOn() return select(2, h.sep:GetPoint(1)) end
    T.eq(slashOn(), zone.link, "the slash hangs from the word that shows")
    zone.link:GetScript("OnClick")(zone.link); settle()
    T.eq(DaylightUI:Get("Quests", "filter"), "zone")
    h = Tr.frames["section:quests"]
    T.eq(h.block.filter, "zone")
    T.truthy(h.filterWords[2].tab:IsShown(), "This zone is the lit one now")
    T.eq(slashOn(), h.filterWords[2].tab, "not from the hidden link, whose width can't be relied on")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests filter row: the row follows the tracker's text size", function()
    local Tr, ns, settle = tracker({ quests = { STEW } })
    DaylightUI:Set("Quests", "filterRow", true); settle()
    local small = Tr.frames["section:quests"].block.h
    local sizes = DaylightUI:Get("Quests", "sizes")
    DaylightUI:Set("Quests", "sizes", { header = sizes.header, title = sizes.title, objective = sizes.objective, zone = sizes.zone + 4 }); settle()
    T.eq(Tr.frames["section:quests"].block.h, small + 4)
end)

T.test("quests controls: stay on the pinned header while the list scrolls", function()
    local Tr, ns = tracker({ quests = many(20) })
    DaylightUI:Set("Quests", "maxHeight", 200)
    stub.RunTimers()
    function Tr.view:IsMouseOver() return true end
    Tr.Hovered()
    local function anchoredTo() return select(2, Tr.controls:GetPoint(1)) end
    T.eq(anchoredTo(), Tr.frames["section:quests"].chevron, "on the header's line at the top")
    ns.Scroll.Wheel(-2); glide()
    T.truthy(ns.Scroll.offset > 0)
    T.eq(anchoredTo(), Tr.frames["section:quests"].chevron, "still on the header, pinned at the top: never over the rows")
    ns.Scroll.Wheel(100); glide()
    T.eq(anchoredTo(), Tr.frames["section:quests"].chevron, "back on the header at the top")
end)

T.test("quests controls: This zone, and no Fold button (the headers fold)", function()
    local Tr = tracker({ quests = { STEW } })
    Tr.controls.zone:GetScript("OnClick")(Tr.controls.zone)
    T.eq(DaylightUI:GetModule("Quests").db.filter, "zone")
    T.isnil(Tr.controls.fold)
end)

T.test("quests controls: the lit button follows a click while they're on show", function()
    local Tr = tracker({ quests = { STEW } })
    function Tr.view:IsMouseOver() return true end
    Tr.Hovered()
    local c = Tr.controls
    T.truthy(c.all.active, "All lit at first")
    c.zone:GetScript("OnClick")(c.zone)
    T.truthy(c.zone.active, "This zone lit after its click")
    T.falsy(c.all.active, "All dark again")
    c.all:GetScript("OnClick")(c.all)
    T.truthy(c.all.active, "All lit after its click")
end)

T.test("quests timers: count down every second and turn red in the last minute", function()
    local Tr, ns = tracker({ quests = { QW.quest(1, "Escort", { timer = 61 }) } })
    local label = Tr.frames["quest:1"].lines.timer.label
    T.eq(label:GetText(), "1:01 left")
    stub.Advance(2)
    Tr.TickTimers()
    T.eq(label:GetText(), "0:59 left")
    T.rgb(label.__textColor, DaylightUI:GetModule("Quests").db.colors.timerUrgent)
end)

T.test("quests timers: a ready quest still shows its time, under the hand-in line", function()
    local Tr = tracker({ quests = { QW.quest(1, "Antidote", { timer = 300, complete = true }) } })
    local lines = Tr.frames["quest:1"].lines
    T.truthy(lines.turnin, "hand-in line")
    T.eq(lines.timer.label:GetText(), "5:00 left")
end)

T.test("quests timers: a failed quest's time is gone", function()
    local Tr = tracker({ quests = { QW.quest(1, "Antidote", { timer = 300, failed = true }) } })
    T.isnil(Tr.frames["quest:1"].lines.timer)
end)

T.test("quests data: a timed quest the timer list leaves out is read the game tracker's way", function()
    local s = snap({ quests = {
        QW.quest(1, "A", { allowed = { 600, 100 } }),
        QW.quest(2, "B", { allowed = { 600, 600 } }),
        QW.quest(3, "C"),
    } })
    local q = s.groups[1].quests
    T.eq(q[1].timer, 500)
    T.isnil(q[2].timer, "used up")
    T.isnil(q[3].timer, "not timed")
end)

T.test("quests options: both pages exist and every setting has a valid default", function()
    load({ quests = { STEW } })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.truthy(DaylightUI.Options.GetPage("Quests.tracker"))
    T.truthy(DaylightUI.Options.GetPage("Quests.colors"))
    T.eq(stub.ChatContains("Options ("), false, "no validation complaints")
end)

T.test("quests options: changing a size or color repaints at once", function()
    local Tr = tracker({ quests = { STEW } })
    DaylightUI:Set("Quests", "sizes.title", 15)
    stub.RunTimers()
    T.eq(Tr.frames["quest:1"].lines.title.label.__font[2] >= 15, true)
    DaylightUI:Set("Quests", "colors.objective", { 0.1, 0.2, 0.3 })
    stub.RunTimers()
    T.rgb(Tr.frames["quest:1"].lines["obj:1"].label.__textColor, { 0.1, 0.2, 0.3 })
end)

T.test("quests options: Track new quests reads and writes the game's setting", function()
    local cvar = "1"
    load({ quests = {} }, { before = function()
        _G.GetCVarBool = function() return cvar == "1" end
        _G.SetCVar = function(_, v) cvar = v end
    end })
    local item
    for _, g in ipairs(DaylightUI.Options.GetPage("Quests.tracker").groups) do
        for _, it in ipairs(g.items) do if it.label == "Track new quests automatically" then item = it end end
    end
    T.eq(item.get(), true)
    item.set(false)
    T.eq(cvar, "0")
end)

T.test("quests setup guide: the module is offered and the clashes listed", function()
    load()
    local P = DaylightUI.InstallerPages or DaylightUI.Installer.Pages
    local found, clashes = false, 0
    for _, m in ipairs(P.MODULES) do if m.addon == "DaylightUI_Quests" then found = true end end
    for _, c in ipairs(P.CLASHES) do if c.module == "Quests" then clashes = clashes + 1 end end
    T.eq(found, true); T.eq(clashes, 2)
end)

-- Edge cases

T.test("quests fade: fades with the mouse elsewhere; the list and item buttons bring it back", function()
    local Tr, ns = tracker({ quests = { QW.quest(1, "A", { item = ITEM }) } })
    local F = DaylightUI.Fade
    DaylightUI:Set("Quests", "fade.mode", "always")
    DaylightUI:Set("Quests", "fade.alpha", 0.3)
    DaylightUI:Set("Quests", "fade.delay", 0)
    stub.Advance(10)           -- past the preview a fade setting's change shows
    -- The cursor is somewhere on the screen: a frame as big as the screen is under it.
    function ns.Items.holder:IsMouseOver() return true end
    ns.Items.holder:Show()     -- as in game
    local function settle() F.Step(); for _ = 1, 120 do stub.RunOnUpdate(F.driver, 1 / 60) end end
    settle()
    T.eq(Tr.holder:GetAlpha(), 0.3, "faded")
    T.eq(ns.Items.holder:GetAlpha(), 0.3, "the item column with it")
    function Tr.view:IsMouseOver() return true end
    settle()
    T.eq(Tr.holder:GetAlpha(), 1, "the list under the mouse")
    function Tr.view:IsMouseOver() return false end
    stub.Advance(1); settle()
    T.eq(Tr.holder:GetAlpha(), 0.3)
    ns.Items.buttons[1].IsMouseOver = function() return true end
    settle()
    T.eq(Tr.holder:GetAlpha(), 1, "an item button under the mouse")
end)

T.test("quests controls: they sit above the rows, so a click reaches them", function()
    local Tr = tracker({ quests = { STEW } })
    -- In game a child is one level over its parent: rows are content + 1.
    T.truthy(Tr.controls:GetFrameLevel() > (Tr.content:GetFrameLevel() or 0) + 3, "over the rows and their lines")
end)

T.test("quests items: the buttons follow when the list moves without a re-lay", function()
    local Tr, ns = tracker({ quests = { QW.quest(1, "A", { item = ITEM }) } })
    local follows, orig = 0, ns.Items.Follow
    ns.Items.Follow = function(...) follows = follows + 1; return orig(...) end
    local left = 500
    function Tr.view:GetLeft() return left end
    function Tr.view:GetTop() return 700 end
    stub.RunTickers()
    T.eq(follows, 1, "first look")
    stub.RunTickers()
    T.eq(follows, 1, "not moved: nothing to do")
    left = 400      -- dragged in unlock mode, or the panel above changed size
    stub.RunTickers()
    T.eq(follows, 2)
    stub.EnterCombat(); left = 300
    stub.RunTickers()
    T.eq(follows, 2, "not in combat")
    stub.LeaveCombat()
    stub.RunTickers()
    T.eq(follows, 3, "after the fight")
end)

T.test("quests: /dui taint leaves out the three functions emptied on purpose", function()
    local _, ns = load()
    for _, name in ipairs(ns.Blizzard.EMPTIED) do stub.Mark(ObjectiveTrackerManager, name, "DaylightUI_Quests") end
    stub.Mark(ObjectiveTrackerManager, "UpdateAll", "DaylightUI_Quests")
    local out = DaylightUI.Taint.Scan()
    T.eq(#out, 1, table.concat(out, ", "))
    T.truthy(out[1]:find("UpdateAll", 1, true), "anything else of ours still shows")
end)

-- Redundant work: each of these ran every frame or every refresh for nothing.

T.test("quests data: the log is read once per snapshot, not again per quest", function()
    local _, ns = load({ quests = { STEW, QW.quest(2, "B"), QW.quest(3, "C", { zone = "Elwynn Forest" }) } })
    local QL, counts = C_QuestLog, { info = 0, index = 0, focus = 0 }
    local info, index, focus = QL.GetInfo, QL.GetLogIndexForQuestID, C_SuperTrack.GetSuperTrackedQuestID
    QL.GetInfo = function(...) counts.info = counts.info + 1; return info(...) end
    QL.GetLogIndexForQuestID = function(...) counts.index = counts.index + 1; return index(...) end
    C_SuperTrack.GetSuperTrackedQuestID = function(...) counts.focus = counts.focus + 1; return focus(...) end
    QW.state.focus = 3
    local s = ns.Data.Snapshot()
    T.eq(counts.info, 5, "each log entry once (2 headers, 3 quests)")
    T.eq(counts.index, 0, "every watched quest was found in that pass")
    T.eq(counts.focus, 1, "the priority quest asked once")
    T.eq(s.groups[1].quests[1].logIndex, 2)
    T.eq(s.groups[2].quests[1].logIndex, 5)
    T.eq(s.groups[2].quests[1].focus, true, "and still marked")
    T.eq(s.groups[1].quests[1].focus, false)
    QL.GetInfo, QL.GetLogIndexForQuestID, C_SuperTrack.GetSuperTrackedQuestID = info, index, focus
end)

T.test("quests motion: a moving list makes no garbage each frame", function()
    local A = animator()
    A.place = function() end
    local f = CreateFrame("Frame")
    A.Jump(f, 0)
    A.Leave(f, function() end)
    A.Glide(f, 1000)
    for _, c in pairs(A.State(f).ch) do c.dur = 1e9 end     -- keeps moving
    if jit then jit.off(); jit.flush() end   -- the compiler's own allocations vary run to run (test_chat)
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    for _ = 1, 2000 do A.Tick(1 / 60) end
    local made = collectgarbage("count") - before
    collectgarbage("restart")
    if jit then jit.on() end
    T.truthy(made < 8, "made " .. made .. " KB")
    local done = 0
    A.Leave(f, function() done = done + 1 end)
    for _, c in pairs(A.State(f).ch) do c.dur = 0.1 end
    for _ = 1, 10 do A.Tick(1 / 60) end
    T.eq(done, 1, "a finished slide still says so, once")
end)

T.test("quests items: following the list leaves a button that's already in place alone", function()
    local Tr, ns = tracker({ quests = { QW.quest(1, "A", { item = ITEM }) } })
    local btn, f = ns.Items.buttons[1], Tr.frames["quest:1"]
    function Tr.view:GetLeft() return 600 end
    function Tr.view:GetRight() return 826 end
    function Tr.view:GetTop() return 800 end
    function Tr.view:GetBottom() return 100 end
    local top = 500
    function f:GetTop() return top end
    local moves, real = 0, btn.ClearAllPoints
    btn.ClearAllPoints = function(self) moves = moves + 1; return real(self) end
    ns.Items.Follow()
    T.eq(moves, 1, "put next to its quest")
    T.eq(select(4, btn:GetPoint(1)), 600 - ns.Items.GAP)
    for _ = 1, 30 do ns.Items.Follow() end      -- other rows gliding, every frame
    T.eq(moves, 1, "its quest didn't move: left alone")
    top = 480
    ns.Items.Follow()
    T.eq(moves, 2, "its quest moved: it follows")
    T.eq(select(5, btn:GetPoint(1)), 481)
    f:SetAlpha(0.5)                             -- the list's edge softening
    ns.Items.Follow()
    T.eq(moves, 3)
    T.eq(btn:GetAlpha(), 0.5)
    btn.ClearAllPoints = real
end)

T.test("quests items: cooldown and range are set only when they change; no tick without buttons", function()
    local Tr, ns = tracker({ quests = { QW.quest(1, "A") } })
    local refreshes, orig = 0, ns.Items.Refresh
    ns.Items.Refresh = function(...) refreshes = refreshes + 1; return orig(...) end
    stub.RunTickers()
    T.eq(refreshes, 0, "no item quest: nothing to look at every 0.2 s")
    ns.Items.Refresh = orig
    QW.state.quests[1].item = ITEM
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    local btn = ns.Items.buttons[1]
    local sets, tints = 0, 0
    local setCd, tint = btn.cooldown.SetCooldown, btn.icon.SetVertexColor
    btn.cooldown.SetCooldown = function(...) sets = sets + 1; return setCd(...) end
    btn.icon.SetVertexColor = function(...) tints = tints + 1; return tint(...) end
    local cd = { 100, 30 }
    _G.GetQuestLogSpecialItemCooldown = function() return cd[1], cd[2], 1 end
    for _ = 1, 5 do stub.RunTickers() end
    T.eq(sets, 1, "the cooldown once")
    T.eq(tints, 0, "in range all along: the tint as it was")
    cd = { 200, 30 }
    QW.state.quests[1].itemRange = 0
    for _ = 1, 5 do stub.RunTickers() end
    T.eq(sets, 2, "a new cooldown: once more")
    T.eq(tints, 1)
    T.rgb(btn.icon.__vertex, ns.Items.OUT_OF_RANGE)
    QW.state.quests[1].item = nil
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.isnil(ns.Items.ticker, "the last button gone: the tick stops")
end)

T.test("quests tracker: a re-render measures only text it hasn't measured before", function()
    local Tr = tracker({ quests = { STEW, QW.quest(2, "Red Leather Bandanas") } })
    local Style = DaylightUI.Style
    local ruler, n, orig = nil, 0, Style.SetTextSize
    Style.SetTextSize = function(fs, size)
        if fs:GetParent() == UIParent then ruler = fs; n = n + 1 end
        return orig(fs, size)
    end
    Tr.Measure("find the ruler", 12, 100)
    ruler.GetStringHeight = function() return 15 end
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    n = 0
    for _ = 1, 3 do stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers() end
    T.eq(n, 0, "the same texts: nothing measured again")
    QW.state.quests[2].title = "Red Leather Bandanas, again"
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.eq(n, 1, "only the new title")
    DaylightUI:Set("Quests", "sizes.title", 15)
    stub.RunTimers()
    T.truthy(n > 1, "a new size: measured again")
    Style.SetTextSize = orig
end)

T.test("quests: warm text defaults, a player's own color kept", function()
    local DUI, ns = load()
    local INK = DUI.Style.INK
    T.deq(ns.DEFAULTS.colors.zone, INK.LABEL)
    T.deq(ns.DEFAULTS.colors.objective, INK.TEXT)
    T.deq(ns.DEFAULTS.colors.count, INK.VALUE)
    T.deq(ns.DEFAULTS.colors.done, { 0.52, 0.76, 0.52 })
    DUI:Set("Quests", "colors.done", { 0.3, 0.3, 0.9 })
    T.deq(DUI:Get("Quests", "colors.done"), { 0.3, 0.3, 0.9 }, "a saved custom color stays")
end)

T.test("quests: the details card's heads pop, its level in the difficulty color", function()
    local DUI, ns = load({ quests = { STEW } })
    local q = { id = 1, title = "Stew", level = 12, zone = "Elwynn", diff = { 0.25, 0.75, 0.25 }, objs = { { text = "Meat", kind = "count", have = 2, need = 5, done = false } } }
    local lines = ns.Details.Lines(q)
    T.rgb(lines[#lines - 1].color, ns.Details.TEXT)
    local head
    for _, l in ipairs(lines) do if l.text == ns.Details.HEAD.objectives then head = l end end
    T.rgb(head.color, { DUI.Style.Accent() })
    T.truthy(lines[2].text:find("|cff", 1, true), "the level is colored")
end)

-- ---------------------------------------------------------------------
-- Questie loaded: one question, which tracker (Choice.lua), and the
-- `tracker` switch it writes
-- ---------------------------------------------------------------------

local function withQuestie(opts)
    opts = opts or {}
    local saved = opts.saved
    local profile = opts.profile or { trackerEnabled = true, enableMapIcons = true, enableMiniMapIcons = true }
    local _, ns = load({ quests = {} }, { skins = true, before = function()
        stub.installedAddOns.Questie, stub.loadedAddOns.Questie = true, true
        _G.Questie = { API = { isReady = true }, db = { profile = profile } }
        _G.DaylightUIDB = saved or { characters = {} }
        if opts.guide ~= false then
            local key = "Tester-" .. tostring(GetRealmName and GetRealmName() or "")   -- the fake game's player
            _G.DaylightUIDB.characters = _G.DaylightUIDB.characters or {}
            local c = _G.DaylightUIDB.characters[key]
            if type(c) ~= "table" then c = {}; _G.DaylightUIDB.characters[key] = c end
            c.install = c.install or "installed"
        end
    end })
    stub.RunTimers()
    return ns, profile
end

local function choiceShown()
    local f = _G.DaylightUIQuestieChoice
    return f ~= nil and DaylightUI.Win.IsOpen(f)
end

T.test("choice: asked once with Questie", function()
    local ns = withQuestie()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.truthy(choiceShown(), "asked at login")
    ns.Choice.Pick("ours")
    T.eq(DaylightUI.DB.Root().questieAsked, true, "marked asked for the account")
    stub.Advance(1)
    T.falsy(choiceShown(), "closed")
    ns.Choice.Maybe()
    T.falsy(choiceShown(), "never asked again")
    T.eq(DaylightUI:Get("Quests", "tracker"), true, "ours kept")
    _G.Questie = nil
end)

T.test("choice: not before the setup guide is done", function()
    withQuestie({ guide = false })
    T.falsy(choiceShown())
    _G.Questie = nil
end)

T.test("choice: never in a fight", function()
    local ns = withQuestie()
    ns.Choice.Pick("ours")
    DaylightUI.DB.Root().questieAsked = nil
    stub.Advance(1)
    stub.EnterCombat()
    ns.Choice.Maybe()
    T.falsy(choiceShown(), "not in a fight")
    stub.LeaveCombat(); stub.RunTimers()
    T.truthy(choiceShown(), "asked once the fight ends")
    _G.Questie = nil
end)

T.test("choice: Questie's tracker", function()
    local ns, profile = withQuestie()
    T.eq(profile.trackerEnabled, false, "ours on: Questie's stepped aside")
    ns.Choice.Pick("questie")
    stub.RunTimers()
    for _ = 1, 30 do stub.RunOnUpdate(DaylightUI.Motion.Driver(), 1 / 30) end   -- it fades out, then goes
    T.eq(DaylightUI:Get("Quests", "tracker"), false)
    T.falsy(DaylightUIQuestTracker:IsShown(), "our tracker gone")
    T.eq(profile.trackerEnabled, true, "Questie's tracker back")
    T.eq(DaylightUI:Get("Quests", "journal"), true, "the journal stays")
    T.eq(ns.Tracker.Wanted(), false)
    _G.Questie = nil
end)

T.test("choice: a profile switch carries the pick", function()
    local ns, profile = withQuestie()
    ns.Choice.Pick("ours")
    local saved = _G.DaylightUIDB
    local key = DaylightUI.DB.CharKey()
    saved.profileData.Theirs = { modules = { Quests = { tracker = false } } }
    saved.characters[key].profile = "Theirs"
    withQuestie({ saved = saved, profile = profile })
    T.eq(DaylightUI.DB.ActiveName(), "Theirs")
    T.eq(profile.trackerEnabled, true, "that profile picked Questie's")
    T.falsy(_G.DaylightUIQuestTracker and DaylightUIQuestTracker:IsShown(), "ours not built")
    saved.characters[key].profile = "Default"
    withQuestie({ saved = saved, profile = profile })
    T.eq(profile.trackerEnabled, false, "back on ours: Questie's steps aside again")
    _G.Questie = nil
end)

-- Questie's tracker picked: ours is never built, yet the journal's quest
-- tooltip reads the tracker's look (error seen in game: Look.lua "index
-- local 'db' (a nil value)" from Journal.Tip).
T.test("choice: Questie's tracker, the journal's tooltip still works", function()
    local ns = withQuestie()
    local saved = _G.DaylightUIDB
    local key = DaylightUI.DB.CharKey()
    saved.profileData.Theirs = { modules = { Quests = { tracker = false } } }
    saved.characters[key].profile = "Theirs"
    ns = withQuestie({ saved = saved })
    T.falsy(_G.DaylightUIQuestTracker and DaylightUIQuestTracker:IsShown(), "ours not built")
    local q = { id = 9, title = "Lost Pages", level = 5, zone = "Elwynn Forest", objs = {} }
    local ok, err = pcall(ns.Clicks.QuestTip, q, ns.Clicks.JOURNAL_HINTS)
    T.truthy(ok, tostring(err))
    _G.Questie = nil
end)

T.test("choice: without Questie no question, and the switch waits for a reload", function()
    local _, ns = load({ quests = {} })
    stub.RunTimers()
    T.falsy(choiceShown(), "nothing asked")
    T.eq(ns.Tracker.Wanted(), true)
    local item
    for _, page in ipairs(ns.OPTIONS.pages) do
        for _, g in ipairs(page.groups or {}) do
            for _, it in ipairs(g.items or {}) do if it.key == "tracker" then item = it end end
        end
    end
    T.truthy(item, "the switch is in the options")
    -- Set off, ours keeps drawing until the reload hands over to the game's.
    local asked
    local was = DaylightUI.EditMode.AskReload
    DaylightUI.EditMode.AskReload = function(text) asked = text end
    DaylightUI:Set("Quests", "tracker", false)
    DaylightUI.EditMode.AskReload = was
    T.eq(ns.Tracker.Wanted(), true, "the game's tracker can't start before a reload")
    T.truthy(asked, "asks for the reload")
end)

-- ---------------------------------------------------------------------
-- The right-click menu (Clicks.MenuKeys / Do): Questie's menu in ours
-- ---------------------------------------------------------------------

local TWO = QW.quest(7, "Two Things", { objs = {
    { text = "Wolf slain: 1/5", have = 1, need = 5, type = "monster" },
    { text = "Bear pelt: 0/3", have = 0, need = 3, type = "item" } } })

local function menuQuest(spec)
    local Tr, ns = tracker(spec or { quests = { TWO } })
    local f = Tr.frames["quest:" .. (spec and spec.quests[1].id or 7)]
    return f.block.quest, ns
end

T.test("menu: the spec's order", function()
    local q, ns = menuQuest()
    _G.IsInGroup = function() return true end
    T.deq(ns.Clicks.MenuKeys(q), { "priority", "fold", "map", "details", "share", "wowhead", "untrack", "abandon" })
    _G.IsInGroup = nil
end)

T.test("menu: a ready quest offers its hand-in", function()
    local ready = QW.quest(8, "Done Deal", { complete = true, turnIn = "Ada", objs = { { text = "x", have = 1, need = 1, done = true } } })
    local q, ns = menuQuest({ quests = { ready } })
    ns.Spots.TurnIn = function() return { { map = 52, x = 0.3, y = 0.3 } } end
    local keys = table.concat(ns.Clicks.MenuKeys(q), " ")
    T.truthy(keys:find("turnin", 1, true), keys)
end)

T.test("menu: priority is super-track", function()
    local q, ns = menuQuest()
    ns.Clicks.Do("priority", q)
    T.eq(C_SuperTrack.GetSuperTrackedQuestID(), q.id)
    T.eq(ns.Clicks.MenuText(q).priority, DaylightUI.L["Stop being your priority"], "the label flips")
    ns.Clicks.Do("priority", q)
    T.eq(C_SuperTrack.GetSuperTrackedQuestID(), 0)
end)

T.test("menu: fold keeps the title and the timer", function()
    local timed = QW.quest(9, "In a Hurry", { timer = 300, objs = { { text = "Run: 0/1", have = 0, need = 1 } } })
    local Tr, ns, settle = tracker({ quests = { timed } })
    local q = Tr.frames["quest:9"].block.quest
    ns.Clicks.Do("fold", q)
    settle()
    local kinds = {}
    for _, l in ipairs(Tr.frames["quest:9"].block.lines) do kinds[#kinds + 1] = l.kind end
    T.eq(table.concat(kinds, " "), "title timer")
    T.eq(ns.Clicks.MenuText(q).fold, DaylightUI.L["Unfold"])
    ns.Clicks.Do("fold", q)
    settle()
    T.truthy(#Tr.frames["quest:9"].block.lines > 2, "unfolded")
end)

T.test("menu: wowhead", function()
    local q, ns = menuQuest()
    local got
    local W = DaylightUI.Widgets
    local was = W.Prompt
    W.Prompt = function(_, initial) got = initial end
    ns.Clicks.Do("wowhead", q)
    W.Prompt = was
    T.eq(got, "https://www.wowhead.com/forever/quest=7")
end)

-- ---------------------------------------------------------------------
-- Clicks you choose (clicks.click/shift/ctrl/alt), a zone's Shift-click,
-- the fold key
-- ---------------------------------------------------------------------

T.test("clicks: defaults keep today's", function()
    local Tr = tracker({ quests = { STEW } })
    click(Tr, "quest:1")
    T.deq(QW.Calls("map"), { 52 }, "a click shows it on the map")
    QW.state.shift = true
    click(Tr, "quest:1")
    QW.state.shift = false
    T.deq(QW.Calls("untrack"), { 1 }, "shift-click stops tracking")
end)

T.test("clicks: ctrl makes it the priority", function()
    local Tr = tracker({ quests = { STEW } })
    QW.state.ctrl = true
    click(Tr, "quest:1")
    QW.state.ctrl = false
    T.eq(C_SuperTrack.GetSuperTrackedQuestID(), 1)
    T.eq(#QW.Calls("map"), 0, "not the map")
end)

T.test("clicks: alt-click folds by default, again unfolds", function()
    local Tr, ns = tracker({ quests = { STEW } })
    QW.state.alt = true
    click(Tr, "quest:1")
    T.eq(ns.Tracker.Folds()["q1"], true)
    click(Tr, "quest:1")
    QW.state.alt = false
    T.falsy(ns.Tracker.Folds()["q1"])
end)

T.test("clicks: a plain click set to nothing does nothing", function()
    local Tr = tracker({ quests = { STEW } })
    DaylightUI:Set("Quests", "clicks.click", "none")
    click(Tr, "quest:1")
    T.eq(#QW.Calls("map"), 0)
end)

T.test("clicks: hints follow the picks", function()
    local _, ns = tracker({ quests = { STEW } })
    local L = DaylightUI.L
    local all = table.concat(ns.Clicks.Hints(), " / ")
    T.truthy(all:find(L["Ctrl-click: %s"]:format(L["make it your priority"]), 1, true), all)
    DaylightUI:Set("Quests", "clicks.click", "details")
    DaylightUI:Set("Quests", "clicks.ctrl", "none")
    all = table.concat(ns.Clicks.Hints(), " / ")
    T.truthy(all:find(L["Click: %s"]:format(L["quest details"]), 1, true), all)
    T.falsy(all:find("Ctrl", 1, true), "a click set to nothing has no hint: " .. all)
end)

T.test("zone: shift-click folds every quest in it, again unfolds", function()
    local Tr, ns, settle = tracker({ quests = { STEW, QW.quest(2, "Red Leather Bandanas") } })
    QW.state.shift = true
    click(Tr, "zone:Westfall")
    QW.state.shift = false
    settle()
    local folds = ns.Tracker.Folds()
    T.eq(folds.q1, true); T.eq(folds.q2, true)
    T.isnil(folds["zone:Westfall"], "the zone itself stays open")
    QW.state.shift = true
    click(Tr, "zone:Westfall")
    QW.state.shift = false
    T.isnil(folds.q1); T.isnil(folds.q2)
end)

T.test("fold key: folds and opens the whole tracker", function()
    local _, ns = tracker({ quests = { STEW } })
    T.truthy(BINDING_NAME_DAYLIGHTUI_QUESTS_FOLD, "named in the key bindings")
    T.eq(BINDING_HEADER_DAYLIGHTUI, "Daylight UI", "in the Daylight UI key bindings")
    DaylightUI.QuestsFoldAll()
    T.eq(ns.Tracker.Folds().quests, true)
    DaylightUI.QuestsFoldAll()
    T.isnil(ns.Tracker.Folds().quests)
end)

-- ---------------------------------------------------------------------
-- Tracker options (Questie's): every log quest, sorts, fold ready,
-- instances, objective colors, hover dim, grow up, the empty header
-- ---------------------------------------------------------------------

T.test("show all: every log quest without watches", function()
    local Tr, ns = tracker({ quests = { QW.quest(1, "A", { objs = kills(1) }),
        QW.quest(2, "B", { watched = false, objs = kills(1) }), QW.quest(3, "C", { watched = false, objs = kills(1) }) } })
    T.eq(#order(Tr), 1, "tracked only")
    DaylightUI:Set("Quests", "filter", "log")
    stub.RunTimers()
    T.deq(order(Tr), { 1, 2, 3 })
    T.eq(#QW.Calls("track"), 0, "no game watches added")
    for id = 1, 3 do T.eq(ns.Tracker.Shown(id), true, "shown " .. id) end
    DaylightUI:Set("Quests", "filter", "all")
    stub.RunTimers()
    T.eq(ns.Tracker.Shown(2), false)
end)

T.test("show all: This zone and All keep every quest in the log", function()
    local Tr, ns = tracker({ zone = "Elwynn Forest", quests = { STEW,
        QW.quest(2, "B", { zone = "Elwynn Forest", watched = false, objs = kills(1) }) } })
    DaylightUI:Set("Quests", "filter", "log")
    stub.RunTimers()
    ns.Tracker.PickFilter("zone"); stub.RunTimers()
    T.eq(DaylightUI:Get("Quests", "filter"), "log", "still every quest in the log")
    T.deq(order(Tr), { 2 }, "this zone's, tracked or not")
    T.falsy(ns.Tracker.Shown(STEW.id))
    T.truthy(ns.Tracker.Shown(2))
    ns.Tracker.PickFilter("all"); stub.RunTimers()
    T.eq(DaylightUI:Get("Quests", "filter"), "log")
    T.eq(#order(Tr), 2)
    -- Choosing the list again in the settings starts on all of it.
    ns.Tracker.PickFilter("zone"); stub.RunTimers()
    DaylightUI:Set("Quests", "filter", "all")
    stub.RunTimers()
    DaylightUI:Set("Quests", "filter", "log")
    stub.RunTimers()
    T.eq(#order(Tr), 2)
end)

T.test("show all: a fight holds the order", function()
    local Tr = tracker(THREE)
    DaylightUI:Set("Quests", "filter", "log")
    stub.RunTimers()
    stub.EnterCombat()
    QW.state.quests[2].objs = kills(2)
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.deq(order(Tr), { 1, 2, 3 }, "nothing re-sorts in a fight")
    stub.LeaveCombat(); stub.RunTimers()
    T.deq(order(Tr), { 2, 1, 3 }, "after it")
end)

T.test("sort: by level", function()
    local Tr = tracker({ quests = { QW.quest(1, "A", { level = 20 }), QW.quest(2, "B", { level = 10 }), QW.quest(3, "C", { level = 15 }) } })
    DaylightUI:Set("Quests", "sort", "level")
    stub.RunTimers()
    T.deq(order(Tr), { 2, 3, 1 })
end)

T.test("sort: ready first", function()
    local Tr = tracker({ quests = { QW.quest(1, "A", { objs = kills(1) }), QW.quest(2, "B", { complete = true }) } })
    DaylightUI:Set("Quests", "sort", "ready")
    stub.RunTimers()
    T.deq(order(Tr), { 2, 1 })
end)

T.test("sort: nearest first, looked at again only out of a fight", function()
    local dist = { [1] = 900, [2] = 100, [3] = 400 }
    local Tr, ns = tracker({ quests = { QW.quest(1, "A"), QW.quest(2, "B"), QW.quest(3, "C") } }, { before = function() end })
    C_QuestLog.GetDistanceSqToQuest = function(id) return dist[id], true end
    DaylightUI:Set("Quests", "sort", "near")
    stub.RunTimers()
    T.deq(order(Tr), { 2, 3, 1 })
    dist[1] = 1
    stub.EnterCombat()
    ns.Tracker.NearTick()
    stub.RunTimers()
    T.deq(order(Tr), { 2, 3, 1 }, "not in a fight")
    stub.LeaveCombat(); stub.RunTimers()
    ns.Tracker.NearTick()
    stub.RunTimers()
    T.deq(order(Tr), { 1, 2, 3 })
end)

-- Walking changes every distance each look; only a new order lays out.
T.test("sort: nearest first lays out only when the order changes", function()
    local dist = { [1] = 900, [2] = 100, [3] = 400 }
    local Tr, ns = tracker({ quests = { QW.quest(1, "A"), QW.quest(2, "B"), QW.quest(3, "C") } }, { before = function() end })
    C_QuestLog.GetDistanceSqToQuest = function(id) return dist[id], true end
    DaylightUI:Set("Quests", "sort", "near")
    stub.RunTimers()
    local queued, queue = 0, ns.Tracker.Queue
    ns.Tracker.Queue = function(...) queued = queued + 1; return queue(...) end
    dist[1], dist[2], dist[3] = 800, 90, 380
    ns.Tracker.NearTick()
    T.eq(queued, 0, "same order: nothing to lay out")
    dist[3] = 50
    ns.Tracker.NearTick()
    T.eq(queued, 1, "a new order lays out")
    stub.RunTimers()
    T.deq(order(Tr), { 3, 2, 1 })
    ns.Tracker.Queue = queue
end)

T.test("sort: the old most-recent switch, off, becomes zone order", function()
    local p = { modules = { Quests = { recentFirst = false } } }
    stub.quests = nil
    tracker({ quests = { QW.quest(1, "A") } })
    stub.quests.UpgradeSort(p)
    T.eq(p.modules.Quests.sort, "zone")
    T.isnil(p.modules.Quests.recentFirst)
end)

T.test("fold ready: a ready quest shows its title alone", function()
    local Tr = tracker({ quests = { QW.quest(1, "A", { complete = true }), QW.quest(2, "B", { complete = true, timer = 60 }) } })
    DaylightUI:Set("Quests", "foldReady", true)
    stub.RunTimers()
    T.eq(#Tr.frames["quest:1"].block.lines, 1)
    T.truthy(#Tr.frames["quest:2"].block.lines > 1, "a timed quest never folds")
end)

T.test("ready last: quests ready to hand in gather in their own section after the rest, not in a fight", function()
    local Tr = tracker({ quests = { QW.quest(1, "A", { complete = true }), QW.quest(2, "B", { objs = kills(1) }),
        QW.quest(3, "C", { zone = "Elwynn Forest", complete = true }) } })
    DaylightUI:Set("Quests", "sort", "zone")
    stub.RunTimers()
    local before = order(Tr)
    DaylightUI:Set("Quests", "readyLast", true)
    stub.RunTimers()
    local now = order(Tr)
    T.eq(now[1], 2, "the quest still to do on top")
    T.eq(#now, 3, "nothing lost")
    local header
    for _, b in ipairs(Tr.shown) do if b.kind == "header" and b.id == "ready" then header = b end end
    T.truthy(header, "a Ready to turn in section")
    T.eq(header.count, "2")
    for _, b in ipairs(Tr.shown) do
        if b.kind == "quest" and b.quest.id ~= 2 then T.truthy(b.y > header.y, "ready ones under it") end
    end
    DaylightUI:Set("Quests", "readyLast", false)
    stub.RunTimers()
    T.deq(order(Tr), before, "off: back in their zones")
end)

-- Seen in game: with the section folded, every kill in a fight brought the ready
-- quests back up into their zones, and they dropped down again after it.
local function readyHeader(Tr)
    for _, b in ipairs(Tr.shown) do if b.kind == "header" and b.id == "ready" then return b end end
end
T.test("ready last: in a fight the ready section stays as it was, folded or not", function()
    local Tr = tracker({ quests = { QW.quest(1, "A", { complete = true }), QW.quest(2, "B", { objs = kills(1) }),
        QW.quest(3, "C", { objs = kills(1) }) } })
    DaylightUI:Set("Quests", "readyLast", true)
    DaylightUI.DB.Character().questFolds = { ready = true }
    stub.RunTimers()
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.deq(order(Tr), { 2, 3 }, "folded: only the quests still to do show")
    stub.EnterCombat()
    QW.state.quests[2].objs = kills(2)
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.deq(order(Tr), { 2, 3 }, "a kill in a fight brings no ready quest back up")
    T.truthy(readyHeader(Tr), "the section stays")
    QW.state.quests[3].complete = true
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.deq(order(Tr), { 2, 3 }, "one turning ready in a fight waits in its zone")
    T.eq(readyHeader(Tr).count, "1")
    stub.LeaveCombat(); stub.RunTimers()
    T.deq(order(Tr), { 2 }, "after it, it goes down")
    T.eq(readyHeader(Tr).count, "2")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A dungeon's quests and one from outside it, tracked; inside, the game's
-- zone is the dungeon's name.
local function dungeon(opts)
    local Tr, ns, settle = tracker({ zone = "The Deadmines", quests = {
        STEW, QW.quest(2, "Red Silk Bandanas", { zone = "The Deadmines" }) } }, opts)
    local inside, id = true, 36
    _G.IsInInstance = function() return inside, inside and "party" or "none" end
    _G.GetInstanceInfo = function() return "Dungeon", "party", 1, "Normal", 5, 0, false, id end
    local function load() stub.FireEvent("PLAYER_ENTERING_WORLD"); stub.RunTimers() end
    return Tr, ns, load, function(v) inside = v end, function(v) id = v end
end
local function undungeon() _G.IsInInstance, _G.GetInstanceInfo = nil, nil end

T.test("instances: by default the list goes to this zone, and back on leaving", function()
    local Tr, ns, load, setInside = dungeon()
    T.eq(DaylightUI:Get("Quests", "instances"), "zone")
    load()
    T.isnil(ns.Tracker.Folds().quests, "not folded")
    T.truthy(Tr.frames["quest:2"], "the dungeon's quest shows")
    T.isnil(Tr.frames["quest:1"], "a quest from outside doesn't")
    T.falsy(Tr.Shown(1), "nor does it count as in the tracker")
    T.truthy(Tr.Shown(2))
    T.eq(DaylightUI:Get("Quests", "filter"), "all", "the player's own filter isn't touched")
    T.truthy(Tr.controls.zone.active, "This zone lit: it says what the list shows")
    T.falsy(Tr.controls.all.active)
    setInside(false)
    load()
    T.truthy(Tr.frames["quest:1"], "every quest back outside")
    T.truthy(Tr.Shown(1))
    T.truthy(Tr.controls.all.active, "All lit again")
    undungeon()
end)

T.test("instances: this zone works with every quest in the log too", function()
    local Tr, ns, load, setInside = dungeon()
    DaylightUI:Set("Quests", "filter", "log")
    load()
    T.truthy(Tr.frames["quest:2"])
    T.isnil(Tr.frames["quest:1"])
    T.falsy(Tr.Shown(1))
    setInside(false)
    load()
    T.truthy(Tr.frames["quest:1"])
    T.eq(DaylightUI:Get("Quests", "filter"), "log", "still the player's")
    undungeon()
end)

T.test("instances: All inside shows everything until you leave, and keeps the player's filter", function()
    local Tr, ns, load, setInside, setId = dungeon()
    DaylightUI:Set("Quests", "filter", "log")
    load()
    Tr.controls.all:GetScript("OnClick")(Tr.controls.all); stub.RunTimers()
    T.truthy(Tr.frames["quest:1"], "All brings them back")
    T.truthy(Tr.controls.all.active)
    T.eq(DaylightUI:Get("Quests", "filter"), "log", "the click only lifted the dungeon's view")
    load()
    T.truthy(Tr.frames["quest:1"], "stays over a loading screen inside")
    setId(43)
    load()
    T.isnil(Tr.frames["quest:1"], "another dungeon goes to its zone again")
    undungeon()
end)

T.test("instances: the quest log names the dungeon differently from the zone text (The Stockade)", function()
    local Tr, ns, settle = tracker({ zone = "Stormwind Stockade", quests = {
        STEW, QW.quest(2, "Crime and Punishment", { zone = "The Stockade" }) } })
    _G.IsInInstance = function() return true, "party" end
    _G.GetInstanceInfo = function() return "The Stockade", "party", 1, "Normal", 5, 0, false, 34 end
    stub.FireEvent("PLAYER_ENTERING_WORLD"); stub.RunTimers()
    T.truthy(Tr.frames["quest:2"], "the dungeon's quests show under This zone")
    T.isnil(Tr.frames["quest:1"])
    undungeon()
end)

T.test("instances: a change of mode inside applies at once", function()
    local Tr, ns, load = dungeon()
    load()
    DaylightUI:Set("Quests", "instances", "fold"); stub.RunTimers()
    T.eq(ns.Tracker.Folds().quests, true, "this zone -> fold")
    T.falsy(Tr.controls.zone.active)
    DaylightUI:Set("Quests", "instances", "zone"); stub.RunTimers()
    T.isnil(ns.Tracker.Folds().quests, "fold -> this zone opens it")
    T.isnil(Tr.frames["quest:1"])
    DaylightUI:Set("Quests", "instances", "none"); stub.RunTimers()
    T.truthy(Tr.frames["quest:1"], "leave as it is: everything")
    undungeon()
end)

T.test("instances: fold on entering, back on leaving", function()
    local Tr, ns = tracker({ quests = { STEW } })
    DaylightUI:Set("Quests", "instances", "fold")
    local inside = true
    _G.IsInInstance = function() return inside, inside and "party" or "none" end
    stub.FireEvent("PLAYER_ENTERING_WORLD"); stub.RunTimers()
    T.eq(ns.Tracker.Folds().quests, true, "folded inside")
    inside = false
    stub.FireEvent("PLAYER_ENTERING_WORLD"); stub.RunTimers()
    T.isnil(ns.Tracker.Folds().quests, "open again outside")
    DaylightUI:Set("Quests", "instances", "hide")
    inside = true
    stub.FireEvent("PLAYER_ENTERING_WORLD"); stub.RunTimers()
    for _ = 1, 30 do stub.RunOnUpdate(DaylightUI.Motion.Driver(), 1 / 30) end
    T.falsy(DaylightUIQuestTracker:IsShown(), "hidden inside")
    inside = false
    stub.FireEvent("PLAYER_ENTERING_WORLD"); stub.RunTimers()
    T.truthy(DaylightUIQuestTracker:IsShown(), "back outside")
    _G.IsInInstance = nil
end)

T.test("instances: a tracker opened inside stays open until you leave", function()
    local Tr, ns = tracker({ quests = { STEW } })
    DaylightUI:Set("Quests", "instances", "fold")
    local inside, id = true, 36
    _G.IsInInstance = function() return inside, inside and "party" or "none" end
    _G.GetInstanceInfo = function() return "Dungeon", "party", 1, "Normal", 5, 0, false, id end
    local function load() stub.FireEvent("PLAYER_ENTERING_WORLD"); stub.RunTimers() end
    load()
    T.eq(ns.Tracker.Folds().quests, true, "folded on entering")
    DaylightUI.QuestsFoldAll()
    load()
    T.isnil(ns.Tracker.Folds().quests, "stays open over a loading screen inside")
    id = 43
    load()
    T.eq(ns.Tracker.Folds().quests, true, "another dungeon folds it again")
    DaylightUI.QuestsFoldAll()
    inside = false
    load()
    inside, id = true, 43
    load()
    T.eq(ns.Tracker.Folds().quests, true, "out and back in folds it again")
    DaylightUI.QuestsFoldAll()
    DaylightUI.QuestsFoldAll()
    inside = false
    load()
    T.eq(ns.Tracker.Folds().quests, true, "a fold the player made inside is left")
    DaylightUI.QuestsFoldAll()
    _G.IsInInstance, _G.GetInstanceInfo = nil, nil
end)

T.test("colors: count mode paints red to green", function()
    local Tr = tracker({ quests = { QW.quest(1, "A", { objs = { { text = "3/6 Murloc", have = 3, need = 6 } } }) } })
    DaylightUI:Set("Quests", "objColors", "count")
    stub.RunTimers()
    local f = Tr.frames["quest:1"]
    local l = f.lines["obj:1"]
    local c = DaylightUI.Tips.Progress(3, 6)
    T.rgb(l.label.__textColor, { c[1], c[2], c[3] })
end)

T.test("colors: done mode turns a done objective green", function()
    local Tr = tracker({ quests = { QW.quest(1, "A", { objs = { { text = "6/6 Murloc", have = 6, need = 6, done = true },
                                                                   { text = "1/6 Fin", have = 1, need = 6 } } }) } })
    DaylightUI:Set("Quests", "objColors", "done")
    stub.RunTimers()
    local G = DaylightUI.Style.INK.GOOD
    T.rgb(Tr.frames["quest:1"].lines["obj:1"].label.__textColor, { G[1], G[2], G[3] })
end)

T.test("hover dim eases others to 0.5", function()
    local Tr = tracker({ quests = { QW.quest(1, "A"), QW.quest(2, "B") } })
    local f1, f2 = Tr.frames["quest:1"], Tr.frames["quest:2"]
    f1:GetScript("OnEnter")(f1)
    for _ = 1, 30 do stub.RunOnUpdate(DaylightUI.Motion.Driver(), 1 / 30) end
    T.eq(f2.lines.title.label:GetAlpha(), 0.5)
    T.eq(f1.lines.title.label:GetAlpha(), 1, "the hovered one stays")
    f1:GetScript("OnLeave")(f1)
    for _ = 1, 30 do stub.RunOnUpdate(DaylightUI.Motion.Driver(), 1 / 30) end
    T.eq(f2.lines.title.label:GetAlpha(), 1)
end)

T.test("grow up anchors the list at the bottom", function()
    local Tr = tracker({ quests = { STEW } })
    DaylightUI:Set("Quests", "growUp", true)
    stub.RunTimers()
    T.eq((Tr.view:GetPoint(1)), "BOTTOMRIGHT")
    DaylightUI:Set("Quests", "growUp", false)
    stub.RunTimers()
    T.eq((Tr.view:GetPoint(1)), "TOPRIGHT")
end)

T.test("empty header: shows with no quests when on", function()
    local Tr = tracker({ quests = {} })
    T.isnil(Tr.frames["section:quests"])
    DaylightUI:Set("Quests", "emptyHeader", true)
    stub.RunTimers()
    T.truthy(Tr.frames["section:quests"])
end)

-- ---------------------------------------------------------------------
-- More edge cases
-- ---------------------------------------------------------------------

T.test("review: Questie's tracker picked live asks for a reload (Questie builds its tracker only at load)", function()
    local ns = withQuestie()
    local asked
    local was = DaylightUI.EditMode.AskReload
    DaylightUI.EditMode.AskReload = function(text) asked = text end
    ns.Choice.Pick("questie")
    stub.RunTimers()
    DaylightUI.EditMode.AskReload = was
    T.truthy(asked, "a reload asked for")
    _G.Questie = nil
end)

T.test("review: off then on again mid-fade leaves the tracker showing", function()
    local ns = withQuestie()
    ns.Choice.Pick("ours")
    DaylightUI:Set("Quests", "tracker", false)
    stub.RunTimers()
    stub.RunOnUpdate(DaylightUI.Motion.Driver(), 0.05)   -- part way out
    DaylightUI:Set("Quests", "tracker", true)
    stub.RunTimers()
    for _ = 1, 40 do stub.RunOnUpdate(DaylightUI.Motion.Driver(), 1 / 30) end
    T.truthy(DaylightUIQuestTracker:IsShown())
    T.truthy(DaylightUIQuestTracker:GetAlpha() > 0.5, "visible again: " .. tostring(DaylightUIQuestTracker:GetAlpha()))
    T.falsy(ns.Tracker.going, "not on its way out any more")
    _G.Questie = nil
end)

-- ---------------------------------------------------------------------
-- The player's own zone order: drag a zone name, or pick an order from the
-- Quests header's menu. It wins over every quest order's zone sorting.
-- ---------------------------------------------------------------------

local ZONES3 = { quests = {
    QW.quest(1, "Westfall Stew", { zone = "Westfall", level = 12 }),
    QW.quest(2, "The Night Watch", { zone = "Duskwood", level = 24 }),
    QW.quest(3, "Blackrock Menace", { zone = "Redridge Mountains", level = 18 }),
} }

local function zoneNames(blocks)
    local out = {}
    for _, b in ipairs(blocks) do if b.kind == "zone" then out[#out + 1] = b.label end end
    return out
end

T.test("zone order: the player's order wins over most recent, a zone not in it slots in after its log neighbor", function()
    local recent = { [2] = 9 }   -- Duskwood progressed last: most recent would put it first
    local b = lay(ZONES3, { sort = "recent", recent = recent, zoneOrder = { "Redridge Mountains", "Westfall" } })
    T.deq(zoneNames(b), { "Redridge Mountains", "Westfall", "Duskwood" })
    b = lay(ZONES3, { sort = "levelAll", zoneOrder = { "Duskwood", "Westfall", "Redridge Mountains" } })
    T.deq(zoneNames(b), { "Duskwood", "Westfall", "Redridge Mountains" }, "level across zones too")
end)

-- Drags a zone name by dy screen pixels (up is positive, as the game counts).
local function dragZone(Tr, ns, name, dy, settle)
    local f = Tr.frames["zone:" .. name]
    local s = f:GetEffectiveScale()
    stub.cursorPos = { 0, 500 * s }
    T.truthy(f:GetScript("OnDragStart"), "a zone name can be dragged")
    f:GetScript("OnDragStart")(f, "LeftButton")
    stub.cursorPos = { 0, (500 + dy) * s }
    ns.Tracker.ZoneDragMove()
    settle()
    return f
end

T.test("zone order: a zone dragged to the top stays there for this character, open or folded, and the drop isn't a click", function()
    local Tr, ns, settle = tracker(ZONES3)
    T.deq(zoneNames(Tr.shown), { "Westfall", "Duskwood", "Redridge Mountains" })
    local f = dragZone(Tr, ns, "Redridge Mountains", 400, settle)
    T.deq(zoneNames(Tr.shown), { "Redridge Mountains", "Westfall", "Duskwood" }, "the list follows while dragging")
    f:GetScript("OnDragStop")(f)
    click(Tr, "zone:Redridge Mountains")
    T.isnil(Tr.Folds()["zone:Redridge Mountains"], "letting go isn't a click")
    settle()
    T.deq(DaylightUI.DB.Character().questZoneOrder, { "Redridge Mountains", "Westfall", "Duskwood" }, "saved")
    -- Progress in Duskwood under the default most recent order: the zone stays put.
    Tr.Recent()[2] = 99
    Tr.Queue(true); settle()
    T.deq(zoneNames(Tr.shown), { "Redridge Mountains", "Westfall", "Duskwood" }, "the player's order wins")
    -- A folded zone drags the same way.
    stub.Advance(1)
    click(Tr, "zone:Westfall"); settle()
    T.truthy(Tr.Folds()["zone:Westfall"])
    f = dragZone(Tr, ns, "Westfall", -400, settle)
    f:GetScript("OnDragStop")(f); settle()
    T.deq(zoneNames(Tr.shown), { "Redridge Mountains", "Duskwood", "Westfall" })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("zone order: no dragging in a fight (item buttons can't follow)", function()
    local Tr, ns, settle = tracker(ZONES3)
    stub.EnterCombat()
    local f = dragZone(Tr, ns, "Redridge Mountains", 400, settle)
    f:GetScript("OnDragStop")(f); settle()
    T.deq(zoneNames(Tr.shown), { "Westfall", "Duskwood", "Redridge Mountains" })
    T.isnil(DaylightUI.DB.Character().questZoneOrder)
    stub.LeaveCombat()
end)

T.test("zone order: a fight starting mid-drag drops the zone where it is", function()
    local Tr, ns, settle = tracker(ZONES3)
    local f = dragZone(Tr, ns, "Redridge Mountains", 400, settle)
    stub.EnterCombat()
    ns.Tracker.OnEvent("PLAYER_REGEN_DISABLED")
    T.isnil(ns.Tracker.zoneDrag, "the drag ended")
    T.deq(DaylightUI.DB.Character().questZoneOrder, { "Redridge Mountains", "Westfall", "Duskwood" })
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("zone order: the dragged zone and its quests follow the mouse on a lifted card, the rest dim", function()
    local Tr, ns, settle = tracker(ZONES3)
    local zf, qf = Tr.frames["zone:Redridge Mountains"], Tr.frames["quest:3"]
    local zy, qy = ns.Animate.State(zf).y, ns.Animate.State(qf).y
    -- 6 px up: not far enough to pass Duskwood, but the rows move with the mouse at once.
    dragZone(Tr, ns, "Redridge Mountains", 6, settle)
    T.near(ns.Animate.State(zf).y, zy - 6, 0.01, "the zone name follows the mouse")
    T.near(ns.Animate.State(qf).y, qy - 6, 0.01, "its quests come along")
    local card = Tr.dragCard
    T.truthy(card and card:IsShown(), "a lifted card sits under the dragged zone")
    for _ = 1, 30 do stub.RunOnUpdate(DaylightUI.Motion.Driver(), 1 / 30) end
    T.truthy(card:GetAlpha() > 0.9, "the card is in: " .. tostring(card:GetAlpha()))
    T.truthy(Tr.frames["zone:Westfall"]:GetAlpha() < 0.8, "the other zones dim")
    T.truthy(zf:GetAlpha() > 0.99, "the dragged one doesn't")
    T.truthy(zf:GetFrameLevel() > Tr.frames["zone:Westfall"]:GetFrameLevel(), "the dragged rows ride above the others")
    zf:GetScript("OnDragStop")(zf)
    settle()
    for _ = 1, 30 do stub.RunOnUpdate(DaylightUI.Motion.Driver(), 1 / 30) end
    T.near(ns.Animate.State(zf).y, zy, 0.01, "let go where it was: it settles back into its place")
    T.near(ns.Animate.State(qf).y, qy, 0.01, "its quests too")
    T.truthy(Tr.frames["zone:Westfall"]:GetAlpha() > 0.99, "the others are back")
    T.truthy(card:GetAlpha() < 0.01, "the card is gone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("zone order: passing other zones while dragging doesn't read the quest log again", function()
    local Tr, ns, settle = tracker(ZONES3)
    local reads, was = 0, ns.Data.Snapshot
    ns.Data.Snapshot = function(...) reads = reads + 1; return was(...) end
    local f = dragZone(Tr, ns, "Redridge Mountains", 400, settle)
    ns.Data.Snapshot = was
    T.deq(zoneNames(Tr.shown), { "Redridge Mountains", "Westfall", "Duskwood" }, "the list still follows")
    T.eq(reads, 0, "no log reads mid-drag")
    f:GetScript("OnDragStop")(f); settle()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("zone order: right-click Quests sorts the zones A to Z, by level, or back to the log's order", function()
    local Tr, ns, settle = tracker(ZONES3)
    local got = {}
    local W = DaylightUI.Widgets
    local was = W.OpenMenu
    W.OpenMenu = function(owner, keys, text, current, onPick) got.keys, got.text, got.pick = keys, text, onPick end
    click(Tr, "section:quests", "RightButton")
    W.OpenMenu = was
    T.truthy(got.keys, "a menu opened")
    T.isnil(Tr.Folds().quests, "a right-click no longer folds the list")
    for _, k in ipairs(got.keys) do T.truthy(got.text[k], "words for " .. k) end
    got.pick("zonesAZ"); settle()
    T.deq(zoneNames(Tr.shown), { "Duskwood", "Redridge Mountains", "Westfall" })
    got.pick("zonesLevel"); settle()
    T.deq(zoneNames(Tr.shown), { "Westfall", "Redridge Mountains", "Duskwood" })
    T.deq(DaylightUI.DB.Character().questZoneOrder, { "Westfall", "Redridge Mountains", "Duskwood" })
    got.pick("zonesLog"); settle()
    T.isnil(DaylightUI.DB.Character().questZoneOrder)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Game-behavior audit (the game's QuestObjectiveTracker and its item buttons).

-- A quest started by an item goes into the client's pop-up list and the quest
-- window closes (QuestFrame.lua, QUEST_DETAIL with a start item). Only a tracker
-- shows that list: without a row the quest can't be opened at all.
T.test("quests pop-ups: a discovered quest shows on top, opens on a click and leaves", function()
    local Tr, ns, settle = tracker({ quests = { STEW }, titles = { [77] = "The Defias Brotherhood" } })
    QW.state.popups = { { 77, "OFFER" } }
    stub.FireEvent("QUEST_FINISHED"); settle()
    local f = Tr.frames["popup:77"]
    T.truthy(f, "a row for it")
    T.eq(Tr.shown[2].key, "popup:77", "right under the Quests header, above every zone")
    T.eq(f.lines.title.label:GetText(), "The Defias Brotherhood")
    T.eq(f.lines.popup.label:GetText(), ns.Data.POPUP_OFFER)
    click(Tr, "popup:77")
    T.deq(QW.Calls("offer"), { 77 }, "the game's ShowQuestOffer")
    T.deq(QW.Calls("popupRemoved"), { 77 })
    settle()
    T.isnil(Tr.frames["popup:77"], "gone once opened")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests pop-ups: shown with nothing tracked, unfold a folded list, skip a quest with no title yet", function()
    local Tr, ns, settle = tracker({ quests = {}, titles = { [77] = "The Defias Brotherhood" } })
    Tr.Folds().quests = true
    QW.state.popups = { { 78, "OFFER" }, { 77, "OFFER" } }
    stub.FireEvent("QUEST_FINISHED"); settle()
    T.truthy(Tr.frames["popup:77"], "shown though no quest is tracked")
    T.isnil(Tr.frames["popup:78"], "no title known yet: waits, as the game's does")
    T.isnil(Tr.Folds().quests, "the list unfolds for it (the game's ForceExpand)")
    -- A complete pop-up hands the quest in.
    QW.state.popups = { { 77, "COMPLETE" } }
    stub.FireEvent("QUEST_FINISHED"); settle()
    T.eq(Tr.frames["popup:77"].lines.popup.label:GetText(), ns.Data.POPUP_COMPLETE)
    click(Tr, "popup:77")
    T.deq(QW.Calls("complete"), { 77 })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests: the gold a quest still needs shows as a line and follows your money", function()
    local Tr, ns, settle = tracker({ money = 2000, quests = { QW.quest(1, "Pay the Toll", { money = 5000,
        objs = { { text = "Toll paid", done = false } } }) } })
    local f = Tr.frames["quest:1"]
    T.truthy(f.lines["obj:money"], "a money line while short")
    T.truthy(f.lines["obj:money"].label:GetText():find(DaylightUI.MoneyString(2000), 1, true), "what you have")
    T.truthy(f.lines["obj:money"].label:GetText():find(DaylightUI.MoneyString(5000), 1, true), "what it needs")
    QW.state.money = 6000
    stub.FireEvent("PLAYER_MONEY"); settle()
    T.isnil(Tr.frames["quest:1"].lines["obj:money"], "enough now: gone, as in the game")
end)

T.test("quests: the priority quest shows the game's waypoint line", function()
    local Tr = tracker({ focus = 1, quests = { QW.quest(1, "Far Away", { waypoint = "Take the boat to Menethil",
        objs = { { text = "Thing: 0/1", have = 0, need = 1 } } }), QW.quest(2, "Other", { waypoint = "Not focused" }) } })
    T.truthy(Tr.frames["quest:1"].lines.waypoint, "the focused quest")
    T.truthy(Tr.frames["quest:1"].lines.waypoint.label:GetText():find("Take the boat", 1, true))
    T.isnil(Tr.frames["quest:2"].lines.waypoint, "only the focused one, as the game's")
end)

local SALVE = { link = "|cffffffff|Hitem:5862::::::::|h[Salve]|h|r", icon = 1, charges = 1 }

T.test("quests items: a ready quest keeps its item when the game says it's still needed", function()
    local Tr, ns = tracker({ quests = {
        QW.quest(1, "A", { complete = true, turnIn = "Back", item = { link = SALVE.link, icon = 1, whenComplete = true } }),
        QW.quest(2, "B", { complete = true, turnIn = "Back", item = SALVE }) } })
    local s = ns.Data.Snapshot()
    T.truthy(s.groups[1].quests[1].item, "showItemWhenComplete")
    T.isnil(s.groups[1].quests[2].item, "the rest still drop it")
end)

T.test("quests items: Shift-click links the item into an open chat box and never uses it", function()
    local Tr, ns = tracker({ quests = { QW.quest(1, "A", { item = SALVE }) } })
    stub.modifiedClicks.CHATLINK = "SHIFT"   -- the game's default (Settings > Modified clicks)
    ns.Items.Place()
    local btn = ns.Items.buttons[1]
    local used = 0
    C_Item = C_Item or {}
    local wasEq = C_Item.IsEquippableItem
    C_Item.IsEquippableItem = function() used = used + 1; return false end
    local inserted = {}
    _G.ChatFrameUtil = { InsertLink = function(t) inserted[#inserted + 1] = t; return true end }
    _G.IsModifiedClick = function(k) return k == "CHATLINK" and QW.state.shift == true end
    stub.SecureClick(btn, "LeftButton", true); stub.SecureClick(btn, "LeftButton", false)
    T.eq(used, 1, "a plain click uses it")
    QW.state.shift = true
    stub.SecureClick(btn, "LeftButton", true); stub.SecureClick(btn, "LeftButton", false)
    T.eq(used, 1, "Shift-click doesn't use it")
    T.deq(inserted, { SALVE.link }, "linked once")
    QW.state.shift = nil
    _G.IsModifiedClick = function() return false end
    _G.ChatFrameUtil = nil
    C_Item.IsEquippableItem = wasEq
    stub.modifiedClicks.CHATLINK = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests items: the icon dims while its cooldown can't run yet", function()
    local Tr, ns = tracker({ quests = { QW.quest(1, "A", { item = SALVE, itemCooldown = { 100, 30, 0 } }) } })
    local btn = ns.Items.buttons[1]
    ns.Items.Refresh()
    local r, g, b = btn.icon:GetVertexColor()
    T.eq(r, ns.Items.WAITING[1], "dimmed like the game's 0.4")
    QW.state.quests[1].itemCooldown = { 100, 30, 1 }
    ns.Items.Refresh()
    r = btn.icon:GetVertexColor()
    T.eq(r, 1, "back once it runs")
end)

T.test("quests items: walking into the quest's area runs a light round its button", function()
    local Tr, ns = tracker({ quests = { QW.quest(1, "A", { item = SALVE }), QW.quest(2, "B", { item = SALVE }) } })
    local b1, b2 = ns.Items.buttons[1], ns.Items.buttons[2]
    T.falsy(b1.areaRun and b1.areaRun.on, "not there yet")
    stub.FireEvent("PLAYER_INSIDE_QUEST_BLOB_STATE_CHANGED", 1, true)
    T.truthy(b1.areaRun and b1.areaRun.on, "lit")
    T.falsy(b2.areaRun and b2.areaRun.on, "only that quest's")
    stub.RunTimers()
    T.falsy(b1.areaRun.on, "stops after its laps")
    -- Already inside when a quest's button is set up (the game checks IsInsideQuestBlob then).
    QW.state.inside = { [3] = true }
    table.insert(QW.state.quests, QW.quest(3, "C", { item = SALVE }))
    stub.FireEvent("QUEST_WATCH_LIST_CHANGED", 3, true)
    stub.RunTimersOnce()   -- the layout, not yet the light's end
    T.truthy(ns.Items.buttons[3].areaRun.on, "lit on set-up")
end)

-- Speed: every render repaints the blocks it keeps. A repaint that changes
-- nothing on a quest leaves its hover wash alone instead of measuring its last
-- line again, and hands back one shared events table.
T.test("quests rows: a repaint with nothing new doesn't measure the last line again", function()
    -- Text measured as the client does: 7 px a letter, 14 px a line.
    stub.measure = function(fs, unbounded)
        local text = (fs.__text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        local w, set = #text * 7, fs:GetWidth() or 0
        if unbounded then return w, 14 end
        local lines = set > 0 and math.max(1, math.ceil(w / set)) or 1
        return (set > 0 and math.min(w, set) or w), lines * 14
    end
    local Tr, ns = tracker({ quests = { STEW, QW.quest(2, "B", { objs = { { text = "1/5 Y", have = 1, need = 5 } } }) } })
    local f = Tr.frames["quest:1"]
    local b = f.block
    local label = f.lines[b.lines[#b.lines].key].label
    local measures = 0
    local measure = label.GetStringHeight
    label.GetStringHeight = function(...) measures = measures + 1; return measure(...) end
    local first = ns.Rows.Paint(f, b, ns.Rows.look, {})
    measures = 0
    local p1, rel1, rp1, x1, y1 = f.hi:GetPoint(2)
    for _ = 1, 3 do T.eq(ns.Rows.Paint(f, b, ns.Rows.look, {}), first, "one events table, reused") end
    T.eq(measures, 0, "the same last line: not measured again")
    local p2, rel2, rp2, x2, y2 = f.hi:GetPoint(2)
    T.eq(p2, p1); T.eq(rel2, rel1); T.eq(rp2, rp1); T.eq(x2, x1); T.eq(y2, y1, "the wash where it was")
    -- Another gap (a compact list): measured and placed again.
    local gap = b.gap or 0
    b.gap = gap + 4
    ns.Rows.PlaceWash(f, b)
    T.truthy(measures > 0, "a change measures again")
    b.gap = gap
    ns.Rows.PlaceWash(f, b)
    label.GetStringHeight = nil
    stub.measure = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests tracker: hovering keeps each row's dim tween key and step instead of making new ones", function()
    local Tr = tracker({ quests = { STEW, QW.quest(2, "B", { objs = { { text = "1/5 Y", have = 1, need = 5 } } }) } })
    local M = DaylightUI.Motion
    local tween, steps = M.Tween, {}
    M.Tween = function(key, from, to, dur, step, ...)
        if key == "quests:dim:quest:2" then steps[#steps + 1] = step end
        return tween(key, from, to, dur, step, ...)
    end
    local f = Tr.frames["quest:1"]
    for _ = 1, 3 do Tr.HoverDim(f); Tr.HoverDim(nil) end
    M.Tween = tween
    T.eq(#steps, 6, "every hover tweens the other row")
    for i = 2, #steps do T.eq(steps[i], steps[1], "the same step each time") end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests: with the tracker focused by the controller, X uses the item of the quest the D-pad is on", function()
    local Tr, ns = tracker({ quests = { QW.quest(1, "A", { item = ITEM }), QW.quest(2, "B") } })
    local m = padManager()
    m:FrameShown(ObjectiveTrackerFrame) -- L+R+Up
    stub.RunTimers()
    T.eq(m:GetActiveFrame(), Tr.holder)
    local x = Tr.holder.padKeys[1]
    T.eq(x.key, "X")
    local attrs = x.secure(Tr.frames["quest:1"])
    T.eq(attrs and attrs.type, "click")
    T.eq(attrs and attrs.clickbutton, ns.Items.buttons[1], "the quest's own item button")
    T.isnil(x.secure(Tr.frames["quest:2"]), "no item: X stays free")
    _G.GamepadMode, _G.InputUtil = nil, nil
end)

-- A request waiting for the next frame, then a render straight away (a setting,
-- the tracker coming back, a fight's start): one look at the log, not two.
T.test("quests tracker: a render that ran meanwhile covers the queued one", function()
    local Tr, ns = tracker({ quests = { STEW } })
    local reads, read = 0, ns.Data.Snapshot
    ns.Data.Snapshot = function(...) reads = reads + 1; return read(...) end
    stub.FireEvent("SUPER_TRACKING_CHANGED")
    Tr.Apply()
    stub.RunTimers()
    ns.Data.Snapshot = read
    T.eq(reads, 1, "one read of the log")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quests tracker: a dropped request's wishes don't hold back the next", function()
    local Tr, ns = tracker({ quests = { STEW } })
    stub.FireEvent("PLAYER_ENTERING_WORLD")   -- asks for no motion
    Tr.Apply()
    stub.RunTimers()
    table.insert(QW.state.quests, 1, QW.quest(7, "Goretusk Liver Pie"))
    stub.FireEvent("QUEST_ACCEPTED", 7); stub.RunTimers()
    local new = ns.Animate.State(Tr.frames["quest:7"])
    T.truthy(new.ch.dx and new.ch.a, "the accepted quest still slides in")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A player's report (2.8.3): a dungeon quest's title wrapped to a third line in
-- the tracker and its objective was drawn over it. Text is drawn to whole
-- pixels, so a title that just fits on a line at one scale wraps sooner at
-- another; the ruler measured at the screen's scale, not the list's.
T.test("quests tracker: a sized tracker lays a wrapping dungeon title's objective under its last line", function()
    stub.measure = stub.PixelMeasure(7, 20)
    local BFD = QW.quest(3, "Blackfathom", { tagID = 81, level = 27, zone = "Blackfathom Deeps",
        objs = { { text = "0/1 Head of Kelris", have = 0, need = 1 } } })
    local Tr, ns = tracker({ quests = { BFD } })
    local f = Tr.frames["quest:3"]
    local title = f.lines.title.label
    local room = title:GetWidth()
    local prefix = f.block.lines[1].text:sub(1, -(#QW.state.quests[1].title + 1))
    T.eq(f.block.lines[1].tag, "dungeon", "the tag takes its room on the title's line")
    -- A letter's width in the list's own units at an effective scale e.
    local function per(e) return math.max(1, math.floor(7 * e + 0.5)) / e end
    local base = UIParent:GetEffectiveScale()
    -- A size and a title length that fit one line at the screen's scale but two
    -- at the tracker's.
    local size, n
    for _, s in ipairs({ 0.8, 0.9, 1.1, 1.2, 0.7, 1.3 }) do
        for k = #prefix + 4, 200 do
            if k * per(base) <= room and k * per(base * s) > room + 0.001 then size, n = s, k; break end
        end
        if size then break end
    end
    T.truthy(size, "a size where the wrap differs")
    DaylightUI.Movers.SetPieceScale(ns.Tracker.MOVER, size)
    local letters = n - #prefix - 1
    local half = math.floor(letters / 2)
    QW.state.quests[1].title = string.rep("a", half) .. " " .. string.rep("b", letters - half)
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    f = Tr.frames["quest:3"]
    title = f.lines.title.label
    T.near(Tr.holder:GetEffectiveScale(), base * size, 0.001, "the tracker is drawn at its size")
    local drawn = title:GetStringHeight()
    T.eq(drawn, 40, "the title really wraps to two lines")
    local ln, ob = f.block.lines[1], f.block.lines[2]
    T.eq(ob.kind, "obj")
    T.truthy(ln.h >= drawn, "the title's line is as tall as its text: " .. tostring(ln.h))
    T.truthy(ob.y >= ln.y + drawn, "the objective starts under the title's last line: " .. tostring(ob.y))
    stub.measure = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
