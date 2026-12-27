-- The first page: your points as a ring, the achievements closest to done, the newest
-- ones, the ones you track and your last 30 days. What takes a walk over every
-- achievement (Scan) fills in a moment after the first opening.

local _, DUI = ...
DUI.Achievements = DUI.Achievements or {}
local ns = DUI.Achievements
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win

local Overview = {}
ns.Overview = Overview

Overview.TOP = 46                       -- under the search
Overview.CARD, Overview.CARD_W = 140, 300
Overview.RING = 118
Overview.ALMOST, Overview.ALMOST_ROW = 3, 36
Overview.GAP, Overview.COLS = 10, 16
Overview.SPLIT = 1.25                   -- the newest beside the tracked, how much wider
Overview.TRACK_ROW, Overview.DAYS_H = 44, 58
Overview.SIDE = 92                      -- "25 of 30 steps"

local D = ns.Data
local function W() return DUI.Widgets end

local function card(parent)
    local c = CreateFrame("Frame", nil, parent)
    Style.Shell(c, { borderPx = 1, flat = true, noBevel = true, cornerPx = 0, shadowPx = 0, shadowAlpha = 0, bgAlpha = 0.27 })
    return c
end

-- "RECENT", a rule under it, and something at its right end.
local function head(parent, words, link)
    local h = CreateFrame("Frame", nil, parent)
    h:SetHeight(24)
    h.text = Style.Text(h, Style.SIZE.small, "LEFT")
    h.text:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 0, 5)
    h.count = Style.Text(h, Style.SIZE.small, "LEFT")
    h.count:SetPoint("LEFT", h.text, "RIGHT", 6, 0)
    Style.InkText(h.count, "VALUE")
    h.line = Win.Parts.Rule(h)
    h.line:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 0, 0)
    h.line:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 0, 0)
    if link then
        h.link = W().Link(h, Style.SIZE.small)
        h.link:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 0, 0)
        h.link.SetLabel(link)
    else
        h.side = Style.Text(h, Style.SIZE.small, "RIGHT")
        h.side:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 0, 5)
        Style.InkText(h.side, "LABEL")
    end
    function h.Paint()
        h.text:SetText(Style.Upper(words))
        Style.InkText(h.text, "pop")
    end
    return h
end

local function clicks(b, V)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.hi = ns.Rows.Fill(b, "BACKGROUND", Win.Parts.HI)
    b.hi:SetAllPoints(b)
    b.hi:Hide()
    b:SetScript("OnEnter", function(self)
        Win.Parts.Light(self.hi, true)
        if self.first then W().Tooltip(self, SUMMARY_ACHIEVEMENT_INCOMPLETE or L["Not earned yet"], SUMMARY_ACHIEVEMENT_INCOMPLETE_TEXT or L["Something to start with."]) end
        ns.Rows.Tell("OnEnter", self, self.a.id)
    end)
    b:SetScript("OnLeave", function(self)
        Win.Parts.Light(self.hi, false)
        W().HideTooltip()
        ns.Rows.Tell("OnLeave", self, self.a.id)
    end)
    b:SetScript("OnClick", function(self, button)
        if button == "RightButton" then return ns.Rows.Menu(self, self.a, true) end
        if ns.Rows.Modified(self.a.id) then return end
        if DUI.Sound then DUI.Sound.Play("click") end
        V.Go(D.Newest(self.a.id))
    end)
end

-- Icon, name with its reward, a bar and "25 of 30 steps".
local function makeShort(parent, V)
    local b = CreateFrame("Button", nil, parent)
    clicks(b, V)
    b.stripe = ns.Rows.Fill(b, "BACKGROUND", ns.Rows.STRIPE, -1)
    b.stripe:SetAllPoints(b)
    b.art = ns.Rows.Icon(b, 32)
    b.art:SetPoint("LEFT", b, "LEFT", ns.Rows.PAD, 0)
    b.side = Style.Text(b, Style.SIZE.small, "RIGHT")
    b.side:SetPoint("RIGHT", b, "RIGHT", -ns.Rows.PAD, 0)
    b.side:SetWidth(Overview.SIDE)
    b.side:SetWordWrap(false)
    Style.InkText(b.side, "LABEL")
    b.name = Style.Text(b, Style.SIZE.body, "LEFT")
    b.name:SetPoint("BOTTOMLEFT", b.art, "RIGHT", ns.Rows.GAP, 0)
    b.name:SetWordWrap(false)
    b.tag = ns.Rows.Tag(b, b.name)
    b.bar = W().Bar(b, 4)
    b.bar:SetPoint("TOPLEFT", b.art, "RIGHT", ns.Rows.GAP, -5)
    b.bar:SetPoint("RIGHT", b.side, "LEFT", -ns.Rows.GAP, 0)
    function b.Set(a, i)
        b.a = a
        b.stripe:SetShown(i % 2 == 0)
        b.art.Set(a.icon, true)
        local p = D.Progress(a.id)
        b.side:SetText(p and D.ProgressWords(p) or "")
        local w = b:GetWidth()
        w = (type(w) == "number" and w > 0 and w or 340) - 2 * ns.Rows.PAD - 32 - 2 * ns.Rows.GAP - Overview.SIDE
        ns.Rows.Room(b.name, a.name, math.max(40, w - b.tag.For(a)))
        b.bar:SetShown(p ~= nil)
        if p then
            W().BarAccent(b.bar)
            Style.SetBarValue(b.bar, p.share, b.was ~= a.id)
        end
        b.was = a.id
    end
    return b
