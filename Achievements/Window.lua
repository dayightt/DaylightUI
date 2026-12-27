-- Retail's achievements window: Achievements, Guild, Statistics, and the same beside
-- another player's. The game still runs its own (Blizzard_AchievementUI, loaded by the game
-- when first asked for, never from here): its window waits out of sight (Win.Follow) and
-- this one shows in its place.
--
-- This window's tabs never touch the game's, so what the game's window does says little
-- about what was wanted. What was asked for does: each way in ends in one of three global
-- functions (its key and buttons, one achievement, a player to compare with), and those are
-- listened to (hooksecurefunc). The game's window may close itself on a press that only
-- meant another tab here; this one then stands alone and listens for Escape itself.

local _, DUI = ...
DUI.Achievements = DUI.Achievements or {}
local ns = DUI.Achievements
local L = DUI.L
local Win = DUI.Win
local Style = DUI.Style
local D = ns.Data

local Window = {}
ns.Window = Window

Window.NAME = "DaylightUIAchievements"
Window.W, Window.H = 1100, 680
Window.MIN_H = 560
Window.ICON = "Interface\\Icons\\Achievement_General"
Window.KIND = "achievements"            -- the followed window's key
Window.tab = "mine"                     -- "mine", "guild" or "stats": the last one this session
Window.WAIT = 0.5                       -- steps move on in bursts: painted once, this much later

local GAME_TAB = { "mine", "guild", "stats" }

function ns.Setting(key) return ns.module and ns.module.db and ns.module.db[key] end

function Window.Game()
    local g = _G.AchievementFrame
    return type(g) == "table" and g or nil
end

local function isOpen() return Window.frame ~= nil and Win.IsOpen(Window.frame) end
local function parked() return Window.follow ~= nil and Win.Followers.Parked(Window.follow, Window.KIND) end

-- The page behind a tab: comparing has its own two.
local function pageId(tab)
    if not Window.versus then return tab end
    return tab == "stats" and "versusstats" or "versus"
end
local function viewOf(id) return ns.View[id] or ns.Stats[id] end
function Window.View() return viewOf(pageId(Window.tab)) end

-- The compared player: { name, token }

function Window.Their() return Window.versus and Window.versus.name or "" end
function Window.TheirColor() return Style.ClassTextColor(Window.versus and Window.versus.token) end

-- Header

function Window.Header()
    local f = Window.frame
    if not f then return end
    local pop, title, sub = ns.Rows.Pop, ACHIEVEMENTS or L["Achievements"], nil
    if Window.versus then
        local r, g, b = Window.TheirColor()
        title = string.format(L["Compare with %s"], Window.Their())
        sub = string.format(L["You %s"], pop(D.Big(D.Points(false)))) .. "  ·  " .. Win.Parts.Hex({ r, g, b }) .. Window.Their() .. "|r " .. pop(D.Big(D.TheirPoints()))
    elseif Window.tab == "stats" then sub = L["This character's numbers"]
    else
        local guild = Window.tab == "guild"
        local done, total = D.Totals(guild)
        sub = string.format(L["%s points"], pop(D.Big(D.Points(guild)))) .. "  ·  " .. string.format(L["%s of %s earned"], pop(D.Big(done)), D.Big(total))
    end
    Win.SetTitle(f, title, nil, sub)
    Style.InkText(f.sub, "LABEL")
    if Window.versus then
        f.portrait:SetTexCoord(0, 1, 0, 1)
        D.TheirFace(f.portrait)
    else Win.SetIcon(f, Window.ICON) end
end

-- Tabs and pages

local function tabs()
    local only = D.Only() ~= nil
    Win.ShowTabs(Window.frame, function(id) return not only and not (Window.versus and id == "guild") end)
end

function Window.ShowTab(tab)
    local f = Window.frame
    if not f then return end
    if Window.tab ~= tab or f.current ~= pageId(tab) then D.StopSearch() end
    Window.tab = tab
    tabs()
    -- Before the page paints: it shows the list known from last time.
    if not Window.versus and tab ~= "stats" then ns.Scan.Want(tab) else ns.Scan.Rest() end
    Win.PickTab(f, tab)
    Win.ShowPage(f, pageId(tab))
    Window.Header()
end

