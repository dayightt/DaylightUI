local stub = require("stub")

-- Measures how much addon Lua runs on frames where nothing happens. Every module
-- is on and idle after login, then 2 s at 60 fps, solo and in a fight with a target.
-- Fails when:
--   * a new frame runs an OnUpdate while idle. Hide it when it has nothing to do,
--     or add it to DRIVERS with the reason.
--   * the Lua work per idle frame grows past BUDGET (counted in Lua
--     instructions, so the same on every PC).
--   * a ticker runs faster than the fade's 0.1 s.
-- After a real speed-up, lower BUDGET to the printed number plus some room.

-- Files allowed an idle OnUpdate, how many, and why it can't be an event.
local DRIVERS = {
    ["Windows/Follow.lua"] = { 1, "the game's windows parked under ours get no OnShow/OnHide: one IsShown each a frame" },
    ["DaylightUI_UnitFrames/UnitFrames.lua"] = { 3, "player power polls every frame (settled: power is the poll); the shared power glide; a frame's throttled poll (target of target or focus target: no events for those units, only while shown)" },
    ["DaylightUI_UnitFrames/Units.lua"] = { 1, "range: throttled to UF.RANGE_INTERVAL, the game sends no range event" },
    ["DaylightUI_ActionBars/Buttons.lua"] = { 1, "range on the buttons, only with a target, each Buttons.RANGE_EVERY" },
    ["DaylightUI_ActionBars/Skin.lua"] = { 1, "button range and usable tint, throttled in Skin.Tick" },
    ["DaylightUI_Buffs/Bar.lua"] = { 2, "hover (throttled, the client's aura buttons take no OnEnter of ours); weapon enchant countdown (throttled)" },
    ["DaylightUI_Tooltip/Tooltip.lua"] = { 1, "keeps the tooltip on the cursor while it fades (once a frame, skipped when the game's own update ran)" },
    ["DaylightUI_Chat/Chat.lua"] = { 1, "chat's line fade steps, a full look each Chat.WATCH" },
    ["DaylightUI_InfoPanel/Panel.lua"] = { 1, "hover over the panel's parts, each Panel.HOVER_EVERY" },
    ["Options/Widgets.lua"] = { 1, "a shown list's scroll bar: a look each poll (hover, a new range)" },
}
-- Lua instructions per idle frame, about 20% over the last measure (solo 820, fight 2230).
local BUDGET = { solo = 1000, fight = 2700 }
local FASTEST_TICKER = 0.1

local ALL = { module = true, actionbars = true, buffs = true, skins = true, bags = true, nameplates = true,
              tooltip = true, procs = true, qol = true, auctionhouse = true, chat = true, infopanel = true, quests = true }

