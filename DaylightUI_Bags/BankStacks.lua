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

-- What a run says in chat, by why it ended. The button's run; amountSays below.
local addSays = {
    combat = L["Add to existing stacks stopped: you're in combat."],
    closed = L["Add to existing stacks stopped: the bank closed."],
    cursor = L["Add to existing stacks stopped: something is on the cursor."],
    capped = L["Add to existing stacks moved as much as one click does. Click again for the rest."],
    full = L["Add to existing stacks: the bank has no room for the rest."],
    refused = L["Add to existing stacks: some items wouldn't move."],
    none = L["Nothing to add: the bank holds none of what's in your bags."],
}

-- Why a run stops early, or nil while it may go on.
local function stopped(bankType)
    if ns.Items.InCombat() then return "combat" end
    if not ns.Bank.open or ns.Bank.bankType ~= bankType then return "closed" end
    if cursorBusy() then return "cursor" end
end

local function finish(run, why)
    running = false
    if not why then
        if run.capped then why = "capped"
        elseif run.full then why = "full"
        elseif next(run.skip) then why = "refused"
        elseif run.moves == 0 then why = "none" end
    end
    local msg = why and run.says[why]
    if msg then DUI.Print(msg) end
end

-- Moves in flight leave once both slots unlock, or after LAND_WAIT. An item the
-- game refuses TRIES times is left alone; a refused amount is still to move.
local function settle(run)
    for i = #run.flying, 1, -1 do
        local m = run.flying[i]
        m.waited = m.waited + BankStacks.DELAY
        local moved = ns.Stack.Landed(m, m.waited >= BankStacks.LAND_WAIT)
        if moved ~= nil then
            if not moved then
                if run.left then run.left = run.left + m.amount end
                run.refused[m.itemID] = (run.refused[m.itemID] or 0) + 1
                if run.refused[m.itemID] >= BankStacks.TRIES then run.skip[m.itemID] = true end
            end
            run.busy[key(m.from.bag, m.from.slot)], run.busy[key(m.to.bag, m.to.slot)] = nil, nil
            table.remove(run.flying, i)
        end
    end
end

local function send(run, n)
    local m = ns.Stack.Send(n.from, n.to, n.amount)
    m.itemID, m.waited = n.itemID, 0
    m.amount = math.min(n.amount or m.count or 0, m.count or 0)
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
    local why = stopped(run.bankType)
    if why then return finish(run, why) end
    settle(run)
    local m, full
    while #run.flying < BankStacks.IN_FLIGHT and run.moves < BankStacks.MAX_MOVES do
        m, full = run.next(run)
        if not m or m.wait then break end
        send(run, m)
    end
    run.full = full == true
    run.capped = run.moves >= BankStacks.MAX_MOVES or run.beats > run.maxBeats
    -- Only waiting on slots something else holds locked: not for long.
    if #run.flying == 0 and m and m.wait then run.idle = run.idle + BankStacks.DELAY else run.idle = 0 end
    if run.idle >= BankStacks.LAND_WAIT then return finish(run, "refused") end
    local more = #run.flying > 0 or (m ~= nil and not run.capped)
    if not more or run.beats > run.maxBeats then return finish(run) end
    C_Timer.After(BankStacks.DELAY, function() beat(run) end)
end

-- Starts a run that takes its moves from next(run) and says says[why] when it
-- ends. A run already going just carries on. The bag's own stacking (Stack.lua)
-- finishes first, so the two never move items at once. extra: more run fields.
local function start(next, says, extra)
    if running or queued then return end
    local bankType = ns.Bank.bankType
    if bankType == nil or type(C_Container.PickupContainerItem) ~= "function" then return end
    local run = { bankType = bankType, moves = 0, beats = 0, idle = 0, flying = {}, busy = {}, skip = {}, refused = {},
                  maxBeats = math.ceil(30 / BankStacks.DELAY), next = next, says = says }
    for k, v in pairs(extra or {}) do run[k] = v end
    queued = true
    ns.Stack.WhenIdle(function()
        queued, running = false, true
        beat(run)
    end)
end

-- The button's click.
function BankStacks.Run()
    start(function(run) return BankStacks.Next(run.skip, run.busy) end, addSays)
end

