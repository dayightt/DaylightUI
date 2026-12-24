-- New ranks on your bars: when you learn rank N of a spell, every action slot holding
-- rank N-1 gets rank N. A lower rank kept on a bar on purpose (rank 1 to save mana)
-- is left alone, as are macros. Ranks come from the game's rank text ("Rank 3" in any
-- language, its last number), the same way the spellbook reads them. Out of combat
-- only (placing an action is protected), and never while something is on the
-- cursor. Controlled by the `rankUp` setting (on by default).
-- The game's controller bars keep their actions in slots of their own, past
-- the ones above (from C_GamepadUI.GetFirstGamepadActionStorageSlotIndex, 3
-- pages of 28: Pad.SlotOf). While the game's controller mode is on those get
-- new ranks too, and come back after a talent set switch, under the same
-- switch. So do the controller's extra buttons (PadExtra.RankUp).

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

-- The controller bars' slots, in the game's controller mode: the first one and the last.
function RU.PadRange()
    local Pad = DUI.Pad
    if not (Pad and Pad.On and Pad.On()) then return nil end
    local first = call(C_GamepadUI and C_GamepadUI.GetFirstGamepadActionStorageSlotIndex)
    if type(first) ~= "number" or first < 1 then return nil end
    return first, first + (Pad.BAR_PAGES or 3) * (Pad.BAR_PAGE_SLOTS or 28) - 1
end

