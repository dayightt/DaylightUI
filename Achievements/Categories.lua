-- The categories down the window's left side: the first page on top, two levels under it
-- with one parent open at a time, each with how much of it is done and a thin line under.

local _, DUI = ...
DUI.Achievements = DUI.Achievements or {}
local ns = DUI.Achievements
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win

local Categories = {}
ns.Categories = Categories

Categories.W = 216
Categories.PAD = 12
Categories.ROW, Categories.SUB = 29, 25
Categories.INSET, Categories.INDENT = 8, 22

local function make(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp")
    b.hi = ns.Rows.Fill(b, "BACKGROUND", Win.Parts.HI)
    b.hi:SetAllPoints(b)
    b.hi:Hide()
    b.pick = ns.Rows.Fill(b, "BORDER", Win.Parts.PICKED)
    b.pick:SetAllPoints(b)
    b.pick:Hide()
    b.pickEdge = ns.Rows.Fill(b, "BORDER", nil, 1)
    b.pickEdge:SetWidth(Win.Parts.PICK_EDGE)
    b.pickEdge:SetPoint("TOPLEFT", b.pick, "TOPLEFT", 0, 0)
    b.pickEdge:SetPoint("BOTTOMLEFT", b.pick, "BOTTOMLEFT", 0, 0)
    b.pickEdge:Hide()
    b.count = Style.Text(b, Style.SIZE.small, "RIGHT")
    b.count:SetPoint("RIGHT", b, "RIGHT", -Categories.INSET, 0)
    Style.InkText(b.count, "LABEL")
    b.name = Style.Text(b, Style.SIZE.body, "LEFT")
    b.name:SetPoint("RIGHT", b.count, "LEFT", -6, 0)
    b.name:SetWordWrap(false)
    b.bar = DUI.Widgets.Bar(b, 2)
    b.bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", Categories.INSET, 1)
    b.bar:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -Categories.INSET, 1)
    b:SetScript("OnEnter", function(self)
        Win.Parts.Light(self.hi, true)
        self.col.Tip(self)
    end)
    b:SetScript("OnLeave", function(self)
        Win.Parts.Light(self.hi, false)
        DUI.Widgets.HideTooltip()
    end)
    b:SetScript("OnClick", function(self)
        if DUI.Sound then DUI.Sound.Play("click") end
        self.col.Press(self.id)
    end)
    return b
end

