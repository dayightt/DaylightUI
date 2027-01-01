-- Recipe list, the left side of the window. Search and chips on top (Skill-ups, Have
-- materials, and Slot for gear professions, which drives the game's own slot filter;
-- Rarity colors sits beside the search; Profit, with Auction House prices, puts the best
-- earners first). Below, learned recipes under category headings that collapse on click
-- (saved per character). Each row shows the icon, the name in its difficulty color (or
-- item quality with Rarity colors on), the materials underneath, and on the right how
-- many can be made, with the profit under it when prices are known. Clicking a row shows
-- it in Recipe.lua.

local _, DUI = ...
DUI.Craft = DUI.Craft or {}
local ns = DUI.Craft
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win

local List = {}
ns.List = List

List.W = 300          -- list width; the rest is the recipe side
List.EDGE = 12
List.TOP = 76         -- height of search and chips
List.SEARCH_Y = 10    -- search row (Rarity colors beside it)
List.CHIPS_Y = 46     -- chip row (a second row below when Slot doesn't fit)
List.EVENTS = { "TRADE_SKILL_LIST_UPDATE", "BAG_UPDATE_DELAYED", "NEW_RECIPE_LEARNED", "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT",
    "TRADE_SKILL_FAVORITES_CHANGED", "TRACKED_RECIPE_UPDATE", "PLAYER_TALENT_UPDATE", "SKILL_LINES_CHANGED" }
List.ITEM_WAIT = 0.2  -- s to let item info settle before re-reading the list


-- Collapsed categories (per character, by profession and category name)

function List.Folds()
    local char = DUI.DB and DUI.DB.Character and DUI.DB.Character()
    if not char then return {} end
    if type(char.craftFolds) ~= "table" then char.craftFolds = {} end
    return char.craftFolds
end

local function foldKey(section)
    local prof = List.data and List.data.prof
    return (prof and prof.name or "") .. ":" .. (section.name or "")
end

function List.IsFolded(section) return List.Folds()[foldKey(section)] == true end

function List.Fold(section, folded)
    List.Folds()[foldKey(section)] = folded or nil
    if DUI.Sound then DUI.Sound.Play("toggle") end
    List.Render(List.pane, true)
end

-- Category heading: upper case in the accent with a faint line (like Stack:Section).
-- Click to collapse; shows "+" while collapsed.
local function makeHead(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp")
    b.text = Style.Text(b, Win.Parts.HEAD, "LEFT")
    b.text:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 4)
    b.state = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.state:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -4, 3)
    b.line = Win.Parts.Rule(b)
    b.line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    b.isSection = true
    local function lit(on)
        Style.InkText(b.text, "pop", on and 1 or 0.85)
        Style.InkText(b.state, "pop", on and 1 or 0.85)
    end
    b.Lit = lit
    b:SetScript("OnEnter", function() lit(true) end)
    b:SetScript("OnLeave", function() lit(false) end)
    b:SetScript("OnClick", function(self)
        if self.section and not List.filter then List.Fold(self.section, not List.IsFolded(self.section)) end
    end)
    return b
end

local function head(s, section, folded)
    local b = s:Piece("head", makeHead, 22, 12, "section:" .. tostring(section.name))
    b.section = section
    b.text:SetText(DUI.Style.Upper(section.name or ""))
    b.state:SetText(folded and "+" or "")
    b.Lit(b:IsMouseOver() == true)
    return b
end

-- Filtering

List.chipOn = { skill = false, mats = false, profit = false }   -- session only, like the game's filters

local function profitOn() return List.chipOn.profit and ns.Profit.On() end

-- The best profit first in each heading; recipes with none keep their order, last.
local function byProfit(list)
    local val, at = {}, {}
    for i, r in ipairs(list) do
        local p = ns.Profit.Of(r)
        val[r], at[r] = p and p.profit, i
    end
    table.sort(list, function(a, b)
        local x, y = val[a], val[b]
        if x ~= y then
            if x == nil then return false end
            if y == nil then return true end
            return x > y
        end
        return at[a] < at[b]
    end)
end

