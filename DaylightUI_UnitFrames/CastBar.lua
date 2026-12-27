-- Cast bars. The client drives the fill from a duration object and picks
-- the interruptible color from a (possibly secret) flag, so no cast timing
-- is ever read or computed here. Every cast event just re-asks the client
-- what the unit is casting now. The player's bar stands alone; the target's
-- sits inside the target frame over its power bar while a cast runs.
-- Colors (casting, channeling, can't be interrupted, interrupted), the
-- spell name and the timer's format are settings (db.casts, CB.Configure).
-- An interrupted cast can stay up a moment, full and red, saying so.

local _, ns = ...
local DUI = DaylightUI
local isSecret = DUI.IsSecret
local Style, Pixel = DUI.Style, DUI.Pixel

local CB = {}
ns.CastBar = CB

-- Text inside a power bar is as tall as the bar, never under the smallest
-- text size: a smaller one was hard to read mid-fight, and the outline keeps
-- a letter that pokes past a thin bar readable.
function CB.FitText(barHeight)
    return math.max(DUI.Style.SIZE.tiny, math.floor(barHeight + 0.5))
end
CB.TEXT_SIZE = 12    -- a text's size when it has none saved
CB.PAD = 3            -- the text's distance from the bar's ends

local EVENTS = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE",
    "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
}
-- An Evoker's empowered spells (hold the key to charge, let go to cast) have
-- events of their own. Only retail has such spells.
if DUI.IS_RETAIL then
    for _, e in ipairs({ "UNIT_SPELLCAST_EMPOWER_START", "UNIT_SPELLCAST_EMPOWER_UPDATE", "UNIT_SPELLCAST_EMPOWER_STOP" }) do
        EVENTS[#EVENTS + 1] = e
    end
end

CB.HOLD = 0.6         -- seconds an interrupted cast stays up
CB.SLIDE = 0.2        -- seconds the bar under the player frame takes to slide out or back
CB.CLIP_MARGIN = 30   -- the slide's clip reaches this far past the frame's sides, for shadows
CB.AT_GAP = 6         -- gap between a frame and a cast bar above or below it

-- Instant casts (casts.instant): your bar comes out full on a spell with no
-- cast time and empties over the global cooldown, so you see each one go off
-- and when the next can. Forever reports the global cooldown on 29515; 61304,
-- the one newer clients use, answers nothing here.
-- Retail has no spell 29515, and 61304 is its "Global Cooldown".
CB.GCD_SPELL = DUI.ForGame(29515, 61304)
CB.INSTANT_MIN = 1.0   -- the shortest global cooldown: a spell sooner than this didn't start one
CB.INSTANT_GAP = 0.15  -- after the global cooldown the bar waits this long for a queued spell
CB.LIGHT_W = 68        -- the light that runs across the bar as an instant goes off
CB.LIGHT_ALPHA = 0.75

-- The latency zone (casts.latency): the part of your bar the fill reaches
-- last, as wide as the time the server takes to hear you. Once the fill is in
-- it you can move or press the next spell. Measured from your spell's send to
-- its start, never less than the game's world latency (some clients start a
-- cast the same frame they send it, a gap of nothing).
CB.LAG_MAX = 0.5       -- the most of the bar a lag spike may cover
CB.LAG_SANE = 2        -- seconds: a send older than this isn't this cast's
CB.LAG_SAMPLE = 0.12   -- the sample bar's zone
CB.PING_FALLBACK = 0.12 -- seconds, until the game reports latency
CB.LAG_MIN_PX = 3      -- the thinnest zone drawn, so a tiny delay still shows

-- Where each bar may sit (setting "at"), default first. The player's hangs
-- under its frame ("below", sliding out), the target's and focus's cover the
-- power bar ("power"). Any of them can sit above or below its frame at its own
-- size ("above", "below") or stand on its own mover ("free"). The target's can
-- also hang under its frame ("slide"), mirroring the player's, and so can the focus's. The player's
-- can sit between its frame and the target's ("middle"): both ends angled,
-- wider at the bottom, each end parallel to the frame beside it, with the
-- swing timers fanning out underneath (Swing.lua).
CB.AT = {
    player = { "below", "above", "middle", "free" },
    target = { "power", "above", "below", "slide", "free" },
    focus = { "power", "above", "below", "slide", "free" },
    -- Each party member's (PartyCasts.lua): "free" sits beside its frame.
    party = { "power", "slide", "free" },
}
-- Bosses and arena opponents (Stacks.lua): the focus's places, "free" beside its frame.
if DUI.IS_RETAIL then CB.AT.boss, CB.AT.arena = CB.AT.focus, CB.AT.focus end
-- Whose bars can be an enemy's cast to interrupt.
CB.KICKABLE = { target = true, focus = true, boss = true, arena = true }
CB.AT_LABELS = { power = "Inside the frame", above = "Above the frame", below = "Below the frame",
                 slide = "Under the frame (slides out)", middle = "Between your frame and the target's",
                 free = "On its own (unlock to move)" }

-- The spot a bar's settings ask for, or the unit's default. In a style whose
-- power is a thin line under the frame (ns.STYLES line), a bar meant to sit inside the frame sits below it at its
-- own size instead. The same goes for a frame without a power bar to sit on
-- (UF.ShowsPower) or whose power bar stands on its own (powerAt "free").
function CB.At(unit, cfg)
    local list = CB.AT[unit] or CB.AT.target
    local at = type(cfg) == "table" and cfg.at
    local found = list[1]
    for _, v in ipairs(list) do
        if v == at then found = at end
    end
    if found == "power" then
        local db = ns.module and ns.module.db
        local u = type(db) == "table" and db[unit]
        if type(u) == "table" and (ns.UF.StyleDef(u).line or ns.UF.StyleDef(u).backdrop or not ns.UF.ShowsPower(u) or u.powerAt == "free") then
            -- A party bar has no "below" and hangs under its frame instead.
            return unit == "party" and "slide" or "below"
        end
    end
    return found
end

-- How far up past the bottom of frame f a bar hung under it tucks: the frame's
-- border, so the borders overlap. In Ribbon it goes under the power line,
-- overlapping the line's border (negative means below the frame's bottom).
function CB.Lift(f, fT)
    local line = f.line
    if (f.foot or 0) > 0 and line then return Pixel.Px(line, Style.BorderPx(line)) - f.foot end
    return fT
end

-- A bar at its own size above or below frame f, centered and nudged by x/y.
-- Above clears the name tab when there is one. Protected parent, so out of
-- combat only (layout runs through AfterCombat).
function CB.PlaceAt(h, f, at, x, y)
    x, y = tonumber(x) or 0, tonumber(y) or 0
    h:ClearAllPoints()
    if at == "above" then
        local rel = (f.tab and f.tab:IsShown()) and f.tab or f
        h:SetPoint("BOTTOM", rel, "TOP", x, CB.AT_GAP + y)
    else
        -- Under Ribbon's power line too (f.foot).
        h:SetPoint("TOP", f, "BOTTOM", x, -CB.AT_GAP - (f.foot or 0) + y)
    end
end

local clipIn, textOpt
local function color(c) return CreateColor(c[1], c[2], c[3], 1) end
local WHITE = CreateColor(1, 1, 1, 1)
-- A fill's color for one paint (only its numbers are read), kept to make none per cast.
local scratch = { r = 1, g = 1, b = 1 }
local function scratchColor(r, g, b)
    scratch.r, scratch.g, scratch.b = r, g, b
    return scratch
end
-- The colors and text settings, from db.casts (CB.Configure).
CB.cfg = { cast = Style.CAST.normal, channel = Style.CAST.normal, locked = Style.CAST.locked,
           interrupted = { 0.52, 0.17, 0.15 }, flash = true,
           kickStyle = "blade", kickedBy = true, kickedByPos = "right", kickMark = false }
-- Each bar's colors (class color, cast, channel, can't interrupt, interrupted):
-- yours from db.casts, the target's from db.targetCasts.
local palettes = {}          -- "player" / "target" -> { cfg, normal, channel, locked }
local marked = {}            -- bars with an interrupt mark (target and focus)

local function palette(c)
    return { cfg = c, normal = color(c.cast), channel = color(c.channel), locked = color(c.locked) }
end
palettes.player = palette(CB.cfg)

-- cfg: the shared settings and your bar's colors. target: the target bar's
-- colors (defaults to yours).
function CB.Configure(cfg, target)
    if type(cfg) ~= "table" then return end
    CB.cfg = cfg
    palettes.player = palette(cfg)
    palettes.target = type(target) == "table" and palette(target) or nil
end

-- A bar's colors: the target's own for a target bar, else yours.
local function colorsOf(h)
    return (h.unit ~= "player" and palettes.target) or palettes.player
end

