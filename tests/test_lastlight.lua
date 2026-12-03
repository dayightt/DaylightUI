local stub = require("stub")

-- Last light (QoL/LastLight.lua): dying closes a warm shade in around you, a
-- pool of light breathes there, motes drift up and the bars fade out. Coming
-- back to life opens it again with a ring of light. A title plays at each.

local area

-- Where the zone title reads from, for the test that holds it back.
local where = { zone = "Elwynn Forest", sub = "Goldshire" }

local function login(before)
    where.zone, where.sub = "Elwynn Forest", "Goldshire"
    stub.Load({ qol = true, before = function()
        local zf = CreateFrame("Frame", "ZoneTextFrame", UIParent)
        local sf = CreateFrame("Frame", "SubZoneTextFrame", UIParent)
        _G.ZoneTextString = zf:CreateFontString("ZoneTextString")
        _G.PVPInfoTextString = zf:CreateFontString("PVPInfoTextString")
        _G.SubZoneTextString = sf:CreateFontString("SubZoneTextString")
        _G.PVPArenaTextString = sf:CreateFontString("PVPArenaTextString")
        _G.GetZoneText = function() return where.zone end
        _G.GetSubZoneText = function() return where.sub end
        _G.C_PvP = _G.C_PvP or {}
        _G.C_PvP.GetZonePVPInfo = function() return nil end
        stub.SetUnits({ player = { name = "Daylight", class = "WARRIOR", isPlayer = true, health = 100, maxHealth = 100 } })
        if before then before() end
    end })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    -- A stand-in action bar area, to see the hush reach a real fade area.
    area = CreateFrame("Frame", nil, UIParent)
    area:Show()
    function area:IsMouseOver() return false end
    DaylightUI.DB.General().lastTestFade = { mode = "never" }
    DaylightUI.Fade.Register{ key = "ActionBars.lastTest", scope = "general", path = "lastTestFade",
        frames = function() return { area } end }
    return stub.qol.LastLight
end

local function frame() return _G.DaylightUILastLight end
local function title() return _G.DaylightUILastLightTitle end

-- Runs secs worth of frames on the scene's driver, the fade engine and Motion.
local function play(secs)
    local F = DaylightUI.Fade
    local n = math.max(1, math.floor(secs * 30 + 0.5))
    for i = 1, n do
        local f = frame()
        if f and f:IsShown() and f:GetScript("OnUpdate") then stub.RunOnUpdate(f, secs / n) end
        if i % 3 == 0 then F.Step() end
        stub.RunOnUpdate(F.driver, secs / n)
        local d = DaylightUI.Motion.Driver()
        if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, secs / n) end
        stub.Advance(secs / n)
    end
end

local function die(ghost)
    stub.units.player.dead = not ghost
    stub.units.player.ghost = ghost == true
    stub.FireEvent("PLAYER_DEAD")
end

local function live()
    stub.units.player.dead, stub.units.player.ghost = false, false
    stub.FireEvent("PLAYER_ALIVE")
    stub.FireEvent("PLAYER_UNGHOST")
end

local function motesShown(f)
    local n = 0
    for _, m in ipairs(f.motes) do if m.tex:IsShown() then n = n + 1 end end
    return n
end

----------------------------------------------------------------------------
-- The light
----------------------------------------------------------------------------