-- Repaint once, next frame, however many events came. "scan": the walk ended, which only
-- the first page and "almost there" show.
local dirty = {}
function Window.Refresh(what)
    if not isOpen() then return end
    dirty[what or "all"] = true
    if Window.waiting then return end
    Window.waiting = true
    C_Timer.After(0, function()
        Window.waiting = false
        local d = dirty
        dirty = {}
        if not isOpen() then return end
        local V = Window.View()
        if d.all then
            Window.Header()
            V.Render(true)
        elseif V.cat == "first" or V.cat == "close" then V.RenderList(true) end
    end)
end

-- Open, close

local function place(f)
    local s = Window.spot and Window.spot.Get()
    if s then return Win.PlaceTop(f, s[1], s[2]) end
    f:ClearAllPoints()
    local g = Window.Game()
    if not (g and Win.Followers.PlaceOn(f, g)) then f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", DUI.Movers.AreaX("TOPLEFT", 16), -104) end
end

-- Open without the game's window behind it, or not. Alone, Escape is heard here, and the
-- game's sounds, which its window plays otherwise, are played here too.
local function alone(on)
    Window.alone = on
    local f = Window.frame
    f.duiGameSounds = on and { open = "ACHIEVEMENT_MENU_OPEN", close = "ACHIEVEMENT_MENU_CLOSE" } or { open = false, close = false }
    if on then Window.escape = Window.escape or DUI.Motion.EscapeFor(function() if isOpen() then Window.Close() end end) end
    if Window.escape then DUI.Motion.EscapeShown(Window.escape, on) end
end

function Window.Open(tab)
    local f = Window.frame
    if not f or not D.Allowed() then return end
    Window.closing = nil
    tab = tab or Window.tab
    local g = Window.Game()
    alone(not (g and g:IsShown() and parked()))
    if isOpen() then return Window.ShowTab(tab) end
    if Window.alone then D.call(D.api("C_AchievementTelemetry", "ShowAchievements")) end
    place(f)
    Window.ShowTab(tab)
    Win.Open(f)
end

local function shut()
    ns.Scan.Rest()
    D.StopSearch()
    Window.closing = nil
    if DUI.Widgets.CloseMenu then DUI.Widgets.CloseMenu() end
    Win.Shut(Window.frame)
    if Window.escape then DUI.Motion.EscapeShown(Window.escape, false) end
    Window.alone, Window.versus = false, nil
end

function Window.Close()
    if not Window.frame then return end
    if isOpen() then shut() end
    local g = Window.Game()
    if g and g:IsShown() and parked() then Win.HideGame(g) end
end

-- Going places

local function own() Window.versus = nil end

-- One achievement or statistic, wherever it lives.
function Window.GoTo(id)
    local a = D.Info(id)
    if not (a and Window.frame and D.Allowed()) then return false end
    if a.stat then
        Window.ShowStat(id)
        return true
    end
    if a.guild then own() end
    Window.Open(a.guild and "guild" or "mine")
    Window.View().Go(id)
    return true
end
function Window.ShowStat(id)
    Window.Open("stats")
    Window.View().Go(id)
end

-- For Daylight UI's own links (the quest tracker, guild news): true when this window took it.
function Window.Show(id)
    if not (Window.Ours() and Window.frame) then return false end
    own()
    return Window.GoTo(id)
end

-- One achievement from Daylight UI's own code, in either game: its own window, in a fight
-- too, else the game's. The game's is only opened once the game itself has loaded it:
-- loaded from an addon, it would run as one from then on.
local function gameOpener()
    local loaded = DUI.IS_RETAIL and Window.Game() or not DUI.IS_RETAIL and DUI.Legacy.Window.Game()
    local open = _G[DUI.IS_RETAIL and "ShowAchievementFrameForAchievement" or "ShowLegacyChallenge"]
    return loaded and not InCombatLockdown() and type(open) == "function" and open or nil
end
function DUI.CanShowAchievement()
    local W = DUI.IS_RETAIL and Window or DUI.Legacy.Window
    return W.frame ~= nil and W.Ours() or gameOpener() ~= nil
end
function DUI.ShowAchievement(id)
    if DUI.IS_RETAIL then
        if Window.Show(id) then return end
    elseif DUI.Legacy.Window.ShowChallenge(id) then return end
    local open = gameOpener()
    if open then return DUI.SafeCall(open, id) end
    DUI.ShowError(InCombatLockdown() and ERR_NOT_IN_COMBAT or L["Open the achievements window once to view it from here."])
