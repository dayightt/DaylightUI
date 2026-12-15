-- The options window's Home page: the dusk scene, its opening, the line to
-- type in and the list under it, the words to click and the three slabs.
local stub = require("stub")

local function run(dt, n)
    for _ = 1, n or 1 do
        stub.RunTimers()
        stub.Advance(dt)
        local d = DaylightUI.Motion.Driver()
        if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, dt) end
        local F = DaylightUI.Win.Feel
        local f = F and F.Driver and F.Driver()
        if f and f:GetScript("OnUpdate") then stub.RunOnUpdate(f, dt) end
    end
end

local function open(opts)
    local DUI = stub.Load(opts or { module = true })
    DUI.OptionsPanel.Show("home")
    return DUI, DUI.OptionsHome.Current(), DUI.OptionsPanel
end

local function settle() run(0.05, 40) end

-- x, y from the frame it hangs off (y down), and that frame.
local function spot(f)
    local _, to, _, x, y = f:GetPoint(1)
    return x, -y, to
end

local function typeIn(home, text)
    home.Focus()
    home.line:SetText(text)
end

local function sunY(home) return select(2, spot(home.sun)) end

T.test("home: the first screen holds the greeting, facts, line, six words and three slabs at the drawn spots", function()
    local DUI, home, P = open()
    T.truthy(home, "Home is on screen")
    settle()
    T.eq(home:GetWidth(), 840, "edge to edge: the content area at 1000 x 680")
    T.eq(select(4, home:GetPoint(1)), -P.CONTENT_LEFT, "stretched past the page's margin")
    local x, y = spot(home.lineHold)
    T.eq(x, 150); T.eq(y, 336)
    T.eq(home.lineHold:GetWidth(), 540); T.eq(home.lineHold:GetHeight(), 48)
    x, y = spot(home.plaque); T.eq(x, 38); T.eq(y, 34)
    T.eq(home.plaque:GetHeight(), 26)
    x, y = spot(home.words[1].box); T.eq(x, 36); T.eq(y, 70)
    x, y = spot(home.facts); T.eq(x, 39); T.eq(y, 130)
    T.eq(#home.chips, 6)
    local left, right = math.huge, 0
    for _, c in ipairs(home.chips) do
        local cx, cy = spot(c)
        T.eq(cy, 396, "one row")
        left, right = math.min(left, cx), math.max(right, cx + c:GetWidth())
    end
    T.truthy(math.abs((left + right) / 2 - 420) <= 1, "centered on the sun")
    local want = { { 22, 256 }, { 290, 262 }, { 564, 254 } }
    for i, s in ipairs(home.slabs) do
        local sx, sy = spot(s)
        T.eq(sx, want[i][1], "slab " .. i); T.eq(sy, 452); T.eq(s:GetWidth(), want[i][2]); T.eq(s:GetHeight(), 170)
    end
    local _, to, rel, cx, cy = home.close:GetPoint(1)
    T.eq(to, home); T.eq(rel, "TOPRIGHT"); T.eq(cx, -16); T.eq(cy, -18)
    T.eq(#home.quick, 5, "the five quick actions")
    T.falsy(P.ResetButton():IsVisible(), "no Reset page on Home")
    T.falsy(P.Header():IsVisible(), "no header on Home")
end)

T.test("home: the opening is the same on every open", function()
    local DUI, home, P = open()
    T.eq(home.t, 0, "starts from its first moment")
    T.truthy(sunY(home) > 268, "the sun is still under the horizon")
    run(0.05, 6)
    local t1, sun1, line1 = home.t, sunY(home), select(2, spot(home.lineHold))
    P.Frame():Hide()
    P.Show("home")
    T.eq(home.t, 0, "again from the start")
    run(0.05, 6)
    T.eq(home.t, t1); T.eq(sunY(home), sun1); T.eq(select(2, spot(home.lineHold)), line1)
    settle()
    T.eq(home.t, DUI.Options.HOME_OPEN)
    T.eq(sunY(home), 268 - DUI.OptionsHome.SUN_ART[4] * DUI.OptionsHome.SUN.w / DUI.OptionsHome.SUN_ART[5], "at rest")
end)

T.test("home: typing during the opening hurries it, never holds the letter back", function()
    local DUI, home = open()
    run(0.05, 2)
    T.truthy(home.t > 0.05 and home.t < 0.15, "0.1 s in, got " .. home.t)
    typeIn(home, "p")
    T.eq(home.line:GetText(), "p", "the letter is in")
    T.truthy(home.list:IsShown(), "the list is open at once")
    run(0.01, 15)
    T.eq(home.t, DUI.Options.HOME_OPEN, "landed within 0.15 s")
    T.falsy(home.Opening())
end)

T.test("home: a word clicked during the opening hurries it too", function()
    local DUI, home = open()
    run(0.05, 1)
    home.chips[1]:Click()
    run(0.01, 16)
    T.eq(home.t, DUI.Options.HOME_OPEN)
end)

T.test("home: with motion off, everything is in place on the first frame and the count shows its number", function()
    local DUI = stub.Load({ module = true })
    DUI.DB.General().motion = false
    DUI.OptionsPanel.Show("home")
    local home = DUI.OptionsHome.Current()
    T.eq(home.t, DUI.Options.HOME_OPEN)
    local on, all = DUI.OptionsHome.ModuleCount()
    T.eq(home.factBits.count:GetText(), string.format("%d / %d", on, all))
    T.eq(home.slabs[3]:GetAlpha(), 1)
    T.eq(select(2, spot(home.slabs[3])), 452)
end)

T.test("home: once settled nothing runs per frame, and leaving mid-opening stops its clock", function()
    local DUI, home, P = open()
    settle()
    T.falsy(home.Opening(), "its clock has ended")
    for _, k in ipairs({ home.list.key, home.list.hKey, home.key }) do T.falsy(DUI.Motion.Running(k)) end
    local f = EnumerateFrames()
    while f do
        local fn = rawget(f, "__scripts") and f.__scripts.OnUpdate
        if fn and f:IsVisible() then
            local src = debug.getinfo(fn, "S").short_src
            T.falsy(src:find("Home.lua", 1, true), "no Home driver: " .. src)
        end
        f = EnumerateFrames(f)
    end
    P.Frame():Hide()
    P.Show("home")
    run(0.05, 4)
    T.truthy(home.Opening(), "playing")
    P.Show("appearance")
    T.falsy(home.Opening(), "stopped on leaving")
    T.eq(home.t, DUI.Options.HOME_OPEN, "rests settled")
end)

T.test("home: a very long first and last name fits the greeting at any window size", function()
    local DUI = stub.Load({ module = true })
    local real = _G.UnitFullName
    _G.UnitFullName = function() return string.rep("Aelwyn", 4), string.rep("Moonshadow", 2) end
    local P = DUI.OptionsPanel
    for _, size in ipairs({ { 1000, 680 }, { 860, 560 } }) do
        P.Resize(size[1], size[2])
        P.Show("home")
        local home = DUI.OptionsHome.Current()
        home.Paint()
        settle()
        local last = home.words[home.nameIndex]
        local x = spot(last.box)
        local right = x + last.w
        T.truthy(right <= home:GetWidth() - 36, size[1] .. ": the name ends inside the page, got " .. right)
        T.truthy(right < home:GetWidth() - 16 - 16 or select(2, spot(last.box)) > 18 + 16, "never under the X")
        T.truthy(last.w > 0, "some of the name shows")
    end
    _G.UnitFullName = real
end)

T.test("home: draws and works with no module on and no shared profiles site", function()
    local DUI = stub.Load({})
    local P = DUI.OptionsPanel
    P.PROFILES_SITE = nil
    P.Show("home")
    local home = DUI.OptionsHome.Current()
    T.truthy(home and home:IsVisible())
    settle()
    home.browse:Click()
    typeIn(home, "scale")
    T.truthy(home.list:IsShown())
    T.eq(#stub.errors, 0, "nothing errors")
    stub.errors = {}
end)

T.test("home: on a controller the D-pad walks the line, the words, the quick actions and the buttons; A on the line types", function()
    local m = { calls = {} }
    function m:FrameShown() end
    function m:FrameHidden() end
    _G.GamepadMode = { FrameControlsManager = m }
    _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    local DUI, home = open()
    settle()
    local stops = home.PadStops()
    T.eq(#stops, 1 + 6 + 5 + 2 + 3)
    for i, b in ipairs(stops) do
        T.truthy(b:IsVisible() and b:IsMouseEnabled() and b:IsObjectType("Button"), "stop " .. i .. " is a shown button")
    end
    T.falsy(home.line:HasFocus(), "the line doesn't take the keyboard by itself")
    stops[1]:Click()
    T.truthy(home.line:HasFocus(), "A on the line gives it the keyboard")
    _G.GamepadMode, _G.InputUtil = nil, nil
end)

-- The visible height is the window's inside (the fake game sizes no frame
-- from its anchors), the scroll range what's past it.
local function view(P) return P.Frame():GetHeight() - 2 * P.OUTLINE end
local function range(P)
    return math.max(0, P.Scroll():GetScrollChild():GetHeight() - view(P))
end

T.test("home: at a small window, scale 0.7 and UI scale 0.64, nothing overlaps and the page scrolls to the slabs' end", function()
    local DUI = stub.Load({ module = true })
    stub.SetScreen(1280, 720, 0.64)
    local P = DUI.OptionsPanel
    P.SetScale(0.7)
    P.Resize(860, 560)
    P.Show("home")
    local home = DUI.OptionsHome.Current()
    settle()
    local w = home:GetWidth()
    T.eq(w, P.ContentWidth() + P.CONTENT_LEFT + P.CONTENT_RIGHT, "the content area's width")
    T.truthy(w < 720, "a small page: " .. w)
    local lx = spot(home.lineHold)
    T.truthy(lx >= 0 and lx + 540 <= w, "the line fits")
    local edge = 0
    for _, c in ipairs(home.chips) do
        local cx = spot(c)
        T.truthy(cx >= edge, "words don't overlap")
        edge = cx + c:GetWidth()
    end
    T.truthy(edge <= w, "the words fit")
    edge = 0
    for _, s in ipairs(home.slabs) do
        local sx = spot(s)
        T.truthy(sx >= edge, "slabs don't overlap")
        edge = sx + s:GetWidth()
    end
    T.truthy(edge <= w - 22 + 0.5, "the slabs fit")
    local slabEnd = select(2, spot(home.slabs[1])) + home.slabs[1]:GetHeight()
    T.truthy(range(P) + view(P) >= slabEnd, "scrolls down to the slabs' end")
end)

T.test("home: at the default size and larger the scene fills the content area exactly, no scrolling", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    for _, size in ipairs({ { 1000, 680 }, { 1400, 900 } }) do
        P.Resize(size[1], size[2])
        P.Show("home")
        local home = DUI.OptionsHome.Current()
        settle()
        T.eq(range(P), 0, size[1] .. ": no scroll range")
        T.eq(home:GetHeight(), view(P), size[1] .. ": the scene reaches the bottom")
    end
end)

T.test("home: Language and New options live on Appearance, nothing under the scene", function()
    local DUI, home, P = open()
    settle()
    local O = DUI.Options
    for _, g in ipairs(O.GetPage("home").groups) do
        T.falsy(g.label == "Language" or g.label == "New options", g.label .. " left Home")
    end
    T.isnil(home.below, "no line pointing below")
    local groups = O.GetPage("appearance").groups
    T.eq(groups[1].label, "Themes")
    T.eq(groups[2].label, "Language", "right after Themes")
    T.eq(groups[#groups].label, "New options", "last on the page")
    local hit
    for _, h in ipairs(O.Search("language")) do
        if h.item.label == "Daylight UI's language" then hit = h end
    end
    T.eq(hit.page.id, "appearance")
    T.eq(O.Path(hit), O.Path({ page = hit.page, group = hit.group, item = hit.item }))
    -- Reset page leaves them alone, as Home's did: neither has a key.
    DaylightUIDB.language, DaylightUIDB.newSince = "frFR", "2.0.0"
    O.ResetPage(O.GetPage("appearance"))
    T.eq(DaylightUIDB.language, "frFR"); T.eq(DaylightUIDB.newSince, "2.0.0")
    T.eq(#stub.errors, 0)
end)

T.test("home: a plugin's card on Home shows under the scene and the page scrolls to it", function()
    local DUI = stub.Load({ login = false, module = true })
    DUI:RegisterModule("MyHome", { label = "MyHome", defaults = { on = false } })
    stub.FireEvent("PLAYER_LOGIN")
    DUI.Fade.SkipIntro()
    T.truthy(DUI.API.For("MyHome").AddOptionsGroup("home", { label = "Extras", items = {
        { type = "toggle", key = "on", label = "Show extras", desc = "Shows them.", default = false } } }))
    local P = DUI.OptionsPanel
    P.Show("home")
    settle()
    local home = DUI.OptionsHome.Current()
    local card
    for _, c in ipairs(P.PageFrame().cards) do
        if c.group.label and c.group.label:find("Extras", 1, true) then card = c end
    end
    T.truthy(card and card:IsShown(), "the plugin's card")
    T.truthy(card.offsetY >= home:GetHeight(), "under the scene")
    T.truthy(range(P) > 0, "Home scrolls")
end)

local function oneHitQuery(DUI)
    for _, q in ipairs({ "daylight ui's language", "show new on options", "snap to other frames", "issue reporter" }) do
        if #DUI.Options.Search(q) == 1 then return q end
    end
end

T.test("home: the list with no hit, one hit and many", function()
    local DUI, home, P = open()
    settle()
    local list = home.list
    typeIn(home, "qqqzzz")
    T.eq(list.rows[1].name:GetText(), "No settings match.")
    T.falsy(list.rows[2] and list.rows[2]:IsShown())
    local one = oneHitQuery(DUI)
    T.truthy(one, "a query with one hit")
    typeIn(home, one)
    T.truthy(list.rows[1]:IsShown())
    T.truthy(list.rows[2].name:GetText():find("See the result", 1, true) or stub.Text(list.rows[2].name):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):find("See the result", 1, true))
    typeIn(home, "border")
    local n = #DUI.Options.Search("border")
    T.truthy(n >= 60, "many hits: " .. n)
    for i = 1, 7 do T.truthy(list.rows[i]:IsShown(), "row " .. i) end
    local all = (stub.Text(list.rows[8].name) or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    T.eq(all, string.format("See all %d results", n))
    run(0.05, 10)
    T.eq(list:GetHeight(), 252, "never taller, never scrolls")
    local asked
    local real = P.ShowResults
    P.ShowResults = function(q) asked = q end
    list.Pick(8)
    home.line:GetScript("OnEnterPressed")(home.line)
    T.eq(asked, "border", "opens the results with the same words")
    P.ShowResults = real
end)

T.test("home: the list is the options' own ranking and paths, the typed letters lit", function()
    local DUI, home = open({ module = true, infopanel = true })
    settle()
    for _, q in ipairs({ "fade", "party", "damage meter" }) do
        typeIn(home, q)
        local hits = DUI.Options.Rank(DUI.Options.Search(q), q)
        for i = 1, math.min(7, #hits) do
            local r = home.list.rows[i]
            local plain = r.name:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            T.eq(plain, DUI.Options.Text(hits[i].item.label), q .. " row " .. i)
            T.eq(r.path:GetText(), DUI.Options.Path(hits[i]), q .. " row " .. i .. " path")
        end
        T.eq(string.lower(DUI.Options.Text(hits[1].item.label)):sub(1, #q), q, q .. ": a name starting with it first")
        T.truthy(home.list.rows[1].name:GetText():find("|c", 1, true), "the typed letters are colored")
    end
end)

T.test("home: Escape clears the line, then leaves it, then the window's own Escape closes it", function()
    local DUI, home, P = open()
    settle()
    typeIn(home, "party")
    T.truthy(home.list.open)
    local esc = home.line:GetScript("OnEscapePressed")
    esc(home.line)
    T.eq(home.line:GetText(), "", "cleared")
    T.falsy(home.list.open, "the list closes")
    T.truthy(home.line:HasFocus(), "the line keeps the keyboard")
    esc(home.line)
    T.falsy(home.line:HasFocus(), "then leaves the line")
    T.truthy(P.IsShown(), "the window stays")
end)

T.test("home: an empty line shows no list; the words and slabs dim under the list and come back", function()
    local DUI, home = open()
    settle()
    home.Focus()
    T.falsy(home.list:IsShown(), "nothing on an empty line")
    typeIn(home, "party")
    run(0.05, 10)
    T.near(home.chipRow:GetAlpha(), 0.3, 0.01); T.near(home.slabRow:GetAlpha(), 0.3, 0.01)
    home.line:SetText("")
    run(0.05, 10)
    T.eq(home.chipRow:GetAlpha(), 1); T.eq(home.slabRow:GetAlpha(), 1)
    T.falsy(home.list:IsShown())
end)

T.test("home: a word click types it; Ctrl F gives the line the keyboard on Home only", function()
    local DUI, home, P = open()
    settle()
    home.chips[2]:Click()
    T.eq(home.line:GetText(), DUI.L["Party frames"])
    T.truthy(home.line:HasFocus()); T.truthy(home.list:IsShown())
    home.line:SetText("")
    home.line:ClearFocus()
    stub.ctrl = true
    T.eq(home.keys:GetScript("OnKeyDown") ~= nil, true)
    home.keys:GetScript("OnKeyDown")(home.keys, "F")
    stub.ctrl = false
    T.truthy(home.line:HasFocus(), "Ctrl F")
    home.line:ClearFocus()
    P.Show("appearance")
    T.eq(DUI.OptionsHome.Focus(), false, "not on another page")
end)

T.test("home: each quick action runs what its button runs", function()
    local DUI, home = open()
    settle()
    local q = {}
    for _, b in ipairs(home.quick) do q[b.item.label] = b end
    local was = DUI.testMode
    q["Preview frames"]:Click()
    T.eq(not not DUI.testMode, not was, "preview")
    DUI.SetTestMode(false)
    local reset = 0
    local realReset = DUI.Movers.ResetAll
    DUI.Movers.ResetAll = function() reset = reset + 1 end
    q["Reset all positions"]:Click()
    T.eq(reset, 0, "asks first")
    stub.Advance(0.5)
    q["Reset all positions"]:Click()
    T.eq(reset, 1, "then resets")
    DUI.Movers.ResetAll = realReset
    local setup, tour = 0, 0
    local realShow, realStart = DUI.Installer.Show, DUI.Tour and DUI.Tour.Start
    DUI.Installer.Show = function() setup = setup + 1 end
    if DUI.Tour then DUI.Tour.Start = function() tour = tour + 1 end end
    q["Take the tour"]:Click()
    T.eq(tour, 1, "the tour")
    q["Setup guide"]:Click()
    T.eq(setup, 1, "the setup guide")
    DUI.Installer.Show = realShow
    if DUI.Tour then DUI.Tour.Start = realStart end
    DUI.OptionsPanel.Show("home")
    q["Move frames"]:Click()
    T.truthy(DUI.Movers.unlocked, "unlocks")
    DUI.Movers.Lock()
end)

T.test("home: the support buttons and the profiles links open what they did", function()
    local DUI, home, P = open()
    settle()
    local got = {}
    for _, k in ipairs({ "ShowPatreon", "ShowKofi", "ShowProfilesSite" }) do
        local real = P[k]
        P[k] = function() got[k] = true end
        got["real" .. k] = real
    end
    home.vip:Click(); home.tip:Click(); home.browse:Click()
    T.truthy(got.ShowPatreon and got.ShowKofi and got.ShowProfilesSite)
    for _, k in ipairs({ "ShowPatreon", "ShowKofi", "ShowProfilesSite" }) do P[k] = got["real" .. k] end
    home.donors:Click()
    T.eq(P.Current(), P.DONATORS)
    P.Show("home")
    home.import:Click()
    T.eq(P.Current(), "profiles")
end)

T.test("home: drawn the same at any hour", function()
    local real = _G.date
    local skies, greet = {}, {}
    for _, hour in ipairs({ 6, 12, 20, 2 }) do
        _G.date = function(fmt) if fmt == "%H" then return string.format("%02d", hour) end return real(fmt) end
        local DUI, home = open()
        settle()
        skies[#skies + 1] = table.concat({ home.sky:GetTexture() or "", home.sky:GetWidth(), home.sky:GetHeight(),
            home.glow:GetAlpha(), sunY(home), #home.stars }, "|")
        greet[#greet + 1] = home.words[1].fs:GetText() .. " " .. home.words[2].fs:GetText()
    end
    _G.date = real
    for i = 2, #skies do T.eq(skies[i], skies[1], "one sky") end
    T.truthy(greet[1] ~= greet[3], "the greeting still follows the hour, as today")
end)

T.test("home: search and the rail's counts find each quick action by name, and open Home with it lit", function()
    local DUI, home, P = open()
    settle()
    local O = DUI.Options
    for _, name in ipairs({ "Preview frames", "Move frames", "Reset all positions", "Setup guide", "Take the tour" }) do
        local hit
        for _, h in ipairs(O.Search(name)) do
            if h.page.id == "home" and h.item.label == name then hit = h end
        end
        T.truthy(hit, name .. ": found on Home")
        T.truthy(O.CountMatches(O.GetPage("home"), name) >= 1, name .. ": counted on the rail")
        T.eq(O.Path(hit), "Home · Quick actions")
        P.Show("appearance")
        P.OpenResult("home", { hit.item.key })
        local h2 = DUI.OptionsHome.Current()
        T.truthy(h2, name .. ": Home opens")
        local lit
        for _, q in ipairs(h2.quick) do
            if q.item == hit.item then lit = q end
        end
        T.truthy(lit and lit.flash and lit.flash:IsShown(), name .. ": its quick action lights")
    end
    local pf = P.PageFrame()
    for _, card in ipairs(pf.cards) do
        T.falsy(card.group.label == "Quick actions" and card:IsShown(), "never drawn twice as a card")
    end
end)

T.test("home: each of the six words finds settings, and a click types it and opens the list", function()
    local DUI, home = open({ module = true, actionbars = true, infopanel = true })
    settle()
    for i, c in ipairs(home.chips) do
        T.truthy(#DUI.Options.Search(c.word) > 0, c.word .. ": has results")
        home.line:SetText("")
        c:Click()
        T.eq(home.line:GetText(), c.word)
        T.truthy(home.list.open, c.word .. ": the list opens")
        T.falsy(home.list.rows[1].empty, c.word .. ": a real match first")
    end
end)
