-- Retail's hero tree picker: the talents page goes dim and each hero tree of
-- the spec gets a card, the one in use marked and the others with Activate. As
-- in the game, activating one applies it right away when nothing stands in the
-- way; otherwise it waits for Apply like any other change.

local _, DUI = ...
DUI.Book = DUI.Book or {}   -- the book window's own namespace
local ns = DUI.Book
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win
local Motion = DUI.Motion
local W = DUI.Widgets

local Hero = {}
ns.Hero = Hero

-- Sizes at the window's own size; a resized window scales them.
Hero.CARD_W, Hero.CARD_H, Hero.GAP, Hero.TOP = 400, 560, 20, 71
Hero.ICON, Hero.ICON_AT = 76, 16
Hero.NAME_AT, Hero.DESC_AT, Hero.GRID_AT = 104, 132, 208
Hero.TILE, Hero.COL, Hero.ROW = 40, 62, 54
Hero.FOOT = 14
Hero.DIM = 0.82
Hero.WASH = 0.08         -- the accent over the card in use

local function round(v) return math.floor(v + 0.5) end

local function circle(card, tex, over)
    local m = card.head:CreateMaskTexture()
    m:SetTexture(Win.MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(over)
    tex:AddMaskTexture(m)
end

-- The bare card: round icon, name, words, a state line and Activate in its place.
-- The spec tabs' card is one too.
function Hero.Card(view)
    local card = CreateFrame("Frame", nil, view)
    card:EnableMouse(true)   -- a click between its talents isn't a click outside
    card.shell = Style.Shell(card, { bgAlpha = 1 })
    card.wash = card:CreateTexture(nil, "BACKGROUND", nil, 7)
    card.wash:SetTexture("Interface\\Buttons\\WHITE8X8")
    card.wash:SetPoint("TOPLEFT", card, "TOPLEFT", 6, -6)
    card.wash:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -6, 6)
    card.head = CreateFrame("Frame", nil, card)
    card.head:SetAllPoints(card)
    card.rim = card.head:CreateTexture(nil, "BACKGROUND")
    card.rim:SetTexture("Interface\\Buttons\\WHITE8X8")
    card.icon = card.head:CreateTexture(nil, "ARTWORK")
    card.icon:SetPoint("TOPLEFT", card.rim, "TOPLEFT", 3, -3)
    card.icon:SetPoint("BOTTOMRIGHT", card.rim, "BOTTOMRIGHT", -3, 3)
    circle(card, card.rim, card.rim)
    circle(card, card.icon, card.icon)
    card.name = Style.Text(card.head, Style.SIZE.title, "CENTER")
    card.desc = Style.Text(card.head, Style.SIZE.small, "CENTER")
    card.desc:SetWordWrap(true)
    card.state = Style.Text(card.head, Style.SIZE.body, "CENTER")
    card.state:SetPoint("BOTTOM", card, "BOTTOM", 0, Hero.FOOT + 7)
    local b = W.Button(card.head, TALENT_SPEC_ACTIVATE or L["Activate"], 28)
    b:SetWidth(140)
    b:SetPoint("BOTTOM", card, "BOTTOM", 0, Hero.FOOT)
    b:SetMotionScriptsWhileDisabled(true)
    b:SetScript("OnClick", function(self) if not self.off then Hero.Pick(card.id) end end)
    b:HookScript("OnEnter", function(self) if self.off and self.why then W.Tooltip(self, self.text:GetText(), self.why) end end)
    b:HookScript("OnLeave", function() W.HideTooltip() end)
    card.button = b
    return card
end

-- The one in use has the accent on its edge, icon and a wash over it.
function Hero.PaintCard(card, on, accent)
    Style.SetShellColors(card.shell, on and accent or nil, nil)
    card.wash:SetVertexColor(accent[1], accent[2], accent[3], Hero.WASH)
    card.wash:SetShown(on)
    if on then card.rim:SetVertexColor(accent[1], accent[2], accent[3], 1)
    else DUI.Palette.Paint(card.rim, "SetVertexColor", ns.Talents.AVAIL, 1) end
    Style.InkText(card.name, on and "TITLE" or "LABEL")
end

local function makeCard(view)
    local card = Hero.Card(view)
    card.box = ns.Talents.MakeTree(card)
    card.box:SetAllPoints(card)
    card.box.bg:Hide()
    card.box.name:Hide()
    card.box.pts:Hide()
    card.box.grid.straight = true
    card.head:SetFrameLevel(card.box:GetFrameLevel() + 10)
    return card
end

local function build()
    local view = ns.RetailPage.Veil(Hero.DIM, Hero.Close)
    Hero.view = view
    view.cards = {}
    return view
end

function Hero.Shown() return Hero.view ~= nil and Motion.Shown(Hero.view) end

-- Why a hero tree can't be activated now, true with no words for "not now".
local function blocked()
    if InCombatLockdown() then return ERR_NOT_IN_COMBAT or L["Not in combat."] end
    if ns.Spend.committing then return true end
    local locked, why = ns.Spend.Locked()
    if locked then return why or true end
    return nil
end

