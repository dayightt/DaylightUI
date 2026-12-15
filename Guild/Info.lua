-- The guild window's Info page: four tiles (online, members, your rank, members
-- at the top level), the message of the day, the guild information and the
-- guild log, as the game's Info page and its "View log" have them (GuildInfo.lua).
--
-- C_GuildInfo.GetMOTD and GetInfoText are restricted calls, so they're read only
-- inside a click and out of a fight: the Info tab's, or the "Show" link when the
-- window opened on this page by the guild key. Saving them (SetMOTD, SetInfoText) is refused to
-- addon code like SetNote, so Edit hands over to the game's own window.

local _, DUI = ...
local ns = DUI.Guild
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win
local Parts = Win.Parts

local Info = {}
ns.Info = Info

Info.TILE_GAP = 8
Info.TOP = 12

local function W() return DUI.Widgets end
local function call(t, name, ...)
    local fn = type(t) == "table" and t[name]
    if type(fn) == "function" then return fn(...) end
end
local function secret(v) return DUI.IsSecret(v) end

local state = {}

-- Texts written by players draw as plain letters: a stray | can't start a code.
local function plainText(s) return (s:gsub("|", "||")) end

-- Web addresses in the guild information and the message of the day are links: a click shows the address
-- selected to copy, since the game can't open a browser.
Info.LINK = "addon:DaylightUI:guildurl:"

-- An address with or without https: discord.gg/name counts, 1.5/2 and and/or don't.
local function isAddress(word)
    return word:find("^https?://%S") ~= nil or word:find("^www%.[%w%-]+%.%a") ~= nil
        or word:find("^[%w%-]+%.[%w%-%.]*%a%a+/%S") ~= nil
end

function Info.Linked(s)
    local accent = Parts.Hex({ Style.Accent() })
    return (s:gsub("%S+", function(word)
        if word:find("|", 1, true) then return plainText(word) end
        if not isAddress(word) then return nil end
        -- Punctuation after the address stays outside the link.
        local url, tail = word:match("^(.-)([%.,;:!%?%)%]]*)$")
        if url == "" then return nil end
        return accent .. "|H" .. Info.LINK .. url .. "|h[" .. url .. "]|h|r" .. tail
    end))
end

