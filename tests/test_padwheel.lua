local stub = require("stub")
local Fake = require("fake_padbars")
local ABW = require("abworld")
local WF = require("fake_padwheel")

-- The controller's menu wheel and its spell and pet wheels in Daylight UI's look
-- (PadWheel.lua). The game's wheel and flyouts come from tests/fake_padwheel.lua,
-- built before Daylight UI loads, as in game; every move the game makes is the
-- fake's, and Daylight UI only reads them.

local function controller(on)
    _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
    _G.InputUtil = { IsGamepadUIEnabled = function() return on end }
end

-- opts.ab: action bar settings to start from (an old profile); opts.pad = false:
-- a mouse player; opts.motion = false.
local function setup(opts)
    opts = opts or {}
    local g = {}
    local DUI = stub.Load({ actionbars = true, before = function()
        ABW.newWorld({ ab = opts.ab })
        DaylightUIDB.general = { padFeatures = true }
        if opts.motion == false then DaylightUIDB.general.motion = false end
        WF.Reset()
        Fake.Install()
        Fake.GamePad()
        controller(opts.pad ~= false)
        _G.InputIconTextureState = { Normal = "normal" }
        _G.InputIconTextureSetUtility = { GetActiveInputIconButtonTextures = function(key) return { normal = "glyph-" .. key } end }
        g.w = WF.Wheel()
        g.spell = WF.Flyout("GamepadSpellFlyout")
        g.petAction = WF.Flyout("GamepadPetActionFlyout")
        g.petSpell = WF.Flyout("GamepadPetSpellFlyout")
    end })
    stub.RunTimers()
    return DUI, g
end

local function done()
    _G.GamepadMode, _G.InputUtil, _G.GamepadActionBarStyleUtil, _G.GamepadMainActionBarFrame = nil, nil, nil, nil
    _G.InputIconTextureState, _G.InputIconTextureSetUtility, _G.C_GamePad = nil, nil, nil
    _G.GamepadRadial, _G.GamepadSpellFlyout, _G.GamepadPetActionFlyout, _G.GamepadPetSpellFlyout = nil, nil, nil, nil
    WF.Reset()
end

local function PW() return stub.actionbars.PadWheel end
local function Skin() return stub.actionbars.Skin end

local function run(seconds)
    local d = DaylightUI.Motion.Driver()
    local left = seconds
    while left > 0 and d and d:GetScript("OnUpdate") do
        stub.RunOnUpdate(d, math.min(left, 1 / 120))
        left = left - 1 / 120
    end
end
local function settle() run(2) end
local function tweening()
    local d = DaylightUI.Motion.Driver()
    return d ~= nil and d:GetScript("OnUpdate") ~= nil
end

-- One look of the ring's holder, only when the client would run it: while it shows.
local function look()
    local h = PW().holder
    if h and h:IsVisible() then stub.RunOnUpdate(h, PW().POLL) end
end
local function flyLook(f)
    local h = PW().FlyHolder(f)
    if h and h:IsVisible() then stub.RunOnUpdate(h, 1 / 60) end
end

local function open(page)
    WF.Open(page)
    look()
    settle()
end

local function btn(i) return PW().Button(i) end
local function spotOf(b)
    local p, rel, rp, x, y = b:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(rel, PW().holder); T.eq(rp, "CENTER")
    return x, y
end
local function colorOf(tex) local r, g, b = tex:GetVertexColor() return { r, g, b } end
local function alphaOf(tex) return select(4, tex:GetVertexColor()) end
local function accent() local r, g, b = DaylightUI.Style.Accent() return { r, g, b } end
local function ink(key) local c = DaylightUI.Style.INK[key] return { c[1], c[2], c[3] } end
local function same(a, b)
    for i = 1, 3 do if math.abs(a[i] - b[i]) > 1e-6 then return false end end
    return true
end

