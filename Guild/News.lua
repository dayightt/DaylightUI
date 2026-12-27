-- The guild window's News page, as the game's (GuildNews.lua, GuildUtil.lua): the
-- impeach row when the guild master has been away too long, the message of the
-- day, then the guild's news under day heads, with the game's filters in a menu.
-- An item row's hover is the item's tooltip (Shift compares), Shift-click links
-- it and Ctrl tries it on; a right-click offers View achievement or Link item,
-- and Make or Remove sticky for those who may edit the MOTD.
--
-- Guild calendar events aren't listed: Forever has them switched off
-- (C_GuildInfo.AreGuildEventsEnabled).

local _, DUI = ...
local ns = DUI.Guild
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win
local Parts = Win.Parts

local News = {}
ns.News = News

News.ROW = 28
News.DAY = 24
News.TOP = 12
News.MARK = 16
News.GAP = 8

local function W() return DUI.Widgets end
local function call(t, name, ...)
    local fn = type(t) == "table" and t[name]
    if type(fn) == "function" then return fn(...) end
end

-- The game's news types (GuildUtil.lua).
local T = { GUILD_ACHIEVEMENT = 0, PLAYER_ACHIEVEMENT = 1, DUNGEON_ENCOUNTER = 2, ITEM_LOOTED = 3, ITEM_CRAFTED = 4,
    ITEM_PURCHASED = 5, GUILD_LEVEL = 6, GUILD_CREATE = 7, LEGENDARY_LOOTED = 8 }
News.TYPES = T

local function isLoot(kind)
    return kind == T.ITEM_LOOTED or kind == T.ITEM_CRAFTED or kind == T.ITEM_PURCHASED or kind == T.LEGENDARY_LOOTED
end
-- An achievement's name in the game's own achievement color.
local function achColor() return ACHIEVEMENT_COLOR_CODE or Parts.Hex(Style.INK.VALUE) end
local function isAchievement(kind) return kind == T.PLAYER_ACHIEVEMENT or kind == T.GUILD_ACHIEVEMENT end

-- The game's filter checkboxes, by id (GuildNews.xml), and when it hides each.
News.FILTERS = {
    { id = 1, shown = function() return call(C_AchievementInfo, "AreGuildAchievementsEnabled") == true end },
    { id = 2, shown = function() return call(_G, "CanShowAchievementUI") == true end },
    { id = 3, shown = function() return call(C_GuildInfo, "IsEncounterGuildNewsEnabled") == true end },
    { id = 4 }, { id = 5 }, { id = 6 }, { id = 9 },
}
local FILTER_WORDS = { [1] = L["Guild achievements"], [2] = L["Achievements"], [3] = L["Boss kills"], [4] = L["Epic loot"],
    [5] = L["Epic purchases"], [6] = L["Epic crafts"], [9] = L["Legendary loot"] }

-- ---------------------------------------------------------------------
-- Rows
-- ---------------------------------------------------------------------

-- One news line in the game's words (GuildNewsButton_SetNews).
function News.Text(n)
    local who, what = n.whoText or UNKNOWN or L["Unknown"], nil
    local kind = n.newsType
    if n.whatText then
        if isLoot(kind) then
            what = n.whatText
        elseif kind == T.PLAYER_ACHIEVEMENT then
            what = achColor() .. "[" .. n.whatText .. "]|r"
        elseif kind == T.GUILD_ACHIEVEMENT then
            who = achColor() .. "[" .. n.whatText .. "]|r"
        elseif kind == T.DUNGEON_ENCOUNTER then
            what = string.format(GUILD_NEWS_DUNGEON_ENCOUNTER_NORMAL or "%s", n.whatText)
        end
    elseif kind ~= T.GUILD_CREATE then
        what = UNKNOWN or L["Unknown"]
    end
    local fmt = _G["GUILD_NEWS_FORMAT" .. tostring(kind)]
    if type(fmt) ~= "string" then
        fmt = ({ [T.GUILD_ACHIEVEMENT] = L["Guild earned %s"], [T.PLAYER_ACHIEVEMENT] = L["%s earned %s"],
            [T.DUNGEON_ENCOUNTER] = L["%s defeated %s"], [T.ITEM_LOOTED] = L["%s looted %s"],
            [T.ITEM_CRAFTED] = L["%s crafted %s"], [T.ITEM_PURCHASED] = L["%s purchased %s"],
            [T.GUILD_CREATE] = L["%s created the guild"], [T.LEGENDARY_LOOTED] = L["%s looted %s"] })[kind] or "%s %s"
    end
    return string.format(fmt, who, what or "")
