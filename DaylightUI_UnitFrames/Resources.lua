-- Retail's class resources (Holy Power, combo points, runes, soul shards, chi,
-- arcane charges, essence, stagger, soul fragments, Ebon Might, the extra mana
-- bar). The game draws them on its own player frame, which Daylight UI hides,
-- so each one your class can have gets a row here: its own settings table
-- (resources.<kind>), unlock handle, fade, draw-order entry and options card.
-- A row sits on the player frame (above it, or below under the power bar), on
-- the personal display, or on its own, where a Cooldown Manager group can hang
-- from it like from a power bar on its own.
-- Nothing here is made or listens on WoW: Forever, or for a class without one.
--
-- A row is a line of pips; a bar resource is a row of one pip spanning its
-- whole range. The count goes whole into every pip's status bar, so a secret
-- count fills the right pips with no comparing.

local _, ns = ...
local DUI = DaylightUI
local Style, Pixel = DUI.Style, DUI.Pixel
local K = ns.ResourceKinds

local Res = {}
ns.Resources = Res

Res.HEIGHT = K.HEIGHT  -- a pip's height
Res.GAP = K.GAP        -- between pips
Res.CLEAR = 3         -- between the row and the frame it sits on
Res.INSET = 16        -- a row matching its frame's width is this much narrower
Res.BORDER_PX = K.BORDER_PX   -- a pip's border while it has none of its own
Res.TEXT_MIN = 8      -- a number sized to fit never goes smaller
Res.TEXT_PAD = 4
Res.DEAD_ALPHA = 0.5  -- bar resources while you are dead, as the game's
Res.RUNE_DIM = 0.45   -- a recharging rune that can't be timed
Res.READY_LIFT = 0.45 -- how far holy power's ready pips move toward white
Res.CHARGED_EMPTY = 0.5
Res.STAGGER_POLL = 0.1
Res.HOME_Y, Res.HOME_STEP = -150, 16

Res.rows = {}     -- kind id -> row, only the kinds your class can have
Res.order = {}    -- the same rows in the kinds' order

local isSecret = DUI.IsSecret
local WHITE = "Interface\\Buttons\\WHITE8x8"

function Res.KeyFor(id) return "unitframes.res." .. id end
-- Its key in the player frame's draw order (Layers.lua).
function Res.PartKey(id) return "res" .. string.upper(string.sub(id, 1, 1)) .. string.sub(id, 2) end
function Res.FadeKey(id) return "UnitFrames.res." .. id end
function Res.Path(id) return "resources." .. id end
function Res.GradientKey(kind) return kind.gradient or ("RES_" .. string.upper(kind.id)) end
function Res.MediaOf(id) return Res.MEDIA[id] end

-- Each resource's own bar texture, background and font, like a cast bar's.
Res.MEDIA = {}
for _, kind in ipairs(DUI.IS_RETAIL and K.LIST or {}) do
    local id, key = "uf.res." .. kind.id, Res.Path(kind.id)
    DUI.Media.RegisterBar(id, "UnitFrames", key .. ".media.bar", key .. ".media.barBack")
    DUI.Media.RegisterSlot(id .. ".font", "UnitFrames", key .. ".media.font", "font")
    Res.MEDIA[kind.id] = { bar = id, font = id .. ".font" }
end

-- The Gradients page's pairs, one per resource, on retail only.
if DUI.IS_RETAIL then
    local G = DUI.Gradients
    G.GROUPS[#G.GROUPS + 1] = { id = "resources", label = "Class resources",
        desc = "Used when a class resource's color is set to One gradient." }
    for _, kind in ipairs(K.LIST) do
        if not kind.gradient then
            G.Register(Res.GradientKey(kind), { group = "resources", label = kind.label, lo = kind.pair[1], hi = kind.pair[2] })
        end
    end
end

-- The power bar's rows that have no twin on a resource, each with why. The
-- options test reads this: any other power row without a twin fails it.
Res.NO_TWIN = {
    powerPercentSign = "a resource's text is a count, there is no percent format",
    ["parts.power.layer"] = "a resource's Layer row sits with the other parts' on the Player page",
}
-- A power bar row's key (the part after "player.") and its key here.
Res.TWINS = {
    showPower = "enabled", powerAt = "anchor", powerWidth = "width", powerHeight = "height",
    ["media.power"] = "media.bar", ["media.powerBack"] = "media.barBack", ["media.powerFont"] = "media.font",
    colorPower = "colorMode", colorPowerCustom = "color", colorPowerGradient = "customGradient",
    backPower = "back", backPowerBright = "backBright", backPowerColor = "backColor", backPowerAlpha = "backAlpha",
    glowPower = "shell", powerSlant = "slant", powerSlantBoth = "slantOuter",
    powerSlantUnder = "slantUnder", powerSlantUnderLeft = "slantUnderOuter",
    powerOwnAngle = "ownAngle", powerLean = "lean",
    showPowerText = "showText", powerFormat = "textFormat", hideFullPower = "textHideFull",
    powerTextPos = "textPos", powerTextX = "textX", powerTextY = "textY", ["playerText.power"] = "textSize",
    powerOwnFade = "ownFade", powerFade = "fade", ["barFx.power"] = "barFx",
}
-- Rows a kind leaves out, each with why (the options card hides them).
function Res.Lacks(kind, key)
    if kind.pips and (string.find(key, "^text") or key == "showText" or key == "media.font") then
        return "the game shows no number on points, only on its bars"
    end
    if not kind.power and (key == "textHideFull" or key == "fade.empty" or key == "fade.full") then
        return "only a resource with a power type has a full and an empty the game can judge"
    end
    if kind.shape == "aura" and (key == "textFormat" or key == "textHideFull") then
        return "its text is the time left, written by the game"
    end
    if not kind.pips and key == "gap" then return "one bar has no gaps" end
    return nil
end

