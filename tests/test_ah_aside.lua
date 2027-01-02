local AHW = require("ahworld")
local stub = require("stub")

-- Auctionator or TSM on next to Daylight UI's Auction House window: one
-- question, should the window step aside (DaylightUI_AuctionHouse/Aside.lua).

local function login(opts)
    opts = opts or {}
    local DUI, A = AHW.Load({ auctions = {} }, {
        game = opts.game,
        before = function()
            _G.AuctionHouseFrame = nil
            for _, a in ipairs(opts.addons or {}) do stub.installedAddOns[a], stub.loadedAddOns[a] = true, true end
            _G.DaylightMogul = opts.mogul and {} or nil
            local db = opts.saved or {}
            _G.DaylightUIDB = db
            db.characters = db.characters or {}
            if opts.guide ~= false then
                local key = "Tester-" .. tostring(GetRealmName and GetRealmName() or "")
                if type(db.characters[key]) ~= "table" then db.characters[key] = {} end
                db.characters[key].install = "installed"
            end
        end,
    })
    _G.DaylightMogul = nil
    if opts.guide ~= false then DUI.Installer.MarkSeen() end
    if opts.fight then stub.EnterCombat() end
    if opts.on then DUI:Set("AuctionHouse", "enabled", true) end
    AHW.Advance(6)
    return A, DUI
end

local function asked() return stub.Asked() == "ahAside" end
local function ours() return DaylightUI:Get("AuctionHouse", "enabled") end
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end

for _, game in ipairs({ "forever", "retail" }) do
    local g = game == "retail" and "retail" or nil

    T.test("aside (" .. game .. "): Auctionator on asks at login, Yes hands over the game's window", function()
        local A = login({ game = g, on = true, addons = { "Auctionator" } })
        T.truthy(asked(), "asked")
        T.truthy(DaylightUIAsk.text:GetText():find("Auctionator", 1, true), "names the addon")
        T.eq(ours(), true, "nothing changes before the answer")
        stub.Answer(true)
        T.eq(ours(), false, "stepped aside")
        T.falsy(A.Window.Covers(), "the game's window is not covered")
        clean()
    end)

    T.test("aside (" .. game .. "): TSM on asks too, No keeps the window and is remembered", function()
        login({ game = g, on = true, addons = { "TradeSkillMaster" } })
        T.truthy(asked())
        T.truthy(DaylightUIAsk.text:GetText():find("TSM", 1, true))
        stub.Answer(false)
        T.eq(ours(), true, "kept")
        login({ game = g, on = true, addons = { "TradeSkillMaster" }, saved = _G.DaylightUIDB })
        T.falsy(asked(), "not asked again")
        clean()
    end)
end

T.test("aside: both on is one question naming both", function()
    login({ addons = { "Auctionator", "TradeSkillMaster" } })
    T.truthy(asked())
    local text = DaylightUIAsk.text:GetText()
    T.truthy(text:find("Auctionator", 1, true) and text:find("TSM", 1, true), text)
    stub.Answer(false)
    T.falsy(asked(), "no second one")
end)

T.test("aside: an addon installed later still gets asked about", function()
    login({ addons = { "Auctionator" } })
    stub.Answer(false)
    login({ addons = { "Auctionator", "TradeSkillMaster" }, saved = _G.DaylightUIDB })
    T.truthy(asked())
    T.falsy(DaylightUIAsk.text:GetText():find("Auctionator", 1, true), "Auctionator was answered already")
end)

T.test("aside: switched back on by hand after Yes, it isn't asked again", function()
    login({ addons = { "Auctionator" } })
    stub.Answer(true)
    DaylightUI:Set("AuctionHouse", "enabled", true)
    login({ addons = { "Auctionator" }, saved = _G.DaylightUIDB })
    T.eq(ours(), true)
    T.falsy(asked())
end)

T.test("aside: another profile that still has the window is asked for itself", function()
    login({ addons = { "Auctionator" } })
    stub.Answer(true)
    local saved = _G.DaylightUIDB
    saved.profileData.Other = {}
    saved.characters[DaylightUI.DB.CharKey()].profile = "Other"
    login({ addons = { "Auctionator" }, saved = saved })
    T.eq(DaylightUI.DB.ActiveName(), "Other")
    T.truthy(asked())
end)

T.test("aside: Escape changes nothing and asks again next login, not at every visit", function()
    login({ addons = { "Auctionator" } })
    DaylightUI.Widgets.CloseAsk()
    T.eq(ours(), true)
    AHW.Open()
    AHW.Advance(1)
    T.falsy(asked(), "not again the same session")
    login({ addons = { "Auctionator" }, saved = _G.DaylightUIDB })
    T.truthy(asked(), "next login")
end)

T.test("aside: Enter, pressed to chat, is no answer", function()
    login({ addons = { "Auctionator" } })
    DaylightUIAsk.keys:GetScript("OnKeyDown")(DaylightUIAsk.keys, "ENTER")
    T.truthy(asked(), "still up")
    T.eq(ours(), true)
end)

T.test("aside: logging in in a fight asks once it ends", function()
    login({ addons = { "Auctionator" }, fight = true })
    T.falsy(asked(), "not in a fight")
    stub.LeaveCombat(); AHW.Advance(1)
    T.truthy(asked())
end)

T.test("aside: a character the setup guide hasn't done is asked at the Auction House", function()
    login({ addons = { "Auctionator" }, guide = false })
    stub.Dismiss()
    if DaylightUI.InstallerUI.IsShown() then DaylightUI.InstallerUI.Frame():Hide() end
    T.falsy(asked(), "not at login")
    AHW.Open()
    AHW.Advance(1)
    T.truthy(asked())
    clean()
end)

T.test("aside: no question without the addons, with the game's window picked, or with Mogul", function()
    login()
    T.falsy(asked(), "neither addon")
    login({ addons = { "Auctionator" }, mogul = true })
    T.falsy(asked(), "Mogul has the Auction House")
    login({ addons = { "Auctionator" }, saved = { profileData = { ["DPS/Tank"] = { modules = { AuctionHouse = { enabled = false } } } } } })
    T.eq(ours(), false)
    T.falsy(asked(), "the game's window is the pick already")
    login({ game = "retail", addons = { "Auctionator" } })
    T.falsy(asked(), "off by default on retail")
end)
