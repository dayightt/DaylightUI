-- Frames for a set of numbered units (boss1 to boss5, arena1...), built like the
-- focus frame and angled like the target's. One setup for all of a set, stacked
-- in one holder that carries the mover. Each frame is a secure unit button with a
-- fixed unit and the game's unit watch, so it shows while its unit exists and a
-- click targets it even in a fight. The spots are fixed too: a frame can't move in
-- a fight, so a unit that leaves early leaves a gap.
--
-- Settings live at <key>, <key>Text, and where the set has them <key>Castbar and
-- <key>Auras. Boss.lua and Arena.lua each make one.

local _, ns = ...
local DUI = DaylightUI
local UF, CB, Auras = ns.UF, ns.CastBar, ns.Auras

local Stacks = { list = {} }
ns.Stacks = Stacks

-- direction: the corner the first frame hangs from, and which way the next one goes.
Stacks.GROW = {
    down = { "TOPRIGHT", 0, -1 }, up = { "BOTTOMRIGHT", 0, 1 },
    right = { "TOPLEFT", 1, 0 }, left = { "TOPRIGHT", -1, 0 },
}
Stacks.GROW_ORDER = { "down", "up", "right", "left" }
Stacks.GROW_LABELS = { down = "Down", up = "Up", right = "To the right", left = "To the left" }

local function db() return ns.module and ns.module.db end

local Stack = {}
Stack.__index = Stack