-- Move an amount: at the bank, a Shift-click on a stack asks how many of that
-- item to move, up to all of it in that window, and sends that many to the
-- other window (the bags' to the bank being looked at, the bank's to the bags).
-- Whole stacks go as they are and only the last is split; each tops up a part
-- stack there first, then takes a free slot its bag type can hold. Same runs
-- as Add to existing stacks. Shift with either button opens it, in place of
-- the game's split box, which stops at one stack (Okay splits up to that).

-- What a move of an amount says when it ends early. Moving all of it says nothing.
local amountSays = {
    combat = L["Moving stopped: you're in combat."],
    closed = L["Moving stopped: the bank closed."],
    cursor = L["Moving stopped: something is on the cursor."],
    capped = L["Moved as much as one go does. Shift-click again for the rest."],
    refused = L["Some of them wouldn't move."],
}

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
    if not there then
        if wait or waiting then return { wait = true } end
        return nil, true
    end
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
    local says = {}
    for k, v in pairs(amountSays) do says[k] = v end
    says.full = toBank and L["The bank has no room for the rest."] or L["Your bags have no room for the rest."]
    start(BankStacks.NextAmount, says, { itemID = itemID, left = math.floor(n), toBank = toBank == true })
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

-- The amount box, laid out like the game's split box (‹ number › over Okay and
-- Cancel) but Daylight UI's own frame: the game's StackSplitFrame is shared
-- with the merchant and the guild bank, so it's never changed. It goes up to
-- the item's total in that window. Okay says what it does: up to the clicked
-- stack it splits that many onto the cursor, as the game's box does; more than
-- that it moves them to the other window.
BankStacks.BOX_NUM = 56       -- width of the number
BankStacks.BOX_W = 176
BankStacks.BOX_H = 70
BankStacks.BIG_STEP = 10      -- Shift-click on an arrow

local ask                     -- { bag, slot, itemID, toBank, owner, total, n }

local function boxButton(box, text) return DUI.Widgets.Button(box, text, 24) end

-- The default font (Expressway) has no ∞, and a few have no ‹ ›: those three
-- buttons are drawn in Inter, which has all of them, whatever font is picked.
-- Set again after the look is repainted, which puts the picked font back.
local function glyphFont(b)
    local _, size = b.text:GetFont()
    DUI.Style.SetFace(b.text, DUI.Style.FONTS.inter.file, size or 13, "")
end

-- Whether Okay splits (n up to the clicked stack) rather than moves.
local function splits(n)
    local now = ask and infoAt(ask.bag, ask.slot)
    return now ~= nil and now.itemID == ask.itemID and n <= (now.stackCount or 0)
end

local function setN(v, typing)
    local box = BankStacks.box
    if not (ask and box) then return end
    ask.n = math.max(1, math.min(ask.total, math.floor(tonumber(v) or ask.n)))
    if not typing then box.num:SetText(tostring(ask.n)) end
    box.less:SetAlpha(ask.n > 1 and 1 or 0.45)
    box.more:SetAlpha(ask.n < ask.total and 1 or 0.45)
    box.okay.text:SetText(splits(ask.n) and L["Split"] or (ask.toBank and L["Move to bank"] or L["Move to bags"]))
end
BankStacks.SetAmount = setN

function BankStacks.Okay()
    local a = ask
    if not a then return end
    setN(BankStacks.box.num:GetText())
    local n, split = a.n, splits(a.n)
    BankStacks.CloseAsk()
    if not split then return BankStacks.Move(a.itemID, n, a.toBank) end
    local now = infoAt(a.bag, a.slot)
    if cursorBusy() or not now or now.itemID ~= a.itemID or now.isLocked then return end
    C_Container.SplitContainerItem(a.bag, a.slot, n)
end

