-- What an achievement looks like in the window: its icon, its points on a shield, the row
-- in a list, its tooltips, and what a click on it does (link, track, menu).

local _, DUI = ...
DUI.Achievements = DUI.Achievements or {}
local ns = DUI.Achievements
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win

local Rows = {}
ns.Rows = Rows

Rows.H, Rows.SHORT, Rows.ICON = 52, 46, 34
Rows.SHIELD_W, Rows.SHIELD_H = 32, 34
Rows.SHIELD = DUI.MEDIA .. "ach-shield.png"
Rows.PAD, Rows.GAP = 8, 10
Rows.STRIPE = { 1, 1, 1, 0.02 }
Rows.TODO_ICON = 0.6             -- how bright an icon not earned yet is
Rows.TODO_SHIELD = { 0.169, 0.157, 0.133 }
Rows.REWARD_EDGE = { 0.353, 0.271, 0.133 }
Rows.DATE_W = 92                 -- a date column when comparing

local function W() return DUI.Widgets end
local function hex(c) return Win.Parts.Hex(c) end
function Rows.Pop(n) return hex({ Style.Pop() }) .. tostring(n) .. "|r" end

function Rows.Fill(parent, layer, c, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(Win.Parts.WHITE)
    if c then DUI.Palette.Paint(t, "SetVertexColor", c, c[4] or 1) end
    return t
end

-- Icon: a dark edge, a warm rim, the picture. Not earned: gray and dim.
function Rows.Icon(parent, size)
    local i = CreateFrame("Frame", nil, parent)
    i:SetSize(size, size)
    i:EnableMouse(false)
    i.rim = Rows.Fill(i, "BACKGROUND", Style.BAND_LIT)
    i.rim:SetPoint("TOPLEFT", i, "TOPLEFT", -1, 1)
    i.rim:SetPoint("BOTTOMRIGHT", i, "BOTTOMRIGHT", 1, -1)
    i.edge = Rows.Fill(i, "BORDER", Style.BORDER)
    i.edge:SetAllPoints(i)
    i.tex = i:CreateTexture(nil, "ARTWORK")
    i.tex:SetPoint("TOPLEFT", i, "TOPLEFT", 1, -1)
    i.tex:SetPoint("BOTTOMRIGHT", i, "BOTTOMRIGHT", -1, 1)
    Style.CropIcon(i.tex)
    function i.Set(texture, done)
        i.tex:SetTexture(texture)
        i.tex:SetDesaturated(not done)
        local k = done and 1 or Rows.TODO_ICON
        i.tex:SetVertexColor(k, k, k, 1)
    end
    return i
end

-- The accent down a shape, its first color on top.
function Rows.Accent(tex)
    local a, b = Style.AccentPair()
    if not a then
        a = { Style.Accent() }
        b = a
    end
    tex:SetVertexColor(1, 1, 1, 1)
    Style.Gradient(tex, "VERTICAL", b[1], b[2], b[3], 1, a[1], a[2], a[3], 1)
end

-- The points on a shield, in the accent once earned. Hovering says whose it is.
function Rows.Shield(parent)
    local s = CreateFrame("Button", nil, parent)
    s:SetSize(Rows.SHIELD_W, Rows.SHIELD_H)
    s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    s.tex = s:CreateTexture(nil, "ARTWORK")
    s.tex:SetTexture(Rows.SHIELD)
    s.tex:SetAllPoints(s)
    s.text = Style.Text(s, Style.SIZE.body, "CENTER")
    s.text:SetPoint("CENTER", s, "CENTER", 0, 2)
    function s.Set(a, points, done)
        s.a = a
        s.text:SetText(points > 0 and tostring(points) or "")
        if done then
            Rows.Accent(s.tex)
            Style.InkText(s.text, "VALUE")
        else
            local c = Rows.TODO_SHIELD
            Style.Gradient(s.tex, "VERTICAL", c[1], c[2], c[3], 1, c[1], c[2], c[3], 1)
            Style.InkText(s.text, "LABEL")
        end
    end
    s:SetScript("OnEnter", function(self)
        if parent.hi then Win.Parts.Light(parent.hi, true) end
        Rows.ShieldTip(self, self.a)
    end)
    s:SetScript("OnLeave", function()
        if parent.hi then Win.Parts.Light(parent.hi, parent:IsMouseOver() == true) end
        W().HideTooltip()
    end)
    s:SetScript("OnClick", function(_, button) parent:Click(button) end)
    return s
end

local function names(list)
    for i = 1, #list, 2 do DUI.Tips.Line(list[i], list[i + 1] or "") end
end

-- Who earned it: the warband, this character or not, the guild's members.
function Rows.WhoTip(a)
    local T, D = DUI.Tips, ns.Data
    if a.guild then
        local list, steps = D.Members(a), D.StepMembers(a)
        if list then
            T.Text(GUILD_ACHIEVEMENT_EARNED_BY or L["Earned by:"], Style.INK.VALUE)
            names(list)
        elseif steps then
            T.Text(a.warband and (GUILD_ACHIEVEMENT_EARNED_BY or L["Earned by:"]) or INCOMPLETE or L["Incomplete"], Style.INK.VALUE)
            for _, s in ipairs(steps) do T.Line(s.text, s.who, Style.INK.GOOD) end
        end
        return
    end
    if D.AccountWide(a) then
        T.Text(a.done and (ACCOUNT_WIDE_ACHIEVEMENT_COMPLETED or L["Earned by your warband"]) or ACCOUNT_WIDE_ACHIEVEMENT or L["Your whole warband earns this together"])
    elseif type(a.by) == "string" and a.by ~= "" then
        T.Text(ACCOUNT_WIDE_ACHIEVEMENT_COMPLETED or L["Earned by your warband"])
        T.Text(string.format(a.mine and (ACHIEVEMENT_COMPLETED_BY or L["Earned by %s"]) or ACHIEVEMENT_NOT_COMPLETED_BY or L["Not earned by %s"],
            DUI.UnitName("player") or ""))
    else
        T.Text(CHARACTER_ACHIEVEMENT_DESCRIPTION or L["Each character earns this"])
    end
end

local tipOwner, tipFor
function Rows.ShieldTip(owner, a)
    if not (a and GameTooltip) or a.stat then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    DUI.Tips.Clear()
    DUI.Tips.Title(a.name)
    Rows.WhoTip(a)
    DUI.Tips.Flush(GameTooltip)
    GameTooltip:Show()
    tipOwner, tipFor = owner, a
end
-- The guild's names came from the server while the mouse waits on it.
function Rows.MembersCame(id)
    if tipFor and tipFor.id == id and tipOwner:IsVisible() and GameTooltip:IsOwned(tipOwner) then Rows.ShieldTip(tipOwner, tipFor) end
end

-- An achievement's own hover, for a step or a stage: name, date, what it asks.
function Rows.Tip(owner, a, steps)
    if not (a and GameTooltip) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local T = DUI.Tips
    T.Clear()
    T.Title(a.name)
    local date = a.done and ns.Data.Date(a)
    if date then T.Sub(string.format(ACHIEVEMENT_META_COMPLETED_DATE or L["Earned %s"], date)) end
    if a.text ~= "" then T.Text(a.text) end
    if steps then
        for _, s in ipairs(ns.Data.Steps(a.id)) do
            if s.text ~= "" then T.Text(s.text, s.done and Style.INK.GOOD or Style.INK.LABEL)
            elseif s.need then T.Line(s.words or (s.have .. "/" .. s.need)) end
        end
    end
    T.Flush(GameTooltip)
    GameTooltip:Show()
end

-- Other addons hang their own lines on these, as on the game's rows.
function Rows.Tell(event, b, id)
    if type(EventRegistry) == "table" and EventRegistry.TriggerEvent then
        DUI.SafeCall(EventRegistry.TriggerEvent, EventRegistry, "AchievementFrameAchievement." .. event, b, id)
    end
end

-- A click with a key held, the game's way: link it in chat, else follow it. true when used.
function Rows.Modified(id)
    if type(IsModifiedClick) ~= "function" or not IsModifiedClick() then return false end
    if IsModifiedClick("CHATLINK") and ns.Data.Link(id) then return true end
    if IsModifiedClick("QUESTWATCHTOGGLE") then
        ns.Data.ToggleTracked(id)
        return true
    end
    return false
end

function Rows.CopyLink(a)
    W().Ask({ key = "achievementLink", text = L["Press Ctrl+C to copy the Wowhead link"], yes = CLOSE or L["Close"], no = false,
        input = { initial = ns.Data.Web(a.id), locked = true } })
end

-- The menu behind the dots and a right-click.
function Rows.Menu(owner, a, atCursor)
    local keys, values = {}, {}
    local function add(key, text) keys[#keys + 1] = key; values[key] = text end
    if ns.Data.Trackable(a) then add("track", ns.Data.Tracked(a.id) and (UNTRACK_ACHIEVEMENT or L["Stop tracking"]) or L["Track"]) end
    add("link", L["Link in chat"])
    add("web", L["Copy Wowhead link"])
    W().OpenMenu(owner, keys, values, nil, function(key)
        if key == "track" then ns.Data.ToggleTracked(a.id)
        elseif key == "link" then ns.Data.Share(a.id, owner)
        else Rows.CopyLink(a) end
    end, nil, { atCursor = atCursor })
end

-- The reward's word beside a name.
function Rows.Tag(parent, name)
    local t = W().Tag(parent)
    Style.SetTextSize(t.text, Style.SIZE.tiny)
    t:SetPoint("LEFT", name, "RIGHT", 6, 0)
    function t.For(a)
        local r = ns.Data.Reward(a)
        t:SetShown(r ~= nil)
        if r then t.Set(r.tag, Style.INK.WARN, Rows.REWARD_EDGE) end
        return r and t:GetWidth() + 6 or 0
    end
    return t
end

-- How wide a text is on its own, so what follows it sits right behind.
function Rows.Room(fs, words, most)
    fs:SetWidth(0)
    fs:SetText(words)
    local w = fs:GetStringWidth()
    if type(w) ~= "number" or w <= 0 then w = most end
    fs:SetWidth(math.max(1, math.min(math.ceil(w) + 1, most)))
end

-- What a list row is made of, on b.
function Rows.Make(b)
    b.stripe = Rows.Fill(b, "BACKGROUND", Rows.STRIPE, -1)
    b.stripe:SetAllPoints(b)
    b.pickEdge = Rows.Fill(b, "BORDER", nil, 1)
    b.pickEdge:SetWidth(Win.Parts.PICK_EDGE)
    if b.pick then
        b.pickEdge:SetPoint("TOPLEFT", b.pick, "TOPLEFT", 0, 0)
        b.pickEdge:SetPoint("BOTTOMLEFT", b.pick, "BOTTOMLEFT", 0, 0)
    end
    b.pickEdge:Hide()
    b.art = Rows.Icon(b, Rows.ICON)
    b.art:SetPoint("LEFT", b, "LEFT", Rows.PAD, 0)
    b.shield = Rows.Shield(b)
    b.shield:SetPoint("RIGHT", b, "RIGHT", -Rows.PAD, 0)
    b.side = Style.Text(b, Style.SIZE.small, "RIGHT")
    b.side:SetPoint("RIGHT", b.shield, "LEFT", -Rows.GAP, 0)
    b.side:SetWordWrap(false)
    b.name = Style.Text(b, Style.SIZE.body, "LEFT")
    b.name:SetWordWrap(false)
    b.text = Style.Text(b, Style.SIZE.small, "LEFT")
    b.text:SetWordWrap(false)
    b.text:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -3)
    Style.InkText(b.text, "LABEL")
    b.tag = Rows.Tag(b, b.name)
    b.bar = W().Bar(b, 3)
    b.bar:SetPoint("TOPLEFT", b.text, "BOTTOMLEFT", 0, -4)
end

-- One achievement on a row. o: { index, words (instead of its text), tracked, who (the
-- compared player's side: { mine, theirs }) }
function Rows.Paint(b, a, o)
    b.a = a
    b.stripe:SetShown(o.index % 2 == 0)
    b.art.Set(a.icon, a.done)
    b.shield.Set(a, ns.Data.ChainPoints(a), a.done)
    Style.InkText(b.name, a.done and "VALUE" or "LABEL")
    local p = not a.done and not o.who and ns.Data.Progress(a.id) or nil
    if p and p.share <= 0 then p = nil end
    local side = {}
    if a.done then side[1] = ns.Data.Date(a) elseif p then side[1] = Rows.Pop(math.floor(p.share * 100) .. "%") end
    if o.tracked then side[#side + 1] = Rows.Pop(L["Tracked"]) end
    if o.who then side = {} end
    b.side:SetText(table.concat(side, "  "))
    Style.InkText(b.side, "LABEL")
    local sw = b.side:GetStringWidth()
    sw = type(sw) == "number" and sw > 0 and math.ceil(sw) + Rows.GAP or 0
    local x = Rows.PAD + Rows.ICON + Rows.GAP
    local w = b:GetWidth()
    if type(w) ~= "number" or w <= 0 then w = 520 end
    local room = w - x - Rows.PAD - Rows.SHIELD_W - Rows.GAP - (o.who and 2 * Rows.DATE_W + 6 or 0) - sw
    b.name:ClearAllPoints()
    b.name:SetPoint("TOPLEFT", b, "LEFT", x, p and 20 or 16)
    local tag = b.tag.For(a)
    Rows.Room(b.name, a.name, math.max(40, room - tag))
    b.text:SetWidth(math.max(40, room))
    b.text:SetText(o.words or a.text)
    b.bar:SetShown(p ~= nil)
    if p then
        b.bar:SetWidth(math.max(40, room))
        W().BarAccent(b.bar)
        Style.SetBarValue(b.bar, p.share, b.barFor ~= a.id)
    end
    b.barFor = a.id
end
