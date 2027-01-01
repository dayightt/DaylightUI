-- Social window with four tabs: Friends, Recent allies, Requests and Raid. Retail has
-- two more, Quick Join and Recruit, and can switch any of them off. The game
-- still runs its own: O (ToggleFriendsFrame), ToggleRaidFrame and the micro button
-- open SocialUIFrame (Blizzard_SocialUI), which is parked under the kit's hidden frame
-- (Win.Follow). This window shows in its place and closes with it.
--
-- The tab the game was asked to open (ToggleRaidFrame, ToggleFriendsFrame(tab)) waits
-- in its frame for OnShow (Reset) to consume it. Parked, that never runs, so this window
-- takes it with the game's own ConsumeDeferredOpenTab.
-- Retail can have that window's system switched off, and then all of these open its old
-- FriendsFrame instead, which is parked and followed the same way (Social.Kind). A /who
-- answer opens the old one in either case, and that one is always left to the game.
-- Nothing here is protected (SocialUIFrame isn't, and the Raid page's target buttons
-- live in their own layer, see Raid.lua), so it opens and closes in combat too, like
-- the group finder.

local _, DUI = ...
DUI.Social = DUI.Social or {}
local ns = DUI.Social
local L = DUI.L
local Win = DUI.Win
local Style = DUI.Style

local Social = {}
ns.Window = Social

Social.NAME = "DaylightUISocial"
Social.W, Social.H = 520, 600   -- four header tabs, with room beside them for status and friends online
Social.STATUS_DROP = 4          -- the status row's drop below the sub line's spot (makeStatus)
Social.RAID_W = 700          -- eight groups side by side need a wider window
Social.MIN_H = 460
Social.ICON = "Interface\\Icons\\Achievement_GuildPerk_EverybodysFriend"
Social.PAGES = { "friends", "allies", "requests", "raid" }
-- The game's tab ids (SocialUITabType) mapped to page names.
Social.GAME_TAB = { [1] = "friends", [2] = "requests", [4] = "raid", [6] = "allies" }
if DUI.IS_RETAIL then
    Social.W = 690   -- six header tabs
    Social.PAGES = { "friends", "allies", "quickjoin", "requests", "recruit", "raid" }
    Social.GAME_TAB[3], Social.GAME_TAB[5] = "quickjoin", "recruit"
end

-- Retail turns each tab's system on or off while playing, and drops its tab with it.
-- { namespace, supported, enabled }, as in its own SocialUI.lua.
Social.SYSTEM = {
    friends = { "C_BattleNet", "IsBattleNetFriendsListSupported", "IsBattleNetFriendsListEnabled" },
    allies = { "C_RecentAllies", "IsSystemSupported", "IsSystemEnabled" },
    quickjoin = { "C_SocialQueue", "IsSystemSupported", "IsSystemEnabled" },
    requests = { "C_BattleNet", "IsBattleNetFriendsListSupported", "IsBattleNetFriendsListEnabled" },
    recruit = { "C_RecruitAFriend", "IsSystemSupported", "IsSystemEnabled" },
    raid = { "C_PartyInfo", "IsRaidListSupported", "IsRaidListEnabled" },
}
Social.SYSTEM_EVENTS = { "SOCIAL_UI_SYSTEM_STATUS_UPDATED", "SOCIAL_UI_FRIENDS_LIST_SYSTEM_STATUS_UPDATED",
    "RECENT_ALLIES_SYSTEM_STATUS_UPDATED", "SOCIAL_UI_SOCIAL_QUEUE_SYSTEM_STATUS_UPDATED",
    "SOCIAL_UI_RAID_LIST_SYSTEM_STATUS_UPDATED", "RAF_SYSTEM_ENABLED_STATUS" }

-- Which of the game's windows its keys and buttons open right now: "social" is
-- SocialUIFrame, "friends" the old FriendsFrame, while retail's social system is off.
function Social.Kind()
    if not DUI.IS_RETAIL or type(_G.FriendsFrame) ~= "table" then return "social" end
    if type(_G.SocialUIFrame) ~= "table" then return "friends" end
    local S = C_SocialUI
    if type(S) == "table" and type(S.IsSystemEnabled) == "function" and S.IsSystemEnabled() ~= true then return "friends" end
    return "social"