-- Every slot your bars use: 1 to RU.SLOTS, then the controller bars' (once each).
local function slots()
    local out, seen = {}, {}
    for slot = 1, RU.SLOTS do out[#out + 1] = slot; seen[slot] = true end
    local first, last = RU.PadRange()
    if first then
        for slot = first, last do
            if not seen[slot] then out[#out + 1] = slot end
        end
    end
    return out
end

-- The slots holding the rank just below this one.
function RU.Slots(newID)
    local out = {}
    local name, r = nameOf(newID), RU.RankOf(newID)
    if type(name) ~= "string" or not r or r < 2 then return out end
    for _, slot in ipairs(slots()) do
        local kind, id = GetActionInfo(slot)
        if kind == "spell" and type(id) == "number" and id ~= newID and nameOf(id) == name
            and RU.RankOf(id) == r - 1 then
            out[#out + 1] = slot
        end
    end
    return out
end

-- Spell ranks are WoW: Forever's, so nothing here runs on retail.
function RU.On() return not DUI.IS_RETAIL and DUI:Get("ActionBars", "rankUp") ~= false end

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
-- learned events around it are not training, and nothing is placed while the
-- new set's bars arrive.
local swappedAt
function RU.Swapping()
    return swappedAt ~= nil and GetTime() - swappedAt < RU.SWAP_QUIET
end
RU.SWAP_QUIET = 3  -- seconds

-- ---------------------------------------------------------------------
-- The other talent set's bars. Some classes (a warrior on Forever) keep only
-- their newest rank: training it takes the old one out of the spellbook, and
-- the game swaps it on the bars in use, but the other set's bars still hold
-- the old rank, and the game takes it off them on the switch. So each set's
-- spells are remembered per slot, and after a switch a slot that holds nothing
-- gets back the rank of that spell you know now, but only when the rank it held
-- has left your spellbook: an empty button whose spell you still know was left
-- empty on purpose (a priest's unused buttons got the other set's spells).
-- ---------------------------------------------------------------------

local setNow   -- the talent set the bars belong to, from the switch event
RU.MEMORY_V = 3

local function currentSet()
    if setNow then return setNow end
    local DB = DUI.DB
    return DB and DB.SpecGroup and DB.SpecGroup() or 1
end

-- Remembered spells per set: DB.Character().barSpells[set][slot] = spell id.
function RU.Remembered(set)
    local DB = DUI.DB
    local c = DB and DB.Character and DB.Character()
    if type(c) ~= "table" then return nil end
    -- Older lists held names, some with the other set's spells: start them over
    -- once (each set fills again the next time it is used).
    if c.barSpellsV ~= RU.MEMORY_V then c.barSpells, c.barSpellsV = nil, RU.MEMORY_V end
    if type(c.barSpells) ~= "table" then c.barSpells = {} end
    local t = c.barSpells[set]
    if type(t) ~= "table" then t = {}; c.barSpells[set] = t end
    return t
end

-- Writes down what the bars hold now. An empty slot is only forgotten when the
-- player took the spell off (it is on the cursor), never when the game emptied
-- it, so a slot the game cleared keeps its name until it is put back.
-- `taken` says the player lifted the spell off (it was on the cursor when the slot
-- changed); by default the cursor is read now.
function RU.Remember(slot, taken)
    if RU.Swapping() then return end
    local t = RU.Remembered(currentSet())
    if not t then return end
    if taken == nil then taken = GetCursorInfo() ~= nil end
    for _, s in ipairs(slot and { slot } or slots()) do
        local kind, id = GetActionInfo(s)
        if kind ~= nil then
            t[s] = kind == "spell" and type(id) == "number" and id or nil
        elseif slot and taken then
            t[s] = nil
        end
    end
end

-- The game can hand over the new set's bars a moment before it says the set
-- changed. Written down at once, those slots would land in the set being left,
-- and switching back would fill its empty buttons with the other set's spells.
-- So each change waits RU.HOLD seconds and is dropped if a switch came meanwhile.
RU.HOLD = 1  -- seconds
local held, holding = {}, false

local function writeHeld()
    holding = false
    local list = held
    held = {}
    for slot, change in pairs(list) do
        if not (swappedAt and swappedAt >= change.at) then
            if slot == "all" then RU.Remember() else RU.Remember(slot, change.taken) end
        end
    end
end

function RU.SlotChanged(slot)
    local key = (type(slot) == "number" and slot > 0 and slot <= RU.SLOTS) and slot or "all"
    held[key] = { at = GetTime(), taken = GetCursorInfo() ~= nil }
    if not holding then
        holding = true
        C_Timer.After(RU.HOLD, writeHeld)
    end
end

-- The spell of that name you know now (by name the game answers with the one in
-- your spellbook), or nil.
function RU.KnownByName(name)
    local info = call(C_Spell and C_Spell.GetSpellInfo, name)
    local id = type(info) == "table" and info.spellID
    if type(id) ~= "number" then return nil end
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    if call(C_SpellBook and C_SpellBook.IsSpellKnown, id, bank) ~= true then return nil end
    return id
end

-- A remembered rank you no longer know: the spell of that name you know now, else nil.
function RU.Replacement(id)
    if type(id) ~= "number" then return nil end
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    if call(C_SpellBook and C_SpellBook.IsSpellKnown, id, bank) == true then return nil end
    local name = nameOf(id)
    local now = type(name) == "string" and RU.KnownByName(name) or nil
    return now ~= id and now or nil
end

-- After a switch: each slot this set remembers that is empty now, whose rank the
-- game took away, gets the rank you know now. Out of combat and with nothing on
-- the cursor, like any placing.
function RU.Restore()
    if not RU.On() then return 0 end
    if RU.Swapping() then return C_Timer.After(RU.SWAP_QUIET, RU.Restore) end
    if InCombatLockdown() then return DUI.AfterCombat(RU.Restore, "ActionBars.rankRestore") end
    if GetCursorInfo() then return C_Timer.After(RU.RETRY, RU.Restore) end
    local t = RU.Remembered(currentSet())
    local n = 0
    local first, last = RU.PadRange()
    for slot, was in pairs(t or {}) do
        -- The controller bars' slots only in the game's controller mode.
        local ours = type(slot) == "number" and (slot <= RU.SLOTS or (first and slot >= first and slot <= last))
        if ours and GetActionInfo(slot) == nil then
            local id = RU.Replacement(was)
            if id then
                C_Spell.PickupSpell(id)
                if GetCursorInfo() ~= "spell" then ClearCursor(); break end
                PlaceAction(slot)
                if GetCursorInfo() then PlaceAction(slot) end  -- the slot wasn't empty: put it back
                ClearCursor()
                n = n + 1
            end
        end
    end
    RU.Remember()
    return n
end

function RU.Flush()
    if not RU.On() or RU.Swapping() then wipe(queue); return end
    if InCombatLockdown() then return DUI.AfterCombat(RU.Flush, "ActionBars.rankUp") end
    if GetCursorInfo() then return C_Timer.After(RU.RETRY, RU.Flush) end
    local list = queue
    queue = {}
    table.sort(list, function(a, b) return (RU.RankOf(a) or 0) < (RU.RankOf(b) or 0) end)
    for _, id in ipairs(list) do
        RU.Apply(id)
        -- The controller's extra buttons keep their spells by number: theirs too.
        if ns.PadExtra and ns.PadExtra.RankUp then DUI.SafeCall(ns.PadExtra.RankUp, id) end
    end
end

function RU.Learned(id)
    if type(id) ~= "number" or not RU.On() or RU.Swapping() then return end
    queue[#queue + 1] = id
    if #queue == 1 then C_Timer.After(RU.WAIT, RU.Flush) end
end

if not DUI.IS_RETAIL then
    DUI.RegisterEvent("LEARNED_SPELL_IN_SKILL_LINE", function(_, id) RU.Learned(id) end)
    DUI.RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", function(_, curr)
        swappedAt = GetTime()
        if curr == 1 or curr == 2 then setNow = curr end
        wipe(queue)
        C_Timer.After(RU.SWAP_QUIET, RU.Restore)
    end)
    -- Slot changes are written down; a whole pass once the bars are in after login.
    DUI.RegisterEvent("ACTIONBAR_SLOT_CHANGED", function(_, slot) RU.SlotChanged(slot) end)
    DUI.RegisterEvent("PLAYER_ENTERING_WORLD", function() C_Timer.After(RU.SWAP_QUIET, function() RU.Remember() end) end)
end
