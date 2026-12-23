-- Move what you searched for. While the bag's search or a filter picks out some
-- items and a trade, the mail's send page, a vendor or the bank is open, a
-- button at the end of the filter row sends every match there, one at a time,
-- the same way a right-click would. Selling asks for a second click. With group
-- moves on, the bank window has the same button, sending its matches to the bags.

local _, ns = ...
local DUI = DaylightUI
local L = DUI.L

local Move = {}
ns.Move = Move

Move.sending = false         -- the mail's send page is showing (the client's SetSendMailShowing)
Move.trading = false
local busy, queued = false, false

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if ok then return v end
end

-- Where a right-click in window f sends its item now, and how many more fit
-- there (nil for no limit), or nil when nothing open takes items. A bank item
-- only goes to the bags. Only the live bags and bank hold the client's items: the
-- viewer's saved slots are not the client's to use.
function Move.Where(f)
    if f == nil or (f ~= ns.window and f ~= ns.bank) then return nil end
    if f == ns.bank then
        if ns.Bank.open then return "bags" end
        return nil
    end
    if Move.trading then
        local max, used = MAX_TRADABLE_ITEMS or 6, 0
        for i = 1, max do if call(GetTradePlayerItemLink, i) then used = used + 1 end end
        return "trade", max - used
    end
    if Move.sending then
        local max, used = ATTACHMENTS_MAX_SEND or 12, 0
        for i = 1, max do if call(HasSendMailItem, i) then used = used + 1 end end
        return "mail", max - used
    end
    if ns.Junk.vendorOpen then return "vendor" end
    if ns.Bank and ns.Bank.open then return "bank" end
end

-- What each place Move.Where names offers: the button's text, read as it shows
-- since the picked language comes on after this file loads, whether a heading's
-- right-click sends its group there (only between bags and bank) and its free
-- slots (none given: no limit). Items are sent with a plain right-click, naming
-- no bank, as the game's own does. The bank counts only the bank type its window
-- shows. The bags count only plain bags: a profession bag refuses most items, so its
-- free slots would keep the move stepping while the client turns each item away.
local DESTINATIONS = {
    vendor = { label = function() return L["Sell %d"] end },
    trade = { label = function() return L["Move %d to trade"] end },
    mail = { label = function() return L["Move %d to mail"] end },
    bags = {
        label = function() return L["Move %d to bags"] end,
        takesGroups = true,
        free = function() return (ns.Bags.Free(true)) end,
    },
    bank = {
        label = function() return L["Move %d to bank"] end,
        takesGroups = true,
        free = function() return (ns.Bank.set.Free()) end,
    },
}

-- Whether the bag's search or a filter is picking out items.
function Move.Searching(f)
    local t = f.search and f.search:GetText()
    return f.chip ~= nil or (type(t) == "string" and t ~= "")
end