end

-- The old window's rules: Friends (with its requests) and Raid are always there. The
-- lists' own switches are the new window's. Quick Join and Raid go by a game rule.
Social.OLD_RULE = { quickjoin = "DisableQuickJoin", raid = "DisableRaidGroups" }
local function oldHas(id)
    local rule = Enum.GameRule and Enum.GameRule[Social.OLD_RULE[id] or ""]
    local G = C_GameRules
    return not (rule and type(G) == "table" and G.IsGameRuleActive and G.IsGameRuleActive(rule) == true)
end

-- Whether a tab is there now. A client without the question keeps the tab.
function Social.Has(id)
    if not DUI.IS_RETAIL then return true end
    if id ~= "allies" and id ~= "recruit" and Social.Kind() == "friends" then return oldHas(id) end
    local s = Social.SYSTEM[id]
    local space = s and _G[s[1]]
    if type(space) ~= "table" then return false end
    for i = 2, 3 do
        if type(space[s[i]]) == "function" and space[s[i]]() ~= true then return false end
    end
    return true
end

Social.page = "friends"   -- page to open on: the last one shown this session

-- Status labels and their dot colors (header and friend rows).
Social.STATUS = { "on", "away", "busy" }
DUI.WithLanguage(function()
    Social.STATUS_WORD = { on = L["Available"], away = L["Away"], busy = L["Busy"], off = L["Offline"],
        hidden = L["Appearing offline"] }
end)
function Social.StatusColor(status)
    local I = Style.INK
    return status == "on" and I.GOOD or status == "away" and I.WARN or status == "busy" and I.BAD or I.OFF
end

function ns.Setting(key) return ns.module and ns.module.db and ns.module.db[key] end

function Social.Game()
    local g = Social.Kind() == "friends" and _G.FriendsFrame or _G.SocialUIFrame
    return type(g) == "table" and g or nil
end

local function pageOf(id)
    return id == "friends" and ns.Friends or id == "allies" and ns.Allies or id == "requests" and ns.Requests
        or id == "quickjoin" and ns.QuickJoin or id == "recruit" and ns.Recruit or ns.Raid
end

-- Header: title, the player's status (a link that opens the menu), friends online,
-- and pending requests on their tab

