local stub = require("stub")
local BW = require("bossworld")

-- The boss timeline (BossTimeline.lua): the game's coming boss abilities on
-- Daylight UI's own track, in both directions, with the game's own put away.

local BT
local function login(opts)
    opts = opts or {}
    stub.Load({ game = opts.game or "retail", before = function() BW.Install(opts.world) end })
    stub.RunTimers()
    BT = DaylightUI.BossTimeline
    for k, v in pairs(opts.set or {}) do DaylightUI:Set("general", "bossTimeline." .. k, v) end
    stub.RunTimers()
    return BT.Live()
end
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function at(e) local _, _, p, x, y = e:GetPoint(1); return p, x, y end
local function alpha(r) return stub.Plain(r:GetAlpha()) end

T.test("boss timeline: icons slide to the bright end; under 5 seconds one lights up, grows and says its name", function()
    local v = login({ set = { dir = "horizontal" } })
    BW.Fight(true)
    local id = BW.Add{ name = "Shadow Crash", time = 20 }
    BW.Frames()
    local e = v.entries[id]
    T.truthy(v.frame:IsShown() and e:IsShown())
    T.eq(stub.Text(e.name), "Shadow Crash")
    local p, x = at(e)
    T.eq(p, "LEFT"); T.near(x, 600 * math.sqrt(20 / 45), 0.5)
    T.eq(e.secs:GetText(), "20")
    T.near(e.size, 26, 0.01); T.eq(alpha(e.glow), 0); T.eq(alpha(e.name), 0, "far off: no name")
    BW.Tick(10)
    local _, nearer = at(e)
    T.near(nearer, 600 * math.sqrt(10 / 45), 0.5)
    BW.Tick(7.6)
    T.near(e.size, 38, 0.1, "grown"); T.eq(alpha(e.glow), 1); T.eq(alpha(e.name), 1)
    T.eq(e.secs:GetText(), "2.4")
    BW.State(id, "Finished")
    T.isnil(v.entries[id])
    BW.Frames()
    T.falsy(e:IsShown(), "landed: flashed and gone")
    clean()
end)

T.test("boss timeline: untouched, it stands where the game's own does and lands at the bottom, also mid fight", function()
    local v = login()
    local function spot() local a, _, b, x, y = v.frame:GetPoint(1); return a, b, x, y end
    BW.Fight(true)
    local id = BW.Add{ name = "Void Rupture", time = 20 }
    BW.Frames()
    -- The game's preset: BOTTOMRIGHT on the screen's BOTTOM at -457, 336, its
    -- line in the middle of a 55 wide frame.
    local a, b, x, y = spot()
    T.eq(a, "BOTTOM"); T.eq(b, "BOTTOM"); T.near(x, -457 - 55 / 2, 0.6); T.eq(y, 336)
    T.truthy(v.frame:GetHeight() > v.frame:GetWidth(), "standing")
    T.eq((at(v.entries[id])), "BOTTOM", "falls to the bottom, like the game's")
    BW.Fight(false)
    -- Laid flat it goes to the top middle: there it would cover the player frame.
    DaylightUI:Set("general", "bossTimeline.dir", "horizontal")
    stub.RunTimers()
    a, b, x, y = spot()
    T.eq(a, "TOP"); T.eq(x, 0); T.eq(y, -110)
    -- A track the player moved stays put whichever way it's turned.
    DaylightUI.Movers.MoveTo(BT.KEY, 50, 60)
    local _, _, mx, my = spot()
    DaylightUI:Set("general", "bossTimeline.dir", "vertical")
    stub.RunTimers()
    a, b, x, y = spot()
    T.eq(b, "CENTER"); T.eq(x, mx); T.eq(y, my)
    clean()
end)

