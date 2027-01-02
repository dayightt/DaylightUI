-- Auctionator and TSM work in the game's own Auction House window, or bring
-- one of their own. With either on, one question asks whether Daylight UI's
-- window should step aside. Yes flips the window's own switch ("enabled"), so
-- it applies at once and both addons stay on. Nothing changes without an answer.
--
-- No is remembered per addon for the account, beside the clash box's "Keep
-- both". Yes is remembered in the profile, like the switch it flips: a player
-- who later brings the window back isn't asked again, and another profile that
-- still has the window is. Escape asks again next login.

local _, ns = ...
local DUI = DaylightUI
local L = ns.L

local Aside = {
    KEY = "ahAside",
    DELAY = 4,   -- seconds after login, behind the clash box
    ADDONS = {
        { addon = "Auctionator", label = "Auctionator" },
        { addon = "TradeSkillMaster", label = "TSM" },
    },
}
ns.Aside = Aside

local asked = false   -- once a session

-- The addons to ask about now, in the list's order.
function Aside.Due()
    local out = {}
    if not (ns.swap and ns.swap.Ours()) then return out end
    local kept = DUI.DB.Root().clashKept or {}
    local done = ns.Setting("asideAsked") or {}
    for _, a in ipairs(Aside.ADDONS) do
        if C_AddOns.IsAddOnLoaded(a.addon) and not kept[a.addon] and not done[a.addon] then out[#out + 1] = a end
    end
    return out
end

local function stepAside(due)
    for _, a in ipairs(due) do DUI:Set("AuctionHouse", "asideAsked." .. a.addon, true) end
    DUI:Set("AuctionHouse", "enabled", false)
end

local function keep(due)
    local root = DUI.DB.Root()
    root.clashKept = root.clashKept or {}
    for _, a in ipairs(due) do root.clashKept[a.addon] = true end
end

local function question(due)
    if #due > 1 then
        return string.format(L["%s and %s are on. Should Daylight UI's Auction House window step aside for them? You can change this any time in the Auction House options."],
            due[1].label, due[2].label)
    end
    return string.format(L["%s is on. Should Daylight UI's Auction House window step aside for it? You can change this any time in the Auction House options."],
        due[1].label)
end

function Aside.Ask()
    if asked or DUI.InstallerUI.IsShown() then return end
    if InCombatLockdown() then return DUI.AfterCombat(Aside.Ask, "ah:aside") end
    local due = Aside.Due()
    if #due == 0 then return end
    asked = true
    DUI.Widgets.Ask({
        key = Aside.KEY,
        title = AUCTION_HOUSE or L["Auction House"],
        text = question(due),
        yes = L["Step aside"], no = L["Keep Daylight UI's"],
        noEnter = true,
        onYes = function() stepAside(due) end,
        onNo = function() keep(due) end,
        onClose = function() end,
    })
end

-- At login only on a character that is set up: the setup guide goes first.
-- Anyone missed then (the guide was up) is asked at the auctioneer.
function Aside.AtLogin()
    local I = DUI.Installer
    if (I.State() == nil and I.PadState() == nil) or I.Needed() then return end
    Aside.Ask()
end

ns.On("Login", function() C_Timer.After(Aside.DELAY, Aside.AtLogin) end)
ns.On("AHOpened", Aside.Ask)
