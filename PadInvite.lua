-- The group finder's invite that asks for your role, on a controller.
-- The game gives its other confirm boxes to the controller but forgot this one
-- (LFGInvitePopup), so it could only be answered with a mouse. Select goes to
-- it, the D-pad and A pick a role, X accepts and B declines. Like the game's
-- own invites it waits for Select and never takes the D-pad while you run.
--
-- Nothing is hooked on the box. A script of an addon's that runs inside the
-- game's Show or Hide taints what the game does next, and here that's the state
-- all its confirm boxes share. So the invite's event says it opened, and a
-- short timer watches it until it's gone. X and B press the box's own buttons
-- through a secure click for the same reason.
local _, DUI = ...

local L = DUI.L
local Pad = DUI.Pad
local PadInvite = {}
DUI.PadInvite = PadInvite

PadInvite.EVERY = 0.1

local watching, ready = false, false

local function box() return _G.LFGInvitePopup end

local function click(name)
    return function()
        local b = _G[name]
        return b and { type = "click", clickbutton = b } or nil
    end
end

local function setUp(f)
    if ready then return end
    ready = true
    f.padNoDefaults = true
    f.padSecond = true   -- listed next to an open window, it leaves that one the D-pad
    f.padFirst = function()
        local accept = _G.LFGInvitePopupAcceptButton
        if accept and accept:IsEnabled() then return accept end
        for _, b in ipairs(f.RoleButtons or {}) do
            if b:IsShown() and b:IsEnabled() then return b end
        end
    end
    f.padKeys = {
        { key = "X", label = ACCEPT or L["Accept"], secure = click("LFGInvitePopupAcceptButton") },
        { key = "B", label = DECLINE or L["Decline"], secure = click("LFGInvitePopupDeclineButton") },
    }
    Pad.Follow(f, nil, true)
    Pad.HudAdd(f, function() return f:IsShown() end, Pad.HUD_ORDER.invite)
end

local function watch()
    local f = box()
    if not f:IsShown() then
        watching = false
        Pad.Leaving(f)
        Pad.HudChanged()
        return
    end
    Pad.ListBeside(f)
    C_Timer.After(PadInvite.EVERY, watch)
end

-- Starts following the box if it's up and the controller mode is on.
function PadInvite.Check()
    local f = box()
    if watching or not f or not Pad.Features() or not f:IsShown() then return end
    watching = true
    setUp(f)
    Pad.HudChanged()
    watch()
end

-- A frame later: the game shows the box from the same event.
local function soon() C_Timer.After(0, PadInvite.Check) end
DUI.RegisterEvent("PARTY_INVITE_REQUEST", soon)
DUI.On("PadChanged", soon)
