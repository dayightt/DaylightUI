-- Your interrupt, for any cast bar that shows when it's ready: which spell it is
-- (by class, rank and stance), whether it's ready, and a thin mark on a cast bar
-- where it comes off cooldown.
--
-- In combat a cooldown's start and length are secret, so the mark is never
-- computed in Lua. A hidden StatusBar spans the cast bar, its range the cast's
-- start and end times and its value the time the interrupt is ready (all whole
-- values the client accepts secret); the mark sits on that fill's edge. It's
-- clipped to the part of the cast still to come, so it hides by itself once the
-- cast passes it (the interrupt is ready then), and when the cooldown outlasts
-- the cast (the fill is full and the mark falls just past the bar's end).
-- isActive and isOnGCD stay plain, so "ready now" is a plain answer.

local _, DUI = ...

local Interrupt = {}
DUI.Interrupt = Interrupt

-- Each class's interrupts in this client: groups of ranks, low to high (the last
-- one you know counts; ranks share a cooldown). stances = the warrior stance
-- indexes it works in, forms = the druid form ids. Felhunter's Spell Lock is a pet
-- spell (its ranks come from demon tomes). Every rank is in this client's trainer
-- and tome lists. Silence and Feral Charge are talents, so they're in neither:
-- their ids and Feral Charge's forms come from other addons written for this
-- client and haven't been confirmed in game.
Interrupt.SPELLS = {
    WARRIOR = {
        { 72, 1671, 1672, stances = { 1, 2 } }, -- Shield Bash: battle, defensive
        { 6552, 6554, stances = { 3 } }, -- Pummel: berserker
    },
    ROGUE = { { 1766, 1767, 1768, 1769 } }, -- Kick
    MAGE = { { 2139 } }, -- Counterspell
    SHAMAN = { { 8042, 8044, 8045, 8046, 10412, 10413, 10414 } }, -- Earth Shock
    PRIEST = { { 15487 } }, -- Silence
    WARLOCK = { { 19244, 19647, pet = true } }, -- Spell Lock
    DRUID = { { 16979, forms = { 5, 8 } } }, -- Feral Charge: bear, dire bear
}
-- Retail's have no ranks. A group lists spells that stand in for each other.
-- Skull Bash works in cat and bear form, Solar Beam in any but those two.
if DUI.IS_RETAIL then
    Interrupt.SPELLS = {
        WARRIOR = { { 6552 } }, -- Pummel
        PALADIN = { { 96231 } }, -- Rebuke
        HUNTER = { { 147362, 187707 } }, -- Counter Shot, Muzzle
        ROGUE = { { 1766 } }, -- Kick
        PRIEST = { { 15487 } }, -- Silence
        DEATHKNIGHT = { { 47528 } }, -- Mind Freeze
        SHAMAN = { { 57994 } }, -- Wind Shear
        MAGE = { { 2139 } }, -- Counterspell
        WARLOCK = { { 89766, 19647, pet = true } }, -- Axe Toss (Felguard), Spell Lock (Felhunter)
        MONK = { { 116705 } }, -- Spear Hand Strike
        DRUID = { { 106839, forms = { 1, 5 } }, { 78675 } }, -- Skull Bash, Solar Beam
        DEMONHUNTER = { { 183752 } }, -- Disrupt
        EVOKER = { { 351338 } }, -- Quell
    }
end
Interrupt.MARK_PX = 3 -- the mark's width

local isSecret = DUI.IsSecret

local function known(id, pet)
    local book = C_SpellBook
    if type(book) ~= "table" or type(book.IsSpellKnown) ~= "function" then return false end
    local bank = pet and Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet or nil
    local ok, yes = pcall(book.IsSpellKnown, id, bank)
    return ok and yes == true
end

local function has(list, v)
    for _, x in ipairs(list) do
        if x == v then return true end
    end
    return false
end

-- Whether the group works in your stance or form right now (a missing answer counts
-- as yes).
local function usableNow(group)
    if group.stances and type(GetShapeshiftForm) == "function" then
        local ok, form = pcall(GetShapeshiftForm)
        if ok and type(form) == "number" and not isSecret(form) then return has(group.stances, form) end
    end
    if group.forms and type(GetShapeshiftFormID) == "function" then
        local ok, form = pcall(GetShapeshiftFormID)
        if ok and not isSecret(form) then return type(form) == "number" and has(group.forms, form) end
    end
    return true
