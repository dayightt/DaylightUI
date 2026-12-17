-- What's new in 3.0: one page in the setup guide's window, shown once per
-- account at the first login on this version, to everyone. It shows the news
-- for the controller and in the options, and offers to try the Daylight
-- Special. Trying it adds a profile of its own and moves this character onto
-- it; the one in use stays as it was.
--
-- A new account meets the setup guide first, so the page waits until that is
-- closed or done. Closing the page with the X writes nothing and it comes
-- back at the next login.
--
-- A controller player whose profile still has the game's controller bars is
-- asked about Daylight UI's here, with a switch on the card, instead of in a
-- question of its own (PadHud.lua).
--
-- Saved: DB.Root().welcome = the version seen (Welcome.VERSION).
-- /dui whatsnew opens it any time.

local _, DUI = ...
local L = DUI.L
local W = DUI.Widgets
local Style = DUI.Style
local SIZE = Style.SIZE
local C = W.COLORS

local Welcome = {}
DUI.Welcome = Welcome

Welcome.VERSION = 9            -- 1 to 8 were the pages of 2.0 to 2.8
Welcome.RELEASE = "3.0"
Welcome.PROFILE = "Daylight Special"
Welcome.LOGIN_DELAY = 2        -- after the plugins' guides look (1 s)
Welcome.WIDTH, Welcome.HEIGHT = DUI.InstallerUI.SHOW_W, DUI.InstallerUI.SHOW_H
Welcome.TITLE_SIZE = 28        -- a showpiece's title
Welcome.TITLE_TOP = 22         -- under the banner's plaque
Welcome.INTRO_GAP = 20
Welcome.RULE_W, Welcome.RULE_GAP = 150, 24
Welcome.PLAQUE_W, Welcome.PLAQUE_H, Welcome.PLAQUE_SLANT = 190, 26, 8
Welcome.MARGIN, Welcome.GAP = 26, 11
Welcome.CARD_H, Welcome.OFFER_H = 172, 126
Welcome.PAD = 14
Welcome.WHEEL, Welcome.WHEEL_R = 160, 59      -- the wheel's box, and how far out its buttons sit
Welcome.SPOT, Welcome.SPOT_ON = 26, 37        -- a button on it, and the one pointed at
Welcome.BARS_W, Welcome.BARS_H = 214, 64
Welcome.PICTURE_W, Welcome.PICTURE_H = 208, 144
Welcome.SCREEN_W = 180
Welcome.SMALL, Welcome.BIG, Welcome.BEAT = 0.86, 1.06, 3   -- the held bars' breathing, in seconds a breath
Welcome.KEEP_W, Welcome.KEEP_H = 180, 28
Welcome.LIFT = 10              -- how far each piece lifts in
Welcome.STAGGER = 0.1          -- between one card and the next
Welcome.AFTER_SUN = 0.3        -- the words wait this long for the sunrise to start

local WHITE = "Interface\\Buttons\\WHITE8X8"
local WHEEL = { "character", "professions", "bags", "spellbook", "menu", "chat", "quests", "talents" }

local page      -- the page showing now
local closed = false    -- closed with the X this session

function Welcome.Running() return page ~= nil end
function Welcome.Page() return page end

-- Not seen yet on this account.
function Welcome.Due()
    return (tonumber(DUI.DB.Root().welcome) or 0) < Welcome.VERSION
end

-- Whether the Daylight Special can be offered: not to someone already on it.
function Welcome.Offers()
    return DUI.Profiles.PRESETS[Welcome.PROFILE] ~= nil and DUI.DB.ActiveName() ~= Welcome.PROFILE
end

-- Whether this player still has to be asked about the controller bars and HUD.
function Welcome.PadOpen()
    local mod = DUI:GetModule("ActionBars")
    return mod ~= nil and mod.enabled == true and DUI.Pad.On() == true and DUI:Get("ActionBars", "padOffer") == true
end

-- True while the page asks that itself, so nothing else does.
function Welcome.AsksPad()
    return Welcome.PadOpen() and (page ~= nil or Welcome.Due())
end

-- A wide font can need more lines than a card has room for: the words step
-- down a size until they fit, instead of ending in "...".
local function fit(fs, size)
    for _, s in ipairs({ SIZE.body, SIZE.small, SIZE.tiny }) do
        if s <= size then
            Style.SetFace(fs, W.TrackFont(fs, W.BODY, s, fs:GetParent(), 0.7), s, "", 0.7)
            if fs:IsTruncated() ~= true then return end
        end
    end
