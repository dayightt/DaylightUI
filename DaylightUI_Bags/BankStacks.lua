-- Add to existing stacks: a button in the bank's tool row puts every bag item
-- the shown bank already holds some of into that bank, and leaves the rest in
-- the bags. Each item tops up the bank's part stacks of it first, then takes a
-- free bank slot (one its bag type can hold). Moves go out a few at a time, each
-- between slots no other move in flight touches; the game locks both slots
-- until the server answers, and each beat plans afresh from what's unlocked.
-- Stops in combat, when the bank closes or shows another bank, or when you pick
-- something up. Items the bank refuses (C_Bank.IsItemAllowedInBankType), kept
-- slots (Keep.lua) and the keyring stay in the bags, and an item the game
-- wouldn't move is left alone after.

local _, ns = ...
local DUI = DaylightUI

local BankStacks = {}
ns.BankStacks = BankStacks

BankStacks.ICON = "ui-plus.png"
BankStacks.DELAY = 0.05       -- seconds between looks at the slots
BankStacks.IN_FLIGHT = 6      -- moves waiting on the server at once
BankStacks.MAX_MOVES = 200    -- cap per click
BankStacks.LAND_WAIT = 3      -- seconds a move may take to land before going on
BankStacks.TRIES = 2          -- refused this often, an item is left alone

local running = false

local function infoAt(bag, slot) return ns.Items.InfoAt(bag, slot) end
local cursorBusy = ns.Items.CursorBusy

local function key(bag, slot) return bag * 1000 + slot end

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
-- that can hold it. A part stack that's locked or a move's target (a move still
-- landing) means wait, not a fresh slot. A free slot a move is headed for isn't free.
local function target(bank, itemID, busy)
    for _, s in ipairs(bank) do
        local info = s.info
        if info and info.itemID == itemID then
            local size = info.hyperlink and ns.Stack.MaxStack(info.hyperlink)
            if size and size > 1 and (info.stackCount or 0) < size then
                if info.isLocked or busy[key(s.bag, s.slot)] then return nil, true end
                return s
            end
        end
    end
    for _, s in ipairs(bank) do
        if not s.info and not busy[key(s.bag, s.slot)] and fits(s.family, itemID) then return s end
    end
end

-- The next move, { from = { bag, slot }, to = { bag, slot }, itemID }, or
-- { wait = true } while a slot it needs is locked or in use, or nil when nothing
-- is left. skip holds item IDs left alone; busy, the slots of moves in flight.
function BankStacks.Next(skip, busy)
    skip, busy = skip or {}, busy or {}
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
                if info.isLocked or busy[key(bag, slot)] then
                    waiting = true
                else
                    local to, wait = target(bank, id, busy)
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

-- Moves in flight leave once both slots unlock (or LAND_WAIT passes). Until the
-- server answers, both slots read as before, locked: only an unlocked slot that
-- still holds the same stack was refused.
local function settle(run)
    for i = #run.flying, 1, -1 do
        local m = run.flying[i]
        local now, there = infoAt(m.from.bag, m.from.slot), infoAt(m.to.bag, m.to.slot)
        local locked = (now and now.isLocked) or (there and there.isLocked)
        m.waited = m.waited + BankStacks.DELAY
        if not locked or m.waited >= BankStacks.LAND_WAIT then
            if not locked and now and now.hyperlink == m.link and now.stackCount == m.count then
                run.refused[m.itemID] = (run.refused[m.itemID] or 0) + 1
                if run.refused[m.itemID] >= BankStacks.TRIES then run.skip[m.itemID] = true end
            end
            run.busy[key(m.from.bag, m.from.slot)], run.busy[key(m.to.bag, m.to.slot)] = nil, nil
            table.remove(run.flying, i)
        end
    end
end

local function send(run, m)
    local before = infoAt(m.from.bag, m.from.slot)
    m.link, m.count, m.waited = before.hyperlink, before.stackCount, 0
    C_Container.PickupContainerItem(m.from.bag, m.from.slot)
    C_Container.PickupContainerItem(m.to.bag, m.to.slot)
    -- Whatever didn't fit goes back where it came from.
    if cursorBusy() and type(ClearCursor) == "function" then ClearCursor() end
    run.busy[key(m.from.bag, m.from.slot)], run.busy[key(m.to.bag, m.to.slot)] = true, true
    run.flying[#run.flying + 1] = m
    run.moves = run.moves + 1
end

local step

-- Each beat runs guarded: an error ends the run instead of leaving it stuck.
local function beat(run)
    if not DUI.SafeCall(step, run) then running = false end
end

step = function(run)
    run.beats = run.beats + 1
    if stopped(run.bankType) or cursorBusy() then
        running = false
        return
    end
    settle(run)
    local m
    while #run.flying < BankStacks.IN_FLIGHT and run.moves < BankStacks.MAX_MOVES do
        m = BankStacks.Next(run.skip, run.busy)
        if not m or m.wait then break end
        send(run, m)
    end
    -- Only waiting on slots something else holds locked: not for long.
    if #run.flying == 0 and m and m.wait then run.idle = run.idle + BankStacks.DELAY else run.idle = 0 end
    local more = #run.flying > 0 or (m ~= nil and run.moves < BankStacks.MAX_MOVES)
    if not more or run.beats > run.maxBeats or run.idle >= BankStacks.LAND_WAIT then
        running = false
        return
    end
    C_Timer.After(BankStacks.DELAY, function() beat(run) end)
end

-- The button's click. A run already going just carries on.
function BankStacks.Run()
    if running then return end
    local bankType = ns.Bank.bankType
    if bankType == nil or stopped(bankType) or cursorBusy() then return end
    if type(C_Container.PickupContainerItem) ~= "function" then return end
    running = true
    beat({ bankType = bankType, moves = 0, beats = 0, idle = 0, flying = {}, busy = {}, skip = {}, refused = {},
           maxBeats = math.ceil(30 / BankStacks.DELAY) })
end
