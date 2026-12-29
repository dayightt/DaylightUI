-- The controller's menu wheel and its spell and pet wheels in the Daylight UI look.
--
-- The game's wheel keeps doing everything: it opens, pages, points, picks and
-- closes, and every icon, name and state is read off its own frames. Daylight UI
-- only hides the game's art (by alpha where the game never writes it, by a mask
-- placed off the picture where it does) and draws its own ring of buttons on a
-- holder parented to the wheel, so nothing of it runs while the wheel is shut.
local _, ns = ...
local DUI = DaylightUI
local Style, Motion, Pixel = DUI.Style, DUI.Motion, DUI.Pixel

local PadWheel = {}
ns.PadWheel = PadWheel

PadWheel.R = 150            -- the game's segments sit this far from the wheel's middle
PadWheel.SIZE = 50          -- a button at rest
PadWheel.GROW = 1.3         -- the pointed one
PadWheel.LIFT = 7           -- the pointed one moves this much further out
PadWheel.REST_ALPHA = 0.55  -- the others while one is pointed
PadWheel.OFF_ALPHA = 0.4    -- an entry the game has switched off
PadWheel.POLL = 0.03        -- seconds between two looks at the game's wheel
PadWheel.ICON = 30          -- the entry's picture inside a button at rest
PadWheel.ART_ICON = 36      -- one of Daylight UI's own pictures, which has no empty edge
PadWheel.FROM = 0.6         -- an opening wheel starts at this share of its radius
PadWheel.PULSE_FLOOR = 0.35 -- a pulsing entry breathes down to this, never out
PadWheel.HALO = { grow = 1.5, alpha = 0.45 }
PadWheel.GUIDE = { size = 300, alpha = 0.16 }
-- The disc behind a spell or pet wheel (the game's own backing is hidden), so its
-- buttons read over any ground: round like the wheel, in the windows' background
-- and border, this far out past the farthest button, its fill this opaque.
PadWheel.FLY_BACK = { pad = 6, art = DUI.MEDIA .. "shape-circle.png",
    hole = DUI.MEDIA .. "shape-circle-hole.png", shadow = DUI.MEDIA .. "shape-circle-shadow.png" }
PadWheel.PIP = { size = 6, wide = 24, gap = 5, alpha = 0.45 }
PadWheel.NAME_GAP = 3       -- an entry's own name (padHud.wheelNames) this far under its button
PadWheel.RING = DUI.MEDIA .. "ui-ring.png"
PadWheel.PILL = DUI.MEDIA .. "ui-pill.png"
PadWheel.GLOW = DUI.MEDIA .. "glow.png"
PadWheel.CURRENT_PAGE = "gamepad-radialgamemenu-cursorbg-neutral"
PadWheel.FLYOUTS = { "GamepadSpellFlyout", "GamepadPetActionFlyout", "GamepadPetSpellFlyout" }
PadWheel.EMPTY = 0.35       -- an empty place's alpha on a spell, pet or own wheel (padHud.wheelEmpty)
-- Daylight UI's own picture for each of the game's entries, by the game's atlas
-- (its pressed and disabled ones end in -down and -disabled) or icon file.
-- An entry without one, like the game menu's download status, keeps the game's.
PadWheel.ART = {
    ["gamepad-radial-icon-bags"] = "bags", ["gamepad-radial-icon-viewbuffs"] = "buffs",
    ["gamepad-radial-icon-calendar"] = "calendar", ["gamepad-radial-icon-character"] = "character",
    ["gamepad-radial-icon-chat"] = "chat", ["gamepad-radial-icon-collections"] = "collections",
    ["gamepad-radial-icon-communities"] = "guild", ["gamepad-radial-icon-legacy"] = "legacy",
    ["gamepad-radial-icon-groupfinder"] = "finder", ["gamepad-radial-icon-quests"] = "quests",
    ["gamepad-radial-icon-gamemenu"] = "menu", ["gamepad-radial-icon-professions"] = "professions",
    ["gamepad-radial-icon-social"] = "social", ["gamepad-radial-icon-spellbook"] = "spellbook",
    ["gamepad-radial-icon-shop"] = "shop", ["gamepad-radial-icon-talents"] = "talents",
    ["gamepad-radial-icon-stopwatch"] = "clock", ["gamepad-radial-icon-minimapsettings"] = "tracking",
    ["Crosshair_PVP_128"] = "pvp", ["Crosshair_UnablePVP_128"] = "pvp",
    [3750314] = "emotes",
}
-- Daylight UI's own entry. The game has no way to add one, so it stands on a spot
-- the game leaves empty: the stick still points there, and nothing of the game's
-- happens when it lets go.
PadWheel.OWN = { page = 3, index = 3, art = DUI.MEDIA .. "pad-wheel-daylight.png", label = "Daylight UI" }

function PadWheel.ArtOf(seg)
    if seg.art then return seg.art end
    local key = seg.atlas
    if type(key) == "string" then
        key = key:gsub("%-down$", ""):gsub("%-disabled$", "")
    else
        key = seg.texture
    end
    local name = key ~= nil and PadWheel.ART[key]
    return name and (DUI.MEDIA .. "pad-wheel-" .. name .. ".png") or nil
end

-- The D-pad row's four labels under the wheel.
PadWheel.INDICATORS = { "IndicatorTop", "IndicatorRight", "IndicatorBottom", "IndicatorLeft" }

local function on() return ns.PadHud ~= nil and ns.PadHud.On() == true end

local function radial()
    local w = _G.GamepadRadial
    return type(w) == "table" and type(w.SegmentList) == "table" and w or nil
end

-- Where button i sits for radius r: east first, a step of 45 degrees turning left,
-- as the game lays out its segments.
function PadWheel.Spot(i, r)
    local a = math.rad((i - 1) * 45)
    return r * math.cos(a), r * math.sin(a)
end

local function lerp(a, b, p) return a + (b - a) * p end

-- ---------------------------------------------------------------------
-- Reading the game's wheel (reads only, one table reused)
-- ---------------------------------------------------------------------

local state = { index = 0, page = nil, paging = false, segs = {} }

local function shown(r) return type(r) == "table" and r.IsShown ~= nil and r:IsShown() == true end

-- One look: which segment is pointed (the game shows its highlight only then),
-- which page is current (the indicator holding the game's "current" picture;
-- none on the emote page), and per segment what it shows.
function PadWheel.Read()
    local w = radial()
    if not w then return nil end
    local idx = w.currentIndex
    state.index = (shown(w.SegmentHighlight) and type(idx) == "number") and idx or 0
    state.page, state.paging = nil, false
    -- The stick was pressed in: the game drops what was pointed without picking it.
    state.cancelled = w.isCancelled == true
    local inds = { w.PageIndicatorLeft, w.PageIndicatorCenter, w.PageIndicatorRight }
    for i, t in ipairs(inds) do
        if shown(t) then
            state.paging = true
            if t.GetAtlas and t:GetAtlas() == PadWheel.CURRENT_PAGE then state.page = i end
        end
    end
    for i, seg in ipairs(w.SegmentList) do
        local s = state.segs[i]
        if not s then
            s = {}
            state.segs[i] = s
        end
        s.shown = shown(seg)
        local icon = seg.SegmentIcon
        local atlas = icon and icon.GetAtlas and icon:GetAtlas() or nil
        if atlas == "" then atlas = nil end
        s.atlas = atlas
        s.texture = (not atlas and icon) and icon:GetTexture() or nil
        local label = seg.IconLabel and seg.IconLabel:GetText()
        s.label = type(label) == "string" and label or ""
        s.disabled = shown(seg.SegmentDisabled)
        -- A pulsing entry: the game flashes its picture's alpha and may hide it
        -- between beats. Daylight UI's button breathes with it.
        local a = icon and icon:GetAlpha() or 1
        if type(a) ~= "number" then a = 1 end
        s.alpha = shown(icon) and a or 0
        s.news = shown(seg.NotificationOverlay)
    end
    return state
end

-- ---------------------------------------------------------------------
-- Hiding the game's art and dressing its text, all of it put back when off
-- ---------------------------------------------------------------------

local hushed = {}   -- region -> the alpha it had
local masks = {}    -- texture -> the mask of ours that hides it
local covered = {}  -- texture -> true while the mask is on it
local dressed = {}  -- font string -> what it wore before

local function hush(r)
    if type(r) ~= "table" or not r.SetAlpha then return end
    if hushed[r] == nil then hushed[r] = r:GetAlpha() end
    r:SetAlpha(0)
end
local function unhush(r)
    local a = r and hushed[r]
    if a == nil then return end
    hushed[r] = nil
    r:SetAlpha(a)
end

-- A mask far off the picture leaves nothing of it drawn, whatever the game does
-- to its alpha, atlas, size or spot (the micro menu skin's way, Menus.lua).
local function cover(tex)
    if type(tex) ~= "table" or not tex.AddMaskTexture or covered[tex] then return end
    local m = masks[tex]
    if not m then
        local owner = tex:GetParent()
        m = owner:CreateMaskTexture()
        m:SetTexture("Interface\\Buttons\\WHITE8X8", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        m:SetSize(1, 1)
        m:SetPoint("BOTTOMRIGHT", owner, "TOPLEFT", -1000, 1000)
        masks[tex] = m
    end
    tex:AddMaskTexture(m)
    covered[tex] = true
end
local function uncover(tex)
    if not (tex and covered[tex]) then return end
    covered[tex] = nil
    tex:RemoveMaskTexture(masks[tex])
end

local function pack(...) return { n = select("#", ...), ... } end

local function dress(fs, size, ink)
    if type(fs) ~= "table" or not fs.SetFont then return end
    if not dressed[fs] then
        dressed[fs] = {
            font = pack(fs:GetFont()), obj = fs.GetFontObject and fs:GetFontObject() or nil,
            color = pack(fs:GetTextColor()),
            offset = pack(fs:GetShadowOffset()), shadow = pack(fs:GetShadowColor()),
        }
    end
    Style.DressText(fs, size)
    Style.InkText(fs, ink)
end
local function undress(fs)
    local t = fs and dressed[fs]
    if not t then return end
    dressed[fs] = nil
    Style.Untrack(fs)
    if t.obj then fs:SetFontObject(t.obj) end
    if type(t.font[1]) == "string" then fs:SetFont(t.font[1], t.font[2], t.font[3] or "") end
    if type(t.offset[1]) == "number" then fs:SetShadowOffset(t.offset[1], t.offset[2]) end
    if type(t.shadow[1]) == "number" then fs:SetShadowColor(t.shadow[1], t.shadow[2], t.shadow[3], t.shadow[4]) end
    if type(t.color[1]) == "number" then fs:SetTextColor(t.color[1], t.color[2], t.color[3], t.color[4]) end
end

-- The game's pieces of the wheel, by how each is hidden.
local function wheelParts(w)
    local alpha = { w.Background, w.PageIndicatorBackground, w.SegmentHighlight }
    local cas = w.ContextActionSelector
    if type(cas) == "table" then alpha[#alpha + 1] = cas.RadialSelectorBackground end
    local masked = { w.PageIndicatorLeft, w.PageIndicatorCenter, w.PageIndicatorRight }
    for _, seg in ipairs(w.SegmentList) do
        alpha[#alpha + 1] = seg.SegmentDisabled
        alpha[#alpha + 1] = seg.IconLabel
        masked[#masked + 1] = seg.SegmentIcon
    end
    local labels = {}
    if type(cas) == "table" then
        for _, key in ipairs(PadWheel.INDICATORS) do
            local ind = cas[key]
            if type(ind) == "table" and ind.Label then labels[#labels + 1] = ind.Label end
        end
    end
    return alpha, masked, labels
end

-- ---------------------------------------------------------------------
-- Daylight UI's ring
-- ---------------------------------------------------------------------

local holder
local buttons = {}
local pips = {}
local opening, openK = false, 1
local since, lastPage = 0, nil
local wheelOn = false

local function look() return ns.Skin.LookFor("padWheel") end

-- A shaped button's lit border is one color from the bars' painter. With a
-- gradient accent its outline runs from one end to the other, as a lit shell's does.
local function sweepLit(st)
    local lo, hi = Style.AccentPair()
    if lo and hi and st.shapeOuter and DUI.ShellGlow then DUI.ShellGlow.PaintOne(st.shapeOuter, lo, hi, 1) end
end

local function paintBorder(b)
    local A = DUI.ActionButtonLook
    if not A then return end
    local st = b.st
    A.PaintBorder(st, st.lit and A.LIT or st.rest or A.NORMAL)
    if st.lit then sweepLit(st) end
end

local function paintIcon(b)
    local st = b.st
    -- Daylight UI's pictures are painted: they keep their colors, and only gray out
    -- when the game has switched the entry off. The game's own are tinted.
    local c = st.disabled and Style.INK.OFF or ((st.lit or st.art) and Style.INK.VALUE) or Style.INK.LABEL
    st.icon:SetDesaturated(st.disabled or not st.art)
    st.icon:SetVertexColor(c[1], c[2], c[3])
    st.icon:SetAlpha(st.iconA * st.fade)
    local s = (st.art and PadWheel.ART_ICON or PadWheel.ICON) * st.cur.size / PadWheel.SIZE
    st.icon:SetSize(s, s)
end

local function paintHalo(b, a)
    local r, g, bl = Style.Accent()
    b.st.halo:SetVertexColor(r, g, bl, a)
end

-- The bars' round controller look on a plain frame (the OPie skin's way).
local function restyle(b)
    local A = DUI.ActionButtonLook
    if not A then return end
    local st = b.st
    local L = look()
    st.L = L
    A.StyleShellOpts(st.opts, L)
    Style.Shell(b)
    local T = Pixel.Px(b, A.BorderPx(L))
    st.face:ClearAllPoints()
    st.face:SetPoint("TOPLEFT", b, "TOPLEFT", T, -T)
    st.face:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -T, T)
    A.Shape(st, b, st.back, st.face, { st.shade }, {}, L)
    st.rest = A.BorderOf(L)
    paintBorder(b)
    paintIcon(b)
    paintHalo(b, st.cur.halo * openK)
end

local function makeButton(i)
    local A = DUI.ActionButtonLook
    local b = CreateFrame("Frame", nil, holder)
    b:EnableMouse(false)
    b:SetSize(PadWheel.SIZE, PadWheel.SIZE)
    -- Above the holder, so its shell (one level under the button) still covers
    -- the halo and guide ring drawn on the holder.
    b:SetFrameLevel(holder:GetFrameLevel() + 3)
    local st = { i = i, cur = { size = PadWheel.SIZE, r = PadWheel.R, a = 1, halo = 0 }, goal = {},
                 key = {}, fadeKey = {}, iconA = 1, fade = 1 }
    b.st = st
    st.opts = { noBevel = true, borderPx = function() return A.BorderPx(st.L or look()) end }
    st.back = Style.Shell(b, st.opts)
    -- The shape's mask and the shading follow this face; the entry's picture is
    -- smaller and sits in the middle.
    st.face = b:CreateTexture(nil, "ARTWORK", nil, 0)
    st.shade = b:CreateTexture(nil, "ARTWORK", nil, 3)
    st.shade:SetTexture(A.SHADE_FILE)
    st.shade:SetVertexColor(0, 0, 0, A.SHADE)
    st.shade:SetAllPoints(st.face)
    st.icon = b:CreateTexture(nil, "ARTWORK", nil, 1)
    st.icon:SetPoint("CENTER")
    st.icon:SetSize(PadWheel.ICON, PadWheel.ICON)
    st.icon:SetDesaturated(true)
    -- The entry's name under it, with Names always on. On the button, so it moves,
    -- grows away and fades with it.
    st.name = Style.Text(b, Style.SIZE.small, "CENTER")
    st.name:SetPoint("TOP", b, "BOTTOM", 0, -PadWheel.NAME_GAP)
    Style.InkText(st.name, "TEXT")
    st.name:Hide()
    st.halo = holder:CreateTexture(nil, "BACKGROUND", nil, 1)
    st.halo:SetTexture(PadWheel.GLOW)
    st.halo:SetBlendMode("ADD")
    st.halo:SetPoint("CENTER", b, "CENTER")
    restyle(b)
    b:Hide()
    return b
end

local function place(b)
    local st = b.st
    local c = st.cur
    local k = PadWheel.FROM + (1 - PadWheel.FROM) * openK
    local x, y = PadWheel.Spot(st.i, c.r * k)
    b:SetSize(c.size, c.size)
    b:ClearAllPoints()
    b:SetPoint("CENTER", holder, "CENTER", x, y)
    b:SetAlpha(c.a * openK)
    local s = (st.art and PadWheel.ART_ICON or PadWheel.ICON) * c.size / PadWheel.SIZE
    st.icon:SetSize(s, s)
    local h = c.size * PadWheel.HALO.grow
    st.halo:SetSize(h, h)
    paintHalo(b, c.halo * openK)
end

-- What a button aims for: bigger, further out and lit when pointed, dimmed
-- while another is, dimmer still when the game has switched it off.
local function goalOf(seg, i, index)
    local pointed = index == i
    local grow = pointed and not seg.disabled
    local a = 1
    if index ~= 0 and not pointed then a = PadWheel.REST_ALPHA end
    if seg.disabled then a = math.min(a, PadWheel.OFF_ALPHA) end
    return grow and PadWheel.SIZE * PadWheel.GROW or PadWheel.SIZE,
        grow and PadWheel.R + PadWheel.LIFT or PadWheel.R, a,
        grow and PadWheel.HALO.alpha or 0, grow
end

local function setIcon(b, seg)
    local st = b.st
    local art = PadWheel.ArtOf(seg)
    if art then
        if st.art == art then return false end
        st.art, st.atlas, st.tex = art, nil, nil
        st.icon:SetTexture(art)
        st.icon:SetTexCoord(0, 1, 0, 1)
        st.set = true
        return true
    end
    local hadArt = st.art ~= nil
    st.art = nil
    if seg.atlas then
        if st.atlas == seg.atlas and not hadArt then return false end
        st.atlas, st.tex = seg.atlas, nil
        st.icon:SetAtlas(seg.atlas)
        st.icon:SetTexCoord(0, 1, 0, 1)
    else
        local tex = seg.texture
        if st.tex == tex and not st.atlas and st.set and not hadArt then return false end
        st.atlas, st.tex = nil, tex
        st.icon:SetTexture(tex)
        local c = DUI.ActionButtonLook.CropOf(st.L or look())
        st.icon:SetTexCoord(c[1], c[2], c[3], c[4])
    end
    st.set = true
    st.icon:SetDesaturated(true)
    return true
end

local function ease(b, snap)
    local st = b.st
    local g, c = st.goal, st.cur
    if snap or not Motion.On() then
        Motion.Tween(st.key, 0, 0, 0)
        c.size, c.r, c.a, c.halo = g.size, g.r, g.a, g.halo
        place(b)
        return
    end
    local s0, r0, a0, h0 = c.size, c.r, c.a, c.halo
    Motion.Tween(st.key, 0, 1, Motion.FAST, function(p)
        c.size, c.r, c.a, c.halo = lerp(s0, g.size, p), lerp(r0, g.r, p), lerp(a0, g.a, p), lerp(h0, g.halo, p)
        place(b)
    end)
end

-- The page's pips: one per page, the current one wide in the accent.
local function paintPip(p, current)
    if current then
        Style.PaintAccent(p.tex, 1)
    else
        local c = Style.INK.LABEL
        p.tex:SetVertexColor(c[1], c[2], c[3], PadWheel.PIP.alpha)
    end
end

local function layoutPips()
    local P = PadWheel.PIP
    local total, n = 0, 0
    for _, p in ipairs(pips) do
        if p.on then total, n = total + p.w, n + 1 end
    end
    if n == 0 then return end
    local x = -(total + P.gap * (n - 1)) / 2
    for _, p in ipairs(pips) do
        if p.on then
            p.tex:SetSize(p.w, P.size)
            p.tex:ClearAllPoints()
            p.tex:SetPoint("LEFT", holder.pipRow, "CENTER", x, 0)
            x = x + p.w + P.gap
        end
    end
end

local function readPips(s, snap)
    local P = PadWheel.PIP
    for i, p in ipairs(pips) do
        local want = s.paging
        local current = want and s.page == i
        if want ~= p.on or current ~= p.current or snap then
            p.on, p.current = want, current
            p.tex:SetShown(want)
            if want then
                paintPip(p, current)
                local goal = current and P.wide or P.size
                if snap or not Motion.On() then
                    Motion.Tween(p, 0, 0, 0)
                    p.w = goal
                else
                    Motion.Tween(p, p.w, goal, Motion.FAST, function(v)
                        p.w = v
                        layoutPips()
                    end)
                end
            end
        end
    end
    layoutPips()
end

local function crossFade(b)
    local st = b.st
    if not Motion.On() then
        st.fade = 1
        return
    end
    st.fade = 0
    Motion.Tween(st.fadeKey, 0, 1, Motion.FAST, function(v)
        st.fade = v
        paintIcon(b)
    end)
end

-- Daylight UI's entry as a segment, when its page shows and the game has nothing
-- on its spot. The options window can't take the controller in a fight, so the
-- entry is off then, like one the game has switched off.
local ownSeg = { shown = true, alpha = 1, news = false }
local ownHeld = false
local function ownAt(s, i)
    local own = PadWheel.OWN
    if i ~= own.index or s.page ~= own.page then return nil end
    local seg = s.segs[i]
    if seg and seg.shown then return nil end
    ownSeg.art, ownSeg.label = own.art, own.label
    ownSeg.disabled = InCombatLockdown() == true
    return ownSeg
end

-- Letting the stick go on Daylight UI's entry opens the options window. The game
-- closes its wheel itself when a window takes the controller.
local function ownLook(s, fresh)
    local seg = ownAt(s, PadWheel.OWN.index)
    local held = seg ~= nil and not seg.disabled and s.index == PadWheel.OWN.index
    local was = ownHeld and not fresh
    ownHeld = held
    if was and not held and seg and s.index == 0 and not s.cancelled and DUI.OptionsPanel then
        DUI.OptionsPanel.Show()
    end
end

-- One pass: everything the game's wheel shows, onto Daylight UI's ring.
function PadWheel.Look(fresh)
    local s = PadWheel.Read()
    if not s or not holder then return end
    local paged = not fresh and lastPage ~= s.page
    lastPage = s.page
    local name = ""
    local names = DUI:Get("ActionBars", "padHud.wheelNames") == true
    for i, b in ipairs(buttons) do
        local seg = ownAt(s, i) or s.segs[i]
        local st = b.st
        if seg and seg.shown then
            if not b:IsShown() then b:Show() end
            local changed = setIcon(b, seg)
            if changed and paged then crossFade(b) end
            local size, r, a, halo, lit = goalOf(seg, i, s.index)
            local g = st.goal
            local moved = g.size ~= size or g.r ~= r or g.a ~= a or g.halo ~= halo
            g.size, g.r, g.a, g.halo = size, r, a, halo
            if moved or fresh then ease(b, fresh) end
            local iconA = seg.alpha < 1 and math.max(PadWheel.PULSE_FLOOR, seg.alpha) or 1
            if lit ~= st.lit or seg.disabled ~= st.disabled or iconA ~= st.iconA or changed or fresh then
                local relit = lit ~= st.lit
                st.lit, st.disabled, st.iconA = lit, seg.disabled, iconA
                if relit or fresh then paintBorder(b) end
                paintIcon(b)
            end
            if s.index == i then name = seg.label end
            -- Its own name eases over on a page change, as the middle's does.
            local own = names and seg.label or ""
            if st.name:IsShown() ~= names then st.name:SetShown(names) end
            if not names or fresh or not paged then
                st.name:SetText(own)
            else
                Motion.Swap(st.name, own)
            end
        elseif b:IsShown() then
            Motion.Tween(st.key, 0, 0, 0)
            b:Hide()
            paintHalo(b, 0)
            st.goal.size = nil
        end
    end
    if fresh then
        holder.name:SetText(name)
    else
        Motion.Swap(holder.name, name)
    end
    readPips(s, fresh)
    ownLook(s, fresh)
end

local function tick(_, dt)
    since = since + (dt or 0)
    if not opening and since < PadWheel.POLL then return end
    since = 0
    local fresh = opening
    opening = false
    if fresh then openK = Motion.On() and 0 or 1 end
    PadWheel.Look(fresh)
    if not fresh then return end
    if Motion.On() then
        Motion.Clock("padwheel", Motion.FAST, function(_, p)
            openK = Motion.Out(p)
            for _, b in ipairs(buttons) do place(b) end
        end)
    else
        Motion.Tween("padwheel", 0, 0, 0)
    end
end
local function tickSafe(self, dt) DUI.SafeCall(tick, self, dt) end

local function build(w)
    if holder then return end
    -- Only this frame of ours has a script, and only OnUpdate: it runs while the
    -- game shows its wheel and never inside the game's own show or hide.
    holder = CreateFrame("Frame", nil, w)
    PadWheel.holder = holder
    holder:SetSize(2, 2)
    holder:SetPoint("CENTER", w.Background, "CENTER", 0, 0)
    holder.guide = holder:CreateTexture(nil, "BACKGROUND", nil, 0)
    holder.guide:SetTexture(PadWheel.RING)
    holder.guide:SetSize(PadWheel.GUIDE.size, PadWheel.GUIDE.size)
    holder.guide:SetPoint("CENTER")
    holder.name = Style.Text(holder, Style.SIZE.title, "CENTER")
    holder.name:SetPoint("CENTER", holder, "CENTER", 0, 0)
    -- The pips sit where the game's three page dots are.
    holder.pipRow = CreateFrame("Frame", nil, holder)
    holder.pipRow:SetSize(2, 2)
    holder.pipRow:SetPoint("CENTER", w.PageIndicatorCenter, "CENTER", 0, 0)
    holder.pips = pips
    for i = 1, 3 do
        local tex = holder.pipRow:CreateTexture(nil, "ARTWORK")
        tex:SetTexture(PadWheel.PILL)
        tex:Hide()
        pips[i] = { tex = tex, w = PadWheel.PIP.size }
    end
    for i = 1, #w.SegmentList do buttons[i] = makeButton(i) end
    holder:SetScript("OnUpdate", tickSafe)
end

local function paintHolder()
    local c = Style.INK.LABEL
    holder.guide:SetVertexColor(c[1], c[2], c[3], PadWheel.GUIDE.alpha)
    Style.InkText(holder.name, "VALUE")
    for _, p in ipairs(pips) do
        if p.on then paintPip(p, p.current) end
    end
end

-- The game's wheel in Daylight UI's look.
function PadWheel.Apply()
    local w = radial()
    if not w then return end
    build(w)
    local alpha, masked, labels = wheelParts(w)
    for _, r in ipairs(alpha) do hush(r) end
    for _, t in ipairs(masked) do cover(t) end
    dress(w.HeaderText, Style.SIZE.title, "VALUE")
    for _, fs in ipairs(labels) do dress(fs, Style.SIZE.small, "TEXT") end
    paintHolder()
    holder:Show()
    wheelOn = true
    -- Switched on while open: the next look draws it all at once.
    if w:IsShown() then opening = true end
end

-- The game's own art, names and text back at once, also while open.
function PadWheel.Restore()
    local w = radial()
    if not w then return end
    local alpha, masked, labels = wheelParts(w)
    for _, r in ipairs(alpha) do unhush(r) end
    for _, t in ipairs(masked) do uncover(t) end
    undress(w.HeaderText)
    for _, fs in ipairs(labels) do undress(fs) end
    if holder then
        holder:Hide()
        Motion.Tween("padwheel", 0, 0, 0)
        for _, b in ipairs(buttons) do Motion.Tween(b.st.key, 0, 0, 0) end
    end
    wheelOn = false
end

-- Daylight UI's button i of the menu wheel (tests and the picture tool).
function PadWheel.Button(i) return buttons[i] end

-- ---------------------------------------------------------------------
-- The spell and pet wheels
-- ---------------------------------------------------------------------

local fly = {}          -- flyout -> { holder, halo, lit, alpha = { [button] = goal }, keys }
local hooked = {}       -- flyout -> true once its OnShow is followed
local flyHushed = {}    -- region -> the alpha it had

local function flyArt(f)
    local list = { f.Background, f.SelectionIndicator }
    if type(f.SelectionArrow) == "table" then list[#list + 1] = f.SelectionArrow.Texture end
    for _, t in ipairs(type(f.SlotBackdrops) == "table" and f.SlotBackdrops or {}) do list[#list + 1] = t end
    return list
end

local function flyButtons(f)
    return type(f.buttons) == "table" and f.buttons or {}
end

-- How much an empty place shows (0 = not at all).
function PadWheel.EmptyAlpha()
    local v = tonumber(DUI:Get("ActionBars", "padHud.wheelEmpty"))
    if not v then return PadWheel.EMPTY end
    return math.max(0, math.min(1, v))
end

-- The game marks each empty place of a spell or pet wheel with a backdrop circle
-- (shown where no button stands). Daylight UI hides those and puts an empty button
-- of its own look on each, as on the player's own wheels.
local function flySlots(f)
    return type(f.SlotBackdrops) == "table" and f.SlotBackdrops or {}
end

-- The icon inside the border again, after the game put it back in the middle at
-- its own size. Textures only, so it runs in a fight.
local function placeIcon(b)
    local icon = b.icon
    local parts = ns.Skin.GetParts(b)
    if type(icon) ~= "table" or not parts then return end
    local T = Pixel.Px(b, DUI.ActionButtonLook.BorderPx(parts.L or look()))
    icon:ClearAllPoints()
    icon:SetPoint("TOPLEFT", b, "TOPLEFT", T, -T)
    icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -T, T)
    if parts.shade then
        parts.shade:ClearAllPoints()
        parts.shade:SetAllPoints(icon)
    end
end

-- One of the game's buttons in the round controller look, as PadSkin dresses
-- the bars. A button never seen before waits for the fight to end: making its
-- look places and shows pieces the client won't allow on it then.
local function dressButton(b)
    if InCombatLockdown() then
        if ns.Skin.IsSkinned(b) then
            ns.Skin.Redress(b)
            placeIcon(b)
        else
            DUI.AfterCombat(function() if on() then PadWheel.DressAll() end end, "actionbars:padwheel")
        end
        return
    end
    ns.Skin.SetPad(b, true)
    ns.Skin.SetBar(b, "padWheel")   -- round whatever shape the bars' buttons take
    DUI.SafeCall(ns.Skin.Apply, b)
end

-- A hidden window shell of Daylight UI's: the disc takes every look setting from
-- it (background, opacity, border width and color, heavy band, gradient border,
-- shadow) through the same calls the windows paint with.
local styleFrame, styleOf
local function styleShell()
    if not styleOf then
        styleFrame = CreateFrame("Frame", nil, UIParent)
        styleFrame:SetSize(64, 64)
        styleFrame:Hide()
        styleOf = Style.Shell(styleFrame, { window = true })
    end
    return styleOf
end

local paintBack   -- below
-- The disc around the wheel's buttons: out to the farthest one's edge (the game
-- lays them out again as the wheel fills), its fill inside a border as wide as
-- the windows'.
local function fitBack(m, f)
    local cx, cy = f:GetCenter()
    local reach = 0
    local function reachOf(b)
        local bx, by = b:GetCenter()
        if cx and bx and b:IsShown() then
            local d = math.sqrt((bx - cx) ^ 2 + (by - cy) ^ 2) + (b:GetWidth() or 0) / 2
            if d > reach then reach = d end
        end
    end
    for _, b in ipairs(flyButtons(f)) do reachOf(b) end
    for _, c in ipairs(m.slots or {}) do reachOf(c) end
    if reach == 0 then reach = math.max(f:GetWidth() or 0, f:GetHeight() or 0) / 2 end
    local s = styleShell()
    local T = Style.ShellSweeps(s) > 0 and Pixel.Px(m.back, Style.BorderPx(styleFrame)) or 0
    local S = Pixel.Px(m.back, Style.ShellLook(s).shadowPx or 0)
    -- The fill clears the buttons by pad; the border sits outside it.
    local size = 2 * (reach + PadWheel.FLY_BACK.pad + T)
    if size == m.backSize and T == m.backEdge and S == m.backShadow then return end
    m.backSize, m.backEdge, m.backShadow = size, T, S
    m.back:SetSize(size, size)
    local one = Pixel.Px(m.back, 1)
    -- The shadow: a soft disc reaching S past the edge, cleared under the disc itself.
    m.back.shadow:SetSize(size + 4 * S, size + 4 * S)
    m.back.shadow.hole:SetSize(size, size)
    m.back.shadow:SetShown(S > 0)
    -- The outline from the edge in to the fill; the band 1 px in from each side of it.
    m.back.edge.hole:SetSize(size - 2 * T, size - 2 * T)
    m.back.band.hole:SetSize(size - 2 * T + 2 * one, size - 2 * T + 2 * one)
    m.back.band:ClearAllPoints()
    m.back.band:SetPoint("TOPLEFT", m.back, "TOPLEFT", one, -one)
    m.back.band:SetPoint("BOTTOMRIGHT", m.back, "BOTTOMRIGHT", -one, one)
    m.back.disc:ClearAllPoints()
    m.back.disc:SetPoint("TOPLEFT", m.back, "TOPLEFT", T, -T)
    m.back.disc:SetPoint("BOTTOMRIGHT", m.back, "BOTTOMRIGHT", -T, T)
end

-- The empty buttons follow the game's circles (shown where a place is empty),
-- as big as the wheel's buttons. Our own frames, so this runs in a fight too.
local function syncSlots(m, f)
    if not m.slots or #m.slots == 0 then return end
    local a = PadWheel.EmptyAlpha()
    local first = flyButtons(f)[1]
    local w = first and first:GetWidth() or 0
    for i, c in ipairs(m.slots) do
        local bd = flySlots(f)[i]
        local want = a > 0 and bd ~= nil and bd:IsShown() and ns.Skin.IsSkinned(c)
        if w > 0 and c:GetWidth() ~= w then c:SetSize(w, w) end
        if c:GetAlpha() ~= a then c:SetAlpha(a) end
        if c:IsShown() ~= want then c:SetShown(want) end
    end
end

local function flyLook(h)
    local m = h.fly
    local f = m.flyout
    syncSlots(m, f)
    fitBack(m, f)
    local sel = f.selection
    if type(sel) ~= "table" or sel.isSelected ~= true then sel = nil end
    local A = DUI.ActionButtonLook
    if sel == m.lit and not m.dirty then
        -- The bars' own painters may have put its resting border back meanwhile.
        local parts = sel and ns.Skin.GetParts(sel)
        if parts and A then
            A.PaintBorder(parts, A.LIT)
            sweepLit(parts)
        end
        return
    end
    m.dirty = nil
    local old = m.lit
    m.lit = sel
    -- The game put its own art back on the two buttons whose selection changed.
    for _, b in ipairs({ old or false, sel or false }) do
        if b and ns.Skin.IsSkinned(b) then
            ns.Skin.Redress(b)
            placeIcon(b)
        end
    end
    for _, b in ipairs(flyButtons(f)) do
        local parts = ns.Skin.GetParts(b)
        if parts and A then
            A.PaintBorder(parts, b == sel and A.LIT or parts.rest or A.NORMAL)
            if b == sel then sweepLit(parts) end
        end
        local goal = (sel and b ~= sel) and PadWheel.REST_ALPHA or 1
        local from = m.alpha[b] or 1
        m.alpha[b] = goal
        local key = m.keys[b]
        if not key then
            key = {}
            m.keys[b] = key
        end
        if from ~= goal and Motion.On() then
            Motion.Tween(key, from, goal, Motion.FAST, function(v) b:SetAlpha(v) end)
        elseif from ~= goal then
            Motion.Tween(key, 0, 0, 0)
            b:SetAlpha(goal)
        end
    end
    local r, g, bl = Style.Accent()
    local halo = m.halo
    if sel then
        halo:ClearAllPoints()
        halo:SetPoint("CENTER", sel, "CENTER", 0, 0)
        local s = (sel:GetWidth() or 32) * PadWheel.HALO.grow
        halo:SetSize(s, s)
        local from = old and PadWheel.HALO.alpha or 0
        if Motion.On() and from ~= PadWheel.HALO.alpha then
            Motion.Tween(m.haloKey, from, PadWheel.HALO.alpha, Motion.FAST, function(v)
                halo:SetVertexColor(r, g, bl, v)
            end)
        else
            Motion.Tween(m.haloKey, 0, 0, 0)
            halo:SetVertexColor(r, g, bl, PadWheel.HALO.alpha)
        end
    else
        Motion.Tween(m.haloKey, 0, 0, 0)
        halo:SetVertexColor(r, g, bl, 0)
    end
end
local function flyLookSafe(self) DUI.SafeCall(flyLook, self) end

-- Daylight UI's frame inside a flyout (tests and the picture tool).
function PadWheel.FlyHolder(f) return fly[f] and fly[f].holder end
-- The panel behind it.
function PadWheel.FlyBack(f) return fly[f] and fly[f].back end
-- The empty buttons over its empty places.
function PadWheel.FlySlots(f) return fly[f] and fly[f].slots or {} end

local function flyHolder(f)
    local m = fly[f]
    if m then return m end
    m = { flyout = f, alpha = {}, keys = {}, haloKey = {} }
    -- A plain frame of ours inside the flyout: it shows only while the game shows
    -- the flyout, and its OnUpdate is its only script.
    local h = CreateFrame("Frame", nil, f)
    h:SetAllPoints(f)
    h.fly = m
    m.holder = h
    m.halo = h:CreateTexture(nil, "BACKGROUND")
    m.halo:SetTexture(PadWheel.GLOW)
    m.halo:SetBlendMode("ADD")
    m.halo:SetVertexColor(1, 1, 1, 0)
    -- Under the flyout's buttons: at the flyout's own level, so they sit above it.
    local back = CreateFrame("Frame", nil, f)
    back:SetPoint("CENTER", f, "CENTER", 0, 0)
    -- Rings, not discs: each is cleared inside (a mask solid outside its circle),
    -- so the middle shows only the fill, as see-through as the windows'.
    local function ring(sub)
        local t = back:CreateTexture(nil, "BACKGROUND", nil, sub)
        t:SetTexture(PadWheel.FLY_BACK.art)
        t.hole = back:CreateMaskTexture()
        t.hole:SetTexture(PadWheel.FLY_BACK.hole, "CLAMPTOWHITE", "CLAMPTOWHITE")
        t.hole:SetPoint("CENTER", back, "CENTER", 0, 0)
        t:AddMaskTexture(t.hole)
        return t
    end
    back.shadow = back:CreateTexture(nil, "BACKGROUND", nil, -1)
    back.shadow:SetTexture(PadWheel.FLY_BACK.shadow)
    back.shadow:SetPoint("CENTER", back, "CENTER", 0, 0)
    back.shadow.hole = back:CreateMaskTexture()
    back.shadow.hole:SetTexture(PadWheel.FLY_BACK.hole, "CLAMPTOWHITE", "CLAMPTOWHITE")
    back.shadow.hole:SetPoint("CENTER", back, "CENTER", 0, 0)
    back.shadow:AddMaskTexture(back.shadow.hole)
    back.edge = ring(0)
    back.edge:SetAllPoints(back)
    -- A heavy border's warm band inside the dark outline, as the windows draw it.
    back.band = ring(1)
    back.disc = back:CreateTexture(nil, "BACKGROUND", nil, 2)
    back.disc:SetTexture(PadWheel.FLY_BACK.art)
    back:Hide()
    m.back = back
    -- An empty button over each of the game's empty-place circles: our own frames,
    -- anchored to the circles, so the game's layout places them.
    m.slots = {}
    for i, bd in ipairs(flySlots(f)) do
        local c = CreateFrame("Button", nil, h)
        c:SetSize(36, 36)
        c:SetPoint("CENTER", bd, "CENTER", 0, 0)
        c:EnableMouse(false)
        c.icon = c:CreateTexture(nil, "ARTWORK")
        c.icon:SetAllPoints()
        c.icon:Hide()
        c.cooldown = CreateFrame("Cooldown", nil, c, "CooldownFrameTemplate")
        c.cooldown:SetAllPoints(c.icon)
        c:Hide()
        m.slots[i] = c
    end
    h:SetScript("OnUpdate", flyLookSafe)
    fly[f] = m
    return m
end

-- A ring texture in one color, or swept along a pair of colors as the windows'
-- gradient border is.
local function paintRing(tex, c, pair, a)
    if pair and pair[1] and pair[2] and Style.Gradient then
        local lo, hi = pair[1], pair[2]
        tex:SetVertexColor(1, 1, 1, 1)
        Style.Gradient(tex, "HORIZONTAL", lo[1], lo[2], lo[3], a, hi[1], hi[2], hi[3], a)
    else
        tex:SetVertexColor(c[1], c[2], c[3], a)
    end
end

-- The disc in the windows' look, as it is now.
function paintBack(m, f)
    m.backSize = nil   -- border and shadow widths may have changed
    fitBack(m, f)
    local s = styleShell()
    local back = m.back
    local fill = Style.BackColor(nil)
    back.disc:SetVertexColor(fill[1], fill[2], fill[3], Style.BackAlpha(nil))
    local border, band, shadow = Style.RestColors(s)
    local ba, sweepBorder, sweepBand = Style.ShellSweeps(s)
    local heavy = Style.IsHeavy(s)
    back.edge:SetShown(ba > 0)
    paintRing(back.edge, border, sweepBorder, ba)
    back.band:SetShown(heavy and ba > 0)
    if heavy then paintRing(back.band, band, sweepBand, ba) end
    local look = Style.ShellLook(s)
    shadow = s.opts.shadowColor or shadow
    back.shadow:SetVertexColor(shadow[1], shadow[2], shadow[3], look.shadowAlpha or 0)
end

-- A look change (Appearance, a theme): the shown discs follow at once.
DUI.On("RepaintCore", function()
    for f, m in pairs(fly) do
        if m.back and m.back:IsShown() then DUI.SafeCall(paintBack, m, f) end
    end
end)

-- The disc is on (Controller › HUD: Panel behind the game's controller pop-ups).
function PadWheel.BackOn() return DUI:Get("ActionBars", "padHud.panels") ~= false end

-- Shows or hides a wheel's disc; a newly shown one fades in with the wheel's buttons.
local function showBack(m, f)
    if not PadWheel.BackOn() then m.back:Hide(); return end
    paintBack(m, f)
    m.back:SetFrameLevel(math.max(0, f:GetFrameLevel()))
    if not m.back:IsShown() then
        m.back:Show()
        Motion.Fade(m.back, 0, 1, Motion.FAST)
    end
end

-- The switch turned: a wheel open now follows at once.
DUI.On("SettingChanged", function(scope, path)
    if scope == "ActionBars" and path == "padHud.wheelEmpty" then
        for f, m in pairs(fly) do
            if m.holder:IsShown() then DUI.SafeCall(syncSlots, m, f); m.backSize = nil end
        end
        return
    end
    if scope ~= "ActionBars" or (path ~= "padHud.panels" and path ~= "padHud.enabled") then return end
    for f, m in pairs(fly) do
        if m.back and m.holder:IsShown() then DUI.SafeCall(showBack, m, f) end
    end
end)

-- A spell or pet wheel the game just opened (and laid out again) in the look.
function PadWheel.DressFlyout(f)
    if type(f) ~= "table" or not on() then return end
    for _, r in ipairs(flyArt(f)) do
        if type(r) == "table" and r.SetAlpha then
            if flyHushed[r] == nil then flyHushed[r] = r:GetAlpha() end
            r:SetAlpha(0)
        end
    end
    for _, b in ipairs(flyButtons(f)) do dressButton(b) end
    local m = flyHolder(f)
    for _, c in ipairs(m.slots) do dressButton(c) end
    syncSlots(m, f)
    m.holder:Show()
    showBack(m, f)
    m.dirty = true
end

function PadWheel.DressAll()
    for _, name in ipairs(PadWheel.FLYOUTS) do
        local f = _G[name]
        if type(f) == "table" and f.IsShown and f:IsShown() then PadWheel.DressFlyout(f) end
    end
end

local function undressFlyout(f, m)
    for _, r in ipairs(flyArt(f)) do
        local a = r and flyHushed[r]
        if a ~= nil then
            flyHushed[r] = nil
            r:SetAlpha(a)
        end
    end
    m.holder:Hide()
    m.back:Hide()
    for _, c in ipairs(m.slots or {}) do c:Hide() end
    Motion.Tween(m.haloKey, 0, 0, 0)
    m.halo:SetVertexColor(1, 1, 1, 0)
    for b in pairs(m.alpha) do
        Motion.Tween(m.keys[b], 0, 0, 0)
        b:SetAlpha(1)
        m.alpha[b] = nil
    end
    m.lit = nil
end

local function onFlyoutShow(f)
    if on() then PadWheel.DressFlyout(f) end
end

-- The flyout frames themselves, never a piece inside them: the game lays each
-- one out before showing it, so this runs right after its art went back on.
local function hookFlyouts()
    for _, name in ipairs(PadWheel.FLYOUTS) do
        local f = _G[name]
        if type(f) == "table" and f.HookScript and not hooked[f] then
            hooked[f] = true
            f:HookScript("OnShow", function(self) DUI.SafeCall(onFlyoutShow, self) end)
        end
    end
end

-- ---------------------------------------------------------------------
-- Switching
-- ---------------------------------------------------------------------

function PadWheel.Refresh()
    if on() then
        PadWheel.Apply()
        hookFlyouts()
        PadWheel.DressAll()
        return
    end
    -- Nothing to put back for a player who never had it on.
    if wheelOn then PadWheel.Restore() end
    for f, m in pairs(fly) do undressFlyout(f, m) end
end

local function opened()
    if not on() then return end
    if not wheelOn then PadWheel.Apply() end
    opening = true
end

-- The game hides the wheel at once; whatever was easing stops with it.
local function closed()
    Motion.Tween("padwheel", 0, 0, 0)
    for _, b in ipairs(buttons) do
        Motion.Tween(b.st.key, 0, 0, 0)
        Motion.Tween(b.st.fadeKey, 0, 0, 0)
        b.st.fade = 1
    end
    for _, p in ipairs(pips) do Motion.Tween(p, 0, 0, 0) end
    opening = false
end

local function listen()
    local reg = _G.EventRegistry
    if type(reg) ~= "table" or not reg.RegisterCallback then return end
    reg:RegisterCallback("Gamepad.ShowMainMenu", function() DUI.SafeCall(opened) end, PadWheel)
    reg:RegisterCallback("Gamepad.HideMainMenu", function() DUI.SafeCall(closed) end, PadWheel)
end
DUI.SafeCall(listen)

local function refreshSafe() DUI.SafeCall(PadWheel.Refresh) end
DUI.On("PadHudChanged", refreshSafe)
DUI.On("Login", refreshSafe)
DUI.RegisterEvent("PLAYER_ENTERING_WORLD", refreshSafe)
-- The game's controller addons may load after Daylight UI: their flyouts are
-- followed as soon as they exist.
DUI.RegisterEvent("ADDON_LOADED", function()
    if on() then DUI.SafeCall(hookFlyouts) end
end)

-- The accent and the look are read when painting: a change paints them again.
local function repaint()
    if not (on() and holder) then return end
    for _, b in ipairs(buttons) do restyle(b) end
    paintHolder()
    for f, m in pairs(fly) do
        if f.IsShown and f:IsShown() then m.dirty = true end
    end
end
DUI.On("StyleChanged", function() DUI.SafeCall(repaint) end)
DUI.On("ActionButtonLookChanged", function() DUI.SafeCall(repaint) end)
