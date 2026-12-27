-- Unlock-mode handles for the game's own pop-ups (loot rolls, alerts...).
-- Each is a proxy mover: the handle records the spot, and the frame is put
-- back there on the frame after the game may have placed it (when it shows,
-- after a loading screen, on Edit Mode layout changes). There is no hook on
-- its SetPoint. The game lays some of these out from protected code (loot
-- rolls sit in its bottom column), and with a hook on the frame that call
-- fails with "attempt to call a nil value". A frame nobody moved isn't touched
-- (only kept on the screen, for one with `onScreen`).
--
-- Size: each follows the master Scale and its handle's mouse wheel. Most
-- scale as a whole, but loot rolls and toasts don't hang from the frame the
-- handle stands for. The game parents them to UIParent and only anchors them
-- to it, so its scale never reaches them (`pieces` and `toasts` below).
-- Nothing is written at scale 1.

local _, DUI = ...
local L = DUI.L

local GM = {}
DUI.GameMovers = GM

-- Only frames that exist on this client, aren't protected and aren't Edit
-- Mode systems. Sizes are for the handle while the frame is hidden.
-- pieces: frames it holds that aren't its children, scaled with it (the
-- game creates them once, so a fight never sees them unscaled).
-- toasts: frames that only anchor to it. It keeps its size and each toast is
-- sized as it shows.
GM.ROLL_W = 300 -- a roll card's width, so the Loot Rolls handle covers one

