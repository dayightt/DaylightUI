-- A plate's auras through the client's aura containers. Nothing reads aura data,
-- so they stay current in combat. Placement is a setting (Plate.PlaceSpots); by
-- default:
-- * your debuffs in a row centered above the name, growing both ways, then other
--   players' when picked (debuffFilter);
-- * crowd control on the unit as one larger icon beside the bar's right end;
-- * a big defensive (Divine Shield, Ice Block...) as one larger icon past it;
-- * buffs you can purge or steal in a row above your debuffs, from the right end,
--   each with a soft halo;
-- * friendly plates only: your own buffs and HoTs centered above the name.
-- Nothing is ever anchored to a container (the client refuses that once it holds
-- aura groups); the containers are anchored to the plate's bar or its marks.

local _, ns = ...
local DUI = DaylightUI
local Style, Pixel = DUI.Style, DUI.Pixel

local Auras = {}
ns.Auras = Auras

Auras.GAP = 2 -- gap between icons
Auras.ABOVE = 2 -- gap between the name and the first row
-- Target aura look: slightly wider than tall, art cropped rather than squashed,
-- a 2 px edge in the dispel type's color (dark wine when there's none), a soft
-- inner shadow, and the time on the top edge.
Auras.ASPECT = 0.88
Auras.BORDER_PX = 2
Auras.TIME_COLOR = DUI.Style.INK.VALUE
Auras.NO_DISPEL = { 0.6, 0.16, 0.18 }
DUI.Palette.Role("plates.noDispel", Auras.NO_DISPEL)   -- a theme can replace it (Palette.lua)
Auras.DISPEL_COLORS = {
    None = Auras.NO_DISPEL, Magic = { 0.25, 0.55, 0.95 }, Curse = { 0.62, 0.3, 0.9 },
    Disease = { 0.7, 0.5, 0.18 }, Poison = { 0.3, 0.7, 0.25 }, Bleed = { 0.78, 0.14, 0.14 },
}

-- Dispel type color: the unit frames' Colors page pick (colors.dispelMagic...)
-- when that module is on, else Daylight UI's own (like the buffs' BL.DispelColor). Read when a
-- button is made, so edges already on screen pick up a change after /reload, as
-- on the unit frames.
function Auras.DispelColor(key)
    local c = DUI:Get("UnitFrames", "colors.dispel" .. key)
    if type(c) == "table" then return c end
    return Auras.DISPEL_COLORS[key]
end
-- Big defensives, every rank. The client's BIG_DEFENSIVE filter tags none of
-- these on this client (seen in game), so the slot names them. The client only
-- matches a buff by spell id on someone you can help, or a spell it marks never
-- secret. No filter string narrows an enemy's buffs to defensives here:
-- HELPFUL|INCLUDE_NAME_PLATE_ONLY is every buff they have (the game's own plates
-- narrow that list in Lua by spell), so the slot showed a blessing instead.
Auras.BIG_DEFENSIVES = DUI.Defensives.SPELLS

