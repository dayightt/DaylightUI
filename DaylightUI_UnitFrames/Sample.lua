-- Sample frames drawn inside another window. The setup guide shows your frame
-- and a target side by side so each choice can be seen without test mode.
-- Plain, non-secure frames, laid out from the current settings on each Refresh.

local _, ns = ...
local DUI = DaylightUI
local isSecret = DUI.IsSecret
local UF, Pixel = ns.UF, DUI.Pixel

local Sample = {}
ns.Sample = Sample

Sample.GAP = 56     -- gap between the two frames' rings
Sample.UNITS = { "player", "target" }
-- Your sample's power, by class (anyone else: mana).
Sample.POWER = { WARRIOR = "RAGE", ROGUE = "ENERGY" }

Sample.YOU = { health = 80, healthValue = 2480, power = 65, powerValue = 2080, pvp = true }

function Sample.You()
    local s = UF.You("player", Sample.YOU, "WARRIOR")
    s.powerToken = Sample.POWER[s.class] or "MANA"
    local level = UnitLevel("player")
    if type(level) ~= "number" or isSecret(level) then level = 60 end
    s.level = level
    s.faction = UnitFactionGroup("player")
    return s
end

-- A box holding the two sample frames (box.frames.player and .target).
-- box.Refresh() redraws them from the settings. Size the box first.
function Sample.Pair(parent)
    local box = CreateFrame("Frame", nil, parent)
    box.frames = {}
    for _, spec in ipairs(ns.SPECS) do
        for _, unit in ipairs(Sample.UNITS) do
            if spec.unit == unit then
                local f = CreateFrame("Button", nil, box)
                UF.Build(f, spec)
                f:EnableMouse(false)   -- display only, no clicks or tooltip
                box.frames[unit] = f
            end
        end
    end
    function box.Refresh() Sample.Layout(box) end
    return box
end

-- Apply the current paint settings now. The host window may redraw before the
-- module's own refresh, which waits until combat ends.
function Sample.UseSettings(db)
    ns.SwapSizes(db)   -- a new style's own heights
    UF.ConfigureColors(db.colors)
    UF.SLANT = tonumber(db.look and db.look.slant) or 0.21
end

-- How far a frame's portrait ring reaches out past its outer end.
function Sample.Reach(f)
    local p = f.portrait
    if not (p and p:IsShown()) then return 0 end
    return f.ringReach or 0   -- set by UF.LayoutPortrait in either style
end

function Sample.Layout(box)
    local db = ns.module and ns.module.db
    if not db then return end
    Sample.UseSettings(db)
    local width, tab, foot = Sample.GAP, 0, 0
    for _, unit in ipairs(Sample.UNITS) do
        local f = box.frames[unit]
        local cfg, text = ns.ConfigFor(db, f.spec)
        UF.WearIcons(f, db.portraits)
        f:SetScale(1)
        f:SetSize(2 * Pixel.Snap(f, cfg.width / 2), 2 * Pixel.Snap(f, cfg.height / 2))
        UF.Layout(f, cfg, text, true)
        f.test = unit == "player" and Sample.You() or ns.Test.SAMPLES.target
        UF.ShowSample(f)
        width = width + f:GetWidth() + Sample.Reach(f)
        if f.tab and f.tab:IsShown() then tab = math.max(tab, f.tabHeight or UF.TAB_HEIGHT) end
        foot = math.max(foot, f.foot or 0)   -- a style's power line
    end
    -- Big frames shrink together to fit the box. The pair is centered, counting
    -- the name tabs and Ribbon's lines.
    local room = box:GetWidth() or 0
    local scale = (room > 0 and width > room) and room / width or 1
    local you, them = box.frames.player, box.frames.target
    you:SetScale(scale)
    them:SetScale(scale)
    -- Offsets are in the frames' own scaled units.
    local dx, dy = Sample.GAP / 2 / scale, (foot - tab) / 2 / scale
    you:ClearAllPoints()
    you:SetPoint("RIGHT", box, "CENTER", -dx, dy)
    them:ClearAllPoints()
    them:SetPoint("LEFT", box, "CENTER", dx, dy)
end

-- Two player samples side by side, one per portrait look, each named under it
-- (the "New portrait mode" question and the welcome). Both are the standard
-- player frame from the defaults, so the two looks compare on their own and
-- not on the player's profile; nothing is written and the real frames keep
-- their settings.
Sample.LOOKS = {
    { key = "socket", name = "2.0", line = "The border runs around both." },
    { key = "classic", name = "Classic", line = "The ring lies over the frame." },
}
-- The setup guide asks about every look there is.
Sample.GUIDE_LOOKS = { Sample.LOOKS[1], Sample.LOOKS[2],
    { key = "bare", name = "No background", line = "Just the picture, with nothing behind it." },
}
Sample.LOOK_FRAME = 64    -- the room each sample frame gets, ring and name tab included
Sample.LOOK_GAP = 6

