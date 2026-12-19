local AHW = require("ahworld")
local stub = require("stub")

-- The Auction House window: the game's AuctionHouseFrame parked under the
-- window kit's aside holder with this window in its place, the game's own one click
-- away (Win.Swap), the game's own in a fight, the header's sub line, the
-- first-visit card and the scan band.

local RKEY = "US-PvE"
local LINEN = 2589

-- The game's AuctionHouseFrame as the game drives it (wow-ui-source, forever):
-- Blizzard_AuctionHouseUI_Bootstrap.lua registers it with the player
-- interaction manager, so PLAYER_INTERACTION_MANAGER_FRAME_SHOW (Auctioneer)
-- loads the addon on demand the first time (ADDON_LOADED inside the load,
-- before the show) and ShowUIPanel's it; _HIDE HideUIPanel's it. Its OnHide
-- calls C_AuctionHouse.CloseAuctionHouse(): hiding the frame closes the AH.
-- The game's tab sizing (Mainline/SharedUIPanelTemplates.lua) and the AH tabs'
-- own numbers (Shared/Blizzard_AuctionHouseTab.lua).
local TAB_SIDES_PADDING, AH_TAB_PADDING, AH_MIN_TAB = 20, 20, 70
local AH_TABS = { "Buy", "Sell", "Auctions" }
local function tabResize(tab, padding, absoluteSize, minWidth, maxWidth)
    tab.Text:SetWidth(0)
    local width = tab.Text:GetStringWidth() + TAB_SIDES_PADDING + (padding or 0)
    minWidth = minWidth or (tab.Left:GetWidth() + tab.Right:GetWidth())
    if absoluteSize then width = absoluteSize
    elseif maxWidth and width > maxWidth then width = maxWidth
    elseif minWidth and width < minWidth then width = minWidth end
    tab.Text:SetWidth(width - TAB_SIDES_PADDING - (padding or 0))
    tab:SetWidth(width)