function Social.Header()
    local f = Social.frame
    if not f then return end
    Win.SetTitle(f, SOCIAL_LABEL or L["Social"], nil, "")
    local status = ns.Data.Me()
    local c = Social.StatusColor(status)
    DUI.Palette.Paint(f.statusDot, "SetVertexColor", c, 1)
    f.status.SetLabel(Social.STATUS_WORD[status])
    local on = ns.Data.Online()
    local _, _, tag = ns.Data.Me()
    -- Off Battle.net the game's bar drops your status and BattleTag and says so.
    local connected = ns.Data.Connected()
    f.status:SetShown(connected)
    f.statusDot:SetShown(connected)
    if connected then
        DUI.Motion.Roll(f.online, "·  " .. string.format(L["%s online"], Win.Parts.Hex({ Style.Pop() }) .. on .. "|r"))
    else
        f.online:SetText(Win.Parts.Hex(Style.INK.WARN) .. (BATTLENET_UNAVAILABLE or L["Battle.net is unavailable."]) .. "|r")
        tag = nil
    end
    Social.LayTag(f, tag)
    if not connected then
        f.online:ClearAllPoints()
        f.online:SetPoint("LEFT", f.statusDot, "LEFT", 0, 0)
        f.online:SetPoint("RIGHT", f, "RIGHT", -Win.EDGE, 0)
    end
    -- Requests and groups to join: a count on their tab, in the accent.
    Social.TabCount("requests", #ns.Data.Invites())
    if DUI.IS_RETAIL then
        local n = ns.QuickJoin.Count()
        Social.TabCount("quickjoin", n)
        ns.QuickJoin.PointOut(Social.Tab("quickjoin"), n)
        Social.LockRaid()
    end
end

function Social.TabCount(id, n)
    local tab = Social.Tab(id)
    if not tab then return end
    local word = Social.Word(id)
    DUI.Motion.Roll(tab.text, n > 0 and (word .. " " .. Win.Parts.Hex({ Style.Pop() }) .. n .. "|r") or word)
    tab.FitWidth()
    Social.FitTitle()
end

-- A story raid has no raid list: the tab is off and its hover says why, as in the game.
function Social.LockRaid()
    local tab = Social.Tab("raid")
    if not tab then return end
    if not tab.duiWhy then
        tab.duiWhy = true
        tab:SetMotionScriptsWhileDisabled(true)
        tab:HookScript("OnEnter", function(self)
            if self.off then DUI.Widgets.Tooltip(self, Social.Word("raid"), DIFFICULTY_LOCKED_REASON_STORY_RAID or L["Not in a story raid."]) end
        end)
        tab:HookScript("OnLeave", function() DUI.Widgets.HideTooltip() end)
    end
    local off = DifficultyUtil.InStoryRaid() == true
    if off ~= (tab.off == true) then tab.SetOff(off) end
    if off and Social.page == "raid" then
        Social.page = "friends"
        if Win.IsOpen(Social.frame) then Social.ShowTab("friends") end
    end
end

-- A tab's name, before any count.
function Social.Word(id)
    return id == "friends" and (FRIENDS or L["Friends"]) or id == "allies" and L["Recent allies"]
        or id == "requests" and L["Requests"] or id == "quickjoin" and (QUICK_JOIN or L["Quick Join"])
        or id == "recruit" and L["Recruit"] or (RAID or L["Raid"])
end

function Social.Tab(id)
    for _, b in ipairs(Social.frame and Social.frame.tabs or {}) do if b.id == id then return b end end
end

-- Title and sub line stop short of the tabs (Win.Tabs' width, rechecked after a tab's
-- label changes).
function Social.FitTitle()
    local f = Social.frame
    local room = 40 + (f.headerRoom or 0)
    for _, b in ipairs(f.tabs or {}) do room = room + b:GetWidth() + Win.TAB_GAP end
    f.title:SetPoint("RIGHT", f, "RIGHT", -room, 0)
end

-- Your own BattleTag right after your status, on every tab (so: status · BattleTag · friends online), as a
-- link that shows it selected in a box, ready for Ctrl+C (an addon can't call CopyToClipboard: the game
-- blocks it). It sits on the status row under the tabs, each text hung by its top from the one before, so
-- the row stays one line: a text tied by its middle to a tab took the tab's height instead. The row runs
-- under the tabs' row, so only the friends online are cut with "...", at the window's edge. Nothing here
-- measures the window, so the first paint after a /reload is right. Without a BattleTag (not connected)
-- the friends online follow the status.
function Social.LayTag(f, tag)
    f.tag:SetShown(tag ~= nil)
    f.tagDot:SetShown(tag ~= nil)
    local after = f.status.text
    if tag then
        f.tag.SetLabel(tag)
        f.tagDot:ClearAllPoints()
        f.tagDot:SetPoint("TOPLEFT", f.status.text, "TOPRIGHT", 6, 0)
        f.tag.text:ClearAllPoints()
        f.tag.text:SetPoint("TOPLEFT", f.tagDot, "TOPRIGHT", 6, 0)
        -- The link's mouse area is its words.
        f.tag:ClearAllPoints()
        f.tag:SetPoint("LEFT", f.tag.text, "LEFT", 0, 0)
        after = f.tag.text
    end
    f.online:ClearAllPoints()
    f.online:SetPoint("TOPLEFT", after, "TOPRIGHT", 6, 0)
    f.online:SetPoint("RIGHT", f, "RIGHT", -Win.EDGE, 0)
end

function Social.CopyTag()
    local _, _, tag = ns.Data.Me()
    if not tag then return end
    DUI.Widgets.Ask({ key = "battletag", text = L["Your BattleTag. Press Ctrl+C to copy it."], yes = CLOSE or L["Close"], no = false,
        input = { initial = tag, locked = true } })
end

-- Available, Away, Busy, appear offline, broadcast: only from a click (the calls require one).
function Social.StatusMenu(owner)
    local keys = { "on", "away", "busy", "hidden", "broadcast" }
    local values = { on = Social.STATUS_WORD.on, away = Social.STATUS_WORD.away, busy = Social.STATUS_WORD.busy,
        hidden = L["Appear offline"], broadcast = L["Broadcast..."] }
    DUI.Widgets.OpenMenu(owner, keys, values, (ns.Data.Me()), function(k)
        if k == "broadcast" then
            local _, now = ns.Data.Me()
            DUI.Widgets.Prompt(L["Broadcast to your friends:"], now or "", function(text) ns.Data.Broadcast(text) end, { now = true })
        else
            ns.Data.SetStatus(k)
        end
    end, 160)
end

local function makeStatus(f)
    f.statusDot = f:CreateTexture(nil, "ARTWORK")
    f.statusDot:SetTexture(DUI.MEDIA .. "shape-circle.png")
    f.statusDot:SetSize(7, 7)
    -- The row runs under the header tabs, whose underline sits at their bottom edge
    -- (about 3 px into a normal sub line): its text hangs that much lower so a picked
    -- tab's line never crosses the BattleTag. The text is centered on the dot, so the
    -- dot's middle goes half a line below where the text's top should be.
    f.statusDot:SetPoint("LEFT", f.sub, "TOPLEFT", 0, -3 - Social.STATUS_DROP - Style.SIZE.small / 2)
    f.status = DUI.Widgets.Link(f, Style.SIZE.small)
    f.status:SetPoint("LEFT", f.statusDot, "RIGHT", 5, 0)
    f.status:SetScript("OnClick", function(self) Social.StatusMenu(self) end)
    f.status:HookScript("OnEnter", function(self)
        DUI.Widgets.Tooltip(self, L["Change status"], L["Set yourself as Available, Away or Busy for your Battle.net friends, or send them a broadcast."])
    end)
    f.status:HookScript("OnLeave", function() DUI.Widgets.HideTooltip() end)
    f.online = Style.Text(f, Style.SIZE.small, "LEFT")
    f.online:SetPoint("TOPLEFT", f.status.text, "TOPRIGHT", 6, 0)
    f.online:SetWordWrap(false)
    Style.InkText(f.online, "LABEL")
    f.tagDot = Style.Text(f, Style.SIZE.small, "LEFT")
    f.tagDot:SetText("·")
    Style.InkText(f.tagDot, "LABEL")
    f.tagDot:Hide()
    f.tag = DUI.Widgets.Link(f, Style.SIZE.small)
    f.tag.text.english = true   -- a name, not a word
    f.tag.text:SetWordWrap(false)
    f.tag:SetScript("OnClick", function() Social.CopyTag() end)
    f.tag:HookScript("OnEnter", function(self)
        DUI.Widgets.Tooltip(self, L["Copy your BattleTag"], L["Shows your BattleTag selected, to copy it with Ctrl+C and give it to a friend."])
    end)
    f.tag:HookScript("OnLeave", function() DUI.Widgets.HideTooltip() end)
    f.tag:Hide()
end

-- Pages

-- Tab click shows that page. Since it's a real click, a page may query the game
-- (recent allies, saved raids).
function Social.ShowTab(id, clicked)
    local f = Social.frame
    if not f then return end
    Social.page = id
    Win.PickTab(f, id)
    Win.ShowPage(f, id)
    local P = pageOf(id)
    if clicked and P and P.Clicked then P.Clicked() end
end

-- Tabs the game has on now. An open page whose tab just went moves to the first one left.
function Social.SyncTabs()
    local f = Social.frame
    if not (f and DUI.IS_RETAIL) then return end
    Win.ShowTabs(f, Social.Has)
    if not Social.Has(Social.page) and f.tabs[1] then
        Social.page = f.tabs[1].id
        if Win.IsOpen(f) then Social.ShowTab(Social.page) end
    end
end

-- Repaint whatever changed once, next frame (the client sends BN_FRIEND_INFO_CHANGED in
-- bursts).
local dirty = {}
function Social.Refresh(what)
    -- Closed: nothing to paint; opening renders the page (Social.Open).
    if not (Social.frame and Win.IsOpen(Social.frame)) then return end
    dirty[what or "all"] = true
    if Social.waiting then return end
    Social.waiting = true
    C_Timer.After(0, function()
        Social.waiting = false
        local d = dirty
        dirty = {}
        local f = Social.frame
        if not (f and Win.IsOpen(f)) then return end
        Social.Header()
        local P = pageOf(f.current)
        if P and P.Render and (d.all or d[f.current]) then P.Render(true) end
    end)
end

-- Open, close, follow the game's frame

local function spot() return Social.spot and Social.spot.Get() end

local function place(f)
    local s = spot()
    if s then return Win.PlaceTop(f, s[1], s[2]) end
    f:ClearAllPoints()
    local g = Social.Game()
    if g then f:SetPoint("TOPLEFT", g, "TOPLEFT", 0, 0)
    else f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116) end
