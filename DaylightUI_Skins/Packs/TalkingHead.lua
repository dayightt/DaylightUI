-- Retail's talking head (an NPC speaking to you on screen) in the unit frames'
-- look: an angled bar with the words, the name on a tab, and the live head
-- standing up out of the bar. A line along the bottom fills while the voice
-- line plays, and a small diamond per line shows how far the talk is.
--
-- The game keeps doing the work: when to show, the voice, the head and its
-- animation, the clicks that close it, its Edit Mode place. The bar is a child of the
-- game's frame, which toasts stack on, so the small version sizes it down. Its methods
-- are never called or hooked from here: that would taint the frames the game
-- lays out along the bottom of the screen.

local _, ns = ...
local DUI = DaylightUI
local L = DUI.L
local Style, Pixel, Motion = DUI.Style, DUI.Pixel, DUI.Motion
local isSecret = DUI.IsSecret

local Head = {
    BOX_W = 570, BOX_H = 155,   -- the game's frame
    LEFT = 27, BOTTOM = 4,      -- the bar's corner in it
    W = 516, H = 96, CUT = 20,
    MODEL_W = 142, STANDS = 52, -- the head's width, and how far it stands above the bar
    RISE = 34,                  -- how far it comes up as it arrives
    GLOW_W = 184, GLOW_H = 132, GLOW_Y = 6, GLOW = 0.27,
    SIDE_FADE = 60, TAIL = 40,  -- the head melts into the bar on its right
    FOOT_FADE = 34, FOOT = 0.85, -- and toward the voice line
    TAB_X = 142, TAB_UP = 21, TAB_H = 27, TAB_CUT = 7, TAB_PAD = 12, TAB_END = 20, NAME_MAX = 280,
    NAME_SIZE = Style.SIZE.head,
    PIP = 7, PIP_STEP = 11, PIP_GAP = 18, MAX_PIPS = 8, HOLLOW = 0.55,
    TEXT_X = 158, TEXT_RIGHT = 44, LEADING = 2, TEXT_AIR = 4,
    SIZES = { Style.SIZE.head, Style.SIZE.body, Style.SIZE.small },
    LINE = 6,                   -- the voice line's height
    CLOSE_X = 22, CLOSE_Y = 18,
    -- What is drawn over what, in levels above the game's frame.
    TAB = 2, PANEL = 3, MODEL = 4, SHADE = 5, VOICE = 6, WORDS = 7, X = 8,
    FROM = 0.55,                -- the bar opens from this share of its width
    LATE = 0.12,                -- the head, tab and words follow the bar by this
    -- The game fades its head in over 0.75 s and everything out over 1 s.
    GAME_IN = 0.75, GAME_OUT = 1,
    SNAP = 50,                  -- its fades with motion effects off, times faster
    first = 0,                  -- the number the game gives a talk's first line
    rises = 0,
}
ns.TalkingHead = Head

-- The small version. Its bar grows with the words, up to MAX_H, so the words stay
-- readable. The tab over the tallest bar still fits the game's frame.
Head.SMALL = setmetatable({
    BOX_W = 360, BOX_H = 122, LEFT = 10,
    W = 340, H = 58, MAX_H = 100, CUT = 12,
    MODEL_W = 88, STANDS = 34, RISE = 22,
    GLOW_W = 116, GLOW_H = 84, GLOW_Y = 4,
    SIDE_FADE = 38, TAIL = 24, FOOT_FADE = 22,
    TAB_X = 88, TAB_UP = 17, TAB_H = 22, TAB_CUT = 6, TAB_PAD = 11, TAB_END = 14, NAME_MAX = 130,
    NAME_SIZE = Style.SIZE.body, PIP_GAP = 10,
    TEXT_X = 100, TEXT_RIGHT = 34, TEXT_AIR = 5,
    SIZES = { Style.SIZE.small, Style.SIZE.tiny },
    LINE = 4, CLOSE_X = 17, CLOSE_Y = 14,
}, { __index = Head })

if not DUI.IS_RETAIL then return end

local Engine, Kit = ns.Engine, ns.Kit
Head.size = Head.SIZES[1]

-- The numbers of the version the player picked.
local function dims() return DUI:Get("Skins", "talkingHeadSize") == "small" and Head.SMALL or Head end