-- On a hostile NPC the client never tests a buff's spell id (only on someone you
-- can help), so the named list could match nothing there: a boss's Divine Shield
-- never showed. A mob's slot takes its buffs nobody can dispel instead, judged
-- by the client in C (plain in a fight), the one running out soonest first.
-- Many mobs carry a permanent passive nobody can dispel (an Anvilrage
-- Guardsman's thorns), so only buffs up to a minute count: the client's
-- duration limit also drops permanent ones. In a fight the mob's aura data is
-- secret and the client may refuse to read its duration (not yet seen on a mob).
-- Enemy players keep the list (their blessings are many and not all dispellable),
-- unless the player picked Short buffs on enemy players: then theirs are taken the
-- same way under a shorter limit, enough for Last Stand and under a half-minute
-- buff. Sprint and the like pass too: the client says nothing of what a buff does.
Auras.MOB_DEFENSIVES = "HELPFUL|!DISPELLABLE"
Auras.MOB_DEFENSIVE_SECONDS = 60
Auras.MOB_CANDIDATES = { maxDuration = Auras.MOB_DEFENSIVE_SECONDS }
Auras.PLAYER_CANDIDATES = { maxDuration = 20 }

-- Retail's client tags its own spells, so there it picks them itself, for every
-- class and on enemies too. Forever's classic spells carry no tag.
local DEFENSIVES = DUI.ForGame(
    { key = "big", filter = "HELPFUL", candidateFilters = { includeSpellIDs = Auras.BIG_DEFENSIVES } },
    { key = "big", filter = "HELPFUL|BIG_DEFENSIVE" })

Auras.KINDS = {
    debuffs = { key = "mine", filter = "HARMFUL|PLAYER|!CROWD_CONTROL",
        others = { key = "others", filter = "HARMFUL|!PLAYER|!CROWD_CONTROL" } },
    cc = { key = "cc", filter = "HARMFUL|CROWD_CONTROL" },
    defensives = DEFENSIVES,
    -- The client picks these from what you (and your group) can remove, so no spell
    -- list here. Use a filter string, never candidateFilters: those read aura data,
    -- which is secret on enemies in PvP, and the row would show nothing.
    buffs = { key = "steal", filter = "HELPFUL|RAID_PLAYER_DISPELLABLE" },
    helps = { key = "helps", filter = "HELPFUL|PLAYER", friendly = true }, -- friendly plates: your buffs and HoTs
}

local buttons = setmetatable({}, { __mode = "k" })   -- button -> { kind, pieces }

local function call(c, name, ...)
    local fn = c[name]
    if type(fn) == "function" then return pcall(fn, c, ...) end
end

-- Text on the client's buttons is kept out of the global repaint (which would read
-- them) and set here when the plate is laid out.
local UNTRACKED = { untracked = true }
local function text(btn, justify)
    local fs = btn:CreateFontString(nil, "OVERLAY")
    fs:SetJustifyH(justify)
    Style.DressText(fs, 9, UNTRACKED)
    return fs
end

local function font(fs, size) Style.DressText(fs, size, UNTRACKED) end