end

-- The tab the game was asked for, if any (consumed with the game's own call).
function Social.AskedTab()
    if Social.Kind() == "friends" then
        local page = Social.asked
        Social.asked = nil
        return page
    end
    local g = Social.Game()
    if not (g and type(g.ConsumeDeferredOpenTab) == "function") then return nil end
    local ok, tab = pcall(g.ConsumeDeferredOpenTab, g)
    return ok and Social.GAME_TAB[tab] or nil
end

-- The old window keeps no asked tab to consume, so its ways in are heard as they are
-- called: every one picks a tab first, and Recent allies and Recruit are tabs inside its
-- Friends. While this window is already open the page changes right away.
Social.OLD_TAB = { [1] = "friends", [2] = "who", [3] = "raid", [4] = "quickjoin" }
local function oldParked() return Social.follow ~= nil and Win.Followers.Parked(Social.follow, "friends") end
local function askOld(page)
    if not (page and oldParked()) then return end
    Social.asked = page
    if Social.asking then return end
    Social.asking = true
    C_Timer.After(0, function()
        Social.asking = false
        -- Not open yet: Social.Changed takes it as the window opens.
        if not (Social.asked and Social.frame and Win.IsOpen(Social.frame) and oldParked()) then return end
        Social.Page(Social.AskedTab())
    end)
end

local hooked = false
local function hearOld()
    if hooked or not DUI.IS_RETAIL then return end
    hooked = true
    if type(PanelTemplates_SetTab) == "function" then
        hooksecurefunc("PanelTemplates_SetTab", function(f, id)
            if f == _G.FriendsFrame then askOld(Social.OLD_TAB[id]) end
        end)
    end
    if type(ToggleFriendsSubPanel) == "function" then
        hooksecurefunc("ToggleFriendsSubPanel", function(sub)
            local h = _G.FriendsTabHeader
            if type(h) ~= "table" or sub == nil then return end
            askOld(sub == h.recentAlliesTabID and "allies" or sub == h.recruitAFriendTabID and "recruit" or "friends")
        end)
    end
    if type(ToggleIgnorePanel) == "function" then
        hooksecurefunc("ToggleIgnorePanel", function() askOld("ignored") end)
    end
end

-- The game's Who list is its own: the old window shows as itself until it closes. It
-- can't be handed back in a fight, so there it waits for the end of it.
local function showWho()
    local g = _G.FriendsFrame
    if not (oldParked() and g:IsShown()) then return end
    if InCombatLockdown() then return DUI.AfterCombat(showWho, "social:who") end
    if Win.Followers.Lend(Social.follow, "friends") and Social.swap then Social.swap.Paint() end
end

function Social.Page(page)
    if page == "who" then return showWho() end
    Social.Open(page == "ignored" and "friends" or page)
    if page == "ignored" then ns.Friends.ShowIgnored() end
end

function Social.Open(page)
    local f = Social.frame
    if not f then return end
    if page then Social.page = page end
    Social.SyncTabs()
    Social.Header()
    if Win.IsOpen(f) then return Social.ShowTab(Social.page) end
    place(f)
    Social.ShowTab(Social.page)
    Win.Open(f)
    if Social.page == "raid" then ns.Raid.Sync() end   -- the target layer (it follows the window's moves afterwards)
    if Social.follow then Win.Followers.WriteWidth(Social.follow) end
end

-- Closing under the mouse: the hovered piece never gets OnLeave.
local function shut(f)
    local tip = GameTooltip
    local owner = tip and tip:IsShown() and tip:GetOwner()
    while owner do
        if owner == f then tip:Hide(); break end
        owner = owner:GetParent()
    end
    if DUI.Widgets.CloseMenu then DUI.Widgets.CloseMenu() end
    Win.Close(f)
    if ns.Raid and ns.Raid.Closed then ns.Raid.Closed() end
end

-- Close this one now and the game's with it (Win.HideGame), deferred until after
-- combat only if the game ever makes its frame protected.
function Social.Close()
    local f = Social.frame
    if not f then return end
    shut(f)
    local g = Social.Game()
    if not (g and g:IsShown()) then return end
    if InCombatLockdown() and g:IsProtected() then
        DUI.AfterCombat(function()
            local now = Social.Game()
            if now and now:IsShown() and not Win.IsOpen(Social.frame) then Win.HideGame(now) end
        end, "social:close")
        return
    end
    Win.HideGame(g)
end

-- Which window opens, Daylight UI's or the game's own (Win.Swap): the header's swap
-- icon, a link on the game's window and the options switch all set "enabled".
function Social.Ours() return Social.swap ~= nil and Social.swap.Ours() end

-- Switched to the game's window: an open one shows as itself (this one closes), a
-- closed one is simply let go.
function Social.GiveAway()
    local f = Social.frame
    if f and Win.IsOpen(f) then shut(f) end
    if not Social.follow then return end
    for kind in pairs(Social.follow.frames) do Win.Followers.Release(Social.follow, kind) end
end

-- Switched back: an open game window closes, is parked, and opens again out of
-- sight, so this one shows in its place on the same page. It parks under a hidden
-- frame, so it can't be parked while shown.
function Social.TakeBack()
    local g, kind = Social.Game(), Social.Kind()
    if not (Social.follow and g and g:IsShown()) or Win.Followers.Parked(Social.follow, kind) then return end
    local page
    if kind == "friends" then page = Social.OLD_TAB[g.selectedTab]
    else
        local ok, tab = pcall(g.GetSelectedTab, g)
        page = ok and Social.GAME_TAB[tab]
    end
    Win.HideGame(g)
    Win.Followers.Tick()
    if not Win.Followers.Parked(Social.follow, kind) then return end
    if page and page ~= "who" then Social.page = page end
    g:Show()
end

-- The game's window sits under this one (or will when it opens), so the Skins
-- leave it alone. Shown on its own, picked by the player, it isn't.
function Social.Covers()
    if not (Social.follow and Social.Ours()) then return false end
    local g = Social.Game()
    return not (g and g:IsShown() and not Win.Followers.Parked(Social.follow, Social.Kind()))
end

local function apply(ours)
    if ours and not Social.frame then Social.Build(ns.module) end
    if ours then Social.TakeBack() else Social.GiveAway() end
end

-- Made before the window is built: it's only built while it's the pick.
function Social.SwapInit()
    Social.swap = Win.Swap({ scope = "Social", game = Social.Game, addon = "Blizzard_SocialUI", apply = apply,
        lent = function() return Social.follow ~= nil and Social.Kind() == "friends" and Social.follow.lent.friends == true end,
        take = Social.TakeBack })
    if DUI.IS_RETAIL then DUI.RegisterEvent("SOCIAL_UI_SYSTEM_STATUS_UPDATED", Social.SystemChanged) end
end

-- Retail's social system went on or off (its answer can come after login too): the
-- link moves to the window that opens now, and the old one is let go while it's only Who's.
function Social.SystemChanged()
    if InCombatLockdown() then return DUI.AfterCombat(Social.SystemChanged, "social:system") end
    if Social.swap then Social.swap.Link() end
    if Social.follow and Social.Kind() == "social" then Win.Followers.Release(Social.follow, "friends") end
end

-- Follower callback: the game's frame shown or hidden.
function Social.Changed(kind, shown)
    local f = Social.frame
    if not shown then
        if Win.IsOpen(f) then shut(f) end
        return
    end
    if kind == "friends" then
        -- The new system is on again and this one is still parked: only Who opens it.
        if Social.Kind() ~= "friends" then return showWho() end
        return Social.Page(Social.AskedTab())
    end
    local page = Social.AskedTab()
    local side = Social.AskedSide()
    Social.Open(side == Social.SIDE_IGNORE and "friends" or page)
    if side == Social.SIDE_IGNORE then ns.Friends.ShowIgnored() end
end

-- The side window the game was asked for with its tab (ToggleIgnorePanel asks for the
-- Ignore list beside Friends), consumed like the tab. SocialUISideWindowType's order.
Social.SIDE_IGNORE = 3
function Social.AskedSide()
    local g = Social.Game()
    if not (g and type(g.ConsumeDeferredSideWindow) == "function") then return nil end
    return g:ConsumeDeferredSideWindow()
end

function Social.SaveSpot(x, y)
    if Social.spot then Social.spot.Save(x, y) end
    if ns.Raid and ns.Raid.Moved then ns.Raid.Moved() end
end

-- Lay out the visible page for the grip's size (live while dragging, rows only
-- stretched).
function Social.Resized(_, _, live)
    local f = Social.frame
    if not (f and Win.IsOpen(f)) then return end
    local page = f.pages[f.current]
    if live then
        if page and page.stack then page.stack:Stretch() end
        return
    end
    local P = pageOf(f.current)
    if P and P.Render then P.Render(true) end
end

-- Right-click on the header (or /dui reset): back to the game's spot and size.
function Social.ResetSpot()
    if not (ns.module and ns.module.db) then return end
    if Social.sizer then Social.sizer.Reset() end
    if Social.spot then Social.spot.Reset() end
end

function Social.Apply()
    local f = Social.frame
    if not f then return end
    f:SetScale(Win.Scale(ns.Setting("scale")))
    if spot() and Win.IsOpen(f) then place(f) end
    Win.Repaint(f)
    if Win.IsOpen(f) then
        Social.Header()
        local P = pageOf(f.current)
        if P and P.Render then P.Render() end
    end
    if Social.follow then Win.Followers.WriteWidth(Social.follow) end
end

-- Friends and Recent allies grow by the detail card's room while a row is picked.
Social.side = {}
local function width(id)
    return (id == "raid" and Social.RAID_W or Social.W) + (Social.side[id] and ns.Detail.SPAN or 0)
end

-- The detail card of a page opened or closed: the window makes room on its right (or
-- gives it back), easing like a change of page. Pages lay out for the width they are
-- going to have (goalW), as when a tab changes.
function Social.SetSide(id, on)
    on = on == true
    if (Social.side[id] == true) == on then return end
    Social.side[id] = on or nil
    local f = Social.frame
    if not f then return end
    local def = f.defs and f.defs[id]
    if def then def.w = width(id) end
    -- The controller finds a window's search box and main button when the page changes or
    -- the window gets the focus, and hidden pieces aren't found: the card has just shown,
    -- so look again (X presses its Invite).
    if on and DUI.Pad and DUI.Pad.Scrolls then DUI.Pad.Scrolls(f) end
    if f.current ~= id then return end
    local w, h = Social.sizer.Size(id)
    f.goalW, f.goalH = w, h
    if Win.IsOpen(f) then Win.Feel.Size(f, w, h) else f:SetSize(w, h) end
    if Win.Room then Win.Room.Changed(f) end
    if Social.follow then Win.Followers.WriteWidth(Social.follow) end
end

function Social.Build(mod)
    ns.module = mod
    if Social.frame then return Social.frame end
    local f = Win.New({ name = Social.NAME, escape = false, back = "Social", w = Social.W, h = Social.H, portrait = true })
    Social.frame = f
    f.onClose = Social.Close
    Social.spot = Win.Spot(f, function() return ns.module and ns.module.db end, place)
    Win.SetIcon(f, Social.ICON)
    makeStatus(f)
    for _, id in ipairs(Social.PAGES) do
        local P = pageOf(id)
        Win.AddPage(f, id, { Build = P.Build, Fill = P.Fill, pieces = P.Pieces, w = width(id), h = Social.H })
    end
    -- Each page is made the first time it shows (Win.ShowPage), in a fight too: the Raid
    -- page's secure target buttons are a layer of their own, made only out of a fight.
    ns.Allies.Listen()
    if DUI.IS_RETAIL then ns.QuickJoin.Listen() end
    if Social.swap then Social.swap.Icon(f) end   -- left of the X: the game's own window instead
    local tabs = {}
    for i, id in ipairs(Social.PAGES) do tabs[i] = { id = id, text = Social.Word(id) } end
    Win.Tabs(f, tabs, function(id) Social.ShowTab(id, true) end)
    if DUI.IS_RETAIL then
        Social.SyncTabs()
        for _, e in ipairs(Social.SYSTEM_EVENTS) do DUI.RegisterEvent(e, Social.SyncTabs) end
    end
    Social.LayTag(f, (select(3, ns.Data.Me())))
    -- Controller: the game's friends list has no buttons of its own, so this one
    -- follows its Communities window. Y is a row's menu and X the footer's main
    -- button (every window's); A on a raid member targets them.
    f.padKeys = { { key = "A", label = TARGET or L["Target@@action"], secure = function(b) return ns.Raid.PadTarget(b) end } }
    Win.Drag(f, { save = Social.SaveSpot, reset = Social.ResetSpot })
    Win.WheelScale(f, function() return ns.Setting("scale") end, function(v) DUI:Set("Social", "scale", v) end)
    Social.sizer = Win.Resizable(f, { db = function() return ns.module and ns.module.db end,
        base = function(id) return width(id), Social.H end, minH = Social.MIN_H,
        extra = function(id) return Social.side[id] and ns.Detail.SPAN or 0 end,   -- the card's room isn't part of the size kept
        save = Social.SaveSpot, resized = Social.Resized, follow = function() return Social.follow end })
    DUI.Movers.onResetAll[#DUI.Movers.onResetAll + 1] = Social.ResetSpot   -- /dui reset
    for _, e in ipairs({ "BN_INFO_CHANGED", "PLAYER_FLAGS_CHANGED", "BN_CONNECTED", "BN_DISCONNECTED",
        "BN_FRIEND_INVITE_ADDED", "BN_FRIEND_INVITE_REMOVED", "BN_FRIEND_INVITE_LIST_INITIALIZED" }) do
        DUI.RegisterEvent(e, function() Social.Refresh("requests") end)
    end
    hearOld()
    local frames = { social = function() return _G.SocialUIFrame end }
    if DUI.IS_RETAIL then frames.friends = function() return _G.FriendsFrame end end
    Social.follow = Win.Follow({ key = "social", frames = frames, changed = Social.Changed,
        leave = function(kind) return not Social.Ours() or (kind == "friends" and Social.Kind() ~= "friends") end,
        width = function() return (Social.sizer and Social.sizer.Size(Social.page) or Social.W) * Win.Scale(ns.Setting("scale")) end })
    Social.Apply()
    return f
end
