-- Gives Hekili's recommendation icons the player's action bar look, read live
-- from DUI.ActionButtonLook like the OPie skin: border size, style, color,
-- corners, shadow and shape, and the keybind text. Changes there show on Hekili
-- at once (ActionButtonLookChanged). With the action bars module off, their
-- default look is used (the OPie skin's Fallback).
-- What Hekili shows stays Hekili's: what it recommends, its cooldown sweep,
-- glows, the out of range and unusable tint, the focus ring, captions, sizes,
-- spacing, zoom and positions.
-- How (Hekili Forever 0.12.1): Hekili:CreateDisplay(id) builds or rebuilds one
-- display (every option, profile or spec change) through its style's Build, and
-- leaves the style's buttons in HekiliDisplay<id>.Buttons. Its two styles are
-- Classic (buttons Hekili_<id>_B<i>) and Timeline (cells Hekili_<id>_TL<i>: a
-- round "now" cell, a "next" box and small cells on a lane, geometry in
-- display.styleFrames.timeline). The skin dresses a display after each build,
-- and after BuildUI, which also re-skins through Masque when that's loaded (the
-- Daylight look wins; the switch is how to keep Masque's).
-- The hooks are on Hekili's own functions, never a game object's.

local _, ns = ...
local DUI = DaylightUI
local secret = DUI.IsSecret
local Engine = ns.Engine
local Style, Pixel, Motion = DUI.Style, DUI.Pixel, DUI.Motion

local ADDON = "Hekili"

Engine.AddonSwitch({ key = "hekili", addon = ADDON, label = "Hekili",
    desc = "Its icons in your action bar look. What it recommends, its glows and its options stay Hekili's." })

local HekiliSkin = {
    WATCH = 0.05,      -- how often a display on screen is checked for a new top pick
    SWEEP_ALPHA = 0.55, -- the light that crosses a new top pick
    SWEEP_WIDTH = 0.6, -- its width, of the icon's
    LANE_PAD = 4,      -- the lane panel's room before the lane's first icon
    LANE_TAIL = 18,    -- and after the 10 s mark, angled end included
    LANE_SLANT = 14,   -- the angled end's cut
}
ns.HekiliSkin = HekiliSkin

local buttons = setmetatable({}, { __mode = "k" })  -- a Hekili button -> what the skin made on it
local displays = setmetatable({}, { __mode = "k" }) -- a Hekili display -> its lane panel and watcher
HekiliSkin.buttons, HekiliSkin.displays = buttons, displays

local TEXTS = { "Caption", "Label", "Targets", "DelayText", "Eta" }

-- The action bars' look kit, or their default look when they're off.
local function kit()
    local A = DUI.ActionButtonLook
    if type(A) == "table" then return A end
    return ns.OPieSkin.Fallback
end

local function isTimeline(d)
    local list = d.Buttons
    local b = type(list) == "table" and list[1]
    local name = type(b) == "table" and b.GetName and b:GetName()
    return type(name) == "string" and name:find("_TL%d+$") ~= nil
end

local function inset(region, b, px)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", b, "TOPLEFT", px, -px)
    region:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -px, px)
end