-- The search, read the game's way (Professions.OnRecipeListSearchTextChanged): "~N"
-- is the made item's level N give or take 2, "A-B" or a lone number a level range;
-- anything else a word in the recipe's name or one of its materials' names.
function List.ParseSearch(text)
    if type(text) ~= "string" or text == "" then return nil end
    local approx = text:match("^~(%d+)")
    local lo, hi
    if approx then
        lo, hi = tonumber(approx) - 2, tonumber(approx) + 2
    else
        local a, b = text:match("^(%d+)%s*-*%s*(%d*)$")
        if a then lo, hi = tonumber(a), tonumber(b ~= "" and b or a) end
    end
    if lo then
        lo = math.max(1, math.min(10000, lo))
        hi = math.max(1, math.min(10000, math.max(lo, hi)))
        return { lo = lo, hi = hi }
    end
    return { word = string.lower(text) }
end

function List.Matches(recipe, want)
    if want.lo then
        local level = ns.Data.OutputLevel(recipe.id)
        return level ~= nil and level >= want.lo and level <= want.hi
    end
    if string.find(string.lower(recipe.name), want.word, 1, true) then return true end
    for _, m in ipairs(recipe.mats or {}) do
        if m.name and string.find(string.lower(m.name), want.word, 1, true) then return true end
    end
    return false
end

local function keep(recipe)
    if List.chipOn.skill and not ns.Data.SkillsUp(recipe) then return false end
    if List.chipOn.mats and not ns.Data.CanMake(recipe) then return false end
    if List.slot and not (List.inSlot and List.inSlot[recipe.id]) then return false end
    if List.filter and not List.Matches(recipe, List.filter) then return false end
    return true
end

-- The list

local function tooltip(b)
    local r = b.lineSpec and b.lineSpec.recipe
    if not (r and GameTooltip) then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    if type(GameTooltip.SetRecipeResultItem) == "function" then
        GameTooltip:SetRecipeResultItem(r.id)
    elseif r.link and type(GameTooltip.SetHyperlink) == "function" then
        GameTooltip:SetHyperlink(r.link)
    end
    -- A recipe the game won't let you make says why (the game's lock icon).
    if r.disabled and r.disabledWhy then
        DUI.Tips.Clear()
        DUI.Tips.Text(r.disabledWhy, Style.INK.BAD)
        DUI.Tips.Flush(GameTooltip)
    end
    GameTooltip:Show()
    return ns.Data.ResultLink(r)   -- Shift compares the made item
end

List.Tip = tooltip   -- also used by the small view window (View.lua)