-- Time text size for an icon (the target's: 9 on 16, 12 on 26).
local function timeSize(size) return math.max(8, math.floor(size * 0.3 + 4 + 0.5)) end

-- An icon's height for its width.
local function heightOf(size) return math.floor(size * Auras.ASPECT + 0.5) end

-- Crops the art top and bottom so a wide icon doesn't squash it.
local function iconCoords(w, h)
    local span = 0.84 * h / w
    return 0.08, 0.92, 0.5 - span / 2, 0.5 + span / 2
end

-- The edge takes the aura's dispel type color, chosen by the client since the type
-- can be secret. Daylight UI's colors go in through the enum style and color
-- objects, or the client's own are used if those are refused.
local function dispelEdge(btn, edge, helpful)
    Style.DispelEdge(btn, edge, function(key) return Auras.DispelColor(key) or Auras.NO_DISPEL end,
        { helpful = helpful })
end

-- A debuff, crowd control (or buff) icon in the target aura look.
local function initSquare(btn, what)
    local b = {}
    b.edge = btn:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.edge:SetTexture("Interface\\Buttons\\WHITE8x8")
    b.edge:SetAllPoints(btn)
    local w = Auras.NO_DISPEL
    DUI.Palette.Paint(b.edge, "SetVertexColor", w, 1)
    dispelEdge(btn, b.edge, what == "buffs" or what == "helps" or what == "defensives")
    -- Purgeable buffs also get a soft halo.
    if what == "buffs" then b.halo = Style.AuraHalo(btn, Auras.DispelColor, false, true) end
    b.icon = btn:CreateTexture(nil, "ARTWORK")
    btn:SetIcon(b.icon)
    b.shade = btn:CreateTexture(nil, "ARTWORK", nil, 2)
    b.shade:SetTexture(DUI.MEDIA .. "inner-shadow.png")
    b.shade:SetVertexColor(0, 0, 0, 1)
    -- The time is a number, so no countdown numbers; the clock sweep is a setting
    -- for debuffs (swipeOf, set in fitNow).
    b.what = what
    local ok, cd = pcall(CreateFrame, "Cooldown", nil, btn, "CooldownFrameTemplate")
    if ok and cd then
        pcall(cd.SetDrawSwipe, cd, false)
        b.swipe = false
        pcall(cd.SetDrawEdge, cd, false)
        pcall(cd.SetDrawBling, cd, false)
        pcall(cd.SetHideCountdownNumbers, cd, true)
        cd:EnableMouse(false)
        pcall(btn.SetDurationCooldown, btn, cd)
        b.cd = cd
    end
    -- Only debuffs can show the sweep, so only they need the frame above it.
    local top = b.cd and what == "debuffs" and Style.OverSweep(btn, b.cd) or btn
    b.time = text(top, "CENTER")
    local c = Auras.TIME_COLOR
    DUI.Palette.Paint(b.time, "SetTextColor", c, 1)
    Style.SetAuraTime(btn, b.time)
    b.count = text(top, "RIGHT")
    btn:SetApplicationCount(b.count)
    buttons[btn] = b
    return b
end

-- Whether what's icons show the clock sweep.
local function swipeOf(what)
    return what == "debuffs" and ns.cfg.debuffSwipe == true
end

-- The sweep shades the icon clockwise as the time runs out, the same look as the
-- unit frames' aura sweep. The client drives it from the aura's duration.
Auras.SWIPE_ALPHA = 0.6
Auras.SAMPLE_SWIPE_SPAN = 3600
local function styleSwipe(cd, on)
    cd:SetDrawSwipe(on)
    if not on then return end
    cd:SetSwipeTexture("Interface\\Buttons\\WHITE8X8")
    cd:SetSwipeColor(0, 0, 0, Auras.SWIPE_ALPHA)
    cd:SetReverse(true)
end

-- The light on your debuffs once refreshing them loses no time (refreshGlow), as
-- one string: a button is fitted again when it changes.
-- Only on yours: nobody can refresh someone else's.
local function refreshOf(what, others)
    local c = ns.cfg
    if what ~= "debuffs" or others or c.refreshGlow ~= true then return nil end
    local k = c.refreshColor
    return string.format("%.3f %.3f %.3f", k[1], k[2], k[3])
end

-- A glow behind the icon and an edge over the icon's own.
local function newLight(btn)
    local glow = btn:CreateTexture(nil, "BACKGROUND", nil, -8)
    glow:SetTexture(Style.AURA_HALO)
    glow:SetBlendMode("ADD")
    local edge = btn:CreateTexture(nil, "BACKGROUND", nil, 2)
    edge:SetTexture("Interface\\Buttons\\WHITE8x8")
    edge:SetAllPoints(btn)
    return { glow = glow, edge = edge }
end

local function paintLight(l, btn, size)
    Style.PlaceAuraHalo(l.glow, btn, size)
    for _, t in pairs(l) do DUI.Palette.Paint(t, "SetVertexColor", ns.cfg.refreshColor, 1) end
end

-- The client works out the moment from the debuff itself and shows and hides the
-- light, so nothing here ever reads it.
local function fitRefresh(btn, b, size)
    local want = refreshOf(b.what, b.others)
    if want and not b.light and btn.AddPandemicRegion then b.light = newLight(btn) end
    if b.light then
        if want and not b.refresh then
            btn:AddPandemicRegion(b.light.glow)
            btn:AddPandemicRegion(b.light.edge)
        elseif b.refresh and not want then btn:ClearPandemicRegions() end
        if want then
            paintLight(b.light, btn, size)
        else
            for _, t in pairs(b.light) do t:SetVertexColor(0, 0, 0, 0) end
        end
    end
    b.refresh = want
end

-- Whether a button still has to be fitted to its size, border, sweep or light.
local function stale(b, size, T)
    return b.size ~= size or b.T ~= T or (b.cd ~= nil and b.swipe ~= swipeOf(b.what))
        or b.refresh ~= refreshOf(b.what, b.others)
end

local function sizeOf(what)
    local c = ns.cfg
    if what == "debuffs" then return c.debuffSize end
    if what == "cc" then return c.ccSize end
    if what == "defensives" then return c.defensiveSize end
    if what == "helps" then return c.friendly.myBuffSize end
    return c.buffSize
end
Auras.IconSize = sizeOf

-- The buttons belong to the client, which can close one to addons at any time.
-- Nothing here reads a button (its pixel size comes from the plate, which has the
-- same scale), and a refused change is skipped rather than erroring.
local function fitNow(btn, size, p)
    local b = buttons[btn]
    if not b then return end
    local T = Pixel.Px(p, Auras.BORDER_PX)
    b.size, b.T = size, T -- what it was last fitted to (Auras.Layout)
    local h = heightOf(size)
    btn:SetSize(size, h)
    b.icon:ClearAllPoints()
    b.icon:SetPoint("TOPLEFT", btn, "TOPLEFT", T, -T)
    b.icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -T, T)
    b.icon:SetTexCoord(iconCoords(size, h))
    Style.PlaceAuraHalo(b.halo, btn, size)
    if not b.sample then fitRefresh(btn, b, size) end
    b.shade:ClearAllPoints()
    b.shade:SetAllPoints(b.icon)
    if b.cd then
        b.cd:ClearAllPoints()
        b.cd:SetAllPoints(b.icon)
        local on = swipeOf(b.what)
        if b.swipe ~= on then
            styleSwipe(b.cd, on)
            b.swipe = on
        end
    end
    font(b.time, timeSize(size))
    b.time:ClearAllPoints()
    b.time:SetPoint("CENTER", btn, "TOP", 0, 0)
    font(b.count, timeSize(size))
    b.count:ClearAllPoints()
    b.count:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 1, 0)
