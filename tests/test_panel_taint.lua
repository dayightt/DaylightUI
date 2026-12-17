local stub = require("stub")

-- The game's panel manager (UIParentPanelManager.lua). ShowUIPanel and HideUIPanel
-- hand their work to FramePositionDelegate through SetAttribute, and its handler
-- runs in the caller's taint. It writes down which window holds each side of the
-- screen (SetUIPanel: self.left, self.center...). Called from addon code, those
-- fields keep the addon's taint, and the game's next ShowUIPanel reads every one
-- of them first (RepairUIPanelState), so the window it opens runs its OnShow
-- tainted. The world map's OnShow places its quest pins, and the pin's
-- SetPassThroughButtons refuses tainted code even out of a fight: a player pressed
-- M in the open world and got "AddOn 'DaylightUI' tried to call the protected
-- function 'Button:SetPassThroughButtons()'".
--
-- A window hidden with a plain Hide stays in its slot, and the game's next
-- ShowUIPanel clears that itself, in its own run. So Daylight UI never calls the
-- panel functions on a game window; this watches the ones each world fakes.

local P = {}

local function fromAddon() return (stub.inSecure or 0) == 0 and (stub.inGame or 0) == 0 end

-- Wraps the panel calls the world installed (or a plain Show/Hide where it has
-- none) and notes the first one Daylight UI's code made that reaches the panel
-- manager: the game returns early from HideUIPanel on a hidden window and from
-- ShowUIPanel on a shown one.
function P.Watch()
    P.by = nil
    local function wrap(name, plain)
        local real = _G[name]
        _G[name] = function(f, ...)
            local reaches = f and f:IsShown() == (name == "HideUIPanel")
            if reaches and fromAddon() and not P.by then P.by = name .. "(" .. tostring(f:GetName()) .. ")" end
            if real then return real(f, ...) end
            return plain(f)
        end
    end
    wrap("HideUIPanel", function(f) if f then f:Hide() end end)
    wrap("ShowUIPanel", function(f) if f then f:Show() end end)
    -- The game's ToggleCharacter (charworld) reaches these when it opens or closes
    -- the window; a page switch on an open one doesn't.
end

-- The game's M key: a secure ShowUIPanel of the map, run tainted when the panel
-- manager holds Daylight UI's taint. The map's quest pin then calls the protected
-- SetPassThroughButtons. Returns the blocked call, or nil.
function P.PressM()
    if P.by then return "ADDON_ACTION_BLOCKED: Button:SetPassThroughButtons() after " .. P.by end
    return nil
end

local function frame(n)
    for _ = 1, n or 1 do
        stub.RunTimers()
        DaylightUI.Win.Followers.Tick()
        local d = DaylightUI.Win.Feel.Driver()
        if d then stub.RunOnUpdate(d, 1 / 30) end
        local m = DaylightUI.Motion.Driver()
        if m then stub.RunOnUpdate(m, 1 / 30) end
    end
end

-- Each window: load its world, open it the game's way, then close it with
-- Daylight UI's own X (Close). The game's window must close with it.
local CASES = {
    { name = "social", world = "socialworld", ns = "social", game = "SocialUIFrame",
      open = function(W) W.Toggle() end },
    { name = "profession", world = "craftworld", ns = "craft", game = "ProfessionsFrame",
      open = function(W) W.Open(197) end },
    { name = "group finder", world = "lfgworld", ns = "lfg", game = "LFGParentFrame",
      open = function(W) W.Toggle(1) end },
    { name = "Legacy", world = "legacyworld", ns = "legacy", game = "LegacySystemFrame",
      open = function(W) W.Toggle() end },
    { name = "mailbox", world = "mailworld", ns = "mail", game = "MailFrame",
      open = function(W) W.Open() end },
    { name = "mailbox with a letter open", world = "mailworld", ns = "mail", game = "MailFrame",
      open = function(W) W.Open(); _G.OpenMailFrame:Show() end },
}

