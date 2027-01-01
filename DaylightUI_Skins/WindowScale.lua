-- Ctrl + mouse wheel over a game window scales it, like BlizzMove. Covers every
-- window in UIPanelWindows, picked up as addons load. Saved per profile by name
-- (windowScales); /dui reset clears them. The Daylight UI scale (General) goes
-- on top, so the game's windows match Daylight UI's own, but never past what
-- fits the screen (Scale.Fit). Out of combat only, since some of these windows
-- hold secure buttons.
--
-- Apart from MapMove, this is the only place that writes to the game's windows:
-- EnableMouseWheel, a HookScript and SetScale. Nothing of theirs is called or
-- replaced. Reapplied after the game lays out its panels, since
-- UpdateUIPanelPositions may shrink a big one to fit the screen.

local _, ns = ...
local DUI = DaylightUI

local Scale = {}
ns.WindowScale = Scale

Scale.STEP, Scale.MIN, Scale.MAX = 0.05, 0.5, 1.5
-- The world map has its own corner grip.
Scale.SKIP = { WorldMapFrame = true }
-- The house editor covers the whole screen, and the game turns decor and the
-- house with the wheel's key binding. A frame that takes the wheel keeps it from
-- every binding, so this one never does.
Scale.NO_WHEEL = { HouseEditorFrame = true }

local cfg
local hooked = {}   -- [name] = frame
local applied = {}  -- [name] = true once its scale was set here

local function scales()
    if not cfg then return nil end
    if type(cfg.windowScales) ~= "table" then cfg.windowScales = {} end
    return cfg.windowScales
end

-- A window's saved scale, or nil if never changed.
function Scale.Of(name)
    local t = scales()
    local v = t and t[name]
    if type(v) ~= "number" or v ~= v then return nil end
    return math.max(Scale.MIN, math.min(Scale.MAX, v))
end

-- Whether an unlock handle sizes this window (the loot window). Asked by name,
-- because the skins start before those handles are made at login.
local function handled(name)
    if DUI.Movers.Get("game." .. name) then return true end
    local GM = DUI.GameMovers
    for _, list in ipairs({ GM and GM.EDIT_FRAMES or {}, GM and GM.FRAMES or {} }) do
        for _, spec in ipairs(list) do
            if spec.name == name then return true end
        end
    end
    return false
end

-- The Daylight UI scale for a window, unless its unlock handle already gives
-- it that.
local function masterFor(name)
    if handled(name) then return 1 end
    return DUI.Movers.Scale()
end

-- One of the window's panel settings, read the way the game's panel manager
-- reads them: from the frame once it holds them, else from UIPanelWindows.
local function panelAttr(f, name, key)
    if f:GetAttribute("UIPanelLayout-defined") then return f:GetAttribute("UIPanelLayout-" .. key) end
    local t = type(_G.UIPanelWindows) == "table" and _G.UIPanelWindows[name]
    return type(t) == "table" and t[key] or nil
end

-- The game's margin around a window it fits to the screen (UIParentPanelManager).
Scale.FIT_EXTRA = 20

-- The largest scale at which the window, with the game's margin, still fits
-- the screen. The game itself shrinks its big windows this way (the panel
-- setting checkFit: transmog, talents, professions, settings), and Daylight UI
-- holds every window it scales to the same rule, so a bigger Daylight UI scale
-- never pushes one off the screen.
function Scale.Fit(name, f)
    local num = function(v) return type(v) == "number" and not DUI.IsSecret(v) and v or 0 end
    local w = num(panelAttr(f, name, "width") or f:GetWidth())
    local h = num(panelAttr(f, name, "height") or f:GetHeight())
    local ew = num(panelAttr(f, name, "checkFitExtraWidth") or Scale.FIT_EXTRA) + num(panelAttr(f, name, "extraWidth"))
    local eh = num(panelAttr(f, name, "checkFitExtraHeight") or Scale.FIT_EXTRA) + num(panelAttr(f, name, "extraHeight"))
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    if w <= 0 or h <= 0 or num(W) <= 0 or num(H) <= 0 then return nil end
    return math.min(W / (w + ew), H / (h + eh))
end

