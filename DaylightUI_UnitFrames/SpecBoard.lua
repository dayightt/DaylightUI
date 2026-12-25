-- The Portrait Icons options page. Along the top: whether everyone shows their
-- class or their spec, and whose icons those are. Under it a board of every
-- class, or of every spec, each with the icon it wears. A click opens one on the
-- right, with every icon there is for it, from Daylight UI and from other
-- addons. Forever's specs are its talent trees.

local _, ns = ...
local DUI = DaylightUI
local UF = ns.UF
local W, Style = DUI.Widgets, DUI.Style
local M, L = DUI.Motion, DUI.L
local SIZE, INK = Style.SIZE, Style.INK
local C = W.COLORS

local B = {}
ns.SpecBoard = B

local GAP = 10                            -- between the board and the drawer
local CARD_H, CARD_GAP_X, CARD_GAP_Y, CARD_MIN = 74, 6, 4, 225
local CLASS_H, CLASS_ICON = 58, 40        -- a class's tile
local CARD_PAD, SPEC_Y, SPEC_H, SPEC_ICON = 9, 17, 53, 31
local RING = 7                            -- how much wider the dark ring is than its icon
local DRAWER_W, DRAWER_PAD, DRAWER_ICON = 280, 13, 80
local HEAD_Y, HEAD_H = 108, 19            -- the first addon's name, and its height
local CELL_W, CELL_H, CELL_GAP, CELL_ICON, CELLS = 82, 74, 4, 43, 3
local BUTTON_H = 25

-- ---------------------------------------------------------------------
-- The picks
-- ---------------------------------------------------------------------

local function get(key) return DUI:Get("UnitFrames", "portraits." .. key) end
local function set(key, v) DUI:Set("UnitFrames", "portraits." .. key, v) end

local function pickOf(token)
    local t = get("classIcons")
    local p = type(t) == "table" and t[token]
    return type(p) == "string" and p ~= "" and p or nil
end

