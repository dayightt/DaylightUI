-- The filters of retail's Find a group pages: the game's whole filter menu in one panel,
-- plus the sets you save. The client keeps the filter itself and takes it to the server
-- with each search. A tick only saves it: the groups on the list stay, and the ones that
-- no longer fit turn red until you search again.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local ns = DUI.Lfg
local L = DUI.L
local Style, Tips, W = DUI.Style, DUI.Tips, DUI.Widgets
local Parts = DUI.Win.Parts
local Retail = ns.Retail
local Data, Groups, Queue = Retail.Data, Retail.Groups, Retail.Queue
local Sets = ns.Filters
local ask, plain = ns.Data.Ask, ns.Data.Plain

local Filter = { W = 290, SIDE = 14, ART = 8 }
Retail.Filter = Filter

local DIFFICULTY = { "difficultyNormal", "difficultyHeroic", "difficultyMythic", "difficultyMythicPlus" }
local STYLE = { "generalPlaystyle1", "generalPlaystyle2", "generalPlaystyle3", "generalPlaystyle4" }
local ASKS = { "needsTank", "needsHealer", "needsDamage", "needsMyClass", "hasTank", "hasHealer" }

-- The filter ------------------------------------------------------------------------

-- Your favorites first, the rest as they were.
function Filter.Favored(list, id)
    local fav, first, rest = Sets.Favorites(), {}, {}
    for _, d in ipairs(list) do
        local to = d[id] and fav[d[id]] and first or rest
        to[#to + 1] = d
    end
    for _, d in ipairs(rest) do first[#first + 1] = d end
    return first
end

-- The dungeons to filter by: { id, name }, your favorites, then this season's.
function Filter.Dungeons()
    local F, out, seen = Enum.LFGListFilter, {}, {}
    local function add(filter)
        for _, id in ipairs(ask("GetAvailableActivityGroups", Data.DUNGEONS, filter) or {}) do
            local name = plain((ask("GetActivityGroupInfo", id)))
            if name and not seen[id] then seen[id] = true; out[#out + 1] = { id = id, name = name } end
        end
    end
    add(bit.bor(F.CurrentSeason, F.PvE))
    add(bit.bor(F.CurrentExpansion, F.NotCurrentSeason, F.PvE))
    if Data.Remix() then add(bit.bor(F.Timerunning, F.PvE)) end
    return Filter.Favored(out, "id")
end

local function none(f, keys)
    for _, k in ipairs(keys) do if f[k] then return false end end
    return true
end
local function all(f, keys)
    for _, k in ipairs(keys) do if not f[k] then return false end end
    return true
end

-- The filter as the client has it. None of a kind picked means all of it, and the panel
-- opens with them all ticked, as the game's own menu does. Once you tick something in it
-- (Filter.held) it shows what you left.
function Filter.Get()
    local f, out = ask("GetAdvancedFilter"), {}
    if type(f) ~= "table" then f = {} end
    for k, v in pairs(f) do out[k] = v end
    out.activities, out.minimumRating = {}, f.minimumRating or 0
    for i, id in ipairs(f.activities or {}) do out.activities[i] = id end
    if Filter.held then return out end
    if #out.activities == 0 then for i, d in ipairs(Filter.Dungeons()) do out.activities[i] = d.id end end
    for _, keys in ipairs({ DIFFICULTY, STYLE }) do if none(out, keys) then for _, k in ipairs(keys) do out[k] = true end end end
    return out
end

function Filter.Save(f)
    ask("SaveAdvancedFilter", f)
    Filter.held = true
    Retail.Find.Filtered()
end

function Filter.Default()
    local f = { activities = {}, minimumRating = 0 }
    for _, k in ipairs(ASKS) do f[k] = false end
    for _, keys in ipairs({ DIFFICULTY, STYLE }) do for _, k in ipairs(keys) do f[k] = true end end
    for i, d in ipairs(Filter.Dungeons()) do f.activities[i] = d.id end
    return f
end

local function has(f, id)
    for _, v in ipairs(f.activities) do if v == id then return true end end
    return false
end

-- How many things narrow the search, for the button.
function Filter.Count(f)
    local n = f.minimumRating > 0 and 1 or 0
    for _, k in ipairs(ASKS) do if f[k] then n = n + 1 end end
    for _, keys in ipairs({ DIFFICULTY, STYLE }) do if not all(f, keys) and not none(f, keys) then n = n + 1 end end
    if #f.activities == 0 then return n end
    for _, d in ipairs(Filter.Dungeons()) do if not has(f, d.id) then return n + 1 end end
    return n
end

-- Does a group on the list still fit? (The game's EntryStillSatisfiesFilters.) What
-- can't be read lets it through.
function Filter.Fits(f, g)
    local c, info = g.counts, g.info
    if not info or c.TANK == nil then return true end
    if f.needsTank and c.TANK ~= 0 or f.needsHealer and c.HEALER ~= 0 or f.needsDamage and c.DAMAGER >= 3 then return false end
    if f.needsMyClass and (c[select(2, UnitClass("player"))] or 0) > 0 then return false end
    if f.hasTank and c.TANK == 0 or f.hasHealer and c.HEALER == 0 then return false end
    if f.minimumRating > (g.leaderOverallDungeonScore or 0) then return false end
    if #f.activities > 0 and not has(f, info.groupFinderActivityGroupID) then return false end
    if not none(f, DIFFICULTY) and (info.isNormalActivity and not f.difficultyNormal or info.isHeroicActivity and not f.difficultyHeroic
        or info.isMythicActivity and not f.difficultyMythic or info.isMythicPlusActivity and not f.difficultyMythicPlus) then return false end
    local style = g.generalPlaystyle
    return none(f, STYLE) or not (style and style >= 1 and style <= 4 and not f["generalPlaystyle" .. style])
end

-- Languages ---------------------------------------------------------------------------

-- { code, name, on, locked } for each language to search in, or nil where there is no
-- choice (the Americas, or only your own).
function Filter.Languages()
    if type(GetCurrentRegionName) == "function" and GetCurrentRegionName() == "US" then return nil end
    local offered, own, on = ask("GetAvailableLanguageSearchFilter"), ask("GetDefaultLanguageSearchFilter") or {}, ask("GetLanguageSearchFilter") or {}
    local out, choice = {}, false
    for i, code in ipairs(offered or {}) do
        out[i] = { code = code, name = Sets.LanguageName(code), on = on[code] == true or own[code] == true, locked = own[code] == true }
        choice = choice or not out[i].locked
    end
    return choice and out or nil
end

local function setLanguage(e)
    local on = ask("GetLanguageSearchFilter") or {}
    on[e.code] = not e.on
    ask("SaveLanguageSearchFilter", on)
    Retail.Find.Filtered()
end

function Filter.HasMenu(view)
    return view ~= nil and view.category == Data.DUNGEONS and Groups.Yes("GameRulesUtil", "IsPlayerAtEffectiveMaxLevel")
end
-- Whether the panel holds anything on this page.
function Filter.Any(view) return Filter.HasMenu(view) or Filter.Languages() ~= nil end

-- Saved sets ------------------------------------------------------------------------------

local BOOK = { key = "keys", take = Filter.Get }
Filter.BOOK = BOOK
-- A set saved in another season can name dungeons that are gone.
function BOOK.put(saved)
    local f, open = Filter.Default(), {}
    for _, d in ipairs(Filter.Dungeons()) do open[d.id] = true end
    for k, v in pairs(f) do if type(saved[k]) == type(v) and k ~= "activities" then f[k] = saved[k] end end
    local picked = {}
    for _, id in ipairs(type(saved.activities) == "table" and saved.activities or {}) do if open[id] then picked[#picked + 1] = id end end
    if #picked > 0 then f.activities = picked end
    Filter.Save(f)
end

local function same(a, b)
    if type(b.activities) ~= "table" or #a.activities ~= #b.activities then return false end
    for _, id in ipairs(b.activities) do if not has(a, id) then return false end end
    if a.minimumRating ~= b.minimumRating then return false end
    for _, keys in ipairs({ ASKS, DIFFICULTY, STYLE }) do for _, k in ipairs(keys) do if (a[k] == true) ~= (b[k] == true) then return false end end end
    return true
end

-- The panel ----------------------------------------------------------------------------------

-- Out of the rating box: another click in the panel ends the typing.
function Filter.Leave() if Filter.rating then Filter.rating:ClearFocus() end end

local function makeCheck(parent)
    local b = CreateFrame("Button", nil, parent)
    b.tick = W.Tick(b)
    b.tick:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.text = Style.Text(b, Style.SIZE.body, "LEFT")
    b.text:SetPoint("LEFT", b.tick, "RIGHT", 8, 0)
    b.text:SetPoint("RIGHT", b, "RIGHT", 0, 0)
    b.text:SetWordWrap(false)
    b:SetMotionScriptsWhileDisabled(true)
    b:SetScript("OnClick", function() DUI.Sound.Play("toggle"); Filter.Leave(); b.act() end)
    b:SetScript("OnEnter", function() Style.InkText(b.text, b:IsEnabled() and "pop" or "OFF") end)
    b:SetScript("OnLeave", function() b.Rest() end)
    function b.Rest() Style.InkText(b.text, b:IsEnabled() and (b.tick.on and "VALUE" or "TEXT") or "OFF") end
    return b
end
local function fillCheck(b, e)
    b:SetShown(e ~= nil)
    if not e then return end
    b.tick.SetOn(e.on, b.of ~= e.name)
    b.of, b.act = e.name, e.act
    b.text:SetText(e.name)
    b:SetEnabled(e.act ~= nil)
    if not b:IsMouseOver() then b.Rest() end
end
local function makePair(parent)
    local p = CreateFrame("Frame", nil, parent)
    for i = 1, 2 do
        p[i] = makeCheck(p)
        p[i]:SetHeight(24)
        p[i]:SetWidth((Filter.W - 2 * Filter.SIDE) / 2 - 4)
        p[i]:SetPoint("LEFT", p, "LEFT", (i - 1) * (Filter.W - 2 * Filter.SIDE) / 2, 0)
    end
    return p
end
-- Ticks, two to a row.
local function checks(body, list)
    for i = 1, #list, 2 do
        local p = body:Piece("pair", makePair, 24, i == 1 and 4 or 1, "pair:" .. list[i].name)
        fillCheck(p[1], list[i])
        fillCheck(p[2], list[i + 1])
    end
end

local function makeSets(parent)
    local p = CreateFrame("Frame", nil, parent)
    p.buttons = {}
    return p
end
local function setButton(p, i)
    local b = p.buttons[i]
    if b then return b end
    b = W.Button(p, "", 24)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(_, button) Filter.Leave(); b.act(button) end)
    b:HookScript("OnEnter", function()
        if not (b.set and GameTooltip) then return end
        GameTooltip:SetOwner(b, "ANCHOR_TOP")
        Tips.Clear()
        Tips.Title((b.set:gsub("|", "||")))
        Tips.Hint(L["Right-click: delete this set"])
        Tips.Flush(GameTooltip)
        GameTooltip:Show()
    end)
    b:HookScript("OnLeave", function() if GameTooltip and GameTooltip:IsOwned(b) then GameTooltip:Hide() end end)
    p.buttons[i] = b
    return b
end

local function drawSets(body, f, refill)
    local list, wide = Sets.Sets(BOOK), Filter.W - 2 * Filter.SIDE
    local p = body:Piece("sets", makeSets, 24, 8, "sets")
    local x, y, n = 0, 0, 0
    local function put(text, lit, set, act)
        n = n + 1
        local b = setButton(p, n)
        b.set, b.act = set, act
        b.text:SetText(text)
        local w = b.text:GetStringWidth()
        w = math.min(wide, math.ceil(type(w) == "number" and w or 60) + 20)
        if x > 0 and x + w > wide then x, y = 0, y + 30 end
        b:SetWidth(w)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", p, "TOPLEFT", x, -y)
        b.SetActive(lit)
        b:Show()
        x = x + w + 8
    end
    for _, e in ipairs(list) do
        put((e.name:gsub("|", "||")), same(f, e.filters), e.name, function(button)
            if button ~= "RightButton" then return Sets.ApplySet(e.name, BOOK) end
            W.OpenMenu(p.buttons[1], { "delete" }, { delete = DELETE or L["Delete"] }, nil, function()
                Sets.DeleteSet(e.name, BOOK)
                refill()
            end, 120, { atCursor = true, confirm = { delete = true } })
        end)
    end
    put(L["+ Save"], false, nil, function() ns.Panel.AskName("", nil, BOOK, refill) end)
    for i = n + 1, #p.buttons do p.buttons[i]:Hide() end
    body:Grow(p, y + 24)
end

local function makeArt(parent)
    local p = CreateFrame("Frame", nil, parent)
    p.pics = {}
    return p
end
local function pic(p, i, size)
    local b = p.pics[i]
    if b then return b end
    b = CreateFrame("Button", nil, p)
    b:SetSize(size, size)
    Parts.ItemIcon(b, size)
    b.edge:SetPoint("CENTER", b, "CENTER", 0, 0)
    Parts.FitItemIcon(b)
    b:SetPoint("TOPLEFT", p, "TOPLEFT", (i - 1) % Filter.ART * (size + 3), -math.floor((i - 1) / Filter.ART) * (size + 3))
    b.star = W.Icon(b, "ui-star.png", 12)
    b.star:SetDrawLayer("OVERLAY", 7)
    b.star:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(_, button)
        DUI.Sound.Play("toggle")
        Filter.Leave()
        if button == "RightButton" then
            Sets.SetFavorite(b.id, not Sets.Favorites()[b.id])
            b:GetScript("OnLeave")(b)
            return p.refill()
        end
        b.act()
    end)
    b:SetScript("OnEnter", function()
        W.EaseAlpha(b.icon, 1)
        if not GameTooltip then return end
        GameTooltip:SetOwner(b, "ANCHOR_TOP")
        Tips.Clear()
        Tips.Title(b.name)
        Tips.Hint(Sets.Favorites()[b.id] and L["Right-click: no longer a favorite"] or L["Right-click: favorite, first in every list"])
        Tips.Flush(GameTooltip)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function()
        W.EaseAlpha(b.icon, b.on and 1 or 0.4)
        if GameTooltip and GameTooltip:IsOwned(b) then GameTooltip:Hide() end
    end)
    p.pics[i] = b
    return b
end

local function drawDungeons(body, f, refill)
    local list = Filter.Dungeons()
    if #list == 0 then return end
    local on = 0
    for _, d in ipairs(list) do if has(f, d.id) then on = on + 1 end end
    local every = on == #list
    local function flip()
        Filter.Leave()
        f.activities = {}
        if not every then for i, d in ipairs(list) do f.activities[i] = d.id end end
        Filter.Save(f)
    end
    body:Section((DUNGEONS or L["Dungeons"]) .. "  " .. on .. " / " .. #list,
        { action = { text = every and L["None"] or ALL or L["All"], onClick = flip } })
    local size = math.floor((Filter.W - 2 * Filter.SIDE + 3) / Filter.ART) - 3
    local rows = math.ceil(#list / Filter.ART)
    local p = body:Piece("art", makeArt, rows * (size + 3) - 3, 7, "art")
    p.refill = refill
    for i, d in ipairs(list) do
        local b = pic(p, i, size)
        b.id, b.name, b.on = d.id, d.name, has(f, d.id)
        b.star:SetShown(Sets.Favorites()[d.id] == true)
        W.TintAccent(b.star)
        Retail.Picture(b.icon, d.id)
        b.icon:SetDesaturated(not b.on)
        if not b:IsMouseOver() then W.EaseAlpha(b.icon, b.on and 1 or 0.4) end
        if b.on then Style.PaintAccent(b.edge, 1) else DUI.Palette.Paint(b.edge, "SetVertexColor", Style.BAND, 1) end
        b.act = function()
            local keep = {}
            for _, o in ipairs(list) do if (o.id == d.id) ~= has(f, o.id) then keep[#keep + 1] = o.id end end
            f.activities = keep
            Filter.Save(f)
        end
        b:Show()
    end
    for i = #list + 1, #p.pics do p.pics[i]:Hide() end
end

local function makeRating(parent)
    local p = CreateFrame("Frame", nil, parent)
    p.input = W.Input(p, { height = 28, numeric = true, maxLetters = 4, hint = L["Any rating"], onChange = function(text, user)
        if not user then return end
        local f = Filter.Get()
        f.minimumRating = tonumber(text) or 0
        Filter.Save(f)
    end })
    Filter.rating = p.input
    p.input:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
    p.input:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
    return p
end

local function drawMenu(body, f, refill)
    local function toggle(key) return function() f[key] = not f[key]; Filter.Save(f) end end
    local function entry(key, word) return { name = word, on = f[key] == true, act = toggle(key) } end
    drawSets(body, f, refill)

    local tank, healer, damage = ask("GetAvailableRoles")
    local list = {}
    if tank then list[1] = entry("needsTank", L["A tank"]) end
    if healer then list[#list + 1] = entry("needsHealer", L["A healer"]) end
    if damage then list[#list + 1] = entry("needsDamage", L["Damage"]) end
    list[#list + 1] = entry("needsMyClass", string.format(L["No %s yet"], (UnitClass("player"))))
    body:Section(L["The group needs"])
    checks(body, list)
    body:Section(L["The group has"])
    checks(body, { entry("hasTank", L["A tank"]), entry("hasHealer", L["A healer"]) })

    drawDungeons(body, f, refill)

    body:Section(L["Leader rating at least"])
    local p = body:Piece("rating", makeRating, 28, 7, "rating")
    if not p.input:HasFocus() then p.input:SetText(f.minimumRating > 0 and tostring(f.minimumRating) or "") end

    body:Section(LFG_LIST_DIFFICULTY or L["Difficulty"])
    checks(body, { entry("difficultyNormal", PLAYER_DIFFICULTY1 or L["Normal"]), entry("difficultyHeroic", PLAYER_DIFFICULTY2 or L["Heroic"]),
        entry("difficultyMythic", PLAYER_DIFFICULTY6 or L["Mythic"]), entry("difficultyMythicPlus", PLAYER_DIFFICULTY_MYTHIC_PLUS or L["Mythic+"]) })
    body:Section(GROUP_FINDER_FILTER_PLAYSTYLE or L["Playstyle"])
    list = {}
    for i, key in ipairs(STYLE) do list[i] = entry(key, ns.Data.PlaystyleWord(i)) end
    checks(body, list)
end

local function drawLanguages(panel, body, list, refill)
    local on = {}
    for _, e in ipairs(list) do if e.on then on[#on + 1] = e.name end end
    local label = LANGUAGES_LABEL or L["Languages"]
    body:Section(panel.spoken and label or label .. "  " .. table.concat(on, ", "), {
        action = { text = panel.spoken and L["Less"] or L["Change"], onClick = function() panel.spoken = not panel.spoken; refill() end } })
    if not panel.spoken then return end
    local rows = {}
    for i, e in ipairs(list) do rows[i] = { name = e.name, on = e.on, act = not e.locked and function() setLanguage(e) end or nil } end
    checks(body, rows)
end

-- The panel at the page's right. Returns it: Fill(view).
function Filter.New(page)
    local panel = CreateFrame("Frame", nil, page)
    local inset = DUI.Win.RAIL_INSET
    panel:SetWidth(Filter.W)
    panel:SetPoint("TOPRIGHT", page, "TOPRIGHT", -inset, 0)
    panel:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -inset, inset)
    panel.shade = panel:CreateTexture(nil, "BACKGROUND")
    panel.shade:SetTexture(Parts.WHITE)
    panel.shade:SetAllPoints(panel)
    DUI.Palette.Paint(panel.shade, "SetVertexColor", DUI.Win.RAIL_SHADE, DUI.Win.RAIL_SHADE[4] or 1)
    panel.rule = Parts.Rule(panel, true)
    panel.rule:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    panel.rule:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 0, 0)
    panel.title = Style.Text(panel, Style.SIZE.head, "LEFT")
    panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", Filter.SIDE, -13)
    panel.title:SetText(FILTERS or L["Filters"])
    Style.InkText(panel.title, "VALUE")
    panel.reset = W.Link(panel)
    panel.reset.SetLabel(RESET or L["Reset"])
    panel.reset:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -Filter.SIDE, -11)
    -- The game's own reset searches again at once; the languages stay.
    panel.reset:SetScript("OnClick", function()
        Filter.Leave()
        Filter.Save(Filter.Default())
        Retail.Find.Search()
    end)
    panel.holder = CreateFrame("Frame", nil, panel)
    panel.holder:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -40)
    panel.holder:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
    panel.body = Parts.Stack(panel.holder, { top = 0, bottom = 10, side = Filter.SIDE })
    panel.body.wide = Filter.W - 2 * Filter.SIDE
    panel:EnableMouse(true)

    function panel.Fill(view)
        local body = panel.body
        -- Drawing again would take the keyboard away from the rating being typed.
        for _, p in ipairs(body.pieces) do if p.input and p.input:HasFocus() then return end end
        local at, menu = body:Scrolled(), Filter.HasMenu(view)
        local languages = Filter.Languages()
        panel.reset:SetShown(menu)
        body:Begin()
        if menu then drawMenu(body, Filter.Get(), function() panel.Fill(view) end) end
        if languages then drawLanguages(panel, body, languages, function() panel.Fill(view) end) end
        body:End()
        body:ScrollTo(at)
    end
    panel:Hide()
    return panel
end