end

-- What sits on the window itself while the page shows: the plaque on the
-- banner's lower edge with its lines.
local function chrome(owner)
    local UI = DUI.InstallerUI
    local win = UI.Frame()
    local k = CreateFrame("Frame", nil, win)
    k:SetAllPoints(win)
    k:SetFrameLevel(win:GetFrameLevel() + 30)
    k:EnableMouse(false)
    -- The lines are measured from the window's top like the plaque. With an end
    -- at another height the game draws the line there, across the cards.
    local at = -(UI.BANNER_H - 8 + UI.Drop())
    local p = DUI.InstallerChrome.Plaque(k, Welcome.PLAQUE_H, Welcome.PLAQUE_SLANT, 24)
    p:SetWidth(Welcome.PLAQUE_W)
    p:SetPoint("CENTER", win, "TOP", 0, at)
    k.plaque = p
    local function line(side, other, x)
        local t = k:CreateTexture(nil, "ARTWORK")
        t:SetTexture("Interface\\Buttons\\WHITE8X8")
        t:SetHeight(DUI.Pixel.Px(k, 1))
        t:SetPoint(other, p, side, x, 0)
        t:SetPoint(side, win, "TOP" .. side, 3 * x, at)
        return t
    end
    k.lineL, k.lineR = line("LEFT", "RIGHT", 4), line("RIGHT", "LEFT", -4)
    function k.Paint()
        local a, z = Style.GRADIENT_SHAPE[1], Style.GRADIENT_SHAPE[2]
        local Hex, Spaced = DUI.Win.Parts.Hex, DUI.InstallerChrome.Spaced
        p.Paint()
        p.Set(Hex(Style.INK.LABEL) .. Spaced(L["Version"]) .. "|r   "
            .. Hex(Style.INK.VALUE) .. Spaced(Welcome.RELEASE) .. "|r")
        if p:GetWidth() < Welcome.PLAQUE_W then p:SetWidth(Welcome.PLAQUE_W) end
        Style.Gradient(k.lineL, "HORIZONTAL", a[1], a[2], a[3], 0, a[1], a[2], a[3], 0.9)
        Style.Gradient(k.lineR, "HORIZONTAL", z[1], z[2], z[3], 0.9, z[1], z[2], z[3], 0)
    end
    k:Hide()
    owner:HookScript("OnShow", function() k.Paint(); k:Show() end)
    owner:HookScript("OnHide", function() k:Hide() end)
    return k
end

local function white(parent, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub)
    t:SetTexture(WHITE)
    return t
end

local function heading(card, text, size)
    local fs = W.Font(card.inner, W.TITLE, size or SIZE.head, C.value)
    fs:SetText(text)
    return fs
end

