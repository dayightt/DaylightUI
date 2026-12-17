-- A player holding a controller, for tests of one window: the game's controller
-- mode is on, one stop has the D-pad, and A does what it does in the client.
--
--   local pad = require("padhand").On()   -- before the window opens
--   pad.At(button)                        -- the D-pad moves onto a stop
--   pad.A()  pad.Press("PADRSHOULDER")    -- its buttons
--
-- The next stub.Load puts the mouse back by itself.

local stub = require("stub")

local PadHand = {}

-- The game's manager (Blizzard_GamepadMode, FrameControlsManager): the window
-- shown last has the D-pad, and the one before gets it back.
local function manager()
    local m = { shownFrames = {} }
    function m:GetActiveFrame() return self.focused end
    function m:Focus(frame)
        if self.focused == frame then return end
        local old = self.focused
        self.focused = frame
        if old and old.UnfocusGamepad then old:UnfocusGamepad() end
        if frame and frame.FocusGamepad then frame:FocusGamepad() end
    end
    function m:FrameShown(frame, _, focus)
        table.insert(self.shownFrames, frame)
        if focus ~= false or not self.focused then self:Focus(frame) end
    end
    function m:FrameHidden(frame)
        for i, f in ipairs(self.shownFrames) do
            if f == frame then table.remove(self.shownFrames, i); break end
        end
        if self.focused == frame then self:Focus(self.shownFrames[#self.shownFrames]) end
    end
    -- Menus (HandlePopupShown, HandlePopupHide).
    function m:HandlePopupShown(frame) self:FrameShown(frame) end
    function m:HandlePopupHide(frame) self:FrameHidden(frame) end
    return m
end

function PadHand.On()
    local pad = { manager = manager() }
    _G.GamepadMode = { FrameControlsManager = pad.manager }
    _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    _G.SmartNavigation = { RefreshButtonGroups = function() end, GetCurrentButton = function() return pad.at end,
        SetTargetButtonForFrame = function() end, SelectTopLeftButton = function() end }
    -- The game's marks (Utility.lua): plain fields the D-pad reads.
    _G.SmartNavigation_MarkFrameIgnored = function(f) f.smartNavigationIgnored = true end
    _G.SmartNavigation_ClearIgnoreStatus = function(f) f.smartNavigationIgnored = nil end
    _G.SmartNavigation_MarkFrameFocusable = function(f) f.smartNavigationCanFocus = true end
    stub.onReset[#stub.onReset + 1] = function() pad.Off() end

    function pad.Off()
        _G.GamepadMode, _G.InputUtil, _G.SmartNavigation, _G.SmartNavigation_MarkFrameFocusable = nil, nil, nil, nil
        _G.SmartNavigation_MarkFrameIgnored, _G.SmartNavigation_ClearIgnoreStatus = nil, nil
    end

    -- Selecting a stop runs its OnEnter, leaving it its OnLeave (SmartNavigation.lua).
    -- The fake game has no screen rects, so the stop is given one.
    function pad.At(b)
        local was = pad.at
        pad.at = b
        if was and was ~= b then
            local leave = was:GetScript("OnLeave")
            if leave then leave(was) end
            if was.OnSmartNavDeselect then was:OnSmartNavDeselect() end
        end
        if b then
            b.GetLeft, b.GetBottom = function() return 600 end, function() return 400 end
            b.GetWidth, b.GetHeight = function() return 80 end, function() return 20 end
            local enter = b:GetScript("OnEnter")
            if enter then enter(b) end
            if b.OnSmartNavSelect then b:OnSmartNavSelect() end
        end
        stub.RunTimers()
        stub.RunTimers()
    end

    -- A key bound to a secure button runs its action, and that of the secure
    -- button it clicks in turn. The fake game's Click alone runs only OnClick.
    function pad.Press(key)
        local o = stub.overrides[key]
        local b = o and o.click and _G[o.click]
        if not (b and o.click:find(DaylightUI.Pad.SECURE_BUTTON, 1, true)) then return stub.Key(stub.PressKey, key) end
        local under = b:GetAttribute("clickbutton")
        if under and (under:GetAttribute("type") or under:GetAttribute("type1")) then
            under.Click = function(self, button) stub.SecureClick(self, button, false) end
        end
        stub.Key(stub.SecureClick, b, o.button or "LeftButton", false)
    end

    -- A: Daylight UI's own action for the stop when it bound one, else the
    -- game's, which clicks the stop itself.
    function pad.A()
        if stub.overrides.PAD1 then return pad.Press("PAD1") end
        local b = pad.at
        if b.OnSmartNavClick then return b:OnSmartNavClick() end
        stub.Key(function() b:Click() end)
    end
    return pad
end

return PadHand