local function noWrites(msg)
    local list = {}
    for _, w in ipairs(WF.writes) do
        if not rawget(w.obj, "__fly") then
            list[#list + 1] = tostring(w.obj.__name or w.obj.__type) .. ":" .. w.method
        end
    end
    T.eq(#list, 0, (msg or "nothing of the game's moved, sized, shown, hidden or rewritten") .. ": " .. table.concat(list, ", "))
    local strangers = WF.Strangers()
    T.eq(#strangers, 0, "no field added to the game's frames: " .. table.concat(strangers, ", "))
end

-- ---------------------------------------------------------------------
-- The menu wheel
-- ---------------------------------------------------------------------

T.test("padwheel: the menu wheel stays round whatever shape the controller bars' buttons take", function()
    local DUI = setup()
    DUI:Set("ActionBars", "padShape", "diamond")
    stub.RunTimers()
    open()
    for i = 1, 8 do T.eq(btn(i).st.shape, "circle", "button " .. i) end
    done()
end)

T.test("padwheel: the menu wheel is a ring of eight round buttons at the game's eight spots", function()
    local _, g = setup()
    open()
    local h = PW().holder
    T.truthy(h, "made")
    T.eq(h:GetParent(), g.w, "inside the game's wheel")
    local p, rel = h:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(rel, g.w.Background, "on the wheel's middle")
    for i = 1, 8 do
        local b = btn(i)
        T.truthy(b:IsShown(), "button " .. i .. " shows")
        local x, y = spotOf(b)
        local ex, ey = PW().Spot(i, 150)
        T.near(x, ex, 1e-6, "x of " .. i); T.near(y, ey, 1e-6, "y of " .. i)
        T.eq(b:GetWidth(), 50); T.eq(b:GetHeight(), 50)
        T.eq(b:GetAlpha(), 1, "nothing pointed: all at full")
        T.eq(b.st.shape, "circle", "round")
        T.falsy(b:IsMouseEnabled(), "takes no mouse")
    end
    -- The game's own spots: east first, turning left.
    T.near(select(1, PW().Spot(1, 150)), 150); T.near(select(2, PW().Spot(3, 150)), 150)
    T.near(select(1, PW().Spot(5, 150)), -150); T.near(select(2, PW().Spot(7, 150)), -150)
    -- The page's entries, as the game holds them.
    T.eq(btn(3).st.icon:GetTexture(), DaylightUI.MEDIA .. "pad-wheel-character.png", "the entry the game holds there")
    T.falsy(btn(3).st.icon:IsDesaturated(), "in its own colors")
    T.truthy(same(colorOf(btn(3).st.icon), { 1, 1, 1 }), "untinted")
    T.eq(btn(3).st.icon:GetWidth(), 36)
    done()
end)

T.test("padwheel: opening, the ring grows out from the middle", function()
    setup()
    WF.Open()
    look()
    local x = spotOf(btn(1))
    T.near(x, 150 * PW().FROM, 1e-6, "starts at 60% of its radius")
    T.eq(btn(1):GetAlpha(), 0, "and unseen")
    run(PW().POLL)
    local x2 = spotOf(btn(1))
    T.truthy(x2 > x and x2 < 150, "on its way")
    settle()
    T.near((spotOf(btn(1))), 150); T.eq(btn(1):GetAlpha(), 1)
    done()
end)

T.test("padwheel: pointing at one grows it to 130%, lights it and dims the rest to 55%", function()
    setup()
    open()
    local rest = colorOf(btn(3).st.shapeOuter)
    WF.Point(3)
    look()
    run(0.03)
    T.truthy(btn(3):GetWidth() > 50 and btn(3):GetWidth() < 65, "grows, eased")
    settle()
    local b = btn(3)
    T.near(b:GetWidth(), 65); T.near(b:GetHeight(), 65)
    local x, y = spotOf(b)
    T.near(x, 0, 1e-6); T.near(y, 157, 1e-6, "7 further out")
    T.eq(b:GetAlpha(), 1)
    T.truthy(same(colorOf(b.st.shapeOuter), accent()), "its border lit in the accent")
    T.falsy(same(rest, accent()), "which it wasn't at rest")
    T.near(alphaOf(b.st.halo), 0.45, 1e-6, "a soft halo")
    T.truthy(same(colorOf(b.st.halo), accent()), "in the accent")
    T.eq(b.st.halo:GetBlendMode(), "ADD")
    T.truthy(same(colorOf(b.st.icon), ink("VALUE")), "its picture bright")
    for _, i in ipairs({ 1, 2, 4, 5, 6, 7, 8 }) do
        T.near(btn(i):GetAlpha(), 0.55, 1e-6, "button " .. i .. " dimmed")
        T.eq(btn(i):GetWidth(), 50)
        T.near(alphaOf(btn(i).st.halo), 0, 1e-6)
    end
    -- Pointing at another moves it all over.
    WF.Point(5)
    look(); settle()
    T.near(btn(3):GetWidth(), 50); T.near(btn(3):GetAlpha(), 0.55, 1e-6)
    T.falsy(same(colorOf(btn(3).st.shapeOuter), accent()), "unlit again")
    T.near(btn(5):GetWidth(), 65)
    -- Back in the middle: all at full again.
    WF.Point(0)
    look(); settle()
    for i = 1, 8 do T.eq(btn(i):GetAlpha(), 1); T.near(btn(i):GetWidth(), 50) end
    done()
end)

T.test("padwheel: with a gradient accent the lit outline sweeps its two colors", function()
    local DUI, g = setup()
    DUI:Set("general", "accent", "gradient")
    stub.RunTimers()
    local lo, hi = DUI.Style.AccentPair()
    T.truthy(lo and hi, "a gradient accent has two ends")
    local function swept(tex)
        local gr = tex.__gradient
        return gr ~= nil and math.abs(gr[2].r - lo[1]) < 1e-6 and math.abs(gr[3].r - hi[1]) < 1e-6
            and math.abs(gr[2].g - lo[2]) < 1e-6 and math.abs(gr[3].b - hi[3]) < 1e-6
    end
    open()
    WF.Point(3)
    look(); settle()
    T.truthy(swept(btn(3).st.shapeOuter), "the pointed button's outline runs from one end to the other")
    T.falsy(swept(btn(4).st.shapeOuter), "a resting one keeps its own border")
    WF.Point(5)
    look(); settle()
    T.falsy(swept(btn(3).st.shapeOuter), "unlit, the sweep is gone")
    T.truthy(swept(btn(5).st.shapeOuter))
    -- A spell wheel's pointed button too.
    local f = g.spell
    WF.OpenFlyout(f, 4)
    flyLook(f)
    WF.PointFlyout(f, 2)
    flyLook(f); settle()
    T.truthy(swept(Skin().GetParts(f.buttons[2]).shapeOuter), "the spell wheel's pointed button")
    T.falsy(swept(Skin().GetParts(f.buttons[3]).shapeOuter))
    -- One plain color: no sweep, the accent itself.
    DUI:Set("general", "accent", "custom")
    DUI:Set("general", "accentColor", { 0.1, 0.8, 0.3 })
    stub.RunTimers()
    look(); settle()
    T.falsy(swept(btn(5).st.shapeOuter), "a plain accent paints one color")
    T.truthy(same(colorOf(btn(5).st.shapeOuter), accent()))
    done()
end)

T.test("padwheel: every menu entry wears Daylight UI's own picture", function()
    local DUI, g = setup()
    local want = {
        { "finder", "legacy", "shop", "guild", "social", "buffs", "tracking", "collections" },
        { "bags", "professions", "character", "talents", "quests", "chat", "menu", "spellbook" },
        { "clock", "calendar", false, false, "pvp", false, false, false },
    }
    local function file(name) return DUI.MEDIA .. "pad-wheel-" .. name .. ".png" end
    for page = 1, 3 do
        open(page)
        for i = 1, 8 do
            local name = want[page][i]
            if name then
                local icon = btn(i).st.icon
                T.eq(icon:GetTexture(), file(name), "page " .. page .. " spot " .. i)
                T.falsy(icon:IsDesaturated(), name .. " keeps its colors")
                T.truthy(same(colorOf(icon), { 1, 1, 1 }), name .. " untinted")
                T.near(icon:GetWidth(), PW().ART_ICON, 1e-6, "larger than a game picture")
                local f = io.open("Media/pad-wheel-" .. name .. ".png", "rb")
                T.truthy(f, name .. " is on disk")
                if f then f:close() end
            end
        end
        WF.Close(); look()
    end
    -- Switched off by the game: gray and dim, still Daylight UI's picture.
    open(2)
    WF.Disable(2, 3, true)
    look(); settle()
    T.eq(btn(3).st.icon:GetTexture(), file("character"))
    T.truthy(btn(3).st.icon:IsDesaturated(), "a disabled entry goes gray")
    T.truthy(same(colorOf(btn(3).st.icon), ink("OFF")))
    -- The game menu's download status has no picture of Daylight UI's: the game's shows.
    WF.Tick("UI-HUD-MicroMenu-StreamDLGreen-Up")
    look()
    T.eq(btn(7).st.icon:GetAtlas(), "UI-HUD-MicroMenu-StreamDLGreen-Up")
    T.truthy(btn(7).st.icon:IsDesaturated())
    T.near(btn(7).st.icon:GetWidth(), PW().ICON, 1e-6)
    WF.Tick()
    look()
    T.eq(btn(7).st.icon:GetTexture(), file("menu"), "and Daylight UI's is back after it")
    -- The emote page.
    WF.Emotes()
    look(); settle()
    for i = 1, 8 do T.eq(btn(i).st.icon:GetTexture(), file("emotes")) end
    done()
end)

-- Daylight UI's own entry, on an empty spot of the third page.
local function ownWorld()
    local DUI, g = setup()
    g.opened = 0
    local show = DUI.OptionsPanel.Show
    DUI.OptionsPanel.Show = function(...) g.opened = g.opened + 1 end
    g.own = PW().OWN
    return DUI, g, show
end

T.test("padwheel: the third page has a Daylight UI button on the empty top spot", function()
    local DUI, g = ownWorld()
    local own = g.own
    T.eq(own.page, 3); T.eq(own.index, 3)
    open(3)
    T.falsy(g.w.SegmentList[3]:IsShown(), "the game has nothing there")
    local b = btn(3)
    T.truthy(b:IsShown(), "Daylight UI's button stands there")
    T.eq(b.st.icon:GetTexture(), DUI.MEDIA .. "pad-wheel-daylight.png")
    T.falsy(b.st.icon:IsDesaturated())
    T.near(b:GetWidth(), 50); T.eq(b:GetAlpha(), 1)
    local f = io.open("Media/pad-wheel-daylight.png", "rb")
    T.truthy(f, "its picture is on disk")
    if f then f:close() end
    T.falsy(btn(4):IsShown(), "the other empty spots stay empty")
    -- Pointed: grown, lit, named, like any entry.
    WF.Point(3)
    look(); settle()
    T.near(b:GetWidth(), 65)
    T.truthy(b.st.shapeOuter.__gradient ~= nil or same(colorOf(b.st.shapeOuter), accent()), "lit")
    T.eq(PW().holder.name:GetText(), "Daylight UI")
    T.near(btn(1):GetAlpha(), 0.55, 1e-6, "the others dim")
    T.eq(g.opened, 0, "nothing opens while still pointing")
    -- Letting go opens the options window, once.
    WF.Point(0)
    look(); settle()
    T.eq(g.opened, 1, "letting go opens the options")
    look(); look()
    T.eq(g.opened, 1, "only once")
    noWrites("the game's wheel was only read")
    -- Only on page 3.
    WF.Page(-1)
    look(); settle()
    T.truthy(btn(3):IsShown())
    T.eq(btn(3).st.icon:GetTexture(), DUI.MEDIA .. "pad-wheel-character.png", "page 2's own entry is back")
    WF.Point(3); look(); WF.Point(0); look()
    T.eq(g.opened, 1, "the game's entry is the game's to open")
    done()
end)

T.test("padwheel: the Daylight UI button never opens by accident", function()
    local _, g = ownWorld()
    -- Pressing the stick in cancels.
    open(3)
    WF.Point(3); look()
    WF.Cancel(); look()
    T.eq(g.opened, 0, "cancelled")
    -- Sliding off to another spot and letting go there.
    WF.Point(3); look()
    WF.Point(4); look()
    WF.Point(0); look()
    T.eq(g.opened, 0, "let go somewhere else")
    -- Paging away while pointing up, then letting go on that page's own entry.
    WF.Point(3); look()
    WF.Page(-1); look()
    WF.Point(0); look()
    T.eq(g.opened, 0, "the page changed under the stick")
    -- Closing the wheel while pointing, and opening it again.
    WF.Page(1); look()
    WF.Point(3); look()
    WF.Close()
    open(3)
    T.eq(g.opened, 0, "closed while pointing")
    -- The emote page has no spot of Daylight UI's.
    WF.Emotes(); look(); settle()
    T.eq(btn(3).st.icon:GetTexture(), DaylightUI.MEDIA .. "pad-wheel-emotes.png")
    done()
end)

T.test("padwheel: in a fight the Daylight UI button is off", function()
    local _, g = ownWorld()
    stub.EnterCombat()
    open(3)
    local b = btn(3)
    T.truthy(b:IsShown())
    T.near(b:GetAlpha(), 0.4, 1e-6, "dimmed like a switched-off entry")
    WF.Point(3); look(); settle()
    T.near(b:GetWidth(), 50, 1e-6, "never grows")
    WF.Point(0); look()
    T.eq(g.opened, 0, "and opens nothing")
    stub.LeaveCombat()
    look(); settle()
    T.eq(b:GetAlpha(), 1, "back after the fight")
    done()
end)

T.test("padwheel: its name shows in the middle", function()
    setup()
    open()
    local name = PW().holder.name
    T.eq(name:GetText() or "", "", "nothing pointed, no name")
    local _, rel = name:GetPoint(1)
    T.eq(rel, PW().holder)
    WF.Point(3)
    look(); settle()
    T.eq(name:GetText(), "Character")
    T.truthy(same({ name:GetTextColor() }, ink("VALUE")))
    WF.Point(0)
    look(); settle()
    T.eq(name:GetText(), "")
    done()
end)

T.test("padwheel: Menu wheel names shows every entry's name under it, off by default", function()
    local DUI = setup()
    open()
    T.falsy(DUI:Get("ActionBars", "padHud.wheelNames"), "off by default")
    T.falsy(btn(3).st.name:IsShown(), "only the middle's name")
    DUI:Set("ActionBars", "padHud.wheelNames", true)
    look(); settle()
    local n = btn(3).st.name
    T.truthy(n:IsShown())
    T.eq(n:GetText(), "Character")
    local _, rel, rp = n:GetPoint(1)
    T.eq(rel, btn(3), "on its button, so it moves and fades with it"); T.eq(rp, "BOTTOM")
    T.truthy(same({ n:GetTextColor() }, ink("TEXT")))
    -- Pointing keeps it, and the middle still names the pointed one.
    WF.Point(3)
    look(); settle()
    T.truthy(n:IsShown()); T.eq(PW().holder.name:GetText(), "Character")
    -- The next page's entries name themselves.
    WF.Point(0)
    WF.Open(2); look(); settle()
    for i = 1, 8 do
        local b = btn(i)
        if b:IsShown() then T.truthy(b.st.name:IsShown() and (b.st.name:GetText() or "") ~= "", "button " .. i) end
    end
    DUI:Set("ActionBars", "padHud.wheelNames", false)
    look(); settle()
    T.falsy(btn(3).st.name:IsShown(), "off again")
    -- A page change eases the names over, as it does the middle's.
    DUI:Set("ActionBars", "padHud.wheelNames", true)
    look(); settle()
    local M = DaylightUI.Motion
    local swapped, real = {}, M.Swap
    M.Swap = function(fs, text) swapped[fs] = text; return real(fs, text) end
    WF.Page(1); look(); settle()
    M.Swap = real
    local n3 = btn(3).st.name
    T.truthy(swapped[n3] ~= nil, "eased, not set")
    T.eq(n3:GetText(), swapped[n3])
    T.deq(stub.errors, {}, "nothing errored")
    done()
end)

T.test("padwheel: an empty spot on page 3 has no button", function()
    setup()
    open(3)
    for _, i in ipairs({ 1, 2, 5 }) do T.truthy(btn(i):IsShown(), "entry " .. i) end
    for _, i in ipairs({ 4, 6, 7, 8 }) do T.falsy(btn(i):IsShown(), "empty spot " .. i) end
    -- Paging back fills them again.
    WF.Page(-1)
    look(); settle()
    for i = 1, 8 do T.truthy(btn(i):IsShown()) end
    done()
end)

T.test("padwheel: a disabled entry is dimmed and never grows", function()
    setup()
    open()
    WF.Disable(2, 1, true)
    look(); settle()
    local b = btn(1)
    T.near(b:GetAlpha(), 0.4, 1e-6, "dimmed")
    T.truthy(same(colorOf(b.st.icon), ink("OFF")), "its picture in the off color")
    WF.Point(1)
    look(); settle()
    T.near(b:GetWidth(), 50, 1e-6, "never grows")
    T.near((spotOf(b)), 150)
    T.near(b:GetAlpha(), 0.4, 1e-6)
    T.near(alphaOf(b.st.halo), 0, 1e-6, "no halo")
    T.truthy(same(colorOf(b.st.icon), ink("OFF")))
    T.eq(PW().holder.name:GetText(), "Bags", "its name still shows")
    -- Switched on again mid-open.
    WF.Disable(2, 1, false)
    look(); settle()
    T.near(b:GetWidth(), 65)
    done()
end)

T.test("padwheel: the icon follows the game's every poll", function()
    local _, g = setup()
    open()
    local seg = g.w.SegmentList[7]
    WF.Point(7)
    look(); settle()
    WF.Tick("UI-HUD-MicroMenu-StreamDLGreen-Up")
    look()
    T.eq(btn(7).st.icon:GetAtlas(), "UI-HUD-MicroMenu-StreamDLGreen-Up", "the download status shows")
    T.truthy(WF.Unseen(seg.SegmentIcon), "the game's own picture still unseen")
    WF.Tick("UI-HUD-MicroMenu-StreamDLYellow-Up")
    look()
    T.eq(btn(7).st.icon:GetAtlas(), "UI-HUD-MicroMenu-StreamDLYellow-Up")
    WF.Tick()
    look()
    T.eq(btn(7).st.icon:GetTexture(), DaylightUI.MEDIA .. "pad-wheel-menu.png", "the game menu's picture again")
    T.near(btn(7):GetWidth(), 65, 1e-6, "still pointed")
    done()
end)

T.test("padwheel: a pulsing entry breathes with the game's flash", function()
    local _, g = setup()
    open()
    local icon = btn(4).st.icon
    WF.Pulse(4, 0.6)
    look()
    T.near(icon:GetAlpha(), 0.6, 1e-6)
    WF.Pulse(4, 0)
    look()
    T.near(icon:GetAlpha(), PW().PULSE_FLOOR, 1e-6, "never out")
    T.truthy(btn(4):IsShown(), "the button stays")
    WF.Pulse(4, nil)
    look()
    T.eq(icon:GetAlpha(), 1, "stopped")
    T.truthy(WF.Unseen(g.w.SegmentList[4].SegmentIcon), "the game's picture unseen through it all")
    done()
end)

T.test("padwheel: a page change moves the pips and cross-fades the icons", function()
    local _, g = setup()
    open()
    local pips = PW().holder.pips
    T.eq(#pips, 3)
    for i = 1, 3 do T.truthy(pips[i].tex:IsShown()) end
    T.eq(pips[2].tex:GetWidth(), 24, "the current page wide")
    T.eq(pips[1].tex:GetWidth(), 6); T.eq(pips[3].tex:GetWidth(), 6)
    T.near(alphaOf(pips[1].tex), 0.45, 1e-6)
    T.truthy(same(colorOf(pips[1].tex), ink("LABEL")))
    local _, rel = pips[1].tex:GetPoint(1)
    T.eq(rel, PW().holder.pipRow)
    local _, rowRel = PW().holder.pipRow:GetPoint(1)
    T.eq(rowRel, g.w.PageIndicatorCenter, "where the game's dots are")
    WF.Page(1)
    look()
    run(0.03)
    T.truthy(pips[3].tex:GetWidth() > 6 and pips[3].tex:GetWidth() < 24, "eases wider")
    T.truthy(btn(1).st.icon:GetAlpha() < 1, "the new pictures fade in")
    settle()
    T.eq(pips[3].tex:GetWidth(), 24); T.eq(pips[2].tex:GetWidth(), 6)
    T.eq(btn(1).st.icon:GetAlpha(), 1)
    T.eq(btn(1).st.icon:GetTexture(), DaylightUI.MEDIA .. "pad-wheel-clock.png", "page 3's first entry")
    done()
end)

T.test("padwheel: the emote page has no pips and keeps the game's header", function()
    local _, g = setup()
    open()
    WF.Emotes()
    look(); settle()
    for i = 1, 3 do T.falsy(PW().holder.pips[i].tex:IsShown()) end
    T.eq(g.w.HeaderText:GetText(), "Target Emotes", "the game's own header")
    for i = 1, 8 do
        T.truthy(btn(i):IsShown())
        T.eq(btn(i).st.icon:GetTexture(), DaylightUI.MEDIA .. "pad-wheel-emotes.png", "the emote picture")
    end
    local c = btn(1).st.icon.__texCoord
    T.truthy(c and c[1] == 0, "Daylight UI's picture is shown whole")
    done()
end)

T.test("padwheel: the header and the D-pad row wear Daylight UI's text", function()
    local _, g = setup()
    open()
    local header = g.w.HeaderText
    T.truthy(header:GetFont() ~= "Fonts\\FRIZQT__.TTF", "Daylight UI's font")
    T.truthy(same({ header:GetTextColor() }, ink("VALUE")))
    local label = g.w.ContextActionSelector.IndicatorBottom.Label
    T.truthy(label:GetFont() ~= "Fonts\\FRIZQT__.TTF")
    T.truthy(same({ label:GetTextColor() }, ink("TEXT")))
    T.eq(label:GetText(), "Sit", "the game's own words")
    T.eq(g.w.ContextActionSelector.RadialSelectorBackground:GetAlpha(), 0, "no art behind it")
    done()
end)

T.test("padwheel: the game's wheel art is unseen and nothing of the game's was moved, sized, hidden or given a field", function()
    local _, g = setup()
    open()
    WF.Point(3)
    look(); settle()
    WF.Disable(2, 4, true)
    WF.Page(1); look(); settle()
    WF.Page(-1); look(); settle()
    WF.Pulse(2, 0.5); look()
    local w = g.w
    for _, key in ipairs({ "Background", "SegmentHighlight", "PageIndicatorBackground",
                           "PageIndicatorLeft", "PageIndicatorCenter", "PageIndicatorRight" }) do
        T.truthy(WF.Unseen(w[key]), key .. " unseen")
    end
    T.truthy(WF.Unseen(w.ContextActionSelector.RadialSelectorBackground))
    for i, seg in ipairs(w.SegmentList) do
        T.truthy(WF.Unseen(seg.SegmentIcon), "picture " .. i)
        T.eq(seg.IconLabel:GetAlpha(), 0, "name " .. i)
        T.truthy(WF.Unseen(seg.SegmentDisabled), "disabled art " .. i)
    end
    T.truthy(w.SegmentList[4].SegmentDisabled:IsShown(), "the game still shows it, just unseen")
    WF.Close()
    WF.Open()
    look(); settle()
    T.truthy(WF.Unseen(w.SegmentList[1].SegmentIcon), "after a new open too")
    noWrites()
    done()
end)

T.test("padwheel: in a fight: opens, pages and points without an error or a blocked call", function()
    setup()
    stub.secure = true
    stub.EnterCombat()
    local errors = #stub.errors
    WF.Open()
    look(); run(0.05)
    WF.Page(1); look()
    WF.Point(2); look()
    WF.Disable(3, 2, true); look()
    WF.Point(0); look()
    WF.Emotes(); look()
    WF.Point(6); look(); settle()
    T.near(btn(6):GetWidth(), 65, 1e-6, "works in a fight")
    WF.Close()
    WF.Open(); look(); settle()
    T.truthy(btn(1):IsShown())
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(#stub.errors, errors, "no error: " .. table.concat(stub.errors, " | "))
    noWrites()
    stub.secure = false
    done()
end)

T.test("padwheel: off puts the game's art back at once", function()
    local DUI, g = setup()
    open()
    WF.Point(3)
    look(); settle()
    local w = g.w
    DUI:Set("ActionBars", "padHud.enabled", false)
    -- At once, still open.
    T.truthy(w:IsShown())
    for _, key in ipairs({ "Background", "SegmentHighlight", "PageIndicatorBackground" }) do
        T.eq(w[key]:GetAlpha(), 1, key .. " back")
    end
    T.eq(w.ContextActionSelector.RadialSelectorBackground:GetAlpha(), 1)
    for _, key in ipairs({ "PageIndicatorLeft", "PageIndicatorCenter", "PageIndicatorRight" }) do
        T.eq(w[key]:GetNumMaskTextures(), 0, key .. " unmasked")
    end
    for i, seg in ipairs(w.SegmentList) do
        T.eq(seg.SegmentIcon:GetNumMaskTextures(), 0, "picture " .. i .. " unmasked")
        T.falsy(WF.Unseen(seg.SegmentIcon), "picture " .. i .. " seen")
        T.eq(seg.IconLabel:GetAlpha(), 1)
        T.eq(seg.SegmentDisabled:GetAlpha(), 1)
    end
    T.eq(w.HeaderText:GetFont(), "Fonts\\FRIZQT__.TTF", "the game's font")
    T.truthy(same({ w.HeaderText:GetTextColor() }, { 1, 1, 1 }), "the game's white")
    local label = w.ContextActionSelector.IndicatorBottom.Label
    T.eq(label:GetFont(), "Fonts\\FRIZQT__.TTF")
    T.truthy(same({ label:GetTextColor() }, WF.NORMAL), "the game's gold")
    T.falsy(PW().holder:IsShown(), "Daylight UI's ring gone")
    -- A General change no longer touches the game's text.
    DaylightUI.Style.RepaintAll()
    T.eq(w.HeaderText:GetFont(), "Fonts\\FRIZQT__.TTF")
    -- Next open: the game's alone.
    WF.Close(); WF.Open()
    T.falsy(PW().holder:IsVisible())
    T.eq(w.Background:GetAlpha(), 1)
    -- And on again.
    DUI:Set("ActionBars", "padHud.enabled", true)
    look(); settle()
    T.eq(w.Background:GetAlpha(), 0)
    T.truthy(btn(1):IsShown())
    noWrites()
    done()
end)

T.test("padwheel: motion off snaps", function()
    setup({ motion = false })
    WF.Open()
    look()
    T.near((spotOf(btn(1))), 150, 1e-6, "at its spot at once")
    T.eq(btn(1):GetAlpha(), 1)
    WF.Point(3)
    look()
    T.near(btn(3):GetWidth(), 65, 1e-6, "grown at once")
    T.near(btn(1):GetAlpha(), 0.55, 1e-6)
    WF.Page(1)
    look()
    T.eq(PW().holder.pips[3].tex:GetWidth(), 24)
    T.eq(btn(1).st.icon:GetAlpha(), 1)
    T.falsy(tweening(), "nothing eased")
    done()
end)

T.test("padwheel: nothing runs while the wheel is shut", function()
    setup()
    T.falsy(PW().holder and PW().holder:IsVisible(), "not before it opens")
    open()
    WF.Point(3)
    look()
    WF.Close()
    T.falsy(PW().holder:IsVisible(), "the holder only runs while the game shows its wheel")
    -- Other things ease on their own (the options home), so count only the
    -- wheel's: nothing of it starts or steps once it is shut.
    local M, started = DaylightUI.Motion, 0
    local tween = M.Tween
    M.Tween = function(key, from, to, dur, ...)
        if dur == M.FAST then started = started + 1 end
        return tween(key, from, to, dur, ...)
    end
    local x, a = spotOf(btn(3)), btn(3):GetAlpha()
    run(1)
    M.Tween = tween
    T.eq(started, 0, "nothing of the wheel starts easing")
    T.eq((spotOf(btn(3))), x, "and nothing left easing"); T.eq(btn(3):GetAlpha(), a)
    done()
end)

T.test("padwheel: a mouse player gets nothing", function()
    local _, g = setup({ pad = false })
    WF.Open()
    T.isnil(PW().holder, "nothing made")
    T.eq(g.w.Background:GetAlpha(), 1)
    T.eq(g.w.SegmentList[1].SegmentIcon:GetNumMaskTextures(), 0)
    noWrites()
    done()
end)

T.test("padwheel: an old profile keeps the game's wheel", function()
    local _, g = setup({ ab = { barsUpgrade = 2 } })
    WF.Open()
    T.isnil(PW().holder, "nothing made")
    T.eq(g.w.Background:GetAlpha(), 1)
    T.eq(g.w.HeaderText:GetFont(), "Fonts\\FRIZQT__.TTF")
    WF.OpenFlyout(g.spell, 3)
    T.falsy(Skin().IsSkinned(g.spell.buttons[1]), "and the game's spell wheel")
    T.eq(g.spell.Background:GetAlpha(), 1)
    done()
end)

-- ---------------------------------------------------------------------
-- The spell and pet wheels
-- ---------------------------------------------------------------------

local function insetIcon(b)
    local p = b.icon.__points
    return #p == 2 and p[1][1] == "TOPLEFT" and p[2][1] == "BOTTOMRIGHT"
end

T.test("padwheel: a spell wheel's buttons wear the round pad look after every open", function()
    local _, g = setup()
    local f = g.spell
    WF.OpenFlyout(f, 4)
    for i, b in ipairs(f.buttons) do
        T.truthy(Skin().IsSkinned(b), "button " .. i .. " dressed")
        T.eq(Skin().GetParts(b).shape, "circle", "round")
        T.truthy(insetIcon(b), "icon inside the border")
        T.eq(b:GetNormalTexture():GetAlpha(), 0, "the game's ring art unseen")
    end
    WF.CloseFlyout(f)
    -- The game sets every button's art again on the next open.
    WF.OpenFlyout(f, 5)
    for i, b in ipairs(f.buttons) do
        T.truthy(Skin().IsSkinned(b), "button " .. i .. " dressed")
        T.truthy(insetIcon(b), "icon " .. i .. " back inside the border")
        T.eq(b:GetNormalTexture():GetAlpha(), 0)
    end
    -- The pet wheels too.
    WF.OpenFlyout(g.petSpell, 2)
    T.truthy(Skin().IsSkinned(g.petSpell.buttons[1]))
    WF.OpenFlyout(g.petAction, 3)
    T.truthy(Skin().IsSkinned(g.petAction.buttons[3]))
    done()
end)

T.test("padwheel: the pointed one is lit, the rest dim to 55%", function()
    local _, g = setup()
    local f = g.spell
    WF.OpenFlyout(f, 4)
    flyLook(f)
    for _, b in ipairs(f.buttons) do T.eq(b:GetAlpha(), 1, "nothing pointed: all at full") end
    WF.PointFlyout(f, 2)
    flyLook(f)
    settle()
    local sel = f.buttons[2]
    T.eq(sel:GetAlpha(), 1)
    T.truthy(same(colorOf(Skin().GetParts(sel).shapeOuter), accent()), "lit in the accent")
    T.truthy(insetIcon(sel), "the game's centering undone")
    for _, i in ipairs({ 1, 3, 4 }) do
        T.near(f.buttons[i]:GetAlpha(), 0.55, 1e-6, "button " .. i .. " dimmed")
        T.falsy(same(colorOf(Skin().GetParts(f.buttons[i]).shapeOuter), accent()))
    end
    local halo = PW().FlyHolder(f)
    T.truthy(halo, "a holder of ours in the flyout")
    WF.PointFlyout(f, 3)
    flyLook(f); settle()
    T.near(f.buttons[2]:GetAlpha(), 0.55, 1e-6)
    T.eq(f.buttons[3]:GetAlpha(), 1)
    T.truthy(insetIcon(f.buttons[2]), "the one let go is dressed again too")
    WF.PointFlyout(f, nil)
    flyLook(f); settle()
    for _, b in ipairs(f.buttons) do T.eq(b:GetAlpha(), 1) end
    done()
end)

T.test("padwheel: the spell wheel's own art and pointer are unseen", function()
    local _, g = setup()
    local f = g.spell
    WF.OpenFlyout(f, 4)
    WF.PointFlyout(f, 1)
    flyLook(f)
    T.eq(f.Background:GetAlpha(), 0)
    for i, bd in ipairs(f.SlotBackdrops) do T.eq(bd:GetAlpha(), 0, "backdrop " .. i) end
    T.truthy(f.SelectionIndicator:IsShown(), "the game shows its pointer")
    T.eq(f.SelectionIndicator:GetAlpha(), 0, "unseen")
    T.eq(f.SelectionArrow.Texture:GetAlpha(), 0)
    done()
end)

T.test("padwheel: a spell wheel's empty places get an empty button in the look", function()
    local DUI, g = setup()
    local f = g.spell
    WF.OpenFlyout(f, 3)
    flyLook(f)
    local slots = PW().FlySlots(f)
    T.eq(#slots, 8)
    for i = 1, 8 do
        local empty = i > 3
        T.eq(slots[i]:IsShown(), empty, "place " .. i)
        if empty then
            T.truthy(Skin().IsSkinned(slots[i]), "dressed like the wheel's buttons")
            T.near(slots[i]:GetAlpha(), 0.35, 1e-6)
            local point, rel = slots[i]:GetPoint(1)
            T.eq(point, "CENTER"); T.eq(rel, f.SlotBackdrops[i], "on the game's circle")
            T.near(slots[i]:GetWidth(), f.buttons[1]:GetWidth(), 0.5)
        end
    end
    -- More spells next time: the places they fill lose their empty button.
    WF.CloseFlyout(f)
    WF.OpenFlyout(f, 5)
    flyLook(f)
    T.falsy(slots[4]:IsShown()); T.falsy(slots[5]:IsShown()); T.truthy(slots[6]:IsShown())
    -- Empty places at 0: none shown.
    DUI:Set("ActionBars", "padHud.wheelEmpty", 0)
    flyLook(f)
    for i = 1, 8 do T.falsy(slots[i]:IsShown(), "hidden " .. i) end
    DUI:Set("ActionBars", "padHud.wheelEmpty", 0.6)
    flyLook(f)
    T.near(slots[8]:GetAlpha(), 0.6, 1e-6)
    WF.CloseFlyout(f)
    flyLook(f)
    done()
end)

T.test("padwheel: a profile from before keeps the game's wheels without empty places, a new one gets them", function()
    -- Saved before the empty places came (upgrade step 6 done), the look on.
    local DUI, g = setup({ ab = { barsUpgrade = 6, padHud = { enabled = true } } })
    T.eq(DUI:Get("ActionBars", "padHud.wheelEmpty"), 0, "set to none for it")
    local f = g.spell
    WF.OpenFlyout(f, 3)
    flyLook(f)
    T.truthy(Skin().IsSkinned(f.buttons[1]), "the wheel still dressed")
    for i, c in ipairs(PW().FlySlots(f)) do T.falsy(c:IsShown(), "no empty place " .. i) end
    WF.CloseFlyout(f)
    done()
    -- A new profile: they show.
    DUI, g = setup()
    T.eq(DUI:Get("ActionBars", "padHud.wheelEmpty"), 0.35)
    f = g.spell
    WF.OpenFlyout(f, 3)
    flyLook(f)
    T.truthy(PW().FlySlots(f)[4]:IsShown(), "an empty place shown")
    WF.CloseFlyout(f)
    done()
end)

T.test("padwheel: the wheels' own look goes on top of All bars, round by default", function()
    local DUI = setup()
    DUI:Set("ActionBars", "look.shape", "square")
    stub.RunTimers()
    T.eq(Skin().LookFor("padWheel").shape, "circle", "round while the bars are square")
    DUI:Set("ActionBars", "barLooks.padWheel", { shape = "hexagon", border = 4 })
    stub.RunTimers()
    local L = Skin().LookFor("padWheel")
    T.eq(L.shape, "hexagon"); T.eq(L.border, 4)
    T.eq(Skin().LookFor(nil).shape, "square", "the bars keep theirs")
    done()
end)

T.test("padwheel: a button first seen in a fight is dressed after it", function()
    local _, g = setup()
    local f = g.spell
    WF.OpenFlyout(f, 2)
    WF.CloseFlyout(f)
    stub.secure = true
    stub.EnterCombat()
    local errors = #stub.errors
    WF.OpenFlyout(f, 4)
    flyLook(f)
    T.truthy(Skin().IsSkinned(f.buttons[1]), "seen before: still dressed")
    T.truthy(insetIcon(f.buttons[1]), "and its icon put back inside the border in the fight")
    T.falsy(Skin().IsSkinned(f.buttons[3]), "new: waits")
    WF.PointFlyout(f, 3)
    flyLook(f)
    T.eq(#stub.errors, errors, "no error: " .. table.concat(stub.errors, " | "))
    stub.LeaveCombat()
    stub.RunTimers()
    T.truthy(Skin().IsSkinned(f.buttons[3]), "dressed once the fight ends")
    T.truthy(Skin().IsSkinned(f.buttons[4]))
    stub.secure = false
    done()
end)

T.test("padwheel: nothing protected was moved, sized, shown or hidden", function()
    local _, g = setup()
    local f = g.spell
    WF.OpenFlyout(f, 3)
    WF.PointFlyout(f, 1); flyLook(f); settle()
    WF.CloseFlyout(f)
    stub.secure = true
    stub.EnterCombat()
    WF.OpenFlyout(f, 4)
    WF.PointFlyout(f, 4); flyLook(f); settle()
    WF.PointFlyout(f, 2); flyLook(f); settle()
    WF.CloseFlyout(f)
    stub.LeaveCombat()
    stub.RunTimers()
    stub.secure = false
    local list = {}
    for _, w in ipairs(WF.writes) do
        local o = w.obj
        if rawget(o, "__fly") then list[#list + 1] = tostring(o.__name or o.__type) .. ":" .. w.method end
    end
    T.eq(#list, 0, "the flyout and its buttons are the game's: " .. table.concat(list, ", "))
    done()
end)

T.test("padwheel: the tooltip is still the game's", function()
    local _, g = setup()
    local f = g.spell
    WF.OpenFlyout(f, 3)
    WF.PointFlyout(f, 2)
    flyLook(f); settle()
    T.truthy(GameTooltip:IsShown(), "the game's tooltip shows")
    T.eq(GameTooltip:GetAlpha(), 1, "and isn't muted")
    WF.PointFlyout(f, nil)
    T.falsy(GameTooltip:IsShown())
    done()
end)

T.test("padwheel: a spell wheel gets a panel under its buttons in place of the game's hidden backing", function()
    local DUI, g = setup()
    local f = g.spell
    WF.OpenFlyout(f, 3)
    local back = PW().FlyBack(f)
    T.truthy(back and back:IsShown(), "the panel shows")
    T.eq(f.Background:GetAlpha(), 0, "the game's backing stays hidden")
    T.truthy(back:GetFrameLevel() < f.buttons[1]:GetFrameLevel(), "under the buttons")
    T.eq(back.disc:GetTexture(), PW().FLY_BACK.art, "round")
    T.eq(back:GetWidth(), back:GetHeight())
    T.truthy(back.edge and back.edge:IsShown(), "with a border ring")
    T.truthy(back.band:IsShown(), "and the heavy border's band, as the windows have")
    -- Rings, not discs: cleared inside, so only the fill shows through the middle.
    for _, t in ipairs({ back.edge, back.band }) do
        T.eq(t.hole:GetTexture(), PW().FLY_BACK.hole)
        T.truthy(t.hole:GetWidth() > 0 and t.hole:GetWidth() < back:GetWidth(), "a hole inside it")
    end
    -- The fill (inside the border) clears the wheel by the gap; the border is outside it.
    T.truthy(back:GetWidth() > math.max(f:GetWidth(), f:GetHeight()) + 2 * PW().FLY_BACK.pad, "clears its buttons")
    DUI:Set("ActionBars", "padHud.enabled", false)
    T.falsy(back:IsShown(), "goes with the look")
    done()
end)

T.test("padwheel: every class's round popup gets the disc (class flyouts, pet action and pet spell menus)", function()
    local _, g = setup()
    -- Druid, paladin and warrior class buttons and any spell flyout open GamepadSpellFlyout;
    -- hunter and warlock pet menus the two pet ones.
    for _, f in ipairs({ g.spell, g.petAction, g.petSpell }) do
        WF.OpenFlyout(f, 3)
        local back = PW().FlyBack(f)
        T.truthy(back and back:IsShown(), f:GetName())
        T.eq(f.Background:GetAlpha(), 0)
        f:Hide()
    end
    done()
end)

T.test("padwheel: the disc wears Daylight UI's window look and follows it when it changes", function()
    local DUI, g = setup()
    local f = g.spell
    WF.OpenFlyout(f, 3)
    local back = PW().FlyBack(f)
    local function alpha(t) return select(4, t:GetVertexColor()) end
    T.near(alpha(back.disc), DUI.Style.BackAlpha(nil), 0.001, "the windows' opacity")
    local w = back:GetWidth()
    DUI:Set("general", "windowAlpha", 0.4)
    DUI:Set("general", "borderPx", 2)
    DUI.Fire("RepaintCore")
    T.near(alpha(back.disc), 0.4, 0.001, "a new opacity")
    T.truthy(back:GetWidth() < w, "a thinner border makes it smaller")
    T.falsy(back.band:IsShown(), "too thin for the heavy band, as on the windows")
    DUI:Set("general", "borderPx", 8)
    DUI:Set("general", "heavyBorder", false)
    DUI.Fire("RepaintCore")
    T.falsy(back.band:IsShown(), "heavy border off")
    T.truthy(back.edge:IsShown())
    done()
end)

T.test("padwheel: off puts the spell wheel's art back at once", function()
    local DUI, g = setup()
    local f = g.spell
    WF.OpenFlyout(f, 3)
    WF.PointFlyout(f, 1)
    flyLook(f); settle()
    DUI:Set("ActionBars", "padHud.enabled", false)
    T.eq(f.Background:GetAlpha(), 1)
    for _, bd in ipairs(f.SlotBackdrops) do T.eq(bd:GetAlpha(), 1) end
    T.eq(f.SelectionIndicator:GetAlpha(), 1)
    T.eq(f.SelectionArrow.Texture:GetAlpha(), 1)
    for _, b in ipairs(f.buttons) do T.eq(b:GetAlpha(), 1) end
    T.falsy(PW().FlyHolder(f):IsShown())
    done()
end)

T.test("padwheel: the disc fades in with the wheel, and its switch (Panel behind the game's controller pop-ups) takes it away", function()
    local DUI, g = setup()
    local f = g.spell
    WF.OpenFlyout(f, 3)
    local back = PW().FlyBack(f)
    T.truthy(back:IsShown())
    local fade = back.__duiMotion and back.__duiMotion.fade
    T.truthy(fade and fade:IsPlaying(), "fading in")
    T.eq(fade.__alpha:GetFromAlpha(), 0)
    DUI:Set("ActionBars", "padHud.panels", false)
    T.falsy(back:IsShown(), "off: gone from the open wheel at once")
    f:Hide()
    WF.OpenFlyout(f, 3)
    T.falsy(back:IsShown(), "and not on the next one")
    T.truthy(PW().FlyHolder(f):IsShown(), "the buttons keep the look")
    DUI:Set("ActionBars", "padHud.panels", true)
    T.truthy(back:IsShown(), "on again")
    done()
end)