local function settings()
    local db = ns.module and ns.module.db
    return db and db.resources, db
end

-- Building

local function reader(id)
    return DUI.BarFx.Reader(function()
        local all = settings()
        return all and all[id] and all[id].barFx
    end)
end

local function overlay(pip, slot, lo, hi)
    local o = Style.Bar(pip, nil, slot)
    o:SetMinMaxValues(lo, hi)
    o:SetValue(0)
    o:SetAllPoints(pip.bar)
    o:SetFrameLevel(pip.bar:GetFrameLevel() + 1)
    local back = Style.BarBack(o)
    if back then back:SetAlpha(0) end
    Style.Clip(pip, o:GetStatusBarTexture(), "inner")
    o:Hide()
    return o
end

local function makePip(r, i)
    local kind, slot = r.kind, Res.MEDIA[r.kind.id].bar
    local pip = CreateFrame("Frame", nil, r)
    Style.Shell(pip, { borderPx = Res.BORDER_PX, noBevel = true })
    pip.bar = Style.Bar(pip, nil, slot)
    pip.bar:SetMinMaxValues(i - 1, i)
    pip.bar:SetValue(0)
    Style.Slant(pip, nil, 0)
    Style.Clip(pip, pip.bar:GetStatusBarTexture(), "inner")
    Style.Clip(pip, Style.BarBack(pip.bar), "inner")
    DUI.BarFx.Track(pip.bar, "power", nil, "player", nil, r.fxReader)
    if kind.shape == "pips" then
        -- Fills only at the last point, so the whole row can change color at
        -- max points without reading the count.
        pip.full = overlay(pip, slot, 0, 1)
    end
    if kind.readyAt then pip.ready = overlay(pip, slot, 0, 1) end
    if kind.refill then
        -- The essence coming back, filled by the client's timer.
        pip.refill = overlay(pip, slot, 0, 1)
        pip.refill:SetFrameLevel(pip.bar:GetFrameLevel())
    end
    if kind.steps then
        -- Stagger past each threshold while its value is secret.
        pip.steps = { [2] = overlay(pip, slot, 0, 1), [3] = overlay(pip, slot, 0, 1) }
        pip.steps[3]:SetFrameLevel(pip.bar:GetFrameLevel() + 2)
    end
    r.all[i] = pip
    return pip
end

-- The row's pips for n points: made as needed, the rest put away.
local function ensurePips(r, n)
    for i = 1, n do
        local pip = r.all[i] or makePip(r, i)
        r.pips[i] = pip
        pip:Show()
    end
    for i = n + 1, #r.all do
        r.all[i]:Hide()
        r.pips[i] = nil
    end
    if not r.lights then DUI.Gradients.ComboSweep(r) end
end

