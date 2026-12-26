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
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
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

-- spec: roles (Retail.Roles' spec; none: no role buttons), onGo, plain (no heading over
-- the roles), slot (room this high between the roles and the button), side (a second
-- button: text, width, onClick), under (room this high under the button), over (a frame
-- this high above the roles, c.over). Returns the card: title,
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
    local foot = Card.FOOT + (spec.under or 0)
    c.reason:SetPoint("BOTTOM", c, "BOTTOM", 0, foot)
    Style.InkText(c.reason, "WARN")
    c.go = W.Button(c, "", 30)
    Parts.Tone(c.go, "main")
    c.go:SetWidth(Card.W - 2 * Card.SIDE)
    c.go:SetScript("OnClick", spec.onGo)
    if spec.roles then
        c.box = Retail.Roles(c, spec.roles)
        c.box:SetWidth(Card.W - 2 * Card.SIDE)
        c.roles, c.lead = c.box.roles, c.box.lead
        if not spec.plain then
            c.head = Style.Text(c, Parts.HEAD, "LEFT")
            c.head:SetPoint("BOTTOMLEFT", c.box, "TOPLEFT", 0, 17)
            c.head:SetText(Style.Upper(L["Your role"]))
            c.line = Parts.Rule(c)
            c.line:SetPoint("BOTTOMLEFT", c.box, "TOPLEFT", 0, 12)
            c.line:SetPoint("BOTTOMRIGHT", c.box, "TOPRIGHT", 0, 12)
        end
        c.warn = Parts.Why(c, { warn = true })
        c.warn:SetWidth(Card.W - 2 * Card.SIDE)
        c.warn:SetPoint("BOTTOMLEFT", c.head or c.box, "TOPLEFT", 0, 12)
        c.warn:Hide()
    end

    if spec.over then
        c.over = CreateFrame("Frame", nil, c)
        c.over:SetSize(Card.W - 2 * Card.SIDE, spec.over)
        c.over:SetPoint("BOTTOMLEFT", c.head or c.box, "TOPLEFT", 0, 16)
    end
    if spec.slot then
        c.slot = CreateFrame("Frame", nil, c)
        c.slot:SetSize(Card.W - 2 * Card.SIDE, spec.slot)
    end
    if spec.side then
        c.side = W.Button(c, spec.side.text, 30)
        c.side:SetWidth(spec.side.width)
        c.side:SetPoint("BOTTOMLEFT", c.go, "BOTTOMRIGHT", 8, 0)
        c.side:SetMotionScriptsWhileDisabled(true)
        c.side:SetScript("OnClick", spec.side.onClick)
    end
    -- What stands over the button: the slot while it is wanted, then the roles.
    function c.Slot(on, side)
        if c.slot then
            c.slot:SetShown(on)
            c.slot:ClearAllPoints()
            c.slot:SetPoint("BOTTOMLEFT", c.go, "TOPLEFT", 0, 8)
        end
        if c.side then
            c.side:SetShown(side)
            c.aside = side and spec.side.width + 8 or 0
            c.go:SetWidth(Card.W - 2 * Card.SIDE - c.aside)
        end
        if c.box then
            c.box:ClearAllPoints()
            c.box:SetPoint("BOTTOMLEFT", on and c.slot or c.go, "TOPLEFT", 0, on and 10 or 6)
        end
    end
    c.Slot(false, false)

    c.holder = CreateFrame("Frame", nil, c)
    c.holder:SetPoint("TOPLEFT", c.art, "BOTTOMLEFT", 0, 0)
    c.holder:SetPoint("TOPRIGHT", c.art, "BOTTOMRIGHT", 0, 0)
    c.body = Parts.Stack(c.holder, { top = 10, bottom = 6, side = Card.SIDE })
    c.body.wide = Card.W - 2 * Card.SIDE

    -- A strip as wide as the card out of one of the game's atlas pictures.
    local function strip(atlas)
        local a = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
        c.art:SetAtlas(atlas)
        if not (a and a.height and a.height > 0) then return end
        local l, r, t, b = a.leftTexCoord, a.rightTexCoord, a.topTexCoord, a.bottomTexCoord
        local part = math.min(1, a.width * Card.COVER / Card.W / a.height)
        local from = t + (b - t) * (1 - part) * 0.3
        c.art:SetTexCoord(l, r, from, from + (b - t) * part)
    end

    -- The picture goes dark toward its foot, where the name stands. texture: a file, or
    -- { atlas = name }. part: the part of the file to show, { left, right, top, bottom }.
    function c.Cover(texture, title, sub, part)
        local bg = Style.BACKGROUND
        if type(texture) == "table" then strip(texture.atlas)
        else
            c.art:SetTexture(texture)
            if part then c.art:SetTexCoord(unpack(part)) else c.art:SetTexCoord(0, 1, 0.14, 0.86) end
        end
        c.art:SetShown(texture ~= nil)
        Style.Gradient(c.fade, "VERTICAL", bg[1], bg[2], bg[3], 1, bg[1], bg[2], bg[3], 0.1)
        Retail.Groups.Say(c.title, title or "")
        Style.InkText(c.title, "VALUE")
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
        if r.money > 0 then c.Line(L["Gold"], DUI.MoneyString(r.money), "MONEY", function() DUI.Tips.Title(LFG_TOOLTIP_MONEY_REWARD or L["Gold"]) end) end
        if r.xp > 0 then c.Line(L["Experience"], DUI.Thousands(r.xp)) end
    end

    -- What it pays (Queue.Rewards). text: the sentence that says when.
    function c.Pay(r, text)
        if #r == 0 and r.money == 0 and r.xp == 0 then return end
        c.body:Section(REWARDS or L["Rewards"])
        if text then c.body:Text(text, { size = Style.SIZE.small, color = Style.INK.LABEL }) end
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

    -- warn: the box over the roles · go: the button's words · why: what holds it back ("":
    -- no words for it) · note: a line under a button that is on
    function c.Foot(state, warn, go, why, note)
        if c.box then
            c.box.Fill(state)
            if c.head then Style.InkText(c.head, "pop") end
            c.warn:SetShown(warn ~= nil)
            if warn then c.warn:Set(warn) end
        end
        c.go.text:SetText(go)
        c.go.SetOff(why ~= nil)
        local under = why or note or ""
        c.reason:SetText(under)
        Style.InkText(c.reason, why and "WARN" or "LABEL")
        c.go:ClearAllPoints()
        local up = under ~= "" and math.ceil(c.reason:GetStringHeight() or 14) + 8 or 0
        c.go:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", Card.SIDE, foot + up)
        c.holder:ClearAllPoints()
        c.holder:SetPoint("TOPLEFT", c.art, "BOTTOMLEFT", 0, 0)
        c.holder:SetPoint("RIGHT", c, "RIGHT", 0, 0)
        c.holder:SetPoint("BOTTOM", warn and c.warn or c.over and c.over:IsShown() and c.over or c.head or c.box and c.box:IsShown() and c.box
            or c.slot and c.slot:IsShown() and c.slot or c.go, "TOP", 0, c.box and 6 or 12)
        c.body.bar.Update()
    end
    return c
