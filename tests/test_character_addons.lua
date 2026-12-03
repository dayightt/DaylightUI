local stub = require("stub")
local CW = require("charworld")

-- Other addons that hang their own pieces off the game's character window.

-- first: run before the slots are lent (an addon loaded earlier than that).
local function load(first)
    local world, made = CW.world(), nil
    local DUI = stub.Load({ character = true, before = function() world(); made = first and first() end })
    local ns = stub.character
    if not next(ns.Slots.frames) then ns.Slots.MakeAll(ns.window.host) end
    if not ns.Slots.lent then ns.Slots.DoLend() end
    return DUI, ns, made
end

local function tick(n)
    for _ = 1, n or 3 do
        stub.RunTimers()
        DaylightUI.Char.Follow.Tick()
    end
end

-- GearQuest Forever (PaperDoll.lua, Popup.lua): at its load it makes its upgrade
-- bar as a child of CharacterFrame and hooks each Character<Slot>Slot's OnClick;
-- a right-click shows the bar beside the slot, only while CharacterFrame and
-- PaperDollFrame are shown. Its own CharacterFrame OnHide hides the bar.
local function gearQuest()
    local popup = CreateFrame("Frame", "GearQuestSlotPopup", CharacterFrame)
    popup:SetFrameStrata("HIGH")
    popup:Hide()
    local bar = CreateFrame("Frame", "GearQuestUpgradeBar", popup)
    for _, key in ipairs({ "Head", "MainHand" }) do
        local slot = _G["Character" .. key .. "Slot"]
        slot:HookScript("OnClick", function(self, button)
            if button ~= "RightButton" then return end
            if not (CharacterFrame:IsShown() and PaperDollFrame:IsShown()) then return end
            bar:ClearAllPoints()
            bar:SetPoint("LEFT", self, "RIGHT", 6, 0)
            popup:Show()
        end)
    end
    CharacterFrame:HookScript("OnHide", function() popup:Hide() end)
    return popup
end

T.test("character: GearQuest's right-click upgrade bar shows over Daylight UI's character window", function()
    local _, ns, popup = load(function() return gearQuest() end)
    T.eq(popup:GetParent(), ns.window, "moved over as the slots are lent")
    ToggleCharacter("PaperDollFrame")
    tick()
    T.truthy(ns.window:IsShown(), "Daylight UI's window is open")
    CharacterHeadSlot:Click("RightButton")
    T.truthy(popup:IsShown(), "GearQuest asked for its bar")
    T.truthy(popup:IsVisible(), "and it can be seen, not left on the hidden game window")
    T.eq(popup:GetFrameStrata(), "HIGH", "above the window")
    -- Closing the window takes the bar with it, and the next opening starts clean.
    ToggleCharacter("PaperDollFrame")
    tick()
    ns.window:Hide()
    T.falsy(popup:IsShown(), "closed with the window")
    ToggleCharacter("PaperDollFrame")
    tick()
    T.falsy(popup:IsVisible(), "not back on its own at the next opening")
    -- The game's own window picked again: the bar goes home with the slots.
    ns.Slots.Return()
    T.eq(popup:GetParent(), CharacterFrame, "back on the game's window")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("character: an addon that makes its bar after the slots were lent is still moved over", function()
    local _, ns = load()
    T.truthy(ns.Slots.lent)
    local popup = gearQuest()   -- made after DoLend
    ToggleCharacter("PaperDollFrame")
    tick()
    CharacterMainHandSlot:Click("RightButton")
    T.truthy(popup:IsVisible(), "seen")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
