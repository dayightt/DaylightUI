-- Your target dodged YOUR attack: what opens Overpower. The game says when the
-- target dodges (UNIT_COMBAT's action stays plain) but not whose attack it was,
-- and the combat log is closed to addons. In a group the target dodges the tank
-- and every other melee too, and only your own dodged attack gives you the
-- window, so each dodge is matched to your own attacks by time instead:
--   * a special attack's result comes in the same moment as its cast;
--   * a weapon swing's result comes a set delay after PLAYER_SWING (the swing's
--     animation: about 0.45 s with a one-hander, 0.66 to 0.74 s with a staff,
--     seen on this client by other combat text addons).
-- That delay is learned while you fight alone, where every result on your
-- target is yours, so a teammate's dodge only counts when it lands right where
-- yours would have.

local _, DUI = ...

local Dodges = {}
DUI.Dodges = Dodges

Dodges.WIDE = { 0.2, 0.95 } -- a swing's result, before its delay is learned
Dodges.NEAR = 0.12          -- once learned: this close to it
Dodges.CAST = 0.2           -- a special attack's result after its cast
Dodges.SAMPLES = 9          -- delays kept per hand
Dodges.LEARN_FROM = 3       -- delays seen before the learned one is used

-- What a swing can end in on the target (UNIT_COMBAT's action).
local RESULTS = { WOUND = true, DODGE = true, PARRY = true, BLOCK = true, MISS = true, DEFLECT = true, ABSORB = true }

local isSecret = DUI.IsSecret
local swings = {}   -- { at, hand, taken } of recent melee swings, oldest first
local castAt = nil
local delays = { main = {}, off = {} }
local learned = {}  -- hand -> the middle delay seen
local watching = false

local function hands()
    local T = Enum and Enum.PlayerSwingType
    if type(T) ~= "table" then return {} end
    local h = {}
    if T.MainHand then h[T.MainHand] = "main" end
    if T.OffHand then h[T.OffHand] = "off" end
    return h
end
local HANDS

local function middle(list)
    local c = {}
    for i = 1, #list do c[i] = list[i] end
    table.sort(c)
    return c[math.floor((#c + 1) / 2)]
end

local function fits(s, gap)
    local d = learned[s.hand]
    if d then return math.abs(gap - d) <= Dodges.NEAR end
    return gap >= Dodges.WIDE[1] and gap <= Dodges.WIDE[2]
end

-- Your swing whose result could be landing now, or nil.
local function swingFor(now)
    for i = #swings, 1, -1 do
        local s = swings[i]
        if not s.taken and fits(s, now - s.at) then return s end
    end
end

local function prune(now)
    while swings[1] and now - swings[1].at > Dodges.WIDE[2] + 0.5 do table.remove(swings, 1) end
end

-- Alone, every result on your target is yours: learn the swing's delay.
local function learn(s, now)
    if type(IsInGroup) == "function" and IsInGroup() then return end
    local list = delays[s.hand]
    list[#list + 1] = now - s.at
    if #list > Dodges.SAMPLES then table.remove(list, 1) end
    if #list >= Dodges.LEARN_FROM then learned[s.hand] = middle(list) end
end

-- Whether a result on your target right now can be one of your attacks.
-- Marks the swing as used, so one swing never explains two results.
function Dodges.Yours(now)
    now = now or GetTime()
    if castAt and now - castAt >= 0 and now - castAt <= Dodges.CAST then return true end
    local s = swingFor(now)
    if not s then return false end
    s.taken = true
    return true
end

local function onSwing(_, _, swingType)
    if isSecret(swingType) then return end
    HANDS = HANDS or hands()
    local hand = HANDS[swingType]
    if not hand then return end
    local now = GetTime()
    prune(now)
    swings[#swings + 1] = { at = now, hand = hand }
end

local function onCast()
    castAt = GetTime()
end

local function onTargetResult(_, _, action)
    if isSecret(action) or not RESULTS[action] then return end
    local now = GetTime()
    -- A special attack's result: it isn't a swing's, so it teaches nothing.
    local fromCast = castAt and now - castAt >= 0 and now - castAt <= Dodges.CAST
    local s = not fromCast and swingFor(now)
    if s then learn(s, now) end
    if action ~= "DODGE" then
        if s then s.taken = true end
        return
    end
    if Dodges.Yours(now) then DUI.Fire("TargetDodgedYou", now) end
end

-- New weapons swing at another speed: learn again.
local function onGear(_, slot)
    if slot ~= nil and slot ~= 16 and slot ~= 17 then return end
    delays.main, delays.off, learned = {}, {}, {}
end

-- Starts listening, once, for whoever needs it (a warrior watching Overpower).
-- Fires DUI.On("TargetDodgedYou", fn(now)) on each dodge of yours.
function Dodges.Watch()
    if watching then return end
    watching = true
    DUI.RegisterEvent("PLAYER_SWING", onSwing)
    DUI.RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", onCast, "player")
    DUI.RegisterUnitEvent("UNIT_COMBAT", onTargetResult, "target")
    DUI.RegisterEvent("PLAYER_EQUIPMENT_CHANGED", onGear)
    DUI.RegisterEvent("PLAYER_TARGET_CHANGED", function() swings = {} end)
end

-- Tests: what was learned, and back to nothing.
function Dodges.Learned(hand) return learned[hand or "main"] end
function Dodges.Reset()
    swings, castAt, learned = {}, nil, {}
    delays = { main = {}, off = {} }
end
