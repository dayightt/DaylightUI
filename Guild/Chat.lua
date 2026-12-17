-- The guild window's Chat page: the guild's channels (Guild, Officer, Discord when
-- linked) as chips over the channel's lines, and a box to talk in. It follows the
-- game's own guild chat (CommunitiesChatFrame.lua): the newest 100 lines on open,
-- 100 more when scrolled near the top, a day line between days, a New line before
-- the first unread message, the channel marked read while it shows.
--
-- Under chat lockdown (boss fights, battlegrounds) the client hands back the
-- lines as secrets: a new one is drawn as given, with no time, link or day line,
-- and nothing is compared. The page draws itself again once the lockdown ends.
--
-- A name in a line is handled here, not by SetItemRef: from Daylight UI's code
-- the game's name click carries taint into its menu (the Chat module found the
-- same). Left-click whispers, Shift-click puts the name in a chat box, right-click
-- opens the member's menu.

local _, DUI = ...
local ns = DUI.Guild
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win
local Parts = Win.Parts

local Chat = {}
ns.Chat = Chat

Chat.MOST = 5000   -- the game's MAX_NUM_CHAT_LINES
Chat.PAGE = 100    -- lines asked for at a time (MAX_NUM_CHAT_LINES_PER_REQUEST)
Chat.NEAR = 30     -- this close to the top, more are asked for
Chat.PAD = 16
Chat.TOP = 12
Chat.GAP = 8
Chat.SAY = 26
Chat.SEND = 76
Chat.BOTTOM = 12

local function W() return DUI.Widgets end
local function secret(v) return DUI.IsSecret(v) end
local function call(t, name, ...)
    local fn = type(t) == "table" and t[name]
    if type(fn) == "function" then return fn(...) end
end
local function club() return ns.Data.ClubId() end

-- The game's channel order (CommunitiesUtil.SortStreams): Guild, General,
-- Officer, Discord, then the rest. Enum.ClubStreamType: General 0, Guild 1,
-- Officer 2, Discord 3, Other 4.
local ORDER = { [1] = 1, [0] = 2, [2] = 3, [3] = 4, [4] = 5 }