-- opts: list (Data.Tree's kind), first (the first page's word, or nil), counts, onPick(id)
function Categories.New(page, opts)
    local col = CreateFrame("Frame", nil, page)
    col:SetPoint("TOPLEFT", page, "TOPLEFT", Win.EDGE, 0)
    col:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", Win.EDGE, 14)
    col:SetWidth(Categories.W)
    col.rule = Win.Parts.Rule(col, true)
    col.rule:SetPoint("TOPRIGHT", col, "TOPRIGHT", 0, 0)
    col.rule:SetPoint("BOTTOMRIGHT", col, "BOTTOMRIGHT", 0, 0)
    local host = CreateFrame("Frame", nil, col)
    host:SetPoint("TOPLEFT", col, "TOPLEFT", 0, 0)
    host:SetPoint("BOTTOMRIGHT", col, "BOTTOMRIGHT", -Categories.PAD, 0)
    col.stack = Win.Parts.Stack(host, { side = 0, top = 8, bottom = 0 })
    col.stack.wide = Categories.W - Categories.PAD

    -- An event realm can be limited to one category: then that is the whole list.
    function col.Roots()
        local roots = ns.Data.Tree(opts.list)
        local only = opts.list ~= "stats" and ns.Data.Only()
        local c = only and ns.Data.Category(opts.list, only)
        return c and { c } or roots, c ~= nil
    end
    function col.First()
        local roots, only = col.Roots()
        if opts.first and not only then return "first" end
        return roots[1] and roots[1].id or nil
    end

    function col.Tip(b)
        local c = ns.Data.Category(opts.list, b.id)
        if not (c and opts.counts and GameTooltip) then return end
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        DUI.Tips.Clear()
        DUI.Tips.Title(c.name)
        if c.id == ns.Data.FEATS then DUI.Tips.Text(FEAT_OF_STRENGTH_DESCRIPTION or L["What can no longer be earned."])
        elseif c.id == ns.Data.GUILD_FEATS then DUI.Tips.Text(GUILD_FEAT_OF_STRENGTH_DESCRIPTION or L["What can no longer be earned."])
        else
            local done, total = ns.Data.Count(c.id)
            DUI.Tips.Line(L["Earned"], ns.Rows.Pop(done) .. " / " .. total)
            if opts.theirs then DUI.Tips.Line(opts.theirs(), ns.Rows.Pop(ns.Data.TheirCount(c.id)) .. " / " .. total) end
        end
        DUI.Tips.Flush(GameTooltip)
        GameTooltip:Show()
    end

    -- A click: picks it and opens its own list; on the picked one, folds or opens it.
    function col.Press(id)
        local c = ns.Data.Category(opts.list, id)
        local top = c and (c.up or c)
        if c and not c.up and #c.kids > 0 then
            if col.picked == id and col.open == id then col.open = nil else col.open = id end
        else
            col.open = top and top.id or nil
        end
        opts.onPick(id)
        col.Render(true)
    end

    -- Shows id as the picked one, its parent open.
    function col.Pick(id)
        if col.picked == id then return end
        col.picked = id
        local c = ns.Data.Category(opts.list, id)
        col.open = c and (c.up or c).id or nil
    end

    local function row(s, id, name, isSub, done, total)
        local b = s:Piece("cat", make, isSub and Categories.SUB or Categories.ROW, 0, "cat:" .. tostring(id))
        local same = b.id == id
        b.id, b.col = id, col
        local on = col.picked == id
        Style.SetTextSize(b.name, isSub and Style.SIZE.small or Style.SIZE.body)
        b.name:SetPoint("LEFT", b, "LEFT", isSub and Categories.INDENT or Categories.INSET, 0)
        b.name:SetText(name)
        Style.InkText(b.name, (on or not isSub) and "VALUE" or "LABEL")
        local words = ""
        if done then words = ns.Rows.Pop(done) .. (total and "/" .. total or "") end
        Win.Parts.Count(b.count, words, id)
        local line = done and total and not isSub
        b.bar:SetShown(line == true)
        if line then
            DUI.Widgets.BarAccent(b.bar, 0.8)
            Style.SetBarValue(b.bar, total > 0 and done / total or 0, not same)
        end
        if on then
            Style.PaintAccent(b.pick, 0.16)
            Style.PaintAccent(b.pickEdge, 1, "VERTICAL")
        end
        b.pickEdge:SetShown(on)
        Win.Parts.PickWash(b, b.pick, on, id)
        Win.Parts.Light(b.hi, b:IsMouseOver() == true, true)
        return b
    end

    function col.Render(keep)
        local s = col.stack
        local at, spots = s:Scrolled(), keep and s:Spots() or nil
        s:Begin()
        local roots, only = col.Roots()
        local on
        if opts.first and not only then row(s, "first", opts.first) end
        local function one(c, isSub)
            local done, total
            if opts.counts then
                done, total = ns.Data.Count(c.id)
                if ns.Data.NO_TOTAL[c.id] then total = nil end
            end
            local b = row(s, c.id, c.name, isSub, done, total)
            if col.picked == c.id then on = b end
        end
        for _, c in ipairs(roots) do
            one(c, false)
            if col.open == c.id then for _, k in ipairs(c.kids) do one(k, true) end end
        end
        s:End()
        s:ScrollTo(at)
        s:Ease(spots)
        if on and col.reveal then s:Reveal(on) end
        col.reveal = nil
    end
    return col
end
