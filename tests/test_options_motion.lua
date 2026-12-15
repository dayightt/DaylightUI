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

-- A tab's cards are made the first time it shows, so open the row's tab first.
local function rowFor(pf, key)
    local card, row = pf.Find(key)
    if card and card.tab then DaylightUI.OptionsPanel.SetTab(card.tab) end
    return row, card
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

T.test("options motion: a tab's accent fill floods in as it's picked", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("UnitFrames.target")
    local tabs = P.Tabs()
    T.truthy(tabs:IsVisible())
    local first, b = tabs.buttons[1], tabs.buttons[2]
    T.eq(first.lit, 1, "the first tab picked")
    b:Click()
    T.truthy(b.picked)
    T.truthy(b.lit < 1, "filling")
    settle(1)
    T.eq(b.lit, 1)
    T.eq(first.lit, 0, "the first let go")
    T.eq(b.bg.__alpha, nil, "no SetAlpha on the fill")
end)

T.test("options motion: the picked page's wash stays a 4% wash, faded in its tint", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("appearance")
    settle(1)
    local picked = P.PageButton("appearance")
    T.truthy(picked and picked.on, "a picked page row")
    T.near(select(4, picked.wash:GetVertexColor()), DUI.OptionsNav.WASH, 0.001, "a wash, not solid white")
    T.eq(picked.wash.__alpha, nil, "no SetAlpha on the wash")
    -- Another page: the old row's wash eases out the same way.
    local other = P.PageButton("gradients")
    other:GetScript("OnClick")(other)
    settle(1)
    T.near(select(4, picked.wash:GetVertexColor()), 0, 0.001, "let go: no wash")
    T.eq(picked.wash.__alpha, nil)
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

T.test("options motion: Home opens with the sun rising from behind the horizon", function()
    local DUI = open("home")
    local home = DUI.OptionsHome.Current()
    local function sunTop()
        local _, _, _, _, y = home.sun:GetPoint(1)
        return y
    end
    local low = sunTop()
    T.eq(home.t, 0, "never the finished scene first")
    stub.RunTimers()         -- it runs from the next frame
    settle(0.3)
    T.truthy(sunTop() > low, "the sun has risen")
    settle(3)
    T.eq(home.t, DUI.Options.HOME_OPEN, "settled")
end)

T.test("options motion: the window icon flare switch dims with Motion effects off and carries a NEW tag", function()
    local DUI, pf = open("appearance")
    local row, card = rowFor(pf, "portraitFlare")
    T.truthy(row, "on the Appearance page")
    if card.tab then DUI.OptionsPanel.SetTab(card.tab) end
    T.eq(row.item.since, "1.8.3", "tagged NEW")
    T.truthy(row.item.desc:find("Needs Motion effects (Look › Appearance).", 1, true), "says what it needs")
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

-- A page change: the header's words lift through the old ones, the plaque's
-- width glides to its new word, and the new page's cards rise in one after
-- another from the next frame, at most three apart.
-- Loaded without the setup guide, which opens on its own a moment after login
-- and would still be playing its own opening when the window settles.
local function quiet()
    local DUI = stub.Load({ module = true })
    DUI.Installer.Needed = function() return false end
    return DUI
end

local function risePage(DUI, id, n)
    local groups = {}
    for i = 1, n or 5 do
        groups[i] = { label = "Card " .. i, items = { { type = "toggle", label = "Setting " .. i,
            get = function() return true end, set = function() end } } }
    end
    DUI.Options.RegisterPage({ id = id, section = "core", label = id, desc = "About " .. id,
        scope = "general", defaults = {}, groups = groups })
end

local function both(DUI, t)
    for _ = 1, math.floor(t / 0.01 + 0.5) do
        local d = DUI.Win.Feel.Driver()
        if d then stub.RunOnUpdate(d, 0.01) end
        local m = DUI.Motion.Driver()
        if m then stub.RunOnUpdate(m, 0.01) end
    end
end

local function idle(DUI)
    local f, m = DUI.Win.Feel.Driver(), DUI.Motion.Driver()
    return not (f and f:GetScript("OnUpdate")) and not (m and m:GetScript("OnUpdate"))
end

T.test("options motion: a page change lifts the new page's cards in, three apart at most, from the next frame", function()
    local DUI = quiet()
    risePage(DUI, "Rise.one")
    risePage(DUI, "Rise.two", 6)
    local P = DUI.OptionsPanel
    P.Show("Rise.one")
    both(DUI, 2)
    P.Show("Rise.two")
    local pf = P.PageFrame()
    local m = pf.__duiMotion
    T.falsy(m and m.slideIn and m.slideIn:IsPlaying(), "no animation group on the page")
    local cards = pf.cards
    T.eq(#cards, 6)
    for i, c in ipairs(cards) do T.eq(c:GetAlpha(), 0, "card " .. i .. " waits for the next frame") end
    stub.RunTimers()
    both(DUI, 0.01)
    T.truthy(cards[1]:GetAlpha() > 0, "the first starts at once")
    T.eq(cards[2]:GetAlpha(), 0, "the second a step later")
    T.truthy(DUI.Win.Feel.Offset(cards[1]) < 0, "rising from a little low")
    both(DUI, DUI.Win.Feel.STEP * 2)
    T.truthy(cards[3]:GetAlpha() > 0, "the third")
    T.near(cards[6]:GetAlpha(), cards[3]:GetAlpha(), 0.001, "the rest come with the third")
    both(DUI, 1)
    for i, c in ipairs(cards) do
        T.eq(c:GetAlpha(), 1, "card " .. i .. " in")
        T.eq(DUI.Win.Feel.Offset(c), 0, "card " .. i .. " at rest")
        local _, _, _, x, y = c:GetPoint(1)
        T.near(x, c.offsetX, 0.001)
        T.near(y, -c.offsetY, 0.001)
    end
    T.truthy(idle(DUI), "nothing left running")
end)

T.test("options motion: a page change swaps the header words and glides the plaque to its new width", function()
    local DUI = quiet()
    local P = DUI.OptionsPanel
    P.Show("appearance")
    both(DUI, 2)
    local h = P.Header()
    local w0 = h.plaque:GetWidth()
    local oldWord = h.plaque.text:GetText()
    P.Show("UnitFrames.player")
    local newWord = h.plaque.text:GetText()
    T.truthy(newWord ~= oldWord, "another group's word")
    local ghost = h.plaque.text.__duiGhost
    T.truthy(ghost and ghost:IsShown() and ghost:GetText() == oldWord, "the old word lifts out")
    T.truthy(h.desc.__duiGhost and h.desc.__duiGhost:IsShown(), "the old description lifts out")
    T.near(h.plaque:GetWidth(), w0, 0.5, "the plaque starts at its old width")
    both(DUI, DUI.Motion.NORMAL / 2)
    local mid = h.plaque:GetWidth()
    local w1 = math.ceil(h.plaque.text:GetStringWidth()) + 2 * P.PLAQUE_PAD
    T.truthy(math.abs(mid - w0) > 0.5 and math.abs(mid - w1) > 0.5, "partway")
    both(DUI, 1)
    T.eq(h.plaque:GetWidth(), w1, "lands on the new word's width")
    T.eq(h.plaque.text:GetAlpha(), 1)
    T.truthy(idle(DUI), "nothing left running")
end)

T.test("options motion: a tab change brings its cards in from the tab's side", function()
    local DUI = quiet()
    local P = DUI.OptionsPanel
    P.Show("UnitFrames.target")
    both(DUI, 2)
    local pf = P.PageFrame()
    P.SetTab(pf.tabs[2])
    local m = pf.__duiMotion
    T.falsy(m and m.slideIn and m.slideIn:IsPlaying(), "no animation group on the page")
    local first
    for _, c in ipairs(pf.cards) do if c:IsShown() then first = c; break end end
    T.eq(first:GetAlpha(), 0, "waits for the next frame")
    stub.RunTimers()
    both(DUI, 0.03)
    local _, _, _, x = first:GetPoint(1)
    T.truthy(x > first.offsetX, "comes from the right: a later tab")
    T.truthy(first:GetAlpha() > 0)
    both(DUI, 1)
    _, _, _, x = first:GetPoint(1)
    T.near(x, first.offsetX, 0.001, "lands")
    T.eq(first:GetAlpha(), 1)
    T.truthy(idle(DUI), "nothing left running")
end)

T.test("options motion: a rail row's words ease to their new color on hover", function()
    local DUI = quiet()
    local P = DUI.OptionsPanel
    P.Show("appearance")
    both(DUI, 2)
    local b = P.GroupButton("unitframes") or P.GroupButton("UnitFrames")
    T.truthy(b, "a group row")
    local r0 = b.text:GetTextColor()
    local to = DUI.Style.INK.TITLE
    T.truthy(math.abs(r0 - to[1]) > 0.01, "not lit yet")
    b:GetScript("OnEnter")(b)
    both(DUI, 0.03)
    local r = b.text:GetTextColor()
    T.truthy(math.abs(r - r0) > 0.001 and math.abs(r - to[1]) > 0.001, "partway")
    both(DUI, 1)
    T.near((b.text:GetTextColor()), to[1], 0.001, "lands")
    T.truthy(idle(DUI))
end)

T.test("options motion: with motion off a page change, a tab, a row's color and the plaque land in one frame", function()
    local DUI = quiet()
    risePage(DUI, "Rise.one")
    risePage(DUI, "Rise.two")
    DUI.DB.General().motion = false
    local P = DUI.OptionsPanel
    P.Show("Rise.one")
    P.Show("UnitFrames.target")
    stub.RunTimers()
    local h = P.Header()
    T.eq(h.plaque:GetWidth(), math.ceil(h.plaque.text:GetStringWidth()) + 2 * P.PLAQUE_PAD)
    local pf = P.PageFrame()
    P.SetTab(pf.tabs[2])
    stub.RunTimers()
    for _, c in ipairs(pf.cards) do
        if c:IsShown() then
            T.eq(c:GetAlpha(), 1)
            local _, _, _, x = c:GetPoint(1)
            T.near(x, c.offsetX, 0.001)
        end
    end
    local b = P.GroupButton("unitframes") or P.GroupButton("UnitFrames")
    b:GetScript("OnEnter")(b)
    T.near((b.text:GetTextColor()), DUI.Style.INK.TITLE[1], 0.001)
    T.truthy(idle(DUI), "nothing runs")
end)

T.test("options motion: nothing of the window runs per frame once it settles, after leaving Home mid-opening", function()
    local DUI = quiet()
    local P = DUI.OptionsPanel
    P.Show("home")
    stub.RunTimers()
    both(DUI, 0.1)
    local home = DUI.OptionsHome.Current()
    T.truthy(home.Opening(), "Home still opening")
    P.Show("appearance")
    T.falsy(home.Opening(), "left: its clock stops at once")
    stub.RunTimers()
    both(DUI, 2)
    T.truthy(idle(DUI), "settled: no driver left")
    P.Show("home")
    stub.RunTimers()
    both(DUI, 3)
    T.truthy(idle(DUI), "Home settled too")
end)

T.test("options motion: a page after Home fades its header words in, with no old words lifting out", function()
    local DUI = quiet()
    local P = DUI.OptionsPanel
    P.Show("home")
    P.Show("appearance")
    local h = P.Header()
    for _, fs in ipairs({ h.plaque.text, h.title, h.desc }) do
        T.falsy(fs.__duiGhost and fs.__duiGhost:IsShown(), "Home's words were never on show")
        local m = fs.__duiMotion
        T.truthy(m and m.fade and m.fade:IsPlaying(), "fading in")
    end
end)
