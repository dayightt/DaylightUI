-- The card down the right side of the queue pages of retail's group finder: a picture
-- with the pick's name, what it pays, your role, and the button. A page fills its body.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local L = DUI.L
local Style, W = DUI.Style, DUI.Widgets
local Parts = DUI.Win.Parts
local Retail = DUI.Lfg.Retail
local Queue = Retail.Queue

local Card = { W = 270, COVER = 96, SIDE = 14, FOOT = 12 }
Retail.Card = Card

local function flat(parent, layer, color)
    local t = parent:CreateTexture(nil, layer)
    t:SetTexture(Parts.WHITE)
    if color then DUI.Palette.Paint(t, "SetVertexColor", color, color[4] or 1) end
    return t
end

local function makeReward(parent)
    local b = CreateFrame("Button", nil, parent)
    b.hi = flat(b, "BACKGROUND", Parts.HI)
    b.hi:SetAllPoints(b)
    b.hi:Hide()
    Parts.ItemIcon(b, 28)
    b.edge:SetPoint("LEFT", b, "LEFT", 0, 0)
    Parts.FitItemIcon(b)
    b.value = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.value:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    b.name = Style.Text(b, Style.SIZE.body, "LEFT")
    b.name:SetPoint("LEFT", b.edge, "RIGHT", 8, 0)
    b.name:SetPoint("RIGHT", b.value, "LEFT", -8, 0)
    b.name:SetWordWrap(false)
    local show = Parts.ItemTip(function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        self.reward.tip(GameTooltip)
        GameTooltip:Show()
        return self.reward.link()
    end)
    b:SetScript("OnEnter", function(self) Parts.Light(self.hi, true); show(self); Parts.TryOnCursor(self) end)
    b:SetScript("OnLeave", function(self)
        Parts.Light(self.hi, false)
        Parts.TryOnLeave(self)
        self.UpdateTooltip = nil
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    b:SetScript("OnClick", function(self) Parts.ItemClick(self.reward.link) end)
    return b
end

local function makeLine(parent)
    local b = CreateFrame("Frame", nil, parent)
    b:EnableMouse(true)
    b.value = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.value:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    b.label = Style.Text(b, Style.SIZE.body, "LEFT")
    b.label:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.label:SetPoint("RIGHT", b.value, "LEFT", -8, 0)
    b.label:SetWordWrap(false)
    Style.InkText(b.label, "TEXT")
    b:SetScript("OnEnter", function(self)
        if not (self.tip and GameTooltip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        DUI.Tips.Clear()
        self.tip()
        DUI.Tips.Flush(GameTooltip)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    return b
end

-- spec: roles (Retail.Roles' spec; none: no role buttons), onGo. Returns the card: title,
-- sub, body (a Stack), warn, roles, lead, go, reason, and Cover, Reward, Line, Pay, Bonus,
-- Foot.
function Card.New(page, spec)
    local c = CreateFrame("Frame", nil, page)
    c:SetWidth(Card.W)
    c:SetPoint("TOPRIGHT", page, "TOPRIGHT", -DUI.Win.RAIL_INSET, 0)
    c:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -DUI.Win.RAIL_INSET, DUI.Win.RAIL_INSET)
    c.shade = flat(c, "BACKGROUND", DUI.Win.RAIL_SHADE)
    c.shade:SetAllPoints(c)
    c.rule = Parts.Rule(c, true)
    c.rule:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
    c.rule:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 0, 0)
    c.art = c:CreateTexture(nil, "BORDER")
    c.art:SetPoint("TOPLEFT", c, "TOPLEFT", 1, 0)
    c.art:SetPoint("TOPRIGHT", c, "TOPRIGHT", 0, 0)
    c.art:SetHeight(Card.COVER)
    c.fade = flat(c, "ARTWORK")
    c.fade:SetAllPoints(c.art)
    c.title = Style.Text(c, Style.SIZE.head, "LEFT")
    Style.InkText(c.title, "VALUE")
    c.sub = Style.Text(c, Style.SIZE.small, "LEFT")
    c.sub:SetPoint("BOTTOMLEFT", c.art, "BOTTOMLEFT", Card.SIDE, 9)
    c.sub:SetPoint("BOTTOMRIGHT", c.art, "BOTTOMRIGHT", -Card.SIDE, 9)
    c.sub:SetWordWrap(false)
    Style.InkText(c.sub, "LABEL")

    -- From the bottom up: the reason, the button, the roles, the warning.
    c.reason = Style.Text(c, Style.SIZE.small, "CENTER")
    c.reason:SetWidth(Card.W - 2 * Card.SIDE)
    c.reason:SetPoint("BOTTOM", c, "BOTTOM", 0, Card.FOOT)
    Style.InkText(c.reason, "WARN")
    c.go = W.Button(c, "", 30)
    Parts.Tone(c.go, "main")
    c.go:SetWidth(Card.W - 2 * Card.SIDE)
    c.go:SetScript("OnClick", spec.onGo)
    if spec.roles then
        c.box = Retail.Roles(c, spec.roles)
        c.box:SetWidth(Card.W - 2 * Card.SIDE)
        c.box:SetPoint("BOTTOM", c.go, "TOP", 0, 6)
        c.roles, c.lead = c.box.roles, c.box.lead
        c.head = Style.Text(c, Parts.HEAD, "LEFT")
        c.head:SetPoint("BOTTOMLEFT", c.box, "TOPLEFT", 0, 17)
        c.head:SetText(Style.Upper(L["Your role"]))
        Style.InkText(c.head, "pop")
        c.line = Parts.Rule(c)
        c.line:SetPoint("BOTTOMLEFT", c.box, "TOPLEFT", 0, 12)
        c.line:SetPoint("BOTTOMRIGHT", c.box, "TOPRIGHT", 0, 12)
        c.warn = Parts.Why(c, { warn = true })
        c.warn:SetWidth(Card.W - 2 * Card.SIDE)
        c.warn:SetPoint("BOTTOMLEFT", c.head, "TOPLEFT", 0, 12)
        c.warn:Hide()
    end

    c.holder = CreateFrame("Frame", nil, c)
    c.holder:SetPoint("TOPLEFT", c.art, "BOTTOMLEFT", 0, 0)
    c.holder:SetPoint("TOPRIGHT", c.art, "BOTTOMRIGHT", 0, 0)
    c.body = Parts.Stack(c.holder, { top = 10, bottom = 6, side = Card.SIDE })
    c.body.wide = Card.W - 2 * Card.SIDE

    -- The picture goes dark toward its foot, where the name stands.
    function c.Cover(texture, title, sub)
        local bg = Style.BACKGROUND
        c.art:SetTexture(texture)
        c.art:SetTexCoord(0, 1, 0.14, 0.86)
        c.art:SetShown(texture ~= nil)
        Style.Gradient(c.fade, "VERTICAL", bg[1], bg[2], bg[3], 1, bg[1], bg[2], bg[3], 0.1)
        c.title:SetText(title or "")
        c.sub:SetText(sub or "")
        local up = sub and 26 or 10
        c.title:ClearAllPoints()
        c.title:SetPoint("BOTTOMLEFT", c.art, "BOTTOMLEFT", Card.SIDE, up)
        c.title:SetPoint("BOTTOMRIGHT", c.art, "BOTTOMRIGHT", -Card.SIDE, up)
    end

    function c.Reward(r)
        local b = c.body:Piece("reward", makeReward, 32, 3, r.name)
        b.reward = r
        local red, green, blue = Parts.SetItemIcon(b, r.icon, r.quality)
        b.name:SetText(r.name or RETRIEVING_ITEM_INFO or "")
        b.name:SetTextColor(red, green, blue)
        b.value:SetText((r.count or 1) > 1 and DUI.Thousands(r.count) or "")
        Style.InkText(b.value, r.over and "BAD" or "pop")
        return b
    end

    function c.Line(label, value, ink, tip)
        local b = c.body:Piece("fact", makeLine, 22, 1, label)
        b.label:SetText(label)
        Style.InkText(b.label, "TEXT")
        b.value:SetText(value or "")
        Style.InkText(b.value, ink or "VALUE")
        b.tip = tip
        return b
    end

    local function money(r)
        if r.money > 0 then c.Line(L["Gold"], DUI.MoneyString(r.money), "MONEY") end
        if r.xp > 0 then c.Line(L["Experience"], DUI.Thousands(r.xp)) end
    end

    -- What it pays (Queue.Rewards).
    function c.Pay(r)
        if #r == 0 and r.money == 0 and r.xp == 0 then return end
        c.body:Section(REWARDS or L["Rewards"])
        for _, e in ipairs(r) do c.Reward(e) end
        money(r)
    end

    -- The bonus for a role in short supply, for the ones you ticked.
    function c.Bonus(id, state)
        for _, s in ipairs(Queue.Short(id)) do
            local names = {}
            for _, role in ipairs(Queue.ROLES) do if s[role] and state[role].on then names[#names + 1] = Retail.RoleName(role) end end
            if #names > 0 then
                c.body:Section(string.format(L["%s bonus"], table.concat(names, ", ")))
                for _, e in ipairs(s) do c.Reward(e) end
                money(s)
            end
        end
    end

    -- warn: the box over the roles · go: the button's words · why: what holds it back
    function c.Foot(state, warn, go, why)
        if c.box then
            c.box.Fill(state)
            Style.InkText(c.head, "pop")
            c.warn:SetShown(warn ~= nil)
            if warn then c.warn:Set(warn) end
        end
        c.go.text:SetText(go)
        c.go.SetOff(why ~= nil)
        c.reason:SetText(why or "")
        c.go:ClearAllPoints()
        local up = why and math.ceil(c.reason:GetStringHeight() or 14) + 8 or 0
        c.go:SetPoint("BOTTOM", c, "BOTTOM", 0, Card.FOOT + up)
        c.holder:ClearAllPoints()
        c.holder:SetPoint("TOPLEFT", c.art, "BOTTOMLEFT", 0, 0)
        c.holder:SetPoint("RIGHT", c, "RIGHT", 0, 0)
        c.holder:SetPoint("BOTTOM", warn and c.warn or c.head or c.go, "TOP", 0, c.box and 6 or 12)
        c.body.bar.Update()
    end
    return c
end

-- A boss: down this week, or still there.
function Card.BossState(e)
    if e.dead then return BOSS_DEAD or L["Looted"], Style.INK.OFF end
    return BOSS_ALIVE or L["Alive"], Style.INK.GOOD
end