end

local spell, looked = nil, false

local function find()
    local _, class = UnitClass("player")
    local groups = type(class) == "string" and not isSecret(class) and Interrupt.SPELLS[class]
    if not groups then return nil end
    -- Usable in this stance first, then any you know (shown as on cooldown would be
    -- wrong, so a stance-locked one only counts while it can be cast).
    for _, group in ipairs(groups) do
        if usableNow(group) then
            for i = #group, 1, -1 do
                if known(group[i], group.pet) then return group[i] end
            end
        end
    end
    return nil
end

-- Your interrupt's spell id right now (known, and castable in your stance or
-- form), or nil.
function Interrupt.Spell()
    if not looked then
        looked = true
        spell = find()
    end
    return spell
end

-- true: ready now (or only the global cooldown runs). false: on its cooldown.
-- nil: no interrupt, or no plain answer.
-- info: the cooldown table, when it could be read.
local function readiness()
    local id = Interrupt.Spell()
    if not id or type(C_Spell) ~= "table" or type(C_Spell.GetSpellCooldown) ~= "function" then return nil end
    local ok, info = pcall(C_Spell.GetSpellCooldown, id)
    if not ok or type(info) ~= "table" then return nil end
    local active, gcd = info.isActive, info.isOnGCD
    if isSecret(active) or isSecret(gcd) then return nil, info end
    if active ~= true or gcd == true then return true, info end
    if info.isEnabled == false then return nil, info end -- on hold: no end time yet
    return false, info
end

function Interrupt.Ready()
    return (readiness())
end

-- The cooldown as the client's duration object while it runs (its times secret in
-- combat), else nil.
function Interrupt.Cooldown()
    if Interrupt.Ready() ~= false then return nil end
    local get = type(C_Spell) == "table" and C_Spell.GetSpellCooldownDuration
    if type(get) ~= "function" then return nil end
    local ok, d = pcall(get, Interrupt.Spell(), true)
    if ok and type(d) ~= "nil" then return d end
    return nil
end

-- What can change the answer: learning a rank, a stance or form, a pet, a
-- cooldown. Listeners redraw on DUI.On("InterruptChanged").
local last -- what the listeners were last told, as a plain key

local function forget()
    looked = false
    last = nil
    DUI.Fire("InterruptChanged")
end
for _, e in ipairs({ "SPELLS_CHANGED", "UPDATE_SHAPESHIFT_FORM", "PLAYER_ENTERING_WORLD" }) do
    DUI.RegisterEvent(e, forget)
end
DUI.RegisterUnitEvent("UNIT_PET", forget, "player")
-- The client sends this on every global cooldown, so tell the listeners only when
-- your interrupt's own state moved. A cooldown whose times are secret can't be
-- compared, so it's always passed on.
local function cooldownKey()
    if not Interrupt.Spell() then return "none" end
    local ready, info = readiness()
    if ready == true then return "ready" end
    if ready == false then
        local start, len = info.startTime, info.duration
        if not isSecret(start) and not isSecret(len) then
            return "cooling:" .. tostring(start) .. ":" .. tostring(len)
        end
    end
    return nil
end
-- A secret cooldown can't be compared, so in a fight every event would be passed
-- on, several a frame in a burst. The first of a frame still goes out at once;
-- the rest of that frame are folded into one more on the next frame.
local toldAt -- GetTime() of the last secret answer passed on
local function tell(key)
    last = key
    if key == nil then toldAt = GetTime() end
    DUI.Fire("InterruptChanged")
end
local tellLater = DUI.Soon(function()
    local key = cooldownKey()
    if key and key == last then return end
    tell(key)
end)
DUI.RegisterEvent("SPELL_UPDATE_COOLDOWN", function()
    local key = cooldownKey()
    if key and key == last then return end
    if key == nil and last == nil and toldAt == GetTime() then return tellLater() end
    tell(key)
end)

