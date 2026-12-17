-- Opening the bag tops up partial stacks of the same item so slots aren't wasted
-- on two half stacks (combined stacks hide this: 15 and 5 Linen Cloth show as 20
-- but take two slots). One move at a time, a short beat apart, until nothing is
-- left to merge. Never in combat, with something on the cursor, or while trade,
-- mail or the auction house is open (a stack split to hand over has to stay
-- split). Bags only, not the keyring or the bank.

local _, ns = ...

local Stack = {}
ns.Stack = Stack

Stack.DELAY = 0.15      -- seconds between moves (the game locks both slots while one lands)
Stack.MAX_MOVES = 100   -- cap per opening
Stack.LAND_WAIT = 2     -- seconds to wait for a move or a split to land before giving up
Stack.POLL = 0.05

local running = false

local function maxStack(link)
    local ok, _, _, _, _, _, _, _, size = pcall(C_Item.GetItemInfo, link)
    return ok and type(size) == "number" and size or nil
end
Stack.MaxStack = maxStack

local function infoAt(at) return ns.Items.InfoAt(at.bag, at.slot) end
local cursorBusy = ns.Items.CursorBusy

-- Blocked during combat, with the cursor busy, a trade window open, or the
-- setting off (force = Clean Up asked, ignores the setting).
local function blocked(force)
    if not force and ns.Setting("autoStack") == false then return true end
    if ns.Items.InCombat() then return true end
    if cursorBusy() then return true end
    -- The bank's Add to existing stacks moves bag items too: never both at once.
    if ns.BankStacks and ns.BankStacks.Running() then return true end
    return next(ns.Layout.apart) ~= nil
end

-- Next merge: { from = slot, to = slot }, the later partial stack onto the first
-- one of that item, or nil when every item is in full stacks. Slots are
-- { bag, slot }. Locked slots wait for the next beat, items in skip (link -> true)
-- are left alone. A slot Clean Up keeps (Keep.lua) only receives, it never
-- gives its item away.
function Stack.Next(window, skip)
    window = window or ns.window
    if not window then return nil end
    local first = {}
    for _, s in ipairs(window.set.Slots()) do
        if s.section ~= "keyring" then
            local here = { bag = s.bag, slot = s.button:GetID() }
            local info = infoAt(here)
            local link = info and info.hyperlink
            local size = link and not (skip and skip[link]) and maxStack(link)
            if size and size > 1 and not info.isLocked and (info.stackCount or 0) < size then
                local at = first[link]
                local keptHere = ns.Keep.At(here.bag, here.slot) ~= nil
                if not at then first[link] = here
                elseif not keptHere then return { from = here, to = at }
                elseif ns.Keep.At(at.bag, at.slot) == nil then return { from = at, to = here } end
            end
        end
    end
end

local after, forced     -- callbacks waiting for the run to end; whether it's Clean Up's run

local function finish()
    running, forced = false, false
    local fn = after
    after = nil
    if fn then fn() end
end

-- One move, shared with BankStacks.lua: picks up from and drops on to; whatever
-- didn't fit goes back where it came from. amount, when less than the stack,
-- splits off just that many. Returns the move to judge with Landed.
function Stack.Send(from, to, amount)
    local info = infoAt(from)
    -- Read before the move: the info table may be the one the move changes.
    local m = { from = from, to = to, link = info and info.hyperlink, count = info and info.stackCount }
    -- Part of a stack: split that many off, as the game's split box does.
    if amount and info and amount < (info.stackCount or 0) then
        C_Container.SplitContainerItem(from.bag, from.slot, amount)
    else
        C_Container.PickupContainerItem(from.bag, from.slot)
    end
    C_Container.PickupContainerItem(to.bag, to.slot)
    if cursorBusy() and type(ClearCursor) == "function" then ClearCursor() end
    return m
end

-- Until the server answers, both slots read as before, locked: nil while either
-- is (unless giveUp). Then true if it moved, false if the source still holds the
-- same stack (the game refused it).
function Stack.Landed(m, giveUp)
    local now, there = infoAt(m.from), infoAt(m.to)
    if not giveUp and ((now and now.isLocked) or (there and there.isLocked)) then return nil end
    return not (now and now.hyperlink == m.link and now.stackCount == m.count)
end

