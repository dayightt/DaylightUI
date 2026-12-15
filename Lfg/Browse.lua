-- Find a group: category buttons and an activity button with Refresh on top, then the
-- last search's listings, person first (Rows.Row), friends and guild members before
-- the rest (Order.Sort). The player's own first, then groups and solo players
-- (reversed while in a group). Each row ends in one button: Ask to Join on a group,
-- Invite on a player listed alone. Hovering a listing shows the whole party in
-- a tooltip. Clicking picks it and opens a detail card beside the list (Social's,
-- DUI.Social.Detail: the leader, the activity, the note, the members and open spots,
-- Whisper and Invite); click again to close it. Right-click gives Whisper / Invite at
-- the cursor.
--
-- C_LFGList.Search is allowed from addon code. Results come from the client's single
-- list (GetFilteredSearchResults), so a search the game makes itself (after listing)
-- fills this one too.

local _, DUI = ...
DUI.Lfg = DUI.Lfg or {}
local ns = DUI.Lfg
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win

local Browse = {}
ns.Browse = Browse

Browse.EDGE = 16
Browse.CHIPS_Y = 10
Browse.TOOLS_Y = 42
Browse.TOP = 76
Browse.SEEK = 0.8        -- s for the searching bar to fill, repeated
Browse.SEEK_W = 140
Browse.SPLIT_W = 800      -- list width from which groups and solo players sit side by side
Browse.WAIT = 3          -- s to wait for the game's own search first
Browse.TIMEOUT = 15      -- s before a search with no answer counts as failed (LFG Forever's wait)
Browse.EVENTS = { "LFG_LIST_SEARCH_RESULTS_RECEIVED", "LFG_LIST_SEARCH_FAILED", "LFG_LIST_SEARCH_RESULT_UPDATED",
    "LFG_LIST_AVAILABILITY_UPDATE", "GROUP_ROSTER_UPDATE", "LFG_LIST_ACTIVE_ENTRY_UPDATE", "ADDON_RESTRICTION_STATE_CHANGED" }

-- The card's Activity word: the game's own where it has it.
function Browse.ActWord() return _G.LFG_LIST_ACTIVITY or L["Activity"] end

local function W() return DUI.Widgets end
local function Data() return ns.Data end
local function Card() return DUI.Social.Detail end

-- Searching

-- The last search's listings. In a boss fight the client hides every listing
-- (Browse.hidden): the list then says so instead of showing nothing.
function Browse.Read()
    local list, hidden = Data().Results()
    Browse.hidden = hidden == true
    Browse.sortedBy = Browse.SortKey()
    return list
end

-- What the order depends on among the settings: a change sorts the shown list again
-- without a new search.
function Browse.SortKey() return tostring(ns.Setting("soloSort")) .. "|" .. tostring(ns.Setting("marks")) end

-- Category to show: the selected one, else the listing's, else the first.
function Browse.PickCategory()
    local cats = Data().Categories()
    for _, c in ipairs(cats) do if c.id == Browse.cat then return c.id end end
    local e = Data().Entry()
    local a = e and Data().Activity(e.activityIDs[1])
    if a then
        for _, c in ipairs(cats) do if c.id == a.categoryID then return c.id end end
    end
    return cats[1] and cats[1].id or nil
end

-- Like LFGBrowse_DoSearch: the ticked activities, else every activity in the category
-- at the player's level. only: the activities to ask for while nothing is ticked (your
-- listing's); ticked ones always win, as LFG Forever's Search sends them. Picking an
-- activity only narrows what's shown (Browse.Render) and never searches again,
-- because the game blocked a search from the menu's click.
local function sentWas(acts)
    Browse.sent = {}
    for _, id in ipairs(acts or {}) do Browse.sent[id] = true end
end

function Browse.Search(only)
    Browse.Restore()
    local cat = Browse.PickCategory()
    if cat ~= Browse.cat then Browse.acts = {} end
    Browse.cat = cat
    if not cat then return Browse.Render() end
    if #Browse.acts > 0 then only = nil end
    local acts = only or (#Browse.acts > 0 and { unpack(Browse.acts) }) or Data().Filtered(cat)
    sentWas(acts)
    Browse.searching, Browse.failed, Browse.open = true, false, nil
    Browse.searched, Browse.ours, Browse.narrow, Browse.stale = true, true, only, nil
    -- No answer at all (the server dropped it): failed after Browse.TIMEOUT, so the
    -- searching bar never runs for good. A late answer is still drawn.
    Browse.waitFor = (Browse.waitFor or 0) + 1
    local mine = Browse.waitFor
    C_Timer.After(Browse.TIMEOUT, function()
        if Browse.waitFor == mine and Browse.searching then Browse.Received(true) end
    end)
    Browse.languages = ns.Filters.LanguageArg()
    Data().Ask("Search", cat, 0, 0, Browse.languages, false, nil, acts)
    Browse.Render()
end

-- The languages picked changed. The server answers only the languages it's asked
-- for, so what's shown is out of date: Refresh lights, as for a level change.
function Browse.LanguagesChanged()
    if not Browse.page then return end
    if Browse.searched then
        Browse.stale = true
        Browse.PaintChips()
    end
end

-- Refresh repeats what's shown (the ticked activities, else only the listing's while
-- narrowed to them); Show all searches the whole category. Two buttons, never one that
-- changes meaning.
function Browse.Refresh() Browse.Search(Browse.narrow) end
function Browse.ShowAll() Browse.Search() end

-- Activities the game searched (the listing's) as plain ids; nil = none.
local function plainIDs(list)
    if type(list) ~= "table" then return nil end
    local out = {}
    for _, id in ipairs(list) do
        local v = Data().Plain(id)
        if type(v) == "number" then out[#out + 1] = v end
    end
    return #out > 0 and out or nil
end

-- The game searched for a new listing on its own (its code is untainted; an addon
-- search needs a click or key). Show that category and wait for the results, giving up
-- after Browse.WAIT s. The game only searches those activities
-- (LFGParentFrame_SearchActiveEntry), so Browse.narrow keeps them: the activity button
-- names them and Refresh becomes Show all, since otherwise only a few groups show up.
function Browse.Listed(acts)
    local e = Data().Entry()
    Browse.narrow = plainIDs(acts) or plainIDs(e and e.activityIDs)
    local a = Data().Activity(Browse.narrow and Browse.narrow[1])
    if a then Browse.cat = a.categoryID end
    Browse.acts, Browse.open = {}, nil
    Browse.Remember()
    sentWas(Browse.narrow)
    Browse.searching, Browse.failed, Browse.searched = true, false, true
    Browse.waitFor = (Browse.waitFor or 0) + 1
    local mine = Browse.waitFor
    C_Timer.After(Browse.WAIT, function()
        if Browse.waitFor == mine and Browse.searching then
            Browse.searching = false
            Browse.results = Browse.Read()
            Browse.fresh = true
            Browse.Render(nil, true)
        end
    end)
    Browse.Render()
end

function Browse.Received(failed)
    Browse.searching = false
    Browse.failed = failed == true
    Browse.waitFor = (Browse.waitFor or 0) + 1
    -- Closed while the game's finder searched: read when it opens (Browse.Fill).
    if not (Browse.page and Browse.page:IsVisible()) then return end
    if failed then Browse.results, Browse.hidden = {}, false else Browse.results = Browse.Read() end
    if Browse.open then
        local still = false
        for _, r in ipairs(Browse.results) do if r.id == Browse.open then still = true end end
        if not still then Browse.open = nil end
    end
    Browse.fresh = true   -- new results: rows lift in one after another
    Browse.Render(nil, true)
end

-- A listing changed (LFG_LIST_SEARCH_RESULT_UPDATED, often many at once; the player's
-- own via LFG_LIST_ACTIVE_ENTRY_UPDATE): re-read next frame, only while shown.
function Browse.Soon()
    local page = Browse.page
    if not (page and page:IsVisible()) or Browse.pending or Browse.searching then return end
    Browse.pending = true
    C_Timer.After(0, function()
        Browse.pending = nil
        if not page:IsVisible() or Browse.searching then return end
        Browse.results = Browse.Read()
        Browse.Render(nil, true)
    end)
end

-- Chat lockdown (a boss fight): the client tells us just before it hides the
-- listings, so the rows go at once, before they read secret. Once it ends, the
-- results the client already holds are read again: never a new search, which the
-- game only allows from a click (C_LFGList.Search has restrictions).
function Browse.Lockdown(kind, state)
    local R, S = Enum and Enum.AddOnRestrictionType, Enum and Enum.AddOnRestrictionState
    kind, state = Data().Plain(kind), Data().Plain(state)
    if not (R and S and kind == R.Chat) then return end
    if state == S.Inactive then return Browse.Soon() end
    if Browse.searching or #(Browse.results or {}) == 0 then return end
    Browse.hidden, Browse.results, Browse.open = true, {}, nil
    local page = Browse.page
    if page and page:IsVisible() then Browse.Render(nil, true) end
end

-- Chips: categories, activity, Refresh

-- Page width (the target width while the window is resizing).
function Browse.Width(page)
    return page.stack:Width() + 2 * Win.Parts.EDGE
end

-- Category buttons wrap to another row when out of room (long French names), like List
-- yourself. The activity row and list sit under however many rows that takes.
local function layoutChips(page)
    local W_ = W()
    local x, y = Browse.EDGE, Browse.CHIPS_Y
    local right = Browse.Width(page) - Browse.EDGE
    for _, b in ipairs(page.chips) do
        if b:IsShown() then
            b.FitWidth(0)
            local w = b:GetWidth()
            if x > Browse.EDGE and x + w > right then
                x, y = Browse.EDGE, y + W_.CHIP_HEIGHT + W_.CHIP_GAP
            end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", page, "TOPLEFT", x, -y)
            x = x + w + W_.CHIP_GAP
        end
    end
    local down = y - Browse.CHIPS_Y
    Browse.down = down
    page.act:ClearAllPoints()
    page.act:SetPoint("TOPLEFT", page, "TOPLEFT", Browse.EDGE, -(Browse.TOOLS_Y + down))
    page.refresh:ClearAllPoints()
    page.refresh:SetPoint("TOPRIGHT", page, "TOPRIGHT", -Browse.EDGE - (Browse.room or 0), -(Browse.TOOLS_Y + down))
    page.stack.scroll:SetPoint("TOPLEFT", page, "TOPLEFT", Win.Parts.EDGE, -(Browse.TOP + down))
end

-- The funnel before the Filters button's words, in the accent while a filter narrows.
function Browse.FilterIcon(lit)
    local c = lit and { Style.Accent() } or Style.INK.LABEL
    local function byte(v) return math.floor((v or 0) * 255 + 0.5) end
    return string.format("|T%sui-filter.png:14:14:0:0:32:32:0:32:0:32:%d:%d:%d|t ", DUI.MEDIA, byte(c[1]), byte(c[2]), byte(c[3]))
end

function Browse.PaintChips(page)
    page = page or Browse.page
    local cats = Data().Categories()
    for i, c in ipairs(cats) do
        local b = page.chips[i]
        if not b then
            b = W().Button(page, "", W().CHIP_HEIGHT)
            b:SetScript("OnClick", function(self) Browse.PickCat(self.cat) end)
            page.chips[i] = b
        end
        b.cat = c.id
        b.text:SetText(c.name)
        b.SetActive(c.id == Browse.cat)
        b:Show()
    end
    for i = #cats + 1, #page.chips do page.chips[i]:Hide() end
    layoutChips(page)
    local ticked = Browse.acts
    local narrow = #ticked == 0 and Browse.narrow
    local name
    if #ticked == 1 then name = Data().ActivityName(ticked[1])
    elseif #ticked > 1 then name = string.format(L["%d activities"], #ticked) end
    if narrow then
        name = #narrow == 1 and Data().ActivityName(narrow[1]) or string.format(L["%d activities"], #narrow)
    end
    page.act.text:SetText(name or L["All activities"])
    page.act.FitWidth(0)
    page.act.SetActive(name ~= nil)
    page.act:SetShown(Browse.cat ~= nil)
    local showAll = (narrow and Browse.cat) and true or false
    DUI.Motion.AlphaTo(page.all, showAll and 1 or 0, DUI.Motion.FAST, true)
    -- Filters, after the activity (and Show all while it shows): "Filters 2" and lit
    -- while any filter narrows the list.
    local n = ns.Filters.Count()
    page.filters.text:SetText(Browse.FilterIcon(n > 0) .. (n > 0 and string.format(L["Filters %d"], n) or L["Filters"]))
    page.filters.FitWidth(0)
    page.filters.SetActive(n > 0)
    page.filters:ClearAllPoints()
    page.filters:SetPoint("LEFT", showAll and page.all or page.act, "RIGHT", W().CHIP_GAP, 0)
    page.all.SetOff(Browse.searching == true)
    page.refresh.SetOff(Browse.searching == true or Browse.cat == nil)
    page.refresh.SetActive(Browse.stale == true)   -- the level filter changed since the search: searching again shows the change
end

-- Category chip: search that category (clicking the lit one refreshes). A new
-- category starts with nothing ticked, as the game's.
function Browse.PickCat(id)
    if id ~= Browse.cat then Browse.acts = {} end
    Browse.cat = id
    Browse.Remember()
    Browse.Search()
end

-- Ticked activities (Browse.acts, in tick order) narrow the list at once; the next
-- search (a click on Refresh or a category) asks for only them. Never a search from
-- the menu's click itself: the game blocked one there.
Browse.acts = {}

function Browse.Ticked(id) return tContains(Browse.acts, id) end

local function untick(id)
    for i = #Browse.acts, 1, -1 do
        if Browse.acts[i] == id then table.remove(Browse.acts, i) end
    end
end

local function ticksChanged()
    Browse.open = nil
    -- A ticked activity the last search didn't ask for: Refresh shows its groups.
    if Browse.searched and Browse.sent then
        for _, id in ipairs(Browse.acts) do
            if not Browse.sent[id] then Browse.stale = true end
        end
    end
    Browse.Remember()
    Browse.Render()
end

function Browse.Tick(id, on)
    if on == nil then on = not Browse.Ticked(id) end
    if on == Browse.Ticked(id) then return end
    if on then Browse.acts[#Browse.acts + 1] = id else untick(id) end
    ticksChanged()
end

-- A group's row: none of its activities ticked ticks them all, else unticks them all.
function Browse.TickGroup(g)
    local any = false
    for _, a in ipairs(g.acts) do if Browse.Ticked(a.id) then any = true end end
    for _, a in ipairs(g.acts) do
        if any then untick(a.id)
        elseif not Browse.Ticked(a.id) then Browse.acts[#Browse.acts + 1] = a.id end
    end
    ticksChanged()
end

-- The category and ticks are kept per character once the saved ones were read back.
function Browse.Remember()
    if Browse.restored then ns.Filters.SaveSelection(Browse.cat, Browse.acts) end
end

-- Once a session: the filters, and the category and ticks saved last time. A category
-- no longer offered stays saved (the first one shows instead); nothing is offered yet
-- at all: tried again on the next availability update.
function Browse.Restore()
    if Browse.restored then return end
    if not ns.Filters.loaded then ns.Filters.Load() end
    local cats = Data().Categories()
    if #cats == 0 then return end
    Browse.restored = true
    local cat, acts = ns.Filters.Selection()
    if not cat then return end
    for _, c in ipairs(cats) do
        if c.id == cat then
            Browse.cat, Browse.acts = cat, acts
            Browse.Prune()
            return
        end
    end
end

-- "A and B", "A, B and C", "A, B, C and 2 more".
function Browse.JoinNames(names)
    local n = #names
    if n == 1 then return names[1] end
    if n > 3 then
        return string.format(L["%s and %s"], table.concat(names, ", ", 1, 3), string.format(L["%d more"], n - 3))
    end
    return string.format(L["%s and %s"], table.concat(names, ", ", 1, n - 1), names[n])
end

-- Ticks the menu no longer offers (a level-up, a listing that ended) are unticked, with
-- one chat line naming them. One the game no longer describes goes without a word.
function Browse.Prune()
    if not Browse.cat or #Browse.acts == 0 then return end
    local offered = {}
    for _, id in ipairs(Data().Offered(Browse.cat)) do offered[id] = true end
    local kept, gone = {}, {}
    for _, id in ipairs(Browse.acts) do
        if offered[id] then kept[#kept + 1] = id
        else
            local name = Data().Activity(id) and Data().ActivityName(id)
            if name and name ~= "" then gone[#gone + 1] = name end
        end
    end
    if #kept == #Browse.acts then return end
    Browse.acts = kept
    Browse.Remember()
    local setting = LFG_LIST_IGNORE_SUGGESTED_LEVEL or L["Show all levels"]
    if #gone == 1 then
        DUI.Print(string.format(L["Group finder: %s is no longer offered at your level and was unselected. If you still want to join %s, turn on \"%s\" in the group finder's options."], gone[1], gone[1], setting))
    elseif #gone > 1 then
        DUI.Print(string.format(L["Group finder: %s are no longer offered at your level and were unselected. If you still want to join them, turn on \"%s\" in the group finder's options."], Browse.JoinNames(gone), setting))
    end
    return true
end

-- A row's words: the name and, as the game's Listing tab shows them, the suggested levels.
function Browse.ActivityText(a)
    local lo, hi = a.info.minLevelSuggestion or 0, a.info.maxLevelSuggestion or 0
    local range
    if lo == hi or hi == 0 then
        if lo ~= 0 then range = string.format(LFD_LEVEL_FORMAT_SINGLE or "(%d)", lo) end
    else
        range = string.format(LFD_LEVEL_FORMAT_RANGE or "(%d - %d)", lo, hi)
    end
    local name = a.name:gsub("|", "||")
    return range and (name .. " " .. Win.Parts.Hex(Style.INK.LABEL) .. range .. "|r") or name
end

-- The favorite star on a dungeon's or raid's row: the gold (accent) star always shows
-- on a favorite, an empty one only while the row is hovered. A click stars it; the rows
-- keep their places until the menu opens again.
local function paintStar(star, hover)
    local fav = ns.Filters.Favorites()[star.id] == true
    star.SetLit(fav)
    if hover == nil then hover = star.row:IsMouseOver() or star:IsMouseOver() end
    star:SetShown(fav or hover)
end

local function starOver(row, key)
    local star = row.lfgStar
    local want = type(key) == "number" and Browse.cat and ns.Filters.STARRED[Browse.cat]
    if not want then
        if star then star:Hide(); star.id = nil end
        return
    end
    if not star then
        star = W().IconButton(row, "ui-star.png", function()
            if ns.Filters.Favorites()[star.id] then return AUCTION_HOUSE_DROPDOWN_REMOVE_FAVORITE or L["Remove Favorite"] end
            return AUCTION_HOUSE_DROPDOWN_SET_FAVORITE or L["Set Favorite"]
        end, function(self)
            ns.Filters.SetFavorite(self.id, not ns.Filters.Favorites()[self.id])
            if W().HideTooltip then W().HideTooltip() elseif GameTooltip then GameTooltip:Hide() end
            paintStar(self, true)
        end, 16, L["Favorites are listed at the top of this list."])
        star.row = row
        row.lfgStar = star
        row:HookScript("OnEnter", function() if star.id then paintStar(star, true) end end)
        row:HookScript("OnLeave", function() if star.id then paintStar(star) end end)
        star:HookScript("OnLeave", function() if star.id then paintStar(star) end end)
    end
    star.id = key
    star:ClearAllPoints()
    star:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    star:SetFrameLevel(row:GetFrameLevel() + 2)
    paintStar(star)
end

-- The activity menu: ticks that keep it open. One group: its row then its activities
-- indented under it; activities with no group straight on the list. Several groups:
-- each group's row with its activities indented under it (LFG Forever puts them in
-- submenus; Daylight UI's menu keeps one list).
function Browse.ActivityMenu(owner)
    if not Browse.cat then return end
    if W().menuOwner == owner then return W().CloseMenu() end
    if Browse.Prune() then Browse.Render() end
    local keys, values, groups = {}, {}, {}
    for _, g in ipairs(Data().Groups(Browse.cat, true)) do
        local indent = ""
        if g.id ~= 0 then
            local key = "g" .. g.id
            keys[#keys + 1], values[key], groups[key] = key, (g.name:gsub("|", "||")), g
            indent = LFG_LIST_INDENT or "  %s"
        end
        for _, a in ipairs(g.acts) do
            keys[#keys + 1] = a.id
            values[a.id] = indent ~= "" and string.format(indent, Browse.ActivityText(a)) or Browse.ActivityText(a)
        end
    end
    W().OpenMenu(owner, keys, values, nil, function(k)
        if groups[k] then Browse.TickGroup(groups[k]) else Browse.Tick(k) end
    end, 200, { keepOpen = true, over = starOver, checked = function(k)
        local g = groups[k]
        if not g then return Browse.Ticked(k) end
        for _, a in ipairs(g.acts) do if Browse.Ticked(a.id) then return true end end
        return false
    end })
end

-- The list

local acts = {}
function acts.whisper(r) Data().Whisper(r.leader.name) end
function acts.invite(r) Data().Invite(r.leader.name) end
function acts.edit() if ns.Window then ns.Window.ShowTab("list") end end
-- Unlist shares the short rest with Ask to Join and Invite.
function acts.unlist() if ns.Listing and ns.Say.Rested() then ns.Listing.Unlist() end end

-- The one button at a row's end: a speech bubble that asks a group's leader to
-- join, a plus that invites a player listed alone (off when the game wouldn't let
-- you). None on your own listing or one no longer listed.
function Browse.Action(r)
    if r.mine or r.delisted or type(r.leader.name) ~= "string" then return nil end
    local function done() Browse.Render(nil, true) end
    -- Both share a short rest (Say.REST), dimmed while it lasts.
    local resting = ns.Say.Rest() > 0
    if r.solo then
        return { icon = "ui-plus.png", tip = INVITE or L["Invite"], off = resting or not Data().CanInvite(r),
            onClick = function() ns.Say.Invite(r, done) end }
    end
    if ns.Say.Asked(r.id) then return { icon = "ui-chat.png", done = true, tip = L["Asked"] } end
    return { icon = "ui-chat.png", tip = L["Ask to Join"], desc = function() return ns.Say.Preview(r) end,
        off = resting or nil, onClick = function() ns.Say.Ask(r, done) end }
end

-- A friend's or guild member's mark (plain names only: the friend and guild calls
-- refuse a secret one), unless marks are switched off.
local MARK_ICON = { friend = "ui-friend.png", guild = "ui-guild.png" }
local function markOf(r)
    if r.mine or ns.Setting("marks") == false or type(r.leader.name) ~= "string" then return nil end
    local kind = ns.Order.Kind(r.leader.name)
    return kind and MARK_ICON[kind], kind and ns.Order.Word(kind)
end

local function rowOf(s, r)
    local note = ns.Setting("showNotes") ~= false and r.note or nil
    local lead = ns.Rows.Named(r.leader.name, r.leader.class)
    if lead == "" then lead = r.text or "" end
    local mark, markTip = markOf(r)
    return ns.Rows.Row(s, { kind = "group", height = note and ns.Rows.GROUP_NOTE or ns.Rows.GROUP, result = r, sep = true, id = r.id,
        lead = lead, color = Style.INK.VALUE,
        level = type(r.leader.level) == "number" and tostring(r.leader.level) or nil,
        newcomers = r.newcomers == true, mark = mark, markTip = markTip,
        sub = ns.Rows.Line2(r), note = note, roles = ns.Rows.Badges(r), value = ns.Rows.RoleCounts(r), dim = r.delisted,
        action = Browse.Action(r),
        picked = Browse.open == r.id,
        onEnter = function(b) ns.Rows.Tip(b, r) end,
        onClick = function() Browse.Toggle(r.id) end,
        onMenu = function(b) if not r.mine then ns.Rows.Menu(b, r.leader.name, Data().CanInvite(r)) end end })
end

-- What the card shows for a listing: its leader, the activity, where and how they play,
-- the note, who is in and what is still open, and only the buttons that apply (Invite for
-- a player listed alone when the game would allow it; Edit and Unlist for your own).
function Browse.Spec(r)
    local ink = Style.INK
    local hex = Win.Parts.Hex
    local rows = {}
    local function add(label, value, color, lines)
        if value == nil or value == "" then return nil end
        local row = { label = label, value = tostring(value), color = color, lines = lines }
        rows[#rows + 1] = row
        return row
    end
    if r.delisted then add(nil, L["No longer listed"], ink.WARN) end
    if r.newcomers then add(nil, L["New players welcome"], ink.GOOD) end
    add(Browse.ActWord(), r.text, nil, 3)
    add(LEVEL or L["Level"], r.leader.level)
    add(L["Zone"], r.leader.zone)
    add(GROUP_FINDER_FILTER_PLAYSTYLE or L["Playstyle"], r.style, r.styleInk)
    add(LABEL_NOTE or L["Note"], r.note)
    -- Who is in, one to a line (a role badge, the name, the level), the open spots after them
    -- as rings of the role; a player listed alone shows the roles they can be.
    local people = {}
    if r.solo then
        for _, item in ipairs(ns.Rows.Badges(r)) do
            people[#people + 1] = { role = item.role, name = ns.Listing.ROLE_WORD[item.role]() }
        end
        if #people > 0 then rows[#rows + 1] = { label = L["Can be"], people = people } end
    elseif not ns.Rows.ByName(r) then
        -- Too many to name (a raid): the role counts, then how many of each class.
        local text, of = ns.Rows.Counts(r)
        add(L["In the group"], text .. "   " .. of, nil, 2)
        add(CLASS or L["Class"], ns.Rows.Classes(r), nil, 4)
    else
        for _, m in ipairs(r.members) do
            people[#people + 1] = { role = m.role, name = ns.Rows.Named(m.name, m.class), level = m.level }
        end
        if ns.Rows.Spots(r) then
            local _, open, free = Data().Places(r)
            for _, role in ipairs(Data().ROLES) do
                for _ = 1, open[role] do people[#people + 1] = { role = role, open = true, name = L["Open spot"] } end
            end
            for _ = 1, free do people[#people + 1] = { open = true, name = L["Open spot"] } end
        end
        if #people > 0 then rows[#rows + 1] = { label = L["In the group"], people = people } end
        if not ns.Rows.Spots(r) then
            local text, of = ns.Rows.Counts(r)
            add(nil, text .. "   " .. of, nil, 2)
        end
    end
    local buttons = {}
    if r.mine then
        buttons[1] = { text = L["Edit listing"], primary = true, off = not Data().CanEdit(), onClick = acts.edit }
        buttons[2] = { text = L["Unlist"], off = not Data().CanEdit(), onClick = acts.unlist }
    elseif type(r.leader.name) == "string" then
        local can = Data().CanInvite(r)
        if can then buttons[#buttons + 1] = { text = INVITE or L["Invite"], primary = true, onClick = function() acts.invite(r) end } end
        buttons[#buttons + 1] = { text = WHISPER or L["Whisper"], primary = not can, whisper = { name = r.leader.name }, onClick = function() acts.whisper(r) end }
    end
    local icon
    if r.leader.class and DUI.ClassIcon then icon = { DUI.ClassIcon(r.leader.class) } end
    local red, green, blue = 1, 1, 1
    if r.leader.class then red, green, blue = Style.ClassTextColor(r.leader.class) end
    local sub = {}
    if r.leader.class then sub[#sub + 1] = ns.Rows.ClassWord(r.leader.class) end
    local age = ns.Rows.Age(r.age)
    if age ~= "" then sub[#sub + 1] = age end
    return { icon = icon, initial = r.leader.name, title = r.leader.name or r.text, color = { red, green, blue },
        sub = table.concat(sub, "  ·  "), rows = rows, buttons = buttons }
end

function Browse.PaintDetail()
    local page = Browse.page
    if not (page and page.detail) then return end
    local r = Browse.open and Browse.shown and Browse.shown[Browse.open]
    local changed = page.detail:Set(r and Browse.Spec(r) or nil)
    if changed then ns.Panel.Covered(page.detail:IsOpen()) end
    if ns.Window.PadChanged then ns.Window.PadChanged() end   -- the controller's X follows the card's button
    return changed
end

-- The card open or closed: Refresh keeps to the list's side, and the list's right edge
-- moves off the card.
function Browse.Fit(page, p)
    local room = ns.Window.Span() * p
    Browse.room = room
    page.refresh:ClearAllPoints()
    page.refresh:SetPoint("TOPRIGHT", page, "TOPRIGHT", -Browse.EDGE - room, -(Browse.TOOLS_Y + (Browse.down or 0)))
    page.stack.scroll:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -page.stack.side - room, Card().REST)
end

-- keep: keep the scroll (a refill).
local function ticked(r)
    for _, id in ipairs(r.acts or {}) do if Browse.Ticked(id) then return true end end
    return false
end

function Browse.Render(page, keep)
    page = page or Browse.page
    if not page then return end
    Browse.PaintChips(page)
    local s = page.stack
    local at = keep and s:Scrolled() or 0
    s:Begin()
    Browse.shown, Browse.rowList = {}, {}
    -- In a boss fight nothing is shown, your own listing neither: one line says why.
    local hidden = Browse.hidden == true and not Browse.searching
    if Browse.results and Browse.sortedBy ~= Browse.SortKey() then
        Data().Sort(Browse.results)
        Browse.sortedBy = Browse.SortKey()
    end
    local list = (Browse.searching or hidden) and {} or (Browse.results or {})
    local mine, groups, solo = {}, {}, {}
    -- Delisted: the last search still includes the player's listing until the next one.
    local listed = Data().Entry() ~= nil
    -- Listed but missing from the search's answer (made a moment before it): read it from
    -- the listing itself.
    if listed and not Browse.searching and not hidden then
        local found = false
        for _, r in ipairs(list) do if r.mine and not r.delisted then found = true; break end end
        local r = not found and Data().Mine()
        if r then
            list = { r, unpack(list) }
        end
    end
    for _, r in ipairs(list) do
        if #Browse.acts > 0 and not ticked(r) then
            -- none of the ticked activities
        elseif not ns.Filters.Keep(r) then
            -- filtered out (the panel)
        elseif r.mine and (r.delisted or not listed) then
            -- Your own listing once unlisted leaves the list; another's stays, dimmed.
            if Browse.open == r.id then Browse.open = nil end
        elseif r.mine then mine[#mine + 1] = r elseif r.solo then solo[#solo + 1] = r else groups[#groups + 1] = r end
    end
    local function put(r)
        Browse.shown[r.id] = r
        Browse.rowList[#Browse.rowList + 1] = rowOf(s, r)
    end
    for _, r in ipairs(mine) do put(r) end
    local inGroup = IsInGroup and IsInGroup() == true
    local parts = inGroup and { { L["Solo players"], solo }, { L["Groups"], groups } } or { { L["Groups"], groups }, { L["Solo players"], solo } }
    -- A wide window shows the two lists side by side instead of one long column.
    Browse.both = #groups > 0 and #solo > 0
    local split = Browse.both and s:Width() >= Browse.SPLIT_W
    Browse.split = split
    for i, p in ipairs(parts) do
        if #p[2] > 0 then
            if split then s:Column(i) end
            s:Section(p[1] .. "  " .. #p[2])
            for _, r in ipairs(p[2]) do put(r) end
        end
    end
    page.pieces = s:End()
    if Browse.fresh then Win.Feel.Stagger(page.pieces, 0) end
    Browse.fresh = nil
    if Browse.open and not Browse.shown[Browse.open] then Browse.open = nil end
    -- Nothing to show: explain why, in the label color.
    local note
    local shown = #mine + #groups + #solo
    if Browse.searching then note = L["Searching..."]
    elseif hidden then note = L["Listings are hidden during a boss fight."]
    elseif Browse.failed and shown == 0 then note = L["The search failed. Try Refresh."]
    elseif not Browse.cat then note = L["Nothing to find at your level yet."]
    elseif shown == 0 and Browse.searched then note = L["No groups match."]
    elseif #list == 0 then note = L["Pick a category to look for groups."] end
    page.note:SetText(note or "")
    page.note:SetShown(note ~= nil)
    Browse.Seek(page, Browse.searching == true)
    s:ScrollTo(at)
    Browse.PaintDetail()
end

-- While the grip is dragged: the rows only stretch, unless the list just got wide or
-- narrow enough to change its columns, which needs one refill right then.
function Browse.Stretch(page)
    page = page or Browse.page
    if not page then return end
    local split = Browse.both == true and page.stack:Width() >= Browse.SPLIT_W
    if split ~= (Browse.split == true) then Browse.Render(page, true) else page.stack:Stretch() end
end

-- Searching bar: fills repeatedly while a search is pending.
function Browse.Seek(page, on)
    local bar = page.seek
    bar:SetShown(on)
    if not on then return end
    local M = DUI.Motion
    if not (M and M.On()) then bar:SetValue(1); return end
    local function loop()
        if not (Browse.searching and bar:IsVisible()) then return end
        M.Tween(bar, 0, 1, Browse.SEEK, function(v) bar:SetValue(v) end, loop)
    end
    loop()
end

-- Click on a listing: pick it (and open the card), or close the card when it is the picked one.
function Browse.Toggle(id)
    Browse.open = (Browse.open ~= id) and id or nil
    for _, b in ipairs(Browse.rowList or {}) do ns.Rows.Pick(b, b.spec.result.id == Browse.open) end
    Browse.PaintDetail()
end

-- The page

function Browse.Build(page)
    Browse.page = page
    page.chips = {}
    page.act = W().Button(page, L["All activities"], W().CHIP_HEIGHT)
    page.act:SetScript("OnClick", function(self) Browse.ActivityMenu(self) end)
    page.all = W().Button(page, L["Show all"], W().CHIP_HEIGHT)
    page.all.FitWidth(0)
    page.all:SetPoint("LEFT", page.act, "RIGHT", W().CHIP_GAP, 0)
    page.all:SetScript("OnClick", function() Browse.ShowAll() end)
    page.all:Hide()
    page.refresh = W().Button(page, REFRESH or L["Refresh"], W().CHIP_HEIGHT)
    page.refresh.FitWidth(80)
    page.refresh:SetScript("OnClick", function() Browse.Refresh() end)
    -- Filters: the panel beside the list (Panel.lua), in the group card's slot.
    page.filters = W().Button(page, L["Filters"], W().CHIP_HEIGHT)
    page.filters.FitWidth(0)
    page.filters:SetScript("OnClick", function() ns.Panel.Toggle() end)
    page.stack = Win.Parts.Stack(page, { top = Browse.TOP, bottom = Card().REST })
    page.note = Style.Text(page, Style.SIZE.body, "CENTER")
    page.note:SetPoint("CENTER", page, "CENTER", 0, 10)
    Style.InkText(page.note, "LABEL")
    page.note:Hide()
    page.seek = W().Bar(page, W().BAR_H)
    page.seek:SetWidth(Browse.SEEK_W)
    page.seek:SetPoint("TOP", page.note, "BOTTOM", 0, -10)
    page.seek:SetMinMaxValues(0, 1)
    W().BarAccent(page.seek)
    page.seek:Hide()
    -- The card and the filter panel share the slot: the window keeps its room while
    -- either wants it, and the list's edge keeps to the one that has moved it the most.
    page.detail = Card().New(page, { refill = function() Browse.Render(nil, true) end,
        side = function(open) ns.Panel.Side(open) end,
        fit = function(p) Browse.Fit(page, math.max(p, ns.Panel.slide or 0)) end })
    ns.Panel.Build(page)
    for _, e in ipairs(Browse.EVENTS) do
        DUI.RegisterEvent(e, function(event, ...)
            if event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" then Browse.Received(false)
            elseif event == "LFG_LIST_SEARCH_FAILED" then Browse.Received(true)
            elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then Browse.Lockdown(...)
            elseif event == "LFG_LIST_AVAILABILITY_UPDATE" then
                Data().Forget()
                Browse.Restore()
                if Browse.Prune() then Browse.Render() end
                Browse.Soon()
            else Browse.Soon() end
        end)
    end
    -- The shared rest began or ended: the row buttons it dims show it.
    DUI.On("LfgRest", function()
        if page:IsVisible() then Browse.Render(nil, true) end
    end)
end

-- On show: the last search's results (the game's or this window's). A search needs a
-- click or key (C_LFGList.Search, like the game's Refresh), so opening the window never
-- searches; a tab click does (Window.ShowTab).
function Browse.Fill(page)
    page = page or Browse.page
    Browse.Restore()
    Browse.cat = Browse.PickCategory()
    if not Browse.searching then Browse.results = Browse.Read() end
    if #(Browse.results or {}) > 0 then Browse.searched = true end
    -- Listed at login: the game's page searched the listing's activities
    -- (LFGBrowseMixin:OnLoad), not the whole category.
    if not Browse.ours and not Browse.narrow and Browse.searched then
        local e = Data().Entry()
        Browse.narrow = plainIDs(e and e.activityIDs)
    end
    Browse.Render(page)
end

-- Lift-in order: chips, then visible rows.
function Browse.Pieces(page)
    local out = {}
    for _, b in ipairs(page.chips) do if b:IsShown() then out[#out + 1] = b end end
    out[#out + 1] = page.act
    if page.all:IsShown() then out[#out + 1] = page.all end
    out[#out + 1] = page.filters
    out[#out + 1] = page.refresh
    for i, p in ipairs(page.pieces or {}) do
        if i > 10 then break end
        out[#out + 1] = p
    end
    return out
end
