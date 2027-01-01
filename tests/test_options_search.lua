-- The options window's search: results grouped by page under a "Group › Page"
-- heading, at most a few rows a page until that heading is clicked, best
-- matches first (Options.Rank), each row's place as "Group › Page · Card"
-- (Options.Path), old place names and players' words (Options.ALIASES), and
-- Ctrl + F to the search box.
local stub = require("stub")

local ALL = { "module", "actionbars", "buffs", "skins", "bags", "nameplates", "tooltip", "procs", "qol",
              "auctionhouse", "chat", "infopanel", "quests" }

local function load()
    local spec = { login = false }
    for _, name in ipairs(ALL) do spec[name] = true end
    local DUI = stub.Load(spec)
    stub.FireEvent("PLAYER_LOGIN")
    DUI.Fade.SkipIntro()
    stub.RunTimers()
    return DUI, DUI.OptionsPanel
end

local function settle(DUI)
    stub.RunTimers()
    for _ = 1, 80 do
        local d = DUI.Motion.Driver()
        if not d then return end
        stub.RunOnUpdate(d, 0.05)
    end
end

local function search(DUI, P, text)
    P.Show("Chat.chat")
    settle(DUI)
    P.SearchBox():SetText(text)
    P.Search(text)
    settle(DUI)
    return P.Results()
end