-- looks: which ones (Sample.LOOKS without it).
function Sample.Looks(parent, looks)
    local Style = DUI.Style
    local L = DUI.L
    local box = CreateFrame("Frame", nil, parent)
    box.looks = looks or Sample.LOOKS
    box.reach = {}   -- how far each look's portrait sticks out past its frame
    box.frames, box.names, box.lines = {}, {}, {}
    local spec
    for _, s in ipairs(ns.SPECS) do
        if s.unit == "player" then spec = s end
    end
    for _, look in ipairs(box.looks) do
        local f = CreateFrame("Button", nil, box)
        UF.Build(f, spec)
        f:EnableMouse(false)
        box.frames[look.key] = f
        local name = Style.Text(box, Style.SIZE.body, "CENTER")
        name:SetText(L[look.name])
        box.names[look.key] = name
        local line = Style.Text(box, Style.SIZE.small, "CENTER")
        line:SetText(L[look.line])
        box.lines[look.key] = line
    end
    box.HEIGHT = Sample.LOOK_FRAME + Sample.LOOK_GAP + Style.SIZE.body + 4 + Style.SIZE.small + 2
    function box.Refresh(width) Sample.LayoutLooks(box, width) end
    return box
end

function Sample.LayoutLooks(box, width)
    local D = ns.DEFAULTS
    if not (D and ns.module) then return end
    local Style = DUI.Style
    width = (type(width) == "number" and width > 0) and width or 340
    box:SetSize(width, box.HEIGHT)
    local col = width / #box.looks
    for i, look in ipairs(box.looks) do
        local f = box.frames[look.key]
        local base, text = ns.ConfigFor(D, f.spec)
        local cfg = {}
        for k, v in pairs(base) do cfg[k] = v end
        cfg.portraitLook = look.key
        cfg.portraitAt = "frame"
        cfg.style = "daylight"
        local icons = D.portraits
        if look.key == "bare" then
            -- The icons that come with it, cut out of their circles.
            icons = {}
            for k, v in pairs(D.portraits) do icons[k] = v end
            icons.icons, icons.npcLook = "daylightspecbare", "daylightbare"
        end
        UF.WearIcons(f, icons)
        f:SetScale(1)
        f:SetSize(2 * Pixel.Snap(f, cfg.width / 2), 2 * Pixel.Snap(f, cfg.height / 2))
        UF.Layout(f, cfg, text, true)
        -- The looks are about the portrait: no PvP badge on them.
        local you = Sample.You()
        you.pvp = false
        f.test = you
        UF.ShowSample(f)
        -- Nor incoming heals or shields: their bars at the health's end can
        -- leave a sliver even at nothing, which reads as part of the look.
        for _, bar in ipairs({ f.heals, f.healsOther, f.absorbs, f.healAbsorbs, f.overshield }) do
            if bar then
                bar:Hide()
                if bar.wedge then bar.wedge:Hide() end
            end
        end
        -- Shrink to the room: the bar and the ring past its end across, the
        -- ring (or the name tab over the bar) up and down.
        local reach = Sample.Reach(f)
        box.reach[look.key] = reach
        local p = f.portrait
        local tall = math.max(f:GetHeight() + 2 * ((f.tab and f.tab:IsShown()) and (f.tabHeight or UF.TAB_HEIGHT) or 0),
            (p and p:IsShown()) and p:GetHeight() or 0)
        local scale = math.min(1, (col - 16) / (f:GetWidth() + reach), Sample.LOOK_FRAME / tall)
        f:SetScale(scale)
        local mid = (i - 0.5) * col
        f:ClearAllPoints()
        f:SetPoint("CENTER", box, "TOPLEFT", (mid + reach / 2 * scale) / scale, -(Sample.LOOK_FRAME / 2) / scale)
        local name, line = box.names[look.key], box.lines[look.key]
        Style.InkText(name, "VALUE")
        Style.InkText(line, "LABEL")
        name:ClearAllPoints()
        name:SetPoint("TOP", box, "TOPLEFT", mid, -(Sample.LOOK_FRAME + Sample.LOOK_GAP))
        name:SetWidth(col - 8)
        line:ClearAllPoints()
        line:SetPoint("TOP", name, "BOTTOM", 0, -4)
        line:SetWidth(col - 8)
    end
end

-- Instant casts on or off (the setup guide and the welcome): your frame from
-- the defaults twice, the On one with your cast bar under it playing an
-- instant of your class every INSTANT_EVERY seconds while it shows, the Off
-- one with nothing under it, as an instant leaves it.
Sample.INSTANT_LOOKS = {
    { key = "on", name = "Show them", line = "It comes out full and empties over the global cooldown." },
    { key = "off", name = "Casts only", line = "The bar comes out only while you cast, as before." },
}
Sample.INSTANT_ART = 84     -- the frame and the bar under it
Sample.INSTANT_EVERY = 2    -- seconds between two instants in the preview
Sample.INSTANT_DROP = 2     -- the bar's gap under the frame
Sample.INSTANT_NAME = 14    -- room between the bar's shadow and the look's name

