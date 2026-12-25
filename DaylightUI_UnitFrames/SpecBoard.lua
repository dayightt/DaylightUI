-- Retail's Portrait Icons options page: every spec on one board, each with the
-- icon it wears. A click opens a spec on the right, with every icon there is
-- for it. Along the top: whether everyone shows their class or their spec, and
-- whose icons those are. Forever, which has no specs to pick, keeps the
-- gallery (IconGallery.lua).

local _, ns = ...
local DUI = DaylightUI
local UF, G = ns.UF, ns.IconGallery
local W, Style = DUI.Widgets, DUI.Style
local M, L = DUI.Motion, DUI.L
local SIZE, INK = Style.SIZE, Style.INK
local C = W.COLORS
local kit = G.kit
local get, set, nth, hideFrom = kit.get, kit.set, kit.nth, kit.hideFrom

local B = {}
ns.SpecBoard = B

local GAP = 10                            -- between the board and the drawer
local CARD_H, CARD_GAP_X, CARD_GAP_Y, CARD_MIN = 74, 6, 4, 225
local CARD_PAD, SPEC_Y, SPEC_H, SPEC_ICON = 9, 17, 53, 31
local RING = 7                            -- how much wider the dark ring is than its icon
local DRAWER_W, DRAWER_PAD, DRAWER_ICON = 280, 13, 80
local HEAD_Y, HEAD_H = 108, 19            -- the first addon's name, and its height
local CELL_W, CELL_H, CELL_GAP, CELL_ICON, CELLS = 82, 74, 4, 43, 3
local BUTTON_H = 25

-- ---------------------------------------------------------------------
-- The picks
-- ---------------------------------------------------------------------

local function wornBy(token, id)
    return UF.PickFor(token, id, get("icons"), get("classIcons"), get("specIcons"))
end

-- What the spec shows without a pick of its own.
local function inherited(token) return UF.PickFor(token, nil, get("icons"), get("classIcons")) end

local function pick(token, id, key)
    if key == inherited(token) then key = nil end
    set("specIcons." .. id, key)
end

-- Every spec of the class wears what this one does.
local function giveClass(token, id)
    local key = wornBy(token, id)
    DUI.Batch(function()
        G.ClearSpecs(token)
        if key == get("icons") then key = nil end
        set("classIcons." .. token, key)
    end)
end

local function giveAll(key)
    DUI.Batch(function() G.UseAll(key) end)
end

-- Whether everyone shows their spec, and the switch between the two. The way
-- back finds the class set you had.
local lastClass
local function showsSpec() return UF.SPEC_STYLES[get("icons")] ~= nil end
local function show(spec)
    if showsSpec() == spec then return end
    local was = get("icons")
    if spec then lastClass = was end
    giveAll(not spec and lastClass or UF.SpecTwin(was))
end

local function setChoices(spec)
    if spec then return UF.SpecStyleChoices() end
    local _, order = UF.IconStyleChoices()
    return order
end

-- The heading over it already says whose it is.
local function setName(key)
    if key == "daylightbare" then return L["No background"] end
    return L[UF.ClassIconName(key) or key]
end

-- The set every spec wears, or nil with sets mixed.
local function everyones()
    local all = get("icons")
    for _, token in ipairs(UF.ICON_CLASSES) do
        for _, s in ipairs(ns.UnitSpec.List(token)) do
            if wornBy(token, s.id) ~= all then return nil end
        end
    end
    return all
end

-- ---------------------------------------------------------------------
-- The pieces
-- ---------------------------------------------------------------------

local function circle(parent, size, color, layer)
    local t = parent:CreateTexture(nil, "BORDER", nil, layer)
    t:SetTexture(DUI.MEDIA .. "shape-circle.png")
    t:SetSize(size, size)
    W.Tint(t, color)
    return t
end

-- An icon in a dark ring, like the ring on a frame. b.icon is the picture.
local function socket(b, size, ...)
    b.ring = circle(b, size + RING, Style.BORDER, 0)
    b.ring:SetPoint(...)
    circle(b, size + RING - 2, Style.BAND, 1):SetPoint("CENTER", b.ring, "CENTER", 0, 0)
    circle(b, size + 2, Style.BORDER, 2):SetPoint("CENTER", b.ring, "CENTER", 0, 0)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(size, size)
    b.icon:SetPoint("CENTER", b.ring, "CENTER", 0, 0)