-- Frames whose OnUpdate runs in game now: shown, all parents shown.
local function drivers()
    local out = {}
    local f = EnumerateFrames()
    while f do
        local fn = rawget(f, "__scripts") and f.__scripts.OnUpdate
        if fn and f:IsVisible() then
            local info = debug.getinfo(fn, "S")
            out[#out + 1] = { f = f, fn = fn, src = info.short_src:gsub("\\", "/"):gsub("^%./", ""), line = info.linedefined }
        end
        f = EnumerateFrames(f)
    end
    return out
end

-- Runs n frames; returns the Lua instructions per frame our drivers ran.
local function frames(n, dt, count)
    local list = drivers()
    local ran = 0
    if count then debug.sethook(function() ran = ran + 1 end, "", 10) end
    for _ = 1, n do
        stub.Advance(dt)
        for _, d in ipairs(list) do
            if d.f.__scripts.OnUpdate == d.fn then d.fn(d.f, dt) end
        end
    end
    if count then debug.sethook() end
    return ran * 10 / n
end

local function settle()
    -- The client's unit watch always runs. A frame whose unit doesn't exist
    -- (no focus, no target of target) is hidden and its poll stops.
    stub.UnitWatch()
    for _ = 1, 5 do stub.RunTimers(); stub.RunTickers() end
    frames(180, 1 / 60)   -- 3 s, long enough for every fade, glide and login move to end
    stub.RunTimers()
end

local function check(scene)
    local by, problems = {}, {}
    for _, d in ipairs(drivers()) do
        by[d.src] = by[d.src] or {}
        table.insert(by[d.src], d.line)
    end
    for src, lines in pairs(by) do
        local ok = DRIVERS[src]
        if not ok or #lines > ok[1] then
            table.sort(lines)
            problems[#problems + 1] = string.format("%s: %d idle OnUpdate (line %s), allowed %d",
                src, #lines, table.concat(lines, ", "), ok and ok[1] or 0)
        end
    end
    table.sort(problems)
    T.eq(#problems, 0, scene .. ": runs every frame while nothing happens (hide its frame when idle, or add it"
        .. " to DRIVERS with why):\n  " .. table.concat(problems, "\n  "))
    -- Interpreter only, since compiled code skips the count hook. Keeps the number stable.
    if jit then jit.off(); jit.flush() end
    local work = frames(120, 1 / 60, true)
    if jit then jit.on() end
    print(string.format("  (%s: %d Lua instructions per idle frame, budget %d)", scene, work, BUDGET[scene]))
    T.truthy(work <= BUDGET[scene], string.format("%s: %d Lua instructions per idle frame, budget %d: something"
        .. " new runs every frame (a lower number from a real speed-up: lower BUDGET)", scene, work, BUDGET[scene]))
end

T.test("idle, solo: no new per-frame work, within the budget", function()
    stub.Load(ALL)
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    settle()
    check("solo")
end)

T.test("idle in a fight with a target: no new per-frame work, within the budget", function()
    stub.Load(ALL)
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    settle()
    stub.SetUnits({ target = { name = "Defias Thug", health = 800, maxHealth = 1000, reaction = 2, level = 20 } })
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    stub.EnterCombat()
    settle()
    check("fight")
end)

T.test("idle in a fight with meter windows out: no new per-frame work, within the budget", function()
    local DUI = stub.Load(ALL)
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    DUI:Set("InfoPanel", "meter.enabled", true)
    local W = stub.infopanel.Windows
    W.Add("healing")
    W.Add("threat")
    W.Add("summary")
    settle()
    stub.SetGroup(true)
    stub.SetUnits({ target = { name = "Defias Thug", health = 800, maxHealth = 1000, reaction = 2, level = 20 } })
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    stub.EnterCombat()
    settle()
    check("fight")
    stub.SetGroup(false)
end)

-- A whisper lights the group finder's Whispers tab for about 2 s. Before any whisper
-- and once the light has faded, it leaves nothing running.
T.test("idle: the Whispers tab's glow costs nothing when no whisper comes", function()
    local LW = require("lfgworld")
    -- The core alone, where the group finder lives: with the Chat module a whisper is
    -- also one more chat line, whose fade is the chat's own cost.
    local DUI = stub.Load({ before = LW.world() })
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    LW.Toggle(4)
    settle()
    local f = DUI.Lfg.Window.frame
    T.truthy(f, "the group finder is built")
    local tab
    for _, t in ipairs(f.tabs) do if t.id == "whispers" then tab = t end end
    T.falsy(tab.glow, "nothing made before a whisper")
    local function counted()
        local n = {}
        for _, d in ipairs(drivers()) do n[#n + 1] = d.src .. ":" .. d.line end
        table.sort(n)
        return table.concat(n, ", ")
    end
    if jit then jit.off(); jit.flush() end
    local quiet, before = frames(120, 1 / 60, true), counted()
    stub.FireEvent("CHAT_MSG_WHISPER", "lfm?", "Gorrak Stonefist", "", "", "Gorrak Stonefist", "", 0, 0, "", 0, 1, "")
    T.truthy(tab.glow and tab.glow:IsShown(), "the whisper lights the tab")
    settle()   -- it rises, then rests on a timer
    settle()   -- and fades
    T.falsy(tab.glow:IsShown(), "faded out and hidden")
    local after, now = frames(120, 1 / 60, true), counted()
    if jit then jit.on() end
    T.eq(now, before, "no frame left running after the glow")
    T.truthy(after <= quiet * 1.05 + 20, string.format("idle work after the glow %d, before %d", after, quiet))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("no ticker runs faster than the fade's 0.1 s", function()
    stub.Load(ALL)
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    settle()
    local fast = {}
    for _, t in ipairs(stub.tickers) do
        if not t.cancelled and type(t.interval) == "number" and t.interval < FASTEST_TICKER then
            local info = debug.getinfo(t.fn, "S")
            fast[#fast + 1] = info.short_src .. ":" .. info.linedefined .. " every " .. t.interval .. " s"
        end
    end
    T.eq(#fast, 0, "tickers faster than " .. FASTEST_TICKER .. " s:\n  " .. table.concat(fast, "\n  "))
    T.truthy(#stub.tickers > 0, "no tickers at all: the check went hollow")
end)

-- Lua instructions one call of fn runs, averaged over a few calls.
local function workOf(fn)
    if jit then jit.off(); jit.flush() end
    local ran = 0
    debug.sethook(function() ran = ran + 1 end, "", 10)
    for _ = 1, 5 do fn() end
    debug.sethook()
    if jit then jit.on() end
    return ran * 10 / 5
end

-- The fade ticker runs ten times a second for every area, so at rest it should
-- cost little: an area's settings only change when the player changes them.
-- It was about 17,900 instructions a tick before the settings were kept between changes.
local FADE_TICK_BUDGET = 8500

T.test("idle: the fade ticker's work per tick stays within its budget", function()
    local DUI = stub.Load(ALL)
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    settle()
    local work = workOf(DUI.Fade.Step)
    print(string.format("  (fade tick: %d Lua instructions, budget %d)", work, FADE_TICK_BUDGET))
    T.truthy(work > 0, "the fade tick ran nothing: the check went hollow")
    T.truthy(work <= FADE_TICK_BUDGET, string.format("fade tick: %d Lua instructions, budget %d", work, FADE_TICK_BUDGET))
end)

-- Fade groups add a check per member before the goals. Twelve areas faded at
-- rest cost the same whether each fades on its own or they sit in three
-- groups of four: the group pass reuses its answers for the goals.
local GROUP_EXTRA = 0.1 -- what three groups may add on top, as a share
T.test("idle: three faded fade groups of four cost about what the same twelve areas faded alone do", function()
    local DUI = stub.Load(ALL)
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    local list = DUI.Fade.Areas()
    T.truthy(#list >= 12, "fewer than 12 fade areas: the check went hollow")
    local fade = { mode = "always", alpha = 0, delay = 0, mouseover = true, opacity = 1 }
    for i = 1, 12 do
        local a = list[i]
        for k, v in pairs(fade) do DUI:Set(a.scope, a.path .. "." .. k, v) end
    end
    stub.Advance(1)
    settle()
    local alone = workOf(DUI.Fade.Step)
    local gs = {}
    for g = 1, 3 do
        local members = {}
        for i = 1, 4 do local a = list[(g - 1) * 4 + i]; members[a.scope .. ":" .. a.path] = true end
        local f = {}
        for k, v in pairs(fade) do f[k] = v end
        gs[g] = { id = g, name = "G" .. g, members = members, fade = f }
    end
    DUI:Set("general", "fadeGroups", gs)
    stub.Advance(1)
    settle()
    local grouped = workOf(DUI.Fade.Step)
    print(string.format("  (fade tick, 12 faded: alone %d, in groups %d Lua instructions)", alone, grouped))
    T.truthy(grouped <= alone * (1 + GROUP_EXTRA),
        string.format("groups cost %d Lua instructions a tick, the same areas alone %d", grouped, alone))
end)

-- The minimap's addon drawer and its dressed buttons only matter while the mouse is
-- near the map. With it away and nothing open, each tick asks only whether the mouse
-- is on the map: no look at the corner button, no repaint of the dressed buttons.
T.test("idle, mouse away from the map: the drawer and map buttons only ask about the map", function()
    local PW = require("panelworld")
    local all = {}
    for k, v in pairs(ALL) do all[k] = v end
    all.before = PW.world
    stub.Load(all)
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    settle()
    local IP = stub.infopanel
    local Drawer, Map, area = IP.Drawer, IP.Minimap, IP.Panel.mapArea
    local g = Drawer.glyph
    local cal = Map.Dressed(GameTimeFrame)
    T.truthy(g, "the drawer was built")
    T.truthy(cal, "the map's calendar button was dressed: the check went hollow")
    Drawer.Watch(); Map.WatchButtons()

    local looks, paints = 0, 0
    local glyphOver, paint = g.IsMouseOver, Map.PaintButton
    rawset(g, "IsMouseOver", function(self) looks = looks + 1; return glyphOver(self) end)
    Map.PaintButton = function(d) paints = paints + 1; return paint(d) end
    for _ = 1, 10 do Drawer.Watch(); Map.WatchButtons() end
    T.eq(looks, 0, "the drawer's corner button was asked about the mouse while the mouse was away")
    T.eq(paints, 0, "the map's buttons were repainted while the mouse was away")

    -- The mouse coming onto the map still brings both up, and leaving lets them go.
    stub.MouseEnter(area)
    Drawer.Watch(); Map.WatchButtons()
    T.eq(g.goal, 1, "the drawer's corner button shows with the mouse on the map")
    T.eq(cal.goal, 1, "the calendar shows with the mouse on the map")
    stub.MouseLeave(area)
    Drawer.Watch(); Map.WatchButtons()
    T.eq(g.goal, 0, "the corner button goes once the mouse leaves")
    T.eq(cal.goal, 0, "the calendar goes once the mouse leaves")
    rawset(g, "IsMouseOver", nil)
    Map.PaintButton = paint
end)

-- Skipping work at rest must never make anything react later.
for _, game in ipairs({ "forever", "retail" }) do
    T.test("a parked game window that opens is seen on that same frame (" .. game .. ")", function()
        local DUI = stub.Load({ game = game == "retail" and "retail" or nil })
        stub.FireEvent("PLAYER_ENTERING_WORLD")
        local Follow = DUI.Win.Followers
        local seen = {}
        local game1 = CreateFrame("Frame", "LagParkedWindow", UIParent)
        game1:Hide()
        local def = DUI.Win.Follow({ key = "lagtest", frames = { lagtest = function() return game1 end },
            changed = function(_, shown) seen[#seen + 1] = shown end })
        stub.RunTimers()
        local step = Follow.watcher:GetScript("OnUpdate")
        for _ = 1, 30 do step(Follow.watcher, 1 / 160) end
        T.truthy(Follow.Parked(def, "lagtest"), "parked")
        T.eq(#seen, 0, "nothing to say while it is closed")
        game1:Show()
        step(Follow.watcher, 1 / 160)
        T.eq(seen[1], true, "open: told on the very next frame")
        game1:Hide()
        step(Follow.watcher, 1 / 160)
        T.eq(seen[2], false, "closed: told on the very next frame")
        -- Handed to the game and closed again: parked again shortly after.
        T.truthy(Follow.Hand(def, "lagtest"), "handed over")
        for _ = 1, 20 do step(Follow.watcher, 1 / 160) end
        stub.RunTimers()
        T.truthy(Follow.Parked(def, "lagtest"), "parked again once it is closed")
    end)
end

T.test("a fade picked for an area at rest starts on the next check", function()
    local DUI = stub.Load(ALL)
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    settle()
    local f = CreateFrame("Frame", nil, UIParent)
    DUI:Set("ActionBars", "bars.main.fade.mode", "never")
    DUI.Fade.Register({ key = "Lag.area", scope = "ActionBars", path = "bars.main.fade", frames = function() return { f } end })
    for _ = 1, 30 do stub.Advance(0.1); DUI.Fade.Step(); DUI.Fade.Animate(0.1) end
    T.eq(f:GetAlpha(), 1, "at rest, shown")
    for k, v in pairs({ mode = "always", alpha = 0.2, delay = 0, mouseover = false }) do
        DUI:Set("ActionBars", "bars.main.fade." .. k, v)
    end
    stub.Advance(0.1)
    DUI.Fade.Step()
    DUI.Fade.Animate(0.1)
    T.truthy(f:GetAlpha() < 1, "already on its way out")
end)

T.test("a chat tab that starts pulsing pulses on the next frame", function()
    stub.Load(ALL)
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    settle()
    local ns = stub.chatModule
    local b
    for _, l in pairs(ns.Box.Labels()) do if not l.picked then b = b or l end end
    if not b then for _, l in pairs(ns.Box.Labels()) do b = l; l.picked = false; break end end
    T.truthy(b, "a tab to light: the check went hollow")
    b:Show()
    b.hover = false
    ns.Feel.Step(1 / 60)
    ns.Feel.Step(1 / 60)
    T.falsy(ns.Feel.pulsing, "nothing pulses, nothing is looked at")
    ns.Box.Alert(b, true)
    local painted = 0
    local set = b.text.SetTextColor
    b.text.SetTextColor = function(...) painted = painted + 1; return set(...) end
    ns.Feel.Step(1 / 60)
    ns.Feel.Step(1 / 60)
    T.truthy(painted >= 2, "painted every frame while it pulses")
    ns.Box.Alert(b, false)
    ns.Feel.Step(1 / 60)
    T.falsy(ns.Feel.pulsing, "read: it rests again")
end)