-- The shown result blocks, top to bottom of the list as filled.
local function blocks(res)
    local out = {}
    for _, b in ipairs(res.blocks) do
        if b:IsShown() then out[#out + 1] = b end
    end
    return out
end

local function rowsIn(res, b)
    local n = 0
    for _, row in ipairs(res.shown) do
        if row:GetParent() == b and row:IsShown() then n = n + 1 end
    end
    return n
end

local function pageIds(hits)
    local seen = {}
    for _, h in ipairs(hits) do seen[h.page.id] = true end
    return seen
end

T.test("Options.Path reads Group › Page · Card, the page left out when it has the group's name", function()
    local DUI = load()
    local O = DUI.Options
    local cast = O.GetPage("UnitFrames.castbars")
    local card = cast.groups[1]
    T.eq(O.Path({ page = cast, group = card, item = card.items[1] }), "Unit frames › Cast Bars · " .. card.label)
    local chat = O.GetPage("Chat.chat")
    T.eq(O.Path({ page = chat, group = chat.groups[1] }), "Chat · " .. chat.groups[1].label,
        "Chat's page is called Chat: the group alone")
    T.eq(O.Path({ page = O.GetPage("UnitFrames.colors") }), "Unit frames › Shared look",
        "no card: Group › Page, under the name the rail lists it by")
end)

T.test("Options.Rank puts names starting with the text first, then a word starting with it, then the rest", function()
    local DUI = load()
    local O = DUI.Options
    local page = { id = "x", label = "X" }
    local group = { label = "Card" }
    local function hit(label, desc) return { page = page, group = group, item = { label = label, desc = desc } } end
    local hits = {
        hit("Hide the border", nil),            -- contains, not at a word start
        hit("Something else", "Has a border"),  -- only the description
        hit("Show borders", nil),               -- a word starts with it
        hit("Border size", nil),                -- starts with it
        hit("Sideborder", nil),                 -- contains
        hit("Border color", nil),               -- starts with it
    }
    local out = O.Rank(hits, "border")
    local labels = {}
    for i, h in ipairs(out) do labels[i] = h.item.label end
    T.eq(table.concat(labels, "|"),
        "Border size|Border color|Hide the border|Show borders|Sideborder|Something else")
    T.eq(#hits, 6, "the list given is left as it was")
    T.eq(hits[1].item.label, "Hide the border")
end)

T.test("search shows the page path and groups hits by page", function()
    local DUI, P = load()
    local O = DUI.Options
    local res = search(DUI, P, "border")
    local seen = {}
    for _, b in ipairs(blocks(res)) do
        local id = b.heading.pageId
        T.falsy(seen[id], id .. ": one block per page")
        seen[id] = true
        T.eq(b.heading.text:GetText(), O.Path({ page = O.GetPage(id) }), id .. ": its heading is Group › Page")
    end
    T.truthy(next(seen), "some pages")
    -- Every row sits in its page's block.
    for _, row in ipairs(res.shown) do
        T.eq(row:GetParent().heading.pageId, row.page.id, "a row in its own page's block")
    end
    -- A card's name stands over its first row in the block.
    local b = blocks(res)[1]
    T.truthy(b.cards and b.cards[1] and b.cards[1]:IsShown(), "the first card's name shows")
end)

T.test("at most 5 rows a page until that page's heading is clicked, 60 in all", function()
    local DUI, P = load()
    local res = search(DUI, P, "border")
    local total, capped = 0, nil
    for _, b in ipairs(blocks(res)) do
        local n = rowsIn(res, b)
        T.truthy(n <= 5, b.heading.pageId .. ": at most 5 rows, got " .. n)
        total = total + n
        local all = 0
        for _, h in ipairs(DUI.Options.Search("border")) do
            if h.page.id == b.heading.pageId then all = all + 1 end
        end
        if all > 5 and not capped then capped = { b = b, all = all } end
        if all > 5 then T.truthy(b.heading.more:IsShown(), b.heading.pageId .. ": says more are there") end
    end
    T.truthy(total <= 60, "60 in all, got " .. total)
    T.truthy(capped, "a page with more than 5 border rows")
    local id = capped.b.heading.pageId
    capped.b.heading:Click()
    settle(DUI)
    T.eq(P.Current(), "Chat.chat", "the first click shows the rest, it doesn't leave")
    local b
    for _, x in ipairs(blocks(res)) do if x.heading.pageId == id then b = x end end
    T.eq(rowsIn(res, b), math.min(capped.all, 60), "every row of that page now")
    T.falsy(b.heading.more:IsShown())
    total = 0
    for _, x in ipairs(blocks(res)) do total = total + rowsIn(res, x) end
    T.truthy(total <= 60, "still 60 in all, got " .. total)
    -- A second click opens the page at its settings.
    b.heading:Click()
    settle(DUI)
    T.eq(P.Current(), id, "then it opens the page")
    -- A new search starts capped again.
    res = search(DUI, P, "borde")
    for _, x in ipairs(blocks(res)) do T.truthy(rowsIn(res, x) <= 5, "capped again") end
end)

T.test("old names find the new place", function()
    local DUI = load()
    local O = DUI.Options
    for _, case in ipairs({
        { "Extras", "QoL.qol" }, { "QoL", "QoL.qol" }, { "Info Panel", "InfoPanel.panel" },
        { "General > Fade", "fade" }, { "general fade", "fade" },
    }) do
        T.truthy(pageIds(O.Search(case[1]))[case[2]], case[1] .. " finds " .. case[2])
    end
end)

T.test("players' words find rows", function()
    local DUI = load()
    local O = DUI.Options
    local function finds(q, pageId, key)
        for _, h in ipairs(O.Search(q)) do
            if h.page.id == pageId and (not key or h.item.key == key) then return true end
        end
        return false
    end
    T.truthy(finds("orbs", "InfoPanel.xp", "xpGain"), "orbs: XP gain effects")
    T.truthy(finds("overheal", "UnitFrames.colors", "colors.overheal"), "overheal: its switch")
    T.truthy(finds("plates", "Nameplates.plates"), "plates")
    T.truthy(finds("CDM", "cdm.layout"), "CDM")
    T.truthy(finds("personal resource", "UnitFrames.personal"), "the game's name for the personal bar")
end)

T.test("Ctrl + F focuses the rail's search box, or Home's own line when Home takes it", function()
    local DUI, P = load()
    P.Show("UnitFrames.player")
    settle(DUI)
    local keys = P.Frame().keys
    T.truthy(keys, "the window listens for keys while open")
    T.truthy(keys:IsKeyboardEnabled(), "keyboard on while shown")
    stub.ctrl = true
    keys:GetScript("OnKeyDown")(keys, "F")
    stub.ctrl = false
    T.truthy(P.SearchBox():HasFocus(), "the rail's box has focus")
    T.falsy(keys:GetPropagateKeyboardInput(), "the key is used, not passed to the game")
    keys:GetScript("OnKeyUp")(keys, "F")
    P.SearchBox():ClearFocus()
    -- F alone is the game's.
    keys:GetScript("OnKeyDown")(keys, "F")
    T.falsy(P.SearchBox():HasFocus())
    T.truthy(keys:GetPropagateKeyboardInput(), "passed on")
    -- Home's own line first when Home takes it.
    local asked = 0
    DUI.OptionsHome = DUI.OptionsHome or {}
    local was = DUI.OptionsHome.Focus
    DUI.OptionsHome.Focus = function() asked = asked + 1; return true end
    stub.ctrl = true
    keys:GetScript("OnKeyDown")(keys, "F")
    stub.ctrl = false
    T.eq(asked, 1, "Home is asked first")
    T.falsy(P.SearchBox():HasFocus(), "Home took it")
    DUI.OptionsHome.Focus = function() return false end
    stub.ctrl = true
    keys:GetScript("OnKeyDown")(keys, "F")
    stub.ctrl = false
    T.truthy(P.SearchBox():HasFocus(), "Home not shown: the rail's box")
    DUI.OptionsHome.Focus = was
    P.SearchBox():ClearFocus()
    -- Closed, nothing listens.
    P.Toggle()
    DUI.Motion.SettleFade(P.Frame())
    T.falsy(P.Frame():IsShown(), "closed")
    T.falsy(keys:IsKeyboardEnabled(), "no keyboard once closed")
end)

T.test("Panel.ShowResults opens the window on the results for a text", function()
    local DUI, P = load()
    P.ShowResults("border")
    settle(DUI)
    T.truthy(P.IsShown())
    T.eq(P.SearchBox():GetText(), "border")
    T.truthy(P.Results():IsShown(), "the results show")
end)

-- The first letters fit hundreds of rows, and each letter typed on drew them all.
T.test("typing searches once, when the typing rests; clearing the box is at once", function()
    local DUI = stub.Load({ module = true })
    local P, O = DUI.OptionsPanel, DUI.Options
    P.Show("UnitFrames.target")
    settle(DUI)
    local real, asked = O.Search, {}
    O.Search = function(q) asked[#asked + 1] = q; return real(q) end
    local box = P.SearchBox()
    for n = 1, 8 do box:SetText(("portrait"):sub(1, n)) end
    T.eq(#asked, 0, "nothing while typing")
    stub.RunTimers()
    T.eq(table.concat(asked, " "), "portrait", "one search, for the whole word")
    T.truthy(P.Results():IsShown())
    box:SetText("")
    T.falsy(P.Results():IsShown(), "cleared: the page is back at once")
    asked = {}
    box:SetText("por")
    P.Show("UnitFrames.player")   -- another page before the search ran
    stub.RunTimers()
    T.eq(#asked, 0, "a search left behind never runs")
    T.falsy(P.Results():IsShown())
    O.Search = real
end)

-- A player frame's own layer can be as high as the window's, and the frame that
-- was raised last covers the other.
T.test("the options window opens above a portrait on the same layer, and a question above the window", function()
    local DUI, UF = stub.Load({ module = true, before = function()
        stub.units.player = { name = "Ray", isPlayer = true, class = "PRIEST", health = 5, maxHealth = 10, power = 5, maxPower = 10 }
    end })
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    DUI:Set("UnitFrames", "player.parts.portrait.layer", "DIALOG")
    stub.RunTimers()
    local holder = UF.frames.player.portraitHolder
    local P = DUI.OptionsPanel
    P.Show("UnitFrames.player")
    settle(DUI)
    local window = DaylightUIOptions
    T.eq(holder:GetFrameStrata(), window:GetFrameStrata(), "the same layer")
    T.truthy(window:GetFrameLevel() > holder:GetFrameLevel(),
        "window " .. window:GetFrameLevel() .. ", portrait " .. holder:GetFrameLevel())
    local ask = DUI.Widgets.Ask({ text = "Sure?", onAccept = function() end }) or DaylightUIAsk
    if ask and ask.GetFrameLevel then
        T.truthy(ask:GetFrameLevel() > window:GetFrameLevel(), "the question is above")
    end
end)

-- A context ("Move up@@distance") tells translators what a word means. Players
-- never see it, so search doesn't either.
T.test("search doesn't read the context of a text", function()
    local DUI = load()
    local O, L = DUI.Options, DUI.L
    local with = 0
    for _, page in O.Pages() do
        for _, group in ipairs(page.groups) do
            for _, item in ipairs(group.items) do
                for _, text in ipairs({ item.label, item.desc, item.text, group.label, item.pickLabel }) do
                    if type(text) == "string" and text:find("@@", 1, true) then with = with + 1 end
                end
            end
        end
    end
    T.truthy(with > 0, "the options have texts with a context")
    T.eq(#O.Search("@@"), 0)

    L["Zorb@@quux"] = "Флюм"
    local item = { type = "toggle", label = "Zorb@@quux" }
    T.truthy(O.Matches({}, item, "zorb"), "found by the English")
    T.truthy(O.Matches({}, item, "Флюм"), "and by the translation")
    T.falsy(O.Matches({}, item, "quux"), "not by the context")
    T.falsy(O.Matches({ label = "Zorb@@quux" }, { type = "toggle", label = "Width" }, "quux"), "nor by the card's")
    local row = { type = "slider", label = "Rows@@quux", pickLabel = "Blip@@quux" }
    T.truthy(O.Matches({}, row, "blip rows"), "a pick's row by both names")
    T.falsy(O.Matches({}, row, "quux"))

    local other = { item = { type = "toggle", label = "A quux" } }
    local ranked = O.Rank({ { item = item }, other }, "quux")
    T.eq(ranked[1], other, "a context doesn't lift a row in the list")
end)
