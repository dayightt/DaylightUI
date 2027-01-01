-- Extra parts a group button can carry besides the frame itself: the dispel
-- icon in a corner, the whole-frame dispel highlight (border, tint and a soft
-- glow around the frame) and buffs on the frame. Used by raid tiles and party
-- buttons. The client's aura containers fill them (Auras.DISPEL_FILTER, or
-- GP.DISPEL_ALL_FILTER), so no aura is read and they work in combat.

local _, ns = ...
local DUI = DaylightUI
local isSecret = DUI.IsSecret
local UF, Style, Pixel = ns.UF, DUI.Style, DUI.Pixel

local GP = {}
ns.GroupParts = GP

-- A debuff you can dispel: one small icon in the tile's top-right corner,
-- edged in its dispel type's color. Filled by the client's aura container.
GP.DISPEL_FILTER = ns.Auras.DISPEL_FILTER

local function dispelLayout(size)
    return { layoutIndex = 1, elementWidth = size, elementHeight = size, elementSpacing = 0, lineSpacing = 0 }
end

-- With "only mine" off, the same icon takes any debuff that has a dispel type,
-- whoever can remove it. It's a second group, so the filter doesn't have to
-- change. Plain HARMFUL also took debuffs with no type at all (a bonus XP
-- debuff sat in the dispel corner); the client judges DISPELLABLE itself, so it
-- holds in a fight too.
GP.DISPEL_ALL_FILTER = "HARMFUL|DISPELLABLE"

-- The glow uses the shell's soft shadow art (Media/shadow.png, a corner whose
-- solid core fills its inner half), cropped to the fading half and drawn in
-- ADD, so the dispel color lights the tile's edge and fades out GLOW_PX past
-- it. Crops are { left, right, top, bottom } with the outside always toward
-- the art's clear end. The edges use a single line of it.
GP.GLOW_ART = DUI.MEDIA .. "shadow.png"
GP.GLOW_PX = 6
GP.GLOW_KEYS = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT", "TOP", "BOTTOM", "LEFT", "RIGHT" }
GP.GLOW_COORDS = {
    TOPLEFT = { 0, 0.5, 0, 0.5 }, TOPRIGHT = { 0.5, 0, 0, 0.5 },
    BOTTOMLEFT = { 0, 0.5, 0.5, 0 }, BOTTOMRIGHT = { 0.5, 0, 0.5, 0 },
    TOP = { 0.99, 1, 0, 0.5 }, BOTTOM = { 0.99, 1, 0.5, 0 },
    LEFT = { 0, 0.5, 0.99, 1 }, RIGHT = { 0.5, 0, 0.99, 1 },
}

-- The same crops, in the form the client takes them.
local GLOW_CROPS = {}
for key, c in pairs(GP.GLOW_COORDS) do GLOW_CROPS[key] = { left = c[1], right = c[2], top = c[3], bottom = c[4] } end

-- The whole-tile highlight: a tint over the health bar and a border around the
-- tile, both colored by the debuff's dispel type. owner is the frame they
-- belong to: the glow's aura button, so the client colors and shows them, or
-- a sample tile's own frame. The border sits under the portrait with the glow
-- (GP.MakeGlow); the tint has its own container over the health bar.
function GP.MakeHighlight(owner)
    local function tex(layer)
        local t = owner:CreateTexture(nil, layer)
        t:SetTexture("Interface\\Buttons\\WHITE8x8")
        t:Hide()
        return t
    end
    local hl = { tint = tex("BACKGROUND"), strips = {}, glow = {} }
    for i = 1, 4 do hl.strips[i] = tex("BORDER") end
    return hl
end

-- The glow's eight pieces on owner (a glow button or a sample's glow frame).
function GP.MakeGlow(owner)
    local glow = {}
    for _, key in ipairs(GP.GLOW_KEYS) do
        local t = owner:CreateTexture(nil, "BACKGROUND", nil, -8)
        t:SetTexture(GP.GLOW_ART)
        t:SetTexCoord(unpack(GP.GLOW_COORDS[key]))
        t:SetBlendMode("ADD")
        t:Hide()
        glow[key] = t
    end
    return glow
end

-- How far a tile's own pieces reach above its top and below its bottom:
-- its style's name row and power line (UF.Layout's f.hitTop, f.foot, 0 in a
-- style without them), so the glow and target outline wrap all of it.
function GP.Reach(b)
    return b.hitTop or 0, b.foot or 0
end