GM.FRAMES = {
    { name = "GroupLootContainer", label = "Loot Rolls", minW = GM.ROLL_W, minH = 100, slot = true,
      pieces = { "GroupLootFrame1", "GroupLootFrame2", "GroupLootFrame3", "GroupLootFrame4",
                 "BonusRollLootWonFrame", "BonusRollMoneyWonFrame", "DaylightUIRollStack" } },
    -- Every toast stacks up from it, including the "You won" loot ones.
    { name = "AlertFrame", label = "Alerts & Loot Won", minW = 280, minH = 80, toasts = true },
    { name = "UIWidgetTopCenterContainerFrame", label = "Top Center Status", minW = 200, minH = 40 },
    -- Capture bars (a battleground's flags, world PvP towers). The game hangs
    -- them under its minimap's spot, which the info panel covers, so the panel
    -- gives them a home of their own (GM.SetHome) even before anyone moves them.
    { name = "UIWidgetBelowMinimapContainerFrame", label = "Capture Bars", minW = 200, minH = 40, homed = true },
    { name = "UIErrorsFrame", label = "Error Messages", minW = 300, minH = 40 },
    { name = "TicketStatusFrame", label = "Ticket Status", minW = 200, minH = 40 },
    -- Battle.net friend toasts (logins, broadcasts, invites) stack from a corner
    -- of this small frame by the chat, so once moved it's sized to one toast
    -- (fit) and the toast fills the handle. The world refresh countdown hangs
    -- from it too.
    -- onScreen: the game hangs it left of the chat, over the side buttons, and
    -- counts on the chat window being clamped to leave them room. The chat panel
    -- sits closer to the edge than that, so the frame is clamped itself.
    { name = "ChatAlertFrame", label = "Battle.net Logins", minW = 250, minH = 50, fit = true, toasts = true,
      onScreen = true },
}

function GM.Key(name) return "game." .. name end

-- name -> fn() giving the anchor an unmoved frame takes instead of the
-- game's spot ({ point, relativeTo, relativePoint, x, y }), or nil to leave
-- it to the game.
GM.homes = {}

local function homeOf(name)
    local fn = GM.homes[name]
    if not fn then return nil end
    local at
    DUI.SafeCall(function() at = fn() end)
    if type(at) == "table" and type(at[2]) == "table" and at[2].GetCenter then return at end
end

-- Where the handle of a frame at its home stands, as CENTER offsets in
-- UIParent units: the same anchor applied to a handle-sized box.
local function homeSpot(spec)
    local at = homeOf(spec.name)
    local f = _G[spec.name]
    if not (at and type(f) == "table") then return nil end
    local rel = at[2]
    local rcx, rcy = rel:GetCenter()
    if not rcx then return nil end
    local ui = UIParent:GetEffectiveScale()
    local rr = rel:GetEffectiveScale() / ui
    local r = f:GetEffectiveScale() / ui
    local s = DUI.Movers.Scale(GM.Key(spec.name))
    local px, py = DUI.Movers.PointOf(at[3], rcx * rr, rcy * rr, rel:GetWidth() * rr, rel:GetHeight() * rr)
    local sign = DUI.Movers.ANCHOR_SIGN[at[1]] or DUI.Movers.ANCHOR_SIGN.CENTER
    return px + (at[4] or 0) * r - sign[1] * spec.minW * s / 2 - UIParent:GetWidth() / 2,
           py + (at[5] or 0) * r - sign[2] * spec.minH * s / 2 - UIParent:GetHeight() / 2
end

-- Where a frame's handle was moved to, as CENTER offsets in UIParent units, or
-- nil while it stands where the game puts it.
function GM.Spot(name)
    local saved = DUI.DB.Positions()[GM.Key(name)]
    if DUI.Movers.Valid(saved) then return saved[1], saved[2] end
end

-- Loot rolls stack from one slot, the first popup's place, whatever the
-- game's container grows to (a slot per popup, around its center once moved).
-- The handle stands over that slot and Daylight UI's roll cards hang from it.
local near      -- defined below with standsAt
local rollLive  -- the handle's spot while it's being moved
local rollSeen  -- where the game's column last had the container's bottom

-- The first roll slot's center as CENTER offsets in UIParent units, and its
-- width and height.
function GM.RollSlot()
    local c, name = _G.GroupLootContainer, "GroupLootContainer"
    local s = DUI.Movers.Scale(GM.Key(name))
    local r = type(c) == "table" and c:GetEffectiveScale() / UIParent:GetEffectiveScale() or s
    local w = GM.ROLL_W * s
    local h = (type(c) == "table" and type(c.reservedSize) == "number" and c.reservedSize or 100) * r
    if rollLive then return rollLive[1], rollLive[2], w, h end
    local sx, sy = GM.Spot(name)
    if sx then return sx, sy, w, h end
    if type(c) == "table" and c:GetNumPoints() > 0 then
        local left, bottom, width = c:GetLeft(), c:GetBottom(), c:GetWidth()
        if type(left) == "number" and type(bottom) == "number" and type(width) == "number" then
            local x, y = (left + width / 2) * r - UIParent:GetWidth() / 2, bottom * r - UIParent:GetHeight() / 2
            if not (rollSeen and near(rollSeen[1], x) and near(rollSeen[2], y)) then
                rollSeen = { x, y }
                -- A handle up while the game first lays its column out moves to it.
                local hd = DUI.Movers.Handle(GM.Key(name))
                if hd and hd:IsShown() and not hd.moving and not hd.glide then
                    DUI.Movers.PlaceHandle(DUI.Movers.Get(GM.Key(name)), hd)
                end
            end
        end
    end
    if rollSeen then return rollSeen[1], rollSeen[2] + h / 2, w, h end
    return 0, -200 + h / 2, w, h
end

local function rollDrag(x, y)
    rollLive = { x, y }
    DUI.Fire("RollSlotMoved")
end

-- In controller mode the game rolls in a window of its own
-- (GamepadGroupLootRollFrame). The game puts it on the left, where Daylight UI's
-- party frames stand, at their strata, so the two drew through each other. It
-- stands on the Loot Rolls slot instead (the spot the roll cards use with mouse
-- and keyboard, moved with the same handle), its bottom on the slot's, and
-- above the unit frames. The move only in the game's controller mode (Pad.Features),
-- and only when it shows: outside controller mode the
-- game keeps it hidden. The game makes it with its other loot frames, before
-- any addon loads (GroupLootFrame.xml in Blizzard_UIPanels_Game, which isn't
-- load-on-demand), hidden until the first roll, so it's there for Setup.
-- While the slot was never moved by hand it starts above the game's controller
-- bars, like the pieces Movers lifts (Movers.PadLift): the slot's usual spot
-- is the bottom middle, where those bars are.
GM.PAD_ROLLS = "GamepadGroupLootRollFrame"

-- How far the controller roll window, its bottom at y (CENTER offsets in
-- UIParent units) and centered on x, goes up to clear the controller bars: 0
-- once the slot was moved by hand, or with nothing under it.
function GM.PadRollLift(x, bottom)
    local f = _G[GM.PAD_ROLLS]
    if type(f) ~= "table" or not (DUI.Pad and DUI.Pad.Features()) or GM.Spot("GroupLootContainer") then return 0 end
    local bars = DUI.Movers.PadBars and DUI.Movers.PadBars()
    if not bars then return 0 end
    local r = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local half = (f:GetWidth() or 0) * r / 2
    if x - half >= bars.r or x + half <= bars.l then return 0 end
    return math.max(0, bars.t + DUI.Movers.PAD_GAP - bottom)
end

-- The Loot Rolls handle's spot: the slot's, raised with the controller roll
-- window so the two match in unlock mode.
function GM.RollHome()
    local x, y, w, h = GM.RollSlot()
    return x, y + GM.PadRollLift(x, y - h / 2), w, h
end

-- In every profile the window draws above the unit frames and stays on the
-- screen: left where the game puts it, Daylight UI's party frames covered it in
-- a group, so a dungeon's rolls never showed. Only the game's controller mode moves it.
function GM.PlacePadRolls()
    local f = _G[GM.PAD_ROLLS]
    if type(f) ~= "table" or not f.SetPoint or not (DUI.Pad and DUI.Pad.On()) then return end
    if f.IsForbidden and f:IsForbidden() then return end
    if f.IsProtected and f:IsProtected() and InCombatLockdown() then
        DUI.AfterCombat(GM.PlacePadRolls, "gamemovers:padrolls")
        return
    end
    f:SetFrameStrata("DIALOG")
    -- Its bottom stands on the slot and it grows up as rolls come in, so a slot
    -- near the top of the screen would push it past the edge.
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
    if not DUI.Pad.Features() then return end
    local x, y, _, h = GM.RollSlot()
    local r = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if not (r and r > 0) then return end
    local bottom = y - h / 2
    bottom = bottom + GM.PadRollLift(x, bottom)
    f:ClearAllPoints()
    f:SetPoint("BOTTOM", UIParent, "CENTER", x / r, bottom / r)
end

-- In controller mode the game opens the loot window where the hidden mouse
-- pointer is (LootFrame.lua Open: at least 350 up from the bottom, its items
-- hanging down from there), not on its Edit Mode spot, so it usually opened over
-- the controller bars. In the game's controller mode (Pad.Features), with General's
-- padLootHigh on, it opens in the upper middle of the screen instead, its top PAD_LOOT_TOP of the screen's height down
-- from the top, or centered where the Loot Window handle was moved. The game
-- places it again each time it opens, and with mouse and keyboard it goes back
-- to its Edit Mode spot, so nothing has to be put back.
GM.PAD_LOOT_TOP = 0.3

function GM.PlacePadLoot()
    local f = _G.LootFrame
    if type(f) ~= "table" or not f.SetPoint or not (DUI.Pad and DUI.Pad.Features()) then return end
    if DUI.DB.General().padLootHigh ~= true then return end
    if f.IsForbidden and f:IsForbidden() then return end
    if f.IsProtected and f:IsProtected() and InCombatLockdown() then return end
    local r = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if not (r and r > 0) then return end
    local x, y = GM.Spot("LootFrame")
    f:ClearAllPoints()
    if x then
        f:SetPoint("CENTER", UIParent, "CENTER", x / r, y / r)
    else
        f:SetPoint("TOP", UIParent, "TOP", 0, -UIParent:GetHeight() * GM.PAD_LOOT_TOP / r)
    end
end

-- The loot window is placed as it opens (OnShow runs inside the game's Open,
-- right after it put the window at the pointer); a loot window opened again
-- while still shown only gets the event. Nothing is hooked until the setting
-- is on.
local lootHooked = false
local function hookPadLoot()
    local loot = _G.LootFrame
    if lootHooked or DUI.DB.General().padLootHigh ~= true then return end
    if type(loot) ~= "table" or not loot.HookScript then return end
    lootHooked = true
    loot:HookScript("OnShow", function() DUI.SafeCall(GM.PlacePadLoot) end)
    DUI.RegisterEvent("LOOT_OPENED", function()
        C_Timer.After(0, function() DUI.SafeCall(GM.PlacePadLoot) end)
    end)
end
DUI.On("SettingChanged", function(scope, path)
    if scope == "general" and path == "padLootHigh" then hookPadLoot() end
end)

-- name -> { parent, points }: where the game had a frame before it was moved,
-- so a reset can put it back (the game only re-places it when it shows).
local origin = {}

local function remember(f, fit)
    local o = { parent = f:GetParent(), points = {} }
    if fit then o.w, o.h = f:GetWidth(), f:GetHeight() end
    for i = 1, f:GetNumPoints() do o.points[i] = { f:GetPoint(i) } end
    return o
end

-- Edit Mode puts its own versions over a piece's SetPoint and ClearAllPoints, and running
-- those from here would taint it. It keeps the plain ones under the Base names.
local function clearPoints(f) (f.ClearAllPointsBase or f.ClearAllPoints)(f) end
local function setPoint(f, ...) (f.SetPointBase or f.SetPoint)(f, ...) end

local function restore(f, o)
    if o.parent and f:GetParent() ~= o.parent then f:SetParent(o.parent) end
    if o.w then f:SetSize(o.w, o.h) end
    clearPoints(f)
    for _, pt in ipairs(o.points) do setPoint(f, unpack(pt, 1, 5)) end
end

-- True when the frame already stands where place() would put it. These are
-- placed again after every loading screen and every toast, and most of the
-- time the game hasn't touched them, so nothing needs writing. A secret
-- answer counts as "not there" and the frame is written as before.
near = function(a, b)
    return type(a) == "number" and not DUI.IsSecret(a) and math.abs(a - b) < 0.01
end
local function standsAt(f, x, y, w, h)
    if f:GetNumPoints() ~= 1 then return false end
    local p, rel, rp, px, py = f:GetPoint(1)
    if DUI.IsSecret(p) or DUI.IsSecret(rel) or DUI.IsSecret(rp) then return false end
    if p ~= "CENTER" or rel ~= UIParent or rp ~= "CENTER" then return false end
    if not (near(px, x) and near(py, y)) then return false end
    if w and not (near(f:GetWidth(), w) and near(f:GetHeight(), h)) then return false end
    return true
end

-- Puts a frame at its moved spot if it has one. One that was moved but no
-- longer has a spot (reset) goes back to where the game had it.
local function place(spec)
    local name = spec.name
    local f = _G[name]
    if type(f) ~= "table" then return end
    local sx, sy = GM.Spot(name)
    local saved = sx and { sx, sy } or nil
    local home = not saved and spec.homed and homeOf(name) or nil
    if not (saved or home or origin[name]) then return end
    if f.IsProtected and f:IsProtected() and InCombatLockdown() then
        DUI.AfterCombat(function() place(spec) end, "gamemovers:" .. name)
        return
    end
    if not (saved or home) then
        restore(f, origin[name])
        origin[name] = nil
        return
    end
    -- Save the game's spot the first time, and again whenever the game took a
    -- managed frame back into its column (laid out fresh).
    if not origin[name] or (f.isManagedFrame and f:GetParent() ~= UIParent) then
        origin[name] = remember(f, spec.fit)
    end
    -- Pull it out of the game's managed column (the game takes it back when it
    -- shows) so the column's layout skips it.
    if f.isManagedFrame and f:GetParent() ~= UIParent then f:SetParent(UIParent) end
    if home then
        if f:GetNumPoints() == 1 then
            local p, rel, rp, px, py = f:GetPoint(1)
            if not (DUI.IsSecret(p) or DUI.IsSecret(rel) or DUI.IsSecret(rp))
                and p == home[1] and rel == home[2] and rp == home[3]
                and near(px, home[4] or 0) and near(py, home[5] or 0) then
                return
            end
        end
        f:ClearAllPoints()
        f:SetPoint(home[1], home[2], home[3], home[4] or 0, home[5] or 0)
        return
    end
    local r = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local w, h
    if spec.fit then
        local s = DUI.Movers.Scale(GM.Key(name))
        w, h = spec.minW * s / r, spec.minH * s / r
    end
    local x, y = saved[1] / r, saved[2] / r
    if standsAt(f, x, y, w, h) then return end
    if w then f:SetSize(w, h) end
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", x, y)
end

