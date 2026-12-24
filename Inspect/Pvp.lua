-- The inspected player's PvP page on retail: honor level and kills, a card for each
-- rated bracket with its wins and losses, and their PvP talents. The client sends
-- these after the gear (INSPECT_HONOR_UPDATE).

local _, DUI = ...
DUI.Inspect = DUI.Inspect or {}
local ns = DUI.Inspect
if not DUI.IS_RETAIL then ns.PvpPage = false; return end   -- false, not missing: Module.lua lists it
local L = DUI.L
local Style = DUI.Style
local secret = DUI.IsSecret

local Page = {}
ns.PvpPage = Page

Page.EDGE = 14
Page.TOP = 18            -- honor level and kills
Page.CARDS = 50          -- the first row of cards
Page.GAP = 10
Page.BIG_H, Page.SMALL_H = 120, 104
Page.BIG, Page.SMALL = 40, 26     -- a rating's size
Page.BIGS = 2            -- this many on the first row
Page.BAR = 6
Page.SLOT = 36

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    return select(2, DUI.SafeReturn(fn, ...))
end

local function num(v) return type(v) == "number" and not secret(v) and v or nil end
local function big(n) return type(BreakUpLargeNumbers) == "function" and BreakUpLargeNumbers(n) or tostring(n) end

local function arena(i)
    return function()
        if type(GetInspectArenaData) ~= "function" then return nil end
        local ok, rating, played, won = DUI.SafeReturn(GetInspectArenaData, i)
        if ok then return rating, played, won end
    end
end

local function stats(name, played, won)
    return function()
        local t = type(C_PaperDollInfo) == "table" and call(C_PaperDollInfo[name]) or nil
        if type(t) == "table" then return t.rating, t[played], t[won] end
    end
end

-- In the game's own order, which decides between equal ratings.
Page.BRACKETS = {
    { id = "2v2", text = ARENA_BATTLES_2V2 or L["2v2"], read = arena(1) },
    { id = "3v3", text = ARENA_BATTLES_3V3 or L["3v3"], read = arena(2) },
    { id = "rbg", text = PVP_RATED_BATTLEGROUNDS or L["Rated Battlegrounds"], read = stats("GetInspectRatedBGData", "played", "won") },
    { id = "shuffle", text = PVP_RATED_SOLO_SHUFFLE or L["Solo Shuffle"], read = stats("GetInspectRatedSoloShuffleData", "roundsPlayed", "roundsWon") },
    { id = "blitz", text = PVP_RATED_BG_BLITZ or L["Battleground Blitz"], read = stats("GetInspectRatedBGBlitzData", "gamesPlayed", "gamesWon") },
}

-- { honor, kills, brackets = { { id, text, rating, won, lost } } }, the best rating first.
-- brackets is nil where the game shows no ratings (below the level for them).
function Page.Read()
    local out = {}
    if type(GetInspectHonorData) == "function" then
        local ok, _, _, _, _, kills, _, honor = DUI.SafeReturn(GetInspectHonorData)
        if ok then out.kills, out.honor = num(kills), num(honor) end
    end
    local S = C_SpecializationInfo
    if type(S) == "table" and call(S.CanPlayerUsePVPTalentUI) == false then
        out.honor = nil
        return out
    end
    out.brackets = {}
    for i, b in ipairs(Page.BRACKETS) do
        local rating, played, won = b.read()
        rating, played, won = num(rating) or 0, num(played) or 0, num(won) or 0
        out.brackets[i] = { id = b.id, text = b.text, order = i, rating = rating, won = won, lost = math.max(0, played - won) }
    end
    table.sort(out.brackets, function(a, b)
        if a.rating ~= b.rating then return a.rating > b.rating end
        local x, y = a.won + a.lost, b.won + b.lost
        if x ~= y then return x > y end
        return a.order < b.order
    end)
    return out
end

-- ---------------------------------------------------------------------
-- Cards
-- ---------------------------------------------------------------------

