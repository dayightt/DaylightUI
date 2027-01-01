-- Send page: To (first AND last name, the client refuses a single word), with recent
-- names, the player's own characters and the client's suggestions as chips that filter
-- while typing (Tab takes the first). Then subject, a multi-line letter, item tiles (up
-- to the game's 12; the empty one after them takes the next item dropped or clicked
-- with one on the cursor, and clicking an item removes it), gold, cash on delivery,
-- postage, and Send / Clear.
--
-- Everything goes through the game's send functions (ClickSendMailItemButton,
-- SetSendMailMoney / SetSendMailCOD, SendMail), and the client holds the items and
-- price. The game's Send tab calls SetSendMailShowing(true) while shown so right-clicking
-- a bag item attaches it; this page does the same.

local _, DUI = ...
DUI.Mail = DUI.Mail or {}
local ns = DUI.Mail
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win

local Send = {}
ns.Send = Send

Send.EDGE = 16
Send.LABEL_W = 64
Send.ROW = 34             -- form row height
Send.LETTER_H = 76        -- letter box: four lines of text
Send.SLOTS = 12           -- the game's ATTACHMENTS_MAX_SEND
Send.RECENT = 8           -- recent names kept per character
Send.FOOT = 52
Send.EMPTY = "Interface\\PaperDoll\\UI-Backpack-EmptySlot"   -- the game's empty bag slot

local S = { cod = false, said = nil }
Send.state = S

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f = pcall(fn, ...)
    if ok then return a, b, c, d, e, f end
