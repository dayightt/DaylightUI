-- Daylight UI's look on the rest of the controller HUD: its switch, the change
-- every dressed piece listens to (PadHudChanged), and the one question that
-- offers the controller bars and HUD to a profile from before they existed.

local _, ns = ...
local DUI = DaylightUI
local Pad = DUI.Pad
local L = DUI.L

local PadHud = {}
ns.PadHud = PadHud

PadHud.OFFER_KEY = "padoffer"

local function get(key) return DUI:Get("ActionBars", "padHud." .. key) end

-- In any profile, like the controller bars: a player with a profile of their
-- own for the controller gets the look too.
function PadHud.On()
    return Pad.On() == true and get("enabled") ~= false
end

-- The same question for modules that can't see the action bars' files (the
-- Skins' legend). With the action bars off nothing of theirs is dressed.
function Pad.HudOn()
    local mod = DUI:GetModule("ActionBars")
    if not (mod and mod.enabled) then return false end
    return PadHud.On()
end

local function changed() DUI.Fire("PadHudChanged") end

DUI.On("PadChanged", changed)
DUI.On("SettingChanged", function(scope, path)
    if scope ~= "ActionBars" or type(path) ~= "string" or not string.find(path, "^padHud%.") then return end
    changed()
end)

-- The offer. Closing the question without an answer changes nothing, so it
-- comes back at the next login; a mouse player keeps the mark until they log
-- in with the controller.
local asked = false

local function offer()
    if asked or Pad.On() ~= true or DUI:Get("ActionBars", "padOffer") ~= true then return end
    -- What's new asks the same thing: one question, not two.
    if DUI.Welcome.AsksPad() then return end
    asked = true
    DUI.Widgets.Ask({
        key = PadHud.OFFER_KEY,
        text = string.format(L["Daylight UI has new controller bars and a new controller HUD: the menu wheel, spell wheels, button legend, swing ring, page marks and loot rolls in its own look. Use them? You can change this any time in /dui › %s."],
            DUI.Options.Where("ActionBars.controller") or L["Controller"]),
        yes = L["Use them"],
        no = L["Keep the game's"],
        onYes = function()
            DUI:Set("ActionBars", "padOffer", nil)
            DUI:Set("ActionBars", "padBars.enabled", true)
            DUI:Set("ActionBars", "padHud.enabled", true)
        end,
        onNo = function() DUI:Set("ActionBars", "padOffer", nil) end,
        onClose = function() end,
    })
end

-- Never in a fight: it waits for the fight to end.
function PadHud.Offer()
    DUI.AfterCombat(function() DUI.SafeCall(offer) end, "padhud:offer")
end

DUI.RegisterEvent("PLAYER_ENTERING_WORLD", PadHud.Offer)
DUI.On("PadChanged", PadHud.Offer)

local Style, Motion = DUI.Style, DUI.Motion

-- The swing ring. The game's own animations still turn the spinner tips once
-- per swing; only the art changes. Lua in the game never rewrites these
-- textures' art or color, so a swapped picture and a tint hold. The fill and
-- glow have their alpha driven by those animations, so they are emptied of
-- art rather than faded, and each keeps its own atlas name to put back.
PadHud.COMET = DUI.MEDIA .. "ui-swing-comet.png"
PadHud.RING_ART = {
    LoadBarBG = "gamepad-press&hold-loadBar-BG",
    LoadBarGlow = "gamepad-press&hold-loadBar-glw-BG",
    LeftSideLoadBarGlow = "gamepad-press&hold-loadBar-glw-BG",
    RightSideLoadBarGlow = "gamepad-press&hold-loadBar-glw-BG",
    LoadBar = "gamepad-press&hold-loadBar",
    LeftSideLoadBar = "gamepad-press&hold-loadBar",
    RightSideLoadBar = "gamepad-press&hold-loadBar",
}
-- The comet's head sits at the top of its image, where the game's tip art sits
-- before it turns. The two half tips start half a turn round, at the bottom,
-- and the right one is the game's mirrored copy, so the comet is mirrored there
-- too and its tail still trails behind the head.
PadHud.TIPS = {
    SpinnerTip = { coords = { 0, 1, 0, 1 }, turn = 0 },
    LeftSideSpinnerTip = { coords = { 0, 1, 0, 1 }, turn = math.pi },
    RightSideSpinnerTip = { coords = { 1, 0, 0, 1 }, turn = math.pi },
}
PadHud.TIP_ART = "gamepad-press&hold-spinnerTip"

local ringSaved = {}    -- texture -> what it wore before Daylight UI dressed it

local function texOf(timer, key)
    local tex = timer[key]
    return type(tex) == "table" and tex.SetTexture and tex or nil
end

local function swingTimer()
    local ret = _G.GamepadReticle
    local timer = type(ret) == "table" and ret.SwingTimer
    return type(timer) == "table" and timer or nil
end

local function atlasOf(tex, fallback)
    local a = tex.GetAtlas and tex:GetAtlas()
    return type(a) == "string" and a ~= "" and a or fallback
end

local function dressRing(timer)
    for key, art in pairs(PadHud.RING_ART) do
        local tex = texOf(timer, key)
        if tex then
            if not ringSaved[tex] then ringSaved[tex] = { atlas = atlasOf(tex, art) } end
            tex:SetTexture(nil)
        end
    end
    local r, g, b = Style.Accent()
    for key, tip in pairs(PadHud.TIPS) do
        local tex = texOf(timer, key)
        if tex then
            local saved = ringSaved[tex]
            if not saved then
                saved = { atlas = atlasOf(tex, PadHud.TIP_ART), coords = { tex:GetTexCoord() },
                          rotation = tex.GetRotation and tex:GetRotation() or nil,
                          color = { tex:GetVertexColor() } }
                ringSaved[tex] = saved
            end
            tex:SetTexture(PadHud.COMET)
            -- The game's tip came from a sheet, and a new file keeps the old
            -- corners, so the whole image is asked for again. The half turn is
            -- set after, in case the corners carried the game's.
            local c = tip.coords
            tex:SetTexCoord(c[1], c[2], c[3], c[4])
            if tex.SetRotation then tex:SetRotation(tip.turn) end
            tex:SetVertexColor(r, g, b)
        end
    end
end

local function restoreRing(timer)
    for key in pairs(PadHud.RING_ART) do
        local tex = texOf(timer, key)
        local saved = tex and ringSaved[tex]
        if saved then
            tex:SetAtlas(saved.atlas)
            ringSaved[tex] = nil
        end
    end
    for key in pairs(PadHud.TIPS) do
        local tex = texOf(timer, key)
        local saved = tex and ringSaved[tex]
        if saved then
            tex:SetAtlas(saved.atlas)
            tex:SetTexCoord(unpack(saved.coords))
            if saved.rotation and tex.SetRotation then tex:SetRotation(saved.rotation) end
            tex:SetVertexColor(unpack(saved.color))
            ringSaved[tex] = nil
        end
    end
end

-- The ring in Daylight UI's look while the HUD switch is on, the game's own
-- art back at once when it's off. The ring's size, spot, showing and fading
-- stay the game's.
function PadHud.Reticle()
    local timer = swingTimer()
    if not timer then return end
    if PadHud.On() then dressRing(timer) else restoreRing(timer) end
end

-- The bar page marks (LB+RB), as pips: one per slot the game shows, the
-- current page a wide pill in the accent, a page with nothing on it dim.
-- The game's own trackers: the main bar's, and the Edit Action Bar's, which
-- always shows while that window is open.
PadHud.TRACKER_OWNERS = { "GamepadMainActionBarFrame", "GamepadActionBarEditFrame" }
-- The game's slot states (PageUnit.lua PageSlotState).
PadHud.ACTIVE, PadHud.EMPTY, PadHud.DISABLED = 1, 2, 3
PadHud.PIP = { size = 6, wide = 24, gap = 5, rest = 0.45, off = 0.25 }
PadHud.PILL = DUI.MEDIA .. "ui-pill.png"
-- A gap this long between two looks means the marks were put away and came
-- back: what changed meanwhile is shown at once, not eased.
PadHud.FRESH = 0.2
-- The game's pieces in each slot. It only shows and hides them and tints the
-- special page's letter, never their alpha, so an alpha of 0 holds.
PadHud.SLOT_ART = { "NormalTexture", "SelectedTexture", "DisabledTexture", "Background", "ActiveHighlight", "text" }

local marks = {}        -- tracker -> { holder, pips = {}, saved = { [region] = alpha } }
local hudOn = false

local function trackerOf(owner)
    local f = _G[owner]
    local unit = type(f) == "table" and f.PageUnit
    local tr = type(unit) == "table" and unit.PageTracker
    return type(tr) == "table" and type(tr.slots) == "table" and tr or nil
end

-- Reads only: the game's own state for a slot, or nil for one it doesn't show.
function PadHud.PageState(slot)
    if not (type(slot) == "table" and slot.IsShown and slot:IsShown()) then return nil end
    local s = slot.currentState
    if s == PadHud.ACTIVE or s == PadHud.DISABLED then return s end
    return PadHud.EMPTY
end

local function paintPip(p, state)
    local tex, P = p.tex, PadHud.PIP
    if state == PadHud.ACTIVE then
        Style.PaintAccent(tex, 1)
        return
    end
    -- A plain color replaces the accent sweep a pip wore as the current page.
    local c = state == PadHud.DISABLED and Style.INK.OFF or Style.INK.LABEL
    tex:SetVertexColor(c[1], c[2], c[3], state == PadHud.DISABLED and P.off or P.rest)
end

-- The row centered on the tracker, from each shown pip's width as it is now.
local function layout(m)
    local P = PadHud.PIP
    local total, n = 0, 0
    for _, p in ipairs(m.pips) do
        if p.state then total, n = total + p.w, n + 1 end
    end
    if n == 0 then return end
    local x = -(total + P.gap * (n - 1)) / 2
    for _, p in ipairs(m.pips) do
        if p.state then
            p.tex:SetSize(p.w, P.size)
            p.tex:ClearAllPoints()
            p.tex:SetPoint("LEFT", m.holder, "CENTER", x, 0)
            x = x + p.w + P.gap
        end
    end
end

-- One look at the game's slots. A pip whose page became the current one, or
-- stopped being it, eases its width; colors and showing change at once.
function PadHud.ReadPages(tracker, fresh)
    local m = marks[tracker]
    if not m then return end
    local P = PadHud.PIP
    local moved = false
    for i, slot in ipairs(tracker.slots) do
        local p = m.pips[i]
        local state = p and PadHud.PageState(slot)
        if p and state ~= p.state then
            local was = p.state
            p.state = state
            moved = true
            if state then
                paintPip(p, state)
                p.tex:Show()
                local goal = state == PadHud.ACTIVE and P.wide or P.size
                if fresh or not was or p.w == goal then
                    Motion.Tween(p, goal, goal, 0, function(v) p.w = v end)
                else
                    Motion.Tween(p, p.w, goal, Motion.FAST, function(v)
                        p.w = v
                        layout(m)
                    end)
                end
            else
                Motion.Tween(p, p.w, p.w, 0)
                p.tex:Hide()
            end
        end
    end
    if moved then layout(m) end
end

local function look(holder)
    local m = holder.marks
    local now = GetTime()
    local fresh = not m.last or now - m.last > PadHud.FRESH
    m.last = now
    PadHud.ReadPages(m.tracker, fresh)
end
local function lookSafe(self) DUI.SafeCall(look, self) end

local function buildMarks(tracker)
    local m = { tracker = tracker, pips = {}, saved = {} }
    -- A plain Daylight UI frame inside the tracker, so it shows only while the game
    -- shows the marks. Its OnUpdate is the only script, and runs only then.
    local holder = CreateFrame("Frame", nil, tracker)
    holder:SetAllPoints(tracker)
    holder.marks = m
    m.holder = holder
    for i = 1, #tracker.slots do
        local tex = holder:CreateTexture(nil, "ARTWORK")
        tex:SetTexture(PadHud.PILL)
        tex:Hide()
        m.pips[i] = { tex = tex, w = PadHud.PIP.size }
    end
    holder:SetScript("OnUpdate", lookSafe)
    marks[tracker] = m
    return m
end

local function hush(m, on)
    for _, slot in ipairs(m.tracker.slots) do
        for _, key in ipairs(PadHud.SLOT_ART) do
            local r = slot[key]
            if type(r) == "table" and r.SetAlpha then
                if on then
                    if m.saved[r] == nil then m.saved[r] = r:GetAlpha() end
                    r:SetAlpha(0)
                elseif m.saved[r] ~= nil then
                    r:SetAlpha(m.saved[r])
                    m.saved[r] = nil
                end
            end
        end
    end
end

-- The pips on every tracker the game has made, or the game's numbers back.
function PadHud.Marks()
    local on = PadHud.On()
    for _, owner in ipairs(PadHud.TRACKER_OWNERS) do
        local tracker = trackerOf(owner)
        local m = tracker and marks[tracker]
        if tracker and on then
            m = m or buildMarks(tracker)
            hush(m, true)
            m.last = nil
            m.holder:Show()
        elseif m then
            hush(m, false)
            m.holder:Hide()
        end
    end
end

-- Daylight UI's own state of one tracker's pips, for tests and the picture tool.
function PadHud.Pips(tracker) return marks[tracker] end

local function repaintMarks()
    for _, m in pairs(marks) do
        for _, p in ipairs(m.pips) do
            if p.state then paintPip(p, p.state) end
        end
    end
end

local function apply()
    local on = PadHud.On()
    -- Nothing to put back for a player who never had it on.
    if not on and not hudOn then return end
    hudOn = on
    DUI.SafeCall(PadHud.Reticle)
    DUI.SafeCall(PadHud.Marks)
end
PadHud.Apply = apply

DUI.On("PadHudChanged", apply)
DUI.On("Login", apply)
DUI.RegisterEvent("PLAYER_ENTERING_WORLD", apply)
-- The accent is read when painting: a General change paints it again.
DUI.On("StyleChanged", function()
    if not PadHud.On() then return end
    local timer = swingTimer()
    if timer then
        local r, g, b = Style.Accent()
        for key in pairs(PadHud.TIPS) do
            local tex = texOf(timer, key)
            if tex and ringSaved[tex] then tex:SetVertexColor(r, g, b) end
        end
    end
    repaintMarks()
end)
