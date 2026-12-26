local stub = require("stub")
local LR = require("lfgretail")
local KW = require("lfgkeys")

-- Retail's group finder: the Mythic+ page.

local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function click(b) stub.Key(function() b:Click() end); LR.Settle(12) end
local function hover(b)
    b.GetLeft, b.GetBottom = function() return 600 end, function() return 300 end
    b:GetScript("OnEnter")(b)
    return LR.Tip()
end
local function load(keys, spec)
    spec = spec or {}
    spec.keys = keys
    local DUI = stub.Load({ game = "retail", before = LR.world(spec) })
    LR.Settle(3)
    return DUI.Lfg.Retail, DUI
end
local function press(b)
    hover(b)
    local c = _G.DaylightUILfgPress
    if c and c:IsShown() and c.row == b then stub.SecureClick(c, "LeftButton", false); LR.Settle(12) else click(b) end
end
local function open(keys, spec)
    local R = load(keys, spec)
    LR.Key("dungeons")
    press(R.rail.rows.keys)
    local page = R.frame.pages.keys
    if page then page.main:SetSize(700, 560); page.Refill() end
    return R, page, LR.keys
end
local function has(text, want) T.truthy(string.find(text or "", want, 1, true), "'" .. want .. "' in '" .. tostring(text) .. "'") end
local function hasnt(text, want) T.falsy(string.find(text or "", want, 1, true), "no '" .. want .. "' in '" .. tostring(text) .. "'") end
local function names(page) local out = {}; for _, b in ipairs(page.tiles) do if b:IsShown() then out[#out + 1] = b.name:GetText() end end return table.concat(out, ", ") end
local function tile(page, name) for _, b in ipairs(page.tiles) do if b:IsShown() and b.name:GetText() == name then return b end end end
local function line(page, label) for _, b in ipairs(page.card.body.pieces) do if b.label and b.value and b.label:GetText() == label then return b.value:GetText() end end end
local function again() LR.Event("CHALLENGE_MODE_MAPS_UPDATE") end

T.test("lfg retail keys: every dungeon of the season, best first", function()
    local R, page = open()
    T.eq(R.page, "keys")
    T.eq(names(page), "Altar of Fangs, Kings' Rest, Voidscar Arena, Ruby Life Pools, Temple of Sethraliss, Den of Nalorakk, The Blinding Vale, Murder Row")
    local b = tile(page, "Altar of Fangs")
    T.eq(b.level:GetText(), "+12"); T.eq(b.time:GetText(), "31:20")
    T.eq(page.season:GetText(), "Mythic+ Dungeons (Midnight Season 1)")
    clean()
end)

T.test("lfg retail keys: dungeons with the same score go the game's way, Z to A", function()
    local _, page = open({ maps = { { 1, "Alpha" }, { 2, "Gamma" }, { 3, "beta" } } })
    T.eq(names(page), "Gamma, beta, Alpha")
end)

T.test("lfg retail keys: over time is said, never done is gray", function()
    local _, page = open()
    local late, none = tile(page, "Voidscar Arena"), tile(page, "Murder Row")
    T.eq(late.level:GetText(), "+12"); T.eq(late.time:GetText(), "36:40")
    local r, g = late.time:GetTextColor()
    T.truthy(r > g, "red, not green")
    T.eq(none.level:GetText(), ""); T.eq(none.time:GetText(), "")
    T.truthy(none.icon:IsDesaturated())
    T.falsy(late.icon:IsDesaturated())
    has(hover(none), "Not done")
    clean()
end)

T.test("lfg retail keys: a score as good in time as over time counts as over time", function()
    local _, page = open({ maps = { { 1, "Alpha", intime = { 9, 1500, 200 }, over = { 11, 2500, 200 }, total = 200 } } })
    T.eq(page.tiles[1].level:GetText(), "+11")
end)

T.test("lfg retail keys: a run of over an hour shows its hours", function()
    local _, page = open({ maps = { { 1, "Alpha", over = { 9, 3725, 200 }, total = 200 } } })
    T.eq(page.tiles[1].time:GetText(), "1:02:05")
end)

T.test("lfg retail keys: the hover says what the game's says", function()
    local _, page = open()
    local text = hover(tile(page, "Voidscar Arena"))
    has(text, "Voidscar Arena"); has(text, "310"); has(text, "Best Run"); has(text, "+10"); has(text, "28:20")
    clean()
end)

T.test("lfg retail keys: a click on a dungeon fills the card, and it stays", function()
    local _, page = open()
    T.eq(page.card.title:GetText(), "Altar of Fangs", "the best one first")
    click(tile(page, "Voidscar Arena"))
    T.eq(page.card.title:GetText(), "Voidscar Arena")
    T.eq(line(page, "Level"), "+12")
    has(line(page, "Rating"), "310")
    again()
    T.eq(page.card.title:GetText(), "Voidscar Arena")
    click(tile(page, "Murder Row"))
    T.eq(line(page, "Level"), nil)
    T.falsy(page.card.go:IsShown(), "nothing to press on this card")
    clean()
end)

T.test("lfg retail keys: the rating in its color, on the page and the rail", function()
    local R, page, K = open()
    T.eq(page.rating.value:GetText(), "2541")
    T.eq(R.rail.rows.keys.spec.value.text, "2541")
    K.score = 2600; again()
    T.eq(page.rating.value:GetText(), "2600"); T.eq(R.rail.rows.keys.spec.value.text, "2600")
    has(hover(page.rating), "overall score")
    clean()
end)

T.test("lfg retail keys: Shift-click links the rating, a plain click doesn't", function()
    local _, page = open()
    local linked
    DaylightUI.InsertLink = function(l) linked = l return true end
    click(page.rating)
    T.eq(linked, nil)
    _G.IsModifiedClick = function(k) return k == "CHATLINK" end
    click(page.rating)
    has(linked, "dungeonscore:2541")
    clean()
end)

T.test("lfg retail keys: this week's affixes, and a week with fewer of them", function()
    local _, page, K = open()
    T.eq(page.affixes[4]:IsShown(), true)
    has(hover(page.affixes[3]), "Xal'atath's Guile"); has(LR.Tip(), "makes it harder")
    K.affixes = { 9 }; LR.Event("MYTHIC_PLUS_CURRENT_AFFIX_UPDATE")
    T.truthy(page.affixes[1]:IsShown()); T.falsy(page.affixes[2]:IsShown())
    K.affixes = false; again()
    T.falsy(page.affixes[1]:IsShown()); T.falsy(page.week:IsShown())
    clean()
end)

T.test("lfg retail keys: how far the vault is, step by step", function()
    local _, page, K = open({ vault = { { 1, 0 }, { 4, 0 }, { 8, 0 } } })
    T.eq(page.state, "incomplete")
    T.eq(page.vault.count:GetText(), "0 of 1 dungeons"); has(page.vault.note:GetText(), "first choice")
    has(hover(page.vault), "Complete a Heroic or Mythic")
    K.vault = { { 1, 1 }, { 4, 3 }, { 8, 3 } }; LR.Event("WEEKLY_REWARDS_UPDATE")
    T.eq(page.state, "complete")
    T.eq(page.vault.count:GetText(), "3 of 4 dungeons"); has(page.vault.note:GetText(), "second choice")
    has(hover(page.vault), "Complete 1 more to unlock a second")
    K.vault = { { 1, 1 }, { 4, 4 }, { 8, 6 } }; LR.Event("WEEKLY_REWARDS_UPDATE")
    has(hover(page.vault), "Complete 2 more to unlock a third")
    clean()
end)

T.test("lfg retail keys: every choice earned, and how to better them", function()
    local all = { { 1, 1 }, { 4, 4 }, { 8, 8 } }
    local _, page, K = open({ vault = all, runs = { 0, 0, 9 }, history = { 12, 10, 10, 11, 9, 9, 12, 9, 7 } })
    has(hover(page.vault), "all available rewards"); has(LR.Tip(), "Complete 3 Mythic Level 10")
    K.runs = { 2, 3, 3 }
    has(hover(page.vault), "Complete 2 dungeons on Mythic difficulty")
    K.runs = { 0, 5, 3 }
    has(hover(page.vault), "Complete 5 Mythic Level 2")
    clean()
end)

T.test("lfg retail keys: rewards waiting are said first", function()
    local _, page, K = open({ collect = true })
    T.eq(page.vault.note:GetText(), "Visit the Great Vault to collect your reward!")
    has(hover(page.vault), "rewards waiting")
    K.collect = false; LR.Event("WEEKLY_REWARDS_UPDATE")
    hasnt(hover(page.vault), "rewards waiting")
    clean()
end)

T.test("lfg retail keys: the vault opens from the game's own chest, never from an addon", function()
    local R, page = open()
    T.truthy(_G.ChallengesFrame, "the rail's press loaded the game's page")
    T.falsy(LR.keysByUs, "not an addon")
    local c = KW.Chest()
    T.eq(c:GetParent(), page.vault); T.truthy(c:IsVisible()); T.eq(c:GetAlpha(), 0)
    KW.ClickChest()
    T.eq(LR.Calls("Vault"), 1); T.eq(LR.Calls("VaultByAddon"), 0)
    has((function() c:GetScript("OnEnter")(c) return LR.Tip() end)(), "Great Vault Rewards")
    press(R.rail.rows.dungeons)
    T.eq(c:GetParent(), ChallengesFrame.WeeklyInfo.Child, "given back"); T.eq(c:GetAlpha(), 1)
    T.eq(select(5, c:GetPoint(1)), -5)
    press(R.rail.rows.keys)
    T.eq(c:GetParent(), page.vault)
    R.Close(); LR.Settle(30)
    T.eq(c:GetParent(), ChallengesFrame.WeeklyInfo.Child, "and with the window")
    clean()
end)

T.test("lfg retail keys: opened with the game's page not loaded, a press on the vault loads it", function()
    local R = load()
    LR.Key("dungeons")
    R.ShowPage("keys", true); LR.Settle(12)
    local page = R.frame.pages.keys
    T.falsy(_G.ChallengesFrame)
    press(page.vault)
    T.truthy(_G.ChallengesFrame); T.falsy(LR.keysByUs)
    T.eq(R.page, "keys"); T.eq(KW.Chest():GetParent(), page.vault)
    clean()
end)

T.test("lfg retail keys: it opens and reads in a fight", function()
    local R = load()
    LR.Key("dungeons")
    stub.combat = true; LR.Event("PLAYER_REGEN_DISABLED")
    click(R.rail.rows.keys)
    T.eq(R.page, "keys"); T.eq(R.frame.pages.keys.rating.value:GetText(), "2541")
    stub.combat = false; LR.Event("PLAYER_REGEN_ENABLED")
    clean()
end)

T.test("lfg retail keys: never had a key: how to get one, no rating, no vault", function()
    local R, page, K = open(KW.Sample("mplusnew"))
    T.eq(page.state, "none")
    has(page.words:GetText(), "To get started")
    T.truthy(page.words:IsShown()); T.falsy(page.rating:IsShown()); T.falsy(page.vault:IsShown()); T.falsy(page.affixes[1] and page.affixes[1]:IsShown() or false)
    T.eq(R.rail.rows.keys.spec.value, nil)
    T.eq(names(page):find("Murder Row") ~= nil, true, "the dungeons are there")
    K.owned = 2; LR.Event("BAG_UPDATE_DELAYED")
    T.eq(page.state, "incomplete", "a key in the bags"); T.falsy(page.words:IsShown()); T.truthy(page.affixes[1]:IsShown())
    clean()
end)

T.test("lfg retail keys: a new season is told once", function()
    local _, page, K = open({ seen = 16 })
    T.truthy(page.moment:IsShown()); T.falsy(page.main:IsShown())
    has(page.moment.sub:GetText(), "New Seasonal Affix: Xal'atath's Guile")
    click(page.moment.close)
    T.eq(K.seen, 17); T.truthy(page.main:IsShown())
    clean()
end)

T.test("lfg retail keys: the dungeons come late from the server", function()
    local _, page, K = open({ maps = {} })
    T.eq(names(page), "")
    T.truthy(LR.Calls("RequestMapInfo") > 0)
    K.maps = KW.Maps(); again()
    T.eq(#page.maps, 8); T.eq(page.card.title:GetText(), "Altar of Fangs")
    clean()
end)

T.test("lfg retail keys: between seasons the page says so", function()
    local R = load(nil, { season = false })
    LR.Key("dungeons")
    R.ShowPage("keys", true); LR.Settle(12)
    T.eq(R.frame.current, "note")
    has(R.frame.pages.note.text:GetText(), "between seasons")
    clean()
end)

T.test("lfg retail keys: in a small window the vault keeps its room, and many dungeons fit", function()
    local maps = {}
    for i = 1, 14 do maps[i] = { i, "Dungeon " .. i } end
    local _, page = open({ maps = maps })
    page.main:SetSize(490, 498); page.Refill()
    T.eq(page.vault.count:GetText(), "3 of 4")
    local last = page.tiles[14]
    local y = select(5, last:GetPoint(1))
    T.truthy(-y + last:GetHeight() <= 498, "the last row is inside")
    clean()
end)

T.test("lfg retail keys: nothing of it on Forever", function()
    local DUI = stub.Load({})
    T.eq(DUI.Lfg.Retail and DUI.Lfg.Retail.Keys, nil)
end)