-- skip collects items the game wouldn't merge (nothing moved), left alone after.
local function step(moves, skip)
    if blocked(forced) or moves >= Stack.MAX_MOVES then return finish() end
    local m = Stack.Next(nil, skip)
    if not m then return finish() end
    m = Stack.Send(m.from, m.to)
    local waited = 0
    local function landed()
        local giveUp = waited >= Stack.LAND_WAIT or blocked(forced)
        local moved = Stack.Landed(m, giveUp)
        if moved == nil then
            waited = waited + Stack.POLL
            C_Timer.After(Stack.POLL, landed)
            return
        end
        if not moved then skip[m.link] = true end
        step(moves + 1, skip)
    end
    C_Timer.After(Stack.DELAY, landed)
end

function Stack.Running() return running end

-- Calls done once no tidying run is going: at once, or when the run ends.
-- Never starts one.
function Stack.WhenIdle(done)
    if running then Stack.Run(done) else done() end
end

-- Starts tidying (a run already going just continues). done is called when it
-- finishes, right away if there's nothing to do. force = Clean Up's run.
function Stack.Run(done, force)
    if running then
        if done then
            local before = after
            after = function()
                if before then before() end
                done()
            end
        end
        return
    end
    if blocked(force) or type(C_Container.PickupContainerItem) ~= "function" then
        if done then done() end
        return
    end
    running, forced, after = true, force == true, done
    step(0, {})
end

-- Splitting to hand over
--
-- A split on the cursor isn't a stack yet: trade, mail and the auction house
-- take from its source slot, so they'd take the whole stack. While one of them
-- is open, the split is put down in a free bag slot and picked up again, so the
-- cursor holds a real stack of just that many.

-- First free slot in the regular bags (not the profession bag, which only takes
-- its own item type).
function Stack.FreeSlot(window)
    window = window or ns.window
    if not window then return nil end
    for _, s in ipairs(window.set.Slots()) do
        if s.section == "bags" then
            local at = { bag = s.bag, slot = s.button:GetID() }
            if not infoAt(at) then return at end
        end
    end
end

-- The amounts a controller can split off a stack of n: each one for a small
-- stack, a few round numbers and half for a big one.
Stack.SPLIT_ALL_UP_TO = 12
Stack.SPLIT_STEPS = { 1, 2, 5, 10, 20, 50, 100 }

function Stack.SplitAmounts(n)
    local out = {}
    if type(n) ~= "number" or n < 2 then return out end
    if n <= Stack.SPLIT_ALL_UP_TO then
        for i = 1, n - 1 do out[#out + 1] = i end
        return out
    end
    local seen, half = {}, math.floor(n / 2)
    for _, v in ipairs(Stack.SPLIT_STEPS) do
        if v < n then out[#out + 1] = v; seen[v] = true end
    end
    if not seen[half] then out[#out + 1] = half end
    table.sort(out)
    return out
end

-- Splits amount off a bag slot's stack into a free bag slot, the way a mouse
-- player would: the split lands on the cursor and is put down at once. False
-- when the bags have no room, so nothing is left on the cursor.
function Stack.SplitInto(bag, slot, amount)
    if cursorBusy() then return false end
    local at = Stack.FreeSlot()
    if not at then return false end
    C_Container.SplitContainerItem(bag, slot, amount)
    if not cursorBusy() then return false end
    C_Container.PickupContainerItem(at.bag, at.slot)
    return true
end

function Stack.AfterSplit()
    if next(ns.Layout.apart) == nil or not cursorBusy() then return end
    local at = Stack.FreeSlot()
    if not at then return end
    C_Container.PickupContainerItem(at.bag, at.slot)
    local waited = 0
    local function pickUp()
        if cursorBusy() then return end                 -- the player picked up something else
        local info = infoAt(at)
        if info and not info.isLocked then
            C_Container.PickupContainerItem(at.bag, at.slot)
            return
        end
        waited = waited + Stack.POLL
        if waited < Stack.LAND_WAIT then C_Timer.After(Stack.POLL, pickUp) end
    end
    C_Timer.After(Stack.POLL, pickUp)
end

-- The game's split box calls its owner's SplitStack on OK, and the game resets
-- that on every shift-click (ContainerFrame.lua OnModifiedClick), so wrapping it
-- on the button never sticks. Follow the OK instead, for these buttons only.
local mine = setmetatable({}, { __mode = "k" })
local hooked = false

function Stack.Hook(btn)
    mine[btn] = true
    if hooked or type(StackSplitOkayButton_OnClick) ~= "function" then return end
    hooked = true
    hooksecurefunc("StackSplitOkayButton_OnClick", function()
        local owner = StackSplitFrame and StackSplitFrame.owner
        if owner and mine[owner] then Stack.AfterSplit() end
    end)
end