end

-- The one shown is the one asked for: then a tracker click closes the window.
function Window.Shows(id)
    local V = isOpen() and Window.View()
    return V and V.sel ~= nil and V.sel == D.Displayed(id) or false
end

-- What the game was asked

-- The key, the buttons, and the first half of opening one achievement: the pick that may
-- follow in the same breath (asked.pick) takes a closing back.
local function toggled(...)
    if not (Window.Ours() and Window.frame and D.Allowed()) then return end
    local stats, guild = ...
    local want = stats and "stats" or guild and "guild" or "mine"
    local g = Window.Game()
    local free = not parked()
    local was, tab = Window.versus, Window.tab
    if free then Win.HideGame(g) end
    if not isOpen() or was or want ~= tab or want == "guild" then
        own()
        return Window.Open(want)
    end
    -- The game's tracker, clicked on what the game's window has picked: closes it only
    -- when this window shows that one too.
    local tracker = select("#", ...) == 0
    if tracker then
        local list = _G.AchievementFrameAchievements
        local id = type(list) == "table" and list.selection
        if type(id) == "number" and not Window.Shows(id) then
            Window.GoTo(id)
            return
        end
    end
    alone(not g:IsShown())
    Window.closing = tracker and "tracker" or "key"
    C_Timer.After(0, function() if Window.closing then Window.Close() end end)
end

local function picked(id, force)
    if not (Window.Ours() and Window.frame) then return end
    if not isOpen() and not force then return end
    -- The tracker picks it again right after, when the game's window was the closed one.
    if Window.closing == "tracker" and Window.Shows(id) then return end
    Window.GoTo(id)
end

local function compared(unit)
    -- The first time ever, in a fight, the game's window can't be put away: it owns the
    -- compared player, so it is left to show them.
    if not (Window.Ours() and Window.frame and parked()) then return end
    local name = GetUnitName(unit)
    if type(name) == "nil" or DUI.IsSecret(name) then name = L["Them"] end
    local _, token = UnitClass(unit)
    Window.versus = { name = name, token = token }
    ns.View.versus.cat, ns.View.versus.sel, ns.View.versus.chip = nil, nil, "all"
    Window.Open("mine")
end

local hooked
local function listen()
    if hooked or type(_G.AchievementFrame_ToggleAchievementFrame) ~= "function" then return end
    hooked = true
    hooksecurefunc("AchievementFrame_ToggleAchievementFrame", toggled)
    hooksecurefunc("AchievementFrame_SelectAchievement", picked)
    hooksecurefunc("AchievementFrame_DisplayComparison", compared)
end

-- The game's window shown or hidden behind this one.
function Window.Changed(_, shown)
    if not shown then
        if isOpen() and not Window.alone then shut() end
        return
    end
    -- Shown by something that asked for nothing (another addon).
    if not isOpen() then return Window.Open() end
    alone(false)
end

-- Which window opens, Daylight UI's or the game's (Win.Swap)

function Window.Ours() return Window.swap ~= nil and Window.swap.Ours() end

-- The game's window is out of sight under this one, so the Skins leave it alone.
function Window.Covers()
    if not (Window.follow and Window.Ours()) then return false end
    local g = Window.Game()
    return not (g and g:IsShown() and not parked())
end

local function pick(ours)
    if ours then
        if not Window.frame then Window.Build(ns.module) end
        local g = Window.Game()
        if g and g:IsShown() and not parked() then
            local tab = GAME_TAB[g.selectedTab]
            Win.HideGame(g)
            Window.Open(tab)
        end
        return
    end
    if not Window.follow then return end
    Win.Followers.Release(Window.follow, Window.KIND)
    if isOpen() then shut() end
end

function Window.InitSwap()
    Window.swap = Win.Swap({ scope = "Achievements", game = Window.Game, addon = "Blizzard_AchievementUI", apply = pick })
end

-- Size and spot

function Window.SaveSpot(x, y) if Window.spot then Window.spot.Save(x, y) end end
function Window.ResetSpot()
    if not (ns.module and ns.module.db) then return end
    if Window.sizer then Window.sizer.Reset() end
    if Window.spot then Window.spot.Reset() end
end
function Window.Resized(_, _, live)
    if not isOpen() then return end
    local V = Window.View()
    if live then V.Stretch() else V.Render(true) end
end