-- A piece claimed by a plugin (DaylightUI.API's Paint, kind "castbar") is left
-- to it and never colored or textured here.
local function owned(part)
    local R = DUI.APIReport
    return type(R) == "table" and R.Owned("castbar", part) == true
end
-- The empty part, unless a plugin claimed it.
local function backOf(h)
    if owned("back") then return nil end
    return Style.BarBack(h.bar)
end

-- A bar's spell name or time setting, with what it means when unset.
local TEXT_DEFAULTS = {
    spell = { show = true, pos = "left", color = { 1, 1, 1 } },
    time = { show = true, pos = "right", format = "left", color = { 1, 1, 1 } },
    target = { show = false, pos = "right", color = "class" },
}
function textOpt(t, key, kind)
    local v
    if type(t) == "table" then v = t[key] end
    if type(v) == "nil" then return TEXT_DEFAULTS[kind][key] end
    return v
end
local function showsName(h) return textOpt(h.spellCfg, "show", "spell") ~= false end
local function timeMode(h)
    if textOpt(h.timeCfg, "show", "time") == false then return "none" end
    return textOpt(h.timeCfg, "format", "time")
end

-- Where the time sits, from CB.Layout: a point on the bar and its offsets.
-- Split, the whole seconds end at that point and the tenths start there, in a
-- box as wide as the widest tenth, so the seconds stand still while the tenths
-- count down (the font's digits aren't all one width).
-- The two pieces overlap by h.fracPad (fracWidth), the room an outline and the
-- font's spacing add when one number is drawn as two texts.
local function placeTime(h, split)
    local at = h.timeAt
    local pad = split and h.fracPad or 0
    if not at or (h.timeSplit == split and h.timePad == pad) then return end
    h.timeSplit, h.timePad = split, pad
    h.time:ClearAllPoints()
    h.timeFrac:ClearAllPoints()
    if split then
        h.time:SetJustifyH("RIGHT")
        h.timeFrac:SetJustifyH("LEFT")
        if at.point == "RIGHT" then
            h.timeFrac:SetPoint("RIGHT", h.bar, "RIGHT", at.x, at.y)
            h.time:SetPoint("RIGHT", h.timeFrac, "LEFT", pad, 0)
        else
            h.time:SetPoint("RIGHT", h.bar, at.point, at.x, at.y)
            h.timeFrac:SetPoint("LEFT", h.time, "RIGHT", -pad, 0)
        end
    else
        h.time:SetJustifyH(at.justify)
        h.time:SetPoint(at.point, h.bar, at.point, at.x, at.y)
        h.timeFrac:SetText("")
    end
end

-- The tenths box's width: the widest ".N" with what follows it. The tenths wear
-- the seconds' font (a plugin may have set its own on the time text), and are
-- measured again only when that or the text after them changes.
local function fracWidth(h, rest)
    local f = h.timeFrac
    local font, size, flags = h.time:GetFont()
    local key = rest .. "|" .. tostring(font) .. tostring(size) .. tostring(flags)
    if h.fracKey == key then return h.fracW end
    if font then f:SetFont(font, size, flags) end
    f:SetWidth(0)
    local w = 0
    for n = 0, 9 do
        f:SetText("." .. n .. rest)
        local sw = f:GetStringWidth()
        if type(sw) == "number" and sw > w then w = sw end
    end
    -- What drawing "0.0" as "0" and ".0" costs over drawing it whole.
    local function width(t)
        f:SetText(t)
        local sw = f:GetStringWidth()
        return type(sw) == "number" and sw or 0
    end
    local pad = width("0") + width(".0") - width("0.0")
    h.fracPad = pad > 0 and math.floor(pad + 0.5) or 0
    h.fracKey, h.fracW = key, math.ceil(w) + 1
    return h.fracW
end

-- Time text set whole (cleared, a sample), not split.
function CB.SetTime(h, text)
    placeTime(h, false)
    h.time:SetText(text)
end

-- The timer's text: time left, left / total, or none. Your own casts' times
-- are plain and split (placeTime); other units' can be secret, so they're
-- handed to the text whole.
function CB.WriteTime(h, d)
    local mode = timeMode(h)
    if mode == "none" then CB.SetTime(h, "") return end
    local left = d:GetRemainingDuration()
    local total = mode == "total" and d.GetTotalDuration and d:GetTotalDuration() or nil
    local pos = h.timeAt and h.timeAt.point
    if pos == "LEFT" or isSecret(left) or isSecret(total) or type(left) ~= "number" then
        placeTime(h, false)
        if type(total) ~= "nil" then h.time:SetFormattedText("%.1f / %.1f", left, total)
        else h.time:SetFormattedText("%.1f", left) end
        return
    end
    local whole, tenth = string.format("%.1f", math.max(left, 0)):match("^(%d+)%.(%d)$")
    local rest = type(total) == "number" and string.format(" / %.1f", total) or ""
    local fw = fracWidth(h, rest)
    placeTime(h, true)
    h.timeFrac:SetWidth(fw)
    h.timeFrac:SetTextColor(h.time:GetTextColor())
    h.time:SetText(whole or "")
    h.timeFrac:SetText("." .. (tenth or "0") .. rest)
end

-- into: a bar inside attachTo to cover while casting (the target's power bar).
-- Without it the cast bar is a standalone shelled frame.
-- opts (party members, PartyCasts.lua): kind is the settings unit ("party"),
-- parent is the frame a standalone bar lives in (no name and no mover, so it
-- inherits that frame's scale and fade). unit may be nil until the frame has
-- one (CB.SetUnit).
function CB.Create(unit, attachTo, into, opts)
    opts = opts or {}
    local home = opts.parent or UIParent
    local name = not attachTo and not opts.parent and ("DaylightUICastBar_" .. unit) or nil
    local h = CreateFrame("Frame", name, attachTo or home)
    h.unit, h.attached, h.into = unit, attachTo, into
    h.kind, h.home, h.inFrame = opts.kind or unit, home, type(opts.parent) ~= "nil"
    if into then
        -- Opaque, so the power bar underneath doesn't show through. The frame
        -- keeps it so Layers can move it with the power bar it covers.
        h:SetFrameLevel(into:GetFrameLevel() + 2)
        attachTo.insideCast = h
        h.bg = h:CreateTexture(nil, "BACKGROUND")
        h.bg:SetAllPoints(h)
        local b = Style.BACKGROUND
        DUI.Palette.Paint(h.bg, "SetColorTexture", b, 1)
    else
        Style.Shell(h)
        Style.Slant(h, nil, 0)
    end
    local media = ns.UF.MEDIA.cast[h.kind] or ns.UF.MEDIA.cast.target
    h.bar = Style.Bar(h, nil, media.bar)
    -- Its bar animation is the cast bar's own (<kind>Castbar.barFx).
    DUI.BarFx.Track(h.bar, "cast", nil, nil, nil, DUI.BarFx.Reader(function()
        local d = ns.module and ns.module.db
        local c = d and d[h.kind .. "Castbar"]
        return c and c.barFx
    end))
    if not into then
        Style.Clip(h, h.bar:GetStatusBarTexture(), "inner")
        Style.Clip(h, Style.BarBack(h.bar), "inner")
    else
        -- Inside the frame: cut to its angled end, like the bar it covers.
        local cut = into:GetStatusBarTexture()
        Style.ClipLike(h.bg, cut)
        Style.ClipLike(h.bar:GetStatusBarTexture(), cut)
        Style.ClipLike(Style.BarBack(h.bar), cut)
    end
    Style.SetBarColor(h.bar, Style.CAST.normal[1], Style.CAST.normal[2], Style.CAST.normal[3])
    local overlay = CreateFrame("Frame", nil, h)
    overlay:SetAllPoints(h)
    overlay:SetFrameLevel(h.bar:GetFrameLevel() + 3)
    -- The spell icon sits over the bar's level; the fill starts past it (CB.Layout).
    if not attachTo then
        h.icon = overlay:CreateTexture(nil, "ARTWORK")
        Style.CropIcon(h.icon)
    end
    h.text = Style.Text(overlay, 12, "LEFT", media.font)
    h.time = Style.Text(overlay, 12, "RIGHT", media.font)
    h.timeFrac = Style.Text(overlay, 12, "LEFT", media.font)
    -- Hung under its frame, it slides down from underneath. When it goes back
    -- under, it hides at the end.
    h.slide = DUI.Motion.Slider(function() CB.Hang(h) end, { parent = h, dur = CB.SLIDE,
        done = function(s) if s.p == 0 then h:Hide() end end })
    h:HookScript("OnShow", function(self)
        if self.covers and self.covers() then
            -- The swing timers stand in its spot: it takes their place at once
            -- instead of sliding out across them.
            self.slide:Jump(1)
        elseif self.column and self.column.f:IsVisible() then
            self.slide:Jump(0)
            self.slide:To(1)
        else
            self.slide:Jump(1)
        end
    end)
    -- Inside a frame the bar covers the power bar, so the power text would run
    -- into the spell name: it fades out while the bar shows. Only the show and
    -- hide matter here, so a secret cast never gets read. underCast tells the
    -- power text's writers to leave its alpha alone until the bar goes.
    if into then
        h:HookScript("OnShow", function(self)
            local t = attachTo.powerText
            if type(t) ~= "table" then return end
            if self.coveredText and self.coveredText ~= t then self.coveredText.underCast = nil end
            self.coveredText = t
            if t.underCast then return end
            t.underCast = true
            DUI.Motion.Fade(t, 1, 0, DUI.Motion.FAST)
        end)
        h:HookScript("OnHide", function(self)
            local t = self.coveredText
            self.coveredText = nil
            if not t then return end
            t.underCast = nil
            -- Hidden at full power: its alpha is the game's answer (secret in a
            -- fight), so it is written straight back rather than faded to.
            local u = attachTo.unitToken
            if attachTo.hideFullPower and type(u) == "string" then
                ns.UF.PowerTextAlpha(t, u, true)
            else
                DUI.Motion.Fade(t, 0, 1, DUI.Motion.FAST)
            end
        end)
    end
    h:Hide()
    -- An enemy's bar: the kick (an interrupt) and who did it, on the frame the
    -- bar sits in (the screen for a free bar), so they outlast the bar's hold.
    if h.kind ~= "player" then
        h.blade = DUI.Motion.NewBlade(attachTo or home)
        h.kickTag = DUI.Motion.NewKickTag(attachTo or home, media.font)
    end
    -- Where your interrupt comes off cooldown (casts.kickMark), under the texts.
    if CB.KICKABLE[h.kind] and DUI.Interrupt then
        h.kickMark = DUI.Interrupt.NewMark(h.bar)
        -- The bar's color by your interrupt (casts.kickColor). A cast that can't be
        -- interrupted already has a color here, so that adds only the blue.
        h.look = DUI.Interrupt.NewLook(h.bar, { ownGray = true })
        marked[h] = true
    end
    h.overlay = overlay
    -- A preview (the options' sample) only draws the test cast: it listens to nothing, and
    -- CB.Layout keeps it off the real frames.
    h.preview = opts.preview or nil
    if type(unit) == "string" and not opts.preview then
        for _, e in ipairs(EVENTS) do DUI.SafeCall(h.RegisterUnitEvent, h, e, unit) end
    end
    -- Yours counts a batch of crafts (CB.Batch).
    if h.kind == "player" and not opts.preview then
        DUI.SafeCall(h.RegisterUnitEvent, h, "UNIT_SPELLCAST_SUCCEEDED", unit)
        -- When your spell goes out, for the latency zone.
        DUI.SafeCall(h.RegisterUnitEvent, h, "UNIT_SPELLCAST_SENT", unit)
        DUI.SafeCall(h.RegisterEvent, h, "UPDATE_TRADESKILL_CAST_STOPPED")
    end
    -- Something else is showing your cast (QoL's fishing water).
    if h.kind == "player" and not opts.preview then
        DUI.On("CastElsewhere", function(on)
            CB.elsewhere = on == true
            CB.Refresh(h)
        end)
    end
    h:SetScript("OnEvent", function(self, event, ...) CB.OnEvent(self, event, ...) end)
    -- A frame plugins can find and paint (DaylightUI.API, kind "castbar").
    if DUI.APIReport then DUI.APIReport.Made("castbar", h, type(unit) == "string" and unit or nil, opts.preview == true) end
    h:SetScript("OnUpdate", function(self, dt)
        self.elapsed = (self.elapsed or 0) + dt
        if self.elapsed < 0.05 then return end
        self.elapsed = 0
        local d = self.duration
        if d then CB.WriteTime(self, d) end
        if self.instant then CB.InstantTick(self) end
    end)
    return h
end

-- A party bar's member changed (the header re-sorted, someone joined). Its
-- events follow the new unit (nil for none). Allowed in combat.
function CB.SetUnit(h, unit)
    if h.unit == unit then return end
    h.unit, h.batch = unit, nil
    if DUI.APIReport then DUI.APIReport.Unit("castbar", h, type(unit) == "string" and unit or nil, false) end
    h:UnregisterAllEvents()
    if type(unit) == "string" then
        for _, e in ipairs(EVENTS) do DUI.SafeCall(h.RegisterUnitEvent, h, e, unit) end
    end
    CB.Refresh(h)
end

-- The clip that the bar hung under the player frame lives in (shared with the
-- swing bars under it). It runs from the frame's bottom, under its border, all
-- the way down, a little past its sides for the shadows. Anything above its top
-- edge is hidden behind the frame. lift comes from CB.Lift (under Ribbon's line
-- the clip starts below it).
function CB.Clip(h, f, lift)
    local clip = h.clip
    if not clip then
        -- A party bar's clip lives in its frame, so it fades with it.
        clip = CreateFrame("Frame", nil, h.inFrame and h.home or UIParent)
        clip:SetClipsChildren(true)
        h.clip = clip
    end
    clip:SetFrameStrata(f:GetFrameStrata())
    clip:SetFrameLevel(math.max(0, f:GetFrameLevel() - 1))
    -- The frame's border, in the clip's own scale (the frame uses the UI's).
    local top = lift * f:GetEffectiveScale() / clip:GetEffectiveScale()
    clip:ClearAllPoints()
    clip:SetPoint("TOPLEFT", f, "BOTTOMLEFT", -CB.CLIP_MARGIN, top)
    clip:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", CB.CLIP_MARGIN, top)
    clip:SetHeight(1000)
    return clip
end

-- Whether the shape CB.Hang would draw is the one the bar already wears. The
-- shell's layout is the costly part of a hang (every piece re-placed and
-- repainted), and a stop on a bar already put away, or a slide step that ends
-- where it started, asks for the same shape again.
local function sameShape(c, W, ends, cut, total, fillSide, fillCut)
    return c.laid and c.laidW == W and c.laidEnds == ends and c.laidCut == cut and c.laidTotal == total
        and c.laidSide == fillSide and c.laidFill == fillCut
end
local function noteShape(c, W, ends, cut, total, fillSide, fillCut)
    c.laid, c.laidW, c.laidEnds, c.laidCut, c.laidTotal = true, W, ends, cut, total
    c.laidSide, c.laidFill = fillSide, fillCut
end

-- How far below the frame the bar sits: tucked up by its height times what's
-- left of the slide. Its angled end continues the frame's edge wherever it is.
function CB.Hang(h)
    local c = h.column
    if not c then return end
    local f, lift, H, T = c.f, c.lift, c.height, c.T
    local drop = H * (1 - h.slide.p)
    local own = c.own
    -- Its own shape starts under the frame's edge where its top meets it.
    local inL, inR = 0, 0
    if own then inL, inR = CB.EdgeInset(f, c.fH - lift) end
    c.inL = inL
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", f, "BOTTOMLEFT", inL, lift + drop)
    local W = f:GetWidth() - inL - inR
    h:SetWidth(W)
    local total = c.fH + H - lift - drop
    -- A hidden bar that was laid out once keeps its old shape until it shows
    -- (its OnShow hangs it again): nothing of it can be seen, and every stop
    -- event of a bar already put away would re-lay its whole shell. Its fill's
    -- spot and the text room are still worked out, on a table of their own so
    -- the shape the shell was laid out with stays whole.
    local stale = c.laid and not h:IsShown()
    if own then
        -- Its own shape: its own ends at its own angle, a box of its own.
        local cut = own.ends and Pixel.Snap(h, H * own.k) or 0
        local side = ns.UF.HasEnd(own.ends, c.side) and c.side or nil
        local fillCut = cut * (H - 2 * T) / H
        local moved = false
        if stale then
            c.laidW = nil
        elseif not sameShape(c, W, own.ends, cut, H, side, fillCut) then
            Style.Slant(h, own.ends, cut, nil, own.under)
            Style.AngleFill(h.bar, side, fillCut, ns.UF.EdgeUnder(own.under, side))
            noteShape(c, W, own.ends, cut, H, side, fillCut)
            moved = true
        end
        h.trim, h.trimText = nil, nil
        CB.PlaceFill(h)
        -- A drop that changed moves the swing bars hung under it.
        if (moved or c.laidDrop ~= drop) and not stale and h.moved then h.moved() end
        if not stale then c.laidDrop = drop end
        return
    end
    -- One reused shape table, since this runs every frame of a slide. The one
    -- Style.Slant keeps is only touched when the shell is laid out with it.
    local ref
    if stale then
        ref = c.scratch or {}
        c.scratch = ref
    else
        ref = c.ref or {}
        c.ref = ref
    end
    -- It continues each of the frame's angled ends (a flipped one as a chevron).
    local ends, cut = ns.UF.HangEnds(f, total, ref, c.fH)
    if not c.slant then ends, cut = nil, 0 end
    -- The fill's moving edge carries the angle of the end it runs toward.
    local side = ns.UF.HasEnd(ends, c.side) and c.side or nil
    local fillCut = cut * (H - 2 * T) / total
    local moved = false
    if stale then
        c.laidW = nil
    elseif not sameShape(c, W, ends, cut, total, side, fillCut) then
        Style.Slant(h, ends, cut, ref)
        Style.AngleFill(h.bar, side, fillCut)
        noteShape(c, W, ends, cut, total, side, fillCut)
        moved = true
    end
    -- The edge this far down is well inside the bar, so the fill stops there:
    -- a full bar is a finished cast. The texts keep to where it settles.
    local top = c.fH - lift - drop + T
    local trim = h.trim or {}
    h.trim = trim
    trim.left = math.max(0, ns.UF.HangFillInset(ref, ends, cut, "left", top, T))
    trim.right = math.max(0, ns.UF.HangFillInset(ref, ends, cut, "right", top, T))
    local settled = h.trimText or {}
    h.trimText = settled
    settled.left = math.max(0, ns.UF.HangFillInset(ref, ends, cut, "left", top + drop, T))
    settled.right = math.max(0, ns.UF.HangFillInset(ref, ends, cut, "right", top + drop, T))
    CB.PlaceFill(h)
    if (moved or c.laidDrop ~= drop) and not stale and h.moved then h.moved() end
    if not stale then c.laidDrop = drop end
end

-- The fill inside its border, past the spell icon (fillLead) and short of a
-- hung bar's angled ends (h.trim, from CB.Hang).
function CB.PlaceFill(h)
    local T = h.fillT
    if not T then return end
    local trim = h.trim
    local l, r = trim and trim.left or 0, trim and trim.right or 0
    h.bar:ClearAllPoints()
    h.bar:SetPoint("TOPLEFT", h, "TOPLEFT", T + (h.fillLead or 0) + l, -T)
    h.bar:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", -T - r, T)
end

-- What sits under the frame right now (the target's combo pips, a druid's only
-- in cat form). The room cfg.drop keeps only counts while it's shown. h.pips
-- is the fraction in use, gliding while the bar is up.
local function pipRoom(h)
    return (h.room or 0) * (h.pips and h.pips.p or 0)
end
CB.Room = pipRoom

-- Puts the bar (and its clip) where the pips' fraction says, right now.
function CB.PlacePips(h)
    local c = h.column
    if c then
        c.lift = c.base - pipRoom(h)
        CB.Clip(h, c.f, c.lift)
        CB.Hang(h)
    elseif h.belowAt then
        CB.PlaceAt(h, h.near, "below", h.belowAt.x, h.belowAt.y - pipRoom(h))
    end
end

-- The pips appeared or went away (a form change, in combat too).
function CB.PipsUp(h, up)
    local want = up and 1 or 0
    if h:IsVisible() then
        h.pips:To(want)
    elseif h.pips.p ~= want then
        h.pips:Jump(want)
    end
end

-- How far down from the frame's top the bar's bottom is right now (it may be
-- partway out), for the swing bars hanging under it.
function CB.Depth(h)
    local c = h.column
    if not c then return nil end
    return c.fH - c.lift + c.height * h.slide.p
end

-- Where a bar hung under its frame sits when it is all the way out, as a box
-- of its own under the frame's angled edge: the frame, how far in from its
-- left, how far up past its bottom, and the box's width and height. For what
-- stands in its spot (the swing timers inside the cast bar).
function CB.BoxOut(h)
    local c = h.column
    if not c then return nil end
    local f = c.f
    local inL, inR = 0, 0
    if c.own or c.slant then inL, inR = CB.EdgeInset(f, c.fH - c.lift) end
    return f, inL, c.lift, f:GetWidth() - inL - inR, c.height
end

-- A cast bar's own angle (cut per height) when its switch is on, else nil:
-- under or matching its frame it then wears the frame's ends and angle.
function CB.OwnSlope(cfg)
    local v = tonumber(cfg and cfg.lean)
    if cfg and cfg.ownAngle == true and v and v > 0 then return v end
    return nil
end

-- Under its frame with its own angle on, a cast bar is its own shape: its end
-- menus and its angle. { k, ends, under } for Style.Slant, or nil to follow
-- the frame. The swing bars hung under it take the same.
function CB.OwnShape(cfg)
    local k = CB.OwnSlope(cfg)
    if not k then return nil end
    local right, left = cfg.slant == true, cfg.slantLeft == true
    return { k = k, ends = right and left and "both" or right and "right" or left and "left" or nil,
             under = ns.UF.UnderOf(right, left, cfg.slantUnder, cfg.slantUnderLeft) }
end

-- How far in frame f's angled ends are at depth (down from its top), left and
-- right. A cast bar of its own shape under the frame starts there, so it sits
-- under the frame's edge instead of sticking out past it. A flipped end leans
-- the other way: its widest point is the frame's bottom corner.
function CB.EdgeInset(f, depth)
    local fH = f:GetHeight()
    if not (type(fH) == "number" and fH > 0) then return 0, 0 end
    local k = (f.endCut or f.cut or 0) / fH
    local function at(side)
        if not ns.UF.HasEnd(f.ends, side) then return 0 end
        local d = ns.UF.FlipAt(f, side) and (fH - depth) or depth
        return math.max(0, k * d)
    end
    return at("left"), at("right")
end

-- Between the player frame and the target's ("middle"): from the player frame's
-- right end to the target frame's left end, tops level with them. Both ends are
-- angled at the frames' own angle but lean under (wider at the bottom), so each
-- end runs parallel to the frame beside it, CB.AT_GAP apart. Without a target
-- frame it uses its own Width from the player frame. Anchored to the frames so
-- it follows them as they move. Returns the cut.
-- h.fanRate: the angle (cut per height) the swing timers fan out at.
function CB.Middle(h, cfg, T, tall)
    local pf = ns.frames.player
    local tf = ns.frames.target
    local db = ns.module and ns.module.db
    local height = tall
    -- Both ends lean at the player frame's angle (its own, or the shared one).
    local slope = type(pf) == "table" and pf.slope or ns.UF.SLANT
    local cut = cfg.slant ~= false and Pixel.Snap(h, tall * slope) or 0
    -- Measured where the edges are parallel: the frame's end is its top corner
    -- and this bar's is its bottom one, so the box comes in by this bar's cut.
    local dx = CB.AT_GAP - cut
    local y = tonumber(cfg.y) or 0
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", pf, "TOPRIGHT", dx, y)
    if type(tf) == "table" and not (type(db) == "table" and db.target.enabled == false) then
        h:SetPoint("TOPRIGHT", tf, "TOPLEFT", -dx, y)
    else
        h:SetWidth(2 * Pixel.Snap(h, cfg.width / 2))
    end
    h:SetHeight(height)
    Style.Slant(h, cut > 0 and "both" or nil, cut, nil, "both")
    Style.AngleFill(h.bar, cut > 0 and "right" or nil, cut * (height - 2 * T) / height, true)
    h.fanRate = height > 0 and cut / height or 0
    return cut
end

-- Draws a cast bar or the swing timer at the size of what it's attached to
-- (h.scaleKey, that piece's mover), or at its own. The movers come through here
-- too: they used to put the bar's own size back, and a bar under a resized
-- frame stopped short of the frame's end.
function CB.PutScale(h)
    local s = DUI.Movers.Scale(h.scaleKey or h.moverKey)
    if h:GetScale() ~= s then h:SetScale(s) end
end

-- Protected, so only call through DUI.AfterCombat.
function CB.Layout(h, cfg, parentCfg)
    local g = DUI.DB.General()
    h.enabled = cfg.enabled
    -- A preview (the options' sample) never reaches for the real frames: its player bar would hang
    -- under the real player frame, and "middle" would stretch between the real ones.
    local frames = not h.preview and ns.frames or nil
    -- under: the frame it can hang below, sliding out, at h.hangAt (the
    -- player's "below", which the swing timers hang from, or the target's
    -- "slide"). near: the frame it sits above or below ("above", "below").
    -- Otherwise it's on its own mover.
    -- The player's bar hangs under its frame, or under its power bar when that
    -- stands on its own (playerCastbar.from "power"), with the swing timers
    -- hanging from it too.
    if h.kind == "player" and frames and frames.player then
        local pf = frames.player
        local pb = pf.freePower
        local db = ns.module and ns.module.db
        local onPower = cfg.from == "power" and type(pb) == "table" and pb:IsShown()
            and type(db) == "table" and db.player.powerAt == "free"
        h.under = onPower and pb or pf
    end
    local at = CB.At(h.kind, cfg)
    local hang = type(h.under) == "table" and at == (h.hangAt or "below")
    h.cfgAttach = hang
    -- A frame fading as one picture draws over a cast bar that overlaps it,
    -- even one on a higher layer, so while this bar hangs under a frame that
    -- frame fades piece by piece. Your own bar standing on its own may sit
    -- anywhere by the player frame and its pieces, so they all do.
    local holds
    if cfg.enabled ~= false and not h.preview then
        if hang then holds = { h.under }
        elseif h.kind == "player" and frames and frames.player then holds = frames.player.pieces end
    end
    local key = "castbar:" .. tostring(h.kind)
    local now = {}
    for _, f in ipairs(holds or {}) do now[f] = true end
    for f in pairs(h.notWholeOf or {}) do
        if not now[f] then DUI.Fade.NotWhole(f, key, false) end
    end
    for f in pairs(now) do DUI.Fade.NotWhole(f, key, true) end
    h.notWholeOf = next(now) and now or nil
    -- Hung under the player frame it takes that frame's size, otherwise its own.
    if h.inFrame then
        h:SetScale(1)
    elseif not h.attached then
        h.scaleKey = (hang and h.under.moverKey)
            or (at == "middle" and frames and frames.player and frames.player.moverKey) or h.moverKey
        CB.PutScale(h)
    end
    -- Its own border, corners and shadow (playerCastbar.shell), else General's.
    local own = not h.into and ns.UF.OwnShell(cfg) or nil
    h.ownBorder = own and tonumber(own.borderPx) or nil
    local px = h.into and 0 or ns.UF.WriteShell(Style.GetShell(h), own, cfg.shell)
    local T = h.into and 0 or Pixel.Px(h, px)
    -- A party bar's height is the bar itself, with the border around it: a
    -- short bar that counted its border had almost no room left for the fill
    -- and its text.
    local tall = 2 * Pixel.Snap(h, (tonumber(cfg.height) or 0) / 2) + (cfg.borderOutside and 2 * T or 0)
    local cut = 0
    h.lead = 0
    -- The room under the frame: the target's combo pips, or the player's
    -- druid form bars (h.roomOf).
    h.room, h.belowAt = cfg.drop or (h.roomOf and h.roomOf()), nil
    -- Between the frames: a trapezoid with both ends leaning under (CB.Middle).
    local middle = at == "middle" and not h.into and not hang and type(frames) == "table" and type(frames.player) == "table"
    h.middle = middle or nil
    local free = not h.into and not hang and not middle
    -- On its own mover: the only spot the personal display may carry (Personal.Dock).
    h.onOwn = free and at == "free" or nil
    -- Hung under a frame or standing between the frames it draws with that
    -- frame, so it can tuck under it. A party bar lives in its frame and a bar
    -- inside a frame is part of it. Otherwise it takes its own strata.
    if not h.into and not h.inFrame then
        local pf = frames and frames.player
        local s
        if hang then s = h.under:GetFrameStrata()
        elseif middle then s = pf:GetFrameStrata()
        elseif cfg.strata == "FRAME" and ns.frames and ns.frames[h.unit] then s = ns.frames[h.unit]:GetFrameStrata()
        elseif type(cfg.strata) == "string" then s = ns.StrataOf(cfg) end
        if s then h:SetFrameStrata(s) end
    end
    -- When hung it runs the same way as its frame's bars, from the ring to the angle.
    local side = hang and h.under.spec.slant == "left" and "left" or "right"
    h.bar:SetReverseFill(side == "left" or (free and cfg.reverseFill == true))
    if h.into then
        h:ClearAllPoints()
        h:SetAllPoints(h.into)
    elseif hang then
        -- Hang under the frame (past whatever sits there, cfg.drop) with the
        -- borders overlapping, as wide as the frame. Its angle continues the
        -- frame's edge using one mask measured from the frame's top corner
        -- down through this bar, so the two can't drift apart and a full bar
        -- completes the line.
        local f = h.under
        local base = CB.Lift(f, Pixel.Px(f, g.borderPx))
        local lift = base - pipRoom(h)
        local fH = f:GetHeight()
        local height = tall
        -- The frame's full width, its left end tucked under the portrait ring
        -- like the frame's own bars. Its text starts at the bar's own edge (the
        -- ring is allowed to overlap it), and there's no spell icon since that
        -- corner is under the ring.
        h.lead = 0
        -- Inside a clip that starts at the frame's bottom, so it can slide out
        -- from under the frame (and the swing bars from under it).
        local clip = CB.Clip(h, f, lift)
        if h:GetParent() ~= clip then h:SetParent(clip) end
        h.fanRate = nil
        h:SetSize(f:GetWidth(), height)
        -- Drawn just above the frame (and below its portrait), so its straight
        -- border covers the rounded tip of the frame's angle where they meet.
        h:SetFrameLevel(f:GetFrameLevel() + 4)
        -- It wears the frame's ends at the frame's angle, or its own shape.
        local own = CB.OwnShape(cfg)
        h.column = { f = f, base = base, lift = lift, fH = fH, height = height, T = T, side = side, slant = cfg.slant ~= false, own = own }
        local total = fH + height - lift
        if own then
            -- How far in each end is at its bottom, for its texts.
            local c = own.ends and Pixel.Snap(h, height * own.k) or 0
            cut = ns.UF.HasEnd(own.ends, side) and c or 0
            h.hangPad = ns.UF.HasEnd(own.ends, side == "right" and "left" or "right") and c or 0
        else
            -- How far in the end it runs toward is at its bottom, for its text: under
            -- a flipped end (a chevron) the line starts at the frame's bottom.
            local over = ns.UF.FlipAt(f, side) and (total - fH) or total
            cut = (cfg.slant == false or not ns.UF.HasEnd(f.ends, side)) and 0 or (f.endCut or f.cut or 0) * over / fH
            -- Its other end can be angled on its own too.
            h.hangPad = cfg.slant ~= false and (f.endCut or 0) * total / fH or 0
        end
        CB.Hang(h)
    elseif middle then
        h.column = nil
        if h.slide then h.slide:Jump(1) end
        if h.clip and h:GetParent() == h.clip then h:SetParent(h.home) end
        cut = CB.Middle(h, cfg, T, tall)
        side = cut > 0 and "both" or nil
    else
        h.column, h.fanRate = nil, nil
        if h.slide then h.slide:Jump(1) end
        if h.clip and h:GetParent() == h.clip then h:SetParent(h.home) end
        -- Free-standing: its own size and optionally the player's angle. Above
        -- or below its frame it takes the frame's width (in its own scale) when
        -- fitFrame is on (target, focus; off means their own width).
        local height = tall
        local width = cfg.width
        local f = h.near
        -- Each end has its own switch; the left one leans like the target
        -- frame's end, so a bar under it can match.
        local right, left = cfg.slant == true, cfg.slantLeft == true
        -- A flipped end leans under: its bottom corner sticks out. Each end flips on its own.
        local flipRight, flipLeft = cfg.slantUnder, cfg.slantUnderLeft
        local slope = ns.UF.AngleOf(cfg.ownAngle, cfg.lean)
        local shift = 0
        if f and (at == "above" or at == "below") and cfg.fitFrame == true then
            local ratio = f:GetEffectiveScale() / h:GetEffectiveScale()
            width = f:GetWidth() * ratio
            -- A shape of its own spans the frame's edge on the side it sits
            -- by (its bottom corners below it, its top ones above), so it
            -- never sticks out past the frame's angled ends.
            local l, r
            if CB.OwnSlope(cfg) then
                l, r = CB.EdgeInset(f, at == "below" and f:GetHeight() or 0)
            else
                -- Wearing the frame's ends, it carries on the frame's slant
                -- across the gap, so each end starts where that line is at the
                -- bar's corner on the frame's box: its top for a plain end,
                -- its bottom for a flipped one. Started at the frame's own
                -- corner instead, the bar stuck out past the frame's edge.
                local y = (tonumber(cfg.y) or 0) - pipRoom(h)
                local top, bottom
                if at == "below" then
                    top = f:GetHeight() + (CB.AT_GAP + (f.foot or 0) - y) / ratio
                    bottom = top + tall / ratio
                else
                    bottom = -(CB.AT_GAP + y) / ratio
                    top = bottom - tall / ratio
                end
                local lT, rT = CB.EdgeInset(f, top)
                local lB, rB = CB.EdgeInset(f, bottom)
                l = ns.UF.FlipAt(f, "left") and lB or lT
                r = ns.UF.FlipAt(f, "right") and rB or rT
            end
            width = width - (l + r) * ratio
            shift = (l - r) / 2 * ratio
            -- As wide as its frame it wears the frame's ends too, at the
            -- frame's slope, so the two read as one shape, unless it has its
            -- own angle: then its own ends and angle.
            local fH = f:GetHeight()
            if not CB.OwnSlope(cfg) then
                right, left = ns.UF.HasEnd(f.ends, "right"), ns.UF.HasEnd(f.ends, "left")
                flipRight, flipLeft = ns.UF.FlipAt(f, "right") == "right", ns.UF.FlipAt(f, "left") == "left"
                if type(fH) == "number" and fH > 0 then slope = (f.endCut or f.cut or 0) / fH end
            end
        end
        h:SetSize(2 * Pixel.Snap(h, width / 2), height)
        cut = (right or left) and Pixel.Snap(h, tall * slope) or 0
        side = right and left and "both" or right and "right" or left and "left" or nil
        local under = ns.UF.UnderOf(right, left, flipRight, flipLeft)
        Style.Slant(h, side, cut, nil, under)
        -- The fill's moving edge takes the angle of the end it runs toward.
        local edge
        if cfg.reverseFill == true then edge = left and "left" or nil else edge = right and "right" or nil end
        Style.AngleFill(h.bar, edge, cut * (height - 2 * T) / height, ns.UF.EdgeUnder(under, edge))
        if h.near and at == "above" then
            CB.PlaceAt(h, h.near, at, (tonumber(cfg.x) or 0) + shift, cfg.y)
        elseif h.near and at == "below" then
            h.belowAt = { x = (tonumber(cfg.x) or 0) + shift, y = tonumber(cfg.y) or 0 }
            CB.PlacePips(h)
        end
    end
    if h.under and not h.inFrame then DUI.Movers.Suspend(h.moverKey, at ~= "free") end
    -- The fill runs the whole bar (under a portrait ring, if any), or starts
    -- past the spell icon. The icon and text start past the ring.
    h.fillT, h.fillLead = T, 0
    if not hang then h.trim, h.trimText = nil, nil end
    CB.PlaceFill(h)
    local contentLead = h.lead
    if h.icon and cfg.showIcon and not hang and not middle then
        local s = tall - 2 * T
        -- An angled left end would cut the icon, so it starts past the angle.
        local lead = h.lead + ((side == "left" or side == "both") and cut or 0)
        h.icon:ClearAllPoints()
        h.icon:SetPoint("TOPLEFT", h, "TOPLEFT", T + lead, -T)
        h.icon:SetSize(s, s)
        h.icon:Show()
        contentLead = lead + s
        -- The fill starts past the icon: run under it, a cast's first stretch
        -- filled out of sight and the bar looked like nothing had started.
        h.fillLead = contentLead
        CB.PlaceFill(h)
    elseif h.icon then
        h.icon:Hide()
    end
    -- Each text has its own size, color, spot and nudge (cfg.spell, cfg.time).
    -- Inside a power bar a text left at its default size shrinks to fit the
    -- bar; a size the player picked is kept, and the inside size wins over
    -- both. They're lifted a pixel because the font sits a little low in such
    -- a thin bar. The inside nudge moves both.
    local spell, time = type(cfg.spell) == "table" and cfg.spell or {}, type(cfg.time) == "table" and cfg.time or {}
    h.spellCfg, h.timeCfg = spell, time
    local aim = CB.LayoutAim(h, cfg.target)
    local lift, dx = 0, 0
    local defaults = ns.DEFAULTS[(h.kind or "") .. "Castbar"]
    local function sizeOf(t, kind)
        local size = tonumber(textOpt(t, "size", kind)) or CB.TEXT_SIZE
        if h.into then
            if (cfg.insideTextSize or 0) > 0 then return cfg.insideTextSize end
            local base = defaults and defaults[kind] and defaults[kind].size or CB.TEXT_SIZE
            if size ~= base then return size end
            return math.min(size, CB.FitText(parentCfg.powerHeight))
        end
        return size
    end
    if h.into then
        lift = Pixel.Px(h, 1)
        dx, lift = cfg.insideTextX or 0, lift + (cfg.insideTextY or 0)
    end
    Style.SetTextSize(h.text, sizeOf(spell, "spell"))
    Style.SetTextSize(h.time, sizeOf(time, "time"))
    Style.SetTextSize(h.timeFrac, sizeOf(time, "time"))
    local sc, tc = textOpt(spell, "color", "spell"), textOpt(time, "color", "time")
    DUI.Palette.Paint(h.text, "SetTextColor", sc, 1)
    DUI.Palette.Paint(h.time, "SetTextColor", tc, 1)
    DUI.Palette.Paint(h.timeFrac, "SetTextColor", tc, 1)
    -- The text stays clear of angled ends: the frame's when inside it, the
    -- bar's own otherwise.
    local endCut, slant = cut, cut > 0 and side or nil
    if hang and cfg.slant ~= false and h.under.ends then
        slant, endCut = h.under.ends, math.max(endCut, h.hangPad or 0)
    end
    if h.into then
        endCut = h.attached.cut or 0
        slant = h.attached.spec and h.attached.spec.slant
    end
    local iconUp = h.icon and h.icon:IsShown()
    local clearLeft = (slant == "left" or slant == "both") and not iconUp
    -- With the icon up the bar already starts past it, so the text doesn't
    -- step over it a second time.
    local iconLead = iconUp and contentLead or 0
    -- Hung under a frame the fill already stops short of each angled end
    -- (CB.Hang), so the text only needs the rest of the angle.
    local tt = h.trimText
    local leftPad = CB.PAD + (iconUp and 0 or contentLead) + (clearLeft and math.max(0, endCut - (tt and tt.left or 0)) or 0)
    local rightPad = CB.PAD + ((slant == "right" or slant == "both") and math.max(0, endCut - (tt and tt.right or 0)) or 0)
    if h.into then
        -- The frame's portrait ring sits over the outer end; the power bar
        -- already starts at it (powerRing), so only what's left.
        local ring = math.max(0, (h.attached.ringInset or 0) - (h.attached.powerRing or 0))
        if slant == "left" then rightPad = rightPad + ring elseif slant == "right" then leftPad = leftPad + ring end
    elseif hang and side == "left" then
        -- The target's ring hangs over the bar's right end, so the time stays clear.
        rightPad = rightPad + (h.under.ringInset or 0)
    end
    -- The time is short, so it sits at one point. The spell name spans the
    -- bar, or stops at the time when they sit at opposite ends, and is cut
    -- short there rather than running under it.
    local sPos, tPos = textOpt(spell, "pos", "spell"), textOpt(time, "pos", "time")
    local sx, sy = (tonumber(spell.x) or 0) + dx, (tonumber(spell.y) or 0) + lift
    local tx, ty = (tonumber(time.x) or 0) + dx, (tonumber(time.y) or 0) + lift
    -- Centered text sits at the middle of the whole bar, icon included, with
    -- the same room on both sides: centered past the icon it read as off.
    local room = math.max(iconLead + leftPad, rightPad)
    if tPos == "left" then
        h.timeAt = { point = "LEFT", justify = "LEFT", x = leftPad + tx, y = ty }
    elseif tPos == "center" then
        h.timeAt = { point = "CENTER", justify = "CENTER", x = -iconLead / 2 + tx, y = ty }
    else
        h.timeAt = { point = "RIGHT", justify = "RIGHT", x = -rightPad + tx, y = ty }
    end
    local split = h.timeSplit == true
    h.timeSplit = nil
    placeTime(h, split)
    h.text:ClearAllPoints()
    h.text:SetJustifyH(sPos == "right" and "RIGHT" or sPos == "center" and "CENTER" or "LEFT")
    local timeUp = textOpt(time, "show", "time") ~= false
    if aim then
        -- Who the cast is aimed at sits at its end of the bar, inside the time,
        -- and the spell name stops at it.
        local aPos = textOpt(aim, "pos", "target")
        local ax, ay = (tonumber(aim.x) or 0) + dx, (tonumber(aim.y) or 0) + lift
        Style.SetTextSize(h.aim, sizeOf(aim, "target"))
        Style.SetTextSize(h.aimYou, sizeOf(aim, "target"))
        for _, fs in ipairs({ h.aim, h.aimYou }) do
            fs:ClearAllPoints()
            fs:SetJustifyH(string.upper(aPos))
            if aPos == "center" then fs:SetPoint("CENTER", h.bar, "CENTER", -iconLead / 2 + ax, ay)
            elseif aPos == "left" then
                if timeUp and tPos == "left" then fs:SetPoint("LEFT", h.time, "RIGHT", CB.AIM_GAP + ax - dx, ay - ty)
                else fs:SetPoint("LEFT", h.bar, "LEFT", leftPad + ax, ay) end
            elseif timeUp and tPos == "right" then fs:SetPoint("RIGHT", h.time, "LEFT", -CB.AIM_GAP + ax - dx, ay - ty)
            else fs:SetPoint("RIGHT", h.bar, "RIGHT", -rightPad + ax, ay) end
        end
        aim = aPos ~= "center" and { pos = aPos, y = ay } or nil
    end
    if aim and sPos ~= "center" then
        local left, right = aim.pos == "left" and h.aim, aim.pos == "right" and h.aim
        local ly, ry = aim.y, aim.y
        if timeUp and not left and tPos == "left" and sPos == "right" then left, ly = h.time, ty end
        if timeUp and not right and tPos == "right" and sPos == "left" then right, ry = h.time, ty end
        if left then h.text:SetPoint("LEFT", left, "RIGHT", CB.AIM_GAP, sy - ly)
        else h.text:SetPoint("LEFT", h.bar, "LEFT", leftPad + sx, sy) end
        if right then h.text:SetPoint("RIGHT", right, "LEFT", -CB.AIM_GAP, sy - ry)
        else h.text:SetPoint("RIGHT", h.bar, "RIGHT", -rightPad + sx, sy) end
    elseif timeUp and sPos == "left" and tPos == "right" then
        h.text:SetPoint("LEFT", h.bar, "LEFT", leftPad + sx, sy)
        h.text:SetPoint("RIGHT", h.time, "LEFT", -4, sy - ty)
    elseif timeUp and sPos == "right" and tPos == "left" then
        h.text:SetPoint("LEFT", h.time, "RIGHT", 4, sy - ty)
        h.text:SetPoint("RIGHT", h.bar, "RIGHT", -rightPad + sx, sy)
    elseif sPos == "center" then
        h.text:SetPoint("LEFT", h.bar, "LEFT", room - iconLead + sx, sy)
        h.text:SetPoint("RIGHT", h.bar, "RIGHT", -room + sx, sy)
    else
        h.text:SetPoint("LEFT", h.bar, "LEFT", leftPad + sx, sy)
        h.text:SetPoint("RIGHT", h.bar, "RIGHT", -rightPad + sx, sy)
    end
    h.text:SetWordWrap(false)
    if not h.into then Style.LayoutShell(Style.GetShell(h)) end
    CB.Refresh(h)
end

CB.AIM_GAP = 6
CB.SAMPLE_AIM = { name = "Navani", class = "MAGE" }

-- Who the cast is aimed at (<unit>Castbar.target): the name, and "You" over the
-- same spot. Made the first time it's on. Returns its settings while it's on.
function CB.LayoutAim(h, cfg)
    local on = CB.KICKABLE[h.kind] and type(cfg) == "table" and textOpt(cfg, "show", "target") == true
    h.aimCfg = on and cfg or nil
    if on and not h.aim then
        local media = ns.UF.MEDIA.cast[h.kind] or ns.UF.MEDIA.cast.target
        h.aim = Style.Text(h.overlay, 11, "RIGHT", media.font)
        h.aimYou = Style.Text(h.overlay, 11, "RIGHT", media.font)
        h.aim:SetWordWrap(false)
    end
    if not h.aim then return nil end
    if not on then
        CB.WriteAim(h, false)
        return nil
    end
    h.aimYou:SetText(YOU or DUI.L["You"])
    DUI.Palette.Paint(h.aimYou, "SetTextColor", cfg.youColor or ns.DEFAULTS.targetCastbar.target.youColor, 1)
    return cfg
end

-- sample: a test cast's { name, class }, false for nobody.
function CB.WriteAim(h, sample)
    if not h.aim then return end
    local c = h.aimCfg
    if not c or sample == false then
        h.aim:SetText("")
        h.aimYou:SetAlpha(0)
        return
    end
    local color = c.color == "custom" and c.custom or nil
    if sample then
        DUI.CastTarget.Sample(h.aim, sample.name, sample.class, color)
        h.aim:SetAlpha(1)
        h.aimYou:SetAlpha(0)
        return
    end
    DUI.CastTarget.Write(h.aim, h.unit, color)
    if c.you == false then
        h.aim:SetAlpha(1)
        h.aimYou:SetAlpha(0)
    else
        DUI.CastTarget.Swap(h.aimYou, h.aim, h.unit)
    end
end

-- A texture over the fill, cut like it: to the bar's own shell, or inside the
-- frame to the frame's angle (like the bar it covers). Style.Clip only notes
-- the clip for the next layout, and the bar was laid out long before, so it
-- lays out again now or the texture runs square past the bar's angled end.
function clipIn(h, tex)
    if h.into then Style.ClipLike(tex, h.into:GetStatusBarTexture())
    else
        Style.Clip(h, tex, "inner")
        Style.LayoutSlant(h)
    end
end

-- A secret "can't interrupt" flag (boss fights, keystones, battlegrounds). The
-- locked color is laid over the fill in the fill's texture and the client shows
-- it from the flag, so the fill's look stays underneath. The empty part follows
-- the flag too (its own color dimmed, or the locked one), so a locked cast
-- isn't gray over the dimmed cast color.
local function paintLockedBack(h, pal, ni)
    local back = backOf(h)
    if not back then return end
    if not isSecret(ni) then return end
    local r, g, b, a = back:GetVertexColor()
    if isSecret(r) or type(r) ~= "number" then return end
    local k = Style.BAR_BACK_DIM
    local lr, lg, lb = pal.locked.r, pal.locked.g, pal.locked.b
    if CB.cfg.fill == "pair" and DUI.Gradients then lr, lg, lb = DUI.Gradients.Mid("CAST_LOCKED") end
    -- Two color objects per bar, refilled each paint: this runs on every cast
    -- while the flag is secret.
    local off, on = h.backOffColor, h.backOnColor
    if not off then
        off, on = CreateColor(r, g, b, a or 1), CreateColor(lr * k, lg * k, lb * k, Style.BAR_BACK_ALPHA)
        h.backOffColor, h.backOnColor = off, on
    else
        off.r, off.g, off.b, off.a = r, g, b, a or 1
        on.r, on.g, on.b, on.a = lr * k, lg * k, lb * k, Style.BAR_BACK_ALPHA
    end
    h.backOff = off
    back:SetVertexColorFromBoolean(ni, on, off)
end

local function paintLocked(h, pal)
    local ni = h.notInterruptible
    paintLockedBack(h, pal, ni)
    local secretFlag = isSecret(ni)
    -- A plugin's fill takes no locked color itself. A plain "can't be
    -- interrupted" is laid over it like a secret one, as a combat warning.
    local plainOverFill = not secretFlag and ni == true and owned("fill")
    if not secretFlag and not plainOverFill then
        if h.lockTex then h.lockTex:Hide() end
        return
    end
    local o = h.lockTex
    if not o then
        h.lockGate = Style.FadeGate(h.bar)
        o = h.lockGate:CreateTexture(nil, "ARTWORK", nil, 2)
        Style.FollowFill(h.bar, o)
        Style.SameMasks(o, h.bar:GetStatusBarTexture())
        h.lockTex = o
    end
    -- The Daylight fill is a colored picture, so tinted it would still read as the
    -- same gradient, only darker. A bar texture picked by the player lies over it all.
    local grain, sweep = Style.BarGrainOf(h.bar)
    if sweep then o:SetTexture(grain and "Interface\\Buttons\\WHITE8X8" or Style.BAR.fill)
    else o:SetTexture(h.bar:GetStatusBarTexture():GetTexture()) end
    o:SetVertexColor(pal.locked.r, pal.locked.g, pal.locked.b, 1)
    -- With a two-color fill, the "Can't interrupt" pair.
    if CB.cfg.fill == "pair" and DUI.Gradients then
        local G = DUI.Gradients
        o:SetVertexColor(1, 1, 1, 1)
        o:SetGradient(G.Orientation(), G.Colors("CAST_LOCKED"))
    end
    if plainOverFill then h.lockGate:SetAlpha(1) else h.lockGate:SetAlphaFromBoolean(ni, 1, 0) end
    o:Show()
end

local paintColor


-- The fill, then the interrupt colors over it, then the "can't interrupt" gray
-- over both. glide: your cooldown changed mid-cast.
local function paintAll(h, glide)
    paintColor(h)
    local k = h.look
    if k then
        k.flat = CB.cfg.fill == "plain" or not CB.cfg.fill
        if not h.test then k.sample = nil end
        k.back = not owned("back") and backOf(h) or nil
        local on = CB.cfg.kickColor == true and (h.test or CB.Hostile(h.unit))
        DUI.Interrupt.PaintLook(k, on, h.notInterruptible, glide)
    end
    paintLocked(h, colorsOf(h))
end

function CB.ApplyColor(h, glide)
    paintAll(h, glide)
    CB.Painted(h)
end

-- Every bar paint ends here, so plugins that paint cast bars can apply their
-- look (DaylightUI.API's Paint). Reads an empty table when there are none.
function CB.Painted(h)
    local R = DUI.APIReport
    if not (R and R.Painting("castbar")) then return end
    R.Painted("castbar", h, { unit = h.unit, spellID = h.spellID, channel = h.channel == true,
        notInterruptible = h.notInterruptible, interrupted = h.holding == true })
end

-- The color picked for the spell on your own bar (casts.spellColors, a list of
-- { name, color, icon }), or nil. It goes by name so every rank matches, and
-- the latest pick wins. Only your own bar asks: another unit's spell id can
-- be secret, yours never is.
function CB.SpellColor(h)
    if h.kind ~= "player" then return nil end
    local list = CB.cfg.spellColors
    if type(list) ~= "table" or #list == 0 then return nil end
    local name = h.sampleSpell
    if not h.test then
        local id = h.spellID
        if isSecret(id) or type(id) ~= "number" then return nil end
        name = C_Spell.GetSpellName(id)
    end
    if isSecret(name) or type(name) ~= "string" then return nil end
    name = name:lower()
    for i = #list, 1, -1 do
        local e = list[i]
        if type(e) == "table" and type(e.name) == "string" and type(e.color) == "table"
            and e.name:lower() == name then
            return e.color
        end
    end
    return nil
end

-- Editing the list (the Cast Bars page). A new spell starts in the next of
-- these colors, so adding one shows a change at once; a click on its swatch
-- picks another.
CB.SPELL_COLOR_START = {
    { 0.36, 0.78, 0.38 }, { 0.62, 0.38, 0.86 }, { 0.32, 0.62, 0.92 },
    { 0.94, 0.58, 0.24 }, { 0.86, 0.30, 0.30 }, { 0.30, 0.78, 0.74 },
}

local function spellColorList()
    local list = {}
    for i, e in ipairs(type(CB.cfg.spellColors) == "table" and CB.cfg.spellColors or {}) do
        if type(e) == "table" then
            list[i] = { name = e.name, icon = e.icon,
                        color = type(e.color) == "table" and { e.color[1], e.color[2], e.color[3] } or nil }
        end
    end
    return list
end

local function saveSpellColors(list)
    DUI:Set("UnitFrames", "casts.spellColors", list)
end

-- The spell's game name and icon, from a name or an id typed in.
local function spellOf(text)
    local id = tonumber(text)
    if id then
        local name = C_Spell.GetSpellName(id)
        if type(name) ~= "string" or name == "" then return nil end
        return name, C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)
    end
    local info = C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(text)
    if type(info) == "table" and type(info.name) == "string" then return info.name, info.iconID end
    -- Your spellbook, any case.
    local low = text:lower()
    for _, e in ipairs(CB.BookSpells()) do
        if e.name:lower() == low then return e.name, e.icon end
    end
    return nil
end

-- Your spellbook's spells, highest rank, by name: { name, icon }.
function CB.BookSpells()
    local SD = DUI.Book and DUI.Book.SpellData
    local data = SD and SD.Read(false)
    local out, seen = {}, {}
    for _, section in ipairs(data and data.sections or {}) do
        for _, e in ipairs(section.spells or {}) do
            if type(e.name) == "string" and not e.passive and not e.future and not seen[e.name] then
                seen[e.name] = true
                out[#out + 1] = { name = e.name, icon = e.icon }
            end
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- Adds a spell by name or id. Returns its name, or nil and why not.
function CB.AddSpellColor(text)
    text = strtrim(text or "")
    if text == "" then return nil end
    local name, icon = spellOf(text)
    if not name then
        return nil, tonumber(text) and DUI.L["No spell has that ID."]
            or DUI.L["No spell by that name in your spellbook. Type its spell ID instead."]
    end
    local list = spellColorList()
    for i, e in ipairs(list) do
        if type(e.name) == "string" and e.name:lower() == name:lower() then
            -- Already there: it moves to the end, so the preview shows it.
            table.remove(list, i)
            list[#list + 1] = e
            saveSpellColors(list)
            return name
        end
    end
    local start = CB.SPELL_COLOR_START[(#list % #CB.SPELL_COLOR_START) + 1]
    list[#list + 1] = { name = name, icon = icon, color = { start[1], start[2], start[3] } }
    saveSpellColors(list)
    return name
end

function CB.RemoveSpellColor(i)
    local list = spellColorList()
    if not list[i] then return end
    table.remove(list, i)
    saveSpellColors(list)
end

function CB.SetSpellColor(i, rgb)
    local list = spellColorList()
    if not (list[i] and type(rgb) == "table") then return end
    list[i].color = { rgb[1], rgb[2], rgb[3] }
    saveSpellColors(list)
end

-- Names from your spellbook that start with what was typed (W.Complete).
function CB.SuggestSpells(text)
    text = strtrim(text or "")
    if #text < 2 or text:match("^%d+$") then return nil end
    local low, out = text:lower(), {}
    for _, e in ipairs(CB.BookSpells()) do
        if e.name:lower():find(low, 1, true) == 1 then
            out[#out + 1] = { insert = e.name, from = 1, to = #text, label = e.name }
            if #out >= 8 then break end
        end
    end
    return #out > 0 and out or nil
end

function paintColor(h)
    -- Reset the empty part to the plain color the last secret flag picked from.
    local off, back = h.backOff, backOf(h)
    if off and back then back:SetVertexColor(off.r, off.g, off.b, off.a) end
    h.backOff = nil
    if h.look then DUI.Interrupt.ResetBack(h.look) end
    local tex = h.bar:GetStatusBarTexture()
    -- A plugin's fill: white under its texture, no gradient, no class layers.
    if owned("fill") then
        Style.SetBarGradient(h.bar, false)
        Style.ClearBarStops(h.bar)
        tex:SetVertexColor(1, 1, 1, 1)
        CB.PaintHiddenClass(h)
        return
    end
    local pal = colorsOf(h)
    local base = h.channel and pal.channel or pal.normal
    -- A cast you can't interrupt is a warning, so its color beats class color
    -- and gradients (a secret flag goes through paintLocked).
    local ni = h.notInterruptible
    if not isSecret(ni) and ni == true then
        Style.SetBarGradient(h.bar, false)
        if CB.cfg.fill == "pair" and DUI.Gradients then
            DUI.Gradients.Paint(h.bar, "CAST_LOCKED")
            CB.PaintHiddenClass(h)
            return
        end
        tex:SetVertexColor(pal.locked.r, pal.locked.g, pal.locked.b, 1)
        Style.NoteFillRGB(tex, pal.locked.r, pal.locked.g, pal.locked.b)
        local back = backOf(h)
        if back then
            local k = Style.BAR_BACK_DIM
            back:SetVertexColor(pal.locked.r * k, pal.locked.g * k, pal.locked.b * k, Style.BAR_BACK_ALPHA)
        end
        CB.PaintHiddenClass(h)
        return
    end
    -- A spell given its own color: a gradient from that color, whatever the fill.
    local own = CB.SpellColor(h)
    if own then
        Style.SetBarGradient(h.bar, false)
        Style.ClearBarStops(h.bar)
        CB.PaintHiddenClass(h)
        DUI.Gradients.PaintFrom(h.bar, own)
        return
    end
    -- A caster whose class the game hides (battlegrounds): the class layers
    -- over the fill carry its color.
    local hidden
    if pal.cfg.classColor then hidden = DUI.Gradients.HiddenClassID(h.unit) end
    -- In the caster's class color, when enabled (players only).
    if pal.cfg.classColor then
        local isPlayer = UnitIsPlayer(h.unit)
        if not isSecret(isPlayer) and isPlayer then
            local _, token = UnitClass(h.unit)
            if not isSecret(token) and token then
                base = scratchColor(Style.ClassColor(token))
            end
        end
    end
    -- Your own gradient: the same colors for casts and channels.
    if CB.cfg.fill == "customGradient" and DUI.Gradients then
        Style.SetBarGradient(h.bar, false)
        DUI.Gradients.PaintStops(h.bar, pal.cfg.customGradient or CB.cfg.customGradient)
        CB.PaintHiddenClass(h)
        return
    end
    -- The fill (Fill style): the Daylight gradient, or the Gradients page's pair
    -- (cast / channel, or the caster's class), else the plain color.
    local grad = CB.cfg.fill == "daylight"
    local pair = CB.cfg.fill == "pair" and DUI.Gradients
    local sweep = Style.SetBarGradient(h.bar, grad and not pair)
    if pair then
        local key = h.channel and "CHANNEL" or "CAST"
        if pal.cfg.classColor and UnitIsPlayer(h.unit) == true then key = pair.KeyFor(h.unit) end
        pair.Paint(h.bar, key)
        CB.PaintHiddenClass(h, hidden, "classGradient")
        return
    end
    CB.PaintHiddenClass(h, hidden, "class")
    if sweep then base = WHITE elseif grad then base = scratchColor(Style.FlatSweep()) end
    tex = h.bar:GetStatusBarTexture()
    tex:SetVertexColor(base.r, base.g, base.b, 1)
    Style.NoteFillRGB(tex, base.r, base.g, base.b)
    -- The empty part in the same color, dimmed like every bar.
    local back = backOf(h)
    if back and not grad then
        local k = Style.BAR_BACK_DIM
        back:SetVertexColor(base.r * k, base.g * k, base.b * k, Style.BAR_BACK_ALPHA)
    end
end

-- The class layers for a hidden class id (DUI.Gradients, hidden classes),
-- created the first time a bar needs them. id nil hides them.
function CB.PaintHiddenClass(h, id, mode)
    if type(id) == "nil" then
        if h.classLayers then DUI.Gradients.PaintClassLayers(h.classLayers, nil, nil) end
        return
    end
    if not h.classLayers then
        h.classLayers = DUI.Gradients.ClassLayers(h.bar, function(tex) clipIn(h, tex) end)
    end
    DUI.Gradients.PaintClassLayers(h.classLayers, id, mode)
end

-- glide: a cast just ended (not a setting or test mode), so a bar hung under
-- the player frame slides back under it and any other fades out FAST, instead
-- of vanishing.
function CB.Stop(h, glide)
    h.duration, h.lag = nil, nil
    -- A cast that ended keeps its latency zone while the bar slides or fades
    -- away, like its fill; the next thing the bar shows sets it again.
    if not (glide and h:IsVisible()) then CB.ShowLag(h, nil) end
    CB.LightOff(h)
    CB.UpdateKickMark(h)
    CB.SetUp(h, false)
    if glide and h.column and h:IsVisible() and not (h.covers and h.covers()) then
        h.slide:To(0)
    elseif glide and h:IsVisible() then
        h.slide:Jump(1)
        DUI.Motion.AlphaTo(h, 0, DUI.Motion.FAST, true)
    else
        h.slide:Jump(1)
        DUI.Motion.AlphaTo(h, 0, 0, true)
    end
end

-- The fade engine's paint for your cast bar, which has a fade setting of its
-- own. A bar fading out at the end of a cast is left to finish.
function CB.PaintFade(h, a)
    h.fadeNow = a
    local key = h.__duiAlphaKey
    if key and key.goal == 0 then return end
    h:SetAlpha(a)
end

-- Puts a bar that was just shown back at its fade: its own (yours), or its
-- frame's (the target's and focus's), so a cast never snaps a faded bar to full.
function CB.Refade(h)
    local o = h.fadeOf
    if o then
        ns.UF.PaintFade(o, o.fadeNow)
    elseif type(h.fadeNow) == "number" then
        h:SetAlpha(h.fadeNow)
    end
end

-- Show the bar at once, cancelling a fade out in progress.
local function showBar(h)
    DUI.Motion.AlphaTo(h, 1, 0)
    CB.Refade(h)
    CB.SetUp(h, true)
end

-- Whether a cast is up (h.up), told to h.onUp when it changes: the swing bars
-- under the bar between the frames move up into its spot while none is.
function CB.SetUp(h, up)
    if h.up == up then return end
    h.up = up
    if h.onUp then h.onUp(up) end
end

-- An event. An interrupt holds the bar for a moment (if enabled), and while
-- it's held only a new cast takes it over. ... is the event's payload (an
-- interrupt's 4th value is who kicked it, possibly secret).
function CB.OnEvent(h, event, ...)
    if event == "UNIT_SPELLCAST_SENT" then
        -- Sent while a cast or channel still runs, the spell waits in the
        -- queue for it to end, so the gap to its start isn't your delay.
        local u = h.unit
        local busy = type((UnitCastingInfo(u))) ~= "nil" or type((UnitChannelInfo(u))) ~= "nil"
        h.sentAt = not busy and GetTime() or nil
        return
    end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local guid = select(2, ...)
        CB.BatchMade(h, (select(3, ...)))
        if CB.Unfail(h, guid) then return end
        return CB.Instant(h, guid, (select(3, ...)))
    end
    if event == "UPDATE_TRADESKILL_CAST_STOPPED" then
        if not h.batch then return end
        h.batch = nil
        return CB.Refresh(h, true)
    end
    if event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
        local b, id = h.batch, select(3, ...)
        if b and not isSecret(id) and id == b.spell then h.batch = nil end
    end
    if event == "UNIT_SPELLCAST_EMPOWER_STOP" then return CB.EmpowerStop(h, select(4, ...)) end
    if h.empowered and CB.EMPOWER_WAITS[event] then return CB.EmpowerRecheck(h) end
    local start = event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START"
        or event == "UNIT_SPELLCAST_EMPOWER_START"
    if start then
        CB.Unkick(h)
        h.endedBar = nil
        -- A channel's success comes right after it starts, not at its end, and an
        -- empowered cast's own stop says how it ended.
        h.castChannel = event ~= "UNIT_SPELLCAST_START"
    end
    -- A cast that started is never taken for an instant when it succeeds.
    if start and h.kind == "player" then
        local guid = select(2, ...)
        if not isSecret(guid) then h.castGuid = guid end
        -- The time from your spell's send to its start is the zone's width.
        local gap = h.sentAt and GetTime() - h.sentAt
        h.sentAt = nil
        h.lag = (gap and gap >= 0 and gap < CB.LAG_SANE) and gap or nil
    end
    -- Your cast the server already finished (you moved in its last moments):
    -- the client's interrupt for it is wrong, so the bar ends as a success.
    if event == "UNIT_SPELLCAST_INTERRUPTED" and CB.Succeeded(h, select(2, ...)) then
        return CB.Refresh(h, true)
    end
    if event == "UNIT_SPELLCAST_INTERRUPTED" and h:IsShown() and not h.test then
        if h.kind == "player" then
            local guid = select(2, ...)
            h.kickedGuid = (not isSecret(guid) and guid == h.castGuid) and guid or nil
        end
        -- The stop event can arrive first and start a fade out. Bring it back
        -- at once, before the kick hides the bar under its pieces.
        showBar(h)
        CB.Kicked(h, (select(4, ...)))
        if CB.cfg.flash then
            CB.Interrupted(h)
            return
        end
    end
    if h.holding and not start then return end
    CB.Refresh(h, true)
end

-- What the game's own bar ignores during an empowered cast: only the cast's own
-- stop says whether it was let go or cut short. In case that stop never comes,
-- the client is asked again a moment later.
CB.EMPOWER_WAITS = { UNIT_SPELLCAST_INTERRUPTED = true, UNIT_SPELLCAST_FAILED = true, UNIT_SPELLCAST_CHANNEL_STOP = true }
function CB.EmpowerRecheck(h)
    if h.empowerAsked then return end
    h.empowerAsked = true
    C_Timer.After(0, function()
        h.empowerAsked = nil
        if h.empowered and h.duration and not h.holding then CB.Refresh(h, true) end
    end)
end

-- An empowered cast ended. complete: let go with at least the first stage
-- reached, or held to the end. Another unit's can be secret in a fight, and then
-- only an interrupter tells a cut cast from a finished one. barID is the cast's
-- own number, never secret.
function CB.EmpowerStop(h, complete, by, barID)
    if h.holding or h.test then return end
    -- The next cast is on the bar already.
    if type(barID) ~= "nil" and type(h.castBarID) ~= "nil" and barID ~= h.castBarID then
        return CB.Refresh(h, true)
    end
    h.endedBar, h.empowerEnd = barID, GetTime()
    local cut
    if type(complete) == "nil" or isSecret(complete) then cut = type(by) ~= "nil" else cut = complete ~= true end
    if cut and h.empowered and h:IsShown() then
        showBar(h)
        if type(by) ~= "nil" then CB.Kicked(h, by) end
        if CB.cfg.flash then return CB.Interrupted(h) end
    end
    CB.Refresh(h, true)
end

-- The bar's right end, x from its left at y down (inset px in from its edge).
-- A free bar uses its own angle, a bar inside a frame uses the frame's angle
-- where the bar sits. Square otherwise.
local function rightAt(h, W, y, inset)
    local frame, sl = h, Style.GetSlant(h)
    local dy, dx, FW, FH = 0, 0, W, h:GetHeight()
    if h.into then
        frame = h.attached
        sl = Style.GetSlant(frame)
        local ft, fl, ht, hl = frame:GetTop(), frame:GetLeft(), h:GetTop(), h:GetLeft()
        if type(ft) ~= "number" or type(ht) ~= "number" or type(fl) ~= "number" or type(hl) ~= "number" then
            return W - inset
        end
        dy, dx, FW, FH = ft - ht, hl - fl, frame:GetWidth(), frame:GetHeight()
        inset = Pixel.Px(frame, DUI.DB.General().borderPx)
    end
    local angled = sl and (sl.side == "right" or sl.side == "both") and not sl.ref
    local cut = angled and sl.cut or 0
    if type(cut) ~= "number" or type(FH) ~= "number" or FH <= 0 then cut = 0 end
    -- How far in the end is at that height: most at the bottom, or at the top
    -- on a flipped end (its bottom corner sticks out).
    local t = (dy + y) / (FH or 1)
    if angled and (sl.under == "right" or sl.under == "both") then t = 1 - t end
    return math.min(W, FW - dx - inset - cut * t)
end

-- The bar's shape for the kick's pieces (Motion.LayPiece): its right end
-- (rightAt), its border (none inside a frame) and the interrupted color.
local function shape(h, W)
    return {
        right = function(y, inset) return rightAt(h, W, y, inset) end,
        T = h.into and 0 or Pixel.Px(h, h.ownBorder or DUI.DB.General().borderPx),
        edge = Style.BORDER, fill = colorsOf(h).cfg.interrupted or CB.cfg.interrupted,
    }
end

-- An interrupted enemy cast plays the chosen kick animation (Motion.Kick,
-- `casts.kickStyle`) and shows who kicked it (`casts.kickedBy`). by is the
-- interrupter's GUID from the event. Your own kick (plain and yours) lights in
-- the accent, anyone else's or a secret one in warm white.
function CB.Kicked(h, by)
    local k = h.blade
    if not k then return end
    local me = UnitGUID("player")
    local mine = type(by) ~= "nil" and not isSecret(by) and not isSecret(me) and by == me
    local r, g, b
    if mine then r, g, b = Style.Accent() else r, g, b = unpack(DUI.Motion.BLADE_EDGE) end
    -- At the bar's scale (a free bar has its mover's, the screen doesn't).
    local scale = h:GetEffectiveScale() / k:GetParent():GetEffectiveScale()
    k:SetScale(scale)
    local W = h:GetWidth()
    DUI.Motion.Kick(k, h, CB.cfg.kickStyle, r, g, b, type(W) == "number" and shape(h, W) or nil)
    local t = h.kickTag
    if t and CB.cfg.kickedBy then
        t:SetScale(scale)
        t:ClearAllPoints()
        if CB.cfg.kickedByPos == "below" then
            t:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 2, -3)
        else
            t:SetPoint("LEFT", h, "RIGHT", 5, 0)
        end
        t:SetFrameStrata(h:GetFrameStrata())
        t:SetFrameLevel(h:GetFrameLevel() + 8)
        DUI.Motion.KickTag(t, by, h.unit, Style.SIZE.small)
    end
end

-- Only an enemy's cast: a friend's is never yours to interrupt.
local function hostile(u)
    if type(u) ~= "string" or type(UnitCanAttack) ~= "function" then return false end
    local v = UnitCanAttack("player", u)
    return not isSecret(v) and v == true
end
CB.Hostile = hostile

-- Your interrupt's ready mark on a running cast (casts.kickMark). fade: the
-- cooldown changed mid-cast.
function CB.UpdateKickMark(h, fade)
    local m = h.kickMark
    if not m then return end
    if CB.cfg.kickMark ~= true or h.test or not h.duration or not hostile(h.unit) then
        DUI.Interrupt.HideMark(m)
        return
    end
    DUI.Interrupt.ShowMark(m, h.duration, h.channel, fade)
end

-- Your interrupt went on or came off cooldown (or changed): the bars casting now.
DUI.On("InterruptChanged", function()
    local waiting = DUI.Interrupt.Ready() == false
    for h in pairs(marked) do
        if h.duration then
            DUI.SafeCall(CB.UpdateKickMark, h, true)
            if DUI.Interrupt.LookMoved(h.look, waiting) then DUI.SafeCall(CB.ApplyColor, h, true) end
        end
    end
end)

-- Moving in a cast's last moments, the client can call it interrupted while
-- the server finishes it: the interrupt and the success (either first) come
-- for the same cast. Your own casts only; their guids are never secret.
local function sameCast(h, guid, mark)
    return h.kind == "player" and type(guid) ~= "nil" and not isSecret(guid) and guid == mark
end

-- Whether your cast guid already succeeded (noted for a late interrupt).
function CB.Succeeded(h, guid)
    return sameCast(h, guid, h.doneGuid)
end

-- A success for your cast: noted, and if the bar is holding an interrupt for
-- that same cast, the hold is taken back and the bar leaves as a finished
-- cast does. True when it did.
function CB.Unfail(h, guid)
    -- A channel's success comes as it starts: it says nothing of how it ends.
    if h.castChannel then return false end
    if sameCast(h, guid, h.castGuid) then h.doneGuid = guid end
    if not (h.holding and sameCast(h, guid, h.kickedGuid)) then return false end
    h.kickedGuid = nil
    h.holding = nil
    h.holdN = (h.holdN or 0) + 1        -- the hold's timer leaves it alone
    CB.Unkick(h)
    h.bar:SetMinMaxValues(0, 1)
    h.bar:SetValue(1)
    local name = type(h.spellID) == "number" and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(h.spellID)
    h.text:SetText(showsName(h) and name or "")
    CB.ApplyColor(h)
    CB.Refresh(h, true)
    return true
end

-- A new cast or unit ends the blade at once.
function CB.Unkick(h)
    DUI.Motion.Unblade(h.blade)
end

function CB.Interrupted(h)
    h.duration = nil
    CB.ShowLag(h, nil)
    CB.UpdateKickMark(h)
    h.holding = true
    -- Each hold gets its own number so an earlier kick's timer leaves a newer one alone.
    h.holdN = (h.holdN or 0) + 1
    local n = h.holdN
    -- The stop can arrive first and start it sliding back under, so bring it
    -- out again for the hold to show.
    if h.column and h.slide.goal == 0 then h.slide:To(1) end
    h.bar:SetMinMaxValues(0, 1)
    h.bar:SetValue(1)
    if h.look then
        DUI.Interrupt.ResetBack(h.look)
        DUI.Interrupt.PaintLook(h.look, false)
    end
    if not owned("fill") then
        Style.SetBarGradient(h.bar, false)      -- no Daylight gradient on an interrupt
        if CB.cfg.fill == "pair" and DUI.Gradients then
            DUI.Gradients.Paint(h.bar, "CAST_INTERRUPTED")
        else
            local c = colorsOf(h).cfg.interrupted or CB.cfg.interrupted
            local tex = h.bar:GetStatusBarTexture()
            DUI.Palette.Paint(tex, "SetVertexColor", c, 1)
            Style.NoteFillRGB(tex, c[1], c[2], c[3])
        end
    end
    h.text:SetText(INTERRUPTED or DUI.L["Interrupted"])
    CB.WriteAim(h, false)
    CB.SetTime(h, "")
    CB.Painted(h)
    C_Timer.After(CB.HOLD, function()
        if h.holding and h.holdN == n then CB.Refresh(h, true) end
    end)
end

-- Test mode: a frozen bar partway through a sample cast { text, value, icon }.
function CB.ShowSample(h, cast)
    if not h then return end
    -- With channel ticks on, your bar's sample is a channel, to show them.
    if h.kind == "player" and CB.cfg.channelTicks == true and cast.channel then cast = cast.channel end
    -- With spell colors set, your bar's sample is the last spell picked, in its color.
    local list = h.kind == "player" and CB.cfg.spellColors
    local last = type(list) == "table" and list[#list]
    if type(last) == "table" and type(last.name) == "string" then
        cast = { text = last.name, value = cast.value, icon = last.icon or cast.icon }
    end
    h.sampleSpell = cast.text
    h.sampleCast = cast
    h.playing = nil
    h.test = true
    h.duration, h.instant = nil, nil
    CB.LightOff(h)
    CB.PlaceTicks(h, cast.ticks or 0)
    -- Your sample shows the latency zone when it's on.
    CB.ShowLag(h, h.kind == "player" and CB.cfg.latency == true and CB.LAG_SAMPLE or nil, type(cast.ticks) == "number")
    h.bar:SetMinMaxValues(0, 1)
    h.bar:SetValue(cast.value)
    h.text:SetText(showsName(h) and cast.text or "")
    local mode = timeMode(h)
    CB.SetTime(h, mode == "none" and "" or mode == "total" and "1.2 / 2.5" or "1.2")
    if h.icon then h.icon:SetTexture(cast.icon) end
    CB.WriteAim(h, cast.aim or CB.SAMPLE_AIM)
    h.notInterruptible = nil
    -- Your interrupt back a little before the sample cast ends.
    if h.kickMark then
        if CB.cfg.kickMark == true and cast.kick then
            DUI.Interrupt.PlaceMark(h.kickMark, 0, 1, cast.kick, false)
            DUI.Motion.AlphaTo(h.kickMark.clip, 1, 0)
        else
            DUI.Interrupt.HideMark(h.kickMark)
        end
    end
    if h.look then h.look.sample = cast.kick and "wait" or "ready" end
    CB.ApplyColor(h)
    -- Sliding back under after a cast: bring it out again, or it would hide.
    if h.column and h:IsShown() and h.slide.goal == 0 then h.slide:To(1) end
    showBar(h)
end

function CB.HideSample(h)
    if not (h and h.test) then return end
    h.test = nil
    CB.Refresh(h)
end

-- A batch of crafts (Create all, 50 bandages). Your bar runs once over the
-- whole batch, showing which one it's on ("Linen Bandage 3/50"), and stays up
-- between crafts instead of sliding away and back each time. The client
-- counts what's left (GetRemainingRecasts gives the crafts after this one; the
-- game's ProfessionsCrafting adds 1), and the Daylight profession window's
-- Make.state is checked too. Your own casts stay plain under every restriction
-- (SecretWhenUnitSpellCastRestricted). If anything is secret or missing, each
-- craft is its own cast as before.
CB.BATCH_GAP = 1      -- seconds the bar waits between two crafts for the next one

local function plain(...)
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if type(v) ~= "number" or isSecret(v) then return false end
    end
    return true
end

-- The crafts left after the one under way.
local function recastsLeft(spell)
    local ts = rawget(_G, "C_TradeSkillUI")
    local fn = type(ts) == "table" and ts.GetRemainingRecasts
    local n = 0
    if type(fn) == "function" then
        local v = fn()
        if plain(v) then n = v end
    end
    local craft = DUI.Craft and DUI.Craft.Make
    local s = craft and craft.state
    if n < 1 and type(s) == "table" and s.id == spell then n = s.total - s.done - 1 end
    return math.max(0, n)
end

-- The batch's duration for the current craft (start and end in ms), or nil
-- when not part of a batch. Asked again during one cast (a setting change, a
-- delay), it keeps the previous answer.
function CB.Batch(h, spell, from, to)
    if h.kind ~= "player" or not plain(spell, from, to) or to <= from then
        h.batch = nil
        return nil
    end
    local b = h.batch
    if b and b.spell ~= spell then b, h.batch = nil, nil end
    if b and b.castFrom == from then return b.d end
    local left = recastsLeft(spell)
    if not b then
        if left < 1 then return nil end
        local C = rawget(_G, "C_DurationUtil")
        if type(C) ~= "table" or type(C.CreateDuration) ~= "function" then return nil end
        b = { spell = spell, done = 0, start = from / 1000, d = C.CreateDuration() }
        h.batch = b
    end
    b.castFrom, b.waiting = from, nil
    b.total = b.done + left + 1
    -- This one, then the rest at the pace so far (gaps between crafts
    -- included), or at this one's length.
    local per = (to - from) / 1000
    local pace = b.done > 0 and (from / 1000 - b.start) / b.done or per
    b.d:SetTimeSpan(b.start, from / 1000 + per + left * pace)
    return b.d
end

-- Nothing casting. In a batch with crafts still to come, the bar stays up (the
-- client keeps filling it) until the next one starts or BATCH_GAP passes.
function CB.BatchWait(h)
    local b = h.batch
    if not b then return false end
    if b.done >= b.total then h.batch = nil; return false end
    b.waiting = (b.waiting or 0) + 1
    local mine = b.waiting
    C_Timer.After(CB.BATCH_GAP, function()
        if h.batch == b and b.waiting == mine then
            h.batch = nil
            CB.Refresh(h, true)
        end
    end)
    return true
end

-- One craft of the batch finished (UNIT_SPELLCAST_SUCCEEDED). If it's the last
-- one and its cast already stopped, the bar goes now.
function CB.BatchMade(h, spell)
    local b = h.batch
    if not b or not plain(spell) or spell ~= b.spell then return end
    b.done = b.done + 1
    if b.done >= b.total and b.waiting then
        h.batch = nil
        CB.Refresh(h, true)
    end
end

-- Whether the global cooldown runs. isActive is never secret; its start and
-- length are in a fight, so they're never read.
local function gcdRunning()
    local read = C_Spell and C_Spell.GetSpellCooldown
    if type(read) ~= "function" then return false end
    local info = read(CB.GCD_SPELL)
    return type(info) == "table" and not isSecret(info.isActive) and info.isActive == true
end

-- One of your spells went off (UNIT_SPELLCAST_SUCCEEDED). An instant one
-- that started the global cooldown takes your bar. A cast's own success
-- carries the castGUID its start had, so it's never taken for an instant; a
-- channel's can come before its start, and the channel then takes over.
-- Auto Shot and wand shots repeat on their own and never show. A spell sooner
-- than INSTANT_MIN after the last instant didn't start the global cooldown.
function CB.Instant(h, guid, spell)
    if h.kind ~= "player" or h.preview or not h.enabled or CB.cfg.instant ~= true then return end
    -- With the swing timers inside the bar, a swing on it keeps the bar: an
    -- instant every global cooldown would keep covering it. An empty bar is
    -- the instant's.
    if h.covers and h.covers() then return end
    if h.test or h.batch or h.holding or (CB.elsewhere and h.unit == "player") then return end
    if isSecret(guid) or isSecret(spell) or type(spell) ~= "number" then return end
    if type(guid) ~= "nil" and guid == h.castGuid then return end
    -- An empowered cast's success as it's let go isn't an instant of that spell.
    if h.empowered and spell == h.spellID
        and (not h.empowerEnd or GetTime() - h.empowerEnd < CB.INSTANT_MIN) then return end
    local rep = C_Spell and C_Spell.IsAutoRepeatSpell
    if type(rep) == "function" then
        local auto = rep(spell)
        if isSecret(auto) or auto == true then return end
    end
    local u = h.unit
    if type(u) ~= "string" then return end
    if type((UnitCastingInfo(u))) ~= "nil" or type((UnitChannelInfo(u))) ~= "nil" then return end
    if not gcdRunning() then return end
    local was = h.instant
    if was and GetTime() - was.at < CB.INSTANT_MIN then return end
    h.instant = { spell = spell, at = GetTime() }
    CB.ShowInstant(h, type(was) ~= "nil" and h:IsShown(), true)
end

-- The swing timers inside the bar have a swing to show: an instant gives the
-- bar back to them, leaving the way a cast does.
function CB.YieldInstant(h)
    if not h.instant then return end
    h.instant = nil
    CB.Refresh(h, true)
end

-- Which way an instant runs (casts.instantFill): emptying from full, or
-- filling up like a cast.
function CB.InstantFills() return CB.cfg.instantFill == "fill" end
function CB.InstantWay()
    local dir = Enum.StatusBarTimerDirection
    return CB.InstantFills() and dir.ElapsedTime or dir.RemainingTime
end

-- Draws the instant on the bar over the global cooldown (the client runs the
-- fill), the spell's name and icon, no time. refill: one came right after
-- another. false when the client has no global cooldown to show.
function CB.ShowInstant(h, refill, light)
    local i = h.instant
    local get = C_Spell and C_Spell.GetSpellCooldownDuration
    local d = i and type(get) == "function" and get(CB.GCD_SPELL) or nil
    if type(d) == "nil" then
        h.instant = nil
        return false
    end
    -- Emptying, one right after another eases back up to full; filling, it
    -- starts again from empty, as a cast does.
    local how, fill = Enum.StatusBarInterpolation, CB.InstantFills()
    h.bar:SetTimerDuration(d, (refill and not fill) and how.ExponentialEaseOut or how.Immediate, CB.InstantWay())
    h.duration, h.notInterruptible, h.channel, h.spellID = nil, false, false, i.spell
    i.ended = nil
    CB.PlaceTicks(h, 0)
    CB.ShowLag(h, nil)
    local name = C_Spell.GetSpellName and C_Spell.GetSpellName(i.spell)
    h.text:SetText(showsName(h) and name or "")
    CB.SetTime(h, "")
    if h.icon then h.icon:SetTexture(C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(i.spell) or nil) end
    CB.ApplyColor(h)
    if h.column and h:IsShown() and h.slide.goal == 0 then h.slide:To(1) end
    showBar(h)
    if light then CB.Light(h) end
    return true
end

-- From the bar's own ticker, only while it shows: once the global cooldown
-- is over and no spell followed within INSTANT_GAP, the bar goes as a cast does.
function CB.InstantTick(h)
    local i = h.instant
    if gcdRunning() then
        i.ended = nil
        return
    end
    i.ended = i.ended or GetTime()
    if GetTime() - i.ended < CB.INSTANT_GAP then return end
    h.instant = nil
    CB.Refresh(h, true)
end

-- A light runs once across the bar, kept inside its angled ends by the fill's
-- own clip.
function CB.Light(h)
    local t = h.light
    if not t then
        t = h.bar:CreateTexture(nil, "OVERLAY", nil, 6)
        t:SetTexture(DUI.MEDIA .. "glow.png")
        t:SetBlendMode("ADD")
        Style.ClipLike(t, h.bar:GetStatusBarTexture())
        t:Hide()
        h.light = t
    end
    local tall = h.bar:GetHeight()
    t:SetHeight((isSecret(tall) or type(tall) ~= "number") and 1 or math.max(1, tall))
    DUI.Motion.Sweep(t, h.bar, { width = CB.LIGHT_W, dur = DUI.Motion.NORMAL, alpha = CB.LIGHT_ALPHA,
        color = Style.INK.TEXT, inside = true })
end

-- A preview of an instant on a sample bar: the same look over a global
-- cooldown of its own, a spell of the player's class. Then the Cast Bars
-- page's bar goes back to its frozen sample; with away (the setup guide's
-- card) the bar fades in for it and out after, as it comes and goes in play.
CB.PREVIEW_GCD = 1.5
CB.INSTANT_SAMPLES = { ROGUE = 1752, MAGE = 2136, PRIEST = 589, DRUID = 8921, HUNTER = 3044,
                       WARRIOR = 1715, PALADIN = 20271, WARLOCK = 172, SHAMAN = 8042 }

function CB.SampleInstant()
    local _, token = UnitClass("player")
    local id = (not isSecret(token) and CB.INSTANT_SAMPLES[token]) or CB.INSTANT_SAMPLES.MAGE
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
    local icon = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)
    return name or DUI.L["Instant cast"], icon
end

function CB.PlayInstant(h, away)
    local C = rawget(_G, "C_DurationUtil")
    if type(C) ~= "table" or type(C.CreateDuration) ~= "function" then return end
    local name, icon = CB.SampleInstant()
    CB.PlaceTicks(h, 0)
    CB.ShowLag(h, nil)
    if away then DUI.Motion.AlphaTo(h, 1, DUI.Motion.FAST) end
    local d = C.CreateDuration()
    d:SetTimeSpan(GetTime(), GetTime() + CB.PREVIEW_GCD)
    h.bar:SetTimerDuration(d, Enum.StatusBarInterpolation.Immediate, CB.InstantWay())
    h.text:SetText(showsName(h) and name or "")
    CB.SetTime(h, "")
    if h.icon then h.icon:SetTexture(icon) end
    CB.Light(h)
    h.playing = (h.playing or 0) + 1
    local mine = h.playing
    C_Timer.After(CB.PREVIEW_GCD + CB.INSTANT_GAP, function()
        if h.playing ~= mine then return end
        h.playing = nil
        if away then
            DUI.Motion.AlphaTo(h, 0, DUI.Motion.FAST)
        elseif h.test and h.sampleCast then
            CB.ShowSample(h, h.sampleCast)
        end
    end)
end

function CB.LightOff(h)
    local t = h.light
    if not t then return end
    DUI.Motion.Tween(t, 0, 0, 0)
    t:Hide()
end

-- How many times each channel hits, every rank, so the bar can mark where the
-- next tick lands and the player stops a channel without losing one. Penance's
-- count is not yet seen in game.
-- Retail's counts are each channel's length over its tick time; haste shortens
-- both, so the count holds. Channels that tick faster than a line can show stay out.
CB.CHANNEL_TICKS = {}
for n, ids in pairs(DUI.ForGame({
    [3] = { 15407, 17311, 17312, 17313, 17314, 18807,       -- Mind Flay
            5143,                                            -- Arcane Missiles, rank 1
            402174, 1240720, 1240721, 1316995 },             -- Penance
    [4] = { 5144,                                            -- Arcane Missiles, rank 2
            12051,                                           -- Evocation
            5740, 6219, 11677, 11678 },                      -- Rain of Fire
    [5] = { 5145, 8416, 8417, 10211, 10212, 25345,           -- Arcane Missiles
            689, 699, 709, 7651, 11699, 11700,               -- Drain Life
            5138, 6226, 11703, 11704,                        -- Drain Mana
            1120, 8288, 8289, 11675,                         -- Drain Soul
            740, 8918, 9862, 9863 },                         -- Tranquility
    [6] = { 1510, 14294, 14295,                              -- Volley
            1316697 },                                       -- Wrack (Forever's Affliction talent, a hit every second for 6 sec)
    [8] = { 10, 6141, 8427, 10185, 10186, 10187 },           -- Blizzard
    [10] = { 755, 3698, 3699, 3700, 11693, 11694, 11695,     -- Health Funnel
             16914, 17401, 17402 },                          -- Hurricane
    [15] = { 1949, 11683, 11684 },                           -- Hellfire
}, {
    [2] = { 47540, 47757, 47758 },                           -- Penance: a bolt at once, then one a second
    [3] = { 356995, 263165, 101546, 322729,                  -- Disintegrate, Void Torrent, Spinning Crane Kick
            1261193, 1257052 },                              -- Boomstick, Dark Harvest
    [4] = { 5143, 391403, 205065, 64843,                     -- Arcane Missiles, Mind Flay: Insanity, Void Torrent, Divine Hymn
            117952, 443028, 113656 },                        -- Crackling Jade Lightning, Celestial Conduit, Fists of Fury
    [5] = { 234153, 198590, 755, 370960 },                   -- Drain Life, Drain Soul, Health Funnel, Emerald Communion
    [6] = { 15407, 12051, 740, 257044, 203415 },             -- Mind Flay, Evocation, Tranquility, Rapid Fire, Fury of the Eagle
    [8] = { 205021, 115175 },                                -- Ray of Frost, Soothing Mist
    [10] = { 198013, 212084 },                               -- Eye Beam, Fel Devastation
})) do
    for _, id in ipairs(ids) do CB.CHANNEL_TICKS[id] = n end
end

-- Only your own bar: your casts stay plain under every restriction, while
-- other units' spell ids can be secret.
local function ticksOf(h, spell, channel)
    if not channel or h.kind ~= "player" or CB.cfg.channelTicks ~= true then return 0 end
    if isSecret(spell) or type(spell) ~= "number" then return 0 end
    return CB.CHANNEL_TICKS[spell] or 0
end

-- Where an empowered cast's stages end along the bar, each 0 to 1, or nil when
-- the client has none to give or keeps them secret. The last part is the hold at
-- full charge, so its end is the bar's. The game's own bar marks the same spots.
local function stagesOf(u)
    local read = rawget(_G, "UnitEmpoweredStagePercentages")
    local parts = type(read) == "function" and read(u, true) or nil
    if type(parts) ~= "table" or not DUI.Readable(parts) then return nil end
    local sum = 0
    for _, v in ipairs(parts) do
        if not plain(v) then return nil end
        sum = sum + v
    end
    if sum <= 0 then return nil end
    local at, past = {}, 0
    for i = 1, #parts - 1 do
        past = past + parts[i]
        at[i] = past / sum
    end
    return at
end

-- n ticks = n - 1 lines between them; the last tick is the bar's end. at: each
-- line's own spot along the fill (an empowered cast's stages), else evenly apart.
function CB.PlaceTicks(h, n, at)
    local lines = h.tickLines
    if n <= 1 and not lines then return end
    if not lines then
        h.tickFrame = CreateFrame("Frame", nil, h)
        h.tickFrame:SetAllPoints(h.bar)
        -- One over the latency zone (CB.ShowLag), so a tick in it stays seen.
        h.tickFrame:SetFrameLevel(h.bar:GetFrameLevel() + 2)
        -- A new width (a layout mid-channel) moves the lines with it.
        h.tickFrame:SetScript("OnSizeChanged", function() CB.PlaceTicks(h, h.tickCount or 0, h.tickAt) end)
        lines = {}
        h.tickLines = lines
    end
    h.tickCount, h.tickAt = n, at
    local reverse = at and h.bar:GetReverseFill()
    local w = h.bar:GetWidth() or 0
    local px = DUI.Pixel.Px(h.bar, 2)
    local ink = Style.INK.VALUE
    for i = 1, math.max(n - 1, #lines) do
        local t = lines[i]
        if i < n and w > 0 then
            if not t then
                t = h.tickFrame:CreateTexture(nil, "OVERLAY")
                lines[i] = t
            end
            DUI.Palette.Paint(t, "SetColorTexture", ink, 0.7)
            local x = w * i / n
            if at then x = w * (reverse and 1 - at[i] or at[i]) end
            t:ClearAllPoints()
            t:SetPoint("TOP", h.bar, "TOPLEFT", x, 0)
            t:SetPoint("BOTTOM", h.bar, "BOTTOMLEFT", x, 0)
            t:SetWidth(px)
            t:Show()
        elseif t then
            t:Hide()
        end
    end
end

-- Your world latency, as a round trip in seconds (also the swing timer's).
function CB.Ping()
    if type(GetNetStats) ~= "function" then return CB.PING_FALLBACK end
    local _, _, _, world = GetNetStats()
    if isSecret(world) then return CB.PING_FALLBACK end
    if type(world) == "number" and world > 0 and world < 2000 then return world / 1000 end
    return CB.PING_FALLBACK
end

-- How much of your bar the latency zone covers for a cast from..to (ms), or
-- nil for none. Your own cast's times are never secret.
local function lagShare(h, from, to)
    if h.kind ~= "player" or CB.cfg.latency ~= true or not plain(from, to) or to <= from then return nil end
    -- Never under your world latency: a client that starts your cast in the
    -- same frame it sends it measures no gap at all.
    local lag = math.max(h.lag or 0, CB.Ping())
    return math.min(math.max(lag * 1000 / (to - from), 0), CB.LAG_MAX)
end

-- The zone's inner edge, for a zone share of the bar wide at its right end
-- (or its left): its value as a status bar, and the angle of that edge
-- (Style.AngleFill's side, cut, under; side nil for square). On a bar whose
-- fill has an angled tip, the edge is cut parallel to it, so the whole tip
-- meets the zone at once, when share of the cast is left: the zone is a
-- strip share wide at every height, the angled end included. A zone too thin
-- to see grows to LAG_MIN_PX.
function CB.LagEdge(h, right, share)
    local W = h.bar:GetWidth()
    if type(W) ~= "number" or W <= 0 then return share end
    local shown = math.max(share * W, CB.LAG_MIN_PX)
    local fillSide, cut, fillUnder = Style.GetFillAngle(h.bar)
    if not fillSide or type(cut) ~= "number" or cut <= 0 then return math.min(shown / W, 1) end
    -- The zone grows from its end, so its moving edge faces the other way.
    local side = right and "left" or "right"
    if side == fillSide then
        -- A channel: the fill's tip drains toward the zone, both edges alike.
        return math.min(shown / W, 1), side, cut, fillUnder
    end
    -- Facing the tip: the same line mirrored, and a cut wider, since the
    -- tip's leading corner meets it a cut before its trailing one would.
    return math.min((shown + cut) / W, 1), side, cut, not fillUnder
end

-- The zone over the bar, share of it wide (nil hides it), where the fill
-- reaches last: a cast's far end, or a channel's start, which it drains
-- toward. A status bar of its own, so its share holds through every resize
-- (a slide, a layout), cut to the bar's angled ends like the fill, with its
-- inner edge at the fill tip's angle (CB.LagEdge).
function CB.ShowLag(h, share, channel)
    local z = h.lagZone
    if not (type(share) == "number" and share > 0) then
        if z then z:Hide() end
        return
    end
    if not z then
        z = CreateFrame("StatusBar", nil, h.bar)
        z:SetAllPoints(h.bar)
        z:SetFrameLevel(h.bar:GetFrameLevel() + 1)
        z:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
        z:SetMinMaxValues(0, 1)
        clipIn(h, z:GetStatusBarTexture())
        h.lagZone = z
    end
    -- A status bar fills from its left, or from its right when reversed.
    local right = not h.bar:GetReverseFill()
    if channel then right = not right end
    z:SetReverseFill(right)
    share = math.min(share, CB.LAG_MAX)
    h.lagShare = share
    local value, side, cut, under = CB.LagEdge(h, right, share)
    z:SetValue(value)
    Style.AngleFill(z, side, cut, under)
    DUI.Palette.Paint(z:GetStatusBarTexture(), "SetVertexColor", CB.cfg.latencyColor)
    z:Show()
end

function CB.Refresh(h, glide)
    if not glide then                    -- not a cast event: a new unit or a setting
        CB.Unkick(h)
        DUI.Motion.KickTagOff(h.kickTag)
        h.empowered, h.endedBar = nil, nil
    end
    if h.test then return end
    h.holding = nil
    if not h.enabled or (CB.elsewhere and h.unit == "player") or CB.cfg.instant ~= true then h.instant = nil end
    if not h.enabled or (CB.elsewhere and h.unit == "player") then CB.Stop(h); return end
    local u = h.unit
    if type(u) ~= "string" then CB.Stop(h); return end
    local channel = false
    -- displayName, like the game's own bar. The first value can be a raw untranslated name.
    -- Whether there is a cast is the first value, as the game's bar asks: a mob's channel
    -- can come without a display name, and then the spell's own name stands in.
    local real, name, texture, from, to, craft, _, notInterruptible, spell = UnitCastingInfo(u)
    -- A craft reports it can't be interrupted, but the locked gray is meant as
    -- a warning about casts you can't kick, so draw a craft like any other cast.
    local batch, empowered, barID
    if not isSecret(craft) and craft == true then
        notInterruptible = false
        batch = CB.Batch(h, spell, from, to)
    elseif type(real) ~= "nil" then
        h.batch = nil
    end
    if type(real) == "nil" then
        real, name, texture, from, to, _, notInterruptible, spell, empowered, _, barID = UnitChannelInfo(u)
        -- An empowered cast comes as a channel, but its bar fills.
        empowered = not isSecret(empowered) and empowered == true
        channel = not empowered
        -- Right at its stop the client can still name the cast that just ended.
        if empowered and type(barID) ~= "nil" and barID == h.endedBar then real = nil end
        -- For most channels the display name is only the word "Channeling", so the spell's
        -- own name goes there. Another unit's can't be compared in a fight: its own name too.
        if isSecret(name) or name == CHANNELING then name = real end
        if type(real) ~= "nil" then h.batch = nil end
    end
    if type(real) == "nil" then
        -- An instant's global cooldown still running (a failed press, a setting) keeps it up.
        if h.instant and gcdRunning() and CB.ShowInstant(h, false, false) then return end
        h.instant = nil
        if not CB.BatchWait(h) then CB.Stop(h, glide) end
        return
    end
    -- A real cast or channel always wins over an instant.
    h.instant = nil
    CB.LightOff(h)
    if type(name) == "nil" then name = real end
    local duration, count = batch, nil
    if batch then
        local b = h.batch
        count = string.format("%d/%d", math.min(b.done + 1, b.total), b.total)
        name = string.format(DUI.L["%s %s"], name, count)
    elseif empowered then
        -- To the end of the hold at full charge, where the spell lets go by itself.
        duration = UnitEmpoweredChannelDuration(u, true)
        if type(duration) == "nil" then duration = UnitChannelDuration(u) end
    elseif channel then duration = UnitChannelDuration(u) else duration = UnitCastingDuration(u) end
    if type(duration) == "nil" then CB.Stop(h, glide); return end
    local dir = Enum.StatusBarTimerDirection
    h.bar:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate,
        channel and dir.RemainingTime or dir.ElapsedTime)
    h.duration = duration
    h.notInterruptible = notInterruptible
    h.channel = channel
    h.spellID = spell
    h.empowered, h.castBarID, h.empowerEnd = empowered or nil, barID, nil
    local stages = empowered and stagesOf(u) or nil
    CB.PlaceTicks(h, stages and #stages + 1 or ticksOf(h, spell, channel), stages)
    -- You end an empowered cast by letting go, not by waiting for its end, so
    -- it has no latency zone.
    CB.ShowLag(h, not batch and not empowered and lagShare(h, from, to) or nil, channel)
    CB.UpdateKickMark(h)
    -- With the name off, a batch still shows its progress.
    if showsName(h) then h.text:SetText(name) else h.text:SetText(count or "") end
    if h.icon then h.icon:SetTexture(texture) end
    CB.WriteAim(h)
    CB.ApplyColor(h)
    -- Sliding back under after the last cast: bring it back out.
    if h.column and h:IsShown() and h.slide.goal == 0 then h.slide:To(1) end
    showBar(h)
end

-- What plugins get from a bar (DaylightUI.API's Paint, kind "castbar"), and how
-- a bar gets its own look back when a plugin releases a piece.
if DUI.APIReport then
    DUI.APIReport.Parts("castbar", function(h)
        return { fill = h.bar:GetStatusBarTexture(), bar = h.bar, back = Style.BarBack(h.bar),
                 name = h.text, time = h.time, icon = h.icon }
    end)
    DUI.APIReport.Repainter("castbar", function(h)
        if not owned("fill") then Style.ResetBarFill(h.bar) end   -- drop the plugin's texture
        paintAll(h)
    end)
end