-- Takes back the picks of single specs of one class or of all.
function B.ClearSpecs(token)
    local t = get("specIcons")
    if type(t) ~= "table" then return end
    local ids = {}
    for id in pairs(t) do
        local s = token and ns.UnitSpec.Info(tonumber(id))
        if not token or s and s.token == token then ids[#ids + 1] = id end
    end
    for _, id in ipairs(ids) do set("specIcons." .. id, nil) end
end

local function clearPicks()
    B.ClearSpecs()
    for _, token in ipairs(UF.ICON_CLASSES) do
        if pickOf(token) then set("classIcons." .. token, nil) end
    end
end

function B.UseAll(key)
    DUI.DB.Root().specIconsAsked = true   -- picked here, so there's nothing left to ask
    clearPicks()
    set("icons", key)
end

function B.Reset()
    local d = ns.DEFAULTS.portraits
    clearPicks()
    for _, key in ipairs({ "icons", "npc", "npcLook" }) do
        if get(key) ~= d[key] then set(key, d[key]) end
    end
end

local function wornBy(token, id)
    return UF.PickFor(token, id, get("icons"), get("classIcons"), get("specIcons"))
end

-- What the spec shows without a pick of its own.
local function inherited(token) return UF.PickFor(token, nil, get("icons"), get("classIcons")) end

local function pick(token, id, key)
    if key == inherited(token) then key = nil end
    set("specIcons." .. id, key)
end

local function pickClass(token, key)
    DUI.Batch(function()
        B.ClearSpecs(token)
        if key == get("icons") then key = nil end
        set("classIcons." .. token, key)
    end)
end

local function giveAll(key)
    DUI.Batch(function() B.UseAll(key) end)
end

-- Whether everyone shows their spec, and the switch between the two. The way
-- back finds the set and the single picks you had.
local function showsSpec() return UF.SpecSet(get("icons")) ~= nil end
local had = {}
local function show(spec)
    if showsSpec() == spec then return end
    local was = { icons = get("icons"), classIcons = {}, specIcons = {} }
    for _, picks in ipairs({ "classIcons", "specIcons" }) do
        for k, v in pairs(get(picks) or {}) do was[picks][k] = v end
    end
    had[not spec] = was
    local back = had[spec]
    DUI.Batch(function()
        B.UseAll(back and back.icons or UF.SpecTwin(was.icons))
        for _, picks in ipairs({ "classIcons", "specIcons" }) do
            for k, v in pairs(back and back[picks] or {}) do set(picks .. "." .. k, v) end
        end
    end)
end

local function setChoices(spec)
    if spec then return UF.SpecStyleChoices() end
    local _, order = UF.IconStyleChoices()
    return order
end

local function setName(key) return L[UF.ClassIconName(key) or key] end

-- Under an icon in the drawer, where there is less room.
local function cellName(key)
    if key == "daylightbare" or key == "daylightspecbare" then return L["No background"] end
    return setName(key)
end

-- The set that is really drawn for a pick: one whose addon is gone shows as
-- Daylight UI's.
local function drawn(key)
    if type(key) ~= "string" or UF.SPEC_STYLES[key] then return key end
    local spec = UF.SpecSet(key) ~= nil
    if not spec and key:find(":%d+$") then return key end
    for _, k in ipairs(setChoices(spec)) do
        if k == key then return key end
    end
    return spec and "daylightspec" or "daylight"
end

-- The set every class or spec wears, or nil with sets mixed.
local function everyones()
    local all = get("icons")
    if not showsSpec() then
        local one = get("specIcons")
        if type(one) == "table" and next(one) then return nil end
        for _, token in ipairs(UF.ICON_CLASSES) do
            if inherited(token) ~= all then return nil end
        end
        return drawn(all)
    end
    for _, token in ipairs(UF.ICON_CLASSES) do
        for _, s in ipairs(ns.UnitSpec.List(token)) do
            if wornBy(token, s.id) ~= all then return nil end
        end
    end
    return drawn(all)
end

-- ---------------------------------------------------------------------
-- The pieces
-- ---------------------------------------------------------------------

local function className(token)
    local names = LOCALIZED_CLASS_NAMES_MALE
    local n = type(names) == "table" and names[token]
    if type(n) == "string" then return n end
    return token:sub(1, 1) .. token:sub(2):lower()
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

-- Picking an NPC set turns it on for every frame set to Icon, also one that
-- kept showing faces from before.
local function useNpc(key)
    for id, d in pairs(ns.DEFAULTS) do
        if type(d) == "table" and d.portrait ~= nil and DUI:Get("UnitFrames", id .. ".portrait") == "class"
            and DUI:Get("UnitFrames", id .. ".npcFace") ~= nil then
            DUI:Set("UnitFrames", id .. ".npcFace", nil)
        end
    end
    if get("npc") ~= true then set("npc", true) end
    set("npcLook", key)
end

-- A hover fill and, when picked, an accent edge, both eased. The textures are
-- made the first time they show: there are many icons and few are ever lit.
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

local function lit(b, tip)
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
    b.ringBand = circle(b, size + RING - 2, Style.BAND, 1)
    b.ringBand:SetPoint("CENTER", b.ring, "CENTER", 0, 0)
    b.ringHole = circle(b, size + 2, Style.BORDER, 2)
    b.ringHole:SetPoint("CENTER", b.ring, "CENTER", 0, 0)
    b.iconSize = size
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(size, size)
    b.icon:SetPoint("CENTER", b.ring, "CENTER", 0, 0)
end

-- An icon without a background stands on its own, as wide as the ring was.
local BARE = { daylightbare = true, daylightspecbare = true }
local function noRing(b, bare)
    if (b.bare or false) == bare then return end
    b.bare = bare
    for _, t in ipairs({ b.ring, b.ringBand, b.ringHole }) do t:SetShown(not bare) end
    local size = b.iconSize + (bare and RING or 0)
    b.icon:SetSize(size, size)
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
    noRing(b, BARE[tostring(style):match("^[^:]+")] == true)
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
    lit(b, nameTip)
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
    b.name:SetWidth(CELL_W + CELL_GAP - 2)
    lit(b, nameTip)
    b:SetScript("OnClick", function(self)
        if not B.token then useNpc(self.key)
        elseif showsSpec() then pick(B.token, B.spec, self.key)
        else pickClass(B.token, self.key) end
    end)
    return b
end

-- A class on the board, or the NPCs: its icon, its name and the set it wears.
local function newClass(row)
    local b = dressCard(CreateFrame("Button", nil, row))
    socket(b, CLASS_ICON, "LEFT", b, "LEFT", CARD_PAD - 2, 0)
    b.name = W.Font(b, W.BODY, SIZE.body, INK.TEXT)
    b.name:SetPoint("BOTTOMLEFT", b.ring, "RIGHT", 10, 1)
    b.name:SetPoint("RIGHT", b, "RIGHT", -CARD_PAD, 0)
    b.name:SetWordWrap(false)
    b.set = W.Font(b, W.BODY, SIZE.small, INK.LABEL)
    b.set:SetPoint("TOPLEFT", b.ring, "RIGHT", 10, -2)
    b.set:SetPoint("RIGHT", b, "RIGHT", -CARD_PAD, 0)
    b.set:SetWordWrap(false)
    b.set.english = true   -- can be an addon's name
    lit(b)
    b:SetScript("OnClick", function(self) B.Pick(self.token, nil) end)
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
                { key = key, name = key == "daylightbare" and cellName(key) or L[values[key]], look = look })
        end
        return list
    end
    -- A spec's own pictures, then the class's, other addons' under their name.
    local spec = showsSpec()
    local also = UF.SPEC_ALSO[B.spec]
    for _, key in ipairs(spec and setChoices(true) or {}) do
        local title, set = L["Spec icon"], UF.PluginIconSet(UF.PluginSpecKey(key))
        if set then
            local _, addon, group = UF.IconStyleSource(key)
            title = title .. " · " .. (group and addon .. " · " .. group or addon)
        end
        add(title, { key = key, name = cellName(key) })
        if also and (set and set.specs[also.id] or key:find("^daylightspec") and UF.SPEC_ART[also.id]) then
            add(title, { key = key .. ":" .. also.id, name = also.name })
        end
    end
    for _, key in ipairs(setChoices(false)) do
        local title = L["Class icon"]
        local folder, addon, group = UF.IconStyleSource(key)
        if folder ~= "DaylightUI" then
            title = title .. " · " .. (group and addon .. " · " .. group or addon)
        end
        add(title, { key = key, name = cellName(key) })
    end
    -- A class can wear one of Jiberish's spec pictures.
    local pack = not spec and UF.IconPack()
    if pack == UF.ICON_PACKS[1] then
        local _, addon = UF.AddOnSource(pack)
        for _, s in ipairs(ns.UnitSpec.List(B.token)) do
            local cell = UF.ICON_SPECS[s.id]
            if cell and cell[3] == B.token then
                add(L["Spec icon"] .. " · " .. addon, { key = "spec:" .. s.id, name = s.name })
            end
        end
    end
    return list
