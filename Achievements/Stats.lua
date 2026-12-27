-- Statistics: this character's numbers by category, in two columns, and beside another
-- player's when comparing.

local _, DUI = ...
DUI.Achievements = DUI.Achievements or {}
local ns = DUI.Achievements
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win

local Stats = {}
ns.Stats = Stats

Stats.ROW = 28

local D = ns.Data
local function W() return DUI.Widgets end

local function makeRow(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp")
    b.stripe = ns.Rows.Fill(b, "BACKGROUND", ns.Rows.STRIPE, -1)
    b.stripe:SetAllPoints(b)
    b.hi = ns.Rows.Fill(b, "BACKGROUND", Win.Parts.HI)
    b.hi:SetAllPoints(b)
    b.hi:Hide()
    b.shine = b:CreateTexture(nil, "OVERLAY", nil, 7)
    b.shine:SetTexture(Win.Parts.WHITE)
    b.shine:SetBlendMode("ADD")
    b.shine:Hide()
    b.theirs = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.theirs:SetPoint("RIGHT", b, "RIGHT", -ns.Rows.PAD, 0)
    b.theirs:SetWordWrap(false)
    b.value = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.value:SetWordWrap(false)
    b.name = Style.Text(b, Style.SIZE.body, "LEFT")
    b.name:SetPoint("LEFT", b, "LEFT", ns.Rows.PAD, 0)
    b.name:SetPoint("RIGHT", b.value, "LEFT", -8, 0)
    b.name:SetWordWrap(false)
    b:SetScript("OnEnter", function(self)
        Win.Parts.Light(self.hi, true)
        if self.name:IsTruncated() == true or self.value:IsTruncated() == true then W().Tooltip(self, self.stat.name, tostring(self.value:GetText())) end
    end)
    b:SetScript("OnLeave", function(self)
        Win.Parts.Light(self.hi, false)
        W().HideTooltip()
    end)
    return b
end

-- A category's name over its numbers; a click opens that category.
local function makeHead(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp")
    b.text = Style.Text(b, Style.SIZE.small, "LEFT")
    b.text:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 5)
    b.theirs = Style.Text(b, Style.SIZE.small, "RIGHT")
    b.theirs:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -ns.Rows.PAD, 5)
    b.mine = Style.Text(b, Style.SIZE.small, "RIGHT")
    b.line = Win.Parts.Rule(b)
    b.line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    b:SetScript("OnClick", function(self)
        if DUI.Sound then DUI.Sound.Play("click") end
        self.view.Category(self.id)
    end)
    return b
end

