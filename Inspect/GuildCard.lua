-- The inspected player's guild on retail: its name in the header is a link, and a click
-- opens a small card with the tabard, realm, faction, members and achievement points.

local _, DUI = ...
DUI.Inspect = DUI.Inspect or {}
local ns = DUI.Inspect
if not DUI.IS_RETAIL then ns.GuildCard = false; return end   -- false, not missing: Module.lua lists it
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win
local W = DUI.Widgets
local secret = DUI.IsSecret

local Card = {}
ns.GuildCard = Card

Card.W, Card.PAD = 290, 14
Card.CREST_W, Card.CREST_H = 58, 70
Card.RIM = 2
Card.ROW = 20
Card.UNDER = 10          -- below the name it hangs from
Card.MASK = DUI.MEDIA .. "shape-shield.png"

local function big(n) return type(BreakUpLargeNumbers) == "function" and BreakUpLargeNumbers(n) or tostring(n) end
local function word(v) return type(v) == "string" and not secret(v) and v ~= "" and v or nil end
local function num(v) return type(v) == "number" and not secret(v) and v or nil end

-- { name, realm, faction, members, points }: whatever the client knows so far.
function Card.Read(unit)
    local out = { name = ns.Window.guild }
    local C = C_PaperDollInfo
    if type(C) == "table" and type(C.GetInspectGuildInfo) == "function" then
        local ok, points, members, _, realm = DUI.SafeReturn(C.GetInspectGuildInfo, unit)
        if ok then out.points, out.members, out.realm = num(points), num(members), word(realm) end
    end
    local _, faction = UnitFactionGroup(unit)
    out.faction = word(faction)
    return out
end

