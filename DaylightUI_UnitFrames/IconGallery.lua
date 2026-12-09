-- The Portrait Icons options page (Unit Frames > Portrait Icons): every set of
-- class icons and NPC portraits, from Daylight UI and from other addons. The
-- icons along the top pick what is being changed: every class at once, one
-- class (so sets can be mixed), or NPCs.

local _, ns = ...
local DUI = DaylightUI
local UF = ns.UF
local W, Style = DUI.Widgets, DUI.Style
local M, L = DUI.Motion, DUI.L
local SIZE = Style.SIZE
local C = W.COLORS

local G = {}
ns.IconGallery = G

local TILE_H, TILE_GAP, TILE_ICON = 70, 5, 40
local GAP = 10                 -- between the tiles, the search line and the sets
local SEARCH_W = 170
local HEAD_H = 22              -- an addon's name over its sets
local CARD_H, CARD_GAP, CARD_PAD, CARD_ICON, CARD_MIN = 70, 8, 10, 30, 310
local FACE_H = 54              -- a card of words, no icons
local CELL_W, CELL_H, CELL_GAP, CELL_ICON = 82, 74, 6, 44
local SWITCH_H = 34
local OFF_ALPHA = 0.4

-- An NPC set's icons on its card: the friendly one, then these creature types.
local NPC_CELLS = { 0, 1, 2, 3, 4, 5, 6, 7, 9 }

-- ---------------------------------------------------------------------
-- The settings
-- ---------------------------------------------------------------------

local function get(key) return DUI:Get("UnitFrames", "portraits." .. key) end
local function set(key, v) DUI:Set("UnitFrames", "portraits." .. key, v) end

local function pickOf(token)
    local t = get("classIcons")
    local p = type(t) == "table" and t[token]
    return type(p) == "string" and p ~= "" and p or nil
end

local function wornBy(token) return pickOf(token) or get("icons") end

local function clearPicks()
    for _, token in ipairs(UF.ICON_CLASSES) do
        if pickOf(token) then set("classIcons." .. token, nil) end
    end
end

local function useAll(key)
    clearPicks()
    set("icons", key)
end

function G.Reset()
    local d = ns.DEFAULTS.portraits
    clearPicks()
    for _, key in ipairs({ "icons", "npc", "npcLook" }) do
        if get(key) ~= d[key] then set(key, d[key]) end
    end
end

-- ---------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------

local function className(token)
    local names = LOCALIZED_CLASS_NAMES_MALE
    local n = type(names) == "table" and names[token]
    if type(n) == "string" then return n end
    return token:sub(1, 1) .. token:sub(2):lower()
end

local function classArt(tex, token, style, picks)
    local file, l, r, t, b = UF.ClassIcon(token, style, picks)
    tex:SetTexture(file)
    tex:SetTexCoord(l or 0, r or 1, t or 0, b or 1)
end

-- Cell 0 is the friendly picture, the rest are cells of the 4 x 4 sheet.
local function npcArt(tex, look, cell)
    if cell == 0 then
        tex:SetTexture(look.friendly)
        tex:SetTexCoord(0, 1, 0, 1)
        return
    end
    local x, y = (cell - 1) % 4 / 4, math.floor((cell - 1) / 4) / 4
    tex:SetTexture(look.foes)
    tex:SetTexCoord(x, x + 0.25, y, y + 0.25)
end

-- The NPC icon: the picked set's beast, or your own face for the faces.
local function npcFace(tex)
    local look = get("npcLook")
    if look == "2d" or look == "3d" then
        tex:SetTexCoord(0, 1, 0, 1)
        DUI.SafeCall(SetPortraitTexture, tex, "player")
    else
        npcArt(tex, UF.NpcIconSet(look), 1)
    end
    tex:SetAlpha(get("npc") == true and 1 or OFF_ALPHA)
end

-- A hover fill and, when picked, an accent edge, both eased. The textures are
-- made the first time they show: there are hundreds of icons and few are ever lit.
local function paintLit(b)
    local fill, edge = math.max(b.glow, b.lit), b.lit
    if fill > 0 and not b.fillTex then
        b.fillTex = W.Round(b, "BACKGROUND", 2)
        b.fillTex:SetAllPoints(b)
    end
    if edge > 0 and not b.edgeTex then
        b.edgeTex = W.Round(b, "BORDER", 2, true)
        b.edgeTex:SetAllPoints(b)
    end
    if b.fillTex then W.Tint(b.fillTex, C.controlHover, fill) end
    if b.edgeTex then Style.PaintAccent(b.edgeTex, edge) end
