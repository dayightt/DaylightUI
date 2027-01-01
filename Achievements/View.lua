-- One tab's page: the categories, and beside them the first page (Overview) or a list
-- with the picked achievement's details. The same page serves your achievements, the
-- guild's, and yours beside another player's (compare).
--
-- V.cat is what the list shows: "first", a category, or "close" (almost there). A search
-- shows its finds over it until the box is empty again.

local _, DUI = ...
DUI.Achievements = DUI.Achievements or {}
local ns = DUI.Achievements
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win

local View = {}
ns.View = View

View.TOP, View.TOOLS, View.LIST = 10, 26, 42
View.LEFT = Win.EDGE + ns.Categories.W      -- the list's page starts here, its own edge inside
View.CARD = 47                              -- compare: the two totals
View.HEADS = 28                             -- compare: whose column is whose
View.SORTS = { "game", "close", "points", "new" }
View.SORT_WORD = { game = L["Game order"], close = L["Closest to done"], points = L["Most points"], new = L["Newest"] }
View.LOOK = 0.3                             -- how often a slow search says how far it is

local function W() return DUI.Widgets end
local D = ns.Data

local FILTER_TIP = {
    all = ACHIEVEMENT_FILTER_ALL_EXPLANATION, done = ACHIEVEMENT_FILTER_COMPLETE_EXPLANATION, todo = ACHIEVEMENT_FILTER_INCOMPLETE_EXPLANATION,
}