local function plain(v) return type(v) ~= "nil" and not isSecret(v) end
local function count(v) return (plain(v) and type(v) == "number") and v or nil end

-- ---------------------------------------------------------------------
-- The pieces, shared by the live one, its fading copy and the sample
-- ---------------------------------------------------------------------

local function layer(f, parent, up)
    local h = CreateFrame("Frame", nil, parent)
    h:SetFrameLevel(f.base + up)
    h:EnableMouse(false)
    return h
end

local function build(parent)
    local f = CreateFrame("Frame", nil, parent)
    f.base = parent:GetFrameLevel()
    f:SetFrameLevel(f.base)
    f:EnableMouse(false)
    f.keys = { intro = {}, alpha = {}, tab = {}, tall = {} }
    f.d = dims()
    f.pips = {}
    -- From back to front: glow, tab, panel, the head, shade, voice line, words.
    f.glow = f:CreateTexture(nil, "BACKGROUND")
    f.glow:SetTexture(DUI.MEDIA .. "char-glow.png")
    f.glow:SetBlendMode("ADD")
    f.tab = layer(f, f, Head.TAB)
    Kit.Shell(f.tab, "window")
    f.name = Style.Text(f.tab, Style.SIZE.head, "LEFT")
    f.name:SetWordWrap(false)
    f.count = Style.Text(f.tab, Style.SIZE.small, "LEFT")
    f.panel = layer(f, f, Head.PANEL)
    Kit.Shell(f.panel, "window")
    f.shade = layer(f, f.panel, Head.SHADE)
    f.shade:SetAllPoints(f.panel)
    f.side = f.shade:CreateTexture(nil, "ARTWORK")
    f.tail = f.shade:CreateTexture(nil, "ARTWORK")
    f.foot = f.shade:CreateTexture(nil, "ARTWORK")
    for _, t in ipairs({ f.side, f.tail, f.foot }) do t:SetTexture("Interface\\Buttons\\WHITE8X8") end
    f.bar = Style.Bar(f.panel)
    f.bar:SetFrameLevel(f.base + Head.VOICE)
    Style.Clip(f.panel, f.bar:GetStatusBarTexture(), "inner")
    Style.Clip(f.panel, Style.BarBack(f.bar), "inner")
    f.words = layer(f, f.panel, Head.WORDS)
    f.words:SetAllPoints(f.panel)
    f.text = Style.Text(f.words, Style.SIZE.head, "LEFT")
    f.text:SetSpacing(Head.LEADING)
    f.text:SetWordWrap(true)
    return f
end

local function edge(f) return Pixel.Px(f.panel, Style.BorderPx(f.panel)) end