local function fillCard(card, hero, data, k)
    card.id, card.hero = hero.id, hero
    local accent = { Style.Accent() }
    local on = hero.active
    Hero.PaintCard(card, on, accent)
    card:SetSize(round(Hero.CARD_W * k), round(Hero.CARD_H * k))
    card.rim:SetSize(round(Hero.ICON * k), round(Hero.ICON * k))
    card.rim:ClearAllPoints()
    card.rim:SetPoint("TOP", card, "TOP", 0, -round(Hero.ICON_AT * k))
    ns.RetailPage.Atlas(card.icon, hero.atlas)
    card.icon:SetDesaturated(not on)
    card.name:ClearAllPoints()
    card.name:SetPoint("TOP", card, "TOP", 0, -round(Hero.NAME_AT * k))
    card.name:SetText(hero.name)
    card.desc:ClearAllPoints()
    card.desc:SetPoint("TOP", card, "TOP", 0, -round(Hero.DESC_AT * k))
    card.desc:SetWidth(round((Hero.CARD_W - 60) * k))
    card.desc:SetText(type(hero.desc) == "string" and hero.desc or "")
    Style.InkText(card.desc, "LABEL")
    local box = card.box
    box.index = 2
    box.gridTop = round(Hero.GRID_AT * k)
    box.readOnly = not on
    ns.Talents.FillTree(box, hero.tree, round(Hero.ROW * k), round(Hero.TILE * k), data, round(Hero.COL * k))
    box.icon:Hide()
    box.glow:SetShown(on)
    card.state:SetShown(on)
    card.button:SetShown(not on)
    if on then
        card.state:SetText(string.format(L["Active · %d / %d"], hero.spent, hero.spent + hero.points))
        Style.InkText(card.state, "pop")
    else
        local why = blocked()
        card.button.why = type(why) == "string" and why or nil
        card.button.SetOff(why ~= nil or not hero.entryID)
        card.button.SetGlow(data.heroState == "choose" and why == nil)
    end
end

-- Drawn again with the page: a pick, points, a fight starting.
function Hero.Fill()
    local view, data = Hero.view, ns.Talents.data
    if not (view and view:IsShown()) then return end
    if not (data and data.heroes) or (data.heroState ~= "active" and data.heroState ~= "choose") then return Hero.Close() end
    local ww, wh = ns.Window.PageSize("talents")
    local n = #data.heroes
    local k = math.min(1, ww / ns.RetailPage.W, wh / ns.RetailPage.H)
    local wide = n * Hero.CARD_W + (n - 1) * Hero.GAP
    k = math.min(k, (ww - 2 * ns.RetailPage.EDGE) / wide)
    for i, hero in ipairs(data.heroes) do
        local card = view.cards[i] or makeCard(view)
        view.cards[i] = card
        fillCard(card, hero, data, k)
        card:ClearAllPoints()
        card:SetPoint("TOP", view, "TOP", round((i - (n + 1) / 2) * (Hero.CARD_W + Hero.GAP) * k), -round(Hero.TOP * k))
        card:Show()
    end
    for i = n + 1, #view.cards do view.cards[i]:Hide() end
end

function Hero.Open()
    local data = ns.Talents.data
    if not (data and data.heroes) or (data.heroState ~= "active" and data.heroState ~= "choose") then return false end
    local view = Hero.view or build()
    if ns.RetailPage.CloseChoices then ns.RetailPage.CloseChoices() end
    if GameTooltip then GameTooltip:Hide() end
    view:Show()   -- filled before it fades in
    Hero.Fill()
    view.Open()
    return true
end

function Hero.Close()
    if Hero.Shown() then Hero.view.Close() end
end

-- The game picks a hero tree like a choice talent. It answers with
-- TRAIT_SUB_TREE_CHANGED, and the change is then applied by itself.
function Hero.Pick(id)
    local data = ns.Talents.data
    if not data or blocked() then return false end
    for _, hero in ipairs(data.heroes) do
        if hero.id == id and hero.entryID and not hero.active then
            Hero.wanted, Hero.alone = id, not ns.Spend.HasChanges()
            if ns.Spend.Choose({ id = data.heroNode }, hero.entryID) then return true end
            Hero.wanted, Hero.alone = nil, nil
        end
    end
    return false
end

-- A swap the server refused (moving cuts the cast short): back to the tree in
-- use, unless other changes were waiting too.
function Hero.Answered(ok)
    local undo = Hero.applying and Hero.alone and not ok
    local id = Hero.applying
    Hero.applying, Hero.alone = nil, nil
    if undo then ns.Spend.Undo() end
    if ok and id and Hero.Shown() then
        for _, card in ipairs(Hero.view.cards) do
            if card.id == id and card:IsShown() then Motion.Bump(card.rim, 1.12, Motion.NORMAL) end
        end
    end
end

if DUI.IS_RETAIL then
    DUI.RegisterEvent("TRAIT_SUB_TREE_CHANGED", function(_, id)
        local page = ns.Talents.page
        if not page then return end
        ns.Talents.stale = true
        if Hero.wanted == nil or id ~= Hero.wanted then return ns.Talents.Soon() end
        Hero.wanted = nil
        if page:IsVisible() then ns.Talents.Fill(page) end
        if ns.Spend.CanApply() then
            Hero.applying = id
            ns.Talents.Apply()
            if not ns.Spend.committing then Hero.applying = nil end
        end
    end)
end