T.test("last light: dying closes the light in around you and the bars fade out", function()
    local LL = login()
    T.falsy(frame() and frame():IsShown(), "nothing while alive")
    die()
    local f = frame()
    T.truthy(f and f:IsShown(), "shown when you die")
    T.eq(LL.state, "dead")
    T.eq(f:GetFrameStrata(), "BACKGROUND", "under every frame: it darkens the world, not the UI")
    T.falsy(f:IsMouseEnabled(), "takes no clicks: the game's Release Spirit stays usable")
    T.truthy(DaylightUI.Fade.Hushed(), "the bars and unit frames are hushed at once")
    play(0.5)
    T.truthy(LL.light.level > 0.05 and LL.light.level < 0.9, "the light is closing in, not jumped: " .. LL.light.level)
    T.truthy(area:GetAlpha() > 0.3, "the bars leave slowly, not in a blink")
    play(2)
    T.near(LL.light.level, 1, 0.001, "closed in after the fall")
    T.near(LL.light.dark, LL.RIM, 0.001, "the rim at its full darkness")
    local W = UIParent:GetWidth()
    local r = f.vignette:GetWidth() / 2
    T.near(r, W * LL.TIGHT, 8, "the light's edge sits at its dead size")
    T.near(f.vignette:GetAlpha(), LL.RIM, 0.01)
    T.truthy(f.pool:GetAlpha() > 0.1, "the pool of light glows")
    play(0.5)
    T.eq(area:GetAlpha(), 0, "the bars are gone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("last light: the shade covers the screen around the light, in one warm color", function()
    local LL = login()
    die()
    play(3)
    local f = frame()
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    -- The light's middle: the screen's middle, BELOW the screen's height lower.
    local p, rel, relP, x, y = f.vignette:GetPoint(1)
    T.eq(p, "CENTER")
    T.eq(relP, "CENTER")
    T.near(x, 0, 0.01)
    T.near(y, -H * LL.BELOW, 0.5)
    local r, g, b = f.vignette:GetVertexColor()
    T.rgb({ r, g, b }, LL.SHADE, "warm near-black")
    -- The plain fills cover what the round art doesn't reach (the art's
    -- bottom edge is off the screen while dead, so that one has nothing to fill).
    local r = f.vignette:GetWidth() / 2
    local want = { top = H / 2 + LL.BELOW * H - r, bottom = H / 2 - LL.BELOW * H - r, left = W / 2 - r, right = W / 2 - r }
    for side, size in pairs(want) do
        local x = f.sides[side]
        T.eq(x:IsShown(), size >= 1, side .. " shown only where the art ends inside the screen")
        T.near(x:GetAlpha(), f.vignette:GetAlpha(), 0.001, side .. " as dark as the rim")
    end
    if want.top >= 1 then T.near(f.sides.top:GetHeight(), want.top, 0.5, "top fill reaches the art") end
    T.near(f.sides.left:GetWidth(), want.left, 0.5, "left fill reaches the art")
    T.near(f.sides.left:GetHeight(), H - math.max(0, want.top) - math.max(0, want.bottom), 0.5, "the side fills sit between the top and bottom ones: no doubled dark corners")
end)

T.test("last light: motes rise while you are dead, none after", function()
    local LL = login()
    die()
    local f = frame()
    play(0.3)
    T.eq(motesShown(f), 0, "the motes wait for the light to close a little")
    play(4)
    T.truthy(motesShown(f) >= 5, "motes drift up: " .. motesShown(f))
    -- Each one rises from near the middle.
    local W = UIParent:GetWidth()
    for _, m in ipairs(f.motes) do
        if m.tex:IsShown() then
            T.truthy(math.abs(m.x - W / 2) <= W * LL.MOTE_SPREAD + LL.SWAY + 1, "born near the middle")
            local w = m.tex:GetWidth()
            T.truthy(w >= 2 and w <= 6, "2 to 6 px: " .. w)
        end
    end
    live()
    play(0.1)
    local left = motesShown(f)
    play(9)
    T.eq(motesShown(f), 0, "none after: the ones up finish and no new ones come")
    T.truthy(left > 0, "the ones up weren't cut off at once")
end)

T.test("last light: the pool of light breathes and never pulses in step", function()
    local LL = login()
    die()
    play(3)
    local f = frame()
    local sizes, alphas = {}, {}
    for i = 1, 300 do
        play(1 / 15)
        sizes[i] = f.vignette:GetWidth()
        alphas[i] = f.pool:GetAlpha()
    end
    local function range(t)
        local lo, hi, at = math.huge, -math.huge, 1
        for i, v in ipairs(t) do
            if v < lo then lo = v end
            if v > hi then hi, at = v, i end
        end
        return hi - lo, at
    end
    local sr, sAt = range(sizes)
    local ar, aAt = range(alphas)
    T.truthy(sr > 1.5 and sr < 2 * 6, "the light's edge breathes a few px: " .. sr)
    T.truthy(ar > 0.003, "the pool breathes too")
    T.truthy(sAt ~= aAt, "the edge and the pool don't peak together")
    -- Never in step: no single period repeats (the same size a second later
    -- every time would be one steady pulse).
    local same = 0
    for i = 1, 285 do if math.abs(sizes[i] - sizes[i + 15]) < 0.2 then same = same + 1 end end
    T.truthy(same < 200, "not one steady beat")
    T.eq(LL.state, "dead")
end)

