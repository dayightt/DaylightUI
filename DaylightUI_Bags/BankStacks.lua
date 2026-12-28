-- Add to existing stacks: the bank's button puts every bag item the shown bank
-- already holds into it, topping up its stacks first, and leaves the rest in the
-- bags. A few moves fly at once, each between slots no other move touches.

local _, ns = ...
local DUI = DaylightUI
local L = DUI.L

local BankStacks = {}
ns.BankStacks = BankStacks

BankStacks.ICON = "ui-data-bags.png"
BankStacks.DELAY = 0.05       -- seconds between looks at the slots
BankStacks.IN_FLIGHT = 6      -- moves waiting on the server at once
BankStacks.MAX_MOVES = 200    -- cap per click
BankStacks.LAND_WAIT = 3      -- seconds a move may take to land before going on
BankStacks.TRIES = 2          -- refused this often, an item is left alone

local running = false
local queued = false    -- clicked while the bag's own stacking runs: starts after it

function BankStacks.Running() return running end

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
-- is left (then true as a second value if some item had no room in the bank).
-- skip holds item IDs left alone; busy, the slots of moves in flight.
function BankStacks.Next(skip, busy)
    skip, busy = skip or {}, busy or {}
    local bank = bankSlots()
    local held = {}
    for _, s in ipairs(bank) do
        local id = s.info and s.info.itemID
        if type(id) == "number" then held[id] = true end
    end
    if next(held) == nil then return nil end
    local waiting, full = false, false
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
                    if wait then waiting = true else full = true end
                end
            end
        end
    end
    if waiting then return { wait = true } end
    return nil, full
end

-- Why a run stops early, or nil while it may go on.
local function stopped(bankType)
    if ns.Items.InCombat() then return L["Add to existing stacks stopped: you're in combat."] end
    if not ns.Bank.open or ns.Bank.bankType ~= bankType then return L["Add to existing stacks stopped: the bank closed."] end
    if cursorBusy() then return L["Add to existing stacks stopped: something is on the cursor."] end
end

local function finish(run, msg)
    running = false
    if not msg then
        if run.capped then msg = L["Add to existing stacks moved as much as one click does. Click again for the rest."]
        elseif run.full then msg = L["Add to existing stacks: the bank has no room for the rest."]
        elseif next(run.skip) then msg = L["Add to existing stacks: some items wouldn't move."]
        elseif run.moves == 0 then msg = L["Nothing to add: the bank holds none of what's in your bags."] end
    end
    if msg then DUI.Print(msg) end
end

-- Moves in flight leave once both slots unlock, or after LAND_WAIT. An item the
-- game refuses TRIES times is left alone.
local function settle(run)
    for i = #run.flying, 1, -1 do
        local m = run.flying[i]
        m.waited = m.waited + BankStacks.DELAY
        local moved = ns.Stack.Landed(m, m.waited >= BankStacks.LAND_WAIT)
        if moved ~= nil then
            if not moved then
                run.refused[m.itemID] = (run.refused[m.itemID] or 0) + 1
                if run.refused[m.itemID] >= BankStacks.TRIES then run.skip[m.itemID] = true end
            end
            run.busy[key(m.from.bag, m.from.slot)], run.busy[key(m.to.bag, m.to.slot)] = nil, nil
            table.remove(run.flying, i)
        end
    end
end

local function send(run, n)
    local m = ns.Stack.Send(n.from, n.to)
    m.itemID, m.waited = n.itemID, 0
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
    local why = stopped(run.bankType)
    if why then return finish(run, why) end
    settle(run)
    local m, full
    while #run.flying < BankStacks.IN_FLIGHT and run.moves < BankStacks.MAX_MOVES do
        m, full = BankStacks.Next(run.skip, run.busy)
        if not m or m.wait then break end
        send(run, m)
    end
    run.full = full == true
    run.capped = run.moves >= BankStacks.MAX_MOVES or run.beats > run.maxBeats
    -- Only waiting on slots something else holds locked: not for long.
    if #run.flying == 0 and m and m.wait then run.idle = run.idle + BankStacks.DELAY else run.idle = 0 end
    if run.idle >= BankStacks.LAND_WAIT then
        return finish(run, L["Add to existing stacks: some items wouldn't move."])
    end
    local more = #run.flying > 0 or (m ~= nil and not run.capped)
    if not more or run.beats > run.maxBeats then return finish(run) end
    C_Timer.After(BankStacks.DELAY, function() beat(run) end)
end

-- The button's click. A run already going just carries on. The bag's own
-- stacking (Stack.lua) finishes first, so the two never move items at once.
function BankStacks.Run()
    if running or queued then return end
    local bankType = ns.Bank.bankType
    if bankType == nil or type(C_Container.PickupContainerItem) ~= "function" then return end
    local run = { bankType = bankType, moves = 0, beats = 0, idle = 0, flying = {}, busy = {}, skip = {}, refused = {},
                  maxBeats = math.ceil(30 / BankStacks.DELAY) }
    queued = true
    ns.Stack.WhenIdle(function()
        queued, running = false, true
        beat(run)
    end)
end