local function makeCard(page, i)
    local c = CreateFrame("Frame", nil, page)
    c.shell = Style.Shell(c, { borderPx = 1, noBevel = true, bgAlpha = 1, shadowAlpha = 0 })
    c.name = Style.Text(c, Style.SIZE.body, "LEFT")
    c.name:SetPoint("TOPLEFT", c, "TOPLEFT", 14, -12)
    c.share = Style.Text(c, Style.SIZE.body, "RIGHT")
    c.share:SetPoint("TOPRIGHT", c, "TOPRIGHT", -14, -12)
    c.name:SetPoint("RIGHT", c.share, "LEFT", -8, 0)
    c.name:SetWordWrap(false)
    c.rating = Style.Text(c, i <= Page.BIGS and Page.BIG or Page.SMALL, "LEFT")
    c.rating:SetPoint("TOPLEFT", c, "TOPLEFT", 14, -30)
    c.none = Style.Text(c, Style.SIZE.title, "LEFT")
    c.none:SetPoint("TOPLEFT", c, "TOPLEFT", 14, -36)
    c.none:SetText(L["Not played"])
    Style.InkText(c.none, "OFF")
    c.bar = Style.Bar(c)
    c.bar:SetHeight(Page.BAR)
    c.bar:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 14, 32)
    c.bar:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -14, 32)
    c.record = Style.Text(c, Style.SIZE.body, "LEFT")
    c.record:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 14, 11)
    return c
end

local function place(page)
    local w = ns.Window.W - 2 * Page.EDGE
    for i, c in ipairs(page.cards) do
        local first = i <= Page.BIGS
        local n = first and Page.BIGS or #page.cards - Page.BIGS
        local at = first and i - 1 or i - Page.BIGS - 1
        local cw = (w - (n - 1) * Page.GAP) / n
        c:SetSize(cw, first and Page.BIG_H or Page.SMALL_H)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", page, "TOPLEFT", Page.EDGE + at * (cw + Page.GAP),
            -(Page.CARDS + (first and 0 or Page.BIG_H + Page.GAP)))
    end
end

local function fillCard(c, b, who)
    local Hex = DUI.Win.Parts.Hex
    local games = b.won + b.lost
    local played = b.rating > 0 or games > 0
    c.bracket = b
    c.name:SetText(b.text)
    Style.InkText(c.name, "LABEL")
    c.none:SetShown(not played)
    c.rating:SetShown(played)
    c.bar:SetShown(games > 0)
    c.record:SetShown(played)
    c.share:SetText(games > 0 and string.format(L["%d%% won"], math.floor(b.won * 100 / games + 0.5)) or "")
    Style.InkText(c.share, "VALUE")
    if not played then return end
    Style.InkText(c.rating, "pop")
    DUI.Win.Parts.Count(c.rating, big(b.rating), who .. b.id)
    c.bar:SetMinMaxValues(0, math.max(1, games))
    Style.PaintAccentBar(c.bar)
    Style.SetBarValue(c.bar, b.won, c.who ~= who .. b.id)
    c.who = who .. b.id
    local v = Hex(Style.INK.VALUE)
    c.record:SetText(string.format(L["%s won · %s lost"], v .. big(b.won) .. "|r", v .. big(b.lost) .. "|r"))
    Style.InkText(c.record, "LABEL")
end

-- ---------------------------------------------------------------------
-- The page
-- ---------------------------------------------------------------------