T.test("last light: motion off: every part stands at its end state", function()
    local LL = login()
    DaylightUI.DB.General().motion = false
    die()
    local f = frame()
    play(1 / 30)
    T.near(LL.light.level, 1, 0.001, "the light closed at once")
    T.near(f.vignette:GetWidth() / 2, UIParent:GetWidth() * LL.TIGHT, 0.5, "and holds still: no breathing")
    play(3)
    T.eq(motesShown(f), 0, "no motes")
    T.near(f.vignette:GetWidth() / 2, UIParent:GetWidth() * LL.TIGHT, 0.5, "still not breathing")
    -- The title shows with no fade.
    local t = title()
    stub.Advance(0)
    T.truthy(t and t:IsShown() and t:GetAlpha() == 1, "the title stands")
    play(LL.T1_OUT)
    T.falsy(t:IsShown(), "and goes with no fade")
    live()
    play(1 / 30)
    T.eq(LL.light.level, 0, "opened at once")
    T.falsy(f.ring:IsShown(), "no ring")
    play(LL.T2_IN)
    T.truthy(t:IsShown() and t:GetAlpha() == 1, "the return's title stands at its time, no fade")
    play(LL.T2_HOLD)
    T.falsy(t:IsShown())
    T.falsy(f:IsShown(), "all gone")
end)

----------------------------------------------------------------------------
-- The return and the titles
----------------------------------------------------------------------------