local function layoutTab(f)
    local tab, d = f.tab, f.d
    local x = d.TAB_PAD
    local w = f.name:GetStringWidth()
    w = (plain(w) and type(w) == "number") and math.min(w, d.NAME_MAX) or d.NAME_MAX / 2
    f.name:SetWidth(math.ceil(w) + 1)
    f.name:ClearAllPoints()
    f.name:SetPoint("LEFT", tab, "TOPLEFT", x, -d.TAB_UP / 2 - 1)
    x = x + w
    local n = f.lines or 0
    local asText = n > Head.MAX_PIPS
    f.count:SetShown(asText)
    if asText then
        f.count:SetText(f.lit .. "/" .. n)
        f.count:ClearAllPoints()
        f.count:SetPoint("LEFT", tab, "TOPLEFT", x + d.PIP_GAP, -d.TAB_UP / 2 - 1)
        local cw = f.count:GetStringWidth()
        x = x + d.PIP_GAP + (plain(cw) and cw or 0)
    end
    local shown = (n > 1 and not asText) and n or 0
    for i = 1, math.max(shown, #f.pips) do
        local p = f.pips[i]
        if not p and i <= shown then
            p = { full = tab:CreateTexture(nil, "ARTWORK"), hole = tab:CreateTexture(nil, "OVERLAY") }
            p.full:SetTexture(DUI.MEDIA .. "shape-diamond.png")
            p.hole:SetTexture(DUI.MEDIA .. "shape-diamond.png")
            p.hole:SetPoint("CENTER", p.full, "CENTER", 0, 0)
            f.pips[i] = p
        end
        if p then
            p.full:SetShown(i <= shown)
            p.hole:SetShown(i <= shown and i > (f.lit or 0))
            if i <= shown then
                p.full:SetSize(Head.PIP, Head.PIP)
                p.hole:SetSize(Head.PIP * Head.HOLLOW, Head.PIP * Head.HOLLOW)
                p.full:ClearAllPoints()
                p.full:SetPoint("LEFT", tab, "TOPLEFT", x + d.PIP_GAP + (i - 1) * Head.PIP_STEP, -d.TAB_UP / 2 - 1)
            end
        end
    end
    f.shown = shown
    if shown > 0 then x = x + d.PIP_GAP + Head.PIP + (shown - 1) * Head.PIP_STEP end
    tab:SetSize(Pixel.Snap(tab, x + d.TAB_END), Pixel.Snap(tab, d.TAB_H))
    Style.Slant(tab, "right", Pixel.Snap(tab, d.TAB_CUT))
end

local function paintPips(f)
    local r, g, b = Style.Accent()
    local off, back = Style.INK.OFF, Style.BACKGROUND
    for i, p in ipairs(f.pips) do
        if i <= (f.lit or 0) then p.full:SetVertexColor(r, g, b, 1) else p.full:SetVertexColor(off[1], off[2], off[3], 1) end
        p.hole:SetVertexColor(back[1], back[2], back[3], 1)
    end
    Style.InkText(f.count, "pop")
end

-- e: 1 = the tab stands on the bar, 0 = slid down behind it.
local function placeTab(f, e)
    f.tab:ClearAllPoints()
    f.tab:SetPoint("TOPLEFT", f.panel, "TOPLEFT", f.d.TAB_X, f.d.TAB_UP * e)
    f.tab:SetAlpha(e)
end

-- The bar at a height: its angled end keeps its slope, the words stay in the middle
-- of what is left over the voice line, and the X stays in the corner.
local function setHeight(f, h)
    local panel, d = f.panel, f.d
    h = Pixel.Snap(f, h)
    f.tall = h
    panel:SetHeight(h)
    Style.Slant(panel, "right", Pixel.Snap(f, d.CUT * h / d.H))
    local T = edge(f)
    local up = T + Pixel.Snap(f, d.LINE)
    f.text:ClearAllPoints()
    f.text:SetPoint("LEFT", panel, "BOTTOMLEFT", d.TEXT_X, (up + h - T) / 2)
    f.room = h - T - up - 2 * d.TEXT_AIR
    if f == Head.frame then
        local x = Head.game.MainFrame.CloseButton
        x:ClearAllPoints()
        x:SetPoint("CENTER", Head.game, "BOTTOMLEFT", d.LEFT + d.W - d.CLOSE_X, d.BOTTOM + h - d.CLOSE_Y)
    end
end

function Head.Layout(f)
    local panel, d = f.panel, dims()
    f.d = d
    Motion.Tween(f.keys.tall, 0, 0, 0)
    Style.SetTextSize(f.name, d.NAME_SIZE)
    panel:ClearAllPoints()
    panel:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", Pixel.Snap(f, d.LEFT), Pixel.Snap(f, d.BOTTOM))
    panel:SetWidth(Pixel.Snap(f, d.W))
    setHeight(f, d.H)
    local T, h = edge(f), Pixel.Snap(f, d.H)
    local line = Pixel.Snap(f, d.LINE)
    f.bar:ClearAllPoints()
    f.bar:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", T, T)
    f.bar:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -T, T)
    f.bar:SetHeight(line)
    Style.AngleFill(f.bar, "right", Pixel.Snap(f, d.CUT) * line / h)
    -- The head stands on the voice line. Its box, for the game's model and the sample's.
    f.headX, f.headY = Pixel.Snap(f, d.LEFT) + T, Pixel.Snap(f, d.BOTTOM) + T + line
    f.headW, f.headH = Pixel.Snap(f, d.MODEL_W), h - T - line + Pixel.Snap(f, d.STANDS)
    f.glow:ClearAllPoints()
    f.glow:SetPoint("CENTER", panel, "TOPLEFT", T + d.MODEL_W / 2, d.GLOW_Y)
    f.glow:SetSize(d.GLOW_W, d.GLOW_H)
    local up = T + line
    f.side:ClearAllPoints()
    f.side:SetPoint("TOPRIGHT", panel, "TOPLEFT", T + f.headW, -T)
    f.side:SetPoint("BOTTOMRIGHT", panel, "BOTTOMLEFT", T + f.headW, up)
    f.side:SetWidth(d.SIDE_FADE)
    f.tail:ClearAllPoints()
    f.tail:SetPoint("TOPLEFT", f.side, "TOPRIGHT", 0, 0)
    f.tail:SetPoint("BOTTOMLEFT", f.side, "BOTTOMRIGHT", 0, 0)
    f.tail:SetWidth(d.TAIL)
    f.foot:ClearAllPoints()
    f.foot:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", T, up)
    f.foot:SetSize(f.headW, d.FOOT_FADE)
    f.text:SetWidth(d.W - d.TEXT_X - d.TEXT_RIGHT)
    layoutTab(f)
    placeTab(f, 1)
