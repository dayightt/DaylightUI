-- The guild window: Roster, Chat, News and Info, with the guild's and the player's
-- communities in a column on the left. The game still runs its own: the guild key
-- and the micro button open CommunitiesFrame (Blizzard_Communities), which is parked
-- under the kit's hidden frame (Win.Follow). This window shows in its place and
-- closes with it.
--
-- Daylight UI's code never opens the game's window itself (ToggleGuildFrame) and
-- never loads Blizzard_Communities or Blizzard_GuildControlUI: loaded or opened
-- from addon code, Guild Control runs tainted and the client then refuses its
-- Discord calls. Only the player's key or button opens it.
--
-- Parked under a hidden frame, the game's window never runs its OnShow, so it
-- never asks for the roster: this window does (Data.Request) when it opens.

local _, DUI = ...
DUI.Guild = DUI.Guild or {}
local ns = DUI.Guild
local L = DUI.L
local Win = DUI.Win
local Style = DUI.Style

local Window = {}
ns.Window = Window

Window.NAME = "DaylightUIGuild"
Window.W, Window.H = 640, 600   -- the page; the left column adds Window.RAIL
Window.RAIL = 156
Window.MIN_H = 460
Window.ICON = "Interface\\Icons\\INV_Shirt_GuildTabard_01"
Window.PAGES = { "roster", "chat", "news", "info" }
Window.GEAR_ICON = "ui-options.png"
Window.VOICE_ICON = "ui-voice.png"

local function call(t, name, ...)
    local fn = type(t) == "table" and t[name]
    if type(fn) == "function" then return fn(...) end
end

function ns.Setting(key) return ns.module and ns.module.db and ns.module.db[key] end

function Window.Game()
    local g = _G.CommunitiesFrame
    return type(g) == "table" and g or nil
end

local function pageOf(id)
    local P = id == "roster" and ns.Roster or id == "chat" and ns.Chat or id == "news" and ns.News or id == "info" and ns.Info
    return P or {}
end

-- Header: the guild's name, its tabard, and "N online · N members · your rank".

-- The guild's tabard drawn into the portrait: its background color under its
-- emblem in the emblem's color. No tabard (none designed yet): a tabard icon.
-- unit: whose guild, yours without one.
function Window.Tabard(tex, emblem, unit)
    local G = type(C_GuildInfo) == "table" and C_GuildInfo or nil
    local t = G and type(G.GetGuildTabardInfo) == "function" and G.GetGuildTabardInfo(unit or "player") or nil
    local bg = type(t) == "table" and t.backgroundColor
    if bg and type(bg.GetRGB) == "function" and t.emblemFileID then
        tex:SetColorTexture(bg:GetRGB())
        emblem:ClearAllPoints()
        local h = tex:GetHeight()
        if type(t.emblemStyle) == "number" and h and h > 0 then
            -- Drawn as the game's own guild portrait does: one 64px cell of the
            -- big emblem sheet (16 a row), 7/8 as wide as it is tall, centered.
            -- The emblem file by itself sits off center in a round portrait.
            local cell = 1 / 16
            local x, y = (t.emblemStyle % 16) * cell, math.floor(t.emblemStyle / 16) * cell
            emblem:SetTexture("Interface\\GuildFrame\\GuildEmblemsLG_01")
            emblem:SetTexCoord(x, x + cell, y, y + cell)
            emblem:SetPoint("CENTER", tex, "CENTER")
            emblem:SetSize(h * 7 / 8, h)
        else
            emblem:SetTexCoord(0, 1, 0, 1)
            emblem:SetAllPoints(tex)
            emblem:SetTexture(t.emblemFileID)
        end
        if type(t.emblemColor) == "table" and t.emblemColor.GetRGB then emblem:SetVertexColor(t.emblemColor:GetRGB()) end
        emblem:Show()
        return
    end
    tex:SetTexture(Window.ICON)
    Style.CropIcon(tex)
    emblem:Hide()
end

local function pop(n) return Win.Parts.Hex({ Style.Pop() }) .. n .. "|r" end

-- The sub line's counts: online counts members online, away or busy, but not on
-- the phone app, as the game's member count does (CommunitiesMemberList UpdateMemberCount).
function Window.Counts()
    local online, all = 0, 0
    for _, r in ipairs(ns.Data.Members()) do
        all = all + 1
        if r.online and r.presence ~= "mobile" then online = online + 1 end
    end
    return online, all
end