end

local function fit(btn, size, p)
    pcall(fitNow, btn, size, p)
end

-- Resizes buttons the client already made. They're locked to addons in combat and
-- under the client's restrictions (a battleground, even between fights), so only
-- a real change is made, and only once those lift.
local pending = setmetatable({}, { __mode = "k" }) -- plate -> true

local function refit(p)
    for what, c in pairs(p.auras or {}) do
        local size = sizeOf(what)
        local T = Pixel.Px(p, Auras.BORDER_PX)
        for _, btn in ipairs(c.buttons or {}) do
            local b = buttons[btn]
            if b and stale(b, size, T) then fit(btn, size, p) end
        end
    end
end

local function needsFit(p)
    for what, c in pairs(p.auras or {}) do
        local size = sizeOf(what)
        local T = Pixel.Px(p, Auras.BORDER_PX)
        for _, btn in ipairs(c.buttons or {}) do
            local b = buttons[btn]
            if b and stale(b, size, T) then return true end
        end
    end
    return false
end

function Auras.FitPending()
    for p in pairs(pending) do
        pending[p] = nil
        if p.unit and (not ns.Manager or ns.Manager.Usable(p)) then refit(p) end
    end
end

function Auras.Fit(p)
    if not needsFit(p) then return end
    if DUI.Restricted() then
        pending[p] = true
        DUI.AfterRestrictions(Auras.FitPending, "nameplates:aurafit")
    else
        refit(p)
    end
end

local function groupLayout(what, index)
    local s = sizeOf(what)
    return { layoutIndex = index or 1, elementWidth = s, elementHeight = heightOf(s), elementSpacing = Auras.GAP,
             lineSpacing = Auras.GAP + math.ceil(timeSize(s) / 2) }
end

