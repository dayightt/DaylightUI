-- The fake game's mailbox and auction house, for the mailbox window and its gold
-- ledger. Copied from the game's source (Blizzard_MailFrame, the API docs) and
-- what was seen in game:
--   * The mailbox is a player interaction (Enum.PlayerInteractionType.MailInfo
--     17). PLAYER_INTERACTION_MANAGER_FRAME_SHOW(17) and MAIL_SHOW run the game's
--     MailFrame_Show (ShowUIPanel(MailFrame), then CloseMail if it didn't show).
--     Walking away (FRAME_HIDE, MAIL_CLOSED) runs MailFrame_Hide, and MailFrame's
--     OnHide calls CloseMail(). The client keeps the mailbox open until CloseMail,
--     and while it's open clicking a mailbox does nothing. MW.Open refuses then,
--     which is what a hidden MailFrame that never ran its OnHide would cause.
--   * One mail command at a time (C_Mail.IsCommandPending); a second is refused.
--     Each answers a server step later (MW.Step) with MAIL_INBOX_UPDATE and
--     MAIL_SUCCESS (CLOSE_INBOX_ITEM when a letter empties). The gold arrives a
--     step after that, since PLAYER_MONEY comes after the event that caused it
--     (~0.2-0.3 s in game).
--   * AutoLootMailItem / TakeInboxItem with full bags: MAIL_FAILED + UI_ERROR_MESSAGE
--     "Inventory is full.". An item from a cash-on-delivery letter pays the COD.
--   * SendMail needs a first and last name. One word answers UI_ERROR_MESSAGE
--     457 "Please enter a full character name.". A send fires MAIL_SEND_SUCCESS,
--     MAIL_SUCCESS, then PLAYER_MONEY minus postage (30 a letter, 30 an item)
--     and the gold attached.
--   * A letter to someone not on your friends list or in your guild first asks in
--     the client's own secure transfer box (Blizzard_SecureTransferUI): SendMail
--     fires SECURE_TRANSFER_CONFIRM_SEND_MAIL and nothing more. Okay sends it
--     (C_SecureTransfer.SendMail, not the SendMail global); Okay, Cancel and
--     Escape all hide the box, whose OnHide securecalls
--     SendMailFrame_EnableSendMailButton. Cancel fires no MAIL_FAILED; Okay's
--     letter answers MAIL_SEND_SUCCESS a server step later. Every secure box's
--     OnHide makes that call (a trade, a stranger's gold in the inbox).
--     MW.world{ strangers = true } plays that, MW.Transfer(true|false) answers it,
--     MW.TransferCanceled() is the client closing it, MW.OtherBox() another box.
--     `boxSilent = true`: the box's event never reaches addons (a guess to cover).
--   * The auction house is played by the test, since any addon's call looks the
--     same from outside (only the client's events): MW.BuyCommodity, MW.BuyItem,
--     MW.Post, MW.Cancel, MW.Sold, MW.Expired. Their letters arrive with
--     MW.Deliver. Buyer invoice: bid = the total paid. Not yet seen in game, so
--     guesses: a gear buy's events, the sold notice's text, and a sale letter's
--     gold = bid - cut + deposit.
--
-- MW.world(spec) is stub.Load's "before". Server answers wait in a queue:
-- MW.Step() runs the next one (advancing the clock by its delay), MW.Settle()
-- runs them all. MW.Calls(kind) reads what the addon called.
local stub = require("stub")

local MW = {}

MW.MAIL_INFO = 17      -- Enum.PlayerInteractionType.MailInfo
MW.AUCTIONEER = 21     -- Enum.PlayerInteractionType.Auctioneer
MW.STEP = 0.25         -- seconds between a server answer and the next
MW.POSTAGE = 30
MW.NOTICE = { BidPlaced = 0, AuctionRemoved = 1, AuctionWon = 2, AuctionOutbid = 3, AuctionSold = 4, AuctionExpired = 5 }

local function S() return MW.state end
local function record(kind, ...) table.insert(S().calls, { kind = kind, args = { ... } }) end
function MW.Calls(kind)
    local out = {}
    for _, c in ipairs(S().calls) do if c.kind == kind then out[#out + 1] = c.args end end
    return out
end

local function fire(...) stub.FireEvent(...) end

-- The server's answers, in order. Each waits `delay` seconds.
local function later(delay, fn) table.insert(S().queue, { delay = delay or MW.STEP, fn = fn }) end
function MW.Step()
    local q = table.remove(S().queue, 1)
    if not q then return false end
    stub.Advance(q.delay)
    q.fn()
    stub.RunTimers()
    return true
end
function MW.Settle() for _ = 1, 200 do if not MW.Step() then return end end end
function MW.Waiting() return #S().queue end

local function setMoney(m)
    S().money = m
    fire("PLAYER_MONEY")
end
local function payLater(delta) later(MW.STEP, function() setMoney(S().money + delta) end) end

-- ---------------------------------------------------------------------
-- Letters
-- ---------------------------------------------------------------------

-- A letter: { sender, subject, body, money, cod, days, read, returned,
-- canReply, items = { { name, itemID, count, quality } }, invoice = { type,
-- item, player, bid, buyout, deposit, cut, count } }.
function MW.Letter(t)
    t.money, t.cod, t.days = t.money or 0, t.cod or 0, t.days or 30
    t.items = t.items or {}
    t.body = t.body or ""
    if t.canReply == nil then t.canReply = t.invoice == nil end
    return t
end

-- Letters the server holds for you. MW.Deliver puts them in the inbox.
function MW.Arrive(t) table.insert(S().incoming, MW.Letter(t)) end
function MW.Deliver()
    for _, l in ipairs(S().incoming) do table.insert(S().inbox, 1, l) end
    local had = #S().incoming > 0
    S().incoming = {}
    if had then
        fire("UPDATE_PENDING_MAIL")
        if S().open then fire("MAIL_INBOX_UPDATE") end
    end
end

function MW.Inbox() return S().inbox end
local function L(i)
    local l = S().inbox[i]
    if type(i) ~= "number" or not l then error("bad inbox index " .. tostring(i), 3) end
    return l
end
local function itemCount(l) return #l.items > 0 and #l.items or nil end

-- One command at a time, answered a step later.
local function command(name, fn)
    if S().pending then record("Refused", name); return false end
    if not S().open then record("Refused", name); return false end
    S().pending = true
    later(MW.STEP, function()
        S().pending = false
        fn()
    end)
    return true
end

-- An emptied letter closes. One with no text (an auction house letter) is deleted
-- too, and the letters under it move up one. The game's Open All starts from the
-- top again when the count changes (OpenAllMailMixin).
local function emptied(i, l)
    if l.money == 0 and #l.items == 0 then
        fire("CLOSE_INBOX_ITEM", i)
        if l.body == "" and S().inbox[i] == l then
            table.remove(S().inbox, i)
            fire("MAIL_INBOX_UPDATE")
        end
    end
end

local function takeItem(i, l, a)
    local it = l.items[a]
    if not it then return true end
    -- A guess at the client: the game never asks it to (COD_ALERT stops a COD it
    -- can't pay first), so the fake refuses the take as a server would.
    if l.cod > S().money then
        fire("MAIL_FAILED", it.itemID)
        fire("UI_ERROR_MESSAGE", 3, "You don't have enough money.")
        return false
    end
    if S().bagFree <= 0 then
        fire("MAIL_FAILED", 5165)
        fire("UI_ERROR_MESSAGE", 3, "Inventory is full.")
        return false
    end
    S().bagFree = S().bagFree - 1
    table.remove(l.items, a)
    table.insert(S().bags, it)
    if l.cod > 0 then
        local cod = l.cod
        l.cod = 0
        payLater(-cod)
    end
    return true
end

-- ---------------------------------------------------------------------
-- The game's frames
-- ---------------------------------------------------------------------

local function frames()
    if _G.MailFrame then return _G.MailFrame end
    local f = CreateFrame("Frame", "MailFrame", UIParent)
    f:Hide()
    f.InboxFrame = CreateFrame("Frame", "InboxFrame", f)
    f.SendMailFrame = CreateFrame("Frame", "SendMailFrame", f)
    f.SendMailFrame:Hide()
    CreateFrame("EditBox", "SendMailNameEditBox", f.SendMailFrame)
    CreateFrame("EditBox", "SendMailSubjectEditBox", f.SendMailFrame)
    local open = CreateFrame("Frame", "OpenMailFrame", UIParent)
    open:Hide()
    -- The game's MailMixin:OnHide.
    f:SetScript("OnHide", function()
        CloseMail()
        HideUIPanel(open)
        SetSendMailShowing(false)
    end)
    return f
end

-- The game's MailFrame_Show / MailFrame_Hide.
local function mailFrameShow()
    local f = frames()
    ShowUIPanel(f)
    if not f:IsShown() then CloseMail(); return end
    f.InboxFrame:Show()
    f.SendMailFrame:Hide()
end
local function mailFrameHide() HideUIPanel(frames()) end

-- The player right-clicks a mailbox. Refused while the client still has one open
-- (CloseMail never came).
function MW.Open()
    if S().open then record("Refused", "Open"); return false end
    S().open = true
    fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", MW.MAIL_INFO)
    fire("MAIL_SHOW")
    mailFrameShow()
    fire("MAIL_INBOX_UPDATE")
    stub.RunTimers()
    return true
end

-- The player walks away (or the client closes the interaction).
function MW.Leave()
    if not S().open then return end
    S().open = false
    fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", MW.MAIL_INFO)
    fire("MAIL_CLOSED")
    mailFrameHide()
    stub.RunTimers()
end

function MW.IsOpen() return S().open == true end

-- ---------------------------------------------------------------------
-- The auction house, played by the test (only the client's events)
-- ---------------------------------------------------------------------

local nextAuction = 62842353

-- A commodity (cloth, herbs...) bought with any addon. As in game: the quote
-- (COMMODITY_PRICE_UPDATED unit, total), then the won notice and SUCCEEDED,
-- PURCHASE_COMPLETED 0 and AUCTION_CANCELED 0 (in either order, `completedFirst`),
-- then the gold a step later. The "Auction won" letter (buyer invoice: bid = total)
-- waits for MW.Deliver. Bought from several sellers, each sends its own letter with
-- its own part (`sellers`; from a player's invoices, not yet seen in game).
function MW.BuyCommodity(t)
    local total = t.unit * t.count
    fire("COMMODITY_PRICE_UPDATED", t.unit, total)
    local function won()
        fire("AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION", t.name, t.count)
        fire("COMMODITY_PURCHASE_SUCCEEDED")
    end
    local function completed()
        fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 0)
        fire("AUCTION_CANCELED", 0)
        fire("UPDATE_PENDING_MAIL")
    end
    later(MW.STEP, function()
        if t.completedFirst then completed(); won() else won(); completed() end
    end)
    payLater(-total)
    -- `sellers` = how many each sold (they add up to count).
    for _, n in ipairs(t.sellers or { t.count }) do
        MW.Arrive({ sender = "Alliance Auction House", subject = "Auction won: " .. t.name .. (n > 1 and (" (" .. n .. ")") or ""),
            items = { { name = t.name, itemID = t.itemID, count = n, quality = 1 } },
            invoice = { type = "buyer", item = t.name, player = t.seller, bid = t.unit * n, buyout = 1, deposit = 0, cut = 0, count = n } })
    end
end

-- Gear bought outright. A guess: PURCHASE_COMPLETED(id) and ITEM_PURCHASED(itemID).
function MW.BuyItem(t)
    local id = nextAuction
    nextAuction = nextAuction + 1
    later(MW.STEP, function()
        fire("AUCTION_HOUSE_PURCHASE_COMPLETED", id)
        fire("ITEM_PURCHASED", t.itemID)
    end)
    payLater(-t.price)
    MW.Arrive({ sender = "Alliance Auction House", subject = "Auction won: " .. t.name,
        items = { { name = t.name, itemID = t.itemID, count = 1, quality = t.quality or 2 } },
        invoice = { type = "buyer", item = t.name, player = t.seller, bid = t.price, buyout = t.price, deposit = 0, cut = 0, count = 1 } })
end

-- An auction posted: AUCTION_HOUSE_AUCTION_CREATED(id), with the deposit a step later.
function MW.Post(t)
    local id = nextAuction
    nextAuction = nextAuction + 1
    S().auctions[id] = { name = t.name, itemID = t.itemID, count = t.count or 1, deposit = t.deposit or 0, price = t.price }
    later(MW.STEP, function() fire("AUCTION_HOUSE_AUCTION_CREATED", id) end)
    payLater(-(t.deposit or 0))
    return id
end

-- Canceled: the notice (AuctionRemoved) and AUCTION_CANCELED(id) at once. The item
-- comes back by letter with no invoice, and the house keeps the deposit.
function MW.Cancel(id)
    local a = S().auctions[id]
    S().auctions[id] = nil
    fire("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", MW.NOTICE.AuctionRemoved, "", id)
    fire("AUCTION_CANCELED", id)
    MW.Arrive({ sender = "Alliance Auction House", subject = "Auction canceled: " .. a.name .. (a.count > 1 and (" (" .. a.count .. ")") or ""),
        items = { { name = a.name, itemID = a.itemID, count = a.count, quality = 1 } } })
end

-- Sold (the notice is a guess). The seller letter carries bid - cut + deposit.
function MW.Sold(id, t)
    local a = S().auctions[id]
    S().auctions[id] = nil
    local bid = (t and t.bid) or a.price
    local cut = (t and t.cut) or math.floor(bid * 0.05)
    if S().ahOpen then fire("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", MW.NOTICE.AuctionSold, "A buyer has been found for your auction of " .. a.name .. ".", id) end
    MW.Arrive({ sender = "Alliance Auction House", subject = "Auction successful: " .. a.name .. (a.count > 1 and (" (" .. a.count .. ")") or ""),
        money = bid - cut + a.deposit,
        invoice = { type = "seller", item = a.name, player = (t and t.buyer) or "Ysella Brightwind", bid = bid, buyout = bid, deposit = a.deposit, cut = cut, count = a.count } })
end

-- Expired: the item comes back and the deposit is lost.
function MW.Expired(id)
    local a = S().auctions[id]
    S().auctions[id] = nil
    MW.Arrive({ sender = "Alliance Auction House", subject = "Auction expired: " .. a.name .. (a.count > 1 and (" (" .. a.count .. ")") or ""),
        items = { { name = a.name, itemID = a.itemID, count = a.count, quality = 1 } } })
end

function MW.OpenAH()
    S().ahOpen = true
    fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", MW.AUCTIONEER)
    fire("AUCTION_HOUSE_SHOW")
end
function MW.CloseAH()
    S().ahOpen = false
    fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", MW.AUCTIONEER)
    fire("AUCTION_HOUSE_CLOSED")
end

-- ---------------------------------------------------------------------
-- The client's functions
-- ---------------------------------------------------------------------

-- The letter leaves: the client's part of SendMail once nothing more is asked
-- (also what the stranger box's Okay runs, C_SecureTransfer.SendMail).
local function post(to, subject, body)
    S().pending = true
    local cost = GetSendMailPrice() + (S().send.money or 0)
    local sent = { to = to, subject = subject, body = body, money = S().send.money or 0, cod = S().send.cod or 0, items = S().send.items }
    S().send = { items = {} }
    fire("MAIL_LOCK_SEND_ITEMS")
    later(MW.STEP, function()
        S().pending = false
        table.insert(S().sent, sent)
        fire("MAIL_SEND_SUCCESS")
        fire("MAIL_SUCCESS")
        fire("MAIL_UNLOCK_SEND_ITEMS")
    end)
    payLater(-cost)
end

local function install()
    -- The client's subjects for the house's letters (GlobalStrings).
    _G.AUCTION_SOLD_MAIL_SUBJECT = _G.AUCTION_SOLD_MAIL_SUBJECT or "Auction successful: %s"
    _G.AUCTION_EXPIRED_MAIL_SUBJECT = _G.AUCTION_EXPIRED_MAIL_SUBJECT or "Auction expired: %s"
    _G.AUCTION_REMOVED_MAIL_SUBJECT = _G.AUCTION_REMOVED_MAIL_SUBJECT or "Auction canceled: %s"
    _G.AUCTION_WON_MAIL_SUBJECT = _G.AUCTION_WON_MAIL_SUBJECT or "Auction won: %s"
    _G.AUCTION_OUTBID_MAIL_SUBJECT = _G.AUCTION_OUTBID_MAIL_SUBJECT or "Outbid on %s"
    _G.ShowUIPanel = function(f) record("ShowUIPanel", f:GetName()); stub.PlacePanel(f); f:Show() end
    _G.HideUIPanel = function(f) record("HideUIPanel", f:GetName()); f:Hide() end
    _G.GetMoney = function() return S().money end
    _G.CloseMail = function()
        record("CloseMail")
        S().open = false
    end
    _G.CheckInbox = function() record("CheckInbox") end
    _G.GetInboxNumItems = function() return #S().inbox, #S().inbox + (S().beyond or 0) end
    -- packageIcon, stationeryIcon, sender, subject, money, CODAmount, daysLeft,
    -- itemCount, wasRead, wasReturned, textCreated, canReply, isGM
    _G.GetInboxHeaderInfo = function(i)
        local l = S().inbox[i]
        if not l then return nil end
        return 133465, nil, l.sender, l.subject, l.money, l.cod, l.days, itemCount(l), l.read == true,
            l.returned == true, l.textCreated == true, l.canReply == true, l.gm == true
    end
    -- bodyText, stationeryID1, stationeryID2, isTakeable, isInvoice, isConsortium
    -- (OpenMailMixin:Update). A player's letter with text can be taken as an item.
    _G.GetInboxText = function(i)
        local l = L(i)
        l.read = true
        return l.body, nil, nil, l.body ~= "" and l.invoice == nil and l.canReply == true, l.invoice ~= nil, false
    end
    -- The letter's text as an item in the bags (OpenMailLetterButton). Only once.
    _G.TakeInboxTextItem = function(i)
        record("TakeInboxTextItem", i)
        command("TakeInboxTextItem", function()
            local l = L(i)
            if l.textCreated or S().bagFree <= 0 then fire("MAIL_FAILED"); return end
            S().bagFree = S().bagFree - 1
            l.textCreated = true
            table.insert(S().bags, { name = "Plain Letter", itemID = 8383, count = 1 })
            fire("MAIL_INBOX_UPDATE")
            fire("MAIL_SUCCESS")
        end)
    end
    -- The report button shows for a player's letter (OpenMailMixin:Update).
    _G.CanComplainInboxItem = function(i) local l = L(i); return l.canReply == true and l.invoice == nil end
    _G.ReportInfo = { CreateMailReportInfo = function(_, kind, i) return { kind = kind, mail = i } end }
    _G.ReportFrame = { InitiateReport = function(_, info, target) record("Report", info.mail, target) end }
    -- Money picked up from the bags' gold (SendMailMoneyButton_OnClick).
    _G.GetCursorMoney = function() return S().cursorMoney or 0 end
    _G.DropCursorMoney = function() S().cursorMoney = nil end
    -- A trial account can't send mail (MailMixin:UpdateTrialState).
    _G.GameLimitedMode_IsActive = function() return S().trial == true end
    -- name, itemID, texture, count, quality, canUse
    _G.GetInboxItem = function(i, a)
        local it = L(i).items[a]
        if not it then return nil end
        return it.name, it.itemID, 134400, it.count, it.quality or 1, true, false
    end
    _G.HasInboxItem = function(i, a) return L(i).items[a] ~= nil end
    _G.C_Container = _G.C_Container or {}
    C_Container.CalculateTotalNumberOfFreeBagSlots = function() return S().bagFree end
    _G.GetInboxItemLink = function(i, a)
        local it = L(i).items[a]
        return it and ("|cffffffff|Hitem:" .. it.itemID .. "|h[" .. it.name .. "]|h|r") or nil
    end
    -- invoiceType, itemName, playerName, bid, buyout, deposit, consignment,
    -- moneyDelay, etaHour, etaMin, count, commerceAuction
    _G.GetInboxInvoiceInfo = function(i)
        local v = L(i).invoice
        if not v then return nil end
        return v.type, v.item, v.player, v.bid, v.buyout, v.deposit, v.cut, 0, 0, 0, v.count, false
    end
    -- The client's rule lives in C. The game's own Lua (OpenMailDeleteMixin, and
    -- the expiry tooltip TIME_UNTIL_DELETED/RETURNED) shows a deletable letter may
    -- still hold items or gold (an auction house one asks first), and one that
    -- can't be deleted is returned. That means a player's letter still holding gold
    -- or items that hasn't been returned once (the server's return rule).
    _G.InboxItemCanDelete = function(i)
        local l = L(i)
        return l.returned == true or l.canReply ~= true or (l.money == 0 and l.cod == 0 and #l.items == 0)
    end
    _G.TakeInboxMoney = function(i)
        record("TakeInboxMoney", i)
        command("TakeInboxMoney", function()
            local l = L(i)
            local m = l.money
            l.money = 0
            fire("MAIL_INBOX_UPDATE")
            fire("MAIL_SUCCESS")
            emptied(i, l)
            if m > 0 then payLater(m) end
        end)
    end
    _G.TakeInboxItem = function(i, a)
        record("TakeInboxItem", i, a)
        command("TakeInboxItem", function()
            local l = L(i)
            if takeItem(i, l, a or 1) then
                fire("MAIL_INBOX_UPDATE")
                fire("MAIL_SUCCESS")
                emptied(i, l)
            end
        end)
    end
    -- Everything in the letter: its gold, then each item until the bags fill.
    _G.AutoLootMailItem = function(i)
        record("AutoLootMailItem", i)
        command("AutoLootMailItem", function()
            local l = L(i)
            local m = l.money
            l.money = 0
            while #l.items > 0 do
                if not takeItem(i, l, 1) then break end
            end
            fire("MAIL_INBOX_UPDATE")
            fire("MAIL_SUCCESS")
            emptied(i, l)
            if m > 0 then payLater(m) end
        end)
    end
    _G.DeleteInboxItem = function(i)
        record("DeleteInboxItem", i)
        command("DeleteInboxItem", function()
            table.remove(S().inbox, i)
            fire("MAIL_INBOX_UPDATE")
            fire("MAIL_SUCCESS")
        end)
    end
    _G.ReturnInboxItem = function(i)
        record("ReturnInboxItem", i)
        command("ReturnInboxItem", function()
            table.remove(S().inbox, i)
            fire("MAIL_INBOX_UPDATE")
            fire("MAIL_SUCCESS")
        end)
    end

    _G.C_CurrencyInfo = _G.C_CurrencyInfo or {}
    _G.C_CurrencyInfo.GetCoinText = function(amount, sep)
        local out = {}
        local g, s2, c = math.floor(amount / 10000), math.floor(amount / 100) % 100, amount % 100
        if g > 0 then out[#out + 1] = g .. " Gold" end
        if s2 > 0 then out[#out + 1] = s2 .. " Silver" end
        if c > 0 or #out == 0 then out[#out + 1] = c .. " Copper" end
        return table.concat(out, sep)
    end
    _G.SetSendMailShowing = function(on) S().sendShowing = on == true end
    _G.GetCursorInfo = function() if S().cursor then return "item", S().cursor.itemID end end
    _G.SetSendMailMoney = function(c)
        if c > S().money then return false end
        S().send.money = c
        fire("SEND_MAIL_MONEY_CHANGED")
        return true
    end
    _G.SetSendMailCOD = function(c) S().send.cod = c; fire("SEND_MAIL_COD_CHANGED") end
    _G.GetSendMailItem = function(slot)
        local it = S().send.items[slot]
        if not it then return nil end
        return it.name, it.itemID, 134400, it.count, it.quality or 1
    end
    -- As a bag slot: no slot = the first free one; a click with an item on the cursor
    -- swaps it in, without one picks the attached item up; clear puts it back in the bags.
    _G.ClickSendMailItemButton = function(slot, clear)
        record("ClickSendMailItemButton", slot, clear)
        local items = S().send.items
        if slot == nil then
            for i = 1, 12 do if not items[i] then slot = i; break end end
            if slot == nil then return end
        end
        if clear then items[slot] = nil
        else
            local held, there = S().cursor, items[slot]
            items[slot], S().cursor = held, there
        end
        fire("MAIL_SEND_INFO_UPDATE")
    end
    _G.GetSendMailPrice = function()
        local n = 0
        for _ in pairs(S().send.items) do n = n + 1 end
        return MW.POSTAGE * math.max(1, n)
    end
    _G.SendMail = function(to, subject, body)
        record("SendMail", to, subject, body)
        if S().throw then
            local why = S().throw
            S().throw = nil
            error(why)
        end
        -- Retail names are one word, or Name-Realm.
        local full = stub.game == "retail" and "%S" or "%S+%s+%S+"
        if type(to) ~= "string" or not to:find(full) then
            fire("UI_ERROR_MESSAGE", 457, "Please enter a full character name.")
            return
        end
        -- The game's Send button stays off without a subject (SendMailFrame_CanSend).
        if type(subject) ~= "string" or subject == "" then record("Refused", "SendMail"); return end
        if S().pending then record("Refused", "SendMail"); return end
        if S().strangers then
            S().asking = { to, subject, body }
            if not S().boxSilent then fire("SECURE_TRANSFER_CONFIRM_SEND_MAIL") end
            return
        end
        post(to, subject, body)
    end

    _G.C_Mail = {
        IsCommandPending = function() return S().pending == true end,
        HasInboxMoney = function(i) return L(i).money > 0 end,
        CanCheckInbox = function() return true end,
        IsCODEnabled = function() return S().codOff ~= true end,
        SetOpeningAll = function(on) S().openingAll = on == true end,
        GetCraftingOrderMailInfo = function() return nil end,
    }
    -- Item icons and names by ID, as the client's C_Item answers them (instantly,
    -- cached or not). By name, only an item the test says is cached.
    _G.C_Item = _G.C_Item or {}
    C_Item.GetItemIconByID = function(id) return "icon:" .. tostring(id) end
    C_Item.GetItemNameByID = C_Item.GetItemNameByID or function() return nil end
    C_Item.GetItemInfoInstant = function(name) return (S().cached or {})[name] end
    _G.Enum = _G.Enum or {}
    Enum.PlayerInteractionType = Enum.PlayerInteractionType or { Merchant = 5, MailInfo = MW.MAIL_INFO, Auctioneer = MW.AUCTIONEER }
    Enum.AuctionHouseNotification = MW.NOTICE
end

-- The secure transfer box's answer: Okay sends the letter from the client's
-- secure side (C_SecureTransfer.SendMail, so a hook on the SendMail global hears
-- nothing), Cancel sends nothing. Both hide the box, whose OnHide hands the
-- game's Send button back; the letter Okay sent answers a server step later.
function MW.Transfer(okay)
    local ask = S().asking
    S().asking = nil
    if not ask then return end
    if okay then post(ask[1], ask[2], ask[3]) end
    -- securecall("SendMailFrame_EnableSendMailButton"): the global, looked up when called.
    _G.SendMailFrame_EnableSendMailButton()
end

-- The client closes the box itself (SECURE_TRANSFER_CANCEL): nothing is sent. A
-- guess, the harder order: the game's box registered the event before any addon,
-- so it hides first and its OnHide wakes the Send button before an addon hears it.
function MW.TransferCanceled()
    S().asking = nil
    _G.SendMailFrame_EnableSendMailButton()
    fire("SECURE_TRANSFER_CANCEL")
end

-- Another secure box closing (a trade accepted, a stranger's gold taken in the
-- inbox): its OnHide makes the same call, while no letter was asked about.
function MW.OtherBox() _G.SendMailFrame_EnableSendMailButton() end

-- Whether the next letters go to strangers (the box asks) or to friends.
function MW.Strangers(on) S().strangers = on end

-- The next SendMail raises this error instead of sending (a client call can).
function MW.Throw(why) S().throw = why end

-- The player holds an item on the cursor (picked from the bags).
function MW.Cursor(item) S().cursor = item end
function MW.CursorMoney(c) S().cursorMoney = c end
function MW.CursorItem() return S().cursor end
function MW.Sent() return S().sent end
function MW.Bags() return S().bags end

-- A copy of a test's letter, so the world changes its own (gold taken), never the test's.
local function copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = copy(v) end
    return out
end

function MW.world(spec)
    spec = spec or {}
    return function()
        MW.state = { calls = {}, queue = {}, inbox = {}, incoming = {}, sent = {}, bags = {}, auctions = {},
            money = spec.money or 1000000, bagFree = spec.bagFree or 16, send = { items = {} }, beyond = spec.beyond,
            strangers = spec.strangers, boxSilent = spec.boxSilent, trial = spec.trial, codOff = spec.codOff }
        _G.MailFrame, _G.InboxFrame, _G.SendMailFrame, _G.OpenMailFrame = nil, nil, nil, nil
        _G.SendMailNameEditBox, _G.SendMailSubjectEditBox = nil, nil
        -- Blizzard_MailFrame's global: it enables the game's own Send button.
        _G.SendMailFrame_EnableSendMailButton = function() record("EnableSendMailButton") end
        install()
        for _, l in ipairs(spec.letters or {}) do table.insert(MW.state.inbox, MW.Letter(copy(l))) end
        frames()
        if spec.db then DaylightUIDB = spec.db end
    end
end

return MW