-- Hekili's own Cooldown and its Modern layer's swipe, both children of the button.
local function cooldownsOf(b)
    local list = {}
    for _, child in ipairs({ b:GetChildren() }) do
        if type(child) == "table" and child.GetObjectType and child:GetObjectType() == "Cooldown" then
            list[#list + 1] = child
        end
    end
    return list
end

-- Hekili's text in the Daylight font, at the size and color Hekili gave it. Its
-- size is read each time, since a rebuild may have changed it.
local function hekiliText(fs)
    if type(fs) ~= "table" or type(fs.GetFont) ~= "function" then return end
    local _, size = fs:GetFont()
    Style.DressText(fs, type(size) == "number" and size > 0 and size or nil)
end

-- The keybind as the action bars show it: font, size and color. Its spot stays
-- where the player put it in Hekili.
local function keyText(fs, A, L)
    if type(fs) ~= "table" then return end
    A.Text(fs, L.keybindSize)
    local c = L.keybindColor or Style.INK.LABEL
    DUI.Palette.Paint(fs, "SetTextColor", c, 1)
    fs:SetAlpha(L.keybind == false and 0 or 1)
end

-- kind: "square" (a Classic icon, the next box), "circle" (the now cell) or
-- "small" (a lane cell: a thin outline, never the heavy border).
function HekiliSkin.Button(b, A, L, kind)
    if type(b) ~= "table" or type(b.Texture) ~= "table" then return end
    local st = buttons[b]
    local small = kind == "small"
    if kind == "circle" then
        -- Without the action bars there are no shapes: the round cell keeps
        -- Hekili's own ring rather than wear a square frame.
        if A.Shape == ns.OPieSkin.Fallback.Shape then return end
        L = setmetatable({ shape = "circle" }, { __index = L })
    end
    if not st then
        st = { opts = small and { lean = true, borderPx = 1 } or { noBevel = true } }
        buttons[b] = st
        if not small then
            st.opts.borderPx = function() return st.A.BorderPx(st.L) end
            st.shade = b:CreateTexture(nil, "ARTWORK", nil, 1)
            st.clip = CreateFrame("Frame", nil, b)
            st.clip:SetClipsChildren(true)
            st.light = st.clip:CreateTexture(nil, "OVERLAY")
            st.light:SetTexture(DUI.Art(DUI.MEDIA .. "glow.png"))
            st.light:SetBlendMode("ADD")
            st.light:Hide()
        end
    end
    st.A, st.L = A, L
    if not small then A.StyleShellOpts(st.opts, L) end
    st.back = Style.Shell(b, st.opts)
    local px = Pixel.Px(b, small and 1 or A.BorderPx(L))
    inset(b.Texture, b, px)
    local cds = cooldownsOf(b)
    for _, cd in ipairs(cds) do inset(cd, b, px) end
    if type(b.Mask) == "table" then inset(b.Mask, b, px) end
    if type(b.Highlight) == "table" then inset(b.Highlight, b, px) end
    -- Hekili's own border goes; it shows it again on each build.
    if type(b.Backdrop) == "table" then b.Backdrop:SetAlpha(0) end
    if type(b.Border) == "table" then b.Border:SetAlpha(0) end
    if small then return end

    st.shade:SetTexture(DUI.Art(A.SHADE_FILE))
    st.shade:SetVertexColor(DUI.Style.Shade(A.SHADE))
    st.shade:SetAllPoints(b.Texture)
    if type(b.Mask) == "table" and not st.shadeMasked then
        st.shade:AddMaskTexture(b.Mask)
        st.shadeMasked = true
    end
    inset(st.clip, b, px)
    local top = b:GetFrameLevel() + 1
    for _, cd in ipairs(cds) do top = math.max(top, cd:GetFrameLevel()) end
    st.clip:SetFrameLevel(top + 1)
    st.light:SetHeight(b:GetHeight() or 0)
    A.Shape(st, b, st.back, b.Texture, { st.shade }, cds, L)
    st.rest = A.BorderOf(L)
    A.PaintBorder(st, (L.borderColor == "accent" and A.LIT) or st.rest or A.NORMAL)
end

-- A light crosses the icon once, when Hekili's top pick changes.
function HekiliSkin.Sweep(b)
    local st = buttons[b]
    if not st or not st.light then return end
    local w = st.clip:GetWidth() or 0
    Motion.Sweep(st.light, st.clip, { width = w * HekiliSkin.SWEEP_WIDTH, dur = Motion.FAST * 2,
        alpha = HekiliSkin.SWEEP_ALPHA, color = Style.INK.TEXT, inset = -w * HekiliSkin.SWEEP_WIDTH / 2,
        key = st.light })
end

local function timelineConf(d)
    local H = _G.Hekili
    local db = type(H) == "table" and type(H.DB) == "table" and H.DB.profile
    local list = type(db) == "table" and db.displays
    local conf = type(list) == "table" and list[d.id]
    return type(conf) == "table" and type(conf.timeline) == "table" and conf.timeline or nil
end

-- The timeline's lane on a dark Daylight panel with an angled end, and its
-- ruler in the label color. Classic has no panel.
function HekiliSkin.Lane(d, ds, on)
    local T = on and type(d.styleFrames) == "table" and d.styleFrames.timeline
    local tl = on and timelineConf(d)
    if type(T) ~= "table" or not tl or type(T.laneX0) ~= "number" or type(T.laneLength) ~= "number"
        or type(T.laneTop) ~= "number" or type(T.s) ~= "number" then
        if ds.lane then ds.lane:Hide() end
        ds.T = nil
        return
    end
    ds.T = T
    local lane = ds.lane
    if not lane then
        lane = CreateFrame("Frame", nil, d)
        ds.lane, ds.laneOpts = lane, { bgAlpha = 0.92 }
    end
    lane:SetFrameLevel(d:GetFrameLevel())
    local s, icon = T.s, tl.laneIconSize or 20
    local x = T.laneX0 - icon / 2 - HekiliSkin.LANE_PAD
    lane:ClearAllPoints()
    lane:SetPoint(T.pt or "TOPLEFT", d, T.pt or "TOPLEFT", (T.sx or 1) * x * s, -T.laneTop * s)
    lane:SetSize((T.laneLength + icon + HekiliSkin.LANE_PAD + HekiliSkin.LANE_TAIL) * s, (tl.laneHeight or 56) * s)
    Style.Shell(lane, ds.laneOpts)
    Style.Slant(lane, (T.sx or 1) < 0 and "left" or "right", HekiliSkin.LANE_SLANT)
    lane:SetShown(not T.cleared)
    local c = Style.INK.LABEL
    if type(T.base) == "table" then DUI.Palette.Paint(T.base, "SetColorTexture", c, 1) end
    if type(T.ticks) == "table" then
        for _, t in ipairs(T.ticks) do DUI.Palette.Paint(t, "SetColorTexture", c, 1) end
    end
end

-- While a display is on screen (Hekili's own display runs every frame then):
-- a new top pick gets the sweep, and the lane panel follows Hekili clearing
-- and filling the timeline.
local function watch(d, ds)
    if ds.watch then return end
    local w = CreateFrame("Frame", nil, d)
    ds.watch, ds.wait = w, 0
    w:SetScript("OnUpdate", Engine.Safe(HekiliSkin.def, function(_, elapsed)
        ds.wait = ds.wait - elapsed
        if ds.wait > 0 then return end
        ds.wait = HekiliSkin.WATCH
        if ds.lane and ds.T then ds.lane:SetShown(not ds.T.cleared) end
        local list = d.Buttons
        local b = type(list) == "table" and list[1]
        if type(b) ~= "table" or type(b.Texture) ~= "table" then return end
        local tex = b.Texture:GetTexture()
        if secret(tex) then ds.last = nil return end
        if tex ~= nil and ds.last ~= nil and tex ~= ds.last and b:IsVisible() then HekiliSkin.Sweep(b) end
        ds.last = tex
    end))
end

function HekiliSkin.Dress(d)
    if type(d) ~= "table" or type(d.Buttons) ~= "table" then return end
    local ds = displays[d]
    if not ds then
        ds = {}
        displays[d] = ds
    end
    local A = kit()
    local L = A.Look()
    local tl = isTimeline(d)
    for i, b in ipairs(d.Buttons) do
        if type(b) == "table" then
            local kind = tl and (i == 1 and "circle" or i >= 3 and "small" or "square") or "square"
            HekiliSkin.Button(b, A, L, kind)
            keyText(b.Keybinding, A, L)
            for _, k in ipairs(TEXTS) do hekiliText(b[k]) end
        end
    end
    HekiliSkin.Lane(d, ds, tl)
    watch(d, ds)
end

function HekiliSkin.DressAll()
    local H = _G.Hekili
    local db = type(H) == "table" and type(H.DB) == "table" and H.DB.profile
    if type(db) == "table" and type(db.displays) == "table" then
        for id in pairs(db.displays) do HekiliSkin.Dress(_G["HekiliDisplay" .. tostring(id)]) end
    end
    hekiliText(_G.HekiliNotificationText)
end

Engine.Register({ key = "hekili", pack = "addons", addon = ADDON, switch = "hekili", label = "Hekili",
    thirdParty = true, apply = function(_, def)
    local H = _G.Hekili
    if type(H) ~= "table" or type(H.CreateDisplay) ~= "function" then return false end
    HekiliSkin.def = def
    hooksecurefunc(H, "CreateDisplay", Engine.Safe(def, function(_, id)
        HekiliSkin.Dress(_G["HekiliDisplay" .. tostring(id)])
    end))
    if type(H.BuildUI) == "function" then hooksecurefunc(H, "BuildUI", Engine.Safe(def, HekiliSkin.DressAll)) end
    HekiliSkin.DressAll()
    DUI.On("ActionButtonLookChanged", Engine.Safe(def, HekiliSkin.DressAll))
    DUI.On("StyleChanged", Engine.Safe(def, HekiliSkin.DressAll))
end })
