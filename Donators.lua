-- The Supporters page, Top donators: players who support DaylightUI on Ko-fi
-- and Patreon, ranked by what they gave (amounts never shown), and how to join
-- them. The list ships with the addon and is updated by hand before a release.
--
-- The top three on a podium (first in the middle, tallest, lit and glowing),
-- then Monthly supporters in a lit card with a heart by each name, the rest
-- of the Top 10 numbered, everyone else in one quiet paragraph, and the Ko-fi
-- button under a thank-you. The cards flow in columns on a wide window. All
-- in the Daylight gradient regardless of the accent, like the options window.

local _, DUI = ...
local L = DUI.L
local Style = DUI.Style
local SIZE = Style.SIZE

local Donators = {}
DUI.Donators = Donators

-- Most given first. The amounts are kept privately and never shipped.
Donators.LIST = {
    "Harrumph",
    "E leader",
    "Fley",
    "InventorOfTrees",
    "Allkamet",
    "Torrent",
    "SPARQ",
    "Plank",
    "Pownzerfaust",
    "Michelle",
    "blukraken",
    "Tih Tahz",
    "qiba",
    "Thorvald87",
    "Popatuna",
    "Boof",
    "Schmuddeljunge",
    "EZ",
    "Jin Rahk",
    "Bryan",
    "Derrick",
    "DJAWA MAXIM",
    "Korvaethryn",
    "Vlora",
    "scoobydoomh",
    "Ben",
    "Zylbar",
    "Goodums",
    "tanglies",
    "Narnia",
    "amshagar",
    "Stavlor",
    "Luka",
    "Webster Wyrmcrest",
    "Paul",
    "Aaron",
    "Brian",
    "Owen",
    "Valadeus",
    "Alcasan",
    "Gimson",
    "Spixx",
    "Mik",
    "eterion1234",
    "Fang",
    "Manuel",
    "Luke",
    "riot.",
    "munolos",
    "Troody",
    "ezra",
    "Stefan",
    "FrostByghte",
    "X Razer",
    "Sebastian",
    "Alen",
    "Lilith Pi",
    "Chai",
    "Steffen",
    "SKal",
    "Fabrice",
    "Extra Shmitty",
    "Clément aka Harlow Bloom - Forever - PvP RP",
    "Jonathan",
    "Oliver",
    "AJ",
    "Reghas",
    "Scandalari",
    "Talair Duskwind",
    "Saint",
    "Bruno",
    "NorthernApe",
    "Värsta Twisten",
    "Popelz",
    "Blazeflurryx",
    "Wozinak",
    "majinkhan",
    "Oakog",
    "Amazing Vanish",
    "Laziali",
    "Radoz",
    "gz2k2",
    "Geoff",
    "Michael",
    "Brian H.",
    "Jasper",
    "HappyS",
    "Daniel C.",
    "Broles",
    "ramnokri",
    "Shady",
    "Diaper Daddy",
    "wcDAEMON",
    "Spoon",
    "Edy S",
    "Mizunami",
    "xrayin",
    "PrinceOfPromise",
    "Sukori",
    "mattgif",
    "Pradeesh",
    "Doyal_Christopher",
    "Caucherman",
    "Gutrush",
    "Charles",
    "ElJakeo",
    "Karchedon",
    "Cpt NightShade",
    "Gravius Sunmourn",
    "oakh",
    "Kalle",
    "Smaptastic",
    "Kevin",
    "Jeremiah",
    "Ridu",
    "Deep Confession",
    "Hugo",
    "Patrick",
    "sam",
    "Daniel",
    "Dragon Slayer",
    "Auld Gadgie",
    "Zak",
    "Serzhyk",
    "Johann",
}

