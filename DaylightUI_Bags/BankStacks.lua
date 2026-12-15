-- Add to existing stacks: a button in the bank's tool row puts every bag item
-- the shown bank already holds some of into that bank, and leaves the rest in
-- the bags. Each item tops up the bank's part stacks of it first, then takes a
-- free bank slot (one its bag type can hold). One move at a time, a short beat
-- apart (the game locks both slots while one lands), the next move worked out
-- afresh each beat. Stops in combat, when the bank closes or shows another bank,
-- or when you pick something up. Items the bank refuses
-- (C_Bank.IsItemAllowedInBankType), kept slots (Keep.lua) and the keyring stay
-- in the bags, and an item the game wouldn't move is left alone after.

local _, ns = ...
local DUI = DaylightUI

local BankStacks = {}
ns.BankStacks = BankStacks

BankStacks.ICON = "ui-plus.png"
BankStacks.DELAY = 0.15       -- seconds between moves, as the bag's own stacking
BankStacks.MAX_MOVES = 200    -- cap per click
BankStacks.LAND_WAIT = 3      -- seconds a move may take to land before going on

local running = false

local function infoAt(bag, slot) return ns.Items.InfoAt(bag, slot) end
local cursorBusy = ns.Items.CursorBusy

-- A special bank bag only takes its own item type.
local function fits(family, itemID)
    return family == 0 or bit.band(family, ns.Swap.ItemFamily(itemID)) ~= 0
end

-- The shown bank's slots in order, each { bag, slot, info, family }.
local function bankSlots()
    local out = {}
    for _, c in ipairs(ns.Bank.List()) do
        local _, family = C_Container.GetContainerNumFreeSlots(c.id)
        if type(family) ~= "number" then family = 0 end
        for slot = 1, ns.Bags.NumSlots(c.id) do
            out[#out + 1] = { bag = c.id, slot = slot, info = infoAt(c.id, slot), family = family }
        end
    end
    return out
end

-- Where an item goes: its first part stack in the bank, else the first free slot
-- that can hold it. A locked part stack (a move still landing) means wait, not a
-- fresh slot.
local function target(bank, itemID)
    for _, s in ipairs(bank) do
        local info = s.info
        if info and info.itemID == itemID then
            local size = info.hyperlink and ns.Stack.MaxStack(info.hyperlink)
            if size and size > 1 and (info.stackCount or 0) < size then
                if info.isLocked then return nil, true end
                return s
            end
        end
    end
    for _, s in ipairs(bank) do
        if not s.info and fits(s.family, itemID) then return s end
    end
end

-- The next move, { from = { bag, slot }, to = { bag, slot }, itemID }, or
-- { wait = true } while a slot it needs is locked, or nil when nothing is left.
-- skip holds item IDs left alone.
function BankStacks.Next(skip)
    skip = skip or {}
    local bank = bankSlots()
    local held = {}
    for _, s in ipairs(bank) do
        local id = s.info and s.info.itemID
        if type(id) == "number" then held[id] = true end
    end
    if next(held) == nil then return nil end
    local waiting = false
    for _, s in ipairs(ns.Bags.Slots()) do
        if s.section ~= "keyring" then
            local bag, slot = s.bag, s.button:GetID()
            local info = infoAt(bag, slot)
            local id = info and info.itemID
            if type(id) == "number" and held[id] and not skip[id]
                and ns.Keep.At(bag, slot) == nil and not ns.Bank.Refuses(bag, slot) then
                if info.isLocked then
                    waiting = true
                else
                    local to, wait = target(bank, id)
                    if to then
                        return { from = { bag = bag, slot = slot }, to = { bag = to.bag, slot = to.slot }, itemID = id }
                    end
                    waiting = waiting or wait == true
                end
            end
        end
    end
    if waiting then return { wait = true } end
end

-- Stopped by a fight, the bank closing or showing another bank.
local function stopped(bankType)
    return ns.Items.InCombat() or not ns.Bank.open or ns.Bank.bankType ~= bankType
end

local step

-- Each beat runs guarded: an error ends the run instead of leaving it stuck.
local function beat(...)
    if not DUI.SafeCall(step, ...) then running = false end
end

step = function(bankType, moves, skip)
    if stopped(bankType) or moves >= BankStacks.MAX_MOVES or cursorBusy() then
        running = false
        return
    end
    local m = BankStacks.Next(skip)
    if not m then
        running = false
        return
    end
    if not m.wait then
        local before = infoAt(m.from.bag, m.from.slot)
        local link, count = before.hyperlink, before.stackCount
        C_Container.PickupContainerItem(m.from.bag, m.from.slot)
        C_Container.PickupContainerItem(m.to.bag, m.to.slot)
        -- Whatever didn't fit goes back where it came from.
        if cursorBusy() and type(ClearCursor) == "function" then ClearCursor() end
        -- Until the server answers, both slots read as before, locked: only an
        -- unlocked slot that still holds the same stack was refused.
        local waited = 0
        local function landed()
            local now, there = infoAt(m.from.bag, m.from.slot), infoAt(m.to.bag, m.to.slot)
            local locked = (now and now.isLocked) or (there and there.isLocked)
            if locked and waited < BankStacks.LAND_WAIT and not stopped(bankType) then
                waited = waited + BankStacks.DELAY
                C_Timer.After(BankStacks.DELAY, landed)
                return
            end
            if not locked and now and now.hyperlink == link and now.stackCount == count then skip[m.itemID] = true end
            beat(bankType, moves + 1, skip)
        end
        C_Timer.After(BankStacks.DELAY, landed)
        return
    end
    C_Timer.After(BankStacks.DELAY, function() beat(bankType, moves + 1, skip) end)
end

-- The button's click. A run already going just carries on.
function BankStacks.Run()
    if running then return end
    local bankType = ns.Bank.bankType
    if bankType == nil or stopped(bankType) or cursorBusy() then return end
    if type(C_Container.PickupContainerItem) ~= "function" then return end
    running = true
    beat(bankType, 0, {})
end