end

function Head.Paint(f)
    local r, g, b = Style.Accent()
    f.glow:SetVertexColor(r, g, b, Head.GLOW)
    local c = Style.BACKGROUND
    Style.Gradient(f.side, "HORIZONTAL", c[1], c[2], c[3], 0, c[1], c[2], c[3], 1)
    Style.Gradient(f.tail, "HORIZONTAL", c[1], c[2], c[3], 1, c[1], c[2], c[3], 0)
    Style.Gradient(f.foot, "VERTICAL", c[1], c[2], c[3], Head.FOOT, c[1], c[2], c[3], 0)
    Style.PaintAccentBar(f.bar)
    Style.InkText(f.text, "TEXT")
    paintPips(f)
    if f.named then Head.SetName(f, f.who) end
end

function Head.SetName(f, name)
    f.who, f.named = name, true
    if type(name) == "string" and not isSecret(name) then
        Style.PaintAccentText(f.name, name)
    else
        f.name:SetText(name)
        f.name:SetTextColor(Style.Accent())
    end
    layoutTab(f)
    paintPips(f)
end

-- The words at the largest size that fits over the voice line, as the game
-- shrinks its own. The small bar grows for them first. swap: the last line's words
-- lift away as these come in.
function Head.SetWords(f, text, swap)
    local fs, d = f.text, f.d
    local old = fs:GetText()
    fs:SetHeight(0)
    if swap then Motion.Swap(fs, text) else fs:SetText(text) end
    local most = Pixel.Snap(f, d.MAX_H or d.H)
    local around = f.tall - f.room -- all in the bar's height that isn't words
    local fits, tall
    for _, size in ipairs(d.SIZES) do
        Style.SetTextSize(fs, size)
        f.size = size
        local h = fs:GetStringHeight()
        -- Words that can't be measured get the most room there is.
        local known = plain(h) and type(h) == "number"
        fits = not known or h <= most - around
        tall = known and math.min(most, math.max(d.H, math.ceil(h) + 1 + around)) or most
        if fits then break end
    end
    if not fits then fs:SetHeight(most - around) end
    if d.MAX_H then
        if swap and f:IsVisible() then
            Motion.Tween(f.keys.tall, f.tall, tall, Motion.NORMAL, function(h) setHeight(f, h) end)
        else
            Motion.Tween(f.keys.tall, 0, 0, 0)
            setHeight(f, tall)
        end
    end
    return old
end

-- How many diamonds show, and how many are lit.
function Head.Pips(f) return f.shown or 0 end
function Head.Lit(f) return f.lit or 0 end

local function setLines(f, lit, n)
    local was = f.lit
    f.lit, f.lines = lit, n
    if was ~= lit and f.pips[lit] and lit > 1 then Motion.Pop(f.pips[lit].full, 1.6, Motion.NORMAL) end
end

-- ---------------------------------------------------------------------
-- The live one
-- ---------------------------------------------------------------------

local function modelOf(g) return g.MainFrame.Model end

-- Puts every piece back on its layer. The game gives its frame a new parent each time
-- it shows, and the client then deals new levels to what is inside.
local function restack()
    local f, g = Head.frame, Head.game
    local main, base, strata = g.MainFrame, g:GetFrameLevel(), g:GetFrameStrata()
    f.base = base
    local function put(h, up)
        if h:GetFrameStrata() ~= strata then h:SetFrameStrata(strata) end
        h:SetFrameLevel(base + up)
    end
    -- A parent first: moving it moves what is inside.
    put(f, 0)
    put(f.tab, Head.TAB)
    put(f.panel, Head.PANEL)
    put(f.shade, Head.SHADE)
    put(f.bar, Head.VOICE)
    put(f.words, Head.WORDS)
    Style.LevelShell(f.tab)
    Style.LevelShell(f.panel)
    -- The main frame clips, and the client draws all that is inside a clipping frame at
    -- that frame's own level: left on its parent's, the head and X are behind the panel.
    main:SetUsingParentLevel(false)
    put(main, Head.MODEL)
    put(main.Model, Head.MODEL)
    put(main.CloseButton, Head.X)
