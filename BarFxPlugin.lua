-- Bar animations other addons add (me.AddBarMotion in API.lua, "Bar
-- animations of your own" in API.md). The addon draws with a small handle:
-- layers that lie in the fill and wear its masks, loops the client plays at
-- the player's speed, and a flash for hits and heals. The handle holds no way
-- to the bar's value, which the game keeps secret.

local _, DUI = ...
local Style, BarFx, L = DUI.Style, DUI.BarFx, DUI.L

BarFx.PLUGIN_TIP = 4   -- a tip's width in bar heights when the addon names none

local Handle = {}
Handle.__index = Handle
local state = setmetatable({}, { __mode = "k" })   -- handle -> { s, def, layers, tips, loops, flash }

-- Runs one of the addon's functions under its name. One that errors takes the
-- style off every bar: said once, the player's pick is kept.
local function call(def, fn, ...)
    if def.broken or not fn then return end
    if DUI.SafeCallAs(def.owner, fn, ...) then return end
    if def.broken then return end
    def.broken = true
    DUI.Print(string.format(L["%s: its bar animation stopped working, so bars wearing it stand still."], def.owner))
    -- A moment later: this can run in the middle of a walk over the bars.
    C_Timer.After(0, function() BarFx.Rewear(def.key) end)
end

-- Each new layer lies over the one before, from just over the fill (or over
-- Flow's colors) up to where the bar's own marks begin.
local function layer(m, file, blend)
    local p = state[m]
    local bar = p.s.bar
    local from = p.def.flow and BarFx.FILL_SUB + 3 or BarFx.FILL_SUB
    local t = bar:CreateTexture(nil, "ARTWORK", nil, math.min(BarFx.FX_SUB, from + #p.layers + 1))
    -- CLAMP, or the game blends each edge with the far one.
    t:SetTexture(file or BarFx.WHITE, "CLAMP", "CLAMP")
    t:SetBlendMode(blend or "BLEND")
    t:SetShown(p.on == true)
    Style.FollowFill(bar, t)
    p.layers[#p.layers + 1] = t
    return t
end

function Handle:Layer(file, blend)
    local t = layer(self, file, blend)
    Style.SameMasks(t, state[self].s.bar:GetStatusBarTexture())
    return t
end

-- Pinned to the fill's moving end and leaned with it, span bar heights wide.
function Handle:Tip(span, file, blend)
    local p = state[self]
    local t = layer(self, file, blend or "ADD")
    Style.SameMasks(t, p.s.bar:GetStatusBarTexture(), true)
    p.tips[t] = type(span) == "number" and span or BarFx.PLUGIN_TIP
    p.lay(t)
    return t
end

function Handle:Loop()
    local p = state[self]
    local g = p.s.bar:CreateAnimationGroup()
    g:SetLooping("REPEAT")
    p.loops[#p.loops + 1] = g
    p.anim = p.loops[1]
    if p.on then BarFx.PlayLoop(p.s, g, true) end
    return g
end

-- Lights a layer to peak and fades it back to nothing.
function Handle:Flash(tex, peak)
    local flash = state[self].flash
    peak = type(peak) == "number" and math.max(0, math.min(1, peak)) or 1
    flash[tex] = true
    DUI.Motion.Tween(tex, peak, 0, DUI.Motion.SLOW, function(a) tex:SetAlpha(a) end, function() flash[tex] = nil end)
end

local function layTip(p, t)
    local s = p.s
    local h = s.bar:GetHeight()
    local left = BarFx.Leftward(s)
    local side = left and "LEFT" or "RIGHT"
    local _, cut, under = Style.GetFillAngle(s.bar)
    BarFx.Pin(t, s.bar:GetStatusBarTexture(), side, math.max(0.01, h * p.tips[t]))
    BarFx.Lean(t, side, cut or 0, under == true)
    t:SetTexCoord(left and 1 or 0, left and 0 or 1, 0, 1)
end

-- Textures and groups the game stopped while the bar was hidden start again.
-- One hook a bar, whatever it wears.
local hooked = setmetatable({}, { __mode = "k" })
local function hookShow(s)
    if hooked[s.bar] then return end
    hooked[s.bar] = true
    s.bar:HookScript("OnShow", function()
        local p = s.pieces and s.pieces[s.style or ""]
        if p and p.plugin and p.on then
            for _, g in ipairs(p.loops) do BarFx.PlayLoop(s, g, true) end
        end
    end)
end

local function show(s, p, on)
    local over = not p.on or (p.anim ~= nil and not p.anim:IsPlaying())
    p.on = on
    for _, t in ipairs(p.layers) do t:SetShown(on) end
    for _, g in ipairs(p.loops) do
        -- Coming on it starts over; already on (a repaint) it keeps going.
        if on then BarFx.PlayLoop(s, g, over) else g:Stop() end
    end
end

local function clearReaction(_, p)
    for t in pairs(p.flash) do
        DUI.Motion.Tween(t, 0, 0, 0)
        t:SetAlpha(0)
        p.flash[t] = nil
    end
end

-- Adds or updates an addon's style. spec: label, flow, build(m), layout(m),
-- paint(m, lo, hi, strength), react(m, heal, size).
function BarFx.AddPlugin(key, owner, spec)
    local def = { key = key, owner = owner, flow = spec.flow == true, show = show, clearReaction = clearReaction }
    function def.build(s)
        local m = setmetatable({ kind = s.kind }, Handle)
        local p = { plugin = true, m = m, s = s, def = def, layers = {}, tips = {}, loops = {}, flash = {} }
        p.lay = function(t) layTip(p, t) end
        state[m] = p
        hookShow(s)
        local units = Style.BarUnits(s.bar)
        m.width, m.height, m.left = s.bar:GetWidth() / units, s.bar:GetHeight() / units, BarFx.Leftward(s)
        call(def, spec.build, m)
        return p
    end
    function def.layout(s, p, w, h)
        local units = Style.BarUnits(s.bar)
        p.m.width, p.m.height, p.m.left = w / units, h / units, BarFx.Leftward(s)
        for t in pairs(p.tips) do p.lay(t) end
        call(def, spec.layout, p.m)
    end
    function def.paint(s, p, lo, hi, alpha)
        local fill = s.bar:GetStatusBarTexture()
        for _, t in ipairs(p.layers) do Style.SameMasks(t, fill, p.tips[t] ~= nil) end
        -- A fill whose colors are secret lights in the accent.
        hi = BarFx.LightOf(hi)
        call(def, spec.paint, p.m, lo or hi, hi, alpha)
        return not def.broken
    end
    if spec.react then
        function def.kick(_, p, dir, size) call(def, spec.react, p.m, dir > 0, size) end
    end
    BarFx.Add(key, string.format("%s (%s)", spec.label, owner), def)
    BarFx.Rewear(key, true)
end