-- The menu wheel, small, pointing at its first button.
local function wheel(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(Welcome.WHEEL, Welcome.WHEEL)
    f.ring = f:CreateTexture(nil, "BACKGROUND")
    f.ring:SetTexture(DUI.MEDIA .. "ui-ring.png")
    f.ring:SetSize(2 * Welcome.WHEEL_R, 2 * Welcome.WHEEL_R)
    f.ring:SetPoint("CENTER", f, "CENTER", 0, 0)
    W.Tint(f.ring, C.dim, 0.3)
    f.spots = {}
    for i, name in ipairs(WHEEL) do
        local on = i == 1
        local a = math.pi / 2 - (i - 1) * math.pi / 4
        local size = on and Welcome.SPOT_ON or Welcome.SPOT
        local s = CreateFrame("Frame", nil, f)
        s:SetSize(size, size)
        s:SetPoint("CENTER", f, "CENTER", Welcome.WHEEL_R * math.cos(a), Welcome.WHEEL_R * math.sin(a))
        s.back = s:CreateTexture(nil, "BORDER")
        s.back:SetTexture(DUI.MEDIA .. "shape-circle.png")
        s.back:SetAllPoints(s)
        W.Tint(s.back, C.control)
        s.icon = s:CreateTexture(nil, "ARTWORK")
        s.icon:SetTexture(DUI.MEDIA .. "pad-wheel-" .. name .. ".png")
        s.icon:SetSize(size * 0.68, size * 0.68)
        s.icon:SetPoint("CENTER", s, "CENTER", 0, 0)
        if on then
            -- A slightly bigger disc behind it: the ring art's line is too
            -- thin to see at this size.
            s.lit = s:CreateTexture(nil, "BACKGROUND", nil, 1)
            s.lit:SetTexture(DUI.MEDIA .. "shape-circle.png")
            s.lit:SetPoint("TOPLEFT", s, "TOPLEFT", -1.5, 1.5)
            s.lit:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", 1.5, -1.5)
        else
            s:SetAlpha(0.6)
        end
        f.spots[i] = s
    end
    f.name = W.Font(f, W.TITLE, SIZE.small, C.value, "CENTER")
    f.name:SetPoint("CENTER", f, "CENTER", 0, 0)
    f.name:SetText(CHARACTER or L["Character"])
    function f.Paint() W.TintAccent(f.spots[1].lit) end
    return f
end

-- One trigger's buttons: a cross of squares for the D-pad, one of circles for
-- the face buttons. Scale is worked into the sizes, so it can ease.
local function trigger(parent, label, unit)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(Welcome.BARS_W / 2, Welcome.BARS_H)
    f.keys = {}
    for set = 0, 1 do
        for i, at in ipairs({ { 0, 1 }, { 1, 0 }, { 0, -1 }, { -1, 0 } }) do
            local t = f:CreateTexture(nil, "ARTWORK")
            t:SetTexture(set == 0 and WHITE or DUI.MEDIA .. "shape-circle.png")
            local r, g, b = Style.SweepAt((i - 1) / 3)
            t:SetVertexColor(r, g, b, 0.8)
            t.cx, t.x, t.y = set == 0 and -1 or 1, at[1], at[2]
            f.keys[#f.keys + 1] = t
        end
    end
    f.label = W.Font(f, W.BODY, SIZE.tiny, C.dim, "CENTER")
    f.label:SetPoint("TOP", f, "TOP", 0, 0)
    f.label:SetText(label)
    function f.Size(k)
        local u = unit * k
        for _, t in ipairs(f.keys) do
            t:SetSize(u, u)
            t:ClearAllPoints()
            t:SetPoint("CENTER", f, "CENTER", t.cx * unit * 1.75 + t.x * u * 1.06, -5 + t.y * u * 1.06)
        end
        f.scale = k
    end
    f.Size(1)
    return f
end

local function bars(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(Welcome.BARS_W, Welcome.BARS_H)
    f.held = trigger(f, "LT", 15)
    f.held:SetPoint("LEFT", f, "LEFT", 0, 0)
    f.other = trigger(f, "RT", 11)
    f.other:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    f.other:SetAlpha(0.5)
    local big, turn = false, 0
    -- The left trigger held and let go, only while the page is up.
    local function beat(mine)
        if mine ~= turn or not f:IsVisible() then return end
        big = not big
        DUI.Motion.Tween(f.held, f.held.scale, big and Welcome.BIG or Welcome.SMALL, DUI.Motion.SLOW, f.held.Size)
        C_Timer.After(Welcome.BEAT / 2, function() beat(mine) end)
    end
    function f.Start()
        turn = turn + 1
        if not DUI.Motion.On() then f.held.Size(1); return end
        beat(turn)
    end
    f:SetScript("OnHide", function() turn = turn + 1 end)
    return f
end

local function padCard(parent, width)
    local pad = Welcome.PAD
    local c = DUI.InstallerCards.Card(parent)
    c:SetSize(width, Welcome.CARD_H)
    c.wheel = wheel(c.inner)
    c.wheel:SetPoint("LEFT", c.inner, "LEFT", 6, 0)
    local x = Welcome.WHEEL + 18
    c.title = heading(c, L["Play with a controller"])
    c.title:SetPoint("TOPLEFT", c.inner, "TOPLEFT", x, -16)
    c.text = DUI.InstallerCards.Text(c, "", SIZE.body, C.text)
    c.text:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -5)
    c.text:SetPoint("BOTTOMRIGHT", c.inner, "BOTTOMRIGHT", -pad, Welcome.BARS_H + 12)
    c.bars = bars(c.inner)
    c.bars:SetPoint("BOTTOMLEFT", c.inner, "BOTTOMLEFT", x, 10)
    c.switch = W.Switch(c.inner)
    c.switch:SetPoint("RIGHT", c.inner, "TOPRIGHT", -pad, -(16 + SIZE.head / 2))

    function c.Paint()
        local asks = c.asks == true
        c.switch:SetShown(asks)
        c:EnableMouse(asks)
        c.text:SetText(asks and L["Switch on Daylight UI's own controller bars and menu wheel. You can change it later."]
            or L["New bars in a cross that bloom when you hold a trigger, and a menu wheel in the same look."])
        c.switch.SetOn(c.on == true)
        c.SetSelected(asks and c.on == true)
        c.tick:Hide()   -- the switch says it
        c.wheel.Paint()
    end
    local function flip()
        if not c.asks then return end
        c.on = not c.on
        c.Paint()
    end
    c.switch:SetScript("OnClick", flip)
    c:SetScript("OnClick", function()
        flip()
        if DUI.Sound then DUI.Sound.Play("toggle") end
    end)
    c.tooltip = { L["Play with a controller"], L["Click to switch it on or off."] }
    return c
end

-- The options window's Home in small: its rail, the sunset, the line to type
-- in and the three slabs.
local function picture(parent)
    local w, h = Welcome.PICTURE_W, Welcome.PICTURE_H
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    f:SetClipsChildren(true)
    local rail, ground = 30, math.floor(h * 0.62)
    local function art(file, layer, sub)
        local t = f:CreateTexture(nil, layer, nil, sub)
        t:SetTexture(file and DUI.MEDIA .. file or WHITE)
        return t
    end
    f.floor = art(nil, "BACKGROUND", -8)
    f.floor:SetAllPoints(f)
    W.Tint(f.floor, C.sidebar)
    f.sky = art("home-sky.png", "BACKGROUND", -7)
    f.sky:SetPoint("TOPLEFT", f, "TOPLEFT", rail, 0)
    f.sky:SetSize(w - rail, ground)
    f.sun = art("logo-sun.png", "BACKGROUND", -6)
    f.sun:SetSize(105, 70)
    f.sun:SetPoint("CENTER", f, "TOPLEFT", rail + (w - rail) / 2, -(ground - 38))
    f.hills = art("home-hills.png", "BACKGROUND", -5)
    f.hills:SetPoint("BOTTOMLEFT", f, "TOPLEFT", rail, -ground)
    f.hills:SetSize(w - rail, 12)
    for i = 1, 9 do
        local t = art(nil, "ARTWORK")
        t:SetSize(i == 1 and 20 or 12 + (i * 5) % 7, 2)
        t:SetPoint("TOPLEFT", f, "TOPLEFT", 5, -(8 + (i - 1) * 12))
        W.Tint(t, i == 1 and C.text or C.dim, i == 1 and 1 or 0.6)
    end
    f.box = CreateFrame("Frame", nil, f)
    f.box:SetPoint("TOPLEFT", f, "TOPLEFT", rail + 10, -(ground - 24))
    f.box:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -(ground - 24))
    f.box:SetHeight(20)
    f.box.edge = white(f.box, "BACKGROUND", 0)
    f.box.edge:SetAllPoints(f.box)
    f.box.bg = white(f.box, "BACKGROUND", 1)
    f.box.bg:SetPoint("TOPLEFT", f.box, "TOPLEFT", 1, -1)
    f.box.bg:SetPoint("BOTTOMRIGHT", f.box, "BOTTOMRIGHT", -1, 1)
    W.Tint(f.box.bg, C.sidebar)
    f.box.text = W.Font(f.box, W.BODY, SIZE.tiny, C.dim)
    f.box.text:SetPoint("LEFT", f.box, "LEFT", 7, 0)
    f.box.text:SetPoint("RIGHT", f.box, "RIGHT", -4, 0)
    f.box.text:SetText(L["Type what you want to change"])
    f.slabs = {}
    local sw = (w - rail - 20 - 12) / 3
    for i = 1, 3 do
        local s = art(nil, "ARTWORK", 0)
        s:SetSize(sw, h - ground - 14)
        s:SetPoint("TOPLEFT", f, "TOPLEFT", rail + 10 + (i - 1) * (sw + 6), -(ground + 6))
        W.Tint(s, C.card)
        local top = art(nil, "ARTWORK", 1)
        top:SetPoint("TOPLEFT", s, "TOPLEFT", 0, 0)
        top:SetPoint("TOPRIGHT", s, "TOPRIGHT", 0, 0)
        top:SetHeight(1)
        f.slabs[i] = top
    end
    function f.Paint()
        W.TintDaylight(f.box.edge)
        for _, t in ipairs(f.slabs) do W.TintDaylight(t) end
    end
    return f
end

local function optionsCard(parent, width)
    local c = DUI.InstallerCards.Card(parent)
    c:SetSize(width, Welcome.CARD_H)
    c:EnableMouse(false)
    c.picture = picture(c.inner)
    c.picture:SetPoint("LEFT", c.inner, "LEFT", 12, 0)
    c.title = heading(c, L["A new options window"])
    c.title:SetPoint("TOPLEFT", c.inner, "TOPLEFT", Welcome.PICTURE_W + 26, -16)
    c.text = DUI.InstallerCards.Text(c, L["Grouped by what's on your screen. Type what you want to change and it lists it."],
        SIZE.body, C.text)
    c.text:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -5)
    c.text:SetPoint("BOTTOMRIGHT", c.inner, "BOTTOMRIGHT", -12, Welcome.PAD + Welcome.KEEP_H + 8)
    c.open = W.Button(c.inner, L["Open options"], Welcome.KEEP_H)
    c.open:SetPoint("BOTTOMLEFT", c.inner, "BOTTOMLEFT", Welcome.PICTURE_W + 26, Welcome.PAD)
    local tw = c.open.text:GetStringWidth()
    c.open:SetWidth(math.max(102, (type(tw) == "number" and math.ceil(tw) or 80) + 24))
    c.open:SetScript("OnClick", function() DUI.OptionsPanel.Show("home") end)
    return c