local function keepOnScreen(f, name)
    if not f.SetClampedToScreen then return end
    if f.IsProtected and f:IsProtected() and InCombatLockdown() then
        DUI.AfterCombat(function() keepOnScreen(f, name) end, "gamemovers:screen:" .. name)
        return
    end
    f:SetClampedToScreen(true)
end

-- An unmoved fit frame's handle stands where its toast will show: on the
-- corner the game hangs it from, left or right depending on the chat's side.
local function fitHome(spec)
    local f = _G[spec.name]
    local cx, cy = f:GetCenter()
    if not cx then return nil end
    local r = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local side = f.GetJustification and f:GetJustification() == "RIGHT" and -1 or 1
    local s = DUI.Movers.Scale(GM.Key(spec.name))
    return cx * r - UIParent:GetWidth() / 2 + side * (spec.minW * s - f:GetWidth() * r) / 2,
           cy * r - UIParent:GetHeight() / 2 + (spec.minH * s - f:GetHeight() * r) / 2
end

local function scaleTo(f, s)
    if type(f) ~= "table" or not f.SetScale then return end
    if math.abs((f:GetScale() or 1) - s) > 0.001 then f:SetScale(s) end
end

-- Scale callback for Movers, runs out of combat. A moved frame is placed
-- again since its offsets are in its own units and change with the scale.
local function sized(spec, s)
    if not spec.toasts then scaleTo(_G[spec.name], s) end
    if spec.pieces then
        for _, name in ipairs(spec.pieces) do scaleTo(_G[name], s) end
    end
    DUI.SafeCall(place, spec)
    if spec.slot then DUI.Fire("RollSlotMoved") end