-- spec: key, MAX, SLOTS (how many the unlock handle covers, MAX unless given),
-- SAMPLES, Spec(i). The caller may add On(d), Made(b), Placed(b, d) before a
-- frame is switched on or off, S.Settled(b, d) after it, Sampled(b, on).
function Stacks.New(spec)
    local S = setmetatable(spec, Stack)
    S.KEY = "unitframes." .. S.key
    S.buttons, S.shown = {}, 0   -- shown: the range ticker skips the set at 0
    Stacks.list[#Stacks.list + 1] = S
    return S
end

-- Whether these frames are in use.
function Stack:On(d) return type(d[self.key]) == "table" and d[self.key].enabled == true end

function Stack:Count()
    local n = 0
    for _, b in ipairs(self.buttons) do
        if b:IsShown() then n = n + 1 end
    end
    self.shown = n
end

-- Built once, out of combat, since these are secure buttons.
function Stack:Build(name, label, default)
    local holder = CreateFrame("Frame", name, UIParent)
    holder:SetSize(1, 1)
    self.holder = holder
    local function count() self:Count() end
    for i = 1, self.MAX do
        local b = UF.Create(self.Spec(i))
        b:SetParent(holder)
        b.moverKey = self.KEY
        if self.Made then self.Made(b) end
        UF.Wire(b)
        b:HookScript("OnShow", count)
        b:HookScript("OnHide", count)
        if b.spec.breath then ns.Moments.Prepare(b) end
        DUI.APIReport.Made("unit", b, b.unitToken, false)
        self.buttons[i] = b
    end
    DUI.Movers.Register(holder, self.KEY, label, default)
    DUI.Fade.Register{ key = "UnitFrames." .. self.key, scope = "UnitFrames", path = self.key .. ".fade",
        page = "UnitFrames." .. self.key, frames = function() return self.buttons end, paint = UF.PaintFade, whole = true,
        float = false }
    return holder
end

-- The unit behind b changed while its token stayed: everything on it is redrawn.
function Stack:Redraw(b)
    if b.test then return end
    if b.health then DUI.BarFx.ClearReaction(b.health) end
    UF.UpdateAll(b, true)
    if b.casts then
        CB.Refresh(b.casts.inside)
        CB.Refresh(b.casts.own)
    end
    Auras.Refresh(b.auras)
    DUI.APIReport.Occupant("unit", b, b.unitToken)
end

-- unit nil redraws them all.
function Stack:UnitChanged(unit)
    for _, b in ipairs(self.buttons) do
        if unit == nil or b.unitToken == unit then self:Redraw(b) end
    end
end

-- Cast bars -----------------------------------------------------------

-- Both bars of a frame: over its power bar, and one of its own.
local function makeCasts(S, b)
    local u = b.unitToken
    local inside = CB.Create(u, b, b.power, { kind = S.key })
    local own = CB.Create(u, nil, nil, { kind = S.key, parent = b })
    own.near = b
    own.under, own.hangAt = b, "slide"
    b.casts = { inside = inside, own = own }
    ns.FadeWith(b, inside, own)
end

-- What CB.Layout needs for the bar of its own (the page's sample asks the same).
function Stacks.OwnCast(cfg, at)
    local slides = at == "slide"
    return { enabled = cfg.enabled and at ~= "power", at = at, x = cfg.x, y = cfg.y,
             width = cfg.width, fitFrame = cfg.fitFrame, height = cfg.height, showIcon = cfg.showIcon,
             slant = slides or cfg.slant, slantLeft = cfg.slantLeft,
             slantUnder = not slides and cfg.slantUnder, slantUnderLeft = not slides and cfg.slantUnderLeft,
             ownAngle = cfg.ownAngle, lean = cfg.lean, spell = cfg.spell, time = cfg.time, target = cfg.target,
             reverseFill = cfg.reverseFill, strata = cfg.strata, shell = cfg.shell }
end

local function layoutCasts(S, b, d)
    local cfg = d[S.key .. "Castbar"]
    if not cfg then return end
    if not b.casts then
        if not cfg.enabled then return end
        makeCasts(S, b)
    end
    local at = CB.At(S.key, cfg)
    CB.Layout(b.casts.inside, { enabled = cfg.enabled and at == "power", spell = cfg.spell, time = cfg.time, target = cfg.target }, d[S.key])
    local own = b.casts.own
    CB.Layout(own, Stacks.OwnCast(cfg, at))
    if at == "free" then ns.PartyCasts.Place(own, b, cfg) end
    -- It draws with its frame, unless given a layer of its own.
    local s = cfg.strata ~= "FRAME" and at ~= "slide" and ns.StrataOf(cfg) or b:GetFrameStrata()
    if own:GetFrameStrata() ~= s then own:SetFrameStrata(s) end
end

-- The bar a cast shows on.
function Stacks.CastOf(b, d, key)
    if not b.casts then return nil end
    return CB.At(key, d[key .. "Castbar"]) == "power" and b.casts.inside or b.casts.own
end

-- Buffs and debuffs ---------------------------------------------------

-- The room a cast bar over or under the frame takes from that side's rows.
function Stacks.AuraRoom(d, key)
    local cfg = d[key .. "Castbar"]
    if not (cfg and cfg.enabled) then return 0, 0 end
    local at, room = CB.At(key, cfg), cfg.height + CB.AT_GAP
    if at == "above" then return room, 0 end
    if at == "below" or at == "slide" then return 0, room end
    return 0, 0
end

-- Made the first time a row is switched on, so leaving them off costs nothing.
local function layoutAuras(S, b, d)
    local cfg = d[S.key .. "Auras"]
    if not cfg then return end
    if not b.auras then
        if not (cfg.debuffs or cfg.buffs) then return end
        b.auras = Auras.Create(b, "left", b.unitToken, cfg)
        if not b.auras then return end
        ns.RefitOnTab(b, function() return b.auras end)
        ns.FadeWith(b, b.auras.debuffs, b.auras.buffs)
    end
    Auras.Apply(b.auras, cfg)
    b.auras.aboveLift, b.auras.buffDrop = Stacks.AuraRoom(d, S.key)
    Auras.Place(b.auras, b, d[S.key])
end

-- Layout --------------------------------------------------------------

-- Sizes, places and toggles every frame from the settings. Protected, so out of
-- combat only (ns.Refresh calls it there).
function Stack:Layout(d)
    if not self.holder then return end
    local cfg, text = d[self.key], d[self.key .. "Text"]
    local grow = Stacks.GROW[cfg.direction] or Stacks.GROW.down
    local gap = tonumber(cfg.spacing) or 0
    local stepX, stepY = grow[2] * (cfg.width + gap), grow[3] * (cfg.height + gap)
    local on = self:On(d)
    for i, b in ipairs(self.buttons) do
        UF.WearIcons(b, d.portraits)
        b.rangeFade, b.rangeAlpha = d.range.enabled, UF.RangeAlpha(d.range, false)
        b.rangePick = UF.RangePick(d.range)
        UF.Layout(b, cfg, text)
        b:ClearAllPoints()
        b:SetPoint(grow[1], self.holder, grow[1], (i - 1) * stepX, (i - 1) * stepY)
        if self.Placed then self.Placed(b, d) end   -- first: a cast bar beside the frame clears it
        layoutCasts(self, b, d)
        layoutAuras(self, b, d)
        if not b.test then ns.SetEnabled(b, on) end
        if self.Settled then self.Settled(b, d) end
        UF.UpdateAll(b, true)
        DUI.APIReport.Styled("unit", b, false)
    end
    local more = (self.SLOTS or self.MAX) - 1
    self.holder:SetSize(cfg.width + math.abs(stepX) * more, cfg.height + math.abs(stepY) * more)
end

-- Test mode -----------------------------------------------------------

function Stack:ShowSamples()
    local d = db()
    if not (d and self.holder and self:On(d) and DUI.TestPartShown(self.key)) then return end
    local cast, auras = d[self.key .. "Castbar"], d[self.key .. "Auras"]
    for i, b in ipairs(self.buttons) do
        local s = self.SAMPLES[i]
        if s then
            if self.Sampled then self.Sampled(b, true) end
            b.test = s
            ns.Release(b)
            b:Show()
            b:SetAlpha(1)
            UF.ShowSample(b)
            if s.cast and cast and cast.enabled and DUI.TestPartShown("castbars") then
                CB.ShowSample(Stacks.CastOf(b, d, self.key), s.cast)
            end
            if auras and b.auras and ns.Test.ShowsAuras() then Auras.ShowSample(b.auras, b, auras, ns.Test.AURAS) end
        end
    end
end

function Stack:HideSamples()
    for _, b in ipairs(self.buttons) do
        if b.test then
            b.test = nil
            if not UnitExists(b.unitToken) then b:SetAlpha(0) end
            if b.casts then
                CB.HideSample(b.casts.inside)
                CB.HideSample(b.casts.own)
            end
            Auras.HideSample(b.auras)
            UF.UpdateAll(b, true)
            if self.Sampled then self.Sampled(b, false) end
        end
    end
end

-- Forgets the samples before a settings change draws them again.
function Stack:DropSamples()
    for _, b in ipairs(self.buttons) do b.test = nil end
end

-- Go back to watching the real units once out of combat, after test mode.
function Stack:Rewatch()
    local d = db()
    if not (d and self.holder) then return end
    for _, b in ipairs(self.buttons) do
        b:SetAlpha(1)
        ns.SetEnabled(b, self:On(d))
        if self.Settled then self.Settled(b, d) end
        UF.UpdateAll(b, true)
    end
end

-- Every frame of every set, for the passes that redraw them all.
function Stacks.Each(fn)
    for _, S in ipairs(Stacks.list) do
        for _, b in ipairs(S.buttons) do fn(b) end
    end
end
-- Only the shown ones (a set with none costs nothing).
function Stacks.EachShown(fn)
    for _, S in ipairs(Stacks.list) do
        if S.shown > 0 then
            for _, b in ipairs(S.buttons) do
                if b:IsShown() then fn(b) end
            end
        end
    end
end