-- The saved scale times the Daylight UI scale, never more than fits the
-- screen. A window never scaled, at a Daylight UI scale of 1, is left alone,
-- and so is one its unlock handle sizes until it gets a Ctrl + wheel size of
-- its own.
function Scale.Apply(name)
    local f, own = hooked[name], Scale.Of(name)
    if not f or InCombatLockdown() then return end
    -- Nothing to set, whoever sizes it. Asked first: the game lays out its panels
    -- on every open and close, and the lists behind handled() are long.
    if not (own or applied[name]) and math.abs(DUI.Movers.Scale() - 1) < 0.001 then return end
    if not own and handled(name) then return end
    local master = masterFor(name)
    if not (own or applied[name]) and math.abs(master - 1) < 0.001 then return end
    applied[name] = true
    local s = (own or 1) * master
    local fit = Scale.Fit(name, f)
    if fit and s > fit then s = fit end
    if math.abs((f:GetScale() or 1) - s) > 0.001 then
        f:SetScale(s)
        -- A dragged window keeps its top-left corner on its spot.
        if ns.WindowMove then ns.WindowMove.Apply(name) end
    end
end

function Scale.ApplyAll()
    for name in pairs(hooked) do Scale.Apply(name) end
end

-- One Ctrl + wheel notch: a step bigger or smaller, saved.
function Scale.Wheel(name, delta)
    local f = hooked[name]
    if not (f and cfg) or InCombatLockdown() then return end
    local v = (Scale.Of(name) or (f:GetScale() or 1) / masterFor(name)) + (delta > 0 and Scale.STEP or -Scale.STEP)
    v = math.floor(math.max(Scale.MIN, math.min(Scale.MAX, v)) / Scale.STEP + 0.5) * Scale.STEP
    scales()[name] = v
    Scale.Apply(name)
end

local function hook(name, f)
    if hooked[name] or Scale.SKIP[name] then return end
    if type(f) ~= "table" or type(f.EnableMouseWheel) ~= "function" or type(f.HookScript) ~= "function" then return end
    hooked[name] = f
    if not Scale.NO_WHEEL[name] then
        f:EnableMouseWheel(true)
        f:HookScript("OnMouseWheel", function(_, delta)
            if IsControlKeyDown and IsControlKeyDown() then Scale.Wheel(name, delta) end
        end)
    end
    f:HookScript("OnShow", function() Scale.Apply(name) end)
    Scale.Apply(name)
end

-- Every listed window that exists so far (more appear as addons load).
function Scale.Scan()
    if InCombatLockdown() then
        DUI.AfterCombat(Scale.Scan, "skins:windowScale")
        return
    end
    local list = _G.UIPanelWindows
    if type(list) ~= "table" then return end
    for name in pairs(list) do
        if type(name) == "string" then hook(name, _G[name]) end
    end
end

local started = false
function Scale.Start(c)
    cfg = c
    if not started then
        started = true
        DUI.RegisterEvent("ADDON_LOADED", DUI.Soon(Scale.Scan))
        if type(_G.UpdateUIPanelPositions) == "function" then
            hooksecurefunc("UpdateUIPanelPositions", Scale.ApplyAll)
        end
        DUI.Movers.onResetAll[#DUI.Movers.onResetAll + 1] = Scale.Reset
        -- A new Daylight UI scale reaches the game's windows too.
        DUI.On("StyleChanged", Scale.ApplyAll)
        -- On a UI scale event the game puts every open panel back to its own
        -- size. Put each window's size back once the game is done, even when the
        -- event changed nothing else and so brings no repaint.
        DUI.RegisterEvent("UI_SCALE_CHANGED", function()
            C_Timer.After(0, function() DUI.AfterCombat(Scale.ApplyAll, "skins:windowScale") end)
        end)
    end
    Scale.Scan()
    Scale.ApplyAll()
end

-- /dui reset: every window back to the Daylight UI scale alone.
function Scale.Reset()
    local t = scales()
    if not t then return end
    for name in pairs(t) do
        t[name] = nil
        Scale.Apply(name)
    end
    -- The loot window uses the master scale, so reapply that instead of 1.
    DUI.Movers.ApplyAll()
end