end

local lights = {}   -- everything that lights up, for an accent change

local function makeLit(b, tip)
    b.glow, b.lit, b.hoverKey, b.litKey = 0, 0, {}, {}
    lights[#lights + 1] = b
    local function hover(to)
        M.Tween(b.hoverKey, b.glow, to, M.FAST, function(v) b.glow = v; paintLit(b) end)
    end
    b:SetScript("OnEnter", function(self)
        hover(1)
        if tip then tip(self) end
    end)
    b:SetScript("OnLeave", function()
        hover(0)
        if tip then W.HideTooltip() end
    end)
    b:SetScript("OnHide", function()
        M.Tween(b.hoverKey, 0, 0, 0)
        M.Tween(b.litKey, 0, 0, 0)
        b.glow, b.lit = 0, b.on and 1 or 0
        paintLit(b)
    end)
    b:SetScript("PostClick", function() if DUI.Sound then DUI.Sound.Play("click") end end)
    function b.SetOn(on)
        on = on and true or false
        if b.on == on then return end
        b.on = on
        local to = on and 1 or 0
        if b:IsVisible() then
            M.Tween(b.litKey, b.lit, to, M.FAST, function(v) b.lit = v; paintLit(b) end)
        else
            b.lit = to
            paintLit(b)
        end
    end
end

-- A small icon that lights up, size px with its picture 2 px in.
local function iconButton(parent, size, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(size - 4, size - 4)
    b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
    makeLit(b, tip)
    return b
end

-- A 40 px icon with a name under it.
local function namedButton(parent, w, h, icon, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(icon, icon)
    b.icon:SetPoint("TOP", b, "TOP", 0, -8)
    b.name = W.Font(b, W.BODY, SIZE.tiny, C.text, "CENTER")
    b.name:SetPoint("TOP", b.icon, "BOTTOM", 0, -4)
    b.name:SetWidth(w - 2)
    makeLit(b, tip)
    return b
end

-- The accent dot of a class wearing a pick of its own.
local function setDot(b, on)
    if on and not b.dot then
        b.dot = b:CreateTexture(nil, "OVERLAY")
        b.dot:SetTexture(DUI.MEDIA .. "shape-circle.png")
        b.dot:SetSize(7, 7)
        b.dot:SetPoint("CENTER", b.icon, "TOPRIGHT", -1, -1)
        b.dot:Hide()
    end
    if not b.dot then return end
    Style.PaintAccent(b.dot, 1)
    if b.dotOn == on then return end
    b.dotOn = on
    M.AlphaTo(b.dot, on and 1 or 0, M.FAST, true)
end

-- ---------------------------------------------------------------------
-- What there is to show
-- ---------------------------------------------------------------------

local function matches(name)
    return G.query == "" or string.find(string.lower(name or ""), G.query, 1, true) ~= nil
end

-- The view's sections in order, each { source, name, title, items }, before
-- the search and the addon filter. An addon (source, name) has one section,
-- or one for each group it sorts its sets into.
local function sections()
    local list, bySource = {}, {}
    local function add(source, name, item, group)
        local key = source .. "|" .. (group or "")
        local s = bySource[key]
        if not s then
            s = { source = source, name = name, title = group and (name .. " · " .. group) or name, items = {} }
            bySource[key], list[#list + 1] = s, s
        end
        s.items[#s.items + 1] = item
    end
    if G.view == "npc" then
        local faces = L["Their own face"]
        add("faces", faces, { key = "2d", name = L["2D portrait"], line = L["The game's painted face"] })
        add("faces", faces, { key = "3d", name = L["3D portrait"], line = L["Their moving model"] })
        local values, order = UF.NpcLookChoices()
        for _, key in ipairs(order) do
            if key ~= "2d" and key ~= "3d" then
                local look = UF.NpcIconSet(key)
                local source, title
                if look.owner then source, title = UF.AddOnSource(look.owner)
                else source, title = UF.IconSource(look.friendly) end
                add(source, title, { key = key, name = L[values[key]], look = look }, look.group)
            end
        end
        return list
    end
    local keys
    if G.view == "all" then _, keys = UF.IconStyleChoices() else keys = UF.ClassIconChoices(G.view) end
    for _, key in ipairs(keys) do
        local source, title, group
        if string.find(key, "^spec:") then
            source, title = UF.IconSource((UF.ClassIcon(G.view, key)))
        else
            source, title, group = UF.IconStyleSource(key)
        end
        add(source, title, { key = key, name = L[UF.ClassIconName(key) or key] }, group)
    end
    return list
end

-- ---------------------------------------------------------------------
-- The pieces
-- ---------------------------------------------------------------------

-- A set: its name and nine icons. A click anywhere on it picks the whole set.
local function newCard()
    local c = CreateFrame("Button", nil, G.body)
    c.back = W.Round(c, "BACKGROUND")
    c.back:SetAllPoints(c)
    W.Tint(c.back, C.control)
    c.line = W.Round(c, "BORDER", 0, true)
    c.line:SetAllPoints(c)
    W.Tint(c.line, C.cardEdge)
    makeLit(c)
    c.name = W.Font(c, W.BODY, SIZE.body, C.text)
    c.name:SetPoint("TOPLEFT", c, "TOPLEFT", CARD_PAD, -9)
    c.use = W.Font(c, W.BODY, SIZE.small, C.dim, "RIGHT")
    c.use:SetPoint("TOPRIGHT", c, "TOPRIGHT", -CARD_PAD, -10)
    c.name:SetPoint("RIGHT", c.use, "LEFT", -8, 0)
    c.desc = W.Font(c, W.BODY, SIZE.small, C.dim)
    c.desc:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -4)
    c.desc:SetPoint("RIGHT", c, "RIGHT", -CARD_PAD, 0)
    c.icons = {}
    for i, token in ipairs(UF.ICON_CLASSES) do
        local b = iconButton(c, CARD_ICON)
        b.token, b.cell = token, NPC_CELLS[i]
        b:EnableMouse(false)
        c.icons[i] = b
    end
    c:SetScript("OnClick", function()
        if G.view == "npc" then set("npcLook", c.key) else useAll(c.key) end
    end)
    return c
end

local function fillCard(c, item, w)
    local npc = G.view == "npc"
    local live = not npc or get("npc") == true
    c.key = item.key
    c:SetSize(w, item.line and FACE_H or CARD_H)
    c.name:SetText(item.name)
    c.desc:SetText(item.line or "")
    c.desc:SetShown(item.line ~= nil)
    local step = (w - 2 * CARD_PAD - CARD_ICON) / (#c.icons - 1)
    local whole = not npc or get("npcLook") == item.key
    for i, b in ipairs(c.icons) do
        b:SetShown(item.line == nil)
        b:ClearAllPoints()
        b:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", math.floor(CARD_PAD + (i - 1) * step), 7)
        if item.look then
            npcArt(b.icon, item.look, b.cell)
        elseif not npc then
            classArt(b.icon, b.token, item.key)
            b.worn = wornBy(b.token) == item.key
            whole = whole and b.worn
        end
    end
    -- With sets mixed, each worn icon lights up on its own set.
    for _, b in ipairs(c.icons) do b.SetOn(not npc and b.worn and not whole) end
    c:EnableMouse(live)
    c:SetAlpha(live and 1 or OFF_ALPHA)
    c.SetOn(whole)
    c.use:SetText(whole and live and L["In use"] or "")
end

-- One icon of one class, with its set's name under it.
local function newCell()
    local b = namedButton(G.body, CELL_W, CELL_H, CELL_ICON,
        function(self) W.NameTip(self, self.name:GetText()) end)
    b:SetScript("OnClick", function(self) set("classIcons." .. G.view, self.key ~= "" and self.key or nil) end)
    return b
end

local function fillCell(b, item)
    b.key = item.key
    b.name:SetText(item.name)
    classArt(b.icon, G.view, item.key == "" and get("icons") or item.key)
    b.SetOn((pickOf(G.view) or "") == item.key)
end

local function newHead()
    local fs = W.Font(G.body, W.BODY, SIZE.small, C.text)
    fs:SetHeight(HEAD_H)
    fs:SetJustifyV("MIDDLE")
    return fs
end

-- The nth of a pool, made the first time.
local function nth(pool, n, make)
    pool[n] = pool[n] or make()
    pool[n]:ClearAllPoints()
    pool[n]:Show()
    return pool[n]
end

local function hideFrom(pool, n)
    for i = n, #pool do pool[i]:Hide() end
end

-- ---------------------------------------------------------------------
-- The page
-- ---------------------------------------------------------------------

local PAGE = "UnitFrames.portraits"

local function refresh()
    local panel = DUI.OptionsPanel
    if panel.IsShown() and panel.Current() == PAGE then panel.Refresh() end
end

local function newTile(row, view, name, token)
    local b = namedButton(row, TILE_ICON, TILE_H, TILE_ICON, function(self) W.NameTip(self, name) end)
    b.view = view
    b.name:SetText(name)
    if token then
        b.name:SetTextColor(Style.ClassTextColor(token))
        b.name.english = true   -- the game's own word
    end
    b:SetScript("OnClick", function() G.Show(view) end)
    G.tiles[#G.tiles + 1] = b
    return b
end

local function buildTiles(row)
    G.tiles = {}
    local all = newTile(row, "all", ALL or L["All"])
    all.four, all.fourOf = {}, { "WARRIOR", "PRIEST", "MAGE", "DRUID" }
    local half = TILE_ICON / 2
    for i = 1, 4 do
        local tex = all:CreateTexture(nil, "ARTWORK")
        tex:SetSize(half, half)
        tex:SetPoint("TOPLEFT", all.icon, "TOPLEFT", (i - 1) % 2 * half, -math.floor((i - 1) / 2) * half)
        all.four[i] = tex
    end
    for _, token in ipairs(UF.ICON_CLASSES) do newTile(row, token, className(token), token) end
    newTile(row, "npc", L["NPCs"])
end

local function paintTiles(width)
    local icons, picks = get("icons"), get("classIcons")
    local step = (width + TILE_GAP) / #G.tiles
    for i, b in ipairs(G.tiles) do
        b:SetSize(math.floor(step - TILE_GAP), TILE_H)
        b.name:SetWidth(math.floor(step - TILE_GAP) - 2)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", G.row, "TOPLEFT", math.floor((i - 1) * step), 0)
        b.SetOn(b.view == G.view)
        if b.four then
            for n, tex in ipairs(b.four) do classArt(tex, b.fourOf[n], icons, picks) end
        elseif b.view == "npc" then
            npcFace(b.icon)
        else
            classArt(b.icon, b.view, icons, picks)
            setDot(b, pickOf(b.view) ~= nil)
        end
    end
end

-- The filter chips, one per addon with something in this view. Returns the
-- height they take.
local function layChips(list, width)
    local cards, focus, had = {}, nil, { faces = true }
    for _, s in ipairs(list) do
        if not had[s.source] then
            had[s.source] = true
            local card = { group = { label = s.name }, source = s.source }
            cards[#cards + 1] = card
            if s.source == G.source then focus = card end
        end
    end
    if not focus then G.source = nil end
    G.chips.Set(cards, focus)
    G.chips:SetShown(#cards > 1)
    local h = G.chips.Layout(width - SEARCH_W - 8)
    return #cards > 1 and h or 0
end

-- The NPC view's switch, at the top of its sets.
local function buildSwitch()
    local r = CreateFrame("Frame", nil, G.body)
    r:SetPoint("TOPLEFT", G.body, "TOPLEFT", 0, 0)
    r:SetPoint("TOPRIGHT", G.body, "TOPRIGHT", 0, 0)
    r:SetHeight(SWITCH_H)
    local name = W.Font(r, W.BODY, SIZE.body, C.text)
    name:SetPoint("LEFT", r, "LEFT", 0, 0)
    name:SetText(L["NPC portraits"])
    G.npcRow, G.npcSwitch = r, W.Switch(r)
    G.npcSwitch:SetPoint("RIGHT", r, "RIGHT", -2, 0)
    G.npcSwitch:SetScript("OnClick", function() set("npc", get("npc") ~= true) end)
    local desc = W.Font(r, W.BODY, SIZE.small, C.dim)
    desc:SetPoint("LEFT", name, "RIGHT", 10, 0)
    desc:SetPoint("RIGHT", G.npcSwitch, "LEFT", -10, 0)
    desc:SetText(L["Off: each frame shows NPCs its own way"])
end

-- Puts count pieces in a grid of cols, w x h with gap between, from y down.
-- Returns the y under it.
local function grid(y, count, cols, w, h, gap, piece)
    for i = 1, count do
        local col, line = (i - 1) % cols, math.floor((i - 1) / cols)
        piece(i):SetPoint("TOPLEFT", G.body, "TOPLEFT", col * (w + gap), -(y + line * (h + gap)))
    end
    return y + math.ceil(count / cols) * (h + gap) + 4
end

-- Draws the view's sets. Returns their height.
local function fill(list, width)
    local npc, all = G.view == "npc", G.view == "all"
    local y, heads, cards, cells = 0, 0, 0, 0
    G.npcRow:SetShown(npc)
    if npc then
        G.npcSwitch.SetOn(get("npc") == true)
        y = SWITCH_H
    end
    if not npc and not all and G.query == "" and not G.source then
        cells = 1
        local b = nth(G.cells, 1, newCell)
        b:SetPoint("TOPLEFT", G.body, "TOPLEFT", 0, 0)
        fillCell(b, { key = "", name = L["Same as all"] })
        y = CELL_H
    end
    for _, s in ipairs(list) do
        local items = {}
        if not G.source or s.source == G.source then
            for _, item in ipairs(s.items) do
                if matches(item.name) or matches(s.title) then items[#items + 1] = item end
            end
        end
        if #items > 0 then
            heads = heads + 1
            local fs = nth(G.heads, heads, newHead)
            fs:SetPoint("TOPLEFT", G.body, "TOPLEFT", 0, -y)
            fs:SetText(s.title)
            fs.english = s.source ~= "faces"   -- an addon's name
            W.TextAccent(fs)
            y = y + HEAD_H
            if npc or all then
                local cols = math.max(1, math.floor((width + CARD_GAP) / (CARD_MIN + CARD_GAP)))
                local w = math.floor((width - (cols - 1) * CARD_GAP) / cols)
                y = grid(y, #items, cols, w, items[1].line and FACE_H or CARD_H, CARD_GAP, function(i)
                    cards = cards + 1
                    local c = nth(G.cards, cards, newCard)
                    fillCard(c, items[i], w)
                    return c
                end)
            else
                local cols = math.max(1, math.floor((width + CELL_GAP) / (CELL_W + CELL_GAP)))
                y = grid(y, #items, cols, CELL_W, CELL_H, CELL_GAP, function(i)
                    cells = cells + 1
                    local b = nth(G.cells, cells, newCell)
                    fillCell(b, items[i])
                    return b
                end)
            end
        end
    end
    hideFrom(G.heads, heads + 1)
    hideFrom(G.cards, cards + 1)
    hideFrom(G.cells, cells + 1)
    G.empty:SetShown(cards + cells == 0)
    return math.max(y, HEAD_H + 8)
end

-- The view: "all", a class, or "npc".
function G.Show(view)
    if G.view == view then return end
    G.view, G.query = view, ""
    if not G.row then return end
    G.search:SetText("")
    refresh()
    M.Fade(G.body, 0, 1, M.FAST)
end

G.view, G.query = "all", ""

-- The page's one row: the whole gallery.
G.Row = {
    type = "custom", label = "Portrait icons",
    search = "class icons icon style jiberish fabled npc portraits npc portrait look plugin icon pack",
    alsoKeys = { "portraits.icons", "portraits.npc", "portraits.npcLook" },
    build = function(row)
        G.row = row
        G.cards, G.cells, G.heads = {}, {}, {}
        buildTiles(row)
        G.search = W.Input(row, { search = true, hint = L["Search sets..."], onChange = function(text)
            local q = string.lower(text or "")
            if q == G.query then return end
            G.query = q
            refresh()
        end })
        G.search:SetWidth(SEARCH_W)
        G.search:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -(TILE_H + GAP))
        G.chips = W.Chips(row, function(card)
            G.source = card and card.source or nil
            refresh()
        end)
        G.chips:SetPoint("TOPLEFT", G.search, "TOPRIGHT", 8, -1)
        G.body = CreateFrame("Frame", nil, row)
        G.empty = W.Font(G.body, W.BODY, SIZE.body, C.dim)
        G.empty:SetPoint("TOPLEFT", G.body, "TOPLEFT", 0, -8)
        G.empty:SetText(L["No sets match."])
        buildSwitch()
    end,
    update = function()
        local width = DUI.OptionsPanel.ContentWidth()
        local list = sections()
        paintTiles(width)
        local top = TILE_H + GAP + math.max(W.INPUT_H, layChips(list, width)) + GAP
        G.body:ClearAllPoints()
        G.body:SetPoint("TOPLEFT", G.row, "TOPLEFT", 0, -top)
        local h = fill(list, width)
        G.body:SetSize(width, h)
        G.total = top + h
    end,
    height = function() return G.total or TILE_H end,
}

DUI.On("StyleChanged", function()
    for _, b in ipairs(lights) do paintLit(b) end
end)
DUI.On("NpcPortraitsChanged", refresh)
DUI.On("ClassIconsChanged", refresh)