-- How far an end's outer line sits past the tile's side at the top and bottom
-- of the reach (negative is inward). 0, 0 for a straight end. Continues the
-- tile's angle over Ribbon's row and line, like the target outline.
local function endLean(sl, end_, H, up, down)
    if not sl or not (sl.side == end_ or sl.side == "both") then return 0, 0 end
    local cut = sl.cut or 0
    if cut <= 0 or type(H) ~= "number" or H <= 0 then return 0, 0 end
    local slope = cut / H
    if sl.under == end_ or sl.under == "both" then return -cut - slope * up, slope * down end
    return slope * up, -cut - slope * down
end

-- Lays the glow's pieces around tile b, reaching G past its edges (and past
-- Ribbon's row and line). An angled end's light is one strip leaning along the
-- cut with its far corners sheared (like the target outline's angled end), its
-- corners at the cut's two ends.
local function placeGlow(glow, b, G)
    local up, down = GP.Reach(b)
    local sl, H = Style.GetSlant(b), b:GetHeight()
    local lt, lb = endLean(sl, "left", H, up, down)
    local rt, rb = endLean(sl, "right", H, up, down)
    for _, t in pairs(glow) do t:ClearAllPoints() end
    for _, key in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do glow[key]:SetSize(G, G) end
    glow.TOPLEFT:SetPoint("BOTTOMRIGHT", b, "TOPLEFT", -lt, up)
    glow.BOTTOMLEFT:SetPoint("TOPRIGHT", b, "BOTTOMLEFT", -lb, -down)
    glow.TOPRIGHT:SetPoint("BOTTOMLEFT", b, "TOPRIGHT", rt, up)
    glow.BOTTOMRIGHT:SetPoint("TOPLEFT", b, "BOTTOMRIGHT", rb, -down)
    glow.TOP:SetPoint("BOTTOMLEFT", b, "TOPLEFT", -lt, up)
    glow.TOP:SetPoint("TOPRIGHT", b, "TOPRIGHT", rt, G + up)
    glow.BOTTOM:SetPoint("TOPLEFT", b, "BOTTOMLEFT", -lb, -down)
    glow.BOTTOM:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", rb, -G - down)
    -- The sides: a strip G across (wider by the slope when leaning), from the
    -- end's inner corner outward. The corner that sticks out is sheared to it.
    -- Vertices: 1 upper left, 2 lower left, 3 upper right, 4 lower right.
    local Hr = (type(H) == "number" and H or 0) + up + down
    for _, e in ipairs({ { glow.LEFT, "LEFT", lt, lb, -1 }, { glow.RIGHT, "RIGHT", rt, rb, 1 } }) do
        local t, P, top, bottom, sign = e[1], e[2], e[3], e[4], e[5]
        local lean = top - bottom
        local w = Hr > 0 and G * math.sqrt(Hr * Hr + lean * lean) / Hr or G
        local inner = math.min(top, bottom)
        local O = P == "LEFT" and "RIGHT" or "LEFT"
        t:SetPoint("TOP" .. O, b, "TOP" .. P, sign * inner, up)
        t:SetPoint("BOTTOM" .. O, b, "BOTTOM" .. P, sign * inner, -down)
        t:SetWidth(w)
        for i = 1, 4 do DUI.SafeCall(t.SetVertexOffset, t, i, 0, 0) end
        local pair = lean > 0 and { 1, 3 } or { 2, 4 }
        for _, i in ipairs(pair) do DUI.SafeCall(t.SetVertexOffset, t, i, sign * math.abs(lean), 0) end
    end
end

-- Lays the glow around tile b and shows it if cfg asks for it.
function GP.StyleGlow(glow, b, cfg)
    placeGlow(glow, b, Pixel.Px(b, GP.GLOW_PX))
    local on = cfg.dispelGlow == true
    for _, t in pairs(glow) do t:SetShown(on) end
end

-- Anchors the highlight to tile b and shows the parts cfg asks for.
function GP.StyleHighlight(hl, b, cfg)
    local mode = cfg.dispelHighlight
    local tintOn = mode == "tint" or mode == "both"
    local borderOn = mode == "border" or mode == "both"
    -- Hidden when off, since the client only shows what it was told to color.
    hl.tint:SetAlpha(cfg.dispelAlpha or 0.3)
    hl.tint:SetShown(tintOn)
    local T = Pixel.Px(b, Style.BorderPx(b))
    local s = hl.strips
    -- On an angled tile the edges stop where the cut starts, and the angled end
    -- has no straight edge since a strip can't follow the slant.
    local cut = b.cut or 0
    local cr = (b.spec and b.spec.slant == "right") and cut or 0
    for _, t in ipairs(s) do t:ClearAllPoints() end
    s[1]:SetPoint("TOPLEFT", b, "TOPLEFT"); s[1]:SetPoint("TOPRIGHT", b, "TOPRIGHT", -cr, 0); s[1]:SetHeight(T)
    s[2]:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT"); s[2]:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -cr, 0); s[2]:SetHeight(T)
    s[3]:SetPoint("TOPLEFT", b, "TOPLEFT"); s[3]:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT"); s[3]:SetWidth(T)
    s[4]:SetPoint("TOPRIGHT", b, "TOPRIGHT"); s[4]:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT"); s[4]:SetWidth(T)
    for i, t in ipairs(s) do t:SetShown(borderOn and not (i == 4 and cr > 0)) end
    if next(hl.glow) then GP.StyleGlow(hl.glow, b, cfg) end
    hl.tint:ClearAllPoints()
    hl.tint:SetPoint("TOPLEFT", b.health or b, "TOPLEFT")
    hl.tint:SetPoint("BOTTOMRIGHT", b.health or b, "BOTTOMRIGHT", -cr, 0)
end

-- Everything that shapes a tile's dispel buttons, as one text: a layout leaves a
-- button already styled from the same one alone. The client makes ten a group and
-- each registers up to twelve textures, so doing it twice was most of a tile's cost.
function GP.DispelKey(b, cfg)
    local sl = Style.GetSlant(b)
    local up, down = GP.Reach(b)
    return table.concat({ tostring(cfg.showDispel == true), tostring(cfg.dispelHighlight), tostring(cfg.dispelAlpha),
        tostring(cfg.dispelGlow == true), Style.DispelStamp(ns.Auras.DispelColor), Pixel.Px(b, Style.BorderPx(b)),
        Pixel.Px(b, GP.GLOW_PX), tostring(b.cut), tostring(b.spec and b.spec.slant), tostring(sl and sl.side),
        tostring(sl and sl.under), tostring(sl and sl.cut), tostring(b:GetHeight()), up, down,
        tostring(b.health ~= nil) }, "|")
end
local dressed = setmetatable({}, { __mode = "k" })   -- button -> the key it was last styled from

function GP.InitDispel(btn, b, withoutType)
    ns.Auras.TileMouse(btn, false)
    local edge = btn:CreateTexture(nil, "BACKGROUND")
    edge:SetTexture("Interface\\Buttons\\WHITE8x8")
    edge:SetAllPoints(btn)
    local w = ns.Auras.DEBUFF_BORDER
    DUI.Palette.Paint(edge, "SetVertexColor", w, 1)
    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    btn:SetIcon(icon)
    btn.dispelEdge, btn.dispelIcon = edge, icon
    btn.withoutType = withoutType
    b.dispelBtns[#b.dispelBtns + 1] = btn
    -- Size and style now. The button locks once this returns, and a tile made
    -- in a battleground stays locked all match (IsForbidden won't help, it
    -- isn't locked yet at this point). Its group is added by LayoutDispel after
    -- b.dispelCfg is set.
    local cfg = b.dispelCfg
    if not cfg and b.group then cfg = b.group:Config() end
    if cfg then
        local size = tonumber(cfg.dispelSize) or 10
        btn:SetSize(size, size)
        if DUI.SafeCall(GP.StyleDispelParts, btn, b, cfg) then dressed[btn] = GP.DispelKey(b, cfg) end
    end
end

-- Tells the client what to color: the corner icon's edge if asked for, and the
-- border. Parts that are off stay hidden and unregistered.
function GP.StyleDispelButton(btn, b, cfg)
    -- A forbidden button is left alone. LayoutDispel already waits out the
    -- restrictions that lock them.
    if btn.IsForbidden then
        if btn:IsForbidden() ~= false then return end
    end
    return DUI.SafeCall(btn.glow and GP.StyleGlowParts or GP.StyleDispelParts, btn, b, cfg)
end

function GP.StyleDispelParts(btn, b, cfg)
    if btn.ClearDispelTypeTextures then btn:ClearDispelTypeTextures() end
    btn.dispelEdge:SetShown(cfg.showDispel == true)
    btn.dispelIcon:SetAlpha(cfg.showDispel and 1 or 0)
    if cfg.showDispel then ns.Auras.RegisterDispelEdge(btn, btn.dispelEdge, btn.withoutType) end
end

-- Whether the glow's container is needed: it carries the glow and the border.
local function borderOn(cfg)
    local mode = cfg.dispelHighlight
    return mode == "border" or mode == "both"
end

-- One glow button (its group is added by LayoutDispel while the glow or the
-- border is on): the glow's pieces and the border's strips round the tile,
-- colored by the client, all under the portrait.
function GP.InitGlow(btn, b, withoutType)
    ns.Auras.TileMouse(btn, false)
    btn:SetSize(8, 8)
    btn.glow = GP.MakeGlow(btn)
    btn.highlight = GP.MakeHighlight(btn)
    btn.withoutType = withoutType
    b.glowBtns[#b.glowBtns + 1] = btn
    -- Style it now, like InitDispel, since the button locks when this returns.
    local cfg = b.dispelCfg
    if not cfg and b.group then cfg = b.group:Config() end
    if cfg and DUI.SafeCall(GP.StyleGlowParts, btn, b, cfg) then dressed[btn] = GP.DispelKey(b, cfg) end
end

function GP.StyleGlowParts(btn, b, cfg)
    GP.StyleGlow(btn.glow, b, cfg)
    local hl = btn.highlight
    if hl then
        GP.StyleHighlight(hl, b, cfg)
        hl.tint:Hide()  -- the tint has its own container (CreateTint)
    end
    if btn.ClearDispelTypeTextures then btn:ClearDispelTypeTextures() end
    local reg, wt = ns.Auras.RegisterDispelEdge, btn.withoutType
    -- From the settings, never IsShown: a registered strip's IsShown is secret.
    if hl and borderOn(cfg) then
        for _, t in ipairs(hl.strips) do reg(btn, t, wt) end
    end
    if cfg.dispelGlow ~= true then return end
    for key, t in pairs(btn.glow) do reg(btn, t, wt, GP.GLOW_ART, GLOW_CROPS[key]) end
end

-- Adds a group to one of the tile's own containers the first time it's needed.
-- The client builds its buttons at that point, from b.dispelCfg. Returns true
-- when the group exists.
local function addGroup(c, key, filter, size, init, candidates)
    if c.dluiGroups[key] then return true end
    local ok = pcall(function()
        c:AddAuraGroup(key, filter, {
            sortMethod = AuraContainerSortMethod.ExpirationOnly,
            sortDirection = AuraContainerSortDirection.Normal,
            maxFrameCount = 0, layout = dispelLayout(size), initializeFrame = init, candidateFilters = candidates,
        })
    end)
    if ok then c.dluiGroups[key] = true end
    return ok
end

-- One of the tile's own containers, or nothing on a client without them.
local function newBox(b)
    local ok, c = pcall(CreateFrame, "AuraContainer", nil, b, "CustomAuraContainerTemplate")
    if not ok or not c then return end
    c:EnableMouse(false)
    return c
end

-- The corner icon's container. Its groups (only mine, or any with a type) are
-- added by LayoutDispel when needed.
function GP.CreateDispel(b)
    local c = newBox(b)
    if not c then return end
    c:SetFrameLevel(b:GetFrameLevel() + 8)
    c.dluiGroups = {}
    b.dispelBtns = {}
    b.dispel = c
end

GP.DISPEL_GROUPS = { dispel = { GP.DISPEL_FILTER, true }, dispelAll = { GP.DISPEL_ALL_FILTER, false } }
GP.TINT_GROUPS = { tint = { GP.DISPEL_FILTER, true }, tintAll = { GP.DISPEL_ALL_FILTER, false } }

-- The tint: a second container whose single button is a tile-sized wash over
-- the health bar. The client ignores opacity on the texture it colors, so the
-- strength comes from the container's own alpha.
function GP.CreateTint(b)
    local c = newBox(b)
    if not c then return end
    c:SetFrameLevel((b.health or b):GetFrameLevel() + 1)
    c:SetAlpha(0.3)
    -- The wash covers the health bar up to an angled end's cut
    -- (GP.LayoutDispel re-points it on every layout).
    b.tintArea = CreateFrame("Frame", nil, b)
    b.tintArea:SetAllPoints(b.health or b)
    c.dluiGroups = {}
    b.tint = c
end

-- The glow and the border: a third container just above the tile (the target
-- outline's level) so the portrait and name tab lie over them. On the corner
-- icon's container they drew over the portrait.
GP.GLOW_GROUPS = { glow = { GP.DISPEL_FILTER, true }, glowAll = { GP.DISPEL_ALL_FILTER, false } }
function GP.CreateGlow(b)
    local c = newBox(b)
    if not c then return end
    c:SetFrameLevel(b:GetFrameLevel() + 1)
    c.dluiGroups = {}
    b.glowBtns = {}
    b.glowBox = c
end

-- A big defensive's light: the tile's edge and a soft glow round it while one is
-- on them (auras.defensives.edge). It has a container of its own, just above the
-- tile like the dispel glow, and follows the icons' filter and aura lists, so both
-- always show for the same buffs. Made the first time it's switched on.
local DEF_LOOK = { dispelGlow = true }
GP.DEF_GLOW = 0.42   -- the glow's strength, the line's is full
-- A line one pixel thick, one in from the tile's own edge, along an angled end too.
local function placeEdge(s, b)
    local px = Pixel.Px(b, 1)
    local sl, H = Style.GetSlant(b), b:GetHeight()
    local cut = sl and type(H) == "number" and H > 0 and sl.cut or 0
    local function lean(end_)
        if cut <= 0 or (sl.side ~= end_ and sl.side ~= "both") then return 0, 0 end
        if sl.under == end_ or sl.under == "both" then return cut, 0 end
        return 0, cut
    end
    local lt, lb = lean("left")
    local rt, rb = lean("right")
    for _, t in ipairs(s) do t:ClearAllPoints(); t:Show() end
    s[1]:SetPoint("TOPLEFT", b, "TOPLEFT", lt + px, -px); s[1]:SetPoint("TOPRIGHT", b, "TOPRIGHT", -rt - px, -px); s[1]:SetHeight(px)
    s[2]:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", lb + px, px); s[2]:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -rb - px, px); s[2]:SetHeight(px)
    for i, e in ipairs({ { "LEFT", lt, lb, 1 }, { "RIGHT", rt, rb, -1 } }) do
        local t, P, atTop, atBottom, sign = s[i + 2], e[1], e[2], e[3], e[4]
        t:SetPoint("TOP" .. P, b, "TOP" .. P, sign * px, -px)
        t:SetPoint("BOTTOM" .. P, b, "BOTTOM" .. P, sign * px, px)
        t:SetWidth(cut > 0 and px * math.sqrt(H * H + cut * cut) / H or px)
        -- Vertices: 1 upper left, 2 lower left, 3 upper right, 4 lower right.
        for v = 1, 4 do
            local off = (v == 1 or v == 3) and atTop or atBottom
            DUI.SafeCall(t.SetVertexOffset, t, v, sign * off, 0)
        end
    end
end
local function defensiveKey(b)
    local c = b.defColor
    local sl = Style.GetSlant(b)
    local up, down = GP.Reach(b)
    return table.concat({ tostring(c and c[1]), tostring(c and c[2]), tostring(c and c[3]), Pixel.Px(b, 1),
        Pixel.Px(b, GP.GLOW_PX), tostring(sl and sl.side), tostring(sl and sl.under), tostring(sl and sl.cut),
        tostring(b:GetHeight()), up, down }, "|")
end
function GP.StyleDefensive(btn, b)
    local color = b.defColor
    GP.StyleGlow(btn.glow, b, DEF_LOOK)
    placeEdge(btn.highlight.strips, b)
    if not color then return end
    for _, t in ipairs(btn.highlight.strips) do t:SetVertexColor(color[1], color[2], color[3], 1) end
    for _, t in pairs(btn.glow) do t:SetVertexColor(color[1], color[2], color[3], GP.DEF_GLOW) end
end

function GP.LayoutDefensive(b, cfg)
    local AG = ns.AuraGroups
    local def = AG.BY_KEY.defensives
    local g = type(cfg.auras) == "table" and cfg.auras.defensives
    local on = type(g) == "table" and g.edge ~= false and AG.ActiveKey(def, cfg.auras) or nil
    local c = b.defBox
    if not c then
        if not on or InCombatLockdown() then return end
        c = newBox(b)
        if not c then return end
        c:SetFrameLevel(b:GetFrameLevel() + 1)
        c:SetPoint("TOPLEFT", b, "TOPLEFT")
        c:SetSize(8, 8)
        c.dluiKind, c.dluiGroups, b.defBtns, b.defBox = def.kind, {}, {}, c
        if type(b.unitToken) == "string" then ns.Auras.Point(c, b.unitToken) end
    end
    if type(g) == "table" and type(g.edgeColor) == "table" then b.defColor = g.edgeColor end
    ns.AuraLists.Use(c, ns.AuraLists.FromGroup(type(g) == "table" and g or {}))
    for _, kg in ipairs(ns.Auras.KINDS[def.kind].groups) do
        local lit = on ~= nil and (kg.key == on or kg.with == on)
        if lit then
            addGroup(c, kg.key, kg.filter, 8, function(btn)
                ns.Auras.TileMouse(btn, false)
                btn:SetSize(8, 8)
                btn.glow, btn.highlight = GP.MakeGlow(btn), GP.MakeHighlight(btn)
                b.defBtns[#b.defBtns + 1] = btn
                if DUI.SafeCall(GP.StyleDefensive, btn, b) then dressed[btn] = defensiveKey(b) end
            end, ns.AuraLists.Filters(c, kg))
        end
        if c.dluiGroups[kg.key] then ns.Auras.SetGroupCount(c, kg.key, lit and 1 or 0, kg.filter) end
    end
    DUI.AfterRestrictions(function()
        local key = defensiveKey(b)
        for _, btn in ipairs(b.defBtns) do
            if dressed[btn] ~= key then dressed[btn] = DUI.SafeCall(GP.StyleDefensive, btn, b) and key or nil end
        end
    end, "defensive:" .. tostring(b))
end

-- A sample tile's light, up while its sample defensive icon shows.
function GP.ShowDefensiveSample(b, cfg)
    local f = b.sampleDef
    if not f then return end
    local g = type(cfg.auras) == "table" and cfg.auras.defensives
    local c, icon
    if not b.noAuras then c = b.sampleSet and b.sampleSet.defensives end
    if c then icon = c.pool and c.pool[1] end
    local on = type(g) == "table" and g.edge ~= false and icon ~= nil and icon:IsShown() == true and c:IsShown() == true
    if on then
        b.defColor = g.edgeColor
        GP.StyleDefensive(f, b)
    end
    f:SetShown(on)
end

-- One tint button (its group is added by LayoutDispel while the tint is on).
function GP.InitTint(btn, b, withoutType)
    ns.Auras.TileMouse(btn, false)
    btn:SetSize(8, 8)
    local t = btn:CreateTexture(nil, "BACKGROUND")
    t:SetTexture("Interface\\Buttons\\WHITE8x8")
    -- Fills the area frame. Once the client colors the texture it becomes
    -- forbidden to addon code, so layouts move the area instead.
    t:SetAllPoints(b.tintArea)
    ns.Auras.RegisterDispelEdge(btn, t, withoutType)
end

-- Sizes the corner icon and points the container at the tile's unit.
function GP.LayoutDispel(b, cfg)
    local c = b.dispel
    if not c then return end
    local size = cfg.dispelSize
    local T = Pixel.Px(b, Style.BorderPx(b))
    local spot = cfg.dispelPos or "topright"
    UF.PlaceSpot(c, b, b, spot, T + UF.CornerPad(b, spot) - 1, T, cfg.dispelX, cfg.dispelY)
    c:SetSize(size, size)
    -- Before the counts below, since a count can build a button styled from this.
    b.dispelCfg = cfg
    -- Only the group in use is added, and its buttons are built then from cfg.
    local on = cfg.showDispel and 1 or 0
    local mine = cfg.dispelOnlyMine ~= false
    for key, n in pairs({ dispel = mine and on or 0, dispelAll = mine and 0 or on }) do
        local g = GP.DISPEL_GROUPS[key]
        if n > 0 then
            addGroup(c, key, g[1], size, function(btn) GP.InitDispel(btn, b, g[2]) end)
        end
        if c.dluiGroups[key] then
            DUI.SafeCall(c.SetAuraGroupLayout, c, key, dispelLayout(size))
            ns.Auras.SetGroupCount(c, key, n, g[1])
        end
    end
    local t = b.tint
    if t then
        local mode = cfg.dispelHighlight
        local tintOn = (mode == "tint" or mode == "both") and 1 or 0
        t:SetPoint("TOPLEFT", b, "TOPLEFT")
        t:SetSize(8, 8)
        t:SetAlpha(cfg.dispelAlpha or 0.3)
        for key, n in pairs({ tint = mine and tintOn or 0, tintAll = mine and 0 or tintOn }) do
            local g = GP.TINT_GROUPS[key]
            if n > 0 then
                addGroup(t, key, g[1], 8, function(btn) GP.InitTint(btn, b, g[2]) end)
            end
            if t.dluiGroups[key] then
                DUI.SafeCall(t.SetAuraGroupLayout, t, key, dispelLayout(8))
                ns.Auras.SetGroupCount(t, key, n, g[1])
            end
        end
    end
    local gb = b.glowBox
    if gb then
        local glowOn = (cfg.dispelGlow == true or borderOn(cfg)) and 1 or 0
        gb:SetPoint("TOPLEFT", b, "TOPLEFT")
        gb:SetSize(8, 8)
        for key, n in pairs({ glow = mine and glowOn or 0, glowAll = mine and 0 or glowOn }) do
            local g = GP.GLOW_GROUPS[key]
            if n > 0 then
                addGroup(gb, key, g[1], 8, function(btn) GP.InitGlow(btn, b, g[2]) end)
            end
            if gb.dluiGroups[key] then
                DUI.SafeCall(gb.SetAuraGroupLayout, gb, key, dispelLayout(8))
                ns.Auras.SetGroupCount(gb, key, n, g[1])
            end
        end
    end
    -- The tint stops where an angled end's cut starts.
    local cr = (b.spec and b.spec.slant == "right") and (b.cut or 0) or 0
    local area = b.tintArea
    if area then
        area:ClearAllPoints()
        area:SetPoint("TOPLEFT", b.health or b, "TOPLEFT")
        area:SetPoint("BOTTOMRIGHT", b.health or b, "BOTTOMRIGHT", -cr, 0)
    end
    -- The client locks its aura buttons while auras are secret (combat, a PvP
    -- match, a boss). They get the new look once that lifts.
    DUI.AfterRestrictions(function()
        local key = GP.DispelKey(b, b.dispelCfg)
        for _, list in ipairs({ b.dispelBtns, b.glowBtns or {} }) do
            for _, btn in ipairs(list) do
                if dressed[btn] ~= key then
                    dressed[btn] = GP.StyleDispelButton(btn, b, b.dispelCfg) and key or nil
                end
            end
        end
    end, "dispel:" .. tostring(b))
end

local function pointAt(c, unit) ns.Auras.Point(c, unit) end

-- Points every aura container on the button at its unit and refreshes.
function GP.PointAuras(b)
    if type(b.unitToken) ~= "string" then return end
    pointAt(b.dispel, b.unitToken)
    pointAt(b.tint, b.unitToken)
    pointAt(b.glowBox, b.unitToken)
    pointAt(b.defBox, b.unitToken)
    ns.AuraGroups.SetUnit(b.auraSet, b.unitToken)
end

-- From the range ticker: "only mine" buffs, and every debuff group that
-- filters by flags (dispel corner, tint, glow, crowd control), rest while the
-- unit is out of sight range. A secret answer leaves them as they are.
function GP.UpdateBuffsSeen(b)
    if type(b.unitToken) ~= "string" then return end
    local seen = UnitIsVisible(b.unitToken)
    if isSecret(seen) then return end
    seen = seen == true
    ns.Auras.SetBuffsSeen(b.auraSet and b.auraSet.buffs, seen)
    ns.Indicators.SetSeen(b.auraSet, seen)
    ns.AuraGroups.SetSeen(b.auraSet, seen)
    ns.Auras.SetSeen(b.dispel, seen)
    ns.Auras.SetSeen(b.tint, seen)
    ns.Auras.SetSeen(b.glowBox, seen)
    ns.Auras.SetSeen(b.defBox, seen)
end

-- Your target's tile: a thin ring just outside its border so it never covers
-- health, threat red or a dispel border, in the accent or a custom color
-- (targetMark, targetMarkColor, targetMarkCustom). The ring is a border-only
-- shell, so it gets the tile's rounded corners and angled end. It sits under
-- the portrait and the aura rows.
GP.MARK_PX = 2
function GP.MakeTargetMark(b)
    local f = CreateFrame("Frame", nil, b)
    f:SetFrameLevel(b:GetFrameLevel() + 1)
    f:EnableMouse(false)
    f.ring = Style.Shell(f, { borderPx = GP.MARK_PX, flat = true, noBackground = true, noBevel = true,
        shadowAlpha = 0, noCutFill = true, around = function() return Style.GetShell(b) end })
    -- Its corner caps would fill around the tile's corners from above
    -- everything, covering the portrait.
    if f.ring then f.ring.over:Hide() end
    -- The angled end: one strip a border thick, its far end sheared along the
    -- cut (like the shell's own shadows lean).
    f.cutEdge = {}
    for _, side in ipairs({ "left", "right" }) do
        local t = (f.ring or f):CreateTexture(nil, "BORDER", nil, 0)
        t:SetTexture("Interface\\Buttons\\WHITE8x8")
        t:Hide()
        f.cutEdge[side] = t
    end
    f:SetAlpha(0)
    f:Hide()
    b.targetMark = f
    return f
end

-- Places the ring around tile b, continuing its angle, and paints it from cfg.
function GP.LayoutTargetMark(b, cfg)
    local f = b.targetMark
    if not f then return end
    b.markOn = cfg.targetMark ~= false
    local T = Pixel.Px(b, GP.MARK_PX)
    -- Same angle as the tile: its cut over a frame 2T taller, and around
    -- Ribbon's row and line too (GP.Reach). Being taller above, the angled end
    -- moves out by as much as the slope runs over the row, so the line passes
    -- the tile's corner the same way it would without it.
    local up, down = GP.Reach(b)
    local sl = Style.GetSlant(b)
    local side, cut, under = sl and sl.side, sl and sl.cut or 0, sl and sl.under
    local H = b:GetHeight()
    local angled = side and cut > 0 and type(H) == "number" and H > 0
    local slope = angled and cut / H or 0
    -- A flipped end's outermost point is at the bottom, so there it's the reach
    -- below the tile that pushes it out.
    local function out(end_)
        if side ~= end_ and side ~= "both" then return 0 end
        return slope * ((under == end_ or under == "both") and down or up)
    end
    local outL, outR = out("left"), out("right")
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", b, "TOPLEFT", -T - outL, T + up)
    f:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", T + outR, -T - down)
    local ringH = angled and H + 2 * T + up + down or 0
    local cutR = angled and slope * ringH or 0
    if angled then
        Style.Slant(f, side, cutR, nil, under)
    elseif Style.GetSlant(f) then
        Style.Slant(f, nil, 0)
    elseif f.ring then
        Style.LayoutShell(f.ring)
    end
    local s = f.ring
    if not s then return end
    local c = cfg.targetMarkCustom
    local custom = cfg.targetMarkColor == "custom" and type(c) == "table"
    if custom then
        Style.SetShellColors(s, { c[1], c[2], c[3] }, nil, nil)
    else
        -- A gradient accent sweeps along it.
        Style.LightShell(s)
    end
    GP.LayoutCutEdges(f, angled and side, cutR, under, T, custom and c, angled and ringH)
    if not b.markOn then
        b.markWas, b.markA = nil, nil
        f:SetAlpha(0)
        f:Hide()
    end
end

-- The ring's angled end(s): a strip T thick (wider by the slope) at the end's
-- outer corner, its other end sheared in by the cut. Painted like the shell's
-- side there: the custom color, the gradient accent's end on that side, or the
-- accent. H is the ring's height (the tile's plus two borders).
function GP.LayoutCutEdges(f, side, cut, under, T, custom, H)
    local lo, hi = Style.AccentPair()
    local a = DUI:Get("general", "borderAlpha") or 1
    for _, end_ in ipairs({ "left", "right" }) do
        local t = f.cutEdge[end_]
        local on = (side == end_ or side == "both") and type(H) == "number" and H > 0
        if on then
            local w = T * math.sqrt(H * H + cut * cut) / H
            local P = end_:upper()
            local sign = end_ == "right" and -1 or 1
            t:ClearAllPoints()
            t:SetPoint("TOP" .. P, f, "TOP" .. P, 0, 0)
            t:SetPoint("BOTTOM" .. P, f, "BOTTOM" .. P, 0, 0)
            t:SetWidth(w)
            -- 1 upper left, 2 lower left, 3 upper right, 4 lower right. The
            -- corner sticking out is the top one, or the bottom one at an end
            -- leaning under.
            local inTop = under == end_ or under == "both"
            for i = 1, 4 do DUI.SafeCall(t.SetVertexOffset, t, i, 0, 0) end
            local pair = inTop and { 1, 3 } or { 2, 4 }
            for _, i in ipairs(pair) do DUI.SafeCall(t.SetVertexOffset, t, i, sign * cut, 0) end
            if custom then
                DUI.Palette.Paint(t, "SetVertexColor", custom, a)
            elseif lo then
                local e = end_ == "left" and lo or hi
                DUI.Palette.Paint(t, "SetVertexColor", e, a)
            else
                local r, g, bl = Style.Accent()
                t:SetVertexColor(r, g, bl, a)
            end
        end
        t:SetShown(on == true)
    end
end

-- Shows the outline while the tile's unit is your target. In a battleground
-- the answer can be secret, and the client then sets the alpha from it.
function GP.UpdateTargetMark(b)
    local f = b.targetMark
    if not f or not b.markOn then return end
    -- Its fade's key and step, made once: every target change asks every tile.
    local key = b.markKey
    if not key then
        key = "tmark:" .. tostring(b)
        b.markKey = key
        b.markStep = function(a)
            b.markA = a
            f:SetAlpha(a)
        end
        -- Faded out, it's hidden: an outline left shown at alpha 0 on every
        -- member once targeted still went into each tile's drawing.
        b.markDone = function()
            if b.markWas == false then f:Hide() end
        end
    end
    local unit = b.unitToken
    local ok, is = false, nil
    if type(unit) == "string" then ok, is = true, UnitIsUnit(unit, "target") end
    if ok and isSecret(is) then
        b.markWas, b.markA = nil, nil
        DUI.Motion.Tween(key, 0, 0, 0)   -- stops a plain fade
        f:Show()
        f:SetAlphaFromBoolean(is, 1, 0)
        return
    end
    local want = ok and is == true
    if want == b.markWas then return end
    b.markWas = want
    f:Show()
    -- Start from wherever a running fade left it (a quick target hop).
    DUI.Motion.Tween(key, b.markA or 0, want and 1 or 0, DUI.Motion.FAST, b.markStep, b.markDone)
end

-- Every group tile, on a target change.
function GP.UpdateTargetMarks()
    for _, b in ns.Group.Buttons() do GP.UpdateTargetMark(b) end
end
