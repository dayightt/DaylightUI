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
local L = DUI.L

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
                if run.left then run.left = run.left + m.amount end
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
    m.amount = m.amount or m.count
    -- Part of a stack: split that many off, as the game's split box does.
    if m.amount < m.count then
        C_Container.SplitContainerItem(m.from.bag, m.from.slot, m.amount)
    else
        C_Container.PickupContainerItem(m.from.bag, m.from.slot)
    end
    C_Container.PickupContainerItem(m.to.bag, m.to.slot)
    -- Whatever didn't fit goes back where it came from.
    if cursorBusy() and type(ClearCursor) == "function" then ClearCursor() end
    run.busy[key(m.from.bag, m.from.slot)], run.busy[key(m.to.bag, m.to.slot)] = true, true
    run.flying[#run.flying + 1] = m
    run.moves = run.moves + 1
    if run.left then run.left = run.left - m.amount end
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
        m = run.next(run)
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

-- Starts a run that takes its moves from next(run). A run already going just
-- carries on. extra: more fields for the run.
local function start(next, extra)
    if running then return end
    local bankType = ns.Bank.bankType
    if bankType == nil or stopped(bankType) or cursorBusy() then return end
    if type(C_Container.PickupContainerItem) ~= "function" then return end
    running = true
    local run = { bankType = bankType, moves = 0, beats = 0, idle = 0, flying = {}, busy = {}, skip = {}, refused = {},
                  maxBeats = math.ceil(30 / BankStacks.DELAY), next = next }
    for k, v in pairs(extra or {}) do run[k] = v end
    beat(run)
end

-- The button's click.
function BankStacks.Run()
    start(function(run) return BankStacks.Next(run.skip, run.busy) end)
end

-- Move an amount: at the bank, a Shift-click on a stack asks how many of that
-- item to move, up to all of it in that window, and sends that many to the
-- other window (the bags' to the bank being looked at, the bank's to the bags).
-- Whole stacks go as they are and only the last is split; each tops up a part
-- stack there first, then takes a free slot its bag type can hold. Same runs
-- as Add to existing stacks. The game's split box, which stops at one stack,
-- closes for it; the box's Split still puts up to one stack on the cursor.

BankStacks.ASK_KEY = "bankMoveAmount"

-- The bags' slots in order, as bankSlots gives the bank's (no keyring).
local function bagSlots()
    local out, families = {}, {}
    for _, s in ipairs(ns.Bags.Slots()) do
        if s.section ~= "keyring" then
            local family = families[s.bag]
            if family == nil then
                local _, f = C_Container.GetContainerNumFreeSlots(s.bag)
                family = type(f) == "number" and f or 0
                families[s.bag] = family
            end
            local slot = s.button:GetID()
            out[#out + 1] = { bag = s.bag, slot = slot, info = infoAt(s.bag, slot), family = family }
        end
    end
    return out
end

local function total(slots, itemID)
    local n = 0
    for _, s in ipairs(slots) do
        if s.info and s.info.itemID == itemID then n = n + (s.info.stackCount or 0) end
    end
    return n
end

-- The next move of run.left more of run.itemID, from run.toBank's side to the
-- other. The stack moved: the biggest that fits in what's left whole, else the
-- smallest one bigger, split. nil when done or nothing can go.
function BankStacks.NextAmount(run)
    if (run.left or 0) <= 0 or run.skip[run.itemID] then return nil end
    local from = run.toBank and bagSlots() or bankSlots()
    local to = run.toBank and bankSlots() or bagSlots()
    local whole, split, waiting
    for _, s in ipairs(from) do
        local info = s.info
        if info and info.itemID == run.itemID
            and not (run.toBank and ns.Bank.Refuses(s.bag, s.slot)) then
            local n = info.stackCount or 0
            if info.isLocked or run.busy[key(s.bag, s.slot)] then
                waiting = true
            elseif n <= run.left then
                if not whole or n > whole.info.stackCount then whole = s end
            elseif not split or n < split.info.stackCount then
                split = s
            end
        end
    end
    local s = whole or split
    if not s then return waiting and { wait = true } or nil end
    local there, wait = target(to, run.itemID, run.busy)
    if not there then return (wait or waiting) and { wait = true } or nil end
    local amount = math.min(s.info.stackCount, run.left)
    if there.info then
        local size = ns.Stack.MaxStack(there.info.hyperlink) or 0
        amount = math.min(amount, size - (there.info.stackCount or 0))
    end
    return { from = { bag = s.bag, slot = s.slot }, to = { bag = there.bag, slot = there.slot },
             itemID = run.itemID, amount = amount }
end

-- Starts moving n of itemID: to the bank (toBank) or out of it.
function BankStacks.Move(itemID, n, toBank)
    if type(n) ~= "number" or n < 1 then return end
    start(BankStacks.NextAmount, { itemID = itemID, left = math.floor(n), toBank = toBank == true })
end

-- Which side a slot button is on: true for the bags, false for the shown bank,
-- nil for neither.
local function side(btn)
    local holder = btn:GetParent()
    local bag = holder and holder:GetID()
    if type(bag) ~= "number" then return nil end
    for _, c in ipairs(ns.Bank.List()) do
        if c.id == bag then return false, bag end
    end
    for _, s in ipairs(ns.Bags.Slots()) do
        if s.button == btn then
            if s.section == "keyring" then return nil end
            return true, bag
        end
    end
end

local function padUI()
    return type(InputUtil) == "table" and type(InputUtil.IsGamepadUIEnabled) == "function"
        and InputUtil.IsGamepadUIEnabled() == true
end

-- The slot's Shift-click, after the game's: when the game opened its split box
-- for this slot and the bank is open, ask in Daylight UI's box instead. True
-- when it took the click. Not on the controller UI, whose bag splits from its
-- own menu (Window.PadSplit), and whose frame manager the game's box tells
-- when it hides.
function BankStacks.ShiftClick(btn)
    local box = _G.StackSplitFrame
    if not (box and box:IsShown() and box.owner == btn) then return false end
    if not ns.Bank.open or ns.Items.InCombat() or padUI() then return false end
    local toBank, bag = side(btn)
    if toBank == nil then return false end
    local slot = btn:GetID()
    local info = infoAt(bag, slot)
    local itemID = info and info.itemID
    if type(itemID) ~= "number" or info.isLocked then return false end
    local size = info.hyperlink and ns.Stack.MaxStack(info.hyperlink)
    if not size or size < 2 then return false end
    box:Hide()
    BankStacks.Ask(bag, slot, itemID, toBank, btn)
    return true
end

function BankStacks.Ask(bag, slot, itemID, toBank, owner)
    local W = DUI.Widgets
    local info = infoAt(bag, slot)
    local have = total(toBank and bagSlots() or bankSlots(), itemID)
    local name = info.hyperlink or tostring(itemID)
    W.Ask({ key = BankStacks.ASK_KEY,
        text = string.format(toBank and L["Move how many %s into the bank? You have %d."]
            or L["Move how many %s to your bags? The bank has %d."], name, have),
        yes = toBank and L["Move to bank"] or L["Move to bags"], no = L["Split"],
        input = { initial = tostring(have), numeric = true }, owner = owner,
        onYes = function(text)
            local n = tonumber(text)
            if not n or n < 1 then return end
            BankStacks.Move(itemID, math.min(n, have), toBank)
        end,
        -- Split: up to one stack on the cursor, as the game's box would.
        onNo = function(text)
            local n = tonumber(text)
            local now = infoAt(bag, slot)
            if not n or n < 1 or cursorBusy() or not now or now.itemID ~= itemID or now.isLocked then return end
            C_Container.SplitContainerItem(bag, slot, math.min(math.floor(n), now.stackCount or 0))
        end,
        onClose = function() end })
end

-- Leaving the bank closes the question.
function BankStacks.CloseAsk()
    local asking = DUI.Widgets.Asking()
    if asking and asking.key == BankStacks.ASK_KEY then DUI.Widgets.CloseAsk() end
end
