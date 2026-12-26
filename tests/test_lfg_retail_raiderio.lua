local stub = require("stub")
local LR = require("lfgretail")
local FW = require("lfgfind")

-- Raider.IO's numbers on the cards of retail's group finder: the main's rating, the best key
-- in every dungeon, and the raid, for a group's leader and for the people signing up.

local G, A = FW.G, FW.A
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function click(b) stub.Key(function() b:Click() end); LR.Settle(8) end
local function run(n, name, late) return { mapScore = 300, finishedSuccess = not late, bestLevelIncrement = 1, bestRunLevel = n, mapName = name } end
local HOME = "-" .. (GetNormalizedRealmName and GetNormalizedRealmName() or "Realm")

local function mine(applicants, people, listing)
    local asked
    local world = FW.world({ applicants = applicants, listing = listing or FW.Mine(), leader = true })
    local DUI = stub.Load({ game = "retail", before = function() world(); _G.RaiderIO = nil; if people then asked = FW.Rio(people) end end })
    HOME = "-" .. GetNormalizedRealmName()
    LR.Settle(3); LR.Key("dungeons")
    local R = DUI.Lfg.Retail
    click(R.rail.rows.group)
    local page = R.frame.pages.group
    page:SetSize(R.frame:GetWidth() - 212, R.frame:GetHeight() - 63)
    page.mine:SetSize(page:GetWidth(), page:GetHeight()); page.mine.table:Layout()
    return page.mine, asked, DUI
end
local function find(g, people, at)
    local asked
    local world = FW.world({ groups = { g } })
    local DUI = stub.Load({ game = "retail", before = function() world(); _G.RaiderIO = nil; if people then asked = FW.Rio(people) end end })
    LR.Settle(3); LR.Key("dungeons")
    local R = DUI.Lfg.Retail
    click(R.rail.rows[at or "find:2"])
    local page = R.frame.pages.find
    page:SetSize(R.frame:GetWidth() - 212, R.frame:GetHeight() - 63)
    page.table:Layout(); FW.Answer(); page.table:Layout()
    local b = page.table:Row(1)
    b:GetScript("OnClick")(b, "LeftButton"); LR.Settle(8)
    return page, asked, DUI
