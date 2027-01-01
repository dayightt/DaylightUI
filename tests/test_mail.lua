local stub = require("stub")
local MW = require("mailworld")
local function DUI_money(c) return DaylightUI.MoneyString(math.abs(c)) end

-- The mailbox window follows the game's MailFrame. Closing it calls CloseMail
-- so the client knows the mailbox is shut and the next one still opens.

local LETTERS = {
    { sender = "Alliance Auction House", subject = "Auction successful: Heavy Leather (20)", money = 48500,
      invoice = { type = "seller", item = "Heavy Leather", player = "Ysella Brightwind", bid = 51000, deposit = 50, cut = 2550, count = 20 } },
    { sender = "Brannoc Ironhide", subject = "Ore money", money = 15000 },
    { sender = "Thaxton Ashby", subject = "Hello" },
}

local function load(spec)
    spec = spec or {}
    spec.letters = spec.letters or LETTERS
    if spec.enabled == false then
        spec.db = { profileData = { ["DPS/Tank"] = { modules = { Mailbox = { enabled = false } } } } }
    end
    stub.Load({ before = MW.world(spec) })
    return stub.mail
end

local function frame(n)
    for _ = 1, n or 1 do
        stub.RunTimers()
        DaylightUI.Win.Followers.Tick()
        local d = DaylightUI.Win.Feel.Driver()
        if d then stub.RunOnUpdate(d, 1 / 30) end
        local m = DaylightUI.Motion.Driver()
        if m then stub.RunOnUpdate(m, 1 / 30) end
    end
end

-- Other addons meet the mailbox at the game's own window. TradeSkillMaster
-- (Core/UI/MailingUI/Core.lua) puts its own OnHide on MailFrame, hides it and
-- opens its window; the mailbox stays open because the game's OnHide is gone.

T.test("mail: the game's mailbox really opens, so an addon hooking its OnShow hears it", function()
    load()
    local heard = 0
    MailFrame:HookScript("OnShow", function() heard = heard + 1 end)
    T.eq(MailFrame:GetParent(), DaylightUI.Win.Followers.aside)
    MW.Open()
    frame(2)
    T.eq(heard, 1)
end)

