-- New ranks on your bars: when you learn rank N of a spell, every action slot holding
-- rank N-1 gets rank N. A lower rank kept on a bar on purpose (rank 1 to save mana)
-- is left alone, as are macros. Ranks come from the game's rank text ("Rank 3" in any
-- language, its last number), the same way the spellbook reads them. Out of combat
-- only (placing an action is protected), and never while something is on the
-- cursor. Controlled by the `rankUp` setting (on by default).

local _, ns = ...
local DUI = DaylightUI

local RU = {}
ns.RankUp = RU

RU.SLOTS = 180     -- every action slot the game has
RU.WAIT = 0.5      -- seconds; a trainer burst (Train All) is handled in rank order
RU.RETRY = 1       -- seconds; retry later while something is on the cursor

local queue = {}   -- learned spell ids waiting to be applied

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a = pcall(fn, ...)
    if ok then return a end
end

local function nameOf(id) return call(C_Spell and C_Spell.GetSpellName, id) end

-- The rank number from the game's rank text, or nil for a spell with no ranks.
function RU.RankOf(id)
    local t = call(C_Spell and C_Spell.GetSpellSubtext, id)
    if type(t) ~= "string" then return nil end
    return tonumber(string.match(t, "(%d+)%D*$"))
end

-- The slots holding the rank just below this one.
function RU.Slots(newID)
    local out = {}
    local name, r = nameOf(newID), RU.RankOf(newID)
    if type(name) ~= "string" or not r or r < 2 then return out end
    for slot = 1, RU.SLOTS do
        local kind, id = GetActionInfo(slot)
        if kind == "spell" and type(id) == "number" and id ~= newID and nameOf(id) == name
            and RU.RankOf(id) == r - 1 then
            out[#out + 1] = slot
        end
    end
    return out
end

function RU.On() return DUI:Get("ActionBars", "rankUp") ~= false end

local function holds(slot, name, rank)
    local kind, id = GetActionInfo(slot)
    return kind == "spell" and type(id) == "number" and nameOf(id) == name and RU.RankOf(id) == rank
end

-- Puts newID in each slot holding the rank below it. Returns how many changed.
-- Every step is checked before the cursor is cleared: clearing it throws away
-- whatever it holds, so anything but the old rank just swapped off goes back
-- into its slot instead. A swap that didn't land leaves the slot as it was.
function RU.Apply(newID)
    local n = 0
    local name, r = nameOf(newID), RU.RankOf(newID)
    for _, slot in ipairs(RU.Slots(newID)) do
        if GetCursorInfo() then return n end
        if holds(slot, name, r - 1) then
            C_Spell.PickupSpell(newID)
            if GetCursorInfo() ~= "spell" then
                ClearCursor()
                return n
            end
            PlaceAction(slot)
            if holds(slot, name, r) then
                ClearCursor()     -- the old rank, lifted off by the swap
                n = n + 1
            elseif GetCursorInfo() then
                PlaceAction(slot) -- put back what came off
                ClearCursor()
            end
        end
    end
    return n
end

-- Swapping talent sets swaps every bar and teaches and unteaches spells, so the
-- learned events around it are not training. Placing actions while the new
-- set's bars are still arriving emptied slots, so nothing is placed then.
local swappedAt
function RU.Swapping()
    return swappedAt ~= nil and GetTime() - swappedAt < RU.SWAP_QUIET
end
RU.SWAP_QUIET = 3  -- seconds

function RU.Flush()
    if not RU.On() or RU.Swapping() then wipe(queue); return end
    if InCombatLockdown() then return DUI.AfterCombat(RU.Flush, "ActionBars.rankUp") end
    if GetCursorInfo() then return C_Timer.After(RU.RETRY, RU.Flush) end
    local list = queue
    queue = {}
    table.sort(list, function(a, b) return (RU.RankOf(a) or 0) < (RU.RankOf(b) or 0) end)
    for _, id in ipairs(list) do RU.Apply(id) end
end

function RU.Learned(id)
    if type(id) ~= "number" or not RU.On() or RU.Swapping() then return end
    queue[#queue + 1] = id
    if #queue == 1 then C_Timer.After(RU.WAIT, RU.Flush) end
end

DUI.RegisterEvent("LEARNED_SPELL_IN_SKILL_LINE", function(_, id) RU.Learned(id) end)
DUI.RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", function()
    swappedAt = GetTime()
    wipe(queue)
end)