function Chat.Streams()
    local id = club()
    local list = id and call(C_Club, "GetStreams", id)
    local out = {}
    if type(list) ~= "table" or secret(list) then return out end
    for _, s in ipairs(list) do
        local sid, kind = s.streamId, s.streamType
        if type(sid) == "number" and not secret(sid) and type(kind) == "number" and not secret(kind) then
            out[#out + 1] = { id = sid, kind = kind, name = not secret(s.name) and s.name or "" }
        end
    end
    table.sort(out, function(a, b)
        local x, y = ORDER[a.kind] or 9, ORDER[b.kind] or 9
        if x ~= y then return x < y end
        return a.id < b.id
    end)
    return out
end

-- Unread lines in the guild's channels: the ones the client holds that are newer
-- than each channel's view marker. None counted under chat lockdown.
function Chat.Unread()
    local id = club()
    if not id or ns.Data.Locked() then return 0 end
    local n = 0
    for _, s in ipairs(Chat.Streams()) do
        local marker = call(C_Club, "GetStreamViewMarker", id, s.id)
        local ranges = type(marker) == "number" and not secret(marker) and call(C_Club, "GetMessageRanges", id, s.id)
        local last = type(ranges) == "table" and ranges[#ranges]
        local list = last and call(C_Club, "GetMessagesBefore", id, s.id, last.newestMessageId, Chat.PAGE) or {}
        for _, m in ipairs(list) do
            local e = type(m.messageId) == "table" and m.messageId.epoch
            if type(e) == "number" and not secret(e) and e > marker then n = n + 1 end
        end
    end
    return n
end

local function streamOf(id)
    for _, s in ipairs(Chat.list or {}) do if s.id == id then return s end end
end

-- Why the page can't be used at all, in the game's words, or nil.
function Chat.Off()
    local id = club()
    if id and call(C_Club, "IsAccountMuted", id) == true then
        return ERR_PARENTAL_CONTROLS_CHAT_MUTED or L["Chat is muted for this account."]
    end
    if call(C_SocialRestrictions, "IsChatDisabled") == true then
        return L["Chat is switched off for this account."]
    end
end

-- The channel's color, as the game's chat window paints it.
local function lineColor(stream)
    local U = type(ChatFrameUtil) == "table" and ChatFrameUtil or nil
    local id = club()
    if id and stream and U and type(U.GetCommunitiesChannelColor) == "function" then
        local r, g, b = U.GetCommunitiesChannelColor(id, stream)
        if type(r) == "number" then return r, g, b end
    end
    local s = streamOf(stream)
    local key = s and (s.kind == 2 and "OFFICER" or (s.kind == 1 or s.kind == 3) and "GUILD") or "CHANNEL"
    local c = type(ChatTypeInfo) == "table" and ChatTypeInfo[key]
    if type(c) == "table" then return c.r, c.g, c.b end
    return 1, 1, 1
end

local function hex(c) return Parts.Hex(c) end
local function inkRGB(role) local c = Style.INK[role]; return c[1], c[2], c[3] end

-- ---------------------------------------------------------------------
-- Lines
-- ---------------------------------------------------------------------

local function seconds(mid) return mid.epoch / 1000000 end

local function dayOf(mid)
    local t = date("*t", math.floor(seconds(mid)))
    return t.year * 1000 + t.yday
end

-- "Today", "Yesterday" or the weekday and date, as the game's day line says.
local function dayWords(mid)
    local s = math.floor(seconds(mid))
    local now = date("*t")
    local t = date("*t", s)
    local y = date("*t", time() - 86400)
    if t.year == now.year and t.yday == now.yday then return COMMUNITIES_CHAT_FRAME_TODAY_NOTIFICATION or L["Today"] end
    if t.year == y.year and t.yday == y.yday then return COMMUNITIES_CHAT_FRAME_YESTERDAY_NOTIFICATION or L["Yesterday"] end
    local C = type(C_DateAndTime) == "table" and C_DateAndTime or nil
    if C and type(C.GetCalendarTimeFromEpoch) == "function" and type(CalendarUtil) == "table"
        and type(CalendarUtil.FormatCalendarTimeWeekday) == "function" then
        local text = CalendarUtil.FormatCalendarTimeWeekday(C.GetCalendarTimeFromEpoch(mid.epoch))
        if type(text) == "string" then return text end
    end
    return date("%A %d %B", s)
end

-- A day or New line: one blank line above it, as the game spaces them.
local function notice(text, r, g, b, back)
    local log = Chat.page.log
    if back then
        log:BackFillMessage(text, r, g, b)
        log:BackFillMessage(" ")
    else
        log:AddMessage(" ")
        log:AddMessage(text, r, g, b)
    end
end
local function dayLine(mid, back) local r, g, b = inkRGB("LABEL"); notice(dayWords(mid), r, g, b, back) end
local function newLine(back) local r, g, b = Style.Pop(); notice(COMMUNITIES_CHAT_FRAME_UNREAD_MESSAGES_NOTIFICATION or L["New"], r, g, b, back) end

local function className(author)
    local id = author.classID
    if type(id) ~= "number" or secret(id) then return nil end
    local info = call(C_CreatureInfo, "GetClassInfo", id)
    return type(info) == "table" and info.classFile or nil
end

-- What a Discord line carried, ahead of its words, in the order the game adds
-- them (ChatFrameUtil.FormatDiscordMessage); a failed send says only that.
-- Under chat lockdown the flags may be secret: then the words show as sent.
local DISCORD_TAGS = {
    { "hasAttachment", "DISCORD_MESSAGE_ATTACHMENT", "[Attachment]" },
    { "hasPoll", "DISCORD_MESSAGE_POLL", "[Poll]" },
    { "hasEmbed", "DISCORD_MESSAGE_EMBED", "[Embed]" },
    { "hasSticker", "DISCORD_MESSAGE_STICKER", "[Sticker]" },
    { "hasEmoji", "DISCORD_MESSAGE_EMOJI", "[Emoji]" },
}
local function flag(info, key)
    local v = info[key]
    return not secret(v) and v == true
end
function Chat.Discord(info, content)
    if type(info) ~= "table" or not flag(info, "fromDiscord") then return content end
    local tag = hex(Style.INK.WARN)
    for _, t in ipairs(DISCORD_TAGS) do
        if flag(info, t[1]) then content = tag .. (_G[t[2]] or L[t[3]]) .. "|r " .. content end
    end
    if flag(info, "hasForwardedMessage") and info.forwardedMessage ~= nil then
        content = tag .. (DISCORD_MESSAGE_FORWARD or L["[Forwarded]"]) .. "|r " .. info.forwardedMessage
    end
    if flag(info, "hasError") then
        content = hex(Style.INK.BAD) .. (DISCORD_MESSAGE_FAILED_TO_SEND or L["Failed to send to Discord."]) .. "|r"
    end
    return content
end

-- One message as the game's chat window writes it: the time (by the chat's own
-- timestamp setting), the name as a link in its class color, then the words.
function Chat.Format(stream, m)
    local a = type(m.author) == "table" and m.author or {}
    local name = type(a.name) == "string" and a.name or " "
    local mid = m.messageId
    local shown = name
    local token = className(a)
    if token then
        local r, g, b = Style.ClassTextColor(token)
        shown = hex({ r, g, b }) .. name .. "|r"
    end
    local link = string.format("|HplayerCommunity:%s:%s:%s:%s:%s|h%s|h", name, tostring(club()), tostring(stream),
        string.format("%.0f", mid.epoch), tostring(mid.position), shown)
    local content
    if m.destroyed then
        local by = type(m.destroyer) == "table" and type(m.destroyer.name) == "string" and m.destroyer.name
        content = hex(Style.INK.OFF) .. (by and string.format(COMMUNITIES_CHAT_MESSAGE_DESTROYED_BY or L["Message removed by %s."], by)
            or (COMMUNITIES_CHAT_MESSAGE_DESTROYED or L["Message removed."])) .. "|r"
    elseif m.edited then
        content = string.format(COMMUNITIES_CHAT_MESSAGE_EDITED_FMT or "%s %s", m.content or "",
            hex(Style.INK.OFF) .. (COMMUNITIES_CHAT_MESSAGE_EDITED or L["(edited)"]) .. "|r")
    else
        content = m.content or ""
    end
    if not m.destroyed then content = Chat.Discord(a.discordInfo, content) end
    local out = string.format(COMMUNITIES_CHAT_MESSAGE_FORMAT or "%s: %s", link, content)
    local U = type(ChatFrameUtil) == "table" and ChatFrameUtil or nil
    local fmt = U and type(U.GetTimestampFormat) == "function" and U.GetTimestampFormat()
    if type(fmt) == "string" then
        local s = seconds(mid)
        local when = type(TimeUtil) == "table" and type(TimeUtil.BetterDate) == "function" and TimeUtil.BetterDate(fmt, s) or date(fmt, s)
        out = hex(Style.INK.OFF) .. when .. "|r" .. out
    end
    return out
end

-- A line under chat lockdown: name and words drawn as the client gives them
-- (secret), never read or tested.
local function lockedLine(stream, m)
    local log = Chat.page.log
    if type(m) ~= "table" or secret(m) then return end
    local a, content = m.author, m.content
    local name
    if type(a) == "table" and not secret(a) then name = a.name end
    if type(content) == "nil" then return end
    -- Joined with .., which keeps a secret a secret (the game's "%s: %s" format).
    local text = content
    if type(name) ~= "nil" then text = name .. ": " .. content end
    log:AddMessage(text, lineColor(stream))
    Chat.stale = true
end

local function sameId(a, b)
    return type(a) == "table" and type(b) == "table" and a.epoch == b.epoch and a.position == b.position
end

-- A message at the bottom (or, back-filled, at the top). Its line keeps the club,
-- channel, message id and name, as the game's does, for updates and the menu.
local function add(stream, m, back)
    local log = Chat.page.log
    local mid = m.messageId
    local edge = back and Chat.oldest or Chat.newest
    if edge and dayOf(edge) ~= dayOf(mid) then dayLine(back and edge or mid, back) end
    local r, g, b = lineColor(stream)
    local a = type(m.author) == "table" and m.author or {}
    if back then
        log:BackFillMessage(Chat.Format(stream, m), r, g, b, club(), stream, mid, a.memberId, a.name)
        Chat.oldest = mid
    else
        log:AddMessage(Chat.Format(stream, m), r, g, b, club(), stream, mid, a.memberId, a.name)
        Chat.newest = mid
        if not Chat.oldest then Chat.oldest = mid end
    end
end

-- The newest lines the client holds, with the day and New lines; then the
-- channel is marked read.
function Chat.Display()
    local page, stream, id = Chat.page, Chat.stream, club()
    if not (page and stream and id) then return end
    if ns.Data.Locked() then Chat.stale = true; return end
    Chat.stale = nil
    page.log:Clear()
    Chat.oldest, Chat.newest = nil, nil
    local ranges = call(C_Club, "GetMessageRanges", id, stream)
    local last = type(ranges) == "table" and ranges[#ranges]
    if not last or last.newestMessageId.epoch < last.oldestMessageId.epoch then return end
    local list = call(C_Club, "GetMessagesBefore", id, stream, last.newestMessageId, Chat.PAGE) or {}
    local marker = call(C_Club, "GetStreamViewMarker", id, stream)
    for _, m in ipairs(list) do
        local mid = m.messageId
        if Chat.newest and dayOf(Chat.newest) ~= dayOf(mid) then dayLine(mid) end
        if marker and mid.epoch > marker then newLine(); marker = nil end
        local r, g, b = lineColor(stream)
        local a = type(m.author) == "table" and m.author or {}
        page.log:AddMessage(Chat.Format(stream, m), r, g, b, id, stream, mid, a.memberId, a.name)
        Chat.newest = mid
    end
    Chat.oldest = list[1] and list[1].messageId or nil
    call(C_Club, "AdvanceStreamViewMarker", id, stream)
    Chat.Dots()
end

local function rangeEmpty(r)
    local n, o = r.newestMessageId, r.oldestMessageId
    return n.epoch < o.epoch or (n.epoch == o.epoch and n.position < o.position)
end

-- The game's RequestInitialMessages: what was said while you were offline isn't
-- held until asked for. Asked only once the channel is connected (focusing it
-- connects it a moment later, CLUB_STREAM_SUBSCRIBED) and outside chat lockdown;
-- until then it waits, and a range the client holds with nothing in it counts
-- as nothing held.
function Chat.Initial()
    local id, sid = club(), Chat.stream
    if not (Chat.wantInitial and id and sid) or ns.Data.Locked() then return end
    if call(C_Club, "IsSubscribedToStream", id, sid) ~= true then return end
    Chat.wantInitial = nil
    local ranges = call(C_Club, "GetMessageRanges", id, sid)
    if type(ranges) ~= "table" then return end
    local last = ranges[#ranges]
    if not last or rangeEmpty(last) then
        call(C_Club, "RequestMoreMessagesBefore", id, sid, nil)
        Chat.asked = true
    else
        Chat.asked = nil
    end
end

-- Older lines the client now holds go in at the top. One more than a page is
-- asked for: the list ends with the oldest line already shown.
function Chat.Backfill()
    local stream, id = Chat.stream, club()
    if not (Chat.page and stream and id and Chat.oldest) or ns.Data.Locked() then return end
    local list = call(C_Club, "GetMessagesBefore", id, stream, Chat.oldest, Chat.PAGE + 1) or {}
    local n = #list
    if n > 0 and sameId(list[n].messageId, Chat.oldest) then n = n - 1 end
    for i = n, 1, -1 do
        if Chat.page.log:GetNumMessages() >= Chat.MOST then break end
        add(stream, list[i], true)
    end
end

-- Scrolled near the top: ask the server for older lines, once at a time, never
-- past the beginning or the most kept.
function Chat.More()
    local log, stream, id = Chat.page and Chat.page.log, Chat.stream, club()
    if not (log and stream and id and Chat.oldest) or Chat.asked or ns.Data.Locked() then return end
    if log:GetNumMessages() >= Chat.MOST then return end
    if log:GetMaxScrollRange() - log:GetScrollOffset() > Chat.NEAR then return end
    if call(C_Club, "IsBeginningOfStream", id, stream, Chat.oldest) == true then return end
    local have = call(C_Club, "RequestMoreMessagesBefore", id, stream, Chat.oldest, Chat.PAGE)
    if have == true then Chat.Backfill() else Chat.asked = true end
end

-- A line changed (deleted, edited): written again where it is.
local function updated(stream, mid)
    local log = Chat.page.log
    local id = club()
    log:TransformMessages(function(_, _, _, _, c, s, m)
        return c == id and s == stream and sameId(m, mid)
    end, function(_, r, g, b, c, s, m, member, name)
        local info = call(C_Club, "GetMessageInfo", c, s, m)
        local text = type(info) == "table" and Chat.Format(s, info) or ""
        return text, r, g, b, c, s, m, member, name
    end)
end

-- ---------------------------------------------------------------------
-- Channels
-- ---------------------------------------------------------------------

-- A chip's dot: something new on a channel that isn't the shown one.
function Chat.Dots()
    local page, id = Chat.page, club()
    if not (page and id) then return end
    for sid, b in pairs(page.chips.byId) do
        b.SetDot(sid ~= Chat.stream and call(C_Club, "GetStreamViewMarker", id, sid) ~= nil)
    end
end

-- Lets go of the shown channel: the client stops sending it as if read.
function Chat.Leave()
    local id = club()
    if Chat.focused and id then
        call(C_Club, "UnfocusStream", id, Chat.focused)
        call(C_Club, "ClearAutoAdvanceStreamViewMarker")
    end
    Chat.focused = nil
end

function Chat.Pick(sid)
    local id = club()
    if not (Chat.page and id and sid) then return end
    if Chat.focused and Chat.focused ~= sid then call(C_Club, "UnfocusStream", id, Chat.focused) end
    Chat.stream = sid
    Chat.asked = nil
    if ns.Window.Voice then ns.Window.Voice() end   -- the headset follows the picked channel
    for k, b in pairs(Chat.page.chips.byId) do b.SetOn(k == sid) end
    if Chat.focused ~= sid then
        call(C_Club, "FocusStream", id, sid)
        call(C_Club, "SetAutoAdvanceStreamViewMarker", id, sid)
        Chat.focused = sid
    end
    Chat.wantInitial = true
    Chat.Initial()
    Chat.Display()
    if Chat.page.box.hint then
        local s = streamOf(sid)
        Chat.page.box.hint:SetText(s and s.name ~= "" and string.format(L["Say in %s"], s.name) or "")
    end
end

-- The chips: one per channel, laid out left to right.
local function layChips()
    local page = Chat.page
    local list = Chat.Streams()
    Chat.list = list
    local chips = page.chips
    chips.byId = {}
    local x = 0
    for i, s in ipairs(list) do
        local b = chips.list[i]
        if not b then
            b = W().Chip(chips.frame)
            chips.list[i] = b
            b:SetScript("OnClick", function(self) if self.sid then Chat.Pick(self.sid) end end)
        end
        b.sid = s.id
        b.text:SetText(s.name ~= "" and s.name or (s.kind == 2 and OFFICER or GUILD) or "")
        b.FitWidth()
        b:ClearAllPoints()
        b:SetPoint("LEFT", chips.frame, "LEFT", x, 0)
        x = x + b:GetWidth() + W().CHIP_GAP
        b:Show()
        chips.byId[s.id] = b
    end
    for i = #list + 1, #chips.list do chips.list[i]:Hide(); chips.list[i].sid = nil end
    return list
end

-- ---------------------------------------------------------------------
-- Talking
-- ---------------------------------------------------------------------

local function sayLine(text, role)
    local r, g, b = inkRGB(role)
    Chat.page.log:AddMessage(text, r, g, b)
end

-- Sends what's typed to the shown channel. Returns true when the words are done
-- with (sent, or refused for good); false keeps them in the box.
function Chat.Send(text)
    local id, sid = club(), Chat.stream
    if type(text) ~= "string" or text == "" or not (id and sid) then return true end
    if ns.Data.Locked() then
        sayLine(L["Guild chat can't be sent while chat is locked down. Your words wait in the box."], "WARN")
        return false
    end
    if call(C_Club, "IsSubscribedToStream", id, sid) ~= true then
        if call(C_Club, "IsAccountMuted", id) == true and UIErrorsFrame then
            UIErrorsFrame:AddExternalErrorMessage(ERR_PARENTAL_CONTROLS_CHAT_MUTED or L["Chat is muted for this account."])
        end
        return true
    end
    local info = call(C_Club, "GetStreamInfo", id, sid)
    if type(info) ~= "table" then return true end
    if (info.streamType == 1 or info.streamType == 3) and not ns.Data.Rights().speak then
        local why = ERR_GUILD_PERMISSIONS or L["You don't have permission to do that."]
        sayLine(why, "WARN")
        call(ChatFrameUtil, "DisplaySystemMessageInPrimary", why)
        return true
    end
    DUI.SafeCall(C_Club.SendMessage, id, sid, text)
    return true
end

local function sendBox()
    local box = Chat.page.box
    if Chat.Send(box:GetText() or "") then box:SetText("") end
    box:ClearFocus()
end

-- ---------------------------------------------------------------------
-- Clicks on a line
-- ---------------------------------------------------------------------

local function memberNamed(name)
    for _, r in ipairs(ns.Data.Members()) do if r.name == name then return r end end
    return { name = name }
end

-- May this line be deleted (the game's privileges: your own, or anyone's)?
local function canDelete(r)
    local id = club()
    local p = id and call(C_Club, "GetClubPrivileges", id)
    if type(p) ~= "table" then return false end
    if r.isSelf then return p.canDestroyOwnMessage == true end
    return p.canDestroyOtherMessage == true
end

-- Link kinds that have a tooltip of their own, as in the chat box.
Chat.TIP_LINKS = { item = true, spell = true, enchant = true, quest = true, talent = true,
    achievement = true, currency = true, instancelock = true }

-- Drawn through Parts.ItemTip, so an item redraws with its compare on Shift.
local linkTip = Parts.ItemTip(function(frame)
    local link = frame.tipLink
    GameTooltip:SetOwner(frame, "ANCHOR_CURSOR")
    GameTooltip:SetHyperlink(link)
    GameTooltip:Show()
    if link:match("^item:") then return link end
end)

function Chat.LinkEnter(frame, link)
    if type(link) ~= "string" or secret(link) or type(GameTooltip) ~= "table" then return end
    local kind = link:match("^(%a+):")
    if not Chat.TIP_LINKS[kind] then return end
    frame.tipLink = link
    linkTip(frame)
end

-- As the game's chat frames do on leaving a link.
function Chat.LinkLeave()
    if type(GameTooltip) == "table" then GameTooltip:Hide() end
end

function Chat.OnLink(frame, link, text, button)
    if type(link) ~= "string" or secret(link) then return end
    local name, c, s, epoch, position = link:match("^playerCommunity:([^:]*):([^:]*):([^:]*):([^:]*):([^:]*)")
    if not name then
        -- A community invite never goes to SetItemRef from here: the game makes
        -- its one invite listener on the first invite click, and made from
        -- Daylight UI's click it refuses every invite's answer all session.
        -- Shift still pastes it, as the game's click would.
        if link:find("^clubTicket:") then
            if button == "LeftButton" and IsModifiedClick and IsModifiedClick("CHATLINK")
                and type(text) == "string" and not secret(text) then
                DUI.InsertLink(text)
            end
            return
        end
        -- In a chat lockdown the game's insert, run from here, would have the
        -- game refuse the player's whole line (DUI.InsertLink).
        if button == "LeftButton" and IsModifiedClick and IsModifiedClick("CHATLINK") and DUI.Pad.Lockdown()
            and type(text) == "string" and not secret(text) and DUI.InsertLink(text) then return end
        SetItemRef(link, text, button, nil)
        return
    end
    local r = memberNamed(name)
    if button == "RightButton" then
        local extra
        local mid = { epoch = tonumber(epoch), position = tonumber(position) }
        local cid, sid = tonumber(c), tonumber(s)
        if mid.epoch and cid and sid and canDelete(r) then
            extra = { delete = function() DUI.SafeCall(C_Club.DestroyMessage, cid, sid, mid) end }
        end
        ns.Menus.Member(r, frame, extra)
        return
    end
    if IsModifiedClick and IsModifiedClick("CHATLINK") then
        DUI.InsertLink(name)
        return
    end
    local S = DUI.Social and DUI.Social.Data
    if S and S.Whisper then S.Whisper(name) end
end

-- ---------------------------------------------------------------------
-- Events: acted on only while the page shows
-- ---------------------------------------------------------------------

local function showing() return Chat.page ~= nil and Chat.page:IsVisible() end
local function ours(c, s) return not secret(c) and not secret(s) and c == club() and s == Chat.stream end

local function onAdded(_, c, s, mid)
    if not showing() then return end
    if not ours(c, s) then return Chat.Dots() end
    if secret(mid) then return end
    local m = call(C_Club, "GetMessageInfo", c, s, mid)
    if ns.Data.Locked() then return lockedLine(s, m) end
    if type(m) == "table" then add(s, m) end
end

local function onHistory(_, c, s)
    if not showing() then return end
    if ours(c, s) then
        if Chat.page.log:GetNumMessages() > 0 then Chat.Backfill() else Chat.Display() end
    end
    Chat.asked = nil
end

local function onSubscribed(_, c, s)
    if showing() and ours(c, s) then Chat.Initial() end
end

local function onUpdated(_, c, s, mid)
    if showing() and ours(c, s) and not secret(mid) and not ns.Data.Locked() then updated(s, mid) end
end

-- ---------------------------------------------------------------------
-- The page
-- ---------------------------------------------------------------------

-- Opened, or the roster changed: the channels may have, and lines held back
-- during a lockdown are drawn now.
function Chat.Render()
    if not Chat.page then return end
    local list = layChips()
    if streamOf(Chat.stream) then Chat.Initial() end
    if not streamOf(Chat.stream) then
        Chat.Pick(list[1] and list[1].id)
    elseif Chat.stale and not ns.Data.Locked() then
        Chat.Display()
    else
        Chat.Dots()
    end
end

function Chat.Fill()
    if not Chat.page then return end
    local list = layChips()
    local keep = streamOf(Chat.stream) and Chat.stream or (list[1] and list[1].id)
    Chat.Pick(keep)
end

function Chat.Build(page)
    Chat.page = page
    local P = Chat.PAD
    page.chips = { list = {}, byId = {} }
    page.chips.frame = CreateFrame("Frame", nil, page)
    page.chips.frame:SetPoint("TOPLEFT", page, "TOPLEFT", P, -Chat.TOP)
    page.chips.frame:SetPoint("TOPRIGHT", page, "TOPRIGHT", -P, -Chat.TOP)
    page.chips.frame:SetHeight(W().CHIP_HEIGHT)

    page.send = W().Button(page, L["Send"], Chat.SAY)
    page.send:SetWidth(Chat.SEND)
    page.send:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -P, Chat.BOTTOM)
    page.send:SetScript("OnClick", sendBox)

    page.box = W().Input(page, { height = Chat.SAY, maxLetters = 255 })
    page.box:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", P, Chat.BOTTOM)
    page.box:SetPoint("RIGHT", page.send, "LEFT", -Chat.GAP, 0)
    page.box:SetScript("OnEnterPressed", sendBox)
    DUI.LinkBox(page.box)

    local log = CreateFrame("ScrollingMessageFrame", nil, page)
    page.log = log
    log:SetPoint("TOPLEFT", page.chips.frame, "BOTTOMLEFT", 0, -Chat.GAP)
    log:SetPoint("BOTTOMRIGHT", page.send, "TOPRIGHT", -W().SCROLL.width - W().SCROLL.gap, Chat.GAP)
    Style.DressText(log, Style.SIZE.body, { outline = "", shadow = 0 })
    log:SetJustifyH("LEFT")
    log:SetMaxLines(Chat.MOST)
    log:SetFading(false)
    log:SetIndentedWordWrap(true)
    log:SetTextCopyable(true)
    log:SetHyperlinksEnabled(true)
    log:EnableMouseWheel(true)
    log:SetScript("OnMouseWheel", function(self, delta) self:ScrollByAmount(delta * 3) end)
    log:SetScript("OnHyperlinkClick", Chat.OnLink)
    log:SetScript("OnHyperlinkEnter", Chat.LinkEnter)
    log:SetScript("OnHyperlinkLeave", Chat.LinkLeave)
    log:SetOnScrollChangedCallback(function() DUI.SafeCall(Chat.More) end)
    page.bar = W().Scroll(log, { parent = page, wheel = false,
        read = function()
            local max = log:GetMaxScrollRange()
            return max - log:GetScrollOffset(), max, log:GetNumVisibleLines()
        end,
        write = function(v) log:SetScrollOffset(math.floor(log:GetMaxScrollRange() - v + 0.5)) end })

    DUI.RegisterEvent("CLUB_MESSAGE_ADDED", onAdded)
    DUI.RegisterEvent("CLUB_MESSAGE_HISTORY_RECEIVED", onHistory)
    DUI.RegisterEvent("CLUB_MESSAGE_UPDATED", onUpdated)
    DUI.RegisterEvent("CLUB_STREAM_SUBSCRIBED", onSubscribed)
    DUI.RegisterEvent("STREAM_VIEW_MARKER_UPDATED", function() if showing() then Chat.Dots() end end)
    return page
end

function Chat.Pieces(page) return { page.chips and page.chips.frame, page.log, page.box } end