-- Right-click: favorite and track, the game's own words.
function List.Menu(b)
    local r = b.lineSpec and b.lineSpec.recipe
    if not r then return end
    local D, T = ns.Data, ns.Track
    local keys, values = {}, {}
    if D.CanFavorite() then
        keys[#keys + 1] = "favorite"
        values.favorite = r.favorite and (BATTLE_PET_UNFAVORITE or L["Remove Favorite"]) or (BATTLE_PET_FAVORITE or L["Set Favorite"])
    end
    if D.CanTrack(r) then
        keys[#keys + 1] = "track"
        values.track = T.Is(r.id) and (PROFESSIONS_UNTRACK_RECIPE or L["Untrack"]) or (PROFESSIONS_TRACK_RECIPE or L["Track Recipe"])
    end
    -- A controller has no Shift: its menu shares the recipe too (the game's Y).
    if DUI.Pad and DUI.Pad.On() then
        keys[#keys + 1] = "share"
        values.share = SOCIAL_SHARE_TEXT or L["Share"]
    end
    if #keys == 0 then return end
    DUI.Widgets.OpenMenu(b, keys, values, nil, function(k)
        if k == "favorite" then List.Favorite(r, not r.favorite)
        elseif k == "share" then DUI.Pad.Share(ns.Data.RecipeLink(r), b)
        else T.Set(r.id, not T.Is(r.id)) end
    end, nil, { atCursor = true })
end

-- The game says when a favorite changed (TRADE_SKILL_FAVORITES_CHANGED); the list is
-- read again then, and the row glides to its new place.
function List.Favorite(r, on)
    ns.Data.SetFavorite(r.id, on)
    List.Soon()
end

-- A modified click, the game's list's way: the recipe's link goes to the game
-- (Shift links it in chat, Ctrl tries it on); when nothing took it, Shift tracks
-- or untracks the recipe. Returns true for any modified click, which never picks.
function List.ModifiedClick(r)
    if not (type(IsModifiedClick) == "function" and IsModifiedClick()) then return false end
    if Win.Parts.ItemClick(ns.Data.RecipeLink(r)) then return true end
    if IsModifiedClick("RECIPEWATCHTOGGLE") and ns.Data.CanTrack(r) then
        ns.Track.Set(r.id, not ns.Track.Is(r.id))
    end
    return true
end

local function onClick(b)
    local r = b.lineSpec and b.lineSpec.recipe
    if not r or List.ModifiedClick(r) then return end
    List.Pick(r.id)
end

-- Under the count on a row's right: the profit (green or soft red, only once
-- prices are known) and the skill-up chance (a small number in the accent; none on
-- gray recipes or when the range isn't known). With either, the count moves up to
-- the name's line, and the materials stop short of them.
List.chances = {}
List.profits = {}
List.CORNER_GAP = 6   -- between the profit and the chance

local function corner(b)
    if not b.chance then
        b.chance = Style.Text(b, Style.SIZE.tiny, "RIGHT")
        b.chance:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -8, 6)
        b.profit = Style.Text(b, Win.Parts.LINE_SUB, "RIGHT")
        b.profit:SetWordWrap(false)
    end
    return b.chance, b.profit
end

local function eased(fs, kept, id, text)
    local was = kept[id]
    kept[id] = text
    if text and was and was ~= text and DUI.Motion then DUI.Motion.Fade(fs, 0, 1, DUI.Motion.FAST) end
end

-- The chance and profit words for a row's corner (nil when it shows none).
local function cornerTexts(recipe)
    local data = List.data
    local chance = ns.Setting("skillUps") == true and recipe.difficulty ~= ns.Data.TRIVIAL and ns.Data.Chance(recipe, ns.Data.Skill(data and data.prof)) or nil
    local p = ns.Profit.Of(recipe)
    return ns.Data.ChanceText(chance), p and p.profit and ns.Profit.Short(p.profit), p
end

function List.PaintChance(b, recipe)
    local fs, pf = corner(b)
    local text, gain, p = cornerTexts(recipe)
    fs:SetText(text or "")
    fs:SetShown(text ~= nil)
    pf:SetText(gain or "")
    pf:SetShown(gain ~= nil)
    -- The profit sits on the materials' line, left of the chance.
    pf:ClearAllPoints()
    local x = -8 - (text and fs:GetStringWidth() + List.CORNER_GAP or 0)
    pf:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", x, (Win.Parts.LINE - b.block:GetHeight()) / 2)
    b.value:ClearAllPoints()
    local wide = 0
    if text then wide = fs:GetStringWidth() end
    if gain then wide = wide + pf:GetStringWidth() + (text and List.CORNER_GAP or 0) end
    -- The sub keeps the block's two bottom points; it stops short of the corner by
    -- how much wider the corner is than the count (the block ends at the count).
    local inset = 0
    if text or gain then
        -- The count sits on the name's line: its top is the name's top, which is
        -- where the centered block starts.
        local top = (Win.Parts.LINE - b.block:GetHeight()) / 2
        b.value:SetPoint("TOPRIGHT", b, "TOPRIGHT", -8, -top)
        inset = math.max(0, wide - b.value:GetStringWidth())
        if gain then inset = inset + List.CORNER_GAP end
    else
        b.value:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    end
    b.sub:ClearAllPoints()
    b.sub:SetPoint("BOTTOMLEFT", b.block, "BOTTOMLEFT", 0, 0)
    b.sub:SetPoint("BOTTOMRIGHT", b.block, "BOTTOMRIGHT", -inset, 0)
    Style.InkText(fs, "pop")
    if gain then
        local c = ns.Profit.Color(p.profit)
        DUI.Palette.Paint(pf, "SetTextColor", c, 1)
    end
    eased(fs, List.chances, recipe.id, text)
    eased(pf, List.profits, recipe.id, gain)
end

-- Each recipe's last drawn color. When it changes (a skill-up turned it from orange to
-- yellow) it eases to the new one at SLOW speed.
List.colors = {}

local function sameColor(a, b) return a[1] == b[1] and a[2] == b[2] and a[3] == b[3] end

-- The name took color c: from the one it had before, it eases over.
local function easeName(b, id, c)
    local was = List.colors[id]
    List.colors[id] = c
    if was and not sameColor(was, c) and DUI.Motion then
        DUI.Motion.Tween(b.name, 0, 1, DUI.Motion.SLOW, function(t)
            b.name:SetTextColor(was[1] + (c[1] - was[1]) * t, was[2] + (c[2] - was[2]) * t, was[3] + (c[3] - was[3]) * t)
        end)
    end
end

local function countText(recipe) return recipe.count > 0 and tostring(recipe.count) or "" end

function List.Line(s, recipe, picked)
    local accent = { Style.Accent() }
    local c = ns.Data.NameColor(recipe, ns.Setting("rarityNames") == true)
    local b = s:Line({ recipe = recipe, icon = recipe.icon, text = recipe.name, color = c,
        sub = recipe.sub, value = countText(recipe), valueColor = accent,
        picked = picked, onClick = onClick, onRightClick = List.Menu, tooltip = tooltip, id = "recipe:" .. tostring(recipe.id) })
    List.PaintChance(b, recipe)
    easeName(b, recipe.id, c)
    return b
end

-- What the list shows: each heading that has rows after the search and chips, whether
-- it's folded, and its rows in order.
local function plan(data)
    local out, sortProfit = {}, profitOn()
    for _, section in ipairs(data.sections) do
        local shown = {}
        for _, r in ipairs(section.recipes) do if keep(r) then shown[#shown + 1] = r end end
        if sortProfit then byProfit(shown) end
        if #shown > 0 then
            out[#out + 1] = { section = section, folded = not List.filter and List.IsFolded(section), shown = shown }
        end
    end
    return out
end

-- Whether a plan holds the same headings and rows, in the same order, as the list
-- drawn last (List.drawn: each heading's name and folded state, then its row ids).
local function sameRows(parts)
    local was, i = List.drawn, 0
    if not was then return false end
    for _, part in ipairs(parts) do
        if was[i + 1] ~= part.section.name or was[i + 2] ~= part.folded then return false end
        i = i + 2
        if not part.folded then
            for _, r in ipairs(part.shown) do
                i = i + 1
                if was[i] ~= r.id then return false end
            end
        end
    end
    return i == #was
end

local function sameProf(a, b) return a ~= nil and b ~= nil and a.id == b.id end

-- A read that kept every row where it was (a craft used materials, a skill point):
-- each row takes the recipe just read and changes only what moved, as a full draw
-- would show it (counts roll, a new color eases in), without laying every row out
-- again. A craft reads the list once or twice, and a long list laid out from scratch
-- each time dropped frames. False when the rows changed or a row's words or icon
-- did: then the list is drawn again.
function List.Patch(pane)
    local data = List.data
    if not (pane and data and pane:IsVisible() and sameProf(pane.shownProf, data.prof)) then return false end
    if not sameRows(plan(data)) then return false end
    local lines = List.lines or {}
    for _, id in ipairs(List.order or {}) do
        local r, b = data.byID[id], lines[id]
        local spec = b and b.lineSpec
        if not (r and spec and spec.text == r.name and spec.icon == r.icon and spec.sub == r.sub) then return false end
    end
    pane.shownProf = data.prof
    local rarity = ns.Setting("rarityNames") == true
    local picked = ns.Window and ns.Window.Picked()
    local Parts, recolored = Win.Parts, false
    for _, id in ipairs(List.order or {}) do
        local r, b = data.byID[id], lines[id]
        local spec = b.lineSpec
        spec.recipe = r
        local value = countText(r)
        local counted = spec.value ~= value
        if counted then
            spec.value = value
            Parts.Count(b.value, value, spec.id)
        end
        local c = ns.Data.NameColor(r, rarity)
        if not sameColor(spec.color, c) then
            spec.color = c
            DUI.Palette.Paint(b.name, "SetTextColor", c, 1)
            easeName(b, id, c)
            recolored = true
        end
        local chance, gain = cornerTexts(r)
        if counted or chance ~= List.chances[id] or gain ~= List.profits[id] then List.PaintChance(b, r) end
        if (spec.picked == true) ~= (id == picked) then Parts.PickLine(b, id == picked) end
    end
    -- Plugins paint over the names: a name painted again here is theirs to paint again.
    local win = ns.Window and ns.Window.frame
    if recolored and win and Win.IsOpen(win) then List.ReportRows() end
    return true
end

-- keep: a refill (bags, skill-up, collapse) keeps the scroll position.
function List.Render(pane, keepScroll)
    pane = pane or List.pane
    local data = List.data
    if not (pane and data) then return end
    pane.rarity.SetOn(ns.Setting("rarityNames") == true)   -- the options page switch updates this too
    local priced = ns.Profit.On()
    if pane.profit:IsShown() ~= priced then
        pane.profit:SetShown(priced)
        List.LayoutChips(pane)
    end
    local s = pane.stack
    local at = keepScroll and s:Scrolled() or 0
    -- Same profession refilled while open (search, chip, collapse, skill-up): rows that
    -- stay glide to their new spot, new ones fade in. Each read makes a new profession
    -- table, so it's the same profession by its id.
    local spots = pane:IsVisible() and sameProf(pane.shownProf, data.prof) and s:Spots() or nil
    pane.shownProf = data.prof
    s:Begin()
    List.lines = {}
    List.order = {}
    local drawn = {}
    local parts = plan(data)
    local any = #parts > 0
    local picked = ns.Window and ns.Window.Picked()
    for _, part in ipairs(parts) do
        local section, folded = part.section, part.folded
        head(s, section, folded)
        drawn[#drawn + 1] = section.name
        drawn[#drawn + 1] = folded
        if not folded then
            for _, r in ipairs(part.shown) do
                local b = List.Line(s, r, r.id == picked)
                List.lines[r.id] = b
                List.order[#List.order + 1] = r.id
                drawn[#drawn + 1] = r.id
            end
        end
    end
    List.drawn = drawn
    pane.pieces = s:End()
    pane.note:SetShown(not any)
    local filtered = List.filter or List.chipOn.skill or List.chipOn.mats or List.slot
    if not data.prof then
        local tabs, known = #ns.Data.Tabs(), #ns.Data.Primaries()
        pane.note:SetText(tabs > 0 and L["Pick a profession above."]
            or known > 0 and L["No recipes yet."] or L["No professions yet."])
    else
        pane.note:SetText(filtered and L["No recipes match."] or L["No recipes yet."])
    end
    s:ScrollTo(at)
    s:Ease(spots)
    local win = ns.Window and ns.Window.frame
    if win and Win.IsOpen(win) then List.ReportRows() end
end

-- Visible rows are passed to plugins (DaylightUI.API kind "craftrow", recipe id as the
-- unit) after each fill while open, and on open (Craft.Open, since the first fill
-- happens before).
function List.ReportRows()
    local R = DUI.APIReport
    if not R then return end
    for _, id in ipairs(List.order or {}) do
        local b = List.lines[id]
        if b then
            local info = b.apiInfo or {}
            b.apiInfo = info
            info.recipeID = id
            R.Row("craftrow", b, id, info, false)
        end
    end
    R.ListDone("craftrow")
end

-- Highlight the selected row only, without a refill.
function List.PaintPick(id)
    for rid, b in pairs(List.lines or {}) do
        if b:IsShown() then Win.Parts.PickLine(b, rid == id) end
    end
end

function List.Pick(id)
    if ns.Window then ns.Window.Pick(id) end
end

-- First visible recipe (a profession opened with nothing selected).
function List.First()
    for _, section in ipairs(List.data and List.data.sections or {}) do
        for _, r in ipairs(section.recipes) do if keep(r) then return r.id end end
    end
    return nil
end

function List.Search(text)
    List.filter = List.ParseSearch(text)
    List.Render(List.pane)
end

-- Put words in the search box (a material Shift-clicked), searching at once.
function List.SearchFor(text)
    local box = List.pane and List.pane.search
    if box then box:SetText(text) end
    List.Search(text)
end

local function chip(pane, key, text)
    local b = DUI.Widgets.Chip(pane, text)
    b.FitWidth()
    b:SetScript("OnClick", function(self)
        List.chipOn[key] = not List.chipOn[key]
        self.SetOn(List.chipOn[key])
        List.Render(List.pane)
    end)
    b.SetOn(List.chipOn[key])
    return b
end

-- Rarity colors isn't a filter, so it sits apart from the chips, next to the search.
-- A click repaints right away (setting changes wait out combat); names ease to the new
-- colors (List.colors) and the scroll stays.
local function rarityChip(pane)
    local W = DUI.Widgets
    local b = W.Chip(pane, L["Rarity colors"])
    b.FitWidth()
    b:SetPoint("RIGHT", pane, "TOPRIGHT", -List.EDGE, -(List.SEARCH_Y + W.INPUT_H / 2))
    b:SetScript("OnClick", function()
        DUI:Set("Professions", "rarityNames", ns.Setting("rarityNames") ~= true)
        List.Render(pane, true)
    end)
    b:HookScript("OnEnter", function(self)
        W.Tooltip(self, L["Rarity colors"], L["Recipe names take the rarity color of what they make. Off, they show how likely a skill-up is."])
    end)
    b:HookScript("OnLeave", W.HideTooltip)
    return b
end

-- The list side of the page (pane: a frame on the page's left, List.W wide).
function List.Build(pane)
    List.pane = pane
    local box = DUI.Widgets.Input(pane, { search = true, itemNames = true, hint = SEARCH or L["Search"],
        onChange = function(t) List.Search(t) end })
    pane.rarity = rarityChip(pane)
    box:SetPoint("TOPLEFT", pane, "TOPLEFT", List.EDGE, -List.SEARCH_Y)
    box:SetPoint("RIGHT", pane.rarity, "LEFT", -DUI.Widgets.CHIP_GAP, 0)
    pane.search = box
    pane.skill = chip(pane, "skill", L["Skill-ups@@filter"])
    pane.mats = chip(pane, "mats", L["Have materials"])
    pane.profit = chip(pane, "profit", L["Profit"])
    pane.profit:HookScript("OnEnter", function(self)
        DUI.Widgets.Tooltip(self, L["Profit"], L["Puts the recipes that earn the most first, from the prices the Auction House has shown you."])
    end)
    pane.profit:HookScript("OnLeave", DUI.Widgets.HideTooltip)
    pane.profit:SetShown(ns.Profit.On())
    pane.slot = DUI.Widgets.Chip(pane, L["Slot"])
    pane.slot:SetScript("OnClick", function(self) List.SlotMenu(self) end)
    pane.slot:Hide()
    pane.stack = Win.Parts.Stack(pane, { top = List.TOP, bottom = ns.Spells.FOOT })
    ns.Spells.Build(pane)   -- profession spells under the list, to drag to a bar
    pane.note = Style.Text(pane, Style.SIZE.body, "CENTER")
    pane.note:SetPoint("CENTER", pane, "CENTER", 0, 0)
    Style.InkText(pane.note, "LABEL")   -- empty-list text
    pane.note:Hide()
    List.LayoutChips(pane)
    for _, e in ipairs(List.EVENTS) do DUI.RegisterEvent(e, List.OnEvent) end
end

-- Item info arrives (GET_ITEM_INFO_RECEIVED fires for any item, often many in a row):
-- read once things settle, and only for an item the list waits for. Bags moving only
-- change counts. The game's list event comes after every craft too, and a skill
-- line changes with any skill point: the whole list is read again only when its
-- recipes changed. A skill point reads their colors again (Data.Reskill), and
-- anything else only the counts (Data.Same).
function List.OnEvent(event, itemID, success)
    if event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
        local pane = List.pane
        if pane and pane:IsVisible() and ns.Data.Arrived(itemID, success) then List.Soon(List.ITEM_WAIT) end
    elseif event == "BAG_UPDATE_DELAYED" then
        List.Soon(0, true)
    elseif event == "TRADE_SKILL_LIST_UPDATE" or event == "SKILL_LINES_CHANGED" then
        List.Soon(0, "list")
    else
        List.Soon(0)
    end
end

-- Slot chip: a menu for one slot or all

-- The chips run left to right and wrap to another row when the next one doesn't
-- fit the list's width (longer words in other languages, Profit and Slot both
-- shown); the list starts under the last row.
function List.LayoutChips(pane)
    local W = DUI.Widgets
    local w = pane:GetWidth()
    if type(w) ~= "number" or w <= 0 then w = List.W end
    local x, row = List.EDGE, 0
    for _, b in ipairs({ pane.skill, pane.mats, pane.profit, pane.slot }) do
        if b:IsShown() then
            b.FitWidth()
            local bw = b:GetWidth()
            if x > List.EDGE and x + bw > w - List.EDGE then
                x, row = List.EDGE, row + 1
            end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", pane, "TOPLEFT", x, -(List.CHIPS_Y + row * (W.CHIP_HEIGHT + W.CHIP_GAP)))
            x = x + bw + W.CHIP_GAP
        end
    end
    local sf = pane.stack.scroll
    sf:SetPoint("TOPLEFT", pane, "TOPLEFT", Win.Parts.EDGE, -(List.TOP + row * (W.CHIP_HEIGHT + W.CHIP_GAP)))
end

local function paintSlot(pane)
    local name
    for _, s in ipairs(List.slots or {}) do if s.index == List.slot then name = s.name end end
    pane.slot.text:SetText(name or L["Slot"])
    pane.slot.SetOn(List.slot ~= nil)
    pane.slot:SetShown(#(List.slots or {}) > 0)
    List.LayoutChips(pane)
end

-- Pick one slot (nil = all): set the game's filter, then use the list it leaves.
function List.PickSlot(index)
    List.slot = index
    ns.Data.SetSlot(index)
    List.inSlot = index and ns.Data.Filtered() or nil
    paintSlot(List.pane)
    List.Render(List.pane)
end

function List.SlotMenu(owner)
    local keys, values = { 0 }, { [0] = L["All slots"] }
    for _, s in ipairs(List.slots or {}) do
        keys[#keys + 1] = s.index
        values[s.index] = s.name
    end
    DUI.Widgets.OpenMenu(owner, keys, values, List.slot or 0, function(k) List.PickSlot(k ~= 0 and k or nil) end, 140)
end

-- Re-read (profession opened or switched) and scroll to the top. A different
-- profession starts on all slots with the game's filter cleared.
function List.Fill(pane)
    pane = pane or List.pane
    if not pane then return end
    local prof = ns.Data.Profession()
    if (prof and prof.id) ~= List.slotProf then
        List.slotProf = prof and prof.id
        if List.slot then ns.Data.SetSlot(nil) end
        List.slot, List.inSlot = nil, nil
        List.slots = ns.Data.Slots()
    end
    List.whole, List.check = nil, nil
    ns.Data.ForgetWaits()
    List.data = ns.Data.Read()
    if List.slot then List.inSlot = ns.Data.Filtered() end
    paintSlot(pane)
    List.Render(pane)
    ns.Spells.Fill()
end

-- List events come in bursts (a craft touches bags, the list and skill). Re-read the
-- next frame (or `wait` s later for item info), only while shown, keeping the scroll.
-- One read covers the burst: a sooner request replaces a later pending one.
-- `counts`: only the bags moved, so the counts are read again in place, and nothing
-- is redrawn when none changed; "list": the same, unless the skill or the list
-- itself changed. Any other request in the burst reads everything.
function List.Soon(wait, counts)
    local pane = List.pane
    if not (pane and pane:IsVisible()) then return end
    if counts == "list" then List.check = true elseif not counts then List.whole = true end
    wait = wait or 0
    local at = GetTime() + wait
    if List.pending and List.pending <= at then return end
    List.pending = at
    C_Timer.After(wait, function()
        if List.pending ~= at then return end
        List.pending = nil
        if not pane:IsVisible() or ns.Data.Changing() then return end
        -- With a slot picked the game's filtered list may only now hold the pick.
        local whole, skilled = List.whole or not List.data or (List.check and List.slot ~= nil), false
        if not whole and List.check and not ns.Data.Same(List.data) then
            skilled = ns.Data.Reskill(List.data)
            whole = not skilled
        end
        List.whole, List.check = nil, nil
        if whole then
            ns.Data.ForgetWaits()
            List.data = ns.Data.Read()
            if List.slot then List.inSlot = ns.Data.Filtered() end
        elseif not ns.Data.Recount(List.data) and not skilled then
            return
        end
        if not List.Patch(pane) then List.Render(pane, true) end
        if ns.Window then ns.Window.Refreshed() end
    end)
end

-- Lift-in order: search, chips, visible rows.
-- The first rows (a profession switch lifts in only these; search and chips stay put).
function List.Rows(pane, out)
    out = out or {}
    for i, p in ipairs(pane.pieces or {}) do
        if i > 12 then break end
        out[#out + 1] = p
    end
    return out
end

function List.Pieces(pane)
    local out = { pane.search, pane.rarity, pane.skill, pane.mats }
    if pane.profit:IsShown() then out[#out + 1] = pane.profit end
    if pane.slot:IsShown() then out[#out + 1] = pane.slot end
    List.Rows(pane, out)
    for _, b in ipairs(ns.Spells.Pieces()) do out[#out + 1] = b end
    return out
end

-- What plugins get for a row (DaylightUI.API Paint, kind "craftrow"): icon and name.
-- A refill restores the Daylight UI look.
if DUI.APIReport then
    DUI.APIReport.Parts("craftrow", function(b) return { icon = b.icon, name = b.name } end)
    DUI.APIReport.Repainter("craftrow", function() if List.pane then List.Render(List.pane, true) end end, true)
end
