-- The options window's Home page: a dusk sky with the sun on the horizon, the
-- greeting, one line to type what you want to change (matching settings list
-- under it as you type), six words to type with a click, then three slabs on
-- the ground: quick actions, shared profiles and support.
--
-- Everything is laid out by one clock: home.Place(t) puts every piece where it
-- is t seconds into the opening. The opening plays that clock once on every
-- open; acting during it runs the rest 8 times faster (Motion.Hurry), motion
-- off lands it at once, and once it settles nothing runs.

local _, DUI = ...
local Options, Style, W = DUI.Options, DUI.Style, DUI.Widgets
local M = DUI.Motion
local L = DUI.L
local T = Options.Text
local SIZE, INK = Style.SIZE, Style.INK
local C = W.COLORS

local Home = {}
DUI.OptionsHome = Home

local WHITE = "Interface\\Buttons\\WHITE8X8"

-- The page as drawn: 840 x 678, every spot in px from its top left. A wider or
-- narrower page keeps the horizon's height; the sun, the line and the words to
-- click stay centered, the slabs share the width.
Home.W, Home.H = 840, 678
Home.HORIZON = 436
Home.OPEN = 1.2                    -- seconds the opening takes
Options.HOME_OPEN = Home.OPEN
Options.HOME_LIST_ROWS, Options.HOME_LIST_ROW_H = 7, 30
Home.CLOSE = { 16, 18, 16 }        -- the X: size, px from the top, px from the right edge
Home.PLAQUE = { x = 38, y = 34, h = 26, slant = 10, pad = 22 }
Home.GREET = { x = 36, y = 70, size = 48, h = 52, small = { 40, 32 } }
Home.FACTS = { x = 39, y = 130 }
Home.LINE = { y = 336, w = 540, h = 48, side = 18, text = 17, icon = 13 }
Home.CAPS = 11                     -- spaced capitals, "Ctrl F", the bottom line
Home.CHIPS = { "UI scale", "Party frames", "Fade", "Damage meter", "Accent", "Bind keys" }
Home.CHIP_Y, Home.CHIP_GAP = 396, 5
Home.SLAB = { y = 452, h = 170, side = 22, gap = 12, cut = 16, ratio = { 256, 262, 254 },
    pad = { 14, 22, 12, 26 }, fill = 0.9 }
Home.QUICK_H = 24
Home.STARS = { { 120, 40 }, { 300, 22 }, { 520, 58 }, { 690, 30 }, { 770, 96 }, { 60, 112 }, { 214, 150 },
    { 410, 96 }, { 604, 142 }, { 745, 196 }, { 158, 232 }, { 352, 184 }, { 470, 18 }, { 812, 62 } }
Home.STAR = { 2, 0.7, { 0.91, 0.894, 0.941 } }
Home.SUN = { w = 240, h = 120, y = 268, alpha = 0.95 }
-- logo-sun.png holds the half disc at (27, 32) to (199, 118) of its 226 x 150.
Home.SUN_ART = { 226, 150, 27, 32, 172 }
Home.GLOW = { w = 460, h = 216, cy = 380, alpha = 0.34, color = { 1, 0.549, 0.588 } }
Home.RAYS = { { dx = -60, y = 414, w = 120, alpha = 0.5, at = 0.04 }, { dx = -30, y = 424, w = 60, alpha = 0.35, at = 0 } }
Home.RAY_H, Home.RAY_COLOR = 3, { 0.357, 0.553, 1 }
Home.GROUND = { { 0.086, 0.071, 0.102 }, { 0.059, 0.051, 0.071 } }
Home.HILLS_Y = 400
Home.DIM = 0.3                     -- chips and slabs under the open list

-- The opening's timeline, in seconds (take "Horizon"): everything comes up out
-- of the horizon with the sun.
Home.AT = { line = 0, sun = 0.04, glow = 0.16, plaque = 0.2, words = { 0.26, 0.34, 0.42 }, outline = 0.44,
    facts = 0.48, chips = 0.52, chipStep = 0.04, slabs = { 0.64, 0.72, 0.8 } }
Home.RISE = { sun = 130, line = 100, plaque = 26, words = 56, facts = 8, chips = 46, slabs = 80, rays = 40 }

local function clamp(v) return v < 0 and 0 or v > 1 and 1 or v end
local function out3(p) return 1 - (1 - p) ^ 3 end
local function sine(p) return math.sin(p * math.pi / 2) end
-- Progress of a piece starting at `at` lasting dur, at time t (plain, 0 to 1).
local function along(t, at, dur) return clamp((t - at) / dur) end

local function tex(parent, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub)
    t:SetTexture(WHITE)
    return t
end

local function width(fs)
    local w = fs:GetStringWidth()
    if type(w) ~= "number" or DUI.IsSecret(w) then return 0 end
    return w
end

local function panel() return DUI.OptionsPanel end