end

-- Square pictures get cut round. The rest are round already, or have no
-- background to cut.
local function cutRound(b, round)
    if round and not b.mask then
        b.mask = b:CreateMaskTexture()
        b.mask:SetTexture(DUI.MEDIA .. "crest-disc.png", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        b.mask:SetAllPoints(b.icon)
    end
    if (b.cut or false) == round then return end
    b.cut = round
    if round then b.icon:AddMaskTexture(b.mask) else b.icon:RemoveMaskTexture(b.mask) end
end

-- Draws the icon a spec has in a set, and fades it in when it's a new one.
local function paintSpec(b, token, id, key)
    local style = UF.StyleFor(token, id, key)
    local file, l, r, t, bt = UF.ClassIcon(token, style)
    b.icon:SetTexture(file)
    b.icon:SetTexCoord(l or 0, r or 1, t or 0, bt or 1)
    cutRound(b, UF.SquareIcon(style))
    local art = token .. ":" .. tostring(style)
    if b.art and b.art ~= art and b.of == id and b:IsVisible() then M.Fade(b.icon, 0, 1, M.FAST) end
    b.art, b.of = art, id
end

local function nameTip(self) W.NameTip(self, self.name:GetText()) end

local function newSpec(card)
    local b = CreateFrame("Button", nil, card)
    socket(b, SPEC_ICON, "TOP", b, "TOP", 0, -2)
    b.name = W.Font(b, W.BODY, SIZE.tiny, INK.TEXT, "CENTER")
    b.name:SetPoint("BOTTOM", b, "BOTTOM", 0, 2)
    b.name.english = true   -- the game's own word
    kit.lit(b, nameTip)
    b:SetScript("OnClick", function(self) B.Pick(self.token, self.spec) end)
    return b
end

local function dressCard(c)
    c.back = W.Round(c, "BACKGROUND")
    c.back:SetAllPoints(c)
    W.Tint(c.back, C.card)
    c.line = W.Round(c, "BORDER", 0, true)
    c.line:SetAllPoints(c)
    W.Tint(c.line, C.cardEdge)
    return c
end

local function newCard(parent, kind)
    local c = dressCard(CreateFrame(kind, nil, parent))
    c.name = W.Font(c, W.BODY, SIZE.small, INK.TEXT)
    c.name:SetPoint("TOPLEFT", c, "TOPLEFT", CARD_PAD, -5)
    return c
end

local function newCell(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(CELL_W, CELL_H)
    socket(b, CELL_ICON, "TOP", b, "TOP", 0, -4)
    b.name = W.Font(b, W.BODY, SIZE.tiny, INK.TEXT, "CENTER")
    b.name:SetPoint("BOTTOM", b, "BOTTOM", 0, 5)
    b.name:SetWidth(CELL_W - 4)
    kit.lit(b, nameTip)
    b:SetScript("OnClick", function(self)
        if B.token then pick(B.token, B.spec, self.key) else kit.useNpc(self.key) end
    end)
    return b
end

-- ---------------------------------------------------------------------
-- What the drawer offers
-- ---------------------------------------------------------------------

-- { { title, items = { { key, name, look } } } }
local function sections()
    local list, byTitle = {}, {}
    local function add(title, item)
        local s = byTitle[title]
        if not s then
            s = { title = title, items = {} }
            byTitle[title], list[#list + 1] = s, s
        end
        s.items[#s.items + 1] = item
    end
    if not B.token then
        local values, order = UF.NpcLookChoices()
        for _, key in ipairs(order) do
            local look = UF.NpcIconSet(key)
            local _, title
            if look.owner then _, title = UF.AddOnSource(look.owner) else _, title = UF.IconSource(look.friendly) end
            add(look.group and title .. " · " .. look.group or title,
                { key = key, name = key == "daylightbare" and setName(key) or L[values[key]], look = look })
        end
        return list
    end
    -- The spec's own pictures, then the class's, other addons' under their name.
    for _, key in ipairs(setChoices(true)) do add(L["Spec icon"], { key = key, name = setName(key) }) end
    for _, key in ipairs(setChoices(false)) do
        local title = L["Class icon"]
        if not UF.ICON_BUILT_IN[key] then
            local _, addon, group = UF.IconStyleSource(key)
            title = title .. " · " .. (group and addon .. " · " .. group or addon)
        end
        add(title, { key = key, name = setName(key) })
    end
    return list
end

-- An older pick of one of Jiberish's spec pictures for the class is the same
-- picture as the set's.
local function isWorn(worn, key)
    return worn == key or key == "fabledspec" and worn == "spec:" .. tostring(B.spec)
end

-- ---------------------------------------------------------------------
-- Laying it out
-- ---------------------------------------------------------------------

-- One line of choices: its name, then its chips, wrapping. Returns the y under it.
local function layChips(row, chips, label, keys, onPick, lit, nameOf, pad, start, width, y)
    label:ClearAllPoints()
    label:SetPoint("LEFT", row, "TOPLEFT", pad, -(y + W.CHIP_HEIGHT / 2))
    local x = start
    for i, key in ipairs(keys) do
        local b = nth(chips, i, function()
            local chip = W.Chip(row)
            chip:SetScript("OnClick", function(self) onPick(self.key) end)
            return chip
        end)
        b.key = key
        b.text:SetText(nameOf(key))
        b.FitWidth()
        if x > start and x + b:GetWidth() > width then x, y = start, y + W.CHIP_HEIGHT + W.CHIP_GAP end
        b:SetPoint("TOPLEFT", row, "TOPLEFT", pad + x, -y)
        if (b.on or false) ~= (key == lit) then b.SetOn(key == lit) end
        x = x + b:GetWidth() + W.CHIP_GAP
    end
    hideFrom(chips, #keys + 1)
    return y + W.CHIP_HEIGHT
end

local SHOWS = { "class", "spec" }
local function showName(key) return key == "spec" and L["Spec"] or CLASS or L["Class"] end

local function layTop(row, board, pad, width)
    local start = math.ceil(math.max(board.everyone:GetStringWidth(), board.icons:GetStringWidth())) + 9
    local spec = showsSpec()
    local y = layChips(row, board.shows, board.everyone, SHOWS, function(key) show(key == "spec") end,
        spec and "spec" or "class", showName, pad, start, width, 0)
    return layChips(row, board.chips, board.icons, setChoices(spec), giveAll, everyones(), setName, pad, start, width, y + W.CHIP_GAP)
end

local function fillClass(board, card, token, w, first)
    card.name:SetText(kit.className(token))
    W.TextColor(card.name, { Style.ClassTextColor(token) })
    card.name.english = true   -- the game's own word
    local specs = ns.UnitSpec.List(token)
    local step = (w - 2 * CARD_PAD) / math.max(1, #specs)
    for i, s in ipairs(specs) do
        local b = nth(board.specs, first + i, function() return newSpec(card) end)
        b.token, b.spec = token, s.id
        b:SetSize(math.floor(step) - 3, SPEC_H)
        b:SetPoint("TOPLEFT", card, "TOPLEFT", CARD_PAD + math.floor((i - 1) * step), -SPEC_Y)
        b.name:SetText(s.name)
        b.name:SetWidth(math.floor(step) - 3)
        W.TextColor(b.name, Style.SpecColor(s.id) or INK.TEXT)
        paintSpec(b, token, s.id, wornBy(token, s.id))
        b.SetOn(B.spec == s.id)
    end
    return first + #specs
end

-- The class cards, then the NPCs. Returns their height.
local function layBoard(board, x, top, width)
    local cols = math.max(1, math.floor((width + CARD_GAP_X) / (CARD_MIN + CARD_GAP_X)))
    local w = math.floor((width - (cols - 1) * CARD_GAP_X) / cols)
    local classes, specs = UF.ICON_CLASSES, 0
    for i = 1, #classes + 1 do
        local card = board.cards[i]
        card:ClearAllPoints()
        card:SetSize(w, CARD_H)
        card:SetPoint("TOPLEFT", board.row, "TOPLEFT", x + (i - 1) % cols * (w + CARD_GAP_X),
            -(top + math.floor((i - 1) / cols) * (CARD_H + CARD_GAP_Y)))
        if classes[i] then
            specs = fillClass(board, card, classes[i], w, specs)
        else
            local values = UF.NpcLookChoices()
            card.set:SetText(get("npc") == true and L[values[get("npcLook")] or ""] or NONE or L["None"])
            card.SetOn(not B.token)
        end
    end
    return math.ceil((#classes + 1) / cols) * (CARD_H + CARD_GAP_Y) - CARD_GAP_Y
end

-- What is picked on the board, large, over the sets it can wear. Returns the
-- height it needs.
local function fillDrawer(board)
    local worn
    if B.token then
        local s = ns.UnitSpec.Info(B.spec)
        worn = wornBy(B.token, B.spec)
        paintSpec(board.portrait, B.token, B.spec, worn)
        board.title:SetText(s and s.name or "")
        W.TextColor(board.title, Style.SpecColor(B.spec) or INK.VALUE)
        board.sub:SetText(kit.className(B.token))
        W.TextColor(board.sub, { Style.ClassTextColor(B.token) })
        board.every.text:SetText(string.format(L["Use for every %s spec"], kit.className(B.token)))
    else
        worn = get("npc") == true and get("npcLook") or nil
        kit.npcArt(board.portrait.icon, UF.NpcIconSet(get("npcLook")), 1)
        cutRound(board.portrait, false)
        board.portrait.art = nil
        board.title:SetText(L["NPCs"])
        W.TextColor(board.title, INK.VALUE)
        board.sub:SetText(board.cards[#board.cards].set:GetText())
        W.TextColor(board.sub, INK.LABEL)
    end
    board.every:SetShown(B.token ~= nil)
    local y, heads, cells = HEAD_Y, 0, 0
    for _, s in ipairs(sections()) do
        heads = heads + 1
        local fs = nth(board.heads, heads, function()
            local h = W.Font(board.sets, W.BODY, SIZE.small, INK.TEXT)
            h:SetHeight(HEAD_H)
            h:SetJustifyV("MIDDLE")
            h.english = true   -- an addon's name
            return h
        end)
        fs:SetPoint("TOPLEFT", board.sets, "TOPLEFT", DRAWER_PAD, -y)
        fs:SetWidth(DRAWER_W - 2 * DRAWER_PAD)
        fs:SetText(s.title)
        W.TextAccent(fs)
        y = y + HEAD_H
        for i, item in ipairs(s.items) do
            cells = cells + 1
            local b = nth(board.cells, cells, function() return newCell(board.sets) end)
            b.key = item.key
            b.name:SetText(item.name)
            if item.look then
                kit.npcArt(b.icon, item.look, 1)
                cutRound(b, false)
                b.art = nil
            else
                paintSpec(b, B.token, B.spec, item.key)
            end
            b:SetPoint("TOPLEFT", board.sets, "TOPLEFT", DRAWER_PAD + (i - 1) % CELLS * (CELL_W + CELL_GAP),
                -(y + math.floor((i - 1) / CELLS) * (CELL_H + CELL_GAP)))
            b.SetOn(isWorn(worn, item.key))
        end
        y = y + math.ceil(#s.items / CELLS) * (CELL_H + CELL_GAP) + 4
    end
    hideFrom(board.heads, heads + 1)
    hideFrom(board.cells, cells + 1)
    return y + (B.token and BUTTON_H + 8 or 0) + DRAWER_PAD
end

-- ---------------------------------------------------------------------
-- The page
-- ---------------------------------------------------------------------

local function refresh()
    if B.row and B.row:IsVisible() then DUI.OptionsPanel.Refresh() end
end

-- Opens a spec in the drawer, or with nothing the NPCs.
function B.Pick(token, id)
    if B.token == token and B.spec == id then return end
    B.token, B.spec = token, id
    refresh()
    if B.row then M.Fade(B.row.board.sets, 0, 1, M.FAST) end
end

-- Your own spec to start with.
local function start()
    if B.started then return end
    local _, mine = UnitClass("player")
    local token = type(mine) == "string" and #ns.UnitSpec.List(mine) > 0 and mine or UF.ICON_CLASSES[1]
    local first = ns.UnitSpec.List(token)[1]
    if not first then return end
    B.started, B.token, B.spec = true, token, ns.UnitSpec.Yours() or first.id
end

local function buildDrawer(row, board)
    local d = dressCard(CreateFrame("Frame", nil, row))
    d:SetWidth(DRAWER_W)
    board.drawer = d
    -- What fades in with another spec; the drawer itself stays.
    local sets = CreateFrame("Frame", nil, d)
    sets:SetAllPoints(d)
    board.sets = sets
    board.portrait = CreateFrame("Frame", nil, sets)
    board.portrait:SetSize(DRAWER_ICON + RING, DRAWER_ICON + RING)
    board.portrait:SetPoint("TOPLEFT", sets, "TOPLEFT", 10, -10)
    socket(board.portrait, DRAWER_ICON, "CENTER", board.portrait, "CENTER", 0, 0)
    board.title = W.Font(sets, W.BODY, SIZE.title, INK.VALUE)
    board.title:SetPoint("BOTTOMLEFT", board.portrait, "RIGHT", 9, -2)
    board.title:SetPoint("RIGHT", sets, "RIGHT", -DRAWER_PAD, 0)
    board.sub = W.Font(sets, W.BODY, SIZE.body, INK.LABEL)
    board.sub:SetPoint("TOPLEFT", board.portrait, "RIGHT", 9, -7)
    board.sub:SetPoint("RIGHT", sets, "RIGHT", -DRAWER_PAD, 0)
    board.every = W.Button(sets, "", BUTTON_H)
    board.every:SetPoint("BOTTOMLEFT", sets, "BOTTOMLEFT", DRAWER_PAD, DRAWER_PAD)
    board.every:SetPoint("BOTTOMRIGHT", sets, "BOTTOMRIGHT", -DRAWER_PAD, DRAWER_PAD)
    board.every:SetScript("OnClick", function()
        if B.token then giveClass(B.token, B.spec) end
    end)
end

-- The page's one row: the whole board.
B.Row = {
    type = "custom", label = "Portrait icons",
    search = "spec icons specialization class icons icon style jiberish fabled npc portraits npc icons plugin icon pack",
    alsoKeys = { "portraits.icons", "portraits.classIcons", "portraits.specIcons", "portraits.npc", "portraits.npcLook" },
    build = function(row)
        -- The page and the search results each have a board of their own.
        local board = { row = row, shows = {}, chips = {}, cards = {}, specs = {}, cells = {}, heads = {} }
        row.board = board
        board.everyone = W.Font(row, W.BODY, SIZE.small, INK.LABEL)
        board.everyone:SetText(L["Everyone shows"])
        board.icons = W.Font(row, W.BODY, SIZE.small, INK.LABEL)
        board.icons:SetText(L["Icons"])
        for i = 1, #UF.ICON_CLASSES do board.cards[i] = newCard(row, "Frame") end
        local npc = newCard(row, "Button")
        kit.lit(npc)
        npc:SetScript("OnClick", function() B.Pick(nil, nil) end)
        npc.name:SetText(L["NPCs"])
        npc.set = W.Font(npc, W.BODY, SIZE.small, INK.LABEL)
        npc.set:SetPoint("LEFT", npc, "LEFT", CARD_PAD, 0)
        npc.set:SetPoint("RIGHT", npc, "RIGHT", -CARD_PAD, 0)
        board.cards[#board.cards + 1] = npc
        buildDrawer(row, board)
    end,
    update = function(row)
        B.row = row
        start()
        local board = row.board
        -- In the results it sits in a card, clear of its edges.
        local pad = row.inResults and W.PAD or 0
        local width = DUI.OptionsPanel.ContentWidth() - 2 * pad
        local top = layTop(row, board, pad, width) + 9
        local h = layBoard(board, pad, top, width - DRAWER_W - GAP)
        h = math.max(h, fillDrawer(board))
        board.drawerX = pad + width - DRAWER_W
        board.drawer:ClearAllPoints()
        board.drawer:SetPoint("TOPLEFT", row, "TOPLEFT", board.drawerX, -top)
        board.drawer:SetHeight(h)
        row.total = top + h
    end,
    height = function(row) return row.total or CARD_H end,
}

DUI.On("NpcPortraitsChanged", refresh)
DUI.On("ClassIconsChanged", refresh)