end
local function ahTabOnShow(self) PanelTemplates_TabResize(self, AH_TAB_PADDING, nil, AH_MIN_TAB) end
local function ahTabWidth(words) return math.max(AH_MIN_TAB, #words * 7 + TAB_SIDES_PADDING + AH_TAB_PADDING) end

local function gameAH()
    local base = _G.PanelTemplates_TabResize
    _G.PanelTemplates_TabResize = tabResize
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function() _G.PanelTemplates_TabResize = base end
    local world = CreateFrame("Frame")
    world:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
    world:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
    world:SetScript("OnEvent", function(_, event, kind)
        if kind ~= AHW.AUCTIONEER then return end
        local f = rawget(_G, "AuctionHouseFrame")
        if event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
            if not f then
                f = CreateFrame("Frame", "AuctionHouseFrame", UIParent)
                f:SetSize(800, 538)   -- Blizzard_AuctionHouseFrame.xml
                f.CloseButton = CreateFrame("Button", nil, f)
                -- Blizzard_AuctionHouseSearchBar.lua: SetSearchText is SearchBox:SetText
                f.SearchBar = CreateFrame("Frame", nil, f)
                f.SearchBar.SearchBox = CreateFrame("EditBox", nil, f.SearchBar)
                -- Buy, Sell, Auctions (AuctionHouseFrameDisplayModeTabTemplate): each
                -- sizes itself to its word as it shows (AuctionHouseFrameTabMixin:OnShow).
                f.Tabs = {}
                for i, words in ipairs(AH_TABS) do
                    local tab = CreateFrame("Button", "AuctionHouseFrameTab" .. i, f)
                    tab:SetSize(10, 32)
                    tab.Text = tab:CreateFontString(nil, "OVERLAY")
                    tab.Text:SetText(words)
                    tab.Left = tab:CreateTexture(nil, "BACKGROUND")
                    tab.Left:SetWidth(10)
                    tab.Right = tab:CreateTexture(nil, "BACKGROUND")
                    tab.Right:SetWidth(10)
                    tab.OnShow = ahTabOnShow
                    tab:SetScript("OnShow", function(self) self:OnShow() end)
                    f.Tabs[i] = tab
                end
                f:Hide()
                f:SetScript("OnHide", function() C_AuctionHouse.CloseAuctionHouse() end)
                stub.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
            end
            f:Show()
        elseif f then
            f:Hide()
        end
    end)
end

local function load(opts)
    opts = opts or {}
    local DUI, A = AHW.Load({ auctions = opts.auctions or {} }, {
        ruleset = opts.ruleset, prices = opts.prices,
        before = function()
            _G.AuctionHouseFrame = nil
            if opts.gamePicked then
                DaylightUIDB = { profileData = { ["DPS/Tank"] = { modules = { AuctionHouse = { enabled = false } } } } }
            end
            _G.DaylightMogul = opts.mogul and {} or nil
            gameAH()
        end,
    })
    _G.DaylightMogul = nil
    A.Replicate.SETTLE, A.Replicate.EMPTY_WAIT = 0, 0
    return A, DUI
end

-- One frame of the world: timers, then the follower's look.
local function frame(A, n)
    for _ = 1, n or 1 do
        AHW.Frame()
        DaylightUI.Win.Followers.Tick()
    end
end
local function settle(A)
    frame(A, 3)
    if A.Window.frame then stub.FinishFade(A.Window.frame) end
end

local function game() return rawget(_G, "AuctionHouseFrame") end
local function aside() return DaylightUI.Win.Followers.aside end
local function click(b) b:GetScript("OnClick")(b, "LeftButton") end
local function plain(fs) return (stub.Text(fs):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

T.test("ah window: opens in place of the game's, on Buy, the game's frame held aside", function()
    local A = load()
    AHW.Open()
    frame(A)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.truthy(A.Window.IsOpen(), "Daylight UI's window opens at the AH")
    T.eq(A.Window.frame.tab, "buy")
    T.eq(stub.Text(A.Window.frame.title), "Auction House")
    local g = game()
    T.truthy(g:IsShown(), "the game's frame stays shown: its OnHide would close the AH")
    T.eq(g:GetParent(), aside(), "held aside as it loaded")
    T.isnil(stub.ClipAncestor(g), "never under a clipping frame")
    T.eq(g:IsVisible(), true)
    T.truthy(AHW.IsOpen())
    -- the next visit: ours again, on Buy
    A.Window.ShowTab("sell")
    AHW.Close()
    settle(A)
    T.falsy(A.Window.IsOpen(), "the AH closing closes it")
    AHW.Open()
    frame(A)
    T.truthy(A.Window.IsOpen())
    T.eq(A.Window.frame.tab, "buy")
end)

T.test("ah window: closing it closes the AH, Esc too", function()
    local A = load()
    AHW.Open()
    frame(A)
    A.Window.Close()
    settle(A)
    T.falsy(AHW.IsOpen(), "an AH held aside would be open and out of sight")
    T.falsy(game():IsShown())
    AHW.Open()
    frame(A)
    T.eq(A.Window.OnKey("ESCAPE"), true)
    settle(A)
    T.falsy(AHW.IsOpen())
    T.eq(A.Window.OnKey("A"), false, "other keys go on to the game")
end)

T.test("ah window: the swap icon hands the AH to the game's window, its link brings ours back", function()
    local A = load()
    AHW.Open()
    frame(A)
    local icon = A.Window.frame.swap
    T.truthy(icon, "the header's swap icon")
    click(icon)
    settle(A)
    T.eq(DaylightUI:Get("AuctionHouse", "enabled"), false, "the pick is kept")
    T.falsy(A.Window.IsOpen(), "ours closes")
    T.truthy(AHW.IsOpen(), "the AH stays open in the game's window")
    T.eq(game():GetParent(), UIParent)
    T.truthy(game():IsShown())
    T.eq(game():GetWidth(), 800, "the game's own width back, or its lists run past its edge")
    local link = A.swap.link
    T.truthy(link and link:IsShown(), "the game's window has a way back")
    -- the next visit stays the game's
    AHW.Close()
    frame(A, 3)
    AHW.Open()
    frame(A, 3)
    T.falsy(A.Window.IsOpen())
    T.eq(game():GetParent(), UIParent, "left the game's while it's the pick")
    click(link)
    settle(A)
    T.eq(DaylightUI:Get("AuctionHouse", "enabled"), true)
    T.truthy(A.Window.IsOpen(), "ours is back, the AH still open")
    T.eq(game():GetParent(), aside())
    T.truthy(AHW.IsOpen())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- From a player's screenshot: after the swap the game's Buy tab ran across the
-- whole screen. Its tabs size themselves to their word as they show, and while
-- held aside (scale 0.001) a word measures hundreds of times too wide.
T.test("ah window: the swap hands over the game's AH with its tabs at their real size", function()
    local A = load()
    AHW.Open()
    frame(A)
    T.eq(game():GetParent(), aside(), "held aside while ours shows")
    T.truthy(game().Tabs[1]:GetWidth() > 200, "the game sized its tab while shrunk")
    click(A.Window.frame.swap)
    settle(A)
    T.eq(game():GetParent(), UIParent, "the game's window is back")
    for i, words in ipairs(AH_TABS) do
        T.eq(game().Tabs[i]:GetWidth(), ahTabWidth(words), words .. " tab fits its word, at least the game's 70")
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("ah window: the game's own AH in a fight, ours again after it", function()
    local A = load()
    stub.EnterCombat()
    AHW.Open()
    frame(A, 3)
    T.eq(game():GetParent(), UIParent, "not parked in the lockdown")
    T.falsy(A.Window.IsOpen())
    AHW.Close()
    frame(A)
    stub.LeaveCombat()
    frame(A)
    T.eq(game():GetParent(), aside(), "parked after the fight")
    stub.EnterCombat()
    frame(A)
    T.eq(game():GetParent(), UIParent, "a hidden frame goes back as a fight starts")
    stub.LeaveCombat()
    frame(A, 2)
    AHW.Open()
    frame(A)
    T.truthy(A.Window.IsOpen())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("ah window: with DaylightMogul loaded nothing is built or parked", function()
    local A = load({ mogul = true })
    T.eq(A.mogul, true)
    AHW.Open()
    frame(A, 3)
    T.isnil(A.Window.frame)
    T.eq(game():GetParent(), UIParent, "Mogul's to park")
    local page = DaylightUI.Options.Page and DaylightUI.Options.Page("AuctionHouse.window")
    if page then T.eq(page.hidden(), true, "no options page") end
end)

-- DaylightMogul parks the game's frame with the window kit (Win.Follow, aside)
-- and its "Game's Auction House" link lends it back. A player saw the AH close
-- at that click and no window at all on the next visit.
T.test("ah window: a frame lent to the game shows, and the next visit parks it again", function()
    local A = load({ mogul = true })
    local seen = {}
    local def = DaylightUI.Win.Follow({ key = "mogul-ah", frames = { ah = game }, aside = { ah = true },
        changed = function(_, shown, away) seen[#seen + 1] = { shown = shown, away = away } end })
    local F = DaylightUI.Win.Followers
    AHW.Open()
    frame(A, 3)
    T.eq(game():GetParent(), aside(), "held aside as it loaded")
    T.truthy(F.Parked(def, "ah") and F.Shown(def, "ah"), "the follower saw it open")
    T.truthy(seen[1] and seen[1].shown, "Mogul's window is told to open")
    -- the link: the game's own window for this visit
    T.eq(F.Lend(def, "ah"), true)
    frame(A, 3)
    T.truthy(AHW.IsOpen(), "the AH stays open")
    T.eq(game():GetParent(), UIParent, "the game's window is back on screen")
    T.truthy(game():IsVisible(), "and seen")
    T.eq(game():GetWidth(), 800)
    -- closed, then the next visit
    AHW.Close()
    frame(A, 3)
    T.falsy(game():IsShown())
    T.eq(game():GetParent(), aside(), "parked again once closed")
    local before = #seen
    AHW.Open()
    frame(A, 3)
    T.truthy(AHW.IsOpen())
    T.truthy(game():IsShown(), "the game's frame shows again, held aside")
    T.truthy(seen[before + 1] and seen[before + 1].shown, "Mogul's window is told to open again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("ah window: the sub line says how fresh the prices are, with the Full scan link", function()
    local A = load()
    AHW.Open()
    frame(A)
    local f = A.Window.frame
    T.truthy(plain(f.sub):find("no prices yet", 1, true), plain(f.sub))
    T.truthy(A.Window.scanLink:IsShown(), "Full scan is there")
    A.Store.Record(RKEY, tostring(LINEN), 10, 20, A.Game.Now() - 7200)
    A.Fire("PricesChanged", RKEY)
    T.truthy(plain(f.sub):find("prices from 2 h ago", 1, true), plain(f.sub))
    T.truthy(plain(f.sub):find("1 item known", 1, true), plain(f.sub))
end)

T.test("ah window: the first-visit card offers a scan until Not now", function()
    local A = load()
    AHW.Open()
    frame(A)
    local card = A.Window.Offer()
    T.truthy(card and card:IsShown(), "no full scan yet: the card")
    click(card.later)
    settle(A)
    T.eq(A.Store.Offered(RKEY), true, "noted")
    T.falsy(A.Window.OfferWanted(), "not wanted")
    T.falsy(card:IsShown(), "Not now fades it away")
    T.eq(A.Store.Offered(RKEY), true, "and it stays away")
    A.Window.Close()
    settle(A)
    AHW.Open()
    frame(A)
    T.falsy(card:IsShown())
end)

T.test("ah window: a full scan opens the band and the card steps aside", function()
    local A = load({ auctions = { { itemID = LINEN, count = 20, buyout = 200 } } })
    AHW.Open()
    frame(A)
    click(A.Window.Offer().scan)
    T.truthy(A.Scan.Running(), "Scan now starts a full scan")
    T.eq(A.ScanBand.State(), "scanning")
    T.truthy(A.ScanBand.frame:IsShown())
    T.falsy(A.Window.OfferWanted())
    AHW.Settle()
    frame(A, 3)
    T.falsy(A.Scan.Running(), "the scan finished")
    T.eq(A.ScanBand.State(), "done")
    T.truthy(A.Store.FullScanAt(RKEY))
    T.falsy(A.Window.OfferWanted(), "a full scan done: no card")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("ah window: opens on the tab picked in the options, or the one left open", function()
    local A, DUI = load()
    DUI:Set("AuctionHouse", "openOn", "sell")
    AHW.Open()
    frame(A)
    T.eq(A.Window.frame.tab, "sell")
    A.Window.ShowTab("auctions")
    A.Window.Close()
    settle(A)
    DUI:Set("AuctionHouse", "openOn", "last")
    AHW.Open()
    frame(A)
    T.eq(A.Window.frame.tab, "auctions", "the tab left open last time")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("ah options: own section, and its buttons clear lists and prices", function()
    local A, DUI = load({ prices = true })
    local Options = DUI.Options
    local s = Options.Section("AuctionHouse")
    T.truthy(s, "the Auction House has its own section")
    T.eq(#s.pages, 3)
    local function button(label)
        for _, p in ipairs(s.pages) do
            for _, g in ipairs(p.groups) do
                for _, item in ipairs(g.items) do if item.label == label then return item end end
            end
        end
    end
    A.BuyPage.SetFavorite(LINEN, true)
    button("Clear favorites").func()
    T.deq(A.BuyPage.Favorites(), {})
    A.Store.Record(RKEY, tostring(LINEN), 100, 5, A.Game.Now())
    T.truthy(A.Store.Min(RKEY, tostring(LINEN)))
    button("Forget every price").func()
    T.isnil(A.Store.Min(RKEY, tostring(LINEN)))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- ChatFrameUtil.InsertLink (Blizzard_ChatFrameBase, Mainline overrides) with no
-- chat box open: when AuctionHouseFrame:IsVisible() it puts the item's name in
-- the frame's search box (SetSearchText, Buy mode). Bags and profession
-- Shift-clicks all come this way.
local function insertLink(name)
    local f = game()
    if not (f and f:IsVisible()) then return false end
    f.SearchBar.SearchBox:SetText(name)
    return true
end

T.test("ah window: a Shift-clicked item is searched on Buy", function()
    local A = load()
    AHW.Open()
    frame(A)
    A.Window.ShowTab("sell")
    local searched = {}
    local submit = A.BuyPage.Submit
    A.BuyPage.Submit = function(text) searched[#searched + 1] = text end
    T.truthy(insertLink("Linen Cloth"), "the game's frame counts as visible while held aside")
    A.BuyPage.Submit = submit
    T.deq(searched, { "Linen Cloth" })
    T.eq(A.Window.frame.tab, "buy", "Buy comes up to show it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The same item Shift-clicked again after another search. The fake box here
-- is the strict case: it only runs OnTextChanged when its text really changes.
T.test("ah window: the same item Shift-clicked again is searched again", function()
    local A = load()
    AHW.Open()
    frame(A)
    local box = game().SearchBar.SearchBox
    local function shiftClick(name)
        if box:GetText() ~= name then box:SetText(name) end
    end
    local searched = {}
    local submit = A.BuyPage.Submit
    A.BuyPage.Submit = function(text) searched[#searched + 1] = text end
    shiftClick("Linen Cloth")
    A.BuyPage.Submit("Silk Cloth")
    shiftClick("Linen Cloth")
    A.BuyPage.Submit = submit
    T.deq(searched, { "Linen Cloth", "Silk Cloth", "Linen Cloth" })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Logged in with the game's window picked: Daylight UI's was never built, and
-- the link on the game's window still brings it back.
T.test("ah window: the link brings ours back after a login with the game's picked", function()
    local A = load({ gamePicked = true })
    T.eq(DaylightUI:Get("AuctionHouse", "enabled"), false)
    AHW.Open()
    frame(A, 3)
    T.falsy(A.Window.IsOpen())
    local link = A.swap.link
    T.truthy(link and link:IsShown(), "the game's window has a way back")
    click(link)
    settle(A)
    T.eq(DaylightUI:Get("AuctionHouse", "enabled"), true)
    T.truthy(A.Window.IsOpen(), "ours opens, the AH still open")
    T.eq(game():GetParent(), aside())
    T.truthy(AHW.IsOpen())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("ah window: your gold shows at the right of the sub line and follows it", function()
    local A = load()
    local gold = 123456
    _G.GetMoney = function() return gold end
    AHW.Open()
    frame(A)
    local f = A.Window.frame
    T.truthy(plain(f.money):find("12", 1, true), plain(f.money))
    local _, rel, relPoint, _, y = f.money:GetPoint(1)
    T.eq(rel, f.close); T.eq(relPoint, "BOTTOMRIGHT")
    T.truthy(y <= -DaylightUI.Win.UNDER_TABS_GAP, "under the tab row, clear of a picked tab's underline: " .. y)
    gold = 223456
    stub.FireEvent("PLAYER_MONEY")
    for _ = 1, 10 do
        local d = DaylightUI.Motion.Driver()
        if d then stub.RunOnUpdate(d, 0.1) end
    end
    T.truthy(plain(f.money):find("22", 1, true), "counted to the new amount: " .. plain(f.money))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game's Auction House frame, held aside, still plays its own open and
-- close sounds (its OnShow/OnHide), so under the game's window sounds
-- Daylight UI's window adds no second one.
T.test("ah window: under the game's window sounds it plays none of its own", function()
    local A = load()
    DaylightUI:Set("general", "soundKinds.windows", "game")
    stub.RunTimers()
    local kits = {}
    _G.SOUNDKIT = { IG_CHARACTER_INFO_OPEN = 1, IG_CHARACTER_INFO_CLOSE = 2 }
    _G.PlaySound = function(kit) kits[#kits + 1] = kit end
    stub.Advance(1)
    AHW.Open()
    settle(A)
    T.truthy(A.Window.IsOpen())
    AHW.Close()
    settle(A)
    for _, k in ipairs(kits) do T.truthy(k ~= 1 and k ~= 2, "never the character window's: " .. k) end
end)

-- Under Daylight UI's soft sounds the parked game frame's own open sound is
-- muted and swapped for the soft one, which Daylight UI's window plays too:
-- heard once, never the game's and the soft one together.
T.test("ah window: under soft sounds opening is heard once, softly", function()
    local files, kits, muted = {}, {}, {}
    local A = AHW.Load({ auctions = {} }, { before = function()
        _G.AuctionHouseFrame = nil
        _G.SOUNDKIT = { AUCTION_WINDOW_OPEN = 5274, AUCTION_WINDOW_CLOSE = 5275 }
        _G.PlaySound = function(kit) kits[#kits + 1] = kit end
        _G.PlaySoundFile = function(file) files[#files + 1] = file end
        _G.MuteSoundFile = function(id) muted[id] = true end
        gameAH()
    end })
    local _, ns = A, stub.auctionhouse
    ns.Replicate.SETTLE, ns.Replicate.EMPTY_WAIT = 0, 0
    stub.Advance(1)
    for k in pairs(files) do files[k] = nil end
    T.truthy(muted[567482] and muted[567499], "the game's Auction House sounds are muted")
    AHW.Open()
    -- the game's frame plays its kit as it shows (AuctionHouseFrameMixin:OnShow)
    PlaySound(SOUNDKIT.AUCTION_WINDOW_OPEN)
    settle(ns)
    T.truthy(ns.Window.IsOpen())
    local soft = 0
    for _, f in ipairs(files) do if f == DaylightUI.Sound.FILES.open then soft = soft + 1 end end
    T.eq(soft, 1, "one soft open: " .. table.concat(files, ", "))
end)
