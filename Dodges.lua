-- Your target dodged YOUR attack: what opens Overpower. On Forever a warrior's
-- dodged attack gives them a combo point that lasts the 5 s window, in any
-- stance, and nobody else's dodge does; casting Overpower or the window
-- running out takes it away. So the combo point is the window itself.
--
-- Where the count reads plain, a point gained opens the window and none left
-- closes it. The game's docs say the count can come back secret in a fight
-- (OverpowerAlert reports it plain); then only the change itself is known, so
-- a change within PAIR of the target dodging counts as a new window, unless it
-- comes right after casting Overpower or as the window runs out (the point
-- leaving, while the target dodges a teammate's attack).

local _, DUI = ...

local Dodges = {}
DUI.Dodges = Dodges

Dodges.PAIR = 1.0    -- a dodge and its point, either order (seen 0.02 s before to 0.6 s after)
Dodges.SPENT = 0.5   -- a change this soon after casting Overpower is the point being spent
Dodges.WINDOW = 5    -- how long the point lasts
Dodges.EXPIRE = 0.3  -- a change this close to the window's end is the point running out

local COMBO = Enum and Enum.PowerType and Enum.PowerType.ComboPoints or 4
local OVERPOWER = { [7384] = true, [7887] = true, [11584] = true, [11585] = true }

local isSecret = DUI.IsSecret
local watching = false
local points = nil     -- the last plain count, nil when unknown
local changedAt = nil  -- a secret change not yet paired with a dodge
local dodgedAt = nil   -- a target dodge not yet paired with a change
local openedAt = nil
local spentAt = nil

-- The count, or nil when it's secret.
local function read()
    local v = UnitPower("player", COMBO)
    if isSecret(v) or type(v) ~= "number" then return nil end
    return v
end

local function open(now)
    openedAt, changedAt, dodgedAt = now, nil, nil
    DUI.Fire("TargetDodgedYou", now)
end

-- A secret change that can only be the point leaving.
local function leaving(now)
    if spentAt and now - spentAt <= Dodges.SPENT then return true end
    return openedAt ~= nil and math.abs(now - openedAt - Dodges.WINDOW) <= Dodges.EXPIRE
end

local function onPower(_, _, kind)
    if isSecret(kind) or kind ~= "COMBO_POINTS" then return end
    local now = GetTime()
    local v = read()
    if v then
        local was = points
        points = v
        if v > 0 and (was == nil or v > was) then
            open(now)
        elseif v == 0 and was ~= 0 then
            openedAt = nil
            DUI.Fire("DodgeWindowEnded")
        end
        return
    end
    points = nil
    if leaving(now) then return end
    if dodgedAt and now - dodgedAt <= Dodges.PAIR then open(now) else changedAt = now end
end

local function onTargetResult(_, _, action)
    if isSecret(action) or action ~= "DODGE" then return end
    -- A plain count answers by itself.
    if read() then return end
    local now = GetTime()
    if changedAt and now - changedAt <= Dodges.PAIR then open(now) else dodgedAt = now end
end

local function onCast(_, _, _, spellID)
    if type(spellID) == "number" and not isSecret(spellID) and OVERPOWER[spellID] then
        spentAt = GetTime()
    end
end

-- Starts listening, once, for whoever needs it (a warrior watching Overpower).
-- Fires DUI.On("TargetDodgedYou", fn(now)) as a window opens or starts over,
-- and DUI.On("DodgeWindowEnded", fn) when a plain count says it's over early.
function Dodges.Watch()
    if watching then return end
    watching = true
    points = read()
    -- Swing timings learned by an older version: no longer used.
    local root = DUI.DB and DUI.DB.Root and DUI.DB.Root()
    if type(root) == "table" then root.swingDelays = nil end
    DUI.RegisterUnitEvent("UNIT_POWER_FREQUENT", onPower, "player")
    DUI.RegisterUnitEvent("UNIT_COMBAT", onTargetResult, "target")
    DUI.RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", onCast, "player")
end

-- Tests: back to nothing, as after a reload.
function Dodges.Reset()
    points, changedAt, dodgedAt, openedAt, spentAt = nil, nil, nil, nil, nil
end