end

-- An older pick of one of Jiberish's spec pictures for the class is the same
-- picture as the set's.
local function isWorn(worn, key)
    worn = drawn(worn)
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
    card.name:SetText(className(token))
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
        W.TextColor(b.name, Style.SPEC_COLORS[s.id] or INK.TEXT)
        paintSpec(b, token, s.id, wornBy(token, s.id))
        b.SetOn(B.spec == s.id)
    end
    return first + #specs
end

local function npcSet()
    local values = UF.NpcLookChoices()
    return get("npc") == true and L[values[get("npcLook")] or ""] or NONE or L["None"]
end

-- A tile per class, then the NPCs.
local function layClasses(board, x, top, w, cols)
    local classes = UF.ICON_CLASSES
    for i = 1, #classes + 1 do
        local b, token = nth(board.classes, i, function() return newClass(board.row) end), classes[i]
        b.token = token
        b:SetSize(w, CLASS_H)
        b:SetPoint("TOPLEFT", board.row, "TOPLEFT", x + (i - 1) % cols * (w + CARD_GAP_X),
            -(top + math.floor((i - 1) / cols) * (CLASS_H + CARD_GAP_Y)))
        if token then
            local worn = inherited(token)
            b.name:SetText(className(token))
            b.name.english = true   -- the game's own word
            W.TextColor(b.name, { Style.ClassTextColor(token) })
            paintSpec(b, token, nil, worn)
            b.set:SetText(L[UF.ClassIconName(drawn(worn)) or ""])
        else
            b.name:SetText(L["NPCs"])
            npcArt(b.icon, UF.NpcIconSet(get("npcLook")), 1)
            noRing(b, BARE[get("npcLook")] == true)
            b.set:SetText(npcSet())
        end
        b.SetOn(B.token == token)
    end
    return math.ceil((#classes + 1) / cols) * (CLASS_H + CARD_GAP_Y) - CARD_GAP_Y
end

-- The board: a tile per class, or a card per class with its specs, then the
-- NPCs. Returns its height.
local function layBoard(board, x, top, width)
    local cols = math.max(1, math.floor((width + CARD_GAP_X) / (CARD_MIN + CARD_GAP_X)))
    local w = math.floor((width - (cols - 1) * CARD_GAP_X) / cols)
    local classes, specs = UF.ICON_CLASSES, 0
    local bySpec = showsSpec()
    local swapped = board.bySpec ~= nil and board.bySpec ~= bySpec
    board.bySpec = bySpec
    for _, c in ipairs(board.cards) do c:SetShown(bySpec) end
    if not bySpec then
        local h = layClasses(board, x, top, w, cols)
        if swapped then for i = 1, #classes + 1 do M.Fade(board.classes[i], 0, 1, M.FAST) end end
        return h
    end
    hideFrom(board.classes, 1)
    if swapped then for _, c in ipairs(board.cards) do M.Fade(c, 0, 1, M.FAST) end end
    for i = 1, #classes + 1 do
        local card = board.cards[i]
        card:ClearAllPoints()
        card:SetSize(w, CARD_H)
        card:SetPoint("TOPLEFT", board.row, "TOPLEFT", x + (i - 1) % cols * (w + CARD_GAP_X),
            -(top + math.floor((i - 1) / cols) * (CARD_H + CARD_GAP_Y)))
        if classes[i] then
            specs = fillClass(board, card, classes[i], w, specs)
        else
            card.set:SetText(npcSet())
            card.SetOn(not B.token)
        end
    end
    return math.ceil((#classes + 1) / cols) * (CARD_H + CARD_GAP_Y) - CARD_GAP_Y
end

-- What is picked on the board, large, over the sets it can wear. Returns the
-- height it needs.
local function fillDrawer(board)
    local worn
    local bySpec = showsSpec()
    -- A class's name is the game's own word: the title without specs, else the line under it.
    board.title.english, board.sub.english = B.token ~= nil and not bySpec, B.token ~= nil and bySpec
    if B.token and not bySpec then
        worn = inherited(B.token)
        paintSpec(board.portrait, B.token, nil, worn)
        board.title:SetText(className(B.token))
        W.TextColor(board.title, { Style.ClassTextColor(B.token) })
        board.sub:SetText(L[UF.ClassIconName(drawn(worn)) or ""])
        W.TextColor(board.sub, INK.LABEL)
    elseif B.token then
        local s = ns.UnitSpec.Info(B.spec)
        worn = wornBy(B.token, B.spec)
        paintSpec(board.portrait, B.token, B.spec, worn)
        board.title:SetText(s and s.name or "")
        W.TextColor(board.title, Style.SPEC_COLORS[B.spec] or INK.VALUE)
        board.sub:SetText(className(B.token))
        W.TextColor(board.sub, { Style.ClassTextColor(B.token) })
        board.every.text:SetText(string.format(L["Use for every %s spec"], className(B.token)))
    else
        worn = get("npc") == true and get("npcLook") or nil
        npcArt(board.portrait.icon, UF.NpcIconSet(get("npcLook")), 1)
        cutRound(board.portrait, false)
        noRing(board.portrait, BARE[get("npcLook")] == true)
        board.portrait.art = nil
        board.title:SetText(L["NPCs"])
        W.TextColor(board.title, INK.VALUE)
        board.sub:SetText(npcSet())
        W.TextColor(board.sub, INK.LABEL)
    end
    local every = B.token ~= nil and bySpec
    board.every:SetShown(every)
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
                npcArt(b.icon, item.look, 1)
                cutRound(b, false)
                noRing(b, BARE[item.key] == true)
                b.art = nil
            else
                paintSpec(b, B.token, bySpec and B.spec or nil, item.key)
            end
            b:SetPoint("TOPLEFT", board.sets, "TOPLEFT", DRAWER_PAD + (i - 1) % CELLS * (CELL_W + CELL_GAP),
                -(y + math.floor((i - 1) / CELLS) * (CELL_H + CELL_GAP)))
            b.SetOn(isWorn(worn, item.key))
        end
        y = y + math.ceil(#s.items / CELLS) * (CELL_H + CELL_GAP) + 4
    end
    hideFrom(board.heads, heads + 1)
    hideFrom(board.cells, cells + 1)
    return y + (every and BUTTON_H + 8 or 0) + DRAWER_PAD
end

-- ---------------------------------------------------------------------
-- The page
-- ---------------------------------------------------------------------

local function refresh()
    if B.row and B.row:IsVisible() then DUI.OptionsPanel.Refresh() end
end

-- Opens a spec in the drawer (without an id the class, and its first spec when
-- the board goes back to specs), or with nothing the NPCs.
function B.Pick(token, id)
    if token and not id then
        local s = ns.UnitSpec.Info(B.spec)
        id = s and s.token == token and B.spec or (ns.UnitSpec.List(token)[1] or {}).id
    end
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
        if B.token then pickClass(B.token, wornBy(B.token, B.spec)) end
    end)
end

-- The page's one row: the whole board.
B.Row = {
    type = "custom", label = "Portrait icons",
    search = "spec icons specialization class icons icon style jiberish fabled npc portraits npc icons plugin icon pack",
    alsoKeys = { "portraits.icons", "portraits.classIcons", "portraits.specIcons", "portraits.npc", "portraits.npcLook" },
    build = function(row)
        -- The page and the search results each have a board of their own.
        local board = { row = row, shows = {}, chips = {}, cards = {}, classes = {}, specs = {}, cells = {}, heads = {} }
        row.board = board
        board.everyone = W.Font(row, W.BODY, SIZE.small, INK.LABEL)
        board.everyone:SetText(L["Everyone shows"])
        board.icons = W.Font(row, W.BODY, SIZE.small, INK.LABEL)
        board.icons:SetText(L["Icons"])
        for i = 1, #UF.ICON_CLASSES do board.cards[i] = newCard(row, "Frame") end
        local npc = newCard(row, "Button")
        lit(npc)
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

DUI.On("StyleChanged", function()
    for _, b in ipairs(lights) do paintLit(b) end
end)
DUI.On("NpcPortraitsChanged", refresh)
DUI.On("ClassIconsChanged", refresh)

-- ---------------------------------------------------------------------
-- After the update that brought spec icons, one question on Forever
-- ---------------------------------------------------------------------

B.ASK_DELAY = 6   -- after a loading screen, and between looks at whether something else is still open
local ASK_ICON, ASK_W = 56, 86

-- What Yes gives: without the background for someone whose icons have none.
-- Another addon's set doesn't say, so there the NPCs' icons tell.
local function askSet()
    local icons = get("icons")
    local bare = icons == "daylightbare" or icons ~= "daylight" and get("npc") == true and get("npcLook") == "daylightbare"
    return bare and "daylightspecbare" or "daylightspec"
end

-- Your own class's spec icons side by side, with their names.
local function askPreview(holder)
    local _, token = UnitClass("player")
    if DUI.IsSecret(token) or type(token) ~= "string" then return end
    local list, set = {}, askSet()
    for _, s in ipairs(ns.UnitSpec.List(token)) do
        list[#list + 1] = { id = s.id, key = set, name = s.name }
        local also = UF.SPEC_ALSO[s.id]
        if also then list[#list + 1] = { id = s.id, key = set .. ":" .. also.id, name = also.name } end
    end
    holder.specs = holder.specs or {}
    for i, item in ipairs(list) do
        local b = nth(holder.specs, i, function()
            local f = CreateFrame("Frame", nil, holder)
            f:SetSize(ASK_W, ASK_ICON + 26)
            socket(f, ASK_ICON, "TOP", f, "TOP", 0, 0)
            f.name = W.Font(f, W.BODY, SIZE.small, INK.TEXT, "CENTER")
            f.name:SetPoint("TOP", f.ring, "BOTTOM", 0, -4)
            f.name:SetWidth(ASK_W - 4)
            f.name:SetWordWrap(false)
            return f
        end)
        b:SetPoint("TOP", holder, "TOP", (i - (#list + 1) / 2) * ASK_W, 0)
        paintSpec(b, token, item.id, item.key)
        b.name:SetText(item.name)
        W.TextColor(b.name, Style.SPEC_COLORS[item.id] or INK.TEXT)
    end
    hideFrom(holder.specs, #list + 1)
end

-- Whether any frame has a portrait, whatever it shows.
local function hasPortraits()
    for id, d in pairs(ns.DEFAULTS) do
        local mode = type(d) == "table" and d.portrait ~= nil and DUI:Get("UnitFrames", id .. ".portrait")
        if mode and mode ~= "none" then return true end
    end
    return false
end

-- On retail someone with Daylight UI's class icons has the spec ones by now
-- (Upgrade.lua), so there it reaches those with other icons, 2D or 3D.
function B.ShouldAsk()
    local DB = DUI.DB
    if DB.Root().specIconsAsked or DB.fresh or DB.Unsaved() then return false end
    return not showsSpec() and hasPortraits()
end

-- Yes: spec icons on every player's portrait. One set to 2D or 3D becomes an
-- icon, and NPCs in it keep the face they had.
function B.TakeSpecs()
    DUI.Batch(function()
        B.UseAll(askSet())
        for id, d in pairs(ns.DEFAULTS) do
            local mode = type(d) == "table" and d.portrait ~= nil and DUI:Get("UnitFrames", id .. ".portrait")
            if mode == "2d" or mode == "3d" then
                if id ~= "player" and DUI:Get("UnitFrames", id .. ".npcFace") == nil then
                    DUI:Set("UnitFrames", id .. ".npcFace", mode)
                end
                DUI:Set("UnitFrames", id .. ".portrait", "class")
            end
        end
    end)
end

function B.Ask()
    if not B.ShouldAsk() then return end
    -- The setup guide, What's new and the tour go first.
    if DUI.InstallerUI and DUI.InstallerUI.IsShown() or DUI.Tour and DUI.Tour.AskShown and DUI.Tour.AskShown() then
        C_Timer.After(B.ASK_DELAY, B.Ask)
        return
    end
    -- Not in a dungeon or a battleground, which can have a question of its own:
    -- leaving is a loading screen too, and that asks again.
    if IsInInstance() then return end
    if InCombatLockdown() then return DUI.AfterCombat(B.Ask, "spec icons ask") end
    W.Ask({
        key = "specIcons", title = L["Spec icons"],
        text = DUI.ForGame(L["New: an icon for every talent tree. Show what you, your target and your party play instead of just the class? Anyone whose talents aren't known keeps the class icon. You can change it back under Unit frames, Portrait Icons."],
            L["New: an icon for every spec. Show what you, your target and your party play instead of just the class? Anyone whose spec isn't known keeps the class icon. You can change it back under Unit frames, Portrait Icons."]),
        yes = L["Show specs"], no = L["Keep my icons"],
        preview = { height = ASK_ICON + 30, show = askPreview },
        onYes = B.TakeSpecs,
        onNo = function() DUI.DB.Root().specIconsAsked = true end,
    })
end

DUI.RegisterEvent("PLAYER_ENTERING_WORLD", function() C_Timer.After(B.ASK_DELAY, B.Ask) end)