T.test("mail: an addon hiding the game's mailbox with its own OnHide keeps the mailbox open", function()
    local ns = load()
    MW.Open()
    frame(2)
    MailFrame:SetScript("OnHide", function() end)
    HideUIPanel(MailFrame)
    frame(40)
    T.eq(ns.Window.frame:IsShown(), false, "ours stepped aside")
    T.eq(#MW.Calls("CloseMail"), 0, "the other addon's window still has the mailbox")
    T.eq(MW.IsOpen(), true)
end)

T.test("mail: the game's own OnHide still tells the client once ours closes", function()
    local ns = load()
    MW.Open()
    frame(2)
    ns.Window.Close()
    frame(40)
    T.falsy(MW.IsOpen())
    T.eq(MailFrame:IsShown(), false)
end)

T.test("mail: an addon sending the game's mailbox off screen gets it to itself, the mailbox stays open", function()
    local ns = load()
    MW.Open()
    frame(2)
    T.eq(ns.Window.frame:IsShown(), true)
    MailFrame:ClearAllPoints()
    MailFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 100000, 100000)
    frame(40)
    T.eq(ns.Window.frame:IsShown(), false, "ours stepped aside")
    T.eq(#MW.Calls("CloseMail"), 0)
    T.eq(MailFrame:IsShown(), true)
end)

T.test("mail: a mailbox opens ours in place of the game's, on the inbox, with the letters and gold waiting", function()
    local ns = load()
    T.truthy(DaylightUI.mailOwnWindow)
    MW.Open()
    frame(20)
    local f = ns.Window.frame
    T.truthy(DaylightUI.Win.IsOpen(f), "ours is open")
    T.eq(MailFrame:GetParent(), DaylightUI.Win.Followers.aside, "the game's is held aside, out of sight")
    T.isnil(stub.ClipAncestor(MailFrame), "never under a clipping frame")
    T.eq(MailFrame:IsVisible(), true)
    frame(40)
    local p, rel, _, x, y = f:GetPoint(1)
    T.eq(p, "TOPLEFT"); T.eq(rel, UIParent); T.eq(x, 16 / f:GetScale()); T.eq(y, -116 / f:GetScale())
    T.eq(f.current, "inbox")
    local sub = stub.Text(f.sub)
    T.truthy(sub:find("3", 1, true) and sub:find("letters", 1, true), sub)
    T.truthy(sub:find("6", 1, true), "the gold to collect: " .. sub)
end)

-- Pages are made the first time they're shown, not at login.
T.test("mail: pages are built on first show; events before that do nothing; first open in a fight works", function()
    local ns = load()
    local f = ns.Window.frame
    for _, id in ipairs(ns.Window.PAGES) do T.isnil(f.pages[id], id .. " not built at login") end
    for _, e in ipairs({ "MAIL_INBOX_UPDATE", "MAIL_SUCCESS", "MAIL_FAILED", "MAIL_SEND_INFO_UPDATE", "MAIL_SEND_SUCCESS",
        "MAIL_CLOSED", "MODIFIER_STATE_CHANGED", "UI_ERROR_MESSAGE", "SECURE_TRANSFER_CANCEL" }) do
        stub.FireEvent(e)
    end
    DaylightUI.Fire("MailLedger")
    frame(5)
    for _, id in ipairs(ns.Window.PAGES) do T.isnil(f.pages[id], id .. " still not built") end
    stub.EnterCombat()
    MW.Open()
    frame(20)
    T.truthy(DaylightUI.Win.IsOpen(f), "opens in a fight")
    T.truthy(f.pages.inbox and f.pages.inbox:IsShown(), "the inbox built on open")
    T.isnil(f.pages.send, "Send waits for its tab")
    T.isnil(f.pages.ledger, "the ledger waits for its tab")
    T.eq(#ns.Inbox.list.stack.used > 0, true, "letters listed")
    stub.Key(function() ns.Window.ShowTab("send") end)
    frame(20)
    T.truthy(f.pages.send and f.pages.send:IsShown(), "Send built on its tab")
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("mail: closing ours tells the client, so the next mailbox clicks", function()
    local ns = load()
    MW.Open()
    frame(20)
    ns.Window.Close()
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(ns.Window.frame))
    T.falsy(MW.IsOpen(), "CloseMail was said")
    T.truthy(MW.Open(), "a mailbox clicks again")
    frame(20)
    T.truthy(DaylightUI.Win.IsOpen(ns.Window.frame), "and ours opens again")
end)

T.test("mail: the game's labels lose their colon, ASCII or full-width, and nothing else", function()
    local ns = load()
    local function game(text)
        _G.DUI_TEST_LABEL = text
        local got = ns.Game("DUI_TEST_LABEL", "fallback")
        _G.DUI_TEST_LABEL = nil
        return got
    end
    T.eq(game("Subject:"), "Subject")
    T.eq(game("Objet : "), "Objet")
    T.eq(game("Send Mail"), "Send Mail")
    T.eq(game(nil), "fallback")
    T.eq(game("收件人："), "收件人")
    T.eq(game("主題： "), "主題")
    -- These end in a byte that is also part of the full-width colon.
    T.eq(game("價格"), "價格")
    T.eq(game("Письмом"), "Письмом")
end)

T.test("mail: walking away closes ours", function()
    local ns = load()
    MW.Open()
    frame(20)
    MW.Leave()
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(ns.Window.frame))
    T.truthy(MW.Open())
end)

T.test("mail: the tabs show their pages; Send is narrower", function()
    local ns = load()
    MW.Open()
    frame(20)
    local f = ns.Window.frame
    ns.Window.ShowTab("send")
    frame(20)
    T.eq(f.current, "send")
    T.near(f:GetWidth(), ns.Window.SEND_W, 1)
    ns.Window.ShowTab("ledger")
    frame(20)
    T.near(f:GetWidth(), ns.Window.LEDGER_W, 1)
end)

T.test("mail: switched off, the game's mailbox is the game's and the ledger still counts", function()
    local ns = load({ enabled = false, money = 0 })
    T.falsy(DaylightUI.mailOwnWindow)
    T.isnil(ns.Window.frame)
    MW.Open()
    T.truthy(MailFrame:IsVisible(), "the game's own window")
    TakeInboxMoney(2)
    MW.Settle()
    T.eq(ns.Ledger.Range("session").kinds.players, 15000)
end)

T.test("mail: the header's swap button hands over to the game's mailbox and it stays picked", function()
    local ns = load()
    MW.Open()
    frame(20)
    local f = ns.Window.frame
    T.truthy(DaylightUI.Win.IsOpen(f))
    T.truthy(f.swap and f.swap:IsShown(), "the swap button sits in the header")
    f.swap:Click()
    frame(10)
    T.eq(DaylightUI:Get("Mailbox", "enabled"), false, "the pick is saved")
    T.eq(DaylightUI.mailOwnWindow, false)
    T.falsy(DaylightUI.Win.IsOpen(f), "ours steps aside")
    T.eq(MailFrame:GetParent(), UIParent, "the game's mailbox is back")
    T.truthy(MailFrame:IsVisible(), "and shows")
    T.truthy(MW.IsOpen(), "the same mailbox visit goes on")
    T.truthy(ns.Window.swap.link:IsShown(), "with its way back")
    T.falsy(ns.Window.Covers(), "the skins may dress it")
    MW.Leave()
    frame(10)
    T.eq(MailFrame:GetParent(), UIParent, "never parked while it's the pick")
    T.eq(OpenMailFrame:GetParent(), UIParent, "nor the letter")
    T.truthy(MW.Open())
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(f), "the next mailbox opens in the game's window")
    T.truthy(MailFrame:IsVisible())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("mail: the game's mailbox's button switches back to Daylight UI's, no reload", function()
    local ns = load({ enabled = false })
    MW.Open()
    frame(5)
    T.isnil(ns.Window.frame, "nothing built while the game's is picked")
    OpenMailFrame:Show()
    local b = ns.Window.swap.link
    T.truthy(b and b:IsShown(), "the game's mailbox has the switch")
    T.eq(b:GetParent(), MailFrame, "it rides on the game's window")
    b:Click()
    frame(20)
    T.eq(DaylightUI:Get("Mailbox", "enabled"), true, "the pick is saved")
    local f = ns.Window.frame
    T.truthy(f and DaylightUI.Win.IsOpen(f), "ours takes over the open mailbox")
    T.eq(f.current, "inbox")
    T.eq(MailFrame:GetParent(), DaylightUI.Win.Followers.aside, "the game's frame is held aside")
    T.falsy(OpenMailFrame:IsShown(), "the open letter closes: letters show on the inbox page")
    T.eq(OpenMailFrame:GetParent(), DaylightUI.Win.Followers.hidden)
    T.truthy(MW.IsOpen(), "the same mailbox visit goes on")
    T.falsy(b:IsShown(), "the button is gone with the game's look")
    T.truthy(ns.Window.Covers())
    T.truthy(ns.Window.Covers("letter"))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("mail: a new letter while open updates the header", function()
    local ns = load()
    MW.Open()
    frame(20)
    MW.Arrive({ sender = "Mira Dawnsong", subject = "Thanks", money = 700 })
    MW.Deliver()
    frame(2)
    T.truthy(stub.Text(ns.Window.frame.sub):find("4", 1, true))
end)

-- ---------------------------------------------------------------------
-- The Inbox page
-- ---------------------------------------------------------------------

local function lines(ns)
    local out = {}
    for _, b in ipairs(ns.Inbox.list.stack.used) do
        if b:IsShown() and b.lineSpec then out[#out + 1] = b end
    end
    return out
end

local function button(ns, label)
    for _, foot in ipairs({ ns.Inbox.list.foot, ns.Inbox.letter.foot }) do
        for _, b in ipairs(foot.buttons) do
            if b:IsShown() and stub.Text(b.text):find(label, 1, true) then return b end
        end
    end
end
local function press(ns, label)
    local b = button(ns, label)
    assert(b, "no footer button " .. label)
    if not b.spec.off then b.spec.onClick(b) end
end
local function settle()
    for _ = 1, 30 do
        MW.Settle()
        frame(2)
        if MW.Waiting() == 0 then frame(2); if MW.Waiting() == 0 then return end end
    end
end

T.test("inbox: every letter a line: subject, who, the gold, a COD, the items, and the days under it", function()
    local ns = load({ letters = {
        LETTERS[1], LETTERS[2],
        { sender = "Ysella Brightwind", subject = "Runecloth", cod = 60000, days = 2, items = { { name = "Runecloth", itemID = 14047, count = 20 } } },
    } })
    MW.Open()
    frame(20)
    local ls = lines(ns)
    T.eq(#ls, 3)
    T.eq(stub.Text(ls[1].name), "Heavy Leather (20)", "the item, without the subject every house letter shares")
    T.eq(stub.Text(ls[1].sub), "Sold", "what happened to it instead of the house's name")
    T.eq(stub.Text(ls[2].sub), "Brannoc Ironhide")
    T.eq(stub.Text(ls[3].value), "COD")
    T.eq(stub.Text(ls[3].subValue), "2 days", "days left under the value, never cut off by the sender")
    T.truthy(ls[3].subValue:IsShown())
end)

T.test("inbox: the house's letters show the item and what happened to it", function()
    local ns = load({ letters = {
        { sender = "Horde Auction House", canReply = false, subject = "Auction expired: Dervish Belt of the Eagle", items = { { name = "Dervish Belt of the Eagle", itemID = 10032 } } },
        { sender = "Horde Auction House", canReply = false, subject = "Auction won: Pincer Bite", items = { { name = "Pincer Bite", itemID = 15409 } } },
        { sender = "Horde Auction House", canReply = false, subject = "Auction canceled: Linen Cloth (5)", items = { { name = "Linen Cloth", itemID = 2589, count = 5 } } },
        { sender = "Ysella Brightwind", subject = "Auction successful: my old boots" },
    } })
    MW.Open()
    frame(20)
    local ls = lines(ns)
    T.eq(stub.Text(ls[1].name), "Dervish Belt of the Eagle"); T.eq(stub.Text(ls[1].sub), "Expired")
    T.eq(stub.Text(ls[2].name), "Pincer Bite"); T.eq(stub.Text(ls[2].sub), "Won")
    T.eq(stub.Text(ls[3].name), "Linen Cloth (5)"); T.eq(stub.Text(ls[3].sub), "Canceled")
    T.eq(stub.Text(ls[4].name), "Auction successful: my old boots", "a player's letter keeps its subject")
    T.eq(stub.Text(ls[4].sub), "Ysella Brightwind")
    T.eq(ns.Inbox.AuctionSubject("Auction successful: Strange Dust"), "Strange Dust")
    T.eq(ns.Inbox.AuctionSubject("Hello"), nil)
end)

-- koKR gives sold and won the same subject: the invoice tells them apart.
T.test("inbox: a language with one subject for sold and won goes by the invoice", function()
    local sold, won = _G.AUCTION_SOLD_MAIL_SUBJECT, _G.AUCTION_WON_MAIL_SUBJECT
    _G.AUCTION_SOLD_MAIL_SUBJECT, _G.AUCTION_WON_MAIL_SUBJECT = "Auction closed: %s", "Auction closed: %s"
    local ok, err = pcall(function()
        local ns = load({ letters = {
            { sender = "Horde Auction House", subject = "Auction closed: Pincer Bite", items = { { name = "Pincer Bite", itemID = 15409 } },
              invoice = { type = "buyer", item = "Pincer Bite", player = "Ysella Brightwind", bid = 3000, count = 1 } },
            { sender = "Horde Auction House", subject = "Auction closed: Strange Dust", money = 2500,
              invoice = { type = "seller", item = "Strange Dust", player = "Brannoc Ironhide", bid = 2600, deposit = 10, cut = 110, count = 1 } },
        } })
        MW.Open()
        frame(20)
        local ls = lines(ns)
        T.eq(stub.Text(ls[1].name), "Pincer Bite"); T.eq(stub.Text(ls[1].sub), "Won")
        T.eq(stub.Text(ls[2].name), "Strange Dust"); T.eq(stub.Text(ls[2].sub), "Sold")
    end)
    _G.AUCTION_SOLD_MAIL_SUBJECT, _G.AUCTION_WON_MAIL_SUBJECT = sold, won
    if not ok then error(err, 0) end
end)

T.test("inbox: search and the chips narrow the list; an empty one says so", function()
    local ns = load()
    MW.Open()
    frame(20)
    ns.Inbox.Search("brannoc")
    T.eq(#lines(ns), 1)
    ns.Inbox.Search("")
    ns.Inbox.Filter("gold")
    T.eq(#lines(ns), 2, "the two letters with gold")
    ns.Inbox.Filter("players")
    T.eq(#lines(ns), 2, "the two you can answer")
    ns.Inbox.Search("nobody")
    T.eq(#lines(ns), 0)
    T.truthy(ns.Inbox.list.note:IsShown())
    T.eq(stub.Text(ns.Inbox.list.note), "No letters match.")
end)

for _, game in ipairs({ "forever", "retail" }) do
    T.test("inbox: search finds an item anywhere in a letter (" .. game .. ")", function()
        local ns = load({ game = game == "retail" and game or nil, letters = {
            { sender = "Senia Sunfall", subject = "Shadowgem (5)", canReply = true, items = {
                { name = "Shadowgem", itemID = 1210, count = 5 }, { name = "Bronze Bar", itemID = 2841, count = 4 },
                { name = "Wool Cloth", itemID = 2592, count = 20 } } },
            { sender = "Senia Sunfall", subject = "Hello", canReply = true, items = { { name = "Malachite", itemID = 774, count = 7 } } },
        } })
        MW.Open()
        frame(20)
        ns.Inbox.Search("wool")
        T.eq(#lines(ns), 1, "the letter with the wool in its third slot")
        ns.Inbox.Search("malachite")
        T.eq(#lines(ns), 1)
    end)
end

T.test("inbox: a sale letter picked reads as a receipt; Take takes its gold", function()
    local ns = load({ money = 0 })
    MW.Open()
    frame(20)
    lines(ns)[1].lineSpec.onClick()
    frame(5)
    local text = {}
    for _, b in ipairs(ns.Inbox.letter.stack.used) do if b:IsShown() and b.text and not b.lineSpec then text[#text + 1] = stub.Text(b.text) end end
    local all = table.concat(text, "\n")
    T.truthy(all:find("Sold for", 1, true) and all:find("You keep", 1, true), all)
    T.truthy(all:find("Bought by", 1, true) and all:find("Ysella Brightwind", 1, true), "who bought it: " .. all)
    press(ns, "Take")
    settle()
    T.eq(GetMoney(), 48500)
    T.eq(ns.Ledger.Range("session").kinds.sales, 51000, "the ledger counts it")
end)

T.test("inbox: Collect all takes every letter's gold and items, skips cash on delivery", function()
    local ns = load({ money = 0, letters = {
        LETTERS[1], LETTERS[2],
        { sender = "Ysella Brightwind", subject = "Runecloth", cod = 60000, items = { { name = "Runecloth", itemID = 14047, count = 20 } } },
        { sender = "Alliance Auction House", subject = "Auction won: Linen Cloth (20)", items = { { name = "Linen Cloth", itemID = 2589, count = 20 } },
          invoice = { type = "buyer", item = "Linen Cloth", bid = 200, count = 20 } },
    } })
    MW.Open()
    frame(20)
    press(ns, "Collect all")
    settle()
    T.eq(GetMoney(), 48500 + 15000)
    T.eq(#MW.Bags(), 1, "the won cloth, not the COD runecloth")
    T.eq(MW.Bags()[1].name, "Linen Cloth")
    T.falsy(ns.Inbox.state.collecting, "done")
    T.eq(#MW.Calls("Refused"), 0, "never two commands at once")
end)

-- Collect all used to stop midway. Emptied auction letters are deleted and the
-- rest move up, so a letter with the same subject landed on a spot already tried.
T.test("inbox: Collect all empties a run of same-named auction letters in one press", function()
    local sale = function()
        return { sender = "Alliance Auction House", subject = "Auction successful: Light Leather (5)", money = 1000,
            invoice = { type = "seller", item = "Light Leather", bid = 1100, deposit = 5, cut = 105, count = 5 } }
    end
    local ns = load({ money = 0, letters = {
        sale(), sale(), sale(), sale(),
        { sender = "Brannoc Ironhide", subject = "Ore", body = "Here you go", money = 500,
          items = { { name = "Mithril Ore", itemID = 3858, count = 20 }, { name = "Iron Ore", itemID = 2772, count = 20 } } },
    } })
    MW.Open()
    frame(20)
    press(ns, "Collect all")
    settle()
    T.eq(GetMoney(), 4500, "every letter's gold")
    T.eq(#MW.Bags(), 2, "and both ores")
    T.eq(#MW.Inbox(), 1, "the sales gone, the letter with text kept")
    T.falsy(ns.Inbox.state.collecting, "done")
    T.eq(#MW.Calls("Refused"), 0, "never two commands at once")
end)

T.test("inbox: with full bags Collect all still takes the gold, then says the bags are full", function()
    local ns = load({ money = 0, bagFree = 0, letters = {
        { sender = "Brannoc Ironhide", subject = "Ore", money = 300, items = { { name = "Mithril Ore", itemID = 3858, count = 20 } } },
        { sender = "Alliance Auction House", subject = "Auction successful: Light Leather (5)", money = 1000,
          invoice = { type = "seller", item = "Light Leather", bid = 1100, deposit = 5, cut = 105, count = 5 } },
    } })
    MW.Open()
    frame(20)
    press(ns, "Collect all")
    settle()
    T.eq(GetMoney(), 1300, "every letter's gold")
    T.eq(#MW.Calls("TakeInboxItem"), 0, "no item tried: no room")
    T.falsy(ns.Inbox.state.collecting, "done")
    T.truthy(ns.Inbox.letter.full:IsShown(), "Your bags are full.")
end)

T.test("inbox: full bags stop Collect all and say so", function()
    local ns = load({ bagFree = 1, letters = {
        { sender = "Alliance Auction House", subject = "Auction canceled: Linen Cloth (20)", items = { { name = "Linen Cloth", itemID = 2589, count = 20 } } },
        { sender = "Brannoc Ironhide", subject = "Ore", items = { { name = "Mithril Ore", itemID = 3858, count = 20 } } },
    } })
    MW.Open()
    frame(20)
    press(ns, "Collect all")
    settle()
    T.falsy(ns.Inbox.state.collecting)
    T.truthy(ns.Inbox.letter.full:IsShown(), "Your bags are full.")
    T.eq(#MW.Calls("TakeInboxItem"), 1, "the one that fit, then stopped")
    T.eq(#MW.Bags(), 1)
end)

T.test("inbox: a COD letter's Take says the price and pays only on a second click", function()
    local ns = load({ money = 100000, letters = {
        { sender = "Ysella Brightwind", subject = "Runecloth", cod = 60000, items = { { name = "Runecloth", itemID = 14047, count = 20 } } } } })
    MW.Open()
    frame(20)
    lines(ns)[1].lineSpec.onClick()
    frame(2)
    T.truthy(button(ns, "Pay"), "Take says the price")
    press(ns, "Pay")
    settle()
    T.eq(GetMoney(), 100000, "not yet")
    press(ns, "Click again")
    settle()
    T.eq(GetMoney(), 40000)
end)

T.test("inbox: deleting a letter that still holds something asks twice; Reply opens Send to its writer", function()
    local ns = load()
    MW.Open()
    frame(20)
    lines(ns)[2].lineSpec.onClick()
    frame(2)
    press(ns, "Reply")
    frame(10)
    T.eq(ns.Window.frame.current, "send")
    T.eq(ns.Send.page.to:GetText(), "Brannoc Ironhide")
    T.eq(ns.Send.page.subject:GetText(), "RE: Ore money", "the game's reply prefix")
    ns.Window.ShowTab("inbox")
    frame(10)
    local heard = {}
    _G.PlaySoundFile = function(file) heard[file] = (heard[file] or 0) + 1 end
    lines(ns)[1].lineSpec.onClick()   -- the sale letter: the client lets it go (InboxItemCanDelete)
    T.eq(heard[DaylightUI.Sound.FILES.open], 1, "a letter opens")
    frame(2)
    press(ns, "Delete")
    settle()
    T.eq(#MW.Calls("DeleteInboxItem"), 0, "the first click only asks")
    press(ns, "Click again")
    settle()
    T.eq(#MW.Calls("DeleteInboxItem"), 1)
    _G.PlaySoundFile = nil
    T.eq(heard[DaylightUI.Sound.FILES.close], 1, "and closes when it goes")
end)

-- The game's OpenMail_Delete: a letter the client won't delete (a player's,
-- still holding gold or items) is sent back instead, the button says Return.
T.test("inbox: a player's letter with gold can't be deleted: the button returns it", function()
    local ns = load()
    MW.Open()
    frame(20)
    lines(ns)[2].lineSpec.onClick()   -- Brannoc's ore money
    frame(2)
    local foot = ns.Inbox.letter.foot.buttons
    T.eq(stub.Text(foot[#foot].text), MAIL_RETURN or "Return")
    foot[#foot].spec.onClick(foot[#foot])
    settle()
    T.eq(#MW.Calls("DeleteInboxItem"), 0)
    T.eq(MW.Calls("ReturnInboxItem")[1][1], 2)
end)

-- The client's answer missing (or erroring): Delete stays Delete, with its
-- second click, never a quiet Return of every letter.
T.test("inbox: with no answer from InboxItemCanDelete, Delete stays Delete", function()
    local ns = load()
    MW.Open()
    frame(20)
    local had = _G.InboxItemCanDelete
    _G.InboxItemCanDelete = function() error("gone") end
    lines(ns)[3].lineSpec.onClick()   -- Thaxton's hello
    frame(2)
    local foot = ns.Inbox.letter.foot.buttons
    T.eq(stub.Text(foot[#foot].text), "Delete")
    _G.InboxItemCanDelete = nil
    ns.Inbox.Render()
    T.eq(stub.Text(foot[#foot].text), "Delete")
    _G.InboxItemCanDelete = had
end)

-- Letters move: a new one comes in on top, an emptied one goes. The picked
-- letter and a Delete's second click stay with the same letter.
T.test("inbox: the picked letter and Delete's second click follow the letter when the others move", function()
    local ns = load()
    MW.Open()
    frame(20)
    lines(ns)[1].lineSpec.onClick()   -- the sale letter
    frame(2)
    press(ns, "Delete")
    MW.Arrive({ sender = "Mira Dawnsong", subject = "Thanks", money = 700 })
    MW.Deliver()
    frame(2)
    local head = ns.Inbox.letter.stack.used[1]
    T.eq(stub.Text(head.name), "Auction successful: Heavy Leather (20)", "the same letter still shows")
    T.truthy(lines(ns)[2].lineSpec.picked, "and is the picked line, now second")
    press(ns, "Click again")
    settle()
    T.eq(MW.Calls("DeleteInboxItem")[1][1], 2, "the sale letter, where it is now")
end)

-- Each letter's line keeps its id across refills (Stack:Ease), so a click,
-- a new letter or a take lets the others glide instead of all fading in anew.
T.test("inbox: a letter's line keeps its id across refills, even when it moves", function()
    local ns = load()
    MW.Open()
    frame(20)
    local function ids()
        local out = {}
        for _, b in ipairs(lines(ns)) do out[stub.Text(b.name)] = b.stackKey end
        return out
    end
    local before = ids()
    lines(ns)[2].lineSpec.onClick()
    frame(2)
    local after = ids()
    for name, key in pairs(before) do T.eq(after[name], key, name .. " after a click") end
    MW.Arrive({ sender = "Mira Dawnsong", subject = "Thanks", money = 700 })
    MW.Deliver()
    frame(2)
    local moved = ids()
    for name, key in pairs(before) do T.eq(moved[name], key, name .. " after a new letter") end
    T.truthy(moved.Thanks and moved.Thanks ~= before.Hello, "the new letter has its own id")
end)

-- A take the client keeps refusing (MAIL_FAILED with no item) doesn't keep
-- Collect all trying forever: that letter is left, the rest are taken.
T.test("inbox: Collect all leaves a letter whose gold the client keeps refusing", function()
    local ns = load({ money = 0 })
    MW.Open()
    frame(20)
    local was = _G.TakeInboxMoney
    _G.TakeInboxMoney = function(i)
        if i == 1 then stub.FireEvent("MAIL_FAILED"); return end
        was(i)
    end
    press(ns, "Collect all")
    settle()
    _G.TakeInboxMoney = was
    T.falsy(ns.Inbox.state.collecting, "done")
    T.eq(GetMoney(), 15000, "the other letter's gold")
end)

-- ---------------------------------------------------------------------
-- The Send page
-- ---------------------------------------------------------------------

local function sendPage(ns)
    ns.Window.ShowTab("send")
    frame(10)
    return ns.Send.page
end
local function tilesOf(page)
    local out = {}
    for _, b in ipairs(page.stack.used) do if b:IsShown() and b.spec and b.spec.name then out[#out + 1] = b end end
    return out
end
local function emptySlot(page)
    for _, b in ipairs(tilesOf(page)) do if b.spec.empty then return b end end
end

local function sendPress(ns, label)
    for _, b in ipairs(ns.Send.page.foot.buttons) do
        if b:IsShown() and stub.Text(b.text):find(label, 1, true) then
            if not b.spec.off then b.spec.onClick(b) end
            return
        end
    end
    error("no button " .. label)
end

T.test("send: a full name, gold and an item: postage and gold leave, the name is remembered", function()
    local ns = load({ money = 10000, letters = {} })
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    T.truthy(MW.state.sendShowing, "the client hears the send page shows")
    MW.Cursor({ name = "Linen Cloth", itemID = 2589, count = 20 })
    local slot = emptySlot(page)
    slot:GetScript("OnReceiveDrag")(slot)
    frame(2)
    T.eq(#tilesOf(page), 2, "the item, then a new empty slot")
    T.truthy(stub.Text(emptySlot(page).sub):find("11", 1, true), stub.Text(emptySlot(page).sub))
    page.to:SetText("Shooty McGoovy")
    page.silver:SetText("5")
    local heard = {}
    _G.PlaySoundFile = function(file) heard[#heard + 1] = file end
    sendPress(ns, "Send")
    settle()
    local n = 0
    for _, f in ipairs(heard) do if f == DaylightUI.Sound.FILES.done then n = n + 1 end end
    _G.PlaySoundFile = nil
    T.eq(n, 1, "the chime, once it went")
    local sent = MW.Sent()[1]
    T.eq(sent.to, "Shooty McGoovy"); T.eq(sent.money, 500); T.eq(sent.subject, "Linen Cloth (20)", "the first item and its count when no subject, as the game's")
    T.eq(GetMoney(), 10000 - 30 - 500)
    T.eq(ns.Send.Recent()[1], "Shooty McGoovy")
    T.eq(stub.Text(page.said), "Sent to Shooty McGoovy.")
    T.eq(page.silver:GetText(), "", "the form is empty again")
    T.eq(ns.Ledger.Range("session").kinds.sent, -500)
end)

-- The letter takes several lines. Enter or Shift+Enter starts a new one, and the
-- line breaks are sent with it (they used to be lost).
T.test("send: the letter is a box of several lines, its line breaks go out", function()
    local ns = load({ money = 10000, letters = {} })
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    T.truthy(page.body:IsMultiLine(), "Enter starts a new line in the letter")
    T.truthy(page.letter.hint:IsShown(), "an empty letter shows its hint")
    page.to:SetText("Shooty McGoovy")
    page.subject:SetText("Ore")
    page.body:SetText("Hello,\nthe ore is in.\nThanks")
    T.falsy(page.letter.hint:IsShown(), "the hint goes with the text")
    sendPress(ns, "Send")
    settle()
    T.eq(MW.Sent()[1].body, "Hello,\nthe ore is in.\nThanks")
    T.eq(page.body:GetText(), "", "the letter is empty again")
    T.truthy(page.letter.hint:IsShown())
end)

-- A red line about something else while the letter goes (out of range, not
-- enough rage) isn't the mail refusing it: the success still empties the
-- form, so a second click can't send the gold again.
T.test("send: another error while sending doesn't stop the success emptying the form", function()
    local ns = load({ money = 10000, letters = {} })
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    page.to:SetText("Shooty McGoovy")
    page.subject:SetText("Gold")
    page.silver:SetText("5")
    sendPress(ns, "Send")
    stub.FireEvent("UI_ERROR_MESSAGE", 51, "Out of range.")
    settle()
    T.eq(#MW.Sent(), 1)
    T.eq(stub.Text(page.said), "Sent to Shooty McGoovy.")
    T.eq(page.silver:GetText(), "", "the form is empty again")
end)

-- The client refusing the letter (the game's own Send button waits for
-- MAIL_FAILED): the button wakes again and the form stays as typed.
T.test("send: MAIL_FAILED gives the Send button back and keeps the form", function()
    local ns = load({ money = 10000, letters = {} })
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    page.to:SetText("Shooty McGoovy")
    page.subject:SetText("Gold")
    page.silver:SetText("5")
    local was = _G.SendMail
    _G.SendMail = function() stub.FireEvent("MAIL_FAILED") end
    sendPress(ns, "Send")
    _G.SendMail = was
    settle()
    T.eq(page.silver:GetText(), "5")
    T.falsy(ns.Send.state.sending, "Send works again")
end)

-- A send the client never answers (no MAIL_FAILED, no success, no red
-- line): leaving the mailbox ends it, so Send works on the next visit.
T.test("send: a send never answered is over when the mailbox closes", function()
    local ns = load({ money = 10000, letters = {} })
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    page.to:SetText("Shooty McGoovy")
    page.subject:SetText("Gold")
    page.silver:SetText("5")
    local was = _G.SendMail
    _G.SendMail = function() end
    sendPress(ns, "Send")
    _G.SendMail = was
    T.truthy(ns.Send.state.sending)
    MW.Leave()
    frame(20)
    T.falsy(ns.Send.state.sending, "over at MAIL_CLOSED")
    MW.Open()
    frame(20)
    page = sendPage(ns)
    page.to:SetText("Shooty McGoovy")
    page.subject:SetText("Gold")
    page.silver:SetText("5")
    sendPress(ns, "Send")
    settle()
    T.eq(#MW.Sent(), 1, "the next visit sends")
end)

-- A letter to a stranger first asks in the client's secure transfer box.
-- Cancel there sends nothing and fires no MAIL_FAILED: the game only wakes its
-- own Send button. Daylight UI's must wake too, or it stays off until /reload.
T.test("send: cancelling the stranger box gives the Send button back", function()
    local ns = load({ money = 100000, letters = {}, strangers = true })
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    page.to:SetText("Ima Skint")
    page.gold:SetText("2")
    sendPress(ns, "Send")
    T.truthy(ns.Send.state.sending, "waits for the box")
    MW.Transfer(false)
    frame(5)
    T.falsy(ns.Send.state.sending, "Send works again after Cancel")
    T.eq(page.gold:GetText(), "2", "the form stays as typed")
    sendPress(ns, "Send")
    MW.Transfer(true)
    settle()
    T.eq(#MW.Sent(), 1, "Okay sends it")
    T.eq(MW.Sent()[1].money, 20000)
    T.falsy(ns.Send.state.sending)
    T.eq(stub.Text(page.said), "Sent to Ima Skint.", "a letter canceled first still says it went")
end)

-- Okay sends the letter from the client's secure side and hides the box, which
-- wakes the Send button before the letter answers. When it does answer, the form
-- must empty and say so, or the gold still typed in looks unsent and goes twice.
T.test("send: Okay in the stranger box empties the form when the letter goes", function()
    local ns = load({ money = 100000, letters = {}, strangers = true })
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    page.to:SetText("Ima Skint")
    page.gold:SetText("2")
    sendPress(ns, "Send")
    MW.Transfer(true)
    frame(2)
    T.falsy(ns.Send.state.sending, "Send wakes with the box, as the game's")
    -- A second click before the letter answers: one mail command at a time.
    sendPress(ns, "Send")
    T.truthy(stub.Text(page.said):find("still busy", 1, true), "says to wait")
    T.eq(#MW.Calls("SendMail"), 1, "no second letter asked for")
    settle()
    T.eq(#MW.Sent(), 1, "one letter went")
    T.eq(page.gold:GetText(), "", "the gold is cleared")
    T.eq(page.to:GetText(), "", "the name is cleared")
    T.eq(stub.Text(page.said), "Sent to Ima Skint.")
    T.eq(ns.Send.Recent()[1], "Ima Skint", "the name is remembered")
    sendPress(ns, "Send")
    T.eq(#MW.Calls("SendMail"), 1, "an empty form sends nothing")
end)

-- Every secure box wakes the game's Send button when it closes: a trade
-- accepted while a letter to a friend is on its way is not that letter's answer.
T.test("send: another secure box closing leaves the letter going", function()
    local ns = load({ money = 100000, letters = {}, strangers = true })
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    -- A stranger's letter first, so the box's event has been heard this session.
    page.to:SetText("Ima Skint")
    page.gold:SetText("1")
    sendPress(ns, "Send")
    MW.Transfer(true)
    settle()
    T.eq(stub.Text(page.said), "Sent to Ima Skint.")
    MW.Strangers(false)
    page.to:SetText("Ysella Brightwind")
    page.gold:SetText("2")
    sendPress(ns, "Send")
    MW.OtherBox()
    T.truthy(ns.Send.state.sending, "Send stays off")
    settle()
    T.eq(stub.Text(page.said), "Sent to Ysella Brightwind.")
    T.eq(page.gold:GetText(), "", "the form empties")
end)

-- Cancel and Okay close the box the same way, so a canceled letter still looks
-- like it may answer. Another addon's letter going next is not its answer: the
-- form stays as typed and nothing says "Sent to".
T.test("send: another addon's letter after a Cancel leaves the form alone", function()
    local ns = load({ money = 100000, letters = {}, strangers = true })
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    page.to:SetText("Ima Skint")
    page.gold:SetText("2")
    sendPress(ns, "Send")
    MW.Transfer(false)
    MW.Strangers(false)
    SendMail("Ysella Brightwind", "Herbs", "")
    settle()
    T.eq(#MW.Sent(), 1, "the other addon's letter went")
    T.eq(page.gold:GetText(), "2", "the form stays as typed")
    T.eq(page.to:GetText(), "Ima Skint")
    T.falsy(stub.Text(page.said) == "Sent to Ima Skint.", "says nothing about a letter that never went")
    T.falsy(ns.Send.state.waiting)
end)

-- A client call can raise an error. The letter never went: the error reaches the
-- error log, Send comes back, and the next letter (anyone's) is not taken for it.
T.test("send: SendMail raising an error gives Send back and forgets that letter", function()
    local ns = load({ money = 100000, letters = {} })
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    page.to:SetText("Ysella Brightwind")
    page.gold:SetText("2")
    MW.Throw("the client refused")
    local before = #stub.errors
    T.truthy(pcall(sendPress, ns, "Send"), "the click itself doesn't break")
    T.eq(#stub.errors, before + 1, "the error reaches the error log")
    T.falsy(ns.Send.state.sending, "Send works again")
    T.falsy(ns.Send.state.calling, "no call left marked as the page's own")
    sendPress(ns, "Send")
    settle()
    T.eq(#MW.Sent(), 1)
    T.eq(stub.Text(page.said), "Sent to Ysella Brightwind.")
end)

-- After Okay the letter is on its way: another addon trying a letter then is
-- refused by the client (one command at a time), and the letter still clears the form.
T.test("send: another addon's try while an Okayed letter goes changes nothing", function()
    local ns = load({ money = 100000, letters = {}, strangers = true })
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    page.to:SetText("Ima Skint")
    page.gold:SetText("2")
    sendPress(ns, "Send")
    MW.Transfer(true)
    SendMail("Ysella Brightwind", "Herbs", "")
    settle()
    T.eq(#MW.Sent(), 1)
    T.eq(stub.Text(page.said), "Sent to Ima Skint.")
    T.eq(page.gold:GetText(), "")
end)

-- The client can close the box itself (SECURE_TRANSFER_CANCEL), after its own
-- OnHide already woke the Send button: nothing went, nothing will answer.
T.test("send: the client closing the stranger box cancels the letter", function()
    local ns = load({ money = 100000, letters = {}, strangers = true })
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    page.to:SetText("Ima Skint")
    page.gold:SetText("2")
    sendPress(ns, "Send")
    MW.TransferCanceled()
    settle()
    T.falsy(ns.Send.state.sending, "Send works again")
    T.falsy(ns.Send.state.waiting, "no letter is waiting")
    T.eq(page.gold:GetText(), "2", "the form stays as typed")
    T.eq(#MW.Sent(), 0)
end)

-- The box's event is in the game's docs but not yet seen reaching addons. Without
-- it, Cancel must still give Send back, and Okay's letter still empty the form.
T.test("send: the stranger box works even if its event never reaches addons", function()
    local ns = load({ money = 100000, letters = {}, strangers = true, boxSilent = true })
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    page.to:SetText("Ima Skint")
    page.gold:SetText("2")
    sendPress(ns, "Send")
    MW.Transfer(false)
    T.falsy(ns.Send.state.sending, "Cancel gives Send back")
    sendPress(ns, "Send")
    MW.Transfer(true)
    settle()
    T.eq(#MW.Sent(), 1)
    T.eq(stub.Text(page.said), "Sent to Ima Skint.")
    T.eq(page.gold:GetText(), "")
end)

T.test("send: gold with no item and no subject still goes, the amount as its subject", function()
    local ns = load({ money = 100000, letters = {} })
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    page.to:SetText("Ysella Brightwind")
    page.gold:SetText("2")
    page.silver:SetText("5")
    sendPress(ns, "Send")
    settle()
    T.eq(#MW.Sent(), 1, "the client took it")
    T.eq(MW.Sent()[1].money, 20500)
    T.eq(MW.Sent()[1].subject, "2 Gold, 5 Silver")
end)

T.test("send: a subject you wrote stays on a gold letter; nothing at all still asks for one", function()
    local ns = load({ money = 100000, letters = {} })
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    page.to:SetText("Ysella Brightwind")
    sendPress(ns, "Send")
    T.eq(#MW.Calls("SendMail"), 0, "nothing to send")
    T.truthy(stub.Text(page.said):find("subject", 1, true))
    page.subject:SetText("For the road")
    page.gold:SetText("2")
    sendPress(ns, "Send")
    settle()
    T.eq(MW.Sent()[1].subject, "For the road")
end)

T.test("send: one word in To says to write the full name, nothing is sent", function()
    local ns = load({ letters = {} })
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    page.to:SetText("beorn")
    page.subject:SetText("Hi")
    sendPress(ns, "Send")
    settle()
    T.eq(#MW.Calls("SendMail"), 0)
    T.truthy(stub.Text(page.said):find("first and last", 1, true))
end)

T.test("send: cash on delivery needs an item and a price, then sends as COD", function()
    local ns = load({ money = 10000, letters = {} })
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    page.to:SetText("Ysella Brightwind")
    page.gold:SetText("6")
    page.cod:GetScript("OnClick")(page.cod)
    T.falsy(ns.Send.state.cod, "no item yet: no cash on delivery, as the game's")
    MW.Cursor({ name = "Runecloth", itemID = 14047, count = 20 })
    ns.Send.Attach()
    frame(2)
    page.cod:GetScript("OnClick")(page.cod)
    sendPress(ns, "Send")
    settle()
    T.eq(MW.Sent()[1].cod, 60000)
    T.eq(MW.Sent()[1].money, 0)
end)

T.test("send: a right-click on an attached item takes it back; your other characters are chips", function()
    local ns = load({ letters = {} })
    local chars = DaylightUI.DB.Root().characters
    local key = DaylightUI.DB.CharKey()
    local realm = key and key:match("%-(.*)$") or ""
    chars["Mybank-" .. realm] = { mailName = "Mybank Vaultkeeper" }
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    local shown = {}
    for _, b in ipairs(page.chips) do if b:IsShown() then shown[#shown + 1] = b.name end end
    T.truthy(table.concat(shown, ","):find("Mybank Vaultkeeper", 1, true), table.concat(shown, ","))
    MW.Cursor({ name = "Linen Cloth", itemID = 2589, count = 20 })
    ns.Send.Attach()
    frame(2)
    T.truthy(emptySlot(page), "an empty slot to start with")
    local tile
    for _, b in ipairs(tilesOf(page)) do if not b.spec.empty then tile = b end end
    T.truthy(tile, "the item shows")
    tile.spec.onClick(tile, "RightButton")
    frame(2)
    T.eq(#ns.Send.Items(), 0)
end)

T.test("inbox: the letter's footer buttons never overlap; Collect all sits under the list", function()
    local ns = load()
    MW.Open()
    frame(20)
    lines(ns)[2].lineSpec.onClick()
    frame(5)
    T.truthy(button(ns, "Collect all"):GetParent() == ns.Inbox.list.foot.frame, "Collect all is the list's")
    local bs = {}
    for _, b in ipairs(ns.Inbox.letter.foot.buttons) do if b:IsShown() then bs[#bs + 1] = b end end
    T.eq(#bs, 4)
    local room = ns.Inbox.letter.foot.frame:GetWidth()
    local used = 0
    for _, b in ipairs(bs) do used = used + b:GetWidth() end
    T.truthy(used <= room, string.format("%d px of buttons in %d px", used, room))
end)

-- ---------------------------------------------------------------------
-- The Ledger page
-- ---------------------------------------------------------------------

local function ledgerPage(ns)
    ns.Window.ShowTab("ledger")
    frame(20)
    return ns.LedgerPage.page
end

local function rightLines(page)
    local out = {}
    for _, b in ipairs(page.right.stack.used) do
        if b:IsShown() and b.lineSpec then out[#out + 1] = b end
    end
    return out
end

T.test("ledger page: a flip shows its profit: the net, came in and went out, by item, latest", function()
    local ns = load({ money = 100000, letters = {} })
    MW.OpenAH()
    MW.BuyCommodity({ name = "Heavy Leather", itemID = 4234, count = 20, unit = 1000 })
    MW.Settle()
    local id = MW.Post({ name = "Heavy Leather", itemID = 4234, count = 20, deposit = 100, price = 51000 })
    MW.Settle()
    MW.CloseAH()
    MW.Sold(id, { cut = 2550 })
    MW.Open()
    frame(20)
    MW.Deliver()
    frame(2)
    TakeInboxMoney(1)
    settle()
    local page = ledgerPage(ns)
    local net = 51000 - 2550 - 20000
    T.eq(stub.Text(page.net), DUI_money(net))
    T.eq(stub.Text(page.inRows[1].value), DUI_money(51000), "auction sales")
    T.eq(stub.Text(page.outRows[1].value), "-" .. DUI_money(20000), "auction buys")
    local ls = rightLines(page)
    T.eq(stub.Text(ls[1].name), "Heavy Leather", "by item")
    T.eq(stub.Text(ls[1].value), "+" .. DUI_money(net), "what the flip made")
    T.truthy(stub.Text(ls[2].name):find("Sold: Heavy Leather", 1, true), "the latest: " .. stub.Text(ls[2].name))
end)

T.test("ledger page: the range chips change the days and the net; a loss reads in the damage color", function()
    local ns = load({ money = 100000, letters = {} })
    MW.OpenAH()
    MW.BuyCommodity({ name = "Wool Cloth", itemID = 2592, count = 10, unit = 300 })
    MW.Settle()
    MW.CloseAH()
    MW.Open()
    frame(20)
    local page = ledgerPage(ns)
    local shown = 0
    for _, c in ipairs(page.days.cols) do if c:IsShown() then shown = shown + 1 end end
    T.eq(shown, 7, "7 days")
    local r, g, b = page.net:GetTextColor()
    local d = DaylightUI.Style.INK.DAMAGE
    T.near(r, d[1], 0.01); T.near(g, d[2], 0.01); T.near(b, d[3], 0.01)
    ns.LedgerPage.Pick("month")
    frame(20)
    shown = 0
    for _, c in ipairs(page.days.cols) do if c:IsShown() then shown = shown + 1 end end
    T.eq(shown, 30)
    T.truthy(page.chips.month:IsShown())
end)

T.test("ledger page: something booked while it shows paints it again", function()
    local ns = load({ money = 0, letters = { { sender = "Brannoc Ironhide", subject = "Ore money", money = 15000 } } })
    MW.Open()
    frame(20)
    local page = ledgerPage(ns)
    T.eq(stub.Text(page.net), DUI_money(0))
    TakeInboxMoney(1)
    settle()
    frame(20)   -- the number counts to its value
    T.eq(stub.Text(page.net), DUI_money(15000))
    T.eq(stub.Text(page.inRows[2].value), DUI_money(15000), "from players")
end)

T.test("mail: our mailbox is on by default", function()
    local ns = load({ letters = {} })
    T.truthy(ns.module.db.enabled)
    T.truthy(DaylightUI.mailOwnWindow)
end)

T.test("send: all 12 slots used, no empty one is left", function()
    local ns = load({ letters = {} })
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    for i = 1, 12 do
        MW.Cursor({ name = "Linen Cloth", itemID = 2589, count = i })
        emptySlot(page).spec.onClick()
        frame(2)
    end
    T.eq(#ns.Send.Items(), 12)
    T.isnil(emptySlot(page))
end)

local function chipNames(page)
    local shown = {}
    for _, b in ipairs(page.chips) do if b:IsShown() then shown[#shown + 1] = b.name end end
    return shown
end
local function typeTo(page, text)
    page.to:SetText(text)
    page.to:GetScript("OnTextChanged")(page.to, true)
    frame(2)
end

T.test("send: the name chips fit the Send page even opened from the wider inbox", function()
    local ns = load({ letters = {} })
    for _, n in ipairs({ "Aldwyn Brightmantle", "Corvina Ashenhollow", "Thessaly Moonwhisper", "Bartholomew Stoneforge",
                         "Ysolde Ravenmoor", "Gideon Hearthstone" }) do ns.Send.Remember(n) end
    MW.Open()
    frame(20)
    T.eq(ns.Window.frame.current, "inbox")
    local page = sendPage(ns)
    local room = ns.Window.SEND_W - ns.Send.EDGE
    T.truthy(#chipNames(page) > 0)
    for _, b in ipairs(page.chips) do
        if b:IsShown() then T.truthy(b.x + b:GetWidth() <= room, b.name .. " runs past the page") end
    end
end)

T.test("send: typing filters the chips by first or last name, with the client's suggestions; Tab takes the first", function()
    local ns = load({ letters = {} })
    local chars = DaylightUI.DB.Root().characters
    local realm = (DaylightUI.DB.CharKey() or ""):match("%-(.*)$") or ""
    chars["Mybank-" .. realm] = { mailName = "Mybank Vaultkeeper" }
    ns.Send.Remember("Brannoc Ironhide")
    local asked
    _G.C_AutoComplete = { GetAutoCompleteResults = function(text, n, cursor, full, include, exclude)
        asked = { text = text, exclude = exclude }
        if ("vaelith"):sub(1, #text) == text:lower() then return { { name = "Vaelith Dawnsong", priority = 4 } } end
        return {}
    end }
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    T.eq(table.concat(chipNames(page), ","), "Brannoc Ironhide,Mybank Vaultkeeper", "nothing typed: recent, then alts")
    typeTo(page, "vault")
    T.eq(table.concat(chipNames(page), ","), "Mybank Vaultkeeper", "a last name fits too")
    typeTo(page, "Va")
    T.eq(table.concat(chipNames(page), ","), "Mybank Vaultkeeper,Vaelith Dawnsong", "the client's suggestion joins")
    T.eq(asked.text, "Va"); T.eq(asked.exclude, 8, "no Battle.net friends, as the game's mail box")
    typeTo(page, "vae")
    page.to:GetScript("OnTabPressed")(page.to)
    T.eq(page.to:GetText(), "Vaelith Dawnsong")
    _G.C_AutoComplete = nil
end)

-- The menus a right-click on a name opens, caught instead of drawn.
local function catchMenu(fn)
    local menu
    local was = DaylightUI.Widgets.OpenMenu
    DaylightUI.Widgets.OpenMenu = function(owner, keys, values, _, onPick, _, opts)
        menu = { owner = owner, keys = keys, values = values, pick = onPick, opts = opts or {} }
    end
    fn()
    DaylightUI.Widgets.OpenMenu = was
    return menu
end
local function chipOf(page, name)
    for _, b in ipairs(page.chips) do if b:IsShown() and b.name == name then return b end end
end

T.test("send: a right-click on an old character's name removes it, and the game can't suggest it back", function()
    local ns = load({ letters = {} })
    local chars = DaylightUI.DB.Root().characters
    local realm = (DaylightUI.DB.CharKey() or ""):match("%-(.*)$") or ""
    local key = "Mybank Vaultkeeper-" .. realm
    chars[key] = { mailName = "Mybank Vaultkeeper", money = 5, install = "installed" }
    chars["Other Alt-" .. realm] = { mailName = "Other Alt", mailRecent = { "Mybank Vaultkeeper", "Brannoc Ironhide" } }
    ns.Send.Remember("Mybank Vaultkeeper")
    _G.C_AutoComplete = { GetAutoCompleteResults = function(text)
        if ("mybank"):sub(1, #text) == text:lower() then return { { name = "Mybank Vaultkeeper", priority = 4 } } end
        return {}
    end }
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    local chip = chipOf(page, "Mybank Vaultkeeper")
    T.truthy(chip, "there to start with")
    local menu = catchMenu(function() chip:GetScript("OnClick")(chip, "RightButton") end)
    T.eq(page.to:GetText() or "", "", "a right-click doesn't fill To")
    T.truthy(menu, "it opens a menu")
    T.truthy(menu.opts.confirm.remove, "asks first")
    menu.pick("remove")
    frame(5)
    T.eq(table.concat(chipNames(page), ","), "Other Alt", "gone from the names at once")
    T.isnil(chars[key].mailName)
    T.eq(chars[key].install, "installed", "its setup stays")
    T.deq(chars["Other Alt-" .. realm].mailRecent, { "Brannoc Ironhide" }, "and from the others' recent names")
    typeTo(page, "my")
    T.eq(table.concat(chipNames(page), ","), "", "typing doesn't bring it back")
    T.falsy(page.complete:IsOpen(), "nor the list under To")
    ns.Send.Remember("Mybank Vaultkeeper")
    typeTo(page, "my")
    T.eq(table.concat(chipNames(page), ","), "Mybank Vaultkeeper", "until you write to it again")
    _G.C_AutoComplete = nil
end)

T.test("send: a right-click removes a recent name, and does nothing on the game's own suggestion", function()
    local ns = load({ letters = {} })
    ns.Send.Remember("Brannoc Ironhide")
    ns.Send.Remember("Ysella Brightwind")
    _G.C_AutoComplete = { GetAutoCompleteResults = function() return { { name = "Bri Oak", priority = 4 } } end }
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    typeTo(page, "br")
    local theirs = chipOf(page, "Bri Oak")
    T.truthy(theirs)
    T.isnil(catchMenu(function() theirs:GetScript("OnClick")(theirs, "RightButton") end), "nothing saved to remove")
    T.eq(page.to:GetText(), "br")
    local mine = chipOf(page, "Brannoc Ironhide")
    catchMenu(function() mine:GetScript("OnClick")(mine, "RightButton") end).pick("remove")
    T.deq(ns.Send.Recent(), { "Ysella Brightwind" })
    T.isnil(chipOf(page, "Brannoc Ironhide"))
    _G.C_AutoComplete = nil
end)

T.test("send: the list under To removes a name with a right-click too, and a left-click still fills", function()
    local ns = load({ letters = {} })
    ns.Send.Remember("Brannoc Ironhide")
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    typeTo(page, "bra")
    local row = page.complete.rows[1]
    local menu = catchMenu(function() row:GetScript("OnClick")(row, "RightButton") end)
    T.truthy(menu, "a menu")
    T.eq(page.to:GetText(), "bra", "not filled in")
    T.falsy(page.complete:IsOpen(), "the list makes way for it")
    T.truthy(menu.owner:IsVisible(), "opened at something that stays")
    typeTo(page, "bran")
    row:GetScript("OnClick")(row, "LeftButton")
    T.eq(page.to:GetText(), "Brannoc Ironhide")
    menu.pick("remove")
    T.eq(#ns.Send.Recent(), 0)
end)

T.test("send: on a controller Y removes the name pointed at", function()
    local ns = load({ letters = {} })
    ns.Send.Remember("Brannoc Ironhide")
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    local chip = chipOf(page, "Brannoc Ironhide")
    local run
    for _, e in ipairs(ns.Window.frame.padKeys) do if e.key == "Y" and e.when(chip) then run = e.run end end
    T.truthy(run, "Y does something on a name")
    T.truthy(catchMenu(function() run(chip) end))
end)

T.test("send: a name typed in full stays, even with a longer one written to more recently", function()
    local ns = load({ letters = {} })
    ns.Send.Remember("Bob")
    ns.Send.Remember("Bobby")
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    local function press(script) page.to:GetScript(script)(page.to) end
    typeTo(page, "Bob")
    T.eq(table.concat(chipNames(page), ","), "Bobby,Bob", "the longer name is first")
    press("OnEnterPressed")
    T.eq(page.to:GetText(), "Bob", "Enter")
    typeTo(page, "Bob")
    press("OnTabPressed")
    T.eq(page.to:GetText(), "Bob", "Tab with the list open")
    typeTo(page, "Bob")
    page.complete:Close()
    press("OnTabPressed")
    T.eq(page.to:GetText(), "Bob", "Tab with the list closed")
    typeTo(page, "Bo")
    page.complete:Close()
    press("OnTabPressed")
    T.eq(page.to:GetText(), "Bobby", "part of a name still takes the first")
end)

T.test("ledger page: items show their icon and the game's tooltip, from the ID the ledger kept", function()
    local ns = load({ money = 100000, letters = {} })
    MW.OpenAH()
    MW.BuyCommodity({ name = "Heavy Leather", itemID = 4234, count = 20, unit = 1000 })
    MW.Settle()
    MW.CloseAH()
    MW.Open()
    frame(20)
    MW.Deliver()   -- the won letter carries the item: its ID
    frame(2)
    local page = ledgerPage(ns)
    local line = rightLines(page)[1]
    T.eq(stub.Text(line.name), "Heavy Leather")
    T.eq(line.icon:GetTexture(), "icon:4234")
    local asked
    local was = _G.GameTooltip
    _G.GameTooltip = { SetOwner = function() end, Show = function() end, Hide = function() end,
        IsOwned = function() return false end, SetItemByID = function(_, id) asked = id end }
    line:GetScript("OnEnter")(line)
    _G.GameTooltip = was
    T.eq(asked, 4234, "the game's item tooltip")
end)

T.test("mailbox on a controller: X opens all, replies to the letter read, or sends; Y its options", function()
    local ns = load({ money = 0 })
    MW.Open()
    frame(20)
    local f = ns.Window.frame
    local function x()
        for _, e in ipairs(f.padKeys) do if e.key == "X" and e.when() then return e.label end end
    end
    T.eq(x(), OPEN_ALL_MAIL_BUTTON or "Collect all")
    local function y()
        for _, e in ipairs(f.padKeys) do if e.key == "Y" and e.when() then return e end end
    end
    T.falsy(y(), "nothing read: no options")
    lines(ns)[1].lineSpec.onClick()
    frame(5)
    T.truthy(y(), "a letter read has its options")
    ns.Window.ShowTab("send")
    frame(5)
    T.eq(x(), SEND_LABEL or "Send")
end)

-- ---------------------------------------------------------------------
-- Shift-click and ticked letters
-- ---------------------------------------------------------------------

local function shiftClick(b)
    local was = _G.IsModifiedClick
    _G.IsModifiedClick = function(what) return what == "MAILAUTOLOOTTOGGLE" end
    b.lineSpec.onClick(b)
    _G.IsModifiedClick = was
end
local function tick(b) b.tick:GetScript("OnClick")(b.tick) end

local function expired(n)
    return { sender = "Alliance Auction House", subject = "Auction expired: Linen Cloth (20)",
        items = { { name = "Linen Cloth", itemID = 2589, count = 20 + n } } }
end

T.test("inbox: Shift-click a letter takes everything in it and leaves the others", function()
    local ns = load({ money = 0, letters = {
        expired(1),
        { sender = "Brannoc Ironhide", subject = "Ore", money = 500, items = { { name = "Mithril Ore", itemID = 3858, count = 20 } } },
        expired(2),
    } })
    MW.Open()
    frame(20)
    shiftClick(lines(ns)[2])
    settle()
    T.eq(GetMoney(), 500, "its gold")
    T.eq(#MW.Bags(), 1, "and its ore")
    T.eq(MW.Bags()[1].name, "Mithril Ore")
    T.eq(#MW.Inbox(), 2, "the expired auctions stay")
    T.eq(#MW.Calls("Refused"), 0)
end)

T.test("inbox: Shift-click on a cash on delivery letter only opens it", function()
    local ns = load({ money = 100000, letters = {
        { sender = "Ysella Brightwind", subject = "Runecloth", cod = 60000, items = { { name = "Runecloth", itemID = 14047, count = 20 } } } } })
    MW.Open()
    frame(20)
    shiftClick(lines(ns)[1])
    settle()
    T.eq(GetMoney(), 100000, "nothing paid")
    T.eq(#MW.Calls("AutoLootMailItem"), 0)
    T.truthy(ns.Inbox.Picked(), "opened")
end)

T.test("inbox: ticked letters are all the collect button takes; the ticks go with them", function()
    local ns = load({ money = 0, letters = {
        LETTERS[1],
        expired(1),
        { sender = "Brannoc Ironhide", subject = "Ore money", money = 15000 },
        { sender = "Ysella Brightwind", subject = "Runecloth", cod = 60000, items = { { name = "Runecloth", itemID = 14047, count = 20 } } },
    } })
    MW.Open()
    frame(20)
    T.eq(ns.DEFAULTS.ticks, false, "off as shipped")
    T.falsy(lines(ns)[1].tick and lines(ns)[1].tick:IsShown(), "off: no ticks")
    T.truthy(button(ns, "Collect all"))
    DaylightUI:Set("Mailbox", "ticks", true)
    frame(2)
    local ls = lines(ns)
    T.truthy(ls[4].tick.off, "a COD letter can't be ticked")
    tick(ls[1])
    tick(ls[3])
    tick(ls[4])
    frame(2)
    T.truthy(button(ns, "Collect ticked (2)"), "the button counts the ticks")
    press(ns, "Collect ticked")
    settle()
    T.eq(GetMoney(), 48500 + 15000, "both ticked letters' gold")
    T.eq(#MW.Bags(), 0, "the expired auction stays in the box")
    T.eq(#ns.Inbox.state.ticked, 0, "no ticks left")
    T.truthy(button(ns, "Collect all"), "back to Collect all")
    T.eq(#MW.Calls("Refused"), 0)
end)

T.test("inbox: of identical letters only the ticked one is taken", function()
    local same = function()
        return { sender = "Alliance Auction House", subject = "Auction expired: Linen Cloth (20)",
            items = { { name = "Linen Cloth", itemID = 2589, count = 20 } } }
    end
    local ns = load({ letters = { same(), same(), same() } })
    DaylightUI:Set("Mailbox", "ticks", true)
    MW.Open()
    frame(20)
    tick(lines(ns)[2])
    frame(2)
    press(ns, "Collect ticked (1)")
    settle()
    T.eq(#MW.Bags(), 1, "one letter's cloth")
    T.eq(#MW.Inbox(), 2)
    T.eq(#ns.Inbox.state.ticked, 0)
    tick(lines(ns)[1])
    tick(lines(ns)[1])
    T.eq(#ns.Inbox.state.ticked, 0, "a second click unticks")
end)

-- ---------------------------------------------------------------------
-- Shift on Collect all: the sold auctions only
-- ---------------------------------------------------------------------

local function sold(item, gold)
    return { sender = "Alliance Auction House", subject = "Auction successful: " .. item, money = gold,
        invoice = { type = "seller", item = item, bid = gold, count = 1 } }
end
-- An auction house letter the client gave no invoice for: its subject says sold.
local function soldNoInvoice(item, gold)
    return { sender = "Alliance Auction House", subject = "Auction successful: " .. item, money = gold, canReply = false }
end
local function mixedBox()
    return {
        sold("Heavy Leather (20)", 48500),
        expired(1),
        { sender = "Alliance Auction House", subject = "Auction won: Linen Cloth (20)", items = { { name = "Linen Cloth", itemID = 2589, count = 20 } },
          invoice = { type = "buyer", item = "Linen Cloth", bid = 200, count = 20 } },
        { sender = "Brannoc Ironhide", subject = "Ore money", money = 15000 },
        { sender = "Alliance Auction House", subject = "Auction successful: Silk Cloth (20)",
          invoice = { type = "seller_temp_invoice", item = "Silk Cloth", bid = 9000, count = 20 } },
        soldNoInvoice("Wool Cloth (20)", 3000),
    }
end
local function shift(on)
    stub.shift = on or nil
    stub.FireEvent("MODIFIER_STATE_CHANGED", "LSHIFT", on and 1 or 0)
    frame(2)
end

T.test("inbox: Shift on Collect all takes only the sold auctions' gold, the rest stays", function()
    local ns = load({ money = 0, letters = mixedBox() })
    MW.Open()
    frame(20)
    T.truthy(button(ns, "Collect all"), "Collect all without Shift")
    shift(true)
    local b = button(ns, "Collect sold (2)")
    T.truthy(b, "Shift held: the sold letters counted, the one with gold on its way left out")
    T.falsy(b.spec.off)
    press(ns, "Collect sold")
    shift(false)
    settle()
    T.eq(GetMoney(), 48500 + 3000, "both sales' gold, with or without an invoice")
    T.eq(#MW.Bags(), 0, "no items taken")
    local left = {}
    for _, l in ipairs(MW.Inbox()) do left[#left + 1] = l.subject end
    table.sort(left)
    T.eq(table.concat(left, " | "), "Auction expired: Linen Cloth (20) | Auction successful: Silk Cloth (20) | Auction won: Linen Cloth (20) | Ore money",
        "expired, won, the player's letter and the sale still on its way stay")
    T.falsy(ns.Inbox.state.collecting, "done")
    T.eq(#ns.Inbox.state.ticked, 0, "no ticks left behind")
    T.truthy(button(ns, "Collect all"), "Shift let go: back to Collect all")
    T.eq(#MW.Calls("Refused"), 0, "never two commands at once")

    -- Without Shift, Collect all takes the rest as before.
    press(ns, "Collect all")
    settle()
    T.eq(GetMoney(), 48500 + 3000 + 15000, "the player's gold too")
    T.eq(#MW.Bags(), 2, "the expired and the won cloth")
end)

T.test("inbox: with no sold letters, Collect sold is greyed out while Shift is held", function()
    local ns = load({ money = 0, letters = { expired(1), { sender = "Brannoc Ironhide", subject = "Ore money", money = 15000 } } })
    MW.Open()
    frame(20)
    shift(true)
    local b = button(ns, "Collect sold (0)")
    T.truthy(b, "the label says none")
    T.truthy(b.spec.off, "and it's off")
    press(ns, "Collect sold")
    settle()
    T.eq(GetMoney(), 0, "nothing taken")
    T.falsy(ns.Inbox.state.collecting)
    shift(false)
    b = button(ns, "Collect all")
    T.truthy(b and not b.spec.off, "Shift let go: Collect all, on")
end)

T.test("inbox: Shift while typing in the search box leaves Collect all as it is", function()
    local ns = load({ money = 0, letters = mixedBox() })
    MW.Open()
    frame(20)
    ns.Inbox.list.search:SetFocus()
    shift(true)
    T.truthy(button(ns, "Collect all"), "Shift is typing there")
    ns.Inbox.list.search:ClearFocus()
    shift(true)
    T.truthy(button(ns, "Collect sold (2)"))
    shift(false)
end)

-- The hover sits above the button like every footer's, and goes while Shift
-- is held: the button says it then.
T.test("inbox: Collect all's hover says what Shift does until Shift is held", function()
    local ns = load({ money = 0, letters = mixedBox() })
    MW.Open()
    frame(20)
    local tip = { lines = {} }
    function tip:SetOwner(owner, anchor) self.owner, self.anchor, self.lines, self.shown = owner, anchor, {}, false end
    function tip:AddLine(text) self.lines[#self.lines + 1] = text end
    function tip:AddDoubleLine(a) self.lines[#self.lines + 1] = a end
    function tip:Show() self.shown = true end
    function tip:Hide() self.shown, self.owner = false, nil end
    function tip:IsOwned(f) return self.owner == f end
    local was = _G.GameTooltip
    _G.GameTooltip = tip
    local b = button(ns, "Collect all")
    b.__over = true
    b:GetScript("OnEnter")(b)
    T.truthy(tip.shown, "a hover")
    T.eq(tip.anchor, "ANCHOR_TOP", "above the button, as on every footer")
    T.eq(table.concat(tip.lines, " "), "Shift for sold only")
    shift(true)
    T.falsy(tip.shown, "Shift held with the mouse on it: the hover goes")
    T.falsy(button(ns, "Collect sold").spec.tip, "and none on the next hover")
    shift(false)
    T.truthy(tip.shown and tip:IsOwned(b), "Shift let go: it comes back")
    T.eq(table.concat(tip.lines, " "), "Shift for sold only")
    b.__over = nil
    _G.GameTooltip = was
end)

-- The hint is there only when Shift would do something with the button.
T.test("inbox: the Shift hint goes with no sold letters, nothing to take, or a run going", function()
    local ns = load({ money = 0, letters = { expired(1), { sender = "Brannoc Ironhide", subject = "Ore money", money = 15000 } } })
    MW.Open()
    frame(20)
    T.falsy(button(ns, "Collect all").spec.tip, "no sold letters: Shift would do nothing")
    ns = load({ money = 0, letters = mixedBox() })
    MW.Open()
    frame(20)
    T.truthy(button(ns, "Collect all").spec.tip, "sold letters: the hint")
    press(ns, "Collect all")
    local b = button(ns, "Collecting")
    T.truthy(b, "a run going")
    T.falsy(b.spec.tip, "and no hint while it runs")
    settle()
    b = button(ns, "Collect all")
    T.truthy(b.spec.off, "all taken: off")
    T.falsy(b.spec.tip, "and no hint")
end)

-- Only Shift changes the button: Ctrl and Alt, or Shift while typing in the search
-- box, leave the footer as it is.
T.test("inbox: Ctrl, Alt and Shift in the search box don't repaint Collect all", function()
    local ns = load({ money = 0, letters = mixedBox() })
    MW.Open()
    frame(20)
    local paints, paint = 0, ns.Inbox.PaintFooter
    ns.Inbox.PaintFooter = function(...) paints = paints + 1; return paint(...) end
    stub.FireEvent("MODIFIER_STATE_CHANGED", "LCTRL", 1)
    stub.FireEvent("MODIFIER_STATE_CHANGED", "LALT", 1)
    T.eq(paints, 0, "Ctrl and Alt: nothing")
    ns.Inbox.list.search:SetFocus()
    shift(true)
    shift(false)
    T.eq(paints, 0, "Shift while typing: nothing")
    ns.Inbox.list.search:ClearFocus()
    shift(true)
    T.eq(paints, 1, "Shift: one repaint")
    T.truthy(button(ns, "Collect sold (2)"))
    stub.FireEvent("MODIFIER_STATE_CHANGED", "LCTRL", 1)
    T.eq(paints, 1, "Ctrl with Shift held: nothing")
    shift(false)
    T.eq(paints, 2, "Shift let go: one more")
    ns.Inbox.PaintFooter = paint
end)

-- Sold wins over the ticks while Shift is held: the sold letters go, ticked or not,
-- and the ticks on other letters stay for the next press.
T.test("inbox: Shift collects the sold letters even with others ticked; those ticks stay", function()
    local ns = load({ money = 0, letters = mixedBox() })
    DaylightUI:Set("Mailbox", "ticks", true)
    MW.Open()
    frame(20)
    tick(lines(ns)[1])   -- a sold letter
    tick(lines(ns)[4])   -- the player's gold
    frame(2)
    T.truthy(button(ns, "Collect ticked (2)"))
    shift(true)
    press(ns, "Collect sold (2)")
    shift(false)
    settle()
    T.eq(GetMoney(), 48500 + 3000, "both sales, not the ticked player letter")
    T.eq(#ns.Inbox.state.ticked, 1, "the sold letter's tick went with it")
    T.truthy(button(ns, "Collect ticked (1)"), "the player letter is still ticked")
    press(ns, "Collect ticked (1)")
    settle()
    T.eq(GetMoney(), 48500 + 3000 + 15000)
    T.eq(#MW.Bags(), 0, "nothing else taken")
end)

-- A sold letter whose gold is refused is left in the run's list. That list never
-- becomes ticks.
T.test("inbox: a sold letter the client refuses doesn't turn into a tick", function()
    local ns = load({ money = 0, letters = { sold("Heavy Leather (20)", 48500), expired(1), sold("Wool Cloth (20)", 3000) } })
    DaylightUI:Set("Mailbox", "ticks", true)
    MW.Open()
    frame(20)
    local was = _G.TakeInboxMoney
    _G.TakeInboxMoney = function(i)
        if MW.Inbox()[i].subject:find("Heavy", 1, true) then stub.FireEvent("MAIL_FAILED"); return end
        was(i)
    end
    shift(true)
    press(ns, "Collect sold (2)")
    shift(false)
    settle()
    _G.TakeInboxMoney = was
    T.falsy(ns.Inbox.state.collecting, "done")
    T.eq(GetMoney(), 3000, "the other sale's gold")
    T.eq(#ns.Inbox.state.ticked, 0, "no ticks made")
    T.truthy(button(ns, "Collect all"))
end)

T.test("inbox: Shift with the dialogue key collects the sold letters only", function()
    local ns = load({ money = 0, letters = mixedBox() })
    MW.Open()
    frame(20)
    local k = ns.Window.frame.keys
    shift(true)
    T.truthy(stub.Text(button(ns, "Collect sold (2)").text):find("Space", 1, true), "the key hint stays")
    k:GetScript("OnKeyDown")(k, "SPACE")
    T.eq(k:GetPropagateKeyboardInput(), false)
    k:GetScript("OnKeyUp")(k, "SPACE")
    shift(false)
    settle()
    T.eq(GetMoney(), 48500 + 3000, "the sales only")
    T.eq(#MW.Bags(), 0)
    T.eq(#MW.Inbox(), 4)
end)

-- Longer words (Spanish, German): each letter 14 px instead of the stub's 7 (per = 5 for short ones).
local function wide(spec, per)
    local keep = stub.measure
    stub.measure = function(fs) return #(fs.__text or "") * (per or 14) end
    local ns = load(spec)
    -- Pages are made on first show: make them now, while the words are this long.
    for _, id in ipairs(ns.Window.PAGES) do DaylightUI.Win.Build(ns.Window.frame, id) end
    stub.measure = keep
    return ns
end

local function chipsOf(map)
    local out = {}
    for _, b in pairs(map) do out[#out + 1] = b end
    return out
end

local function rowsOf(chips)
    local ys = {}
    for _, b in ipairs(chips) do ys[select(5, b:GetPoint(1))] = true end
    local n = 0
    for _ in pairs(ys) do n = n + 1 end
    return n
end

T.test("inbox: filter chips that do not fit the list take a second row, and the list starts below them", function()
    local ns = wide()
    MW.Open()
    frame(20)
    local list = ns.Inbox.list
    local chips = chipsOf(list.chips)
    T.eq(#chips, 4)
    T.eq(rowsOf(chips), 2, "two rows")
    for _, b in ipairs(chips) do
        local _, _, _, x = b:GetPoint(1)
        T.truthy(x + b:GetWidth() <= ns.Inbox.LIST_W - ns.Inbox.EDGE, "a chip runs past the list")
    end
    local _, _, _, _, y = list.stack.scroll:GetPoint(1)
    T.truthy(-y >= ns.Inbox.CHIPS_Y + 2 * DaylightUI.Widgets.CHIP_HEIGHT, "the list starts under the chips")
end)

T.test("inbox: chips that fit stay on one row", function()
    local ns = wide(nil, 5)
    MW.Open()
    frame(20)
    T.eq(rowsOf(chipsOf(ns.Inbox.list.chips)), 1)
end)

T.test("ledger page: range chips wrap inside the left column and the rows move down with them", function()
    local ns = wide({ letters = {} })
    MW.Open()
    local page = ledgerPage(ns)
    local chips = chipsOf(page.chips)
    T.eq(rowsOf(chips), 2)
    for _, b in ipairs(chips) do
        local _, _, _, x = b:GetPoint(1)
        T.truthy(x + b:GetWidth() <= ns.LedgerPage.LEFT_W - ns.LedgerPage.EDGE, "a chip runs past the column")
    end
    local _, _, _, _, labelY = page.rangeLabel:GetPoint(1)
    T.truthy(-labelY >= ns.LedgerPage.CHIPS_Y + 2 * DaylightUI.Widgets.CHIP_HEIGHT, "the label is under the second row")
end)

T.test("ledger page: a row's name ends where its amount starts", function()
    local ns = load({ letters = {} })
    MW.Open()
    local page = ledgerPage(ns)
    for _, row in ipairs(page.outRows) do
        local _, rel = row.label:GetPoint(2)
        T.eq(rel, row.value, "the name is bounded by the amount")
    end
end)

T.test("mail: the ledger is wide enough for its left column and the grip's resize reaches the lists", function()
    local ns = load({ letters = {} })
    MW.Open()
    frame(20)
    ns.Window.ShowTab("ledger")
    frame(20)
    T.near(ns.Window.frame:GetWidth(), ns.Window.LEDGER_W, 1)
    local page = ns.LedgerPage.page
    local called = 0
    local stretch = page.right.stack.Stretch
    page.right.stack.Stretch = function(...) called = called + 1; return stretch(...) end
    ns.Window.Resized(900, 560, true)
    T.eq(called, 1, "live: the right list stretches")
    local renders = 0
    local render = ns.LedgerPage.Render
    ns.LedgerPage.Render = function(...) renders = renders + 1; return render(...) end
    ns.Window.Resized(900, 560, false)
    ns.LedgerPage.Render = render
    T.eq(renders, 1, "end: the page fills again")
end)

-- A player widened the mailbox to read long auction subjects, and only the letter side grew.
T.test("inbox: widening the mailbox widens the letter list too, and keeps it on the next visit", function()
    local ns = load()
    MW.Open()
    frame(20)
    local list = ns.Inbox.list
    T.near(list:GetWidth(), ns.Inbox.LIST_W, 1, "the window's own size keeps the list as it was")
    ns.module.db.sizes = { inbox = { 900, 560 } }   -- what the grip saves
    ns.Window.Resized(900, 560, true)
    local w = list:GetWidth()
    T.truthy(w >= ns.Inbox.LIST_W + 100, "live: the list grows with the window, got " .. tostring(w))
    T.near(list.foot.frame:GetWidth(), w - 2 * ns.Inbox.EDGE, 1, "Collect all spans the wider list")
    ns.Window.Resized(900, 560, false)
    T.near(list:GetWidth(), w, 1)
    MW.Leave()
    frame(40)
    MW.Open()
    frame(20)
    T.near(list:GetWidth(), w, 1, "opened again at the saved size")
    ns.Window.ResetSpot()
    frame(20)
    T.near(list:GetWidth(), ns.Inbox.LIST_W, 1, "reset: back to the list's own width")
end)

T.test("send: the letter's text area has the outline an input has, lit by hover and focus", function()
    local ns = load({ letters = {} })
    MW.Open()
    local page = sendPage(ns)
    local area = page.letter
    T.truthy(area.edge and area.lit, "the same outline as W.Input")
    T.eq(area.glow, 0)
    area.box.IsMouseOver = function() return true end
    area:GetScript("OnEnter")(area)
    frame(20)
    T.truthy(area.glow > 0.3, "hover lights it")
    area.box.IsMouseOver = function() return false end
    area:GetScript("OnLeave")(area)
    frame(20)
    T.eq(area.glow, 0)
    page.body.HasFocus = function() return true end
    area.Ease()
    frame(20)
    T.near(area.glow, 1, 0.01)
end)

T.test("ledger page: when the right side gets wider the lists fill again at that width", function()
    local ns = load({ letters = {} })
    MW.Open()
    frame(20)
    local page = ledgerPage(ns)
    page.right:GetScript("OnSizeChanged")(page.right, 900, 500)
    frame(5)
    T.eq(page.right.stack.wide, 900 - 2 * DaylightUI.Win.Parts.EDGE)
    T.near(page.right.stack.child:GetWidth(), 900 - 2 * DaylightUI.Win.Parts.EDGE, 1, "the list is as wide as the side")
end)

T.test("inbox: the letter's side keeps the width it is given too", function()
    local ns = load()
    MW.Open()
    frame(20)
    local letter = ns.Inbox.letter
    letter:GetScript("OnSizeChanged")(letter, 800, 500)
    T.eq(letter.stack.wide, 800 - 2 * DaylightUI.Win.Parts.EDGE)
end)

-- The game's own words: the mailbox's globals win over ours, in the client's language.
local function game(words, fn)
    local keep = {}
    for k, v in pairs(words) do keep[k] = _G[k]; _G[k] = v end
    local ok, err = pcall(fn)
    for k in pairs(words) do _G[k] = keep[k] end
    if not ok then error(err, 0) end
end

T.test("mail: ns.Game takes the game's word, drops its colon, and falls back to ours", function()
    local ns = load()
    game({ MAIL_TO_LABEL = "Para:", MAIL_SUBJECT_LABEL = "Asunto :", SALE_PRICE_COLON = "Precio de venta:" }, function()
        T.eq(ns.Game("MAIL_TO_LABEL", "To"), "Para")
        T.eq(ns.Game("MAIL_SUBJECT_LABEL", "Subject"), "Asunto", "French puts a space before the colon")
        T.eq(ns.Game("SALE_PRICE_COLON", "Sold for"), "Precio de venta", "a row label has no colon either")
    end)
    T.eq(ns.Game("NOT_A_GAME_STRING", "Subject"), "Subject")
end)

T.test("mail: the Send tab says what the game's tab says", function()
    game({ SENDMAIL = "Enviar correo" }, function()
        local ns = load()
        MW.Open()
        frame(20)
        local text
        for _, b in ipairs(ns.Window.frame.tabs) do if b.id == "send" then text = stub.Text(b.text) end end
        T.eq(text, "Enviar correo")
    end)
end)

T.test("inbox: a receipt uses the game's invoice words, and a COD letter says COD the game's way", function()
    game({ PURCHASED_BY_COLON = "Comprador:", SALE_PRICE_COLON = "Precio de venta:", AMOUNT_RECEIVED_COLON = "Cantidad recibida:",
           COD = "Contra reembolso" }, function()
        local ns = load({ money = 0, letters = { LETTERS[1],
            { sender = "Ysella Brightwind", subject = "Runecloth", cod = 60000, days = 2, items = { { name = "Runecloth", itemID = 14047, count = 20 } } } } })
        MW.Open()
        frame(20)
        T.eq(stub.Text(lines(ns)[2].value), "Contra reembolso")
        lines(ns)[1].lineSpec.onClick()
        frame(5)
        local text = {}
        for _, b in ipairs(ns.Inbox.letter.stack.used) do if b:IsShown() and b.text and not b.lineSpec then text[#text + 1] = stub.Text(b.text) end end
        local all = table.concat(text, "\n")
        T.truthy(all:find("Comprador", 1, true) and all:find("Precio de venta", 1, true) and all:find("Cantidad recibida", 1, true) and not all:find("Comprador:", 1, true) and not all:find("Precio de venta:", 1, true), all)
        T.falsy(all:find("Sold for", 1, true), "ours is only the fallback")
    end)
end)

-- The NPC window's dialogue keys reach the mailbox: Space collects, as the button's
-- hint says. It never steals Space from the game when the keys are off, on the Send
-- page, or in a fight.
T.test("inbox: Space collects all with dialogue keys on, and only then", function()
    local ns = load({ money = 0, letters = { LETTERS[1], LETTERS[2] } })
    MW.Open()
    frame(20)
    local f = ns.Window.frame
    local k = f.keys
    T.truthy(k and k:IsKeyboardEnabled(), "the mailbox listens for keys while open")
    T.truthy(stub.Text(button(ns, "Collect all").text):find("Space", 1, true), "the button shows its key")
    k:GetScript("OnKeyDown")(k, "SPACE")
    T.eq(k:GetPropagateKeyboardInput(), false, "Space is taken, so the character doesn't jump")
    settle()
    T.eq(GetMoney(), 48500 + 15000, "Space collected everything")
    k:GetScript("OnKeyUp")(k, "SPACE")
    k:GetScript("OnKeyDown")(k, "W")
    T.eq(k:GetPropagateKeyboardInput(), true, "other keys stay the game's")

    ns.Window.ShowTab("send")
    k:GetScript("OnKeyDown")(k, "SPACE")
    T.eq(k:GetPropagateKeyboardInput(), true, "on the Send page Space is the game's")
    ns.Window.ShowTab("inbox")

    DaylightUI:Set("NPC", "keys", false)
    MW.Leave(); frame(20); MW.Open(); frame(20)
    k:GetScript("OnKeyDown")(k, "SPACE")
    T.eq(k:GetPropagateKeyboardInput(), true, "keys off: Space is the game's")
    T.falsy(stub.Text(button(ns, "Collect all").text):find("Space", 1, true), "and no hint")
    DaylightUI:Set("NPC", "keys", true)
end)

T.test("inbox: Space after a fight starts goes to the game, and closing gives keys back", function()
    local ns = load({ money = 0, letters = { LETTERS[1] } })
    MW.Open()
    frame(20)
    local k = ns.Window.frame.keys
    stub.EnterCombat()
    k:GetScript("OnKeyDown")(k, "SPACE")
    frame(5)
    T.falsy(ns.Inbox.state.collecting, "nothing collected by a key in combat")
    stub.LeaveCombat()
    MW.Leave()
    frame(20)
    T.falsy(k:IsKeyboardEnabled(), "closed: no keys held")
end)

T.test("send on a controller: Y takes the item the D-pad is on back off the letter", function()
    local ns = load({ letters = {} })
    local pad = require("padhand").On()
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    MW.Cursor({ name = "Linen Cloth", itemID = 2589, count = 3 })
    emptySlot(page).spec.onClick()
    frame(2)
    T.eq(#ns.Send.Items(), 1)
    -- What the bar under the window says Y does here.
    local function y()
        for _, h in ipairs(DaylightUI.Pad.HintList(ns.Window.frame)) do
            if h[1][1] == DaylightUI.Pad.KeyOf("Y") then return h[2] end
        end
    end
    pad.At(emptySlot(page))
    T.isnil(y(), "the empty slot has nothing to take back")
    local tile
    for _, b in ipairs(page.pieces) do if b.spec and b.spec.name == "Linen Cloth" then tile = b end end
    T.truthy(tile, "the item is on the letter")
    T.falsy(tostring(tile.spec.sub):find("Right%-click"), "it names no mouse button")
    pad.At(tile)
    T.eq(y(), REMOVE or "Remove")
    pad.Press("PAD4")
    frame(2)
    T.eq(#ns.Send.Items(), 0, "back in the bags")
end)

T.test("send: the controller turned on with an item attached, its line stops naming a right-click", function()
    local ns = load({ letters = {} })
    MW.Open()
    frame(20)
    local page = sendPage(ns)
    MW.Cursor({ name = "Linen Cloth", itemID = 2589, count = 3 })
    emptySlot(page).spec.onClick()
    frame(2)
    local function sub()
        for _, b in ipairs(page.pieces) do if b.spec and b.spec.name == "Linen Cloth" then return b.spec.sub end end
    end
    T.truthy(sub(), "with a mouse it says how")
    require("padhand").On()
    stub.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
    frame(2)
    T.isnil(sub())
end)
