-- The options window, setup guide and unlock mode ease what changes in view:
-- rows dimming, the reset arrow, chips filling, sliders sliding, menus
-- dropping open, unlock handles fading and a put-back frame gliding home.
local stub = require("stub")

local function settle(dt)
    local d = DaylightUI.Motion.Driver()
    if d then stub.RunOnUpdate(d, dt or 1) end
end

local function open(id)
    local DUI = stub.Load({ module = true })
    DUI.OptionsPanel.Show(id)
    return DUI, DUI.OptionsPanel.PageFrame()
end

local function rowFor(pf, key)
    for _, card in ipairs(pf.cards) do
        for _, row in ipairs(card.rows) do
            if row.item.key == key then return row, card end
        end
    end
end

T.test("options motion: a row a switch turns off dims in view, FAST", function()
    local DUI, pf = open("UnitFrames.target")
    local others, card = rowFor(pf, "targetAuras.maxOtherDebuffs")
    if card.tab then DUI.OptionsPanel.SetTab(card.tab) end
    T.truthy(others:IsVisible(), "in view")
    T.eq(others:GetAlpha(), 1)
    DUI:Set("UnitFrames", "targetAuras.debuffFilter", "mine")
    T.truthy(others.disabled)
    settle(0.03)
    T.truthy(others:GetAlpha() < 1 and others:GetAlpha() > 0.35, "on its way")
    settle(1)
    T.eq(others:GetAlpha(), 0.35)
end)

T.test("options motion: the reset arrow fades in once changed, out once back", function()
    local DUI, pf = open("UnitFrames.player")
    local row = rowFor(pf, "player.width")
    T.falsy(row.reset:IsShown(), "first fill: hidden at once")
    DUI.Options.Set(row.page, row.item, row.item.min)
    T.truthy(row.reset:IsShown())
    T.truthy(row.reset:GetAlpha() < 1, "fading in")
    settle(1)
    T.eq(row.reset:GetAlpha(), 1)
    DUI.Options.ResetItem(row.page, row.item)
    settle(1)
    T.falsy(row.reset:IsShown(), "gone once faded")
end)

T.test("options motion: a typed slider value slides the knob there, the box rolling along", function()
    local DUI, pf = open("appearance")
    local row = rowFor(pf, "accentSoftness")
    local s, box = row.control.slider, row.control.box
    local before = s:GetValue()
    box:SetText("80 %")
    box:GetScript("OnEnterPressed")(box)
    T.eq(DUI:Get("general", "accentSoftness"), 0.8)
    settle(0.03)
    local mid = s:GetValue()
    T.truthy(mid > before and mid < 0.8, "partway")
    settle(1)
    T.eq(s:GetValue(), 0.8)
    T.eq(box:GetText(), "80%")
end)

T.test("options motion: a chip's accent fill floods in as it's picked", function()
    local DUI = stub.Load({ module = true })
    DUI.OptionsPanel.Show("UnitFrames.colors")
    local chips = DUI.OptionsPanel.Chips()
    T.truthy(chips:IsVisible())
    local b = chips.buttons[3]
    b:Click()
    T.truthy(b.on)
    T.truthy(b.fill < 1, "filling")
    settle(1)
    T.eq(b.fill, 1)
    T.eq(chips.buttons[1].fill, 0, "All let go")
    -- The fill rides in its tint, never SetAlpha: in game SetAlpha replaces
    -- a texture's tint alpha, and an off chip stayed filled.
    local function a(t) return select(4, t:GetVertexColor()) end
    T.eq(a(b.bg), 0.9, "picked: filled")
    T.eq(a(chips.buttons[1].bg), 0, "let go: empty")
    T.eq(b.bg.__alpha, nil, "no SetAlpha on the fill")
end)