-- Monthly supporters (a Ko-fi subscription or an active Patreon member), shown
-- in their own lit card under the podium. They also stay in LIST at their
-- place by total given.
Donators.MONTHLY = {
    "Troody",
    "blukraken",
    "SPARQ",
    "Bryan",
    "Derrick",
    "Stefan",
    "FrostByghte",
    "DJAWA MAXIM",
    "Steffen",
    "Korvaethryn",
    "Goodums",
    "Zylbar",
    "Narnia",
    "Stavlor",
    "Harrumph",
    "Luka",
    "Daniel C.",
    "Paul",
    "Oliver",
    "Aaron",
    "Brian",
    "Owen",
    "AJ",
    "Valadeus",
    "Bruno",
    "Patrick",
    "Blazeflurryx",
    "Mik",
    "Johann",
    "Amazing Vanish",
    "amshagar",
    "Kevin",
    "Geoff",
    "Jeremiah",
    "Michael",
    "Brian H.",
    "Broles",
}

local WHITE = "Interface\\Buttons\\WHITE8X8"
local GLOW = DUI.MEDIA .. "glow.png"       -- a soft round light
local HEART = DUI.MEDIA .. "ui-heart.png"  -- the heart from Tip Daylight

-- Page measurements (px).
local PODIUM_W, PODIUM_GAP = 160, 12
local PODIUM_H = { 116, 92, 84 }           -- first, second, third
local PODIUM_RANK = { 20, 14, 14 }         -- the rank's distance from a card's top
local PODIUM_TOP, PODIUM_UNDER = 18, 6
local FIRST_GAP = 10                       -- the first card under the podium sits a little further off
local LIT_INSET = 10                       -- a podium card's lit top line stops short of its sides
local GLOW_W, GLOW_H, GLOW_UP = 156, 146, 11
-- A soft pink behind first place, picked to sit between the gradient's ends.
local GLOW_COLOR, GLOW_ALPHA = { 0.784, 0.424, 0.627 }, 0.22
local CAPS = 11                            -- a card's spaced-capitals title
local HEAD_TOP, HEAD_LINE = 9, 18          -- the title line: 9 px over an 18 px line, 9 under
local HEAD = HEAD_TOP + HEAD_LINE + HEAD_TOP
local NAMES_TOP, NAMES_UNDER = 2, 10
local NAME_H, NAME_GAP = 26, 2
local NAME_MIN = 170                       -- the narrowest a column of names gets
local RANK_W = 24
local HEART_PX, HEART_GAP = 8, 8
local PARA_LINE, PARA_UNDER = 22, 12       -- Also supporting's paragraph
local FOOT_GAP, FOOT_H, FOOT_UNDER = 12, 24, 16
local TOP_N = 10                           -- the podium's three plus the Top 10 card

-- The podium's light while the page shows: first place's glow breathes,
-- wisps rise off each card (their color at the place's spot along the Daylight
-- sweep, more off first place) and the monthly hearts beat one after another.
local SPOT = { [1] = 0.5, [2] = 0.15, [3] = 0.85 }
local WISPS = { [1] = 7, [2] = 4, [3] = 4 }
local LIGHT = { [1] = 1, [2] = 0.6, [3] = 0.6 }
local BREATH = 3.2                         -- seconds for one breath and one heartbeat cycle
local RISE_MIN, RISE_MAX, RISE_PX = 2.4, 3.8, 46
-- Wisps start behind a card, so first place's stay under the page's top edge.
local RISE_FROM = 30
local HEART_BEAT = 0.25                    -- how much a heart grows on its beat

Donators.NAME_MIN = NAME_MIN

-- How many columns of names fit across a card `width` wide.
function Donators.NameColumns(width)
    local W = DUI.Widgets
    return math.max(1, math.floor((width - 2 * W.PAD) / NAME_MIN))
end

