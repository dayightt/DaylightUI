local stub = require("stub")

-- A stand-in for the game's FrameControlsManager (FrameShown / FrameHidden).
local function controller(on)
    local m = { calls = {} }
    function m:FrameShown(frame) self.calls[#self.calls + 1] = { "shown", frame } end
    function m:FrameHidden(frame) self.calls[#self.calls + 1] = { "hidden", frame } end
    _G.GamepadMode = { FrameControlsManager = m }
    _G.InputUtil = { IsGamepadUIEnabled = function() return on end }
    return m
end

-- Only this frame's calls, since other windows (the setup guide) open at login.
local function of(m, f)
    local out = {}
    for _, c in ipairs(m.calls) do
        if c[2] == f then out[#out + 1] = c[1] end
    end
    return out
end

local function clear()
    _G.GamepadMode, _G.InputUtil = nil, nil
end

T.test("pad: a window tells the game when it opens and closes", function()
    local DUI = stub.Load()
    local m = controller(true)
    local f = DUI.Win.New({ name = "PadTestWindow", title = "Test" })
    f:Show()
    stub.RunTimers()
    T.eq(#of(m, f), 1); T.eq(of(m, f)[1], "shown")
    f:Hide()
    T.eq(#of(m, f), 2); T.eq(of(m, f)[2], "hidden")
    clear()
end)

T.test("pad: told a frame later, after a game window opening with it", function()
    local DUI = stub.Load()
    local m = controller(true)
    local f = CreateFrame("Frame", nil, UIParent)
    f:Hide()
    DUI.Pad.Follow(f)
    f:Show()
    T.eq(#of(m, f), 0)
    stub.RunTimers()
    T.eq(#of(m, f), 1)
    clear()
end)

T.test("pad: a visible manual HUD frame only takes focus when asked", function()
    local DUI = stub.Load()
    local m = controller(true)
    local f = CreateFrame("Frame", nil, UIParent)
    DUI.Pad.Follow(f, function() DUI.Pad.Leaving(f) end, true)
    stub.RunTimers()
    T.eq(#of(m, f), 0, "visible HUD does not steal focus")
    T.truthy(DUI.Pad.FocusManual(f))
    T.eq(of(m, f)[1], "shown")
    f.SmartNavigationCloseHandler()
    T.eq(of(m, f)[2], "hidden")
    T.truthy(f:IsShown(), "closing focus leaves HUD visible")
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    T.eq(#of(m, f), 2, "end of combat does not reopen HUD focus")
    clear()
end)

T.test("pad: nothing is asked of the game in a fight, it's told after", function()
    local DUI = stub.Load()
    local m = controller(true)
    local f = CreateFrame("Frame", nil, UIParent)
    f:Hide()
    DUI.Pad.Follow(f)
    stub.EnterCombat()
    f:Show()
    stub.RunTimers()
    T.eq(#of(m, f), 0)
    stub.LeaveCombat()
    T.eq(#of(m, f), 1); T.eq(of(m, f)[1], "shown")
    clear()
end)

T.test("pad: open and shut in a fight, the game never hears of it", function()
    local DUI = stub.Load()
    local m = controller(true)
    local f = CreateFrame("Frame", nil, UIParent)
    f:Hide()
    DUI.Pad.Follow(f)
    stub.EnterCombat()
    f:Show()
    stub.RunTimers()
    f:Hide()
    stub.LeaveCombat()
    T.eq(#of(m, f), 0)
    clear()
end)

T.test("pad: B closes through the window's own close", function()
    local DUI = stub.Load()
    controller(true)
    local closed = false
    local f = DUI.Win.New({ name = "PadTestClose", title = "Test", onClose = function() closed = true end })
    T.eq(f.SmartNavigationCloseHandler(f), true)
    T.eq(closed, true)
    clear()
end)

T.test("pad: Motion windows follow too, and B vanishes them", function()
    local DUI = stub.Load()
    local m = controller(true)
    local f = CreateFrame("Frame", nil, UIParent)
    f:Hide()
    DUI.Motion.Window(f)
    f:Show()
    stub.RunTimers()
    T.eq(#of(m, f), 1)
    T.eq(type(f.SmartNavigationCloseHandler), "function")
    clear()
end)

T.test("pad: with the controller UI off, or the game's code missing, nothing happens", function()
    local DUI = stub.Load()
    local m = controller(false)
    local f = DUI.Win.New({ name = "PadTestOff", title = "Test" })
    f:Show()
    stub.RunTimers()
    T.eq(#of(m, f), 0); T.eq(DUI.Pad.On(), false)
    clear()
    f:Hide(); f:Show()
    stub.RunTimers()
    T.eq(DUI.Pad.On(), false)
end)

-- ---------------------------------------------------------------------
-- Game rules these tests rely on, copied from its source:
-- - FrameShown/FrameHidden are refused to addons while the Combat restriction
--   is active (SecureHelper.lua IsSecureOrOutOfCombatRestriction).
-- - A frame left in shownFrames keeps the catcher that blocks the D-pad and
--   face buttons (FrameControlsManager.lua SetFallThroughCatcherActive).
-- - Inside ADDON_RESTRICTION_STATE_CHANGED the client still answers "not active".
-- - FocusGamepad/UnfocusGamepad are called on the frame gaining or losing focus.
-- ---------------------------------------------------------------------
-- The game's FrameShown and FrameHidden end with RefreshFocus, which fires
-- Gamepad.RefreshFrameFocus; tests that need it install EventRegistry (events()).
local function refreshed()
    if _G.EventRegistry and _G.EventRegistry.TriggerEvent then
        _G.EventRegistry:TriggerEvent("Gamepad.RefreshFrameFocus")
    end
end

-- A small EventRegistry: callbacks registered from now on get the game's events.
local function events()
    local cbs = {}
    _G.EventRegistry = {
        RegisterCallback = function(_, event, fn, owner)
            cbs[event] = cbs[event] or {}
            table.insert(cbs[event], { fn, owner })
        end,
        TriggerEvent = function(_, event, ...)
            for _, c in ipairs(cbs[event] or {}) do c[1](c[2], ...) end
        end,
    }
end

local function strict(on)
    local m = { calls = {}, shown = {}, refused = 0 }
    m.shownFrames = m.shown   -- the game's own name for its list
    local function barred()
        if C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Combat) then
            m.refused = m.refused + 1
            return true
        end
    end
    function m:GetActiveFrame() return self.focused end
    function m:Focus(frame)
        if self.focused == frame then return end
        local old = self.focused
        self.focused = frame
        if old and old.UnfocusGamepad then old:UnfocusGamepad() end
        if frame and frame.FocusGamepad then frame:FocusGamepad() end
    end
    function m:FrameShown(frame, isPopup, focus)
        if barred() then return end
        if focus == nil then focus = true end
        self.calls[#self.calls + 1] = { "shown", frame, focus }
        table.insert(self.shown, frame)
        if focus or not self.focused then self:Focus(frame) end
        refreshed()
    end
    -- The game's FrameHidden: with no shown window left to focus, its controller
    -- bindings go back to the core set, and the action bar's listener then calls
    -- SetPreferredGamepadInteractTarget, which is refused when an addon started it.
    m.toCore = 0
    function m:FrameHidden(frame)
        if barred() then return end
        self.calls[#self.calls + 1] = { "hidden", frame }
        local was = #self.shown
        for i, f in ipairs(self.shown) do
            if f == frame then table.remove(self.shown, i); break end
        end
        if #self.shown == was then return false end
        if self.focused == frame then self:Focus(self.shown[1]) end
        local left = false
        for _, f in ipairs(self.shown) do if f:IsShown() then left = true end end
        if not left then self.toCore = self.toCore + 1 end
        refreshed()
    end
    _G.GamepadMode = { FrameControlsManager = m }
    _G.InputUtil = { IsGamepadUIEnabled = function() return on end }
    return m
end

local function clearAll()
    clear()
    _G.SmartNavigation = nil
end

local function has(m, frame)
    for _, f in ipairs(m.shown) do if f == frame then return true end end
    return false
end

-- The setup guide opens at login and registers too, so get it out of the way first.
local function fresh(m)
    stub.RunTimers()
    m:Focus(nil)
    m.shown = {}
    m.shownFrames = m.shown
end

T.test("pad: a fight starting hands the controller back, so a closed window can't block the buttons", function()
    local DUI = stub.Load()
    local m = strict(true)
    local f = DUI.Win.New({ name = "PadTestFight", title = "Test" })
    f:Show()
    stub.RunTimers()
    T.eq(has(m, f), true)
    stub.SetRestriction("Combat", true)
    T.eq(has(m, f), false)      -- told in time, while the game still accepts it
    T.eq(m.refused, 0)
    stub.SetRestriction("Combat", false)
    clearAll()
end)

T.test("pad: a window still open when the fight ends is handed to the D-pad again", function()
    local DUI = stub.Load()
    local m = strict(true)
    local f = DUI.Win.New({ name = "PadTestAfter", title = "Test" })
    f:Show()
    stub.RunTimers()
    stub.SetRestriction("Combat", true)
    stub.EnterCombat()
    stub.SetRestriction("Combat", false)
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(has(m, f), true)
    clearAll()
end)

T.test("pad: a window closed in the fight isn't told again after it", function()
    local DUI = stub.Load()
    local m = strict(true)
    local f = DUI.Win.New({ name = "PadTestGone", title = "Test" })
    f:Show()
    stub.RunTimers()
    stub.SetRestriction("Combat", true)
    stub.EnterCombat()
    f:Hide()
    stub.SetRestriction("Combat", false)
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(has(m, f), false)
    T.eq(m.refused, 0)
    clearAll()
end)

T.test("pad: a game window parked behind ours leaves the game's list, given back it returns", function()
    local DUI = stub.Load()
    local m = strict(true)
    local game = CreateFrame("Frame", "PadParkedGame", UIParent)
    local ours = CreateFrame("Frame", nil, UIParent)
    DUI.Pad.Follow(ours)
    m:FrameShown(game)
    DUI.Pad.Forget(game)
    T.eq(has(m, game), false)
    DUI.Pad.Remember(game)
    T.eq(has(m, game), true)
    clearAll()
end)

-- Opening the character window drops the game's parked one in the same frame,
-- while this one is told a frame later. Dropping it then left the game's list
-- empty, so its bindings went back to the core set from addon code and the
-- game refused SetPreferredGamepadInteractTarget.
T.test("pad: a parked game window waits to leave the list until a window of ours is on it", function()
    local DUI = stub.Load()
    local m = strict(true)
    fresh(m)
    local game = CreateFrame("Frame", "PadParkedAlone", UIParent)
    local ours = CreateFrame("Frame", nil, UIParent)
    ours:Hide()
    DUI.Pad.Follow(ours)
    m:FrameShown(game)
    ours:Show()
    DUI.Pad.Forget(game)
    T.eq(m.toCore, 0, "never empties the game's list")
    T.eq(has(m, game), true, "kept until ours is listed")
    stub.RunTimers()
    T.eq(has(m, game), false, "dropped once ours is listed")
    T.eq(m.focused, ours)
    T.eq(m.toCore, 0)
    clearAll()
end)

T.test("pad: Win.Follow keeps a parked game window listed while it's alone on the list", function()
    local DUI = stub.Load()
    local m = strict(true)
    local game = CreateFrame("Frame", "PadFollowedAlone", UIParent)
    game:Hide()
    local def = DUI.Win.Follow({ key = "padalone", frames = { w = function() return game end } })
    fresh(m)
    game:Show()
    m:FrameShown(game)
    DUI.Win.Followers.Tick()
    T.eq(m.toCore, 0)
    T.eq(has(m, game), true)
    T.truthy(def)
    clearAll()
end)

T.test("pad: a parked game window seen open by Win.Follow is forgotten", function()
    local DUI = stub.Load()
    local m = strict(true)
    local game = CreateFrame("Frame", "PadFollowedGame", UIParent)
    game:Hide()
    local def = DUI.Win.Follow({ key = "padtest", frames = { w = function() return game end } })
    stub.RunTimers()
    T.eq(DUI.Win.Followers.Parked(def, "w"), true)
    game:Show()
    m:FrameShown(game)
    DUI.Win.Followers.Tick()
    T.eq(has(m, game), false)
    clearAll()
end)

T.test("pad: a second window opening with another keeps the focus on the first", function()
    local DUI = stub.Load()
    local m = strict(true)
    fresh(m)
    local first = CreateFrame("Frame", nil, UIParent); first:Hide()
    local bag = CreateFrame("Frame", nil, UIParent); bag:Hide()
    bag.padSecond = true
    DUI.Pad.Follow(first)
    DUI.Pad.Follow(bag)
    first:Show()
    stub.RunTimers()
    bag:Show()
    stub.RunTimers()
    T.eq(m.focused, first)
    T.eq(has(m, bag), true)
    clearAll()
end)

-- The loot window of a clam opened from the bag. The game lists it without a
-- way back (LootFrameMixin:OnShow calls FrameShown, not HandlePopupShown), keeps
-- the controller on the windows for loot from an item, and on its close focuses
-- the first window listed by screen spot (FrameHidden, FocusFrame(self, 1)).
local function lootTry(fromItem)
    local DUI = stub.Load()
    local m = strict(true)
    fresh(m)
    local focus = m.Focus
    function m:Focus(frame) self.focusedFrame = frame; return focus(self, frame) end
    local left = CreateFrame("Frame", nil, UIParent)   -- a window listed left of the bag
    local bag = CreateFrame("Frame", nil, UIParent); bag:Hide()
    local loot = CreateFrame("Frame", "LootFrame", UIParent); loot:Hide()
    bag.padSecond = true
    DUI.Pad.Follow(bag)
    bag:Show()
    stub.RunTimers()
    table.insert(m.shown, 1, left)
    T.eq(m.focused, bag, "the bag has the D-pad")
    -- X opens the clam: the loot window shows and takes the focus.
    stub.FireEvent("LOOT_OPENED", false, fromItem)
    loot:Show()
    m:FrameShown(loot, true)
    T.eq(m.focused, loot)
    -- Everything looted: LOOT_CLOSED, then the window fades and hides.
    stub.FireEvent("LOOT_CLOSED")
    loot:Hide()
    m:FrameHidden(loot)
    stub.RunTimers()
    local got, emptied = m.focused, m.toCore
    _G.LootFrame = nil
    clearAll()
    return got, bag, left, emptied
end

T.test("pad: a clam opened from the bag gives the D-pad back to the bag when its loot window closes", function()
    local got, bag, _, emptied = lootTry(true)
    T.eq(got, bag, "the bag has the D-pad again")
    T.eq(emptied, 0, "and the list never went empty")
    local got2, _, left = lootTry(false)
    T.eq(got2, left, "loot from a corpse is left to the game")
end)

T.test("pad: a second window alone takes the focus", function()
    local DUI = stub.Load()
    local m = strict(true)
    fresh(m)
    local bag = CreateFrame("Frame", nil, UIParent); bag:Hide()
    bag.padSecond = true
    DUI.Pad.Follow(bag)
    bag:Show()
    stub.RunTimers()
    T.eq(m.focused, bag)
    clearAll()
end)

-- A fight ends with the bag (a second window) still open and no other Daylight
-- UI window open. The game can still have one of its own windows active then;
-- the bag takes the focus anyway, so the D-pad reaches it.
T.test("pad: after a fight, a second window still open takes the focus when no other Daylight UI window is open", function()
    local DUI = stub.Load()
    local m = strict(true)
    stub.RunTimers()
    local guide = DUI.InstallerUI.Frame()   -- open since login: close it, so the bag is alone
    if guide then guide:Hide() end
    fresh(m)
    local bag = CreateFrame("Frame", nil, UIParent); bag:Hide()
    bag.padSecond = true
    DUI.Pad.Follow(bag)
    bag:Show()
    stub.RunTimers()
    T.eq(m.focused, bag)
    stub.SetRestriction("Combat", true)
    stub.EnterCombat()
    T.eq(has(m, bag), false, "handed back as the fight starts")
    -- One of the game's own windows is active in the game's list as the fight ends.
    local game = CreateFrame("Frame", nil, UIParent)
    table.insert(m.shown, game)
    m.focused = game
    stub.SetRestriction("Combat", false)
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(has(m, bag), true)
    T.eq(m.focused, bag, "the bag has the focus, not the game's window")
    T.eq(m.refused, 0)
    clearAll()
end)

T.test("pad: after a fight, another Daylight UI window open keeps the focus and the second window is listed", function()
    local DUI = stub.Load()
    local m = strict(true)
    stub.RunTimers()
    local guide = DUI.InstallerUI.Frame()   -- open since login: close it, so only these two count
    if guide then guide:Hide() end
    fresh(m)
    local first = CreateFrame("Frame", nil, UIParent); first:Hide()
    local bag = CreateFrame("Frame", nil, UIParent); bag:Hide()
    bag.padSecond = true
    DUI.Pad.Follow(first)
    DUI.Pad.Follow(bag)
    first:Show()
    stub.RunTimers()
    bag:Show()
    stub.RunTimers()
    T.eq(m.focused, first)
    stub.SetRestriction("Combat", true)
    stub.EnterCombat()
    stub.SetRestriction("Combat", false)
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(has(m, first), true)
    T.eq(has(m, bag), true)
    T.eq(m.focused, first, "the second window doesn't take the focus from the other")
    clearAll()
end)

T.test("pad: a window's own buttons are bound only while it has the focus, and act on the stop", function()
    local DUI = stub.Load()
    fresh(strict(true))
    local f = DUI.Win.New({ name = "PadTestX", title = "Test" })
    local b = CreateFrame("Button", nil, f)
    _G.SmartNavigation = { GetCurrentButton = function() return b end }
    local got
    f.padKeys = { { key = "X", label = "Buy a stack", run = function(at) got = at end } }
    T.eq(stub.overrides.PAD3, nil)
    f:Show()
    stub.RunTimers()
    T.truthy(stub.overrides.PAD3)
    _G[stub.overrides.PAD3.click]:Click()
    T.eq(got, b)
    f:Hide()
    T.eq(stub.overrides.PAD3, nil)
    clearAll()
end)

T.test("pad: a window with no buttons of its own leaves X and Y to the game", function()
    local DUI = stub.Load()
    strict(true)
    local f = DUI.Win.New({ name = "PadTestNoX", title = "Test" })
    f:Show()
    stub.RunTimers()
    T.eq(stub.overrides.PAD3, nil)
    T.eq(stub.overrides.PAD4, nil)
    clearAll()
end)

T.test("pad: a button that can't act on this stop hides and does nothing", function()
    local DUI = stub.Load()
    fresh(strict(true))
    local f = DUI.Win.New({ name = "PadTestWhen", title = "Test" })
    local b = CreateFrame("Button", nil, f)
    _G.SmartNavigation = { GetCurrentButton = function() return b end }
    local ran = false
    f.padKeys = { { key = "Y", label = "Options", when = function() return false end, run = function() ran = true end } }
    f:Show()
    stub.RunTimers()
    _G[stub.overrides.PAD4.click]:Click()
    T.falsy(ran)
    for _, row in ipairs(DUI.Pad.HintList(f)) do T.truthy(row[2] ~= "Options") end
    clearAll()
end)

T.test("pad: the fight clears the window's buttons, so they're the action buttons again", function()
    local DUI = stub.Load()
    fresh(strict(true))
    local f = DUI.Win.New({ name = "PadTestXFight", title = "Test" })
    f.padKeys = { { key = "X", label = "Open all", run = function() end } }
    f:Show()
    stub.RunTimers()
    T.truthy(stub.overrides.PAD3)
    stub.SetRestriction("Combat", true)
    T.eq(stub.overrides.PAD3, nil)
    stub.SetRestriction("Combat", false)
    clearAll()
end)

T.test("pad: LB and RB step through a window's tabs, around the ends", function()
    local DUI = stub.Load()
    strict(true)
    local picked = {}
    local f = DUI.Win.New({ name = "PadTestTabs", title = "Test" })
    DUI.Win.Tabs(f, { { id = "a", text = "A" }, { id = "b", text = "B" }, { id = "c", text = "C" } },
        function(id) picked[#picked + 1] = id end)
    DUI.Win.PickTab(f, "a")
    stub.RunTimers()   -- the setup guide, opening at login, has its turn first
    f:Show()
    stub.RunTimers()
    T.truthy(stub.overrides.PADRSHOULDER)
    local nextTab = _G[stub.overrides.PADRSHOULDER.click]
    local prevTab = _G[stub.overrides.PADLSHOULDER.click]
    nextTab:Click()
    T.eq(picked[1], "b")
    prevTab:Click(); prevTab:Click()
    T.eq(picked[3], "c")
    clearAll()
end)

T.test("pad: a window without tabs leaves LB and RB to the game", function()
    local DUI = stub.Load()
    strict(true)
    local f = DUI.Win.New({ name = "PadTestNoTabs", title = "Test" })
    f:Show()
    stub.RunTimers()
    T.eq(stub.overrides.PADRSHOULDER, nil)
    clearAll()
end)

T.test("pad: moving the focus to a game window frees X for it", function()
    local DUI = stub.Load()
    local m = strict(true)
    fresh(m)
    local f = DUI.Win.New({ name = "PadTestLeave", title = "Test" })
    f.padKeys = { { key = "X", label = "Open all", run = function() end } }
    local game = CreateFrame("Frame", nil, UIParent)
    f:Show()
    stub.RunTimers()
    T.truthy(stub.overrides.PAD3)
    m:FrameShown(game)
    T.eq(stub.overrides.PAD3, nil)
    clearAll()
end)

T.test("pad: a dropdown takes the D-pad and gives it back; B closes it", function()
    local DUI = stub.Load()
    local m = strict(true)
    local popups = {}
    function m:HandlePopupShown(f) popups[#popups + 1] = "shown"; self:FrameShown(f) end
    function m:HandlePopupHide(f) popups[#popups + 1] = "hidden"; self:FrameHidden(f) end
    local closed = false
    local menu = CreateFrame("Frame", nil, UIParent); menu:Hide()
    DUI.Pad.Popup(menu, function() closed = true end)
    menu:Show()
    T.eq(has(m, menu), true)
    T.eq(menu.SmartNavigationCloseHandler(menu), true)
    T.eq(closed, true)
    menu:Hide()
    T.deq(popups, { "shown", "hidden" })
    clearAll()
end)

T.test("pad: a dropdown opened in a fight never reaches the game", function()
    local DUI = stub.Load()
    local m = strict(true)
    local asked = 0
    function m:HandlePopupShown() asked = asked + 1 end
    function m:HandlePopupHide() asked = asked + 1 end
    local menu = CreateFrame("Frame", nil, UIParent); menu:Hide()
    DUI.Pad.Popup(menu)
    stub.EnterCombat()
    menu:Show()
    menu:Hide()
    stub.LeaveCombat()
    T.eq(asked, 0)
    clearAll()
end)

T.test("pad: a new options page is built outside the window: the game scans a window for every frame made in it", function()
    local DUI = stub.Load()
    strict(true)
    local scans = 0
    _G.SmartNavigation = { RefreshButtonGroups = function() scans = scans + 1 end,
        SetTargetButtonForFrame = function() end }
    local Panel = DUI.OptionsPanel
    Panel.Show("home")
    stub.RunTimers()
    local win = _G.DaylightUIOptions
    -- The game's rule: hooksecurefunc("CreateFrame"), UpdateParent (SmartNavigation.lua).
    local made = 0
    local real = CreateFrame
    _G.CreateFrame = function(kind, name, parent, ...)
        local p = parent
        while p do
            if p == win then made = made + 1; break end
            p = p:GetParent()
        end
        return real(kind, name, parent, ...)
    end
    scans = 0
    Panel.Show("appearance")
    _G.CreateFrame = real
    T.truthy(made < 20, "made in the window: " .. made)
    T.eq(scans, 1, "one scan once it's in")
    T.truthy(Panel.PageFrame("appearance"):GetParent() ~= Panel.offstage, "it moved in")
    clearAll()
end)

T.test("pad: the buttons are named under the window that has the focus", function()
    local DUI = stub.Load()
    fresh(strict(true))
    local f = DUI.Win.New({ name = "PadTestHints", title = "Test" })
    f.padKeys = { { key = "X", label = "Buy a stack", run = function() end } }
    f.padSelect = function() return "Buy" end
    f:Show()
    stub.RunTimers()
    local hints = DUI.Pad.hints
    T.truthy(hints and hints:IsShown(), "a bar under the window")
    T.eq(select(2, hints:GetPoint()), DUI.Pad.focused)
    local labels = {}
    for _, row in ipairs(DUI.Pad.HintList(f)) do labels[#labels + 1] = row[2] end
    T.eq(labels[1], "Buy", "A says what it does here")
    T.eq(labels[2], "Buy a stack")
    f:Hide()   -- the window losing the focus takes its bar away
    stub.RunTimers()
    T.falsy(hints:IsShown(), "gone with it")
    clearAll()
end)

T.test("pad: a window given back as a fight starts waits for its end (no lockdown yet, no overflow)", function()
    local DUI = stub.Load()
    local m = strict(true)
    local game = CreateFrame("Frame", "PadFightGame", UIParent)
    game:Show()
    stub.FireEvent("PLAYER_REGEN_DISABLED")   -- comes before the lockdown starts
    DUI.Pad.Remember(game)
    DUI.Pad.Forget(game)
    DUI.Pad.Remember(game)
    T.eq(has(m, game), false, "not told in the fight")
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    T.eq(has(m, game), true, "told after it")
    clearAll()
end)

T.test("pad: a parked window the game lists again while it stays shown gives the focus back (a quest's reward page)", function()
    local DUI = stub.Load()
    local m = strict(true)
    local game = CreateFrame("Frame", "PadRelisted", UIParent)
    game:Hide()
    local def = DUI.Win.Follow({ key = "padrelist", frames = { w = function() return game end } })
    stub.RunTimers()
    T.eq(DUI.Win.Followers.Parked(def, "w"), true)
    game:Show()
    m:FrameShown(game)
    DUI.Win.Followers.Tick()
    m:FrameShown(game)               -- the game opens its next page in the same window
    DUI.Win.Followers.Tick()
    T.eq(has(m, game), false)
    clearAll()
end)

T.test("pad: a changed list is found again and the D-pad goes where it's aimed, or off a row that's gone", function()
    local DUI = stub.Load()
    strict(true)
    local nav = { scans = 0 }
    function nav:RefreshButtonGroups() self.scans = self.scans + 1 end
    function nav:SetTargetButtonForFrame(_, b) self.target = b end
    function nav:GetCurrentButton() return self.current end
    function nav:SelectTopLeftButton() self.top = true end
    _G.SmartNavigation = nav
    local f = DUI.Win.New({ name = "PadTestSettle", title = "Test" })
    f:Show()
    stub.RunTimers()
    local b = CreateFrame("Button", nil, f)
    b:Show()
    nav.scans = 0
    DUI.Pad.Settle(b)
    DUI.Pad.Settle()
    stub.RunTimers()
    T.eq(nav.scans, 1, "once a frame however many ask")
    T.eq(nav.target, b)
    nav.current = b
    b:Hide()
    DUI.Pad.Settle()
    stub.RunTimers()
    T.truthy(nav.top, "a hidden row gives the stop up")
    -- A window can say where the D-pad goes instead (the options window: the
    -- page's first row). Top left there is the page list, whose first entry,
    -- once the D-pad lands on it, shows the Home page.
    nav.top, nav.target = nil, nil
    local first = CreateFrame("Button", nil, f)
    first:Show()
    f.padFallback = function() return first end
    DUI.Pad.Settle()
    stub.RunTimers()
    T.eq(nav.target, first, "the window's own fallback")
    T.falsy(nav.top, "not the top left")
    clearAll()
end)

T.test("pad: a wide stop counts from a spot at its left end, inside the list", function()
    local DUI = stub.Load()
    strict(true)
    local got, anchor
    _G.SmartNavigation_SetCustomCursorAnchorPointForFrame = function(f, a) got, anchor = f, a end
    _G.CreateAnchor = function(point, to, rel) return { point = point, to = to, rel = rel } end
    local b = CreateFrame("Button", nil, UIParent)
    DUI.Widgets.PadSpot(b)
    T.eq(got, b)
    T.eq(anchor.rel, "CENTER")
    T.eq(select(4, anchor.to:GetPoint(1)), 2, "off the edge")
    _G.SmartNavigation_SetCustomCursorAnchorPointForFrame, _G.CreateAnchor = nil, nil
    clearAll()
end)

-- ---------------------------------------------------------------------
-- The options window behaves like the game's Settings window on a controller
-- (Blizzard_SettingControls.lua). The row is the stop and its control is skipped.
-- Left/right change a slider or dropdown row, and A does what its control does.
-- The game's navigation marks (SmartNavigation/Utility.lua) are plain fields.
-- ---------------------------------------------------------------------
local function navMarks()
    local marks = { focus = {}, ignored = {}, anchor = {} }
    _G.SmartNavigation_MarkFrameFocusable = function(f) marks.focus[f] = true end
    _G.SmartNavigation_MarkFrameIgnored = function(f) if f then marks.ignored[f] = true end end
    _G.SmartNavigation_SetCustomCursorAnchorPointForFrame = function(f, a) marks.anchor[f] = a end
    _G.CreateAnchor = _G.CreateAnchor or function(...) return { ... } end
    return marks
end

local function clearMarks()
    _G.SmartNavigation_MarkFrameFocusable, _G.SmartNavigation_MarkFrameIgnored = nil, nil
    _G.SmartNavigation_SetCustomCursorAnchorPointForFrame = nil
end

local function rowWhere(pf, test)
    for _, card in ipairs(pf.cards) do
        for _, row in ipairs(card.rows) do
            if test(row) then return row end
        end
    end
end

local function optionsOnPad()
    local marks = navMarks()
    local DUI = stub.Load({ module = true })
    local m = strict(true)
    function m:HandlePopupShown() end
    function m:HandlePopupHide() end
    fresh(m)
    DUI.OptionsPanel.Show("appearance")
    stub.RunTimers()
    return DUI, DUI.OptionsPanel.PageFrame(), marks, m
end

T.test("pad options: each row is one stop, its control and reset arrow skipped", function()
    local DUI, pf, marks = optionsOnPad()
    local row = rowWhere(pf, function(r) return r.item.key == "accentSoftness" end)
    T.truthy(marks.focus[row], "the row is a stop")
    T.truthy(marks.ignored[row.control], "its slider isn't")
    T.truthy(marks.ignored[row.reset], "nor its reset arrow")
    T.truthy(marks.anchor[row], "the cursor at its left end")
    clearAll(); clearMarks()
end)

T.test("pad options: the D-pad moves freely; A picks a slider up, then left and right slide it until A or B puts it down", function()
    local DUI, pf = optionsOnPad()
    local row = rowWhere(pf, function(r) return r.item.key == "accentSoftness" end)
    local before = DUI:Get("general", "accentSoftness")
    row.OnSmartNavSelect()
    T.truthy(row.hl:IsShown(), "lit as under the mouse")
    T.eq(stub.overrides.PADDRIGHT, nil, "just landing on it leaves left and right to the D-pad")
    T.eq(DUI.OptionsPanel.Frame().padSelect(row), "Change")
    row.OnSmartNavClick()   -- A
    T.truthy(row.padEditing)
    T.truthy(stub.overrides.PADDRIGHT and stub.overrides.PADDLEFT, "picked up: left and right taken")
    T.truthy(stub.overrides.PAD2, "and B puts it down")
    local right = _G[stub.overrides.PADDRIGHT.click]
    right:GetScript("OnClick")(right, "LeftButton", true)
    right:GetScript("OnClick")(right, "LeftButton", false)
    local step = row.item.step or 1
    T.eq(DUI:Get("general", "accentSoftness"), math.min(row.item.max, before + step), "one step right")
    -- Repeats while held, stops on release.
    local v = DUI:Get("general", "accentSoftness")
    local left = _G[stub.overrides.PADDLEFT.click]
    left:GetScript("OnClick")(left, "LeftButton", true)
    stub.RunTimers()
    T.truthy(DUI:Get("general", "accentSoftness") < v - step / 2, "held: more than one step")
    left:GetScript("OnClick")(left, "LeftButton", false)
    local said = {}
    for _, r in ipairs(DUI.Pad.HintList(DUI.OptionsPanel.Frame())) do said[#said + 1] = r[2] end
    T.truthy(table.concat(said, "|"):find(DONE or "Done", 1, true), "the hints say how to put it down")
    _G[stub.overrides.PAD2.click]:Click()   -- B
    T.falsy(row.padEditing)
    T.eq(stub.overrides.PADDRIGHT, nil, "put down: the D-pad moves again")
    T.eq(stub.overrides.PAD2, nil, "and B is the window's again")
    row.OnSmartNavClick()
    T.truthy(stub.overrides.PADDRIGHT)
    row.OnSmartNavClick()
    T.eq(stub.overrides.PADDRIGHT, nil, "A puts it down too")
    row.OnSmartNavClick()
    row.OnSmartNavDeselect()
    T.eq(stub.overrides.PADDRIGHT, nil, "leaving the row puts it down")
    T.falsy(row.hl:IsShown())
    clearAll(); clearMarks()
end)

T.test("pad options: left and right move past a dropdown; A opens its list, flips a switch", function()
    local DUI, pf = optionsOnPad()
    local dd = rowWhere(pf, function(r)
        return r.item.type == "dropdown" and type(r.item.values) == "table" and not r.disabled
    end)
    T.truthy(dd, "a dropdown on the page")
    dd.OnSmartNavSelect()
    T.eq(stub.overrides.PADDRIGHT, nil, "left and right stay the D-pad's")
    dd.OnSmartNavClick()
    T.eq(DUI.Widgets.menuOwner, dd.control, "A opens the list")
    DUI.Widgets.CloseMenu()
    dd.OnSmartNavDeselect()
    local sw = rowWhere(pf, function(r) return r.item.type == "toggle" and not r.disabled end)
    local was = DUI.Options.Get(sw.page, sw.item) == true
    sw.OnSmartNavClick()
    T.eq(DUI.Options.Get(sw.page, sw.item) == true, not was, "A flips it")
    clearAll(); clearMarks()
end)

T.test("pad options: Y puts a changed row back; LB and RB step the page's tabs or pages", function()
    local DUI, pf = optionsOnPad()
    local f = DUI.OptionsPanel.Frame()
    local row = rowWhere(pf, function(r) return r.item.key == "accentSoftness" end)
    local start = DUI.Options.Get(row.page, row.item)
    DUI.Options.Set(row.page, row.item, start == row.item.max and row.item.min or row.item.max)
    stub.RunTimers()   -- a General change repaints the frame on the next timer
    local y
    for _, e in ipairs(f.padKeys) do if e.key == "Y" then y = e end end
    T.truthy(y.when(row), "offered once changed")
    y.run(row)
    T.truthy(DUI.Options.IsDefault(row.page, row.item), "back to its default")
    local list, at = f.padTabs()
    T.truthy(#list >= 2, "something to step")
    T.truthy(at ~= nil, "the one on show is known")
    T.eq(f.padScroll ~= nil, true, "the right stick scrolls the page")
    clearAll(); clearMarks()
end)

T.test("pad: a tap does an entry's run, holding it Pad.HOLD s its hold instead, as the game's tap-or-hold", function()
    local DUI = stub.Load()
    fresh(strict(true))
    local f = DUI.Win.New({ name = "PadTestHold", title = "Test" })
    local got = {}
    -- Crafting all is refused outside a key press, so the hold must run inside one.
    local function mark(what)
        return function() got[#got + 1] = what .. ((stub.hardware or 0) > 0 and "" or "(timer)") end
    end
    f.padKeys = { { key = "X", label = "Create", run = mark("tap"),
                    hold = { label = "Create all", run = mark("hold") } } }
    f:Show()
    stub.RunTimers()
    local b = _G[stub.overrides.PAD3.click]
    local function key(down) stub.Key(b:GetScript("OnClick"), b, "LeftButton", down) end
    key(true)
    key(false)
    T.eq(table.concat(got, ","), "tap", "a tap")
    key(true)
    stub.RunTimers()
    key(false)
    T.eq(table.concat(got, ","), "tap,hold", "held: the hold alone, run by the key's release")
    local said = {}
    for _, row in ipairs(DUI.Pad.HintList(f)) do said[#said + 1] = row[2] end
    T.truthy(table.concat(said, "|"):find("Create all", 1, true), "the hint names the hold")
    f:Hide()
    clearAll()
end)

T.test("pad options: the D-pad starts on the page in the list; landing on another shows nothing; A shows it and goes into its first row", function()
    local DUI, pf = optionsOnPad()
    local P = DUI.OptionsPanel
    local f = P.Frame()
    T.eq(f.padFirst(), P.PageButton("appearance"), "starts on the page on show")
    -- A set page, not one picked by pairs(): some pages start with no rows.
    local ids = {}
    for id, b in pairs(P.Nav().pageButtons) do
        if id ~= "appearance" and b:IsShown() then ids[#ids + 1] = id end
    end
    table.sort(ids)
    local other
    for _, id in ipairs(ids) do
        local b = P.Nav().pageButtons[id]
        P.Show(id)
        if P.FirstStop() then other = b; break end
    end
    P.Show("appearance")
    other.OnSmartNavSelect()
    T.eq(P.Current(), "appearance", "landing on it shows nothing")
    local aimed
    _G.SmartNavigation = { RefreshButtonGroups = function() end,
        SetTargetButtonForFrame = function(_, _, b) aimed = b end, GetCurrentButton = function() return other end }
    other.OnSmartNavClick()
    stub.RunTimers()
    T.eq(P.Current(), other.page.id, "A shows it")
    T.truthy(aimed ~= nil, "the D-pad handed to the page")
    T.eq(aimed, P.FirstStop())
    clearAll(); clearMarks()
end)

T.test("pad options: while searching, right from the page in the list goes to the first result", function()
    local DUI = optionsOnPad()
    local jumps = {}
    _G.SMART_NAV_INPUT_DIRECTION = { RIGHT = { dirKey = "right" }, LEFT = { dirKey = "left" } }
    _G.SmartNavigation_AddJumpNavigationOverride = function(b, dir, to) jumps[b] = jumps[b] or {}; jumps[b][dir.dirKey] = to end
    _G.SmartNavigation_ClearJumpNavigationOverridesInDirection = function(b, dir) if jumps[b] then jumps[b][dir.dirKey] = nil end end
    local P = DUI.OptionsPanel
    local pb = P.PageButton("appearance")
    pb.OnSmartNavSelect()
    local before = jumps[pb].right
    T.truthy(before ~= nil, "aimed into the page")
    P.Search("softness")
    local first = P.FirstStop()
    T.truthy(first ~= nil and first.padRow, "a result row is the first stop")
    local p = first
    while p and p ~= P.Results() do p = p:GetParent() end
    T.eq(p, P.Results(), "it's in the results")
    T.eq(jumps[pb].right, first, "right from the page in the list goes to it, not the hidden page")
    P.Search("")
    T.eq(jumps[pb].right, P.FirstStop(), "and back to the page once the search is cleared")
    _G.SMART_NAV_INPUT_DIRECTION, _G.SmartNavigation_AddJumpNavigationOverride = nil, nil
    _G.SmartNavigation_ClearJumpNavigationOverridesInDirection = nil
    clearAll(); clearMarks()
end)

T.test("pad options: another tab moves the D-pad off a row that just hid, onto the new tab's first", function()
    local DUI = optionsOnPad()
    local P = DUI.OptionsPanel
    -- Any listed page: the rail makes page rows only for the group it unfolds.
    local pf, tabbed
    local ids = {}
    for id in DUI.Options.Pages() do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        P.Show(id)
        pf = P.PageFrame()
        -- A tab with nothing to show in this game has no button, so nobody can go there.
        if pf.tabs and #pf.tabs >= 2 and pf.TabHas(pf.tabs[1]) and pf.TabHas(pf.tabs[2]) then tabbed = id; break end
    end
    T.truthy(tabbed, "a page with tabs")
    stub.RunTimers()
    local row = P.FirstStop()
    T.truthy(row ~= nil, "a row on the first tab")
    local aimed
    _G.SmartNavigation = { RefreshButtonGroups = function() end,
        SetTargetButtonForFrame = function(_, _, b) aimed = b end, GetCurrentButton = function() return row end }
    P.SetTab(pf.tabs[2])
    stub.RunTimers()
    T.falsy(row:IsVisible(), "the old tab's row is hidden")
    T.truthy(aimed ~= nil and aimed:IsVisible(), "the D-pad went to a row shown now")
    T.eq(aimed, P.FirstStop())
    clearAll(); clearMarks()
end)

T.test("pad options: a change that keeps the D-pad's row on screen leaves the D-pad there", function()
    local DUI, pf = optionsOnPad()
    local P = DUI.OptionsPanel
    stub.RunTimers()
    local row = P.FirstStop()
    local card
    for _, c in ipairs(pf.cards) do
        for _, r in ipairs(c.rows or {}) do if r == row then card = c end end
    end
    T.truthy(card, "the first row's card")
    local aimed
    _G.SmartNavigation = { RefreshButtonGroups = function() end,
        SetTargetButtonForFrame = function(_, _, b) aimed = b end, GetCurrentButton = function() return row end }
    -- The page redraws in place with the row still on it.
    P.Refresh()
    P.PadChanged()
    stub.RunTimers()
    T.truthy(row:IsVisible(), "the row still shows")
    T.eq(aimed, nil, "a row still shown keeps the D-pad")
    clearAll(); clearMarks()
end)

T.test("pad options: Design mode with no piece picked hides the rows; right from the page in the list stops aiming at them", function()
    local marks = navMarks()
    local DUI = stub.Load({ module = true, nameplates = true })
    local m = strict(true)
    function m:HandlePopupShown() end
    function m:HandlePopupHide() end
    fresh(m)
    local P = DUI.OptionsPanel
    P.Show("Nameplates.plates")
    stub.RunTimers()
    local jumps = {}
    _G.SMART_NAV_INPUT_DIRECTION = { RIGHT = { dirKey = "right" }, LEFT = { dirKey = "left" } }
    _G.SmartNavigation_AddJumpNavigationOverride = function(b, dir, to) jumps[b] = jumps[b] or {}; jumps[b][dir.dirKey] = to end
    _G.SmartNavigation_ClearJumpNavigationOverridesInDirection = function(b, dir) if jumps[b] then jumps[b][dir.dirKey] = nil end end
    local pb = P.PageButton("Nameplates.plates")
    pb.OnSmartNavSelect()
    local row = jumps[pb].right
    T.truthy(row ~= nil, "aimed at the page's first row")
    local aimed
    _G.SmartNavigation = { RefreshButtonGroups = function() end,
        SetTargetButtonForFrame = function(_, _, b) aimed = b end, GetCurrentButton = function() return row end }
    P.SetDesign(true)
    stub.RunTimers()
    T.falsy(row:IsVisible(), "the cards hid")
    T.eq(jumps[pb].right, nil, "right no longer aims at a hidden row")
    T.eq(aimed, pb, "a D-pad on a hidden row goes to the page in the list")
    P.SetDesign(false)
    T.eq(jumps[pb].right, P.FirstStop(), "and aims at the rows again once they show")
    _G.SMART_NAV_INPUT_DIRECTION, _G.SmartNavigation_AddJumpNavigationOverride = nil, nil
    _G.SmartNavigation_ClearJumpNavigationOverridesInDirection = nil
    clearAll(); clearMarks()
end)

T.test("pad options: the game's color picker on the sticks is shown as it moves and saved once it rests or closes", function()
    local DUI = stub.Load({ module = true })
    strict(true)
    local cp = CreateFrame("Frame", "ColorPickerFrame", UIParent)
    local info, rgb = nil, { 1, 0, 0 }
    function cp:SetupColorPickerAndShow(i) info = i; self:Show() end
    function cp:GetColorRGB() return rgb[1], rgb[2], rgb[3] end
    _G.IsMouseButtonDown = function() return false end
    local saved, shown = {}, {}
    DUI.Widgets.OpenColorPicker({ 1, 1, 1 }, function(c) saved[#saved + 1] = c end, false,
        function(c) shown[#shown + 1] = c end)
    for i = 1, 5 do rgb = { i / 10, 0, 0 }; info.swatchFunc() end
    T.eq(#saved, 0, "nothing saved while the stick moves")
    T.eq(#shown, 5, "every step shown")
    stub.RunTimers()
    T.eq(#saved, 1, "saved once at rest")
    T.eq(saved[1][1], 0.5)
    rgb = { 0, 1, 0 }; info.swatchFunc()
    cp:Hide()
    T.eq(#saved, 2, "closing saves the last")
    clearAll()
    _G.ColorPickerFrame = nil
end)

T.test("pad: the right stick scrolls a window's biggest list, and follows it to another page", function()
    local DUI = stub.Load()
    fresh(strict(true))
    local set = {}
    _G.SmartNavigation = { SetScrollFrameForFrame = function(_, f, sf) set[#set + 1] = { f, sf } end,
        RefreshButtonGroups = function() end, SetTargetButtonForFrame = function() end }
    local f = DUI.Win.New({ name = "PadTestScroll", title = "Test" })
    local stacks = {}
    for _, id in ipairs({ "one", "two" }) do
        DUI.Win.AddPage(f, id, { Build = function(page) stacks[id] = DUI.Win.Parts.Stack(page) end })
    end
    DUI.Win.ShowPage(f, "one")
    f:Show()
    stub.RunTimers()
    T.eq(set[#set][2], stacks.one.scroll, "the page's list")
    DUI.Win.ShowPage(f, "two")
    T.eq(set[#set][2], stacks.two.scroll, "the next page's")
    f:Hide()
    clearAll()
end)

T.test("pad: a long dropdown brings the next choice in as the D-pad reaches the last one in view, and back up", function()
    local DUI = stub.Load()
    local m = strict(true)
    function m:HandlePopupShown() end
    function m:HandlePopupHide() end
    local W = DUI.Widgets
    local owner = CreateFrame("Button", nil, UIParent)
    local keys, values = {}, {}
    for i = 1, 30 do keys[i] = i; values[i] = "Choice " .. i end
    W.OpenMenu(owner, keys, values, 1, function() end)
    local function rowFor(n)
        for i = 1, W.MENU_MAX_ROWS + 1 do
            local r = W.MenuRow(i)
            if r and r.index == n then return r end
        end
    end
    local last = rowFor(W.MENU_MAX_ROWS)
    T.truthy(last, "the last row in view")
    last.OnSmartNavSelect(last)
    for _ = 1, 30 do stub.RunTimers(); local d = DUI.Motion.Driver(); if d then stub.RunOnUpdate(d, 0.1) end end
    T.eq(W.MenuRow(1).index, 2, "one more came in at the bottom, the first went out")
    local top = rowFor(2)
    top.OnSmartNavSelect(top)
    for _ = 1, 30 do stub.RunTimers(); local d = DUI.Motion.Driver(); if d then stub.RunOnUpdate(d, 0.1) end end
    T.eq(W.MenuRow(1).index, 1, "back up: the first choice again")
    W.CloseMenu()
    clearAll()
end)

T.test("pad: a secure entry puts the stop's own action on its key, armed again as the D-pad moves", function()
    local DUI = stub.Load()
    fresh(strict(true))
    local f = DUI.Win.New({ name = "PadTestSecure", title = "Test" })
    local one, two, none = CreateFrame("Button", nil, f), CreateFrame("Button", nil, f), CreateFrame("Button", nil, f)
    one.id, two.id = 11, 22
    local at = one
    _G.SmartNavigation = { GetCurrentButton = function() return at end }
    f.padKeys = { { key = "A", label = "Cast",
                    secure = function(b) return b and b.id and { type1 = "spell", spell = b.id } or nil end } }
    f:Show()
    stub.RunTimers()
    local o = stub.overrides.PAD1
    T.truthy(o, "A is taken while a stop has an action")
    local s = _G[o.click]
    T.eq(s:GetAttribute("spell"), 11)
    T.eq(DUI.Pad.HintList(f)[1][2], "Cast")
    at = two
    stub.RunTimers()
    T.eq(s:GetAttribute("spell"), 22, "the D-pad moved: the next row's spell")
    at = none
    stub.RunTimers()
    T.eq(stub.overrides.PAD1, nil, "a stop with nothing to cast leaves A to the game")
    T.eq(s:GetAttribute("spell"), 22)
    T.eq(DUI.Pad.HintList(f)[1][2], ACTION_LABEL_SELECT or "Select")
    f:Hide()
    T.eq(stub.overrides.PAD1, nil)
    clearAll()
end)

T.test("pad: Select steps through Daylight UI's pieces on the screen, in any profile", function()
    local DUI = stub.Load()
    local m = fresh(strict(true)) or GamepadMode.FrameControlsManager
    local Pad = DUI.Pad
    local key = Pad.KeyOf("MENU_LEFT")
    local function piece(name)
        local f = CreateFrame("Frame", name, UIParent)
        local b = CreateFrame("Button", nil, f); b:SetSize(10, 10)
        f.has = true
        Pad.Follow(f, function() Pad.Leaving(f) end, true)
        Pad.HudAdd(f, function() return f.has end)
        f:Show()
        return f
    end
    T.falsy(DUI.DB.General().padFeatures, "no profile flag: the game's controller mode is enough")
    local one, two = piece("PadHudOne"), piece("PadHudTwo")
    Pad.HudChanged()
    T.eq(stub.overrides[key] and stub.overrides[key].click, Pad.HUD_NEXT, "Select: the first piece")
    stub.PressKey(key)
    T.eq(m:GetActiveFrame(), one)
    T.eq(stub.overrides[key] and stub.overrides[key].click, Pad.KEY_BUTTON .. "MENU_LEFT", "on a piece, Select is its key: Next")
    stub.PressKey(key)
    T.eq(m:GetActiveFrame(), two, "the next piece")
    T.falsy(has(m, one), "the first one isn't listed any more")
    stub.PressKey(key)
    T.isnil(m:GetActiveFrame(), "after the last, back to the game")
    T.eq(#m.shown, 0)
    stub.RunTimers()
    one.has = false
    Pad.HudChanged()
    stub.PressKey(key)
    T.eq(m:GetActiveFrame(), two, "a piece with nothing to click is skipped")
    two.has = false
    Pad.HudChanged()
    T.eq(#m.shown, 0, "and lets go once it has nothing left")
    two.has, one.has = true, true
    stub.EnterCombat()
    Pad.HudChanged()
    T.isnil(stub.overrides[key], "never set in a fight")
    stub.LeaveCombat()
    clearAll()
end)

T.test("pad: in a group, Select goes from the leader card through the pieces and back to the game", function()
    local DUI = stub.Load()
    local m = fresh(strict(true)) or GamepadMode.FrameControlsManager
    local Pad = DUI.Pad
    local key = Pad.KeyOf("MENU_LEFT")
    DUI.DB.General().padFeatures = true
    local tab = CreateFrame("Button", "DaylightUILeaderTab", UIParent)
    local card = CreateFrame("Frame", "DaylightUILeaderCard", tab)
    CreateFrame("Button", nil, card):SetSize(10, 10)
    card:Hide()
    tab:Show()
    Pad.Follow(card, function() Pad.Leaving(card); card:Hide() end)
    local piece = CreateFrame("Frame", "PadHudLeaderPiece", UIParent)
    CreateFrame("Button", nil, piece):SetSize(10, 10)
    piece.has = true
    Pad.Follow(piece, function() Pad.Leaving(piece) end, true)
    Pad.HudAdd(piece, function() return piece.has end)
    piece:Show()
    Pad.HudChanged()
    T.falsy(Pad.HudBound(), "the leader tab keeps Select while it shows")
    card:Show()        -- what the tab's click does
    stub.RunTimers()
    T.eq(m:GetActiveFrame(), card)
    Pad.HudChanged()
    T.eq(stub.overrides[key] and stub.overrides[key].click, Pad.KEY_BUTTON .. "MENU_LEFT", "on the card, Select is Next")
    stub.PressKey(key)
    stub.RunTimers()
    T.falsy(card:IsShown(), "the card closes")
    T.eq(m:GetActiveFrame(), piece, "the first piece has the D-pad")
    stub.PressKey(key)
    T.isnil(m:GetActiveFrame(), "after the last piece, back to the game")
    piece.has = false
    card:Show()
    stub.RunTimers()
    Pad.HudChanged()
    T.isnil(stub.overrides[key], "nothing to step to: Select on the card stays the game's")
    card:Hide()
    stub.RunTimers()
    DUI.DB.General().padFeatures = false
    Pad.HudChanged()
    clearAll()
end)

T.test("pad: a game popup that waits for the D-pad gets Select from the leader card and the pieces", function()
    local DUI = stub.Load()
    local m = fresh(strict(true)) or GamepadMode.FrameControlsManager
    local Pad = DUI.Pad
    local key = Pad.KeyOf("MENU_LEFT")
    DUI.DB.General().padFeatures = true
    local tab = CreateFrame("Button", "DaylightUILeaderTab", UIParent)
    local card = CreateFrame("Frame", "DaylightUILeaderCard", tab)
    CreateFrame("Button", nil, card):SetSize(10, 10)
    card:Hide()
    tab:Show()
    Pad.Follow(card, function() Pad.Leaving(card); card:Hide() end)
    local piece = CreateFrame("Frame", "PadHudPopupPiece", UIParent)
    CreateFrame("Button", nil, piece):SetSize(10, 10)
    piece.has = true
    Pad.Follow(piece, function() Pad.Leaving(piece) end, true)
    Pad.HudAdd(piece, function() return piece.has end)
    piece:Show()
    -- Someone asks to join: the game lists its popup without focusing it
    -- (GROUP_INVITE_CONFIRMATION has skipGamepadAutoFocus).
    local popup = CreateFrame("Frame", "PadTestJoinPopup", UIParent)
    popup:Show()
    GamepadMode.PopupHandler = { visiblePopups = { popup } }
    local function ask() m:FrameShown(popup, true, false) end
    card:Show()        -- the card was open
    stub.RunTimers()
    ask()
    Pad.HudChanged()
    T.eq(m:GetActiveFrame(), card)
    stub.PressKey(key)
    stub.RunTimers()
    T.eq(m:GetActiveFrame(), popup, "Select on the card goes to the popup")
    T.falsy(card:IsShown(), "the card closes")
    m:FrameHidden(popup)
    -- On a piece, the same.
    Pad.FocusManual(piece)
    ask()
    T.eq(m:GetActiveFrame(), piece)
    stub.PressKey(key)
    T.eq(m:GetActiveFrame(), popup, "Select on a piece goes to the popup")
    T.falsy(has(m, piece))
    m:FrameHidden(popup)
    -- With no piece to go on to, the card still offers Select for the popup.
    piece.has = false
    card:Show()
    stub.RunTimers()
    ask()
    Pad.HudChanged()
    T.eq(stub.overrides[key] and stub.overrides[key].click, Pad.KEY_BUTTON .. "MENU_LEFT", "Select is bound on the card")
    stub.PressKey(key)
    stub.RunTimers()
    T.eq(m:GetActiveFrame(), popup)
    m:FrameHidden(popup)
    popup:Hide()
    GamepadMode.PopupHandler = nil
    DUI.DB.General().padFeatures = false
    Pad.HudChanged()
    clearAll()
end)

T.test("pad: the game's Select opening the hidden raid manager goes to Daylight UI's Select instead", function()
    local DUI = stub.Load()
    local m = fresh(strict(true)) or GamepadMode.FrameControlsManager
    -- No other window open: the setup guide closed.
    if _G.DaylightUIInstaller then _G.DaylightUIInstaller:Hide(); stub.RunTimers() end
    local Pad = DUI.Pad
    DUI.DB.General().padFeatures = true
    -- The game's raid manager as Daylight UI keeps it: shown, under a hidden parent.
    local veil = CreateFrame("Frame", nil, UIParent)
    veil:Hide()
    local crfm = CreateFrame("Frame", "CompactRaidFrameManager", veil)
    crfm:Show()
    -- What the game's own Select binding runs in a group (CRFM.lua).
    _G.CompactRaidFrameManager_Expand = function() GamepadMode.FrameControlsManager:FrameShown(crfm) end
    events()
    local piece = CreateFrame("Frame", "PadHudRaidPiece", UIParent)
    CreateFrame("Button", nil, piece):SetSize(10, 10)
    piece.has = true
    Pad.Follow(piece, function() Pad.Leaving(piece) end, true)
    Pad.HudAdd(piece, function() return piece.has end)
    piece:Show()
    Pad.HudChanged()
    CompactRaidFrameManager_Expand()
    stub.RunTimers()
    T.falsy(has(m, crfm), "the unseen manager isn't left open")
    T.eq(m:GetActiveFrame(), piece, "Select went to the first piece")
    Pad.Leaving(piece)
    -- With the leader tab up, the press opens the leader card as Daylight UI's Select does.
    local tab = CreateFrame("Button", "DaylightUILeaderTab", UIParent)
    local card = CreateFrame("Frame", "DaylightUILeaderCard", tab)
    CreateFrame("Button", nil, card):SetSize(10, 10)
    card:Hide()
    Pad.Follow(card, function() Pad.Leaving(card); card:Hide() end)
    local clicks = 0
    tab:SetScript("OnClick", function() clicks = clicks + 1; card:Show() end)
    tab:Show()
    -- The manager never leaves the game's list empty: watch every FrameHidden.
    local hide, emptied = m.FrameHidden, false
    m.FrameHidden = function(self, f, ...)
        local r = hide(self, f, ...)
        if f == crfm and #self.shownFrames == 0 then emptied = true end
        return r
    end
    CompactRaidFrameManager_Expand()
    stub.RunTimers()
    T.eq(clicks, 1, "the leader tab was clicked")
    T.eq(m:GetActiveFrame(), card, "the card has the D-pad")
    T.falsy(has(m, crfm), "and then the manager is off the list")
    T.falsy(emptied, "never emptied by taking the manager off")
    Pad.Leaving(card); card:Hide()
    stub.RunTimers()
    -- Opened in a fight it stays listed (nothing changes the game's list in a fight);
    -- afterwards it is the only window listed, and Select is Daylight UI's again.
    tab:Hide()
    stub.EnterCombat()
    -- The game's own secure code lists it (this stand-in refuses addon calls in a fight).
    CompactRaidFrameManager_Expand()
    table.insert(m.shownFrames, crfm); m.focused = crfm
    stub.RunTimers()
    T.truthy(has(m, crfm), "left alone in the fight")
    stub.LeaveCombat()
    stub.RunTimers()
    Pad.HudChanged()
    T.truthy(has(m, crfm), "still listed: taking it off would empty the list")
    T.truthy(Pad.HudBound(), "Select is bound to Daylight UI's Select")
    stub.PressKey(Pad.KeyOf("MENU_LEFT"))
    stub.RunTimers()
    T.eq(m:GetActiveFrame(), piece, "the press went to the first piece")
    T.falsy(has(m, crfm), "and the manager came off after it")
    T.falsy(emptied)
    Pad.Leaving(piece)
    stub.RunTimers()
    m.FrameHidden = hide
    tab:Show()
    -- A manager the player can see is left alone.
    tab:Hide()
    veil:Show()
    CompactRaidFrameManager_Expand()
    stub.RunTimers()
    T.truthy(has(m, crfm), "a visible manager stays the game's")
    m:FrameHidden(crfm)
    _G.CompactRaidFrameManager_Expand, _G.CompactRaidFrameManager, _G.EventRegistry = nil, nil, nil
    DUI.DB.General().padFeatures = false
    Pad.HudChanged()
    clearAll()
end)

T.test("pad: with the controller on at login, the game's Select binding still reaches Daylight UI's Select", function()
    local DUI = stub.Load()
    local m = fresh(strict(true)) or GamepadMode.FrameControlsManager
    if _G.DaylightUIInstaller then _G.DaylightUIInstaller:Hide(); stub.RunTimers() end
    local Pad = DUI.Pad
    DUI.DB.General().padFeatures = true
    local veil = CreateFrame("Frame", nil, UIParent)
    veil:Hide()
    local crfm = CreateFrame("Frame", "CompactRaidFrameManager", veil)
    crfm:Show()
    _G.CompactRaidFrameManager_Expand = function() GamepadMode.FrameControlsManager:FrameShown(crfm) end
    -- The game set its Select binding up at login (CRFM.lua
    -- CompactRaidFrameManager_SetupExpandBinding keeps the function it was given).
    local bound = _G.CompactRaidFrameManager_Expand
    events()
    local piece = CreateFrame("Frame", "PadHudLoginPiece", UIParent)
    CreateFrame("Button", nil, piece):SetSize(10, 10)
    piece.has = true
    Pad.Follow(piece, function() Pad.Leaving(piece) end, true)
    Pad.HudAdd(piece, function() return piece.has end)
    piece:Show()
    Pad.HudChanged()
    T.eq(_G.CompactRaidFrameManager_Expand, bound, "Daylight UI leaves the game's function alone")
    -- The first press runs the function the binding kept.
    bound()
    stub.RunTimers()
    T.falsy(has(m, crfm), "the unseen manager isn't left open")
    T.eq(m:GetActiveFrame(), piece, "Select went to the first piece")
    Pad.Leaving(piece)
    stub.RunTimers()
    -- And again, with the leader tab up: one click, the card gets the D-pad.
    local tab = CreateFrame("Button", "DaylightUILeaderTab", UIParent)
    local card = CreateFrame("Frame", "DaylightUILeaderCard", tab)
    CreateFrame("Button", nil, card):SetSize(10, 10)
    card:Hide()
    Pad.Follow(card, function() Pad.Leaving(card); card:Hide() end)
    local clicks = 0
    tab:SetScript("OnClick", function() clicks = clicks + 1; card:Show() end)
    tab:Show()
    bound()
    stub.RunTimers()
    T.eq(clicks, 1, "the leader tab was clicked once")
    T.eq(m:GetActiveFrame(), card, "the card has the D-pad")
    T.falsy(has(m, crfm), "and then the manager is off the list")
    Pad.Leaving(card); card:Hide()
    stub.RunTimers()
    tab:Hide()
    _G.CompactRaidFrameManager_Expand, _G.CompactRaidFrameManager, _G.EventRegistry = nil, nil, nil
    DUI.DB.General().padFeatures = false
    Pad.HudChanged()
    clearAll()
end)

-- The controller bars' storage: 3 pages of 28 slots, the top bar's face buttons
-- holding none (ActionBindingUtil.lua).
local function padBars(first, page)
    _G.C_GamepadUI = { GetFirstGamepadActionStorageSlotIndex = function() return first end }
    _G.GamepadMainActionBarFrame = { PageUnit = { PageTracker = { currentPage = page or 1 } } }
end

T.test("pad bind: a press on the bars puts the spell in that slot, triggers and pages picking the bar", function()
    local DUI = stub.Load()
    fresh(strict(true))
    stub.ActionSlots({})
    padBars(200)
    local Pad = DUI.Pad
    -- Without the game's bar to read: 28 a page, the top bar's face buttons taking no storage.
    T.eq(Pad.SlotOf(1, 0, 1), 200)
    T.eq(Pad.SlotOf(1, 0, 4), 203)
    T.eq(Pad.SlotOf(1, 0, 8), nil, "the top bar's face buttons hold nothing")
    T.eq(Pad.SlotOf(1, 1, 1), 204, "LT's bar right after the top bar's 4")
    T.eq(Pad.SlotOf(1, 3, 8), 227)
    T.eq(Pad.SlotOf(2, 0, 1), 228)
    local f = DUI.Win.New({ name = "PadTestBind", title = "Test" })
    f.padKeys = { { key = "X", label = "Bind", run = function() end } }
    f:Show()
    stub.RunTimers()
    T.truthy(Pad.BindAction({ name = "Smite", icon = 1, pickup = function() C_Spell.PickupSpell(585) end }))
    T.truthy(Pad.prompt and Pad.prompt:IsShown())
    T.eq(stub.overrides.PAD3.click, Pad.BIND_BUTTON .. "5", "X is a bar button while the prompt waits")
    local said = {}
    for _, row in ipairs(Pad.HintList(Pad.prompt)) do said[#said + 1] = row[2] end
    T.truthy(table.concat(said, "|"):find(CANCEL or "Cancel", 1, true))
    stub.PressKey("PADRSHOULDER")   -- page 2
    -- A trigger counts while its key is down, read as the game reads its bar
    -- modifiers (IsKeyDown), never from our own press and release.
    stub.keysDown.PADRTRIGGER = true
    stub.PressKey("PADRTRIGGER")
    stub.keysDown.PADRTRIGGER = nil   -- its release never reached us
    stub.keysDown.PADLTRIGGER = true
    stub.PressKey("PAD1")
    stub.keysDown.PADLTRIGGER = nil
    T.eq(stub.slots[200 + 28 + 11] and stub.slots[200 + 28 + 11].spellID, 585, "page 2, LT, face down")
    T.eq(stub.cursor, nil)
    T.eq(Pad.prompt, nil)
    T.eq(stub.overrides.PAD3.click, Pad.KEY_BUTTON .. "X", "the window's own X is back")
    T.eq(stub.overrides.PADLTRIGGER, nil)
    f:Hide()
    _G.C_GamepadUI, _G.GamepadMainActionBarFrame = nil, nil
    clearAll()
end)

T.test("pad bind: Select switches the prompt to emptying a button, and back", function()
    local DUI = stub.Load()
    fresh(strict(true))
    stub.ActionSlots({ [205] = { texture = "tex9", spellID = 9 }, [201] = { texture = "tex8", spellID = 8 } })
    padBars(200)
    -- The game's PickupAction: the slot's action onto the cursor, the slot empty.
    local savedPick = _G.PickupAction
    _G.PickupAction = function(slot)
        local s = stub.slots[slot]
        stub.slots[slot] = nil
        stub.cursor = s and { "spell", s.spellID } or nil
    end
    local Pad = DUI.Pad
    local f = DUI.Win.New({ name = "PadTestBindClear", title = "Test" })
    f:Show()
    stub.RunTimers()
    T.truthy(Pad.BindAction({ name = "Smite", icon = 1, pickup = function() C_Spell.PickupSpell(585) end }))
    local function said()
        local out = {}
        for _, row in ipairs(Pad.HintList(Pad.prompt)) do out[#out + 1] = row[2] end
        return table.concat(out, "|")
    end
    T.truthy(said():find("Clear a button", 1, true), "Select offers it")
    T.eq(stub.overrides.PADBACK and stub.overrides.PADBACK.click, Pad.BIND_BUTTON .. "CLEAR")
    stub.PressKey("PADBACK")
    T.truthy(Pad.Clearing())
    T.truthy(said():find("Put on", 1, true), "and Select goes back")
    T.truthy(Pad.prompt.text:GetText():find("empty", 1, true))
    stub.PressKey("PADBACK")
    T.falsy(Pad.Clearing(), "back to putting on")
    stub.PressKey("PADBACK")
    -- LT held, D-pad up: slot 205 is emptied, nothing put there, nothing left on the cursor.
    stub.keysDown.PADLTRIGGER = true
    stub.PressKey("PADDUP")
    stub.keysDown.PADLTRIGGER = nil
    T.isnil(stub.slots[205], "emptied")
    T.isnil(stub.cursor)
    T.eq(stub.slots[201] and stub.slots[201].spellID, 8, "the others untouched")
    T.isnil(Pad.prompt, "the prompt closes, as after putting one on")
    -- A new prompt starts on putting on.
    T.truthy(Pad.BindAction({ name = "Smite", pickup = function() C_Spell.PickupSpell(585) end }))
    T.falsy(Pad.Clearing())
    Pad.EndBind()
    _G.PickupAction = savedPick
    f:Hide()
    _G.C_GamepadUI, _G.GamepadMainActionBarFrame = nil, nil
    clearAll()
end)

T.test("pad bind: B on the top bar cancels, and a fight or the window closing ends the prompt", function()
    local DUI = stub.Load()
    fresh(strict(true))
    stub.ActionSlots({})
    padBars(200)
    local Pad = DUI.Pad
    local f = DUI.Win.New({ name = "PadTestBindB", title = "Test" })
    f:Show()
    stub.RunTimers()
    local spec = { name = "Smite", pickup = function() C_Spell.PickupSpell(585) end }
    T.truthy(Pad.BindAction(spec))
    stub.PressKey("PAD2")
    T.eq(Pad.prompt, nil, "B cancels")
    T.eq(next(stub.slots), nil, "nothing placed")
    T.truthy(Pad.BindAction(spec))
    f:Hide()
    T.eq(Pad.prompt, nil, "the window closing ends it")
    T.eq(stub.overrides.PAD1, nil)
    f:Show()
    stub.RunTimers()
    T.truthy(Pad.BindAction(spec))
    stub.SetRestriction("Combat", true)
    T.eq(Pad.prompt, nil, "a fight ends it")
    T.eq(stub.overrides.PAD1, nil, "the bars are the player's again")
    stub.SetRestriction("Combat", false)
    f:Hide()
    _G.C_GamepadUI, _G.GamepadMainActionBarFrame = nil, nil
    clearAll()
end)

T.test("pad bind: picked in a dropdown, the prompt stays as the menu closes and the window gets the D-pad back", function()
    local DUI = stub.Load()
    local m = strict(true)
    function m:HandlePopupShown() end
    function m:HandlePopupHide() end
    fresh(m)
    stub.ActionSlots({})
    padBars(200)
    local Pad = DUI.Pad
    local listeners = {}
    _G.EventRegistry = {
        RegisterCallback = function(_, event, fn) listeners[event] = fn end,
        TriggerEvent = function(_, event) if listeners[event] then listeners[event]() end end,
    }
    local f = DUI.Win.New({ name = "PadTestBindMenu", title = "Test" })
    f.padKeys = { { key = "X", label = "Bind", run = function() end } }
    f:Show()
    stub.RunTimers()
    local menu = CreateFrame("Frame", nil, UIParent)
    menu.padKeys = { { key = "A", label = "Pick", run = function() end } }
    Pad.Popup(menu)
    -- The game: the item's menu takes the D-pad from the window...
    f:UnfocusGamepad()
    menu:Show()
    menu:FocusGamepad()
    -- ...a few seconds go by in the menu...
    stub.Advance(5)
    -- ...the pick starts the prompt, then the menu closes and the window has it again.
    T.truthy(Pad.BindAction({ name = "Smite", pickup = function() C_Spell.PickupSpell(585) end }))
    menu:UnfocusGamepad()
    menu:Hide()
    f:FocusGamepad()
    -- In the same call the game sets its own keys for the window (LT and RT step
    -- between windows), then reports the change (RefreshFocus).
    SetOverrideBindingClick(UIParent, true, "PADLTRIGGER", "GameFocusPreviousFrame")
    SetOverrideBindingClick(UIParent, true, "PADRTRIGGER", "GameFocusNextFrame")
    EventRegistry:TriggerEvent("Gamepad.RefreshFrameFocus")
    T.truthy(Pad.prompt and Pad.prompt:IsShown(), "the prompt still waits")
    T.eq(stub.overrides.PAD3.click, Pad.BIND_BUTTON .. "5", "X is still a bar button")
    T.eq(stub.overrides.PADLTRIGGER.click, Pad.BIND_BUTTON .. "LT", "LT picks the prompt's bar again")
    T.eq(stub.overrides.PADRTRIGGER.click, Pad.BIND_BUTTON .. "RT")
    stub.keysDown.PADLTRIGGER = true
    stub.PressKey("PADLTRIGGER")
    stub.PressKey("PAD1")
    stub.keysDown.PADLTRIGGER = nil
    T.eq(stub.slots[200 + 11] and stub.slots[200 + 11].spellID, 585, "placed on LT's bar")
    T.eq(Pad.prompt, nil)
    T.eq(stub.overrides.PAD3.click, Pad.KEY_BUTTON .. "X", "the window's own X is back")
    -- A window that closed before the pick isn't the prompt's: opening it again ends the prompt.
    f:UnfocusGamepad()
    f:Hide()
    menu:Show()
    menu:FocusGamepad()
    T.truthy(Pad.BindAction({ name = "Smite", pickup = function() C_Spell.PickupSpell(585) end }))
    menu:UnfocusGamepad()
    menu:Hide()
    f:Show()
    f:FocusGamepad()
    T.eq(Pad.prompt, nil, "the prompt ends")
    f:Hide()
    _G.C_GamepadUI, _G.GamepadMainActionBarFrame, _G.EventRegistry = nil, nil, nil
    clearAll()
end)

T.test("pad: every window's Y opens a row's right-click menu, its left menu button the search", function()
    local DUI = stub.Load()
    fresh(strict(true))
    local f = DUI.Win.New({ name = "PadTestDefaults", title = "Test" })
    local box = DUI.Widgets.Input(f, { search = true })
    local row, plain = CreateFrame("Button", nil, f), CreateFrame("Button", nil, f)
    local menu
    row.lineSpec = { onRightClick = function(b) menu = b end }
    local at = plain
    _G.SmartNavigation = { GetCurrentButton = function() return at end, SetScrollFrameForFrame = function() end }
    f:Show()
    stub.RunTimers()
    T.eq(stub.overrides.PAD4, nil, "a stop without a menu leaves Y to the game")
    T.truthy(stub.overrides.PADBACK, "the search box is found")
    local focused = false
    box.SetFocus = function() focused = true end   -- the fake game's boxes never hold focus
    _G[stub.overrides.PADBACK.click]:Click()
    T.truthy(focused)
    at = row
    stub.RunTimers()
    T.truthy(stub.overrides.PAD4, "Y on a row with a menu")
    _G[stub.overrides.PAD4.click]:Click()
    T.eq(menu, row)
    f:Hide()
    clearAll()
end)

T.test("pad: X presses the page footer's main button on a window that doesn't bind X itself", function()
    local DUI = stub.Load()
    fresh(strict(true))
    local f = DUI.Win.New({ name = "PadTestFooter", title = "Test" })
    local foot = DUI.Win.Parts.Footer(f)
    local invited = 0
    local off = false
    local function paint() foot:Set({ { text = "Invite", primary = true, off = off, onClick = function() invited = invited + 1 end },
                                      { text = "Whisper", onClick = function() end } }) end
    paint()
    _G.SmartNavigation = { GetCurrentButton = function() return nil end, SetScrollFrameForFrame = function() end }
    f:Show()
    stub.RunTimers()
    T.truthy(stub.overrides.PAD3)
    local said = {}
    for _, row in ipairs(DUI.Pad.HintList(f)) do said[#said + 1] = row[2] end
    T.truthy(table.concat(said, "|"):find("Invite", 1, true))
    _G[stub.overrides.PAD3.click]:Click()
    T.eq(invited, 1)
    off = true
    paint()
    DUI.Pad.Refresh(f)
    T.eq(stub.overrides.PAD3, nil, "a main button that's off leaves X alone")
    f:Hide()
    f.padKeys = { { key = "X", label = "Own", run = function() end } }
    off = false
    paint()
    f:Show()
    stub.RunTimers()
    said = {}
    for _, row in ipairs(DUI.Pad.HintList(f)) do said[#said + 1] = row[2] end
    T.falsy(table.concat(said, "|"):find("Invite", 1, true), "a window's own X wins")
    f:Hide()
    clearAll()
end)

T.test("pad options: right and left go across to the setting beside a row; left of the first column, the page in the list", function()
    local DUI, pf = optionsOnPad()
    local jumps = {}
    _G.SMART_NAV_INPUT_DIRECTION = { RIGHT = { dirKey = "right" }, LEFT = { dirKey = "left" } }
    _G.SmartNavigation_AddJumpNavigationOverride = function(b, dir, to) jumps[b] = jumps[b] or {}; jumps[b][dir.dirKey] = to end
    _G.SmartNavigation_ClearJumpNavigationOverridesInDirection = function(b, dir) if jumps[b] then jumps[b][dir.dirKey] = nil end end
    local P = DUI.OptionsPanel
    local rows = P.PadRows()
    T.truthy(#rows >= 4, "rows in view")
    -- Two columns as the window lays them out: the fake game doesn't place
    -- frames inside a scroll frame, so each row gets its spot here.
    local spots = { { 100, 500 }, { 100, 470 }, { 500, 505 }, { 500, 440 } }
    for i = 1, 4 do
        local r, at = rows[i], spots[i]
        r.GetLeft = function() return at[1] end
        r.GetTop = function() return at[2] end
    end
    for i = 5, #rows do rows[i].GetLeft = function() return nil end end
    local a, b, c, d = rows[1], rows[2], rows[3], rows[4]
    a.OnSmartNavSelect()
    T.eq(jumps[a] and jumps[a].right, c, "right goes across to the nearest by height")
    T.eq(jumps[a] and jumps[a].left, P.PageButton("appearance"), "left goes back to the page in the list")
    a.OnSmartNavDeselect()
    b.OnSmartNavSelect()
    T.eq(jumps[b] and jumps[b].right, d)
    b.OnSmartNavDeselect()
    d.OnSmartNavSelect()
    T.eq(jumps[d] and jumps[d].left, b, "and back")
    T.eq(jumps[d] and jumps[d].right, nil, "nothing past the last column")
    d.OnSmartNavDeselect()
    local pb = P.PageButton("appearance")
    pb.OnSmartNavSelect()
    T.eq(jumps[pb].right, P.FirstStop(), "right from the page in the list enters it, like A")
    _G.SMART_NAV_INPUT_DIRECTION, _G.SmartNavigation_AddJumpNavigationOverride = nil, nil
    _G.SmartNavigation_ClearJumpNavigationOverridesInDirection = nil
    clearAll(); clearMarks()
end)

T.test("pad: a closing window tells the game as the fade starts, while still shown; caught and reopened, it's told again", function()
    local DUI = stub.Load()
    local m = strict(true)
    fresh(m)
    local f = DUI.Win.New({ name = "PadTestLeaving", title = "Test" })
    DUI.Win.Open(f)
    stub.RunTimers()
    T.eq(has(m, f), true)
    local shownWhenTold
    local hidden = m.FrameHidden
    function m:FrameHidden(frame) if frame == f then shownWhenTold = f:IsShown() end; return hidden(self, frame) end
    DUI.Win.Close(f)
    T.eq(shownWhenTold, true, "told before our Hide, so the game's own hide handler never runs under it")
    T.eq(has(m, f), false)
    DUI.Win.Open(f)   -- caught mid-fade
    T.eq(has(m, f), true, "listed again")
    DUI.Win.Close(f)
    stub.RunTimers()
    m.FrameHidden = hidden
    clearAll()
end)

-- The game's controller bars as /dui padbars read them in game: each button's
-- ID is its slot on the page shown, the top bar's face buttons 0.
local function realBars(first, page)
    local bars = {}
    local names = { "topBar", "leftBar", "rightBar", "bottomBar" }
    local id = first
    for b, name in ipairs(names) do
        local buttons = {}
        for i = 1, 8 do
            local slot = 0
            if not (b == 1 and i > 4) then slot = id; id = id + 1 end
            buttons[i] = { GetID = function() return slot end }
        end
        bars[name] = { GetActionButtonByIndex = function(_, i) return buttons[i] end }
    end
    _G.C_GamepadUI = { GetFirstGamepadActionStorageSlotIndex = function() return first end }
    _G.GamepadMainActionBarFrame = { PageUnit = { actionBars = bars, PageTracker = { currentPage = page } } }
end

T.test("pad bind: the slot is read off the game's own bar button, as in game: R2 is R2's bar", function()
    local DUI = stub.Load()
    local Pad = DUI.Pad
    realBars(181, 1)
    T.eq(Pad.SlotOf(1, 0, 1), 181)
    T.eq(Pad.SlotOf(1, 0, 6), nil, "the top bar's triangle holds nothing")
    T.eq(Pad.SlotOf(1, 1, 1), 185, "L2's bar")
    T.eq(Pad.SlotOf(1, 2, 6), 198, "R2 + triangle: R2's bar (193-200), not both triggers'")
    T.eq(Pad.SlotOf(1, 3, 1), 201, "both triggers")
    T.eq(Pad.SlotOf(2, 2, 6), 198 + 28, "another page: a page's slots on")
    realBars(181 + 28, 2)   -- the bars showing page 2: their IDs moved on
    T.eq(Pad.SlotOf(2, 2, 6), 226)
    T.eq(Pad.SlotOf(1, 2, 6), 198)
    _G.C_GamepadUI, _G.GamepadMainActionBarFrame = nil, nil
end)


T.test("pad bind: R2 lands on the stance bar the game lays over R2's bar, as in game; never on a pet's possess bar", function()
    local DUI = stub.Load()
    local Pad = DUI.Pad
    realBars(181, 1)
    local unit = GamepadMainActionBarFrame.PageUnit
    local function overBar(first, over)
        local b = { buttons = {} }
        for i = 1, 8 do local id = first + i - 1; b.buttons[i] = { GetID = function() return id end } end
        function b:GetActionButtonByIndex(i) return self.buttons[i] end
        -- The game's check: active, over this bar, on this page.
        function b:IsBarActivelyOverridingActionBar(bar) return bar == over end
        return b
    end
    local stance = overBar(273, unit.actionBars.rightBar)
    unit.overrideBars = { stance }
    T.eq(Pad.SlotOf(1, 2, 6), 278, "R2 + triangle: the stance bar's slot (seen in game: 273 on)")
    T.eq(Pad.SlotOf(1, 1, 6), 190, "L2 untouched")
    T.eq(Pad.SlotOf(2, 2, 6), 198 + 28, "another page: the plain R2 bar")
    local possess = overBar(11, unit.actionBars.topBar)
    unit.actionBars.possessBar = possess
    unit.overrideBars = { possess }
    T.eq(Pad.SlotOf(1, 0, 1), nil, "the possess bar holds pet actions: no spell goes there")
    _G.C_GamepadUI, _G.GamepadMainActionBarFrame = nil, nil
end)

T.test("pad: a taken box's button bar leaves as a fight starts, stays gone if it closes in the fight, and comes back after", function()
    local DUI = stub.Load()
    fresh(strict(true))
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(200, 300)
    f.padNoDefaults = true
    f:Show()
    DUI.Pad.Take(f)
    stub.RunTimers()
    local hints = DUI.Pad.hints
    T.truthy(hints and hints:IsShown(), "a bar while it's taken")
    stub.EnterCombat()
    stub.RunTimers()
    T.falsy(hints:IsShown(), "the controller is the action bars' in a fight")
    stub.LeaveCombat()
    stub.RunTimers()
    T.truthy(hints:IsShown(), "back once the fight ends, while it's still open")
    stub.EnterCombat()
    stub.RunTimers()
    f:Hide()
    DUI.Pad.Release(f)
    T.falsy(hints:IsShown(), "gone as it closes")
    stub.LeaveCombat()
    stub.RunTimers()
    -- Another window of ours open since login (the setup guide) may take the bar back.
    T.truthy(not hints:IsShown() or hints.owner ~= f, "closed in the fight: no bar left behind")
    T.eq(DUI.Pad.taken, nil)
    clearAll()
end)

T.test("pad: a box under a game footer puts its bar beside it, and leaves Back to the game's", function()
    local DUI = stub.Load()
    fresh(strict(true))
    local legend = CreateFrame("Frame", nil, UIParent)
    legend:SetSize(80, 30)
    legend:Show()
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(200, 300)
    f.padNoDefaults, f.padGameBack = true, true
    f.padHintsPlace = function(bar) bar:SetPoint("TOPRIGHT", legend, "TOPLEFT", -6, 0) end
    f:Show()
    DUI.Pad.Take(f)
    stub.RunTimers()
    T.eq(select(2, DUI.Pad.hints:GetPoint()), legend, "beside the game's footer")
    for _, row in ipairs(DUI.Pad.HintList(f)) do
        T.truthy(row[2] ~= (FRAME_ACTION_BACK or "Back"), "no second Back")
    end
    DUI.Pad.Release(f)
    clearAll()
end)

-- Opening the game's chat box from addon code hands its controller focus Daylight
-- UI's taint, and the game then refuses SetPreferredGamepadInteractTarget for
-- the rest of the session. These stand in for the game's chat calls and record
-- which ran.
local function chatWorld()
    local calls = {}
    local function rec(name) return function(...) calls[#calls + 1] = { name, ... } end end
    _G.ChatFrameUtil = { OpenChat = rec("OpenChat"), SendTell = rec("SendTell"), SendBNetTell = rec("SendBNetTell"),
        InsertLink = function(link) calls[#calls + 1] = { "InsertLink", link }; return false end }
    _G.C_ChatInfo = _G.C_ChatInfo or {}
    local send = _G.C_ChatInfo.SendChatMessage
    _G.C_ChatInfo.SendChatMessage = rec("SendChatMessage")
    _G.BNSendWhisper = rec("BNSendWhisper")
    local function opened()
        for _, c in ipairs(calls) do
            if c[1] == "OpenChat" or c[1] == "SendTell" or c[1] == "SendBNetTell" then return true end
        end
        return false
    end
    local function done()
        _G.ChatFrameUtil, _G.BNSendWhisper = nil, nil
        _G.C_ChatInfo.SendChatMessage = send
    end
    return calls, opened, done
end

T.test("pad chat: on a controller a whisper never opens the game's chat box; it's typed in Daylight UI's own and sent", function()
    local DUI = stub.Load()
    controller(true)
    local calls, opened, done = chatWorld()
    local W = DUI.Widgets
    local prompt = W.Prompt
    local accept
    W.Prompt = function(_, _, onAccept) accept = onAccept end
    DUI.Pad.Whisper({ name = "Arthas-Lordaeron" })
    T.falsy(opened(), "the game's box stays shut")
    T.truthy(accept, "asked for the message")
    accept("hi")
    T.deq(calls[#calls], { "SendChatMessage", "hi", "WHISPER", nil, "Arthas-Lordaeron" })
    DUI.Pad.Whisper({ bn = 7, name = "Jaina" })
    accept("hey")
    T.deq(calls[#calls], { "BNSendWhisper", 7, "hey" })
    T.falsy(opened())
    W.Prompt = prompt
    done(); clear()
end)

-- With a mouse too: opening the game's box from addon code leaves its last and
-- active box tainted for the session, and once a reply to a hidden name sticks,
-- every Enter then errors in the game's UpdateHeader. With no chat card to open,
-- Daylight UI's own box asks for the words.
T.test("pad chat: without a controller a whisper never opens the game's box either; Daylight UI's box asks", function()
    local DUI = stub.Load()
    controller(false)
    local calls, opened, done = chatWorld()
    local W = DUI.Widgets
    local prompt = W.Prompt
    local asked, accept
    W.Prompt = function(text, _, onAccept) asked, accept = text, onAccept end
    DUI.Pad.Whisper({ name = "Arthas" })
    T.falsy(opened(), "the game's box stays shut")
    T.truthy(asked and asked:find("Arthas", 1, true), "asked for the message to Arthas")
    accept("hi")
    T.deq(calls[#calls], { "SendChatMessage", "hi", "WHISPER", nil, "Arthas" })
    DUI.Pad.Whisper({ bn = 7, name = "Jaina" })
    accept("hey")
    T.deq(calls[#calls], { "BNSendWhisper", 7, "hey" })
    T.falsy(opened())
    -- The chat module's card takes it when it can.
    local to
    DUI.ChatWhisper = function(who) to = who; return true end
    asked = nil
    DUI.Pad.Whisper({ name = "Thrall" })
    T.eq(to and to.name, "Thrall", "the chat card got it")
    T.isnil(asked, "and no box asked")
    DUI.ChatWhisper = nil
    W.Prompt = prompt
    done(); clear()
end)

T.test("pad chat: sharing on a controller with no box open picks a channel instead of opening one", function()
    local DUI = stub.Load()
    controller(true)
    local calls, opened, done = chatWorld()
    local W = DUI.Widgets
    local openMenu = W.OpenMenu
    local keys, pick
    W.OpenMenu = function(_, k, _, _, onPick) keys, pick = k, onPick end
    local owner = CreateFrame("Button", nil, UIParent)
    DUI.Pad.Share("|Hitem:6948|h[Hearthstone]|h", owner)
    T.falsy(opened(), "the game's box stays shut")
    T.eq(keys and keys[1], "SAY")
    pick("SAY")
    T.deq(calls[#calls], { "SendChatMessage", "|Hitem:6948|h[Hearthstone]|h", "SAY" })
    -- A box already open takes the link, controller or not.
    keys = nil
    _G.ChatFrameUtil.InsertLink = function() return true end
    DUI.Pad.Share("|Hitem:6948|h[Hearthstone]|h", owner)
    T.falsy(keys, "no menu when it went in")
    W.OpenMenu = openMenu
    done(); clear()
end)

-- A controller player's report (quests): chat opened, over to another window to
-- link something, and Enter or Escape got "the game blocked
-- SetPreferredGamepadInteractTarget()". Going to the other window cleared the
-- box's focus; the game's InsertLink gave it back from inside Daylight UI's click,
-- so the chat's controller focus was taken under its taint. Every link goes
-- through DUI.InsertLink: Pad.Share, and Parts.ItemClick's Shift step.
T.test("pad chat: a link into a chat box the controller left never takes the box's focus", function()
    local DUI = stub.Load()
    controller(true)
    local chat = stub.GameChat()
    local link = "|Hitem:6948|h[Hearthstone]|h"
    chat.Open(); chat.box:SetText("look "); chat.Away()
    DUI.Pad.Share(link)
    T.eq(chat.box:GetText(), "look " .. link, "Pad.Share: the link went in")
    chat.Open(); chat.Enter()
    T.deq(chat.blocked, {}, "Pad.Share: nothing refused after sending")
    -- An item row's Shift-click goes through the game's HandleModifiedItemClick
    -- (ItemButtonTemplate.lua), whose link step is the same InsertLink.
    local was = { _G.IsModifiedClick, _G.HandleModifiedItemClick }
    _G.IsModifiedClick = function(k) return k == "CHATLINK" end
    _G.HandleModifiedItemClick = function(l)
        if IsModifiedClick("CHATLINK") and ChatFrameUtil.InsertLink(l) then return true end
        return false
    end
    chat.Open(); chat.Away()
    T.truthy(DUI.Win.Parts.ItemClick(link), "taken")
    T.eq(chat.box:GetText(), link, "Parts.ItemClick: the link went in")
    chat.Open(); chat.Enter()
    T.deq(chat.blocked, {}, "Parts.ItemClick: nothing refused after sending")
    -- The macro text has the keyboard: the game's insert puts it there, as before.
    local macro = CreateFrame("EditBox", "MacroFrameText", UIParent)
    local into
    macro.Insert = function(_, t) into = t end
    chat.Open(); chat.Away()
    macro:SetFocus()
    local insert = ChatFrameUtil.InsertLink
    ChatFrameUtil.InsertLink = function(l)
        if MacroFrameText:HasFocus() then MacroFrameText:Insert(l) return true end
        return insert(l)
    end
    T.truthy(DUI.InsertLink(link))
    T.eq(into, link, "into the macro, not the chat")
    macro:ClearFocus()
    _G.MacroFrameText = nil
    _G.IsModifiedClick, _G.HandleModifiedItemClick = was[1], was[2]
    chat.done(); clear()
end)

T.test("pad chat: sharing with a mouse and no box open picks a channel too, never opening the game's box", function()
    local DUI = stub.Load()
    controller(false)
    local calls, opened, done = chatWorld()
    local W = DUI.Widgets
    local openMenu = W.OpenMenu
    local keys, pick, opts
    W.OpenMenu = function(_, k, _, _, onPick, _, o) keys, pick, opts = k, onPick, o end
    DUI.Pad.Share("|Hitem:6948|h[Hearthstone]|h")
    T.falsy(opened(), "the game's box stays shut")
    T.eq(keys and keys[1], "SAY")
    T.truthy(opts and opts.atCursor, "with no owner it opens at the mouse")
    pick("SAY")
    T.deq(calls[#calls], { "SendChatMessage", "|Hitem:6948|h[Hearthstone]|h", "SAY" })
    W.OpenMenu = openMenu
    done(); clear()
end)

-- The world map, a game window on the controller's list, would keep the D-pad
-- through a fight. Only the map comes off: the game's pop-ups stay listed (they
-- keep where focus returns to), and the map goes back on once the fight is over.
T.test("pad: the world map comes off the controller's list for a fight and back on after; the game's pop-ups stay", function()
    local DUI = stub.Load()
    local m = strict(true)
    fresh(m)
    local oldMap = _G.WorldMapFrame
    local map = CreateFrame("Frame", nil, UIParent)
    local popup = CreateFrame("Frame", nil, UIParent)
    _G.WorldMapFrame = map
    m:FrameShown(map)             -- the game lists its own windows
    m:FrameShown(popup, true)
    stub.SetRestriction("Combat", true)
    stub.EnterCombat()
    T.eq(has(m, map), false, "the map is off the list for the fight")
    T.eq(has(m, popup), true, "a pop-up stays")
    T.eq(m.refused, 0)
    stub.SetRestriction("Combat", false)
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(has(m, map), true, "the map is back once the fight is over")
    T.eq(m.refused, 0)
    _G.WorldMapFrame = oldMap
    clearAll()
end)

-- A map alone on the list stays there: taking it off emptied the game's list
-- from addon code, the bindings went back to core, and the game refused its
-- own SetPreferredGamepadInteractTarget, then RunBinding and DescendStop as the
-- map was closed (a player's report, opening and closing the map a lot).
T.test("pad: a world map alone on the controller's list stays on it through a fight", function()
    local DUI = stub.Load()
    local m = strict(true)
    fresh(m)
    local oldMap = _G.WorldMapFrame
    local map = CreateFrame("Frame", nil, UIParent)
    _G.WorldMapFrame = map
    m:FrameShown(map)
    stub.SetRestriction("Combat", true)
    stub.EnterCombat()
    T.eq(has(m, map), true, "kept, as the game's own UI keeps it")
    T.eq(m.toCore, 0, "the game's list never emptied from addon code")
    T.eq(m.refused, 0)
    stub.SetRestriction("Combat", false)
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(has(m, map), true)
    T.eq(m.toCore, 0); T.eq(m.refused, 0)
    _G.WorldMapFrame = oldMap
    clearAll()
end)

T.test("pad: a world map closed in the fight isn't put back on the list", function()
    local DUI = stub.Load()
    local m = strict(true)
    fresh(m)
    local oldMap = _G.WorldMapFrame
    local map = CreateFrame("Frame", nil, UIParent)
    _G.WorldMapFrame = map
    m:FrameShown(map)
    m:FrameShown(CreateFrame("Frame", nil, UIParent), true)   -- a pop-up, so the map comes off
    stub.SetRestriction("Combat", true)
    stub.EnterCombat()
    map:Hide()
    stub.SetRestriction("Combat", false)
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(has(m, map), false)
    _G.WorldMapFrame = oldMap
    clearAll()
end)


-- A Whisper button and a menu's Whisper line: the mouse click lands on the
-- game's own name link laid over it, so the game opens its chat box set to
-- that person, and none of Daylight UI's code is on the stack while it does
-- (the box stays clean; a player wanted the chat box, not a separate window).
T.test("pad chat: a mouse Whisper is the game's own name link, with no Daylight UI code in the click", function()
    local DUI = stub.Load()
    controller(false)
    local got = {}
    local setItemRef = _G.SetItemRef
    _G.SetItemRef = function(link, _, button)
        got[#got + 1] = { link = link, button = button, game = (stub.gameClick or 0) > 0, addon = stub.AddonOnStack() }
    end
    local function linkOf(o) return string.match(o.text:GetText() or "", "^|H(.-)|h") end
    local b = CreateFrame("Button", nil, UIParent)
    b:SetSize(120, 26)
    local after = 0
    DUI.Pad.WhisperOver(b, { name = "Arthas" }, function() after = after + 1 end)
    local o = b.whisperOver
    T.truthy(o and o:IsShown(), "the game's link lies over the button")
    T.eq(linkOf(o), "player:Arthas")
    o.__scripts.OnHyperlinkClick(o, linkOf(o), o.text:GetText(), "LeftButton")
    T.eq(#got, 1, "the game's own link click")
    T.truthy(got[1].game, "run as the game's code")
    T.isnil(got[1].addon, "no Daylight UI code on the stack in the click")
    T.eq(after, 1, "after runs once the game has handled it")
    -- A Battle.net friend: the game's Battle.net name link.
    DUI.Pad.WhisperOver(b, { bn = 7, name = "Jaina" })
    T.eq(linkOf(o), "BNplayer:Jaina:7:0")
    -- On a controller the D-pad can't press a link: the button's own click runs.
    controller(true)
    DUI.Pad.WhisperOver(b, { name = "Arthas" })
    T.falsy(o:IsShown(), "no link on a controller")
    controller(false)
    DUI.Pad.WhisperOver(b, nil)
    T.falsy(o:IsShown(), "no one to whisper, no link")
    -- A menu's Whisper line gets it too, and the menu closes after the game's click.
    local W = DUI.Widgets
    local picked
    W.OpenMenu(b, { "whisper", "invite" }, { whisper = "Whisper", invite = "Invite" }, nil,
        function(k) picked = k end, nil, { whisper = { whisper = { name = "Thrall" } } })
    local H = require("helpers")
    local row, other = H.menuRowOf(W, "whisper"), H.menuRowOf(W, "invite")
    local ro = row and row.whisperOver
    T.truthy(ro and ro:IsShown(), "the Whisper line wears the link")
    T.eq(linkOf(ro), "player:Thrall")
    T.falsy(other.whisperOver and other.whisperOver:IsShown(), "other lines don't")
    ro.__scripts.OnHyperlinkClick(ro, linkOf(ro), ro.text:GetText(), "LeftButton")
    T.eq(got[#got].link, "player:Thrall")
    T.isnil(got[#got].addon, "no Daylight UI code on the stack in the click")
    T.isnil(W.menuOwner, "the menu closed")
    T.isnil(picked, "Daylight UI's own whisper didn't run as well")
    _G.SetItemRef = setItemRef
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    clear()
end)

T.test("pad: A on a reload question's Yes clicks the secure Reload, in any profile", function()
    local DUI = stub.Load()
    fresh(strict(true))
    local W = DUI.Widgets
    local at
    _G.SmartNavigation = { GetCurrentButton = function() return at end }
    for _, features in ipairs({ true, false }) do
        DUI.DB.General().padFeatures = features
        W.Ask({ key = "reload", text = "Reload now?", reload = true, onYes = function() end })
        stub.RunTimers()
        at = _G.DaylightUIAsk.foot.buttons[1]
        stub.RunTimers()
        local o = stub.overrides.PAD1
        local who = features and "the Gamepad profile" or "another profile"
        T.truthy(o, who .. ": A is the secure Reload's")
        local s = o and _G[o.click]
        T.eq(s and s:GetAttribute("type"), "click", who)
        T.eq(s and s:GetAttribute("clickbutton"), _G.DaylightUIAskReload, who)
        W.Answer(false)
        stub.RunTimers()
        at = nil
    end
    W.Ask({ key = "plain", text = "Something else?", onYes = function() end })
    stub.RunTimers()
    at = _G.DaylightUIAsk.foot.buttons[1]
    stub.RunTimers()
    T.isnil(stub.overrides.PAD1, "a question that doesn't reload: the footer's Yes, as before")
    W.Answer(false)
    stub.RunTimers()
    DUI.DB.General().padFeatures = false
    clearAll()
end)

T.test("a held D-pad side steps at once, repeats after a wait, and stops when let go", function()
    local DUI = stub.Load()
    controller(true)
    local seen = {}
    local fn = function(dir) seen[#seen + 1] = dir end
    DUI.Pad.HoldSides(fn)
    local right = _G[DUI.Pad.SIDE_RIGHT]
    local function tick(dt) stub.RunOnUpdate(DUI.RepeatDriver(), dt) end
    right:GetScript("OnClick")(right, "LeftButton", true)
    T.eq(#seen, 1, "one step at once")
    tick(DUI.Pad.REPEAT_WAIT / 2)
    T.eq(#seen, 1, "nothing more before the wait")
    tick(DUI.Pad.REPEAT_WAIT)
    tick(DUI.Pad.REPEAT_EVERY)
    T.eq(#seen, 3, "then once each beat")
    T.eq(seen[3], 1)
    right:GetScript("OnClick")(right, "LeftButton", false)
    T.falsy(DUI.RepeatDriver():IsShown(), "let go: nothing runs while idle")
    tick(1)
    T.eq(#seen, 3)
    -- Giving the sides back mid-hold ends it too.
    right:GetScript("OnClick")(right, "LeftButton", true)
    DUI.Pad.FreeSides(fn)
    tick(1)
    T.eq(#seen, 4)
    T.falsy(DUI.RepeatDriver():IsShown())
    clear()
end)

T.test("pad bind: the collections poll runs only while the journal is open, and gives Y back once it closes", function()
    local DUI = stub.Load()
    fresh(strict(true))
    local Pad = DUI.Pad
    local poll = Pad.CollectionPoll
    T.truthy(poll, "built at login")
    T.falsy(poll:IsShown(), "nothing runs before the journal exists")
    -- The journal loads on demand, after login.
    local journal = CreateFrame("Frame", "CollectionsJournal", UIParent)
    journal:Hide()
    local row = CreateFrame("Button", nil, journal)
    row.index, row.spellID = 3, 458
    local savedJ, savedNav = _G.C_MountJournal, _G.SmartNavigation
    _G.C_MountJournal = {
        GetDisplayedMountInfo = function(i) if i == 3 then return "Horse", 458, "horse-icon", false, true, 0, false, false, nil, false, true, 7 end end,
        Pickup = function() end,
    }
    _G.SmartNavigation = { GetCurrentButton = function() return row end }
    stub.FireEvent("ADDON_LOADED", "Blizzard_Collections")
    T.falsy(poll:IsShown(), "still idle while the journal is closed")
    journal:Show()
    T.truthy(poll:IsShown(), "runs once the journal opens")
    stub.RunOnUpdate(poll, 1)
    T.eq(stub.overrides.PAD4 and stub.overrides.PAD4.click, Pad.COLLECTION_BIND, "Y is the bind")
    journal:Hide()
    stub.RunOnUpdate(poll, 1)
    T.eq(stub.overrides.PAD4, nil, "Y is the game's again")
    T.falsy(poll:IsShown(), "and the poll stops")
    _G.CollectionsJournal = nil
    _G.C_MountJournal, _G.SmartNavigation = savedJ, savedNav
    stub.RunTimers()
    clearAll()
end)

T.test("pad bind: Y on a collected mount in the game's collections brings up the bind prompt, with its hint", function()
    local DUI = stub.Load()
    fresh(strict(true))
    stub.ActionSlots({})
    padBars(200)
    local Pad = DUI.Pad
    local journal = CreateFrame("Frame", "CollectionsJournal", UIParent)
    journal:Show()
    local row = CreateFrame("Button", nil, journal)
    row.index, row.spellID = 3, 458
    local icon = CreateFrame("Button", nil, row)
    local collected = true
    local savedJ, savedNav, savedPlace = _G.C_MountJournal, _G.SmartNavigation, _G.PlaceAction
    _G.C_MountJournal = {
        GetDisplayedMountInfo = function(i) if i == 3 then return "Horse", 458, "horse-icon", false, true, 0, false, false, nil, false, collected, 7 end end,
        GetMountInfoByID = function(id) if id == 7 then return "Horse", 458 end end,
        Pickup = function(i) if i == 3 then stub.cursor = { "mount", 7 } end end,
    }
    local placed
    _G.PlaceAction = function(slot)
        if stub.cursor and stub.cursor[1] == "mount" then placed = { slot, stub.cursor[2] } end
        return savedPlace(slot)
    end
    local at = icon
    _G.SmartNavigation = { GetCurrentButton = function() return at end }
    Pad.CollectionKey()
    T.eq(stub.overrides.PAD4 and stub.overrides.PAD4.click, Pad.COLLECTION_BIND, "Y is the bind")
    -- The hint bar says so, under the journal, as in the bags.
    T.truthy(Pad.hints and Pad.hints:IsShown(), "the hint bar shows")
    T.eq(Pad.hints.owner, Pad.CollectionHints)
    T.eq(Pad.hints.pieces[1].text:GetText(), CONTEXT_ACTION_LABEL_BIND_TO_GAMEPAD_ACTION_BAR or DUI.L["Bind"])
    stub.PressKey("PAD4")
    T.truthy(Pad.prompt, "the prompt is up")
    T.eq(Pad.prompt.name:GetText(), "Horse")
    stub.keysDown.PADLTRIGGER = true
    stub.PressKey("PAD1")
    stub.keysDown.PADLTRIGGER = nil
    T.deq(placed, { 211, 7 }, "the mount on LT's face down button")
    T.falsy(Pad.prompt)
    -- Not collected, or away from the collections: Y stays the game's.
    collected = false
    Pad.CollectionKey(true)
    T.eq(stub.overrides.PAD4, nil)
    collected = true
    Pad.CollectionKey()
    T.truthy(stub.overrides.PAD4)
    at = CreateFrame("Button", nil, UIParent)
    Pad.CollectionKey()
    T.eq(stub.overrides.PAD4, nil)
    stub.RunTimers()
    T.falsy(Pad.hints:IsShown(), "and the hint bar goes with it")
    journal:Hide()
    _G.CollectionsJournal = nil
    _G.C_MountJournal, _G.SmartNavigation, _G.PlaceAction = savedJ, savedNav, savedPlace
    _G.C_GamepadUI, _G.GamepadMainActionBarFrame = nil, nil
    clearAll()
end)