function Window.Apply()
    local f = Window.frame
    if not f then return end
    f:SetScale(Win.Scale(ns.Setting("scale")))
    if isOpen() then
        if Window.spot.Get() then place(f) end
        Window.Header()
        Window.View().Render(true)
    end
    Win.Repaint(f)
end

-- Events

local function steps()
    ns.Scan.Moved()
    if Window.moving or not isOpen() then return end
    Window.moving = true
    C_Timer.After(Window.WAIT, function()
        Window.moving = nil
        if isOpen() then Window.View().Moved() end
    end)
end
local function tracked()
    local V = isOpen() and Window.View()
    if V and V.TrackedChanged then V.TrackedChanged() end
end

local EVENTS = {
    ACHIEVEMENT_EARNED = function(id)
        ns.Scan.Earned(id)
        Window.Refresh()
    end,
    CRITERIA_UPDATE = steps,
    CONTENT_TRACKING_UPDATE = tracked,
    TRACKED_ACHIEVEMENT_LIST_CHANGED = tracked,
    ACHIEVEMENT_SEARCH_UPDATED = function() D.SearchDone() end,
    RECEIVED_ACHIEVEMENT_MEMBER_LIST = function(id)
        ns.Rows.MembersCame(id)
        local d = isOpen() and Window.View().page.detail
        if d and d.a and d.a.id == id then d.Fill(d.a, true) end
    end,
    GET_ITEM_INFO_RECEIVED = function(item)
        local d = isOpen() and Window.View().page.detail
        if d and d.a and d.waits == item then d.Fill(d.a, true) end
    end,
    INSPECT_ACHIEVEMENT_READY = function() if Window.versus then Window.Refresh() end end,
}
EVENTS.ITEM_DATA_LOAD_RESULT = EVENTS.GET_ITEM_INFO_RECEIVED
for _, e in ipairs({ "UNIT_PORTRAIT_UPDATE", "PORTRAITS_UPDATED", "DISPLAY_SIZE_CHANGED" }) do
    EVENTS[e] = function() if Window.versus and isOpen() then Window.Header() end end
end

function Window.Build(mod)
    ns.module = mod
    if Window.frame then return Window.frame end
    local f = Win.New({ name = Window.NAME, escape = false, back = "Achievements", w = Window.W, h = Window.H, portrait = true })
    Window.frame = f
    f.onClose = Window.Close
    Window.spot = Win.Spot(f, function() return ns.module and ns.module.db end, place)
    Win.SetIcon(f, Window.ICON)
    Window.swap.Icon(f)
    for _, id in ipairs({ "mine", "guild", "stats", "versus", "versusstats" }) do
        local V = viewOf(id)
        Win.AddPage(f, id, { Build = V.Build, Fill = V.Fill, pieces = V.Pieces, w = Window.W, h = Window.H })
    end
    Win.Tabs(f, { { id = "mine", text = ACHIEVEMENTS or L["Achievements"] }, { id = "guild", text = GUILD or L["Guild"] },
        { id = "stats", text = STATISTICS or L["Statistics"] } }, function(id) Window.ShowTab(id) end)
    Win.Drag(f, { save = Window.SaveSpot, reset = Window.ResetSpot })
    Win.WheelScale(f, function() return ns.Setting("scale") end, function(v) DUI:Set("Achievements", "scale", v) end)
    Window.sizer = Win.Resizable(f, { db = function() return ns.module and ns.module.db end,
        base = function() return Window.W, Window.H end, shared = true, minH = Window.MIN_H,
        save = Window.SaveSpot, resized = Window.Resized, follow = function() return Window.follow end })
    DUI.Movers.onResetAll[#DUI.Movers.onResetAll + 1] = Window.ResetSpot
    for e, fn in pairs(EVENTS) do DUI.RegisterEvent(e, function(_, ...) fn(...) end) end
    listen()
    DUI.RegisterEvent("ADDON_LOADED", listen)
    -- Held aside, not hidden: its code picks rows in lists that are only filled while it
    -- shows, and its comparison lets the other player go once hidden.
    Window.follow = Win.Follow({ key = Window.KIND, frames = { [Window.KIND] = Window.Game }, aside = { [Window.KIND] = true },
        changed = Window.Changed,
        width = function() return f:GetWidth() * f:GetScale() end, leave = function() return not Window.Ours() end })
    Window.Apply()
    return f
end
