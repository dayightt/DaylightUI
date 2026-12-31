-- Lets the player pick, from either window, between a Daylight UI window and the
-- game's own one it stands in for: for players who prefer the game's, or use
-- addons that build on it. The pick is the module's "enabled" setting, kept for
-- next time, and the two windows trade places at once (after a fight when in one).
--
--   local swap = Win.Swap({
--       scope = "Professions",                 -- settings scope; its "enabled" is the pick
--       game = function() return ProfessionsFrame end,  -- the game's window the link rides on
--                                              -- (it may change: call swap.Link() then)
--       addon = "Blizzard_Professions",        -- optional: the load-on-demand addon that makes it
--       blocked = function() return false end, -- optional: true leaves the game's window to someone else
--       lent = function() return false end,    -- optional: the game's is shown for a while anyway
--       apply = function(ours) end,            -- the pick changed: trade places (out of combat)
--       take = function() end,                 -- optional: back from a lent game window
--       stick = false,                         -- optional: the game's window uses R3 itself, so
--                                              -- the controller doesn't get it for the link
--   })
--   swap.Icon(f)    -- the header's swap icon, made before the window's tabs
--   swap.Apply()    -- from the module's OnSettingChanged
--   swap.Ours()     -- the Daylight UI window is the pick

local _, DUI = ...
local Win = DUI.Win
local L = DUI.L

Win.SWAP_ICON = "ui-swap.png"
Win.SWAP_GAP = 10   -- between the link on the game's window and its X (or maximize button)