end

-- A card about a person: their class where the picture goes, the name and a line beside it.
-- c.Place() puts the two texts there again.
function Card.Person(c)
    c.art:SetHeight(58)
    c.art:Hide()
    c.fade:Hide()
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(36, 36)
    c.icon:SetPoint("TOPLEFT", c, "TOPLEFT", Card.SIDE, -14)
    c.title:SetWordWrap(false)
    function c.Place()
        c.title:ClearAllPoints()
        c.title:SetPoint("BOTTOMLEFT", c.icon, "RIGHT", 9, 0)
        c.title:SetPoint("BOTTOMRIGHT", c, "TOPRIGHT", -Card.SIDE, -32)
        c.sub:ClearAllPoints()
        c.sub:SetPoint("TOPLEFT", c.icon, "RIGHT", 9, -3)
        c.sub:SetPoint("RIGHT", c, "RIGHT", -Card.SIDE, 0)
    end
    c.Place()
end

-- Someone's class picture, or a plain one while the game hasn't said the class.
function Card.ClassArt(tex, class, spec)
    if not class then
        tex:SetTexture(DUI.MEDIA .. "ui-chat.png")
        tex:SetTexCoord(0, 1, 0, 1)
        return
    end
    local file, l, r, t, b = Style.ClassIcon(class, spec)
    tex:SetTexture(file)
    tex:SetTexCoord(l or 0, r or 1, t or 0, b or 1)
end

-- A boss: down this week, or still there.
function Card.BossState(e)
    if e.dead then return BOSS_DEAD or L["Looted"], Style.INK.OFF end
    return BOSS_ALIVE or L["Alive"], Style.INK.GOOD
end