end

-- Toasts come from a pool, created as needed and parented to UIParent, so
-- each is sized as it shows. AlertFrames.lua sends every one through this
-- function (Battle.net's too), and the post-hook runs before it's drawn. One
-- that's part of something protected waits and uses this size from then on.
local function sizeToast(f)
    if type(f) ~= "table" then return end
    local container = f.GetAlertContainer and f:GetAlertContainer()
    local name = container == _G.ChatAlertFrame and "ChatAlertFrame" or "AlertFrame"
    local s = DUI.Movers.Scale(GM.Key(name))
    if f.IsProtected and f:IsProtected() and InCombatLockdown() then
        DUI.AfterCombat(function() scaleTo(f, s) end)
    else
        scaleTo(f, s)
    end
end

-- The game reapplies its layout on PLAYER_SPECIALIZATION_CHANGED (there's no layouts event).
GM.PLACE_EVENTS = { "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "PLAYER_SPECIALIZATION_CHANGED" }

local editSized -- defined below with the Edit Mode pieces

local notePlaced, placeDirect -- defined below too

local function placeAll()
    DUI.SafeCall(notePlaced)
    for _, spec in ipairs(GM.FRAMES) do DUI.SafeCall(place, spec) end
    for _, spec in ipairs(GM.EDIT_FRAMES) do
        if spec.size then DUI.SafeCall(editSized, spec) end
        if spec.direct then DUI.SafeCall(placeDirect, spec) end
    end
end

local soon = DUI.Soon(placeAll)

-- Something of Daylight UI's covers where the game puts a frame: fn() names
-- the anchor it takes until the player moves it (nil hands it back to the
-- game). Call GM.PlaceSoon when that anchor changes.
function GM.SetHome(name, fn)
    GM.homes[name] = fn
    soon()
end

function GM.PlaceSoon() soon() end

-- The game's Edit Mode pieces (loot window, crowd control alert). Addon code
-- never moves them because that would taint them. The handle records the
-- spot, and when unlock mode ends it's written into this profile's Edit Mode
-- layout (like the game's quest tracker) and a reload applies it. On a layout of
-- the player's own, only pieces with a handle spot it doesn't have yet are written.
-- size: for a piece the game scales itself (its Edit Mode Size), the game's
-- value with Daylight UI's on top, reapplied every time the game sets it.
-- direct: a piece that isn't protected, so it's put at its handle's spot like the pop-ups
-- above, again each time the game shows it. The layout isn't needed for it and no reload.
-- live: a button that stays on screen, so it goes along with its handle (moveLive).

local liveHome -- defined below with moveLive

GM.EDIT_FRAMES = {
    -- With "Open loot window at mouse" on, the game opens it at the cursor.
    { name = "LootFrame", system = "LootFrame", label = "Loot Window", minW = 260, minH = 300,
      active = function()
          local cvar = _G.GetCVarBool
          return not (cvar and cvar("lootUnderMouse"))
      end,
      savedText = function() return L["DaylightUI saved the loot window's position. Reload to put it in place?"] end,
      ownText = function() return L["The loot window's spot is kept by the game's Edit Mode, and you're on an Edit Mode layout of your own: move it there (Esc > Edit Mode)."] end },
    -- The Skins look is a child of it (Packs/LossOfControl.lua), so it follows
    -- wherever the game puts it.
    { name = "LossOfControlFrame", system = "LossOfControl", label = "CC Alert", minW = 256, minH = 58,
      size = function(f)
          local set = Enum.EditModeLossOfControlSetting
          local v = set and type(f.GetSettingValue) == "function" and f:GetSettingValue(set.Size)
          return type(v) == "number" and v > 0 and v / 100 or 1
      end,
      savedText = function() return L["DaylightUI saved the crowd control alert's position. Reload to put it in place?"] end,
      ownText = function() return L["The crowd control alert's spot is kept by the game's Edit Mode, and you're on an Edit Mode layout of your own: move it there (Esc > Edit Mode)."] end },
    -- The breath bar's container, which holds the breath, fatigue, feign death and
    -- release bars: the game's Timer Bars piece. The Skins look is a child of each
    -- bar (Packs/Breath.lua), so it follows. Its bars hang down from the top, so
    -- the spot is kept by the top edge (top). It's hidden and empty until a timer
    -- runs and has no spot to read, so its handle starts at the game's default,
    -- the top of the screen and 100 down (home).
    { name = "MirrorTimerContainer", system = "TimerBars", label = "Breath bar", minW = 220, minH = 30, top = true,
      home = function(spec)
          local s = DUI.Movers.Scale(GM.Key(spec.name))
          return 0, UIParent:GetHeight() / 2 - 100 - spec.minH * s / 2
      end,
      size = function(f)
          local set = Enum.EditModeTimerBarsSetting
          local v = set and type(f.GetSettingValue) == "function" and f:GetSettingValue(set.Size)
          return type(v) == "number" and v > 0 and v / 100 or 1
      end,
      savedText = function() return L["DaylightUI saved the breath bar's position. Reload to put it in place?"] end,
      ownText = function() return L["The breath bar's spot is kept by the game's Edit Mode, and you're on an Edit Mode layout of your own: move it there (Esc > Edit Mode)."] end },
    -- Retail's talking head, an NPC speaking to you. It has no spot to read until its
    -- first line, so its handle starts at the game's default, low in the middle. The
    -- frame keeps its size while hidden, and Daylight UI's small version sizes it down.
    { name = "TalkingHeadFrame", system = "TalkingHeadFrame", label = "Talking head", direct = true,
      home = function(spec)
          local f, s = _G[spec.name], DUI.Movers.Scale(GM.Key(spec.name))
          local cx, cy = f:GetCenter()
          if not cx then return 0, 96 + f:GetHeight() * s / 2 - UIParent:GetHeight() / 2 end
          local r = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
          return cx * r - UIParent:GetWidth() / 2, cy * r - UIParent:GetHeight() / 2
      end,
      savedText = function() return L["DaylightUI saved the talking head's position. Reload to put it in place?"] end,
      ownText = function() return L["The talking head's spot is kept by the game's Edit Mode, and you're on an Edit Mode layout of your own: move it there (Esc > Edit Mode)."] end },
    -- Retail's extra action button and zone abilities, which share one holder. Until
    -- the game places it (at its default, with no button up) it sits unplaced in the
    -- middle of the screen, so its handle starts low in the middle, where the button
    -- shows up. fixed: it keeps the size the game gives it, whatever the Scale.
    { name = "ExtraAbilityContainer", system = "ExtraAbilities", label = "Extra Action Button", minW = 250, minH = 120,
      retail = true, fixed = true, live = true,
      home = function(spec)
          local f = _G[spec.name]
          local x, y = liveHome(spec)
          if x then return x, y end
          local cx, cy = f:GetCenter()
          local unplaced = not f:IsShown() and not (type(f.systemInfo) == "table" and f.systemInfo.isInDefaultPosition == false)
          if unplaced or not cx then return 0, 96 + spec.minH / 2 - UIParent:GetHeight() / 2 end
          local r = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
          return cx * r - UIParent:GetWidth() / 2, cy * r - UIParent:GetHeight() / 2
      end,
      savedText = function() return L["DaylightUI saved the extra action button's position. Reload to put it in place?"] end,
      ownText = function() return L["The extra action button's spot is kept by the game's Edit Mode, and you're on an Edit Mode layout of your own: move it there (Esc > Edit Mode)."] end },
}

-- name -> fn() returning the point, relative point, x and y a reset piece takes in
-- Daylight UI's layout instead of the game's default (the action bars keep the extra
-- action button off themselves). Without this a reset would never count as done.
GM.editHomes = {}
function GM.SetEditHome(name, fn) GM.editHomes[name] = fn end

local editMoved = {} -- name -> spec: handle moved or reset since unlocking
local editReset = {} -- name -> true: reset this session, so the game's own spot goes back in

local function editEntry(layout, spec)
    local sys = Enum.EditModeSystem and Enum.EditModeSystem[spec.system]
    return sys ~= nil and DUI.EditMode.FindSystem(layout, sys, nil) or nil, sys
end

local function copy(t)
    local c = {}
    for k, v in pairs(t) do c[k] = v end
    return c
end

-- Where the layout anchors a piece for a handle at saved = { x, y } from the screen's
-- center: the piece's center, or its top edge for one that hangs from the top.
local function anchorOf(spec, saved)
    if spec.top then
        local h = (spec.minH or 0) * DUI.Movers.Scale(GM.Key(spec.name))
        return "TOP", saved[1], saved[2] - UIParent:GetHeight() / 2 + h / 2
    end
    return "CENTER", saved[1], saved[2]
end

-- Whether a layout's entry is anchored at this point of the screen.
local function anchoredAt(entry, point, rel, x, y)
    local a = entry.anchorInfo
    return not entry.isInDefaultPosition and type(a) == "table" and a.point == point and a.relativePoint == rel
        and a.relativeTo == "UIParent" and math.abs((a.offsetX or 0) - x) <= 1 and math.abs((a.offsetY or 0) - y) <= 1
end

-- Whether a layout has a piece at the spot saved for its handle.
local function isPlaced(layout, spec)
    local entry = layout and editEntry(layout, spec)
    local saved = DUI.DB.Positions()[GM.Key(spec.name)]
    if not (entry and saved) then return false end
    local point, x, y = anchorOf(spec, saved)
    return anchoredAt(entry, point, point, x, y)
end

-- Offsets are in UIParent units, as Edit Mode stores them (its
-- ApplySystemAnchor divides by the frame's own scale).
local function fillPiece(layout, spec)
    local entry, sys = editEntry(layout, spec)
    local saved = DUI.DB.Positions()[GM.Key(spec.name)]
    if entry and saved then
        local point, x, y = anchorOf(spec, saved)
        DUI.EditMode.Anchor(entry, point, point, x, y)
    elseif entry and editReset[spec.name] and GM.editHomes[spec.name] then
        DUI.EditMode.Anchor(entry, GM.editHomes[spec.name]())
    elseif entry and editReset[spec.name] then
        local preset = DUI.EditMode.PresetSystem(sys, nil)
        if preset and type(preset.anchorInfo) == "table" then
            entry.anchorInfo = copy(preset.anchorInfo)
            entry.anchorInfo2 = type(preset.anchorInfo2) == "table" and copy(preset.anchorInfo2) or nil
            entry.isInDefaultPosition = true
        end
    end
end

function GM.FillEdit(layout)
    for _, spec in ipairs(GM.EDIT_FRAMES) do fillPiece(layout, spec) end
end

-- False while the saved layout doesn't have a piece where it was put.
function GM.EditCurrent(layout)
    for _, spec in ipairs(GM.EDIT_FRAMES) do
        local entry = editEntry(layout, spec)
        local home = editReset[spec.name] and GM.editHomes[spec.name]
        if entry and DUI.DB.Positions()[GM.Key(spec.name)] then
            if not spec.direct and not isPlaced(layout, spec) then return false end
        elseif entry and home then
            if not anchoredAt(entry, home()) then return false end
        elseif entry and editReset[spec.name] and not entry.isInDefaultPosition then
            return false
        end
    end
    return true
end

-- name -> true: the layout in use has the piece where its handle put it. A reset gives
-- only these back to the game on a layout of the player's own: anything else there was
-- placed in the game's Edit Mode. A piece without a saved spot keeps its answer, since
-- the reset that took the spot away still has to be written.
local placed = {}
notePlaced = function()
    local layout = DUI.EditMode.ActiveLayout()
    for _, spec in ipairs(GM.EDIT_FRAMES) do
        if GM.Spot(spec.name) then placed[spec.name] = isPlaced(layout, spec) or nil end
    end
end

-- Moves the piece itself with its handle. Edit Mode swaps SetPoint and ClearAllPoints for
-- its own versions, which would taint it, so this calls the game's plain ones it keeps
-- under the Base names. The spot is still written into the layout on lock.
local liveFrom = {} -- name -> where the piece stood before its handle first moved it
local function moveLive(spec, x, y)
    local f = _G[spec.name]
    if not (x and f.SetPointBase and f.ClearAllPointsBase and f:IsShown()) or InCombatLockdown() then return end
    local cx, cy = f:GetCenter()
    if not cx then return end
    local r = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    cx, cy = cx * r - UIParent:GetWidth() / 2, cy * r - UIParent:GetHeight() / 2
    if math.abs(cx - x) < 0.5 and math.abs(cy - y) < 0.5 then return end
    liveFrom[spec.name] = liveFrom[spec.name] or { cx, cy }
    f:ClearAllPointsBase()
    f:SetPointBase("CENTER", UIParent, "CENTER", x / r, y / r)
end

-- Where a reset takes a live piece: the spot the layout gets for it, or on a layout of
-- the player's own that never had the handle's spot, back where it stood. Nil for a
-- piece no handle has moved.
liveHome = function(spec)
    local name = spec.name
    local from, home = liveFrom[name], GM.editHomes[name]
    if home and (placed[name] or from and DUI.EditMode.IsActive()) then
        local point, rel, x, y = home()
        local w, h = UIParent:GetWidth(), UIParent:GetHeight()
        local px, py = DUI.Movers.PointOf(rel, w / 2, h / 2, w, h)
        local sign = DUI.Movers.ANCHOR_SIGN[point]
        local f = _G[name]
        local r = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
        return px + x - sign[1] * f:GetWidth() * r / 2 - w / 2, py + y - sign[2] * f:GetHeight() * r / 2 - h / 2
    end
    if from then return from[1], from[2] end
end

-- Tells the samples a piece's handle moved, was reset or sized.
local function pieceMoved(name, x, y) DUI.Fire("EditPieceMoved", name, x, y) end

-- Puts a direct piece at x, y, or at its handle's saved spot. With neither it goes back to
-- where the game had it, if a handle ever moved it. The game's Edit Mode keeps it while open.
placeDirect = function(spec, x, y)
    local name = spec.name
    local f, em = _G[name], _G.EditModeManagerFrame
    if type(f) ~= "table" or type(em) == "table" and em.IsShown and em:IsShown() then return end
    if not x then x, y = GM.Spot(name) end
    if not (x or origin[name]) then return end
    if InCombatLockdown() and (not x or f.IsProtected and f:IsProtected()) then
        DUI.AfterCombat(function() placeDirect(spec) end, "gamemovers:" .. name)
        return
    end
    if not x then
        restore(f, origin[name])
        origin[name] = nil
        pieceMoved(name)
        return
    end
    -- The game's bottom column takes it back each time it shows there.
    local held = f.isManagedFrame and f:GetParent() ~= UIParent
    if held or not origin[name] then origin[name] = remember(f) end
    if held then f:SetParent(UIParent) end
    local r = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if not standsAt(f, x / r, y / r) then
        clearPoints(f)
        setPoint(f, "CENTER", UIParent, "CENTER", x / r, y / r)
    end
    if held then pieceMoved(name) end
end

local function askEdit(texts)
    return #texts == 1 and texts[1] or L["DaylightUI saved these positions. Reload to put them in place?"]
end

-- Adds the pieces dragged earlier whose spot never reached the layout in use. One that
-- isn't at the game's default was placed in the game's Edit Mode, and stays there.
local function addOwed(moved)
    local layout = DUI.EditMode.ActiveLayout()
    if not layout then return end
    for _, spec in ipairs(GM.EDIT_FRAMES) do
        local entry = not spec.direct and GM.Spot(spec.name) and editEntry(layout, spec)
        if entry and entry.isInDefaultPosition and not isPlaced(layout, spec) then moved[spec.name] = spec end
    end
end

-- On an Edit Mode layout of the player's own only these pieces are written. leaving: the
-- session is ending, so nothing is said or asked.
local function saveOwn(moved, leaving)
    local EM = DUI.EditMode
    local list, texts, layout = {}, {}, EM.ActiveLayout()
    for name, spec in pairs(moved) do
        if not (layout and editEntry(layout, spec)) or not (GM.Spot(name) or placed[name]) then
            if not leaving then DUI.Print(spec.ownText()) end
        elseif not isPlaced(layout, spec) then
            list[#list + 1], texts[#texts + 1] = spec, spec.savedText()
        end
    end
    if not list[1] then return end
    local ok = EM.WriteActive(function(l)
        for _, spec in ipairs(list) do fillPiece(l, spec) end
    end)
    if leaving then return end
    if not ok then
        for _, spec in ipairs(list) do DUI.Print(spec.ownText()) end
        return
    end
    for _, spec in ipairs(list) do placed[spec.name] = GM.Spot(spec.name) and true or nil end
    EM.AskReload(askEdit(texts))
end

local function saveEdit()
    local EM = DUI.EditMode
    local moved = editMoved
    editMoved = {}
    if not EM.IsActive() then
        addOwed(moved)
        saveOwn(moved)
    elseif next(moved) and not EM.UpToDate() then
        local texts = {}
        for _, spec in pairs(moved) do texts[#texts + 1] = spec.savedText() end
        EM.Save(askEdit(texts))
    end
    for name in pairs(moved) do pieceMoved(name) end
end

-- Test mode's sample of an Edit Mode piece. Most only move after the reload, so the
-- sample stands where the handle is instead: at x, y while it is being dragged, else at
-- its saved spot. False when the piece is on the game's own spot, for the caller to
-- anchor: once locked, a saved spot counts only if the piece is direct or the layout in
-- use has it.
function GM.PlaceSample(sample, name, x, y)
    local r = _G[name]:GetScale()
    sample:SetScale(r)
    if not x then
        for _, spec in ipairs(GM.EDIT_FRAMES) do
            if spec.name == name and (spec.direct or DUI.Movers.unlocked or isPlaced(DUI.EditMode.ActiveLayout(), spec)) then
                x, y = GM.Spot(name)
            end
        end
    end
    if not x then return false end
    sample:ClearAllPoints()
    sample:SetPoint("CENTER", UIParent, "CENTER", x / r, y / r)
    return true
end

DUI.On("UnlockChanged", function()
    for _, spec in ipairs(GM.EDIT_FRAMES) do pieceMoved(spec.name) end
end)

-- Unlock mode locks itself when a fight starts, so the write waits for the end.
DUI.On("UnlockChanged", function(unlocked)
    if unlocked then return end
    DUI.AfterCombat(saveEdit, "gamemovers:edit")
end)

-- A reload with unlock mode still open never locks it.
DUI.RegisterEvent("PLAYER_LOGOUT", function()
    if not next(editMoved) then return end
    local EM = DUI.EditMode
    if not EM.IsActive() then
        saveOwn(editMoved, true)
    elseif not EM.UpToDate() then
        EM.Write()
    end
end)

editSized = function(spec)
    local f = _G[spec.name]
    if type(f) ~= "table" or not f.SetScale then return end
    if f.IsProtected and f:IsProtected() and InCombatLockdown() then
        DUI.AfterCombat(function() editSized(spec) end, "gamemovers:size:" .. spec.name)
        return
    end
    local s = DUI.Movers.Scale(GM.Key(spec.name))
    scaleTo(f, spec.size and spec.size(f) * s or s)
    if spec.direct then placeDirect(spec) end
    pieceMoved(spec.name)
end

local function setupEdit()
    local any = false
    for _, spec in ipairs(GM.EDIT_FRAMES) do
        local f = _G[spec.name]
        local key = GM.Key(spec.name)
        local sys = Enum.EditModeSystem and Enum.EditModeSystem[spec.system]
        if type(f) == "table" and f.GetCenter and sys ~= nil and not DUI.Movers.Get(key)
            and (DUI.IS_RETAIL or not spec.retail) then
            local scale = false
            if not spec.fixed then scale = function() editSized(spec) end end
            DUI.Movers.Register(f, key, spec.label, nil, { proxy = true,
                minW = spec.minW, minH = spec.minH, active = spec.active,
                home = spec.home and function() return spec.home(spec) end or nil,
                scale = scale,
                onDrag = function(x, y)
                    if spec.live then moveLive(spec, x, y) end
                    if spec.direct then placeDirect(spec, x, y) end
                    pieceMoved(spec.name, x, y)
                end,
                onMoved = function()
                    local reset = DUI.DB.Positions()[key] == nil
                    editReset[spec.name] = reset or nil
                    editMoved[spec.name] = spec
                    if spec.direct then
                        placeDirect(spec)
                        -- Only a reset is written, over a spot the layout already has from its handle.
                        if not (reset and (placed[spec.name] or DUI.EditMode.IsActive())) then editMoved[spec.name] = nil end
                    end
                    pieceMoved(spec.name)
                end })
            if spec.direct then
                if f.HookScript then f:HookScript("OnShow", soon) end
                DUI.SafeCall(placeDirect, spec)
            end
            any = true
        end
    end
    if any then DUI.EditMode.Add("gamemovers", GM.FillEdit, GM.EditCurrent) end
end

-- The extra action button is 52 wide, but the game puts it in a 256x128 frame that
-- takes the mouse, so clicks and dragged spells never reached the bars around it.
-- Only the button takes the mouse now. The frame is protected by the button in it.
function GM.FreeExtraSpace()
    local f = _G.ExtraActionBarFrame
    if not DUI.IS_RETAIL or type(f) ~= "table" or not f.EnableMouse then return end
    if InCombatLockdown() then
        DUI.AfterCombat(GM.FreeExtraSpace, "gamemovers:extra")
        return
    end
    f:EnableMouse(false)
end

function GM.Setup()
    DUI.SafeCall(setupEdit)
    DUI.SafeCall(GM.FreeExtraSpace)
    for _, spec in ipairs(GM.FRAMES) do
        local f = _G[spec.name]
        local key = GM.Key(spec.name)
        if type(f) == "table" and f.SetPoint and not DUI.Movers.Get(key) then
            DUI.Movers.Register(f, key, spec.label, nil, { proxy = true,
                minW = spec.minW, minH = spec.minH,
                scale = function(s) sized(spec, s) end,
                home = spec.fit and function() return fitHome(spec) end
                    or spec.slot and function() return GM.RollHome() end
                    or spec.homed and function() return homeSpot(spec) end or nil,
                size = spec.slot and function() return select(3, GM.RollSlot()) end or nil,
                onDrag = spec.slot and rollDrag or nil,
                onMoved = function()
                    DUI.SafeCall(place, spec)
                    if spec.slot then
                        rollLive = nil
                        DUI.Fire("RollSlotMoved")
                    end
                end })
            if f.HookScript then f:HookScript("OnShow", soon) end
            if spec.onScreen then DUI.SafeCall(keepOnScreen, f, spec.name) end
            DUI.SafeCall(place, spec)
        end
    end
    if type(_G.AlertFrame_ShowNewAlert) == "function" then
        hooksecurefunc("AlertFrame_ShowNewAlert", function(f) DUI.SafeCall(sizeToast, f) end)
    end
    for _, event in ipairs(GM.PLACE_EVENTS) do DUI.RegisterEvent(event, soon) end
    local rolls = _G[GM.PAD_ROLLS]
    if type(rolls) == "table" and rolls.HookScript then
        rolls:HookScript("OnShow", function() DUI.SafeCall(GM.PlacePadRolls) end)
        DUI.On("RollSlotMoved", function() DUI.SafeCall(GM.PlacePadRolls) end)
        DUI.SafeCall(GM.PlacePadRolls)
    end
    hookPadLoot()
    local em = _G.EditModeManagerFrame
    if type(em) == "table" and em.HookScript then em:HookScript("OnHide", soon) end
end

DUI.On("Login", GM.Setup)