T.test("boss timeline: turned upright, everything sits right, names beside the icons", function()
    local v = login({ set = { dir = "vertical" } })
    BW.Fight(true)
    local id = BW.Add{ name = "Void Rupture", time = 20 }
    BW.Frames()
    local e = v.entries[id]
    T.near(v.frame:GetWidth(), 26, 0.1); T.near(v.frame:GetHeight(), 600, 0.1)
    local p, _, y = at(e)
    T.eq(p, "BOTTOM"); T.near(y, 600 * math.sqrt(20 / 45), 0.5)
    T.eq(alpha(e.name), 1, "upright: named all along")
    T.eq((e.name:GetPoint(1)), "RIGHT", "on the left of the icon")
    DaylightUI:Set("general", "bossTimeline.land", "end")
    DaylightUI:Set("general", "bossTimeline.nameSide", "right")
    p, _, y = at(e)
    T.eq(p, "TOP"); T.truthy(y < 0)
    T.eq((e.name:GetPoint(1)), "LEFT")
    DaylightUI:Set("general", "bossTimeline.dir", "horizontal")
    p = at(e)
    T.eq(p, "RIGHT", "flat, landing right")
    clean()
end)

T.test("boss timeline: pointing at an icon shows its spell, in a fight where it's hidden and on the samples", function()
    local v = login()
    BW.Fight(true)
    local id = BW.Add{ name = "Void Rupture", time = 20 }
    BW.Frames()
    local e = v.entries[id]
    T.truthy(issecretvalue(e.info.spellID), "hidden, like in a real fight")
    e:GetScript("OnEnter")(e)
    T.truthy(GameTooltip:IsShown()); T.eq(GameTooltip.spell, 1000 + id)
    T.eq(GameTooltip.ownAnchor, "ANCHOR_CURSOR_RIGHT", "at the mouse, like the game's")
    e:GetScript("OnLeave")(e)
    T.falsy(GameTooltip:IsShown())
    -- It lands under the mouse: the tooltip goes with it.
    e:GetScript("OnEnter")(e)
    BW.State(id, "Finished")
    T.falsy(GameTooltip:IsShown())
    BW.Fight(false)
    DaylightUI.SetTestSolo({ "bosstimeline" })
    BW.Frames()
    e = v.order[1]
    e:GetScript("OnEnter")(e)
    T.truthy(GameTooltip:IsShown(), "a sample answers too")
    e:GetScript("OnLeave")(e)
    DaylightUI:Set("general", "bossTimeline.tip", "off")
    e:GetScript("OnEnter")(e)
    T.falsy(GameTooltip:IsShown(), "switched off")
    DaylightUI.SetTestMode(false)
    clean()
end)

T.test("boss timeline: every setting of the game's track has a row", function()
    login()
    -- The game's own list (EditModeEncounterEventsSetting) and where each went.
    local OURS = { Orientation = "dir", IconDirection = "land", IconSize = "icon", Transparency = "alpha", Visibility = "show",
        TooltipAnchor = "tip", ShowSpellName = "names", ShowTimer = "seconds", BackgroundTransparency = "lane", FlipHorizontally = "nameSide",
        OverallSize = "wheel over its handle", ViewType = "bars layout, left out", Padding = "bars only", BarWidth = "bars only" }
    local f = io.open("tests/blizzard_retail/api/EditModeManagerConstantsDocumentation.lua")
    if not f then return end   -- the game's files are not fetched here
    local text = f:read("*a"); f:close()
    local body = assert(text:match('Name = "EditModeEncounterEventsSetting"(.-)\n\t\t},'))
    local n, page = 0, DaylightUI.Options.GetPage("bosstimeline")
    local rows = {}
    for _, g in ipairs(page.groups) do for _, i in ipairs(g.items) do rows[i.key] = true end end
    for name in body:gmatch('{ Name = "(%w+)"') do
        n = n + 1
        T.truthy(OURS[name], "a setting of the game's with no answer here: " .. name)
        if not OURS[name]:find(" ") then T.truthy(rows["bossTimeline." .. OURS[name]], name) end
    end
    T.truthy(n >= 10, "read the game's list")
end)