-- ---------------------------------------------------------------------
-- The mark on a cast bar
-- ---------------------------------------------------------------------

-- A mark for bar (a cast bar's StatusBar). Hidden until Interrupt.ShowMark.
function Interrupt.NewMark(bar)
    local m = {}
    m.bar = bar
    m.clip = CreateFrame("Frame", nil, bar)
    m.clip:SetClipsChildren(true)
    m.clip:SetFrameLevel(bar:GetFrameLevel() + 2)
    m.probe = CreateFrame("StatusBar", nil, bar)
    m.probe:SetAllPoints(bar)
    m.probe:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    local fill = m.probe:GetStatusBarTexture()
    if fill then fill:SetAlpha(0) end
    m.tick = m.clip:CreateTexture(nil, "OVERLAY")
    m.tick:SetTexture("Interface\\Buttons\\WHITE8x8")
    m.clip:Hide()
    return m
end

-- Where the clip and the tick hang off the cast bar and the probe.
local function layMark(m, rev, probeRev, fill, edge)
    local bar = m.bar
    local fillEdge = rev and "LEFT" or "RIGHT"
    local clip, tick = m.clip, m.tick
    clip:ClearAllPoints()
    clip:SetPoint("TOP", bar, "TOP", 0, 0)
    clip:SetPoint("BOTTOM", bar, "BOTTOM", 0, 0)
    if probeRev then
        clip:SetPoint("LEFT", bar, "LEFT", 0, 0)
        clip:SetPoint("RIGHT", fill, fillEdge, 0, 0)
    else
        clip:SetPoint("LEFT", fill, fillEdge, 0, 0)
        clip:SetPoint("RIGHT", bar, "RIGHT", 0, 0)
    end
    tick:ClearAllPoints()
    tick:SetPoint("TOP", bar, "TOP", 0, 0)
    tick:SetPoint("BOTTOM", bar, "BOTTOM", 0, 0)
    if probeRev then
        tick:SetPoint("RIGHT", edge, "LEFT", 0, 0)
    else
        tick:SetPoint("LEFT", edge, "RIGHT", 0, 0)
    end
end

-- The mark at ready, on a bar spanning start to finish (any of the three may be
-- secret: they only go to the client's setters). channel: the bar drains (shows
-- time left) instead of filling. The part of the cast still to come is the side
-- past the cast fill's moving edge.
function Interrupt.PlaceMark(m, start, finish, ready, channel)
    local bar = m.bar
    local rev = false
    if bar.GetReverseFill then
        local ok, r = pcall(bar.GetReverseFill, bar)
        rev = ok and r == true
    end
    local probeRev = rev ~= (channel == true)
    m.probe:SetReverseFill(probeRev)
    m.probe:SetMinMaxValues(start, finish)
    m.probe:SetValue(ready)
    local edge = m.probe:GetStatusBarTexture()
    local fill = bar:GetStatusBarTexture()
    local tick = m.tick
    -- The anchors only depend on the fill direction and the two fill textures,
    -- and every cooldown event in a fight lands here: lay them out on a change only.
    if m.laidRev ~= rev or m.laidProbeRev ~= probeRev or m.laidFill ~= fill or m.laidEdge ~= edge then
        m.laidRev, m.laidProbeRev, m.laidFill, m.laidEdge = rev, probeRev, fill, edge
        layMark(m, rev, probeRev, fill, edge)
    end
    tick:SetWidth(DUI.Pixel.Px(bar, Interrupt.MARK_PX))
    -- Your interrupt: the accent, read now (it can change any time).
    local r, g, b = DUI.Style.Accent()
    tick:SetVertexColor(r, g, b, 1)
end

local function placeFrom(m, castDuration, cd, channel)
    Interrupt.PlaceMark(m, castDuration:GetStartTime(), castDuration:GetEndTime(), cd:GetEndTime(), channel)
end

-- Shows the mark for a cast (castDuration: the duration object the cast bar runs
-- on) while your interrupt is on cooldown, else hides it. fade: ease in FAST (a
-- cooldown that started mid-cast); a new cast shows it at once.
function Interrupt.ShowMark(m, castDuration, channel, fade)
    local cd = type(castDuration) ~= "nil" and Interrupt.Cooldown() or nil
    if not cd then return Interrupt.HideMark(m) end
    local ok = pcall(placeFrom, m, castDuration, cd, channel)
    if not ok then return Interrupt.HideMark(m) end
    local M = DUI.Motion
    if fade and not m.clip:IsShown() then
        M.AlphaTo(m.clip, 1, M.FAST)
    else
        M.AlphaTo(m.clip, 1, 0)
    end
end

function Interrupt.HideMark(m)
    if m and m.clip:IsShown() then DUI.Motion.AlphaTo(m.clip, 0, 0, true) end
end

-- ---------------------------------------------------------------------
-- A cast bar colored by your interrupt
-- ---------------------------------------------------------------------
--
-- A blue layer over the fill while your interrupt cools down, and on retail a
-- gray one with a small lock when the cast can't be interrupted. Layers, so the
-- fill's own look stays underneath and comes back by itself. "Can't be
-- interrupted" is secret in a fight, so it only goes to setters that take it.
-- Forever's answer to it is wrong for many casts, so it's never shown there.

Interrupt.LOCK_SIZE = 0.72 -- the lock, as a part of the bar's height
Interrupt.LOCK_X = 3       -- in from the bar's left end
Interrupt.LOCK_ROOM = 0.78 -- how far the text at that end moves over, as a part of the height

-- bar: the cast bar's StatusBar. opts.ownGray: the bar draws its own gray for a
-- cast that can't be interrupted, so only the lock is added.
function Interrupt.NewLook(bar, opts)
    return { bar = bar, ownGray = opts and opts.ownGray or nil, on = false, waiting = false }
end

-- The lock and the room for it. over: the frame the bar's texts are on; x, y: how
-- far the text at that end is moved in and up. Returns
-- the texture whose right edge the text at the bar's left end hangs off: at the
-- bar's end with no lock, past the lock with one (a secret answer can't move a
-- text, but it can fill a bar the text is anchored to).
function Interrupt.LayLock(k, over, height, x, y)
    local bar = k.bar
    if not k.icon then
        k.icon = over:CreateTexture(nil, "OVERLAY")
        k.icon:SetTexture(DUI.MEDIA .. "ui-lock.png")
        k.icon:SetAlpha(0)
        k.room = CreateFrame("StatusBar", nil, bar)
        k.room:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
        k.room:GetStatusBarTexture():SetAlpha(0)
        k.room:SetMinMaxValues(0, 1)
        k.room:SetValue(0)
    end
    local size = DUI.Pixel.Snap(bar, height * Interrupt.LOCK_SIZE)
    k.icon:SetSize(size, size)
    k.icon:ClearAllPoints()
    k.icon:SetPoint("LEFT", bar, "LEFT", Interrupt.LOCK_X + (x or 0), y or 0)
    k.room:ClearAllPoints()
    k.room:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
    k.room:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
    k.room:SetWidth(DUI.Pixel.Snap(bar, height * Interrupt.LOCK_ROOM))
    return k.room:GetStatusBarTexture()