-- A frame whose children are cut at its edges.
local function clip(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetClipsChildren(true)
    return f
end

-- ---------------------------------------------------------------------
-- Matches as you type
-- ---------------------------------------------------------------------

-- The typed letters, first match in the name, lit in the accent.
local function litName(name, query)
    local at = query ~= "" and string.find(string.lower(name), string.lower(query), 1, true)
    if not at then return name end
    local r, g, b = Style.Accent()
    local hex = string.format("|cff%02x%02x%02x", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5),
        math.floor(b * 255 + 0.5))
    return name:sub(1, at - 1) .. hex .. name:sub(at, at + #query - 1) .. "|r" .. name:sub(at + #query)
end

-- ---------------------------------------------------------------------
-- Pieces
-- ---------------------------------------------------------------------

-- A slab on the ground: a dark fill with one corner cut (cut = "topleft",
-- "bottomright" or nil), a Daylight line along its top edge, and a soft glow
-- under that edge on hover as it lifts.
local function newSlab(parent, cut)
    local S = Home.SLAB
    local s = CreateFrame("Frame", nil, parent)
    s:EnableMouse(true)
    s.cut = cut
    s.fill = {}
    -- The fill in pieces that never overlap, so its see-through color stays
    -- even: the cut corner is a square turned on its side, cut by a clip frame.
    for i = 1, 2 do
        s.fill[i] = tex(s, "BACKGROUND")
        W.Tint(s.fill[i], C.stage, S.fill)
    end
    if cut then
        s.corner = clip(s)
        s.corner:SetSize(S.cut, S.cut)
        s.corner.tex = tex(s.corner, "BACKGROUND")
        s.corner.tex:SetSize(S.cut * math.sqrt(2), S.cut * math.sqrt(2))
        s.corner.tex:SetRotation(math.pi / 4)
        W.Tint(s.corner.tex, C.stage, S.fill)
    end
    s.edge = tex(s, "BORDER")
    s.edge:SetHeight(1)
    s.edgeKey = {}
    s.glow = tex(s, "BORDER", 1)
    s.glow:SetHeight(12)
    s.glow:SetAlpha(0)
    s.glowAt = 0
    s.glowKey = {}
    function s.Lay(w, h)
        s:SetSize(w, h)
        local c = S.cut
        for i = 1, 2 do s.fill[i]:ClearAllPoints() end
        local x0 = 0
        if cut == "topleft" then
            s.fill[1]:SetPoint("TOPLEFT", s, "TOPLEFT", c, 0)
            s.fill[1]:SetSize(w - c, c)
            s.fill[2]:SetPoint("TOPLEFT", s, "TOPLEFT", 0, -c)
            s.fill[2]:SetSize(w, h - c)
            s.corner:SetPoint("TOPLEFT", s, "TOPLEFT", 0, 0)
            s.corner.tex:SetPoint("CENTER", s.corner, "BOTTOMRIGHT", 0, 0)
            x0 = c
        elseif cut == "bottomright" then
            s.fill[1]:SetPoint("TOPLEFT", s, "TOPLEFT", 0, 0)
            s.fill[1]:SetSize(w, h - c)
            s.fill[2]:SetPoint("TOPLEFT", s, "TOPLEFT", 0, -(h - c))
            s.fill[2]:SetSize(w - c, c)
            s.corner:SetPoint("TOPLEFT", s, "TOPLEFT", w - c, -(h - c))
            s.corner.tex:SetPoint("CENTER", s.corner, "TOPLEFT", 0, 0)
        else
            s.fill[1]:SetPoint("TOPLEFT", s, "TOPLEFT", 0, 0)
            s.fill[1]:SetSize(w, h)
            s.fill[2]:Hide()
        end
        s.edge:ClearAllPoints()
        s.edge:SetPoint("LEFT", s, "TOPLEFT", x0, -0.5)
        s.edgeW = w - x0
        s.glow:ClearAllPoints()
        s.glow:SetPoint("TOPLEFT", s, "TOPLEFT", x0, -1)
        s.glow:SetWidth(w - x0)
        Style.Gradient(s.glow, "VERTICAL", 1, 0.667, 0.745, 0, 1, 0.667, 0.745, 0.22)
    end
    local a, z = Style.BRAND_SHAPE[1], Style.BRAND_SHAPE[2]
    s.from, s.to = { a[1], a[2], a[3], 1 }, { z[1], z[2], z[3], 1 }
    -- p: how far its top edge has drawn in (the opening).
    function s.DrawEdge(p) M.DrawAt(s.edge, p, s.edgeW or 0, s.from, s.to) end
    local function hover(on)
        M.Tween(s.glowKey, s.glowAt, on and 1 or 0, M.FAST, function(v)
            s.glowAt = v
            s.glow:SetAlpha(v)
            s.lift = 2 * v
            if s.Rest then s.Rest() end
        end)
    end
    s:SetScript("OnEnter", function() hover(true) end)
    s:SetScript("OnLeave", function()
        if not s:IsMouseOver() then hover(false) end
    end)
    s.Hover = hover
    return s
end

-- A quick action on the first slab: its name left, what a click does right.
-- item is one of the options' own button items, run as its button would.
local function newQuick(parent, item)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(Home.QUICK_H)
    b.item = item
    b.rule = tex(b, "BACKGROUND")
    b.rule:SetHeight(1)
    b.rule:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.rule:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
    W.Tint(b.rule, C.line)
    b.wash = tex(b, "BACKGROUND", 1)
    b.wash:SetAllPoints(b)
    b.wash:SetColorTexture(1, 1, 1, 0.045)
    b.wash:SetAlpha(0)
    -- b.flash is left to the options' own jump light (W.Flash).
    b.ran = tex(b, "BORDER")
    b.ran:SetAllPoints(b)
    b.ran:Hide()
    b.lit = tex(b, "BORDER", 1)
    b.lit:SetHeight(1)
    b.lit:SetPoint("LEFT", b, "BOTTOMLEFT", 0, 0)
    b.lit:Hide()
    b.label = W.Font(b, W.BODY, SIZE.body, INK.TEXT, "LEFT")
    b.label:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.label:SetText(T(item.label))
    b.text = W.Font(b, W.BODY, SIZE.small, INK.OFF, "RIGHT")
    b.text:SetPoint("RIGHT", b, "RIGHT", 0, 0)
    b.toneInk = INK.OFF
    local function word()
        local t = item.text
        if type(t) == "function" then return t() end
        return T(t or "")
    end
    b.at, b.key = 0, {}
    local a, z = Style.BRAND_SHAPE[1], Style.BRAND_SHAPE[2]
    local from, to = { a[1], a[2], a[3], 1 }, { z[1], z[2], z[3], 1 }
    local function draw(v)
        b.at = v
        b.wash:SetAlpha(v)
        M.DrawAt(b.lit, v, b:GetWidth() or 0, from, to)
        if v > 0.5 then Style.InkText(b.label, "TITLE") else Style.InkText(b.label, "TEXT") end
    end
    local function hover(on)
        M.Tween(b.key, b.at, on and 1 or 0, M.FAST, draw)
        if on then W.Tooltip(b, T(item.label), item.desc and T(item.desc)) else W.HideTooltip() end
    end
    b:SetScript("OnEnter", function() hover(true) end)
    b:SetScript("OnLeave", function() hover(false) end)
    b.OnSmartNavSelect = function() hover(true) end
    b.OnSmartNavDeselect = function() hover(false) end
    function b.Paint()
        b.text:SetText(word())
        W.TextColor(b.text, INK.OFF)
    end
    local function ran()
        Style.PaintAccent(b.ran, 0.35)
        M.Flash(b.ran, M.NORMAL)
        b.Paint()
    end
    if item.confirm then
        W.Confirm(b, word, function() DUI.SafeCall(item.func); ran() end)
    else
        b:SetScript("OnClick", function()
            DUI.SafeCall(item.func)
            ran()
        end)
        b:SetScript("PostClick", function() if DUI.Sound then DUI.Sound.Play("click") end end)
    end
    b.Paint()
    return b
end

-- One row of the list under the line.
local function newListRow(list, i)
    local R = Options.HOME_LIST_ROW_H
    local r = CreateFrame("Button", nil, list)
    r:SetHeight(R)
    r.i = i
    r.wash = tex(r, "BACKGROUND")
    r.wash:SetAllPoints(r)
    r.wash:SetColorTexture(1, 1, 1, 0.05)
    r.wash:Hide()
    r.bar = tex(r, "BORDER")
    r.bar:SetWidth(2)
    r.bar:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
    r.bar:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 0)
    W.TintDaylight(r.bar)
    r.bar:Hide()
    r.rule = tex(r, "BORDER", 1)
    r.rule:SetHeight(1)
    r.rule:SetPoint("BOTTOMLEFT", r, "TOPLEFT", Home.LINE.side, 0)
    r.rule:SetPoint("BOTTOMRIGHT", r, "TOPRIGHT", -Home.LINE.side, 0)
    W.Tint(r.rule, C.line)
    r.rule:Hide()
    r.path = W.Font(r, W.BODY, SIZE.small, INK.LABEL, "RIGHT")
    r.path:SetPoint("RIGHT", r, "RIGHT", -Home.LINE.side, 0)
    r.name = W.Font(r, W.BODY, SIZE.body, INK.TEXT, "LEFT")
    r.name:SetPoint("LEFT", r, "LEFT", Home.LINE.side, 0)
    r:RegisterForClicks("LeftButtonDown")
    r:SetScript("OnClick", function() list.Open(r.i) end)
    r:SetScript("OnEnter", function() list.Pick(r.i) end)
    return r