end
-- What stands on the card under Raider.IO's heading.
local function seen(card)
    local out, on = { keys = {}, order = {}, pips = {} }, false
    for _, b in ipairs(card.body.pieces) do
        if b.opts then on = b.text:GetText() == "RAIDER.IO"; if on then out.on = true end
        elseif on and b.tiles then
            for i, t in ipairs(b.tiles) do
                if t:IsShown() then out.keys[t.name] = { text = t.level:GetText(), here = t.here:IsShown(), state = t.state }; out.order[i] = t.name end
            end
        elseif on and b.pips then
            local lit = {}
            for i, p in ipairs(b.pips) do if p:IsShown() then lit[i] = p.lit:IsShown() and "x" or "." end end
            out.pips[#out.pips + 1] = b.label:GetText() .. " " .. b.value:GetText() .. " " .. table.concat(lit)
        elseif on and b.label then out[b.label:GetText()] = b.value:GetText() end
    end
    return out
end
local function count(card) return #card.body.pieces end
local function who(name, more) return A(1, { { name, "ROGUE", 260, 270, "DAMAGER", "DAMAGER", more or { score = 2702 } } }) end
local FULL = FW.RIO["Ilyndra-Aerie"]

T.test("raider.io: a leader's and an applicant's card show it, and nothing is there without the addon", function()
    local page = mine(FW.Four(), FW.RIO)
    local s = seen(page.card)
    T.truthy(s.on); T.truthy(s["Main's rating"]:find("3120", 1, true))
    T.eq(s.keys["Altar of Fangs"].text, "+13"); T.eq(s.keys["Altar of Fangs"].here, true); T.eq(s.order[1], "Altar of Fangs", "tonight's first")
    T.eq(#s.order, 8); T.eq(s.keys["Ruby Life Pools"].state, "late"); T.eq(s.keys["Den of Nalorakk"].state, "none"); T.eq(s.keys["Den of Nalorakk"].text, "")
    T.eq(table.concat(s.pips, "|"), "Heroic 8 / 8 xxxxxxxx|Mythic 3 / 8 xxx.....|Main, Mythic 8 / 8 xxxxxxxx")
    local with = count(page.card)
    page = mine(FW.Four(), nil)
    T.falsy(seen(page.card).on); T.truthy(count(page.card) < with)
    page = find(G(1, { leaderName = "Vae-Aerie", leaderOverallDungeonScore = 2684 }), { ["Vae-Aerie"] = FULL })
    s = seen(page.card)
    T.truthy(s["Main's rating"]:find("3120", 1, true)); T.eq(s.keys["Altar of Fangs"].here, true); T.eq(#s.pips, 0, "a key's leader: the keys")
    page = find(G(1, { leaderName = "Vae-Aerie" }), nil); T.falsy(seen(page.card).on)
    clean()
end)

T.test("raider.io: a raid's leader shows the raid, step by step, and the main's when it is further", function()
    local g = { act = 5, leaderName = "Bran-Aerie", who = { { "TANK", "WARRIOR", "", true } } }
    local page = find(G(1, g), { ["Bran-Aerie"] = { keys = { AOF = 12 }, main = 3000, raid = { { "UOK", 3, 1 }, { "VA", 1, 8 }, { "VA", 2, 8 }, { "VA", 3, 2, { 1, 0, 4, 0, 0, 0, 0, 0 } } }, mainRaid = { { "VA", 2, 8 }, { "VA", 3, 5 } } } }, "find:3")
    local s = seen(page.card)
    T.eq(table.concat(s.pips, "|"), "Heroic 8 / 8 xxxxxxxx|Mythic 2 / 8 x.x.....|Main, Mythic 5 / 8 xxxxx...", "the bosses really down; Normal says nothing more")
    T.eq(#s.order, 0); T.falsy(s["Main's rating"])
    page = find(G(1, g), { ["Bran-Aerie"] = { raid = { { "VA", 3, 5 } }, mainRaid = { { "VA", 3, 5 }, { "VA", 2, 8 } } } }, "find:3")
    T.eq(table.concat(seen(page.card).pips, "|"), "Mythic 5 / 8 xxxxx...", "a main no further isn't named")
    page = find(G(1, g), { ["Bran-Aerie"] = { raid = {}, mainRaid = { { "VA", 2, 1 } } } }, "find:3")
    T.eq(table.concat(seen(page.card).pips, "|"), "Main, Heroic 1 / 8 x.......")
    g.act = 6
    page = find(G(1, g), { ["Bran-Aerie"] = { raid = { { "VA", 3, 5 } } } }, "find:3")
    T.falsy(seen(page.card).on, "an old raid: this season's bosses would pass for that raid's")
    clean()
end)

T.test("raider.io: someone it doesn't know, or knows nothing of, leaves no heading", function()
    local page = mine({ who("Ann-Aerie") }, {}); T.falsy(seen(page.card).on)
    page = mine({ who("Ann-Aerie") }, { ["Ann-Aerie"] = { keys = {}, raid = {} } }); T.falsy(seen(page.card).on)
    page = mine({ who("Ann-Aerie") }, { ["Ann-Aerie"] = { keys = { AOF = 12 }, main = 3000, blocked = true } }); T.falsy(seen(page.card).on, "too old to show, by its own rule")
    clean()
end)

T.test("raider.io: the main's rating only when it is higher than what the card already says", function()
    local page = mine({ who("Ann-Aerie", { score = 2900 }) }, { ["Ann-Aerie"] = { keys = { AOF = 12 }, score = 2500, main = 2900 } })
    T.falsy(seen(page.card)["Main's rating"]); T.truthy(seen(page.card).on)
    page = mine({ who("Ann-Aerie", { score = 2900 }) }, { ["Ann-Aerie"] = { keys = {}, main = 2901 } })
    T.truthy(seen(page.card)["Main's rating"]); T.eq(#seen(page.card).order, 0, "eight empty dungeons say nothing")
    clean()
end)

T.test("raider.io: the game's newer run wins over yesterday's", function()
    local page = mine({ who("Ann-Aerie", { score = 2702, here = run(15, "Altar of Fangs"), best = run(16, "Murder Row", true) }) }, { ["Ann-Aerie"] = { keys = { AOF = 12, MR = 10 } } })
    local s = seen(page.card)
    T.eq(s.keys["Altar of Fangs"].text, "+15"); T.eq(s.keys["Altar of Fangs"].state, "done"); T.eq(s.keys["Murder Row"].text, "+16"); T.eq(s.keys["Murder Row"].state, "late")
    page = mine({ who("Ann-Aerie", { score = 2702, here = run(12, "Altar of Fangs"), best = run(9, "Murder Row") }) }, { ["Ann-Aerie"] = { keys = { AOF = -12, MR = 10 } } })
    s = seen(page.card)
    T.eq(s.keys["Altar of Fangs"].state, "done", "the same key, in time now"); T.eq(s.keys["Murder Row"].text, "+10")
    page = mine({ who("Ann-Aerie", { score = 2702 }) }, { ["Ann-Aerie"] = { keys = { AOF = 12 } } })
    T.eq(seen(page.card).keys["Altar of Fangs"].text, "+12", "the first person's newer run isn't left in Raider.IO's own table")
    clean()
end)

T.test("raider.io: your own realm's names are asked for with the realm", function()
    local people = {}
    local page, asked = mine({ who("Target") }, people)
    T.eq(asked[1], "Target" .. HOME, "a player called Target isn't your target")
    clean()
end)

T.test("raider.io: a name that comes later brings it along", function()
    local a = A(1, { { false, "ROGUE", 260, 270, "DAMAGER", "DAMAGER", { score = 2702 } } })
    local page, asked = mine({ a }, { ["Ann-Aerie"] = FULL })
    T.falsy(seen(page.card).on); T.eq(#asked, 0)
    FW.Became(1, nil, { who = { { "Ann-Aerie", "ROGUE", 260, 270, "DAMAGER", "DAMAGER", { score = 2702 } } } })
    T.truthy(seen(page.card).on)
    local f, asked2 = find(G(1, { leaderName = false }), { ["Vae-Aerie"] = FULL })
    T.falsy(seen(f.card).on); T.eq(#asked2, 0)
    FW.Update(1, { leaderName = "Vae-Aerie" }); LR.Settle(8)
    T.truthy(seen(f.card).on)
    clean()
end)

T.test("raider.io: loaded later than Daylight UI, it is there at the next look", function()
    local page = mine({ who("Ann-Aerie") }, nil)
    T.falsy(seen(page.card).on)
    FW.Rio({ ["Ann-Aerie"] = FULL })
    FW.Became(1, "applied")
    T.truthy(seen(page.card).on)
    clean()
end)

T.test("raider.io: an error inside it is reported once and the card still stands", function()
    local page = mine({ who("Ann-Aerie") }, nil)
    local n = 0
    _G.RaiderIO = { GetProfile = function() n = n + 1; error("broken") end }
    for _ = 1, 5 do FW.Became(1, "applied") end
    T.eq(#stub.errors, 1); T.eq(n, 1, "not asked again"); T.truthy(page.card.go:IsShown())
    stub.errors = {}
    page = mine({ who("Ann-Aerie") }, nil)
    _G.RaiderIO = { GetProfile = function() return { mythicKeystoneProfile = { sortedDungeons = { {} } } } end }
    FW.Became(1, "applied")
    T.falsy(seen(page.card).on, "a shape it never had"); T.truthy(#stub.errors <= 1); T.truthy(page.card.go:IsShown())
    stub.errors = {}
end)

T.test("raider.io: names hidden in a boss fight are never handed over", function()
    local page, asked = mine({ who("Ann-Aerie") }, { ["Ann-Aerie"] = FULL })
    stub.WrapSecrets(); FW.state.chat = true; FW.BossFight(true); stub.EnterCombat()
    local before = #asked
    FW.SignUp(A(2, { { "Bob-Aerie", "MAGE", nil, 250, "DAMAGER", "DAMAGER" } }))
    FW.Became(1, "applied")
    for i = before + 1, #asked do T.falsy(DaylightUI.IsSecret(asked[i])) end
    clean()
end)

T.test("raider.io: with a hundred signing up only the picked one is asked for", function()
    local list = {}
    for i = 1, 100 do list[i] = A(i, { { "P" .. i .. "-Aerie", "ROGUE", 260, 270, "DAMAGER", "DAMAGER" } }) end
    local page, asked = mine(list, {})
    local names = {}
    for _, n in ipairs(asked) do names[n] = true end
    local n = 0
    for _ in pairs(names) do n = n + 1 end
    T.eq(n, 1); T.eq(asked[1], "P1-Aerie")
    clean()
end)

T.test("raider.io: the hover says it in words", function()
    local page = mine({ who("Ann-Aerie") }, { ["Ann-Aerie"] = FULL })
    local m = page.table:Row(1).people[1]
    m:GetScript("OnEnter")(m)
    local tip = LR.Tip()
    for _, w in ipairs({ "Raider.IO", "3120", "AOF", "13", "Heroic", "8 / 8", "3 / 8" }) do T.truthy(tip:find(w, 1, true), w .. " in " .. tip) end
    local t = page.card.body.pieces
    for _, b in ipairs(t) do
        if b.tiles then
            b.tiles[1]:GetScript("OnEnter")(b.tiles[1]); T.truthy(LR.Tip():find("Altar of Fangs", 1, true)); T.truthy(LR.Tip():find("+13 in time", 1, true))
        elseif b.pips then b:GetScript("OnEnter")(b); T.truthy(LR.Tip():find("The Venomous Abyss", 1, true)) end
    end
    clean()
end)

T.test("raider.io: quests and PvP groups don't show it", function()
    local page = find(G(1, { act = 7, leaderName = "Ann-Aerie" }), { ["Ann-Aerie"] = FULL }, "find:1"); T.falsy(seen(page.card).on)
    page = find(G(1, { act = 9, leaderName = "Ann-Aerie" }), { ["Ann-Aerie"] = FULL }, "find:pvp"); T.falsy(seen(page.card).on)
    clean()
end)

T.test("raider.io: Forever never loads any of it", function()
    local DUI = stub.Load({ before = function() FW.Rio(FW.RIO) end })
    T.falsy(DUI.Lfg.Retail.RaiderIO)
end)