end
local function W() return DUI.Widgets end
local function trim(s) return ((s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

-- Names: recent ones and the player's own characters

-- This character's name as mail needs it (first and last), saved so alts can send to it.
function Send.SaveOwnName()
    if type(UnitFullName) ~= "function" then return end
    local first, last = DUI.FullName("player")
    if type(first) ~= "string" or DUI.IsSecret(first) then return end
    local full = (type(last) == "string" and last ~= "") and (first .. " " .. last) or first
    -- Retail mail goes to Name-Realm, the realm written without spaces.
    if DUI.IS_RETAIL then
        local realm = call(GetNormalizedRealmName)
        if type(realm) == "string" and realm ~= "" then full = first .. "-" .. realm end
    end
    DUI.DB.Character().mailName = full
end

function Send.Recent()
    local c = DUI.DB.Character()
    c.mailRecent = type(c.mailRecent) == "table" and c.mailRecent or {}
    return c.mailRecent
end

function Send.Remember(name)
    name = trim(name)
    if name == "" then return end
    local list = Send.Recent()
    for i = #list, 1, -1 do if list[i] == name then table.remove(list, i) end end
    table.insert(list, 1, name)
    while #list > Send.RECENT do table.remove(list) end
end

-- The player's other characters on this realm with a saved mail name.
function Send.Alts()
    local own = DUI.DB.CharKey()
    local realm = own and own:match("%-(.*)$")
    local out = {}
    local chars = DUI.DB.Root().characters
    for key, c in pairs(type(chars) == "table" and chars or {}) do
        if key ~= own and type(c) == "table" and type(c.mailName) == "string" and (realm == nil or key:match("%-(.*)$") == realm) then
            out[#out + 1] = c.mailName
        end
    end
    table.sort(out)
    return out
end

-- The first other character that goes by this name and passes `want`, by its key.
local function characterNamed(name, want)
    local own = DUI.DB.CharKey()
    local realm = own and own:match("%-(.*)$")
    local chars = DUI.DB.Root().characters
    for key, c in pairs(type(chars) == "table" and chars or {}) do
        if key ~= own and type(c) == "table" and want(c) and DUI.Alts.Named(key, name, realm) then return key end
    end
end

-- The player's own character behind a name, or nil.
function Send.AltKey(name)
    return characterNamed(name, function(c) return not DUI.Alts.Forgotten(c) end)
end

-- Can this name be removed? Only the recent names and the player's own characters
-- are kept here. The client's suggestions come from the game's own memory.
function Send.Removable(name)
    for _, n in ipairs(Send.Recent()) do if n == name then return true end end
    return Send.AltKey(name) ~= nil
end

-- Takes a name off the list. One of the player's own characters leaves the gold and
-- bags lists too, as removing it there does.
function Send.Remove(name)
    local key = Send.AltKey(name)
    if key then DUI.Alts.Forget(key) end   -- its CharacterForgotten lays the chips out again
    local list = Send.Recent()
    for i = #list, 1, -1 do if list[i] == name then table.remove(list, i) end end
    Send.Chips()
end

-- A right-click on a name.
function Send.NameMenu(owner, name)
    if not Send.Removable(name) then return end
    W().HideTooltip()
    local keys = { "title" }
    local values = { title = name, remove = REMOVE or L["Remove"] }
    local alt = Send.AltKey(name) ~= nil
    if alt then
        keys[2], keys[3] = "lists", "back"
        values.lists = L["Leaves your gold and bags lists too."]
        values.back = L["They come back if you log in on them."]
    end
    keys[#keys + 1] = "remove"
    W().OpenMenu(owner, keys, values, nil, function(k) if k == "remove" then Send.Remove(name) end end, nil,
        { titles = { title = true }, hints = { lists = true, back = true }, confirm = alt and { remove = true } or nil })
end

-- The form

local function copper(page)
    local function n(box) return tonumber(box:GetText()) or 0 end
    return n(page.gold) * 10000 + n(page.silver) * 100 + n(page.copper)
end

function Send.Items()
    local out = {}
    for slot = 1, Send.SLOTS do
        local name, itemID, tex, count, quality = call(GetSendMailItem, slot)
        if name then out[#out + 1] = { slot = slot, name = name, itemID = itemID, texture = tex, count = count, quality = quality } end
    end
    return out
end

-- Put the cursor's item into the first free slot (the drop button).
function Send.Attach()
    local kind = call(GetCursorInfo)
    if kind ~= "item" then return end
    local used = {}
    for _, it in ipairs(Send.Items()) do used[it.slot] = true end
    for slot = 1, Send.SLOTS do
        if not used[slot] then ClickSendMailItemButton(slot); return end
    end
end

function Send.Say(text, role)
    local page = Send.page
    if not page then return end
    page.said:SetText(text or "")
    Style.InkText(page.said, role or "LABEL")
    page.said:SetShown(text ~= nil)
end

-- Items, postage and footer, as the client holds them.
function Send.Render(page)
    page = page or Send.page
    if not page then return end
    local items = Send.Items()
    local s = page.stack
    s:Begin()
    local tiles = {}
    -- As the game's attachment buttons: a left-click or drag picks the item up (or
    -- swaps in the one held), a right-click puts it back in the bags.
    for _, it in ipairs(items) do
        local slot = it.slot
        local function takeBack() ClickSendMailItemButton(slot, true) end
        tiles[#tiles + 1] = { name = it.name, texture = it.texture, count = it.count, quality = it.quality,
            sub = not DUI.Pad.On() and L["Right-click to take back"] or nil,
            takeBack = takeBack,   -- Y on a controller
            slot = slot, itemID = it.itemID,
            tooltip = function(b)
                if not (GameTooltip and GameTooltip.SetSendMailItem) then return end
                GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
                GameTooltip:SetSendMailItem(slot)
                GameTooltip:Show()
            end,
            onClick = function(_, button) ClickSendMailItemButton(slot, button == "RightButton") end,
            onDrag = function() ClickSendMailItemButton(slot) end,
            onReceive = function() ClickSendMailItemButton(slot) end }
    end
    Send.ItemSubject(page, items)
    Send.CodAllowed(page, #items > 0)
    -- After the items, an empty slot to drop the next one on (new each time, until all 12
    -- are used).
    local left = Send.SLOTS - #items
    if left > 0 then
        tiles[#tiles + 1] = { name = L["Drop an item here"], nameColor = Style.INK.LABEL, texture = Send.EMPTY,
            sub = left == 1 and L["1 slot left"] or string.format(L["%d slots left"], left), empty = true,
            onClick = Send.Attach, onReceive = Send.Attach }
    end
    s:Items(tiles)
    page.pieces = s:End()
    local price = tonumber(call(GetSendMailPrice)) or 0
    -- Red when it's more than you have, as the game's postage.
    local ink = price > (tonumber(call(GetMoney)) or 0) and Style.INK.BAD or Style.INK.MONEY
    page.postage:SetText(string.format(L["Postage %s"], Win.Parts.Hex(ink) .. DUI.MoneyString(price) .. "|r"))
    Send.PaintFooter(page)
end

-- The subject follows the first item while it's empty or still that item's name, and
-- clears when the item comes off (SendMailFrame_Update's previousItem).
function Send.ItemSubject(page, items)
    local it = items[1]
    local title = it and ((tonumber(it.count) or 1) > 1 and string.format("%s (%d)", it.name, it.count) or it.name) or nil
    local now = page.subject:GetText() or ""
    if title then
        if now == "" or now == S.previousItem then page.subject:SetText(title) end
        S.previousItem = title
    else
        if now ~= "" and now == S.previousItem then page.subject:SetText("") end
        S.previousItem = nil
    end
end

-- Cash on delivery needs an item, and the realm can turn it off (C_Mail.IsCODEnabled).
function Send.CodOn()
    if not (C_Mail and type(C_Mail.IsCODEnabled) == "function") then return true end
    return call(C_Mail.IsCODEnabled) ~= false
end
function Send.CodAllowed(page, hasItem)
    local can = hasItem and Send.CodOn()
    page.cod.off = not can or nil
    if not can and S.cod then S.cod = false end
    Send.PaintCod(page)
end
Send.MAX_COD = 10000      -- gold, the game's MAX_COD_AMOUNT

function Send.PaintFooter(page)
    page = page or Send.page
    if not (page and page.foot) then return end
    page.foot:Set({
        { text = SEND_LABEL or L["Send"], primary = true, off = S.sending == true, onClick = Send.Send },
        { text = L["Clear"], onClick = Send.Clear },
    })
end

function Send.PaintCod(page)
    page = page or Send.page
    if not page then return end
    page.cod.SetOn(S.cod)
    page.goldLabel:SetText(S.cod and ns.Game("COD", L["COD"]) or L["Gold"])
end

function Send.Clear()
    local page = Send.page
    if not page then return end
    for _, box in ipairs({ page.to, page.subject, page.body, page.gold, page.silver, page.copper }) do box:SetText("") end
    S.cod = false
    S.reply, S.previousItem = nil, nil
    for _, it in ipairs(Send.Items()) do ClickSendMailItemButton(it.slot, true) end
    call(SetSendMailMoney, 0)
    call(SetSendMailCOD, 0)
    Send.Say(nil)
    Send.PaintCod(page)
    Send.Chips(page)
    Send.Render(page)
end

-- Subject for a gold-only letter: the client refuses a letter without one, and there's
-- no item name to use.
function Send.GoldSubject(amount)
    if amount <= 0 then return "" end
    local get = C_CurrencyInfo and C_CurrencyInfo.GetCoinText
    return call(get, amount, ", ") or L["Gold"]
end

-- Send: needs a full name and the gold or COD set. An empty subject becomes the first
-- item's name (the game's own rule) or else the gold amount, then the client's SendMail.
function Send.Send()
    local page = Send.page
    if not page or S.sending then return end
    -- One mail command at a time: a letter Okayed in the stranger box may still be on
    -- its way after the box gave the button back.
    if C_Mail and call(C_Mail.IsCommandPending) == true then
        return Send.Say(L["Wait: the mailbox is still busy."], "WARN")
    end
    local to = trim(page.to:GetText())
    -- A name here is first and last; on retail one word, or Name-Realm.
    if DUI.IS_RETAIL then
        if to == "" then return Send.Say(L["Write a name."], "WARN") end
    elseif not to:find("%S+%s+%S+") then
        return Send.Say(L["Write the full name: first and last."], "WARN")
    end
    local amount = copper(page)
    local items = Send.Items()
    if S.cod and (amount == 0 or #items == 0) then
        return Send.Say(L["Cash on delivery needs an item and a price."], "WARN")
    end
    if S.cod and amount > Send.MAX_COD * 10000 then
        return Send.Say(string.format(L["Cash on delivery can be at most %d gold."], Send.MAX_COD), "WARN")
    end
    if S.cod then
        call(SetSendMailMoney, 0)
        SetSendMailCOD(amount)
    else
        call(SetSendMailCOD, 0)
        if SetSendMailMoney(amount) == false then return Send.Say(L["You don't have that much gold."], "WARN") end
    end
    local subject = trim(page.subject:GetText())
    if subject == "" then subject = items[1] and items[1].name or Send.GoldSubject(amount) end
    if subject == "" then return Send.Say(L["Write a subject."], "WARN") end
    -- sending: the button is off. waiting: the letter may still answer, even after the
    -- stranger box has given the button back.
    S.sending, S.waiting, S.to, S.box, S.going = true, true, to, nil, nil
    Send.PaintFooter(page)
    -- The letter being answered, at its current position (the inbox may have changed since).
    local reply = S.reply and ns.Inbox and ns.Inbox.Find(S.reply)
    -- The SendMail hook below hears this call as this page's own. Cleared whatever
    -- happens, or a later letter would be taken for it; an error means nothing went.
    S.calling = true
    local ok = DUI.SafeCall(SendMail, to, subject, page.body:GetText() or "", reply and reply.index or nil)
    S.calling = false
    if not ok then
        S.sending, S.waiting = false, false
        Send.PaintFooter(page)
    end
end

local function sent()
    if not S.waiting then return end
    S.sending, S.waiting, S.box, S.going = false, false, nil, nil
    if DUI.Sound then DUI.Sound.Play("done") end
    Send.Remember(S.to)
    local page = Send.page
    if page then
        -- The whole form empties and the cursor waits in To, as the game's; a reply goes
        -- back to the inbox.
        for _, box in ipairs({ page.to, page.subject, page.body, page.gold, page.silver, page.copper }) do box:SetText("") end
        local reply = S.reply ~= nil
        S.cod, S.reply, S.previousItem = false, nil, nil
        Send.PaintCod(page)
        Send.Chips(page)
        Send.Render(page)
        Send.Say(string.format(L["Sent to %s."], S.to), "GOOD")
        if reply then ns.Window.ShowTab("inbox") elseif page:IsVisible() then page.to:SetFocus() end
    end
end

-- A red error only fails the letter if it's a mail error (GetGameMessageInfo's name
-- starts with ERR_MAIL). Any other one meanwhile (out of range, not enough rage) leaves
-- the send waiting for MAIL_SEND_SUCCESS. The game's own Send button only re-enables
-- on MAIL_FAILED or MAIL_SUCCESS (Blizzard_MailFrame).
function Send.MailError(kind)
    if type(kind) ~= "number" or type(GetGameMessageInfo) ~= "function" then return false end
    local name = call(GetGameMessageInfo, kind)
    return type(name) == "string" and name:find("^ERR_MAIL") ~= nil
end

local function refused()
    if not S.waiting then return end
    S.sending, S.waiting, S.box, S.going = false, false, nil, nil
    Send.PaintFooter()
end

-- A letter to someone outside your friends and guild first asks in the client's
-- "send to a stranger?" box. Its opening is an event; its closing is not. Okay sends
-- the letter from the client's secure side and Cancel sends nothing, and both only
-- hide the box, whose OnHide calls SendMailFrame_EnableSendMailButton to wake the
-- game's own Send button. This page's button wakes too, but Okay's letter still
-- answers later and empties the form then. Every secure box's OnHide makes that call
-- (a trade, a stranger's gold taken in the inbox), so it counts only while the box
-- for this page's letter is up. The box's event is in the game's docs but not yet
-- seen reaching addons: until it has been heard once, the call counts while this
-- page's letter waits for the box.
local function boxOpened()
    S.heard = true
    if S.sending then S.box = "open" end
end

local function boxClosed()
    local mine = S.box == "open" or (not S.heard and S.sending and not S.box)
    if not mine then return end
    S.box = "closed"
    S.sending = false
    -- Okay sends before the box hides, so a mail command pending now is that letter
    -- on its way. None pending: most likely Cancel, which looks the same from here.
    S.going = C_Mail and call(C_Mail.IsCommandPending) == true or nil
    Send.PaintFooter()
end

-- The client closing that letter's box itself: nothing went, nothing will answer.
local function boxCanceled()
    if S.box then refused() end
end

-- Another letter going (another addon's, or the game's own form): a letter of this
-- page's whose box closed with nothing on its way was canceled, so the next
-- MAIL_SEND_SUCCESS or mail error is not its answer.
local function otherLetter()
    if S.calling then S.calling = false; return end
    if S.waiting and not S.sending and not S.going then
        S.waiting, S.box = false, nil
    end
end

-- Building the page

local function label(page, text, y)
    local fs = Style.Text(page, Style.SIZE.small, "LEFT")
    fs:SetPoint("TOPLEFT", page, "TOPLEFT", Send.EDGE, -y - 7)
    Style.InkText(fs, "LABEL")
    fs:SetText(text)
    return fs
end

local function box(page, y, opts)
    local e = W().Input(page, opts or {})
    e:SetPoint("TOPLEFT", page, "TOPLEFT", Send.EDGE + Send.LABEL_W, -y)
    e:SetPoint("TOPRIGHT", page, "TOPRIGHT", -Send.EDGE, -y)
    return e
end

-- The client's suggestions for the typed text, requested the same way as the game's To
-- box (Blizzard_AutoComplete, AUTOCOMPLETE_LIST.MAIL): every character except
-- Battle.net friends, so own characters, friends, guild, group and people met.
Send.SUGGEST = 8
Send.BNET = 8             -- Enum.AutoCompleteEntryFlag.Bnet
function Send.Suggested(text)
    local out = {}
    local get = C_AutoComplete and C_AutoComplete.GetAutoCompleteResults
    if text == "" or type(get) ~= "function" then return out end
    local results = call(get, text, Send.SUGGEST, #text, true, 0xffffffff, Send.BNET)
    for _, r in ipairs(type(results) == "table" and results or {}) do
        local n = type(r) == "table" and r.name
        if type(n) == "string" and not DUI.IsSecret(n) then
            if type(Ambiguate) == "function" then n = call(Ambiguate, n, "mail") or n end
            out[#out + 1] = n
        end
    end
    return out
end

-- Does a name start with the typed text (first or last name)?
local function matches(name, typed)
    if typed == "" then return true end
    name = name:lower()
    if name:sub(1, #typed) == typed then return true end
    for word in name:gmatch("%s(%S+)") do
        if word:sub(1, #typed) == typed then return true end
    end
    return false
end

-- Names for the chips: recent first, then own characters, then the client's
-- suggestions. With text typed, only matches.
function Send.Names(text)
    text = trim(text)
    local typed = text:lower()
    local names, seen = {}, {}
    local function add(n)
        if not seen[n] and matches(n, typed) then names[#names + 1], seen[n] = n, true end
    end
    for _, n in ipairs(Send.Recent()) do add(n) end
    for _, n in ipairs(Send.Alts()) do add(n) end
    -- The game still knows a character removed by hand.
    for _, n in ipairs(Send.Suggested(text)) do
        if not seen[n] and matches(n, typed) and not characterNamed(n, DUI.Alts.Forgotten) then add(n) end
    end
    return names
end

-- Name chips under To, filtered by the typed text: new ones fade in, ones that stay
-- glide to their new spot. Measured at the window's target width (Send is narrower
-- than the inbox it often opens from).
function Send.Chips(page)
    page = page or Send.page
    if not page then return end
    local Motion = DUI.Motion
    local was = {}
    for _, b in ipairs(page.chips) do
        if b:IsShown() then was[b.name] = b.x end
        b:Hide()
    end
    local x = Send.EDGE + Send.LABEL_W
    local room = (page.win and page.win:GetWidth() or 0) + Win.GoalGrowth(page) - Send.EDGE   -- the page spans the window
    if room <= x then room = ns.Window.SEND_W - Send.EDGE end
    page.first = nil
    for i, n in ipairs(Send.Names(page.to:GetText())) do
        local b = page.chips[i]
        if not b then
            b = W().Chip(page, n)
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            b:SetScript("OnClick", function(self, button)
                if button == "RightButton" then return Send.NameMenu(self, self.name) end
                Send.Pick(self.name)
            end)
            b:HookScript("OnEnter", function(self)
                if Send.Removable(self.name) and not DUI.Pad.On() then
                    W().Tooltip(self, self.name, L["Right-click to remove"])
                end
            end)
            b:HookScript("OnLeave", function() W().HideTooltip() end)
            page.chips[i] = b
        end
        b.name, b.mailName = n, n
        b.text:SetText(n)
        b.FitWidth()
        if x + b:GetWidth() > room then b:Hide(); break end   -- a new chip starts shown
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", page, "TOPLEFT", x, -page.chipsY)
        b.x = x
        b:Show()
        if was[n] == nil then Motion.Fade(b, 0, 1, Motion.FAST)
        elseif was[n] ~= x then Motion.Glide(b, was[n] - x, 0, Motion.FAST) end
        page.first = page.first or n
        x = x + b:GetWidth() + W().CHIP_GAP
    end
end

-- A name chip (or Tab on the first) fills To.
function Send.Pick(name)
    local page = Send.page
    if not (page and name) then return end
    page.to:SetText(name)
    page.to:SetCursorPosition(#name)
    Send.Chips(page)
end

function Send.Build(page)
    Send.page = page
    local y = 14
    label(page, ns.Game("MAIL_TO_LABEL", L["To"]), y)
    page.chips = {}
    page.to = box(page, y, { hint = DUI.IS_RETAIL and ns.Game("NAME", L["Name"]) or L["First and last name"], maxLetters = 77,
        onChange = function(_, user) if user then Send.Chips(page) end end })
    y = y + Send.ROW
    page.chipsY = y
    y = y + W().CHIP_HEIGHT + 10
    label(page, ns.Game("MAIL_SUBJECT_LABEL", L["Subject"]), y)
    page.subject = box(page, y, { hint = L["Subject"], maxLetters = 64 })
    y = y + Send.ROW
    -- The letter: multi-line (Enter adds a line), in the shared text area. Its background
    -- extends 6 px past the area, so the area is inset 6 px to line up with the boxes
    -- above.
    label(page, L["Letter"], y)
    local letter = W().TextArea(page, { hint = L["Write a letter..."], maxLetters = 500, step = 32, outline = true })
    letter:SetPoint("TOPLEFT", page, "TOPLEFT", Send.EDGE + Send.LABEL_W + 6, -y - 6)
    letter:SetPoint("TOPRIGHT", page, "TOPRIGHT", -Send.EDGE - 6, -y - 6)
    letter:SetHeight(Send.LETTER_H - 12)
    letter:SetScript("OnSizeChanged", function(_, w) if type(w) == "number" and w > 0 then letter.edit:SetWidth(w) end end)
    page.letter, page.body = letter, letter.edit
    y = y + Send.LETTER_H + (Send.ROW - W().INPUT_H) + 4
    page.goldLabel = label(page, L["Gold"], y)
    local coins = W().Coins(page)
    coins:SetPoint("TOPLEFT", page, "TOPLEFT", Send.EDGE + Send.LABEL_W, -y)
    page.gold, page.silver, page.copper = coins.gold, coins.silver, coins.copper
    page.coins = coins
    -- Gold picked up from the bags' money goes into the boxes (SendMailMoneyButton_OnClick).
    for _, e in ipairs({ coins.gold, coins.silver, coins.copper }) do
        e:HookScript("OnMouseUp", function()
            local held = tonumber(call(GetCursorMoney)) or 0
            if held <= 0 then return end
            coins.Set(coins.Copper() + held)
            call(DropCursorMoney)
        end)
    end
    page.cod = W().Switch(page)
    page.cod:SetPoint("TOPRIGHT", page, "TOPRIGHT", -Send.EDGE, -y - 5)
    page.cod:SetScript("OnClick", function(self)
        if self.off then return end
        S.cod = not S.cod
        Send.PaintCod(page)
    end)
    -- Turned off by the realm: say so, as the game's COD button does.
    page.cod:SetScript("OnEnter", function(self)
        if not Send.CodOn() then W().Tooltip(self, ns.Game("COD_DISABLED", L["Cash on delivery is turned off."])) end
    end)
    page.cod:SetScript("OnLeave", function() W().HideTooltip() end)
    local codLabel = Style.Text(page, Style.SIZE.small, "RIGHT")
    codLabel:SetPoint("RIGHT", page.cod, "LEFT", -8, 0)
    Style.InkText(codLabel, "LABEL")
    codLabel:SetText(ns.Game("CASH_ON_DELIVERY", L["Cash on delivery"]))
    y = y + Send.ROW + 6
    page.itemsLabel = label(page, L["Items"], y - 7)
    page.postage = Style.Text(page, Style.SIZE.small, "RIGHT")
    page.postage:SetPoint("TOPRIGHT", page, "TOPRIGHT", -Send.EDGE, -y)
    Style.InkText(page.postage, "LABEL")
    y = y + 20
    page.stack = Win.Parts.Stack(page, { top = y, bottom = Send.FOOT + 18 })
    -- Plugins (DaylightUI.API): the items about to be sent, by the game's send slot.
    Win.Parts.ForPlugins(page.stack, "senditem", function(d)
        if not d.slot then return nil end
        return d.slot, { slot = d.slot, id = d.itemID }
    end, function() Send.Render(page) end)
    page.said = Style.Text(page, Style.SIZE.small, "LEFT")
    page.said:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", Send.EDGE, Send.FOOT)
    page.said:Hide()
    page.foot = Win.Parts.Footer(page)
    Send.Keys(page)
    -- An item dropped anywhere on the form, or clicked onto it or the letter, is attached
    -- (SendMailFrame's OnMouseUp and its letter's). The page itself takes no mouse, so
    -- the window's own frame hears it, and the window stays draggable.
    local function drop()
        if page:IsVisible() and call(GetCursorInfo) == "item" then Send.Attach() end
    end
    local win = ns.Window.frame
    if win then
        win:HookScript("OnReceiveDrag", drop)
        win:HookScript("OnMouseUp", drop)
    end
    page.body:HookScript("OnMouseUp", drop)
    -- Tell the game the Send tab is showing (right-clicking bag items then attaches them).
    page:SetScript("OnShow", function() call(SetSendMailShowing, true) end)
    page:SetScript("OnHide", function() call(SetSendMailShowing, false) end)
    DUI.On("PadChanged", function() if page:IsVisible() then Send.Render(page) end end)
    DUI.On("CharacterForgotten", function() if page:IsVisible() then Send.Chips(page) end end)
    DUI.RegisterEvent("MAIL_SEND_INFO_UPDATE", function() if page:IsVisible() then Send.Render(page) end end)
    DUI.RegisterEvent("MAIL_SEND_SUCCESS", sent)
    DUI.RegisterEvent("MAIL_FAILED", refused)
    -- A send the client never answered ends with the mailbox, or Send would stay off until /reload.
    DUI.RegisterEvent("MAIL_CLOSED", refused)
    -- The stranger box (see boxClosed): a post-hook, it runs after the game's code.
    DUI.RegisterEvent("SECURE_TRANSFER_CONFIRM_SEND_MAIL", boxOpened)
    if type(_G.SendMailFrame_EnableSendMailButton) == "function" then
        hooksecurefunc("SendMailFrame_EnableSendMailButton", boxClosed)
    end
    DUI.RegisterEvent("SECURE_TRANSFER_CANCEL", boxCanceled)
    if type(SendMail) == "function" then hooksecurefunc("SendMail", otherLetter) end
    DUI.RegisterEvent("UI_ERROR_MESSAGE", function(_, kind, msg)
        if S.waiting and Send.MailError(kind) then refused(); if type(msg) == "string" then Send.Say(msg, "WARN") end end
    end)
end

-- The game's reply prefix ("RE:"), put in front once (OpenMailReplyMixin:Reply).
function Send.ReplySubject(subject)
    local prefix = (type(MAIL_REPLY_PREFIX) == "string" and MAIL_REPLY_PREFIX ~= "" and MAIL_REPLY_PREFIX or "RE:") .. " "
    subject = subject or ""
    if subject:sub(1, #prefix) == prefix then return subject end
    return prefix .. subject
end

-- On show: a reply from the inbox fills To and the subject, and the cursor goes to the letter.
function Send.Fill(page)
    local r = ns.Window.replyTo
    if r then
        ns.Window.replyTo = nil
        page.to:SetText(r.name or "")
        page.subject:SetText(Send.ReplySubject(r.subject))
        S.reply = r.id
    end
    Send.Say(nil)
    Send.Chips(page)
    Send.PaintCod(page)
    Send.Render(page)
    if r then page.body:SetFocus() end
end

-- Keys, as the game's form: Tab goes round To, Subject, the letter and the coins
-- (Shift-Tab back, EditBox_HandleTabbing over SEND_MAIL_TAB_LIST); Enter moves from
-- To to the subject and from the subject to the letter. Names complete in a list
-- under To, as the game's AutoComplete box (Up and Down pick, Tab or Enter fill).
function Send.Keys(page)
    local order = { page.to, page.subject, page.body, page.gold, page.silver, page.copper }
    for i, e in ipairs(order) do
        e:SetScript("OnTabPressed", function(self)
            if self == page.to and not (page.complete and page.complete:IsOpen()) then
                local typed = trim(self:GetText())
                -- A name typed in full stays, even with a longer one before it.
                local whole = false
                for _, n in ipairs(Send.Names(typed)) do whole = whole or n:lower() == typed:lower() end
                if page.first and typed ~= "" and not whole then Send.Pick(page.first) end
            end
            local back = type(IsShiftKeyDown) == "function" and IsShiftKeyDown()
            order[back and ((i - 2) % #order + 1) or (i % #order + 1)]:SetFocus()
        end)
    end
    page.to:SetScript("OnEnterPressed", function() page.subject:SetFocus() end)
    page.subject:SetScript("OnEnterPressed", function() page.body:SetFocus() end)
    page.complete = W().Complete(page.to, function(text)
        local out = {}
        for _, n in ipairs(Send.Names(text)) do
            out[#out + 1] = { insert = n, from = 1, to = #text, label = n,
                onRight = Send.Removable(n) and function() Send.NameMenu(page.to, n) end or nil }
        end
        return out
    end)
end

function Send.Pieces()
    local page = Send.page
    return page and page.pieces or {}
end