local function topCount() return math.max(0, math.min(#Donators.LIST, TOP_N) - 3) end
local function restCount() return math.max(0, #Donators.LIST - TOP_N) end

local function rowWidth(row)
    local w = row:GetWidth()
    if type(w) ~= "number" or w <= 0 then
        local P = DUI.OptionsPanel
        w = (P.ContentWidth and P.ContentWidth()) or P.CONTENT_WIDTH or 600
    end
    return w
end

-- A card in the options window's own look: its fill, a 1 px edge and a
-- lighter line along the top. Lit cards trade both for the Daylight outline.
local function newCard(parent)
    local W, C = DUI.Widgets, DUI.Widgets.COLORS
    local f = CreateFrame("Frame", nil, parent)
    f.bg = W.Round(f, "BACKGROUND")
    f.bg:SetAllPoints(f)
    W.Tint(f.bg, C.card)
    f.edge = W.Round(f, "BORDER", 0, true)
    f.edge:SetAllPoints(f)
    f.top = f:CreateTexture(nil, "BORDER", nil, 1)
    f.top:SetTexture(WHITE)
    f.top:SetHeight(1)
    return f
end

local function paintCard(f, lit, inset)
    local W, C = DUI.Widgets, DUI.Widgets.COLORS
    f.top:ClearAllPoints()
    f.top:SetPoint("TOPLEFT", f, "TOPLEFT", inset or 8, 0)
    f.top:SetPoint("TOPRIGHT", f, "TOPRIGHT", -(inset or 8), 0)
    if lit then
        W.TintDaylight(f.edge, 0.9)
        f.top:Hide()
    else
        W.Tint(f.edge, C.cardEdge)
        f.top:Show()
        W.Tint(f.top, C.cardLit)
    end
end

local function podiumCard(row, place)
    local W, INK = DUI.Widgets, Style.INK
    local f = newCard(row)
    f:SetSize(PODIUM_W, PODIUM_H[place])
    f.rank = W.Font(f, W.BODY, SIZE.small, INK.VALUE, "CENTER")
    f.rank:SetPoint("TOP", f, "TOP", 0, -PODIUM_RANK[place])
    f.name = W.Font(f, W.TITLE, place == 1 and SIZE.title or SIZE.head, INK.TITLE, "CENTER")
    f.name:SetPoint("TOP", f.rank, "BOTTOM", 0, -6)
    f.name:SetWidth(PODIUM_W - 2 * LIT_INSET)
    f.name:SetWordWrap(false)
    f.name.english = true -- names aren't translated
    if place == 1 then
        paintCard(f, true)
    else
        -- Second and third keep the plain edge under a lit line along the top.
        paintCard(f, false, LIT_INSET)
        W.TintDaylight(f.top)
    end
    -- Its wisps, behind it on the page.
    f.wisps = {}
    for i = 1, WISPS[place] do
        local tex = row:CreateTexture(nil, "BORDER")
        tex:SetTexture(GLOW)
        tex:SetBlendMode("ADD")
        tex:SetVertexColor(Style.SweepAt(SPOT[place] + (math.random() - 0.5) * 0.3))
        tex:SetAlpha(0)
        tex:Hide()
        f.wisps[i] = { tex = tex, card = f }
    end
    f.place = place
    return f
end

-- Restarts a wisp somewhere along its card's top, at its own pace.
local function respawn(w, now)
    w.born = now
    w.life = RISE_MIN + math.random() * (RISE_MAX - RISE_MIN)
    w.x = (math.random() - 0.5) * (w.card:GetWidth() - 24)
    w.sway = 4 + math.random() * 6
    w.size = 10 + math.random() * 14
    w.tex:SetSize(w.size, w.size)
end

-- One frame of the podium's light. Runs on the page's own frame, so it stops
-- whenever the page or the window is hidden.
local function drawLight(row, now)
    local breath = 0.5 + 0.5 * math.sin((now / BREATH) * 2 * math.pi + 1)
    row.glow:SetVertexColor(GLOW_COLOR[1], GLOW_COLOR[2], GLOW_COLOR[3], GLOW_ALPHA * (0.73 + 0.54 * breath))
    for i, line in ipairs(row.monthly.lines) do
        if line.heart and line:IsShown() then
            local t = ((now / BREATH) + i * 0.15) % 1
            local beat = t < 0.12 and math.sin(t / 0.12 * math.pi) or 0
            local px = HEART_PX * (1 + HEART_BEAT * beat)
            line.heart:SetSize(px, px)
            line.heart:SetAlpha(0.75 + 0.25 * beat)
        end
    end
    for _, f in ipairs(row.cards) do
        local on, k = f:IsShown(), LIGHT[f.place]
        for _, w in ipairs(f.wisps) do
            if not on then
                w.tex:Hide()
            else
                if not w.born or now - w.born >= w.life then respawn(w, now) end
                local p = (now - w.born) / w.life
                local x = w.x + math.sin(p * math.pi * 2 + w.size) * w.sway
                w.tex:ClearAllPoints()
                w.tex:SetPoint("CENTER", f, "TOP", x, -RISE_FROM + p * RISE_PX)
                w.tex:SetAlpha(k * 0.55 * math.sin(p * math.pi))
                w.tex:Show()
            end
        end
    end
end

-- The light at rest, with motion off.
local function stillLight(row)
    row.glow:SetVertexColor(GLOW_COLOR[1], GLOW_COLOR[2], GLOW_COLOR[3], GLOW_ALPHA)
    for _, line in ipairs(row.monthly.lines) do
        if line.heart then
            line.heart:SetSize(HEART_PX, HEART_PX)
            line.heart:SetAlpha(1)
        end
    end
    for _, f in ipairs(row.cards) do
        for _, w in ipairs(f.wisps) do w.tex:Hide() end
    end
end

-- A card of names under the podium, its title in spaced capitals.
local function listCard(row)
    local W = DUI.Widgets
    local card = newCard(row)
    card.head = W.Font(card, W.BODY, CAPS, Style.INK.VALUE)
    card.head:SetHeight(HEAD_LINE)
    card.head:SetPoint("TOPLEFT", card, "TOPLEFT", W.PAD, -HEAD_TOP)
    card.lines = {}
    return card
end

local function build(row)
    local W, INK = DUI.Widgets, Style.INK
    Donators.row = row

    -- First place's glow sits behind the cards.
    row.glow = row:CreateTexture(nil, "BACKGROUND")
    row.glow:SetTexture(GLOW)
    row.glow:SetBlendMode("ADD")
    row.glow:SetSize(GLOW_W, GLOW_H)
    row.glow:SetVertexColor(GLOW_COLOR[1], GLOW_COLOR[2], GLOW_COLOR[3], GLOW_ALPHA)

    row.cards = {}
    for place = 1, 3 do row.cards[place] = podiumCard(row, place) end
    row.glow:SetPoint("CENTER", row.cards[1], "CENTER", 0, GLOW_UP)

    row.monthly = listCard(row)
    row.list = listCard(row)
    row.list.empty = W.Font(row.list, W.BODY, SIZE.body, INK.LABEL)
    row.list.empty:SetPoint("TOPLEFT", row.list, "TOPLEFT", W.PAD, -(HEAD + NAMES_TOP))
    row.list.empty:SetHeight(NAME_H)
    row.list.empty:SetText(L["No donators yet."])
    row.rest = listCard(row)
    row.rest.text = W.Font(row.rest, W.BODY, SIZE.body, INK.LABEL)
    row.rest.text:SetPoint("TOPLEFT", row.rest, "TOPLEFT", W.PAD, -(HEAD + NAMES_TOP))
    row.rest.text:SetWordWrap(true)
    row.rest.text:SetJustifyV("TOP")
    row.rest.text:SetSpacing(PARA_LINE - SIZE.body)
    row.rest.text.english = true -- names aren't translated

    row.footer = W.Font(row, W.BODY, SIZE.small, INK.LABEL)
    row.footer:SetText(L["Thank you for making DaylightUI possible."])
    row.kofi = DUI.OptionsPanel.SupportButton(row, L["Support on Ko-fi"],
        function() DUI.OptionsPanel.ShowKofi() end, FOOT_H)

    -- The light runs on its own frame, only while the page is up.
    row.fx = CreateFrame("Frame", nil, row)
    row.fx:SetScript("OnUpdate", function() drawLight(row, GetTime()) end)

    -- Each time the page opens, the podium rises in, first place first, its
    -- glow blooms, and the cards follow.
    row:HookScript("OnShow", function()
        local M = DUI.Motion
        row.fx:SetShown(M.On())
        if not M.On() then
            stillLight(row)
            return
        end
        for i, place in ipairs({ 1, 2, 3 }) do
            local c = row.cards[place]
            if c:IsShown() then M.SlideIn(c, 0, -10, M.NORMAL, (i - 1) * 0.08) end
        end
        if row.glow:IsShown() then M.Fade(row.glow, 0, 1, M.SLOW, 0.1) end
        for i, c in ipairs({ row.monthly, row.list, row.rest }) do
            if c:IsShown() then M.Fade(c, 0, 1, M.SLOW, 0.12 + i * 0.06) end
        end
        M.Fade(row.footer, 0, 1, M.SLOW, 0.3)
    end)
end

-- Height of a card holding n names in its grid (an empty Top 10 card keeps
-- one line for "No donators yet.").
local function gridHeight(n, width)
    local rows = math.max(1, math.ceil(n / Donators.NameColumns(width)))
    return HEAD + NAMES_TOP + rows * NAME_H + (rows - 1) * NAME_GAP + NAMES_UNDER
end

-- Fills a card's grid with names[first .. first + n - 1], read across the
-- columns. kind "monthly": a heart and the name in the Daylight gradient;
-- "top": its rank, then the name.
local function fill(card, names, first, n, width, kind)
    local W, INK = DUI.Widgets, Style.INK
    local cols = Donators.NameColumns(width)
    local colW = (width - 2 * W.PAD) / cols
    for i = 1, n do
        local line = card.lines[i]
        if not line then
            line = CreateFrame("Frame", nil, card)
            line:SetHeight(NAME_H)
            if kind == "monthly" then
                line.heart = line:CreateTexture(nil, "ARTWORK")
                line.heart:SetTexture(HEART)
                line.heart:SetSize(HEART_PX, HEART_PX)
                line.heart:SetPoint("LEFT", line, "LEFT", 0, 0)
                W.TintDaylight(line.heart)
            else
                line.rank = W.Font(line, W.BODY, SIZE.small, INK.VALUE)
                line.rank:SetPoint("LEFT", line, "LEFT", 0, 0)
                line.rank:SetWidth(RANK_W)
            end
            line.text = W.Font(line, W.BODY, SIZE.body, INK.TEXT)
            line.text:SetWordWrap(false)
            line.text.english = true -- names aren't translated
            card.lines[i] = line
        end
        local name = names[first + i - 1]
        -- Long names are cut by the text's width, a column less a small gap.
        local lead = line.heart and (HEART_PX + HEART_GAP) or RANK_W
        line:SetWidth(colW)
        line.text:ClearAllPoints()
        line.text:SetPoint("LEFT", line, "LEFT", lead, 0)
        line.text:SetWidth(math.max(1, colW - lead - 8))
        if line.heart then
            line.text:SetText(DUI.GradientText(name))
        else
            line.rank:SetText(DUI.GradientText("#" .. (first + i - 1)))
            line.text:SetText(name)
        end
        local col, at = (i - 1) % cols, math.floor((i - 1) / cols)
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", card, "TOPLEFT", W.PAD + col * colW, -(HEAD + NAMES_TOP + at * (NAME_H + NAME_GAP)))
        line:Show()
    end
    for i = n + 1, #card.lines do card.lines[i]:Hide() end
end

-- Lays Also supporting's paragraph at `width` and returns the card's height.
local function fillRest(card, width)
    local W = DUI.Widgets
    local inner = width - 2 * W.PAD
    local names = {}
    for i = TOP_N + 1, #Donators.LIST do names[#names + 1] = Donators.LIST[i] end
    local fs = card.text
    fs:SetHeight(0)
    fs:SetWidth(inner)
    fs:SetText(table.concat(names, " · "))
    local h = fs:GetStringHeight()
    if type(h) ~= "number" or h <= 0 then
        -- Not measured yet: guess from its length.
        local w = fs:GetStringWidth()
        if type(w) ~= "number" then w = 0 end
        h = math.max(1, math.ceil(w / math.max(1, inner))) * PARA_LINE
    end
    h = math.ceil(h)
    fs:SetHeight(h)
    return HEAD + NAMES_TOP + h + PARA_UNDER
end

local function setHead(card, text)
    card.head:SetText(DUI.GradientText(DUI.InstallerChrome.Spaced(L[text])))
end

local function update(row)
    local W = DUI.Widgets
    local names = Donators.LIST
    local width = rowWidth(row)
    local colW, cols = W.ColumnWidth(width)
    local blockW = cols * colW + (cols - 1) * W.CARD_GAP

    -- The podium, centered over the cards: second, first, third, bottoms aligned.
    local podium = names[1] ~= nil
    for place, c in ipairs(row.cards) do
        local name = names[place]
        c:SetShown(name ~= nil)
        c.rank:SetText(DUI.GradientText("#" .. place))
        c.name:SetText(place == 1 and name and DUI.GradientText(name) or name or "")
    end
    local first = row.cards[1]
    first:ClearAllPoints()
    first:SetPoint("TOPLEFT", row, "TOPLEFT", math.floor((blockW - PODIUM_W) / 2), -PODIUM_TOP)
    row.cards[2]:ClearAllPoints()
    row.cards[2]:SetPoint("BOTTOMRIGHT", first, "BOTTOMLEFT", -PODIUM_GAP, 0)
    row.cards[3]:ClearAllPoints()
    row.cards[3]:SetPoint("BOTTOMLEFT", first, "BOTTOMRIGHT", PODIUM_GAP, 0)
    row.glow:SetShown(podium)
    if not DUI.Motion.On() then stillLight(row) end

    -- The cards under it, in today's order, each into the shortest column.
    local top = podium and (PODIUM_TOP + PODIUM_H[1] + PODIUM_UNDER + FIRST_GAP) or 0
    local heights = {}
    for c = 1, cols do heights[c] = top end
    local function place(card, h)
        local c = 1
        for i = 2, cols do
            if heights[i] < heights[c] then c = i end
        end
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", row, "TOPLEFT", (c - 1) * (colW + W.CARD_GAP), -heights[c])
        card:SetSize(colW, h)
        heights[c] = heights[c] + h + W.CARD_GAP
    end

    local monthly = Donators.MONTHLY
    row.monthly:SetShown(#monthly > 0)
    if #monthly > 0 then
        paintCard(row.monthly, true)
        setHead(row.monthly, "Monthly supporters")
        fill(row.monthly, monthly, 1, #monthly, colW, "monthly")
        place(row.monthly, gridHeight(#monthly, colW))
    end
    -- No Top 10 card with one to three names; an empty list keeps it to say so.
    local showTop = #names == 0 or topCount() > 0
    row.list:SetShown(showTop)
    if showTop then
        paintCard(row.list, false)
        setHead(row.list, "Top 10")
        row.list.empty:SetShown(#names == 0)
        fill(row.list, names, 4, topCount(), colW, "top")
        place(row.list, gridHeight(topCount(), colW))
    end
    row.rest:SetShown(restCount() > 0)
    if restCount() > 0 then
        paintCard(row.rest, false)
        setHead(row.rest, "Also supporting")
        place(row.rest, fillRest(row.rest, colW))
    end

    local bottom = top
    for c = 1, cols do
        if heights[c] > top then bottom = math.max(bottom, heights[c] - W.CARD_GAP) end
    end
    local foot = bottom + FOOT_GAP
    row.kofi:ClearAllPoints()
    row.kofi:SetPoint("TOPRIGHT", row, "TOPLEFT", blockW, -foot)
    row.footer:ClearAllPoints()
    row.footer:SetPoint("LEFT", row, "TOPLEFT", 0, -(foot + FOOT_H / 2))
    row.footer:SetPoint("RIGHT", row.kofi, "LEFT", -W.PAD, 0)
    row.total = foot + FOOT_H + FOOT_UNDER
end

local page = {
    type = "custom", label = "",
    build = build,
    update = update,
    height = function(row) return row.total or 1 end,
}

DUI.Options.RegisterPage({
    id = DUI.OptionsPanel.DONATORS, section = "core", label = "Top donators", scope = "general",
    defaults = DUI.DB.GENERAL_DEFAULTS, order = 950,
    desc = "Thank you to everyone who supports DaylightUI and keeps it growing.",
    groups = {
        { label = "", bare = true, items = { page } },
    },
})