function Info.OnLink(link)
    if type(link) ~= "string" or link:sub(1, #Info.LINK) ~= Info.LINK then return end
    W().Ask({ key = "guildLink", text = L["Press Ctrl+C to copy the link, then paste it in your browser."],
        yes = CLOSE or L["Close"], no = false, input = { initial = link:sub(#Info.LINK + 1), locked = true } })
end

function Info.LinkTip(link)
    return link:sub(#Info.LINK + 1), L["Click to copy this address."]
end
local linkTip = Info.LinkTip

-- From a click or key handler only: the two restricted reads. In a fight the
-- game blocks them even from a click, so the last read stays until the next one.
function Info.Read()
    if DUI.Restricted() then return end
    ns.Data.ReadMotd()
    local G = type(C_GuildInfo) == "table" and C_GuildInfo or nil
    local text = G and type(G.GetInfoText) == "function" and type(IsInGuild) == "function" and IsInGuild() and G.GetInfoText()
    if type(text) == "string" and not secret(text) then state.info = text end
    state.read = true
end

-- ---------------------------------------------------------------------
-- The log
-- ---------------------------------------------------------------------

local LOG = {
    invite = function(a, b) return string.format(GUILDEVENT_TYPE_INVITE or L["%s invited %s to the guild."], a, b) end,
    join = function(a) return string.format(GUILDEVENT_TYPE_JOIN or L["%s has joined the guild."], a) end,
    promote = function(a, b, rank) return string.format(GUILDEVENT_TYPE_PROMOTE or L["%s promoted %s to %s."], a, b, rank) end,
    demote = function(a, b, rank) return string.format(GUILDEVENT_TYPE_DEMOTE or L["%s demoted %s to %s."], a, b, rank) end,
    remove = function(a, b) return string.format(GUILDEVENT_TYPE_REMOVE or L["%s removed %s from the guild."], a, b) end,
    quit = function(a) return string.format(GUILDEVENT_TYPE_QUIT or L["%s has quit the guild."], a) end,
}

-- A name in its class color when the roster knows it.
local function colored(name)
    for _, r in ipairs(ns.Data.Members()) do
        if r.name == name and r.class then
            local cr, cg, cb = Style.ClassTextColor(r.class)
            return Parts.Hex({ cr, cg, cb }) .. name .. "|r"
        end
    end
    return name
end

-- Newest first, as the game's log reads (it walks from the last entry back).
function Info.Log()
    local out = {}
    if ns.Data.Locked() then return out end
    local n = call(_G, "GetNumGuildEvents")
    if type(n) ~= "number" or secret(n) then return out end
    for i = n, 1, -1 do
        local kind, a, b, rank, y, mo, d, h = GetGuildEventInfo(i)
        local say = type(kind) == "string" and not secret(kind) and LOG[kind]
        if say then
            local function name(v) return type(v) == "string" and not secret(v) and colored(v) or (UNKNOWN or L["Unknown"]) end
            local r = type(rank) == "string" and not secret(rank) and rank or ""
            local ago = ns.Roster.Ago({ since = { y or 0, mo or 0, d or 0, h or 0 } })
            out[#out + 1] = say(name(a), name(b), r) .. Parts.Hex(Style.INK.LABEL)
                .. string.format(GUILD_BANK_LOG_TIME or L[" ( %s ago )"], ago) .. "|r"
        end
    end
    return out
end

-- ---------------------------------------------------------------------
-- The page
-- ---------------------------------------------------------------------

local function makeTiles(parent)
    local b = CreateFrame("Frame", nil, parent)
    b.tiles = {}
    for i = 1, 4 do b.tiles[i] = W().Tile(b) end
    return b
end

local function layTiles(b)
    local w = b:GetWidth()
    if type(w) ~= "number" or w <= 0 then w = ns.Window.W - 2 * Parts.EDGE end
    local each = math.floor((w - 3 * Info.TILE_GAP) / 4)
    for i, t in ipairs(b.tiles) do
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", b, "TOPLEFT", (i - 1) * (each + Info.TILE_GAP), 0)
        t:SetWidth(each)
    end
end

local function makeShow(parent)
    local b = CreateFrame("Frame", nil, parent)
    b.link = W().Link(b, Style.SIZE.small)
    b.link:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.link:SetScript("OnClick", function()
        Info.Read()
        Info.Render(true)
    end)
    return b
end

-- Edit on a section: the game's window, through the hand-over.
local function edit(section, allowed)
    local link = section.action
    if allowed then
        ns.Window.Handing(link, ns.Clubs.LendOn(ns.Data.ClubId()),
            function(row) DUI.Widgets.Tooltip(row, EDIT or L["Edit"], L["Opens the game's own guild window, to edit it there."]) end,
            function() DUI.Widgets.HideTooltip() end)
    else
        ns.Window.Handing(link, nil)
    end
end

function Info.Render(keep)
    local page = Info.page
    if not page then return end
    local s = page.stack
    local at = keep and s:Scrolled() or 0
    s:Begin()
    local rights = ns.Data.Rights()
    if not ns.Data.Club() then
        s:Text(L["You're not in a guild."], { color = Style.INK.LABEL })
        s:End()
        return
    end

    local online, all = ns.Window.Counts()
    local top, cap = 0, call(_G, "GetMaxPlayerLevel") or 60
    for _, r in ipairs(ns.Data.Members()) do if r.level == cap then top = top + 1 end end
    local rank = type(GetGuildInfo) == "function" and select(2, GetGuildInfo("player")) or nil
    if secret(rank) or type(rank) ~= "string" then rank = "" end
    local tiles = s:Piece("tiles", makeTiles, W().TILE_H, 0, "tiles")
    layTiles(tiles)
    local pop = { Style.Pop() }
    tiles.tiles[1].Set(tostring(online), L["Online"], pop)
    tiles.tiles[2].Set(tostring(all), L["Members"], pop)
    tiles.tiles[3].Set(rank, RANK or L["Rank"])
    tiles.tiles[4].Set(tostring(top), string.format(L["Level %d"], cap), pop)

    local motd = ns.Data.Motd()
    local sec = s:Section(GUILD_MOTD_LABEL2 or L["Message of the day"],
        { action = rights.motd and { text = EDIT or L["Edit"] } or nil })
    edit(sec, rights.motd)
    if motd and motd ~= "" then
        s:Text(Info.Linked(motd), { color = Style.INK.TEXT, size = Style.SIZE.body,
            onLink = Info.OnLink, linkTip = linkTip })
    elseif state.read or motd then
        s:Text(L["No message of the day."], { color = Style.INK.LABEL, size = Style.SIZE.body })
    end

    sec = s:Section(GUILD_INFORMATION or L["Guild information"],
        { action = rights.info and { text = EDIT or L["Edit"] } or nil })
    edit(sec, rights.info)
    page.show = nil
    if state.info and state.info ~= "" then
        s:Text(Info.Linked(state.info), { color = Style.INK.TEXT, size = Style.SIZE.body,
            onLink = Info.OnLink, linkTip = linkTip })
    elseif state.read then
        s:Text(L["No guild information."], { color = Style.INK.LABEL, size = Style.SIZE.body })
    else
        local b = s:Piece("show", makeShow, 20, nil, "show")
        b.link.SetLabel(L["Show the guild information"])
        page.show = b.link
    end

    s:Section(L["Guild log"])
    local log = Info.Log()
    if #log == 0 then
        s:Text(ns.Data.Locked() and L["The log shows again once chat is no longer locked down."] or L["No entries yet."],
            { color = Style.INK.LABEL, size = Style.SIZE.body })
    end
    for _, line in ipairs(log) do s:Text(line, { color = Style.INK.TEXT, size = Style.SIZE.body, gap = 4 }) end
    s:End()
    if keep then s:ScrollTo(at) end
end

-- The tab clicked: the texts can be read now, and the log is asked for.
function Info.Clicked()
    Info.Read()
    Info.Render(true)
end

function Info.Fill()
    if IsInGuild and IsInGuild() then call(_G, "QueryGuildEventLog") end
    Info.Render(false)
end

function Info.Build(page)
    Info.page = page
    page.stack = Parts.Stack(page, { top = Info.TOP })
    local soon = DUI.Soon(function() if page:IsVisible() then Info.Render(true) end end)
    DUI.RegisterEvent("GUILD_EVENT_LOG_UPDATE", soon)
    DUI.On("GuildMotd", soon)
    return page
end

function Info.Pieces(page) return { page.stack and page.stack.scroll } end
