-- Retail's group finder window: a rail of pages (Rail.lua) and the picked one beside it.
-- The game still runs its own: every key, link, NPC and the queue eye open PVEFrame,
-- which waits under the kit's hidden frame (Win.Follow), and this window shows in its
-- place on the page the game was asked for. PVEFrame_ShowFrame is where all of them
-- meet, so a hook on it says which page that is.
--
-- The game doesn't know which page of this window shows. Its keys close the window when
-- the game's own page is the one asked for, so PVEFrame_ToggleFrame is checked as well:
-- what counts is the page the player sees.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local ns = DUI.Lfg
local L = DUI.L
local Win, Style = DUI.Win, DUI.Style
local Retail = ns.Retail
local Data = Retail.Data

Retail.NAME = "DaylightUILfg"
Retail.W, Retail.H = 1180, 660
Retail.MIN_W, Retail.MIN_H = 1000, 600
Retail.SOUNDS = { open = "IG_CHARACTER_INFO_OPEN", close = "IG_CHARACTER_INFO_CLOSE" }

-- The last page shown on each side of the game's window, and the last category.
Retail.last = {}

local function setting(key) return ns.module and ns.module.db and ns.module.db[key] end
local function db() return ns.module and ns.module.db end

function Retail.Game()
    local g = _G.PVEFrame
    return type(g) == "table" and g or nil
end

local function isOpen() return Retail.frame ~= nil and Win.IsOpen(Retail.frame) end

-- Is one of the pages in view that the game counts as its premade groups?
function Retail.Looking()
    if not isOpen() then return false end
    local kind = Data.Kind(Retail.page or "")
    return kind == "find" or kind == "group"
end

-- As wide as the design, less on a screen that has no room for it.
local function baseWidth()
    local room = UIParent:GetWidth() / Win.Scale(setting("scale")) - 32
    return math.max(Retail.MIN_W, math.min(Retail.W, room))
end