end

local function offerCard(parent, width)
    local c = DUI.InstallerCards.Card(parent)
    c:SetSize(width, Welcome.OFFER_H)
    c:EnableMouse(false)
    c.wash = white(c.inner, "BACKGROUND", 2)
    c.wash:SetPoint("TOPLEFT", c.inner, "TOPLEFT", 2, -2)
    c.wash:SetPoint("BOTTOMRIGHT", c.inner, "BOTTOMRIGHT", -2, 2)
    c.lit = W.Round(c.inner, "BORDER", 1, true)
    c.lit:SetAllPoints(c.inner)
    c.screen = DUI.InstallerCards.Picture.screen(c.inner, { role = Welcome.PROFILE, fight = true }, Welcome.SCREEN_W)
    c.screen:SetPoint("LEFT", c.inner, "LEFT", 12, 0)
    c.go = W.HeroButton(c.inner, L["Try it"], 36)
    c.go.SetLabel(L["Try it"])
    c.go:SetPoint("RIGHT", c.inner, "RIGHT", -20, 0)
    c.go:SetScript("OnClick", function() Welcome.Try() end)
    c.title = heading(c, string.format(L["Try the %s"], DUI.GradientText(L[Welcome.PROFILE])), SIZE.title)
    c.title:SetPoint("TOPLEFT", c.inner, "TOPLEFT", Welcome.SCREEN_W + 32, -18)
    c.text = DUI.InstallerCards.Text(c,
        L["Daylight's own setup, ready to play. It's added as a new profile, so yours stays exactly as it is. Switch back any time in Profiles."],
        SIZE.body, C.text)
    c.text:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -6)
    c.text:SetPoint("BOTTOMRIGHT", c.inner, "BOTTOMRIGHT", -((c.go:GetWidth() or 120) + 44), 10)
    function c.Paint()
        W.TintDaylight(c.lit, 0.9)
        W.TintDaylight(c.wash, 0.14)
    end
    return c