local function makeRow(kind, player)
    local id = kind.id
    local holder = CreateFrame("Frame", "DaylightUIResource_" .. id, UIParent)
    ns.UF.LiftPiece(holder, player)
    holder:SetSize(200, Res.HEIGHT)
    holder:Hide()
    local r = CreateFrame("Frame", nil, player)
    r.kind, r.id, r.holder, r.player = kind, id, holder, player
    r.all, r.pips, r.runes = {}, {}, {}
    r.fxReader = reader(id)
    r.over = CreateFrame("Frame", nil, r)
    r.over:SetAllPoints(r)
    r.text = Style.Text(r.over, 10, "CENTER", Res.MEDIA[id].font)
    r.text:Hide()
    r:Hide()
    holder.resourceRow = r
    holder.fadeOf = player
    -- With the player frame's other pieces: its strata, and its fade while the
    -- row has none of its own.
    local pieces = player.pieces
    if pieces then pieces[#pieces + 1] = holder end
    Res.rows[id] = r
    Res.order[#Res.order + 1] = r
    DUI.Movers.Register(holder, Res.KeyFor(id), kind.label,
        kind.home or { "CENTER", nil, "CENTER", 0, Res.HOME_Y - (#Res.order - 1) * Res.HOME_STEP },
        -- Only on its own is it a piece to move, or one a Cooldown Manager group can follow.
        { active = function() return r.shown == true and r.at == "free" end })
    return r
end

-- Whether a row has left the player frame's fade for its own (Units.lua asks).
function Res.FadesAlone(r)
    if not (r and r.at == "free") then return false end
    local cfg = r.cfg
    if cfg and cfg.ownFade == true then return true end
    return DUI.Fade.GroupOf("UnitFrames", Res.Path(r.id) .. ".fade") ~= nil
end

-- Painting

local function rgbOf(c, fallback)
    if type(c) == "table" and type(c[1]) == "number" then return c end
    return fallback
end

local function lift(x, v) return x + (1 - x) * v end

-- The color a resource has in the game: by spec for runes, by form for
-- Devourer, the step for stagger.
local function ownColor(r)
    local kind = r.kind
    if kind.specColors then
        local s = K.Spec()
        return kind.specColors[s or 0] or kind.color
    end
    if kind.formColor and r.form then return kind.formColor end
    if kind.steps then return kind.steps[r.step or 1] end
    return kind.color
end

local function paintBack(bar, look, r, g, b)
    bar.backLook = look
    ns.UF.SetBackColor(bar, r, g, b)
end

-- Paints every pip from the row's settings. colorMode: type (the resource's
-- own color), color, blend (color to full color along the row), class,
-- gradient (the Gradients page's pair), points (a pair per point),
-- customGradient (your own colors along the row).
function Res.Paint(r)
    local cfg, kind, G = r.cfg, r.kind, DUI.Gradients
    if not cfg then return end
    local mode = cfg.colorMode or "type"
    local n = #r.pips
    local col = rgbOf(cfg.color, kind.color)
    local full = rgbOf(cfg.fullColor, G.COMBO_FULL)
    local fr, fg, fb = Style.Soften(full[1], full[2], full[3])
    local red = cfg.fullRed == true
    local own = mode == "customGradient" and G.Stops(cfg.customGradient)
    if mode == "customGradient" and not own then mode = "gradient" end
    if (mode == "blend" or mode == "points") and not kind.pips then mode = "color" end
    local look = ns.UF.BackLook(cfg, "")
    for i, pip in ipairs(r.pips) do
        local bar = pip.bar
        Style.SetBarGradient(bar, false)
        Style.ClearBarStops(bar)
        local key, cr, cg, cb, lo, hi
        if own then
            lo = { Style.StopsAt(own, n > 1 and (i - 1) / n or 0) }
            hi = { Style.StopsAt(own, n > 1 and i / n or 1) }
            cr, cg, cb = (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2, (lo[3] + hi[3]) / 2
            if G.Flat() then lo, hi = nil, nil end
        elseif mode == "gradient" then
            key = Res.GradientKey(kind)
        elseif mode == "points" then
            key = G.Has("COMBO_" .. i) and ("COMBO_" .. i) or Res.GradientKey(kind)
        elseif mode == "class" then
            cr, cg, cb = Style.ClassColor(Res.class)
        elseif mode == "blend" then
            local t = n > 1 and (i - 1) / (n - 1) or 0
            cr, cg, cb = Style.Soften(col[1] + (full[1] - col[1]) * t, col[2] + (full[2] - col[2]) * t, col[3] + (full[3] - col[3]) * t)
        elseif mode == "color" then
            cr, cg, cb = Style.Soften(col[1], col[2], col[3])
        else
            local c = ownColor(r)
            cr, cg, cb = Style.Soften(c[1], c[2], c[3])
        end
        local pair
        if key then
            G.Paint(bar, key)
            cr, cg, cb = G.Mid(key)
            pair = pip.keyPair or {}
            pip.keyPair = pair
            pair[1], pair[2] = G.Colors(key)
        elseif lo and CreateColor then
            Style.PaintBarStops(bar, { lo, hi }, nil, "HORIZONTAL")
            pair = pip.ownPair
            if not pair then
                pair = { CreateColor(0, 0, 0, 1), CreateColor(0, 0, 0, 1) }
                pip.ownPair = pair
            end
            local a, z = pair[1], pair[2]
            a.r, a.g, a.b, a.a = lo[1], lo[2], lo[3], 1
            z.r, z.g, z.b, z.a = hi[1], hi[2], hi[3], 1
        else
            Style.SetBarColor(bar, cr, cg, cb)
        end
        -- What the fill shows, so the gained-point flash can return to it.
        pip.color, pip.pair = { cr, cg, cb }, pair
        if kind.shape == "pips" and i == n and red then
            bar:SetStatusBarColor(fr, fg, fb, 1)
            pip.color, pip.pair = { fr, fg, fb }, nil
        end
        local br, bg, bb = cr, cg, cb
        -- A rogue's charged point: its own color, half as bright while empty.
        if r.charged and r.charged[i] then
            local c = rgbOf(cfg.chargedColor, kind.color)
            br, bg, bb = Style.Soften(c[1], c[2], c[3])
            Style.SetBarColor(bar, br, bg, bb)
            pip.color, pip.pair = { br, bg, bb }, nil
        end
        paintBack(bar, look, br, bg, bb)
        if r.charged and r.charged[i] then
            local back = Style.BarBack(bar)
            if back then back:SetVertexColor(br * Res.CHARGED_EMPTY, bg * Res.CHARGED_EMPTY, bb * Res.CHARGED_EMPTY, Style.BAR_BACK_ALPHA) end
        end
        if pip.full then
            pip.full:SetStatusBarColor(fr, fg, fb, 1)
            pip.full:SetShown(red and cfg.fullAll == true)
        end
        if pip.ready then
            pip.ready:SetStatusBarColor(lift(cr, Res.READY_LIFT), lift(cg, Res.READY_LIFT), lift(cb, Res.READY_LIFT), 1)
            pip.ready:Show()
        end
        if pip.refill then
            pip.refill:SetStatusBarColor(cr, cg, cb, 0.55)
        end
        if pip.steps then
            for step, o in pairs(pip.steps) do
                local c = kind.steps[step]
                o:SetStatusBarColor(Style.Soften(c[1], c[2], c[3]))
            end
        end
    end
    if r.aura then Res.DressAura(r) end
end

-- Layout

local function free(r) return r.at == "free" end

-- Where a row really sits: the personal display only while that is on.
function Res.AnchorOf(cfg, db)
    local at = cfg.anchor
    if at == "personal" then
        local on = db and db.personal and db.personal.enabled == true and ns.Personal and ns.Personal.frame
        if not on then at = "player" end
    end
    if at ~= "free" and at ~= "personal" then at = "player" end
    return at
end

-- The frame a row hangs on and how wide that is. Below the player frame it
-- goes under the power bar, wherever that is.
local function targetOf(r, at, cfg, db)
    if at == "free" then return r.holder end
    if at == "personal" then return ns.Personal.frame end
    local f = r.player
    if cfg.side == "below" and f.freePower and f.freePower.want and db.player.powerAt == "free" then
        return f.freePower, true
    end
    return f
end

local function vehicle()
    return K.Plain(UnitHasVehicleUI, "player") == true
end

function Res.Wanted(r)
    if r.test then return r.cfg ~= nil and r.cfg.enabled == true end
    local cfg = r.cfg
    if not (cfg and cfg.enabled == true) then return false end
    if not K.Applies(r.kind, Res.class) then return false end
    return not vehicle()
end

-- Shows or hides a row and its holder. The row is a plain frame, so this is
-- fine in a fight; a Cooldown Manager group led by it is told its lead came or went.
function Res.Reshow(r)
    local want = Res.Wanted(r)
    local was = r.shown
    r.shown = want
    r:SetShown(want)
    r.holder:SetShown(want and free(r))
    local lead = want and free(r)
    if r.lead ~= lead then
        r.lead = lead
        DUI.Fire("LeadShown", Res.KeyFor(r.id), lead)
    end
    return want
end

local function placeText(r, cfg, h, cut)
    local fs = r.text
    local size = tonumber(cfg.textSize) or 0
    if size <= 0 then size = math.max(Res.TEXT_MIN, math.floor(h)) end
    Style.SetTextSize(fs, size)
    local pos = cfg.textPos
    local point = pos == "inner" and "RIGHT" or pos == "outer" and "LEFT" or "CENTER"
    local pad = point == "RIGHT" and -(Res.TEXT_PAD + cut) or point == "LEFT" and (Res.TEXT_PAD + cut) or 0
    fs:ClearAllPoints()
    fs:SetJustifyH(point)
    ns.UF.PlaceText(fs, point, r, point, pad, 0, cfg.textX, cfg.textY)
    Style.InkText(fs, "VALUE")
end

-- Lays one row out. stack: how far rows already placed on the same side of
-- the same frame reach, so two resources never share a spot. The player frame
-- is protected, so this only runs out of a fight (ns.Refresh, DUI.AfterCombat).
function Res.LayoutRow(r, db, stack)
    local kind = r.kind
    local cfg = db.resources and db.resources[r.id]
    if type(cfg) ~= "table" then return end
    r.cfg = cfg
    local at = Res.AnchorOf(cfg, db)
    r.at = at
    local target, onPower = targetOf(r, at, cfg, db)
    DUI.Movers.Suspend(Res.KeyFor(r.id), at ~= "free")
    r:SetParent(target)
    r:SetFrameLevel(target:GetFrameLevel() + (at == "free" and 1 or 3))
    local n = kind.pips and K.Max(kind, r) or 1
    r.max = n
    ensurePips(r, n)
    local px = Pixel.Px(r, 1)
    local H = math.max(px, Pixel.Snap(r, tonumber(cfg.height) or Res.HEIGHT))
    local gap = kind.pips and Pixel.Snap(r, tonumber(cfg.gap) or Res.GAP) or 0
    local span = tonumber(cfg.width) or 200
    if cfg.stretch ~= false and at ~= "free" then
        span = (target:GetWidth() or span) - Res.INSET
    end
    local w = math.max(px, Pixel.Snap(r, math.floor((span - (n - 1) * gap) / n)))
    local W = n * (w + gap) - gap
    r:ClearAllPoints()
    r:SetSize(W, H)
    if at == "free" then
        local resized = r.holder:GetWidth() ~= W or r.holder:GetHeight() ~= H
        r.holder:SetSize(W, H)
        r:SetPoint("CENTER", r.holder, "CENTER", 0, 0)
        -- A Cooldown Manager group hung on it is placed again.
        if resized then DUI.Fire("FrameLaidOut", Res.KeyFor(r.id)) end
    else
        local above = cfg.side ~= "below"
        local slot = at .. (above and ":above" or ":below") .. (onPower and ":power" or "")
        local reach = stack[slot] or 0
        local y
        if above then
            local tab = at == "player" and target.tab
            local lifted = (tab and tab:IsShown()) and (tab:GetHeight() - Pixel.Px(target, 1)) or 0
            y = Res.CLEAR + lifted + reach
        else
            y = -Res.CLEAR - ((at == "player" and not onPower) and (target.foot or 0) or 0) - reach
        end
        -- Rows that apply to your spec keep their place while hidden (a druid
        -- out of cat form), so nothing jumps when one shows.
        if cfg.enabled == true and (Res.sampling or K.Applies(kind, Res.class)) then
            stack[slot] = reach + H + Res.CLEAR
        end
        local side, x = "", 0
        if cfg.stretch == false then
            if cfg.align == "inner" then side, x = "RIGHT", -Res.INSET / 2
            elseif cfg.align == "outer" then side, x = "LEFT", Res.INSET / 2 end
        end
        r:SetPoint((above and "BOTTOM" or "TOP") .. side, target, (above and "TOP" or "BOTTOM") .. side,
            x + (tonumber(cfg.x) or 0), y + (tonumber(cfg.y) or 0))
    end
    -- Each pip's border, ends and angle. The right end is the inner one, like
    -- the player frame's.
    local own = ns.UF.OwnShell(cfg)
    local border = own and (tonumber(own.borderPx) or 0) or Res.BORDER_PX
    local T = Pixel.Px(r, border)
    local ends, under = Style.EndsOf(cfg.slantOuter == true, cfg.slantUnderOuter, cfg.slant ~= false, cfg.slantUnder)
    local cut = ends and Pixel.Snap(r, H * ns.UF.AngleOf(cfg.ownAngle, cfg.lean)) or 0
    for i, pip in ipairs(r.pips) do
        pip:ClearAllPoints()
        pip:SetPoint("TOPLEFT", r, "TOPLEFT", (i - 1) * (w + gap), 0)
        pip:SetSize(w, H)
        local s = Style.Shell(pip, { borderPx = border, noBevel = true, noBorder = border == 0 })
        if s then
            ns.UF.WriteShell(s, own, type(cfg.shell) == "table" and cfg.shell or nil)
            s.opts.borderPx = border
        end
        pip.bar:ClearAllPoints()
        pip.bar:SetPoint("TOPLEFT", pip, "TOPLEFT", T, -T)
        pip.bar:SetPoint("BOTTOMRIGHT", pip, "BOTTOMRIGHT", -T, T)
        Style.Slant(pip, ends, cut, nil, under)
    end
    r.cut, r.span = cut, W
    placeText(r, cfg, H, cut)
    if kind.shape == "aura" then Res.LayoutAura(r, w, H, T) end
    Res.Paint(r)
    Res.Reshow(r)
    Res.PlaceFade(r)
    Res.Update(r, true)
end

-- Every row, from the saved settings. Also tells the personal display how far
-- rows under it reach, so its docked bars and aura rows start past them.
function Res.Layout(db)
    if not Res.built or #Res.order == 0 then return end
    db = db or select(2, settings())
    if not (db and db.resources) then return end
    local stack = {}
    for _, r in ipairs(Res.order) do Res.LayoutRow(r, db, stack) end
    local pr = ns.Personal and ns.Personal.frame
    if pr then pr.comboReach = stack["personal:below"] or 0 end
    if Res.sampling then Res.ShowSample() end
end

local function relayout()
    DUI.AfterCombat(function() Res.Layout() end, "resources:layout")
end
Res.Relayout = relayout

-- Updating

local function writeText(r, value, max)
    local cfg, fs = r.cfg, r.text
    if not (cfg and cfg.showText == true) or r.kind.shape ~= "bar" or type(value) == "nil" then
        fs:Hide()
        return
    end
    if cfg.textFormat == "valuemax" and type(max) ~= "nil" then
        fs:SetFormattedText("%d / %d", value, max)
    else
        fs:SetFormattedText("%d", value)
    end
    local alpha = 1
    if cfg.textHideFull == true and r.kind.power and not r.test and UnitPowerPercent then
        local curve = DUI.Health and DUI.Health.FullCurve()
        if curve then alpha = UnitPowerPercent("player", r.kind.power, false, curve) end
    end
    fs:SetAlpha(alpha)
    fs:Show()
end

local function setAll(r, value)
    for _, pip in ipairs(r.pips) do
        pip.bar:SetValue(value)
        if pip.full then pip.full:SetValue(value) end
        if pip.ready then pip.ready:SetValue(value) end
    end
end

-- Each pip's range. mod: power units per pip (10 for Destruction's shards).
local function setRanges(r, mod)
    local n = #r.pips
    local at = r.kind.readyAt
    for i, pip in ipairs(r.pips) do
        pip.bar:SetMinMaxValues((i - 1) * mod, i * mod)
        if pip.full then pip.full:SetMinMaxValues((n - 1) * mod, n * mod) end
        if pip.ready then
            local from = math.max(i, at)
            pip.ready:SetMinMaxValues((from - 1) * mod, from * mod)
        end
    end
    r.mod = mod
end

local function sameSet(a, b)
    if a == b then return true end
    if not (a and b) then return false end
    for k in pairs(a) do if not b[k] then return false end end
    for k in pairs(b) do if not a[k] then return false end end
    return true
end

local function timer(bar, start, duration, remaining)
    local d = bar.duration or C_DurationUtil.CreateDuration()
    bar.duration = d
    d:SetTimeFromStart(start, duration)
    local dir = Enum.StatusBarTimerDirection
    bar:SetTimerDuration(d, Enum.StatusBarInterpolation.Immediate, remaining and dir.RemainingTime or dir.ElapsedTime)
    bar.timed = true
end

Res.Timer = timer

local function untimed(bar, value)
    bar.timed = nil
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(value)
end

local function updatePips(r, fresh)
    local kind = r.kind
    local mod = K.PartialMod(kind)
    if mod ~= r.mod or r.ranged ~= #r.pips then
        setRanges(r, mod)
        r.ranged = #r.pips
    end
    local value = K.Count(kind, mod > 1)
    setAll(r, value)
    if kind.charged then
        local charged = K.Charged(kind, Res.class)
        if not sameSet(charged, r.charged) then
            r.charged = charged
            Res.Paint(r)
        end
    end
    local points = value
    if mod > 1 then points = K.Count(kind, false) end
    if not (isSecret(points) or type(points) ~= "number") then points = math.floor(points) end
    DUI.Gradients.PopCombo(r, points, fresh)
    if kind.refill then
        -- The next point coming back: timed here from the regen, or on a
        -- duration object the kind hands over (kind.refillOf).
        local period, left, duration
        if not isSecret(points) and type(points) == "number" and points < #r.pips then
            if kind.refillOf then duration = kind.refillOf(r, points) else left, period = K.EssenceRefill(kind) end
        end
        for i, pip in ipairs(r.pips) do
            local o = pip.refill
            if duration and i == points + 1 then
                o:SetMinMaxValues(0, 1)
                o:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate, Enum.StatusBarTimerDirection.ElapsedTime)
                o.timed = true
                o:Show()
            elseif period and i == points + 1 then
                timer(o, GetTime() - (period - left), period)
                o:Show()
            else
                o.timed = nil
                o:Hide()
            end
        end
    end
    writeText(r, points, #r.pips)
end

local function updateRunes(r)
    local runes, sorted = K.Runes(r.runes)
    local ready = 0
    for slot, pip in ipairs(r.pips) do
        local rune = runes[slot]
        local bar = pip.bar
        bar:SetAlpha(1)
        if rune.ready == true then
            untimed(bar, 1)
            ready = ready + 1
        elseif rune.ready == false and rune.start and rune.duration and rune.duration > 0 then
            bar:SetMinMaxValues(0, 1)
            timer(bar, rune.start, rune.duration)
        elseif rune.secretReady ~= nil then
            -- Can't be timed or read: full, bright or dim by the game's own flag.
            untimed(bar, 1)
            bar:SetAlphaFromBoolean(rune.secretReady, 1, Res.RUNE_DIM)
        else
            untimed(bar, 0)
        end
    end
    r.sorted = sorted
    writeText(r, sorted and ready or nil, #r.pips)
end

local function stopPoll(r)
    if r.poll then r.poll:Cancel(); r.poll = nil end
end

local function updateStagger(r)
    local pip = r.pips[1]
    if not pip then return end
    local value, max = K.Stagger()
    if max then r.lastMax = max end
    max = max or r.lastMax
    local step = max and K.StaggerStep(value, max) or nil
    pip.bar:SetMinMaxValues(0, max or 1)
    pip.bar:SetValue(value)
    local secret = isSecret(value)
    for which, o in pairs(pip.steps) do
        local on = secret and max ~= nil
        if on then
            o:SetMinMaxValues(max * (which == 2 and K.STAGGER_YELLOW or K.STAGGER_RED), max)
            o:SetValue(value)
        end
        o:SetShown(on)
    end
    if secret then step = 1 end
    if step and step ~= r.step then
        r.step = step
        Res.Paint(r)
    end
    writeText(r, value, max)
    -- The game reads stagger every frame. Here it is read ten times a second,
    -- and only while there is some (or it can't be told).
    local busy = secret or (type(value) == "number" and value > 0)
    if busy and not r.poll and r.shown and not r.test then
        r.poll = C_Timer.NewTicker(Res.STAGGER_POLL, function() Res.Update(r) end)
    elseif not busy or not r.shown then
        stopPoll(r)
    end
end

local function updateFragments(r)
    local pip = r.pips[1]
    if not pip then return end
    local stacks, max, form = K.Fragments(InCombatLockdown())
    if type(stacks) == "nil" then return end   -- hidden by the game mid-fight: keep what shows
    if max then r.lastMax = max end
    max = max or r.lastMax or 1
    if form ~= r.form then
        r.form = form
        Res.Paint(r)
    end
    pip.bar:SetMinMaxValues(0, max)
    pip.bar:SetValue(stacks)
    if not isSecret(stacks) then
        if stacks >= max and r.last and r.last < max then Res.FullSweep(r) end
        r.last = stacks
    end
    writeText(r, stacks, max)
end

local function updateMana(r)
    local pip = r.pips[1]
    if not pip then return end
    local value, max = UnitPower("player", r.kind.power), UnitPowerMax("player", r.kind.power)
    pip.bar:SetMinMaxValues(0, max)
    pip.bar:SetValue(value)
    writeText(r, value, max)
end

-- The light across a bar that just filled, the pips' full-row sweep.
function Res.FullSweep(r)
    if not (r.sweep and DUI.Motion.On()) then return end
    r.sweep:SetHeight((r:GetHeight() or 0) * 3)
    DUI.Motion.Sweep(r.sweep, r, DUI.Gradients.COMBO_SWEEP)
end

local UPDATE = {
    pips = updatePips, runes = updateRunes,
    bar = function(r, fresh)
        if r.kind.steps then return updateStagger(r) end
        if r.kind.formColor then return updateFragments(r) end
        return updateMana(r)
    end,
    aura = function(r) Res.UpdateAura(r) end,
}

-- Reads the resource and hands it to the row. fresh: nothing animates (a
-- layout, a spec swap, test mode ending).
function Res.Update(r, fresh)
    if not r.cfg or r.test then return end
    if not r.shown then stopPoll(r) return end
    UPDATE[r.kind.shape](r, fresh)
    if not r.kind.pips then
        local dead = K.Plain(UnitIsDeadOrGhost, "player") == true
        r:SetAlpha(dead and Res.DEAD_ALPHA or 1)
    end
end

-- Ebon Might

-- The buff's time left is secret in a fight, so the game's own aura button
-- fills the bar and writes the time: one button, in a container of its own,
-- laid over the pip. The button is locked once made whenever auras are
-- secret, so a later size or color change waits for DUI.AfterRestrictions.
local function dressAuraButton(r, btn, p)
    local a = r.auraLook
    btn:SetSize(a.w, a.h)
    p.bar:ClearAllPoints()
    p.bar:SetAllPoints(btn)
    local c = r.pips[1] and r.pips[1].color
    if c then p.bar:SetStatusBarColor(c[1], c[2], c[3], 1) end
    Style.SetTextSize(p.time, a.text)
    p.time:SetShown(a.showText)
    p.time:ClearAllPoints()
    p.time:SetPoint(a.point, btn, a.point, a.pad + a.x, a.y)
end

local function initAuraButton(r, btn)
    btn:EnableMouse(false)
    local p = {}
    p.bar = CreateFrame("StatusBar", nil, btn)
    p.bar:SetStatusBarTexture(DUI.Media.Fetch and DUI.Media.Fetch("bar", Res.MEDIA[r.id].bar) or WHITE)
    p.bar:SetMinMaxValues(0, 1)
    local opts = {}
    local D = Enum.StatusBarTimerDirection
    if type(D) == "table" and D.RemainingTime then opts.direction = D.RemainingTime end
    local U = C_AuraContainerUtil
    if type(U) == "table" and type(U.ProcessCustomAuraButtonDurationBarOptions) == "function" then
        local o
        DUI.SafeCall(function() o = U.ProcessCustomAuraButtonDurationBarOptions(opts) end)
        if type(o) == "table" then opts = o end
    end
    DUI.SafeCall(btn.SetDurationBar, btn, p.bar, opts)
    p.time = Style.Text(btn, 10, "CENTER", Res.MEDIA[r.id].font)
    Style.SetAuraTime(btn, p.time)
    r.auraParts[btn] = p
    dressAuraButton(r, btn, p)
end

local function auraLayout(a)
    return { layoutIndex = 1, elementWidth = a.w, elementHeight = a.h, elementSpacing = 0, lineSpacing = 0 }
end

function Res.LayoutAura(r, w, h, T)
    local pip, cfg = r.pips[1], r.cfg
    local pos = cfg.textPos
    local point = pos == "inner" and "RIGHT" or pos == "outer" and "LEFT" or "CENTER"
    local size = tonumber(cfg.textSize) or 0
    r.auraLook = { w = math.max(1, w - 2 * T), h = math.max(1, h - 2 * T), showText = cfg.showText == true,
        text = size > 0 and size or math.max(Res.TEXT_MIN, math.floor(h)), point = point,
        pad = point == "RIGHT" and -Res.TEXT_PAD or point == "LEFT" and Res.TEXT_PAD or 0,
        x = tonumber(cfg.textX) or 0, y = tonumber(cfg.textY) or 0 }
    local c = r.aura
    if c == nil then
        r.aura, r.auraParts = false, setmetatable({}, { __mode = "k" })
        local made
        DUI.SafeCall(function() made = CreateFrame("AuraContainer", nil, pip, "CustomAuraContainerTemplate") end)
        if made then
            made:EnableMouse(false)
            made:SetFrameLevel(pip.bar:GetFrameLevel() + 1)
            DUI.SafeCall(made.SetFlowLayoutAnchorPoint, made, "TOPLEFT")
            DUI.SafeCall(made.SetUnit, made, "player")
            local added = DUI.SafeCall(made.AddAuraGroup, made, "ebon", "HELPFUL|PLAYER", {
                candidateFilters = { includeSpellIDs = { r.kind.spell } },
                maxFrameCount = 1,
                layout = auraLayout(r.auraLook),
                initializeFrame = function(btn) initAuraButton(r, btn) end,
            })
            if added then r.aura = made end
        end
        c = r.aura
    end
    if not c then return end
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", pip, "TOPLEFT", T, -T)
    c:SetSize(r.auraLook.w, r.auraLook.h)
    DUI.SafeCall(c.SetAuraGroupLayout, c, "ebon", auraLayout(r.auraLook))
end

-- Size, color or text changed: restyle the button once the client allows it.
function Res.DressAura(r)
    if not r.aura then return end
    DUI.AfterRestrictions(function()
        for btn, p in pairs(r.auraParts) do DUI.SafeCall(dressAuraButton, r, btn, p) end
    end, "resources:aura:" .. r.id)
end

-- Without the game's button (the container was refused): the buff read plain,
-- on the client's timer. Out of a fight only, since the read is empty in one.
function Res.UpdateAura(r)
    local pip = r.pips[1]
    if r.aura or not pip then return end
    local aura = K.AuraOf(r.kind.spell)
    local ends, span = aura and aura.expirationTime, aura and aura.duration
    if type(ends) == "number" and type(span) == "number" and not isSecret(ends) and not isSecret(span) and span > 0 then
        pip.bar:SetMinMaxValues(0, 1)
        timer(pip.bar, ends - r.kind.span, r.kind.span, true)
    elseif not InCombatLockdown() then
        untimed(pip.bar, 0)
    end
end

-- Fade

-- "Fade when empty / when full" on a row with its own fade. Plain counts are
-- compared; a secret one waits until its power events go quiet, then the game
-- picks the alpha through a curve over the power's share.
local function fadeCap(r)
    return function(goal)
        local cfg, kind = r.cfg, r.kind
        local t = cfg and cfg.fade
        local empty = type(t) == "table" and t.empty == true
        local full = type(t) == "table" and t.full == true
        r.ends = nil
        if not ((empty or full) and kind.power) or r.test or not Res.FadesAlone(r) then return nil end
        local _, alpha, _, delay = DUI.Fade.Read(r.fadeArea)
        local now = GetTime()
        local v, max = K.Count(kind), UnitPowerMax("player", kind.power)
        if type(v) == "number" and type(max) == "number" and not isSecret(v) and not isSecret(max) then
            if not ((empty and v <= 0) or (full and max > 0 and v >= max)) then
                r.endSince = nil
                return nil
            end
            r.endSince = r.endSince or now
            if now - r.endSince < delay then return nil end
            return alpha
        end
        r.endSince = nil
        if now - (r.heard or 0) < delay then return nil end
        r.ends = { empty = empty, full = full, goal = goal }
        return alpha
    end
end

local function paintFade(r)
    return function(f, a)
        local e = r.ends
        if e and UnitPowerPercent then
            local hi = DUI.Fade.Opacity("UnitFrames", Res.Path(r.id) .. ".fade")
            if a < hi and not (type(e.goal) == "number" and e.goal < hi) then
                local curved = ns.UF.PowerEndsAlpha("player", a, hi, e.empty, e.full, r.kind.power)
                if DUI.SafeCall(f.SetAlpha, f, curved) then return end
            end
        end
        f:SetAlpha(a)
    end
end

-- A row moved between the player frame's fade and its own: its own area is
-- made the first time it is wanted, and both paint at once.
function Res.PlaceFade(r)
    local alone = Res.FadesAlone(r)
    if alone and not r.fadeArea then
        local mine = {}
        r.fadeArea = { key = Res.FadeKey(r.id), scope = "UnitFrames", path = Res.Path(r.id) .. ".fade" }
        DUI.Fade.Register{ key = r.fadeArea.key, scope = "UnitFrames", path = r.fadeArea.path,
            page = "UnitFrames.resources", cap = fadeCap(r), paint = paintFade(r), float = false,
            frames = function()
                mine[1] = Res.FadesAlone(r) and r.holder or nil
                return mine
            end }
    end
    if r.fadesAlone ~= alone then
        r.fadesAlone = alone
        if not alone then r.holder:SetAlpha(1) end
        if r.fadeArea then DUI.Fade.Repaint(r.fadeArea.key) end
        if r.player.moverKey then DUI.Fade.Repaint("UnitFrames.player") end
    end
end

-- Test mode

-- A sample count for each row, shown whatever your spec or form.
function Res.ShowSample()
    -- Rows your spec doesn't have show too, so each needs its own place.
    if not Res.sampling then
        Res.sampling = true
        relayout()
    end
    for _, r in ipairs(Res.order) do
        r.test = true
        stopPoll(r)
        if Res.Reshow(r) then
            local n = #r.pips
            if r.kind.pips then
                local have = math.max(1, math.ceil(n * 0.6))
                if r.mod ~= 1 then setRanges(r, 1) end
                for _, pip in ipairs(r.pips) do
                    pip.bar.timed = nil
                    pip.bar:SetAlpha(1)
                    pip.bar:SetMinMaxValues(pip.bar == r.pips[1].bar and 0 or 0, 1)
                end
                setRanges(r, 1)
                setAll(r, have)
                for _, pip in ipairs(r.pips) do if pip.refill then pip.refill:Hide() end end
                r.text:SetFormattedText(r.cfg.textFormat == "valuemax" and "%d / %d" or "%d", have, n)
            else
                local pip = r.pips[1]
                pip.bar:SetMinMaxValues(0, 100)
                pip.bar:SetValue(60)
                if pip.steps then for _, o in pairs(pip.steps) do o:Hide() end end
                r.text:SetFormattedText("%d", 60)
            end
            r.text:SetAlpha(1)
            r.text:SetShown(r.cfg.showText == true and r.kind.shape == "bar")
            r:SetAlpha(1)
        end
    end
end

function Res.HideSample()
    if not Res.sampling then return end
    Res.sampling = nil
    relayout()
    for _, r in ipairs(Res.order) do
        r.test = nil
        r.mod, r.ranged, r.last = nil, nil, nil
        Res.Reshow(r)
        Res.Update(r, true)
    end
end

-- Events

local function each(fn, ...)
    for _, r in ipairs(Res.order) do fn(r, ...) end
end

local function reshowAll()
    each(function(r)
        if Res.Reshow(r) then Res.Update(r, true) end
    end)
end

local function onEvent(_, event, unit, token)
    if event == "UNIT_POWER_FREQUENT" then
        local now = GetTime()
        each(function(r)
            if r.kind.token and (isSecret(token) or token == r.kind.token) then
                r.heard = now
                Res.Update(r)
            end
        end)
    elseif event == "UNIT_MAXPOWER" then
        each(function(r)
            if not r.kind.power then return end
            if r.kind.pips and K.Max(r.kind, r) ~= r.max then relayout() else Res.Update(r) end
        end)
    elseif event == "UNIT_POWER_POINT_CHARGE" or event == "RUNE_POWER_UPDATE" or event == "UNIT_AURA"
        or event == "UNIT_MAXHEALTH" then
        each(function(r)
            local k = r.kind
            if (event == "UNIT_POWER_POINT_CHARGE" and k.charged) or (event == "RUNE_POWER_UPDATE" and k.shape == "runes")
                or ((event == "UNIT_AURA" or event == "UNIT_MAXHEALTH") and (k.steps or k.formColor or k.shape == "aura")) then
                Res.Update(r)
            end
        end)
    elseif event == "UNIT_DISPLAYPOWER" or event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE" then
        reshowAll()
    elseif event == "PLAYER_DEAD" or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST"
        or event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
        each(function(r)
            if not r.kind.pips then
                Res.Update(r)
            elseif event == "PLAYER_REGEN_ENABLED" and r.kind.power and K.Max(r.kind, r) ~= r.max then
                -- More or fewer points arrived mid-fight, when the maximum can't be read.
                relayout()
            end
        end)
    else
        -- Spec, talents, level, a loading screen: which rows show, and how
        -- many points each has, may have changed.
        reshowAll()
        relayout()
    end
end

local function listen()
    local ev = CreateFrame("Frame")
    Res.events = ev
    ev:SetScript("OnEvent", onEvent)
    local unitEvents, plainEvents = { UNIT_ENTERED_VEHICLE = true, UNIT_EXITED_VEHICLE = true, PLAYER_SPECIALIZATION_CHANGED = true },
        { PLAYER_TALENT_UPDATE = true, PLAYER_ENTERING_WORLD = true }
    for _, r in ipairs(Res.order) do
        local k = r.kind
        if k.power then
            unitEvents.UNIT_POWER_FREQUENT, unitEvents.UNIT_MAXPOWER = true, true
        end
        if k.shows then unitEvents.UNIT_DISPLAYPOWER = true end
        if k.charged and k.charged[Res.class] then unitEvents.UNIT_POWER_POINT_CHARGE = true end
        if k.shape == "runes" then plainEvents.RUNE_POWER_UPDATE = true end
        if k.minLevel then plainEvents.PLAYER_LEVEL_UP = true end
        if k.steps or k.formColor or (k.shape == "aura") then unitEvents.UNIT_AURA = true end
        if k.steps then unitEvents.UNIT_MAXHEALTH = true end
        if not k.pips then
            plainEvents.PLAYER_DEAD, plainEvents.PLAYER_ALIVE, plainEvents.PLAYER_UNGHOST = true, true, true
            plainEvents.PLAYER_REGEN_DISABLED = true
        end
        if not k.pips or k.power then plainEvents.PLAYER_REGEN_ENABLED = true end
    end
    for e in pairs(unitEvents) do DUI.SafeCall(ev.RegisterUnitEvent, ev, e, "player") end
    for e in pairs(plainEvents) do DUI.SafeCall(ev.RegisterEvent, ev, e) end
end

-- Makes a row for each resource your class can have. Retail only; called once
-- the player frame exists (ns.Build, out of a fight).
function Res.Build()
    if not DUI.IS_RETAIL or Res.built then return end
    local player = ns.frames and ns.frames.player
    local _, class = UnitClass("player")
    if not player or isSecret(class) or type(class) ~= "string" then return end
    Res.built, Res.class = true, class
    for _, kind in ipairs(K.LIST) do
        if K.ForClass(kind, class) then makeRow(kind, player) end
    end
    if #Res.order == 0 then return end
    listen()
    DUI.RegisterTestPart("resources", "Class resources", 60, function()
        local all = settings()
        if not all then return false end
        for _, r in ipairs(Res.order) do
            if all[r.id] and all[r.id].enabled == true then return true end
        end
        return false
    end)
end