-- The entries pick makes from window f's unlocked items outside the keyring.
-- pick(s, slot, info) returns an item's entry, or nil to leave the item out.
local function pickItems(f, pick)
    local out = {}
    for _, s in ipairs(f.set.Slots()) do
        if s.section ~= "keyring" then
            local slot = s.button:GetID()
            local info = ns.Items.InfoAt(s.bag, slot)
            local entry = info and not info.isLocked and pick(s, slot, info)
            if entry then out[#out + 1] = entry end
        end
    end
    return out
end

-- The window's items the search and filter pick out, as { bag, slot, link, value }.
-- A vendor only gets what sells for something and isn't locked.
function Move.Matches(f, where)
    local Cat, Items = ns.Categories, ns.Items
    return pickItems(f, function(s, slot, info)
        if not Items.Fits(s.bag, slot, info, f) then return nil end
        if f.chip and not ns.Window.ItemInChip(f, Cat.Facts(s.bag, slot, info)) then return nil end
        local value = 0
        if where == "vendor" then value = ns.Junk.PriceOf(info) * (info.stackCount or 1) end
        if where ~= "vendor" or (not info.hasNoValue and value > 0 and not Cat.Guarded(s.bag, slot, info)) then
            return { bag = s.bag, slot = slot, link = info.hyperlink, value = value }
        end
        return nil
    end)
end

local function groupMovesOn()
    return ns.Setting("groupMove") == true
end

-- What the button would move now: the list (cut to what fits) and where. The
-- bank window's button came with group moves, so it stays behind their switch.
local function plan(f)
    if f == ns.bank and not groupMovesOn() then return {} end
    local where, room = Move.Where(f)
    if not where or busy or not Move.Searching(f) then return {}, where end
    local list = Move.Matches(f, where)
    if room then
        while #list > math.max(room, 0) do table.remove(list) end
    end
    return list, where
end

local function sold(count, total)
    local money = DUI.MoneyString(total)
    DUI.Print(count == 1 and string.format(L["Sold 1 item for %s."], money)
        or string.format(L["Sold %d items for %s."], count, money))
end

-- Free slots where has (math.huge for no limit).
local function freeSlots(where)
    local free = DESTINATIONS[where].free
    return free and free() or math.huge
end

-- Whether item is still on its way: locked in its old slot until the server
-- answers, while its new slot already counts as free.
local function onItsWay(item)
    local info = ns.Items.InfoAt(item.bag, item.slot)
    return type(info) == "table" and info.isLocked == true and info.hyperlink == item.link
end

-- Whether where takes the next item once the moved items on their way land:
-- "room", "full", or "wait" while only items on their way fill it, since they
-- may just stack onto what is there and free their slot.
local function roomFor(where, moved)
    local coming = 0
    for _, item in ipairs(moved) do
        if onItsWay(item) then coming = coming + 1 end
    end
    if freeSlots(where) - coming > 0 then return "room" end
    return coming > 0 and "wait" or "full"
end

-- Moves the list ({ bag, slot, link } from window f) to where, one item a step.
-- An item picked up or changed since is skipped. The move stops once f's items
-- go somewhere else (or nowhere) instead, where is full, or halted() (if given)
-- says so; what already moved stays there. Returns whether it started.
function Move.Start(f, list, where, halted)
    if busy or #list == 0 then return false end
    busy = true
    -- Guarded: an error here would leave busy set with no step left to clear it.
    DUI.SafeCall(Move.Sync, f)
    local i, moved = 0, {}
    local function finish()
        busy = false
        if #moved > 0 then ns.Junk.CloseUp(moved, GetTime(), f) end
        Move.Queue()
    end
    local step, waitingSince
    -- Whether the move waits a step for items on their way. Only for Junk.SETTLE:
    -- an answer that never comes would otherwise hold the move, and busy, forever.
    local function waits(room)
        if room ~= "wait" then
            waitingSince = nil
            return false
        end
        waitingSince = waitingSince or GetTime()
        return GetTime() - waitingSince < ns.Junk.SETTLE
    end
    -- Moves the next item and queues the step after it; true once the move is done.
    local function advance()
        if Move.Where(f) ~= where or (halted and halted()) then return true end
        local room = roomFor(where, moved)
        if waits(room) then
            C_Timer.After(ns.Junk.STEP, step)
            return false
        end
        if room ~= "room" then return true end
        i = i + 1
        local item = list[i]
        if not item then return true end
        -- Still the same item in that slot, not picked up since?
        local ok, info = pcall(C_Container.GetContainerItemInfo, item.bag, item.slot)
        if ok and info and not info.isLocked and info.hyperlink == item.link then
            if DUI.SafeCall(C_Container.UseContainerItem, item.bag, item.slot) then moved[#moved + 1] = item end
        end
        C_Timer.After(ns.Junk.STEP, step)
        return false
    end
    -- An error ends the move too, or busy would hold every later move back.
    step = function()
        local ok, done = DUI.SafeReturn(advance)
        if done or not ok then finish() end
    end
    step()
    return true
end

-- Whether an item shows under group key's heading in window f, as the layout
-- draws it: a new item also under its own group while twins show, and Recent
-- under a chip only with the new items the chip lets through.
local function drawnUnder(f, key, s, facts)
    local own = ns.Categories.Assign(facts, s.section)
    if own ~= "recent" then return own == key end
    if key == "recent" then return ns.Window.ItemInChip(f, facts) end
    return ns.Layout.ShowsTwins(f) and ns.Categories.Assign(facts, s.section, true) == key
end

-- Whether the bank shown turns away the bag item at bag, slot (Bank.Refuses),
-- as the bags dim it and Move.Matches leaves it out through Items.Fits.
local function bankRefuses(f, bag, slot)
    return f == ns.window and ns.Bank.Refuses(bag, slot)
end

-- The items group key holds in window f, folded or not, as { bag, slot, link }.
-- The keyring's stay out, as in Move.Matches, and so does what the bank refuses.
function Move.GroupItems(f, key)
    return pickItems(f, function(s, slot, info)
        if bankRefuses(f, s.bag, slot) or not drawnUnder(f, key, s, ns.Categories.Facts(s.bag, slot, info)) then return nil end
        return { bag = s.bag, slot = slot, link = info.hyperlink }
    end)
end

-- Where a group move from window f goes now, or nil when group moves are off,
-- nothing open takes a group, or in combat. Combat is left out because how the
-- client takes a run of item uses from addon code in a fight is untried in game.
local function groupDestination(f)
    if not groupMovesOn() or ns.Items.InCombat() then return nil end
    local where = Move.Where(f)
    if where and DESTINATIONS[where].takesGroups then return where end
    return nil
end

-- The label offering to move group key from window f, or nil when there is
-- nothing to move or a move is already running.
function Move.GroupLabel(f, key)
    local where = groupDestination(f)
    if not where or busy then return nil end
    local count = #Move.GroupItems(f, key)
    if count == 0 then return nil end
    return string.format(DESTINATIONS[where].label(), count)
end

-- Sends group key from window f to the other side and returns true, or returns
-- false when it can't, so the heading does what it always did. While a move runs
-- it takes the click and adds nothing, since the player meant a move.
function Move.Group(f, key)
    local where = groupDestination(f)
    if not where then return false end
    if busy then return true end
    return Move.Start(f, Move.GroupItems(f, key), where, ns.Items.InCombat)
end

function Move.Run(f)
    local list, where = plan(f)
    if #list == 0 then return end
    if where == "vendor" then
        busy = true
        Move.Sync(f)
        ns.Junk.Sell(list, sold, function()
            busy = false
            Move.Queue()
        end)
        return
    end
    Move.Start(f, list, where)
end

-- The two buttons (plain, and one that asks again before selling), at the end of
-- the filter row.
function Move.Build(f)
    local W = DUI.Widgets
    f.move = ns.Window.TextButton(f, "")
    f.move:SetScript("OnClick", function() Move.Run(f) end)
    f.move:Hide()
    f.moveSell = ns.Window.TextButton(f, "")
    f.moveSell.fit = 1
    W.Confirm(f.moveSell, function() return f.moveText or "" end, function() Move.Run(f) end)
    f.moveSell:Hide()
end

-- Shows the button that fits what's open, with how many it moves. A change lays
-- the window out again (eased), which places it (Move.Place).
function Move.Sync(f)
    if not (f and f.move) then return end
    local list, where = plan(f)
    local want = #list > 0 and (where == "vendor" and f.moveSell or f.move) or nil
    local text = want and string.format(DESTINATIONS[where].label(), #list) or nil
    if want == f.moveShown and text == f.moveText then return end
    f.moveShown, f.moveText = want, text
    if want == f.move then
        f.move.SetLabel(text)
    elseif want == f.moveSell and f.moveSell.Paint then
        f.moveSell.Paint()
    end
    if not f:IsShown() then return end
    ns.Layout.easing = true
    DUI.SafeCall(ns.Window.Relayout, f, true, true)
    ns.Layout.easing = false
end

-- Once on the next frame, however many times it's asked.
function Move.Queue()
    if queued then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        DUI.SafeCall(Move.Sync, ns.window)
        DUI.SafeCall(Move.Sync, ns.bank)
    end)
end

-- Places the shown button at the right end of the filter row's last line, or on
-- a line of its own when the filters leave no room (lines: Window.FilterLines,
-- whose endX and endLine say where the filters end). Returns the lines it adds.
-- It fades in dropping a little like the filters and fades out where it was.
function Move.Place(f, on, lines, eases)
    if not f.move then return 0 end
    local M, Wd, Feel = DUI.Motion, DUI.Widgets, DUI.Win.Feel
    local x, line = lines.endX, lines.endLine
    local added = 0
    for _, b in ipairs({ f.move, f.moveSell }) do
        local show = on and f.moveShown == b
        if show then
            local bw = b:GetWidth()
            if lines.Wraps(x, bw, line) then
                line, added = line + 1, 1
            end
            b:ClearAllPoints()
            b:SetPoint("TOPRIGHT", f, "TOPLEFT", ns.Window.EDGE + lines.Width(line), lines.Y(line) - (Wd.TAB_H - b:GetHeight()) / 2)
            if not b.laid and eases then
                b:SetAlpha(0)
                M.AlphaTo(b, 1, M.NORMAL)
                Feel.Glide(b, 0, ns.Layout.FOLD_DROP, M.NORMAL)
            elseif not b.laid then
                M.AlphaTo(b, 1, 0)
            end
            b.laid = true
        elseif b.laid then
            b.laid = nil
            if b.Disarm then b.Disarm() end
            if eases then
                M.AlphaTo(b, 0, M.FAST, true)
            else
                Feel.Settle(b)
                M.AlphaTo(b, 0, 0, true)
            end
        end
    end
    return added
end

function Move.Register()
    local function trade(on) Move.trading = on; Move.Queue() end
    DUI.RegisterEvent("TRADE_SHOW", function() trade(true) end)
    DUI.RegisterEvent("TRADE_CLOSED", function() trade(false) end)
    DUI.RegisterEvent("TRADE_PLAYER_ITEM_CHANGED", Move.Queue)
    -- The client takes right-clicked items for the mail only while a send page
    -- says so (the game's Send tab and the Daylight UI mailbox both do).
    if type(SetSendMailShowing) == "function" then
        hooksecurefunc("SetSendMailShowing", function(on) Move.sending = on == true; Move.Queue() end)
    end
    DUI.RegisterEvent("MAIL_CLOSED", function() Move.sending = false; Move.Queue() end)
    DUI.RegisterEvent("MAIL_SEND_INFO_UPDATE", Move.Queue)
    for _, e in ipairs({ "MERCHANT_SHOW", "MERCHANT_CLOSED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BAG_UPDATE_DELAYED" }) do
        DUI.RegisterEvent(e, Move.Queue)
    end
    DUI.On("ItemLockChanged", Move.Queue)
end
