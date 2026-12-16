-- Search results page. Matching settings are grouped into a card per page,
-- headed "Group › Page", with each card's name over its first row. The best
-- matches come first (Options.Rank) and a page shows a few rows until its
-- heading is clicked; a second click opens the page there. Each result is the
-- setting's real row, so changes apply right away. Rows are built on first use
-- and reused.

local _, DUI = ...
local W, Options, Theme = DUI.Widgets, DUI.Options, DUI.OptionsTheme
local Style = DUI.Style
local SIZE, INK = Style.SIZE, Style.INK
local C = W.COLORS
local L = DUI.L
local T = Options.Text

local Results = {}
DUI.OptionsResults = Results

Results.MAX = 60          -- rows shown at most; past that, keep typing
Results.PER_PAGE = 5      -- rows a page shows until its heading is clicked
Results.HEADING = 34      -- card heading height, down to its first row
Results.CARD_H = 22       -- a card's name over its first row

-- "Unit frames › Player", or just the page when it has the group's name.
function Results.Where(page)
    return Options.Path({ page = page })
end

-- Pages in the order their best match comes, the page on show first.
local function pageOrder(ranked, here)
    local order, byPage = {}, {}
    for _, hit in ipairs(ranked) do
        local id = hit.page.id
        if not byPage[id] then
            byPage[id] = { page = hit.page, hits = {} }
            order[#order + 1] = byPage[id]
        end
        local list = byPage[id].hits
        list[#list + 1] = hit
    end
    if here and byPage[here.id] then
        for i, p in ipairs(order) do
            if p.page.id == here.id then table.remove(order, i); table.insert(order, 1, p); break end
        end
    end
    return order
end

local function newBlock(res, onOpen)
    local b = CreateFrame("Frame", nil, res)
    b.bg = W.Round(b, "BACKGROUND")
    b.bg:SetAllPoints(b)
    W.Tint(b.bg, C.card)
    b.edge = W.Round(b, "BORDER", 0, true)
    b.edge:SetAllPoints(b)
    W.Tint(b.edge, C.cardEdge)
    b.cards = {}
    local h = CreateFrame("Button", nil, b)
    h:SetPoint("TOPLEFT", b, "TOPLEFT", W.PAD, -10)
    h:SetPoint("TOPRIGHT", b, "TOPRIGHT", -W.PAD, -10)
    h:SetHeight(18)
    h.text = W.Font(h, W.BODY, SIZE.body, C.text)
    h.text:SetPoint("LEFT", h, "LEFT", 0, 0)
    h.card = W.Font(h, W.BODY, SIZE.small, C.dim)
    h.card:SetPoint("LEFT", h.text, "RIGHT", 8, 0)
    -- How many more rows the page has than it shows.
    h.more = W.Font(h, W.BODY, SIZE.small, C.dim, "RIGHT")
    h.more:SetPoint("RIGHT", h, "RIGHT", 0, 0)
    h:SetScript("OnClick", function(self)
        if self.hidden and self.hidden > 0 then return res.Open(self.pageId) end
        onOpen(self.pageId, self.keys)
    end)
    h:SetScript("OnEnter", function(self)
        W.TextColor(self.card, C.text)
        if self.hidden and self.hidden > 0 then
            W.Tooltip(self, self.text:GetText(), string.format(L["Show all %d settings from this page."], self.all))
        else
            W.Tooltip(self, self.text:GetText(), L["Open this page at these settings."])
        end
    end)
    h:SetScript("OnLeave", function(self)
        W.TextColor(self.card, C.dim)
        W.HideTooltip()
    end)
    b.heading = h
    return b
end

-- A card's name in a block, made once and reused.
local function cardLabel(b, i)
    local fs = b.cards[i]
    if not fs then
        fs = W.Font(b, W.BODY, SIZE.small, INK.LABEL)
        fs:SetWordWrap(false)
        b.cards[i] = fs
    end
    return fs
end

-- onOpen(pageId, keys) runs when a heading opens its page.
-- res.Fill(query, width, here, hits?) lays out the results (here's page
-- first) and returns the total match count, shown or not. Pass hits if
-- Options.Search(query) was already called. res.Refresh() re-reads values.
-- res.Open(pageId) shows all of a page's rows; res.onChange() runs after.
function Results.New(parent, onOpen)
    local res = CreateFrame("Frame", nil, parent)
    res.blocks, res.rows, res.shown, res.open = {}, {}, {}, {}
    res.more = W.Font(res, W.BODY, SIZE.small, C.dim)
    res.more:SetWordWrap(true)

    local function block(i)
        res.blocks[i] = res.blocks[i] or newBlock(res, onOpen)
        return res.blocks[i]
    end

    -- Rows are keyed by page, card and item because one item table can sit
    -- on two pages (Quick actions on Home and Layout).
    local function rowFor(hit, b)
        local key = tostring(hit.page.id) .. "|" .. tostring(hit.group) .. "|" .. tostring(hit.item)
        local row = res.rows[key]
        if not row then
            row = W.Row(b, hit.page, hit.group, hit.item)
            row.inResults = true
            res.rows[key] = row
        end
        if row:GetParent() ~= b then row:SetParent(b) end
        return row
    end

    -- A module's own content is drawn for the whole page, so its block takes
    -- every column.
    local function spans(hits)
        for _, hit in ipairs(hits) do
            if hit.item.type == "custom" and not hit.item.fits then return true end
        end
        return false
    end

    function res.Fill(query, width, here, found)
        if query ~= res.query then res.open = {} end
        res.query, res.width, res.here = query, width, here
        res.shown = {}
        local hits = found or Options.Search(query)
        -- Window order, to lay each page's rows out card by card.
        local place = {}
        for i, hit in ipairs(hits) do place[hit] = i end
        local pages = pageOrder(Options.Rank(hits, query), here)
        local left = Results.MAX
        local groups = {}
        for _, p in ipairs(pages) do
            if left <= 0 then break end
            local cap = res.open[p.page.id] and left or math.min(Results.PER_PAGE, left)
            local take = {}
            for i = 1, math.min(cap, #p.hits) do take[i] = p.hits[i] end
            table.sort(take, function(a, b) return place[a] < place[b] end)
            left = left - #take
            groups[#groups + 1] = { page = p.page, hits = take, all = #p.hits }
        end
        -- The page's own columns, so a result reads at the width its card has there.
        local colW, n = W.ColumnWidth(width)
        local heights = {}
        for c = 1, n do heights[c] = 0 end
        for i, g in ipairs(groups) do
            local b = block(i)
            local whole = spans(g.hits)
            local col = 1
            for c = 2, n do
                if whole and heights[c] > heights[col] or not whole and heights[c] < heights[col] then col = c end
            end
            local top = heights[col]
            b:SetWidth(whole and width or colW)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", res, "TOPLEFT", whole and 0 or (col - 1) * (colW + W.CARD_GAP), -top)
            local h = b.heading
            h.text:SetText(Results.Where(g.page))
            W.TextColor(h.text, Theme.Section(g.page.section).color)
            h.card:SetText("")
            h.pageId, h.keys, h.all = g.page.id, {}, g.all
            h.hidden = g.all - #g.hits
            if h.hidden > 0 then
                h.more:SetText(string.format(L["%d more"], h.hidden))
                Style.InkText(h.more, "pop")
                h.more:Show()
            else
                h.more:Hide()
            end
            local y = Results.HEADING
            local lastCard, cards = nil, 0
            for _, fs in ipairs(b.cards) do fs:Hide() end
            for k, hit in ipairs(g.hits) do
                -- A pick list's rows are headed by their thing too ("Action Bar 5 · Shape").
                local pick = hit.item.pickLabel
                local cardKey = pick and (tostring(hit.group) .. pick) or hit.group
                if cardKey ~= lastCard then
                    lastCard = cardKey
                    local name = not hit.group.bare and hit.group.label or nil
                    if type(pick) == "string" and type(name) == "string" and name ~= "" then
                        name = T(pick) .. " · " .. T(name)
                    end
                    if type(name) == "string" and name ~= "" then
                        cards = cards + 1
                        local fs = cardLabel(b, cards)
                        fs:ClearAllPoints()
                        fs:SetPoint("TOPLEFT", b, "TOPLEFT", W.PAD, -(y + 4))
                        fs:SetPoint("RIGHT", b, "RIGHT", -W.PAD, 0)
                        fs:SetText(T(name))
                        fs:Show()
                        y = y + Results.CARD_H
                    end
                end
                local row = rowFor(hit, b)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -y)
                row:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, -y)
                row.line:SetShown(k > 1)
                row.Refresh()
                row.Measure()
                row:Show()
                y = y + row:GetHeight()
                if hit.item.key then h.keys[#h.keys + 1] = hit.item.key end
                res.shown[#res.shown + 1] = row
            end
            b:SetHeight(y + 6)
            b:Show()
            for c = 1, n do
                if whole or c == col then heights[c] = top + y + 6 + W.CARD_GAP end
            end
        end
        -- What's left over goes last: hiding a row that stays would take the
        -- keyboard from a box being typed in.
        local used = {}
        for _, row in ipairs(res.shown) do used[row] = true end
        for _, row in pairs(res.rows) do
            if not used[row] then row:Hide() end
        end
        for i = #groups + 1, #res.blocks do res.blocks[i]:Hide() end
        local bottom = 0
        for c = 1, n do bottom = math.max(bottom, heights[c]) end
        res.more:ClearAllPoints()
        res.more:SetPoint("TOPLEFT", res, "TOPLEFT", W.PAD, -bottom)
        res.more:SetWidth(width - 2 * W.PAD)
        -- Pages past the limit aren't listed at all; their rows are counted here.
        local away = #hits
        for _, g in ipairs(groups) do away = away - g.all end
        if away > 0 then
            res.more:SetText(string.format(L["And %d more: keep typing to narrow it down."], away))
            res.more:Show()
            bottom = bottom + 24
        else
            res.more:Hide()
        end
        res:SetSize(width, math.max(1, bottom))
        return #hits
    end

    -- Every row of one page, as many as the list holds.
    function res.Open(pageId)
        res.open[pageId] = true
        res.Fill(res.query, res.width, res.here)
        if res.onChange then res.onChange() end
    end

    function res.Refresh()
        for _, row in ipairs(res.shown) do row.Refresh() end
    end

    function res.Row(key)
        for _, row in ipairs(res.shown) do
            if row.item.key == key then return row end
        end
    end
    return res
end