local function masked(card, tex)
    local m = card.head:CreateMaskTexture()
    m:SetTexture(Card.MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(tex)
    tex:AddMaskTexture(m)
end

local function build(f)
    -- Under the card and over the window: a click beside the card closes it.
    local view = CreateFrame("Button", nil, f)
    Card.view = view
    view:SetAllPoints(f)
    view:SetFrameLevel(f:GetFrameLevel() + 80)
    view:SetScript("OnClick", Card.Close)
    Win.Keys(view, function(key)
        if key ~= "ESCAPE" then return false end
        Card.Close()
        return true
    end)
    view:HookScript("OnHide", function() Win.KeysOn(view, false) end)
    f:HookScript("OnHide", function() view:Hide() end)
    DUI.Pad.Follow(view, Card.Close)
    view:Hide()

    local card = CreateFrame("Frame", nil, view)
    view.card = card
    card:EnableMouse(true)
    card:SetClampedToScreen(true)
    card.shell = Style.Shell(card, { bgAlpha = 1 })
    card.head = CreateFrame("Frame", nil, card)
    card.head:SetAllPoints(card)
    card.rim = card.head:CreateTexture(nil, "BACKGROUND")
    card.rim:SetTexture("Interface\\Buttons\\WHITE8X8")
    card.rim:SetSize(Card.CREST_W, Card.CREST_H)
    card.rim:SetPoint("TOPLEFT", card, "TOPLEFT", Card.PAD, -Card.PAD)
    card.crest = card.head:CreateTexture(nil, "BORDER")
    card.crest:SetPoint("TOPLEFT", card.rim, "TOPLEFT", Card.RIM, -Card.RIM)
    card.crest:SetPoint("BOTTOMRIGHT", card.rim, "BOTTOMRIGHT", -Card.RIM, Card.RIM)
    card.emblem = card.head:CreateTexture(nil, "ARTWORK")
    for _, t in ipairs({ card.rim, card.crest }) do masked(card, t) end
    local x = Card.PAD + Card.CREST_W + Card.PAD
    card.name = Style.Text(card.head, Style.SIZE.head, "LEFT")
    card.name:SetPoint("TOPLEFT", card, "TOPLEFT", x, -Card.PAD)
    card.name:SetWidth(Card.W - x - Card.PAD)
    card.name:SetWordWrap(false)
    card.rows = {}
    for i, label in ipairs({ L["Realm"], FACTION or L["Faction"], MEMBERS or L["Members"], ACHIEVEMENT_POINTS or L["Achievement points"] }) do
        local r = CreateFrame("Frame", nil, card.head)
        r:SetSize(Card.W - x - Card.PAD, Card.ROW)
        r.value = Style.Text(r, Style.SIZE.body, "RIGHT")
        r.value:SetPoint("RIGHT", r, "RIGHT", 0, 0)
        r.label = Style.Text(r, Style.SIZE.body, "LEFT")
        r.label:SetPoint("LEFT", r, "LEFT", 0, 0)
        r.label:SetText(label)
        card.rows[i] = r
    end
    return view
end

function Card.Fill()
    local view, unit = Card.view, ns.Window.unit
    if not (view and unit) then return end
    local card, data = view.card, Card.Read(unit)
    card.name:SetText(data.name or "")
    Style.InkText(card.name, "TITLE")
    DUI.Guild.Window.Tabard(card.crest, card.emblem, unit)
    local a = Style.INK.MONEY
    card.rim:SetVertexColor(a[1] * 0.72, a[2] * 0.66, 0.23, 1)
    local x, y = Card.PAD + Card.CREST_W + Card.PAD, Card.PAD + 24
    local values = { data.realm, data.faction, data.members and big(data.members), data.points and big(data.points) }
    for i, r in ipairs(card.rows) do
        local v = values[i]
        r:SetShown(v ~= nil and v ~= false)
        if v then
            r.value:SetText(v)
            Style.InkText(r.value, i > 2 and "pop" or "VALUE")
            Style.InkText(r.label, "LABEL")
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", card, "TOPLEFT", x, -y)
            y = y + Card.ROW
        end
    end
    card:SetSize(Card.W, math.max(y, Card.PAD + Card.CREST_H) + Card.PAD)
end

function Card.IsOpen() return Card.open == true end

function Card.Open()
    local f = ns.Window.frame
    if not (f and ns.Window.unit and ns.Window.guild) or Card.open then return end
    local view = Card.view or build(f)
    Card.open = true
    Card.Fill()
    view.card:ClearAllPoints()
    view.card:SetPoint("TOPLEFT", f.guildLink, "BOTTOMLEFT", 0, -Card.UNDER)
    if GameTooltip then GameTooltip:Hide() end
    view:Show()
    DUI.Motion.Appear(view)
    Win.KeysOn(view, true)
end

function Card.Close()
    local view = Card.view
    if not (view and Card.open) then return end
    Card.open = nil
    Win.KeysOn(view, false)
    DUI.Pad.Leaving(view)
    DUI.Motion.Vanish(view)
end

-- The link right after the header's sub line. x is how far that line's words reach.
function Card.Link(f, guild)
    local b = f.guildLink
    if ns.Window.guild ~= guild then
        ns.Window.guild = guild
        Card.Close()
    end
    if not b then
        if not guild then return end
        b = W.Link(f, Win.SUB_SIZE, { own = true })
        f.guildLink = b
        -- A faint line at rest too: nothing else says a name in a sentence can be clicked.
        b.rest = b:CreateTexture(nil, "BACKGROUND")
        b.rest:SetHeight(1)
        b.rest:SetPoint("TOPLEFT", b.text, "BOTTOMLEFT", 0, -2)
        b.rest:SetPoint("TOPRIGHT", b.text, "BOTTOMRIGHT", 0, -2)
        b.text:SetWordWrap(false)
        b:SetScript("OnClick", function() if Card.open then Card.Close() else Card.Open() end end)
        DUI.Pad.MakeStop(b)
        f.subRuler = Style.Text(f, Win.SUB_SIZE, "LEFT")
        f.subRuler:Hide()
        f:HookScript("OnHide", function() Card.open = nil end)
    end
    b:SetShown(guild ~= nil)
    if not guild then return end
    Style.InkText(b.text, "TEXT")
    local ink = Style.INK.LABEL
    b.rest:SetColorTexture(ink[1], ink[2], ink[3], 0.45)
    -- The line itself lifts to its new words, so its width is still the old ones'.
    f.subRuler:SetText(f.subWords or "")
    local x = num(f.subRuler:GetStringWidth()) or 0
    b.text:SetWidth(0)
    b.SetLabel(guild)
    local room = num(f.sub:GetWidth()) or 0
    if room > 0 and x + 5 + b:GetWidth() > room then
        local w = math.max(1, room - x - 5)
        b:SetWidth(w)
        b.text:SetWidth(w)
    end
    b:ClearAllPoints()
    b:SetPoint("LEFT", f.sub, "LEFT", x + 5, 0)
    if Card.open then Card.Fill() end
end