end

-- ---------------------------------------------------------------------
-- The page
-- ---------------------------------------------------------------------

local shown   -- the Home on screen, for Ctrl F

local function build(parent)
    local home = CreateFrame("Frame", nil, parent)
    home:SetSize(Home.W, Home.H)
    home.key = {}
    home.t = Home.OPEN
    home.query = ""

    -- The sky, the ground under the horizon, the stars and the glow.
    home.sky = home:CreateTexture(nil, "BACKGROUND", nil, -7)
    home.sky:SetTexture(DUI.MEDIA .. "home-sky.png")
    home.ground = tex(home, "BACKGROUND", -4)   -- over the glow: the glow stops at the horizon
    local g1, g2 = { Style.Warm(unpack(Home.GROUND[1])) }, { Style.Warm(unpack(Home.GROUND[2])) }
    Style.Gradient(home.ground, "VERTICAL", g2[1], g2[2], g2[3], 1, g1[1], g1[2], g1[3], 1)
    home.stars = {}
    for i = 1, #Home.STARS do
        local s = tex(home, "BACKGROUND", -6)
        local c = Home.STAR[3]
        s:SetVertexColor(c[1], c[2], c[3], Home.STAR[2])
        s:SetSize(Home.STAR[1], Home.STAR[1])
        home.stars[i] = s
    end
    home.glow = home:CreateTexture(nil, "BACKGROUND", nil, -5)
    home.glow:SetTexture(DUI.MEDIA .. "logo-sun-glow.png")
    home.glow:SetBlendMode("ADD")
    local gc = Home.GLOW.color
    home.glow:SetVertexColor(gc[1], gc[2], gc[3], 1)

    -- Everything that comes up out of the horizon is cut by it.
    home.horizon = clip(home)
    home.horizon:SetPoint("TOPLEFT", home, "TOPLEFT", 0, 0)
    home.sunFrame = CreateFrame("Frame", nil, home.horizon)
    home.sunFrame:SetAllPoints(home.horizon)
    home.sun = home.sunFrame:CreateTexture(nil, "ARTWORK")
    home.sun:SetTexture(DUI.MEDIA .. "logo-sun.png")
    home.sun:SetAlpha(Home.SUN.alpha)
    home.hillFrame = CreateFrame("Frame", nil, home.horizon)
    home.hillFrame:SetAllPoints(home.horizon)
    home.hillFrame:SetFrameLevel(home.sunFrame:GetFrameLevel() + 2)
    home.hills = home.hillFrame:CreateTexture(nil, "ARTWORK")
    home.hills:SetTexture(DUI.MEDIA .. "home-hills.png")
    home.rays = {}
    for i = 1, #Home.RAYS do
        local r = tex(home.hillFrame, "OVERLAY")
        r:SetHeight(Home.RAY_H)
        local c = Home.RAY_COLOR
        r:SetVertexColor(c[1], c[2], c[3], 1)
        home.rays[i] = r
    end

    -- The X, where the window's usual one sits.
    home.close = W.Close(home, function()
        local P = panel()
        if P and P.Frame() then M.Vanish(P.Frame()) end
    end, Home.CLOSE[1])

    -- The plaque; its word rises inside it.
    local Chrome = DUI.InstallerChrome
    local Pq = Home.PLAQUE
    home.plaque = Chrome.Plaque(home, Pq.h, Pq.slant, Pq.pad)
    Style.SetTextSize(home.plaque.text, Home.CAPS)
    home.plaque.text:SetAlpha(0)
    home.plaqueClip = clip(home.plaque)
    home.plaqueClip:SetAllPoints(home.plaque)
    home.plaqueWord = W.Font(home.plaqueClip, W.BODY, Home.CAPS, INK.LABEL, "CENTER")

    -- The greeting, a word at a time, each rising out of its own box.
    home.words = {}
    local function word(i)
        local wd = home.words[i]
        if wd then return wd end
        wd = { box = clip(home) }
        wd.fs = W.Font(wd.box, W.TITLE, Home.GREET.size, INK.TITLE, "LEFT")
        -- One word of the translated greeting each, so no piece reads as a whole
        -- translated line on its own.
        wd.fs.english = true
        home.words[i] = wd
        return wd
    end
    home.Word = word

    -- The facts line: profile, modules on, version, What's new.
    home.facts = CreateFrame("Frame", nil, home)
    home.facts:SetSize(600, 20)
    local function fact(color)
        local fs = W.Font(home.facts, W.BODY, SIZE.body, color, "LEFT")
        return fs
    end
    home.factBits = {
        profileLabel = fact(INK.LABEL), profile = fact(INK.VALUE), dot1 = fact(INK.OFF),
        count = fact(INK.VALUE), countLabel = fact(INK.LABEL), dot2 = fact(INK.OFF),
        versionLabel = fact(INK.LABEL), version = fact(INK.VALUE), dot3 = fact(INK.OFF),
    }
    local F = home.factBits
    F.profile.english, F.version.english = true, true
    F.profileLabel:SetText(L["Profile"])
    F.countLabel:SetText(" " .. L["modules on"])
    F.versionLabel:SetText(L["Version"])
    for _, k in ipairs({ "dot1", "dot2", "dot3" }) do F[k]:SetText("  \194\183  ") end
    home.news = W.Link(home.facts, SIZE.body, { own = true })
    home.news:SetScript("OnClick", function()
        local P = panel()
        if P then P.ShowSection("patchnotes") end
    end)
    home.countTip = CreateFrame("Frame", nil, home.facts)
    home.countTip:EnableMouse(true)
    home.countTip:SetScript("OnEnter", function(self) W.Tooltip(self, L["Modules on"], Options.ModuleList()) end)
    home.countTip:SetScript("OnLeave", W.HideTooltip)

    -- The line to type in, its fill and edges, and the outline the opening draws.
    local LN = Home.LINE
    home.lineHold = CreateFrame("Frame", nil, home.horizon)
    home.lineHold:SetFrameLevel(home.hillFrame:GetFrameLevel() + 2)
    home.lineHold:SetSize(LN.w, LN.h)
    local lf = home.lineHold
    lf.fill = tex(lf, "BACKGROUND")
    lf.fill:SetAllPoints(lf)
    W.Tint(lf.fill, C.stage, 0.84)
    lf.edges = {}
    for i, spec in ipairs({ { "TOPLEFT", "TOPRIGHT", true, C.cardLit }, { "BOTTOMLEFT", "BOTTOMRIGHT", true, C.cardEdge },
        { "TOPLEFT", "BOTTOMLEFT", false, C.cardEdge }, { "TOPRIGHT", "BOTTOMRIGHT", false, C.cardEdge } }) do
        local e = tex(lf, "BORDER")
        e:SetPoint(spec[1], lf, spec[1], 0, 0)
        e:SetPoint(spec[2], lf, spec[2], 0, 0)
        if spec[3] then e:SetHeight(1) else e:SetWidth(1) end
        W.Tint(e, spec[4])
        lf.edges[i] = e
    end
    -- The Daylight outline just outside: top and bottom draw in, the ends light
    -- as the line reaches them.
    local a, z = Style.BRAND_SHAPE[1], Style.BRAND_SHAPE[2]
    home.lineFrom, home.lineTo = { a[1], a[2], a[3], 1 }, { z[1], z[2], z[3], 1 }
    lf.outline = {}
    for i, side in ipairs({ "TOP", "BOTTOM" }) do
        local e = tex(lf, "OVERLAY")
        e:SetHeight(1)
        e:SetPoint("LEFT", lf, side .. "LEFT", -1, side == "TOP" and 0.5 or -0.5)
        lf.outline[i] = e
        local h = lf:CreateTexture(nil, "OVERLAY", nil, 1)
        h:SetTexture(DUI.MEDIA .. "glow.png")
        h:SetBlendMode("ADD")
        h:SetSize(30, 8)
        h:SetVertexColor(1, 0.85, 0.92, 1)
        h:Hide()
        lf.outline[i].head = h
    end
    lf.ends = {}
    for i, side in ipairs({ "LEFT", "RIGHT" }) do
        local e = tex(lf, "OVERLAY")
        e:SetWidth(1)
        e:SetPoint("TOP" .. side, lf, "TOP" .. side, side == "LEFT" and -1 or 1, 1)
        e:SetPoint("BOTTOM" .. side, lf, "BOTTOM" .. side, side == "LEFT" and -1 or 1, -1)
        local c = i == 1 and a or z
        e:SetVertexColor(c[1], c[2], c[3], 1)
        lf.ends[i] = e
    end
    lf.icon = W.Icon(lf, "ui-search.png", LN.icon, INK.LABEL)
    lf.icon:SetPoint("LEFT", lf, "LEFT", LN.side, 0)
    lf.keyHint = W.Font(lf, W.BODY, Home.CAPS, INK.OFF, "RIGHT")
    lf.keyHint:SetPoint("RIGHT", lf, "RIGHT", -LN.side, 0)
    lf.keyHint:SetText(L["Ctrl F"])
    -- Only for a keyboard: on a controller A on the line does the same.
    local function keyHint() lf.keyHint:SetShown(not (DUI.Pad and DUI.Pad.On())) end
    keyHint()
    DUI.On("PadChanged", keyHint)
    home.line = W.Input(lf, { height = LN.h, size = LN.text, hint = L["Type what you want to change"],
        onChange = function(text) home.Typed(text) end })
    local e = home.line
    e.bg:Hide(); e.edge:Hide(); e.lit:Hide()
    e:SetPoint("TOPLEFT", lf, "TOPLEFT", 0, 0)
    e:SetPoint("BOTTOMRIGHT", lf, "BOTTOMRIGHT", 0, 0)
    e:SetSize(LN.w, LN.h)
    e:SetTextInsets(LN.side + LN.icon + 10, LN.side + 10 + 40, 0, 0)
    W.TextColor(e, INK.TITLE)
    W.TextColor(e.hint, INK.LABEL)
    e.hint:ClearAllPoints()
    e.hint:SetPoint("LEFT", lf, "LEFT", LN.side + LN.icon + 10, 0)
    e.hint:SetPoint("RIGHT", lf.keyHint, "LEFT", -10, 0)
    -- The box never takes the keyboard by itself, so the character still moves
    -- with the window open: a click, Ctrl F or the controller's A gives it.
    home.lineHit = CreateFrame("Button", nil, lf)
    home.lineHit:SetAllPoints(lf)
    home.lineHit:SetFrameLevel(e:GetFrameLevel() + 2)
    home.lineHit:SetScript("OnClick", function() home.Focus() end)
    home.lineHit:SetScript("OnEnter", function() e.Ease() end)
    home.lineHit:SetScript("OnLeave", function() e.Ease() end)
    e:HookScript("OnEditFocusGained", function() home.lineHit:Hide() end)
    e:HookScript("OnEditFocusLost", function() home.lineHit:Show() end)
    -- On a controller the holder is the line's one stop: the box under it
    -- would be a second stop in the same spot, and A on it may not focus it.
    W.PadSkip(e)
    function home.lineHit.OnSmartNavSelect() e.padOn = true; e.Ease() end
    function home.lineHit.OnSmartNavDeselect() e.padOn = nil; e.Ease() end

    -- Six words to type with a click.
    home.chipRow = CreateFrame("Frame", nil, home.horizon)
    home.chipRow:SetAllPoints(home.horizon)
    home.chipRow:SetFrameLevel(home.hillFrame:GetFrameLevel() + 2)
    home.chips = {}
    for i, word in ipairs(Home.CHIPS) do
        local c = W.SlantTab(home.chipRow, L[word])
        c.word = L[word]
        c.FitWidth()
        c.under = tex(c, "OVERLAY")
        c.under:SetHeight(2)
        c.under:SetPoint("BOTTOM", c, "BOTTOM", 0, 1)
        Style.Gradient(c.under, "HORIZONTAL", 1, 0.627, 0.549, 1, 0.925, 0.431, 0.706, 1)
        c.under:Hide()
        c.underAt, c.underKey = 0, {}
        c:HookScript("OnEnter", function()
            M.Tween(c.underKey, c.underAt, 1, M.FAST, function(v)
                c.underAt = v
                c.under:SetWidth(math.max(0.01, (c:GetWidth() or 0) * 0.6 * v))
                c.under:SetShown(v > 0)
            end)
        end)
        c:HookScript("OnLeave", function()
            M.Tween(c.underKey, c.underAt, 0, M.FAST, function(v)
                c.underAt = v
                c.under:SetWidth(math.max(0.01, (c:GetWidth() or 0) * 0.6 * v))
                c.under:SetShown(v > 0)
            end)
        end)
        c:SetScript("OnClick", function() home.TypeWord(c.word) end)
        home.chips[i] = c
    end

    -- The three slabs, in one holder that dims under the list.
    home.slabRow = CreateFrame("Frame", nil, home)
    home.slabRow:SetAllPoints(home)
    home.slabs = { newSlab(home.slabRow, "topleft"), newSlab(home.slabRow, nil), newSlab(home.slabRow, "bottomright") }
    local pad = Home.SLAB.pad

    -- 1. Quick actions.
    local s1 = home.slabs[1]
    s1.title = W.Font(s1, W.BODY, Home.CAPS, INK.OFF, "LEFT")
    s1.title:SetPoint("TOPLEFT", s1, "TOPLEFT", pad[4], -pad[1])
    s1.title:SetText(Chrome.Spaced(L["Quick actions"]))
    home.quick = {}
    for i, item in ipairs(Options.HOME_QUICK or {}) do
        local q = newQuick(s1, item)
        q:SetPoint("TOPLEFT", s1, "TOPLEFT", pad[4], -(pad[1] + Home.CAPS + 6 + (i - 1) * Home.QUICK_H))
        q:SetPoint("TOPRIGHT", s1, "TOPRIGHT", -pad[2], -(pad[1] + Home.CAPS + 6 + (i - 1) * Home.QUICK_H))
        home.quick[i] = q
    end

    -- 2. Shared profiles, washed in the Daylight colors.
    local s2 = home.slabs[2]
    s2.wash = tex(s2, "BACKGROUND", 1)
    s2.wash:SetAllPoints(s2)
    Style.Gradient(s2.wash, "HORIZONTAL", a[1], a[2], a[3], 0.12, z[1], z[2], z[3], 0.06)
    s2.kicker = W.Font(s2, W.BODY, SIZE.small, INK.LABEL, "LEFT")
    s2.kicker:SetPoint("TOPLEFT", s2, "TOPLEFT", pad[4], -pad[1])
    s2.kicker:SetText(L["Shared by players"])
    s2.title = W.Font(s2, W.TITLE, 20, INK.TITLE, "LEFT")
    s2.title:SetPoint("TOPLEFT", s2.kicker, "BOTTOMLEFT", 0, -3)
    s2.title:SetText(DUI.GradientText(L["Find your perfect setup"]))
    s2.text = W.Font(s2, W.BODY, SIZE.small, INK.TEXT, "LEFT")
    s2.text:SetPoint("TOPLEFT", s2.title, "BOTTOMLEFT", 0, -6)
    s2.text:SetWordWrap(true)
    s2.text:SetSpacing(4)
    s2.text:SetJustifyV("TOP")
    s2.text:SetText(L["Ready-made profiles from other Daylight UI players."])
    local P = panel()
    home.browse = P.SupportButton(s2, L["Browse profiles"], function() P.ShowProfilesSite() end, 32, 120)
    home.browse:SetPoint("TOPLEFT", s2.text, "BOTTOMLEFT", 0, -12)
    home.import = W.Link(s2, SIZE.small, { own = true })
    home.import.SetLabel(DUI.GradientText(L["Import one here"]))
    home.import:SetPoint("TOPLEFT", home.browse, "BOTTOMLEFT", 0, -8)
    home.import:SetScript("OnClick", function() P.Show("profiles") end)

    -- 3. Support.
    local s3 = home.slabs[3]
    s3.kicker = W.Font(s3, W.BODY, SIZE.small, INK.LABEL, "LEFT")
    s3.kicker:SetPoint("TOPLEFT", s3, "TOPLEFT", pad[4], -pad[1])
    s3.kicker:SetText(L["Support Daylight UI"])
    s3.text = W.Font(s3, W.BODY, SIZE.body, INK.TEXT, "LEFT")
    s3.text:SetPoint("TOPLEFT", s3.kicker, "BOTTOMLEFT", 0, -3)
    s3.text:SetWordWrap(true)
    s3.text:SetJustifyV("TOP")
    s3.text:SetText(L["Thank you for making DaylightUI possible."])
    home.vip = P.SupportButton(s3, L["Be a VIP supporter"], function() P.ShowPatreon() end, 26, 60)
    home.vip:SetPoint("TOPLEFT", s3.text, "BOTTOMLEFT", 0, -10)
    home.tip = P.SupportButton(s3, L["Tip Daylight"], function() P.ShowKofi() end, 26, 60)
    home.tip:SetPoint("TOPLEFT", home.vip, "BOTTOMLEFT", 0, -6)
    home.tip.heart = W.Icon(home.tip, "ui-heart.png", 8, Style.BRAND_SHAPE[2], "OVERLAY")
    home.tip:SetWidth((home.tip:GetWidth() or 60) + 15)
    if home.tip.text then
        home.tip.text:ClearAllPoints()
        home.tip.text:SetPoint("CENTER", home.tip, "CENTER", 7.5, 0)
        home.tip.heart:SetPoint("RIGHT", home.tip.text, "LEFT", -7, 0)
    end
    home.donors = P.SupportButton(s3, L["Top Donators"], function() P.Show(P.DONATORS) end, 26, 60)
    home.donors:SetPoint("TOPLEFT", home.tip, "BOTTOMLEFT", 0, -6)

    -- The list under the line, in front of the words and slabs.
    local list = CreateFrame("Frame", nil, home)
    home.list = list
    list:SetFrameLevel(home.slabRow:GetFrameLevel() + 20)
    list:SetPoint("TOPLEFT", lf, "BOTTOMLEFT", 0, 0)
    list:SetSize(LN.w, 1)
    list:Hide()
    list.fill = tex(list, "BACKGROUND")
    list.fill:SetAllPoints(list)
    W.Tint(list.fill, C.stage, 0.96)
    list.edges = {}
    for i, spec in ipairs({ { "TOPLEFT", "BOTTOMLEFT", false }, { "TOPRIGHT", "BOTTOMRIGHT", false },
        { "BOTTOMLEFT", "BOTTOMRIGHT", true } }) do
        local ed = tex(list, "BORDER")
        ed:SetPoint(spec[1], list, spec[1], 0, 0)
        ed:SetPoint(spec[2], list, spec[2], 0, 0)
        if spec[3] then ed:SetHeight(1) else ed:SetWidth(1) end
        W.Tint(ed, C.cardEdge)
        list.edges[i] = ed
    end
    list.rows = {}
    list.hits, list.shownHits, list.pick, list.h = {}, {}, 1, 0
    list.key, list.hKey = {}, {}

    -- Ctrl F gives the line the keyboard while Home is on screen.
    DUI.Win.Keys(home, function(key)
        if key == "F" and IsControlKeyDown() then return home.Focus() end
        return false
    end)
    home:SetScript("OnShow", function()
        shown = home
        DUI.Win.KeysOn(home, true)
        home.Play()
    end)
    home:SetScript("OnHide", function()
        DUI.Win.KeysOn(home, false)
        if shown == home then shown = nil end
        -- Left mid-opening: its clock stops and it rests as settled.
        M.Tween(home.key, 0, 0, 0)
        home.waiting = nil
        home.line:SetText("")
        home.Place(Home.OPEN)
    end)
    shown = home
    return home
