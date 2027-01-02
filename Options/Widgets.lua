-- Shared controls, plus the options window's pages, cards and rows.
-- Rows are built from the registry's item data. Refresh() re-reads the
-- settings, Layout(query) places whatever the search leaves visible.

local _, DUI = ...
local Style, Options, Theme = DUI.Style, DUI.Options, DUI.OptionsTheme
local SIZE = DUI.Style.SIZE   -- the one text-size scale (Style.lua)
local L = DUI.L

local W = {}
DUI.Widgets = W

W.BODY = Theme.BodyFont()
W.TITLE = Style.FONT
W.ROW_HEIGHT = 30
W.BESIDE_GAP = 34   -- item.beside's controls from the row's own: the reset arrow sits between
W.PAD = 14
W.CONTROL_WIDTH = 150
W.CARD_GAP = 8      -- between cards, and between columns
-- A page's cards flow into columns at least COLUMN_MIN wide, as many as fit.
-- A column alone stays COLUMN_MAX wide at most, so a row's label and its
-- control stay close enough to read across. Wide cards (editors, color
-- pairs) take the whole width.
W.COLUMN_MIN = 380
W.COLUMN_MAX = 620
-- The card's title line: 9 px over the 18 px title, 4 px to a description,
-- 9 px under it; a card with no description starts its rows at CARD_HEAD.
W.CARD_TITLE_TOP, W.CARD_TITLE_H, W.CARD_DESC_GAP, W.CARD_DESC_UNDER = 9, 18, 4, 9
W.CARD_DESC_LINE = 16
W.CARD_HEAD = 36
W.CARD_CLOSED = 38   -- a card closed by its own switch: the title line inside its 1 px edges
W.SLIDER_BOX = 60     -- a slider's value box: wide enough for "400 px" (an edit box scrolls a longer text to its end)
W.KNOB, W.KNOB_BIG = 12, 14   -- a slider's knob, and while hovered or dragged
W.LABEL_GAP = 36      -- between a row's label and its control (the reset arrow sits there)

W.COLORS = Theme.COLORS
local C = W.COLORS
local MEDIA = DUI.MEDIA

local function hex255(v) return math.max(0, math.min(255, math.floor((v or 1) * 255 + 0.5))) end
local function hex(c) return string.format("|cff%02x%02x%02x", hex255(c[1]), hex255(c[2]), hex255(c[3])) end

-- Eases an alpha change when animate is set and the region is visible,
-- otherwise sets it at once and cancels any running ease.
function W.EaseAlpha(region, to, animate)
    if animate and region:IsVisible() then
        DUI.Motion.AlphaTo(region, to, DUI.Motion.FAST)
        return
    end
    local key = region.__duiAlphaKey
    if key and key.goal == to and region:IsVisible() then return end   -- already easing there
    if key then DUI.Motion.Tween(key, 0, 0, 0); key.goal = nil end
    region:SetAlpha(to)
end

-- Shows or hides with a quick fade while the parent is visible.
function W.EaseShown(region, on, instant)
    local parent = region:GetParent()
    if not instant and parent and parent:IsVisible() then
        if on or region:IsShown() then DUI.Motion.AlphaTo(region, on and 1 or 0, DUI.Motion.FAST, true) end
        return
    end
    W.EaseAlpha(region, 1)
    region:SetShown(on)
end

-- Tab moves to the next box in boxes and Shift-Tab to the one before, round
-- the ends, as the game's forms do. A hidden box, or one skip(box) says to pass
-- (on its way out), is jumped over.
function W.TabOrder(boxes, skip)
    local function usable(b) return b:IsShown() and not (skip and skip(b)) end
    for i, e in ipairs(boxes) do
        e:SetScript("OnTabPressed", function()
            local step = (IsShiftKeyDown and IsShiftKeyDown()) and -1 or 1
            local n = #boxes
            for k = 1, n - 1 do
                local b = boxes[(i - 1 + step * k) % n + 1]
                if usable(b) then b:SetFocus(); return end
            end
        end)
    end
end

-- Money as coin icons with the digits in INK.MONEY. opts.pad zero-pads
-- silver and copper once a higher coin shows ("1g 05s 09c"), opts.color =
-- false leaves the digits uncolored. Returns "" for secrets and non-numbers.
function W.Money(copper, opts)
    if issecretvalue and issecretvalue(copper) then return "" end
    if type(copper) ~= "number" then return "" end
    opts = opts or {}
    local amount = copper > 0 and math.floor(copper) or 0
    local on = opts.color ~= false
    local open, close = on and hex(Style.INK.MONEY) or "", on and "|r" or ""
    local g, s, c = math.floor(amount / 10000), math.floor(amount / 100) % 100, amount % 100
    local vals = { { g, 10000 }, { s, 100 }, { c, 1 } }
    local parts = {}
    for i, v in ipairs(vals) do
        if v[1] > 0 or (i == 3 and #parts == 0) then
            local out = DUI.MoneyString(v[1] * v[2])
            local pad = opts.pad and i > 1 and (g > 0 or (i == 3 and s > 0))
            local n = out:gsub("^([%d,]+)", function(d)
                if pad then d = string.format("%02d", tonumber(d)) end
                return open .. d .. close
            end)
            parts[#parts + 1] = n
        end
    end
    return table.concat(parts, " ")
end

-- Building blocks

-- Text in the body or title font. It's tracked so a font change on the
-- Appearance page reaches text that already exists. If both fonts are the
-- same file, the text counts as body. Inside a window, a window font picked
-- on General > Appearance takes over.
local tracked = setmetatable({}, { __mode = "k" })

local function fileOf(t)
    local own = t[3] and DUI.Media.Pick(t[3])
    if own then return Style.FontFileOf(own) end
    return t[1] == "TITLE" and W.TITLE or W.BODY
end

function W.TrackFont(fs, font, size, parent, shadow)
    local slot = parent and Style.WindowSlotOf(parent) or nil
    if font == W.BODY then tracked[fs] = { "BODY", size, slot, shadow }
    elseif font == W.TITLE then tracked[fs] = { "TITLE", size, slot, shadow } end
    return tracked[fs] and fileOf(tracked[fs]) or font
end

DUI.On("RepaintCore", function()
    for fs, t in pairs(tracked) do Style.SetFace(fs, fileOf(t), t[2], "", t[4]) end
end)

local function setTrackedFont(fs, font, size, parent, shadow)
    Style.SetFace(fs, W.TrackFont(fs, font, size, parent, shadow), size, "", shadow)
end

function W.Font(parent, font, size, color, justify, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    Style.OwnDots(fs)
    setTrackedFont(fs, font, size, parent, 0.7)
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.7)
    -- Through the palette, so a theme's color reaches text made before it.
    DUI.Palette.Paint(fs, "SetTextColor", color or C.text)
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

function W.Tint(tex, c, alpha)
    DUI.Palette.Paint(tex, "SetVertexColor", c, alpha)
end

function W.TintAccent(tex, alpha)
    Style.PaintAccent(tex, alpha)
end

-- The options window's highlight is always the Daylight gradient, whatever
-- the player's accent. A plain W.Tint afterwards clears it.
function W.TintDaylight(tex, alpha)
    alpha = alpha or 1
    local a, b = Style.BRAND_SHAPE[1], Style.BRAND_SHAPE[2]
    if tex.SetGradient and CreateColor then
        tex:SetVertexColor(1, 1, 1, alpha)
        Style.Gradient(tex, "HORIZONTAL", a[1], a[2], a[3], alpha, b[1], b[2], b[3], alpha)
    else
        local m = Style.BRAND_MID
        DUI.Palette.Paint(tex, "SetVertexColor", m, alpha)
    end
end

-- Text can't take a gradient, so it gets the middle color.
function W.TextDaylight(fs)
    local m = Style.BRAND_MID
    DUI.Palette.Paint(fs, "SetTextColor", m, 1)
end

-- Dark text on a light accent (rogue yellow, priest white), light otherwise.
W.ON_LIGHT = { 0.08, 0.08, 0.09 }
function W.OnAccent()
    local r, g, b = Style.Accent()
    if r * 0.299 + g * 0.587 + b * 0.114 > 0.55 then return W.ON_LIGHT end
    return C.text
end

function W.TextAccent(fs)
    local r, g, b = Style.Accent()
    fs:SetTextColor(r, g, b, 1)
end

function W.TextColor(fs, c)
    DUI.Palette.Paint(fs, "SetTextColor", c)
end

-- Rounded rectangle or outline that keeps its corners at any size
-- (nine-slice of a small round texture).
local SLICE = 10
function W.Round(parent, layer, sublevel, outline)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel or 0)
    t:SetTexture(MEDIA .. (outline and "ui-round-line.png" or "ui-round.png"))
    if t.SetTextureSliceMargins then
        t:SetTextureSliceMargins(SLICE, SLICE, SLICE, SLICE)
        if t.SetTextureSliceMode and Enum and Enum.UITextureSliceMode then
            t:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
        end
    end
    return t
end

function W.Icon(parent, file, size, color, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetTexture(MEDIA .. file)
    t:SetSize(size, size)
    W.Tint(t, color or C.dim)
    return t
end

local function showTip(owner, title, desc)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    -- Same look as the tooltips. The options window always uses the Daylight sweep.
    local Tips = DUI.Tips
    Tips.Clear()
    Tips.Title(title or "")
    if desc then Tips.Text(desc) end
    Tips.Flush(GameTooltip, { sweep = "daylight" })
    GameTooltip:Show()
end

function W.Tooltip(owner, title, desc)
    if desc then showTip(owner, title, desc) end
end

-- Full text for a name too long for its box.
function W.NameTip(owner, name)
    showTip(owner, name)
end

function W.HideTooltip()
    if GameTooltip then GameTooltip:Hide() end
end

-- Keeps the row highlighted while the mouse is over any part of it. A control
-- on a plain frame (the preview strip's Zoom) has no row.
function W.Hover(row, frame)
    if not (row.Enter and row.Leave) then return end
    frame:HookScript("OnEnter", row.Enter)
    frame:HookScript("OnLeave", row.Leave)
end

-- The standard text button: black outline, warm band, dark fill lit along
-- the top. Drawn with plain textures and no masks, so it stays cheap.
-- On hover the band traces in the accent from the top-left corner around to
-- the bottom-right, and draws back on leave. Pressed darkens the fill.
-- SetActive keeps the band fully lit, b.main gives a footer's main action a
-- brighter band, SetOff dims it and blocks clicks. Every click plays a sound.
W.BUTTON = {
    outline = Style.BORDER,
    band = { 0.10, 0.09, 0.063 },
    bandMain = { 0.2, 0.172, 0.118 },
    bandOff = { 0.07, 0.066, 0.055 },
    fillTop = { 0.11, 0.1, 0.086 },
    fillBottom = { 0.071, 0.071, 0.078 },
    lit = { 1, 0.94, 0.84, 0.08 },
    text = Style.INK.TEXT,
    gleam = { size = 10, alpha = 0.9, color = { 1, 0.95, 0.85 } },   -- the light on each tracing end
}
local BTN = W.BUTTON
local WHITE = "Interface\\Buttons\\WHITE8X8"

local function vertical(tex, top, bottom)
    tex:SetVertexColor(1, 1, 1, 1)
    if tex.SetGradient and CreateColor then
        Style.Gradient(tex, "VERTICAL", bottom[1], bottom[2], bottom[3], 1, top[1], top[2], top[3], 1)
    else
        W.Tint(tex, top)
    end
end

-- Color at t (0 left, 1 right) along a gradient accent, as r, g, b. Runs on
-- every frame of a hover, so it makes no tables.
local function accentAt(lo, hi, t)
    if not lo then return Style.Accent() end
    return lo[1] + (hi[1] - lo[1]) * t, lo[2] + (hi[2] - lo[2]) * t, lo[3] + (hi[3] - lo[3]) * t
end

-- A horizontal piece from x0 to x1 (fractions of the width) in its slice of the accent.
local function across(tex, lo, hi, x0, x1)
    local r, g, b = accentAt(lo, hi, x0)
    if lo and tex.SetGradient and CreateColor then
        local r2, g2, b2 = accentAt(lo, hi, x1)
        tex:SetVertexColor(1, 1, 1, 1)
        Style.Gradient(tex, "HORIZONTAL", r, g, b, 1, r2, g2, b2, 1)
    else
        tex:SetVertexColor(r, g, b, 1)
    end
end

-- Lit buttons repaint when the accent changes.
local buttons = setmetatable({}, { __mode = "k" })
DUI.On("StyleChanged", function()
    for b in pairs(buttons) do
        if b.trace.p > 0 and b:IsVisible() then b.trace.Draw(b.trace.p) end
        if b.glowWant then b.RefreshGlow() end
    end
end)

-- The hover trace, shared by our buttons and the game buttons the skins
-- dress. Four border strips inset px in and thick px wide grow from the
-- top-left corner, one along the top and down the right, one down the left
-- and along the bottom, meeting bottom-right. It's only textures and a tween,
-- no scripts, so it can sit on a game button driven from HookScript.
-- tr.To(on) eases on (NORMAL) or off (FAST), tr.Snap(p) jumps, tr.p is the
-- current progress. layer defaults to BORDER; use OVERLAY over a game
-- button's own border. quiet: no size hook on the frame (see W.ButtonLook);
-- the trace is then redrawn at the new size the next time it moves.
function W.Trace(frame, inset, thick, layer, quiet)
    local tr = { p = 0 }
    for _, key in ipairs({ "top", "right", "left", "bottom" }) do
        local t = frame:CreateTexture(nil, layer or "BORDER", nil, 6)
        t:SetTexture(WHITE)
        t:Hide()
        tr[key] = t
    end
    tr.top:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -inset)
    tr.top:SetHeight(thick)
    tr.right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -inset, -inset)
    tr.right:SetWidth(thick)
    tr.left:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -inset)
    tr.left:SetWidth(thick)
    tr.bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", inset, inset)
    tr.bottom:SetHeight(thick)
    tr.gleams = {}
    local G = BTN.gleam
    for i = 1, 2 do
        local g = frame:CreateTexture(nil, layer or "BORDER", nil, 7)
        g:SetTexture(MEDIA .. "glow.png")
        g:SetBlendMode("ADD")
        g:SetSize(G.size, G.size)
        DUI.Palette.Paint(g, "SetVertexColor", G.color, 1)
        g:Hide()
        tr.gleams[i] = g
    end
    local function size(t, w, h)
        local show = (w or h) > 0.01
        t:SetShown(show)
        if show then
            if w then t:SetWidth(w) else t:SetHeight(h) end
        end
    end
    -- p: 0 dark to 1 fully traced. gleam: show the lights on the running ends.
    function tr.Draw(p, gleam)
        tr.p = p
        local w, h = frame:GetWidth(), frame:GetHeight()
        -- A frame with secret anchoring (a game button whose window shows a
        -- secret) answers its size with secret numbers, which can't be measured.
        -- Draw at the last size that could be read; with none yet, draw nothing.
        if type(w) ~= "number" or type(h) ~= "number"
            or (issecretvalue and (issecretvalue(w) or issecretvalue(h))) then
            w, h = tr.w, tr.h
            if not w then
                for _, key in ipairs({ "top", "right", "left", "bottom" }) do tr[key]:Hide() end
                for _, g in ipairs(tr.gleams) do g:Hide() end
                return
            end
        else
            tr.w, tr.h = w, h
        end
        w, h = w - 2 * inset, h - 2 * inset
        if w <= 0 or h <= 0 then return end
        local d = p * (w + h)
        local topW, rightH = math.min(d, w), math.max(0, math.min(d - w, h))
        local leftH, bottomW = math.min(d, h), math.max(0, math.min(d - h, w))
        size(tr.top, topW)
        size(tr.right, nil, rightH)
        size(tr.left, nil, leftH)
        size(tr.bottom, bottomW)
        local lo, hi
        if CreateColor then lo, hi = Style.AccentPair() end
        across(tr.top, lo, hi, 0, topW / w)
        across(tr.bottom, lo, hi, 0, bottomW / w)
        local lr, lg, lb = accentAt(lo, hi, 0)
        tr.left:SetVertexColor(lr, lg, lb, 1)
        local rr, rg, rb = accentAt(lo, hi, 1)
        tr.right:SetVertexColor(rr, rg, rb, 1)
        -- The end lights appear at once and go out when the two ends meet.
        local a = gleam and math.min(1, (1 - p) * 4) * G.alpha or 0
        for i, g in ipairs(tr.gleams) do
            g:SetShown(a > 0)
            if a > 0 then
                g:SetAlpha(a)
                g:ClearAllPoints()
                if i == 1 then
                    if d <= w then g:SetPoint("CENTER", frame, "TOPLEFT", inset + d, -inset - thick / 2)
                    else g:SetPoint("CENTER", frame, "TOPRIGHT", -inset - thick / 2, -inset - rightH) end
                else
                    if d <= h then g:SetPoint("CENTER", frame, "TOPLEFT", inset + thick / 2, -inset - d)
                    else g:SetPoint("CENTER", frame, "BOTTOMLEFT", inset + bottomW, inset + thick / 2) end
                end
            end
        end
    end
    -- Made once: a hover starts a tween on every enter and leave.
    local function drawIn(p) tr.Draw(p, true) end
    local function drawOut(p) tr.Draw(p, false) end
    function tr.To(on)
        local goal = on and 1 or 0
        -- Where it is going counts, not where it stands: a change of mind before the first
        -- step has nothing to draw yet, but the way there has to stop.
        if goal == (tr.goal or tr.p) and goal == tr.p then return end
        tr.goal = goal
        local M = DUI.Motion
        if M then
            M.Tween(tr, tr.p, goal, goal == 1 and M.NORMAL or M.FAST, goal == 1 and drawIn or drawOut)
        else
            tr.Draw(goal)
        end
    end
    function tr.Snap(p)
        tr.goal = p
        if DUI.Motion then DUI.Motion.Tween(tr, tr.p, tr.p, 0) end
        tr.Draw(p)
    end
    -- Redraw at the new size.
    if frame.HookScript and not quiet then
        frame:HookScript("OnSizeChanged", function() if tr.p > 0 then tr.Draw(tr.p) end end)
    end
    return tr
end

function W.Button(parent, text, height)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(height or 24)
    return W.DressButton(b, text)
end

-- A button that opens a menu: W.Button with its label on the left and a
-- chevron on the right. b.SetLabel(text, min) sizes it to the text (at least
-- min, default W.MENU_BUTTON_MIN) and fades new text in. Caller sets OnClick.
W.MENU_BUTTON_MIN = 110
function W.MenuButton(parent, text, h)
    local b = W.Button(parent, "", h or 24)
    b.dropdown = true   -- its menu plays the close sound when let go (W.OpenMenu)
    b.chevron = W.Icon(b, "ui-chevron.png", 10, Style.INK.LABEL)
    b.chevron:SetPoint("RIGHT", b, "RIGHT", -10, 0)
    b.text:ClearAllPoints()
    b.text:SetPoint("LEFT", b, "LEFT", 12, 0)
    b.text:SetJustifyH("LEFT")
    function b.SetLabel(words, min)
        DUI.Motion.Swap(b.text, words)   -- written at once, so the width below fits the new words
        local w = b.text:GetStringWidth()
        if type(w) ~= "number" then w = 60 end
        b:SetWidth(math.max(min or W.MENU_BUTTON_MIN, math.ceil(w) + 12 + 10 + 10 + 8))
    end
    b.SetLabel(text)
    return b
end

-- Just the button look: layers, trace and resting paint, stored on s. For our
-- buttons s is the button. For a game button (Kit.Button) it's a separate
-- table so nothing gets written onto the game's frame. text is an existing
-- font string to reuse, or nil to make one. No scripts: the caller drives
-- s.Hover, and sets s.down / s.off before calling s.Paint.
-- quiet: no show, hide or size hooks either. A game frame's Show, Hide and
-- resizing run those hooks inside the game's own code, which they taint, so
-- the caller then resets the look with s.Rest when the button goes away.
function W.ButtonLook(b, s, text, quiet)
    s = s or b
    local px = DUI.Pixel.Px
    local one, band = px(b, 1), px(b, 3)
    local T = band - one
    local function layer(sub, inset)
        local t = b:CreateTexture(nil, "BACKGROUND", nil, sub)
        t:SetTexture(WHITE)
        t:SetPoint("TOPLEFT", b, "TOPLEFT", inset, -inset)
        t:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -inset, inset)
        return t
    end
    s.outline = layer(-8, 0)
    W.Tint(s.outline, BTN.outline)
    s.band = layer(-7, one)
    s.fill = layer(-6, band)
    s.lit = b:CreateTexture(nil, "BACKGROUND", nil, -5)
    s.lit:SetTexture(WHITE)
    s.lit:SetPoint("TOPLEFT", s.fill, "TOPLEFT", 0, 0)
    s.lit:SetPoint("TOPRIGHT", s.fill, "TOPRIGHT", 0, 0)
    s.lit:SetHeight(one)
    W.Tint(s.lit, BTN.lit)
    local tr = W.Trace(b, one, T, nil, quiet)
    s.trace = tr
    function s.Draw(p) tr.Draw(p) end
    -- Trace on (hovered or active) or back off.
    function s.Light(on)
        tr.To((on or s.active) and not s.off)
        if s.GlowHover then s.GlowHover(on) end
    end
    if text then
        s.text = text
    else
        s.text = W.Font(b, W.BODY, SIZE.body, BTN.text, "CENTER")
        s.text:SetPoint("CENTER", b, "CENTER", 0, 0)
    end
    function s.Paint()
        local edge = (s.off and BTN.bandOff) or (s.main and BTN.bandMain) or BTN.band
        W.Tint(s.band, edge)
        if s.down and not s.off then vertical(s.fill, BTN.fillBottom, BTN.fillTop)
        else vertical(s.fill, BTN.fillTop, BTN.fillBottom) end
        s.lit:SetShown(not s.down)
        if s.text then
            -- Off reads gray whatever its own color is (a green Post went on
            -- looking ready while it waited); its color comes back when it's on.
            if s.off and not s.onColor then
                s.onColor = { s.text:GetTextColor() }
                W.TextColor(s.text, Style.INK.OFF)
            elseif not s.off and s.onColor then
                local c = s.onColor
                s.onColor = nil
                -- a caller that recolored it meanwhile keeps its own color
                local r, g, bl = s.text:GetTextColor()
                local off = Style.INK.OFF
                if math.abs(r - off[1]) + math.abs(g - off[2]) + math.abs(bl - off[3]) < 0.01 then
                    DUI.Palette.Paint(s.text, "SetTextColor", c)
                end
            end
            s.text:SetAlpha(s.off and 0.7 or 1)
        end
    end
    -- Mouse entered or left. Callers with their own OnEnter call this.
    function s.Hover(on)
        if not on then s.down = false; s.Paint() end
        s.Light(on)
    end
    -- Hidden mid-trace gets no OnLeave, so reset to rest (or fully lit if active,
    -- in case the accent changed meanwhile).
    function s.Rest()
        s.down = false
        tr.Snap((s.active and not s.off) and 1 or 0)
    end
    if not quiet then
        b:HookScript("OnHide", s.Rest)
        b:HookScript("OnShow", function() if tr.p > 0 then tr.Draw(tr.p) end end)
    end
    s.Paint()
    return s
end

-- A button's text color. While the button is off it stays gray and this
-- color waits until it's on again.
function W.ButtonInk(b, c)
    if b.off and b.onColor then
        b.onColor = { c[1], c[2], c[3], c[4] or 1 }
    else
        W.TextColor(b.text, c)
    end
end

-- The same look on a button from a game template whose OnClick belongs to the
-- game (the bank's Buy tab). Sets the mouse and size scripts, never OnClick.
function W.DressButton(b, text)
    buttons[b] = true
    W.ButtonLook(b)
    b.text:SetText(text or "")
    b:SetScript("OnEnter", function() b.Hover(true) end)
    b:SetScript("OnLeave", function() b.Hover(false) end)
    b:SetScript("OnMouseDown", function() b.down = true; b.Paint() end)
    b:SetScript("OnMouseUp", function() b.down = false; b.Paint() end)
    -- PostClick, because callers set OnClick and that would drop a hook. A
    -- template's own PostClick is kept. b.gameSound: the game's own kit for this
    -- button when the player picks the game's sounds (Sound.Play's gameKit).
    local function click() if DUI.Sound then DUI.Sound.Play("click", b.gameSound) end end
    if b:GetScript("PostClick") then b:HookScript("PostClick", click) else b:SetScript("PostClick", click) end
    function b.SetActive(on)
        b.active = on
        b.Light(b:IsMouseOver() == true)
        W.ButtonInk(b, on and C.value or BTN.text)
    end
    -- Off: dimmed and ignores clicks.
    function b.SetOff(on)
        b.off = on and true or nil
        -- b.staysLive: the D-pad may stand on it from inside one of the game's
        -- windows, and the game redoes that window's buttons in the same call
        -- when it goes on or off. It looks off, and its click checks b.off.
        b:SetEnabled(not on or (b.staysLive == true and DUI.Pad.On()))
        b.Paint()
        b.Light(not on and b:IsMouseOver() == true)
        if b.glowWant or b.glowDriver then b.RefreshGlow() end
    end
    -- Hidden mid-hover gets no OnLeave: light the glow again when it comes back.
    b:HookScript("OnShow", function() if b.glowWant then b.RefreshGlow() end end)
    function b.FitWidth(min)
        local w = b.text:GetStringWidth()
        if type(w) ~= "number" then w = 60 end
        b:SetWidth(math.max(min or 90, w + 32))
    end
    -- The main action's glow (W.Glow).
    function b.SetGlow(on)
        b.glowWant = on and true or nil
        b.RefreshGlow()
    end
    function b.RefreshGlow() W.Glow(b) end
    return b
end

-- The glow on a window's main action: lights run round the button's band in
-- the accent, in the style picked in General (circling by default: two lights,
-- each trailing a tail that fades out along the band, a lap every lap seconds). They're stepped by hand while the button
-- is shown (a Translation animation moves in whole pixels and stutters this
-- slowly), so a hidden button costs nothing. The glow fades out on hover,
-- where the trace takes over, and rests while the button is off or motion is
-- switched off.
W.GLOW = { lap = 3.6, size = 14, light = 0.6, tail = 0.22, tailAlpha = 0.85 }

-- The styles (Motion.GLOW_STYLES) and the seconds one turn of each takes.
W.GLOW_STYLES, W.GLOW_STYLE_ORDER = DUI.Motion.GLOW_STYLES, DUI.Motion.GLOW_STYLE_ORDER
W.GlowChoices = DUI.Motion.GlowChoices
W.GLOW_LAP = { circle = 3.6, comet = 2.2, breathe = 2.8, twinkle = 2.4, shine = 3.2 }

-- The main buttons' style (General), "none" when switched off.
function W.ButtonGlowStyle()
    local s = DUI.Get and DUI:Get("general", "buttonGlow")
    if s == "none" then return "none" end
    return W.GLOW_STYLES[s] and s or "circle"
end

-- Split a distance round the band (clockwise from the top-left) into a side
-- (1 top, 2 right, 3 bottom, 4 left) and how far along that side.
local function glowSide(b, d)
    local L = b.glowLen
    for s = 1, 3 do
        if d < L[s] then return s, d end
        d = d - L[s]
    end
    return 4, d
end

-- How far in each corner sits (an angled end): top left, top right, bottom
-- right, bottom left.
local function glowCuts(b)
    return b.glowCutTL or 0, b.glowCutTR or 0, b.glowCut or 0, b.glowCutBL or 0
end

-- How round each corner is (shape.round): the radius of the curve the band runs
-- outside of, 0 for a square or angled corner. Top left, top right, bottom
-- right, bottom left, as glowCuts.
local NO_ROUND = {}
local function glowRound(b)
    local r = b.glowRound or NO_ROUND
    return r.tl or 0, r.tr or 0, r.br or 0, r.bl or 0
end

-- A point past a rounded corner is pulled onto the band's own curve (radius r
-- round the corner's center plus half the band), so a light turns the corner
-- the way the outline does instead of through its square.
local function glowBend(b, x, y)
    local i, T, w, h = b.glowInset, b.glowThick, b.glowW, b.glowH
    local tl, tr, br, bl = glowRound(b)
    for k = 1, 4 do
        local r = k == 1 and tl or k == 2 and tr or k == 3 and br or bl
        if r > 0 then
            local left, top = k == 1 or k == 4, k == 1 or k == 2
            local cx = left and (i + T + r) or (i + w - T - r)
            local cy = top and -(i + T + r) or -(i + h - T - r)
            local dx, dy = x - cx, y - cy
            if (left and dx < 0 or not left and dx > 0) and (top and dy > 0 or not top and dy < 0) then
                local d = math.sqrt(dx * dx + dy * dy)
                if d > 0 then
                    local s = (r + T / 2) / d
                    return cx + dx * s, cy + dy * s
                end
            end
        end
    end
    return x, y
end

-- The middle of the band at a distance round it.
local function glowPoint(b, d)
    local i, T, w, h, L = b.glowInset, b.glowThick, b.glowW, b.glowH, b.glowLen
    local tl, tr, br, bl = glowCuts(b)
    local side, along = glowSide(b, d % b.glowAround)
    if side == 1 then return glowBend(b, i + tl + along, -(i + T / 2)) end
    if side == 2 then
        local s = along / L[2]
        return glowBend(b, i + w - (tr + (br - tr) * s) - T / 2, -(i + h * s))
    end
    if side == 3 then return glowBend(b, i + w - br - along, -(i + h - T / 2)) end
    local s = along / L[4]
    return glowBend(b, i + bl + (tl - bl) * s + T / 2, -(i + h - h * s))
end

-- Textures come from two pools made as needed and reused every frame: soft dots
-- and plain strips. Whatever a frame doesn't use is hidden after it.
-- kind: true = a soft dot, "corner" = the shell's soft shadow corner (a halo's
-- corner), anything else = a plain strip carrying a two-color gradient.
local function glowTex(b, pool, kind)
    local t = pool[b.glowUse[pool] + 1]
    if not t then
        t = b.glowOn:CreateTexture(nil, b.glowLayer, nil, b.glowSub)
        if kind == "corner" then
            t:SetTexture(Style.SHELL_ART.SHADOW, "CLAMP", "CLAMP")
        else
            t:SetTexture(kind == true and MEDIA .. "glow.png" or WHITE)
        end
        t:SetBlendMode("ADD")
        if not kind and CreateColor then t.glowFrom, t.glowTo = CreateColor(1, 1, 1, 1), CreateColor(1, 1, 1, 1) end
        pool[#pool + 1] = t
    end
    b.glowUse[pool] = b.glowUse[pool] + 1
    return t
end

-- The pooled textures are placed, sized and colored on every frame of a glow,
-- and in a resting or pulsing glow most of that is the same as the frame
-- before. Each texture remembers what it was last given (only these set it),
-- so a call that would change nothing is skipped.
local function glowAnchor(t, point, rel, relPoint, x, y)
    if t.gX == x and t.gY == y and t.gRel == rel and t.gPoint == point and t.gRelPoint == relPoint then return end
    t.gX, t.gY, t.gRel, t.gPoint, t.gRelPoint = x, y, rel, point, relPoint
    t:ClearAllPoints()
    t:SetPoint(point, rel, relPoint, x, y)
end

local function glowSize(t, w, h)
    if t.gW == w and t.gH == h then return end
    t.gW, t.gH = w, h
    t:SetSize(w, h)
end

local function glowTint(t, r, g, b, a)
    if t.gR == r and t.gG == g and t.gB == b and t.gA == a then return end
    t.gR, t.gG, t.gB, t.gA = r, g, b, a
    t:SetVertexColor(r, g, b, a)
end

local function glowAlpha(t, a)
    if t.gAlpha == a then return end
    t.gAlpha = a
    t:SetAlpha(a)
end

-- A strip's two-color gradient, over a white vertex color (a plain vertex
-- color set afterwards would clear it), skipped when both colors are as before.
local function glowGradient(t, orientation, r0, g0, b0, a0, r1, g1, b1, a1)
    local from, to = t.glowFrom, t.glowTo
    if t.gOrient == orientation and from.r == r0 and from.g == g0 and from.b == b0 and from.a == a0
        and to.r == r1 and to.g == g1 and to.b == b1 and to.a == a1 then return end
    t.gOrient = orientation
    from.r, from.g, from.b, from.a = r0, g0, b0, a0
    to.r, to.g, to.b, to.a = r1, g1, b1, a1
    t:SetVertexColor(1, 1, 1, 1)
    t:SetGradient(orientation, from, to)
end

local function glowDot(b, d, size, c, alpha)
    if alpha <= 0.01 then return end
    local t = glowTex(b, b.glowDots, true)
    local x, y = glowPoint(b, d)
    glowAnchor(t, "CENTER", b.glowFrame or b, "TOPLEFT", x, y)
    glowSize(t, size, size)
    glowTint(t, c[1], c[2], c[3], 1)
    glowAlpha(t, alpha)
    t:Show()
end

-- Lean a texture's lower corners left by lean (an angled right end); only on a change.
local function glowLean(tex, lean)
    if tex.glowLean == lean or not tex.SetVertexOffset then return end
    tex.glowLean = lean
    DUI.SafeCall(tex.SetVertexOffset, tex, 2, -lean, 0)
    DUI.SafeCall(tex.SetVertexOffset, tex, 4, -lean, 0)
end

-- A strip on one side from p0 to p1 along it, alpha a0 and color c0 at p0 running
-- to a1 and c1 at p1. Its two colors are kept on the texture and refilled, so a
-- frame makes no new tables.
local cutA, cutB = { 0, 0, 0 }, { 0, 0, 0 }
local function glowPiece(b, side, p0, p1, a0, a1, c0, c1)
    local T, L = b.glowThick, b.glowLen[side]
    local q0, q1 = p0, p1
    -- A strip stops where a rounded corner's curve begins: a straight strip there
    -- would draw the corner square, outside the shape it runs round.
    if b.glowRound then
        local tl, tr, br, bl = glowRound(b)
        local from = side == 1 and tl or side == 2 and tr or side == 3 and br or bl
        local to = side == 1 and tr or side == 2 and br or side == 3 and bl or tl
        if from > 0 then q0 = math.max(q0, T + from) end
        if to > 0 then q1 = math.min(q1, L - T - to) end
    end
    -- The top and bottom strips cover the corners, so a side strip stops a
    -- strip's width short of them: the lights are added together, and both
    -- strips there drew a brighter square in each corner.
    if (side == 2 or side == 4) and b.glowH and b.glowH > 0 then
        local trim = T * L / b.glowH
        q0, q1 = math.max(q0, trim), math.min(q1, L - trim)
    end
    if q0 ~= p0 or q1 ~= p1 then
        if q1 - q0 < 0.5 then return end
        local f0, f1 = (q0 - p0) / (p1 - p0), (q1 - p0) / (p1 - p0)
        for k = 1, 3 do
            local from, to = c0[k], c1[k]
            cutA[k] = from + (to - from) * f0
            cutB[k] = from + (to - from) * f1
        end
        a0, a1 = a0 + (a1 - a0) * f0, a0 + (a1 - a0) * f1
        c0, c1, p0, p1 = cutA, cutB, q0, q1
    end
    if p1 - p0 < 0.5 or (a0 <= 0.01 and a1 <= 0.01) then return end
    local tex = glowTex(b, b.glowStrips)
    local i, T, w, h = b.glowInset, b.glowThick, b.glowW, b.glowH
    local tl, tr, br, bl = glowCuts(b)
    local len, x, y, lean = p1 - p0, 0, 0, 0
    local horiz = side == 1 or side == 3
    if side == 1 then x, y = i + tl + p0, -i
    elseif side == 2 then
        -- The right side may lean with an angled end: walk it as a share of its height.
        local L = b.glowLen[2]
        local f0, f1 = p0 / L, p1 / L
        x, y = i + w - T - (tr + (br - tr) * f0), -(i + h * f0)
        len, lean = h * (f1 - f0), (br - tr) * (f1 - f0)
    elseif side == 3 then x, y = i + w - br - p1, -(i + h - T)
    else
        -- The left side too, walked from the bottom up: the piece's top is at p1.
        local L = b.glowLen[4]
        local f0, f1 = p0 / L, p1 / L
        x, y = i + bl + (tl - bl) * f1, -(i + h - h * f1)
        len, lean = h * (f1 - f0), (tl - bl) * (f1 - f0)
    end
    glowAnchor(tex, "TOPLEFT", b.glowFrame or b, "TOPLEFT", x, y)
    if horiz then glowSize(tex, len, T) else glowSize(tex, T, len) end
    glowLean(tex, lean)
    tex:Show()
    -- Gradients run left to right and bottom to top; the right and bottom sides
    -- are walked the other way.
    if side == 2 or side == 3 then a0, a1, c0, c1 = a1, a0, c1, c0 end
    if tex.SetGradient and CreateColor then
        glowGradient(tex, horiz and "HORIZONTAL" or "VERTICAL", c0[1], c0[2], c0[3], a0, c1[1], c1[2], c1[3], a1)
    else
        DUI.Palette.Paint(tex, "SetVertexColor", c1, math.max(a0, a1))
    end
end

local mixA, mixB, mixC = { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 }
local function mix(out, a, b, t)
    out[1], out[2], out[3] = a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t
    return out
end

-- A tail walking back from head for long, round corners if it has to: top alpha
-- and cHead at the head, fading to low (nothing when left out) and cTail at its end.
local function glowTrail(b, head, long, top, cTail, cHead, low)
    low = low or 0
    local around = b.glowAround
    local left, at = long, head % around
    for _ = 1, 5 do
        if left <= 0.5 then return end
        local s, a = glowSide(b, at)
        local piece = math.min(left, a)
        if piece > 0 then
            local f0, f1 = (left - piece) / long, left / long
            glowPiece(b, s, a - piece, a, low + (top - low) * f0, low + (top - low) * f1, mix(mixA, cTail, cHead, f0), mix(mixB, cTail, cHead, f1))
        end
        left = left - piece
        at = at - piece - 0.001
        if at < 0 then at = at + around end
    end
end

local TAU = 2 * math.pi
local STYLE = {}

-- Two lights chase each other round, one in each end of the accent.
function STYLE.circle(b, at, fade, lo, hi, size)
    local G, around = W.GLOW, b.glowAround
    for n = 1, 2 do
        local c = n == 1 and lo or hi
        local head = ((at + (n - 1) / 2) % 1) * around
        glowTrail(b, head, G.tail * around, G.tailAlpha * fade, c, c)
        glowDot(b, head, size, c, G.light * fade)
    end
end

-- One bright light with a long tail running from one end of the accent to the other.
function STYLE.comet(b, at, fade, lo, hi, size)
    local head = at * b.glowAround
    glowTrail(b, head, 0.5 * b.glowAround, 0.95 * fade, lo, hi)
    glowDot(b, head, size * 1.25, hi, 0.75 * fade)
end

-- The whole edge lit, slowly brightening and dimming.
function STYLE.breathe(b, at, fade, lo, hi, size)
    local L = b.glowLen
    local a = (0.2 + 0.6 * (0.5 - 0.5 * math.cos(at * TAU))) * fade
    glowPiece(b, 1, 0, L[1], a, a, lo, hi)
    glowPiece(b, 2, 0, L[2], a, a, hi, hi)
    glowPiece(b, 3, 0, L[3], a, a, hi, lo)
    glowPiece(b, 4, 0, L[4], a, a, lo, lo)
    local x = b.glowAround
    glowDot(b, L[1] + L[2] / 2, size, hi, a * 0.6)
    glowDot(b, x - L[4] / 2, size, lo, a * 0.6)
end

-- Sparks wink on and off at a new spot round the edge each time.
STYLE.SPARKS = 5
function STYLE.twinkle(b, at, fade, lo, hi, size)
    local around, N = b.glowAround, STYLE.SPARKS
    for k = 1, N do
        local t = at * 2 + (k - 1) / N
        local turn = math.floor(t)
        local f = t - turn
        if f < 0.5 then
            local spot = ((k * 0.618 + turn * 0.371) % 1) * around
            local a = math.sin(f * TAU) * fade
            local c = mix(mixC, lo, hi, (k - 1) / (N - 1))
            glowTrail(b, spot, 0.06 * around, 0.7 * a, c, c)
            glowDot(b, spot, size * 0.8, c, 0.9 * a)
        end
    end
end

-- A gleam crosses the top and bottom edges together, then a rest.
function STYLE.shine(b, at, fade, lo, hi, size)
    local p = at / 0.45
    if p >= 1 then return end
    local L = b.glowLen
    local e = math.sin(p * math.pi) * fade
    local top, long = p * L[1], 0.3 * L[1]
    glowPiece(b, 1, math.max(0, top - long), top, 0, e, lo, hi)
    glowDot(b, top, size, hi, 0.8 * e)
    -- The bottom is walked right to left, so its light sits at the near end.
    local bot = L[3] * (1 - p)
    glowPiece(b, 3, bot, math.min(L[3], bot + long), e, 0, hi, lo)
    glowDot(b, L[1] + L[2] + bot, size, hi, 0.8 * e)
end

-- Signals: glow shapes drawn just outside a square-cornered frame, picked as a
-- spell's glow Style in the Cooldown Manager. Every distance is a
-- share of the frame's short side, measured from its edge to the middle of the
-- stroke, so they grow and shrink with it. At rest nothing reaches further than
-- W.SIGNAL_REACH past the edge: the game's own spell alert is 1.4 times the button,
-- a fifth of it past each side. Each is fn(b, at, fade, lo, hi, size, age), age =
-- seconds since it was lit; one that returns "keep" drew nothing new and what it drew stays, "still" has stopped moving, so its
-- clock stops and what it drew stays. With motion off each draws its resting state
-- and stands still. Not in the shared glow style menus (main buttons, nameplates).
W.SIGNAL_REACH = 0.2
W.SIGNALS = {}
-- Their names in the Cooldown Manager's Style menu, after Ring (the game's proc glow).
W.SIGNAL_ORDER = { "bracket", "tap", "ripple", "band", "chase", "dash" }
W.SIGNAL_NAMES = { bracket = "Brackets", tap = "Ticks", ripple = "Ripple", band = "Band", chase = "Chase", dash = "Dashes" }
local SIG = W.SIGNALS
-- Each signal's numbers, shares of the short side (seconds for times).
W.SIGNAL_SIZES = {}
local SIZES = W.SIGNAL_SIZES
local HALO_ALPHA = 0.45
local sigMid = { 0, 0, 0 }
local WHITE_RGB = { 1, 1, 1 }

local function easeOut(p)
    p = math.max(0, math.min(1, p))
    return 1 - (1 - p) ^ 3
end

local function sigStill() return not (DUI.Motion and DUI.Motion.On()) end

-- Puts the band out past the frame's edge (to the stroke's middle), thick wide,
-- and works out its sides the way glowPiece walks them.
local function sigBand(b, out, thick)
    local s = b.glowShort
    local T = math.max(1, s * thick)
    local i = -(s * out + T / 2)
    b.glowInset, b.glowThick = i, T
    local w, h = b.glowFW - 2 * i, b.glowFH - 2 * i
    b.glowW, b.glowH = w, h
    local L = b.glowLen
    L[1], L[2], L[3], L[4] = w, h, w, h
    b.glowAround = 2 * (w + h)
end

-- The color at p along a side: left to right across the frame.
local function sideColor(out, b, side, p, lo, hi)
    local f = 0
    if side == 1 then f = p / b.glowLen[1]
    elseif side == 2 then f = 1
    elseif side == 3 then f = 1 - p / b.glowLen[3] end
    return mix(out, lo, hi, f)
end

-- A run of the band from d0 to d1 (clockwise from the top-left corner), across
-- corners if it has to.
local function sigSpan(b, d0, d1, a, lo, hi)
    local L, start = b.glowLen, 0
    for side = 1, 4 do
        local e = start + L[side]
        local p0, p1 = math.max(d0, start) - start, math.min(d1, e) - start
        if p1 > p0 then
            glowPiece(b, side, p0, p1, a, a, sideColor(mixA, b, side, p0, lo, hi), sideColor(mixB, b, side, p1, lo, hi))
        end
        start = e
    end
end

local function sigOutline(b, a, lo, hi)
    local L = b.glowLen
    glowPiece(b, 1, 0, L[1], a, a, lo, hi)
    glowPiece(b, 2, 0, L[2], a, a, hi, hi)
    glowPiece(b, 3, 0, L[3], a, a, hi, lo)
    glowPiece(b, 4, 0, L[4], a, a, lo, lo)
end

-- Dashes round the band, dash long with gap between, shifted on by offset.
local function sigDashes(b, dash, gap, offset, a, lo, hi)
    local step, around = dash + gap, b.glowAround
    if step <= 0 then return end
    local d = -(offset % step)
    while d < around do
        local d0, d1 = math.max(0, d), math.min(around, d + dash)
        if d1 > d0 then sigSpan(b, d0, d1, a, lo, hi) end
        d = d + step
    end
end

-- The halo: a soft light from the band's middle out to reach past the frame's
-- edge, its sides plain strips fading outward, its corners the shell's soft
-- shadow corner. The halo's own sides, as the band's: top left to right, right
-- top down, bottom right to left, left bottom up.
-- The shadow art is solid from 0.625 in, so each corner takes the part before it.
local HALO_CORNER = { { 0, 0.625, 0, 0.625 }, { 0.625, 0, 0, 0.625 }, { 0.625, 0, 0.625, 0 }, { 0, 0.625, 0.625, 0 } }
local function haloFrame(b)
    local c = b.glowInset + b.glowThick / 2
    return c, b.glowFW - c, -c, -(b.glowFH - c)
end

local function haloEdge(b, side, p0, p1, H, c, a)
    if p1 - p0 < 0.5 or H < 0.5 or a <= 0.01 then return end
    local t = glowTex(b, b.glowHaloEdges)
    local X0, X1, Y0, Y1 = haloFrame(b)
    local f = b.glowFrame or b
    local r, g, bl = c[1], c[2], c[3]
    local grad = t.SetGradient and glowGradient or nil
    if side == 1 then
        glowAnchor(t, "BOTTOMLEFT", f, "TOPLEFT", X0 + p0, Y0)
        glowSize(t, p1 - p0, H)
        if grad then grad(t, "VERTICAL", r, g, bl, a, r, g, bl, 0) end
    elseif side == 2 then
        glowAnchor(t, "TOPLEFT", f, "TOPLEFT", X1, Y0 - p0)
        glowSize(t, H, p1 - p0)
        if grad then grad(t, "HORIZONTAL", r, g, bl, a, r, g, bl, 0) end
    elseif side == 3 then
        glowAnchor(t, "TOPLEFT", f, "TOPLEFT", X1 - p1, Y1)
        glowSize(t, p1 - p0, H)
        if grad then grad(t, "VERTICAL", r, g, bl, 0, r, g, bl, a) end
    else
        glowAnchor(t, "BOTTOMRIGHT", f, "TOPLEFT", X0, Y1 + p0)
        glowSize(t, H, p1 - p0)
        if grad then grad(t, "HORIZONTAL", r, g, bl, 0, r, g, bl, a) end
    end
    t:Show()
end

local function haloCorner(b, k, H, c, a)
    if H < 0.5 or a <= 0.01 then return end
    local t = glowTex(b, b.glowHaloCorners, "corner")
    local X0, X1, Y0, Y1 = haloFrame(b)
    local f = b.glowFrame or b
    if k == 1 then glowAnchor(t, "BOTTOMRIGHT", f, "TOPLEFT", X0, Y0)
    elseif k == 2 then glowAnchor(t, "BOTTOMLEFT", f, "TOPLEFT", X1, Y0)
    elseif k == 3 then glowAnchor(t, "TOPLEFT", f, "TOPLEFT", X1, Y1)
    else glowAnchor(t, "TOPRIGHT", f, "TOPLEFT", X0, Y1) end
    glowSize(t, H, H)
    if t.gCorner ~= k then
        t.gCorner = k
        t:SetTexCoord(HALO_CORNER[k][1], HALO_CORNER[k][2], HALO_CORNER[k][3], HALO_CORNER[k][4])
    end
    glowTint(t, c[1], c[2], c[3], 1)
    glowAlpha(t, a)
    t:Show()
end

-- How deep a halo is when the band's middle sits out past the edge.
local function haloDepth(b, out) return math.max(0, (W.SIGNAL_REACH - out) * b.glowShort) end

local function haloAll(b, H, c, a)
    local X0, X1, Y0, Y1 = haloFrame(b)
    local w, h = X1 - X0, Y0 - Y1
    for side = 1, 4 do haloEdge(b, side, 0, (side == 1 or side == 3) and w or h, H, c, a) end
    for k = 1, 4 do haloCorner(b, k, H, c, a) end
end

-- A white flash over the frame as something arrives.
local function sigFlash(b, age)
    if sigStill() or age >= DUI.Motion.SLOW then return end
    local p = age / DUI.Motion.SLOW
    local t = glowTex(b, b.glowDots, true)
    glowAnchor(t, "CENTER", b.glowFrame or b, "CENTER", 0, 0)
    local size = b.glowShort * (0.6 + 1.2 * p)
    glowSize(t, size, size)
    glowTint(t, 1, 1, 1, 1)
    glowAlpha(t, 0.6 * (1 - p))
    t:Show()
end

-- Proc: four corner brackets fly in from further out and settle, then pulse.
SIZES.bracket = { out = 0.12, from = 0.82, arm = 0.34, thick = 0.10, beat = 1.26 }
function SIG.bracket(b, _, fade, lo, hi, _, age)
    local P, still = SIZES.bracket, sigStill()
    local e = still and 1 or easeOut(age / DUI.Motion.NORMAL)
    local out = P.out + (P.from - P.out) * (1 - e)
    sigBand(b, out, P.thick)
    local pulse = still and 1 or 0.75 + 0.25 * math.sin(age * TAU / P.beat)
    -- Seen from the first frame, brightening as they land: fight info never waits.
    local a = (0.4 + 0.6 * e) * pulse * fade
    local L, arm = b.glowLen, P.arm * b.glowShort
    local armW, armH = math.min(arm, L[1] / 2), math.min(arm, L[2] / 2)
    glowPiece(b, 1, 0, armW, a, a, lo, lo)
    glowPiece(b, 1, L[1] - armW, L[1], a, a, hi, hi)
    glowPiece(b, 2, 0, armH, a, a, hi, hi)
    glowPiece(b, 2, L[2] - armH, L[2], a, a, hi, hi)
    glowPiece(b, 3, 0, armW, a, a, hi, hi)
    glowPiece(b, 3, L[3] - armW, L[3], a, a, lo, lo)
    glowPiece(b, 4, 0, armH, a, a, lo, lo)
    glowPiece(b, 4, L[4] - armH, L[4], a, a, lo, lo)
    -- The halo follows the brackets only.
    local H, ha = haloDepth(b, P.out), HALO_ALPHA * a
    local X0, X1, Y0, Y1 = haloFrame(b)
    local w, h = X1 - X0, Y0 - Y1
    local hw, hh = math.min(arm, w / 2), math.min(arm, h / 2)
    for k = 1, 4 do haloCorner(b, k, H, (k == 1 or k == 4) and lo or hi, ha) end
    haloEdge(b, 1, 0, hw, H, lo, ha); haloEdge(b, 1, w - hw, w, H, hi, ha)
    haloEdge(b, 2, 0, hh, H, hi, ha); haloEdge(b, 2, h - hh, h, H, hi, ha)
    haloEdge(b, 3, 0, hw, H, hi, ha); haloEdge(b, 3, w - hw, w, H, lo, ha)
    haloEdge(b, 4, 0, hh, H, lo, ha); haloEdge(b, 4, h - hh, h, H, lo, ha)
    sigFlash(b, age)
    if still then return "still" end
end

-- Usable: a tick on the middle of each side taps in toward the frame and eases
-- back out, one tap every cycle. A bar's short ends get none.
SIZES.tap = { out = 0.08, from = 0.20, long = 0.40, thick = 0.10, cycle = 0.8, hold = 0.5 }
function SIG.tap(b, _, fade, lo, hi, _, age)
    local P, still = SIZES.tap, sigStill()
    local tap = 1
    if not still then
        local M, c = DUI.Motion, age % P.cycle
        if c < M.NORMAL then tap = easeOut(c / M.NORMAL)
        else tap = 1 - math.max(0, (c - P.hold) / (P.cycle - P.hold)) end
    end
    local out = P.out + (P.from - P.out) * (1 - tap)
    sigBand(b, out, P.thick)
    local a = (0.6 + 0.4 * tap) * fade
    local L, long = b.glowLen, P.long * b.glowShort
    local fw, fh = b.glowFW, b.glowFH
    local H, ha = haloDepth(b, P.out), HALO_ALPHA * a
    local X0, X1, Y0, Y1 = haloFrame(b)
    local w, h = X1 - X0, Y0 - Y1
    mix(sigMid, lo, hi, 0.5)
    if fh <= fw * 1.25 then
        glowPiece(b, 1, (L[1] - long) / 2, (L[1] + long) / 2, a, a, sigMid, sigMid)
        glowPiece(b, 3, (L[3] - long) / 2, (L[3] + long) / 2, a, a, sigMid, sigMid)
        haloEdge(b, 1, (w - long) / 2, (w + long) / 2, H, sigMid, ha)
        haloEdge(b, 3, (w - long) / 2, (w + long) / 2, H, sigMid, ha)
    end
    if fw <= fh * 1.25 then
        glowPiece(b, 2, (L[2] - long) / 2, (L[2] + long) / 2, a, a, hi, hi)
        glowPiece(b, 4, (L[4] - long) / 2, (L[4] + long) / 2, a, a, lo, lo)
        haloEdge(b, 2, (h - long) / 2, (h + long) / 2, H, hi, ha)
        haloEdge(b, 4, (h - long) / 2, (h + long) / 2, H, lo, ha)
    end
    if still then return "still" end
end

-- Ready: two ripples run out from the edge and fade, then a thin lit edge stays.
SIZES.ripple = { reach = 0.55, thick = 0.08, thin = 0.04, edge = 0.05, edgeThick = 0.05, edgeAlpha = 0.55 }
function SIG.ripple(b, _, fade, lo, hi, _, age)
    local P, M, still = SIZES.ripple, DUI.Motion, sigStill()
    local done = still or age >= M.NORMAL + M.SLOW
    if not done then
        for k = 0, 1 do
            local q = (age - k * M.NORMAL) / M.SLOW
            if q > 0 and q < 1 then
                sigBand(b, P.reach * easeOut(q), P.thick - (P.thick - P.thin) * q)
                mix(sigMid, lo, hi, q)
                sigOutline(b, (1 - q) * fade, sigMid, sigMid)
            end
        end
    end
    local e = done and 1 or easeOut((age - M.NORMAL) / M.SLOW)
    local a = P.edgeAlpha * e * fade
    sigBand(b, P.edge, P.edgeThick)
    sigOutline(b, a, lo, hi)
    haloAll(b, haloDepth(b, P.edge), lo, HALO_ALPHA * a)
    if done then return "still" end
end

-- Band: a steady lit band all round over a faint track.
SIZES.band = { out = 0.08, thick = 0.10, track = 0.08 }
function SIG.band(b, _, fade, lo, hi)
    local P = SIZES.band
    sigBand(b, P.out, P.thick)
    sigOutline(b, P.track * fade, WHITE_RGB, WHITE_RGB)
    sigOutline(b, 0.9 * fade, lo, hi)
    return "still"
end

-- Recast: one fast comet round the edge, its tail in one color, its head the other.
SIZES.chase = { out = 0.10, thick = 0.10, lap = 1.0, head = 0.50 }
function SIG.chase(b, _, fade, lo, hi, _, age)
    local P, still = SIZES.chase, sigStill()
    sigBand(b, P.out, P.thick)
    local head = (still and 0 or (age / P.lap) % 1) * b.glowAround
    glowTrail(b, head, 0.5 * b.glowAround, 0.95 * fade, lo, hi)
    glowDot(b, head, P.head * b.glowShort, hi, 0.8 * fade)
    if still then return "still" end
end

-- New item: one light running round a slot's own ring. It turns from lo to hi
-- toward its head and glows softly in lo, so the ring keeps its color. It runs on
-- the ring itself (shape.inset and shape.thick) instead of outside the frame, and
-- every one on screen is at the same spot, however long each has been lit.
SIZES.orbit = { thick = 0.06, lap = 2.4, tail = 0.24, lead = 0.06, bloom = 0.6, blooms = 5, strength = 0.44, rate = 40, rest = 0.15, halo = 0.16 }

-- A stretch of the light on a rounded corner, where the strips stop: small soft
-- dots, close enough to read as one line, follow the curve instead.
local function orbitCorner(b, from, to, top, low, lo, hi)
    local T, round, L = b.glowThick, b.glowRound, b.glowLen
    if not round then return end
    local n = math.ceil((to - from) / T)
    for k = 0, n do
        local f = k / n
        local d = (from + (to - from) * f) % b.glowAround
        local side, along = glowSide(b, d)
        local r = (round.tl or 0) + T
        if r > T and (along < r or along > L[side] - r) then
            glowDot(b, d, 3 * T, mix(mixC, lo, hi, f), low + (top - low) * f)
        end
    end
end

-- A bag full of new loot has one of these on every slot, all at the same spot, so
-- the first of each color works a step out and the others copy its pieces.
local orbitFirst = setmetatable({}, { __mode = "kv" })   -- lo color -> the host that drew this step

local function orbitCopy(b, from)
    local rel = b.glowFrame or b
    for k = 1, from.glowShown[from.glowDots] or 0 do
        local o, t = from.glowDots[k], glowTex(b, b.glowDots, true)
        glowAnchor(t, o.gPoint, rel, o.gRelPoint, o.gX, o.gY)
        glowSize(t, o.gW, o.gH)
        glowTint(t, o.gR, o.gG, o.gB, 1)
        glowAlpha(t, o.gAlpha)
        t:Show()
    end
    for k = 1, from.glowShown[from.glowStrips] or 0 do
        local o, t = from.glowStrips[k], glowTex(b, b.glowStrips)
        glowAnchor(t, o.gPoint, rel, o.gRelPoint, o.gX, o.gY)
        glowSize(t, o.gW, o.gH)
        local c0, c1 = o.glowFrom, o.glowTo
        if o.gOrient then glowGradient(t, o.gOrient, c0.r, c0.g, c0.b, c0.a, c1.r, c1.g, c1.b, c1.a) end
        t:Show()
    end
end

function SIG.orbit(b, _, fade, lo, hi)
    local P, s = SIZES.orbit, b.glowShort
    local T, inset = b.glowOnThick or s * P.thick, b.glowOnInset or 0
    local r = b.glowRound and b.glowRound.tl or 0
    local still = sigStill()
    local step = still and 0 or math.floor(GetTime() * P.rate)
    local same = b.orbitW == b.glowFW and b.orbitH == b.glowFH and b.orbitT == T and b.orbitInset == inset and b.orbitR == r
    if not still and same and b.orbitStep == step and b.orbitFade == fade and b.orbitLo == lo then return "keep" end
    b.orbitW, b.orbitH, b.orbitT, b.orbitInset, b.orbitR = b.glowFW, b.glowFH, T, inset, r
    b.orbitStep, b.orbitFade, b.orbitLo = step, fade, lo
    if not still then
        local first = orbitFirst[lo]
        if first and first ~= b and fade == 1 and first.orbitFade == 1 and first.orbitStep == step and first.glowLive
            and first.orbitLo == lo and first.glowColors[2] == hi and first.orbitW == b.orbitW and first.orbitH == b.orbitH
            and first.orbitT == T and first.orbitInset == inset and first.orbitR == r then
            return orbitCopy(b, first)
        end
        orbitFirst[lo] = b
    end
    sigBand(b, -(inset + T / 2) / s, T / s)
    if still then
        sigOutline(b, P.rest * fade, hi, hi)
        haloAll(b, P.halo * s, lo, 0.8 * fade)
        return "still"
    end
    local around = b.glowAround
    local head = (step / P.rate / P.lap % 1) * around
    local tail, lead = P.tail * around, P.lead * around
    for k = 0, P.blooms - 1 do
        local f = k / P.blooms
        glowDot(b, head - f * tail, P.bloom * s, lo, P.strength * (1 - f) * fade)
    end
    glowTrail(b, head, tail, fade, lo, hi)
    glowTrail(b, head + lead, lead, 0, hi, hi, fade)
    orbitCorner(b, head - tail, head, fade, 0, lo, hi)
    orbitCorner(b, head, head + lead, 0, fade, hi, hi)
end

-- Missing: a dashed outline standing still, breathing slowly.
SIZES.dash = { out = 0.10, thick = 0.07, dash = 0.18, gap = 0.14, low = 0.35, high = 0.90, beat = 1.6 }
function SIG.dash(b, _, fade, lo, hi, _, age)
    local P, still = SIZES.dash, sigStill()
    sigBand(b, P.out, P.thick)
    local a = still and P.high or P.low + (P.high - P.low) * (0.5 - 0.5 * math.cos(age * TAU / P.beat))
    local s = b.glowShort
    sigDashes(b, P.dash * s, P.gap * s, 0, a * fade, lo, hi)
    if still then return "still" end
end

-- Styles added by plugins (API AddGlowStyle): draw(g, at, lo, hi, size)
-- with g's helpers below, which take distances as shares of the way round
-- (clockwise from the top-left corner), so a style needs no sizes of its own.
local ADDED, BROKEN = {}, {}
local Ctx = {}
Ctx.__index = Ctx
local function color(c, fallback)
    if type(c) == "table" and type(c[1]) == "number" and type(c[2]) == "number" and type(c[3]) == "number" then return c end
    return fallback
end
function Ctx:Light(at, size, c, alpha)
    if type(at) ~= "number" or type(size) ~= "number" or type(alpha) ~= "number" then return end
    glowDot(self.b, (at % 1) * self.b.glowAround, size, color(c, self.lo), math.min(1, alpha) * self.fade)
end
function Ctx:Trail(at, length, alpha, tail, head)
    if type(at) ~= "number" or type(length) ~= "number" or type(alpha) ~= "number" then return end
    local a = self.b.glowAround
    local c = color(head, self.lo)
    glowTrail(self.b, (at % 1) * a, math.max(0, math.min(1, length)) * a, math.min(1, alpha) * self.fade, color(tail, c), c)
end
function Ctx:Edge(side, from, to, a0, a1, c0, c1)
    local L = self.b.glowLen[side]
    if not L or type(from) ~= "number" or type(to) ~= "number" or type(a0) ~= "number" then return end
    from, to = math.max(0, math.min(1, from)), math.max(0, math.min(1, to))
    if type(a1) ~= "number" then a1 = a0 end
    c0 = color(c0, self.lo)
    glowPiece(self.b, side, from * L, to * L, math.min(1, a0) * self.fade, math.min(1, a1) * self.fade, c0, color(c1, c0))
end

-- Adds a style to every glow menu. lap = seconds a turn; draw as above. A style
-- that errors is reported once and drawn as Circling from then on.
function W.AddGlowStyle(key, label, lap, draw)
    local M = DUI.Motion
    if not M.GLOW_STYLES[key] then M.GLOW_STYLE_ORDER[#M.GLOW_STYLE_ORDER + 1] = key end
    M.GLOW_STYLES[key] = label
    W.GLOW_LAP[key] = lap
    ADDED[key], BROKEN[key] = draw, nil
end

local function drawAdded(b, draw, at, fade, lo, hi, size)
    local g = b.glowCtx
    if not g then g = setmetatable({ b = b }, Ctx); b.glowCtx = g end
    -- The helpers apply the fade in and out, so a style's own alphas stay 0 to 1.
    g.width, g.height, g.lo, g.hi, g.fade = b.glowW, b.glowH, lo, hi, fade
    local ok, err = pcall(draw, g, at, lo, hi, size)
    if not ok then
        BROKEN[b.glowStyle] = true
        if geterrorhandler then geterrorhandler()(err) end
    end
end

local function glowHideRest(b)
    for pool, used in pairs(b.glowUse) do
        for k = used + 1, b.glowShown[pool] or 0 do pool[k]:Hide() end
        b.glowShown[pool] = used
        b.glowUse[pool] = 0
    end
end

-- Draw the style where the clock says.
local function glowPlace(b)
    local f = b.glowFrame or b
    local w, h = f:GetWidth(), f:GetHeight()
    if type(w) ~= "number" or type(h) ~= "number" then return end
    local signal = SIG[b.glowStyle]
    if signal then
        if w <= 0 or h <= 0 then return end
        b.glowFW, b.glowFH, b.glowShort = w, h, math.min(w, h)
        local lo, hi = b.glowColors[1], b.glowColors[2]
        local done = signal(b, b.glowAt, b.glowFade, lo, hi, b.glowSize, b.glowAge or 0)
        if done == "keep" then return end   -- nothing moved since the last frame
        glowHideRest(b)
        -- Standing still: the clock stops, what it drew stays, and the sizer
        -- redraws it if the frame changes size.
        if done == "still" then b.glowDriver:Hide() end
        return
    end
    -- Sized by what it's on (shape.scale), so it grows and shrinks with it.
    local sc = b.glowScale
    if sc then
        local short = math.min(w, h)
        b.glowThick = math.max(b.glowMinThick or 1, short * sc.thick)
        b.glowSize = short * sc.size
        -- out: how far past the edge the band sits.
        if type(sc.out) == "number" then b.glowInset = -short * sc.out end
    end
    local i, T = b.glowInset, b.glowThick
    local tl, tr, br, bl = glowCuts(b)
    w, h = w - 2 * i, h - 2 * i
    if w <= T + math.max(tl + tr, br + bl) or h <= T then return end
    b.glowW, b.glowH = w, h
    local L = b.glowLen
    L[1], L[2], L[3] = w - tl - tr, math.sqrt(h * h + (br - tr) ^ 2), w - br - bl
    L[4] = math.sqrt(h * h + (tl - bl) ^ 2)
    b.glowAround = L[1] + L[2] + L[3] + L[4]
    local lo, hi, size = b.glowColors[1], b.glowColors[2], b.glowSize or W.GLOW.size
    local added = ADDED[b.glowStyle]
    if added and not BROKEN[b.glowStyle] then
        drawAdded(b, added, b.glowAt, b.glowFade, lo, hi, size)
    else
        (STYLE[b.glowStyle] or STYLE.circle)(b, b.glowAt, b.glowFade, lo, hi, size)
    end
    glowHideRest(b)
end

-- The host keeps one pair table (and, for a single-color accent, its two
-- colors), refilled each time: a glow is lit again on every target switch.
local function glowSetColors(b, lo, hi)
    local c = b.glowColorsKept
    if not c then
        c = {}
        b.glowColorsKept = c
    end
    c[1], c[2] = lo, hi
    b.glowColors = c
end

local function glowPaint(b)
    local lo, hi
    if CreateColor then lo, hi = Style.AccentPair() end
    if not lo then
        local r, g, bl = Style.Accent()
        lo, hi = b.glowSolidLo or {}, b.glowSolidHi or {}
        b.glowSolidLo, b.glowSolidHi = lo, hi
        lo[1], lo[2], lo[3] = r, g, bl
        hi[1], hi[2], hi[3] = r, g, bl
    end
    glowSetColors(b, lo, hi)
end

local function glowFadeTo(b, to, dur, done)
    local M = DUI.Motion
    -- A fade still running when the glow stops must not draw the lights again.
    local step = b.glowFadeStep
    if not step then
        step = function(v)
            b.glowFade = v
            if b.glowDriver:IsShown() then glowPlace(b) end
        end
        b.glowFadeStep = step
    end
    if M then M.Tween(b.glowDots, b.glowFade, to, dur, step, done)
    else step(to); if done then done() end end
end

-- b holds the lights and their clock; the textures go on b, or opts.parent,
-- in opts.layer and opts.sub (BORDER 7 by default).
local function glowMake(b, opts)
    local px = DUI.Pixel.Px
    local on = (opts and opts.parent) or b
    b.glowOn = on
    b.glowLayer, b.glowSub = (opts and opts.layer) or "BORDER", (opts and opts.sub) or 7
    b.glowInset, b.glowThick = px(on, 1), px(on, 3) - px(on, 1)
    b.glowAt, b.glowFade, b.glowLen = 0, 1, {}
    b.glowDots, b.glowStrips, b.glowHaloEdges, b.glowHaloCorners = {}, {}, {}, {}
    b.glowUse = { [b.glowDots] = 0, [b.glowStrips] = 0, [b.glowHaloEdges] = 0, [b.glowHaloCorners] = 0 }
    b.glowShown = {}
    b.glowAge = 0
    -- The clock, a frame of its own so it stops with what it's on.
    local d = CreateFrame("Frame", nil, on)
    d:SetScript("OnUpdate", function(self, dt)
        -- The client can run a clock's update once more in the frame it was hidden.
        if not self:IsShown() then return end
        b.glowAge = b.glowAge + dt
        b.glowAt = (b.glowAt + dt / (W.GLOW_LAP[b.glowStyle] or W.GLOW.lap)) % 1
        glowPlace(b)
    end)
    b.glowDriver = d
    function b.GlowHover(hovered)
        if b.glowDriver:IsShown() then glowFadeTo(b, hovered and 0 or 1, hovered and DUI.Motion.FAST or DUI.Motion.NORMAL) end
    end
end

local function glowShow(b, live)
    b.glowLive = live == true
    b.glowDriver:SetShown(live == true)
    if not live then
        -- End a hover fade left running, or it would leave the lights frozen.
        if DUI.Motion then DUI.Motion.Tween(b.glowDots, b.glowFade, b.glowFade, 0) end
        glowHideRest(b)
    end
end

function W.Glow(b)
    local M = DUI.Motion
    local style = W.ButtonGlowStyle()
    local live = b.glowWant and not b.off and style ~= "none" and (not M or M.On())
    if not live and not b.glowDriver then return end
    if not b.glowDriver then glowMake(b) end
    b.glowStyle = style
    glowShow(b, live)
    if live then
        glowPaint(b)
        -- Stop a hover fade left running, then start from the mouse as it is.
        if M then M.Tween(b.glowDots, b.glowFade, b.glowFade, 0) end
        b.glowFade = b:IsMouseOver() == true and 0 or 1
        glowPlace(b)
    end
end

-- The same lights round anything else of Daylight UI's (the nameplate target
-- outline, a Cooldown Manager glow). host holds them; shape says how:
--   style   one of W.GLOW_STYLES (circle when left out)
--   frame   what they run round; inset  in from its edges (negative = outside it)
--   thick   how wide a strip is; cut  how far in the lower right corner sits
--           (or cuts = { tl, tr, br, bl }, each corner in from its side)
--   round   { tl, tr, br, bl }: a rounded corner's radius, so lights turn it on
--           the curve and no strip draws the corner square
--   size    a light's size; scale  { size, thick } as shares of the frame's
--           short side instead, following it as it resizes (thick is then the least)
--   lo, hi  the two colors (default: the accent's ends)
--   parent, layer, sub  where the textures go (read the first time only)
--   scale.out  how far past the edge the band sits, a share of the short side
-- They ease in when switched on and out when off; motion off keeps them away.
-- A signal (style from W.SIGNALS) brings its own sizes and arrival instead:
-- it starts at full strength (the caller fades its own frame), runs on square
-- corners (cut and round are left out, but for "orbit"), draws its resting state with motion
-- off, and goes away at once when switched off.
local function signalAround(host, on, shape)
    if not on then
        if host.glowLive then glowShow(host, false) end
        return
    end
    local style = shape.style
    local fresh = not host.glowLive or host.glowStyle ~= style
    host.glowStyle = style
    local frame = shape.frame or host.glowFrame or host
    host.glowFrame = frame
    host.glowCut, host.glowCutTL, host.glowCutTR, host.glowCutBL, host.glowRound = 0, 0, 0, 0, nil
    host.glowSize, host.glowScale = shape.size, nil
    if fresh then host.orbitStep = nil end
    host.glowOnInset, host.glowOnThick = shape.inset, shape.thick   -- only "orbit" runs on the frame's own ring
    if style == "orbit" then host.glowRound = shape.round end
    if shape.lo then glowSetColors(host, shape.lo, shape.hi or shape.lo) else glowPaint(host) end
    if fresh then host.glowAge, host.glowAt = 0, 0 end
    -- A light's fade still running would keep writing the strength.
    if DUI.Motion then DUI.Motion.Tween(host.glowDots, host.glowFade, host.glowFade, 0) end
    host.glowFade = 1
    -- A still signal has no clock running, so this follows the frame's size.
    local sizer = host.glowSizer
    if not sizer then
        sizer = CreateFrame("Frame", nil, host.glowOn)
        sizer:SetScript("OnSizeChanged", function()
            if host.glowLive and SIG[host.glowStyle] then glowPlace(host) end
        end)
        host.glowSizer = sizer
    end
    if sizer.glowOf ~= frame then
        sizer.glowOf = frame
        sizer:ClearAllPoints()
        sizer:SetAllPoints(frame)
    end
    host.glowLive = true
    host.glowDriver:Show()
    glowPlace(host)
end

function W.GlowAround(host, on, shape)
    local M = DUI.Motion
    local signal = shape and SIG[shape.style] ~= nil
    if host.glowDriver and SIG[host.glowStyle] and (signal or not on) then
        return signalAround(host, on, shape)
    end
    local live = on and (signal or not M or M.On())
    if not host.glowDriver then
        if not live then return end
        glowMake(host, shape)
    end
    if signal then return signalAround(host, true, shape) end
    if not live then
        if not host.glowDriver:IsShown() then return end
        if M and M.On() then
            glowFadeTo(host, 0, M.FAST, function() glowShow(host, false) end)
        else
            glowShow(host, false)
        end
        return
    end
    shape = shape or {}
    host.glowStyle = W.GLOW_STYLES[shape.style] and shape.style or "circle"
    host.glowFrame = shape.frame or host.glowFrame
    host.glowInset = shape.inset or host.glowInset
    host.glowThick = shape.thick or host.glowThick
    -- cut: how far in the bottom right corner sits; cuts = { tl, tr, br, bl } sets
    -- every corner (both ends angled, either way).
    local cuts = type(shape.cuts) == "table" and shape.cuts or nil
    host.glowCut = (cuts and cuts.br) or shape.cut or 0
    host.glowCutTL, host.glowCutTR, host.glowCutBL = cuts and cuts.tl or 0, cuts and cuts.tr or 0, cuts and cuts.bl or 0
    -- round = { tl, tr, br, bl }: each corner's curve radius, read every frame.
    host.glowRound = type(shape.round) == "table" and shape.round or nil
    host.glowSize = shape.size
    -- scale = { size, thick }: a light's size and a strip's width as shares of
    -- the frame's short side, read every frame.
    host.glowScale = type(shape.scale) == "table" and shape.scale or nil
    host.glowMinThick = shape.thick
    if shape.lo then glowSetColors(host, shape.lo, shape.hi or shape.lo) else glowPaint(host) end
    if not host.glowDriver:IsShown() or host.glowFade < 1 then
        if not host.glowDriver:IsShown() then host.glowFade = 0 end
        glowShow(host, true)
        glowFadeTo(host, 1, M and M.NORMAL or 0)
    else
        glowPlace(host)
    end
end

-- The standard text link: quiet text that turns the accent on hover while a
-- thin underline grows from the left. opts.own keeps the text's own colors
-- (a gradient name like the options window's Discord link), slightly dim at
-- rest. b.SetLabel(text) sizes it. Caller sets OnClick; the sound is built in.
W.LINK_DIM = 0.8   -- an own-colored link's alpha at rest
function W.Link(parent, size, opts)
    local own = opts and opts.own
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(20)
    b.text = W.Font(b, W.BODY, size or SIZE.small, C.faint)
    b.text:SetPoint("LEFT", b, "LEFT", 0, 0)
    if own then b.text:SetAlpha(W.LINK_DIM) end
    b.line = b:CreateTexture(nil, "ARTWORK")
    b.line:SetTexture(WHITE)
    b.line:SetHeight(1)
    b.line:SetPoint("TOPLEFT", b.text, "BOTTOMLEFT", 0, -2)
    b.line:SetWidth(0.01)
    b.line:Hide()
    local at = 0
    -- p: 0 at rest, 1 hovered. Drives the underline length and either the text
    -- color or, with own colors, its alpha.
    local function draw(p)
        at = p
        b.line:SetShown(p > 0.01)
        b.line:SetWidth(math.max(0.01, (b:GetWidth() or 0) * p))
        Style.PaintAccent(b.line, 0.8)
        if own then
            b.text:SetAlpha(W.LINK_DIM + (1 - W.LINK_DIM) * p)
        else
            local r, g, bl = Style.Accent()
            local f = C.faint
            b.text:SetTextColor(f[1] + (r - f[1]) * p, f[2] + (g - f[2]) * p, f[3] + (bl - f[3]) * p, 1)
        end
    end
    local function hover(on)
        local M = DUI.Motion
        if M then M.Tween(b.line, at, on and 1 or 0, M.FAST, draw) else draw(on and 1 or 0) end
    end
    function b.SetLabel(text)
        DUI.Motion.Swap(b.text, text)
        local w = b.text:GetStringWidth()
        b:SetWidth(type(w) == "number" and w > 0 and w or 200)
    end
    b:SetScript("OnEnter", function() hover(true) end)
    b:SetScript("OnLeave", function() hover(false) end)
    b:SetScript("PostClick", function() if DUI.Sound then DUI.Sound.Play("click") end end)
    return b
end

-- The standard close X: tan at rest, accent on hover, dimmer when pressed,
-- plays the click sound. size is the hit box (24), icon the drawn X (12).
-- The caller places it.
W.CLOSE, W.CLOSE_ICON = 24, 12
-- The hit box reaches REACH past the art on every side except the left, where
-- a header icon sits HEADER_ICON_GAP away. Players kept missing it when
-- closing loot windows.
W.CLOSE_REACH, W.CLOSE_REACH_LEFT = 6, 2
function W.CloseReach(b)
    local function reach() b:SetHitRectInsets(-W.CLOSE_REACH_LEFT, -W.CLOSE_REACH, -W.CLOSE_REACH, -W.CLOSE_REACH) end
    if b.IsProtected and b:IsProtected() and InCombatLockdown() then DUI.AfterCombat(reach, b) else reach() end
end

-- Removes a frame from the gamepad cursor's stops: the X (B already closes)
-- and scroll bars (the game treats anything with OnMouseDown as a stop and
-- parked the cursor on the bar). Goes through the game's own call because a
-- hand-written field would taint. Marked out of combat even while the
-- controller UI is off, so turning it on later finds the mark in place.
function W.PadSkip(f)
    if type(SmartNavigation_MarkFrameIgnored) ~= "function" then return end
    DUI.AfterCombat(function() SmartNavigation_MarkFrameIgnored(f) end, f)
end

-- A number or money box on a controller is stepped, not typed: A picks it up,
-- left and right change it (held repeats), A or B puts it down, and moving
-- away does too. step(dir) makes the change and applies it. The mouse and
-- keyboard keep typing as before.
function W.PadNumber(e, step, label)
    e.padStep = step
    e.padStepLabel = label
    local function stop()
        if not e.padEditing then return end
        e.padEditing = nil
        DUI.Pad.FreeSides(step)
        e.Ease()
    end
    function e.OnSmartNavSelect() e.padOn = true; e.Ease() end
    function e.OnSmartNavDeselect() e.padOn = nil; stop() end
    function e.OnSmartNavClick()
        if e.padEditing then return stop() end
        e.padEditing = true
        DUI.Pad.HoldSides(step, stop)
        e.Ease()
    end
end

-- Puts a wide stop's anchor near its left edge instead of its middle, so
-- pressing right from a list's left column goes to the next column rather
-- than up to a heading. The game's Settings lists do the same with a custom
-- cursor anchor.
function W.PadSpot(f)
    if type(SmartNavigation_SetCustomCursorAnchorPointForFrame) ~= "function" then return end
    local spot = f:CreateTexture(nil, "BACKGROUND")
    spot:SetSize(2, 2)
    spot:SetPoint("LEFT", f, "LEFT", 2, 0)
    DUI.AfterCombat(function()
        SmartNavigation_SetCustomCursorAnchorPointForFrame(f, CreateAnchor("RIGHT", spot, "CENTER", -4, 0))
    end, spot)
end

-- Gamepad support for an options row, matching the game's Settings rows: the
-- whole row is one stop and the control inside is skipped. Selected, it
-- highlights like a hover and shows its tooltip. A acts like a click, left
-- and right step a slider or dropdown (with repeat), Y resets. The game calls
-- OnSmartNavSelect/Deselect/Click through its secure wrapper. The marks are
-- set through the game's setters out of combat, and added later if the
-- controller UI is turned on after the row was built.
W.PAD_ROW = { toggle = true, slider = true, dropdown = true, color = true, button = true, gradient = true }
local padWaiting = setmetatable({}, { __mode = "k" })

local function padMarks(row)
    if type(SmartNavigation_MarkFrameFocusable) ~= "function" then
        padWaiting[row] = true
        return
    end
    padWaiting[row] = nil
    if not row.padSpot then
        row.padSpot = row:CreateTexture(nil, "BACKGROUND")
        row.padSpot:SetSize(2, 2)
        row.padSpot:SetPoint("LEFT", row, "LEFT", W.PAD, 0)
    end
    DUI.AfterCombat(function()
        SmartNavigation_MarkFrameFocusable(row)
        for _, f in ipairs({ row.control, row.reset }) do SmartNavigation_MarkFrameIgnored(f) end
        if type(SmartNavigation_SetCustomCursorAnchorPointForFrame) == "function" and CreateAnchor then
            SmartNavigation_SetCustomCursorAnchorPointForFrame(row, CreateAnchor("RIGHT", row.padSpot, "CENTER", -4, 0))
        end
    end, row)
end

if DUI.On then
    DUI.On("PadChanged", function()
        for row in pairs(padWaiting) do padMarks(row) end
    end)
end

-- One step of a slider row, clamped to its range.
function W.PadSlide(row, dir)
    local item, page = row.item, row.page
    if row.disabled then return end
    local v = Options.Get(page, item)
    if type(v) ~= "number" then v = item.min end
    local to = W.SnapValue(item, math.max(item.min, math.min(item.max, v + dir * (item.step or 1))))
    if to ~= v then Options.Set(page, item, to) end
end

-- A row on a controller is one stop and the D-pad moves freely between rows.
-- A acts on it: flips a switch, opens a dropdown's list or a color, presses a
-- button, and picks up a slider. A picked slider takes left and right (held
-- repeats) until A or B puts it down, or the D-pad leaves.
function W.PadRow(row)
    local item, c = row.item, row.control
    if not (c and W.PAD_ROW[item.type]) then return end
    row.padRow = true
    local function stopEditing()
        if not row.padEditing then return end
        row.padEditing = nil
        DUI.Pad.FreeSides(row.padStep)
    end
    if item.type == "slider" then
        row.padStep = function(dir) W.PadSlide(row, dir) end
        row.padA = function()
            if row.padEditing then return stopEditing() end
            row.padEditing = true
            DUI.Pad.HoldSides(row.padStep, stopEditing)
        end
    elseif item.type == "gradient" then
        row.padA = function() c.lo:Click() end
        row.padX = function() c.hi:Click() end
    else
        row.padA = function() c:Click() end
    end
    function row.OnSmartNavSelect()
        row.padOn = true
        if DUI.OptionsPanel and DUI.OptionsPanel.PadAim then DUI.OptionsPanel.PadAim(row) end
        row.Enter()
    end
    function row.OnSmartNavDeselect()
        row.padOn = nil
        stopEditing()
        row.Leave()
    end
    function row.OnSmartNavClick()
        if row.padA and not row.disabled and not row.leaving then row.padA() end
    end
    padMarks(row)
end

function W.Close(parent, onClick, size, icon)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size or W.CLOSE, size or W.CLOSE)
    W.CloseReach(b)
    W.PadSkip(b)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetTexture(MEDIA .. "ui-close.png")
    b.icon:SetSize(icon or W.CLOSE_ICON, icon or W.CLOSE_ICON)
    b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
    function b.Paint(over)
        if over then W.Tint(b.icon, { Style.Accent() }) else W.Tint(b.icon, Style.INK.LABEL) end
        b.icon:SetAlpha(b.down and 0.6 or 1)
    end
    b:SetScript("OnEnter", function() b.Paint(true) end)
    b:SetScript("OnLeave", function() b.down = false; b.Paint(false) end)
    b:SetScript("OnMouseDown", function() b.down = true; b.Paint(true) end)
    b:SetScript("OnMouseUp", function() b.down = false; b.Paint(b:IsMouseOver() == true) end)
    b:SetScript("OnClick", function(self) if onClick then onClick(self) end end)
    b:SetScript("PostClick", function() if DUI.Sound then DUI.Sound.Play("click") end end)
    b.Paint(false)
    return b
end

-- Puts the W.Close look on a game template's close button and keeps the
-- game's click. Hides the game's art and uses HookScript so the template's
-- scripts survive. Size and position stay the game's (it measures titles
-- against them). The X is kept in our own table, not as a field on the
-- button, which would show up as taint. Calling it again returns the same X.
local dressedClose = setmetatable({}, { __mode = "k" })
function W.DressClose(b)
    if dressedClose[b] then return dressedClose[b] end
    for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
        local art = b[get] and b[get](b)
        if art then art:SetAlpha(0) end
    end
    for _, r in ipairs({ b:GetRegions() }) do
        if r.GetObjectType and r:GetObjectType() == "Texture" then r:SetAlpha(0) end
    end
    W.CloseReach(b)
    local x = b:CreateTexture(nil, "OVERLAY")
    dressedClose[b] = x
    x:SetTexture(MEDIA .. "ui-close.png")
    x:SetSize(W.CLOSE_ICON, W.CLOSE_ICON)
    x:SetPoint("CENTER", b, "CENTER", 0, 0)
    local down, over = false, false
    local function paint(lit)
        if lit then W.Tint(x, { Style.Accent() }) else W.Tint(x, Style.INK.LABEL) end
        x:SetAlpha(down and 0.6 or 1)
    end
    -- Hover is kept from enter and leave: while the game's window shows a secret,
    -- its button's IsMouseOver answers a secret that can't be tested.
    b:HookScript("OnEnter", function() over = true; paint(true) end)
    b:HookScript("OnLeave", function() over, down = false, false; paint(false) end)
    b:HookScript("OnMouseDown", function() down = true; paint(true) end)
    b:HookScript("OnMouseUp", function() down = false; paint(over) end)
    b:HookScript("PostClick", function() if DUI.Sound then DUI.Sound.Play("click") end end)
    paint(false)
    return x
end

-- Small round map button (the world map's quick menu, where the game's
-- filter button was): dark disc, warm rim, tan icon that turns the accent on
-- hover along with the rim, shrinks a bit when pressed. icon is a Media file.
-- The caller places it.
W.MAP_BUTTON, W.MAP_BUTTON_ICON = 26, 14
function W.MapButton(parent, icon, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(W.MAP_BUTTON, W.MAP_BUTTON)
    b.disc = W.Round(b, "BACKGROUND")
    b.disc:SetAllPoints(b)
    W.Tint(b.disc, Style.BACKGROUND, 0.9)
    b.rim = W.Round(b, "BORDER", 0, true)
    b.rim:SetAllPoints(b)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetTexture(MEDIA .. icon)
    b.icon:SetSize(W.MAP_BUTTON_ICON, W.MAP_BUTTON_ICON)
    b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
    function b.Paint(over)
        if over then
            W.Tint(b.icon, { Style.Accent() })
            W.Tint(b.rim, { Style.Accent() }, 0.9)
        else
            W.Tint(b.icon, Style.INK.LABEL)
            W.Tint(b.rim, Style.BORDER, 0.9)
        end
    end
    b:SetScript("OnEnter", function() b.Paint(true) end)
    b:SetScript("OnLeave", function() b.Paint(false) end)
    b:SetScript("OnMouseDown", function() DUI.Motion.Bump(b.icon, 0.88) end)
    b:SetScript("OnClick", function(self, button) if onClick then onClick(self, button) end end)
    b:SetScript("PostClick", function() if DUI.Sound then DUI.Sound.Play("click") end end)
    b.Paint(false)
    return b
end

-- A bare icon used as a button (chat header: whispers, copy, lock, options).
-- Tan at rest, accent on hover, a small bump when pressed, click sound and
-- tooltip. icon is a Media file, tip is text or a function returning text,
-- size is the hit box (W.ICON_BUTTON, icon drawn at 14). b.SetIcon(file)
-- swaps the icon, e.g. the lock's open and closed states. b.SetOff(on) dims it
-- and ignores clicks; its tooltip still shows, to say why. b.SetLit(on) keeps
-- it in the accent while something it switches is on (the guild headset in voice).
-- desc is an optional line under the name (text or a function); a tip function
-- may also return it as a second value.
W.ICON_BUTTON, W.ICON_BUTTON_ICON = 20, 14
W.ICON_TIP_WAIT = 0.3   -- seconds the mouse rests on an icon before its name shows
function W.IconButton(parent, icon, tip, onClick, size, desc)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size or W.ICON_BUTTON, size or W.ICON_BUTTON)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(W.ICON_BUTTON_ICON, W.ICON_BUTTON_ICON)
    b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
    -- b.art, when a row sets it, may answer with another picture for this file.
    function b.SetIcon(file)
        b.file = file
        b.icon:SetTexture(b.art and b.art(file) or MEDIA .. file)
    end
    b.SetIcon(icon)
    b.over = 0
    local function paint(p)
        b.over = p
        if b.off then
            local c = Style.INK.OFF
            DUI.Palette.Paint(b.icon, "SetVertexColor", c, 1)
            return
        end
        local lo = Style.INK.LABEL
        if b.lit then p = 1 end
        -- At rest, through the palette, so a theme's label color reaches it.
        if p <= 0 then DUI.Palette.Paint(b.icon, "SetVertexColor", lo, 1) return end
        local r, g, bl = Style.Accent()
        b.icon:SetVertexColor(lo[1] + (r - lo[1]) * p, lo[2] + (g - lo[2]) * p, lo[3] + (bl - lo[3]) * p, 1)
    end
    function b.Paint(over)
        local M = DUI.Motion
        if M then M.Tween(b.icon, b.over, over and 1 or 0, M.FAST, paint) else paint(over and 1 or 0) end
    end
    -- Name shows only after a short rest (W.ICON_TIP_WAIT), so sweeping across
    -- the icons doesn't flash tooltips.
    local token = 0
    b:SetScript("OnEnter", function(self)
        b.Paint(true)
        token = token + 1
        local mine = token
        C_Timer.After(W.ICON_TIP_WAIT, function()
            if mine ~= token or not self:IsMouseOver() then return end
            local words, more
            if type(tip) == "function" then words, more = tip() else words = tip end
            if more == nil then
                -- a description function may have nothing to say: keep that nil, not the function
                if type(desc) == "function" then more = desc() else more = desc end
            end
            if words and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                DUI.Tips.Clear()
                DUI.Tips.Title(words)
                if more then DUI.Tips.Text(more) end
                DUI.Tips.Flush()
                GameTooltip:Show()
            end
        end)
    end)
    b:SetScript("OnLeave", function(self)
        b.Paint(false)
        token = token + 1
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    b:SetScript("OnMouseDown", function() if not b.off then DUI.Motion.Bump(b.icon, 0.85) end end)
    b:SetScript("OnClick", function(self, button) if onClick and not b.off then onClick(self, button) end end)
    b:SetScript("PostClick", function() if DUI.Sound and not b.off then DUI.Sound.Play("click") end end)
    function b.SetOff(on)
        on = on == true
        if b.off == on then return end
        b.off = on
        paint(b.over)
    end
    function b.SetLit(on)
        on = on == true
        if b.lit == on then return end
        local M = DUI.Motion
        b.lit = nil
        local from = b.over
        if on then
            if M then M.Tween(b.icon, from, 1, M.FAST, function(p) paint(p) end, function() b.lit = true; paint(1) end)
            else b.lit = true; paint(1) end
        else
            if M then M.Tween(b.icon, 1, b:IsMouseOver() and 1 or 0, M.FAST, paint) else paint(0) end
        end
    end
    paint(0)
    return b
end

-- A row of icon buttons that lays itself out: the chat header's icons, the
-- meter's tools, the bags' tool row, a window header's icons. The owner anchors
-- the row by its right end; the icons sit left to right in the order added,
-- the last one at the right end, and the row is as wide as what shows.
-- opts: name (a public name other addons reach the row by through the API;
-- several rows may share one), gap (pixels between icons), size (each icon's
-- hit box), motion (a leaving icon fades, the rest glide into place; without
-- it they snap), onChange(row) after a layout that changed the width or the
-- order.
-- row.Add(key, spec, first) makes an icon: spec.icon, tip, desc, onClick as
-- W.IconButton takes them, spec.wanted() false leaves it out (the rest close
-- up, or with spec.keep its room stays empty). first puts it leftmost.
-- row.Layout(snap) places them; run it again when a wanted() answer changes.
-- row.icons[key] is the button, row.order Daylight UI's own order, row.Order()
-- the order drawn, row.Wanted(key) whether one shows, row.width the width,
-- row.first the leftmost button in the row (nil when it's empty).
--
-- Holds: W.IconHold(name, key, what, value, owner) changes an icon of every
-- row with that name for as long as it's held. what is "hide" (value true),
-- "place" (its place from the left among the row's icons), "icon" (a texture
-- path, one of Daylight UI's media files, or a function given the icon's own
-- file), "tip" or "desc" (text, or a function). One owner per icon and thing:
-- a second one gets nil and the holder's name. W.IconDrop(handle) lets go.
-- A hold may come before its row does.
W.IconRows = {}
local iconHolds = {}   -- name -> key -> what -> handle
local holdCount = 0
local HOLD_KINDS = { "hide", "place", "icon", "tip", "desc" }

local function iconHeld(name, key, what)
    local byKey = name and iconHolds[name]
    local whats = byKey and byKey[key]
    return whats and whats[what] or nil
end

function W.IconRow(parent, opts)
    opts = opts or {}
    local size, gap = opts.size or W.ICON_BUTTON, opts.gap or 0
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(1, size)
    row.name, row.icons, row.order, row.width = opts.name, {}, {}, 0
    local specs = {}

    -- A held value, with a function already run. Nil when nothing is held or
    -- the function has nothing to say.
    local function heldValue(key, what, ...)
        local h = iconHeld(row.name, key, what)
        if not h then return nil end
        local v = h.value
        if type(v) == "function" then v = v(...) end
        return v
    end

    -- The words for an icon: what's held, else the owner's (text or function).
    function row.Say(key, what, own)
        local v = heldValue(key, what)
        if type(v) == "string" and v ~= "" then return v end
        if type(own) == "function" then return own() end
        return own
    end

    function row.Add(key, spec, first)
        spec = spec or {}
        specs[key] = spec
        -- The owner's tip may answer with its second line too; a held line wins.
        local function tip()
            local words, more
            if type(spec.tip) == "function" then words, more = spec.tip() else words = spec.tip end
            local mine = heldValue(key, "tip")
            if type(mine) == "string" and mine ~= "" then words = mine end
            local line = heldValue(key, "desc")
            if type(line) == "string" and line ~= "" then more = line end
            return words, more
        end
        local function desc() return row.Say(key, "desc", spec.desc) end
        local b = W.IconButton(row, spec.icon, tip, spec.onClick, spec.size or size, desc)
        b.key = key
        function b.art(file)
            local v = heldValue(key, "icon", file)
            if type(v) ~= "string" or v == "" then return nil end
            -- A bare file name is one of Daylight UI's media files.
            if string.find(v, "[/\\]") then return v end
            return MEDIA .. v
        end
        b.SetIcon(b.file)
        row.icons[key] = b
        if first then table.insert(row.order, 1, key) else row.order[#row.order + 1] = key end
        return b
    end

    local function ownWant(key)
        local spec = specs[key]
        return not spec or spec.wanted == nil or spec.wanted() ~= false
    end
    function row.Wanted(key)
        return row.icons[key] ~= nil and ownWant(key) and iconHeld(row.name, key, "hide") == nil
    end

    -- Daylight UI's order with each held place applied, oldest hold first.
    function row.Order()
        local out, moves = {}, nil
        for i, key in ipairs(row.order) do
            out[i] = key
            local h = iconHeld(row.name, key, "place")
            if h then moves = moves or {}; moves[#moves + 1] = h end
        end
        if not moves then return out end
        table.sort(moves, function(a, b) return a.count < b.count end)
        for _, h in ipairs(moves) do
            for i = #out, 1, -1 do
                if out[i] == h.key then table.remove(out, i) end
            end
            local at = type(h.value) == "number" and math.floor(h.value) or #out + 1
            table.insert(out, math.max(1, math.min(at, #out + 1)), h.key)
        end
        return out
    end

    -- Repaints each icon's picture, after a hold on one came or went.
    function row.Dress()
        for _, b in pairs(row.icons) do b.SetIcon(b.file) end
    end

    local last
    function row.Layout(snap)
        local M = DUI.Motion
        local moving = opts.motion and not snap and M ~= nil
        local order = row.Order()
        local x, shown = 0, 0
        row.first = nil
        for i = #order, 1, -1 do
            local key = order[i]
            local b = row.icons[key]
            local want, from, first = row.Wanted(key), b.at, b.placed == nil
            -- An icon that keeps its room stays in line while only its owner hides it.
            local room = want or (specs[key].keep and iconHeld(row.name, key, "hide") == nil)
            b.placed = true
            if room then
                b:ClearAllPoints()
                b:SetPoint("RIGHT", row, "RIGHT", -x, 0)
                if moving and want and from and from ~= x then M.Glide(b, x - from, 0, M.FAST) end
                x = x + b:GetWidth() + gap
                shown = shown + 1
                row.first = b
            end
            if want then
                b.at = room and (x - b:GetWidth() - gap) or nil
                if b.gone then
                    b.gone = nil
                    b:Show()
                    if moving then M.Tween(b, b:GetAlpha(), 1, M.FAST, function(a) b:SetAlpha(a) end) else b:SetAlpha(1) end
                end
            else
                b.at = nil
                if not b.gone then
                    b.gone = true
                    if moving and not first then
                        M.Tween(b, b:GetAlpha(), 0, M.FAST, function(a) b:SetAlpha(a) end,
                            function() if b.gone then b:Hide() end end)
                    else
                        b:Hide()
                    end
                end
            end
        end
        local width = shown > 0 and x - gap or 0
        row.width = width
        row:SetWidth(math.max(width, 0.01))
        local now = table.concat(order, " ") .. ":" .. tostring(width)
        if now ~= last then
            last = now
            if opts.onChange then opts.onChange(row) end
        end
    end

    if row.name then
        local list = W.IconRows[row.name]
        if not list then list = {}; W.IconRows[row.name] = list end
        list[#list + 1] = row
    end
    return row
end

local function iconRefresh(name)
    local list = W.IconRows[name]
    if not list then return end
    for _, row in ipairs(list) do
        row.Dress()
        if next(row.icons) then row.Layout() end
    end
end

function W.IconHold(name, key, what, value, owner)
    if type(name) ~= "string" or type(key) ~= "string" then return nil end
    local byKey = iconHolds[name]
    if not byKey then byKey = {}; iconHolds[name] = byKey end
    local whats = byKey[key]
    if not whats then whats = {}; byKey[key] = whats end
    local h = whats[what]
    if h then
        if h.owner ~= owner then return nil, h.owner end
        h.value = value
    else
        holdCount = holdCount + 1
        h = { row = name, key = key, what = what, value = value, owner = owner, count = holdCount }
        whats[what] = h
    end
    iconRefresh(name)
    return h
end

function W.IconDrop(h)
    if type(h) ~= "table" then return false end
    local whats = iconHolds[h.row] and iconHolds[h.row][h.key]
    if not whats or whats[h.what] ~= h then return false end
    whats[h.what] = nil
    iconRefresh(h.row)
    return true
end

-- The handle holding one thing on an icon, or nil.
function W.IconHeld(name, key, what) return iconHeld(name, key, what) end

-- Who holds anything on an icon, or nil.
function W.IconHeldBy(name, key)
    for _, what in ipairs(HOLD_KINDS) do
        local h = iconHeld(name, key, what)
        if h then return h.owner end
    end
    return nil
end

function W.IconRowsOf(name) return W.IconRows[name] or {} end

function W.IconRowNames()
    local out = {}
    for name in pairs(W.IconRows) do out[#out + 1] = name end
    table.sort(out)
    return out
end

-- An icon beside a button's word, the pair centered (the loot roll buttons'
-- die, coin and cross). b is a W.Button or W.DressButton. The icon keeps its
-- own colors, unlike W.IconButton's; under the mouse it grows a little and
-- tilts, and an off button grays it.
-- file is a Media file, or the game's atlas with opts.atlas. opts.size is the
-- icon's size (default the button's height less 8).
-- b.SetIcon(file, atlas) swaps it, b.SetWords(text) changes the word (""
-- leaves the icon alone in the middle), b.LayIcon(size) resizes it.
W.BUTTON_ICON_GAP = 6
W.BUTTON_ICON_HOVER = 1.12   -- the icon's size under the mouse
W.BUTTON_ICON_TILT = 6       -- degrees it turns under the mouse
function W.ButtonIcon(b, file, opts)
    opts = opts or {}
    local icon = b:CreateTexture(nil, "ARTWORK")
    b.icon = icon
    icon:SetVertexColor(1, 1, 1, 1)
    local size, over = 0, 0
    local function shape(p)
        over = p
        local s = size * (1 + (W.BUTTON_ICON_HOVER - 1) * p)
        icon:SetSize(s, s)
        icon:SetRotation(math.rad(W.BUTTON_ICON_TILT) * p)
    end
    local function lay()
        local words = b.text:GetText() or ""
        icon:ClearAllPoints()
        if words == "" then
            icon:SetPoint("CENTER", b, "CENTER", 0, 0)
            return
        end
        local w = b.text:GetStringWidth()
        if type(w) ~= "number" then w = 0 end
        local total = size + W.BUTTON_ICON_GAP + w
        icon:SetPoint("CENTER", b, "CENTER", math.floor(size / 2 - total / 2 + 0.5), 0)
        b.text:ClearAllPoints()
        b.text:SetPoint("CENTER", b, "CENTER", math.floor(total / 2 - w / 2 + 0.5), 0)
    end
    function b.LayIcon(px)
        size = px or math.max(8, (b:GetHeight() or 24) - 8)
        shape(over)
        lay()
    end
    function b.SetIcon(what, atlas)
        if atlas or opts.atlas then icon:SetAtlas(what) else icon:SetTexture(MEDIA .. what) end
    end
    function b.SetWords(words)
        b.text:SetText(words or "")
        lay()
    end
    local function ease(on)
        local M = DUI.Motion
        local to = (on and not b.off) and 1 or 0
        M.Tween(icon, over, to, M.FAST, shape)
    end
    b:HookScript("OnEnter", function() ease(true) end)
    b:HookScript("OnLeave", function() ease(false) end)
    b:HookScript("OnHide", function() DUI.Motion.Tween(icon, over, 0, 0, shape) end)
    local setOff = b.SetOff
    function b.SetOff(on)
        setOff(on)
        icon:SetDesaturated(on and true or false)
        icon:SetAlpha(on and 0.5 or 1)
        if on then ease(false) end
    end
    b.SetIcon(file)
    b.LayIcon(opts.size)
    return b
end

-- The standard text box for searches, names and numbers: rounded dark box,
-- outline easing to the accent (half on hover, full while focused).
-- opts: height (W.INPUT_H), size (13), justify ("LEFT"), hint (placeholder),
-- search (magnifier on the left, clear X on the right; Escape clears first,
-- then leaves), maxLetters, numeric, onChange(text, userInput).
-- e.Lock(text) makes it a read-only copy box: it shows text, focusing it
-- selects all of it, and typing puts the text back. e.Lock(nil) unlocks it.
-- Enter and Escape drop focus, and a caller may SetScript those. The box owns
-- OnTextChanged, focus and OnEnter/OnLeave: use HookScript for those, and
-- onChange for typing. The caller sizes and places it.
W.INPUT_H = 26
local inputs = setmetatable({}, { __mode = "k" })   -- box -> its look
DUI.On("StyleChanged", function()
    for e, s in pairs(inputs) do if s.glow > 0 and e:IsVisible() then s.Paint() end end
end)

-- Just the box look: background, outline and accent outline, stored on s.
-- For a game edit box (Kit.EditBox) s is a separate table so nothing is
-- written on the game's frame. pad widens the box past the frame on both
-- sides, for game boxes whose text starts at the edge. No scripts: the caller
-- calls s.Ease() on hover and focus changes and s.Rest() on hide.
function W.InputLook(e, s, pad)
    s = s or e
    pad = pad or 0
    inputs[e] = s
    local function place(t)
        t:SetPoint("TOPLEFT", e, "TOPLEFT", -pad, 0)
        t:SetPoint("BOTTOMRIGHT", e, "BOTTOMRIGHT", pad, 0)
    end
    s.bg = W.Round(e, "BACKGROUND")
    place(s.bg)
    W.Tint(s.bg, C.control)
    s.edge = W.Round(e, "BORDER", 0, true)
    place(s.edge)
    W.Tint(s.edge, C.cardEdge)
    s.lit = W.Round(e, "BORDER", 1, true)
    place(s.lit)
    -- Outline: 0 at rest, half on hover, full when focused. Done through the
    -- tint's alpha, because in game a gradient ignores SetAlpha.
    s.glow = 0
    function s.Paint()
        Style.PaintAccent(s.lit, s.glow)
    end
    function s.Ease()
        local to = ((e:HasFocus() or e.padEditing) and 1) or ((e:IsMouseOver() or e.padOn) and 0.5) or 0
        local M = DUI.Motion
        if M then
            M.Tween(s.lit, s.glow, to, M.FAST, function(v) s.glow = v; s.Paint() end)
        else
            s.glow = to
            s.Paint()
        end
    end
    function s.Rest()
        if DUI.Motion then DUI.Motion.Tween(s.lit, s.glow, 0, 0) end
        s.glow = 0
        s.Paint()
    end
    s.Paint()
    return s
end

-- Letters, not bytes: maxLetters counts letters.
local function letters(text)
    local _, n = string.gsub(text, "[^\128-\191]", "")
    return n
end

local function cutLetters(text, max)
    local out, n = {}, 0
    for ch in string.gmatch(text, "[%z\1-\127\192-\255][\128-\191]*") do
        n = n + 1
        if n > max then break end
        out[n] = ch
    end
    return table.concat(out)
end

function W.Input(parent, opts)
    opts = opts or {}
    local h, size = opts.height or W.INPUT_H, opts.size or SIZE.body
    local e = CreateFrame("EditBox", nil, parent)
    inputs[e] = true
    e:SetHeight(h)
    e:SetAutoFocus(false)
    setTrackedFont(e, W.BODY, size, nil, 0)
    W.TextColor(e, C.text)
    e:SetJustifyH(opts.justify or "LEFT")
    -- The client lets a full box delete a selection but then drops the key that
    -- replaced it, so Ctrl+A over a full amount and typing "56" left just "6".
    -- The box gets one letter to spare and the limit is kept here instead.
    e.maxLetters = opts.maxLetters
    if opts.maxLetters then e:SetMaxLetters(opts.maxLetters + 1) end
    if opts.numeric then e:SetNumeric(true) end
    local left = opts.search and 26 or 10
    local right = opts.search and 22 or 10
    if opts.justify == "CENTER" then left, right = 4, 4 end
    e:SetTextInsets(left, right, 0, 0)
    W.InputLook(e)
    if opts.search then
        e.isSearch = true   -- the controller's left menu button finds it (Pad.FindParts)
        e.icon = W.Icon(e, "ui-search.png", 13, C.faint)
        e.icon:SetPoint("LEFT", e, "LEFT", 8, 0)
        local s = math.min(18, h - 6)
        e.clear = W.Close(e, function()
            e:SetText("")
            e:ClearFocus()
        end, s, 10)
        e.clear:SetPoint("RIGHT", e, "RIGHT", -4, 0)
        e.clear:Hide()
    end
    e.hint = W.Font(e, W.BODY, size, C.faint, opts.justify)
    if opts.justify == "CENTER" then e.hint:SetPoint("CENTER", e, "CENTER", 0, 0)
    else
        e.hint:SetPoint("LEFT", e, "LEFT", left, 0)
        e.hint:SetPoint("RIGHT", e, "RIGHT", -right, 0)   -- a narrow box cuts it short
    end
    e.hint:SetText(opts.hint or "")
    e:SetScript("OnEnter", e.Ease)
    e:SetScript("OnLeave", e.Ease)
    e:SetScript("OnEditFocusGained", function(self)
        e.Ease()
        if self.locked then self:HighlightText() end
    end)
    e:SetScript("OnEditFocusLost", e.Ease)
    e:SetScript("OnHide", e.Rest)
    -- Off for now (the guild's search under chat lockdown): no typing, the text
    -- and hint dimmed, the words kept for when it's back on.
    function e.SetOff(off)
        e.off = off and true or nil
        if e.off then e:ClearFocus() end
        e:EnableMouse(not e.off)
        e:SetAlpha(e.off and 0.5 or 1)
    end
    function e.Lock(text)
        e.locked = text
        if text then
            e:SetText(text)
            e:SetCursorPosition(0)
        end
    end
    e:SetScript("OnTextChanged", function(self, user)
        if self.trimming then return end
        local text = self:GetText() or ""
        if user and self.locked and text ~= self.locked then
            self:SetText(self.locked)
            self:HighlightText()
            return
        end
        local max = self.maxLetters
        if user and max and self:GetNumLetters() > max then
            -- A key on a full box is refused, as the client would; a paste
            -- that runs long is cut to fit.
            local kept, typed, at = self.kept or "", text, self:GetCursorPosition() or 0
            local refuse = letters(kept) >= max
            text = refuse and kept or cutLetters(text, max)
            self.trimming = true
            self:SetText(text)
            self.trimming = nil
            if refuse then self:SetCursorPosition(math.max(0, at - (#typed - #kept))) end
        end
        self.kept = text
        self.hint:SetShown(text == "")
        if self.clear then self.clear:SetShown(text ~= "") end
        if opts.onChange then opts.onChange(text, user) end
    end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEscapePressed", function(self)
        if opts.search and (self:GetText() or "") ~= "" then self:SetText("") else self:ClearFocus() end
    end)
    if opts.itemNames then W.TakeItemNames(e) end
    return e
end

-- A box that takes an item's name when one is Shift-clicked while it has the
-- focus, the way the game's profession search does (ChatFrameUtil.InsertLink checks
-- its own box first). The game only knows its own box, so Daylight UI follows
-- HandleModifiedItemClick, which every item click (bags, chat, our lists) goes
-- through, with a post-hook: the game's click runs first and untouched.
local nameBoxes
function W.TakeItemNames(box)
    if not nameBoxes then
        nameBoxes = {}
        if type(HandleModifiedItemClick) == "function" then
            hooksecurefunc("HandleModifiedItemClick", function(link)
                if type(link) ~= "string" or DUI.IsSecret(link) or not string.find(link, "item:", 1, true) then return end
                if not (type(IsModifiedClick) == "function" and IsModifiedClick("CHATLINK")) then return end
                for b in pairs(nameBoxes) do
                    if b:IsVisible() and b:HasFocus() then
                        local name = C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(link)
                        if type(name) == "string" and not DUI.IsSecret(name) then b:SetText(name) end
                        return
                    end
                end
            end)
        end
    end
    nameBoxes[box] = true
end

-- An amount of money to type: gold, silver and copper boxes in a row, each with
-- its coin, as the game's own money boxes. c.Copper() reads the total, c.Set(copper)
-- fills them, c.Focus() starts in the gold box; Tab steps through them.
-- opts.onEnter and opts.onEscape answer the boxes' Enter and Escape.
W.COINS = { gold = 64, small = 40, gap = 26, glyph = 20 }

function W.Coins(parent, opts)
    opts = opts or {}
    local c = CreateFrame("Frame", nil, parent)
    local boxes, x = {}, 0
    local worth = { gold = 10000, silver = 100, copper = 1 }
    for i, key in ipairs({ "gold", "silver", "copper" }) do
        local w = key == "gold" and W.COINS.gold or W.COINS.small
        local e = W.Input(c, { numeric = true, maxLetters = key == "gold" and 6 or 2, justify = "RIGHT" })
        e:SetSize(w, W.INPUT_H)
        e:SetPoint("TOPLEFT", c, "TOPLEFT", x, 0)
        local coin = Style.Text(c, SIZE.small, "LEFT")
        coin:SetPoint("LEFT", e, "RIGHT", 4, 0)
        coin:SetText((DUI.MoneyString(worth[key]):gsub("^1", "")))
        x = x + w + W.COINS.gap
        c[key], boxes[i] = e, e
    end
    W.TabOrder(boxes)
    for _, e in ipairs(boxes) do
        if opts.onEnter then e:SetScript("OnEnterPressed", function() opts.onEnter() end) end
        if opts.onEscape then e:SetScript("OnEscapePressed", function() opts.onEscape() end) end
    end
    c:SetSize(x - W.COINS.gap + W.COINS.glyph, W.INPUT_H)
    local function n(e) return tonumber(e:GetText()) or 0 end
    function c.Copper() return n(c.gold) * 10000 + n(c.silver) * 100 + n(c.copper) end
    function c.Set(copper)
        copper = math.max(0, math.floor(tonumber(copper) or 0))
        local g, s, k = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
        c.gold:SetText(g > 0 and tostring(g) or "")
        c.silver:SetText(s > 0 and tostring(s) or "")
        c.copper:SetText(k > 0 and tostring(k) or "")
    end
    function c.Focus()
        c.gold:SetFocus()
        c.gold:HighlightText()
    end
    function c.Unfocus()
        for _, e in ipairs(boxes) do e:ClearFocus() end
    end
    return c
end

-- Multi-line text box: scrollable text to select and copy or paste into,
-- in W.Input's box with our scroll bar. The caller places the area (a
-- ScrollFrame); the edit box is area.edit.
-- opts: width (text width), step (px per wheel notch), onEscape(edit),
-- follow (stick to the newest line as text grows), hint (area.hint),
-- maxLetters. area.Lock(text, select) makes it read-only, restoring text
-- after any edit (selected if select). area.Lock(nil) unlocks it.
W.TEXTAREA_EDGE_MIN, W.TEXTAREA_EDGE_MAX = 60, 900   -- px a second, scrolling past an edge

-- Scrolls a W.TextArea just enough to bring the span from top to bottom
-- (px down from the text's top) into view.
function W.TextAreaShow(area, top, bottom)
    local at, view = area:GetVerticalScroll() or 0, area:GetHeight() or 0
    if view <= 0 then return end
    local to = at
    if top < at then to = top elseif bottom > at + view then to = bottom - view end
    to = math.max(0, math.min(area:GetVerticalScrollRange() or 0, to))
    if to ~= at then area:SetVerticalScroll(to); area.bar.Update() end
end

-- Sets an edit box's text and makes sure it shows. The game sometimes leaves
-- the box empty for chat or error text it won't take, likely a code it can't
-- read. Then each line it refuses shows with its codes as plain characters.
-- Returns the text the box now holds.
local function escaped(s) return (string.gsub(s, "|", "||")) end

function W.SetEditText(edit, text)
    text = text or ""
    edit:SetText(text)
    if text == "" or edit:GetNumLetters() > 0 then return text end
    local out = {}
    for line in string.gmatch(text .. "\n", "(.-)\n") do
        edit:SetText(line)
        if line ~= "" and edit:GetNumLetters() == 0 then line = escaped(line) end
        out[#out + 1] = line
    end
    local fixed = table.concat(out, "\n")
    edit:SetText(fixed)
    if edit:GetNumLetters() > 0 then return fixed end
    fixed = escaped(text)
    edit:SetText(fixed)
    return fixed
end

function W.TextArea(parent, opts)
    opts = opts or {}
    local area = CreateFrame("ScrollFrame", nil, parent)
    area:SetClipsChildren(true)
    area.bg = W.Round(area, "BACKGROUND")
    area.bg:SetPoint("TOPLEFT", area, "TOPLEFT", -6, 6)
    area.bg:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", 6, -6)
    W.Tint(area.bg, C.control)
    local edit = CreateFrame("EditBox", nil, area)
    -- opts.outline: the look of a W.Input (rounded, outline half on hover and full when
    -- focused, text 10 px in), for a text area that sits among inputs. The area clips what
    -- is drawn on it, and the look reaches 6 px past it, so it lives on a frame behind the
    -- area (area.box) that follows it. The box reports the edit box's focus.
    if opts.outline then
        local box = CreateFrame("Frame", nil, parent)
        area.box = box
        box:SetPoint("TOPLEFT", area, "TOPLEFT", -6, 6)
        box:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", 6, -6)
        box:SetFrameLevel(math.max(0, (area:GetFrameLevel() or 1) - 1))
        function box.HasFocus() return edit:HasFocus() end
        area.bg:Hide()
        W.InputLook(box, area)
        area:SetScript("OnEnter", area.Ease)
        area:SetScript("OnLeave", area.Ease)
        area:HookScript("OnShow", function() box:Show() end)
        area:HookScript("OnHide", function() box:Hide(); area.Rest() end)
        edit:SetScript("OnEditFocusGained", area.Ease)
        edit:SetScript("OnEditFocusLost", area.Ease)
        edit:SetTextInsets(4, 4, 0, 0)
    end
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    setTrackedFont(edit, W.BODY, SIZE.body, nil, 0)
    W.TextColor(edit, C.text)
    edit:SetWidth(opts.width or 400)
    if opts.maxLetters then edit:SetMaxLetters(opts.maxLetters) end
    -- Placeholder like W.Input's, hidden once there's text.
    local function changed(self)
        if area.hint then area.hint:SetShown((self:GetText() or "") == "") end
    end
    if opts.hint then
        area.hint = W.Font(area, W.BODY, SIZE.body, C.faint, "LEFT")
        area.hint:SetPoint("TOPLEFT", area, "TOPLEFT", opts.outline and 4 or 0, 0)
        area.hint:SetText(opts.hint)
        edit:SetScript("OnTextChanged", changed)
    end
    edit:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        if opts.onEscape then opts.onEscape(self) end
    end)
    area:SetScrollChild(edit)
    area:EnableMouse(true)
    area:SetScript("OnMouseDown", function() edit:SetFocus() end)
    area.bar = W.Scroll(area, { step = opts.step, read = function()
        return area:GetVerticalScroll() or 0, area:GetVerticalScrollRange() or 0, area:GetHeight() or 0
    end })
    -- The game measures new text a frame after SetText, so the scroll range only
    -- grows then. Follow it down to the newest line when asked.
    area:SetScript("OnScrollRangeChanged", function(self, _, yRange)
        if opts.follow then self:SetVerticalScroll(yRange or 0) end
        self.bar.Update()
    end)
    -- Keep the cursor in view. y is its line's top below the text's top (0 or
    -- less), h its height.
    edit:SetScript("OnCursorChanged", function(_, _, y, _, h)
        if type(y) ~= "number" or type(h) ~= "number" then return end
        W.TextAreaShow(area, -y, -y + h)
    end)
    -- Dragging a selection past the top or bottom edge keeps scrolling, faster
    -- the farther out the mouse is. Runs only while the button is held.
    local function edge(self, elapsed)
        if not IsMouseButtonDown("LeftButton") then self:SetScript("OnUpdate", nil); return end
        local s = self:GetEffectiveScale()
        local _, cy = GetCursorPosition()
        cy = cy / s
        local top, bottom = self:GetTop(), self:GetBottom()
        if not (top and bottom) then return end
        local d = cy > top and -(cy - top) or (cy < bottom and bottom - cy or 0)
        if d == 0 then return end
        local speed = math.min(W.TEXTAREA_EDGE_MAX, math.max(W.TEXTAREA_EDGE_MIN, math.abs(d) * 10))
        local v = (self:GetVerticalScroll() or 0) + (d < 0 and -1 or 1) * speed * elapsed
        self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange() or 0, v)))
        self.bar.Update()
    end
    edit:HookScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then area:SetScript("OnUpdate", edge) end
    end)
    edit:HookScript("OnMouseUp", function() area:SetScript("OnUpdate", nil) end)
    function area.Lock(text, select)
        if text == nil then edit:SetScript("OnTextChanged", opts.hint and changed or nil); return end
        edit:SetScript("OnTextChanged", function(self, user)
            changed(self)
            if user then
                self:SetText(text)
                if select then self:HighlightText() end
            end
        end)
    end
    area.edit = edit
    return area
end

-- The standard text tab (spellbook pages, character, shop, bank, talent
-- sets): tan at rest, light on hover, accent when picked, with an underline
-- that grows from the middle. Clicking another tab plays the click sound.
-- opts: size (13), justify ("CENTER"), inset (room left of the line),
-- paintLine(tex) to color the line (default: the accent). The caller sizes,
-- places and sets OnClick. b.Pick(on) paints it, b.SetOff(on) dims it and
-- blocks clicks.
W.TAB_H = 24

-- Just the tab look: text colors and underline, stored on s. For a game tab
-- (Kit.Tab) s is a separate table so nothing is written on the game's frame.
-- text is the tab's font string. opts as W.Tab plus under, which puts the
-- line right under the text instead of at the tab's bottom. Only a resize
-- hook (none with quiet: the caller then calls s.Fit after a resize); the
-- caller drives s.Paint(over) and s.Pick(on, animate). s.off dims it.
-- s.ink: the color of the thing the tab stands for (a spec). Its text and line
-- take it, a little quieter while the tab is neither picked nor under the mouse.
W.TAB_INK_REST = 0.82
function W.TabLook(b, s, text, opts)
    s = s or b
    opts = opts or {}
    s.text = text
    local inset = opts.inset or 0
    -- Where the line rests (it draws nothing). The line itself sits on it, and
    -- leaves it only while it travels from another tab or grows in.
    s.lineRest = b:CreateTexture(nil, "ARTWORK")
    s.lineRest:SetHeight(2)
    s.lineRest:SetAlpha(0)
    if opts.under then s.lineRest:SetPoint("TOP", text, "BOTTOM", 0, -opts.under)
    else s.lineRest:SetPoint("BOTTOM", b, "BOTTOM", inset / 2, 0) end
    s.line = b:CreateTexture(nil, "ARTWORK")
    s.line:SetTexture(WHITE)
    s.line:SetAllPoints(s.lineRest)
    s.line:Hide()
    s.litKey, s.growKey = {}, {}
    local function full() return math.max(0.01, (b:GetWidth() or 0) - inset) end
    -- s.lit: 0 tan (or white under the mouse), 1 the accent; it eases between on a pick.
    function s.Paint(over)
        s.over = over
        local lit = s.lit or 0
        if s.off then Style.InkText(s.text, "OFF")
        elseif s.ink then
            local k = over and 1 or W.TAB_INK_REST + (1 - W.TAB_INK_REST) * lit
            s.text:SetTextColor(s.ink[1] * k, s.ink[2] * k, s.ink[3] * k, 1)
        elseif lit >= 1 then Style.InkText(s.text, "pop")
        elseif lit <= 0 then Style.InkText(s.text, over and "VALUE" or "LABEL")
        else
            local c = Style.INK[over and "VALUE" or "LABEL"]
            local r, g, bl = Style.Accent()
            s.text:SetTextColor(c[1] + (r - c[1]) * lit, c[2] + (g - c[2]) * lit, c[3] + (bl - c[3]) * lit, 1)
        end
        if s.picked then
            if s.ink then W.Tint(s.line, s.ink, 1)
            else (opts.paintLine or function(t) Style.PaintAccent(t, 1) end)(s.line) end
        end
    end
    local function rest()
        s.line:ClearAllPoints()
        s.line:SetAllPoints(s.lineRest)
    end
    -- From the middle out, p 0 to 1.
    local function grow(p)
        local cut = full() * (1 - p) / 2
        s.line:ClearAllPoints()
        s.line:SetPoint("TOPLEFT", s.lineRest, "TOPLEFT", cut, 0)
        s.line:SetPoint("BOTTOMRIGHT", s.lineRest, "BOTTOMRIGHT", -cut, 0)
    end
    -- animate: a player's click. The line stretches over from the tab picked
    -- before it (Parts.PickWash, the same move as a picked row), or grows in from
    -- the middle when there was none; the label eases into the accent. Refills
    -- (animate false) land at once.
    function s.Pick(on, animate)
        local was = s.picked
        s.picked = on and true or nil
        local M = DUI.Motion
        local moving = animate and M and M.On() and b:IsVisible()
        local to = on and 1 or 0
        if moving and (s.lit or 0) ~= to then
            M.Tween(s.litKey, s.lit or 0, to, M.FAST, function(v) s.lit = v; s.Paint(s.over) end)
        else
            if M then M.Tween(s.litKey, to, to, 0) end
            s.lit = to
        end
        if s.growing then
            M.Tween(s.growKey, 1, 1, 0)
            s.growing = nil
            rest()
        end
        if on then s.lineRest:SetWidth(full()) end
        s.Paint(b:IsMouseOver() == true)
        local Parts = DUI.Win and DUI.Win.Parts
        if not Parts then s.line:SetShown(on == true); return end
        Parts.PickWash(b, s.line, on == true, s, nil, s.lineRest)
        if not on or was then return end
        if not moving then
            M.StretchLand(s.line)
        elseif not M.Stretching(s.line) then
            s.growing = true
            M.Tween(s.growKey, 0, 1, M.FAST, grow, function() s.growing = nil; rest() end)
        end
    end
    function s.Fit() s.lineRest:SetWidth(full()) end
    if not opts.quiet then b:HookScript("OnSizeChanged", s.Fit) end
    return s
end

-- b.Glow()'s light: how far it reaches past the tab, how tall, how bright, and
-- how long it rests lit between rising and fading (Motion.SLOW each way).
W.TAB_GLOW_OUT, W.TAB_GLOW_H, W.TAB_GLOW_ALPHA, W.TAB_GLOW_REST = 6, 22, 0.55, 1.2

function W.Tab(parent, text, opts)
    opts = opts or {}
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(W.TAB_H)
    b.text = Style.Text(b, opts.size or SIZE.body, opts.justify or "CENTER")
    if (opts.justify or "CENTER") == "CENTER" then b.text:SetPoint("CENTER", b, "CENTER", 0, 1)
    else b.text:SetPoint(opts.justify, b, opts.justify, opts.inset or 0, 1) end
    b.text:SetText(text or "")
    W.TabLook(b, b, b.text, opts)
    function b.SetOff(on)
        b.off = on and true or nil
        b:SetEnabled(not on)
        b.Paint(false)
    end
    -- Something new arrived on the tab's page (a whisper): a soft light under the
    -- label rises, rests and fades, about 2 s, each time this is called, picked
    -- or not. Nothing runs while it rests dark.
    function b.Glow()
        local g = b.glow
        if not g then
            g = b:CreateTexture(nil, "BACKGROUND")
            g:SetTexture(MEDIA .. "glow.png")
            g:SetBlendMode("ADD")
            g:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", -W.TAB_GLOW_OUT, -W.TAB_GLOW_OUT)
            g:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", W.TAB_GLOW_OUT, -W.TAB_GLOW_OUT)
            g:SetHeight(W.TAB_GLOW_H)
            g:SetAlpha(0)
            b.glow = g
        end
        local M = DUI.Motion
        local function set(a) g:SetAlpha(a * W.TAB_GLOW_ALPHA) end
        Style.PaintAccent(g, 1)
        g:Show()
        -- A newer call takes over: the older one's rest ends without fading.
        b.glowGen = (b.glowGen or 0) + 1
        local gen = b.glowGen
        local from = (g:GetAlpha() or 0) / W.TAB_GLOW_ALPHA
        M.Tween(g, from, 1, M.SLOW, set, function()
            C_Timer.After(W.TAB_GLOW_REST, function()
                if b.glowGen ~= gen then return end
                M.Tween(g, 1, 0, M.SLOW, set, function() if b.glowGen == gen then g:Hide() end end)
            end)
        end)
    end
    -- Width fits the text plus padding. The line follows resizes.
    function b.FitWidth(pad, min)
        local w = b.text:GetStringWidth()
        if type(w) ~= "number" then w = 40 end
        b:SetWidth(math.max(min or 24, math.ceil(w) + (pad or 4) + (opts.inset or 0)))
    end
    b:SetScript("OnEnter", function() b.Paint(true) end)
    b:SetScript("OnLeave", function() b.Paint(false) end)
    b:SetScript("PreClick", function() b.fresh = not b.picked end)
    b:SetScript("PostClick", function() if b.fresh and DUI.Sound then DUI.Sound.Play("click") end end)
    b.Paint(false)
    return b
end

-- Column headers over a list (Parts.Table): small tan labels, white on hover,
-- the sorted column in the accent with a chevron (up ascending, down
-- descending), with a faint rule underneath. Color changes ease FAST.
-- cols: { { id, text, width (px) or fill = true (or a weight, 1.5), justify = "LEFT"|"RIGHT",
-- sort = true, highFirst = true } }. Clicking a sortable column calls
-- onSort(id, descending): a new column starts ascending (descending with
-- highFirst: levels, where the best comes first), the same one flips. head:SetSort(id,
-- descending) paints without calling back. head:Layout(width) places the
-- labels and returns { [id] = { x, w } }. Fill columns split the leftover
-- width and the last one takes the rounding. head.cells[id] is the button
-- (.text, .arrow).
W.COLUMN_H, W.COLUMN_GAP, W.SORT_ARROW = 22, 8, 10
local heads = setmetatable({}, { __mode = "k" })

function W.ColumnHead(parent, cols, onSort)
    local head = CreateFrame("Frame", nil, parent)
    head:SetHeight(W.COLUMN_H)
    head.cols, head.cells = cols or {}, {}
    head.rule = head:CreateTexture(nil, "ARTWORK")
    head.rule:SetTexture(WHITE)
    head.rule:SetVertexColor(1, 1, 1, 0.06)
    head.rule:SetHeight(1)
    head.rule:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", 0, 0)
    head.rule:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", 0, 0)

    -- cell.over: 0 at rest, 1 hovered (LABEL to VALUE). cell.sorted: 0 to 1
    -- toward the accent, fading the chevron in with it.
    local function paint(cell)
        local p, s = cell.over or 0, cell.sorted or 0
        local a, z = Style.INK.LABEL, Style.INK.VALUE
        local r, g, b = a[1] + (z[1] - a[1]) * p, a[2] + (z[2] - a[2]) * p, a[3] + (z[3] - a[3]) * p
        local ar, ag, ab = Style.Accent()
        r, g, b = r + (ar - r) * s, g + (ag - g) * s, b + (ab - b) * s
        cell.text:SetTextColor(r, g, b, 1)
        cell.arrow:SetVertexColor(r, g, b, 1)
        cell.arrow:SetAlpha(s)
        cell.arrow:SetShown(s > 0.01)
        cell.arrow:SetRotation(cell.rot or (cell.desc and 0 or math.pi))   -- the art points down
    end
    local function ease(cell, field, to)
        local M = DUI.Motion
        local key = field == "over" and cell or cell.arrow
        local function step(v) cell[field] = v; paint(cell) end
        if M then M.Tween(key, cell[field] or 0, to, M.FAST, step) else step(to) end
    end
    function head.Paint()
        for _, cell in pairs(head.cells) do paint(cell) end
    end

    -- Chevron goes after the text in a LEFT column, before it in a RIGHT one.
    local function placeArrow(cell)
        local w = cell.text:GetStringWidth()
        if type(w) ~= "number" then w = 0 end
        w = math.min(w, cell.room or w)
        cell.arrow:ClearAllPoints()
        if cell.col.justify == "RIGHT" then cell.arrow:SetPoint("RIGHT", cell, "RIGHT", -(w + 4), 0)
        else cell.arrow:SetPoint("LEFT", cell, "LEFT", w + 4, 0) end
    end

    for _, col in ipairs(head.cols) do
        local cell = CreateFrame("Button", nil, head)
        cell.col = col
        cell:SetHeight(W.COLUMN_H)
        local j = col.justify or "LEFT"
        cell.text = Style.Text(cell, SIZE.small, j)
        cell.text:SetPoint(j, cell, j, 0, 0)
        cell.text:SetWordWrap(false)
        cell.text:SetText(col.text or "")
        cell.arrow = W.Icon(cell, "ui-chevron.png", W.SORT_ARROW, Style.INK.LABEL)
        cell.arrow:Hide()
        placeArrow(cell)
        cell:EnableMouse(col.sort == true)
        cell:SetScript("OnEnter", function(self) if col.sort then ease(self, "over", 1) end end)
        cell:SetScript("OnLeave", function(self) if col.sort then ease(self, "over", 0) end end)
        cell:SetScript("OnClick", function()
            if not col.sort then return end
            local desc
            if head.sortId == col.id then desc = not head.descending else desc = col.highFirst == true end
            head:SetSort(col.id, desc)
            if DUI.Sound then DUI.Sound.Play("click") end
            if onSort then onSort(col.id, desc) end
        end)
        head.cells[col.id] = cell
        paint(cell)
    end

    function head:SetSort(id, descending)
        self.sortId, self.descending = id, descending == true
        for cid, cell in pairs(self.cells) do
            local on = cid == id
            if on then
                local to = self.descending and 0 or math.pi
                local M = DUI.Motion
                -- Flipping the visible chevron rotates it. A new column just points.
                if cell.desc ~= self.descending and (cell.sorted or 0) > 0.01 and M and M.On() then
                    cell.rotKey = cell.rotKey or {}
                    M.Tween(cell.rotKey, cell.rot or (cell.desc and 0 or math.pi), to, M.FAST, function(v)
                        cell.rot = v
                        paint(cell)
                    end)
                else
                    if cell.rotKey and M then M.Tween(cell.rotKey, to, to, 0) end
                    cell.rot = to
                end
                cell.desc = self.descending
            end
            if (cell.sorted or 0) ~= (on and 1 or 0) then ease(cell, "sorted", on and 1 or 0)
            else paint(cell) end
        end
    end

    -- The least a column takes: its heading's words whole, with room for the
    -- chevron when it sorts, or what the caller asked for (col.min), if more.
    -- A column of width 0 (an icon's) stays 0.
    function head:Need(id)
        local cell = self.cells[id]
        if not cell then return 0 end
        local col = cell.col
        if (col.width or 0) <= 0 and not col.min then return 0 end
        local tw = cell.text:GetStringWidth()
        if type(tw) ~= "number" then tw = 0 end
        local need = math.ceil(tw) + (col.sort and W.SORT_ARROW + 4 or 0)
        return math.max(col.width or 0, col.min or 0, need)
    end

    function head:Layout(width)
        width = type(width) == "number" and width or (self:GetWidth() or 0)
        -- fill = true takes one share of the leftover width; a number takes that
        -- many (1.5 = half again as wide as a plain fill column).
        local fixed, fills, lastFill, widths = 0, 0, nil, {}
        local function weight(col) return type(col.fill) == "number" and col.fill or 1 end
        for i, col in ipairs(self.cols) do
            if col.fill then fills = fills + weight(col); lastFill = i
            else
                widths[i] = self:Need(col.id)
                fixed = fixed + widths[i]
            end
        end
        local gaps = W.COLUMN_GAP * math.max(0, #self.cols - 1)
        local room = math.max(0, width - fixed - gaps)
        local given = 0
        local at, x = {}, 0
        for i, col in ipairs(self.cols) do
            local w = widths[i] or 0
            if col.fill then
                if i == lastFill then w = room - given
                else w = fills > 0 and math.floor(room * weight(col) / fills) or 0; given = given + w end
            end
            at[col.id] = { x = x, w = w }
            local cell = self.cells[col.id]
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", self, "TOPLEFT", x, 0)
            cell:SetWidth(math.max(1, w))
            cell.room = math.max(1, w - W.SORT_ARROW - 4)
            cell.text:SetWidth(cell.room)
            placeArrow(cell)
            x = x + w + W.COLUMN_GAP
        end
        self.at = at
        return at
    end

    heads[head] = true
    return head
end
if DUI.On then DUI.On("StyleChanged", function() for h in pairs(heads) do h.Paint() end end) end

-- Scroll bars and progress bars

-- Progress bar for our windows: round ends, faint track, any height (thin
-- ones use W.BAR_H). Still a StatusBar, so SetMinMaxValues, SetValue and
-- Style.SetBarValue's glide all work. The StatusBar's own fill is invisible
-- and the rounded bar.fill follows it. Paint bar.fill, never the StatusBar:
-- W.BarColor, W.BarPair, or Style.PaintAccent(bar.fill).
W.BAR_H = 4
W.BAR_TRACK = { 1, 1, 1, 0.07 }
-- Bar textures picked on General > Appearance: the fill texture is laid over
-- the rounded fill in MOD blend so the colors and gradient show through, and
-- the background texture sits in the track at W.BAR_TRACK_TEXTURED. Both are
-- clipped to the pill's round ends. With none picked it's the plain pill.
W.BAR_SLOT, W.BACK_SLOT = "windows.bar", "windows.back"
W.BAR_TRACK_TEXTURED = 0.25
local pills = setmetatable({}, { __mode = "k" })

local function capped(bar, over, layer, sub)
    local t = bar:CreateTexture(nil, layer, nil, sub)
    t:SetAllPoints(over)
    for _, side in ipairs({ "l", "r" }) do
        local m = bar:CreateMaskTexture()
        m:SetTexture(MEDIA .. "mask-cap-" .. side .. ".png", "CLAMP", "CLAMP")
        m:SetPoint(side == "l" and "LEFT" or "RIGHT", over, side == "l" and "LEFT" or "RIGHT", 0, 0)
        t:AddMaskTexture(m)
        t["cap" .. side] = m
    end
    t:Hide()
    return t
end

local function capSize(bar)
    local h = bar:GetHeight()
    if type(h) ~= "number" or h <= 0 then h = W.BAR_H end
    for _, t in ipairs({ bar.grain, bar.trackGrain }) do
        if t then t.capl:SetSize(h, h); t.capr:SetSize(h, h) end
    end
end

function W.PaintBarTexture(bar)
    local fg, bg = Style.SharedBar(W.BAR_SLOT), Style.SharedBack(W.BACK_SLOT)
    if fg and not bar.grain then
        bar.grain = capped(bar, bar:GetStatusBarTexture(), "ARTWORK", 1)
        capSize(bar)
    end
    if bg and not bar.trackGrain then
        bar.trackGrain = capped(bar, bar, "BACKGROUND", 1)
        capSize(bar)
    end
    if bar.grain then
        -- Daylight UI's own textures lay their shade copy in a normal blend,
        -- which keeps the round caps (the client ignores masks on MOD).
        local shade = Style.ShadeOf(fg)
        if fg then
            bar.grain:SetTexture(shade or fg)
            bar.grain:SetBlendMode(shade and "BLEND" or "MOD")
        end
        if shade then
            Style.DropModShading(bar.grain, bar)
            bar.grain:Show()
        else
            Style.ShowModShading(bar.grain, bar, fg ~= nil)
        end
    end
    if bar.trackGrain then
        if bg then
            bar.trackGrain:SetTexture(bg)
            local c = W.BAR_TRACK
            DUI.Palette.Paint(bar.trackGrain, "SetVertexColor", c, W.BAR_TRACK_TEXTURED)
        end
        bar.trackGrain:SetShown(bg ~= nil)
    end
    bar.track:SetShown(bg == nil)
end

function W.Bar(parent, h)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:GetStatusBarTexture():SetAlpha(0)
    bar:SetHeight(h or W.BAR_H)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar.track = W.Round(bar, "BACKGROUND")
    bar.track:SetAllPoints(bar)
    W.Tint(bar.track, W.BAR_TRACK)
    bar.fill = W.Round(bar, "ARTWORK")
    bar.fill:SetAllPoints(bar:GetStatusBarTexture())
    pills[bar] = true
    W.PaintBarTexture(bar)
    bar:HookScript("OnSizeChanged", capSize)
    return bar
end

DUI.On("RepaintCore", function()
    for bar in pairs(pills) do W.PaintBarTexture(bar) end
end)

function W.BarColor(bar, r, g, b, a)
    bar.fill:SetVertexColor(r, g, b, a or 1)
end

-- lo, hi: color objects (Gradients.Colors). Set to white first, because a
-- plain color set after a gradient clears it.
function W.BarPair(bar, lo, hi, orientation)
    bar.fill:SetVertexColor(1, 1, 1, 1)
    if bar.fill.SetGradient and lo and hi then bar.fill:SetGradient(orientation or "HORIZONTAL", lo, hi) end
end

-- Bars always get a gradient. A single color is turned into a pair
-- (Gradients.PairFrom), as the unit frames do.
function W.BarFrom(bar, r, g, b, alpha)
    local lo, hi = DUI.Gradients.PairFrom({ r, g, b })
    DUI.Gradients.PaintPair(bar.fill, lo, hi, alpha)
end

-- The accent's own pair, or one made from a single-color accent.
function W.BarAccent(bar, alpha)
    if Style.AccentPair() then Style.PaintAccent(bar.fill, alpha) return end
    local r, g, b = Style.Accent()
    W.BarFrom(bar, r, g, b, alpha)
end

-- One thin bar cut into parts by count (the guild's class makeup): each part in
-- its own gradient pair, 1 px apart, the whole bar's ends rounded. Widths ease
-- FAST when the counts change. Hovering a part lights it (the others dim) and
-- calls opts.tip(owner, part) to fill the tooltip.
--   local s = W.SegmentBar(parent, h, { tip = function(owner, part) ... end })
--   s.Set({ { key = "WARRIOR", n = 4, lo = { r, g, b }, hi = { r, g, b } }, ... })   -- drawn in this order
W.SEGMENT_GAP = 1
W.SEGMENT_DIM = 0.45

function W.SegmentBar(parent, h, opts)
    opts = opts or {}
    local s = CreateFrame("Frame", nil, parent)
    s:SetHeight(h or W.BAR_H)
    s.parts, s.list = {}, {}
    s.lit = nil

    local function lay()
        local w = s:GetWidth()
        if type(w) ~= "number" or w <= 0 then return end
        local shown = 0
        for _, p in ipairs(s.parts) do if p.share > 0.0001 then shown = shown + 1 end end
        local room = w - W.SEGMENT_GAP * math.max(0, shown - 1)
        local x = 0
        for _, p in ipairs(s.parts) do
            local pw = room * p.share
            p:ClearAllPoints()
            if pw < 0.5 then
                p:Hide()
            else
                p:SetPoint("TOPLEFT", s, "TOPLEFT", x, 0)
                p:SetSize(pw, s:GetHeight())
                p:Show()
                x = x + pw + W.SEGMENT_GAP
            end
        end
    end

    local function light(p)
        s.lit = p
        for _, q in ipairs(s.parts) do
            q.tex:SetAlpha((p == nil or q == p) and 1 or W.SEGMENT_DIM)
        end
    end

    local function part(i)
        local p = s.parts[i]
        if p then return p end
        p = CreateFrame("Frame", nil, s)
        p:EnableMouse(true)
        p.tex = p:CreateTexture(nil, "ARTWORK")
        p.tex:SetTexture("Interface\\Buttons\\WHITE8X8")
        p.tex:SetAllPoints(p)
        -- Both caps sit at the whole bar's ends; a part away from an end is
        -- under the caps' clamped white edge, so it stays square.
        for _, side in ipairs({ "l", "r" }) do
            local m = s:CreateMaskTexture()
            m:SetTexture(MEDIA .. "mask-cap-" .. side .. ".png", "CLAMP", "CLAMP")
            m:SetPoint(side == "l" and "LEFT" or "RIGHT", s, side == "l" and "LEFT" or "RIGHT", 0, 0)
            local ch = s:GetHeight()
            m:SetSize(ch, ch)
            p.tex:AddMaskTexture(m)
        end
        p.share, p.from, p.to = 0, 0, 0
        p:SetScript("OnEnter", function(self)
            light(self)
            if opts.tip and self.data and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                opts.tip(self, self.data)
            end
        end)
        p:SetScript("OnLeave", function(self)
            light(nil)
            if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end)
        s.parts[i] = p
        return p
    end

    -- list: the parts in drawing order; n = its count, lo/hi = its pair.
    function s.Set(list)
        s.list = list or {}
        local total = 0
        for _, d in ipairs(s.list) do total = total + (d.n or 0) end
        local n = math.max(#s.list, #s.parts)
        for i = 1, n do
            local p = part(i)
            local d = s.list[i]
            p.data = d
            p.from = p.share
            p.to = (d and total > 0) and (d.n or 0) / total or 0
            if d then DUI.Gradients.PaintPair(p.tex, d.lo, d.hi) end
        end
        light(nil)
        local M = DUI.Motion
        local function step(t)
            for _, p in ipairs(s.parts) do p.share = p.from + (p.to - p.from) * t end
            lay()
        end
        if M then M.Tween(s, 0, 1, M.FAST, step) else step(1) end
    end

    function s.Parts() return s.list end
    s:SetScript("OnSizeChanged", lay)
    return s
end

-- A row of day columns (the mailbox ledger). Each day is a rounded column
-- from a faint middle line, up in gold for a good day, down in soft red for
-- a bad one, an empty day a faint stub. Heights glide as the numbers change.
-- Hovering a column shows a tooltip filled by opts.tip(day).
--   local d = W.DayBars(parent, h, { tip = function(day) ... end })
-- opts.accent paints good days in the accent instead of gold, for days that aren't money.
--   d.Set({ { day = "YYYY-MM-DD", net = 12345 }, ... })   -- oldest first
W.DAY_GAP = 3
W.DAY_UP = Style.INK.MONEY
W.DAY_DOWN = Style.INK.DAMAGE
W.DAY_EMPTY = { 1, 1, 1, 0.12 }

function W.DayBars(parent, h, opts)
    opts = opts or {}
    local d = CreateFrame("Frame", nil, parent)
    d:SetHeight(h or 56)
    d.mid = d:CreateTexture(nil, "BACKGROUND")
    d.mid:SetTexture("Interface\\Buttons\\WHITE8X8")
    W.Tint(d.mid, W.BAR_TRACK)
    d.mid:SetHeight(1)
    d.cols = {}
    d.days = {}
    local function column(i)
        local c = d.cols[i]
        if c then return c end
        c = CreateFrame("Button", nil, d)
        c.fill = W.Round(c, "ARTWORK")
        c.shown = 0
        c:SetScript("OnEnter", function(self)
            if not (opts.tip and GameTooltip and DUI.Tips) then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            DUI.Tips.Clear()
            opts.tip(d.days[self.index])
            DUI.Tips.Flush(GameTooltip)
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        d.cols[i] = c
        return c
    end
    local function paint(c, v)
        local pair = v >= 0 and W.DAY_UP or W.DAY_DOWN
        if v == 0 then DUI.Palette.Paint(c.fill, "SetVertexColor", W.DAY_EMPTY); return end
        if v > 0 and opts.accent then Style.PaintAccent(c.fill, 1, "VERTICAL"); return end
        local lo, hi = DUI.Gradients.PairFrom(pair)
        local a, b = DUI.Gradients.PaintRGBOf(lo, hi)
        c.fill:SetVertexColor(1, 1, 1, 1)
        if c.fill.SetGradient and CreateColor then
            -- bright end away from the middle line
            if v > 0 then Style.Gradient(c.fill, "VERTICAL", a[1], a[2], a[3], 1, b[1], b[2], b[3], 1)
            else Style.Gradient(c.fill, "VERTICAL", b[1], b[2], b[3], 1, a[1], a[2], a[3], 1) end
        else
            DUI.Palette.Paint(c.fill, "SetVertexColor", b, 1)
        end
    end
    -- One column sized to its share of the room (px, signed from the middle line).
    local function place(c, px)
        c.shown = px
        local mid = d.midY
        local len = math.max(2, math.abs(px))
        c.fill:ClearAllPoints()
        if px >= 0 then
            c.fill:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 0, mid)
            c.fill:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 0, mid)
        else
            c.fill:SetPoint("TOPLEFT", c, "BOTTOMLEFT", 0, mid)
            c.fill:SetPoint("TOPRIGHT", c, "BOTTOMRIGHT", 0, mid)
        end
        c.fill:SetHeight(len)
    end
    function d.Set(days)
        d.days = days or {}
        local n = #d.days
        local w = d:GetWidth()
        if type(w) ~= "number" or w <= 0 then w = 260 end
        local height = d:GetHeight()
        local most, anyDown = 0, false
        for _, x in ipairs(d.days) do
            most = math.max(most, math.abs(x.net or 0))
            if (x.net or 0) < 0 then anyDown = true end
        end
        -- Leave room below the line only when some day went down.
        d.midY = anyDown and math.floor(height * 0.38) or 0
        d.mid:ClearAllPoints()
        d.mid:SetPoint("BOTTOMLEFT", d, "BOTTOMLEFT", 0, d.midY)
        d.mid:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", 0, d.midY)
        local up, down = height - d.midY, d.midY
        local gap = n > 40 and 1 or W.DAY_GAP
        local cw = n > 0 and math.max(1, (w - gap * (n - 1)) / n) or 0
        for i, x in ipairs(d.days) do
            local c = column(i)
            c.index = i
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", d, "TOPLEFT", (i - 1) * (cw + gap), 0)
            c:SetSize(cw, height)
            local v = x.net or 0
            local goal = most > 0 and (v >= 0 and v / most * up or v / most * down) or 0
            paint(c, v)
            DUI.Motion.Tween(c, c.shown or 0, goal, DUI.Motion.NORMAL, function(px) place(c, px) end)
            c:Show()
        end
        for i = n + 1, #d.cols do d.cols[i]:Hide() end
    end
    return d
end

W.SCROLL = { width = 4, track = { 1, 1, 1, 0.04 }, thumb = { 1, 1, 1, 0.22 }, thumbHover = { 1, 1, 1, 0.38 },
             minThumb = 24, gap = 6, step = 48, linger = 1, poll = 0.15, rest = 0.7 }

-- A thin scroll pill beside a list. Shown at the rest alpha whenever the
-- list overflows, full while scrolling or hovered, back after linger seconds,
-- hidden when everything fits. Drag the thumb or click the track to jump.
-- The wheel glides to where the notches add up.
-- sf is a ScrollFrame, or any frame with opts.read/write.
-- opts: x (gap right of sf), step (px per notch), whole (scroll by whole screen pixels, so a 1 px line never falls
-- between two), wheel = false (the caller
-- handles the wheel and calls bar.Wake() or bar.Wheel(delta)), read() ->
-- at, max, view (for lists that aren't ScrollFrames, any units), write(v),
-- onScroll(v), parent, rest (alpha while it overflows but nothing is going
-- on; 0 for a panel on the screen that should stay clean until hovered),
-- width (a thinner pill), track = false (the thumb alone).
-- bar.Update() redraws now after a refill or jump; a slow poll catches the
-- rest. bar.Lock(on) blocks drag and wheel so only the owner scrolls it.
function W.Scroll(sf, opts)
    opts = opts or {}
    local S, M = W.SCROLL, DUI.Motion
    local bar = CreateFrame("Frame", nil, opts.parent or sf:GetParent())
    bar:SetPoint("TOPLEFT", sf, "TOPRIGHT", opts.x or S.gap, 0)
    bar:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", opts.x or S.gap, 0)
    local width = opts.width or S.width
    bar:SetWidth(width)
    bar:SetFrameLevel(sf:GetFrameLevel() + 5)
    W.PadSkip(bar)
    bar:SetHitRectInsets(-6, -6, 0, 0)   -- 4 px is hard to catch
    bar.track = W.Round(bar, "BACKGROUND")
    bar.track:SetAllPoints(bar)
    W.Tint(bar.track, S.track)
    if opts.track == false then bar.track:Hide() end
    bar.thumb = bar:CreateTexture(nil, "ARTWORK")
    bar.thumb:SetTexture(DUI.MEDIA .. "ui-pill.png")
    bar.thumb:SetWidth(width)
    W.Tint(bar.thumb, S.thumb)
    bar:SetAlpha(0)
    bar:EnableMouse(false)

    local function read()
        if opts.read then return opts.read() end
        local child = sf:GetScrollChild()
        local h, view = child and child:GetHeight(), sf:GetHeight()
        if type(h) ~= "number" or type(view) ~= "number" then return 0, 0, 0 end
        return sf:GetVerticalScroll() or 0, math.max(0, h - view), view
    end
    -- The game can still answer with the old spot right after it's set, so a
    -- listener that updates the bar must not make it write again: that never ends.
    local writing = false
    local function write(v)
        if writing then return end
        writing = true
        if opts.write then opts.write(v) else sf:SetVerticalScroll(opts.whole and DUI.Pixel.Snap(sf, v) or v) end
        if opts.onScroll then DUI.SafeCall(opts.onScroll, v) end
        writing = false
    end

    -- shown: the alpha it's at or heading to (0 hidden, S.rest, 1 lit).
    local shown, lastMove, grab, goal = 0, -10, nil, nil
    local function show(to)
        if to == shown then return end
        local from = shown
        shown = to
        if M then M.Fade(bar, from, to, to > from and M.FAST or M.SLOW) else bar:SetAlpha(to) end
    end

    local thumbAt, thumbY   -- the thumb's height and spot as last placed
    function bar.Update()
        local at, max, view = read()
        bar.max = max
        if max <= 0 or view <= 0 then
            if max <= 0 and at > 0 and not opts.read then write(0) end
            bar:EnableMouse(false)
            show(0)
            return
        end
        if at > max then at = max; write(max) end
        bar:EnableMouse(not bar.locked)
        local h = bar:GetHeight()
        if type(h) ~= "number" or h <= 0 then return end
        local thumbH = math.min(h, math.max(S.minThumb, h * view / (max + view)))
        local y = -(at / max) * (h - thumbH)
        -- Asked every poll while the list is on screen, mostly with nothing moved.
        if thumbH == thumbAt and y == thumbY then return end
        thumbAt, thumbY = thumbH, y
        bar.thumb:SetHeight(thumbH)
        bar.thumb:ClearAllPoints()
        bar.thumb:SetPoint("TOP", bar, "TOP", 0, y)
    end

    function bar.Wake()
        lastMove = GetTime()
        bar.Update()
        if (bar.max or 0) > 0 then show(1) end
    end

    -- Jump straight there (drag, jump) or glide (wheel).
    function bar.To(v, glide)
        local _, max = read()
        v = math.max(0, math.min(max, v))
        if glide and M and M.On() then
            goal = v
            M.Tween(bar, (read()), v, M.FAST, function(p) write(p); bar.Update() end, function() goal = nil end)
        else
            bar.Stop()
            write(v)
        end
        bar.Wake()
    end

    -- A wheel notch counts from where a running glide is heading, so quick
    -- notches add up.
    function bar.Wheel(delta)
        bar.To((goal or (read())) - delta * (opts.step or S.step), true)
    end

    -- Locked lists scroll only from their owner. The spellbook does this in
    -- combat because its secure cast buttons move with the list.
    function bar.Lock(on)
        bar.locked = on and true or nil
        if on then grab = nil end
        bar.Update()
    end

    -- Stop any running glide; a refill or jump made elsewhere wins.
    function bar.Stop()
        goal = nil
        if M then M.Tween(bar, 0, 0, 0) end
    end

    -- The gamepad D-pad scrolls the list itself, bypassing the bar (SmartNavigation HandleScroll).
    -- Hooked whatever the mode, as the controller UI can be turned on later.
    if not opts.read then
        sf:HookScript("OnVerticalScroll", function()
            if not goal and DUI.Pad and DUI.Pad.On() then bar.Wake() end
        end)
    end

    if opts.wheel ~= false then
        sf:EnableMouseWheel(true)
        sf:SetScript("OnMouseWheel", function(_, delta)
            -- Ctrl + wheel resizes the window it sits in (Win.WheelScale).
            if IsControlKeyDown and IsControlKeyDown() then
                local p = sf:GetParent()
                while p and not p.wheelScale do p = p:GetParent() end
                if p then p.wheelScale(delta); return end
            end
            if bar.locked then return end
            if opts.onWheel then opts.onWheel(delta) end
            bar.Wheel(delta)
        end)
    end

    local function dragTo()
        local _, max = read()
        local h, top, thumbH = bar:GetHeight(), bar:GetTop(), bar.thumb:GetHeight()
        if max <= 0 or type(top) ~= "number" or type(thumbH) ~= "number" or h <= thumbH then return end
        local _, cy = GetCursorPosition()
        cy = cy / bar:GetEffectiveScale()
        local off = math.min(h - thumbH, math.max(0, top - cy - grab))
        bar.To(off / (h - thumbH) * max)
    end
    local function stop()
        grab = nil
        W.Tint(bar.thumb, bar:IsMouseOver() and S.thumbHover or S.thumb)
    end
    bar:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" or bar.locked then return end
        local _, cy = GetCursorPosition()
        cy = cy / self:GetEffectiveScale()
        local top, h = self.thumb:GetTop(), self.thumb:GetHeight()
        if type(top) == "number" and type(h) == "number" and cy <= top and cy >= top - h then
            grab = top - cy
        else
            grab = (h or 0) / 2   -- the track: the thumb's middle goes there
        end
        dragTo()
    end)
    bar:SetScript("OnMouseUp", stop)
    bar:SetScript("OnEnter", function() W.Tint(bar.thumb, S.thumbHover) end)
    bar:SetScript("OnLeave", function() if not grab then W.Tint(bar.thumb, S.thumb) end end)

    -- While visible: follow the drag every frame, otherwise check every poll
    -- seconds for hover, a new range or an outside jump.
    local wait = 0
    bar:SetScript("OnUpdate", function(_, dt)
        if grab then dragTo(); return end
        wait = wait - dt
        if wait > 0 then return end
        wait = S.poll
        bar.Update()
        local over = sf:IsMouseOver() == true or bar:IsMouseOver() == true
        if over then lastMove = GetTime() end
        if (bar.max or 0) <= 0 then show(0)
        else show((over or GetTime() - lastMove < S.linger) and 1 or (opts.rest or S.rest)) end
    end)
    bar:SetScript("OnHide", function()
        grab, shown = nil, 0
        bar.Stop()
        if M then M.Fade(bar, 0, 0, 0.01) else bar:SetAlpha(0) end
    end)
    return bar
end

-- List tools: move up/down, delete, striped lines

W.LIST_TOOL = 20        -- the boxes' height (the Combine/Hide pills')
local STRIPE = { 0, 0, 0, 0.22 }   -- darker than the card: the buttons stand out on it

-- A chevron-sized button. Unusable ones are faint and ignore clicks.
local function toolButton(parent, file, size, rotation, hover)
    local b = CreateFrame("Button", nil, parent)
    b.icon = W.Icon(b, file, size, C.text)
    b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
    if rotation then b.icon:SetRotation(rotation) end
    b:SetScript("OnEnter", function() if b.enabled ~= false then hover(b.icon) end end)
    b:SetScript("OnLeave", function() if b.enabled ~= false then W.Tint(b.icon, b.rest or C.text) end end)
    b:SetScript("PostClick", function() if DUI.Sound then DUI.Sound.Play("click") end end)
    function b.SetUsable(on)
        b.enabled = on and true or false
        W.Tint(b.icon, on and (b.rest or C.text) or C.faint)
        b:SetAlpha(on and 1 or 0.45)
        b:EnableMouse(on and true or false)
    end
    return b
end

-- Up and down in one rounded box: box.up, box.down (each has .SetUsable(on)).
function W.MoveButtons(parent)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(48, W.LIST_TOOL)
    box.bg = W.Round(box, "BACKGROUND")
    box.bg:SetAllPoints(box)
    W.Tint(box.bg, C.control)
    box.split = box:CreateTexture(nil, "BORDER")
    DUI.Palette.Paint(box.split, "SetColorTexture", C.line, 0.12)
    box.split:SetSize(1, W.LIST_TOOL - 8)
    box.split:SetPoint("CENTER", box, "CENTER", 0, 0)
    box.up = toolButton(box, "ui-chevron.png", 13, math.pi, W.TintDaylight)
    box.up:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
    box.up:SetPoint("BOTTOMRIGHT", box, "BOTTOM", 0, 0)
    box.down = toolButton(box, "ui-chevron.png", 13, nil, W.TintDaylight)
    box.down:SetPoint("TOPLEFT", box, "TOP", 0, 0)
    box.down:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 0, 0)
    return box
end

-- A small rounded box with an X that turns red on hover.
function W.DeleteButton(parent)
    local b = toolButton(parent, "ui-close.png", 10, nil, function(icon) W.Tint(icon, C.warn) end)
    b:SetSize(W.LIST_TOOL + 4, W.LIST_TOOL)
    b.rest = C.dim
    W.Tint(b.icon, C.dim)
    b.bg = W.Round(b, "BACKGROUND")
    b.bg:SetAllPoints(b)
    W.Tint(b.bg, C.control)
    return b
end

-- Alternating faint band on list lines (on = this line gets one).
function W.Stripe(line, on)
    if not line.stripe then
        line.stripe = W.Round(line, "BACKGROUND", -1)
        line.stripe:SetPoint("TOPLEFT", line, "TOPLEFT", -8, 0)
        line.stripe:SetPoint("BOTTOMRIGHT", line, "BOTTOMRIGHT", 8, 0)
        W.Tint(line.stripe, STRIPE)
    end
    line.stripe:SetShown(on and true or false)
end

-- Two-click confirm: the first click turns the button into "Click again" for
-- a few seconds. For actions that can't be undone.
W.CONFIRM = 3   -- seconds an armed "Click again" waits
W.CONFIRM_GAP = 0.25   -- seconds after arming before a click counts: swallows a double-click without losing a real second click

-- Calling it again on the same button (a list row reused for another item,
-- like on the profiles page) just swaps the label and action and disarms it.
-- The button is only wired once.
-- asking: label to show while armed, for buttons the player didn't click
-- first, where a bare "Click again" wouldn't make sense.
-- quick: a double-click goes through (skips W.CONFIRM_GAP). Only for things
-- that are cheap to redo, like clearing a list. Never for spending gold or
-- irreversible resets.
function W.Confirm(b, label, func, asking, quick)
    local ask = b.asks
    if ask then
        ask.label, ask.func, ask.asking, ask.quick = label, func, asking, quick
        ask.token = ask.token + 1
        b.armed = false
        b.Paint()
        return
    end
    ask = { label = label, func = func, asking = asking, quick = quick, token = 0 }
    b.asks = ask
    b.armed = false
    -- Back to the plain button, so the next page's reset asks again.
    function b.Disarm()
        ask.token = ask.token + 1
        if not b.armed then return end
        b.armed = false
        b.Paint()
    end
    local base = b.Paint
    function b.Paint()
        if base then base() end
        -- The ask and the label lift through each other (a repaint with the same words moves nothing).
        if b.armed then
            DUI.Motion.Swap(b.text, ask.asking or L["Click again"])
            W.TextColor(b.text, DUI.Style.INK.WARN)   -- "Click again" in INK.WARN (C.warn is BAD)
        else
            local words = ask.label
            DUI.Motion.Swap(b.text, type(words) == "function" and words() or words)
            W.TextColor(b.text, b.active and C.value or b.toneInk or BTN.text)   -- a toned button (Parts.Tone) keeps its color
        end
        if b.fit then b.FitWidth(b.fit) end
    end
    b:SetScript("OnClick", function()
        if b.disabled then return end
        if not b.armed then
            b.armed = true
            b.armedAt = GetTime()
            ask.token = ask.token + 1
            local mine = ask.token
            b.Paint()
            C_Timer.After(W.CONFIRM, function()
                if ask.token == mine then
                    b.armed = false
                    b.Paint()
                end
            end)
            return
        end
        if not ask.quick and GetTime() - (b.armedAt or 0) < W.CONFIRM_GAP then return end   -- the double-click's second half
        b.armed = false
        ask.token = ask.token + 1
        b.Paint()
        -- func returned true: it plays its own sound (abandoning a quest).
        if ask.func() ~= true and DUI.Sound then DUI.Sound.Play("gone") end
    end)
    b:HookScript("OnHide", b.Disarm)
    b.Paint()
end

-- Slider values

function W.FormatValue(item, v)
    if item.unit == "%" then return string.format("%d%%", math.floor(v * 100 + 0.5)) end
    if item.unit == "px" then return string.format("%d px", math.floor(v + 0.5)) end
    if item.unit == "x" then
        -- Two decimals, more only when the value has them (a pixel-perfect 0.7111).
        local t = string.format("%.4f", v):gsub("(%.%d%d%d-)0+$", "%1")
        return t .. "x"
    end
    if item.unit == "s" then
        local t = string.format("%.2f", v):gsub("%.?0+$", "")
        return t .. " s"
    end
    -- The game's own letter for copper: a fixed "c" reads as silver in Russian.
    if item.unit == "c" then return string.format("%d %s", math.floor(v + 0.5), COPPER_AMOUNT_SYMBOL or "c") end
    -- Stored in yards, the game's unit; shown in meters when the player picked them.
    if item.unit == "yd" then
        if DUI.Distance.Meters() then return DUI.Distance.Short(v, true) end
        return tostring(math.floor(v + 0.5))
    end
    if (item.step or 1) < 1 then return string.format("%.2f", v) end
    return tostring(math.floor(v + 0.5))
end

-- Parses what was typed into a slider's box. On a percent slider "35",
-- "35%" and "35 %" all mean 0.35.
function W.ParseValue(item, text)
    local n = tonumber((string.gsub(text or "", "[^%d%.%-]", "")))
    if not n then return nil end
    if item.unit == "%" then n = n / 100 end
    if item.unit == "yd" and DUI.Distance.Meters() then n = n / DUI.Distance.PER_YARD end
    -- "71" on a scale that tops out at 1.15x is a percent, as it was when this
    -- slider showed whole percents.
    if item.free and item.unit == "x" and item.max and n > item.max and n >= 10 then n = n / 100 end
    return n
end

-- item.snapTo: a value (or a function giving one) that pulls in what lands
-- within half a step of it, for a number off the step's grid that matters (the
-- UI scale where one UI unit is exactly one screen pixel).
function W.SnapValue(item, v)
    local step = item.step or 1
    v = math.floor((v - item.min) / step + 0.5) * step + item.min
    local to = item.snapTo
    if type(to) == "function" then to = to() end
    if type(to) == "number" and math.abs(v - to) <= step / 2 then v = to end
    v = math.max(item.min, math.min(item.max, v))
    return tonumber(string.format("%.4f", v))
end

-- What was typed into a slider's box. Normally it lands on the step's grid like
-- a drag; item.free keeps it as typed (to four decimals), inside the range.
function W.TypedValue(item, v)
    if not item.free then return W.SnapValue(item, v) end
    v = math.max(item.min, math.min(item.max, v))
    return tonumber(string.format("%.4f", v))
end

-- Controls. Each sets row.control, a frame with Refresh().

local SWITCH_W, SWITCH_H, KNOB = 30, 16, 12

-- The standard on/off switch: a pill with a sliding knob that fills with the
-- accent when on. b.SetOn(on) paints it. Caller sets OnClick; the toggle
-- sound is built in.
local switches = setmetatable({}, { __mode = "k" })
DUI.On("StyleChanged", function()
    for b, sw in pairs(switches) do if sw.on and b:IsVisible() then sw.SetOn(true) end end
end)

-- Just the switch look: pill and knob, stored on s. For a game checkbox
-- (Kit.Check) s is a separate table so nothing is written on the game's
-- frame. width is the pill's (SWITCH_W), the rest scales with it, centered
-- on b. No scripts: the caller calls s.SetOn(on), which slides the knob
-- (the first call just places it). s.off dims it.
W.SWITCH_W = SWITCH_W
function W.SwitchLook(b, s, width)
    s = s or b
    switches[b] = s
    local w = width or SWITCH_W
    local k = w / SWITCH_W
    local knob, margin = KNOB * k, 2 * k
    s.track = b:CreateTexture(nil, "ARTWORK")
    s.track:SetTexture(MEDIA .. "ui-pill.png")
    s.track:SetSize(w, SWITCH_H * k)
    s.track:SetPoint("CENTER", b, "CENTER", 0, 0)
    -- The Classic theme: a bronze rim around the pill, and a bronze pill when on.
    local metal = DUI.Gilt and DUI.Gilt.On() and DUI.Gilt.METAL
    if metal then
        local one = DUI.Pixel.Px(b, 1)
        s.rim = b:CreateTexture(nil, "BORDER")
        s.rim:SetTexture(MEDIA .. "ui-pill.png")
        s.rim:SetPoint("TOPLEFT", s.track, "TOPLEFT", -one, one)
        s.rim:SetPoint("BOTTOMRIGHT", s.track, "BOTTOMRIGHT", one, -one)
        W.Tint(s.rim, metal)
    end
    s.knob = b:CreateTexture(nil, "OVERLAY")
    s.knob:SetTexture(DUI.Gilt and DUI.Gilt.File("knob") or MEDIA .. "ui-knob.png")
    s.knob:SetSize(knob, knob)
    local OFF, ON = margin, w - knob - margin
    local function place(x)
        s.pos = x
        s.knob:ClearAllPoints()
        s.knob:SetPoint("LEFT", s.track, "LEFT", x, 0)
    end
    -- varies: the setting has no one value (All sets with sets that disagree);
    -- the knob waits in the middle, dimmed, and a click turns it on.
    function s.SetOn(on, varies)
        s.on = on
        s.varies = varies or nil
        if s.off then
            W.Tint(s.track, C.track)
            W.Tint(s.knob, C.faint)
        elseif on then
            if metal then W.Tint(s.track, DUI.Gilt.PILL_ON) else Style.PaintAccent(s.track, 1) end
            s.knob:SetVertexColor(1, 1, 1, 1)
        else
            W.Tint(s.track, C.track)
            if metal then s.knob:SetVertexColor(1, 1, 1, 1) else W.Tint(s.knob, C.dim) end
        end
        s.track:SetAlpha(s.off and 0.45 or 1)
        if s.rim then s.rim:SetAlpha(s.off and 0.3 or 1) end
        local goal = on and ON or OFF
        if varies then
            if not s.off then W.Tint(s.knob, C.dim) end
            goal = (ON + OFF) / 2
        end
        local M = DUI.Motion
        if not s.pos or not M then
            place(goal)
        elseif goal ~= s.goal then
            M.Tween(s.knob, s.pos, goal, M.FAST, place)
        end
        s.goal = goal
    end
    return s
end

function W.Switch(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(SWITCH_W, SWITCH_H)
    W.SwitchLook(b)
    b:SetScript("PostClick", function() if DUI.Sound then DUI.Sound.Play("toggle") end end)
    return b
end

-- After a write to item: redraws its row, and the page when the options
-- window is open and the item has a set of its own. Such a set can write
-- past DUI:Set, so no SettingChanged redraws the page, and rows that hide or
-- dim on the setting would be left as they were. The row is redrawn either
-- way: the window doesn't redraw rows outside it (the setup guide's). A
-- switch that stands alone, with no row to redraw, redraws itself. With no
-- row and no item (a whole page was reset) only the page is redrawn.
function W.Redraw(row, page, item)
    if row then
        if row.Refresh then row.Refresh()
        elseif row.control and row.control.Refresh then row.control.Refresh() end
    end
    if item and not item.set then return end
    local P = DUI.OptionsPanel
    if page and P and P.IsShown and P.IsShown() then P.Refresh() end
end

function W.toggle(row, page, item)
    local b = W.Switch(row)
    -- A setting with no one value (shownAs(nil) gives a name for it, "Varies")
    -- shows the switch between on and off.
    function b.Refresh()
        local v = Options.Get(page, item)
        b.SetOn(v == true, v == nil and item.shownAs ~= nil and item.shownAs(nil) ~= nil)
    end
    b:SetScript("OnClick", function()
        if row.disabled then return end
        if Options.Set(page, item, Options.Get(page, item) ~= true) and item.set then
            W.Redraw(row, page, item)
        end
    end)
    -- Clicking anywhere on the row flips it too.
    row:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" and not row.disabled then b:Click() end
    end)
    row.control = b
end

-- Just the slider look: thin pill track, the filled part in the Daylight
-- sweep, a round knob that grows a little on hover or drag. Works on our
-- sliders and other addons' (the Skins' Ace3 sliders): state lives on s and
-- only the thumb art and hooked scripts touch the slider. s.Fill(frac) sets
-- the fill to 0-1 of the track.
function W.SliderLook(sl, s)
    s = s or {}
    s.track = sl:CreateTexture(nil, "BACKGROUND")
    s.track:SetTexture(MEDIA .. "ui-pill.png")
    s.track:SetPoint("LEFT", sl, "LEFT", 0, 0)
    s.track:SetPoint("RIGHT", sl, "RIGHT", 0, 0)
    s.track:SetHeight(4)
    W.Tint(s.track, C.track)
    s.fill = sl:CreateTexture(nil, "BORDER")
    s.fill:SetTexture(MEDIA .. "ui-pill.png")
    s.fill:SetPoint("LEFT", s.track, "LEFT", 0, 0)
    s.fill:SetHeight(4)
    W.TintDaylight(s.fill)
    sl:SetThumbTexture(DUI.Gilt and DUI.Gilt.File("knob") or MEDIA .. "ui-knob.png")
    local thumb = sl:GetThumbTexture()
    -- Knob grows on hover and shrinks back FAST.
    local knobSize
    local function knob(big)
        if type(thumb) ~= "table" then return end
        local goal = big and W.KNOB_BIG or W.KNOB
        local M = DUI.Motion
        if not knobSize or not M or not sl:IsVisible() then
            if M then M.Tween(thumb, 0, 0, 0) end
            knobSize = goal
            thumb:SetSize(goal, goal)
            return
        end
        M.Tween(thumb, knobSize, goal, M.FAST, function(v) knobSize = v; thumb:SetSize(v, v) end)
    end
    if type(thumb) == "table" then thumb:SetVertexColor(1, 1, 1, 1) end
    knob(false)
    sl:HookScript("OnEnter", function() knob(true) end)
    sl:HookScript("OnLeave", function() knob(s.held) end)
    sl:HookScript("OnMouseDown", function() s.held = true; knob(true) end)
    sl:HookScript("OnMouseUp", function() s.held = false; knob(sl:IsMouseOver()) end)
    sl:HookScript("OnHide", function() s.held = false end)
    function s.Fill(frac)
        local w = sl:GetWidth()
        if type(w) ~= "number" then w = 0 end
        if type(frac) ~= "number" or frac ~= frac then frac = 0 end
        s.fill:SetWidth(math.max(0.01, math.min(1, math.max(0, frac)) * w))
    end
    return s
end

-- A slider on any frame: thin accent track, knob that grows on hover, and a
-- value box you can type into ("35%" on a percent slider is 0.35).
-- spec: min, max, step?, unit? ("%", "px", "x"), snapTo? (a value, or a
-- function giving one, that a drag within half a step of it lands on), free?
-- (a typed number is kept as typed, not rounded to the step), width?, get(), set(v),
-- preview(v)? (return true if a drag step was previewed; set is then called
-- once on release), onRelease? (every change by hand is held and set just
-- after release, the UI scale), disabled()?, shownAs(v)? (shownAs(nil) names a
-- setting with no one value, "Varies": the box shows it and the knob hides until
-- a value is picked). f.Refresh() shows get()'s value, sliding there FAST if it
-- changed from elsewhere.
function W.Slider(parent, spec)
    local item = spec
    local function get() return spec.get() end
    local function off() return spec.disabled ~= nil and spec.disabled() == true end
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(spec.width or W.CONTROL_WIDTH, 22)

    local box = W.Input(f, { height = 22, justify = "CENTER", maxLetters = 10 })
    box:SetWidth(W.SLIDER_BOX)
    box:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    W.TextColor(box, C.value)

    local s = CreateFrame("Slider", nil, f)
    s:SetPoint("LEFT", f, "LEFT", 0, 0)
    s:SetPoint("RIGHT", box, "LEFT", -10, 0)
    s:SetHeight(18)
    s:SetOrientation("HORIZONTAL")
    s:SetMinMaxValues(item.min, item.max)
    s:SetValueStep(item.step or 1)
    s:SetObeyStepOnDrag(true)
    s:SetHitRectInsets(-4, -4, -6, -6)
    local look = W.SliderLook(s, {})
    s.track, s.fill = look.track, look.fill
    -- On a page with a preview, drag steps only redraw the preview
    -- (spec.preview). The value is saved once, on release.
    -- spec.onRelease (the UI scale) holds every change by hand until then, a
    -- click on the track too, and saves a moment after the release: rescaling
    -- the interface under a held slider pulls it away from the cursor, and the
    -- drag then runs off in big jumps.
    local quiet
    local function save(later)
        local v = quiet
        quiet = nil
        if v == nil then return end
        if later then C_Timer.After(0, function() spec.set(v) end) else spec.set(v) end
    end
    s:HookScript("OnMouseUp", function() save(spec.onRelease) end)
    s:HookScript("OnHide", function() save(false) end)
    -- While one is held, the window refreshes at a steady pace, not at every step (Panel's refreshIfShown).
    s:HookScript("OnMouseDown", function() Options.sliderHeld = true end)
    s:HookScript("OnMouseUp", function() Options.sliderHeld = false; DUI.FlushHeldStyle() end)
    s:HookScript("OnHide", function() Options.sliderHeld = false; DUI.FlushHeldStyle() end)

    local updating = false
    local function paintFill(v)
        look.Fill((v - item.min) / (item.max - item.min))
    end
    -- A value changed from elsewhere while visible (typed in the box, Reset, a
    -- preset) slides the knob and fill FAST. A drag stays under the mouse, and
    -- the first fill is set at once.
    local function show(v)
        updating = true
        s:SetValue(v)
        updating = false
        paintFill(v)
    end
    -- While sliding, the number in the box rolls along with the knob.
    local function slide(v)
        show(v)
        if not box:HasFocus() then box:SetText(W.FormatValue(item, W.SnapValue(item, v))) end
    end
    local shownV
    local thumb = s:GetThumbTexture()
    local function knobShown(on)
        if type(thumb) == "table" then thumb:SetAlpha(on and 1 or 0) end
    end
    function f.Refresh()
        local lo, hi = s:GetMinMaxValues()
        if lo ~= item.min or hi ~= item.max then
            updating = true
            s:SetMinMaxValues(item.min, item.max)
            s:SetValueStep(item.step or 1)
            updating = false
            shownV = nil
        end
        local raw = get()
        local none = raw == nil and spec.shownAs and spec.shownAs(nil)
        f.varies = none or nil
        if none then
            DUI.Motion.Tween(f, 0, 0, 0)
            shownV = nil
            show(item.min)
            look.Fill(0)
            knobShown(false)
            if not box:HasFocus() then box:SetText(Options.Text(none)) end
            return
        end
        knobShown(true)
        local v = raw or item.min
        local from = shownV
        shownV = v
        local M = DUI.Motion
        if type(from) == "number" and from ~= v and not look.held and f:IsVisible()
            and s:GetValue() ~= v then
            M.Tween(f, from, v, M.FAST, slide, function()
                if not box:HasFocus() then box:SetText(W.FormatValue(item, v)) end
            end)
            return
        end
        M.Tween(f, 0, 0, 0)
        show(v)
        if not box:HasFocus() then box:SetText(W.FormatValue(item, v)) end
    end
    s:SetScript("OnSizeChanged", function() if not f.varies then paintFill(get() or item.min) end end)
    s:SetScript("OnValueChanged", function(_, v)
        if updating then return end
        if off() then
            f.Refresh()
            return
        end
        v = W.SnapValue(item, v)
        knobShown(true)
        DUI.Motion.Tween(f, 0, 0, 0)   -- the hand wins over a slide under way
        shownV = v
        paintFill(v)
        box:SetText(W.FormatValue(item, v))
        -- Dragged back to where it started: the held value must follow, or the
        -- release saves the last spot it passed.
        if get() == v and quiet == nil then return end
        if (look.held or spec.onRelease) and spec.preview and spec.preview(v) then
            quiet = v
        else
            spec.set(v)
        end
    end)
    box:HookScript("OnEditFocusGained", function(self)
        if off() then
            self:ClearFocus()
            return
        end
        self:HighlightText()
    end)
    box:SetScript("OnEnterPressed", function(self)
        local v = W.ParseValue(item, self:GetText())
        self:ClearFocus()
        if v and not off() then spec.set(W.TypedValue(item, v)) end
        f.Refresh()
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        f.Refresh()
    end)
    box:HookScript("OnEditFocusLost", function() f.Refresh() end)
    f.slider, f.box = s, box
    return f
end

-- An options row's slider: W.Slider bound to the page's setting.
function W.slider(row, page, item)
    -- The range is read from the item each time, so a range that changes
    -- after the row is drawn reaches the slider on its next refresh.
    local RANGE = { min = true, max = true, step = true }
    local f = W.Slider(row, setmetatable({ unit = item.unit, snapTo = item.snapTo, free = item.free,
        onRelease = item.onRelease, shownAs = item.shownAs,
        get = function() return Options.Get(page, item) end,
        set = function(v) Options.Set(page, item, v) end,
        preview = function(v) return Options.Preview(page, item, v) end,
        disabled = function() return row.disabled == true end },
        { __index = function(_, k) if RANGE[k] then return item[k] end end }))
    row.control = f
    W.Hover(row, f.slider)
    W.Hover(row, f.box)
end

-- The shared dropdown list: one popup for every dropdown, over a full-screen
-- catcher that closes it on any click outside.
local catcher, menu
-- State while open: the choices and the scroll offset (choices above the
-- top row).
local open = {}

-- Let go without a pick (a click beside it, Escape). A dropdown then plays
-- its close sound, as the game's do; a right-click menu closes quietly, like
-- the game's context menus.
local function dismiss()
    local o = open.watch
    W.CloseMenu()
    if type(o) == "table" and o.dropdown and DUI.Sound then DUI.Sound.Play("dismiss") end
end

-- A picked row: the pick runs first and the menu closes after it. Hiding the
-- pressed row before the pick lost the click, and the game then refused the
-- calls that need one (adding a friend: "the game blocked UNKNOWN()"). A pick
-- that opens another menu (a submenu) keeps that one open.
local function pickAndClose(pick, key)
    local serial = open.serial
    open.picking = true
    DUI.SafeCall(pick, key)
    open.picking = nil
    if open.serial == serial then W.CloseMenu() end
end

-- A menu or question opened from what still shows while the whole UI is faded out
-- (the bags in an immersive talk) shows too.
local function showWhileFaded(f) f:SetIgnoreParentAlpha(UIParent:GetAlpha() < 1) end

local function buildMenu()
    catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    catcher:RegisterForClicks("AnyUp")
    catcher:SetScript("OnClick", dismiss)
    catcher:Hide()
    -- Escape closes the menu first and the window under it stays, as with the
    -- game's menus. Out of a fight the menu's keys take Escape; in a fight they
    -- are off, and the game's Escape hides the stand-in instead.
    DUI.Win.Keys(catcher, function(key)
        if key ~= "ESCAPE" then return false end
        dismiss()
        return true
    end)
    catcher.escape = DUI.Motion.EscapeFor(dismiss)
    -- The game's menus close when what opened them stops being visible (a
    -- window closing, a row scrolled away). Runs only while a menu is open.
    catcher:SetScript("OnUpdate", function(_, elapsed)
        local o = open.watch
        if o and not o:IsVisible() then return W.CloseMenu() end
        -- A menu with times counts them down.
        if not (open.opts and open.opts.side) then return end
        open.since = (open.since or 0) + (elapsed or 0)
        if open.since < 1 then return end
        open.since = 0
        W.RefreshMenuSide()
    end)
    menu = CreateFrame("Frame", nil, catcher)
    -- A row with a secure action (opts.secure): on a controller, A on it clicks
    -- a secure button carrying that action, as a row's own click is addon code
    -- and can't cast. Only while the menu has such rows.
    menu.padNoDefaults = true
    menu.padWanted = function() return open.opts ~= nil and open.opts.secure ~= nil end
    menu.padKeys = { { key = "A",
        label = function(r) return r and r.text and r.text:GetText() end,
        secure = function(r)
            local opts = open.opts
            if not (opts and opts.secure and type(r) == "table" and r.key ~= nil and r.index) then return nil end
            if r:GetParent() ~= menu.strip then return nil end
            return opts.secure(r.key)
        end,
        after = function(r)
            local pick, key = open.onPick, r and r.key
            W.CloseMenu()
            if pick then pick(key) end
        end } }
    DUI.Pad.Popup(menu, function() W.CloseMenu() end)
    menu:SetFrameLevel(catcher:GetFrameLevel() + 5)
    menu:EnableMouse(true)
    -- Same frame look as the rest of the UI.
    Style.Shell(menu)
    menu.rows = {}
    -- Rows ride on menu.strip, so a glide moves one frame and only rows coming
    -- into view get filled (drawRows).
    menu.view = CreateFrame("ScrollFrame", nil, menu)
    menu.view:SetPoint("TOPLEFT", menu, "TOPLEFT", 0, -4)
    menu.view:SetPoint("TOPRIGHT", menu, "TOPRIGHT", 0, -4)
    menu.strip = CreateFrame("Frame", nil, menu.view)
    menu.view:SetScrollChild(menu.strip)
    -- Off-screen string for measuring choices.
    menu.measure = W.Font(menu, W.BODY, SIZE.body, C.text)
    menu.measure:Hide()
end

local MENU_ROW = 26
-- A menu can ask for taller rows (opts.rowH), for icons.
local function menuRowH() return open.opts and open.opts.rowH or MENU_ROW end
W.MENU_MAX_ROWS = 12    -- a longer list scrolls with the mouse wheel
W.MENU_WHEEL = 2        -- rows one notch of the wheel moves
W.MENU_ICON = 22        -- an icon in a menu row (opts.icons)
W.MENU_DIM = 0.6        -- that icon on a dimmed row
W.MENU_DROP = 6         -- px a menu drops out of its owner as it opens

local drawMenu

-- Row scripts are set once and each fill only updates r.key and r.title, so
-- a wheel notch creates no new closures.
-- Row look shared by the menu and W.Complete: a 26 px button with a soft
-- hover wash (r.hl) and body text (r.text).
local function baseRow(parent)
    local r = CreateFrame("Button", nil, parent)
    r:SetHeight(MENU_ROW)
    r.hl = W.Round(r, "BACKGROUND")
    r.hl:SetPoint("TOPLEFT", r, "TOPLEFT", 4, 0)
    r.hl:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -4, 0)
    W.Tint(r.hl, { 1, 1, 1, 0.06 })
    r.hl:Hide()
    r.text = W.Font(r, W.BODY, SIZE.body, C.text)
    return r
end

-- opts.cast: a mouse click runs the row's secure action too. A row's own click
-- is addon code and can't cast, so one secure button is laid over the row under
-- the mouse (Win.Caster), out of a fight only. The menu closes after the click.
local menuCaster
local function castOver(r)
    menuCaster = menuCaster or DUI.Win.Caster({ name = "DaylightUIMenuCast",
        above = function() return menu end,
        enter = function(row) row.hl:Show() end,
        leave = function(row) row.hl:Hide() end,
        post = function(row, button)
            if button ~= "LeftButton" then return end
            local pick, key = open.onPick, row.key
            W.CloseMenu()
            if pick then DUI.SafeCall(pick, key) end
        end })
    menuCaster.Over(r, open.opts.secure(r.key))
end

-- What opts.side(key) says on the right of a row (a time left): text, color and
-- whether the whole row is dimmed.
local function fillSide(r, k, title)
    local opts = open.opts or {}
    local text, color, dim
    if opts.side and not title then text, color, dim = opts.side(k) end
    r.side:SetText(text or "")
    if color then W.TextColor(r.side, color) end
    r.icon:SetDesaturated(dim and true or false)
    r.icon:SetAlpha(dim and W.MENU_DIM or 1)
    if dim then W.TextColor(r.text, Style.INK.OFF) end
end

local function makeRow(i)
    local r = baseRow(menu.strip)
    -- Texture choices show the texture as a strip behind the name.
    r.swatch = r:CreateTexture(nil, "BORDER")
    r.swatch:SetPoint("TOPLEFT", r, "TOPLEFT", 6, -3)
    r.swatch:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -28, 3)
    r.swatch:Hide()
    r.text:SetPoint("LEFT", r, "LEFT", 12, 0)
    r.text:SetPoint("RIGHT", r, "RIGHT", -30, 0)
    r.check = W.Icon(r, "ui-check.png", 14)
    r.check:SetPoint("RIGHT", r, "RIGHT", -10, 0)
    -- A submenu row gets W.MenuButton's chevron, pointing right.
    r.more = W.Icon(r, "ui-chevron.png", 10, Style.INK.LABEL)
    r.more:SetPoint("RIGHT", r, "RIGHT", -12, 0)
    r.more:SetRotation(math.pi / 2)
    r.more:Hide()
    -- opts.icons, opts.side and opts.rule pieces, hidden in every other menu.
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(W.MENU_ICON, W.MENU_ICON)
    r.icon:SetPoint("LEFT", r, "LEFT", 12, 0)
    Style.CropIcon(r.icon)
    r.icon:Hide()
    r.side = W.Font(r, W.BODY, SIZE.small, C.text)
    r.side:SetPoint("RIGHT", r, "RIGHT", -12, 0)
    r.rule = r:CreateTexture(nil, "ARTWORK")
    r.rule:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 10, 0)
    r.rule:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -10, 0)
    r.rule:SetHeight(1)
    r.rule:SetColorTexture(1, 1, 1, 1)
    r.rule:Hide()
    -- On a controller only the visible rows exist (drawRows), so landing on
    -- the last or first visible row scrolls the next choice in and the next
    -- step lands on it (W.PadMenuRow).
    r.OnSmartNavSelect = function(self) W.PadMenuRow(self) end
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetScript("OnClick", function(self, button)
        if self.title then return end
        local opts, keys = open.opts or {}, open.keys
        -- Right-click goes to opts.onRightClick (its own menu).
        if button == "RightButton" then
            if not opts.onRightClick then return end
            DUI.Sound.Play("click")
            W.CloseMenu()
            opts.onRightClick(self.key)
            return
        end
        DUI.Sound.Play("click")
        -- opts.confirm[key]: the first click turns the row into "Click again"
        -- for W.CONFIRM seconds, like W.Confirm.
        if opts.confirm and opts.confirm[self.key] and open.armed == self.key
            and GetTime() - (open.armedAt or 0) < W.CONFIRM_GAP then
            return   -- the double-click's second half (W.CONFIRM_GAP)
        end
        if opts.confirm and opts.confirm[self.key] and open.armed ~= self.key then
            open.armed, open.armedAt = self.key, GetTime()
            local token = (open.armedToken or 0) + 1
            open.armedToken = token
            drawMenu()
            C_Timer.After(W.CONFIRM, function()
                if open.armedToken == token and open.keys == keys then
                    open.armed = nil
                    drawMenu()
                end
            end)
            return
        end
        if opts.confirm and opts.confirm[self.key] then DUI.Sound.Play("gone") end
        -- A menu of switches stays open and redraws its ticks.
        if opts.keepOpen then
            open.onPick(self.key)
            if open.keys == keys then drawMenu() end
            return
        end
        pickAndClose(open.onPick, self.key)
    end)
    -- Live preview of each choice on hover.
    r:SetScript("OnEnter", function(self)
        if not self.title then self.hl:Show() end
        if self.more:IsShown() then W.TintAccent(self.more) end
        local opts = open.opts
        if opts and opts.onHover then opts.onHover(self.key) end
        if opts and opts.cast and opts.secure and not self.title then castOver(self) end
    end)
    r:SetScript("OnLeave", function()
        r.hl:Hide()
        W.Tint(r.more, Style.INK.LABEL)
    end)
    r:EnableMouseWheel(true)
    r:SetScript("OnMouseWheel", function(_, delta) menu.bar.Wheel(delta) end)
    menu.rows[i] = r
    return r
end

-- Rows to build: a screenful plus one for the half-visible row during a glide.
local function rowCount()
    local most = (open.opts and open.opts.rows) or W.MENU_MAX_ROWS
    local shown = math.min(#open.keys, most)
    return shown, #open.keys > shown and shown + 1 or shown
end

-- Choice n stays on the same row while visible, so a row keeps its font as
-- it slides and a notch only loads fonts for rows coming in.
local function rowOf(n, count) return menu.rows[(n - 1) % count + 1] end

local function fillRow(r, n)
    local keys, values, opts = open.keys, open.values, open.opts or {}
    local k = keys[n]
    r.index = n
    r:ClearAllPoints()
    local h = menuRowH()
    r:SetHeight(h)
    r:SetPoint("TOPLEFT", menu.strip, "TOPLEFT", 0, -((n - 1) * h))
    r:SetPoint("TOPRIGHT", menu.strip, "TOPRIGHT", 0, -((n - 1) * h))
    r.text:SetText(values[k])
    -- Previews: a font in its own face, a texture as a strip.
    local file = opts.fetch and opts.fetch(k)
    Style.SetFace(r.text, (opts.preview == "font" and file) or W.BODY, SIZE.body, "", 0.7)
    if opts.preview == "bar" and file then
        r.swatch:SetTexture(file)
        r.swatch:SetVertexColor(0.45, 0.45, 0.5, 1)
        r.swatch:Show()
    else
        r.swatch:Hide()
    end
    -- opts.titles[k]: a heading row (small, upper case, in the accent, like a
    -- list section). opts.checked(k): a tick per row (a menu of switches),
    -- otherwise only the current choice gets one.
    local title = opts.titles and opts.titles[k]
    -- opts.hints[k]: a quiet info line in the label color, not a choice.
    local hint = opts.hints and opts.hints[k]
    r.key, r.title = k, title or hint
    DUI.Pad.WhisperOver(r, opts.whisper and opts.whisper[k] or nil, W.CloseMenu)
    -- opts.over: the opener lays its own piece over a row (a secure button); a row
    -- reused by another menu is first told it no longer holds that choice.
    if r.over then r.over(r, nil) end
    r.over = opts.over
    if r.over then r.over(r, k) end
    local picked
    if opts.checked then picked = not title and opts.checked(k) == true else picked = k == open.current end
    r.check:SetShown(picked and true or false)
    -- opts.more[k]: the row opens a submenu (chevron, no "...").
    r.more:SetShown((not picked and opts.more and opts.more[k]) and true or false)
    W.Tint(r.more, Style.INK.LABEL)
    -- The player's accent, read now, not the fixed Daylight sweep.
    if picked then Style.PaintAccent(r.check) end
    if title then
        Style.SetFace(r.text, W.BODY, SIZE.small, "", 0.7)
        r.text:SetText(DUI.Style.Upper(values[k] or ""))
        if opts.inks and opts.inks[k] then W.TextColor(r.text, opts.inks[k]) else W.TextAccent(r.text) end
    elseif hint then
        Style.SetFace(r.text, W.BODY, SIZE.small, "", 0.7)
        W.TextColor(r.text, Style.INK.LABEL)
    elseif open.armed == k then
        r.text:SetText(L["Click again"])
        W.TextColor(r.text, Style.INK.WARN)   -- "Click again" in INK.WARN
    -- Menus of switches mark "on" with the tick alone. Coloring every on row
    -- in the accent turned the whole list one color.
    elseif opts.inks and opts.inks[k] then W.TextColor(r.text, opts.inks[k])
    elseif picked and not opts.checked then W.TextAccent(r.text) else W.TextColor(r.text, C.text) end
    local icon = opts.icons and opts.icons[k]
    r.icon:SetShown(icon ~= nil)
    if icon then r.icon:SetTexture(icon) end
    r.text:SetPoint("LEFT", r, "LEFT", icon and 12 + W.MENU_ICON + 8 or 12, 0)
    r.text:SetPoint("RIGHT", r, "RIGHT", (opts.side and not r.title) and -(12 + (opts.sideW or 50)) or -30, 0)
    r.rule:SetShown((title and opts.rule) and true or false)
    if title and opts.rule then Style.PaintAccent(r.rule, 0.3) end
    fillSide(r, k, r.title)
    r:Show()
end

-- Fills the visible rows that just came into view, or every row when all.
-- A font the game hasn't loaded yet draws blank until its text is set again
-- (the font menu opened empty until scrolled away and back), so font
-- preview rows get set once more a moment later.
local refill
local function drawRows(all)
    local _, count = rowCount()
    local top = open.offset + 1
    local last = math.min(#open.keys, top + count - 1)
    local filled
    for n = top, last do
        local r = rowOf(n, count)
        if all or r.index ~= n then fillRow(r, n); filled = true end
    end
    if filled and not refill and open.opts and open.opts.preview == "font" then
        local keys = open.keys
        refill = true
        C_Timer.After(0.05, function()
            refill = nil
            if open.keys ~= keys then return end
            for _, r in ipairs(menu.rows) do
                if r.index and r:IsShown() and not r.title and open.armed ~= r.key then
                    r.text:SetText("")
                    r.text:SetText(open.values[r.key])
                end
            end
        end)
    end
end

function drawMenu()
    local shown, count = rowCount()
    for i = #menu.rows + 1, count do makeRow(i) end
    for i, r in ipairs(menu.rows) do
        r.index = nil
        if i > count then r:Hide() end
    end
    drawRows(true)
    for i = 1, count do
        if not menu.rows[i].index then menu.rows[i]:Hide() end
    end
    local h = menuRowH()
    menu.view:SetHeight(shown * h)
    menu.strip:SetHeight(#open.keys * h)
    menu:SetHeight(shown * h + 8)
end

-- Gamepad on a row at the edge of the visible list: scroll one more choice
-- in so the D-pad can keep going.
function W.PadMenuRow(r)
    if not (open.keys and r.index) then return end
    local shown = rowCount()
    if r.index >= open.offset + shown and r.index < #open.keys then
        W.ScrollMenu(r.index - (open.offset + shown) + 1)
    elseif r.index <= open.offset + 1 and open.offset > 0 then
        W.ScrollMenu(-1)
    end
end

-- Scrolls an open list by rows, jumping straight there. The wheel glides via menu.bar.
function W.ScrollMenu(by)
    if not open.keys then return end
    menu.bar.To((open.offset + by) * menuRowH())
end

-- width (optional): list width, for owners narrower than the longest choice.
-- opts (optional):
--   preview = "font" | "bar", fetch = function(key) -> file: show each
--     choice as itself.
--   atCursor = true: a right-click menu opened at the mouse.
--   checked = function(key) -> on: a tick per row (menu of switches).
--   titles = { [key] = true }: headings. keepOpen = true: clicks toggle and
--     the menu stays. rows: visible rows before it scrolls.
--   hints = { [key] = true }: info lines, not choices.
--   inks = { [key] = color }: a choice or heading with a color of its own (a spec).
--   onRightClick = function(key): a row's right-click.
--   over = function(row, key): called as each row is filled, so the opener can lay
--     its own piece over it (a secure hand-over button); key nil when the row is
--     filled for another choice or another menu.
--   confirm = { [key] = true }: ask "Click again" first, for deletes.
--   more = { [key] = true }: the row opens a submenu.
--   secure = function(key) -> attributes or nil: on a controller, A on that
--     row runs this secure action (casting a spell on a bag item), then
--     onPick(key). A mouse click on it only calls onPick.
--   cast = true: a mouse click on a `secure` row runs that action too.
--   icons = { [key] = texture }, side = function(key) -> text, color, dim: an icon
--     on the left and a short text on the right (a cooldown, read again each
--     second), sideW its room. rowH: taller rows. rule = true: a line under headings.
--   whisper = { [key] = who }: a mouse click on that row is the game's own
--     whisper to who (DUI.Pad.WhisperOver); onPick(key) runs on a controller.
local cursorSpot
function W.OpenMenu(owner, keys, values, current, onPick, width, opts)
    if not menu then
        buildMenu()
        menu.bar = W.Scroll(menu.view, { parent = menu, x = -7, step = W.MENU_WHEEL * MENU_ROW,
            onScroll = function(v)
                open.offset = math.floor(v / menuRowH() + 0.001)
                if DUI.Win.CastersOff then DUI.Win.CastersOff(menu.view) end
                drawRows()
            end })
        menu:EnableMouseWheel(true)
        menu:SetScript("OnMouseWheel", function(_, delta) menu.bar.Wheel(delta) end)
    end
    -- On a controller the mouse isn't where the player looks: open at the owner.
    local padded = owner ~= nil and DUI.Pad and DUI.Pad.On()
    open.watch = owner   -- the real owner, also for a menu placed at the cursor
    if opts and opts.atCursor and not padded then
        cursorSpot = cursorSpot or CreateFrame("Frame", nil, UIParent)
        local x, y = GetCursorPosition()
        local s = UIParent:GetEffectiveScale() or 1
        cursorSpot:SetSize(1, 1)
        cursorSpot:ClearAllPoints()
        cursorSpot:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (tonumber(x) or 0) / s, (tonumber(y) or 0) / s)
        owner = cursorSpot
    end
    open.keys, open.values, open.current, open.onPick, open.opts = keys, values, current, onPick, opts
    open.serial = (open.serial or 0) + 1
    open.armed = nil
    -- Open with the current choice in view.
    open.offset = 0
    local inView = rowCount()
    for i, k in ipairs(keys) do
        if k == current then
            open.offset = math.max(0, math.min(#keys - inView, i - math.floor(inView / 2)))
        end
    end
    -- Wide enough for the longest choice, up to half the screen.
    local fit = 0
    for _, k in ipairs(keys) do
        menu.measure:SetText(values[k])
        local sw = menu.measure:GetStringWidth()
        if type(sw) == "number" and sw > fit then fit = sw end
    end
    local screenW = tonumber(UIParent:GetWidth()) or 1920
    fit = math.ceil(fit) + 42   -- the text's 12 + 30 insets
    if opts and opts.icons then fit = fit + W.MENU_ICON + 8 end
    if opts and opts.side then fit = fit + (opts.sideW or 50) - 18 end
    fit = math.min(fit, math.floor(screenW / 2))
    local w = math.max(owner:GetWidth(), width or 0, fit)
    menu:SetWidth(w)
    menu.strip:SetWidth(w)
    menu.bar.Stop()
    drawMenu()
    menu.view:SetVerticalScroll(open.offset * menuRowH())
    menu:ClearAllPoints()
    -- Below the owner, or above it if the list would run off the bottom of the
    -- screen (the damage meter sits low). Left-aligned with the owner, or
    -- right-aligned if a wide list would run off the side.
    local below = owner:GetBottom()
    local ownerScale, menuScale = owner:GetEffectiveScale(), menu:GetEffectiveScale()
    local up = type(below) == "number" and type(ownerScale) == "number" and ownerScale > 0
        and type(menuScale) == "number" and menuScale > 0
        and below * ownerScale - 4 * ownerScale < menu:GetHeight() * menuScale
    local side = "LEFT"
    local left = owner:GetLeft()
    if type(left) == "number" and type(ownerScale) == "number" and type(menuScale) == "number"
        and menuScale > 0 and left * ownerScale + w * menuScale > screenW * (UIParent:GetEffectiveScale() or 1) then
        side = "RIGHT"
    end
    if up then
        menu:SetPoint("BOTTOM" .. side, owner, "TOP" .. side, 0, 4)
    else
        menu:SetPoint("TOP" .. side, owner, "BOTTOM" .. side, 0, -4)
    end
    -- Opened fresh, it slides out of the owner while fading in. Redrawn while
    -- already open (a menu of switches), it stays put.
    -- Opened from a pick, the old menu is still up until the pick ends: it
    -- counts as fresh, as it did when the old one closed first.
    local fresh = open.picking or not catcher:IsShown() or W.menuOwner ~= owner
    showWhileFaded(catcher)
    catcher:Show()
    DUI.Win.KeysOn(catcher, true)
    DUI.Motion.EscapeShown(catcher.escape, true)
    if fresh then DUI.Motion.SlideListIn(menu, 0, up and -W.MENU_DROP or W.MENU_DROP, DUI.Motion.FAST) end
    W.menuOwner = owner
end

-- Redraws only the right-hand texts of the open menu (opts.side).
function W.RefreshMenuSide()
    if not (menu and open.keys and open.opts and open.opts.side) then return end
    for _, r in ipairs(menu.rows) do
        if r.index and r:IsShown() and not r.title then
            W.TextColor(r.text, C.text)
            fillSide(r, r.key)
        end
    end
end

-- The i-th visible row, top first.
function W.MenuRow(i)
    if not menu or not open.keys then return nil end
    local shown, count = rowCount()
    if i > shown then return nil end
    return rowOf(open.offset + i, count)
end

function W.CloseMenu()
    if catcher then
        catcher:Hide()
        DUI.Win.KeysOn(catcher, false)
        DUI.Motion.EscapeShown(catcher.escape, false)
    end
    if menuCaster then menuCaster.Hide() end
    open.watch = nil
    W.menuOwner = nil
end

-- Autocomplete list under a W.Input, in the menu's look. Never takes the
-- box's focus and has no catcher, so clicks elsewhere still work.
-- suggest(text, cursor) -> nil | { { insert, from, to, label, note, onRight } }.
-- onRight() runs on a right-click, after the list closes.
-- insert replaces text:sub(from, to) (1-based, inclusive). label is drawn
-- with the typed part in the accent, note small on the right.
-- Up/Down move, Tab or Enter fill, Esc closes. Enter with nothing open runs
-- the box's own handler, so set any OnEnterPressed/OnEscapePressed script
-- BEFORE calling this. After a fill it asks again, so a search string can
-- continue to its next part. A pick already typed in full has nothing to fill:
-- it closes the list, and Enter runs the box's own handler too. The pick starts
-- on the name typed in full if it's in the list, otherwise on the first.
-- c:Close(), c:IsOpen().
W.COMPLETE_MAX = 8
function W.Complete(input, suggest)
    local c = CreateFrame("Frame", nil, UIParent)
    c:SetFrameStrata("FULLSCREEN_DIALOG")
    Style.Shell(c)
    c:Hide()
    c.rows, c.list, c.pick = {}, {}, 1
    local isOpen, filling, closing = false, false, 0

    local function cursorOf(text)
        local n = input.GetCursorPosition and input:GetCursorPosition()
        return type(n) == "number" and n or #text
    end

    local function paint()
        for i, r in ipairs(c.rows) do
            r.hl:SetShown(isOpen and i == c.pick and i <= #c.list)
        end
    end

    -- True if it changed the text.
    local function fill(i)
        local s = c.list[i or c.pick]
        if not s then return false end
        local text = input:GetText() or ""
        local to = s.to or s.from
        local out = text:sub(1, s.from - 1) .. s.insert .. text:sub(to + 1)
        -- Already typed in full: asking again would list the same name forever.
        if out == text then
            c:Close()
            return false
        end
        -- Stay open through the refill. Refresh redraws or closes it, so the list
        -- doesn't flicker while typing.
        filling = true
        input:SetText(out)
        filling = false
        if input.SetCursorPosition then input:SetCursorPosition(s.from - 1 + #s.insert) end
        c:Refresh(out)
        return true
    end

    local function row(i)
        local r = baseRow(c)
        r.text:SetPoint("LEFT", r, "LEFT", 12, 0)
        r.note = W.Font(r, W.BODY, SIZE.small, Style.INK.LABEL, "RIGHT")
        r.note:SetPoint("RIGHT", r, "RIGHT", -10, 0)
        r.text:SetPoint("RIGHT", r.note, "LEFT", -8, 0)
        r:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -(4 + (i - 1) * MENU_ROW))
        r:SetPoint("TOPRIGHT", c, "TOPRIGHT", 0, -(4 + (i - 1) * MENU_ROW))
        -- On mouse down, not up: otherwise the box loses focus on the same press.
        r:RegisterForClicks("LeftButtonDown", "RightButtonDown")
        r:SetScript("OnClick", function(_, button)
            if button == "RightButton" then
                local s = c.list[i]
                if not (isOpen and s and s.onRight) then return end
                DUI.Sound.Play("click")
                c:Close()
                return s.onRight()
            end
            DUI.Sound.Play("click")
            fill(i)
            if input.SetFocus then input:SetFocus() end
        end)
        r:SetScript("OnEnter", function() c.pick = i; paint() end)
        c.rows[i] = r
        return r
    end

    -- Where the list has what's typed already in full, or nil. The same capitals win.
    local function typedAt(list, text)
        local any
        for i, s in ipairs(list) do
            local typed = text:sub(s.from, s.to or s.from)
            if typed == s.insert then return i end
            if not any and typed:lower() == s.insert:lower() then any = i end
        end
        return any
    end

    local function show(all, text)
        local list, at = { unpack(all, 1, W.COMPLETE_MAX) }, typedAt(all, text)
        -- Too far down to be listed: it takes the last row, so Enter can't fill in someone else.
        if at and at > #list then
            list[#list] = all[at]
            at = #list
        end
        c.list, c.pick = list, at or 1
        for i = 1, #list do
            local s, r = list[i], c.rows[i] or row(i)
            local label = s.label or s.insert or ""
            local typed = text:sub(s.from, s.to or s.from)
            if typed ~= "" and label:sub(1, #typed):lower() == typed:lower() then
                local ar, ag, ab = Style.Accent()
                r.text:SetText(hex({ ar, ag, ab }) .. label:sub(1, #typed) .. "|r" .. label:sub(#typed + 1))
            else
                r.text:SetText(label)
            end
            W.TextColor(r.text, C.text)
            r.note:SetText(s.note or "")
            r:Show()
        end
        for i = #list + 1, #c.rows do c.rows[i]:Hide() end
        c:SetHeight(#list * MENU_ROW + 8)
        -- The list lives on UIParent, but the box may be in a scaled window.
        local w = tonumber(input:GetWidth()) or 0
        local is, cs = tonumber(input:GetEffectiveScale()), tonumber(c:GetEffectiveScale())
        if is and cs and is > 0 and cs > 0 then w = w * is / cs end
        c:SetWidth(math.max(w, 120))
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", input, "BOTTOMLEFT", 0, -2)
        local was, shown = isOpen, c:IsShown()
        isOpen = true
        c:Show()
        paint()
        if not was then
            -- Still fading out: snap back to full instead of fading in from 0.
            local M = DUI.Motion
            if M then M.Fade(c, shown and 1 or 0, 1, M.FAST) else c:SetAlpha(1) end
        end
    end

    function c:IsOpen() return isOpen end

    function c:Close()
        if not isOpen then return end
        isOpen = false
        paint()
        local M = DUI.Motion
        if M and M.On() then
            M.Fade(c, 1, 0, M.FAST)
            closing = closing + 1
            local token = closing
            C_Timer.After(M.FAST, function() if not isOpen and closing == token then c:Hide() end end)
        else
            c:Hide()
        end
    end

    function c:Refresh(text, user)
        text = text or input:GetText() or ""
        local list = text ~= "" and suggest(text, cursorOf(text)) or nil
        if list and #list > 0 then show(list, text) else c:Close() end
    end

    input:HookScript("OnTextChanged", function(self, user)
        if user then c:Refresh(self:GetText() or "") elseif not filling then c:Close() end
    end)
    input:HookScript("OnArrowPressed", function(_, key)
        if not isOpen then return end
        if key == "DOWN" then c.pick = math.min(#c.list, c.pick + 1)
        elseif key == "UP" then c.pick = math.max(1, c.pick - 1) end
        paint()
    end)
    input:HookScript("OnTabPressed", function() if isOpen then fill() end end)
    input:HookScript("OnEditFocusLost", function()
        C_Timer.After(0.1, function() if isOpen and not input:HasFocus() then c:Close() end end)
    end)
    input:HookScript("OnHide", function() c:Close() end)
    local enter, escape = input:GetScript("OnEnterPressed"), input:GetScript("OnEscapePressed")
    input:SetScript("OnEnterPressed", function(self, ...)
        if isOpen and fill() then return end
        if enter then enter(self, ...) end
    end)
    input:SetScript("OnEscapePressed", function(self, ...)
        if isOpen then c:Close() elseif escape then escape(self, ...) end
    end)
    return c
end

function W.dropdown(row, page, item)
    local b = CreateFrame("Button", nil, row)
    b.dropdown = true
    b:SetSize(W.CONTROL_WIDTH, 26)
    b.bg = W.Round(b, "BACKGROUND")
    b.bg:SetAllPoints(b)
    W.Tint(b.bg, C.control)
    -- Keep the box outline: a hovered row's wash matches the box color, so
    -- without it the box disappears under the mouse.
    b.edge = W.Round(b, "BORDER", 0, true)
    b.edge:SetAllPoints(b)
    W.Tint(b.edge, C.cardEdge)
    b.text = W.Font(b, W.BODY, SIZE.body, C.text)
    b.text:SetPoint("LEFT", b, "LEFT", 12, 0)
    b.text:SetPoint("RIGHT", b, "RIGHT", -30, 0)
    b.text:SetWordWrap(false)   -- a narrow box cuts its choice short, never stacks it
    b.arrow = W.Icon(b, "ui-chevron.png", 14, C.dim)
    b.arrow:SetPoint("RIGHT", b, "RIGHT", -10, 0)
    -- Choices are fixed (values, order) or fetched each time with choices(),
    -- since shared media arrives as other addons load.
    local function choices()
        if item.choices then return item.choices() end
        return item.values, item.order or W.SortedKeys(item.values)
    end
    function b.Refresh()
        local values = choices()
        local v = Options.Get(page, item)
        -- A shared media pick whose addon is gone shows its saved name.
        -- shownAs(v) overrides the box text for a value (a General media pick shows
        -- what General is set to, see Registry's MediaPick).
        local name = (item.shownAs and item.shownAs(v)) or values[v] or (DUI.Media and DUI.Media.SharedName(v))
        DUI.Motion.Swap(b.text, Options.Text(name or (item.fallback and values[item.fallback]) or ""))
    end
    b:SetScript("OnEnter", function()
        W.Tint(b.bg, C.controlHover)
        -- Tooltip with the full name when it's too long for the box.
        local cut = b.text:IsTruncated() == true
        if not cut then
            local full = b.text.GetUnboundedStringWidth and b.text:GetUnboundedStringWidth()
            if type(full) ~= "number" then full = b.text:GetStringWidth() end
            local room = b.text:GetWidth()
            cut = type(full) == "number" and type(room) == "number" and room > 0 and full > room + 0.5
        end
        if cut and W.menuOwner ~= b then
            W.NameTip(b, b.text:GetText())
        end
    end)
    b:SetScript("OnLeave", function()
        W.Tint(b.bg, C.control)
        W.HideTooltip()
    end)
    b:SetScript("OnClick", function()
        W.HideTooltip()
        if row.disabled then return end
        if W.menuOwner == b then
            W.CloseMenu()
            return
        end
        -- choices() may return a third value: headings (W.OpenMenu's titles).
        local values, keys, titles = choices()
        local shown = {}
        for k, text in pairs(values) do shown[k] = Options.Text(text) end
        W.OpenMenu(b, keys, shown, Options.Get(page, item), function(k)
            Options.Set(page, item, k)
            -- Extra action for this choice (the accent's "Custom color" opens the
            -- color picker).
            if item.onPick then item.onPick(k, page) end
            W.Redraw(row, page, item)
        end, nil, (item.preview or item.hover or titles) and { preview = item.preview, fetch = item.fetch, onHover = item.hover, titles = titles } or nil)
    end)
    row.control = b
end

-- A choice list's keys sorted by their display text, for lists with no
-- order of their own.
function W.SortedKeys(values)
    local keys = {}
    for k in pairs(values) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(values[a]) < tostring(values[b]) end)
    return keys
end

-- A "Custom" choice: opens the color picker on the current custom color
-- (or white) and saves each change through set({ r, g, b }).
function W.PickCustom(start, set)
    W.OpenColorPicker(start or { 1, 1, 1 }, set)
end

-- While the picker's wheel or opacity bar is held, the latest color waits
-- here and is saved on release, like the slider. Saving a General color
-- repaints the whole UI and the wheel fires every frame of a drag, which
-- caused big frame drops. Only runs while a color is waiting.
W.colorWait = CreateFrame("Frame")
W.COLOR_REST = 0.25
local colorHooked
local colorPending
local function colorRelease()
    if type(IsMouseButtonDown) == "function" and IsMouseButtonDown("LeftButton") then return end
    W.colorWait:SetScript("OnUpdate", nil)
    local p = colorPending
    colorPending = nil
    if p then p.save(p.color) end
end

local function sameColor(a, b)
    for i = 1, 4 do
        local x, y = a[i], b[i]
        if (x == nil) ~= (y == nil) or (x and math.abs(x - y) > 1e-4) then return false end
    end
    return true
end

-- Opens the game's color picker. onChange({ r, g, b }) fires on change (once,
-- on release, for a drag; onPreview(c) shows each step if given). Cancel
-- restores the starting color.
function W.OpenColorPicker(start, onChange, hasAlpha, onPreview)
    local cp = ColorPickerFrame
    if not cp then return end
    colorPending = nil
    local startA = start[4] or 1
    local previous = { start[1], start[2], start[3] }
    if hasAlpha then previous[4] = startA end
    -- The game's picker calls back on open and on Okay too, with the color
    -- unchanged. A General color repaints the whole UI when saved, so only a
    -- color that differs from the last one saved is passed on.
    local saved = previous
    local realChange = onChange
    onChange = function(c)
        if sameColor(c, saved) then return end
        saved = c
        realChange(c)
    end
    local function current()
        local r, g, b = cp:GetColorRGB()
        if not hasAlpha then return { r, g, b } end
        local a = startA
        if cp.GetColorAlpha then a = cp:GetColorAlpha() end
        return { r, g, b, a }
    end
    local function moved()
        local c = current()
        if type(IsMouseButtonDown) == "function" and IsMouseButtonDown("LeftButton") then
            colorPending = { color = c, save = onChange }
            if onPreview then onPreview(c) end
            W.colorWait:SetScript("OnUpdate", colorRelease)
            return
        end
        -- On a controller the sticks move the color every frame they're held. Show
        -- it as it goes and save once they rest W.COLOR_REST seconds or the
        -- picker closes.
        if DUI.Pad and DUI.Pad.On() then
            local p = { color = c, save = onChange }
            colorPending = p
            if onPreview then onPreview(c) end
            C_Timer.After(W.COLOR_REST, function()
                if colorPending ~= p then return end
                colorPending = nil
                p.save(p.color)
            end)
            return
        end
        colorPending = nil
        onChange(c)
    end
    if not colorHooked and cp.HookScript then
        colorHooked = true   -- a local: nothing written on the game's frame
        cp:HookScript("OnHide", function()
            local p = colorPending
            colorPending = nil
            if p then p.save(p.color) end
        end)
    end
    local info = {
        r = start[1], g = start[2], b = start[3], hasOpacity = hasAlpha and true or false,
        opacity = startA,
        swatchFunc = moved,
        opacityFunc = hasAlpha and moved or nil,
        cancelFunc = function()
            colorPending = nil
            if onPreview then onPreview(previous) end
            onChange(previous)
        end,
    }
    if cp.SetupColorPickerAndShow then
        cp:SetupColorPickerAndShow(info)
    else
        cp.func, cp.cancelFunc = info.swatchFunc, info.cancelFunc
        cp:SetColorRGB(info.r, info.g, info.b)
        cp:Show()
    end
end

-- A rounded color swatch that opens the picker on click. get() returns
-- { r, g, b }, set(rgb) saves. hasAlpha (optional) adds an opacity slider
-- and a 4th number to set().
local function swatch(parent, row, get, set, hasAlpha)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(44, 24)
    b.edge = W.Round(b, "BACKGROUND")
    b.edge:SetAllPoints(b)
    W.Tint(b.edge, C.control)
    b.fill = W.Round(b, "ARTWORK")
    b.fill:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3)
    b.fill:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3)
    local function paint(c)
        if type(c) == "table" then b.fill:SetVertexColor(c[1] or 1, c[2] or 1, c[3] or 1, 1) end
    end
    function b.Refresh() paint(get()) end
    b:SetScript("OnEnter", function() W.Tint(b.edge, C.controlHover) end)
    b:SetScript("OnLeave", function() W.Tint(b.edge, C.control) end)
    b:SetScript("OnClick", function()
        if row.disabled then return end
        local c = get() or { 1, 1, 1 }
        W.OpenColorPicker(c, function(col)
            if hasAlpha then set({ col[1], col[2], col[3], col[4] }) else set({ col[1], col[2], col[3] }) end
        end, hasAlpha, paint)
    end)
    return b
end

-- For editors outside the options pages (the buff border popup).
W.Swatch = swatch

function W.color(row, page, item)
    row.control = swatch(row, row, function() return Options.Get(page, item) end,
        function(c) Options.Set(page, item, c) end, item.alpha)
end

-- A pair of colors: a bar preview as painted, then swatches for the dark and
-- light ends. get() returns { lo, hi }, set(pair) saves, preview() (optional)
-- gives the ends as they'll paint. Also used outside the options pages, where
-- row is just the containing frame.
function W.GradientPair(parent, row, get, set, preview)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(90 + 8 + 44 + 6 + 44, 24)
    local function pair() return get() or {} end
    local function setEnd(which, c)
        local v = pair()
        local out = { lo = v.lo, hi = v.hi }
        out[which] = c
        set(out)
    end
    f.hi = swatch(f, row, function() return pair().hi end, function(c) setEnd("hi", c) end)
    f.hi:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    f.lo = swatch(f, row, function() return pair().lo end, function(c) setEnd("lo", c) end)
    f.lo:SetPoint("RIGHT", f.hi, "LEFT", -6, 0)
    if row.Enter then
        W.Hover(row, f.lo)
        W.Hover(row, f.hi)
    end
    f.preview = W.Round(f, "ARTWORK")
    f.preview:SetSize(90, 14)
    f.preview:SetPoint("RIGHT", f.lo, "LEFT", -8, 0)
    function f.Refresh()
        f.lo.Refresh()
        f.hi.Refresh()
        local v = pair()
        if type(v.lo) ~= "table" or type(v.hi) ~= "table" then return end
        local a, b = v.lo, v.hi
        if preview then a, b = preview() end
        f.preview:SetVertexColor(1, 1, 1, 1)
        if CreateColor and f.preview.SetGradient then
            Style.Gradient(f.preview, "HORIZONTAL", a[1], a[2], a[3], 1, b[1], b[2], b[3], 1)
        end
    end
    return f
end

function W.gradient(row, page, item)
    row.control = W.GradientPair(row, row, function() return Options.Get(page, item) end,
        function(v) Options.Set(page, item, v) end, item.preview)
end

function W.button(row, page, item)
    local b = W.Button(row, "", 24)
    b.fit = 96
    local function label()
        if type(item.text) == "function" then return Options.Text(item.text()) end
        return Options.Text(item.text or item.label)
    end
    if item.confirm then
        W.Confirm(b, label, item.func)
    else
        local base = b.Paint
        function b.Paint()
            base()
            b.text:SetText(label())
            b.FitWidth(b.fit)
        end
        b:SetScript("OnClick", function()
            if not row.disabled then item.func() end
        end)
        b.Paint()
    end
    function b.Refresh()
        b.disabled = row.disabled
        b.Paint()
    end
    row.control = b
    -- Page-specific extras on the button (the Click-casting page lays a secure
    -- button over it on hover).
    if item.built then item.built(b, row) end
end

-- A full-width paragraph with no control.
function W.text(row, page, item)
    local fs = row.label
    setTrackedFont(fs, W.BODY, SIZE.body, nil, 0.7)
    W.TextColor(fs, C.dim)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", row, "TOPLEFT", W.PAD, -8)
    fs:SetWordWrap(true)
    fs:SetMaxLines(0)   -- a paragraph shows whole: W.Row's two-line cap cut it off
    fs:SetJustifyV("TOP")
    function row.Measure()
        -- Width by hand, like a card's description: a width that comes from
        -- anchors isn't worked out until the next frame, so the text would wrap
        -- at the old width and the row below would cover its last line.
        local w = row:GetParent():GetWidth()
        if type(w) == "number" and w > 2 * W.PAD then fs:SetWidth(w - 2 * W.PAD) end
        -- Set the text again: text set while the row was hidden measures as one
        -- cut-off line until it's laid out on screen.
        fs:SetText(Options.Label(item))
        local h = fs:GetStringHeight()
        if type(h) ~= "number" or h <= 0 then h = 14 end
        row:SetHeight(h + 16)
    end
    function row.Update() fs:SetText(Options.Label(item)) end
end

-- A module's own content spanning the card (a list, an editor). The item
-- draws into the row: build(row, width) once, update(row) on every refresh,
-- height(row) for its size.
function W.custom(row, page, item)
    row.label:SetText("")
    row.line:SetAlpha(0)
    item.build(row)
    function row.Measure()
        local h = item.height and item.height(row) or W.ROW_HEIGHT
        row:SetHeight(math.max(1, h))
    end
    function row.Update()
        if item.update then item.update(row) end
    end
end

-- Compact rows for narrow side panels (the setup guide's cards). The label
-- sits above a slider or dropdown, or left of a toggle or color, all within
-- width px. Takes the same items as W.Row. opts.inline puts every control
-- right of its label on one line, sliders and dropdowns opts.control px
-- wide, rows opts.height tall (the cooldown layout editor's card).

W.COMPACT_INLINE, W.COMPACT_STACKED = 26, 40
W.COMPACT_CONTROL = 118
local INLINE = { toggle = true, color = true }
local SIZED = { slider = true, dropdown = true }

-- The reset arrow left of a row's control, shown while the row is off its
-- default. On click it spins back half a turn and resets the row.
local function resetArrow(row, page, item, gap)
    local r = CreateFrame("Button", nil, row)
    r:SetSize(16, 16)
    r:SetPoint("RIGHT", row.control, "LEFT", -gap, 0)
    r.icon = W.Icon(r, "ui-reset.png", 14, C.faint)
    r.icon:SetPoint("CENTER", r, "CENTER", 0, 0)
    r:SetScript("OnEnter", function()
        W.TintDaylight(r.icon)
        W.Tooltip(r, RESET or L["Reset"], L["Put this back to its default."])
    end)
    r:SetScript("OnLeave", function()
        W.Tint(r.icon, C.faint)
        W.HideTooltip()
        row.Leave()
    end)
    r:SetScript("OnClick", function()
        local M = DUI.Motion
        M.Tween(r.icon, 0, math.pi, M.FAST, function(a) r.icon:SetRotation(a) end,
            function() r.icon:SetRotation(0) end)
        Options.ResetItem(page, item)
        -- A row with its own set fires no SettingChanged, so redraw it here.
        W.Redraw(row, page, item)
    end)
    return r
end

function W.CompactRow(parent, page, item, width, opts)
    local all = opts ~= nil and opts.inline == true
    local inline = all or INLINE[item.type] == true
    local row = CreateFrame("Frame", nil, parent)
    row:SetWidth(width)
    row:EnableMouse(true)
    row.page, row.item = page, item
    row.label = W.Font(row, W.BODY, inline and SIZE.body or SIZE.small, inline and C.text or C.dim)
    row.label:SetText(Options.Label(item))
    row.label:SetWordWrap(false)
    -- The builders hook these onto their parts.
    function row.Enter() W.Tooltip(row, Options.Label(item), Options.Desc(page, item)) end
    function row.Leave() if not row:IsMouseOver() then W.HideTooltip() end end
    row:SetScript("OnEnter", row.Enter)
    row:SetScript("OnLeave", row.Leave)

    W[item.type](row, page, item)
    local c = row.control
    c:ClearAllPoints()
    if inline then
        row.height = all and opts.height or W.COMPACT_INLINE
        if all and SIZED[item.type] then c:SetWidth(opts.control or W.COMPACT_CONTROL) end
        c:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        row.label:SetPoint("LEFT", row, "LEFT", 0, 0)
        row.label:SetPoint("RIGHT", c, "LEFT", -8, 0)
        -- A row with its own reset (item.reset) shows the arrow while it's set.
        if item.reset then
            row.reset = resetArrow(row, page, item, 6)
            row.label:SetPoint("RIGHT", row.reset, "LEFT", -4, 0)
        end
    else
        row.height = W.COMPACT_STACKED
        row.label:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        c:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
        c:SetWidth(width)
    end
    row:SetHeight(row.height)

    function row.Refresh()
        local disabled = Options.IsDisabled(page, item)
        row.disabled = disabled
        row:SetAlpha(disabled and 0.35 or 1)
        local first = not row.filled
        row.filled = true
        if row.reset then W.EaseShown(row.reset, not disabled and not Options.IsDefault(page, item), first) end
        if c.Refresh then c.Refresh() end
    end
    W.PadRow(row)   -- one D-pad stop, as an options row
    return row
end

-- Rows, cards and pages

-- Lights rows up in the gradient, holds, then fades them out. Shows where a
-- click on a frame's live sample lands. A new flash ends the previous one.
W.FLASH_TIME = 2        -- in all, the hold included
W.FLASH_HOLD = 0.5      -- at full before the fade starts
W.FLASH_ALPHA = 0.25
local flashing, flashDriver = {}, nil

local function endFlash()
    for _, row in ipairs(flashing) do row.flash:Hide() end
    flashing = {}
    if flashDriver then flashDriver:SetScript("OnUpdate", nil) end
end

function W.Flash(rows)
    endFlash()
    if #rows == 0 then return end
    flashDriver = flashDriver or CreateFrame("Frame", nil, UIParent)
    for _, row in ipairs(rows) do
        if not row.flash then
            row.flash = W.Round(row, "BACKGROUND", 2)
            row.flash:SetAllPoints(row)
        end
        W.TintDaylight(row.flash, W.FLASH_ALPHA)
        row.flash:Show()
        flashing[#flashing + 1] = row
    end
    local left = W.FLASH_TIME
    flashDriver:SetScript("OnUpdate", function(_, dt)
        left = left - dt
        if left <= 0 then return endFlash() end
        local p = math.min(1, left / (W.FLASH_TIME - W.FLASH_HOLD))
        local a = p * p * (3 - 2 * p)   -- eases in and out of the fade
        -- Through the tint's alpha: in game a gradient ignores SetAlpha.
        for _, row in ipairs(flashing) do W.TintDaylight(row.flash, W.FLASH_ALPHA * a) end
    end)
end

function W.FlashDriver() return flashDriver end

function W.Row(card, page, group, item)
    local row = CreateFrame("Frame", nil, card)
    row:SetHeight(W.ROW_HEIGHT)
    row:EnableMouse(true)
    row.page, row.group, row.item = page, group, item

    row.hl = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.hl:SetAllPoints(row)
    row.hl:SetColorTexture(1, 1, 1, 0.03)
    row.hl:Hide()
    row.line = row:CreateTexture(nil, "BORDER")
    DUI.Palette.Paint(row.line, "SetColorTexture", C.line)
    row.line:SetHeight(1)
    row.line:SetPoint("TOPLEFT", row, "TOPLEFT", W.PAD, 0)
    row.line:SetPoint("TOPRIGHT", row, "TOPRIGHT", -W.PAD, 0)
    row.label = W.Font(row, W.BODY, SIZE.body, C.text)
    row.label:SetPoint("LEFT", row, "LEFT", W.PAD, 0)
    row.label:SetText(Options.Label(item))
    -- Long labels wrap to a second line and the row grows to fit.
    row.label:SetWordWrap(true)
    row.label:SetMaxLines(2)
    function row.Measure()
        local h = row.label:GetStringHeight()
        if type(h) ~= "number" then h = 0 end
        row:SetHeight(math.max(W.ROW_HEIGHT, math.ceil(h) + 12))
    end

    function row.Enter()
        if item.type == "text" or item.type == "custom" then return end
        row.hl:Show()
        W.Tooltip(row, Options.Label(item), Options.Desc(page, item))
    end
    function row.Leave()
        if row.padOn or row:IsMouseOver() then return end
        row.hl:Hide()
        W.HideTooltip()
    end
    row:SetScript("OnEnter", row.Enter)
    row:SetScript("OnLeave", row.Leave)

    W[item.type](row, page, item)

    -- Recently added rows get a "new" tag next to the label (Options.IsNew).
    if type(item.since) == "string" then
        row.newTag = W.Font(row, W.TITLE, SIZE.tiny, C.text)
        row.newTag:SetPoint("LEFT", row.label, "RIGHT", 6, 0)
        row.newTag:SetText(L["NEW"])
        W.TextDaylight(row.newTag)
        local update = row.Update
        function row.Update()
            if update then update() end
            row.newTag:SetShown(Options.IsNew(item))
        end
        row.newTag:SetShown(Options.IsNew(item))
    end

    if row.control then
        row.control:SetPoint("RIGHT", row, "RIGHT", -W.PAD, 0)
        row.label:SetPoint("RIGHT", row.control, "LEFT", -W.LABEL_GAP, 0)
        W.Hover(row, row.control)
    end
    -- item.beside(row) -> frame: extra controls left of the row's own, clear of
    -- the reset arrow (one row per thing instead of a picker). Its Refresh()
    -- runs with the row's.
    if item.beside and row.control then
        row.extras = item.beside(row)
        row.extras:SetPoint("RIGHT", row.control, "LEFT", -W.BESIDE_GAP, 0)
        row.label:SetPoint("RIGHT", row.extras, "LEFT", -W.LABEL_GAP, 0)
    end
    -- The label's frame runs up to the reset arrow, so the tag goes right after
    -- the words instead of after the frame, and the label gives up room for it.
    if row.newTag and row.control then
        local tagRoom = math.ceil(row.newTag:GetStringWidth() or 0) + 6
        row.label:SetPoint("RIGHT", row.extras or row.control, "LEFT", -(W.LABEL_GAP + tagRoom), 0)
        local measure = row.Measure
        function row.Measure()
            measure()
            local text = row.label:GetUnboundedStringWidth() or row.label:GetStringWidth() or 0
            local room = row.label:GetWidth() or 0
            if room > 0 and text > room then text = room end
            row.newTag:ClearAllPoints()
            row.newTag:SetPoint("LEFT", row.label, "LEFT", math.ceil(text) + 6, 0)
        end
        row.Measure()
    end
    if Options.VALUE[item.type] then
        -- Changed from default: show the reset arrow beside the control.
        row.reset = resetArrow(row, page, item, 10)
    end

    function row.Refresh()
        local disabled = Options.IsDisabled(page, item)
        -- A parent switch flipped while visible: the row dims or wakes FAST. The
        -- first fill and hidden rows are set at once.
        local first = not row.filled
        row.filled = true
        -- A row lifting in or fading out of its card keeps that move (card.Layout).
        if not (row.lifting or row.leaving) then
            W.EaseAlpha(row, disabled and 0.35 or 1, not first and row.disabled ~= disabled)
        end
        row.disabled = disabled
        if row.Update then row.Update() end
        local changed = not disabled and row.reset ~= nil and not Options.IsDefault(page, item)
        if row.reset then W.EaseShown(row.reset, changed, first) end
        if row.control and row.control.Refresh then row.control.Refresh() end
        if row.extras then row.extras.Refresh() end
    end
    W.PadRow(row)
    return row
end

-- The toggle item a card's title line carries as its own switch (group.switch
-- names its key), or nil.
function W.CardSwitchItem(group)
    local key = group.switch
    if type(key) ~= "string" then return nil end
    for _, item in ipairs(group.items or {}) do
        if item.key == key and item.type == "toggle" then return item end
    end
end

-- A card: a panel with a lit top line, its title line, an optional
-- description and its rows. A card whose group names a switch (group.switch)
-- carries that toggle on its title line and closes to the title line while it
-- is off.
function W.Card(parent, page, group)
    local card = CreateFrame("Frame", nil, parent)
    card.page, card.group = page, group
    card.bg = W.Round(card, "BACKGROUND")
    card.bg:SetAllPoints(card)
    W.Tint(card.bg, C.card)
    card.edge = W.Round(card, "BORDER", 0, true)
    card.edge:SetAllPoints(card)
    W.Tint(card.edge, C.cardEdge)
    card.lit = card:CreateTexture(nil, "BORDER", nil, 1)
    card.lit:SetHeight(1)
    card.lit:SetPoint("TOPLEFT", card, "TOPLEFT", 8, 0)
    card.lit:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, 0)
    DUI.Palette.Paint(card.lit, "SetColorTexture", C.cardLit, 1)
    local switchItem = W.CardSwitchItem(group)
    card.titleInk = Style.INK.TITLE
    card.title = W.Font(card, W.TITLE, SIZE.head, card.titleInk)
    card.title:SetHeight(W.CARD_TITLE_H)
    card.title:SetJustifyV("MIDDLE")
    card.title:SetPoint("TOPLEFT", card, "TOPLEFT", W.PAD, -W.CARD_TITLE_TOP)
    -- With a switch on the title line, the title stops short of it.
    local titleRight = W.PAD + (switchItem and SWITCH_W + 8 or 0)
    card.title:SetPoint("TOPRIGHT", card, "TOPRIGHT", -titleRight, -W.CARD_TITLE_TOP)
    card.title:SetText(Options.Text(group.label))
    -- A bare card (group.bare) is just its rows: no background or title.
    if group.bare then
        card.bg:Hide()
        card.edge:Hide()
        card.lit:Hide()
        card.title:Hide()
    end
    if group.desc then
        card.desc = W.Font(card, W.BODY, SIZE.small, C.faint)
        -- Width is set in top(), not with a second anchor. Anchored widths aren't
        -- resolved until the next frame, so text measured at the old width (two
        -- lines reserved for three, rows overlapping the last line).
        card.desc:SetPoint("TOPLEFT", card, "TOPLEFT", W.PAD, -(W.CARD_TITLE_TOP + W.CARD_TITLE_H + W.CARD_DESC_GAP))
        card.desc:SetSpacing(W.CARD_DESC_LINE - SIZE.small)
        card.desc:SetWordWrap(true)
        card.desc:SetJustifyV("TOP")
        card.desc:SetText(Options.Text(group.desc))
    end
    -- Rows start under the title and the description. The description wraps,
    -- so it's measured once the card has its width.
    local untitled = not group.bare and not card.desc and (group.label or "") == ""
    local function top()
        if group.bare then return 0 end
        -- No title (Home's greeting): rows start near the top.
        if untitled then return 6 end
        if not card.desc then return W.CARD_HEAD end
        local w = card:GetWidth()
        if type(w) == "number" and w > 2 * W.PAD then card.desc:SetWidth(w - 2 * W.PAD) end
        card.desc:SetText(Options.Text(group.desc))
        local h = card.desc:GetStringHeight()
        if type(h) ~= "number" then h = 0 end
        h = math.max(W.CARD_DESC_LINE, math.ceil(h))
        -- Held at the height measured, so its lines hang down from the title line.
        card.desc:SetHeight(h)
        return W.CARD_TITLE_TOP + W.CARD_TITLE_H + W.CARD_DESC_GAP + h + W.CARD_DESC_UNDER
    end
    card.rows = {}
    for _, item in ipairs(group.items) do card.rows[#card.rows + 1] = W.Row(card, page, group, item) end

    -- The card's own switch: its toggle's control moves onto the title line and
    -- its row is never laid out. The title line is one D-pad stop for it, and
    -- where a jump to a setting inside the closed card lights up.
    if switchItem then
        for _, row in ipairs(card.rows) do
            if row.item == switchItem then card.switchRow = row end
        end
        local head = CreateFrame("Frame", nil, card)
        head:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
        head:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, 0)
        head:SetHeight(W.CARD_HEAD)
        head:EnableMouse(true)
        head.page, head.group, head.item = page, group, switchItem
        head.hl = head:CreateTexture(nil, "BACKGROUND", nil, 1)
        head.hl:SetAllPoints(head)
        head.hl:SetColorTexture(1, 1, 1, 0.03)
        head.hl:Hide()
        function head.Enter()
            head.hl:Show()
            W.Tooltip(head, Options.Label(switchItem), Options.Desc(page, switchItem))
        end
        function head.Leave()
            if head.padOn or head:IsMouseOver() then return end
            head.hl:Hide()
            W.HideTooltip()
        end
        head:SetScript("OnEnter", head.Enter)
        head:SetScript("OnLeave", head.Leave)
        card.head = head
        local sw = card.switchRow.control
        sw:SetParent(head)
        sw:ClearAllPoints()
        sw:SetPoint("TOPRIGHT", card, "TOPRIGHT", -W.PAD,
            -(W.CARD_TITLE_TOP + (W.CARD_TITLE_H - SWITCH_H) / 2))
        sw:HookScript("OnEnter", head.Enter)
        sw:HookScript("OnLeave", head.Leave)
        card.switch = sw
        head.control = sw
        W.PadRow(head)
    end

    -- Where a row sits, down from the card's top. Its two anchors move together.
    local function placeRow(row, y)
        row.drawnY = y
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, -y)
    end
    -- A row on its way out: a cover takes its clicks and the D-pad skips it
    -- (row.leaving) from the first frame, while it fades.
    local function cover(row, on)
        row.leaving = on or nil
        if on and not row.block then
            row.block = CreateFrame("Frame", nil, row)
            row.block:SetAllPoints(row)
            row.block:SetFrameLevel(row:GetFrameLevel() + 30)
            row.block:EnableMouse(true)
        end
        if row.block then row.block:SetShown(on == true) end
    end

    -- Places the rows left by the search and hidden(); returns how many. With
    -- ease (a setting flipped on the page in view) the card grows to its new
    -- height while the rows it reveals lift in one after another; rows it hides
    -- fade first, then the space closes. Rows staying glide to their new spot.
    function card.Layout(query, ease)
        local Feel, M = DUI.Win.Feel, DUI.Motion
        card.top = top()
        ease = ease == true and M.On() and card:IsVisible()
        local y, count, laid = card.top, 0, 0
        local leaving, coming = {}, {}
        -- The card's own switch off: only its title line shows. Its rows keep
        -- their settings and come back as they were when it's switched on.
        local closed = false
        if card.switch then
            local hide = Options.IsHidden(page, switchItem)
            card.switch:SetShown(not hide)
            closed = not hide and Options.Get(page, switchItem) ~= true
            if not hide and Options.Matches(group, switchItem, query) then count = count + 1 end
        end
        if card.switch then
            card.closed = closed or nil
            card.PaintTitle(ease)
            if card.desc then W.EaseShown(card.desc, not closed, not ease) end
        end
        for _, row in ipairs(card.rows) do
            local show = not closed and row ~= card.switchRow and not row.item.drawnBy
                and not Options.IsHidden(page, row.item) and Options.Matches(group, row.item, query)
            local was = row.laid == true
            row.laid = show
            if show then
                local fromY = row.drawnY
                -- Back before it finished fading out: it comes in again from where it is.
                local back = row.leaving and row:GetAlpha() or nil
                cover(row, false)
                Feel.Cancel(row, "leave")
                row:Show()
                local restWas = row.offsetY
                row.offsetY = y   -- down from the card's top (Panel.JumpTo)
                if ease and not was then
                    coming[#coming + 1] = row
                    row.backFrom = back
                    placeRow(row, y)
                elseif row.lifting and ease and math.abs((restWas or y) - y) < 0.5 then
                    -- Still lifting in where it belongs: let it finish.
                elseif ease and fromY and math.abs(fromY - y) > 0.5 then
                    row.moveTo = y
                    placeRow(row, fromY)
                else
                    Feel.Cancel(row, "move")
                    placeRow(row, y)
                end
                if not ease and row.lifting then
                    Feel.Cancel(row, "alpha")
                    row.lifting = nil
                    row:SetAlpha(row.disabled and 0.35 or 1)
                end
                if row.Measure then row.Measure() end
                -- Every row of a card has its line above it, the first one too
                -- (it parts the rows from the title line); a bare card's first
                -- row has none.
                row.line:SetShown(laid > 0 or not (group.bare or untitled))
                y = y + row:GetHeight()
                count = count + 1
                laid = laid + 1
            elseif ease and (was or row.leaving) then
                leaving[#leaving + 1] = row
            else
                if row.leaving or row.lifting then row:SetAlpha(row.disabled and 0.35 or 1) end
                cover(row, false)
                row.lifting = nil
                Feel.Cancel(row, "leave"); Feel.Cancel(row, "move"); Feel.Cancel(row, "alpha")
                row:Hide()
            end
        end
        -- Rows run to the card's bottom edge; Home's untitled card keeps a little room.
        local goal = closed and W.CARD_CLOSED or y + (untitled and 6 or 0)
        card.goalH = goal
        card.count = count   -- W.Chips skips cards with nothing to show
        local from = card:GetHeight()
        local folding = #leaving > 0
        local wait = folding and Feel.HEAD or 0
        card.folding = folding or nil
        if not ease or (math.abs((from or 0) - goal) < 0.5 and #coming == 0 and not folding) then
            Feel.Cancel(card, "height")
            card:SetClipsChildren(false)
            card:SetHeight(goal)
            for _, row in ipairs(card.rows) do
                if row.moveTo then placeRow(row, row.moveTo); row.moveTo = nil end
            end
            return count
        end
        -- Rows hidden now fade out together, then the height closes.
        for _, row in ipairs(leaving) do
            -- Already fading (the page laid out again meanwhile): let it finish.
            if not row.leaving then
                cover(row, true)
                Feel.Cancel(row, "alpha"); Feel.Cancel(row, "move")
                local rest = row.disabled and 0.35 or 1
                row.lifting = nil
                Feel.Run(row, "leave", row:GetAlpha(), 0, M.FAST, "sine", function(a) row:SetAlpha(a) end,
                    function() row:Hide(); row:SetAlpha(rest); cover(row, false) end)
            end
        end
        -- Rows that stay but move glide there, after the fade when folding.
        for _, row in ipairs(card.rows) do
            local to = row.moveTo
            if to then
                row.moveTo = nil
                Feel.Run(row, "move", row.drawnY, to, M.NORMAL, "cubic", function(v) placeRow(row, v) end, nil, wait)
            end
        end
        -- New rows lift in one after another (Feel.Piece's numbers).
        for i, row in ipairs(coming) do
            local delay = Feel.HEAD + math.min(i - 1, Feel.STEPS - 1) * Feel.STEP
            local a0 = row.backFrom or 0
            row.backFrom = nil
            local restY = row.offsetY
            row:SetAlpha(a0)
            placeRow(row, restY + Feel.LIFT)
            row.lifting = true
            Feel.Run(row, "alpha", a0, row.disabled and 0.35 or 1, Feel.PIECE, "sine", function(a) row:SetAlpha(a) end,
                function() row.lifting = nil end, delay)
            Feel.Run(row, "move", restY + Feel.LIFT, restY, Feel.PIECE, "cubic", function(v) placeRow(row, v) end, nil, delay)
        end
        card:SetClipsChildren(true)
        Feel.Run(card, "height", from, goal, M.NORMAL, "cubic", function(v) card:SetHeight(v) end,
            function() card:SetClipsChildren(false) end, wait)
        return count
    end
    -- The title is white, or tan while the card is closed; with ease it blends
    -- across FAST.
    card.titleKey = {}
    function card.PaintTitle(ease)
        local to = card.closed and Style.INK.LABEL or Style.INK.TITLE
        local from = card.titleInk
        card.titleInk = to
        if from == to then return end
        local function done() DUI.Palette.Paint(card.title, "SetTextColor", to) end
        if not ease then
            DUI.Motion.Tween(card.titleKey, 0, 0, 0)
            return done()
        end
        DUI.Motion.Tween(card.titleKey, 0, 1, DUI.Motion.FAST, function(p)
            card.title:SetTextColor(from[1] + (to[1] - from[1]) * p, from[2] + (to[2] - from[2]) * p,
                from[3] + (to[3] - from[3]) * p, 1)
        end, done)
    end
    function card.Refresh()
        for _, row in ipairs(card.rows) do row.Refresh() end
        local sw = card.switchRow
        if sw then
            -- The switch dims with its setting, as its row would.
            card.head.disabled = sw.disabled
            card.switch:SetAlpha(sw.disabled and 0.35 or 1)
        end
    end
    return card
end

-- Pick lists: several alike things (the action bars) as a list card, one row
-- each: a switch in its own cell on the left (the thing on or off) and the
-- rest of the row a button picking it. The picked thing's settings sit in
-- cards beside it, headed by a strip with its name in the accent, the same
-- fill as its row, so the two read as one. Every thing's rows stay in those
-- cards with their real keys, hidden unless picked, so a jump, a search and
-- Reset page reach any of them.
-- spec: { label, desc (the list card), page (its page id), rowDesc, pickHint,
--   onHint, offHint (tooltip lines), choices = { { id, label, on(), setOn(on),
--   note(), cards = { { label, items } } } }, copy = { label, desc, button,
--   buttonDesc, can(id)?, fn(from, to), row (its menu's label), none (shown
--   until one is picked) }? }. A card label only one choice uses shows with it alone.
-- Returns the page's groups: the list, Copy from (under the list), the strip,
-- then one card per label the choices use, in their first order.
W.PICK_CELL = 58          -- the switch's own cell at a row's left
W.PICK_STRIP = 38         -- the picked thing's name strip over its settings
W.PICK_SLIDE = 3          -- how far a row's arrow moves under the mouse
W.PICK_FILL = 0.3         -- the picked row's and the strip's accent, its opacity

function W.PickList(spec)
    local state = { pick = spec.choices[1].id }
    local index, byId = {}, {}
    for i, c in ipairs(spec.choices) do index[c.id], byId[c.id] = i, c end
    local cards, owner = {}, {}
    local function refresh()
        local P = DUI.OptionsPanel
        if P and P.IsShown and P.IsShown() then P.Refresh() end
    end
    -- A pick of another thing: its cards come in from its side, as a tab's do.
    local function pickTo(id)
        if state.pick == id or not byId[id] then return end
        local dir = index[id] > index[state.pick] and 1 or -1
        state.pick, state.from = id, nil
        local P = DUI.OptionsPanel
        if P and P.PickSwap then P.PickSwap(spec.page, cards, dir) else refresh() end
    end
    local list = { label = spec.label, desc = spec.desc, items = {} }
    local groups = { list }

    -- One row of the list.
    local function paint(row, c)
        local b = row.bar
        local on, picked = c.on() == true, state.pick == c.id
        b.switch.SetOn(on)
        b.note:SetText(on and Options.Text(c.note() or "") or L["Hidden"])
        local lit = picked or b.name.hover
        DUI.Palette.Paint(b.label, "SetTextColor", lit and Style.INK.TITLE or (on and Style.INK.TEXT or Style.INK.OFF))
        DUI.Palette.Paint(b.note, "SetTextColor", picked and Style.INK.TEXT or Style.INK.OFF)
        W.Tint(b.arrow, lit and Style.INK.TITLE or Style.INK.LABEL)
        -- Read the accent when painting: the player can change it any time.
        if picked then Style.PaintAccent(b.fill, W.PICK_FILL) end
        DUI.Win.Parts.PickWash(row, b.fill, picked, c.id, nil, b.name)
    end
    local function stop(row, f, item, onA)
        f.padRow, f.page, f.item, f.padA = true, row.page, item, onA
        function f.OnSmartNavSelect()
            f.padOn = true
            if DUI.OptionsPanel and DUI.OptionsPanel.PadAim then DUI.OptionsPanel.PadAim(f) end
            f.Enter()
        end
        function f.OnSmartNavDeselect()
            f.padOn = nil
            f.Leave()
        end
        function f.OnSmartNavClick()
            if f.padA and not row.disabled then f.padA() end
        end
        row.padStops[#row.padStops + 1] = f
        padMarks(f)
    end
    local function build(row, c)
        local b = {}
        row.bar, row.padStops = b, {}
        b.cell = CreateFrame("Button", nil, row)
        b.cell:SetWidth(W.PICK_CELL)
        b.cell:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        b.cell:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
        b.switch = W.Switch(b.cell)
        b.switch:SetPoint("CENTER", b.cell, "CENTER", 0, 0)
        b.divider = row:CreateTexture(nil, "BORDER")
        DUI.Palette.Paint(b.divider, "SetColorTexture", C.line)
        b.divider:SetWidth(1)
        b.divider:SetPoint("TOPRIGHT", b.cell, "TOPRIGHT", 0, 0)
        b.divider:SetPoint("BOTTOMRIGHT", b.cell, "BOTTOMRIGHT", 0, 0)
        b.name = CreateFrame("Button", nil, row)
        b.name:SetPoint("TOPLEFT", b.cell, "TOPRIGHT", 0, 0)
        b.name:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
        b.fill = b.name:CreateTexture(nil, "BACKGROUND", nil, 2)
        b.fill:SetAllPoints(b.name)
        b.fill:SetTexture("Interface\\Buttons\\WHITE8X8")
        b.fill:Hide()
        b.wash = b.name:CreateTexture(nil, "BACKGROUND", nil, 1)
        b.wash:SetAllPoints(b.name)
        b.wash:SetColorTexture(1, 1, 1, 0.05)
        b.wash:Hide()
        b.arrow = W.Icon(b.name, "ui-chevron.png", 10, Style.INK.LABEL)
        b.arrow:SetRotation(math.pi / 2)   -- the art points down
        local function placeArrow(x)
            b.arrowX = x
            b.arrow:ClearAllPoints()
            b.arrow:SetPoint("RIGHT", b.name, "RIGHT", -14 + x, 0)
        end
        placeArrow(0)
        b.note = W.Font(b.name, W.BODY, SIZE.small, Style.INK.OFF, "RIGHT")
        b.note:SetPoint("RIGHT", b.arrow, "LEFT", -10, 0)
        b.note:SetWordWrap(false)
        b.label = W.Font(b.name, W.BODY, SIZE.body, Style.INK.TEXT)
        b.label:SetPoint("LEFT", b.name, "LEFT", 12, 0)
        b.label:SetPoint("RIGHT", b.note, "LEFT", -8, 0)
        b.label:SetJustifyH("LEFT")
        b.label:SetWordWrap(false)
        b.label:SetText(Options.Text(c.label))
        local function slide(on)
            local M = DUI.Motion
            M.Tween(b.arrow, b.arrowX or 0, on and W.PICK_SLIDE or 0, M.FAST, placeArrow)
        end
        function b.name.Enter()
            b.name.hover = true
            b.wash:Show()
            slide(true)
            paint(row, c)
            W.Tooltip(b.name, Options.Text(c.label), Options.Text(spec.pickHint))
        end
        function b.name.Leave()
            if b.name.padOn or b.name:IsMouseOver() then return end
            b.name.hover = nil
            b.wash:Hide()
            slide(false)
            paint(row, c)
            W.HideTooltip()
        end
        b.name:SetScript("OnEnter", b.name.Enter)
        b.name:SetScript("OnLeave", b.name.Leave)
        b.name:SetScript("OnClick", function() pickTo(c.id) end)
        b.name:SetScript("PostClick", function() if DUI.Sound then DUI.Sound.Play("click") end end)
        function b.cell.Enter()
            W.Tooltip(b.cell, Options.Text(c.label), Options.Text(c.on() == true and spec.offHint or spec.onHint))
        end
        function b.cell.Leave()
            if b.cell.padOn or b.cell:IsMouseOver() then return end
            W.HideTooltip()
        end
        b.cell:SetScript("OnEnter", b.cell.Enter)
        b.cell:SetScript("OnLeave", b.cell.Leave)
        -- Off writes only the switch's own setting; on, a thing that was off
        -- also opens its settings.
        local function flip()
            if row.disabled then return end
            local on = c.on() ~= true
            c.setOn(on)
            if on then pickTo(c.id) end
            paint(row, c)
            if b.cell:IsMouseOver() then b.cell.Enter() end
        end
        b.switch:SetScript("OnClick", flip)
        b.cell:SetScript("OnClick", function() b.switch:Click() end)
        -- The switch is the cell's control before the cell is marked, so the
        -- marks skip it: the cell is the one stop.
        b.cell.control = b.switch
        stop(row, b.cell, { type = "toggle", get = function() return c.on() == true end }, function() b.switch:Click() end)
        stop(row, b.name, { type = "custom" }, function() b.name:Click() end)
    end
    for _, c in ipairs(spec.choices) do
        list.items[#list.items + 1] = { type = "custom", choice = c.id, label = c.label, desc = spec.rowDesc,
            search = c.label, fits = true,
            build = function(row) build(row, c) end,
            update = function(row) paint(row, c) end,
            height = function() return W.ROW_HEIGHT end }
    end

    local copy = spec.copy
    if copy then
        local function can(id) return copy.can == nil or copy.can(id) == true end
        groups[#groups + 1] = { label = copy.label, stack = true, items = {
            { type = "dropdown", label = copy.row or copy.label, desc = copy.desc, noSearch = true,
              shownAs = function(v) if v == nil then return copy.none end end,
              choices = function()
                  local v, o = {}, {}
                  for _, c in ipairs(spec.choices) do
                      if c.id ~= state.pick and can(c.id) then v[c.id] = c.label; o[#o + 1] = c.id end
                  end
                  return v, o
              end,
              hidden = function() return not can(state.pick) end,
              get = function() return state.from end,
              set = function(id) state.from = id; refresh() end },   -- enables the Copy button
            { type = "button", label = copy.button, text = "Copy", confirm = true, noSearch = true,
              desc = copy.buttonDesc,
              hidden = function() return not can(state.pick) end,
              disabled = function() return state.from == nil end,
              func = function()
                  if state.from == nil or state.from == state.pick then return end
                  copy.fn(state.from, state.pick)
                  state.from = nil
              end },
        } }
    end

    -- The strip: the picked thing's name in the accent, over its first card.
    local strip = { label = "", bare = true, items = {
        { type = "custom", label = "", fits = true,
          build = function(row)
              local s = {}
              row.strip = s
              s.fill = row:CreateTexture(nil, "BACKGROUND", nil, 2)
              s.fill:SetAllPoints(row)
              s.fill:SetTexture("Interface\\Buttons\\WHITE8X8")
              s.text = W.Font(row, W.BODY, SIZE.head, Style.INK.TITLE)
              s.text:SetPoint("LEFT", row, "LEFT", W.PAD, 0)
              s.text:SetPoint("RIGHT", row, "RIGHT", -W.PAD, 0)
              s.text:SetJustifyH("LEFT")
              s.text:SetWordWrap(false)
          end,
          update = function(row)
              row.strip.text:SetText(Options.Text(byId[state.pick].label))
              Style.PaintAccent(row.strip.fill, W.PICK_FILL)
          end,
          height = function() return W.PICK_STRIP end },
    } }
    groups[#groups + 1] = strip

    -- The settings' cards: one per label, every thing's rows in it.
    local byLabel = {}
    for _, c in ipairs(spec.choices) do
        for _, card in ipairs(c.cards) do
            local g = byLabel[card.label]
            if not g then
                g = { label = card.label, desc = card.desc, stack = card.stack, items = {} }
                byLabel[card.label] = g
                cards[#cards + 1] = g
            end
            for _, item in ipairs(card.items) do
                local own = item.hidden
                -- Keep the original hidden() as baseHidden: the Fade page copies
                -- these rows, and search finds them by it.
                item.inPick, item.baseHidden, item.pickSearch, item.pickLabel = true, own, true, c.label
                item.hidden = function(get) return state.pick ~= c.id or (own ~= nil and own(get) == true) end
                if item.key then owner[item.key] = c.id end
                for _, also in ipairs(item.alsoKeys or {}) do owner[also] = c.id end
                g.items[#g.items + 1] = item
            end
        end
    end
    if cards[1] then cards[1].stack = true end
    cards[#cards + 1] = strip   -- comes in with them on a pick
    for _, g in ipairs(cards) do if g ~= strip then groups[#groups + 1] = g end end

    -- Selects the thing a key belongs to and returns true, else does nothing.
    local function reveal(key)
        local id = owner[key]
        if id == nil then return false end
        if state.pick ~= id then state.pick = id; state.from = nil end
        return true
    end
    local function picked() return state.pick end
    for _, g in ipairs(groups) do g.reveal, g.Picked = reveal, picked end
    return groups
end

-- Pages: cards in columns

-- Number of columns for a page (or the search results) this wide: as many of
-- W.COLUMN_MIN as fit, with no upper limit, so a wide window shows more at once.
function W.Columns(width)
    return math.max(1, math.floor((width + W.CARD_GAP) / (W.COLUMN_MIN + W.CARD_GAP)))
end

-- How wide each of those columns is: they share the width equally, one alone
-- at most W.COLUMN_MAX. Returns the width and the count.
function W.ColumnWidth(width)
    local n = W.Columns(width)
    return math.min(W.COLUMN_MAX, (width - (n - 1) * W.CARD_GAP) / n), n
end

-- A card takes the page's whole width, past a column, when it shows a
-- module's own content or a color pair, or when its group sets wide = true.
-- With a page given, currently hidden rows don't count, so a Custom color pair
-- that only shows once Custom is picked leaves its card at the cap.
-- A custom row that stretches to any width (item.fits) leaves its card capped.
function W.IsWide(group, page)
    if group.wide then return true end
    for _, item in ipairs(group.items) do
        if ((item.type == "custom" and not item.fits) or item.type == "gradient")
            and not (page and Options.IsHidden(page, item)) then return true end
    end
    return false
end

-- A page's cards are made a tab at a time, the first time that tab shows:
-- Unit frames' Party page holds over 2000 frames across its tabs, a long
-- freeze when they were all made on the first click. p.cards holds the cards
-- made so far, in page order. home(), when given, is where to make them
-- (Panel.PageHome: off the window in controller mode); p.onBuilt(p) runs after
-- a later tab's cards are made there and the page is back.
function W.Page(parent, page, width, home)
    local p = CreateFrame("Frame", nil, parent)
    p:SetWidth(width)
    p.page = page
    p.cards = {}
    -- Tabs on long pages: a card's tab is its group's, else the previous card's.
    -- p.tabs lists them in order, nil on pages without tabs. Cards before the
    -- first named one go on the first tab.
    local slots = {}
    local tab, first
    for i, group in ipairs(page.groups) do
        if group.tab then tab = group.tab; first = first or tab end
        slots[i] = { group = group, tab = tab }
    end
    if first then
        p.tabs = {}
        local seen = {}
        for _, s in ipairs(slots) do
            s.tab = s.tab or first
            if not seen[s.tab] then seen[s.tab] = true; p.tabs[#p.tabs + 1] = s.tab end
        end
        p.tab = p.tabs[1]
    end
    local built = {}
    -- Makes the cards of tab name (every card on a page without tabs) unless
    -- made before. Returns how many were made.
    function p.Build(name)
        local key = p.tabs and name or true
        if key == nil or built[key] then return 0 end
        built[key] = true
        -- The first tab is made with the page, already off the window.
        local later = p.made == true
        p.made = true
        local at = later and home and home()
        local was = p:GetParent()
        local away = at and at ~= was
        if away then p:SetParent(at) end
        local n = 0
        for _, s in ipairs(slots) do
            if not s.card and (not p.tabs or s.tab == name) then
                local card = W.Card(p, page, s.group)
                card.tab = s.tab
                -- Out of view until p.Layout places it, and read then, with
                -- the settings as they are at that moment.
                card:Hide()
                card.stale = true
                s.card = card
                n = n + 1
            end
        end
        for i = #p.cards, 1, -1 do p.cards[i] = nil end
        for _, s in ipairs(slots) do
            if s.card then p.cards[#p.cards + 1] = s.card end
        end
        if away then
            p:SetParent(was)
            if p.onBuilt then p.onBuilt(p) end
        end
        return n
    end
    function p.Built(name) return built[p.tabs and name or true] == true end
    p.Build(p.tab)
    -- The visible tab, on pages with tabs. Its cards are made the first time.
    function p.SetTab(name)
        if not p.tabs then return end
        p.tab = name
        p.Build(name)
    end
    -- Only these cards ({ [card] = true }, Design mode's selection), or nil.
    function p.SetFilter(set) p.filter = set end
    -- Whether a tab has a setting to show now, its cards made or not.
    function p.TabHas(name)
        for _, s in ipairs(slots) do
            if s.tab == name then
                if s.card and s.card.count ~= nil then
                    if s.card.count > 0 then return true end
                else
                    for _, item in ipairs(s.group.items) do
                        if not Options.IsHidden(page, item) then return true end
                    end
                end
            end
        end
        return false
    end

    -- Whether a card has a visible row right now, before layout.
    local function shows(card, query)
        for _, row in ipairs(card.rows) do
            if not row.item.drawnBy and not Options.IsHidden(page, row.item)
                and Options.Matches(card.group, row.item, query) then
                return true
            end
        end
        return false
    end

    -- Places the cards in page order, each into the shortest column so far (the
    -- leftmost on a tie), right under that column's last card. A wide card goes
    -- under the tallest column across the whole width, and the columns start
    -- again under it. A row hiding only moves the cards under it in its column.
    -- Cards are anchored before their rows are laid out so wrapped text knows
    -- its width. Returns the number of visible rows.
    -- The first layout after the page shows lands at once.
    p:HookScript("OnHide", function() p.laidFor = nil end)
    function p.Layout(query)
        local width = p:GetWidth()
        if type(width) ~= "number" or width <= 0 then width = W.COLUMN_MIN end
        -- Eased only when what's asked for is the same as last time (a setting
        -- flipped on the page in view); a search, another tab, the Design filter,
        -- a new width or the first layout land at once.
        local Feel = DUI.Win.Feel
        local was = p.laidFor
        local ease = was ~= nil and p:IsVisible() and (query or "") == "" and was.query == (query or "")
            and was.tab == p.tab and was.filter == p.filter and was.width == width
        p.laidFor = { query = query or "", tab = p.tab, filter = p.filter, width = width }
        local colW, n = W.ColumnWidth(width)
        local heights = {}
        for c = 1, n do heights[c] = 0 end
        local function tallest()
            local m = 0
            for c = 1, n do m = math.max(m, heights[c]) end
            return m
        end
        local total = 0
        -- The column of the card placed last: a card with group.stack goes
        -- right under it (a pick list's strip and the first card it heads).
        local lastCol
        -- A card folding above holds the cards below it in its column until
        -- its rows have faded; a wide card waits for any fold above it.
        local folding = {}
        for _, card in ipairs(p.cards) do
            card.wide = W.IsWide(card.group, page)
            -- Design mode's filter shows its cards on any tab.
            local onTab = p.tab == nil or p.filter ~= nil or card.tab == p.tab
            local placed = onTab and (p.filter == nil or p.filter[card] == true) and shows(card, query)
            -- Where it is drawn now (mid-glide too), for the glide to its new spot.
            local shownBefore = card:IsShown()
            local dx0, dy0 = Feel.Stop(card)
            local fromX, fromY = (card.offsetX or 0) - dx0, (card.offsetY or 0) - dy0
            card:ClearAllPoints()
            if placed then
                if card.stale then
                    card.stale = nil
                    card.Refresh()
                end
                local x, y, col = 0, tallest(), nil
                if not card.wide then
                    -- A setting flipped on the page in view keeps every card in
                    -- its column, so only the cards under a change move.
                    col = ease and shownBefore and card.column and card.column <= n and card.column or nil
                    if not col and card.group.stack and lastCol then col = lastCol end
                    if not col then
                        col = 1
                        for c = 2, n do
                            if heights[c] < heights[col] then col = c end
                        end
                    end
                    x, y = (col - 1) * (colW + W.CARD_GAP), heights[col]
                end
                card:SetWidth(card.wide and width or colW)
                card:SetPoint("TOPLEFT", p, "TOPLEFT", x, -y)
                card.offsetX, card.offsetY, card.column = x, y, col   -- (Panel.JumpTo)
                local rows = card.Layout(query, ease)
                card:SetShown(rows > 0)
                if rows > 0 then
                    local held = false
                    if col then held = folding[col] else for c = 1, n do held = held or folding[c] end end
                    if ease and shownBefore and (math.abs(fromX - x) > 0.5 or math.abs(fromY - y) > 0.5) then
                        Feel.Glide(card, fromX - x, y - fromY, DUI.Motion.NORMAL, held and Feel.HEAD or 0)
                    end
                    total = total + rows
                    lastCol = col
                    local below = y + (card.goalH or card:GetHeight()) + W.CARD_GAP
                    if col then
                        heights[col] = below
                        if card.folding then folding[col] = true end
                    else
                        for c = 1, n do
                            heights[c] = below
                            if card.folding then folding[c] = true end
                        end
                    end
                end
            else
                card.Layout(query)   -- keeps card.count
                card:Hide()
            end
        end
        p:SetHeight(math.max(1, tallest()))
        return total
    end
    -- Re-reads the cards in view: the tab's, or Design mode's. The others are
    -- marked stale and read when p.Layout next places them, so a tab picked
    -- later never shows old values.
    function p.Refresh()
        for _, card in ipairs(p.cards) do
            if p.tab == nil or p.filter ~= nil or card.tab == p.tab then
                card.stale = nil
                card.Refresh()
            else
                card.stale = true
            end
        end
    end
    local function holds(item, key)
        if item.key == key then return true end
        for _, also in ipairs(item.alsoKeys or {}) do
            if also == key then return true end
        end
        return false
    end
    -- The card and row holding a setting, visible or not (nil if not on this
    -- page). A setting on a tab not made yet makes that tab's cards.
    function p.Find(key)
        for _, card in ipairs(p.cards) do
            for _, row in ipairs(card.rows) do
                if holds(row.item, key) then return card, row end
            end
        end
        for _, s in ipairs(slots) do
            if not s.card then
                for _, item in ipairs(s.group.items) do
                    if holds(item, key) then
                        p.Build(s.tab)
                        -- Laid out once, so a row hidden by a setting reads hidden
                        -- before the page next lays out.
                        s.card.Layout("")
                        for _, row in ipairs(s.card.rows) do
                            if row.item == item then return s.card, row end
                        end
                    end
                end
            end
        end
    end
    return p
end

-- Tags and value tiles: small read-only facts on a card (the rich tooltips).
-- Neither takes clicks. font: a font slot (Media.RegisterSlot) the text follows,
-- or nil for the Appearance font.

W.TAG_H, W.TAG_PAD, W.TAG_SLANT = 18, 9, 4
W.TAG_LINE_GAP = 2 -- between the two lines of a tag too long for one
W.TAG_FILL = { 1, 1, 1 }
W.TAG_UNKNOWN = 60 -- room for a word that can't be measured, with no list of what it may be

-- A tag: a short fact in small capitals inside a slanted outline, its text in
-- the color of what it means (a class, a quality, a school; LABEL for a plain
-- fact). t.Set(text, color, edge, among) fills it and fits its width; edge tints
-- its outline (nil puts the plain one back, as tags are reused). A secret word
-- can't be measured: among lists the words it can be, and the box fits the widest.
function W.Tag(parent, font)
    local t = CreateFrame("Frame", nil, parent)
    t:SetHeight(W.TAG_H)
    t:EnableMouse(false)
    Style.Shell(t, { borderPx = 1, flat = true, noBevel = true, cornerPx = 0, shadowPx = 0, shadowAlpha = 0,
        borderColor = Style.BAND_LIT, bgColor = W.TAG_FILL, bgAlpha = 0.04 })
    -- Top-left and bottom-right corners cut: a parallelogram.
    Style.Slant(t, "both", W.TAG_SLANT, nil, "left")
    -- Small, not tiny: in a tooltip's card at its scale, tiny was hard to read.
    t.text = Style.Text(t, SIZE.small, "CENTER", font)
    t.text:SetPoint("CENTER", t, "CENTER", 0, 0)
    t.text:SetWordWrap(false)
    -- A tag that once sat on a tooltip with secret words passes that on to the
    -- text hanging in it, whose width then reads secret for good: every later
    -- word got the same box and ran out of it. Letting go of the anchor clears
    -- it, so the text is measured loose and put back in the middle after.
    local function loose() t.text:ClearAllPoints() end
    local function seat() t.text:SetPoint("CENTER", t, "CENTER", 0, 0) end
    local ruler
    local function widest(words)
        local best = 0
        for _, word in ipairs(words or {}) do
            if not ruler then
                -- Hangs on nothing, so its width never turns secret.
                ruler = Style.Text(t, SIZE.small, "CENTER", font)
                ruler:Hide()
            end
            ruler:SetText(word)
            local w = ruler:GetStringWidth()
            if type(w) == "number" and not DUI.IsSecret(w) then best = math.max(best, w) end
        end
        return best > 0 and best or W.TAG_UNKNOWN
    end
    function t.Set(text, color, edge, among)
        t.among = among
        -- Pooled on the tooltip card: a mob's secret creature type left the
        -- text unmeasurable, and every later tag came out the same width.
        -- Clearing it also drops the text's anchor: FitWidth puts it back.
        Style.ClearSecret(t.text)
        t.text:SetText(Style.Upper(text or ""))
        local c = color or Style.INK.LABEL
        DUI.Palette.Paint(t.text, "SetTextColor", c, 1)
        local s = Style.GetShell(t)
        if s then Style.SetShellColors(s, edge or Style.BAND_LIT) end
        t.FitWidth()
    end
    -- max: the most room it may take; a longer word is cut there with "...".
    function t.FitWidth(max)
        loose()
        t.text:SetWidth(0)
        t.text:SetWordWrap(false)
        t:SetHeight(W.TAG_H)
        local w = t.text:GetStringWidth()
        if type(w) ~= "number" or DUI.IsSecret(w) then w = widest(t.among) end
        if max and w > max - 2 * W.TAG_PAD then
            w = math.max(1, max - 2 * W.TAG_PAD)
            t.text:SetWidth(w)
        end
        seat()
        t:SetWidth(math.floor(w + 2 * W.TAG_PAD + 0.5))
        return t:GetWidth()
    end
    -- Words longer than the room they have (a long title in German) wrap onto
    -- a second line inside the tag, which grows taller, instead of running past
    -- the card's edge. Returns its height.
    function t.FitTo(most)
        if t:GetWidth() <= most then return t:GetHeight() end
        local inner = math.max(1, most - 2 * W.TAG_PAD)
        loose()
        t.text:SetWidth(inner)
        t.text:SetWordWrap(true)
        t.text:SetMaxLines(2)
        t.text:SetSpacing(W.TAG_LINE_GAP)
        t:SetWidth(most)
        local h = t.text:GetStringHeight()
        local one = SIZE.small + 3
        if type(h) ~= "number" or DUI.IsSecret(h) or h <= 0 then h = 2 * one + W.TAG_LINE_GAP end
        seat()
        t:SetHeight(math.floor(W.TAG_H - one + h + 0.5))
        return t:GetHeight()
    end
    return t
end

-- A showpiece's one big action (the 2.0 welcome's Let's go): slanted like the
-- tags, its outline the Daylight gradient, a soft gradient fill that brightens
-- on hover and dips on press, the words with a chevron after them. b.Shine()
-- runs a light across it once (as it shows). Click sound built in.
W.HERO_H, W.HERO_SLANT, W.HERO_PAD = 44, 14, 34
W.HERO_FILL, W.HERO_HOVER, W.HERO_DOWN = 0.22, 0.42, 0.12
W.HERO_SHINE = 0.3
function W.HeroButton(parent, text, h)
    local M = DUI.Motion
    local b = CreateFrame("Button", nil, parent)
    h = h or W.HERO_H
    b:SetHeight(h)
    local s = Style.Shell(b, { borderPx = 2, flat = true, noBevel = true, cornerPx = 0, bgAlpha = 0.9 })
    b.fill = b:CreateTexture(nil, "ARTWORK")
    b.fill:SetTexture(WHITE)
    b.fill:SetAllPoints(b)
    b.shine = b:CreateTexture(nil, "OVERLAY")
    b.shine:SetTexture(WHITE)
    b.shine:SetBlendMode("ADD")
    b.shine:SetHeight(h)
    b.shine:Hide()
    -- The clips go on before the slant: its layout is what cuts them to the
    -- angled ends. Their masks hang on the button's edges, so a new width
    -- carries them along, as on the tags.
    Style.Clip(b, b.fill, "inner")
    Style.Clip(b, b.shine, "inner")
    Style.Slant(b, "both", W.HERO_SLANT, nil, "left")
    b.text = W.Font(b, W.TITLE, SIZE.head, C.value, "CENTER")
    b.chevron = W.Icon(b, "ui-chevron.png", 12, C.value, "OVERLAY")
    b.chevron:SetRotation(math.pi / 2)   -- the art points down: turned to point on
    function b.SetLabel(words)
        b.text:SetText(words or "")
        local w = b.text:GetStringWidth()
        if type(w) ~= "number" then w = 80 end
        b.text:ClearAllPoints()
        b.text:SetPoint("CENTER", b, "CENTER", -10, 0)
        b.chevron:ClearAllPoints()
        b.chevron:SetPoint("LEFT", b.text, "RIGHT", 10, 0)
        if (b:GetWidth() or 0) < w + 2 * W.HERO_PAD then b:SetWidth(math.ceil(w) + 2 * W.HERO_PAD + 22) end
    end
    local level = W.HERO_FILL
    local function fill(v)
        level = v
        W.TintDaylight(b.fill, v)
    end
    local function paint()
        local a, z = Style.BRAND_SHAPE[1], Style.BRAND_SHAPE[2]
        Style.SetShellColors(s, z, nil, { a, z })
        fill(level)
    end
    local function to(v) M.Tween(b.fill, level, v, M.FAST, fill) end
    b:SetScript("OnEnter", function() to(W.HERO_HOVER) end)
    b:SetScript("OnLeave", function() to(W.HERO_FILL) end)
    b:SetScript("OnMouseDown", function() to(W.HERO_DOWN) end)
    b:SetScript("OnMouseUp", function() to(b:IsMouseOver() and W.HERO_HOVER or W.HERO_FILL) end)
    b:HookScript("OnClick", function() if DUI.Sound then DUI.Sound.Play("click") end end)
    function b.Shine()
        M.Sweep(b.shine, b, { width = h * 1.4, alpha = W.HERO_SHINE, dur = M.SLOW * 2, key = b.shine,
            color = Style.BRAND_SHAPE[2] })
    end
    b:HookScript("OnShow", paint)
    paint()
    b.SetLabel(text)
    return b
end

W.TILE_H, W.TILE_CUT, W.TILE_PAD = 40, 5, 8
W.TILE_ROOM = 1.08

-- A value tile: a value over its caption (CAST, COST, RANGE), in a faint box
-- with its bottom-right corner cut. t.Set(value, caption, color); color is the
-- value's (white when nil).
function W.Tile(parent, font)
    local t = CreateFrame("Frame", nil, parent)
    t:SetHeight(W.TILE_H)
    t:EnableMouse(false)
    Style.Shell(t, { borderPx = 1, flat = true, noBevel = true, cornerPx = 0, shadowPx = 0, shadowAlpha = 0,
        borderColor = Style.BAND_LIT, bgColor = W.TAG_FILL, bgAlpha = 0.035 })
    Style.CutShell(t, W.TILE_CUT)
    t.value = Style.Text(t, SIZE.body, "LEFT", font)
    t.value:SetPoint("TOPLEFT", t, "TOPLEFT", W.TILE_PAD, -7)
    t.value:SetPoint("TOPRIGHT", t, "TOPRIGHT", -W.TILE_PAD, -7)
    t.value:SetWordWrap(false)
    t.caption = Style.Text(t, SIZE.tiny, "LEFT", font)
    t.caption:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", W.TILE_PAD, 6)
    t.caption:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -W.TILE_PAD, 6)
    t.caption:SetWordWrap(false)
    -- What the words need across: read from the shown texts it comes back cut to
    -- the tile's width, so each has an unseen twin. The twins hang on nothing:
    -- on a tooltip with secret words the tile would make their width secret too.
    t.valueRuler = Style.Text(t, SIZE.body, "LEFT", font)
    t.valueRuler:SetWordWrap(false)
    t.valueRuler:SetAlpha(0)
    t.captionRuler = Style.Text(t, SIZE.tiny, "LEFT", font)
    t.captionRuler:SetWordWrap(false)
    t.captionRuler:SetAlpha(0)
    function t.Need()
        local a, b = t.valueRuler:GetStringWidth(), t.captionRuler:GetStringWidth()
        if type(a) ~= "number" or DUI.IsSecret(a) then a = 0 end
        if type(b) ~= "number" or DUI.IsSecret(b) then b = 0 end
        -- The game draws a line a few percent wider than it measures (its letters
        -- are placed on whole pixels), so the measure gets a little room.
        return math.max(a, b) * W.TILE_ROOM + 2 * W.TILE_PAD
    end
    function t.Set(value, caption, color)
        t.valueRuler:SetText(value or "")
        t.captionRuler:SetText(Style.Upper(caption or ""))
        t.value:SetText(value or "")
        local c = color or Style.INK.VALUE
        DUI.Palette.Paint(t.value, "SetTextColor", c, 1)
        t.caption:SetText(Style.Upper(caption or ""))
        Style.InkText(t.caption, "LABEL")
    end
    return t
end

-- Chips: a page's cards by name, "All" first, the visible one lit

W.CHIP_HEIGHT, W.CHIP_GAP, W.CHIP_PAD, W.CHIP_DOT = 24, 6, 11, 7

-- The standard chip (page cards here, spellbook sections): a small rounded
-- pill whose outline eases to the accent on hover and fills with it when
-- picked (b.SetOn). Click sound built in. Caller sets OnClick, b.FitWidth
-- sizes it.
local chips = setmetatable({}, { __mode = "k" })
DUI.On("StyleChanged", function()
    for b in pairs(chips) do if b:IsVisible() then b.Paint() end end
end)

function W.Chip(parent, text)
    local b = CreateFrame("Button", nil, parent)
    chips[b] = true
    b:SetHeight(W.CHIP_HEIGHT)
    b.base = W.Round(b, "BACKGROUND")
    b.base:SetAllPoints(b)
    W.Tint(b.base, C.card)
    b.bg = W.Round(b, "BACKGROUND", 1)   -- the accent fill, eased in by SetOn
    b.bg:SetAllPoints(b)
    b.edge = W.Round(b, "BORDER", 0, true)
    b.edge:SetAllPoints(b)
    W.Tint(b.edge, C.cardEdge)
    b.lit = W.Round(b, "BORDER", 1, true)
    b.lit:SetAllPoints(b)
    b.text = W.Font(b, W.BODY, SIZE.small, C.dim, "CENTER")
    b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.text:SetText(text or "")
    b.glow = 0
    b.fill = 0   -- 0 off .. 1 on: the accent fill over the card color
    b.fillKey = {}
    -- Fades go through the tint's alpha, never SetAlpha: in game a texture's
    -- SetAlpha replaces its tint alpha, and an off chip stayed filled.
    function b.Paint()
        local f = b.fill
        W.Tint(b.base, C.card)
        Style.PaintAccent(b.lit, b.glow * (1 - f))
        Style.PaintAccent(b.bg, 0.9 * f)
        W.Tint(b.edge, C.cardEdge, (C.cardEdge[4] or 1) * (1 - f))
        if f > 0.5 then
            W.TextColor(b.text, W.OnAccent())
        elseif b.ink then
            -- A chip that stands for something with its own color (a roll's pick).
            W.TextColor(b.text, b.ink)
        else
            W.TextColor(b.text, b.glow > 0.5 and C.text or C.dim)
        end
    end
    -- The colors can change while it is hidden.
    b:HookScript("OnShow", function() b.Paint() end)
    local function ease(to)
        local M = DUI.Motion
        if M then
            M.Tween(b.lit, b.glow, to, M.FAST, function(v) b.glow = v; b.Paint() end)
        else
            b.glow = to
            b.Paint()
        end
    end
    -- Picked or unpicked while visible: the fill floods in or drains FAST.
    function b.SetOn(on)
        b.on = on and true or nil
        local goal = b.on and 1 or 0
        local M = DUI.Motion
        if b:IsVisible() and M then
            M.Tween(b.fillKey, b.fill, goal, M.FAST, function(v) b.fill = v; b.Paint() end)
        else
            if M then M.Tween(b.fillKey, 0, 0, 0) end
            b.fill = goal
            b.Paint()
        end
    end
    function b.FitWidth()
        local tw = b.text:GetStringWidth()
        if type(tw) ~= "number" or tw <= 0 then tw = 7 * #(b.text:GetText() or "") end
        b:SetWidth(math.floor(tw + 2 * W.CHIP_PAD + 0.5))
    end
    -- Something new behind this chip (a chat channel with unread lines): the
    -- accent dot of a list line's icon, at the chip's top right.
    function b.SetDot(on)
        if not b.dot and not on then return end
        if not b.dot then
            b.dot = b:CreateTexture(nil, "OVERLAY")
            b.dot:SetTexture(DUI.MEDIA .. "shape-circle.png")
            b.dot:SetSize(W.CHIP_DOT, W.CHIP_DOT)
            b.dot:SetPoint("CENTER", b, "TOPRIGHT", -4, -4)
        end
        Style.PaintAccent(b.dot, 1)
        if DUI.Motion and b:IsVisible() and (b.dot:IsShown() ~= (on == true)) then
            if on then b.dot:SetAlpha(0); b.dot:Show() end
            DUI.Motion.Tween(b.dot, on and 0 or 1, on and 1 or 0, DUI.Motion.FAST, function(a) b.dot:SetAlpha(a) end,
                function() if not on then b.dot:Hide() end end)
        else
            b.dot:SetAlpha(1)
            b.dot:SetShown(on == true)
        end
    end
    b:SetScript("OnEnter", function() ease(1) end)
    b:SetScript("OnLeave", function() ease(0) end)
    b:SetScript("OnHide", function()
        b.glow = 0
        if DUI.Motion then DUI.Motion.Tween(b.fillKey, 0, 0, 0) end
        b.fill = b.on and 1 or 0
        b.Paint()
    end)
    b:SetScript("PostClick", function() if DUI.Sound then DUI.Sound.Play("click") end end)
    b.Paint()
    return b
end

-- Chips on parent. chips.Set(cards, focus) makes "All" plus one chip per
-- titled card and lights the focused one (nil means All). chips.count is how
-- many cards got one. chips.Layout(width) wraps them onto more lines and
-- returns the height. Clicking calls onPick(card), or onPick(nil) for All.
function W.Chips(parent, onPick)
    local chips = CreateFrame("Frame", nil, parent)
    chips.buttons = {}
    chips.count = 0
    local list = {}
    function chips.Set(cards, focus)
        list = { false }
        for _, card in ipairs(cards) do
            if not card.group.bare and (card.group.label or "") ~= "" and card.count ~= 0 then
                list[#list + 1] = card
            end
        end
        for i, entry in ipairs(list) do
            local b = chips.buttons[i]
            if not b then
                b = W.Chip(chips)
                b:SetScript("OnClick", function(self) onPick(self.card) end)   -- once: it reads self.card
                chips.buttons[i] = b
            end
            b.card = entry or nil
            b.text:SetText(entry and Options.Text(entry.group.label) or ALL or L["All"])
            b.SetOn(b.card == focus)
            b:Show()
        end
        for i = #list + 1, #chips.buttons do chips.buttons[i]:Hide() end
        chips.count = #list - 1
    end
    function chips.Layout(width)
        local x, y = 0, 0
        for i = 1, #list do
            local b = chips.buttons[i]
            b.FitWidth()
            local w = b:GetWidth()
            if x > 0 and x + w > width then x, y = 0, y + W.CHIP_HEIGHT + W.CHIP_GAP end
            b:SetWidth(w)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", chips, "TOPLEFT", x, -y)
            x = x + w + W.CHIP_GAP
        end
        local h = y + W.CHIP_HEIGHT
        chips:SetSize(width, h)
        return h
    end
    return chips
end

-- The options window's own pieces: a page's slanted tabs, the More line that
-- closes a card, and a module's on/off dot in the rail. Each reads the accent
-- when it paints and repaints on a General change through one shared list.
W.SLANT_TAB_H, W.SLANT_TAB_SLANT, W.SLANT_TAB_PAD, W.SLANT_TAB_GAP = 28, 8, 16, 2
W.SLANT_TAB_PLAIN = {}
W.SLANT_TAB_OFF_FILL, W.SLANT_TAB_OFF_TEXT = 0.6, 0.65   -- an off tab's fill and text opacity
W.MORE_H, W.MORE_PAD, W.MORE_GAP = 30, 14, 8
W.MORE_WASH = 0.04   -- the white wash under the mouse
W.DOT, W.DOT_BIG, W.DOT_HIT = 7, 9, 20
W.DOT_HALO, W.DOT_HALO_ALPHA = 3, 0.22   -- the soft accent ring around a hovered dot

do
    local M = DUI.Motion
    local INK = Style.INK
    local mixFill, mixLo, mixHi, mixText = { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 }

    local painted = setmetatable({}, { __mode = "k" })
    DUI.On("StyleChanged", function()
        for f in pairs(painted) do f.Paint() end
    end)

    -- 0 to 1 over FAST from wherever it is, snapping with motion off.
    local function ease(f, key, field, to)
        M.Tween(f[key], f[field] or 0, to, M.FAST, function(v) f[field] = v; f.Paint() end)
    end

    local function playClick() if DUI.Sound then DUI.Sound.Play("click") end end

    -- A slanted page tab, cut like the tags and the header's plaque: one fill
    -- texture clipped to the angled ends (two masks, no shell). t.Pick(on,
    -- animate) fills it with the accent, t.SetOff(on) dims it and blocks clicks,
    -- t.FitWidth() sizes it to its words. The caller places it and sets OnClick.
    -- opts: height, slant, side ("left" or "right": only that end is slanted, for
    -- the last and first tab of a row that fills its column), wash (an off tab is
    -- this much white over the window instead of a card).
    function W.SlantTab(parent, text, opts)
        opts = opts or W.SLANT_TAB_PLAIN
        local side, slant, wash = opts.side or "both", opts.slant or W.SLANT_TAB_SLANT, opts.wash
        local t = CreateFrame("Button", nil, parent)
        t:SetSize(2 * W.SLANT_TAB_PAD, opts.height or W.SLANT_TAB_H)
        t.bg = t:CreateTexture(nil, "BACKGROUND")
        t.bg:SetTexture(WHITE)
        t.bg:SetAllPoints(t)
        Style.Clip(t, t.bg, "outer")
        if wash then
            t.wash = t:CreateTexture(nil, "BACKGROUND", nil, -1)
            t.wash:SetTexture(WHITE)
            t.wash:SetAllPoints(t)
            Style.Clip(t, t.wash, "outer")
        end
        Style.Slant(t, side, slant, nil, side ~= "right" and "left" or nil)
        t.text = W.Font(t, W.BODY, SIZE.body, INK.LABEL, "CENTER")
        -- A straight end leaves more room on its side: the words sit in the middle of what shows.
        t.text:SetPoint("CENTER", t, "CENTER", side == "right" and -slant / 4 or side == "left" and slant / 4 or 0, 0)
        t.text:SetText(text or "")
        t.glow, t.lit = 0, 0   -- hover, then the accent fill, each 0 to 1
        t.glowKey, t.litKey = {}, {}
        function t.Paint()
            if t.off then
                W.Tint(t.bg, C.card, W.SLANT_TAB_OFF_FILL)
                Style.InkText(t.text, "OFF", W.SLANT_TAB_OFF_TEXT)
                return
            end
            local glow, lit = t.glow, t.lit
            local base = mix(mixFill, C.card, C.control, glow)
            if wash then
                W.Tint(t.wash, WHITE_RGB, wash * (1 + glow))
                Style.PaintAccent(t.bg, lit)
            elseif lit >= 1 then Style.PaintAccent(t.bg, 1)
            elseif lit > 0 then
                local lo, hi = Style.AccentPair()
                if lo and t.bg.SetGradient and CreateColor then
                    mix(mixLo, base, lo, lit)
                    mix(mixHi, base, hi, lit)
                    t.bg:SetVertexColor(1, 1, 1, 1)
                    Style.Gradient(t.bg, "HORIZONTAL", mixLo[1], mixLo[2], mixLo[3], 1, mixHi[1], mixHi[2], mixHi[3], 1)
                else
                    local r, g, b = Style.Accent()
                    mixLo[1], mixLo[2], mixLo[3] = r, g, b
                    mix(mixLo, base, mixLo, lit)
                    t.bg:SetVertexColor(mixLo[1], mixLo[2], mixLo[3], 1)
                end
            elseif glow <= 0 then W.Tint(t.bg, C.card)
            elseif glow >= 1 then W.Tint(t.bg, C.control)
            else t.bg:SetVertexColor(base[1], base[2], base[3], 1) end
            -- Dark words on a light accent, light on a dark one, as on a picked chip.
            if lit >= 1 then W.TextColor(t.text, W.OnAccent())
            elseif lit <= 0 and glow <= 0 then Style.InkText(t.text, "LABEL")
            elseif lit <= 0 and glow >= 1 then Style.InkText(t.text, "VALUE")
            else
                local c = mix(mixText, mix(mixHi, INK.LABEL, INK.VALUE, glow), W.OnAccent(), lit)
                t.text:SetTextColor(c[1], c[2], c[3], 1)
            end
        end
        local function hover(on)
            if t.off then return end
            ease(t, "glowKey", "glow", on and 1 or 0)
        end
        -- animate: a player's click, the fill eases in FAST; a refill lands at once.
        function t.Pick(on, animate)
            t.picked = on and true or nil
            local to = on and 1 or 0
            if animate and t:IsVisible() then ease(t, "litKey", "lit", to)
            else
                M.Tween(t.litKey, to, to, 0)
                t.lit = to
                t.Paint()
            end
        end
        function t.SetOff(off)
            t.off = off and true or nil
            t:SetEnabled(not off)
            if off then
                M.Tween(t.glowKey, 0, 0, 0)
                t.glow = 0
            end
            t.Paint()
        end
        function t.FitWidth()
            local w = t.text:GetStringWidth()
            if type(w) ~= "number" or DUI.IsSecret(w) then w = 40 end
            t:SetWidth(math.ceil(w) + 2 * W.SLANT_TAB_PAD)
        end
        t:SetScript("OnEnter", function() hover(true) end)
        t:SetScript("OnLeave", function() hover(false) end)
        t:SetScript("OnHide", function()
            M.Tween(t.glowKey, 0, 0, 0)
            t.glow = 0
            t.Paint()
        end)
        t:SetScript("PreClick", function() t.fresh = not t.picked end)
        t:SetScript("PostClick", function() if t.fresh then playClick() end end)
        -- On a controller the D-pad landing here lights it as a hover, A clicks it.
        t.OnSmartNavSelect = function() hover(true) end
        t.OnSmartNavDeselect = function() hover(false) end
        t.OnSmartNavClick = function() if not t.off then t:Click() end end
        painted[t] = true
        t.Paint()
        return t
    end

    -- The last line of a card with rows tucked away: "More: a, b" naming them
    -- shortest first, as many whole names as fit, the count at the right. A
    -- click opens it (it then reads "Less") and calls m.onToggle(open);
    -- m.SetOpen(open) is the card saying so, and calls nothing back.
    -- m.Set(names, count) fills it; with nothing behind it, it hides.
    function W.MoreLine(parent)
        local m = CreateFrame("Button", nil, parent)
        m:SetHeight(W.MORE_H)
        m.line = m:CreateTexture(nil, "ARTWORK")
        m.line:SetTexture(WHITE)
        m.line:SetHeight(1)
        m.line:SetPoint("TOPLEFT", m, "TOPLEFT", 0, 0)
        m.line:SetPoint("TOPRIGHT", m, "TOPRIGHT", 0, 0)
        W.Tint(m.line, C.line)
        m.wash = m:CreateTexture(nil, "BACKGROUND")
        m.wash:SetTexture(WHITE)
        m.wash:SetAllPoints(m)
        m.count = W.Font(m, W.BODY, SIZE.small, INK.OFF, "RIGHT")
        m.count:SetPoint("RIGHT", m, "RIGHT", -W.MORE_PAD, 0)
        -- One anchor only, so the words measure their full width while fitting.
        m.text = W.Font(m, W.BODY, SIZE.small, INK.LABEL, "LEFT")
        m.text:SetPoint("LEFT", m, "LEFT", W.MORE_PAD, 0)
        m.ruler = W.Font(m, W.BODY, SIZE.small, INK.LABEL, "LEFT")
        m.ruler:SetPoint("TOPLEFT", m, "TOPLEFT", 0, 0)
        m.ruler:SetAlpha(0)
        m.names = {}
        m.glow, m.glowKey = 0, {}
        function m.Paint()
            local g = m.glow
            W.Tint(m.wash, WHITE_RGB, W.MORE_WASH * g)
            if g <= 0 then
                Style.InkText(m.text, "LABEL")
                Style.InkText(m.count, "OFF")
            elseif g >= 1 then
                Style.InkText(m.text, "VALUE")
                Style.InkText(m.count, "LABEL")
            else
                local a = mix(mixLo, INK.LABEL, INK.VALUE, g)
                m.text:SetTextColor(a[1], a[2], a[3], 1)
                local b = mix(mixHi, INK.OFF, INK.LABEL, g)
                m.count:SetTextColor(b[1], b[2], b[3], 1)
            end
        end
        local function words(n)
            return string.format(L["More: %s"], table.concat(m.names, LIST_DELIMITER or ", ", 1, n))
        end
        local function measure(s)
            m.ruler:SetText(s)
            local w = m.ruler:GetStringWidth()
            if type(w) ~= "number" or DUI.IsSecret(w) then return math.huge end
            return w
        end
        -- The words for the line's width as it is now, cut at a whole name.
        local function fit(animate)
            local s
            m.text:SetWidth(0)
            if m.open then s = L["Less"]
            else
                local cw = m.count:GetStringWidth()
                if type(cw) ~= "number" or DUI.IsSecret(cw) then cw = 0 end
                local room = (m:GetWidth() or 0) - 2 * W.MORE_PAD - cw - W.MORE_GAP
                local n = 1
                while n < #m.names and measure(words(n + 1)) <= room do n = n + 1 end
                s = words(n)
                -- Not even one name fits: the client cuts it with "...".
                if measure(s) > room and room > 0 then m.text:SetWidth(room) end
            end
            if animate then M.Swap(m.text, s) else m.text:SetText(s) end
        end
        function m.Set(names, count)
            local list = {}
            for i, name in ipairs(names or {}) do list[i] = { name = tostring(name), at = i } end
            local len = strlenutf8 or string.len
            table.sort(list, function(a, b)
                local x, y = len(a.name), len(b.name)
                if x ~= y then return x < y end
                return a.at < b.at
            end)
            m.names = {}
            for i, e in ipairs(list) do m.names[i] = e.name end
            count = count or #m.names
            if count <= 0 or #m.names == 0 then m:Hide(); return end
            m.count:SetText(tostring(count))
            m:Show()
            fit()
        end
        function m.SetOpen(open, animate)
            m.open = open and true or nil
            if #m.names > 0 then fit(animate) end
        end
        local function toggle()
            playClick()
            m.SetOpen(not m.open, true)
            if m.onToggle then m.onToggle(m.open == true) end
        end
        local function hover(on) ease(m, "glowKey", "glow", on and 1 or 0) end
        m:SetScript("OnClick", toggle)
        m:SetScript("OnEnter", function() hover(true) end)
        m:SetScript("OnLeave", function() hover(false) end)
        m:SetScript("OnHide", function()
            M.Tween(m.glowKey, 0, 0, 0)
            m.glow = 0
            m.Paint()
        end)
        m:SetScript("OnSizeChanged", function() if #m.names > 0 then fit() end end)
        m.OnSmartNavSelect = function() hover(true) end
        m.OnSmartNavDeselect = function() hover(false) end
        m.OnSmartNavClick = toggle
        painted[m] = true
        m.Paint()
        m:Hide()
        return m
    end

    -- A module's dot in the rail: filled in the accent when it's on, a ring when
    -- it's off, nothing when it isn't installed. It draws 7 px but takes clicks
    -- over 20, and grows a little under the mouse with a soft accent ring.
    -- d.Set("on"|"off"|"missing"), d.onClick(), d.name for its tooltip.
    function W.ModuleDot(parent)
        local d = CreateFrame("Button", nil, parent)
        d:SetSize(W.DOT_HIT, W.DOT_HIT)
        d.halo = d:CreateTexture(nil, "BACKGROUND")
        d.halo:SetTexture(DUI.MEDIA .. "shape-circle.png")
        d.halo:SetPoint("CENTER", d, "CENTER", 0, 0)
        d.fill = d:CreateTexture(nil, "ARTWORK")
        d.fill:SetTexture(DUI.MEDIA .. "shape-circle.png")
        d.fill:SetPoint("CENTER", d, "CENTER", 0, 0)
        -- The crest's ring art: about a pixel of line at this size.
        d.ring = d:CreateTexture(nil, "ARTWORK", nil, 1)
        d.ring:SetTexture(DUI.MEDIA .. "crest-ring.png")
        d.ring:SetPoint("CENTER", d, "CENTER", 0, 0)
        d.on, d.glow = 0, 0   -- the fill (0 ring .. 1 filled), the hover
        d.onKey, d.glowKey = {}, {}
        function d.Paint()
            local size = W.DOT + (W.DOT_BIG - W.DOT) * d.glow
            d.fill:SetSize(size, size)
            d.ring:SetSize(size, size)
            local halo = size + 2 * W.DOT_HALO
            d.halo:SetSize(halo, halo)
            Style.PaintAccent(d.halo, W.DOT_HALO_ALPHA * d.glow)
            Style.PaintAccent(d.fill, d.on)
            W.Tint(d.ring, INK.OFF, 1 - d.on)
        end
        local function tip()
            local on = d.state == "on"
            local title = d.name and string.format(on and L["%s is on"] or L["%s is off"], d.name)
                or (on and L["On"] or L["Off"])
            -- Say what a click does only when a click does something.
            if not d.onClick then return W.NameTip(d, title) end
            local desc = on and L["Click to turn it off for this character. It asks first, then offers a reload."]
                or L["Click to turn it on for this character. It asks first, then offers a reload."]
            W.Tooltip(d, title, desc)
        end
        local function hover(on)
            ease(d, "glowKey", "glow", on and 1 or 0)
            if on then tip() else W.HideTooltip() end
        end
        function d.Set(state)
            d.state = state
            if state ~= "on" and state ~= "off" then
                d:Hide()
                d:EnableMouse(false)
                return
            end
            d:EnableMouse(true)
            local to = state == "on" and 1 or 0
            if d:IsVisible() then ease(d, "onKey", "on", to)
            else
                M.Tween(d.onKey, to, to, 0)
                d.on = to
                d.Paint()
            end
            d:Show()
        end
        local function click()
            if d.state ~= "on" and d.state ~= "off" then return end
            playClick()
            if d.onClick then d.onClick(d.state) end
        end
        d:SetScript("OnClick", click)
        d:SetScript("OnEnter", function() hover(true) end)
        d:SetScript("OnLeave", function() hover(false) end)
        d:SetScript("OnHide", function()
            M.Tween(d.glowKey, 0, 0, 0)
            d.glow = 0
            d.Paint()
        end)
        d.OnSmartNavSelect = function() hover(true) end
        d.OnSmartNavDeselect = function() hover(false) end
        d.OnSmartNavClick = click
        painted[d] = true
        d.Paint()
        return d
    end
end

-- Role badge in Daylight UI's own art (Media/roles.png, the badges the party frames
-- use): filled when the role is taken, a faint ring when it's open. b.Set(role, open)
-- takes TANK, HEALER or DAMAGER and hides for anything else.
-- W.RoleText(role, size) is the same art inline in text (tooltips).
W.ROLE = 16
W.ROLE_SHEET = "roles.png"   -- 128 x 128, one role to a quarter
W.ROLE_COORDS = {             -- left, right, top, bottom
    TANK = { 0, 0.5, 0, 0.5 },
    HEALER = { 0.5, 1, 0, 0.5 },
    DAMAGER = { 0, 0.5, 0.5, 1 },
}
W.ROLE_OPEN = 0.3   -- an open spot's art: see-through and without color

function W.Role(parent, size)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(size or W.ROLE, size or W.ROLE)
    b.art = b:CreateTexture(nil, "ARTWORK")
    b.art:SetAllPoints(b)
    b.art:SetTexture(MEDIA .. W.ROLE_SHEET)
    function b.Set(role, open)
        local c = W.ROLE_COORDS[role]
        b:SetShown(c ~= nil)
        if not c then return end
        b.art:SetTexCoord(c[1], c[2], c[3], c[4])
        b.art:SetDesaturated(open == true)
        b.art:SetAlpha(open and W.ROLE_OPEN or 1)
    end
    return b
end

-- A ring that fills from the top, in the accent (points or honor on the way to the next
-- reward): r.Set(0 to 1). Write its number on r.top, which lies over the ring. art: how big
-- the band's picture is drawn, whose edges are empty; left out, the ring reaches the size.
-- The fill is a paused cooldown, as the game shows a percentage. Keep it short: one of
-- months starts before the client's clock does, and draws nothing.
W.RING = MEDIA .. "portrait-band.png"
local RING_TIME, RING_ART = 100, 256 / 166
function W.Ring(parent, size, art)
    art = art or size * RING_ART
    local r = CreateFrame("Frame", nil, parent)
    r:SetSize(size, size)
    r.back = r:CreateTexture(nil, "BACKGROUND")
    r.back:SetTexture(MEDIA .. "shape-circle.png")
    r.back:SetAllPoints(r)
    r.back:SetVertexColor(Style.Warm(0.04, 0.04, 0.045, 1))
    r.track = r:CreateTexture(nil, "BORDER")
    r.track:SetTexture(W.RING)
    r.track:SetPoint("CENTER", r, "CENTER", 0, 0)
    r.track:SetSize(art, art)
    DUI.Palette.Paint(r.track, "SetVertexColor", Style.INK.OFF, 0.35)
    r.fill = CreateFrame("Cooldown", nil, r)
    r.fill:SetPoint("CENTER", r, "CENTER", 0, 0)
    r.fill:SetSize(art, art)
    r.fill:SetSwipeTexture(W.RING)
    r.fill:SetDrawEdge(false)
    r.fill:SetDrawBling(false)
    r.fill:SetHideCountdownNumbers(true)
    r.fill:SetReverse(true)
    r.top = CreateFrame("Frame", nil, r)
    r.top:SetAllPoints(r)
    r.top:SetFrameLevel(r.fill:GetFrameLevel() + 1)
    r.at = 0
    function r.Set(v)
        r.at = v
        if v <= 0 then r.fill:Hide() return end
        local red, green, blue = Style.Accent()
        r.fill:SetSwipeColor(red, green, blue, 1)
        r.fill:Pause()
        r.fill:SetCooldown(GetTime() - math.min(v, 0.999) * RING_TIME, RING_TIME)
        r.fill:Show()
    end
    return r
end

-- A small tick box in front of a row where any number can be picked. It only shows the
-- pick: the row (or whatever holds it) takes the click. SetOn(true | false | "some").
W.TICK = 14
function W.Tick(parent, size)
    size = size or W.TICK
    local t = CreateFrame("Frame", nil, parent)
    t:SetSize(size, size)
    local function layer(sub, inset, color)
        local x = t:CreateTexture(nil, "BACKGROUND", nil, sub)
        x:SetTexture(WHITE)
        x:SetPoint("TOPLEFT", t, "TOPLEFT", inset, -inset)
        x:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -inset, inset)
        if color then W.Tint(x, color) end
        return x
    end
    local one = DUI.Pixel.Px(t, 1)
    layer(1, 0, Style.BAND_LIT)
    layer(2, one, BTN.outline)
    t.fill = layer(3, one)
    t.fill:Hide()
    t.check = W.Icon(t, "ui-check.png", size - 4, C.value, "OVERLAY")
    t.check:SetPoint("CENTER", t, "CENTER", 0, 0)
    t.check:Hide()
    t.dash = t:CreateTexture(nil, "OVERLAY")
    t.dash:SetTexture(WHITE)
    t.dash:SetSize(size - 6, 2)
    t.dash:SetPoint("CENTER", t, "CENTER", 0, 0)
    W.Tint(t.dash, C.value)
    t.dash:Hide()
    function t.SetOn(on, instant)
        t.on = on or false
        Style.PaintAccent(t.fill, 1)
        W.EaseShown(t.fill, t.on ~= false, instant)
        W.EaseShown(t.check, t.on == true, instant)
        W.EaseShown(t.dash, t.on == "some", instant)
    end
    t.on = false
    return t
end

function W.RoleText(role, size)
    local c = W.ROLE_COORDS[role]
    if not c then return "" end
    size = size or 14
    return string.format("|T%s%s:%d:%d:0:0:128:128:%d:%d:%d:%d|t", MEDIA, W.ROLE_SHEET, size, size,
        c[1] * 128, c[2] * 128, c[3] * 128, c[4] * 128)
end

-- A question in Daylight UI's own box (DaylightUIAsk), built on the window kit.
-- Never the game's StaticPopup: opened from addon code it leaves the game's
-- shared pop-up state tainted, and the game's own pop-ups then fail their
-- protected calls (Leave Instance Group, logging out).
--
--   W.Ask({ key = "meterReset", text = "Clear every fight?", yes = YES, no = NO,
--           onYes = fn(value), onNo = fn() })
--
-- key: one box per key; asking again while it's up or waiting only updates it.
-- yes, no: the buttons (default Yes and No); no = false leaves one button.
-- input = { initial, hint, empty, locked }: a text box. onYes gets its trimmed
--   text and isn't called when it's empty unless `empty`; `locked` keeps the
--   text as given, selected, for copying.
--   `links`: a Shift-clicked item, quest or spell goes into it (a whisper).
-- money = { initial, empty }: gold, silver and copper boxes (W.Coins) instead.
--   onYes gets the copper and isn't called for none unless `empty`.
-- owner: the box sits over this region (the money it asks about) instead of
--   the middle of the screen. width: narrower or wider than W.ASK_W.
-- preview = { height, show(holder), hide(holder) }: something to look at under
--   the question (a live sample), full width; show fills the holder each time
--   the question shows, hide runs when it goes.
-- reload: Yes reloads the UI. Addon code can't call ReloadUI, so Yes is then a
--   secure /reload button over the footer's, out of combat only, and onYes runs
--   first in that click. In combat the question waits for the fight to end.
-- macro = "text" or function(value) -> text: Yes runs this macro as the game's
--   own code would, the same way as reload (the game's guild /ginvite, /gremove...,
--   which it refuses from addon code). With input, the function gets the box's
--   trimmed text; nothing runs when it returns nil. Enter can't press it: only a
--   click can.
-- onClose: Escape and the X run this instead of onNo, for a question whose No
--   button means more than "not now" (the clash box's Keep both).
-- noEnter: Enter is no answer, for a question that comes up by itself: the key
--   may have been meant for chat.
-- onYes and onNo run inside the click, since the game refuses some calls from
-- a timer. Asked while another question is up, it waits its turn.
W.ASK_W = 380
W.ASK_TOP = 10     -- from the title row to the question
W.ASK_GAP = 12     -- from the question to the text box
W.ASK_FOOT = 56    -- the footer's room, as the bug report window's

local askBox, askReload
local askQueue = {}

local function askHideReload(force)
    if not askReload then return end
    if force or not InCombatLockdown() then askReload:Hide() end
    -- A secure button left anchored to a frame of ours would tie the two together.
    DUI.AfterCombat(function()
        if not askReload:IsShown() then askReload:ClearAllPoints() end
    end, "ask reload points")
end

local askShow

-- A question whose Yes is a secure macro (reload or macro).
local function askSecure(spec) return spec ~= nil and (spec.reload == true or spec.macro ~= nil) end

-- The macro Yes runs for this answer, or nil for none.
local function askMacro(spec, value)
    if spec.reload then return "/reload" end
    local m = spec.macro
    if type(m) == "function" then
        local ok, text = DUI.SafeReturn(m, value)
        m = ok and text or nil
    end
    if type(m) ~= "string" or m == "" then return nil end
    return m
end

-- The box's answer as onYes gets it: the trimmed text, the copper, or nil.
local function askValue(f, spec)
    if spec.input then return strtrim(f.input:GetText() or "") end
    if spec.money then return f.coins.Copper() end
end

-- An empty answer that onYes isn't called for.
local function askNone(spec, value)
    return (spec.input and value == "" and not spec.input.empty)
        or (spec.money and value == 0 and not spec.money.empty)
end

local function askNext()
    local spec = table.remove(askQueue, 1)
    if not spec then return end
    if askSecure(spec) and InCombatLockdown() then
        DUI.AfterCombat(function() W.Ask(spec) end, "ask:" .. (spec.key or "reload"))
        return askNext()
    end
    askShow(spec)
end

-- keep: the box stays on screen, for the answer to run first.
local function askLetGo(f, keep)
    if f.shownPreview and f.shownPreview.hide then DUI.SafeCall(f.shownPreview.hide, f.preview) end
    f.shownPreview = nil
    f.spec = nil
    f.input:ClearFocus()
    f.coins.Unfocus()
    askHideReload()
    DUI.Win.KeysOn(f, false)
    if not keep then DUI.Win.Close(f) end
end

-- The box is free again as soon as it's answered: a question asked from the
-- answer, or one waiting, takes it over. It closes after the answer: with
-- animations off closing hides the pressed button at once, and then the game
-- no longer counts the click (a friend invite was refused).
local function askAnswer(yes)
    local f = askBox
    local spec = f and f.spec
    if not spec then return end
    local value = askValue(f, spec)
    askLetGo(f, true)
    if yes then
        local none = askNone(spec, value)
        if not none and spec.onYes then
            DUI.SafeCall(spec.onYes, value)
        end
        -- Pressed without the secure button (it couldn't be made): addon code
        -- can't run it, so say how.
        if spec.reload then DUI.Print(L["Type /reload to finish."])
        elseif spec.macro and not none then
            local macro = askMacro(spec, value)
            if macro then DUI.Print(string.format(L["Type %s to finish."], macro)) end
        end
    elseif spec.onNo then
        DUI.SafeCall(spec.onNo)
    end
    if f.spec then return end
    askNext()
    if not f.spec then DUI.Win.Close(f) end
end

-- Escape or the X: onNo, unless the question has its own onClose.
local function askClose()
    local f = askBox
    local spec = f and f.spec
    if not (spec and spec.onClose) then return askAnswer(false) end
    askLetGo(f)
    DUI.SafeCall(spec.onClose)
    if not f.spec then askNext() end
end

-- The secure button sits over the footer's Yes, which still shows the hover.
local function askForward(script)
    local b = askBox and askBox.foot.buttons[1]
    local fn = b and b:GetScript(script)
    if fn then fn(b) end
end

local function askShowReload(f)
    if InCombatLockdown() then return end
    if not askReload then
        local ok, b = DUI.SafeReturn(CreateFrame, "Button", "DaylightUIAskReload", UIParent, "SecureActionButtonTemplate")
        if not ok or type(b) ~= "table" then return end
        b:SetAttribute("type", "macro")
        b:SetAttribute("macrotext", "/reload")
        b:RegisterForClicks("LeftButtonUp")
        b:SetAttribute("useOnKeyDown", false)   -- nil follows the key-down CVar, which would ignore the Up click
        -- The macro is read from the answer as the click comes (a typed name),
        -- then onYes runs before it; the box lets go only after it, so nothing
        -- hides the button while its own click runs.
        b:SetScript("PreClick", function(self)
            local spec = W.Asking()
            if not spec then self:SetAttribute("macrotext", nil); return end
            local value = askValue(askBox, spec)
            local none = askNone(spec, value)
            self:SetAttribute("macrotext", not none and askMacro(spec, value) or nil)
            if not none and spec.onYes then DUI.SafeCall(spec.onYes, value) end
        end)
        b:SetScript("PostClick", function()
            if W.Asking() then askLetGo(askBox) end
        end)
        b:SetScript("OnEnter", function() askForward("OnEnter") end)
        b:SetScript("OnLeave", function() askForward("OnLeave") end)
        b:SetScript("OnMouseDown", function() askForward("OnMouseDown") end)
        b:SetScript("OnMouseUp", function() askForward("OnMouseUp") end)
        askReload = b
    end
    askReload:SetFrameStrata("FULLSCREEN")   -- one above the box's DIALOG
    askReload:ClearAllPoints()
    askReload:SetAllPoints(f.foot.buttons[1])
    askReload:Show()
end

local function askBuild()
    local Win = DUI.Win
    local f = Win.New({ name = "DaylightUIAsk", w = W.ASK_W, h = 160, strata = "DIALOG", compact = true })
    f.onClose = askClose
    -- A question floats over the others: the windows that are open stay where they are, not slide aside for it.
    f.room = false
    f.text = Style.Text(f.host, SIZE.body, "LEFT")
    f.text:SetPoint("TOPLEFT", f, "TOPLEFT", Win.EDGE, -(Win.COMPACT + W.ASK_TOP))
    f.text:SetWidth(W.ASK_W - 2 * Win.EDGE)
    f.text:SetWordWrap(true)
    Style.InkText(f.text, "TEXT")
    f.preview = CreateFrame("Frame", nil, f.host)
    f.preview:Hide()
    f.input = W.Input(f.host)
    -- Enter can't press a secure Yes: only a click on it can.
    f.input:SetScript("OnEnterPressed", function() if not askSecure(f.spec) then askAnswer(true) end end)
    f.input:SetScript("OnEscapePressed", function() askAnswer(false) end)
    -- input.onKey(box, key): a question's own keys, such as Up/Down through sent lines.
    f.input:HookScript("OnKeyDown", function(box, key)
        local s = f.spec
        local onKey = s and s.input and s.input.onKey
        if type(onKey) == "function" then DUI.SafeCall(onKey, box, key) end
    end)
    -- input.links: a Shift-clicked item or quest goes into the box (a whisper).
    DUI.LinkBox(f.input, function()
        local s = f.spec
        return s ~= nil and s.input ~= nil and s.input.links == true
    end)
    -- input.complete(text, cursor): suggestions under the box (W.Complete), such
    -- as names for an invite. Made after the Enter and Escape scripts above.
    f.complete = W.Complete(f.input, function(text, cursor)
        local s = f.spec
        local fn = s and s.input and s.input.complete
        if type(fn) == "function" then return fn(text, cursor) end
    end)
    f.coins = W.Coins(f.host, { onEnter = function() askAnswer(true) end, onEscape = function() askAnswer(false) end })
    f.coins:Hide()
    f.foot = Win.Parts.Footer(f.host)
    -- Controller: A on a reload question's Yes clicks the secure Reload button
    -- over it, as a mouse click does. The footer's own Yes can't reload (addon
    -- code can't), so without this A only printed "Type /reload".
    f.padKeys = {
        { key = "A", label = function() return f.spec and not f.spec.reload and f.spec.yes or RELOADUI or L["Reload"] end,
          when = function(stop)
              local spec = f.spec
              return askSecure(spec)
                  and stop == f.foot.buttons[1] and askReload ~= nil and askReload:IsShown()
          end,
          secure = function() return { type = "click", clickbutton = askReload } end },
    }
    Win.Drag(f, {})
    Win.Keys(f, function(key)
        if key == "ESCAPE" then askClose(); return true end
        -- Enter can't reload: only a click on the secure button can.
        if (key == "ENTER" or key == "NUMPADENTER") and f.spec and not f.spec.noEnter and not askSecure(f.spec) then
            return f.foot:Press(1)
        end
    end)
    return f
end

askShow = function(spec)
    local Win = DUI.Win
    askBox = askBox or askBuild()
    local f = askBox
    showWhileFaded(f)
    f.spec = spec
    -- A question taking over the box lifts its words through the last one's.
    DUI.Motion.Swap(f.title, spec.title or "Daylight UI")
    local width = spec.width or W.ASK_W
    f.text:SetWidth(width - 2 * Win.EDGE)
    DUI.Motion.Swap(f.text, spec.text)
    local textH = f.text:GetStringHeight()
    local h = Win.COMPACT + W.ASK_TOP + (type(textH) == "number" and math.ceil(textH) or SIZE.body) + W.ASK_FOOT
    if f.shownPreview and f.shownPreview ~= spec.preview and f.shownPreview.hide then
        DUI.SafeCall(f.shownPreview.hide, f.preview)
    end
    f.shownPreview = spec.preview
    f.preview:SetShown(spec.preview ~= nil)
    if spec.preview then
        local ph = spec.preview.height or 40
        f.preview:SetHeight(ph)
        -- Placed from the top by the same sum the box is sized by.
        f.preview:ClearAllPoints()
        f.preview:SetPoint("TOPLEFT", f, "TOPLEFT", Win.EDGE, -(h - W.ASK_FOOT + W.ASK_GAP))
        f.preview:SetPoint("RIGHT", f, "RIGHT", -Win.EDGE, 0)
        h = h + 2 * W.ASK_GAP + ph
        DUI.SafeCall(spec.preview.show, f.preview)
    end
    local input = spec.input
    f.complete:Close()
    f.input:SetShown(input ~= nil)
    f.input:ClearAllPoints()
    f.input:SetPoint("TOPLEFT", spec.preview and f.preview or f.text, "BOTTOMLEFT", 0, -W.ASK_GAP)
    f.input:SetPoint("RIGHT", f, "RIGHT", -Win.EDGE, 0)
    if input then
        f.input.Lock(nil)
        f.input:SetText(input.initial or "")
        f.input.hint:SetText(input.hint or "")
        if input.locked then f.input.Lock(input.initial or "") end
        h = h + W.ASK_GAP + W.INPUT_H
    end
    local money = spec.money
    f.coins:SetShown(money ~= nil)
    if money then
        f.coins:ClearAllPoints()
        f.coins:SetPoint("TOPLEFT", spec.preview and f.preview or f.text, "BOTTOMLEFT", 0, -W.ASK_GAP)
        f.coins.Set(money.initial)
        h = h + W.ASK_GAP + W.INPUT_H
    end
    local list = { { text = spec.yes or YES or L["Yes"], primary = true, onClick = function() askAnswer(true) end } }
    if spec.no ~= false then
        list[2] = { text = spec.no or NO or L["No"], onClick = function() askAnswer(false) end }
    end
    f.foot:Set(list)
    if Win.IsOpen(f) then
        Win.Feel.Size(f, width, h)
    else
        f:SetSize(width, h)
        f:ClearAllPoints()
        if spec.owner then
            f:SetPoint("BOTTOMRIGHT", spec.owner, "TOPRIGHT", Win.EDGE, Win.EDGE)
        else
            f:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
        end
        f:SetScale(Win.Scale(1))
        Win.Open(f)
        Win.KeysOn(f, true)
    end
    f:Raise()
    if input then
        f.input:SetFocus()
        f.input:HighlightText()
    end
    if money then f.coins.Focus() end
    if askSecure(spec) then askShowReload(f) else askHideReload() end
end

function W.Ask(spec)
    if askSecure(spec) and InCombatLockdown() then
        DUI.AfterCombat(function() W.Ask(spec) end, "ask:" .. (spec.key or "reload"))
        return
    end
    if spec.key then
        if W.Asking() and W.Asking().key == spec.key then
            askShow(spec)
            return
        end
        for i, waiting in ipairs(askQueue) do
            if waiting.key == spec.key then askQueue[i] = spec; return end
        end
    end
    if W.Asking() then
        askQueue[#askQueue + 1] = spec
        return
    end
    askShow(spec)
end

-- The question showing now (its spec), or nil.
function W.Asking()
    return askBox and askBox.spec or nil
end

-- Answers the question showing now, Yes (true) or No (false), as its buttons do.
function W.Answer(yes)
    if W.Asking() then askAnswer(yes) end
end

-- Escape or the X on the question showing now.
function W.CloseAsk()
    if W.Asking() then askClose() end
end

-- A reload question can't stay up through a fight: its secure button has to
-- hide now, the last moment that's allowed. It comes back when the fight ends.
DUI.RegisterEvent("PLAYER_REGEN_DISABLED", function()
    askHideReload(true)
    local spec = W.Asking()
    if not askSecure(spec) then return end
    askBox.spec = nil
    DUI.Win.KeysOn(askBox, false)
    DUI.Win.Close(askBox)
    askNext()
    DUI.AfterCombat(function() W.Ask(spec) end, "ask:" .. (spec.key or "reload"))
end)

-- A one-line text prompt (a name, a rename, a search) in the question box.
-- onAccept gets the trimmed text, never empty unless opts.empty, inside the
-- click (friend invites and broadcasts refuse to run from a timer).
-- opts: empty, onKey(box, key), links, complete (see W.Ask's input).
function W.Prompt(text, initial, onAccept, opts)
    W.Ask({ key = "prompt", text = text, yes = ACCEPT or L["Accept"], no = CANCEL or L["Cancel"],
        input = { initial = initial, empty = opts and opts.empty, onKey = opts and opts.onKey, links = opts and opts.links,
            complete = opts and opts.complete },
        onYes = onAccept })
end

-- ---------------------------------------------------------------------
-- The icon picker: every icon the game offers for macros and equipment
-- sets, in a grid. A click picks one and closes it.
-- ---------------------------------------------------------------------

W.ICONS = { cols = 8, rows = 6, size = 36, gap = 6, top = 10, chips = 34, bottom = 16, wheel = 84 }
W.ICON_PATH = [[INTERFACE\ICONS\]]
W.ICON_UNKNOWN = 134400   -- the question mark

local iconBox
local ICON_KINDS = { "all", "item", "spell" }

-- The game hands out its icons through four fill-this-table calls, the loose
-- files first, as its own picker reads them. An entry is a file id or a file
-- name without its folder.
local function iconFill(list, ...)
    for i = 1, select("#", ...) do
        local fn = _G[(select(i, ...))]
        if type(fn) == "function" then DUI.SafeCall(fn, list) end
    end
    return list
end

-- first: icons to show ahead of the rest (a set's own items).
local function iconLists(first)
    local own, seen = { W.ICON_UNKNOWN }, { [W.ICON_UNKNOWN] = true }
    for _, icon in ipairs(first or {}) do
        if icon and not seen[icon] then
            seen[icon] = true
            own[#own + 1] = icon
        end
    end
    local lists = { own = own }
    lists.item = iconFill({}, "GetLooseMacroItemIcons", "GetMacroItemIcons")
    lists.spell = iconFill({}, "GetLooseMacroIcons", "GetMacroIcons")
    return lists
end

-- No lists means the picker has closed and let them go. Its scroll bar polls
-- on its own clock and can still ask in the moment the window hides.
local function iconCount(f)
    local l, n = f.lists, 0
    if not l then return 0 end
    if f.kind ~= "spell" then n = n + #l.own + #l.item end
    if f.kind ~= "item" then n = n + #l.spell end
    return n
end

-- The icon at a place in the grid, as the game wants it saved.
local function iconAt(f, i)
    local l = f.lists
    if f.kind ~= "spell" then
        if i <= #l.own then return l.own[i] end
        i = i - #l.own
        if i <= #l.item then return tonumber(l.item[i]) or l.item[i] end
        i = i - #l.item
    end
    if f.kind ~= "item" then
        local e = l.spell[i]
        return tonumber(e) or e
    end
end

-- What a texture takes: file ids and whole paths as they are, a bare file
-- name under the icons folder.
function W.IconFile(icon)
    if type(icon) == "string" and not string.find(icon, "[\\/:]") then return W.ICON_PATH .. icon end
    return icon
end

local function iconPaintTile(b)
    local off = DUI.Win.Parts.FAINT
    local r, g, bl = Style.Accent()
    local k = math.max(b.glow or 0, b.current and 1 or 0)
    b.edge:SetVertexColor(off[1] + (r - off[1]) * k, off[2] + (g - off[2]) * k, off[3] + (bl - off[3]) * k, 1)
end

local function iconTile(f)
    local I, Parts, M = W.ICONS, DUI.Win.Parts, DUI.Motion
    local b = CreateFrame("Button", nil, f.grid)
    b:SetSize(I.size + 2, I.size + 2)
    Parts.ItemIcon(b, I.size)
    b.edge:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.glow = 0
    local function ease(to)
        if M then M.Tween(b, b.glow, to, M.FAST, function(v) b.glow = v; iconPaintTile(b) end)
        else b.glow = to; iconPaintTile(b) end
    end
    b:SetScript("OnEnter", function() ease(1) end)
    b:SetScript("OnLeave", function() ease(0) end)
    -- Only the rows in view have tiles, so the D-pad finds nothing past them:
    -- a tile picked on the edge row scrolls the grid a row and keeps the D-pad
    -- on the same icon, one row in from the edge.
    function b.OnSmartNavSelect()
        ease(1)
        if f.padShift then f.padShift(b) end
    end
    function b.OnSmartNavDeselect() ease(0) end
    b:SetScript("OnClick", function(self)
        if DUI.Sound then DUI.Sound.Play("click") end
        local spec, icon = f.spec, self.iconValue
        W.CloseIcons()
        if spec and spec.onPick and icon then DUI.SafeCall(spec.onPick, icon) end
    end)
    return b
end

local function iconPitch() return W.ICONS.size + 2 + W.ICONS.gap end

local function iconRange(f)
    local I = W.ICONS
    local view = I.rows * iconPitch() - I.gap
    local total = math.ceil(iconCount(f) / I.cols) * iconPitch() - I.gap
    return f.at, math.max(0, total - view), view
end

-- Only the rows in view have tiles: the game has tens of thousands of icons.
local function iconDraw(f)
    local I, pitch = W.ICONS, iconPitch()
    local _, max = iconRange(f)
    f.at = math.max(0, math.min(f.at, max))
    local row = math.floor(f.at / pitch)
    local count, n = iconCount(f), 0
    for r = 0, I.rows do
        for c = 0, I.cols - 1 do
            n = n + 1
            local b = f.tiles[n]
            if not b then
                b = iconTile(f)
                f.tiles[n] = b
            end
            local i = (row + r) * I.cols + c + 1
            local icon = i <= count and iconAt(f, i) or nil
            b.iconValue, b.padR, b.padC = icon, r, c
            b:SetShown(icon ~= nil)
            if icon then
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", f.grid, "TOPLEFT", c * pitch, -((row + r) * pitch - f.at))
                b.icon:SetTexture(W.IconFile(icon))
                b.current = f.spec ~= nil and icon == f.spec.current
                DUI.Win.Parts.FitItemIcon(b)
                iconPaintTile(b)
            end
        end
    end
end

local function iconKind(f, kind)
    f.kind, f.at = kind, 0
    for _, chip in ipairs(f.chips) do chip.SetOn(chip.kind == kind) end
    iconDraw(f)
    f.bar.Update()
    if DUI.Motion then DUI.Motion.FadeList(f.grid, DUI.Motion.FAST) end
end

local function iconBuild()
    local Win, I = DUI.Win, W.ICONS
    local inner = I.cols * iconPitch() - I.gap
    local view = I.rows * iconPitch() - I.gap
    local w = inner + 2 * Win.EDGE + W.SCROLL.gap + W.SCROLL.width
    local h = Win.COMPACT + I.top + I.chips + view + I.bottom
    local f = Win.New({ name = "DaylightUIIcons", w = w, h = h, strata = "DIALOG", compact = true })
    f.onClose = function() W.CloseIcons() end
    f.tiles, f.chips, f.at, f.kind = {}, {}, 0, "all"
    local names = { all = ALL or L["All"], item = ITEMS or L["Items"], spell = SPELLS or L["Spells"] }
    local last
    for _, kind in ipairs(ICON_KINDS) do
        local chip = W.Chip(f.host, names[kind])
        chip.kind = kind
        chip.FitWidth()
        if last then chip:SetPoint("LEFT", last, "RIGHT", W.CHIP_GAP, 0)
        else chip:SetPoint("TOPLEFT", f, "TOPLEFT", Win.EDGE, -(Win.COMPACT + I.top)) end
        chip:SetScript("OnClick", function() iconKind(f, kind) end)
        f.chips[#f.chips + 1] = chip
        last = chip
    end
    f.grid = CreateFrame("Frame", nil, f.host)
    f.grid:SetPoint("TOPLEFT", f, "TOPLEFT", Win.EDGE, -(Win.COMPACT + I.top + I.chips))
    f.grid:SetSize(inner, view)
    f.grid:SetClipsChildren(true)
    f.bar = W.Scroll(f.grid, { step = I.wheel,
        read = function() return iconRange(f) end,
        write = function(v) f.at = v; iconDraw(f) end })
    function f.padShift(b)
        local pitch = iconPitch()
        local _, max = iconRange(f)
        local row = math.floor(f.at / pitch)
        local r = b.padR or 0
        local to = row
        if r < 1 and f.at > 0 then to = row + r - 1
        elseif r > I.rows - 2 then to = row + r - (I.rows - 2) end
        local at = math.max(0, math.min(to * pitch, max))
        if at == f.at then return end
        local icon = row + r   -- the picked icon's row in the whole list
        f.at = at
        iconDraw(f)
        f.bar.Update()
        local now = f.tiles[(icon - math.floor(f.at / pitch)) * I.cols + (b.padC or 0) + 1]
        if now and now ~= b and now:IsShown() then DUI.Pad.Aim(now) end
    end
    Win.Drag(f, {})
    Win.Keys(f, function(key)
        if key == "ESCAPE" then W.CloseIcons(); return true end
    end)
    DUI.On("StyleChanged", function() if f:IsShown() and f.lists then iconDraw(f) end end)
    return f
end

-- spec: title, first (icons shown ahead of the rest), current (lit),
-- onPick(icon) with the icon as the game saves it: a file id or a file name.
function W.PickIcon(spec)
    local Win = DUI.Win
    iconBox = iconBox or iconBuild()
    local f = iconBox
    f.spec = spec
    f.title:SetText(spec.title or L["Choose an icon"])
    f.lists = iconLists(spec.first)
    if not Win.IsOpen(f) then
        f:ClearAllPoints()
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
        f:SetScale(Win.Scale(1))
        Win.Open(f)
        Win.KeysOn(f, true)
    end
    f:Raise()
    iconKind(f, "all")
end

-- The picker showing now (its spec), or nil.
function W.PickingIcon()
    return iconBox and iconBox.spec or nil
end

-- The lists are let go with the window: they're big.
function W.CloseIcons()
    local f = iconBox
    if not (f and f.spec) then return end
    f.spec = nil
    DUI.Win.KeysOn(f, false)
    DUI.Win.Close(f, function()
        if not f.spec then f.lists = nil end
    end)
end

-- ---------------------------------------------------------------------
-- The icon ring: choices as icons springing out round the cursor (the missing
-- buffs picker). Up to eight on the inner ring, more on wider rings. Each
-- cell: 38 px, 34 px art, the current pick ringed in the accent, a badge in
-- its corner (a rank, how many you carry). A click picks and closes; the
-- wheel over a cell calls onWheel (a rank up or down) and shows its new
-- badge; a click beside it or Escape closes it.
--   spec.items = { { key, icon, badge, picked } }, spec.onPick(key),
--   spec.onWheel(key, delta) -> new badge, spec.tip(cell, key) its tooltip.
-- ---------------------------------------------------------------------

W.ICON_RING = { cell = 38, art = 34, radius = 62, step = 44, dot = 10 }

local ring
function W.CloseIconRing()
    if not ring or not ring:IsShown() then return end
    ring:Hide()
    ring.spec = nil
    if GameTooltip and GameTooltip:IsOwned(ring) then GameTooltip:Hide() end
end

function W.IconRingOpen() return ring and ring:IsShown() and ring or nil end

-- A cell's ring (its radius) and how far round it is (0-1), spread evenly
-- over the cells that ring holds.
local function ringSpot(i, total)
    local R = W.ICON_RING
    local n, left, ringNo = i, total, 1
    while true do
        local radius = R.radius + (ringNo - 1) * R.step
        local fits = math.max(1, math.floor(2 * math.pi * radius / R.step))
        if n <= fits then return radius, (n - 1) / math.min(fits, left) end
        n, left = n - fits, left - fits
        ringNo = ringNo + 1
    end
end

local function buildRing()
    ring = CreateFrame("Button", nil, UIParent)
    ring:SetAllPoints(UIParent)
    ring:SetFrameStrata("FULLSCREEN_DIALOG")
    ring:RegisterForClicks("AnyUp")
    ring:SetScript("OnClick", W.CloseIconRing)
    DUI.Win.Keys(ring, function(key)
        if key ~= "ESCAPE" then return false end
        W.CloseIconRing()
        return true
    end)
    ring.center = CreateFrame("Frame", nil, ring)
    ring.center:SetSize(1, 1)
    ring.dot = ring.center:CreateTexture(nil, "ARTWORK")
    ring.dot:SetTexture(DUI.MEDIA .. "shape-circle.png")
    ring.dot:SetSize(W.ICON_RING.dot, W.ICON_RING.dot)
    ring.dot:SetPoint("CENTER")
    ring.pool, ring.cells = {}, {}
    ring:Hide()
end

local function ringCell(i)
    local c = ring.pool[i]
    if c then return c end
    local R = W.ICON_RING
    c = CreateFrame("Button", nil, ring.center)
    c:SetSize(R.cell, R.cell)
    c:RegisterForClicks("LeftButtonUp")
    c.shell = Style.Shell(c, { borderPx = 1, noBevel = true })
    c.art = c:CreateTexture(nil, "ARTWORK")
    c.art:SetSize(R.art, R.art)
    c.art:SetPoint("CENTER")
    Style.CropIcon(c.art)
    c.ring = W.Round(c, "OVERLAY", 0, true)
    c.ring:SetAllPoints(c)
    c.badge = Style.Text(c, SIZE.tiny, "RIGHT")
    c.badge:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -2, 2)
    Style.InkText(c.badge, "VALUE")
    c:EnableMouseWheel(true)
    c:SetScript("OnClick", function(self)
        local spec = ring.spec
        W.CloseIconRing()
        if DUI.Sound then DUI.Sound.Play("click") end
        if spec and spec.onPick then spec.onPick(self.key) end
    end)
    c:SetScript("OnMouseWheel", function(self, delta)
        local spec = ring.spec
        if not (spec and spec.onWheel) then return end
        local badge = spec.onWheel(self.key, delta)
        if badge ~= nil then self.badge:SetText(tostring(badge)) end
        if DUI.Motion then DUI.Motion.Bump(self.art, 1.1) end
    end)
    c:SetScript("OnEnter", function(self)
        Style.PaintAccent(self.ring, 1)
        self.ring:Show()
        local spec = ring.spec
        if spec and spec.tip then spec.tip(self, self.key) end
    end)
    c:SetScript("OnLeave", function(self)
        self.ring:SetShown(self.picked == true)
        if GameTooltip then GameTooltip:Hide() end
    end)
    ring.pool[i] = c
    return c
end

-- Opens the ring at the cursor; returns it.
function W.IconRing(spec)
    if not ring then buildRing() end
    W.CloseIconRing()
    ring.spec = spec
    local x, y = GetCursorPosition()
    local s = UIParent:GetEffectiveScale() or 1
    ring.center:ClearAllPoints()
    ring.center:SetPoint("CENTER", UIParent, "BOTTOMLEFT", (x or 0) / s, (y or 0) / s)
    local dot = Style.INK.LABEL
    DUI.Palette.Paint(ring.dot, "SetVertexColor", dot, 1)
    local items = spec.items or {}
    ring.cells = {}
    for i, it in ipairs(items) do
        local c = ringCell(i)
        c.key, c.picked = it.key, it.picked == true
        c.art:SetTexture(it.icon or 134400)
        c.badge:SetText(it.badge ~= nil and tostring(it.badge) or "")
        Style.PaintAccent(c.ring, 1)
        c.ring:SetShown(c.picked)
        local radius, at = ringSpot(i, #items)
        local angle = math.pi / 2 - at * 2 * math.pi
        local tx, ty = radius * math.cos(angle), radius * math.sin(angle)
        c:ClearAllPoints()
        c:SetPoint("CENTER", ring.center, "CENTER", 0, 0)
        c:Show()
        -- Springs out from the cursor, a little past its spot, and settles.
        DUI.Motion.Spring(c, DUI.Motion.NORMAL, function(v)
            c:ClearAllPoints()
            c:SetPoint("CENTER", ring.center, "CENTER", tx * v, ty * v)
        end)
        c:SetAlpha(1)
        ring.cells[i] = c
    end
    for i = #items + 1, #ring.pool do ring.pool[i]:Hide() end
    ring:Show()
    return ring
end

-- These colors by name, so a theme can replace them (Palette.lua).
do
    local P = DUI.Palette
    P.Roles("options", W.COLORS)
    for _, k in ipairs({ "band", "bandMain", "bandOff", "fillTop", "fillBottom", "lit" }) do
        P.Role("button." .. k, W.BUTTON[k])
    end
    P.Role("button.gleam", W.BUTTON.gleam.color)
    P.Role("widget.onLight", W.ON_LIGHT)
    P.Role("widget.barTrack", W.BAR_TRACK)
    P.Role("widget.dayEmpty", W.DAY_EMPTY)
    P.Role("widget.tagFill", W.TAG_FILL)
    for _, k in ipairs({ "track", "thumb", "thumbHover" }) do P.Role("scroll." .. k, W.SCROLL[k]) end
end