function Page.Build(page)
    page.honor = Style.Text(page, Style.SIZE.body, "LEFT")
    page.honor:SetPoint("LEFT", page, "TOPLEFT", Page.EDGE + 6, -(Page.TOP + 9))
    page.kills = Style.Text(page, Style.SIZE.body, "RIGHT")
    page.kills:SetPoint("RIGHT", page, "TOPRIGHT", -(Page.EDGE + 6), -(Page.TOP + 9))
    page.honorNum = Style.Text(page, Style.SIZE.title, "LEFT")
    page.honorNum:SetPoint("LEFT", page.honor, "RIGHT", 6, 0)
    page.killsNum = Style.Text(page, Style.SIZE.title, "RIGHT")
    page.killsNum:SetPoint("RIGHT", page, "TOPRIGHT", -(Page.EDGE + 6), -(Page.TOP + 9))
    page.kills:ClearAllPoints()
    page.kills:SetPoint("RIGHT", page.killsNum, "LEFT", -6, 0)
    page.honor:SetText(L["Honor level"])
    page.kills:SetText(HONORABLE_KILLS or L["Honorable kills"])
    page.cards = {}
    for i = 1, #Page.BRACKETS do page.cards[i] = makeCard(page, i) end
    place(page)

    local y = Page.CARDS + Page.BIG_H + Page.GAP + Page.SMALL_H + 18
    local foot = CreateFrame("Frame", nil, page)
    page.talents = foot
    foot:SetPoint("TOPLEFT", page, "TOPLEFT", Page.EDGE, -y)
    foot:SetPoint("TOPRIGHT", page, "TOPRIGHT", -Page.EDGE, -y)
    foot:SetHeight(28 + Page.SLOT)
    foot.head = Style.Text(foot, Style.SIZE.small, "LEFT")
    foot.head:SetPoint("TOPLEFT", foot, "TOPLEFT", 0, 0)
    foot.head:SetText(Style.Upper(PVP_TALENTS or L["PvP talents"]))
    foot.rule = DUI.Win.Parts.Rule(foot)
    foot.rule:SetPoint("TOPLEFT", foot, "TOPLEFT", 0, -16)
    foot.rule:SetPoint("TOPRIGHT", foot, "TOPRIGHT", 0, -16)
    foot.slots = {}
    local third = (ns.Window.W - 2 * Page.EDGE) / ns.RetailTalents.SLOTS
    for i = 1, ns.RetailTalents.SLOTS do
        local b = ns.RetailTalents.MakeSlot(foot, i, Page.SLOT)
        b:SetPoint("TOPLEFT", foot, "TOPLEFT", 6 + (i - 1) * third, -26)
        b.words = Style.Text(foot, Style.SIZE.body, "LEFT")
        b.words:SetPoint("LEFT", b, "RIGHT", 12, 0)
        b.words:SetWidth(third - Page.SLOT - 24)
        foot.slots[i] = b
    end
end

function Page.Fill(page)
    local unit = ns.Window.unit
    if not unit then return end
    local data = Page.Read()
    local guid = UnitGUID(unit)
    local who = (secret(guid) or type(guid) ~= "string") and unit or guid
    page.honor:SetShown(data.honor ~= nil)
    page.honorNum:SetShown(data.honor ~= nil)
    page.kills:SetShown(data.kills ~= nil)
    page.killsNum:SetShown(data.kills ~= nil)
    for _, fs in ipairs({ page.honor, page.kills }) do Style.InkText(fs, "LABEL") end
    for _, fs in ipairs({ page.honorNum, page.killsNum }) do Style.InkText(fs, "pop") end
    if data.honor then DUI.Win.Parts.Count(page.honorNum, big(data.honor), who) end
    if data.kills then DUI.Win.Parts.Count(page.killsNum, big(data.kills), who) end
    for i, c in ipairs(page.cards) do
        local b = data.brackets and data.brackets[i]
        c:SetShown(b ~= nil)
        if b then fillCard(c, b, who) end
    end
    local foot = page.talents
    foot:SetShown(data.brackets ~= nil)
    Style.InkText(foot.head, "pop")
    ns.RetailTalents.FillSlots(foot.slots)
    for _, b in ipairs(foot.slots) do
        b.words:SetText(b.talent and b.talent.name or TALENT_NOT_SELECTED or L["Talent not selected."])
        Style.InkText(b.words, b.talent and "VALUE" or "OFF")
    end
end

function Page.Pieces(page)
    local out = {}
    for _, c in ipairs(page.cards) do if c:IsShown() then out[#out + 1] = c end end
    out[#out + 1] = page.talents
    return out
end

ns.PAGES[#ns.PAGES + 1] = { id = "pvp", text = PVP or L["PvP"], Build = Page.Build, Fill = Page.Fill, pieces = Page.Pieces }