end

-- The rest of the page's behavior, apart so NewHome stays readable.
local function wire(home)
    local list = home.list
    local R = Options.HOME_LIST_ROW_H

    function home.Focus()
        if not home:IsVisible() then return false end
        home.line:SetFocus()
        return true
    end

    -- A chip types its word: the list opens, and the line keeps the keyboard.
    function home.TypeWord(word)
        home.Hurry()
        home.line:SetText(word)
        home.line:SetFocus()
        if home.line.SetCursorPosition then home.line:SetCursorPosition(#word) end
    end

    function home.Typed(text)
        local q = string.lower((text or ""):match("^%s*(.-)%s*$"))
        if q ~= "" then home.Hurry() end
        home.query = q
        list.Fill(q)
        -- B clears the line while it holds words (the options window's keys).
        local P = panel()
        if P and DUI.Pad and DUI.Pad.On() then DUI.Pad.Refresh(P.Frame()) end
    end

    -- Row i (1..n, then "See all"), lit; the first is picked on every new letter.
    function list.Pick(i)
        list.pick = i
        for j, r in ipairs(list.rows) do
            local on = j == i and r:IsShown() and not r.empty
            r.wash:SetShown(on)
            r.bar:SetShown(on and not r.all)
            if not r.all and not r.empty then
                if on then Style.InkText(r.name, "TITLE") else Style.InkText(r.name, "TEXT") end
            end
        end
    end

    -- How many pickable rows show (the hits, then "See all").
    function list.Count()
        local n = #list.shownHits
        if #list.hits > 0 then n = n + 1 end
        return n
    end

    function list.Open(i)
        i = i or list.pick
        local P = panel()
        if not P then return end
        local hit = list.shownHits[i]
        local q = home.query
        home.line:ClearFocus()
        if hit then
            local keys = {}
            if hit.item.key then keys[1] = hit.item.key end
            P.OpenResult(hit.page.id, keys)
        elseif #list.hits > 0 then
            P.ShowResults(q)
        end
    end

    local function row(i)
        local r = list.rows[i]
        if not r then
            r = newListRow(list, i)
            list.rows[i] = r
        end
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -(4 + (i - 1) * R + (r.all and 4 or 0)))
        r:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, -(4 + (i - 1) * R + (r.all and 4 or 0)))
        r:SetWidth(Home.LINE.w)
        return r
    end

    -- New rows fade in and lift 6 px, the first five stepped, the rest together;
    -- rows that stay don't move. The height glides to fit. One clock for all.
    local STEP, LIFT = 0.015, 6
    local function playRows(fresh)
        local list_ = list
        local from, to = list_.h, list_.goal
        M.Clock(list_.key, M.FAST + 5 * STEP, function(s)
            local p = out3(clamp(s / M.FAST))
            list_.h = from + (to - from) * p
            list_:SetHeight(math.max(1, list_.h))
            for i, r in ipairs(list_.rows) do
                if fresh[r] then
                    local q = clamp((s - math.min(i - 1, 5) * STEP) / M.FAST)
                    r:SetAlpha(sine(q))
                    local y = 4 + (i - 1) * R + (r.all and 4 or 0)
                    r:ClearAllPoints()
                    r:SetPoint("TOPLEFT", list_, "TOPLEFT", 0, -(y + LIFT * (1 - out3(q))))
                    r:SetPoint("TOPRIGHT", list_, "TOPRIGHT", 0, -(y + LIFT * (1 - out3(q))))
                end
            end
        end, function()
            list_.h = to
            list_:SetHeight(math.max(1, to))
        end)
    end

    local function dim(on)
        local a = on and Home.DIM or 1
        M.AlphaTo(home.chipRow, a, M.FAST)
        M.AlphaTo(home.slabRow, a, on and M.FAST or M.NORMAL)
    end

    function list.Close()
        if not list.open then return end
        list.open = false
        list.hits, list.shownHits = {}, {}
        dim(false)
        local from = list.h
        M.Clock(list.key, M.FAST, function(s)
            local p = clamp(s / M.FAST)
            list.h = from * (1 - p * p * p)
            list:SetHeight(math.max(1, list.h))
            list:SetAlpha(1 - p)
        end, function()
            list.h = 0
            list:Hide()
            list:SetAlpha(1)
        end)
    end

    function list.Fill(q)
        if q == "" then return list.Close() end
        local hits = Options.Rank(Options.Search(q), q)
        local was = {}
        for i, hit in ipairs(list.shownHits) do was[hit.item] = list.rows[i] end
        list.hits = hits
        local shownHits = {}
        for i = 1, math.min(#hits, Options.HOME_LIST_ROWS) do shownHits[i] = hits[i] end
        list.shownHits = shownHits
        local fresh, n = {}, 0
        for i, hit in ipairs(shownHits) do
            local r = row(i)
            r.all, r.empty = nil, nil
            r.rule:Hide()
            local name = T(Options.Label and Options.Label(hit.item) or hit.item.label or "")
            r.name:SetText(litName(name, q))
            r.path:SetText(Options.Path(hit))
            -- Both too long: the path gives way first, cut with "...".
            local room = Home.LINE.w - 2 * Home.LINE.side - width(r.name) - 16
            r.path:SetWidth(math.max(40, room))
            r:Show()
            if was[hit.item] ~= r then fresh[r] = true end
            n = i
        end
        local function extra(text, isAll)
            n = n + 1
            local r = row(n)
            local old = r.all or r.empty
            r.all, r.empty = isAll or nil, (not isAll) or nil
            r.rule:SetShown(isAll and n > 1)
            if isAll then
                r.name:SetText(DUI.GradientText(text))
                r.path:SetText(L["Enter"])
                Style.InkText(r.path, "OFF")
                r.path:SetWidth(80)
            else
                r.name:SetText(text)
                Style.InkText(r.name, "LABEL")
                r.path:SetText("")
            end
            r:Show()
            if not old or not list.open then fresh[r] = true end
            row(n)
        end
        if #hits == 0 then
            extra(L["No settings match."], false)
        elseif #hits == 1 then
            extra(L["See the result"], true)
        else
            extra(string.format(L["See all %d results"], #hits), true)
        end
        for i = n + 1, #list.rows do list.rows[i]:Hide() end
        for i = 1, #shownHits do Style.InkText(list.rows[i].path, "LABEL") end
        local tall = 4 + n * R + 4 + ((#hits > 0 and n > 1) and 4 or 0)
        list.goal = tall
        local opening = not list.open
        list.open = true
        if opening then
            list.h = 0
            list:SetAlpha(1)
            list:SetHeight(1)
            list:Show()
            dim(true)
            home.Hurry()
        end
        if not M.On() then
            for r in pairs(fresh) do r:SetAlpha(1) end
            list.h = tall
            list:SetHeight(tall)
            M.Tween(list.key, 0, 0, 0)
        else
            for r in pairs(fresh) do r:SetAlpha(0) end
            playRows(fresh)
        end
        list.Pick(1)
    end

    -- Keys on the line: arrows walk the list, Enter opens, Escape clears, then
    -- leaves the line, then (the box no longer holding the keyboard) the
    -- window's own Escape closes it.
    local e = home.line
    e:SetScript("OnArrowPressed", function(_, key)
        if not list.open then return end
        local n = list.Count()
        if n == 0 then return end
        if key == "DOWN" then list.Pick(list.pick % n + 1)
        elseif key == "UP" then list.Pick((list.pick - 2) % n + 1) end
    end)
    e:SetScript("OnEnterPressed", function()
        if list.open and list.Count() > 0 then list.Open() end
    end)
    e:SetScript("OnEscapePressed", function(self)
        if (self:GetText() or "") ~= "" then self:SetText("") else self:ClearFocus() end
    end)
end

-- ---------------------------------------------------------------------
-- Layout and the opening's clock
-- ---------------------------------------------------------------------

local SLAB_TEXTS = { "kicker", "title", "text" }

-- Every piece's resting spot for a page w x h (the first screen's height).
local function layout(home, w, h)
    local S, LN = Home.SLAB, Home.LINE
    local mid = w / 2
    local lay = { w = w, h = h, mid = mid }
    lay.line = { x = math.floor(mid - LN.w / 2), y = LN.y }
    -- The words to click, centered on one line.
    local total, widths = 0, {}
    for i, c in ipairs(home.chips) do
        c.FitWidth()
        widths[i] = c:GetWidth() or 0
        total = total + widths[i] + (i > 1 and Home.CHIP_GAP or 0)
    end
    lay.chips = {}
    local x = math.floor(mid - total / 2)
    for i = 1, #home.chips do
        lay.chips[i] = x
        x = x + widths[i] + Home.CHIP_GAP
    end
    -- The slabs share the width in the drawn ratio.
    local room = w - 2 * S.side - 2 * S.gap
    local sum = S.ratio[1] + S.ratio[2] + S.ratio[3]
    lay.slabs = {}
    x = S.side
    for i = 1, 3 do
        local sw = math.floor(room * S.ratio[i] / sum + 0.5)
        if i == 3 then sw = w - S.side - x end
        lay.slabs[i] = { x = x, w = sw }
        x = x + sw + S.gap
    end
    home.lay = lay
end

-- The greeting: this hour's words, then the name in its class color. A long
-- name steps the size down, then is cut with "...".
local function layGreeting(home, w)
    local I = DUI.Installer
    local G = Home.GREET
    local words, name = "%s", ""
    if I and I.GreetingParts then words, name = I.GreetingParts() end
    local before, after = words:match("^(.-)%%s(.*)$")
    before, after = before or words, after or ""
    local parts = {}
    for piece in before:gmatch("%S+") do parts[#parts + 1] = piece end
    parts[#parts + 1] = name .. after
    home.nameIndex = #parts
    for i = #parts + 1, #home.words do home.words[i].box:Hide() end
    local room = w - 2 * G.x
    local function measure(size)
        local x, sp = 0, math.floor(size * 0.28)
        for i, text in ipairs(parts) do
            local wd = home.Word(i)
            wd.fs:SetWidth(0)
            Style.SetTextSize(wd.fs, size)
            wd.fs:SetText(text)
            wd.w = math.ceil(width(wd.fs))
            wd.x = x
            x = x + wd.w + (i < #parts and sp or 0)
        end
        return x
    end
    local size = G.size
    local need = measure(size)
    for _, smaller in ipairs(G.small) do
        if need <= room then break end
        size = smaller
        need = measure(size)
    end
    local last = home.words[#parts]
    if need > room then
        -- Still too long: the name is cut to what's left.
        last.w = math.max(0, room - last.x)
        last.fs:SetWidth(last.w)
    end
    home.greetSize = size
    for i = 1, #parts do
        local wd = home.words[i]
        wd.box:Show()
        wd.box:ClearAllPoints()
        wd.box:SetPoint("TOPLEFT", home, "TOPLEFT", G.x + wd.x, -G.y)
        wd.box:SetSize(math.max(1, wd.w + 4), G.h)
    end
    home.greetWidth = math.min(need, room)
end

local function layFacts(home)
    local F = home.factBits
    local x = 0
    local function put(fs)
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", home.facts, "LEFT", x, 0)
        x = x + width(fs)
    end
    put(F.profileLabel); x = x + 4; put(F.profile); put(F.dot1)
    put(F.count)
    home.countTip:ClearAllPoints()
    home.countTip:SetPoint("LEFT", home.facts, "LEFT", x - width(F.count), 0)
    put(F.countLabel)
    home.countTip:SetSize(math.max(1, width(F.count) + width(F.countLabel)), 18)
    put(F.dot2); put(F.versionLabel); x = x + 4; put(F.version); put(F.dot3)
    home.news:ClearAllPoints()
    home.news:SetPoint("LEFT", home.facts, "LEFT", x, 0)
    home.facts:SetWidth(x + (home.news:GetWidth() or 0))
end

local function moduleCount()
    local on, all = 0, 0
    for _, mod in DUI.Modules() do
        all = all + 1
        if mod.enabled then on = on + 1 end
    end
    return on, all
end
Home.ModuleCount = moduleCount

-- Places every piece as it is t seconds into the opening.
local function place(home, t)
    home.t = t
    local lay = home.lay
    if not lay then return end
    local w, mid = lay.w, lay.mid
    local A, RISE = Home.AT, Home.RISE

    -- Sky and ground stretch to the page; the stars spread with it.
    home.sky:ClearAllPoints()
    home.sky:SetPoint("TOPLEFT", home, "TOPLEFT", 0, 0)
    home.sky:SetSize(w, Home.HORIZON)
    home.ground:ClearAllPoints()
    home.ground:SetPoint("TOPLEFT", home, "TOPLEFT", 0, -Home.HORIZON)
    home.ground:SetSize(w, math.max(1, (home:GetHeight() or Home.H) - Home.HORIZON))
    for i, s in ipairs(home.stars) do
        local at = Home.STARS[i]
        s:ClearAllPoints()
        s:SetPoint("TOPLEFT", home, "TOPLEFT", math.floor(at[1] * w / Home.W), -at[2])
    end
    home.horizon:SetSize(w, Home.HORIZON)
    home.hills:ClearAllPoints()
    home.hills:SetPoint("TOPLEFT", home.horizon, "TOPLEFT", 0, -Home.HILLS_Y)
    home.hills:SetSize(w, Home.HORIZON - Home.HILLS_Y)

    -- The horizon lines slide in from the left, the lower one first.
    for i, r in ipairs(home.rays) do
        local spec = Home.RAYS[i]
        local p = along(t, spec.at, M.FAST)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", home.horizon, "TOPLEFT", mid + spec.dx - RISE.rays * (1 - out3(p)), -spec.y)
        r:SetWidth(spec.w)
        r:SetAlpha(spec.alpha * out3(p))
    end

    -- The sun rises from behind the horizon.
    local SU, art = Home.SUN, Home.SUN_ART
    local k = SU.w / art[5]
    local sunUp = out3(along(t, A.sun, M.SLOW))
    home.sun:SetSize(art[1] * k, art[2] * k)
    home.sun:ClearAllPoints()
    home.sun:SetPoint("TOPLEFT", home.sunFrame, "TOPLEFT", mid - SU.w / 2 - art[3] * k,
        -(SU.y - art[4] * k + RISE.sun * (1 - sunUp)))

    -- The glow blooms to 1.3 times its size, then rests.
    local GL = Home.GLOW
    local bloom = sine(along(t, A.glow, M.NORMAL)) - sine(along(t, A.glow + M.NORMAL, M.SLOW))
    local gk = 1 + 0.3 * bloom
    home.glow:SetSize(GL.w * gk, GL.h * gk)
    home.glow:ClearAllPoints()
    home.glow:SetPoint("CENTER", home, "TOPLEFT", mid, -GL.cy)
    home.glow:SetAlpha(GL.alpha)

    -- The line fades in at once and comes up out of the ground.
    local lf = home.lineHold
    lf:SetAlpha(sine(along(t, A.line, M.FAST)))
    lf:ClearAllPoints()
    lf:SetPoint("TOPLEFT", home.horizon, "TOPLEFT", lay.line.x,
        -(lay.line.y + RISE.line * (1 - out3(along(t, A.sun, M.SLOW)))))
    -- Its outline draws in left to right, a bright head on its front.
    local op = M.InOut(along(t, A.outline, M.SLOW))
    for _, e in ipairs(lf.outline) do
        M.DrawAt(e, op, Home.LINE.w + 2, home.lineFrom, home.lineTo, e.head, 1)
    end
    lf.ends[1]:SetAlpha(op > 0 and 1 or 0)
    lf.ends[2]:SetAlpha(op >= 1 and 1 or 0)

    -- The plaque's word rises into its frame.
    local Pq = Home.PLAQUE
    home.plaque:ClearAllPoints()
    home.plaque:SetPoint("TOPLEFT", home, "TOPLEFT", Pq.x, -Pq.y)
    home.plaqueWord:ClearAllPoints()
    home.plaqueWord:SetPoint("CENTER", home.plaqueClip, "CENTER", 0, -RISE.plaque * (1 - out3(along(t, A.plaque, M.SLOW))))

    -- The greeting, a word at a time; words past the third come with it.
    for i, wd in ipairs(home.words) do
        if wd.box:IsShown() then
            local at = A.words[math.min(i, #A.words)]
            if i == home.nameIndex then at = A.words[#A.words] end
            local p = out3(along(t, at, M.SLOW))
            wd.fs:ClearAllPoints()
            wd.fs:SetPoint("TOPLEFT", wd.box, "TOPLEFT", 0, -(RISE.words * (1 - p)))
        end
    end

    -- The facts fade in and lift; the module count ticks up from 0.
    local fp = along(t, A.facts, M.NORMAL)
    home.facts:SetAlpha(sine(fp))
    home.facts:ClearAllPoints()
    home.facts:SetPoint("TOPLEFT", home, "TOPLEFT", Home.FACTS.x, -(Home.FACTS.y + RISE.facts * (1 - out3(fp))))
    if t >= A.facts and not home.counted then
        home.counted = true
        local on, all = moduleCount()
        M.CountTo(home.factBits.count, on, function(n) return string.format("%d / %d", n, all) end, M.SLOW)
    end

    -- The words to click come up out of the ground, one after another.
    for i, c in ipairs(home.chips) do
        local p = along(t, A.chips + (i - 1) * A.chipStep, M.NORMAL)
        c:SetAlpha(sine(p))
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", home.chipRow, "TOPLEFT", lay.chips[i], -(Home.CHIP_Y + RISE.chips * (1 - out3(p))))
    end

    -- The slabs fade in and travel up; each top edge draws in as it comes.
    for i, s in ipairs(home.slabs) do
        local at = A.slabs[i]
        local p = along(t, at, M.SLOW)
        local sl = lay.slabs[i]
        s:SetAlpha(sine(p))
        s.Lay(sl.w, Home.SLAB.h)
        s.restY = Home.SLAB.y
        s.restX = sl.x
        s.rise = RISE.slabs * (1 - out3(p))
        function s.Rest()
            s:ClearAllPoints()
            s:SetPoint("TOPLEFT", home.slabRow, "TOPLEFT", s.restX, -(s.restY + s.rise - (s.lift or 0)))
        end
        s.Rest()
        s.DrawEdge(out3(along(t, at, M.NORMAL)))
        -- Text that wraps is held to the slab's width, so a narrow page wraps it.
        local pad = Home.SLAB.pad
        if s.text then s.text:SetWidth(math.max(1, sl.w - pad[4] - pad[2])) end
        -- Each text gets its measured height, so whatever hangs under it sits
        -- under its last line, however many lines it wraps to.
        for _, k in ipairs(SLAB_TEXTS) do
            local fs = s[k]
            if fs then
                fs:SetHeight(0)
                fs:SetHeight(math.max(1, fs:GetStringHeight() or 0))
            end
        end
    end

    home.close:ClearAllPoints()
    home.close:SetPoint("TOPRIGHT", home, "TOPRIGHT", -Home.CLOSE[3], -Home.CLOSE[2])
end

-- Lays Home out for a page w wide whose first screen is h tall, at its current
-- moment in the opening.
local function fit(home, w, h)
    w = math.max(1, math.floor(w))
    h = math.max(Home.H, math.floor(h))
    home:SetSize(w, h)
    layout(home, w, h)
    layGreeting(home, w)
    place(home, home.t or Home.OPEN)
end

local function paint(home)
    local F = home.factBits
    local C2 = DUI.InstallerChrome
    home.plaque.Set(C2.Spaced(T(DUI.OptionsNav and DUI.OptionsNav.LabelOf and DUI.OptionsNav.LabelOf("home") or "Home")))
    home.plaqueWord:SetText(home.plaque.text:GetText())
    F.profile:SetText(DUI.DB.ActiveName() or "")
    F.version:SetText(tostring(DUI.VERSION or ""))
    local r, g, b = Style.Pop()
    F.count:SetTextColor(r, g, b, 1)
    if not home.counted or not M.Running(F.count.__duiCountKey or F) then
        local on, all = moduleCount()
        F.count:SetText(string.format("%d / %d", on, all))
    end
    home.news.SetLabel(DUI.GradientText(L["What's new"]))
    for _, q in ipairs(home.quick) do q.Paint() end
    layFacts(home)
    if home.lay then layGreeting(home, home.lay.w) end
end

-- Methods every Home has. Kept on the frame so the page row, the tests and
-- the snapshot tool reach them.
function Options.NewHome(parent)
    local home = build(parent)
    wire(home)
    function home.Place(t) place(home, t or home.t or Home.OPEN) end
    function home.Fit(w, h) fit(home, w, h) end
    function home.Paint() paint(home) end
    -- Plays the opening from its first moment, starting on the next frame so a
    -- slow window-opening frame can't eat its start. Repeat calls before then
    -- start it once.
    function home.Play()
        home.counted = false
        home.hurried = false
        M.CountTo(home.factBits.count, 0, function(n)
            local _, all = moduleCount()
            return string.format("%d / %d", n, all)
        end)
        if not M.On() then return home.Place(Home.OPEN) end
        M.Tween(home.key, 0, 0, 0)
        home.Place(0)
        if home.waiting then return end
        home.waiting = true
        C_Timer.After(0, function()
            if not home.waiting then return end
            home.waiting = nil
            if not home:IsVisible() then return home.Place(Home.OPEN) end
            M.Clock(home.key, Home.OPEN, function(s) place(home, s) end)
            if home.hurried then M.Hurry(home.key) end
        end)
    end
    -- The player acted: whatever is left of the opening runs 8 times faster.
    function home.Hurry()
        if home.t >= Home.OPEN and not home.waiting then return end
        home.hurried = true
        M.Hurry(home.key)
    end
    function home.Opening() return home.waiting == true or M.Running(home.key) end
    -- What the D-pad stops on, top to bottom.
    function home.PadStops()
        local out = { home.lineHit }
        for _, c in ipairs(home.chips) do out[#out + 1] = c end
        for _, q in ipairs(home.quick) do out[#out + 1] = q end
        out[#out + 1] = home.browse
        out[#out + 1] = home.import
        out[#out + 1] = home.vip
        out[#out + 1] = home.tip
        out[#out + 1] = home.donors
        return out
    end
    home.Fit(Home.W, Home.H)
    home.Paint()
    home.Play()
    return home
end

-- The quick action on Home showing item, for a jump from search to light.
function Home.LightFor(item)
    local h = Home.Current()
    if not h then return nil end
    for _, q in ipairs(h.quick) do
        if q.item == item then return q end
    end
end

-- The Home on screen, if any.
function Home.Current()
    if shown and shown:IsVisible() then return shown end
    return nil
end

-- Gives Home's line the keyboard when Home is on screen (Ctrl F). Returns true
-- when it did.
function Home.Focus()
    local h = Home.Current()
    return h ~= nil and h.Focus() or false
end