end

-- Cut and moving like the fill, in the fill's own texture. The Daylight fill is a
-- colored picture that would show through a tint, so it gets a plain one.
-- Returns the frame it sits on: that is what fades it.
local function layer(k, which, sub, key)
    local Style, G = DUI.Style, DUI.Gradients
    local t, bar = k[which], k.bar
    if not t then
        local gate = Style.FadeGate(bar)
        gate:SetAlpha(0)
        t = gate:CreateTexture(nil, "ARTWORK", nil, sub)
        Style.FollowFill(bar, t)
        Style.SameMasks(t, bar:GetStatusBarTexture())
        k[which], k[which .. "Gate"] = t, gate
    end
    local grain, sweep = Style.BarGrainOf(bar)
    if sweep then t:SetTexture(grain and "Interface\\Buttons\\WHITE8X8" or Style.BAR.fill)
    else t:SetTexture(bar:GetStatusBarTexture():GetTexture()) end
    if k.flat then
        t:SetVertexColor(G.Mid(key))
    else
        t:SetVertexColor(1, 1, 1, 1)
        t:SetGradient(G.Orientation(), G.Colors(key))
    end
    return k[which .. "Gate"]
end

local function showWait(k, on, glide)
    if not (on or k.wait) then return end
    local M = DUI.Motion
    local gate = k.waitGate
    local from = gate and k.waitAlpha or 0
    if on then gate = layer(k, "wait", 1, "CAST_WAIT") end
    local to = on and 1 or 0
    M.Tween(gate, from, to, glide and M.FAST or 0, function(a)
        k.waitAlpha = a
        gate:SetAlpha(a)
    end)