end

-- off: how far below its place the head is. It is cut at the voice line.
local function placeHead(off)
    local f, g = Head.frame, Head.game
    local m = modelOf(g)
    m:ClearAllPoints()
    m:SetPoint("BOTTOMLEFT", g, "BOTTOMLEFT", f.headX, f.headY - off)
end

local function rise(late)
    Head.rises = Head.rises + 1
    Motion.Clock(Head, Motion.SLOW + late, function(sec, p)
        local e = p >= 1 and 1 or Motion.Out(math.min(1, math.max(0, (sec - late) / Motion.SLOW)))
        placeHead(Head.frame.d.RISE * (1 - e))
    end)
end

local function openStep(f, from, a0)
    return function(sec, p)
        local wide = p >= 1 and 1 or Motion.Out(math.min(1, sec / Motion.SLOW))
        local late = p >= 1 and 1 or Motion.Out(math.min(1, math.max(0, (sec - Head.LATE) / Motion.SLOW)))
        f.panel:SetWidth(Pixel.Snap(f, f.d.W) * (from + (1 - from) * wide))
        f:SetAlpha(p >= 1 and 1 or math.max(a0, math.min(1, sec / Motion.NORMAL)))
        f.words:SetAlpha(late)
        f.glow:SetAlpha(Head.GLOW * late)
        placeTab(f, late)
    end
end

local function stop(key) Motion.Tween(key, 0, 0, 0) end

local function open(f)
    stop(f.keys.alpha)
    stop(f.keys.tab)
    local a0 = f:GetAlpha()
    Motion.Clock(f.keys.intro, Motion.SLOW + Head.LATE, openStep(f, a0 > 0.1 and 1 or Head.FROM, a0))
end

local function runLine(f, seconds)
    local D = C_DurationUtil
    if not (plain(seconds) and type(seconds) == "number" and seconds > 0) then
        f.bar:SetMinMaxValues(0, 1)
        f.bar:SetValue(0)
        return
    end
    f.span = f.span or D.CreateDuration()
    f.span:SetTimeSpan(GetTime(), GetTime() + seconds)
    f.bar:SetTimerDuration(f.span, Enum.StatusBarInterpolation.Immediate, Enum.StatusBarTimerDirection.ElapsedTime)
end

-- Which line of the talk this is, from 1. The docs don't say whether the game counts
-- from 0 or 1, so a talk's first line tells.
local function lineOf(line, lines, new)
    line, lines = count(line), count(lines)
    if not (line and lines) then return 0, 0 end
    if plain(new) and new and (line == 0 or line == 1) then Head.first = line end
    return math.min(lines, math.max(1, line - Head.first + 1)), lines
end

local function same(a, b) return plain(a) and plain(b) and a == b end

-- A line starts: the first of a talk opens the bar, the next ones change the
-- words, and a new speaker takes the tab.
function Head.Line()
    local f, g = Head.frame, Head.game
    -- With talking heads turned off (QoL) the game's frame no longer hears lines.
    if not (g:IsShown() and g:IsEventRegistered("TALKINGHEAD_REQUESTED")) then return end
    local display, _, _, duration, line, lines, name, text, new = C_TalkingHead.GetCurrentLineInfo()
    if type(display) == "nil" or (plain(display) and display == 0) then return end
    -- The game sends its words through string.format, so "%%" is one sign.
    if plain(text) then text = text:gsub("%%%%", "%%") end
    local _, _, _, spoken = C_TalkingHead.GetCurrentLineAnimationInfo()
    if type(spoken) == "nil" then spoken = duration end
    local fresh = not Head.up
    Head.up = true
    restack()
    setLines(f, lineOf(line, lines, new))
    Head.SetWords(f, text, not fresh)
    Head.size = f.size
    runLine(f, spoken)
    if fresh then
        Head.SetName(f, name)
        open(f)
    elseif same(name, f.who) then
        layoutTab(f)
        paintPips(f)
    else
        f.who = name
        Motion.Tween(f.keys.tab, 1, 0, Motion.FAST, function(e) placeTab(f, e) end, function()
            Head.SetName(f, f.who)
            Motion.Tween(f.keys.tab, 0, 1, Motion.NORMAL, function(e) placeTab(f, e) end)
        end)
    end