-- kind: "mine", "guild" or "versus"
function View.New(kind)
    local V = { kind = kind, cat = nil, chip = "all", sort = "game", query = "", past = {}, list = kind == "guild" and "guild" or "mine" }
    local versus = kind == "versus"
    local page

    -- Chips

    local CHIPS = versus and { "all", "me", "them", "both" } or { "all", "done", "todo", "reward" }
    local function word(id, n)
        if id == "all" then return ACHIEVEMENTFRAME_FILTER_ALL or ALL or L["All"] end
        if id == "done" then return ACHIEVEMENTFRAME_FILTER_COMPLETED or L["Completed"] end
        if id == "todo" then return ACHIEVEMENTFRAME_FILTER_INCOMPLETE or L["Incomplete"] end
        if id == "reward" then return L["Rewards"] end
        if id == "me" then return string.format(L["Only you %s"], ns.Rows.Pop(n or 0)) end
        if id == "them" then return string.format(L["Only %s %s"], ns.Window.Their(), ns.Rows.Pop(n or 0)) end
        return L["Both@@players"]
    end
    local function passes(a)
        local c = V.chip
        if c == "all" then return true end
        if c == "done" then return a.done end
        if c == "todo" then return not a.done end
        if c == "reward" then return a.reward ~= "" end
        if c == "me" then return a.done and not a.theirs.done end
        if c == "them" then return not a.done and a.theirs.done end
        return a.done and a.theirs.done
    end
    local function feats() return V.cat == D.FEATS or V.cat == D.GUILD_FEATS end

    function V.Chip(id)
        V.chip = id
        V.RenderList()
    end

    -- The list

    local function sorted(list)
        if V.sort == "game" or versus then return list end
        local key = {}
        for i, a in ipairs(list) do
            local k = 0
            if V.sort == "close" then
                local p = not a.done and D.Progress(a.id)
                k = a.done and -1 or p and p.share or 0
            elseif V.sort == "points" then k = D.ChainPoints(a)
            else k = D.When(a) end
            key[a] = { k, i }
        end
        table.sort(list, function(x, y)
            local a, b = key[x], key[y]
            if a[1] ~= b[1] then return a[1] > b[1] end
            return a[2] < b[2]
        end)
        return list
    end

    function V.Searching() return V.query ~= "" and #V.query >= D.SearchMin() end

    local function source()
        local out = {}
        if V.Searching() then
            for _, id in ipairs(V.found or {}) do
                local a = D.Info(id)
                if a then out[#out + 1] = a end
            end
        elseif V.cat == "close" then
            local r = ns.Scan.Of(V.list)
            for _, x in ipairs(r and r.close or {}) do out[#out + 1] = x.a end
        elseif type(V.cat) == "number" then out = D.List(V.cat) end
        if versus then for _, a in ipairs(out) do a.theirs = D.Theirs(a.id) end end
        return out
    end

    local function nothing()
        if V.Searching() then
            if V.found then return L["No achievements match."] end
            return string.format(L["Searching... %s"], ns.Rows.Pop(math.floor(D.SearchShare() * 100) .. "%"))
        end
        if V.cat == "close" then return ns.Scan.Busy() and L["Looking through your achievements..."] or L["Nothing close to done yet."] end
        if V.cat == D.FEATS then return FEAT_OF_STRENGTH_DESCRIPTION or L["No achievements yet."] end
        if V.cat == D.GUILD_FEATS then return GUILD_FEAT_OF_STRENGTH_DESCRIPTION or L["No achievements yet."] end
        return V.chip == "all" and L["No achievements yet."] or L["No achievements match."]
    end

    local function indexOf(id)
        for i, a in ipairs(V.rows or {}) do if a.id == id then return i end end
    end

    -- Shows row i's achievement in the details, or nothing.
    local function pick(i, keep)
        local a = i and V.rows[i] or nil
        V.sel = a and a.id or nil
        page.list:Pick(a and i or nil)
        if page.detail then page.detail.Fill(a, keep) end
    end

    function V.Scroll(i)
        local t = page.list
        local view = t:ViewHeight()
        t:Scroll((t.tops[i] or 0) - (view - ns.Rows.H) / 2)
    end

    function V.Click(b, a, i, button)
        if button == "RightButton" then return ns.Rows.Menu(b, a, true) end
        if ns.Rows.Modified(a.id) then return end
        if a.stat then return ns.Window.ShowStat(a.id) end
        V.past = {}
        pick(i)
        D.Focus(a.id)
    end

    function V.RenderList(keep)
        if not page then return end
        local first = V.cat == "first" and not V.Searching()
        page.first:SetShown(first)
        page.body:SetShown(not first)
        if page.detail then page.detail:SetShown(not first) end
        V.Tools(first)
        if first then return V.first.Render(keep) end
        local all = source()
        if versus then
            local me, them = 0, 0
            for _, a in ipairs(all) do
                if a.done and not a.theirs.done then me = me + 1 elseif a.theirs.done and not a.done then them = them + 1 end
            end
            page.chips.me.text:SetText(word("me", me))
            page.chips.them.text:SetText(word("them", them))
            V.LayChips()
            V.Totals()
        end
        local rows = {}
        for _, a in ipairs(all) do if V.Forced() or passes(a) then rows[#rows + 1] = a end end
        V.rows = sorted(rows)
        page.none:SetText(#rows == 0 and nothing() or "")
        page.list:SetRows(V.rows, keep)
        local i = V.sel and indexOf(V.sel)
        -- Something is always shown beside the list.
        if not i and page.detail then i = V.rows[1] and 1 or nil end
        if not versus then pick(i, keep) end
    end

    -- A list the chips don't cut: Feats of Strength only ever holds what was earned.
    function V.Forced() return feats() and not versus end

    -- Tools: search, chips, the order

    function V.LayChips()
        local right = page.sort
        for i = #CHIPS, 1, -1 do
            local c = page.chips[CHIPS[i]]
            c.FitWidth()
            c:ClearAllPoints()
            if right and right:IsShown() then c:SetPoint("RIGHT", right, "LEFT", -6, 0)
            else c:SetPoint("TOPRIGHT", page.tools, "TOPRIGHT", 0, -1) end
            right = c
        end
    end

    function V.Tools(first)
        local only = D.Only() ~= nil
        page.search:SetShown(not only)
        if page.sort then page.sort:SetShown(not first and not only) end
        local chips = not first and not only and not V.Forced()
        for _, id in ipairs(CHIPS) do
            local c = page.chips[id]
            c:SetShown(chips)
            c.SetOn(V.chip == id)
        end
        page.search:ClearAllPoints()
        page.search:SetPoint("TOPLEFT", page.tools, "TOPLEFT", 0, 0)
        if first then page.search:SetPoint("TOPRIGHT", page.tools, "TOPRIGHT", 0, 0)
        elseif chips then page.search:SetPoint("RIGHT", page.chips[CHIPS[1]], "LEFT", -6, 0)
        elseif page.sort then page.search:SetPoint("RIGHT", page.sort, "LEFT", -6, 0) end
        local _, total = D.Totals(V.list == "guild")
        page.search.hint:SetText(first and string.format(L["Search all %s achievements..."], D.Big(total)) or L["Search..."])
        page.tools:SetPoint("RIGHT", page, "RIGHT", -Win.EDGE - ((first or versus) and 0 or ns.Detail.W + Win.EDGE), 0)
    end

    function V.Typed(text)
        text = strtrim(text or "")
        if text == V.query then return end
        V.query = text
        V.found = nil
        if not V.Searching() then
            D.StopSearch()
            return V.RenderList()
        end
        D.Search(V.list, V.query, function(ids)
            V.found = ids
            V.RenderList()
        end)
        if V.found then return end
        V.RenderList()
        -- A slow search says how far it is until it's done.
        local function look()
            if V.found or V.query ~= text or not page:IsVisible() then return end
            page.none:SetText(nothing())
            C_Timer.After(View.LOOK, look)
        end
        C_Timer.After(View.LOOK, look)
    end
    local function clearSearch()
        V.query, V.found = "", nil
        D.StopSearch()
        if page then page.search:SetText("") end
    end

    -- Going places

    -- A category, from a click on it or a link.
    function V.Category(id, keepPast)
        if not keepPast then V.past = {} end
        V.cat, V.sel = id, nil
        if V.query ~= "" then clearSearch() end
        page.cats.Pick(id)
        V.RenderList()
    end

    -- On one achievement: its category, the right stage of its chain, in view and picked.
    -- What a chip hides is shown again.
    function V.Go(id, keepPast)
        local a = D.Info(D.Displayed(id))
        if not a then return false end
        local cat = D.CategoryOf(a.id)
        if (V.chip == "done" and not a.done) or (V.chip == "todo" and a.done) or (V.chip == "reward" and a.reward == "") or versus then V.chip = "all" end
        V.want = a.id
        if not page then
            V.cat = cat
            return true
        end
        page.cats.reveal = true
        V.Category(cat, keepPast)
        page.cats.Render(true)
        V.Land()
        return true
    end
    function V.Land()
        local id = V.want
        V.want = nil
        if not id then return end
        local i = indexOf(id)
        if i then
            if not versus then pick(i) else page.list:Pick(i) end
            V.Scroll(i)
        elseif page.detail then page.detail.Fill(D.Info(id)) end
        D.Focus(id)
    end

    -- A search's find: a statistic has a page of its own.
    function V.Open(id)
        local a = D.Info(id)
        if a and a.stat then return ns.Window.ShowStat(id) end
        V.Go(id)
    end

    -- A step that is an achievement, and the way back.
    function V.Jump(id)
        local from = V.sel
        if V.Go(id, true) and from then V.past[#V.past + 1] = from end
        if page.detail then page.detail.Fill(page.detail.a) end
    end
    function V.Back()
        local id = table.remove(V.past)
        if id then V.Go(id, true) end
    end
    function V.Before()
        local a = V.past[#V.past] and D.Info(V.past[#V.past])
        return a and a.name
    end

    -- Compare: the two totals and the names over the columns

    function V.Totals()
        local cat = type(V.cat) == "number" and V.cat or D.TALLY
        local total, done = D.call(GetCategoryNumAchievements, cat)
        total, done = total or 0, done or 0
        local function side(c, name, n)
            c.name:SetText(name)
            c.count:SetText(ns.Rows.Pop(n) .. "/" .. total)
            W().BarAccent(c.bar)
            Style.SetBarValue(c.bar, total > 0 and n / total or 0)
        end
        side(page.me, YOU or L["You"], done)
        side(page.them, ns.Window.Their(), D.TheirCount(cat))
        page.headMe:SetText(YOU or L["You"])
        page.headThem:SetText(ns.Window.Their())
    end
    local function makeTotal(parent)
        local c = CreateFrame("Frame", nil, parent)
        c:SetHeight(View.CARD)
        Style.Shell(c, { borderPx = 1, flat = true, noBevel = true, cornerPx = 0, shadowPx = 0, shadowAlpha = 0, bgAlpha = 0.27 })
        c.name = Style.Text(c, Style.SIZE.body, "LEFT")
        c.name:SetPoint("TOPLEFT", c, "TOPLEFT", 12, -11)
        c.count = Style.Text(c, Style.SIZE.small, "RIGHT")
        c.count:SetPoint("TOPRIGHT", c, "TOPRIGHT", -12, -11)
        Style.InkText(c.count, "LABEL")
        c.bar = W().Bar(c, 6)
        c.bar:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 12, 10)
        c.bar:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -12, 10)
        return c
    end

    -- Building

    local function makeRow(b)
        ns.Rows.Make(b)
        if not versus then return end
        b.them = Style.Text(b, Style.SIZE.small, "CENTER")
        b.them:SetWidth(ns.Rows.DATE_W)
        b.them:SetPoint("RIGHT", b, "RIGHT", -ns.Rows.PAD, 0)
        b.me = Style.Text(b, Style.SIZE.small, "CENTER")
        b.me:SetWidth(ns.Rows.DATE_W)
        b.me:SetPoint("RIGHT", b.them, "LEFT", -ns.Rows.GAP, 0)
        b.shield:ClearAllPoints()
        b.shield:SetPoint("RIGHT", b.me, "LEFT", -ns.Rows.GAP, 0)
    end
    local function dated(fs, done, a)
        fs:SetText(done and (D.Date(a) or L["Earned"]) or INCOMPLETE or L["Incomplete"])
        Style.InkText(fs, done and "GOOD" or "OFF")
    end
    local function fillRow(b, a)
        ns.Rows.Paint(b, a, { index = b.index, words = (V.Searching() or V.cat == "close") and D.Path(D.CategoryOf(a.id)) or nil,
            tracked = not versus and D.Tracked(a.id), who = versus })
        if versus then
            dated(b.me, a.done, a)
            dated(b.them, a.theirs.done, a.theirs)
        end
    end

    function V.Build(p)
        page = p
        V.page = p
        p.cats = ns.Categories.New(p, { list = V.list, first = not versus and L["Overview"] or nil, counts = true,
            theirs = versus and function() return ns.Window.Their() end or nil, onPick = function(id) V.Category(id) end })
        p.tools = CreateFrame("Frame", nil, p)
        p.tools:SetPoint("TOPLEFT", p, "TOPLEFT", View.LEFT + Win.EDGE, -View.TOP)
        p.tools:SetHeight(View.TOOLS)
        p.search = W().Input(p.tools, { search = true, hint = L["Search..."], height = View.TOOLS, onChange = function(text) V.Typed(text) end })
        -- As in the game's search: the arrows go down the finds, Enter opens the one picked.
        p.search:SetScript("OnEnterPressed", function(self)
            self:ClearFocus()
            if V.Searching() and V.sel then V.Open(V.sel) end
        end)
        p.search:SetScript("OnArrowPressed", function(_, key)
            local i = V.Searching() and ((V.sel and indexOf(V.sel) or 0) + (key == "DOWN" and 1 or key == "UP" and -1 or 0))
            if not i or not V.rows[i] then return end
            pick(i)
            V.Scroll(i)
        end)
        if not versus then
            p.sort = W().MenuButton(p.tools, View.SORT_WORD[V.sort], 24)
            p.sort:SetPoint("TOPRIGHT", p.tools, "TOPRIGHT", 0, -1)
            p.sort:SetScript("OnClick", function(self)
                W().OpenMenu(self, View.SORTS, View.SORT_WORD, V.sort, function(key)
                    V.sort = key
                    self.SetLabel(View.SORT_WORD[key], 92)
                    V.RenderList()
                end)
            end)
            p.sort.SetLabel(View.SORT_WORD[V.sort], 92)
        end
        p.chips = {}
        for _, id in ipairs(CHIPS) do
            local c = W().Chip(p.tools, word(id))
            c:SetScript("OnClick", function() V.Chip(id) end)
            if FILTER_TIP[id] then
                c:HookScript("OnEnter", function(self) W().Tooltip(self, ACHIEVEMENT_FILTER_TITLE or word(id), FILTER_TIP[id]) end)
                c:HookScript("OnLeave", function() W().HideTooltip() end)
            end
            p.chips[id] = c
        end
        V.LayChips()

        p.body = CreateFrame("Frame", nil, p)
        p.body:SetPoint("TOPLEFT", p, "TOPLEFT", View.LEFT, 0)
        p.body:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
        p.body.win = p.win
        local top = View.LIST
        if versus then
            top = View.LIST + View.CARD + 6 + View.HEADS
            p.me, p.them = makeTotal(p.body), makeTotal(p.body)
            p.me:SetPoint("TOPLEFT", p.body, "TOPLEFT", Win.EDGE, -View.LIST)
            p.them:SetPoint("TOPRIGHT", p.body, "TOPRIGHT", -Win.EDGE, -View.LIST)
            p.me:SetPoint("RIGHT", p.body, "CENTER", -6, 0)
            p.them:SetPoint("LEFT", p.body, "CENTER", 6, 0)
            p.headThem = Style.Text(p.body, Style.SIZE.small, "CENTER")
            p.headThem:SetWidth(ns.Rows.DATE_W)
            p.headThem:SetPoint("TOPRIGHT", p.body, "TOPRIGHT", -Win.EDGE - ns.Rows.PAD, -(View.LIST + View.CARD + 12))
            p.headThem:SetWordWrap(false)
            p.headMe = Style.Text(p.body, Style.SIZE.small, "CENTER")
            p.headMe:SetWidth(ns.Rows.DATE_W)
            p.headMe:SetPoint("RIGHT", p.headThem, "LEFT", -ns.Rows.GAP, 0)
            Style.InkText(p.headMe, "VALUE")
        end
        p.list = Win.Parts.Table(p.body, { top = top, bottom = 14, right = versus and 0 or ns.Detail.W + Win.EDGE, head = {},
            rowHeight = { line = versus and ns.Rows.SHORT or ns.Rows.H }, make = { line = makeRow }, fill = { line = fillRow },
            onClick = V.Click,
            onEnter = function(b, a) if b.tell ~= a.id then b.tell = a.id; ns.Rows.Tell("OnEnter", b, a.id) end end,
            onLeave = function(b, a) b.tell = nil; ns.Rows.Tell("OnLeave", b, a.id) end })
        -- The rows need no headings.
        p.list.head:SetHeight(1)
        p.list.head:SetAlpha(0)
        p.none = Style.Text(p.body, Style.SIZE.body, "CENTER")
        p.none:SetPoint("TOPLEFT", p.list.view, "TOPLEFT", 30, -60)
        p.none:SetPoint("TOPRIGHT", p.list.view, "TOPRIGHT", -30, -60)
        p.none:SetWordWrap(true)
        Style.InkText(p.none, "LABEL")
        p.first = CreateFrame("Frame", nil, p)
        p.first:SetPoint("TOPLEFT", p, "TOPLEFT", View.LEFT + Win.EDGE, 0)
        p.first:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -Win.EDGE, 14)
        p.first.win = p.win
        if not versus then
            p.detail = ns.Detail.New(p, V)
            V.first = ns.Overview.New(p.first, V)
        end
    end

    -- Painted again: a new opening, or something changed (keep: stay where it is).
    function V.Render(keep)
        if not page then return end
        V.cat = D.Only() or V.cat
        if V.cat == nil then V.cat = page.cats.First() end
        page.cats.Pick(V.cat)
        if versus then
            local r, g, b = ns.Window.TheirColor()
            page.them.name:SetTextColor(r, g, b)
            page.headThem:SetTextColor(r, g, b)
        end
        page.cats.Render(keep)
        V.RenderList(keep)
        if V.want then V.Land() end
    end
    function V.Fill() V.Render() end
    function V.Pieces() return { page.cats, page.tools, page.first:IsShown() and page.first or page.body, page.detail and page.detail:IsShown() and page.detail or nil } end
    function V.Stretch() if page.first:IsShown() and V.first then V.first.Stretch() end end

    -- A step moved on: only the bars, percents and the open one's steps.
    function V.Moved()
        if not page then return end
        if page.first:IsShown() then return V.first.Render(true) end
        page.list:Layout()
        if page.detail and page.detail.a then page.detail.Fill(D.Info(page.detail.a.id), true) end
    end
    -- Tracked or not: the word on the rows and the button.
    function V.TrackedChanged()
        if not page then return end
        if page.first:IsShown() then return V.first.Render(true) end
        page.list:Layout()
        if page.detail then page.detail.Buttons() end
    end
    return V
end

View.mine, View.guild, View.versus = View.New("mine"), View.New("guild"), View.New("versus")