-- One strata above a frame's. The game's toplevel windows hold pages at fixed
-- frame levels and get raised on every click, so no frame level inside one
-- stays on top: a link there ended up under the spellbook's page, dimmed and
-- deaf to clicks. A strata above always draws and clicks first.
Win.STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
function Win.StrataAbove(frame)
    local strata = frame:GetFrameStrata()
    for i, s in ipairs(Win.STRATA) do
        if s == strata then return Win.STRATA[math.min(i + 1, #Win.STRATA)] end
    end
    return "DIALOG"
end

-- The game's maximize/minimize button beside the X, when the window has one.
local function maxMin(g)
    local mm = g.MaximizeMinimizeButton or g.MaximizeMinimizeFrame
    return type(mm) == "table" and type(mm.IsShown) == "function" and mm or nil
end

-- With the controller, R3 does the link while the game's window shows it (the
-- game's windows give every other button a job of their own), with its picture
-- beside the words. Pad.sticks[scope] marks R3 taken, for anything else that binds the sticks.
-- Not on a window that has its own use for R3 (spec.stick = false).
Win.SWAP_KEY = "PADRSTICK"
Win.SWAP_GLYPH = 16      -- the picture's size
Win.SWAP_GLYPH_DROP = 2  -- how far it sits below the words' middle, clear of the window's top edge

local function tipLink(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    DUI.Tips.Clear()
    DUI.Tips.Title(L["Daylight UI window"])
    DUI.Tips.Text(L["Use Daylight UI's window from now on. The button in its header brings this one back."])
    DUI.Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

local function hideTip(self)
    if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

function Win.Swap(spec)
    local s = { spec = spec }

    local function blocked() return spec.blocked ~= nil and spec.blocked() == true end
    local function game()
        local g = spec.game and spec.game()
        return type(g) == "table" and g or nil
    end

    function s.Ours() return DUI:Get(spec.scope, "enabled") == true and not blocked() end

    -- R3 on the link while it shows on the game's window, in controller mode.
    -- force: set again, after the game set its own keys for a window.
    function s.Key(force)
        if InCombatLockdown() then return end
        local Pad, b, g = DUI.Pad, s.link, game()
        local want = spec.stick ~= false and Pad ~= nil and Pad.On() and b ~= nil and b:IsShown() and g ~= nil and g:IsVisible() or false
        if want == (s.keyed == true) and not (force and want) then return end
        if not s.keyOwner then
            s.keyOwner = CreateFrame("Frame", nil, UIParent)
            s.button = CreateFrame("Button", "DaylightUISwap" .. spec.scope, UIParent)
            s.button:RegisterForClicks("AnyDown")
            s.button:SetScript("OnClick", function() if s.keyed then s.Use(true) end end)
        end
        ClearOverrideBindings(s.keyOwner)
        if want then SetOverrideBindingClick(s.keyOwner, true, Win.SWAP_KEY, s.button:GetName()) end
        local was = s.keyed
        s.keyed = want
        if Pad then
            Pad.sticks = Pad.sticks or {}
            Pad.sticks[spec.scope] = want or nil
            if was and not want and Pad.Extra and Pad.Extra.Rebind then DUI.SafeCall(Pad.Extra.Rebind) end
        end
        if b and b.glyph then
            local was = b.glyph:IsShown()
            b.glyph:SetShown(want)
            if want and not was then DUI.Motion.Fade(b.glyph, 0, 1, DUI.Motion.FAST) end
        end
    end

    -- Already the Daylight UI window, with the game's lent for a while: just take it back.
    function s.Use(ours)
        if ours and s.Ours() then
            if spec.take then DUI.SafeCall(spec.take) end
            return
        end
        DUI:Set(spec.scope, "enabled", ours == true)
    end

    -- The link on the game's window shows while that window is the pick, or while
    -- the Daylight UI one has lent it out, so there's always a way back.
    function s.Paint()
        local b = s.link
        if not b then return end
        b:SetShown(not blocked() and (not s.Ours() or (spec.lent ~= nil and spec.lent() == true)))
        s.Place()
        s.Key()
    end

    -- Left of the maximize button while it shows (the spellbook's sits right by
    -- the X and cut the words off), else left of the X.
    function s.Place()
        local b, g = s.link, game()
        if not (b and g) or InCombatLockdown() then return end
        if g:GetParent() ~= Win.Followers.aside then b.SetLabel(L["Daylight UI window"]) end
        local mm, close = maxMin(g), type(g.CloseButton) == "table" and g.CloseButton or nil
        local beside = mm and mm:IsShown() and mm or close
        b:ClearAllPoints()
        if beside then b:SetPoint("RIGHT", beside, "LEFT", -Win.SWAP_GAP, 0)
        else b:SetPoint("TOPRIGHT", g, "TOPRIGHT", -32, -4) end
        b:SetFrameStrata(Win.StrataAbove(g))
    end

    -- Quiet words beside the game's X, as its child so it shows and moves with it.
    function s.Link()
        local g = game()
        if not g or s.on == g or blocked() then return end
        if g.IsForbidden and g:IsForbidden() then return end
        s.on = g
        -- The game opens another window of its own now: the link moves over.
        if s.link then
            s.link:SetParent(g)
            s.Watch(g)
            return s.Paint()
        end
        local b = DUI.Widgets.Link(g, DUI.Style.SIZE.small)
        b.SetLabel(L["Daylight UI window"])
        b:SetScript("OnClick", function() s.Use(true) end)
        b:HookScript("OnEnter", tipLink)
        b:HookScript("OnLeave", hideTip)
        b.glyph = CreateFrame("Frame", nil, b, "InputIconTextureFrameTemplate")
        b.glyph:SetSize(Win.SWAP_GLYPH, Win.SWAP_GLYPH)
        b.glyph:SetPoint("RIGHT", b, "LEFT", -2, -Win.SWAP_GLYPH_DROP)
        if b.glyph.SetInputKey then b.glyph:SetInputKey(Win.SWAP_KEY) end
        b.glyph:Hide()
        s.link = b
        s.Watch(g)
        s.Paint()
    end

    -- The link follows its window opening and closing. Once a window.
    local watched = {}
    function s.Watch(g)
        if watched[g] then return end
        watched[g] = true
        g:HookScript("OnShow", s.Paint)
        g:HookScript("OnHide", function() s.Key() end)
        local mm = maxMin(g)
        if mm and mm.HookScript then
            mm:HookScript("OnShow", s.Place)
            mm:HookScript("OnHide", s.Place)
        end
    end

    -- The header's swap icon, left of the X (or of an icon already there).
    function s.Icon(f)
        local b = Win.HeaderIcon(f, Win.SWAP_ICON, L["Use the game's own window"], function() s.Use(false) end, "swap")
        f.swap = b
        return b
    end

    -- The setting changed (a button, the options, a profile switch): when it now
    -- says the other window, they trade places.
    function s.Apply()
        if blocked() then return end
        local ours = s.Ours()
        if ours == s.was then return s.Paint() end
        s.was = ours
        if InCombatLockdown() then
            s.was = not ours
            return DUI.AfterCombat(s.Apply, "swap:" .. spec.scope)
        end
        if spec.apply then DUI.SafeCall(spec.apply, ours) end
        s.Paint()
        if not ours then DUI.Fire("GameWindowPicked", spec.scope) end
    end

    s.was = s.Ours()
    s.Link()
    DUI.RegisterEvent("PLAYER_REGEN_DISABLED", function()
        -- The last moment a key may move: R3 back to whoever had it.
        if s.keyed and s.keyOwner then
            ClearOverrideBindings(s.keyOwner)
            s.keyed = false
            if DUI.Pad and DUI.Pad.sticks then DUI.Pad.sticks[spec.scope] = nil end
            if s.link and s.link.glyph then s.link.glyph:Hide() end
        end
    end)
    DUI.RegisterEvent("PLAYER_REGEN_ENABLED", function() s.Key() end)
    if EventRegistry and EventRegistry.RegisterCallback then
        DUI.SafeCall(EventRegistry.RegisterCallback, EventRegistry, "Gamepad.RefreshFrameFocus", function() s.Key(true) end, s)
    end
    DUI.RegisterEvent("ADDON_LOADED", function(_, name)
        if spec.addon == nil or name == spec.addon then DUI.AfterCombat(s.Link, "swap:link:" .. spec.scope) end
    end)
    return s
end
