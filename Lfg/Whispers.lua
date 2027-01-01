-- The Whispers tab: every whisper the player got this session, newest first, each as
-- a Find a group row (the sender in their class color and level, the message under
-- it, how long ago) with Location, Invite and Remove at its right end. Logged from
-- login whether or not the window was ever opened, in memory only: a reload starts
-- empty. Each whisper lights the tab.
--
-- In chat lockdown (dungeons, raids, battlegrounds) a whisper's text, sender and guid
-- arrive secret. They are kept as they came and only ever handed to SetText; a row
-- with a hidden sender offers Remove alone, since Invite, Location, the marks and the
-- menu all need a name that can be read.

local _, DUI = ...
DUI.Lfg = DUI.Lfg or {}
local ns = DUI.Lfg
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win

local Whispers = {}
ns.Whispers = Whispers

Whispers.TIP_MAX = 1000   -- bytes of a message shown on hover, then the game's CONTINUED
Whispers.TOP = 10         -- the list's top inset
Whispers.MARK_ICON = { friend = "ui-friend.png", guild = "ui-guild.png" }

local secret = DUI.IsSecret

-- A name or text that can be read: a plain, non-empty string.
local function readable(v)
    if secret(v) or type(v) ~= "string" or v == "" then return nil end
    return v
end

local function plainNumber(v)
    if secret(v) or type(v) ~= "number" then return nil end
    return v
end

-- The log, newest first

local log = {}

function Whispers.Log() return log end

function Whispers.Max()
    local n = plainNumber(ns.Setting and ns.Setting("whisperLog"))
    if not n or n ~= n then n = ns.DEFAULTS.whisperLog end
    return math.max(1, math.floor(n))
end

