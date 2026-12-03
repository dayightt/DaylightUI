-- Your target dodged YOUR attack: what opens Overpower. The game says when the
-- target dodges (UNIT_COMBAT's action stays plain) but not whose attack it was,
-- and the combat log is closed to addons. In a group the target dodges the tank
-- and every other melee too, and only your own dodged attack gives you the
-- window, so each dodge is matched to your own attacks by time instead:
--   * a special attack's result comes in the same moment as its cast;
--   * a weapon swing's result comes a set delay after PLAYER_SWING (the swing's
--     animation: about 0.45 s with a one-hander, 0.66 to 0.74 s with a staff,
--     seen on this client by other combat text addons).
-- That delay is learned from swings whose window holds a single result, which
-- can only be the swing's own, and kept per kind of weapon over reloads. Until
-- it's known, a group's dodges don't count against swings at all: a raid boss
-- dodges someone every moment, so any wide guess lit Overpower all fight.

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
local SLOTS = { main = 16, off = 17 }

local isSecret = DUI.IsSecret
local swings = {}   -- { at, hand, taken, results, gap, shared } of recent swings, oldest first
local castAt = nil
local delays = { main = {}, off = {} }
local learned = {}  -- hand -> the middle delay seen
local kinds = nil   -- hand -> "main:<weapon subclass>", read once per gear change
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

local function grouped()
    return type(IsInGroup) == "function" and IsInGroup() == true
end

-- The kind of weapon in a hand: the swing's animation, and so its delay, goes by it.
local function kindOf(hand)
    kinds = kinds or {}
    if kinds[hand] == nil then
        kinds[hand] = false
        local id = type(GetInventoryItemID) == "function" and GetInventoryItemID("player", SLOTS[hand])
        local info = C_Item and C_Item.GetItemInfoInstant
        if type(id) == "number" and not isSecret(id) and type(info) == "function" then
            local _, _, _, _, _, class, sub = info(id)
            if class == 2 and type(sub) == "number" then kinds[hand] = hand .. ":" .. sub end
        end
    end
    return kinds[hand] or nil
end

local function kept()
    local root = DUI.DB and DUI.DB.Root and DUI.DB.Root()
    if type(root) ~= "table" then return nil end
    root.swingDelays = root.swingDelays or {}
    return root.swingDelays
end

local function delayOf(hand)
    if learned[hand] then return learned[hand] end
    local key, saved = kindOf(hand), kept()
    local d = key and saved and saved[key]
    return type(d) == "number" and d or nil
end

local function fits(s, gap)
    local d = delayOf(s.hand)
    if d then return math.abs(gap - d) <= Dodges.NEAR end
    if grouped() then return false end
    return gap >= Dodges.WIDE[1] and gap <= Dodges.WIDE[2]
end

-- Your swing whose result could be landing now, or nil.
local function swingFor(now)
    for i = #swings, 1, -1 do
        local s = swings[i]
        if not s.taken and fits(s, now - s.at) then return s end
    end
end

local function learn(hand, gap)
    local list = delays[hand]
    list[#list + 1] = gap
    if #list > Dodges.SAMPLES then table.remove(list, 1) end
    if #list < Dodges.LEARN_FROM then return end
    learned[hand] = middle(list)
    local key, saved = kindOf(hand), kept()
    if key and saved then saved[key] = learned[hand] end
end

-- A swing whose window has closed with one result in it, that no other swing
-- of yours could claim, saw its own result: learn its delay. Then drop old ones.
local function settle(now)
    for i = 1, #swings do
        local s = swings[i]
        if not s.done and now - s.at > Dodges.WIDE[2] then
            s.done = true
            if s.results == 1 and not s.shared then learn(s.hand, s.gap) end
        end
    end
    while swings[1] and swings[1].done and now - swings[1].at > Dodges.WIDE[2] + 0.5 do table.remove(swings, 1) end
end

local function castNow(now)
    return castAt ~= nil and now - castAt >= 0 and now - castAt <= Dodges.CAST
end

-- Whether a result on your target right now can be one of your attacks.
-- Marks the swing as used, so one swing never explains two results.
function Dodges.Yours(now)
    now = now or GetTime()
    if castNow(now) then return true end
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
    settle(now)
    swings[#swings + 1] = { at = now, hand = hand, results = 0 }
end

-- Only an attack has a result on the target: a shout, a stance or Bloodrage
-- going off as a teammate's attack is dodged isn't yours.
local function onCast(_, _, _, spellID)
    local harmful = C_Spell and C_Spell.IsSpellHarmful
    if type(harmful) == "function" and type(spellID) == "number" and not isSecret(spellID) then
        local yes = harmful(spellID)
        if not isSecret(yes) and yes == false then return end
    end
    castAt = GetTime()
end

local function onTargetResult(_, _, action)
    if isSecret(action) or not RESULTS[action] then return end
    local now = GetTime()
    settle(now)
    -- Count it in every open swing's window, for learning.
    local open = {}
    for i = 1, #swings do
        local s = swings[i]
        local gap = now - s.at
        if not s.done and gap >= Dodges.WIDE[1] and gap <= Dodges.WIDE[2] then
            s.results, s.gap = s.results + 1, gap
            open[#open + 1] = s
        end
    end
    if #open > 1 then for i = 1, #open do open[i].shared = true end end
    if action ~= "DODGE" then
        local s = not castNow(now) and swingFor(now)
        if s then s.taken = true end
        return
    end
    if Dodges.Yours(now) then DUI.Fire("TargetDodgedYou", now) end
end

-- New weapons swing at another speed: learn again.
local function onGear(_, slot)
    if slot ~= nil and slot ~= 16 and slot ~= 17 then return end
    delays.main, delays.off, learned, kinds = {}, {}, {}, nil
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

-- Tests: what was learned, and back to nothing (as after a reload: what's kept
-- per weapon stays).
function Dodges.Learned(hand) return learned[hand or "main"] end
function Dodges.Reset()
    swings, castAt, learned, kinds = {}, nil, {}, nil
    delays = { main = {}, off = {} }
end