-- Adds group k to container c. The client makes its buttons right here, the only
-- moment they can be styled in a battleground. Returns true once it's there.
local function addGroup(p, c, k, index)
    local what = c.kind
    local ok, err = pcall(c.AddAuraGroup, c, k.key, k.filter, {
        candidateFilters = k.candidateFilters,
        sortMethod = AuraContainerSortMethod.ExpirationOnly,
        sortDirection = AuraContainerSortDirection.Normal,
        maxFrameCount = 0,
        layout = groupLayout(what, index),
        initializeFrame = function(btn)
            initSquare(btn, what).others = index ~= nil
            pcall(btn.SetTooltipAnchorPoint, btn, "ANCHOR_TOP")
            c.buttons[#c.buttons + 1] = btn
            fit(btn, sizeOf(what), p)
        end,
    })
    if not ok then DUI.Print(string.format(DUI.L["Nameplate auras (%s): %s"], what, tostring(err))) end
    return ok
end

-- How many debuffs from other players a plate shows.
local function othersMax()
    local c = ns.cfg
    return c.debuffs and c.debuffFilter == "all" and c.maxOtherDebuffs or 0
end

-- Other players' debuffs come after yours in the same row. Their group is made only
-- once they're wanted, so nobody else pays for ten more icons on every plate. One
-- the client refused isn't asked for again.
local function wantOthers(p, c)
    if c.others == nil and othersMax() > 0 then
        c.others = addGroup(p, c, Auras.KINDS.debuffs.others, 2)
    end
    return c.others == true
end

local function newContainer(p, what)
    local ok, c = pcall(CreateFrame, "AuraContainer", nil, p, "CustomAuraContainerTemplate")
    if not ok or not c then return nil end
    c:EnableMouse(false)
    c.kind = what
    c.buttons = {}
    addGroup(p, c, Auras.KINDS[what])
    if what == "debuffs" then wantOthers(p, c) end
    return c
end

function Auras.Create(p)
    p.auras = {}
    for _, what in ipairs({ "debuffs", "cc", "defensives", "buffs", "helps" }) do
        p.auras[what] = newContainer(p, what)
    end
end

local function flow(c, point, h, v, line)
    local fd = AnchorUtil and AnchorUtil.FlowDirection
    call(c, "SetFlowLayoutAnchorPoint", point)
    if fd then call(c, "SetFlowLayoutGrowthDirection", fd[h], fd[v]) end
    call(c, "SetFlowLayoutMaximumLineSize", line)
end

-- Places a row (a client container, or the preview's stand-in row) where
-- Plate.PlaceSpots decided: at = { L = Spots.Layout's result, rel }.
-- Your debuffs (and a friendly plate's buffs) are never sized: the client sizes
-- the container to its icons, so anchored by its bottom center the row stays
-- centered and grows both ways. The purgeable buff row is the bar's width when it
-- grows from one end. The time sits on each icon's top edge, so no space is
-- reserved below.
function Auras.Place(f, what, at, p)
    local cfg, L = ns.cfg, at.L
    f:ClearAllPoints()
    f:SetPoint(L.point, at.rel, L.relPoint, L.x, L.y)
    if what == "cc" or what == "defensives" then
        local s = sizeOf(what)
        f:SetSize(s, heightOf(s))
        flow(f, "LEFT", "Right", "Up", s)
        return
    end
    if what == "buffs" and L.point ~= "BOTTOM" and L.point ~= "TOP" then
        f:SetSize(p.hp:GetWidth(), cfg.buffSize)
    end
    flow(f, L.flowAnchor, L.hDir, L.vDir, L.line)
end

-- How many icons fit on one line of a row.
local function perLine(size, line)
    return math.max(1, math.floor((line + Auras.GAP) / (size + Auras.GAP)))
end

-- A row's footprint: across, every icon it can show; up, an icon with its time
-- above it (crowd control: just the icon). With other players' debuffs the row
-- often fills a second line, so every line it can take is counted, each at most
-- `line` wide.
function Auras.Room(what, line)
    local c = ns.cfg
    local s = sizeOf(what)
    local n = 1
    if what == "debuffs" then n = c.maxDebuffs
    elseif what == "buffs" then n = c.maxBuffs
    elseif what == "helps" then n = type(c.friendly) == "table" and c.friendly.maxMyBuffs end
    n = math.max(1, tonumber(n) or 1)
    local single = what == "cc" or what == "defensives"
    local up = heightOf(s) + (single and 0 or math.ceil(timeSize(s) / 2))
    local others = what == "debuffs" and othersMax() or 0
    if others > 0 and line then
        n = n + others
        local per = perLine(s, line)
        up = up + (math.ceil(n / per) - 1) * (heightOf(s) + groupLayout(what).lineSpacing)
        n = math.min(n, per)
    end
    return n * s + (n - 1) * Auras.GAP, up
end

function Auras.Layout(p)
    local cfg = ns.cfg
    local a = p.auras
    -- Where each row goes is set by Plate.PlaceSpots after this.
    local d = a.debuffs
    if d then
        call(d, "SetAuraGroupLayout", "mine", groupLayout("debuffs"))
        call(d, "SetAuraGroupMaxFrameCount", "mine", cfg.debuffs and cfg.maxDebuffs or 0)
        if wantOthers(p, d) then
            call(d, "SetAuraGroupLayout", "others", groupLayout("debuffs", 2))
            call(d, "SetAuraGroupMaxFrameCount", "others", othersMax())
        end
    end
    local cc = a.cc
    if cc then
        call(cc, "SetAuraGroupLayout", "cc", groupLayout("cc"))
        call(cc, "SetAuraGroupMaxFrameCount", "cc", cfg.cc and 1 or 0)
    end
    local big = a.defensives
    if big then
        call(big, "SetAuraGroupLayout", "big", groupLayout("defensives"))
        call(big, "SetAuraGroupMaxFrameCount", "big", cfg.defensives and 1 or 0)
    end
    local b = a.buffs
    if b then
        call(b, "SetAuraGroupLayout", "steal", groupLayout("buffs"))
        call(b, "SetAuraGroupMaxFrameCount", "steal", cfg.buffs and cfg.maxBuffs or 0)
    end
    local m = a.helps
    if m then
        local f = type(cfg.friendly) == "table" and cfg.friendly or {}
        call(m, "SetAuraGroupLayout", "helps", groupLayout("helps"))
        call(m, "SetAuraGroupMaxFrameCount", "helps", f.myBuffs and f.maxMyBuffs or 0)
    end
    -- Resize buttons that already exist.
    Auras.Fit(p)
end

-- ---------------------------------------------------------------------
-- Options preview (Sample.lua)
-- ---------------------------------------------------------------------

-- A client container only shows a real unit's auras, so the preview draws
-- stand-ins: plain icons with the same look (dispel-colored edge, cropped art,
-- inner shadow, time on the top edge, halo on a purgeable buff), fitted by the
-- same code as the client's buttons.
local function newSample(row, what)
    local btn = CreateFrame("Frame", nil, row)
    local b = { sample = true }
    b.edge = btn:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.edge:SetTexture("Interface\\Buttons\\WHITE8x8")
    b.edge:SetAllPoints(btn)
    if what == "buffs" then
        b.halo = btn:CreateTexture(nil, "BACKGROUND", nil, -8)
        b.halo:SetTexture(Style.AURA_HALO)
        b.halo:SetBlendMode("ADD")
    end
    b.icon = btn:CreateTexture(nil, "ARTWORK")
    b.shade = btn:CreateTexture(nil, "ARTWORK", nil, 2)
    b.shade:SetTexture(DUI.MEDIA .. "inner-shadow.png")
    b.shade:SetVertexColor(0, 0, 0, 1)
    -- A debuff's clock, frozen part way through (ShowSample).
    if what == "debuffs" then
        b.clock = CreateFrame("Cooldown", nil, btn, "CooldownFrameTemplate")
        b.clock:SetDrawEdge(false)
        b.clock:SetDrawBling(false)
        b.clock:SetHideCountdownNumbers(true)
        b.clock:EnableMouse(false)
        b.clock:SetAllPoints(b.icon)
    end
    local top = b.clock and Style.OverSweep(btn, b.clock) or btn
    b.time = text(top, "CENTER")
    local c = Auras.TIME_COLOR
    DUI.Palette.Paint(b.time, "SetTextColor", c, 1)
    b.count = text(top, "RIGHT")
    buttons[btn] = b
    return btn
end

-- The stand-in row for what ("debuffs", "cc", "buffs", "helps") on a preview
-- plate, created on first use.
local function sampleRow(p, what)
    p.sampleAuras = p.sampleAuras or {}
    local row = p.sampleAuras[what]
    if not row then
        row = CreateFrame("Frame", nil, p)
        row.icons = {}
        p.sampleAuras[what] = row
    end
    return row
end

-- Shows list (icons: { icon, time, left, dispel, count }; left = the share of time left, for the sweep) in the what row, laid out the
-- way the client lays out its own (flow and spacing). An empty list hides it.
-- Returns the row.
function Auras.ShowSample(p, what, list)
    local row = sampleRow(p, what)
    local n = #list
    if n == 0 then
        row:Hide()
        return row
    end
    local size = sizeOf(what)
    local h, gap = heightOf(size), Auras.GAP
    -- Where Plate.PlaceSpots put the row (or here, for a new one), sized to its icons
    -- and filled from the end it grows away from.
    local at = p.spotAt and p.spotAt[what]
    if at then Auras.Place(row, what, at, p) end
    local fromRight = at ~= nil and at.L.hDir == "Left"
    local down = at ~= nil and at.L.vDir == "Down"
    local per = at and at.L.line and perLine(size, at.L.line) or n
    local step = h + groupLayout(what).lineSpacing
    local across = math.min(n, per)
    row:SetSize(across * size + (across - 1) * gap, h + (math.ceil(n / per) - 1) * step)
    local corner = (down and "TOP" or "BOTTOM") .. (fromRight and "RIGHT" or "LEFT")
    for i, aura in ipairs(list) do
        local btn = row.icons[i] or newSample(row, what)
        row.icons[i] = btn
        local b = buttons[btn]
        fitNow(btn, size, p)
        btn:ClearAllPoints()
        local x = (i - 1) % per * (size + gap)
        local y = math.floor((i - 1) / per) * step
        btn:SetPoint(corner, row, corner, fromRight and -x or x, down and -y or y)
        local col = Auras.DispelColor(aura.dispel or "None") or Auras.NO_DISPEL
        b.edge:SetVertexColor(Style.Soften(col[1], col[2], col[3]))
        if b.halo then
            local m = Auras.DispelColor(aura.dispel or "Magic") or Auras.DispelColor("Magic")
            b.halo:SetVertexColor(Style.Soften(m[1], m[2], m[3]))
        end
        -- The one about to run out shows the refresh light.
        local lit = aura.refresh and refreshOf(what)
        if lit and not b.light then b.light = newLight(btn) end
        if b.light then
            paintLight(b.light, btn, size)
            for _, t in pairs(b.light) do t:SetShown(lit ~= nil and lit ~= false) end
        end
        b.icon:SetTexture(aura.icon)
        b.time:SetText(aura.time or "")
        b.count:SetText(aura.count and tostring(aura.count) or "")
        if b.clock then
            -- A long span started that far back, so the preview's sweep barely moves.
            local on = swipeOf(what)
            styleSwipe(b.clock, on)
            if on then
                local span, left = Auras.SAMPLE_SWIPE_SPAN, aura.left or 0.6
                b.clock:SetCooldown(GetTime() - (1 - left) * span, span)
                b.clock:Show()
            else
                b.clock:Hide()
            end
        end
        btn:Show()
    end
    for i = n + 1, #row.icons do row.icons[i]:Hide() end
    row:Show()
    return row
end

-- Points the containers at the plate's unit (nil = none). Enemy plates get all of
-- them; friendly plates only the one for your own buffs (when enabled).
-- Whether the big defensive slot reads this plate's unit as a hostile NPC.
function Auras.MobSlot(p, unit)
    if not unit or p.friendly then return false end
    return ns.Plate.Plain(UnitIsPlayer, unit) ~= true
end

-- The slot's group follows the unit a pooled plate shows now: a mob's buffs
-- nobody can dispel, an enemy player's when picked, or the named list. Only a
-- change is handed to the client.
local function defensivesFor(p, unit)
    local c = p.auras and p.auras.defensives
    if not c then return end
    local k = Auras.KINDS.defensives
    local cand = k.candidateFilters
    if Auras.MobSlot(p, unit) then
        cand = Auras.MOB_CANDIDATES
    elseif unit and not p.friendly and ns.cfg.defensivesShort == true then
        cand = Auras.PLAYER_CANDIDATES
    end
    if (c.candidates or k.candidateFilters) == cand then return end
    local filter = cand == k.candidateFilters and k.filter or Auras.MOB_DEFENSIVES
    if DUI.SafeCall(c.SetAuraGroupFilterString, c, k.key, filter)
        and DUI.SafeCall(c.SetAuraGroupCandidateFilters, c, k.key, cand) then
        c.candidates = cand
    end
end

function Auras.SetUnit(p, unit)
    defensivesFor(p, unit)
    local fc = ns.cfg.friendly
    local mine = type(fc) == "table" and fc.myBuffs == true
    for what, c in pairs(p.auras or {}) do
        local friendly = Auras.KINDS[what].friendly == true
        if unit and friendly == (p.friendly == true) and (mine or not friendly) then
            call(c, "SetUnit", unit)
            call(c, "SetEnabled", true)
            c:Show()
        else
            call(c, "SetEnabled", false)
            c:Hide()
        end
    end
end