end

-- The empty part of the bar follows the color on it, dimmed. k.back: its texture
-- (nil leaves it alone), k.dim: how dark.
local function paintBack(k, waiting, locked)
    local back, G = k.back, DUI.Gradients
    if not back or not (waiting or type(locked) ~= "nil") then return end
    local r, g, b, a = back:GetVertexColor()
    if isSecret(r) or type(r) ~= "number" then return end
    local dim = k.dim or DUI.Style.BAR_BACK_DIM
    k.was = k.was or {}
    k.was[1], k.was[2], k.was[3], k.was[4] = r, g, b, a or 1
    k.moved = true
    if waiting then
        r, g, b = G.Mid("CAST_WAIT")
        r, g, b = r * dim, g * dim, b * dim
        back:SetVertexColor(r, g, b, a or 1)
    end
    if type(locked) == "nil" then return end
    -- Kept per bar and refilled: this runs on every cast of a fight.
    k.no, k.yes = k.no or CreateColor(1, 1, 1, 1), k.yes or CreateColor(1, 1, 1, 1)
    k.no.r, k.no.g, k.no.b, k.no.a = r, g, b, a or 1
    r, g, b = G.Mid("CAST_SHIELDED")
    k.yes.r, k.yes.g, k.yes.b, k.yes.a = r * dim, g * dim, b * dim, a or 1
    back:SetVertexColorFromBoolean(locked, k.yes, k.no)
end

-- Puts the empty part back as it was before the last PaintLook. Call it before
-- the bar paints itself.
function Interrupt.ResetBack(k)
    if not k.moved then return end
    k.moved = nil
    if k.back then k.back:SetVertexColor(k.was[1], k.was[2], k.was[3], k.was[4]) end
end

-- Lays the colors over a bar that just painted itself. on: the setting, and only
-- for an enemy's cast. locked: the cast's own "can't be interrupted", maybe secret.
-- glide: your cooldown changed mid-cast, so the blue eases in or out.
-- k.sample ("ready" or "wait") stands in for your cooldown in a preview.
function Interrupt.PaintLook(k, on, locked, glide)
    local solid = k.ownGray and not isSecret(locked) and locked == true
    if not DUI.IS_RETAIL or not on or type(locked) == "nil" then locked = nil end
    local waiting = false
    if on then
        if k.sample then waiting = k.sample == "wait" else waiting = Interrupt.Ready() == false end
    end
    k.on, k.waiting = on == true, waiting
    -- A bar already painted in its own "can't be interrupted" color stays in it.
    if solid then waiting = false end
    showWait(k, waiting, glide)
    if type(locked) ~= "nil" and not k.ownGray then
        layer(k, "lock", 2, "CAST_SHIELDED"):SetAlphaFromBoolean(locked, 1, 0)
    elseif k.lock then
        k.lockGate:SetAlpha(0)
    end
    if k.icon then
        if type(locked) == "nil" then
            k.icon:SetAlpha(0)
            k.room:SetValue(0)
        else
            DUI.Palette.Paint(k.icon, "SetVertexColor", DUI.Style.INK.TEXT, 1)
            k.icon:SetAlphaFromBoolean(locked, 1, 0)
            local pick = type(C_CurveUtil) == "table" and C_CurveUtil.EvaluateColorValueFromBoolean
            k.room:SetValue(pick and pick(locked, 1, 0) or 0)
        end
    end
    if k.ownGray then locked = nil end
    paintBack(k, waiting, locked)
end

-- Whether your cooldown changed what this bar should show.
function Interrupt.LookMoved(k, waiting)
    return k.on and k.waiting ~= waiting
end