T.test("boss timeline: the game's own timeline and warnings are gone, and nothing is said twice", function()
    login()
    for _, n in ipairs({ "EncounterTimeline", "CriticalEncounterWarnings", "MediumEncounterWarnings", "MinorEncounterWarnings" }) do
        T.falsy(_G[n]:IsVisible(), n)
    end
    DaylightUI:Set("general", "bossTimeline.enabled", false)
    T.truthy(EncounterTimeline:IsVisible(), "ours off: the game's is back")
    T.falsy(CriticalEncounterWarnings:IsVisible(), "warnings are their own switch")
    BW.Fight(true)
    BW.Add{ name = "Shadow Crash", time = 20 }
    T.isnil(next(BT.Live().entries))
    BW.asked = 0
    BW.Add{ name = "Shadow Crash", time = 20 }
    T.eq(BW.asked, 0, "off: nothing asked")
    -- Turned on mid fight: what's already coming is there.
    DaylightUI:Set("general", "bossTimeline.enabled", true)
    T.eq(#BT.Live().order, 2)
    clean()
end)

T.test("boss timeline: paused, blocked and waiting abilities each say so, and a called off one slides away", function()
    local v = login()
    BW.Fight(true)
    local a, b, c = BW.Add{ name = "A", time = 20 }, BW.Add{ name = "B", time = 30 }, BW.Add{ name = "C", time = 1 }
    BW.State(a, "Paused")
    BW.Set(b, "blocked", true, "BLOCK_STATE_CHANGED")
    BW.Tick(2)
    T.eq(v.entries[a].status:GetText(), "Paused"); T.eq(alpha(v.entries[a].status), 1)
    T.eq(v.entries[a].secs:GetText(), "", "paused: no seconds")
    T.eq(v.entries[b].status:GetText(), "Blocked")
    T.eq(v.entries[c].status:GetText(), "Queued")
    BW.State(a, "Active")
    BW.Tick(1)
    T.eq(alpha(v.entries[a].status), 0); T.eq(v.entries[a].secs:GetText(), "19")
    -- A new phase calls everything off at once.
    local all = { v.entries[a], v.entries[b], v.entries[c] }
    for _, id in ipairs({ a, b, c }) do BW.State(id, "Canceled") end
    T.isnil(next(v.entries))
    BW.Frames()
    for _, e in ipairs(all) do T.falsy(e:IsShown()) end
    BW.Fight(false)
    BW.Frames()
    T.falsy(v.frame:IsShown(), "the fight is over")
    T.isnil(v.frame:GetScript("OnUpdate"), "nothing runs while nothing comes")
    clean()
end)

T.test("boss timeline: six abilities inside five seconds, the soonest on top and every name on its own row", function()
    local v = login({ set = { dir = "horizontal" } })
    BW.Fight(true)
    local ids = {}
    for i = 1, 6 do ids[i] = BW.Add{ name = "Spell " .. i, time = 1 + i * 0.6 } end
    BW.Frames()
    local seen = {}
    for i = 1, 6 do
        local e = v.entries[ids[i]]
        local _, x = at(e)
        local _, _, _, _, y = e.name:GetPoint(1)
        for _, o in ipairs(seen) do T.falsy(o.y == y and math.abs(o.x - x) < BT.NAME_ROOM, "names never meet") end
        seen[i] = { x = x, y = y }
        if i > 1 then T.truthy(v.entries[ids[i - 1]]:GetFrameLevel() > e:GetFrameLevel(), "the sooner one on top") end
    end
    clean()
end)

T.test("boss timeline: abilities past the track wait at its far end, and hidden ones only come when the game says", function()
    local v = login({ set = { dir = "horizontal" } })
    BW.Fight(true)
    local far, off = BW.Add{ name = "Late", time = 90 }, BW.Add{ name = "Off", time = 50, track = 4 }
    BW.Frames()
    local _, x = at(v.entries[far])
    T.truthy(x <= 600 and x > 560); T.near(alpha(v.entries[far].icon), 0.6, 1e-6)
    T.isnil(v.entries[off])
    BW.Set(off, "track", 2, "TRACK_CHANGED")
    T.truthy(v.entries[off])
    BW.Set(off, "track", 4, "TRACK_CHANGED")
    T.isnil(v.entries[off])
    clean()
end)

T.test("boss timeline: a reload mid fight, and times the game hides, still draw", function()
    login()
    BW.Fight(true)
    BW.Add{ name = "Shadow Crash", time = 20 }
    local v = BT.Live()
    v:Clear()
    BT.Refresh()
    DaylightUI:Set("general", "bossTimeline.enabled", false)
    DaylightUI:Set("general", "bossTimeline.enabled", true)
    T.eq(#v.order, 1)
    BW.hideTimes = true
    BW.Frames()
    local e = v.order[1]
    T.eq(stub.Text(e.secs), "20", "it still counts")
    BW.hideTimes = nil
    clean()
end)

T.test("boss timeline: whoever turned boss timelines off in the game never gets one, until they turn this on", function()
    local v = login({ world = { cvars = { encounterTimelineEnabled = "0" } } })
    BW.Fight(true)
    BW.Add{ name = "Shadow Crash", time = 20 }
    BW.Frames()
    T.falsy(v.frame:IsShown())
    BW.Fight(false)
    DaylightUI:Set("general", "bossTimeline.enabled", false)
    DaylightUI:Set("general", "bossTimeline.enabled", true)
    T.eq(BW.cvars.encounterTimelineEnabled, "1")
    clean()
end)

T.test("boss timeline: on Forever it's off, the game keeps its own, and a client without one has no page", function()
    local v = login({ game = "forever" })
    T.falsy(DaylightUI:Get("general", "bossTimeline.enabled"))
    T.falsy(DaylightUI:Get("general", "bossWarnings.enabled"))
    T.truthy(EncounterTimeline:IsVisible() and CriticalEncounterWarnings:IsVisible())
    T.falsy(v.frame:IsShown())
    T.truthy(DaylightUI.Options.GetPage("bosstimeline"))
    login({ game = "forever", world = { available = false } })
    T.isnil(BT.Live())
    T.isnil(DaylightUI.Options.GetPage("bosstimeline"))
    clean()
end)

T.test("boss timeline: test mode and unlock show samples, and a real fight gets the track back", function()
    local v = login()
    DaylightUI.SetTestSolo({ "bosstimeline" })
    BW.Frames()
    T.truthy(v.frame:IsShown()); T.eq(#v.order, 5)
    DaylightUI.SetTestMode(false)
    BW.Frames()
    T.falsy(v.frame:IsShown())
    DaylightUI.Movers.Unlock()
    T.eq(#v.order, 5)
    DaylightUI.Movers.Lock()
    BW.Fight(true)
    BW.Add{ name = "Shadow Crash", time = 20 }
    T.eq(#v.order, 1)
    clean()
end)

T.test("boss timeline: the options preview fits its strip both ways, and follows the settings", function()
    login({ set = { dir = "horizontal" } })
    local page = DaylightUI.Options.GetPage("bosstimeline")
    local s = page.sample(CreateFrame("Frame", nil, UIParent))
    s.Refresh(900, 170)
    T.eq(s.view.frame:GetWidth(), 600, "room enough: the real length")
    s.Refresh(400, 170)
    T.eq(s.view.frame:GetWidth(), 340)
    DaylightUI:Set("general", "bossTimeline.dir", "vertical")
    DaylightUI:Set("general", "bossTimeline.icon", 40)
    s.Refresh(400, 170)
    T.eq(s.view.frame:GetHeight(), 146)
    local n = 0
    for _, e in pairs(s.view.entries) do n = n + 1; T.truthy(e.size >= 40) end
    T.eq(n, 5)
    clean()
end)