T.test("options motion: the picked page's wash stays a 5% wash, faded in its tint", function()
    local DUI = stub.Load({ module = true })
    DUI.OptionsPanel.Show("general.appearance")
    settle(1)
    local picked
    local function walk(f)
        if type(f) ~= "table" or picked then return end
        if f.page and f.bg and f.bar and f.on then picked = f; return end
        for _, c in ipairs({ f:GetChildren() }) do walk(c) end
    end
    walk(UIParent)
    T.truthy(picked, "a picked page row")
    T.eq(select(4, picked.bg:GetVertexColor()), DUI.OptionsNav.WASH, "a wash, not solid white")
    T.eq(picked.bg.__alpha, nil, "no SetAlpha on the wash")
end)

T.test("options motion: unlock handles fade in together and out on Lock; a fight locks them at once", function()
    local DUI = stub.Load()
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(40, 20)
    DUI.Movers.Register(f, "probe", "Probe", { "CENTER", UIParent, "CENTER", 0, 0 })
    DUI.Movers.Unlock()
    local h = DUI.Movers.Handle("probe")
    T.truthy(h:IsShown())
    T.eq(h:GetAlpha(), 0, "from clear")
    settle(1)
    T.eq(h:GetAlpha(), 1)
    DUI.Movers.Lock()
    T.truthy(h:IsShown(), "fading out")
    settle(1)
    T.falsy(h:IsShown())
    T.eq(h:GetAlpha(), 1, "ready for next time")
    DUI.Movers.Unlock()
    settle(1)
    stub.combat = true
    DUI.Movers.Lock()
    T.falsy(h:IsShown(), "in a fight: at once")
    stub.combat = false
end)

T.test("options motion: Home's banner plays a sunrise: lines, then the sun from behind the horizon, then the words", function()
    local DUI, pf = open("home")
    local row = pf.cards[1].rows[1]
    local sr = row.sunrise
    T.truthy(sr and sr.pieces, "the banner in pieces")
    local O = DUI.Options
    T.eq(sr.pieces.title:GetAlpha(), 0, "never the finished banner first")
    row:Hide(); row:Show()   -- comes into view: the sunrise starts over
    T.eq(sr.pieces.title:GetAlpha(), 0, "from its first frame at once")
    stub.RunTimers()         -- it runs from the next frame
    local function sunTop()
        local _, _, _, _, y = sr.pieces.sun:GetPoint(1)
        return y
    end
    local low = sunTop()
    T.eq(sr.pieces.title:GetAlpha(), 0, "the title waits")
    settle(O.SUNRISE.title)
    T.truthy(sunTop() > low, "the sun has risen")
    T.truthy(sr.pieces.line1:GetAlpha() > 0.9, "the lines are in")
    settle(3)
    T.eq(sr.pieces.title:GetAlpha(), 1)
    T.eq(sr.pieces.tagline:GetAlpha(), 1)
    T.truthy(math.abs(sr.pieces.glow:GetAlpha() - O.SUNRISE_GLOW[2]) < 0.01, "the glow rests")
end)

T.test("options motion: the window icon flare switch dims with Motion effects off and carries a NEW tag", function()
    local DUI, pf = open("appearance")
    local row, card = rowFor(pf, "portraitFlare")
    T.truthy(row, "on the Appearance page")
    if card.tab then DUI.OptionsPanel.SetTab(card.tab) end
    T.eq(row.item.since, "1.8.3", "tagged NEW")
    T.truthy(row.item.desc:find("Needs Motion effects (General > Appearance).", 1, true), "says what it needs")
    T.falsy(row.item.desc:find("spellbook", 1, true), "names no single window: it plays on all of them")
    T.falsy(row.disabled, "on while Motion effects are")
    DUI.DB.General().motion = false
    DUI.OptionsPanel.Show("appearance")
    row = rowFor(DUI.OptionsPanel.PageFrame(), "portraitFlare")
    T.truthy(row.disabled, "dim with Motion effects off")
end)