-- The words under the title: what is going on (each page's file adds its part), or
-- the page's name while nothing is.
Retail.Status = {}
function Retail.Header()
    local f = Retail.frame
    if not f then return end
    local parts = {}
    for _, fn in ipairs(Retail.Status) do
        local ok, text = DUI.SafeReturn(fn)
        if ok and text then parts[#parts + 1] = text end
    end
    local row = Retail.rail.rows[Retail.page]
    local season = #parts == 0 and Data.On(Retail.page or "", "PVPUIFrame") and Retail.Pvp.SeasonTitle()
    Win.SetTitle(f, DUNGEONS_BUTTON or L["Group Finder"], nil, #parts > 0 and table.concat(parts, "  ·  ") or season or row and row.spec.text or "")
end

-- A page that is locked, with the game's reason; until every page is made, also one
-- that is still the game's, with the way there.
local function buildNote(page)
    page.title = Style.Text(page, Style.SIZE.title, "CENTER")
    page.title:SetPoint("BOTTOM", page, "CENTER", 0, 24)
    Style.InkText(page.title, "VALUE")
    page.text = Style.Text(page, Style.SIZE.body, "CENTER")
    page.text:SetPoint("TOP", page.title, "BOTTOM", 0, -8)
    page.text:SetWidth(460)
    Style.InkText(page.text, "TEXT")
    page.link = DUI.Widgets.Link(page)
    page.link.SetLabel(L["Use the game's own window"])
    page.link:SetPoint("TOP", page.text, "BOTTOM", 0, -12)
    page.link:SetScript("OnClick", function() Retail.swap.Use(false) end)
end
local function fillNote(page, id, why)
    page.title:SetText(Retail.rail.rows[id] and Retail.rail.rows[id].spec.text or "")
    page.text:SetText(why or L["This page isn't here yet."])
    page.link:SetShown(why == nil)
end

-- clicked: the player pressed something for it, so the page may search.
function Retail.ShowPage(id, clicked)
    local f = Retail.frame
    if not f then return end
    if not Retail.rail.rows[id] then id = Data.Default() end
    Retail.page = id
    local kind, category = Data.Kind(id)
    if kind == "find" and Data.Locked(id) == nil and Data.FindIsNew() then
        Data.FindSeen()
        Retail.Rail.Set()
    end
    if kind == "find" then
        Retail.last.any = id
        if category ~= "pvp" then Retail.last.find = id end
    end
    for _, panel in ipairs({ "GroupFinderFrame", "PVPUIFrame" }) do
        if Data.On(id, panel) then Retail.last[panel] = id end
    end
    Retail.rail.Pick(id)
    Retail.Master.Page(id)
    local why, def = Data.Locked(id), Retail.Pages[kind]
    Retail.shownLock = why
    f.spec.w = baseWidth()   -- a page without a width of its own takes this one
    if why or not (def and def.build) then
        Win.ShowPage(f, "note", id, why)
    else
        if not f.defs[kind] then Win.AddPage(f, kind, { Build = def.build, Fill = def.fill, pieces = def.pieces }) end
        Retail.clicked = clicked == true
        Win.ShowPage(f, kind, category)
        Retail.clicked = nil
    end
    if (kind == "find" or kind == "group") and Retail.Applicants then Retail.Applicants.Calm() end
    Retail.Header()
end

-- The page in view again where it stands: a new size, font or color.
function Retail.Refill()
    local f = Retail.frame
    local def, page = f.defs[f.current], f.pages[f.current]
    if not (def and page and def.Fill) then return end
    if f.current == "note" then def.Fill(page, Retail.page, Retail.shownLock)
    else def.Fill(page, select(2, Data.Kind(Retail.page))) end
    Retail.Header()
end

local function place(f)
    local s = Retail.spot and Retail.spot.Get()
    if s then return Win.PlaceTop(f, s[1], s[2]) end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", DUI.Movers.AreaX("TOPLEFT", 16), -60)
end

-- The finder's button in the micro menu stays down while its window is open. The game
-- does that as its own window shows, which it never does out of sight. Only the look is
-- set here: the button's own functions would run as an addon's.
local function micro(down)
    local b = _G.LFDMicroButton
    if type(b) ~= "table" or type(b.SetButtonState) ~= "function" or not b:IsEnabled() then return end
    if InCombatLockdown() and b:IsProtected() then return end
    if down then b:SetButtonState("PUSHED", true) else b:SetButtonState("NORMAL") end
    if b.Background and b.PushedBackground then
        b.Background:SetShown(not down)
        b.PushedBackground:SetShown(down)
    end
end

function Retail.Show(id)
    local f = Retail.frame
    if not f then return end
    Retail.Rail.Set()
    id = id or Retail.page or Data.Default()
    if Win.IsOpen(f) then return Retail.ShowPage(id) end
    place(f)
    -- The game's page asks for what can be listed as it shows, and it never shows here.
    ns.Data.Ask("RequestAvailableActivities")
    Retail.ShowPage(id)
    Win.Open(f)
    micro(true)
    if Retail.follow then Win.Followers.WriteWidth(Retail.follow) end
end

-- Escape closes the game's window, and this one with it. A game window shown from here
-- is in none of the game's window slots, so Escape would miss it: then this window
-- listens for Escape itself.
local function showGame(g)
    g:Show()
    Retail.escape = Retail.escape or DUI.Motion.EscapeFor(function() if isOpen() then Retail.Close() end end)
    DUI.Motion.EscapeShown(Retail.escape, true)
end

local function shut()
    micro(false)
    Retail.Press.Off()
    Retail.Master.Shut()
    if Retail.escape then DUI.Motion.EscapeShown(Retail.escape, false) end
    if DUI.Widgets.CloseMenu then DUI.Widgets.CloseMenu() end
    if Retail.Post then Retail.Post.auto = nil end
    Win.Shut(Retail.frame)
end

-- This window closes and the game's behind it.
function Retail.Close()
    if not Retail.frame then return end
    shut()
    local g = Retail.Game()
    if g and g:IsShown() and not Win.HideGame(g) then
        DUI.AfterCombat(function() if not isOpen() then Win.HideGame(g) end end, "lfg:close")
    end
end

-- This window closes and the game's is let go, for a secure press that opens it as itself.
-- It is parked again once it hides.
function Retail.StepAside()
    if InCombatLockdown() or not Retail.follow then return end
    shut()
    local g = Retail.Game()
    if g and g:IsShown() then Win.HideGame(g) end
    Win.Followers.Hand(Retail.follow, "lfg")
end

-- The game's window shown or hidden behind this one.
local function changed(_, shown)
    if not shown then
        if isOpen() then shut() end
        return
    end
    local want = Retail.asked
    Retail.asked = nil
    Retail.Show(want)
end

function Retail.Ours() return Retail.swap ~= nil and Retail.swap.Ours() end
local function parked() return Retail.follow ~= nil and Win.Followers.Parked(Retail.follow, "lfg") end

-- The game was asked for a page. Its window may only show on the next frame, so a
-- closed window keeps the page until then.
local function asked(panel, sel)
    if not (Retail.Ours() and parked()) then return end
    local id = Data.Target(panel, sel, Retail.last)
    Retail.wasOn = isOpen() and Retail.page or nil
    if not isOpen() then Retail.asked = id or Retail.asked
    elseif id then Retail.Show(id) end
end

-- A page shown without the game being asked for it: its window opens out of sight behind.
function Retail.OpenAt(id)
    local g = Retail.Game()
    if not (g and Retail.Ours() and parked()) then return end
    if isOpen() then return Retail.Show(id) end
    Retail.asked = id
    showGame(g)
end

-- Find a group for a quest or a scenario, from the quest tracker. While your own group is
-- listed the game asks first, and once more when the group is off the list, as a search
-- takes a click of its own. It asks through its shared pop-up, which addon code must never
-- open, so both questions are asked here.
local waits
local delisted = DUI.Soon(function()
    if not waits or Data.Listed() then return end
    local kind, id = waits.kind, waits.id
    waits = nil
    local quest = kind == "quest"
    local name
    if quest then name = type(QuestUtils_GetQuestName) == "function" and QuestUtils_GetQuestName(id)
    else name = C_Scenario and C_Scenario.GetInfo and C_Scenario.GetInfo() end
    DUI.Widgets.Ask({ key = "lfgSearch", title = LFG_LIST_FIND_A_GROUP or L["Find a group"],
        text = string.format(PREMADE_GROUP_INSECURE_SEARCH or L["Your group has been delisted, search for|n%s?"], ns.Data.Plain(name) or ""),
        onYes = function() Retail.FindFor(kind, id) end })
end)
DUI.RegisterEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE", function() if waits then delisted() end end)
function Retail.FindFor(kind, id)
    local quest = kind == "quest"
    local ask = Data.Listed() and type(LFGListUtil_CanListGroup) == "function" and LFGListUtil_CanListGroup()
    if not ask then
        return DUI.SafeCall(quest and LFGListUtil_FindQuestGroup or LFGListUtil_FindScenarioGroup, id, true)
    end
    DUI.Widgets.Ask({ key = "lfgDelist", title = LFG_LIST_FIND_A_GROUP or L["Find a group"],
        text = PREMADE_GROUP_SEARCH_DELIST_WARNING_TEXT or L["Your group is listed. Take it off the list to search?"],
        onYes = function()
            waits = { kind = kind, id = id }
            C_LFGList.RemoveListing()
        end })
end

-- One group's card, for a group met outside the finder (Quick Join). False when the
-- finder isn't Daylight UI's or the group is gone.
function Retail.ShowGroup(id)
    local g = Retail.Ours() and parked() and Retail.Groups.Read(id)
    if not (g and g.info) then return false end
    return Retail.Find.Guest(g)
end

-- The game shut its window behind this one, for something that has nothing to do with the
-- page in view: it opens again before this window follows.
function Retail.Keep()
    local g = Retail.Game()
    if g and isOpen() and parked() and not g:IsShown() then showGame(g) end
end

-- One of the game's keys. It closed its window though this one shows another page: open
-- again and turn to it. It turned to the page this one already showed: close.
local function toggled(panel, sel)
    local g = Retail.Game()
    if not (g and Retail.Ours() and parked()) then return end
    local was = Retail.wasOn
    Retail.wasOn = nil
    if g:IsShown() then
        if was and Data.Same(was, panel, sel) then Retail.Close() end
    elseif isOpen() and panel ~= nil and not Data.Same(Retail.page, panel, sel) then
        showGame(g)
        Retail.Show(Data.Target(panel, sel, Retail.last))
    end
end

-- A quest's or scenario's eye picks the category after the window is asked for.
local function searched(kind, list, wanted)
    if Data.Listed() or not (Retail.Ours() and parked()) then return end
    local category = type(list) == "table" and type(list.SearchPanel) == "table" and list.SearchPanel.categoryID
    if type(category) ~= "number" then return end
    local id = "find:" .. category
    Retail.Find.Asked(category, list.SearchPanel.filters)
    Retail.Post.SetAuto(kind, wanted)
    if isOpen() then Retail.Show(id) else Retail.asked = id end
end

local function hook(name, fn)
    if type(_G[name]) == "function" then hooksecurefunc(name, function(...) DUI.SafeCall(fn, ...) end) end
end

-- The pick between the two windows (Win.Swap).
local function giveAway()
    if isOpen() then shut() end
    if Retail.follow then Win.Followers.Release(Retail.follow, "lfg") end
end

-- An open game window can't go under the hidden frame, so it closes, is parked and
-- opens again out of sight.
local function takeBack()
    local g = Retail.Game()
    if not (Retail.follow and g and g:IsShown()) or parked() then return end
    Retail.asked = Data.Target(select(1, Data.GameAt()), select(2, Data.GameAt()), Retail.last)
    Win.HideGame(g)
    Win.Followers.Tick()
    if parked() then showGame(g) end
end

local function apply(ours)
    if not ours then return giveAway() end
    Retail.Build()
    takeBack()
end

function Retail.ResetSpot()
    if Retail.sizer then Retail.sizer.Reset() end
    if Retail.spot then Retail.spot.Reset() end
end

function Retail.Apply()
    local f = Retail.frame
    if not f then return end
    f:SetScale(Win.Scale(setting("scale")))
    if isOpen() then
        if Retail.spot.Get() then place(f) end
        Retail.Refill()
    end
    Win.Followers.WriteWidth(Retail.follow)
end

function Retail.Build()
    if Retail.frame then return end
    local f = Win.New({ name = Retail.NAME, escape = false, back = "GroupFinder", w = baseWidth(), h = Retail.H, portrait = true })
    Retail.frame = f
    f.duiGameSounds = Retail.SOUNDS
    f.onClose = Retail.Close
    Data.ClassIcon(f.portrait)
    Retail.spot = Win.Spot(f, db, place)
    f.gear = Win.HeaderIcon(f, "ui-options.png", OPTIONS or L["Options"], function()
        DUI.OptionsPanel.Show("windows")
        DUI.OptionsPanel.JumpTo({ "whisperLog" }, true)   -- a row only this window's card has
    end, "options")
    Retail.swap.Icon(f)
    Retail.Rail.Build(f)
    Win.AddPage(f, "note", { Build = buildNote, Fill = fillNote })
    Win.Drag(f, { save = Retail.spot.Save, reset = Retail.ResetSpot })
    Win.WheelScale(f, function() return setting("scale") end, function(v) DUI:Set("GroupFinder", "scale", v) end)
    Retail.sizer = Win.Resizable(f, { db = db, shared = true, base = function() return Retail.MIN_W, Retail.H end, minH = Retail.MIN_H,
        save = Retail.spot.Save, follow = function() return Retail.follow end,
        resized = function(_, _, live)
            if live or not isOpen() then return end
            -- Put back to its own size, it opens up to the design's width again.
            if Retail.sizer.Saved() then Retail.Refill() else Retail.ShowPage(Retail.page) end
        end })
    DUI.Movers.onResetAll[#DUI.Movers.onResetAll + 1] = Retail.ResetSpot
    -- The icon can be the spec's. guid nil: everyone's.
    DUI.On("PlayerSpec", function(guid)
        if guid ~= nil and (DUI.IsSecret(guid) or guid ~= UnitGUID("player")) then return end
        Data.ClassIcon(f.portrait)
        if f:IsVisible() then Retail.Rail.Refresh() end
    end)
    hook("PVEFrame_ShowFrame", asked)
    hook("PVEFrame_ToggleFrame", toggled)
    hook("LFGListFrame_BeginFindQuestGroup", function(...) searched("quest", ...) end)
    hook("LFGListFrame_BeginFindScenarioGroup", function(...) searched("scenario", ...) end)
    -- The game's question about hidden words opens its form to change them.
    hook("LFGListApplicationViewer_OpenEditMode", function() if Retail.Ours() and parked() then Retail.Form.Edit() end end)
    Retail.follow = Win.Follow({ key = "lfg", frames = { lfg = Retail.Game }, changed = changed,
        leave = function() return not Retail.Ours() or Data.Tutorial() end,
        width = function() return f:GetWidth() * Win.Scale(setting("scale")) end })
    Retail.Apply()
end

-- Called at login and on every settings change. Nothing is made until the window is
-- the player's pick.
function Retail.Start()
    if not Retail.swap then
        if setting("enabled") ~= true then return end
        Retail.swap = Win.Swap({ scope = "GroupFinder", game = Retail.Game, apply = apply })
        apply(true)
        return
    end
    Retail.swap.Apply()
    Retail.Apply()
end