end

local function leave()
    local f = Head.frame
    if not Head.up then return end
    Head.up = false
    stop(f.keys.intro)
    Motion.Tween(f.keys.alpha, f:GetAlpha(), 0, Motion.CLOSE, function(a) f:SetAlpha(a) end)
end

-- The game hid it. Closed in the middle of a talk (the X, a right-click), it
-- goes at once: a copy without the head fades in its place.
local function dressCopy(ghost)
    local f = build(ghost)
    f:SetPoint("BOTTOMLEFT", ghost, "BOTTOMLEFT", 0, 0)
    Head.ghost = f
end

local function hidden()
    local f, g = Head.frame, Head.game
    if not Head.up then return end
    Head.up = false
    stop(f.keys.intro)
    Motion.Ghost(g, dressCopy)
    f:SetAlpha(0)
    local c = Head.ghost
    if not (c and c:IsVisible()) then return end
    c:SetSize(g:GetSize())
    c:SetScale(g:GetEffectiveScale() / UIParent:GetEffectiveScale())
    c.lit, c.lines, c.who, c.named = f.lit, f.lines, f.who, true
    Head.Layout(c)
    Head.Paint(c)
    Head.SetWords(c, f.text:GetText())
    c.shade:Hide()
    c.bar:Hide()
end

-- The game's fades at Daylight UI's speeds. Its frame hides when its own fade ends.
local function speeds()
    local main, on = Head.game.MainFrame, Motion.On()
    main.TalkingHeadsInAnim:SetAnimationSpeedMultiplier(on and Head.GAME_IN / Motion.SLOW or Head.SNAP)
    main.Close:SetAnimationSpeedMultiplier(on and Head.GAME_OUT / Motion.CLOSE or Head.SNAP)
end

-- The game's frame takes the size of the version in it: it takes the clicks, the
-- toasts stack on it, and its unlock handle is as big as it is.
local function sizeBox()
    local g, d = Head.game, dims()
    if g:GetWidth() == d.BOX_W and g:GetHeight() == d.BOX_H then return end
    if g:IsProtected() and InCombatLockdown() then
        DUI.AfterCombat(sizeBox, "talkinghead:box")
        return
    end
    g:SetSize(d.BOX_W, d.BOX_H)
    DUI.Movers.Recheck("game.TalkingHeadFrame")
end

local function place()
    local f, g = Head.frame, Head.game
    local main = g.MainFrame
    sizeBox()
    f:SetAllPoints(g)
    Head.Layout(f)
    Head.Paint(f)
    -- The game's main frame is only a holder: it ends at the voice line, so
    -- the head comes up from behind it.
    main:ClearAllPoints()
    main:SetPoint("TOPLEFT", g, "TOPLEFT", 0, 0)
    main:SetPoint("BOTTOMRIGHT", g, "BOTTOMRIGHT", 0, f.headY)
    modelOf(g):SetSize(f.headW, f.headH)
    placeHead(0)
    speeds()
end

local function restyle()
    local f = Head.frame
    if f then
        local wide = f.panel:GetWidth()
        place()
        if Motion.Running(f.keys.intro) then f.panel:SetWidth(wide) end
        if Head.up then Head.SetWords(f, f.text:GetText()) end
    end
    local s = Head.sample
    if s then
        Head.Layout(s)
        Head.Paint(s)
        Head.SetWords(s, s.text:GetText())
        Head.SizeSample(s)
    end
end

-- The size was changed in the options, or came with another profile.
function Head.Refresh()
    if Head.frame and Head.frame.d ~= dims() then restyle() end
end

-- ---------------------------------------------------------------------
-- Test mode: a sample with your own head
-- ---------------------------------------------------------------------

function Head.SizeSample(f)
    f.holder:SetSize(f.d.BOX_W, f.d.BOX_H)
    f.model:SetSize(f.headW, f.headH)
    f.model:ClearAllPoints()
    f.model:SetPoint("BOTTOMLEFT", f.holder, "BOTTOMLEFT", f.headX, f.headY)
