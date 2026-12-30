-- Sizes in physical screen pixels, so borders stay crisp at any UI scale
-- (especially 4K at small scales). `perfect` is one physical pixel in UI
-- units at effective scale 1.

local ADDON_NAME, DUI = ...

local Pixel = {}
DUI.Pixel = Pixel

local physicalHeight

function Pixel.Refresh()
    local _, h = GetPhysicalScreenSize()
    if h and h > 0 then
        physicalHeight = h
    elseif not physicalHeight then
        physicalHeight = 1080
    end
    Pixel.perfect = 768 / physicalHeight
end
Pixel.Refresh()

-- Frames that hold a game window shrunk out of sight while it waits (the window
-- kit's aside holder), keyed to true. A border sized for a pixel at that scale
-- came back hundreds of pixels thick once the window was handed back to the
-- game at its real size, so a frame inside one measures pixels as if the
-- holder weren't there.
Pixel.holders = setmetatable({}, { __mode = "k" })
Pixel.HELD_BELOW = 0.05 -- no real window draws this small; only then are the holders looked for

function Pixel.Holder(frame) Pixel.holders[frame] = true end

local function unheld(frame, es)
    local f, depth = frame, 0
    while f and depth < 40 do
        if Pixel.holders[f] then
            local s = f:GetScale()
            if type(s) == "number" and s > 0 then return es / s end
            return es
        end
        f = f.GetParent and f:GetParent()
        depth = depth + 1
    end
    return es
end

-- One physical pixel in frame's coordinate space.
function Pixel.Unit(frame)
    frame = frame or UIParent
    local es = frame:GetEffectiveScale()
    if not es or es <= 0 then es = 1 end
    if es < Pixel.HELD_BELOW then es = unheld(frame, es) end
    return Pixel.perfect / es
end

function Pixel.Px(frame, n)
    return n * Pixel.Unit(frame)
end

-- A small mark or icon (a padlock, a dot): `n` pixels on a 1080p screen, and
-- the same size to the eye on a bigger one, in whole pixels. Px alone suits
-- lines and borders, which should stay one crisp pixel; a mark sized that way
-- came out half as big on a 4K screen and was hard to see.
function Pixel.Art(frame, n)
    local grow = math.max(1, (768 / 1080) / Pixel.perfect)
    return Pixel.Snap(frame, n * grow * Pixel.Unit(frame))
end

-- Nearest whole physical pixel. The epsilon keeps values sitting exactly on a
-- boundary from flipping between reloads.
function Pixel.Snap(frame, v)
    local u = Pixel.Unit(frame)
    local px = v / u
    if px >= 0 then
        px = math.floor(px + 0.5 + 0.001)
    else
        px = -math.floor(-px + 0.5 + 0.001)
    end
    return px * u
end

-- The UI scale. Spots are saved from the screen's center in UI units, and the
-- screen is 768 / scale units tall. If the client changes the scale on its own
-- (a new resolution, another monitor, its settings reset), every frame away
-- from the center slides toward or off the edges. So the scale is saved
-- account-wide and put back whenever the client changes it. The first one
-- saved is the one the game had, so nothing changes size when this starts.

Pixel.SCALE_MIN, Pixel.SCALE_MAX = 0.4, 1.15

local function clampScale(v)
    return math.max(Pixel.SCALE_MIN, math.min(Pixel.SCALE_MAX, v))
end

function Pixel.UIScale()
    local v = DUI.DB.Root().uiScale
    if type(v) == "number" and v == v then return clampScale(v) end
end

-- The scale the game had when Daylight UI first took it over.
function Pixel.GameScale()
    local v = DUI.DB.Root().uiScaleGame
    if type(v) == "number" and v == v then return clampScale(v) end
end

-- The pixel size and UI scale the last whole repaint drew with. The client
-- sends UI_SCALE_CHANGED and DISPLAY_SIZE_CHANGED at times when neither changed
-- (or the scale only for a moment, before the saved one goes back), and a whole
-- repaint costs a hitch of about a quarter of a second.
local painted = {}
DUI.On("RepaintCore", function()
    Pixel.Refresh()
    painted.perfect, painted.scale = Pixel.perfect, UIParent:GetScale()
end)

local function repaintIfMoved()
    local scale = UIParent:GetScale()
    if Pixel.perfect ~= painted.perfect or type(scale) ~= "number" or type(painted.scale) ~= "number"
        or math.abs(scale - painted.scale) >= 0.0001 then
        DUI.NotifyStyleChanged()
    end
end

-- Puts the saved scale on UIParent. It is set even when it looks the same,
-- since the client may have just put its own on; the areas are told only when
-- it really changed. tell: run the areas' UI_SCALE_CHANGED handlers, which the
-- client doesn't fire for a scale set from code.
local telling = false
local function applyScale(tell)
    local s = Pixel.UIScale()
    if not s then return end
    local changed = math.abs((UIParent:GetScale() or 1) - s) >= 0.0001
    UIParent:SetScale(s)
    if not changed then return end
    if tell then
        telling = true
        DUI.RunEvent("UI_SCALE_CHANGED")
        telling = false
    end
    repaintIfMoved()
end

-- UIParent can't be resized in a fight, a reload in one included.
local function applySoon(tell)
    DUI.AfterCombat(function() applyScale(tell) end, "uiscale")
end

function Pixel.SetUIScale(v)
    if type(v) ~= "number" or v ~= v then return end
    DUI.DB.Root().uiScale = clampScale(v)
    applySoon(true)
end

-- Reads the screen size again; repaints only when a pixel's size changed.
local function rereadScreen()
    local before = Pixel.perfect
    Pixel.Refresh()
    if Pixel.perfect ~= before then DUI.NotifyStyleChanged() end
end

-- Set as early as the saved value exists, then again at login.
local loggedIn = false
local moved = false   -- Settle changed the scale and the areas haven't heard yet
-- Puts the saved scale on just before the modules are built. False in a fight,
-- when it can't be: the login then repaints once the fight is over, as before.
function Pixel.Settle()
    if InCombatLockdown() then return false end
    local before = UIParent:GetScale()
    applyScale(false)
    moved = UIParent:GetScale() ~= before
    Pixel.settled = true
    return true
end
DUI.RegisterEvent("ADDON_LOADED", function(_, name)
    if name == ADDON_NAME then applySoon(false) end
end)
-- The client puts its own scale on during login, after ADDON_LOADED, so the
-- login is where the saved one goes back for good. Before it, the client's
-- own changes are left to this.
DUI.RegisterEvent("PLAYER_LOGIN", function()
    loggedIn = true
    if moved then
        moved = false
        telling = true
        DUI.RunEvent("UI_SCALE_CHANGED")
        telling = false
    end
    applySoon(true)
end)
-- Loading screens don't set the scale (the client tells through
-- UI_SCALE_CHANGED when it changes one); the first one keeps the scale the
-- game had, so nothing changes size when this starts.
DUI.RegisterEvent("PLAYER_ENTERING_WORLD", function()
    local root = DUI.DB.Root()
    if root.uiScale == nil then
        root.uiScale = clampScale(UIParent:GetScale() or 1)
        root.uiScaleGame = root.uiScale
    end
    rereadScreen()
end)
-- Handlers of this event registered after this one (every area's) run at the
-- right scale when it is put back at once. In a fight it waits, and the areas
-- are told again once it is back.
DUI.RegisterEvent("UI_SCALE_CHANGED", function()
    Pixel.Refresh()
    if loggedIn and not telling then
        if InCombatLockdown() then applySoon(true) else applyScale(false) end
    end
    repaintIfMoved()
end)
DUI.RegisterEvent("DISPLAY_SIZE_CHANGED", function()
    Pixel.Refresh()
    repaintIfMoved()
end)
