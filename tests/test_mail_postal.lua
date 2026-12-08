local stub = require("stub")
local MW = require("mailworld")

-- Postal (and Postalmax) add their buttons and panels to the game's own MailFrame.
-- With one loaded, Daylight UI's mailbox makes way: the game's mailbox opens as
-- itself, in the Skins' look, and the ledger still counts.

local LETTERS = {
    { sender = "Brannoc Ironhide", subject = "Ore money", money = 15000 },
    { sender = "Thaxton Ashby", subject = "Hello" },
}

-- The client's addon list, as C_AddOns walks it. The fake game has no list of its own.
local function addons(names)
    C_AddOns.GetNumAddOns = function() return #names end
    C_AddOns.GetAddOnInfo = function(i) return names[i] end
end

local function load(spec)
    spec = spec or {}
    spec.letters = spec.letters or LETTERS
    spec.money = spec.money or 0
    if spec.enabled == false then
        spec.db = { profileData = { ["DPS/Tank"] = { modules = { Mailbox = { enabled = false } } } } }
    end
    local world = MW.world(spec)
    stub.Load({ before = function()
        world()
        addons(spec.addons or { "DaylightUI" })
        for _, name in ipairs(spec.loaded or {}) do stub.loadedAddOns[name] = true end
    end })
    return stub.mail
end

local function done()
    C_AddOns.GetNumAddOns, C_AddOns.GetAddOnInfo = nil, nil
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

local function gameMailbox(ns)
    T.falsy(ns.Window.frame and DaylightUI.Win.IsOpen(ns.Window.frame), "Daylight UI's window stays shut")
    T.eq(MailFrame:GetParent(), UIParent, "the game's mailbox is its own")
    T.truthy(MailFrame:IsVisible(), "and shows, for Postal's buttons")
    T.falsy(ns.Window.Covers(), "the Skins dress it")
    T.falsy(ns.Window.Covers("letter"))
    local link = ns.Window.swap and ns.Window.swap.link
    T.falsy(link and link:IsShown(), "no switch to a window that would not open")
end

T.test("mail postal: with Postal loaded the game's own mailbox opens, and the ledger still counts", function()
    local ns = load({ addons = { "DaylightUI", "Postal" }, loaded = { "DaylightUI", "Postal" } })
    T.eq(DaylightUI.mailAside, "Postal")
    T.falsy(DaylightUI.mailOwnWindow)
    T.eq(DaylightUI:Get("Mailbox", "enabled"), true, "the player's pick is never rewritten")
    MW.Open()
    frame(20)
    gameMailbox(ns)
    TakeInboxMoney(1)
    MW.Settle()
    T.eq(ns.Ledger.Range("session").kinds.players, 15000)
    MW.Leave()
    frame(10)
    T.eq(MailFrame:GetParent(), UIParent, "never parked while Postal has it")
    T.truthy(MW.Open())
    frame(10)
    gameMailbox(ns)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    done()
end)

T.test("mail postal: Postalmax, in any case, is found too", function()
    local ns = load({ addons = { "DaylightUI", "PostalMax" }, loaded = { "DaylightUI", "PostalMax" } })
    T.eq(DaylightUI.mailAside, "PostalMax")
    MW.Open()
    frame(20)
    gameMailbox(ns)
    done()
end)

T.test("mail postal: Postal installed but off changes nothing", function()
    local ns = load({ addons = { "DaylightUI", "Postal" }, loaded = { "DaylightUI" } })
    T.isnil(DaylightUI.mailAside)
    MW.Open()
    frame(20)
    T.truthy(DaylightUI.Win.IsOpen(ns.Window.frame), "Daylight UI's mailbox as before")
    T.eq(MailFrame:GetParent(), DaylightUI.Win.Followers.aside)
    done()
end)

T.test("mail postal: Postal loading after login is found as the mailbox opens", function()
    local ns = load({ addons = { "DaylightUI", "Postal" }, loaded = { "DaylightUI" } })
    T.truthy(DaylightUI.mailOwnWindow)
    stub.loadedAddOns.Postal = true
    MW.Open()
    frame(20)
    T.eq(DaylightUI.mailAside, "Postal")
    gameMailbox(ns)
    T.truthy(MW.IsOpen(), "the same mailbox visit goes on")
    MW.Leave()
    frame(10)
    T.eq(MailFrame:GetParent(), UIParent, "not parked again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    done()
end)

T.test("mail postal: switched off with Postal on stays the game's mailbox", function()
    local ns = load({ enabled = false, addons = { "DaylightUI", "Postal" }, loaded = { "DaylightUI", "Postal" } })
    MW.Open()
    frame(20)
    T.isnil(ns.Window.frame)
    T.eq(MailFrame:GetParent(), UIParent)
    T.truthy(MailFrame:IsVisible())
    done()
end)