end

local function build(parent, width)
    local M = DUI.Motion
    local page = CreateFrame("Frame", nil, parent)
    page:SetWidth(width)
    page.chrome = chrome(page)

    local y = Welcome.TITLE_TOP
    page.greet = W.Font(page, W.TITLE, Welcome.TITLE_SIZE, C.value, "CENTER")
    page.greet:SetPoint("TOP", page, "TOP", 0, -y)
    page.greet:SetText(string.format(L["New in Daylight UI %s"], DUI.GradientText(Welcome.RELEASE)))
    page.ruleL = DUI.InstallerChrome.Rule(page, Welcome.RULE_W, true)
    page.ruleL:SetPoint("RIGHT", page.greet, "LEFT", -Welcome.RULE_GAP, 0)
    page.ruleR = DUI.InstallerChrome.Rule(page, Welcome.RULE_W, false)
    page.ruleR:SetPoint("LEFT", page.greet, "RIGHT", Welcome.RULE_GAP, 0)
    y = y + Welcome.TITLE_SIZE + 10
    page.intro = W.Font(page, W.BODY, SIZE.small, C.dim, "CENTER")
    page.intro:SetPoint("TOP", page, "TOP", 0, -y)
    page.intro:SetText(DUI.InstallerChrome.Spaced(L["The controller update, and options you can find."]))
    y = y + SIZE.small + Welcome.INTRO_GAP

    local m, gap = Welcome.MARGIN, Welcome.GAP
    local cw = (width - 2 * m - gap) / 2
    local offers = Welcome.Offers()
    -- With no offer under them the two cards sit in the middle of the room.
    if not offers then y = y + (Welcome.OFFER_H + gap) / 2 end
    page.pad = padCard(page, cw)
    page.pad:SetPoint("TOPLEFT", page, "TOPLEFT", m, -y)
    page.options = optionsCard(page, cw)
    page.options:SetPoint("TOPLEFT", page, "TOPLEFT", m + cw + gap, -y)
    page.cards = { page.pad, page.options }
    y = y + Welcome.CARD_H + gap
    if offers then
        page.offer = offerCard(page, width - 2 * m)
        page.offer:SetPoint("TOPLEFT", page, "TOPLEFT", m, -y)
        page.cards[3] = page.offer
        y = y + Welcome.OFFER_H + gap
    else
        y = y + (Welcome.OFFER_H + gap) / 2
    end
    page.go = W.Button(page, offers and L["Keep my setup"] or (DONE or L["Done"]), Welcome.KEEP_H)
    page.go:SetWidth(Welcome.KEEP_W)
    page.go:SetPoint("TOP", page, "TOP", 0, -(y + 3))
    page.go:SetScript("OnClick", function() Welcome.Finish() end)
    page:SetHeight(y + 3 + Welcome.KEEP_H)

    function page.Refresh()
        page.pad.asks = Welcome.PadOpen()
        page.pad.Paint()
        page.options.picture.Paint()
        for _, c in ipairs(page.cards) do fit(c.text, SIZE.body) end
        if page.offer then page.offer.Paint() end
        page.PadAim()
    end

    -- Controller: the D-pad stops on what can be pressed, not on a card that
    -- only shows something, and goes between those without gaps. The card with
    -- the switch is one stop: A on it flips the switch.
    function page.PadAim()
        if not DUI.Pad.On() or InCombatLockdown() or type(SmartNavigation_MarkFrameIgnored) ~= "function"
            or type(SmartNavigation_AddJumpNavigationOverride) ~= "function"
            or type(SMART_NAV_INPUT_DIRECTION) ~= "table" then return end
        local pad, open, try = page.pad.asks and page.pad or nil, page.options.open, page.offer and page.offer.go
        for _, c in ipairs(page.cards) do
            -- true: the card is skipped, the button on it isn't.
            if c ~= pad then SmartNavigation_MarkFrameIgnored(c, true) end
        end
        SmartNavigation_MarkFrameIgnored(page.pad.switch)
        local D, jump = SMART_NAV_INPUT_DIRECTION, SmartNavigation_AddJumpNavigationOverride
        if pad then
            jump(pad, D.RIGHT, open)
            jump(open, D.LEFT, pad)
            jump(pad, D.DOWN, try or page.go)
        end
        jump(open, D.DOWN, try or page.go)
        if try then
            jump(try, D.UP, open)
            jump(try, D.DOWN, page.go)
        end
        jump(page.go, D.UP, try or open)
        DUI.Pad.Settle()
    end

    -- Written as the page is finished. Either answer is an answer, so the
    -- question doesn't come back on this profile.
    function page.Apply()
        if not page.pad.asks then return end
        if page.pad.on then
            DUI:Set("ActionBars", "padBars.enabled", true)
            DUI:Set("ActionBars", "padHud.enabled", true)
        end
        DUI:Set("ActionBars", "padOffer", nil)
    end

    function page.Play()
        local Feel = DUI.Win.Feel
        local t, slow, beat, k, lift = Welcome.AFTER_SUN, M.SLOW, M.FAST, page.chrome, Welcome.LIFT
        Feel.Piece(k.plaque, t, slow, lift / 2)
        Feel.Piece(k.lineL, t + beat, slow, 0)
        Feel.Piece(k.lineR, t + beat, slow, 0)
        t = t + beat
        Feel.Piece(page.greet, t, slow, lift)
        Feel.Piece(page.ruleL, t + beat, slow, 0)
        Feel.Piece(page.ruleR, t + beat, slow, 0)
        Feel.Piece(page.intro, t + 2 * beat, slow, lift / 2)
        t = t + 3 * beat
        for i, c in ipairs(page.cards) do Feel.Piece(c, t + (i - 1) * Welcome.STAGGER, slow, lift) end
        t = t + #page.cards * Welcome.STAGGER
        Feel.Piece(page.go, t, slow, lift)
        C_Timer.After(t + slow, function()
            if not page:IsVisible() then return end
            page.pad.bars.Start()
            if page.offer then page.offer.go.Shine() end
        end)
    end
    return page
