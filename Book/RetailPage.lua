-- The talents page's look on retail (Talents.lua draws the tiles and does the
-- rest): class, hero and spec side by side, straight lines between the talents,
-- the hero tree under its round icon, and a choice talent's options, which open
-- under it while the mouse is there.

local _, DUI = ...
DUI.Book = DUI.Book or {}   -- the book window's own namespace
local ns = DUI.Book
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win
local Motion = DUI.Motion

local Page = {}
ns.RetailPage = Page

-- Sizes at the window's own size; a resized window scales them.
Page.W, Page.H = 1180, 750
Page.EDGE = 14
Page.GAP = 8
Page.TOP = 46            -- spec tabs, loadout and search
Page.PANEL_H = 580
Page.HERO_W = 356
Page.HEAD = 54           -- from a panel's top to its first talent
Page.TREE = { size = 36, col = 52, row = 46 }
Page.HERO = { size = 42, col = 62, row = 62, top = 206 }
Page.ICON, Page.ICON_AT = 88, 36
Page.PICK = 42           -- a choice's tile
Page.PICK_GAP, Page.PICK_PAD = 14, 12
Page.STAY = 0.08         -- the mouse may cross from the talent to its choices

local function round(v) return math.floor(v + 0.5) end

-- ---------------------------------------------------------------------
-- The hero panel's head: a round icon that opens the picker, the name, points
-- ---------------------------------------------------------------------