function Sample.InstantLooks(parent)
    local Style = DUI.Style
    local L = DUI.L
    local box = CreateFrame("Frame", nil, parent)
    box.frames, box.names, box.lines, box.bars = {}, {}, {}, {}
    local spec
    for _, s in ipairs(ns.SPECS) do
        if s.unit == "player" then spec = s end
    end
    for _, look in ipairs(Sample.INSTANT_LOOKS) do
        local holder = CreateFrame("Frame", nil, box)
        local f = CreateFrame("Button", nil, holder)
        UF.Build(f, spec)
        f:EnableMouse(false)
        holder.unitFrame = f
        if look.key == "on" then
            local h = ns.CastBar.Create("player", nil, nil, { kind = "player", parent = holder, preview = true })
            h:EnableMouse(false)
            box.bars.on = h
            -- An instant now and again while the card shows, none while it's away.
            local function play()
                if h:IsVisible() then ns.CastBar.PlayInstant(h, true) end
            end
            holder:SetScript("OnShow", function(self)
                play()
                if not self.ticker then self.ticker = C_Timer.NewTicker(Sample.INSTANT_EVERY, play) end
            end)
            holder:SetScript("OnHide", function(self)
                if self.ticker then self.ticker:Cancel() end
                self.ticker = nil
            end)
        end
        box.frames[look.key] = holder
        local name = Style.Text(box, Style.SIZE.body, "CENTER")
        name:SetText(L[look.name])
        box.names[look.key] = name
        local line = Style.Text(box, Style.SIZE.small, "CENTER")
        line:SetText(L[look.line])
        box.lines[look.key] = line
    end
    box.HEIGHT = Sample.INSTANT_ART + Sample.INSTANT_NAME + Style.SIZE.body + 4 + Style.SIZE.small + 2
    function box.Refresh(width) Sample.LayoutInstantLooks(box, width) end
    return box
end

function Sample.LayoutInstantLooks(box, width)
    local D = ns.DEFAULTS
    if not (D and ns.module) then return end
    local Style = DUI.Style
    width = (type(width) == "number" and width > 0) and width or 340
    box:SetSize(width, box.HEIGHT)
    local half = width / 2
    for i, look in ipairs(Sample.INSTANT_LOOKS) do
        local holder = box.frames[look.key]
        local f = holder.unitFrame
        local cfg, text = ns.ConfigFor(D, f.spec)
        UF.WearIcons(f, D.portraits)
        f:SetSize(2 * Pixel.Snap(f, cfg.width / 2), 2 * Pixel.Snap(f, cfg.height / 2))
        UF.Layout(f, cfg, text, true)
        f.test = Sample.You()
        UF.ShowSample(f)
        local c = D.playerCastbar
        local barH = c.height
        -- Everything that reaches past the frame: the name tab above it, the
        -- portrait ring out at its end and above and below it, the bar under it.
        local fH, fW = f:GetHeight(), f:GetWidth()
        local reach = Sample.Reach(f)
        local p = f.portrait
        local ringH = (p and p:IsShown()) and p:GetHeight() or 0
        local tab = (f.tab and f.tab:IsShown()) and (f.tabHeight or UF.TAB_HEIGHT) or 0
        local over = math.max(tab, (ringH - fH) / 2)
        local under = math.max(Sample.INSTANT_DROP + barH, (ringH - fH) / 2)
        local tall, wide = over + fH + under, fW + reach
        holder:SetSize(wide, tall)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", holder, "TOPLEFT", reach, -over)
        local h = box.bars[look.key]
        if h then
            ns.CastBar.Layout(h, { enabled = true, at = "free", x = 0, y = 0, width = fW, height = barH,
                showIcon = c.showIcon, slant = c.slant, slantLeft = c.slantLeft, slantUnder = c.slantUnder,
                slantUnderLeft = c.slantUnderLeft, ownAngle = c.ownAngle, lean = c.lean, reverseFill = c.reverseFill,
                fitFrame = false, spell = c.spell, time = c.time, shell = c.shell })
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -Sample.INSTANT_DROP)
            ns.CastBar.ShowSample(h, ns.Test.CASTS.player)
            -- Away until an instant goes off, as in play.
            DUI.Motion.AlphaTo(h, 0, 0)
            ns.CastBar.PlayInstant(h, true)
        end
        -- Shrink it all to the card, centered on its column.
        local scale = math.min(1, (half - 24) / wide, Sample.INSTANT_ART / tall)
        holder:SetScale(scale)
        local mid = (i - 0.5) * half
        holder:ClearAllPoints()
        holder:SetPoint("TOP", box, "TOPLEFT", mid / scale, -(Sample.INSTANT_ART - tall * scale) / 2 / scale)
        local name, line = box.names[look.key], box.lines[look.key]
        Style.InkText(name, "VALUE")
        Style.InkText(line, "LABEL")
        name:ClearAllPoints()
        name:SetPoint("TOP", box, "TOPLEFT", mid, -(Sample.INSTANT_ART + Sample.INSTANT_NAME))
        name:SetWidth(half - 8)
        line:ClearAllPoints()
        line:SetPoint("TOP", name, "BOTTOM", 0, -4)
        line:SetWidth(half - 8)
    end
end