-- Sections grow open and lift (4B): rows a switch reveals lift in one after
-- another while the card grows, and the cards below glide to their new spot.
local function growPage(opts)
    opts = opts or {}
    local DUI = stub.Load({ module = true })
    local state = { on = opts.on == true }
    local function kid(label) return { type = "toggle", label = label, get = function() return false end,
        set = function() end, hidden = function() return not state.on end } end
    DUI.Options.RegisterPage({ id = "Grow.page", section = "core", label = "Grow", scope = "general", defaults = {},
        groups = {
            { label = "Health bars", items = {
                { type = "toggle", label = "Smooth bars", get = function() return state.on end, set = function(v) state.on = v end },
                kid("Glide on nameplates too"), kid("Snap on a target swap"), kid("Glide speed") } },
            { label = "Bar texture", wide = true, items = { { type = "toggle", label = "Texture", get = function() return true end, set = function() end } } },
        } })
    DUI.OptionsPanel.Show("Grow.page")
    local pf = DUI.OptionsPanel.PageFrame()
    local card, below = pf.cards[1], pf.cards[2]
    local Feel = DUI.Win.Feel
    local function run(t)
        for _ = 1, math.floor(t / 0.01 + 0.5) do
            local d = Feel.Driver()
            if d then stub.RunOnUpdate(d, 0.01) end
            local m = DUI.Motion.Driver()
            if m then stub.RunOnUpdate(m, 0.01) end
        end
    end
    local function flip(on)
        state.on = on
        DUI.OptionsPanel.Refresh()
    end
    return DUI, pf, card, below, run, flip, state
end

T.test("options motion: a switch revealing rows grows the card and lifts them in", function()
    local DUI, pf, card, below, run, flip = growPage()
    local Feel = DUI.Win.Feel
    local h0, y0 = card:GetHeight(), below.offsetY
    flip(true)
    local kids = { card.rows[2], card.rows[3], card.rows[4] }
    for i, r in ipairs(kids) do
        T.truthy(r:IsShown(), "row " .. i .. " shown")
        T.eq(r:GetAlpha(), 0, "row " .. i .. " waits its turn")
    end
    T.truthy(below.offsetY > y0, "the card below has its new spot")
    T.truthy(Feel.Moving(below), "and glides there")
    T.near(card:GetHeight(), h0, 0.5, "the card starts at its old height")
    run(Feel.HEAD + 0.01)
    T.truthy(kids[1]:GetAlpha() > 0, "the first row starts after HEAD")
    T.eq(kids[2]:GetAlpha(), 0, "the next STEP later")
    run(DUI.Motion.NORMAL / 2)
    local mid = card:GetHeight()
    T.truthy(mid > h0 and mid < card.goalH, "the card grows")
    run(0.4)
    T.near(card:GetHeight(), card.goalH, 0.01, "to its new size")
    for i, r in ipairs(kids) do T.eq(r:GetAlpha(), 1, "row " .. i .. " in") end
    T.falsy(Feel.Moving(below), "settled")
    T.falsy(card:DoesClipChildren(), "clips only while it moves")
end)

T.test("options motion: folding: rows fade first, then the space closes", function()
    local DUI, pf, card, below, run, flip = growPage({ on = true })
    local h0 = card:GetHeight()
    flip(false)
    local kid = card.rows[2]
    T.truthy(kid:IsShown(), "still shown, fading")
    run(0.02)
    T.near(card:GetHeight(), h0, 0.01, "the height waits")
    run(0.04)
    T.truthy(kid:IsShown() and kid:GetAlpha() < 1, "fading at 0.06")
    T.truthy(card:GetHeight() < h0, "and the space has started closing")
    run(0.08)
    T.falsy(kid:IsShown(), "gone at 0.12")
    run(0.4)
    T.near(card:GetHeight(), card.goalH, 0.01)
end)

T.test("options motion: search, tabs and the first layout land at once", function()
    local DUI, pf, card, below, run, flip, state = growPage()
    local Feel = DUI.Win.Feel
    -- The page shown again after a change while away: no growing.
    DUI.OptionsPanel.Show("appearance")
    state.on = true
    DUI.OptionsPanel.Show("Grow.page")
    T.eq(card.rows[2]:GetAlpha(), 1, "shown again: in place at once")
    T.near(card:GetHeight(), card.goalH, 0.01)
    T.falsy(Feel.Moving(below))
    -- A search lands at once too.
    pf.Layout("smooth")
    T.falsy(Feel.Moving(below))
end)