-- kind: "stats" or "versusstats"
function Stats.New(kind)
    local S = { kind = kind, cat = nil, query = "" }
    local versus = kind == "versusstats"
    local page

    -- A search's finds under their categories, else the picked category's.
    local function groups()
        local list = {}
        if S.found then
            local by, order = {}, {}
            for _, id in ipairs(S.found) do
                local a = D.Info(id)
                local cat = a and D.CategoryOf(id)
                if cat then
                    if not by[cat] then
                        by[cat] = { head = D.Path(cat), id = cat }
                        order[#order + 1] = by[cat]
                    end
                    table.insert(by[cat], { id = id, name = a.name })
                end
            end
            return order
        end
        for _, x in ipairs(S.cat and D.Stats(S.cat) or {}) do
            if x.head then list[#list + 1] = x elseif #list > 0 then table.insert(list[#list], x) end
        end
        -- A category with numbers only under it has no empty head.
        local out = {}
        for _, g in ipairs(list) do if #g > 0 then out[#out + 1] = g end end
        return out
    end

    local function place(s, g)
        local h = s:Piece("head", makeHead, 24, 8, "head:" .. g.id)
        h.view, h.id = S, g.id
        h.text:SetText(Style.Upper(g.head))
        Style.InkText(h.text, "pop")
        h.mine:SetShown(versus)
        h.theirs:SetShown(versus)
        if versus then
            h.theirs:SetText(ns.Window.Their())
            h.theirs:SetTextColor(ns.Window.TheirColor())
            h.mine:SetText(YOU or L["You"])
            h.mine:ClearAllPoints()
            h.mine:SetPoint("BOTTOMRIGHT", h, "BOTTOM", h:GetWidth() * 0.22, 5)
        end
        for i, x in ipairs(g) do
            local b = s:Piece("stat", makeRow, Stats.ROW, 0, "stat:" .. x.id)
            b.stat = x
            S.rows[x.id] = b
            b.stripe:SetShown(i % 2 == 0)
            b.name:SetText(x.name)
            b.value:ClearAllPoints()
            local value = type(x.value) == "string" and x.value ~= "" and x.value or D.Stat(x.id)
            Win.Parts.Count(b.value, value, x.id)
            Style.InkText(b.value, "pop")
            b.theirs:SetShown(versus)
            if versus then
                b.value:SetPoint("RIGHT", b, "CENTER", b:GetWidth() * 0.22, 0)
                b.theirs:SetText(D.TheirStat(x.id))
                Style.InkText(b.theirs, "pop")
            else b.value:SetPoint("RIGHT", b, "RIGHT", -ns.Rows.PAD, 0) end
            Win.Parts.Light(b.hi, b:IsMouseOver() == true, true)
        end
        return 32 + #g * Stats.ROW
    end

    function S.RenderList(keep)
        if not page then return end
        local s = page.list
        local at = keep and s:Scrolled() or 0
        S.rows = {}
        s:Begin()
        local all = groups()
        page.none:SetText(#all == 0 and (S.query ~= "" and L["No statistics match."] or L["No statistics yet."]) or "")
        if versus then for _, g in ipairs(all) do place(s, g) end
        else
            -- Each group goes under the shorter column.
            local tall = { 0, 0 }
            for _, g in ipairs(all) do
                local c = tall[2] < tall[1] and 2 or 1
                s:Column(c)
                tall[c] = tall[c] + place(s, g)
            end
        end
        s:End()
        s:ScrollTo(at)
        local b = S.want and S.rows[S.want]
        if b then
            s:Reveal(b)
            Win.Parts.Shine(b)
        end
        S.want = nil
    end

    function S.Category(id)
        S.cat = id
        S.query, S.found = "", nil
        D.StopSearch()
        if not page then return end
        page.search:SetText("")
        page.cats.Pick(id)
        page.cats.reveal = true
        page.cats.Render(true)
        S.RenderList()
    end
    -- One statistic, in view with a light over it.
    function S.Go(id)
        S.want = id
        S.Category(D.CategoryOf(id))
    end

    function S.Typed(text)
        text = strtrim(text or "")
        if text == S.query then return end
        S.query, S.found = text, nil
        if #text < D.SearchMin() then
            D.StopSearch()
            return S.RenderList()
        end
        D.Search("stats", text, function(ids)
            S.found = ids
            S.RenderList()
        end)
    end

    function S.Build(p)
        page = p
        S.page = p
        p.cats = ns.Categories.New(p, { list = "stats", onPick = function(id) S.Category(id) end })
        p.search = W().Input(p, { search = true, hint = L["Search statistics..."], height = ns.View.TOOLS, onChange = function(text) S.Typed(text) end })
        p.search:SetPoint("TOPLEFT", p, "TOPLEFT", ns.View.LEFT + Win.EDGE, -ns.View.TOP)
        p.search:SetPoint("RIGHT", p, "RIGHT", -Win.EDGE, 0)
        p.body = CreateFrame("Frame", nil, p)
        p.body:SetPoint("TOPLEFT", p, "TOPLEFT", ns.View.LEFT, 0)
        p.body:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
        p.body.win = p.win
        p.list = Win.Parts.Stack(p.body, { top = ns.View.LIST + 2, bottom = 14 })
        p.none = Style.Text(p.body, Style.SIZE.body, "CENTER")
        p.none:SetPoint("TOP", p.body, "TOP", 0, -110)
        Style.InkText(p.none, "LABEL")
    end

    function S.Render(keep)
        if not page then return end
        S.cat = S.cat or page.cats.First()
        page.cats.Pick(S.cat)
        page.cats.Render(keep)
        S.RenderList(keep)
    end
    function S.Fill() S.Render() end
    function S.Pieces() return { page.cats, page.search, page.body } end
    function S.Stretch() page.list:Stretch() end
    -- Numbers that moved, where they stand.
    function S.Moved()
        if not page then return end
        for id, b in pairs(S.rows or {}) do Win.Parts.Count(b.value, D.Stat(id), id) end
    end
    return S
end

Stats.stats, Stats.versusstats = Stats.New("stats"), Stats.New("versusstats")