end

-- Adds the Daylight Special as a profile of its own, gives it to this
-- character and asks for the reload that puts it in place.
local function switch()
    local P = DUI.Profiles
    local made, why = P.AddPreset(Welcome.PROFILE)
    if not made then
        DUI.Print(string.format(L["Couldn't install: %s."], tostring(why)))
        return
    end
    P.Assign(DUI.EditMode.GamepadMode() and "pad" or P.CurrentSlot(), made)
    P.SwitchNow(made)
end

-- The tour's question stays away while this window is up, so it's asked once
-- the page has gone.
local function tourNext()
    C_Timer.After(DUI.Motion.CLOSE * 2, DUI.Tour.Offer)
end

-- Done: the controller answer is written and the account has seen it. after
-- runs once the window is closing.
function Welcome.Finish(after)
    if not page then return end
    if InCombatLockdown() then
        DUI.AfterCombat(function() Welcome.Finish(after) end, "welcome")
        return
    end
    local was = page
    page = nil
    was.Apply()
    DUI.DB.Root().welcome = Welcome.VERSION
    if DUI.Sound then DUI.Sound.Play("done") end
    DUI.InstallerUI.QuietHide()
    if after then after() else tourNext() end
end

function Welcome.Try() Welcome.Finish(switch) end

-- X or Escape: nothing written, and it comes back at the next login.
function Welcome.OnClosed()
    page, closed = nil, true
    tourNext()