end

function Overview.New(page, V)
    local O = { page = page }
    local guild = V.list == "guild"

    local mine = card(page)
    mine:SetSize(Overview.CARD_W, Overview.CARD)
    mine:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -Overview.TOP)
    O.ring = W().Ring(mine, Overview.RING)
    O.ring:SetPoint("LEFT", mine, "LEFT", 12, 0)
    O.points = Style.Text(O.ring.top, 22, "CENTER")
    O.points:SetPoint("BOTTOM", O.ring.top, "CENTER", 0, -4)
    Style.InkText(O.points, "VALUE")
    O.word = Style.Text(O.ring.top, Style.SIZE.small, "CENTER")
    O.word:SetPoint("TOP", O.points, "BOTTOM", 0, -2)
    O.word:SetText(L["points"])
    Style.InkText(O.word, "LABEL")
    local function fact(words, y)
        local l = Style.Text(mine, Style.SIZE.small, "LEFT")
        l:SetPoint("TOPLEFT", O.ring, "RIGHT", 16, y)
        l:SetText(words)
        Style.InkText(l, "LABEL")
        local v = Style.Text(mine, Style.SIZE.title, "LEFT")
        v:SetPoint("TOPLEFT", l, "BOTTOMLEFT", 0, -2)
        Style.InkText(v, "LABEL")
        return v
    end
    O.earned = fact(L["Earned"], 42)
    O.month = fact(L["This month"], -4)

    local almost = card(page)
    almost:SetPoint("TOPLEFT", mine, "TOPRIGHT", Overview.GAP, 0)
    almost:SetPoint("BOTTOMRIGHT", page, "TOPRIGHT", 0, -Overview.TOP - Overview.CARD)
    O.almost = head(almost, L["Almost there"], L["Show all"])
    O.almost:SetPoint("TOPLEFT", almost, "TOPLEFT", 10, -2)
    O.almost:SetPoint("TOPRIGHT", almost, "TOPRIGHT", -10, -2)
    O.almost.link:SetScript("OnClick", function() V.Category("close") V.page.cats.Render(true) end)
    O.close = {}
    for i = 1, Overview.ALMOST do
        local b = makeShort(almost, V)
        b:SetHeight(Overview.ALMOST_ROW)
        b:SetPoint("TOPLEFT", O.almost, "BOTTOMLEFT", 0, -2 - (i - 1) * Overview.ALMOST_ROW)
        b:SetPoint("TOPRIGHT", O.almost, "BOTTOMRIGHT", 0, -2 - (i - 1) * Overview.ALMOST_ROW)
        O.close[i] = b
    end
    O.wait = Style.Text(almost, Style.SIZE.body, "CENTER")
    O.wait:SetPoint("CENTER", almost, "CENTER", 0, -8)
    Style.InkText(O.wait, "LABEL")

    O.recentHead = head(page, L["Recent"])
    O.recentHead:SetPoint("TOPLEFT", mine, "BOTTOMLEFT", 0, -6)
    O.none = Style.Text(page, Style.SIZE.body, "LEFT")
    O.none:SetPoint("TOPLEFT", O.recentHead, "BOTTOMLEFT", ns.Rows.PAD, -12)
    Style.InkText(O.none, "LABEL")
    O.recent = {}
    O.trackHead = head(page, L["Tracking"])
    O.trackHead:SetPoint("TOPRIGHT", almost, "BOTTOMRIGHT", 0, -6)
    O.tracked = {}
    O.trackNone = Style.Text(page, Style.SIZE.body, "LEFT")
    O.trackNone:SetPoint("TOPLEFT", O.trackHead, "BOTTOMLEFT", ns.Rows.PAD, -12)
    O.trackNone:SetPoint("RIGHT", O.trackHead, "RIGHT", -ns.Rows.PAD, 0)
    O.trackNone:SetWordWrap(true)
    Style.InkText(O.trackNone, "LABEL")
    O.daysHead = head(page, guild and L["The guild's days"] or L["Your days"])
    O.daysHead.side:SetText(L["last 30 days"])
    O.days = W().DayBars(page, Overview.DAYS_H, { accent = true, tip = function(x)
        DUI.Tips.Title(x.date)
        DUI.Tips.Line(L["Achievements earned"], ns.Rows.Pop(x.net))
    end })
    O.days:SetPoint("TOPLEFT", O.daysHead, "BOTTOMLEFT", 0, -4)
    O.days:SetPoint("TOPRIGHT", O.daysHead, "BOTTOMRIGHT", 0, -4)

    local function sizes()
        local w, h = page:GetWidth(), page:GetHeight()
        local f = page.win
        if type(w) ~= "number" or w <= 0 then w = ns.Window.W - 2 * Win.EDGE - ns.Categories.W - Win.EDGE end
        if type(h) ~= "number" or h <= 0 then h = ns.Window.H - Win.HEADER - 15 end
        w = w + Win.GoalGrowth(page)
        if f and f.goalH then
            local now = f:GetHeight()
            if type(now) == "number" and now > 0 then h = h + f.goalH - now end
        end
        return w, h - Overview.TOP - Overview.CARD - 6 - 24 - 4
    end

    local function wide()
        local w, room = sizes()
        local left = math.floor((w - Overview.COLS) * Overview.SPLIT / (Overview.SPLIT + 1))
        O.recentHead:SetWidth(left)
        O.trackHead:SetWidth(w - Overview.COLS - left)
        return left, room, w - Overview.COLS - left
    end

    local function recent(left, room)
        local r = ns.Scan.Of(V.list)
        local list, first = D.Recent(guild), false
        -- The walk knows more of them than the game's own short list.
        if r then
            local seen = {}
            for _, a in ipairs(list) do seen[a.id] = true end
            for _, a in ipairs(r.newest) do if not seen[a.id] then list[#list + 1] = a end end
        end
        if #list == 0 then list, first = D.Suggested(guild), true end
        O.none:SetText(first and #list == 0 and L["No achievements yet."] or "")
        O.recentHead.count:SetText("")
        local fit = math.max(1, math.floor(room / ns.Rows.SHORT))
        for i = 1, math.max(#O.recent, math.min(fit, #list)) do
            local a = i <= fit and list[i] or nil
            local b = O.recent[i]
            if a and not b then
                b = CreateFrame("Button", nil, page)
                clicks(b, V)
                ns.Rows.Make(b)
                b:SetHeight(ns.Rows.SHORT)
                O.recent[i] = b
            end
            if b then b:SetShown(a ~= nil) end
            if a then
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", O.recentHead, "BOTTOMLEFT", 0, -4 - (i - 1) * ns.Rows.SHORT)
                b:SetWidth(left)
                b.first = first
                ns.Rows.Paint(b, a, { index = i, tracked = false })
            end
        end
    end

    local function tracked(room, width)
        local ids = D.TrackedIDs()
        local list = {}
        for _, id in ipairs(ids) do
            local a = D.Info(id)
            if a and a.guild == guild then list[#list + 1] = a end
        end
        O.trackHead.count:SetText(#ids .. " / " .. D.MaxTracked())
        local free = room - 24 - 6 - Overview.DAYS_H - 4
        local fit = math.max(1, math.floor(free / Overview.TRACK_ROW))
        local shown = math.min(fit, #list)
        O.trackNone:SetText(shown == 0 and L["Track an achievement and it shows here with its progress."] or "")
        for i = 1, math.max(#O.tracked, shown) do
            local a = i <= shown and list[i] or nil
            local b = O.tracked[i]
            if a and not b then
                b = makeShort(page, V)
                b:SetHeight(Overview.TRACK_ROW)
                b:SetPoint("TOPLEFT", O.trackHead, "BOTTOMLEFT", 0, -4 - (i - 1) * Overview.TRACK_ROW)
                O.tracked[i] = b
            end
            if b then b:SetShown(a ~= nil) end
            if a then
                b:SetWidth(width)
                b.Set(a, i)
            end
        end
        O.daysHead:ClearAllPoints()
        O.daysHead:SetPoint("TOPLEFT", O.trackHead, "BOTTOMLEFT", 0, -4 - math.max(1, shown) * Overview.TRACK_ROW - 4)
        O.daysHead:SetWidth(width)
    end

    local function days(r)
        local list, today = {}, ns.Scan.Today()
        for i = today - ns.Scan.DAYS + 1, today do
            list[#list + 1] = { net = r and r.days[i] or 0, date = date("%x", i * 86400 + 43200) }
        end
        O.days.Set(list)
    end

    function O.Render(keep)
        local r = ns.Scan.Of(V.list)
        for _, h in ipairs({ O.almost, O.recentHead, O.trackHead, O.daysHead }) do h.Paint() end
        local points = D.Points(guild)
        DUI.Motion.CountTo(O.points, points, D.Big)
        local done, total = D.Totals(guild)
        O.ring.Set(total > 0 and done / total or 0)
        O.earned:SetText(ns.Rows.Pop(D.Big(done)) .. Win.Parts.Hex(Style.INK.LABEL) .. " / " .. D.Big(total) .. "|r")
        O.month:SetText(r and r.points and ns.Rows.Pop("+" .. D.Big(r.points)) or "...")
        local close = r and r.close
        local list = close or {}
        for i, b in ipairs(O.close) do
            local x = list[i]
            b:SetShown(x ~= nil)
            if x then b.Set(x.a, i) end
        end
        O.wait:SetText(#list == 0 and (close and L["Nothing close to done yet."] or L["Looking through your achievements..."]) or "")
        O.almost.link:SetShown(#list > Overview.ALMOST)
        local left, room, width = wide()
        recent(left, room)
        tracked(room, width)
        days(r)
    end
    -- While the grip drags: the widths only; the rest follows when it stops.
    function O.Stretch() wide() end
    return O
end