T.test("last light: coming back opens it with a ring and the bars return", function()
    local LL = login()
    die()
    play(3)
    local f = frame()
    live()
    T.eq(LL.state, "alive")
    T.falsy(DaylightUI.Fade.Hushed(), "the hush lifts at once")
    play(LL.RETURN / 2)
    local W = UIParent:GetWidth()
    T.truthy(f.ring:IsShown(), "a ring of light")
    local rr = f.ring:GetWidth() / 2
    T.truthy(rr > W * LL.RING * 0.3 and rr < W * LL.RING, "growing outward: " .. rr)
    T.truthy(f.ring:GetAlpha() > 0.1 and f.ring:GetAlpha() < 0.9, "fading as it grows")
    T.truthy(f.pool:GetAlpha() > 0.3, "the pool flashes halfway")
    T.truthy(LL.light.level > 0.1 and LL.light.level < 0.9, "the light opening")
    T.truthy(area:GetAlpha() > 0.1, "the bars easing back")
    play(LL.RETURN)
    T.eq(LL.light.level, 0)
    T.falsy(f.ring:IsShown(), "the ring has gone")
    T.truthy(area:GetAlpha() > 0.9, "the bars are back")
    play(8)
    T.falsy(f:IsShown(), "the scene hides when the last mote is done (no work while alive)")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("last light: the return's ring is the player's accent, read when it plays", function()
    local LL = login()
    local Style = DaylightUI.Style
    DaylightUI.DB.General().accent = "daylight"
    die()
    play(3)
    live()
    play(0.3)
    local f = frame()
    local r, g, b = f.ring:GetVertexColor()
    local ar, ag, ab = Style.Accent()
    T.rgb({ r, g, b }, { ar, ag, ab }, "one accent color")
    -- A gradient accent: the ring wears its two ends across.
    DaylightUI.DB.General().accent = "classGradient"
    play(3)
    die()
    play(3)
    live()
    play(0.3)
    local a = Style.AccentPair()
    if a then T.truthy(f.ring.__gradient ~= nil, "a gradient accent paints a gradient") end
end)

T.test("last light: the first title comes after the fall starts and is gone before the run", function()
    local LL = login()
    die()
    local t = title()
    play(0.5)
    T.truthy(not t or not t:IsShown() or t:GetAlpha() == 0, "not yet")
    play(1.0)
    T.truthy(t:IsShown() and t:GetAlpha() > 0.2, "it comes in after the fall starts")
    local plain = tostring(t.label:GetText()):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    T.eq(plain, DaylightUI.Style.Upper(DaylightUI.L["You have fallen"]), "the small label, in accent letters")
    T.eq(t.name:GetText(), DaylightUI.L["Rest a moment"])
    T.truthy(t.line.left:GetWidth() > 10, "the line grows from the middle")
    play(1.5)
    T.near(t:GetAlpha(), 1, 0.01, "held")
    T.near(t.line.left:GetWidth() * 2, LL.LINE_WIDTH, 1, "the line at its full width")
    play(1.6)
    T.falsy(t:IsShown(), "gone by 4.6 s: before you'd release and run")
    T.falsy(t:IsMouseEnabled(), "takes no clicks")
end)

T.test("last light: the return's title holds two seconds", function()
    local LL = login()
    die()
    play(6)
    live()
    local t = title()
    play(0.2)
    T.truthy(not t:IsShown() or t:GetAlpha() == 0, "waits for the ring")
    play(0.9)
    T.truthy(t:IsShown() and t:GetAlpha() > 0.9, "in")
    T.eq(t.name:GetText(), DaylightUI.L["Welcome back"])
    play(0.8)
    T.truthy(t:IsShown() and t:GetAlpha() > 0.9, "still held at 1.9 s")
    play(0.9)
    T.falsy(t:IsShown(), "gone after its fade")
end)

T.test("last light: the zone title waits for a death title", function()
    local LL = login()
    die()
    play(1.5)
    T.truthy(LL.Showing(), "the death title is up")
    where.zone = "Duskwood"
    stub.FireEvent("ZONE_CHANGED_NEW_AREA")
    local z = _G.DaylightUIZoneTitle
    T.falsy(z and z:IsShown(), "the zone title waits")
    play(4)
    T.falsy(LL.Showing())
    z = _G.DaylightUIZoneTitle
    T.truthy(z and z:IsShown(), "then it plays")
end)

T.test("last light: a level-up stops a death title", function()
    local LL = login()
    die()
    play(1.5)
    T.truthy(LL.Showing())
    stub.FireEvent("PLAYER_LEVEL_UP", 11, 18, 15, 1, 0, 2, 0, 1, 0)
    play(1 / 30)
    T.falsy(LL.Showing(), "the death title steps aside")
    T.eq(LL.state, "dead", "the light stays")
end)

T.test("last light: the titles have an unlock handle and a test mode sample", function()
    local LL = login()
    local h = _G.DaylightUILastLightHolder
    T.truthy(h, "the holder")
    T.truthy(DaylightUI.Movers.Get(LL.MOVER), "a mover")
    DaylightUI.Movers.Unlock()
    local t = title()
    T.truthy(t and t:IsShown() and t:GetAlpha() > 0.9, "a standing sample while unlocked")
    T.falsy(DaylightUI.Fade.Hushed(), "the sample hushes nothing")
    T.falsy(frame() and frame():IsShown(), "and draws no shade")
    DaylightUI.Movers.Lock()
    T.falsy(t:IsShown(), "gone when locked")
end)

----------------------------------------------------------------------------
-- Knowing when you are dead
----------------------------------------------------------------------------

T.test("last light: a reload while dead shows the scene already settled, with no fall", function()
    local LL = login(function() stub.units.player.dead = true end)
    T.eq(LL.state, "dead")
    local f = frame()
    T.truthy(f and f:IsShown())
    T.near(LL.light.level, 1, 0.001, "already closed in")
    T.falsy(title() and title():IsShown(), "no title")
    T.truthy(DaylightUI.Fade.Hushed())
    -- As a ghost: the light version.
    LL = login(function() stub.units.player.ghost = true end)
    T.near(LL.light.level, LL.LIGHT_LEVEL, 0.001, "a ghost sees the open light")
    T.near(LL.light.dark, LL.LIGHT_RIM, 0.001)
end)

T.test("last light: a loading screen while dead brings the scene back settled", function()
    local LL = login()
    die()
    play(2)
    stub.units.player.dead, stub.units.player.ghost = false, true
    stub.FireEvent("PLAYER_ALIVE")   -- released: a ghost now
    play(3)
    T.eq(LL.state, "dead", "a ghost is still dead")
    T.near(LL.light.level, LL.LIGHT_LEVEL, 0.001, "released: the light opens so a ghost can see to run")
    T.near(LL.light.dark, LL.LIGHT_RIM, 0.001)
    T.truthy(DaylightUI.Fade.Hushed(), "the bars stay hushed")
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    T.eq(LL.state, "dead")
    T.near(LL.light.level, LL.LIGHT_LEVEL, 0.001, "still settled after the loading screen")
    T.falsy(title():IsShown(), "no new title")
end)

T.test("last light: running back as a ghost the light is faint and still: no motes, no breathing", function()
    local LL = login()
    die()
    play(3)
    stub.units.player.dead, stub.units.player.ghost = false, true
    stub.FireEvent("PLAYER_ALIVE")
    play(10)
    local f = frame()
    T.eq(motesShown(f), 0, "no motes while you run")
    local w = f.vignette:GetWidth()
    play(2)
    T.near(f.vignette:GetWidth(), w, 0.01, "the edge holds still")
    T.truthy(LL.light.dark <= 0.3 + 0.001, "the shade is faint: " .. LL.light.dark)
    T.truthy(LL.light.level <= 0.25 + 0.001, "and wide open: " .. LL.light.level)
    T.truthy(f.pool:GetAlpha() < LL.POOL_ALPHA * 0.5, "the pool dims with it")
end)

T.test("last light: a return during the fall turns round from where the light is", function()
    local LL = login()
    die()
    play(0.8)
    local at = LL.light.level
    T.truthy(at > 0.1 and at < 0.9)
    live()
    play(1 / 30)
    T.truthy(math.abs(LL.light.level - at) < 0.1, "no jump: it turns round from " .. at .. " (now " .. LL.light.level .. ")")
    play(LL.RETURN + 0.1)
    T.eq(LL.light.level, 0)
end)

T.test("last light: Feign Death plays nothing", function()
    local LL = login()
    stub.units.player.feign = true
    stub.units.player.dead = true   -- the worst case: a client calling a feign dead
    stub.FireEvent("PLAYER_DEAD")
    T.eq(LL.state, "alive")
    T.falsy(frame() and frame():IsShown())
    T.falsy(DaylightUI.Fade.Hushed())
end)

T.test("last light: events out of order end in the right state", function()
    local LL = login()
    -- Alive fires before the dead state is readable; dead fires late.
    stub.FireEvent("PLAYER_ALIVE")
    T.eq(LL.state, "alive")
    stub.units.player.dead = true
    stub.FireEvent("PLAYER_UNGHOST")
    T.eq(LL.state, "dead", "the state is read, not taken from the event's name")
    stub.FireEvent("PLAYER_DEAD")
    stub.FireEvent("PLAYER_DEAD")
    T.eq(LL.state, "dead")
    stub.units.player.dead = false
    stub.FireEvent("PLAYER_DEAD")
    T.eq(LL.state, "alive")
end)

T.test("last light: an unreadable answer changes nothing", function()
    local LL = login()
    -- Only the scene's own look (other areas read the same call their own way).
    local real = _G.UnitIsDeadOrGhost
    local ok, err = pcall(function()
        _G.UnitIsDeadOrGhost = function() return stub.Secret(true) end
        LL.Check()
        T.eq(LL.state, "alive")
        _G.UnitIsDeadOrGhost = function() error("refused") end
        LL.Check()
        T.eq(LL.state, "alive")
        _G.UnitIsDeadOrGhost = real
        die()
        T.eq(LL.state, "dead")
        _G.UnitIsDeadOrGhost = function() return stub.Secret(false) end
        LL.Check()
        T.eq(LL.state, "dead", "still dead: an answer it can't read isn't coming back")
    end)
    _G.UnitIsDeadOrGhost = real
    if not ok then error(err, 0) end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("last light: the preview plays the fall and the return; /dui lastlight too", function()
    local LL = login()
    LL.Preview()
    T.eq(LL.state, "dead")
    play(2.5)
    T.near(LL.light.level, 1, 0.001)
    stub.RunTimers()
    T.eq(LL.state, "alive", "it comes back by itself")
    play(9)
    T.falsy(frame():IsShown(), "gone once the last mote is up")
    DaylightUI.RunCommand("lastlight")
    T.eq(LL.state, "dead")
end)

----------------------------------------------------------------------------
-- Groups, dungeons, raids and battlegrounds
----------------------------------------------------------------------------

T.test("last light: in a group the bars and raid frames stay", function()
    local LL = login()
    stub.inGroup = true
    die()
    play(3)
    T.falsy(DaylightUI.Fade.Hushed(), "nothing hushed in a group")
    T.truthy(area:GetAlpha() > 0.9)
end)

T.test("last light: in a group the light only closes to the light version", function()
    local LL = login()
    stub.inGroup = true
    die()
    play(3)
    T.near(LL.light.level, LL.LIGHT_LEVEL, 0.001)
    T.near(LL.light.dark, LL.LIGHT_RIM, 0.001)
    -- Inside a dungeon alone too.
    LL = login()
    stub.SetInstance("party")
    die()
    play(3)
    T.near(LL.light.level, LL.LIGHT_LEVEL, 0.001, "a dungeon alone gets the light version too")
    T.falsy(DaylightUI.Fade.Hushed())
end)

T.test("last light: in a battleground no titles play", function()
    local LL = login()
    stub.SetInstance("pvp")
    die()
    play(2)
    T.falsy(title() and title():IsShown(), "no title on a death in a battleground")
    T.near(LL.light.level, LL.LIGHT_LEVEL, 0.05)
    live()
    play(1.5)
    T.falsy(title() and title():IsShown(), "nor on coming back")
    LL = login()
    stub.SetInstance("arena")
    die()
    play(2)
    T.falsy(title() and title():IsShown(), "nor in an arena")
end)

T.test("last light: dying at a campfire out of a fight ends the campfire's scene", function()
    local LL = login()
    stub.SetAuras("player", "HELPFUL", { { spellId = 1229739, name = "Welcoming Campfire", expirationTime = GetTime() + 60, duration = 60 } })
    stub.FireEvent("UNIT_AURA", "player")
    T.eq(stub.qol.Campfire.state, "sitting")
    die()
    T.eq(stub.qol.Campfire.state, "idle", "the fire's hush can't outlive the death")
    live()
    play(3)
    T.falsy(DaylightUI.Fade.Hushed(), "nothing left hushed after coming back")
end)

T.test("last light: dying in combat works", function()
    local LL = login()
    stub.EnterCombat()
    die()
    play(3)
    T.eq(LL.state, "dead")
    T.near(LL.light.level, 1, 0.001, "the scene plays in a fight: nothing of it is protected")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

----------------------------------------------------------------------------
-- The switch and its page
----------------------------------------------------------------------------

local function item(label)
    for _, page in ipairs(stub.qol.OPTIONS.pages) do
        for _, g in ipairs(page.groups or {}) do
            for _, it in ipairs(g.items) do if it.label == label or it.key == label then return it end end
        end
    end
end

T.test("last light: the switch off mid-death snaps it away", function()
    local LL = login()
    die()
    play(1)
    DaylightUI:Set("QoL", "lastLight", false)
    stub.RunTimers()
    T.eq(LL.state, "alive")
    T.falsy(frame():IsShown(), "gone at once")
    T.falsy(title() and title():IsShown())
    T.falsy(DaylightUI.Fade.Hushed(), "the bars are back")
    stub.FireEvent("PLAYER_DEAD")
    T.eq(LL.state, "alive", "off: dying plays nothing")
    -- Switched back on while still dead: the scene is there, settled.
    DaylightUI:Set("QoL", "lastLight", true)
    stub.RunTimers()
    T.eq(LL.state, "dead")
    T.near(LL.light.level, 1, 0.001)
end)

T.test("last light: the page's Preview plays the fall and the return", function()
    local LL = login()
    local row = item("lastLight")
    T.truthy(row, "the switch row")
    T.eq(row.label, "Last light")
    local b = item("Preview Last light")
    T.truthy(b and b.type == "button", "the Preview row")
    b.func()
    T.eq(LL.state, "dead")
    stub.RunTimers()
    T.eq(LL.state, "alive")
end)