T.test("options motion: a second flip mid-way turns round from where it is", function()
    local DUI, pf, card, below, run, flip = growPage()
    local h0 = card:GetHeight()
    flip(true)
    run(0.1)
    local mid = card:GetHeight()
    T.truthy(mid > h0)
    flip(false)
    run(0.01)
    T.truthy(math.abs(card:GetHeight() - mid) < 3, "no jump: from where it was")
    run(0.5)
    T.near(card:GetHeight(), h0, 0.01, "back to the folded size")
    T.falsy(card.rows[2]:IsShown())
end)

T.test("options motion: a leaving row takes no clicks and no D-pad stop", function()
    local DUI, pf, card, below, run, flip = growPage({ on = true })
    flip(false)
    local kid = card.rows[2]
    T.truthy(kid:IsShown())
    T.truthy(kid.leaving, "marked leaving")
    T.truthy(kid.block and kid.block:IsShown() and kid.block:IsMouseEnabled(), "a cover takes its clicks")
    for _, r in ipairs(DUI.OptionsPanel.PadRows()) do T.truthy(r ~= kid, "no D-pad stop on a leaving row") end
    run(0.5)
    flip(true)
    T.falsy(kid.leaving)
    T.falsy(kid.block:IsShown(), "back: clicks again")
end)

T.test("options motion: motion off lands at once", function()
    local DUI, pf, card, below, run, flip = growPage()
    DUI.DB.General().motion = false
    flip(true)
    T.eq(card.rows[2]:GetAlpha(), 1)
    T.near(card:GetHeight(), card.goalH or -1, 0.01)
    T.falsy(DUI.Win.Feel.Moving(below))
    flip(false)
    T.falsy(card.rows[2]:IsShown())
end)

T.test("options motion: the page refreshed again mid-lift leaves the lift alone", function()
    local DUI, pf, card, below, run, flip = growPage()
    flip(true)
    run(0.02)
    DUI.OptionsPanel.Refresh()   -- another setting's change, a moment later
    local kid = card.rows[2]
    T.eq(kid:GetAlpha(), 0, "still waiting its turn, not popped in")
    T.near(kid.drawnY, kid.offsetY + DUI.Win.Feel.LIFT, 0.01, "still low, about to lift")
    run(0.5)
    T.eq(kid:GetAlpha(), 1)
    T.near(kid.drawnY, kid.offsetY, 0.01)
end)

T.test("options motion: the page refreshed again mid-fold lets the rows finish fading", function()
    local DUI, pf, card, below, run, flip = growPage({ on = true })
    flip(false)
    run(0.04)
    local kid = card.rows[2]
    local a = kid:GetAlpha()
    T.truthy(a < 1 and a > 0, "fading")
    DUI.OptionsPanel.Refresh()
    T.truthy(kid:IsShown(), "still there, not cut off")
    T.near(kid:GetAlpha(), a, 0.001, "from where it was")
    run(0.5)
    T.falsy(kid:IsShown())
    T.eq(kid:GetAlpha(), 1, "its own alpha back for next time")
end)

-- A NEW badge's pulse chains one tween into the next. With motion turned off
-- mid-pulse a tween ends inside its own call, so the chain recursed until the
-- client stopped it ("C stack overflow" from Nav.lua).
T.test("options motion: a NEW badge's pulse stops cleanly when motion goes off", function()
    local DUI = stub.Load({ module = true })
    local owner = CreateFrame("Frame", nil, UIParent)
    owner:SetSize(10, 10)
    owner:Show()
    local tex = owner:CreateTexture()
    local pulse = DUI.OptionsNav.Pulse(owner, tex)
    pulse:Play()
    settle(0.1)
    T.truthy(tex:GetAlpha() < 1, "pulsing")
    DUI:Set("general", "motion", false)
    settle(10)
    T.eq(tex:GetAlpha(), 1, "rests at full")
    T.truthy(pulse:IsPlaying(), "still marked as playing, for when motion comes back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
