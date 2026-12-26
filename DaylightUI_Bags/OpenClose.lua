-- Opening and closing. The game still decides: its bag windows are parented to
-- a hidden frame, so they keep opening and closing as usual, out of sight. After
-- each of its open/close/toggle functions and its close-all-bags event, this bag
-- is shown if the game has any bag open. Closing this one closes the game's too,
-- so they never disagree.
--
-- Nothing of the game's is replaced (that would taint it), only followed. A frame
-- under a hidden parent never gets OnShow, so the functions are followed rather
-- than the frames.

local _, ns = ...
local DUI = DaylightUI

local OC = {}
ns.OpenClose = OC

-- ToggleBackpack_Combined is the controller radial's Bags: it closes the game's
-- combined bag with a bare Hide, which nothing else reports.
OC.FUNCTIONS = { "OpenAllBags", "CloseAllBags", "ToggleAllBags", "OpenBackpack", "CloseBackpack",
                 "ToggleBackpack", "OpenBag", "CloseBag", "ToggleBag", "ToggleBackpack_Combined" }

OC.hidden = CreateFrame("Frame")
OC.hidden:Hide()

-- The game's bag windows: the combined one and one per bag, keyring included.
-- Forever's bank uses tabs, not bag windows, so none of these is the bank.
function OC.GameWindows()
    local out = {}
    if _G.ContainerFrameCombinedBags then out[#out + 1] = _G.ContainerFrameCombinedBags end
    for i = 1, NUM_CONTAINER_FRAMES or 13 do
        local f = _G["ContainerFrame" .. i]
        if f then out[#out + 1] = f end
    end
    return out
end

function OC.AnyOpen()
    if type(IsAnyBagOpen) == "function" then
        local ok, open = pcall(IsAnyBagOpen)
        if ok then return open and true or false end
    end
    for _, f in ipairs(OC.GameWindows()) do
        if f:IsShown() then return true end
    end
    return false
end

-- The game announces a bag opening or closing from each window's OnShow/OnHide,
-- which never run under the hidden parent. Don't announce it on their behalf:
-- calling EventRegistry:TriggerEvent from addon code runs the game's listeners
-- tainted (taint.log blames DaylightUI_Bags in its controller code, then action
-- buttons error in the next fight). The cost: the bag buttons don't light up for
-- an open bag, and OC.FollowTutorials moves the bag tutorials on instead.

local function parked(region)
    while type(region) == "table" and region.GetParent do
        if region == OC.hidden then return true end
        region = region:GetParent()
    end
    return false
end

-- Where a help tip aimed at one of the game's item buttons should go: the same
-- slot here, or the bag itself when that slot is merged into a stack.
local function spotFor(bag, slot)
    local set = ns.Bags and ns.Bags.buttons[bag]
    local btn = set and set[slot]
    if btn and btn:IsVisible() then return btn end
    return ns.window
end

local function ourSpot(region)
    return spotFor(region.GetBagID and region:GetBagID(), region:GetID())
end

-- The game's help tips point at its hidden item buttons. Re-show them on these
-- slots through the game's own HelpTip.
function OC.MoveTips()
    local pool = HelpTip and HelpTip.framePool
    if not pool then return end
    local moving
    for tip in pool:EnumerateActive() do
        if tip.info and parked(tip.relativeRegion) then
            moving = moving or {}
            moving[#moving + 1] = { tip:GetParent(), tip.info, ourSpot(tip.relativeRegion) }
        end
    end
    for _, m in ipairs(moving or {}) do
        HelpTip:Hide(m[1], m[2].text)
        HelpTip:Show(m[1], m[2], m[3])
    end
end

-- The game's bag tutorials: a box with no button says to open your bag, then one
-- with an X points at the item. Only the game's "a bag opened" signal moves the
-- first to the second, so with its windows parked the first box stayed up for
-- good. The second step is shown from here instead, with the same words and spot,
-- and its X saves the same "done" mark. Listed by the game's own tutorial name.
local TUTORIALS = {
    TutorialReagentBag = {
        open = "TUTORIAL_REAGENT_BAG_STEP_1", item = "TUTORIAL_REAGENT_BAG_STEP_2",
        kind = function() return 1, 11 end,   -- a container, of the reagent kind
        mark = function() return "closedInfoFrames", LE_FRAME_TUTORIAL_EQUIP_REAGENT_BAG end,
        done = function() return (C_Container.GetContainerNumSlots(Enum.BagIndex.ReagentBag) or 0) > 0 end,
    },
    -- Retail's housing decor. The game marks it done by itself when the item is used.
    TutorialItemAcquisition = {
        open = "HOUSING_OPEN_BAGS_TUTORIAL_TEXT", item = "HOUSING_USE_ITEM_TUTORIAL_TEXT",
        kind = function() return Enum.ItemClass.Housing, Enum.ItemHousingSubclass.Decor end,
        mark = function() return HOUSING_TUTORIAL_CVAR_BITFIELD, Enum.FrameTutorialAccount.HousingItemAcquisition end,
    },
}

-- Tutorial name -> the one being followed: parent, tip (the second step), and
-- first/region (the first step and what it points at, when that's what was up).
local following = {}

local function markDone(t)
    local cvar, bit = t.mark()
    if cvar and bit then SetCVarBitfield(cvar, bit, true) end
end

local function isDone(t)
    local cvar, bit = t.mark()
    if cvar and bit and GetCVarBitfield(cvar, bit) then return true end
    if not (t.done and t.done()) then return false end
    markDone(t)
    return true
end

-- The slot holding the tutorial's item. One on the cursor doesn't count: the box
-- would be in the way of where it's going.
local function tutorialItem(t)
    local class, subclass = t.kind()
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.hyperlink and not info.isLocked then
                local _, _, _, _, _, c, s = C_Item.GetItemInfoInstant(info.hyperlink)
                if c == class and s == subclass then return bag, slot end
            end
        end
    end
end

local function secondStep(system, t)
    return {
        text = _G[t.item],
        buttonStyle = HelpTip.ButtonStyle.Close,
        targetPoint = HelpTip.Point.LeftEdgeCenter,
        alignment = HelpTip.Alignment.Center,
        system = system,
        onAcknowledgeCallback = function()
            following[system] = nil
            markDone(t)
        end,
    }
end

function OC.FollowTutorials()
    local pool = HelpTip and HelpTip.framePool
    if not pool then return end
    local open = ns.window and ns.window:IsShown()
    if open then
        for tip in pool:EnumerateActive() do
            local info = tip.info
            local system = info and info.system
            local t = system and TUTORIALS[system]
            if t and info.text == _G[t.open] and _G[t.item] then
                following[system] = { parent = tip:GetParent(), tip = secondStep(system, t), first = info, region = tip.relativeRegion }
            elseif t and info.text == _G[t.item] and not following[system] then
                -- Already on its second step (the item came with the bag open).
                following[system] = { parent = tip:GetParent(), tip = info }
            end
        end
    end
    for system, w in pairs(following) do
        local t = TUTORIALS[system]
        local done = isDone(t)
        local bag, slot
        if not done then bag, slot = tutorialItem(t) end
        if w.first and (open or done) then HelpTip:Hide(w.parent, w.first.text) end
        local at = open and bag and spotFor(bag, slot) or nil
        if at ~= w.at or not at then HelpTip:Hide(w.parent, w.tip.text) end
        if at then HelpTip:Show(w.parent, w.tip, at) end
        w.at = at
        if done then
            following[system] = nil
        elseif not open and w.first then
            -- Closed without the X: back to the first step, as the game does.
            if bag then HelpTip:Show(w.parent, w.first, w.region) end
            following[system] = nil
        end
    end
end

-- In a fight with the controller UI on, the game's own bag stands in for this
-- one. The game only lets an addon hand the D-pad to a window out of combat
-- (FrameShown), so this bag opened in a fight could be seen but not used; the
-- game's bag lists itself from its own OnShow. So as a fight starts the game's
-- closed bag windows go back under their own parent, and the wheel, the bag keys
-- and the game's own code open them as in the game's UI. A window still open then
-- stays parked until it closes: brought into view from here, its OnShow would run
-- as Daylight UI's (the game's bag listeners then run tainted). After the fight
-- each one is parked again once it's closed, by the player through the game's own
-- code: hiding an open one from here would run its OnHide the same way.
OC.home = {}       -- game window -> the parent it had before it was parked
OC.lent = nil      -- the game's bag windows are out of the parking frame
OC.fight = false

local function isParked(f) return f:GetParent() == OC.hidden end

-- Out of the parking frame: every closed one, in a fight on a controller.
function OC.LendClosed()
    if not OC.lent then return end
    for _, f in ipairs(OC.GameWindows()) do
        if isParked(f) and not f:IsShown() then f:SetParent(OC.home[f] or UIParent) end
    end
end

function OC.Lend()
    if not (OC.taken and DUI.Pad and DUI.Pad.On()) then return end
    OC.lent = true
    OC.LendClosed()
end

-- Back in the parking frame, each once it's closed. The fight over and all of
-- them parked, this bag is the bag again.
function OC.Repark()
    if not OC.lent or OC.fight or InCombatLockdown() then return end
    local open = false
    for _, f in ipairs(OC.GameWindows()) do
        if not isParked(f) then
            if f:IsShown() then open = true else f:SetParent(OC.hidden) end
        end
    end
    if not open then OC.lent = nil end
end

-- Whether this bag should show: the game has a bag open behind it, or it's held
-- (bank, trade). While one of the game's windows is lent and open, that one is
-- the bag on screen.
function OC.Wanted()
    if OC.held then return true end
    if not OC.AnyOpen() then return false end
    if not OC.lent then return true end
    for _, f in ipairs(OC.GameWindows()) do
        if not isParked(f) and f:IsShown() then return false end
    end
    return true
end

-- Match the game's open state at most once per frame (toggling all bags calls
-- several of these functions in a row).
local pending = false
function OC.Follow()
    -- The game closed its bags (walking away from a merchant): tell it now, inside
    -- its own close, while the NPC window is still listed. A frame later the bag
    -- would be the last window listed and emptying the list gets refused.
    local w = ns.window
    if w and w:IsShown() and DUI.Pad and not OC.Wanted() then DUI.Pad.Leaving(w) end
    if pending then return end
    pending = true
    C_Timer.After(0, function()
        pending = false
        if OC.fight then OC.LendClosed() else OC.Repark() end
        local f = ns.window
        if not f then return end
        if OC.Wanted() then
            f:Show()
            if DUI.Pad then DUI.Pad.Returning(f) end   -- closed and reopened in one frame
        elseif DUI.Motion then DUI.Motion.Vanish(f)
        else f:Hide() end
        if f:IsShown() then
            OC.MoveTips()
            OC.FollowTutorials()
        end
    end)
end

-- Closes the game's bags by hiding their windows, like their X button does.
-- Never call CloseAllBags from here: it writes the game's who-opened-the-bags
-- local while tainted, and the game reads it on every CloseAllBags(frame)
-- (a window closing, Escape, an NPC). Everything after that read is blocked,
-- including the controller's D-pad and action buttons. The only other thing the
-- game's CloseBag does is RemoveNewItem, done here per window.
function OC.CloseGame()
    for _, f in ipairs(OC.GameWindows()) do
        -- A lent one on screen is left to the player (see OC.Lend).
        if f:IsShown() and isParked(f) then
            if f ~= _G.ContainerFrameCombinedBags and type(UpdateNewItemList) == "function" then
                pcall(UpdateNewItemList, f)
            end
            f:Hide()
        end
    end
end

function OC.CloseAll()
    OC.held = nil
    OC.CloseGame()
    OC.Follow()
end

-- Shows this bag at the bank or a trade without opening the game's bags. The game
-- opens them there from its own frame's OnShow, which never runs here, and its
-- OpenAllBags called from addon code runs all of its bag code tainted (its bag
-- windows, their settings manager, their anchors). The game read that state at
-- the auction house or bank later and refused SetPreferredGamepadInteractTarget.
-- Returns true when the bag was opened for this (it was closed).
function OC.Hold()
    if OC.held or OC.AnyOpen() or (ns.window and ns.window:IsShown()) then return false end
    OC.held = true
    OC.Follow()
    return true
end

-- Open this bag, held like the bank's (OC.Hold) when the game has none open, with
-- an item's name in its search. The search empties again when the bag closes.
function OC.ShowItem(name)
    if type(name) ~= "string" or not ns.window then return end
    local function search()
        local f = ns.window
        if not (f:IsShown() and f.search) then return end
        -- The game runs no OnTextChanged for a hidden edit box.
        f.search:Show()
        f.search:SetText(name)
    end
    if ns.window:IsShown() then return search() end
    OC.Hold()
    C_Timer.After(0, search)   -- OC.Follow shows it on the next frame
end

-- What a game open/close/toggle call means for a bag held open by OC.Hold: an
-- open hands it to the game, a close or a toggle closes it (the player sees it
-- open, so a toggle means close). CloseAllBags(frame) only closes what that frame
-- opened, so with a frame it leaves the held bag alone.
local RELEASE = {
    OpenAllBags = "open", OpenBackpack = "open", OpenBag = "open",
    CloseAllBags = "close", CloseBackpack = "close",
    ToggleAllBags = "toggle", ToggleBackpack = "toggle", ToggleBag = "toggle",
}

-- Daylight UI's entries in the Escape menu close that menu with a plain Hide:
-- closing it through the game's panel manager from addon code taints that. The
-- game then still counts the menu as open, and refuses every bag key until it
-- shows its next window, which cleans up. True while it's refusing over a window
-- that isn't there.
function OC.Refused()
    if type(CanOpenPanels) ~= "function" or type(GetUIPanel) ~= "function" then return false end
    if not UIParent:IsShown() then return false end
    local ok, can = DUI.SafeReturn(CanOpenPanels)
    if not ok or can then return false end
    local read, center = DUI.SafeReturn(GetUIPanel, "center")
    return read and type(center) == "table" and not center:IsShown()
end

-- A bag key the game refused that way works this bag by itself, held like the bank's.
local function flip()
    if OC.held or (ns.window and DUI.Motion.Shown(ns.window)) then OC.CloseAll() else OC.held = true end
end

local function after(name)
    local how = RELEASE[name]
    local toggles = how == "toggle" or name == "ToggleBackpack_Combined"
    return function(frame)
        if toggles and OC.Refused() then
            flip()
        elseif OC.held and how then
            if how == "open" then
                if OC.AnyOpen() then OC.held = nil end
            elseif how == "toggle" then
                OC.held = nil
                if OC.AnyOpen() then OC.CloseGame() end
            elseif not (name == "CloseAllBags" and frame) then
                OC.held = nil
            end
        end
        OC.Follow()
    end
end

local taken = false
function OC.Take()
    if taken then return end
    taken = true
    OC.taken = true
    for _, f in ipairs(OC.GameWindows()) do
        OC.home[f] = f:GetParent()
        f:SetParent(OC.hidden)
        -- A lent window closed by the game's own code with no function to follow
        -- (B on the controller): check again once its hide is over.
        f:HookScript("OnHide", function() if OC.lent then OC.Follow() end end)
    end
    -- Told before the lockdown starts, the last moment a frame can be moved freely.
    DUI.RegisterEvent("PLAYER_REGEN_DISABLED", function()
        OC.fight = true
        OC.Lend()
    end)
    DUI.RegisterEvent("PLAYER_REGEN_ENABLED", function()
        OC.fight = false
        DUI.AfterCombat(OC.Follow, "bagsRepark")
    end)
    for _, name in ipairs(OC.FUNCTIONS) do
        if type(_G[name]) == "function" then hooksecurefunc(name, after(name)) end
    end
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("ContainerFrame.CloseAllBags", OC.Follow, OC)
    end
    -- A tutorial that starts with the bag already open points right away with no
    -- signal. It listens to this same event, so check on the next frame.
    DUI.RegisterEvent("BAG_UPDATE_DELAYED", function()
        if ns.window and ns.window:IsShown() then
            C_Timer.After(0, function()
                OC.MoveTips()
                OC.FollowTutorials()
            end)
        end
    end)
    -- The tutorial's item picked up, put down or put on.
    for _, event in ipairs({ "ITEM_LOCKED", "ITEM_UNLOCKED", "BAG_CONTAINER_UPDATE" }) do
        DUI.RegisterEvent(event, function()
            if next(following) then C_Timer.After(0, OC.FollowTutorials) end
        end)
    end
    -- The controller's Character action opens the bags with it, and the game closes
    -- them in CharacterFrame's OnHide, which never runs while that frame is parked.
    DUI.On("CharacterWindowClosed", function()
        if DUI.Pad.On() and OC.Wanted() then OC.CloseAll() end
    end)
    -- The game opens the bags at the mailbox and auction house, but at a trade only
    -- on a controller. Show this bag there too, the way the bank does (OC.Hold),
    -- and close it with the trade if it was opened for it.
    DUI.RegisterEvent("TRADE_SHOW", function()
        OC.tradeOpened = OC.Hold() or OC.tradeOpened
    end)
    DUI.RegisterEvent("TRADE_CLOSED", function()
        if OC.tradeOpened and (OC.held or OC.AnyOpen()) then OC.CloseAll() end
        OC.tradeOpened = nil
    end)
    -- This bag closed some other way (Escape): close the game's bags too.
    local f = ns.window
    if f then
        f:HookScript("OnHide", function()
            OC.held = nil
            if OC.Wanted() then OC.CloseGame() end
            OC.FollowTutorials()
        end)
    end
end