local function makeHero(box)
    local h = CreateFrame("Frame", nil, box)
    h:SetAllPoints(box)
    local b = CreateFrame("Button", nil, h)
    h.button = b
    b.rim = b:CreateTexture(nil, "BACKGROUND")
    b.rim:SetTexture("Interface\\Buttons\\WHITE8X8")
    b.rim:SetAllPoints(b)
    b.well = b:CreateTexture(nil, "BORDER")
    b.well:SetTexture("Interface\\Buttons\\WHITE8X8")
    b.well:SetPoint("TOPLEFT", b, "TOPLEFT", 3, -3)
    b.well:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3)
    b.well:SetVertexColor(Style.Warm(0.05, 0.045, 0.05, 1))
    b.icons = {}
    for i = 1, 2 do
        local t = b:CreateTexture(nil, "ARTWORK", nil, i == 1 and 2 or 1)
        t:SetPoint("TOPLEFT", b.well, "TOPLEFT", 0, 0)
        t:SetPoint("BOTTOMRIGHT", b.well, "BOTTOMRIGHT", 0, 0)
        b.icons[i] = t
    end
    local function mask(tex, over)
        local m = b:CreateMaskTexture()
        m:SetTexture(Win.MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        m:SetAllPoints(over or tex)
        tex:AddMaskTexture(m)
    end
    mask(b.rim); mask(b.well)
    for _, t in ipairs(b.icons) do mask(t, b.well) end
    -- Two trees to choose from: each has its half.
    b.cut = b:CreateMaskTexture()
    b.cut:SetTexture(Style.CUT_MASK, "CLAMP", "CLAMP")
    b.cut:SetAllPoints(b.well)
    h.name = Style.Text(h, Style.SIZE.head, "CENTER")
    h.name:SetPoint("TOP", b, "BOTTOM", 0, -8)
    h.points = Style.Text(h, Style.SIZE.small, "CENTER")
    h.points:SetPoint("TOP", h.name, "BOTTOM", 0, -5)
    b:SetScript("OnEnter", function(self) self.over = true; Page.PaintHero(h); Page.HeroTip(self) end)
    b:SetScript("OnLeave", function(self)
        self.over = nil
        Page.PaintHero(h)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    b:SetScript("OnClick", function() if ns.Hero then ns.Hero.Open() end end)
    return h
end

local function atlas(t, name)
    if type(name) == "string" then t:SetAtlas(name) else t:SetTexture(134400) end
end
Page.Atlas = atlas

function Page.PaintHero(h)
    local data = h.data
    if not data then return end
    local r, g, b = Style.Accent()
    local rim = h.button.rim
    local locked = data.heroState == "locked"
    if h.hit or h.button.over then rim:SetVertexColor(1, 1, 1, 1)
    elseif locked then DUI.Palette.Paint(rim, "SetVertexColor", ns.Talents.AVAIL, 1)
    else rim:SetVertexColor(r, g, b, 1) end
    for _, t in ipairs(h.button.icons) do
        t:SetDesaturated(locked)
        local v = locked and 0.5 or 1
        t:SetVertexColor(v, v, v, 1)
    end
end

function Page.HeroTip(b)
    local data = ns.Talents.data
    if not (data and data.heroes) then return end
    local Tips = DUI.Tips
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    Tips.Clear()
    if data.heroState == "active" then
        for _, hero in ipairs(data.heroes) do
            if hero.active then
                Tips.Title(hero.name)
                if type(hero.desc) == "string" and hero.desc ~= "" then Tips.Text(hero.desc) end
            end
        end
        Tips.Gap()
        Tips.Hint(L["Click to see both hero trees"])
    elseif data.heroState == "choose" then
        Tips.Title(L["Choose a hero tree"])
        Tips.Hint(L["Click to see both hero trees"])
    else
        Tips.Title(HERO_TALENTS_LOCKED_1 or L["Hero talents"])
        Tips.Text(string.format(L["Unlocks at level %d."], data.heroLevel or 0))
    end
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

local function fillHero(box, data, k)
    box.hero = box.hero or makeHero(box)
    local h = box.hero
    h.data = data
    h:Show()
    local b = h.button
    b:SetSize(round(Page.ICON * k), round(Page.ICON * k))
    b:ClearAllPoints()
    b:SetPoint("TOP", box, "TOP", 0, -round(Page.ICON_AT * k))
    local now
    for _, hero in ipairs(data.heroes) do if hero.active then now = hero end end
    local one, two = b.icons[1], b.icons[2]
    if b.split then one:RemoveMaskTexture(b.cut); b.split = nil end
    if now or #data.heroes < 2 then
        atlas(one, (now or data.heroes[1]).atlas)
        two:Hide()
    else
        atlas(one, data.heroes[1].atlas)
        atlas(two, data.heroes[2].atlas)
        two:Show()
        one:AddMaskTexture(b.cut)
        b.split = true
    end
    b:SetEnabled(data.heroState ~= "locked")
    if data.heroState == "locked" then
        h.name:SetText(L["Hero talents"])
        h.points:SetText(string.format(L["Unlocks at level %d."], data.heroLevel or 0))
        Style.InkText(h.points, "LABEL")
    else
        h.name:SetText(now and now.name or L["Choose a hero tree"])
        local left = data.points.hero
        h.points:SetText(left > 0 and string.format(L["%d |4point:points; left"], left) or "")
        Style.InkText(h.points, "pop")
    end
    Style.InkText(h.name, "TITLE")
    Page.PaintHero(h)
end

-- ---------------------------------------------------------------------
-- The page
-- ---------------------------------------------------------------------

local function classIcon(box)
    local _, token = UnitClass("player")
    local file, l, r, t, b
    if type(token) == "string" and DUI.ClassIcon then file, l, r, t, b = DUI.ClassIcon(token) end
    if not file and ns.Window.ICONS[token] then file, l, r, t, b = DUI.MEDIA .. "class\\" .. ns.Window.ICONS[token], 0, 1, 0, 1 end
    box.icon:SetShown(file ~= nil)
    if file then
        box.icon:SetTexture(file)
        box.icon:SetTexCoord(l or 0, r or 1, t or 0, b or 1)
    end
end

-- The page's own size, smaller on a screen it wouldn't fit on.
Page.MARGIN = 20
function Page.Size()
    local f = ns.Window.frame
    local s = f and f:GetScale() or 1
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    if type(sw) ~= "number" or type(sh) ~= "number" or sw <= 0 or sh <= 0 or not s or s <= 0 then return Page.W, Page.H end
    local k = math.min(1, (sw / s - 2 * Page.MARGIN) / Page.W, (sh / s - 2 * Page.MARGIN) / Page.H)
    return math.floor(Page.W * k), math.floor(Page.H * k)
end

function Page.Layout(page, data, ww, wh)
    local T = ns.Talents
    local pw, ph = ww, wh - Win.HEADER - 1
    local room = ph - Page.TOP - T.FOOT
    local k = math.min(ww / Page.W, room / Page.PANEL_H)
    k = math.max(0.4, k)
    local n = #data.trees
    local inside = pw - 2 * Page.EDGE
    local hero = n == 3 and round(Page.HERO_W * inside / (Page.W - 2 * Page.EDGE)) or 0
    local side = math.floor((inside - hero - (n - 1) * Page.GAP) / 2)
    local x = Page.EDGE
    for i, t in ipairs(data.trees) do
        local box = page.trees[i]
        if not box then
            box = T.MakeTree(page)
            box.grid.straight = true
            page.trees[i] = box
        end
        local isHero = t.kind == "hero"
        local w = isHero and hero or side
        box:ClearAllPoints()
        box:SetPoint("TOPLEFT", page, "TOPLEFT", x, -Page.TOP)
        box:SetSize(w, math.min(room, round(Page.PANEL_H * k)))
        box:Show()
        x = x + w + Page.GAP
        box.index = t.kind == "class" and 1 or isHero and 2 or 3
        local look = isHero and Page.HERO or Page.TREE
        box.gridTop = round((isHero and Page.HERO.top or Page.HEAD) * k)
        local swapped = isHero and box.heroID and t.hero and box.heroID ~= t.hero.id
        box.heroID = isHero and t.hero and t.hero.id or nil
        T.FillTree(box, t, round(look.row * k), round(look.size * k), data, round(look.col * k))
        box.name:SetShown(not isHero)
        box.pts:SetShown(not isHero)
        if t.spent > 0 then Style.InkText(box.pts, "pop") end
        if isHero then
            box.icon:Hide()
            fillHero(box, data, k)
            if swapped then Motion.Tween(box.grid, 0, 1, Motion.NORMAL, function(a) box.grid:SetAlpha(a) end) end
        else
            if box.hero then box.hero:Hide() end
            if t.kind == "class" then classIcon(box) else Style.CropIcon(box.icon) end
        end
    end
    for i = n + 1, #page.trees do page.trees[i]:Hide() end
    page.foot:SetWidth(pw - 2 * Page.EDGE - 8)
    T.FitFoot(page)
end

-- Whose points are left: one kind by name, several by their sum.
function Page.LeftWords(data)
    local p, words = data.points, { class = L["class points left"], spec = L["spec points left"], hero = L["hero points left"] }
    local only
    for kind, text in pairs(words) do
        if (p[kind] or 0) > 0 then
            if only then return L["points left"] end
            only = text
        end
    end
    return only or L["points left"]
end

-- What a search looks through: the names, a choice's other picks too, and what they do.
function Page.Matches(node, want)
    if not node.words then
        local out = { node.name }
        for _, p in ipairs(node.picks or node.tiers or { node }) do
            out[#out + 1] = p.name
            local text = ns.TalentData.Description(p, 1)
            if text then out[#out + 1] = text else node.partial = true end
        end
        local words = string.lower(table.concat(out, "\n"))
        if not node.partial then node.words = words end
        node.partial = nil
        return string.find(words, want, 1, true) ~= nil
    end
    return string.find(node.words, want, 1, true) ~= nil
end

-- A match in the hero tree that isn't in use shows on the icon that leads to it.
function Page.Searched(page, want)
    for _, box in ipairs(page.trees) do
        local h = box:IsShown() and box.hero
        if h and h:IsShown() and h.data then
            h.hit = nil
            for _, hero in ipairs(want and h.data.heroes or {}) do
                if not hero.active then
                    for _, node in ipairs(hero.tree.nodes) do if Page.Matches(node, want) then h.hit = true end end
                end
            end
            Page.PaintHero(h)
        end
    end
end

-- ---------------------------------------------------------------------
-- Tiles: a choice's two icons, and the last talent's four ranks
-- ---------------------------------------------------------------------

-- A choice between two talents. Once picked, the tile is the picked one's whole
-- icon; until then both show, each a whole icon in its own corner. The swap mark
-- in the top corner says there are two either way.
Page.SHARE = 0.72   -- how much of the tile each of the two takes
Page.MARK = 18     -- the swap mark

local function whole(b)
    b.icon:ClearAllPoints()
    b.icon:SetAllPoints(b)
    b.half:Hide()
    b.edge:Hide()
end

function Page.PaintChoice(b, node, light)
    local picks = node.picks
    if not picks then
        if b.choice and b.choice:IsShown() then
            b.choice:Hide()
            whole(b)
        end
        return
    end
    if not b.choice then
        b.half = b:CreateTexture(nil, "ARTWORK", nil, -3)
        b.half:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
        Style.CropIcon(b.half)
        b.edge = b:CreateTexture(nil, "ARTWORK", nil, -2)   -- a dark line round the front one
        b.edge:SetColorTexture(Style.Warm(0.02, 0.02, 0.025, 1))
        b.edge:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
        b.edge:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", 2, -2)
        b.choice = CreateFrame("Frame", nil, b)
        b.choice:SetSize(Page.MARK + 3, Page.MARK + 3)
        b.choice:SetPoint("TOPRIGHT", b, "TOPRIGHT", 8, 8)
        b.choice:SetFrameLevel(b:GetFrameLevel() + 2)
        local bg = b.choice:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(b.choice)
        bg:SetColorTexture(Style.Warm(0.047, 0.047, 0.055, 1))
        b.choice.mark = DUI.Widgets.Icon(b.choice, "ui-swap.png", Page.MARK, Style.INK.LABEL)
        b.choice.mark:SetPoint("CENTER", b.choice, "CENTER", 0, 0)
    end
    b.choice:Show()
    DUI.Widgets.Tint(b.choice.mark, node.chosen and Style.INK.LABEL or Style.INK.OFF)
    if node.chosen then
        b.icon:SetTexture((picks[2].chosen and picks[2] or picks[1]).icon)
        whole(b)
        return
    end
    local size = b:GetWidth() * Page.SHARE
    b.icon:ClearAllPoints()
    b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.icon:SetSize(size, size)
    b.half:SetSize(size, size)
    b.icon:SetTexture(picks[1].icon)
    b.half:SetTexture(picks[2].icon)
    b.half:SetDesaturated(light < 0.6)
    b.half:SetVertexColor(light, light, light, 1)
    b.half:Show()
    b.edge:Show()
end

-- The last talent's tooltip: each of its steps with what it does now, and what
-- the next point adds where one is started.
function Page.TierLines(node, write)
    local Tips, left = DUI.Tips, node.rank
    for i, t in ipairs(node.tiers) do
        local rank = math.min(left, t.max)
        left = left - rank
        Tips.Gap()
        Tips.Sub(string.format(TOOLTIP_TALENT_RANK_CAPSTONE or L["Step %d"], i))
        if write(t, math.max(rank, 1)) then ns.TalentData.LoadSpell(t) end
        if rank > 0 and rank < t.max then
            Tips.Gap()
            Tips.Sub(L["Next rank:"])
            write(t, rank + 1)
        end
    end
end

-- ---------------------------------------------------------------------
-- A choice talent's options
-- ---------------------------------------------------------------------

local function build()
    local pop = CreateFrame("Frame", nil, UIParent)
    Page.choices = pop
    pop:EnableMouse(true)
    -- The strip under the talent belongs to it, so the mouse never falls between.
    pop.body = CreateFrame("Frame", nil, pop)
    pop.body:SetPoint("TOPLEFT", pop, "TOPLEFT", 0, -8)
    pop.body:SetPoint("BOTTOMRIGHT", pop, "BOTTOMRIGHT", 0, 0)
    Style.Shell(pop.body, {})
    pop.tiles, pop.shown = {}, {}
    pop:SetScript("OnLeave", function() Page.Leaving() end)
    pop:SetScript("OnHide", function(self) self.open = nil; self:Hide() end)   -- its window closed
    pop:Hide()
    return pop
end

local function cell(pop, i)
    local b = pop.tiles[i]
    if not b then
        b = ns.Talents.MakeTile(pop.body)
        b:HookScript("OnLeave", function() Page.Leaving() end)
        pop.tiles[i] = b
    end
    return b
end

-- The options drawn again after a change, on the talent they belong to.
local function fill(pop, owner)
    local node = owner.node
    pop.owner, pop.nodeID = owner, node.id
    wipe(pop.shown)
    local size, gap, pad = Page.PICK, Page.PICK_GAP, Page.PICK_PAD
    for i, p in ipairs(node.picks) do
        local b = cell(pop, i)
        local can = node.available and node.edgesMet
        b.box = { data = owner.box and owner.box.data or ns.Talents.data, readOnly = owner.box and owner.box.readOnly }
        b.node = { id = p.entryID, entryID = p.entryID, name = p.name, icon = p.icon, spellID = p.spellID, rank = p.chosen and 1 or 0, active = p.chosen and node.active or 0,
            bought = p.chosen and node.bought or 0, max = 1, available = can, edgesMet = node.edgesMet, rules = node.rules, edges = {}, tree = node.tree,
            staged = p.chosen and node.staged or false, pickOf = node }
        b.icon:SetTexture(p.icon)
        b.side = size
        b.at = { pad + (i - 1) * (size + gap), -pad }
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", pop.body, "TOPLEFT", b.at[1], b.at[2])
        b:SetSize(size, size)
        b:Show()
        ns.Talents.PaintTile(b)
        if b.over and GameTooltip:IsOwned(b) then ns.Talents.Tip(b) end
        pop.shown[i] = b
    end
    for i = #node.picks + 1, #pop.tiles do pop.tiles[i]:Hide() end
    pop:SetSize(#node.picks * size + (#node.picks - 1) * gap + 2 * pad, size + 2 * pad + 8)
end

-- On a controller the options are a menu: moving off the talent, as the D-pad
-- does to reach them, is what closes the pop-up.
local function choiceMenu(owner)
    local node, box = owner.node, owner.box
    local ids, names, now = {}, {}, nil
    for i, p in ipairs(node.picks) do
        ids[i], names[p.entryID] = p.entryID, p.name
        if p.chosen then now = p.entryID end
    end
    DUI.Widgets.OpenMenu(owner, ids, names, now, function(entryID)
        if entryID == now or (box and box.readOnly) then return end
        if ns.Spend.Choose(node, entryID) then ns.Talents.Soon() end
    end, 220)
end

function Page.OpenChoices(owner, click)
    if DUI.Pad.On() then
        if click then choiceMenu(owner) end
        return
    end
    local pop = Page.choices or build()
    local fresh = not pop.open or pop.nodeID ~= owner.node.id
    fill(pop, owner)
    if not fresh then return end
    pop.open = true
    -- Its talent may be on this page or in the inspect window.
    pop:SetParent(owner.box and owner.box:GetParent() or ns.Talents.page)
    pop:SetFrameLevel(owner:GetFrameLevel() + 40)
    pop:ClearAllPoints()
    pop:SetPoint("TOP", owner, "BOTTOM", 0, 0)
    pop:Show()
    Motion.Tween(pop, 0, 1, Motion.FAST, function(a) pop:SetAlpha(a) end)
end

function Page.CloseChoices()
    local pop = Page.choices
    if not (pop and pop.open) then return end
    pop.open = nil
    Motion.Tween(pop, pop:GetAlpha(), 0, Motion.FAST, function(a) pop:SetAlpha(a) end, function() if not pop.open then pop:Hide() end end)
end

local function hovered(pop)
    if pop:IsMouseOver() or (pop.owner and pop.owner:IsMouseOver()) then return true end
    for _, b in ipairs(pop.shown) do if b:IsMouseOver() then return true end end
    return false
end

function Page.Leaving()
    local pop = Page.choices
    if not (pop and pop.open) then return end
    C_Timer.After(Page.STAY, function() if not hovered(pop) then Page.CloseChoices() end end)
end

-- The page was filled again: the open options follow their talent, or go with it.
function Page.Filled()
    local pop = Page.choices
    if not (pop and pop.open) then return end
    local box = pop.owner.box
    local b = box and box.byNode and box.byNode[pop.nodeID]
    if b and b:IsVisible() and b.node and b.node.picks then return fill(pop, b) end
    Page.CloseChoices()
end

-- A layer over the talents for the hero trees, a spec's card or a list: Escape
-- or a click beside it closes it, and the talents under it dim. It shuts with the page.
function Page.Veil(dim, close)
    local page = ns.Talents.page
    local view = CreateFrame("Button", nil, page)
    view:SetAllPoints(page)
    view:SetFrameLevel(page:GetFrameLevel() + 80)
    view.dim = view:CreateTexture(nil, "BACKGROUND")
    view.dim:SetAllPoints(view)
    view.dim:SetColorTexture(Style.Warm(0.03, 0.03, 0.035, dim))
    view:SetScript("OnClick", close)
    DUI.Win.Keys(view, function(key)
        if key ~= "ESCAPE" then return false end
        close()
        return true
    end)
    view:HookScript("OnHide", function() DUI.Win.KeysOn(view, false) end)
    -- On a controller it's a window of its own: the D-pad stays in it and B closes it.
    DUI.Pad.Follow(view, close)
    page:HookScript("OnHide", function() if view:IsShown() then view:Hide() end end)
    view:Hide()
    function view.Open()
        if GameTooltip then GameTooltip:Hide() end
        view:Show()
        Motion.Appear(view)
        DUI.Win.KeysOn(view, true)
        if DUI.Sound then DUI.Sound.Play("open") end
    end
    function view.Close()
        DUI.Win.KeysOn(view, false)
        DUI.Pad.Leaving(view)
        Motion.Vanish(view)
    end
    return view
end