end

local function sample()
    local s = Head.sample
    if s then return s end
    local g = Head.game
    s = CreateFrame("Frame", nil, UIParent)
    s:SetFrameStrata(g:GetFrameStrata())
    s:SetFrameLevel(g:GetFrameLevel())
    s:EnableMouse(false)
    local f = build(s)
    f:SetAllPoints(s)
    f.lit, f.lines = 1, 2
    f.holder = s
    Head.Layout(f)
    Head.SetName(f, DUI.UnitName("player"))
    Head.Paint(f)
    Head.SetWords(f, L["The road ahead is long, but you don't walk it alone. Rest a while, then find me at the gates."])
    f.bar:SetMinMaxValues(0, 1)
    f.bar:SetValue(0.6)
    local m = CreateFrame("PlayerModel", nil, s)
    m:SetFrameLevel(f.base + Head.MODEL)
    m:EnableMouse(false)
    f.model = m
    Head.SizeSample(f)
    Head.sample = f
    return f
end

local function placeSample(x, y)
    local s, g = Head.sample.holder, Head.game
    if DUI.GameMovers.PlaceSample(s, "TalkingHeadFrame", x, y) then return end
    s:ClearAllPoints()
    -- The game's own spot. Before its first talk the frame may have none yet.
    if g:GetCenter() then s:SetPoint("CENTER", g, "CENTER", 0, 0) else s:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 96) end
end

local function syncTest()
    if not Head.game then return end
    if DUI.testMode and DUI.TestPartShown("talkinghead") then
        local f = sample()
        placeSample()
        f.holder:Show()
        f:Show()
        DUI.SafeCall(f.model.SetUnit, f.model, "player")
        DUI.SafeCall(f.model.SetPortraitZoom, f.model, 1)
    elseif Head.sample then
        Head.sample:Hide()
        Head.sample.holder:Hide()
    end
end

DUI.On("TestModeChanged", syncTest)
DUI.On("TestPartChanged", function(key) if key == "talkinghead" then syncTest() end end)
DUI.On("EditPieceMoved", function(name, x, y)
    if name ~= "TalkingHeadFrame" then return end
    -- Moving it out of the game's column gives it a new parent, which mixes up its layers.
    if Head.up and not x then restack() end
    if Head.sample and Head.sample:IsShown() then placeSample(x, y) end
end)
DUI.RegisterTestPart("talkinghead", "Talking head", 88, function() return Head.game ~= nil end)

-- ---------------------------------------------------------------------

Engine.Register({ key = "talkinghead", pack = "retail", apply = function()
    local g = _G.TalkingHeadFrame
    if type(g) ~= "table" or type(g.MainFrame) ~= "table" or type(g.MainFrame.Model) ~= "table" or Head.game then return end
    Head.game = g
    local main = g.MainFrame
    -- The game's art. It sets each piece's picture and alpha again on every
    -- line, so the frames holding them go unseen, and the pieces that share a
    -- frame with the head lose their place instead.
    for _, piece in ipairs({ g.BackgroundFrame, g.PortraitFrame, g.NameFrame, g.TextFrame, main.Overlay }) do
        Kit.Hide(piece)
    end
    for _, tex in ipairs({ main.Sheen, main.TextSheen, main.Model.PortraitBg }) do tex:ClearAllPoints() end
    local f = build(g)
    Head.frame = f
    f:SetAlpha(0)
    main:SetClipsChildren(true)
    Kit.Close(main.CloseButton)
    restack()
    place()
    -- The game's own animations say when a head comes in and when the talk leaves.
    main.TalkingHeadsInAnim:HookScript("OnPlay", function() rise(Head.up and 0 or Head.LATE) end)
    main.Close:HookScript("OnPlay", leave)
    g:HookScript("OnHide", hidden)
    -- A frame later, so the game has always handled the line first.
    f:RegisterEvent("TALKINGHEAD_REQUESTED")
    f:SetScript("OnEvent", function() C_Timer.After(0, Head.Line) end)
    -- The whole UI hidden and back in the middle of a talk moves the game's frame too.
    f:SetScript("OnShow", function() C_Timer.After(0, restack) end)
    DUI.On("StyleChanged", restyle)
    if g:IsShown() then Head.Line() end
end })