for _, case in ipairs(CASES) do
    T.test("panel taint: closing the " .. case.name .. " window leaves the world map's opening clean", function()
        local W = require(case.world)
        stub.Load({ before = W.world() })
        local ns = stub[case.ns]
        case.open(W)
        frame(20)
        local g = _G[case.game]
        T.truthy(ns.Window.frame and DaylightUI.Win.IsOpen(ns.Window.frame), "ours opened")
        T.truthy(g:IsShown(), "the game's window is open, out of sight")
        P.Watch()
        ns.Window.Close()
        frame(20)
        T.falsy(g:IsShown(), "the game's window closed with ours")
        T.isnil(P.PressM(), "M afterwards")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

T.test("panel taint: closing the guild window leaves the world map's opening clean", function()
    local GW = require("guildworld")
    stub.Load({ before = GW.world({}) })
    local ns = stub.guild
    ns.Data.Start()
    GW.ClubsLoad()
    GW.Toggle()
    frame(20)
    local g = _G.CommunitiesFrame
    T.truthy(DaylightUI.Win.IsOpen(ns.Window.frame), "ours opened")
    T.truthy(g:IsShown())
    P.Watch()
    ns.Window.Close()
    frame(20)
    T.falsy(g:IsShown(), "the game's window closed with ours")
    T.isnil(P.PressM(), "M afterwards")
end)

T.test("panel taint: closing the character window leaves the world map's opening clean", function()
    local CW = require("charworld")
    stub.Load({ before = CW.world({}), character = true })
    local ns = stub.character
    stub.inSecure = stub.inSecure + 1
    ToggleCharacter("PaperDollFrame")   -- C, the game's own key
    stub.inSecure = stub.inSecure - 1
    frame(20)
    T.truthy(CharacterFrame:IsShown())
    P.Watch()
    ns.Follow.Close()
    frame(20)
    T.falsy(CharacterFrame:IsShown(), "the game's window closed with ours")
    T.isnil(P.PressM(), "M afterwards")
end)

T.test("panel taint: the game menu's Daylight UI button leaves the world map's opening clean", function()
    local DUI = stub.Load({ login = false })
    _G.ADDONS = "AddOns"
    local menu = CreateFrame("Frame", "GameMenuFrame", UIParent)
    local active = {}
    menu.buttonPool = { EnumerateActive = function() local i = 0 return function() i = i + 1 return active[i] end end }
    function menu:AddButton(text, fn)
        local b = CreateFrame("Button", nil, self)
        b:SetText(text)
        b:SetScript("OnClick", fn)
        active[#active + 1] = b
        return b
    end
    function menu:MarkDirty() end
    function menu:InitButtons() active = {}; self:AddButton("Options"); self:AddButton("AddOns") end
    menu:Hide()
    menu:SetScript("OnShow", function(self) self:InitButtons() end)
    stub.FireEvent("PLAYER_LOGIN")
    menu:Show()
    P.Watch()
    active[#active]:Click()
    T.falsy(menu:IsShown(), "a click closes the menu")
    T.truthy(DUI.OptionsPanel.IsShown(), "and opens the options")
    T.isnil(P.PressM(), "M afterwards")
end)

-- Opening the character window from Daylight UI's own code: a bag's currency,
-- a data text, the reopen after a fight, the currency transfer.
local function charWorld(spec)
    local CW = require("charworld")
    stub.Load({ before = CW.world(spec or {}), character = true })
    frame(5)
    return stub.character
end

-- Lets the character window follow and finish fading.
local function settle(ns)
    ns.Follow.Tick()
    frame(5)
    if ns.window then stub.FinishFade(ns.window) end
end

local function pressC(ns, page)
    stub.inSecure = stub.inSecure + 1
    ToggleCharacter(page or "PaperDollFrame")
    stub.inSecure = stub.inSecure - 1
    settle(ns)
end

local function open(ns) return ns.window ~= nil and ns.window:IsShown() == true end

T.test("panel taint: a page asked for from Daylight UI's code (a bag's currency) never runs the panel manager", function()
    local ns = charWorld()
    local F = ns.Follow
    -- Shut: Daylight UI's window opens on the page by itself.
    P.Watch()
    T.truthy(F.TogglePage("TokenFrame"), "done")
    settle(ns)
    T.isnil(P.PressM(), "opened from shut")
    T.truthy(open(ns), "the character window opened")
    T.eq(ns.window.current, "currency", "on the Currency page")
    -- Asked again: it closes.
    T.truthy(F.TogglePage("TokenFrame"))
    settle(ns)
    T.falsy(open(ns), "a second click closes it")
    T.isnil(P.PressM(), "closed alone")
    -- Open the game's way on another page: the click switches the page.
    pressC(ns, "PaperDollFrame")
    P.Watch()
    T.truthy(F.TogglePage("TokenFrame"))
    settle(ns)
    T.eq(CharacterFrame.activeSubframe, "TokenFrame", "the game's page switched")
    T.eq(ns.window.current, "currency")
    T.isnil(P.PressM(), "page switch")
    -- Already on it: closes both.
    T.truthy(F.TogglePage("TokenFrame"))
    settle(ns)
    T.falsy(CharacterFrame:IsShown(), "the game's window closed")
    T.falsy(open(ns))
    T.isnil(P.PressM(), "closed from open")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("panel taint: C pressed in a fight after the X leaves the window open after it without the panel manager", function()
    local ns = charWorld()
    local F = ns.Follow
    pressC(ns)
    T.truthy(open(ns))
    stub.EnterCombat()
    F.Close()                 -- the X in combat: this one shuts, the game's waits
    settle(ns)
    pressC(ns)                  -- C: the game's hidden window closes, the player wanted it open
    T.falsy(CharacterFrame:IsShown())
    T.truthy(open(ns), "opened at once")
    P.Watch()
    stub.LeaveCombat()
    settle(ns)
    T.isnil(P.PressM(), "after the fight")
    T.truthy(open(ns), "still open after the fight")
    -- C again opens the game's (out of sight), and the two agree.
    pressC(ns)
    T.truthy(CharacterFrame:IsShown())
    T.truthy(open(ns))
    pressC(ns)
    T.falsy(CharacterFrame:IsShown())
    T.falsy(open(ns), "and close together")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("panel taint: the currency transfer never opens a shut game window from Daylight UI's code", function()
    local ns = charWorld()
    local F = ns.Follow
    -- Opened alone (a bag's currency): the game's window is shut.
    F.TogglePage("TokenFrame")
    settle(ns)
    P.Watch()
    T.falsy(F.Unpark("TokenFrame"), "no transfer from a shut game window")
    T.falsy(CharacterFrame:IsShown())
    T.isnil(P.PressM(), "transfer from shut")
    F.Close()
    settle(ns)
    -- Opened the game's way: the game's window comes on screen on its page.
    pressC(ns, "PaperDollFrame")
    P.Watch()
    T.truthy(F.Unpark("TokenFrame"), "the transfer")
    T.eq(CharacterFrame.activeSubframe, "TokenFrame")
    T.truthy(CharacterFrame:IsShown())
    T.isnil(P.PressM(), "transfer from open")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- GetUIPanel names the window holding a side of the screen without asking whether
-- it's shown, and only HideUIPanel (or the next ShowUIPanel) clears it. A mouse look
-- addon that frees the mouse while GetUIPanel("left") answers couldn't lock it again
-- after a click on a Daylight UI window's X. Closed by its key, it could: the game's
-- own code ran. A frame left over the spot where the X was would do the same.
local function panels(g, broken)
    P.Watch()
    local slot = g
    local hide = _G.HideUIPanel
    _G.HideUIPanel = function(f) if f == slot then slot = nil end return hide(f) end
    _G.GetUIPanel = function(key) return key == "left" and slot or nil end
    stub.onReset[#stub.onReset + 1] = function() _G.GetUIPanel = nil end
    -- The game's X (UIPanelCloseButton_OnClick).
    g.CloseButton = g.CloseButton or CreateFrame("Button", nil, g)
    g.CloseButton:SetScript("OnClick", function(self) if not broken then _G.HideUIPanel(self:GetParent()) end end)
end

-- The player's mouse goes onto the X and whatever lies over it takes the mouse.
local function cover() return _G.DaylightUIWindowClose end
local function onto(x)
    x.GetLeft = function() return 500 end
    x.GetBottom = function() return 600 end
    stub.MouseEnter(x)
    local b = cover()
    if b and b:IsShown() then stub.MouseEnter(b) end
end
local function press(x)
    local b = cover()
    if b and b:IsShown() then stub.SecureClick(b, "LeftButton") else x:Click() end
end

local function openSocial()
    local W = require("socialworld")
    stub.Load({ before = W.world() })
    W.Toggle()
    frame(20)
    return stub.social.Window.frame, _G.SocialUIFrame
end

T.test("panel taint: after a click on the character window's X the game counts no window as open", function()
    local ns = charWorld()
    pressC(ns)
    T.truthy(open(ns))
    panels(CharacterFrame)
    T.eq(GetUIPanel("left"), CharacterFrame, "open: the game says so")
    local x = ns.window.close
    onto(x)
    press(x)
    settle(ns)
    T.falsy(CharacterFrame:IsShown(), "the game's window closed")
    T.falsy(open(ns), "and Daylight UI's")
    T.isnil(GetUIPanel("left"), "the side of the screen is free again")
    T.isnil(P.PressM(), "and no Daylight UI code touched the panel manager")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("panel taint: a click on a kit window's X frees the game's side and leaves nothing under a still mouse", function()
    local f, g = openSocial()
    panels(g)
    local x = f.close
    onto(x)
    press(x)
    T.isnil(GetUIPanel("left"), "free at once")
    T.falsy(DaylightUI.Win.IsOpen(f), "closing")
    T.falsy(cover():IsShown(), "nothing over the X any more")
    -- The button went from under the mouse, so the fading X gets the mouse again.
    stub.MouseEnter(x)
    T.falsy(cover():IsShown(), "it doesn't come back while the window fades")
    frame(30)
    T.falsy(f:IsShown(), "faded out")
    T.falsy(g:IsShown())
    T.falsy(cover():IsShown())
    T.isnil(P.PressM(), "M afterwards")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("panel taint: the button over a window's X covers all of it, and goes with the window, its size or a fight", function()
    local f, g = openSocial()
    panels(g)
    local x, W = f.close, DaylightUI.Widgets
    onto(x)
    local b = cover()
    T.truthy(b and b:IsShown())
    T.near(b:GetWidth(), W.CLOSE + W.CLOSE_REACH_LEFT + W.CLOSE_REACH, 0.01, "as wide as the X takes clicks")
    T.near(b:GetHeight(), W.CLOSE + 2 * W.CLOSE_REACH, 0.01)
    -- A page of another size: the X moved from under the mouse.
    f:GetScript("OnSizeChanged")(f, 500, 500)
    T.falsy(b:IsShown(), "resized")
    onto(x)
    T.truthy(b:IsShown())
    stub.EnterCombat()
    T.falsy(b:IsShown(), "a fight starts")
    onto(x)
    T.falsy(b:IsShown(), "and none in it")
    stub.LeaveCombat()
    onto(x)
    T.truthy(b:IsShown())
    -- Closed by its key with the mouse still on the X.
    stub.inSecure = stub.inSecure + 1
    HideUIPanel(g)
    stub.inSecure = stub.inSecure - 1
    frame(30)
    T.falsy(f:IsShown())
    T.falsy(b:IsShown(), "closed by its key")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("panel taint: a window's X still closes both windows when the game's X does nothing", function()
    local f, g = openSocial()
    panels(g, true)
    onto(f.close)
    press(f.close)
    frame(30)
    T.falsy(f:IsShown())
    T.falsy(g:IsShown())
    T.isnil(P.PressM())
end)

-- The rest of the windows (spellbook, inspect, the settings link) have no world
-- here that opens them cheaply; this reads every shipped file instead. The game's
-- toggles end in the panel calls too (ToggleFriendsFrame, ToggleWorldMap and
-- OpenWorldMap through ShowUIPanel). C_Map.OpenWorldMap is left out: it fires
-- WORLD_MAP_OPEN, and the map's own handler opens it.
local PANEL_CALLS = { "HideUIPanel", "ShowUIPanel", "ToggleUIPanel", "SetUIPanelShown", "ToggleFriendsFrame",
                      "ToggleSocialUI", "ToggleWorldMap", "OpenWorldMap", "ToggleGuildFrame", "ToggleQuestLog" }
T.test("panel taint: no shipped file calls the game's panel functions on a game window", function()
    local out = {}
    local list = io.popen('git ls-files "*.lua"')
    for path in list:lines() do
        if not path:find("^tests/") and not path:find("^Libs/") and not path:find("^tools/") and not path:find("^DaylightUI_Dev/") then
            local n = 0
            for line in io.lines(path) do
                n = n + 1
                local code = " " .. line:gsub("%-%-.*$", "")
                for _, fn in ipairs(PANEL_CALLS) do
                    if code:find("[^%w_:.]" .. fn .. "%s*%(") or code:find("_G%." .. fn .. "[^%w_]") then
                        out[#out + 1] = path .. ":" .. n .. " " .. fn
                    end
                end
                -- ToggleCharacter only switches the page of an open window (onlyShow).
                local bad = code:find("_G%.ToggleCharacter[^%w_]") or code:find("[^%w_:.]ToggleCharacter%s*,")
                for args in code:gmatch("[^%w_:.]ToggleCharacter%s*(%b())") do
                    if not args:find(",%s*true%s*%)$") then bad = true end
                end
                if bad then out[#out + 1] = path .. ":" .. n .. " ToggleCharacter" end
            end
        end
    end
    list:close()
    T.eq(table.concat(out, "\n"), "")
end)