function Window.Header()
    local f = Window.frame
    if not f then return end
    local club = ns.Data.Club()
    if not club then
        Win.SetTitle(f, GUILD or L["Guild"], nil, L["You're not in a guild."])
        return
    end
    local rank = type(GetGuildInfo) == "function" and select(2, GetGuildInfo("player")) or nil
    if DUI.IsSecret(rank) then rank = nil end
    local parts = {}
    -- In chat lockdown the counts are the last read's, and the line says it's
    -- paused; the roster page itself explains why when it has nothing.
    local locked = ns.Data.Locked()
    if ns.Data.Ready() then
        local online, all = Window.Counts()
        if all > 0 or not locked then
            parts[#parts + 1] = string.format(L["%s online"], pop(online))
            parts[#parts + 1] = string.format(L["%s members"], pop(all))
        end
    end
    if locked then parts[#parts + 1] = L["Roster paused"] end
    if rank then parts[#parts + 1] = rank end
    Win.SetTitle(f, club.name or GUILD or L["Guild"], nil, table.concat(parts, " · "))
    Window.Tabard(f.portrait, f.emblem)
end

-- Pages

function Window.ShowTab(id, clicked)
    local f = Window.frame
    if not f then return end
    -- The member card belongs to the roster: another tab closes it, as the game's does.
    if id ~= "roster" and ns.Roster and ns.Roster.Clear then ns.Roster.Clear() end
    -- The page going away lets go of what it holds (chat lets go of its channel).
    local was = Window.page and pageOf(Window.page)
    if was and Window.page ~= id and was.Leave then was.Leave() end
    Window.page = id
    if ns.module and ns.module.db then ns.module.db.tab = id end
    Win.PickTab(f, id)
    Window.Motd()
    Win.ShowPage(f, id)
    Window.ChatTab()
    local P = pageOf(id)
    if clicked and P.Clicked then P.Clicked() end
end

-- The Chat tab is off, with the game's reason on hover, when the account can't chat.
function Window.ChatTab()
    local f = Window.frame
    if not (f and f.tabs and ns.Chat) then return end
    for _, b in ipairs(f.tabs) do
        if b.id == "chat" then
            local why = ns.Chat.Off()
            b.SetOff(why ~= nil)
            b.offWhy = why
            -- The unread count beside the word, in the accent. The chat page
            -- reads them as they come, so it has none while it shows.
            local n = (why or f.current == "chat") and 0 or ns.Chat.Unread()
            -- Not the game's CHAT: in Russian it says "Channels".
            local word = L["Chat"]
            local text = n > 0 and (word .. " " .. pop(n >= ns.Chat.PAGE and (ns.Chat.PAGE - 1) .. "+" or n)) or word
            if b.text:GetText() ~= text then
                b.text:SetText(text)
                Win.FitTabs(f)
            end
            if not b.offTip then
                b.offTip = true
                b:HookScript("OnEnter", function(self)
                    if self.offWhy then DUI.Widgets.Tooltip(self, self.offWhy) end
                end)
                b:HookScript("OnLeave", function() DUI.Widgets.HideTooltip() end)
            end
        end
    end
end

-- The message of the day over every page but Info (which has it whole): one line
-- in the accent's frame, a click opening it whole, a mark while it's new to you,
-- Edit for those who may (handed over to the game's window, as Info's is).
Window.MOTD_GAP = 10
Window.MOTD_PAD_Y, Window.MOTD_PAD_X = 7, 10
Window.MOTD_EDGE = 2

local function motdRead() local C = DUI.DB.Character and DUI.DB.Character(); return C end

local function motdHeight(m)
    local h = m.open and (m.text:GetStringHeight() or 0) or Style.SIZE.body + 3
    if type(h) ~= "number" or h < Style.SIZE.body then h = Style.SIZE.body + 3 end
    return math.floor(h + 2 * Window.MOTD_PAD_Y + 0.5)
end

-- The pages sit under the header, and under the rename and MOTD lines while
-- they show.
local function placeHost(f, room)
    f.host:SetPoint("TOPLEFT", f, "TOPLEFT", Window.RAIL, -Win.HEADER - 1 - room - Window.AlertRoom())
end

-- The forced rename: the server asked for a new guild name. The game's window has
-- the page for it (GuildNameChangeFrame, shown to the leader, and to officers
-- when Discord is on: CommunitiesFrame.lua:911-916), so this line is a hand-over
-- to it. The game's text in the warning color.
Window.renameRequired = nil
function Window.RenameShown()
    if not ns.Data.Club() then return false end
    local need = Window.renameRequired
    if need == nil then need = type(GetGuildRenameRequired) == "function" and GetGuildRenameRequired() == true end
    if not need then return false end
    local rights = ns.Data.Rights()
    local discord = type(C_Discord) == "table" and type(C_Discord.IsEnabled) == "function" and C_Discord.IsEnabled() == true
    return rights.leader or (discord and rights.officer) or false
end

function Window.AlertRoom()
    local a = Window.frame and Window.frame.alert
    if not (a and a:IsShown()) then return 0 end
    return Window.MOTD_GAP + a:GetHeight()
end

local function makeAlert(f)
    local a = CreateFrame("Button", nil, f)
    a:SetPoint("TOPLEFT", f, "TOPLEFT", Window.RAIL + Win.Parts.EDGE, -Win.HEADER - 1 - Window.MOTD_GAP)
    a:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Win.Parts.EDGE, -Win.HEADER - 1 - Window.MOTD_GAP)
    a:SetHeight(Style.SIZE.body + 3 + 2 * Window.MOTD_PAD_Y)
    a.back = a:CreateTexture(nil, "BACKGROUND")
    a.back:SetAllPoints(a)
    a.back:SetColorTexture(1, 1, 1, 0.03)
    a.edge = a:CreateTexture(nil, "BORDER")
    a.edge:SetPoint("TOPLEFT", a, "TOPLEFT", 0, 0)
    a.edge:SetPoint("BOTTOMLEFT", a, "BOTTOMLEFT", 0, 0)
    a.edge:SetWidth(Window.MOTD_EDGE)
    a.edge:SetTexture(Win.Parts.WHITE)
    a.text = Style.Text(a, Style.SIZE.body, "LEFT")
    a.text:SetPoint("LEFT", a, "LEFT", Window.MOTD_PAD_X, 0)
    a.text:SetPoint("RIGHT", a, "RIGHT", -Window.MOTD_PAD_X, 0)
    a.text:SetWordWrap(false)
    a.text:SetText(GUILD_NAME_ALERT or L["Your guild needs a new name."])
    a:Hide()
    Window.Handing(a, ns.Clubs.LendOn(ns.Data.ClubId()),
        function(b) DUI.Widgets.Tooltip(b, L["Opens the game's own guild window, to rename the guild there."]) end,
        function() DUI.Widgets.HideTooltip() end)
    return a
end

function Window.Alert()
    local f = Window.frame
    if not f then return end
    local a = f.alert
    local on = Window.RenameShown()
    if on then
        local warn = Style.INK.WARN
        DUI.Palette.Paint(a.edge, "SetVertexColor", warn, 1)
        DUI.Palette.Paint(a.text, "SetTextColor", warn, 1)
        Window.Handing(a, ns.Clubs.LendOn(ns.Data.ClubId()), a.handEnter, a.handLeave)
    end
    a:SetShown(on)
    -- The MOTD line sits under it.
    f.motd:SetPoint("TOPLEFT", f, "TOPLEFT", Window.RAIL + Win.Parts.EDGE, -Win.HEADER - 1 - Window.MOTD_GAP - Window.AlertRoom())
    f.motd:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Win.Parts.EDGE, -Win.HEADER - 1 - Window.MOTD_GAP - Window.AlertRoom())
end

local function makeMotd(f)
    local m = CreateFrame("Button", nil, f)
    m:SetPoint("TOPLEFT", f, "TOPLEFT", Window.RAIL + Win.Parts.EDGE, -Win.HEADER - 1 - Window.MOTD_GAP)
    m:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Win.Parts.EDGE, -Win.HEADER - 1 - Window.MOTD_GAP)
    m.back = m:CreateTexture(nil, "BACKGROUND")
    m.back:SetAllPoints(m)
    m.back:SetColorTexture(1, 1, 1, 0.03)
    m.edge = m:CreateTexture(nil, "BORDER")
    m.edge:SetPoint("TOPLEFT", m, "TOPLEFT", 0, 0)
    m.edge:SetPoint("BOTTOMLEFT", m, "BOTTOMLEFT", 0, 0)
    m.edge:SetWidth(Window.MOTD_EDGE)
    m.edge:SetTexture(Win.Parts.WHITE)
    m.key = Style.Text(m, Style.SIZE.tiny, "LEFT")
    m.key:SetPoint("TOPLEFT", m, "TOPLEFT", Window.MOTD_PAD_X, -Window.MOTD_PAD_Y - 2)
    m.key:SetText(Style.Upper and Style.Upper(L["Today"]) or string.upper(L["Today"]))
    m.new = m:CreateTexture(nil, "ARTWORK")
    m.new:SetTexture(DUI.MEDIA .. "shape-circle.png")
    m.new:SetSize(DUI.Widgets.CHIP_DOT, DUI.Widgets.CHIP_DOT)
    m.new:SetPoint("LEFT", m.key, "RIGHT", 5, 0)
    m.edit = DUI.Widgets.Link(m, Style.SIZE.small)
    m.edit.SetLabel(EDIT or L["Edit"])
    m.edit:SetPoint("TOPRIGHT", m, "TOPRIGHT", -Window.MOTD_PAD_X, -Window.MOTD_PAD_Y)
    m.text = Style.Text(m, Style.SIZE.body, "LEFT")
    m.text:SetPoint("TOPLEFT", m.key, "TOPRIGHT", 18, 2)
    m.text:SetPoint("RIGHT", m.edit, "LEFT", -10, 0)
    m.text:SetWordWrap(false)
    m:SetScript("OnClick", function()
        -- A click may read the game's copy, out of a fight.
        ns.Data.ReadMotd()
        m.open = not m.open
        Window.MotdSeen()
        Window.Motd(true)
    end)
    -- A web address in it is a link: a click on one copies it and leaves the fold alone.
    m:SetHyperlinksEnabled(true)
    m:SetScript("OnHyperlinkClick", function(_, link) DUI.SafeCall(ns.Info.OnLink, link) end)
    m:SetScript("OnHyperlinkEnter", function(self, link) DUI.Widgets.Tooltip(self, ns.Info.LinkTip(link)) end)
    m:SetScript("OnHyperlinkLeave", function() DUI.Widgets.HideTooltip() end)
    m:Hide()
    return m
end

-- The MOTD was read: its mark goes.
function Window.MotdSeen()
    local C, text = motdRead(), ns.Data.Motd()
    if C and type(text) == "string" and text ~= "" then C.guildMotdRead = text end
end

function Window.Motd(animate)
    local f = Window.frame
    if not f then return end
    local m = f.motd
    local text = ns.Data.Motd()
    local page = Window.page or f.current
    if page == "info" and text and text ~= "" then Window.MotdSeen() end
    local show = ns.Data.Club() ~= nil and type(text) == "string" and text ~= "" and page ~= "info"
    Window.Alert()
    if not show then
        m:Hide()
        placeHost(f, 0)
        return
    end
    m.text:SetText(ns.Info.Linked(text))
    m.text:SetWordWrap(m.open == true)
    Style.InkText(m.text, "TEXT")
    Style.InkText(m.key, "pop")
    Style.PaintAccent(m.edge, 1)
    Style.PaintAccent(m.new, 1)
    local C = motdRead()
    local new = not (C and C.guildMotdRead == text)
    if new and not m.new:IsShown() and DUI.Motion and m:IsVisible() then
        m.new:Show()
        DUI.Motion.Pop(m.new)
    else
        m.new:SetShown(new)
    end
    local rights = ns.Data.Rights()
    m.edit:SetShown(rights.motd == true)
    if rights.motd then
        ns.Window.Handing(m.edit, ns.Clubs.LendOn(ns.Data.ClubId()),
            function(row) DUI.Widgets.Tooltip(row, EDIT or L["Edit"], L["Opens the game's own guild window, to edit it there."]) end,
            function() DUI.Widgets.HideTooltip() end)
    else
        ns.Window.Handing(m.edit, nil)
    end
    m:Show()
    local goal = motdHeight(m)
    local M = DUI.Motion
    local from = m:GetHeight()
    if animate and M and type(from) == "number" and from > 0 and from ~= goal then
        M.Tween(m, from, goal, M.FAST, function(h)
            m:SetHeight(h)
            placeHost(f, Window.MOTD_GAP + h)
        end)
    else
        m:SetHeight(goal)
        placeHost(f, Window.MOTD_GAP + goal)
    end
end

-- Voice: the game's headset (VoiceChatHeadsetButton.lua), for the channel picked
-- on the Chat page (the guild's first channel until one is picked). Shown only
-- with voice on the server; off, saying why, when the game wouldn't let you join.

-- The channel it joins, and its voice channel once joined (nil before, and in
-- chat lockdown, when the client hands it back secret).
function Window.VoiceStream()
    local sid = ns.Chat and ns.Chat.stream
    if sid == nil and ns.Chat then
        local list = ns.Chat.Streams()
        sid = list[1] and list[1].id
    end
    return sid
end

local function voiceOf(club, sid)
    if not (club and sid) or ns.Data.Locked() then return nil end
    local c = call(C_VoiceChat, "GetChannelForCommunityStream", club, sid)
    if type(c) ~= "table" or DUI.IsSecret(c.channelID) then return nil end
    return c
end

function Window.VoiceOff()
    local V = C_VoiceChat
    if type(C_SocialRestrictions) == "table" and call(C_SocialRestrictions, "IsAgeVerificationRestricted") == true then
        return call(C_SocialRestrictions, "IsAgeVerificationRestrictedMinor") == true and AGE_RESTRICTED_VOICE_CHAT_MINOR_TOOLTIP
            or AGE_RESTRICTED_VOICE_CHAT_UNVERIFIED_TOOLTIP or L["Voice chat isn't available on this account."]
    end
    local club = ns.Data.ClubId()
    if club and call(V, "GetJoinClubVoiceChannelError", club) ~= nil then return VOICECHAT_DISABLED or L["Voice chat is turned off."] end
    if call(V, "CanPlayerUseVoiceChat") == false then
        return call(V, "IsParentalDisabled") == true and COMMUNITY_FEATURE_UNAVAILABLE_MUTED or VOICECHAT_DISABLED or L["Voice chat is turned off."]
    end
end

function Window.VoiceActive()
    local c = voiceOf(ns.Data.ClubId(), Window.VoiceStream())
    return c ~= nil and c.isActive == true and call(C_VoiceChat, "GetActiveChannelID") == c.channelID
end

function Window.Voice()
    local f = Window.frame
    local v = f and f.voice
    if not v then return end
    local show = call(C_VoiceChat, "IsEnabled") == true and ns.Data.Club() ~= nil
    if f.voiceShown ~= show then
        f.voiceShown = show
        f.headerIcons.Layout()
    end
    if not show then return end
    v.SetOff(Window.VoiceOff() ~= nil)
    v.on = Window.VoiceActive()
    v.SetLit(v.on)
end

-- The click (from the player): in the channel's voice, switch it on or off; else
-- join it, as the game's ChannelFrame does (Legacy voice for communities).
function Window.VoiceClick()
    if Window.VoiceOff() or ns.Data.Locked() then return end
    local club, sid = ns.Data.ClubId(), Window.VoiceStream()
    if not (club and sid) then return end
    local c = voiceOf(club, sid)
    if c then
        if call(C_VoiceChat, "GetActiveChannelID") == c.channelID then
            C_VoiceChat.DeactivateChannel(c.channelID)
        else
            C_VoiceChat.ActivateChannel(c.channelID)
        end
    else
        local legacy = type(Enum) == "table" and type(Enum.VoiceProviderID) == "table" and Enum.VoiceProviderID.Legacy
        if legacy then call(C_VoiceChat, "SetActiveVoiceProvider", legacy) end
        C_VoiceChat.RequestJoinAndActivateCommunityStreamChannel(club, sid)
    end
    Window.Voice()
end

local function voiceTip()
    local why = Window.VoiceOff()
    if why then return why end
    local word = Window.VoiceActive() and (VOICE_CHAT_LEAVE or L["Leave voice chat"]) or (VOICE_CHAT_JOIN or L["Join voice chat"])
    local sid = Window.VoiceStream()
    for _, st in ipairs(ns.Chat and ns.Chat.Streams() or {}) do
        if st.id == sid and st.name ~= "" then return word, st.name end
    end
    return word
end

-- Repaint once, next frame (the client sends roster events in bursts).
function Window.Refresh()
    if not (Window.frame and Win.IsOpen(Window.frame)) then return end
    Window.Header()
    Window.Motd()
    Window.ChatTab()
    Window.Voice()
    if ns.Clubs and ns.Clubs.Fill then ns.Clubs.Fill() end
    local P = pageOf(Window.frame.current)
    if P.Render then P.Render(true) end
end

-- Open, close, follow the game's frame

local function spot() return Window.spot and Window.spot.Get() end

local function place(f)
    local s = spot()
    if s then return Win.PlaceTop(f, s[1], s[2]) end
    f:ClearAllPoints()
    local g = Window.Game()
    if g then f:SetPoint("TOPLEFT", g, "TOPLEFT", 0, 0)
    else f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116) end
end

function Window.Open()
    local f = Window.frame
    if not f then return end
    Window.page = Window.page or ns.Setting("tab") or "roster"
    Window.ChatTab()
    if Window.page == "chat" and ns.Chat and ns.Chat.Off() then Window.page = "roster" end
    ns.Data.Watch(true)
    ns.Data.Request()
    Window.Header()
    Window.Voice()
    if ns.Clubs and ns.Clubs.Fill then ns.Clubs.Fill() end
    if Win.IsOpen(f) then return Window.ShowTab(Window.page) end
    -- Closing the window closed the member card (the game's does the same).
    if ns.Roster and ns.Roster.Clear then ns.Roster.Clear() end
    place(f)
    Window.ShowTab(Window.page)
    Win.Open(f)
    if Window.follow then Win.Followers.WriteWidth(Window.follow) end
end

-- Closing under the mouse: the hovered piece never gets OnLeave.
local function shut(f)
    ns.Data.Watch(false)
    if DUI.Widgets.CloseMenu then DUI.Widgets.CloseMenu() end
    Win.Shut(f)
    DUI.Fire("GuildClosed")
end

-- Close this one now and the game's with it (Win.HideGame). The game's frame
-- isn't protected (seen in game), so this works in a fight too.
function Window.Close()
    local f = Window.frame
    if not f then return end
    local P = Window.page and pageOf(Window.page)
    if P and P.Leave then P.Leave() end
    shut(f)
    local g = Window.Game()
    if g and g:IsShown() then Win.HideGame(g) end
end

-- Which window opens, Daylight UI's or the game's own (Win.Swap): the header's swap
-- icon, a link on the game's window and the options switch all set "enabled".
function Window.Ours() return Window.swap ~= nil and Window.swap.Ours() end

-- The game's window is never handed back while it shows: put back under UIParent,
-- it would run its OnShow from Daylight UI's code, tainted. It closes first, then
-- goes back hidden; a hand-over click then opens it through the game's own button.
function Window.GiveAway()
    local f, g = Window.frame, Window.Game()
    if f and Win.IsOpen(f) then shut(f) end
    if not (Window.follow and g) or InCombatLockdown() then return end
    if g:IsShown() then Win.HideGame(g) end
    Win.Followers.Release(Window.follow, "guild")
end

-- Hand-over: a control that opens the game's own window (the swap icon, a
-- community, a page that stays the game's) gets a secure button laid over it on
-- hover, which clicks the game's guild button. Just before, pre(button) runs
-- (out of combat): it lets go of the parked window, hidden, so the game's own
-- code shows it. In a fight the control's own click runs instead.
Window.GAME_CLICK = "/click GuildMicroButton"

-- Lend the game's window for this click: ours closes, the game's goes back hidden
-- and is parked again once the player closes it.
function Window.Lend()
    local f, g = Window.frame, Window.Game()
    if f and Win.IsOpen(f) then shut(f) end
    if not (Window.follow and g) or InCombatLockdown() then return false end
    if g:IsShown() then Win.HideGame(g) end
    return Win.Followers.Hand(Window.follow, "guild")
end

function Window.Lent() return Window.follow ~= nil and Window.follow.lent.guild == true end

-- A control can be handed this again (a pooled card or menu row gets a new job on
-- each fill); pre nil takes the hand-over off it. attrs: the secure button's own
-- attributes, the game's guild button by default.
function Window.Handing(control, pre, enter, leave, attrs)
    local had = control.handAttrs ~= nil
    control.handPre, control.handEnter, control.handLeave = pre, enter, leave
    control.handAttrs = pre and (attrs or { type1 = "macro", macrotext1 = Window.GAME_CLICK }) or nil
    if Window.hand and Window.hand.button and Window.hand.button.row == control and not pre then Window.hand.Hide() end
    if not control.handHooked then
        control.handHooked = true
        control:HookScript("OnEnter", function(self) Window.HandOver(self) end)
    end
    -- The D-pad is already on it (a Remove just armed): its A button changes now.
    if had ~= (pre ~= nil) and DUI.Pad.On() and DUI.Pad.Stop() == control then DUI.Pad.Refresh(Window.frame) end
end

-- Lays the hand-over button on a control now (its hover does it too): for one
-- that takes it while the mouse is already on it, such as an armed Remove.
function Window.HandOver(control)
    if not control.handAttrs then return end
    if not Window.hand then
        -- One strata above whatever it lies on: the window, or a menu over it.
        Window.hand = Win.Caster({ name = "DaylightUIGuildHand", above = function() return Window.handOn or Window.frame end,
            pre = function(row, button) if row.handPre then row.handPre(button) end end,
            enter = function(row) if row.handEnter then row.handEnter(row) end end,
            leave = function(row) if row.handLeave then row.handLeave(row) end end })
    end
    Window.handOn = control
    Window.hand.Over(control, control.handAttrs)
end

-- On a controller A clicks the control itself, never the button laid over it.
-- This gives A (Pad's secure entries) a click of that button, or nil when the
-- control hands nothing over.
function Window.PadHand(control)
    if InCombatLockdown() or not (control and control.handAttrs) then return nil end
    Window.HandOver(control)
    local b = Window.hand and Window.hand.button
    if not (b and b.row == control) then return nil end
    return { type = "click", clickbutton = b }
end

-- Switched back: an open game window closes, is parked, and opens again out of
-- sight, so this one shows in its place. It parks under a hidden frame, so it
-- can't be parked while shown.
function Window.TakeBack()
    local g = Window.Game()
    if not (Window.follow and g and g:IsShown()) or Win.Followers.Parked(Window.follow, "guild") then return end
    Win.HideGame(g)
    Win.Followers.Tick()
    if not Win.Followers.Parked(Window.follow, "guild") then return end
    g:Show()
end

-- The game's window sits under this one (or will when it opens), so the Skins
-- leave it alone. Shown on its own, picked by the player, it isn't.
function Window.Covers()
    if not (Window.follow and Window.Ours()) then return false end
    local g = Window.Game()
    return not (g and g:IsShown() and not Win.Followers.Parked(Window.follow, "guild"))
end

local function apply(ours)
    if ours then
        if Window.frame then ns.Data.Listen() else Window.Build(ns.module) end
    end
    if ours then Window.TakeBack() else Window.GiveAway() end
end

-- Made before the window is built: it's only built while it's the pick.
function Window.SwapInit()
    Window.swap = Win.Swap({ scope = "Guild", game = Window.Game, addon = "Blizzard_Communities", apply = apply,
        lent = Window.Lent, take = Window.TakeBack })
end

-- Follower callback: the game's frame shown or hidden.
function Window.Changed(_, shown)
    local f = Window.frame
    if not shown then
        if Win.IsOpen(f) then shut(f) end
        return
    end
    Window.Open()
end

function Window.SaveSpot(x, y)
    if Window.spot then Window.spot.Save(x, y) end
end

function Window.Resized(_, _, live)
    local f = Window.frame
    if not (f and Win.IsOpen(f)) then return end
    local page = f.pages[f.current]
    if live then
        if page and page.stack then page.stack:Stretch() end
        return
    end
    local P = pageOf(f.current)
    if P.Render then P.Render(true) end
end

function Window.ResetSpot()
    if not (ns.module and ns.module.db) then return end
    if Window.sizer then Window.sizer.Reset() end
    if Window.spot then Window.spot.Reset() end
end

function Window.Apply()
    local f = Window.frame
    if not f then return end
    f:SetScale(Win.Scale(ns.Setting("scale")))
    if spot() and Win.IsOpen(f) then place(f) end
    Win.Repaint(f)
    if Win.IsOpen(f) then Window.Refresh() end
    if Window.follow then Win.Followers.WriteWidth(Window.follow) end
end

-- A page grows by the member card's room while a member is picked.
Window.side = {}
Window.SIDE = 250
local function width(id) return Window.RAIL + Window.W + (Window.side[id] and Window.SIDE or 0) end
Window.Width = width

-- The member card opened or closed: the window makes room on its right (or gives
-- it back), easing like a change of page.
function Window.SetSide(id, on)
    on = on == true
    if (Window.side[id] == true) == on then return end
    Window.side[id] = on or nil
    local f = Window.frame
    if not f then return end
    local def = f.defs and f.defs[id]
    if def then def.w = width(id) end
    if on and DUI.Pad and DUI.Pad.Scrolls then DUI.Pad.Scrolls(f) end
    if f.current ~= id then return end
    local w, h = Window.sizer.Size(id)
    f.goalW, f.goalH = w, h
    if Win.IsOpen(f) then Win.Feel.Size(f, w, h) else f:SetSize(w, h) end
    if Win.Room then Win.Room.Changed(f) end
    if Window.follow then Win.Followers.WriteWidth(Window.follow) end
end

function Window.Build(mod)
    ns.module = mod
    if Window.frame then return Window.frame end
    local f = Win.New({ name = Window.NAME, escape = false, back = "Guild", w = width(), h = Window.H, portrait = true })
    Window.frame = f
    f.onClose = Window.Close
    -- A note's text box lies over the note that hands over.
    f.padKeys = { { key = "A", secure = function(b)
        return b and (Window.PadHand(b) or Window.PadHand(b:GetParent())) or nil
    end } }
    -- The pages sit right of the left column.
    f.host:SetPoint("TOPLEFT", f, "TOPLEFT", Window.RAIL, -Win.HEADER - 1)
    f.motd = makeMotd(f)
    f.alert = makeAlert(f)
    f.emblem = f:CreateTexture(nil, "ARTWORK", nil, 1)
    f.emblem:SetAllPoints(f.portrait)
    Window.spot = Win.Spot(f, function() return ns.module and ns.module.db end, place)
    Window.Tabard(f.portrait, f.emblem)
    if ns.Clubs and ns.Clubs.Build then ns.Clubs.Build(f) end
    for _, id in ipairs(Window.PAGES) do
        local P = pageOf(id)
        -- Built the first time its tab shows (Win.ShowPage).
        Win.AddPage(f, id, { Build = P.Build or function() end, Fill = P.Fill, pieces = P.Pieces, w = width(id), h = Window.H })
    end
    -- The roster as it is when the window closes becomes "last looked", whichever
    -- tabs were opened.
    DUI.On("GuildClosed", ns.Roster.Remember)
    ns.Data.Listen()
    if Window.swap then
        Window.swap.Icon(f)   -- left of the X: the game's own window instead
        Window.Handing(f.swap, function() Window.swap.Use(false) end,
            function(b) DUI.Widgets.Tooltip(b, DUI.L["Use the game's own window"]) end,
            function() DUI.Widgets.HideTooltip() end)
    end
    -- The gear: the guild's menu, as its card's right-click, plus Chat settings.
    f.gear = Win.HeaderIcon(f, Window.GEAR_ICON, OPTIONS or L["Options"], function(b) ns.Menus.Club(b or f.gear, true) end, "options")
    -- The headset only shows with voice chat on; its room stays either way.
    f.voice = Win.HeaderIcon(f, Window.VOICE_ICON, voiceTip, function() Window.VoiceClick() end, "voice",
        { wanted = function() return f.voiceShown == true end, keep = true })
    -- Not the game's CHAT and INFO: in Russian they say "Channels" and "Help".
    Win.Tabs(f, { { id = "roster", text = L["Roster"] }, { id = "chat", text = L["Chat"] },
        { id = "news", text = L["News"] }, { id = "info", text = L["Info"] } },
        function(id) Window.ShowTab(id, true) end)
    Win.Drag(f, { save = Window.SaveSpot, reset = Window.ResetSpot })
    Win.WheelScale(f, function() return ns.Setting("scale") end, function(v) DUI:Set("Guild", "scale", v) end)
    Window.sizer = Win.Resizable(f, { db = function() return ns.module and ns.module.db end,
        base = function(id) return width(id), Window.H end, minH = Window.MIN_H,
        extra = function(id) return Window.side[id] and Window.SIDE or 0 end,
        save = Window.SaveSpot, resized = Window.Resized, follow = function() return Window.follow end })
    DUI.Movers.onResetAll[#DUI.Movers.onResetAll + 1] = Window.ResetSpot   -- /dui reset
    local refresh = Win.Soon(function() return Window.frame end, Window.Refresh)
    DUI.On("GuildRoster", refresh)
    DUI.On("GuildMotd", function() if Win.IsOpen(f) then Window.Motd() end end)
    DUI.RegisterEvent("GUILD_RENAME_REQUIRED", function(_, need)
        Window.renameRequired = need == true
        if Win.IsOpen(f) then Window.Motd() end
    end)
    local voice = function() if Win.IsOpen(f) then Window.Voice() end end
    for _, e in ipairs({ "VOICE_CHAT_CHANNEL_JOINED", "VOICE_CHAT_CHANNEL_REMOVED", "VOICE_CHAT_CHANNEL_ACTIVATED",
        "VOICE_CHAT_CHANNEL_DEACTIVATED", "VOICE_CHAT_LOGOUT" }) do DUI.RegisterEvent(e, voice) end
    DUI.RegisterEvent("REQUIRED_GUILD_RENAME_RESULT", function()
        Window.renameRequired = nil   -- ask the game again
        if Win.IsOpen(f) then Window.Motd() end
    end)
    -- New guild lines, or lines read elsewhere: the Chat tab's count.
    local count = Win.Soon(function() return Window.frame end, Window.ChatTab)
    DUI.RegisterEvent("CLUB_MESSAGE_ADDED", count)
    DUI.RegisterEvent("STREAM_VIEW_MARKER_UPDATED", count)
    Window.follow = Win.Follow({ key = "guild", frames = { guild = Window.Game }, changed = Window.Changed,
        leave = function() return not Window.Ours() end,
        width = function() return (Window.sizer and Window.sizer.Size(Window.page or "roster") or width()) * Win.Scale(ns.Setting("scale")) end })
    Window.Apply()
    return f
end