end

local function dayText(n)
    local names = type(CALENDAR_WEEKDAY_NAMES) == "table" and CALENDAR_WEEKDAY_NAMES or nil
    local wd = names and names[(n.weekday or 0) + 1] or ""
    return string.format(GUILD_NEWS_DATE or "%s %d/%d", wd, (n.day or 0) + 1, (n.month or 0) + 1)
end

function News.Rows()
    local out = {}
    local motd = ns.Data.Motd()
    if motd and motd ~= "" then
        out[#out + 1] = { kind = "motd", text = string.format(GUILD_NEWS_MOTD or L["Message of the day: %s"], (motd:gsub("|", "||"))) }
    end
    local count = call(_G, "GetNumGuildNews")
    if type(count) ~= "number" or DUI.IsSecret(count) then return out end
    for i = 1, count do
        local n = call(C_GuildInfo, "GetGuildNewsInfo", i)
        if type(n) == "table" then
            if n.isHeader then
                out[#out + 1] = { kind = "day", text = dayText(n) }
            else
                out[#out + 1] = { kind = "news", text = News.Text(n), info = n, index = i,
                    link = isLoot(n.newsType) and n.whatText or nil }
            end
        end
    end
    return out
end

local function makeNews(b)
    b.mark = b:CreateTexture(nil, "ARTWORK")
    b.mark:SetPoint("LEFT", b, "LEFT", Parts.EDGE / 2, 0)
    b.text = Style.Text(b, Style.SIZE.body, "LEFT")
    b.text:SetPoint("LEFT", b, "LEFT", Parts.EDGE / 2 + News.MARK + News.GAP, 0)
    b.text:SetPoint("RIGHT", b, "RIGHT", -Parts.EDGE / 2, 0)
    b.text:SetWordWrap(false)
end

local function fillNews(b, d)
    b.text:SetText(d.text)
    Style.InkText(b.text, "TEXT")
    local sticky = d.info and d.info.isSticky
    if d.kind == "motd" or sticky then
        -- The pin of a row that stays on top (the MOTD, a sticky news line).
        b.mark:SetTexture(DUI.MEDIA .. "shape-circle.png")
        b.mark:SetSize(7, 7)
        Style.PaintAccent(b.mark, 1)
    else
        b.mark:SetTexture(Parts.WHITE)
        b.mark:SetSize(6, 1)
        DUI.Palette.Paint(b.mark, "SetVertexColor", Style.INK.OFF, 1)
    end
end

local function makeDay(b)
    b.text = Style.Text(b, Style.SIZE.small, "LEFT")
    b.text:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 4)
    b.line = b:CreateTexture(nil, "ARTWORK")
    b.line:SetTexture(Parts.WHITE)
    b.line:SetVertexColor(1, 1, 1, 0.06)
    b.line:SetHeight(1)
    b.line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
end

local function fillDay(b, d)
    b.text:SetText(Style.Upper(d.text))
    Style.InkText(b.text, "pop")
end

-- ---------------------------------------------------------------------
-- Hover and right-click
-- ---------------------------------------------------------------------

-- The row's tooltip, as the game's (CommunitiesGuildNewsButton_OnEnter). Returns
-- an item link, which the list's hover compares with on Shift.
function News.Tip(owner, d)
    local tip = GameTooltip
    local n = d.info
    -- The link comes back even with no tooltip to draw on: Shift compares with it.
    if n and isLoot(n.newsType) and n.whatText then
        if tip then
            tip:SetOwner(owner, "ANCHOR_RIGHT")
            tip:SetHyperlink(n.whatText)
        end
        return n.whatText
    end
    if not tip then return end
    if d.kind == "motd" then
        if owner.text and owner.text.IsTruncated and owner.text:IsTruncated() then
            tip:SetOwner(owner, "ANCHOR_RIGHT")
            tip:SetText(GUILD_MOTD_LABEL or L["Message of the day"])
            tip:AddLine(ns.Data.Motd() or "", 1, 1, 1, true)
            tip:Show()
        end
        return
    end
    if not n then return end
    if isAchievement(n.newsType) and type(GetAchievementInfo) == "function" then
        local _, name, _, _, _, _, _, about = GetAchievementInfo(n.newsDataID)
        if not name then return end
        tip:SetOwner(owner, "ANCHOR_RIGHT")
        tip:SetText(achColor() .. name .. "|r")
        if about then tip:AddLine(about, 1, 1, 1, true) end
        local left
        local first = true
        for i = 1, call(_G, "GetAchievementNumCriteria", n.newsDataID) or 0 do
            local words, _, _, _, _, _, flags = GetAchievementCriteriaInfo(n.newsDataID, i)
            local bar = EVALUATION_TREE_FLAG_PROGRESS_BAR or 1
            if type(flags) ~= "number" or bit.band(flags, bar) ~= bar then
                if left then
                    if first then tip:AddLine(" "); first = false end
                    tip:AddDoubleLine(left, words, 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
                    left = nil
                else
                    left = words
                end
            end
        end
        if left then
            if first then tip:AddLine(" ") end
            tip:AddLine(left, 0.8, 0.8, 0.8)
        end
        tip:Show()
    elseif n.newsType == T.DUNGEON_ENCOUNTER and n.whatText then
        tip:SetOwner(owner, "ANCHOR_RIGHT")
        tip:SetText(n.whatText)
        local zone = type(n.data) == "table" and n.data[1] and call(_G, "GetRealZoneText", n.data[1])
        if zone then tip:AddLine(zone, 1, 1, 1) end
        tip:Show()
    end
end

-- The game's news menu (CommunitiesGuildNewsButton_OnClick, right button).
function News.HasMenu(d)
    local n = d and d.info
    if not n then return false end
    local kind = n.newsType
    return call(_G, "CanEditMOTD") == true
        or not (kind == T.DUNGEON_ENCOUNTER or kind == T.GUILD_LEVEL or kind == T.GUILD_CREATE)
end

function News.Menu(owner, d)
    if not News.HasMenu(d) then return end
    local n = d.info
    local kind = n.newsType
    local canEdit = call(_G, "CanEditMOTD") == true
    local keys, values, titles, hints = {}, {}, {}, {}
    local function add(k, v) keys[#keys + 1] = k; values[k] = v end
    add("title", kind == T.GUILD_CREATE and (GUILD_CREATION or L["Guild created"]) or n.whatText or "")
    titles.title = true
    if isAchievement(kind) then
        add("achievement", GUILD_NEWS_VIEW_ACHIEVEMENT or L["View achievement"])
        -- Opening the achievements window loads the game's own addon; from
        -- Daylight UI's code it would load tainted, so it opens only once the
        -- player has opened it themselves. Daylight UI's own window needs none of it.
        if not (DUI.IS_RETAIL and DUI.CanShowAchievement()) and not (_G.AchievementFrame and type(ShowAchievementFrameForAchievement) == "function") then
            hints.achievement = true
            values.achievement = L["Open the achievements window once to view it from here."]
        end
    elseif isLoot(kind) and n.whatText then
        add("link", L["Link item"])
    end
    if canEdit then
        if n.isSticky then add("unsticky", GUILD_NEWS_REMOVE_STICKY or L["Remove sticky"])
        else add("sticky", GUILD_NEWS_MAKE_STICKY or L["Make sticky"]) end
    end
    W().OpenMenu(owner, keys, values, nil, function(k)
        if k == "achievement" then
            if DUI.IS_RETAIL then DUI.ShowAchievement(n.newsDataID) else ShowAchievementFrameForAchievement(n.newsDataID) end
        elseif k == "link" then DUI.InsertLink(n.whatText)
        elseif k == "sticky" then call(_G, "GuildNewsSetSticky", d.index, 1)
        elseif k == "unsticky" then call(_G, "GuildNewsSetSticky", d.index, 0) end
    end, nil, { atCursor = true, titles = titles, hints = hints })
end

-- ---------------------------------------------------------------------
-- Filters and the impeach row
-- ---------------------------------------------------------------------

-- The game reads each filter for truth only, and an off one comes back nil.
local function filterOn(id)
    local on = { call(_G, "GetGuildNewsFilters") }
    return on[id] and true or false
end

local function shownFilters()
    local keys, values = {}, {}
    for _, f in ipairs(News.FILTERS) do
        if not f.shown or f.shown() then
            keys[#keys + 1] = f.id
            values[f.id] = _G["GUILD_NEWS_FILTER" .. f.id] or FILTER_WORDS[f.id]
        end
    end
    return keys, values
end

-- The game's filter window, as a menu of switches: ticking one asks the server,
-- and its news update repaints the ticks and the list.
function News.Filters(owner)
    local keys, values = shownFilters()
    W().OpenMenu(owner, keys, values, nil, function(id)
        call(_G, "SetGuildNewsFilter", id, filterOn(id) and 0 or 1)
    end, nil, { keepOpen = true, checked = filterOn })
end

function News.Impeach()
    W().Ask({ text = GUILD_IMPEACH_POPUP_TEXT or L["Replace the guild master? They haven't been online for a long time."],
        yes = ACCEPT or L["Accept"], no = CANCEL or L["Cancel"],
        onYes = function() call(_G, "ReplaceGuildMaster") end })
end

-- ---------------------------------------------------------------------
-- The page
-- ---------------------------------------------------------------------

function News.Render(keep)
    local page = News.page
    if not page then return end
    local impeach = call(_G, "CanReplaceGuildMaster") == true
    page.impeach:SetShown(impeach)
    page.table.opts.top = News.TOP + W().CHIP_HEIGHT + News.GAP + (impeach and (page.impeach:GetHeight() + News.GAP) or 0)
        - W().COLUMN_H
    page.table:Place(0, 12)
    local rows = News.Rows()
    page.table:SetRows(rows, keep)
    page.empty:SetShown(#rows == 0)
end

-- Asked for when the page opens, as the game's does on show.
function News.Fill()
    if IsInGuild and IsInGuild() then
        call(_G, "QueryGuildNews")
        call(_G, "GuildNewsSort", 0)
    end
    News.Render(false)
end

-- The tab clicked: the MOTD row can be read now.
function News.Clicked()
    ns.Data.ReadMotd()
    News.Render(true)
end

function News.Build(page)
    News.page = page
    page.filterRow = CreateFrame("Frame", nil, page)
    page.filterRow:SetPoint("TOPLEFT", page, "TOPLEFT", Parts.EDGE, -News.TOP)
    page.filterRow:SetPoint("TOPRIGHT", page, "TOPRIGHT", -Parts.EDGE, -News.TOP)
    page.filterRow:SetHeight(W().CHIP_HEIGHT)
    page.filterButton = W().MenuButton(page.filterRow, FILTER or L["Filter"], W().CHIP_HEIGHT)
    page.filterButton:SetPoint("RIGHT", page.filterRow, "RIGHT", 0, 0)
    page.filterButton:SetScript("OnClick", function(self) News.Filters(self) end)

    page.impeach = W().Link(page, Style.SIZE.body)
    page.impeach:SetPoint("TOPLEFT", page.filterRow, "BOTTOMLEFT", 0, -News.GAP)
    page.impeach.SetLabel(GUILD_IMPEACH_BUTTON_TEXT or L["The guild master has been away a long time. Replace them?"])
    page.impeach:SetScript("OnClick", News.Impeach)
    page.impeach:Hide()

    page.table = Parts.Table(page, {
        head = {}, top = News.TOP + W().CHIP_HEIGHT + News.GAP - W().COLUMN_H,
        rowHeight = { news = News.ROW, motd = News.ROW, day = News.DAY },
        make = { news = makeNews, motd = makeNews, day = makeDay },
        fill = { news = fillNews, motd = fillNews, day = fillDay },
        link = function(d) return d.link end,
        onEnter = function(b, d) return News.Tip(b, d) end,
        onLeave = function(b) if GameTooltip and GameTooltip:IsOwned(b) then GameTooltip:Hide() end end,
        onClick = function(b, d, _, button) if button == "RightButton" then News.Menu(b, d) end end,
        padMore = function(d) if News.HasMenu(d) then return function(b) News.Menu(b, d) end end end,
    })
    page.table.head:Hide()
    page.empty = Style.Text(page, Style.SIZE.body, "CENTER")
    Style.InkText(page.empty, "LABEL")
    page.empty:SetPoint("CENTER", page.table.view, "CENTER", 0, 0)
    page.empty:SetText(GUILD_NO_GUILD_NEWS or L["No news yet."])
    page.empty:Hide()

    local soon = DUI.Soon(function() if page:IsVisible() then News.Render(true) end end)
    DUI.RegisterEvent("GUILD_NEWS_UPDATE", soon)
    DUI.On("GuildMotd", soon)
    return page
end

function News.Pieces(page) return { page.filterRow, page.table and page.table.view } end