local function amountBox()
    if BankStacks.box then return BankStacks.box end
    local Style = DUI.Style
    local box = CreateFrame("Frame", "DaylightUIBankAmount", UIParent)
    box:SetFrameStrata("DIALOG")
    box:SetSize(BankStacks.BOX_W, BankStacks.BOX_H)
    box:SetClampedToScreen(true)
    box:EnableMouse(true)
    box:EnableMouseWheel(true)
    box:Hide()
    Style.Shell(box)
    -- ‹ number › ∞, centered: ∞ fits in the box's own width.
    local rowW = 24 + 4 + BankStacks.BOX_NUM + 4 + 24 + 4 + 24
    box.less = boxButton(box, "‹")
    box.less:SetWidth(24)
    box.less:SetPoint("TOPLEFT", box, "TOP", -rowW / 2, -8)
    local num = DUI.Widgets.Input(box, { height = 24, size = Style.SIZE.body, justify = "CENTER", numeric = true,
        maxLetters = 6, onChange = function(text, user)
            if user and ask then setN(tonumber(text) or 1, true) end
        end })
    num:SetWidth(BankStacks.BOX_NUM)
    num:SetPoint("LEFT", box.less, "RIGHT", 4, 0)
    box.num = num
    box.more = boxButton(box, "›")
    box.more:SetWidth(24)
    box.more:SetPoint("LEFT", num, "RIGHT", 4, 0)
    box.all = boxButton(box, "∞")
    box.all:SetWidth(24)
    box.all:SetPoint("LEFT", box.more, "RIGHT", 4, 0)
    glyphFont(box.less); glyphFont(box.more); glyphFont(box.all)
    DUI.On("RepaintCore", function() glyphFont(box.less); glyphFont(box.more); glyphFont(box.all) end)
    box.cancel = boxButton(box, CANCEL or L["Cancel"])
    box.cancel:SetWidth(64)
    box.cancel:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -8, 8)
    box.okay = boxButton(box, "")
    box.okay:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 8, 8)
    box.okay:SetPoint("RIGHT", box.cancel, "LEFT", -4, 0)
    DUI.Palette.Paint(box.okay.text, "SetTextColor", DUI.Win.Parts.YES, 1)
    -- Shift steps by 10, as a bigger stride than the game's box offers.
    local function step(d)
        if not ask then return end
        if IsShiftKeyDown and IsShiftKeyDown() then d = d * BankStacks.BIG_STEP end
        setN(ask.n + d)
    end
    box.less:SetScript("OnClick", function() step(-1) end)
    box.more:SetScript("OnClick", function() step(1) end)
    box.all:SetScript("OnClick", function() if ask then setN(ask.total) end end)
    box:SetScript("OnMouseWheel", function(_, d) step(d > 0 and 1 or -1) end)
    num:SetScript("OnMouseWheel", function(_, d) step(d > 0 and 1 or -1) end)
    box.okay:SetScript("OnClick", function() BankStacks.Okay() end)
    box.cancel:SetScript("OnClick", function() BankStacks.CloseAsk() end)
    num:SetScript("OnEnterPressed", function() BankStacks.Okay() end)
    num:SetScript("OnEscapePressed", function() BankStacks.CloseAsk() end)
    num:HookScript("OnEditFocusLost", function(self) if ask then self:SetText(tostring(ask.n)) end end)
    BankStacks.box = box
    return box
end

-- While ours is up, the game's split box stays shut: left up under ours it
-- would take the digits (StackSplitMixin:OnChar) and refuse any number over
-- one stack.
local hookedGameBox = false
local function keepGameBoxShut()
    local box = _G.StackSplitFrame
    if hookedGameBox or not (box and box.HookScript) then return end
    hookedGameBox = true
    box:HookScript("OnShow", function(self)
        if ask and self.owner == ask.owner then self:Hide() end
    end)
end

function BankStacks.Asking() return ask ~= nil end

function BankStacks.Ask(bag, slot, itemID, toBank, owner)
    local box = amountBox()
    keepGameBoxShut()
    local have = total(toBank and bagSlots() or bankSlots(), itemID)
    ask = { bag = bag, slot = slot, itemID = itemID, toBank = toBank, owner = owner, total = math.max(1, have), n = 1 }
    box:ClearAllPoints()
    box:SetPoint("BOTTOMRIGHT", owner, "TOPRIGHT", 0, 0)
    setN(1)
    box:Show()
    box:Raise()
    box.num:SetFocus()
    box.num:HighlightText()
    -- The click that opened it may still hand the keyboard elsewhere: take it
    -- back a frame later.
    C_Timer.After(0, function()
        if ask and box:IsShown() and not box.num:HasFocus() then box.num:SetFocus() end
    end)
end

-- Cancel, Escape, leaving the bank or a fight: closes the box, nothing moved.
function BankStacks.CloseAsk()
    ask = nil
    local box = BankStacks.box
    if not box then return end
    box.num:ClearFocus()
    box:Hide()
end
DUI.RegisterEvent("PLAYER_REGEN_DISABLED", function() if ask then BankStacks.CloseAsk() end end)