-- Drops the oldest past the setting. True when any went.
function Whispers.Trim()
    local max, cut = Whispers.Max(), false
    while #log > max do
        log[#log] = nil
        cut = true
    end
    return cut
end

local function shownPage()
    local page = Whispers.page
    return page and page:IsVisible() and page or nil
end

-- Lights the tab, picked or not, window open or closed (it shows when it opens).
local function glow()
    local f = ns.Window and ns.Window.frame
    if not (f and f.tabs) then return end
    for _, t in ipairs(f.tabs) do
        if t.id == "whispers" and t.Glow then DUI.SafeCall(t.Glow) end
    end
end

-- The sender's class and level, read once from the guid when the whisper comes. The
-- client takes a secret guid; what it answers then is kept only when plain.
local function senderInfo(guid)
    if type(GetPlayerInfoByGUID) ~= "function" then return nil end
    if not secret(guid) and (type(guid) ~= "string" or guid == "") then return nil end
    local ok, _, class, _, _, _, _, _, level = DUI.SafeReturn(GetPlayerInfoByGUID, guid)
    if not ok then return nil end
    return readable(class), plainNumber(level)
end

-- Logs one whisper. text, name and guid may be secret; lineID never is (the chat line,
-- for Report). me: the player's own words, to that name.
function Whispers.Add(text, name, guid, lineID, me)
    local class, level = senderInfo(guid)
    local e = { text = text, name = name, guid = guid, lineID = plainNumber(lineID), class = class, level = level, at = GetTime(), me = me }
    table.insert(log, 1, e)
    Whispers.Trim()
    DUI.Fire("LfgWhisper")
    glow()
    local page = shownPage()
    if page then Whispers.Render(page, true) end
    return e
end

-- Takes one entry out, by identity: two whispers with the same words stay apart.
function Whispers.Remove(entry)
    for i, e in ipairs(log) do
        if rawequal(e, entry) then
            table.remove(log, i)
            DUI.Fire("LfgWhisper")
            Whispers.Render()
            return true
        end
    end
    return false
end

function Whispers.Clear()
    for i = #log, 1, -1 do log[i] = nil end
    DUI.Fire("LfgWhisper")
    Whispers.Render()
end

-- Whispers to the player, not Battle.net's. Retail's page shows whole talks, so there the
-- player's own answers are kept too.
local function onWhisper(event, ...)
    local text, name = ...
    local lineID, guid = select(11, ...)
    Whispers.Add(text, name, guid, lineID, event == "CHAT_MSG_WHISPER_INFORM" or nil)
end
DUI.RegisterEvent("CHAT_MSG_WHISPER", onWhisper)
if DUI.IS_RETAIL then DUI.RegisterEvent("CHAT_MSG_WHISPER_INFORM", onWhisper) end

-- The setting lowered: trimmed at once, in a fight too (only Daylight UI's own rows change).
local function onSetting(scope, path)
    if scope ~= "GroupFinder" or path ~= "whisperLog" then return end
    if Whispers.Trim() then
        DUI.Fire("LfgWhisper")
        Whispers.Render()
    end
end
DUI.On("SettingChanged", onSetting)

-- What a row offers

local function data() return ns.Data end

local function canInvite(name)
    return readable(name) ~= nil and data().CanInviteName(name)
end

-- Invite shares Ask to Join's short rest; no message goes with it.
function Whispers.Invite(name)
    if not canInvite(name) then return false end
    if not ns.Say.Rested() then return false end
    data().Invite(name)
    return true
end

local function lookup()
    local K = ns.Lookup
    if type(K) == "table" and type(K.Ask) == "function" and type(K.State) == "function" then return K end
    return nil
end

-- The word after the level once Location was asked.
local function whereOf(name)
    local K = lookup()
    if not (K and name) then return nil end
    local state, zone = K.State(name)
    if state == "searching" then
        return { text = readable(_G.SEARCHING) or L["Searching..."], color = Style.INK.LABEL, breathe = true }
    elseif state == "found" and readable(zone) then
        return { text = zone, color = Style.INK.TEXT, icon = true }
    elseif state == "notfound" or state == "found" then
        return { text = L["Not found"], color = Style.INK.OFF }
    end
    return nil
end

local function locationTip(name)
    local K = lookup()
    if K and type(K.Tip) == "function" then return K.Tip(name) end
    return L["Location@@player"], nil
end

-- Right to left: Remove at the end, Invite, then Location.
local function actionsOf(e, name)
    local out = {
        { id = "remove", icon = "ui-close.png", tip = REMOVE or L["Remove"], onClick = function() Whispers.Remove(e) end },
    }
    if not name then return out end
    -- Dimmed, too, while the rest shared with Ask to Join lasts.
    out[#out + 1] = { id = "invite", icon = "ui-plus.png", tip = INVITE or L["Invite"],
        off = not canInvite(name) or ns.Say.Rest() > 0,
        onClick = function() Whispers.Invite(name) end }
    local K = lookup()
    -- The game's rule that turns the Who list off takes Location away: its /who would be refused.
    if K and not (type(K.Off) == "function" and K.Off()) then
        local busy = type(K.Busy) == "function" and K.Busy() == true
        out[#out + 1] = { id = "location", icon = "ui-data-location.png", off = busy, silentOff = true,
            tip = function() return locationTip(name) end,
            onClick = function()
                local now = lookup()
                if now then now.Ask(name) end
            end }
    end
    return out
end

-- Asked by the whisper's guid (Order.KindOfGuid), never by a guess at the name's spelling.
local function markOf(guid)
    if ns.Setting("marks") == false then return nil end
    local kind = ns.Order.KindOfGuid(guid)
    return kind and Whispers.MARK_ICON[kind], kind and ns.Order.Word(kind)
end

-- The message on hover, whole up to TIP_MAX bytes (never cutting a letter in two).
-- A secret message is shown whole: it can't be measured.
function Whispers.Cut(text)
    if secret(text) or type(text) ~= "string" or #text <= Whispers.TIP_MAX then return text end
    local cut = Whispers.TIP_MAX
    while cut > 1 do
        local next = string.byte(text, cut + 1)
        if not (next and next >= 128 and next < 192) then break end
        cut = cut - 1
    end
    return string.sub(text, 1, cut) .. (readable(_G.CONTINUED) or "...")
end

-- Right-click: what Daylight UI's other player menus offer (Social's recent allies),
-- built with W.OpenMenu rather than the game's player menu.
local function social() return DUI.Social and DUI.Social.Data end

-- more: what else a page offers, { { key, words, fn }, ... }, at the end.
function Whispers.Menu(owner, e, name, more)
    if not name then return end
    local keys, values = {}, {}
    local function add(k, v) keys[#keys + 1] = k; values[k] = v end
    add("whisper", WHISPER or L["Whisper"])
    if canInvite(name) then add("invite", INVITE or L["Invite"]) end
    if ns.Order.KindOfGuid(e.guid) ~= "friend" then add("friend", L["Add friend"]) end
    add("ignore", IGNORE or L["Ignore"])
    local S = social()
    local report = S and S.WhisperReport and S.WhisperReport(e.guid, e.lineID)
    if report == "Chat" then add("report", REPORT_CHAT or L["Report chat"])
    elseif report then add("report", REPORT_IN_WORLD_PLAYER or L["Report player"]) end
    add("copy", COPY_CHARACTER_NAME or L["Copy character name"])
    local fns = {}
    for _, m in ipairs(more or {}) do add(m[1], m[2]); fns[m[1]] = m[3] end
    DUI.Widgets.OpenMenu(owner, keys, values, nil, function(k)
        local S = social()
        if k == "whisper" then data().Whisper(name)
        elseif k == "invite" then Whispers.Invite(name)
        elseif k == "friend" and S then S.AddFriend(name)
        elseif k == "ignore" and S then S.Ignore(name)
        elseif k == "report" and S then S.ReportWhisper(name, e.guid, e.lineID)
        elseif k == "copy" and S then S.CopyName(name)
        elseif fns[k] then fns[k]() end
    end, nil, { atCursor = true, whisper = { whisper = { name = name } } })
end

local function tip(owner, e, name)
    if not GameTooltip then return end
    local T = DUI.Tips
    GameTooltip:SetOwner(owner, ns.Rows.TipSide(owner))
    T.Clear()
    if secret(e.text) then
        -- The client's tooltip takes a secret text; Daylight UI's lines can't.
        local c = Style.INK.TEXT
        GameTooltip:SetText(e.text, c[1], c[2], c[3], 1, true)
    elseif type(e.text) == "string" then
        T.Text(Whispers.Cut(e.text))
    end
    if name then
        T.Gap()
        T.Hint(L["Right-click: more"])
    end
    T.Flush(GameTooltip)
    GameTooltip:Show()
end

-- The list

local function rowOf(s, e)
    local name = readable(e.name)
    local lead
    if name then lead = ns.Rows.Named(name, e.class)
    elseif type(e.name) == "nil" then lead = ""
    else lead = e.name end   -- secret: shown as it came
    local mark, markTip = markOf(e.guid)
    local level = plainNumber(e.level)
    local hidden = secret(e.name) or secret(e.text)
    return ns.Rows.Row(s, { kind = "whisper", height = ns.Rows.GROUP, id = e, entry = e, sep = true, secret = hidden or nil,
        lead = lead, color = Style.INK.VALUE, level = level and tostring(level) or nil, mark = mark, markTip = markTip,
        where = whereOf(name),
        sub = e.text, subColor = Style.INK.TEXT, age = ns.Rows.Age(GetTime() - e.at),
        actions = actionsOf(e, name),
        onEnter = function(b) tip(b, e, name) end,
        onMenu = function(b) Whispers.Menu(b, e, name) end })
end

-- ease: a whisper just came while the list shows, so its row lifts in and the others
-- glide down to make room.
function Whispers.Render(page, ease)
    page = page or Whispers.page
    if not (page and page:IsShown()) then return end
    local s = page.stack
    local spots = ease and s:Spots() or nil
    local scrolled = s:Scrolled()
    s:Begin()
    local n = #log
    if n > 0 then
        local sec = s:Section(L["This session"] .. "  " .. n,
            { action = { text = L["Clear"], onClick = function() Whispers.Clear() end } })
        -- One heading whatever the count, so a new whisper doesn't fade it in again.
        sec.stackKey = "section:whispers"
        for _, e in ipairs(log) do rowOf(s, e) end
    end
    page.pieces = s:End()
    if scrolled > 0 then s:ScrollTo(scrolled) end
    if spots then s:Ease(spots) end
    page.note:SetShown(n == 0)
end

function Whispers.Build(page)
    Whispers.page = page
    page.stack = Win.Parts.Stack(page, { top = Whispers.TOP })
    page.note = Style.Text(page, Style.SIZE.body, "CENTER")
    page.note:SetPoint("CENTER", page, "CENTER", 0, 0)
    Style.InkText(page.note, "LABEL")
    page.note:SetText(L["No whispers yet."])
    page.note:Hide()
    -- What Invite and Location can do changes with the group and with each lookup.
    for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED" }) do
        DUI.RegisterEvent(event, function()
            if page:IsVisible() then Whispers.Render(page) end
        end)
    end
    for _, name in ipairs({ "LfgLookup", "LfgRest" }) do
        DUI.On(name, function()
            if page:IsVisible() then Whispers.Render(page) end
        end)
    end
end

function Whispers.Fill(page)
    Whispers.Render(page)
end

function Whispers.Pieces(page)
    local out = {}
    for i, p in ipairs(page.pieces or {}) do
        if i > 10 then break end
        out[#out + 1] = p
        if p.isSection and p.action and p.action:IsShown() then out[#out + 1] = p.action end
    end
    return out
end