end

-- False when the window is busy with the setup guide.
function Welcome.Show()
    if page then return true end
    if InCombatLockdown() then
        DUI.AfterCombat(Welcome.Show, "welcome")
        return true
    end
    local UI = DUI.InstallerUI
    if UI.IsShown() then return false end
    UI.Open({
        width = Welcome.WIDTH, height = Welcome.HEIGHT, lit = true, xRow = true,
        close = Welcome.OnClosed,
        next = function() Welcome.Finish() end,
        again = function()
            if page then UI.SetPage(page, { full = true, veil = true, still = true }) end
        end,
    })
    page = build(UI.Body(), UI.ContentWidth(false))
    page:Hide()
    UI.SetPage(page, { full = true, veil = true, still = true, dir = 1 })
    page.Refresh()
    page.Play()
    return true
end

-- At login, once the setup guide is out of the way: a new character gets that
-- first, and the page follows when it closes.
local waiting, hooked = false, false
local function atLogin()
    waiting = false
    if not Welcome.Due() or closed then return end
    if DUI.Installer.Needed() or not Welcome.Show() then waiting = true end
end

DUI.On("SetupShown", function()
    if hooked then return end
    hooked = true
    DUI.InstallerUI.Frame():HookScript("OnHide", function()
        if waiting then C_Timer.After(DUI.Motion.SLOW, atLogin) end
    end)
end)

DUI.RegisterEvent("PLAYER_LOGIN", function()
    -- A profile from before 2.0 isn't asked about its portraits on top of this.
    if Welcome.Due() then DUI.DB.Root().portraitLookAsked = true end
    C_Timer.After(Welcome.LOGIN_DELAY, atLogin)
end)

local function open() Welcome.Show() end
DUI.RegisterCommand("whatsnew", open, function() return L["/dui whatsnew - what's new in this version"] end)
DUI.RegisterCommand("welcome", open)
