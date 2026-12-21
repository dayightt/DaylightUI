-- Mouse clicks and drags on Daylight UI's controller bars. The pictures in
-- PadBars.lua move in a fight, so they can't be real buttons. An unseen secure
-- button lies over each one where it rests, and passes a click on to the game's
-- button it stands for. The game's own buttons can sit somewhere else entirely:
-- they stay where the game puts them when a set is moved.

local _, ns = ...
local DUI = DaylightUI

local PadClicks = {}
ns.PadClicks = PadClicks

PadClicks.LIFT = 10         -- frame levels over the picture

-- Finds the game's button a click goes to: a bar that has taken the set's place
-- when one shows, else the set itself (always the last one).
local FIND = [[
    local b
    for i = 1, self:GetAttribute("dui-bars") or 0 do
        local bar = self:GetFrameRef("bar" .. i)
        if bar and bar:IsShown() then
            b = self:GetFrameRef("button" .. i)
            break
        end
    end
]]
-- The same down and up a controller press sends, so the game's button does all it
-- does for one (a flyout, Jump, a target). With something on the mouse the click
-- puts it down instead (PadClicks.Put).
PadClicks.ON_CLICK = FIND .. [[
    local name = b and b:GetName()
    if name and not self:GetAttribute("dui-put") then
        local press = "/click " .. name .. " " .. button
        self:SetAttribute("macrotext", press .. " 1\n" .. press .. " 0")
    else
        self:SetAttribute("macrotext", "")
    end
]]
-- Locked bars need the pick-up key, as the game's do. A button with no slot has ID 0.
PadClicks.ON_DRAG = [[
    if self:GetAttribute("dui-locked") and not IsModifiedClick("PICKUPACTION") then return false end
]] .. FIND .. [[
    local slot = b and b:GetID() or 0
    if slot ~= 0 then return "action", slot end
    return false
]]
PadClicks.ON_DROP = FIND .. [[
    local slot = b and b:GetID() or 0
    if slot ~= 0 then return "action", slot end
    return false
]]

local holder
local clickers = {}         -- set -> index -> button
local wired = {}            -- button -> the game's bars it was last tied to

function PadClicks.Button(set, i) return clickers[set] and clickers[set][i] end

local function locked()
    return Settings and Settings.GetValue and Settings.GetValue("lockActionBars") == true
end

local function make(set, i)
    local f = ns.PadBars.Copy(set, i)
    local b = CreateFrame("Button", nil, holder, "SecureActionButtonTemplate")
    b:SetFrameStrata(f:GetFrameStrata())
    b:SetFrameLevel(f:GetFrameLevel() + PadClicks.LIFT)
    b:SetAttribute("type", "macro")
    b:SetAttribute("useOnKeyDown", false)
    b:RegisterForClicks("AnyUp")
    b:RegisterForDrag("LeftButton", "RightButton")
    -- The mouse is over the unseen button now, so the picture hears of it from here.
    b:SetScript("OnEnter", function() ns.PadBars.Enter(f) end)
    b:SetScript("OnLeave", function() ns.PadBars.Leave(f) end)
    b:SetScript("OnMouseDown", function() ns.PadBars.Press(f, true) end)
    b:SetScript("OnMouseUp", function() ns.PadBars.Press(f, false) end)
    b:SetScript("OnHide", function() ns.PadBars.Press(f, false) end)
    b:SetScript("PreClick", function(self)
        if InCombatLockdown() then return end
        self:SetAttribute("dui-put", type((GetCursorInfo())) ~= "nil" and f:GetAttribute("action") ~= nil or nil)
    end)
    b:SetScript("PostClick", function(self)
        if InCombatLockdown() or not self:GetAttribute("dui-put") then return end
        self:SetAttribute("dui-put", nil)
        PlaceAction(f:GetAttribute("action"))
    end)
    b:SetScript("OnDragStart", function() end)
    b:SetScript("OnReceiveDrag", function() end)
    SecureHandlerWrapScript(b, "OnClick", holder, PadClicks.ON_CLICK)
    SecureHandlerWrapScript(b, "OnDragStart", holder, PadClicks.ON_DRAG)
    SecureHandlerWrapScript(b, "OnReceiveDrag", holder, PadClicks.ON_DROP)
    return b
end

-- Ties a button to every bar the game can show in its set's spot.
local function wire(b, bars, i)
    local was, same = wired[b], true
    for n = 1, math.max(#bars, was and #was or 0) do
        if not was or was[n] ~= bars[n] then same = false end
    end
    if same then return end
    wired[b] = bars
    for n, bar in ipairs(bars) do
        SecureHandlerSetFrameRef(b, "bar" .. n, bar)
        SecureHandlerSetFrameRef(b, "button" .. n, bar.actionButtons[i])
    end
    b:SetAttribute("dui-bars", #bars)
end

-- Every button over its picture's resting spot. A held set grows and pulls apart
-- for as long as its trigger is down; its buttons stay put for that.
local function place()
    local PadBars = ns.PadBars
    if not PadBars.On() then
        if holder then holder:Hide() end
        return
    end
    if not holder then
        holder = CreateFrame("Frame", "DaylightUIPadClicks", UIParent, "SecureHandlerBaseTemplate")
        holder:SetAllPoints(UIParent)
        for _, set in ipairs(PadBars.SETS) do
            clickers[set] = {}
            for i = 1, DUI.Pad.BAR_SIZE do clickers[set][i] = make(set, i) end
        end
    end
    local lock = locked()
    for _, set in ipairs(PadBars.SETS) do
        local frame, bars = PadBars.Set(set), PadBars.BarsAt(set)
        local cx, cy = frame:GetCenter()
        local k = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
        local shows = type(cx) == "number" and #bars > 0 and PadBars.Opt(set, "visible") == "always"
        for i, b in ipairs(clickers[set]) do
            local x, y, size, alpha = PadBars.Goal(set, i, "top")
            wire(b, bars, i)
            b:SetAttribute("dui-locked", lock)
            if shows then
                b:SetSize(size * k, size * k)
                b:ClearAllPoints()
                b:SetPoint("CENTER", UIParent, "BOTTOMLEFT", (cx + x) * k, (cy + y) * k)
            end
            b:SetShown(shows and alpha > 0)
        end
    end
    holder:Show()
end

function PadClicks.Refresh() DUI.AfterCombat(place, "padbars:clicks") end

PadClicks.Soon = DUI.Soon(PadClicks.Refresh)

DUI.On("MoverApplied", function(key)
    for _, mover in pairs(ns.PadBars.MOVERS) do
        if key == mover and holder then return PadClicks.Soon() end
    end
end)
DUI.RegisterEvent("CVAR_UPDATE", function(_, name)
    if name == "lockActionBars" and holder then PadClicks.Soon() end
end)
